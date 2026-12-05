#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Lean."

# Be explicit about the home directory; Docker's USER instruction does not
# necessarily change the HOME environment variable inherited from the base image.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): We explicitly set HOME."
export HOME="/home/user"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering temp directory."
cd /tmp/


GLEAN_ASSET="glean_Linux_x86_64.tar.gz"
GLEAN_URLS=(
  "${GITHUB_PROXY:-}https://github.com/alissa-tung/glean/releases/download/${GLEAN_VERSION}/${GLEAN_ASSET}"
  "https://s3.jcloud.sjtu.edu.cn/899a892efef34b1b944a19981040f55b-oss01/elan/glean/releases/download/${GLEAN_VERSION}/${GLEAN_ASSET}"
)

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading Glean ${GLEAN_VERSION}."
glean_downloaded=no
for glean_url in "${GLEAN_URLS[@]}"; do
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Trying '$glean_url'."
  if curl -fsSL -o /tmp/glean.tar.gz "$glean_url"; then
    glean_downloaded=yes
    break
  fi
done
if [ "$glean_downloaded" != "yes" ] || [ ! -s /tmp/glean.tar.gz ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: could not download Glean ${GLEAN_VERSION}." >&2
  exit 1
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now unpacking glean."
tar -xf glean.tar.gz

# Do not run 'glean -update' here. We intentionally use the Glean version pinned
# in the Dockerfile. Glean's self-update can try to write a new binary to
# $HOME/.elan/bin before elan has been installed and that directory exists,
# which makes Glean panic with "no such file or directory".
#
## echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now updating glean."
## ./glean -update

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating the elan bin directory."
mkdir -p "${HOME}/.elan/bin"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing elan $ELAN_VERSION."
./glean -install elan -version "$ELAN_VERSION"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Updating 'PATH'."
export PATH="${HOME}/.elan/bin:${PATH}"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): PATH is now '$PATH'."

# We do not run 'elan self update' either. The elan version is pinned in the
# Dockerfile, so another external self-update during the build is unnecessary.
## echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now updating elan."
## elan self update

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing elan toolchain."
elan toolchain install "${LEAN_VERSION}"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now setting default tool chain."

elan default "${LEAN_VERSION}"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Printing versions."
lean --version
lake --version

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering user's home directory."
cd "/home/user"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading mathlib4 from a (potentially domestic) git mirror."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/leanprover-community/mathlib4"
cd mathlib4

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Loading cached mathlib4."
lake exe cache get

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Building mathlib4."
lake build

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Lean."
