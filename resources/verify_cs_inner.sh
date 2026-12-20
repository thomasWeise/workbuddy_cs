#!/usr/bin/env bash

# Inner verification script for the post-build GitHub Actions check.
# start_session.sh drops privileges to user 'user' before executing this file,
# so the same record_versions.sh checks that ran during the build are repeated
# inside the fully assembled image under the real session environment.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ "$(id -un)" = "user" ] \
  || fail "verify_cs_inner.sh must run as user 'user'"
[ -n "${VIRTUAL_ENV:-}" ] \
  || fail "VIRTUAL_ENV is not set; the base image should activate it"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
[ -f /tmp/record_versions.sh ] \
  || fail "record_versions.sh was not mounted at /tmp/record_versions.sh"
[ -f /tmp/verify_mcp_servers.sh ] \
  || fail "verify_mcp_servers.sh was not mounted at /tmp/verify_mcp_servers.sh"

check_runtime_aliases() {
  local venv_real pyver nodever exe prefix bin name
  venv_real="$(readlink -f /home/user/venv)"
  pyver="$(sed -n '1p' /home/user/.workbuddy/binaries/python/versions/current 2>/dev/null || true)"
  nodever="$(sed -n '1p' /home/user/.workbuddy/binaries/node/versions/current 2>/dev/null || true)"
  [ -n "$pyver" ] && [ -n "$nodever" ] || fail "missing managed version labels"
  exe="/home/user/.workbuddy/binaries/python/versions/$pyver/bin/python3"
  [ -x "$exe" ] || fail "managed python3 missing at $exe"
  [ "$(readlink -f "$(dirname "$exe")")" = "$venv_real/bin" ] \
    || fail "managed python3 bin dir does not resolve into $venv_real"
  prefix="$("$exe" -c 'import sys; print(sys.prefix)' 2>/dev/null || true)"
  [ "$(readlink -f "$prefix" 2>/dev/null || true)" = "$venv_real" ] \
    || fail "managed python sys.prefix is '$prefix', expected $venv_real"
  "$exe" -c 'import pip' >/dev/null 2>&1 || fail "managed python cannot import pip"
  for link in /home/user/.workbuddy/binaries/python/versions/*; do
    [ -L "$link" ] || continue
    [ "$(readlink -f "$link")" = "$venv_real" ] || fail "stale python alias $link"
  done
  [ "$(readlink -f /home/user/.workbuddy/binaries/python/envs/default 2>/dev/null || true)" = "$venv_real" ] \
    || fail "managed venv does not resolve to $venv_real"
  bin="/home/user/.workbuddy/binaries/node/versions/$nodever/bin"
  [ -d "$bin" ] && [ ! -L "$bin" ] || fail "managed node bin is not a real directory: $bin"
  for name in node npm npx; do
    [ -x "$bin/$name" ] || fail "managed node bin missing $name"
    case "$(readlink -f "$bin/$name")" in
      /usr/*) ;;
      *) fail "managed $name does not resolve under /usr" ;;
    esac
  done
  for name in python python3 pip pip3; do
    if [ -e "$bin/$name" ] || [ -L "$bin/$name" ]; then
      fail "managed node bin exposes $name"
    fi
  done
  [ -d /home/user/.workbuddy/binaries/node/cli-connector-packages/bin ] \
    || fail "WorkBuddy connector PATH directory missing"
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: managed runtimes resolve to $venv_real"
}

check_runtime_aliases

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ===== Post-build verification of workbuddy_cs ====="
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): User: $(id)"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VIRTUAL_ENV: $VIRTUAL_ENV"

rc_record=0
/bin/bash /tmp/record_versions.sh --verify-only || rc_record=$?

research_tools="${MCP_VERIFY_RESOURCES:-/tmp/verify_resources_local}/verify_research_tools.sh"
[ -f "$research_tools" ] \
  || fail "verify_research_tools.sh was not found at $research_tools"
rc_tools=0
/bin/bash "$research_tools" || rc_tools=$?

rc_mcp=0
/bin/bash /tmp/verify_mcp_servers.sh || rc_mcp=$?

skills="${MCP_VERIFY_RESOURCES:-/tmp/verify_resources_local}/skills/verify_workbuddy_skills.sh"
[ -f "$skills" ] \
  || fail "verify_workbuddy_skills.sh was not found at $skills"
rc_skills=0
/bin/bash "$skills" || rc_skills=$?

if [ "$rc_record" -ne 0 ] || [ "$rc_tools" -ne 0 ] || [ "$rc_mcp" -ne 0 ] || [ "$rc_skills" -ne 0 ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: record_versions=$rc_record, research_tools=$rc_tools, mcp_servers=$rc_mcp, skills=$rc_skills" >&2
  exit 1
fi
exit 0
