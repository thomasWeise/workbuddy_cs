#!/usr/bin/env bash
# Idempotent fix for lean-mcp: give Lean a smaller thread stack (-s 512).
# Safe to run repeatedly; missing file / already patched / no matching text = no-op.

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the lean MCP server fixer script."

TARGET="/home/user/venv/lib/python3.14/site-packages/lean_mcp/server.py"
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
