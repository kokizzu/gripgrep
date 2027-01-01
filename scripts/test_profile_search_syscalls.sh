#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-syscalls-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
mkdir -p "$TASK_TMP/fake-bin" "$TASK_TMP/scratch"
FAKE_STRACE="$TASK_TMP/fake-bin/strace"
FAKE_BIN="$TASK_TMP/fake-gg"
REPORT="$TASK_TMP/traversal-report.md"
SEARCH_REPORT="$TASK_TMP/search-report.md"
ARGS_LOG="$TASK_TMP/strace-args.log"

cat > "$FAKE_BIN" <<'FAKE'
#!/usr/bin/env bash
exit 0
FAKE
chmod 700 "$FAKE_BIN"

cat > "$FAKE_STRACE" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
summary=''
while [[ "$#" -gt 0 ]]; do
    if [[ "$1" == '-o' && "$#" -ge 2 ]]; then
        summary="$2"
        shift 2
    elif [[ "$1" == '-f' || "$1" == '-c' ]]; then
        shift
    else
        break
    fi
done
[[ -n "$summary" ]]
printf 'calls: 123\n' > "$summary"
if [[ "${1:-}" == "$FAKE_BIN" ]]; then
    shift
    if [[ "${1:-}" == '--files' ]]; then
        shift
        root=${1:-}
        root_count=0
        while [[ "$#" -gt 0 ]]; do
            [[ "$1" == "$root" ]]
            root_count=$((root_count + 1))
            shift
        done
        file_count=$(find "$root" -mindepth 1 -maxdepth 1 -type f | wc -l)
        printf 'fixture_files=%s root_args=%s\n' "$file_count" "$root_count" >> "$FAKE_STRACE_LOG"
    fi
fi
printf '%s\n' "$*" >> "$FAKE_STRACE_LOG"
FAKE
chmod 700 "$FAKE_STRACE"

PATH="$TASK_TMP/fake-bin:$PATH" FAKE_BIN="$FAKE_BIN" FAKE_STRACE_LOG="$ARGS_LOG" \
TMPDIR="$TASK_TMP/scratch" GRIPGREP_PROFILE_BINARY="$FAKE_BIN" \
GRIPGREP_PROFILE_REPORT="$REPORT" GRIPGREP_PROFILE_MODE=traversal \
GRIPGREP_PROFILE_TRAVERSAL_FILES=3 GRIPGREP_PROFILE_TRAVERSAL_REPEATS=2 \
bash "$ROOT/scripts/profile_search_syscalls.sh"

rg -q '^Mode: traversal$' "$REPORT"
rg -q '^Traversal fixture: 3 empty files in one directory\.$' "$REPORT"
rg -q '^Traversal roots: 2$' "$REPORT"
rg -q '^### traversal gg --files$' "$REPORT"
rg -Fq -- 'calls: 123' "$REPORT"
rg -Fq -- 'fixture_files=3 root_args=2' "$ARGS_LOG"
if find "$TASK_TMP/scratch" -mindepth 1 -print | rg -q .; then
    printf '%s\n' 'syscall profile scratch was not removed' >&2
    exit 1
fi

PATH="$TASK_TMP/fake-bin:$PATH" FAKE_BIN="$FAKE_BIN" FAKE_STRACE_LOG="$ARGS_LOG" \
TMPDIR="$TASK_TMP/scratch" GRIPGREP_PROFILE_BINARY="$FAKE_BIN" \
GRIPGREP_PROFILE_REPORT="$SEARCH_REPORT" GRIPGREP_PROFILE_MODE=search \
bash "$ROOT/scripts/profile_search_syscalls.sh"

rg -q '^Corpus: 24 files, 600000 lines, 11990520 bytes; warm cache\.$' "$SEARCH_REPORT"
rg -q '^### fixed gg -j1$' "$SEARCH_REPORT"
rg -q '^### regex rg$' "$SEARCH_REPORT"
rg -q '^### context grep$' "$SEARCH_REPORT"
[[ "$(rg -c '^### ' "$SEARCH_REPORT")" == 10 ]]

printf '%s\n' 'search and traversal syscall profile fixtures passed'
