#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-gprofng-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
mkdir -p "$TASK_TMP/fake-bin" "$TASK_TMP/scratch"
FAKE_GPROFNG="$TASK_TMP/fake-bin/gprofng"
REPORT="$TASK_TMP/report.md"
LOG="$TASK_TMP/gprofng-args.log"

cat > "$FAKE_GPROFNG" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$FAKE_GPROFNG_LOG"
if [[ "${1:-}" == '--version' ]]; then
    printf '%s\n' 'gprofng fixture 1.0'
    exit 0
fi
if [[ "${1:-}" == 'collect' && "${2:-}" == 'app' ]]; then
    shift 2
    experiment=''
    while [[ "$#" -gt 0 ]]; do
        if [[ "$1" == '-o' && "$#" -ge 2 ]]; then
            experiment="$2"
            shift 2
        else
            shift
        fi
    done
    [[ -n "$experiment" ]]
    mkdir -p "$experiment"
    printf '%s\n' 'fixture experiment' > "$experiment/experiment.info"
    exit 0
fi
if [[ "${1:-}" == 'display' && "${2:-}" == 'text' ]]; then
    printf '%s\n' 'Fake sampled function table: gripgrep_scan_pair_and_nul_all_avx2'
    exit 0
fi
exit 2
FAKE
chmod 700 "$FAKE_GPROFNG"

FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
GRIPGREP_PROFILE_REPORT="$REPORT" GRIPGREP_PROFILE_MODES=fixed \
GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
GRIPGREP_PROFILE_REPETITIONS=1 GRIPGREP_PROFILE_TRAVERSAL_FILES=1 \
bash "$ROOT/scripts/profile_search_gprofng.sh"

rg -q '^Source: ' "$REPORT"
rg -q '^## fixed gg -j1 high-collision$' "$REPORT"
rg -q '`nexdle` false-prefix token on 3 rows' "$REPORT"
rg -q 'Fake sampled function table: gripgrep_scan_pair_and_nul_all_avx2' "$REPORT"
rg -q '^collect app -p 1 -F =gg -o ' "$LOG"
rg -q '^display text -functions ' "$LOG"
if find "$TASK_TMP/scratch" -mindepth 1 -print | rg -q .; then
    printf '%s\n' 'gprofng profile scratch was not removed' >&2
    exit 1
fi

if FAKE_GPROFNG_LOG="$LOG" TMPDIR="$TASK_TMP/scratch" \
    GRIPGREP_GPROFNG_BIN="$FAKE_GPROFNG" GRIPGREP_PROFILE_BINARY=/bin/true \
    GRIPGREP_PROFILE_REPORT="$TASK_TMP/invalid.md" GRIPGREP_PROFILE_MODES=unknown \
    GRIPGREP_PROFILE_FILES=1 GRIPGREP_PROFILE_ROWS_PER_FILE=3 \
    GRIPGREP_PROFILE_REPETITIONS=1 bash "$ROOT/scripts/profile_search_gprofng.sh"; then
    printf '%s\n' 'invalid gprofng profile mode unexpectedly succeeded' >&2
    exit 1
else
    status=$?
fi
if [[ "$status" -ne 2 ]]; then
    printf 'invalid gprofng profile mode returned %s, expected 2\n' "$status" >&2
    exit 1
fi

printf '%s\n' 'gprofng profile workflow validation passed'
