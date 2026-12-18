#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 || -z "$1" ]]; then
    printf '%s\n' 'usage: upstream-test-codecs.sh CODEC_BIN_DIR' >&2
    exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bin_dir="$1"
mkdir -p "$bin_dir"
rm -f "$bin_dir/brotli.calls" "$bin_dir/lz4.calls"
bash "$root/scripts/gripgrep.sh" goose build "$root/tests/support/decompress_tool.goose" -o "$bin_dir/brotli"
bash "$root/scripts/gripgrep.sh" goose build "$root/tests/support/decompress_tool.goose" -o "$bin_dir/lz4"

"$bin_dir/brotli" --help >/dev/null
"$bin_dir/lz4" --help >/dev/null
printf 'Built Goose Brotli and LZ4 test adapters in %s\n' "$bin_dir"
