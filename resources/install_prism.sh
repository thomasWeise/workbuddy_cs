#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing PRISM."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Cloning PRISM from GitHub."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/prismmodelchecker/prism.git" /opt/prism

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering working directory."
cd /opt/prism/prism

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Invoking make build."
make -j"$(nproc)"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Invoking make test."
make test

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating soft links."
ln -sf /opt/prism/prism/bin/prism /usr/local/bin/prism

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Printing the PRISM version."
prism -version

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing PRISM."
