#!/bin/bash -

# Complete sympy-mcp installation and fail-visible repair.
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if an uninitialized variable is used
set -o errexit   # set -e : exit the script if any statement returns a non-true value

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${VIRTUAL_ENV}/bin/python3"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"
VENV_SITE="$("$PYTHON" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Sympy MCP."
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Entering temp folder."
cd /tmp/

SRC="/tmp/sympy-mcp"
if [ -e "$SRC" ] || [ -L "$SRC" ]; then
  fail "$SRC already exists; remove the stale clone before rebuilding"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cloning Sympy mcp server."
git clone --depth 1 "${GITHUB_PROXY:-}https://github.com/sdiehl/sympy-mcp.git" "$SRC"

# Do the fail-fast fix before installing.
SERVER="$SRC/server.py"
[ -f "$SERVER" ] || fail "sympy-mcp server.py not found at $SERVER"
grep -Fq 'logger = logging.getLogger(__name__)' "$SERVER" \
  || fail "sympy-mcp logger setup missing; upstream changed"
grep -Fq 'print("Starting MCP server with stdio transport")' "$SERVER" \
  || fail "stdout print pattern missing; upstream fixed or changed it, review/remove this patch"
grep -Fq 'from sympy.physics.units import __dict__ as units_dict' "$SERVER" \
  || fail "SymPy unit registry import missing; upstream changed it"
grep -Fq '    # Add common units to local_vars' "$SERVER" \
  || fail "SymPy unit initialization anchor missing; upstream changed it"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching SymPy MCP (stdout + vector calculus + units)."
"$PYTHON" - "$SERVER" <<'PY'
"""Fail-fast patcher for sympy-mcp source."""
# flake8: noqa
# pylint: disable=invalid-name,redefined-outer-name
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")


def replace_once(text, old, new, label):
    """Replace one exact patch anchor or fail fast."""
    count = text.count(old)
    if count == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed"
        )
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    print(f"OK: {label}")
    return text.replace(old, new, 1)


# 1) Keep stdio transport clean (existing patch).
text = replace_once(
    text,
    '        print("Starting MCP server with stdio transport")',
    '        logger.info("Starting MCP server with stdio transport")',
    "stdout print -> logger",
)

# 2) Bind coordinate names to base SCALARS, not base vectors.
old_vec = """        # Add the coordinate variables to local_vars for easier access
        for i, base_vector in enumerate(cs.base_vectors()):
            vector_name = (
                f"{name}_{['x', 'y', 'z'][i]}"
                if not coord_names
                else f"{name}_{coord_names[i]}"
            )
            local_vars[vector_name] = base_vector
"""
new_vec = """        # Bind coordinate names to the coordinate system's SCALAR variables
        # (R.x, R.y, R.z), not its base vectors (R.i, R.j, R.k).
        # Binding to base vectors makes component expressions invalid.
        # It also makes derivative operators treat components as independent symbols.
        for i, base_scalar in enumerate(cs.base_scalars()):
            scalar_name = (
                f"{name}_{['x', 'y', 'z'][i]}"
                if not coord_names
                else f"{name}_{coord_names[i]}"
            )
            local_vars[scalar_name] = base_scalar
"""
text = replace_once(text, old_vec, new_vec, "coordinate names bound to base_scalars")

# 3) Use SymPy's unit-aware simplifier.
old_unit = "        result = expr.simplify()\n"
new_unit = (
    "        from sympy.physics.units.util import quantity_simplify\n"
    '        result = quantity_simplify(expr, across_dimensions=True, unit_system="SI")\n'
)
text = replace_once(
    text, old_unit, new_unit, "quantity_simplify_units uses quantity_simplify"
)

old_units = """    # Add common units to local_vars
    unit_vars = {
        "meter": meter,
        "second": second,
        "kilogram": kilogram,
        "ampere": ampere,
        "kelvin": kelvin,
        "mole": mole,
        "candela": candela,
        "kilometer": kilometer,
        "millimeter": millimeter,
        "gram": gram,
        "joule": joule,
        "newton": newton,
        "pascal": pascal,
        "watt": watt,
        "coulomb": coulomb,
        "volt": volt,
        "ohm": ohm,
        "farad": farad,
        "henry": henry,
        "speed_of_light": speed_of_light,
        "gravitational_constant": gravitational_constant,
        "planck": planck,
        "day": day,
        "year": year,
        "minute": minute,
        "hour": hour,
    }

    # Add to local_vars
    for name, unit in unit_vars.items():
        if unit is not None:
            local_vars[name] = unit
"""
new_units = """    # Register all named units exported by SymPy and their identifier-safe
    # abbreviations.
    # Exported names take priority when an abbreviation is ambiguous, such as
    # g for gram and for acceleration_due_to_gravity.
    import keyword

    from sympy.physics.units import Quantity

    for name, unit in units_dict.items():
        if name.startswith("_") or not isinstance(unit, Quantity):
            continue
        if name.isidentifier() and not keyword.iskeyword(name):
            local_vars[name] = unit
        abbreviation = getattr(unit, "abbrev", None)
        if abbreviation is not None:
            abbreviation = str(abbreviation)
            if abbreviation.isidentifier() and not keyword.iskeyword(abbreviation):
                if abbreviation not in local_vars:
                    local_vars[abbreviation] = unit
"""
text = replace_once(text, old_units, new_units, "full SymPy unit registry")

path.write_text(text, encoding="utf-8")
PY

grep -Fq 'logger.info("Starting MCP server with stdio transport")' "$SERVER" \
  || fail "stdout patch did not land in source"
if grep -Fq 'print("Starting MCP server with stdio transport")' "$SERVER"; then
  fail "old stdout print still present in source"
fi
grep -Fq 'for i, base_scalar in enumerate(cs.base_scalars()):' "$SERVER" \
  || fail "base_scalars binding patch did not land in source"
if grep -Fq 'for i, base_vector in enumerate(cs.base_vectors()):' "$SERVER"; then
  fail "old base_vectors binding still present in source"
fi
grep -Fq 'quantity_simplify(expr, across_dimensions=True, unit_system="SI")' "$SERVER" \
  || fail "quantity_simplify patch did not land in source"
if grep -Fq 'result = expr.simplify()' "$SERVER"; then
  fail "old Expr.simplify() still present in source"
fi
grep -Fq 'for name, unit in units_dict.items():' "$SERVER" \
  || fail "full SymPy unit registry patch did not land in source"
grep -Fq 'from sympy.physics.units import Quantity' "$SERVER" \
  || fail "Quantity import patch did not land in source"
if grep -Fq '"kg": kilogram' "$SERVER"; then
  fail "manual SI abbreviation subset is still present in source"
fi

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching the SymPy MCP tool catalog."
[ -f /tmp/fix_sympy_mcp_catalog.py ] \
  || fail "fix_sympy_mcp_catalog.py was not mounted at /tmp/fix_sympy_mcp_catalog.py"
"$PYTHON" /tmp/fix_sympy_mcp_catalog.py "$SERVER" \
  || fail "SymPy MCP catalog patch failed for source tree"
grep -Fq 'fix_sympy_mcp_catalog.py: SymPy-native limit and series tools' "$SERVER" \
  || fail "SymPy catalog marker missing in source tree"
grep -Fq 'def limit_expression(' "$SERVER" \
  || fail "limit_expression is missing from source tree"
grep -Fq 'def series_expansion(' "$SERVER" \
  || fail "series_expansion is missing from source tree"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing it."
"$PYTHON" -m pip install --no-cache-dir "$SRC"

# Verify the installed copy too, not only the source tree.
INSTALLED_SERVER="$VENV_SITE/server.py"
[ -f "$INSTALLED_SERVER" ] || fail "installed sympy-mcp server.py not found at $INSTALLED_SERVER"
grep -Fq 'logger.info("Starting MCP server with stdio transport")' "$INSTALLED_SERVER" \
  || fail "stdout patch missing in installed server.py"
if grep -Fq 'print("Starting MCP server with stdio transport")' "$INSTALLED_SERVER"; then
  fail "old stdout print still present in installed server.py"
fi
grep -Fq 'for i, base_scalar in enumerate(cs.base_scalars()):' "$INSTALLED_SERVER" \
  || fail "base_scalars binding patch missing in installed server.py"
if grep -Fq 'for i, base_vector in enumerate(cs.base_vectors()):' "$INSTALLED_SERVER"; then
  fail "old base_vectors binding still present in installed server.py"
fi
grep -Fq 'quantity_simplify(expr, across_dimensions=True, unit_system="SI")' "$INSTALLED_SERVER" \
  || fail "quantity_simplify patch missing in installed server.py"
if grep -Fq 'result = expr.simplify()' "$INSTALLED_SERVER"; then
  fail "old Expr.simplify() still present in installed server.py"
fi
grep -Fq 'for name, unit in units_dict.items():' "$INSTALLED_SERVER" \
  || fail "full SymPy unit registry patch missing in installed server.py"
grep -Fq 'from sympy.physics.units import Quantity' "$INSTALLED_SERVER" \
  || fail "Quantity import patch missing in installed server.py"
if grep -Fq '"kg": kilogram' "$INSTALLED_SERVER"; then
  fail "manual SI abbreviation subset is still present in installed server.py"
fi
"$PYTHON" /tmp/fix_sympy_mcp_catalog.py "$INSTALLED_SERVER" \
  || fail "SymPy MCP catalog patch failed for installed copy"
grep -Fq 'fix_sympy_mcp_catalog.py: SymPy-native limit and series tools' "$INSTALLED_SERVER" \
  || fail "SymPy catalog marker missing in installed server.py"
grep -Fq 'def limit_expression(' "$INSTALLED_SERVER" \
  || fail "limit_expression is missing from installed server.py"
grep -Fq 'def series_expansion(' "$INSTALLED_SERVER" \
  || fail "series_expansion is missing from installed server.py"

# Fail fast on result-correctness regressions, not just patch text.
echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Verifying SymPy MCP vector calculus and unit results."
"$PYTHON" - <<'PY' || fail "SymPy MCP vector/unit result smoke test failed"
import keyword

import server as s
from sympy.physics.units import Quantity
from sympy.physics.units import __dict__ as units_dict

s.initialize_units()

expected_names = set()
expected_abbreviations = set()
for unit_name, unit in units_dict.items():
    if unit_name.startswith("_") or not isinstance(unit, Quantity):
        continue
    if unit_name.isidentifier() and not keyword.iskeyword(unit_name):
        expected_names.add(unit_name)
    abbreviation = getattr(unit, "abbrev", None)
    if abbreviation is None:
        continue
    abbreviation = str(abbreviation)
    if abbreviation.isidentifier() and not keyword.iskeyword(abbreviation):
        expected_abbreviations.add(abbreviation)
expected_abbreviations.difference_update(expected_names)
missing_names = sorted(expected_names - set(s.local_vars))
if missing_names:
    raise SystemExit(f"FAIL: SymPy unit names missing from local_vars: {missing_names}")
missing_abbreviations = sorted(expected_abbreviations - set(s.local_vars))
if missing_abbreviations:
    raise SystemExit(
        f"FAIL: SymPy unit abbreviations missing from local_vars: {missing_abbreviations}"
    )
s.create_coordinate_system("R")

vf = s.create_vector_field("R", "R_y", "-R_x", "0")
assert "Error" not in vf, vf
assert str(s.expressions[s.calculate_curl(vf)]) == "(-2)*R.k"

vf2 = s.create_vector_field("R", "R_x", "R_y", "R_z")
assert str(s.expressions[s.calculate_divergence(vf2)]) == "3"

sf = s.introduce_expression("R_x**2 + R_y**2 + R_z**2")
assert str(s.expressions[s.calculate_gradient(sf)]) == (
    "2*R.x*R.i + 2*R.y*R.j + 2*R.z*R.k"
)

qf = s.quantity_simplify_units(s.introduce_expression("kilogram*meter/second**2"))
assert str(s.expressions[qf]) == "newton"

qf_abbrev = s.quantity_simplify_units(s.introduce_expression("kg*m/s**2"))
assert str(s.expressions[qf_abbrev]) == "newton", s.expressions[qf_abbrev]

extra_units = (
    ("N*m", "joule"),
    ("Hz", "hertz"),
    ("eV", "electronvolt"),
)
for expression, expected in extra_units:
    key = s.quantity_simplify_units(s.introduce_expression(expression))
    assert str(s.expressions[key]) == expected, s.expressions[key]

s.intro("x", [], [])
limit_key = s.limit_expression(s.introduce_expression("sin(x)/x"), "x", "0")
assert str(s.expressions[limit_key]) == "1", s.expressions[limit_key]
series_key = s.series_expansion(s.introduce_expression("exp(x)"), "x", "0", 4)
assert str(s.expressions[series_key]) == (
    "1 + x + x**2/2 + x**3/6 + O(x**4)"
), s.expressions[series_key]
print("OK: SymPy MCP vector, unit, limit and series smoke test")
PY

COMMIT="$(git -C "$SRC" rev-parse HEAD)"
printf '%s' "$COMMIT" > "${HOME}/.sympy_mcp_commit"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now cleaning up."
rm -rf "$SRC"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing Sympy MCP."
