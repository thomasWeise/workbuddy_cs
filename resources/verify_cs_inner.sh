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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ===== Post-build verification of workbuddy_cs ====="
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): User: $(id)"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VIRTUAL_ENV: $VIRTUAL_ENV"

exec /bin/bash /tmp/record_versions.sh --verify-only
