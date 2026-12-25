#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Now installing Python MCPs."

if [ -z "${VIRTUAL_ENV:-}" ] || [ ! -x "${VIRTUAL_ENV}/bin/python3" ]; then
  log "ERROR: VIRTUAL_ENV is not set up as an active venv." >&2
  exit 1
fi

log "Getting virtual environment site."
VENV_SITE="$(venv_site)"
export VENV_SITE
log "Virtual environment site is '$VENV_SITE'."

log "Installing MCP Packages: Resolving Github Proxy."
envsubst < /tmp/mcp.txt > /tmp/mcp_resolved.txt

log "Now installing MCP Packages."
python3 -m pip install --no-input --no-cache-dir --default-timeout=300 --timeout=300 --retries=100 -r /tmp/mcp_resolved.txt

log "Installing offline papers skills."
/bin/bash /tmp/fix_papers_skills.sh

log "Patching maven-decoder MCP artifacts and methods."
/bin/bash /tmp/fix_maven_decoder.sh

log "Bounding papers MCP get_paper results."
/bin/bash /tmp/fix_papers_mcp.sh

log "Applying the clangd-mcp-fix."
/bin/bash /tmp/fix_clangd_mcp.sh

log "Applying the lean-mcp-fix."
/bin/bash /tmp/fix_lean_mcp.sh

log "Applying the opencv-mcp-server fix."
/bin/bash /tmp/fix_opencv_mcp.sh

log "Applying the jupymcp fix."
/bin/bash /tmp/fix_jupyter_mcp.sh

log "Applying the sagemath-mcp-server fix."
/bin/bash /tmp/fix_sagemath_mcp.sh

log "Applying the z3smt-mcp fix."
/bin/bash /tmp/fix_z3smt_mcp.sh

log "Applying the julia-mcp session-deletion fix."
/bin/bash /tmp/fix_julia_mcp.sh

log "Applying the mcp-server-git git_branch default fix."
/bin/bash /tmp/fix_mcp_server_git.sh

log "Entering VENV_SITE='$VENV_SITE'."
cd "$VENV_SITE" || fail "cannot change directory to $VENV_SITE"

log "Now invoking the LaTeX MCP installer script."
/bin/bash /tmp/install_latex_mcp.sh

log "Returning to temp folder."
cd /tmp/ || fail "cannot change directory to /tmp/"

log "Now invoking the Sympy MCP installer script."
/bin/bash /tmp/install_sympy_mcp.sh

log "Installing the Scholar MCP server."
/bin/bash /tmp/install_scholar_mcp.sh

log "Done installing Python MCPs."
