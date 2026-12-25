#!/usr/bin/env python3
"""CLI entry point for the passagemath compatibility wrapper.

The passagemath wheel family provides SageMath through the ``sage`` namespace.
The ``-c`` option must run through Sage's preparser so that Sage syntax such as
``x^4`` works, and ``--version`` must report the installed Sage version string.
"""

from __future__ import annotations

import argparse
import sys
from collections.abc import Sequence
from types import ModuleType
from typing import Any

import sage.all as sage_all  # type: ignore[import-untyped]
import sage.version as sage_version  # type: ignore[import-untyped]
from sage.repl.preparse import preparse  # type: ignore[import-untyped]


def build_parser() -> argparse.ArgumentParser:
    """Build the small command-line parser."""
    parser = argparse.ArgumentParser(
        prog="passagemath",
        description="Evaluate one expression in the SageMath namespace.",
    )
    parser.add_argument(
        "-c",
        dest="expression",
        metavar="EXPR",
        required=True,
        help="Sage expression to evaluate",
    )
    return parser


def namespace() -> dict[str, Any]:
    """Return a namespace exposing the populated SageMath API."""
    module: ModuleType = sage_all
    return dict(vars(module))


def evaluate(expression: str) -> None:
    """Preparse and execute one Sage expression."""
    prepared = preparse(expression)
    # pylint: disable=exec-used
    exec(prepared, namespace())  # noqa: S102, DUO105


def main(argv: Sequence[str] | None = None) -> int:
    """Run the passagemath CLI."""
    if argv is None:
        argv = sys.argv[1:]
    if "--version" in argv or "-V" in argv:
        version = getattr(sage_version, "version", None)
        if not isinstance(version, str) or not version:
            print(
                "FAIL: Sage version is not a non-empty string",
                file=sys.stderr,
            )
            return 1
        print(version)
        return 0

    args = build_parser().parse_args(argv)

    try:
        evaluate(args.expression)
    except Exception as exc:  # noqa: BLE001  # pylint: disable=broad-except
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
