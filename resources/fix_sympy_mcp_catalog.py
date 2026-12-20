#!/usr/bin/env python3
"""Patch sympy-mcp so its advertised SymPy-only tools actually exist.

The WorkBuddy tool catalog advertises ``limit_expression`` and
``series_expansion`` for the SymPy MCP server, but upstream sympy-mcp does not
register them.  This module inserts native SymPy implementations before the
``integrate_expression`` tool and is intentionally fail-fast: any unexpected
source layout is an error.
"""

from __future__ import annotations

import pathlib
import sys
from collections.abc import Sequence
from typing import NoReturn

MARKER = "fix_sympy_mcp_catalog.py: SymPy-native limit and series tools"
ANCHOR = "@mcp.tool()\ndef integrate_expression("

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


def fail(message: str) -> NoReturn:
    """Print a fail-fast diagnostic and exit."""
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


def patch_source(path: pathlib.Path) -> None:
    """Insert the missing tools into one sympy-mcp server.py file."""
    if not path.is_file():
        fail(f"sympy-mcp server.py not found at {path}")

    text = path.read_text(encoding="utf-8")
    if MARKER in text:
        for required in ("def limit_expression(", "def series_expansion("):
            if required not in text:
                fail(
                    f"catalog marker is present but {required} "
                    f"is missing in {path}",
                )
        print(f"OK: SymPy catalog patch already present in {path}")
        return

    count = text.count(ANCHOR)
    if count != 1:
        fail(
            f"expected exactly one integrate_expression anchor in {path}, "
            f"found {count}",
        )

    patched = text.replace(ANCHOR, TOOL_BLOCK + ANCHOR, 1)
    for required in ("def limit_expression(", "def series_expansion("):
        if required not in patched:
            fail(f"catalog patch did not insert {required} into {path}")
    path.write_text(patched, encoding="utf-8")
    print(f"OK: inserted SymPy-native limit and series tools into {path}")


def main(argv: Sequence[str]) -> int:
    """Patch every server.py path supplied on the command line."""
    if len(argv) < 2:
        fail("usage: fix_sympy_mcp_catalog.py SERVER_PY [SERVER_PY ...]")
    for raw_path in argv[1:]:
        patch_source(pathlib.Path(raw_path))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
