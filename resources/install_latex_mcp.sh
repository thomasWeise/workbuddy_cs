#!/bin/bash -
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${VIRTUAL_ENV}/bin/python3"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"
VENV_SITE="$(venv_site "$PYTHON")"
GRAPHICX_MARKER='install_latex_mcp.sh: graphicx is added by insert_figure'

log "Now installing MCP-LaTeX-Server."
cd "$VENV_SITE" || fail "cannot change directory to $VENV_SITE"

log "Now cloning the server."
[ ! -e mcp-latex-server ] || fail "mcp-latex-server already exists in $VENV_SITE"
[ ! -e latex_server ] || fail "latex_server already exists in $VENV_SITE"
git_clone "https://github.com/RobertoDure/mcp-latex-server.git" mcp-latex-server --label mcp-latex-server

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

log "Patching mcp-latex-server (chktex, logging, graphicx and templates)."
/bin/bash "$PATCH_SH" \
  "$QUALITY" \
  "${PATCH_DIR}/install_latex_mcp/QUALITY/install_latex_mcp_QUALITY_1_chktex_call_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/QUALITY/install_latex_mcp_QUALITY_1_chktex_call_replacement.txt" \
  --omit-trailing-newline \
  --marker '[chktex, "-q", path.name]' \
  --label 'chktex call' \
  || fail "patch failed: chktex call"

/bin/bash "$PATCH_SH" \
  "$QUALITY" \
  "${PATCH_DIR}/install_latex_mcp/QUALITY/install_latex_mcp_QUALITY_2_chktex_message_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/QUALITY/install_latex_mcp_QUALITY_2_chktex_message_replacement.txt" \
  --omit-trailing-newline \
  --marker 'if returncode in (0, 2)' \
  --label 'chktex message' \
  || fail "patch failed: chktex message"

/bin/bash "$PATCH_SH" \
  "$QUALITY" \
  "${PATCH_DIR}/install_latex_mcp/QUALITY/install_latex_mcp_QUALITY_3_latexindent_call_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/QUALITY/install_latex_mcp_QUALITY_3_latexindent_call_replacement.txt" \
  --omit-trailing-newline \
  --marker '[latexindent, path.name]' \
  --label 'latexindent call' \
  || fail "patch failed: latexindent call"

/bin/bash "$PATCH_SH" \
  "$SERVER_SRC" \
  "${PATCH_DIR}/install_latex_mcp/SERVER_SRC/install_latex_mcp_SERVER_SRC_1_compiling_log_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/SERVER_SRC/install_latex_mcp_SERVER_SRC_1_compiling_log_replacement.txt" \
  --omit-trailing-newline \
  --marker 'logger.info(f"Compiling {path.name} with {engine}...")' \
  --label 'compiling log' \
  || fail "patch failed: compiling log"

/bin/bash "$PATCH_SH" \
  "$SERVER_SRC" \
  "${PATCH_DIR}/install_latex_mcp/SERVER_SRC/install_latex_mcp_SERVER_SRC_2_compiling_project_log_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/SERVER_SRC/install_latex_mcp_SERVER_SRC_2_compiling_project_log_replacement.txt" \
  --omit-trailing-newline \
  --marker 'logger.info(f"Compiling project {file_path} with {engine}...")' \
  --label 'compiling project log' \
  || fail "patch failed: compiling project log"

/bin/bash "$PATCH_SH" \
  "$AUTHORING_SRC" \
  "${PATCH_DIR}/install_latex_mcp/AUTHORING_SRC/install_latex_mcp_AUTHORING_SRC_1_ensure_package_helper_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/AUTHORING_SRC/install_latex_mcp_AUTHORING_SRC_1_ensure_package_helper_replacement.txt" \
  --include-trailing-newline \
  --marker 'loaded = [name.strip() for match in server._PACKAGE_RE.finditer(content)' \
  --label 'ensure package helper' \
  || fail "patch failed: ensure package helper"

/bin/bash "$PATCH_SH" \
  "$AUTHORING_SRC" \
  "${PATCH_DIR}/install_latex_mcp/AUTHORING_SRC/install_latex_mcp_AUTHORING_SRC_2_write_generated_signature_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/AUTHORING_SRC/install_latex_mcp_AUTHORING_SRC_2_write_generated_signature_replacement.txt" \
  --include-trailing-newline \
  --marker 'content = _ensure_package(content, package)' \
  --label 'write generated signature' \
  || fail "patch failed: write generated signature"

/bin/bash "$PATCH_SH" \
  "$AUTHORING_SRC" \
  "${PATCH_DIR}/install_latex_mcp/AUTHORING_SRC/install_latex_mcp_AUTHORING_SRC_3_insert_figure_call_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/AUTHORING_SRC/install_latex_mcp_AUTHORING_SRC_3_insert_figure_call_replacement.txt" \
  --include-trailing-newline \
  --marker 'packages=("graphicx",),' \
  --label 'insert figure call' \
  || fail "patch failed: insert figure call"

log "Adding placeholders to built-in LaTeX templates."
/bin/bash "$PATCH_SH" \
  "$ARTICLE_TPL" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_1_article_title_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_1_article_title_replacement.txt" \
  --omit-trailing-newline \
  --marker '\title{{{title}}}' \
  --label 'article title' \
  || fail "patch failed: article title"

/bin/bash "$PATCH_SH" \
  "$ARTICLE_TPL" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_2_article_author_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_2_article_author_replacement.txt" \
  --omit-trailing-newline \
  --marker '\author{{{author}}}' \
  --label 'article author' \
  || fail "patch failed: article author"

/bin/bash "$PATCH_SH" \
  "$ARTICLE_TPL" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_3_article_date_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_3_article_date_replacement.txt" \
  --omit-trailing-newline \
  --marker '\date{{{date}}}' \
  --label 'article date' \
  || fail "patch failed: article date"

/bin/bash "$PATCH_SH" \
  "$ARTICLE_TPL" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_4_article_abstract_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_4_article_abstract_replacement.txt" \
  --omit-trailing-newline \
  --marker '{{abstract}}' \
  --label 'article abstract' \
  || fail "patch failed: article abstract"

/bin/bash "$PATCH_SH" \
  "$REPORT_TPL" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_1_report_title_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_1_report_title_replacement.txt" \
  --omit-trailing-newline \
  --marker '\title{{{title}}}' \
  --label 'report title' \
  || fail "patch failed: report title"

/bin/bash "$PATCH_SH" \
  "$REPORT_TPL" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_2_report_author_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_2_report_author_replacement.txt" \
  --omit-trailing-newline \
  --marker '\author{{{author}}}' \
  --label 'report author' \
  || fail "patch failed: report author"

/bin/bash "$PATCH_SH" \
  "$REPORT_TPL" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_3_report_date_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_3_report_date_replacement.txt" \
  --omit-trailing-newline \
  --marker '\date{{{date}}}' \
  --label 'report date' \
  || fail "patch failed: report date"

/bin/bash "$PATCH_SH" \
  "$BEAMER_TPL" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_1_beamer_title_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_1_beamer_title_replacement.txt" \
  --omit-trailing-newline \
  --marker '\title{{{title}}}' \
  --label 'beamer title' \
  || fail "patch failed: beamer title"

/bin/bash "$PATCH_SH" \
  "$BEAMER_TPL" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_2_beamer_institute_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_2_beamer_institute_replacement.txt" \
  --omit-trailing-newline \
  --marker '\institute{{{institute}}}' \
  --label 'beamer institute' \
  || fail "patch failed: beamer institute"

/bin/bash "$PATCH_SH" \
  "$BEAMER_TPL" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_3_beamer_author_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_3_beamer_author_replacement.txt" \
  --omit-trailing-newline \
  --marker '\author{{{author}}}' \
  --label 'beamer author' \
  || fail "patch failed: beamer author"

/bin/bash "$PATCH_SH" \
  "$BEAMER_TPL" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_4_beamer_date_anchor.txt" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_4_beamer_date_replacement.txt" \
  --omit-trailing-newline \
  --marker '\date{{{date}}}' \
  --label 'beamer date' \
  || fail "patch failed: beamer date"

log "Adding YAML front matter to built-in LaTeX templates."
/bin/bash "$PATCH_SH" \
  "$ARTICLE_TPL" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_5_article_front_matter_anchor.regex" \
  "${PATCH_DIR}/install_latex_mcp/ARTICLE_TPL/install_latex_mcp_ARTICLE_TPL_5_article_front_matter_replacement.txt" \
  --include-trailing-newline \
  --anchor-is-regex \
  --marker 'name: article' \
  --label 'article front matter' \
  || fail "patch failed: article front matter"

/bin/bash "$PATCH_SH" \
  "$REPORT_TPL" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_4_report_front_matter_anchor.regex" \
  "${PATCH_DIR}/install_latex_mcp/REPORT_TPL/install_latex_mcp_REPORT_TPL_4_report_front_matter_replacement.txt" \
  --include-trailing-newline \
  --anchor-is-regex \
  --marker 'name: report' \
  --label 'report front matter' \
  || fail "patch failed: report front matter"

/bin/bash "$PATCH_SH" \
  "$BEAMER_TPL" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_5_beamer_front_matter_anchor.regex" \
  "${PATCH_DIR}/install_latex_mcp/BEAMER_TPL/install_latex_mcp_BEAMER_TPL_5_beamer_front_matter_replacement.txt" \
  --include-trailing-newline \
  --anchor-is-regex \
  --marker 'name: beamer' \
  --label 'beamer front matter' \
  || fail "patch failed: beamer front matter"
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

log "Patching mcp-latex-server for multiple base directories."
[ -f /tmp/fix_latex_mcp_workspace_roots.sh ] \
  || fail "fix_latex_mcp_workspace_roots.sh was not mounted at /tmp/fix_latex_mcp_workspace_roots.sh"
/bin/bash /tmp/fix_latex_mcp_workspace_roots.sh "$SRC/src/mcp_latex_server" \
  || fail "multi-root patch failed for source tree"
grep -Fq 'BASE_PATHS = tuple(_configured_base_paths())' "$SERVER_SRC" \
  || fail "multi-root configuration patch did not land in source tree"
grep -Fq 'base = server.base_for(path)' "$AUTHORING_SRC" \
  || fail "authoring multi-root relative path patch did not land in source tree"

log "Now installing it directly."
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
grep -Fq 'BASE_PATHS = tuple(_configured_base_paths())' "$SERVER_SRC_INSTALLED" \
  || fail "multi-root configuration patch missing in installed copy"
grep -Fq 'def base_for(path: Path) -> Path | None:' "$SERVER_SRC_INSTALLED" \
  || fail "multi-root resolver patch missing in installed copy"
grep -Fq 'base = server.base_for(path)' "$AUTHORING_INSTALLED" \
  || fail "authoring multi-root relative path patch missing in installed copy"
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
log "Verifying patched insert_figure."
TMP="$("$PYTHON" -c 'import tempfile; print(tempfile.mkdtemp(prefix="latex_graphicx_"))')"
trap 'rm -rf "$TMP"' EXIT
LATEX_SERVER_BASE_PATH="$TMP" "$PYTHON" - "$TMP" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import pathlib
import sys

from mcp_latex_server.authoring import insert_figure  # type: ignore[import-untyped]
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
log "Verifying patched format_latex."
LATEX_SERVER_BASE_PATH="$TMP" "$PYTHON" - "$TMP" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import asyncio
import pathlib
import sys

from mcp_latex_server.quality import format_latex  # type: ignore[import-untyped]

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

log "Verifying built-in template variables."
LATEX_SERVER_BASE_PATH="$TMP" "$PYTHON" - "$TPL_INSTALLED" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import pathlib
import sys

from mcp_latex_server.templates import render_template  # type: ignore[import-untyped]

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

log "Returning to temp folder."
cd /tmp/ || fail "cannot change directory to /tmp/"

log "Done installing MCP-LaTeX-Server."
