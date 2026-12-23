#!/bin/bash -
# Bound get_paper result size in papers_mcp and default both graph legs off.
# Error-shaped results stay unchanged and retracted relays are capped too.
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
TARGET="$VENV_SITE/papers_mcp/server.py"
ARXIV_TARGET="$VENV_SITE/papers_mcp/sources/arxiv.py"
MARKER="WORKBUDDY_PAPERS_RESULT_CAP"
ARXIV_MARKER="WORKBUDDY_PAPERS_ARXIV_GUARD"

log "Patching papers_mcp get_paper in $TARGET."
[ -f "$TARGET" ] || fail "papers_mcp/server.py not found at $TARGET"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_1_result_cap_helper_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_1_result_cap_helper_replacement.txt" \
  --include-trailing-newline \
  --marker '# WORKBUDDY_PAPERS_RESULT_CAP: keep get_paper payloads within the MCP frame budget.' \
  --label 'result cap helper' \
  || fail "patch failed: result cap helper"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_2_get_paper_defaults_anchor_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_2_get_paper_defaults_anchor_replacement.txt" \
  --include-trailing-newline \
  --marker 'include_references: bool = False,' \
  --label 'get paper defaults anchor' \
  || fail "patch failed: get paper defaults anchor"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_3_include_citations_default_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_3_include_citations_default_replacement.txt" \
  --omit-trailing-newline \
  --marker 'include_citations: bool = False' \
  --label 'include citations default' \
  || fail "patch failed: include citations default"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_4_include_references_default_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_4_include_references_default_replacement.txt" \
  --omit-trailing-newline \
  --marker 'include_references: bool = False' \
  --label 'include references default' \
  || fail "patch failed: include references default"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_5_retracted_relay_cap_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_5_retracted_relay_cap_replacement.txt" \
  --include-trailing-newline \
  --marker 'return _result_with_user_relay(_cap_get_paper_result(result), RETRACTED_RELAY)' \
  --label 'retracted relay cap' \
  || fail "patch failed: retracted relay cap"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_6_plain_result_cap_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/TARGET/fix_papers_mcp_TARGET_6_plain_result_cap_replacement.txt" \
  --include-trailing-newline \
  --marker 'return _cap_get_paper_result(result)' \
  --label 'plain result cap' \
  || fail "patch failed: plain result cap"

grep -Fq "$MARKER" "$TARGET" || fail "papers result-cap patch did not land"

log "Patching papers_mcp arXiv transport guard in $ARXIV_TARGET."
[ -f "$ARXIV_TARGET" ] || fail "papers_mcp/sources/arxiv.py not found at $ARXIV_TARGET"

/bin/bash "$PATCH_SH" \
  "$ARXIV_TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/ARXIV_TARGET/fix_papers_mcp_ARXIV_TARGET_1_arxiv_guard_helper_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/ARXIV_TARGET/fix_papers_mcp_ARXIV_TARGET_1_arxiv_guard_helper_replacement.txt" \
  --include-trailing-newline \
  --marker '# WORKBUDDY_PAPERS_ARXIV_GUARD: never crash get_paper on arXiv transport errors.' \
  --label 'arxiv guard helper' \
  || fail "patch failed: arxiv guard helper"

/bin/bash "$PATCH_SH" \
  "$ARXIV_TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/ARXIV_TARGET/fix_papers_mcp_ARXIV_TARGET_2_arxiv_search_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/ARXIV_TARGET/fix_papers_mcp_ARXIV_TARGET_2_arxiv_search_replacement.txt" \
  --include-trailing-newline \
  --marker 'root = _arxiv_request(params)' \
  --label 'arxiv search' \
  || fail "patch failed: arxiv search"

/bin/bash "$PATCH_SH" \
  "$ARXIV_TARGET" \
  "${PATCH_DIR}/fix_papers_mcp/ARXIV_TARGET/fix_papers_mcp_ARXIV_TARGET_3_arxiv_get_anchor.txt" \
  "${PATCH_DIR}/fix_papers_mcp/ARXIV_TARGET/fix_papers_mcp_ARXIV_TARGET_3_arxiv_get_replacement.txt" \
  --include-trailing-newline \
  --marker 'root = _arxiv_request(params)' \
  --label 'arxiv get' \
  || fail "patch failed: arxiv get"

grep -Fq "$ARXIV_MARKER" "$ARXIV_TARGET" || fail "arXiv transport guard patch did not land"

log "Running papers_mcp result-cap smoke test."
"${VIRTUAL_ENV}/bin/python3" - "$VENV_SITE" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E402, E501, LN001, LN002, TRY003
# pylint: disable=line-too-long,protected-access,no-member,wrong-import-position
"""Verify _cap_get_paper_result bounds size and preserves error-shaped results."""

import inspect
import json
import sys

sys.path.insert(0, sys.argv[1])

from papers_mcp import server

signature = inspect.signature(server.get_paper)
if signature.parameters["include_references"].default is not False:
    raise SystemExit("FAIL: include_references default is not False")
if signature.parameters["include_citations"].default is not False:
    raise SystemExit("FAIL: include_citations default is not False")

error_result = {"error": "paper not found"}
if server._cap_get_paper_result(error_result) is not error_result:
    raise SystemExit("FAIL: error-shaped result was modified")

large_result = {
    "paper": {"title": "A synthetic paper", "externalIds": {"DOI": "10.1/synthetic"}},
    "references": [
        {"title": f"Reference {index} " + "x" * 120, "externalIds": {"DOI": f"10.1/ref{index}"}}
        for index in range(400)
    ],
    "citations": [
        {"title": f"Citation {index} " + "y" * 120, "externalIds": {"DOI": f"10.1/cit{index}"}}
        for index in range(400)
    ],
    "notes": [],
}
capped = server._cap_get_paper_result(large_result)
serialized = json.dumps(capped, default=str)
if len(serialized) > 24000:
    raise SystemExit(f"FAIL: capped result is {len(serialized)} chars, above 24000")
if not capped.get("truncated") or not any("truncated" in note for note in capped.get("notes", [])):
    raise SystemExit("FAIL: truncated note is missing")
if len(capped.get("references", [])) == 400 or len(capped.get("citations", [])) == 400:
    raise SystemExit("FAIL: graph lists were not truncated")
print("OK: papers_mcp result-cap smoke test passed")
PY

log "Running papers_mcp arXiv transport guard smoke test."
"${VIRTUAL_ENV}/bin/python3" - "$VENV_SITE" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E402, E501, LN001, LN002, TRY003
# pylint: disable=duplicate-code,line-too-long,protected-access,wrong-import-position
"""Verify arXiv transport errors produce an error-shaped result instead of a crash."""

import sys
from unittest import mock

import requests

sys.path.insert(0, sys.argv[1])

from papers_mcp.sources import arxiv as arxiv_module

timeout = requests.exceptions.ReadTimeout("simulated arXiv timeout")
source = arxiv_module.ArxivSource()
with mock.patch.object(arxiv_module.requests, "get", side_effect=timeout):
    if source.get("2004.01389") is not None:
        raise SystemExit("FAIL: ArxivSource.get did not return None on timeout")
    if source.search("attention"):
        raise SystemExit("FAIL: ArxivSource.search did not return [] on timeout")
print("OK: papers_mcp arXiv transport guard smoke test passed")
PY

log "Done patching papers_mcp."
