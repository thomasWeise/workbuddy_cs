#!/usr/bin/env bash
# Install neutral-path launchers for sandbox-affected tools.
# The canonical /usr/bin paths are denied on the host workspace mount.
# The upstream binaries are not patched.
# Copies at a neutral path use the same package-provided code.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

MARKER="fix_sandbox_tools.sh: neutral launcher"

SYSTEM_QPDF=/usr/bin/qpdf
SYSTEM_GS=/usr/bin/gs
[ -x "$SYSTEM_QPDF" ] || fail "expected qpdf binary '$SYSTEM_QPDF' is missing"
[ -x "$SYSTEM_GS" ] || fail "expected Ghostscript binary '$SYSTEM_GS' is missing"

USER_ACCOUNT=user
USER_HOME="$(getent passwd "$USER_ACCOUNT" | cut -d: -f6)"
[ -n "$USER_HOME" ] && [ -d "$USER_HOME" ] \
  || fail "home directory of user '$USER_ACCOUNT' could not be determined"

BINDIR="${WB_SANDBOX_TOOLS_BINDIR:-${USER_HOME}/.local/bin}"
LIBEXEC="${WB_SANDBOX_TOOLS_LIBEXEC:-${USER_HOME}/.local/libexec/wb-sandbox-tools}"

log "Installing neutral qpdf and Ghostscript launchers in $BINDIR."
install -d -m 0755 "$BINDIR" "$LIBEXEC"

if [ "$(id -u)" -eq 0 ]; then
  chown "$USER_ACCOUNT:$USER_ACCOUNT" "$BINDIR" "$LIBEXEC"
fi

cp -f "$SYSTEM_QPDF" "$LIBEXEC/qpdf"
cp -f "$SYSTEM_GS" "$LIBEXEC/gs"
chmod 0755 "$LIBEXEC/qpdf" "$LIBEXEC/gs"
cmp -s "$SYSTEM_QPDF" "$LIBEXEC/qpdf" \
  || fail "neutral qpdf copy does not match $SYSTEM_QPDF"
cmp -s "$SYSTEM_GS" "$LIBEXEC/gs" \
  || fail "neutral Ghostscript copy does not match $SYSTEM_GS"

cat > "$BINDIR/qpdf" <<EOF
#!/bin/sh
# $MARKER
exec "$LIBEXEC/qpdf" "\$@"
EOF
cat > "$BINDIR/gs" <<EOF
#!/bin/sh
# $MARKER
exec "$LIBEXEC/gs" "\$@"
EOF
chmod 0755 "$BINDIR/qpdf" "$BINDIR/gs"

grep -Fq "$MARKER" "$BINDIR/qpdf" || fail "qpdf launcher marker missing"
grep -Fq "$MARKER" "$BINDIR/gs" || fail "Ghostscript launcher marker missing"
grep -Fq "exec \"$LIBEXEC/qpdf\"" "$BINDIR/qpdf" \
  || fail "qpdf launcher does not target the neutral binary"
grep -Fq "exec \"$LIBEXEC/gs\"" "$BINDIR/gs" \
  || fail "Ghostscript launcher does not target the neutral binary"

PATH="$BINDIR:$PATH" qpdf --version >/dev/null 2>&1 \
  || fail "neutral qpdf launcher failed its smoke test"
PATH="$BINDIR:$PATH" gs --version >/dev/null 2>&1 \
  || fail "neutral Ghostscript launcher failed its smoke test"

log "OK: neutral qpdf and Ghostscript launchers installed."
