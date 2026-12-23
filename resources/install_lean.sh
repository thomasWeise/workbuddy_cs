#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Now installing Lean."

log "Entering temp directory."
cd /tmp/ || fail "cannot change directory to /tmp/"


# Install elan directly from its pinned release instead of going through Glean.
# Glean v0.1.19 runs an unconditional mirror-list lookup (GetLatestVersion)
# before *any* command; a DNS timeout to s3.jcloud.sjtu.edu.cn makes it panic,
# which is what failed the publish verification build.
# A direct curl download treats the same timeout as an ordinary failure and
# falls through to the next URL.
# Glean had no flag or environment variable to skip that lookup.
#
# The SJTU mirror is tried first so builds inside China never need GitHub.
# The GitHub fallback uses ${GITHUB_PROXY} exactly like the other downloads in
# this script; when the proxy is empty the URL is used directly.
ELAN_ASSET="elan-x86_64-unknown-linux-gnu.tar.gz"
ELAN_SHA256="797beeb1244d07a6887942f85b32b5c03339c5a69adbb24ffa6ca747eb6bd5e4"
ELAN_URLS=(
  "https://mirror.sjtu.edu.cn/elan/elan/releases/download/${ELAN_VERSION}/${ELAN_ASSET}"
  "${GITHUB_PROXY:-}https://github.com/leanprover/elan/releases/download/${ELAN_VERSION}/${ELAN_ASSET}"
)

log "Downloading elan ${ELAN_VERSION}."
elan_downloaded=no
for elan_url in "${ELAN_URLS[@]}"; do
  log "Trying '$elan_url'."
  if curl -fsSL --connect-timeout 20 --max-time 300 -o /tmp/elan.tar.gz "$elan_url"; then
    elan_downloaded=yes
    break
  fi
done
if [ "$elan_downloaded" != "yes" ] || [ ! -s /tmp/elan.tar.gz ]; then
  log "ERROR: could not download elan ${ELAN_VERSION}." >&2
  exit 1
fi

log "Verifying the elan archive checksum."
if ! echo "${ELAN_SHA256}  /tmp/elan.tar.gz" | sha256sum -c -; then
  log "ERROR: elan archive checksum mismatch." >&2
  exit 1
fi

log "Now unpacking elan."
tar -xzf /tmp/elan.tar.gz -C /tmp/

log "Creating the elan bin directory."
mkdir -p "${HOME}/.elan/bin"

log "Now installing elan $ELAN_VERSION."
# elan-init is the multicall installer shipped in the pinned elan release; it
# copies itself to ${HOME}/.elan/bin/elan. --default-toolchain none keeps this
# step offline -- the Lean toolchain is installed explicitly just below.
# --no-modify-path avoids editing shell profiles: the image sets PATH itself.
/tmp/elan-init -y --no-modify-path --default-toolchain none

log "Updating 'PATH'."
export PATH="${HOME}/.elan/bin:${PATH}"
log "PATH is now '$PATH'."

# We do not run 'elan self update' either.
# The elan version is pinned in the Dockerfile, so another external self-update
# during the build is unnecessary.
## echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now updating elan."
## elan self update

log "Now installing elan toolchain."
elan toolchain install "${LEAN_VERSION}"

log "Now setting default tool chain."

elan default "${LEAN_VERSION}"
log "Printing versions."
lean --version
lake --version

log "Entering user's home directory."
cd "${HOME}" || fail "cannot change directory to ${HOME}"

log "Downloading mathlib4 from a (potentially domestic) git mirror."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/leanprover-community/mathlib4"
cd mathlib4 || fail "cannot change directory to mathlib4"

log "Loading cached mathlib4."
lake exe cache get

log "Building mathlib4."
# Lake 5 (Lean 4.37) removed -j/--jobs.
# The mathlib cache was just fetched, so use the default scheduler.
# No forced single-job build is possible.
lake build

log "Done installing Lean."
