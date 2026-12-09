#!/usr/bin/env bash

# Specific tests for the z3smt MCP server.
mcp_specific_z3smt() {
  local name="$1" config="$2" sat_args logic_args
  sat_args='{"constraints":["x > 0","x < 3"],"variables":{"x":"int"}}'
  logic_args='{"logic_program":"# Declarations\nObject = EnumSort([obj1, obj2])\nColor = EnumSort([red, green, blue])\nassign = Function(Object -> Color)\n\n# Constraints\nassign(obj1) != assign(obj2)\n"}'

  for client in python node; do
    if mcp_has_tool "$config" check_sat; then
      log "TEST: $name specific check_sat via $client"
      mcp_call "$client" "$config" tool check_sat "$sat_args" || return 1
      mcp_result_contains 'sat' || return 1
      mcp_result_not_contains 'Error:' || return 1
    else
      skip "$name: check_sat tool not advertised"
    fi

    if mcp_has_tool "$config" solve_logic_program; then
      log "TEST: $name specific solve_logic_program via $client"
      mcp_call "$client" "$config" tool solve_logic_program "$logic_args" || return 1
      mcp_result_contains 'sat' || return 1
      mcp_result_not_contains 'Error:' || return 1
      mcp_result_not_contains "Error: name 'Object_sort' is not defined" || return 1
    else
      skip "$name: solve_logic_program tool not advertised"
    fi
  done
}
