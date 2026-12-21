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
    "$TASK_TMP/fixtures/searcher-binary" \
    "$TASK_TMP/fixtures/searcher-glue" \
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
walk_dirent_names=(alpha 'backslash\\name' $'line\nbreak' $'tab\tname' zeta $'\xffbyte')
for name in "${walk_dirent_names[@]}"; do
    : > "$TASK_TMP/fixtures/walk/$name"
done
chmod 000 "$TASK_TMP/fixtures/walk/no-read"
ln -s real-dir "$TASK_TMP/fixtures/walk/root-link"
mkfifo "$TASK_TMP/fixtures/walk/fifo"

mkdir -p "$TASK_TMP/goose-src"
for source in "$ROOT"/src/*.goose; do
    case "$(basename "$source")" in
        gripgrep.goose|internal_tests.goose|pcre2.goose) ;;
        *) ln -s "$source" "$TASK_TMP/goose-src/$(basename "$source")" ;;
    esac
done
cp -- "$ROOT/src/gripgrep.goose" "$TASK_TMP/goose-src/gripgrep.goose"
cp -- "$ROOT/src/internal_tests.goose" "$TASK_TMP/goose-src/internal_tests.goose"
cp -- "$ROOT/src/pcre2.goose" "$TASK_TMP/goose-src/pcre2.goose"
sed -i 's/^const PCRE2_HELPER = false;$/const PCRE2_HELPER = true;/' "$TASK_TMP/goose-src/pcre2.goose"
chmod 755 "$ROOT/scripts/gcc-context-count.sh"
GRIPGREP_REAL_CC="${GOOSE_CC:-/usr/bin/cc}" GOOSE_CC="$ROOT/scripts/gcc-context-count.sh" \
    make -C "$ROOT" goose ARGS="build $TASK_TMP/goose-src/internal_tests.goose -o $TASK_TMP/gg-internal-tests"
output="$TASK_TMP/test-output"
test_status=0
(cd "$TASK_TMP" && timeout --kill-after=2s 30s "$TASK_TMP/gg-internal-tests") > "$output" || test_status=$?
if ((test_status != 0)); then
    rg -v '^(FILETEST|GLOBTEST|IGNORETEST|IGNORELOCALTEST|IGNOREDIFF|LINETEST|MATCHERTEST|PCRE2TEST|SEARCHBINARYTEST|SEARCHERGLUETEST|SEARCHERCONFIGTEST|PRINTERPATHTEST|JSONTEST|FLAGTEST|REGEXLITERALTEST|REGEXMATCHERTEST|REGEXBANTEST|LINEBUFFERTEST) ' "$output" | rg -v '^$'
    if ((test_status == 124)); then
        printf '%s\n' 'Goose internal test runner exceeded its 30-second no-hang limit.' >&2
    else
        printf 'Goose internal test runner failed with status %s.\n' "$test_status" >&2
    fi
    exit "$test_status"
fi
line_step_output="$TASK_TMP/line-step-invalid-position"
if (cd "$TASK_TMP" && "$TASK_TMP/gg-internal-tests" --test-line-step-past-end) > "$line_step_output" 2>&1; then
    printf 'Expected line-step past-end validation to fail.\n' >&2
    exit 1
fi
if ! rg -x 'LINESTEP_REJECTED_INVALID_POSITION' "$line_step_output" >/dev/null; then
    printf 'Line-step past-end test failed for an unexpected reason:\n' >&2
    cat "$line_step_output" >&2
    exit 1
fi
printf '%s\n' 'LINETEST lines::line_step_advance_to_past_end' >> "$output"
report_path=${INTERNAL_TEST_REPORT:-${GLOB_INTERNAL_TEST_REPORT:-}}
if [[ -n "$report_path" ]]; then
    mkdir -p "$(dirname "$report_path")"
    cp "$output" "$report_path"
fi
rg -v '^(FILETEST|GLOBTEST|IGNORETEST|IGNORELOCALTEST|IGNOREDIFF|LINETEST|MATCHERTEST|PCRE2TEST|SEARCHBINARYTEST|SEARCHERGLUETEST|SEARCHERCONFIGTEST|PRINTERPATHTEST|JSONTEST|FLAGTEST|REGEXLITERALTEST|REGEXMATCHERTEST|REGEXBANTEST|LINEBUFFERTEST) ' "$output" | rg -v '^$'
