#!/bin/bash -
# Patch sense2vec's cosine_similarity zero-vector guard.
# The original guard calls ndarray.all() and almost always returns False.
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
TARGET="$VENV_SITE/sense2vec/util.py"
MARKER="WORKBUDDY_SENSE2VEC_COSINE_FIX"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching sense2vec cosine_similarity in $TARGET."
[ -f "$TARGET" ] || fail "sense2vec/util.py not found at $TARGET"

"${VIRTUAL_ENV}/bin/python3" - "$TARGET" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E501, LN001, LN002, TRY003
# pylint: disable=line-too-long
"""Patch the sense2vec cosine_similarity zero-vector guard with exact anchors."""

import pathlib
import sys

MARKER = "WORKBUDDY_SENSE2VEC_COSINE_FIX"
OLD = """def cosine_similarity(vec1, vec2) -> float:
    \"\"\"Compute the cosine similarity of two vectors.\"\"\"
    if vec1.all() == 0 or vec2.all() == 0:
        return 0.0
"""
NEW = """def cosine_similarity(vec1, vec2) -> float:
    \"\"\"Compute the cosine similarity of two vectors.\"\"\"
    # WORKBUDDY_SENSE2VEC_COSINE_FIX: detect zero vectors via any().
    if not vec1.any() or not vec2.any():
        return 0.0
"""


def replace_once(text: str, anchor: str, replacement: str, label: str) -> str:
    """Replace a single exact anchor and abort if the count is not one."""
    count = text.count(anchor)
    if count != 1:
        raise SystemExit(f"FAIL: {label} anchor found {count} times; expected exactly 1")
    return text.replace(anchor, replacement, 1)


path = pathlib.Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
if MARKER in source:
    if OLD in source:
        raise SystemExit("FAIL: marker present but the unpatched guard still exists")
    print("OK: sense2vec cosine_similarity fix already present")
    raise SystemExit(0)
path.write_text(replace_once(source, OLD, NEW, "cosine_similarity"), encoding="utf-8")
print("OK: sense2vec cosine_similarity fix applied")
PY

grep -Fq "$MARKER" "$TARGET" || fail "sense2vec cosine_similarity patch did not land"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Running sense2vec cosine_similarity smoke test."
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

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching sense2vec."
