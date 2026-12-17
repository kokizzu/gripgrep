#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)

if [[ "${1:-run}" == clean ]]; then
    scratch="${2:-}"
    case "$scratch" in
        /tmp/gripgrep-internal-test.*) ;;
        *) printf 'Refusing unexpected internal-test scratch path: %s\n' "$scratch" >&2; exit 2 ;;
    esac
    if [[ ! -d "$scratch" ]]; then
        exit 0
    fi
    shopt -s dotglob nullglob
    contents=("$scratch"/*)
    if [[ "${#contents[@]}" -gt 0 ]]; then
        printf 'Refusing to remove non-empty scratch directory:\n' >&2
        printf '  %s\n' "${contents[@]}" >&2
        exit 2
    fi
    printf 'Removing reviewed empty test scratch directory: %s\n' "$scratch"
    rmdir -- "$scratch"
    exit 0
fi

if [[ "${1:-run}" != run ]]; then
    printf 'Usage: %s [run|clean /tmp/gripgrep-internal-test.*]\n' "$0" >&2
    exit 2
fi

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-internal-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

make -C "$ROOT" goose ARGS="build src/internal_tests.goose -o $TASK_TMP/gg-internal-tests"
output="$TASK_TMP/test-output"
if ! "$TASK_TMP/gg-internal-tests" > "$output"; then
    cat "$output"
    exit 1
fi
if [[ -n "${GLOB_INTERNAL_TEST_REPORT:-}" ]]; then
    mkdir -p "$(dirname "$GLOB_INTERNAL_TEST_REPORT")"
    cp "$output" "$GLOB_INTERNAL_TEST_REPORT"
fi
rg -v '^GLOBTEST ' "$output"
