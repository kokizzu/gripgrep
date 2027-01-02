#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GG_BINARY=${1:-"$ROOT/build/gg-pcre2"}
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-pcre2-count-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
REPORT="$TASK_TMP/report.md"

[[ -x "$GG_BINARY" ]] || { printf 'helper-enabled test binary is not executable: %s\n' "$GG_BINARY" >&2; exit 2; }

BENCH_PCRE2_COUNT_FILES=2 \
BENCH_PCRE2_COUNT_ROWS_PER_FILE=64 \
BENCH_PCRE2_COUNT_TARGET_EVERY=8 \
BENCH_PCRE2_COUNT_INPUT_REPEATS=2 \
BENCH_PCRE2_COUNT_RUNS=2 \
BENCH_PCRE2_COUNT_CPU= \
BENCH_PCRE2_COUNT_REPORT="$REPORT" \
bash "$ROOT/scripts/benchmark_pcre2_count_sparse.sh" "$GG_BINARY"

rg -q '^Parity: exact stdout across gg, ripgrep, and GNU grep; all stderr empty; exit status 0; 4 file arguments; 32 matching lines counted\.$' "$REPORT"
rg -q '^Pattern: `target-\[0-9\]\{2\}`; 2 files x 64 rows; target hit every 8 rows; false-prefix `target-4x` on all other rows\.$' "$REPORT"
rg -q '^Output bytes: [0-9]+; samples per tool: 2 after one warmup; deterministic rotated launch order\.$' "$REPORT"
rg -q '^## Median throughput$' "$REPORT"
rg -q '^\| grip/gg \| [0-9.]+ ms \| [0-9.]+–[0-9.]+ ms \| [0-9.]+ MiB/s \|$' "$REPORT"
rg -q '^\| ripgrep \| [0-9.]+ ms \| [0-9.]+–[0-9.]+ ms \| [0-9.]+ MiB/s \|$' "$REPORT"
rg -q '^\| GNU grep \| [0-9.]+ ms \| [0-9.]+–[0-9.]+ ms \| [0-9.]+ MiB/s \|$' "$REPORT"

printf '%s\n' 'sparse PCRE2 digit-pair count benchmark validation passed'
