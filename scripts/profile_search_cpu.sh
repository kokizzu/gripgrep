#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-cpu-profile.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
REPORT=${GRIPGREP_PROFILE_REPORT:-/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-$(date +%Y%m%d-%H%M%S).md}
if [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi
PROFILE_FILES=${GRIPGREP_PROFILE_FILES:-24}
PROFILE_ROWS_PER_FILE=${GRIPGREP_PROFILE_ROWS_PER_FILE:-25000}
PROFILE_NEEDLE_EVERY=${GRIPGREP_PROFILE_NEEDLE_EVERY:-101}
PROFILE_TARGET_EVERY=${GRIPGREP_PROFILE_TARGET_EVERY:-251}
PROFILE_NEAR_PREFIX_EVERY=${GRIPGREP_PROFILE_NEAR_PREFIX_EVERY:-0}
PROFILE_NEAR_PREFIX_TEXT=${GRIPGREP_PROFILE_NEAR_PREFIX_TEXT:-nexxxxxx}
FIXTURE="$TASK_TMP/corpus"
BIN="$ROOT/build/gg-gprof"
GOOSE_CC_PROFILED="$ROOT/build/gcc-with-gprof"
PROFILE_SOURCE_DIR="$ROOT/build/gprof-src"
PROFILE_SOURCE="$PROFILE_SOURCE_DIR/gripgrep.goose"

[[ -x /usr/bin/gcc ]] || { printf 'gcc is required for gprof profiling\n' >&2; exit 2; }
[[ -x /usr/bin/gprof ]] || { printf 'gprof is required for CPU profiling\n' >&2; exit 2; }
for value in "$PROFILE_FILES" "$PROFILE_ROWS_PER_FILE"; do
    [[ "$value" =~ ^[1-9][0-9]*$ ]] || {
        printf 'invalid gprof corpus size: %s\n' "$value" >&2
        exit 2
    }
done
for value in "$PROFILE_NEEDLE_EVERY" "$PROFILE_TARGET_EVERY" "$PROFILE_NEAR_PREFIX_EVERY"; do
    [[ "$value" =~ ^(0|[1-9][0-9]*)$ ]] || {
        printf 'invalid gprof match interval: %s\n' "$value" >&2
        exit 2
    }
done
[[ "$PROFILE_NEAR_PREFIX_TEXT" =~ ^[A-Za-z0-9._-]+$ ]] || {
    printf 'invalid gprof false-prefix token: %s\n' "$PROFILE_NEAR_PREFIX_TEXT" >&2
    exit 2
}
mkdir -p "$FIXTURE" "$(dirname "$REPORT")" "$ROOT/build"
mkdir -p "$PROFILE_SOURCE_DIR"
if [[ ! -x "$GOOSE_CC_PROFILED" ]]; then
    cat > "$GOOSE_CC_PROFILED" <<'EOF'
#!/usr/bin/env bash
exec /usr/bin/gcc -pg "$@"
EOF
    chmod 700 "$GOOSE_CC_PROFILED"
fi

cat > "$TASK_TMP/gprof-smoke.c" <<'EOF'
static int work(int count) {
    int sum = 0;
    for (int i = 0; i < count; i++) sum += i;
    return sum;
}

int main(void) { return work(1000) == 499500 ? 0 : 1; }
EOF
"$GOOSE_CC_PROFILED" "$TASK_TMP/gprof-smoke.c" -o "$TASK_TMP/gprof-smoke"
mkdir -p "$TASK_TMP/smoke"
(cd "$TASK_TMP/smoke" && "$TASK_TMP/gprof-smoke")
[[ -s "$TASK_TMP/smoke/gmon.out" ]] || { printf 'GCC -pg smoke check did not create gmon.out\n' >&2; exit 1; }
cat > "$TASK_TMP/gprof-smoke.goose" <<'EOF'
fn main() {
    var sum = 0;
    for i in 1000 { sum += i; }
    print(str(sum, "\n"));
}
EOF
GOOSE_CC="$GOOSE_CC_PROFILED" bash "$ROOT/scripts/gripgrep.sh" goose build \
    "$TASK_TMP/gprof-smoke.goose" -o "$TASK_TMP/gprof-smoke-goose" --cc "$GOOSE_CC_PROFILED"
mkdir -p "$TASK_TMP/smoke-goose"
(cd "$TASK_TMP/smoke-goose" && "$TASK_TMP/gprof-smoke-goose" > /dev/null)
[[ -s "$TASK_TMP/smoke-goose/gmon.out" ]] || {
    printf 'Goose -pg smoke check did not create gmon.out; gprof cannot profile Goose executables here\n' >&2
    exit 1
}

for source in "$ROOT"/src/*.goose; do
    name="${source##*/}"
    [[ "$name" == gripgrep.goose ]] || ln -sfn -- "$source" "$PROFILE_SOURCE_DIR/$name"
done
sed \
    -e 's/    if state.HadError { exit(2); }/    if state.HadError { return; }/' \
    -e 's/    if state.AnyMatch { exit(0); }/    if state.AnyMatch { return; }/' \
    -e 's/    exit(1);/    return;/' \
    "$ROOT/src/gripgrep.goose" > "$TASK_TMP/gripgrep-profile.goose"
if ! cmp -s "$TASK_TMP/gripgrep-profile.goose" "$PROFILE_SOURCE"; then
    mv -- "$TASK_TMP/gripgrep-profile.goose" "$PROFILE_SOURCE"
fi

for ((file_number = 1; file_number <= PROFILE_FILES; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    start_row=$(((file_number - 1) * PROFILE_ROWS_PER_FILE))
    awk -v rows="$PROFILE_ROWS_PER_FILE" -v start_row="$start_row" \
        -v needle_every="$PROFILE_NEEDLE_EVERY" -v target_every="$PROFILE_TARGET_EVERY" \
        -v near_prefix_every="$PROFILE_NEAR_PREFIX_EVERY" \
        -v near_prefix_text="$PROFILE_NEAR_PREFIX_TEXT" \
        -f "$ROOT/scripts/profile_search_corpus.awk" > "$FIXTURE/$filename"
done
CORPUS_BYTES=$(wc -c "$FIXTURE"/file-*.txt | awk 'END { print $1 }')
CORPUS_LINES=$((PROFILE_FILES * PROFILE_ROWS_PER_FILE))
FALSE_PREFIX_ROWS=$(awk -v near_prefix_text="$PROFILE_NEAR_PREFIX_TEXT" \
    'index($0, " " near_prefix_text) { count++ } END { print count + 0 }' \
    "$FIXTURE"/file-*.txt)

build_seconds=0
rebuild=false
if [[ ! -x "$BIN" ]]; then rebuild=true; fi
for source in "$ROOT"/src/*.goose "$ROOT"/src/*.build "$ROOT"/src/*.c \
    "$ROOT/scripts/gripgrep.sh" "$ROOT/scripts/gcc-context-count.sh" \
    "$GOOSE_CC_PROFILED" "$PROFILE_SOURCE"; do
    if [[ -e "$source" && "$source" -nt "$BIN" ]]; then rebuild=true; fi
done
if [[ "$rebuild" == true ]]; then
    build_started=$SECONDS
    chmod 755 "$ROOT/scripts/gcc-context-count.sh"
    GRIPGREP_REAL_CC="$GOOSE_CC_PROFILED" GOOSE_CC="$ROOT/scripts/gcc-context-count.sh" \
        bash "$ROOT/scripts/gripgrep.sh" goose build "$PROFILE_SOURCE" -o "$TASK_TMP/gg"
    mv -- "$TASK_TMP/gg" "$BIN"
    build_seconds=$((SECONDS - build_started))
else
    printf 'Instrumented build is current: %s\n' "$BIN"
fi

SOURCE_COMMIT=$(git -C "$ROOT" rev-parse --short HEAD)
if [[ -n "$(git -C "$ROOT" status --porcelain)" ]]; then
    SOURCE_COMMIT="$SOURCE_COMMIT (dirty worktree)"
fi
{
    printf '# grip/gg CPU profile\n\n'
    printf 'Measured: %s\n' "$(date '+%Y-%m-%d %H:%M %z')"
    printf 'Source: %s\n' "$SOURCE_COMMIT"
    printf 'Corpus: %s files, %s lines, %s bytes; warm cache.\n' \
        "$PROFILE_FILES" "$CORPUS_LINES" "$CORPUS_BYTES"
    printf 'Match intervals: needle every %s lines, target every %s lines; false-prefix `%s` every %s lines (%s rows, 0 disables each).\n' \
        "$PROFILE_NEEDLE_EVERY" "$PROFILE_TARGET_EVERY" "$PROFILE_NEAR_PREFIX_TEXT" \
        "$PROFILE_NEAR_PREFIX_EVERY" "$FALSE_PREFIX_ROWS"
    printf 'Build: GCC gprof instrumentation; build took %s seconds.\n' "$build_seconds"
    printf 'Profiled each mode 20 times with one search thread and explicit file paths; instrumentation changes elapsed time.\n'
} > "$REPORT"

profile() {
    local label="$1"
    shift
    local run_dir="$TASK_TMP/${label//[^a-zA-Z0-9_-]/_}"
    local profile_file="$run_dir/gprof.txt"
    local profile_store="$run_dir/profiles"
    local profile_data="" candidate
    local started_ns finished_ns elapsed_ms
    mkdir -p "$run_dir" "$profile_store"
    started_ns=$(date +%s%N)
    for ((iteration = 1; iteration <= 20; iteration++)); do
        (cd "$run_dir" && GMON_OUT_PREFIX="$run_dir/gmon.out" "$BIN" "$@") > /dev/null
        profile_data=""
        for candidate in "$run_dir"/gmon.out* "$TASK_TMP"/gmon.out* "$FIXTURE"/gmon.out*; do
            if [[ -s "$candidate" ]]; then profile_data="$candidate"; break; fi
        done
        if [[ -z "$profile_data" ]]; then
            printf 'gprof data missing for %s repetition %s; run files were:\n' "$label" "$iteration" >&2
            ls -la "$run_dir" >&2
            find "$TASK_TMP" -name 'gmon.out*' -ls >&2
            return 1
        fi
        mv -- "$profile_data" "$profile_store/$iteration.data"
    done
    finished_ns=$(date +%s%N)
    elapsed_ms=$(((finished_ns - started_ns) / 1000000))
    gprof -b "$BIN" "$profile_store"/*.data > "$profile_file"
    {
        printf '\n## %s\n\n20 instrumented runs: %s ms total.\n\n```text\n' "$label" "$elapsed_ms"
        sed -n '1,100p' "$profile_file"
        printf '```\n'
    } >> "$REPORT"
}

profile 'fixed gg -j1' --threads 1 -F needle "$FIXTURE"/file-*.txt
profile 'regex gg -j1' --threads 1 'needle|target-[0-9]{2}' "$FIXTURE"/file-*.txt
profile 'context gg -j1' --threads 1 -n -C 1 -F needle "$FIXTURE"/file-*.txt

printf 'CPU profile written to %s\n' "$REPORT"
