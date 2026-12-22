#!/usr/bin/env python3
"""Generate a publication-style figure from a CSV, Excel, or JSON data file."""

from __future__ import annotations

import argparse
import sys
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import NoReturn

import matplotlib
import pandas as pd  # type: ignore[import-untyped]
from matplotlib.axes import Axes
from matplotlib.figure import Figure

matplotlib.use("Agg")

# The Agg backend must be selected before pyplot is imported.
import matplotlib.pyplot as plt  # noqa: E402, RUF100  # pylint:disable=C0413

CHART_TYPES = ("auto", "line", "bar", "scatter", "heatmap", "box")
NATURE_BLUE = "#4878CF"


class FigureInputError(ValueError):
    """Raised when the input data cannot produce the requested figure."""

    def __init__(self, reason: str) -> None:
        """Build a consistent message from the given reason."""
        super().__init__(f"Cannot generate figure: {reason}")


@dataclass(frozen=True)
class FigureLabels:
    """Optional text labels for a generated figure."""

    title: str | None = None
    xlabel: str | None = None
    ylabel: str | None = None


def fail(reason: str) -> NoReturn:
    """Raise a figure input error with the given reason."""
    raise FigureInputError(reason)


def build_parser() -> argparse.ArgumentParser:
    """Build the command line argument parser."""
    parser = argparse.ArgumentParser(
        description="Generate a Nature-style figure from a data file.",
    )
    parser.add_argument(
        "--input",
        required=True,
        type=Path,
        help="Path to a CSV, XLSX, XLS, or JSON file.",
    )
    parser.add_argument(
        "--output",
        required=True,
        type=Path,
        help="Path for the output PDF file.",
    )
    parser.add_argument(
        "--title",
        help="Optional figure title.",
    )
    parser.add_argument(
        "--xlabel",
        help="Optional horizontal axis label.",
    )
    parser.add_argument(
        "--ylabel",
        help="Optional vertical axis label.",
    )
    parser.add_argument(
        "--type",
        choices=CHART_TYPES,
        default="auto",
        help="Chart type to generate, defaulting to auto detection.",
    )
    return parser


def read_data(path: Path) -> pd.DataFrame:
    """Read the input file into a DataFrame with string column names."""
    suffix = path.suffix.lower()
    if suffix == ".csv":
        frame = pd.read_csv(path)
    elif suffix in {".xlsx", ".xls"}:
        frame = pd.read_excel(path)
    elif suffix == ".json":
        frame = pd.read_json(path)
    else:
        reason = f"unsupported input format: {suffix or path.name}"
        fail(reason)
    if frame.empty:
        reason = f"input file has no data: {path}"
        fail(reason)
    frame.columns = [str(column) for column in frame.columns]
    return frame


def numeric_columns(frame: pd.DataFrame) -> list[str]:
    """Return the column names whose values have a numeric dtype."""
    return [
        str(column)
        for column in frame.columns
        if pd.api.types.is_numeric_dtype(frame[column])
    ]


def categorical_columns(frame: pd.DataFrame) -> list[str]:
    """Return the column names whose values are not numeric."""
    return [
        str(column)
        for column in frame.columns
        if not pd.api.types.is_numeric_dtype(frame[column])
    ]


def choose_columns(
    frame: pd.DataFrame,
    chart_type: str,
) -> tuple[str, str, str]:
    """Choose the category, measure, and resolved chart type."""
    numerics = numeric_columns(frame)
    categories = categorical_columns(frame)
    if chart_type in {"line", "scatter"}:
        if len(numerics) < 2:
            reason = f"--type {chart_type} needs two numeric columns"
            fail(reason)
        return numerics[0], numerics[1], chart_type
    if chart_type == "heatmap":
        if len(numerics) < 2:
            fail("--type heatmap needs two numeric columns")
        return numerics[0], numerics[1], chart_type
    if chart_type == "bar":
        if not numerics:
            fail("--type bar needs one numeric column")
        category = categories[0] if categories else ""
        return category, numerics[0], chart_type
    if chart_type == "box":
        if not numerics:
            fail("--type box needs one numeric column")
        if not categories:
            fail("--type box needs one categorical column")
        return categories[0], numerics[0], chart_type
    if len(numerics) >= 2:
        return numerics[0], numerics[1], "scatter"
    if numerics and categories:
        return categories[0], numerics[0], "bar"
    fail("auto detection needs two numeric columns or one of each")


def apply_nature_style() -> None:
    """Apply Nature-style typography and sparse axis styling."""
    plt.rcParams.update(
        {
            "font.family": "sans-serif",
            "font.size": 8,
            "axes.linewidth": 0.8,
            "axes.spines.top": False,
            "axes.spines.right": False,
            "xtick.major.width": 0.8,
            "ytick.major.width": 0.8,
            "figure.dpi": 300,
            "savefig.dpi": 300,
            "pdf.fonttype": 42,
        },
    )


def draw_line(
    ax: Axes,
    frame: pd.DataFrame,
    x_column: str,
    y_column: str,
) -> None:
    """Draw a line chart from two numeric columns."""
    ax.plot(
        frame[x_column],
        frame[y_column],
        marker="o",
        linewidth=1.2,
        color=NATURE_BLUE,
    )


def draw_scatter(
    ax: Axes,
    frame: pd.DataFrame,
    x_column: str,
    y_column: str,
) -> None:
    """Draw a scatter chart from two numeric columns."""
    ax.scatter(
        frame[x_column],
        frame[y_column],
        s=28,
        alpha=0.8,
        color=NATURE_BLUE,
    )


def draw_bar(
    ax: Axes,
    frame: pd.DataFrame,
    category: str,
    measure: str,
) -> None:
    """Draw a bar chart grouped by a categorical column or the index."""
    if category:
        labels = frame[category].astype(str)
    else:
        labels = frame.index.astype(str)
    ax.bar(labels, frame[measure], color=NATURE_BLUE)
    ax.tick_params(axis="x", labelrotation=45)


def draw_box(
    ax: Axes,
    frame: pd.DataFrame,
    category: str,
    measure: str,
) -> None:
    """Draw a box chart grouped by a categorical column."""
    labels = frame[category].astype(str)
    unique_labels = pd.unique(labels)
    groups = [
        frame.loc[labels == label, measure].to_numpy()
        for label in unique_labels
    ]
    ax.boxplot(groups, tick_labels=[str(label) for label in unique_labels])
    ax.tick_params(axis="x", labelrotation=45)


def draw_heatmap(
    ax: Axes,
    frame: pd.DataFrame,
    numerics: list[str],
) -> None:
    """Draw a labelled correlation heatmap from numeric columns."""
    matrix = frame[numerics].corr().to_numpy()
    image = ax.imshow(matrix, cmap="viridis", aspect="auto")
    ticks = list(range(len(numerics)))
    ax.set_xticks(ticks, numerics, rotation=45, ha="right")
    ax.set_yticks(ticks, numerics)
    for row in range(len(numerics)):
        for column in range(len(numerics)):
            ax.text(
                column,
                row,
                f"{matrix[row, column]:.2f}",
                ha="center",
                va="center",
                color="white",
                fontsize=7,
            )
    ax.figure.colorbar(image, ax=ax)


def create_figure(
    frame: pd.DataFrame,
    category: str,
    measure: str,
    chart_type: str,
    labels: FigureLabels,
) -> Figure:
    """Build the figure and return it for saving."""
    figure, ax = plt.subplots(figsize=(3.5, 2.6))
    numerics = numeric_columns(frame)
    if chart_type == "line":
        draw_line(ax, frame, category, measure)
    elif chart_type == "scatter":
        draw_scatter(ax, frame, category, measure)
    elif chart_type == "bar":
        draw_bar(ax, frame, category, measure)
    elif chart_type == "box":
        draw_box(ax, frame, category, measure)
    else:
        draw_heatmap(ax, frame, numerics)
    ax.set_xlabel(
        labels.xlabel if labels.xlabel is not None else category,
    )
    ax.set_ylabel(
        labels.ylabel if labels.ylabel is not None else measure,
    )
    if labels.title:
        ax.set_title(labels.title)
    figure.tight_layout()
    return figure


def save_figure(figure: Figure, pdf_path: Path, png_path: Path) -> None:
    """Save the figure to the PDF and sibling PNG paths."""
    pdf_path.parent.mkdir(parents=True, exist_ok=True)
    figure.savefig(pdf_path, format="pdf")
    figure.savefig(png_path, format="png")
    plt.close(figure)


def main(argv: Sequence[str] | None = None) -> int:
    """Parse arguments, generate the figure, and report both output paths."""
    args = build_parser().parse_args(argv)
    try:
        frame = read_data(args.input)
        category, measure, chart_type = choose_columns(frame, args.type)
    except (OSError, ValueError, ImportError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    apply_nature_style()
    labels = FigureLabels(
        title=args.title,
        xlabel=args.xlabel,
        ylabel=args.ylabel,
    )
    figure = create_figure(
        frame,
        category,
        measure,
        chart_type,
        labels,
    )
    pdf_path = args.output.with_suffix(".pdf")
    png_path = args.output.with_suffix(".png")
    save_figure(figure, pdf_path, png_path)
    print(f"Saved PDF: {pdf_path}")
    print(f"Saved PNG: {png_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
