#!/usr/bin/env bash
# Verify that the generated MCP configuration keeps Maven's analysis roots unified.
# The Maven decoder server otherwise caches downloads in a separate directory
# and list_artifacts cannot see them.
# Also verify that the LaTeX and Jupyter servers share the same writable roots.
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
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
"""Check that Maven decoder roots resolve to one real directory."""

import json
import os
import sys
from pathlib import Path

from maven_decoder_mcp.config import Config  # type: ignore[import-untyped]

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

"${VIRTUAL_ENV}/bin/python3" - "$CONFIG" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
"""Check that LaTeX and Jupyter grant the same workspace roots."""

import json
import os
import sys
from pathlib import Path

settings = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
servers = settings.get("mcpServers", {})
expected = [
    part for part in os.environ["WORKBUDDY_WORKSPACE_ROOTS"].split(os.pathsep) if part
]

for name, key in (("latex-server", "LATEX_SERVER_BASE_PATH"), ("jupyter", "JUPYMCP_WORKSPACE_ROOTS")):
    entry = servers.get(name)
    if not isinstance(entry, dict):
        raise SystemExit(f"FAIL: {name} entry missing")
    env = entry.get("env")
    if not isinstance(env, dict):
        raise SystemExit(f"FAIL: {name} env block missing")
    roots = [part for part in str(env.get(key, "")).split(os.pathsep) if part]
    if roots != expected:
        raise SystemExit(f"FAIL: {name} {key}={roots}, expected {expected}")
    for root in roots:
        if not Path(root).is_absolute():
            raise SystemExit(f"FAIL: {name} root is not absolute: {root}")
    print(f"OK: {name} allows {', '.join(roots)}")

args = servers.get("jupyter", {}).get("args", [])
if args != ["--workspace-root", expected[0]]:
    raise SystemExit(f"FAIL: jupyter args changed: {args}")
print("OK: workspace root configuration verified")
PY

log "MCP configuration verified."
