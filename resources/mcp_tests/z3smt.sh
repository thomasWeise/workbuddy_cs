#!/usr/bin/env bash

# Specific tests for the z3smt MCP server.
mcp_specific_z3smt() {
  local name="$1" config="$2" sat_args logic_args delete_sequence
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

  # simplify must render Z3's canonical Not(x <= 0) as x > 0.
  if mcp_has_tool "$config" simplify; then
    for client in python node; do
      log "TEST: $name simplify renders conventional greater-than via $client"
      mcp_call "$client" "$config" tool simplify \
        '{"expression":"And(x > 0, x > 0)"}' || return 1
      mcp_result_contains 'x > 0' || return 1
      mcp_result_not_contains 'Not(' || return 1
    done
  else
    skip "$name: simplify tool not advertised"
  fi

  # delete_session must remove the named session while leaving default alone.
  if mcp_has_tool "$config" session_push \
     && mcp_has_tool "$config" delete_session \
     && mcp_has_tool "$config" list_sessions; then
    delete_sequence='[{"tool":"session_push","args":{"session_id":"mcp-verify-delete"}},{"tool":"list_sessions","args":{}},{"tool":"delete_session","args":{"session_id":"mcp-verify-delete"}},{"tool":"list_sessions","args":{}}]'
    for client in python node; do
      log "TEST: $name delete_session removes only the named session via $client"
      mcp_call "$client" "$config" sequence sequence "$delete_sequence" || return 1
      mcp_result_contains "- mcp-verify-delete: 0 constraints" || return 1
      mcp_result_contains "Deleted session 'mcp-verify-delete'" || return 1
      mcp_result_contains 'No active sessions' || return 1
      mcp_result_not_contains 'Error:' || return 1
    done
  else
    skip "$name: delete_session tools not all advertised"
  fi
}
