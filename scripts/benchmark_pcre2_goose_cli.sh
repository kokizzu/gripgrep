#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
    printf '%s\n' 'usage: benchmark_pcre2_goose_cli.sh GG_BINARY' >&2
    exit 2
fi

binary="$1"
[[ -x "$binary" ]] || { printf 'benchmark binary is not executable: %s\n' "$binary" >&2; exit 2; }
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-pcre2-goose-bench.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
FIXTURE="$TASK_TMP/corpus"
FILES=24
ROWS_PER_FILE=25000
RUNS=7
PATTERN=needle

rg --version > /dev/null
mkdir -p "$FIXTURE"
for ((file_number = 1; file_number <= FILES; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    awk -v rows="$ROWS_PER_FILE" 'BEGIN { for (i = 1; i <= rows; i++) printf "row-%06d %s\n", i, (i % 101 == 0 ? "needle" : (i % 251 == 0 ? "target-42" : "haystack")) }' > "$FIXTURE/$filename"
done

"$binary" -P "$PATTERN" "$FIXTURE" > "$TASK_TMP/goose.out"
rg --threads 1 --no-heading -P -- "$PATTERN" "$FIXTURE" > "$TASK_TMP/rg.out"
LC_ALL=C sort "$TASK_TMP/goose.out" > "$TASK_TMP/goose.sorted"
LC_ALL=C sort "$TASK_TMP/rg.out" > "$TASK_TMP/rg.sorted"
diff -q "$TASK_TMP/goose.sorted" "$TASK_TMP/rg.sorted" > /dev/null || {
    printf '%s\n' 'Goose PCRE2 literal output differed from ripgrep; benchmark stopped.' >&2
    exit 1
}

measure() {
    local label="$1" started finished
    shift
    started=$(date +%s%N)
    "$@" > /dev/null
    finished=$(date +%s%N)
    printf '%s\n' "$((finished - started))" >> "$TASK_TMP/$label.times"
}

# Warm both tools, then alternate run order so one binary does not always get
# the warmer page cache or the same position in each round.
"$binary" -P "$PATTERN" "$FIXTURE" > /dev/null
rg --threads 1 --no-heading -P -- "$PATTERN" "$FIXTURE" > /dev/null
for ((run = 1; run <= RUNS; run++)); do
    if ((run % 2)); then
        measure goose "$binary" -P "$PATTERN" "$FIXTURE"
        measure rg rg --threads 1 --no-heading -P -- "$PATTERN" "$FIXTURE"
    else
        measure rg rg --threads 1 --no-heading -P -- "$PATTERN" "$FIXTURE"
        measure goose "$binary" -P "$PATTERN" "$FIXTURE"
    fi
done

goose_median=$(LC_ALL=C sort -n "$TASK_TMP/goose.times" | sed -n '4p')
goose_min=$(LC_ALL=C sort -n "$TASK_TMP/goose.times" | sed -n '1p')
goose_max=$(LC_ALL=C sort -n "$TASK_TMP/goose.times" | sed -n '7p')
rg_median=$(LC_ALL=C sort -n "$TASK_TMP/rg.times" | sed -n '4p')
rg_min=$(LC_ALL=C sort -n "$TASK_TMP/rg.times" | sed -n '1p')
rg_max=$(LC_ALL=C sort -n "$TASK_TMP/rg.times" | sed -n '7p')
goose_samples=$(awk 'BEGIN { separator = "" } { printf "%s%s", separator, $0; separator = " " }' "$TASK_TMP/goose.times")
rg_samples=$(awk 'BEGIN { separator = "" } { printf "%s%s", separator, $0; separator = " " }' "$TASK_TMP/rg.times")
fixture_bytes=$(du -sb "$FIXTURE" | awk '{ print $1 }')
awk -v goose_ns="$goose_median" -v rg_ns="$rg_median" -v bytes="$fixture_bytes" \
    -v goose_min="$goose_min" -v goose_max="$goose_max" -v rg_min="$rg_min" -v rg_max="$rg_max" \
    -v runs="$RUNS" -v pattern="$PATTERN" \
    'BEGIN {
        printf "PCRE2 literal CLI parity passed; pattern=%s; bytes=%d; runs=%d\n", pattern, bytes, runs;
        printf "median ms: grip/gg Goose=%0.3f, ripgrep PCRE2=%0.3f; ratio=%0.2fx\n",
            goose_ns / 1000000, rg_ns / 1000000, goose_ns / rg_ns;
        printf "range ms: grip/gg Goose=%0.3f-%0.3f, ripgrep PCRE2=%0.3f-%0.3f\n",
            goose_min / 1000000, goose_max / 1000000, rg_min / 1000000, rg_max / 1000000;
        printf "throughput MiB/s: grip/gg Goose=%0.1f, ripgrep PCRE2=%0.1f\n",
            bytes / (goose_ns / 1000000000) / 1048576,
            bytes / (rg_ns / 1000000000) / 1048576;
    }'
printf 'raw samples ns: grip/gg Goose=%s; ripgrep PCRE2=%s\n' "$goose_samples" "$rg_samples"
