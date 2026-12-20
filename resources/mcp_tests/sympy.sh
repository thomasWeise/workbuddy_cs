#!/usr/bin/env bash

# Specific tests for the SymPy MCP server.
# SymPy tool state is per MCP session, so dependent calls are issued as one
# sequence inside a single client process.
mcp_specific_sympy() {
  local name="$1" config="$2" sequence_args tool newton_count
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

  # Result-correctness checks run in one session because SymPy state is per-server.
  # Expression keys are deterministic because each MCP call starts a fresh server.
  local vector_tools=(create_coordinate_system create_vector_field calculate_curl
    calculate_divergence calculate_gradient quantity_simplify_units print_latex_expression)
  for tool in "${vector_tools[@]}"; do
    if ! mcp_has_tool "$config" "$tool"; then
      skip "$name: $tool tool not advertised"
      return 0
    fi
  done

  sequence_args='[{"tool":"create_coordinate_system","args":{"name":"R"}},{"tool":"create_vector_field","args":{"coord_sys_name":"R","component_x":"R_y","component_y":"-R_x","component_z":"0"}},{"tool":"calculate_curl","args":{"vector_field_key":"vector_0"}},{"tool":"print_latex_expression","args":{"expr_key":"vector_1"}},{"tool":"create_vector_field","args":{"coord_sys_name":"R","component_x":"R_x","component_y":"R_y","component_z":"R_z"}},{"tool":"calculate_divergence","args":{"vector_field_key":"vector_2"}},{"tool":"print_latex_expression","args":{"expr_key":"expr_3"}},{"tool":"introduce_expression","args":{"expr_str":"R_x**2 + R_y**2 + R_z**2","expr_var_name":"scalar"}},{"tool":"calculate_gradient","args":{"scalar_field_key":"scalar"}},{"tool":"print_latex_expression","args":{"expr_key":"vector_5"}},{"tool":"introduce_expression","args":{"expr_str":"kilogram*meter/second**2","expr_var_name":"force"}},{"tool":"quantity_simplify_units","args":{"expr_key":"force"}},{"tool":"print_latex_expression","args":{"expr_key":"expr_7"}},{"tool":"introduce_expression","args":{"expr_str":"kg*m/s**2","expr_var_name":"force_abbrev"}},{"tool":"quantity_simplify_units","args":{"expr_key":"force_abbrev"}},{"tool":"print_latex_expression","args":{"expr_key":"expr_9"}},{"tool":"introduce_expression","args":{"expr_str":"N*m","expr_var_name":"energy_abbrev"}},{"tool":"quantity_simplify_units","args":{"expr_key":"energy_abbrev"}},{"tool":"print_latex_expression","args":{"expr_key":"expr_11"}},{"tool":"introduce_expression","args":{"expr_str":"Hz","expr_var_name":"frequency_abbrev"}},{"tool":"quantity_simplify_units","args":{"expr_key":"frequency_abbrev"}},{"tool":"print_latex_expression","args":{"expr_key":"expr_13"}},{"tool":"introduce_expression","args":{"expr_str":"eV","expr_var_name":"energy_unit_abbrev"}},{"tool":"quantity_simplify_units","args":{"expr_key":"energy_unit_abbrev"}},{"tool":"print_latex_expression","args":{"expr_key":"expr_15"}}]'
  for client in python node; do
    log "TEST: $name vector calculus and SI units via $client"
    mcp_call "$client" "$config" sequence sequence "$sequence_args" || return 1
    mcp_result_contains '\left(-2\right)' || return 1
    mcp_result_contains '\hat{k}_{R}' || return 1
    mcp_result_contains 'print_latex_expression: 3' || return 1
    mcp_result_contains '\hat{i}_{R}' || return 1
    mcp_result_contains '\hat{j}_{R}' || return 1
    mcp_result_contains '\text{N}' || return 1
    mcp_result_contains '\text{J}' || return 1
    mcp_result_contains '\text{Hz}' || return 1
    mcp_result_contains '\text{eV}' || return 1
    newton_count="$(printf '%s' "$MCP_LAST_RESULT" | grep -oF '\text{N}' | wc -l)"
    [ "$newton_count" -ge 2 ] || return 1
    mcp_result_not_contains 'Error:' || return 1
  done

  # The two SymPy-only catalog tools must exist and execute, not merely appear.
  local catalog_tools=(limit_expression series_expansion)
  for tool in "${catalog_tools[@]}"; do
    if ! mcp_has_tool "$config" "$tool"; then
      skip "$name: $tool tool not advertised"
      return 0
    fi
  done

  # introduce_expression increments expression_counter even with expr_var_name,
  # so limit_expression/series_expansion results land at expr_1/expr_3.
  sequence_args='[{"tool":"intro","args":{"var_name":"x","pos_assumptions":[],"neg_assumptions":[]}},{"tool":"introduce_expression","args":{"expr_str":"sin(x)/x","expr_var_name":"lim_input"}},{"tool":"limit_expression","args":{"expr_key":"lim_input","var_name":"x","point":"0"}},{"tool":"print_latex_expression","args":{"expr_key":"expr_1"}},{"tool":"introduce_expression","args":{"expr_str":"exp(x)","expr_var_name":"series_input"}},{"tool":"series_expansion","args":{"expr_key":"series_input","var_name":"x","point":"0","order":4}},{"tool":"print_latex_expression","args":{"expr_key":"expr_3"}}]'
  for client in python node; do
    log "TEST: $name limit_expression and series_expansion via $client"
    mcp_call "$client" "$config" sequence sequence "$sequence_args" || return 1
    mcp_result_contains '1' || return 1
    mcp_result_contains 'x' || return 1
    mcp_result_not_contains 'not found' || return 1
    mcp_result_not_contains 'Error:' || return 1
  done
}
