#!/bin/bash -

# Complete sympy-mcp installation and fail-visible repair.
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if an uninitialized variable is used
set -o errexit   # set -e : exit the script if any statement returns a non-true value

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${VIRTUAL_ENV}/bin/python3"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"
VENV_SITE="$("$PYTHON" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Sympy MCP."
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering temp folder."
cd /tmp/

SRC="/tmp/sympy-mcp"
if [ -e "$SRC" ] || [ -L "$SRC" ]; then
  fail "$SRC already exists; remove the stale clone before rebuilding"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning Sympy mcp server."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/sdiehl/sympy-mcp.git" "$SRC"

# Do the fail-fast fix before installing.
SERVER="$SRC/server.py"
[ -f "$SERVER" ] || fail "sympy-mcp server.py not found at $SERVER"
grep -Fq 'logger = logging.getLogger(__name__)' "$SERVER" \
  || fail "sympy-mcp logger setup missing; upstream changed"
grep -Fq 'print("Starting MCP server with stdio transport")' "$SERVER" \
  || fail "stdout print pattern missing; upstream fixed or changed it, review/remove this patch"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Routing SymPy MCP diagnostics away from stdout."
"$PYTHON" - "$SERVER" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
old = '        print("Starting MCP server with stdio transport")'
new = '        logger.info("Starting MCP server with stdio transport")'
if old not in text:
    raise SystemExit("FAIL: exact stdout print pattern not found in source")
path.write_text(text.replace(old, new, 1), encoding="utf-8")
PY

grep -Fq 'logger.info("Starting MCP server with stdio transport")' "$SERVER" \
  || fail "stdout patch did not land in source"
if grep -Fq 'print("Starting MCP server with stdio transport")' "$SERVER"; then
  fail "old stdout print still present in source"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it."
"$PYTHON" -m pip install --no-cache-dir "$SRC"

# Verify the installed copy too, not only the source tree.
INSTALLED_SERVER="$VENV_SITE/server.py"
[ -f "$INSTALLED_SERVER" ] || fail "installed sympy-mcp server.py not found at $INSTALLED_SERVER"
grep -Fq 'logger.info("Starting MCP server with stdio transport")' "$INSTALLED_SERVER" \
  || fail "stdout patch missing in installed server.py"
if grep -Fq 'print("Starting MCP server with stdio transport")' "$INSTALLED_SERVER"; then
  fail "old stdout print still present in installed server.py"
fi

COMMIT="$(git -C "$SRC" rev-parse HEAD)"
printf '%s' "$COMMIT" > "${HOME}/.sympy_mcp_commit"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cleaning up."
rm -rf "$SRC"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Sympy MCP."
