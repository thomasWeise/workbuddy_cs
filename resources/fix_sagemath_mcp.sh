#!/usr/bin/env bash
# Fail-visible patch: serialize Sage documentation links as JSON text.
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

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching sagemath-mcp docs resource."

[ -f "$TARGET" ] || fail "sagemath_mcp/tools/session.py not found at $TARGET"

"${VIRTUAL_ENV}/bin/python3" - "$TARGET" <<'PY'
import pathlib
import sys

p = pathlib.Path(sys.argv[1])
s = p.read_text(encoding="utf-8")
old = '''@mcp.resource("resource://sagemath/docs/{scope}")
async def documentation_resource(scope: str, ctx: Context | None = None) -> list[DocumentationLink]:
    del ctx
    if scope == "all":
        return DOC_LINKS
    return [link for link in DOC_LINKS if link.slug == scope]'''
new = '''@mcp.resource("resource://sagemath/docs/{scope}")
async def documentation_resource(scope: str, ctx: Context | None = None) -> str:
    del ctx
    links = DOC_LINKS if scope == "all" else [
        link for link in DOC_LINKS if link.slug == scope
    ]
    return "\\n".join(link.model_dump_json() for link in links)'''
if old not in s:
    raise SystemExit("FAIL: sagemath docs resource pattern missing; upstream changed, review/remove this fix")
p.write_text(s.replace(old, new, 1), encoding="utf-8")
if "model_dump_json" not in p.read_text(encoding="utf-8"):
    raise SystemExit("FAIL: sagemath docs serialization patch did not land")
print("OK: sagemath docs resource patched")
PY

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching sagemath-mcp."
