#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 || -z "$1" ]]; then
    printf '%s\n' 'usage: test-codec-helper.sh CODEC_BIN_DIR' >&2
    exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
codec_bin="$1"
task_tmp="$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-codec-test.XXXXXX")"

cleanup() {
    if [[ -n "$task_tmp" && -d "$task_tmp" ]]; then
        printf 'Removing task-owned codec test scratch: %s\n' "$task_tmp" >&2
        rm -rf -- "$task_tmp"
    fi
}
trap cleanup EXIT

fail() {
    printf 'codec helper test failed: %s\n' "$1" >&2
    exit 1
}

marker_dir="$task_tmp/markers"
mkdir -p "$marker_dir"
gzip -dc "$root/tests/data/sherlock.gz" > "$task_tmp/expected"
expected_size="$(wc -c < "$task_tmp/expected")"
if [[ "$expected_size" -le 64 ]]; then
    fail 'pinned Brotli fixture is too small to exercise output-buffer growth'
fi
printf 'decoded\n' > "$task_tmp/expected-marker"

readelf -d "$codec_bin/lz4" > "$task_tmp/lz4.dynamic"
if rg -F -q 'liblz4' "$task_tmp/lz4.dynamic"; then
    fail 'pure Goose LZ4 adapter still links liblz4'
fi
printf '%s\n' 'PASS LZ4 adapter has no liblz4 dynamic dependency'

readelf -d "$codec_bin/brotli" > "$task_tmp/brotli.dynamic"
if rg -F -q -e 'libbrotlidec' -e 'libbrotlicommon' "$task_tmp/brotli.dynamic"; then
    fail 'pure Goose Brotli adapter still links a Brotli C library'
fi
printf '%s\n' 'PASS Brotli adapter has no Brotli C dynamic dependency'

run_codec() {
    local codec="$1"
    shift
    GRIPGREP_TEST_CODEC_MARKER_DIR="$marker_dir" "$codec_bin/$codec" "$@"
}

check_failure() {
    local codec="$1"
    local input="$2"
    local label="$3"
    local output_size
    if run_codec "$codec" -d -c -- "$input" > "$task_tmp/$label.stdout" 2> "$task_tmp/$label.stderr"; then
        fail "$codec accepted $label input"
    fi
    if [[ ! -s "$task_tmp/$label.stderr" ]]; then
        fail "$codec emitted no diagnostic for $label input"
    fi
    output_size="$(wc -c < "$task_tmp/$label.stdout")"
    head -c "$output_size" "$task_tmp/expected" > "$task_tmp/$label.expected-prefix"
    diff -u "$task_tmp/$label.expected-prefix" "$task_tmp/$label.stdout"
    rg -F -q -- 'test decompressor:' "$task_tmp/$label.stderr"
}

check_failure_exact_output() {
    local codec="$1"
    local input="$2"
    local label="$3"
    local expected_output="$4"
    if run_codec "$codec" -d -c -- "$input" > "$task_tmp/$label.stdout" 2> "$task_tmp/$label.stderr"; then
        fail "$codec accepted $label input"
    fi
    if [[ ! -s "$task_tmp/$label.stderr" ]]; then
        fail "$codec emitted no diagnostic for $label input"
    fi
    diff -u "$expected_output" "$task_tmp/$label.stdout"
    rg -F -q -- 'test decompressor:' "$task_tmp/$label.stderr"
}

check_success_exact_output() {
    local codec="$1"
    local input="$2"
    local label="$3"
    local expected_output="$4"
    if ! run_codec "$codec" -d -c -- "$input" > "$task_tmp/$label.stdout" 2> "$task_tmp/$label.stderr"; then
        cat "$task_tmp/$label.stderr" >&2
        fail "$codec rejected $label input"
    fi
    if [[ -s "$task_tmp/$label.stderr" ]]; then
        fail "$codec wrote a diagnostic for $label input"
    fi
    diff -u "$expected_output" "$task_tmp/$label.stdout"
}

for codec in brotli lz4; do
    printf 'decoded\n' > "$task_tmp/expected-marker"
    case "$codec" in
        brotli) extension=br ;;
        lz4) extension=lz4 ;;
    esac
    fixture="$root/tests/data/sherlock.$extension"

    run_codec "$codec" --help > "$task_tmp/$codec.help" 2> "$task_tmp/$codec.help.err"
    printf '%s test adapter: -d -c -- FILE\n' "$codec" > "$task_tmp/expected.help"
    diff -u "$task_tmp/expected.help" "$task_tmp/$codec.help"
    if [[ -s "$task_tmp/$codec.help.err" ]]; then
        fail "$codec wrote help text to stderr"
    fi
    if [[ -e "$marker_dir/$codec.calls" ]]; then
        fail "$codec marked --help as a decode"
    fi

    run_codec "$codec" -d -c -- "$fixture" > "$task_tmp/$codec.output" 2> "$task_tmp/$codec.stderr"
    diff -u "$task_tmp/expected" "$task_tmp/$codec.output"
    if [[ -s "$task_tmp/$codec.stderr" ]]; then
        fail "$codec wrote a diagnostic for valid input"
    fi
    diff -u "$task_tmp/expected-marker" "$marker_dir/$codec.calls"

    if [[ "$codec" == "brotli" ]]; then
        printf '\x06\x00' > "$task_tmp/$codec.empty-stream"
        : > "$task_tmp/$codec.empty-output"
        check_success_exact_output "$codec" "$task_tmp/$codec.empty-stream" "$codec.empty-stream" "$task_tmp/$codec.empty-output"
        printf 'decoded\n' >> "$task_tmp/expected-marker"
        diff -u "$task_tmp/expected-marker" "$marker_dir/$codec.calls"

        printf '\x06\x01' > "$task_tmp/$codec.trailing-data"
        check_success_exact_output "$codec" "$task_tmp/$codec.trailing-data" "$codec.trailing-data" "$task_tmp/$codec.empty-output"
        printf 'decoded\n' >> "$task_tmp/expected-marker"

        printf '\x50\x00\x10stored\x03' > "$task_tmp/$codec.stored-block"
        printf 'stored' > "$task_tmp/$codec.stored-block.expected"
        check_success_exact_output "$codec" "$task_tmp/$codec.stored-block" "$codec.stored-block" "$task_tmp/$codec.stored-block.expected"
        printf 'decoded\n' >> "$task_tmp/expected-marker"
        diff -u "$task_tmp/expected-marker" "$marker_dir/$codec.calls"

        if GRIPGREP_TEST_BROTLI_OUTPUT_LIMIT="$expected_size" run_codec "$codec" -d -c -- "$fixture" > "$task_tmp/$codec.output-limit.stdout" 2> "$task_tmp/$codec.output-limit.stderr"; then
            diff -u "$task_tmp/expected" "$task_tmp/$codec.output-limit.stdout"
        else
            fail "Brotli rejected output exactly at the configured test limit"
        fi
        if [[ -s "$task_tmp/$codec.output-limit.stderr" ]]; then
            fail "Brotli wrote a diagnostic at the configured test limit"
        fi
        printf 'decoded\n' >> "$task_tmp/expected-marker"

        below_limit=$((expected_size - 1))
        head -c "$below_limit" "$task_tmp/expected" > "$task_tmp/$codec.output-limit.expected"
        if GRIPGREP_TEST_BROTLI_OUTPUT_LIMIT="$below_limit" run_codec "$codec" -d -c -- "$fixture" > "$task_tmp/$codec.output-limit.stdout" 2> "$task_tmp/$codec.output-limit.stderr"; then
            fail "Brotli accepted output exceeding the configured test limit"
        fi
        diff -u "$task_tmp/$codec.output-limit.expected" "$task_tmp/$codec.output-limit.stdout"
        rg -F -q -- 'test decompressor:' "$task_tmp/$codec.output-limit.stderr"
        diff -u "$task_tmp/expected-marker" "$marker_dir/$codec.calls"
    fi

    if run_codec "$codec" -d -- "$fixture" > "$task_tmp/$codec.args.stdout" 2> "$task_tmp/$codec.args.stderr"; then
        fail "$codec accepted malformed command-line arguments"
    fi
    rg -F -q -- 'expected -d -c -- FILE' "$task_tmp/$codec.args.stderr"
    if [[ -s "$task_tmp/$codec.args.stdout" ]]; then
        fail "$codec emitted output for malformed arguments"
    fi

    if run_codec "$codec" -d -c -- "$task_tmp/no-such-input" > "$task_tmp/$codec.missing.stdout" 2> "$task_tmp/$codec.missing.stderr"; then
        fail "$codec accepted a missing input path"
    fi
    rg -F -q -- 'could not open input file' "$task_tmp/$codec.missing.stderr"

    head -c -1 "$fixture" > "$task_tmp/$codec.truncated"
    check_failure "$codec" "$task_tmp/$codec.truncated" "$codec.truncated"

    if [[ "$codec" == "brotli" ]]; then
        fixture_size="$(wc -c < "$fixture")"
        for ((prefix_size = 0; prefix_size < fixture_size; prefix_size++)); do
            prefix_input="$task_tmp/$codec.truncated-prefix-$prefix_size"
            head -c "$prefix_size" "$fixture" > "$prefix_input"
            check_failure "$codec" "$prefix_input" "$codec.prefix-$prefix_size"
        done

        printf '\x00' > "$task_tmp/$codec.malformed-window-zero"
        check_failure "$codec" "$task_tmp/$codec.malformed-window-zero" "$codec.window-zero"
        printf '\xff' > "$task_tmp/$codec.malformed-reserved-header"
        check_failure "$codec" "$task_tmp/$codec.malformed-reserved-header" "$codec.reserved-header"
        printf '\x21\x03\x20\x00\x08h' > "$task_tmp/$codec.malformed-short-block"
        printf 'h' > "$task_tmp/$codec.short-block.expected"
        check_failure_exact_output "$codec" "$task_tmp/$codec.malformed-short-block" "$codec.short-block" "$task_tmp/$codec.short-block.expected"
    fi

    printf 'not a valid compressed stream\n' > "$task_tmp/$codec.invalid"
    check_failure "$codec" "$task_tmp/$codec.invalid" "$codec.invalid"

    : > "$task_tmp/$codec.empty"
    check_failure "$codec" "$task_tmp/$codec.empty" "$codec.empty"

    diff -u "$task_tmp/expected-marker" "$marker_dir/$codec.calls"
    printf 'PASS %s: help, exact fixture output, CLI errors, missing/truncated/corrupt/empty input, success marker\n' "$codec"
done

printf '%s\n' 'PASS Brotli and LZ4 helper compatibility'
