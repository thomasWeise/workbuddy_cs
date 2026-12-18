#!/usr/bin/env bash
# Idempotent fix for lean-mcp: give Lean a smaller thread stack (-s 512).
# Safe to run repeatedly; missing file / already patched / no matching text = no-op.

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Welcome to the lean MCP server fixer script."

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

sed -i "s|${OLD}|${NEW}|" "$TARGET"
grep -Fq -- "$NEW" "$TARGET" || fail "lean-mcp patch did not land"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Translating lean-mcp result markers to English."
"${VIRTUAL_ENV}/bin/python3" - "$TARGET" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")


def replace_once(old, new, label):
    global text
    count = text.count(old)
    if count == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed"
        )
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    text = text.replace(old, new, 1)
    print(f"OK: {label}")


replace_once(
    '''    """Compila codigo Lean 4 com Mathlib e retorna o resultado.

    Retorna '[QED]' se a prova compila sem erros (returncode 0, sem output).
    Retorna '[FEEDBACK DO COMPILADOR]' seguido do output em caso de erro.
    Retorna '[ERRO_SISTEMA]' em caso de falha de infraestrutura.

    Args:
        lean_code: Bloco de codigo Lean 4 completo (incluindo imports).
        timeout: Timeout em segundos para compilacao (padrao: 120).
    """''',
    '''    """Compile Lean 4 code with Mathlib and return the result.

    Returns '[QED]' when the proof compiles without errors (returncode 0, no
    output). Returns '[COMPILER_FEEDBACK]' (legacy marker
    '[FEEDBACK DO COMPILADOR]') followed by compiler output on error. Returns
    '[SYSTEM_ERROR]' (legacy marker '[ERRO_SISTEMA]') on infrastructure failure.

    Args:
        lean_code: Complete Lean 4 code block (including imports).
        timeout: Compilation timeout in seconds (default: 120).
    """''',
    "English tool docstring",
)
replace_once(
    '        return "[QED] Compilacao bem-sucedida. Nenhum erro. Prova completa."',
    '        return "[QED] Compilation successful. No errors. Proof complete."',
    "English QED message",
)
replace_once(
    '        return f"[FEEDBACK DO COMPILADOR]\\n{output}"',
    '        return f"[COMPILER_FEEDBACK] (legacy marker [FEEDBACK DO COMPILADOR]) Compiler output follows:\\n{output}"',
    "English compiler-feedback message",
)
replace_once(
    '        return f"[ERRO_SISTEMA] Compilacao excedeu o limite de {timeout}s."',
    '        return f"[SYSTEM_ERROR] (legacy marker [ERRO_SISTEMA]) Compilation exceeded the {timeout}s limit."',
    "English timeout message",
)
replace_once(
    """        return (
            "[ERRO_SISTEMA] Executavel 'lake' nao encontrado. "
            "Verifique se Elan/Lean esta instalado e no PATH."
        )""",
    """        return (
            "[SYSTEM_ERROR] (legacy marker [ERRO_SISTEMA]) Executable 'lake' "
            "not found. Verify that Elan/Lean is installed and on PATH."
        )""",
    "English missing-lake message",
)
replace_once(
    '        return f"[ERRO_SISTEMA] Falha na execucao: {e}"',
    '        return f"[SYSTEM_ERROR] (legacy marker [ERRO_SISTEMA]) Execution failed: {e}"',
    "English generic-error message",
)

path.write_text(text, encoding="utf-8")
PY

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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done with the lean MCP server fixer script."
