#!/usr/bin/env bash
# Install neutral launchers for cvc5 and GIMP batch mode.
# cvc5 must enable model production before get-value can work.
# GIMP 3 uses Python-Fu as its supported batch interpreter.
# GIMP 2 keeps the older Script-Fu compatibility prelude.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

TARGET_HOME="${WB_TARGET_HOME:-/home/user}"
MARKER="fix_research_cli.sh: neutral launcher"
LIBEXEC="${WB_RESEARCH_LIBEXEC:-${TARGET_HOME}/.local/libexec/wb-research-cli}"
BINDIR="${WB_RESEARCH_BINDIR:-${TARGET_HOME}/.local/bin}"
COMPAT="${LIBEXEC}/scriptfu-compat.scm"

CVC5_WRAPPER="${BINDIR}/cvc5"
GIMP_WRAPPER="${BINDIR}/gimp"

CVC5_REAL="$(command -v cvc5 || true)"
[ -n "$CVC5_REAL" ] && [ -x "$CVC5_REAL" ] || fail "cvc5 executable not found"
GIMP_PATH="$(command -v gimp || true)"
[ -n "$GIMP_PATH" ] && [ -x "$GIMP_PATH" ] || fail "gimp executable not found"
GIMP_REAL="$(readlink -f "$GIMP_PATH")"
[ -n "$GIMP_REAL" ] && [ -x "$GIMP_REAL" ] || fail "gimp target not found at $GIMP_PATH"

GIMP_MAJOR="$("$GIMP_REAL" --version 2>/dev/null | sed -n 's/.*version[[:space:]]\([0-9][0-9]*\).*/\1/p' | head -n 1)"
case "$GIMP_MAJOR" in
  ''|*[!0-9]*) fail "could not determine the GIMP major version from '$("$GIMP_REAL" --version 2>&1)'" ;;
esac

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

if [ "$GIMP_MAJOR" -ge 3 ]; then
  cat > "$GIMP_WRAPPER" <<EOF
#!/bin/sh
# $MARKER
# GIMP 3 batch mode uses Python-Fu for Python expressions.
# Scheme-style batch expressions are routed to Script-Fu with the compatibility prelude.
# An explicit batch interpreter is passed through unchanged.
# --quit keeps batch mode from lingering after a command completes or fails.
case " \$* " in
  *" -b "*|*" --batch "*|*" --batch="*)
    case " \$* " in
      *" --quit "*) QUIT_OPT="" ;;
      *) QUIT_OPT="--quit" ;;
    esac
    case " \$* " in
      *"--batch-interpreter="*)
        exec "$LIBEXEC/gimp" -i -d -f \$QUIT_OPT "\$@"
        ;;
      *)
        script_fu=0
        prev=""
        for arg in "\$@"; do
          if [ "\$prev" = "-b" ] || [ "\$prev" = "--batch" ]; then
            case "\$arg" in
              "("*) script_fu=1 ;;
            esac
          fi
          case "\$arg" in
            --batch=*)
              expr="\${arg#--batch=}"
              case "\$expr" in
                "("*) script_fu=1 ;;
              esac
              ;;
          esac
          prev="\$arg"
        done
        if [ "\$script_fu" -eq 1 ]; then
          exec "$LIBEXEC/gimp" -i -d -f \$QUIT_OPT --batch-interpreter=plug-in-script-fu-eval \\
            -b "(load \\"$COMPAT\\")" "\$@"
        fi
        exec "$LIBEXEC/gimp" -i -d -f \$QUIT_OPT --batch-interpreter=python-fu-eval "\$@"
        ;;
    esac
    ;;
  *)
    exec "$LIBEXEC/gimp" "\$@"
    ;;
esac
EOF
else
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
fi
chmod 0755 "$GIMP_WRAPPER"

if [ "$(id -u)" -eq 0 ]; then
  chown -R user:user "$LIBEXEC" "$CVC5_WRAPPER" "$GIMP_WRAPPER"
fi

grep -Fq "$MARKER" "$CVC5_WRAPPER" || fail "cvc5 wrapper marker missing"
grep -Fq "$MARKER" "$GIMP_WRAPPER" || fail "gimp wrapper marker missing"
"${CVC5_WRAPPER}" --version >/dev/null 2>&1 || fail "cvc5 launcher failed"
"${GIMP_WRAPPER}" --version >/dev/null 2>&1 || fail "gimp launcher failed"

GIMP_LOG="$(mktemp /tmp/wb-gimp-launcher.XXXXXX)"
trap 'rm -f "$GIMP_LOG"' EXIT
if [ "$GIMP_MAJOR" -ge 3 ]; then
  timeout 90 "${GIMP_WRAPPER}" -i --quit -b 'print("WB-GIMP-PYFU-OK")' >"$GIMP_LOG" 2>&1 \
    || { tail -40 "$GIMP_LOG" >&2; fail "GIMP 3 Python-Fu batch smoke test failed"; }
  grep -Fq 'WB-GIMP-PYFU-OK' "$GIMP_LOG" \
    || { tail -40 "$GIMP_LOG" >&2; fail "GIMP 3 Python-Fu batch produced no marker"; }
  # A legacy Script-Fu '(gimp-quit 0)' call must exit cleanly instead of hanging.
  timeout 90 "${GIMP_WRAPPER}" -i -b '(gimp-quit 0)' >"$GIMP_LOG" 2>&1 \
    || { tail -40 "$GIMP_LOG" >&2; fail "GIMP 3 Script-Fu auto-detection smoke test failed"; }
  grep -Fq 'batch command executed successfully' "$GIMP_LOG" \
    || { tail -40 "$GIMP_LOG" >&2; fail "GIMP 3 Script-Fu auto-detection produced no success marker"; }
else
  timeout 90 "${GIMP_WRAPPER}" -i -b '(begin (display "WB-GIMP-SCM-OK") (newline))' \
    -b '(gimp-quit 0)' >"$GIMP_LOG" 2>&1 \
    || { tail -40 "$GIMP_LOG" >&2; fail "GIMP Script-Fu batch smoke test failed"; }
  grep -Fq 'WB-GIMP-SCM-OK' "$GIMP_LOG" \
    || { tail -40 "$GIMP_LOG" >&2; fail "GIMP Script-Fu batch produced no marker"; }
fi

log "OK: Research CLI launchers installed for GIMP $GIMP_MAJOR."
