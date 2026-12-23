#!/usr/bin/env bash
# Clone monad_scholarkit and install its WorkBuddy MCP server and skills.
# The upstream installer reads SCHOLAR_BOOTSTRAP_PYTHON to build its runtime.
# The MCP server entry itself is supplied by the resources/mcp.json template.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

REPO_URL="https://github.com/daisyluvr42/monad_scholarkit.git"
REPO_DIR="${SCHOLAR_REPO_DIR:-${HOME}/monad_scholarkit}"
MARKER='WORKBUDDY_SCHOLAR_MCP_INSTALL'
MARKER_FILE="${HOME}/.workbuddy/${MARKER}"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"

PYTHON_BIN="${VIRTUAL_ENV}/bin/python3"
[ -x "$PYTHON_BIN" ] || fail "venv python3 is missing: $PYTHON_BIN"

verify_repo() {
  local required
  for required in \
    mcp/scholar.py \
    mcp/scholar_mcp.py \
    requirements.txt \
    skills/sci-literature/references/search-strategies.md \
    skills/sci-reading/references/ima-workflow.md; do
    [ -s "${REPO_DIR}/${required}" ] || return 1
  done
  return 0
}

verify_commands() {
  local help_output
  local command
  help_output="$(cd "$REPO_DIR" && "$PYTHON_BIN" mcp/scholar.py --help 2>&1)" \
    || return 1
  for command in install update uninstall; do
    printf '%s\n' "$help_output" | grep -Fq "$command" || return 1
  done
  return 0
}

if [ -f "$MARKER_FILE" ] && verify_repo && verify_commands; then
  log "Scholar MCP is already installed."
  exit 0
fi

if [ -d "$REPO_DIR" ]; then
  verify_repo \
    || fail "monad_scholarkit exists at ${REPO_DIR} but expected files are missing"
  log "monad_scholarkit is already present."
else
  log "Cloning monad_scholarkit into $REPO_DIR."
  if ! ( git_clone "$REPO_URL" "$REPO_DIR" --label monad_scholarkit ); then
    log "Git clone failed, falling back to the source tarball."
    rm -rf "$REPO_DIR"
    TARBALL_URL="${SCHOLAR_TARBALL_URL:-https://codeload.github.com/daisyluvr42/monad_scholarkit/tar.gz/refs/heads/main}"
    TARBALL="$(mktemp /tmp/monad_scholarkit.XXXXXX.tar.gz)"
    EXTRACT_DIR="$(mktemp -d /tmp/monad_scholarkit.XXXXXX)"
    trap 'rm -f "$TARBALL"; rm -rf "$EXTRACT_DIR"' EXIT
    curl -L --fail --silent --show-error --max-time 300 \
      -o "$TARBALL" "$TARBALL_URL" \
      || fail "failed to download monad_scholarkit tarball"
    tar -xzf "$TARBALL" -C "$EXTRACT_DIR" \
      || fail "failed to extract monad_scholarkit tarball"
    SOURCE_DIR="$(find "$EXTRACT_DIR" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
    [ -n "$SOURCE_DIR" ] || fail "monad_scholarkit tarball contained no root directory"
    mv "$SOURCE_DIR" "$REPO_DIR" \
      || fail "failed to move monad_scholarkit into place"
  fi
fi

verify_repo || fail "monad_scholarkit verification failed at $REPO_DIR"

export SCHOLAR_BOOTSTRAP_PYTHON="${VIRTUAL_ENV}/bin/python3"
log "Running the WorkBuddy installer for Scholar."
(
  cd "$REPO_DIR" || fail "cannot change directory to $REPO_DIR"
  "$PYTHON_BIN" mcp/scholar.py install workbuddy
) || fail "scholar.py install workbuddy failed"

verify_commands || fail "scholar.py --help does not list install, update, and uninstall"

log "Writing the installation marker."
mkdir -p "$(dirname "$MARKER_FILE")"
printf '%s applied at %s\n' "$MARKER" "$(ts)" \
  > "$MARKER_FILE"
log "OK: Scholar MCP and skills are installed."
