#!/bin/bash -

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Python and Python packages."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating virtual environment directory '/home/user/venv'."
mkdir -p "/home/user/venv"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up virtual environment."
python3 -m venv --upgrade-deps --symlinks "/home/user/venv"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Activating virtual environment."
. "/home/user/venv/bin/activate"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing pip Packages."
python3 -m pip install --no-input --default-timeout=300 --timeout=300 --retries=100 -r /tmp/requirements.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing MCP packages."
/bin/bash /tmp/install_python_mcps.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing NLP packages."
/bin/bash /tmp/install_nlp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Deactivating virtual environment."
deactivate

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Python and Python packages."
