#!/bin/bash -
# Bound get_paper result size in papers_mcp and default both graph legs off.
# Error-shaped results stay unchanged and retracted relays are capped too.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
TARGET="$VENV_SITE/papers_mcp/server.py"
MARKER="WORKBUDDY_PAPERS_RESULT_CAP"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching papers_mcp get_paper in $TARGET."
[ -f "$TARGET" ] || fail "papers_mcp/server.py not found at $TARGET"

"${VIRTUAL_ENV}/bin/python3" - "$TARGET" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E501, LN001, LN002, TRY003
# pylint: disable=line-too-long
"""Patch papers_mcp/server.py with exact anchors and a bounded-result helper."""

import pathlib
import sys

MARKER = "WORKBUDDY_PAPERS_RESULT_CAP"
IMPORT_ANCHOR = 'SERVER_NAME = "find-research-papers-mcp"\n'
DEFAULTS_ANCHOR = (
    'async def get_paper(identifier: str, id_type: str = "auto",\n'
    '                    include_references: bool = True,\n'
    '                    include_citations: bool = True,\n'
)
RELAY_ANCHOR = "            return _result_with_user_relay(result, RETRACTED_RELAY)\n"
RETURN_ANCHOR = "    return result\n\n\nRESEARCH_METHOD = {\n"

HELPER = '''# WORKBUDDY_PAPERS_RESULT_CAP: keep get_paper payloads within the MCP frame budget.
def _cap_get_paper_result(result: dict, max_chars: int = 24000) -> dict:
    """Truncate references and citations when a get_paper result is too large."""
    # Error-shaped results are preserved unchanged so callers can diagnose them.
    if not isinstance(result, dict) or "error" in result:
        return result
    if len(json.dumps(result, default=str)) <= max_chars:
        return result
    capped = dict(result)
    capped["truncated"] = True
    notes = list(capped.get("notes") or [])
    notes.append(
        "WORKBUDDY_PAPERS_RESULT_CAP: references and citations truncated "
        "to fit the response budget"
    )
    capped["notes"] = notes
    for key in ("references", "citations"):
        values = capped.get(key)
        if not isinstance(values, list) or not values:
            continue
        low, high = 0, len(values)
        while low < high:
            mid = (low + high + 1) // 2
            trial = dict(capped)
            trial[key] = values[:mid]
            if len(json.dumps(trial, default=str)) <= max_chars:
                low = mid
            else:
                high = mid - 1
        capped[key] = values[:low]
    if len(json.dumps(capped, default=str)) <= max_chars:
        return capped
    minimal = {
        "paper": capped.get("paper"),
        "notes": notes + ["WORKBUDDY_PAPERS_RESULT_CAP: metadata fields omitted"],
        "truncated": True,
    }
    if len(json.dumps(minimal, default=str)) > max_chars:
        minimal["paper"] = None
    return minimal


'''


def replace_once(text: str, anchor: str, replacement: str, label: str) -> str:
    """Replace a single exact anchor and abort if the count is not one."""
    count = text.count(anchor)
    if count != 1:
        raise SystemExit(f"FAIL: {label} anchor found {count} times; expected exactly 1")
    return text.replace(anchor, replacement, 1)


path = pathlib.Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
if MARKER in source:
    if "def _cap_get_paper_result(" not in source or DEFAULTS_ANCHOR in source:
        raise SystemExit("FAIL: partial or inconsistent papers result-cap fix detected")
    print("OK: papers result-cap fix already present")
    raise SystemExit(0)
source = replace_once(source, IMPORT_ANCHOR, HELPER + IMPORT_ANCHOR, "helper insertion")
source = replace_once(
    source,
    DEFAULTS_ANCHOR,
    DEFAULTS_ANCHOR.replace("include_references: bool = True", "include_references: bool = False")
    .replace("include_citations: bool = True", "include_citations: bool = False"),
    "get_paper defaults",
)
source = replace_once(
    source,
    RELAY_ANCHOR,
    "            return _result_with_user_relay(_cap_get_paper_result(result), RETRACTED_RELAY)\n",
    "retracted relay cap",
)
source = replace_once(
    source,
    RETURN_ANCHOR,
    "    return _cap_get_paper_result(result)\n\n\nRESEARCH_METHOD = {\n",
    "plain result cap",
)
path.write_text(source, encoding="utf-8")
print("OK: papers result-cap fix applied")
PY

grep -Fq "$MARKER" "$TARGET" || fail "papers result-cap patch did not land"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Running papers_mcp result-cap smoke test."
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

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching papers_mcp."
