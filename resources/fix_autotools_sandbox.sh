#!/usr/bin/env bash
# Install a wrapper that runs Autotools with native file-deletion utilities.
# WorkBuddy's safe-delete shims intercept rm/rmdir/unlink and can break the
# many small temporary-file removals performed by configure and libtool.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

MARKER="fix_autotools_sandbox.sh: native rm wrapper"

USER_ACCOUNT=user
USER_HOME="$(getent passwd "$USER_ACCOUNT" | cut -d: -f6)"
[ -n "$USER_HOME" ] && [ -d "$USER_HOME" ] \
  || fail "home directory of user '$USER_ACCOUNT' could not be determined"

BINDIR="${WB_SANDBOX_TOOLS_BINDIR:-${USER_HOME}/.local/bin}"
LIBEXEC="${WB_SANDBOX_TOOLS_LIBEXEC:-${USER_HOME}/.local/libexec/wb-sandbox-tools}"
NATIVE_BIN="${LIBEXEC}/native-bin"
WRAPPER="${BINDIR}/wb-autotools"

for name in rm rmdir unlink; do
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

grep -Fq "$MARKER" "$WRAPPER" || fail "wb-autotools launcher marker missing"
grep -Fq "PATH=\"$NATIVE_BIN:" "$WRAPPER" \
  || fail "wb-autotools launcher does not prepend the native bin directory"

RESOLVED_RM="$("$WRAPPER" /bin/sh -c 'command -v rm')" \
  || fail "wb-autotools smoke test could not resolve rm"
[ "$RESOLVED_RM" = "$NATIVE_BIN/rm" ] \
  || fail "wb-autotools resolves rm to '$RESOLVED_RM', expected '$NATIVE_BIN/rm'"

log "OK: native rm wrapper installed at $WRAPPER."
