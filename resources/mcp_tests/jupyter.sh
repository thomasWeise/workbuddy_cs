#!/usr/bin/env bash

# Specific tests for the jupymcp server.
# Notebook paths are relative to the server's --workspace-root, so the test
# notebook is created under ${HOME}/workbuddy-data and passed as a relative path.
mcp_specific_jupyter() {
  local name="$1" config="$2" client base nb_dir rel_dir notebook sequence_args tool have
  local required=(create_notebook append_cell execute_cell read_notebook shutdown_notebook_session)

  have=1
  for tool in "${required[@]}"; do
    if ! mcp_has_tool "$config" "$tool"; then
      skip "$name: $tool tool not advertised"
      have=0
    fi
  done
  [ "$have" -eq 1 ] || return 0

  base="${HOME}/workbuddy-data"
  mkdir -p "$base"
  nb_dir="$(mktemp -d "$base/mcp-verify-jupyter.XXXXXX")" || return 1
  rel_dir="$(basename "$nb_dir")"

  for client in python node; do
    notebook="${rel_dir}/smoke-${client}.ipynb"
    sequence_args="$("${VIRTUAL_ENV}/bin/python3" - "$notebook" <<'PY'
import json, sys
path = sys.argv[1]
print(json.dumps([
    {"tool": "create_notebook", "args": {"path": path}},
    {"tool": "append_cell", "args": {"path": path, "source": "1+1"}},
    {"tool": "execute_cell", "args": {"path": path, "index": 0}},
    {"tool": "read_notebook", "args": {"path": path}},
    {"tool": "shutdown_notebook_session", "args": {"path": path}},
]))
PY
)" || return 1

    log "TEST: $name specific notebook create/execute/read via $client"
    mcp_call "$client" "$config" sequence sequence "$sequence_args" || return 1
    mcp_result_contains '"text/plain": "2"' || return 1
    mcp_result_not_contains 'Error:' || return 1
  done

  rm -rf "$nb_dir"
}
