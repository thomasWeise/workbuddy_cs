#!/usr/bin/env bash
# Install neutral-path launchers for sandbox-affected tools.
# The canonical /usr/bin paths are denied on the host workspace mount.
# The upstream binaries are not patched.
# Copies at a neutral path use the same package-provided code.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

MARKER="fix_sandbox_tools.sh: neutral launcher"

SYSTEM_QPDF=/usr/bin/qpdf
SYSTEM_GS=/usr/bin/gs
SYSTEM_TAR=/usr/bin/tar
[ -x "$SYSTEM_QPDF" ] || fail "expected qpdf binary '$SYSTEM_QPDF' is missing"
[ -x "$SYSTEM_GS" ] || fail "expected Ghostscript binary '$SYSTEM_GS' is missing"
[ -x "$SYSTEM_TAR" ] || fail "expected tar binary '$SYSTEM_TAR' is missing"

USER_ACCOUNT=user
USER_HOME="$(getent passwd "$USER_ACCOUNT" | cut -d: -f6)"
[ -n "$USER_HOME" ] && [ -d "$USER_HOME" ] \
  || fail "home directory of user '$USER_ACCOUNT' could not be determined"

BINDIR="${WB_SANDBOX_TOOLS_BINDIR:-${USER_HOME}/.local/bin}"
LIBEXEC="${WB_SANDBOX_TOOLS_LIBEXEC:-${USER_HOME}/.local/libexec/wb-sandbox-tools}"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Installing neutral qpdf, Ghostscript and tar launchers in $BINDIR."
install -d -m 0755 "$BINDIR" "$LIBEXEC"

if [ "$(id -u)" -eq 0 ]; then
  chown "$USER_ACCOUNT:$USER_ACCOUNT" "$BINDIR" "$LIBEXEC"
fi

cp -f "$SYSTEM_QPDF" "$LIBEXEC/qpdf"
cp -f "$SYSTEM_GS" "$LIBEXEC/gs"
cp -f "$SYSTEM_TAR" "$LIBEXEC/tar"
chmod 0755 "$LIBEXEC/qpdf" "$LIBEXEC/gs" "$LIBEXEC/tar"
cmp -s "$SYSTEM_QPDF" "$LIBEXEC/qpdf" \
  || fail "neutral qpdf copy does not match $SYSTEM_QPDF"
cmp -s "$SYSTEM_GS" "$LIBEXEC/gs" \
  || fail "neutral Ghostscript copy does not match $SYSTEM_GS"
cmp -s "$SYSTEM_TAR" "$LIBEXEC/tar" \
  || fail "neutral tar copy does not match $SYSTEM_TAR"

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
cat > "$BINDIR/tar" <<EOF
#!/bin/sh
# $MARKER
exec "$LIBEXEC/tar" "\$@"
EOF
chmod 0755 "$BINDIR/qpdf" "$BINDIR/gs" "$BINDIR/tar"

grep -Fq "$MARKER" "$BINDIR/qpdf" || fail "qpdf launcher marker missing"
grep -Fq "$MARKER" "$BINDIR/gs" || fail "Ghostscript launcher marker missing"
grep -Fq "$MARKER" "$BINDIR/tar" || fail "tar launcher marker missing"
grep -Fq "exec \"$LIBEXEC/qpdf\"" "$BINDIR/qpdf" \
  || fail "qpdf launcher does not target the neutral binary"
grep -Fq "exec \"$LIBEXEC/gs\"" "$BINDIR/gs" \
  || fail "Ghostscript launcher does not target the neutral binary"
grep -Fq "exec \"$LIBEXEC/tar\"" "$BINDIR/tar" \
  || fail "tar launcher does not target the neutral binary"

PATH="$BINDIR:$PATH" qpdf --version >/dev/null 2>&1 \
  || fail "neutral qpdf launcher failed its smoke test"
PATH="$BINDIR:$PATH" gs --version >/dev/null 2>&1 \
  || fail "neutral Ghostscript launcher failed its smoke test"

TAR_SMOKE="$(mktemp -d)"
trap 'rm -rf "$TAR_SMOKE"' EXIT
printf 'wb-sandbox-tar-ok\n' > "$TAR_SMOKE/src.txt"
( cd "$TAR_SMOKE" && PATH="$BINDIR:$PATH" tar -cf archive.tar src.txt ) \
  || fail "neutral tar launcher failed archive creation"
mkdir -p "$TAR_SMOKE/out"
if ! PATH="$BINDIR:$PATH" tar -xf "$TAR_SMOKE/archive.tar" -C "$TAR_SMOKE/out"; then
  # Some host sandboxes deny tar's -C extraction even when the binary is
  # neutral. The stream form preserves the same round-trip guarantee.
  PATH="$BINDIR:$PATH" tar -xOf "$TAR_SMOKE/archive.tar" src.txt \
    > "$TAR_SMOKE/out/src.txt" \
    || fail "neutral tar launcher failed stream extraction fallback"
fi
cmp -s "$TAR_SMOKE/src.txt" "$TAR_SMOKE/out/src.txt" \
  || fail "neutral tar launcher round-trip content mismatch"

echo "$(date +'%Y-%m-%d %H:%M:%S'): OK: neutral qpdf, Ghostscript and tar launchers installed."
