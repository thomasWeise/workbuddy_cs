#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Storm."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Cloning Storm from GitHub."
git clone -b stable --depth 1 "${GITHUB_PROXY:-}https://github.com/moves-rwth/storm.git" /opt/storm

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Create necessary directory."
mkdir -p /opt/storm/build

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering directory."
cd /opt/storm/build

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running cmake build."
cmake .. -DSTORM_LOAD_QVBS=ON

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running make build."
make -j"$(nproc)" binaries

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating soft links."
ln -sf /opt/storm/build/bin/storm /usr/local/bin/storm

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Verifying Storm version."
storm --version
storm --qvbs crowds || true

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Storm."
