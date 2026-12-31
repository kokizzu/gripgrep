#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
    printf '%s\n' 'usage: test_search_chunk_boundary.sh GG_BINARY' >&2
    exit 2
fi

binary="$1"
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-search-chunk-boundary.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

# The second match starts on the last line of the first match.
span="$TASK_TMP/span.txt"
printf ' aa\nbb aa\nbb\ngap\ngap\naa\nbb' > "$span"
for mode in -v -vn -vc --column; do
    for pattern in $'aa\nbb' 'aa\nbb'; do
        args=(-a -U "$mode")
        if [[ "$pattern" == *$'\n'* ]]; then args+=(-F); fi
        rg "${args[@]}" -- "$pattern" "$span" > "$TASK_TMP/rg-span.out"
        "$binary" "${args[@]}" -- "$pattern" "$span" > "$TASK_TMP/gg-span.out"
        diff -u "$TASK_TMP/rg-span.out" "$TASK_TMP/gg-span.out"
    done
done

# Resuming at the next record must still find a new spanning match there.
printf 'aa\nbb aa\nbb\naa\nbb\nkeep' > "$span"
rg -a -U -F -vn -C1 -- $'aa\nbb' "$span" > "$TASK_TMP/rg-span.out"
"$binary" -a -U -F -vn -C1 -- $'aa\nbb' "$span" > "$TASK_TMP/gg-span.out"
cmp "$TASK_TMP/rg-span.out" "$TASK_TMP/gg-span.out"

for pattern in 'aa\nbb' 'aa'; do
    rg -a -U -v -m1 -- "$pattern" "$span" > "$TASK_TMP/rg-span.out"
    "$binary" -a -U -v -m1 -- "$pattern" "$span" > "$TASK_TMP/gg-span.out"
    diff -u "$TASK_TMP/rg-span.out" "$TASK_TMP/gg-span.out"
done

# Dense fixed counts must skip subsequent hits on the same record,
# even when the last hit sits directly before the record separator.
awk 'BEGIN {for(i=0;i<12500;i++) printf "needle needle\nneedlex\nneedle\nmiss\n"; printf "needle"}' > "$TASK_TMP/count-lf"
for sep in lf nul; do
    flags=()
    input="$TASK_TMP/count-lf"
    if [[ $sep == nul ]]; then
        tr '\n' '\000' < "$input" > "$TASK_TMP/count-nul"
        input="$TASK_TMP/count-nul"
        flags=(--null-data)
    fi
    rg -Fc "${flags[@]}" needle "$input" > "$TASK_TMP/rg-count.out"
    "$binary" -Fc "${flags[@]}" needle "$input" > "$TASK_TMP/gg-count.out"
    cmp "$TASK_TMP/rg-count.out" "$TASK_TMP/gg-count.out"
done

# Preserve context when a verified fixed hit ends at LF or has a suffix.
printf 'a\nb\nc needle\nd\nNEEDLE\ngap\nneedle!\nneedle' > "$TASK_TMP/fixed-context"
rg -i -F -n -C1 needle "$TASK_TMP/fixed-context" > "$TASK_TMP/rg-context.out"
"$binary" -i -F -n -C1 needle "$TASK_TMP/fixed-context" > "$TASK_TMP/gg-context.out"
cmp "$TASK_TMP/rg-context.out" "$TASK_TMP/gg-context.out"

# Empty fixed alternatives can fail the word boundary at a position
# where the next literal succeeds. Preserve rg's empty output records.
printf '\nx\n' > "$TASK_TMP/empty-first"
printf 'x\n\n' > "$TASK_TMP/empty-last"
for order in first last; do
    for source in args file; do
        args=(-e '' -e x)
        if [[ $order == last ]]; then args=(-e x -e ''); fi
        if [[ $source == file ]]; then args=(-f "$TASK_TMP/empty-$order"); fi
        for line in x 'x x' ' x ' xx '' '!' 'é'; do
            printf '%s\n' "$line" > "$TASK_TMP/word-input"
            for mode in -wo -w -o; do
                rg_status=0
                gg_status=0
                rg -F "$mode" "${args[@]}" "$TASK_TMP/word-input" > "$TASK_TMP/rg-word" || rg_status=$?
                "$binary" -F "$mode" "${args[@]}" "$TASK_TMP/word-input" > "$TASK_TMP/gg-word" || gg_status=$?
                if (( rg_status > 1 || gg_status != rg_status )) || ! cmp "$TASK_TMP/rg-word" "$TASK_TMP/gg-word"; then
                    printf 'Empty %s via %s %s input <%s>: rg=%d gg=%d\n' "$order" "$source" "$mode" "$line" "$rg_status" "$gg_status" >&2
                    exit 1
                fi
            done
        done
    done
done

# A punctuation alternative must stay behind the empty branch. A Unicode
# word can still match at the same position as a rejected empty branch.
printf '!\né\nx\n' > "$TASK_TMP/word-input"
printf '\n!\né\nx\n' > "$TASK_TMP/mixed-words"
for source in args file; do
    args=(-e '' -e '!' -e 'é' -e x)
    if [[ $source == file ]]; then args=(-f "$TASK_TMP/mixed-words"); fi
    rg -F -w -o "${args[@]}" "$TASK_TMP/word-input" > "$TASK_TMP/rg-word"
    "$binary" -F -w -o "${args[@]}" "$TASK_TMP/word-input" > "$TASK_TMP/gg-word"
    cmp "$TASK_TMP/rg-word" "$TASK_TMP/gg-word"
done

# Rejecting a nonempty alternative must skip the whole UTF-8 character.
printf 'éy\n' > "$TASK_TMP/word-input"
for source in args file; do
    args=(-e '' -e '!' -e 'é' -e x)
    if [[ $source == file ]]; then args=(-f "$TASK_TMP/mixed-words"); fi
    status=0
    "$binary" -F -wo "${args[@]}" "$TASK_TMP/word-input" > "$TASK_TMP/gg-word" || status=$?
    [[ $status == 1 && ! -s $TASK_TMP/gg-word ]] || { printf 'Unexpected UTF-8 retry via %s\n' "$source" >&2; exit 1; }
done

# A rejected branch must not hide a valid word at the same offset.
check_word_alternatives() {
    local name=$1 line=$2
    shift 2
    local pattern source mode status
    local -a args=()
    printf '%s\n' "$line" > "$TASK_TMP/word-input"
    printf '%s\n' "$@" > "$TASK_TMP/word-patterns"
    for pattern in "$@"; do args+=(-e "$pattern"); done
    for source in args file; do
        if [[ $source == file ]]; then args=(-f "$TASK_TMP/word-patterns"); fi
        for mode in -w -wo -o; do
            rg -F "$mode" "${args[@]}" "$TASK_TMP/word-input" > "$TASK_TMP/rg-word"
            if [[ $mode != -o ]]; then cmp "$TASK_TMP/word-input" "$TASK_TMP/rg-word"; fi
            status=0
            "$binary" -F "$mode" "${args[@]}" "$TASK_TMP/word-input" > "$TASK_TMP/gg-word" 2> "$TASK_TMP/gg-error" || status=$?
            if [[ -s $TASK_TMP/gg-error ]]; then cat "$TASK_TMP/gg-error" >&2; exit 1; fi
            if (( status == 0 )); then
                cmp "$TASK_TMP/rg-word" "$TASK_TMP/gg-word"
            else
                printf 'Unexpected status %d for %s via %s %s\n' "$status" "$name" "$source" "$mode" >&2
                exit 1
            fi
        done
    done
}
check_word_alternatives short-first xy '' x xy
check_word_alternatives long-first xy '' xy x
check_word_alternatives punctuation-first x '!' '' x
check_word_alternatives empty-first x '' '!' x
check_word_alternatives nonempty xy x xy
check_word_alternatives unicode éy '' é éy

# Each worker must receive the same literal alternatives as the caller.
printf 'xy\n' > "$TASK_TMP/word-worker"
printf '1\n1\n1\n1\n' > "$TASK_TMP/expected-workers"
"$binary" -j2 -I -F -wc -e '' -e x -e xy \
    "$TASK_TMP/word-worker" "$TASK_TMP/word-worker" "$TASK_TMP/word-worker" "$TASK_TMP/word-worker" \
    > "$TASK_TMP/word-workers"
cmp "$TASK_TMP/expected-workers" "$TASK_TMP/word-workers"

# Trimming the displayed text must preserve source columns in both printers.
columns="$TASK_TMP/trim-columns.txt"
printf '  needle\r\nx\r\n\tneedle\r\n  prefix needle' > "$columns"
for mode in -F --no-fixed-strings; do
    for sep in --no-heading --field-match-separator=::; do
        args=("$mode" "$sep" --trim --column -H needle "$columns")
        rg "${args[@]}" > "$TASK_TMP/rg-columns.out"
        "$binary" "${args[@]}" > "$TASK_TMP/gg-columns.out"
        diff -u "$TASK_TMP/rg-columns.out" "$TASK_TMP/gg-columns.out"
    done
done

# Group zero must use the original match, even when input contains the
# same byte sequence as the internal padding used for line anchors.
anchors="$TASK_TMP/anchors.txt"
printf 'needle\nneedle\002\001\001\001\001\001\001\001\n\002\001\001\001\001\001\001\001needle\n' > "$anchors"
for pattern in '^(needle)' '(needle)$' '^(needle)$' '(needle)' '^(.+)$'; do
    for replacement in '$0' 'x${0}z' '$1:$0' '$$'; do
        rg -r "$replacement" -- "$pattern" "$anchors" > "$TASK_TMP/rg-anchors.out"
        "$binary" -r "$replacement" -- "$pattern" "$anchors" > "$TASK_TMP/gg-anchors.out"
        cmp "$TASK_TMP/rg-anchors.out" "$TASK_TMP/gg-anchors.out"
    done
done

for pattern in '^(needle)' '(needle)$' '^(needle)$' '^(.+)$'; do
    rg -U -r '$1:$0' -- "$pattern" "$anchors" > "$TASK_TMP/rg-anchors.out"
    "$binary" -U -r '$1:$0' -- "$pattern" "$anchors" > "$TASK_TMP/gg-anchors.out"
    cmp "$TASK_TMP/rg-anchors.out" "$TASK_TMP/gg-anchors.out"
done

# Explicit fixed patterns must stay literal, including leading dashes
# and regex punctuation. Keep multiple patterns and files distinct.
literal="$TASK_TMP/explicit.txt"
printf 'a.b\naxb\n-a.b\nother\n%*sa.b\nfinal a.b' 524268 '' > "$literal"
printf 'a.b\nother\n' > "$TASK_TMP/patterns"
printf 'a.b\r\n' > "$TASK_TMP/single"
printf 'a.b' > "$TASK_TMP/unterminated"
for form in separate attached long multiple file single unterminated; do
    case "$form" in
        separate) args=(-e a.b) ;;
        attached) args=(-e-a.b) ;;
        long) args=(--regexp=a.b) ;;
        multiple) args=(-e a.b -e other) ;;
        file) args=(-f "$TASK_TMP/patterns") ;;
        single) args=(-f "$TASK_TMP/single") ;;
        unterminated) args=(--file="$TASK_TMP/unterminated") ;;
    esac
    for flags in -F -Fb -Fc context; do
        mode=("$flags")
        if [[ "$flags" == context ]]; then mode=(-F -n -C 1); fi
        rg "${mode[@]}" "${args[@]}" -- "$literal" > "$TASK_TMP/rg.out"
        "$binary" "${mode[@]}" "${args[@]}" -- "$literal" > "$TASK_TMP/gg.out"
        cmp "$TASK_TMP/rg.out" "$TASK_TMP/gg.out"
    done
done

# Reading the pattern from stdin must leave the named input searchable.
rg -F -f - -- "$literal" < "$TASK_TMP/single" > "$TASK_TMP/rg.out"
"$binary" -F -f - -- "$literal" < "$TASK_TMP/single" > "$TASK_TMP/gg.out"
cmp "$TASK_TMP/rg.out" "$TASK_TMP/gg.out"

for engine in fixed regex; do
    mode=()
    boundary=1048576
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
        boundary=524288
    fi
    fixture="$TASK_TMP/cross-boundary-$engine.txt"
    # The pattern starts three bytes before the selected reader boundary, so
    # both the literal and its newline are split across process_chunk calls.
    printf 'before\n' > "$fixture"
    printf '%*s' "$((boundary - 10))" '' >> "$fixture"
    printf 'needle\nafter\n' >> "$fixture"
    common=(--no-heading --line-number --before-context=1 --after-context=1 --max-columns 20)

    if rg "${common[@]}" "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/rg.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" "${common[@]}" "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/gg.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$rg_status" -ne "$gg_status" ]]; then
        printf 'chunk-boundary %s status mismatch: rg=%s gg=%s\n' "$engine" "$rg_status" "$gg_status" >&2
        exit 1
    fi
    if ! diff -u "$TASK_TMP/rg.out" "$TASK_TMP/gg.out"; then
        printf 'chunk-boundary %s output mismatch\n' "$engine" >&2
        exit 1
    fi
    "$binary" --line-buffered "${common[@]}" "${mode[@]}" -- needle "$fixture" \
        > "$TASK_TMP/gg-context-buffered.out"
    diff -u "$TASK_TMP/gg-context-buffered.out" "$TASK_TMP/gg.out"

    # mmap must keep the same chunk fast path without changing output at the
    # reader boundary.
    rg --mmap "${common[@]}" "${mode[@]}" -- needle "$fixture" \
        > "$TASK_TMP/rg-mmap-context.out"
    "$binary" --mmap "${common[@]}" "${mode[@]}" -- needle "$fixture" \
        > "$TASK_TMP/gg-mmap-context.out"
    diff -u "$TASK_TMP/rg-mmap-context.out" "$TASK_TMP/gg-mmap-context.out"

    # Line buffering disables the parallel/fast output path, giving us a
    # reference for the plain-search chunk path added to the benchmark.
    fast_common=(--no-heading --line-number)
    "$binary" "${fast_common[@]}" "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/gg-fast.out"
    "$binary" --line-buffered "${fast_common[@]}" "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/gg-buffered.out"
    rg "${fast_common[@]}" "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/rg-fast.out"
    diff -u "$TASK_TMP/rg-fast.out" "$TASK_TMP/gg-fast.out"
    diff -u "$TASK_TMP/gg-buffered.out" "$TASK_TMP/gg-fast.out"

    # Count-only must preserve the same per-file total when a candidate or
    # matching record straddles the reader boundary, with both buffered and
    # line-buffered search paths.
    rg --no-heading --count "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/rg-count.out"
    "$binary" --no-heading --count "${mode[@]}" -- needle "$fixture" \
        > "$TASK_TMP/gg-count.out"
    "$binary" --line-buffered --no-heading --count "${mode[@]}" -- needle "$fixture" \
        > "$TASK_TMP/gg-count-buffered.out"
    diff -u "$TASK_TMP/rg-count.out" "$TASK_TMP/gg-count.out"
    diff -u "$TASK_TMP/gg-count-buffered.out" "$TASK_TMP/gg-count.out"
done

# Plain output must preserve CRLF records and match ripgrep's terminator for
# a final unterminated record. NUL data keeps its distinct record terminator.
crlf_records="$TASK_TMP/plain-records-crlf.txt"
printf 'needle\r\nskip\r\nneedle' > "$crlf_records"
rg --no-heading --no-filename --crlf -F -- needle "$crlf_records" \
    > "$TASK_TMP/rg-crlf-records.out"
"$binary" --no-heading --no-filename --crlf -F -- needle "$crlf_records" \
    > "$TASK_TMP/gg-crlf-records.out"
diff -u "$TASK_TMP/rg-crlf-records.out" "$TASK_TMP/gg-crlf-records.out"

# Split the first literal across 512 KiB and the next CRLF across 1 MiB.
printf 'skip\r\n%*sneedle\r\n%*sNEEDLE\r\nneedle needle\r\nneedle' 524279 '' 524276 '' > "$crlf_records"
for reader in --no-mmap --mmap; do
    for flags in -F -Fib -Fb -Fnb -Fc -FicH -FicH0 --count-matches; do
        rg "$reader" --crlf "$flags" -- needle "$crlf_records" > "$TASK_TMP/rg-crlf-records.out"
        "$binary" "$reader" --crlf "$flags" -- needle "$crlf_records" > "$TASK_TMP/gg-crlf-records.out"
        cmp "$TASK_TMP/rg-crlf-records.out" "$TASK_TMP/gg-crlf-records.out"
    done
done

nul_records="$TASK_TMP/plain-records-nul.txt"
printf 'needle\000skip\000needle' > "$nul_records"
rg --no-heading --no-filename --null-data -F -- needle "$nul_records" \
    > "$TASK_TMP/rg-nul-records.out"
"$binary" --no-heading --no-filename --null-data -F -- needle "$nul_records" \
    > "$TASK_TMP/gg-nul-records.out"
if ! cmp -s "$TASK_TMP/rg-nul-records.out" "$TASK_TMP/gg-nul-records.out"; then
    printf 'plain NUL-record output mismatch\n' >&2
    exit 1
fi

# The first hit crosses 1 MiB. LF belongs to the record and an embedded
# NUL between literal fragments must prevent a cross-record hit.
printf 'skip\000%*sneedle\nline\000nee\000dle\000\000NEEDLE\000needle needle' 1048568 '' > "$nul_records"
for reader in --no-mmap --mmap; do
    for flags in -F -Fib -Fc -Fnb -FicH -FicH0 --count-matches; do
        rg "$reader" --null-data "$flags" -- needle "$nul_records" > "$TASK_TMP/rg-nul-records.out"
        "$binary" "$reader" --null-data "$flags" -- needle "$nul_records" > "$TASK_TMP/gg-nul-records.out"
        cmp "$TASK_TMP/rg-nul-records.out" "$TASK_TMP/gg-nul-records.out"
    done
done

# Check record offsets before, across and after a split literal, including
# a false prefix, multiple hits on one line and an unterminated final hit.
offset_fixture="$TASK_TMP/offset.txt"
printf 'needle\n%*sneedle\nneedlX\n  needle needle\nNeEdLe\nneedle' 524278 '' > "$offset_fixture"
for reader in --no-mmap --mmap; do
    for flags in -Fb -Fib -Fnb; do
        rg "$reader" "$flags" -- needle "$offset_fixture" > "$TASK_TMP/rg.out"
        "$binary" "$reader" "$flags" -- needle "$offset_fixture" > "$TASK_TMP/gg.out"
        cmp "$TASK_TMP/rg.out" "$TASK_TMP/gg.out"
    done
done

# mmap chunk scanning must still find a NUL after its initial 64 KiB probe and
# across a reader chunk boundary, preserving fixed, regex, and context output.
mmap_binary_fixture="$TASK_TMP/mmap-binary-late-nul.txt"
awk 'BEGIN { for (i = 0; i < 150000; i++) print "no-match"; printf "needle-before\0needle-after\n"; }' \
    > "$mmap_binary_fixture"
for engine in fixed regex; do
    mode=()
    if [[ "$engine" == fixed ]]; then mode=(-F); fi
    if rg --mmap --no-heading "${mode[@]}" -- needle "$mmap_binary_fixture" \
        > "$TASK_TMP/rg-mmap-binary.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" --mmap --no-heading "${mode[@]}" -- needle "$mmap_binary_fixture" \
        > "$TASK_TMP/gg-mmap-binary.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$gg_status" -eq "$rg_status" ]] || {
        printf 'mmap late-NUL %s status mismatch: rg=%s gg=%s\n' \
            "$engine" "$rg_status" "$gg_status" >&2
        exit 1
    }
    if ! diff -u "$TASK_TMP/rg-mmap-binary.out" "$TASK_TMP/gg-mmap-binary.out"; then
        printf 'mmap late-NUL %s output mismatch\n' "$engine" >&2
        exit 1
    fi

    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    fi
    if rg --mmap --no-heading --before-context=1 --after-context=1 "${mode[@]}" \
        -- needle "$mmap_binary_fixture" > "$TASK_TMP/rg-mmap-binary-context.out"; then
        rg_context_status=0
    else
        rg_context_status=$?
    fi
    if "$binary" --mmap --no-heading --before-context=1 --after-context=1 \
        "${mode[@]}" -- needle "$mmap_binary_fixture" > "$TASK_TMP/gg-mmap-binary-context.out"; then
        gg_context_status=0
    else
        gg_context_status=$?
    fi
    [[ "$gg_context_status" -eq "$rg_context_status" ]] || {
        printf 'mmap late-NUL %s context status mismatch: rg=%s gg=%s\n' \
            "$engine" "$rg_context_status" "$gg_context_status" >&2
        exit 1
    }
    if ! diff -u "$TASK_TMP/rg-mmap-binary-context.out" "$TASK_TMP/gg-mmap-binary-context.out"; then
        printf 'mmap late-NUL %s context output mismatch\n' "$engine" >&2
        exit 1
    fi
done

# A NUL-bearing after-context line must stop mmap output before printing that
# line or a later match. Repeated false pair candidates exercise overflow.
mmap_context_nul_fixture="$TASK_TMP/mmap-context-nul.txt"
awk 'BEGIN {
    for (i = 0; i < 40000; i++) print "dldldl"
    print "needle-before"
    printf "binary\000context\n"
    print "needle-after"
}' > "$mmap_context_nul_fixture"
if rg --mmap --no-heading --before-context=1 --after-context=1 -F -- needle \
    "$mmap_context_nul_fixture" > "$TASK_TMP/rg-mmap-context-nul.out"; then
    rg_mmap_context_nul_status=0
else
    rg_mmap_context_nul_status=$?
fi
if "$binary" --mmap --no-heading --before-context=1 --after-context=1 -F -- needle \
    "$mmap_context_nul_fixture" > "$TASK_TMP/gg-mmap-context-nul.out"; then
    gg_mmap_context_nul_status=0
else
    gg_mmap_context_nul_status=$?
fi
[[ "$gg_mmap_context_nul_status" -eq "$rg_mmap_context_nul_status" ]] || {
    printf 'mmap context NUL status mismatch: rg=%s gg=%s\n' \
        "$rg_mmap_context_nul_status" "$gg_mmap_context_nul_status" >&2
    exit 1
}
if ! diff -a -u "$TASK_TMP/rg-mmap-context-nul.out" "$TASK_TMP/gg-mmap-context-nul.out"; then
    printf 'mmap context NUL output mismatch\n' >&2
    exit 1
fi

# Several no-match regex chunks can be skipped only if the line and byte
# counters remain exact when a match appears after them. The reader boundary
# also splits a no-match line so the next chunk starts with pending line data.
regex_no_match_prefix="$TASK_TMP/regex-no-match-prefix.txt"
awk 'BEGIN { for (i = 0; i < 400000; i++) print "no-match"; print "needle"; }' \
    > "$regex_no_match_prefix"
rg --no-heading --no-filename --line-number --byte-offset -- needle \
    "$regex_no_match_prefix" > "$TASK_TMP/rg-regex-no-match-prefix.out"
"$binary" --no-heading --no-filename --line-number --byte-offset -- needle \
    "$regex_no_match_prefix" > "$TASK_TMP/gg-regex-no-match-prefix.out"
diff -u "$TASK_TMP/rg-regex-no-match-prefix.out" "$TASK_TMP/gg-regex-no-match-prefix.out"

# Large regex chunks must keep Goose's byte-set scan exact for literal unions
# and range sets across vector tails.
runtime_scan_fixture="$TASK_TMP/regex-runtime-scan.txt"
awk 'BEGIN {
    for (i = 0; i < 10000; i++) print "0123456789-abcdefghijklmnopqrstuvwxyz-0123456789-abcdefghijklmnop"
    print "aneedle"
    print "target-42"
}' > "$runtime_scan_fixture"
for pattern in 'needle|target-[0-9]{2}' '[a-z]needle' '[a-z]needle|target-[0-9]{2}'; do
    rg --no-heading --no-filename --line-number -- "$pattern" \
        "$runtime_scan_fixture" > "$TASK_TMP/rg-runtime-scan.out"
    "$binary" --no-heading --no-filename --line-number -- "$pattern" \
        "$runtime_scan_fixture" > "$TASK_TMP/gg-runtime-scan.out"
    diff -u "$TASK_TMP/rg-runtime-scan.out" "$TASK_TMP/gg-runtime-scan.out"
done

# Repeated near misses select the end-aligned filter. Enough false pairs
# exhaust its budget before the final matching line.
tail_fixture="$TASK_TMP/regex-tail.txt"
awk 'BEGIN {
    for (i = 0; i < 6000; i++) print "target-4x target-xx planet-4x planet-xx"
    print "needle target-42 pebble planet-17"
    print "eeeeeeeeeeeeeeeeeeeeeeeneedlepebble"
    printf "target-99 planet-00"
}' > "$tail_fixture"
for pattern in 'needle|target-[0-9]{2}' 'pebble|planet-[0-9]{2}' \
    'needle|target-[[:digit:]]{2}' 'pebble|planet-[[:digit:]]{2}' \
    'needle|target-[[:digit:]][[:digit:]]' 'pebble|planet-[[:digit:]][[:digit:]]' \
    'needle|target-[0-9][0-9]' 'pebble|planet-[0-9][0-9]'; do
    for mode in --no-heading --count --byte-offset -nb; do
        rg "$mode" -- "$pattern" "$tail_fixture" > "$TASK_TMP/rg-tail.out"
        "$binary" "$mode" -- "$pattern" "$tail_fixture" > "$TASK_TMP/gg-tail.out"
        diff -u "$TASK_TMP/rg-tail.out" "$TASK_TMP/gg-tail.out"
    done
done

# The only common aligned byte is 16 bytes before the last byte.
# Check the eighth false pair and a numeric match split across chunks.
wide_prefix=ZZaaaaaaaaaaaaa
wide_literal=Zbbbbbbbbbbbbbbbe
for pairs in 7 8; do
    printf '%s4x\n%s4x\n%s\n' "$wide_prefix" "$wide_prefix" "$wide_literal" > "$TASK_TMP/wide"
    awk -v pairs="$pairs" 'BEGIN {
        for (i = 0; i < pairs; i++) print "Z---------------0"
    }' >> "$TASK_TMP/wide"
    printf '%*s%s42\n%s\n' "$((1048568 - $(wc -c < "$TASK_TMP/wide")))" '' \
        "$wide_prefix" "$wide_literal" >> "$TASK_TMP/wide"
    for mode in --count --no-heading --byte-offset; do
        rg "$mode" "$wide_literal|${wide_prefix}[0-9][0-9]" "$TASK_TMP/wide" > "$TASK_TMP/rg-wide"
        "$binary" "$mode" "$wide_literal|${wide_prefix}[0-9][0-9]" "$TASK_TMP/wide" > "$TASK_TMP/gg-wide"
        cmp "$TASK_TMP/rg-wide" "$TASK_TMP/gg-wide"
    done
done

# A header hides the recurring prefix. Exercise both a productive
# midpoint sample and one followed by many false endings.
for body in target-4x eeeeeeeeee; do
    awk -v body="$body" 'BEGIN {
        for (i = 0; i < 4096; i++) {
            text = (i < 64 ? "header" : body)
            if (i == 2048 || i == 2049) text = "target-4x"
            if (i == 128) text = "needle"
            if (i == 4000) text = "target-42"
            printf "%-63s\n", text
        }
    }' > "$TASK_TMP/header"
    for mode in --count --no-heading --byte-offset; do
        rg "$mode" 'needle|target-[0-9][0-9]' "$TASK_TMP/header" > "$TASK_TMP/rg-header"
        "$binary" "$mode" 'needle|target-[0-9][0-9]' "$TASK_TMP/header" > "$TASK_TMP/gg-header"
        cmp "$TASK_TMP/rg-header" "$TASK_TMP/gg-header"
    done
done

# The eighth false ending lands inside the literal or on the first
# digit of the longest branch. Keep the whole line and its byte offset.
for suffix in 'e--needle' 'tareet-42'; do
    printf 'tareet-xx tareet-xx\nneedle\ne---0 e---0 e---0 e---0 e---0 e---0 e---0 %s\n' \
        "$suffix" > "$TASK_TMP/overlap"
    for mode in --count --no-heading --byte-offset; do
        rg "$mode" 'needle|tareet-[0-9][0-9]' "$TASK_TMP/overlap" > "$TASK_TMP/rg-overlap"
        "$binary" "$mode" 'needle|tareet-[0-9][0-9]' "$TASK_TMP/overlap" > "$TASK_TMP/gg-overlap"
        cmp "$TASK_TMP/rg-overlap" "$TASK_TMP/gg-overlap"
    done
done

# Straddle the false-pair limits before both literal and numeric matches.
for pairs in 7 8 9 31 32 33; do
    awk -v pairs="$pairs" 'BEGIN {
        print "target-4x\ntarget-4x"
        for (i = 0; i < pairs; i++) print "e---0"
        for (i = 0; i < 4096; i++) printf "%-63s\n", (i % 4 ? "target-4x" : "needle")
        printf "target-42"
    }' > "$TASK_TMP/burst"
    for mode in --count --no-heading; do
        rg "$mode" 'needle|target-[0-9][0-9]' "$TASK_TMP/burst" > "$TASK_TMP/rg-burst"
        "$binary" "$mode" 'needle|target-[0-9][0-9]' "$TASK_TMP/burst" > "$TASK_TMP/gg-burst"
        cmp "$TASK_TMP/rg-burst" "$TASK_TMP/gg-burst"
    done
done

# Change strategy across a 1 MiB boundary with a split numeric match.
offset_tail="$TASK_TMP/offset-tail.txt"
printf 'target-xx\ntarget-4x\n%*starget-42\nneedle\ntarget-01' 1048550 '' > "$offset_tail"
for reader in --mmap --no-mmap; do
    # Check two explicit literals when the second match spans a chunk boundary.
    for mode in --no-heading --count -nb -C1; do
        rg "$reader" "$mode" -F -e needle -e target-42 "$offset_tail" > "$TASK_TMP/rg-pair.out"
        "$binary" "$reader" "$mode" -F -e needle -e target-42 "$offset_tail" > "$TASK_TMP/gg-pair.out"
        cmp "$TASK_TMP/rg-pair.out" "$TASK_TMP/gg-pair.out"
    done
    for pattern in 'needle|target-[0-9]{2}' 'needle|target-[0-9][0-9]' \
        'needle|target-[[:digit:]]{2}' 'needle|target-[[:digit:]][[:digit:]]'; do
        rg "$reader" -b -- "$pattern" "$offset_tail" > "$TASK_TMP/rg-tail.out"
        "$binary" "$reader" -b -- "$pattern" "$offset_tail" > "$TASK_TMP/gg-tail.out"
        cmp "$TASK_TMP/rg-tail.out" "$TASK_TMP/gg-tail.out"
    done
done

# Fixed pair scanning must verify the whole literal when its first and last
# bytes match at the right gap but the bytes between them differ.
pair_gap_fixture="$TASK_TMP/fixed-pair-gap.txt"
printf '%s\n' \
    'n----e' \
    'line text has nearby n and e bytes' \
    'n----e needle n....e' \
    'needle needle' \
    'n----e' > "$pair_gap_fixture"
rg --no-heading -F -- needle "$pair_gap_fixture" > "$TASK_TMP/rg-pair-gap.out"
"$binary" --no-heading -F -- needle "$pair_gap_fixture" > "$TASK_TMP/gg-pair-gap.out"
"$binary" --line-buffered --no-heading -F -- needle "$pair_gap_fixture" \
    > "$TASK_TMP/gg-pair-gap-buffered.out"
diff -u "$TASK_TMP/rg-pair-gap.out" "$TASK_TMP/gg-pair-gap.out"
diff -u "$TASK_TMP/gg-pair-gap-buffered.out" "$TASK_TMP/gg-pair-gap.out"

# The fused binary/pair scan returns the rare pair's byte offset, which must
# still be checked against the full fixed literal before selecting a line.
false_pair_fixture="$TASK_TMP/fixed-false-pair-long-line.txt"
awk 'BEGIN {
    for (i = 0; i < 160; i++) {
        if (i == 40) printf "d"
        else if (i == 41) printf "l"
        else printf "x"
    }
    printf "\n"
}' > "$false_pair_fixture"
if rg --no-heading -F -- needle "$false_pair_fixture" > "$TASK_TMP/rg-false-pair.out"; then
    rg_false_pair_status=0
else
    rg_false_pair_status=$?
fi
if "$binary" --no-heading -F -- needle "$false_pair_fixture" > "$TASK_TMP/gg-false-pair.out"; then
    gg_false_pair_status=0
else
    gg_false_pair_status=$?
fi
[[ "$gg_false_pair_status" -eq "$rg_false_pair_status" ]] || {
    printf 'fixed false-pair status mismatch: rg=%s gg=%s\n' \
        "$rg_false_pair_status" "$gg_false_pair_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-false-pair.out" "$TASK_TMP/gg-false-pair.out"

if rg --no-heading -F -C 1 -- needle "$false_pair_fixture" > "$TASK_TMP/rg-false-pair-context.out"; then
    rg_false_pair_context_status=0
else
    rg_false_pair_context_status=$?
fi
if "$binary" --no-heading -F -C 1 -- needle "$false_pair_fixture" \
    > "$TASK_TMP/gg-false-pair-context.out"; then
    gg_false_pair_context_status=0
else
    gg_false_pair_context_status=$?
fi
[[ "$gg_false_pair_context_status" -eq "$rg_false_pair_context_status" ]] || {
    printf 'fixed false-pair context status mismatch: rg=%s gg=%s\n' \
        "$rg_false_pair_context_status" "$gg_false_pair_context_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-false-pair-context.out" "$TASK_TMP/gg-false-pair-context.out"

# A false rare pair before the first literal can map to a negative candidate
# start. It must not be mistaken for the no-candidate sentinel or hide the
# later real match on the same line.
early_false_pair_fixture="$TASK_TMP/fixed-early-false-pair.txt"
printf 'xxdlneedle' > "$early_false_pair_fixture"
printf '%140s\n' '' >> "$early_false_pair_fixture"
if rg --no-heading -F -- needle "$early_false_pair_fixture" > "$TASK_TMP/rg-early-false-pair.out"; then
    rg_early_pair_status=0
else
    rg_early_pair_status=$?
fi
if "$binary" --no-heading -F -- needle "$early_false_pair_fixture" \
    > "$TASK_TMP/gg-early-false-pair.out"; then
    gg_early_pair_status=0
else
    gg_early_pair_status=$?
fi
[[ "$gg_early_pair_status" -eq "$rg_early_pair_status" ]] || {
    printf 'fixed early false-pair status mismatch: rg=%s gg=%s\n' \
        "$rg_early_pair_status" "$gg_early_pair_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-early-false-pair.out" "$TASK_TMP/gg-early-false-pair.out"
if rg --no-heading -F -C 1 -- needle "$early_false_pair_fixture" \
    > "$TASK_TMP/rg-early-false-pair-context.out"; then
    rg_early_pair_context_status=0
else
    rg_early_pair_context_status=$?
fi
if "$binary" --no-heading -F -C 1 -- needle "$early_false_pair_fixture" \
    > "$TASK_TMP/gg-early-false-pair-context.out"; then
    gg_early_pair_context_status=0
else
    gg_early_pair_context_status=$?
fi
[[ "$gg_early_pair_context_status" -eq "$rg_early_pair_context_status" ]] || {
    printf 'fixed early false-pair context status mismatch: rg=%s gg=%s\n' \
        "$rg_early_pair_context_status" "$gg_early_pair_context_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-early-false-pair-context.out" \
    "$TASK_TMP/gg-early-false-pair-context.out"

# Exceed the fixed rare-pair offset buffer and verify that the overflow path
# falls back without losing or duplicating any matching lines.
overflow_fixture="$TASK_TMP/fixed-pair-candidate-overflow.txt"
awk 'BEGIN { for (i = 0; i < 40000; i++) print "needle" }' > "$overflow_fixture"
rg --no-heading -F -- needle "$overflow_fixture" > "$TASK_TMP/rg-overflow.out"
"$binary" --no-heading -F -- needle "$overflow_fixture" > "$TASK_TMP/gg-overflow.out"
diff -u "$TASK_TMP/rg-overflow.out" "$TASK_TMP/gg-overflow.out"
rg --no-heading --count --no-filename -F -- needle "$overflow_fixture" \
    > "$TASK_TMP/rg-overflow-count.out"
"$binary" --no-heading --count --no-filename -F -- needle "$overflow_fixture" \
    > "$TASK_TMP/gg-overflow-count.out"
diff -u "$TASK_TMP/rg-overflow-count.out" "$TASK_TMP/gg-overflow-count.out"

# Many false d/l pairs overflow the primary candidate buffer before a real
# match. The fallback must retain that final match and its success status.
false_prefix_overflow_fixture="$TASK_TMP/fixed-pair-false-prefix-overflow.txt"
awk 'BEGIN { for (i = 0; i < 40000; i++) print "dldldl"; print "needle" }' \
    > "$false_prefix_overflow_fixture"
if rg --no-heading -F -- needle "$false_prefix_overflow_fixture" \
    > "$TASK_TMP/rg-false-prefix-overflow.out"; then
    rg_false_prefix_overflow_status=0
else
    rg_false_prefix_overflow_status=$?
fi
if "$binary" --no-heading -F -- needle "$false_prefix_overflow_fixture" \
    > "$TASK_TMP/gg-false-prefix-overflow.out"; then
    gg_false_prefix_overflow_status=0
else
    gg_false_prefix_overflow_status=$?
fi
[[ "$gg_false_prefix_overflow_status" -eq "$rg_false_prefix_overflow_status" ]] || {
    printf 'fixed false-prefix overflow status mismatch: rg=%s gg=%s\n' \
        "$rg_false_prefix_overflow_status" "$gg_false_prefix_overflow_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-false-prefix-overflow.out" \
    "$TASK_TMP/gg-false-prefix-overflow.out"
[[ "$(wc -l < "$TASK_TMP/gg-false-prefix-overflow.out")" -eq 1 ]] || {
    printf '%s\n' 'fixed false-prefix overflow lost or duplicated the final match' >&2
    exit 1
}

# Both the primary d/l pair and the legacy n/e fallback collide here; the
# sample-aware selector must choose a rarer pattern pair and retain the hit.
mixed_false_prefix_fixture="$TASK_TMP/fixed-pair-mixed-false-prefix-overflow.txt"
awk 'BEGIN { for (i = 0; i < 40000; i++) print "dldldlne"; print "needle" }' \
    > "$mixed_false_prefix_fixture"
if rg --no-heading -F -- needle "$mixed_false_prefix_fixture" \
    > "$TASK_TMP/rg-mixed-false-prefix-overflow.out"; then
    rg_mixed_false_prefix_status=0
else
    rg_mixed_false_prefix_status=$?
fi
if "$binary" --no-heading -F -- needle "$mixed_false_prefix_fixture" \
    > "$TASK_TMP/gg-mixed-false-prefix-overflow.out"; then
    gg_mixed_false_prefix_status=0
else
    gg_mixed_false_prefix_status=$?
fi
[[ "$gg_mixed_false_prefix_status" -eq "$rg_mixed_false_prefix_status" ]] || {
    printf 'mixed fixed false-prefix overflow status mismatch: rg=%s gg=%s\n' \
        "$rg_mixed_false_prefix_status" "$gg_mixed_false_prefix_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-mixed-false-prefix-overflow.out" \
    "$TASK_TMP/gg-mixed-false-prefix-overflow.out"
[[ "$(wc -l < "$TASK_TMP/gg-mixed-false-prefix-overflow.out")" -eq 1 ]] || {
    printf '%s\n' 'mixed fixed false-prefix overflow lost or duplicated the final match' >&2
    exit 1
}

# Every distinct pattern-byte pair still collides, but the repeated middle
# e differs. The selector must use that extra position to discard false hits.
repeated_byte_false_prefix_fixture="$TASK_TMP/fixed-repeated-byte-false-prefix.txt"
awk 'BEGIN { for (i = 0; i < 40000; i++) print "nexdle"; print "needle" }' \
    > "$repeated_byte_false_prefix_fixture"
if rg --no-heading --no-filename --line-number --byte-offset -F -- needle \
    "$repeated_byte_false_prefix_fixture" > "$TASK_TMP/rg-repeated-byte.out"; then
    rg_repeated_byte_status=0
else
    rg_repeated_byte_status=$?
fi
if "$binary" --no-heading --no-filename --line-number --byte-offset -F -- needle \
    "$repeated_byte_false_prefix_fixture" > "$TASK_TMP/gg-repeated-byte.out"; then
    gg_repeated_byte_status=0
else
    gg_repeated_byte_status=$?
fi
[[ "$gg_repeated_byte_status" -eq "$rg_repeated_byte_status" ]] || {
    printf 'repeated-byte false-prefix status mismatch: rg=%s gg=%s\n' \
        "$rg_repeated_byte_status" "$gg_repeated_byte_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-repeated-byte.out" "$TASK_TMP/gg-repeated-byte.out"
[[ "$(wc -l < "$TASK_TMP/gg-repeated-byte.out")" -eq 1 ]] || {
    printf '%s\n' 'repeated-byte false-prefix overflow lost or duplicated the exact match' >&2
    exit 1
}
rg --no-heading --line-number --before-context=1 --after-context=1 -F -- needle \
    "$repeated_byte_false_prefix_fixture" > "$TASK_TMP/rg-repeated-byte-context.out"
"$binary" --no-heading --line-number --before-context=1 --after-context=1 -F -- needle \
    "$repeated_byte_false_prefix_fixture" > "$TASK_TMP/gg-repeated-byte-context.out"
diff -u "$TASK_TMP/rg-repeated-byte-context.out" \
    "$TASK_TMP/gg-repeated-byte-context.out"
"$binary" --line-buffered --no-heading --no-filename --line-number --byte-offset -F -- needle \
    "$repeated_byte_false_prefix_fixture" > "$TASK_TMP/gg-repeated-byte-buffered.out"
diff -u "$TASK_TMP/gg-repeated-byte.out" "$TASK_TMP/gg-repeated-byte-buffered.out"

# A later occurrence of a repeated pattern byte can form a rarer pair than
# every pair made from the first occurrence of each distinct byte.
later_pair_fixture="$TASK_TMP/fixed-later-repeated-pair.txt"
awk 'BEGIN { for (i = 0; i < 40000; i++) print "needl"; print "needle" }' \
    > "$later_pair_fixture"
if rg --no-heading --line-number --byte-offset -F -- needle "$later_pair_fixture" \
    > "$TASK_TMP/rg-later-pair.out"; then
    rg_later_pair_status=0
else
    rg_later_pair_status=$?
fi
if "$binary" --no-heading --line-number --byte-offset -F -- needle "$later_pair_fixture" \
    > "$TASK_TMP/gg-later-pair.out"; then
    gg_later_pair_status=0
else
    gg_later_pair_status=$?
fi
[[ "$gg_later_pair_status" -eq "$rg_later_pair_status" ]] || {
    printf 'fixed later-pair status mismatch: rg=%s gg=%s\n' \
        "$rg_later_pair_status" "$gg_later_pair_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-later-pair.out" "$TASK_TMP/gg-later-pair.out"
[[ "$(wc -l < "$TASK_TMP/gg-later-pair.out")" -eq 1 ]] || {
    printf '%s\n' 'fixed later-pair overflow lost or duplicated the final match' >&2
    exit 1
}

if rg --no-heading --no-filename --count -F -- needle "$later_pair_fixture" \
    > "$TASK_TMP/rg-later-pair-count.out"; then
    rg_later_pair_count_status=0
else
    rg_later_pair_count_status=$?
fi
if "$binary" --no-heading --no-filename --count -F -- needle "$later_pair_fixture" \
    > "$TASK_TMP/gg-later-pair-count.out"; then
    gg_later_pair_count_status=0
else
    gg_later_pair_count_status=$?
fi
[[ "$gg_later_pair_count_status" -eq "$rg_later_pair_count_status" ]] || {
    printf 'fixed later-pair count status mismatch: rg=%s gg=%s\n' \
        "$rg_later_pair_count_status" "$gg_later_pair_count_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-later-pair-count.out" "$TASK_TMP/gg-later-pair-count.out"
[[ "$(cat "$TASK_TMP/gg-later-pair-count.out")" == 1 ]] || {
    printf '%s\n' 'fixed later-pair count did not report one exact match' >&2
    exit 1
}

# Reuse the same terminal-byte false-prefix corpus through the fused context
# path. Skipped-line counts, byte offsets, and rendered context must match both
# ripgrep and grip/gg's line-buffered reference.
later_pair_context_args=(--no-heading --line-number --byte-offset --color=never -C 1 -F)
if rg "${later_pair_context_args[@]}" -- needle "$later_pair_fixture" \
    > "$TASK_TMP/rg-later-pair-context.out"; then
    rg_later_pair_context_status=0
else
    rg_later_pair_context_status=$?
fi
if "$binary" "${later_pair_context_args[@]}" -- needle "$later_pair_fixture" \
    > "$TASK_TMP/gg-later-pair-context.out"; then
    gg_later_pair_context_status=0
else
    gg_later_pair_context_status=$?
fi
[[ "$gg_later_pair_context_status" -eq "$rg_later_pair_context_status" ]] || {
    printf 'fixed later-pair context status mismatch: rg=%s gg=%s\n' \
        "$rg_later_pair_context_status" "$gg_later_pair_context_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-later-pair-context.out" "$TASK_TMP/gg-later-pair-context.out"
"$binary" --line-buffered "${later_pair_context_args[@]}" -- needle "$later_pair_fixture" \
    > "$TASK_TMP/gg-later-pair-context-buffered.out"
diff -u "$TASK_TMP/gg-later-pair-context-buffered.out" \
    "$TASK_TMP/gg-later-pair-context.out"
[[ "$(wc -l < "$TASK_TMP/gg-later-pair-context.out")" -eq 2 ]] || {
    printf '%s\n' 'fixed later-pair context lost skipped lines or the final match' >&2
    exit 1
}

# The fused fixed/context scanner must count skipped lines after selecting a
# sparse fallback pair across a full reader chunk, not just preserve the hit.
context_false_prefix_fixture="$TASK_TMP/fixed-context-false-prefix-overflow.txt"
awk 'BEGIN {
    for (i = 1; i <= 65000; i++) printf "row-%06d dldldlne\n", i
    print "needle"
}' > "$context_false_prefix_fixture"
context_args=(--no-heading --line-number --color=never --before-context=1 --after-context=1 -F)
if rg "${context_args[@]}" -- needle "$context_false_prefix_fixture" \
    > "$TASK_TMP/rg-context-false-prefix.out"; then
    rg_context_false_prefix_status=0
else
    rg_context_false_prefix_status=$?
fi
if "$binary" "${context_args[@]}" -- needle "$context_false_prefix_fixture" \
    > "$TASK_TMP/gg-context-false-prefix.out"; then
    gg_context_false_prefix_status=0
else
    gg_context_false_prefix_status=$?
fi
[[ "$gg_context_false_prefix_status" -eq "$rg_context_false_prefix_status" ]] || {
    printf 'fixed context false-prefix status mismatch: rg=%s gg=%s\n' \
        "$rg_context_false_prefix_status" "$gg_context_false_prefix_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-context-false-prefix.out" "$TASK_TMP/gg-context-false-prefix.out"

# Characterize after-context output with line numbers, byte offsets, trimming,
# and max-columns against ripgrep and line-buffered grip/gg output.
after_context_plain_fixture="$TASK_TMP/context-after-plain-printer.txt"
printf 'lead\nneedle\n   this context line is too long\nmiss\nneedle\n tail\n' \
    > "$after_context_plain_fixture"
after_context_plain_args=(--no-heading --no-filename --line-number --byte-offset \
    --max-columns 24 --trim --after-context=1 -F)
if rg "${after_context_plain_args[@]}" -- needle "$after_context_plain_fixture" \
    > "$TASK_TMP/rg-after-context-plain.out"; then
    rg_after_context_plain_status=0
else
    rg_after_context_plain_status=$?
fi
if "$binary" "${after_context_plain_args[@]}" -- needle "$after_context_plain_fixture" \
    > "$TASK_TMP/gg-after-context-plain.out"; then
    gg_after_context_plain_status=0
else
    gg_after_context_plain_status=$?
fi
[[ "$gg_after_context_plain_status" -eq "$rg_after_context_plain_status" ]] || {
    printf 'after-context plain status mismatch: rg=%s gg=%s\n' \
        "$rg_after_context_plain_status" "$gg_after_context_plain_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-after-context-plain.out" "$TASK_TMP/gg-after-context-plain.out"
"$binary" --line-buffered "${after_context_plain_args[@]}" -- needle \
    "$after_context_plain_fixture" > "$TASK_TMP/gg-after-context-buffered.out"
diff -u "$TASK_TMP/gg-after-context-buffered.out" "$TASK_TMP/gg-after-context-plain.out"

if rg --mmap --no-heading -F -- needle "$false_prefix_overflow_fixture" \
    > "$TASK_TMP/rg-mmap-false-prefix-overflow.out"; then
    rg_mmap_false_prefix_overflow_status=0
else
    rg_mmap_false_prefix_overflow_status=$?
fi
if "$binary" --mmap --no-heading -F -- needle "$false_prefix_overflow_fixture" \
    > "$TASK_TMP/gg-mmap-false-prefix-overflow.out"; then
    gg_mmap_false_prefix_overflow_status=0
else
    gg_mmap_false_prefix_overflow_status=$?
fi
[[ "$gg_mmap_false_prefix_overflow_status" -eq "$rg_mmap_false_prefix_overflow_status" ]] || {
    printf 'mmap fixed false-prefix overflow status mismatch: rg=%s gg=%s\n' \
        "$rg_mmap_false_prefix_overflow_status" "$gg_mmap_false_prefix_overflow_status" >&2
    exit 1
}
diff -u "$TASK_TMP/rg-mmap-false-prefix-overflow.out" \
    "$TASK_TMP/gg-mmap-false-prefix-overflow.out"

# Plain fixed count can cross multiple reader chunks, including a carried
# record split at the boundary and a final unterminated matching record.
multichunk_count_fixture="$TASK_TMP/fixed-multichunk-count.txt"
awk 'BEGIN { for (i = 0; i < 180000; i++) print "needle"; printf "needle" }' \
    > "$multichunk_count_fixture"
rg --no-heading --count --no-filename -F -- needle "$multichunk_count_fixture" \
    > "$TASK_TMP/rg-multichunk-count.out"
"$binary" --no-heading --count --no-filename -F -- needle "$multichunk_count_fixture" \
    > "$TASK_TMP/gg-multichunk-count.out"
diff -u "$TASK_TMP/rg-multichunk-count.out" "$TASK_TMP/gg-multichunk-count.out"
[[ "$(<"$TASK_TMP/gg-multichunk-count.out")" == 180001 ]] || {
    printf '%s\n' 'fixed multi-chunk count lost a boundary or final line' >&2
    exit 1
}

# Folded pairs must preserve a split record, reject partial matches and
# include the final possible alignment even without a newline.
folded_fixture="$TASK_TMP/fixed-folded.txt"
awk 'BEGIN {
    for (i = 0; i < 65535; i++) print "0123456"
    print "lead NeEdLe"
    for (i = 0; i < 5000; i++) print "nEeDlX"
    print "A!a! 1-2"
    printf "last NEEDLE"
}' > "$folded_fixture"
for pattern in NeEdLe a! 1-2 EE; do
    for mode in --no-heading --count --only-matching; do
        rg -F -i "$mode" -- "$pattern" "$folded_fixture" > "$TASK_TMP/rg-folded.out"
        "$binary" -F -i "$mode" -- "$pattern" "$folded_fixture" > "$TASK_TMP/gg-folded.out"
        cmp "$TASK_TMP/rg-folded.out" "$TASK_TMP/gg-folded.out"
    done
done

# Keep regex parity observable when the first 1 MiB chunk has no candidates
# and a later chunk has both a false prefix and real matches.
regex_large_fixture="$TASK_TMP/regex-large-prefilter.txt"
awk 'BEGIN { for (i = 0; i < 120000; i++) print "xxxxxxxx" }' > "$regex_large_fixture"
printf '%s\n' 'nexxxxxx' 'target-4x' 'needle' 'target-42 suffix' '12345needle' >> "$regex_large_fixture"
regex_large_pattern='needle|target-[0-9]{2}'
rg --no-heading -- "$regex_large_pattern" "$regex_large_fixture" > "$TASK_TMP/rg-regex-large.out"
"$binary" --no-heading -- "$regex_large_pattern" "$regex_large_fixture" \
    > "$TASK_TMP/gg-regex-large.out"
diff -u "$TASK_TMP/rg-regex-large.out" "$TASK_TMP/gg-regex-large.out"
rg --line-buffered --no-heading -- "$regex_large_pattern" "$regex_large_fixture" \
    > "$TASK_TMP/rg-regex-large-line-buffered.out"
"$binary" --line-buffered --no-heading -- "$regex_large_pattern" "$regex_large_fixture" \
    > "$TASK_TMP/gg-regex-large-line-buffered.out"
diff -u "$TASK_TMP/rg-regex-large-line-buffered.out" \
    "$TASK_TMP/gg-regex-large-line-buffered.out"
rg --no-heading --column -- "$regex_large_pattern" "$regex_large_fixture" \
    > "$TASK_TMP/rg-regex-large-column.out"
"$binary" --no-heading --column -- "$regex_large_pattern" "$regex_large_fixture" \
    > "$TASK_TMP/gg-regex-large-column.out"
diff -u "$TASK_TMP/rg-regex-large-column.out" "$TASK_TMP/gg-regex-large-column.out"
regex_offset_pattern='.{5}needle'
rg --no-heading -- "$regex_offset_pattern" "$regex_large_fixture" \
    > "$TASK_TMP/rg-regex-offset.out"
"$binary" --no-heading -- "$regex_offset_pattern" "$regex_large_fixture" \
    > "$TASK_TMP/gg-regex-offset.out"
diff -u "$TASK_TMP/rg-regex-offset.out" "$TASK_TMP/gg-regex-offset.out"
rg --no-heading --before-context=1 --after-context=1 -- "$regex_large_pattern" \
    "$regex_large_fixture" > "$TASK_TMP/rg-regex-large-context.out"
"$binary" --no-heading --before-context=1 --after-context=1 -- "$regex_large_pattern" \
    "$regex_large_fixture" > "$TASK_TMP/gg-regex-large-context.out"
diff -u "$TASK_TMP/rg-regex-large-context.out" "$TASK_TMP/gg-regex-large-context.out"

# Implicit binary files must keep their count suppressed when binary detection
# encounters a NUL after an earlier match in the same reader stream.
binary_count_dir="$TASK_TMP/implicit-binary-count"
mkdir -p "$binary_count_dir"
printf 'needle before\n' > "$binary_count_dir/hay"
printf '%72000s' '' >> "$binary_count_dir/hay"
printf '\0binary trailer\n' >> "$binary_count_dir/hay"
set +e
(cd "$binary_count_dir" && "$binary" --no-mmap -c needle -g hay) \
    > "$TASK_TMP/gg-implicit-binary-count.out"
binary_count_status=$?
set -e
[[ "$binary_count_status" -eq 1 && ! -s "$TASK_TMP/gg-implicit-binary-count.out" ]] || {
    printf 'implicit binary count should be suppressed (exit 1, no output), got exit %s\n' \
        "$binary_count_status" >&2
    exit 1
}

# Keep byte limits around the first search chunk and explicit UTF-16 BOM
# handling observable.
for max_bytes in 1048578 1048579; do
    if rg --no-heading --line-number --max-bytes="$max_bytes" -F -- needle "$fixture" \
        > "$TASK_TMP/rg-chunk-limit.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" --no-heading --line-number --max-bytes="$max_bytes" -F -- needle "$fixture" \
        > "$TASK_TMP/gg-chunk-limit.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$gg_status" -eq "$rg_status" ]] || {
        printf 'chunk max-bytes=%s status mismatch: rg=%s gg=%s\n' \
            "$max_bytes" "$rg_status" "$gg_status" >&2
        exit 1
    }
    diff -u "$TASK_TMP/rg-chunk-limit.out" "$TASK_TMP/gg-chunk-limit.out"
done

# Raw stdin reads four bytes for encoding detection before the first
# full chunk. Split a literal across that chunk and check both cutoffs.
stdin_fixture="$TASK_TMP/raw-stdin-limit"
head -c 1048577 /dev/zero | tr '\0' x > "$stdin_fixture"
printf 'needle\n' >> "$stdin_fixture"
for max_bytes in 1048582 1048583; do
    status=0
    "$binary" -F -bo --max-bytes="$max_bytes" -- needle - < "$stdin_fixture" \
        > "$TASK_TMP/gg-stdin-limit.out" || status=$?
    if [[ "$max_bytes" == 1048582 ]]; then
        [[ "$status" == 1 && ! -s "$TASK_TMP/gg-stdin-limit.out" ]]
    else
        [[ "$status" == 0 ]]
        printf '1048577:needle\n' | diff -u - "$TASK_TMP/gg-stdin-limit.out"
    fi
done

# The four-byte stdin probe ends inside a UTF-8 sequence. An ASCII-only
# continuation chunk still needs to finish or replace that pending byte.
for continuation in 'marker' '\251marker'; do
    printf 'abc\303%b\n' "$continuation" > "$TASK_TMP/utf8-split"
    rg --encoding utf-8 -F marker - < "$TASK_TMP/utf8-split" > "$TASK_TMP/rg-split"
    "$binary" --encoding utf-8 -F marker - < "$TASK_TMP/utf8-split" > "$TASK_TMP/gg-split"
    diff -u "$TASK_TMP/rg-split" "$TASK_TMP/gg-split"
done

utf16_bom="$TASK_TMP/chunk-utf16le-bom.txt"
printf '\xff\xfen\0e\0e\0d\0l\0e\0\n\0' > "$utf16_bom"
for max_bytes in 13 14; do
    if rg --no-heading --encoding utf-16le --max-bytes="$max_bytes" -F -- needle "$utf16_bom" \
        > "$TASK_TMP/rg-chunk-utf16.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" --no-heading --encoding utf-16le --max-bytes="$max_bytes" -F -- needle "$utf16_bom" \
        > "$TASK_TMP/gg-chunk-utf16.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$gg_status" -eq "$rg_status" ]] || {
        printf 'chunk UTF-16 max-bytes=%s status mismatch: rg=%s gg=%s\n' \
            "$max_bytes" "$rg_status" "$gg_status" >&2
        exit 1
    }
    diff -u "$TASK_TMP/rg-chunk-utf16.out" "$TASK_TMP/gg-chunk-utf16.out"
done

# A BOM-bearing UTF-16 stream crosses the first raw chunk boundary immediately
# after the first code unit of the match. The next read must start at the raw
# byte count, not at that count plus the BOM length.
utf16_boundary="$TASK_TMP/chunk-utf16le-boundary.txt"
printf '\xff\xfe' > "$utf16_boundary"
awk 'BEGIN { for (i = 0; i < 524286; i++) printf "a%c", 0 }' >> "$utf16_boundary"
printf 'n\0e\0e\0d\0l\0e\0\n\0' >> "$utf16_boundary"
rg --encoding utf-16le --count -F -- needle "$utf16_boundary" \
    > "$TASK_TMP/rg-chunk-utf16-boundary.out"
"$binary" --encoding utf-16le --count -F -- needle "$utf16_boundary" \
    > "$TASK_TMP/gg-chunk-utf16-boundary.out"
printf '1\n' > "$TASK_TMP/expected-chunk-utf16-boundary.out"
diff -u "$TASK_TMP/expected-chunk-utf16-boundary.out" "$TASK_TMP/rg-chunk-utf16-boundary.out"
diff -u "$TASK_TMP/expected-chunk-utf16-boundary.out" "$TASK_TMP/gg-chunk-utf16-boundary.out"

# mmap's binary probe and the normal search chunk must agree on the first data.
rg --mmap --no-heading --line-number -F -- needle "$fixture" > "$TASK_TMP/rg-mmap.out"
"$binary" --mmap --no-heading --line-number -F -- needle "$fixture" > "$TASK_TMP/gg-mmap.out"
diff -u "$TASK_TMP/rg-mmap.out" "$TASK_TMP/gg-mmap.out"

# Multi-file mmap mode must preserve binary suppression and --text output while
# using the worker path that now carries the mmap option into each file search.
mmap_fixture="$TASK_TMP/mmap-parallel"
mkdir -p "$mmap_fixture"
printf 'first needle\n' > "$mmap_fixture/01.txt"
printf 'second needle\n' > "$mmap_fixture/02.txt"
printf 'binary needle\0trailer\n' > "$mmap_fixture/03.bin"
printf 'fourth needle\n' > "$mmap_fixture/04.txt"
for text_args in no-text text; do
    mode=()
    if [[ "$text_args" == text ]]; then mode=(-a); fi
    if rg --mmap --threads 4 --no-heading --line-number "${mode[@]}" -F -- needle "$mmap_fixture" \
        > "$TASK_TMP/rg-mmap-parallel.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" --mmap --threads 4 --no-heading --line-number "${mode[@]}" -F -- needle "$mmap_fixture" \
        > "$TASK_TMP/gg-mmap-parallel.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$gg_status" -eq "$rg_status" ]] || {
        printf 'multi-file mmap %s status mismatch: rg=%s gg=%s\n' \
            "$text_args" "$rg_status" "$gg_status" >&2
        exit 1
    }
    LC_ALL=C sort "$TASK_TMP/rg-mmap-parallel.out" > "$TASK_TMP/rg-mmap-parallel.sorted"
    LC_ALL=C sort "$TASK_TMP/gg-mmap-parallel.out" > "$TASK_TMP/gg-mmap-parallel.sorted"
    diff -u "$TASK_TMP/rg-mmap-parallel.sorted" "$TASK_TMP/gg-mmap-parallel.sorted"
done

# An unmatched middle chunk should still refresh the before-context window so
# a later match emits the final preceding line and its after-context line.
context_seven_digit_dir="$TASK_TMP/context-seven-digit-rows"
mkdir -p "$context_seven_digit_dir"
for file_number in 1 2 3 4 5; do
    printf -v context_seven_digit_name 'file-%02d.txt' "$file_number"
    context_seven_digit_start=$(((file_number - 1) * 250000))
    awk -v rows=250000 -v start_row="$context_seven_digit_start" 'BEGIN {
        for (i = 1; i <= rows; i++) {
            row = start_row + i
            if (row % 101 == 0) value = "needle"
            else if (row % 251 == 0) value = "target-42"
            else value = "haystack"
            printf "row-%06d %s\n", row, value
        }
    }' > "$context_seven_digit_dir/$context_seven_digit_name"
done
context_seven_digit_args=(--no-heading --line-number -C 1 -F)
rg --threads 4 "${context_seven_digit_args[@]}" -- needle "$context_seven_digit_dir" \
    > "$TASK_TMP/rg-context-seven-digit.out"
"$binary" --threads 1 "${context_seven_digit_args[@]}" -- needle "$context_seven_digit_dir" \
    > "$TASK_TMP/gg-context-seven-digit-single.out"
"$binary" --threads 4 "${context_seven_digit_args[@]}" -- needle "$context_seven_digit_dir" \
    > "$TASK_TMP/gg-context-seven-digit.out"
"$binary" --line-buffered --threads 4 "${context_seven_digit_args[@]}" -- needle \
    "$context_seven_digit_dir" > "$TASK_TMP/gg-context-seven-digit-buffered.out"
LC_ALL=C sort "$TASK_TMP/rg-context-seven-digit.out" \
    > "$TASK_TMP/rg-context-seven-digit.sorted"
LC_ALL=C sort "$TASK_TMP/gg-context-seven-digit-single.out" \
    > "$TASK_TMP/gg-context-seven-digit-single.sorted"
LC_ALL=C sort "$TASK_TMP/gg-context-seven-digit.out" \
    > "$TASK_TMP/gg-context-seven-digit.sorted"
LC_ALL=C sort "$TASK_TMP/gg-context-seven-digit-buffered.out" \
    > "$TASK_TMP/gg-context-seven-digit-buffered.sorted"
if ! diff -u "$TASK_TMP/rg-context-seven-digit.sorted" \
    "$TASK_TMP/gg-context-seven-digit-buffered.sorted" | head -n 120; then
    printf 'line-buffered seven-digit context output differs from ripgrep\n' >&2
    exit 1
fi
if ! diff -u "$TASK_TMP/gg-context-seven-digit-buffered.sorted" \
    "$TASK_TMP/gg-context-seven-digit-single.sorted" | head -n 120; then
    printf 'single-thread optimized seven-digit context differs from line-buffered gg\n' >&2
    exit 1
fi
if ! diff -u "$TASK_TMP/rg-context-seven-digit.sorted" \
    "$TASK_TMP/gg-context-seven-digit-single.sorted" | head -n 120; then
    printf 'single-thread seven-digit context output differs from ripgrep\n' >&2
    exit 1
fi
if ! diff -u "$TASK_TMP/rg-context-seven-digit.sorted" \
    "$TASK_TMP/gg-context-seven-digit.sorted" | head -n 120; then
    printf 'multi-file seven-digit context output differs from ripgrep\n' >&2
    exit 1
fi
if ! diff -u "$TASK_TMP/gg-context-seven-digit-buffered.sorted" \
    "$TASK_TMP/gg-context-seven-digit.sorted" | head -n 120; then
    printf 'multi-file seven-digit context output differs from line-buffered gg\n' >&2
    exit 1
fi

context_no_match="$TASK_TMP/context-no-match-late.txt"
awk 'BEGIN { for (i = 0; i < 131072; i++) print "miss123" }' > "$context_no_match"
awk 'BEGIN { for (i = 0; i < 131071; i++) print "miss123"; print "lastmis" }' \
    >> "$context_no_match"
printf 'needle-hit\ntail\n' >> "$context_no_match"
printf 'gap-one\n' >> "$context_no_match"
awk 'BEGIN { for (i = 0; i < 131072; i++) print "miss123" }' >> "$context_no_match"
printf 'needle-second\ntail-second\n' >> "$context_no_match"
context_args=(--no-heading --line-number --before-context=1 --after-context=1 --max-columns 40 -F)
rg "${context_args[@]}" -- needle "$context_no_match" > "$TASK_TMP/rg-context-no-match.out"
"$binary" "${context_args[@]}" -- needle "$context_no_match" > "$TASK_TMP/gg-context-no-match.out"
diff -u "$TASK_TMP/rg-context-no-match.out" "$TASK_TMP/gg-context-no-match.out"
"$binary" --line-buffered "${context_args[@]}" -- needle "$context_no_match" \
    > "$TASK_TMP/gg-context-no-match-buffered.out"
diff -u "$TASK_TMP/gg-context-no-match-buffered.out" "$TASK_TMP/gg-context-no-match.out"

# Before-only context must retain the last complete record across multiple
# reader chunks without relying on after-context to carry the search forward.
context_before_args=(--no-heading --line-number --byte-offset --before-context=5 -F)
rg "${context_before_args[@]}" -- needle "$context_no_match" \
    > "$TASK_TMP/rg-context-before-only.out"
"$binary" "${context_before_args[@]}" -- needle "$context_no_match" \
    > "$TASK_TMP/gg-context-before-only.out"
diff -u "$TASK_TMP/rg-context-before-only.out" "$TASK_TMP/gg-context-before-only.out"
"$binary" --line-buffered "${context_before_args[@]}" -- needle "$context_no_match" \
    > "$TASK_TMP/gg-context-before-only-buffered.out"
diff -u "$TASK_TMP/gg-context-before-only-buffered.out" "$TASK_TMP/gg-context-before-only.out"

# The simple context path has no line metadata to disqualify candidate scanning.
# Exercise a late hit after several chunks for both matchers, and compare its
# buffered output with ripgrep and the line-buffered per-record fallback.
for engine in fixed regex; do
    mode=()
    pattern=needle
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    else
        pattern='needle|target-[0-9]{2}'
    fi
    context_sparse_args=(--no-heading -C 5)
    rg "${context_sparse_args[@]}" "${mode[@]}" -- "$pattern" "$context_no_match" \
        > "$TASK_TMP/rg-context-sparse-$engine.out"
    "$binary" "${context_sparse_args[@]}" "${mode[@]}" -- "$pattern" "$context_no_match" \
        > "$TASK_TMP/gg-context-sparse-$engine.out"
    "$binary" --line-buffered "${context_sparse_args[@]}" "${mode[@]}" \
        -- "$pattern" "$context_no_match" > "$TASK_TMP/gg-context-sparse-buffered-$engine.out"
    diff -u "$TASK_TMP/rg-context-sparse-$engine.out" "$TASK_TMP/gg-context-sparse-$engine.out"
    diff -u "$TASK_TMP/gg-context-sparse-buffered-$engine.out" "$TASK_TMP/gg-context-sparse-$engine.out"
done

# Context candidate scanning can jump over unmatched rows. Keep adjacency,
# one-row overlap, and a real context-group gap covered without line metadata.
context_gap="$TASK_TMP/context-gap.txt"
printf 'lead\nneedle-one\nafter-one\nneedle-adjacent\nafter-adjacent\ngap-one\nneedle-one-gap\none-gap-after\nskip-one\nskip-two\nskip-three\nneedle-many-gap\ntail\n' \
    > "$context_gap"
for engine in fixed regex; do
    mode=()
    pattern=needle
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    else
        pattern='needle|target-[0-9]{2}'
    fi
    context_gap_args=(--no-heading -C 1)
    rg "${context_gap_args[@]}" "${mode[@]}" -- "$pattern" "$context_gap" \
        > "$TASK_TMP/rg-context-gap-$engine.out"
    "$binary" "${context_gap_args[@]}" "${mode[@]}" -- "$pattern" "$context_gap" \
        > "$TASK_TMP/gg-context-gap-$engine.out"
    "$binary" --line-buffered "${context_gap_args[@]}" "${mode[@]}" \
        -- "$pattern" "$context_gap" > "$TASK_TMP/gg-context-gap-buffered-$engine.out"
    diff -u "$TASK_TMP/rg-context-gap-$engine.out" "$TASK_TMP/gg-context-gap-$engine.out"
    diff -u "$TASK_TMP/gg-context-gap-buffered-$engine.out" "$TASK_TMP/gg-context-gap-$engine.out"
done

# A final raw chunk with no search candidates may skip line-count bookkeeping
# once after-context is complete. Keep exact output and exit status when it has
# an unmatched unterminated tail, and retain EOF matching for a final hit.
context_final_unmatched="$TASK_TMP/context-final-unmatched.txt"
awk 'BEGIN { for (i = 0; i < 131072; i++) print "miss123"; print "old"; print "last"; printf "pending-no-newline" }' \
    > "$context_final_unmatched"
context_final_hit="$TASK_TMP/context-final-hit.txt"
awk 'BEGIN { for (i = 0; i < 131072; i++) print "miss123"; print "previous"; printf "needle-final" }' \
    > "$context_final_hit"
for engine in fixed regex; do
    mode=()
    pattern=needle
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    else
        pattern='needle|target-[0-9]{2}'
    fi
    context_final_args=(--no-heading --line-number --before-context=1 --after-context=1 --max-columns 40)
    if rg "${context_final_args[@]}" "${mode[@]}" -- "$pattern" "$context_final_unmatched" \
        > "$TASK_TMP/rg-context-final-unmatched-$engine.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" "${context_final_args[@]}" "${mode[@]}" -- "$pattern" "$context_final_unmatched" \
        > "$TASK_TMP/gg-context-final-unmatched-$engine.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq "$gg_status" ]] || {
        printf 'final unmatched context %s status mismatch: rg=%s gg=%s\n' \
            "$engine" "$rg_status" "$gg_status" >&2
        exit 1
    }
    diff -u "$TASK_TMP/rg-context-final-unmatched-$engine.out" \
        "$TASK_TMP/gg-context-final-unmatched-$engine.out"

    rg "${context_final_args[@]}" "${mode[@]}" -- "$pattern" "$context_final_hit" \
        > "$TASK_TMP/rg-context-final-hit-$engine.out"
    "$binary" "${context_final_args[@]}" "${mode[@]}" -- "$pattern" "$context_final_hit" \
        > "$TASK_TMP/gg-context-final-hit-$engine.out"
    "$binary" --line-buffered "${context_final_args[@]}" "${mode[@]}" \
        -- "$pattern" "$context_final_hit" > "$TASK_TMP/gg-context-final-hit-buffered-$engine.out"
    diff -u "$TASK_TMP/rg-context-final-hit-$engine.out" "$TASK_TMP/gg-context-final-hit-$engine.out"
    diff -u "$TASK_TMP/gg-context-final-hit-buffered-$engine.out" \
        "$TASK_TMP/gg-context-final-hit-$engine.out"
done

# Without line numbers or context, ordinary search only needs to visit matched
# records. Keep these characterizations for the sparse-match path and its
# buffered fallback, including one record split across the 1 MiB read edge.
sparse_fixture="$TASK_TMP/sparse-matches.txt"
printf 'skip\nneedle one needle two\nmiss\nlast needle' > "$sparse_fixture"
for engine in fixed regex; do
    mode=()
    pattern=needle
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    else
        pattern='needle|target-[0-9]{2}'
    fi
    rg --no-heading "${mode[@]}" -- "$pattern" "$sparse_fixture" > "$TASK_TMP/rg-sparse.out"
    "$binary" --no-heading "${mode[@]}" -- "$pattern" "$sparse_fixture" \
        > "$TASK_TMP/gg-sparse.out"
    "$binary" --line-buffered --no-heading "${mode[@]}" -- "$pattern" "$sparse_fixture" \
        > "$TASK_TMP/gg-sparse-buffered.out"
    diff -u "$TASK_TMP/rg-sparse.out" "$TASK_TMP/gg-sparse.out"
    diff -u "$TASK_TMP/gg-sparse-buffered.out" "$TASK_TMP/gg-sparse.out"

    rg --no-heading "${mode[@]}" -- "$pattern" "$fixture" > "$TASK_TMP/rg-sparse-boundary.out"
    "$binary" --no-heading "${mode[@]}" -- "$pattern" "$fixture" \
        > "$TASK_TMP/gg-sparse-boundary.out"
    "$binary" --line-buffered --no-heading "${mode[@]}" -- "$pattern" "$fixture" \
        > "$TASK_TMP/gg-sparse-boundary-buffered.out"
    diff -u "$TASK_TMP/rg-sparse-boundary.out" "$TASK_TMP/gg-sparse-boundary.out"
    diff -u "$TASK_TMP/gg-sparse-boundary-buffered.out" "$TASK_TMP/gg-sparse-boundary.out"
done

null_fixture="$TASK_TMP/null-data.bin"
printf 'before\0needle\0after\0tail' > "$null_fixture"
for engine in fixed regex; do
    mode=()
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    fi
    rg --null-data --no-heading --line-number "${mode[@]}" -- needle "$null_fixture" \
        > "$TASK_TMP/rg-null.out"
    "$binary" --null-data --no-heading --line-number "${mode[@]}" -- needle "$null_fixture" \
        > "$TASK_TMP/gg-null.out"
    diff -u "$TASK_TMP/rg-null.out" "$TASK_TMP/gg-null.out"

    rg --null-data --no-heading --line-number "${mode[@]}" -- tail "$null_fixture" \
        > "$TASK_TMP/rg-null-final.out"
    "$binary" --null-data --no-heading --line-number "${mode[@]}" -- tail "$null_fixture" \
        > "$TASK_TMP/gg-null-final.out"
    diff -u "$TASK_TMP/rg-null-final.out" "$TASK_TMP/gg-null-final.out"
done

no_final_newline="$TASK_TMP/no-final-newline.txt"
printf 'miss\nneedle' > "$no_final_newline"
for engine in fixed regex; do
    mode=()
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    fi
    rg --no-heading --line-number "${mode[@]}" -- needle "$no_final_newline" \
        > "$TASK_TMP/rg-no-final-newline.out"
    "$binary" --no-heading --line-number "${mode[@]}" -- needle "$no_final_newline" \
        > "$TASK_TMP/gg-no-final-newline.out"
    diff -u "$TASK_TMP/rg-no-final-newline.out" "$TASK_TMP/gg-no-final-newline.out"
done

line_local_guard="$TASK_TMP/regex-line-local-guard.txt"
printf 'a\nb\naXb\na-b\na\nx\nz\n' > "$line_local_guard"
for pattern in 'a\s+b' 'a[^x]b' '(?s)a.b' '(?s)a.*z|x' '^b' 'b$'; do
    if rg --no-heading --line-number -- "$pattern" "$line_local_guard" \
        > "$TASK_TMP/rg-regex-guard.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" --no-heading --line-number -- "$pattern" "$line_local_guard" \
        > "$TASK_TMP/gg-regex-guard.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$rg_status" -ne "$gg_status" ]]; then
        printf 'regex candidate status mismatch for %s: rg=%s gg=%s\n' \
            "$pattern" "$rg_status" "$gg_status" >&2
        exit 1
    fi
    diff -u "$TASK_TMP/rg-regex-guard.out" "$TASK_TMP/gg-regex-guard.out"
done

crlf_fixture="$TASK_TMP/regex-crlf-candidates.txt"
printf 'a\r\nx\r\n' > "$crlf_fixture"
rg --crlf --no-heading --line-number -- 'a\s|x' "$crlf_fixture" \
    > "$TASK_TMP/rg-regex-crlf.out"
"$binary" --crlf --no-heading --line-number -- 'a\s|x' "$crlf_fixture" \
    > "$TASK_TMP/gg-regex-crlf.out"
diff -u "$TASK_TMP/rg-regex-crlf.out" "$TASK_TMP/gg-regex-crlf.out"

# A sparse regex hit after many complete unmatched records must preserve its
# line number and byte offset when the fast path skips the unmatched prefix.
sparse_regex_prefix="$TASK_TMP/regex-sparse-prefix.txt"
awk 'BEGIN { for (i = 0; i < 250000; i++) print "unmatched"; print "needle" }' \
    > "$sparse_regex_prefix"
rg --no-heading --no-filename --line-number --byte-offset -- \
    'needle|target-[0-9]{2}' "$sparse_regex_prefix" > "$TASK_TMP/rg-regex-sparse-prefix.out"
"$binary" --no-heading --no-filename --line-number --byte-offset -- \
    'needle|target-[0-9]{2}' "$sparse_regex_prefix" > "$TASK_TMP/gg-regex-sparse-prefix.out"
diff -u "$TASK_TMP/rg-regex-sparse-prefix.out" "$TASK_TMP/gg-regex-sparse-prefix.out"
"$binary" --line-buffered --no-heading --no-filename --line-number --byte-offset -- \
    'needle|target-[0-9]{2}' "$sparse_regex_prefix" > "$TASK_TMP/gg-regex-sparse-prefix-buffered.out"
diff -u "$TASK_TMP/gg-regex-sparse-prefix.out" "$TASK_TMP/gg-regex-sparse-prefix-buffered.out"

# Characterize the first-read path for files with BOM-based encodings. The
# searcher must decode the first chunk exactly once and preserve byte offsets.
utf8_bom="$TASK_TMP/utf8-bom.txt"
printf '\357\273\277needle\nmiss\n' > "$utf8_bom"
utf16le_bom="$TASK_TMP/utf16le-bom.txt"
printf '\377\376n\0e\0e\0d\0l\0e\0\n\0m\0i\0s\0s\0\n\0' > "$utf16le_bom"
for encoding_fixture in "$utf8_bom" "$utf16le_bom"; do
    for engine in fixed regex; do
        mode=()
        pattern=needle
        if [[ "$engine" == fixed ]]; then
            mode=(-F)
        else
            pattern='needle|other'
        fi
        rg --no-heading --line-number "${mode[@]}" -- "$pattern" "$encoding_fixture" \
            > "$TASK_TMP/rg-bom.out"
        "$binary" --no-heading --line-number "${mode[@]}" -- "$pattern" "$encoding_fixture" \
            > "$TASK_TMP/gg-bom.out"
        diff -u "$TASK_TMP/rg-bom.out" "$TASK_TMP/gg-bom.out"
        rg --no-heading --line-number --max-count 1 "${mode[@]}" -- "$pattern" "$encoding_fixture" \
            > "$TASK_TMP/rg-bom-max-count.out"
        "$binary" --no-heading --line-number --max-count 1 "${mode[@]}" -- "$pattern" "$encoding_fixture" \
            > "$TASK_TMP/gg-bom-max-count.out"
        diff -u "$TASK_TMP/rg-bom-max-count.out" "$TASK_TMP/gg-bom-max-count.out"
    done
done

printf 'Search chunk-boundary and whole-word alternative checks passed.\n'
