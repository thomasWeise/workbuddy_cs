#!/usr/bin/env bash
# Verify that all selected WorkBuddy skills are installed and internally clean.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
HELPER="${SCRIPT_DIR}/skill_installer_lib.py"
DEPS="${SCRIPT_DIR}/verify_skill_dependencies.py"
REFS="${SCRIPT_DIR}/verify_skill_references.py"
MANIFEST="${SCRIPT_DIR}/manifest.tsv"
USER_SKILLS_DIR="${HOME}/.workbuddy/skills"
SCHOLAR_SCRIPT="${HOME}/monad_scholarkit/mcp/scholar.py"
BUILTIN_SKILLS_DIR="/opt/WorkBuddy/resources/app.asar.unpacked/resources/plugins/workbuddy-builtin/skills"
BUILTIN_PLUGINS_DIR="/opt/WorkBuddy/resources/app.asar.unpacked/resources/plugins/workbuddy-builtin/builtin-plugins"
PYTHON_BIN="${VIRTUAL_ENV:-/home/user/venv}/bin/python3"

BUILTIN_SKILLS=(
  workbuddy-pdf
  workbuddy-docx
  tdoc-orchestrator
  workbuddy-local-office-edit
  workbuddy-pptx
  workbuddy-sheetagent
  tencent-xmind
  library
  skill-creator
  marketplace-skill-installer
  recommend-connectors
  recommend-experts
  buddy-image-processing
  buddy-multimodal-generation
)

verify_skill_path() {
  local path="$1"
  local label="$2"
  [ -f "$path/SKILL.md" ] || fail "$label has no SKILL.md at $path"
  "$PYTHON_BIN" "$HELPER" validate "$path" \
    || fail "$label failed its structural verification"
}

verify_added_skill_path() {
  local path="$1"
  local label="$2"
  [ -f "$path/SKILL.md" ] || fail "$label has no SKILL.md at $path"
  "$PYTHON_BIN" "$HELPER" verify "$path" \
    || fail "$label failed its structural verification"
}

verify_skill_extras() {
  local name="$1"
  local target="$2"
  local script
  case "$name" in
    scholar-workflow)
      local check_dir
      "$PYTHON_BIN" "$target/run_auto_report.py" --help >/dev/null \
        || fail "scholar-workflow report script is not runnable"
      "$PYTHON_BIN" "$target/run_tableone_boxplot.py" --help >/dev/null \
        || fail "scholar-workflow table script is not runnable"
      for reference in search-strategies.md ima-workflow.md; do
        [ -s "$target/references/$reference" ] \
          || fail "scholar-workflow reference is missing: $reference"
      done
      for script in "$target/run_auto_report.py" "$target/run_tableone_boxplot.py"; do
        if grep -Eq 'C:[/\\]Users[/\\]asus' "$script"; then
          fail "scholar-workflow script still has hard-coded Windows paths: $script"
        fi
        grep -Fq 'from pathlib import Path' "$script" \
          || fail "scholar-workflow script has no portable path handling: $script"
      done
      [ -s "$SCHOLAR_SCRIPT" ] \
        || fail "scholar-workflow installer is missing: $SCHOLAR_SCRIPT"
      "$PYTHON_BIN" "$SCHOLAR_SCRIPT" --help >/dev/null 2>&1 \
        || fail "scholar-workflow installer is not runnable"
      check_dir="$(mktemp -d)" || fail "cannot create scholar-workflow check directory"
      SCHOLAR_OUTPUT_DIR="$check_dir" "$PYTHON_BIN" "$target/run_auto_report.py" \
        --csv "$target/sample_clinical.csv" > "$check_dir/report.log" 2>&1 \
        || { cat "$check_dir/report.log" >&2; rm -rf "$check_dir"; \
             fail "scholar-workflow auto report did not run"; }
      [ -s "$check_dir/auto_report.md" ] \
        || { rm -rf "$check_dir"; fail "scholar-workflow auto report was not written"; }
      SCHOLAR_OUTPUT_DIR="$check_dir" "$PYTHON_BIN" "$target/run_tableone_boxplot.py" \
        --csv "$target/sample_clinical.csv" > "$check_dir/box.log" 2>&1 \
        || { cat "$check_dir/box.log" >&2; rm -rf "$check_dir"; \
             fail "scholar-workflow table/boxplot script did not run"; }
      [ -s "$check_dir/figures/box_outcome.png" ] \
        || { rm -rf "$check_dir"; fail "scholar-workflow box plot was not written"; }
      rm -rf "$check_dir"
      ;;
    statistical-analysis-advisor)
      "$PYTHON_BIN" "$target/scripts/main.py" >/dev/null \
        || fail "statistical-analysis-advisor script is not runnable"
      ;;
    latex-writer)
      local check_dir
      for script in "$target"/scripts/*.py; do
        "$PYTHON_BIN" -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$script" \
          || fail "latex-writer script has invalid syntax: $script"
      done
      grep -Fq 'from body_builder import BodyBuilder' "$target/scripts/latex_generator.py" \
        || fail "latex-writer generator does not import BodyBuilder"
      [ "$(grep -Fc 'from body_builder import BodyBuilder' \
        "$target/scripts/latex_generator.py")" -eq 1 ] \
        || fail "latex-writer BodyBuilder import was applied more than once"
      grep -Fq 'from __future__ import annotations' "$target/scripts/body_builder.py" \
        || fail "latex-writer circular import repair is missing"
      grep -Fq 'template_id=args.template' "$target/scripts/latex_writer.py" \
        || fail "latex-writer --template flag is still ignored"
      grep -Fq 'fix_skills_extras.sh: single-pass escaping avoids corrupting' \
        "$target/scripts/latex_generator.py" \
        || fail "latex-writer single-pass escaping repair is missing"
      grep -Fq 'fix_skills_extras.sh: moderncv requires \name in the preamble.' \
        "$target/scripts/latex_generator.py" \
        || fail "latex-writer moderncv preamble repair is missing"
      grep -Fq 'fix_skills_extras.sh: moderncv has no abstract environment.' \
        "$target/scripts/body_builder.py" \
        || fail "latex-writer moderncv abstract repair is missing"
      grep -Fq 'fix_skills_extras.sh: moderncv has no \appendix command.' \
        "$target/scripts/body_builder.py" \
        || fail "latex-writer moderncv appendix repair is missing"
      PYTHONPATH="${target}/scripts${PYTHONPATH:+:${PYTHONPATH}}" \
        "$PYTHON_BIN" -c 'import latex_generator, latex_writer' >/dev/null \
        || fail "latex-writer modules cannot be imported together"
      command -v xelatex >/dev/null 2>&1 \
        || fail "latex-writer requires xelatex"
      PYTHONPATH="${target}/scripts${PYTHONPATH:+:${PYTHONPATH}}" \
        "$PYTHON_BIN" -c 'from pdf_builder import PDFBuilder; PDFBuilder()' >/dev/null \
        || fail "latex-writer PDF builder is not usable"
      check_dir="$(mktemp -d)" || fail "cannot create latex-writer check directory"
      cat > "$check_dir/content.json" <<'EOF'
{"description":"IEEE Transactions research paper","title":"Verifier","authors":[{"name":"Tester"}],"abstract":"Test.","sections":[{"title":"Intro","content":"Hello world."}]}
EOF
      "$PYTHON_BIN" "$target/scripts/latex_writer.py" --template ieee-trans \
        --output "$check_dir/document.pdf" --content "$check_dir/content.json" \
        > "$check_dir/writer.log" 2>&1 \
        || { cat "$check_dir/writer.log" >&2; rm -rf "$check_dir"; \
             fail "latex-writer document generation failed"; }
      [ -s "$check_dir/document.pdf" ] \
        || { rm -rf "$check_dir"; fail "latex-writer did not produce a PDF"; }
      grep -Fq 'IEEEtran' "$check_dir/document.tex" \
        || { rm -rf "$check_dir"; fail "latex-writer --template was not honored"; }
      "$PYTHON_BIN" - "$target/scripts" <<'PY' \
        || { rm -rf "$check_dir"; fail "latex-writer template coverage failed"; }
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member,import-error
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import sys

sys.path.insert(0, sys.argv[1])
from latex_generator import LaTeXGenerator  # type: ignore[import-not-found]
from latex_writer import LaTeXWriter  # type: ignore[import-not-found]
from template_manager import TemplateManager  # type: ignore[import-not-found]

content = {
    "title": "Verifier",
    "authors": [{"name": "Ada Lovelace"}],
    "abstract": "50% & $x^2$ # _ { } ~",
    "sections": [{"title": "Intro", "content": "Hello 100% & $a_1$."}],
    "appendices": [{"title": "Extra", "content": "More."}],
    "bibliography": [{"entry": "A. Author, A paper, 2026."}],
}
writer = LaTeXWriter()
document = writer._build_document_structure(content)
for template in TemplateManager().list_templates():
    latex = LaTeXGenerator(template).generate(document)
    assert "\\begin{document}" in latex, template.id
    assert "\\end{document}" in latex, template.id
    result = writer.create_document("test", content, template_id=template.id)
    assert result["success"], (template.id, result["error_message"])
    assert result["pdf_bytes"], template.id
print("OK: all latex-writer templates generate documents")
PY
      rm -rf "$check_dir"
      ;;
    nature-figure)
      "$PYTHON_BIN" -c 'import matplotlib.pyplot, numpy' >/dev/null 2>&1 \
        || fail "nature-figure requires matplotlib and numpy"
      [ -s "$target/scripts/auto_figure.py" ] \
        || fail "nature-figure auto_figure.py is missing"
      "$PYTHON_BIN" "$target/scripts/auto_figure.py" --help >/dev/null 2>&1 \
        || fail "nature-figure auto_figure.py is not runnable"
      ;;
    pandoc-convert)
      command -v pandoc >/dev/null 2>&1 \
        || fail "pandoc-convert requires the pandoc CLI"
      ;;
  esac
}

find_builtin_skill() {
  local name="$1"
  local path=""
  local file=""
  if [ -f "${BUILTIN_SKILLS_DIR}/${name}/SKILL.md" ]; then
    printf '%s\n' "${BUILTIN_SKILLS_DIR}/${name}"
    return 0
  fi
  local files=()
  mapfile -d '' files < <(find "$BUILTIN_PLUGINS_DIR" -maxdepth 5 -type f -name SKILL.md -print0)
  for file in "${files[@]}"; do
    path="${file%/SKILL.md}"
    if [ "${path##*/}" = "$name" ]; then
      printf '%s\n' "$path"
      return 0
    fi
  done
  fail "built-in skill $name was not found"
}

[ -f "$MANIFEST" ] || fail "manifest not found: $MANIFEST"
[ -f "$HELPER" ] || fail "helper module not found: $HELPER"
[ -f "$DEPS" ] || fail "dependency checker not found: $DEPS"
[ -x "$PYTHON_BIN" ] || fail "venv python3 is missing: $PYTHON_BIN"

for name in "${BUILTIN_SKILLS[@]}"; do
  builtin_path=$(find_builtin_skill "$name")
  verify_skill_path "$builtin_path" "built-in skill $name"
done
log "OK: ${#BUILTIN_SKILLS[@]} built-in skills are present"

added_count=0
while IFS='|' read -r name source extra || [ -n "$name" ]; do
  name="${name%$'\r'}"
  source="${source%$'\r'}"
  extra="${extra%$'\r'}"
  case "$name" in
    ''|'#'*|'name') continue ;;
  esac
  [ -z "$extra" ] || fail "manifest must contain exactly two columns: name|source"
  case "$source" in
    skillhub:*|github:*|http://*|https://*) ;;
    *) fail "skill $name has a non-remote source in the manifest: $source" ;;
  esac
  target="${USER_SKILLS_DIR}/${name}"
  verify_added_skill_path "$target" "added skill $name"
  [ -f "$target/_wb_installed_skill.json" ] \
    || fail "added skill $name has no installation marker"
  grep -Fq "\"name\":\"$name\"" "$target/_wb_installed_skill.json" \
    || fail "installation marker has the wrong name for $name"
  grep -Fq "\"source\":\"$source\"" "$target/_wb_installed_skill.json" \
    || fail "installation marker has the wrong source for $name"
  verify_skill_extras "$name" "$target"
  added_count=$((added_count + 1))
done < "$MANIFEST"
[ "$added_count" -gt 0 ] || fail "no added skills were found in the manifest"
log "OK: $added_count added skills are present"
log "OK: skill-specific checks passed"

"$PYTHON_BIN" "$DEPS" || fail "Python skill dependencies are incomplete"
"$PYTHON_BIN" "$REFS" || fail "transitive skill reference verification failed"
log "OK: WorkBuddy skill verification passed"
