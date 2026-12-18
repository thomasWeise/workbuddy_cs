#!/usr/bin/env bash
# Fail-visible patches: serialize Sage documentation links as JSON text, keep
# integer results exact, and use full symbolic simplification.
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

p = pathlib.Path(sys.argv[1])
s = p.read_text(encoding="utf-8")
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
if old not in s:
    raise SystemExit(
        "FAIL: sagemath docs resource pattern missing; upstream changed, review/remove this fix"
    )
p.write_text(s.replace(old, new, 1), encoding="utf-8")
if "model_dump_json" not in p.read_text(encoding="utf-8"):
    raise SystemExit("FAIL: sagemath docs serialization patch did not land")
print("OK: sagemath docs resource patched")
PY

"${VIRTUAL_ENV}/bin/python3" - "$ALGEBRA_TARGET" "$CORE_TARGET" <<'PY'
import pathlib
import sys

algebra_path = pathlib.Path(sys.argv[1])
core_path = pathlib.Path(sys.argv[2])


def replace_once(path, old, new, label):
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    if count == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed"
        )
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")
    updated = path.read_text(encoding="utf-8")
    if new not in updated:
        raise SystemExit(f"FAIL: {label}: patch did not land")
    if old in updated:
        raise SystemExit(f"FAIL: {label}: old anchor still present")
    print(f"OK: {label}")


replace_once(
    algebra_path,
    '"(lambda _v: int(_v) if (_v in ZZ and abs(_v) > 9007199254740991) "\n'
    '    "else (float(_v) if _v in RR else str(_v)))"',
    "\"(lambda _v: int(_v) if (hasattr(_v, 'is_integer') and _v.is_integer()) \"\n"
    '    "else (float(_v) if _v in RR else str(_v)))"',
    "exact integer results",
)
replace_once(
    core_path,
    "        str(simplify(_expr))",
    "        str(_expr.simplify_full())",
    "full simplification",
)
PY

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching sagemath-mcp."
