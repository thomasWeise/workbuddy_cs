#!/usr/bin/env bash
# Install the auto-figure helper and the scholar-workflow reference files.
# The published nature-figure skill points at a path that is not shipped in the image.
# The scholar-workflow skill references two files that are not shipped in the image.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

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

OLD_COMMAND="python3 ~/.openclaw/workspace/skills/nature-paper-hub/scripts/auto_figure.py \\"
NEW_COMMAND="python3 ~/.workbuddy/skills/nature-figure/scripts/auto_figure.py \\"
NOTE_ANCHOR='The script auto-detects column types, chooses appropriate chart type, applies Nature style, and saves PDF + PNG.'
MARKER='WORKBUDDY_SKILL_EXTRAS_FIX'
MARKER_FILE="${USER_SKILLS_DIR}/${MARKER}"
PYTHON_BIN="${VIRTUAL_ENV:-/home/user/venv}/bin/python3"

log() {
  printf '%s: %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$*"
}

fail() {
  printf '%s: FAIL: %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$*" >&2
  exit 1
}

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
"$PYTHON_BIN" - "$SKILL_MD" "$OLD_COMMAND" "$NEW_COMMAND" "$NOTE_ANCHOR" "$MARKER" <<'PY'
"""Point the nature-figure primary command at the installed helper."""

import sys
from pathlib import Path

path = Path(sys.argv[1])
old_command = sys.argv[2]
new_command = sys.argv[3]
note_anchor = sys.argv[4]
marker = sys.argv[5]
text = path.read_text(encoding="utf-8")
if marker in text:
    print("SKILL.md is already patched")
    raise SystemExit(0)
if text.count(old_command) != 1:
    raise SystemExit("FAIL: exact primary-command anchor is missing or ambiguous")
if text.count(note_anchor) != 1:
    raise SystemExit("FAIL: exact description anchor is missing or ambiguous")
text = text.replace(old_command, new_command, 1)
fallback = (
    "\n"
    "> Fallback: `~/.openclaw/workspace/skills/nature-paper-hub/"
    "scripts/auto_figure.py` is the legacy path.\n"
)
text = text.replace(note_anchor, note_anchor + fallback + marker + "\n", 1)
path.write_text(text, encoding="utf-8")
PY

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

printf 'WORKBUDDY_SKILL_EXTRAS_FIX applied at %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" \
  > "$MARKER_FILE"
log "OK: skill extras are installed and verified."
