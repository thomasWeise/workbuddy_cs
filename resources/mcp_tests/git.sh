#!/usr/bin/env bash

# Specific tests for the git MCP server.
mcp_specific_mcp_server_git() {
  local name="$1" config="$2" repo args branch_args call_args
  repo="${MCP_VERIFY_REPO_VALUE:-$WORK/git-specific}"
  if [ ! -d "$repo/.git" ]; then
    mkdir -p "$repo"
    git -C "$repo" init -q
    git -C "$repo" config user.email verifier@example.invalid
    git -C "$repo" config user.name 'MCP Verifier'
    printf 'hello\n' > "$repo/hello.txt"
    git -C "$repo" add hello.txt
    git -C "$repo" commit -q -m 'initial commit'
  fi
  args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1]}))' "$repo")"
  branch_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1],"branch_type":"local"}))' "$repo")"

  for client in python node; do
    for tool in git_status git_log git_branch; do
      if mcp_has_tool "$config" "$tool"; then
        log "TEST: $name specific $tool via $client"
        call_args="$args"
        if [ "$tool" = "git_branch" ]; then call_args="$branch_args"; fi
        mcp_call "$client" "$config" tool "$tool" "$call_args" || true
      else
        skip "$name: $tool tool not advertised in this version"
      fi
    done
  done
}
