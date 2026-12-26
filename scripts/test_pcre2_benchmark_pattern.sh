#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/scripts/pcre2_benchmark_runner.sh"

incoming_pattern=${BENCH_PCRE2_PATTERN:-needle}
unset BENCH_PCRE2_PATTERN

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == 'needle' ]] || fail "default benchmark pattern was '$pattern'"

BENCH_PCRE2_PATTERN='needle|target-[0-9]{2}'
pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == 'needle|target-[0-9]{2}' ]] || fail "custom benchmark pattern was '$pattern'"

BENCH_PCRE2_PATTERN=''
pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == 'needle' ]] || fail "empty benchmark pattern did not use the default: '$pattern'"

BENCH_PCRE2_PATTERN="$incoming_pattern"
pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == "$incoming_pattern" ]] || fail "Makefile pattern was not passed through: '$pattern'"

helper_binary=$(pcre2_benchmark_helper_binary /tmp/gg)
[[ "$helper_binary" == '/tmp/gg-pcre2' ]] || fail "PCRE2 helper binary path was '$helper_binary'"

TASK_TMP=$(mktemp -d /tmp/gripgrep-pcre2-benchmark-config.XXXXXX)
trap 'rm -rf -- "$TASK_TMP"' EXIT
helper_source="$TASK_TMP/pcre2.goose"
printf '%s\n' 'const PCRE2_HELPER = false;' > "$helper_source"
pcre2_benchmark_enable_helper_source "$helper_source"
rg -q '^const PCRE2_HELPER = true;$' "$helper_source" \
    || fail 'baseline source did not enable its direct PCRE2 helper'

printf '%s\n' 'PCRE2 benchmark pattern and helper configuration passed.'
