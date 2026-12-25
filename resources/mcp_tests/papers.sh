#!/usr/bin/env bash

# Specific tests for the find-research-papers-mcp server.
# list_sources is a local metadata call, so it is deterministic and does not
# depend on the availability of any external scholarly index.
mcp_specific_papers() {
  local name="$1" config="$2" client

  for client in python node; do
    if mcp_has_tool "$config" list_sources; then
      log "TEST: $name specific list_sources via $client"
      mcp_call "$client" "$config" tool list_sources '{}' || return 1
      mcp_result_contains 'arxiv' || return 1
      mcp_result_contains 'openalex' || return 1
      mcp_result_contains 'crossref' || return 1
      mcp_result_not_contains 'Error:' || return 1
    else
      skip "$name: list_sources tool not advertised"
    fi
  done

  # The offline skill fallback must work even when GitHub is unreachable.
  if mcp_has_tool "$config" skills_list && mcp_has_tool "$config" skill_read; then
    for client in python node; do
      log "TEST: $name specific skills_list and skill_read via $client"
      mcp_call "$client" "$config" tool skills_list '{}' || return 1
      mcp_result_contains 'interpreting-errors' || return 1
      mcp_call "$client" "$config" tool skill_read '{"name":"interpreting-errors"}' || return 1
      mcp_result_contains 'content' || return 1
      mcp_result_not_contains 'fetch failed and no local copy' || return 1
    done
  else
    skip "$name: skill tools not advertised"
  fi

  mcp_specific_papers_fix "$name" "$config"
}

# This regression can run even when the server is disabled in the MCP config.
mcp_specific_papers_fix() {
  local name="${1:-papers}" _config="${2:-}"
  if [ "${PAPERS_FIX_TESTED:-0}" = "1" ]; then
    return 0
  fi
  export PAPERS_FIX_TESTED=1

  log "TEST: $name get_paper result cap and defaults"
  "${VIRTUAL_ENV}/bin/python3" - <<'PY' || return 1
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
import inspect
import json

from papers_mcp import server

signature = inspect.signature(server.get_paper)
if signature.parameters["include_references"].default is not False:
    raise SystemExit("FAIL: include_references default is not False")
if signature.parameters["include_citations"].default is not False:
    raise SystemExit("FAIL: include_citations default is not False")
sample = {
    "paper": {"title": "synthetic"},
    "references": [{"title": "x" * 200} for _ in range(400)],
    "notes": [],
}
capped = server._cap_get_paper_result(sample)
if len(json.dumps(capped, default=str)) > 24000:
    raise SystemExit("FAIL: get_paper result was not capped")
if not capped.get("truncated"):
    raise SystemExit("FAIL: get_paper truncation note is missing")
print("OK: get_paper result cap and defaults are correct")
PY

  log "TEST: $name arXiv transport guard"
  "${VIRTUAL_ENV}/bin/python3" - <<'PY' || return 1
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=duplicate-code,line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
"""Verify arXiv transport errors cannot crash get_paper."""

from unittest import mock

import requests
from papers_mcp.sources import arxiv as arxiv_module

timeout = requests.exceptions.ReadTimeout("simulated arXiv timeout")
source = arxiv_module.ArxivSource()
with mock.patch.object(arxiv_module.requests, "get", side_effect=timeout):
    if source.get("2004.01389") is not None:
        raise SystemExit("FAIL: ArxivSource.get did not return None on timeout")
    if source.search("attention"):
        raise SystemExit("FAIL: ArxivSource.search did not return [] on timeout")
print("OK: arXiv transport guard returns empty results on timeout")
PY
}
