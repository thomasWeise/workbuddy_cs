#!/usr/bin/env bash

# Specific tests for the Lean MCP server.
mcp_specific_lean_mcp() {
  local name="$1" config="$2" code args
  code='import Mathlib

theorem mcp_verifier_add_zero (n : Nat) : n + 0 = n := by
  simp
'
  args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"lean_code":sys.argv[1],"timeout":120}))' "$code")"

  for client in python node; do
    log "TEST: $name specific verify_lean_theorem via $client"
    if mcp_call "$client" "$config" tool verify_lean_theorem "$args"; then
      log "  $client: theorem verification returned a result"
    fi
  done
}
