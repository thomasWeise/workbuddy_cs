#!/bin/bash -
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ "$(id -u)" -eq 0 ] || fail "fix_qepcad.sh must run as root"
command -v qepcad >/dev/null 2>&1 || fail "/usr/bin/qepcad is missing"
command -v timeout >/dev/null 2>&1 || fail "coreutils timeout is missing"

WRAPPER="/usr/local/bin/qepcad-noninteractive"
[ ! -e "$WRAPPER" ] || fail "$WRAPPER already exists; review/remove the stale wrapper before rebuilding"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing bounded EOF-aware QEPCAD wrapper."
cat > "$WRAPPER" <<'EOF'
#!/bin/bash
# Forward all I/O to qepcad; inject one graceful quit on EOF if none was sent.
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
    quit|quit[[:space:]]|quit[[:space:]][[:space:]]*|quit$'\r'|quit$'\r'[[:space:]]*) seen_quit=1 ;;
  esac
done
if [ "$seen_quit" -eq 0 ]; then printf 'quit\n' >&3 2>/dev/null || true; fi
exec 3>&-

wait "$qpid"; rc=$?
rm -f "$FIFO"
exit "$rc"
EOF
chmod 0755 "$WRAPPER"

[ -x "$WRAPPER" ] || fail "$WRAPPER is not executable"
grep -Fq 'timeout 30 /usr/bin/qepcad -noecho "$@" < "$FIFO"' "$WRAPPER" \
  || fail "QEPCAD wrapper command not written correctly"
grep -Fq 'if [ "$seen_quit" -eq 0 ]' "$WRAPPER" \
  || fail "QEPCAD wrapper EOF-quit injection missing"

LOG="$(mktemp /tmp/qepcad-fix.XXXXXX)"
trap 'rm -f "$LOG"' EXIT

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running QEPCAD explicit-quit smoke test."
if printf '%s\n' \
    '[tiny test]' \
    '(x)' \
    '0' \
    '(E x)[x = 3].' \
    'quit' \
    | timeout 45 "$WRAPPER" >"$LOG" 2>&1; then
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
    | timeout 45 "$WRAPPER" >"$LOG" 2>&1; then
  grep -Fq 'Quitting the QEPCAD system... Bye!' "$LOG" \
    || fail "QEPCAD raw-EOF smoke test did not shut down cleanly"
  grep -Fq 'Error INPUTRD' "$LOG" \
    && fail "QEPCAD raw-EOF smoke test injected quit at the wrong prompt"
else
  rc=$?
  tail -40 "$LOG" >&2 || true
  fail "QEPCAD raw-EOF smoke test failed or hung with exit code $rc"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done applying the QEPCAD fix."
