#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Now setting up Maven."

log "Creating Maven settings directory if it does not exist."
mkdir -p "${HOME}/.m2"
mkdir -p "${HOME}/.m2/repository"
if [ -L "${HOME}/.cache/maven-decoder-mcp/repository" ]; then
  log "ERROR: the legacy decoder cache path must not be a symlink." >&2
  exit 1
fi
mkdir -p "${HOME}/.cache/maven-decoder-mcp/repository"

log "Copying the Maven settings."
cp "/tmp/maven_settings.xml" "${HOME}/.m2/settings.xml"

log "Entering temp dir, just in case."
cd /tmp/ || fail "cannot change directory to /tmp/"

log "Setting up Maven."
mvn help:system

log "Done setting up Maven."
