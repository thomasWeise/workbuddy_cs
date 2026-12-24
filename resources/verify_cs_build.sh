#!/usr/bin/env bash

# Build-time verification orchestrator for workbuddy_cs.
# It runs as user 'user' at the very end of the cs Dockerfile, after the
# version report has been generated.
# The actual functional checks are the ones already maintained in
# record_versions.sh.
# This wrapper guards the build preconditions and invokes that script in
# verify-only mode.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

[ "$(id -un)" = "user" ] \
  || fail "verify_cs_build.sh must run as user 'user'"
[ -n "${VIRTUAL_ENV:-}" ] \
  || fail "VIRTUAL_ENV is not set; the base image should activate it"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
[ -f /tmp/record_versions.sh ] \
  || fail "record_versions.sh was not mounted at /tmp/record_versions.sh"

VERSION_REPORT="${HOME}/workbuddy_cs_versions.md"
[ -s "$VERSION_REPORT" ] \
  || fail "version report '$VERSION_REPORT' is missing or empty"

CHECK_ALIASES="${MCP_VERIFY_RESOURCES:-/tmp}/check_runtime_aliases.sh"
[ -f "$CHECK_ALIASES" ] || CHECK_ALIASES="/tmp/check_runtime_aliases.sh"
[ -f "$CHECK_ALIASES" ] || fail "check_runtime_aliases.sh not found"
# shellcheck source=/dev/null
. "$CHECK_ALIASES"

check_runtime_aliases

log "===== Build-time verification of workbuddy_cs ====="
log "VIRTUAL_ENV: $VIRTUAL_ENV"
log "Version report: $VERSION_REPORT"

/bin/bash /tmp/record_versions.sh --verify-only \
  || fail "workbuddy_cs functionality checks failed"
grep -Fqx -- '# Python' "$VERSION_REPORT" \
  || fail "version report has no '# Python' section"

log "OK: build-time workbuddy_cs verification passed"
