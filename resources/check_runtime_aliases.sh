#!/usr/bin/env bash
# Shared runtime-alias precondition check for the workbuddy_cs verifiers.
# WorkBuddy's managed Python and Node aliases must resolve to the system venv
# and the system Node installation rather than the bundled runtimes.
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
  log "OK: managed runtimes resolve to $venv_real"
}
