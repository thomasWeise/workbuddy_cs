#!/usr/bin/env bash
# Idempotent fix for lean-mcp: give Lean a smaller thread stack (-s 512).
# Safe to run repeatedly; missing file / already patched / no matching text = no-op.

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

log "Welcome to the lean MCP server fixer script."

TARGET="$VENV_SITE/lean_mcp/server.py"
OLD='"lean", temp_path'
NEW='"lean", "-s", "512", "-j", "1", temp_path'

# Fail if the file does not exist.
[ -f "$TARGET" ] || fail "lean-mcp server.py not found at $TARGET"

# Fail if the patch is already present or the expected text has changed.
grep -Fq -- "$NEW" "$TARGET" && fail "lean-mcp -s 512 patch already present; review/remove this fix"
grep -Fq -- "$OLD" "$TARGET" || fail "lean-mcp 'lean, temp_path' pattern missing; upstream changed"

# Fail fast if the upstream output strings changed or the English patch ran already.
grep -Fq -- '[QED] Compilacao bem-sucedida. Nenhum erro. Prova completa.' "$TARGET" \
  || fail "lean-mcp QED message anchor missing; upstream changed"
grep -Fq -- '[FEEDBACK DO COMPILADOR]' "$TARGET" \
  || fail "lean-mcp compiler-feedback marker missing; upstream changed"
[ "$(grep -c -- '[ERRO_SISTEMA]' "$TARGET")" -ge 3 ] \
  || fail "lean-mcp system-error markers missing; upstream changed"
if grep -Fq -- '[COMPILER_FEEDBACK]' "$TARGET"; then
  fail "lean-mcp English output patch already present; review/remove this fix"
fi

orig_mode=$(stat -c '%a' "$TARGET") || exit 1
changed_perm=0

restore_perm() {
  if [ "$changed_perm" -eq 1 ]; then
    chmod "$orig_mode" "$TARGET" || true
  fi
}
trap restore_perm EXIT

if [ ! -w "$TARGET" ]; then
  chmod u+w "$TARGET" || exit 1
  changed_perm=1
fi

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_1_stack_size_anchor.txt" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_1_stack_size_replacement.txt" \
  --omit-trailing-newline \
  --marker '"lean", "-s", "512", "-j", "1", temp_path' \
  --label 'stack size' \
  || fail "patch failed: stack size"
grep -Fq -- "$NEW" "$TARGET" || fail "lean-mcp patch did not land"

log "Translating lean-mcp result markers to English."
/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_2_english_docstring_anchor.txt" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_2_english_docstring_replacement.txt" \
  --omit-trailing-newline \
  --marker 'lean_code: Complete Lean 4 code block (including imports).' \
  --label 'english docstring' \
  || fail "patch failed: english docstring"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_3_english_qed_anchor.txt" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_3_english_qed_replacement.txt" \
  --omit-trailing-newline \
  --marker 'return "[QED] Compilation successful. No errors. Proof complete."' \
  --label 'english qed' \
  || fail "patch failed: english qed"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_4_english_compiler_feedback_anchor.txt" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_4_english_compiler_feedback_replacement.txt" \
  --omit-trailing-newline \
  --label 'english compiler feedback' \
  || fail "patch failed: english compiler feedback"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_5_english_timeout_anchor.txt" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_5_english_timeout_replacement.txt" \
  --omit-trailing-newline \
  --marker 'return f"[SYSTEM_ERROR] (legacy marker [ERRO_SISTEMA]) Compilation exceeded the {timeout}s limit."' \
  --label 'english timeout' \
  || fail "patch failed: english timeout"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_6_english_missing_lake_anchor.txt" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_6_english_missing_lake_replacement.txt" \
  --omit-trailing-newline \
  --marker '"[SYSTEM_ERROR] (legacy marker [ERRO_SISTEMA]) Executable '\''lake'\'' "' \
  --label 'english missing lake' \
  || fail "patch failed: english missing lake"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_7_english_generic_error_anchor.txt" \
  "${PATCH_DIR}/fix_lean_mcp/TARGET/fix_lean_mcp_TARGET_7_english_generic_error_replacement.txt" \
  --omit-trailing-newline \
  --marker 'return f"[SYSTEM_ERROR] (legacy marker [ERRO_SISTEMA]) Execution failed: {e}"' \
  --label 'english generic error' \
  || fail "patch failed: english generic error"

grep -Fq -- '[COMPILER_FEEDBACK]' "$TARGET" \
  || fail "English compiler-feedback patch did not land"
grep -Fq -- '[SYSTEM_ERROR]' "$TARGET" \
  || fail "English system-error patch did not land"
grep -Fq -- '[QED] Compilation successful.' "$TARGET" \
  || fail "English QED patch did not land"
[ "$(grep -c -- '[FEEDBACK DO COMPILADOR]' "$TARGET")" -ge 1 ] \
  || fail "legacy Portuguese compiler-feedback marker was dropped"
grep -Fq -- '"-s", "512", "-j", "1"' "$TARGET" \
  || fail "stack-size patch was lost"

log "Done with the lean MCP server fixer script."
