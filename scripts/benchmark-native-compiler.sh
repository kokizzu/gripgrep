#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BENCH_CPUS=${BENCH_CPUS:-}
[[ -n "$BENCH_CPUS" ]] || { printf '%s\n' 'set BENCH_CPUS to the CPU list for the paired run' >&2; exit 2; }

REPORT=${BENCH_REPORT:-"/home/kyz/.local/state/codex/benchmarks/gripgrep-native-compiler-$(date +%Y%m%d-%H%M%S).md"}
if [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi

NATIVE_BINARY="$ROOT/build/gg-native"
make -C "$ROOT" --no-print-directory build-native OUT="$NATIVE_BINARY"
EXPECTED_NATIVE_HASH=$(sed -n '1p' "$NATIVE_BINARY.native")
ACTUAL_NATIVE_HASH=$(sha256sum "$NATIVE_BINARY" | awk '{ print $1 }')
[[ "$ACTUAL_NATIVE_HASH" == "$EXPECTED_NATIVE_HASH" ]] || {
    printf '%s\n' 'native build marker does not match candidate binary' >&2
    exit 1
}

taskset --cpu-list "$BENCH_CPUS" env \
    BENCH_CURRENT_BINARY="$NATIVE_BINARY" \
    BENCH_BASELINE_REF="${BENCH_BASELINE_REF:-HEAD}" \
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

ACTUAL_NATIVE_HASH=$(sha256sum "$NATIVE_BINARY" | awk '{ print $1 }')
[[ "$ACTUAL_NATIVE_HASH" == "$EXPECTED_NATIVE_HASH" ]] || {
    printf '%s\n' 'benchmark changed the native candidate binary' >&2
    exit 1
}

printf '\nCandidate current build used GCC with `-march=native -mtune=native` appended after Goose’s default C flags; the baseline used the default GCC target flags. The native binary remains at `%s`; benchmark scratch was removed.\n' "$NATIVE_BINARY" >> "$REPORT"
printf 'Native-target compiler comparison written to %s\n' "$REPORT"
