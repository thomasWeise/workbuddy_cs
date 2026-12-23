#!/usr/bin/env bash
# Fail-visible patches for sagemath-mcp result serialization.
# Documentation links are serialized as JSON text.
# Integral Sage values stay Python integers.
# Exact rational values stay strings instead of becoming inexact floats.
# Symbolic simplification uses Sage's full simplifier.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

TARGET="$VENV_SITE/sagemath_mcp/tools/session.py"
ALGEBRA_TARGET="$VENV_SITE/sagemath_mcp/tools/algebra.py"
CORE_TARGET="$VENV_SITE/sagemath_mcp/tools/core.py"
PLOTTING_TARGET="$VENV_SITE/sagemath_mcp/tools/plotting.py"

log "Patching sagemath-mcp docs, exact scalars, simplification, and plots."

[ -f "$TARGET" ] || fail "sagemath_mcp/tools/session.py not found at $TARGET"
[ -f "$ALGEBRA_TARGET" ] || fail "sagemath_mcp/tools/algebra.py not found at $ALGEBRA_TARGET"
[ -f "$CORE_TARGET" ] || fail "sagemath_mcp/tools/core.py not found at $CORE_TARGET"
[ -f "$PLOTTING_TARGET" ] || fail "sagemath_mcp/tools/plotting.py not found at $PLOTTING_TARGET"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/TARGET/fix_sagemath_mcp_TARGET_1_docs_resource_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/TARGET/fix_sagemath_mcp_TARGET_1_docs_resource_replacement.txt" \
  --omit-trailing-newline \
  --marker 'async def documentation_resource(scope: str, ctx: Context | None = None) -> str:' \
  --label 'docs resource' \
  || fail "patch failed: docs resource"

/bin/bash "$PATCH_SH" \
  "$ALGEBRA_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/ALGEBRA_TARGET/fix_sagemath_mcp_ALGEBRA_TARGET_1_exact_int_scalar_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/ALGEBRA_TARGET/fix_sagemath_mcp_ALGEBRA_TARGET_1_exact_int_scalar_replacement.txt" \
  --omit-trailing-newline \
  --marker 'str(_v) if _v in QQ' \
  --label 'exact int scalar' \
  || fail "patch failed: exact int scalar"

/bin/bash "$PATCH_SH" \
  "$ALGEBRA_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/ALGEBRA_TARGET/fix_sagemath_mcp_ALGEBRA_TARGET_2_exact_rational_scalar_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/ALGEBRA_TARGET/fix_sagemath_mcp_ALGEBRA_TARGET_2_exact_rational_scalar_replacement.txt" \
  --omit-trailing-newline \
  --marker '"else (str(_v) if _v in QQ else (float(_v) if _v in RR else str(_v))))"' \
  --label 'exact rational scalar' \
  || fail "patch failed: exact rational scalar"

/bin/bash "$PATCH_SH" \
  "$CORE_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/CORE_TARGET/fix_sagemath_mcp_CORE_TARGET_1_full_simplification_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/CORE_TARGET/fix_sagemath_mcp_CORE_TARGET_1_full_simplification_replacement.txt" \
  --omit-trailing-newline \
  --marker 'str(_expr.simplify_full())' \
  --label 'full simplification' \
  || fail "patch failed: full simplification"

/bin/bash "$PATCH_SH" \
  "$CORE_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/CORE_TARGET/fix_sagemath_mcp_CORE_TARGET_2_exact_numeric_scalar_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/CORE_TARGET/fix_sagemath_mcp_CORE_TARGET_2_exact_numeric_scalar_replacement.txt" \
  --include-trailing-newline \
  --marker '# fix_sagemath_mcp.sh: integral Sage values must stay Python ints.' \
  --label 'exact numeric scalar' \
  || fail "patch failed: exact numeric scalar"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_1_exact_distance_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_1_exact_distance_replacement.txt" \
  --include-trailing-newline \
  --marker 'f"(lambda _d: int(_d) if _d.is_integer() else float(_d))("' \
  --label 'exact distance' \
  || fail "patch failed: exact distance"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_2_plot_pathlib_import_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_2_plot_pathlib_import_replacement.txt" \
  --include-trailing-newline \
  --marker 'import pathlib' \
  --label 'plot pathlib import' \
  || fail "patch failed: plot pathlib import"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_3_plot_subprocess_import_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_3_plot_subprocess_import_replacement.txt" \
  --include-trailing-newline \
  --marker 'import subprocess' \
  --label 'plot subprocess import' \
  || fail "patch failed: plot subprocess import"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_4_render_signature_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_4_render_signature_replacement.txt" \
  --omit-trailing-newline \
  --marker 'async def _render_image(session, code: str, image_format: str, output_path: str | None = None) -> Image:' \
  --label 'render signature' \
  || fail "patch failed: render signature"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_5_render_filesystem_write_anchor.regex" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_5_render_filesystem_write_replacement.regex" \
  --omit-trailing-newline \
  --anchor-is-regex \
  --marker 'rsvg-convert' \
  --label 'render filesystem write' \
  || fail "patch failed: render filesystem write"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_6_render_svg_rasterization_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_6_render_svg_rasterization_replacement.txt" \
  --omit-trailing-newline \
  --marker 'return Image(data=data, format=_MIME_SUFFIX[image_format])  # fix_sagemath_mcp.sh: PNG output' \
  --label 'render svg rasterization' \
  || fail "patch failed: render svg rasterization"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_7_plot3d_signature_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_7_plot3d_signature_replacement.txt" \
  --include-trailing-newline \
  --marker 'output_path: Annotated[' \
  --label 'plot3d signature' \
  || fail "patch failed: plot3d signature"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_8_plot_multi_signature_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_8_plot_multi_signature_replacement.txt" \
  --include-trailing-newline \
  --marker 'output_path: Annotated[' \
  --label 'plot multi signature' \
  || fail "patch failed: plot multi signature"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_9_plot_expression_signature_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_9_plot_expression_signature_replacement.txt" \
  --include-trailing-newline \
  --marker 'output_path: Annotated[' \
  --label 'plot expression signature' \
  || fail "patch failed: plot expression signature"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_10_plot3d_tail_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_10_plot3d_tail_replacement.txt" \
  --include-trailing-newline \
  --marker 'return await _render_image(session, code, image_format, output_path)' \
  --label 'plot3d tail' \
  || fail "patch failed: plot3d tail"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_11_plot_multi_tail_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_11_plot_multi_tail_replacement.txt" \
  --include-trailing-newline \
  --marker '# Going through the matplotlib figure renders to memory, which the sandbox allows.' \
  --label 'plot multi tail' \
  || fail "patch failed: plot multi tail"

/bin/bash "$PATCH_SH" \
  "$PLOTTING_TARGET" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_12_plot_expression_tail_anchor.txt" \
  "${PATCH_DIR}/fix_sagemath_mcp/PLOTTING_TARGET/fix_sagemath_mcp_PLOTTING_TARGET_12_plot_expression_tail_replacement.txt" \
  --include-trailing-newline \
  --marker '# Going through the matplotlib figure renders to memory, which the sandbox allows.' \
  --label 'plot expression tail' \
  || fail "patch failed: plot expression tail"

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
# ruff: noqa: RUF100
# flake8: noqa: E501, LN001, LN002, TRY003
# pylint: disable=line-too-long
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
if "rsvg-convert" not in plot or "import subprocess" not in plot:
    raise SystemExit("FAIL: plot SVG rasterization patch is incomplete")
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
grep -Fq 'rsvg-convert' "$PLOTTING_TARGET" \
  || fail "plot SVG rasterization patch missing"

log "Running sagemath-mcp SVG rasterization smoke test."
"${VIRTUAL_ENV}/bin/python3" - <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
"""Verify SVG plots are rasterized to PNG before returning an MCP Image."""

import asyncio
import base64
import tempfile
from pathlib import Path
from unittest import mock

from sagemath_mcp.tools import plotting

SVG = (
    b'<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40">'
    b'<rect width="40" height="40" fill="red"/></svg>'
)


async def fake_evaluate(session, code):
    """Return the base64-encoded SVG instead of executing Sage code."""
    del session, code
    return base64.b64encode(SVG).decode("ascii")


with tempfile.TemporaryDirectory(prefix="sage_svg_smoke_") as tmp:
    out = str(Path(tmp) / "plot.svg")
    with mock.patch.object(plotting, "evaluate_structured", side_effect=fake_evaluate):
        image = asyncio.run(plotting._render_image(None, "code", "svg", out))
    if (
        image._mime_type != "image/png"
        or not image.data
        or not image.data.startswith(b"\x89PNG")
    ):
        raise SystemExit(
            f"FAIL: SVG plot was not rasterized to PNG: {image._mime_type}"
        )
    if Path(out).read_bytes() != SVG:
        raise SystemExit("FAIL: SVG output_path did not keep vector data")
print("OK: sagemath-mcp SVG plots render as PNG image blocks")
PY

log "Done patching sagemath-mcp."
