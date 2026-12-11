#!/usr/bin/env bash

# Build-time verification orchestrator for workbuddy_cs.
# It runs as user 'user' at the very end of the cs Dockerfile, after the
# version report has been generated. The actual functional checks are the ones
# already maintained in record_versions.sh; this wrapper guards the build
# preconditions and invokes that script in verify-only mode.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ "$(id -un)" = "user" ] \
  || fail "verify_cs_build.sh must run as user 'user'"
[ -n "${VIRTUAL_ENV:-}" ] \
  || fail "VIRTUAL_ENV is not set; the base image should activate it"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
[ -f /tmp/record_versions.sh ] \
  || fail "record_versions.sh was not mounted at /tmp/record_versions.sh"

VERSION_REPORT="${HOME}/workbuddy_cs_versions.md"
[ -s "$VERSION_REPORT" ] \
  || fail "version report '$VERSION_REPORT' is missing or empty"

check_runtime_aliases() {
  local venv_real pyver nodever dir exe prefix bin name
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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ===== Build-time verification of workbuddy_cs ====="
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): VIRTUAL_ENV: $VIRTUAL_ENV"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Version report: $VERSION_REPORT"

/bin/bash /tmp/record_versions.sh --verify-only \
  || fail "workbuddy_cs functionality checks failed"
grep -Fqx -- '# Python' "$VERSION_REPORT" \
  || fail "version report has no '# Python' section"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: build-time workbuddy_cs verification passed"
