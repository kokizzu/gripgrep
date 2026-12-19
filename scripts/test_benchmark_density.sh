#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=${1:-"$ROOT/build/gg"}
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-benchmark-density.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

run_case() {
    local label="$1" needle_every="$2" target_every="$3" expected="$4"
    local report="$TASK_TMP/$label.md" log="$TASK_TMP/$label.log"
    if ! make -C "$ROOT" benchmark \
        BENCH_BINARY="$BIN" BENCH_REPORT="$report" \
        BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 \
        BENCH_NEEDLE_EVERY="$needle_every" BENCH_TARGET_EVERY="$target_every" \
        > "$log" 2>&1; then
        cat "$log" >&2
        return 1
    fi
    if ! rg -F -q "Fixed search matched $expected lines; regex search matched $expected" "$report"; then
        printf 'benchmark %s did not report %s fixed and regex matches:\n' "$label" "$expected" >&2
        rg -n 'Fixed search matched' "$report" >&2 || true
        return 1
    fi
}

run_case sparse 101 251 4
run_case dense 2 0 202
run_case every-line 1 0 404

if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_NEEDLE_EVERY=-1 \
    > "$TASK_TMP/invalid.log" 2>&1; then
    printf 'benchmark accepted a negative match interval\n' >&2
    exit 1
fi
rg -F -q 'invalid benchmark match interval: -1' "$TASK_TMP/invalid.log"
printf 'Benchmark density settings passed (sparse, dense, every-line).\n'
