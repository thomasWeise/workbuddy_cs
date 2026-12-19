#!/usr/bin/env bash

# One-time, fail-visible setup: make GIMP Python plug-ins use ${VIRTUAL_ENV}.
# Run as root: the plug-in files below are owned by root.
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if an uninitialized variable is used
set -o errexit   # set -e : exit the script if any statement returns a non-true value

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ "$(id -u)" -eq 0 ] || fail "fix_gimp.sh must run as root"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the GIMP fixer script."

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VENV_SITE='$VENV_SITE'."
SYS_SITE="/usr/lib/python3/dist-packages"
PATCHED=0

ensure_link() {
  name="$1"
  src="$SYS_SITE/$name"
  dst="$VENV_SITE/$name"

  [ -d "$src" ] || fail "GIMP dependency source missing: $src"
  [ -d "$VENV_SITE" ] || fail "venv site-packages missing: $VENV_SITE"

  # If something already exists, accept only our own symlink.
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
      # Correct symlink: fix ownership if needed, but do not fail.
      if [ "$(stat -c '%U:%G' -- "$dst")" != "user:user" ]; then
        chown -h user:user "$dst" || fail "could not fix ownership of $dst"
        PATCHED=1
      fi
      return 0
    fi
    fail "unexpected existing path where GIMP symlink was expected: $dst"
  fi

  ln -s "$src" "$dst" || fail "could not create symlink $dst"
  chown -h user:user "$dst" || fail "could not set ownership of $dst"
  PATCHED=1
}

ensure_link gi
ensure_link cairo

OLD='#!/usr/bin/env python3'
NEW="#!${VIRTUAL_ENV}/bin/python3"

CANDIDATES=(
  /usr/lib/gimp
  /usr/lib/x86_64-linux-gnu/gimp
)

DIRS=()
for dir in "${CANDIDATES[@]}"; do
  if [ -d "$dir" ]; then
    DIRS+=("$dir")
  fi
done
[ "${#DIRS[@]}" -gt 0 ] || fail "no GIMP plug-in directory found in ${CANDIDATES[*]}"

for dir in "${DIRS[@]}"; do

  while IFS= read -r -d '' file; do
    first="$(head -n 1 "$file" 2>/dev/null)" || fail "could not read first line of $file"

    # Already patched by this fix: do not fail per file; the final PATCHED
    # check handles the "nothing left to patch" case.
    if [ "$first" = "$NEW" ]; then
      continue
    fi

    # Unrelated shebang: ignore this file.
    [ "$first" = "$OLD" ] || continue

    orig_mode="$(stat -c '%a' "$file" 2>/dev/null)" || fail "could not stat $file"
    changed_mode=0
    if [ ! -w "$file" ]; then
      chmod u+w "$file" || fail "could not grant write permission on $file"
      changed_mode=1
    fi

    rc=0
    sed -i "1s|^$OLD\$|$NEW|" "$file" || rc=$?

    if [ "$changed_mode" -eq 1 ]; then
      chmod "$orig_mode" "$file" || rc=1
    fi

    [ "$rc" -eq 0 ] || fail "failed to patch shebang in $file"
    PATCHED=1
  done < <(find "$dir" -type f -name '*.py' -print0)
done

[ "$PATCHED" -eq 1 ] || fail "no GIMP files were patched; review/remove this fix"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Finished with the GIMP fixer script."
exit 0
