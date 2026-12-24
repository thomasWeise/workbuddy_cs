#!/bin/bash -

# Complete sympy-mcp installation and fail-visible repair.
# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${VIRTUAL_ENV}/bin/python3"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"
VENV_SITE="$(venv_site "$PYTHON")"

log "Now installing Sympy MCP."
log "Entering temp folder."
cd /tmp/ || fail "cannot change directory to /tmp/"

SRC="/tmp/sympy-mcp"
if [ -e "$SRC" ] || [ -L "$SRC" ]; then
  fail "$SRC already exists; remove the stale clone before rebuilding"
fi

log "Now cloning Sympy mcp server."
git_clone "https://github.com/sdiehl/sympy-mcp.git" "$SRC" --label sympy-mcp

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

log "Patching SymPy MCP (stdout + vector calculus + units)."
/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_1_stdio_logging_anchor.txt" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_1_stdio_logging_replacement.txt" \
  --omit-trailing-newline \
  --marker 'logger.info("Starting MCP server with stdio transport")' \
  --label 'stdio logging' \
  || fail "patch failed: stdio logging"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_2_coordinate_binding_anchor.txt" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_2_coordinate_binding_replacement.txt" \
  --include-trailing-newline \
  --marker '# It also makes derivative operators treat components as independent symbols.' \
  --label 'coordinate binding' \
  || fail "patch failed: coordinate binding"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_3_units_simplify_anchor.txt" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_3_units_simplify_replacement.txt" \
  --include-trailing-newline \
  --marker 'from sympy.physics.units.util import quantity_simplify' \
  --label 'units simplify' \
  || fail "patch failed: units simplify"

/bin/bash "$PATCH_SH" \
  "$SERVER" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_4_unit_registry_anchor.txt" \
  "${PATCH_DIR}/install_sympy_mcp/SERVER/install_sympy_mcp_SERVER_4_unit_registry_replacement.txt" \
  --include-trailing-newline \
  --marker '# Exported names take priority when an abbreviation is ambiguous, such as' \
  --label 'unit registry' \
  || fail "patch failed: unit registry"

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

log "Patching the SymPy MCP tool catalog."
[ -f /tmp/fix_sympy_mcp_catalog.py ] \
  || fail "fix_sympy_mcp_catalog.py was not mounted at /tmp/fix_sympy_mcp_catalog.py"
"$PYTHON" /tmp/fix_sympy_mcp_catalog.py "$SERVER" \
  || fail "SymPy MCP catalog patch failed for source tree"
grep -Fq 'fix_sympy_mcp_catalog.py: SymPy-native limit and series tools' "$SERVER" \
  || fail "SymPy catalog marker missing in source tree"
grep -Fq 'fix_sympy_mcp_catalog.py: state discovery tool' "$SERVER" \
  || fail "SymPy state discovery marker missing in source tree"
grep -Fq 'fix_sympy_mcp_catalog.py: error results set isError' "$SERVER" \
  || fail "SymPy error result marker missing in source tree"
grep -Fq 'def limit_expression(' "$SERVER" \
  || fail "limit_expression is missing from source tree"
grep -Fq 'def series_expansion(' "$SERVER" \
  || fail "series_expansion is missing from source tree"
grep -Fq 'def list_state(' "$SERVER" \
  || fail "list_state is missing from source tree"

log "Now installing it."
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
grep -Fq 'fix_sympy_mcp_catalog.py: state discovery tool' "$INSTALLED_SERVER" \
  || fail "SymPy state discovery marker missing in installed server.py"
grep -Fq 'fix_sympy_mcp_catalog.py: error results set isError' "$INSTALLED_SERVER" \
  || fail "SymPy error result marker missing in installed server.py"
grep -Fq 'def limit_expression(' "$INSTALLED_SERVER" \
  || fail "limit_expression is missing from installed server.py"
grep -Fq 'def series_expansion(' "$INSTALLED_SERVER" \
  || fail "series_expansion is missing from installed server.py"
grep -Fq 'def list_state(' "$INSTALLED_SERVER" \
  || fail "list_state is missing from installed server.py"

# Fail fast on result-correctness regressions, not just patch text.
log "Verifying SymPy MCP vector calculus and unit results."
"$PYTHON" - <<'PY' || fail "SymPy MCP vector/unit result smoke test failed"
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import asyncio
import json
import keyword

import server as s  # type: ignore[import-untyped]
from sympy.physics.units import Quantity  # type: ignore[import-untyped]
from sympy.physics.units import __dict__ as units_dict  # type: ignore[import-untyped]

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
state = json.loads(s.list_state())
assert limit_key in state["expressions"], state["expressions"]
assert "x" in state["variables"], "introduced variable is missing from list_state"
error_result = asyncio.run(
    s.mcp.call_tool("solve_algebraically", {"expr_key": "missing", "solve_for_var_name": "x"})
)
assert error_result.is_error, "Error-shaped results must set isError"
print("OK: SymPy MCP vector, unit, limit, series, state and error flag smoke test")
PY

COMMIT="$(git -C "$SRC" rev-parse HEAD)"
printf '%s' "$COMMIT" > "${HOME}/.sympy_mcp_commit"

log "Now cleaning up."
rm -rf "$SRC"

log "Done installing Sympy MCP."
