#!/usr/bin/env bash

# Specific tests for the Maven decoder MCP server.
# The shipped configuration disables this server; this check runs only if a
# user enables it.
mcp_specific_maven_decoder_mcp() {
  local name="$1" config="$2"
  if [ -f "${HOME}/.m2/settings.xml" ]; then
    log "  $name: Maven settings present at ${HOME}/.m2/settings.xml"
  else
    skip "$name: Maven settings not present; skipping Maven-specific check"
  fi
  if mcp_has_tool "$config" search_maven_central; then
    log "TEST: $name specific search_maven_central via python"
    mcp_call python "$config" tool search_maven_central \
      '{"query":"xmlpull","limit":3}' || return 1
    mcp_result_contains 'xmlpull' || return 1
    mcp_result_contains 'central.sonatype.com' || return 1
    mcp_result_not_contains 'Read timed out' || return 1
  fi

  if mcp_has_tool "$config" extract_class_info; then
    log "TEST: $name specific extract_class_info via python"
    mcp_call python "$config" tool extract_class_info '{"class_pattern":".*"}' || return 1
    mcp_result_not_contains 'nothing to repeat' || return 1
  elif mcp_has_tool "$config" decode_pom; then
    log "TEST: $name specific decode_pom via python"
    mcp_call python "$config" tool decode_pom '{}' || return 1
  else
    skip "$name: no known Maven-specific tool advertised; using generic checks"
  fi
}
