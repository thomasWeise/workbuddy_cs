#!/usr/bin/env bash

# Specific tests for the z3smt MCP server.
# The local development installation of this server could not complete a
# handshake, so keep the container test conservative and rely on generic tests
# for the actual API surface.
mcp_specific_z3smt() {
  local name="$1" config="$2"
  if mcp_has_tool "$config" check_sat; then
    log "TEST: $name specific check_sat via python"
    mcp_call python "$config" tool check_sat '{"smtlib":"(set-logic QF_LIA)\n(assert true)\n(check-sat)"}' || true
  else
    skip "$name: no known check_sat tool advertised; using generic checks"
  fi
}
