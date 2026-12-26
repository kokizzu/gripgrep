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

printf '%s\n' 'PCRE2 benchmark pattern defaults and override passed.'
