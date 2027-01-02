#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/scripts/pcre2_benchmark_runner.sh"
bash -n "$ROOT/scripts/benchmark_pcre2_goose_cli.sh"

incoming_pattern=${BENCH_PCRE2_PATTERN:-needle}
incoming_literal_text=${BENCH_PCRE2_LITERAL_TEXT:-needle}
incoming_false_prefix=${BENCH_PCRE2_FALSE_PREFIX_TEXT:-dldldlne}
incoming_repeated_suffix=${BENCH_PCRE2_REPEATED_SUFFIX_TEXT:-needl}
incoming_ignore_case=${BENCH_PCRE2_IGNORE_CASE:-0}
unset BENCH_PCRE2_PATTERN BENCH_PCRE2_LITERAL_TEXT BENCH_PCRE2_FALSE_PREFIX_TEXT \
    BENCH_PCRE2_REPEATED_SUFFIX_TEXT BENCH_PCRE2_IGNORE_CASE

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == 'needle' ]] || fail "default benchmark pattern was '$pattern'"
literal_text=$(pcre2_benchmark_literal_text)
[[ "$literal_text" == 'needle' ]] || fail "default benchmark literal was '$literal_text'"
false_prefix=$(pcre2_benchmark_false_prefix_text)
[[ "$false_prefix" == 'dldldlne' ]] || fail "default false prefix was '$false_prefix'"
repeated_suffix=$(pcre2_benchmark_repeated_suffix_text)
[[ "$repeated_suffix" == 'needl' ]] || fail "default repeated suffix was '$repeated_suffix'"
ignore_case_flag=$(pcre2_benchmark_ignore_case_flag)
[[ -z "$ignore_case_flag" ]] || fail "default PCRE2 ignore-case flag was '$ignore_case_flag'"
BENCH_PCRE2_IGNORE_CASE=1
ignore_case_flag=$(pcre2_benchmark_ignore_case_flag)
[[ "$ignore_case_flag" == '-i' ]] || fail "enabled PCRE2 ignore-case flag was '$ignore_case_flag'"
if BENCH_PCRE2_IGNORE_CASE=invalid pcre2_benchmark_ignore_case_flag >/dev/null 2>&1; then
    fail 'invalid PCRE2 ignore-case setting was accepted'
fi

BENCH_PCRE2_PATTERN='needle|target-[0-9]{2}'
pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == 'needle|target-[0-9]{2}' ]] || fail "custom benchmark pattern was '$pattern'"
BENCH_PCRE2_LITERAL_TEXT='éclair'
literal_text=$(pcre2_benchmark_literal_text)
[[ "$literal_text" == 'éclair' ]] || fail "custom benchmark literal was '$literal_text'"
BENCH_PCRE2_FALSE_PREFIX_TEXT='éclaiX'
false_prefix=$(pcre2_benchmark_false_prefix_text)
[[ "$false_prefix" == 'éclaiX' ]] || fail "custom false prefix was '$false_prefix'"
BENCH_PCRE2_REPEATED_SUFFIX_TEXT='éclai'
repeated_suffix=$(pcre2_benchmark_repeated_suffix_text)
[[ "$repeated_suffix" == 'éclai' ]] || fail "custom repeated suffix was '$repeated_suffix'"

BENCH_PCRE2_PATTERN=''
pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == 'needle' ]] || fail "empty benchmark pattern did not use the default: '$pattern'"

BENCH_PCRE2_PATTERN="$incoming_pattern"
pattern=$(pcre2_benchmark_pattern)
[[ "$pattern" == "$incoming_pattern" ]] || fail "Makefile pattern was not passed through: '$pattern'"
BENCH_PCRE2_LITERAL_TEXT="$incoming_literal_text"
literal_text=$(pcre2_benchmark_literal_text)
[[ "$literal_text" == "$incoming_literal_text" ]] || fail "Makefile literal was not passed through: '$literal_text'"
BENCH_PCRE2_FALSE_PREFIX_TEXT="$incoming_false_prefix"
false_prefix=$(pcre2_benchmark_false_prefix_text)
[[ "$false_prefix" == "$incoming_false_prefix" ]] || fail "Makefile false prefix was not passed through: '$false_prefix'"
BENCH_PCRE2_REPEATED_SUFFIX_TEXT="$incoming_repeated_suffix"
repeated_suffix=$(pcre2_benchmark_repeated_suffix_text)
[[ "$repeated_suffix" == "$incoming_repeated_suffix" ]] || fail "Makefile repeated suffix was not passed through: '$repeated_suffix'"
BENCH_PCRE2_IGNORE_CASE="$incoming_ignore_case"
ignore_case_flag=$(pcre2_benchmark_ignore_case_flag)
expected_ignore_case_flag=''
if [[ "$incoming_ignore_case" == 1 ]]; then expected_ignore_case_flag='-i'; fi
[[ "$ignore_case_flag" == "$expected_ignore_case_flag" ]] \
    || fail "Makefile ignore-case setting was not passed through: '$ignore_case_flag'"

helper_binary=$(pcre2_benchmark_helper_binary /tmp/gg)
[[ "$helper_binary" == '/tmp/gg-pcre2' ]] || fail "PCRE2 helper binary path was '$helper_binary'"

TASK_TMP=$(mktemp -d /tmp/gripgrep-pcre2-benchmark-config.XXXXXX)
trap 'rm -rf -- "$TASK_TMP"' EXIT
helper_source="$TASK_TMP/pcre2.goose"
printf '%s\n' 'const PCRE2_HELPER = false;' > "$helper_source"
pcre2_benchmark_enable_helper_source "$helper_source"
rg -q '^const PCRE2_HELPER = true;$' "$helper_source" \
    || fail 'baseline source did not enable its direct PCRE2 helper'

parity_baseline="$TASK_TMP/parity-baseline"
parity_same="$TASK_TMP/parity-same"
parity_reordered="$TASK_TMP/parity-reordered"
printf 'first\nsecond\n' > "$parity_baseline"
cp -- "$parity_baseline" "$parity_same"
printf 'second\nfirst\n' > "$parity_reordered"
pcre2_benchmark_files_match stdout matching "$parity_baseline" "$parity_same" \
    || fail 'byte-identical benchmark outputs were rejected'
if pcre2_benchmark_files_match stdout reordered "$parity_baseline" "$parity_reordered" 2>/dev/null; then
    fail 'reordered benchmark output was accepted as byte-identical'
fi
pcre2_benchmark_files_match stderr matching "$parity_baseline" "$parity_same" \
    || fail 'byte-identical benchmark stderr was rejected'
if pcre2_benchmark_files_match stderr mismatch "$parity_baseline" "$parity_reordered" 2>/dev/null; then
    fail 'mismatched benchmark stderr was accepted'
fi

printf '%s\n' 'PCRE2 benchmark pattern, case flag, helper configuration, and byte-parity checks passed.'
