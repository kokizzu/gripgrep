#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BINARY=${1:-}
[[ -n "$BINARY" && -x "$BINARY" ]] || {
    printf 'expected an executable grip/gg test binary: %s\n' "$BINARY" >&2
    exit 2
}
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-fixed-multifold-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
REPORT="$TASK_TMP/report.md"

BENCH_FIXED_MULTIFOLD_BASELINE_BINARY="$BINARY" \
BENCH_FIXED_MULTIFOLD_CURRENT_BINARY="$BINARY" \
BENCH_FIXED_MULTIFOLD_FILES=3 \
BENCH_FIXED_MULTIFOLD_ROWS_PER_FILE=257 \
BENCH_FIXED_MULTIFOLD_ROUNDS=1 \
BENCH_FIXED_MULTIFOLD_SAMPLES=3 \
BENCH_FIXED_MULTIFOLD_REPORT="$REPORT" \
    bash "$ROOT/scripts/benchmark_fixed_multifold.sh"

for expected in 'Mode: `-F -i -f patterns.txt`.' '| sparse |' '| dense |' '| miss |'; do
    rg -F -q -- "$expected" "$REPORT" || {
        printf 'report is missing expected row: %s\n' "$expected" >&2
        sed -n '1,30p' "$REPORT" >&2
        exit 1
    }
done
line_count=$(wc -l < "${REPORT%.md}.tsv")
[[ "$line_count" -eq 49 ]] || {
    printf 'expected 49 raw TSV lines, found %s\n' "$line_count" >&2
    exit 1
}
printf '%s\n' 'fixed multi-pattern benchmark parity and report checks passed'
