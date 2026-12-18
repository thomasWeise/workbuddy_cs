#!/usr/bin/env bash
# Fail-visible patches for sagemath-mcp result serialization.
# Documentation links are serialized as JSON text.
# Integral Sage values stay Python integers.
# Exact rational values stay strings instead of becoming inexact floats.
# Symbolic simplification uses Sage's full simplifier.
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

TARGET="$VENV_SITE/sagemath_mcp/tools/session.py"
ALGEBRA_TARGET="$VENV_SITE/sagemath_mcp/tools/algebra.py"
CORE_TARGET="$VENV_SITE/sagemath_mcp/tools/core.py"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching sagemath-mcp docs, exact scalars, and simplification."

[ -f "$TARGET" ] || fail "sagemath_mcp/tools/session.py not found at $TARGET"
[ -f "$ALGEBRA_TARGET" ] || fail "sagemath_mcp/tools/algebra.py not found at $ALGEBRA_TARGET"
[ -f "$CORE_TARGET" ] || fail "sagemath_mcp/tools/core.py not found at $CORE_TARGET"

"${VIRTUAL_ENV}/bin/python3" - "$TARGET" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
old = """@mcp.resource("resource://sagemath/docs/{scope}")
async def documentation_resource(scope: str, ctx: Context | None = None) -> list[DocumentationLink]:
    del ctx
    if scope == "all":
        return DOC_LINKS
    return [link for link in DOC_LINKS if link.slug == scope]"""
new = """@mcp.resource("resource://sagemath/docs/{scope}")
async def documentation_resource(scope: str, ctx: Context | None = None) -> str:
    del ctx
    links = DOC_LINKS if scope == "all" else [
        link for link in DOC_LINKS if link.slug == scope
    ]
    return "\\n".join(link.model_dump_json() for link in links)"""
if "model_dump_json()" in text:
    if old in text:
        raise SystemExit(
            "FAIL: sagemath docs resource is in an ambiguous mixed state"
        )
    if new not in text:
        raise SystemExit(
            "FAIL: sagemath docs resource patch marker is inconsistent"
        )
    print("OK: sagemath docs resource already patched")
else:
    if text.count(old) != 1:
        raise SystemExit(
            "FAIL: sagemath docs resource pattern missing; upstream changed, review/remove this fix"
        )
    path.write_text(text.replace(old, new, 1), encoding="utf-8")
    if "model_dump_json()" not in path.read_text(encoding="utf-8"):
        raise SystemExit("FAIL: sagemath docs serialization patch did not land")
    print("OK: sagemath docs resource patched")
PY

"${VIRTUAL_ENV}/bin/python3" - "$ALGEBRA_TARGET" "$CORE_TARGET" <<'PY'
import pathlib
import sys

algebra_path = pathlib.Path(sys.argv[1])
core_path = pathlib.Path(sys.argv[2])

RAW_SCALAR = (
    '"(lambda _v: int(_v) if (_v in ZZ and abs(_v) > 9007199254740991) "\n'
    '    "else (float(_v) if _v in RR else str(_v)))"'
)
EXACT_INT_SCALAR = (
    "\"(lambda _v: int(_v) if (hasattr(_v, 'is_integer') and _v.is_integer()) \"\n"
    '    "else (float(_v) if _v in RR else str(_v)))"'
)
EXACT_RATIONAL_SCALAR = (
    "\"(lambda _v: int(_v) if (hasattr(_v, 'is_integer') and _v.is_integer()) \"\n"
    '    "else (str(_v) if _v in QQ else (float(_v) if _v in RR else str(_v))))"'
)


def apply_or_verify(path, old, new, label):
    text = path.read_text(encoding="utf-8")
    if new in text:
        if old in text:
            raise SystemExit(f"FAIL: {label}: old and new anchors coexist")
        print(f"OK: {label} already patched")
        return
    count = text.count(old)
    if count == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed"
        )
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")
    updated = path.read_text(encoding="utf-8")
    if new not in updated or old in updated:
        raise SystemExit(f"FAIL: {label}: patch did not land cleanly")
    print(f"OK: {label}")


algebra_text = algebra_path.read_text(encoding="utf-8")
if EXACT_RATIONAL_SCALAR in algebra_text:
    if RAW_SCALAR in algebra_text or EXACT_INT_SCALAR in algebra_text:
        raise SystemExit("FAIL: exact scalar patches are in an ambiguous mixed state")
    print("OK: exact integer results already patched")
    print("OK: exact rational results already patched")
else:
    apply_or_verify(
        algebra_path,
        RAW_SCALAR,
        EXACT_INT_SCALAR,
        "exact integer results",
    )
    apply_or_verify(
        algebra_path,
        EXACT_INT_SCALAR,
        EXACT_RATIONAL_SCALAR,
        "exact rational results",
    )
apply_or_verify(
    core_path,
    "        str(simplify(_expr))",
    "        str(_expr.simplify_full())",
    "full simplification",
)
PY

"${VIRTUAL_ENV}/bin/python3" - "$ALGEBRA_TARGET" <<'PY'
import ast
import pathlib
import re
import sys

from sage.all import QQ, RR, SR, ZZ
from sagemath_mcp.numeric import exact_int

text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
match = re.search(r"_EXACT_SCALAR = \(\n(.*?)\n\)", text, flags=re.DOTALL)
if match is None:
    raise SystemExit("FAIL: _EXACT_SCALAR definition not found")
expression = "".join(line.strip() for line in match.group(1).splitlines())
scalar = eval(
    ast.literal_eval(expression),
    {"QQ": QQ, "RR": RR, "SR": SR, "ZZ": ZZ},
)
if scalar(SR(2)) != 2 or isinstance(scalar(SR(2)), float):
    raise SystemExit("FAIL: integral Sage values must remain exact integers")
if scalar(SR(3) / 2) != "3/2" or not isinstance(scalar(SR(3) / 2), str):
    raise SystemExit("FAIL: exact rational values must remain strings")
if exact_int("9007199254740993", "large integer") != 9007199254740993:
    raise SystemExit("FAIL: decimal-string integers above 2^53 are not exact")
print("OK: exact integers, exact rationals, and large decimal strings")
PY

grep -Fq "str(_v) if _v in QQ" "$ALGEBRA_TARGET" \
  || fail "exact rational scalar patch missing"
if grep -Fq 'int(_v) if (_v in ZZ and abs(_v) > 9007199254740991)' "$ALGEBRA_TARGET"; then
  fail "raw upstream integer scalar lambda still present"
fi
grep -Fq 'str(_expr.simplify_full())' "$CORE_TARGET" \
  || fail "full simplification patch missing"
grep -Fq 'link.model_dump_json()' "$TARGET" \
  || fail "documentation JSON patch missing"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching sagemath-mcp."
