#!/usr/bin/env python3
"""Check backlog file coverage using only the Python standard library.

This verifies paths, not feature completion, runtime behavior, or test coverage.
"""

from __future__ import annotations

import argparse
from collections import Counter
import csv
from pathlib import Path, PurePosixPath
import sys

FIELDS = ["role", "backlog_path", "repository_path", "type", "module", "purpose"]
ROLES = ("Resident", "First Responder", "Shelter Manager")
TYPES = {"Core", "Config", "Model", "Service", "Screen", "Widget", "Backend", "Test", "Asset"}


def _safe_path(root: Path, value: str) -> bool:
    path = PurePosixPath(value)
    if not value or "\\" in value or path.is_absolute() or ".." in path.parts:
        return False
    try:
        (root / value).resolve().relative_to(root.resolve())
    except (OSError, ValueError):
        return False
    return path.as_posix() == value and value != "."


def validate_manifest(
    root: Path, manifest: Path
) -> tuple[list[dict[str, str]], list[str]]:
    """Return inventory rows and errors without changing any repository files."""
    try:
        with manifest.open(encoding="utf-8", newline="") as handle:
            reader = csv.DictReader(handle)
            if reader.fieldnames != FIELDS:
                return [], [f"Inventory columns must be: {', '.join(FIELDS)}"]
            rows = list(reader)
    except (OSError, UnicodeError, csv.Error) as error:
        return [], [f"Cannot read inventory: {error}"]

    if not rows:
        return [], ["Inventory has no source-file entries."]

    errors = []
    seen = set()
    mappings = {}
    for number, row in enumerate(rows, start=2):
        prefix = f"Inventory row {number}"
        if set(row) != set(FIELDS) or any(not value for value in row.values()):
            errors.append(f"{prefix}: every column must have exactly one value.")
            continue
        if row["role"] not in ROLES:
            errors.append(f"{prefix}: unknown role {row['role']!r}.")
        if row["type"] not in TYPES:
            errors.append(f"{prefix}: unknown source type {row['type']!r}.")

        backlog_path = row["backlog_path"]
        repository_path = row["repository_path"]
        if not all(_safe_path(root, value) for value in (backlog_path, repository_path)):
            errors.append(f"{prefix}: paths must stay inside the repository.")
            continue

        key = (row["role"], backlog_path)
        if key in seen:
            errors.append(f"{prefix}: duplicate source entry for {key}.")
        seen.add(key)
        if backlog_path in mappings and mappings[backlog_path] != repository_path:
            errors.append(f"{prefix}: shared source has inconsistent repository paths.")
        mappings[backlog_path] = repository_path

        if not (root / repository_path).is_file():
            errors.append(f"{prefix}: missing file {repository_path}.")
        if backlog_path != repository_path and (root / backlog_path).exists():
            errors.append(f"{prefix}: legacy path exists alongside its mapped file.")

    return rows, errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args(argv)
    rows, errors = validate_manifest(args.root, args.root / "docs/source-files.csv")
    if errors:
        for error in errors:
            print(f"ERROR: {error}", file=sys.stderr)
        return 1

    unique_paths = {row["backlog_path"] for row in rows}
    renamed = {
        row["backlog_path"] for row in rows
        if row["backlog_path"] != row["repository_path"]
    }
    counts = Counter(row["role"] for row in rows)
    print(f"OK: {len(unique_paths)} unique source paths covered; {len(renamed)} mapped renames.")
    for role in ROLES:
        print(f"  {role}: {counts[role]} / {counts[role]} listed paths present")
    print("Path coverage only: this does not establish feature or Android acceptance.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
