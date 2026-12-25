#!/usr/bin/env bash

# Specific tests for the jupymcp server.
# The server's --workspace-root is /workspace.
# Test both the original relative-path contract and the patched absolute-path
# form, then verify that the path guard still rejects escape attempts.
mcp_specific_jupyter() {
  local name="$1" config="$2" client base nb_dir rel_dir notebook abs_notebook sequence_args raw_sequence tool have venv_site
  local required=(create_notebook append_cell execute_cell read_notebook shutdown_notebook_session)

  have=1
  for tool in "${required[@]}"; do
    if ! mcp_has_tool "$config" "$tool"; then
      skip "$name: $tool tool not advertised"
      have=0
    fi
  done
  [ "$have" -eq 1 ] || return 0

  base="/workspace"
  mkdir -p "$base"
  nb_dir="$(mktemp -d "$base/mcp-verify-jupyter.XXXXXX")" || return 1
  rel_dir="$(basename "$nb_dir")"

  for client in python node; do
    notebook="${rel_dir}/smoke-${client}.ipynb"
    sequence_args="$("${VIRTUAL_ENV}/bin/python3" - "$notebook" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

path = sys.argv[1]
print(
    json.dumps(
        [
            {"tool": "create_notebook", "args": {"path": path}},
            {"tool": "append_cell", "args": {"path": path, "source": "1+1"}},
            {"tool": "execute_cell", "args": {"path": path, "index": 0}},
            {"tool": "read_notebook", "args": {"path": path}},
            {"tool": "shutdown_notebook_session", "args": {"path": path}},
        ]
    )
)
PY
)" || return 1

    log "TEST: $name specific notebook create/execute/read via $client (relative path)"
    mcp_call "$client" "$config" sequence sequence "$sequence_args" || return 1
    mcp_result_json_contains '"text/plain": "2"' || return 1
    mcp_result_json_contains '"action": "created"' || return 1
    mcp_result_not_contains 'Error:' || return 1

    abs_notebook="${nb_dir}/smoke-abs-${client}.ipynb"
    sequence_args="$("${VIRTUAL_ENV}/bin/python3" - "$abs_notebook" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

path = sys.argv[1]
print(
    json.dumps(
        [
            {"tool": "create_notebook", "args": {"path": path}},
            {"tool": "append_cell", "args": {"path": path, "source": "2+2"}},
            {"tool": "execute_cell", "args": {"path": path, "index": 0}},
            {"tool": "read_notebook", "args": {"path": path}},
            {"tool": "shutdown_notebook_session", "args": {"path": path}},
        ]
    )
)
PY
)" || return 1

    log "TEST: $name specific notebook create/execute/read via $client (absolute in-root path)"
    mcp_call "$client" "$config" sequence sequence "$sequence_args" || return 1
    mcp_result_json_contains '"text/plain": "4"' || return 1
    mcp_result_not_contains 'Error:' || return 1
  done

  # The agent workspace is an extra allowed workspace root.
  # Creating, writing and reading a notebook there proves that it is writable.
  agent_base="${HOME}/WorkBuddy"
  mkdir -p "$agent_base" || return 1
  agent_dir="$(mktemp -d "$agent_base/mcp-verify-jupyter-agent.XXXXXX")" || return 1
  for client in python node; do
    agent_notebook="${agent_dir}/agent-${client}.ipynb"
    agent_sequence="$("${VIRTUAL_ENV}/bin/python3" - "$agent_notebook" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

path = sys.argv[1]
print(
    json.dumps(
        [
            {"tool": "create_notebook", "args": {"path": path}},
            {"tool": "append_cell", "args": {"path": path, "source": "3+4"}},
            {"tool": "execute_cell", "args": {"path": path, "index": 0}},
            {"tool": "read_notebook", "args": {"path": path}},
            {"tool": "shutdown_notebook_session", "args": {"path": path}},
        ]
    )
)
PY
)" || return 1
    log "TEST: $name writes a notebook in the agent workspace via $client"
    mcp_call "$client" "$config" sequence sequence "$agent_sequence" || return 1
    mcp_result_json_contains '"text/plain": "7"' || return 1
    mcp_result_not_contains 'Error:' || return 1
  done
  rm -rf "$agent_dir"

  # execute must evaluate without appending a cell unless persist is requested.
  if mcp_has_tool "$config" create_notebook \
     && mcp_has_tool "$config" read_notebook \
     && mcp_has_tool "$config" execute; then
    for client in python node; do
      pure_notebook="${rel_dir}/pure-eval-${client}.ipynb"
      pure_sequence="$("${VIRTUAL_ENV}/bin/python3" - "$pure_notebook" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

path = sys.argv[1]
print(
    json.dumps(
        [
            {"tool": "create_notebook", "args": {"path": path}},
            {"tool": "read_notebook", "args": {"path": path}},
            {"tool": "execute", "args": {"path": path, "code": "6*7"}},
            {"tool": "read_notebook", "args": {"path": path}},
        ]
    )
)
PY
)" || return 1
      log "TEST: $name execute stays pure evaluation via $client"
      mcp_call "$client" "$config" sequence sequence "$pure_sequence" || return 1
      mcp_result_contains 'execute: 42' || return 1
      mcp_result_json_contains '"cells": []' || return 1
      mcp_result_not_contains 'Error:' || return 1
    done
  else
    skip "$name: pure-evaluation tools not all advertised"
  fi

  log "TEST: $name jupymcp path guard rejects outside-root and traversal paths"
  venv_site="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')" || return 1
  "${VIRTUAL_ENV}/bin/python3" - "$venv_site" <<'PY' || return 1
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, sys.argv[1])
from jupymcp.store import NotebookStore

with tempfile.TemporaryDirectory(prefix="mcp_verify_jupyter_") as tmp:
    root = Path(tmp).resolve()
    store = NotebookStore(root)
    inside = root / "allowed.ipynb"
    if store.resolve(str(inside)) != inside:
        raise SystemExit("FAIL: absolute in-root path was not accepted")
    for bad in (str(root.parent / "outside.ipynb"), "../escape.ipynb"):
        try:
            store.resolve(bad)
        except ValueError:
            continue
        raise SystemExit(f"FAIL: unsafe path was accepted: {bad}")
PY

  # Kernel ids are process-local, so exercise the now=true path inside one
  # MCP session via notebook-bound sessions instead of separate mcp_calls.
  if mcp_has_tool "$config" restart_notebook_session \
     && mcp_has_tool "$config" shutdown_notebook_session; then
    for client in python node; do
      lifecycle_notebook="${rel_dir}/now-${client}-lifecycle.ipynb"
      lifecycle_sequence="$("${VIRTUAL_ENV}/bin/python3" - "$lifecycle_notebook" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

path = sys.argv[1]
print(
    json.dumps(
        [
            {"tool": "create_notebook", "args": {"path": path}},
            {"tool": "append_cell", "args": {"path": path, "source": "6*7"}},
            {"tool": "execute_cell", "args": {"path": path, "index": 0}},
            {"tool": "restart_notebook_session", "args": {"path": path, "now": True}},
            {"tool": "shutdown_notebook_session", "args": {"path": path, "now": True}},
        ]
    )
)
PY
)" || return 1
      log "TEST: $name notebook kernel lifecycle with now=true via $client"
      mcp_call "$client" "$config" sequence sequence "$lifecycle_sequence" || return 1
      mcp_result_contains 'execution_count' || return 1
      mcp_result_not_contains 'Error:' || return 1
    done
  else
    skip "$name: notebook lifecycle tools not all advertised"
  fi

  # Raw kernel lifecycle tools must return caller-visible confirmation data.
  # A fixed kernel id keeps the whole lifecycle inside one MCP session.
  if mcp_has_tool "$config" start_kernel \
     && mcp_has_tool "$config" restart_kernel \
     && mcp_has_tool "$config" interrupt_kernel \
     && mcp_has_tool "$config" shutdown_kernel \
     && mcp_has_tool "$config" shutdown_all; then
    raw_sequence='[{"tool":"start_kernel","args":{"kwargs":{"kernel_id":"mcp-verify-raw"}}},{"tool":"restart_kernel","args":{"kernel_id":"mcp-verify-raw","now":true}},{"tool":"interrupt_kernel","args":{"kernel_id":"mcp-verify-raw"}},{"tool":"shutdown_kernel","args":{"kernel_id":"mcp-verify-raw","now":true}},{"tool":"shutdown_all","args":{"now":true}}]'
    for client in python node; do
      log "TEST: $name raw kernel lifecycle confirmation data via $client"
      mcp_call "$client" "$config" sequence sequence "$raw_sequence" || return 1
      mcp_result_json_contains '"action": "restarted"' || return 1
      mcp_result_json_contains '"action": "interrupted"' || return 1
      mcp_result_json_contains '"action": "shutdown"' || return 1
      mcp_result_json_contains '"action": "shutdown_all"' || return 1
      mcp_result_not_contains 'Error:' || return 1
    done
  else
    skip "$name: raw lifecycle tools not all advertised"
  fi

  rm -rf "$nb_dir"
}
