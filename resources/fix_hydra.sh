#!/usr/bin/env bash
# Fail-fast patch for Hydra 1.3.8 on Python 3.14: argparse requires a string
# for help=, but Hydra passes a LazyCompletionHelp object.
# Keep the lazy help text by stringifying it when the parser is built.
# If the expected source is not found, the build must fail so this fix is reviewed.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
UTILS="$VENV_SITE/hydra/_internal/utils.py"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching Hydra argparse help compatibility."
[ -f "$UTILS" ] || fail "hydra/_internal/utils.py not found at $UTILS"
"${VIRTUAL_ENV}/bin/python3" -c 'import hydra' >/dev/null 2>&1 \
  || fail "hydra is not importable in ${VIRTUAL_ENV}"

"${VIRTUAL_ENV}/bin/python3" - "$UTILS" <<'PY'
import pathlib
import sys

p = pathlib.Path(sys.argv[1])
s = p.read_text(encoding="utf-8")
marker = "fix_hydra.sh: Python 3.14 argparse compatibility"

if marker in s:
    print("OK: Hydra argparse help fix already present")
    raise SystemExit(0)

old = "        help=LazyCompletionHelp(),  # type: ignore\n"
new = (
    "        help=str(LazyCompletionHelp()),  "
    "# fix_hydra.sh: Python 3.14 argparse compatibility\n"
)
if s.count(old) != 1:
    raise SystemExit(
        "FAIL: Hydra LazyCompletionHelp target not found exactly once; upstream changed"
    )
p.write_text(s.replace(old, new, 1), encoding="utf-8")
print("OK: Hydra argparse help fix applied")
PY

grep -Fq 'fix_hydra.sh: Python 3.14 argparse compatibility' "$UTILS" \
  || fail "Hydra argparse help patch did not land"

# A @hydra.main CLI must both accept overrides and render --help on Python 3.14.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/fix_hydra.XXXXXX")" || fail "cannot create temp directory"
trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/cli.py" <<'PY'
import hydra
from omegaconf import DictConfig


@hydra.main(version_base=None, config_path=None, config_name=None)
def main(cfg: DictConfig) -> None:
    print("hydra-cli-ok", cfg.get("x", -1))


if __name__ == "__main__":
    main()
PY

# Hydra writes outputs/ relative to the current directory.
# Keep the smoke test inside the temporary work directory so it cannot pollute
# the caller's cwd.
(
  cd "$WORK" || fail "cannot enter temp directory"

  if ! "${VIRTUAL_ENV}/bin/python3" ./cli.py +x=42 > run.out 2>&1; then
    cat run.out >&2
    fail "Hydra CLI override smoke test failed"
  fi
  grep -q 'hydra-cli-ok 42' run.out \
    || fail "Hydra CLI override smoke test produced unexpected output"

  if ! "${VIRTUAL_ENV}/bin/python3" ./cli.py --help > help.out 2>&1; then
    cat help.out >&2
    fail "Hydra CLI --help smoke test failed"
  fi
)

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching Hydra."
