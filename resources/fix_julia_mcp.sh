#!/usr/bin/env bash
# Add explicit Julia MCP session deletion and purge residual registries.
# The upstream restart only removes the live session and leaves lock and log
# entries behind, so list_sessions cannot be fully cleaned through the API.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
[ -n "${HOME:-}" ] || fail "HOME is not set"

SERVER="${HOME}/.local/share/julia-mcp/server.py"
[ -f "$SERVER" ] || fail "julia-mcp server.py not found at $SERVER"

log "Patching julia-mcp session lifecycle."
/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_julia_mcp/SERVER/fix_julia_mcp_SERVER_1_purge_and_restart_anchor.txt" \
  "${PATCH_DIR}/fix_julia_mcp/SERVER/fix_julia_mcp_SERVER_1_purge_and_restart_replacement.txt" \
  --include-trailing-newline \
  --marker '# fix_julia_mcp.sh: explicit session deletion' \
  --label 'purge and restart' \
  || fail "patch failed: purge and restart"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_julia_mcp/SERVER/fix_julia_mcp_SERVER_2_delete_session_tool_anchor.txt" \
  "${PATCH_DIR}/fix_julia_mcp/SERVER/fix_julia_mcp_SERVER_2_delete_session_tool_replacement.txt" \
  --include-trailing-newline \
  --marker 'async def julia_delete_session(env_path: str | None = None) -> str:' \
  --label 'delete session tool' \
  || fail "patch failed: delete session tool"

grep -Fq 'fix_julia_mcp.sh: explicit session deletion' "$SERVER" \
  || fail "julia-mcp session deletion patch did not land"
[ "$(grep -c 'fix_julia_mcp.sh: explicit session deletion' "$SERVER")" -eq 2 ] \
  || fail "julia-mcp session deletion marker count is not two"

log "Done patching julia-mcp session lifecycle."
