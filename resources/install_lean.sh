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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): First downloading Glean4 from SJTU mirror."
curl -L "https://s3.jcloud.sjtu.edu.cn/899a892efef34b1b944a19981040f55b-oss01/elan/glean/releases/download/v0.1.19/glean_Linux_x86_64.tar.gz" -o /tmp/glean.tar.gz

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now unpacking glean."
tar -xf glean.tar.gz

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now updating glean."
./glean -update

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing elan."
./glean -install elan -version v4.2.4

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Updating 'PATH'."
export PATH="${HOME}/.elan/bin:${PATH}"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): PATH is now '$PATH'."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now updating elan."
elan self update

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
