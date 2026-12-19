#!/usr/bin/env bash
# Install neutral launchers for cvc5 and GIMP 3 batch mode.
# cvc5 must enable model production before get-value can work.
# GIMP 3 requires an explicit batch interpreter and signals to avoid hangs.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

TARGET_HOME="${WB_TARGET_HOME:-/home/user}"
MARKER="fix_research_cli.sh: neutral launcher"
LIBEXEC="${TARGET_HOME}/.local/libexec/wb-research-cli"
BINDIR="${TARGET_HOME}/.local/bin"
COMPAT="${LIBEXEC}/scriptfu-compat.scm"

CVC5_WRAPPER="${BINDIR}/cvc5"
GIMP_WRAPPER="${BINDIR}/gimp"

if [ -f "$CVC5_WRAPPER" ] && [ -f "$GIMP_WRAPPER" ] && [ -f "$COMPAT" ]; then
  grep -Fq "$MARKER" "$CVC5_WRAPPER" || fail "cvc5 launcher missing marker"
  grep -Fq "$MARKER" "$GIMP_WRAPPER" || fail "gimp launcher missing marker"
  echo "$(date +'%Y-%m-%d %H:%M:%S'): Research CLI launchers already installed."
  exit 0
fi

CVC5_REAL="$(command -v cvc5 || true)"
[ -n "$CVC5_REAL" ] && [ -x "$CVC5_REAL" ] || fail "cvc5 executable not found"
GIMP_PATH="$(command -v gimp || true)"
[ -n "$GIMP_PATH" ] && [ -x "$GIMP_PATH" ] || fail "gimp executable not found"
GIMP_REAL="$(readlink -f "$GIMP_PATH")"
[ -n "$GIMP_REAL" ] && [ -x "$GIMP_REAL" ] || fail "gimp target not found at $GIMP_PATH"

mkdir -p "$LIBEXEC" "$BINDIR"
cp -f "$CVC5_REAL" "${LIBEXEC}/cvc5"
chmod 0755 "${LIBEXEC}/cvc5"
cmp -s "$CVC5_REAL" "${LIBEXEC}/cvc5" || fail "cvc5 copy differs from source"
cp -f "$GIMP_REAL" "${LIBEXEC}/gimp"
chmod 0755 "${LIBEXEC}/gimp"
cmp -s "$GIMP_REAL" "${LIBEXEC}/gimp" || fail "gimp copy differs from source"

cat > "$COMPAT" <<'EOF'
; fix_research_cli.sh: GIMP 2 era Script-Fu compatibility aliases.
; Each alias delegates to the GIMP 3 replacement procedure.
(define (file-png-save image drawable filename . rest)
  (file-png-export image drawable filename))
(define (file-jpeg-save image drawable filename . rest)
  (file-jpeg-export image drawable filename))
(define (gimp-image-get-active-layer image)
  (vector-ref (cadr (gimp-image-get-selected-layers image)) 0))
(define (gimp-image-get-active-drawable image)
  (gimp-image-get-active-layer image))
EOF
chmod 0644 "$COMPAT"

cat > "$CVC5_WRAPPER" <<EOF
#!/bin/sh
# $MARKER
exec "$LIBEXEC/cvc5" --produce-models "\$@"
EOF
chmod 0755 "$CVC5_WRAPPER"

cat > "$GIMP_WRAPPER" <<EOF
#!/bin/sh
# $MARKER
case " \$* " in
  *" -b "*|*" --batch "*|*" --batch="*)
    exec "$LIBEXEC/gimp" -i -d -f --batch-interpreter=plug-in-script-fu-eval \\
      -b "(load \\"$COMPAT\\")" "\$@"
    ;;
  *)
    exec "$LIBEXEC/gimp" "\$@"
    ;;
esac
EOF
chmod 0755 "$GIMP_WRAPPER"

chown -R user:user "$LIBEXEC" "$CVC5_WRAPPER" "$GIMP_WRAPPER"
grep -Fq "$MARKER" "$CVC5_WRAPPER" || fail "cvc5 wrapper marker missing"
grep -Fq "$MARKER" "$GIMP_WRAPPER" || fail "gimp wrapper marker missing"
"${CVC5_WRAPPER}" --version >/dev/null 2>&1 || fail "cvc5 launcher failed"
"${GIMP_WRAPPER}" --version >/dev/null 2>&1 || fail "gimp launcher failed"
echo "$(date +'%Y-%m-%d %H:%M:%S'): Research CLI launchers installed successfully."
