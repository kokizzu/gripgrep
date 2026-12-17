#!/usr/bin/env python3
"""Generate Goose file-type rules from ripgrep's pinned default type table."""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import tempfile
from pathlib import Path


DEFAULT_REF = "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f"
FUNCTION_START = "fn add_default_file_types(options: SearchOptions&) {"
FUNCTION_END = "\nfn clear_file_type("


def skip_space(source: str, index: int) -> int:
    while index < len(source) and source[index].isspace():
        index += 1
    return index


def skip_trivia(source: str, index: int) -> int:
    while True:
        index = skip_space(source, index)
        if source.startswith("//", index):
            newline = source.find("\n", index + 2)
            index = len(source) if newline < 0 else newline + 1
        elif source.startswith("/*", index):
            end = source.find("*/", index + 2)
            if end < 0:
                raise ValueError("unterminated comment in DEFAULT_TYPES")
            index = end + 2
        else:
            return index


def parse_string(source: str, index: int) -> tuple[str, int]:
    if index >= len(source) or source[index] != '"':
        raise ValueError(f"expected a Rust string at byte {index}")
    end = index + 1
    while end < len(source):
        if source[end] == "\\":
            raise ValueError("default type strings gained an escape; update the Rust string parser")
        if source[end] == '"':
            return source[index + 1:end], end + 1
        end += 1
    raise ValueError(f"unterminated Rust string at byte {index}")


def parse_string_array(source: str, index: int) -> tuple[list[str], int]:
    if source[index:index + 2] != "&[":
        raise ValueError(f"expected a Rust string slice at byte {index}")
    index += 2
    values: list[str] = []
    while True:
        index = skip_trivia(source, index)
        if index >= len(source):
            raise ValueError("unterminated Rust string slice")
        if source[index] == "]":
            return values, index + 1
        if source[index] == ",":
            index += 1
            continue
        value, index = parse_string(source, index)
        values.append(value)


def parse_default_types(source: str) -> list[tuple[str, str]]:
    declaration = re.search(
        r"pub\(crate\)\s+const\s+DEFAULT_TYPES\b[\s\S]*?=\s*&\[",
        source,
    )
    if declaration is None:
        raise ValueError("could not find DEFAULT_TYPES in pinned ripgrep source")

    entries: list[tuple[str, str]] = []
    index = declaration.end()
    groups = 0
    while True:
        index = skip_trivia(source, index)
        while index < len(source) and source[index] == ",":
            index = skip_trivia(source, index + 1)
        if index >= len(source):
            raise ValueError("unterminated DEFAULT_TYPES table")
        if source[index] == "]":
            break
        if source[index] != "(":
            raise ValueError(f"unexpected DEFAULT_TYPES syntax at byte {index}")
        index = skip_trivia(source, index + 1)
        names, index = parse_string_array(source, index)
        index = skip_trivia(source, index)
        if index >= len(source) or source[index] != ",":
            raise ValueError(f"expected a comma after type aliases at byte {index}")
        patterns, index = parse_string_array(source, skip_trivia(source, index + 1))
        index = skip_trivia(source, index)
        if index >= len(source) or source[index] != ")":
            raise ValueError(f"expected the end of a type group at byte {index}")
        index += 1
        if not names or not patterns:
            raise ValueError("DEFAULT_TYPES contains an empty alias or pattern list")
        groups += 1
        entries.extend((name, pattern) for name in names for pattern in patterns)

    if groups != 224 or len({name for name, _ in entries}) != 231:
        raise ValueError(
            "pinned default type table changed unexpectedly: "
            f"found {groups} groups and {len({name for name, _ in entries})} names"
        )
    return sorted(entries)


def render_function(entries: list[tuple[str, str]]) -> str:
    lines = [FUNCTION_START]
    lines.extend(
        f'    add_file_type_rule(options, "{name}", "{pattern}");'
        for name, pattern in entries
    )
    lines.append("}")
    return "\n".join(lines)


def replace_function(source: str, generated: str) -> str:
    start = source.find(FUNCTION_START)
    if start < 0:
        raise ValueError("could not find add_default_file_types in Goose source")
    end = source.find(FUNCTION_END, start)
    if end < 0:
        raise ValueError("could not find the end of add_default_file_types")
    return source[:start] + generated + source[end:]


def rust_source(ref: str, root: Path) -> str:
    result = subprocess.run(
        ["git", "show", f"{ref}:crates/ignore/src/default_types.rs"],
        cwd=root,
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout


def atomic_write(path: Path, contents: str) -> None:
    temporary: str | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=path.parent, prefix=f".{path.name}.", delete=False
        ) as output:
            temporary = output.name
            output.write(contents)
            output.flush()
            os.fsync(output.fileno())
        os.chmod(temporary, path.stat().st_mode)
        os.replace(temporary, path)
    finally:
        if temporary is not None and os.path.exists(temporary):
            os.unlink(temporary)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ref", default=DEFAULT_REF)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--write", action="store_true")
    action.add_argument("--check", action="store_true")
    args = parser.parse_args()

    root = Path(__file__).resolve().parent.parent
    target = root / "src/gripgrep.goose"
    upstream = rust_source(args.ref, root)
    entries = parse_default_types(upstream)
    expected = replace_function(target.read_text(encoding="utf-8"), render_function(entries))
    if args.check:
        if target.read_text(encoding="utf-8") != expected:
            raise SystemExit("Goose file-type defaults differ from the pinned ripgrep table; run make generate-upstream-default-types")
        print(f"Verified {len({name for name, _ in entries})} names and {len(entries)} alias/pattern rules from {args.ref}.")
        return 0
    atomic_write(target, expected)
    print(f"Generated {len({name for name, _ in entries})} names and {len(entries)} alias/pattern rules from {args.ref}.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, subprocess.CalledProcessError, ValueError) as error:
        raise SystemExit(f"default file-type generation failed: {error}")
