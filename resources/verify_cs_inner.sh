#!/usr/bin/env bash

# Inner verification script for the post-build GitHub Actions check.
# start_session.sh drops privileges to user 'user' before executing this file,
# so the same record_versions.sh checks that ran during the build are repeated
# inside the fully assembled image under the real session environment.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

[ "$(id -un)" = "user" ] \
  || fail "verify_cs_inner.sh must run as user 'user'"
[ -n "${VIRTUAL_ENV:-}" ] \
  || fail "VIRTUAL_ENV is not set; the base image should activate it"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
[ -f /tmp/record_versions.sh ] \
  || fail "record_versions.sh was not mounted at /tmp/record_versions.sh"
[ -f /tmp/verify_mcp_servers.sh ] \
  || fail "verify_mcp_servers.sh was not mounted at /tmp/verify_mcp_servers.sh"

CHECK_ALIASES="${MCP_VERIFY_RESOURCES:-/tmp/verify_resources_local}/check_runtime_aliases.sh"
[ -f "$CHECK_ALIASES" ] || CHECK_ALIASES="/tmp/check_runtime_aliases.sh"
[ -f "$CHECK_ALIASES" ] || fail "check_runtime_aliases.sh not found"
# shellcheck source=/dev/null
. "$CHECK_ALIASES"

check_runtime_aliases

log "===== Post-build verification of workbuddy_cs ====="
log "User: $(id)"
log "VIRTUAL_ENV: $VIRTUAL_ENV"

rc_record=0
/bin/bash /tmp/record_versions.sh --verify-only || rc_record=$?

research_tools="${MCP_VERIFY_RESOURCES:-/tmp/verify_resources_local}/verify_research_tools.sh"
[ -f "$research_tools" ] \
  || fail "verify_research_tools.sh was not found at $research_tools"
rc_tools=0
/bin/bash "$research_tools" || rc_tools=$?

rc_mcp=0
/bin/bash /tmp/verify_mcp_servers.sh || rc_mcp=$?

skills="${MCP_VERIFY_RESOURCES:-/tmp/verify_resources_local}/skills/verify_workbuddy_skills.sh"
[ -f "$skills" ] \
  || fail "verify_workbuddy_skills.sh was not found at $skills"
rc_skills=0
/bin/bash "$skills" || rc_skills=$?

if [ "$rc_record" -ne 0 ] || [ "$rc_tools" -ne 0 ] || [ "$rc_mcp" -ne 0 ] || [ "$rc_skills" -ne 0 ]; then
  log "FAIL: record_versions=$rc_record, research_tools=$rc_tools, mcp_servers=$rc_mcp, skills=$rc_skills" >&2
  exit 1
fi
exit 0
