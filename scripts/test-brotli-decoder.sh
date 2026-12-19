#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
task_tmp="$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-brotli-test.XXXXXX")"
trap 'rm -rf -- "$task_tmp"' EXIT

make -C "$root" goose ARGS="build $root/tests/support/brotli_decoder_tests.goose -o $task_tmp/brotli-decoder-tests"
test_output="$task_tmp/test-output"
test_status=0
(cd "$root" && /usr/bin/timeout --kill-after=2s 30s "$task_tmp/brotli-decoder-tests") > "$test_output" 2>&1 || test_status=$?
if ((test_status != 0)); then
    cat "$test_output" >&2
    printf 'Goose Brotli decoder tests failed with status %s.\n' "$test_status" >&2
    exit "$test_status"
fi
cat "$test_output"
rg -x 'BROTLI_DECODER_TESTS_PASSED cases=([1-9][0-9]*)' "$test_output" >/dev/null
