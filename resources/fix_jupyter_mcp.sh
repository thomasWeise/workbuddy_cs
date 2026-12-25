#!/usr/bin/env bash
# Fail-fast patches for jupymcp: accept absolute notebook paths that stay inside
# the configured workspace root, reject escapes and unsafe paths, and make raw
# kernel lifecycle tools return caller-visible confirmation data.
# Allow more than one workspace root through JUPYMCP_WORKSPACE_ROOTS so that
# the agent workspace is writable next to the shared /workspace.
# If the expected source is not found, the build must fail so this fix is reviewed.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

VENV_SITE="$(venv_site)"
STORE="$VENV_SITE/jupymcp/store.py"

log "Patching jupymcp notebook path handling."
[ -f "$STORE" ] || fail "jupymcp store.py not found at $STORE"

/bin/bash "$PATCH_SH" \
  "$STORE" \
  "${PATCH_DIR}/fix_jupyter_mcp/STORE/fix_jupyter_mcp_STORE_1_resolve_absolute_paths_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/STORE/fix_jupyter_mcp_STORE_1_resolve_absolute_paths_replacement.txt" \
  --include-trailing-newline \
  --marker 'fix_jupyter_mcp.sh: absolute paths are accepted' \
  --label 'resolve absolute paths' \
  || fail "patch failed: resolve absolute paths"

grep -Fq 'fix_jupyter_mcp.sh: absolute paths are accepted' "$STORE" \
  || fail "jupymcp absolute-path patch did not land before the multi-root patch"

log "Patching jupymcp for multiple workspace roots."
/bin/bash "$PATCH_SH" \
  "$STORE" \
  "${PATCH_DIR}/fix_jupyter_mcp/STORE/fix_jupyter_mcp_STORE_2_multi_root_init_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/STORE/fix_jupyter_mcp_STORE_2_multi_root_init_replacement.txt" \
  --include-trailing-newline \
  --marker 'fix_jupyter_mcp.sh: multiple workspace roots.' \
  --label 'multiple workspace roots init' \
  || fail "patch failed: multiple workspace roots init"

/bin/bash "$PATCH_SH" \
  "$STORE" \
  "${PATCH_DIR}/fix_jupyter_mcp/STORE/fix_jupyter_mcp_STORE_3_multi_root_resolve_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/STORE/fix_jupyter_mcp_STORE_3_multi_root_resolve_replacement.txt" \
  --include-trailing-newline \
  --marker 'def _root_for(self, path: Path) -> Path:' \
  --label 'multiple workspace roots resolve' \
  || fail "patch failed: multiple workspace roots resolve"

grep -Fq 'JUPYMCP_WORKSPACE_ROOTS' "$STORE" \
  || fail "jupymcp multi-root configuration patch did not land"
grep -Fq 'def _root_for(self, path: Path) -> Path:' "$STORE" \
  || fail "jupymcp multi-root resolver patch did not land"

# Verify both the new acceptance rule and the unchanged security boundary.
"${VIRTUAL_ENV}/bin/python3" - "$VENV_SITE" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import os
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, sys.argv[1])
from jupymcp.store import NotebookStore

with tempfile.TemporaryDirectory(prefix="fix_jupyter_mcp_") as tmp:
    outer = Path(tmp).resolve()
    root = outer / "primary"
    root.mkdir()
    extra = outer / "extra"
    extra.mkdir()
    os.environ["JUPYMCP_WORKSPACE_ROOTS"] = f"{root}{os.pathsep}{extra}"
    store = NotebookStore(root)
    inside = root / "ok.ipynb"
    if store.resolve(str(inside)) != inside:
        raise SystemExit("FAIL: absolute in-root path was not accepted")
    extra_file = extra / "extra.ipynb"
    if store.resolve(str(extra_file)) != extra_file:
        raise SystemExit("FAIL: absolute path in extra root was not accepted")
    if store.relative(extra_file) != Path("extra.ipynb"):
        raise SystemExit("FAIL: relative() did not use the extra root")
    for bad in (str(outer / "outside.ipynb"), "../escape.ipynb"):
        try:
            store.resolve(bad)
        except ValueError:
            continue
        raise SystemExit(f"FAIL: unsafe path was accepted: {bad}")
    del os.environ["JUPYMCP_WORKSPACE_ROOTS"]
print("OK: jupymcp path guard and multiple workspace roots verified")
PY

MAIN="$VENV_SITE/jupymcp/main.py"
[ -f "$MAIN" ] || fail "jupymcp main.py not found at $MAIN"

log "Patching jupymcp lifecycle tool return values."
/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_1_restart_kernel_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_1_restart_kernel_replacement.txt" \
  --include-trailing-newline \
  --marker 'async def restart_kernel(kernel_id: str, now: bool = False) -> dict[str, str]:' \
  --label 'restart kernel' \
  || fail "patch failed: restart kernel"

/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_2_shutdown_kernel_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_2_shutdown_kernel_replacement.txt" \
  --include-trailing-newline \
  --marker ') -> dict[str, str]:' \
  --label 'shutdown kernel' \
  || fail "patch failed: shutdown kernel"

/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_3_shutdown_all_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_3_shutdown_all_replacement.txt" \
  --include-trailing-newline \
  --marker 'async def shutdown_all(now: bool = False) -> dict[str, str]:' \
  --label 'shutdown all' \
  || fail "patch failed: shutdown all"

/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_4_interrupt_kernel_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_4_interrupt_kernel_replacement.txt" \
  --include-trailing-newline \
  --marker 'def interrupt_kernel(kernel_id: str) -> dict[str, str]:' \
  --label 'interrupt kernel' \
  || fail "patch failed: interrupt kernel"

grep -Fq 'fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict' "$MAIN" \
  || fail "jupymcp lifecycle patch did not land"
[ "$(grep -c 'fix_jupyter_mcp.sh: lifecycle tools return a confirmation dict' "$MAIN")" -eq 4 ] \
  || fail "jupymcp lifecycle patch marker count is not four"

log "Patching jupymcp create_notebook to return confirmation data."
/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_5_create_notebook_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_5_create_notebook_replacement.txt" \
  --include-trailing-newline \
  --marker 'return {"path": str(path), "action": "created"}  # fix_jupyter_mcp.sh: create_notebook returns confirmation' \
  --label 'create notebook' \
  || fail "patch failed: create notebook"

grep -Fq 'fix_jupyter_mcp.sh: create_notebook returns confirmation' "$MAIN" \
  || fail "jupymcp create_notebook confirmation patch did not land"
[ "$(grep -c 'fix_jupyter_mcp.sh: create_notebook returns confirmation' "$MAIN")" -eq 1 ] \
  || fail "jupymcp create_notebook confirmation marker count is not one"

log "Patching jupymcp execute to be pure evaluation by default."
/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_6_execute_persist_param_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_6_execute_persist_param_replacement.txt" \
  --include-trailing-newline \
  --marker 'persist: bool = False,  # fix_jupyter_mcp.sh: execute is pure evaluation by default' \
  --label 'execute persist param' \
  || fail "patch failed: execute persist param"

/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_7_execute_persist_doc_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_7_execute_persist_doc_replacement.txt" \
  --include-trailing-newline \
  --marker 'persist: Opt-in: append the executed cell to the notebook.' \
  --label 'execute persist doc' \
  || fail "patch failed: execute persist doc"

/bin/bash "$PATCH_SH" \
  "$MAIN" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_8_execute_persistence_guard_anchor.txt" \
  "${PATCH_DIR}/fix_jupyter_mcp/MAIN/fix_jupyter_mcp_MAIN_8_execute_persistence_guard_replacement.txt" \
  --include-trailing-newline \
  --marker '# fix_jupyter_mcp.sh: execute is pure evaluation by default.' \
  --label 'execute persistence guard' \
  || fail "patch failed: execute persistence guard"

grep -Fq 'fix_jupyter_mcp.sh: execute is pure evaluation by default' "$MAIN" \
  || fail "jupymcp pure-evaluation patch did not land"
[ "$(grep -c 'fix_jupyter_mcp.sh: execute is pure evaluation by default' "$MAIN")" -eq 2 ] \
  || fail "jupymcp pure-evaluation patch marker count is not two"

log "Done patching jupymcp."
