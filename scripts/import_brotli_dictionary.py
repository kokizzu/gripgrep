#!/usr/bin/env python3
"""Generate the attributed Brotli static dictionary data used by the test decoder."""

import argparse
import os
from pathlib import Path
import re
import subprocess


def byte_array(source: str, declaration: str, expected: int) -> bytes:
    match = re.search(declaration + r"\s*=\s*\[(.*?)\];", source, re.S)
    if not match:
        raise ValueError(f"could not find {declaration}")
    values = bytes(int(value, 16) for value in re.findall(r"0x([0-9a-fA-F]{2})", match.group(1)))
    if len(values) != expected:
        raise ValueError(f"{declaration}: expected {expected} bytes, found {len(values)}")
    return values


def decimal_array(source: str, declaration: str, expected: int) -> bytes:
    match = re.search(declaration + r"\s*=\s*\[(.*?)\n\];", source, re.S)
    if not match:
        raise ValueError(f"could not find {declaration}")
    body = re.sub(r"/\*.*?\*/|//[^\n]*", "", match.group(1), flags=re.S)
    values = bytes(int(value) for value in re.findall(r"\b\d+\b", body))
    if len(values) != expected:
        raise ValueError(f"{declaration}: expected {expected} bytes, found {len(values)}")
    return values


def goose_array(name: str, goose_type: str, values: list[int], width: int = 20) -> str:
    lines = []
    for start in range(0, len(values), width):
        lines.append("    " + ", ".join(str(value) for value in values[start : start + width]))
    return f"const {name}: {goose_type}[{len(values)}] = [\n" + ",\n".join(lines) + ",\n];\n"


def read_reference(root: Path, relative_path: str) -> str:
    source_path = root / relative_path
    if source_path.is_file():
        return source_path.read_text()
    result = subprocess.run(
        ["git", "-C", str(root), "show", f"HEAD:{relative_path}"],
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--reference-root", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()

    dictionary_source = read_reference(args.reference_root, "crates/core/src/dictionary.rs")
    transform_source = read_reference(args.reference_root, "crates/decode/src/dictionary/transform.rs")
    context_source = read_reference(args.reference_root, "crates/decode/src/context_lookup.rs")
    dictionary = byte_array(dictionary_source, r"pub static kBrotliDictionary: \[u8; 122784\]", 122784)
    prefix_suffix = byte_array(transform_source, r"const kPrefixSuffix: \[u8; 208\]", 208)
    context_lookup = decimal_array(context_source, r"pub\(crate\) static kContextLookup: \[\[u8; 512\]; 4\]", 2048)

    constants = {
        name: int(value)
        for name, value in re.findall(r"const (k[A-Za-z0-9_]+): u8 = ([0-9]+);", transform_source)
    }
    transform_match = re.search(r"pub const kTransforms: \[Transform;.*?\] = \[(.*?)\n\];", transform_source, re.S)
    if not transform_match:
        raise ValueError("could not find the 121 Brotli transforms")
    transforms = re.findall(
        r"Transform \{\s*prefix_id: (k\w+),\s*transform: (k\w+),\s*suffix_id: (k\w+),\s*\}",
        transform_match.group(1),
    )
    if len(transforms) != 121:
        raise ValueError(f"expected 121 transforms, found {len(transforms)}")
    try:
        prefix_ids, kinds, suffix_ids = ([constants[value[index]] for value in transforms] for index in range(3))
    except KeyError as error:
        raise ValueError(f"unknown transform constant: {error.args[0]}") from error

    source_name = "Brotli dictionary, transforms, and context tables derived from Google's Brotli data."
    module = "namespace brotli_dictionary_tables;\n\n"
    module += "// " + source_name + "\n"
    module += "// Copyright 2013 Google Inc.; distributed under the MIT license.\n"
    module += 'const STATIC_DICTIONARY = embed_file("brotli_static_dictionary.bin");\n'
    module += 'const CONTEXT_LOOKUP = embed_file("brotli_context_lookup.bin");\n'
    module += goose_array("DICTIONARY_OFFSETS", "i64", [0, 0, 0, 0, 0, 4096, 9216, 21504, 35840, 44032, 53248, 63488, 74752, 87040, 93696, 100864, 104704, 106752, 108928, 113536, 115968, 118528, 119872, 121280, 122016], 8)
    module += goose_array("DICTIONARY_SIZE_BITS", "u8", [0, 0, 0, 0, 10, 10, 11, 11, 10, 10, 10, 10, 10, 9, 9, 8, 7, 7, 8, 7, 7, 6, 6, 5, 5], 12)
    module += goose_array("PREFIX_OFFSETS", "u8", prefix_ids, 16)
    module += goose_array("TRANSFORM_KINDS", "u8", kinds, 16)
    module += goose_array("SUFFIX_OFFSETS", "u8", suffix_ids, 16)
    module += goose_array("PREFIX_SUFFIX", "u8", list(prefix_suffix), 16)

    args.output_dir.mkdir(parents=True, exist_ok=True)
    data_path = args.output_dir / "brotli_static_dictionary.bin"
    context_path = args.output_dir / "brotli_context_lookup.bin"
    module_path = args.output_dir / "brotli_dictionary_tables.goose"
    data_temp = data_path.with_suffix(data_path.suffix + ".tmp")
    context_temp = context_path.with_suffix(context_path.suffix + ".tmp")
    module_temp = module_path.with_suffix(module_path.suffix + ".tmp")
    data_temp.write_bytes(dictionary)
    context_temp.write_bytes(context_lookup)
    module_temp.write_text(module)
    os.replace(data_temp, data_path)
    os.replace(context_temp, context_path)
    os.replace(module_temp, module_path)
    print(
        f"wrote {len(dictionary)} dictionary bytes, {len(context_lookup)} context bytes, "
        f"and {len(transforms)} transforms to {args.output_dir}"
    )


if __name__ == "__main__":
    main()
