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
TPL_DIR="$SRC/src/mcp_latex_server/resources/templates"
ARTICLE_TPL="$TPL_DIR/article_template.tex"
REPORT_TPL="$TPL_DIR/report_template.tex"
BEAMER_TPL="$TPL_DIR/beamer_template.tex"
[ -f "$QUALITY" ] || fail "quality.py not found at $QUALITY"
[ -f "$SERVER_SRC" ] || fail "server.py not found at $SERVER_SRC"
[ -f "$AUTHORING_SRC" ] || fail "authoring.py not found at $AUTHORING_SRC"
[ -f "$ARTICLE_TPL" ] || fail "article_template.tex not found at $ARTICLE_TPL"
[ -f "$REPORT_TPL" ] || fail "report_template.tex not found at $REPORT_TPL"
[ -f "$BEAMER_TPL" ] || fail "beamer_template.tex not found at $BEAMER_TPL"
grep -Fq '\title{Article Template}' "$ARTICLE_TPL" \
  || fail "article title anchor missing; upstream changed"
grep -Fq '\title{Report Template}' "$REPORT_TPL" \
  || fail "report title anchor missing; upstream changed"
grep -Fq '\title{Presentation Template}' "$BEAMER_TPL" \
  || fail "beamer title anchor missing; upstream changed"
if grep -Fq '{{' "$ARTICLE_TPL" \
   || grep -Fq '{{' "$REPORT_TPL" \
   || grep -Fq '{{' "$BEAMER_TPL"; then
  fail "built-in templates already contain placeholders; review/remove this patch"
fi

grep -Fq '[chktex, "-q", "-v0", path.name]' "$QUALITY" \
  || fail "chktex -v0 pattern missing; upstream fixed or changed it, review/remove this patch"
grep -Fq 'message=f"chktex exited with code {returncode}",' "$QUALITY" \
  || fail "chktex message pattern missing; upstream changed"
grep -Fq '[latexindent, "-s", path.name]' "$QUALITY" \
  || fail "format_latex silent-mode pattern missing; upstream changed"
grep -Fq 'logger = logging.getLogger(__name__)' "$SERVER_SRC" \
  || fail "latex server logger setup missing; upstream changed"
[ "$(grep -c 'await ctx.info(' "$SERVER_SRC")" -ge 2 ] \
  || fail "deprecated ctx.info calls missing; upstream fixed or changed them"
grep -Fq 'def _write_generated(' "$AUTHORING_SRC" \
  || fail "_write_generated anchor missing; upstream changed"
grep -Fq '"Figure inserted",' "$AUTHORING_SRC" \
  || fail "insert_figure result message missing; upstream changed"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching mcp-latex-server (chktex, logging, graphicx and templates)."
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
new_message = """message=(
            "chktex completed"
            if returncode in (0, 2)
            else f"chktex exited with code {returncode}"
        ),"""
if old_chktex not in q:
    raise SystemExit("FAIL: chktex call pattern not found")
if old_message not in q:
    raise SystemExit("FAIL: chktex message pattern not found")
q = q.replace(old_chktex, new_chktex, 1)
q = q.replace(old_message, new_message, 1)
old_format = '[latexindent, "-s", path.name]'
new_format = '[latexindent, path.name]'
if q.count(old_format) != 1:
    raise SystemExit("FAIL: format_latex silent-mode anchor is not unique")
q = q.replace(old_format, new_format, 1)
quality_path.write_text(q, encoding="utf-8")

s = server_path.read_text(encoding="utf-8")
replacements = {
    (
        'await ctx.info(f"Compiling {path.name} with {engine}...")'
    ): (
        'logger.info(f"Compiling {path.name} with {engine}...")'
    ),
    (
        'await ctx.info(f"Compiling project {file_path} with {engine}...")'
    ): (
        'logger.info(f"Compiling project {file_path} with {engine}...")'
    ),
}
for old, new in replacements.items():
    if old not in s:
        raise SystemExit(f"FAIL: logging pattern not found: {old}")
    s = s.replace(old, new, 1)
server_path.write_text(s, encoding="utf-8")

a = authoring_path.read_text(encoding="utf-8")
graphicx_marker = "install_latex_mcp.sh: graphicx is added by insert_figure"
if graphicx_marker not in a:
    anchor = "def _write_generated(\n    file_path: str,\n    snippet: str,\n"
    if a.count(anchor) != 1:
        raise SystemExit("FAIL: _write_generated signature anchor is not unique")
    helper = (
        "def _ensure_package(content: str, package: str) -> str:\n"
        '    """install_latex_mcp.sh: graphicx is added by insert_figure."""\n'
        "    server = _server()\n"
        "    loaded = [name.strip() for match in server._PACKAGE_RE.finditer(content)\n"
        '              for name in match.group(1).split(",")]\n'
        "    if package in loaded:\n"
        "        return content\n"
        "    match = server._DOCUMENTCLASS_RE.search(content)\n"
        '    line = "\\\\usepackage{" + package + "}"\n'
        "    if match:\n"
        '        return content[:match.end()] + "\\n" + line + content[match.end():]\n'
        '    return line + "\\n" + content\n\n\n'
    )
    a = a.replace(anchor, helper + anchor, 1)

    sig = (
        "    snapshot: bool,\n"
        "    message: str,\n"
        ") -> AuthoringResult:\n"
        "    server = _server()\n"
        "    path = server.get_safe_path(file_path)\n"
        "    server._require_file(path)\n"
        "    content = server._read_text_file(path)\n"
        "    updated = _insert_snippet(content, snippet, section, section_level)\n"
    )
    new_sig = (
        "    snapshot: bool,\n"
        "    message: str,\n"
        "    packages: tuple[str, ...] = (),\n"
        ") -> AuthoringResult:\n"
        "    server = _server()\n"
        "    path = server.get_safe_path(file_path)\n"
        "    server._require_file(path)\n"
        "    content = server._read_text_file(path)\n"
        "    for package in packages:\n"
        "        content = _ensure_package(content, package)\n"
        "    updated = _insert_snippet(content, snippet, section, section_level)\n"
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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Adding placeholders to built-in LaTeX templates."
"$PYTHON" - "$ARTICLE_TPL" "$REPORT_TPL" "$BEAMER_TPL" <<'PY'
import pathlib
import sys


def replace_once(text, old, new, label):
    count = text.count(old)
    if count == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed"
        )
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    print(f"OK: {label}")
    return text.replace(old, new, 1)


def patch(path, pairs, front_matter):
    text = path.read_text(encoding="utf-8")
    for old, new, label in pairs:
        text = replace_once(text, old, new, label)
    path.write_text(front_matter + text, encoding="utf-8")
    updated = path.read_text(encoding="utf-8")
    if "{{title}}" not in updated or "variables:" not in updated:
        raise SystemExit(f"FAIL: {path.name}: placeholder patch did not land")


article_front = r"""---
name: article
description: A short article scaffold
variables:
  title: Article Template
  author: Your Name
  date: '\today'
  abstract: This is a template for a basic article document.
---
"""
report_front = r"""---
name: report
description: A longer report scaffold
variables:
  title: Report Template
  author: Your Name
  date: '\today'
---
"""
beamer_front = r"""---
name: beamer
description: A presentation scaffold
variables:
  title: Presentation Template
  author: Your Name
  institute: Your Institution
  date: '\today'
---
"""

patch(
    pathlib.Path(sys.argv[1]),
    [
        (
            r"\title{Article Template}",
            r"\title{{{title}}}",
            "article title placeholder",
        ),
        (r"\author{Your Name}", r"\author{{{author}}}", "article author placeholder"),
        (r"\date{\today}", r"\date{{{date}}}", "article date placeholder"),
        (
            "This is a template for a basic article document.",
            "{{abstract}}",
            "article abstract placeholder",
        ),
    ],
    article_front,
)
patch(
    pathlib.Path(sys.argv[2]),
    [
        (r"\title{Report Template}", r"\title{{{title}}}", "report title placeholder"),
        (r"\author{Your Name}", r"\author{{{author}}}", "report author placeholder"),
        (r"\date{\today}", r"\date{{{date}}}", "report date placeholder"),
    ],
    report_front,
)
patch(
    pathlib.Path(sys.argv[3]),
    [
        (
            r"\title{Presentation Template}",
            r"\title{{{title}}}",
            "beamer title placeholder",
        ),
        (r"\author{Your Name}", r"\author{{{author}}}", "beamer author placeholder"),
        (
            r"\institute{Your Institution}",
            r"\institute{{{institute}}}",
            "beamer institute placeholder",
        ),
        (r"\date{\today}", r"\date{{{date}}}", "beamer date placeholder"),
    ],
    beamer_front,
)
PY

grep -Fq '[chktex, "-q", path.name]' "$QUALITY" \
  || fail "chktex patch did not land"
grep -Fq 'message=(' "$QUALITY" \
  || fail "chktex message patch did not land"
if grep -Fq '[chktex, "-q", "-v0", path.name]' "$QUALITY"; then
  fail "old chktex call still present"
fi
grep -Fq '[latexindent, path.name]' "$QUALITY" \
  || fail "format_latex stdout patch did not land"
if grep -Fq '[latexindent, "-s", path.name]' "$QUALITY"; then
  fail "old silent format_latex call still present"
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
grep -Fq '{{title}}' "$ARTICLE_TPL" \
  || fail "article placeholder patch did not land"
grep -Fq 'variables:' "$ARTICLE_TPL" \
  || fail "article front matter did not land"
grep -Fq '{{institute}}' "$BEAMER_TPL" \
  || fail "beamer placeholder patch did not land"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it directly."
mv mcp-latex-server latex_server
"$PYTHON" -m pip install --no-cache-dir -e ./latex_server

INSTALLED_SRC="$VENV_SITE/latex_server"
QUALITY_INSTALLED="$INSTALLED_SRC/src/mcp_latex_server/quality.py"
SERVER_SRC_INSTALLED="$INSTALLED_SRC/src/mcp_latex_server/server.py"
AUTHORING_INSTALLED="$INSTALLED_SRC/src/mcp_latex_server/authoring.py"
TPL_INSTALLED="$INSTALLED_SRC/src/mcp_latex_server/resources/templates"
[ -f "$QUALITY_INSTALLED" ] || fail "installed quality.py not found"
[ -f "$SERVER_SRC_INSTALLED" ] || fail "installed server.py not found"
[ -f "$AUTHORING_INSTALLED" ] || fail "installed authoring.py not found"
[ -f "$TPL_INSTALLED/article_template.tex" ] || fail "installed article template not found"
[ -f "$TPL_INSTALLED/report_template.tex" ] || fail "installed report template not found"
[ -f "$TPL_INSTALLED/beamer_template.tex" ] || fail "installed beamer template not found"
grep -Fq '[chktex, "-q", path.name]' "$QUALITY_INSTALLED" \
  || fail "chktex patch missing in installed copy"
grep -Fq '[latexindent, path.name]' "$QUALITY_INSTALLED" \
  || fail "format_latex patch missing in installed copy"
if grep -Fq '[latexindent, "-s", path.name]' "$QUALITY_INSTALLED"; then
  fail "old silent format_latex call still present in installed copy"
fi
grep -Fq 'logger.info(f"Compiling {path.name} with {engine}...")' "$SERVER_SRC_INSTALLED" \
  || fail "logging patch missing in installed copy"
grep -Fq "$GRAPHICX_MARKER" "$AUTHORING_INSTALLED" \
  || fail "graphicx patch missing in installed copy"
grep -Fq 'packages=("graphicx",)' "$AUTHORING_INSTALLED" \
  || fail "insert_figure graphicx call missing in installed copy"
grep -Fq '{{title}}' "$TPL_INSTALLED/article_template.tex" \
  || fail "article placeholder patch missing in installed copy"
grep -Fq '{{title}}' "$TPL_INSTALLED/report_template.tex" \
  || fail "report placeholder patch missing in installed copy"
grep -Fq '{{institute}}' "$TPL_INSTALLED/beamer_template.tex" \
  || fail "beamer placeholder patch missing in installed copy"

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
            "FAIL: graphicx must be inserted exactly once: " + repr(content[:200])
        )
    if "\\includegraphics[width=0.8\\textwidth]{image.png}" not in content:
        raise SystemExit("FAIL: includegraphics line missing")
print("OK: patched insert_figure adds graphicx exactly once")
PY

# Functional check for format_latex.
# The silent mode of latexindent produces no stdout.
# The patch must return and write the formatted document.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Verifying patched format_latex."
LATEX_SERVER_BASE_PATH="$TMP" "$PYTHON" - "$TMP" <<'PY'
import asyncio
import pathlib
import sys

from mcp_latex_server.quality import format_latex

root = pathlib.Path(sys.argv[1])
tex = root / "format.tex"
tex.write_text(
    "\\documentclass{article}\n"
    "\\begin{document}\n"
    "\\begin{itemize}\n"
    "\\item one\n"
    "\\item two\n"
    "\\end{itemize}\n"
    "\\end{document}\n",
    encoding="utf-8",
)
original = tex.read_text(encoding="utf-8")
result = asyncio.run(format_latex("format.tex", in_place=True, snapshot=False))
if not result.available:
    raise SystemExit("FAIL: latexindent is unavailable to format_latex")
if not result.changed:
    raise SystemExit("FAIL: format_latex did not change unformatted content")
if "\t\\item one" not in result.content:
    raise SystemExit("FAIL: formatted content was not returned by format_latex")
if tex.read_text(encoding="utf-8") != result.content:
    raise SystemExit("FAIL: format_latex did not write formatted content in place")
second = asyncio.run(format_latex("format.tex", in_place=False, snapshot=False))
if second.changed or second.content != original.replace("\\item", "\t\\item"):
    raise SystemExit("FAIL: format_latex is not idempotent on formatted content")
print("OK: patched format_latex returns and writes formatted content")
PY

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Verifying built-in template variables."
LATEX_SERVER_BASE_PATH="$TMP" "$PYTHON" - "$TPL_INSTALLED" <<'PY'
import pathlib
import sys

from mcp_latex_server.templates import render_template

templates = pathlib.Path(sys.argv[1])
for name in ("article", "report", "beamer"):
    rendered = render_template(
        name, templates, variables={"title": "Build Smoke Title"}
    )
    if "Build Smoke Title" not in rendered.content:
        raise SystemExit(f"FAIL: {name} template did not substitute variables")
    if "title" not in rendered.variables_used:
        raise SystemExit(f"FAIL: {name} template did not advertise title variable")
print("OK: built-in LaTeX templates substitute variables")
PY

COMMIT="$(git -C "$INSTALLED_SRC" rev-parse HEAD)"
printf '%s' "$COMMIT" > "${HOME}/.mcp_latex_server_commit"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Returning to temp folder."
cd /tmp/

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing MCP-LaTeX-Server."
