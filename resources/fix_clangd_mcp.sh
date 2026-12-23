#!/usr/bin/env bash
# Apply the clangd-mcp patches through the unified patch.sh utility.
# The anchor and replacement files live under resources/patches/clangd_mcp/server.py.
# If the target is not writable, owner write permission is temporarily added and
# the original mode is restored.

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Welcome to the clangd MCP server fixer script."

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
log "VENV_SITE='$VENV_SITE'."
TARGET="$VENV_SITE/clangd_mcp/server.txt"
PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}/clangd_mcp/server.txt"
ANCHOR_1="$PATCH_DIR/clangd_mcp_server.py_1_anchor.txt"
REPL_1="$PATCH_DIR/clangd_mcp_server.py_1_replacement.txt"
ANCHOR_2="$PATCH_DIR/clangd_mcp_server.py_2_anchor.txt"
REPL_2="$PATCH_DIR/clangd_mcp_server.py_2_replacement.txt"

[ -f "$TARGET" ] || fail "clangd-mcp server.py not found at $TARGET"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"
for patch_file in "$ANCHOR_1" "$REPL_1" "$ANCHOR_2" "$REPL_2"; do
  [ -f "$patch_file" ] || fail "patch file not found: $patch_file"
done

PERMS_CHANGED=0
ORIG_MODE=""

restore_perms() {
  if [ "$PERMS_CHANGED" -eq 1 ]; then
    chmod "$ORIG_MODE" "$TARGET" 2>/dev/null || true
  fi
}
trap restore_perms EXIT

if [ ! -w "$TARGET" ]; then
  ORIG_MODE=$(stat -c '%a' "$TARGET")
  chmod u+w "$TARGET"
  PERMS_CHANGED=1
fi

log "Now patching clangd-mcp --check invocation."
/bin/bash "$PATCH_SH" "$TARGET" "$ANCHOR_1" "$REPL_1" \
  --omit-trailing-newline \
  --marker 'cmd = [clangd, f"--check={file_path}"]' \
  --label "clangd-mcp --check" \
  || fail "clangd --check patch failed"

log "Now patching clangd-mcp list_functions regex."
/bin/bash "$PATCH_SH" "$TARGET" "$ANCHOR_2" "$REPL_2" \
  --include-trailing-newline \
  --marker 'WORKBUDDY_CLANGD_LIST_FUNCTIONS_FIX' \
  --label "clangd-mcp list_functions" \
  || fail "clangd-mcp list_functions patch failed"

grep -Fq 'WORKBUDDY_CLANGD_LIST_FUNCTIONS_FIX' "$TARGET" \
  || fail "clangd-mcp list_functions patch did not land"

log "Running clangd-mcp list_functions smoke test."
"${VIRTUAL_ENV}/bin/python3" - "$TARGET" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E402, E501, LN001, LN002, TRY003
# pylint: disable=import-error,invalid-name,line-too-long,protected-access,wrong-import-position
"""Verify list_functions finds compact definitions and plain declarations."""

import importlib.util
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path.home()))
import mcp_fastmcp_compat_launcher  # noqa: E402

mcp_fastmcp_compat_launcher.install()
spec = importlib.util.spec_from_file_location("clangd_mcp_selftest", sys.argv[1])
if spec is None or spec.loader is None:
    raise SystemExit("FAIL: cannot load clangd_mcp.server module spec")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

sample = """#include <stdio.h>
int add(int a, int b) { return a + b; }
void declare(int x);
int main(void) {
    return add(2, 3);
}
"""
with tempfile.TemporaryDirectory(prefix="clangd_mcp_selftest_") as tmp:
    target = Path(tmp) / "sample.c"
    target.write_text(sample, encoding="utf-8")
    result = module.list_functions(str(target))
if "add(int a, int b)" not in result:
    raise SystemExit(f"FAIL: compact definition missing: {result!r}")
if "declare(int x);" not in result:
    raise SystemExit(f"FAIL: plain declaration missing: {result!r}")
if "main(void)" not in result:
    raise SystemExit(f"FAIL: multiline definition missing: {result!r}")
if "L5: return add(2, 3);" in result:
    raise SystemExit(f"FAIL: statement-like line reported as function: {result!r}")
print("OK: clangd-mcp list_functions smoke test passed")
PY

log "Done with the clangd MCP server fixer script."
