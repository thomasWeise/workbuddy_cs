#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now setting up Maven."

# Be explicit about the home directory; Docker's USER instruction does not
# necessarily change the HOME environment variable inherited from the base image.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): We explicitly set HOME."
export HOME="/home/user"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating Maven settings directory if it does not exist."
mkdir -p "/home/user/.m2"
mkdir -p "/home/user/.m2/repository"
mkdir -p "/home/user/.cache/maven-decoder-mcp/repository"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Copying the Maven settings."
cp "/tmp/maven_settings.xml" "/home/user/.m2/settings.xml"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering temp dir, just in case."
cd /tmp/

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up Maven."
mvn help:system

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done setting up Maven."
