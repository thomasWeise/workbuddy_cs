#!/usr/bin/env bash

# Specific tests for the SymPy MCP server.
mcp_specific_sympy() {
  local name="$1" config="$2" args
  args='{"expr_str":"x**2 + 2*x + 1"}'
  for client in python node; do
    if mcp_has_tool "$config" introduce_expression; then
      log "TEST: $name specific introduce_expression via $client"
      mcp_call "$client" "$config" tool introduce_expression "$args" || true
    else
      skip "$name: introduce_expression tool not advertised"
    fi
  done
}
