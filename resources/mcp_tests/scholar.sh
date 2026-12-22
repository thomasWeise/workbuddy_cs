#!/usr/bin/env bash

# Specific tests for the Scholar MCP server.
mcp_specific_scholar() {
  local name="$1" config="$2" out rc
  local harness="$TESTS_DIR/scholar_mcp_tests.py"

  if [ ! -f "$harness" ]; then
    fail "$name: Scholar MCP test harness not found at $harness"
    return 1
  fi

  log "TEST: $name exhaustive semantic cases via python"
  out="$("${VIRTUAL_ENV}/bin/python3" "$harness" "$config" 2>&1)"
  rc=$?
  if [ -n "$out" ]; then
    printf '%s\n' "$out" | sed 's/^/  /'
  fi
  if [ "$rc" -ne 0 ]; then
    fail "$name: Scholar MCP test harness failed with exit code $rc"
    return 1
  fi
  log "OK: $name exhaustive semantic cases passed"
}
