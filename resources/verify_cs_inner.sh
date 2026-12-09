#!/usr/bin/env bash

# Inner verification script for the post-build GitHub Actions check.
# start_session.sh drops privileges to user 'user' before executing this file,
# so the same record_versions.sh checks that ran during the build are repeated
# inside the fully assembled image under the real session environment.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ===== Post-build verification of workbuddy_cs ====="
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): User: $(id)"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VIRTUAL_ENV: $VIRTUAL_ENV"

rc_record=0
/bin/bash /tmp/record_versions.sh --verify-only || rc_record=$?

research_tools="${MCP_VERIFY_RESOURCES:-/tmp/verify_resources_local}/verify_research_tools.sh"
[ -f "$research_tools" ] \
  || fail "verify_research_tools.sh was not found at $research_tools"
rc_tools=0
/bin/bash "$research_tools" || rc_tools=$?

rc_mcp=0
/bin/bash /tmp/verify_mcp_servers.sh || rc_mcp=$?

if [ "$rc_record" -ne 0 ] || [ "$rc_tools" -ne 0 ] || [ "$rc_mcp" -ne 0 ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: record_versions=$rc_record, research_tools=$rc_tools, mcp_servers=$rc_mcp" >&2
  exit 1
fi
exit 0
