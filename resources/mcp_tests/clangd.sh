#!/usr/bin/env bash

# Specific tests for the clangd MCP server.
mcp_specific_clangd_mcp() {
  local name="$1" config="$2" dir file includes symbol
  dir="$WORK/clangd-specific"
  mkdir -p "$dir"
  file="$dir/sample.cpp"
  cat > "$file" <<'EOF'
#include <vector>
int mcp_verifier_add(int a, int b) { return a + b; }
EOF
  includes="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"file_path":sys.argv[1]}))' "$file")"
  symbol="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"symbol":sys.argv[1],"directory":sys.argv[2]}))' 'mcp_verifier_add' "$dir")"
  list_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"file_path":sys.argv[1]}))' "$file")"

  for client in python node; do
    log "TEST: $name specific get_includes via $client"
    mcp_call "$client" "$config" tool get_includes "$includes" || return 1
    log "TEST: $name specific find_symbol via $client"
    mcp_call "$client" "$config" tool find_symbol "$symbol" || return 1
    log "TEST: $name specific list_functions compact definition via $client"
    mcp_call "$client" "$config" tool list_functions "$list_args" || return 1
    mcp_result_contains 'mcp_verifier_add' || return 1
  done
}
