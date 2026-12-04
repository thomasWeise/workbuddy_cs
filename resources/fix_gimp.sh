#!/usr/bin/env bash
# One-time, idempotent setup: make GIMP Python plug-ins use /home/user/venv.
# Run as root: the plug-in files below are owned by root.
# The symlink step is harmless as user, but the shebang update needs root.

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the GIMP fixer script."

VENV_SITE="$(/home/user/venv/bin/python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VENV_SITE='$VENV_SITE'."
SYS_SITE="/usr/lib/python3/dist-packages"

ensure_link() {
  name="$1"
  src="$SYS_SITE/$name"
  dst="$VENV_SITE/$name"

  # Missing source or destination directory: nothing to do.
  [ -d "$src" ] || return 0
  [ -d "$VENV_SITE" ] || return 0

  # Never overwrite an existing file, directory, or symlink.
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    # If it is our link, still fix ownership if a previous root run changed it.
    if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
      if [ "$(stat -c '%U:%G' -- "$dst")" != "user:user" ]; then
        chown -h user:user "$dst" || return 1
      fi
    fi
    return 0
  fi

  ln -s "$src" "$dst" || return 1
  # A root run must not leave a root-owned link under /home/user.
  chown -h user:user "$dst" || return 1
}

ensure_link gi || exit 1
ensure_link cairo || exit 1

OLD='#!/usr/bin/env python3'
NEW='#!/home/user/venv/bin/python3'

DIRS=(
  /usr/lib/gimp
  /usr/lib/x86_64-linux-gnu/gimp
)

for dir in "${DIRS[@]}"; do
  # Missing directory: nothing to do.
  [ -d "$dir" ] || continue

  while IFS= read -r -d '' file; do
    # Only touch files whose first line is exactly the old shebang.
    first=$(head -n 1 "$file" 2>/dev/null) || continue
    [ "$first" = "$OLD" ] || continue

    # Remember the original mode; grant write permission only if needed.
    orig_mode=$(stat -c '%a' "$file" 2>/dev/null) || continue
    changed_mode=0
    if [ ! -w "$file" ]; then
      chmod u+w "$file" || continue
      changed_mode=1
    fi

    # sed does the only content change.
    rc=0
    sed -i "1s|^$OLD\$|$NEW|" "$file" || rc=$?

    # Always restore the original permissions.
    if [ "$changed_mode" -eq 1 ]; then
      chmod "$orig_mode" "$file" || rc=1
    fi

    [ "$rc" -eq 0 ] || exit "$rc"
  done < <(find "$dir" -type f -name '*.py' -print0)
done


echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Finished with the GIMP fixer script."
exit 0
