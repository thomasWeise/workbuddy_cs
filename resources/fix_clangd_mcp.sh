#!/usr/bin/env bash
# Replace the clangd --check invocation in clangd_mcp/server.py with the
# attached-value form required by clangd 22. No-ops if the file or the
# original line is absent. If the file is not writable, owner write
# permission is temporarily added and the original mode is restored.

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the clangd MCP server fixer script."

VENV_SITE="$(/home/user/venv/bin/python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VENV_SITE='$VENV_SITE'."
TARGET="$VENV_SITE/clangd_mcp/server.py"
OLD='cmd = [clangd, "--check", file_path]'

[ -f "$TARGET" ] || exit 0
grep -qF -- "$OLD" "$TARGET" || exit 0

PERMS_CHANGED=0
ORIG_MODE=""

restore_perms() {
  if [ "$PERMS_CHANGED" -eq 1 ]; then
    chmod "$ORIG_MODE" "$TARGET" 2>/dev/null || true
  fi
}
trap restore_perms EXIT

if [ ! -w "$TARGET" ]; then
  ORIG_MODE=$(stat -c '%a' "$TARGET")
  chmod u+w "$TARGET"
  PERMS_CHANGED=1
fi

sed -i 's|cmd = \[clangd, "--check", file_path\]|cmd = [clangd, f"--check={file_path}"]|' "$TARGET"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done with the clangd MCP server fixer script."
