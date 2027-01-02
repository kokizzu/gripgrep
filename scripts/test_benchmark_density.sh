#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=${1:-"$ROOT/build/gg"}
bash -n "$ROOT/scripts/benchmark.sh" "$ROOT/scripts/benchmark-compare.sh" \
    "$ROOT/scripts/benchmark-native-compiler.sh" "$ROOT/scripts/benchmark_inline_level.sh" "$0"
exact_ref_plan=$(make -s -n -C "$ROOT" benchmark-compare \
    BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD)
if ! rg -F -q 'BENCH_CURRENT_BINARY="" BENCH_CURRENT_REF="HEAD"' <<< "$exact_ref_plan"; then
    printf 'exact-ref benchmark plan also selected a prebuilt current binary:\n%s\n' \
        "$exact_ref_plan" >&2
    exit 1
fi
if conflicting_ref=$(make -s -o build-main -C "$ROOT" benchmark-compare \
    BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD BENCH_CURRENT_BINARY="$BIN" 2>&1); then
    printf 'benchmark accepted both BENCH_CURRENT_REF and BENCH_CURRENT_BINARY\n' >&2
    exit 1
fi
if ! rg -F -q 'set BENCH_CURRENT_REF or BENCH_CURRENT_BINARY, not both' <<< "$conflicting_ref"; then
    printf 'benchmark rejected both candidate selectors for an unexpected reason:\n%s\n' \
        "$conflicting_ref" >&2
    exit 1
fi
line_buffered_plan=$(make -s -n -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_LINE_BUFFERED=1)
if ! rg -F -q 'GRIPGREP_BENCH_LINE_BUFFERED="1"' <<< "$line_buffered_plan"; then
    printf 'benchmark target dropped the line-buffered setting:\n%s\n' "$line_buffered_plan" >&2
    exit 1
fi
line_buffered_compare_plan=$(make -s -n -C "$ROOT" benchmark-compare \
    BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD BENCH_LINE_BUFFERED=1)
if ! rg -F -q 'BENCH_LINE_BUFFERED="1"' <<< "$line_buffered_compare_plan"; then
    printf 'benchmark-compare target dropped the line-buffered setting:\n%s\n' \
        "$line_buffered_compare_plan" >&2
    exit 1
fi
context_regex_plan=$(make -s -n -C "$ROOT" benchmark BENCH_CONTEXT_REGEX=1)
if ! rg -F -q 'GRIPGREP_BENCH_CONTEXT_REGEX="1"' <<< "$context_regex_plan"; then
    printf 'benchmark target dropped the regex-context setting:\n%s\n' \
        "$context_regex_plan" >&2
    exit 1
fi
context_regex_compare_plan=$(make -s -n -C "$ROOT" benchmark-compare \
    BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD BENCH_CONTEXT_REGEX=1)
if ! rg -F -q 'BENCH_CONTEXT_REGEX="1"' <<< "$context_regex_compare_plan"; then
    printf 'benchmark-compare target dropped the regex-context setting:\n%s\n' \
        "$context_regex_compare_plan" >&2
    exit 1
fi
context_pcre_plan=$(make -s -p -n -C "$ROOT" benchmark BENCH_CONTEXT_PCRE=1)
if ! rg -F -q 'GRIPGREP_BENCH_CONTEXT_PCRE = $(BENCH_CONTEXT_PCRE)' <<< "$context_pcre_plan"; then
    printf 'benchmark target dropped the PCRE2-context setting:\n%s\n' \
        "$context_pcre_plan" >&2
    exit 1
fi
context_pcre_compare_plan=$(make -s -p -n -C "$ROOT" benchmark-compare \
    BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD BENCH_CONTEXT_PCRE=1)
if ! rg -F -q 'BENCH_CONTEXT_PCRE = 1' <<< "$context_pcre_compare_plan"; then
    printf 'benchmark-compare target dropped the PCRE2-context setting:\n%s\n' \
        "$context_pcre_compare_plan" >&2
    exit 1
fi
context_pcre_case_reset_plan=$(make -s -p -n -C "$ROOT" benchmark \
    BENCH_CONTEXT_PCRE=1 BENCH_CONTEXT_PCRE_PATTERN='(?-i)needle' \
    BENCH_CONTEXT_PCRE_IGNORE_CASE=1)
if ! rg -F -q 'BENCH_CONTEXT_PCRE_PATTERN = (?-i)needle' <<< "$context_pcre_case_reset_plan" \
    || ! rg -F -q 'BENCH_CONTEXT_PCRE_IGNORE_CASE = 1' <<< "$context_pcre_case_reset_plan" \
    || ! rg -F -q 'GRIPGREP_BENCH_CONTEXT_PCRE_PATTERN = $(BENCH_CONTEXT_PCRE_PATTERN)' <<< "$context_pcre_case_reset_plan" \
    || ! rg -F -q 'GRIPGREP_BENCH_CONTEXT_PCRE_IGNORE_CASE = $(BENCH_CONTEXT_PCRE_IGNORE_CASE)' <<< "$context_pcre_case_reset_plan"; then
    printf 'benchmark target dropped the PCRE2 case-reset settings:\n%s\n' \
        "$context_pcre_case_reset_plan" >&2
    exit 1
fi
context_pcre_case_reset_compare_plan=$(make -s -p -n -C "$ROOT" benchmark-compare \
    BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD BENCH_CONTEXT_PCRE=1 \
    BENCH_CONTEXT_PCRE_PATTERN='(?-i)needle' BENCH_CONTEXT_PCRE_IGNORE_CASE=1)
if ! rg -F -q 'BENCH_CONTEXT_PCRE_PATTERN = (?-i)needle' <<< "$context_pcre_case_reset_compare_plan" \
    || ! rg -F -q 'BENCH_CONTEXT_PCRE_IGNORE_CASE = 1' <<< "$context_pcre_case_reset_compare_plan"; then
    printf 'benchmark-compare target dropped the PCRE2 case-reset settings:\n%s\n' \
        "$context_pcre_case_reset_compare_plan" >&2
    exit 1
fi
context_pcre_default_compare_plan=$(make -s -n -C "$ROOT" benchmark-compare BENCH_CONTEXT_PCRE=1)
if ! rg -F -q 'scripts/gripgrep.sh build ' <<< "$context_pcre_default_compare_plan"; then
    printf 'PCRE2-context comparison did not build the candidate helper artifacts:\n%s\n' \
        "$context_pcre_default_compare_plan" >&2
    exit 1
fi
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-benchmark-density.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

noisy_regex_binary="$TASK_TMP/noisy-regex-gg"
cat > "$noisy_regex_binary" <<'NOISY_GG'
#!/usr/bin/env bash
set -u
if "$GRIPGREP_REAL_BINARY" "$@"; then
    status=0
else
    status=$?
fi
for arg in "$@"; do
    if [[ "$arg" == 'needle|target-[0-9]{2}' ]]; then
        printf '%s\n' 'injected regex stderr' >&2
        break
    fi
done
exit "$status"
NOISY_GG
chmod 700 "$noisy_regex_binary"
if GRIPGREP_REAL_BINARY="$BIN" make -C "$ROOT" benchmark \
    BENCH_BINARY="$noisy_regex_binary" BENCH_REPORT="$TASK_TMP/noisy-regex.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=20 BENCH_NEEDLE_EVERY=2 BENCH_TARGET_EVERY=0 \
    > "$TASK_TMP/noisy-regex.log" 2>&1; then
    printf 'benchmark accepted injected stderr from a default-regex search\n' >&2
    exit 1
fi
if ! rg -F -q 'regex gg single-thread search wrote unexpected stderr' "$TASK_TMP/noisy-regex.log"; then
    printf 'benchmark rejected injected regex stderr for an unexpected reason:\n' >&2
    cat "$TASK_TMP/noisy-regex.log" >&2
    exit 1
fi

run_case() {
    local label="$1" needle_every="$2" target_every="$3" fixed_expected="$4"
    local regex_expected="${5:-$fixed_expected}" files="${6:-2}" rows="${7:-202}"
    local near_prefix_every="${8:-0}" ripgrep_threads="${9:-}"
    local context_line_numbers="${10:-1}"
    local mmap="${11:-0}"
    local context_lines="${12:-1}"
    local text_mode="${13:-0}"
    local near_prefix_text="${14:-nexxxxxx}"
    local context_threads="${15:-4}"
    local color_mode="${16:-never}"
    local threads="${17:-4}"
    local line_buffered="${18:-0}"
    local context_regex="${19:-0}"
    local context_pcre="${20:-0}"
    local context_pcre_pattern="${21:-}"
    local context_pcre_ignore_case="${22:-0}"
    local report="$TASK_TMP/$label.md" log="$TASK_TMP/$label.log"
    local sink=null
    if [[ "$label" == sparse ]]; then sink=file; fi
    if ! make -C "$ROOT" benchmark BENCH_SINK="$sink" \
        BENCH_BINARY="$BIN" BENCH_REPORT="$report" \
        BENCH_THREADS="$threads" BENCH_CONTEXT_THREADS="$context_threads" \
        BENCH_FILES="$files" BENCH_ROWS_PER_FILE="$rows" \
        BENCH_NEEDLE_EVERY="$needle_every" BENCH_TARGET_EVERY="$target_every" \
        BENCH_NEAR_PREFIX_EVERY="$near_prefix_every" BENCH_RIPGREP_THREADS="$ripgrep_threads" \
        BENCH_NEAR_PREFIX_TEXT="$near_prefix_text" \
        BENCH_CONTEXT_LINE_NUMBERS="$context_line_numbers" BENCH_CONTEXT_LINES="$context_lines" \
        BENCH_MMAP="$mmap" BENCH_TEXT="$text_mode" BENCH_COLOR="$color_mode" \
        BENCH_LINE_BUFFERED="$line_buffered" BENCH_CONTEXT_REGEX="$context_regex" \
        BENCH_CONTEXT_PCRE="$context_pcre" BENCH_CONTEXT_PCRE_PATTERN="$context_pcre_pattern" \
        BENCH_CONTEXT_PCRE_IGNORE_CASE="$context_pcre_ignore_case" \
        > "$log" 2>&1; then
        cat "$log" >&2
        return 1
    fi
    if ! rg -F -q "Fixed search matched $fixed_expected lines; regex search matched $regex_expected" "$report"; then
        printf 'benchmark %s did not report %s fixed and %s regex matches:\n' \
            "$label" "$fixed_expected" "$regex_expected" >&2
        rg -n 'Fixed search matched' "$report" >&2 || true
        return 1
    fi
    if ! rg -F -q 'Fixed and regex parity: sorted stdout matched byte-for-byte; stderr was empty; exit statuses matched across tools.' "$report"; then
        printf 'benchmark %s omitted fixed/regex stderr and status parity evidence:\n' "$label" >&2
        rg -n 'Fixed and regex parity' "$report" >&2 || true
        return 1
    fi
    rg -Fxq "Timed output sink: $sink" "$report" || {
        printf 'wrong benchmark output sink for %s\n' "$label" >&2
        return 1
    }
    local expected_line_number_text=enabled
    if [[ "$context_line_numbers" == 0 ]]; then expected_line_number_text=disabled; fi
    local expected_context_pattern=fixed
    if [[ "$context_regex" == 1 ]]; then expected_context_pattern=regex; fi
    if [[ "$context_pcre" == 1 ]]; then expected_context_pattern=PCRE2; fi
    if ! rg -F -q "Context mode used \`-C $context_lines\` with the $expected_context_pattern pattern; line numbers were $expected_line_number_text." "$report"; then
        printf 'benchmark %s did not report %s context mode with line numbers %s:\n' \
            "$label" "$expected_context_pattern" "$expected_line_number_text" >&2
        rg -n 'Context mode used' "$report" >&2 || true
        return 1
    fi
    if [[ "$context_pcre_ignore_case" == 1 ]] \
        && ! rg -F -q "PCRE2 context pattern \`$context_pcre_pattern\` used command-line -i enabled." "$report"; then
        printf 'benchmark %s did not record its PCRE2 case-reset settings:\n' "$label" >&2
        rg -n 'PCRE2 context pattern' "$report" >&2 || true
        return 1
    fi
    if ! rg -F -q "Context (-C $context_lines): grip/gg default (uses -j" "$report"; then
        printf 'benchmark %s omitted the automatic context timing row:\n' "$label" >&2
        rg -n 'Context.*grip/gg' "$report" >&2 || true
        return 1
    fi
    local expected_context_threads="$context_threads"
    if [[ "$line_buffered" == 1 ]]; then expected_context_threads=1; fi
    if ! rg -F -q "debug output confirmed $expected_context_threads" "$report" \
        || ! rg -F -q 'threads for the explicit request' "$report"; then
        printf 'benchmark %s did not report %s context workers:\n' "$label" "$expected_context_threads" >&2
        rg -n 'debug output confirmed|explicit request' "$report" >&2 || true
        return 1
    fi
    if (( near_prefix_every > 0 )); then
        local expected_near_prefix_rows=$(((files * rows + near_prefix_every - 1) / near_prefix_every))
        if ! rg -F -q "False-prefix collision rows: $expected_near_prefix_rows" "$report"; then
            printf 'benchmark %s did not report %s false-prefix collision rows:\n' \
                "$label" "$expected_near_prefix_rows" >&2
            rg -n 'False-prefix collision rows' "$report" >&2 || true
            return 1
        fi
        if ! rg -F -q "false-prefix \`$near_prefix_text\` every $near_prefix_every lines" "$report"; then
            printf 'benchmark %s did not report false-prefix token %s:\n' \
                "$label" "$near_prefix_text" >&2
            rg -n 'false-prefix' "$report" >&2 || true
            return 1
        fi
    fi
    if [[ -n "$ripgrep_threads" ]] && ! rg -F -q "ripgrep used --threads $ripgrep_threads" "$report"; then
        printf 'benchmark %s did not report ripgrep thread count %s:\n' \
            "$label" "$ripgrep_threads" >&2
        rg -n 'ripgrep used --threads' "$report" >&2 || true
        return 1
    fi
    if [[ "$mmap" == 1 ]] && ! rg -F -q 'The `--mmap` option was enabled for grip/gg and ripgrep.' "$report"; then
        printf 'benchmark %s did not report mmap mode:\n' "$label" >&2
        rg -n 'mmap option' "$report" >&2 || true
        return 1
    fi
    local expected_binary_mode='enabled (default)'
    if [[ "$text_mode" == 1 ]]; then expected_binary_mode='disabled (text mode)'; fi
    if ! rg -F -q "Binary handling mode: $expected_binary_mode." "$report"; then
        printf 'benchmark %s did not report binary handling mode %s:\n' \
            "$label" "$expected_binary_mode" >&2
        rg -n 'Binary handling mode' "$report" >&2 || true
        return 1
    fi
    if [[ "$color_mode" == always ]] && ! rg -F -q 'Color mode: always.' "$report"; then
        printf 'benchmark %s did not report forced color mode:\n' "$label" >&2
        rg -n 'Color mode' "$report" >&2 || true
        return 1
    fi
    local expected_line_buffering=disabled
    if [[ "$line_buffered" == 1 ]]; then expected_line_buffering=enabled; fi
    if ! rg -F -q "Line-buffered mode: $expected_line_buffering." "$report"; then
        printf 'benchmark %s did not report line-buffered mode %s:\n' \
            "$label" "$expected_line_buffering" >&2
        rg -n 'Line-buffered mode' "$report" >&2 || true
        return 1
    fi
}

run_case sparse 101 251 4 5
run_case dense 2 0 202
run_case every-line 1 0 404
run_case split-boundary 101 0 3 3 2 200
run_case no-matches 0 0 0 0 2 202
run_case prefix-collisions 0 0 0 0 2 202 1
run_case equal-ripgrep-threads 3 7 20 26 2 30 0 1
run_case metadata-free-context 101 251 4 5 2 202 0 1 0
run_case multi-line-context 101 251 4 5 2 202 0 "" 1 0 5
run_case mmap-enabled 101 251 4 5 2 202 0 "" 1 1
run_case line-buffered 3 7 20 26 2 30 0 "" 1 0 1 0 nexxxxxx 4 never 4 1
run_case text-mode 3 7 20 26 2 30 0 "" 1 0 1 1
run_case pair-overflow 0 0 0 0 2 30000 1 "" 1 0 1 0 dldldl
run_case separate-context-workers 101 251 4 5 2 202 0 "" 1 0 1 0 nexxxxxx 2
run_case forced-color 2 0 202 202 2 202 0 1 1 0 1 0 nexxxxxx 1 always 1
run_case regex-context 101 251 4 5 2 202 0 1 0 0 1 0 nexxxxxx 4 never 4 0 1
run_case target-only-regex-context 0 7 0 57 2 202 0 1 1 0 1 0 nexxxxxx 4 never 4 0 1
run_case sparse-pcre2-context 128 0 4 4 2 256 0 "" 1 0 1 0 nexxxxxx 4 never 4 0 0 1
run_case pcre2-leading-case-reset 128 0 4 4 2 256 0 "" 1 0 1 0 nexxxxxx 1 never 4 0 0 1 '(?-i)needle' 1

count_report="$TASK_TMP/count-only.md"
if ! make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$count_report" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_NEEDLE_EVERY=101 \
    BENCH_TARGET_EVERY=251 BENCH_COUNT_ONLY=1 > "$TASK_TMP/count-only.log" 2>&1; then
    cat "$TASK_TMP/count-only.log" >&2
    exit 1
fi
if ! rg -F -q 'Count-only fixed and regex output verified across tools' "$count_report"; then
    printf 'benchmark did not report count-only output parity:\n' >&2
    rg -n 'Count-only|count-only' "$count_report" >&2 || true
    exit 1
fi
if rg -F -q 'simple_search_fast_path: command not found' "$TASK_TMP/count-only.log"; then
    printf 'benchmark emitted a shell error while writing the count-only report:\n' >&2
    rg -F 'simple_search_fast_path: command not found' "$TASK_TMP/count-only.log" >&2
    exit 1
fi
if ! rg -F -q 'timings include matching, per-file' "$count_report"; then
    printf 'benchmark count-only report omitted the matching and aggregation note:\n' >&2
    rg -n 'Count-only is a separate|timings include matching' "$count_report" >&2 || true
    exit 1
fi

if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_NEEDLE_EVERY=-1 \
    > "$TASK_TMP/invalid.log" 2>&1; then
    printf 'benchmark accepted a negative match interval\n' >&2
    exit 1
fi
rg -F -q 'invalid benchmark match interval: -1' "$TASK_TMP/invalid.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-threads.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_RIPGREP_THREADS=0 \
    > "$TASK_TMP/invalid-threads.log" 2>&1; then
    printf 'benchmark accepted a zero ripgrep thread count\n' >&2
    exit 1
fi
rg -F -q 'invalid ripgrep benchmark thread count: 0' "$TASK_TMP/invalid-threads.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-context-mode.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_CONTEXT_LINE_NUMBERS=yes \
    > "$TASK_TMP/invalid-context-mode.log" 2>&1; then
    printf 'benchmark accepted an invalid context line-number setting\n' >&2
    exit 1
fi
rg -F -q 'invalid context line-number setting: yes' "$TASK_TMP/invalid-context-mode.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-context-lines.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_CONTEXT_LINES=0 \
    > "$TASK_TMP/invalid-context-lines.log" 2>&1; then
    printf 'benchmark accepted a zero context line count\n' >&2
    exit 1
fi
rg -F -q 'invalid context line count: 0' "$TASK_TMP/invalid-context-lines.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-context-regex.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_CONTEXT_REGEX=yes \
    > "$TASK_TMP/invalid-context-regex.log" 2>&1; then
    printf 'benchmark accepted an invalid context regex setting\n' >&2
    exit 1
fi
rg -F -q 'invalid context regex setting: yes' "$TASK_TMP/invalid-context-regex.log"
if make -C "$ROOT" benchmark-compare BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD \
    BENCH_CONTEXT_REGEX=yes > "$TASK_TMP/invalid-context-regex-compare.log" 2>&1; then
    printf 'benchmark-compare accepted an invalid context regex setting\n' >&2
    exit 1
fi
rg -F -q 'invalid context regex setting: yes' "$TASK_TMP/invalid-context-regex-compare.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-context-pcre.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_CONTEXT_PCRE=yes \
    > "$TASK_TMP/invalid-context-pcre.log" 2>&1; then
    printf 'benchmark accepted an invalid PCRE2-context setting\n' >&2
    exit 1
fi
rg -F -q 'invalid context PCRE2 setting: yes' "$TASK_TMP/invalid-context-pcre.log"
if make -C "$ROOT" benchmark-compare BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD \
    BENCH_CONTEXT_PCRE=yes > "$TASK_TMP/invalid-context-pcre-compare.log" 2>&1; then
    printf 'benchmark-compare accepted an invalid PCRE2-context setting\n' >&2
    exit 1
fi
rg -F -q 'invalid context PCRE2 setting: yes' "$TASK_TMP/invalid-context-pcre-compare.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/conflicting-context-engines.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_CONTEXT_REGEX=1 BENCH_CONTEXT_PCRE=1 \
    > "$TASK_TMP/conflicting-context-engines.log" 2>&1; then
    printf 'benchmark accepted simultaneous regex and PCRE2 context settings\n' >&2
    exit 1
fi
rg -F -q 'context regex and PCRE2 settings are mutually exclusive' "$TASK_TMP/conflicting-context-engines.log"
if make -C "$ROOT" benchmark-compare BENCH_BASELINE_REF=HEAD BENCH_CURRENT_REF=HEAD \
    BENCH_CONTEXT_REGEX=1 BENCH_CONTEXT_PCRE=1 > "$TASK_TMP/conflicting-context-engines-compare.log" 2>&1; then
    printf 'benchmark-compare accepted simultaneous regex and PCRE2 context settings\n' >&2
    exit 1
fi
rg -F -q 'context regex and PCRE2 settings are mutually exclusive' \
    "$TASK_TMP/conflicting-context-engines-compare.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-mmap.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_MMAP=yes \
    > "$TASK_TMP/invalid-mmap.log" 2>&1; then
    printf 'benchmark accepted an invalid mmap setting\n' >&2
    exit 1
fi
rg -F -q 'invalid mmap benchmark setting: yes' "$TASK_TMP/invalid-mmap.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-text.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_TEXT=yes \
    > "$TASK_TMP/invalid-text.log" 2>&1; then
    printf 'benchmark accepted an invalid text-mode setting\n' >&2
    exit 1
fi
rg -F -q 'invalid benchmark text-mode setting: yes' "$TASK_TMP/invalid-text.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-count-only.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_COUNT_ONLY=yes \
    > "$TASK_TMP/invalid-count-only.log" 2>&1; then
    printf 'benchmark accepted an invalid count-only setting\n' >&2
    exit 1
fi
rg -F -q 'invalid count-only benchmark setting: yes' "$TASK_TMP/invalid-count-only.log"
if make -C "$ROOT" benchmark BENCH_BINARY="$BIN" BENCH_REPORT="$TASK_TMP/invalid-color.md" \
    BENCH_FILES=2 BENCH_ROWS_PER_FILE=202 BENCH_COLOR=maybe \
    > "$TASK_TMP/invalid-color.log" 2>&1; then
    printf 'benchmark accepted an invalid color setting\n' >&2
    exit 1
fi
rg -F -q 'invalid benchmark color setting: maybe' "$TASK_TMP/invalid-color.log"
printf 'Benchmark density, count-only parity, fixed/regex/PCRE2 context parity including exact stdout and empty stderr, context metadata and worker overrides, mmap, text mode, and forced-color output passed (sparse, dense, every-line, no matches, false-prefix collisions including pair-overflow density, fixed/regex counts, single- and multi-line context, context line-number modes, independent context worker selection, mmap worker parity, text-mode output parity).\n'
