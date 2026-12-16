#!/usr/bin/env bash
set -uo pipefail

if [[ "$#" -ne 6 ]]; then
    printf '%s\n' 'usage: run-upstream-pcre2-integration.sh CODEC_BIN REF MATRIX SCRATCH BINARY ROLE' >&2
    exit 2
fi

codec_bin="$1"
ref="$2"
matrix="$3"
scratch="$4"
binary="$5"
role="$6"

PATH="$codec_bin:$PATH" GRIPGREP_TEST_CODEC_MARKER_DIR="$codec_bin" \
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/upstream_test_matrix.py integration-pcre2 \
    --ref "$ref" --output "$matrix" --scratch "$scratch" --binary "$binary" --role "$role"
integration_status=$?

verification_status=0
for codec in brotli lz4; do
    marker="$codec_bin/$codec.calls"
    if [[ ! -s "$marker" ]]; then
        printf 'PCRE2 upstream integration did not execute a successful %s decompression; the guarded test may have skipped\n' "$codec" >&2
        verification_status=1
    else
        count=$(wc -l < "$marker")
        printf 'Verified %s decompression in %s PCRE2 upstream invocation(s).\n' "$codec" "$count"
    fi
done

if [[ "$integration_status" -ne 0 ]]; then exit "$integration_status"; fi
exit "$verification_status"
