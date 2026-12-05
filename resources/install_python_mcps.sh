#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Python MCPs."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing MCP Packages: Resolving Github Proxy."
envsubst < /tmp/mcp.txt > /tmp/mcp_resolved.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing MCP Packages."
python3 -m pip install --no-input --no-cache-dir --default-timeout=300 --timeout=300 --retries=100 -r /tmp/mcp_resolved.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the clangd-mcp-fix."
/bin/bash /tmp/fix_clangd_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the lean-mcp-fix."
/bin/bash /tmp/fix_lean_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now handling MCP-LaTeX-Server directly. First entering site-packages."
VENV_SITE="$(/home/user/venv/bin/python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VENV_SITE='$VENV_SITE'."
cd "$VENV_SITE"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning the server."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/RobertoDure/mcp-latex-server.git"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it directly."
mv mcp-latex-server latex_server
pip install --no-cache-dir -e ./latex_server

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Returning to temp folder."
cd /tmp/

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning Sympy mcp server."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/sdiehl/sympy-mcp.git" /tmp/sympy-mcp
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it."
pip install --no-cache-dir /tmp/sympy-mcp
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cleaning up."
rm -rf /tmp/sympy-mcp

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Python MCPs."
