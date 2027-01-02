#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BASELINE_REF=${BENCH_FIXED_FOLD_BASELINE_REF:-1976fd7}
CURRENT_REF=${BENCH_FIXED_FOLD_CURRENT_REF:-9e73605}
CPU=${BENCH_FIXED_FOLD_CPU:-9}
FILES=${BENCH_FIXED_FOLD_FILES:-24}
ROWS=${BENCH_FIXED_FOLD_ROWS_PER_FILE:-250000}
ROUNDS=${BENCH_FIXED_FOLD_ROUNDS:-3}
SAMPLES=${BENCH_FIXED_FOLD_SAMPLES:-7}
REPORT=${BENCH_FIXED_FOLD_REPORT:-}
for value in "$FILES" "$ROWS" "$ROUNDS" "$SAMPLES"; do
    [[ "$value" =~ ^[1-9][0-9]*$ ]] || { printf 'invalid integer: %s\n' "$value" >&2; exit 2; }
done
[[ $((ROUNDS % 2)) -eq 1 && $((SAMPLES % 2)) -eq 1 ]] || {
    printf '%s\n' 'round and sample counts must be odd' >&2; exit 2;
}
[[ "$CPU" =~ ^[0-9]+$ ]] || { printf 'invalid CPU: %s\n' "$CPU" >&2; exit 2; }

BASELINE_COMMIT=$(git -C "$ROOT" rev-parse --verify "$BASELINE_REF^{commit}")
CURRENT_COMMIT=$(git -C "$ROOT" rev-parse --verify "$CURRENT_REF^{commit}")
git -C "$ROOT" diff --quiet "$CURRENT_COMMIT" -- src || {
    printf 'working src differs from candidate ref %s\n' "$CURRENT_REF" >&2; exit 2;
}
BASELINE_LABEL=${BASELINE_COMMIT:0:7}
CURRENT_LABEL=${CURRENT_COMMIT:0:7}
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-fixed-fold-numbered.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
if [[ -z "$REPORT" ]]; then
    REPORT="$ROOT/build/.codex-checklists/gripgrep-fixed-fold-numbered-${CURRENT_LABEL}-$(date +%Y%m%d-%H%M%S).md"
elif [[ "$REPORT" != /* ]]; then REPORT="$ROOT/$REPORT"; fi
mkdir -p "${REPORT%/*}"
RAW_REPORT=${REPORT%.md}.tsv
RAW="$TASK_TMP/raw.tsv"
REPORT_STAGE="$TASK_TMP/report.md"
printf 'case\ttool\tround\tsample\telapsed_ns\n' > "$RAW"

build_snapshot() {
    local ref="$1" label="$2"
    local snapshot="$TASK_TMP/$label" output="$TASK_TMP/gg-$label"
    mkdir -p "$snapshot"
    git -C "$ROOT" archive "$ref" src | tar -x -C "$snapshot"
    local count_source="$snapshot/src/context_count.c"
    if [[ -f "$count_source" ]]; then
        GRIPGREP_REAL_CC=/usr/bin/cc GRIPGREP_CONTEXT_COUNT_SOURCE="$count_source" \
            make -C "$ROOT" goose ARGS="build $snapshot/src/gripgrep.goose -o $output --cc $ROOT/scripts/gcc-context-count.sh"
    else
        make -C "$ROOT" goose ARGS="build $snapshot/src/gripgrep.goose -o $output --cc /usr/bin/cc"
    fi
}
build_snapshot "$BASELINE_COMMIT" baseline
build_snapshot "$CURRENT_COMMIT" current
BASELINE_BIN="$TASK_TMP/gg-baseline"
CURRENT_BIN="$TASK_TMP/gg-current"
command -v rg >/dev/null
command -v grep >/dev/null

FIXTURES="$TASK_TMP/corpus"
mkdir -p "$FIXTURES"
declare -A HASH BYTES STATUS OUT_BYTES
for case_name in sparse dense miss; do
    dir="$FIXTURES/$case_name"
    mkdir -p "$dir"
    case "$case_name" in sparse) every=101 ;; dense) every=2 ;; miss) every=0 ;; esac
    for ((file = 1; file <= FILES; file++)); do
        printf -v name 'file-%02d.txt' "$file"
        start=$(((file - 1) * ROWS))
        awk -v rows="$ROWS" -v start="$start" -v every="$every" 'BEGIN {
            for (i = 1; i <= rows; i++) {
                row = start + i
                if (every > 0 && row % every == 0) token = "NEEDLE"
                else token = "nexxxxxx"
                printf "row-%06d %s\n", row, token
            }
        }' > "$dir/$name"
    done
    HASH[$case_name]=$(cd "$dir" && sha256sum file-*.txt | sha256sum | awk '{print $1}')
    BYTES[$case_name]=$(cat "$dir"/file-*.txt | wc -c)
    if [[ "$case_name" == miss ]]; then STATUS[$case_name]=1; else STATUS[$case_name]=0; fi
done

command_for() {
    local tool="$1"
    local -a operands=()
    for ((file = 1; file <= FILES; file++)); do printf -v name 'file-%02d.txt' "$file"; operands+=("$name"); done
    case "$tool" in
        baseline) CMD=("$BASELINE_BIN" --no-mmap --threads 1 --color=never -F -i -n -b -o -- needle "${operands[@]}") ;;
        candidate) CMD=("$CURRENT_BIN" --no-mmap --threads 1 --color=never -F -i -n -b -o -- needle "${operands[@]}") ;;
        rg) CMD=(rg --no-mmap --threads 1 --color=never -F -i -n -b -o -- needle "${operands[@]}") ;;
        grep) CMD=(grep --color=never -F -i -n -b -o -- needle "${operands[@]}") ;;
    esac
}
run_capture() {
    local case_name="$1" label="$2" out="$3" err="$4" status=0
    shift 4
    if (cd "$FIXTURES/$case_name" && LC_ALL=C LANG=C RIPGREP_CONFIG_PATH=/dev/null \
        HOME="$TASK_TMP/home" XDG_CONFIG_HOME="$TASK_TMP/xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null "$@") > "$out" 2> "$err"; then status=0
    else status=$?; fi
    printf '%s\n' "$status" > "$TASK_TMP/$label.status"
}
run_timed() {
    local case_name="$1" tool="$2" round="$3" sample="$4" start end status=0
    shift 4
    start=$(date +%s%N)
    if (cd "$FIXTURES/$case_name" && LC_ALL=C LANG=C RIPGREP_CONFIG_PATH=/dev/null \
        HOME="$TASK_TMP/home" XDG_CONFIG_HOME="$TASK_TMP/xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null "$@") > /dev/null 2> "$TASK_TMP/timed.stderr"; then status=0
    else status=$?; fi
    end=$(date +%s%N)
    [[ "$status" == "${STATUS[$case_name]}" && ! -s "$TASK_TMP/timed.stderr" ]] || {
        printf '%s %s timed run failed status/stderr validation\n' "$case_name" "$tool" >&2; return 1;
    }
    printf '%s\t%s\t%s\t%s\t%s\n' "$case_name" "$tool" "$round" "$sample" "$((end-start))" >> "$RAW"
}

TOOLS=(baseline candidate rg grep)
for case_name in sparse dense miss; do
    for tool in "${TOOLS[@]}"; do
        command_for "$tool"
        out="$TASK_TMP/$case_name-$tool.out"; err="$TASK_TMP/$case_name-$tool.err"
        run_capture "$case_name" "$case_name-$tool" "$out" "$err" "${CMD[@]}"
        actual=$(cat "$TASK_TMP/$case_name-$tool.status")
        [[ "$actual" == "${STATUS[$case_name]}" && ! -s "$err" ]] || {
            printf '%s %s preflight failed status/stderr validation\n' "$case_name" "$tool" >&2; exit 1;
        }
    done
    for tool in candidate rg grep; do
        cmp -s "$TASK_TMP/$case_name-baseline.out" "$TASK_TMP/$case_name-$tool.out" || {
            printf '%s stdout differs: baseline vs %s\n' "$case_name" "$tool" >&2
            diff -u "$TASK_TMP/$case_name-baseline.out" "$TASK_TMP/$case_name-$tool.out" | head -n 80 || true
            exit 1
        }
    done
    OUT_BYTES[$case_name]=$(wc -c < "$TASK_TMP/$case_name-baseline.out")
done

for case_name in sparse dense miss; do
    for tool in "${TOOLS[@]}"; do command_for "$tool"; run_timed "$case_name" "$tool" 0 0 "${CMD[@]}"; done
    for ((round=1; round<=ROUNDS; round++)); do
        for ((sample=1; sample<=SAMPLES; sample++)); do
            first=$(((round + sample - 2) % ${#TOOLS[@]}))
            for ((offset=0; offset<${#TOOLS[@]}; offset++)); do
                tool=${TOOLS[$(((first + offset) % ${#TOOLS[@]}))]}
                command_for "$tool"; run_timed "$case_name" "$tool" "$round" "$sample" "${CMD[@]}"
            done
        done
    done
done

median_for() {
    local case_name="$1" tool="$2" round value
    local -a medians=()
    for ((round=1; round<=ROUNDS; round++)); do
        value=$(awk -F '\t' -v c="$case_name" -v t="$tool" -v r="$round" \
            '$1==c && $2==t && $3==r {print $5}' "$RAW" | sort -n | sed -n "$((SAMPLES/2+1))p")
        medians+=("$value")
    done
    printf '%s\n' "${medians[@]}" | sort -n | sed -n "$((ROUNDS/2+1))p"
}
ms() { awk -v n="$1" 'BEGIN {printf "%.3f",n/1000000}'; }
rate() { awk -v b="$1" -v n="$2" 'BEGIN {printf "%.1f",b/(n/1000000000)/1048576}'; }
delta() { awk -v b="$1" -v n="$2" 'BEGIN {printf "%+.2f%%",(n/b-1)*100}'; }

cat > "$REPORT_STAGE" <<EOF
# Fixed case-insensitive numbered match-only comparison

Date: $(date '+%Y-%m-%d %H:%M:%S %Z'). CPU: $CPU. Locale: \`LC_ALL=C\`.
Baseline source: \`$BASELINE_LABEL\`. Candidate source: \`$CURRENT_LABEL\`.
Mode: \`-F -i -n -b -o needle\`; one thread; mmap disabled for Goose and rg.
The corpus used $FILES files with $ROWS rows each. Every row contains uppercase
\`NEEDLE\` or \`nexxxxxx\`. Sparse matches every 101 rows; dense every second;
miss contains no true matches. The near-prefix is present on every nonmatch.

| Case | SHA-256 manifest | Input bytes | Output bytes | Exit |
|---|---|---:|---:|---:|
EOF
for case_name in sparse dense miss; do
    printf '| %s | `%s` | %s | %s | %s |\n' "$case_name" "${HASH[$case_name]}" \
        "${BYTES[$case_name]}" "${OUT_BYTES[$case_name]}" "${STATUS[$case_name]}" >> "$REPORT_STAGE"
done
printf '\nPreflight output, stderr, and status matched across both Goose sources, rg, and grep. Every timed launch checked expected status and empty stderr. Values are median-of-%s round medians from %s samples per tool per round.\n\n' "$ROUNDS" "$SAMPLES" >> "$REPORT_STAGE"
printf '| Case | Tool | Median ms | MiB/s | Δ vs baseline | Δ vs rg | Δ vs grep |\n|---|---|---:|---:|---:|---:|---:|\n' >> "$REPORT_STAGE"
for case_name in sparse dense miss; do
    base=$(median_for "$case_name" baseline); rg_ns=$(median_for "$case_name" rg); grep_ns=$(median_for "$case_name" grep)
    for tool in "${TOOLS[@]}"; do
        n=$(median_for "$case_name" "$tool"); b=—; r=—; g=—
        if [[ "$tool" == candidate ]]; then b=$(delta "$base" "$n"); r=$(delta "$rg_ns" "$n"); g=$(delta "$grep_ns" "$n"); fi
        printf '| %s | %s | %s | %s | %s | %s | %s |\n' "$case_name" "$tool" \
            "$(ms "$n")" "$(rate "${BYTES[$case_name]}" "$n")" "$b" "$r" "$g" >> "$REPORT_STAGE"
    done
done
printf '\nVersions: %s; %s.\n\nRaw samples: `%s`.\n' \
    "$(rg --version | head -n 1)" "$(grep --version | head -n 1)" "$RAW_REPORT" >> "$REPORT_STAGE"
mv -- "$REPORT_STAGE" "$REPORT"
mv -- "$RAW" "$RAW_REPORT"
printf 'Wrote %s\nWrote %s\n' "$REPORT" "$RAW_REPORT"
