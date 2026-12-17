#!/usr/bin/env python3
"""Import Unicode 16 Script and Script_Extensions from pinned regex-syntax."""

from __future__ import annotations

import os
import pathlib
import re
import sys
import tempfile


SCRIPT_RANGES_START = "// BEGIN GENERATED UNICODE SCRIPT-PROPERTY RANGES"
SCRIPT_RANGES_END = "// END GENERATED UNICODE SCRIPT-PROPERTY RANGES"
SCRIPT_LOOKUP_START = "// BEGIN GENERATED UNICODE SCRIPT-PROPERTY LOOKUP"
SCRIPT_LOOKUP_END = "// END GENERATED UNICODE SCRIPT-PROPERTY LOOKUP"
CHAR = r"'(?:\\.|[^'\\])*'"
RANGE = re.compile(rf"\(\s*({CHAR})\s*,\s*({CHAR})\s*\)")
BY_NAME_ENTRY = re.compile(r'\("([^\"]+)",\s*([A-Z_]+)\)')
PROPERTY_VALUE_ENTRY = re.compile(r'\("([^\"]+)",\s*"([^\"]+)"\)')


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


def table_entries(source: str, label: str) -> list[tuple[str, str]]:
    table_start = source.find("pub const BY_NAME")
    array_start = source.find("= &[", table_start)
    array_end = source.find("];", array_start)
    if table_start < 0 or array_start < 0 or array_end < 0:
        raise ValueError(f"could not find {label} BY_NAME table")
    entries = BY_NAME_ENTRY.findall(source[array_start + 4 : array_end])
    if not entries:
        raise ValueError(f"{label} BY_NAME table is empty")
    if len({name for name, _ in entries}) != len(entries):
        raise ValueError(f"{label} BY_NAME table has duplicate names")
    return entries


def extract_ranges(source: str, constant: str, label: str) -> list[tuple[int, int]]:
    declaration_start = source.find(f"pub const {constant}:")
    array_start = source.find("= &[", declaration_start)
    array_end = source.find("];", array_start)
    if declaration_start < 0 or array_start < 0 or array_end < 0:
        raise ValueError(f"missing {label} table {constant}")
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
    if not scalar_ranges:
        raise ValueError(f"empty {label} table {constant}")
    if scalar_ranges != sorted(scalar_ranges):
        raise ValueError(f"{label} ranges for {constant} are not sorted")
    if any(start > end for start, end in scalar_ranges):
        raise ValueError(f"{label} ranges for {constant} are reversed")
    if any(
        scalar_ranges[index][0] <= scalar_ranges[index - 1][1]
        for index in range(1, len(scalar_ranges))
    ):
        raise ValueError(f"{label} ranges for {constant} overlap")
    if any(start < 0 or end > 0x10FFFF for start, end in scalar_ranges):
        raise ValueError(f"{label} ranges for {constant} exceed Unicode")
    return scalar_ranges


def parse_value_aliases(source: str, property_name: str) -> dict[str, str]:
    table = re.search(
        rf'\(\s*"{re.escape(property_name)}"\s*,\s*&\[(.*?)\]\s*,\s*\)',
        source,
        re.DOTALL,
    )
    if table is None:
        raise ValueError(f"could not find {property_name} aliases in property_values.rs")
    aliases: dict[str, str] = {}
    for alias, canonical in PROPERTY_VALUE_ENTRY.findall(table.group(1)):
        previous = aliases.setdefault(alias, canonical)
        if previous != canonical:
            raise ValueError(f"conflicting {property_name} alias {alias}")
    if not aliases:
        raise ValueError(f"{property_name} aliases are empty")
    return aliases


def parse_property(
    table_path: pathlib.Path, property_values: dict[str, str], label: str
) -> tuple[list[int], list[tuple[str, int, int]], int]:
    source = table_path.read_text(encoding="utf-8")
    if "Unicode version: 16.0.0." not in source:
        raise ValueError(f"{label} source must be Unicode 16.0.0")
    tables = table_entries(source, label)
    ranges_by_name: dict[str, list[tuple[int, int]]] = {}
    for canonical, constant in tables:
        ranges_by_name[canonical] = extract_ranges(source, constant, label)

    canonical_names = set(ranges_by_name)
    aliases: dict[str, str] = {}
    for alias, canonical in property_values.items():
        if canonical in canonical_names:
            aliases[alias] = canonical
    for canonical in canonical_names:
        aliases.setdefault(canonical.lower().replace("_", ""), canonical)
    if not aliases:
        raise ValueError(f"no supported {label} aliases found")
    missing = canonical_names - set(aliases.values())
    if missing:
        raise ValueError(f"{label} tables have no property-value aliases: {sorted(missing)}")

    values: list[int] = []
    offsets: dict[str, tuple[int, int]] = {}
    for canonical, _ in tables:
        first = len(values) // 2
        for start, end in ranges_by_name[canonical]:
            values.extend((start, end))
        offsets[canonical] = (first, len(values) // 2)
    alias_ranges = [
        (alias, *offsets[canonical]) for alias, canonical in sorted(aliases.items())
    ]
    return values, alias_ranges, len(tables)


def render_ranges(name: str, values: list[int]) -> str:
    lines = [
        "// Derived from regex-syntax 0.8.12, generated from Unicode 16.0.0.",
        "// Unicode data is Copyright © 1991-2018 Unicode, Inc.",
        "// Its license is reproduced in LICENSE-UNICODE.",
        f"let {name}: i64[{len(values)}] = [",
    ]
    for start in range(0, len(values), 12):
        lines.append("    " + ", ".join(map(str, values[start : start + 12])) + ",")
    lines.append("];\n")
    return "\n".join(lines)


def render_lookup(
    function_name: str, aliases: list[tuple[str, int, int]]
) -> str:
    lines = [
        f"fn {function_name}(name: const u8[:], start: i64, end: i64) -> i64, i64 {{"
    ]
    for alias, first, last in aliases:
        lines.append(
            f'    if unicode_property_component_matches(name, start, end, "{alias}") '
            f"{{ return {first}, {last}; }}"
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
    if len(args) != 4:
        print(
            "usage: generate_unicode_script_properties.py "
            "SCRIPT_RS SCRIPT_EXTENSION_RS PROPERTY_VALUES_RS GOOSE_SOURCE [--check]",
            file=sys.stderr,
        )
        return 2

    try:
        script_path, extension_path, values_path, goose_path = map(pathlib.Path, args)
        values_source = values_path.read_text(encoding="utf-8")
        if "Unicode version: 16.0.0." not in values_source:
            raise ValueError("property-values source must be Unicode 16.0.0")
        script_values = parse_value_aliases(values_source, "Script")
        extension_values = parse_value_aliases(values_source, "Script_Extensions")
        script_ranges, script_aliases, script_count = parse_property(
            script_path, script_values, "Script"
        )
        extension_ranges, extension_aliases, extension_count = parse_property(
            extension_path, extension_values, "Script_Extensions"
        )

        original = goose_path.read_text(encoding="utf-8")
        updated = replace_generated(
            original,
            SCRIPT_RANGES_START,
            SCRIPT_RANGES_END,
            render_ranges("UNICODE_SCRIPT_RANGES", script_ranges)
            + render_ranges("UNICODE_SCRIPT_EXTENSIONS_RANGES", extension_ranges),
        )
        updated = replace_generated(
            updated,
            SCRIPT_LOOKUP_START,
            SCRIPT_LOOKUP_END,
            render_lookup("unicode_script_value_range", script_aliases)
            + render_lookup(
                "unicode_script_extensions_value_range", extension_aliases
            ),
        )
        if check:
            if original != updated:
                print("generated Unicode script-property data is stale", file=sys.stderr)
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
        print(f"Unicode Script import failed: {error}", file=sys.stderr)
        return 1

    print(
        f"{'verified' if check else 'imported'} Unicode 16 Script data: "
        f"{script_count} Script tables/{len(script_aliases)} aliases, "
        f"{extension_count} Script_Extensions tables/{len(extension_aliases)} aliases, "
        f"{len(script_ranges) // 2 + len(extension_ranges) // 2} total ranges"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
