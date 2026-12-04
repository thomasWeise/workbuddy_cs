#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing a local Julia toolchain."
if [ "$(id -un)" != "user" ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: install_julia.sh must run as user 'user'." >&2
  exit 1
fi

# Be explicit about the home directory; Docker's USER instruction does not
# necessarily change the HOME environment variable inherited from the base image.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): We explicitly set HOME and PATH."
export HOME="/home/user"
export PATH="${HOME}/.juliaup/bin:${PATH}"

# juliaup is the official Julia installer and version manager. With
# --add-to-path=no it does not edit shell startup files; the image ENV handles PATH.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading and executing the Julia setup."
curl -fsSL https://install.julialang.org \
  | sh -s -- --yes --add-to-path=no

# Make the shims visible in this shell.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Make the shims visible in this shell."
hash -r

# The installer currently defaults to the "release" channel. JULIA_VERSION is
# supplied by the Dockerfile so that builds are reproducible, so explicitly add
# and select that exact version.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up Julia Channel."
JULIA_CHANNEL="${JULIA_VERSION:-release}"
if [ "$JULIA_CHANNEL" != "release" ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Selecting Julia ${JULIA_CHANNEL}."
  "${HOME}/.juliaup/bin/juliaup" add "${JULIA_CHANNEL}"
  "${HOME}/.juliaup/bin/juliaup" default "${JULIA_CHANNEL}"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installed Julia version:"
julia --version

# Install a small set of packages useful for numerical verification.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing Julia verification packages."
julia -e 'using Pkg; Pkg.add(["IntervalArithmetic", "Nemo", "JuMP", "Revise", "TestEnv"])'

# Install the lightweight Python MCP server that manages persistent Julia
# sessions. Clone it to a user-owned, stable location and launch it with the
# compatibility launcher, because it imports the mcp 1.x FastMCP API.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now we install a Julia MCP server."
JULIA_MCP_DIR="${HOME}/.local/share/julia-mcp"
JULIA_MCP_COMMIT="06e83b1569a736f16a3c58f4b39e44fc33ad28bb"
mkdir -p "${HOME}/.local/share"
if [ ! -d "${JULIA_MCP_DIR}/.git" ]; then
  rm -rf "${JULIA_MCP_DIR}"
  mkdir -p "${JULIA_MCP_DIR}"
  git -C "${JULIA_MCP_DIR}" init
  git -C "${JULIA_MCP_DIR}" remote add origin \
    "${GITHUB_PROXY:-}https://github.com/aplavin/julia-mcp.git"
  git -C "${JULIA_MCP_DIR}" fetch --depth 1 origin "${JULIA_MCP_COMMIT}"
  git -C "${JULIA_MCP_DIR}" checkout --detach FETCH_HEAD
else
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): julia-mcp is already present; keeping it."
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Julia installation complete."
