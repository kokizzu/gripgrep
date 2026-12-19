#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
    printf '%s\n' 'usage: test_search_chunk_boundary.sh GG_BINARY' >&2
    exit 2
fi

binary="$1"
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-search-chunk-boundary.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
fixture="$TASK_TMP/cross-boundary.txt"

# The pattern begins three bytes before the 1 MiB reader boundary, so both the
# literal and its terminating newline are split across process_chunk calls.
printf 'before\n' > "$fixture"
printf '%1048566s' '' >> "$fixture"
printf 'needle\nafter\n' >> "$fixture"

for engine in fixed regex; do
    mode=()
    if [[ "$engine" == fixed ]]; then
        mode=(-F)
    fi
    common=(--no-heading --line-number --before-context=1 --after-context=1 --max-columns 20)

    if rg "${common[@]}" "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/rg.out"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$binary" "${common[@]}" "${mode[@]}" -- needle "$fixture" > "$TASK_TMP/gg.out"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$rg_status" -ne "$gg_status" ]]; then
        printf 'chunk-boundary %s status mismatch: rg=%s gg=%s\n' "$engine" "$rg_status" "$gg_status" >&2
        exit 1
    fi
    if ! diff -u "$TASK_TMP/rg.out" "$TASK_TMP/gg.out"; then
        printf 'chunk-boundary %s output mismatch\n' "$engine" >&2
        exit 1
    fi
done

printf '%s\n' 'Search chunk-boundary parity passed (fixed and regex, including context).'
