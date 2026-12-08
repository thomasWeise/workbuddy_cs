#!/usr/bin/env bash

# Specific tests for the Maven decoder MCP server.
# The shipped configuration disables this server; the generic fallback is used
# if a user enables it.
mcp_specific_maven_decoder_mcp() {
  local name="$1" config="$2"
  if [ -f "${HOME}/.m2/settings.xml" ]; then
    log "  $name: Maven settings present at ${HOME}/.m2/settings.xml"
  else
    skip "$name: Maven settings not present; skipping Maven-specific check"
  fi
  if mcp_has_tool "$config" decode_pom; then
    log "TEST: $name specific decode_pom via python"
    mcp_call python "$config" tool decode_pom '{}' || true
  else
    skip "$name: no known Maven-specific tool advertised; using generic checks"
  fi
}
