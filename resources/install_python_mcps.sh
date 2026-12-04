#!/bin/bash -

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Python MCPs."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing MCP Packages: Resolving Github Proxy."
envsubst < /tmp/mcp.txt > /tmp/mcp_resolved.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing MCP Packages."
python3 -m pip install --no-input --default-timeout=300 --timeout=300 --retries=100 -r /tmp/mcp_resolved.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the clangd-mcp-fix."
/bin/sh /tmp/fix_clangd_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the lean-mcp-fix."
/bin/sh /tmp/fix_lean_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now handling MCP-LaTeX-Server directly. First entering site-packages."
cd /home/user/venv/lib/python3.14/site-packages

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning the server."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/RobertoDure/mcp-latex-server.git"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it directly."
mv mcp-latex-server latex_server
pip install -e ./latex_server

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning Sympy mcp server."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/sdiehl/sympy-mcp.git" /tmp/sympy-mcp
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it."
pip install --no-cache-dir /tmp/sympy-mcp
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cleaning up."
rm -rf /tmp/sympy-mcp

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Python MCPs."
