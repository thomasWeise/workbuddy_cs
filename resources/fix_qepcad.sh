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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing bounded QEPCAD wrapper."
cat > "$WRAPPER" <<'EOF'
#!/bin/bash
set -o pipefail
exec timeout 30 /usr/bin/qepcad -noecho "$@"
EOF
chmod 0755 "$WRAPPER"

[ -x "$WRAPPER" ] || fail "$WRAPPER is not executable"
grep -Fq 'exec timeout 30 /usr/bin/qepcad -noecho "$@"' "$WRAPPER" \
  || fail "QEPCAD wrapper command not written correctly"

LOG="$(mktemp /tmp/qepcad-fix.XXXXXX)"
trap 'rm -f "$LOG"' EXIT

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running QEPCAD non-interactive smoke test."
if printf '%s\n' \
    '[tiny test]' \
    '(x)' \
    '0' \
    '(E x)[x = 3].' \
    'quit' \
    | timeout 45 "$WRAPPER" >"$LOG" 2>&1; then
  grep -Fq 'Quitting the QEPCAD system... Bye!' "$LOG" \
    || fail "QEPCAD smoke test finished without clean shutdown"
else
  rc=$?
  tail -40 "$LOG" >&2 || true
  fail "QEPCAD non-interactive smoke test failed with exit code $rc"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done applying the QEPCAD fix."
