#!/usr/bin/env bash
# Install the auto-figure helper and the scholar-workflow reference files.
# The published nature-figure skill points at a path that is not shipped in the image.
# The scholar-workflow skill references two files that are not shipped in the image.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER_SKILLS_DIR="${HOME}/.workbuddy/skills"
NATURE_DIR="${USER_SKILLS_DIR}/nature-figure"
SCHOLAR_DIR="${USER_SKILLS_DIR}/scholar-workflow"
REF_DIR="${SCHOLAR_DIR}/references"
OPENCLAW_DIR="${HOME}/.openclaw/workspace/skills/nature-paper-hub/scripts"

SOURCE_FIGURE="${SCRIPT_DIR}/skills/extras/nature-figure/scripts/auto_figure.py"
REPO_DIR="${SCHOLAR_REFS_SOURCE:-${HOME}/monad_scholarkit}"
SKILL_MD="${NATURE_DIR}/SKILL.md"
WB_FIGURE="${NATURE_DIR}/scripts/auto_figure.py"
OPENCLAW_FIGURE="${OPENCLAW_DIR}/auto_figure.py"

NEW_COMMAND="python3 ~/.workbuddy/skills/nature-figure/scripts/auto_figure.py \\"
MARKER='WORKBUDDY_SKILL_EXTRAS_FIX'
MARKER_FILE="${USER_SKILLS_DIR}/${MARKER}"
PYTHON_BIN="${VIRTUAL_ENV:-/home/user/venv}/bin/python3"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

verify_state() {
  [ -s "$WB_FIGURE" ] || return 1
  [ -s "$OPENCLAW_FIGURE" ] || return 1
  "$PYTHON_BIN" "$WB_FIGURE" --help >/dev/null 2>&1 || return 1
  "$PYTHON_BIN" "$OPENCLAW_FIGURE" --help >/dev/null 2>&1 || return 1
  [ -s "${REF_DIR}/search-strategies.md" ] || return 1
  [ -s "${REF_DIR}/ima-workflow.md" ] || return 1
  grep -Fq "$NEW_COMMAND" "$SKILL_MD" || return 1
  grep -Fq "$MARKER" "$SKILL_MD" || return 1
  return 0
}

[ -x "$PYTHON_BIN" ] || fail "venv python3 is missing: $PYTHON_BIN"
[ -s "$SOURCE_FIGURE" ] || fail "auto_figure.py source is missing: $SOURCE_FIGURE"
[ -f "$SKILL_MD" ] || fail "nature-figure SKILL.md is missing: $SKILL_MD"
[ -d "$SCHOLAR_DIR" ] || fail "scholar-workflow skill is missing: $SCHOLAR_DIR"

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
  "${PATCH_DIR}/fix_skills_extras/SKILL_MD/fix_skills_extras_SKILL_MD_1_primary_command_anchor.txt" \
  "${PATCH_DIR}/fix_skills_extras/SKILL_MD/fix_skills_extras_SKILL_MD_1_primary_command_replacement.txt" \
  --omit-trailing-newline \
  --label 'primary command' \
  || fail "patch failed: primary command"

/bin/bash "$PATCH_SH" \
  "$SKILL_MD" \
  "${PATCH_DIR}/fix_skills_extras/SKILL_MD/fix_skills_extras_SKILL_MD_2_legacy_fallback_note_anchor.regex" \
  "${PATCH_DIR}/fix_skills_extras/SKILL_MD/fix_skills_extras_SKILL_MD_2_legacy_fallback_note_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --marker 'WORKBUDDY_SKILL_EXTRAS_FIX' \
  --label 'legacy fallback note' \
  || fail "patch failed: legacy fallback note"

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
