#!/usr/bin/env bash
# Provide compatibility entry points for the Arb and MPFI C interfaces.
# FLINT ships the Arb procedures in libflint, but no standalone libarb.so.
# The installed MPFI header does not declare mpfi_out_str although the library exports it.
# Every compatibility path is verified by compiling and running a tiny C program.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

LIBDIR="${WB_MATH_LIBDIR:-/usr/local/lib}"
INCDIR="${WB_MATH_INCDIR:-/usr/local/include}"
mkdir -p "$LIBDIR" "$INCDIR" || fail "cannot create compatibility directories"
[ -w "$LIBDIR" ] && [ -w "$INCDIR" ] \
  || fail "compatibility directories '$LIBDIR' and '$INCDIR' must be writable"

FLINT_LIB="$(ldconfig -p 2>/dev/null | sed -n 's/.*=>[[:space:]]*\(.*libflint\.so\)$/\1/p' | head -n 1)"
if [ -z "$FLINT_LIB" ]; then
  FLINT_LIB="$(ldconfig -p 2>/dev/null | sed -n 's/.*=>[[:space:]]*\(.*libflint\.so\.[0-9][0-9]*\)$/\1/p' | head -n 1)"
fi
[ -n "$FLINT_LIB" ] && [ -e "$FLINT_LIB" ] \
  || fail "libflint was not found in the dynamic linker cache"

log "Linking libarb.so to $FLINT_LIB."
ln -sfn "$FLINT_LIB" "$LIBDIR/libarb.so" || fail "could not create $LIBDIR/libarb.so"

cat > "$INCDIR/arb.h" <<'EOF'
#ifndef WB_ARB_COMPAT_H
#define WB_ARB_COMPAT_H
#include <flint/arb.h>
#endif
EOF

cat > "$INCDIR/mpfi_compat.h" <<'EOF'
#ifndef WB_MPFI_COMPAT_H
#define WB_MPFI_COMPAT_H
#include <stdio.h>
#include <mpfi.h>
extern int mpfi_out_str(FILE *stream, int base, size_t n_digits, mpfi_srcptr value);
#endif
EOF

WORK="$(mktemp -d /tmp/wb-math-libs.XXXXXX)" || fail "cannot create a temporary directory"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/smoke.c" <<'EOF'
#include <stdio.h>
#include <arb.h>
#include <mpfi.h>
#include <mpfi_compat.h>

int main(void) {
    arb_t value;
    arb_init(value);
    arb_clear(value);

    mpfi_t interval;
    mpfi_init2(interval, 64);
    mpfi_set_ui(interval, 1);
    int written = mpfi_out_str(stdout, 10, 0, interval);
    mpfi_clear(interval);
    putchar('\n');
    return written > 0 ? 0 : 1;
}
EOF

CFLAGS="-O0 -Wall -Wextra -I$INCDIR"
LDFLAGS="-L$LIBDIR -larb -lmpfi -lmpfr -lgmp"
# shellcheck disable=SC2086
gcc $CFLAGS "$WORK/smoke.c" -o "$WORK/smoke" $LDFLAGS \
  || fail "the Arb and MPFI compatibility headers could not be compiled"
LD_LIBRARY_PATH="$LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$WORK/smoke" > "$WORK/smoke.out" 2>&1 \
  || { cat "$WORK/smoke.out" >&2; fail "the Arb and MPFI compatibility smoke test failed"; }
[ -s "$WORK/smoke.out" ] || fail "the Arb and MPFI compatibility smoke test produced no output"

log "OK: Arb and MPFI compatibility entry points verified."
