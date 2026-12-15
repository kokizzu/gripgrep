#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

find_goose() {
    local candidate
    local -a candidates=()
    if [[ -n "${GOOSE_BIN:-}" ]]; then
        candidates=("$GOOSE_BIN")
    else
        candidates=(
            /tmp/multifx-goose-v2026.5/goose-v2026.5-linux-x64/goose
            /tmp/kokizzu-goose-v2026.4/goose-v2026.4-linux-x64/goose
        )
        if [[ -n "${PATH:-}" ]]; then
            local directory
            IFS=: read -r -a PATH_DIRS <<< "$PATH"
            for directory in "${PATH_DIRS[@]}"; do candidates+=("$directory/goose"); done
        fi
    fi

    for candidate in "${candidates[@]}"; do
        if [[ -x "$candidate" ]] && "$candidate" version 2>/dev/null | rg -q '^goose v'; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    printf 'Goose language compiler not found. Set GOOSE_BIN to its executable path.\n' >&2
    return 127
}

build_binary() {
    local output="$1"
    local compiler
    compiler=$(find_goose)
    mkdir -p "$(dirname "$output")"
    "$compiler" build "$ROOT/src/gripgrep.goose" -o "$output"
}

case "${1:-}" in
    version)
        compiler=$(find_goose)
        exec "$compiler" version
        ;;
    help)
        compiler=$(find_goose)
        exec "$compiler" --help
        ;;
    goose)
        shift
        compiler=$(find_goose)
        exec "$compiler" "$@"
        ;;
    build)
        output="${2:-build/gg}"
        [[ -n "$output" ]] || output=build/gg
        [[ "$output" = /* ]] || output="$ROOT/$output"
        build_binary "$output"
        printf 'Built %s\n' "$output"
        ;;
    build-32)
        output="${2:-build/gg-i686}"
        stack_reserve="${GOOSE_STACK_RESERVE_32:-32M}"
        [[ -n "$output" ]] || output=build/gg-i686
        [[ "$output" = /* ]] || output="$ROOT/$output"
        compiler=$(find_goose)
        mkdir -p "$(dirname "$output")"
        chmod +x "$ROOT/scripts/gcc-32.sh"
        GOOSE_CC="$ROOT/scripts/gcc-32.sh" "$compiler" build "$ROOT/src/gripgrep.goose" -o "$output" --stack-reserve "$stack_reserve"
        printf 'Built %s with 32-bit GCC code generation and %s stack reserve\n' "$output" "$stack_reserve"
        ;;
    run)
        shift
        if [[ "$#" -eq 0 ]]; then
            printf 'Usage: make run ARGS="PATTERN [PATH ...]"\n' >&2
            exit 2
        fi
        task_tmp=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-run.XXXXXX")
        trap 'rm -rf -- "$task_tmp"' EXIT
        build_binary "$task_tmp/gg"
        "$task_tmp/gg" "$@"
        ;;
    clean)
        output="$ROOT/build/gg"
        if [[ -e "$output" ]]; then
            printf 'Removing generated build output: %s\n' "$output"
            rm -f -- "$output"
        fi
        rmdir "$ROOT/build" 2>/dev/null || true
        ;;
    *)
        printf 'usage: %s {version|help|goose|build|run|clean}\n' "$0" >&2
        exit 2
        ;;
esac
