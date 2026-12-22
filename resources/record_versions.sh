#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

# Default mode records the version report after running the checks.
# The --verify-only mode runs exactly the same functionality checks but does not
# write a report.
# It is used by the build-time and post-build verifiers.
case "${1:-report}" in
  report|--report) VERIFY_ONLY=0 ;;
  --verify-only) VERIFY_ONLY=1 ;;
  *)
    echo "usage: $0 [--report|--verify-only]" >&2
    exit 2
    ;;
esac

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now recording tool versions."

if [ "$(id -un)" != "user" ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: record_versions.sh must run as user 'user'." >&2
  exit 1
fi

export HOME="/home/user"
PYTHON="${VIRTUAL_ENV}/bin/python"
SITE_DIR="$("$PYTHON" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
JULIA="/home/user/.juliaup/bin/julia"
MCP_CONFIG="/home/user/.workbuddy/mcp.json"
OUT="/home/user/workbuddy_cs_versions.md"
TMP="${OUT}.tmp.$$"
trap 'rm -f "$TMP"' EXIT
: > "$TMP"

section() {
  printf '\n# %s\n\n' "$1" >> "$TMP"
}

subsection() {
  printf '\n## %s\n\n' "$1" >> "$TMP"
}

record_cmd() {
  local label="$1"
  local critical="$2"
  local cmd="$3"
  shift 3
  local path version
  if path="$(command -v "$cmd" 2>/dev/null)"; then
    version="$("$cmd" "$@" 2>&1 | sed -n '1p' | tr -d '\r' | sed -E 's/\x1B\[[0-9;]*[A-Za-z]//g' | cut -c1-240 || true)"
    if [ -z "$version" ]; then
      version="version unavailable"
    fi
    printf -- '- %s, %s, %s\n' "$label" "$version" "$path" >> "$TMP"
  else
    printf -- '- %s, not installed\n' "$label" >> "$TMP"
    if [ "$critical" = "yes" ]; then
      echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: missing critical tool '$label' ($cmd)." >&2
      exit 1
    fi
  fi
}

record_dpkg() {
  local label="$1"
  local pkg="$2"
  local version
  version="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null || true)"
  if [ -n "$version" ]; then
    printf -- '- %s, %s\n' "$label" "$version" >> "$TMP"
  else
    printf -- '- %s, not installed\n' "$label" >> "$TMP"
  fi
}

record_path() {
  local label="$1"
  local cmd="$2"
  local path
  if path="$(command -v "$cmd" 2>/dev/null)"; then
    printf -- '- %s, installed, %s\n' "$label" "$path" >> "$TMP"
  else
    printf -- '- %s, not installed\n' "$label" >> "$TMP"
  fi
}

record_file_path() {
  local label="$1"
  local path="$2"
  if [ -s "$path" ]; then
    printf -- '- %s, present, %s\n' "$label" "$path" >> "$TMP"
  else
    printf -- '- %s, not installed\n' "$label" >> "$TMP"
  fi
}

record_pypi() {
  local label="$1"
  local dist="$2"
  local version
  version="$("$PYTHON" -c 'import sys, importlib.metadata as m; print(m.version(sys.argv[1]))' "$dist" 2>/dev/null || true)"
  if [ -n "$version" ]; then
    printf -- '- %s, %s\n' "$label" "$version" >> "$TMP"
  else
    printf -- '- %s, not installed\n' "$label" >> "$TMP"
  fi
}

require_python_import() {
  local module="$1"
  if ! "$PYTHON" -c "import $module" >/dev/null 2>&1; then
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: cannot import Python module '$module'." >&2
    exit 1
  fi
}

require_nltk_data() {
  local resource="$1"
  if ! "$PYTHON" -c 'import nltk, sys; nltk.data.find(sys.argv[1])' "$resource" >/dev/null 2>&1; then
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: missing NLTK resource '$resource'." >&2
    exit 1
  fi
}

record_file() {
  local label="$1"
  local file="$2"
  local version
  if [ -r "$file" ]; then
    version="$(sed -n '1p' "$file" | tr -d '\r' || true)"
    if [ -z "$version" ]; then
      version="empty"
    fi
    printf -- '- %s, %s, %s\n' "$label" "$version" "$file" >> "$TMP"
  else
    printf -- '- %s, not installed\n' "$label" >> "$TMP"
  fi
}

record_git_commit() {
  local label="$1"
  local dir="$2"
  local commit
  if [ -d "$dir/.git" ]; then
    commit="$(git -C "$dir" rev-parse HEAD 2>/dev/null || true)"
    if [ -n "$commit" ]; then
      printf -- '- %s, %s, %s\n' "$label" "$commit" "$dir" >> "$TMP"
    else
      printf -- '- %s, commit unavailable, %s\n' "$label" "$dir" >> "$TMP"
    fi
  else
    printf -- '- %s, not installed\n' "$label" >> "$TMP"
  fi
}

record_workbuddy_skills() {
  local builtin_dir="/opt/WorkBuddy/resources/app.asar.unpacked/resources/plugins/workbuddy-builtin/skills"
  local user_dir="${HOME}/.workbuddy/skills"
  "$PYTHON" - "$builtin_dir" "$user_dir" <<'PY' >> "$TMP"
# ruff: noqa: RUF100
# flake8: noqa: E501, LN001, LN002, TRY003, D100, D103
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name
import json
import sys
from pathlib import Path

builtin_dir = Path(sys.argv[1])
user_dir = Path(sys.argv[2])


def read_version(directory: Path) -> str:
    meta = directory / "_meta.json"
    if meta.is_file():
        try:
            data = json.loads(meta.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            data = {}
        if isinstance(data, dict):
            value = data.get("version")
            if value not in (None, ""):
                return str(value)
    skill_md = directory / "SKILL.md"
    if skill_md.is_file():
        try:
            text = skill_md.read_text(encoding="utf-8")
        except OSError:
            return "not declared"
        for line in text.splitlines():
            if line.startswith("version:"):
                value = line.split(":", 1)[1].strip().strip("\"'")
                if value:
                    return value
    return "not declared"


def read_source(directory: Path) -> str:
    marker = directory / "_wb_installed_skill.json"
    if marker.is_file():
        try:
            data = json.loads(marker.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            data = {}
        if isinstance(data, dict) and data.get("source"):
            return str(data["source"])
    return "not recorded"


def emit(directory: Path, source: str, status: str) -> None:
    print(f"- {directory.name}, {read_version(directory)}, {status}, {source}, {directory}")


if builtin_dir.is_dir():
    for directory in sorted(
        p for p in builtin_dir.iterdir()
        if p.is_dir() and (p / "SKILL.md").is_file()
    ):
        emit(directory, "built-in", "installed")
else:
    print(f"- built-in skills, not installed, {builtin_dir}")

if user_dir.is_dir():
    for directory in sorted(p for p in user_dir.iterdir() if p.is_dir()):
        has_skill = (directory / "SKILL.md").is_file()
        has_marker = (directory / "_wb_installed_skill.json").is_file()
        if not has_skill and not has_marker:
            continue
        if has_skill and has_marker:
            status = "installed"
        elif has_skill:
            status = "installed (unmanaged)"
        else:
            status = "incomplete"
        emit(directory, read_source(directory), status)
else:
    print(f"- added skills, not installed, {user_dir}")
PY
}

# ---------------------------------------------------------------------------
# Functionality checks
# ---------------------------------------------------------------------------
require_python_import "numpy"
require_python_import "scipy"
require_python_import "statsmodels"
require_python_import "cvxpy"
require_python_import "cylp"
require_python_import "ortools"
require_python_import "pulp"

# PuLP 4.x removed the old LpProblem.add_var and no longer bundles CBC.
# The image patches COIN_CMD to use CBC from cylp, so verify the current
# formulation API and an actual COIN_CMD solve together.
"${PYTHON}" - <<'PY' || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: PuLP COIN_CMD and CyLP CBC verification failed." >&2; exit 1; }
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
import pulp

if not hasattr(pulp.LpProblem, "add_variable"):
    raise SystemExit("ERROR: pulp.LpProblem.add_variable is missing")
solver = pulp.COIN_CMD(msg=False)
if not solver.available():
    raise SystemExit("ERROR: PuLP COIN_CMD is not available")
problem = pulp.LpProblem("workbuddy_cs_smoke", pulp.LpMaximize)
x = problem.add_variable("x", lowBound=0, cat="Integer")
y = problem.add_variable("y", lowBound=0)
problem += x + 2 * y
problem += x <= 5.1
problem += y <= 2.5
stats = problem.solve(solver)
if stats.status != pulp.LpSolveStatus.Optimal or not stats.has_solution:
    raise SystemExit(f"ERROR: PuLP COIN_CMD status was {stats.status}")
x_value = x.value()
y_value = y.value()
if x_value is None or y_value is None:
    raise SystemExit("ERROR: PuLP COIN_CMD returned no variable values")
assert x_value is not None and y_value is not None
if abs(x_value - 5.0) > 1e-7 or abs(y_value - 2.5) > 1e-7:
    raise SystemExit(f"ERROR: PuLP COIN_CMD solution was {x_value}, {y_value}")
if not hasattr(pulp, "PULP_CBC_CMD"):
    raise SystemExit("ERROR: PULP_CBC_CMD compatibility alias is missing")
if not hasattr(pulp, "LpStatus"):
    raise SystemExit("ERROR: LpStatus compatibility mapping is missing")
linear = pulp.LpProblem("workbuddy_cs_linear", pulp.LpMinimize)
z = linear.add_variable("z", lowBound=0, cat="Continuous")
linear += z
linear += z >= 3
linear_stats = linear.solve(pulp.COIN_CMD(msg=False))
if linear_stats.status != pulp.LpSolveStatus.Optimal or not linear_stats.has_solution:
    raise SystemExit(f"ERROR: default COIN_CMD LP status was {linear_stats.status}")
solution_z = z.value()
if solution_z is None or abs(solution_z - 3.0) > 1e-7:
    raise SystemExit(f"ERROR: default COIN_CMD LP solution was {solution_z}")
print("OK: PuLP COIN_CMD solves through CyLP CBC")
PY

require_python_import "pyomo"
require_python_import "pyscipopt"
require_python_import "duckdb"
require_python_import "hydra"
require_python_import "omegaconf"
require_python_import "optuna"
require_python_import "pysat"
require_python_import "pysmt"
require_python_import "igraph"
require_python_import "graphviz"
require_python_import "networkx"
require_python_import "sympy"
require_python_import "einsteinpy"
require_python_import "flint"
require_python_import "z3"
require_python_import "cvc5"
require_python_import "cv2"
require_python_import "highspy"
require_python_import "stormpy"
require_python_import "sage.all"
require_python_import "spacy"
require_python_import "nltk"
require_python_import "mcp"
require_python_import "docx"
require_python_import "pptx"
require_python_import "mammoth"
require_python_import "pymupdf"
require_python_import "markdownify"
require_python_import "pingouin"
require_python_import "plotnine"
require_python_import "adjustText"
require_python_import "openpyxl"
require_python_import "bs4"
require_python_import "sense2vec"

"${PYTHON}" - <<'PY' || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: sense2vec cosine verification failed." >&2; exit 1; }
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
import math

import numpy as np
from sense2vec.util import cosine_similarity

score = cosine_similarity(np.array([1.0, 0.0, 0.0]), np.array([0.9, 0.1, 0.0]))
if not math.isclose(float(score), 0.9938837, rel_tol=1e-6):
    raise SystemExit(f"ERROR: sense2vec cosine similarity was {score!r}")
if cosine_similarity(np.zeros(3), np.ones(3)) != 0.0:
    raise SystemExit("ERROR: sense2vec zero-vector guard was not applied")
print("OK: sense2vec cosine similarity works")
PY

require_nltk_data "tokenizers/punkt_tab"
require_nltk_data "corpora/wordnet"
require_nltk_data "taggers/averaged_perceptron_tagger_eng"
require_nltk_data "chunkers/maxent_ne_chunker_tab"

if ! "$PYTHON" -c 'import spacy; spacy.load("en_core_web_sm")' >/dev/null 2>&1; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: spaCy model en_core_web_sm is missing." >&2
  exit 1
fi

# Hydra's decorated CLI must work, not just its Python API.
# This catches the Python 3.14 argparse incompatibility fixed by
# resources/fix_hydra.sh.
HYDRA_CLI_WORK="$(mktemp -d "${TMPDIR:-/tmp}/hydra_cli_check.XXXXXX")" \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: cannot create Hydra CLI check directory." >&2; exit 1; }
# Extend the existing TMP cleanup instead of replacing it.
# Hydra writes outputs/ relative to the current directory, so the CLI runs from
# this private scratch directory and the whole directory is removed on exit.
POPPLER_WORK=""
trap 'rm -f "$TMP"; [ -z "${HYDRA_CLI_WORK:-}" ] || rm -rf "$HYDRA_CLI_WORK"; [ -z "$POPPLER_WORK" ] || rm -rf "$POPPLER_WORK"' EXIT
cat > "$HYDRA_CLI_WORK/cli.py" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
"""Minimal Hydra CLI used by the build verifier."""
import hydra
from omegaconf import DictConfig


@hydra.main(version_base=None, config_path=None, config_name=None)
def main(cfg: DictConfig) -> None:
    """Print a deterministic marker derived from the Hydra config."""
    print("hydra-cli-ok", cfg.get("x", -1))


if __name__ == "__main__":
    main()
PY
(
  cd "$HYDRA_CLI_WORK" || exit 1

  if ! "$PYTHON" ./cli.py +x=42 > run.out 2>&1 \
     || ! grep -q 'hydra-cli-ok 42' run.out; then
    cat run.out >&2
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: Hydra CLI override smoke test failed." >&2
    exit 1
  fi
  if ! "$PYTHON" ./cli.py --help > help.out 2>&1; then
    cat help.out >&2
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: Hydra CLI --help smoke test failed." >&2
    exit 1
  fi
)

# The neutral launchers must be first on PATH for qpdf and Ghostscript.
# Their canonical /usr/bin paths are subject to a sandbox executable rule.
for cmd in qpdf gs; do
  launcher="${HOME}/.local/bin/${cmd}"
  if [ "$(command -v "$cmd" 2>/dev/null || true)" != "$launcher" ]; then
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: '$cmd' does not resolve to '$launcher'." >&2
    exit 1
  fi
  [ -x "$launcher" ] \
    || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: launcher '$launcher' is missing." >&2; exit 1; }
  grep -Fq 'fix_sandbox_tools.sh: neutral launcher' "$launcher" \
    || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: launcher '$launcher' has no sandbox marker." >&2; exit 1; }
done

# poppler-utils must be installed and able to render/extract a real PDF.
for cmd in pdftoppm pdftotext pdfinfo gs; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: critical command '$cmd' is missing." >&2
    exit 1
  fi
done
POPPLER_WORK="$(mktemp -d "${TMPDIR:-/tmp}/poppler_check.XXXXXX")" \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: cannot create poppler check directory." >&2; exit 1; }
printf '%%!PS\n/Helvetica findfont 24 scalefont setfont\n72 700 moveto (poppler-ok) show\nshowpage\n' \
  > "$POPPLER_WORK/smoke.ps"
gs -q -dNOPAUSE -dBATCH -sDEVICE=pdfwrite -sOutputFile="$POPPLER_WORK/smoke.pdf" \
  "$POPPLER_WORK/smoke.ps" >/dev/null 2>&1 \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: could not create poppler test PDF." >&2; exit 1; }
pdftoppm -f 1 -l 1 -r 20 -png -singlefile "$POPPLER_WORK/smoke.pdf" \
  "$POPPLER_WORK/page" >/dev/null 2>&1 \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: pdftoppm could not render a PDF page." >&2; exit 1; }
[ -s "$POPPLER_WORK/page.png" ] \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: pdftoppm produced an empty image." >&2; exit 1; }
pdftotext "$POPPLER_WORK/smoke.pdf" "$POPPLER_WORK/page.txt" >/dev/null 2>&1 \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: pdftotext could not extract PDF text." >&2; exit 1; }
grep -q 'poppler-ok' "$POPPLER_WORK/page.txt" \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: pdftotext output is missing the test text." >&2; exit 1; }

# Python compatibility shims and OpenCV 5 ONNX models.
"$PYTHON" - <<'PY' || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: Python compatibility shim check failed." >&2; exit 1; }
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
import mpfi
import passagemath

product = mpfi.Interval(1.0, 2.0) * mpfi.Interval(-1.0, 3.0)
assert product.low <= -2.0 and product.high >= 6.0, product
assert passagemath.ZZ(2) + passagemath.ZZ(3) == 5
print("OK: mpfi and passagemath shims")
PY
MODEL_DIR="${HOME}/.local/share/opencv-mcp-models"
for model in yolov3-10.onnx face_detection_yunet_2023mar.onnx coco.names; do
  if [ ! -s "$MODEL_DIR/$model" ]; then
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: missing OpenCV DNN model '$model'." >&2
    exit 1
  fi
done

for cmd in python3 cvc5 prism storm lean julia java javac mvn rustc cargo gcc g++ clang cmake make \
           fd hyperfine shfmt parallel just valgrind octave octave-cli; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: critical command '$cmd' is missing." >&2
    exit 1
  fi
done

if [ ! -x /usr/bin/time ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: GNU time '/usr/bin/time' is missing." >&2
  exit 1
fi
/usr/bin/time --version >/dev/null 2>&1 \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: GNU time --version failed." >&2; exit 1; }

"${PYTHON}" - "$SITE_DIR" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
"""Assert that installed build patches are present."""
import sys
from pathlib import Path

site = Path(sys.argv[1])


def check(path, needle, label):
    """Assert that one patch needle is present in one installed file."""
    target = site / path
    if not target.is_file():
        raise SystemExit(f"ERROR: {label}: patched file missing at {target}")
    if needle not in target.read_text(encoding="utf-8"):
        raise SystemExit(f"ERROR: {label}: build patch missing from {target}")


check(
    "server.py",
    "for i, base_scalar in enumerate(cs.base_scalars()):",
    "SymPy MCP coordinate binding patch",
)
check(
    "server.py",
    'quantity_simplify(expr, across_dimensions=True, unit_system="SI")',
    "SymPy MCP unit simplification patch",
)
check(
    "server.py",
    "for name, unit in units_dict.items():",
    "SymPy MCP full unit registry patch",
)
check(
    "sagemath_mcp/tools/algebra.py",
    "hasattr(_v, 'is_integer')",
    "SageMath MCP exact-integer patch",
)
check(
    "sagemath_mcp/tools/algebra.py",
    "str(_v) if _v in QQ",
    "SageMath MCP exact-rational patch",
)
check(
    "skills/interpreting-errors.md",
    "# Interpreting errors",
    "Papers MCP offline skill interpreting-errors",
)
check(
    "skills/setup.md",
    "# Research Papers MCP",
    "Papers MCP offline skill setup",
)
check(
    "latex_server/src/mcp_latex_server/quality.py",
    "[latexindent, path.name]",
    "LaTeX MCP format_latex stdout patch",
)
check(
    "sagemath_mcp/tools/core.py",
    "_expr.simplify_full()",
    "SageMath MCP full-simplification patch",
)
check(
    "sagemath_mcp/tools/core.py",
    "_expr.is_integer()",
    "SageMath MCP exact numeric scalar patch",
)
check(
    "sagemath_mcp/tools/plotting.py",
    "int(_d) if _d.is_integer()",
    "SageMath MCP exact distance patch",
)
check(
    "sagemath_mcp/tools/plotting.py",
    "_dest.write_bytes(data)",
    "SageMath MCP plot output-path patch",
)
for name in ("article_template.tex", "report_template.tex", "beamer_template.tex"):
    check(
        f"latex_server/src/mcp_latex_server/resources/templates/{name}",
        "{{title}}",
        f"LaTeX built-in template patch ({name})",
    )
check(
    "lean_mcp/server.py",
    "[COMPILER_FEEDBACK]",
    "Lean MCP English output patch",
)
check(
    "lean_mcp/server.py",
    "[SYSTEM_ERROR]",
    "Lean MCP English system-error patch",
)
check(
    "jupymcp/main.py",
    "fix_jupyter_mcp.sh: execute is pure evaluation by default",
    "Jupyter MCP pure-evaluation execute patch",
)
check(
    "jupymcp/main.py",
    "fix_jupyter_mcp.sh: create_notebook returns confirmation",
    "Jupyter MCP create confirmation patch",
)
check(
    "z3smt_mcp/server.py",
    "fix_z3smt_mcp.sh: render Not(a<=b) as a>b",
    "Z3SMT MCP comparison rendering patch",
)
check(
    "pulp/apis/coin.py",
    "WORKBUDDY_CYLP_CBC_V2",
    "PuLP CyLP CBC v2 status patch",
)
check(
    "pulp/__init__.py",
    "WORKBUDDY_PULP_COMPAT",
    "PuLP 4.x compatibility aliases",
)
check(
    "sense2vec/util.py",
    "WORKBUDDY_SENSE2VEC_COSINE_FIX",
    "sense2vec cosine guard patch",
)
check(
    "maven_decoder_mcp/maven_decoder_server.py",
    "WORKBUDDY_MAVEN_DECODER_FIX",
    "Maven decoder artifact and method patch",
)
check(
    "papers_mcp/server.py",
    "WORKBUDDY_PAPERS_RESULT_CAP",
    "Papers MCP result cap patch",
)
print("OK: MCP result and output patches present")
PY

"${PYTHON}" - <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
"""Assert that sheetagent, skill extras, and Scholar MCP prerequisites are present."""
import os
from pathlib import Path

home = Path(os.environ["HOME"])
marker = "WORKBUDDY_SHEETAGENT_DEDUPE"
default_active = (
    "/opt/WorkBuddy/resources/app.asar.unpacked/resources/plugins/"
    "workbuddy-builtin/builtin-plugins/workbuddy-sheetagent/mcp/server.mjs"
)
active = Path(os.environ.get("SHEETAGENT_ACTIVE_SERVER", default_active))
cache_root = Path(
    os.environ.get(
        "SHEETAGENT_CACHE_ROOT",
        str(home / ".workbuddy/plugins/cache/workbuddy-builtin/workbuddy-sheetagent"),
    )
)
copies = [active]
if cache_root.is_dir():
    copies.extend(sorted(cache_root.glob("*/server.mjs")))
    copies.extend(sorted(cache_root.glob("*/mcp/server.mjs")))
if not copies:
    raise SystemExit("ERROR: no sheetagent server.mjs copy found")
for copy in copies:
    if not copy.is_file() or marker not in copy.read_text(encoding="utf-8"):
        raise SystemExit(f"ERROR: sheetagent dedupe patch missing from {copy}")

required = [
    home / ".workbuddy/skills/nature-figure/scripts/auto_figure.py",
    home / ".workbuddy/skills/scholar-workflow/references/search-strategies.md",
    home / ".workbuddy/skills/scholar-workflow/references/ima-workflow.md",
    home / "monad_scholarkit/mcp/scholar.py",
    home / "monad_scholarkit/mcp/scholar_mcp.py",
]
for path in required:
    if not path.is_file():
        raise SystemExit(f"ERROR: required skill prerequisite missing at {path}")
print("OK: sheetagent dedupe, skill extras, and Scholar MCP prerequisites present")
PY

"${PYTHON}" - <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
"""Assert that SymPy and SageMath tool registries satisfy their contracts."""
# flake8: noqa

import asyncio

import sagemath_mcp.server as sage
import server as sympy_server  # type: ignore[import-untyped]

# pylint: disable=protected-access

sage_only = {
    "expand_expression",
    "factor_expression",
    "find_root",
    "plot_expression",
    "plot_multi_expression",
    "plot3d_expression",
    "polynomial_ring_operation",
    "statistics_summary",
    "symbolic_sum",
    "verify_claim",
    "vector_calculus_operation",
    "solve_equation",
    "solve_ode",
}
sympy_required = {
    "intro",
    "introduce_expression",
    "solve_algebraically",
    "dsolve_ode",
    "simplify_expression",
    "calculate_curl",
    "quantity_simplify_units",
    "limit_expression",
    "series_expansion",
}
sympy_actual = {tool.name for tool in sympy_server.mcp._tool_manager.list_tools()}
sage_actual = {tool.name for tool in asyncio.run(sage.mcp.list_tools())}
if not sympy_required <= sympy_actual:
    missing = sorted(sympy_required - sympy_actual)
    raise SystemExit(f"FAIL: SymPy tool registry drifted: {missing}")
if not sage_only <= sage_actual:
    missing = sorted(sage_only - sage_actual)
    raise SystemExit(f"FAIL: SageMath tool registry drifted: {missing}")
overlap = sorted(sage_only & sympy_actual)
if overlap:
    raise SystemExit(f"FAIL: SageMath tools leaked into SymPy registry: {overlap}")
sympy_server.intro("x", [], [])
limit_key = sympy_server.limit_expression(
    sympy_server.introduce_expression("sin(x)/x"), "x", "0"
)
if str(sympy_server.expressions[limit_key]) != "1":
    raise SystemExit("FAIL: SymPy limit_expression returned the wrong result")
series_key = sympy_server.series_expansion(
    sympy_server.introduce_expression("exp(x)"), "x", "0", 4
)
if str(sympy_server.expressions[series_key]) != "1 + x + x**2/2 + x**3/6 + O(x**4)":
    raise SystemExit("FAIL: SymPy series_expansion returned the wrong result")
print("OK: SymPy and SageMath tool-name and result contracts hold")
PY

if [ ! -x /usr/local/bin/cvc5 ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: source-built cvc5 CLI '/usr/local/bin/cvc5' is missing." >&2
  exit 1
fi

for cmd in cvc5 gimp; do
  launcher="${HOME}/.local/bin/${cmd}"
  [ "$(command -v "$cmd" 2>/dev/null || true)" = "$launcher" ] \
    || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: '$cmd' does not resolve to '$launcher'." >&2; exit 1; }
  grep -Fq 'fix_research_cli.sh: neutral launcher' "$launcher" \
    || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: '$launcher' is missing its marker." >&2; exit 1; }
done

RESEARCH_SMOKE="$(mktemp)"
printf '(set-logic QF_LIA)\n(declare-const x Int)\n(assert (> x 5))\n(check-sat)\n(get-value (x))\n' \
  | cvc5 > "$RESEARCH_SMOKE" 2>&1 || true
grep -Fq 'sat' "$RESEARCH_SMOKE" \
  || { cat "$RESEARCH_SMOKE" >&2; rm -f "$RESEARCH_SMOKE"; exit 1; }
grep -Eq '\(\(x [0-9]+\)\)' "$RESEARCH_SMOKE" \
  || { cat "$RESEARCH_SMOKE" >&2; rm -f "$RESEARCH_SMOKE"; exit 1; }
if grep -Fq 'cannot get value' "$RESEARCH_SMOKE"; then
  cat "$RESEARCH_SMOKE" >&2
  rm -f "$RESEARCH_SMOKE"
  exit 1
fi

# GIMP 3 batch mode is smoke tested through Python-Fu.
# Older GIMP releases keep the Script-Fu batch contract.
rc=0
if gimp --version 2>/dev/null | grep -Eq 'version[[:space:]]+3\.'; then
  timeout 90 gimp -i --quit -b 'print("WB-GIMP-BATCH-OK")' \
    > "$RESEARCH_SMOKE" 2>&1 || rc=$?
  grep -Fq 'WB-GIMP-BATCH-OK' "$RESEARCH_SMOKE" \
    || { cat "$RESEARCH_SMOKE" >&2; rm -f "$RESEARCH_SMOKE"; exit 1; }
else
  rc=0
  timeout 90 gimp -i -b '(begin (display "WB-GIMP-BATCH-OK") (newline))' \
    -b '(gimp-quit 0)' > "$RESEARCH_SMOKE" 2>&1 || rc=$?
  if [ "$rc" -ne 0 ]; then
    cat "$RESEARCH_SMOKE" >&2
    rm -f "$RESEARCH_SMOKE"
    exit 1
  fi
  grep -Fq 'WB-GIMP-BATCH-OK' "$RESEARCH_SMOKE" \
    || { cat "$RESEARCH_SMOKE" >&2; rm -f "$RESEARCH_SMOKE"; exit 1; }
fi
if grep -Fq 'No batch interpreter specified' "$RESEARCH_SMOKE"; then
  cat "$RESEARCH_SMOKE" >&2
  rm -f "$RESEARCH_SMOKE"
  exit 1
fi
rm -f "$RESEARCH_SMOKE"

if [ "$VERIFY_ONLY" -eq 1 ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): OK: all workbuddy_cs functionality checks passed."
  exit 0
fi

# ---------------------------------------------------------------------------
# System
# ---------------------------------------------------------------------------
section "System"
PRETTY_NAME="unknown"
if [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  PRETTY_NAME="$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-unknown}")"
fi
printf -- '- Linux distribution, %s, /etc/os-release\n' "$PRETTY_NAME" >> "$TMP"
record_cmd "shell" no bash --version
record_cmd "coreutils" no /usr/bin/env --version
record_cmd "GNU time" no /usr/bin/time --version
record_cmd "wget" no wget --version
record_cmd "curl" no curl --version
record_cmd "git" no git --version
record_cmd "Node.js" no node --version
record_cmd "npm" no npm --version
record_cmd "ripgrep" no rg --version
record_cmd "fd" no fd --version
record_cmd "hyperfine" no hyperfine --version
record_cmd "shfmt" no shfmt --version
record_cmd "GNU parallel" no parallel --version
record_cmd "just" no just --version
record_cmd "Valgrind" no valgrind --version
record_cmd "bubblewrap" no bwrap --version
record_cmd "tar" no tar --version
record_cmd "xz" no xz --version
record_cmd "gzip" no gzip --version
record_cmd "gettext/envsubst" no envsubst --version
record_cmd "Pandoc" no pandoc --version
record_cmd "ShellCheck" no shellcheck --version
record_cmd "pkg-config" no pkg-config --version
record_cmd "ghostscript" no gs --version
record_cmd "gnuplot" no gnuplot --version
record_cmd "GNU Octave" yes octave-cli --version
record_dpkg "octave-common" "octave-common"
record_cmd "qpdf" no qpdf --version
record_cmd "Poppler pdftoppm" no pdftoppm -v
record_cmd "Poppler pdftotext" no pdftotext -v
record_cmd "Poppler pdfinfo" no pdfinfo -v
record_dpkg "poppler-utils" "poppler-utils"

# ---------------------------------------------------------------------------
# Python
# ---------------------------------------------------------------------------
section "Python"
subsection "Interpreter and Environment"
record_cmd "Python interpreter" yes "$PYTHON" --version
record_cmd "pip" no "$PYTHON" -m pip --version
record_pypi "setuptools" "setuptools"
record_pypi "wheel" "wheel"
record_pypi "virtualenv" "virtualenv"
record_pypi "psutil" "psutil"

subsection "Scientific Computing and Data"
record_pypi "NumPy" "numpy"
record_pypi "Numba" "numba"
record_pypi "mpmath" "mpmath"
record_pypi "SciPy" "scipy"
record_pypi "statsmodels" "statsmodels"
record_pypi "CVXPY" "cvxpy"
record_pypi "CyLP" "cylp"
record_pypi "OR-Tools" "ortools"
record_pypi "PuLP" "pulp"
record_pypi "Pyomo" "pyomo"
record_pypi "PySCIPOpt" "pyscipopt"
record_pypi "PySAT" "python-sat"
record_pypi "PySMT" "pysmt"
record_pypi "python-igraph" "python-igraph"
record_pypi "Graphviz (Python)" "graphviz"
record_pypi "NetworkX" "networkx"
record_pypi "scikit-learn" "scikit-learn"
record_pypi "scikit-image" "scikit-image"
record_pypi "XGBoost" "xgboost"
record_pypi "TensorFlow CPU" "tensorflow-cpu"
record_pypi "CMA-ES" "cmaes"
record_pypi "pandas" "pandas"
record_pypi "openpyxl" "openpyxl"
record_pypi "Beautiful Soup" "beautifulsoup4"
record_pypi "odfpy" "odfpy"
record_pypi "polars" "polars"
record_pypi "DuckDB" "duckdb"
record_cmd "DuckDB CLI" no duckdb --version
record_cmd "passagemath CLI" no passagemath --version
record_pypi "Hydra" "hydra-core"
record_pypi "OmegaConf" "omegaconf"
record_pypi "Optuna" "optuna"
record_pypi "matplotlib" "matplotlib"
record_pypi "seaborn" "seaborn"

subsection "Verification, SMT, and Algebra"
record_pypi "Z3 Python" "z3-solver"
record_pypi "cvc5 Python" "cvc5"
record_pypi "stormpy" "stormpy"
record_pypi "SymPy" "sympy"
record_pypi "python-flint" "python-flint"
record_pypi "SageMath runtime (passagemath-standard)" "passagemath-standard"
record_cmd "SageMath command" no sage --version
record_pypi "HiGHS Python" "highspy"
record_dpkg "libflint-dev" "libflint-dev"
record_dpkg "libmpfi-dev" "libmpfi-dev"
record_dpkg "libgmp-dev" "libgmp-dev"
record_dpkg "libmpfr-dev" "libmpfr-dev"
record_dpkg "libglpk-dev" "libglpk-dev"
record_dpkg "libhighs-dev" "libhighs-dev"
record_dpkg "libz3-dev" "libz3-dev"

subsection "Natural Language Processing"
record_pypi "spaCy" "spacy"
record_pypi "NLTK" "nltk"
record_pypi "sense2vec" "sense2vec"
"$PYTHON" - <<'PY' >> "$TMP" 2>/dev/null || true
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
import spacy
import spacy.util

model = spacy.load("en_core_web_sm")
version = model.meta.get("version", "unknown")
location = spacy.util.get_package_path("en_core_web_sm")
print(f"- spaCy model en_core_web_sm, {version}, {location}")
PY
printf -- '- NLTK data, present, /home/user/nltk_data\n' >> "$TMP"

subsection "Documentation"
record_pypi "Sphinx" "sphinx"
record_pypi "sphinx-autodoc-typehints" "sphinx-autodoc-typehints"
record_pypi "myst-parser" "myst-parser"
record_pypi "Markdown" "markdown"
record_pypi "minify_html" "minify_html"
record_pypi "Pygments" "pygments"

subsection "WorkBuddy Skill Dependencies"
record_pypi "python-docx" "python-docx"
record_pypi "python-pptx" "python-pptx"
record_pypi "mammoth" "mammoth"
record_pypi "PyMuPDF" "pymupdf"
record_pypi "markdownify" "markdownify"
record_pypi "Pingouin" "pingouin"
record_pypi "plotnine" "plotnine"
record_pypi "adjustText" "adjustText"

subsection "Software Development"
for pkg in ruff mypy pylint bandit flake8 coverage pytest sphinx twine; do
  record_pypi "$pkg" "$pkg"
done

subsection "Complete pip freeze"
"$PYTHON" -m pip freeze --all 2>/dev/null \
  | sed -e 's|^sympy-mcp @ file:///tmp/sympy-mcp$|sympy-mcp, local source removed after build|' \
        -e 's/^[-]e /editable: /' -e 's/==/, /' -e 's/^/- /' >> "$TMP" || true

# ---------------------------------------------------------------------------
# WorkBuddy Skills
# ---------------------------------------------------------------------------
section "WorkBuddy Skills"
record_workbuddy_skills
record_file_path "Nature figure auto-figure helper" "${HOME}/.workbuddy/skills/nature-figure/scripts/auto_figure.py"
record_file_path "Scholar MCP launcher" "${HOME}/monad_scholarkit/mcp/scholar.py"
record_file_path "Scholar MCP server" "${HOME}/monad_scholarkit/mcp/scholar_mcp.py"

# ---------------------------------------------------------------------------
# MCP Servers
# ---------------------------------------------------------------------------
section "MCP Servers"
record_pypi "MCP SDK" "mcp"
record_pypi "lean-mcp" "lean-mcp"
record_pypi "clangd-mcp" "clangd-mcp"
record_pypi "jvm-mcp-server" "jvm-mcp-server"
record_pypi "maven-decoder-mcp" "maven-decoder-mcp"
record_pypi "mcp-server-git" "mcp-server-git"
record_pypi "mcp-latex-server" "mcp-latex-server"
record_pypi "z3smt-mcp" "z3smt-mcp"
record_pypi "sagemath-mcp" "sagemath-mcp"
record_pypi "sympy-mcp" "sympy-mcp"
record_pypi "opencv-mcp-server" "opencv-mcp-server"
record_pypi "FastMCP" "fastmcp"
record_pypi "jupymcp" "jupymcp"
record_git_commit "julia-mcp" "/home/user/.local/share/julia-mcp"
record_file_path "FastMCP compatibility launcher" "/home/user/mcp_fastmcp_compat_launcher.py"
record_file_path "MPFI Python compatibility binding" "${SITE_DIR}/mpfi.py"
record_file_path "passagemath import alias" "${SITE_DIR}/passagemath.py"
record_file_path "OpenCV 5 DNN compatibility module" "${SITE_DIR}/opencv_mcp_server/cv5_dnn_compat.py"
record_file_path "YOLOv3 ONNX DNN model" "${HOME}/.local/share/opencv-mcp-models/yolov3-10.onnx"
record_file_path "YuNet ONNX face model" "${HOME}/.local/share/opencv-mcp-models/face_detection_yunet_2023mar.onnx"
record_file_path "Papers offline skill interpreting-errors" "${SITE_DIR}/skills/interpreting-errors.md"
record_file_path "Papers offline skill setup" "${SITE_DIR}/skills/setup.md"
record_file_path "Julia MCP session-deletion patch" "/home/user/.local/share/julia-mcp/server.py"
"$PYTHON" - "$MCP_CONFIG" >> "$TMP" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
"""List configured MCP servers for the version report."""
import json
import sys

try:
    with open(sys.argv[1], encoding="utf-8") as handle:
        config = json.load(handle)
except (OSError, ValueError) as exc:  # pragma: no cover - build-time diagnostic
    print("- MCP configuration, unreadable (" + str(exc) + ")")
else:
    for name, entry in sorted(config.get("mcpServers", {}).items()):
        state = "disabled" if entry.get("disabled", False) else "enabled"
        command = entry.get("command", "")
        print("- " + name + ", " + state + ", " + command)
PY

# ---------------------------------------------------------------------------
# Lean
# ---------------------------------------------------------------------------
section "Lean"
record_cmd "Lean" yes lean --version
record_cmd "Lake" yes lake --version
record_cmd "elan" no elan --version
record_git_commit "mathlib4" "/home/user/mathlib4"
record_file "mathlib4 lean-toolchain" "/home/user/mathlib4/lean-toolchain"

# ---------------------------------------------------------------------------
# Julia
# ---------------------------------------------------------------------------
section "Julia"
record_cmd "Julia" yes "$JULIA" --version
record_cmd "juliaup" no /home/user/.juliaup/bin/juliaup --version
"$JULIA" --startup-file=no -e 'using Pkg; Pkg.status()' 2>/dev/null \
  | sed -n 's/^  \[[^]]*\] \([^ ]*\) \(v[^ ]*\).*$/- \1, \2/p' >> "$TMP" || true
printf -- '- Julia depot, present, /home/user/.julia\n' >> "$TMP"

# ---------------------------------------------------------------------------
# Java
# ---------------------------------------------------------------------------
section "Java"
record_cmd "Java runtime" yes java -version
record_cmd "Java compiler" yes javac -version
record_cmd "Apache Maven" yes mvn -version
record_file_path "Maven settings" "/home/user/.m2/settings.xml"
[ -d /home/user/.m2/repository ] \
  || { echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: Maven local repository is missing." >&2; exit 1; }
printf -- '- Maven local repository, present, /home/user/.m2/repository\n' >> "$TMP"
record_dpkg "OpenJDK headless" "default-jdk-headless"

# ---------------------------------------------------------------------------
# Rust
# ---------------------------------------------------------------------------
section "Rust"
record_cmd "rustc" yes rustc --version
record_cmd "cargo" yes cargo --version
record_cmd "rustup" no rustup --version
record_file_path "Cargo mirror configuration" "/home/user/.cargo/config.toml"

# ---------------------------------------------------------------------------
# C and C++
# ---------------------------------------------------------------------------
section "C and C++"
record_cmd "GCC" yes gcc --version
record_cmd "G++" yes g++ --version
record_cmd "Clang" yes clang --version
record_cmd "clangd" no clangd --version
record_cmd "clang-format" no clang-format --version
record_cmd "clang-tidy" no clang-tidy --version
record_cmd "cppcheck" no cppcheck --version
record_cmd "cpplint" no cpplint --version
record_cmd "uncrustify" no uncrustify --version
record_cmd "CMake" yes cmake --version
record_cmd "make" yes make --version
record_cmd "GNU ar" no ar --version
record_cmd "Autoconf" no autoconf --version
record_cmd "Automake" no automake --version
record_cmd "Libtool driver" yes libtool --version
record_dpkg "libtool (libtoolize)" "libtool"
record_dpkg "libtool-bin (driver)" "libtool-bin"
record_dpkg "build-essential" "build-essential"
record_dpkg "libboost-dev" "libboost-dev"
record_dpkg "libopencv-dev" "libopencv-dev"
record_dpkg "libssl-dev" "libssl-dev"
record_dpkg "libarchive-dev" "libarchive-dev"

# ---------------------------------------------------------------------------
# Probabilistic Model Checking
# ---------------------------------------------------------------------------
section "Probabilistic Model Checking"
record_cmd "PRISM" yes prism -version
record_cmd "Storm" yes storm --version
record_pypi "stormpy" "stormpy"

# ---------------------------------------------------------------------------
# SMT and Optimization
# ---------------------------------------------------------------------------
section "SMT and Optimization"
record_cmd "Z3" no z3 -version
record_cmd "cvc5" no cvc5 --version
record_file_path "cvc5 neutral launcher" "${HOME}/.local/bin/cvc5"

record_git_commit "cvc5 source" "/opt/cvc5"

CVC5_CONFIG="$(find /usr/local -type f -name cvc5Config.cmake -print -quit 2>/dev/null || true)"
if [ -n "$CVC5_CONFIG" ]; then
  printf -- '- cvc5 CMake config, present, %s\n' "$CVC5_CONFIG" >> "$TMP"
else
  printf -- '- cvc5 CMake config, not installed\n' >> "$TMP"
fi

record_cmd "HiGHS" no highs --version
record_cmd "GLPK" no glpsol --version
record_path "QEPCAD" "qepcad"
record_path "QEPCAD batch driver" "qepcad-batch"
record_dpkg "qepcad" "qepcad"
record_dpkg "libz3-dev" "libz3-dev"

# ---------------------------------------------------------------------------
# Documents, Graphics, and OCR
# ---------------------------------------------------------------------------
section "Documents, Graphics, and OCR"
record_cmd "TeX" no tex --version
record_cmd "pdfLaTeX" no pdflatex --version
record_cmd "Biber" no biber --version

LO_SMOKE="$(mktemp -d)"
printf '%s\n' '<html><body><p>smoke</p></body></html>' > "$LO_SMOKE/in.html"
if ! libreoffice \
      -env:UserInstallation="file://$LO_SMOKE/profile" \
      --headless --convert-to pdf --outdir "$LO_SMOKE" "$LO_SMOKE/in.html" \
      >/dev/null 2>&1 || [ ! -s "$LO_SMOKE/in.pdf" ]; then
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): ERROR: LibreOffice headless conversion failed." >&2
  exit 1
fi
rm -rf "$LO_SMOKE"

record_cmd "LibreOffice" no libreoffice --version
record_cmd "Inkscape" no inkscape --version
record_cmd "GIMP" no gimp --version
record_file_path "GIMP neutral launcher" "${HOME}/.local/bin/gimp"
record_file_path "GIMP Script-Fu compatibility prelude" "${HOME}/.local/libexec/wb-research-cli/scriptfu-compat.scm"
record_cmd "ImageMagick" no magick --version
record_cmd "ImageMagick convert" no convert --version
record_cmd "Tesseract" no tesseract --version
record_cmd "OCRmyPDF" no ocrmypdf --version
record_cmd "QPDF" no qpdf --version
record_dpkg "texlive-full" "texlive-full"
record_dpkg "tesseract-ocr" "tesseract-ocr"
record_dpkg "imagemagick" "imagemagick"
record_dpkg "gimp" "gimp"

mv "$TMP" "$OUT"
chmod 0644 "$OUT"
trap - EXIT

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Wrote '$OUT'."
