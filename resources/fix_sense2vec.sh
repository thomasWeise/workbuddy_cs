#!/bin/bash -
# Patch sense2vec's cosine_similarity zero-vector guard.
# The original guard calls ndarray.all() and almost always returns False.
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
TARGET="$VENV_SITE/sense2vec/util.py"
MARKER="WORKBUDDY_SENSE2VEC_COSINE_FIX"

log "Patching sense2vec cosine_similarity in $TARGET."
[ -f "$TARGET" ] || fail "sense2vec/util.py not found at $TARGET"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_sense2vec/TARGET/fix_sense2vec_TARGET_1_cosine_similarity_anchor.txt" \
  "${PATCH_DIR}/fix_sense2vec/TARGET/fix_sense2vec_TARGET_1_cosine_similarity_replacement.txt" \
  --include-trailing-newline \
  --marker '# WORKBUDDY_SENSE2VEC_COSINE_FIX: detect zero vectors via any().' \
  --label 'cosine similarity' \
  || fail "patch failed: cosine similarity"

grep -Fq "$MARKER" "$TARGET" || fail "sense2vec cosine_similarity patch did not land"

log "Running sense2vec cosine_similarity smoke test."
"${VIRTUAL_ENV}/bin/python3" - "$VENV_SITE" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E402, E501, LN001, LN002, TRY003
# pylint: disable=line-too-long,wrong-import-position
"""Verify the patched cosine_similarity against a near-parallel and a zero vector."""

import math
import sys

sys.path.insert(0, sys.argv[1])

import numpy as np
from sense2vec.util import cosine_similarity

score = cosine_similarity(
    np.array([1.0, 0.0, 0.0]), np.array([0.9, 0.1, 0.0]),
)
if not math.isclose(float(score), 0.9938837, rel_tol=1e-6):
    raise SystemExit(f"FAIL: unexpected cosine similarity {score!r}")
zero_left = cosine_similarity(np.array([0.0, 0.0, 0.0]), np.array([1.0, 0.0, 0.0]))
zero_right = cosine_similarity(np.array([1.0, 0.0, 0.0]), np.array([0.0, 0.0, 0.0]))
if zero_left != 0.0 or zero_right != 0.0:
    raise SystemExit(f"FAIL: zero vector did not return 0.0: {zero_left!r}, {zero_right!r}")
print("OK: sense2vec cosine_similarity smoke test passed")
PY

log "Done patching sense2vec."
