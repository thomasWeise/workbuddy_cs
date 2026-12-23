#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Now installing Storm."

log "Cloning Storm from GitHub."
git clone -b stable --depth 1 "${GITHUB_PROXY:-}https://github.com/moves-rwth/storm.git" /opt/storm

log "Create necessary directory."
mkdir -p /opt/storm/build

log "Entering directory."
cd /opt/storm/build || fail "cannot change directory to /opt/storm/build"

log "Running cmake build."
cmake .. -DSTORM_LOAD_QVBS=ON -DCVC5_ROOT=/usr/local 2>&1 | tee /tmp/storm_cmake.log

if ! grep -q 'Storm - Linking with cvc5' /tmp/storm_cmake.log; then
  log "ERROR: Storm did not link with cvc5." >&2
  exit 1
fi

log "Running make build."
make -j"$(nproc)" binaries

log "Creating soft links."
ln -sf /opt/storm/build/bin/storm /usr/local/bin/storm

log "Verifying Storm version."
storm --version
storm --qvbs crowds || true

log "Done installing Storm."
