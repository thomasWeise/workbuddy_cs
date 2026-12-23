#!/usr/bin/env bash
# Version-agnostic, idempotent patches for z3smt-mcp: MCP SDK compatibility,
# logic-program fixes, and exposure of the delete_session tool.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

SERVER="$VENV_SITE/z3smt_mcp/server.py"
TRANSLATOR="$VENV_SITE/z3smt_mcp/translator.py"
SOLVER="$VENV_SITE/z3smt_mcp/solver.py"

log "Patching z3smt-mcp for MCP 2.x and logic programs."

[ -f "$SERVER" ] || exit 0
[ -f "$SOLVER" ] || fail "z3smt solver.py not found at $SOLVER"

# Fail fast if the installed MCP SDK cannot accept callback-based Server.
"${VIRTUAL_ENV}/bin/python3" - <<'PY'
"""Verify the installed MCP SDK exposes callback-based Server parameters."""

import inspect

try:
    from mcp.server import Server

    supports_callbacks = "on_list_tools" in inspect.signature(Server).parameters
except ImportError:
    supports_callbacks = False
if not supports_callbacks:
    raise SystemExit(
        "FAIL: installed MCP SDK has no on_list_tools callback support; upgrade or remove this fix"
    )
PY

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_1_list_tools_result_import_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_1_list_tools_result_import_replacement.txt" \
  --omit-trailing-newline \
  --marker 'ListToolsResult,' \
  --label 'list tools result import' \
  || fail "patch failed: list tools result import"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_2_create_server_callbacks_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_2_create_server_callbacks_replacement.txt" \
  --omit-trailing-newline \
  --marker 'return ListToolsResult(tools=TOOLS)' \
  --label 'create server callbacks' \
  || fail "patch failed: create server callbacks"

if [ -f "$TRANSLATOR" ]; then
  /bin/bash "$PATCH_SH" \
    "$TRANSLATOR" \
    "${PATCH_DIR}/fix_z3smt_mcp/TRANSLATOR/fix_z3smt_mcp_TRANSLATOR_1_distinct_regex_anchor.txt" \
    "${PATCH_DIR}/fix_z3smt_mcp/TRANSLATOR/fix_z3smt_mcp_TRANSLATOR_1_distinct_regex_replacement.txt" \
    --omit-trailing-newline \
    --expected-count 2 \
    --marker 'r"Distinct\(\[([a-zA-Z0-9_]+):([a-zA-Z0-9_]+)"' \
    --label 'distinct regex' \
    || fail "patch failed: distinct regex"

  /bin/bash "$PATCH_SH" \
    "$TRANSLATOR" \
    "${PATCH_DIR}/fix_z3smt_mcp/TRANSLATOR/fix_z3smt_mcp_TRANSLATOR_2_exists_forall_regex_anchor.txt" \
    "${PATCH_DIR}/fix_z3smt_mcp/TRANSLATOR/fix_z3smt_mcp_TRANSLATOR_2_exists_forall_regex_replacement.txt" \
    --omit-trailing-newline \
    --expected-count 2 \
    --marker 'r"(Exists|ForAll)\(\[([a-zA-Z0-9_]+):([a-zA-Z0-9_]+)"' \
    --label 'exists forall regex' \
    || fail "patch failed: exists forall regex"
fi

/bin/bash "$PATCH_SH" \
  "$SOLVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_1_import_declare_sort_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_1_import_declare_sort_replacement.txt" \
  --include-trailing-newline \
  --marker 'EnumSort, Datatype, DeclareSort,' \
  --label 'import declare sort' \
  || fail "patch failed: import declare sort"

/bin/bash "$PATCH_SH" \
  "$SOLVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_2_exec_globals_declare_sort_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_2_exec_globals_declare_sort_replacement.txt" \
  --include-trailing-newline \
  --marker '"EnumSort": EnumSort, "Datatype": Datatype, "DeclareSort": DeclareSort,' \
  --label 'exec globals declare sort' \
  || fail "patch failed: exec globals declare sort"

/bin/bash "$PATCH_SH" \
  "$SOLVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_3_unknown_sort_state_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_3_unknown_sort_state_replacement.txt" \
  --include-trailing-newline \
  --marker 'self.declared_unknown_sorts: List[str] = []' \
  --label 'unknown sort state' \
  || fail "patch failed: unknown sort state"

/bin/bash "$PATCH_SH" \
  "$SOLVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_4_collect_unknown_sorts_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_4_collect_unknown_sorts_replacement.txt" \
  --include-trailing-newline \
  --marker 'known_sorts = set(enum_sort_declarations) | set(int_sort_declarations)' \
  --label 'collect unknown sorts' \
  || fail "patch failed: collect unknown sorts"

/bin/bash "$PATCH_SH" \
  "$SOLVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_5_emit_declare_sort_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SOLVER/fix_z3smt_mcp_SOLVER_5_emit_declare_sort_replacement.txt" \
  --include-trailing-newline \
  --marker '# Declare custom sorts used by functions but not declared elsewhere.' \
  --label 'emit declare sort' \
  || fail "patch failed: emit declare sort"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_3_documented_example_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_3_documented_example_replacement.txt" \
  --include-trailing-newline \
  --marker 'Object = EnumSort([obj1, obj2])' \
  --label 'documented example' \
  || fail "patch failed: documented example"

grep -Fq 'def delete_session(' "$SERVER" \
  || fail "z3smt delete_session helper missing; upstream changed, review this fix"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_4_delete_session_tool_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_4_delete_session_tool_replacement.txt" \
  --omit-trailing-newline \
  --marker 'The session_id must be supplied explicitly; the default session is never deleted implicitly.' \
  --label 'delete session tool' \
  || fail "patch failed: delete session tool"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_5_delete_session_branch_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_5_delete_session_branch_replacement.txt" \
  --omit-trailing-newline \
  --marker 'if delete_session(session_id):' \
  --label 'delete session branch' \
  || fail "patch failed: delete session branch"

log "Patching z3smt-mcp comparison rendering."
/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_6_re_import_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_6_re_import_replacement.txt" \
  --include-trailing-newline \
  --marker 'import re' \
  --label 're import' \
  || fail "patch failed: re import"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_7_comparison_helper_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_7_comparison_helper_replacement.txt" \
  --include-trailing-newline \
  --marker 'def _restore_numeric_comparisons(text: str) -> str:' \
  --label 'comparison helper' \
  || fail "patch failed: comparison helper"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_8_simplify_rendering_anchor.txt" \
  "${PATCH_DIR}/fix_z3smt_mcp/SERVER/fix_z3smt_mcp_SERVER_8_simplify_rendering_replacement.txt" \
  --include-trailing-newline \
  --marker 'return _restore_numeric_comparisons(result)  # fix_z3smt_mcp.sh: render Not(a<=b) as a>b' \
  --label 'simplify rendering' \
  || fail "patch failed: simplify rendering"

grep -Fq 'DeclareSort' "$SOLVER" \
  || fail "z3smt DeclareSort patch did not land"
grep -Fq 'self.declared_unknown_sorts' "$SOLVER" \
  || fail "z3smt unknown-sort state patch did not land"
grep -Fq 'Object = EnumSort([obj1, obj2])' "$SERVER" \
  || fail "z3smt documented example patch did not land"
grep -Fq 'name="delete_session"' "$SERVER" \
  || fail "z3smt delete_session tool patch did not land"
grep -Fq 'elif name == "delete_session":' "$SERVER" \
  || fail "z3smt delete_session branch patch did not land"
grep -Fq 'fix_z3smt_mcp.sh: render Not(a<=b) as a>b' "$SERVER" \
  || fail "z3smt comparison rendering patch did not land"

log "Done patching z3smt-mcp."
