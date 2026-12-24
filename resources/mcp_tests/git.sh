#!/usr/bin/env bash

# Specific tests for the git MCP server.
mcp_specific_mcp_server_git() {
  local name="$1" config="$2" repo args branch_args diff_args add_args commit_args merge_args
  local base_branch count client feature_branch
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

  count="$(git -C "$repo" rev-list --count HEAD 2>/dev/null || printf '0')"
  if [ "$count" -lt 2 ]; then
    printf 'second\n' > "$repo/second.txt"
    git -C "$repo" add second.txt
    git -C "$repo" commit -q -m 'second commit'
  fi

  args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1]}))' "$repo")"
  branch_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1],"branch_type":"local"}))' "$repo")"
  diff_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1],"target":"HEAD~1"}))' "$repo")"
  add_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1],"files":["feature.txt"]}))' "$repo")"
  commit_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1],"message":"feature commit"}))' "$repo")"

  for client in python node; do
    feature_branch="mcp-verify-feature-${client}"
    merge_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1],"source_branch":sys.argv[2]}))' "$repo" "$feature_branch")"
    for tool in git_status git_log git_branch git_diff; do
      if mcp_has_tool "$config" "$tool"; then
        log "TEST: $name specific $tool via $client"
        case "$tool" in
          git_branch) call_args="$branch_args" ;;
          git_diff) call_args="$diff_args" ;;
          *) call_args="$args" ;;
        esac
        mcp_call "$client" "$config" tool "$tool" "$call_args" || return 1
      else
        skip "$name: $tool tool not advertised in this version"
      fi
    done

    # git_branch must accept repo_path alone and default to local branches.
    if mcp_has_tool "$config" git_branch; then
      log "TEST: $name specific git_branch default branch_type via $client"
      mcp_call "$client" "$config" tool git_branch "$args" || return 1
    fi

    base_branch="$(git -C "$repo" branch --show-current)"
    git -C "$repo" branch -D "$feature_branch" >/dev/null 2>&1 || true
    git -C "$repo" checkout -q -b "$feature_branch"
    printf 'feature %s\n' "$client" > "$repo/feature.txt"

    if mcp_has_tool "$config" git_add && mcp_has_tool "$config" git_commit; then
      log "TEST: $name specific git_add + git_commit via $client"
      mcp_call "$client" "$config" tool git_add "$add_args" || return 1
      mcp_call "$client" "$config" tool git_commit "$commit_args" || return 1
    else
      skip "$name: git_add/git_commit not advertised"
    fi

    git -C "$repo" checkout -q "$base_branch"
    if mcp_has_tool "$config" git_merge; then
      log "TEST: $name specific git_merge via $client"
      mcp_call "$client" "$config" tool git_merge "$merge_args" || return 1
    else
      skip "$name: git_merge not advertised"
    fi

    if mcp_has_tool "$config" git_reset; then
      printf 'reset\n' > "$repo/reset.txt"
      log "TEST: $name specific git_add + git_reset via $client"
      mcp_call "$client" "$config" tool git_add "$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"repo_path":sys.argv[1],"files":["reset.txt"]}))' "$repo")" || return 1
      mcp_call "$client" "$config" tool git_reset "$args" || return 1
      rm -f "$repo/reset.txt"
    else
      skip "$name: git_reset not advertised"
    fi
  done
}
