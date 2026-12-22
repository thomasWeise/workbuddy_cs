#!/bin/bash -
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if an uninitialized variable is used
set -o errexit   # set -e : exit the script if any statement returns a non-true value

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

if [ "$(id -u)" -ne 0 ] && [ "${WB_QEPCAD_ALLOW_USER:-0}" != "1" ]; then
  fail "fix_qepcad.sh must run as root"
fi
command -v qepcad >/dev/null 2>&1 || fail "/usr/bin/qepcad is missing"
command -v timeout >/dev/null 2>&1 || fail "coreutils timeout is missing"

MARKER="fix_qepcad.sh: EOF-aware wrapper"
WRAPPER="${WB_QEPCAD_WRAPPER:-/usr/local/bin/qepcad-noninteractive}"
BATCH="${WB_QEPCAD_BATCH:-$(dirname "$WRAPPER")/qepcad-batch}"

if [ -e "$WRAPPER" ]; then
  grep -Fq "$MARKER" "$WRAPPER" \
    || fail "$WRAPPER already exists without the expected marker; review it before rebuilding"
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): QEPCAD wrapper is already installed."
else
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing bounded EOF-aware QEPCAD wrapper."
  cat > "$WRAPPER" <<'EOF'
#!/bin/bash
# fix_qepcad.sh: EOF-aware wrapper
# Forward all I/O to qepcad and inject one graceful quit on EOF if none was sent.
set -o pipefail
trap '' PIPE

FIFO="$(mktemp -u /tmp/qepcad-wrap.XXXXXX)"
mkfifo "$FIFO"

timeout 30 /usr/bin/qepcad -noecho "$@" < "$FIFO" &
qpid=$!
exec 3>"$FIFO"

seen_quit=0
while IFS= read -r line || [ -n "$line" ]; do
  printf '%s\n' "$line" >&3 || break
  case "$line" in
    quit|quit[[:space:]]|quit[[:space:]][[:space:]]*|quit$'\r'|quit$'\r'[[:space:]][[:space:]]*) seen_quit=1 ;;
  esac
done
if [ "$seen_quit" -eq 0 ]; then printf 'quit\n' >&3 2>/dev/null || true; fi
exec 3>&-

wait "$qpid"; rc=$?
rm -f "$FIFO"
exit "$rc"
EOF
  chmod 0755 "$WRAPPER"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing the QEPCAD batch driver."
cat > "$BATCH" <<'EOF'
#!/usr/bin/env bash
# Drive one QEPCAD B quantifier elimination from the command line.
# The formula may be passed as the first argument or supplied on stdin.
# Repeated go commands advance normalization, projection, and solution phases.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

VARS="${QEPCAD_VARS:-(x)}"
FORMULA="${1:-}"
if [ -z "$FORMULA" ]; then
  FORMULA="$(cat)"
fi
[ -n "$FORMULA" ] || { echo "usage: qepcad-batch FORMULA" >&2; exit 2; }

{
  printf '[workbuddy batch]\n%s\n0\n%s\n' "$VARS" "$FORMULA"
  for _ in $(seq 1 12); do
    printf 'go\n'
  done
  printf 'quit\n'
} | timeout 60 /usr/bin/qepcad -noecho
EOF
chmod 0755 "$BATCH"

[ -x "$WRAPPER" ] || fail "$WRAPPER is not executable"
[ -x "$BATCH" ] || fail "$BATCH is not executable"
grep -Fq "$MARKER" "$WRAPPER" || fail "QEPCAD wrapper marker missing"

DEFAULT="${WB_QEPCAD_DEFAULT:-/usr/local/bin/qepcad}"
if [ -e "$DEFAULT" ] || [ -L "$DEFAULT" ]; then
  [ -L "$DEFAULT" ] \
    || fail "default QEPCAD path '$DEFAULT' exists and is not a symlink"
  [ "$(readlink "$DEFAULT")" = "$WRAPPER" ] \
    || fail "default QEPCAD path '$DEFAULT' does not point to the EOF-aware wrapper"
else
  ln -s "$WRAPPER" "$DEFAULT" \
    || fail "could not create default QEPCAD symlink '$DEFAULT'"
fi
[ "$(readlink "$DEFAULT")" = "$WRAPPER" ] \
  || fail "default QEPCAD symlink verification failed"

LOG="$(mktemp /tmp/qepcad-fix.XXXXXX)"
trap 'rm -f "$LOG"' EXIT

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running QEPCAD explicit-quit smoke test."
if printf '%s\n' \
    '[tiny test]' \
    '(x)' \
    '0' \
    '(E x)[x = 3].' \
    'quit' \
    | timeout 45 "$DEFAULT" >"$LOG" 2>&1; then
  grep -Fq 'Quitting the QEPCAD system... Bye!' "$LOG" \
    || fail "QEPCAD explicit-quit smoke test finished without clean shutdown"
else
  rc=$?
  tail -40 "$LOG" >&2 || true
  fail "QEPCAD explicit-quit smoke test failed with exit code $rc"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running QEPCAD raw-EOF smoke test."
if printf '%s\n' \
    '[tiny test]' \
    '(x)' \
    '0' \
    '(E x)[x = 3].' \
    | timeout 45 "$DEFAULT" >"$LOG" 2>&1; then
  grep -Fq 'Quitting the QEPCAD system... Bye!' "$LOG" \
    || fail "QEPCAD raw-EOF smoke test did not shut down cleanly"
  if grep -Fq 'Error INPUTRD' "$LOG"; then
    fail "QEPCAD raw-EOF smoke test injected quit at the wrong prompt"
  fi
else
  rc=$?
  tail -40 "$LOG" >&2 || true
  fail "QEPCAD raw-EOF smoke test failed or hung with exit code $rc"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running QEPCAD batch smoke test."
if "$BATCH" '(E x)[x = 3].' >"$LOG" 2>&1; then
  grep -Fq 'TRUE' "$LOG" \
    || { tail -40 "$LOG" >&2; fail "QEPCAD batch smoke test did not reach a solution"; }
else
  rc=$?
  tail -40 "$LOG" >&2 || true
  fail "QEPCAD batch smoke test failed with exit code $rc"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done applying the QEPCAD fix."
