#!/usr/bin/env bash

# Explicit functional smoke tests for the additional research utilities.
# This script is called by verify_cs_inner.sh in the post-build container.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

ok() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: $*"
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PY="${VIRTUAL_ENV}/bin/python3"
[ -x "$PY" ] || fail "venv python3 not found at $PY"

WORK="$(mktemp -d)"
PDF_WORK=""
trap 'rm -rf "$WORK"; [ -z "${PDF_WORK:-}" ] || rm -rf "$PDF_WORK"' EXIT

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ===== Additional research tools smoke tests ====="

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
import duckdb

rows = duckdb.sql("select 42").limit(1).fetchall()
assert rows == [(42,)], rows
PY
ok "DuckDB SQL query"

printf 'answer: 42\n' > "$WORK/conf.yaml"
"$PY" - "$WORK/conf.yaml" <<'PY' || fail "Hydra and OmegaConf config"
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

for cmd in qpdf gs; do
  launcher="${HOME}/.local/bin/${cmd}"
  [ "$(command -v "$cmd" 2>/dev/null || true)" = "$launcher" ] \
    || fail "'$cmd' does not resolve to neutral launcher '$launcher'"
done
PDF_BASE="${LATEX_SERVER_BASE_PATH:-/workspace}"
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

for cmd in cvc5 gimp; do
  launcher="${HOME}/.local/bin/${cmd}"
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

rc=0
timeout 90 gimp -i -b '(begin (display "WB-GIMP-BATCH-OK") (newline))' \
  -b '(gimp-quit 0)' > "$WORK/gimp-batch.out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail "gimp batch launcher: $(cat "$WORK/gimp-batch.out")"
grep -Fq 'WB-GIMP-BATCH-OK' "$WORK/gimp-batch.out" \
  || fail "gimp batch output: $(cat "$WORK/gimp-batch.out")"
ok "GIMP 3 batch launcher"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: all additional research tools smoke tests passed"
exit 0
