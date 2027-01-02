#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-bench.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
FIXTURE="$TASK_TMP/corpus"
sink=${BENCH_SINK:-null}
case "$sink" in
    null) output_path=/dev/null ;;
    file) output_path="$TASK_TMP/search.out" ;;
    *) printf 'BENCH_SINK must be null or file\n' >&2; exit 2 ;;
esac
BENCH_BINARY="${GRIPGREP_BENCH_BINARY:-}"
BIN="${BENCH_BINARY:-$TASK_TMP/gg}"
REPORT="${GRIPGREP_BENCH_REPORT:-$ROOT/BENCHMARK.md}"
CPU_AFFINITY=${GRIPGREP_BENCH_CPU_AFFINITY:-inherited from invoking process}
FILES=${GRIPGREP_BENCH_FILES:-24}
ROWS_PER_FILE=${GRIPGREP_BENCH_ROWS_PER_FILE:-25000}
NEEDLE_EVERY=${GRIPGREP_BENCH_NEEDLE_EVERY:-101}
TARGET_EVERY=${GRIPGREP_BENCH_TARGET_EVERY:-251}
NEAR_PREFIX_EVERY=${GRIPGREP_BENCH_NEAR_PREFIX_EVERY:-0}
NEAR_PREFIX_TEXT=${GRIPGREP_BENCH_NEAR_PREFIX_TEXT:-nexxxxxx}
RUNS=7
THREADS=${GRIPGREP_BENCH_THREADS:-4}
LINE_BUFFERED=${GRIPGREP_BENCH_LINE_BUFFERED:-0}
EXPECTED_CONTEXT_THREADS=${GRIPGREP_BENCH_CONTEXT_THREADS:-$THREADS}
CONTEXT_THREADS_ARG=$THREADS
if [[ "$LINE_BUFFERED" == 1 ]]; then
    EXPECTED_CONTEXT_THREADS=1
    CONTEXT_THREADS_ARG=1
elif [[ "$EXPECTED_CONTEXT_THREADS" != auto ]]; then
    CONTEXT_THREADS_ARG=$EXPECTED_CONTEXT_THREADS
fi
RIPGREP_THREADS=${GRIPGREP_BENCH_RIPGREP_THREADS:-}
CONTEXT_LINE_NUMBERS=${GRIPGREP_BENCH_CONTEXT_LINE_NUMBERS:-1}
CONTEXT_LINES=${GRIPGREP_BENCH_CONTEXT_LINES:-1}
CONTEXT_REGEX=${GRIPGREP_BENCH_CONTEXT_REGEX:-0}
CONTEXT_PCRE=${GRIPGREP_BENCH_CONTEXT_PCRE:-0}
CONTEXT_PCRE_IGNORE_CASE=${GRIPGREP_BENCH_CONTEXT_PCRE_IGNORE_CASE:-0}
MMAP=${GRIPGREP_BENCH_MMAP:-${BENCH_MMAP:-0}}
TEXT_MODE=${GRIPGREP_BENCH_TEXT:-0}
COUNT_ONLY=${GRIPGREP_BENCH_COUNT_ONLY:-0}
COLOR_MODE=${GRIPGREP_BENCH_COLOR:-never}
for value in "$FILES" "$ROWS_PER_FILE"; do
    [[ "$value" =~ ^[1-9][0-9]*$ ]] || {
        printf 'invalid benchmark corpus size: %s\n' "$value" >&2
        exit 2
    }
done
[[ "$THREADS" =~ ^[1-9][0-9]*$ ]] || {
    printf 'invalid benchmark thread count: %s\n' "$THREADS" >&2
    exit 2
}
[[ "$EXPECTED_CONTEXT_THREADS" == auto || "$EXPECTED_CONTEXT_THREADS" =~ ^[1-9][0-9]*$ ]] || {
    printf 'invalid expected context thread count: %s\n' "$EXPECTED_CONTEXT_THREADS" >&2
    exit 2
}
[[ -z "$RIPGREP_THREADS" || "$RIPGREP_THREADS" =~ ^[1-9][0-9]*$ ]] || {
    printf 'invalid ripgrep benchmark thread count: %s\n' "$RIPGREP_THREADS" >&2
    exit 2
}
[[ "$CONTEXT_LINE_NUMBERS" =~ ^[01]$ ]] || {
    printf 'invalid context line-number setting: %s\n' "$CONTEXT_LINE_NUMBERS" >&2
    exit 2
}
[[ "$CONTEXT_LINES" =~ ^[1-9][0-9]*$ ]] || {
    printf 'invalid context line count: %s\n' "$CONTEXT_LINES" >&2
    exit 2
}
[[ "$CONTEXT_REGEX" =~ ^[01]$ ]] || {
    printf 'invalid context regex setting: %s\n' "$CONTEXT_REGEX" >&2
    exit 2
}
[[ "$CONTEXT_PCRE" =~ ^[01]$ ]] || {
    printf 'invalid context PCRE2 setting: %s\n' "$CONTEXT_PCRE" >&2
    exit 2
}
[[ "$CONTEXT_PCRE_IGNORE_CASE" =~ ^[01]$ ]] || {
    printf 'invalid context PCRE2 ignore-case setting: %s\n' "$CONTEXT_PCRE_IGNORE_CASE" >&2
    exit 2
}
[[ "$CONTEXT_REGEX" != 1 || "$CONTEXT_PCRE" != 1 ]] || {
    printf '%s\n' 'context regex and PCRE2 settings are mutually exclusive' >&2
    exit 2
}
[[ "$MMAP" =~ ^[01]$ ]] || {
    printf 'invalid mmap benchmark setting: %s\n' "$MMAP" >&2
    exit 2
}
[[ "$TEXT_MODE" =~ ^[01]$ ]] || {
    printf 'invalid benchmark text-mode setting: %s\n' "$TEXT_MODE" >&2
    exit 2
}
[[ "$COUNT_ONLY" =~ ^[01]$ ]] || {
    printf 'invalid count-only benchmark setting: %s\n' "$COUNT_ONLY" >&2
    exit 2
}
[[ "$COLOR_MODE" == never || "$COLOR_MODE" == always ]] || {
    printf 'invalid benchmark color setting: %s\n' "$COLOR_MODE" >&2
    exit 2
}
[[ "$LINE_BUFFERED" =~ ^[01]$ ]] || {
    printf 'invalid benchmark line-buffered setting: %s\n' "$LINE_BUFFERED" >&2
    exit 2
}
for value in "$NEEDLE_EVERY" "$TARGET_EVERY" "$NEAR_PREFIX_EVERY"; do
    [[ "$value" =~ ^(0|[1-9][0-9]*)$ ]] || {
        printf 'invalid benchmark match interval: %s\n' "$value" >&2
        exit 2
    }
done
[[ "$NEAR_PREFIX_TEXT" =~ ^[A-Za-z0-9._-]+$ ]] || {
    printf 'invalid benchmark false-prefix token: %s\n' "$NEAR_PREFIX_TEXT" >&2
    exit 2
}
PATTERN=needle
REGEX=${GRIPGREP_BENCH_REGEX:-'needle|target-[0-9]{2}'}
CONTEXT_PCRE_PATTERN=${GRIPGREP_BENCH_CONTEXT_PCRE_PATTERN:-$REGEX}
context_line_number_text=disabled
context_pattern_text=fixed
CONTEXT_ARGS=(-C "$CONTEXT_LINES")
GREP_CONTEXT_ARGS=(-r -H -C "$CONTEXT_LINES" --group-separator=--)
GG_CONTEXT_PATTERN_ARGS=(-F "$PATTERN")
RG_CONTEXT_PATTERN_ARGS=(-F -- "$PATTERN")
GREP_CONTEXT_PATTERN_ARGS=(-F -- "$PATTERN")
if [[ "$CONTEXT_PCRE" == 1 ]]; then
    context_pattern_text=PCRE2
    GG_CONTEXT_PATTERN_ARGS=(-P "$CONTEXT_PCRE_PATTERN")
    RG_CONTEXT_PATTERN_ARGS=(-P -- "$CONTEXT_PCRE_PATTERN")
    GREP_CONTEXT_PATTERN_ARGS=(-P -e "$CONTEXT_PCRE_PATTERN")
    if [[ "$CONTEXT_PCRE_IGNORE_CASE" == 1 ]]; then
        GG_CONTEXT_PATTERN_ARGS=(-i "${GG_CONTEXT_PATTERN_ARGS[@]}")
        RG_CONTEXT_PATTERN_ARGS=(-i "${RG_CONTEXT_PATTERN_ARGS[@]}")
        GREP_CONTEXT_PATTERN_ARGS=(-i "${GREP_CONTEXT_PATTERN_ARGS[@]}")
    fi
elif [[ "$CONTEXT_REGEX" == 1 ]]; then
    context_pattern_text=regex
    GG_CONTEXT_PATTERN_ARGS=(-- "$REGEX")
    RG_CONTEXT_PATTERN_ARGS=(-- "$REGEX")
    GREP_CONTEXT_PATTERN_ARGS=(-E -- "$REGEX")
else
    GREP_CONTEXT_PATTERN_ARGS=(-F -- "$PATTERN")
fi
if [[ "$CONTEXT_LINE_NUMBERS" == 1 ]]; then
    context_line_number_text=enabled
    CONTEXT_ARGS=(-n -C "$CONTEXT_LINES")
    GREP_CONTEXT_ARGS=(-r -H -n -C "$CONTEXT_LINES" --group-separator=--)
fi
GG_COMMAND=("$BIN")
RG_COMMAND=(rg)
GREP_COMMAND=(grep)
if [[ "$LINE_BUFFERED" == 1 ]]; then
    GG_COMMAND+=(--line-buffered)
    RG_COMMAND+=(--line-buffered)
    GREP_COMMAND+=(--line-buffered)
    GREP_CONTEXT_ARGS+=(--line-buffered)
fi
if [[ "$COLOR_MODE" == always ]]; then
    GG_COMMAND+=(--color=always)
    RG_COMMAND+=(--color=always)
    GREP_COMMAND+=(--color=always)
    GREP_CONTEXT_ARGS+=(--color=always)
fi
if [[ "$MMAP" == 1 ]]; then
    GG_COMMAND+=(--mmap)
    RG_COMMAND+=(--mmap)
fi
binary_handling_description='enabled (default)'
if [[ "$TEXT_MODE" == 1 ]]; then
    GG_COMMAND+=(--text)
    RG_COMMAND+=(--text)
    GREP_COMMAND+=(--binary-files=text)
    binary_handling_description='disabled (text mode)'
fi
if [[ -n "$RIPGREP_THREADS" ]]; then RG_COMMAND+=(--threads "$RIPGREP_THREADS"); fi

rg --version > /dev/null
grep --version > /dev/null
if [[ -n "$BENCH_BINARY" ]]; then
    [[ -x "$BIN" ]] || { printf 'benchmark binary is not executable: %s\n' "$BIN" >&2; exit 2; }
else
    bash "$ROOT/scripts/gripgrep.sh" build "$BIN"
fi

SEARCH_STATUS=0
run_search_to_file() {
    local label="$1" output="$2"
    shift 2
    if "$@" > "$output"; then
        SEARCH_STATUS=0
    else
        SEARCH_STATUS=$?
    fi
    if (( SEARCH_STATUS > 1 )); then
        printf 'benchmark %s search failed with exit status %s\n' "$label" "$SEARCH_STATUS" >&2
        return "$SEARCH_STATUS"
    fi
}

run_search_to_file_with_stderr() {
    local label="$1" output="$2" stderr="$3"
    shift 3
    if "$@" > "$output" 2> "$stderr"; then
        SEARCH_STATUS=0
    else
        SEARCH_STATUS=$?
    fi
    if (( SEARCH_STATUS > 1 )); then
        printf 'benchmark %s search failed with exit status %s\n' "$label" "$SEARCH_STATUS" >&2
        return "$SEARCH_STATUS"
    fi
    if [[ -s "$stderr" ]]; then
        printf 'benchmark %s search wrote unexpected stderr to %s\n' "$label" "$stderr" >&2
        cat "$stderr" >&2
        return 1
    fi
}

run_search_discard() {
    local label="$1"
    shift
    if "$@" > "$output_path"; then
        SEARCH_STATUS=0
    else
        SEARCH_STATUS=$?
    fi
    if (( SEARCH_STATUS > 1 )); then
        printf 'benchmark %s search failed with exit status %s\n' "$label" "$SEARCH_STATUS" >&2
        return "$SEARCH_STATUS"
    fi
}

assert_search_statuses() {
    local label="$1" expected="$2"
    shift 2
    for actual in "$@"; do
        if [[ "$actual" != "$expected" ]]; then
            printf 'benchmark %s search status was %s; expected %s\n' "$label" "$actual" "$expected" >&2
            return 1
        fi
    done
}

normalize_color_output() {
    local path="$1" normalized="$1.normalized"
    if [[ "$COLOR_MODE" != always || ! -s "$path" ]]; then return 0; fi
    if ! rg -a -F -q $'\033[' "$path"; then
        printf 'benchmark expected ANSI color output in %s\n' "$path" >&2
        return 1
    fi
    sed -E 's/\x1B\[[0-?]*[ -/]*[@-~]//g' "$path" > "$normalized"
    mv -- "$normalized" "$path"
}

mkdir -p "$FIXTURE"
for ((file_number = 1; file_number <= FILES; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    start_row=$(((file_number - 1) * ROWS_PER_FILE))
    awk -v rows="$ROWS_PER_FILE" -v start_row="$start_row" -v needle_every="$NEEDLE_EVERY" -v target_every="$TARGET_EVERY" -v near_prefix_every="$NEAR_PREFIX_EVERY" -v near_prefix_text="$NEAR_PREFIX_TEXT" 'BEGIN {
        for (i = 1; i <= rows; i++) {
            row = start_row + i
            value = "haystack"
            if (needle_every > 0 && row % needle_every == 0) value = "needle"
            else if (target_every > 0 && row % target_every == 0) value = "target-42"
            else if (near_prefix_every > 0 && row % near_prefix_every == 0) value = near_prefix_text
            printf "row-%06d %s\n", row, value
        }
    }' > "$FIXTURE/$filename"
done
FALSE_PREFIX_ROWS=$(find "$FIXTURE" -type f \
    -exec awk -v near_prefix_text="$NEAR_PREFIX_TEXT" \
        'index($0, " " near_prefix_text) { count++ } END { print count + 0 }' {} + \
    | awk '{ total += $1 } END { print total + 0 }')

run_search_discard 'default thread discovery' env -u RIPGREP_THREADS "${GG_COMMAND[@]}" --debug -F "$PATTERN" "$FIXTURE" \
    2> "$TASK_TMP/default-threads.debug"
DEFAULT_THREADS=$(sed -nE 's/.*using ([0-9]+) thread\(s\).*/\1/p' "$TASK_TMP/default-threads.debug" | head -n 1)
[[ -n "$DEFAULT_THREADS" ]] || { printf 'could not determine default thread count\n' >&2; exit 1; }

assert_same_output() {
    local left="$1" right="$2"
    if ! diff -q "$left" "$right" > /dev/null; then
        printf 'output mismatch: %s vs %s\n' "$left" "$right" >&2
        diff -u "$left" "$right" | head -n 80 || true
        return 1
    fi
}

# Verify identical matching lines before comparing speed.
run_search_to_file_with_stderr 'fixed gg single-thread' "$TASK_TMP/gg_single.out" "$TASK_TMP/gg_single.stderr" \
    "${GG_COMMAND[@]}" --threads 1 -F "$PATTERN" "$FIXTURE"
gg_single_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'fixed gg parallel' "$TASK_TMP/gg_parallel.out" "$TASK_TMP/gg_parallel.stderr" \
    "${GG_COMMAND[@]}" --threads "$THREADS" -F "$PATTERN" "$FIXTURE"
gg_parallel_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'fixed gg default' "$TASK_TMP/gg_default.out" "$TASK_TMP/gg_default.stderr" \
    env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -F "$PATTERN" "$FIXTURE"
gg_default_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'fixed ripgrep' "$TASK_TMP/rg.out" "$TASK_TMP/rg.stderr" \
    "${RG_COMMAND[@]}" --no-heading -F -- "$PATTERN" "$FIXTURE"
rg_fixed_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'fixed grep' "$TASK_TMP/grep.out" "$TASK_TMP/grep.stderr" \
    "${GREP_COMMAND[@]}" -rF -- "$PATTERN" "$FIXTURE"
grep_fixed_status=$SEARCH_STATUS
normalize_color_output "$TASK_TMP/gg_single.out"
normalize_color_output "$TASK_TMP/gg_parallel.out"
normalize_color_output "$TASK_TMP/gg_default.out"
normalize_color_output "$TASK_TMP/rg.out"
normalize_color_output "$TASK_TMP/grep.out"
LC_ALL=C sort "$TASK_TMP/gg_single.out" > "$TASK_TMP/gg_single.sorted"
LC_ALL=C sort "$TASK_TMP/gg_parallel.out" > "$TASK_TMP/gg_parallel.sorted"
LC_ALL=C sort "$TASK_TMP/gg_default.out" > "$TASK_TMP/gg_default.sorted"
LC_ALL=C sort "$TASK_TMP/rg.out" > "$TASK_TMP/rg.sorted"
LC_ALL=C sort "$TASK_TMP/grep.out" > "$TASK_TMP/grep.sorted"
assert_same_output "$TASK_TMP/rg.sorted" "$TASK_TMP/gg_single.sorted"
assert_same_output "$TASK_TMP/grep.sorted" "$TASK_TMP/gg_single.sorted"
assert_same_output "$TASK_TMP/gg_single.sorted" "$TASK_TMP/gg_parallel.sorted"
assert_same_output "$TASK_TMP/gg_single.sorted" "$TASK_TMP/gg_default.sorted"
match_lines=$(wc -l < "$TASK_TMP/gg_single.out")
expected_fixed_status=0
if [[ "$match_lines" -eq 0 ]]; then expected_fixed_status=1; fi
assert_search_statuses fixed "$expected_fixed_status" "$gg_single_status" "$gg_parallel_status" \
    "$gg_default_status" "$rg_fixed_status" "$grep_fixed_status"

run_search_to_file_with_stderr 'regex gg single-thread' "$TASK_TMP/gg_single.regex.out" "$TASK_TMP/gg_single.regex.stderr" \
    "${GG_COMMAND[@]}" --threads 1 "$REGEX" "$FIXTURE"
gg_single_regex_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'regex gg parallel' "$TASK_TMP/gg_parallel.regex.out" "$TASK_TMP/gg_parallel.regex.stderr" \
    "${GG_COMMAND[@]}" --threads "$THREADS" "$REGEX" "$FIXTURE"
gg_parallel_regex_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'regex gg default' "$TASK_TMP/gg_default.regex.out" "$TASK_TMP/gg_default.regex.stderr" \
    env -u RIPGREP_THREADS "${GG_COMMAND[@]}" "$REGEX" "$FIXTURE"
gg_default_regex_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'regex ripgrep' "$TASK_TMP/rg.regex.out" "$TASK_TMP/rg.regex.stderr" \
    "${RG_COMMAND[@]}" --no-heading -- "$REGEX" "$FIXTURE"
rg_regex_status=$SEARCH_STATUS
run_search_to_file_with_stderr 'regex grep' "$TASK_TMP/grep.regex.out" "$TASK_TMP/grep.regex.stderr" \
    "${GREP_COMMAND[@]}" -rE -- "$REGEX" "$FIXTURE"
grep_regex_status=$SEARCH_STATUS
normalize_color_output "$TASK_TMP/gg_single.regex.out"
normalize_color_output "$TASK_TMP/gg_parallel.regex.out"
normalize_color_output "$TASK_TMP/gg_default.regex.out"
normalize_color_output "$TASK_TMP/rg.regex.out"
normalize_color_output "$TASK_TMP/grep.regex.out"
LC_ALL=C sort "$TASK_TMP/gg_single.regex.out" > "$TASK_TMP/gg_single.regex.sorted"
LC_ALL=C sort "$TASK_TMP/gg_parallel.regex.out" > "$TASK_TMP/gg_parallel.regex.sorted"
LC_ALL=C sort "$TASK_TMP/gg_default.regex.out" > "$TASK_TMP/gg_default.regex.sorted"
LC_ALL=C sort "$TASK_TMP/rg.regex.out" > "$TASK_TMP/rg.regex.sorted"
LC_ALL=C sort "$TASK_TMP/grep.regex.out" > "$TASK_TMP/grep.regex.sorted"
assert_same_output "$TASK_TMP/rg.regex.sorted" "$TASK_TMP/gg_single.regex.sorted"
assert_same_output "$TASK_TMP/grep.regex.sorted" "$TASK_TMP/gg_single.regex.sorted"
assert_same_output "$TASK_TMP/gg_single.regex.sorted" "$TASK_TMP/gg_parallel.regex.sorted"
assert_same_output "$TASK_TMP/gg_single.regex.sorted" "$TASK_TMP/gg_default.regex.sorted"
regex_match_lines=$(wc -l < "$TASK_TMP/gg_single.regex.out")
expected_regex_status=0
if [[ "$regex_match_lines" -eq 0 ]]; then expected_regex_status=1; fi
assert_search_statuses regex "$expected_regex_status" "$gg_single_regex_status" \
    "$gg_parallel_regex_status" "$gg_default_regex_status" "$rg_regex_status" "$grep_regex_status"
fixed_preflight_bytes=$(wc -c < "$TASK_TMP/gg_single.sorted")
regex_preflight_bytes=$(wc -c < "$TASK_TMP/gg_single.regex.sorted")

expected_context_status=$expected_fixed_status
if [[ "$CONTEXT_REGEX" == 1 || "$CONTEXT_PCRE" == 1 ]]; then expected_context_status=$expected_regex_status; fi
run_search_to_file 'context gg single-thread' "$TASK_TMP/gg.context_single.out" \
    "${GG_COMMAND[@]}" --threads 1 "${CONTEXT_ARGS[@]}" "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" \
    2> "$TASK_TMP/gg.context_single.stderr"
gg_context_single_status=$SEARCH_STATUS
run_search_to_file 'context gg parallel' "$TASK_TMP/gg.context.out" \
    "${GG_COMMAND[@]}" --threads "$CONTEXT_THREADS_ARG" --debug "${CONTEXT_ARGS[@]}" \
    "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" \
    2> "$TASK_TMP/context-threads.debug"
gg_context_parallel_status=$SEARCH_STATUS
CONTEXT_THREADS=$(sed -nE 's/.*using ([0-9]+) thread\(s\).*/\1/p' "$TASK_TMP/context-threads.debug" | head -n 1)
[[ "$CONTEXT_THREADS" =~ ^[1-9][0-9]*$ ]] || {
    printf 'could not determine context worker count from:\n' >&2
    cat "$TASK_TMP/context-threads.debug" >&2
    exit 1
}
if [[ "$EXPECTED_CONTEXT_THREADS" != auto && "$CONTEXT_THREADS" != "$EXPECTED_CONTEXT_THREADS" ]]; then
    printf 'context search used %s threads; expected %s. Debug output:\n' \
        "$CONTEXT_THREADS" "$EXPECTED_CONTEXT_THREADS" >&2
    cat "$TASK_TMP/context-threads.debug" >&2
    exit 1
fi
run_search_to_file 'context gg default' "$TASK_TMP/gg.context_default.out" \
    env -u RIPGREP_THREADS "${GG_COMMAND[@]}" --debug "${CONTEXT_ARGS[@]}" \
    "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" \
    2> "$TASK_TMP/context-default-threads.debug"
gg_context_default_status=$SEARCH_STATUS
DEFAULT_CONTEXT_THREADS=$(sed -nE 's/.*using ([0-9]+) thread\(s\).*/\1/p' \
    "$TASK_TMP/context-default-threads.debug" | head -n 1)
[[ "$DEFAULT_CONTEXT_THREADS" =~ ^[1-9][0-9]*$ ]] || {
    printf 'could not determine automatic context worker count from:\n' >&2
    cat "$TASK_TMP/context-default-threads.debug" >&2
    exit 1
}
run_search_to_file 'context ripgrep' "$TASK_TMP/rg.context.out" \
    "${RG_COMMAND[@]}" --no-heading "${CONTEXT_ARGS[@]}" \
    "${RG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" 2> "$TASK_TMP/rg.context.stderr"
rg_context_status=$SEARCH_STATUS
run_search_to_file 'context grep' "$TASK_TMP/grep.context.out" \
    grep "${GREP_CONTEXT_ARGS[@]}" "${GREP_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" \
    2> "$TASK_TMP/grep.context.stderr"
grep_context_status=$SEARCH_STATUS
for stderr_path in "$TASK_TMP/gg.context_single.stderr" "$TASK_TMP/rg.context.stderr" \
    "$TASK_TMP/grep.context.stderr"; do
    if [[ -s "$stderr_path" ]]; then
        printf 'context %s search wrote unexpected stderr to %s\n' "$context_pattern_text" "$stderr_path" >&2
        cat "$stderr_path" >&2
        exit 1
    fi
done
context_file_paths=("$FIXTURE"/*)
explicit_context_args=(-C "$CONTEXT_LINES")
explicit_grep_context_args=(-h -C "$CONTEXT_LINES" --group-separator=--)
if [[ "$CONTEXT_LINE_NUMBERS" == 1 ]]; then
    explicit_context_args=(-n -C "$CONTEXT_LINES")
    explicit_grep_context_args=(-h -n -C "$CONTEXT_LINES" --group-separator=--)
fi
context_explicit_gg_all="$TASK_TMP/context-explicit.gg.all.out"
context_explicit_rg_all="$TASK_TMP/context-explicit.rg.all.out"
context_explicit_grep_all="$TASK_TMP/context-explicit.grep.all.out"
: > "$context_explicit_gg_all"
: > "$context_explicit_rg_all"
: > "$context_explicit_grep_all"
context_explicit_aggregate_status=1
for ((context_file_index = 0; context_file_index < ${#context_file_paths[@]}; context_file_index++)); do
    context_file=${context_file_paths[$context_file_index]}
    run_search_to_file 'context explicit gg' "$TASK_TMP/context-explicit.gg.part.out" \
        "${GG_COMMAND[@]}" --threads 1 --no-filename "${explicit_context_args[@]}" \
        "${GG_CONTEXT_PATTERN_ARGS[@]}" "$context_file" \
        2> "$TASK_TMP/context-explicit.gg.stderr"
    context_file_gg_status=$SEARCH_STATUS
    run_search_to_file 'context explicit ripgrep' "$TASK_TMP/context-explicit.rg.part.out" \
        "${RG_COMMAND[@]}" --no-heading --no-filename "${explicit_context_args[@]}" \
        "${RG_CONTEXT_PATTERN_ARGS[@]}" "$context_file" \
        2> "$TASK_TMP/context-explicit.rg.stderr"
    context_file_rg_status=$SEARCH_STATUS
    run_search_to_file 'context explicit grep' "$TASK_TMP/context-explicit.grep.part.out" \
        "${GREP_COMMAND[@]}" "${explicit_grep_context_args[@]}" \
        "${GREP_CONTEXT_PATTERN_ARGS[@]}" "$context_file" \
        2> "$TASK_TMP/context-explicit.grep.stderr"
    context_file_grep_status=$SEARCH_STATUS
    assert_search_statuses "context $context_pattern_text explicit-operand parity" \
        "$context_file_gg_status" "$context_file_rg_status" "$context_file_grep_status"
    if [[ "$context_file_gg_status" == 0 ]]; then context_explicit_aggregate_status=0; fi
    for stderr_path in "$TASK_TMP/context-explicit.gg.stderr" "$TASK_TMP/context-explicit.rg.stderr" \
        "$TASK_TMP/context-explicit.grep.stderr"; do
        if [[ -s "$stderr_path" ]]; then
            printf 'context %s explicit-operand search wrote unexpected stderr to %s\n' \
                "$context_pattern_text" "$stderr_path" >&2
            cat "$stderr_path" >&2
            exit 1
        fi
    done
    normalize_color_output "$TASK_TMP/context-explicit.gg.part.out"
    normalize_color_output "$TASK_TMP/context-explicit.rg.part.out"
    normalize_color_output "$TASK_TMP/context-explicit.grep.part.out"
    cat "$TASK_TMP/context-explicit.gg.part.out" >> "$context_explicit_gg_all"
    cat "$TASK_TMP/context-explicit.rg.part.out" >> "$context_explicit_rg_all"
    cat "$TASK_TMP/context-explicit.grep.part.out" >> "$context_explicit_grep_all"
done
if [[ "$context_explicit_aggregate_status" -ne "$expected_context_status" ]]; then
    printf 'context %s explicit-operand aggregate status was %s, expected %s\n' \
        "$context_pattern_text" "$context_explicit_aggregate_status" "$expected_context_status" >&2
    exit 1
fi
if ! cmp -s "$context_explicit_gg_all" "$context_explicit_rg_all" || \
   ! cmp -s "$context_explicit_gg_all" "$context_explicit_grep_all"; then
    printf 'context %s explicit-operand stdout differed between gg, rg, and grep\n' \
        "$context_pattern_text" >&2
    diff -u "$context_explicit_gg_all" "$context_explicit_rg_all" | head -n 80 >&2 || true
    diff -u "$context_explicit_gg_all" "$context_explicit_grep_all" | head -n 80 >&2 || true
    exit 1
fi
context_exact_bytes=$(wc -c < "$context_explicit_gg_all")
normalize_color_output "$TASK_TMP/gg.context_single.out"
normalize_color_output "$TASK_TMP/gg.context.out"
normalize_color_output "$TASK_TMP/gg.context_default.out"
normalize_color_output "$TASK_TMP/rg.context.out"
normalize_color_output "$TASK_TMP/grep.context.out"
LC_ALL=C sort "$TASK_TMP/gg.context_single.out" > "$TASK_TMP/gg.context_single.sorted"
LC_ALL=C sort "$TASK_TMP/gg.context.out" > "$TASK_TMP/gg.context.sorted"
LC_ALL=C sort "$TASK_TMP/gg.context_default.out" > "$TASK_TMP/gg.context_default.sorted"
LC_ALL=C sort "$TASK_TMP/rg.context.out" > "$TASK_TMP/rg.context.sorted"
LC_ALL=C sort "$TASK_TMP/grep.context.out" > "$TASK_TMP/grep.context.sorted"
assert_same_output "$TASK_TMP/rg.context.sorted" "$TASK_TMP/gg.context.sorted"
assert_same_output "$TASK_TMP/grep.context.sorted" "$TASK_TMP/gg.context.sorted"
assert_same_output "$TASK_TMP/gg.context_single.sorted" "$TASK_TMP/gg.context.sorted"
assert_same_output "$TASK_TMP/gg.context_default.sorted" "$TASK_TMP/gg.context.sorted"
context_output_lines=$(wc -l < "$TASK_TMP/gg.context.out")
assert_search_statuses context "$expected_context_status" "$gg_context_single_status" \
    "$gg_context_parallel_status" "$gg_context_default_status" "$rg_context_status" "$grep_context_status"

if [[ "$COUNT_ONLY" == 1 ]]; then
    run_search_to_file 'count-only fixed gg single-thread' "$TASK_TMP/gg.count_single.out" \
        "${GG_COMMAND[@]}" --threads 1 -c -H -F "$PATTERN" "$FIXTURE"
    gg_count_single_status=$SEARCH_STATUS
    run_search_to_file 'count-only fixed gg parallel' "$TASK_TMP/gg.count_parallel.out" \
        "${GG_COMMAND[@]}" --threads "$THREADS" -c -H -F "$PATTERN" "$FIXTURE"
    gg_count_parallel_status=$SEARCH_STATUS
    run_search_to_file 'count-only fixed gg default' "$TASK_TMP/gg.count_default.out" \
        env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -c -H -F "$PATTERN" "$FIXTURE"
    gg_count_default_status=$SEARCH_STATUS
    run_search_to_file 'count-only fixed ripgrep' "$TASK_TMP/rg.count.out" \
        "${RG_COMMAND[@]}" --no-heading --count --with-filename -F -- "$PATTERN" "$FIXTURE"
    rg_count_status=$SEARCH_STATUS
    run_search_to_file 'count-only fixed grep' "$TASK_TMP/grep.count.out" \
        "${GREP_COMMAND[@]}" -rH -cF -- "$PATTERN" "$FIXTURE"
    grep_count_status=$SEARCH_STATUS
    sed -E '/:0$/d' "$TASK_TMP/grep.count.out" > "$TASK_TMP/grep.count.nonzero.out"
    for label in gg.count_single gg.count_parallel gg.count_default rg.count; do
        LC_ALL=C sort "$TASK_TMP/$label.out" > "$TASK_TMP/$label.sorted"
    done
    LC_ALL=C sort "$TASK_TMP/grep.count.nonzero.out" > "$TASK_TMP/grep.count.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.sorted" "$TASK_TMP/gg.count_parallel.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.sorted" "$TASK_TMP/gg.count_default.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.sorted" "$TASK_TMP/rg.count.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.sorted" "$TASK_TMP/grep.count.sorted"
    count_fixed_total=$(awk -F: '{ total += $NF } END { print total + 0 }' "$TASK_TMP/gg.count_single.out")
    [[ "$count_fixed_total" == "$match_lines" ]] || {
        printf 'count-only fixed total was %s; full output had %s matching lines\n' \
            "$count_fixed_total" "$match_lines" >&2
        exit 1
    }
    assert_search_statuses 'count-only fixed' "$expected_fixed_status" \
        "$gg_count_single_status" "$gg_count_parallel_status" "$gg_count_default_status" \
        "$rg_count_status" "$grep_count_status"

    run_search_to_file 'count-only regex gg single-thread' "$TASK_TMP/gg.count_single.regex.out" \
        "${GG_COMMAND[@]}" --threads 1 -c -H -- "$REGEX" "$FIXTURE"
    gg_count_single_regex_status=$SEARCH_STATUS
    run_search_to_file 'count-only regex gg parallel' "$TASK_TMP/gg.count_parallel.regex.out" \
        "${GG_COMMAND[@]}" --threads "$THREADS" -c -H -- "$REGEX" "$FIXTURE"
    gg_count_parallel_regex_status=$SEARCH_STATUS
    run_search_to_file 'count-only regex gg default' "$TASK_TMP/gg.count_default.regex.out" \
        env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -c -H -- "$REGEX" "$FIXTURE"
    gg_count_default_regex_status=$SEARCH_STATUS
    run_search_to_file 'count-only regex ripgrep' "$TASK_TMP/rg.count.regex.out" \
        "${RG_COMMAND[@]}" --no-heading --count --with-filename -- "$REGEX" "$FIXTURE"
    rg_count_regex_status=$SEARCH_STATUS
    run_search_to_file 'count-only regex grep' "$TASK_TMP/grep.count.regex.out" \
        "${GREP_COMMAND[@]}" -rH -cE -- "$REGEX" "$FIXTURE"
    grep_count_regex_status=$SEARCH_STATUS
    sed -E '/:0$/d' "$TASK_TMP/grep.count.regex.out" > "$TASK_TMP/grep.count.regex.nonzero.out"
    for label in gg.count_single.regex gg.count_parallel.regex gg.count_default.regex rg.count.regex; do
        LC_ALL=C sort "$TASK_TMP/$label.out" > "$TASK_TMP/$label.sorted"
    done
    LC_ALL=C sort "$TASK_TMP/grep.count.regex.nonzero.out" > "$TASK_TMP/grep.count.regex.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.regex.sorted" "$TASK_TMP/gg.count_parallel.regex.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.regex.sorted" "$TASK_TMP/gg.count_default.regex.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.regex.sorted" "$TASK_TMP/rg.count.regex.sorted"
    assert_same_output "$TASK_TMP/gg.count_single.regex.sorted" "$TASK_TMP/grep.count.regex.sorted"
    count_regex_total=$(awk -F: '{ total += $NF } END { print total + 0 }' "$TASK_TMP/gg.count_single.regex.out")
    [[ "$count_regex_total" == "$regex_match_lines" ]] || {
        printf 'count-only regex total was %s; full output had %s matching lines\n' \
            "$count_regex_total" "$regex_match_lines" >&2
        exit 1
    }
    assert_search_statuses 'count-only regex' "$expected_regex_status" \
        "$gg_count_single_regex_status" "$gg_count_parallel_regex_status" \
        "$gg_count_default_regex_status" "$rg_count_regex_status" "$grep_count_regex_status"
fi

measure() {
    local label="$1"
    shift
    local started finished status
    started=$(date +%s%N)
    if "$@" > "$output_path"; then
        status=0
    else
        status=$?
    fi
    finished=$(date +%s%N)
    local expected=$expected_fixed_status
    if [[ "$label" == *_regex ]]; then expected=$expected_regex_status; fi
    if [[ "$label" == *context* ]]; then expected=$expected_context_status; fi
    assert_search_statuses "$label" "$expected" "$status"
    if [[ "$sink" == file && "$status" == 0 && ! -s "$output_path" ]]; then
        printf 'missing timed output for %s\n' "$label" >&2
        exit 1
    fi
    printf '%s\n' "$((finished - started))" >> "$TASK_TMP/$label.times"
}

measure_fixed() {
    case "$1" in
        gg_single) measure gg_single "${GG_COMMAND[@]}" --threads 1 -F "$PATTERN" "$FIXTURE" ;;
        gg_parallel) measure gg_parallel "${GG_COMMAND[@]}" --threads "$THREADS" -F "$PATTERN" "$FIXTURE" ;;
        gg_default) measure gg_default env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -F "$PATTERN" "$FIXTURE" ;;
        rg) measure rg "${RG_COMMAND[@]}" --no-heading -F -- "$PATTERN" "$FIXTURE" ;;
        grep) measure grep "${GREP_COMMAND[@]}" -rF -- "$PATTERN" "$FIXTURE" ;;
    esac
}

measure_regex() {
    case "$1" in
        gg_single) measure gg_single_regex "${GG_COMMAND[@]}" --threads 1 "$REGEX" "$FIXTURE" ;;
        gg_parallel) measure gg_parallel_regex "${GG_COMMAND[@]}" --threads "$THREADS" "$REGEX" "$FIXTURE" ;;
        gg_default) measure gg_default_regex env -u RIPGREP_THREADS "${GG_COMMAND[@]}" "$REGEX" "$FIXTURE" ;;
        rg) measure rg_regex "${RG_COMMAND[@]}" --no-heading -- "$REGEX" "$FIXTURE" ;;
        grep) measure grep_regex "${GREP_COMMAND[@]}" -rE -- "$REGEX" "$FIXTURE" ;;
    esac
}

measure_context() {
    case "$1" in
        gg_single) measure gg_context_single "${GG_COMMAND[@]}" --threads 1 "${CONTEXT_ARGS[@]}" "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" ;;
        gg_parallel) measure gg_context_parallel "${GG_COMMAND[@]}" --threads "$THREADS" "${CONTEXT_ARGS[@]}" "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" ;;
        gg_default) measure gg_context_default env -u RIPGREP_THREADS "${GG_COMMAND[@]}" "${CONTEXT_ARGS[@]}" "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" ;;
        rg) measure rg_context "${RG_COMMAND[@]}" --no-heading "${CONTEXT_ARGS[@]}" "${RG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" ;;
        grep) measure grep_context "${GREP_COMMAND[@]}" "${GREP_CONTEXT_ARGS[@]}" "${GREP_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE" ;;
    esac
}

measure_count_fixed() {
    case "$1" in
        gg_single) measure gg_count_single "${GG_COMMAND[@]}" --threads 1 -c -H -F "$PATTERN" "$FIXTURE" ;;
        gg_parallel) measure gg_count_parallel "${GG_COMMAND[@]}" --threads "$THREADS" -c -H -F "$PATTERN" "$FIXTURE" ;;
        gg_default) measure gg_count_default env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -c -H -F "$PATTERN" "$FIXTURE" ;;
        rg) measure rg_count "${RG_COMMAND[@]}" --no-heading --count --with-filename -F -- "$PATTERN" "$FIXTURE" ;;
        grep) measure grep_count "${GREP_COMMAND[@]}" -rH -cF -- "$PATTERN" "$FIXTURE" ;;
    esac
}

measure_count_regex() {
    case "$1" in
        gg_single) measure gg_count_single_regex "${GG_COMMAND[@]}" --threads 1 -c -H -- "$REGEX" "$FIXTURE" ;;
        gg_parallel) measure gg_count_parallel_regex "${GG_COMMAND[@]}" --threads "$THREADS" -c -H -- "$REGEX" "$FIXTURE" ;;
        gg_default) measure gg_count_default_regex env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -c -H -- "$REGEX" "$FIXTURE" ;;
        rg) measure rg_count_regex "${RG_COMMAND[@]}" --no-heading --count --with-filename -- "$REGEX" "$FIXTURE" ;;
        grep) measure grep_count_regex "${GREP_COMMAND[@]}" -rH -cE -- "$REGEX" "$FIXTURE" ;;
    esac
}

# Warm the page cache once, then collect repeated measurements.
run_search_discard 'fixed gg single-thread warmup' "${GG_COMMAND[@]}" --threads 1 -F "$PATTERN" "$FIXTURE"
run_search_discard 'fixed gg parallel warmup' "${GG_COMMAND[@]}" --threads "$THREADS" -F "$PATTERN" "$FIXTURE"
run_search_discard 'fixed gg default warmup' env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -F "$PATTERN" "$FIXTURE"
run_search_discard 'fixed ripgrep warmup' "${RG_COMMAND[@]}" --no-heading -F -- "$PATTERN" "$FIXTURE"
run_search_discard 'fixed grep warmup' "${GREP_COMMAND[@]}" -rF -- "$PATTERN" "$FIXTURE"
run_search_discard 'regex gg single-thread warmup' "${GG_COMMAND[@]}" --threads 1 "$REGEX" "$FIXTURE"
run_search_discard 'regex gg parallel warmup' "${GG_COMMAND[@]}" --threads "$THREADS" "$REGEX" "$FIXTURE"
run_search_discard 'regex gg default warmup' env -u RIPGREP_THREADS "${GG_COMMAND[@]}" "$REGEX" "$FIXTURE"
run_search_discard 'regex ripgrep warmup' "${RG_COMMAND[@]}" --no-heading -- "$REGEX" "$FIXTURE"
run_search_discard 'regex grep warmup' "${GREP_COMMAND[@]}" -rE -- "$REGEX" "$FIXTURE"
run_search_discard 'context gg single-thread warmup' "${GG_COMMAND[@]}" --threads 1 "${CONTEXT_ARGS[@]}" "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE"
run_search_discard 'context gg parallel warmup' "${GG_COMMAND[@]}" --threads "$THREADS" "${CONTEXT_ARGS[@]}" "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE"
run_search_discard 'context gg default warmup' env -u RIPGREP_THREADS "${GG_COMMAND[@]}" "${CONTEXT_ARGS[@]}" "${GG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE"
run_search_discard 'context ripgrep warmup' "${RG_COMMAND[@]}" --no-heading "${CONTEXT_ARGS[@]}" "${RG_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE"
run_search_discard 'context grep warmup' "${GREP_COMMAND[@]}" "${GREP_CONTEXT_ARGS[@]}" "${GREP_CONTEXT_PATTERN_ARGS[@]}" "$FIXTURE"
fixed_order=(gg_single gg_parallel gg_default rg grep)
regex_order=(gg_single gg_parallel gg_default rg grep)
context_order=(gg_single gg_parallel gg_default rg grep)
if [[ "$COUNT_ONLY" == 1 ]]; then
    run_search_discard 'count-only fixed gg single-thread warmup' "${GG_COMMAND[@]}" --threads 1 -c -H -F "$PATTERN" "$FIXTURE"
    run_search_discard 'count-only fixed gg parallel warmup' "${GG_COMMAND[@]}" --threads "$THREADS" -c -H -F "$PATTERN" "$FIXTURE"
    run_search_discard 'count-only fixed gg default warmup' env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -c -H -F "$PATTERN" "$FIXTURE"
    run_search_discard 'count-only fixed ripgrep warmup' "${RG_COMMAND[@]}" --no-heading --count --with-filename -F -- "$PATTERN" "$FIXTURE"
    run_search_discard 'count-only fixed grep warmup' "${GREP_COMMAND[@]}" -rH -cF -- "$PATTERN" "$FIXTURE"
    run_search_discard 'count-only regex gg single-thread warmup' "${GG_COMMAND[@]}" --threads 1 -c -H -- "$REGEX" "$FIXTURE"
    run_search_discard 'count-only regex gg parallel warmup' "${GG_COMMAND[@]}" --threads "$THREADS" -c -H -- "$REGEX" "$FIXTURE"
    run_search_discard 'count-only regex gg default warmup' env -u RIPGREP_THREADS "${GG_COMMAND[@]}" -c -H -- "$REGEX" "$FIXTURE"
    run_search_discard 'count-only regex ripgrep warmup' "${RG_COMMAND[@]}" --no-heading --count --with-filename -- "$REGEX" "$FIXTURE"
    run_search_discard 'count-only regex grep warmup' "${GREP_COMMAND[@]}" -rH -cE -- "$REGEX" "$FIXTURE"
fi
for ((run = 1; run <= RUNS; run++)); do
    for step in 0 1 2 3 4; do
        index=$(((run + step - 1) % ${#fixed_order[@]}))
        measure_fixed "${fixed_order[$index]}"
        measure_regex "${regex_order[$index]}"
        if [[ "$COUNT_ONLY" == 1 ]]; then
            measure_count_fixed "${fixed_order[$index]}"
            measure_count_regex "${regex_order[$index]}"
        fi
        if ((index < ${#context_order[@]})); then
            measure_context "${context_order[$index]}"
        fi
    done
done

median_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n "$((RUNS / 2 + 1))p"; }
min_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n '1p'; }
max_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n "${RUNS}p"; }
format_ms() { awk -v ns="$1" 'BEGIN { printf "%.3f", ns / 1000000 }'; }
format_mibs() { awk -v bytes="$1" -v ns="$2" 'BEGIN { printf "%.1f", bytes / (ns / 1000000000) / 1048576 }'; }
ratio() { awk -v n="$1" -v d="$2" 'BEGIN { printf "%.2fx", n / d }'; }
samples() { awk 'BEGIN { separator = "" } { printf "%s%s", separator, $0; separator = " " }' "$1"; }

fixture_bytes=$(du -sb "$FIXTURE" | awk '{ print $1 }')
gg_single_median=$(median_ns gg_single)
gg_parallel_median=$(median_ns gg_parallel)
gg_default_median=$(median_ns gg_default)
rg_median=$(median_ns rg)
grep_median=$(median_ns grep)
gg_single_regex_median=$(median_ns gg_single_regex)
gg_parallel_regex_median=$(median_ns gg_parallel_regex)
gg_default_regex_median=$(median_ns gg_default_regex)
rg_regex_median=$(median_ns rg_regex)
grep_regex_median=$(median_ns grep_regex)
gg_context_single_median=$(median_ns gg_context_single)
gg_context_parallel_median=$(median_ns gg_context_parallel)
gg_context_default_median=$(median_ns gg_context_default)
rg_context_median=$(median_ns rg_context)
grep_context_median=$(median_ns grep_context)
gg_single_min=$(min_ns gg_single); gg_single_max=$(max_ns gg_single)
gg_parallel_min=$(min_ns gg_parallel); gg_parallel_max=$(max_ns gg_parallel)
gg_default_min=$(min_ns gg_default); gg_default_max=$(max_ns gg_default)
rg_min=$(min_ns rg); rg_max=$(max_ns rg)
grep_min=$(min_ns grep); grep_max=$(max_ns grep)
gg_single_regex_min=$(min_ns gg_single_regex); gg_single_regex_max=$(max_ns gg_single_regex)
gg_parallel_regex_min=$(min_ns gg_parallel_regex); gg_parallel_regex_max=$(max_ns gg_parallel_regex)
gg_default_regex_min=$(min_ns gg_default_regex); gg_default_regex_max=$(max_ns gg_default_regex)
rg_regex_min=$(min_ns rg_regex); rg_regex_max=$(max_ns rg_regex)
grep_regex_min=$(min_ns grep_regex); grep_regex_max=$(max_ns grep_regex)
gg_context_single_min=$(min_ns gg_context_single); gg_context_single_max=$(max_ns gg_context_single)
gg_context_parallel_min=$(min_ns gg_context_parallel); gg_context_parallel_max=$(max_ns gg_context_parallel)
gg_context_default_min=$(min_ns gg_context_default); gg_context_default_max=$(max_ns gg_context_default)
rg_context_min=$(min_ns rg_context); rg_context_max=$(max_ns rg_context)
grep_context_min=$(min_ns grep_context); grep_context_max=$(max_ns grep_context)
gg_single_ms=$(format_ms "$gg_single_median"); gg_parallel_ms=$(format_ms "$gg_parallel_median"); gg_default_ms=$(format_ms "$gg_default_median")
rg_ms=$(format_ms "$rg_median"); grep_ms=$(format_ms "$grep_median")
gg_single_regex_ms=$(format_ms "$gg_single_regex_median"); gg_parallel_regex_ms=$(format_ms "$gg_parallel_regex_median"); gg_default_regex_ms=$(format_ms "$gg_default_regex_median")
rg_regex_ms=$(format_ms "$rg_regex_median"); grep_regex_ms=$(format_ms "$grep_regex_median")
gg_context_single_ms=$(format_ms "$gg_context_single_median"); gg_context_parallel_ms=$(format_ms "$gg_context_parallel_median")
gg_context_default_ms=$(format_ms "$gg_context_default_median")
rg_context_ms=$(format_ms "$rg_context_median"); grep_context_ms=$(format_ms "$grep_context_median")
gg_single_range="$(format_ms "$gg_single_min")–$(format_ms "$gg_single_max")"
gg_parallel_range="$(format_ms "$gg_parallel_min")–$(format_ms "$gg_parallel_max")"
gg_default_range="$(format_ms "$gg_default_min")–$(format_ms "$gg_default_max")"
rg_range="$(format_ms "$rg_min")–$(format_ms "$rg_max")"
grep_range="$(format_ms "$grep_min")–$(format_ms "$grep_max")"
gg_single_regex_range="$(format_ms "$gg_single_regex_min")–$(format_ms "$gg_single_regex_max")"
gg_parallel_regex_range="$(format_ms "$gg_parallel_regex_min")–$(format_ms "$gg_parallel_regex_max")"
gg_default_regex_range="$(format_ms "$gg_default_regex_min")–$(format_ms "$gg_default_regex_max")"
rg_regex_range="$(format_ms "$rg_regex_min")–$(format_ms "$rg_regex_max")"
grep_regex_range="$(format_ms "$grep_regex_min")–$(format_ms "$grep_regex_max")"
gg_context_single_range="$(format_ms "$gg_context_single_min")–$(format_ms "$gg_context_single_max")"
gg_context_parallel_range="$(format_ms "$gg_context_parallel_min")–$(format_ms "$gg_context_parallel_max")"
gg_context_default_range="$(format_ms "$gg_context_default_min")–$(format_ms "$gg_context_default_max")"
rg_context_range="$(format_ms "$rg_context_min")–$(format_ms "$rg_context_max")"
grep_context_range="$(format_ms "$grep_context_min")–$(format_ms "$grep_context_max")"
gg_single_mibs=$(format_mibs "$fixture_bytes" "$gg_single_median")
gg_parallel_mibs=$(format_mibs "$fixture_bytes" "$gg_parallel_median")
gg_default_mibs=$(format_mibs "$fixture_bytes" "$gg_default_median")
rg_mibs=$(format_mibs "$fixture_bytes" "$rg_median")
grep_mibs=$(format_mibs "$fixture_bytes" "$grep_median")
gg_single_regex_mibs=$(format_mibs "$fixture_bytes" "$gg_single_regex_median")
gg_parallel_regex_mibs=$(format_mibs "$fixture_bytes" "$gg_parallel_regex_median")
gg_default_regex_mibs=$(format_mibs "$fixture_bytes" "$gg_default_regex_median")
rg_regex_mibs=$(format_mibs "$fixture_bytes" "$rg_regex_median")
grep_regex_mibs=$(format_mibs "$fixture_bytes" "$grep_regex_median")
gg_context_single_mibs=$(format_mibs "$fixture_bytes" "$gg_context_single_median")
gg_context_parallel_mibs=$(format_mibs "$fixture_bytes" "$gg_context_parallel_median")
gg_context_default_mibs=$(format_mibs "$fixture_bytes" "$gg_context_default_median")
rg_context_mibs=$(format_mibs "$fixture_bytes" "$rg_context_median")
grep_context_mibs=$(format_mibs "$fixture_bytes" "$grep_context_median")
if [[ "$COUNT_ONLY" == 1 ]]; then
    gg_count_single_median=$(median_ns gg_count_single)
    gg_count_parallel_median=$(median_ns gg_count_parallel)
    gg_count_default_median=$(median_ns gg_count_default)
    rg_count_median=$(median_ns rg_count)
    grep_count_median=$(median_ns grep_count)
    gg_count_single_regex_median=$(median_ns gg_count_single_regex)
    gg_count_parallel_regex_median=$(median_ns gg_count_parallel_regex)
    gg_count_default_regex_median=$(median_ns gg_count_default_regex)
    rg_count_regex_median=$(median_ns rg_count_regex)
    grep_count_regex_median=$(median_ns grep_count_regex)
    gg_count_single_range="$(format_ms "$(min_ns gg_count_single)")–$(format_ms "$(max_ns gg_count_single)")"
    gg_count_parallel_range="$(format_ms "$(min_ns gg_count_parallel)")–$(format_ms "$(max_ns gg_count_parallel)")"
    gg_count_default_range="$(format_ms "$(min_ns gg_count_default)")–$(format_ms "$(max_ns gg_count_default)")"
    rg_count_range="$(format_ms "$(min_ns rg_count)")–$(format_ms "$(max_ns rg_count)")"
    grep_count_range="$(format_ms "$(min_ns grep_count)")–$(format_ms "$(max_ns grep_count)")"
    gg_count_single_regex_range="$(format_ms "$(min_ns gg_count_single_regex)")–$(format_ms "$(max_ns gg_count_single_regex)")"
    gg_count_parallel_regex_range="$(format_ms "$(min_ns gg_count_parallel_regex)")–$(format_ms "$(max_ns gg_count_parallel_regex)")"
    gg_count_default_regex_range="$(format_ms "$(min_ns gg_count_default_regex)")–$(format_ms "$(max_ns gg_count_default_regex)")"
    rg_count_regex_range="$(format_ms "$(min_ns rg_count_regex)")–$(format_ms "$(max_ns rg_count_regex)")"
    grep_count_regex_range="$(format_ms "$(min_ns grep_count_regex)")–$(format_ms "$(max_ns grep_count_regex)")"
    gg_count_single_ms=$(format_ms "$gg_count_single_median")
    gg_count_parallel_ms=$(format_ms "$gg_count_parallel_median")
    gg_count_default_ms=$(format_ms "$gg_count_default_median")
    rg_count_ms=$(format_ms "$rg_count_median")
    grep_count_ms=$(format_ms "$grep_count_median")
    gg_count_single_regex_ms=$(format_ms "$gg_count_single_regex_median")
    gg_count_parallel_regex_ms=$(format_ms "$gg_count_parallel_regex_median")
    gg_count_default_regex_ms=$(format_ms "$gg_count_default_regex_median")
    rg_count_regex_ms=$(format_ms "$rg_count_regex_median")
    grep_count_regex_ms=$(format_ms "$grep_count_regex_median")
    gg_count_single_mibs=$(format_mibs "$fixture_bytes" "$gg_count_single_median")
    gg_count_parallel_mibs=$(format_mibs "$fixture_bytes" "$gg_count_parallel_median")
    gg_count_default_mibs=$(format_mibs "$fixture_bytes" "$gg_count_default_median")
    rg_count_mibs=$(format_mibs "$fixture_bytes" "$rg_count_median")
    grep_count_mibs=$(format_mibs "$fixture_bytes" "$grep_count_median")
    gg_count_single_regex_mibs=$(format_mibs "$fixture_bytes" "$gg_count_single_regex_median")
    gg_count_parallel_regex_mibs=$(format_mibs "$fixture_bytes" "$gg_count_parallel_regex_median")
    gg_count_default_regex_mibs=$(format_mibs "$fixture_bytes" "$gg_count_default_regex_median")
    rg_count_regex_mibs=$(format_mibs "$fixture_bytes" "$rg_count_regex_median")
    grep_count_regex_mibs=$(format_mibs "$fixture_bytes" "$grep_count_regex_median")
    gg_fixed_count_slowdown=$(ratio "$gg_count_parallel_median" "$gg_parallel_median")
    gg_regex_count_slowdown=$(ratio "$gg_count_parallel_regex_median" "$gg_parallel_regex_median")
fi
gg_fixed_speedup=$(ratio "$gg_single_median" "$gg_parallel_median")
gg_fixed_default_vs_parallel=$(ratio "$gg_default_median" "$gg_parallel_median")
gg_fixed_vs_rg=$(ratio "$gg_parallel_median" "$rg_median")
gg_fixed_vs_grep=$(ratio "$gg_parallel_median" "$grep_median")
gg_regex_speedup=$(ratio "$gg_single_regex_median" "$gg_parallel_regex_median")
gg_regex_default_vs_parallel=$(ratio "$gg_default_regex_median" "$gg_parallel_regex_median")
gg_regex_vs_rg=$(ratio "$gg_parallel_regex_median" "$rg_regex_median")
gg_regex_vs_grep=$(ratio "$gg_parallel_regex_median" "$grep_regex_median")
gg_context_default_vs_single=$(ratio "$gg_context_default_median" "$gg_context_single_median")
gg_context_default_vs_parallel=$(ratio "$gg_context_default_median" "$gg_context_parallel_median")
gg_context_vs_rg=$(ratio "$gg_context_parallel_median" "$rg_context_median")
gg_context_vs_grep=$(ratio "$gg_context_parallel_median" "$grep_context_median")
stamp=$(date '+%Y-%m-%d %H:%M %Z')
goose_version=$(bash "$ROOT/scripts/gripgrep.sh" version)
rg_version=$(rg --version | sed -n '1p')
grep_version=$(grep --version | sed -n '1p')
kernel=$(uname -srmo)
logical_cpus=$(getconf _NPROCESSORS_ONLN)
RIPGREP_THREAD_DESCRIPTION='ripgrep and GNU grep used their defaults'
if [[ -n "$RIPGREP_THREADS" ]]; then
    RIPGREP_THREAD_DESCRIPTION="ripgrep used --threads $RIPGREP_THREADS; GNU grep used its default"
fi
MMAP_DESCRIPTION=disabled
if [[ "$MMAP" == 1 ]]; then MMAP_DESCRIPTION=enabled; fi
if [[ -n "${GRIPGREP_BENCH_SOURCE_COMMIT:-}" ]]; then
    source_commit="$GRIPGREP_BENCH_SOURCE_COMMIT"
elif [[ -n "$BENCH_BINARY" ]]; then
    source_commit="prebuilt binary; source commit not supplied"
else
    source_commit=$(git rev-parse --short HEAD)
    if ! git diff --quiet HEAD -- src/gripgrep.goose; then
        source_commit="$source_commit plus uncommitted Goose source changes"
    fi
fi

if [[ -f "$REPORT" ]]; then
    sed -n '/^## Comparison with earlier Goose build$/,$p' "$REPORT" \
        > "$TASK_TMP/historical-report-sections.md"
fi
mkdir -p "$(dirname "$REPORT")"
cat > "$REPORT" <<EOF
# grip/gg search benchmark

Measured: $stamp
Source commit: $source_commit
Goose compiler: $goose_version
Reference tools: $rg_version; $grep_version
Host: $kernel; $logical_cpus logical CPUs
CPU affinity: $CPU_AFFINITY

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and \`-C $CONTEXT_LINES\` context matching. The fixed pattern was
needle; the regex was $REGEX. The generator uses a global row index across files,
emitting needle every $NEEDLE_EVERY lines and target-42 every $TARGET_EVERY lines,
false-prefix \`$NEAR_PREFIX_TEXT\` every $NEAR_PREFIX_EVERY lines, unless a true match token
takes precedence; 0 disables each token. False-prefix collision rows: $FALSE_PREFIX_ROWS (interval every $NEAR_PREFIX_EVERY lines).
Context mode used \`-C $CONTEXT_LINES\` with the $context_pattern_text pattern; line numbers were $context_line_number_text.
$(if [[ "$CONTEXT_PCRE" == 1 ]]; then printf 'PCRE2 context pattern `%s` used command-line -i %s.\n' "$CONTEXT_PCRE_PATTERN" "$( [[ "$CONTEXT_PCRE_IGNORE_CASE" == 1 ]] && printf enabled || printf disabled )"; fi)
Explicit-operand context parity was byte-identical across all tools: $context_exact_bytes stdout bytes, empty stderr, and exit status $expected_context_status across $FILES file operands.
Count-only control: $([[ "$COUNT_ONLY" == 1 ]] && printf enabled || printf disabled).
The \`--mmap\` option was $MMAP_DESCRIPTION for grip/gg and ripgrep.
Binary handling mode: $binary_handling_description.
Line-buffered mode: $([[ "$LINE_BUFFERED" == 1 ]] && printf enabled || printf disabled).
Color mode: $COLOR_MODE. $(if [[ "$COLOR_MODE" == always ]]; then printf 'ANSI CSI sequences were removed before cross-tool output comparisons; timed runs retained colored output.'; else printf 'Colored output was disabled.'; fi)
Goose was measured with \`-j1\`, \`-j$THREADS\`, and its default thread count
($DEFAULT_THREADS); $RIPGREP_THREAD_DESCRIPTION. Context mode requested both
explicit Goose thread counts and its default; debug output confirmed $CONTEXT_THREADS
threads for the explicit request and $DEFAULT_CONTEXT_THREADS for automatic context.
The corpus has $FILES files, each with $ROWS_PER_FILE lines
($((FILES * ROWS_PER_FILE)) lines total), and $fixture_bytes bytes on disk.
Fixed search matched $match_lines lines; regex search matched $regex_match_lines
lines; context output contained $context_output_lines lines, including group
separators. Outputs were sorted and compared byte-for-byte after the color normalization above before timing. One
Fixed and regex parity: sorted stdout matched byte-for-byte; stderr was empty; exit statuses matched across tools.
Sorted stdout byte counts: fixed $fixed_preflight_bytes, regex $regex_preflight_bytes.
warm-up run preceded $RUNS measured runs per tool/mode combination. Timings use wall-clock nanoseconds
with the file cache warm. File mode overwrites one private regular file per
sample. Null mode discards output and may let GNU grep stop early.
Timed output sink: $sink

The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg -j1 | $gg_single_ms | $gg_single_range | $gg_single_mibs |
| Fixed string: grip/gg -j$THREADS | $gg_parallel_ms | $gg_parallel_range | $gg_parallel_mibs |
| Fixed string: grip/gg default (-j$DEFAULT_THREADS) | $gg_default_ms | $gg_default_range | $gg_default_mibs |
| Fixed string: rg | $rg_ms | $rg_range | $rg_mibs |
| Fixed string: GNU grep | $grep_ms | $grep_range | $grep_mibs |
| Regex: grip/gg -j1 | $gg_single_regex_ms | $gg_single_regex_range | $gg_single_regex_mibs |
| Regex: grip/gg -j$THREADS | $gg_parallel_regex_ms | $gg_parallel_regex_range | $gg_parallel_regex_mibs |
| Regex: grip/gg default (-j$DEFAULT_THREADS) | $gg_default_regex_ms | $gg_default_regex_range | $gg_default_regex_mibs |
| Regex: rg | $rg_regex_ms | $rg_regex_range | $rg_regex_mibs |
| Regex: GNU grep | $grep_regex_ms | $grep_regex_range | $grep_regex_mibs |
| Context (-C $CONTEXT_LINES): grip/gg -j1 | $gg_context_single_ms | $gg_context_single_range | $gg_context_single_mibs |
| Context (-C $CONTEXT_LINES): grip/gg -j$THREADS (uses -j$CONTEXT_THREADS) | $gg_context_parallel_ms | $gg_context_parallel_range | $gg_context_parallel_mibs |
| Context (-C $CONTEXT_LINES): grip/gg default (uses -j$DEFAULT_CONTEXT_THREADS) | $gg_context_default_ms | $gg_context_default_range | $gg_context_default_mibs |
| Context (-C $CONTEXT_LINES): rg | $rg_context_ms | $rg_context_range | $rg_context_mibs |
| Context (-C $CONTEXT_LINES): GNU grep | $grep_context_ms | $grep_context_range | $grep_context_mibs |

The \`-j1\` / \`-j$THREADS\` median-time ratio was $gg_fixed_speedup for fixed
search and $gg_regex_speedup for regex search; values above 1 indicate a lower
\`-j$THREADS\` median. At \`-j$THREADS\`, fixed search took $gg_fixed_vs_rg the
rg median and $gg_fixed_vs_grep the GNU grep median. Regex search took
$gg_regex_vs_rg the rg median and $gg_regex_vs_grep the GNU grep median.
The automatic \`-j$DEFAULT_THREADS\` median was $gg_fixed_default_vs_parallel
the \`-j$THREADS\` median for fixed search and
$gg_regex_default_vs_parallel for regex search, so the automatic count
did not select the fastest setting on this ${FILES}-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the automatic count used $DEFAULT_CONTEXT_THREADS thread(s); its median was
$gg_context_default_vs_single times the explicit \`-j1\` median and
$gg_context_default_vs_parallel times the explicit \`-j$THREADS\` median.
The explicit \`-j$THREADS\` request used $CONTEXT_THREADS thread(s) and took $gg_context_vs_rg
the rg median and $gg_context_vs_grep the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: $(samples "$TASK_TMP/gg_single.times")
- grip/gg -j$THREADS: $(samples "$TASK_TMP/gg_parallel.times")
- grip/gg default: $(samples "$TASK_TMP/gg_default.times")
- rg: $(samples "$TASK_TMP/rg.times")
- grep: $(samples "$TASK_TMP/grep.times")

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: $(samples "$TASK_TMP/gg_single_regex.times")
- grip/gg -j$THREADS: $(samples "$TASK_TMP/gg_parallel_regex.times")
- grip/gg default: $(samples "$TASK_TMP/gg_default_regex.times")
- rg: $(samples "$TASK_TMP/rg_regex.times")
- grep: $(samples "$TASK_TMP/grep_regex.times")

Raw \`-C $CONTEXT_LINES\` context samples in nanoseconds (run order):

- grip/gg -j1: $(samples "$TASK_TMP/gg_context_single.times")
- grip/gg -j$THREADS (uses -j$CONTEXT_THREADS): $(samples "$TASK_TMP/gg_context_parallel.times")
- grip/gg default (uses -j$DEFAULT_CONTEXT_THREADS): $(samples "$TASK_TMP/gg_context_default.times")
- rg: $(samples "$TASK_TMP/rg_context.times")
- grep: $(samples "$TASK_TMP/grep_context.times")

This report measures fixed-string, regex, and context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.
EOF

if [[ "$COUNT_ONLY" == 1 ]]; then
    cat >> "$REPORT" <<EOF

## Count-only scan control

Count-only fixed and regex output verified across tools. Count output was
normalized to matching files so GNU grep's explicit zero counts do not create a
parity difference when a file has no matches. Fixed and regex per-file totals
matched the full-output line totals, and normalized count output was byte-identical
across grip/gg, ripgrep, and GNU grep. Count-only is a separate per-file summary
path, not a pure output-suppression control: timings include matching, per-file
aggregation, and count formatting.

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Count-only fixed: grip/gg -j1 | $gg_count_single_ms | $gg_count_single_range | $gg_count_single_mibs |
| Count-only fixed: grip/gg -j$THREADS | $gg_count_parallel_ms | $gg_count_parallel_range | $gg_count_parallel_mibs |
| Count-only fixed: grip/gg default (-j$DEFAULT_THREADS) | $gg_count_default_ms | $gg_count_default_range | $gg_count_default_mibs |
| Count-only fixed: rg | $rg_count_ms | $rg_count_range | $rg_count_mibs |
| Count-only fixed: GNU grep | $grep_count_ms | $grep_count_range | $grep_count_mibs |
| Count-only regex: grip/gg -j1 | $gg_count_single_regex_ms | $gg_count_single_regex_range | $gg_count_single_regex_mibs |
| Count-only regex: grip/gg -j$THREADS | $gg_count_parallel_regex_ms | $gg_count_parallel_regex_range | $gg_count_parallel_regex_mibs |
| Count-only regex: grip/gg default (-j$DEFAULT_THREADS) | $gg_count_default_regex_ms | $gg_count_default_regex_range | $gg_count_default_regex_mibs |
| Count-only regex: rg | $rg_count_regex_ms | $rg_count_regex_range | $rg_count_regex_mibs |
| Count-only regex: GNU grep | $grep_count_regex_ms | $grep_count_regex_range | $grep_count_regex_mibs |

Compared with full line output, grip/gg -j$THREADS count-only fixed and regex
took $gg_fixed_count_slowdown and $gg_regex_count_slowdown times as long. The
counts still include per-file aggregation and compact count output work.

Raw count-only fixed samples in nanoseconds (run order):

- grip/gg -j1: $(samples "$TASK_TMP/gg_count_single.times")
- grip/gg -j$THREADS: $(samples "$TASK_TMP/gg_count_parallel.times")
- grip/gg default: $(samples "$TASK_TMP/gg_count_default.times")
- rg: $(samples "$TASK_TMP/rg_count.times")
- grep: $(samples "$TASK_TMP/grep_count.times")

Raw count-only regex samples in nanoseconds (run order):

- grip/gg -j1: $(samples "$TASK_TMP/gg_count_single_regex.times")
- grip/gg -j$THREADS: $(samples "$TASK_TMP/gg_count_parallel_regex.times")
- grip/gg default: $(samples "$TASK_TMP/gg_count_default_regex.times")
- rg: $(samples "$TASK_TMP/rg_count_regex.times")
- grep: $(samples "$TASK_TMP/grep_count_regex.times")
EOF
fi

if [[ -s "$TASK_TMP/historical-report-sections.md" ]]; then
    printf '\n' >> "$REPORT"
    cat "$TASK_TMP/historical-report-sections.md" >> "$REPORT"
fi

printf 'Fixed, regex, and context output verified across all tools (%s, %s, and %s lines).\n' \
    "$match_lines" "$regex_match_lines" "$context_output_lines"
printf 'Benchmark report written to %s\n' "$REPORT"
printf 'Threads: default %s, requested parallel %s; context search uses %s threads.\n' "$DEFAULT_THREADS" "$THREADS" "$CONTEXT_THREADS"
printf 'Reference threading: %s.\n' "$RIPGREP_THREAD_DESCRIPTION"
printf 'Fixed medians: grip/gg -j1 %s ms, -j%s %s ms, default %s ms, rg %s ms, grep %s ms\n' \
    "$gg_single_ms" "$THREADS" "$gg_parallel_ms" "$gg_default_ms" "$rg_ms" "$grep_ms"
printf 'Regex medians: grip/gg -j1 %s ms, -j%s %s ms, default %s ms, rg %s ms, grep %s ms\n' \
    "$gg_single_regex_ms" "$THREADS" "$gg_parallel_regex_ms" "$gg_default_regex_ms" "$rg_regex_ms" "$grep_regex_ms"
printf 'Context medians: grip/gg -j1 %s ms, -j%s %s ms, default -j%s %s ms, rg %s ms, grep %s ms\n' \
    "$gg_context_single_ms" "$THREADS" "$gg_context_parallel_ms" \
    "$DEFAULT_CONTEXT_THREADS" "$gg_context_default_ms" "$rg_context_ms" "$grep_context_ms"
if [[ "$COUNT_ONLY" == 1 ]]; then
    printf 'Count-only fixed medians: grip/gg -j1 %s ms, -j%s %s ms, default %s ms, rg %s ms, grep %s ms\n' \
        "$gg_count_single_ms" "$THREADS" "$gg_count_parallel_ms" "$gg_count_default_ms" "$rg_count_ms" "$grep_count_ms"
    printf 'Count-only regex medians: grip/gg -j1 %s ms, -j%s %s ms, default %s ms, rg %s ms, grep %s ms\n' \
        "$gg_count_single_regex_ms" "$THREADS" "$gg_count_parallel_regex_ms" "$gg_count_default_regex_ms" "$rg_count_regex_ms" "$grep_count_regex_ms"
fi
