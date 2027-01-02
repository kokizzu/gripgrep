#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GG_BINARY=${1:-"$ROOT/build/gg-pcre2"}
REPORT=${BENCH_PCRE2_COUNT_REPORT:-}
FILES=${BENCH_PCRE2_COUNT_FILES:-24}
ROWS_PER_FILE=${BENCH_PCRE2_COUNT_ROWS_PER_FILE:-250000}
TARGET_EVERY=${BENCH_PCRE2_COUNT_TARGET_EVERY:-128}
INPUT_REPEATS=${BENCH_PCRE2_COUNT_INPUT_REPEATS:-20}
RUNS=${BENCH_PCRE2_COUNT_RUNS:-7}
CPU=${BENCH_PCRE2_COUNT_CPU-9}
PATTERN='target-[0-9]{2}'
FALSE_PREFIX='target-4x'
export LC_ALL=C

[[ -x "$GG_BINARY" ]] || { printf 'helper-enabled benchmark binary is not executable: %s\n' "$GG_BINARY" >&2; exit 2; }
for value in "$FILES" "$ROWS_PER_FILE" "$TARGET_EVERY" "$INPUT_REPEATS" "$RUNS"; do
    [[ "$value" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid sparse PCRE2 count benchmark value: %s\n' "$value" >&2; exit 2; }
done
[[ "$TARGET_EVERY" -gt 1 ]] || { printf '%s\n' 'sparse PCRE2 count benchmark requires target hits less often than every row' >&2; exit 2; }
if [[ -n "$CPU" ]]; then
    [[ "$CPU" =~ ^[0-9,-]+$ ]] || { printf 'invalid benchmark CPU list: %s\n' "$CPU" >&2; exit 2; }
fi

RG_BIN=$(command -v rg || true)
GREP_BIN=$(command -v grep || true)
[[ -n "$RG_BIN" && -x "$RG_BIN" ]] || { printf '%s\n' 'ripgrep is required for PCRE2 count benchmarking' >&2; exit 2; }
[[ -n "$GREP_BIN" && -x "$GREP_BIN" ]] || { printf '%s\n' 'GNU grep is required for PCRE2 count benchmarking' >&2; exit 2; }

if [[ -z "$REPORT" ]]; then
    REPORT="/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-count-sparse-$(TZ=Asia/Singapore date +%Y%m%d-%H%M%S).md"
elif [[ "$REPORT" != /* ]]; then
    REPORT="$ROOT/$REPORT"
fi
[[ ! -e "$REPORT" ]] || { printf 'benchmark report already exists: %s\n' "$REPORT" >&2; exit 2; }
REPORT_DIR=$(dirname "$REPORT")
mkdir -p "$REPORT_DIR"

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-pcre2-count.XXXXXX")
REPORT_TMP=''
cleanup() {
    rm -rf -- "$TASK_TMP"
    if [[ -n "$REPORT_TMP" && -e "$REPORT_TMP" ]]; then rm -f -- "$REPORT_TMP"; fi
}
trap cleanup EXIT

generation_started=$(date +%s%N)
mkdir -p "$TASK_TMP/corpus"
for ((file_number = 1; file_number <= FILES; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    start_row=$(((file_number - 1) * ROWS_PER_FILE))
    awk -v rows="$ROWS_PER_FILE" -v start_row="$start_row" \
        -v needle_every=0 -v target_every="$TARGET_EVERY" \
        -v near_prefix_every=1 -v near_prefix_text="$FALSE_PREFIX" \
        -f "$ROOT/scripts/profile_search_corpus.awk" > "$TASK_TMP/corpus/$filename"
done
generation_finished=$(date +%s%N)

unique_paths=("$TASK_TMP/corpus"/*)
repeated_paths=()
for ((repeat = 1; repeat <= INPUT_REPEATS; repeat++)); do
    repeated_paths+=("${unique_paths[@]}")
done
unique_bytes=$(wc -c "$TASK_TMP/corpus"/* | awk 'END { print $1 }')
input_bytes=$((unique_bytes * INPUT_REPEATS))
expected_operands=$((FILES * INPUT_REPEATS))
expected_hits=$(((FILES * ROWS_PER_FILE) / TARGET_EVERY * INPUT_REPEATS))
source_commit=$(git -C "$ROOT" rev-parse --short HEAD)

run_pinned() {
    if [[ -n "$CPU" ]]; then taskset --cpu-list "$CPU" "$@"; else "$@"; fi
}

run_tool() {
    case "$1" in
        gg)
            run_pinned env LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$GG_BINARY" \
                --threads 1 -c -H -P "$PATTERN" "${repeated_paths[@]}"
            ;;
        rg)
            run_pinned env LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$RG_BIN" \
                --threads 1 --no-heading --count --with-filename -P -- "$PATTERN" "${repeated_paths[@]}"
            ;;
        grep)
            run_pinned env LC_ALL=C "$GREP_BIN" -H -c -P -e "$PATTERN" "${repeated_paths[@]}"
            ;;
        *)
            printf 'invalid PCRE2 count benchmark tool: %s\n' "$1" >&2
            return 2
            ;;
    esac
}

parity_started=$(date +%s%N)
for tool in gg rg grep; do
    if run_tool "$tool" > "$TASK_TMP/$tool.parity.stdout" 2> "$TASK_TMP/$tool.parity.stderr"; then
        tool_status=0
    else
        tool_status=$?
    fi
    if [[ "$tool_status" -ne 0 || -s "$TASK_TMP/$tool.parity.stderr" ]]; then
        printf '%s parity failed: exit=%s stderr_empty=%s\n' \
            "$tool" "$tool_status" "$([[ ! -s "$TASK_TMP/$tool.parity.stderr" ]] && printf yes || printf no)" >&2
        exit 1
    fi
done
if ! cmp -s "$TASK_TMP/gg.parity.stdout" "$TASK_TMP/rg.parity.stdout" || \
   ! cmp -s "$TASK_TMP/gg.parity.stdout" "$TASK_TMP/grep.parity.stdout"; then
    printf '%s\n' 'PCRE2 digit-pair count stdout differs between gg, ripgrep, and GNU grep' >&2
    exit 1
fi
parity_bytes=$(wc -c < "$TASK_TMP/gg.parity.stdout")
count_totals=$(awk -F: '{ lines += 1; total += $NF } END { printf "%d %d", lines, total }' "$TASK_TMP/gg.parity.stdout")
read -r output_lines counted_hits <<< "$count_totals"
if [[ "$output_lines" -ne "$expected_operands" || "$counted_hits" -ne "$expected_hits" ]]; then
    printf 'unexpected PCRE2 count output: records=%s expected=%s count=%s expected=%s\n' \
        "$output_lines" "$expected_operands" "$counted_hits" "$expected_hits" >&2
    exit 1
fi
parity_finished=$(date +%s%N)

timed_run() {
    local tool="$1" record="${2:-1}" started finished status
    started=$(date +%s%N)
    if run_tool "$tool" > "$TASK_TMP/$tool.timed.stdout" 2> "$TASK_TMP/$tool.timed.stderr"; then
        status=0
    else
        status=$?
    fi
    finished=$(date +%s%N)
    if [[ "$status" -ne 0 || -s "$TASK_TMP/$tool.timed.stderr" ]] || \
       ! cmp -s "$TASK_TMP/gg.parity.stdout" "$TASK_TMP/$tool.timed.stdout"; then
        printf 'timed %s run failed exact output/stderr/status validation (exit %s)\n' "$tool" "$status" >&2
        return 1
    fi
    if [[ "$record" == 1 ]]; then printf '%s\n' "$((finished - started))" >> "$TASK_TMP/$tool.times"; fi
}

for tool in gg rg grep; do timed_run "$tool" 0; done
timing_started=$(date +%s%N)
orders=('gg rg grep' 'rg grep gg' 'grep gg rg' 'gg grep rg' 'grep rg gg' 'rg gg grep')
for ((run = 1; run <= RUNS; run++)); do
    read -r -a order <<< "${orders[$(((run - 1) % ${#orders[@]}))]}"
    for tool in "${order[@]}"; do timed_run "$tool"; done
done
timing_finished=$(date +%s%N)

median_ns() {
    LC_ALL=C sort -n "$TASK_TMP/$1.times" | awk -v n="$RUNS" \
        '{ values[NR] = $1 } END { if (n % 2) printf "%.0f", values[(n + 1) / 2]; else printf "%.0f", (values[n / 2] + values[n / 2 + 1]) / 2 }'
}
min_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | awk 'NR == 1 { print; exit }'; }
max_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | awk 'END { print }'; }
sample_list() { awk 'BEGIN { separator = "" } { printf "%s%s", separator, $0; separator = " " }' "$TASK_TMP/$1.times"; }
format_stats() {
    local tool="$1" median minimum maximum
    median=$(median_ns "$tool")
    minimum=$(min_ns "$tool")
    maximum=$(max_ns "$tool")
    awk -v bytes="$input_bytes" -v median="$median" -v minimum="$minimum" -v maximum="$maximum" \
        'BEGIN { printf "%.3f ms | %.3f–%.3f ms | %.1f MiB/s", median / 1000000, minimum / 1000000, maximum / 1000000, bytes / (median / 1000000000) / 1048576 }'
}

generation_ms=$(((generation_finished - generation_started) / 1000000))
parity_ms=$(((parity_finished - parity_started) / 1000000))
timing_ms=$(((timing_finished - timing_started) / 1000000))
workflow_ms=$(((timing_finished - generation_started) / 1000000))
REPORT_TMP=$(mktemp "$REPORT_DIR/.pcre2-count-report.XXXXXX")
{
    printf '# grip/gg sparse PCRE2 digit-pair count benchmark\n\n'
    printf 'Measured: %s\n' "$(TZ=Asia/Singapore date '+%Y-%m-%d %H:%M %z')"
    printf 'Source commit: %s\n' "$source_commit"
    printf 'Binary: %s (helper-enabled PCRE2 build)\n' "$GG_BINARY"
    printf 'Pattern: `%s`; %s files x %s rows; target hit every %s rows; false-prefix `%s` on all other rows.\n' \
        "$PATTERN" "$FILES" "$ROWS_PER_FILE" "$TARGET_EVERY" "$FALSE_PREFIX"
    printf 'Input repeats: %s; %s file arguments; %s corpus bytes per tool; CPU: %s; LC_ALL=C; warm cache.\n' \
        "$INPUT_REPEATS" "$expected_operands" "$input_bytes" "${CPU:-unpinned}"
    printf 'Pattern route: helper-enabled `-P -c` digit-pair count path.\n'
    printf 'Tool versions: gg `%s`; ripgrep `%s`; GNU grep `%s`.\n' \
        "$("$GG_BINARY" --version | head -n 1)" "$("$RG_BIN" --version | head -n 1)" "$("$GREP_BIN" --version | head -n 1)"
    printf 'Parity: exact stdout across gg, ripgrep, and GNU grep; all stderr empty; exit status 0; %s file arguments; %s matching lines counted.\n' \
        "$output_lines" "$counted_hits"
    printf 'Output bytes: %s; samples per tool: %s after one warmup; deterministic rotated launch order.\n\n' "$parity_bytes" "$RUNS"
    printf '## Median throughput\n\n| Tool | Median | Range | Throughput |\n|---|---:|---:|---:|\n'
    printf '| grip/gg | %s |\n' "$(format_stats gg)"
    printf '| ripgrep | %s |\n' "$(format_stats rg)"
    printf '| GNU grep | %s |\n\n' "$(format_stats grep)"
    printf 'Raw samples in nanoseconds (rotated tool order):\n\n'
    printf '%s\n' "- gg: $(sample_list gg)" "- ripgrep: $(sample_list rg)" "- GNU grep: $(sample_list grep)" ''
    printf 'Stage elapsed: fixture generation %s ms, exact parity preflight %s ms, timed samples %s ms; workflow through sample completion %s ms.\n' \
        "$generation_ms" "$parity_ms" "$timing_ms" "$workflow_ms"
} > "$REPORT_TMP"
mv -n -- "$REPORT_TMP" "$REPORT"
if [[ -e "$REPORT_TMP" ]]; then
    printf 'refusing to overwrite concurrent benchmark report: %s\n' "$REPORT" >&2
    exit 2
fi
REPORT_TMP=''
cat "$REPORT"
