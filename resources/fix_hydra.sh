#!/usr/bin/env bash
# Fail-fast patch for Hydra 1.3.8 on Python 3.14: argparse requires a string
# for help=, but Hydra passes a LazyCompletionHelp object.
# Keep the lazy help text by stringifying it when the parser is built.
# If the expected source is not found, the build must fail so this fix is reviewed.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
UTILS="$VENV_SITE/hydra/_internal/utils.py"

log "Patching Hydra argparse help compatibility."
[ -f "$UTILS" ] || fail "hydra/_internal/utils.py not found at $UTILS"
"${VIRTUAL_ENV}/bin/python3" -c 'import hydra' >/dev/null 2>&1 \
  || fail "hydra is not importable in ${VIRTUAL_ENV}"

/bin/bash "$PATCH_SH" \
  "$UTILS" \
  "${PATCH_DIR}/fix_hydra/UTILS/fix_hydra_UTILS_1_argparse_help_anchor.txt" \
  "${PATCH_DIR}/fix_hydra/UTILS/fix_hydra_UTILS_1_argparse_help_replacement.txt" \
  --include-trailing-newline \
  --marker 'help=str(LazyCompletionHelp()),  # fix_hydra.sh: Python 3.14 argparse compatibility' \
  --label 'argparse help' \
  || fail "patch failed: argparse help"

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

log "Done patching Hydra."
