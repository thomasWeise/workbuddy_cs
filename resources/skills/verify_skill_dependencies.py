#!/usr/bin/env python3
"""Verify Python packages required by the installed WorkBuddy skills."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Sequence

MODULES = (
    "docx",
    "pptx",
    "mammoth",
    "pymupdf",
    "markdownify",
    "pingouin",
    "plotnine",
    "adjustText",
    # scholar-workflow, nature-figure, and other research skills.
    "numpy",
    "pandas",
    "matplotlib",
)


def main(argv: Sequence[str] | None = None) -> int:
    """Import every required module and report the first failure."""
    del argv
    for module in MODULES:
        try:
            importlib.import_module(module)
        except ImportError as exc:
            print(f"FAIL: cannot import {module}: {exc}", file=sys.stderr)
            return 1
    print(f"OK: imported {len(MODULES)} skill dependency modules")
    return 0


if __name__ == "__main__":
    sys.exit(main())
