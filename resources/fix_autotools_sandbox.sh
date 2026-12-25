#!/usr/bin/env bash
# Install a wrapper that runs Autotools with native file-deletion utilities.
# WorkBuddy's safe-delete shims intercept rm/rmdir/unlink and can break the
# many small temporary-file removals performed by configure and libtool.
# Command wrappers and a BASH_ENV helper make this behavior the default.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

MARKER="fix_autotools_sandbox.sh: native rm wrapper"
BASH_ENV_MARKER="fix_autotools_sandbox.sh: automatic wb-autotools BASH_ENV"

USER_ACCOUNT=user
USER_HOME="$(getent passwd "$USER_ACCOUNT" | cut -d: -f6)"
[ -n "$USER_HOME" ] && [ -d "$USER_HOME" ] \
  || fail "home directory of user '$USER_ACCOUNT' could not be determined"

BINDIR="${WB_SANDBOX_TOOLS_BINDIR:-${USER_HOME}/.local/bin}"
LIBEXEC="${WB_SANDBOX_TOOLS_LIBEXEC:-${USER_HOME}/.local/libexec/wb-sandbox-tools}"
NATIVE_BIN="${LIBEXEC}/native-bin"
WRAPPER="${BINDIR}/wb-autotools"
BASH_ENV_HELPER="${LIBEXEC}/wb-autotools-bash-env.sh"
AUTOTOOLS_COMMANDS=(autoreconf automake aclocal autoheader autoconf libtoolize libtool)

for name in rm rmdir unlink "${AUTOTOOLS_COMMANDS[@]}"; do
  [ -x "/usr/bin/$name" ] || fail "native /usr/bin/$name is missing"
done

log "Installing native rm wrapper in $NATIVE_BIN."
install -d -m 0755 "$BINDIR" "$LIBEXEC" "$NATIVE_BIN"
if [ "$(id -u)" -eq 0 ]; then
  chown "$USER_ACCOUNT:$USER_ACCOUNT" "$BINDIR" "$LIBEXEC" "$NATIVE_BIN"
fi

for name in rm rmdir unlink; do
  cp -f "/usr/bin/$name" "$NATIVE_BIN/$name"
  chmod 0755 "$NATIVE_BIN/$name"
  cmp -s "/usr/bin/$name" "$NATIVE_BIN/$name" \
    || fail "native copy of $name does not match /usr/bin/$name"
done

cat > "$WRAPPER" <<EOF
#!/bin/sh
# $MARKER
set -e
unset -f rm rmdir unlink 2>/dev/null || true
unset BASH_ENV 2>/dev/null || true
PATH="$NATIVE_BIN:\$PATH"
export PATH
[ "\$#" -gt 0 ] || { echo "usage: wb-autotools COMMAND [ARGS]" >&2; exit 2; }
exec "\$@"
EOF
chmod 0755 "$WRAPPER"

for name in "${AUTOTOOLS_COMMANDS[@]}"; do
  cat > "${BINDIR}/${name}" <<EOF
#!/bin/sh
# $MARKER
exec "$WRAPPER" "/usr/bin/$name" "\$@"
EOF
  chmod 0755 "${BINDIR}/${name}"
done

# WorkBuddy keeps an already-set BASH_ENV and only injects its own when unset.
# The cs Dockerfile sets BASH_ENV to this helper, so the base image's start
# scripts stay untouched.
# The helper restores WorkBuddy's shell runtime before activating native rm.
cat > "$BASH_ENV_HELPER" <<EOF
# $BASH_ENV_MARKER
# Sourced via BASH_ENV for every bash subprocess launched by WorkBuddy.
# Restore WorkBuddy's original shell-runtime environment first.
# Autotools commands then activate the native deletion utilities used by wb-autotools.
# Other commands keep WorkBuddy's safe-delete shims unchanged.
__wb_orig_bash_env="\${WB_ORIGINAL_BASH_ENV:-/opt/WorkBuddy/resources/app.asar.unpacked/cli/vendor/sandbox-center-runtime-kit/shim/shell-runtime-bash-env.sh}"
if [ -n "\$__wb_orig_bash_env" ] && [ -f "\$__wb_orig_bash_env" ]; then
  # shellcheck source=/dev/null
  . "\$__wb_orig_bash_env"
fi
unset __wb_orig_bash_env

case " \${BASH_EXECUTION_STRING:-} " in
  *" autoreconf "*|*" automake "*|*" aclocal "*|*" autoheader "*|*" autoconf "*|*" libtoolize "*|*" libtool "*|*" ./configure "*|*" /configure "*|*" configure "*|*" wb-autotools "*|*" make "*)
    unset -f rm rmdir unlink 2>/dev/null || true
    PATH="$NATIVE_BIN:\$PATH"
    export PATH
    ;;
esac
EOF
chmod 0644 "$BASH_ENV_HELPER"

grep -Fq "$MARKER" "$WRAPPER" || fail "wb-autotools launcher marker missing"
grep -Fq "PATH=\"$NATIVE_BIN:" "$WRAPPER" \
  || fail "wb-autotools launcher does not prepend the native bin directory"
grep -Fq "$BASH_ENV_MARKER" "$BASH_ENV_HELPER" \
  || fail "wb-autotools BASH_ENV helper marker missing"

RESOLVED_RM="$("$WRAPPER" /bin/sh -c 'command -v rm')" \
  || fail "wb-autotools smoke test could not resolve rm"
[ "$RESOLVED_RM" = "$NATIVE_BIN/rm" ] \
  || fail "wb-autotools resolves rm to '$RESOLVED_RM', expected '$NATIVE_BIN/rm'"

for name in "${AUTOTOOLS_COMMANDS[@]}"; do
  WRAPPER_PATH="${BINDIR}/${name}"
  grep -Fq "$MARKER" "$WRAPPER_PATH" || fail "autotools wrapper '$name' marker missing"
  "$WRAPPER_PATH" --version >/dev/null 2>&1 \
    || fail "autotools wrapper '$name' failed its version smoke test"
done

log "OK: native rm wrapper, autotools launchers and BASH_ENV helper installed at $WRAPPER."
