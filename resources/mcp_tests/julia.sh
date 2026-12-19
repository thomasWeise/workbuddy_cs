#!/usr/bin/env bash

# Specific tests for the Julia MCP server.
mcp_specific_julia() {
  local name="$1" config="$2" args
  args='{"code":"1 + 1"}'
  for client in python node; do
    if mcp_has_tool "$config" julia_eval; then
      log "TEST: $name specific julia_eval via $client"
      mcp_call "$client" "$config" tool julia_eval "$args" || return 1
      log "  $client result: ${MCP_LAST_RESULT:0:240}"
    else
      skip "$name: julia_eval tool not advertised"
    fi
  done

  if mcp_has_tool "$config" julia_delete_session \
     && mcp_has_tool "$config" julia_list_sessions; then
    local delete_sequence
    delete_sequence='[{"tool":"julia_eval","args":{"code":"1 + 1"}},{"tool":"julia_list_sessions","args":{}},{"tool":"julia_delete_session","args":{}},{"tool":"julia_list_sessions","args":{}}]'
    for client in python node; do
      log "TEST: $name julia_delete_session clears the temporary session via $client"
      mcp_call "$client" "$config" sequence sequence "$delete_sequence" || return 1
      mcp_result_contains 'Deleted Julia session' || return 1
      mcp_result_contains 'No active Julia sessions' || return 1
      mcp_result_not_contains 'Error:' || return 1
    done
  else
    skip "$name: julia session-deletion tools not all advertised"
  fi
}
