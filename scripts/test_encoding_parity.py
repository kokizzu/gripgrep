#!/usr/bin/env python3
"""Differentially test grip/gg decoding against the pinned ripgrep CLI."""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path


# One non-ASCII scalar per decoder kind. Python's codec is used only to write
# deterministic test bytes; the expected decoded text is fixed here.
ENCODINGS: dict[str, tuple[str, str] | None] = {
    "UTF_8": ("utf-8", "é"),
    "UTF_16LE": ("utf-16le", "Ж"),
    "UTF_16BE": ("utf-16be", "Ж"),
    "SHIFT_JIS": ("shift_jis", "あ"),
    "EUC_JP": ("euc_jp", "日"),
    "WINDOWS_1250": ("cp1250", "Š"),
    "WINDOWS_1251": ("cp1251", "Я"),
    "WINDOWS_1252": ("cp1252", "€"),
    "WINDOWS_1253": ("cp1253", "Ω"),
    "WINDOWS_1254": ("cp1254", "Ğ"),
    "WINDOWS_1255": ("cp1255", "א"),
    "WINDOWS_1256": ("cp1256", "ا"),
    "WINDOWS_1257": ("cp1257", "Ą"),
    "WINDOWS_1258": ("cp1258", "à"),
    "WINDOWS_874": ("cp874", "ก"),
    "IBM866": ("cp866", "А"),
    "ISO_8859_2": ("iso8859_2", "Š"),
    "ISO_8859_3": ("iso8859_3", "Ħ"),
    "ISO_8859_4": ("iso8859_4", "Ā"),
    "ISO_8859_5": ("iso8859_5", "Я"),
    "ISO_8859_6": ("iso8859_6", "ا"),
    "ISO_8859_7": ("iso8859_7", "Ω"),
    "ISO_8859_8": ("iso8859_8", "א"),
    "ISO_8859_8_I": ("iso8859_8", "א"),
    "ISO_8859_10": ("iso8859_10", "Ŋ"),
    "ISO_8859_13": ("iso8859_13", "Ą"),
    "ISO_8859_14": ("iso8859_14", "Ḃ"),
    "ISO_8859_15": ("iso8859_15", "€"),
    "ISO_8859_16": ("iso8859_16", "Ș"),
    "GBK": ("gbk", "中"),
    "GB18030": ("gb18030", "😀"),
    "BIG5": ("big5", "你"),
    "EUC_KR": ("euc_kr", "한"),
    "ISO_2022_JP": ("iso2022_jp", "日"),
    "MACINTOSH": ("mac_roman", "Ä"),
    "KOI8_R": ("koi8_r", "Я"),
    "KOI8_U": ("koi8_u", "Ґ"),
    "X_MAC_CYRILLIC": ("mac_cyrillic", "Я"),
    "X_USER_DEFINED": None,
    "REPLACEMENT": None,
}

LABEL_RE = re.compile(r'^GG_ENCODING_LABEL\(([A-Z0-9_]+), "([^"]+)"\)$')
BUFFER_BYTES = 65536


def parse_labels(path: Path) -> list[tuple[str, str]]:
    labels: list[tuple[str, str]] = []
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = LABEL_RE.fullmatch(line)
        if match is None:
            if line.startswith("GG_ENCODING_LABEL("):
                raise ValueError(f"{path}:{line_number}: malformed encoding label")
            continue
        labels.append((match.group(1), match.group(2)))
    if len(labels) != 228:
        raise ValueError(f"expected 228 encoding labels, found {len(labels)}")
    names = [label for _, label in labels]
    if len(names) != len(set(names)):
        raise ValueError("encoding label table contains duplicate labels")
    missing = sorted({kind for kind, _ in labels} - ENCODINGS.keys())
    if missing:
        raise ValueError(f"add decoder vectors for encoding kinds: {', '.join(missing)}")
    return labels


def run_search(binary: Path, label: str, pattern: str, fixture: Path) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(
        [
            str(binary),
            "--no-heading",
            "--no-filename",
            "--only-matching",
            "--fixed-strings",
            "--text",
            "--encoding",
            label,
            "--",
            pattern,
            str(fixture),
        ],
        check=False,
        capture_output=True,
    )


def fail_case(label: str, detail: str) -> None:
    raise AssertionError(f"{label}: {detail}")


def compare_decoded_case(
    reference: Path,
    candidate: Path,
    label: str,
    pattern: str,
    raw: bytes,
    fixture: Path,
    expected: bytes | None = None,
    case_name: str | None = None,
) -> None:
    display_name = case_name or label
    fixture.write_bytes(raw)
    rg = run_search(reference, label, pattern, fixture)
    gg = run_search(candidate, label, pattern, fixture)
    if rg.returncode != 0 or gg.returncode != 0:
        fail_case(
            display_name,
            f"expected a match, got pinned-rg={rg.returncode} gg={gg.returncode}; "
            f"rg stderr={rg.stderr!r}; gg stderr={gg.stderr!r}",
        )
    if rg.stdout != gg.stdout:
        fail_case(display_name, f"decoder output differs: rg={rg.stdout!r}, gg={gg.stdout!r}")
    if expected is not None and gg.stdout != expected:
        fail_case(display_name, f"decoded text mismatch: expected={expected!r}, got={gg.stdout!r}")
    if rg.stderr or gg.stderr:
        fail_case(display_name, f"unexpected stderr: rg={rg.stderr!r}, gg={gg.stderr!r}")


def compare_full_stream(
    reference: Path,
    candidate: Path,
    label: str,
    raw: bytes,
    fixture: Path,
    allow_differences: bool = False,
) -> tuple[int, float, float, int]:
    fixture.write_bytes(raw)
    command_tail = [
        "--no-heading",
        "--no-filename",
        "--passthru",
        "--fixed-strings",
        "--text",
        "--encoding",
        label,
        "--",
        "GRIPGREP_EXHAUSTIVE_SENTINEL_NOT_IN_FIXTURE",
        str(fixture),
    ]
    rg_started = time.monotonic()
    rg = subprocess.run([str(reference), *command_tail], check=False, capture_output=True)
    rg_elapsed = time.monotonic() - rg_started
    gg_started = time.monotonic()
    gg = subprocess.run([str(candidate), *command_tail], check=False, capture_output=True)
    gg_elapsed = time.monotonic() - gg_started
    if rg.returncode != gg.returncode:
        fail_case(label, f"exhaustive stream exit differs: rg={rg.returncode}, gg={gg.returncode}")
    if rg.stderr or gg.stderr:
        fail_case(label, f"exhaustive stream stderr: rg={rg.stderr[:500]!r}, gg={gg.stderr[:500]!r}")
    difference_count = 0
    if rg.stdout != gg.stdout:
        offset = next(
            (index for index, (left, right) in enumerate(zip(rg.stdout, gg.stdout)) if left != right),
            min(len(rg.stdout), len(gg.stdout)),
        )
        difference_count = sum(left != right for left, right in zip(rg.stdout, gg.stdout))
        difference_count += abs(len(rg.stdout) - len(gg.stdout))
        record_index = min(rg.stdout[:offset].count(b"\0"), gg.stdout[:offset].count(b"\0"))
        raw_start = 0
        for _ in range(record_index):
            raw_start = raw.find(b"\0", raw_start) + 1
        raw_end = raw.find(b"\0", raw_start)
        if raw_end < 0:
            raw_end = len(raw)
        rg_records = rg.stdout.split(b"\0")
        gg_records = gg.stdout.split(b"\0")
        rg_record = rg_records[record_index] if record_index < len(rg_records) else b"<missing>"
        gg_record = gg_records[record_index] if record_index < len(gg_records) else b"<missing>"
        message = (
            f"exhaustive output differs at byte {offset} "
            f"(rg={len(rg.stdout)} bytes, gg={len(gg.stdout)} bytes, "
            f"{difference_count} differing positions); "
            f"rg={rg.stdout[max(0, offset - 12):offset + 20]!r}, "
            f"gg={gg.stdout[max(0, offset - 12):offset + 20]!r}; "
            f"record={record_index}, input={raw[raw_start:raw_end].hex()}, "
            f"rg-record={rg_record!r}, gg-record={gg_record!r}"
        )
        if not allow_differences:
            fail_case(label, message)
        print(f"BASELINE-DIFF {label}: {message}")
    return len(raw), rg_elapsed, gg_elapsed, difference_count


def exhaustive_corpora(labels: list[tuple[str, str]]) -> list[tuple[str, str, bytes]]:
    cases: list[tuple[str, str, bytes]] = []
    label_by_kind: dict[str, str] = {}
    for kind, label in labels:
        label_by_kind.setdefault(kind, label)
    single_byte = (
        "WINDOWS_1250", "WINDOWS_1251", "WINDOWS_1252", "WINDOWS_1253",
        "WINDOWS_1254", "WINDOWS_1255", "WINDOWS_1256", "WINDOWS_1257",
        "WINDOWS_1258", "WINDOWS_874", "IBM866", "ISO_8859_2", "ISO_8859_3",
        "ISO_8859_4", "ISO_8859_5", "ISO_8859_6", "ISO_8859_7", "ISO_8859_8",
        "ISO_8859_8_I", "ISO_8859_10", "ISO_8859_13", "ISO_8859_14",
        "ISO_8859_15", "ISO_8859_16", "MACINTOSH", "KOI8_R", "KOI8_U",
        "X_MAC_CYRILLIC", "X_USER_DEFINED",
    )
    for kind in single_byte:
        label = label_by_kind.get(kind)
        if label is None:
            raise ValueError(f"no labels found for {kind}")
        raw = b"".join(bytes((byte, 0)) for byte in range(256))
        cases.append((f"all 256 single bytes ({kind})", label, raw))

    pair_bytes = bytearray()
    for first in range(256):
        for second in range(256):
            pair_bytes.extend((first, second, 0))
    for kind, label in (
        ("UTF_8", "utf-8"),
        ("SHIFT_JIS", "shift_jis"),
        ("EUC_JP", "euc-jp"),
        ("GBK", "gbk"),
        ("GB18030", "gb18030"),
        ("BIG5", "big5"),
        ("EUC_KR", "euc-kr"),
    ):
        cases.append((f"all two-byte inputs ({kind})", label, bytes(pair_bytes)))

    utf8_scalars = bytearray()
    for codepoint in range(0x110000):
        if 0xD800 <= codepoint <= 0xDFFF:
            continue
        utf8_scalars.extend(chr(codepoint).encode("utf-8"))
        utf8_scalars.append(0)
    cases.append(("all Unicode scalar values encoded as UTF-8", "utf-8", bytes(utf8_scalars)))

    for label, endian in (("utf-16le", "little"), ("utf-16be", "big")):
        raw = bytearray()
        for unit in range(65536):
            raw.extend(unit.to_bytes(2, endian))
            raw.extend(b"\x00\x00")
        cases.append((f"all UTF-16 {endian}-endian code units", label, bytes(raw)))

    euc_jp_plane = bytearray()
    for first in range(256):
        for second in range(256):
            euc_jp_plane.extend((0x8F, first, second, 0))
    cases.append(("all EUC-JP JIS X 0212 three-byte inputs", "euc-jp", bytes(euc_jp_plane)))

    iso2022_pairs = bytearray()
    for first in range(256):
        for second in range(256):
            iso2022_pairs.extend((0x1B, 0x24, 0x42, first, second, 0x1B, 0x28, 0x42, 0))
    cases.append(("all ISO-2022-JP shifted two-byte inputs", "iso-2022-jp", bytes(iso2022_pairs)))

    gb18030_four_byte = bytearray()
    for first in range(0x81, 0xFF):
        for second in range(0x30, 0x3A):
            for third in range(0x81, 0xFF):
                for fourth in range(0x30, 0x3A):
                    gb18030_four_byte.extend((first, second, third, fourth, 0))
    cases.append(("all syntactically valid GB18030 four-byte sequences", "gb18030", bytes(gb18030_four_byte)))
    return cases


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", type=Path, required=True, help="pinned ripgrep executable")
    parser.add_argument("--candidate", type=Path, required=True, help="grip/gg executable")
    parser.add_argument("--labels", type=Path, required=True, help="src/encoding_labels.inc")
    parser.add_argument("--upstream-ref", required=True, help="pinned ripgrep source revision")
    parser.add_argument("--exhaustive", action="store_true", help="compare full byte-domain corpora")
    parser.add_argument(
        "--allow-differences",
        action="store_true",
        help="report, but do not fail on, current host-decoder differences",
    )
    args = parser.parse_args()

    reference = args.reference.resolve(strict=True)
    candidate = args.candidate.resolve(strict=True)
    labels_path = args.labels.resolve(strict=True)
    labels = parse_labels(labels_path)

    with tempfile.TemporaryDirectory(prefix="gripgrep-encoding-parity.") as temp_name:
        temp = Path(temp_name)
        counts: dict[str, int] = {}
        fixtures: dict[str, tuple[bytes, str]] = {}

        for kind in ENCODINGS:
            vector = ENCODINGS[kind]
            if kind == "REPLACEMENT":
                continue
            if kind == "X_USER_DEFINED":
                fixtures[kind] = (b"\x80", "\uf780")
                continue
            if vector is None:
                raise AssertionError(f"missing vector for {kind}")
            codec, expected_text = vector
            try:
                raw = expected_text.encode(codec, errors="strict")
                if raw.decode(codec, errors="strict") != expected_text:
                    fail_case(kind, f"Python codec did not round-trip {expected_text!r}")
            except (LookupError, UnicodeError) as error:
                fail_case(kind, f"could not construct deterministic test vector: {error}")
            fixtures[kind] = (raw, expected_text)

        for index, (kind, label) in enumerate(labels):
            fixture = temp / f"alias-{index}.bin"
            if kind == "REPLACEMENT":
                for variant in (label, f" \t{label.upper()}\r\n"):
                    fixture.write_bytes(b"A")
                    rg = run_search(reference, variant, "A", fixture)
                    gg = run_search(candidate, variant, "A", fixture)
                    if rg.returncode != 2 or gg.returncode != 2 or not rg.stderr or not gg.stderr:
                        fail_case(
                            variant,
                            f"replacement label must be rejected (rg={rg.returncode}, gg={gg.returncode})",
                        )
                counts[kind] = counts.get(kind, 0) + 1
                continue
            raw, expected_text = fixtures[kind]
            expected = expected_text.encode("utf-8") + b"\n"
            for variant in (label, f" \t{label.upper()}\r\n"):
                compare_decoded_case(reference, candidate, variant, expected_text, raw, fixture, expected)
            counts[kind] = counts.get(kind, 0) + 1

        # Incomplete and malformed sequences must produce the same replacement
        # behavior at EOF across the decoder families with variable-width state.
        malformed = [
            ("utf-8", b"A\xe2\x82"),
            ("utf-16le", "A".encode("utf-16le") + b"\xff"),
            ("utf-16be", "A".encode("utf-16be") + b"\xff"),
            ("utf-16le", b"\x00\xd8"),
            ("utf-16be", b"\xd8\x00"),
            ("shift_jis", b"A\x82"),
            ("euc-jp", b"A\xa4"),
            ("gbk", b"A\x81"),
            ("gb18030", b"A\x810\x81"),
            ("big5", b"A\xa4"),
            ("euc-kr", b"A\xb0"),
            ("iso-2022-jp", b"A\x1b$"),
        ]
        for index, (label, raw) in enumerate(malformed):
            fixture = temp / f"malformed-{index}.bin"
            compare_decoded_case(reference, candidate, label, "�", raw, fixture)
            counts["malformed"] = counts.get("malformed", 0) + 1

        # WHATWG Windows-1252 maps its five undefined bytes to the corresponding
        # C1 controls; preserve the pinned WHATWG decoder behavior.
        for index, byte in enumerate((0x81, 0x8D, 0x8F, 0x90, 0x9D)):
            fixture = temp / f"windows1252-undefined-{index}.bin"
            control = chr(byte)
            compare_decoded_case(
                reference,
                candidate,
                "windows-1252",
                control,
                bytes((byte,)),
                fixture,
                control.encode("utf-8") + b"\n",
            )
            counts["windows1252-c1"] = counts.get("windows1252-c1", 0) + 1

        # Place each encoded byte sequence across the 64 KiB input-read edge at
        # every possible internal cut, exercising pending tails and shift state.
        boundary_kinds = (
            "UTF_8",
            "SHIFT_JIS",
            "EUC_JP",
            "GBK",
            "GB18030",
            "BIG5",
            "EUC_KR",
            "ISO_2022_JP",
        )
        for kind in boundary_kinds:
            vector = ENCODINGS[kind]
            if vector is None:
                raise AssertionError(f"missing boundary vector for {kind}")
            codec, expected_text = vector
            encoded = expected_text.encode(codec)
            if len(encoded) < 2:
                raise AssertionError(f"{kind} boundary vector must contain multiple bytes")
            label = {
                "UTF_8": "utf-8",
                "SHIFT_JIS": "shift_jis",
                "EUC_JP": "euc-jp",
                "GBK": "gbk",
                "GB18030": "gb18030",
                "BIG5": "big5",
                "EUC_KR": "euc-kr",
                "ISO_2022_JP": "iso-2022-jp",
            }[kind]
            expected = expected_text.encode("utf-8") + b"\n"
            for split_after in range(1, len(encoded)):
                prefix_length = BUFFER_BYTES - split_after
                fixture = temp / f"boundary-{kind}-{split_after}.bin"
                compare_decoded_case(
                    reference,
                    candidate,
                    label,
                    expected_text,
                    b" " * prefix_length + encoded,
                    fixture,
                    expected,
                    case_name=f"{label} split after byte {split_after}",
                )
                counts["stream-boundary"] = counts.get("stream-boundary", 0) + 1

        # The UTF-16 chunk size preserves code-unit alignment. Test the harder
        # state boundary instead: the high and low surrogate arrive separately.
        for label, codec in (("utf-16le", "utf-16le"), ("utf-16be", "utf-16be")):
            expected_text = "😀"
            fixture = temp / f"boundary-{label}-surrogate.bin"
            encoded_spaces = " " * ((BUFFER_BYTES - 2) // 2)
            prefix = encoded_spaces.encode(codec)
            if len(prefix) != BUFFER_BYTES - 2:
                raise AssertionError(f"unexpected {label} alignment")
            compare_decoded_case(
                reference,
                candidate,
                label,
                expected_text,
                prefix + expected_text.encode(codec),
                fixture,
                expected_text.encode("utf-8") + b"\n",
                case_name=f"{label} surrogate pair across read boundary",
            )
            counts["stream-boundary"] = counts.get("stream-boundary", 0) + 1

        if args.exhaustive:
            exhaustive_started = time.monotonic()
            exhaustive_total_bytes = 0
            exhaustive_difference_count = 0
            exhaustive_differing_cases = 0
            exhaustive_cases = exhaustive_corpora(labels)
            for index, (description, label, raw) in enumerate(exhaustive_cases):
                fixture = temp / f"exhaustive-{index}.bin"
                input_bytes, rg_elapsed, gg_elapsed, differences = compare_full_stream(
                    reference, candidate, label, raw, fixture, args.allow_differences
                )
                exhaustive_total_bytes += input_bytes
                exhaustive_difference_count += differences
                exhaustive_differing_cases += differences != 0
                if differences == 0:
                    print(
                        f"PASS {description}: {input_bytes} input bytes, "
                        f"rg={rg_elapsed:.2f}s gg={gg_elapsed:.2f}s"
                    )
            print(
                f"Exhaustive comparison checked {len(exhaustive_cases)} corpora "
                f"({exhaustive_total_bytes} input bytes) in "
                f"{time.monotonic() - exhaustive_started:.2f}s"
            )
            print(
                f"Exhaustive differences: {exhaustive_difference_count} differing byte positions "
                f"across {exhaustive_differing_cases} corpora"
            )

    version = subprocess.run(
        [str(reference), "--version"], check=True, capture_output=True, text=True
    ).stdout.splitlines()[0]
    candidate_version = subprocess.run(
        [str(candidate), "--version"], check=True, capture_output=True, text=True
    ).stdout.splitlines()[0]
    print(f"Pinned reference: {version} (source {args.upstream_ref})")
    print(f"Candidate: {candidate_version}")
    rejected_aliases = counts.get("REPLACEMENT", 0)
    decoded_aliases = len(labels) - rejected_aliases
    print(
        f"Passed {decoded_aliases} non-ASCII decode aliases and {rejected_aliases} "
        f"rejected replacement aliases across {len(ENCODINGS)} encoding kinds"
    )
    print(
        f"Passed {counts.get('malformed', 0)} malformed/truncated cases, "
        f"{counts.get('windows1252-c1', 0)} Windows-1252 C1 cases, "
        f"and {counts.get('stream-boundary', 0)} streamed boundary cases"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (AssertionError, OSError, ValueError) as error:
        print(f"encoding parity failure: {error}", file=sys.stderr)
        raise SystemExit(1)
