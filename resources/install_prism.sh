#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PRISM_VERSION="${PRISM_VERSION:-v4.12}"
log "Now installing PRISM, version '$PRISM_VERSION'."

log "Cloning PRISM from GitHub."
git clone --depth 1 --branch "$PRISM_VERSION" "${GITHUB_PROXY:-}https://github.com/prismmodelchecker/prism.git" /opt/prism

log "Entering working directory."
cd /opt/prism/prism || fail "cannot change directory to /opt/prism/prism"

log "Invoking make build."
make -j"$(nproc)"

log "Invoking make test."
make test

log "Creating soft links."
ln -sf /opt/prism/prism/bin/prism /usr/local/bin/prism

log "Printing the PRISM version."
prism -version

# Functional smoke tests.
# PRISM's -pf switch takes an inline property string; a properties file is
# supplied as a positional argument.
SMOKE_DIR="$(mktemp -d)"
trap 'rm -rf "$SMOKE_DIR"' EXIT
cat > "$SMOKE_DIR/smoke.pm" <<'EOF'
dtmc
module M
  s : [0..2] init 0;
  [] s=0 -> 0.5 : (s'=1) + 0.5 : (s'=2);
  [] s=1 -> (s'=1);
  [] s=2 -> (s'=2);
endmodule
label "target" = s=2;
EOF
cat > "$SMOKE_DIR/smoke.props" <<'EOF'
P=? [ F "target" ]
EOF

log "Testing PRISM with a positional properties file."
if ! PRISM_FILE_OUT="$(prism "$SMOKE_DIR/smoke.pm" "$SMOKE_DIR/smoke.props" 2>&1)"; then
  printf '%s\n' "$PRISM_FILE_OUT"
  log "ERROR: PRISM property-file smoke test failed." >&2
  exit 1
fi
printf '%s\n' "$PRISM_FILE_OUT" | tail -n 8
if ! printf '%s\n' "$PRISM_FILE_OUT" | grep -Fq 'Result: 0.5'; then
  log "ERROR: PRISM property-file smoke test did not return 'Result: 0.5'." >&2
  exit 1
fi

log "Testing PRISM with an inline -pf property."
if ! PRISM_INLINE_OUT="$(prism "$SMOKE_DIR/smoke.pm" -pf 'P=? [ F "target" ]' 2>&1)"; then
  printf '%s\n' "$PRISM_INLINE_OUT"
  log "ERROR: PRISM inline-property smoke test failed." >&2
  exit 1
fi
printf '%s\n' "$PRISM_INLINE_OUT" | tail -n 8
if ! printf '%s\n' "$PRISM_INLINE_OUT" | grep -Fq 'Result: 0.5'; then
  log "ERROR: PRISM inline-property smoke test did not return 'Result: 0.5'." >&2
  exit 1
fi

log "Done installing PRISM."
