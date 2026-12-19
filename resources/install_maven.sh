#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now setting up Maven."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating Maven settings directory if it does not exist."
mkdir -p "${HOME}/.m2"
mkdir -p "${HOME}/.m2/repository"
if [ -L "${HOME}/.cache/maven-decoder-mcp/repository" ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: the legacy decoder cache path must not be a symlink." >&2
  exit 1
fi
mkdir -p "${HOME}/.cache/maven-decoder-mcp/repository"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Copying the Maven settings."
cp "/tmp/maven_settings.xml" "${HOME}/.m2/settings.xml"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering temp dir, just in case."
cd /tmp/

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up Maven."
mvn help:system

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done setting up Maven."
