#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
    printf '%s\n' 'usage: benchmark_pcre2_goose_cli.sh GG_BINARY' >&2
    exit 2
fi

ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/scripts/pcre2_benchmark_runner.sh"
CURRENT_BINARY=$(pcre2_benchmark_helper_binary "$1")
BASELINE_REF=HEAD
if env | rg -q '^BENCH_BASELINE_REF='; then
    BASELINE_REF=$(printenv BENCH_BASELINE_REF)
fi
BASELINE_COMMIT=$(git -C "$ROOT" rev-parse --verify "$BASELINE_REF^{commit}")
BASELINE_LABEL=$(printf '%.7s' "$BASELINE_COMMIT")
CURRENT_SOURCE=$(git -C "$ROOT" rev-parse --short HEAD)
if ! git -C "$ROOT" diff --quiet HEAD -- src; then
    CURRENT_SOURCE="$CURRENT_SOURCE plus uncommitted source changes"
fi
[[ -x "$CURRENT_BINARY" ]] || { printf 'PCRE2 benchmark helper is not executable: %s\n' "$CURRENT_BINARY" >&2; exit 2; }

TASK_TMP=$(mktemp -d /tmp/gripgrep-pcre2-goose-bench.XXXXXX)
trap 'rm -rf -- "$TASK_TMP"' EXIT
mkdir -p "$TASK_TMP/baseline-source"
BASELINE_BINARY="$TASK_TMP/gg-baseline-pcre2"
BASELINE_PCRE2_SOURCE="$TASK_TMP/baseline-source/src/pcre2.goose"
build_started=$(date +%s%N)
git -C "$ROOT" archive "$BASELINE_COMMIT" src | tar -x -C "$TASK_TMP/baseline-source"
pcre2_benchmark_enable_helper_source "$BASELINE_PCRE2_SOURCE"
if ! GRIPGREP_REAL_CC=/usr/bin/cc \
    GRIPGREP_CONTEXT_COUNT_SOURCE="$TASK_TMP/baseline-source/src/context_count.c" \
    make -C "$ROOT" goose \
        ARGS="build $TASK_TMP/baseline-source/src/gripgrep.goose -o $BASELINE_BINARY --cc $ROOT/scripts/gcc-context-count.sh" \
        > "$TASK_TMP/baseline-build.log" 2>&1; then
    cat "$TASK_TMP/baseline-build.log" >&2
    exit 1
fi
build_finished=$(date +%s%N)
baseline_build_ms=$(((build_finished - build_started) / 1000000))
[[ -x "$BASELINE_BINARY" ]] || { printf 'baseline benchmark binary was not built: %s\n' "$BASELINE_BINARY" >&2; exit 2; }

FILES=24
ROWS_PER_FILE=25000
RUNS=7
PATTERN=$(pcre2_benchmark_pattern)
IGNORE_CASE_FLAG=$(pcre2_benchmark_ignore_case_flag)
PCRE2_IGNORE_CASE_ARGS=()
if [[ -n "$IGNORE_CASE_FLAG" ]]; then PCRE2_IGNORE_CASE_ARGS=("$IGNORE_CASE_FLAG"); fi
LITERAL_TEXT=$(pcre2_benchmark_literal_text)
FALSE_PREFIX_TEXT=$(pcre2_benchmark_false_prefix_text)
REPEATED_SUFFIX_TEXT=$(pcre2_benchmark_repeated_suffix_text)
CURRENT_THREADS=${BENCH_CURRENT_THREADS:-1}
[[ "$CURRENT_THREADS" == auto || "$CURRENT_THREADS" =~ ^[1-9][0-9]*$ ]] || {
    printf 'invalid candidate thread count or mode: %s\n' "$CURRENT_THREADS" >&2
    exit 2
}
rg --version > /dev/null
grep --version > /dev/null

median_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n '4p'; }
min_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n '1p'; }
max_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n '7p'; }
samples_ns() { awk 'BEGIN { separator = "" } { printf "%s%s", separator, $0; separator = " " }' "$TASK_TMP/$1.times"; }

measure() {
    local label="$1" started finished
    shift
    started=$(date +%s%N)
    "$@" > /dev/null
    finished=$(date +%s%N)
    printf '%s\n' "$((finished - started))" >> "$TASK_TMP/$label.times"
}

run_allow_no_match() {
    local status=0
    if "$@"; then return 0; else status=$?; fi
    if [[ "$status" -eq 1 ]]; then return 0; fi
    return "$status"
}

run_baseline() {
    run_allow_no_match pcre2_benchmark_run_with_threads "$CURRENT_THREADS" \
        "$BASELINE_BINARY" "${PCRE2_IGNORE_CASE_ARGS[@]}" -P "$PATTERN" "$@"
}
run_current() {
    run_allow_no_match pcre2_benchmark_run_with_threads "$CURRENT_THREADS" \
        "$CURRENT_BINARY" "${PCRE2_IGNORE_CASE_ARGS[@]}" -P "$PATTERN" "$@"
}
run_rg() { run_allow_no_match rg --threads 1 --no-heading "${PCRE2_IGNORE_CASE_ARGS[@]}" -P -- "$PATTERN" "$@"; }
run_grep() { run_allow_no_match grep -H "${PCRE2_IGNORE_CASE_ARGS[@]}" -P -- "$PATTERN" "$@"; }

scenario() {
    local name="$1" needle_every="$2" false_prefix_text="${3:-}"
    local fixture="$TASK_TMP/$name/corpus"
    local -a files=()
    mkdir -p "$fixture"
    for ((file_number = 1; file_number <= FILES; file_number++)); do
        printf -v filename 'file-%02d.txt' "$file_number"
        awk -v rows="$ROWS_PER_FILE" -v needle_every="$needle_every" \
            -v literal_text="$LITERAL_TEXT" \
            -v false_prefix_text="$false_prefix_text" \
            -v file_number="$file_number" -v file_count="$FILES" 'BEGIN {
            for (i = 1; i <= rows; i++) {
                value = "haystack"
                if (needle_every > 0 && i % needle_every == 0) value = literal_text
                if (false_prefix_text != "") {
                    value = false_prefix_text
                    if (file_number == file_count && i == rows) value = literal_text
                }
                printf "row-%06d %s\n", i, value
            }
        }' > "$fixture/$filename"
        files+=("$fixture/$filename")
    done

    local baseline_output="$TASK_TMP/$name-baseline.out"
    local current_output="$TASK_TMP/$name-current.out"
    local rg_output="$TASK_TMP/$name-rg.out"
    local grep_output="$TASK_TMP/$name-grep.out"
    local baseline_stderr="$TASK_TMP/$name-baseline.err"
    local current_stderr="$TASK_TMP/$name-current.err"
    local rg_stderr="$TASK_TMP/$name-rg.err"
    local grep_stderr="$TASK_TMP/$name-grep.err"
    local baseline_status current_status rg_status grep_status
    if pcre2_benchmark_run_with_threads "$CURRENT_THREADS" "$BASELINE_BINARY" \
        "${PCRE2_IGNORE_CASE_ARGS[@]}" -P "$PATTERN" "${files[@]}" > "$baseline_output" 2> "$baseline_stderr"; then
        baseline_status=0
    else
        baseline_status=$?
    fi
    if pcre2_benchmark_run_with_threads "$CURRENT_THREADS" "$CURRENT_BINARY" \
        "${PCRE2_IGNORE_CASE_ARGS[@]}" -P "$PATTERN" "${files[@]}" > "$current_output" 2> "$current_stderr"; then
        current_status=0
    else
        current_status=$?
    fi
    if rg --threads 1 --no-heading "${PCRE2_IGNORE_CASE_ARGS[@]}" -P -- "$PATTERN" "${files[@]}" \
        > "$rg_output" 2> "$rg_stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if grep -H "${PCRE2_IGNORE_CASE_ARGS[@]}" -P -- "$PATTERN" "${files[@]}" \
        > "$grep_output" 2> "$grep_stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    for status in "$baseline_status" "$current_status" "$rg_status" "$grep_status"; do
        if [[ "$status" -gt 1 ]]; then
            printf 'search failed in %s with exit status %s\n' "$name" "$status" >&2
            return 1
        fi
    done
    if [[ "$needle_every" -gt 0 || -n "$false_prefix_text" ]]; then
        for status in "$baseline_status" "$current_status" "$rg_status" "$grep_status"; do
            if [[ "$status" -ne 0 ]]; then
                printf 'benchmark target text did not match pattern in %s; each tool exited %s\n' \
                    "$name" "$status" >&2
                return 1
            fi
        done
    fi
    if [[ "$baseline_status" -ne "$current_status" \
        || "$baseline_status" -ne "$rg_status" || "$baseline_status" -ne "$grep_status" ]]; then
        printf 'PCRE2 exit status mismatch in %s: baseline=%s candidate=%s ripgrep=%s grep=%s\n' \
            "$name" "$baseline_status" "$current_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    pcre2_benchmark_files_match stdout "$name" "$baseline_output" \
        "$current_output" "$rg_output" "$grep_output"
    pcre2_benchmark_files_match stderr "$name" "$baseline_stderr" \
        "$current_stderr" "$rg_stderr" "$grep_stderr"

    run_baseline "${files[@]}" > /dev/null
    run_current "${files[@]}" > /dev/null
    run_rg "${files[@]}" > /dev/null
    run_grep "${files[@]}" > /dev/null
    for ((run = 1; run <= RUNS; run++)); do
        case $((run % 4)) in
            1)
                measure "$name-baseline" run_baseline "${files[@]}"
                measure "$name-rg" run_rg "${files[@]}"
                measure "$name-current" run_current "${files[@]}"
                measure "$name-grep" run_grep "${files[@]}"
                ;;
            2)
                measure "$name-rg" run_rg "${files[@]}"
                measure "$name-current" run_current "${files[@]}"
                measure "$name-grep" run_grep "${files[@]}"
                measure "$name-baseline" run_baseline "${files[@]}"
                ;;
            0)
                measure "$name-current" run_current "${files[@]}"
                measure "$name-grep" run_grep "${files[@]}"
                measure "$name-baseline" run_baseline "${files[@]}"
                measure "$name-rg" run_rg "${files[@]}"
                ;;
            3)
                measure "$name-grep" run_grep "${files[@]}"
                measure "$name-baseline" run_baseline "${files[@]}"
                measure "$name-rg" run_rg "${files[@]}"
                measure "$name-current" run_current "${files[@]}"
                ;;
        esac
    done

    local bytes baseline_median current_median rg_median grep_median
    bytes=$(du -sb "$fixture" | awk '{ print $1 }')
    baseline_median=$(median_ns "$name-baseline")
    current_median=$(median_ns "$name-current")
    rg_median=$(median_ns "$name-rg")
    grep_median=$(median_ns "$name-grep")
    awk -v name="$name" -v bytes="$bytes" \
        -v baseline="$baseline_median" -v current="$current_median" -v rg="$rg_median" -v grep="$grep_median" \
        -v baseline_min="$(min_ns "$name-baseline")" -v baseline_max="$(max_ns "$name-baseline")" \
        -v current_min="$(min_ns "$name-current")" -v current_max="$(max_ns "$name-current")" \
        -v rg_min="$(min_ns "$name-rg")" -v rg_max="$(max_ns "$name-rg")" \
        -v grep_min="$(min_ns "$name-grep")" -v grep_max="$(max_ns "$name-grep")" \
        'BEGIN {
            printf "%s: byte stdout/stderr and exit-status parity passed; bytes=%d; samples=7\n", name, bytes;
            printf "median ms: baseline=%0.3f candidate=%0.3f ripgrep=%0.3f grep=%0.3f; candidate/baseline=%0.2fx; candidate/rg=%0.2fx; candidate/grep=%0.2fx\n",
                baseline / 1000000, current / 1000000, rg / 1000000, grep / 1000000,
                current / baseline, current / rg, current / grep;
            printf "range ms: baseline=%0.3f-%0.3f candidate=%0.3f-%0.3f ripgrep=%0.3f-%0.3f grep=%0.3f-%0.3f\n",
                baseline_min / 1000000, baseline_max / 1000000, current_min / 1000000,
                current_max / 1000000, rg_min / 1000000, rg_max / 1000000,
                grep_min / 1000000, grep_max / 1000000;
            printf "throughput MiB/s: baseline=%0.1f candidate=%0.1f ripgrep=%0.1f grep=%0.1f\n",
                bytes / (baseline / 1000000000) / 1048576,
                bytes / (current / 1000000000) / 1048576,
                bytes / (rg / 1000000000) / 1048576,
                bytes / (grep / 1000000000) / 1048576;
        }'
    printf 'raw samples ns: baseline=%s; candidate=%s; ripgrep=%s; grep=%s\n' \
        "$(samples_ns "$name-baseline")" "$(samples_ns "$name-current")" \
        "$(samples_ns "$name-rg")" "$(samples_ns "$name-grep")"
}

printf 'PCRE2 Goose CLI comparison: baseline=%s candidate=%s baseline_threads=%s candidate_threads=%s corpus=24 explicit file operands x 25000 rows, 7 samples; tools=gg, rg, grep\n' \
    "$BASELINE_LABEL" "$CURRENT_SOURCE" "$CURRENT_THREADS" "$CURRENT_THREADS"
printf 'PCRE2 pattern: %s\n' "$PATTERN"
printf 'PCRE2 command-line -i: %s\n' "$([[ "$IGNORE_CASE_FLAG" == '-i' ]] && printf enabled || printf disabled)"
printf 'target / false-prefix / repeated-suffix text: %s / %s / %s\n' \
    "$LITERAL_TEXT" "$FALSE_PREFIX_TEXT" "$REPEATED_SUFFIX_TEXT"
printf 'baseline source build: %s ms\n' "$baseline_build_ms"
scenario no-match 0
scenario sparse 101
scenario dense 2
scenario false-prefix 0 "$FALSE_PREFIX_TEXT"
scenario repeated-suffix 0 "$REPEATED_SUFFIX_TEXT"
