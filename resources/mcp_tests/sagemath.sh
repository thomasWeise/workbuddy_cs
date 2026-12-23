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

  # Result-correctness checks: exact integer serialization and full simplification.
  if mcp_has_tool "$config" matrix_multiply; then
    for client in python node; do
      log "TEST: $name matrix_multiply exact integers via $client"
      mcp_call "$client" "$config" tool matrix_multiply \
        '{"matrix_a":[[1,2],[3,4]],"matrix_b":[[5,6],[7,8]]}' || return 1
      mcp_result_contains '[[19,22]' || return 1
      mcp_result_not_contains '19.0' || return 1
    done
  fi
  if mcp_has_tool "$config" matrix_operation; then
    for client in python node; do
      log "TEST: $name matrix_operation determinant exact integer via $client"
      mcp_call "$client" "$config" tool matrix_operation \
        '{"matrix":[[19,3],[4,5]],"operation":"determinant"}' || return 1
      mcp_result_contains '83' || return 1
      mcp_result_not_contains '83.0' || return 1
    done
  fi
  if mcp_has_tool "$config" matrix_operation; then
    for client in python node; do
      log "TEST: $name matrix_operation exact rational via $client"
      mcp_call "$client" "$config" tool matrix_operation \
        '{"matrix":[[2,0],[0,2]],"operation":"inverse"}' || return 1
      mcp_result_contains '1/2' || return 1
      mcp_result_not_contains '0.5' || return 1
    done
  fi
  if mcp_has_tool "$config" matrix_multiply; then
    for client in python node; do
      log "TEST: $name matrix_multiply large decimal string via $client"
      mcp_call "$client" "$config" tool matrix_multiply \
        '{"matrix_a":[["9007199254740993"]],"matrix_b":[[1]]}' || return 1
      mcp_result_contains '9007199254740993' || return 1
    done
  fi
  if mcp_has_tool "$config" simplify_expression; then
    for client in python node; do
      log "TEST: $name simplify_expression trig identity via $client"
      mcp_call "$client" "$config" tool simplify_expression \
        '{"expression":"sin(x)^2 + cos(x)^2"}' || return 1
      mcp_result_contains '"simplified":"1"' || return 1
      mcp_result_not_contains 'cos(x)' || return 1
    done
  fi

  if mcp_has_tool "$config" calculate_expression; then
    for client in python node; do
      log "TEST: $name calculate_expression keeps integral result via $client"
      mcp_call "$client" "$config" tool calculate_expression '{"expression":"2+3"}' || return 1
      mcp_result_contains '"numeric":5' || return 1
      mcp_result_not_contains '"numeric":5.0' || return 1
    done
  fi
  if mcp_has_tool "$config" geometry_operation; then
    for client in python node; do
      log "TEST: $name geometry_operation keeps 3-4-5 distance integral via $client"
      mcp_call "$client" "$config" tool geometry_operation \
        '{"operation":"distance","points":[[0,0],[3,4]]}' || return 1
      mcp_result_contains '"result":5' || return 1
      mcp_result_not_contains '"result":5.0' || return 1
    done
  fi
  if mcp_has_tool "$config" plot_expression; then
    local plot_out="${MCP_WORK_DIR:-/workspace}/sagemath_plot_output.png"
    for client in python node; do
      rm -f "$plot_out"
      log "TEST: $name plot_expression persists output_path via $client"
      mcp_call "$client" "$config" tool plot_expression \
        "{\"expression\":\"sin(x)\",\"output_path\":\"$plot_out\"}" || return 1
      [ -s "$plot_out" ] || { log "FAIL: plot_expression did not write $plot_out"; return 1; }
    done
    rm -f "$plot_out"
    for client in python node; do
      log "TEST: $name plot_expression SVG renders as PNG via $client"
      mcp_call "$client" "$config" tool plot_expression \
        '{"expression":"sin(x)","image_format":"svg"}' || return 1
      mcp_result_contains '"iVBORw0KGgo' || return 1
    done
  fi
}
