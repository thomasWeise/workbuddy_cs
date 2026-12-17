#!/usr/bin/env bash
# Fail-fast patch for jupymcp: accept absolute notebook paths that stay inside
# the configured workspace root, while still rejecting escapes and unsafe paths.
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

old = '''    def resolve(self, path: Path | str) -> Path:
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
'''

new = '''    def resolve(self, path: Path | str) -> Path:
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
'''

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

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching jupymcp."
