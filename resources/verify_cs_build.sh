#!/usr/bin/env bash

# Build-time verification orchestrator for workbuddy_cs.
# It runs as user 'user' at the very end of the cs Dockerfile, after the
# version report has been generated. The actual functional checks are the ones
# already maintained in record_versions.sh; this wrapper guards the build
# preconditions and invokes that script in verify-only mode.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ===== Build-time verification of workbuddy_cs ====="
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VIRTUAL_ENV: $VIRTUAL_ENV"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Version report: $VERSION_REPORT"

/bin/bash /tmp/record_versions.sh --verify-only \
  || fail "workbuddy_cs functionality checks failed"
grep -Fqx -- '# Python' "$VERSION_REPORT" \
  || fail "version report has no '# Python' section"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: build-time workbuddy_cs verification passed"
