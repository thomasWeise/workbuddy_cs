#!/usr/bin/env bash
# Idempotent fix for lean-mcp: give Lean a smaller thread stack (-s 512).
# Safe to run repeatedly; missing file / already patched / no matching text = no-op.

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the lean MCP server fixer script."

VENV_SITE="$(/home/user/venv/bin/python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VENV_SITE='$VENV_SITE'."
TARGET="$VENV_SITE/lean_mcp/server.py"
OLD='"lean", temp_path'
NEW='"lean", "-s", "512", temp_path'

# Nothing to do if the file is absent.
[ -f "$TARGET" ] || exit 0

# Nothing to do if the patch is already present.
grep -Fq -- "$NEW" "$TARGET" && exit 0

# Nothing to do if the expected text is not present.
grep -Fq -- "$OLD" "$TARGET" || exit 0

orig_mode=$(stat -c '%a' "$TARGET") || exit 1
changed_perm=0

restore_perm() {
  if [ "$changed_perm" -eq 1 ]; then
    chmod "$orig_mode" "$TARGET" || true
  fi
}
trap restore_perm EXIT

if [ ! -w "$TARGET" ]; then
  chmod u+w "$TARGET" || exit 1
  changed_perm=1
fi

sed -i "s|${OLD}|${NEW}|" "$TARGET"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the lean MCP server fixer script."
