#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Python and Python packages."

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

# The base image workbuddy_plain already creates and activates ${VIRTUAL_ENV}.
# Verify that this is really the case: installing into the system interpreter
# would succeed here but leave a broken downstream image.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Checking the activated virtual environment."
[ -n "${VIRTUAL_ENV:-}" ] \
  || fail "VIRTUAL_ENV is not set; the base image should activate it"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
[ -x "${VIRTUAL_ENV}/bin/pip" ] \
  || fail "venv pip not found at ${VIRTUAL_ENV}/bin/pip"
resolved_python="$(command -v python3 || true)"
[ "$resolved_python" = "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "python3 resolves to '${resolved_python:-<missing>}', not to ${VIRTUAL_ENV}/bin/python3; the virtual environment is not activated"
"${VIRTUAL_ENV}/bin/python3" -c 'import sys; sys.exit(0 if sys.prefix != sys.base_prefix else 1)' \
  || fail "${VIRTUAL_ENV} is not a functional Python virtual environment"
"${VIRTUAL_ENV}/bin/python3" -m pip --version >/dev/null 2>&1 \
  || fail "pip is not usable in ${VIRTUAL_ENV}"
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Virtual environment ${VIRTUAL_ENV} is active and usable."


# Do not keep wheel archives: on a 20+ GiB image the pip cache alone can cost
# several GiB of runner disk and final image size.
# This applies to child scripts (MCP and NLP installs) as well.
export PIP_NO_CACHE_DIR=1

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing pip Packages."
"${VIRTUAL_ENV}/bin/python3" -m pip install --no-input --no-cache-dir --default-timeout=300 --timeout=300 --retries=100 -r /tmp/requirements.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the Hydra CLI fix."
/bin/bash /tmp/fix_hydra.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching PuLP COIN_CMD to use CyLP's CBC."
/bin/bash /tmp/fix_pulp_cylp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching sense2vec cosine similarity."
/bin/bash /tmp/fix_sense2vec.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing MCP packages."
/bin/bash /tmp/install_python_mcps.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing NLP packages."
/bin/bash /tmp/install_nlp.sh

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Force-installing compatibility overrides."
"${VIRTUAL_ENV}/bin/python3" -m pip install --no-input --no-cache-dir --force-reinstall --no-deps --default-timeout=300 --timeout=300 --retries=100 -r /tmp/requirements_force.txt

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing Python compatibility shims."
COMPAT_DIR="${PYTHON_COMPAT_DIR:-/tmp}"
for name in mpfi_compat.py passagemath_compat.py; do
  [ -f "$COMPAT_DIR/$name" ] \
    || fail "compatibility module $name not found at $COMPAT_DIR/$name"
done
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
cp "$COMPAT_DIR/mpfi_compat.py" "$VENV_SITE/mpfi.py"
cp "$COMPAT_DIR/passagemath_compat.py" "$VENV_SITE/passagemath.py"
"${VIRTUAL_ENV}/bin/python3" - <<'PY' || fail "Python compatibility shim smoke test failed"
import mpfi
import passagemath

a = mpfi.Interval(1.5, 1.5)
b = mpfi.Interval(2.5, 2.5)
c = a + b
assert c.low == 4.0 and c.high == 4.0, c
assert passagemath.ZZ(2) + passagemath.ZZ(3) == 5
print("OK: mpfi and passagemath compatibility shims work")
PY

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing the passagemath CLI wrapper."
[ -f /tmp/passagemath_cli.py ] \
  || fail "passagemath_cli.py was not mounted at /tmp/passagemath_cli.py"
cp /tmp/passagemath_cli.py "$VENV_SITE/passagemath_cli.py"
PASSAGEMATH_CLI="${VIRTUAL_ENV}/bin/passagemath"
cat > "$PASSAGEMATH_CLI" <<EOF
#!/bin/sh
# passagemath CLI compatibility wrapper.
# The Python entry point applies Sage's preparser to -c expressions.
exec "${VIRTUAL_ENV}/bin/python3" -m passagemath_cli "\$@"
EOF
chmod 0755 "$PASSAGEMATH_CLI"

PASSAGEMATH_VERSION="$("$PASSAGEMATH_CLI" --version 2>&1)" \
  || fail "passagemath CLI --version failed: $PASSAGEMATH_VERSION"
[ -n "$PASSAGEMATH_VERSION" ] \
  || fail "passagemath CLI --version produced no output"
if grep -Fq 'Traceback' <<< "$PASSAGEMATH_VERSION"; then
  fail "passagemath CLI --version emitted a traceback: $PASSAGEMATH_VERSION"
fi

PASSAGEMATH_OUT="$("$PASSAGEMATH_CLI" -c 'print(factor(12))' 2>&1)" \
  || fail "passagemath CLI failed: $PASSAGEMATH_OUT"
case "$PASSAGEMATH_OUT" in
  *'2^2 * 3'*) ;;
  *) fail "passagemath CLI output is unexpected: $PASSAGEMATH_OUT" ;;
esac

PASSAGEMATH_SAGE_SYNTAX="$("$PASSAGEMATH_CLI" -c 'print(factor(x^4-1))' 2>&1)" \
  || fail "passagemath CLI Sage syntax failed: $PASSAGEMATH_SAGE_SYNTAX"
case "$PASSAGEMATH_SAGE_SYNTAX" in
  *'x^2 + 1'*) ;;
  *) fail "passagemath CLI Sage syntax output is unexpected: $PASSAGEMATH_SAGE_SYNTAX" ;;
esac

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Removing pip caches."
rm -rf "${HOME}/.cache/pip" "${HOME}/.cache/uv" "${HOME}/.cache/huggingface" "${HOME}/.cache/torch" "${HOME}/.cache/stanza" || true

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Python and Python packages."
