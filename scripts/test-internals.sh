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

mkdir -p \
    "$TASK_TMP/fixtures/ignore-invalid" \
    "$TASK_TMP/fixtures/ignore/custom" \
    "$TASK_TMP/fixtures/cache/allowed" \
    "$TASK_TMP/fixtures/cache/blocked" \
    "$TASK_TMP/fixtures/cache/directory/a/b" \
    "$TASK_TMP/fixtures/cache/reuse-old" \
    "$TASK_TMP/fixtures/cache/multi-old" \
    "$TASK_TMP/fixtures/cache/multi-child-old" \
    "$TASK_TMP/fixtures/walk/empty" \
    "$TASK_TMP/fixtures/walk/no-read" \
    "$TASK_TMP/fixtures/walk/real-dir"
ln -s "$ROOT/tests" "$TASK_TMP/tests"
printf '\357\273\277before\r\n\377\376\r\nafter\r\nspace\\ \r\nlast' \
    > "$TASK_TMP/fixtures/ignore-invalid/.gitignore"
printf 'foo\n' > "$TASK_TMP/fixtures/ignore/custom/.customignore"
printf 'bar\n' > "$TASK_TMP/fixtures/ignore/custom/.ignore"
printf 'ignored\n' > "$TASK_TMP/fixtures/cache/allowed/.ignore"
printf 'blocked/\n' > "$TASK_TMP/fixtures/cache/.ignore"
printf '**\n' > "$TASK_TMP/fixtures/cache/directory/a/b/.ignore"
printf '*.tmp\n' > "$TASK_TMP/fixtures/cache/reuse-old/.ignore"
printf '*.tmp\n' > "$TASK_TMP/fixtures/cache/multi-old/.ignore"
printf '*.tmp\n' > "$TASK_TMP/fixtures/cache/multi-child-old/.ignore"
touch "$TASK_TMP/fixtures/walk/regular-file"
chmod 000 "$TASK_TMP/fixtures/walk/no-read"
ln -s real-dir "$TASK_TMP/fixtures/walk/root-link"
mkfifo "$TASK_TMP/fixtures/walk/fifo"

make -C "$ROOT" goose ARGS="build src/internal_tests.goose -o $TASK_TMP/gg-internal-tests"
output="$TASK_TMP/test-output"
if ! (cd "$TASK_TMP" && "$TASK_TMP/gg-internal-tests") > "$output"; then
    rg -v '^(GLOBTEST|IGNORETEST|IGNOREDIFF) ' "$output" | rg -v '^$'
    exit 1
fi
report_path=${INTERNAL_TEST_REPORT:-${GLOB_INTERNAL_TEST_REPORT:-}}
if [[ -n "$report_path" ]]; then
    mkdir -p "$(dirname "$report_path")"
    cp "$output" "$report_path"
fi
rg -v '^(GLOBTEST|IGNORETEST|IGNOREDIFF) ' "$output" | rg -v '^$'
