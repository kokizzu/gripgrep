#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BASELINE_REF=${BENCH_BASELINE_REF:-HEAD}
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-bench-compare.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

BASELINE_COMMIT=$(git -C "$ROOT" rev-parse --verify "$BASELINE_REF^{commit}")
BASELINE_LABEL=${BASELINE_COMMIT:0:7}
if [[ -f "$ROOT/BENCHMARK.md" ]]; then
    sed -n '/^## Earlier performance follow-ups$/,$p' "$ROOT/BENCHMARK.md" > "$TASK_TMP/earlier-performance.md"
fi
mkdir -p "$TASK_TMP/baseline"
git -C "$ROOT" archive "$BASELINE_COMMIT" src | tar -x -C "$TASK_TMP/baseline"

make -C "$ROOT" goose ARGS="build $TASK_TMP/baseline/src/gripgrep.goose -o $TASK_TMP/gg-baseline"
make -C "$ROOT" build OUT="$TASK_TMP/gg-current"

run_benchmark() {
    local label="$1" binary="$2" source="$3" report="$4"
    local log="$TASK_TMP/$label.log"
    if ! make -C "$ROOT" benchmark BENCH_BINARY="$binary" BENCH_REPORT="$report" \
        BENCH_SOURCE_COMMIT="$source" > "$log" 2>&1; then
        cat "$log" >&2
        return 1
    fi
    sed -n '/Fixed and regex output verified/p; /Fixed medians:/p; /Regex medians:/p' "$log"
}

report_value() {
    local report="$1" selector="$2" field="$3"
    awk -F '|' -v selector="$selector" -v field="$field" \
        '$2 ~ selector { gsub(/[[:space:]]/, "", $field); print $field; exit }' "$report"
}

median_of_three() {
    printf '%s\n' "$@" | LC_ALL=C sort -n | sed -n '2p'
}

for round in 1 2 3; do
    baseline_report="$TASK_TMP/round-$round-baseline.md"
    current_report="$TASK_TMP/round-$round-current.md"
    if (( round % 2 == 1 )); then
        run_benchmark "round-$round-baseline" "$TASK_TMP/gg-baseline" "$BASELINE_LABEL" "$baseline_report"
        run_benchmark "round-$round-current" "$TASK_TMP/gg-current" \
            "working tree based on $BASELINE_LABEL" "$current_report"
    else
        run_benchmark "round-$round-current" "$TASK_TMP/gg-current" \
            "working tree based on $BASELINE_LABEL" "$current_report"
        run_benchmark "round-$round-baseline" "$TASK_TMP/gg-baseline" "$BASELINE_LABEL" "$baseline_report"
    fi

    baseline_fixed[$round]=$(report_value "$baseline_report" 'Fixed string: grip/gg' 3)
    current_fixed[$round]=$(report_value "$current_report" 'Fixed string: grip/gg' 3)
    baseline_regex[$round]=$(report_value "$baseline_report" 'Regex: grip/gg' 3)
    current_regex[$round]=$(report_value "$current_report" 'Regex: grip/gg' 3)
    for value in "${baseline_fixed[$round]}" "${current_fixed[$round]}" \
        "${baseline_regex[$round]}" "${current_regex[$round]}"; do
        [[ "$value" =~ ^[0-9]+([.][0-9]+)?$ ]] || {
            printf 'could not parse benchmark result in round %s\n' "$round" >&2
            exit 2
        }
    done
done

cat "${current_report}" > "$ROOT/BENCHMARK.md"
baseline_fixed_median=$(median_of_three "${baseline_fixed[1]}" "${baseline_fixed[2]}" "${baseline_fixed[3]}")
current_fixed_median=$(median_of_three "${current_fixed[1]}" "${current_fixed[2]}" "${current_fixed[3]}")
baseline_regex_median=$(median_of_three "${baseline_regex[1]}" "${baseline_regex[2]}" "${baseline_regex[3]}")
current_regex_median=$(median_of_three "${current_regex[1]}" "${current_regex[2]}" "${current_regex[3]}")

{
    printf '\n## Comparison with pre-change Goose build\n\n'
    printf 'Baseline source commit: %s. Each table value is the median of seven ' "$BASELINE_LABEL"
    printf 'warm-cache samples; the order alternated across three rounds.\n\n'
    printf '| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |\n'
    printf '| ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n'
    for round in 1 2 3; do
        awk -v round="$round" -v bf="${baseline_fixed[$round]}" -v cf="${current_fixed[$round]}" \
            -v br="${baseline_regex[$round]}" -v cr="${current_regex[$round]}" \
            'BEGIN {
                printf "| %s | %s | %s | %+.1f%% | %s | %s | %+.1f%% |\n", \
                    round, bf, cf, (cf / bf - 1) * 100, br, cr, (cr / br - 1) * 100
            }'
    done
    awk -v bf="$baseline_fixed_median" -v cf="$current_fixed_median" \
        -v br="$baseline_regex_median" -v cr="$current_regex_median" \
        'BEGIN {
            printf "| Median of rounds | %s | %s | %+.1f%% | %s | %s | %+.1f%% |\n", \
                bf, cf, (cf / bf - 1) * 100, br, cr, (cr / br - 1) * 100
        }'
    printf '\nThe comparison uses default fixed-string and regex modes on generated plain text. '
    printf 'It does not measure encoded input, capped-file throughput for `--max-bytes`, '
    printf 'or binary-input performance.\n'
} >> "$ROOT/BENCHMARK.md"

if [[ -s "$TASK_TMP/earlier-performance.md" ]]; then
    printf '\n' >> "$ROOT/BENCHMARK.md"
    cat "$TASK_TMP/earlier-performance.md" >> "$ROOT/BENCHMARK.md"
fi

printf 'Baseline %s vs working tree; per-round medians (ms):\n' "$BASELINE_LABEL"
printf '  fixed: baseline %s / %s / %s; current %s / %s / %s\n' \
    "${baseline_fixed[1]}" "${baseline_fixed[2]}" "${baseline_fixed[3]}" \
    "${current_fixed[1]}" "${current_fixed[2]}" "${current_fixed[3]}"
printf '  regex: baseline %s / %s / %s; current %s / %s / %s\n' \
    "${baseline_regex[1]}" "${baseline_regex[2]}" "${baseline_regex[3]}" \
    "${current_regex[1]}" "${current_regex[2]}" "${current_regex[3]}"
printf 'Benchmark report written to %s\n' "$ROOT/BENCHMARK.md"
