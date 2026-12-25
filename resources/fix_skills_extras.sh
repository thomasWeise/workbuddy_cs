#!/usr/bin/env bash
# Install the auto-figure helper and the scholar-workflow reference files.
# The published nature-figure skill points at a path that is not shipped in the image.
# The scholar-workflow skill references two files that are not shipped in the image.
# Repair the latex-writer skill's missing BodyBuilder import and its ignored
# --template flag.
# Replace the scholar-workflow helper scripts' hard-coded Windows paths with
# environment-driven, portable Linux defaults.
# Every repair goes through the unified, fail-fast patch.sh utility.
# If an anchor has moved because a skill changed, the build fails.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER_SKILLS_DIR="${HOME}/.workbuddy/skills"
NATURE_DIR="${USER_SKILLS_DIR}/nature-figure"
SCHOLAR_DIR="${USER_SKILLS_DIR}/scholar-workflow"
LATEX_DIR="${USER_SKILLS_DIR}/latex-writer"
REF_DIR="${SCHOLAR_DIR}/references"
OPENCLAW_DIR="${HOME}/.openclaw/workspace/skills/nature-paper-hub/scripts"

SOURCE_FIGURE="${SCRIPT_DIR}/skills/extras/nature-figure/scripts/auto_figure.py"
REPO_DIR="${SCHOLAR_REFS_SOURCE:-${HOME}/monad_scholarkit}"
SKILL_MD="${NATURE_DIR}/SKILL.md"
WB_FIGURE="${NATURE_DIR}/scripts/auto_figure.py"
OPENCLAW_FIGURE="${OPENCLAW_DIR}/auto_figure.py"
LW_GENERATOR="${LATEX_DIR}/scripts/latex_generator.py"
LW_BODY="${LATEX_DIR}/scripts/body_builder.py"
LW_WRITER="${LATEX_DIR}/scripts/latex_writer.py"
SW_REPORT="${SCHOLAR_DIR}/run_auto_report.py"
SW_TABLEONE="${SCHOLAR_DIR}/run_tableone_boxplot.py"
PANDOC_SKILL="${USER_SKILLS_DIR}/pandoc-convert/SKILL.md"
PANDOC_SCRIPT="${USER_SKILLS_DIR}/pandoc-convert/scripts/pandoc-convert.sh"

NEW_COMMAND="python3 ~/.workbuddy/skills/nature-figure/scripts/auto_figure.py \\"
MARKER='WORKBUDDY_SKILL_EXTRAS_FIX'
MARKER_FILE="${USER_SKILLS_DIR}/${MARKER}"
PYTHON_BIN="${VIRTUAL_ENV:-/home/user/venv}/bin/python3"
SHELLCHECK="$(command -v shellcheck || true)"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"
PATCH_EXTRAS="${PATCH_DIR}/fix_skills_extras"

apply_patch() {
  local target="$1"
  local directory="$2"
  local stem="$3"
  local marker="$4"
  local label="$5"
  /bin/bash "$PATCH_SH" \
    "$target" \
    "${PATCH_EXTRAS}/${directory}/${stem}_anchor.txt" \
    "${PATCH_EXTRAS}/${directory}/${stem}_replacement.txt" \
    --omit-trailing-newline \
    --marker "$marker" \
    --label "$label" \
    || fail "patch failed: $label"
}

verify_state() {
  local script
  [ -s "$WB_FIGURE" ] || return 1
  [ -s "$OPENCLAW_FIGURE" ] || return 1
  "$PYTHON_BIN" "$WB_FIGURE" --help >/dev/null 2>&1 || return 1
  "$PYTHON_BIN" "$OPENCLAW_FIGURE" --help >/dev/null 2>&1 || return 1
  [ -s "${REF_DIR}/search-strategies.md" ] || return 1
  [ -s "${REF_DIR}/ima-workflow.md" ] || return 1
  grep -Fq "$NEW_COMMAND" "$SKILL_MD" || return 1
  grep -Fq "$MARKER" "$SKILL_MD" || return 1
  grep -Fq 'from body_builder import BodyBuilder' "$LW_GENERATOR" || return 1
  [ "$(grep -Fc 'from body_builder import BodyBuilder' "$LW_GENERATOR")" -eq 1 ] \
    || return 1
  grep -Fq 'from __future__ import annotations' "$LW_BODY" || return 1
  grep -Fq 'def escape_latex(text: str)' "$LW_BODY" || return 1
  grep -Fq 'template_id=args.template' "$LW_WRITER" || return 1
  grep -Fq 'fix_skills_extras.sh: moderncv requires \name in the preamble.' \
    "$LW_GENERATOR" || return 1
  grep -Fq 'fix_skills_extras.sh: moderncv \name is emitted in the preamble.' \
    "$LW_BODY" || return 1
  grep -Fq 'fix_skills_extras.sh: moderncv has no abstract environment.' \
    "$LW_BODY" || return 1
  grep -Fq 'fix_skills_extras.sh: single-pass escaping avoids corrupting' \
    "$LW_GENERATOR" || return 1
  grep -Fq 'fix_skills_extras.sh: moderncv has no \appendix command.' \
    "$LW_BODY" || return 1
  grep -Fq "Pandoc is available as \`pandoc\` on \`PATH\`" "$PANDOC_SKILL" \
    || return 1
  ! grep -Fq '" $@ "' "$PANDOC_SCRIPT" || return 1
  [ -z "$SHELLCHECK" ] || "$SHELLCHECK" "$PANDOC_SCRIPT" >/dev/null 2>&1 \
    || return 1
  if grep -Fq 'lines.append(f"\\name{' "$LW_BODY"; then
    return 1
  fi
  PYTHONPATH="${LATEX_DIR}/scripts${PYTHONPATH:+:${PYTHONPATH}}" \
    "$PYTHON_BIN" -c 'import latex_generator, latex_writer' >/dev/null 2>&1 || return 1
  for script in "$LW_GENERATOR" "$LW_BODY" "$LW_WRITER" "$SW_REPORT" "$SW_TABLEONE"; do
    [ -s "$script" ] || return 1
    "$PYTHON_BIN" -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' \
      "$script" >/dev/null 2>&1 || return 1
    if grep -Eq 'C:[/\\]Users[/\\]asus' "$script"; then
      return 1
    fi
  done
  grep -Fq 'from pathlib import Path' "$SW_REPORT" || return 1
  grep -Fq 'from pathlib import Path' "$SW_TABLEONE" || return 1
  grep -Fq 'SCHOLAR_VENV_PY' "$SW_REPORT" || return 1
  grep -Fq 'SCHOLAR_VENV_PY' "$SW_TABLEONE" || return 1
  return 0
}

[ -x "$PYTHON_BIN" ] || fail "venv python3 is missing: $PYTHON_BIN"
[ -s "$SOURCE_FIGURE" ] || fail "auto_figure.py source is missing: $SOURCE_FIGURE"
[ -f "$SKILL_MD" ] || fail "nature-figure SKILL.md is missing: $SKILL_MD"
[ -d "$SCHOLAR_DIR" ] || fail "scholar-workflow skill is missing: $SCHOLAR_DIR"
[ -f "$LW_GENERATOR" ] || fail "latex-writer latex_generator.py is missing: $LW_GENERATOR"
[ -f "$LW_BODY" ] || fail "latex-writer body_builder.py is missing: $LW_BODY"
[ -f "$LW_WRITER" ] || fail "latex-writer latex_writer.py is missing: $LW_WRITER"
[ -f "$SW_REPORT" ] || fail "scholar-workflow run_auto_report.py is missing: $SW_REPORT"
[ -f "$SW_TABLEONE" ] || fail "scholar-workflow run_tableone_boxplot.py is missing: $SW_TABLEONE"
[ -f "$PANDOC_SKILL" ] || fail "pandoc-convert SKILL.md is missing: $PANDOC_SKILL"
[ -f "$PANDOC_SCRIPT" ] || fail "pandoc-convert wrapper is missing: $PANDOC_SCRIPT"

for reference in \
  skills/sci-literature/references/search-strategies.md \
  skills/sci-reading/references/ima-workflow.md; do
  [ -s "${REPO_DIR}/${reference}" ] \
    || fail "reference ${reference} is missing in ${REPO_DIR}; run install_scholar_mcp.sh first"
done

if [ -f "$MARKER_FILE" ] && verify_state; then
  log "Skill extras are already installed."
  exit 0
fi

log "Installing auto_figure.py for nature-figure and nature-paper-hub."
mkdir -p "${NATURE_DIR}/scripts" "$OPENCLAW_DIR"
install -m 0644 "$SOURCE_FIGURE" "$WB_FIGURE"
install -m 0644 "$SOURCE_FIGURE" "$OPENCLAW_FIGURE"
cmp -s "$SOURCE_FIGURE" "$WB_FIGURE" \
  || fail "installed WorkBuddy auto_figure.py differs from source"
cmp -s "$SOURCE_FIGURE" "$OPENCLAW_FIGURE" \
  || fail "installed nature-paper-hub auto_figure.py differs from source"

log "Patching the nature-figure primary command in SKILL.md."
/bin/bash "$PATCH_SH" \
  "$SKILL_MD" \
  "${PATCH_EXTRAS}/SKILL_MD/fix_skills_extras_SKILL_MD_1_primary_command_anchor.txt" \
  "${PATCH_EXTRAS}/SKILL_MD/fix_skills_extras_SKILL_MD_1_primary_command_replacement.txt" \
  --omit-trailing-newline \
  --label 'primary command' \
  || fail "patch failed: primary command"

/bin/bash "$PATCH_SH" \
  "$SKILL_MD" \
  "${PATCH_EXTRAS}/SKILL_MD/fix_skills_extras_SKILL_MD_2_legacy_fallback_note_anchor.regex" \
  "${PATCH_EXTRAS}/SKILL_MD/fix_skills_extras_SKILL_MD_2_legacy_fallback_note_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --marker 'WORKBUDDY_SKILL_EXTRAS_FIX' \
  --label 'legacy fallback note' \
  || fail "patch failed: legacy fallback note"

log "Repairing the latex-writer skill."
apply_patch "$LW_GENERATOR" LATEX_GENERATOR \
  fix_skills_extras_LATEX_GENERATOR_1_body_builder_import \
  'from body_builder import BodyBuilder' 'BodyBuilder import'
apply_patch "$LW_BODY" BODY_BUILDER \
  fix_skills_extras_BODY_BUILDER_1_circular_import \
  'from __future__ import annotations' 'body builder circular import'
apply_patch "$LW_BODY" BODY_BUILDER \
  fix_skills_extras_BODY_BUILDER_2_main_import \
  'from latex_generator import DocumentStructure, LaTeXGenerator' \
  'body builder main import'
apply_patch "$LW_WRITER" LATEX_WRITER \
  fix_skills_extras_LATEX_WRITER_1_create_document_signature \
  'template_id: Optional[str] = None' 'create_document signature'
apply_patch "$LW_WRITER" LATEX_WRITER \
  fix_skills_extras_LATEX_WRITER_2_template_selection \
  'requested via --template' 'template selection'
apply_patch "$LW_WRITER" LATEX_WRITER \
  fix_skills_extras_LATEX_WRITER_3_cli_template \
  'template_id=args.template' 'CLI template passthrough'
apply_patch "$LW_GENERATOR" LATEX_GENERATOR \
  fix_skills_extras_LATEX_GENERATOR_2_moderncv_preamble \
  'fix_skills_extras.sh: moderncv requires \name in the preamble.' \
  'moderncv preamble name'
apply_patch "$LW_BODY" BODY_BUILDER \
  fix_skills_extras_BODY_BUILDER_3_moderncv_name \
  'fix_skills_extras.sh: moderncv \name is emitted in the preamble.' \
  'moderncv body name'
apply_patch "$LW_BODY" BODY_BUILDER \
  fix_skills_extras_BODY_BUILDER_4_moderncv_abstract \
  'fix_skills_extras.sh: moderncv has no abstract environment.' \
  'moderncv abstract'
apply_patch "$LW_GENERATOR" LATEX_GENERATOR \
  fix_skills_extras_LATEX_GENERATOR_3_single_pass_escape \
  'fix_skills_extras.sh: single-pass escaping avoids corrupting' \
  'single-pass escaping'
apply_patch "$LW_BODY" BODY_BUILDER \
  fix_skills_extras_BODY_BUILDER_5_moderncv_appendix \
  'fix_skills_extras.sh: moderncv has no \appendix command.' \
  'moderncv appendix'

log "Making the scholar-workflow helper scripts portable."
apply_patch "$SW_REPORT" AUTO_REPORT \
  fix_skills_extras_AUTO_REPORT_1_portable_paths \
  'SCHOLAR_VENV_PY' 'auto report paths'
apply_patch "$SW_TABLEONE" TABLEONE \
  fix_skills_extras_TABLEONE_2_docstring \
  '默认 ~/monad_scholarkit' 'tableone docstring'
apply_patch "$SW_TABLEONE" TABLEONE \
  fix_skills_extras_TABLEONE_3_portable_paths \
  'SCHOLAR_VENV_PY' 'tableone paths'

log "Making the pandoc-convert path documentation portable."
apply_patch "$PANDOC_SKILL" PANDOC_SKILL \
  fix_skills_extras_PANDOC_SKILL_1_portable_pandoc_path \
  "Pandoc is available as \`pandoc\` on \`PATH\`" 'portable pandoc path'
/bin/bash "$PATCH_SH" \
  "$PANDOC_SCRIPT" \
  "${PATCH_EXTRAS}/PANDOC_SCRIPT/fix_skills_extras_PANDOC_SCRIPT_1_join_args_anchor.txt" \
  "${PATCH_EXTRAS}/PANDOC_SCRIPT/fix_skills_extras_PANDOC_SCRIPT_1_join_args_replacement.txt" \
  --omit-trailing-newline \
  --expected-count 4 \
  --marker '" $* "' \
  --label 'pandoc option string joining' \
  || fail "patch failed: pandoc option string joining"

log "Copying scholar-workflow reference files."
mkdir -p "$REF_DIR"
install -m 0644 \
  "${REPO_DIR}/skills/sci-literature/references/search-strategies.md" \
  "${REF_DIR}/search-strategies.md"
install -m 0644 \
  "${REPO_DIR}/skills/sci-reading/references/ima-workflow.md" \
  "${REF_DIR}/ima-workflow.md"

log "Verifying installed skill extras."
verify_state || fail "installed skill extras failed verification"

printf 'WORKBUDDY_SKILL_EXTRAS_FIX applied at %s\n' "$(ts)" \
  > "$MARKER_FILE"
log "OK: skill extras are installed and verified."
