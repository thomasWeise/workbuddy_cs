#!/bin/bash -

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
