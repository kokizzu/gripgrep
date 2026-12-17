#!/usr/bin/env python3
"""Import Unicode 16 General_Category ranges from pinned regex-syntax."""

from __future__ import annotations

import os
import pathlib
import re
import sys
import tempfile


RANGES_START = "// BEGIN GENERATED UNICODE GENERAL-CATEGORY RANGES"
RANGES_END = "// END GENERATED UNICODE GENERAL-CATEGORY RANGES"
LOOKUP_START = "// BEGIN GENERATED UNICODE GENERAL-CATEGORY LOOKUP"
LOOKUP_END = "// END GENERATED UNICODE GENERAL-CATEGORY LOOKUP"
CHAR = r"'(?:\\.|[^'\\])*'"
RANGE = re.compile(rf"\(\s*({CHAR})\s*,\s*({CHAR})\s*\)")
BY_NAME_ENTRY = re.compile(r'\("([^"]+)",\s*([A-Z_]+)\)')
PROPERTY_VALUE_ENTRY = re.compile(r'\("([^"]+)",\s*"([^"]+)"\)')


def rust_char(value: str) -> int:
    body = value[1:-1]
    if not body.startswith("\\"):
        if len(body) != 1:
            raise ValueError(f"invalid Rust character literal: {value!r}")
        return ord(body)
    if body.startswith("\\u{") and body.endswith("}"):
        return int(body[3:-1].replace("_", ""), 16)
    escapes = {"\\0": 0, "\\t": 9, "\\n": 10, "\\r": 13, "\\\\": 92, "\\'": 39}
    if body in escapes:
        return escapes[body]
    if body.startswith("\\x") and len(body) == 4:
        return int(body[2:], 16)
    raise ValueError(f"unsupported Rust character escape: {value!r}")


def extract_ranges(source: str, constant: str) -> list[tuple[int, int]]:
    declaration_start = source.find(f"pub const {constant}:")
    array_start = source.find("= &[", declaration_start)
    array_end = source.find("];", array_start)
    if declaration_start < 0 or array_start < 0 or array_end < 0:
        raise ValueError(f"missing Unicode General_Category table {constant}")
    ranges = [
        (rust_char(match.group(1)), rust_char(match.group(2)))
        for match in RANGE.finditer(source[array_start + 4 : array_end])
    ]
    scalar_ranges: list[tuple[int, int]] = []
    for start, end in ranges:
        if start <= 0xDFFF and end >= 0xD800:
            if start < 0xD800:
                scalar_ranges.append((start, 0xD7FF))
            if end > 0xDFFF:
                scalar_ranges.append((0xE000, end))
        else:
            scalar_ranges.append((start, end))
    ranges = scalar_ranges
    if not ranges:
        raise ValueError(f"empty Unicode General_Category table {constant}")
    if ranges != sorted(ranges) or any(start > end for start, end in ranges):
        raise ValueError(f"General_Category ranges for {constant} are not sorted")
    if any(ranges[index][0] <= ranges[index - 1][1] for index in range(1, len(ranges))):
        raise ValueError(f"General_Category ranges for {constant} overlap")
    if any(start < 0 or end > 0x10FFFF for start, end in ranges):
        raise ValueError(f"General_Category ranges for {constant} exceed Unicode")
    return ranges


def parse_tables(
    general_category_path: pathlib.Path, property_values_path: pathlib.Path
) -> tuple[list[int], list[tuple[str, int, int]], int]:
    general_source = general_category_path.read_text(encoding="utf-8")
    values_source = property_values_path.read_text(encoding="utf-8")
    if "Unicode version: 16.0.0." not in general_source:
        raise ValueError("General_Category source must be Unicode 16.0.0")

    by_name_start = general_source.find("pub const BY_NAME")
    by_name_array = general_source.find("= &[", by_name_start)
    by_name_end = general_source.find("];", by_name_array)
    if by_name_start < 0 or by_name_array < 0 or by_name_end < 0:
        raise ValueError("could not find the General_Category BY_NAME table")
    categories = BY_NAME_ENTRY.findall(general_source[by_name_array + 4 : by_name_end])
    if not categories:
        raise ValueError("General_Category BY_NAME table is empty")

    canonical_to_constant = {name: constant for name, constant in categories}
    category_ranges: dict[str, list[tuple[int, int]]] = {}
    for _, constant in categories:
        category_ranges[constant] = extract_ranges(general_source, constant)

    aliases_start = values_source.find('"General_Category"')
    aliases_array = values_source.find("&[", aliases_start)
    aliases_end = values_source.find("],", aliases_array)
    if aliases_start < 0 or aliases_array < 0 or aliases_end < 0:
        raise ValueError("could not find General_Category aliases in property_values.rs")
    aliases: dict[str, str] = {}
    for alias, canonical in PROPERTY_VALUE_ENTRY.findall(
        values_source[aliases_array + 2 : aliases_end]
    ):
        constant = canonical_to_constant.get(canonical)
        if constant is not None:
            aliases[alias] = constant
    for canonical, constant in categories:
        aliases.setdefault(canonical.lower().replace("_", ""), constant)
    if not aliases:
        raise ValueError("no supported General_Category aliases found")

    values: list[int] = []
    category_offsets: dict[str, tuple[int, int]] = {}
    for _, constant in categories:
        first = len(values) // 2
        for start, end in category_ranges[constant]:
            values.extend((start, end))
        category_offsets[constant] = (first, len(values) // 2)

    alias_ranges = [
        (alias, *category_offsets[constant])
        for alias, constant in sorted(aliases.items())
    ]
    return values, alias_ranges, len(category_ranges)


def render_ranges(values: list[int]) -> str:
    lines = [
        "// Derived from regex-syntax 0.8.12, generated from Unicode 16.0.0.",
        "// Unicode data is Copyright © 1991-2018 Unicode, Inc.",
        "// Its license is reproduced in LICENSE-UNICODE.",
        f"let UNICODE_GENERAL_CATEGORY_RANGES: i64[{len(values)}] = [",
    ]
    for start in range(0, len(values), 12):
        lines.append("    " + ", ".join(map(str, values[start : start + 12])) + ",")
    lines.append("];\n")
    return "\n".join(lines)


def render_lookup(aliases: list[tuple[str, int, int]]) -> str:
    lines = [
        "fn unicode_general_category_range(name: const u8[:]) -> i64, i64 {"
    ]
    for alias, start, end in aliases:
        lines.append(
            f'    if unicode_property_name_matches(name, "{alias}") '
            f"{{ return {start}, {end}; }}"
        )
    lines.extend(["    return -1, -1;", "}"])
    return "\n".join(lines) + "\n"


def replace_generated(source: str, start_marker: str, end_marker: str, text: str) -> str:
    start = source.find(start_marker)
    end = source.find(end_marker)
    if start < 0 or end < start:
        raise ValueError(f"Goose source is missing generated section {start_marker}")
    start += len(start_marker)
    return source[:start] + "\n" + text + source[end:]


def main() -> int:
    args = sys.argv[1:]
    check = False
    if args and args[-1] == "--check":
        check = True
        args.pop()
    if len(args) != 3:
        print(
            "usage: generate_unicode_general_categories.py "
            "GENERAL_CATEGORY_RS PROPERTY_VALUES_RS GOOSE_SOURCE [--check]",
            file=sys.stderr,
        )
        return 2

    try:
        general_path, values_path, goose_path = map(pathlib.Path, args)
        values, aliases, category_count = parse_tables(general_path, values_path)
        original = goose_path.read_text(encoding="utf-8")
        updated = replace_generated(
            original, RANGES_START, RANGES_END, render_ranges(values)
        )
        updated = replace_generated(
            updated, LOOKUP_START, LOOKUP_END, render_lookup(aliases)
        )
        if check:
            if original != updated:
                print("generated Unicode General_Category data is stale", file=sys.stderr)
                return 1
        else:
            temporary: pathlib.Path | None = None
            try:
                with tempfile.NamedTemporaryFile(
                    mode="w", encoding="utf-8", dir=goose_path.parent, delete=False
                ) as staged:
                    temporary = pathlib.Path(staged.name)
                    staged.write(updated)
                    staged.flush()
                    os.fsync(staged.fileno())
                os.chmod(temporary, goose_path.stat().st_mode & 0o777)
                os.replace(temporary, goose_path)
            finally:
                if temporary is not None and temporary.exists():
                    temporary.unlink()
    except (OSError, ValueError) as error:
        print(f"Unicode General_Category import failed: {error}", file=sys.stderr)
        return 1

    print(
        f"{'verified' if check else 'imported'} {len(values) // 2} Unicode 16 ranges "
        f"across {category_count} General_Category tables"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
