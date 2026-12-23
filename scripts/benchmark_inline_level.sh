#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
LEVEL=${BENCH_INLINE_LEVEL:-1}
BASELINE_REF=${BENCH_BASELINE_REF:-HEAD}
REPORT=${BENCH_REPORT:-}
BUILD_ONLY=${BENCH_BUILD_ONLY:-0}
[[ "$LEVEL" =~ ^[012]$ ]] || { printf 'invalid Goose inlining level: %s\n' "$LEVEL" >&2; exit 2; }
[[ "$BUILD_ONLY" =~ ^[01]$ ]] || { printf 'invalid build-only setting: %s\n' "$BUILD_ONLY" >&2; exit 2; }
[[ -n "$REPORT" ]] || { printf 'set BENCH_REPORT to a persistent report path\n' >&2; exit 2; }
if ! git -C "$ROOT" diff --quiet "$BASELINE_REF" -- src; then
    printf 'baseline %s does not contain the same src/ tree as the working tree; inlining comparisons require identical Goose source\n' \
        "$BASELINE_REF" >&2
    exit 2
fi
if [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi
mkdir -p "$(dirname "$REPORT")"

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-inline-bench.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
candidate="$TASK_TMP/gg-inline-o$LEVEL"

GOOSE_CC="$ROOT/scripts/gcc-context-count.sh" \
    make -C "$ROOT" goose ARGS="build $ROOT/src/gripgrep.goose -o $candidate -O$LEVEL"

if [[ "$BUILD_ONLY" == 1 ]]; then
    printf 'Built Goose inlining candidate at -O%s; benchmark skipped.\n' "$LEVEL"
    exit 0
fi

BENCH_CURRENT_BINARY="$candidate" \
BENCH_BASELINE_REF="$BASELINE_REF" \
BENCH_REPORT="$REPORT" \
BENCH_THREADS="${BENCH_THREADS:-4}" \
BENCH_CONTEXT_THREADS="${BENCH_CONTEXT_THREADS:-${BENCH_THREADS:-4}}" \
BENCH_CONTEXT_LINE_NUMBERS="${BENCH_CONTEXT_LINE_NUMBERS:-1}" \
BENCH_CONTEXT_LINES="${BENCH_CONTEXT_LINES:-1}" \
BENCH_RIPGREP_THREADS="${BENCH_RIPGREP_THREADS:-}" \
BENCH_FILES="${BENCH_FILES:-24}" \
BENCH_ROWS_PER_FILE="${BENCH_ROWS_PER_FILE:-25000}" \
BENCH_NEEDLE_EVERY="${BENCH_NEEDLE_EVERY:-101}" \
BENCH_TARGET_EVERY="${BENCH_TARGET_EVERY:-251}" \
BENCH_NEAR_PREFIX_EVERY="${BENCH_NEAR_PREFIX_EVERY:-0}" \
BENCH_NEAR_PREFIX_TEXT="${BENCH_NEAR_PREFIX_TEXT:-nexxxxxx}" \
bash "$ROOT/scripts/benchmark-compare.sh"

printf '\n## Goose inlining level\n\nThe candidate binary used Goose `-O%s`; the baseline used its default `-O2`.\n' \
    "$LEVEL" >> "$REPORT"
