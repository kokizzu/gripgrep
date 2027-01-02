#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=${1:-"$ROOT/build/gg"}
[[ -x "$BIN" ]] || { printf 'benchmark candidate is not executable: %s\n' "$BIN" >&2; exit 2; }
[[ -x "$BIN-pcre2" ]] || { printf 'benchmark candidate PCRE2 helper is not executable: %s\n' "$BIN-pcre2" >&2; exit 2; }

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-benchmark-compare-pcre2.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

report="$TASK_TMP/compare.md"
log="$TASK_TMP/compare.log"
if ! make -C "$ROOT" benchmark-compare \
    BENCH_BASELINE_REF=HEAD \
    BENCH_CURRENT_BINARY="$BIN" \
    BENCH_CONTEXT_PCRE=1 \
    BENCH_CONTEXT_LINES=1 \
    BENCH_THREADS=1 \
    BENCH_CONTEXT_THREADS=1 \
    BENCH_FILES=2 \
    BENCH_ROWS_PER_FILE=202 \
    BENCH_NEEDLE_EVERY=101 \
    BENCH_TARGET_EVERY=251 \
    BENCH_REPORT="$report" \
    > "$log" 2>&1; then
    cat "$log" >&2
    exit 1
fi

if ! rg -F -q 'context uses the PCRE2 pattern' "$report"; then
    printf 'benchmark report did not record PCRE2 context mode: %s\n' "$report" >&2
    cat "$log" >&2
    exit 1
fi

printf '%s\n' 'Exact-source PCRE2-context comparison passed with byte, stderr, and exit-status parity.'
