#!/bin/bash -

COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

CVC5_VERSION="${CVC5_VERSION:-cvc5-1.5.0}"

log "Now installing cvc5 '$CVC5_VERSION' from source."

log "Cloning cvc5."
git clone --depth 1 --branch "$CVC5_VERSION" \
  "${GITHUB_PROXY:-}https://github.com/cvc5/cvc5.git" /opt/cvc5

cd /opt/cvc5 || fail "cannot change directory to /opt/cvc5"

log "Configuring an unrestricted cvc5 build."
./configure.sh unrestricted --prefix=/usr/local --name=build --auto-download

log "Building cvc5."
cd build || fail "cannot change directory to build"
make -j"$(nproc)"

log "Installing cvc5."
make install
ldconfig

log "Verifying cvc5."
cvc5 --version

CVC5_CONFIG="$(find /usr/local -type f -name cvc5Config.cmake -print -quit 2>/dev/null || true)"
if [ -z "$CVC5_CONFIG" ]; then
  log "ERROR: cvc5Config.cmake was not installed." >&2
  exit 1
fi

log "Done installing cvc5."
