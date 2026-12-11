#!/bin/bash -

set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

CVC5_VERSION="${CVC5_VERSION:-cvc5-1.5.0}"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing cvc5 '$CVC5_VERSION' from source."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Cloning cvc5."
git clone --depth 1 --branch "$CVC5_VERSION" \
  "${GITHUB_PROXY:-}https://github.com/cvc5/cvc5.git" /opt/cvc5

cd /opt/cvc5

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Configuring an unrestricted cvc5 build."
./configure.sh unrestricted --prefix=/usr/local --name=build --auto-download

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Building cvc5."
cd build
make -j"$(nproc)"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing cvc5."
make install
ldconfig

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Verifying cvc5."
cvc5 --version

CVC5_CONFIG="$(find /usr/local -type f -name cvc5Config.cmake -print -quit 2>/dev/null || true)"
if [ -z "$CVC5_CONFIG" ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: cvc5Config.cmake was not installed." >&2
  exit 1
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing cvc5."
