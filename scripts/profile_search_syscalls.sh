#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-syscalls.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
FIXTURE="$TASK_TMP/corpus"
BIN=${GRIPGREP_PROFILE_BINARY:-}
REPORT=${GRIPGREP_PROFILE_REPORT:-/home/kyz/.local/state/codex/benchmarks/gripgrep-syscalls-$(date +%Y%m%d-%H%M%S).md}

[[ -x "$BIN" ]] || { printf 'profile binary is not executable: %s\n' "$BIN" >&2; exit 2; }
[[ -x /usr/bin/strace ]] || { printf 'strace is required for syscall profiling\n' >&2; exit 2; }
mkdir -p "$FIXTURE" "$(dirname "$REPORT")"
for ((file_number = 1; file_number <= 24; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    awk 'BEGIN { for (i = 1; i <= 25000; i++) printf "row-%06d %s\n", i, (i % 101 == 0 ? "needle" : (i % 251 == 0 ? "target-42" : "haystack")) }' \
        > "$FIXTURE/$filename"
done

profile() {
    local label="$1"
    shift
    local summary="$TASK_TMP/${label//[^a-zA-Z0-9_-]/_}.txt"
    strace -f -c -o "$summary" "$@" > /dev/null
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
