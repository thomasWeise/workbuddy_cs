#!/usr/bin/env bash

# Verify the MCP servers configured for workbuddy_cs.
#
# Every enabled server is tested with both a Python and a Node.js stdio MCP
# client.
# Generic API tests are followed by optional server-specific tests from
# resources/mcp_tests/.
# Generic tool errors are logged with full arguments, result text and server
# stderr, but are nonfatal by default because the generic sweep uses placeholder
# inputs.
# Specific tests are authoritative.
# This script never aborts early: all errors are logged with context and the
# final exit code is computed only at the end.

COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

# This verifier intentionally runs without strict mode: it never aborts early
# and computes its exit code only at the end.
# Restore that frozen behavior.
set +o pipefail
set +o errtrace
set +o nounset
set +o errexit

MCP_CONFIG="${MCP_CONFIG:-${HOME}/workbuddy_cs_mcp.json}"
if [ ! -f "$MCP_CONFIG" ]; then
  MCP_CONFIG="${HOME}/.workbuddy/mcp.json"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOURCES_DIR="${MCP_VERIFY_RESOURCES:-$SCRIPT_DIR}"
TESTS_DIR="$RESOURCES_DIR/mcp_tests"
TIMEOUT="${MCP_VERIFY_TIMEOUT:-20}"
# Generic tool errors are logged in full but are not fatal by default: the
# generic sweep uses placeholder arguments and is a protocol smoke test, not a
# semantic test.
# Server-specific tests use curated inputs and are authoritative.
# Set MCP_DIAGNOSTIC_FAIL_ON_TOOL_ERRORS=1 for a stricter diagnostic run.
MCP_DIAGNOSTIC_FAIL_ON_TOOL_ERRORS="${MCP_DIAGNOSTIC_FAIL_ON_TOOL_ERRORS:-0}"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/verify_mcp.XXXXXX")" || {
  log "FAIL: cannot create temporary work directory"
  exit 1
}
trap 'rm -rf "$WORK"' EXIT

TS() { ts; }
fail() { printf '%s FAIL: %s\n' "$(TS)" "$*" >&2; failures=$((failures + 1)); }
skip() { printf '%s SKIP: %s\n' "$(TS)" "$*"; }

failures=0
clients_ok=0
servers_tested=0
MCP_LAST_RESULT=""
MCP_LAST_SUMMARY=""
declare -A MCP_TOOL_CACHE

log "===== MCP server verification ====="
log "Configuration: $MCP_CONFIG"
log "Resources: $RESOURCES_DIR"
log "Per-request timeout: ${TIMEOUT}s"

# Generate safe sample inputs once.
# Path-like tool arguments from the generic sweep will be mapped to these by the
# clients via MCP_VERIFY_* variables.
SAMPLES="$WORK/samples"
mkdir -p "$SAMPLES"
REPO="$SAMPLES/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q
git -C "$REPO" config user.email verifier@example.invalid
git -C "$REPO" config user.name 'MCP Verifier'
printf 'hello\n' > "$REPO/hello.txt"
git -C "$REPO" add hello.txt
git -C "$REPO" commit -q -m 'initial commit'
FILE_VALUE="$SAMPLES/sample.cpp"
cat > "$FILE_VALUE" <<'EOF'
#include <vector>
int mcp_verifier_add(int a, int b) { return a + b; }
EOF
IMAGE_VALUE="$SAMPLES/sample.png"
"${VIRTUAL_ENV}/bin/python3" - "$IMAGE_VALUE" <<'PY' || true
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import sys

try:
    from PIL import Image

    Image.new("RGB", (16, 16), (30, 60, 90)).save(sys.argv[1])
except Exception as exc:  # noqa: BLE001
    print(f"PIL sample image unavailable: {exc}", file=sys.stderr)
PY
if [ ! -s "$IMAGE_VALUE" ]; then
  printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==' \
    | base64 -d > "$IMAGE_VALUE" 2>/dev/null || true
fi
# The configured LaTeX base may be an os.pathsep-separated root list.
# Sample files are always created under its primary root.
LATEX_BASE="${LATEX_SERVER_BASE_PATH:-/workspace}"
LATEX_BASE="${LATEX_BASE%%:*}"
mkdir -p "$LATEX_BASE" 2>/dev/null || true
TEX_DIR="$(mktemp -d "$LATEX_BASE/mcp-verify-latex.XXXXXX" 2>/dev/null || true)"
if [ -z "$TEX_DIR" ] || [ ! -d "$TEX_DIR" ]; then
  TEX_DIR="$SAMPLES/latex"
  mkdir -p "$TEX_DIR"
fi
LATEX_FILE="$TEX_DIR/sample.tex"
cat > "$LATEX_FILE" <<'EOF'
\documentclass{article}
\begin{document}
\section{Sample}
Hello from the MCP verifier.
\end{document}
EOF
SHIMS="$WORK/shims"
mkdir -p "$SHIMS"
MCP_VERIFY_XDG_OPEN_LOG="$WORK/xdg-open.calls"
export MCP_VERIFY_XDG_OPEN_LOG
: > "$MCP_VERIFY_XDG_OPEN_LOG"
cat > "$SHIMS/xdg-open" <<'EOF'
#!/bin/sh
# Canary, not a no-op: record every attempted GUI viewer launch.
# The OpenCV MCP patch must keep this log empty for the whole verification run.
printf '%s\n' "$*" >> "${MCP_VERIFY_XDG_OPEN_LOG:-/dev/null}"
exit 0
EOF
chmod 0755 "$SHIMS/xdg-open"
export PATH="$SHIMS:$PATH"
export MCP_VERIFY_SHIM_DIR="$SHIMS"
export MCP_VERIFY_REPO_VALUE="$REPO"
export MCP_VERIFY_PATH_VALUE="$REPO"
export MCP_VERIFY_FILE_VALUE="$FILE_VALUE"
export MCP_VERIFY_IMAGE_VALUE="$IMAGE_VALUE"
export MCP_VERIFY_LATEX_FILE="$LATEX_FILE"
log "Generated samples: repo=$REPO image=$IMAGE_VALUE latex=$LATEX_FILE"

client_runner() {
  case "$1" in
    python) printf '%s' "${VIRTUAL_ENV}/bin/python3 $RESOURCES_DIR/verify_mcp_client.py" ;;
    node) printf '%s' "node $RESOURCES_DIR/verify_mcp_client.js" ;;
    *) return 1 ;;
  esac
}

# mcp_call <python|node> <config> <tool|prompt|resource> <name> <json-args>
# Sets MCP_LAST_RESULT and MCP_LAST_SUMMARY.
# Returns 0 on success.
# This function is invoked by sourced server-specific test files.
# shellcheck disable=SC2329
mcp_call() {
  local kind="$1" config="$2" method="$3" target="$4" json_args="{}"
  local runner out err rc ok
  if [ "$#" -ge 5 ]; then json_args="$5"; fi
  runner="$(client_runner "$kind")" || { fail "unknown MCP client '$kind'"; return 1; }
  out="$WORK/call.${kind}.$$.out"
  err="$WORK/call.${kind}.$$.err"
  case "$method" in
    tool) payload=(--tool "$target" --args "$json_args") ;;
    sequence) payload=(--tool-sequence "$json_args") ;;
    prompt) payload=(--prompt "$target" --args "$json_args") ;;
    resource) payload=(--resource "$target") ;;
    *) fail "mcp_call: unknown method '$method'"; return 1 ;;
  esac
  # shellcheck disable=SC2086
  if $runner "$config" "${payload[@]}" > "$out" 2> "$err"; then rc=0; else rc=$?; fi
  if [ -s "$err" ]; then sed 's/^/  /' "$err" >&2; fi
  if [ ! -s "$out" ]; then
    fail "mcp_call: $kind client for '$target' produced no JSON summary"
    MCP_LAST_RESULT=""; MCP_LAST_SUMMARY="{}"
    return 1
  fi
  MCP_LAST_SUMMARY="$("${VIRTUAL_ENV}/bin/python3" - "$out" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

try:
    with open(sys.argv[1], encoding="utf-8") as handle:
        data = json.load(handle)
except (OSError, ValueError) as exc:
    print(json.dumps({"ok": False, "resultText": "", "parseError": str(exc)}))
    raise SystemExit(0) from exc
print(
    json.dumps(
        {
            "ok": bool(data.get("ok")),
            "resultText": data.get("resultText", ""),
            "failures": data.get("failures", []),
            "toolErrors": data.get("toolErrors", []),
        },
        separators=(",", ":"),
    )
)
PY
)"
  ok="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print("1" if json.load(sys.stdin).get("ok") else "0")' <<< "$MCP_LAST_SUMMARY" 2>/dev/null || echo 0)"
  MCP_LAST_RESULT="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.load(sys.stdin).get("resultText",""))' <<< "$MCP_LAST_SUMMARY" 2>/dev/null || true)"
  call_tool_errors="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(len(json.load(sys.stdin).get("toolErrors",[])))' <<< "$MCP_LAST_SUMMARY" 2>/dev/null || echo 1)"
  if [ "$ok" != "1" ] || [ "$call_tool_errors" -ne 0 ]; then
    printf '%s\n' "$MCP_LAST_SUMMARY" >&2
    if [ "$rc" -ne 0 ]; then
      fail "mcp_call: $kind client for '$target' exited $rc"
    else
      fail "mcp_call: $kind client reported failure for '$target' ($call_tool_errors tool error(s))"
    fi
    return 1
  fi
  return 0
}

# This function is invoked by sourced server-specific test files.
# shellcheck disable=SC2329
mcp_result_contains() {
  local fragment="$1"
  case "$MCP_LAST_RESULT" in
    *"$fragment"*) return 0 ;;
    *) fail "result did not contain expected fragment '$fragment': ${MCP_LAST_RESULT:0:300}"; return 1 ;;
  esac
}

# Check a JSON fragment without depending on whitespace outside strings.
# Whitespace inside JSON strings is preserved.
# This helper is invoked by sourced server-specific test files.
# shellcheck disable=SC2329
mcp_result_json_contains() {
  local fragment="$1"
  if MCP_RESULT_TEXT="$MCP_LAST_RESULT" MCP_FRAGMENT_TEXT="$fragment" "${VIRTUAL_ENV}/bin/python3" <<'PY' >/dev/null 2>&1; then
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import os


def compact(text):
    """Remove whitespace outside JSON strings."""
    out = []
    quoted = False
    escaped = False
    for char in text:
        if quoted:
            out.append(char)
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                quoted = False
        elif char == '"':
            quoted = True
            out.append(char)
        elif char.isspace():
            continue
        else:
            out.append(char)
    return "".join(out)


needle = compact(os.environ["MCP_FRAGMENT_TEXT"])
haystack = compact(os.environ["MCP_RESULT_TEXT"])
raise SystemExit(0 if needle in haystack else 1)
PY
    return 0
  fi
  fail "result did not contain JSON fragment '$fragment': ${MCP_LAST_RESULT:0:300}"
  return 1
}

# This function is invoked by sourced server-specific test files.
# shellcheck disable=SC2329
mcp_result_not_contains() {
  local fragment="$1"
  case "$MCP_LAST_RESULT" in
    *"$fragment"*) fail "result unexpectedly contained forbidden fragment '$fragment': ${MCP_LAST_RESULT:0:300}"; return 1 ;;
    *) return 0 ;;
  esac
}

# This function is invoked by sourced server-specific test files.
# shellcheck disable=SC2329
mcp_has_tool() {
  local config="$1" tool="$2" key="$1:$2" out err runner
  if [ -n "${MCP_TOOL_CACHE[$key]+set}" ]; then
    [ "${MCP_TOOL_CACHE[$key]}" = "1" ]
    return $?
  fi
  runner="$(client_runner python)" || return 1
  out="$WORK/tools.$$.out"; err="$WORK/tools.$$.err"
  # shellcheck disable=SC2086
  $runner "$config" --list-tools > "$out" 2> "$err" || true
  if "${VIRTUAL_ENV}/bin/python3" - "$out" "$tool" <<'PY' >/dev/null 2>&1
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)
tools = json.loads(data.get("resultText", "[]"))
raise SystemExit(
    0 if any(t.get("name") == sys.argv[2] for t in tools if isinstance(t, dict)) else 1
)
PY
  then
    MCP_TOOL_CACHE["$key"]=1
    return 0
  fi
  MCP_TOOL_CACHE["$key"]=0
  return 1
}

if [ ! -d "$RESOURCES_DIR" ] || [ ! -f "$RESOURCES_DIR/verify_mcp_client.py" ] || \
   [ ! -f "$RESOURCES_DIR/verify_mcp_client.js" ]; then
  fail "MCP client files not found under $RESOURCES_DIR"
  log "===== MCP verification complete: $failures failure(s) ====="
  exit 1
fi

if [ -d "$TESTS_DIR" ]; then
  for test_file in "$TESTS_DIR"/*.sh; do
    [ -f "$test_file" ] || continue
    # shellcheck disable=SC1090
    source "$test_file"
  done
fi

if [ ! -f "$MCP_CONFIG" ]; then
  fail "MCP configuration not found at $MCP_CONFIG"
  log "===== MCP verification complete: $failures failure(s) ====="
  exit 1
fi

if ! "${VIRTUAL_ENV}/bin/python3" - "$MCP_CONFIG" <<'PY' >/dev/null 2>&1
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    config = json.load(handle)
assert isinstance(config, dict)
assert isinstance(config.get("mcpServers", {}), dict)
PY
then
  fail "MCP configuration is not valid JSON with an mcpServers object: $MCP_CONFIG"
  log "===== MCP verification complete: $failures failure(s) ====="
  exit 1
fi

"${VIRTUAL_ENV}/bin/python3" - "$MCP_CONFIG" > "$WORK/servers.tsv" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    config = json.load(handle)
for name, entry in sorted(config.get("mcpServers", {}).items()):
    if not isinstance(entry, dict):
        print(f"{name}\tBAD\t{entry!r}\t")
        continue
    disabled = "1" if entry.get("disabled", False) else "0"
    command = str(entry.get("command", ""))
    args = "\x1f".join(str(a) for a in entry.get("args", []))
    print(f"{name}\t{disabled}\t{command}\t{args}")
PY

while IFS=$'\t' read -r name disabled command args_joined; do
  [ -n "$name" ] || continue
  if [ "$disabled" = "BAD" ]; then
    fail "server '$name' has a non-object configuration: $command"
    continue
  fi
  if [ "$disabled" = "1" ]; then
    skip "server '$name' is disabled in configuration"
    continue
  fi

  servers_tested=$((servers_tested + 1))
  log "---- server: $name ----"

  if [ -z "$command" ]; then
    fail "server '$name' has no command"
    continue
  fi
  case "$command" in
    /*) [ -x "$command" ] || fail "server '$name': command '$command' is missing or not executable" ;;
    *) command -v "$command" >/dev/null 2>&1 || fail "server '$name': command '$command' not found on PATH" ;;
  esac

  IFS=$'\x1f' read -r -a arg_array <<< "$args_joined"
  for arg in "${arg_array[@]}"; do
    case "$arg" in
      /*) [ -e "$arg" ] || fail "server '$name': argument path '$arg' does not exist" ;;
    esac
  done

  server_env="$WORK/${name}.env.json"
  "${VIRTUAL_ENV}/bin/python3" - "$MCP_CONFIG" "$name" > "$server_env" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import os
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    config = json.load(handle)
entry = config.get("mcpServers", {}).get(sys.argv[2], {})
env = dict(entry.get("env", {}))
env["HOME"] = env.get("HOME") or os.environ.get("HOME", "")
shim = os.environ.get("MCP_VERIFY_SHIM_DIR", "")
if shim:
    existing = env.get("PATH") or os.environ.get("PATH", "")
    env["PATH"] = shim + os.pathsep + existing
viewer_log = os.environ.get("MCP_VERIFY_XDG_OPEN_LOG", "")
if viewer_log:
    env["MCP_VERIFY_XDG_OPEN_LOG"] = viewer_log
if os.environ.get("MCP_VERIFY_CLEAR_DISPLAY", "1") == "1":
    env.pop("DISPLAY", None)
print(
    json.dumps(
        {
            "serverName": sys.argv[2],
            "command": entry.get("command", ""),
            "args": entry.get("args", []),
            "env": env,
        }
    )
)
PY

  # LATEX_SERVER_BASE_PATH and JUPYMCP_WORKSPACE_ROOTS may hold several
  # os.pathsep-separated roots, so every entry is checked separately.
  for key in LEAN_PROJECT_PATH LATEX_SERVER_BASE_PATH OPENCV_DNN_MODELS_DIR JUPYMCP_WORKSPACE_ROOTS; do
    value="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.load(open(sys.argv[1])).get("env",{}).get(sys.argv[2],""))' "$server_env" "$key" 2>/dev/null || true)"
    if [ -n "$value" ]; then
      IFS=: read -r -a root_list <<< "$value"
      for root in "${root_list[@]}"; do
        [ -d "$root" ] \
          || fail "server '$name': $key directory '$root' does not exist"
      done
    fi
  done

  for client in python node; do
    runner="$(client_runner "$client")"
    out="$WORK/${name}.${client}.out"
    err="$WORK/${name}.${client}.err"
    log "TEST: $name via $client client (generic)"
    # shellcheck disable=SC2086
    if $runner "$server_env" > "$out" 2> "$err"; then :; else
      fail "server '$name': $client client exited non-zero despite its own error handling"
    fi
    [ -s "$err" ] && sed 's/^/  /' "$err" >&2
    if [ ! -s "$out" ]; then
      fail "server '$name': $client generic client produced no JSON summary"
      continue
    fi
    summary="$("${VIRTUAL_ENV}/bin/python3" - "$out" <<'PY' 2>&1 || true
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)
c = data.get("counts", {})
failures = data.get("failures", [])
tool_errors = data.get("toolErrors", [])
print(
    f"tools={c.get('tools', 0)} resources={c.get('resources', 0)} prompts={c.get('prompts', 0)} "
    f"protocolFailures={len(failures)} toolErrors={len(tool_errors)}"
)


def compact(value, limit=4000):
    text = (
        value
        if isinstance(value, str)
        else json.dumps(value, ensure_ascii=False, sort_keys=True)
    )
    return text[:limit] + ("...<truncated>" if len(text) > limit else "")


for index, issue in enumerate(failures, 1):
    print(f"  PROTOCOL-FAILURE[{index}]: {compact(issue)}")
for index, issue in enumerate(tool_errors, 1):
    print(
        f"  TOOL-ERROR[{index}]: tool={issue.get('tool')!r} message={issue.get('message')!r}"
    )
    print(f"    args={compact(issue.get('args', {}), 2000)}")
    print(f"    result={compact(issue.get('resultText', ''), 4000)}")
stderr_text = data.get("stderrText", "")
if stderr_text:
    print("  SERVER-STDERR-TAIL:")
    for line in stderr_text.strip().splitlines()[-60:]:
        print(f"    {line[:700]}")
PY
)"
    [ -n "$summary" ] || { fail "server '$name': $client generic summary could not be parsed"; continue; }
    log "  $client: $summary"
    client_failures="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(len(json.load(sys.stdin).get("failures",[])))' < "$out" 2>/dev/null || echo 1)"
    client_tool_errors="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(len(json.load(sys.stdin).get("toolErrors",[])))' < "$out" 2>/dev/null || echo 1)"
    if [ "$client_failures" -eq 0 ] && { [ "$client_tool_errors" -eq 0 ] || [ "$MCP_DIAGNOSTIC_FAIL_ON_TOOL_ERRORS" != "1" ]; }; then
      clients_ok=$((clients_ok + 1))
    else
      fail "server '$name': $client generic client reported $client_failures failure(s) and $client_tool_errors tool error(s)"
    fi
  done

  safe_name="$(printf '%s' "$name" | tr -c 'A-Za-z0-9_' '_')"
  test_func="mcp_specific_${safe_name}"
  if declare -F "$test_func" >/dev/null 2>&1; then
    log "TEST: $name specific tests"
    "$test_func" "$name" "$server_env" || fail "server '$name': specific tests reported failures"
  else
    skip "no specific test module for '$name'"
  fi
done < "$WORK/servers.tsv"

# Some patched servers are disabled in the shipped MCP configuration or are
# builtin plugins, so their regression tests must run independently of the
# per-server loop above.
for fix_test in \
  mcp_specific_maven_decoder_fix \
  mcp_specific_papers_fix \
  mcp_specific_sheetagent; do
  if declare -F "$fix_test" >/dev/null 2>&1; then
    log "TEST: $fix_test patch regressions"
    "$fix_test" "$fix_test" "$MCP_CONFIG" || fail "$fix_test reported failures"
  fi
done

if [ -s "$MCP_VERIFY_XDG_OPEN_LOG" ]; then
  fail "xdg-open was invoked during MCP verification; viewer side effects are not disabled: $(tr '\n' ' ' < "$MCP_VERIFY_XDG_OPEN_LOG" | cut -c1-500)"
fi

log "Servers tested: $servers_tested; successful generic client runs: $clients_ok"
log "===== MCP verification complete: $failures failure(s) ====="
[ "$failures" -eq 0 ]
exit $?
