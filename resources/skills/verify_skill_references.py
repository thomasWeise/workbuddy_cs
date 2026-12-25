#!/usr/bin/env python3
"""Verify the transitive skill reference graph of the installed skills.

Every installed skill that is reachable from the added research skills is
checked structurally, and all Python and Bash files below it are parsed.
The optional external skills referenced by sci-menu are reported as such.
"""

from __future__ import annotations

import ast
import re
import subprocess
import sys
from pathlib import Path

from skill_installer_lib import validate_skill_dir

ROOTS = (
    Path("/opt/WorkBuddy/resources/app.asar.unpacked/resources/plugins/"
         "workbuddy-builtin/skills"),
    Path("/home/user/.workbuddy/skills"),
    Path("/home/user/monad_scholarkit/skills"),
    Path("/opt/WorkBuddy/resources/app.asar.unpacked/resources/plugins/"
         "workbuddy-builtin/builtin-plugins"),
)
ENTRY_SKILLS = frozenset({
    "academic-paper-writing",
    "ai-paper-pipeline",
    "data-analysis-zh",
    "latex-writer",
    "nature-figure",
    "pandoc-convert",
    "research-workflow-orchestrator",
    "scholar-workflow",
    "statistical-analysis-advisor",
    "superpowers",
    "unit-test-master",
})
OPTIONAL_EXTERNAL = frozenset({
    "scientific-visual-prompt",
    "poster-director",
})
TEXT_SUFFIXES = frozenset({
    ".md", ".py", ".sh", ".txt", ".json", ".yaml", ".yml", ".toml", ".tsv",
})
HINT_RE = re.compile(r"skill|技能|插件|plugin|SKILL\.md", re.IGNORECASE)
NAME_RE = re.compile(
    r"(?<![A-Za-z0-9_-])([a-z0-9][a-z0-9-]{2,60})(?![A-Za-z0-9_-])",
)


def skill_directories() -> dict[str, Path]:
    """Collect every installed skill directory by name."""
    found: dict[str, Path] = {}
    for root in ROOTS:
        if not root.is_dir():
            continue
        for child in sorted(root.iterdir()):
            if child.is_dir() and (child / "SKILL.md").is_file():
                found.setdefault(child.name, child)
    return found


def references(dirs: dict[str, Path]) -> dict[str, set[str]]:
    """Find installed-skill names mentioned next to a skill hint word."""
    names = set(dirs)
    graph: dict[str, set[str]] = {name: set() for name in names}
    for name, directory in dirs.items():
        for path in sorted(directory.rglob("*")):
            if not path.is_file() or path.suffix.lower() not in TEXT_SUFFIXES:
                continue
            try:
                text = path.read_text(encoding="utf-8")
            except (OSError, UnicodeError):
                continue
            for line in text.splitlines():
                if not HINT_RE.search(line):
                    continue
                for match in NAME_RE.finditer(line):
                    candidate = match.group(1)
                    if candidate in names and candidate != name:
                        graph[name].add(candidate)
    return graph


def closure(graph: dict[str, set[str]], start: set[str]) -> set[str]:
    """Return the transitive closure of start under graph."""
    seen: set[str] = set()
    stack = list(start)
    while stack:
        current = stack.pop()
        if current in seen:
            continue
        seen.add(current)
        stack.extend(graph.get(current, set()) - seen)
    return seen


def check_files(name: str, directory: Path) -> tuple[int, int, list[str]]:
    """Validate one skill directory and every Python or Bash file in it."""
    problems: list[str] = []
    try:
        validate_skill_dir(directory)
    except (OSError, ValueError, SystemExit) as exc:
        problems.append(f"{name}: structure: {exc}")
    python_files = 0
    bash_files = 0
    for path in sorted(directory.rglob("*")):
        if not path.is_file():
            continue
        if path.suffix == ".py":
            python_files += 1
            try:
                ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
            except (OSError, SyntaxError, UnicodeError) as exc:
                problems.append(f"{name}: Python syntax {path}: {exc}")
        elif path.suffix == ".sh":
            bash_files += 1
            result = subprocess.run(
                ["bash", "-n", str(path)],
                capture_output=True,
                text=True,
                check=False,
            )
            if result.returncode:
                message = result.stderr.strip()
                problems.append(f"{name}: bash -n {path}: {message}")
    return python_files, bash_files, problems


def report_optional_external(
    dirs: dict[str, Path], reachable: set[str],
) -> None:
    """Report external skills that are documented but intentionally absent."""
    for external in sorted(OPTIONAL_EXTERNAL):
        if external in dirs:
            continue
        mentioning = []
        for name in sorted(reachable):
            skill_md = dirs[name] / "SKILL.md"
            if external in skill_md.read_text(encoding="utf-8"):
                mentioning.append(name)
        print(f"OK: optional external skill {external} is absent; "
              f"documented by {', '.join(mentioning)}")


def main(argv: list[str] | None = None) -> int:
    """Verify all reachable skills and report the result."""
    del argv
    dirs = skill_directories()
    graph = references(dirs)
    reachable = closure(graph, set(ENTRY_SKILLS) & set(dirs))
    missing = set(ENTRY_SKILLS) - set(dirs)
    if missing:
        print(f"FAIL: entry skills are not installed: {sorted(missing)}")
        return 1
    python_files = 0
    bash_files = 0
    problems: list[str] = []
    for name in sorted(reachable):
        count_py, count_sh, found = check_files(name, dirs[name])
        python_files += count_py
        bash_files += count_sh
        problems.extend(found)
    report_optional_external(dirs, reachable)
    if problems:
        for problem in problems:
            print(f"FAIL: {problem}")
        return 1
    print(f"OK: {len(reachable)} reachable skills checked, "
          f"{python_files} Python files and {bash_files} Bash files parsed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
