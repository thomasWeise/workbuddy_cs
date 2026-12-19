#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Patching PuLP COIN_CMD to use CyLP's CBC."

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${PULP_COIN_PYTHON:-${VIRTUAL_ENV}/bin/python3}"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"
SITE="$("$PYTHON" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
COIN="${PULP_COIN_PATH:-$SITE/pulp/apis/coin.py}"
[ -f "$COIN" ] || fail "pulp/apis/coin.py not found at $COIN"

MARKER='WORKBUDDY_CYLP_CBC'
if grep -Fq "$MARKER" "$COIN"; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): PuLP CyLP CBC patch is already present."
  exit 0
fi

"$PYTHON" - "$COIN" <<'PY' || fail "could not patch PuLP COIN_CMD"
import pathlib
import sys


def replace_once(text, old, new, label):
    count = text.count(old)
    if count == 0:
        raise SystemExit(f"FAIL: {label}: exact anchor not found; upstream changed")
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    print(f"OK: {label}")
    return text.replace(old, new, 1)


path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")

old_doc = '''class COIN_CMD(LpSolver_CMD):
    """COIN-OR CBC invoked as a command-line executable.

    The default binary is resolved from the optional ``cbcbox`` package (install
    ``pulp[cbc]``) when present, otherwise from ``cbc`` / ``cbc.exe`` on ``PATH``.
    Pass ``path=`` to use a specific CBC binary.
    """
'''
new_doc = '''class COIN_CMD(LpSolver_CMD):
    """COIN-OR CBC supplied in-process by CyLP.

    The WorkBuddy image patches this solver to use the CBC library bundled with
    ``cylp``, so no ``cbcbox`` package, separate CBC executable, or ``pulp[cbc]``
    extra is needed.
    """
'''
text = replace_once(text, old_doc, new_doc, "COIN_CMD docstring")

text = replace_once(
    text,
    '''    def defaultPath(self):
        return _default_cbc_executable()
''',
    '''    def defaultPath(self):
        return "cylp-cbc"
''',
    "COIN_CMD defaultPath",
)

text = replace_once(
    text,
    '''    def available(self):
        """True if the solver is available"""
        return self.executable(self.path)
''',
    '''    def available(self):
        """True if the solver is available"""
        from cylp.cy import CyClpSimplex

        return CyClpSimplex is not None
''',
    "COIN_CMD available",
)

text = replace_once(
    text,
    '''        if kwargs.get("use_mps", True) and lp.sense == constants.LpMaximize:
            self.flipStatsSense(stats)
''',
    '''        if lp.sense == constants.LpMaximize:
            self.flipStatsSense(stats)
''',
    "COIN_CMD sense flip",
)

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

"$PYTHON" - <<'PY' || fail "PuLP CyLP CBC smoke test failed"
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
if abs(x.value() - 5.0) > 1e-7 or abs(y.value() - 2.5) > 1e-7:
    raise SystemExit(f"FAIL: patched COIN_CMD solution was {x.value()}, {y.value()}")
print("OK: PuLP COIN_CMD solves through CyLP CBC")
PY

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done patching PuLP COIN_CMD to use CyLP's CBC."
