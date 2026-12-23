#!/usr/bin/env bash
# Install offline copies of the skills advertised by find-research-papers-mcp.
# The upstream server fetches skills from GitHub at runtime, which can fail in
# mainland China. The wheel does not ship the skill files, so the fallback
# directory must be populated during the build.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_SRC="${SCRIPT_DIR}/papers_skills"
[ -d "$SKILLS_SRC" ] || fail "skills source directory not found at $SKILLS_SRC"

for skill in interpreting-errors setup; do
  [ -s "${SKILLS_SRC}/${skill}.md" ] || fail "offline skill file missing: ${skill}.md"
done

VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
SKILLS_TARGET="${VENV_SITE}/skills"

log "Installing offline papers skills into $SKILLS_TARGET."
mkdir -p "$SKILLS_TARGET"
for skill in interpreting-errors setup; do
  install -m 0644 "${SKILLS_SRC}/${skill}.md" "${SKILLS_TARGET}/${skill}.md"
  cmp -s "${SKILLS_SRC}/${skill}.md" "${SKILLS_TARGET}/${skill}.md" \
    || fail "installed skill differs from source: ${skill}.md"
done

"${VIRTUAL_ENV}/bin/python3" - "$SKILLS_TARGET" <<'PY'
"""Verify that the installed offline skills work with network access blocked."""

import asyncio
import sys
from pathlib import Path

from papers_mcp import server

# pylint: disable=protected-access

target = Path(sys.argv[1])
expected = {
    "interpreting-errors": "# Interpreting errors",
    "setup": "# Research Papers MCP",
}
for name, needle in expected.items():
    path = target / f"{name}.md"
    if needle not in path.read_text(encoding="utf-8"):
        raise SystemExit(f"FAIL: offline skill {name} has unexpected content")


def blocked_get(*_args, **_kwargs):
    """Raise an error whenever an HTTP request is attempted."""
    raise OSError("network intentionally blocked by papers skill verifier")


server.requests.get = blocked_get
for name in expected:
    content, fetched = server._fetch_skill_content(name)
    if not content or fetched:
        raise SystemExit(f"FAIL: offline fallback did not serve skill {name}")
    result = asyncio.run(server.skill_read(name))
    if (
        not isinstance(result, dict)
        or result.get("error")
        or result.get("name") != name
        or not result.get("content")
    ):
        raise SystemExit(f"FAIL: skill_read did not serve skill {name}: {result!r}")
print("OK: papers skills work offline with network blocked")
PY

log "Done installing offline papers skills."
