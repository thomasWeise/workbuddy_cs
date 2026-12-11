#!/bin/bash -
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${VIRTUAL_ENV}/bin/python3"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"
VENV_SITE="$("$PYTHON" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
GRAPHICX_MARKER='install_latex_mcp.sh: graphicx is added by insert_figure'

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing MCP-LaTeX-Server."
cd "$VENV_SITE"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning the server."
[ ! -e mcp-latex-server ] || fail "mcp-latex-server already exists in $VENV_SITE"
[ ! -e latex_server ] || fail "latex_server already exists in $VENV_SITE"
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/RobertoDure/mcp-latex-server.git" mcp-latex-server

# Do the fail-fast fixes before installing.
SRC="$VENV_SITE/mcp-latex-server"
QUALITY="$SRC/src/mcp_latex_server/quality.py"
SERVER_SRC="$SRC/src/mcp_latex_server/server.py"
AUTHORING_SRC="$SRC/src/mcp_latex_server/authoring.py"
[ -f "$QUALITY" ] || fail "quality.py not found at $QUALITY"
[ -f "$SERVER_SRC" ] || fail "server.py not found at $SERVER_SRC"
[ -f "$AUTHORING_SRC" ] || fail "authoring.py not found at $AUTHORING_SRC"

grep -Fq '[chktex, "-q", "-v0", path.name]' "$QUALITY" \
  || fail "chktex -v0 pattern missing; upstream fixed or changed it, review/remove this patch"
grep -Fq 'message=f"chktex exited with code {returncode}",' "$QUALITY" \
  || fail "chktex message pattern missing; upstream changed"
grep -Fq 'logger = logging.getLogger(__name__)' "$SERVER_SRC" \
  || fail "latex server logger setup missing; upstream changed"
[ "$(grep -c 'await ctx.info(' "$SERVER_SRC")" -ge 2 ] \
  || fail "deprecated ctx.info calls missing; upstream fixed or changed them"
grep -Fq 'def _write_generated(' "$AUTHORING_SRC" \
  || fail "_write_generated anchor missing; upstream changed"
grep -Fq '"Figure inserted",' "$AUTHORING_SRC" \
  || fail "insert_figure result message missing; upstream changed"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching mcp-latex-server (chktex, logging and graphicx)."
"$PYTHON" - "$QUALITY" "$SERVER_SRC" "$AUTHORING_SRC" <<'PY'
import pathlib
import sys

quality_path = pathlib.Path(sys.argv[1])
server_path = pathlib.Path(sys.argv[2])
authoring_path = pathlib.Path(sys.argv[3])

q = quality_path.read_text(encoding="utf-8")
old_chktex = '[chktex, "-q", "-v0", path.name]'
new_chktex = '[chktex, "-q", path.name]'
old_message = 'message=f"chktex exited with code {returncode}",'
new_message = '''message=(
            "chktex completed"
            if returncode in (0, 2)
            else f"chktex exited with code {returncode}"
        ),'''
if old_chktex not in q:
    raise SystemExit("FAIL: chktex call pattern not found")
if old_message not in q:
    raise SystemExit("FAIL: chktex message pattern not found")
q = q.replace(old_chktex, new_chktex, 1)
q = q.replace(old_message, new_message, 1)
quality_path.write_text(q, encoding="utf-8")

s = server_path.read_text(encoding="utf-8")
replacements = {
    'await ctx.info(f"Compiling {path.name} with {engine}...")':
        'logger.info(f"Compiling {path.name} with {engine}...")',
    'await ctx.info(f"Compiling project {file_path} with {engine}...")':
        'logger.info(f"Compiling project {file_path} with {engine}...")',
}
for old, new in replacements.items():
    if old not in s:
        raise SystemExit(f"FAIL: logging pattern not found: {old}")
    s = s.replace(old, new, 1)
server_path.write_text(s, encoding="utf-8")

a = authoring_path.read_text(encoding="utf-8")
graphicx_marker = "install_latex_mcp.sh: graphicx is added by insert_figure"
if graphicx_marker not in a:
    anchor = 'def _write_generated(\n    file_path: str,\n    snippet: str,\n'
    if a.count(anchor) != 1:
        raise SystemExit("FAIL: _write_generated signature anchor is not unique")
    helper = (
        'def _ensure_package(content: str, package: str) -> str:\n'
        '    """install_latex_mcp.sh: graphicx is added by insert_figure."""\n'
        '    server = _server()\n'
        '    loaded = [name.strip() for match in server._PACKAGE_RE.finditer(content)\n'
        '              for name in match.group(1).split(",")]\n'
        '    if package in loaded:\n'
        '        return content\n'
        '    match = server._DOCUMENTCLASS_RE.search(content)\n'
        '    line = "\\\\usepackage{" + package + "}"\n'
        '    if match:\n'
        '        return content[:match.end()] + "\\n" + line + content[match.end():]\n'
        '    return line + "\\n" + content\n\n\n'
    )
    a = a.replace(anchor, helper + anchor, 1)

    sig = (
        '    snapshot: bool,\n'
        '    message: str,\n'
        ') -> AuthoringResult:\n'
        '    server = _server()\n'
        '    path = server.get_safe_path(file_path)\n'
        '    server._require_file(path)\n'
        '    content = server._read_text_file(path)\n'
        '    updated = _insert_snippet(content, snippet, section, section_level)\n'
    )
    new_sig = (
        '    snapshot: bool,\n'
        '    message: str,\n'
        '    packages: tuple[str, ...] = (),\n'
        ') -> AuthoringResult:\n'
        '    server = _server()\n'
        '    path = server.get_safe_path(file_path)\n'
        '    server._require_file(path)\n'
        '    content = server._read_text_file(path)\n'
        '    for package in packages:\n'
        '        content = _ensure_package(content, package)\n'
        '    updated = _insert_snippet(content, snippet, section, section_level)\n'
    )
    if a.count(sig) != 1:
        raise SystemExit("FAIL: _write_generated body anchor is not unique")
    a = a.replace(sig, new_sig, 1)

    call = '        snapshot,\n        "Figure inserted",\n    )\n'
    new_call = (
        '        snapshot,\n        "Figure inserted",\n'
        '        packages=("graphicx",),\n    )\n'
    )
    if a.count(call) != 1:
        raise SystemExit("FAIL: insert_figure call anchor is not unique")
    a = a.replace(call, new_call, 1)
    authoring_path.write_text(a, encoding="utf-8")
PY

grep -Fq '[chktex, "-q", path.name]' "$QUALITY" \
  || fail "chktex patch did not land"
grep -Fq 'message=(' "$QUALITY" \
  || fail "chktex message patch did not land"
if grep -Fq '[chktex, "-q", "-v0", path.name]' "$QUALITY"; then
  fail "old chktex call still present"
fi
grep -Fq 'logger.info(f"Compiling {path.name} with {engine}...")' "$SERVER_SRC" \
  || fail "file compilation logging patch did not land"
grep -Fq 'logger.info(f"Compiling project {file_path} with {engine}...")' "$SERVER_SRC" \
  || fail "project compilation logging patch did not land"
if grep -Fq 'await ctx.info(' "$SERVER_SRC"; then
  fail "deprecated ctx.info calls still present"
fi
grep -Fq "$GRAPHICX_MARKER" "$AUTHORING_SRC" \
  || fail "graphicx patch did not land"
grep -Fq 'packages=("graphicx",)' "$AUTHORING_SRC" \
  || fail "insert_figure graphicx call did not land"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it directly."
mv mcp-latex-server latex_server
"$PYTHON" -m pip install --no-cache-dir -e ./latex_server

INSTALLED_SRC="$VENV_SITE/latex_server"
QUALITY_INSTALLED="$INSTALLED_SRC/src/mcp_latex_server/quality.py"
SERVER_SRC_INSTALLED="$INSTALLED_SRC/src/mcp_latex_server/server.py"
AUTHORING_INSTALLED="$INSTALLED_SRC/src/mcp_latex_server/authoring.py"
[ -f "$QUALITY_INSTALLED" ] || fail "installed quality.py not found"
[ -f "$SERVER_SRC_INSTALLED" ] || fail "installed server.py not found"
[ -f "$AUTHORING_INSTALLED" ] || fail "installed authoring.py not found"
grep -Fq '[chktex, "-q", path.name]' "$QUALITY_INSTALLED" \
  || fail "chktex patch missing in installed copy"
grep -Fq 'logger.info(f"Compiling {path.name} with {engine}...")' "$SERVER_SRC_INSTALLED" \
  || fail "logging patch missing in installed copy"
grep -Fq "$GRAPHICX_MARKER" "$AUTHORING_INSTALLED" \
  || fail "graphicx patch missing in installed copy"
grep -Fq 'packages=("graphicx",)' "$AUTHORING_INSTALLED" \
  || fail "insert_figure graphicx call missing in installed copy"

# Functional check: the patched insert_figure adds graphicx exactly once and
# keeps the generated document compilable.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Verifying patched insert_figure."
TMP="$("$PYTHON" -c 'import tempfile; print(tempfile.mkdtemp(prefix="latex_graphicx_"))')"
trap 'rm -rf "$TMP"' EXIT
LATEX_SERVER_BASE_PATH="$TMP" "$PYTHON" - "$TMP" <<'PY'
import pathlib
import sys

from mcp_latex_server.authoring import insert_figure
from PIL import Image

root = pathlib.Path(sys.argv[1])
tex = root / "smoke.tex"
tex.write_text(
    "\\documentclass{article}\n\\begin{document}\nHello\n\\end{document}\n",
    encoding="utf-8",
)
image = root / "image.png"
Image.new("RGB", (16, 16), "white").save(image)
for _ in range(2):
    result = insert_figure("smoke.tex", "image.png", snapshot=False)
    if not result.success:
        raise SystemExit("FAIL: patched insert_figure reported failure")
    content = tex.read_text(encoding="utf-8")
    if content.count("\\usepackage{graphicx}") != 1:
        raise SystemExit(
            "FAIL: graphicx must be inserted exactly once: "
            + repr(content[:200])
        )
    if "\\includegraphics[width=0.8\\textwidth]{image.png}" not in content:
        raise SystemExit("FAIL: includegraphics line missing")
print("OK: patched insert_figure adds graphicx exactly once")
PY

COMMIT="$(git -C "$INSTALLED_SRC" rev-parse HEAD)"
printf '%s' "$COMMIT" > "${HOME}/.mcp_latex_server_commit"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Returning to temp folder."
cd /tmp/

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing MCP-LaTeX-Server."
