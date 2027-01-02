#!/usr/bin/env bash
set -euo pipefail
ulimit -c 0

ROOT=$(cd "$(dirname "$0")/.." && pwd)

REPORT=${GRIPGREP_PROFILE_REPORT:-/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-$(date +%Y%m%d-%H%M%S).md}
if [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi
PROFILE_BINARY=${GRIPGREP_PROFILE_BINARY:-$ROOT/build/gg}
GPROFNG_BIN=${GRIPGREP_GPROFNG_BIN:-$(command -v gprofng || true)}
PROFILE_FILES=${GRIPGREP_PROFILE_FILES:-24}
PROFILE_ROWS_PER_FILE=${GRIPGREP_PROFILE_ROWS_PER_FILE:-250000}
PROFILE_INPUT_REPEATS=${GRIPGREP_PROFILE_INPUT_REPEATS:-1}
PROFILE_NEEDLE_EVERY=${GRIPGREP_PROFILE_NEEDLE_EVERY:-0}
PROFILE_TARGET_EVERY=${GRIPGREP_PROFILE_TARGET_EVERY:-0}
PROFILE_NEAR_PREFIX_EVERY=${GRIPGREP_PROFILE_NEAR_PREFIX_EVERY:-1}
PROFILE_NEAR_PREFIX_TEXT=${GRIPGREP_PROFILE_NEAR_PREFIX_TEXT:-nexdle}
PROFILE_MODES=${GRIPGREP_PROFILE_MODES:-fixed regex context pcre2 traversal}
PROFILE_TRAVERSAL_FILES=${GRIPGREP_PROFILE_TRAVERSAL_FILES:-25000}
PROFILE_TRAVERSAL_REPEATS=${GRIPGREP_PROFILE_TRAVERSAL_REPEATS:-1}
PROFILE_TRAVERSAL_ROOT=${GRIPGREP_PROFILE_TRAVERSAL_ROOT:-}
PROFILE_PCRE_PATTERN=${GRIPGREP_PROFILE_PCRE_PATTERN:-'needle|target-[0-9]{2}'}
PROFILE_FIXED_MULTIFOLD_CASE=${GRIPGREP_PROFILE_FIXED_MULTIFOLD_CASE:-sparse}

[[ -x "$PROFILE_BINARY" ]] || { printf 'profile binary is not executable: %s\n' "$PROFILE_BINARY" >&2; exit 2; }
[[ -n "$GPROFNG_BIN" && -x "$GPROFNG_BIN" ]] || { printf '%s\n' 'gprofng is required for sampling profiles' >&2; exit 2; }
[[ ! -e "$REPORT" ]] || { printf 'profile report already exists: %s\n' "$REPORT" >&2; exit 2; }
for value in "$PROFILE_FILES" "$PROFILE_ROWS_PER_FILE" "$PROFILE_INPUT_REPEATS"; do
    [[ "$value" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid gprofng profile count: %s\n' "$value" >&2; exit 2; }
done
for value in "$PROFILE_NEEDLE_EVERY" "$PROFILE_TARGET_EVERY" "$PROFILE_NEAR_PREFIX_EVERY"; do
    [[ "$value" =~ ^(0|[1-9][0-9]*)$ ]] || { printf 'invalid gprofng match interval: %s\n' "$value" >&2; exit 2; }
done
[[ "$PROFILE_NEAR_PREFIX_TEXT" =~ ^[A-Za-z0-9._-]+$ ]] || { printf 'invalid false-prefix token: %s\n' "$PROFILE_NEAR_PREFIX_TEXT" >&2; exit 2; }
valid_modes=''
for mode in $PROFILE_MODES; do
    case "$mode" in fixed|fixed-match-only|fixed-fold-match-only|fixed-fold-numbered-match-only|fixed-multifold|fixed-two-literal-match-only-n|fixed-two-literal-match-only-b|regex|regex-all-miss|regex-count|fixed-count-sparse|regex-count-sparse|pcre2-digit-pair-count-sparse|regex-match-only-nbo|regex-match-only-n-sparse|regex-match-only-b-sparse|context|context-two-literal-fixed|regex-context-c5-sparse|fixed-context-c5-sparse|pcre2|pcre2-sparse|pcre2-case-reset-sparse|pcre2-match-only-sparse|pcre2-match-only-n-sparse|pcre2-match-only-b-sparse|pcre2-context-sparse|pcre2-context-c5-sparse|traversal|recursive-fixed-match-only|recursive-regex-match-only|recursive-pcre2-match-only) ;; *) printf 'invalid gprofng profile mode: %s\n' "$mode" >&2; exit 2 ;; esac
    if [[ " $valid_modes " == *" $mode "* ]]; then
        printf 'duplicate gprofng profile mode: %s\n' "$mode" >&2
        exit 2
    fi
    valid_modes="$valid_modes $mode"
done
[[ -n "$valid_modes" ]] || { printf '%s\n' 'at least one gprofng profile mode is required' >&2; exit 2; }
if [[ " $valid_modes " == *' fixed-multifold '* ]]; then
    [[ "$valid_modes" == ' fixed-multifold' ]] || {
        printf '%s\n' 'fixed-multifold must be profiled by itself because it generates a mode-specific corpus' >&2
        exit 2
    }
    [[ "$PROFILE_FIXED_MULTIFOLD_CASE" == sparse || "$PROFILE_FIXED_MULTIFOLD_CASE" == dense || \
       "$PROFILE_FIXED_MULTIFOLD_CASE" == miss ]] || {
        printf '%s\n' 'fixed-multifold case must be sparse, dense, or miss' >&2
        exit 2
    }
fi
if [[ " $valid_modes " == *' regex-all-miss '* ]]; then
    [[ "$PROFILE_NEEDLE_EVERY" == 0 && "$PROFILE_TARGET_EVERY" == 0 && \
       ( "$PROFILE_NEAR_PREFIX_EVERY" == 0 || \
         ( "$PROFILE_NEAR_PREFIX_EVERY" == 1 && "$PROFILE_NEAR_PREFIX_TEXT" == nexxxxxx ) ) ]] || {
        printf '%s\n' 'regex-all-miss requires needle and target disabled; false-prefix must be disabled or set to nexxxxxx every row' >&2
        exit 2
    }
fi
for sparse_mode in pcre2-sparse pcre2-case-reset-sparse pcre2-match-only-sparse pcre2-match-only-n-sparse pcre2-match-only-b-sparse pcre2-context-sparse pcre2-context-c5-sparse regex-match-only-n-sparse regex-match-only-b-sparse regex-context-c5-sparse fixed-context-c5-sparse fixed-count-sparse regex-count-sparse; do
    if [[ " $valid_modes " != *" $sparse_mode "* ]]; then continue; fi
    [[ "$PROFILE_NEEDLE_EVERY" != 0 && "$PROFILE_TARGET_EVERY" == 0 && "$PROFILE_NEAR_PREFIX_EVERY" == 1 ]] || {
        printf '%s requires needle hits, disabled target-42, and the false-prefix on every other row\n' "$sparse_mode" >&2
        exit 2
    }
    if [[ "$sparse_mode" == pcre2-case-reset-sparse ]]; then
        [[ "$PROFILE_PCRE_PATTERN" == '(?-i)needle' ]] || {
            printf '%s\n' 'pcre2-case-reset-sparse requires the exact `(?-i)needle` pattern' >&2
            exit 2
        }
    elif [[ "$sparse_mode" == pcre2-sparse || "$sparse_mode" == pcre2-match-only-sparse || "$sparse_mode" == pcre2-match-only-n-sparse || "$sparse_mode" == pcre2-match-only-b-sparse || "$sparse_mode" == pcre2-context-sparse || "$sparse_mode" == pcre2-context-c5-sparse ]]; then
        [[ "$PROFILE_PCRE_PATTERN" == 'needle|target-[0-9]{2}' ]] || {
            printf '%s requires the profiled needle/target alternation\n' "$sparse_mode" >&2
            exit 2
        }
    fi
done
if [[ " $valid_modes " == *' pcre2-digit-pair-count-sparse '* ]]; then
    [[ "$PROFILE_NEEDLE_EVERY" == 0 && "$PROFILE_TARGET_EVERY" -gt 1 && \
       "$PROFILE_NEAR_PREFIX_EVERY" == 1 && "$PROFILE_NEAR_PREFIX_TEXT" == target-4x ]] || {
        printf '%s\n' 'pcre2-digit-pair-count-sparse requires target hits, disabled needle, and the target-4x false-prefix on every non-hit row' >&2
        exit 2
    }
    [[ "$PROFILE_PCRE_PATTERN" == 'target-[0-9]{2}' || \
       "$PROFILE_PCRE_PATTERN" == 'target-[0-9][0-9]' ]] || {
        printf '%s\n' 'pcre2-digit-pair-count-sparse requires the supported target digit-pair pattern' >&2
        exit 2
    }
fi
if [[ " $valid_modes " == *' traversal '* ]]; then
    [[ "$PROFILE_TRAVERSAL_FILES" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid gprofng traversal file count: %s\n' "$PROFILE_TRAVERSAL_FILES" >&2; exit 2; }
fi
if [[ " $valid_modes " == *' traversal '* || " $valid_modes " == *' recursive-fixed-match-only '* || " $valid_modes " == *' recursive-regex-match-only '* || " $valid_modes " == *' recursive-pcre2-match-only '* ]]; then
    [[ "$PROFILE_TRAVERSAL_REPEATS" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid gprofng traversal repeat count: %s\n' "$PROFILE_TRAVERSAL_REPEATS" >&2; exit 2; }
fi
if [[ " $valid_modes " == *' recursive-fixed-match-only '* || " $valid_modes " == *' recursive-regex-match-only '* || " $valid_modes " == *' recursive-pcre2-match-only '* ]]; then
    [[ "$PROFILE_TRAVERSAL_ROOT" == /* && -d "$PROFILE_TRAVERSAL_ROOT" && ! -L "$PROFILE_TRAVERSAL_ROOT" ]] || {
        printf '%s\n' 'recursive match-only modes require an existing absolute non-symlink traversal root' >&2
        exit 2
    }
fi

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-gprofng.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
FIXTURE="$TASK_TMP/corpus"
WALK_FIXTURE="$TASK_TMP/walk-corpus"
MULTIFOLD_PATTERN_FILE="$TASK_TMP/fixed-multifold-patterns.txt"
if [[ " $valid_modes " == *' fixed-multifold '* ]]; then
    FIXTURE="$TASK_TMP/fixed-multifold-$PROFILE_FIXED_MULTIFOLD_CASE"
fi
mkdir -p "$FIXTURE" "$(dirname "$REPORT")"
if [[ " $valid_modes " == *' traversal '* ]]; then mkdir -p "$WALK_FIXTURE"; fi

if [[ " $valid_modes " == *' fixed-multifold '* ]]; then
    printf 'needle\ntarget-42\nother-17\n' > "$MULTIFOLD_PATTERN_FILE"
    for ((file_number = 1; file_number <= PROFILE_FILES; file_number++)); do
        printf -v filename 'file-%02d.txt' "$file_number"
        start_row=$(((file_number - 1) * PROFILE_ROWS_PER_FILE))
        awk -v rows="$PROFILE_ROWS_PER_FILE" -v start="$start_row" \
            -v workload="$PROFILE_FIXED_MULTIFOLD_CASE" 'BEGIN {
                for (i = 1; i <= rows; i++) {
                    row = start + i
                    token = ""
                    if (workload == "sparse") {
                        if (row % 101 == 0) token = "NEEDLE"
                        else if (row % 251 == 0) token = "TARGET-42"
                        else if (row % 509 == 0) token = "OTHER-17"
                    } else if (workload == "dense" && row % 2 == 0) {
                        if (row % 6 == 0) token = "NEEDLE"
                        else if (row % 3 == 0) token = "TARGET-42"
                        else token = "OTHER-17"
                    }
                    if (token == "") {
                        if (row % 3 == 0) token = "nexxxxxx"
                        else if (row % 3 == 1) token = "target-4x"
                        else token = "other-1x"
                    }
                    printf "row-%06d %s\n", row, token
                }
            }' > "$FIXTURE/$filename"
    done
else
    for ((file_number = 1; file_number <= PROFILE_FILES; file_number++)); do
        printf -v filename 'file-%02d.txt' "$file_number"
        start_row=$(((file_number - 1) * PROFILE_ROWS_PER_FILE))
        awk -v rows="$PROFILE_ROWS_PER_FILE" -v start_row="$start_row" \
            -v needle_every="$PROFILE_NEEDLE_EVERY" -v target_every="$PROFILE_TARGET_EVERY" \
            -v near_prefix_every="$PROFILE_NEAR_PREFIX_EVERY" \
            -v near_prefix_text="$PROFILE_NEAR_PREFIX_TEXT" \
            -f "$ROOT/scripts/profile_search_corpus.awk" > "$FIXTURE/$filename"
    done
fi
if [[ " $valid_modes " == *' traversal '* ]]; then
    for ((file_number = 1; file_number <= PROFILE_TRAVERSAL_FILES; file_number++)); do
        printf -v filename 'file-%05d.txt' "$file_number"
        : > "$WALK_FIXTURE/$filename"
    done
fi

SOURCE_COMMIT=$(git -C "$ROOT" rev-parse --short HEAD)
if [[ -n "$(git -C "$ROOT" status --porcelain)" ]]; then SOURCE_COMMIT="$SOURCE_COMMIT (dirty worktree)"; fi
profile_bytes=$(wc -c "$FIXTURE"/* | awk 'END { print $1 }')
profile_lines=$((PROFILE_FILES * PROFILE_ROWS_PER_FILE))
if [[ " $valid_modes " == *' fixed-multifold '* ]]; then
    false_prefix_rows=$(awk '$2 == "nexxxxxx" || $2 == "target-4x" || $2 == "other-1x" { count++ } \
        END { print count + 0 }' "$FIXTURE"/*)
else
    false_prefix_rows=$(awk -v near_prefix_text="$PROFILE_NEAR_PREFIX_TEXT" \
        'index($0, " " near_prefix_text) { count++ } END { print count + 0 }' "$FIXTURE"/*)
fi
search_paths=("$FIXTURE"/*)
repeated_search_paths=()
for ((input_repeat = 1; input_repeat <= PROFILE_INPUT_REPEATS; input_repeat++)); do
    repeated_search_paths+=("${search_paths[@]}")
done
multifold_search_paths=()
if [[ " $valid_modes " == *' fixed-multifold '* ]]; then
    for ((file_number = 1; file_number <= PROFILE_FILES; file_number++)); do
        printf -v filename 'file-%02d.txt' "$file_number"
        multifold_search_paths+=("$filename")
    done
fi
repeated_multifold_search_paths=()
for ((input_repeat = 1; input_repeat <= PROFILE_INPUT_REPEATS; input_repeat++)); do
    repeated_multifold_search_paths+=("${multifold_search_paths[@]}")
done
repeated_walk_paths=()
for ((walk_repeat = 1; walk_repeat <= PROFILE_TRAVERSAL_REPEATS; walk_repeat++)); do
    repeated_walk_paths+=("$WALK_FIXTURE")
done
repeated_recursive_roots=()
for ((recursive_repeat = 1; recursive_repeat <= PROFILE_TRAVERSAL_REPEATS; recursive_repeat++)); do
    repeated_recursive_roots+=("$PROFILE_TRAVERSAL_ROOT")
done

run_context_two_literal_parity() {
    local gg_status rg_status grep_status parity_started parity_finished
    local rg_bin grep_bin parity_bytes
    local -a gg_args rg_args grep_args
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf '%s\n' 'ripgrep is required for context profile parity' >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf '%s\n' 'GNU grep is required for context profile parity' >&2; return 2; }
    gg_args=(--threads 1 --no-filename -n -C 1 -F -e needle -e target-42 "${repeated_search_paths[@]}")
    rg_args=(--threads 1 --no-heading --no-filename -n -C 1 -F -e needle -e target-42 "${repeated_search_paths[@]}")
    grep_args=(-h -n -C 1 -F -e needle -e target-42 "${repeated_search_paths[@]}")
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/context-parity.gg.stdout" 2> "$TASK_TMP/context-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/context-parity.rg.stdout" 2> "$TASK_TMP/context-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/context-parity.grep.stdout" 2> "$TASK_TMP/context-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf 'context parity exit statuses differ: gg=%s rg=%s grep=%s\n' \
            "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/context-parity.gg.stderr" || -s "$TASK_TMP/context-parity.rg.stderr" || -s "$TASK_TMP/context-parity.grep.stderr" ]]; then
        printf '%s\n' 'context parity expected empty stderr from gg, rg, and grep' >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/context-parity.gg.stdout" "$TASK_TMP/context-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/context-parity.gg.stdout" "$TASK_TMP/context-parity.grep.stdout"; then
        printf '%s\n' 'context parity stdout differs between gg, rg, and grep' >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/context-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    CONTEXT_PARITY_BYTES=$parity_bytes
    CONTEXT_PARITY_STATUS=$gg_status
    CONTEXT_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_regex_context_c5_parity() {
    local gg_status rg_status grep_status parity_started parity_finished
    local rg_bin grep_bin parity_bytes pattern='needle|target-[0-9]{2}'
    local -a gg_args rg_args grep_args
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf '%s\n' 'ripgrep is required for regex context profile parity' >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf '%s\n' 'GNU grep is required for regex context profile parity' >&2; return 2; }
    gg_args=(--threads 1 --no-filename -n -C 5 -- "$pattern" "${repeated_search_paths[@]}")
    rg_args=(--threads 1 --no-heading --no-filename -n -C 5 -- "$pattern" "${repeated_search_paths[@]}")
    grep_args=(-h -n -C 5 -E -- "$pattern" "${repeated_search_paths[@]}")
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/regex-context-parity.gg.stdout" 2> "$TASK_TMP/regex-context-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/regex-context-parity.rg.stdout" 2> "$TASK_TMP/regex-context-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/regex-context-parity.grep.stdout" 2> "$TASK_TMP/regex-context-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf 'regex context parity exit statuses differ: gg=%s rg=%s grep=%s\n' \
            "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/regex-context-parity.gg.stderr" || -s "$TASK_TMP/regex-context-parity.rg.stderr" || \
          -s "$TASK_TMP/regex-context-parity.grep.stderr" ]]; then
        printf '%s\n' 'regex context parity expected empty stderr from gg, rg, and grep' >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/regex-context-parity.gg.stdout" "$TASK_TMP/regex-context-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/regex-context-parity.gg.stdout" "$TASK_TMP/regex-context-parity.grep.stdout"; then
        printf '%s\n' 'regex context parity stdout differs between gg, rg, and grep' >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/regex-context-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    REGEX_CONTEXT_PARITY_BYTES=$parity_bytes
    REGEX_CONTEXT_PARITY_STATUS=$gg_status
    REGEX_CONTEXT_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_fixed_context_c5_parity() {
    local gg_status rg_status grep_status parity_started parity_finished parity_bytes
    local rg_bin grep_bin
    local -a gg_args rg_args grep_args
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf '%s\n' 'ripgrep is required for fixed context profile parity' >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf '%s\n' 'GNU grep is required for fixed context profile parity' >&2; return 2; }
    gg_args=(--threads 1 --no-filename -n -C 5 -F needle "${repeated_search_paths[@]}")
    rg_args=(--threads 1 --no-heading --no-filename -n -C 5 -F -- needle "${repeated_search_paths[@]}")
    grep_args=(-h -n -C 5 -F -- needle "${repeated_search_paths[@]}")
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/fixed-context-parity.gg.stdout" 2> "$TASK_TMP/fixed-context-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/fixed-context-parity.rg.stdout" 2> "$TASK_TMP/fixed-context-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/fixed-context-parity.grep.stdout" 2> "$TASK_TMP/fixed-context-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf 'fixed context parity exit statuses differ: gg=%s rg=%s grep=%s\n' \
            "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/fixed-context-parity.gg.stderr" || -s "$TASK_TMP/fixed-context-parity.rg.stderr" || \
          -s "$TASK_TMP/fixed-context-parity.grep.stderr" ]]; then
        printf '%s\n' 'fixed context parity expected empty stderr from gg, rg, and grep' >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/fixed-context-parity.gg.stdout" "$TASK_TMP/fixed-context-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/fixed-context-parity.gg.stdout" "$TASK_TMP/fixed-context-parity.grep.stdout"; then
        printf '%s\n' 'fixed context parity stdout differs between gg, rg, and grep' >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/fixed-context-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    FIXED_CONTEXT_PARITY_BYTES=$parity_bytes
    FIXED_CONTEXT_PARITY_STATUS=$gg_status
    FIXED_CONTEXT_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_sparse_count_parity() {
    local matcher="$1" mode_label output_prefix pattern
    local gg_status rg_status grep_status parity_started parity_finished parity_bytes
    local rg_bin grep_bin
    local -a gg_args rg_args grep_args
    case "$matcher" in
        fixed)
            mode_label='fixed count'
            output_prefix='fixed-count-parity'
            gg_args=(--threads 1 -c -H -F needle "${repeated_search_paths[@]}")
            rg_args=(--threads 1 --no-heading --count --with-filename -F -- needle "${repeated_search_paths[@]}")
            grep_args=(-H -c -F -- needle "${repeated_search_paths[@]}")
            ;;
        regex)
            mode_label='regex count'
            output_prefix='regex-count-parity'
            pattern='needle|target-[0-9]{2}'
            gg_args=(--threads 1 -c -H -- "$pattern" "${repeated_search_paths[@]}")
            rg_args=(--threads 1 --no-heading --count --with-filename -- "$pattern" "${repeated_search_paths[@]}")
            grep_args=(-H -c -E -- "$pattern" "${repeated_search_paths[@]}")
            ;;
        pcre2)
            mode_label='PCRE2 digit-pair count'
            output_prefix='pcre2-digit-pair-count-parity'
            pattern="$PROFILE_PCRE_PATTERN"
            gg_args=(--threads 1 -c -H -P "$pattern" "${repeated_search_paths[@]}")
            rg_args=(--threads 1 --no-heading --count --with-filename -P -- "$pattern" "${repeated_search_paths[@]}")
            grep_args=(-H -c -P -e "$pattern" "${repeated_search_paths[@]}")
            ;;
        *)
            printf 'invalid sparse count parity mode: %s\n' "$matcher" >&2
            return 2
            ;;
    esac
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf 'ripgrep is required for %s profile parity\n' "$mode_label" >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf 'GNU grep is required for %s profile parity\n' "$mode_label" >&2; return 2; }
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/$output_prefix.gg.stdout" 2> "$TASK_TMP/$output_prefix.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/$output_prefix.rg.stdout" 2> "$TASK_TMP/$output_prefix.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/$output_prefix.grep.stdout" 2> "$TASK_TMP/$output_prefix.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf '%s parity exit statuses differ: gg=%s rg=%s grep=%s\n' \
            "$mode_label" "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/$output_prefix.gg.stderr" || -s "$TASK_TMP/$output_prefix.rg.stderr" || \
          -s "$TASK_TMP/$output_prefix.grep.stderr" ]]; then
        printf '%s parity expected empty stderr from gg, rg, and grep\n' "$mode_label" >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/$output_prefix.gg.stdout" "$TASK_TMP/$output_prefix.rg.stdout" || \
       ! cmp -s "$TASK_TMP/$output_prefix.gg.stdout" "$TASK_TMP/$output_prefix.grep.stdout"; then
        printf '%s parity stdout differs between gg, rg, and grep\n' "$mode_label" >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/$output_prefix.gg.stdout")
    parity_finished=$(date +%s%N)
    SPARSE_COUNT_PARITY_BYTES=$parity_bytes
    SPARSE_COUNT_PARITY_STATUS=$gg_status
    SPARSE_COUNT_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_pcre2_sparse_parity() {
    local context_lines="${1:-0}" match_only_prefix="${2:-}" mode_label="${3:-sparse PCRE2}" ignore_case="${4:-0}"
    local gg_status rg_status grep_status parity_started parity_finished
    local rg_bin grep_bin parity_bytes
    local -a gg_args rg_args grep_args
    if [[ "$context_lines" != 0 ]]; then
        mode_label='sparse PCRE2-context'
        if [[ "$context_lines" != 1 ]]; then mode_label="sparse PCRE2-context C$context_lines"; fi
        gg_args=(--threads 1 --no-filename -n -C "$context_lines" -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        rg_args=(--threads 1 --no-heading --no-filename -n -C "$context_lines" -P -- "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        grep_args=(-h -n -C "$context_lines" -P -e "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
    elif [[ "$match_only_prefix" == n ]]; then
        mode_label='sparse PCRE2 P-no match-only'
        gg_args=(--threads 1 --no-filename -n -o -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        rg_args=(--threads 1 --no-heading --no-filename -n -o -P -- "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        grep_args=(-h -n -o -P -e "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
    elif [[ "$match_only_prefix" == o ]]; then
        mode_label='sparse PCRE2 P-o match-only'
        gg_args=(--threads 1 --no-filename -o -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        rg_args=(--threads 1 --no-heading --no-filename -o -P -- "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        grep_args=(-h -o -P -e "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
    elif [[ "$match_only_prefix" == b ]]; then
        mode_label='sparse PCRE2 P-bo match-only'
        gg_args=(--threads 1 --no-filename -b -o -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        rg_args=(--threads 1 --no-heading --no-filename -b -o -P -- "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        grep_args=(-h -b -o -P -e "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
    else
        gg_args=(--threads 1 -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        rg_args=(--threads 1 -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
        grep_args=(-P -e "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}")
    fi
    if [[ "$ignore_case" == 1 ]]; then
        gg_args=(-i "${gg_args[@]}")
        rg_args=(-i "${rg_args[@]}")
        grep_args=(-i "${grep_args[@]}")
    fi
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf 'ripgrep is required for %s profile parity\n' "$mode_label" >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf 'GNU grep is required for %s profile parity\n' "$mode_label" >&2; return 2; }
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/pcre2-parity.gg.stdout" 2> "$TASK_TMP/pcre2-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/pcre2-parity.rg.stdout" 2> "$TASK_TMP/pcre2-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/pcre2-parity.grep.stdout" 2> "$TASK_TMP/pcre2-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf '%s parity exit statuses differ: gg=%s rg=%s grep=%s\n' \
            "$mode_label" "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/pcre2-parity.gg.stderr" || -s "$TASK_TMP/pcre2-parity.rg.stderr" || -s "$TASK_TMP/pcre2-parity.grep.stderr" ]]; then
        printf '%s parity expected empty stderr from gg, rg, and grep\n' "$mode_label" >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/pcre2-parity.gg.stdout" "$TASK_TMP/pcre2-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/pcre2-parity.gg.stdout" "$TASK_TMP/pcre2-parity.grep.stdout"; then
        printf '%s parity stdout differs between gg, rg, and grep\n' "$mode_label" >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/pcre2-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    PCRE2_PARITY_BYTES=$parity_bytes
    PCRE2_PARITY_STATUS=$gg_status
    PCRE2_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_regex_match_only_sparse_parity() {
    local prefix_mode="$1" mode_label pattern='needle|target-[0-9]{2}'
    local gg_status rg_status grep_status parity_started parity_finished parity_bytes
    local rg_bin grep_bin
    local -a gg_args rg_args grep_args
    case "$prefix_mode" in
        n)
            mode_label='sparse default-regex R-no match-only'
            gg_args=(--threads 1 --no-filename -n -o -- "$pattern" "${repeated_search_paths[@]}")
            rg_args=(--threads 1 --no-heading --no-filename -n -o -- "$pattern" "${repeated_search_paths[@]}")
            grep_args=(-h -n -o -E -e "$pattern" "${repeated_search_paths[@]}")
            ;;
        b)
            mode_label='sparse default-regex R-bo match-only'
            gg_args=(--threads 1 --no-filename -b -o -- "$pattern" "${repeated_search_paths[@]}")
            rg_args=(--threads 1 --no-heading --no-filename -b -o -- "$pattern" "${repeated_search_paths[@]}")
            grep_args=(-h -b -o -E -e "$pattern" "${repeated_search_paths[@]}")
            ;;
        *)
            printf 'invalid sparse default-regex match-only prefix: %s\n' "$prefix_mode" >&2
            return 2
            ;;
    esac
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf 'ripgrep is required for %s profile parity\n' "$mode_label" >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf 'GNU grep is required for %s profile parity\n' "$mode_label" >&2; return 2; }
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/regex-match-only-parity.gg.stdout" 2> "$TASK_TMP/regex-match-only-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/regex-match-only-parity.rg.stdout" 2> "$TASK_TMP/regex-match-only-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/regex-match-only-parity.grep.stdout" 2> "$TASK_TMP/regex-match-only-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf '%s parity exit statuses differ: gg=%s rg=%s grep=%s\n' \
            "$mode_label" "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/regex-match-only-parity.gg.stderr" || -s "$TASK_TMP/regex-match-only-parity.rg.stderr" || \
          -s "$TASK_TMP/regex-match-only-parity.grep.stderr" ]]; then
        printf '%s parity expected empty stderr from gg, rg, and grep\n' "$mode_label" >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/regex-match-only-parity.gg.stdout" "$TASK_TMP/regex-match-only-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/regex-match-only-parity.gg.stdout" "$TASK_TMP/regex-match-only-parity.grep.stdout"; then
        printf '%s parity stdout differs between gg, rg, and grep\n' "$mode_label" >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/regex-match-only-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    REGEX_MATCH_ONLY_PARITY_BYTES=$parity_bytes
    REGEX_MATCH_ONLY_PARITY_STATUS=$gg_status
    REGEX_MATCH_ONLY_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_regex_all_miss_parity() {
    local gg_status rg_status grep_status parity_started parity_finished parity_bytes
    local rg_bin grep_bin
    local pattern='needle|target-[0-9]{2}'
    local -a gg_args rg_args grep_args
    gg_args=(--threads 1 --no-mmap -- "$pattern" "${repeated_search_paths[@]}")
    rg_args=(--threads 1 --no-mmap -- "$pattern" "${repeated_search_paths[@]}")
    grep_args=(-E -e "$pattern" "${repeated_search_paths[@]}")
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf '%s\n' 'ripgrep is required for all-miss default-regex profile parity' >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf '%s\n' 'GNU grep is required for all-miss default-regex profile parity' >&2; return 2; }
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/regex-all-miss-parity.gg.stdout" 2> "$TASK_TMP/regex-all-miss-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/regex-all-miss-parity.rg.stdout" 2> "$TASK_TMP/regex-all-miss-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/regex-all-miss-parity.grep.stdout" 2> "$TASK_TMP/regex-all-miss-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne 1 || "$rg_status" -ne 1 || "$grep_status" -ne 1 ]]; then
        printf 'all-miss default-regex parity expected exit status 1: gg=%s rg=%s grep=%s\n' \
            "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/regex-all-miss-parity.gg.stderr" || -s "$TASK_TMP/regex-all-miss-parity.rg.stderr" || \
          -s "$TASK_TMP/regex-all-miss-parity.grep.stderr" ]]; then
        printf '%s\n' 'all-miss default-regex parity expected empty stderr from gg, rg, and grep' >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/regex-all-miss-parity.gg.stdout" || -s "$TASK_TMP/regex-all-miss-parity.rg.stdout" || \
          -s "$TASK_TMP/regex-all-miss-parity.grep.stdout" ]] || \
       ! cmp -s "$TASK_TMP/regex-all-miss-parity.gg.stdout" "$TASK_TMP/regex-all-miss-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/regex-all-miss-parity.gg.stdout" "$TASK_TMP/regex-all-miss-parity.grep.stdout"; then
        printf '%s\n' 'all-miss default-regex parity expected matching empty stdout from gg, rg, and grep' >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/regex-all-miss-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    REGEX_ALL_MISS_PARITY_BYTES=$parity_bytes
    REGEX_ALL_MISS_PARITY_STATUS=$gg_status
    REGEX_ALL_MISS_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_fixed_fold_match_only_parity() {
    local mode="${1:-fixed-fold-match-only}" profile_key display_label
    local gg_status rg_status grep_status parity_started parity_finished parity_bytes
    local rg_bin grep_bin pattern='NEEDLE'
    local -a gg_args rg_args grep_args
    case "$mode" in
        fixed-fold-match-only)
            profile_key=fixed-fold-match-only
            display_label='fixed-fold match-only'
            gg_args=(--threads 1 --no-mmap --no-filename -F -i --only-matching "$pattern" "${repeated_search_paths[@]}")
            rg_args=(--threads 1 --no-mmap --no-heading --no-filename -F -i -o "$pattern" "${repeated_search_paths[@]}")
            grep_args=(-h -F -i -o "$pattern" "${repeated_search_paths[@]}")
            ;;
        fixed-fold-numbered-match-only)
            profile_key=fixed-fold-numbered-match-only
            display_label='fixed-fold numbered match-only'
            gg_args=(--threads 1 --no-mmap --no-filename -n -b -F -i --only-matching "$pattern" "${repeated_search_paths[@]}")
            rg_args=(--threads 1 --no-mmap --no-heading --no-filename -n -b -F -i -o "$pattern" "${repeated_search_paths[@]}")
            grep_args=(-h -n -b -F -i -o "$pattern" "${repeated_search_paths[@]}")
            ;;
        *)
            printf 'unsupported fixed-fold parity mode: %s\n' "$mode" >&2
            return 2
            ;;
    esac
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf '%s\n' 'ripgrep is required for fixed-fold match-only profile parity' >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf '%s\n' 'GNU grep is required for fixed-fold match-only profile parity' >&2; return 2; }
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/$profile_key-parity.gg.stdout" 2> "$TASK_TMP/$profile_key-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/$profile_key-parity.rg.stdout" 2> "$TASK_TMP/$profile_key-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/$profile_key-parity.grep.stdout" 2> "$TASK_TMP/$profile_key-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -gt 1 || "$rg_status" -gt 1 || "$grep_status" -gt 1 || \
          "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf '%s parity exit statuses differ or failed: gg=%s rg=%s grep=%s\n' \
            "$display_label" "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/$profile_key-parity.gg.stderr" || \
          -s "$TASK_TMP/$profile_key-parity.rg.stderr" || \
          -s "$TASK_TMP/$profile_key-parity.grep.stderr" ]]; then
        printf '%s parity expected empty stderr from gg, rg, and grep\n' "$display_label" >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/$profile_key-parity.gg.stdout" \
        "$TASK_TMP/$profile_key-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/$profile_key-parity.gg.stdout" \
        "$TASK_TMP/$profile_key-parity.grep.stdout"; then
        printf '%s parity stdout differs between gg, rg, and grep\n' "$display_label" >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/$profile_key-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    FIXED_FOLD_PARITY_BYTES=$parity_bytes
    FIXED_FOLD_PARITY_STATUS=$gg_status
    FIXED_FOLD_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_fixed_multifold_parity() {
    local gg_status rg_status grep_status expected_status parity_started parity_finished parity_bytes
    local rg_bin grep_bin prefix="$TASK_TMP/fixed-multifold-$PROFILE_FIXED_MULTIFOLD_CASE-parity"
    local -a gg_args rg_args grep_args
    case "$PROFILE_FIXED_MULTIFOLD_CASE" in
        sparse|dense) expected_status=0 ;;
        miss) expected_status=1 ;;
        *) printf 'invalid fixed-multifold case: %s\n' "$PROFILE_FIXED_MULTIFOLD_CASE" >&2; return 2 ;;
    esac
    gg_args=(--threads 1 --no-mmap --color=never -F -i -f "$MULTIFOLD_PATTERN_FILE" -- "${repeated_multifold_search_paths[@]}")
    rg_args=(--threads 1 --no-mmap --color=never -F -i -f "$MULTIFOLD_PATTERN_FILE" -- "${repeated_multifold_search_paths[@]}")
    grep_args=(--color=never -F -i -f "$MULTIFOLD_PATTERN_FILE" -- "${repeated_multifold_search_paths[@]}")
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf '%s\n' 'ripgrep is required for multi-pattern fixed-fold profile parity' >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf '%s\n' 'GNU grep is required for multi-pattern fixed-fold profile parity' >&2; return 2; }
    parity_started=$(date +%s%N)
    if (cd "$FIXTURE" && LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}") \
        > "$prefix.gg.stdout" 2> "$prefix.gg.stderr"; then gg_status=0; else gg_status=$?; fi
    if (cd "$FIXTURE" && LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}") \
        > "$prefix.rg.stdout" 2> "$prefix.rg.stderr"; then rg_status=0; else rg_status=$?; fi
    if (cd "$FIXTURE" && LC_ALL=C "$grep_bin" "${grep_args[@]}") \
        > "$prefix.grep.stdout" 2> "$prefix.grep.stderr"; then grep_status=0; else grep_status=$?; fi
    if [[ "$gg_status" -ne "$expected_status" || "$rg_status" -ne "$expected_status" || \
          "$grep_status" -ne "$expected_status" ]]; then
        printf 'multi-pattern fixed-fold parity expected status %s: gg=%s rg=%s grep=%s\n' \
            "$expected_status" "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$prefix.gg.stderr" || -s "$prefix.rg.stderr" || -s "$prefix.grep.stderr" ]]; then
        printf '%s\n' 'multi-pattern fixed-fold parity expected empty stderr from gg, rg, and grep' >&2
        return 1
    fi
    if ! cmp -s "$prefix.gg.stdout" "$prefix.rg.stdout" || \
       ! cmp -s "$prefix.gg.stdout" "$prefix.grep.stdout"; then
        printf '%s\n' 'multi-pattern fixed-fold parity stdout differs between gg, rg, and grep' >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$prefix.gg.stdout")
    parity_finished=$(date +%s%N)
    FIXED_MULTIFOLD_PARITY_BYTES=$parity_bytes
    FIXED_MULTIFOLD_PARITY_STATUS=$gg_status
    FIXED_MULTIFOLD_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

run_recursive_match_only_parity() {
    local mode="$1" kind gg_status rg_status grep_status parity_started parity_finished parity_bytes
    local rg_bin grep_bin
    local -a gg_args rg_args grep_args
    rg_bin=$(command -v rg || true)
    grep_bin=$(command -v grep || true)
    [[ -n "$rg_bin" && -x "$rg_bin" ]] || { printf 'ripgrep is required for recursive %s match-only parity\n' "$mode" >&2; return 2; }
    [[ -n "$grep_bin" && -x "$grep_bin" ]] || { printf 'GNU grep is required for recursive %s match-only parity\n' "$mode" >&2; return 2; }
    if [[ "$mode" == recursive-fixed-match-only ]]; then
        kind=fixed
        gg_args=(--threads 1 --no-mmap --no-filename -F --only-matching -e needle -e target-42 "${repeated_recursive_roots[@]}")
        rg_args=(--threads 1 --no-mmap --no-heading --no-filename -F -o -e needle -e target-42 "${repeated_recursive_roots[@]}")
        grep_args=(-r -h -F -o -e needle -e target-42 "${repeated_recursive_roots[@]}")
    elif [[ "$mode" == recursive-pcre2-match-only ]]; then
        kind=pcre2
        gg_args=(--threads 1 --no-mmap --no-filename -o -P 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}")
        rg_args=(--threads 1 --no-mmap --no-heading --no-filename -o -P 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}")
        grep_args=(-r -h -P -o -e 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}")
    else
        kind=regex
        gg_args=(--threads 1 --no-mmap --no-filename --only-matching -e 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}")
        rg_args=(--threads 1 --no-mmap --no-heading --no-filename -o -e 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}")
        grep_args=(-r -h -E -o -e 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}")
    fi
    parity_started=$(date +%s%N)
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$PROFILE_BINARY" "${gg_args[@]}" \
        > "$TASK_TMP/recursive-$kind-o-parity.gg.stdout" 2> "$TASK_TMP/recursive-$kind-o-parity.gg.stderr"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if LC_ALL=C RIPGREP_CONFIG_PATH=/dev/null "$rg_bin" "${rg_args[@]}" \
        > "$TASK_TMP/recursive-$kind-o-parity.rg.stdout" 2> "$TASK_TMP/recursive-$kind-o-parity.rg.stderr"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if LC_ALL=C "$grep_bin" "${grep_args[@]}" \
        > "$TASK_TMP/recursive-$kind-o-parity.grep.stdout" 2> "$TASK_TMP/recursive-$kind-o-parity.grep.stderr"; then
        grep_status=0
    else
        grep_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" || "$gg_status" -ne "$grep_status" ]]; then
        printf 'recursive %s match-only parity exit statuses differ: gg=%s rg=%s grep=%s\n' \
            "$kind" "$gg_status" "$rg_status" "$grep_status" >&2
        return 1
    fi
    if [[ -s "$TASK_TMP/recursive-$kind-o-parity.gg.stderr" || \
          -s "$TASK_TMP/recursive-$kind-o-parity.rg.stderr" || \
          -s "$TASK_TMP/recursive-$kind-o-parity.grep.stderr" ]]; then
        printf 'recursive %s match-only parity expected empty stderr from gg, rg, and grep\n' "$kind" >&2
        return 1
    fi
    if ! cmp -s "$TASK_TMP/recursive-$kind-o-parity.gg.stdout" "$TASK_TMP/recursive-$kind-o-parity.rg.stdout" || \
       ! cmp -s "$TASK_TMP/recursive-$kind-o-parity.gg.stdout" "$TASK_TMP/recursive-$kind-o-parity.grep.stdout"; then
        printf 'recursive %s match-only parity stdout differs between gg, rg, and GNU grep\n' "$kind" >&2
        return 1
    fi
    parity_bytes=$(wc -c < "$TASK_TMP/recursive-$kind-o-parity.gg.stdout")
    parity_finished=$(date +%s%N)
    RECURSIVE_PARITY_BYTES=$parity_bytes
    RECURSIVE_PARITY_STATUS=$gg_status
    RECURSIVE_PARITY_ELAPSED_MS=$(((parity_finished - parity_started) / 1000000))
}

if [[ -n ${PROFILE_CPUS:-} ]]; then
    taskset -pc "$PROFILE_CPUS" "$$"
fi
profile_started=$(date +%s%N)
has_nonrecursive_mode=0
for mode in $valid_modes; do
    case "$mode" in
        recursive-fixed-match-only|recursive-regex-match-only|recursive-pcre2-match-only) ;;
        *) has_nonrecursive_mode=1 ;;
    esac
done

{
    printf '# grip/gg gprofng CPU profile\n\n'
    printf 'Measured: %s\n' "$(date '+%Y-%m-%d %H:%M %z')"
    printf 'Source: %s\n' "$SOURCE_COMMIT"
    if [[ -n ${PROFILE_CPUS:-} ]]; then printf 'Requested CPUs: %s\n' "$PROFILE_CPUS"; fi
    printf 'Profiler: %s\n' "$("$GPROFNG_BIN" --version | head -n 1)"
    if [[ "$has_nonrecursive_mode" -eq 1 ]]; then
        if [[ " $valid_modes " == *' fixed-multifold '* ]]; then
            printf 'Corpus: %s files, %s lines, %s bytes; three false-prefix tokens on %s rows; warm cache.\n' \
                "$PROFILE_FILES" "$profile_lines" "$profile_bytes" "$false_prefix_rows"
        else
            printf 'Corpus: %s files, %s lines, %s bytes; `%s` false-prefix token on %s rows; warm cache.\n' \
                "$PROFILE_FILES" "$profile_lines" "$profile_bytes" "$PROFILE_NEAR_PREFIX_TEXT" "$false_prefix_rows"
        fi
    fi
    printf 'Modes: %s; one direct workload run per mode; 1 ms clock sampling.\n' "$valid_modes"
    if [[ " $valid_modes " == *' fixed-fold-match-only '* ]]; then
        printf 'Fixed-fold match-only: `-F -i -o NEEDLE`\n'
    fi
    if [[ " $valid_modes " == *' fixed-fold-numbered-match-only '* ]]; then
        printf 'Fixed-fold numbered match-only: `-F -i -n -b -o NEEDLE`\n'
    fi
    if [[ " $valid_modes " == *' fixed-multifold '* ]]; then
        printf 'Multi-pattern full-line: `-F -i -f patterns.txt`; workload %s.\n' "$PROFILE_FIXED_MULTIFOLD_CASE"
        printf 'Multi-pattern profile operands: generated corpus directory with relative file names.\n'
    fi
    if [[ "$has_nonrecursive_mode" -eq 1 ]]; then
        printf 'Search inputs: %s unique files x %s path repeats = %s file arguments per non-traversal mode\n' \
            "$PROFILE_FILES" "$PROFILE_INPUT_REPEATS" "$((PROFILE_FILES * PROFILE_INPUT_REPEATS))"
    fi
    if [[ " $valid_modes " == *' pcre2 '* || " $valid_modes " == *' pcre2-sparse '* || " $valid_modes " == *' pcre2-case-reset-sparse '* || " $valid_modes " == *' pcre2-match-only-sparse '* || " $valid_modes " == *' pcre2-match-only-n-sparse '* || " $valid_modes " == *' pcre2-match-only-b-sparse '* || " $valid_modes " == *' pcre2-context-sparse '* || " $valid_modes " == *' pcre2-context-c5-sparse '* ]]; then printf 'PCRE2 pattern: `%s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' pcre2-case-reset-sparse '* ]]; then printf 'PCRE2 case-reset full-line: `-i -P %s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' pcre2-digit-pair-count-sparse '* ]]; then printf 'PCRE2 digit-pair count: `-c -H -P %s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' recursive-pcre2-match-only '* ]]; then printf 'Recursive PCRE2 pattern: `needle|target-[0-9][0-9]`\n'; fi
    if [[ " $valid_modes " == *' pcre2-match-only-sparse '* ]]; then printf 'PCRE2 match-only: `-o -P %s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' pcre2-match-only-n-sparse '* ]]; then printf 'PCRE2 line-numbered match-only: `-n -o -P %s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' pcre2-match-only-b-sparse '* ]]; then printf 'PCRE2 byte-numbered match-only: `-b -o -P %s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' regex-match-only-n-sparse '* ]]; then printf 'Default-regex line-numbered match-only: `-n -o needle|target-[0-9]{2}`\n'; fi
    if [[ " $valid_modes " == *' regex-match-only-b-sparse '* ]]; then printf 'Default-regex byte-numbered match-only: `-b -o needle|target-[0-9]{2}`\n'; fi
    if [[ " $valid_modes " == *' regex-all-miss '* ]]; then printf 'All-miss default-regex full-line: `needle|target-[0-9]{2}`\n'; fi
    if [[ " $valid_modes " == *' pcre2-context-c5-sparse '* ]]; then printf 'PCRE2 five-line context: `-n -C 5 -P %s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' regex-context-c5-sparse '* ]]; then printf 'Default-regex context: `-n -C 5 needle|target-[0-9]{2}`\n'; fi
    if [[ " $valid_modes " == *' fixed-context-c5-sparse '* ]]; then printf 'Fixed-string context: `-n -C 5 -F needle`\n'; fi
    if [[ " $valid_modes " == *' fixed-count-sparse '* ]]; then printf 'Fixed-string count: `-c -H -F needle`\n'; fi
    if [[ " $valid_modes " == *' regex-count-sparse '* ]]; then printf 'Default-regex count: `-c -H needle|target-[0-9]{2}`\n'; fi
    if [[ " $valid_modes " == *' traversal '* ]]; then
        printf 'Traversal fixture: %s empty files in one directory.\n' "$PROFILE_TRAVERSAL_FILES"
        printf 'Traversal inputs: 1 root path x %s repeats = %s root arguments\n' \
            "$PROFILE_TRAVERSAL_REPEATS" "$PROFILE_TRAVERSAL_REPEATS"
    fi
    if [[ " $valid_modes " == *' recursive-fixed-match-only '* ]]; then
        printf 'Recursive fixed match-only input: %s; one root x %s repeats = %s root arguments; `-F -o -e needle -e target-42`.\n' \
            "$PROFILE_TRAVERSAL_ROOT" "$PROFILE_TRAVERSAL_REPEATS" "$PROFILE_TRAVERSAL_REPEATS"
    fi
    if [[ " $valid_modes " == *' recursive-regex-match-only '* ]]; then
        printf 'Recursive default-regex match-only input: %s; one root x %s repeats = %s root arguments; `-o needle|target-[0-9][0-9]`.\n' \
            "$PROFILE_TRAVERSAL_ROOT" "$PROFILE_TRAVERSAL_REPEATS" "$PROFILE_TRAVERSAL_REPEATS"
    fi
    if [[ " $valid_modes " == *' recursive-pcre2-match-only '* ]]; then
        printf 'Recursive PCRE2 match-only input: %s; one root x %s repeats = %s root arguments; `-o -P needle|target-[0-9][0-9]`.\n' \
            "$PROFILE_TRAVERSAL_ROOT" "$PROFILE_TRAVERSAL_REPEATS" "$PROFILE_TRAVERSAL_REPEATS"
    fi
    printf '\nInstrumented sampling is diagnostic only; these runs are not throughput measurements.\n'
} > "$REPORT"

for mode in $valid_modes; do
    experiment="$TASK_TMP/$mode.er"
    profile_output="$TASK_TMP/$mode-profile.txt"
    collect_log="$TASK_TMP/$mode-collect.log"
    case "$mode" in
        fixed) set -- --threads 1 -F needle "${repeated_search_paths[@]}" ;;
        fixed-match-only) set -- --threads 1 -F --only-matching needle "${repeated_search_paths[@]}" ;;
        fixed-fold-match-only)
            set -- --threads 1 --no-mmap --no-filename -F -i --only-matching NEEDLE "${repeated_search_paths[@]}"
            run_fixed_fold_match_only_parity
            printf 'Exact fixed-fold match-only parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$FIXED_FOLD_PARITY_BYTES" "$FIXED_FOLD_PARITY_STATUS" \
                "${#repeated_search_paths[@]}" "$FIXED_FOLD_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        fixed-fold-numbered-match-only)
            set -- --threads 1 --no-mmap --no-filename -n -b -F -i --only-matching NEEDLE "${repeated_search_paths[@]}"
            run_fixed_fold_match_only_parity "$mode"
            printf 'Exact fixed-fold numbered match-only parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$FIXED_FOLD_PARITY_BYTES" "$FIXED_FOLD_PARITY_STATUS" \
                "${#repeated_search_paths[@]}" "$FIXED_FOLD_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        fixed-multifold)
            set -- --threads 1 --no-mmap --color=never -F -i -f "$MULTIFOLD_PATTERN_FILE" -- \
                "${repeated_multifold_search_paths[@]}"
            run_fixed_multifold_parity
            printf 'Exact multi-pattern parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$FIXED_MULTIFOLD_PARITY_BYTES" "$FIXED_MULTIFOLD_PARITY_STATUS" \
                "${#repeated_multifold_search_paths[@]}" "$FIXED_MULTIFOLD_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        fixed-two-literal-match-only-n) set -- --threads 1 -n -F --only-matching -e needle -e target-42 "${repeated_search_paths[@]}" ;;
        fixed-two-literal-match-only-b) set -- --threads 1 -b -F --only-matching -e needle -e target-42 "${repeated_search_paths[@]}" ;;
        regex) set -- --threads 1 'needle|target-[0-9]{2}' "${repeated_search_paths[@]}" ;;
        regex-all-miss)
            set -- --threads 1 --no-mmap -- 'needle|target-[0-9]{2}' "${repeated_search_paths[@]}"
            run_regex_all_miss_parity
            printf 'Exact all-miss parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$REGEX_ALL_MISS_PARITY_BYTES" "$REGEX_ALL_MISS_PARITY_STATUS" \
                "${#repeated_search_paths[@]}" "$REGEX_ALL_MISS_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        regex-count) set -- --threads 1 -c -H -- 'needle|target-[0-9]{2}' "${repeated_search_paths[@]}" ;;
        regex-match-only-nbo) set -- --threads 1 -n -b --only-matching needle "${repeated_search_paths[@]}" ;;
        context) set -- --threads 1 -n -C 1 -F needle "${repeated_search_paths[@]}" ;;
        context-two-literal-fixed)
            set -- --threads 1 --no-filename -n -C 1 -F -e needle -e target-42 "${repeated_search_paths[@]}"
            run_context_two_literal_parity
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$CONTEXT_PARITY_BYTES" "$CONTEXT_PARITY_STATUS" "${#repeated_search_paths[@]}" "$CONTEXT_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        regex-context-c5-sparse)
            set -- --threads 1 --no-filename -n -C 5 -- 'needle|target-[0-9]{2}' "${repeated_search_paths[@]}"
            run_regex_context_c5_parity
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$REGEX_CONTEXT_PARITY_BYTES" "$REGEX_CONTEXT_PARITY_STATUS" "${#repeated_search_paths[@]}" "$REGEX_CONTEXT_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        fixed-context-c5-sparse)
            set -- --threads 1 --no-filename -n -C 5 -F needle "${repeated_search_paths[@]}"
            run_fixed_context_c5_parity
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$FIXED_CONTEXT_PARITY_BYTES" "$FIXED_CONTEXT_PARITY_STATUS" "${#repeated_search_paths[@]}" "$FIXED_CONTEXT_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        fixed-count-sparse)
            set -- --threads 1 -c -H -F needle "${repeated_search_paths[@]}"
            run_sparse_count_parity fixed
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$SPARSE_COUNT_PARITY_BYTES" "$SPARSE_COUNT_PARITY_STATUS" "${#repeated_search_paths[@]}" "$SPARSE_COUNT_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        regex-count-sparse)
            set -- --threads 1 -c -H -- 'needle|target-[0-9]{2}' "${repeated_search_paths[@]}"
            run_sparse_count_parity regex
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$SPARSE_COUNT_PARITY_BYTES" "$SPARSE_COUNT_PARITY_STATUS" "${#repeated_search_paths[@]}" "$SPARSE_COUNT_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-digit-pair-count-sparse)
            set -- --threads 1 -c -H -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_sparse_count_parity pcre2
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$SPARSE_COUNT_PARITY_BYTES" "$SPARSE_COUNT_PARITY_STATUS" "${#repeated_search_paths[@]}" "$SPARSE_COUNT_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        regex-match-only-n-sparse)
            set -- --threads 1 --no-filename -n -o -- 'needle|target-[0-9]{2}' "${repeated_search_paths[@]}"
            run_regex_match_only_sparse_parity n
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$REGEX_MATCH_ONLY_PARITY_BYTES" "$REGEX_MATCH_ONLY_PARITY_STATUS" "${#repeated_search_paths[@]}" "$REGEX_MATCH_ONLY_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        regex-match-only-b-sparse)
            set -- --threads 1 --no-filename -b -o -- 'needle|target-[0-9]{2}' "${repeated_search_paths[@]}"
            run_regex_match_only_sparse_parity b
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$REGEX_MATCH_ONLY_PARITY_BYTES" "$REGEX_MATCH_ONLY_PARITY_STATUS" "${#repeated_search_paths[@]}" "$REGEX_MATCH_ONLY_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-sparse)
            set -- --threads 1 -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-match-only-sparse)
            set -- --threads 1 --no-filename -o -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity 0 o
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-match-only-n-sparse)
            set -- --threads 1 --no-filename -n -o -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity 0 n
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-match-only-b-sparse)
            set -- --threads 1 --no-filename -b -o -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity 0 b
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-context-sparse)
            set -- --threads 1 --no-filename -n -C 1 -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity 1
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-context-c5-sparse)
            set -- --threads 1 --no-filename -n -C 5 -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity 5
            printf 'Exact parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2)
            set -- --threads 1 -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity 0 '' 'full-line PCRE2'
            printf 'Exact full-line PCRE2 parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        pcre2-case-reset-sparse)
            set -- --threads 1 -i -P "$PROFILE_PCRE_PATTERN" "${repeated_search_paths[@]}"
            run_pcre2_sparse_parity 0 '' 'sparse PCRE2 case-reset full-line' 1
            printf 'Exact PCRE2 case-reset parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s file operands (%s ms).\n\n' \
                "$PCRE2_PARITY_BYTES" "$PCRE2_PARITY_STATUS" "${#repeated_search_paths[@]}" "$PCRE2_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
        traversal) set -- --files "${repeated_walk_paths[@]}" ;;
        recursive-fixed-match-only|recursive-regex-match-only|recursive-pcre2-match-only)
            if [[ "$mode" == recursive-fixed-match-only ]]; then
                set -- --threads 1 --no-mmap --no-filename -F --only-matching -e needle -e target-42 "${repeated_recursive_roots[@]}"
            elif [[ "$mode" == recursive-pcre2-match-only ]]; then
                set -- --threads 1 --no-mmap --no-filename -o -P 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}"
            else
                set -- --threads 1 --no-mmap --no-filename --only-matching -e 'needle|target-[0-9][0-9]' "${repeated_recursive_roots[@]}"
            fi
            run_recursive_match_only_parity "$mode"
            printf 'Exact recursive parity preflight: gg, rg, and GNU grep matched %s stdout bytes, empty stderr, and exit status %s across the same %s root operands (%s ms).\n\n' \
                "$RECURSIVE_PARITY_BYTES" "$RECURSIVE_PARITY_STATUS" "${#repeated_recursive_roots[@]}" "$RECURSIVE_PARITY_ELAPSED_MS" >> "$REPORT"
            ;;
    esac
    started=$(date +%s%N)
    if [[ "$mode" == fixed-multifold ]]; then
        if (cd "$FIXTURE" && RIPGREP_CONFIG_PATH=/dev/null "$GPROFNG_BIN" collect app -p 1 -o "$experiment" \
            "$PROFILE_BINARY" "$@") > /dev/null 2> "$collect_log"; then
            collect_status=0
        else
            collect_status=$?
        fi
    elif RIPGREP_CONFIG_PATH=/dev/null "$GPROFNG_BIN" collect app -p 1 -o "$experiment" \
        "$PROFILE_BINARY" "$@" > "$collect_log" 2>&1; then
        collect_status=0
    else
        collect_status=$?
    fi
    if [[ "$collect_status" -gt 1 || ! -d "$experiment" ]]; then
        cat "$collect_log" >&2
        printf 'gprofng collection failed for mode %s (exit %s)\n' "$mode" "$collect_status" >&2
        exit 1
    fi
    if ! "$GPROFNG_BIN" display text -functions "$experiment" > "$profile_output" 2> "$collect_log"; then
        cat "$collect_log" >&2
        printf 'gprofng report failed for mode %s\n' "$mode" >&2
        exit 1
    fi
    if awk '$NF == "<Total>" && $1 + 0 > 0 { sampled = 1 } END { exit !sampled }' "$profile_output"; then
        has_samples=1
    else
        has_samples=0
    fi
    finished=$(date +%s%N)
    elapsed_ms=$(((finished - started) / 1000000))
    profile_workload_label='high-collision'
    if [[ "$mode" == regex-all-miss ]]; then profile_workload_label='all-miss full-line default-regex'; fi
    if [[ "$mode" == fixed-fold-match-only ]]; then
        profile_workload_label="fixed-fold match-only needle-every-${PROFILE_NEEDLE_EVERY}"
    fi
    if [[ "$mode" == fixed-fold-numbered-match-only ]]; then
        profile_workload_label="fixed-fold numbered match-only needle-every-${PROFILE_NEEDLE_EVERY}"
    fi
    if [[ "$mode" == fixed-multifold ]]; then
        profile_workload_label="multi-pattern fixed-fold $PROFILE_FIXED_MULTIFOLD_CASE"
    fi
    if [[ "$mode" == pcre2-case-reset-sparse ]]; then
        profile_workload_label='PCRE2 case-reset sparse high-collision'
    fi
    if [[ "$mode" == recursive-fixed-match-only || \
          "$mode" == recursive-regex-match-only || \
          "$mode" == recursive-pcre2-match-only ]]; then
        if [[ "$RECURSIVE_PARITY_STATUS" -eq 1 ]]; then
            profile_workload_label='all-miss recursive'
        else
            profile_workload_label='recursive match-only'
        fi
    fi
    {
        printf '\n## %s gg -j1 %s\n\n' "$mode" "$profile_workload_label"
        printf 'Collection and report took %s ms.\n\n```text\n' "$elapsed_ms"
        sed -n '1,140p' "$profile_output"
        printf '```\n'
    } >> "$REPORT"
    if [[ "$has_samples" -eq 0 ]]; then
        printf 'no CPU samples collected for mode %s after %s ms; report preserves the raw table: %s\n' \
            "$mode" "$elapsed_ms" "$REPORT" >&2
        exit 1
    fi
    printf 'Profiled %s in %s ms\n' "$mode" "$elapsed_ms"
done

profile_finished=$(date +%s%N)
printf '\nTotal profile workflow elapsed: %s ms.\n' "$(((profile_finished - profile_started) / 1000000))" >> "$REPORT"
printf 'gprofng report written to %s\n' "$REPORT"
