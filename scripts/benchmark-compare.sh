#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/scripts/pcre2_benchmark_runner.sh"
BASELINE_REF=${BENCH_BASELINE_REF:-HEAD}
BENCH_CURRENT_REF=${BENCH_CURRENT_REF:-}
BENCH_CURRENT_BINARY=${BENCH_CURRENT_BINARY:-}
BENCH_THREADS=${BENCH_THREADS:-4}
BENCH_CONTEXT_THREADS=${BENCH_CONTEXT_THREADS:-$BENCH_THREADS}
BENCH_CONTEXT_LINE_NUMBERS=${BENCH_CONTEXT_LINE_NUMBERS:-1}
BENCH_CONTEXT_LINES=${BENCH_CONTEXT_LINES:-1}
BENCH_CONTEXT_REGEX=${BENCH_CONTEXT_REGEX:-0}
BENCH_CONTEXT_PCRE=${BENCH_CONTEXT_PCRE:-0}
BENCH_CONTEXT_PCRE_IGNORE_CASE=${BENCH_CONTEXT_PCRE_IGNORE_CASE:-0}
BENCH_RIPGREP_THREADS=${BENCH_RIPGREP_THREADS:-}
BENCH_FILES=${BENCH_FILES:-24}
BENCH_ROWS_PER_FILE=${BENCH_ROWS_PER_FILE:-25000}
BENCH_NEEDLE_EVERY=${BENCH_NEEDLE_EVERY:-101}
BENCH_TARGET_EVERY=${BENCH_TARGET_EVERY:-251}
BENCH_NEAR_PREFIX_EVERY=${BENCH_NEAR_PREFIX_EVERY:-0}
BENCH_NEAR_PREFIX_TEXT=${BENCH_NEAR_PREFIX_TEXT:-nexxxxxx}
BENCH_REGEX=${BENCH_REGEX:-'needle|target-[0-9]{2}'}
BENCH_CONTEXT_PCRE_PATTERN=${BENCH_CONTEXT_PCRE_PATTERN:-$BENCH_REGEX}
BENCH_MMAP=${BENCH_MMAP:-0}
BENCH_COUNT_ONLY=${BENCH_COUNT_ONLY:-0}
BENCH_COLOR=${BENCH_COLOR:-never}
BENCH_LINE_BUFFERED=${BENCH_LINE_BUFFERED:-0}
BENCH_CPU_AFFINITY=${BENCH_CPU_AFFINITY:-inherited from invoking process}
[[ -z "$BENCH_RIPGREP_THREADS" || "$BENCH_RIPGREP_THREADS" =~ ^[1-9][0-9]*$ ]] || {
    printf 'invalid ripgrep benchmark thread count: %s\n' "$BENCH_RIPGREP_THREADS" >&2
    exit 2
}
[[ "$BENCH_COUNT_ONLY" =~ ^[01]$ ]] || {
    printf 'invalid count-only benchmark setting: %s\n' "$BENCH_COUNT_ONLY" >&2
    exit 2
}
[[ "$BENCH_CONTEXT_REGEX" =~ ^[01]$ ]] || {
    printf 'invalid context regex setting: %s\n' "$BENCH_CONTEXT_REGEX" >&2
    exit 2
}
[[ "$BENCH_CONTEXT_PCRE" =~ ^[01]$ ]] || {
    printf 'invalid context PCRE2 setting: %s\n' "$BENCH_CONTEXT_PCRE" >&2
    exit 2
}
[[ "$BENCH_CONTEXT_PCRE_IGNORE_CASE" =~ ^[01]$ ]] || {
    printf 'invalid context PCRE2 ignore-case setting: %s\n' "$BENCH_CONTEXT_PCRE_IGNORE_CASE" >&2
    exit 2
}
[[ "$BENCH_CONTEXT_REGEX" != 1 || "$BENCH_CONTEXT_PCRE" != 1 ]] || {
    printf '%s\n' 'context regex and PCRE2 settings are mutually exclusive' >&2
    exit 2
}
[[ "$BENCH_COLOR" == never || "$BENCH_COLOR" == always ]] || {
    printf 'invalid benchmark color setting: %s\n' "$BENCH_COLOR" >&2
    exit 2
}
[[ "$BENCH_LINE_BUFFERED" =~ ^[01]$ ]] || {
    printf 'invalid benchmark line-buffered setting: %s\n' "$BENCH_LINE_BUFFERED" >&2
    exit 2
}
[[ -z "$BENCH_CURRENT_REF" || -z "$BENCH_CURRENT_BINARY" ]] || {
    printf '%s\n' 'set BENCH_CURRENT_REF or BENCH_CURRENT_BINARY, not both' >&2
    exit 2
}
RG_COMMAND=(rg)
if [[ -n "$BENCH_RIPGREP_THREADS" ]]; then RG_COMMAND+=(--threads "$BENCH_RIPGREP_THREADS"); fi
REPORT=${BENCH_REPORT:-"$ROOT/BENCHMARK.md"}
if [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-bench-compare.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

BASELINE_COMMIT=$(git -C "$ROOT" rev-parse --verify "$BASELINE_REF^{commit}")
BASELINE_LABEL=${BASELINE_COMMIT:0:7}
if [[ -n "$BENCH_CURRENT_REF" ]]; then
    CURRENT_COMMIT=$(git -C "$ROOT" rev-parse --verify "$BENCH_CURRENT_REF^{commit}")
    CURRENT_SOURCE=${CURRENT_COMMIT:0:7}
else
    CURRENT_SOURCE=$(git -C "$ROOT" rev-parse --short HEAD)
    if ! git -C "$ROOT" diff --quiet HEAD -- src; then
        CURRENT_SOURCE="$CURRENT_SOURCE plus uncommitted source changes"
    fi
fi
CURRENT_BINARY=${BENCH_CURRENT_BINARY:-"$ROOT/build/gg"}
EARLIER_REPORT=$REPORT
if [[ ! -f "$EARLIER_REPORT" ]]; then EARLIER_REPORT="$ROOT/BENCHMARK.md"; fi
if [[ -f "$EARLIER_REPORT" ]]; then
    sed -n '/^## Earlier performance follow-ups$/,$p' "$EARLIER_REPORT" > "$TASK_TMP/earlier-performance.md"
fi
mkdir -p "$TASK_TMP/baseline"
git -C "$ROOT" archive "$BASELINE_COMMIT" src | tar -x -C "$TASK_TMP/baseline"

build_snapshot() {
    local snapshot_dir="$1" output="$2"
    local context_count_source="$snapshot_dir/src/context_count.c"
    local real_cc=${GRIPGREP_REAL_CC:-/usr/bin/cc}
    local helper_binary
    if [[ -f "$context_count_source" ]]; then
        GRIPGREP_REAL_CC="$real_cc" \
        GRIPGREP_CONTEXT_COUNT_SOURCE="$context_count_source" \
            make -C "$ROOT" goose ARGS="build $snapshot_dir/src/gripgrep.goose -o $output --cc $ROOT/scripts/gcc-context-count.sh"
    else
        make -C "$ROOT" goose ARGS="build $snapshot_dir/src/gripgrep.goose -o $output --cc $real_cc"
    fi
    if [[ "$BENCH_CONTEXT_PCRE" == 1 ]]; then
        helper_binary=$(pcre2_benchmark_helper_binary "$output")
        pcre2_benchmark_enable_helper_source "$snapshot_dir/src/pcre2.goose"
        if [[ -f "$context_count_source" ]]; then
            GRIPGREP_REAL_CC="$real_cc" \
            GRIPGREP_CONTEXT_COUNT_SOURCE="$context_count_source" \
                make -C "$ROOT" goose ARGS="build $snapshot_dir/src/gripgrep.goose -o $helper_binary --cc $ROOT/scripts/gcc-context-count.sh"
        else
            make -C "$ROOT" goose ARGS="build $snapshot_dir/src/gripgrep.goose -o $helper_binary --cc $real_cc"
        fi
        [[ -x "$helper_binary" ]] || {
            printf 'source snapshot PCRE2 helper was not built: %s\n' "$helper_binary" >&2
            return 2
        }
    fi
}
build_snapshot "$TASK_TMP/baseline" "$TASK_TMP/gg-baseline"
if [[ -n "$BENCH_CURRENT_REF" ]]; then
    mkdir -p "$TASK_TMP/current"
    git -C "$ROOT" archive "$CURRENT_COMMIT" src | tar -x -C "$TASK_TMP/current"
    build_snapshot "$TASK_TMP/current" "$TASK_TMP/gg-current"
    CURRENT_BINARY="$TASK_TMP/gg-current"
fi
[[ -x "$CURRENT_BINARY" ]] || { printf 'current benchmark binary is not executable: %s\n' "$CURRENT_BINARY" >&2; exit 2; }
if [[ "$BENCH_CONTEXT_PCRE" == 1 ]]; then
    current_pcre2_helper=$(pcre2_benchmark_helper_binary "$CURRENT_BINARY")
    [[ -x "$current_pcre2_helper" ]] || {
        printf 'current benchmark PCRE2 helper is not executable: %s\n' "$current_pcre2_helper" >&2
        exit 2
    }
fi
if [[ "$BENCH_COLOR" == always ]]; then
    printf 'before\nneedle alpha\nmiddle\nneedle beta\nafter\n' > "$TASK_TMP/color-parity.txt"
    if "$TASK_TMP/gg-baseline" --color=always -n -C 1 -F needle "$TASK_TMP/color-parity.txt" > "$TASK_TMP/baseline.color"; then
        baseline_color_status=0
    else
        baseline_color_status=$?
    fi
    if "$CURRENT_BINARY" --color=always -n -C 1 -F needle "$TASK_TMP/color-parity.txt" > "$TASK_TMP/current.color"; then
        current_color_status=0
    else
        current_color_status=$?
    fi
    [[ "$baseline_color_status" == 0 && "$current_color_status" == 0 ]] || {
        printf 'forced-color parity check returned statuses %s and %s\n' \
            "$baseline_color_status" "$current_color_status" >&2
        exit 1
    }
    cmp -s "$TASK_TMP/baseline.color" "$TASK_TMP/current.color" || {
        printf 'forced-color baseline/current output differs\n' >&2
        diff -u "$TASK_TMP/baseline.color" "$TASK_TMP/current.color" | head -n 80 || true
        exit 1
    }
    rg -a -F -q $'\033[' "$TASK_TMP/current.color" || {
        printf 'forced-color parity check did not emit ANSI output\n' >&2
        exit 1
    }
fi
# Exercise ignore matching too: the default text corpus below has no ignore
# files and cannot reveal costs in the file-walking path.
IGNORE_FIXTURE="$TASK_TMP/ignore-corpus"
IGNORE_FILES=12500
mkdir -p "$IGNORE_FIXTURE/.git" "$IGNORE_FIXTURE/data/deep"
printf '*.tmp\n' > "$IGNORE_FIXTURE/.gitignore"
for ((index = 1; index <= IGNORE_FILES; index++)); do
    printf -v filename 'file-%05d.tmp' "$index"
    : > "$IGNORE_FIXTURE/data/deep/$filename"
    printf -v filename 'file-%05d.txt' "$index"
    : > "$IGNORE_FIXTURE/data/deep/$filename"
done

list_ignore_files() {
    local label="$1" status=0
    shift
    if (cd "$IGNORE_FIXTURE" && "$@") > "$TASK_TMP/$label.files" \
        2> "$TASK_TMP/$label.files.err"; then
        status=0
    else
        status=$?
    fi
    printf '%s\n' "$status" > "$TASK_TMP/$label.files.status"
}
list_ignore_files baseline "$TASK_TMP/gg-baseline" --files --sort path data
list_ignore_files current "$CURRENT_BINARY" --files --sort path data
list_ignore_files rg "${RG_COMMAND[@]}" --files --sort path data
cmp -s "$TASK_TMP/baseline.files.status" "$TASK_TMP/current.files.status"
cmp -s "$TASK_TMP/baseline.files.status" "$TASK_TMP/rg.files.status"
[[ "$(cat "$TASK_TMP/baseline.files.status")" == 0 ]] || {
    printf 'ignore-walk listing returned status %s; expected 0\n' \
        "$(cat "$TASK_TMP/baseline.files.status")" >&2
    exit 1
}
for label in baseline current rg; do
    [[ ! -s "$TASK_TMP/$label.files.err" ]] || {
        printf 'ignore-walk listing wrote stderr for %s\n' "$label" >&2
        exit 1
    }
done
diff -u "$TASK_TMP/baseline.files" "$TASK_TMP/current.files"
diff -u "$TASK_TMP/baseline.files" "$TASK_TMP/rg.files"
ignore_listed_files=$(wc -l < "$TASK_TMP/current.files")
[[ "$ignore_listed_files" -eq "$IGNORE_FILES" ]] || {
    printf 'ignore benchmark listed %s files; expected %s\n' "$ignore_listed_files" "$IGNORE_FILES" >&2
    exit 2
}

list_default_directory_entries() {
    local label="$1" status=0
    shift
    if (cd "$IGNORE_FIXTURE" && RIPGREP_CONFIG_PATH=/dev/null \
        HOME="$TASK_TMP/home" XDG_CONFIG_HOME="$TASK_TMP/xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
        "$@" --files data) > "$TASK_TMP/$label.default-files" \
        2> "$TASK_TMP/$label.default-files.err"; then
        status=0
    else
        status=$?
    fi
    printf '%s\n' "$status" > "$TASK_TMP/$label.default-files.status"
}
list_default_directory_entries baseline "$TASK_TMP/gg-baseline"
list_default_directory_entries current "$CURRENT_BINARY"
list_default_directory_entries rg "${RG_COMMAND[@]}"
cmp -s "$TASK_TMP/baseline.default-files.status" "$TASK_TMP/current.default-files.status"
cmp -s "$TASK_TMP/baseline.default-files.status" "$TASK_TMP/rg.default-files.status"
[[ "$(cat "$TASK_TMP/baseline.default-files.status")" == 0 ]] || {
    printf 'default directory listing returned status %s\n' \
        "$(cat "$TASK_TMP/baseline.default-files.status")" >&2
    exit 1
}
for label in baseline current rg; do
    [[ ! -s "$TASK_TMP/$label.default-files.err" ]] || {
        printf 'default directory listing wrote stderr for %s\n' "$label" >&2
        exit 1
    }
done
cmp -s "$TASK_TMP/baseline.default-files" "$TASK_TMP/current.default-files" || {
    printf '%s\n' 'baseline and candidate default directory-list output differ' >&2
    exit 1
}
LC_ALL=C sort "$TASK_TMP/baseline.default-files" > "$TASK_TMP/baseline.default-files.sorted"
LC_ALL=C sort "$TASK_TMP/rg.default-files" > "$TASK_TMP/rg.default-files.sorted"
cmp -s "$TASK_TMP/baseline.default-files.sorted" "$TASK_TMP/rg.default-files.sorted" || {
    printf '%s\n' 'default directory-list path sets differ between Goose and ripgrep' >&2
    exit 1
}
default_directory_listed_files=$(wc -l < "$TASK_TMP/baseline.default-files")
[[ "$default_directory_listed_files" -eq "$IGNORE_FILES" ]] || {
    printf 'default directory listing returned %s paths; expected %s\n' \
        "$default_directory_listed_files" "$IGNORE_FILES" >&2
    exit 1
}

measure_ignore_walk() {
    local label="$1"; shift
    local started finished
    started=$(date +%s%N)
    (cd "$IGNORE_FIXTURE" && "$@") > /dev/null
    finished=$(date +%s%N)
    printf '%s\n' "$((finished - started))" >> "$TASK_TMP/ignore-$label.times"
}
measure_ignore_walk baseline "$TASK_TMP/gg-baseline" --files --sort path data
measure_ignore_walk current "$CURRENT_BINARY" --files --sort path data
measure_ignore_walk rg "${RG_COMMAND[@]}" --files --sort path data
for round in 1 2 3 4 5 6 7; do
    case $((round % 3)) in
        1)
            measure_ignore_walk baseline "$TASK_TMP/gg-baseline" --files --sort path data
            measure_ignore_walk rg "${RG_COMMAND[@]}" --files --sort path data
            measure_ignore_walk current "$CURRENT_BINARY" --files --sort path data
            ;;
        2)
            measure_ignore_walk rg "${RG_COMMAND[@]}" --files --sort path data
            measure_ignore_walk current "$CURRENT_BINARY" --files --sort path data
            measure_ignore_walk baseline "$TASK_TMP/gg-baseline" --files --sort path data
            ;;
        0)
            measure_ignore_walk current "$CURRENT_BINARY" --files --sort path data
            measure_ignore_walk baseline "$TASK_TMP/gg-baseline" --files --sort path data
            measure_ignore_walk rg "${RG_COMMAND[@]}" --files --sort path data
            ;;
    esac
done
ignore_median_ns() { LC_ALL=C sort -n "$TASK_TMP/ignore-$1.times" | sed -n '4p'; }
ignore_min_ns() { LC_ALL=C sort -n "$TASK_TMP/ignore-$1.times" | sed -n '1p'; }
ignore_max_ns() { LC_ALL=C sort -n "$TASK_TMP/ignore-$1.times" | sed -n '7p'; }
format_ignore_ms() { awk -v ns="$1" 'BEGIN { printf "%.3f", ns / 1000000 }'; }
baseline_ignore_median=$(ignore_median_ns baseline)
current_ignore_median=$(ignore_median_ns current)
rg_ignore_median=$(ignore_median_ns rg)
baseline_ignore_ms=$(format_ignore_ms "$baseline_ignore_median")
current_ignore_ms=$(format_ignore_ms "$current_ignore_median")
rg_ignore_ms=$(format_ignore_ms "$rg_ignore_median")
baseline_ignore_range="$(format_ignore_ms "$(ignore_min_ns baseline)")–$(format_ignore_ms "$(ignore_max_ns baseline)")"
current_ignore_range="$(format_ignore_ms "$(ignore_min_ns current)")–$(format_ignore_ms "$(ignore_max_ns current)")"
rg_ignore_range="$(format_ignore_ms "$(ignore_min_ns rg)")–$(format_ignore_ms "$(ignore_max_ns rg)")"
ignore_delta_pct=$(awk -v baseline="$baseline_ignore_median" -v current="$current_ignore_median" \
    'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')

measure_default_directory_list() {
    local label="$1" started finished status=0
    shift
    started=$(date +%s%N)
    if (cd "$IGNORE_FIXTURE" && RIPGREP_CONFIG_PATH=/dev/null \
        HOME="$TASK_TMP/home" XDG_CONFIG_HOME="$TASK_TMP/xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
        "$@" --files data) > /dev/null 2>&1; then
        status=0
    else
        status=$?
    fi
    finished=$(date +%s%N)
    [[ "$status" -eq 0 ]] || {
        printf '%s default directory-list run returned status %s\n' "$label" "$status" >&2
        exit 1
    }
    printf '%s\n' "$((finished - started))" >> "$TASK_TMP/default-list-$label.times"
}
measure_default_directory_list baseline "$TASK_TMP/gg-baseline"
measure_default_directory_list current "$CURRENT_BINARY"
measure_default_directory_list rg "${RG_COMMAND[@]}"
for round in 1 2 3 4 5 6 7; do
    case $((round % 3)) in
        1)
            measure_default_directory_list baseline "$TASK_TMP/gg-baseline"
            measure_default_directory_list rg "${RG_COMMAND[@]}"
            measure_default_directory_list current "$CURRENT_BINARY"
            ;;
        2)
            measure_default_directory_list rg "${RG_COMMAND[@]}"
            measure_default_directory_list current "$CURRENT_BINARY"
            measure_default_directory_list baseline "$TASK_TMP/gg-baseline"
            ;;
        0)
            measure_default_directory_list current "$CURRENT_BINARY"
            measure_default_directory_list baseline "$TASK_TMP/gg-baseline"
            measure_default_directory_list rg "${RG_COMMAND[@]}"
            ;;
    esac
done
default_list_median_ns() { LC_ALL=C sort -n "$TASK_TMP/default-list-$1.times" | sed -n '4p'; }
default_list_min_ns() { LC_ALL=C sort -n "$TASK_TMP/default-list-$1.times" | sed -n '1p'; }
default_list_max_ns() { LC_ALL=C sort -n "$TASK_TMP/default-list-$1.times" | sed -n '7p'; }
baseline_default_list_median=$(default_list_median_ns baseline)
current_default_list_median=$(default_list_median_ns current)
rg_default_list_median=$(default_list_median_ns rg)
baseline_default_list_ms=$(format_ignore_ms "$baseline_default_list_median")
current_default_list_ms=$(format_ignore_ms "$current_default_list_median")
rg_default_list_ms=$(format_ignore_ms "$rg_default_list_median")
baseline_default_list_range="$(format_ignore_ms "$(default_list_min_ns baseline)")–$(format_ignore_ms "$(default_list_max_ns baseline)")"
current_default_list_range="$(format_ignore_ms "$(default_list_min_ns current)")–$(format_ignore_ms "$(default_list_max_ns current)")"
rg_default_list_range="$(format_ignore_ms "$(default_list_min_ns rg)")–$(format_ignore_ms "$(default_list_max_ns rg)")"
default_list_delta_pct=$(awk -v baseline="$baseline_default_list_median" -v current="$current_default_list_median" \
    'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')

run_benchmark() {
    local label="$1" binary="$2" source="$3" report="$4"
    local log="$TASK_TMP/$label.log"
    local context_threads="$BENCH_CONTEXT_THREADS"
    if [[ "$label" == *baseline && "$BENCH_COLOR" != always ]]; then context_threads=auto; fi
    if ! make -C "$ROOT" benchmark BENCH_BINARY="$binary" BENCH_REPORT="$report" \
        BENCH_SOURCE_COMMIT="$source" BENCH_THREADS="$BENCH_THREADS" \
        BENCH_CONTEXT_THREADS="$context_threads" \
        BENCH_CONTEXT_LINE_NUMBERS="$BENCH_CONTEXT_LINE_NUMBERS" \
        BENCH_CONTEXT_LINES="$BENCH_CONTEXT_LINES" \
        BENCH_CONTEXT_REGEX="$BENCH_CONTEXT_REGEX" \
        BENCH_CONTEXT_PCRE="$BENCH_CONTEXT_PCRE" \
        BENCH_CONTEXT_PCRE_PATTERN="$BENCH_CONTEXT_PCRE_PATTERN" \
        BENCH_CONTEXT_PCRE_IGNORE_CASE="$BENCH_CONTEXT_PCRE_IGNORE_CASE" \
        BENCH_RIPGREP_THREADS="$BENCH_RIPGREP_THREADS" \
        BENCH_FILES="$BENCH_FILES" BENCH_ROWS_PER_FILE="$BENCH_ROWS_PER_FILE" \
        BENCH_NEEDLE_EVERY="$BENCH_NEEDLE_EVERY" BENCH_TARGET_EVERY="$BENCH_TARGET_EVERY" \
        BENCH_NEAR_PREFIX_EVERY="$BENCH_NEAR_PREFIX_EVERY" \
        BENCH_NEAR_PREFIX_TEXT="$BENCH_NEAR_PREFIX_TEXT" \
        BENCH_REGEX="$BENCH_REGEX" \
        BENCH_MMAP="$BENCH_MMAP" BENCH_COUNT_ONLY="$BENCH_COUNT_ONLY" BENCH_COLOR="$BENCH_COLOR" \
        BENCH_LINE_BUFFERED="$BENCH_LINE_BUFFERED" \
        > "$log" 2>&1; then
        cat "$log" >&2
        return 1
    fi
    sed -n '/Fixed, regex, and context output verified/p; /Fixed medians:/p; /Regex medians:/p; /Context medians:/p; /Count-only fixed medians:/p; /Count-only regex medians:/p' "$log"
}

report_value() {
    local report="$1" selector="$2" field="$3"
    awk -F '|' -v selector="$selector" -v field="$field" \
        'index($2, selector) > 0 { gsub(/[[:space:]]/, "", $field); print $field; exit }' "$report"
}

median_of_three() {
    printf '%s\n' "$@" | LC_ALL=C sort -n | sed -n '2p'
}

for round in 1 2 3; do
    baseline_report="$TASK_TMP/round-$round-baseline.md"
    current_report="$TASK_TMP/round-$round-current.md"
    if (( round % 2 == 1 )); then
        run_benchmark "round-$round-baseline" "$TASK_TMP/gg-baseline" "$BASELINE_LABEL" "$baseline_report"
        run_benchmark "round-$round-current" "$CURRENT_BINARY" \
            "$CURRENT_SOURCE" "$current_report"
    else
        run_benchmark "round-$round-current" "$CURRENT_BINARY" \
            "$CURRENT_SOURCE" "$current_report"
        run_benchmark "round-$round-baseline" "$TASK_TMP/gg-baseline" "$BASELINE_LABEL" "$baseline_report"
    fi

    baseline_fixed[$round]=$(report_value "$baseline_report" "Fixed string: grip/gg -j$BENCH_THREADS" 3)
    current_fixed[$round]=$(report_value "$current_report" "Fixed string: grip/gg -j$BENCH_THREADS" 3)
    baseline_regex[$round]=$(report_value "$baseline_report" "Regex: grip/gg -j$BENCH_THREADS" 3)
    current_regex[$round]=$(report_value "$current_report" "Regex: grip/gg -j$BENCH_THREADS" 3)
    baseline_default_fixed[$round]=$(report_value "$baseline_report" "Fixed string: grip/gg default" 3)
    current_default_fixed[$round]=$(report_value "$current_report" "Fixed string: grip/gg default" 3)
    baseline_default_regex[$round]=$(report_value "$baseline_report" "Regex: grip/gg default" 3)
    current_default_regex[$round]=$(report_value "$current_report" "Regex: grip/gg default" 3)
    baseline_context[$round]=$(report_value "$baseline_report" "Context (-C $BENCH_CONTEXT_LINES): grip/gg -j$BENCH_THREADS" 3)
    current_context[$round]=$(report_value "$current_report" "Context (-C $BENCH_CONTEXT_LINES): grip/gg -j$BENCH_THREADS" 3)
    if [[ "$BENCH_COUNT_ONLY" == 1 ]]; then
        baseline_count_fixed[$round]=$(report_value "$baseline_report" "Count-only fixed: grip/gg -j$BENCH_THREADS" 3)
        current_count_fixed[$round]=$(report_value "$current_report" "Count-only fixed: grip/gg -j$BENCH_THREADS" 3)
        baseline_count_regex[$round]=$(report_value "$baseline_report" "Count-only regex: grip/gg -j$BENCH_THREADS" 3)
        current_count_regex[$round]=$(report_value "$current_report" "Count-only regex: grip/gg -j$BENCH_THREADS" 3)
    fi
    for value in "${baseline_fixed[$round]}" "${current_fixed[$round]}" \
        "${baseline_regex[$round]}" "${current_regex[$round]}" \
        "${baseline_default_fixed[$round]}" "${current_default_fixed[$round]}" \
        "${baseline_default_regex[$round]}" "${current_default_regex[$round]}" \
        "${baseline_context[$round]}" "${current_context[$round]}"; do
        [[ "$value" =~ ^[0-9]+([.][0-9]+)?$ ]] || {
            printf 'could not parse benchmark result in round %s\n' "$round" >&2
            exit 2
        }
    done
    if [[ "$BENCH_COUNT_ONLY" == 1 ]]; then
        for value in "${baseline_count_fixed[$round]}" "${current_count_fixed[$round]}" \
            "${baseline_count_regex[$round]}" "${current_count_regex[$round]}"; do
            [[ "$value" =~ ^[0-9]+([.][0-9]+)?$ ]] || {
                printf 'could not parse count-only benchmark result in round %s\n' "$round" >&2
                exit 2
            }
        done
    fi
done

mkdir -p "$(dirname "$REPORT")"
cat "${current_report}" > "$REPORT"
baseline_fixed_median=$(median_of_three "${baseline_fixed[1]}" "${baseline_fixed[2]}" "${baseline_fixed[3]}")
current_fixed_median=$(median_of_three "${current_fixed[1]}" "${current_fixed[2]}" "${current_fixed[3]}")
baseline_regex_median=$(median_of_three "${baseline_regex[1]}" "${baseline_regex[2]}" "${baseline_regex[3]}")
current_regex_median=$(median_of_three "${current_regex[1]}" "${current_regex[2]}" "${current_regex[3]}")
baseline_default_fixed_median=$(median_of_three "${baseline_default_fixed[1]}" "${baseline_default_fixed[2]}" "${baseline_default_fixed[3]}")
current_default_fixed_median=$(median_of_three "${current_default_fixed[1]}" "${current_default_fixed[2]}" "${current_default_fixed[3]}")
baseline_default_regex_median=$(median_of_three "${baseline_default_regex[1]}" "${baseline_default_regex[2]}" "${baseline_default_regex[3]}")
current_default_regex_median=$(median_of_three "${current_default_regex[1]}" "${current_default_regex[2]}" "${current_default_regex[3]}")
baseline_context_median=$(median_of_three "${baseline_context[1]}" "${baseline_context[2]}" "${baseline_context[3]}")
current_context_median=$(median_of_three "${current_context[1]}" "${current_context[2]}" "${current_context[3]}")
fixed_delta_pct=$(awk -v baseline="$baseline_fixed_median" -v current="$current_fixed_median" \
    'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')
regex_delta_pct=$(awk -v baseline="$baseline_regex_median" -v current="$current_regex_median" \
    'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')
context_delta_pct=$(awk -v baseline="$baseline_context_median" -v current="$current_context_median" \
    'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')
default_fixed_delta_pct=$(awk -v baseline="$baseline_default_fixed_median" -v current="$current_default_fixed_median" \
    'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')
default_regex_delta_pct=$(awk -v baseline="$baseline_default_regex_median" -v current="$current_default_regex_median" \
    'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')
if [[ "$BENCH_COUNT_ONLY" == 1 ]]; then
    baseline_count_fixed_median=$(median_of_three "${baseline_count_fixed[1]}" "${baseline_count_fixed[2]}" "${baseline_count_fixed[3]}")
    current_count_fixed_median=$(median_of_three "${current_count_fixed[1]}" "${current_count_fixed[2]}" "${current_count_fixed[3]}")
    baseline_count_regex_median=$(median_of_three "${baseline_count_regex[1]}" "${baseline_count_regex[2]}" "${baseline_count_regex[3]}")
    current_count_regex_median=$(median_of_three "${current_count_regex[1]}" "${current_count_regex[2]}" "${current_count_regex[3]}")
    count_fixed_delta_pct=$(awk -v baseline="$baseline_count_fixed_median" -v current="$current_count_fixed_median" \
        'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')
    count_regex_delta_pct=$(awk -v baseline="$baseline_count_regex_median" -v current="$current_count_regex_median" \
        'BEGIN { printf "%+.1f%%", (current / baseline - 1) * 100 }')
fi

{
    printf '\n## Comparison with earlier Goose build\n\n'
    printf 'Baseline source commit: `%s`; current source: `%s`. Each value is the median of seven ' \
        "$BASELINE_LABEL" "$CURRENT_SOURCE"
    printf 'warm-cache samples; the order alternated across three rounds.\n\n'
    printf '| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |\n'
    printf '| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n'
    for round in 1 2 3; do
        awk -v round="$round" -v bf="${baseline_fixed[$round]}" -v cf="${current_fixed[$round]}" \
            -v br="${baseline_regex[$round]}" -v cr="${current_regex[$round]}" \
            -v bc="${baseline_context[$round]}" -v cc="${current_context[$round]}" \
            'BEGIN {
                printf "| %s | %s | %s | %+.1f%% | %s | %s | %+.1f%% | %s | %s | %+.1f%% |\n", \
                    round, bf, cf, (cf / bf - 1) * 100, br, cr, (cr / br - 1) * 100, \
                    bc, cc, (cc / bc - 1) * 100
            }'
    done
    awk -v bf="$baseline_fixed_median" -v cf="$current_fixed_median" \
        -v br="$baseline_regex_median" -v cr="$current_regex_median" \
        -v bc="$baseline_context_median" -v cc="$current_context_median" \
        'BEGIN {
            printf "| Median of rounds | %s | %s | %+.1f%% | %s | %s | %+.1f%% | %s | %s | %+.1f%% |\n", \
                bf, cf, (cf / bf - 1) * 100, br, cr, (cr / br - 1) * 100, \
                bc, cc, (cc / bc - 1) * 100
        }'
    printf '\nAcross the three-round medians, current-vs-baseline changes were %s fixed, %s regex, and %s context; positive values are slower and remain optimization targets. Ignore walking changed %s.\n' \
        "$fixed_delta_pct" "$regex_delta_pct" "$context_delta_pct" "$ignore_delta_pct"
    context_pattern_type=fixed
    if [[ "$BENCH_CONTEXT_REGEX" == 1 ]]; then context_pattern_type=regex; fi
    if [[ "$BENCH_CONTEXT_PCRE" == 1 ]]; then context_pattern_type=PCRE2; fi
    printf '\nThe comparison uses fixed-string, regex, and `-C %s` context modes on generated plain text; context uses the %s pattern, line numbers were %s and color mode was %s. ' \
        "$BENCH_CONTEXT_LINES" \
        "$context_pattern_type" \
        "$([[ "$BENCH_CONTEXT_LINE_NUMBERS" == 1 ]] && printf enabled || printf disabled)" \
        "$BENCH_COLOR"
    printf 'It does not measure encoded input, capped-file throughput for `--max-bytes`, '
    printf 'or binary-input performance.\n'
    printf '\nComparison CPU affinity: %s.\n' "$BENCH_CPU_AFFINITY"
} >> "$REPORT"

{
    printf '\n## Automatic-thread source comparison\n\n'
    printf 'Default-thread fixed-string and regex timings were captured alongside the explicit-thread and context workloads above. Each value is the median of seven warm-cache samples per round; order alternated across three rounds.\n\n'
    printf '| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |\n'
    printf '| ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n'
    for round in 1 2 3; do
        awk -v round="$round" -v bf="${baseline_default_fixed[$round]}" -v cf="${current_default_fixed[$round]}" \
            -v br="${baseline_default_regex[$round]}" -v cr="${current_default_regex[$round]}" \
            'BEGIN { printf "| %s | %s | %s | %+.1f%% | %s | %s | %+.1f%% |\n", round, bf, cf, (cf / bf - 1) * 100, br, cr, (cr / br - 1) * 100 }'
    done
    awk -v bf="$baseline_default_fixed_median" -v cf="$current_default_fixed_median" \
        -v br="$baseline_default_regex_median" -v cr="$current_default_regex_median" \
        'BEGIN { printf "| Median of rounds | %s | %s | %+.1f%% | %s | %s | %+.1f%% |\n", bf, cf, (cf / bf - 1) * 100, br, cr, (cr / br - 1) * 100 }'
    printf '\nDefault-thread changes across the three-round medians were %s fixed and %s regex; positive values are slower.\n' \
        "$default_fixed_delta_pct" "$default_regex_delta_pct"
} >> "$REPORT"

if [[ "$BENCH_COUNT_ONLY" == 1 ]]; then
    {
        printf '\n## Count-only source comparison\n\n'
        printf 'Count-only per-file totals were checked against the full-output line totals and normalized outputs were byte-identical before timing. Each cell is a seven-sample warm-cache median in milliseconds.\n\n'
        printf '| Round | Baseline fixed | Current fixed | Change | Baseline regex | Current regex | Change |\n'
        printf '| ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n'
        for round in 1 2 3; do
            awk -v round="$round" -v bf="${baseline_count_fixed[$round]}" -v cf="${current_count_fixed[$round]}" \
                -v br="${baseline_count_regex[$round]}" -v cr="${current_count_regex[$round]}" \
                'BEGIN { printf "| %s | %s | %s | %+.1f%% | %s | %s | %+.1f%% |\n", round, bf, cf, (cf / bf - 1) * 100, br, cr, (cr / br - 1) * 100 }'
        done
        printf '\nMedian-of-round changes were %s fixed and %s regex; positive values are slower.\n' \
            "$count_fixed_delta_pct" "$count_regex_delta_pct"
    } >> "$REPORT"
fi

{
    printf '\n## Ignore-walk comparison\n\n'
    printf 'The generated Git repository has %s ignored `.tmp` files and %s visible `.txt` files under `data/deep`. ' \
        "$IGNORE_FILES" "$IGNORE_FILES"
    printf 'All three file lists were compared byte-for-byte and contained %s visible paths. ' "$ignore_listed_files"
    printf 'One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.\n\n'
    printf '| Tool | Median (ms) | Range (ms) |\n| --- | ---: | ---: |\n'
    printf '| Goose baseline `%s` | %s | %s |\n' "$BASELINE_LABEL" "$baseline_ignore_ms" "$baseline_ignore_range"
    printf '| Goose candidate `%s` | %s | %s |\n' "$CURRENT_SOURCE" "$current_ignore_ms" "$current_ignore_range"
    printf '| ripgrep | %s | %s |\n' "$rg_ignore_ms" "$rg_ignore_range"
    printf '\nThe Goose candidate `%s` change versus baseline was %s. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.\n' \
        "$CURRENT_SOURCE" "$ignore_delta_pct"
    printf '\n## Default directory enumeration comparison\n\n'
    printf 'The same fixture contains %s ignored and %s visible entries in `data/deep`. Baseline and candidate output and statuses matched exactly; the visible path set also matched ripgrep after byte-sorting because default traversal order differs. Each timing is the median of seven warm-cache runs after one warm-up.\n\n' \
        "$IGNORE_FILES" "$IGNORE_FILES"
    printf '| Tool | Median (ms) | Range (ms) |\n| --- | ---: | ---: |\n'
    printf '| Goose baseline `%s` | %s | %s |\n' \
        "$BASELINE_LABEL" "$baseline_default_list_ms" "$baseline_default_list_range"
    printf '| Goose candidate `%s` | %s | %s |\n' \
        "$CURRENT_SOURCE" "$current_default_list_ms" "$current_default_list_range"
    printf '| ripgrep | %s | %s |\n' "$rg_default_list_ms" "$rg_default_list_range"
    printf '\nThe Goose candidate `%s` change versus baseline was %s. GNU grep has no equivalent `--files` listing mode.\n' \
        "$CURRENT_SOURCE" "$default_list_delta_pct"
} >> "$REPORT"

if [[ -s "$TASK_TMP/earlier-performance.md" ]]; then
    printf '\n' >> "$REPORT"
    cat "$TASK_TMP/earlier-performance.md" >> "$REPORT"
fi

printf 'Baseline %s vs %s; per-round medians (ms):\n' "$BASELINE_LABEL" "$CURRENT_SOURCE"
printf '  fixed: baseline %s / %s / %s; current %s / %s / %s\n' \
    "${baseline_fixed[1]}" "${baseline_fixed[2]}" "${baseline_fixed[3]}" \
    "${current_fixed[1]}" "${current_fixed[2]}" "${current_fixed[3]}"
printf '  regex: baseline %s / %s / %s; current %s / %s / %s\n' \
    "${baseline_regex[1]}" "${baseline_regex[2]}" "${baseline_regex[3]}" \
    "${current_regex[1]}" "${current_regex[2]}" "${current_regex[3]}"
printf '  default fixed: baseline %s / %s / %s; current %s / %s / %s (%s)\n' \
    "${baseline_default_fixed[1]}" "${baseline_default_fixed[2]}" "${baseline_default_fixed[3]}" \
    "${current_default_fixed[1]}" "${current_default_fixed[2]}" "${current_default_fixed[3]}" "$default_fixed_delta_pct"
printf '  default regex: baseline %s / %s / %s; current %s / %s / %s (%s)\n' \
    "${baseline_default_regex[1]}" "${baseline_default_regex[2]}" "${baseline_default_regex[3]}" \
    "${current_default_regex[1]}" "${current_default_regex[2]}" "${current_default_regex[3]}" "$default_regex_delta_pct"
printf '  context: baseline %s / %s / %s; current %s / %s / %s\n' \
    "${baseline_context[1]}" "${baseline_context[2]}" "${baseline_context[3]}" \
    "${current_context[1]}" "${current_context[2]}" "${current_context[3]}"
if [[ "$BENCH_COUNT_ONLY" == 1 ]]; then
    printf '  count-only fixed: baseline %s / %s / %s; current %s / %s / %s (%s)\n' \
        "${baseline_count_fixed[1]}" "${baseline_count_fixed[2]}" "${baseline_count_fixed[3]}" \
        "${current_count_fixed[1]}" "${current_count_fixed[2]}" "${current_count_fixed[3]}" "$count_fixed_delta_pct"
    printf '  count-only regex: baseline %s / %s / %s; current %s / %s / %s (%s)\n' \
        "${baseline_count_regex[1]}" "${baseline_count_regex[2]}" "${baseline_count_regex[3]}" \
        "${current_count_regex[1]}" "${current_count_regex[2]}" "${current_count_regex[3]}" "$count_regex_delta_pct"
fi
printf '  ignore walk: Goose baseline %s ms; candidate %s %s ms (%s); rg %s ms\n' \
    "$baseline_ignore_ms" "$CURRENT_SOURCE" "$current_ignore_ms" "$ignore_delta_pct" "$rg_ignore_ms"
printf '  default directory enumeration: baseline %s ms; candidate %s %s ms (%s); rg %s ms\n' \
    "$baseline_default_list_ms" "$CURRENT_SOURCE" "$current_default_list_ms" \
    "$default_list_delta_pct" "$rg_default_list_ms"
printf 'Benchmark report written to %s\n' "$REPORT"
