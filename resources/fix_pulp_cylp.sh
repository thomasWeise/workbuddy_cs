#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Patching PuLP COIN_CMD to use CyLP's CBC."

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${PULP_COIN_PYTHON:-${VIRTUAL_ENV}/bin/python3}"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"
SITE="$("$PYTHON" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
COIN="${PULP_COIN_PATH:-$SITE/pulp/apis/coin.py}"
[ -f "$COIN" ] || fail "pulp/apis/coin.py not found at $COIN"

MARKER='WORKBUDDY_CYLP_CBC'
NEWMARKER='WORKBUDDY_CYLP_CBC_V2'
if grep -Fq "$NEWMARKER" "$COIN"; then
  log "PuLP CyLP CBC v2 patch is already present."
  exit 0
fi

if ! grep -Fq "$MARKER" "$COIN"; then
/bin/bash "$PATCH_SH" \
  "$COIN" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_1_coin_cmd_docstring_anchor.txt" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_1_coin_cmd_docstring_replacement.txt" \
  --include-trailing-newline \
  --marker 'The WorkBuddy image patches this solver to use the CBC library bundled with' \
  --label 'coin cmd docstring' \
  || fail "patch failed: coin cmd docstring"

/bin/bash "$PATCH_SH" \
  "$COIN" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_2_default_path_anchor.txt" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_2_default_path_replacement.txt" \
  --include-trailing-newline \
  --marker 'return "cylp-cbc"' \
  --label 'default path' \
  || fail "patch failed: default path"

/bin/bash "$PATCH_SH" \
  "$COIN" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_3_available_anchor.txt" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_3_available_replacement.txt" \
  --include-trailing-newline \
  --marker 'from cylp.cy import CyClpSimplex' \
  --label 'available' \
  || fail "patch failed: available"

/bin/bash "$PATCH_SH" \
  "$COIN" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_4_sense_flip_anchor.txt" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_4_sense_flip_replacement.txt" \
  --include-trailing-newline \
  --marker 'if lp.sense == constants.LpMaximize:' \
  --label 'sense flip' \
  || fail "patch failed: sense flip"

"$PYTHON" - "$COIN" <<'PY' || fail "could not patch PuLP COIN_CMD"
"""Replace the compute-dependent solve_CBC method span."""

import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")

start = text.find("    def solve_CBC(")
if start < 0:
    raise SystemExit("FAIL: solve_CBC anchor not found; upstream changed")
end = text.find("    def getOptions(", start)
if end < 0:
    raise SystemExit("FAIL: getOptions anchor not found; upstream changed")
if text.count("    def solve_CBC(") != 1:
    raise SystemExit("FAIL: solve_CBC anchor is not unique")

new_method = '''    def solve_CBC(self, lp: LpProblem, use_mps: bool = True) -> tuple[constants.LpSolveStatus, bool]:
        # WORKBUDDY_CYLP_CBC: solve in-process with the CBC library from cylp.
        from cylp.cy import CyClpSimplex

        tmpLp, tmpMps, tmpSol, tmpMst = self.create_tmp_files(
            lp.name, "lp", "mps", "sol", "mst"
        )
        try:
            (
                _var_names_list,
                constr_names_list,
                _objective_name,
                pulp_names_in_column_order,
            ) = lp.writeMPS(tmpMps, rename=True)
            simplex = CyClpSimplex()
            simplex.logLevel = 1 if self.msg else 0
            if simplex.readMps(tmpMps, keepNames=True) != 0:
                raise PulpSolverError("CyLP: could not read generated MPS file")

            if self.mip:
                cbc = simplex.getCbcModel()
                cbc.logLevel = 1 if self.msg else 0
                if self.timeLimit is not None:
                    cbc.maximumSeconds = float(self.timeLimit)
                if self.optionsDict.get("gapRel") is not None:
                    cbc.allowableFractionGap = float(self.optionsDict["gapRel"])
                if self.optionsDict.get("gapAbs") is not None:
                    cbc.allowableGap = float(self.optionsDict["gapAbs"])
                if self.optionsDict.get("maxNodes") is not None:
                    cbc.maximumNodes = int(self.optionsDict["maxNodes"])
                if self.optionsDict.get("threads") is not None:
                    cbc.numberThreads = int(self.optionsDict["threads"])
                cbc.solve()
                solver_status = cbc.status
                has_solution = solver_status == "solution" or (
                    str(solver_status).startswith("stopped") and cbc.solutionCount > 0
                )
                column_values = cbc.primalColumnSolution
                column_duals = cbc.dualColumnSolution
                row_values = cbc.primalConstraintSolution
                row_duals = cbc.dualConstraintSolution
            else:
                simplex.logLevel = 1 if self.msg else 0
                simplex.initialSolve()
                solver_status = simplex.getStatusString()
                has_solution = str(solver_status).lower() == "optimal"
                column_values = simplex.primalColumnSolution
                column_duals = simplex.dualColumnSolution
                row_values = simplex.primalConstraintSolution
                row_duals = simplex.dualConstraintSolution

            text_status = str(solver_status).lower()
            S = constants.LpSolveStatus
            if text_status in ("solution", "optimal", "finished"):
                status = S.Optimal
            elif "gap" in text_status:
                status = S.GapLimit
            elif "time" in text_status:
                status = S.TimeLimit
            elif "nodes" in text_status:
                status = S.NodeLimit
            elif "stopped" in text_status:
                status = S.Stopped
            elif "infeasible" in text_status:
                status = S.Infeasible
            elif "unbounded" in text_status:
                status = S.Unbounded
            else:
                status = S.Undefined
            if not has_solution or status not in (
                S.Optimal,
                S.GapLimit,
                S.TimeLimit,
                S.NodeLimit,
                S.Stopped,
            ):
                return status, False

            mps_column_names = list(simplex.getVariableNames())
            if len(mps_column_names) != len(pulp_names_in_column_order):
                raise PulpSolverError(
                    "CyLP: MPS column names do not match the PuLP variable order"
                )
            if len(row_values) != len(constr_names_list):
                raise PulpSolverError(
                    "CyLP: MPS row count does not match the PuLP constraint order"
                )

            values = {}
            reduced_costs = {}
            for index, mps_name in enumerate(mps_column_names):
                pulp_name = pulp_names_in_column_order[index]
                values[pulp_name] = float(column_values[index])
                reduced_costs[pulp_name] = float(column_duals[index])

            reverse_cn = {
                constr_names_list[index]: constraint.name
                for index, constraint in enumerate(lp.constraints())
            }
            slacks = {}
            shadow_prices = {}
            for index, mps_name in enumerate(constr_names_list):
                pulp_name = reverse_cn[mps_name]
                slacks[pulp_name] = float(row_values[index])
                shadow_prices[pulp_name] = float(row_duals[index])

            lp.assignVarsVals(values)
            lp.assignVarsDj(reduced_costs)
            lp.assignConsPi(shadow_prices)
            lp.assignConsSlack(slacks, activity=True)
            return status, True
        finally:
            self.delete_tmp_files(tmpMps, tmpLp, tmpSol, tmpMst)

'''
text = text[:start] + new_method + text[end:]
path.write_text(text, encoding="utf-8")
print("OK: PuLP COIN_CMD now uses CyLP CBC")
PY
fi

if ! grep -Fq "$NEWMARKER" "$COIN"; then
/bin/bash "$PATCH_SH" \
  "$COIN" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_5_cbc_relaxed_solution_anchor.txt" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_5_cbc_relaxed_solution_replacement.txt" \
  --include-trailing-newline \
  --marker '# WORKBUDDY_CYLP_CBC_V2: trust finite CBC primal solutions.' \
  --label 'cbc relaxed solution' \
  || fail "patch failed: cbc relaxed solution"

/bin/bash "$PATCH_SH" \
  "$COIN" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_6_cbc_relaxed_status_mapping_anchor.txt" \
  "${PATCH_DIR}/fix_pulp_cylp/COIN/fix_pulp_cylp_COIN_6_cbc_relaxed_status_mapping_replacement.txt" \
  --include-trailing-newline \
  --marker 'if has_solution and status == S.Infeasible:' \
  --label 'cbc relaxed status mapping' \
  || fail "patch failed: cbc relaxed status mapping"
fi

"$PYTHON" - "$COIN" <<'PY' || fail "could not apply PuLP 4.x compatibility aliases"
"""Restore stable PuLP 3.x public aliases in the package __init__.py."""

import pathlib
import sys

init_path = pathlib.Path(sys.argv[1]).parents[1] / "__init__.py"
init_text = init_path.read_text(encoding="utf-8")
if "WORKBUDDY_PULP_COMPAT" in init_text:
    print("OK: PuLP 4.x compatibility aliases already present")
else:
    compat = '''# WORKBUDDY_PULP_COMPAT: restore stable PuLP 3.x public aliases.
from . import constants as _wb_constants

PULP_CBC_CMD = COIN_CMD
LpStatus = {int(status): status.name for status in LpSolveStatus}
LpStatus.update({status.name: int(status) for status in LpSolveStatus})
if not hasattr(_wb_constants, "LpStatus"):
    _wb_constants.LpStatus = LpStatus
del _wb_constants

'''
    init_text = init_text.rstrip() + "\n\n" + compat
    init_path.write_text(init_text, encoding="utf-8")
    print("OK: PuLP 4.x compatibility aliases applied")
PY

"$PYTHON" - <<'PY' || fail "PuLP CyLP CBC smoke test failed"
# ruff: noqa: RUF100
# flake8: noqa: E501, LN001, LN002, TRY003, D100, D103
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
import pulp

solver = pulp.COIN_CMD(msg=False)
if not solver.available():
    raise SystemExit("FAIL: patched COIN_CMD reports itself unavailable")

problem = pulp.LpProblem("workbuddy_cylp_smoke", pulp.LpMaximize)
x = problem.add_variable("x", lowBound=0, cat="Integer")
y = problem.add_variable("y", lowBound=0)
problem += x + 2 * y
problem += x <= 5.1
problem += y <= 2.5
stats = problem.solve(solver)
if stats.status != pulp.LpSolveStatus.Optimal or not stats.has_solution:
    raise SystemExit(f"FAIL: patched COIN_CMD status was {stats.status}")
solution_x = x.value()
solution_y = y.value()
if solution_x is None or solution_y is None:
    raise SystemExit("FAIL: patched COIN_CMD returned no variable values")
if abs(solution_x - 5.0) > 1e-7 or abs(solution_y - 2.5) > 1e-7:
    raise SystemExit(
        f"FAIL: patched COIN_CMD solution was {solution_x}, {solution_y}"
    )

if not hasattr(pulp, "PULP_CBC_CMD"):
    raise SystemExit("FAIL: PULP_CBC_CMD compatibility alias is missing")
if not hasattr(pulp, "LpStatus"):
    raise SystemExit("FAIL: LpStatus compatibility mapping is missing")

linear = pulp.LpProblem("workbuddy_cylp_linear", pulp.LpMinimize)
z = linear.add_variable("z", lowBound=0, cat="Continuous")
linear += z
linear += z >= 3
linear_stats = linear.solve(pulp.COIN_CMD(msg=False))
if linear_stats.status != pulp.LpSolveStatus.Optimal or not linear_stats.has_solution:
    raise SystemExit(f"FAIL: default COIN_CMD status was {linear_stats.status}")
solution_z = z.value()
if solution_z is None or abs(solution_z - 3.0) > 1e-7:
    raise SystemExit(f"FAIL: default COIN_CMD solution was {solution_z}")

infeasible = pulp.LpProblem("workbuddy_cylp_infeasible", pulp.LpMinimize)
q = infeasible.add_variable("q", lowBound=0, cat="Continuous")
infeasible += q
infeasible += q >= 3
infeasible += q <= 1
infeasible_stats = infeasible.solve(pulp.COIN_CMD(msg=False))
if infeasible_stats.status != pulp.LpSolveStatus.Infeasible:
    raise SystemExit(f"FAIL: infeasible COIN_CMD status was {infeasible_stats.status}")
print("OK: PuLP COIN_CMD solves through CyLP CBC")
PY

log "Done patching PuLP COIN_CMD to use CyLP's CBC."
