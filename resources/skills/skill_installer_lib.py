#!/usr/bin/env python3
"""Validation and de-duplication helpers for installed WorkBuddy skills."""

from __future__ import annotations

import argparse
import hashlib
import os
import sys
from collections import defaultdict
from collections.abc import Sequence
from pathlib import Path

_CHUNK_SIZE = 1024 * 1024


def read_frontmatter(skill_md: Path) -> dict[str, str]:
    """Read the simple top-level YAML frontmatter of a SKILL.md file."""
    text = skill_md.read_text(encoding="utf-8")
    if not text.startswith("---\n"):
        message = f"{skill_md} does not start with YAML frontmatter"
        raise ValueError(message)
    end = text.find("\n---", 4)
    if end < 0:
        message = f"{skill_md} has no closing frontmatter delimiter"
        raise ValueError(message)
    result: dict[str, str] = {}
    for line in text[4:end].splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or ":" not in stripped:
            continue
        key, value = stripped.split(":", 1)
        result[key.strip()] = value.strip()
    return result


def validate_skill_dir(directory: Path) -> str:
    """Validate a skill directory and return its declared name."""
    if not directory.is_dir():
        message = f"skill directory is missing: {directory}"
        raise ValueError(message)
    skill_md = directory / "SKILL.md"
    if not skill_md.is_file():
        message = f"SKILL.md is missing in {directory}"
        raise ValueError(message)
    frontmatter = read_frontmatter(skill_md)
    for key in ("name", "description"):
        if not frontmatter.get(key):
            message = f"{key} is missing in {skill_md}"
            raise ValueError(message)
    return frontmatter["name"]


def file_digest(path: Path) -> str:
    """Return the SHA-256 digest of a regular file."""
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while True:
            chunk = stream.read(_CHUNK_SIZE)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def regular_files(directory: Path) -> list[Path]:
    """List non-empty regular files below a directory without links."""
    found: list[Path] = []
    for path in directory.rglob("*"):
        if not path.is_file() or path.is_symlink() or path.stat().st_size == 0:
            continue
        found.append(path)
    return found


def dedupe_skill_dir(directory: Path) -> int:
    """Hard-link or symlink duplicate files inside one skill directory."""
    groups: dict[tuple[int, str], list[Path]] = defaultdict(list)
    for path in regular_files(directory):
        key = (path.stat().st_size, file_digest(path))
        groups[key].append(path)
    replaced = 0
    for paths in groups.values():
        if len(paths) < 2:
            continue
        keeper = paths[0]
        for duplicate in paths[1:]:
            duplicate.unlink()
            try:
                os.link(keeper, duplicate)
            except OSError:
                duplicate.symlink_to(keeper.resolve())
            replaced += 1
    return replaced


def verify_skill_dir(directory: Path) -> str:
    """Validate a skill and reject unlinked duplicate file contents."""
    name = validate_skill_dir(directory)
    groups: dict[tuple[int, str], list[Path]] = defaultdict(list)
    for path in regular_files(directory):
        key = (path.stat().st_size, file_digest(path))
        groups[key].append(path)
    for paths in groups.values():
        for index, first in enumerate(paths):
            for second in paths[index + 1:]:
                if os.stat(first).st_ino != os.stat(second).st_ino:
                    message = f"unlinked duplicate files in {directory}"
                    raise ValueError(message)
    return name


def build_parser() -> argparse.ArgumentParser:
    """Build the command-line parser."""
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)
    for command in ("validate", "dedupe", "verify"):
        child = subparsers.add_parser(command)
        child.add_argument("directory")
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    """Run one helper command."""
    args = build_parser().parse_args(argv)
    directory = Path(str(args.directory))
    try:
        if args.command == "validate":
            print(validate_skill_dir(directory))
        elif args.command == "dedupe":
            print(f"deduped {dedupe_skill_dir(directory)} file(s)")
        else:
            print(f"OK: {verify_skill_dir(directory)}")
    except (OSError, ValueError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
