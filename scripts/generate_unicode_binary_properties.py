#!/usr/bin/env python3
"""Import Unicode 16 binary-property ranges and aliases from pinned regex-syntax."""

from __future__ import annotations

import os
import pathlib
import re
import sys
import tempfile


RANGES_START = "// BEGIN GENERATED UNICODE BINARY-PROPERTY RANGES"
RANGES_END = "// END GENERATED UNICODE BINARY-PROPERTY RANGES"
LOOKUP_START = "// BEGIN GENERATED UNICODE BINARY-PROPERTY LOOKUP"
LOOKUP_END = "// END GENERATED UNICODE BINARY-PROPERTY LOOKUP"
CHAR = r"'(?:\\.|[^'\\])*'"
RANGE = re.compile(rf"\(\s*({CHAR})\s*,\s*({CHAR})\s*\)")
BY_NAME_ENTRY = re.compile(r'\("([^\"]+)",\s*([A-Z_]+)\)')
PROPERTY_NAME_ENTRY = re.compile(r'\("([^\"]+)",\s*"([^\"]+)"\)')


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
    if declaration_start < 0:
        raise ValueError(f"missing Unicode binary-property table {constant}")
    next_declaration = source.find("\npub const ", declaration_start + 1)
    if next_declaration < 0:
        next_declaration = len(source)
    declaration = source[declaration_start:next_declaration]
    array_match = re.search(r"=\s*&\s*\[", declaration)
    if array_match is None:
        raise ValueError(f"missing Unicode binary-property table {constant}")
    array_start = declaration_start + array_match.end()
    array_end = source.find("];", array_start)
    if array_end < 0:
        raise ValueError(f"unterminated Unicode binary-property table {constant}")
    ranges = [
        (rust_char(match.group(1)), rust_char(match.group(2)))
        for match in RANGE.finditer(source[array_start:array_end])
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
        raise ValueError(f"empty Unicode binary-property table {constant}")
    if ranges != sorted(ranges) or any(start > end for start, end in ranges):
        raise ValueError(f"binary-property ranges for {constant} are not sorted")
    if any(ranges[index][0] <= ranges[index - 1][1] for index in range(1, len(ranges))):
        raise ValueError(f"binary-property ranges for {constant} overlap")
    if any(start < 0 or end > 0x10FFFF for start, end in ranges):
        raise ValueError(f"binary-property ranges for {constant} exceed Unicode")
    return ranges


def table_entries(source: str, label: str) -> list[tuple[str, str]]:
    table_start = source.find("pub const BY_NAME")
    array_start = source.find("= &[", table_start)
    array_end = source.find("];", array_start)
    if table_start < 0 or array_start < 0 or array_end < 0:
        raise ValueError(f"could not find {label} BY_NAME table")
    entries = BY_NAME_ENTRY.findall(source[array_start + 4 : array_end])
    if not entries:
        raise ValueError(f"{label} BY_NAME table is empty")
    return entries


def parse_tables(
    property_bool_path: pathlib.Path, property_names_path: pathlib.Path
) -> tuple[list[int], list[tuple[str, int, int]], int]:
    bool_source = property_bool_path.read_text(encoding="utf-8")
    names_source = property_names_path.read_text(encoding="utf-8")
    if "Unicode version: 16.0.0." not in bool_source:
        raise ValueError("binary-property source must be Unicode 16.0.0")
    if "Unicode version: 16.0.0." not in names_source:
        raise ValueError("property-name source must be Unicode 16.0.0")

    properties = table_entries(bool_source, "binary property")
    canonical_ranges: dict[str, list[tuple[int, int]]] = {}
    for canonical, constant in properties:
        canonical_ranges[canonical] = extract_ranges(bool_source, constant)

    names_start = names_source.find("pub const PROPERTY_NAMES")
    names_array = names_source.find("= &[", names_start)
    names_end = names_source.find("];", names_array)
    if names_start < 0 or names_array < 0 or names_end < 0:
        raise ValueError("could not find property_names PROPERTY_NAMES table")
    aliases: dict[str, str] = {}
    for alias, canonical in PROPERTY_NAME_ENTRY.findall(
        names_source[names_array + 4 : names_end]
    ):
        if canonical in canonical_ranges:
            aliases[alias] = canonical
    for canonical in canonical_ranges:
        aliases.setdefault(canonical.lower().replace("_", ""), canonical)
    if not aliases:
        raise ValueError("no supported Unicode binary-property aliases found")

    values: list[int] = []
    offsets: dict[str, tuple[int, int]] = {}
    for canonical, _ in properties:
        first = len(values) // 2
        for start, end in canonical_ranges[canonical]:
            values.extend((start, end))
        offsets[canonical] = (first, len(values) // 2)
    alias_ranges = [
        (alias, *offsets[canonical]) for alias, canonical in sorted(aliases.items())
    ]
    return values, alias_ranges, len(properties)


def render_ranges(values: list[int]) -> str:
    lines = [
        "// Derived from regex-syntax 0.8.12, generated from Unicode 16.0.0.",
        "// Unicode data is Copyright © 1991-2018 Unicode, Inc.",
        "// Its license is reproduced in LICENSE-UNICODE.",
        f"let UNICODE_BINARY_PROPERTY_RANGES: i64[{len(values)}] = [",
    ]
    for start in range(0, len(values), 12):
        lines.append("    " + ", ".join(map(str, values[start : start + 12])) + ",")
    lines.append("];\n")
    return "\n".join(lines)


def render_lookup(aliases: list[tuple[str, int, int]]) -> str:
    lines = ["fn unicode_binary_property_range(name: const u8[:]) -> i64, i64 {"]
    for alias, start, end in aliases:
        lines.append(
            f'    if unicode_property_component_matches(name, 0, name.len, "{alias}") '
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
            "usage: generate_unicode_binary_properties.py "
            "PROPERTY_BOOL_RS PROPERTY_NAMES_RS GOOSE_SOURCE [--check]",
            file=sys.stderr,
        )
        return 2

    try:
        bool_path, names_path, goose_path = map(pathlib.Path, args)
        values, aliases, property_count = parse_tables(bool_path, names_path)
        original = goose_path.read_text(encoding="utf-8")
        updated = replace_generated(
            original, RANGES_START, RANGES_END, render_ranges(values)
        )
        updated = replace_generated(
            updated, LOOKUP_START, LOOKUP_END, render_lookup(aliases)
        )
        if check:
            if original != updated:
                print("generated Unicode binary-property data is stale", file=sys.stderr)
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
        print(f"Unicode binary-property import failed: {error}", file=sys.stderr)
        return 1

    print(
        f"{'verified' if check else 'imported'} {len(values) // 2} Unicode 16 ranges "
        f"across {property_count} binary-property tables and {len(aliases)} aliases"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
