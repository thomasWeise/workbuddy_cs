#!/usr/bin/env bash

# Explicit functional smoke tests for the additional research utilities.
# This script is called by verify_cs_inner.sh in the post-build container.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

ok() {
  log "OK: $*"
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PY="${VIRTUAL_ENV}/bin/python3"
[ -x "$PY" ] || fail "venv python3 not found at $PY"
BINDIR="${WB_VERIFY_BINDIR:-${HOME}/.local/bin}"
INCDIR="${WB_VERIFY_INCDIR:-/usr/local/include}"
LIBDIR="${WB_VERIFY_LIBDIR:-/usr/local/lib}"

WORK="$(mktemp -d)"
PDF_WORK=""
trap 'rm -rf "$WORK"; [ -z "${PDF_WORK:-}" ] || rm -rf "$PDF_WORK"' EXIT

log "===== Additional research tools smoke tests ====="

mkdir -p "$WORK/fd"
printf 'needle\n' > "$WORK/fd/a.txt"
printf 'other\n' > "$WORK/fd/b.log"
if ! fd -t f 'a\.txt' "$WORK/fd" > "$WORK/fd.out" 2>&1; then
  fail "fd file search: $(cat "$WORK/fd.out")"
fi
grep -q 'a.txt' "$WORK/fd.out" || fail "fd file search output: $(cat "$WORK/fd.out")"
ok "fd file search"

hyperfine --warmup 0 --runs 2 'true' >/dev/null 2>&1 || fail "hyperfine benchmark"
ok "hyperfine benchmark"

printf 'if true; then echo ok; fi\n' > "$WORK/shfmt.in"
if ! shfmt - < "$WORK/shfmt.in" > "$WORK/shfmt.out" 2>&1; then
  fail "shfmt formatting: $(cat "$WORK/shfmt.out")"
fi
grep -q 'echo ok' "$WORK/shfmt.out" || fail "shfmt formatting output: $(cat "$WORK/shfmt.out")"
ok "shfmt formatting"

if ! parallel --will-cite -j 2 echo ::: alpha beta > "$WORK/parallel.out" 2>&1; then
  fail "GNU parallel: $(cat "$WORK/parallel.out")"
fi
grep -q 'alpha' "$WORK/parallel.out" || fail "GNU parallel output: $(cat "$WORK/parallel.out")"
grep -q 'beta' "$WORK/parallel.out" || fail "GNU parallel output: $(cat "$WORK/parallel.out")"
ok "GNU parallel"

printf 'smoke:\n    @echo just-ok\n' > "$WORK/justfile"
if ! just --justfile "$WORK/justfile" smoke > "$WORK/just.out" 2>&1; then
  fail "just recipe: $(cat "$WORK/just.out")"
fi
grep -q 'just-ok' "$WORK/just.out" || fail "just recipe output: $(cat "$WORK/just.out")"
ok "just recipe"

"$PY" - <<'PY' || fail "DuckDB SQL query"
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import duckdb

relation = duckdb.sql("select 42")
if relation is None:
    raise SystemExit("FAIL: DuckDB returned no relation")
rows = relation.limit(1).fetchall()
assert rows == [(42,)], rows
PY
ok "DuckDB SQL query"

printf 'answer: 42\n' > "$WORK/conf.yaml"
"$PY" - "$WORK/conf.yaml" <<'PY' || fail "Hydra and OmegaConf config"
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import sys

import hydra
import omegaconf
from omegaconf import OmegaConf

cfg = OmegaConf.load(sys.argv[1])
assert cfg.answer == 42, cfg.answer
assert hydra.__name__ == "hydra"
assert omegaconf.__name__ == "omegaconf"
PY
ok "Hydra and OmegaConf config"

"$PY" - <<'PY' || fail "Optuna study"
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import optuna

optuna.logging.set_verbosity(optuna.logging.WARNING)
study = optuna.create_study(direction="minimize")
study.optimize(lambda trial: trial.suggest_float("x", -1.0, 1.0) ** 2, n_trials=5)
assert study.best_value <= 1.0, study.best_value
PY
ok "Optuna study"

valgrind --error-exitcode=99 /bin/true >/dev/null 2>&1 || fail "valgrind"
ok "valgrind"

# The libtool package provides libtoolize while libtool-bin provides the driver.
[ -x /usr/bin/libtool ] || fail "libtool driver missing at /usr/bin/libtool"
libtool --version > "$WORK/libtool.out" 2>&1 \
  || fail "libtool --version: $(cat "$WORK/libtool.out")"
grep -qi 'libtool' "$WORK/libtool.out" \
  || fail "libtool --version output: $(cat "$WORK/libtool.out")"
printf 'int wb_libtool_answer(void) { return 42; }\n' > "$WORK/libtool.c"
gcc -fPIC -c "$WORK/libtool.c" -o "$WORK/libtool.o" > "$WORK/libtool-cc.out" 2>&1 \
  || fail "libtool smoke compile: $(cat "$WORK/libtool-cc.out")"
libtool --mode=link gcc -o "$WORK/libwbtool.la" "$WORK/libtool.o" -rpath "$WORK" \
  > "$WORK/libtool-link.out" 2>&1 \
  || fail "libtool link: $(cat "$WORK/libtool-link.out")"
[ -f "$WORK/.libs/libwbtool.a" ] || fail "libtool did not create a static library"
ok "libtool driver link smoke test"

if ! octave-cli --quiet --eval 'assert(2 + 3 == 5); disp("octave-ok")' > "$WORK/octave.out" 2>&1; then
  fail "octave-cli arithmetic: $(cat "$WORK/octave.out")"
fi
grep -q 'octave-ok' "$WORK/octave.out" || fail "octave-cli output: $(cat "$WORK/octave.out")"
ok "octave-cli arithmetic"

# qpdf and Ghostscript launchers are installed by workbuddy_cs.
for cmd in qpdf gs; do
  launcher="${BINDIR}/${cmd}"
  [ "$(command -v "$cmd" 2>/dev/null || true)" = "$launcher" ] \
    || fail "'$cmd' does not resolve to neutral launcher '$launcher'"
  grep -Fq 'fix_sandbox_tools.sh: neutral launcher' "$launcher" \
    || fail "neutral launcher '$launcher' missing marker"
done

# The tar and gzip wrappers are inherited from workbuddy_plain.
for cmd in tar gzip; do
  launcher="${BINDIR}/${cmd}"
  [ "$(command -v "$cmd" 2>/dev/null || true)" = "$launcher" ] \
    || fail "'$cmd' does not resolve to safe archive wrapper '$launcher'"
  grep -Fq 'fix_sandbox_tools.sh: safe archive wrapper' "$launcher" \
    || fail "safe archive wrapper '$launcher' missing marker"
done
# LATEX_SERVER_BASE_PATH may contain several roots; use the primary one.
PDF_BASE="${LATEX_SERVER_BASE_PATH:-/workspace}"
PDF_BASE="${PDF_BASE%%:*}"
[ -d "$PDF_BASE" ] || fail "PDF workspace '$PDF_BASE' does not exist"
PDF_WORK="$(mktemp -d "$PDF_BASE/wb-pdf-check.XXXXXX")" \
  || fail "cannot create PDF check directory under '$PDF_BASE'"
gs -q -dNOPAUSE -dBATCH -sDEVICE=pdfwrite \
  -sOutputFile="$PDF_WORK/smoke.pdf" -c showpage > "$WORK/gs.out" 2>&1 \
  || fail "Ghostscript could not write into '$PDF_BASE': $(cat "$WORK/gs.out")"
[ -s "$PDF_WORK/smoke.pdf" ] || fail "Ghostscript produced an empty PDF"
qpdf --check "$PDF_WORK/smoke.pdf" > "$WORK/qpdf.out" 2>&1 \
  || fail "qpdf could not read a PDF in '$PDF_BASE': $(cat "$WORK/qpdf.out")"
ok "qpdf and Ghostscript in the shared workspace"

mkdir -p "$WORK/tar-src" "$WORK/tar-out"
printf 'wb-tar-roundtrip-ok\n' > "$WORK/tar-src/input.txt"
( cd "$WORK/tar-src" && tar -cf "$WORK/roundtrip.tar" input.txt ) \
  || fail "neutral tar could not create an archive"
if ! tar -xf "$WORK/roundtrip.tar" -C "$WORK/tar-out"; then
  # Some host sandboxes deny tar's -C extraction.
  # The stream form still proves archive integrity and content round-trip
  # without that operation.
  tar -xOf "$WORK/roundtrip.tar" input.txt > "$WORK/tar-out/input.txt" \
    || fail "neutral tar stream extraction fallback failed"
fi
cmp -s "$WORK/tar-src/input.txt" "$WORK/tar-out/input.txt" \
  || fail "neutral tar round-trip content mismatch"
ok "tar extraction round-trip"

for cmd in cvc5 gimp; do
  launcher="${BINDIR}/${cmd}"
  [ "$(command -v "$cmd" 2>/dev/null || true)" = "$launcher" ] \
    || fail "'$cmd' does not resolve to neutral launcher '$launcher'"
  grep -Fq 'fix_research_cli.sh: neutral launcher' "$launcher" \
    || fail "neutral launcher '$launcher' missing marker"
done

printf '(set-logic QF_LIA)\n(declare-const x Int)\n(assert (> x 5))\n(check-sat)\n(get-value (x))\n' \
  > "$WORK/cvc5.smt2"
cvc5 "$WORK/cvc5.smt2" > "$WORK/cvc5.out" 2>&1 || true
grep -Fq 'sat' "$WORK/cvc5.out" || fail "cvc5 launcher sat output: $(cat "$WORK/cvc5.out")"
grep -Eq '\(\(x [0-9]+\)\)' "$WORK/cvc5.out" \
  || fail "cvc5 launcher model output: $(cat "$WORK/cvc5.out")"
if grep -Fq 'cannot get value' "$WORK/cvc5.out"; then
  fail "cvc5 launcher did not enable model production: $(cat "$WORK/cvc5.out")"
fi
ok "cvc5 model production launcher"

# GIMP 3 batch mode is tested through Python-Fu.
# Older GIMP releases keep the Script-Fu batch contract.
if gimp --version 2>/dev/null | grep -Eq 'version[[:space:]]+3\.'; then
  rc=0
  timeout 90 gimp -i --quit -b 'print("WB-GIMP-BATCH-OK")' \
    > "$WORK/gimp-batch.out" 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "gimp Python-Fu batch launcher: $(cat "$WORK/gimp-batch.out")"
  grep -Fq 'WB-GIMP-BATCH-OK' "$WORK/gimp-batch.out" \
    || fail "gimp Python-Fu batch output: $(cat "$WORK/gimp-batch.out")"
  rc=0
  timeout 90 gimp -i --quit --batch-interpreter=plug-in-script-fu-eval \
    -b '(begin (display "WB-GIMP-SCM-OK") (newline))' \
    > "$WORK/gimp-scm.out" 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "gimp explicit Script-Fu passthrough: $(cat "$WORK/gimp-scm.out")"
  grep -Fq 'WB-GIMP-SCM-OK' "$WORK/gimp-scm.out" \
    || fail "gimp explicit Script-Fu output: $(cat "$WORK/gimp-scm.out")"
  # A legacy Script-Fu '(gimp-quit 0)' call must exit cleanly instead of hanging.
  rc=0
  timeout 90 gimp -i -b '(gimp-quit 0)' > "$WORK/gimp-legacy.out" 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "gimp legacy Script-Fu batch launcher: $(cat "$WORK/gimp-legacy.out")"
  grep -Fq 'batch command executed successfully' "$WORK/gimp-legacy.out" \
    || fail "gimp legacy Script-Fu batch output: $(cat "$WORK/gimp-legacy.out")"
else
  rc=0
  timeout 90 gimp -i -b '(begin (display "WB-GIMP-BATCH-OK") (newline))' \
    -b '(gimp-quit 0)' > "$WORK/gimp-batch.out" 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "gimp batch launcher: $(cat "$WORK/gimp-batch.out")"
  grep -Fq 'WB-GIMP-BATCH-OK' "$WORK/gimp-batch.out" \
    || fail "gimp batch output: $(cat "$WORK/gimp-batch.out")"
fi
ok "GIMP batch launcher"

# A full Autoconf, Automake, and Libtool cycle must produce a runnable binary.
# The wrapper bypasses WorkBuddy's safe-delete shims, whose bulk guard can
# otherwise delete configure's temporary files during libtool checks.
AUTOTOOLS_WRAPPER="${BINDIR}/wb-autotools"
[ -x "$AUTOTOOLS_WRAPPER" ] \
  || fail "Autotools native-rm wrapper is missing at $AUTOTOOLS_WRAPPER"
grep -Fq 'fix_autotools_sandbox.sh: native rm wrapper' "$AUTOTOOLS_WRAPPER" \
  || fail "Autotools native-rm wrapper marker missing"
resolved_rm="$("$AUTOTOOLS_WRAPPER" /bin/sh -c 'command -v rm')" \
  || fail "Autotools native-rm wrapper could not resolve rm"
case "$resolved_rm" in
  */wb-sandbox-tools/native-bin/rm) ;;
  *) fail "Autotools wrapper resolved rm to '$resolved_rm'" ;;
esac
cat > "$WORK/configure.ac" <<'EOF'
AC_INIT([wb-verify], [1.0])
AM_INIT_AUTOMAKE([foreign subdir-objects])
AC_PROG_CC
AM_PROG_AR
LT_INIT
AC_CONFIG_FILES([Makefile])
AC_OUTPUT
EOF
cat > "$WORK/Makefile.am" <<'EOF'
bin_PROGRAMS = wbverify
wbverify_SOURCES = wbverify.c
EOF
printf 'int main(void) { return 0; }\n' > "$WORK/wbverify.c"
if ! ( cd "$WORK" \
       && "$AUTOTOOLS_WRAPPER" autoreconf -i > "$WORK/autotools.log" 2>&1 \
       && "$AUTOTOOLS_WRAPPER" ./configure >> "$WORK/autotools.log" 2>&1 \
       && "$AUTOTOOLS_WRAPPER" make >> "$WORK/autotools.log" 2>&1 ); then
  tail -60 "$WORK/autotools.log" >&2
  fail "full autotools build: $(tail -5 "$WORK/autotools.log")"
fi
[ -x "$WORK/wbverify" ] || fail "full autotools build did not produce wbverify"
ok "full autotools build"

# WorkBuddy's Agent must use native rm for Autotools by default.
# The cs Dockerfile sets BASH_ENV to the helper installed by fix_autotools_sandbox.sh.
AUTOTOOLS_BASH_ENV="${HOME}/.local/libexec/wb-sandbox-tools/wb-autotools-bash-env.sh"
[ -f "$AUTOTOOLS_BASH_ENV" ] \
  || fail "wb-autotools BASH_ENV helper missing at $AUTOTOOLS_BASH_ENV"
grep -Fq 'fix_autotools_sandbox.sh: automatic wb-autotools BASH_ENV' "$AUTOTOOLS_BASH_ENV" \
  || fail "wb-autotools BASH_ENV helper missing marker"
[ "${BASH_ENV:-}" = "$AUTOTOOLS_BASH_ENV" ] \
  || fail "image BASH_ENV is '${BASH_ENV:-<unset>}', expected '$AUTOTOOLS_BASH_ENV'"
for name in autoreconf automake aclocal autoheader autoconf libtoolize libtool; do
  wrapper="${BINDIR}/${name}"
  [ "$(command -v "$name" 2>/dev/null || true)" = "$wrapper" ] \
    || fail "'$name' does not resolve to autotools wrapper '$wrapper'"
  grep -Fq 'fix_autotools_sandbox.sh: native rm wrapper' "$wrapper" \
    || fail "autotools wrapper '$wrapper' missing marker"
done

# WorkBuddy's CLI sets CODEBUDDY_SAFE_DELETE_BIN_DIR for its shell subprocesses,
# but the post-build verification session launches verify_cs_inner.sh directly
# without the CLI.
# Set the shim's bin directory explicitly so the two checks below exercise
# WorkBuddy's real shell-runtime environment deterministically.
WB_SHELL_ENV="/opt/WorkBuddy/resources/app.asar.unpacked/cli/vendor/sandbox-center-runtime-kit/shim/shell-runtime-bash-env.sh"
WB_SAFE_DELETE_BIN_DIR="$(dirname "$WB_SHELL_ENV")/safe-bin"

# Plain Autotools commands under the helper must use native rm without safe-delete warnings.
AUTO_ENV_WORK="$(mktemp -d "$WORK/auto-env.XXXXXX")"
printf 'AC_INIT([wb-env], [1.0])\nAM_INIT_AUTOMAKE([foreign])\nAC_PROG_CC\nAC_CONFIG_FILES([Makefile])\nAC_OUTPUT\n' \
  > "$AUTO_ENV_WORK/configure.ac"
printf 'bin_PROGRAMS = wb_env\nwb_env_SOURCES = wb_env.c\n' > "$AUTO_ENV_WORK/Makefile.am"
printf 'int main(void) { return 0; }\n' > "$AUTO_ENV_WORK/wb_env.c"
CODEBUDDY_SAFE_DELETE_BIN_DIR="$WB_SAFE_DELETE_BIN_DIR" \
BASH_ENV="$AUTOTOOLS_BASH_ENV" \
  bash -c "cd '$AUTO_ENV_WORK' && echo RM=\$(command -v rm) && autoreconf -i && ./configure && make" \
  > "$WORK/auto-env.out" 2>&1 \
  || { tail -40 "$WORK/auto-env.out" >&2; fail "automatic wb-autotools BASH_ENV build failed"; }
grep -Fq '/wb-sandbox-tools/native-bin/rm' "$WORK/auto-env.out" \
  || fail "automatic wb-autotools BASH_ENV did not activate native rm: $(cat "$WORK/auto-env.out")"
if grep -Fq 'safe-delete' "$WORK/auto-env.out"; then
  fail "automatic wb-autotools BASH_ENV emitted safe-delete warnings: $(cat "$WORK/auto-env.out")"
fi
[ -x "$AUTO_ENV_WORK/wb_env" ] || fail "automatic wb-autotools BASH_ENV did not produce wb_env"
# Non-Autotools commands must keep WorkBuddy's safe-delete shim.
if [ -f "$WB_SHELL_ENV" ]; then
  CODEBUDDY_SAFE_DELETE_BIN_DIR="$WB_SAFE_DELETE_BIN_DIR" \
    BASH_ENV="$AUTOTOOLS_BASH_ENV" bash -c 'type -t rm' > "$WORK/auto-env-rmtype.out" 2>&1 \
    || fail "BASH_ENV helper shell check failed"
  grep -Fqx 'function' "$WORK/auto-env-rmtype.out" \
    || fail "BASH_ENV helper disabled safe-delete for non-Autotools commands"
fi
ok "automatic wb-autotools BASH_ENV default"

# The DuckDB CLI must be available in addition to the Python module.
command -v duckdb >/dev/null 2>&1 || fail "DuckDB CLI is missing from PATH"
DUCKDB_OUT="$(duckdb -c 'select 42 as answer' 2>&1)" \
  || fail "DuckDB CLI query: $DUCKDB_OUT"
case "$DUCKDB_OUT" in
  *42*) ;;
  *) fail "DuckDB CLI query result is unexpected: $DUCKDB_OUT" ;;
esac
ok "DuckDB CLI query"

# The passagemath CLI must evaluate expressions through the Sage namespace,
# apply the Sage preparser, and report a version without a traceback.
command -v passagemath >/dev/null 2>&1 || fail "passagemath CLI is missing from PATH"
PASSAGEMATH_VERSION="$(passagemath --version 2>&1)" \
  || fail "passagemath CLI --version: $PASSAGEMATH_VERSION"
[ -n "$PASSAGEMATH_VERSION" ] || fail "passagemath CLI --version produced no output"
if grep -Fq 'Traceback' <<< "$PASSAGEMATH_VERSION"; then
  fail "passagemath CLI --version emitted a traceback: $PASSAGEMATH_VERSION"
fi
PASSAGEMATH_OUT="$(passagemath -c 'print(factor(12))' 2>&1)" \
  || fail "passagemath CLI evaluation: $PASSAGEMATH_OUT"
case "$PASSAGEMATH_OUT" in
  *'2^2 * 3'*) ;;
  *) fail "passagemath CLI result is unexpected: $PASSAGEMATH_OUT" ;;
esac
PASSAGEMATH_SAGE_SYNTAX="$(passagemath -c 'print(factor(x^4-1))' 2>&1)" \
  || fail "passagemath CLI Sage syntax: $PASSAGEMATH_SAGE_SYNTAX"
case "$PASSAGEMATH_SAGE_SYNTAX" in
  *'x^2 + 1'*) ;;
  *) fail "passagemath CLI Sage syntax output is unexpected: $PASSAGEMATH_SAGE_SYNTAX" ;;
esac
ok "passagemath CLI evaluation and preparse"

# The Arb and MPFI compatibility interfaces must compile and run from C.
cat > "$WORK/math_compat.c" <<'EOF'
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
gcc -O0 -Wall -Wextra "-I$INCDIR" "$WORK/math_compat.c" -o "$WORK/math_compat" \
  "-L$LIBDIR" -larb -lmpfi -lmpfr -lgmp \
  || fail "Arb and MPFI compatibility compile failed"
MATH_OUT="$(LD_LIBRARY_PATH="$LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$WORK/math_compat" 2>&1)" \
  || fail "Arb and MPFI compatibility run failed: $MATH_OUT"
[ -n "$MATH_OUT" ] || fail "Arb and MPFI compatibility run produced no output"
ok "Arb and MPFI C compatibility"

# The QEPCAD batch driver must reach a solution without manual prompts.
command -v qepcad-batch >/dev/null 2>&1 || fail "qepcad-batch is missing from PATH"
QEPCAD_OUT="$(qepcad-batch '(E x)[x = 3].' 2>&1)" \
  || fail "qepcad-batch run: $QEPCAD_OUT"
grep -Fq 'TRUE' <<< "$QEPCAD_OUT" \
  || fail "qepcad-batch did not reach a solution: $(tail -20 <<< "$QEPCAD_OUT")"

command -v qepcad-noninteractive >/dev/null 2>&1 \
  || fail "qepcad-noninteractive wrapper is missing from PATH"
QEPCAD_EOF_OUT="$(printf '%s\n' '[wb verify]' '(x)' '0' '(E x)[x = 3].' \
  | timeout 60 qepcad-noninteractive 2>&1)" \
  || fail "qepcad-noninteractive EOF test: $QEPCAD_EOF_OUT"
grep -Fq 'Quitting the QEPCAD system... Bye!' <<< "$QEPCAD_EOF_OUT" \
  || fail "qepcad-noninteractive did not shut down cleanly on EOF"
if grep -Fq 'Error INPUTRD' <<< "$QEPCAD_EOF_OUT"; then
  fail "qepcad-noninteractive injected quit at the wrong prompt"
fi
ok "QEPCAD batch driver and EOF wrapper"

log "OK: all additional research tools smoke tests passed"
exit 0
