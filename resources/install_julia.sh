#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Now installing a local Julia toolchain."
if [ "$(id -un)" != "user" ]; then
  log "ERROR: install_julia.sh must run as user 'user'." >&2
  exit 1
fi

log "We explicitly set PATH."
export PATH="${HOME}/.juliaup/bin:${PATH}"

# juliaup is the official Julia installer and version manager.
# With --add-to-path=no it does not edit shell startup files.
# The image ENV handles PATH.
log "Downloading and executing the Julia setup."
curl -fsSL https://install.julialang.org \
  | sh -s -- --yes --add-to-path=no

# Make the shims visible in this shell.
log "Make the shims visible in this shell."
hash -r

# The installer currently defaults to the "release" channel.
# JULIA_VERSION is supplied by the Dockerfile so that builds are reproducible.
# Explicitly add and select that exact version.
log "Setting up Julia Channel."
JULIA_CHANNEL="${JULIA_VERSION:-release}"
if [ "$JULIA_CHANNEL" != "release" ]; then
  log "Selecting Julia ${JULIA_CHANNEL}."
  "${HOME}/.juliaup/bin/juliaup" add "${JULIA_CHANNEL}"
  "${HOME}/.juliaup/bin/juliaup" default "${JULIA_CHANNEL}"
fi

log "Installed Julia version:"
julia --version

# Install a small set of packages useful for numerical verification.
log "Installing Julia verification packages."
julia -e 'using Pkg; Pkg.add(["IntervalArithmetic", "Nemo", "JuMP", "Revise", "TestEnv"])'

# Install the lightweight Python MCP server that manages persistent Julia
# sessions.
# Clone it to a user-owned, stable location and launch it with the compatibility
# launcher, because it imports the mcp 1.x FastMCP API.
log "Now we install a Julia MCP server."
JULIA_MCP_DIR="${HOME}/.local/share/julia-mcp"
mkdir -p "${HOME}/.local/share"
if [ ! -d "${JULIA_MCP_DIR}/.git" ]; then
  rm -rf "${JULIA_MCP_DIR}"
  mkdir -p "${JULIA_MCP_DIR}"
  git -C "${JULIA_MCP_DIR}" init
  git -C "${JULIA_MCP_DIR}" remote add origin \
    "$(github_proxy_url "https://github.com/aplavin/julia-mcp.git")"
  git -C "${JULIA_MCP_DIR}" fetch --depth 1 origin "${JULIA_MCP_COMMIT}"
  git -C "${JULIA_MCP_DIR}" checkout --detach FETCH_HEAD
else
  log "julia-mcp is already present; keeping it."
fi

log "Julia installation complete."
