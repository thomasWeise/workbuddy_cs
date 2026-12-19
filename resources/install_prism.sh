#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

PRISM_VERSION="${PRISM_VERSION:-v4.12}"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing PRISM, version '$PRISM_VERSION'."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Cloning PRISM from GitHub."
git clone --depth 1 --branch "$PRISM_VERSION" "${GITHUB_PROXY:-}https://github.com/prismmodelchecker/prism.git" /opt/prism

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering working directory."
cd /opt/prism/prism

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Invoking make build."
make -j"$(nproc)"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Invoking make test."
make test

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating soft links."
ln -sf /opt/prism/prism/bin/prism /usr/local/bin/prism

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Printing the PRISM version."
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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Testing PRISM with a positional properties file."
if ! PRISM_FILE_OUT="$(prism "$SMOKE_DIR/smoke.pm" "$SMOKE_DIR/smoke.props" 2>&1)"; then
  printf '%s\n' "$PRISM_FILE_OUT"
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: PRISM property-file smoke test failed." >&2
  exit 1
fi
printf '%s\n' "$PRISM_FILE_OUT" | tail -n 8
if ! printf '%s\n' "$PRISM_FILE_OUT" | grep -Fq 'Result: 0.5'; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: PRISM property-file smoke test did not return 'Result: 0.5'." >&2
  exit 1
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Testing PRISM with an inline -pf property."
if ! PRISM_INLINE_OUT="$(prism "$SMOKE_DIR/smoke.pm" -pf 'P=? [ F "target" ]' 2>&1)"; then
  printf '%s\n' "$PRISM_INLINE_OUT"
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: PRISM inline-property smoke test failed." >&2
  exit 1
fi
printf '%s\n' "$PRISM_INLINE_OUT" | tail -n 8
if ! printf '%s\n' "$PRISM_INLINE_OUT" | grep -Fq 'Result: 0.5'; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: PRISM inline-property smoke test did not return 'Result: 0.5'." >&2
  exit 1
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing PRISM."
