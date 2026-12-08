#!/usr/bin/env bash

# Specific tests for the Julia MCP server.
mcp_specific_julia() {
  local name="$1" config="$2" args
  args='{"code":"1 + 1"}'
  for client in python node; do
    if mcp_has_tool "$config" julia_eval; then
      log "TEST: $name specific julia_eval via $client"
      if mcp_call "$client" "$config" tool julia_eval "$args"; then
        log "  $client result: ${MCP_LAST_RESULT:0:240}"
      fi
    else
      skip "$name: julia_eval tool not advertised"
    fi
  done
}
