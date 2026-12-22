#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Python MCPs."

if [ -z "${VIRTUAL_ENV:-}" ] || [ ! -x "${VIRTUAL_ENV}/bin/python3" ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: VIRTUAL_ENV is not set up as an active venv." >&2
  exit 1
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Getting virtual environment site."
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
export VENV_SITE
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Virtual environment site is '$VENV_SITE'."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing MCP Packages: Resolving Github Proxy."
envsubst < /tmp/mcp.txt > /tmp/mcp_resolved.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing MCP Packages."
python3 -m pip install --no-input --no-cache-dir --default-timeout=300 --timeout=300 --retries=100 -r /tmp/mcp_resolved.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing offline papers skills."
/bin/bash /tmp/fix_papers_skills.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching maven-decoder MCP artifacts and methods."
/bin/bash /tmp/fix_maven_decoder.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Deduplicating sheetagent search results."
/bin/bash /tmp/fix_sheetagent_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Bounding papers MCP get_paper results."
/bin/bash /tmp/fix_papers_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the clangd-mcp-fix."
/bin/bash /tmp/fix_clangd_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the lean-mcp-fix."
/bin/bash /tmp/fix_lean_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the opencv-mcp-server fix."
/bin/bash /tmp/fix_opencv_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the jupymcp fix."
/bin/bash /tmp/fix_jupyter_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the sagemath-mcp-server fix."
/bin/bash /tmp/fix_sagemath_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the z3smt-mcp fix."
/bin/bash /tmp/fix_z3smt_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the julia-mcp session-deletion fix."
/bin/bash /tmp/fix_julia_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering VENV_SITE='$VENV_SITE'."
cd "$VENV_SITE"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now invoking the LaTeX MCP installer script."
/bin/bash /tmp/install_latex_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Returning to temp folder."
cd /tmp/

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now invoking the Sympy MCP installer script."
/bin/bash /tmp/install_sympy_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing the Scholar MCP server."
/bin/bash /tmp/install_scholar_mcp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Python MCPs."
