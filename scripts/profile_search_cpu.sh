#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-cpu-profile.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
REPORT=${GRIPGREP_PROFILE_REPORT:-/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-$(date +%Y%m%d-%H%M%S).md}
if [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi
FIXTURE="$TASK_TMP/corpus"
BIN="$ROOT/build/gg-gprof"
GOOSE_CC_PROFILED="$ROOT/build/gcc-with-gprof"
PROFILE_SOURCE_DIR="$ROOT/build/gprof-src"
PROFILE_SOURCE="$PROFILE_SOURCE_DIR/gripgrep.goose"

[[ -x /usr/bin/gcc ]] || { printf 'gcc is required for gprof profiling\n' >&2; exit 2; }
[[ -x /usr/bin/gprof ]] || { printf 'gprof is required for CPU profiling\n' >&2; exit 2; }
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

for ((file_number = 1; file_number <= 24; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    awk 'BEGIN { for (i = 1; i <= 25000; i++) printf "row-%06d %s\n", i, (i % 101 == 0 ? "needle" : (i % 251 == 0 ? "target-42" : "haystack")) }' \
        > "$FIXTURE/$filename"
done

build_seconds=0
rebuild=false
if [[ ! -x "$BIN" ]]; then rebuild=true; fi
for source in "$ROOT"/src/*.goose "$ROOT"/src/*.build "$ROOT"/src/*.c \
    "$ROOT/scripts/gripgrep.sh" "$GOOSE_CC_PROFILED" "$PROFILE_SOURCE"; do
    if [[ -e "$source" && "$source" -nt "$BIN" ]]; then rebuild=true; fi
done
if [[ "$rebuild" == true ]]; then
    build_started=$SECONDS
    GOOSE_CC="$GOOSE_CC_PROFILED" bash "$ROOT/scripts/gripgrep.sh" goose build \
        "$PROFILE_SOURCE" -o "$TASK_TMP/gg" --cc "$GOOSE_CC_PROFILED"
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
    printf 'Corpus: 24 files, 600000 lines, 11990520 bytes; warm cache.\n'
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
