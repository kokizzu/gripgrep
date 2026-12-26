#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
if [[ "${1:-}" == '--worker' ]]; then
    shift
    if [[ "$#" -ne 6 ]]; then
        printf '%s\n' 'usage: profile_search_gprofng.sh --worker BINARY MODE CORPUS WALK_CORPUS REPETITIONS PATTERN' >&2
        exit 2
    fi
    worker_binary="$1"
    worker_mode="$2"
    worker_corpus="$3"
    worker_walk_corpus="$4"
    worker_repetitions="$5"
    worker_pattern="$6"
    for ((iteration = 1; iteration <= worker_repetitions; iteration++)); do
        case "$worker_mode" in
            fixed)
                if RIPGREP_CONFIG_PATH=/dev/null "$worker_binary" --threads 1 -F needle "$worker_corpus"/* > /dev/null; then status=0; else status=$?; fi
                ;;
            regex)
                if RIPGREP_CONFIG_PATH=/dev/null "$worker_binary" --threads 1 'needle|target-[0-9]{2}' "$worker_corpus"/* > /dev/null; then status=0; else status=$?; fi
                ;;
            context)
                if RIPGREP_CONFIG_PATH=/dev/null "$worker_binary" --threads 1 -n -C 1 -F needle "$worker_corpus"/* > /dev/null; then status=0; else status=$?; fi
                ;;
            pcre2)
                if RIPGREP_CONFIG_PATH=/dev/null "$worker_binary" --threads 1 -P "$worker_pattern" "$worker_corpus"/* > /dev/null; then status=0; else status=$?; fi
                ;;
            traversal)
                if RIPGREP_CONFIG_PATH=/dev/null "$worker_binary" --files "$worker_walk_corpus" > /dev/null; then status=0; else status=$?; fi
                ;;
            *)
                printf 'unsupported gprofng worker mode: %s\n' "$worker_mode" >&2
                exit 2
                ;;
        esac
        if [[ "$status" -gt 1 ]]; then
            printf 'profile workload %s failed at repetition %s with status %s\n' \
                "$worker_mode" "$iteration" "$status" >&2
            exit "$status"
        fi
    done
    exit 0
fi

REPORT=${GRIPGREP_PROFILE_REPORT:-/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-$(date +%Y%m%d-%H%M%S).md}
if [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi
PROFILE_BINARY=${GRIPGREP_PROFILE_BINARY:-$ROOT/build/gg}
GPROFNG_BIN=${GRIPGREP_GPROFNG_BIN:-$(command -v gprofng || true)}
PROFILE_FILES=${GRIPGREP_PROFILE_FILES:-24}
PROFILE_ROWS_PER_FILE=${GRIPGREP_PROFILE_ROWS_PER_FILE:-250000}
PROFILE_NEEDLE_EVERY=${GRIPGREP_PROFILE_NEEDLE_EVERY:-0}
PROFILE_TARGET_EVERY=${GRIPGREP_PROFILE_TARGET_EVERY:-0}
PROFILE_NEAR_PREFIX_EVERY=${GRIPGREP_PROFILE_NEAR_PREFIX_EVERY:-1}
PROFILE_NEAR_PREFIX_TEXT=${GRIPGREP_PROFILE_NEAR_PREFIX_TEXT:-nexdle}
PROFILE_MODES=${GRIPGREP_PROFILE_MODES:-fixed regex context pcre2 traversal}
PROFILE_REPETITIONS=${GRIPGREP_PROFILE_REPETITIONS:-20}
PROFILE_TRAVERSAL_FILES=${GRIPGREP_PROFILE_TRAVERSAL_FILES:-25000}
PROFILE_PCRE_PATTERN=${GRIPGREP_PROFILE_PCRE_PATTERN:-'needle|target-[0-9]{2}'}

[[ -x "$PROFILE_BINARY" ]] || { printf 'profile binary is not executable: %s\n' "$PROFILE_BINARY" >&2; exit 2; }
[[ -n "$GPROFNG_BIN" && -x "$GPROFNG_BIN" ]] || { printf '%s\n' 'gprofng is required for sampling profiles' >&2; exit 2; }
[[ ! -e "$REPORT" ]] || { printf 'profile report already exists: %s\n' "$REPORT" >&2; exit 2; }
for value in "$PROFILE_FILES" "$PROFILE_ROWS_PER_FILE" "$PROFILE_REPETITIONS"; do
    [[ "$value" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid gprofng profile count: %s\n' "$value" >&2; exit 2; }
done
for value in "$PROFILE_NEEDLE_EVERY" "$PROFILE_TARGET_EVERY" "$PROFILE_NEAR_PREFIX_EVERY"; do
    [[ "$value" =~ ^(0|[1-9][0-9]*)$ ]] || { printf 'invalid gprofng match interval: %s\n' "$value" >&2; exit 2; }
done
[[ "$PROFILE_NEAR_PREFIX_TEXT" =~ ^[A-Za-z0-9._-]+$ ]] || { printf 'invalid false-prefix token: %s\n' "$PROFILE_NEAR_PREFIX_TEXT" >&2; exit 2; }
valid_modes=''
for mode in $PROFILE_MODES; do
    case "$mode" in fixed|regex|context|pcre2|traversal) ;; *) printf 'invalid gprofng profile mode: %s\n' "$mode" >&2; exit 2 ;; esac
    if [[ " $valid_modes " == *" $mode "* ]]; then
        printf 'duplicate gprofng profile mode: %s\n' "$mode" >&2
        exit 2
    fi
    valid_modes="$valid_modes $mode"
done
[[ -n "$valid_modes" ]] || { printf '%s\n' 'at least one gprofng profile mode is required' >&2; exit 2; }
if [[ " $valid_modes " == *' traversal '* ]]; then
    [[ "$PROFILE_TRAVERSAL_FILES" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid gprofng traversal file count: %s\n' "$PROFILE_TRAVERSAL_FILES" >&2; exit 2; }
fi

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-gprofng.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
FIXTURE="$TASK_TMP/corpus"
WALK_FIXTURE="$TASK_TMP/walk-corpus"
mkdir -p "$FIXTURE" "$(dirname "$REPORT")"
if [[ " $valid_modes " == *' traversal '* ]]; then mkdir -p "$WALK_FIXTURE"; fi

for ((file_number = 1; file_number <= PROFILE_FILES; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    start_row=$(((file_number - 1) * PROFILE_ROWS_PER_FILE))
    awk -v rows="$PROFILE_ROWS_PER_FILE" -v start_row="$start_row" \
        -v needle_every="$PROFILE_NEEDLE_EVERY" -v target_every="$PROFILE_TARGET_EVERY" \
        -v near_prefix_every="$PROFILE_NEAR_PREFIX_EVERY" \
        -v near_prefix_text="$PROFILE_NEAR_PREFIX_TEXT" \
        -f "$ROOT/scripts/profile_search_corpus.awk" > "$FIXTURE/$filename"
done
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
false_prefix_rows=$(awk -v near_prefix_text="$PROFILE_NEAR_PREFIX_TEXT" \
    'index($0, " " near_prefix_text) { count++ } END { print count + 0 }' "$FIXTURE"/*)
profile_started=$(date +%s%N)
{
    printf '# grip/gg gprofng CPU profile\n\n'
    printf 'Measured: %s\n' "$(date '+%Y-%m-%d %H:%M %z')"
    printf 'Source: %s\n' "$SOURCE_COMMIT"
    printf 'Profiler: %s\n' "$("$GPROFNG_BIN" --version | head -n 1)"
    printf 'Corpus: %s files, %s lines, %s bytes; `%s` false-prefix token on %s rows; warm cache.\n' \
        "$PROFILE_FILES" "$profile_lines" "$profile_bytes" "$PROFILE_NEAR_PREFIX_TEXT" "$false_prefix_rows"
    printf 'Modes: %s; %s repetitions per mode; 1 ms clock sampling; collect only descendant executable `gg`.\n' \
        "$valid_modes" "$PROFILE_REPETITIONS"
    if [[ " $valid_modes " == *' pcre2 '* ]]; then printf 'PCRE2 pattern: `%s`\n' "$PROFILE_PCRE_PATTERN"; fi
    if [[ " $valid_modes " == *' traversal '* ]]; then printf 'Traversal fixture: %s empty files in one directory.\n' "$PROFILE_TRAVERSAL_FILES"; fi
    printf '\nInstrumented sampling is diagnostic only; these runs are not throughput measurements.\n'
} > "$REPORT"

for mode in $valid_modes; do
    experiment="$TASK_TMP/$mode.er"
    profile_output="$TASK_TMP/$mode-profile.txt"
    collect_log="$TASK_TMP/$mode-collect.log"
    started=$(date +%s%N)
    if ! "$GPROFNG_BIN" collect app -p 1 -F '=gg' -o "$experiment" \
        /usr/bin/bash "$ROOT/scripts/profile_search_gprofng.sh" --worker \
        "$PROFILE_BINARY" "$mode" "$FIXTURE" "$WALK_FIXTURE" \
        "$PROFILE_REPETITIONS" "$PROFILE_PCRE_PATTERN" > "$collect_log" 2>&1; then
        cat "$collect_log" >&2
        printf 'gprofng collection failed for mode %s\n' "$mode" >&2
        exit 1
    fi
    if ! "$GPROFNG_BIN" display text -functions "$experiment" > "$profile_output" 2> "$collect_log"; then
        cat "$collect_log" >&2
        printf 'gprofng report failed for mode %s\n' "$mode" >&2
        exit 1
    fi
    finished=$(date +%s%N)
    elapsed_ms=$(((finished - started) / 1000000))
    {
        printf '\n## %s gg -j1 high-collision\n\n' "$mode"
        printf 'Collection and report took %s ms.\n\n```text\n' "$elapsed_ms"
        sed -n '1,140p' "$profile_output"
        printf '```\n'
    } >> "$REPORT"
    printf 'Profiled %s in %s ms\n' "$mode" "$elapsed_ms"
done

profile_finished=$(date +%s%N)
printf '\nTotal profile workflow elapsed: %s ms.\n' "$(((profile_finished - profile_started) / 1000000))" >> "$REPORT"
printf 'gprofng report written to %s\n' "$REPORT"
