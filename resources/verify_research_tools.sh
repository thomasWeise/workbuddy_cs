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
trap 'rm -rf "$WORK"' EXIT

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ===== Additional research tools smoke tests ====="

mkdir -p "$WORK/fd"
printf 'needle\n' > "$WORK/fd/a.txt"
printf 'other\n' > "$WORK/fd/b.log"
fd -t f 'a\.txt' "$WORK/fd" | grep -q 'a.txt' || fail "fd file search"
ok "fd file search"

hyperfine --warmup 0 --runs 2 'true' >/dev/null 2>&1 || fail "hyperfine benchmark"
ok "hyperfine benchmark"

printf 'if true; then echo ok; fi\n' | shfmt - | grep -q 'echo ok' || fail "shfmt formatting"
ok "shfmt formatting"

parallel --will-cite echo ::: alpha beta | grep -q 'alpha' || fail "GNU parallel"
ok "GNU parallel"

printf 'smoke:\n    @echo just-ok\n' > "$WORK/justfile"
just --justfile "$WORK/justfile" smoke | grep -q 'just-ok' || fail "just recipe"
ok "just recipe"

"$PY" - <<'PY' || fail "DuckDB SQL query"
import duckdb
value = duckdb.sql("select 42").fetchone()[0]
assert value == 42, value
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

command -v perf >/dev/null 2>&1 || fail "perf command is missing"
if perf --version >/dev/null 2>&1; then
  ok "perf version"
else
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: perf command is present; version query is unavailable in this container."
fi

valgrind --error-exitcode=99 /bin/true >/dev/null 2>&1 || fail "valgrind"
ok "valgrind"

strace -o "$WORK/strace.log" /bin/true >/dev/null 2>&1 || fail "strace"
[ -s "$WORK/strace.log" ] || fail "strace empty log"
ok "strace"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: all additional research tools smoke tests passed"
exit 0
