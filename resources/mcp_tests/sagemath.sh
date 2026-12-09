#!/usr/bin/env bash

# Specific tests for the SageMath MCP server.
mcp_specific_sagemath() {
  local name="$1" config="$2" args
  args='{"expression":"1 + 1"}'
  for client in python node; do
    if mcp_has_tool "$config" calculate_expression; then
      log "TEST: $name specific calculate_expression via $client"
      mcp_call "$client" "$config" tool calculate_expression "$args" || return 1
      log "  $client result: ${MCP_LAST_RESULT:0:240}"
    else
      skip "$name: calculate_expression tool not advertised"
    fi
  done
}
