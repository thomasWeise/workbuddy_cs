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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing MCP-LaTeX-Server."
cd "$VENV_SITE"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning the server."
[ ! -e mcp-latex-server ] || fail "mcp-latex-server already exists in $VENV_SITE"
[ ! -e latex_server ] || fail "latex_server already exists in $VENV_SITE"
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/RobertoDure/mcp-latex-server.git" mcp-latex-server

# Do the fail-fast fix before installing.
SRC="$VENV_SITE/mcp-latex-server"
QUALITY="$SRC/src/mcp_latex_server/quality.py"
SERVER_SRC="$SRC/src/mcp_latex_server/server.py"
[ -f "$QUALITY" ] || fail "quality.py not found at $QUALITY"
[ -f "$SERVER_SRC" ] || fail "server.py not found at $SERVER_SRC"

grep -Fq '[chktex, "-q", "-v0", path.name]' "$QUALITY" \
  || fail "chktex -v0 pattern missing; upstream fixed or changed it, review/remove this patch"
grep -Fq 'message=f"chktex exited with code {returncode}",' "$QUALITY" \
  || fail "chktex message pattern missing; upstream changed"
grep -Fq 'logger = logging.getLogger(__name__)' "$SERVER_SRC" \
  || fail "latex server logger setup missing; upstream changed"
[ "$(grep -c 'await ctx.info(' "$SERVER_SRC")" -ge 2 ] \
  || fail "deprecated ctx.info calls missing; upstream fixed or changed them"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching mcp-latex-server."
"$PYTHON" - "$QUALITY" "$SERVER_SRC" <<'PY'
import pathlib
import sys

quality_path = pathlib.Path(sys.argv[1])
server_path = pathlib.Path(sys.argv[2])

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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it directly."
mv mcp-latex-server latex_server
"$PYTHON" -m pip install --no-cache-dir -e ./latex_server

INSTALLED_SRC="$VENV_SITE/latex_server"
[ -f "$INSTALLED_SRC/src/mcp_latex_server/quality.py" ] || fail "installed quality.py not found"
[ -f "$INSTALLED_SRC/src/mcp_latex_server/server.py" ] || fail "installed server.py not found"
grep -Fq '[chktex, "-q", path.name]' "$INSTALLED_SRC/src/mcp_latex_server/quality.py" \
  || fail "chktex patch missing in installed copy"
grep -Fq 'logger.info(f"Compiling {path.name} with {engine}...")' "$INSTALLED_SRC/src/mcp_latex_server/server.py" \
  || fail "logging patch missing in installed copy"

COMMIT="$(git -C "$INSTALLED_SRC" rev-parse HEAD)"
printf '%s' "$COMMIT" > "${HOME}/.mcp_latex_server_commit"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Returning to temp folder."
cd /tmp/

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing MCP-LaTeX-Server."
