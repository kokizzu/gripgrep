#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
    printf '%s\n' 'usage: test_match_only_output.sh GG_BINARY' >&2
    exit 2
fi

binary="$1"
rg_binary=$(command -v rg)
if [[ ! -x "$binary" ]]; then
    printf 'grip/gg binary is not executable: %s\n' "$binary" >&2
    exit 2
fi

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-match-only-output.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

fail() {
    printf 'match-only output test failed: %s\n' "$1" >&2
    exit 1
}

run_pair() {
    local label="$1"
    shift
    local rg_status=0 gg_status=0

    if "$rg_binary" -j1 "$@" > "$TASK_TMP/rg.out" 2> "$TASK_TMP/rg.err"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" -j1 "$@" > "$TASK_TMP/gg.out" 2> "$TASK_TMP/gg.err"; then
        gg_status=0
    else
        gg_status=$?
    fi

    if [[ "$rg_status" -ne "$gg_status" ]]; then
        printf '%s: status rg=%d gg=%d\n' "$label" "$rg_status" "$gg_status" >&2
        fail "$label exit status"
    fi
    if ! cmp -s -- "$TASK_TMP/rg.out" "$TASK_TMP/gg.out"; then
        diff -u -- "$TASK_TMP/rg.out" "$TASK_TMP/gg.out" >&2 || true
        fail "$label stdout bytes"
    fi
    if ! cmp -s -- "$TASK_TMP/rg.err" "$TASK_TMP/gg.err"; then
        diff -u -- "$TASK_TMP/rg.err" "$TASK_TMP/gg.err" >&2 || true
        fail "$label stderr bytes"
    fi
}

printf 'needle target-42 needle!\ntarget-42needle\nmiss\n' > "$TASK_TMP/first.txt"
printf 'target-42\nneedle needle\n' > "$TASK_TMP/second.txt"
printf 'before\nneedle needle\nbetween\nend\n' > "$TASK_TMP/context.txt"
printf 'needle\r\ntarget-42\r\n' > "$TASK_TMP/crlf.txt"
printf 'needle\000target-42\000miss\000' > "$TASK_TMP/nul.txt"
printf '  needle target-42  \n' > "$TASK_TMP/trim.txt"

run_pair 'dense fixed multi-hit rows' -F -o -e needle -e target-42 "$TASK_TMP/first.txt"
run_pair 'variable match lengths and path/line/byte prefixes' -F -H -n -b -o -e needle -e target-42 "$TASK_TMP/first.txt" "$TASK_TMP/second.txt"
run_pair 'no-match status' -F -o absent "$TASK_TMP/first.txt"
run_pair 'match-only context records' -F -o -C1 -e needle "$TASK_TMP/context.txt"
run_pair 'CRLF record terminators' --crlf -F -o -e needle -e target-42 "$TASK_TMP/crlf.txt"
run_pair 'NUL record terminators' --null-data -F -o -e needle -e target-42 "$TASK_TMP/nul.txt"
run_pair 'trimmed match output' --trim -F -o -e needle -e target-42 "$TASK_TMP/trim.txt"

printf '%s\n' 'fixed match-only output characterization passed'
