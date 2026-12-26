#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-parallel-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
BIN=${GRIPGREP_PARALLEL_TEST_BINARY:-$TASK_TMP/gg}

if [[ -z "${GRIPGREP_PARALLEL_TEST_BINARY:-}" ]]; then
    bash "$ROOT/scripts/gripgrep.sh" build "$BIN"
elif [[ ! -x "$BIN" ]]; then
    printf 'parallel test binary is not executable: %s\n' "$BIN" >&2
    exit 2
fi
EXPECTED_WORKER_COUNT=2
if [[ "${GRIPGREP_TEST_BITS:-64}" == 32 ]]; then
    EXPECTED_WORKER_COUNT=1
fi
EXPECTED_DEFAULT_WORKER_COUNT=1
EXPECTED_LARGE_DEFAULT_WORKER_COUNT=$(getconf _NPROCESSORS_ONLN)
if (( EXPECTED_LARGE_DEFAULT_WORKER_COUNT > 4 )); then
    EXPECTED_LARGE_DEFAULT_WORKER_COUNT=4
fi
if [[ "${GRIPGREP_TEST_BITS:-64}" == 32 ]]; then
    EXPECTED_DEFAULT_WORKER_COUNT=1
    EXPECTED_LARGE_DEFAULT_WORKER_COUNT=1
fi
mkdir -p "$TASK_TMP/fixture"
printf 'hit alpha\nmiss alpha\n' > "$TASK_TMP/fixture/alpha.txt"
printf 'miss beta\nhit beta\n' > "$TASK_TMP/fixture/beta.txt"
mkdir -p "$TASK_TMP/regex-literal-fixture"
printf 'needle alpha\nmiss alpha\n' > "$TASK_TMP/regex-literal-fixture/alpha.txt"
printf 'miss beta\nneedle beta\n' > "$TASK_TMP/regex-literal-fixture/beta.txt"
mkdir -p "$TASK_TMP/context-fixture"
printf 'before-a\nhit first\nafter-a\ngap-a\ngap-b\nhit second\nafter-b\n' \
    > "$TASK_TMP/context-fixture/alpha.txt"
printf 'before-b\nmiss-b\nhit third\nafter-c\n' \
    > "$TASK_TMP/context-fixture/beta.txt"
mkdir -p "$TASK_TMP/queue-fixture"
for ((index = 1; index <= 96; index++)); do
    printf 'hit file-%03d\nmiss\n' "$index" > "$TASK_TMP/queue-fixture/file-$index.txt"
done
mkdir -p "$TASK_TMP/flush-fixture"
# Exercise byte-for-byte parity when each worker emits more than 1 MiB.
for ((index = 1; index <= 4; index++)); do
    awk -v file="$index" 'BEGIN { for (i = 1; i <= 60000; i++) printf "hit file-%d row-%05d\n", file, i }' \
        > "$TASK_TMP/flush-fixture/file-$index.txt"
done
mkdir -p "$TASK_TMP/large-auto-fixture"
for ((index = 1; index <= 4; index++)); do
    awk 'BEGIN { print "hit auto"; for (i = 1; i <= 140000; i++) print "miss auto" }' \
        > "$TASK_TMP/large-auto-fixture/file-$index.txt"
done
mkdir -p "$TASK_TMP/aggregate-auto-fixture"
for ((index = 1; index <= 40; index++)); do
    awk 'BEGIN { print "hit auto"; for (i = 1; i <= 100000; i++) print "miss auto" }' \
        > "$TASK_TMP/aggregate-auto-fixture/file-$index.txt"
done
mkdir -p "$TASK_TMP/dense-auto-fixture" "$TASK_TMP/sparse-auto-fixture"
mkdir -p "$TASK_TMP/dense-context-auto-fixture" "$TASK_TMP/high-collision-context-fixture"
for ((index = 1; index <= 24; index++)); do
    awk -v file="$index" 'BEGIN {
        for (i = 1; i <= 16000; i++) {
            kind = (i % 2 == 0) ? "hit" : "miss"
            printf "%s dense file-%02d row-%05d\n", kind, file, i
        }
    }' > "$TASK_TMP/dense-auto-fixture/file-$index.txt"
    awk -v file="$index" 'BEGIN {
        for (i = 1; i <= 16000; i++) {
            kind = (i % 101 == 0) ? "hit" : "miss"
            printf "%s sparse file-%02d row-%05d\n", kind, file, i
        }
    }' > "$TASK_TMP/sparse-auto-fixture/file-$index.txt"
    start_row=$(((index - 1) * 25000))
    awk -v start_row="$start_row" 'BEGIN {
        for (i = 1; i <= 25000; i++) {
            row = start_row + i
            value = (row % 2 == 0) ? "needle" : "haystack"
            printf "row-%06d %s\n", row, value
        }
    }' > "$TASK_TMP/dense-context-auto-fixture/file-$index.txt"
    awk -v start_row="$start_row" 'BEGIN {
        for (i = 1; i <= 25000; i++) {
            row = start_row + i
            printf "row-%06d nexdle\n", row
        }
    }' > "$TASK_TMP/high-collision-context-fixture/file-$index.txt"
done
mkdir -p "$TASK_TMP/high-fanout-auto-fixture"
mkdir -p "$TASK_TMP/high-fanout-dense-context-fixture"
mkdir -p "$TASK_TMP/small-file-context-fixture"
for ((index = 1; index <= 24; index++)); do
    printf 'miss small-context-%04d\n' "$index" \
        > "$TASK_TMP/small-file-context-fixture/file-$index.txt"
done
for ((index = 1; index <= 1024; index++)); do
    value=miss
    if (( index % 101 == 0 || index % 251 == 0 )); then value=hit; fi
    printf -v filename 'file-%04d.txt' "$index"
    printf '%s high-fanout-%04d\n' "$value" "$index" \
        > "$TASK_TMP/high-fanout-auto-fixture/$filename"
    value=miss
    if (( index % 2 == 0 )); then value=hit; fi
    printf '%s high-fanout-dense-%04d\n' "$value" "$index" \
        > "$TASK_TMP/high-fanout-dense-context-fixture/$filename"
done

(
    cd "$TASK_TMP/fixture"
    RIPGREP_THREADS=1 "$BIN" --threads 2 --debug --no-heading -n hit . \
        > "$TASK_TMP/actual" 2> "$TASK_TMP/debug"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n hit . \
        > "$TASK_TMP/default-actual" 2> "$TASK_TMP/default-debug"
    RIPGREP_THREADS=2 "$BIN" --debug --no-heading -n hit . \
        > "$TASK_TMP/env-actual" 2> "$TASK_TMP/env-debug"
    RIPGREP_THREADS=2 "$BIN" --threads 1 --debug --no-heading -n hit . \
        > "$TASK_TMP/single-actual" 2> "$TASK_TMP/single-debug"
    RIPGREP_THREADS=1 "$BIN" --threads 2 --debug --no-heading -n hit \
        > "$TASK_TMP/implicit-actual" 2> "$TASK_TMP/implicit-debug"
    RIPGREP_THREADS=2 "$BIN" --sort path --debug --no-heading -n hit . \
        > "$TASK_TMP/sorted-actual" 2> "$TASK_TMP/sorted-debug"
    RIPGREP_THREADS=2 "$BIN" --threads 2 --debug --no-heading -n -C 1 hit . \
        > "$TASK_TMP/context-actual" 2> "$TASK_TMP/context-debug"
    RIPGREP_THREADS=2 "$BIN" --threads 2 --json hit . > "$TASK_TMP/json"
    RIPGREP_THREADS=2 "$BIN" --threads 2 --stats -n hit . > "$TASK_TMP/stats"
    RIPGREP_THREADS=1 "$BIN" --threads 1 --no-heading -n -C 1 hit . > "$TASK_TMP/context-expected"
)

(
    cd "$TASK_TMP/regex-literal-fixture"
    RIPGREP_THREADS=1 "$BIN" --threads 2 --debug --no-heading -n needle . \
        > "$TASK_TMP/regex-literal-actual" 2> "$TASK_TMP/regex-literal-debug"
    RIPGREP_THREADS=1 rg --threads 1 --no-heading -n needle . \
        > "$TASK_TMP/regex-literal-expected"
)

(
    cd "$TASK_TMP/context-fixture"
    RIPGREP_THREADS=1 "$BIN" --threads 1 --no-heading -n -B 1 -A 1 hit . \
        > "$TASK_TMP/context-options-expected"
    RIPGREP_THREADS=2 "$BIN" --threads 2 --debug --no-heading -n -B 1 -A 1 hit . \
        > "$TASK_TMP/context-options-actual" 2> "$TASK_TMP/context-options-debug"
    RIPGREP_THREADS=1 "$BIN" --threads 1 --no-heading -n -B 1 -A 1 --context-separator=GROUP hit . \
        > "$TASK_TMP/context-separator-expected"
    RIPGREP_THREADS=2 "$BIN" --threads 2 --no-heading -n -B 1 -A 1 --context-separator=GROUP hit . \
        > "$TASK_TMP/context-separator-actual"
    RIPGREP_THREADS=1 "$BIN" --threads 1 --no-heading -n -B 1 -A 1 --no-context-separator hit . \
        > "$TASK_TMP/context-no-separator-expected"
    RIPGREP_THREADS=2 "$BIN" --threads 2 --no-heading -n -B 1 -A 1 --no-context-separator hit . \
        > "$TASK_TMP/context-no-separator-actual"
)

printf './alpha.txt:1:hit alpha\n./beta.txt:2:hit beta\n' > "$TASK_TMP/expected"
printf 'alpha.txt:1:hit alpha\nbeta.txt:2:hit beta\n' > "$TASK_TMP/implicit-expected"
LC_ALL=C sort "$TASK_TMP/expected" > "$TASK_TMP/expected.sorted"
LC_ALL=C sort "$TASK_TMP/actual" > "$TASK_TMP/actual.sorted"
diff -u "$TASK_TMP/expected.sorted" "$TASK_TMP/actual.sorted"
LC_ALL=C sort "$TASK_TMP/regex-literal-expected" > "$TASK_TMP/regex-literal-expected.sorted"
LC_ALL=C sort "$TASK_TMP/regex-literal-actual" > "$TASK_TMP/regex-literal-actual.sorted"
diff -u "$TASK_TMP/regex-literal-expected.sorted" "$TASK_TMP/regex-literal-actual.sorted"
if ! rg -Fq "using $EXPECTED_WORKER_COUNT thread(s)" "$TASK_TMP/regex-literal-debug"; then
    printf 'regex-literal search did not use the expected worker count %s; got:\n' \
        "$EXPECTED_WORKER_COUNT" >&2
    cat "$TASK_TMP/regex-literal-debug" >&2
    exit 1
fi
rg -Fq "using $EXPECTED_WORKER_COUNT thread(s)" "$TASK_TMP/debug"
LC_ALL=C sort "$TASK_TMP/default-actual" > "$TASK_TMP/default-actual.sorted"
diff -u "$TASK_TMP/expected.sorted" "$TASK_TMP/default-actual.sorted"
if ! rg -Fq "using $EXPECTED_DEFAULT_WORKER_COUNT thread(s)" "$TASK_TMP/default-debug"; then
    printf 'expected default worker count %s, got:\n' "$EXPECTED_DEFAULT_WORKER_COUNT" >&2
    cat "$TASK_TMP/default-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/large-auto-fixture"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n hit . \
        > "$TASK_TMP/large-auto-actual" 2> "$TASK_TMP/large-auto-debug"
    rg --no-heading -n hit . > "$TASK_TMP/large-auto-expected"
)
LC_ALL=C sort "$TASK_TMP/large-auto-expected" > "$TASK_TMP/large-auto-expected.sorted"
LC_ALL=C sort "$TASK_TMP/large-auto-actual" > "$TASK_TMP/large-auto-actual.sorted"
diff -u "$TASK_TMP/large-auto-expected.sorted" "$TASK_TMP/large-auto-actual.sorted"
if ! rg -Fq "using $EXPECTED_LARGE_DEFAULT_WORKER_COUNT thread(s)" "$TASK_TMP/large-auto-debug"; then
    printf 'expected large-input default worker count %s, got:\n' \
        "$EXPECTED_LARGE_DEFAULT_WORKER_COUNT" >&2
    cat "$TASK_TMP/large-auto-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/aggregate-auto-fixture"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n hit . \
        > "$TASK_TMP/aggregate-auto-actual" 2> "$TASK_TMP/aggregate-auto-debug"
    rg --no-heading -n hit . > "$TASK_TMP/aggregate-auto-expected"
)
LC_ALL=C sort "$TASK_TMP/aggregate-auto-expected" > "$TASK_TMP/aggregate-auto-expected.sorted"
LC_ALL=C sort "$TASK_TMP/aggregate-auto-actual" > "$TASK_TMP/aggregate-auto-actual.sorted"
diff -u "$TASK_TMP/aggregate-auto-expected.sorted" "$TASK_TMP/aggregate-auto-actual.sorted"
if ! rg -Fq "using $EXPECTED_LARGE_DEFAULT_WORKER_COUNT thread(s)" "$TASK_TMP/aggregate-auto-debug"; then
    printf 'expected aggregate-input default worker count %s, got:\n' \
        "$EXPECTED_LARGE_DEFAULT_WORKER_COUNT" >&2
    cat "$TASK_TMP/aggregate-auto-debug" >&2
    exit 1
fi
aggregate_worker_path_count=$(awk '
    /search path:/ { search_paths++ }
    /using [0-9]+ thread\(s\)/ { print search_paths; found = 1; exit }
    END { if (!found) exit 1 }
' "$TASK_TMP/aggregate-auto-debug")
if (( aggregate_worker_path_count > 10 )); then
    printf 'automatic search waited through %s paths before starting workers; expected at most 10\n' \
        "$aggregate_worker_path_count" >&2
    cat "$TASK_TMP/aggregate-auto-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/dense-auto-fixture"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n hit . \
        > "$TASK_TMP/dense-auto-actual" 2> "$TASK_TMP/dense-auto-debug"
    rg --no-heading -n hit . > "$TASK_TMP/dense-auto-expected"
)
LC_ALL=C sort "$TASK_TMP/dense-auto-expected" > "$TASK_TMP/dense-auto-expected.sorted"
LC_ALL=C sort "$TASK_TMP/dense-auto-actual" > "$TASK_TMP/dense-auto-actual.sorted"
diff -u "$TASK_TMP/dense-auto-expected.sorted" "$TASK_TMP/dense-auto-actual.sorted"
if ! rg -Fq "using $EXPECTED_LARGE_DEFAULT_WORKER_COUNT thread(s)" "$TASK_TMP/dense-auto-debug"; then
    printf 'dense small-file search did not choose the expected worker count %s; got:\n' \
        "$EXPECTED_LARGE_DEFAULT_WORKER_COUNT" >&2
    cat "$TASK_TMP/dense-auto-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/dense-context-auto-fixture"
    if env -u RIPGREP_THREADS "$BIN" --debug --no-heading -C 1 -F needle . \
        > "$TASK_TMP/dense-context-auto-actual" 2> "$TASK_TMP/dense-context-auto-debug"; then
        dense_context_actual_status=0
    else
        dense_context_actual_status=$?
    fi
    if rg --no-heading -C 1 -F needle . > "$TASK_TMP/dense-context-auto-expected"; then
        dense_context_expected_status=0
    else
        dense_context_expected_status=$?
    fi
    if "$BIN" --threads 1 --no-heading -C 1 -F needle . \
        > "$TASK_TMP/dense-context-auto-baseline"; then
        dense_context_baseline_status=0
    else
        dense_context_baseline_status=$?
    fi
    if grep -r -H -C 1 --group-separator=-- -F needle . \
        > "$TASK_TMP/dense-context-auto-grep-expected"; then
        dense_context_grep_status=0
    else
        dense_context_grep_status=$?
    fi
    [[ "$dense_context_actual_status" -eq "$dense_context_expected_status" ]] || {
        printf 'dense context exit status differed: gg=%s rg=%s\n' \
            "$dense_context_actual_status" "$dense_context_expected_status" >&2
        exit 1
    }
    [[ "$dense_context_actual_status" -eq "$dense_context_baseline_status" ]] || {
        printf 'dense context exit status differed: gg=%s single-thread=%s\n' \
            "$dense_context_actual_status" "$dense_context_baseline_status" >&2
        exit 1
    }
    [[ "$dense_context_actual_status" -eq "$dense_context_grep_status" ]] || {
        printf 'dense context exit status differed: gg=%s grep=%s\n' \
            "$dense_context_actual_status" "$dense_context_grep_status" >&2
        exit 1
    }
)
LC_ALL=C sort "$TASK_TMP/dense-context-auto-expected" > "$TASK_TMP/dense-context-auto-expected.sorted"
LC_ALL=C sort "$TASK_TMP/dense-context-auto-actual" > "$TASK_TMP/dense-context-auto-actual.sorted"
LC_ALL=C sort "$TASK_TMP/dense-context-auto-baseline" > "$TASK_TMP/dense-context-auto-baseline.sorted"
LC_ALL=C sort "$TASK_TMP/dense-context-auto-grep-expected" \
    > "$TASK_TMP/dense-context-auto-grep-expected.sorted"
if ! rg -Fq "using $EXPECTED_LARGE_DEFAULT_WORKER_COUNT thread(s)" \
    "$TASK_TMP/dense-context-auto-debug"; then
    printf 'dense context search did not choose the expected worker count %s; got:\n' \
        "$EXPECTED_LARGE_DEFAULT_WORKER_COUNT" >&2
    tail -n 5 "$TASK_TMP/dense-context-auto-debug" >&2
    exit 1
fi
if ! diff -u "$TASK_TMP/dense-context-auto-baseline.sorted" "$TASK_TMP/dense-context-auto-actual.sorted"; then
    printf 'dense context output counts (single-thread, auto, ripgrep, grep):\n' >&2
    wc -l "$TASK_TMP/dense-context-auto-baseline.sorted" \
        "$TASK_TMP/dense-context-auto-actual.sorted" \
        "$TASK_TMP/dense-context-auto-expected.sorted" \
        "$TASK_TMP/dense-context-auto-grep-expected.sorted" >&2
    for output in dense-context-auto-baseline dense-context-auto-actual \
        dense-context-auto-expected dense-context-auto-grep-expected; do
        printf '%s separators: ' "$output" >&2
        rg -c '^--$' "$TASK_TMP/$output.sorted" >&2 || true
    done
    exit 1
fi
diff -u "$TASK_TMP/dense-context-auto-expected.sorted" "$TASK_TMP/dense-context-auto-actual.sorted"
diff -u "$TASK_TMP/dense-context-auto-grep-expected.sorted" "$TASK_TMP/dense-context-auto-actual.sorted"
(
    cd "$TASK_TMP/high-collision-context-fixture"
    if env -u RIPGREP_THREADS "$BIN" --debug --no-heading -C 1 -F needle . \
        > "$TASK_TMP/high-collision-context-actual" \
        2> "$TASK_TMP/high-collision-context-debug"; then
        high_collision_context_actual_status=0
    else
        high_collision_context_actual_status=$?
    fi
    if rg --no-heading -C 1 -F needle . > "$TASK_TMP/high-collision-context-expected"; then
        high_collision_context_expected_status=0
    else
        high_collision_context_expected_status=$?
    fi
    if grep -r -H -C 1 --group-separator=-- -F needle . \
        > "$TASK_TMP/high-collision-context-grep-expected"; then
        high_collision_context_grep_status=0
    else
        high_collision_context_grep_status=$?
    fi
    [[ "$high_collision_context_actual_status" -eq "$high_collision_context_expected_status" ]] || {
        printf 'high-collision context exit status differed: gg=%s rg=%s\n' \
            "$high_collision_context_actual_status" "$high_collision_context_expected_status" >&2
        exit 1
    }
    [[ "$high_collision_context_actual_status" -eq "$high_collision_context_grep_status" ]] || {
        printf 'high-collision context exit status differed: gg=%s grep=%s\n' \
            "$high_collision_context_actual_status" "$high_collision_context_grep_status" >&2
        exit 1
    }
    [[ "$high_collision_context_actual_status" -eq 1 ]] || {
        printf 'high-collision context control should have no matches; status=%s\n' \
            "$high_collision_context_actual_status" >&2
        exit 1
    }
)
diff -u "$TASK_TMP/high-collision-context-expected" "$TASK_TMP/high-collision-context-actual"
diff -u "$TASK_TMP/high-collision-context-grep-expected" "$TASK_TMP/high-collision-context-actual"
if ! rg -Fq 'using 1 thread(s)' "$TASK_TMP/high-collision-context-debug"; then
    printf 'high-collision no-match context unexpectedly enabled workers; got:\n' >&2
    tail -n 5 "$TASK_TMP/high-collision-context-debug" >&2
    exit 1
fi

check_profiled_false_prefix_selector() {
    local label="$1" mode="$2" pattern="$3"
    local actual_status single_status rg_status grep_status
    local -a gg_args rg_args grep_args
    if [[ "$mode" == fixed ]]; then
        gg_args=(-F "$pattern")
        rg_args=(-F -- "$pattern")
        grep_args=(-r -H -F -- "$pattern")
    else
        gg_args=("$pattern")
        rg_args=(-- "$pattern")
        grep_args=(-r -H -E -- "$pattern")
    fi
    if env -u RIPGREP_THREADS "$BIN" --debug --no-heading "${gg_args[@]}" . \
        > "$TASK_TMP/$label-auto" 2> "$TASK_TMP/$label-debug"; then
        actual_status=0
    else
        actual_status=$?
    fi
    if "$BIN" --threads 1 --no-heading "${gg_args[@]}" . \
        > "$TASK_TMP/$label-single"; then
        single_status=0
    else
        single_status=$?
    fi
    if rg --no-heading "${rg_args[@]}" . > "$TASK_TMP/$label-rg"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if grep "${grep_args[@]}" . > "$TASK_TMP/$label-grep"; then
        grep_status=0
    else
        grep_status=$?
    fi
    [[ "$actual_status" -eq 1 && "$single_status" -eq 1 \
        && "$rg_status" -eq 1 && "$grep_status" -eq 1 ]] || {
        printf '%s profiled false-prefix statuses differed: auto=%s single=%s rg=%s grep=%s\n' \
            "$label" "$actual_status" "$single_status" "$rg_status" "$grep_status" >&2
        exit 1
    }
    for expected in single rg grep; do
        if ! cmp -s "$TASK_TMP/$label-$expected" "$TASK_TMP/$label-auto"; then
            printf '%s profiled false-prefix output differed from %s\n' \
                "$label" "$expected" >&2
            exit 1
        fi
    done
    if ! rg -Fq 'using 1 thread(s)' "$TASK_TMP/$label-debug"; then
        printf '%s profiled false-prefix search unexpectedly enabled workers; got:\n' \
            "$label" >&2
        tail -n 5 "$TASK_TMP/$label-debug" >&2
        exit 1
    fi
}
(
    cd "$TASK_TMP/high-collision-context-fixture"
    check_profiled_false_prefix_selector profiled-false-prefix-fixed fixed needle
    check_profiled_false_prefix_selector profiled-false-prefix-literal-regex regex needle
    check_profiled_false_prefix_selector profiled-false-prefix-full-regex regex \
        'needle|target-[0-9]{2}'
)

(
    cd "$TASK_TMP/sparse-auto-fixture"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n hit . \
        > "$TASK_TMP/sparse-auto-actual" 2> "$TASK_TMP/sparse-auto-debug"
    rg --no-heading -n hit . > "$TASK_TMP/sparse-auto-expected"
)
LC_ALL=C sort "$TASK_TMP/sparse-auto-expected" > "$TASK_TMP/sparse-auto-expected.sorted"
LC_ALL=C sort "$TASK_TMP/sparse-auto-actual" > "$TASK_TMP/sparse-auto-actual.sorted"
diff -u "$TASK_TMP/sparse-auto-expected.sorted" "$TASK_TMP/sparse-auto-actual.sorted"
if ! rg -Fq 'using 1 thread(s)' "$TASK_TMP/sparse-auto-debug"; then
    printf 'sparse small-file search unexpectedly enabled workers; got:\n' >&2
    cat "$TASK_TMP/sparse-auto-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/high-fanout-auto-fixture"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n hit . \
        > "$TASK_TMP/high-fanout-auto-actual" 2> "$TASK_TMP/high-fanout-auto-debug"
    rg --no-heading -n hit . > "$TASK_TMP/high-fanout-auto-expected"
)
LC_ALL=C sort "$TASK_TMP/high-fanout-auto-expected" > "$TASK_TMP/high-fanout-auto-expected.sorted"
LC_ALL=C sort "$TASK_TMP/high-fanout-auto-actual" > "$TASK_TMP/high-fanout-auto-actual.sorted"
diff -u "$TASK_TMP/high-fanout-auto-expected.sorted" "$TASK_TMP/high-fanout-auto-actual.sorted"
if ! rg -Fq "using $EXPECTED_LARGE_DEFAULT_WORKER_COUNT thread(s)" \
    "$TASK_TMP/high-fanout-auto-debug"; then
    printf 'many-small-file search did not choose the expected worker count %s; got:\n' \
        "$EXPECTED_LARGE_DEFAULT_WORKER_COUNT" >&2
    tail -n 5 "$TASK_TMP/high-fanout-auto-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/small-file-context-fixture"
    if env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n -C 1 absent . \
        > "$TASK_TMP/small-file-context-actual" \
        2> "$TASK_TMP/small-file-context-debug"; then
        actual_status=0
    else
        actual_status=$?
    fi
    if rg --no-heading -n -C 1 absent . > "$TASK_TMP/small-file-context-expected"; then
        expected_status=0
    else
        expected_status=$?
    fi
    [[ "$actual_status" -eq "$expected_status" ]] || {
        printf 'small-file context exit status differed: gg=%s rg=%s\n' \
            "$actual_status" "$expected_status" >&2
        exit 1
    }
    diff -u "$TASK_TMP/small-file-context-expected" "$TASK_TMP/small-file-context-actual"
)
if ! rg -Fq 'using 1 thread(s)' "$TASK_TMP/small-file-context-debug"; then
    printf 'small-file context search should stay sequential; worker log:\n' >&2
    rg -F 'using ' "$TASK_TMP/small-file-context-debug" >&2 || true
    exit 1
fi
(
    cd "$TASK_TMP/high-fanout-auto-fixture"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n -C 1 hit . \
        > "$TASK_TMP/high-fanout-context-actual" 2> "$TASK_TMP/high-fanout-context-debug"
    rg --no-heading -n -C 1 hit . > "$TASK_TMP/high-fanout-context-expected"
)
LC_ALL=C sort "$TASK_TMP/high-fanout-context-expected" > "$TASK_TMP/high-fanout-context-expected.sorted"
LC_ALL=C sort "$TASK_TMP/high-fanout-context-actual" > "$TASK_TMP/high-fanout-context-actual.sorted"
diff -u "$TASK_TMP/high-fanout-context-expected.sorted" "$TASK_TMP/high-fanout-context-actual.sorted"
if ! rg -Fq "using $EXPECTED_LARGE_DEFAULT_WORKER_COUNT thread(s)" \
    "$TASK_TMP/high-fanout-context-debug"; then
    printf 'high-fanout context search did not choose the expected worker count %s; got:\n' \
        "$EXPECTED_LARGE_DEFAULT_WORKER_COUNT" >&2
    tail -n 5 "$TASK_TMP/high-fanout-context-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/high-fanout-dense-context-fixture"
    env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n -C 1 hit . \
        > "$TASK_TMP/high-fanout-dense-context-actual" \
        2> "$TASK_TMP/high-fanout-dense-context-debug"
    rg --no-heading -n -C 1 hit . > "$TASK_TMP/high-fanout-dense-context-expected"
)
LC_ALL=C sort "$TASK_TMP/high-fanout-dense-context-expected" \
    > "$TASK_TMP/high-fanout-dense-context-expected.sorted"
LC_ALL=C sort "$TASK_TMP/high-fanout-dense-context-actual" \
    > "$TASK_TMP/high-fanout-dense-context-actual.sorted"
diff -u "$TASK_TMP/high-fanout-dense-context-expected.sorted" \
    "$TASK_TMP/high-fanout-dense-context-actual.sorted"
if ! rg -Fq "using $EXPECTED_LARGE_DEFAULT_WORKER_COUNT thread(s)" \
    "$TASK_TMP/high-fanout-dense-context-debug"; then
    printf 'dense high-fanout context search did not choose the expected worker count %s; got:\n' \
        "$EXPECTED_LARGE_DEFAULT_WORKER_COUNT" >&2
    tail -n 5 "$TASK_TMP/high-fanout-dense-context-debug" >&2
    exit 1
fi
(
    cd "$TASK_TMP/dense-auto-fixture"
    if env -u RIPGREP_THREADS "$BIN" --debug --no-heading -n absent . \
        > "$TASK_TMP/no-match-auto-actual" 2> "$TASK_TMP/no-match-auto-debug"; then
        printf 'no-match small-file search unexpectedly returned success\n' >&2
        exit 1
    else
        search_status=$?
        [[ "$search_status" -eq 1 ]] || exit "$search_status"
    fi
)
[[ ! -s "$TASK_TMP/no-match-auto-actual" ]]
if ! rg -Fq 'using 1 thread(s)' "$TASK_TMP/no-match-auto-debug"; then
    printf 'no-match small-file search unexpectedly enabled workers; got:\n' >&2
    cat "$TASK_TMP/no-match-auto-debug" >&2
    exit 1
fi
LC_ALL=C sort "$TASK_TMP/implicit-expected" > "$TASK_TMP/implicit-expected.sorted"
LC_ALL=C sort "$TASK_TMP/implicit-actual" > "$TASK_TMP/implicit-actual.sorted"
diff -u "$TASK_TMP/implicit-expected.sorted" "$TASK_TMP/implicit-actual.sorted"
rg -Fq "using $EXPECTED_WORKER_COUNT thread(s)" "$TASK_TMP/implicit-debug"

LC_ALL=C sort "$TASK_TMP/env-actual" > "$TASK_TMP/env-actual.sorted"
diff -u "$TASK_TMP/expected.sorted" "$TASK_TMP/env-actual.sorted"
rg -Fq "using $EXPECTED_WORKER_COUNT thread(s)" "$TASK_TMP/env-debug"
LC_ALL=C sort "$TASK_TMP/single-actual" > "$TASK_TMP/single-actual.sorted"
diff -u "$TASK_TMP/expected.sorted" "$TASK_TMP/single-actual.sorted"
rg -Fq 'using 1 thread(s)' "$TASK_TMP/single-debug"
LC_ALL=C sort "$TASK_TMP/sorted-actual" > "$TASK_TMP/sorted-actual.sorted"
diff -u "$TASK_TMP/expected.sorted" "$TASK_TMP/sorted-actual.sorted"
rg -Fq 'using 1 thread(s)' "$TASK_TMP/sorted-debug"

LC_ALL=C sort "$TASK_TMP/context-expected" > "$TASK_TMP/context-expected.sorted"
LC_ALL=C sort "$TASK_TMP/context-actual" > "$TASK_TMP/context-actual.sorted"
diff -u "$TASK_TMP/context-expected.sorted" "$TASK_TMP/context-actual.sorted"
if ! rg -Fq "using $EXPECTED_WORKER_COUNT thread(s)" "$TASK_TMP/context-debug"; then
    printf 'context search did not use the expected worker count %s; got:\n' "$EXPECTED_WORKER_COUNT" >&2
    cat "$TASK_TMP/context-debug" >&2
    exit 1
fi
for mode in options separator no-separator; do
    LC_ALL=C sort "$TASK_TMP/context-$mode-expected" > "$TASK_TMP/context-$mode-expected.sorted"
    LC_ALL=C sort "$TASK_TMP/context-$mode-actual" > "$TASK_TMP/context-$mode-actual.sorted"
    diff -u "$TASK_TMP/context-$mode-expected.sorted" "$TASK_TMP/context-$mode-actual.sorted"
done
rg -Fq "using $EXPECTED_WORKER_COUNT thread(s)" "$TASK_TMP/context-options-debug"

jq -es '[.[] | select(.type == "match")] | length == 2' "$TASK_TMP/json"
jq -e 'select(.type == "summary") | .data.stats.matches == 2 and .data.stats.searches == 2 and .data.stats.searches_with_match == 2' "$TASK_TMP/json"
rg -q '^2 matches$' "$TASK_TMP/stats"
rg -q '^2 matched lines$' "$TASK_TMP/stats"
rg -q '^2 files contained matches$' "$TASK_TMP/stats"
rg -q '^2 files searched$' "$TASK_TMP/stats"
rg -q '^46 bytes printed$' "$TASK_TMP/stats"

(
    cd "$TASK_TMP/queue-fixture"
    RIPGREP_THREADS=1 "$BIN" --threads 1 --no-heading -n hit . > "$TASK_TMP/queue-expected"
    RIPGREP_THREADS=4 "$BIN" --threads 4 --no-heading -n hit . > "$TASK_TMP/queue-actual"
    RIPGREP_THREADS=4 "$BIN" --threads 4 --stats -n hit . > "$TASK_TMP/queue-stats"
)
LC_ALL=C sort "$TASK_TMP/queue-expected" > "$TASK_TMP/queue-expected.sorted"
LC_ALL=C sort "$TASK_TMP/queue-actual" > "$TASK_TMP/queue-actual.sorted"
diff -u "$TASK_TMP/queue-expected.sorted" "$TASK_TMP/queue-actual.sorted"
rg -q '^96 matches$' "$TASK_TMP/queue-stats"
rg -q '^96 matched lines$' "$TASK_TMP/queue-stats"
rg -q '^96 files contained matches$' "$TASK_TMP/queue-stats"
rg -q '^96 files searched$' "$TASK_TMP/queue-stats"

(
    cd "$TASK_TMP/flush-fixture"
    rg --no-heading -n hit . > "$TASK_TMP/flush-expected"
    RIPGREP_THREADS=1 "$BIN" --threads 1 --no-heading -n hit . > "$TASK_TMP/flush-single"
    RIPGREP_THREADS=4 "$BIN" --threads 4 --no-heading -n hit . > "$TASK_TMP/flush-parallel"
)
LC_ALL=C sort "$TASK_TMP/flush-expected" > "$TASK_TMP/flush-expected.sorted"
LC_ALL=C sort "$TASK_TMP/flush-single" > "$TASK_TMP/flush-single.sorted"
LC_ALL=C sort "$TASK_TMP/flush-parallel" > "$TASK_TMP/flush-parallel.sorted"
diff -u "$TASK_TMP/flush-expected.sorted" "$TASK_TMP/flush-single.sorted"
diff -u "$TASK_TMP/flush-expected.sorted" "$TASK_TMP/flush-parallel.sorted"

printf 'parallel search regression passed\n'
