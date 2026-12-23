#!/usr/bin/env bash
# Verify that the generated MCP configuration keeps Maven's analysis roots unified.
# The Maven decoder server otherwise caches downloads in a separate directory
# and list_artifacts cannot see them.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

[ "$#" -eq 1 ] || fail "usage: verify_mcp_config.sh <mcp-config-path>"
CONFIG="$1"
[ -f "$CONFIG" ] || fail "MCP config not found at $CONFIG"
[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"

"${VIRTUAL_ENV}/bin/python3" - "$CONFIG" <<'PY'
"""Check that Maven decoder roots resolve to one real directory."""

import json
import os
import sys
from pathlib import Path

from maven_decoder_mcp.config import Config

CONFIG_PATH = Path(sys.argv[1])
SETTINGS = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
ENTRY = SETTINGS.get("mcpServers", {}).get("maven-decoder-mcp")
if not isinstance(ENTRY, dict):
    raise SystemExit("FAIL: maven-decoder-mcp entry missing")
ENV = ENTRY.get("env")
if not isinstance(ENV, dict):
    raise SystemExit("FAIL: maven-decoder-mcp env block missing")
EXPECTED = str(Path(os.environ["HOME"]) / ".m2" / "repository")
for key in ("MAVEN_DECODER_CACHE_DIR", "MAVEN_REPOSITORY"):
    actual = ENV.get(key)
    if actual != EXPECTED:
        raise SystemExit(f"FAIL: {key}={actual}, expected {EXPECTED}")

SAVED = {key: os.environ.get(key) for key in ENV}
os.environ.update({key: str(value) for key, value in ENV.items()})
try:
    REPOSITORY = Config.resolve_maven_repository()
    CACHE = Config.resolve_download_cache()
    if REPOSITORY != CACHE:
        raise SystemExit(f"FAIL: Maven roots differ: {REPOSITORY} != {CACHE}")
    if Path(CACHE).is_symlink():
        raise SystemExit(f"FAIL: Maven cache is a symlink: {CACHE}")
    if not Path(CACHE).is_dir():
        raise SystemExit(f"FAIL: unified Maven directory missing: {CACHE}")
finally:
    for key, value in SAVED.items():
        if value is None:
            os.environ.pop(key, None)
        else:
            os.environ[key] = value
print("OK: Maven repository and decoder cache are unified")
PY

log "Maven MCP configuration verified."
