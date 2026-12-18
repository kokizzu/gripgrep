#!/usr/bin/env python3
"""Generate Goose lookup tables from the pinned ripgrep encoding decoder."""

from __future__ import annotations

import argparse
import base64
import os
import re
import subprocess
import tempfile
from pathlib import Path
from typing import Iterable, Iterator


SINGLE_BYTE_KINDS = (
    "WINDOWS_1250", "WINDOWS_1251", "WINDOWS_1252", "WINDOWS_1253",
    "WINDOWS_1254", "WINDOWS_1255", "WINDOWS_1256", "WINDOWS_1257",
    "WINDOWS_1258", "WINDOWS_874", "IBM866", "ISO_8859_2", "ISO_8859_3",
    "ISO_8859_4", "ISO_8859_5", "ISO_8859_6", "ISO_8859_7", "ISO_8859_8",
    "ISO_8859_8_I", "ISO_8859_10", "ISO_8859_13", "ISO_8859_14",
    "ISO_8859_15", "ISO_8859_16", "MACINTOSH", "KOI8_R", "KOI8_U",
    "X_MAC_CYRILLIC", "X_USER_DEFINED",
)

ENCODING_KIND_IDS = {
    "UTF_8": 2,
    "UTF_16LE": 3,
    "UTF_16BE": 4,
    "SHIFT_JIS": 6,
    "EUC_JP": 7,
    "WINDOWS_1250": 8,
    "WINDOWS_1251": 9,
    "WINDOWS_1252": 10,
    "WINDOWS_1253": 11,
    "WINDOWS_1254": 12,
    "WINDOWS_1255": 13,
    "WINDOWS_1256": 14,
    "WINDOWS_1257": 15,
    "WINDOWS_1258": 16,
    "WINDOWS_874": 17,
    "IBM866": 18,
    "ISO_8859_2": 19,
    "ISO_8859_3": 20,
    "ISO_8859_4": 21,
    "ISO_8859_5": 22,
    "ISO_8859_6": 23,
    "ISO_8859_7": 24,
    "ISO_8859_8": 25,
    "ISO_8859_8_I": 26,
    "ISO_8859_10": 27,
    "ISO_8859_13": 28,
    "ISO_8859_14": 29,
    "ISO_8859_15": 30,
    "ISO_8859_16": 31,
    "GBK": 32,
    "GB18030": 33,
    "BIG5": 34,
    "EUC_KR": 35,
    "ISO_2022_JP": 36,
    "MACINTOSH": 37,
    "KOI8_R": 38,
    "KOI8_U": 39,
    "X_MAC_CYRILLIC": 40,
    "X_USER_DEFINED": 41,
    "REPLACEMENT": -1,
}


def parse_labels(path: Path) -> dict[str, str]:
    labels: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        match = re.fullmatch(r'GG_ENCODING_LABEL\(([A-Z0-9_]+), "([^"]+)"\)', line.strip())
        if match and match.group(1) != "REPLACEMENT":
            labels.setdefault(match.group(1), match.group(2))
    return labels


def parse_label_entries(path: Path) -> list[tuple[str, str]]:
    entries: list[tuple[str, str]] = []
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = re.fullmatch(r'GG_ENCODING_LABEL\(([A-Z0-9_]+), "([^"]+)"\)', line.strip())
        if match is None:
            if line.startswith("GG_ENCODING_LABEL("):
                raise RuntimeError(f"{path}:{line_number}: malformed encoding label")
            continue
        kind, label = match.groups()
        if kind not in ENCODING_KIND_IDS:
            raise RuntimeError(f"{path}:{line_number}: unknown encoding kind {kind}")
        entries.append((kind, label))
    if len(entries) != 228:
        raise RuntimeError(f"expected 228 encoding labels, found {len(entries)}")
    if len({label for _, label in entries}) != len(entries):
        raise RuntimeError("encoding label table contains duplicate labels")
    return entries


def decode_records(
    reference: Path,
    label: str,
    records: Iterable[bytes],
    count: int,
    fixture: Path,
) -> Iterator[list[int]]:
    raw = b"".join(record + b"\0" for record in records)
    fixture.write_bytes(raw)
    command = [
        str(reference), "--no-heading", "--no-filename", "--passthru", "--null-data",
        "--text", "--fixed-strings", "--encoding", label, "--", "GRIPGREP_TABLE_SENTINEL", str(fixture),
    ]
    result = subprocess.run(command, check=False, capture_output=True)
    if result.returncode not in (0, 1):
        raise RuntimeError(f"ripgrep failed for {label} with status {result.returncode}: {result.stderr[:500]!r}")
    if result.stderr:
        raise RuntimeError(f"ripgrep wrote stderr for {label}: {result.stderr[:500]!r}")

    output = result.stdout
    offset = 0
    for _ in range(count):
        end = output.find(b"\0", offset)
        if end < 0:
            raise RuntimeError(f"ripgrep returned too few NUL-delimited records for {label}")
        try:
            text = output[offset:end].decode("utf-8")
        except UnicodeDecodeError as error:
            raise RuntimeError(f"ripgrep returned invalid UTF-8 for {label}: {error}") from error
        yield [ord(character) for character in text]
        offset = end + 1
    if offset != len(output):
        raise RuntimeError(f"ripgrep returned extra output for {label}: {len(output) - offset} bytes")


def append_u24(output: bytearray, value: int, name: str) -> None:
    if value < 0 or value > 0x1FFFFF:
        raise RuntimeError(f"table value does not fit in 21 bits ({name}): {value}")
    output.extend((value & 0xFF, (value >> 8) & 0xFF, (value >> 16) & 0x1F))


def append_mapping(output: bytearray, mapping: list[int], name: str) -> None:
    if not mapping or len(mapping) > 2:
        raise RuntimeError(f"unexpected mapping width for {name}: {mapping!r}")
    first = mapping[0]
    second = mapping[1] if len(mapping) == 2 else 0
    append_u24(output, first, name)
    append_u24(output, second, name)


def pair_records(sequences: Iterable[bytes]) -> list[bytes]:
    return list(sequences)


def make_tables(reference: Path, labels_path: Path, upstream_ref: str) -> str:
    labels = parse_labels(labels_path)
    label_entries = parse_label_entries(labels_path)
    table_bytes = bytearray()
    metadata: list[tuple[str, int, int]] = []

    with tempfile.TemporaryDirectory(prefix="gripgrep-encoding-tables.") as temp_dir:
        fixture = Path(temp_dir) / "records.bin"
        for kind in SINGLE_BYTE_KINDS:
            if kind not in labels:
                raise RuntimeError(f"no encoding label found for {kind}")
            name = f"ENCODING_SINGLE_BYTES_{kind}"
            offset = len(table_bytes)
            mappings = decode_records(
                reference, labels[kind], (bytes((value,)) for value in range(0x80, 0x100)),
                128, fixture,
            )
            count = 0
            for mapping in mappings:
                if len(mapping) != 1:
                    raise RuntimeError(f"unexpected single-byte table shape for {kind}: {mapping!r}")
                append_u24(table_bytes, mapping[0], name)
                count += 1
            if count != 128:
                raise RuntimeError(f"unexpected single-byte entry count for {kind}: {count}")
            metadata.append((name, offset, count))

        pair_specs = (
            ("SHIFT_JIS", "shift_jis", (
                bytes((lead, trail))
                for lead in (*range(0x81, 0xA0), *range(0xE0, 0xFD))
                for trail in (*range(0x40, 0x7F), *range(0x80, 0xFD))
            )),
            ("EUC_JP", "euc-jp", (
                bytes((lead, trail)) for lead in range(0xA1, 0xFF) for trail in range(0xA1, 0xFF)
            )),
            ("EUC_JP_JIS0212", "euc-jp", (
                bytes((0x8F, lead, trail))
                for lead in range(0xA1, 0xFF) for trail in range(0xA1, 0xFF)
            )),
            ("GBK", "gbk", (
                bytes((lead, trail))
                for lead in range(0x81, 0xFF)
                for trail in (*range(0x40, 0x7F), *range(0x80, 0xFF))
            )),
            ("BIG5", "big5", (
                bytes((lead, trail))
                for lead in range(0x81, 0xFF)
                for trail in (*range(0x40, 0x7F), *range(0xA1, 0xFF))
            )),
            ("EUC_KR", "euc-kr", (
                bytes((lead, trail))
                for lead in range(0x81, 0xFF)
                for trail in (*range(0x41, 0x5B), *range(0x61, 0x7B), *range(0x81, 0xFF))
            )),
            ("ISO_2022_JP", "iso-2022-jp", (
                b"\x1b$B" + bytes((lead, trail)) + b"\x1b(B"
                for lead in range(0x21, 0x7F) for trail in range(0x21, 0x7F)
            )),
        )
        for name, label, sequence_iter in pair_specs:
            sequences = pair_records(sequence_iter)
            table_name = f"ENCODING_PAIRS_{name}"
            offset = len(table_bytes)
            count = 0
            for mapping in decode_records(reference, label, sequences, len(sequences), fixture):
                append_mapping(table_bytes, mapping, table_name)
                count += 1
            if count != len(sequences):
                raise RuntimeError(f"unexpected pair table entry count for {name}: {count}")
            metadata.append((table_name, offset, count))

        pointer_records = (
            bytes((first, second, third, fourth))
            for first in range(0x81, 0xFF)
            for second in range(0x30, 0x3A)
            for third in range(0x81, 0xFF)
            for fourth in range(0x30, 0x3A)
        )
        range_starts: list[int] = []
        run_start: tuple[int, int] | None = None
        previous: tuple[int, int] | None = None
        for pointer, mapping in enumerate(decode_records(reference, "gb18030", pointer_records,
                                                          126 * 10 * 126 * 10, fixture)):
            if len(mapping) == 1 and mapping[0] != 0xFFFD:
                codepoint = mapping[0]
                if previous is None or pointer != previous[0] + 1 or codepoint != previous[1] + 1:
                    if run_start is not None and previous is not None:
                        range_starts.extend((run_start[0], previous[0] + 1, run_start[1]))
                    run_start = (pointer, codepoint)
                previous = (pointer, codepoint)
            else:
                if run_start is not None and previous is not None:
                    range_starts.extend((run_start[0], previous[0] + 1, run_start[1]))
                run_start = None
                previous = None
        if run_start is not None and previous is not None:
            range_starts.extend((run_start[0], previous[0] + 1, run_start[1]))
        if len(range_starts) % 3 != 0:
            raise RuntimeError("GB18030 range table is malformed")
        name = "ENCODING_GB18030_RANGES"
        offset = len(table_bytes)
        for value in range_starts:
            append_u24(table_bytes, value, name)
        metadata.append((name, offset, len(range_starts) // 3))

    header = (
        "// Generated by scripts/generate_encoding_tables.py; do not edit manually.\n"
        f"// Mapping data is from ripgrep source revision {upstream_ref} (encoding_rs / WHATWG Encoding Standard).\n"
        "// See LICENSE-WHATWG for the mapping-data license.\n\n"
    )
    encoded = base64.b64encode(table_bytes).decode("ascii")
    chunks = [encoded[index : index + 4000] for index in range(0, len(encoded), 4000)]
    body = [
        "import base64;",
        "",
        "fn append_encoding_table_base64(output: u8[>..]&) {",
    ]
    body.extend(f'    output.append("{chunk}");' for chunk in chunks)
    body.extend(("}", ""))
    body.append(f"let ENCODING_TABLE_BASE64_LENGTH: i64 = {len(encoded)};")
    body.append(f"let ENCODING_TABLE_BINARY_LENGTH: i64 = {len(table_bytes)};")
    for name, offset, count in metadata:
        body.append(f"let OFFSET_{name}: i64 = {offset};")
        body.append(f"let COUNT_{name}: i64 = {count};")
    body.extend(("", "fn encoding_label_kind(label: const u8[:]) -> i64 {"))
    for kind, label in label_entries:
        body.append(f'    if label == "{label}" {{ return {ENCODING_KIND_IDS[kind]}; }}')
    body.extend(("    return -1;", "}"))
    body.extend(("", "fn encoding_single_table_offset(kind: i64) -> i64 {"))
    for kind in SINGLE_BYTE_KINDS:
        body.append(f"    if kind == {ENCODING_KIND_IDS[kind]} {{ return OFFSET_ENCODING_SINGLE_BYTES_{kind}; }}")
    body.extend(("    return -1;", "}"))
    return header + "\n".join(body) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", type=Path, required=True)
    parser.add_argument("--labels", type=Path, required=True)
    parser.add_argument("--upstream-ref", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--check", action="store_true", help="compare generated tables without writing")
    args = parser.parse_args()

    reference = args.reference.resolve(strict=True)
    labels = args.labels.resolve(strict=True)
    output = args.output.resolve()
    generated = make_tables(reference, labels, args.upstream_ref)
    if args.check:
        if not output.exists() or output.read_text(encoding="utf-8") != generated:
            raise SystemExit(f"generated encoding tables differ from {output}")
        print(f"Encoding tables match pinned ripgrep {args.upstream_ref}: {output}")
        return 0

    output.parent.mkdir(parents=True, exist_ok=True)
    temporary_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", newline="\n", prefix=f".{output.name}.tmp.",
            dir=output.parent, delete=False,
        ) as temporary:
            temporary_path = Path(temporary.name)
            temporary.write(generated)
        os.replace(temporary_path, output)
    finally:
        if temporary_path is not None and temporary_path.exists():
            temporary_path.unlink()
    print(f"Generated Goose encoding tables from ripgrep {args.upstream_ref}: {output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
