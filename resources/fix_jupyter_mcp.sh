#!/usr/bin/env bash
# Fail-fast patches for jupymcp: accept absolute notebook paths that stay inside
# the configured workspace root, reject escapes and unsafe paths, and make raw
# kernel lifecycle tools return caller-visible confirmation data.
# If the expected source is not found, the build must fail so this fix is reviewed.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
STORE="$VENV_SITE/jupymcp/store.py"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching jupymcp notebook path handling."
[ -f "$STORE" ] || fail "jupymcp store.py not found at $STORE"

"${VIRTUAL_ENV}/bin/python3" - "$STORE" <<'PY'
import pathlib
import sys

p = pathlib.Path(sys.argv[1])
s = p.read_text(encoding="utf-8")
marker = "fix_jupyter_mcp.sh: absolute paths are accepted only inside workspace root"

if marker in s:
    print("OK: jupymcp absolute-path fix already present")
    raise SystemExit(0)

old = """    def resolve(self, path: Path | str) -> Path:
        raw = str(path)
        candidate = Path(path)
        portable_parts = raw.replace("\\\\", "/").split("/")
        windows_path = PureWindowsPath(raw)
        if (
            "\\0" in raw
            or candidate.is_absolute()
            or windows_path.drive
            or windows_path.root
            or ".." in portable_parts
        ):
            raise ValueError(f"Notebook path must be within workspace root: {path}")
        resolved = (self.root / candidate).resolve()
        if not resolved.is_relative_to(self.root):
            raise ValueError(f"Notebook path must be within workspace root: {path}")
        return resolved
"""

new = """    def resolve(self, path: Path | str) -> Path:
        # fix_jupyter_mcp.sh: absolute paths are accepted only inside workspace root.
        raw = str(path)
        candidate = Path(path)
        if candidate.is_absolute():
            resolved = candidate.resolve()
            if not resolved.is_relative_to(self.root):
                raise ValueError(f"Notebook path must be within workspace root: {path}")
            return resolved
        portable_parts = raw.replace("\\\\", "/").split("/")
        windows_path = PureWindowsPath(raw)
        if (
            "\\0" in raw
            or windows_path.drive
            or windows_path.root
            or ".." in portable_parts
        ):
            raise ValueError(f"Notebook path must be within workspace root: {path}")
        resolved = (self.root / candidate).resolve()
        if not resolved.is_relative_to(self.root):
            raise ValueError(f"Notebook path must be within workspace root: {path}")
        return resolved
"""

if s.count(old) != 1:
    raise SystemExit(
        "FAIL: jupymcp resolve() target not found exactly once; upstream changed"
    )
p.write_text(s.replace(old, new, 1), encoding="utf-8")
print("OK: jupymcp absolute-path fix applied")
PY

grep -Fq 'fix_jupyter_mcp.sh: absolute paths are accepted only inside workspace root' "$STORE" \
  || fail "jupymcp absolute-path patch did not land"

# Verify both the new acceptance rule and the unchanged security boundary.
"${VIRTUAL_ENV}/bin/python3" - "$VENV_SITE" <<'PY'
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, sys.argv[1])
from jupymcp.store import NotebookStore

with tempfile.TemporaryDirectory(prefix="fix_jupyter_mcp_") as tmp:
    root = Path(tmp).resolve()
    store = NotebookStore(root)
    inside = root / "ok.ipynb"
    if store.resolve(str(inside)) != inside:
        raise SystemExit("FAIL: absolute in-root path was not accepted")
    for bad in (str(root.parent / "outside.ipynb"), "../escape.ipynb"):
        try:
            store.resolve(bad)
        except ValueError:
            continue
        raise SystemExit(f"FAIL: unsafe path was accepted: {bad}")
print("OK: jupymcp path guard verified")
PY

MAIN="$VENV_SITE/jupymcp/main.py"
[ -f "$MAIN" ] || fail "jupymcp main.py not found at $MAIN"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching jupymcp lifecycle tool return values."
"${VIRTUAL_ENV}/bin/python3" - "$MAIN" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
marker = "fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict"
marker_count = text.count(marker)
if marker_count:
    if marker_count != 4:
        raise SystemExit(
            f"FAIL: jupymcp lifecycle patch marker count is {marker_count}, expected 4"
        )
    print("OK: jupymcp lifecycle confirmation patch already present")
    raise SystemExit(0)

patches = [
    (
        '''    async def restart_kernel(kernel_id: str, now: bool = False) -> None:
        """Restart a managed kernel."""
        await mkm.restart_kernel(kernel_id, now=now)
''',
        '''    async def restart_kernel(kernel_id: str, now: bool = False) -> dict[str, str]:
        """Restart a managed kernel."""
        await mkm.restart_kernel(kernel_id, now=now)
        return {"kernel_id": kernel_id, "action": "restarted"}  # fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict
''',
        "restart_kernel confirmation",
    ),
    (
        '''    async def shutdown_kernel(
        kernel_id: str, now: bool = False, restart: bool = False
    ) -> None:
        """Shutdown a managed kernel and release bound clients."""
        await session_manager.release_kernel(kernel_id)
        await mkm.shutdown_kernel(kernel_id, now=now, restart=restart)
''',
        '''    async def shutdown_kernel(
        kernel_id: str, now: bool = False, restart: bool = False
    ) -> dict[str, str]:
        """Shutdown a managed kernel and release bound clients."""
        await session_manager.release_kernel(kernel_id)
        await mkm.shutdown_kernel(kernel_id, now=now, restart=restart)
        return {"kernel_id": kernel_id, "action": "shutdown"}  # fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict
''',
        "shutdown_kernel confirmation",
    ),
    (
        '''    async def shutdown_all(now: bool = False) -> None:
        """Shutdown all managed kernels and release bound clients."""
        await session_manager.aclose()
        await mkm.shutdown_all(now=now)
''',
        '''    async def shutdown_all(now: bool = False) -> dict[str, str]:
        """Shutdown all managed kernels and release bound clients."""
        await session_manager.aclose()
        await mkm.shutdown_all(now=now)
        return {"action": "shutdown_all"}  # fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict
''',
        "shutdown_all confirmation",
    ),
    (
        '''    def interrupt_kernel(kernel_id: str) -> None:
        """Interrupt a managed kernel."""
        mkm.interrupt_kernel(kernel_id)
''',
        '''    def interrupt_kernel(kernel_id: str) -> dict[str, str]:
        """Interrupt a managed kernel."""
        mkm.interrupt_kernel(kernel_id)
        return {"kernel_id": kernel_id, "action": "interrupted"}  # fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict
''',
        "interrupt_kernel confirmation",
    ),
]

for old, new, label in patches:
    count = text.count(old)
    if count == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed"
        )
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    text = text.replace(old, new, 1)
    print(f"OK: {label}")

path.write_text(text, encoding="utf-8")
updated = path.read_text(encoding="utf-8")
if updated.count(marker) != 4:
    raise SystemExit("FAIL: jupymcp lifecycle patch did not land in all four tools")
PY

grep -Fq 'fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict' "$MAIN" \
  || fail "jupymcp lifecycle patch did not land"
[ "$(grep -c 'fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict' "$MAIN")" -eq 4 ] \
  || fail "jupymcp lifecycle patch marker count is not four"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching jupymcp create_notebook to return confirmation data."
"${VIRTUAL_ENV}/bin/python3" - "$MAIN" <<'PY'
"""Make create_notebook return a caller-visible confirmation dict."""

import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
marker = "fix_jupyter_mcp.sh: create_notebook returns confirmation"
count = text.count(marker)
if count == 1:
    print("OK: jupymcp create_notebook confirmation patch already present")
    raise SystemExit(0)
if count:
    raise SystemExit(
        f"FAIL: jupymcp create_notebook marker count is {count}, expected 1"
    )

old = """    async def create_notebook(path: Path, kernel_name: str = "python3") -> None:
        \"\"\"Create a new notebook.

        Args:
            path: Relative path to notebook file
        \"\"\"
        await notebook_store.create(path, _notebook_for_kernel(mkm, kernel_name))
"""
new = """    async def create_notebook(path: Path, kernel_name: str = "python3") -> dict[str, str]:
        \"\"\"Create a new notebook.

        Args:
            path: Relative path to notebook file
        \"\"\"
        await notebook_store.create(path, _notebook_for_kernel(mkm, kernel_name))
        return {"path": str(path), "action": "created"}  # fix_jupyter_mcp.sh: create_notebook returns confirmation
"""
if text.count(old) != 1:
    raise SystemExit("FAIL: jupymcp create_notebook anchor not found exactly once")
path.write_text(text.replace(old, new, 1), encoding="utf-8")
if path.read_text(encoding="utf-8").count(marker) != 1:
    raise SystemExit("FAIL: jupymcp create_notebook confirmation patch did not land")
print("OK: jupymcp create_notebook returns confirmation")
PY

grep -Fq 'fix_jupyter_mcp.sh: create_notebook returns confirmation' "$MAIN" \
  || fail "jupymcp create_notebook confirmation patch did not land"
[ "$(grep -c 'fix_jupyter_mcp.sh: create_notebook returns confirmation' "$MAIN")" -eq 1 ] \
  || fail "jupymcp create_notebook confirmation marker count is not one"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching jupymcp execute to be pure evaluation by default."
"${VIRTUAL_ENV}/bin/python3" - "$MAIN" <<'PY'
"""Make jupymcp execute evaluate without appending a cell unless asked."""

import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
marker = "fix_jupyter_mcp.sh: execute is pure evaluation by default"
count = text.count(marker)
if count == 2:
    print("OK: jupymcp pure-evaluation execute patch already present")
    raise SystemExit(0)
if count:
    raise SystemExit(
        f"FAIL: jupymcp pure-evaluation marker count is {count}, expected 2"
    )

sig_old = """    async def execute(
        code: str,
        path: Path = Path(":memory:"),
        type: Literal["ipynb", "py:percent"] = "ipynb",
        kernel_id: str | None = None,
        kernel_name: str | None = None,
        silent: bool = False,
        store_history: bool = True,
        user_expressions: dict[str, Any] | None = None,
        stop_on_error: bool = True,
        timeout: float | None = None,
        expected_revision: str | None = None,
    ) -> Annotated[CallToolResult, ExecutionResult]:
"""
sig_new = """    async def execute(
        code: str,
        path: Path = Path(":memory:"),
        type: Literal["ipynb", "py:percent"] = "ipynb",
        kernel_id: str | None = None,
        kernel_name: str | None = None,
        silent: bool = False,
        store_history: bool = True,
        user_expressions: dict[str, Any] | None = None,
        stop_on_error: bool = True,
        timeout: float | None = None,
        expected_revision: str | None = None,
        persist: bool = False,  # fix_jupyter_mcp.sh: execute is pure evaluation by default
    ) -> Annotated[CallToolResult, ExecutionResult]:
"""
doc_old = """        stop_on_error: Whether to stop on error
"""
doc_new = """        stop_on_error: Whether to stop on error
            persist: Opt-in: append the executed cell to the notebook.
"""
guard_old = """        if not memory_execution:
            session = await session_manager.describe(session_key)
            session_kernel_name = (
                session.get("kernel_name") if isinstance(session, dict) else None
            )
            persisted_kernel_name = (
                session_kernel_name or effective_kernel_name or "python3"
            )
            match type:
                case "ipynb":
                    await notebook_store.read_or_create(
                        path,
                        lambda: _notebook_for_kernel(mkm, persisted_kernel_name),
                    )
                    await notebook_store.mutate(
                        path,
                        lambda notebook: notebook.cells.append(cell),
                        expected_revision=expected_revision,
                    )
                case "py:percent":
                    await notebook_store.read_or_create_jupytext(
                        path,
                        lambda: _notebook_for_kernel(mkm, persisted_kernel_name),
                        fmt="py:percent",
                    )
                    await notebook_store.mutate_jupytext(
                        path,
                        lambda notebook: notebook.cells.append(cell),
                        fmt="py:percent",
                        expected_revision=expected_revision,
                    )
"""
guard_new = """        # fix_jupyter_mcp.sh: execute is pure evaluation by default.
        if persist and not memory_execution:
            session = await session_manager.describe(session_key)
            session_kernel_name = (
                session.get("kernel_name") if isinstance(session, dict) else None
            )
            persisted_kernel_name = (
                session_kernel_name or effective_kernel_name or "python3"
            )
            match type:
                case "ipynb":
                    await notebook_store.read_or_create(
                        path,
                        lambda: _notebook_for_kernel(mkm, persisted_kernel_name),
                    )
                    await notebook_store.mutate(
                        path,
                        lambda notebook: notebook.cells.append(cell),
                        expected_revision=expected_revision,
                    )
                case "py:percent":
                    await notebook_store.read_or_create_jupytext(
                        path,
                        lambda: _notebook_for_kernel(mkm, persisted_kernel_name),
                        fmt="py:percent",
                    )
                    await notebook_store.mutate_jupytext(
                        path,
                        lambda notebook: notebook.cells.append(cell),
                        fmt="py:percent",
                        expected_revision=expected_revision,
                    )
"""
for old, new, label in (
    (sig_old, sig_new, "execute persist parameter"),
    (doc_old, doc_new, "execute persist documentation"),
    (guard_old, guard_new, "execute persistence guard"),
):
    found = text.count(old)
    if found == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed"
        )
    if found != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({found})")
    text = text.replace(old, new, 1)
path.write_text(text, encoding="utf-8")
updated = path.read_text(encoding="utf-8")
if updated.count(marker) != 2:
    raise SystemExit("FAIL: jupymcp pure-evaluation patch did not land exactly twice")
print("OK: jupymcp execute is pure evaluation by default")
PY

grep -Fq 'fix_jupyter_mcp.sh: execute is pure evaluation by default' "$MAIN" \
  || fail "jupymcp pure-evaluation patch did not land"
[ "$(grep -c 'fix_jupyter_mcp.sh: execute is pure evaluation by default' "$MAIN")" -eq 2 ] \
  || fail "jupymcp pure-evaluation patch marker count is not two"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching jupymcp."
