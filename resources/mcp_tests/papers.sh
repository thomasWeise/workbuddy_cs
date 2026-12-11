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
}
