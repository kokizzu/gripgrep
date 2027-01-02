#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-gprofng-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
mkdir -p "$TASK_TMP/fake-bin" "$TASK_TMP/scratch"
FAKE_GPROFNG="$TASK_TMP/fake-bin/gprofng"
REPORT="$TASK_TMP/report.md"
LOG="$TASK_TMP/gprofng-args.log"

cat > "$FAKE_GPROFNG" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$FAKE_GPROFNG_LOG"
if [[ "${1:-}" == '--version' ]]; then
    printf '%s\n' 'gprofng fixture 1.0'
    exit 0
fi
if [[ "${1:-}" == 'collect' && "${2:-}" == 'app' ]]; then
    shift 2
    experiment=''
    while [[ "$#" -gt 0 ]]; do
        if [[ "$1" == '-o' && "$#" -ge 2 ]]; then
            experiment="$2"
            shift 2
        elif [[ "$1" == /* ]]; then
            break
        else
            shift
        fi
    done
    [[ -n "$experiment" ]]
    mkdir -p "$experiment"
    printf '%s\n' 'fixture experiment' > "$experiment/experiment.info"
    exit "${FAKE_GPROFNG_COLLECT_STATUS:-0}"
fi
if [[ "${1:-}" == 'display' && "${2:-}" == 'text' ]]; then
    printf '%s\n' 'Functions sorted by metric: Exclusive Total CPU Time'
    printf '%s\n' 'Excl. Total   Incl. Total    Name'
    printf '%s\n' 'CPU           CPU'
    printf '%s\n' 'sec.      %   sec.      %'
    if [[ "${FAKE_GPROFNG_EMPTY_PROFILE:-0}" == '1' ]]; then
        printf '%s\n' '0.      0.    0.      0.     <Total>'
    else
        printf '%s\n' '0.001 100.00  0.001 100.00   <Total>'
        printf '%s\n' '0.001 100.00  0.001 100.00   gs_scan_pair'
    fi
    exit 0
fi
exit 2
FAKE
chmod 700 "$FAKE_GPROFNG"

(
    cd "$TASK_TMP"
    FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$REPORT" \
    GRIPGREP_PROFILE_MODES='fixed fixed-match-only fixed-two-literal-match-only-n fixed-two-literal-match-only-b regex regex-count regex-match-only-nbo context traversal' \
    GRIPGREP_PROFILE_INPUT_REPEATS=3 \
    GRIPGREP_PROFILE_TRAVERSAL_REPEATS=3 \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=4 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=2 GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    GRIPGREP_PROFILE_TRAVERSAL_FILES=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh"
)

rg -q '^Source: ' "$REPORT"
rg -q '^## fixed gg -j1 high-collision$' "$REPORT"
rg -q '^## fixed-match-only gg -j1 high-collision$' "$REPORT"
rg -q '^## fixed-two-literal-match-only-n gg -j1 high-collision$' "$REPORT"
rg -q '^## fixed-two-literal-match-only-b gg -j1 high-collision$' "$REPORT"
rg -q '^## regex gg -j1 high-collision$' "$REPORT"
rg -q '^## regex-count gg -j1 high-collision$' "$REPORT"
rg -q '^## regex-match-only-nbo gg -j1 high-collision$' "$REPORT"
rg -Fq -- '/bin/true --threads 1 -c -H -- needle|target-[0-9]{2} ' "$LOG"
rg -q '^## context gg -j1 high-collision$' "$REPORT"
rg -q '^## traversal gg -j1 high-collision$' "$REPORT"
rg -q '^Search inputs: 1 unique files x 3 path repeats = 3 file arguments per non-traversal mode$' "$REPORT"
path_occurrences=$(rg -F -o -- '/corpus/file-01.txt' "$LOG" | wc -l)
if [[ "$path_occurrences" -ne 24 ]]; then
    printf 'gprofng received %s repeated corpus paths, expected 24 across eight search modes\n' "$path_occurrences" >&2
    exit 1
fi
rg -q '^Traversal inputs: 1 root path x 3 repeats = 3 root arguments$' "$REPORT"
walk_path_occurrences=$(rg -F -o -- '/walk-corpus' "$LOG" | wc -l)
if [[ "$walk_path_occurrences" -ne 3 ]]; then
    printf 'gprofng received %s traversal roots, expected 3 repeated roots\n' "$walk_path_occurrences" >&2
    exit 1
fi
rg -q '`nexdle` false-prefix token on 2 rows' "$REPORT"
rg -q '0\.001 100\.00  0\.001 100\.00   gs_scan_pair' "$REPORT"
if ! rg -q 'collect app -p 1 -o .* /bin/true --threads 1 -F needle ' "$LOG"; then
    printf '%s\n' 'gprofng did not launch the fixed workload binary directly' >&2
    exit 1
fi
rg -q 'collect app -p 1 -o .* /bin/true --threads 1 -F --only-matching needle ' "$LOG"
rg -Fq -- '/bin/true --threads 1 -n -F --only-matching -e needle -e target-42 ' "$LOG"
rg -Fq -- '/bin/true --threads 1 -b -F --only-matching -e needle -e target-42 ' "$LOG"
if [[ -e "$TASK_TMP/needle" ]]; then
    printf '%s\n' 'profiler fixture treated the program pattern as its experiment path' >&2
    exit 1
fi
rg -q 'collect app -p 1 -o .* /bin/true --threads 1 needle\|target-\[0-9\]\{2\} ' "$LOG"
rg -q 'collect app -p 1 -o .* /bin/true --threads 1 -n -b --only-matching needle ' "$LOG"
rg -q 'collect app -p 1 -o .* /bin/true --threads 1 -n -C 1 -F needle ' "$LOG"
rg -q 'collect app -p 1 -o .* /bin/true --files ' "$LOG"
if rg -q '/usr/bin/bash|--worker| -F =gg ' "$LOG"; then
    printf '%s\n' 'gprofng should profile gg directly without a worker shell or process-name filter' >&2
    exit 1
fi
rg -q '^display text -functions ' "$LOG"
if find "$TASK_TMP/scratch" -mindepth 1 -print | rg -q .; then
    printf '%s\n' 'gprofng profile scratch was not removed' >&2
    exit 1
fi

FOLD_REPORT="$TASK_TMP/fixed-fold-match-only.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$FOLD_REPORT" GRIPGREP_PROFILE_MODES=fixed-fold-match-only \
GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=4 \
GRIPGREP_PROFILE_INPUT_REPEATS=3 GRIPGREP_PROFILE_NEEDLE_EVERY=2 \
GRIPGREP_PROFILE_TARGET_EVERY=0 GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
GRIPGREP_PROFILE_NEAR_PREFIX_TEXT=nexdle \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -q '^Fixed-fold match-only: `-F -i -o NEEDLE`$' "$FOLD_REPORT"
rg -q '^Exact fixed-fold match-only parity preflight: gg, rg, and GNU grep matched 42 stdout bytes, empty stderr, and exit status 0 across the same 3 file operands \([0-9]+ ms\)\.$' "$FOLD_REPORT"
rg -q '^## fixed-fold-match-only gg -j1 fixed-fold match-only needle-every-2$' "$FOLD_REPORT"
rg -q "collect app -p 1 -o .* $ROOT/build/gg --threads 1 --no-mmap --no-filename -F -i --only-matching NEEDLE " "$LOG"

FOLD_NUMBERED_REPORT="$TASK_TMP/fixed-fold-numbered-match-only.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$FOLD_NUMBERED_REPORT" GRIPGREP_PROFILE_MODES=fixed-fold-numbered-match-only \
GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=4 \
GRIPGREP_PROFILE_INPUT_REPEATS=3 GRIPGREP_PROFILE_NEEDLE_EVERY=2 \
GRIPGREP_PROFILE_TARGET_EVERY=0 GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
GRIPGREP_PROFILE_NEAR_PREFIX_TEXT=nexdle \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -q '^Fixed-fold numbered match-only: `-F -i -n -b -o NEEDLE`$' "$FOLD_NUMBERED_REPORT"
rg -q '^Exact fixed-fold numbered match-only parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 3 file operands \([0-9]+ ms\)\.$' "$FOLD_NUMBERED_REPORT"
rg -q '^## fixed-fold-numbered-match-only gg -j1 fixed-fold numbered match-only needle-every-2$' "$FOLD_NUMBERED_REPORT"
rg -q "collect app -p 1 -o .* $ROOT/build/gg --threads 1 --no-mmap --no-filename -n -b -F -i --only-matching NEEDLE " "$LOG"

MULTIFOLD_REPORT="$TASK_TMP/fixed-multifold-sparse.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$MULTIFOLD_REPORT" GRIPGREP_PROFILE_MODES=fixed-multifold \
GRIPGREP_PROFILE_FIXED_MULTIFOLD_CASE=sparse \
GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=600 \
GRIPGREP_PROFILE_INPUT_REPEATS=2 \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -Fq -- 'Multi-pattern full-line: `-F -i -f patterns.txt`; workload sparse.' "$MULTIFOLD_REPORT" || {
    printf '%s\n' 'sparse multi-pattern profile report omitted its workload label' >&2
    exit 1
}
rg -Fq -- 'Multi-pattern profile operands: generated corpus directory with relative file names.' "$MULTIFOLD_REPORT" || {
    printf '%s\n' 'sparse multi-pattern profile report omitted the relative-operand detail' >&2
    exit 1
}
rg -q '^Exact multi-pattern parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 2 file operands \([0-9]+ ms\)\.$' \
    "$MULTIFOLD_REPORT" || {
    printf '%s\n' 'sparse multi-pattern profile report omitted the exact parity result' >&2
    exit 1
}
rg -q '^## fixed-multifold gg -j1 multi-pattern fixed-fold sparse$' "$MULTIFOLD_REPORT" || {
    printf '%s\n' 'sparse multi-pattern profile report omitted the profile section' >&2
    exit 1
}
rg -q 'collect app -p 1 -o .* --threads 1 --no-mmap --color=never -F -i -f .*fixed-multifold-patterns.txt -- file-01.txt file-01.txt$' "$LOG" || {
    printf '%s\n' 'sparse multi-pattern gprofng command did not use repeated relative file operands' >&2
    tail -n 8 "$LOG" >&2
    exit 1
}

MULTIFOLD_DENSE_REPORT="$TASK_TMP/fixed-multifold-dense.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$MULTIFOLD_DENSE_REPORT" GRIPGREP_PROFILE_MODES=fixed-multifold \
GRIPGREP_PROFILE_FIXED_MULTIFOLD_CASE=dense \
GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=64 \
GRIPGREP_PROFILE_INPUT_REPEATS=2 \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -Fq -- 'Multi-pattern full-line: `-F -i -f patterns.txt`; workload dense.' "$MULTIFOLD_DENSE_REPORT"
rg -q '^Exact multi-pattern parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 2 file operands \([0-9]+ ms\)\.$' \
    "$MULTIFOLD_DENSE_REPORT"
rg -q '^## fixed-multifold gg -j1 multi-pattern fixed-fold dense$' "$MULTIFOLD_DENSE_REPORT"
rg -q 'collect app -p 1 -o .* --threads 1 --no-mmap --color=never -F -i -f .*fixed-multifold-patterns.txt -- file-01.txt file-01.txt$' "$LOG"

MULTIFOLD_MISS_REPORT="$TASK_TMP/fixed-multifold-miss.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$MULTIFOLD_MISS_REPORT" GRIPGREP_PROFILE_MODES=fixed-multifold \
GRIPGREP_PROFILE_FIXED_MULTIFOLD_CASE=miss \
GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=64 \
GRIPGREP_PROFILE_INPUT_REPEATS=2 \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -Fq -- 'Multi-pattern full-line: `-F -i -f patterns.txt`; workload miss.' "$MULTIFOLD_MISS_REPORT"
rg -q '^Exact multi-pattern parity preflight: gg, rg, and GNU grep matched 0 stdout bytes, empty stderr, and exit status 1 across the same 2 file operands \([0-9]+ ms\)\.$' \
    "$MULTIFOLD_MISS_REPORT"
rg -q '^## fixed-multifold gg -j1 multi-pattern fixed-fold miss$' "$MULTIFOLD_MISS_REPORT"
rg -q 'collect app -p 1 -o .* --threads 1 --no-mmap --color=never -F -i -f .*fixed-multifold-patterns.txt -- file-01.txt file-01.txt$' "$LOG"

ALL_MISS_REPORT="$TASK_TMP/all-miss.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$ALL_MISS_REPORT" GRIPGREP_PROFILE_MODES=regex-all-miss \
GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=8 GRIPGREP_PROFILE_INPUT_REPEATS=2 \
GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=0 \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -Fq -- 'All-miss default-regex full-line: `needle|target-[0-9]{2}`' "$ALL_MISS_REPORT"
rg -q '^Exact all-miss parity preflight: gg, rg, and GNU grep matched 0 stdout bytes, empty stderr, and exit status 1 across the same 2 file operands \([0-9]+ ms\)\.$' "$ALL_MISS_REPORT"
rg -q '^## regex-all-miss gg -j1 all-miss full-line default-regex$' "$ALL_MISS_REPORT"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-mmap -- needle|target-[0-9]{2} " "$LOG"

if GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-all-miss.md" \
    GRIPGREP_PROFILE_MODES=regex-all-miss \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=2 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 GRIPGREP_PROFILE_NEAR_PREFIX_TEXT=nexxxxxx \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-all-miss.stdout" 2> "$TASK_TMP/invalid-all-miss.stderr"; then
    printf '%s\n' 'matching workload unexpectedly accepted for regex-all-miss' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-all-miss.md" ]]; then
    printf 'invalid regex all-miss workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^regex-all-miss requires needle and target disabled; false-prefix must be disabled or set to nexxxxxx every row$' \
    "$TASK_TMP/invalid-all-miss.stderr"

PARITY_REPORT="$TASK_TMP/context-parity.md"
RECURSIVE_ROOT="$TASK_TMP/recursive-fixture"
mkdir -p "$RECURSIVE_ROOT/nested"
printf '%s\n' needle nexdle target-42 > "$RECURSIVE_ROOT/nested/part.log"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$PARITY_REPORT" GRIPGREP_PROFILE_MODES='context-two-literal-fixed pcre2 pcre2-sparse pcre2-match-only-sparse pcre2-match-only-n-sparse pcre2-match-only-b-sparse pcre2-context-sparse pcre2-context-c5-sparse regex-context-c5-sparse fixed-context-c5-sparse fixed-count-sparse regex-count-sparse regex-match-only-n-sparse regex-match-only-b-sparse recursive-fixed-match-only recursive-regex-match-only recursive-pcre2-match-only' \
GRIPGREP_PROFILE_FILES=2 GRIPGREP_PROFILE_ROWS_PER_FILE=64 \
GRIPGREP_PROFILE_INPUT_REPEATS=2 GRIPGREP_PROFILE_NEEDLE_EVERY=8 \
GRIPGREP_PROFILE_TARGET_EVERY=0 GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
GRIPGREP_PROFILE_TRAVERSAL_ROOT="$RECURSIVE_ROOT" GRIPGREP_PROFILE_TRAVERSAL_REPEATS=2 \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -n -C 1 -F -e needle -e target-42 " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 -P needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -o -P needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -n -o -P needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -b -o -P needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -n -C 1 -P needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -n -C 5 -P needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -n -C 5 -- needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -n -C 5 -F needle " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 -c -H -F needle " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 -c -H -- needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -n -o -- needle|target-[0-9]{2} " "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-filename -b -o -- needle|target-[0-9]{2} " "$LOG"
rg -q '^Exact parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 4 file operands \([0-9]+ ms\)\.$' "$PARITY_REPORT"
rg -q '^## context-two-literal-fixed gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^Exact full-line PCRE2 parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 4 file operands [(][0-9]+ ms[)][.]$' "$PARITY_REPORT"
rg -q '^## pcre2 gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## pcre2-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## pcre2-match-only-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## pcre2-match-only-n-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## pcre2-match-only-b-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## pcre2-context-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## pcre2-context-c5-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## regex-context-c5-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## fixed-context-c5-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## fixed-count-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## regex-count-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## regex-match-only-n-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## regex-match-only-b-sparse gg -j1 high-collision$' "$PARITY_REPORT"
rg -q '^## recursive-fixed-match-only gg -j1 recursive match-only$' "$PARITY_REPORT"
rg -q '^## recursive-regex-match-only gg -j1 recursive match-only$' "$PARITY_REPORT"
rg -q '^## recursive-pcre2-match-only gg -j1 recursive match-only$' "$PARITY_REPORT"
rg -q '^Corpus: 2 files, 128 lines, [0-9]+ bytes;' "$PARITY_REPORT"
rg -q '^Search inputs: 2 unique files x 2 path repeats = 4 file arguments per non-traversal mode$' "$PARITY_REPORT"
rg -Fq -- 'Recursive PCRE2 match-only input:' "$PARITY_REPORT"
rg -Fq -- 'Recursive PCRE2 pattern: `needle|target-[0-9][0-9]`' "$PARITY_REPORT"
rg -Fq -- '`-o -P needle|target-[0-9][0-9]`.' "$PARITY_REPORT"
rg -Fq -- 'Fixed-string count: `-c -H -F needle`' "$PARITY_REPORT"
rg -Fq -- 'Default-regex count: `-c -H needle|target-[0-9]{2}`' "$PARITY_REPORT"
parity_lines=$(rg -c '^Exact parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 4 file operands \([0-9]+ ms\)\.$' "$PARITY_REPORT")
if [[ "$parity_lines" -ne 13 ]]; then
    printf 'gprofng wrote %s exact parity results, expected 13 across the specialized modes\n' "$parity_lines" >&2
    exit 1
fi
rg -q '^Exact recursive parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 2 root operands \([0-9]+ ms\)\.$' "$PARITY_REPORT"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-mmap --no-filename -F --only-matching -e needle -e target-42 $RECURSIVE_ROOT $RECURSIVE_ROOT" "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-mmap --no-filename --only-matching -e needle|target-[0-9][0-9] $RECURSIVE_ROOT $RECURSIVE_ROOT" "$LOG"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-mmap --no-filename -o -P needle|target-[0-9][0-9] $RECURSIVE_ROOT $RECURSIVE_ROOT" "$LOG"
recursive_root_occurrences=$(rg -F -o -- "$RECURSIVE_ROOT" "$LOG" | wc -l)
if [[ "$recursive_root_occurrences" -ne 6 ]]; then
    printf 'gprofng received %s recursive fixture roots, expected 6 across the three modes\n' "$recursive_root_occurrences" >&2
    exit 1
fi
recursive_parity_lines=$(rg -c '^Exact recursive parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 2 root operands \([0-9]+ ms\)\.$' "$PARITY_REPORT")
if [[ "$recursive_parity_lines" -ne 3 ]]; then
    printf 'gprofng wrote %s recursive parity results, expected 3\n' "$recursive_parity_lines" >&2
    exit 1
fi
rg -Fq -- 'Default-regex context: `-n -C 5 needle|target-[0-9]{2}`' "$PARITY_REPORT"
rg -Fq -- 'PCRE2 five-line context: `-n -C 5 -P needle|target-[0-9]{2}`' "$PARITY_REPORT"
rg -Fq -- 'PCRE2 match-only: `-o -P needle|target-[0-9]{2}`' "$PARITY_REPORT"
rg -Fq -- 'PCRE2 line-numbered match-only: `-n -o -P needle|target-[0-9]{2}`' "$PARITY_REPORT"
rg -Fq -- 'PCRE2 byte-numbered match-only: `-b -o -P needle|target-[0-9]{2}`' "$PARITY_REPORT"
rg -Fq -- 'Default-regex line-numbered match-only: `-n -o needle|target-[0-9]{2}`' "$PARITY_REPORT"
rg -Fq -- 'Default-regex byte-numbered match-only: `-b -o needle|target-[0-9]{2}`' "$PARITY_REPORT"

CASE_RESET_REPORT="$TASK_TMP/pcre2-case-reset.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$CASE_RESET_REPORT" GRIPGREP_PROFILE_MODES=pcre2-case-reset-sparse \
GRIPGREP_PROFILE_PCRE_PATTERN='(?-i)needle' \
GRIPGREP_PROFILE_FILES=2 GRIPGREP_PROFILE_ROWS_PER_FILE=64 \
GRIPGREP_PROFILE_INPUT_REPEATS=2 GRIPGREP_PROFILE_NEEDLE_EVERY=8 \
GRIPGREP_PROFILE_TARGET_EVERY=0 GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
GRIPGREP_PROFILE_NEAR_PREFIX_TEXT=nexdle \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -Fq -- 'PCRE2 case-reset full-line: `-i -P (?-i)needle`' "$CASE_RESET_REPORT"
rg -q '^Exact PCRE2 case-reset parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 4 file operands \([0-9]+ ms\)\.$' "$CASE_RESET_REPORT"
rg -q '^## pcre2-case-reset-sparse gg -j1 PCRE2 case-reset sparse high-collision$' "$CASE_RESET_REPORT"
rg -Fq -- "$ROOT/build/gg --threads 1 -i -P (?-i)needle " "$LOG"

if GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/pcre2-case-reset-invalid.md" \
    GRIPGREP_PROFILE_MODES=pcre2-case-reset-sparse \
    GRIPGREP_PROFILE_PCRE_PATTERN=needle \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=8 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=2 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/pcre2-case-reset-invalid.stdout" 2> "$TASK_TMP/pcre2-case-reset-invalid.stderr"; then
    printf '%s\n' 'ordinary PCRE2 pattern unexpectedly accepted for case-reset profile mode' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/pcre2-case-reset-invalid.md" ]]; then
    printf 'invalid PCRE2 case-reset profile returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -Fq -- 'pcre2-case-reset-sparse requires the exact `(?-i)needle` pattern' \
    "$TASK_TMP/pcre2-case-reset-invalid.stderr"

if ! FAKE_GPROFNG_COLLECT_STATUS=1 FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/no-match.md" GRIPGREP_PROFILE_MODES=fixed \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    bash "$ROOT/scripts/profile_search_gprofng.sh"; then
    printf '%s\n' 'gprofng collection rejected the expected no-match exit status' >&2
    exit 1
fi
rg -q '^## fixed gg -j1 high-collision$' "$TASK_TMP/no-match.md"

if FAKE_GPROFNG_EMPTY_PROFILE=1 FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/empty.md" GRIPGREP_PROFILE_MODES=fixed \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/empty.stdout" 2> "$TASK_TMP/empty.stderr"; then
    printf '%s\n' 'zero-sample gprofng profile unexpectedly succeeded' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 1 ]]; then
    printf 'zero-sample gprofng profile returned %s, expected 1\n' "$status" >&2
    exit 1
fi
rg -q 'no CPU samples collected for mode fixed' "$TASK_TMP/empty.stderr"
rg -q '^## fixed gg -j1 high-collision$' "$TASK_TMP/empty.md"
rg -q 'Collection and report took [0-9]+ ms' "$TASK_TMP/empty.md"
rg -F -q -- '0.      0.    0.      0.     <Total>' "$TASK_TMP/empty.md"
if find "$TASK_TMP/scratch" -mindepth 1 -print | rg -q .; then
    printf '%s\n' 'failed gprofng profile scratch was not removed' >&2
    exit 1
fi

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid.md" GRIPGREP_PROFILE_MODES=unknown \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    bash "$ROOT/scripts/profile_search_gprofng.sh"; then
    printf '%s\n' 'invalid gprofng profile mode unexpectedly succeeded' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 ]]; then
    printf 'invalid gprofng profile mode returned %s, expected 2\n' "$status" >&2
    exit 1
fi

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/missing-recursive.md" \
    GRIPGREP_PROFILE_MODES='recursive-fixed-match-only recursive-regex-match-only recursive-pcre2-match-only' \
    GRIPGREP_PROFILE_TRAVERSAL_ROOT="$TASK_TMP/missing-recursive" \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/missing-recursive.stdout" 2> "$TASK_TMP/missing-recursive.stderr"; then
    printf '%s\n' 'missing recursive fixture unexpectedly accepted' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/missing-recursive.md" ]]; then
    printf 'missing recursive fixture returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^recursive match-only modes require an existing absolute non-symlink traversal root$' \
    "$TASK_TMP/missing-recursive.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-sparse.md" GRIPGREP_PROFILE_MODES=pcre2-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-sparse.stdout" 2> "$TASK_TMP/invalid-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for pcre2-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-sparse.md" ]]; then
    printf 'invalid sparse PCRE2 workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' "$TASK_TMP/invalid-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-match-only-sparse.md" GRIPGREP_PROFILE_MODES=pcre2-match-only-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-match-only-sparse.stdout" 2> "$TASK_TMP/invalid-match-only-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for pcre2-match-only-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-match-only-sparse.md" ]]; then
    printf 'invalid sparse PCRE2 match-only workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-match-only-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-match-only-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-pattern.md" GRIPGREP_PROFILE_MODES=pcre2-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=1 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 GRIPGREP_PROFILE_PCRE_PATTERN=other \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-pattern.stdout" 2> "$TASK_TMP/invalid-pattern.stderr"; then
    printf '%s\n' 'unrelated pattern unexpectedly accepted for pcre2-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-pattern.md" ]]; then
    printf 'invalid sparse PCRE2 pattern returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-sparse requires the profiled needle/target alternation$' "$TASK_TMP/invalid-pattern.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-context-sparse.md" GRIPGREP_PROFILE_MODES=pcre2-context-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-context-sparse.stdout" 2> "$TASK_TMP/invalid-context-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for pcre2-context-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-context-sparse.md" ]]; then
    printf 'invalid sparse PCRE2-context workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-context-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-context-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-context-c5-sparse.md" GRIPGREP_PROFILE_MODES=pcre2-context-c5-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-context-c5-sparse.stdout" 2> "$TASK_TMP/invalid-context-c5-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for pcre2-context-c5-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-context-c5-sparse.md" ]]; then
    printf 'invalid sparse PCRE2 C5 workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-context-c5-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-context-c5-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-context-pattern.md" GRIPGREP_PROFILE_MODES=pcre2-context-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=1 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 GRIPGREP_PROFILE_PCRE_PATTERN=other \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-context-pattern.stdout" 2> "$TASK_TMP/invalid-context-pattern.stderr"; then
    printf '%s\n' 'unrelated pattern unexpectedly accepted for pcre2-context-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-context-pattern.md" ]]; then
    printf 'invalid sparse PCRE2-context pattern returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-context-sparse requires the profiled needle/target alternation$' \
    "$TASK_TMP/invalid-context-pattern.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-context-c5-pattern.md" GRIPGREP_PROFILE_MODES=pcre2-context-c5-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=1 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 GRIPGREP_PROFILE_PCRE_PATTERN=other \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-context-c5-pattern.stdout" 2> "$TASK_TMP/invalid-context-c5-pattern.stderr"; then
    printf '%s\n' 'unrelated pattern unexpectedly accepted for pcre2-context-c5-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-context-c5-pattern.md" ]]; then
    printf 'invalid sparse PCRE2 C5 pattern returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-context-c5-sparse requires the profiled needle/target alternation$' \
    "$TASK_TMP/invalid-context-c5-pattern.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-match-only-n-sparse.md" GRIPGREP_PROFILE_MODES=pcre2-match-only-n-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-match-only-n-sparse.stdout" 2> "$TASK_TMP/invalid-match-only-n-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for pcre2-match-only-n-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-match-only-n-sparse.md" ]]; then
    printf 'invalid sparse PCRE2 match-only workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-match-only-n-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-match-only-n-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-match-only-n-pattern.md" GRIPGREP_PROFILE_MODES=pcre2-match-only-n-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=1 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 GRIPGREP_PROFILE_PCRE_PATTERN=other \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-match-only-n-pattern.stdout" 2> "$TASK_TMP/invalid-match-only-n-pattern.stderr"; then
    printf '%s\n' 'unrelated pattern unexpectedly accepted for pcre2-match-only-n-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-match-only-n-pattern.md" ]]; then
    printf 'invalid sparse PCRE2 match-only pattern returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-match-only-n-sparse requires the profiled needle/target alternation$' \
    "$TASK_TMP/invalid-match-only-n-pattern.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-match-only-b-sparse.md" GRIPGREP_PROFILE_MODES=pcre2-match-only-b-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-match-only-b-sparse.stdout" 2> "$TASK_TMP/invalid-match-only-b-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for pcre2-match-only-b-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-match-only-b-sparse.md" ]]; then
    printf 'invalid sparse PCRE2 byte match-only workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-match-only-b-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-match-only-b-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-match-only-b-pattern.md" GRIPGREP_PROFILE_MODES=pcre2-match-only-b-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=1 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 GRIPGREP_PROFILE_PCRE_PATTERN=other \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-match-only-b-pattern.stdout" 2> "$TASK_TMP/invalid-match-only-b-pattern.stderr"; then
    printf '%s\n' 'unrelated pattern unexpectedly accepted for pcre2-match-only-b-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-match-only-b-pattern.md" ]]; then
    printf 'invalid sparse PCRE2 byte match-only pattern returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-match-only-b-sparse requires the profiled needle/target alternation$' \
    "$TASK_TMP/invalid-match-only-b-pattern.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-regex-match-only-n-sparse.md" GRIPGREP_PROFILE_MODES=regex-match-only-n-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-regex-match-only-n-sparse.stdout" 2> "$TASK_TMP/invalid-regex-match-only-n-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for regex-match-only-n-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-regex-match-only-n-sparse.md" ]]; then
    printf 'all-miss default-regex line match-only returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^regex-match-only-n-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-regex-match-only-n-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-regex-match-only-b-sparse.md" GRIPGREP_PROFILE_MODES=regex-match-only-b-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-regex-match-only-b-sparse.stdout" 2> "$TASK_TMP/invalid-regex-match-only-b-sparse.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for regex-match-only-b-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-regex-match-only-b-sparse.md" ]]; then
    printf 'all-miss default-regex byte match-only returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^regex-match-only-b-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-regex-match-only-b-sparse.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-regex-context-c5.md" \
    GRIPGREP_PROFILE_MODES=regex-context-c5-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-regex-context-c5.stdout" 2> "$TASK_TMP/invalid-regex-context-c5.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for regex-context-c5-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-regex-context-c5.md" ]]; then
    printf 'invalid sparse regex-context workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^regex-context-c5-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-regex-context-c5.stderr"

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-fixed-context-c5.md" \
    GRIPGREP_PROFILE_MODES=fixed-context-c5-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-fixed-context-c5.stdout" 2> "$TASK_TMP/invalid-fixed-context-c5.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for fixed-context-c5-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-fixed-context-c5.md" ]]; then
    printf 'invalid sparse fixed-context workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^fixed-context-c5-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-fixed-context-c5.stderr"

if GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-fixed-count.md" \
    GRIPGREP_PROFILE_MODES=fixed-count-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-fixed-count.stdout" 2> "$TASK_TMP/invalid-fixed-count.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for fixed-count-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-fixed-count.md" ]]; then
    printf 'invalid sparse fixed-count workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^fixed-count-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-fixed-count.stderr"

if GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-regex-count.md" \
    GRIPGREP_PROFILE_MODES=regex-count-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-regex-count.stdout" 2> "$TASK_TMP/invalid-regex-count.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for regex-count-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-regex-count.md" ]]; then
    printf 'invalid sparse regex-count workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^regex-count-sparse requires needle hits, disabled target-42, and the false-prefix on every other row$' \
    "$TASK_TMP/invalid-regex-count.stderr"

MISS_REPORT="$TASK_TMP/regex-all-miss-with-prefix.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg" \
GRIPGREP_PROFILE_REPORT="$MISS_REPORT" GRIPGREP_PROFILE_MODES=regex-all-miss \
GRIPGREP_PROFILE_FILES=2 GRIPGREP_PROFILE_ROWS_PER_FILE=64 \
GRIPGREP_PROFILE_INPUT_REPEATS=2 GRIPGREP_PROFILE_NEEDLE_EVERY=0 \
GRIPGREP_PROFILE_TARGET_EVERY=0 GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
GRIPGREP_PROFILE_NEAR_PREFIX_TEXT=nexxxxxx \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -q '^Exact all-miss parity preflight: gg, rg, and GNU grep matched 0 stdout bytes, empty stderr, and exit status 1 across the same 4 file operands \([0-9]+ ms\)\.$' \
    "$MISS_REPORT"
rg -q '^Corpus: 2 files, 128 lines, [0-9]+ bytes; `nexxxxxx` false-prefix token on 128 rows; warm cache\.$' "$MISS_REPORT"
rg -q '^## regex-all-miss gg -j1 all-miss full-line default-regex$' "$MISS_REPORT"
rg -Fq -- "$ROOT/build/gg --threads 1 --no-mmap -- needle|target-[0-9]{2} " "$LOG"

RECURSIVE_MISS_ROOT="$TASK_TMP/recursive-miss-fixture"
mkdir -p "$RECURSIVE_MISS_ROOT/nested"
printf '%s\n' nexxxxxx > "$RECURSIVE_MISS_ROOT/nested/miss.log"
RECURSIVE_MISS_REPORT="$TASK_TMP/recursive-miss.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" \
GRIPGREP_PROFILE_BINARY="$ROOT/build/gg-pcre2" \
GRIPGREP_PROFILE_REPORT="$RECURSIVE_MISS_REPORT" \
GRIPGREP_PROFILE_MODES=recursive-pcre2-match-only \
GRIPGREP_PROFILE_TRAVERSAL_ROOT="$RECURSIVE_MISS_ROOT" \
GRIPGREP_PROFILE_TRAVERSAL_REPEATS=2 \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -q '^Exact recursive parity preflight: gg, rg, and GNU grep matched 0 stdout bytes, empty stderr, and exit status 1 across the same 2 root operands \([0-9]+ ms\)\.$' \
    "$RECURSIVE_MISS_REPORT"
rg -q '^Recursive PCRE2 match-only input:' "$RECURSIVE_MISS_REPORT"
rg -q '^## recursive-pcre2-match-only gg -j1 all-miss recursive$' "$RECURSIVE_MISS_REPORT"
if rg -q '^Corpus:|^Search inputs:' "$RECURSIVE_MISS_REPORT"; then
    printf '%s\n' 'recursive-only report included unused generated-corpus metadata' >&2
    exit 1
fi

PCRE_COUNT_REPORT="$TASK_TMP/pcre2-digit-pair-count.md"
FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" \
GRIPGREP_PROFILE_BINARY="$ROOT/build/gg-pcre2" \
GRIPGREP_PROFILE_REPORT="$PCRE_COUNT_REPORT" \
GRIPGREP_PROFILE_MODES=pcre2-digit-pair-count-sparse \
GRIPGREP_PROFILE_FILES=2 GRIPGREP_PROFILE_ROWS_PER_FILE=64 \
GRIPGREP_PROFILE_INPUT_REPEATS=2 GRIPGREP_PROFILE_NEEDLE_EVERY=0 \
GRIPGREP_PROFILE_TARGET_EVERY=8 GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 \
GRIPGREP_PROFILE_NEAR_PREFIX_TEXT=target-4x \
GRIPGREP_PROFILE_PCRE_PATTERN='target-[0-9]{2}' \
bash "$ROOT/scripts/profile_search_gprofng.sh"
rg -q '^PCRE2 digit-pair count: `-c -H -P target-\[0-9\]\{2\}`$' "$PCRE_COUNT_REPORT"
rg -q '^Corpus: 2 files, 128 lines, [0-9]+ bytes; `target-4x` false-prefix token on 112 rows; warm cache\.$' "$PCRE_COUNT_REPORT"
rg -q '^Exact parity preflight: gg, rg, and GNU grep matched [0-9]+ stdout bytes, empty stderr, and exit status 0 across the same 4 file operands \([0-9]+ ms\)\.$' "$PCRE_COUNT_REPORT"
rg -q '^## pcre2-digit-pair-count-sparse gg -j1 high-collision$' "$PCRE_COUNT_REPORT"
rg -Fq -- "$ROOT/build/gg-pcre2 --threads 1 -c -H -P target-[0-9]{2} " "$LOG"

if GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY="$ROOT/build/gg-pcre2" \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid-pcre2-digit-pair-count.md" \
    GRIPGREP_PROFILE_MODES=pcre2-digit-pair-count-sparse \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=8 \
    GRIPGREP_PROFILE_NEEDLE_EVERY=0 GRIPGREP_PROFILE_TARGET_EVERY=0 \
    GRIPGREP_PROFILE_NEAR_PREFIX_EVERY=1 GRIPGREP_PROFILE_NEAR_PREFIX_TEXT=target-4x \
    GRIPGREP_PROFILE_PCRE_PATTERN='target-[0-9]{2}' \
    bash "$ROOT/scripts/profile_search_gprofng.sh" \
    > "$TASK_TMP/invalid-pcre2-digit-pair-count.stdout" \
    2> "$TASK_TMP/invalid-pcre2-digit-pair-count.stderr"; then
    printf '%s\n' 'all-miss workload unexpectedly accepted for pcre2-digit-pair-count-sparse' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 || -e "$TASK_TMP/invalid-pcre2-digit-pair-count.md" ]]; then
    printf 'invalid sparse PCRE2 digit-pair count workload returned %s or wrote a report; expected exit 2 with no report\n' "$status" >&2
    exit 1
fi
rg -q '^pcre2-digit-pair-count-sparse requires target hits, disabled needle, and the target-4x false-prefix on every non-hit row$' \
    "$TASK_TMP/invalid-pcre2-digit-pair-count.stderr"

printf '%s\n' 'gprofng profile workflow validation passed'
