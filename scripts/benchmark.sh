#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-bench.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
FIXTURE="$TASK_TMP/corpus"
BENCH_BINARY="${GRIPGREP_BENCH_BINARY:-}"
BIN="${BENCH_BINARY:-$TASK_TMP/gg}"
REPORT="${GRIPGREP_BENCH_REPORT:-$ROOT/BENCHMARK.md}"
FILES=24
ROWS_PER_FILE=25000
RUNS=7
PATTERN=needle
REGEX='needle|target-[0-9]{2}'

rg --version > /dev/null
grep --version > /dev/null
if [[ -n "$BENCH_BINARY" ]]; then
    [[ -x "$BIN" ]] || { printf 'benchmark binary is not executable: %s\n' "$BIN" >&2; exit 2; }
else
    bash "$ROOT/scripts/gripgrep.sh" build "$BIN"
fi
mkdir -p "$FIXTURE"
for ((file_number = 1; file_number <= FILES; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    awk -v rows="$ROWS_PER_FILE" 'BEGIN { for (i = 1; i <= rows; i++) printf "row-%06d %s\n", i, (i % 101 == 0 ? "needle" : (i % 251 == 0 ? "target-42" : "haystack")) }' > "$FIXTURE/$filename"
done

# Verify identical matching lines before comparing speed.
"$BIN" -F "$PATTERN" "$FIXTURE" > "$TASK_TMP/gg.out"
rg --no-heading -F -- "$PATTERN" "$FIXTURE" > "$TASK_TMP/rg.out"
grep -rF -- "$PATTERN" "$FIXTURE" > "$TASK_TMP/grep.out"
LC_ALL=C sort "$TASK_TMP/gg.out" > "$TASK_TMP/gg.sorted"
LC_ALL=C sort "$TASK_TMP/rg.out" > "$TASK_TMP/rg.sorted"
LC_ALL=C sort "$TASK_TMP/grep.out" > "$TASK_TMP/grep.sorted"
diff -u "$TASK_TMP/rg.sorted" "$TASK_TMP/gg.sorted"
diff -u "$TASK_TMP/grep.sorted" "$TASK_TMP/gg.sorted"
match_lines=$(wc -l < "$TASK_TMP/gg.out")

"$BIN" "$REGEX" "$FIXTURE" > "$TASK_TMP/gg.regex.out"
rg --no-heading -- "$REGEX" "$FIXTURE" > "$TASK_TMP/rg.regex.out"
grep -rE -- "$REGEX" "$FIXTURE" > "$TASK_TMP/grep.regex.out"
LC_ALL=C sort "$TASK_TMP/gg.regex.out" > "$TASK_TMP/gg.regex.sorted"
LC_ALL=C sort "$TASK_TMP/rg.regex.out" > "$TASK_TMP/rg.regex.sorted"
LC_ALL=C sort "$TASK_TMP/grep.regex.out" > "$TASK_TMP/grep.regex.sorted"
diff -u "$TASK_TMP/rg.regex.sorted" "$TASK_TMP/gg.regex.sorted"
diff -u "$TASK_TMP/grep.regex.sorted" "$TASK_TMP/gg.regex.sorted"
regex_match_lines=$(wc -l < "$TASK_TMP/gg.regex.out")

measure() {
    local label="$1"
    shift
    local started finished
    started=$(date +%s%N)
    "$@" > /dev/null
    finished=$(date +%s%N)
    printf '%s\n' "$((finished - started))" >> "$TASK_TMP/$label.times"
}

# Warm the page cache once, then collect repeated measurements.
"$BIN" -F "$PATTERN" "$FIXTURE" > /dev/null
rg --no-heading -F -- "$PATTERN" "$FIXTURE" > /dev/null
grep -rF -- "$PATTERN" "$FIXTURE" > /dev/null
"$BIN" "$REGEX" "$FIXTURE" > /dev/null
rg --no-heading -- "$REGEX" "$FIXTURE" > /dev/null
grep -rE -- "$REGEX" "$FIXTURE" > /dev/null
for ((run = 1; run <= RUNS; run++)); do
    case $((run % 3)) in
        1)
            measure rg rg --no-heading -F -- "$PATTERN" "$FIXTURE"
            measure grep grep -rF -- "$PATTERN" "$FIXTURE"
            measure gg "$BIN" -F "$PATTERN" "$FIXTURE"
            ;;
        2)
            measure grep grep -rF -- "$PATTERN" "$FIXTURE"
            measure gg "$BIN" -F "$PATTERN" "$FIXTURE"
            measure rg rg --no-heading -F -- "$PATTERN" "$FIXTURE"
            ;;
        0)
            measure gg "$BIN" -F "$PATTERN" "$FIXTURE"
            measure rg rg --no-heading -F -- "$PATTERN" "$FIXTURE"
            measure grep grep -rF -- "$PATTERN" "$FIXTURE"
            ;;
    esac
    case $((run % 3)) in
        1)
            measure rg_regex rg --no-heading -- "$REGEX" "$FIXTURE"
            measure grep_regex grep -rE -- "$REGEX" "$FIXTURE"
            measure gg_regex "$BIN" "$REGEX" "$FIXTURE"
            ;;
        2)
            measure grep_regex grep -rE -- "$REGEX" "$FIXTURE"
            measure gg_regex "$BIN" "$REGEX" "$FIXTURE"
            measure rg_regex rg --no-heading -- "$REGEX" "$FIXTURE"
            ;;
        0)
            measure gg_regex "$BIN" "$REGEX" "$FIXTURE"
            measure rg_regex rg --no-heading -- "$REGEX" "$FIXTURE"
            measure grep_regex grep -rE -- "$REGEX" "$FIXTURE"
            ;;
    esac
done

median_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n "$((RUNS / 2 + 1))p"; }
min_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n '1p'; }
max_ns() { LC_ALL=C sort -n "$TASK_TMP/$1.times" | sed -n "${RUNS}p"; }
format_ms() { awk -v ns="$1" 'BEGIN { printf "%.3f", ns / 1000000 }'; }
format_mibs() { awk -v bytes="$1" -v ns="$2" 'BEGIN { printf "%.1f", bytes / (ns / 1000000000) / 1048576 }'; }
ratio() { awk -v n="$1" -v d="$2" 'BEGIN { printf "%.2fx", n / d }'; }
samples() { awk 'BEGIN { separator = "" } { printf "%s%s", separator, $0; separator = " " }' "$1"; }

fixture_bytes=$(du -sb "$FIXTURE" | awk '{ print $1 }')
gg_median=$(median_ns gg)
rg_median=$(median_ns rg)
grep_median=$(median_ns grep)
gg_regex_median=$(median_ns gg_regex)
rg_regex_median=$(median_ns rg_regex)
grep_regex_median=$(median_ns grep_regex)
gg_min=$(min_ns gg); gg_max=$(max_ns gg)
rg_min=$(min_ns rg); rg_max=$(max_ns rg)
grep_min=$(min_ns grep); grep_max=$(max_ns grep)
gg_regex_min=$(min_ns gg_regex); gg_regex_max=$(max_ns gg_regex)
rg_regex_min=$(min_ns rg_regex); rg_regex_max=$(max_ns rg_regex)
grep_regex_min=$(min_ns grep_regex); grep_regex_max=$(max_ns grep_regex)
gg_ms=$(format_ms "$gg_median"); rg_ms=$(format_ms "$rg_median"); grep_ms=$(format_ms "$grep_median")
gg_regex_ms=$(format_ms "$gg_regex_median"); rg_regex_ms=$(format_ms "$rg_regex_median"); grep_regex_ms=$(format_ms "$grep_regex_median")
gg_range="$(format_ms "$gg_min")–$(format_ms "$gg_max")"
rg_range="$(format_ms "$rg_min")–$(format_ms "$rg_max")"
grep_range="$(format_ms "$grep_min")–$(format_ms "$grep_max")"
gg_regex_range="$(format_ms "$gg_regex_min")–$(format_ms "$gg_regex_max")"
rg_regex_range="$(format_ms "$rg_regex_min")–$(format_ms "$rg_regex_max")"
grep_regex_range="$(format_ms "$grep_regex_min")–$(format_ms "$grep_regex_max")"
gg_mibs=$(format_mibs "$fixture_bytes" "$gg_median")
rg_mibs=$(format_mibs "$fixture_bytes" "$rg_median")
grep_mibs=$(format_mibs "$fixture_bytes" "$grep_median")
gg_regex_mibs=$(format_mibs "$fixture_bytes" "$gg_regex_median")
rg_regex_mibs=$(format_mibs "$fixture_bytes" "$rg_regex_median")
grep_regex_mibs=$(format_mibs "$fixture_bytes" "$grep_regex_median")
gg_vs_rg=$(ratio "$gg_median" "$rg_median")
gg_vs_grep=$(ratio "$gg_median" "$grep_median")
gg_regex_vs_rg=$(ratio "$gg_regex_median" "$rg_regex_median")
gg_regex_vs_grep=$(ratio "$gg_regex_median" "$grep_regex_median")
stamp=$(date '+%Y-%m-%d %H:%M %Z')
goose_version=$(bash "$ROOT/scripts/gripgrep.sh" version)
rg_version=$(rg --version | sed -n '1p')
grep_version=$(grep --version | sed -n '1p')
kernel=$(uname -srmo)
logical_cpus=$(getconf _NPROCESSORS_ONLN)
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

mkdir -p "$(dirname "$REPORT")"
cat > "$REPORT" <<EOF
# grip/gg search benchmark

Measured: $stamp
Source commit: $source_commit
Goose compiler: $goose_version
Reference tools: $rg_version; $grep_version
Host: $kernel; $logical_cpus logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string and
regular-expression matching. The fixed pattern was needle; the regex was
$REGEX. The corpus has $FILES files, each with $ROWS_PER_FILE lines
($((FILES * ROWS_PER_FILE)) lines total), and $fixture_bytes bytes on disk.
Fixed search matched $match_lines lines; regex search matched $regex_match_lines
lines. Outputs were sorted and compared byte-for-byte before timing. One warm-up
run preceded $RUNS measured runs per tool. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg | $gg_ms | $gg_range | $gg_mibs |
| Fixed string: rg | $rg_ms | $rg_range | $rg_mibs |
| Fixed string: GNU grep | $grep_ms | $grep_range | $grep_mibs |
| Regex: grip/gg | $gg_regex_ms | $gg_regex_range | $gg_regex_mibs |
| Regex: rg | $rg_regex_ms | $rg_regex_range | $rg_regex_mibs |
| Regex: GNU grep | $grep_regex_ms | $grep_regex_range | $grep_regex_mibs |

For fixed-string search, grip/gg was $gg_vs_rg the rg median and $gg_vs_grep
the GNU grep median. For regex search, it was $gg_regex_vs_rg the rg median and
$gg_regex_vs_grep the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: $(samples "$TASK_TMP/gg.times")
- rg: $(samples "$TASK_TMP/rg.times")
- grep: $(samples "$TASK_TMP/grep.times")

Raw regex samples in nanoseconds (run order):

- grip/gg: $(samples "$TASK_TMP/gg_regex.times")
- rg: $(samples "$TASK_TMP/rg_regex.times")
- grep: $(samples "$TASK_TMP/grep_regex.times")

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.
EOF

printf 'Fixed and regex output verified across all tools (%s and %s lines).\n' "$match_lines" "$regex_match_lines"
printf 'Benchmark report written to %s\n' "$REPORT"
printf 'Fixed medians: grip/gg %s ms, rg %s ms, grep %s ms\n' "$gg_ms" "$rg_ms" "$grep_ms"
printf 'Regex medians: grip/gg %s ms, rg %s ms, grep %s ms\n' "$gg_regex_ms" "$rg_regex_ms" "$grep_regex_ms"
