#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PROFILE_MODE=${GRIPGREP_PROFILE_MODE:-search}
TRAVERSAL_FILES=${GRIPGREP_PROFILE_TRAVERSAL_FILES:-25000}
TRAVERSAL_REPEATS=${GRIPGREP_PROFILE_TRAVERSAL_REPEATS:-1}
STRACE_BIN=${GRIPGREP_PROFILE_STRACE:-strace}
case "$PROFILE_MODE" in
    search) ;;
    traversal)
        [[ "$TRAVERSAL_FILES" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid traversal file count: %s\n' "$TRAVERSAL_FILES" >&2; exit 2; }
        [[ "$TRAVERSAL_REPEATS" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid traversal repeat count: %s\n' "$TRAVERSAL_REPEATS" >&2; exit 2; }
        ;;
    *) printf 'invalid syscall profile mode: %s\n' "$PROFILE_MODE" >&2; exit 2 ;;
esac

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-syscalls.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
FIXTURE="$TASK_TMP/corpus"
WALK_FIXTURE="$TASK_TMP/walk-corpus"
BIN=${GRIPGREP_PROFILE_BINARY:-}
REPORT=${GRIPGREP_PROFILE_REPORT:-/home/kyz/.local/state/codex/benchmarks/gripgrep-syscalls-$(date +%Y%m%d-%H%M%S).md}

[[ -x "$BIN" ]] || { printf 'profile binary is not executable: %s\n' "$BIN" >&2; exit 2; }
command -v "$STRACE_BIN" >/dev/null || { printf 'strace command is unavailable: %s\n' "$STRACE_BIN" >&2; exit 2; }
[[ ! -e "$REPORT" ]] || { printf 'syscall profile report already exists: %s\n' "$REPORT" >&2; exit 2; }
mkdir -p "$(dirname "$REPORT")"

profile() {
    local label="$1"
    shift
    local summary="$TASK_TMP/${label//[^a-zA-Z0-9_-]/_}.txt"
    "$STRACE_BIN" -f -c -o "$summary" "$@" > /dev/null
    {
        printf '\n### %s\n\n```text\n' "$label"
        cat "$summary"
        printf '```\n'
    } >> "$REPORT"
}

SOURCE_COMMIT=$(git -C "$ROOT" rev-parse --short HEAD)
if [[ -n "$(git -C "$ROOT" status --porcelain)" ]]; then
    SOURCE_COMMIT="$SOURCE_COMMIT (dirty worktree)"
fi

if [[ "$PROFILE_MODE" == traversal ]]; then
    mkdir -p "$WALK_FIXTURE"
    for ((file_number = 1; file_number <= TRAVERSAL_FILES; file_number++)); do
        printf -v filename 'file-%05d.txt' "$file_number"
        : > "$WALK_FIXTURE/$filename"
    done
    repeated_roots=()
    for ((walk_repeat = 1; walk_repeat <= TRAVERSAL_REPEATS; walk_repeat++)); do
        repeated_roots+=("$WALK_FIXTURE")
    done

    {
        printf '# grip/gg syscall profile\n\n'
        printf 'Measured: %s\n' "$(date '+%Y-%m-%d %H:%M %z')"
        printf 'Source: %s\n' "$SOURCE_COMMIT"
        printf 'Mode: traversal\n'
        printf 'Traversal fixture: %s empty files in one directory.\n' "$TRAVERSAL_FILES"
        printf 'Traversal roots: %s\n' "${#repeated_roots[@]}"
        printf 'The command was traced once with strace -f -c; output was redirected to /dev/null. Compare syscall counts only.\n'
    } > "$REPORT"
    profile 'traversal gg --files' "$BIN" --files "${repeated_roots[@]}"
    printf 'Syscall profile written to %s\n' "$REPORT"
    exit 0
fi

mkdir -p "$FIXTURE"
for ((file_number = 1; file_number <= 24; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    awk 'BEGIN { for (i = 1; i <= 25000; i++) printf "row-%06d %s\n", i, (i % 101 == 0 ? "needle" : (i % 251 == 0 ? "target-42" : "haystack")) }' \
        > "$FIXTURE/$filename"
done

{
    printf '# grip/gg syscall profile\n\n'
    printf 'Measured: %s\n' "$(date '+%Y-%m-%d %H:%M %z')"
    printf 'Source: %s\n' "$SOURCE_COMMIT"
    printf 'Corpus: 24 files, 600000 lines, 11990520 bytes; warm cache.\n'
    printf 'Each command was traced once; ptrace changes elapsed timings, so compare syscall counts only.\n'
    printf 'Commands: strace -f -c; output redirected to /dev/null.\n'
} > "$REPORT"

profile 'fixed gg -j1' "$BIN" --threads 1 -F needle "$FIXTURE"
profile 'fixed gg -j4' "$BIN" --threads 4 -F needle "$FIXTURE"
profile 'fixed rg' rg --no-heading -F -- needle "$FIXTURE"
profile 'fixed grep' grep -rF -- needle "$FIXTURE"
profile 'regex gg -j4' "$BIN" --threads 4 'needle|target-[0-9]{2}' "$FIXTURE"
profile 'regex rg' rg --no-heading -- 'needle|target-[0-9]{2}' "$FIXTURE"
profile 'regex grep' grep -rE -- 'needle|target-[0-9]{2}' "$FIXTURE"
profile 'context gg -j1' "$BIN" --threads 1 -n -C 1 -F needle "$FIXTURE"
profile 'context rg' rg --no-heading -n -C 1 -F -- needle "$FIXTURE"
profile 'context grep' grep -r -H -n -C 1 --group-separator=-- -F -- needle "$FIXTURE"

printf 'Syscall profile written to %s\n' "$REPORT"
