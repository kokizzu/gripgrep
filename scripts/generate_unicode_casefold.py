#!/usr/bin/env python3
"""Import the pinned regex-syntax simple case-fold table into Goose source."""

from __future__ import annotations

import pathlib
import re
import sys
import os
import tempfile


START = "// BEGIN GENERATED UNICODE CASE-FOLD TABLE"
END = "// END GENERATED UNICODE CASE-FOLD TABLE"
UPPERCASE_START = "// BEGIN GENERATED UNICODE UPPERCASE TABLE"
UPPERCASE_END = "// END GENERATED UNICODE UPPERCASE TABLE"
ROW = re.compile(r"^\s+\('((?:\\.|[^'])*)', &\[(.*?)\]\),$")
CHAR = re.compile(r"'(?:\\.|[^'])+'")
RANGE = re.compile(r"\(\s*('(?:\\.|[^'\\])*')\s*,\s*('(?:\\.|[^'\\])*')\s*\)")


def rust_char(value: str) -> int:
    if not value.startswith("\\"):
        if len(value) != 1:
            raise ValueError(f"invalid Rust character literal: {value!r}")
        return ord(value)
    if value.startswith("\\u{") and value.endswith("}"):
        return int(value[3:-1].replace("_", ""), 16)
    escapes = {"\\0": 0, "\\t": 9, "\\n": 10, "\\r": 13, "\\\\": 92, "\\'": 39}
    if value in escapes:
        return escapes[value]
    if value.startswith("\\x") and len(value) == 4:
        return int(value[2:], 16)
    raise ValueError(f"unsupported Rust character escape: {value!r}")


def parse_table(path: pathlib.Path) -> list[tuple[int, int]]:
    pairs: list[tuple[int, int]] = []
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = ROW.match(line)
        if not match:
            continue
        key = rust_char(match.group(1))
        values = match.group(2)
        variants = [rust_char(token[1:-1]) for token in CHAR.findall(values)]
        if not variants:
            raise ValueError(f"missing fold variants at {path}:{line_number}")
        pairs.extend((key, variant) for variant in variants)
    if not pairs:
        raise ValueError(f"no case-fold rows found in {path}")
    if pairs != sorted(pairs):
        raise ValueError("case-fold pairs must be sorted by codepoint")
    return pairs


def parse_uppercase_ranges(path: pathlib.Path) -> list[tuple[int, int]]:
    source = path.read_text(encoding="utf-8")
    declaration = re.search(
        r"pub const UPPERCASE:[\s\S]*?=\s*&\[([\s\S]*?)\];", source
    )
    if declaration is None:
        raise ValueError(f"could not find the Unicode UPPERCASE property in {path}")
    ranges = [
        (rust_char(match.group(1)[1:-1]), rust_char(match.group(2)[1:-1]))
        for match in RANGE.finditer(declaration.group(1))
    ]
    if not ranges or ranges[0] != (ord("A"), ord("Z")):
        raise ValueError("Unicode UPPERCASE property table is missing its ASCII range")
    if ranges != sorted(ranges) or any(start > end for start, end in ranges):
        raise ValueError("Unicode UPPERCASE ranges must be sorted and non-empty")
    if any(ranges[index][0] <= ranges[index - 1][1] for index in range(1, len(ranges))):
        raise ValueError("Unicode UPPERCASE ranges overlap")
    return ranges


def render(pairs: list[tuple[int, int]]) -> str:
    values = [value for pair in pairs for value in pair]
    lines = [
        f"// Derived from regex-syntax 0.8.12, generated from Unicode 16.0.0.",
        "// Unicode data is Copyright © 1991-2018 Unicode, Inc.",
        "// Its license is reproduced in LICENSE-UNICODE.",
        f"let UNICODE_CASEFOLD_PAIRS: i64[{len(values)}] = [",
    ]
    for start in range(0, len(values), 12):
        lines.append("    " + ", ".join(str(value) for value in values[start : start + 12]) + ",")
    lines.append("];\n")
    return "\n".join(lines)


def render_uppercase(ranges: list[tuple[int, int]]) -> str:
    values = [value for item in ranges for value in item]
    lines = [
        "// Derived from regex-syntax 0.8.12, generated from Unicode 16.0.0.",
        "// Unicode data is Copyright © 1991-2018 Unicode, Inc.",
        "// Its license is reproduced in LICENSE-UNICODE.",
        f"let UNICODE_UPPERCASE_RANGES: i64[{len(values)}] = [",
    ]
    for start in range(0, len(values), 12):
        lines.append("    " + ", ".join(str(value) for value in values[start : start + 12]) + ",")
    lines.append("];\n")
    return "\n".join(lines)


def replace_generated(source: str, start_marker: str, end_marker: str, contents: str) -> str:
    start = source.find(start_marker)
    end = source.find(end_marker)
    if start < 0 or end < start:
        raise ValueError(f"Goose source is missing generated section {start_marker}")
    start += len(start_marker)
    return source[:start] + "\n" + contents + source[end:]


def main() -> int:
    if len(sys.argv) != 4:
        print(
            "usage: generate_unicode_casefold.py SOURCE_CASE_FOLDING_SIMPLE_RS "
            "SOURCE_PROPERTY_BOOL_RS GOOSE_SOURCE",
            file=sys.stderr,
        )
        return 2
    casefold_path, properties_path, goose_path = map(pathlib.Path, sys.argv[1:])
    pairs = parse_table(casefold_path)
    uppercase_ranges = parse_uppercase_ranges(properties_path)
    goose = goose_path.read_text(encoding="utf-8")
    updated = replace_generated(goose, START, END, render(pairs))
    updated = replace_generated(updated, UPPERCASE_START, UPPERCASE_END, render_uppercase(uppercase_ranges))
    temporary_path: pathlib.Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=goose_path.parent, delete=False
        ) as staged:
            temporary_path = pathlib.Path(staged.name)
            staged.write(updated)
            staged.flush()
            os.fsync(staged.fileno())
        os.chmod(temporary_path, goose_path.stat().st_mode & 0o777)
        os.replace(temporary_path, goose_path)
    finally:
        if temporary_path is not None and temporary_path.exists():
            temporary_path.unlink()
    print(
        f"imported {len(pairs)} Unicode simple case-fold pairs and "
        f"{len(uppercase_ranges)} uppercase ranges into {goose_path}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
