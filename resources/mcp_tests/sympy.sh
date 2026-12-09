#!/usr/bin/env bash

# Specific tests for the SymPy MCP server.
# SymPy tool state is per MCP session, so dependent calls are issued as one
# sequence inside a single client process.
mcp_specific_sympy() {
  local name="$1" config="$2" sequence_args
  sequence_args='[{"tool":"intro","args":{"var_name":"x","pos_assumptions":[],"neg_assumptions":[]}},{"tool":"introduce_expression","args":{"expr_str":"Eq(x**2 - 1, 0)","expr_var_name":"mcp_eq"}},{"tool":"solve_algebraically","args":{"expr_key":"mcp_eq","solve_for_var_name":"x"}}]'

  for client in python node; do
    if mcp_has_tool "$config" introduce_expression && mcp_has_tool "$config" solve_algebraically; then
      log "TEST: $name specific introduce_expression + solve_algebraically via $client"
      mcp_call "$client" "$config" sequence sequence "$sequence_args" || return 1
      mcp_result_contains 'mcp_eq' || return 1
      mcp_result_not_contains 'not found' || return 1
      mcp_result_not_contains 'Error:' || return 1
    else
      skip "$name: stateful SymPy tools not advertised"
    fi
  done
}
