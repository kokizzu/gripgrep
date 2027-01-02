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

run_stats_pair() {
    local label="$1"
    shift
    local rg_status=0 gg_status=0

    if "$rg_binary" -j1 --stats "$@" > "$TASK_TMP/rg.stats" 2> "$TASK_TMP/rg.stats.err"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" -j1 --stats "$@" > "$TASK_TMP/gg.stats" 2> "$TASK_TMP/gg.stats.err"; then
        gg_status=0
    else
        gg_status=$?
    fi

    if [[ "$rg_status" -ne "$gg_status" ]]; then
        printf '%s: status rg=%d gg=%d\n' "$label" "$rg_status" "$gg_status" >&2
        fail "$label exit status"
    fi
    sed -E '/^[0-9]+([.][0-9]+)? seconds (spent searching|total)$/d' "$TASK_TMP/rg.stats" > "$TASK_TMP/rg.stats.normalized"
    sed -E '/^[0-9]+([.][0-9]+)? seconds (spent searching|total)$/d' "$TASK_TMP/gg.stats" > "$TASK_TMP/gg.stats.normalized"
    if ! cmp -s -- "$TASK_TMP/rg.stats.normalized" "$TASK_TMP/gg.stats.normalized"; then
        diff -u -- "$TASK_TMP/rg.stats.normalized" "$TASK_TMP/gg.stats.normalized" >&2 || true
        fail "$label deterministic stats bytes"
    fi
    if ! cmp -s -- "$TASK_TMP/rg.stats.err" "$TASK_TMP/gg.stats.err"; then
        diff -u -- "$TASK_TMP/rg.stats.err" "$TASK_TMP/gg.stats.err" >&2 || true
        fail "$label stderr bytes"
    fi
    if ! rg -q '^41 bytes printed$' "$TASK_TMP/gg.stats.normalized"; then
        fail "$label expected printed-byte count"
    fi
}

printf 'needle target-42 needle!\ntarget-42needle\nmiss\n' > "$TASK_TMP/first.txt"
printf 'target-42\nneedle needle\n' > "$TASK_TMP/second.txt"
printf 'before\nneedle needle\nbetween\nend\n' > "$TASK_TMP/context.txt"
printf 'needle\r\ntarget-42\r\n' > "$TASK_TMP/crlf.txt"
printf 'needle\000target-42\000miss\000' > "$TASK_TMP/nul.txt"
printf '  needle target-42  \n' > "$TASK_TMP/trim.txt"
printf 'abc ab zabc b\n' > "$TASK_TMP/overlap.txt"
printf 'abc\nab\n' > "$TASK_TMP/patterns-forward.txt"
printf 'ab\nabc\n' > "$TASK_TMP/patterns-reverse.txt"
awk 'BEGIN { for (i = 1; i <= 40000; i++) {
    if (i % 997 == 0) printf "row-%06d needle needle\n", i
    else printf "row-%06d nexxxxxx\n", i
} }' > "$TASK_TMP/sparse.txt"
awk 'BEGIN { for (i = 1; i <= 40000; i++) printf "row-%06d nexxxxxx\n", i }' \
    > "$TASK_TMP/sparse-miss.txt"
awk 'BEGIN { for (i = 1; i <= 40000; i++) {
    if (i % 997 == 0) {
        if (i % 2 == 0) printf "row-%06d NEEDLE\n", i
        else printf "row-%06d nEeDlE\n", i
    } else if (i % 11 == 0) printf "row-%06d NEXXXXXX\n", i
    else printf "row-%06d nexxxxxx\n", i
} }' > "$TASK_TMP/case-insensitive-sparse.txt"
awk 'BEGIN { for (i = 1; i <= 40000; i++) {
    if (i % 11 == 0) printf "row-%06d NEXXXXXX\n", i
    else printf "row-%06d nexxxxxx\n", i
} }' > "$TASK_TMP/case-insensitive-miss.txt"
awk 'BEGIN { for (i = 1; i <= 40000; i++) {
    if (i % 2 == 0) printf "row-%06d NEEDLE\n", i
    else printf "row-%06d nEeDlE\n", i
} }' > "$TASK_TMP/case-insensitive-dense.txt"
printf 'NEEDLE\r\nnexxxxxx\r\nnEeDlE\r\n' > "$TASK_TMP/case-insensitive-crlf.txt"
printf 'NEEDLE\000nexxxxxx\000nEeDlE\000' > "$TASK_TMP/case-insensitive-nul.txt"

run_pair 'dense fixed multi-hit rows' -F -o -e needle -e target-42 "$TASK_TMP/first.txt"
run_pair 'sparse single-pattern fixed match-only across chunks' -F -o needle "$TASK_TMP/sparse.txt"
run_pair 'sparse single-pattern byte offsets across chunks' -F -b -o needle "$TASK_TMP/sparse.txt"
run_pair 'sparse single-pattern line and byte offsets across chunks' -F -n -b -o needle "$TASK_TMP/sparse.txt"
run_pair 'sparse single-pattern line numbers across chunks' -F -n -o needle "$TASK_TMP/sparse.txt"
run_pair 'sparse single-pattern filename prefixes across files' -F -H -o needle \
    "$TASK_TMP/sparse.txt" "$TASK_TMP/sparse-miss.txt"
run_pair 'all-miss single-pattern false-prefix match-only' -F -o needle "$TASK_TMP/sparse-miss.txt"
run_pair 'default-regex numbered and byte-offset match-only across chunks' -n -b -o needle "$TASK_TMP/sparse.txt"
run_pair 'default-regex line-number match-only across chunks' -n -o needle "$TASK_TMP/sparse.txt"
run_pair 'default-regex byte-offset match-only across chunks' -b -o needle "$TASK_TMP/sparse.txt"
run_pair 'default-regex match-only false-prefix misses' -n -b -o needle "$TASK_TMP/sparse-miss.txt"
run_pair 'default-regex plain match-only across chunks' -o 'needle|target-[0-9][0-9]' "$TASK_TMP/sparse.txt"
run_pair 'default-regex plain alternatives and repeated matches across files' -o 'needle|target-[0-9]{2}' \
    "$TASK_TMP/first.txt" "$TASK_TMP/second.txt"
run_pair 'default-regex plain match-only false-prefix misses' -o 'needle|target-[0-9][0-9]' \
    "$TASK_TMP/sparse-miss.txt"
run_pair 'default-regex alternatives and repeated matches with prefixes' -n -b -o 'needle|target-[0-9]{2}' \
    "$TASK_TMP/first.txt" "$TASK_TMP/second.txt"
run_pair 'default-regex CRLF match-only offsets' --crlf -n -b -o needle "$TASK_TMP/crlf.txt"
run_pair 'default-regex plain CRLF match-only' --crlf -o 'needle|target-[0-9]{2}' "$TASK_TMP/crlf.txt"
run_pair 'case-insensitive fixed match-only across sparse chunks preserves match casing' -F -i -o needle \
    "$TASK_TMP/case-insensitive-sparse.txt"
run_pair 'case-insensitive fixed numbered byte-offset match-only across chunks' -F -i -n -b -o needle \
    "$TASK_TMP/case-insensitive-sparse.txt"
run_pair 'case-insensitive fixed match-only dense control preserves match casing' -F -i -o needle \
    "$TASK_TMP/case-insensitive-dense.txt"
run_pair 'case-insensitive fixed match-only all-miss false prefixes' -F -i -o needle \
    "$TASK_TMP/case-insensitive-miss.txt"
run_pair 'case-insensitive fixed match-only CRLF records' --crlf -F -i -o needle \
    "$TASK_TMP/case-insensitive-crlf.txt"
run_pair 'case-insensitive fixed match-only NUL records' --null-data -F -i -o needle \
    "$TASK_TMP/case-insensitive-nul.txt"
run_stats_pair 'match-only plain stats byte accounting' -F -o -e needle -e target-42 "$TASK_TMP/first.txt"
run_pair 'variable match lengths and path/line/byte prefixes' -F -H -n -b -o -e needle -e target-42 "$TASK_TMP/first.txt" "$TASK_TMP/second.txt"
run_pair 'no-match status' -F -o absent "$TASK_TMP/first.txt"
run_pair 'match-only context records' -F -o -C1 -e needle "$TASK_TMP/context.txt"
run_pair 'CRLF record terminators' --crlf -F -o -e needle -e target-42 "$TASK_TMP/crlf.txt"
run_pair 'NUL record terminators' --null-data -F -o -e needle -e target-42 "$TASK_TMP/nul.txt"
run_pair 'trimmed match output' --trim -F -o -e needle -e target-42 "$TASK_TMP/trim.txt"
run_pair 'fixed alternatives preserve first-pattern priority at the same start' -F -o -e abc -e ab "$TASK_TMP/overlap.txt"
run_pair 'fixed alternatives preserve a shorter first pattern at the same start' -F -o -e ab -e abc "$TASK_TMP/overlap.txt"
run_pair 'fixed alternatives prefer the leftmost start over pattern order' -F -o -e b -e abc "$TASK_TMP/overlap.txt"
run_pair 'fixed alternatives from a pattern file preserve order' -F -o -f "$TASK_TMP/patterns-forward.txt" "$TASK_TMP/overlap.txt"
run_pair 'fixed alternatives from a reversed pattern file preserve order' -F -o -f "$TASK_TMP/patterns-reverse.txt" "$TASK_TMP/overlap.txt"
run_pair 'fixed alternatives with no matches preserve exit status' -F -o -e absent -e missing "$TASK_TMP/overlap.txt"

printf '%s\n' 'fixed match-only output characterization passed'
