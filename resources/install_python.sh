#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Python and Python packages."

# Be explicit about the home directory; Docker's USER instruction does not
# necessarily change the HOME environment variable inherited from the base image.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): We explicitly set HOME."
export HOME="/home/user"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating virtual environment directory '/home/user/venv'."
mkdir -p "/home/user/venv"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up virtual environment."
python3 -m venv --upgrade-deps --symlinks "/home/user/venv"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Activating virtual environment."
. "/home/user/venv/bin/activate"

# Do not keep wheel archives: on a 20+ GiB image the pip cache alone can cost
# several GiB of runner disk and final image size. This applies to child scripts
# (MCP and NLP installs) as well.
export PIP_NO_CACHE_DIR=1

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing pip Packages."
python3 -m pip install --no-input --no-cache-dir --default-timeout=300 --timeout=300 --retries=100 -r /tmp/requirements.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing MCP packages."
/bin/bash /tmp/install_python_mcps.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing NLP packages."
/bin/bash /tmp/install_nlp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Force-installing the right sphinx-autodoc-typehints package."
python3 -m pip install --no-input --no-cache-dir --force-reinstall --no-deps --default-timeout=300 --timeout=300 --retries=100 -r /tmp/requirements_force.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Removing pip caches."
rm -rf /home/user/.cache/pip /home/user/.cache/uv /home/user/.cache/huggingface /home/user/.cache/torch /home/user/.cache/stanza || true

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Deactivating virtual environment."
deactivate

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Python and Python packages."
