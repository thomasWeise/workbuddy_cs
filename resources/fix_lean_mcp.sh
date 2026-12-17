#!/usr/bin/env bash
# Idempotent fix for lean-mcp: give Lean a smaller thread stack (-s 512).
# Safe to run repeatedly; missing file / already patched / no matching text = no-op.

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the lean MCP server fixer script."

TARGET="$VENV_SITE/lean_mcp/server.py"
OLD='"lean", temp_path'
NEW='"lean", "-s", "512", "-j", "1", temp_path'

# Fail if the file does not exist.
[ -f "$TARGET" ] || fail "lean-mcp server.py not found at $TARGET"

# Fail if the patch is already present or the expected text has changed.
grep -Fq -- "$NEW" "$TARGET" && fail "lean-mcp -s 512 patch already present; review/remove this fix"
grep -Fq -- "$OLD" "$TARGET" || fail "lean-mcp 'lean, temp_path' pattern missing; upstream changed"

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
grep -Fq -- "$NEW" "$TARGET" || fail "lean-mcp patch did not land"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done with the lean MCP server fixer script."
