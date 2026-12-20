#!/usr/bin/env bash
# Fail-visible patches for sagemath-mcp result serialization.
# Documentation links are serialized as JSON text.
# Integral Sage values stay Python integers.
# Exact rational values stay strings instead of becoming inexact floats.
# Symbolic simplification uses Sage's full simplifier.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

TARGET="$VENV_SITE/sagemath_mcp/tools/session.py"
ALGEBRA_TARGET="$VENV_SITE/sagemath_mcp/tools/algebra.py"
CORE_TARGET="$VENV_SITE/sagemath_mcp/tools/core.py"
PLOTTING_TARGET="$VENV_SITE/sagemath_mcp/tools/plotting.py"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching sagemath-mcp docs, exact scalars, simplification, and plots."

[ -f "$TARGET" ] || fail "sagemath_mcp/tools/session.py not found at $TARGET"
[ -f "$ALGEBRA_TARGET" ] || fail "sagemath_mcp/tools/algebra.py not found at $ALGEBRA_TARGET"
[ -f "$CORE_TARGET" ] || fail "sagemath_mcp/tools/core.py not found at $CORE_TARGET"
[ -f "$PLOTTING_TARGET" ] || fail "sagemath_mcp/tools/plotting.py not found at $PLOTTING_TARGET"

"${VIRTUAL_ENV}/bin/python3" - "$TARGET" "$ALGEBRA_TARGET" "$CORE_TARGET" "$PLOTTING_TARGET" <<'PY'
"""Patch sagemath-mcp sources with exact, fail-fast anchors."""

import pathlib
import sys

session_path = pathlib.Path(sys.argv[1])
algebra_path = pathlib.Path(sys.argv[2])
core_path = pathlib.Path(sys.argv[3])
plotting_path = pathlib.Path(sys.argv[4])

RAW_DOC_RESOURCE = r"""@mcp.resource("resource://sagemath/docs/{scope}")
async def documentation_resource(scope: str, ctx: Context | None = None) -> list[DocumentationLink]:
    del ctx
    if scope == "all":
        return DOC_LINKS
    return [link for link in DOC_LINKS if link.slug == scope]"""
PATCHED_DOC_RESOURCE = r"""@mcp.resource("resource://sagemath/docs/{scope}")
async def documentation_resource(scope: str, ctx: Context | None = None) -> str:
    del ctx
    links = DOC_LINKS if scope == "all" else [
        link for link in DOC_LINKS if link.slug == scope
    ]
    return "\n".join(link.model_dump_json() for link in links)"""

RAW_SCALAR = (
    '"(lambda _v: int(_v) if (_v in ZZ and abs(_v) > 9007199254740991) "\n'
    '    "else (float(_v) if _v in RR else str(_v)))"'
)
EXACT_INT_SCALAR = (
    "\"(lambda _v: int(_v) if (hasattr(_v, 'is_integer') and _v.is_integer()) \"\n"
    '    "else (float(_v) if _v in RR else str(_v)))"'
)
EXACT_RATIONAL_SCALAR = (
    "\"(lambda _v: int(_v) if (hasattr(_v, 'is_integer') and _v.is_integer()) \"\n"
    '    "else (str(_v) if _v in QQ else (float(_v) if _v in RR else str(_v))))"'
)

EXACT_NUMERIC_OLD = """        if hasattr(_expr, 'n'):
            try:
                _numeric = float(_expr.n())
            except (TypeError, ValueError):
                _numeric = None
        else:
            try:
                _numeric = float(_expr)
            except (TypeError, ValueError):
                _numeric = None
"""
EXACT_NUMERIC_NEW = """        # fix_sagemath_mcp.sh: integral Sage values must stay Python ints.
        if hasattr(_expr, 'is_integer') and _expr.is_integer():
            _numeric = int(_expr)
        elif hasattr(_expr, 'n'):
            try:
                _numeric = float(_expr.n())
            except (TypeError, ValueError):
                _numeric = None
        else:
            try:
                _numeric = float(_expr)
            except (TypeError, ValueError):
                _numeric = None
"""
EXACT_DISTANCE_OLD = """            f"float(sqrt(sum((a-b)**2 for a, b in "
            f"zip({encode_literal(points[0])}, "
            f"{encode_literal(points[1])}))))"
"""
EXACT_DISTANCE_NEW = """            f"(lambda _d: int(_d) if _d.is_integer() else float(_d))("
            f"sqrt(sum((a-b)**2 for a, b in "
            f"zip({encode_literal(points[0])}, "
            f"{encode_literal(points[1])}))))"
"""
IMPORT_OLD = """import base64
import binascii
import textwrap
"""
IMPORT_NEW = """import base64
import binascii
import pathlib
import textwrap
"""
RENDER_SIG_OLD = (
    "async def _render_image(session, code: str, image_format: str) -> Image:"
)
RENDER_SIG_NEW = (
    "async def _render_image(session, code: str, image_format: str, "
    "output_path: str | None = None) -> Image:"
)
RENDER_RETURN_OLD = """    return Image(data=data, format=_MIME_SUFFIX[image_format])
"""
RENDER_RETURN_NEW = """    if output_path:
        _dest = pathlib.Path(output_path).expanduser()
        _dest.parent.mkdir(parents=True, exist_ok=True)
        _dest.write_bytes(data)
    return Image(data=data, format=_MIME_SUFFIX[image_format])  # fix_sagemath_mcp.sh: output_path"""
OUTPUT_PATH_PARAM = """    output_path: Annotated[
        str | None,
        Field(description="Optional filesystem path to also persist the rendered image"),
    ] = None,
"""
PLOT3D_SIG_OLD = """async def plot3d_expression(
    expression: Annotated[
        str, Field(description="Expression of two variables (e.g. 'sin(x)*cos(y)')")
    ],
    x_variable: Annotated[str, Field(description="First variable")] = "x",
    y_variable: Annotated[str, Field(description="Second variable")] = "y",
    x_range_min: Annotated[float, Field(description="X lower bound")] = -5.0,
    x_range_max: Annotated[float, Field(description="X upper bound")] = 5.0,
    y_range_min: Annotated[float, Field(description="Y lower bound")] = -5.0,
    y_range_max: Annotated[float, Field(description="Y upper bound")] = 5.0,
    image_format: Annotated[_ImageFormat, Field(description=_IMAGE_FORMAT_DESC)] = "png",
"""
PLOT3D_SIG_NEW = (
    """async def plot3d_expression(
    expression: Annotated[
        str, Field(description="Expression of two variables (e.g. 'sin(x)*cos(y)')")
    ],
    x_variable: Annotated[str, Field(description="First variable")] = "x",
    y_variable: Annotated[str, Field(description="Second variable")] = "y",
    x_range_min: Annotated[float, Field(description="X lower bound")] = -5.0,
    x_range_max: Annotated[float, Field(description="X upper bound")] = 5.0,
    y_range_min: Annotated[float, Field(description="Y lower bound")] = -5.0,
    y_range_max: Annotated[float, Field(description="Y upper bound")] = 5.0,
"""
    + OUTPUT_PATH_PARAM
    + """    image_format: Annotated[_ImageFormat, Field(description=_IMAGE_FORMAT_DESC)] = "png",
"""
)
# Exact-match OLD snippets are verbatim upstream text.
# They must not be reformatted.
PLOT_MULTI_SIG_OLD = """async def plot_multi_expression(
    expressions: Annotated[
        list[str], Field(description="List of expressions to plot (e.g. ['sin(x)', 'cos(x)'])")
    ],
    variable: Annotated[str, Field(description="Plot variable")] = "x",
    range_min: Annotated[float, Field(description="Lower bound of plot range")] = -10.0,
    range_max: Annotated[float, Field(description="Upper bound of plot range")] = 10.0,
    image_format: Annotated[_ImageFormat, Field(description=_IMAGE_FORMAT_DESC)] = "png",
"""
PLOT_MULTI_SIG_NEW = (
    """async def plot_multi_expression(
    expressions: Annotated[
        list[str], Field(description="List of expressions to plot (e.g. ['sin(x)', 'cos(x)'])")
    ],
    variable: Annotated[str, Field(description="Plot variable")] = "x",
    range_min: Annotated[float, Field(description="Lower bound of plot range")] = -10.0,
    range_max: Annotated[float, Field(description="Upper bound of plot range")] = 10.0,
"""
    + OUTPUT_PATH_PARAM
    + """    image_format: Annotated[_ImageFormat, Field(description=_IMAGE_FORMAT_DESC)] = "png",
"""
)
PLOT_EXPRESSION_SIG_OLD = """async def plot_expression(
    expression: Annotated[str, Field(description="Expression to plot")],
    variable: Annotated[str, Field(description="Plot variable")] = "x",
    range_min: Annotated[float, Field(description="Lower bound of plot range")] = -10.0,
    range_max: Annotated[float, Field(description="Upper bound of plot range")] = 10.0,
    image_format: Annotated[_ImageFormat, Field(description=_IMAGE_FORMAT_DESC)] = "png",
"""
PLOT_EXPRESSION_SIG_NEW = (
    """async def plot_expression(
    expression: Annotated[str, Field(description="Expression to plot")],
    variable: Annotated[str, Field(description="Plot variable")] = "x",
    range_min: Annotated[float, Field(description="Lower bound of plot range")] = -10.0,
    range_max: Annotated[float, Field(description="Upper bound of plot range")] = 10.0,
"""
    + OUTPUT_PATH_PARAM
    + """    image_format: Annotated[_ImageFormat, Field(description=_IMAGE_FORMAT_DESC)] = "png",
"""
)
PLOT3D_TAIL_OLD = '''        _ax.set_ylabel({encode_literal(y_variable)})
        """
        )
        + _savefig_snippet(_SAVE_FORMAT[image_format])
    )
    return await _render_image(session, code, image_format)
'''
PLOT3D_TAIL_NEW = '''        _ax.set_ylabel({encode_literal(y_variable)})
        """
        )
        + _savefig_snippet(_SAVE_FORMAT[image_format])
    )
    return await _render_image(session, code, image_format, output_path)
'''
PLOT_MULTI_TAIL_OLD = '''        _plt = sum(plot(e, (_var, {range_min}, {range_max})) for e in _exprs)
        # Graphics.save() needs a filesystem path and rejects a BytesIO with
        # "expected str, bytes or os.PathLike object". Going through the
        # matplotlib figure renders to memory, which the sandbox allows.
        _fig = _plt.matplotlib()
        """
        )
        + _savefig_snippet(_SAVE_FORMAT[image_format])
    )
    return await _render_image(session, code, image_format)
'''
PLOT_MULTI_TAIL_NEW = '''        _plt = sum(plot(e, (_var, {range_min}, {range_max})) for e in _exprs)
        # Graphics.save() needs a filesystem path and rejects a BytesIO with
        # "expected str, bytes or os.PathLike object".
        # Going through the matplotlib figure renders to memory, which the sandbox allows.
        _fig = _plt.matplotlib()
        """
        )
        + _savefig_snippet(_SAVE_FORMAT[image_format])
    )
    return await _render_image(session, code, image_format, output_path)
'''
PLOT_EXPRESSION_TAIL_OLD = '''        _plt = plot(_expr, (_var, {range_min}, {range_max}))
        # Graphics.save() needs a filesystem path and rejects a BytesIO with
        # "expected str, bytes or os.PathLike object". Going through the
        # matplotlib figure renders to memory, which the sandbox allows.
        _fig = _plt.matplotlib()
        """
        )
        + _savefig_snippet(_SAVE_FORMAT[image_format])
    )
    return await _render_image(session, code, image_format)
'''
PLOT_EXPRESSION_TAIL_NEW = '''        _plt = plot(_expr, (_var, {range_min}, {range_max}))
        # Graphics.save() needs a filesystem path and rejects a BytesIO with
        # "expected str, bytes or os.PathLike object".
        # Going through the matplotlib figure renders to memory, which the sandbox allows.
        _fig = _plt.matplotlib()
        """
        )
        + _savefig_snippet(_SAVE_FORMAT[image_format])
    )
    return await _render_image(session, code, image_format, output_path)
'''


def apply_or_verify(path, old, new, label):
    """Apply one exact patch or verify that it is already present."""
    text = path.read_text(encoding="utf-8")
    if new in text:
        if old in text:
            raise SystemExit(f"FAIL: {label}: old and new anchors coexist")
        print(f"OK: {label} already patched")
        return
    count = text.count(old)
    if count == 0:
        raise SystemExit(
            f"FAIL: {label}: exact patch anchor not found; upstream changed",
        )
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")
    updated = path.read_text(encoding="utf-8")
    if new not in updated or old in updated:
        raise SystemExit(f"FAIL: {label}: patch did not land cleanly")
    print(f"OK: {label}")


apply_or_verify(
    session_path,
    RAW_DOC_RESOURCE,
    PATCHED_DOC_RESOURCE,
    "sagemath docs resource",
)

algebra_text = algebra_path.read_text(encoding="utf-8")
if EXACT_RATIONAL_SCALAR in algebra_text:
    if RAW_SCALAR in algebra_text or EXACT_INT_SCALAR in algebra_text:
        raise SystemExit("FAIL: exact scalar patches are in an ambiguous mixed state")
    print("OK: exact integer results already patched")
    print("OK: exact rational results already patched")
else:
    apply_or_verify(
        algebra_path,
        RAW_SCALAR,
        EXACT_INT_SCALAR,
        "exact integer results",
    )
    apply_or_verify(
        algebra_path,
        EXACT_INT_SCALAR,
        EXACT_RATIONAL_SCALAR,
        "exact rational results",
    )
apply_or_verify(
    core_path,
    "        str(simplify(_expr))",
    "        str(_expr.simplify_full())",
    "full simplification",
)
apply_or_verify(
    core_path,
    EXACT_NUMERIC_OLD,
    EXACT_NUMERIC_NEW,
    "exact numeric scalar",
)
apply_or_verify(
    plotting_path,
    EXACT_DISTANCE_OLD,
    EXACT_DISTANCE_NEW,
    "exact geometry distance",
)
apply_or_verify(
    plotting_path,
    IMPORT_OLD,
    IMPORT_NEW,
    "plot pathlib import",
)
apply_or_verify(
    plotting_path,
    RENDER_SIG_OLD,
    RENDER_SIG_NEW,
    "plot render output_path parameter",
)
apply_or_verify(
    plotting_path,
    RENDER_RETURN_OLD,
    RENDER_RETURN_NEW,
    "plot render filesystem write",
)
apply_or_verify(
    plotting_path,
    PLOT3D_SIG_OLD,
    PLOT3D_SIG_NEW,
    "plot3d output_path parameter",
)
apply_or_verify(
    plotting_path,
    PLOT_MULTI_SIG_OLD,
    PLOT_MULTI_SIG_NEW,
    "plot_multi output_path parameter",
)
apply_or_verify(
    plotting_path,
    PLOT_EXPRESSION_SIG_OLD,
    PLOT_EXPRESSION_SIG_NEW,
    "plot_expression output_path parameter",
)
apply_or_verify(
    plotting_path,
    PLOT3D_TAIL_OLD,
    PLOT3D_TAIL_NEW,
    "plot3d output_path call",
)
apply_or_verify(
    plotting_path,
    PLOT_MULTI_TAIL_OLD,
    PLOT_MULTI_TAIL_NEW,
    "plot_multi output_path call",
)
apply_or_verify(
    plotting_path,
    PLOT_EXPRESSION_TAIL_OLD,
    PLOT_EXPRESSION_TAIL_NEW,
    "plot_expression output_path call",
)
PY

"${VIRTUAL_ENV}/bin/python3" - "$ALGEBRA_TARGET" <<'PY'
"""Verify exact scalar behavior from the patched sagemath-mcp source."""

import ast
import pathlib
import re
import sys

from sage.all import QQ, RR, SR, ZZ
from sagemath_mcp.numeric import exact_int

text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
match = re.search(r"_EXACT_SCALAR = \(\n(.*?)\n\)", text, flags=re.DOTALL)
if match is None:
    raise SystemExit("FAIL: _EXACT_SCALAR definition not found")
EXPRESSION = "".join(line.strip() for line in match.group(1).splitlines())
# The lambda source is a verified literal from the patched module.
# pylint: disable-next=eval-used
scalar = eval(  # noqa: DUO104
    ast.literal_eval(EXPRESSION),
    {"QQ": QQ, "RR": RR, "SR": SR, "ZZ": ZZ},
)
if scalar(SR(2)) != 2 or isinstance(scalar(SR(2)), float):
    raise SystemExit("FAIL: integral Sage values must remain exact integers")
if scalar(SR(3) / 2) != "3/2" or not isinstance(scalar(SR(3) / 2), str):
    raise SystemExit("FAIL: exact rational values must remain strings")
if exact_int("9007199254740993", "large integer") != 9007199254740993:
    raise SystemExit("FAIL: decimal-string integers above 2^53 are not exact")
print("OK: exact integers, exact rationals, and large decimal strings")
PY

"${VIRTUAL_ENV}/bin/python3" - "$CORE_TARGET" "$PLOTTING_TARGET" <<'PY'
"""Verify exact numeric and filesystem plot patches in the source text."""

import ast
import sys
from pathlib import Path

core = Path(sys.argv[1]).read_text(encoding="utf-8")
plot = Path(sys.argv[2]).read_text(encoding="utf-8")
ast.parse(core)
ast.parse(plot)
if "_expr.is_integer()" not in core or "int(_expr)" not in core:
    raise SystemExit("FAIL: exact numeric scalar patch missing")
if "int(_d) if _d.is_integer() else float(_d)" not in plot:
    raise SystemExit("FAIL: exact geometry distance patch missing")
if "_dest.write_bytes(data)" not in plot:
    raise SystemExit("FAIL: plot filesystem write patch missing")
if plot.count("output_path: Annotated[") != 3:
    raise SystemExit("FAIL: plot output_path parameters are incomplete")
if plot.count("_render_image(session, code, image_format, output_path)") != 3:
    raise SystemExit("FAIL: plot output_path call-through is incomplete")
print("OK: exact numeric scalar, exact distance, and plot persistence patches")
PY

grep -Fq "str(_v) if _v in QQ" "$ALGEBRA_TARGET" \
  || fail "exact rational scalar patch missing"
if grep -Fq 'int(_v) if (_v in ZZ and abs(_v) > 9007199254740991)' "$ALGEBRA_TARGET"; then
  fail "raw upstream integer scalar lambda still present"
fi
grep -Fq 'str(_expr.simplify_full())' "$CORE_TARGET" \
  || fail "full simplification patch missing"
grep -Fq 'link.model_dump_json()' "$TARGET" \
  || fail "documentation JSON patch missing"
grep -Fq '_expr.is_integer()' "$CORE_TARGET" \
  || fail "exact numeric scalar patch missing"
grep -Fq 'int(_d) if _d.is_integer()' "$PLOTTING_TARGET" \
  || fail "exact distance patch missing"
grep -Fq '_dest.write_bytes(data)' "$PLOTTING_TARGET" \
  || fail "plot output-path patch missing"
grep -Fq 'output_path: Annotated[' "$PLOTTING_TARGET" \
  || fail "plot output-path parameter missing"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching sagemath-mcp."
