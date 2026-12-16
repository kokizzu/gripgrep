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
ROW = re.compile(r"^\s+\('((?:\\.|[^'])*)', &\[(.*?)\]\),$")
CHAR = re.compile(r"'(?:\\.|[^'])+'")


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


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: generate_unicode_casefold.py SOURCE_CASE_FOLDING_SIMPLE_RS GOOSE_SOURCE", file=sys.stderr)
        return 2
    source_path, goose_path = map(pathlib.Path, sys.argv[1:])
    pairs = parse_table(source_path)
    goose = goose_path.read_text(encoding="utf-8")
    start = goose.find(START)
    end = goose.find(END)
    if start < 0 or end < start:
        raise ValueError(f"{goose_path} is missing generated table markers")
    start += len(START)
    updated = goose[:start] + "\n" + render(pairs) + goose[end:]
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
    print(f"imported {len(pairs)} Unicode simple case-fold pairs into {goose_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
