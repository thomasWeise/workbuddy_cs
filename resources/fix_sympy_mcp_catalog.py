#!/usr/bin/env python3
"""Patch sympy-mcp so its advertised SymPy-only tools actually exist.

The WorkBuddy tool catalog advertises ``limit_expression`` and
``series_expansion`` for the SymPy MCP server, but upstream sympy-mcp does not
register them.
This module inserts native SymPy implementations before the
``integrate_expression`` tool, adds a ``list_state`` tool that makes the
stateful key store discoverable, and flags ``Error:``-shaped tool results as
MCP tool errors.
It is intentionally fail-fast: any unexpected source layout is an error.
"""

from __future__ import annotations

import pathlib
import sys
from collections.abc import Sequence
from typing import NamedTuple, NoReturn

MARKER = "fix_sympy_mcp_catalog.py: SymPy-native limit and series tools"
ANCHOR = "@mcp.tool()\ndef integrate_expression("
ERROR_MARKER = "fix_sympy_mcp_catalog.py: error results set isError"
ERROR_ANCHOR = (
    'mcp_port = 8081\n\n'
    '@mcp.custom_route("/healthcheck", methods=["GET"])'
)
ERROR_BLOCK = '''# fix_sympy_mcp_catalog.py: error results set isError
_original_call_tool = mcp.call_tool


async def _call_tool_with_error_flags(name, arguments, context=None):
    """Mark text results starting with Error as MCP tool errors."""
    result = await _original_call_tool(name, arguments, context)
    if not getattr(result, "is_error", False):
        for item in getattr(result, "content", []) or []:
            if getattr(item, "type", None) == "text" and str(
                getattr(item, "text", "")
            ).startswith("Error"):
                result.is_error = True
                break
    return result


mcp.call_tool = _call_tool_with_error_flags

'''

TOOL_BLOCK = '''# fix_sympy_mcp_catalog.py: SymPy-native limit and series tools
@mcp.tool()
def limit_expression(
    expr_key: str,
    var_name: str,
    point: str = "0",
    direction: str = "both",
) -> str:
    """Compute the limit of a stored SymPy expression.

    Args:
        expr_key: Key of a previously introduced expression.
        var_name: Name of a previously introduced variable.
        point: Point to approach, parsed by SymPy (for example "0" or "oo").
        direction: "both", "plus" (right) or "minus" (left).

    Returns:
        A key for the stored limit expression.
    """
    global expression_counter

    if expr_key not in expressions:
        return f"Error: Expression with key '{expr_key}' not found."
    if var_name not in local_vars:
        return (
            f"Error: Variable '{var_name}' not found. "
            "Please introduce it first."
        )
    normalized_direction = direction.lower()
    if normalized_direction not in {"both", "plus", "minus"}:
        return "Error: direction must be 'both', 'plus' or 'minus'."

    try:
        var = local_vars[var_name]
        parse_dict = {**local_vars, **functions}
        limit_point = parse_expr(point, local_dict=parse_dict)
        kwargs: dict[str, str] = {}
        if normalized_direction != "both":
            kwargs["dir"] = "+" if normalized_direction == "plus" else "-"
        result = sympy.limit(expressions[expr_key], var, limit_point, **kwargs)
        result_key = f"expr_{expression_counter}"
        expressions[result_key] = result
        expression_counter += 1
        return result_key
    except Exception as exc:
        return f"Error during limit computation: {exc}"


@mcp.tool()
def series_expansion(
    expr_key: str,
    var_name: str,
    point: str = "0",
    order: int = 6,
) -> str:
    """Compute a Taylor or Laurent series of a stored SymPy expression.

    Args:
        expr_key: Key of a previously introduced expression.
        var_name: Name of a previously introduced variable.
        point: Expansion point, parsed by SymPy.
        order: Number of terms requested from SymPy's series routine.

    Returns:
        A key for the stored series expression.
    """
    global expression_counter

    if expr_key not in expressions:
        return f"Error: Expression with key '{expr_key}' not found."
    if var_name not in local_vars:
        return (
            f"Error: Variable '{var_name}' not found. "
            "Please introduce it first."
        )
    if order < 1:
        return "Error: order must be a positive integer."

    try:
        var = local_vars[var_name]
        parse_dict = {**local_vars, **functions}
        expansion_point = parse_expr(point, local_dict=parse_dict)
        result = sympy.series(
            expressions[expr_key], var, expansion_point, order
        )
        result_key = f"expr_{expression_counter}"
        expressions[result_key] = result
        expression_counter += 1
        return result_key
    except Exception as exc:
        return f"Error during series expansion: {exc}"


'''

STATE_MARKER = "fix_sympy_mcp_catalog.py: state discovery tool"
STATE_BLOCK = '''# fix_sympy_mcp_catalog.py: state discovery tool
@mcp.tool()
def list_state() -> str:
    """List the current session keys and values.

    Returns:
        JSON with expressions and their string values plus the names of
        variables, functions, metrics, tensors and coordinate systems.
    """
    state = {
        "expressions": {key: str(value) for key, value in expressions.items()},
        "variables": sorted(local_vars),
        "functions": sorted(functions),
        "metrics": sorted(metrics),
        "tensors": sorted(tensor_objects),
        "coordinate_systems": sorted(coordinate_systems),
    }
    return json.dumps(state, ensure_ascii=False, indent=2, sort_keys=True)


'''


class PatchSpec(NamedTuple):
    """One fail-fast source insertion and its integrity checks."""

    marker: str
    anchor: str
    block: str
    required: tuple[str, ...]
    label: str


def fail(message: str) -> NoReturn:
    """Print a fail-fast diagnostic and exit."""
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


def _replace_once(
    text: str,
    anchor: str,
    block: str,
    path: pathlib.Path,
    label: str,
) -> str:
    """Insert block before anchor, failing fast if the anchor moved."""
    count = text.count(anchor)
    if count != 1:
        fail(f"expected exactly one {label} anchor in {path}, found {count}")
    return text.replace(anchor, block + anchor, 1)


def _ensure_block(
    text: str, path: pathlib.Path, spec: PatchSpec,
) -> tuple[str, bool]:
    """Ensure that one patch block is present and internally intact."""
    if spec.marker in text:
        for needle in spec.required:
            if needle not in text:
                fail(
                    f"{spec.label} marker is present but {needle} "
                    f"is missing in {path}",
                )
        return text, False
    text = _replace_once(text, spec.anchor, spec.block, path, spec.label)
    for needle in spec.required:
        if needle not in text:
            fail(f"{spec.label} patch did not insert {needle} into {path}")
    print(f"OK: inserted {spec.label} into {path}")
    return text, True


def patch_source(path: pathlib.Path) -> None:
    """Insert the missing tools and the error flag into one server.py file."""
    if not path.is_file():
        fail(f"sympy-mcp server.py not found at {path}")

    specs = (
        PatchSpec(
            MARKER,
            ANCHOR,
            TOOL_BLOCK,
            ("def limit_expression(", "def series_expansion("),
            "SymPy-native limit and series tools",
        ),
        PatchSpec(
            STATE_MARKER,
            ANCHOR,
            STATE_BLOCK,
            ("def list_state(",),
            "SymPy state discovery tool",
        ),
        PatchSpec(
            ERROR_MARKER,
            ERROR_ANCHOR,
            ERROR_BLOCK,
            ("mcp.call_tool = _call_tool_with_error_flags",),
            "SymPy error result flag",
        ),
    )
    text = path.read_text(encoding="utf-8")
    changed = False
    for spec in specs:
        text, applied = _ensure_block(text, path, spec)
        changed = changed or applied

    if not changed:
        print(f"OK: SymPy patches already present in {path}")
        return
    path.write_text(text, encoding="utf-8")


def main(argv: Sequence[str]) -> int:
    """Patch every server.py path supplied on the command line."""
    if len(argv) < 2:
        fail("usage: fix_sympy_mcp_catalog.py SERVER_PY [SERVER_PY ...]")
    for raw_path in argv[1:]:
        patch_source(pathlib.Path(raw_path))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
