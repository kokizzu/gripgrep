#!/usr/bin/env bash
set -euo pipefail

# Keep output order stable; make test-parallel-search covers the parallel path.
export RIPGREP_THREADS=1

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-test.XXXXXX")
JJ_TMP=$(mktemp -d "/dev/shm/gripgrep-jj-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP" "$JJ_TMP"' EXIT

run_isolated_rg() {
    HOME="$JJ_TMP/isolated-home" XDG_CONFIG_HOME="$JJ_TMP/isolated-xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null rg "$@"
}

run_isolated_gg() {
    HOME="$JJ_TMP/isolated-home" XDG_CONFIG_HOME="$JJ_TMP/isolated-xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null "$TASK_TMP/gg" "$@"
}

count_ignore_parse_warnings() {
    local warnings="$1"
    local output="$2"
    if rg -c 'error parsing glob' "$warnings" > "$output"; then
        return 0
    else
        local status=$?
        if [[ "$status" -eq 1 ]]; then
            printf '0\n' > "$output"
            return 0
        fi
        return "$status"
    fi
}

compare_file_list_set() {
    local label="$1"
    local expected="$2"
    local actual="$3"
    local known="$4"
    LC_ALL=C sort "$expected" > "$TASK_TMP/$label-rg.sorted"
    LC_ALL=C sort "$actual" > "$TASK_TMP/$label-gg.sorted"
    LC_ALL=C sort "$known" > "$TASK_TMP/$label-known.sorted"
    diff -u "$TASK_TMP/$label-known.sorted" "$TASK_TMP/$label-rg.sorted"
    diff -u "$TASK_TMP/$label-known.sorted" "$TASK_TMP/$label-gg.sorted"
}

expect_upstream_walk_status() {
    local label="$1"
    local expected_status="$2"
    shift 2
    local rg_status=0
    local gg_status=0
    if run_isolated_rg --files "$@" > "$TASK_TMP/$label-rg" 2> "$TASK_TMP/$label-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --files "$@" > "$TASK_TMP/$label-gg" 2> "$TASK_TMP/$label-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq "$expected_status" && "$gg_status" -eq "$rg_status" ]] || {
        printf 'expected %s exit=%s; got rg=%s gg=%s\n' \
            "$label" "$expected_status" "$rg_status" "$gg_status" >&2
        return 1
    }
    diff -u "$TASK_TMP/$label-rg" "$TASK_TMP/$label-gg"
    sed -E 's/^[^:]+: //' "$TASK_TMP/$label-rg-error" > "$TASK_TMP/$label-rg-error-normalized"
    sed -E 's/^[^:]+: //' "$TASK_TMP/$label-gg-error" > "$TASK_TMP/$label-gg-error-normalized"
    if [[ "$expected_status" -lt 2 ]]; then
        [[ ! -s "$TASK_TMP/$label-rg-error-normalized" ]] || {
            printf 'expected %s to produce no walk errors\n' "$label" >&2
            return 1
        }
        [[ ! -s "$TASK_TMP/$label-gg-error-normalized" ]] || {
            printf 'expected %s to produce no Goose walk errors\n' "$label" >&2
            return 1
        }
    else
        [[ "$(wc -l < "$TASK_TMP/$label-rg-error-normalized")" -eq 1 && \
            "$(wc -l < "$TASK_TMP/$label-gg-error-normalized")" -eq 1 ]] || {
            printf 'expected %s to produce one walk error from both tools\n' "$label" >&2
            return 1
        }
        for tool in rg gg; do
            rg -Fq 'No such file or directory (os error 2)' \
                "$TASK_TMP/$label-$tool-error-normalized" || {
                printf 'expected %s %s diagnostic to include the missing-target OS error:\n' \
                    "$label" "$tool" >&2
                cat "$TASK_TMP/$label-$tool-error-normalized" >&2
                return 1
            }
        done
    fi
}

expect_upstream_walk_result() {
    local label="$1"
    local expected_status="$2"
    shift 2
    local rg_status=0
    local gg_status=0
    if run_isolated_rg "$@" > "$TASK_TMP/$label-rg" 2> "$TASK_TMP/$label-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg "$@" > "$TASK_TMP/$label-gg" 2> "$TASK_TMP/$label-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq "$expected_status" && "$gg_status" -eq "$rg_status" ]] || {
        printf 'expected %s exit=%s; got rg=%s gg=%s\n' \
            "$label" "$expected_status" "$rg_status" "$gg_status" >&2
        return 1
    }
    diff -u "$TASK_TMP/$label-rg" "$TASK_TMP/$label-gg"
    sed -E 's/^[^:]+: //' "$TASK_TMP/$label-rg-error" > "$TASK_TMP/$label-rg-error-normalized"
    sed -E 's/^[^:]+: //' "$TASK_TMP/$label-gg-error" > "$TASK_TMP/$label-gg-error-normalized"
    diff -u "$TASK_TMP/$label-rg-error-normalized" "$TASK_TMP/$label-gg-error-normalized"
}

expect_stream_buffering() {
    local label="$1"
    local expected_early="$2"
    shift 2

    for tool in rg gg; do
        local input="$TASK_TMP/$label-$tool.input"
        local output="$TASK_TMP/$label-$tool.output"
        local early=0
        local search_status=0
        local feeder_status=0

        mkfifo "$input"
        {
            printf 'hit\n'
            sleep 0.25
            printf 'tail\n'
        } > "$input" &
        local feeder=$!
        if [[ "$tool" == rg ]]; then
            run_isolated_rg "$@" -n hit < "$input" > "$output" &
        else
            run_isolated_gg "$@" -n hit < "$input" > "$output" &
        fi
        local search=$!

        sleep 0.1
        if [[ -s "$output" ]]; then early=1; fi
        if wait "$search"; then search_status=0; else search_status=$?; fi
        if wait "$feeder"; then feeder_status=0; else feeder_status=$?; fi
        rm -f -- "$input"

        [[ "$search_status" -eq 0 && "$feeder_status" -eq 0 ]] || {
            printf '%s %s failed: search=%s feeder=%s\n' \
                "$label" "$tool" "$search_status" "$feeder_status" >&2
            return 1
        }
        [[ "$early" -eq "$expected_early" ]] || {
            printf '%s %s flushed early=%s; expected %s\n' \
                "$label" "$tool" "$early" "$expected_early" >&2
            return 1
        }
        printf '1:hit\n' > "$TASK_TMP/$label-$tool.expected"
        diff -u "$TASK_TMP/$label-$tool.expected" "$output"
    done
}

expect_bad_max_filesize() {
    local size="$1"
    local message="$2"
    local rg_status=0
    local gg_status=0
    if run_isolated_rg --max-filesize "$size" --files "$TASK_TMP/data" \
        > "$TASK_TMP/max-filesize-rg" 2> "$TASK_TMP/max-filesize-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --max-filesize "$size" --files "$TASK_TMP/data" \
        > "$TASK_TMP/max-filesize-gg" 2> "$TASK_TMP/max-filesize-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
        printf 'expected rg and gg to reject --max-filesize %q with status 2; got rg=%s gg=%s\n' \
            "$size" "$rg_status" "$gg_status" >&2
        return 1
    }
    rg -q "$message" "$TASK_TMP/max-filesize-gg-error"
}

expect_bad_hyperlink_format() {
    local format="$1"
    local message="$2"
    local status=0
    if "$TASK_TMP/gg" --hyperlink-format="$format" --version \
        > "$TASK_TMP/hyperlink-version" 2> "$TASK_TMP/hyperlink-error"; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 2 ]] || {
        printf 'expected --hyperlink-format=%q to exit 2, got %s\n' "$format" "$status" >&2
        return 1
    }
    rg -F -q -- "$message" "$TASK_TMP/hyperlink-error"
}

compare_sort_cli() {
    local label="$1"
    shift
    local rg_status=0
    local gg_status=0
    if run_isolated_rg "$@" > "$TASK_TMP/$label-rg" 2> "$TASK_TMP/$label-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg "$@" > "$TASK_TMP/$label-gg" 2> "$TASK_TMP/$label-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$gg_status" -ne "$rg_status" ]]; then
        # Linux statx exposes birth time on this filesystem, while the installed
        # Rust build of ripgrep reports std::fs::Metadata::created as unsupported.
        case "$label:$rg_status:$gg_status" in
            sort-created:2:0|sort-files-created:2:0|sort-files-sortr-created:2:0) return 0 ;;
        esac
        printf 'expected sort case %s to exit %s, got %s\n' "$label" "$rg_status" "$gg_status" >&2
        return 1
    fi
    if [[ "$rg_status" -eq 0 ]]; then
        case "$label" in
            sort-none|sortr-none|sort-reset|sortr-reset|*disabled*)
                LC_ALL=C sort "$TASK_TMP/$label-rg" > "$TASK_TMP/$label-rg-sorted"
                LC_ALL=C sort "$TASK_TMP/$label-gg" > "$TASK_TMP/$label-gg-sorted"
                diff -u "$TASK_TMP/$label-rg-sorted" "$TASK_TMP/$label-gg-sorted"
                ;;
            *) diff -u "$TASK_TMP/$label-rg" "$TASK_TMP/$label-gg" ;;
        esac
    else
        sed -E 's/^[^:]+: //' "$TASK_TMP/$label-rg-error" > "$TASK_TMP/$label-rg-error-normalized"
        sed -E 's/^[^:]+: //' "$TASK_TMP/$label-gg-error" > "$TASK_TMP/$label-gg-error-normalized"
        diff -u "$TASK_TMP/$label-rg-error-normalized" "$TASK_TMP/$label-gg-error-normalized"
    fi
}

compare_search_option_output() {
    local label="$1"
    shift
    local rg_status=0 gg_status=0
    if run_isolated_rg "$@" foo "$TASK_TMP/data/stats.txt" \
        > "$TASK_TMP/$label-rg" 2> "$TASK_TMP/$label-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg "$@" foo "$TASK_TMP/data/stats.txt" \
        > "$TASK_TMP/$label-gg" 2> "$TASK_TMP/$label-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq "$gg_status" ]] || {
        printf '%s: exit status differs (rg=%s gg=%s)\n' \
            "$label" "$rg_status" "$gg_status" >&2
        sed -E 's/^[^:]+: //' "$TASK_TMP/$label-rg-error" >&2
        sed -E 's/^[^:]+: //' "$TASK_TMP/$label-gg-error" >&2
        return 1
    }
    diff -u "$TASK_TMP/$label-rg" "$TASK_TMP/$label-gg"
}

expect_invalid_utf8_pattern() {
    local label="$1"
    shift
    local rg_status=0
    local gg_status=0
    if run_isolated_rg "$@" > "$TASK_TMP/$label-rg" 2> "$TASK_TMP/$label-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg "$@" > "$TASK_TMP/$label-gg" 2> "$TASK_TMP/$label-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
        printf 'expected rg and gg to reject invalid UTF-8 pattern %s with status 2; got rg=%s gg=%s\n' \
            "$label" "$rg_status" "$gg_status" >&2
        return 1
    }
    if [[ "$label" == pattern-file ]]; then
        sed -E 's/^[^:]+: //' "$TASK_TMP/$label-rg-error" > "$TASK_TMP/$label-rg-error-normalized"
        sed -E 's/^[^:]+: //' "$TASK_TMP/$label-gg-error" > "$TASK_TMP/$label-gg-error-normalized"
        diff -u "$TASK_TMP/$label-rg-error-normalized" "$TASK_TMP/$label-gg-error-normalized"
    fi
    rg -q 'invalid UTF-8 in pattern at byte offset 3' "$TASK_TMP/$label-gg-error"
    rg -Fq 'abc\xFFxyz' "$TASK_TMP/$label-gg-error"
}

expect_interpolation() {
    local label="$1"
    local replacement="$2"
    local input="$3"
    local expected="$4"
    local pattern="${5:-((?P<foo>xxx))}"
    printf '%s\n' "$input" > "$TASK_TMP/$label-input"
    run_isolated_rg --no-filename --replace "$replacement" "$pattern" \
        "$TASK_TMP/$label-input" > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-filename --replace "$replacement" "$pattern" \
        "$TASK_TMP/$label-input" > "$TASK_TMP/$label-gg"
    printf '%s\n' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_printer_output() {
    local label="$1"
    local expected="$2"
    shift 2
    run_isolated_rg --no-heading --no-filename "$@" "$TASK_TMP/printer-sherlock.txt" \
        > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-heading --no-filename "$@" "$TASK_TMP/printer-sherlock.txt" \
        > "$TASK_TMP/$label-gg"
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_regex_size_limit_difference() {
    local path="$1"
    local rg_status=0
    local gg_status=0
    if run_isolated_rg --regex-size-limit 10K '[0-9]\w+' "$path" > "$TASK_TMP/regex-size-limit-rg" 2> "$TASK_TMP/regex-size-limit-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --regex-size-limit 10K '[0-9]\w+' "$path" > "$TASK_TMP/regex-size-limit-gg" 2> "$TASK_TMP/regex-size-limit-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq 2 && "$gg_status" -eq 0 ]] || {
        printf 'expected the pinned --regex-size-limit 10K difference; got rg=%s gg=%s\n' "$rg_status" "$gg_status" >&2
        return 1
    }
    rg -q 'compiled regex exceeds size limit' "$TASK_TMP/regex-size-limit-rg-error"
    printf '123abc\n' > "$TASK_TMP/regex-size-limit-expected"
    diff -u "$TASK_TMP/regex-size-limit-expected" "$TASK_TMP/regex-size-limit-gg"
}

expect_printer_stats_output() {
    local label="$1"
    local expected="$2"
    local expected_matches="$3"
    shift 3
    run_isolated_rg --no-heading --no-filename "$@" "$TASK_TMP/printer-sherlock.txt" \
        > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-heading --no-filename "$@" "$TASK_TMP/printer-sherlock.txt" \
        > "$TASK_TMP/$label-gg"
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    for runner in rg gg; do
        rg -Fq "$expected_matches matches" "$TASK_TMP/$label-$runner" || {
            printf '%s: expected stats summary to report %s matches\n' \
                "$runner" "$expected_matches" >&2
            return 1
        }
        sed -E '/^[0-9]+ matches$/,$d' "$TASK_TMP/$label-$runner" \
            | sed '${/^$/d;}' > "$TASK_TMP/$label-$runner-visible"
        diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-$runner-visible"
    done
}

expect_stats_output_parity() {
    local label="$1"
    shift
    run_isolated_rg --stats "$@" > "$TASK_TMP/$label-rg"
    run_isolated_gg --stats "$@" > "$TASK_TMP/$label-gg"
    for runner in rg gg; do
        sed -E '/^[0-9]+ matches$/,$d' "$TASK_TMP/$label-$runner" \
            | sed '${/^$/d;}' > "$TASK_TMP/$label-$runner-visible"
        rg -e '^[0-9]+ (matches|matched lines|files contained matches|files searched|bytes printed|bytes searched)$' \
            "$TASK_TMP/$label-$runner" > "$TASK_TMP/$label-$runner-stats"
    done
    diff -u "$TASK_TMP/$label-rg-visible" "$TASK_TMP/$label-gg-visible"
    diff -u "$TASK_TMP/$label-rg-stats" "$TASK_TMP/$label-gg-stats"
}

expect_printer_input_output() {
    local label="$1"
    local input="$2"
    local expected="$3"
    shift 3
    printf '%s' "$input" > "$TASK_TMP/$label-input"
    run_isolated_rg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-gg"
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_printer_chunked_input_output() {
    local label="$1"
    local first_chunk="$2"
    local second_chunk="$3"
    local expected="$4"
    shift 4
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"

    for tool in rg gg; do
        local input="$TASK_TMP/$label-$tool.input"
        local output="$TASK_TMP/$label-$tool.output"
        local search_status=0
        local feeder_status=0
        mkfifo "$input"
        {
            printf '%s' "$first_chunk"
            sleep 0.1
            printf '%s' "$second_chunk"
        } > "$input" &
        local feeder=$!
        if [[ "$tool" == rg ]]; then
            if run_isolated_rg --stats --no-heading --no-filename "$@" - < "$input" > "$output"; then
                search_status=0
            else
                search_status=$?
            fi
        else
            if run_isolated_gg --stats --no-heading --no-filename "$@" - < "$input" > "$output"; then
                search_status=0
            else
                search_status=$?
            fi
        fi
        if wait "$feeder"; then
            feeder_status=0
        else
            feeder_status=$?
        fi
        rm -f -- "$input"
        [[ "$search_status" -eq 0 && "$feeder_status" -eq 0 ]] || {
            printf '%s %s failed: search=%s feeder=%s\n' \
                "$label" "$tool" "$search_status" "$feeder_status" >&2
            return 1
        }
        sed -E '/^[0-9]+ matches$/,$d' "$output" | sed '${/^$/d;}' > "$TASK_TMP/$label-$tool-visible"
        diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-$tool-visible"
        if [[ "$tool" == gg ]]; then
            rg -xq '9 bytes searched' "$output" || {
                printf '%s Goose did not report the upstream Searcher byte count of 9\n' \
                    "$label" >&2
                return 1
            }
        fi
    done
}

expect_upstream_file_type_match() {
    local label="$1"
    local filename="$2"
    local expected_match="$3"
    shift 3
    local root="$TASK_TMP/$label-root"
    local path="$root/$filename"
    local rg_status=0
    local gg_status=0
    mkdir -p "$root"
    printf 'needle\n' > "$path"
    if RIPGREP_CONFIG_PATH=/dev/null run_isolated_rg --files-with-matches \
        "$@" needle "$root" \
        > "$TASK_TMP/$label-rg"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if RIPGREP_CONFIG_PATH=/dev/null run_isolated_gg --files-with-matches \
        "$@" needle "$root" \
        > "$TASK_TMP/$label-gg"; then
        gg_status=0
    else
        gg_status=$?
    fi
    local expected_status=1
    local expected_output="$TASK_TMP/$label-expected"
    : > "$expected_output"
    if [[ "$expected_match" == yes ]]; then
        expected_status=0
        printf '%s\n' "$path" > "$expected_output"
    fi
    [[ "$rg_status" -eq "$expected_status" && "$gg_status" -eq "$expected_status" ]] || {
        printf 'expected %s to match=%s; got rg=%s gg=%s\n' \
            "$label" "$expected_match" "$rg_status" "$gg_status" >&2
        return 1
    }
    diff -u "$expected_output" "$TASK_TMP/$label-rg"
    diff -u "$expected_output" "$TASK_TMP/$label-gg"
}

expect_bad_file_type_definition() {
    local label="$1"
    local definition="$2"
    local expected_error="$3"
    local status=0
    if "$TASK_TMP/gg" --type-add "$definition" --type-list \
        > "$TASK_TMP/$label-out" 2> "$TASK_TMP/$label-error"; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 2 ]] || {
        printf 'expected invalid type definition %q to exit 2, got %s\n' \
            "$definition" "$status" >&2
        return 1
    }
    rg -q "$expected_error" "$TASK_TMP/$label-error"
}

expect_printer_nonempty_equal() {
    local label="$1"
    local input="$2"
    shift 2
    printf '%s' "$input" > "$TASK_TMP/$label-input"
    run_isolated_rg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-rg"
    [[ -s "$TASK_TMP/$label-rg" ]] || {
        printf '%s\n' "expected non-empty ripgrep output for $label" >&2
        return 1
    }
    run_isolated_gg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-gg"
    diff -u "$TASK_TMP/$label-rg" "$TASK_TMP/$label-gg"
}

expect_printer_input_output_nul() {
    local label="$1"
    local input="$2"
    local expected="$3"
    shift 3
    printf '%s' "$input" > "$TASK_TMP/$label-input"
    run_isolated_rg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-gg"
    printf '%s\0' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_printer_input_output_nul_escaped() {
    local label="$1"
    local input_escapes="$2"
    local expected="$3"
    shift 3
    printf '%b' "$input_escapes" > "$TASK_TMP/$label-input"
    run_isolated_rg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-gg"
    printf '%s\0' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_printer_input_result() {
    local label="$1"
    local input="$2"
    local expected_status="$3"
    local expected="$4"
    shift 4
    local rg_status=0
    local gg_status=0
    printf '%s' "$input" > "$TASK_TMP/$label-input"
    if run_isolated_rg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-rg"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --no-heading --no-filename "$@" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-gg"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq "$expected_status" && "$gg_status" -eq "$expected_status" ]] || {
        printf 'expected %s ripgrep and gg status %s; got rg=%s gg=%s\n' \
            "$label" "$expected_status" "$rg_status" "$gg_status" >&2
        return 1
    }
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_documented_regex_boundary_difference() {
    local label="$1"
    local input="$2"
    local expected_rg="$3"
    local pattern="$4"
    local gg_status=0
    printf '%s' "$input" > "$TASK_TMP/$label-input"
    run_isolated_rg --no-heading --no-filename "$pattern" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-rg"
    printf '%s' "$expected_rg" > "$TASK_TMP/$label-expected-rg"
    diff -u "$TASK_TMP/$label-expected-rg" "$TASK_TMP/$label-rg"
    if run_isolated_gg --no-heading --no-filename "$pattern" "$TASK_TMP/$label-input" \
        > "$TASK_TMP/$label-gg" 2> "$TASK_TMP/$label-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$gg_status" -eq 2 && ! -s "$TASK_TMP/$label-gg" ]] || {
        printf 'expected %s to remain an explicit Goose regex-engine difference; got status %s\n' \
            "$label" "$gg_status" >&2
        return 1
    }
    rg -Fq 'regex: unsupported escape' "$TASK_TMP/$label-gg-error" || {
        printf 'expected %s diagnostic to identify the unsupported regex escape\n' "$label" >&2
        return 1
    }
}

expect_printer_json_input_lines() {
    local label="$1"
    local input="$2"
    local expected="$3"
    shift 3
    printf '%s' "$input" > "$TASK_TMP/$label-input"
    run_isolated_rg --json "$@" "$TASK_TMP/$label-input" > "$TASK_TMP/$label-rg-json"
    run_isolated_gg --json "$@" "$TASK_TMP/$label-input" > "$TASK_TMP/$label-gg-json"
    jq -s -c '[.[] | select(.type == "match") | .data.lines.text]' \
        "$TASK_TMP/$label-rg-json" > "$TASK_TMP/$label-rg-lines"
    jq -s -c '[.[] | select(.type == "match") | .data.lines.text]' \
        "$TASK_TMP/$label-gg-json" > "$TASK_TMP/$label-gg-lines"
    printf '%s\n' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg-lines"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg-lines"
}

expect_printer_path_output() {
    local label="$1"
    local expected="$2"
    shift 2
    (
        cd "$TASK_TMP/data"
        run_isolated_rg "$@" sherlock
    ) > "$TASK_TMP/$label-rg"
    (
        cd "$TASK_TMP/data"
        run_isolated_gg "$@" sherlock
    ) > "$TASK_TMP/$label-gg"
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_printer_file_parity() {
    local label="$1"
    local path="$2"
    shift 2
    run_isolated_rg --no-heading --no-filename "$@" "$path" \
        > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-heading --no-filename "$@" "$path" \
        > "$TASK_TMP/$label-gg"
    diff -u "$TASK_TMP/$label-rg" "$TASK_TMP/$label-gg"
}

expect_context_option_output() {
    local label="$1"
    local expected="$2"
    shift 2
    expect_printer_file_parity "$label" "$TASK_TMP/data/context-override.txt" "$@"
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_context_mode_output() {
    local label="$1"
    local expected="$2"
    shift 2
    expect_printer_file_parity "$label" "$TASK_TMP/data/context-mode.txt" "$@"
    diff -u "$expected" "$TASK_TMP/$label-rg"
    diff -u "$expected" "$TASK_TMP/$label-gg"
}

expect_printer_two_context_search_output() {
    local label="$1"
    local expected="$2"
    local heading_option="$3"
    local -a options=(
        "$heading_option" --no-filename --before-context=1 --after-context=1
        --context-separator=--abc--
    )
    (
        run_isolated_rg "${options[@]}" Watson "$TASK_TMP/printer-sherlock.txt"
        printf '%s\n' --xyz--
        run_isolated_rg "${options[@]}" Watson "$TASK_TMP/printer-sherlock.txt"
    ) > "$TASK_TMP/$label-rg"
    (
        run_isolated_gg "${options[@]}" Watson "$TASK_TMP/printer-sherlock.txt"
        printf '%s\n' --xyz--
        run_isolated_gg "${options[@]}" Watson "$TASK_TMP/printer-sherlock.txt"
    ) > "$TASK_TMP/$label-gg"
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

expect_printer_two_path_search_output() {
    local label="$1"
    local expected="$2"
    local heading_option="$3"
    local -a options=(--with-filename "$heading_option" --no-line-number)
    (
        cd "$TASK_TMP/data"
        run_isolated_rg "${options[@]}" Watson sherlock
        run_isolated_rg "${options[@]}" Sherlock sherlock
    ) > "$TASK_TMP/$label-rg"
    (
        cd "$TASK_TMP/data"
        run_isolated_gg "${options[@]}" Watson sherlock
        run_isolated_gg "${options[@]}" Sherlock sherlock
    ) > "$TASK_TMP/$label-gg"
    printf '%s' "$expected" > "$TASK_TMP/$label-expected"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/$label-expected" "$TASK_TMP/$label-gg"
}

if [[ -n "${GRIPGREP_TEST_BINARY:-}" ]]; then
    [[ -x "$GRIPGREP_TEST_BINARY" ]] || { printf 'test binary is not executable: %s\n' "$GRIPGREP_TEST_BINARY" >&2; exit 2; }
    cp -- "$GRIPGREP_TEST_BINARY" "$TASK_TMP/gg"
    for suffix in -pcre2 -pcre2-unversioned; do
        helper="${GRIPGREP_TEST_BINARY}${suffix}"
        [[ -x "$helper" ]] || { printf 'test PCRE2 helper is not executable: %s\n' "$helper" >&2; exit 2; }
        cp -- "$helper" "$TASK_TMP/gg${suffix}"
    done
else
    bash "$ROOT/scripts/gripgrep.sh" build "$TASK_TMP/gg"
fi
mkdir -p "$TASK_TMP/data/sub" "$TASK_TMP/data/.hidden-dir"
mkdir -p "$TASK_TMP/config-test"
mkdir -p "$TASK_TMP/compressed"
mkdir -p "$TASK_TMP/glob-brace/.git"
mkdir -p "$TASK_TMP/ignore-tree/build" "$TASK_TMP/ignore-tree/sub" "$TASK_TMP/ignore-tree/.hidden-dir"
mkdir -p "$TASK_TMP/ignore-case/.git" "$TASK_TMP/ignore-case-unicode"
printf 'café.txt\n' > "$TASK_TMP/ignore-case-unicode/.gitignore"
touch "$TASK_TMP/ignore-case-unicode/café.txt" \
    "$TASK_TMP/ignore-case-unicode/CAFÉ.txt" \
    "$TASK_TMP/ignore-case-unicode/CAFé.txt"
mkdir -p "$TASK_TMP/ignore-escaped-slash/foo"
mkdir -p "$TASK_TMP/ignore-bom/.git"
mkdir -p "$TASK_TMP/ignore-tilde/home" "$TASK_TMP/ignore-tilde/literal~dir" "$TASK_TMP/ignore-tilde/repo/.git"
mkdir -p "$TASK_TMP/ignore-path-parent-matrix/.git" "$TASK_TMP/ignore-path-parent-matrix/parent_dir"
mkdir -p "$TASK_TMP/sort-path-prefix/escaped"
mkdir -p "$TASK_TMP/ignore-bare-negation/after/a" "$TASK_TMP/ignore-bare-negation/cancels/a" "$TASK_TMP/ignore-bare-negation/before/a" "$TASK_TMP/ignore-bare-negation/only/a"
mkdir -p "$TASK_TMP/ignore-trailing-space/escaped-after" "$TASK_TMP/ignore-trailing-space/unescaped" "$TASK_TMP/ignore-trailing-space/escaped"
printf 'quiet\nNeedle three\nneedle four\n' > "$TASK_TMP/data/alpha.txt"
printf 'needle nested\n' > "$TASK_TMP/data/sub/beta.txt"
printf 'needle hidden\n' > "$TASK_TMP/data/.hidden.txt"
printf 'needle secret\n' > "$TASK_TMP/data/.hidden-dir/secret.txt"
printf 'a+b\nab\na+b\n' > "$TASK_TMP/data/literal.txt"
printf 'needle xneedle needleneedle\nNEEDLE\nnone\n' > "$TASK_TMP/fixed-search-offsets.txt"
printf 'aaaaab\nabcacabcab\n' > "$TASK_TMP/data/search-edges.txt"
printf 'abc\n' > "$TASK_TMP/data/empty-match.txt"
printf 'before-one\nalpha hit omega\nbetween-one\nhit twice hit\nbetween-two\ngap-one\ngap-two\nhit last\nafter-last\n' > "$TASK_TMP/data/context.txt"
printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n' > "$TASK_TMP/data/context-override.txt"
printf '%s\n' {1..31} > "$TASK_TMP/data/context-mode.txt"
printf 'first\nneedle from stdin\nNEEDLE second\n' > "$TASK_TMP/stdin.txt"
printf 'tail-without-newline' > "$TASK_TMP/data/no-final-newline.txt"
printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in detective work.\n' > "$TASK_TMP/data/max-bytes.txt"
mkdir -p "$TASK_TMP/max-filesize/bytes" "$TASK_TMP/max-filesize/kib" "$TASK_TMP/max-filesize/mib"
mkdir -p "$TASK_TMP/max-filesize/units"
printf 'needle%034d' 0 > "$TASK_TMP/max-filesize/bytes/foo"
printf 'needle%054d' 0 > "$TASK_TMP/max-filesize/bytes/bar"
head -c 3048 /dev/zero > "$TASK_TMP/max-filesize/kib/foo"
head -c 4100 /dev/zero > "$TASK_TMP/max-filesize/kib/bar"
head -c 1000000 /dev/zero > "$TASK_TMP/max-filesize/mib/foo"
head -c 1400000 /dev/zero > "$TASK_TMP/max-filesize/mib/bar"
head -c 1024 /dev/zero > "$TASK_TMP/max-filesize/units/exact-1k"
head -c 1025 /dev/zero > "$TASK_TMP/max-filesize/units/over-1k"
printf 'HEADER Sherlock\n' > "$TASK_TMP/data/max-bytes-binary.txt"
for index in {1..1024}; do printf '\000'; done >> "$TASK_TMP/data/max-bytes-binary.txt"
printf 'ignored.txt\nbuild/\n*.tmp\nspace.txt   \n' > "$TASK_TMP/ignore-tree/.gitignore"
printf '%s\n' 'literal\ .txt' >> "$TASK_TMP/ignore-tree/.gitignore"
printf '*.log\n!override.log\nsub/nested-cross.txt\n' > "$TASK_TMP/ignore-tree/.ignore"
printf 'nested-ignored.txt\n!nested-cross.txt\n' > "$TASK_TMP/ignore-tree/sub/.gitignore"
printf 'myfile\n*.html\n' > "$TASK_TMP/ignore-case/.gitignore"
mkdir -p "$JJ_TMP/git-repo/.git" "$JJ_TMP/jj-repo/.jj" "$JJ_TMP/no-git" "$JJ_TMP/exclude-lowest/.git/info" \
    "$JJ_TMP/stops-at-git/.git" "$JJ_TMP/stops-at-git/foo/.git" \
    "$JJ_TMP/absolute-parent/.git" "$JJ_TMP/absolute-parent/foo" \
    "$JJ_TMP/absolute-parent-anchored/.git" "$JJ_TMP/absolute-parent-anchored/src/llvm" \
    "$JJ_TMP/absolute-parent-anchored/src/nested" \
    "$JJ_TMP/absolute-parent-no-rules/.git" "$JJ_TMP/absolute-parent-no-rules/a/b" \
    "$JJ_TMP/absolute-parent-empty-ignore/.git/info" "$JJ_TMP/absolute-parent-empty-ignore/a/b/c/d" \
    "$JJ_TMP/absolute-parent-empty-gitignore/.git/info" "$JJ_TMP/absolute-parent-empty-gitignore/a/b/c/d" \
    "$JJ_TMP/absolute-parent-empty-exclude/.git/info" "$JJ_TMP/absolute-parent-empty-exclude/a/b/c/d" \
    "$JJ_TMP/absolute-parent-empty-custom/.git/info" "$JJ_TMP/absolute-parent-empty-custom/a/b/c/d" \
    "$JJ_TMP/ignore-multi-root/.git" "$JJ_TMP/ignore-multi-root/src/build" \
    "$JJ_TMP/ignore-multi-root/tests/build" "$JJ_TMP/ignore-multi-root/alpha" \
    "$JJ_TMP/ignore-multi-root/beta/sub"
printf 'foo\n!bar\n' > "$JJ_TMP/git-repo/.gitignore"
printf 'foo\n!bar\n' > "$JJ_TMP/jj-repo/.gitignore"
printf 'foo\n!bar\n' > "$JJ_TMP/no-git/.gitignore"
printf '!foo\n' > "$JJ_TMP/exclude-lowest/.gitignore"
printf '!bar\n' > "$JJ_TMP/exclude-lowest/.ignore"
printf 'foo\nbar\nbaz\n' > "$JJ_TMP/exclude-lowest/.git/info/exclude"
printf 'hidden\n' > "$JJ_TMP/stops-at-git/.gitignore"
printf 'bar\n' > "$JJ_TMP/stops-at-git/.ignore"
printf 'bar\n' > "$JJ_TMP/absolute-parent/.gitignore"
printf '/llvm/\nfoo\n' > "$JJ_TMP/absolute-parent-anchored/.gitignore"
printf 'blocked\n' > "$JJ_TMP/absolute-parent-no-rules/a/b/.gitignore"
printf 'blocked\n!allowed\n' > "$JJ_TMP/absolute-parent-empty-ignore/.ignore"
printf 'blocked\n!allowed\n' > "$JJ_TMP/absolute-parent-empty-gitignore/.gitignore"
printf 'blocked\n!allowed\n' > "$JJ_TMP/absolute-parent-empty-exclude/.git/info/exclude"
printf 'blocked\n!allowed\n' > "$JJ_TMP/absolute-parent-empty-custom/.customignore"
printf 'src/invalid\ntests/**/build/\n' > "$JJ_TMP/ignore-multi-root/.gitignore"
printf 'beta/**/*.svg\n' > "$JJ_TMP/ignore-multi-root/.rgignore"
printf 'test\n' > "$TASK_TMP/ignore-case/MYFILE"
: > "$JJ_TMP/jj-repo/foo"
: > "$JJ_TMP/jj-repo/bar"
: > "$JJ_TMP/jj-repo/baz"
: > "$JJ_TMP/git-repo/foo"
: > "$JJ_TMP/git-repo/bar"
: > "$JJ_TMP/git-repo/baz"
: > "$JJ_TMP/no-git/foo"
: > "$JJ_TMP/no-git/bar"
: > "$JJ_TMP/no-git/baz"
: > "$JJ_TMP/exclude-lowest/foo"
: > "$JJ_TMP/exclude-lowest/bar"
: > "$JJ_TMP/exclude-lowest/baz"
: > "$JJ_TMP/stops-at-git/hidden"
: > "$JJ_TMP/stops-at-git/bar"
: > "$JJ_TMP/stops-at-git/foo/hidden"
: > "$JJ_TMP/stops-at-git/foo/bar"
: > "$JJ_TMP/absolute-parent/foo/bar"
: > "$JJ_TMP/absolute-parent/foo/other"
: > "$JJ_TMP/absolute-parent-no-rules/a/b/blocked"
: > "$JJ_TMP/absolute-parent-no-rules/a/b/other"
for variant in ignore gitignore exclude custom; do
    : > "$JJ_TMP/absolute-parent-empty-$variant/a/b/c/d/blocked"
    : > "$JJ_TMP/absolute-parent-empty-$variant/a/b/c/d/allowed"
    : > "$JJ_TMP/absolute-parent-empty-$variant/a/b/c/d/other"
done
: > "$JJ_TMP/absolute-parent-anchored/src/keep.txt"
: > "$JJ_TMP/absolute-parent-anchored/src/llvm/keep.txt"
: > "$JJ_TMP/absolute-parent-anchored/src/foo"
: > "$JJ_TMP/absolute-parent-anchored/src/nested/foo"
: > "$JJ_TMP/ignore-multi-root/src/build/keep.txt"
: > "$JJ_TMP/ignore-multi-root/src/invalid"
: > "$JJ_TMP/ignore-multi-root/src/valid"
: > "$JJ_TMP/ignore-multi-root/tests/build/drop.txt"
: > "$JJ_TMP/ignore-multi-root/tests/valid"
: > "$JJ_TMP/ignore-multi-root/alpha/a.txt"
: > "$JJ_TMP/ignore-multi-root/beta/x.svg"
: > "$JJ_TMP/ignore-multi-root/beta/sub/y.svg"
: > "$TASK_TMP/ignore-case/foo.html"
: > "$TASK_TMP/ignore-case/foo.HTML"
: > "$TASK_TMP/ignore-case/foo.htm"
: > "$TASK_TMP/ignore-case/foo.HTM"
printf '\357\273\277ignored.txt\n' > "$TASK_TMP/ignore-bom/.gitignore"
: > "$TASK_TMP/ignore-bom/ignored.txt"
: > "$TASK_TMP/ignore-bom/visible.txt"
printf '[core]\nexcludesFile = ~/ignore\n' > "$TASK_TMP/ignore-tilde/config-leading"
printf 'blocked.txt\n' > "$TASK_TMP/ignore-tilde/home/ignore"
printf '[core]\nexcludesFile = %s\n' "$TASK_TMP/ignore-tilde/literal~dir/ignore" > "$TASK_TMP/ignore-tilde/config-literal"
printf 'blocked.txt\n' > "$TASK_TMP/ignore-tilde/literal~dir/ignore"
: > "$TASK_TMP/ignore-tilde/repo/blocked.txt"
: > "$TASK_TMP/ignore-tilde/repo/visible.txt"
(
    cd "$TASK_TMP/ignore-tilde"
    printf 'repo/visible.txt\n' > "$TASK_TMP/expected"
    HOME="$TASK_TMP/ignore-tilde/home" GIT_CONFIG_GLOBAL="$TASK_TMP/ignore-tilde/config-leading" rg --files repo > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    HOME="$TASK_TMP/ignore-tilde/home" GIT_CONFIG_GLOBAL="$TASK_TMP/ignore-tilde/config-leading" "$TASK_TMP/gg" --files repo > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    HOME="$TASK_TMP/ignore-tilde/home" GIT_CONFIG_GLOBAL="$TASK_TMP/ignore-tilde/config-literal" rg --files repo > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    HOME="$TASK_TMP/ignore-tilde/home" GIT_CONFIG_GLOBAL="$TASK_TMP/ignore-tilde/config-literal" "$TASK_TMP/gg" --files repo > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
cp "$ROOT/tests/data/upstream_gitignore_path_or_parents.gitignore" "$TASK_TMP/ignore-path-parent-matrix/.gitignore"
for first in 0 1 2 3; do
    for second in 0 1 2 3; do
        suffix="${first}${second}"
        : > "$TASK_TMP/ignore-path-parent-matrix/file_root_${suffix}"
        : > "$TASK_TMP/ignore-path-parent-matrix/parent_dir/file_deep_${suffix}"
        mkdir -p "$TASK_TMP/ignore-path-parent-matrix/dir_root_${suffix}/child_dir"
        mkdir -p "$TASK_TMP/ignore-path-parent-matrix/parent_dir/dir_deep_${suffix}/child_dir"
        : > "$TASK_TMP/ignore-path-parent-matrix/dir_root_${suffix}/file"
        : > "$TASK_TMP/ignore-path-parent-matrix/dir_root_${suffix}/child_dir/file"
        : > "$TASK_TMP/ignore-path-parent-matrix/parent_dir/dir_deep_${suffix}/file"
        : > "$TASK_TMP/ignore-path-parent-matrix/parent_dir/dir_deep_${suffix}/child_dir/file"
    done
done
: > "$TASK_TMP/sort-path-prefix/escaped/child"
: > "$TASK_TMP/sort-path-prefix/escaped-after"
printf '.venv\n!\n' > "$TASK_TMP/ignore-bare-negation/after/.gitignore"
printf '*.tmp\n!\n' > "$TASK_TMP/ignore-bare-negation/cancels/.gitignore"
printf '!\n*.tmp\n' > "$TASK_TMP/ignore-bare-negation/before/.gitignore"
printf '!\n' > "$TASK_TMP/ignore-bare-negation/only/.gitignore"
: > "$TASK_TMP/ignore-bare-negation/after/a/.venv"
: > "$TASK_TMP/ignore-bare-negation/cancels/a/x.tmp"
: > "$TASK_TMP/ignore-bare-negation/before/a/x.tmp"
: > "$TASK_TMP/ignore-bare-negation/only/a/x.tmp"
printf 'foo\\   \n' > "$TASK_TMP/ignore-trailing-space/escaped-after/.gitignore"
printf 'foo  \n' > "$TASK_TMP/ignore-trailing-space/unescaped/.gitignore"
printf 'foo\\ \n' > "$TASK_TMP/ignore-trailing-space/escaped/.gitignore"
: > "$TASK_TMP/ignore-trailing-space/escaped-after/foo"
: > "$TASK_TMP/ignore-trailing-space/escaped-after/foo "
: > "$TASK_TMP/ignore-trailing-space/escaped-after/foo  "
: > "$TASK_TMP/ignore-trailing-space/unescaped/foo"
: > "$TASK_TMP/ignore-trailing-space/unescaped/foo "
: > "$TASK_TMP/ignore-trailing-space/unescaped/foo  "
: > "$TASK_TMP/ignore-trailing-space/escaped/foo"
: > "$TASK_TMP/ignore-trailing-space/escaped/foo "
: > "$TASK_TMP/ignore-trailing-space/escaped/foo  "
printf 'foo\\/\n' > "$TASK_TMP/ignore-escaped-slash/.ignore"
printf 'test\n' > "$TASK_TMP/ignore-escaped-slash/foo/bar"
printf '!nested-ignored.txt\n' > "$TASK_TMP/ignore-tree/sub/.ignore"
printf 'needle visible\n' > "$TASK_TMP/ignore-tree/visible.txt"
printf 'needle hidden but selected by an explicit glob\n' > "$TASK_TMP/ignore-tree/.hidden.txt"
printf 'needle hidden directory selected by an explicit glob\n' > "$TASK_TMP/ignore-tree/.hidden-dir/secret.txt"
printf 'needle ignored\n' > "$TASK_TMP/ignore-tree/ignored.txt"
printf 'needle ignored with trailing rule spaces\n' > "$TASK_TMP/ignore-tree/space.txt"
printf 'needle ignored with escaped rule space\n' > "$TASK_TMP/ignore-tree/literal .txt"
printf 'needle generated\n' > "$TASK_TMP/ignore-tree/build/generated.txt"
printf 'needle temporary\n' > "$TASK_TMP/ignore-tree/temp.tmp"
printf 'needle dropped\n' > "$TASK_TMP/ignore-tree/drop.log"
printf 'needle override\n' > "$TASK_TMP/ignore-tree/override.log"
printf 'needle nested ignored by gitignore but re-included by ignore\n' > "$TASK_TMP/ignore-tree/sub/nested-ignored.txt"
printf 'needle nested visible\n' > "$TASK_TMP/ignore-tree/sub/nested-visible.txt"
printf 'needle excluded by parent ignore despite nested gitignore negation\n' > "$TASK_TMP/ignore-tree/sub/nested-cross.txt"
printf 'needle feature one\n' > "$TASK_TMP/ignore-tree/feature-1.txt"
printf 'needle feature two\n' > "$TASK_TMP/ignore-tree/feature-2.txt"
printf 'needle feature x\n' > "$TASK_TMP/ignore-tree/feature-x.txt"
mkdir -p "$TASK_TMP/data/pathsep-root/foo"
printf 'separator hit\n' > "$TASK_TMP/data/pathsep-root/foo/bar"
printf 'prefix\000Needle after nul\n' > "$TASK_TMP/data/binary-with-match.txt"
printf 'foo\n' > "$TASK_TMP/data/nul-pattern.txt"
printf 'a\n' > "$TASK_TMP/data/nul-class.txt"
printf '\xff\xfe\x00\x62' > "$TASK_TMP/data/encoding-utf16le.txt"
printf '\xff\xfeA\x00B\x00' > "$TASK_TMP/data/encoding-offset-utf16le.txt"
printf '\xff\xfe\x28\x04\x35\x04\x40\x04\x3b\x04\x3e\x04\x3a\x04\x20\x00\x25\x04\x3e\x04\x3b\x04\x3c\x04\x41\x04' > "$TASK_TMP/data/encoding-russian-utf16le.txt"
printf '\x84\x59\x84\x75\x84\x82\x84\x7c\x84\x80\x84\x7b\x20\x84\x56\x84\x80\x84\x7c\x84\x7d\x84\x83' > "$TASK_TMP/data/encoding-russian-sjis.txt"
head -c 1048575 /dev/zero | tr '\0' 'A' > "$TASK_TMP/data/encoding-sjis-boundary.txt"
printf '\x84\x59\n' >> "$TASK_TMP/data/encoding-sjis-boundary.txt"
printf '\xa7\xba\xa7\xd6\xa7\xe2\xa7\xdd\xa7\xe0\xa7\xdc\x20\xa7\xb7\xa7\xe0\xa7\xdd\xa7\xde\xa7\xe3' > "$TASK_TMP/data/encoding-russian-eucjp.txt"
printf '\xc0\x20\xc0\n' > "$TASK_TMP/data/encoding-cyrillic-windows1251.txt"
printf '\x80\n' > "$TASK_TMP/data/encoding-euro-windows1252.txt"
printf 'A\n' > "$TASK_TMP/data/encoding-label-ascii.txt"
printf 'Sherlock\nSHERLOCK\n' > "$TASK_TMP/config-test/sherlock"
printf '%s\n' '--NO-CONFIG' > "$TASK_TMP/config-test/config-value"
printf '# persistent options\n--ignore-case\n' > "$TASK_TMP/config-test/.ripgreprc"
printf '# Test\n--context=0\n   --smart-case\n-u\n\n\n   # --bar\n--foo\n' \
    > "$TASK_TMP/config-test/config-parser-basic"
printf '# Test\n   --smart-case   \n--hidden\n-u\n\n\n   # --bar\n' \
    > "$TASK_TMP/config-test/config-parser-behavior"
printf 'Sherlock hidden\n' > "$TASK_TMP/config-test/.hidden"
: > "$TASK_TMP/config-test/foo"$'\xff''bar'
printf '%s\n' '--files' $'foo\xffbar' \
    > "$TASK_TMP/config-test/config-parser-invalid-utf8"
cat "$ROOT/tests/data/sherlock.gz" > "$TASK_TMP/compressed/sherlock.gz"
cat "$ROOT/tests/data/sherlock.gz" > "$TASK_TMP/compressed/sherlock"
cat "$ROOT/tests/data/sherlock.gz" > "$TASK_TMP/compressed/archive.tar.gz"
cat "$ROOT/tests/data/sherlock.gz" > "$TASK_TMP/compressed/archive.Z"
printf 'Sherlock survives content sniffing.\n' > "$TASK_TMP/compressed/plain"
printf 'needle passthrough\n' > "$TASK_TMP/compressed/file"
printf 'needle passthrough\n' > "$TASK_TMP/compressed/file.txt"
printf 'needle passthrough\n' > "$TASK_TMP/compressed/archive.rar"
printf 'needle passthrough\n' > "$TASK_TMP/compressed/notes.md"
printf 'needle passthrough\n' > "$TASK_TMP/compressed/gzip-notes.txt"
printf 'needle passthrough\n' > "$TASK_TMP/compressed/my.gz.backup"
printf 'prefix\000needle after nul\n' > "$TASK_TMP/compressed/binary"
gzip -c "$TASK_TMP/compressed/binary" > "$TASK_TMP/compressed/binary.gz"
: > "$TASK_TMP/glob-brace/.git/description"
: > "$TASK_TMP/glob-brace/.git/packed-refs"
: > "$TASK_TMP/glob-brace/bar.py"
: > "$TASK_TMP/glob-brace/lock"
printf '\x41\x00\x0a\x00' > "$TASK_TMP/data/encoding-label-utf16le.txt"
printf '\x00\x41\x00\x0a' > "$TASK_TMP/data/encoding-label-utf16be.txt"
printf '\x80\n' > "$TASK_TMP/data/encoding-label-x-user-defined.txt"
printf '\x1b\x24\x42\x46\x7c\x4b\x5c\x1b\x28\x42\n' > "$TASK_TMP/data/encoding-label-iso2022jp.txt"
mkdir -p "$TASK_TMP/encoding-edge"
printf 'A\342(\241B\n' > "$TASK_TMP/encoding-edge/invalid-utf8.txt"
printf 'A\201B\nA\215B\nA\217B\nA\220B\nA\235B\n' \
    > "$TASK_TMP/encoding-edge/invalid-windows1252.txt"
printf 'A\202 B\n' > "$TASK_TMP/encoding-edge/invalid-sjis.txt"
printf '\377\376A\000\000\330' > "$TASK_TMP/encoding-edge/unpaired-utf16le.txt"
printf 'A\342\202' > "$TASK_TMP/encoding-edge/truncated-utf8.txt"

cd "$TASK_TMP/data"

mkdir -p "$TASK_TMP/null-files" "$TASK_TMP/null-match" "$TASK_TMP/null-no-match"
printf 'Sherlock\nHolmes\nSherlock\n' > "$TASK_TMP/null-files/sherlock"
printf 'Sherlock\n' > "$TASK_TMP/null-match/sherlock"
printf 'foo\n' > "$TASK_TMP/null-no-match/file.py"
printf 'Sherlock\n' > "$TASK_TMP/null-no-match/matched.txt"
mkdir -p "$TASK_TMP/quiet"
printf 'needle here\n' > "$TASK_TMP/quiet/matched.txt"
printf 'other text\n' > "$TASK_TMP/quiet/non-match.txt"
printf 'needle source\n' > "$TASK_TMP/quiet/source.py"
mkdir -p "$TASK_TMP/color-background"
printf 'before me after\n' > "$TASK_TMP/color-background/one"
printf 'before me after\n' > "$TASK_TMP/color-background/two"
mkdir -p "$TASK_TMP/no-ignore"
printf 'ignored.txt\n' > "$TASK_TMP/no-ignore/.gitignore"
printf 'generic.txt\n' > "$TASK_TMP/no-ignore/.ignore"
printf 'needle hidden\n' > "$TASK_TMP/no-ignore/.hidden.txt"
printf 'needle generic\n' > "$TASK_TMP/no-ignore/generic.txt"
printf 'needle ignored\n' > "$TASK_TMP/no-ignore/ignored.txt"
printf 'needle visible\n' > "$TASK_TMP/no-ignore/visible.txt"
mkdir -p "$TASK_TMP/rgignore-root"
printf 'hidden.txt\n' > "$TASK_TMP/rgignore-root/.rgignore"
printf 'needle hidden\n' > "$TASK_TMP/rgignore-root/hidden.txt"
printf 'other visible\n' > "$TASK_TMP/rgignore-root/visible.txt"
mkdir -p "$TASK_TMP/rgignore-multi/alpha" "$TASK_TMP/rgignore-multi/beta"
printf 'beta/**/*.svg\n' > "$TASK_TMP/rgignore-multi/.rgignore"
printf 'AWS\n' > "$TASK_TMP/rgignore-multi/alpha/a.txt"
printf 'AWS\n' > "$TASK_TMP/rgignore-multi/beta/x.svg"
mkdir -p "$TASK_TMP/rgignore-parent/foo/.git" "$TASK_TMP/rgignore-parent/foo/bar"
printf 'sherlock\n' > "$TASK_TMP/rgignore-parent/.rgignore"
printf 'Sherlock hidden by parent rgignore\n' > "$TASK_TMP/rgignore-parent/foo/bar/sherlock"
printf 'Watson remains visible\n' > "$TASK_TMP/rgignore-parent/foo/bar/visible"
mkdir -p "$TASK_TMP/rgignore-precedence"
printf 'foo\nbar\n' > "$TASK_TMP/rgignore-precedence/.ignore"
printf 'foo\n' > "$TASK_TMP/rgignore-precedence/.rgignore"
printf '!foo\n!bar\n' > "$TASK_TMP/rgignore-precedence-explicit"
: > "$TASK_TMP/rgignore-precedence/foo"
: > "$TASK_TMP/rgignore-precedence/bar"
mkdir -p "$TASK_TMP/count-zero"
printf 'Sherlock Holmes\n' > "$TASK_TMP/count-zero/sherlock"
mkdir -p "$TASK_TMP/symlink-follow/real" "$TASK_TMP/symlink-follow/work"
printf 'Sherlock Holmes\n' > "$TASK_TMP/symlink-follow/real/sherlock"
ln -s ../real "$TASK_TMP/symlink-follow/work/baz"
printf 'broken\n' > "$TASK_TMP/symlink-follow/work/.ignore"
ln -s ../missing "$TASK_TMP/symlink-follow/work/broken"
mkdir -p "$TASK_TMP/walk-broken-symlink" "$TASK_TMP/walk-ignored-broken-symlink" \
    "$TASK_TMP/walk-hidden-broken-symlink" "$TASK_TMP/walk-broken-symlink-root"
ln -s nowhere "$TASK_TMP/walk-broken-symlink/broken"
printf 'broken\n' > "$TASK_TMP/walk-ignored-broken-symlink/.ignore"
ln -s nowhere "$TASK_TMP/walk-ignored-broken-symlink/broken"
ln -s nowhere "$TASK_TMP/walk-hidden-broken-symlink/.hbroken"
printf '.hbroken\n' > "$TASK_TMP/walk-broken-symlink-root/.ignore"
ln -s nowhere "$TASK_TMP/walk-broken-symlink-root/.hbroken"
mkdir -p "$TASK_TMP/walk-symlinks/a/b"
: > "$TASK_TMP/walk-symlinks/a/b/foo"
ln -s a/b "$TASK_TMP/walk-symlinks/z"
mkdir -p "$TASK_TMP/walk-one-file-system/same_file"
ln -s /sys/kernel "$TASK_TMP/walk-one-file-system/same_file/alink"
mkdir -p "$TASK_TMP/walk-symlink-loop/a/b"
: > "$TASK_TMP/walk-symlink-loop/a/b/foo"
ln -s .. "$TASK_TMP/walk-symlink-loop/a/b/c"
mkdir -p "$TASK_TMP/walk-symlink-loop-above-root/outside" \
    "$TASK_TMP/walk-symlink-loop-above-root/root/deep"
: > "$TASK_TMP/walk-symlink-loop-above-root/outside/stray"
: > "$TASK_TMP/walk-symlink-loop-above-root/root/file"
ln -s "$TASK_TMP/walk-symlink-loop-above-root" \
    "$TASK_TMP/walk-symlink-loop-above-root/root/deep/up"
mkdir -p "$TASK_TMP/walk-symlink-outside/outside" \
    "$TASK_TMP/walk-symlink-outside/root"
: > "$TASK_TMP/walk-symlink-outside/outside/stray"
ln -s ../outside "$TASK_TMP/walk-symlink-outside/root/link"
mkdir -p "$TASK_TMP/symlink-explicit-files"
printf 'Sherlock one\nSherlock two\n' > "$TASK_TMP/symlink-explicit-files/sherlock"
ln -s sherlock "$TASK_TMP/symlink-explicit-files/sym1"
ln -s sherlock "$TASK_TMP/symlink-explicit-files/sym2"
mkdir -p "$TASK_TMP/no-ignore-parent/.git" "$TASK_TMP/no-ignore-parent/foo"
printf 'sherlock\n' > "$TASK_TMP/no-ignore-parent/.gitignore"
printf 'watson\n' > "$TASK_TMP/no-ignore-parent/foo/.gitignore"
printf 'Sherlock from sherlock\n' > "$TASK_TMP/no-ignore-parent/foo/sherlock"
printf 'Sherlock from watson\n' > "$TASK_TMP/no-ignore-parent/foo/watson"
mkdir -p "$TASK_TMP/ignore-controls/.git"
printf 'foo.txt\n' > "$TASK_TMP/ignore-controls/.gitignore"
printf 'bar.txt\n' > "$TASK_TMP/ignore-controls/.ignore"
: > "$TASK_TMP/ignore-controls/foo.txt"
: > "$TASK_TMP/ignore-controls/bar.txt"
: > "$TASK_TMP/ignore-controls/quux.txt"
mkdir -p "$TASK_TMP/nothing-searched/ignored-dir"
printf 'ignored-dir/**\n' > "$TASK_TMP/nothing-searched/.ignore"
printf 'needle\n' > "$TASK_TMP/nothing-searched/ignored-dir/foo"
mkdir -p "$TASK_TMP/ignore-exclude/.git/info"
printf 'foo\n' > "$TASK_TMP/ignore-exclude/.git/info/exclude"
: > "$TASK_TMP/ignore-exclude/foo"
: > "$TASK_TMP/ignore-exclude/bar"
mkdir -p "$TASK_TMP/ignore-recursive/foo/bar"
: > "$TASK_TMP/ignore-recursive/.git"
printf '**/bar/*\n' > "$TASK_TMP/ignore-recursive/.gitignore"
printf 'quux\n' > "$TASK_TMP/ignore-recursive/foo/bar/baz"
mkdir -p "$TASK_TMP/worktree/repo/.git/info" "$TASK_TMP/worktree/repo/.git/worktrees/repotree" "$TASK_TMP/worktree/repotree"
printf 'ignored\n' > "$TASK_TMP/worktree/repo/.git/info/exclude"
printf '../..\n' > "$TASK_TMP/worktree/repo/.git/worktrees/repotree/commondir"
printf 'gitdir: repo/.git/worktrees/repotree\n' > "$TASK_TMP/worktree/repotree/.git"
: > "$TASK_TMP/worktree/repotree/ignored"
: > "$TASK_TMP/worktree/repotree/not-ignored"
mkdir -p "$TASK_TMP/global-config-home" "$TASK_TMP/global-config-xdg"
mkdir -p "$TASK_TMP/global-excludes/.git" "$TASK_TMP/global-excludes/foo"
printf 'foo2\n' > "$TASK_TMP/global-excludes/excludes"
printf '[core]\n\texcludesFile = %s\n' "$TASK_TMP/global-excludes/excludes" > "$TASK_TMP/global-excludes/config"
: > "$TASK_TMP/global-excludes/foo/foo1"
: > "$TASK_TMP/global-excludes/foo/foo2"
mkdir -p "$TASK_TMP/global-excludes-inner/.git" "$TASK_TMP/global-excludes-inner/foo" "$TASK_TMP/global-excludes-inner/bar~1"
printf 'foo2\n' > "$TASK_TMP/global-excludes-inner/bar~1/excludes"
printf '[core]\n\texcludesFile = %s\n' "$TASK_TMP/global-excludes-inner/bar~1/excludes" > "$TASK_TMP/global-excludes-inner/config"
: > "$TASK_TMP/global-excludes-inner/foo/foo1"
: > "$TASK_TMP/global-excludes-inner/foo/foo2"
mkdir -p "$TASK_TMP/global-excludes-quoted/.git" "$TASK_TMP/global-excludes-quoted/foo"
printf 'foo2\n' > "$TASK_TMP/global-excludes-quoted/excludes"
printf '[core]\n\texcludesFile = "%s"\n' "$TASK_TMP/global-excludes-quoted/excludes" > "$TASK_TMP/global-excludes-quoted/config"
: > "$TASK_TMP/global-excludes-quoted/foo/foo1"
: > "$TASK_TMP/global-excludes-quoted/foo/foo2"
mkdir -p "$TASK_TMP/global-excludes-wrong-key/.git" "$TASK_TMP/global-excludes-wrong-key/foo"
printf 'foo2\n' > "$TASK_TMP/global-excludes-wrong-key/excludes"
printf '[core]\n\texcludeFile = %s\n' "$TASK_TMP/global-excludes-wrong-key/excludes" > "$TASK_TMP/global-excludes-wrong-key/config"
: > "$TASK_TMP/global-excludes-wrong-key/foo/foo1"
: > "$TASK_TMP/global-excludes-wrong-key/foo/foo2"
mkdir -p "$TASK_TMP/global-excludes-malformed/.git" "$TASK_TMP/global-excludes-malformed/foo"
printf 'foo2\n' > "$TASK_TMP/global-excludes-malformed/excludes"
printf '[core]\n\texcludesFile = " "%s " "\n' "$TASK_TMP/global-excludes-malformed/excludes" > "$TASK_TMP/global-excludes-malformed/config"
: > "$TASK_TMP/global-excludes-malformed/foo/foo1"
: > "$TASK_TMP/global-excludes-malformed/foo/foo2"
mkdir -p "$TASK_TMP/global-excludes-spaces/.git" "$TASK_TMP/global-excludes-spaces/foo"
printf 'foo2\n' > "$TASK_TMP/global-excludes-spaces/excludes file"
printf '[core]\n\texcludesFile = "%s"\n' "$TASK_TMP/global-excludes-spaces/excludes file" > "$TASK_TMP/global-excludes-spaces/config"
: > "$TASK_TMP/global-excludes-spaces/foo/foo1"
: > "$TASK_TMP/global-excludes-spaces/foo/foo2"
mkdir -p "$TASK_TMP/global-excludes-home/.git" "$TASK_TMP/global-excludes-home/foo" "$TASK_TMP/global-excludes-home-dir"
printf 'foo2\n' > "$TASK_TMP/global-excludes-home-dir/excludes"
printf '[core]\n\texcludesFile = ~/excludes\n' > "$TASK_TMP/global-excludes-home-dir/config"
: > "$TASK_TMP/global-excludes-home/foo/foo1"
: > "$TASK_TMP/global-excludes-home/foo/foo2"
mkdir -p "$TASK_TMP/explicit-ignore"
printf 'explicit-ignore/bar.txt\n' > "$TASK_TMP/explicit-ignore/.myignore"
: > "$TASK_TMP/explicit-ignore/foo.txt"
: > "$TASK_TMP/explicit-ignore/bar.txt"
mkdir -p "$TASK_TMP/walk-explicit-ignore/a"
printf 'foo\n' > "$TASK_TMP/walk-explicit-ignore/.not-an-ignore"
: > "$TASK_TMP/walk-explicit-ignore/foo"
: > "$TASK_TMP/walk-explicit-ignore/a/foo"
: > "$TASK_TMP/walk-explicit-ignore/bar"
: > "$TASK_TMP/walk-explicit-ignore/a/bar"
mkdir -p "$TASK_TMP/walk-anchored-child-rule/a/b"
printf '/foo\n' > "$TASK_TMP/walk-anchored-child-rule/a/.ignore"
: > "$TASK_TMP/walk-anchored-child-rule/a/foo"
: > "$TASK_TMP/walk-anchored-child-rule/a/b/foo"
mkdir -p "$TASK_TMP/walk-cache-allowed/a/b" \
    "$TASK_TMP/walk-cache-ignored/blocked" "$TASK_TMP/walk-cache-ignored/open" \
    "$TASK_TMP/walk-cache-directory/a/b"
printf 'ignored\n' > "$TASK_TMP/walk-cache-allowed/a/b/.ignore"
: > "$TASK_TMP/walk-cache-allowed/a/b/allowed"
: > "$TASK_TMP/walk-cache-allowed/a/b/ignored"
printf 'blocked/\n' > "$TASK_TMP/walk-cache-ignored/.ignore"
: > "$TASK_TMP/walk-cache-ignored/blocked/first"
: > "$TASK_TMP/walk-cache-ignored/blocked/second"
: > "$TASK_TMP/walk-cache-ignored/open/allowed"
printf '**\n!keep\n' > "$TASK_TMP/walk-cache-directory/a/b/.ignore"
: > "$TASK_TMP/walk-cache-directory/a/b/drop"
: > "$TASK_TMP/walk-cache-directory/a/b/keep"
mkdir -p "$TASK_TMP/walk-incremental-hidden/.git" \
    "$TASK_TMP/walk-incremental-hidden/.hidden-dir" \
    "$TASK_TMP/walk-incremental-hidden/visible-dir"
mkdir -p "$TASK_TMP/rustdoc-walk-default" "$TASK_TMP/rustdoc-walk-hidden" \
    "$TASK_TMP/rustdoc-incremental-ignore/src"
printf 'ignored.txt\n' > "$TASK_TMP/rustdoc-walk-default/.gitignore"
: > "$TASK_TMP/rustdoc-walk-default/visible.txt"
: > "$TASK_TMP/rustdoc-walk-default/ignored.txt"
: > "$TASK_TMP/rustdoc-walk-default/.hidden.txt"
: > "$TASK_TMP/rustdoc-walk-hidden/visible.txt"
: > "$TASK_TMP/rustdoc-walk-hidden/.hidden.txt"
printf 'src/generated.rs\n' > "$TASK_TMP/rustdoc-incremental-ignore/.rgignore"
: > "$TASK_TMP/rustdoc-incremental-ignore/src/generated.rs"
: > "$TASK_TMP/rustdoc-incremental-ignore/src/main.rs"
: > "$TASK_TMP/walk-incremental-hidden/.hidden-file"
: > "$TASK_TMP/walk-incremental-hidden/.hidden-dir/file"
: > "$TASK_TMP/walk-incremental-hidden/visible-dir/file"
: > "$TASK_TMP/walk-incremental-hidden/visible-file"
mkdir -p "$TASK_TMP/walk-incremental-hidden-descendants/.git" \
    "$TASK_TMP/walk-incremental-hidden-descendants/.hidden/nested" \
    "$TASK_TMP/walk-incremental-hidden-descendants/visible/.hidden"
printf '!file\n' > "$TASK_TMP/walk-incremental-hidden-descendants/.hidden/.gitignore"
: > "$TASK_TMP/walk-incremental-hidden-descendants/.hidden/file"
: > "$TASK_TMP/walk-incremental-hidden-descendants/.hidden/nested/file"
: > "$TASK_TMP/walk-incremental-hidden-descendants/visible/.hidden/file"
: > "$TASK_TMP/walk-incremental-hidden-descendants/visible/normal"
mkdir -p "$TASK_TMP/walk-incremental-hidden-whitelist/.git" \
    "$TASK_TMP/walk-incremental-hidden-whitelist/.hidden-dir"
printf '!.hidden-file\n!.hidden-dir/\n' \
    > "$TASK_TMP/walk-incremental-hidden-whitelist/.gitignore"
: > "$TASK_TMP/walk-incremental-hidden-whitelist/.hidden-file"
: > "$TASK_TMP/walk-incremental-hidden-whitelist/.hidden-dir/file"
mkdir -p "$TASK_TMP/walk-incremental-hidden-whitelist-descendants/.git" \
    "$TASK_TMP/walk-incremental-hidden-whitelist-descendants/.hidden"
printf '!.hidden/\n' \
    > "$TASK_TMP/walk-incremental-hidden-whitelist-descendants/.gitignore"
: > "$TASK_TMP/walk-incremental-hidden-whitelist-descendants/.hidden/file"
mkdir -p "$TASK_TMP/walk-incremental-ignored-ancestor/.git" \
    "$TASK_TMP/walk-incremental-ignored-ancestor/blocked" \
    "$TASK_TMP/walk-incremental-ignored-ancestor/open"
printf 'blocked/\n!blocked/keep.rs\n' \
    > "$TASK_TMP/walk-incremental-ignored-ancestor/.gitignore"
printf '!keep.rs\n' \
    > "$TASK_TMP/walk-incremental-ignored-ancestor/blocked/.gitignore"
: > "$TASK_TMP/walk-incremental-ignored-ancestor/blocked/keep.rs"
: > "$TASK_TMP/walk-incremental-ignored-ancestor/blocked/other.rs"
: > "$TASK_TMP/walk-incremental-ignored-ancestor/open/keep.rs"
mkdir -p "$TASK_TMP/walk-incremental-glob-overrides" \
    "$TASK_TMP/walk-incremental-glob-overrides-ancestor/blocked"
printf 'keep.rs\n!drop.rs\n' \
    > "$TASK_TMP/walk-incremental-glob-overrides/.ignore"
: > "$TASK_TMP/walk-incremental-glob-overrides/keep.rs"
: > "$TASK_TMP/walk-incremental-glob-overrides/drop.rs"
printf '!keep.rs\n' \
    > "$TASK_TMP/walk-incremental-glob-overrides-ancestor/blocked/.ignore"
: > "$TASK_TMP/walk-incremental-glob-overrides-ancestor/blocked/keep.rs"
mkdir -p "$JJ_TMP/overrides-api-patterns" \
    "$JJ_TMP/overrides-api-gitignore/bar/wat" \
    "$JJ_TMP/overrides-api-gitignore/wat/bar" \
    "$JJ_TMP/overrides-api-gitignore/baz/nested" \
    "$JJ_TMP/overrides-api-directories/foo" \
    "$JJ_TMP/overrides-api-directories/src/foo"
: > "$JJ_TMP/overrides-api-patterns/a.foo"
: > "$JJ_TMP/overrides-api-patterns/a.rs"
: > "$JJ_TMP/overrides-api-patterns/a.bar"
: > "$JJ_TMP/overrides-api-patterns/a.bar.foo"
: > "$JJ_TMP/overrides-api-gitignore/foo"
: > "$JJ_TMP/overrides-api-gitignore/wat/foo"
: > "$JJ_TMP/overrides-api-gitignore/bar/lib.rs"
: > "$JJ_TMP/overrides-api-gitignore/bar/wat/lib.rs"
: > "$JJ_TMP/overrides-api-gitignore/wat/bar/lib.rs"
: > "$JJ_TMP/overrides-api-gitignore/baz/a"
: > "$JJ_TMP/overrides-api-gitignore/baz/nested/b"
: > "$JJ_TMP/overrides-api-directories/foo.rs"
: > "$JJ_TMP/overrides-api-directories/foo.c"
: > "$JJ_TMP/overrides-api-directories/foo/child.rs"
: > "$JJ_TMP/overrides-api-directories/src/foo.rs"
: > "$JJ_TMP/overrides-api-directories/src/foo.c"
: > "$JJ_TMP/overrides-api-directories/src/foo/child.rs"
mkdir -p "$TASK_TMP/walk-incremental-file-types/src"
: > "$TASK_TMP/walk-incremental-file-types/src/lib.rs"
: > "$TASK_TMP/walk-incremental-file-types/README.md"
mkdir -p "$TASK_TMP/walk-incremental-nested-parent-gitignores/.git" \
    "$TASK_TMP/walk-incremental-nested-parent-gitignores/project/work/src"
printf '*.tmp\n' \
    > "$TASK_TMP/walk-incremental-nested-parent-gitignores/.gitignore"
printf '!keep.tmp\nnested.log\n' \
    > "$TASK_TMP/walk-incremental-nested-parent-gitignores/project/.gitignore"
: > "$TASK_TMP/walk-incremental-nested-parent-gitignores/project/work/src/drop.tmp"
: > "$TASK_TMP/walk-incremental-nested-parent-gitignores/project/work/src/keep.tmp"
: > "$TASK_TMP/walk-incremental-nested-parent-gitignores/project/work/src/nested.log"
: > "$TASK_TMP/walk-incremental-nested-parent-gitignores/project/work/src/ok.rs"
mkdir -p "$TASK_TMP/walk-incremental-parent-custom-ignore/project/work/src"
printf '*.cache\n' \
    > "$TASK_TMP/walk-incremental-parent-custom-ignore/.ignore"
printf '*.svg\n' \
    > "$TASK_TMP/walk-incremental-parent-custom-ignore/.rgignore"
printf '!keep.cache\n' \
    > "$TASK_TMP/walk-incremental-parent-custom-ignore/project/.ignore"
printf '!keep.svg\n' \
    > "$TASK_TMP/walk-incremental-parent-custom-ignore/project/.rgignore"
: > "$TASK_TMP/walk-incremental-parent-custom-ignore/project/work/src/drop.cache"
: > "$TASK_TMP/walk-incremental-parent-custom-ignore/project/work/src/keep.cache"
: > "$TASK_TMP/walk-incremental-parent-custom-ignore/project/work/src/drop.svg"
: > "$TASK_TMP/walk-incremental-parent-custom-ignore/project/work/src/keep.svg"
: > "$TASK_TMP/walk-incremental-parent-custom-ignore/project/work/src/ok.rs"
mkdir -p "$TASK_TMP/walk-incremental-parent-loading/work"
printf 'parent-rule\n' \
    > "$TASK_TMP/walk-incremental-parent-loading/.ignore"
printf 'root-rule\n' \
    > "$TASK_TMP/walk-incremental-parent-loading/work/.ignore"
: > "$TASK_TMP/walk-incremental-parent-loading/work/parent-rule"
: > "$TASK_TMP/walk-incremental-parent-loading/work/root-rule"
mkdir -p "$JJ_TMP/walk-incremental-partial-errors/.git" \
    "$JJ_TMP/walk-incremental-partial-errors/work"
printf '{bad\n*.tmp\n' \
    > "$JJ_TMP/walk-incremental-partial-errors/.ignore"
: > "$JJ_TMP/walk-incremental-partial-errors/work/drop.tmp"
: > "$JJ_TMP/walk-incremental-partial-errors/work/keep.rs"
mkdir -p "$TASK_TMP/walk-incremental-repository-boundaries/repo/.git" \
    "$TASK_TMP/walk-incremental-repository-boundaries/repo/src"
printf 'outside-rule\n' \
    > "$TASK_TMP/walk-incremental-repository-boundaries/.gitignore"
printf 'tool-rule\n' \
    > "$TASK_TMP/walk-incremental-repository-boundaries/.ignore"
printf 'inside-rule\n' \
    > "$TASK_TMP/walk-incremental-repository-boundaries/repo/.gitignore"
: > "$TASK_TMP/walk-incremental-repository-boundaries/repo/src/outside-rule"
: > "$TASK_TMP/walk-incremental-repository-boundaries/repo/src/inside-rule"
: > "$TASK_TMP/walk-incremental-repository-boundaries/repo/src/tool-rule"
: > "$TASK_TMP/walk-incremental-repository-boundaries/repo/src/ok.rs"
mkdir -p "$TASK_TMP/walk-incremental-empty-repository-boundaries/.git" \
    "$TASK_TMP/walk-incremental-empty-repository-boundaries/a/b/.git" \
    "$TASK_TMP/walk-incremental-empty-repository-boundaries/a/b/c"
printf 'git-blocked\n' \
    > "$TASK_TMP/walk-incremental-empty-repository-boundaries/.gitignore"
printf 'tool-blocked\n!allowed\n' \
    > "$TASK_TMP/walk-incremental-empty-repository-boundaries/.ignore"
: > "$TASK_TMP/walk-incremental-empty-repository-boundaries/a/git-blocked"
: > "$TASK_TMP/walk-incremental-empty-repository-boundaries/a/b/c/git-blocked"
: > "$TASK_TMP/walk-incremental-empty-repository-boundaries/a/b/c/tool-blocked"
: > "$TASK_TMP/walk-incremental-empty-repository-boundaries/a/b/c/allowed"
mkdir -p "$TASK_TMP/walk-incremental-symlink-lexical-root/root" \
    "$TASK_TMP/walk-incremental-symlink-lexical-root/outside"
printf 'link\n' \
    > "$TASK_TMP/walk-incremental-symlink-lexical-root/root/.ignore"
: > "$TASK_TMP/walk-incremental-symlink-lexical-root/root/keep"
: > "$TASK_TMP/walk-incremental-symlink-lexical-root/outside/target"
ln -s ../outside/target \
    "$TASK_TMP/walk-incremental-symlink-lexical-root/root/link"
mkdir -p "$TASK_TMP/walk-incremental-multiple-roots/.git" \
    "$TASK_TMP/walk-incremental-multiple-roots/a" \
    "$TASK_TMP/walk-incremental-multiple-roots/b"
printf '/a/*.tmp\n/b/*.log\n' \
    > "$TASK_TMP/walk-incremental-multiple-roots/.gitignore"
: > "$TASK_TMP/walk-incremental-multiple-roots/a/drop.tmp"
: > "$TASK_TMP/walk-incremental-multiple-roots/a/keep.log"
: > "$TASK_TMP/walk-incremental-multiple-roots/b/keep.tmp"
: > "$TASK_TMP/walk-incremental-multiple-roots/b/drop.log"
mkdir -p "$TASK_TMP/walk-dot-dash-root/-"
: > "$TASK_TMP/walk-dot-dash-root/-/file"
mkdir -p "$TASK_TMP/walk-no-ignores/a/b/c" "$TASK_TMP/walk-no-ignores/x/y"
: > "$TASK_TMP/walk-no-ignores/a/b/foo"
: > "$TASK_TMP/walk-no-ignores/x/y/foo"
mkdir -p "$TASK_TMP/walk-filter/a/b/c" "$TASK_TMP/walk-filter/x/y"
: > "$TASK_TMP/walk-filter/a/b/foo"
: > "$TASK_TMP/walk-filter/x/y/foo"
mkdir -p "$TASK_TMP/walk-from-iter/a/b/c" "$TASK_TMP/walk-from-iter/d/e/f" \
    "$TASK_TMP/walk-from-iter/x/y"
: > "$TASK_TMP/walk-from-iter/a/b/foo"
: > "$TASK_TMP/walk-from-iter/d/e/f/foo"
: > "$TASK_TMP/walk-from-iter/x/y/foo"
mkdir -p "$TASK_TMP/walk-max-depth/a/b/c" "$TASK_TMP/walk-max-depth/a/.hidden"
: > "$TASK_TMP/walk-max-depth/foo"
: > "$TASK_TMP/walk-max-depth/a/foo"
: > "$TASK_TMP/walk-max-depth/a/.hidden/file"
: > "$TASK_TMP/walk-max-depth/a/b/foo"
: > "$TASK_TMP/walk-max-depth/a/b/c/foo"
mkdir -p "$TASK_TMP/walk-max-depth-ignore/leaf"
printf 'root file\n' > "$TASK_TMP/walk-max-depth-ignore/visible"
printf '{invalid\n' > "$TASK_TMP/walk-max-depth-ignore/leaf/.ignore"
printf 'nested file\n' > "$TASK_TMP/walk-max-depth-ignore/leaf/deep"
mkdir -p "$TASK_TMP/walk-max-filesize/a/b"
: > "$TASK_TMP/walk-max-filesize/foo"
head -c 400 /dev/zero > "$TASK_TMP/walk-max-filesize/bar"
head -c 600 /dev/zero > "$TASK_TMP/walk-max-filesize/baz"
head -c 600 /dev/zero > "$TASK_TMP/walk-max-filesize/a/foo"
head -c 500 /dev/zero > "$TASK_TMP/walk-max-filesize/a/bar"
head -c 200 /dev/zero > "$TASK_TMP/walk-max-filesize/a/baz"
mkdir -p "$TASK_TMP/walk-incremental-max-filesize/dir" \
    "$TASK_TMP/walk-incremental-max-filesize-links"
: > "$TASK_TMP/walk-incremental-max-filesize/empty"
printf '12345' > "$TASK_TMP/walk-incremental-max-filesize/at-limit"
printf '123456' > "$TASK_TMP/walk-incremental-max-filesize/over-limit"
: > "$TASK_TMP/walk-incremental-max-filesize/dir/descendant"
printf 'target contents are much longer than the size limit' \
    > "$TASK_TMP/walk-incremental-max-filesize-links/target"
ln -s target "$TASK_TMP/walk-incremental-max-filesize-links/link"
mkdir -p "$TASK_TMP/walk-max-filesize-filter/a/skipdir"
head -c 400 /dev/zero > "$TASK_TMP/walk-max-filesize-filter/keep"
: > "$TASK_TMP/walk-max-filesize-filter/skip"
head -c 600 /dev/zero > "$TASK_TMP/walk-max-filesize-filter/large"
: > "$TASK_TMP/walk-max-filesize-filter/a/keep"
head -c 200 /dev/zero > "$TASK_TMP/walk-max-filesize-filter/a/skip"
head -c 500 /dev/zero > "$TASK_TMP/walk-max-filesize-filter/a/boundary"
: > "$TASK_TMP/walk-max-filesize-filter/a/skipdir/keep"
mkdir -p "$TASK_TMP/custom-ignore" "$TASK_TMP/custom-ignore-over-ignore" "$TASK_TMP/custom-ignore-precedence"
printf 'foo\n!bar\n' > "$TASK_TMP/custom-ignore/.customignore"
: > "$TASK_TMP/custom-ignore/foo"
: > "$TASK_TMP/custom-ignore/bar"
: > "$TASK_TMP/custom-ignore/baz"
printf 'foo\n' > "$TASK_TMP/custom-ignore-over-ignore/.ignore"
printf '!foo\n' > "$TASK_TMP/custom-ignore-over-ignore/.rgignore"
: > "$TASK_TMP/custom-ignore-over-ignore/foo"
: > "$TASK_TMP/custom-ignore-over-ignore/bar"
printf 'foo\n' > "$TASK_TMP/custom-ignore-precedence/.customignore1"
printf '!foo\n' > "$TASK_TMP/custom-ignore-precedence/.customignore2"
: > "$TASK_TMP/custom-ignore-precedence/foo"
: > "$TASK_TMP/custom-ignore-precedence/bar"
mkdir -p "$TASK_TMP/ignore-error-one/.git" "$TASK_TMP/ignore-error-both/.git" \
    "$TASK_TMP/ignore-error-partial/.git" "$TASK_TMP/ignore-error-partial-override/.git"
mkdir -p "$TASK_TMP/ignore-empty"
printf '{foo' > "$TASK_TMP/ignore-error-one/.gitignore"
printf '{foo' > "$TASK_TMP/ignore-error-both/.gitignore"
printf '{bar' > "$TASK_TMP/ignore-error-both/.ignore"
printf '{foo\nbar' > "$TASK_TMP/ignore-error-partial/.gitignore"
printf '{foo\nbar' > "$TASK_TMP/ignore-error-partial-override/.gitignore"
printf '!bar' > "$TASK_TMP/ignore-error-partial-override/.ignore"
for fixture in ignore-error-one ignore-error-both ignore-error-partial ignore-error-partial-override; do
    : > "$TASK_TMP/$fixture/foo"
    : > "$TASK_TMP/$fixture/bar"
    : > "$TASK_TMP/$fixture/baz"
done
mkdir -p "$TASK_TMP/ignore-file-cwd/a/b/c"
printf '/haystack\n' > "$TASK_TMP/ignore-file-cwd/.test.gitignore"
: > "$TASK_TMP/ignore-file-cwd/a/b/c/haystack"
mkdir -p "$TASK_TMP/binary-report"
printf 'foo\000bar\nfoo\000baz\n' > "$TASK_TMP/binary-report/hay"
mkdir -p "$TASK_TMP/binary-late"
printf 'match before\n' > "$TASK_TMP/data/binary-late.txt"
for index in {1..9000}; do printf 'padding\n'; done >> "$TASK_TMP/data/binary-late.txt"
printf '\000match after\n' >> "$TASK_TMP/data/binary-late.txt"
cp "$TASK_TMP/data/binary-late.txt" "$TASK_TMP/binary-late/hay"
mkdir -p "$TASK_TMP/binary-mmap-late"
printf 'match before\n' > "$TASK_TMP/data/binary-mmap-late.txt"
for index in {1..9000}; do printf 'padding\n'; done >> "$TASK_TMP/data/binary-mmap-late.txt"
printf '\000padding after nul\nmatch after\n' >> "$TASK_TMP/data/binary-mmap-late.txt"
cp "$TASK_TMP/data/binary-mmap-late.txt" "$TASK_TMP/binary-mmap-late/hay"
printf 'prefix abcdef\000suffix\n' > "$TASK_TMP/data/binary-mmap-near-nul.txt"
printf 'abc Sherlock and Watson Sherlock\nplain Watson\n' > "$TASK_TMP/data/columns.txt"
cat > "$TASK_TMP/printer-sherlock.txt" <<'EOF'
For the Doctor Watsons of this world, as opposed to the Sherlock
Holmeses, success in the province of detective work must always
be, to a very large extent, the result of luck. Sherlock Holmes
can extract a clew from a wisp of straw or a flake of cigar ash;
but Doctor Watson has to have it taken out for him and dusted,
EOF
printf '%s' 'and exhibited clearly, with a label attached.' >> "$TASK_TMP/printer-sherlock.txt"
cp "$TASK_TMP/printer-sherlock.txt" "$TASK_TMP/data/sherlock"

# Ported from grep_printer and grep_searcher crate documentation examples.
run_isolated_rg --no-heading --no-filename --line-number Sherlock \
    "$TASK_TMP/printer-sherlock.txt" > "$TASK_TMP/printer-doc-rg"
run_isolated_gg --no-heading --no-filename --line-number Sherlock \
    "$TASK_TMP/printer-sherlock.txt" > "$TASK_TMP/printer-doc-gg"
cat > "$TASK_TMP/printer-doc-expected" <<'EOF'
1:For the Doctor Watsons of this world, as opposed to the Sherlock
3:be, to a very large extent, the result of luck. Sherlock Holmes
EOF
diff -u "$TASK_TMP/printer-doc-expected" "$TASK_TMP/printer-doc-rg"
diff -u "$TASK_TMP/printer-doc-expected" "$TASK_TMP/printer-doc-gg"

run_isolated_rg --no-heading --no-filename --line-number --only-matching \
    'Doctor \w+' "$TASK_TMP/printer-sherlock.txt" > "$TASK_TMP/searcher-doc-rg"
run_isolated_gg --no-heading --no-filename --line-number --only-matching \
    'Doctor \w+' "$TASK_TMP/printer-sherlock.txt" > "$TASK_TMP/searcher-doc-gg"
cat > "$TASK_TMP/searcher-doc-expected" <<'EOF'
1:Doctor Watsons
5:Doctor Watson
EOF
diff -u "$TASK_TMP/searcher-doc-expected" "$TASK_TMP/searcher-doc-rg"
diff -u "$TASK_TMP/searcher-doc-expected" "$TASK_TMP/searcher-doc-gg"

mkdir -p "$TASK_TMP/data/byte-offset"
printf 'before Sherlock\nnot match\nSherlock after\n' > "$TASK_TMP/data/byte-offset/sherlock"
mkdir -p "$TASK_TMP/data/vimgrep"
printf 'abc Sherlock and Watson Sherlock\nplain Watson\n' > "$TASK_TMP/data/vimgrep/sherlock.txt"
mkdir -p "$TASK_TMP/data/heading"
printf 'Sherlock Holmes lives on Baker Street.\nSherlock again\n' > "$TASK_TMP/data/heading/foo"
printf 'A second Sherlock story.\n' > "$TASK_TMP/data/heading/bar"
printf 'foo\nfoo\n' > "$TASK_TMP/data/null-count.txt"
printf 'foo\000bar\000\000\000baz\000' > "$TASK_TMP/data/null-data.txt"
printf 'before\000hit-one\000gap-one\000gap-two\000hit-two\000after\000' > "$TASK_TMP/data/null-data-context.txt"
printf 'foo\nctx\nbar\nctx\nfoo\nctx\n' > "$TASK_TMP/data/context-separators.txt"
printf 'before\nhit\nafter\n' > "$TASK_TMP/data/field-separators.txt"
printf 'the the\nfoo the\nSherlock\n' > "$TASK_TMP/data/count-matches.txt"
printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\n' > "$TASK_TMP/data/dfa-size-limit.txt"
printf '123abc\n' > "$TASK_TMP/data/regex-size-limit.txt"
printf 'Word\nword\nWORD\n' > "$TASK_TMP/data/smart-case.txt"
printf 'tEsT\ntesting\nnot-test\n' > "$TASK_TMP/data/regex-word-boundary.txt"
printf "peshwaship 're seminomata\n" > "$TASK_TMP/data/regex-word-boundary-space.txt"
printf 'éclair\nÉclair\n' > "$TASK_TMP/data/unicode-smart-case.txt"
printf 'kelvin\nKelvin\nKelvin\n1elvin\n' > "$TASK_TMP/data/unicode-class-kelvin.txt"
printf 'Àx\nàx\nÞx\nþx\n' > "$TASK_TMP/data/unicode-class-range.txt"
printf 'a\nA\né\nÉ\nK\n7\n_\nΩ\nω\nfooα\n𐐨\n𐐀\n中\n' \
    > "$TASK_TMP/data/unicode-property.txt"
printf 'A\na\né\nÉ\nk\nK\nK\nΩ\nω\nα\nβ\n7\n_\n' \
    > "$TASK_TMP/data/unicode-casefold-property.txt"
printf 'a\nb\nc\nd\ng\nh\nx\ny\nz\nA\nC\nG\nΩ\nω\nα\nβ\n·\nʹ\ǹ\nа\nА\n1\n_\n-\n&\n]\né\nÉ\n' \
    > "$TASK_TMP/data/unicode-class-set.txt"
printf 'α\nβ\nΩ\nあ\nア\nー\n・\n中\nA\n7\n' \
    > "$TASK_TMP/data/unicode-script-property.txt"
printf 'ABC\nabc\n7\n_\né\n中\n©\n😀\n \t\na‍b\n\u0378\n' \
    > "$TASK_TMP/data/unicode-binary-property.txt"
printf 'foo\nFoo\nfoO\nFOO\nfoo\\\nFOO\\\nfoo1\nFOO1\nfooX\nFOOX\nfooa\nFOOA\nfooA\nFOOA\nfoo\t\nfoo\\S\nFOO\\S\naBc1\nabc1\nABc1\naa\nAA\nAa\n' > "$TASK_TMP/data/smart-case-rust-ast.txt"
printf 'literal dot: .\nregex metachar: a\n' > "$TASK_TMP/data/unicode-escape-meta.txt"
mkdir -p "$TASK_TMP/data/max-depth/one/too"
printf 'far\n' > "$TASK_TMP/data/max-depth/one/pass"
printf 'far\n' > "$TASK_TMP/data/max-depth/one/too/many"
printf 'zzz\n    For the Doctor Watsons of this world, as opposed to the Sherlock\n  Holmeses, success in the province of detective work must always\n\tbe, to a very large extent, the result of luck. Sherlock Holmes\n     can extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\n and exhibited clearly, with a label attached.\n' > "$TASK_TMP/data/trim.txt"
printf 'test\ntest abcdefghijklmnopqrstuvwxyz test\n' > "$TASK_TMP/data/max-columns-matches.txt"
printf 'test\nabcdefghijklmnopqrstuvwxyz\n' > "$TASK_TMP/data/max-columns-context.txt"
printf 'Sherlock met Sherlock\nDoctor Watson\nof this and of luck\nfoo foo foo\n' > "$TASK_TMP/data/replace.txt"
printf 'xxx\n' > "$TASK_TMP/data/replace-interpolation.txt"
printf 'yyyxxx\n' > "$TASK_TMP/data/replace-adjacent.txt"
printf 'before\nhit "quoted"\n' > "$TASK_TMP/data/json.txt"
printf 'before\r\nhit\r\n' > "$TASK_TMP/data/json-crlf.txt"
printf 'test\r\n\n' > "$TASK_TMP/data/json-crlf-empty.txt"
printf '\377\n' > "$TASK_TMP/data/json-bytes.txt"
printf 'Watson one\nWatson two\nWatson three\n' > "$TASK_TMP/data/json-max-matches.txt"
printf 'a\nb\nc\nd\ne\nd\ne\nd\ne\nd\ne\n' > "$TASK_TMP/data/json-max-matches-context.txt"
printf '\377\n\377f\n\377fo\n\377foo\n\377foob\n\377fooba\n\377foobar\n' > "$TASK_TMP/data/json-base64.txt"
printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew \000 from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.' > "$TASK_TMP/data/json-binary.txt"
printf 'pre\n.a1\n.b2 .a3\n.b4\n.c5\npost\n' > "$TASK_TMP/data/json-multiline.txt"
printf 'left\nright\n' > "$TASK_TMP/data/multiline-any.txt"
printf 'match one\n' > "$TASK_TMP/data/input-one.txt"
printf 'match two\n' > "$TASK_TMP/data/input-two.txt"
printf 'match three\n' > "$TASK_TMP/data/input-three.txt"
printf 'foo and bar\nfz\n' > "$TASK_TMP/data/pattern-multiple.txt"
printf 'foo\n-foo\nbar\nquux\n' > "$TASK_TMP/data/regexp-flags.txt"
printf 'fz\n' > "$TASK_TMP/data/pattern-single.txt"
printf 'input-one.txt\r\ninput-two.txt' > "$TASK_TMP/data/input-list-crlf.txt"
printf 'input-two.txt\0input-one.txt\0' > "$TASK_TMP/data/input-list-nul.txt"
printf 'input-one.txt\0' > "$TASK_TMP/data/input-list-bad.txt"
printf 'foo\nbar\n' > "$TASK_TMP/data/pattern-file.txt"
printf 'foo\n' > "$TASK_TMP/data/-pattern-file.txt"
invalid_pattern_file_path=$'pattern-\xff-file.txt'
printf 'foo\n' > "$TASK_TMP/data/$invalid_pattern_file_path"
printf 'foo\nbar\\s+foo\n[a-z]{3}\n' > "$TASK_TMP/data/pattern-reader.txt"
printf 'foo\nbar foo\nabc\n123\n' > "$TASK_TMP/data/pattern-reader-input.txt"
printf 'foo\nabc\xffxyz\n' > "$TASK_TMP/data/pattern-file-invalid-utf8.txt"
printf 'foo(bar\n' > "$TASK_TMP/data/pattern-literal.txt"
printf '[foo]' > "$TASK_TMP/data/pattern-no-final-newline.txt"
printf '[foo]\n' > "$TASK_TMP/data/pattern-final-newline.txt"
: > "$TASK_TMP/data/pattern-empty-file.txt"
printf '\n' > "$TASK_TMP/data/pattern-empty-line.txt"
printf '\nfoo\nbar\nfoobar\n\nbaz\n' > "$TASK_TMP/data/passthru.txt"
printf 'foo\nbar\nbaz\nquux\n' > "$TASK_TMP/data/passthru-context.txt"
printf 'line1\nline2\nline3\nline4\nline5' > "$TASK_TMP/data/stop-on-nonmatch.txt"
printf 'line1\nline2\n' > "$TASK_TMP/data/stop-on-nonmatch-multiline.txt"
printf 'foo1\nfoo2\nfoo3\n' > "$TASK_TMP/data/stats.txt"
printf 'foo1\nfoo2\nfoo3\n' > "$TASK_TMP/data/stats-two.txt"
printf 'zzzzzzzzzz' > "$TASK_TMP/data/stats-unmatched.txt"
printf 'foo1\nfoo2\nfoo3\nfoo4\nfoo5\n' > "$TASK_TMP/data/stats-max-count.txt"
printf 'a\nb\nc\na\nb\nc' > "$TASK_TMP/data/max-count-multiline.txt"
printf 'hello\nworld\n' > "$TASK_TMP/data/multiline-term-replace.txt"
printf 'foo1\nctx\nfoo2\n' > "$TASK_TMP/data/stats-context.txt"
printf '     0123456789abcdefghijklmnopqrstuvwxyz\n' > "$TASK_TMP/data/trim-max-columns-preview.txt"
for index in {1..10000}; do printf 'filler\n'; done > "$TASK_TMP/data/context-compact.txt"
printf 'target\n' >> "$TASK_TMP/data/context-compact.txt"
printf 'minimum min amin\nmaximum max amax\n' > "$TASK_TMP/data/word"
printf 'some.domain.com\nsome.domain.com/x\n' > "$TASK_TMP/data/no-unicode-word.txt"
printf 'foo\nfoobar\nbar\n' > "$TASK_TMP/data/line-regexp"
printf '...\n' > "$TASK_TMP/data/word-period"
mkdir -p "$TASK_TMP/sort-order/a-dir" "$TASK_TMP/sort-order/c-dir"
printf 'needle nested a\n' > "$TASK_TMP/sort-order/a-dir/child.txt"
printf 'needle root b\n' > "$TASK_TMP/sort-order/b.txt"
printf 'needle nested c\n' > "$TASK_TMP/sort-order/c-dir/child.txt"
mkdir -p "$TASK_TMP/sort-accessed/dir"
printf 'needle a\n' > "$TASK_TMP/sort-accessed/a"
printf 'needle c\n' > "$TASK_TMP/sort-accessed/dir/c"
printf 'needle b\n' > "$TASK_TMP/sort-accessed/b"
printf 'needle d\n' > "$TASK_TMP/sort-accessed/dir/d"
touch -a -d '2001-01-01 00:00:00 UTC' "$TASK_TMP/sort-accessed/a"
touch -a -d '2001-01-02 00:00:00 UTC' "$TASK_TMP/sort-accessed/dir/c"
touch -a -d '2001-01-03 00:00:00 UTC' "$TASK_TMP/sort-accessed/b"
touch -a -d '2001-01-04 00:00:00 UTC' "$TASK_TMP/sort-accessed/dir/d"
mkdir -p "$TASK_TMP/filetypes-basic" "$TASK_TMP/filetypes-lang" \
    "$TASK_TMP/filetypes-custom" "$TASK_TMP/filetypes-rustdoc"
mkdir -p "$TASK_TMP/pathutil-names/foo" "$TASK_TMP/pathutil-names/foo\bar" \
    "$TASK_TMP/pathutil-hidden/dir" "$TASK_TMP/pathutil-hidden/.dir." \
    "$TASK_TMP/pathutil-prefix/foo" \
    "$TASK_TMP/pathutil-prefix/foobar" "$TASK_TMP/pathutil-ext"
mkdir -p "$TASK_TMP/glob-case" "$TASK_TMP/glob-case-unicode"
touch "$TASK_TMP/glob-case-unicode/café.txt" \
    "$TASK_TMP/glob-case-unicode/CAFÉ.txt" \
    "$TASK_TMP/glob-case-unicode/CAFé.txt"
mkdir -p "$TASK_TMP/globset-works/src/grep/src" "$TASK_TMP/globset-works/src/a" \
    "$TASK_TMP/globset-works/tests" "$TASK_TMP/globset-memory"
mkdir -p "$TASK_TMP/globset-docs/single/foo" "$TASK_TMP/globset-docs/multiple/src/bar/baz"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-basic/plain"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-basic/file.py"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-basic/file.rs"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-lang/file.py"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-lang/file.rs"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-custom/plain"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-custom/file.py"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-custom/file.rs"
printf 'Sherlock\n' > "$TASK_TMP/filetypes-custom/file.wat"
: > "$TASK_TMP/filetypes-rustdoc/foo.rs"
: > "$TASK_TMP/filetypes-rustdoc/foo.c"
: > "$TASK_TMP/filetypes-rustdoc/x.foo"
: > "$TASK_TMP/filetypes-rustdoc/x.bar"
: > "$TASK_TMP/filetypes-rustdoc/x.cpp"
: > "$TASK_TMP/pathutil-names/single"
: > "$TASK_TMP/pathutil-names/foo/bar"
: > "$TASK_TMP/pathutil-names/foo\bar/baz"
: > "$TASK_TMP/pathutil-hidden/.foo"
: > "$TASK_TMP/pathutil-hidden/.foo."
: > "$TASK_TMP/pathutil-hidden/.foo.."
: > "$TASK_TMP/pathutil-hidden/..."
: > "$TASK_TMP/pathutil-hidden/foo."
: > "$TASK_TMP/pathutil-hidden/visible"
: > "$TASK_TMP/pathutil-hidden/dir/.foo."
: > "$TASK_TMP/pathutil-hidden/dir/..."
: > "$TASK_TMP/pathutil-hidden/dir/..b.."
: > "$TASK_TMP/pathutil-hidden/dir/foo."
: > "$TASK_TMP/pathutil-hidden/.dir./inner"
printf 'secret\n' > "$TASK_TMP/pathutil-prefix/foo/.gitignore"
: > "$TASK_TMP/pathutil-prefix/foo/secret"
: > "$TASK_TMP/pathutil-prefix/foo/visible"
: > "$TASK_TMP/pathutil-prefix/foobar/secret"
: > "$TASK_TMP/pathutil-ext/foo.rs"
: > "$TASK_TMP/pathutil-ext/.rs"
: > "$TASK_TMP/pathutil-ext/..rs"
: > "$TASK_TMP/pathutil-ext/plain"
printf 'Sherlock\n' > "$TASK_TMP/glob-case/file.HTML"
printf 'Sherlock\n' > "$TASK_TMP/glob-case/file.html"
printf 'Sherlock\n' > "$TASK_TMP/glob-case/-glob.special"
: > "$TASK_TMP/globset-works/foo.c"
: > "$TASK_TMP/globset-works/src/foo.c"
: > "$TASK_TMP/globset-works/foo.rs"
: > "$TASK_TMP/globset-works/tests/foo.rs"
: > "$TASK_TMP/globset-works/src/foo.rs"
: > "$TASK_TMP/globset-works/src/grep/src/main.rs"
: > "$TASK_TMP/globset-works/src/lib.rs"
: > "$TASK_TMP/globset-works/src/a/b.c"
: > "$TASK_TMP/globset-memory/ZfooZquuxZ"
: > "$TASK_TMP/globset-memory/XbarX"
: > "$TASK_TMP/globset-memory/nada"
: > "$TASK_TMP/globset-docs/single/foo.rs"
: > "$TASK_TMP/globset-docs/single/foo/bar.rs"
: > "$TASK_TMP/globset-docs/single/Cargo.toml"
: > "$TASK_TMP/globset-docs/multiple/src/bar/baz/foo.rs"
: > "$TASK_TMP/globset-docs/multiple/src/lib.rs"
: > "$TASK_TMP/globset-docs/multiple/Cargo.toml"

(
    cd "$TASK_TMP/null-files"
    "$TASK_TMP/gg" --null --files > "$TASK_TMP/actual"
    printf 'sherlock\0' > "$TASK_TMP/expected"
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

(
    cd "$TASK_TMP"
    # Ported from flags::defs::test_null: default, --null, and -0 pathname separators.
    run_isolated_rg --files null-files > "$TASK_TMP/expected"
    run_isolated_gg --files null-files > "$TASK_TMP/actual"
    printf 'null-files/sherlock\n' > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    for flag in --null -0; do
        run_isolated_rg "$flag" --files null-files > "$TASK_TMP/expected"
        run_isolated_gg "$flag" --files null-files > "$TASK_TMP/actual"
        printf 'null-files/sherlock\0' > "$TASK_TMP/expected-known"
        diff -a -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
        diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    done
)

(
    cd "$TASK_TMP/null-match"
    "$TASK_TMP/gg" --null --files-with-matches Sherlock > "$TASK_TMP/actual"
    printf 'sherlock\0' > "$TASK_TMP/expected"
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

(
    cd "$TASK_TMP/null-no-match"
    "$TASK_TMP/gg" --null --files-without-match Sherlock > "$TASK_TMP/actual"
    printf 'file.py\0' > "$TASK_TMP/expected"
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

(
    cd "$TASK_TMP/null-match"
    if "$TASK_TMP/gg" --files-with-matches --files-without-match Sherlock > "$TASK_TMP/actual"; then
        mode_status=0
    else
        mode_status=$?
    fi
    [[ "$mode_status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected --files-without-match to override earlier --files-with-matches\n' >&2
        exit 1
    }
    rg --files-without-match --files-with-matches Sherlock > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --files-without-match --files-with-matches Sherlock > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

set +e
"$TASK_TMP/gg" -q needle "$TASK_TMP/quiet/matched.txt" > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 0 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected quiet match to exit 0 with no output, got %s\n' "$status" >&2
    exit 1
}

set +e
"$TASK_TMP/gg" --quiet --files -g '*.py' "$TASK_TMP/quiet" > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 0 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected quiet file listing to exit 0 with no output, got %s\n' "$status" >&2
    exit 1
}

set +e
"$TASK_TMP/gg" --quiet --files-without-match needle "$TASK_TMP/quiet/non-match.txt" > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 0 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected quiet non-match file listing to exit 0 with no output, got %s\n' "$status" >&2
    exit 1
}

set +e
"$TASK_TMP/gg" --quiet --files-without-match needle "$TASK_TMP/quiet/matched.txt" > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected quiet matching file listing to exit 1 with no output, got %s\n' "$status" >&2
    exit 1
}

for quiet_mode in --json --files-with-matches --files-without-match --count --count-matches; do
    for quiet_order in before after; do
        if [[ "$quiet_order" == before ]]; then
            quiet_args=(-q "$quiet_mode")
        else
            quiet_args=("$quiet_mode" -q)
        fi
        set +e
        run_isolated_rg "${quiet_args[@]}" needle "$TASK_TMP/quiet/matched.txt" \
            > "$TASK_TMP/quiet-upstream-output"
        upstream_status=$?
        run_isolated_gg "${quiet_args[@]}" needle "$TASK_TMP/quiet/matched.txt" \
            > "$TASK_TMP/quiet-goose-output"
        goose_status=$?
        set -e
        [[ "$goose_status" -eq "$upstream_status" ]] || {
            printf 'quiet precedence mismatch for %s (%s): rg=%s gg=%s\n' \
                "$quiet_mode" "$quiet_order" "$upstream_status" "$goose_status" >&2
            exit 1
        }
        if [[ "$quiet_mode" == --json ]]; then
            jq -S -s 'map(if .type == "summary" then .data.elapsed_total = null | .data.stats.elapsed = null else . end)' \
                "$TASK_TMP/quiet-upstream-output" > "$TASK_TMP/quiet-upstream-normalized"
            jq -S -s 'map(if .type == "summary" then .data.elapsed_total = null | .data.stats.elapsed = null else . end)' \
                "$TASK_TMP/quiet-goose-output" > "$TASK_TMP/quiet-goose-normalized"
            diff -u "$TASK_TMP/quiet-upstream-normalized" "$TASK_TMP/quiet-goose-normalized"
            jq -e -s 'length == 1 and .[0].type == "summary"' \
                "$TASK_TMP/quiet-goose-output" > /dev/null
        else
            diff -u "$TASK_TMP/quiet-upstream-output" "$TASK_TMP/quiet-goose-output"
            [[ ! -s "$TASK_TMP/quiet-goose-output" ]] || {
                printf 'quiet mode printed output for %s (%s)\n' "$quiet_mode" "$quiet_order" >&2
                exit 1
            }
        fi
    done
done

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --no-ignore -F needle no-ignore > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
no-ignore/generic.txt:needle generic
no-ignore/ignored.txt:needle ignored
no-ignore/visible.txt:needle visible
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_no_ignore: --ignore reverses the aggregate switch.
(
    cd "$TASK_TMP"
    run_isolated_rg --no-ignore --ignore -F needle no-ignore > "$TASK_TMP/expected"
    run_isolated_gg --no-ignore --ignore -F needle no-ignore > "$TASK_TMP/actual"
)
printf 'no-ignore/visible.txt:needle visible\n' > "$TASK_TMP/no-ignore-reset-known"
diff -u "$TASK_TMP/no-ignore-reset-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/no-ignore-reset-known" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --no-ignore --hidden --files-with-matches -F needle no-ignore > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
no-ignore/.hidden.txt
no-ignore/generic.txt
no-ignore/ignored.txt
no-ignore/visible.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --no-ignore-vcs --sort path --files ignore-controls > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
ignore-controls/foo.txt
ignore-controls/quux.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --no-ignore-dot --sort path --files ignore-controls > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
ignore-controls/bar.txt
ignore-controls/quux.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_no_ignore_dot: --ignore-dot resets the switch.
(
    cd "$TASK_TMP"
    run_isolated_rg --no-ignore-dot --ignore-dot --sort path --files ignore-controls > "$TASK_TMP/expected"
    run_isolated_gg --no-ignore-dot --ignore-dot --sort path --files ignore-controls > "$TASK_TMP/actual"
)
printf 'ignore-controls/quux.txt\n' > "$TASK_TMP/ignore-dot-reset-known"
diff -u "$TASK_TMP/ignore-dot-reset-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/ignore-dot-reset-known" "$TASK_TMP/actual"

set +e
(
    cd "$TASK_TMP/nothing-searched"
    "$TASK_TMP/gg" needle > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
)
status=$?
set -e
[[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected an ignored-only implicit search to exit 2 without stdout, got %s\n' "$status" >&2
    exit 1
}
cat > "$TASK_TMP/expected-error" <<'EOF'
rg: No files were searched, which means ripgrep probably applied a filter you didn't expect.
Running with --debug will show why files are being skipped.
EOF
diff -u "$TASK_TMP/expected-error" "$TASK_TMP/error"

set +e
"$TASK_TMP/gg" needle "$TASK_TMP/nothing-searched" > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" && ! -s "$TASK_TMP/error" ]] || {
    printf 'expected an explicit ignored-only search to exit 1 without output, got %s\n' "$status" >&2
    exit 1
}

set +e
(
    cd "$TASK_TMP/nothing-searched"
    "$TASK_TMP/gg" --no-messages needle > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
)
status=$?
set -e
[[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" && ! -s "$TASK_TMP/error" ]] || {
    printf 'expected --no-messages to suppress the ignored-only warning, got status %s\n' "$status" >&2
    exit 1
}

set +e
(
    cd "$TASK_TMP/nothing-searched"
    "$TASK_TMP/gg" --no-messages --messages needle > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
)
status=$?
set -e
[[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected --messages to restore the warning with exit 2, got %s\n' "$status" >&2
    exit 1
}
diff -u "$TASK_TMP/expected-error" "$TASK_TMP/error"

set +e
"$TASK_TMP/gg" --no-messages needle "$TASK_TMP/nothing-searched/missing" > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" && ! -s "$TASK_TMP/error" ]] || {
    printf 'expected --no-messages to suppress a missing-path error without changing exit status, got %s\n' "$status" >&2
    exit 1
}

control_path=$'missing\x1b[2J\u009b'
set +e
"$TASK_TMP/gg" needle "$control_path" > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected a missing control-character path to exit 2, got %s\n' "$status" >&2
    exit 1
}
printf 'grip/gg: path does not exist: missing\357\277\275[2J\357\277\275\n' > "$TASK_TMP/expected-error"
cmp -s "$TASK_TMP/expected-error" "$TASK_TMP/error" || {
    printf 'expected diagnostic path controls to be replaced by U+FFFD\n' >&2
    exit 1
}

mkdir -p "$TASK_TMP/path-escape"
control_name=$'a\tb\rc\x1b[2J\x7fd'
unicode_c1_name=$'u\u009bv'
invalid_c1_name=$'i\x9bj'
invalid_noncontrol_name=$'n\xe9m'
unicode_name='é€中'
: > "$TASK_TMP/path-escape/$control_name"
: > "$TASK_TMP/path-escape/$unicode_c1_name"
: > "$TASK_TMP/path-escape/$invalid_c1_name"
: > "$TASK_TMP/path-escape/$invalid_noncontrol_name"
: > "$TASK_TMP/path-escape/$unicode_name"
run_isolated_rg --sort path --files "$TASK_TMP/path-escape" > "$TASK_TMP/path-escape-rg"
run_isolated_gg --sort path --files "$TASK_TMP/path-escape" > "$TASK_TMP/path-escape-gg"
diff -u "$TASK_TMP/path-escape-rg" "$TASK_TMP/path-escape-gg"

# Newlines are valid filename bytes on Unix; they must not split the traversal
# queue or the directory-entry list.
newline_root="$TASK_TMP/path"$'\n'"root"
newline_tree="$TASK_TMP/newline-tree"
newline_file=$'line\nbreak.txt'
mkdir -p "$newline_root" "$newline_tree"
printf 'needle in newline root\n' > "$newline_root/root.txt"
printf 'needle in newline file\n' > "$newline_tree/$newline_file"
run_isolated_rg --no-heading -n needle "$newline_root" > "$TASK_TMP/expected"
run_isolated_gg --no-heading -n needle "$newline_root" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg --no-heading -n needle "$newline_tree" > "$TASK_TMP/expected"
run_isolated_gg --no-heading -n needle "$newline_tree" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

bash "$ROOT/scripts/test-directory-enumeration.sh" "$TASK_TMP/gg"

set +e
"$TASK_TMP/gg" --no-messages '[' "$TASK_TMP/quiet/matched.txt" > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 && -s "$TASK_TMP/error" ]] || {
    printf 'expected --no-messages to preserve regex syntax errors, got status %s\n' "$status" >&2
    exit 1
}

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files ignore-exclude > "$TASK_TMP/actual"
)
printf 'ignore-exclude/bar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        "$TASK_TMP/gg" --sort path --files global-excludes/foo > "$TASK_TMP/actual"
)
printf 'global-excludes/foo/foo1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_no_ignore_global: disable and restore global ignore rules.
(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        rg --sort path --files --no-ignore-global global-excludes/foo > "$TASK_TMP/expected"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        "$TASK_TMP/gg" --sort path --files --no-ignore-global global-excludes/foo > "$TASK_TMP/actual"
)
printf 'global-excludes/foo/foo1\nglobal-excludes/foo/foo2\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        rg --sort path --files --no-ignore-global --ignore-global global-excludes/foo > "$TASK_TMP/expected"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        "$TASK_TMP/gg" --sort path --files --no-ignore-global --ignore-global global-excludes/foo > "$TASK_TMP/actual"
)
printf 'global-excludes/foo/foo1\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

# Individual reset aliases still apply after the aggregate --no-ignore switch.
(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        rg --sort path --files --no-ignore --ignore-global --ignore-vcs global-excludes/foo > "$TASK_TMP/expected"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        "$TASK_TMP/gg" --sort path --files --no-ignore --ignore-global --ignore-vcs global-excludes/foo > "$TASK_TMP/actual"
)
printf 'global-excludes/foo/foo1\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        rg --sort path --files --no-ignore-vcs global-excludes/foo > "$TASK_TMP/expected"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        "$TASK_TMP/gg" --sort path --files --no-ignore-vcs global-excludes/foo > "$TASK_TMP/actual"
)
printf 'global-excludes/foo/foo1\nglobal-excludes/foo/foo2\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        rg --sort path --files --no-ignore --ignore global-excludes/foo > "$TASK_TMP/expected"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes/config" \
        "$TASK_TMP/gg" --sort path --files --no-ignore --ignore global-excludes/foo > "$TASK_TMP/actual"
)
printf 'global-excludes/foo/foo1\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes-quoted/config" \
        "$TASK_TMP/gg" --sort path --files global-excludes-quoted/foo > "$TASK_TMP/actual"
)
printf 'global-excludes-quoted/foo/foo1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes-wrong-key/config" \
        "$TASK_TMP/gg" --sort path --files global-excludes-wrong-key/foo > "$TASK_TMP/actual"
)
printf 'global-excludes-wrong-key/foo/foo1\nglobal-excludes-wrong-key/foo/foo2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes-malformed/config" \
        "$TASK_TMP/gg" --sort path --files global-excludes-malformed/foo > "$TASK_TMP/actual"
)
printf 'global-excludes-malformed/foo/foo1\nglobal-excludes-malformed/foo/foo2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" \
        GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes-spaces/config" \
        "$TASK_TMP/gg" --sort path --files global-excludes-spaces/foo > "$TASK_TMP/actual"
)
printf 'global-excludes-spaces/foo/foo1\nglobal-excludes-spaces/foo/foo2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-config-home" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes-inner/config" \
        "$TASK_TMP/gg" --sort path --files global-excludes-inner/foo > "$TASK_TMP/actual"
)
printf 'global-excludes-inner/foo/foo1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    HOME="$TASK_TMP/global-excludes-home-dir" XDG_CONFIG_HOME="$TASK_TMP/global-config-xdg" GIT_CONFIG_SYSTEM=/dev/null \
        GIT_CONFIG_GLOBAL="$TASK_TMP/global-excludes-home-dir/config" \
        "$TASK_TMP/gg" --sort path --files global-excludes-home/foo > "$TASK_TMP/actual"
)
printf 'global-excludes-home/foo/foo1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --no-ignore-exclude ignore-exclude > "$TASK_TMP/actual"
)
printf 'ignore-exclude/bar\nignore-exclude/foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/worktree"
    "$TASK_TMP/gg" --sort path --files repotree > "$TASK_TMP/actual"
)
printf 'repotree/not-ignored\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf 'gitdir: %s\n' "$TASK_TMP/worktree/repo/.git/worktrees/repotree" > "$TASK_TMP/worktree/repotree/.git"
(
    cd "$TASK_TMP/worktree"
    "$TASK_TMP/gg" --sort path --files repotree > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf '%s\n' "$TASK_TMP/worktree/repo/.git" > "$TASK_TMP/worktree/repo/.git/worktrees/repotree/commondir"
printf 'absolute-ignored\n' >> "$TASK_TMP/worktree/repo/.git/info/exclude"
: > "$TASK_TMP/worktree/repotree/absolute-ignored"
(
    cd "$TASK_TMP/worktree"
    "$TASK_TMP/gg" --sort path --files repotree > "$TASK_TMP/actual"
)
printf 'repotree/not-ignored\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

mkdir -p "$TASK_TMP/worktree-missing/repo/.git/worktrees/repotree" "$TASK_TMP/worktree-missing/repotree"
printf 'gitdir: repo/.git/worktrees/repotree\n' > "$TASK_TMP/worktree-missing/repotree/.git"
: > "$TASK_TMP/worktree-missing/repotree/ignored"
: > "$TASK_TMP/worktree-missing/repotree/not-ignored"
(
    cd "$TASK_TMP/worktree-missing"
    "$TASK_TMP/gg" --sort path --files repotree > "$TASK_TMP/actual"
)
printf 'repotree/ignored\nrepotree/not-ignored\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

mkdir -p "$TASK_TMP/worktree-invalid/repotree"
: > "$TASK_TMP/worktree-invalid/repotree/ignored"
: > "$TASK_TMP/worktree-invalid/repotree/not-ignored"
printf 'garbage\n' > "$TASK_TMP/worktree-invalid/repotree/.git"
(
    cd "$TASK_TMP/worktree-invalid"
    "$TASK_TMP/gg" --sort path --files repotree > "$TASK_TMP/actual"
)
printf 'repotree/ignored\nrepotree/not-ignored\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'gitdir: garbage\n' > "$TASK_TMP/worktree-invalid/repotree/.git"
(
    cd "$TASK_TMP/worktree-invalid"
    "$TASK_TMP/gg" --sort path --files repotree > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --no-ignore-vcs ignore-exclude > "$TASK_TMP/actual"
)
printf 'ignore-exclude/bar\nignore-exclude/foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_no_ignore_vcs: --ignore-vcs restores VCS rules.
(
    cd "$TASK_TMP"
    run_isolated_rg --sort path --files --no-ignore-vcs --ignore-vcs ignore-exclude > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --no-ignore-vcs --ignore-vcs ignore-exclude > "$TASK_TMP/actual"
)
printf 'ignore-exclude/bar\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --no-ignore-exclude --ignore-exclude ignore-exclude > "$TASK_TMP/actual"
)
printf 'ignore-exclude/bar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --no-ignore ignore-exclude > "$TASK_TMP/actual"
)
printf 'ignore-exclude/bar\nignore-exclude/foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

set +e
(
    cd "$TASK_TMP/ignore-recursive"
    "$TASK_TMP/gg" -l quux > "$TASK_TMP/actual"
)
status=$?
set -e
[[ "$status" -ne 0 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected recursive ignore to exclude the nested file from repo root, got status %s\n' "$status" >&2
    exit 1
}
set +e
(
    cd "$TASK_TMP/ignore-recursive/foo"
    "$TASK_TMP/gg" -l quux > "$TASK_TMP/actual"
)
status=$?
set -e
[[ "$status" -ne 0 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected ancestor recursive ignore to exclude the nested file, got status %s\n' "$status" >&2
    cat "$TASK_TMP/actual" >&2
    exit 1
}

(
    cd "$JJ_TMP"
    printf 'git-repo/bar\ngit-repo/baz\n' > "$TASK_TMP/expected-known"
    rg --sort path --files git-repo > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files git-repo > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

    printf 'jj-repo/bar\njj-repo/baz\n' > "$TASK_TMP/expected-known"
    rg --sort path --files jj-repo > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files jj-repo > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

    printf 'no-git/bar\nno-git/baz\nno-git/foo\n' > "$TASK_TMP/expected-known"
    rg --sort path --files no-git > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files no-git > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

    printf 'no-git/bar\nno-git/baz\n' > "$TASK_TMP/expected-known"
    rg --no-require-git --sort path --files no-git > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --no-require-git --sort path --files no-git > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

    rg --sort path --files no-git > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --no-require-git --require-git --sort path --files no-git > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$JJ_TMP"
    printf 'exclude-lowest/bar\nexclude-lowest/foo\n' > "$TASK_TMP/expected-known"
    rg --sort path --files exclude-lowest > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files exclude-lowest > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

(
    cd "$JJ_TMP"
    printf 'stops-at-git/foo/hidden\n' > "$TASK_TMP/expected-known"
    rg --sort path --files stops-at-git > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files stops-at-git > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

(
    cd "$TASK_TMP"
    printf '%s\n' "$JJ_TMP/absolute-parent/foo/other" > "$TASK_TMP/expected-known"
    rg --sort path --files "$JJ_TMP/absolute-parent/foo" > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files "$JJ_TMP/absolute-parent/foo" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

    printf '%s\n' "$JJ_TMP/absolute-parent/foo/bar" "$JJ_TMP/absolute-parent/foo/other" > "$TASK_TMP/expected-known"
    rg --no-ignore-parent --sort path --files "$JJ_TMP/absolute-parent/foo" > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --no-ignore-parent --sort path --files "$JJ_TMP/absolute-parent/foo" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

(
    cd "$TASK_TMP"
    printf '%s\n' "$JJ_TMP/absolute-parent-no-rules/a/b/other" > "$TASK_TMP/expected-known"
    run_isolated_rg --sort path --files "$JJ_TMP/absolute-parent-no-rules/a/b" > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files "$JJ_TMP/absolute-parent-no-rules/a/b" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

for variant in ignore gitignore exclude custom; do
    (
        cd "$JJ_TMP/absolute-parent-empty-$variant"
        printf '%s\n' 'a/b/c/d/allowed' 'a/b/c/d/other' > "$TASK_TMP/expected-known"
        options=()
        if [[ "$variant" == custom ]]; then
            options=(--ignore-file .customignore)
        fi
        run_isolated_rg "${options[@]}" --sort path --files a/b/c/d > "$TASK_TMP/expected"
        run_isolated_gg "${options[@]}" --sort path --files a/b/c/d > "$TASK_TMP/actual"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
    )
done

for fixture in ignore-error-one ignore-error-both ignore-error-partial ignore-error-partial-override; do
    (
        cd "$TASK_TMP/$fixture"
        case "$fixture" in
            ignore-error-one|ignore-error-both|ignore-error-partial-override)
                printf 'bar\nbaz\nfoo\n' > "$TASK_TMP/expected-known"
                ;;
            ignore-error-partial)
                printf 'baz\nfoo\n' > "$TASK_TMP/expected-known"
                ;;
        esac
        case "$fixture" in
            ignore-error-one|ignore-error-partial|ignore-error-partial-override) expected_warnings=1 ;;
            ignore-error-both) expected_warnings=2 ;;
        esac
        run_isolated_rg --sort path --files > "$TASK_TMP/expected" 2> "$TASK_TMP/expected-warnings"
        run_isolated_gg --sort path --files > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-warnings"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
        count_ignore_parse_warnings "$TASK_TMP/expected-warnings" "$TASK_TMP/expected-warning-count"
        count_ignore_parse_warnings "$TASK_TMP/actual-warnings" "$TASK_TMP/actual-warning-count"
        printf '%s\n' "$expected_warnings" > "$TASK_TMP/expected-count"
        diff -u "$TASK_TMP/expected-count" "$TASK_TMP/expected-warning-count"
        diff -u "$TASK_TMP/expected-count" "$TASK_TMP/actual-warning-count"
        sed 's/^rg: //' "$TASK_TMP/expected-warnings" > "$TASK_TMP/expected-warnings-normalized"
        sed 's/^grip\/gg: //' "$TASK_TMP/actual-warnings" > "$TASK_TMP/actual-warnings-normalized"
        diff -u "$TASK_TMP/expected-warnings-normalized" "$TASK_TMP/actual-warnings-normalized"
    )
done

# Ported from flags::defs::test_no_ignore_messages: suppress ignore warnings and restore them.
(
    cd "$TASK_TMP/ignore-error-one"
    run_isolated_rg --no-ignore-messages --sort path --files \
        > "$TASK_TMP/expected" 2> "$TASK_TMP/expected-warnings"
    run_isolated_gg --no-ignore-messages --sort path --files \
        > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-warnings"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/expected-warnings" && ! -s "$TASK_TMP/actual-warnings" ]] || {
    printf 'expected --no-ignore-messages to suppress ignore parse warnings\n' >&2
    exit 1
}
(
    cd "$TASK_TMP/ignore-error-one"
    run_isolated_rg --no-ignore-messages --ignore-messages --sort path --files \
        > "$TASK_TMP/expected" 2> "$TASK_TMP/expected-warnings"
    run_isolated_gg --no-ignore-messages --ignore-messages --sort path --files \
        > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-warnings"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
count_ignore_parse_warnings "$TASK_TMP/expected-warnings" "$TASK_TMP/expected-warning-count"
count_ignore_parse_warnings "$TASK_TMP/actual-warnings" "$TASK_TMP/actual-warning-count"
printf '1\n' > "$TASK_TMP/expected-count"
diff -u "$TASK_TMP/expected-count" "$TASK_TMP/expected-warning-count"
diff -u "$TASK_TMP/expected-count" "$TASK_TMP/actual-warning-count"

(
    cd "$TASK_TMP/ignore-empty"
    if run_isolated_rg --sort path --files > "$TASK_TMP/ignore-empty-expected" 2> "$TASK_TMP/ignore-empty-expected-errors"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --sort path --files > "$TASK_TMP/ignore-empty-actual" 2> "$TASK_TMP/ignore-empty-actual-errors"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$gg_status" -eq "$rg_status" ]] || {
        printf 'empty search root exit status differs: rg=%s gg=%s\n' "$rg_status" "$gg_status" >&2
        exit 1
    }
    [[ ! -s "$TASK_TMP/ignore-empty-expected" && ! -s "$TASK_TMP/ignore-empty-actual" ]] || {
        printf 'empty search root unexpectedly listed files\n' >&2
        exit 1
    }
    [[ ! -s "$TASK_TMP/ignore-empty-expected-errors" && ! -s "$TASK_TMP/ignore-empty-actual-errors" ]] || {
        printf 'empty search root unexpectedly emitted diagnostics\n' >&2
        exit 1
    }
)

(
    cd "$TASK_TMP"
    printf '%s\n' "$JJ_TMP/absolute-parent-anchored/src/keep.txt" \
        "$JJ_TMP/absolute-parent-anchored/src/llvm/keep.txt" > "$TASK_TMP/expected-known"
    rg --sort path --files "$JJ_TMP/absolute-parent-anchored/src" > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files "$JJ_TMP/absolute-parent-anchored/src" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

(
    cd "$JJ_TMP"
    printf '%s\n' 'ignore-multi-root/src/build/keep.txt' 'ignore-multi-root/src/valid' \
        'ignore-multi-root/tests/valid' > "$TASK_TMP/expected-known"
    LC_ALL=C sort "$TASK_TMP/expected-known" > "$TASK_TMP/expected-known.sorted"
    for order in src-tests tests-src; do
        if [[ "$order" == src-tests ]]; then
            roots=(ignore-multi-root/src ignore-multi-root/tests)
        else
            roots=(ignore-multi-root/tests ignore-multi-root/src)
        fi
        rg --sort path --files "${roots[@]}" > "$TASK_TMP/expected"
        "$TASK_TMP/gg" --sort path --files "${roots[@]}" > "$TASK_TMP/actual"
        LC_ALL=C sort "$TASK_TMP/expected" > "$TASK_TMP/expected.sorted"
        LC_ALL=C sort "$TASK_TMP/actual" > "$TASK_TMP/actual.sorted"
        diff -u "$TASK_TMP/expected-known.sorted" "$TASK_TMP/expected.sorted"
        diff -u "$TASK_TMP/expected-known.sorted" "$TASK_TMP/actual.sorted"
    done
)

(
    cd "$JJ_TMP"
    printf '%s\n' 'ignore-multi-root/alpha/a.txt' > "$TASK_TMP/expected-known"
    LC_ALL=C sort "$TASK_TMP/expected-known" > "$TASK_TMP/expected-known.sorted"
    for order in alpha-beta beta-alpha; do
        if [[ "$order" == alpha-beta ]]; then
            roots=(ignore-multi-root/alpha ignore-multi-root/beta)
        else
            roots=(ignore-multi-root/beta ignore-multi-root/alpha)
        fi
        rg --sort path --files "${roots[@]}" > "$TASK_TMP/expected"
        "$TASK_TMP/gg" --sort path --files "${roots[@]}" > "$TASK_TMP/actual"
        LC_ALL=C sort "$TASK_TMP/expected" > "$TASK_TMP/expected.sorted"
        LC_ALL=C sort "$TASK_TMP/actual" > "$TASK_TMP/actual.sorted"
        diff -u "$TASK_TMP/expected-known.sorted" "$TASK_TMP/expected.sorted"
        diff -u "$TASK_TMP/expected-known.sorted" "$TASK_TMP/actual.sorted"
    done
)

(
    cd "$TASK_TMP"
    for order in src-tests tests-src; do
        if [[ "$order" == src-tests ]]; then
            roots=("$JJ_TMP/ignore-multi-root/src" "$JJ_TMP/ignore-multi-root/tests")
        else
            roots=("$JJ_TMP/ignore-multi-root/tests" "$JJ_TMP/ignore-multi-root/src")
        fi
        printf '%s\n' "$JJ_TMP/ignore-multi-root/src/build/keep.txt" \
            "$JJ_TMP/ignore-multi-root/src/valid" "$JJ_TMP/ignore-multi-root/tests/valid" \
            > "$TASK_TMP/expected-known"
        LC_ALL=C sort "$TASK_TMP/expected-known" > "$TASK_TMP/expected-known.sorted"
        rg --sort path --files "${roots[@]}" > "$TASK_TMP/expected"
        "$TASK_TMP/gg" --sort path --files "${roots[@]}" > "$TASK_TMP/actual"
        LC_ALL=C sort "$TASK_TMP/expected" > "$TASK_TMP/expected.sorted"
        LC_ALL=C sort "$TASK_TMP/actual" > "$TASK_TMP/actual.sorted"
        diff -u "$TASK_TMP/expected-known.sorted" "$TASK_TMP/expected.sorted"
        diff -u "$TASK_TMP/expected-known.sorted" "$TASK_TMP/actual.sorted"
    done
)

(
    cd "$TASK_TMP"
    rg --sort path --files ignore-bom > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files ignore-bom > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    rg --sort path --files ignore-path-parent-matrix > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files ignore-path-parent-matrix > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_ignore_file: repeated files preserve their order and precedence.
for fixture in custom-ignore custom-ignore-over-ignore custom-ignore-precedence; do
    (
        cd "$TASK_TMP/$fixture"
        case "$fixture" in
            custom-ignore)
                printf 'bar\nbaz\n' > "$TASK_TMP/expected-known"
                options=(--ignore-file .customignore)
                ;;
            custom-ignore-over-ignore)
                printf 'bar\nfoo\n' > "$TASK_TMP/expected-known"
                options=()
                ;;
            custom-ignore-precedence)
                printf 'bar\nfoo\n' > "$TASK_TMP/expected-known"
                options=(--ignore-file .customignore1 --ignore-file .customignore2)
                ;;
        esac
        run_isolated_rg "${options[@]}" --sort path --files > "$TASK_TMP/expected"
        run_isolated_gg "${options[@]}" --sort path --files > "$TASK_TMP/actual"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
    )
done

# Ported from ignore::walk::tests::no_ignores; the CLI exposes discovered files,
# not the directory-entry stream returned by WalkBuilder.
(
    cd "$TASK_TMP/walk-no-ignores"
    printf 'a/b/foo\nx/y/foo\n' > "$TASK_TMP/expected-known"
    run_isolated_rg --sort path --files > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

# Ported from the ignore crate's Walk, WalkBuilder, and IncrementalIgnore docs.
(
    cd "$TASK_TMP/rustdoc-walk-default"
    printf 'visible.txt\n' > "$TASK_TMP/rustdoc-walk-default-expected"
    expect_upstream_walk_result rustdoc-walk-default 0 --sort path --files
    diff -u "$TASK_TMP/rustdoc-walk-default-expected" \
        "$TASK_TMP/rustdoc-walk-default-rg"
    diff -u "$TASK_TMP/rustdoc-walk-default-expected" \
        "$TASK_TMP/rustdoc-walk-default-gg"
)
(
    cd "$TASK_TMP/rustdoc-walk-hidden"
    printf '.hidden.txt\nvisible.txt\n' > "$TASK_TMP/rustdoc-walk-hidden-expected"
    expect_upstream_walk_result rustdoc-walk-hidden 0 --hidden --sort path --files
    diff -u "$TASK_TMP/rustdoc-walk-hidden-expected" \
        "$TASK_TMP/rustdoc-walk-hidden-rg"
    diff -u "$TASK_TMP/rustdoc-walk-hidden-expected" \
        "$TASK_TMP/rustdoc-walk-hidden-gg"
)
(
    cd "$TASK_TMP/rustdoc-incremental-ignore"
    printf 'src/main.rs\n' > "$TASK_TMP/rustdoc-incremental-ignore-expected"
    expect_upstream_walk_result rustdoc-incremental-ignore 0 --sort path --files
    diff -u "$TASK_TMP/rustdoc-incremental-ignore-expected" \
        "$TASK_TMP/rustdoc-incremental-ignore-rg"
    diff -u "$TASK_TMP/rustdoc-incremental-ignore-expected" \
        "$TASK_TMP/rustdoc-incremental-ignore-gg"
)

# Ported from incremental::tests::dot_dash_root_is_not_stdin.
(
    cd "$TASK_TMP/walk-dot-dash-root"
    printf './-/file\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-dot-dash-root-is-not-stdin 0 \
        --sort path --files ./-
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-dot-dash-root-is-not-stdin-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-dot-dash-root-is-not-stdin-gg"
)

# Ported from incremental::tests::glob_overrides_are_applied.
(
    cd "$TASK_TMP/walk-incremental-glob-overrides"
    printf 'keep.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-glob-overrides 0 \
        --sort path --files --glob keep.rs --glob '!drop.rs'
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-glob-overrides-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-glob-overrides-gg"
    # The final matching rule can restore a file or exclude it again.
    expect_upstream_walk_result glob-last-include 0 \
        --sort path --files -g '*.rs' -g '!*.rs' -g 'keep.rs'
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/glob-last-include-gg"
    expect_upstream_walk_result glob-last-exclude 1 \
        --sort path --files -g '*.rs' -g 'keep.rs' -g '!*.rs'
)

# Ported from incremental::tests::glob_overrides_apply_to_ancestors.
(
    cd "$TASK_TMP/walk-incremental-glob-overrides-ancestor"
    : > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-glob-overrides-ancestor 1 \
        --sort path --files --glob '!blocked/'
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-glob-overrides-ancestor-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-glob-overrides-ancestor-gg"
)

# Ported from incremental::tests::file_types_are_applied.
(
    cd "$TASK_TMP/walk-incremental-file-types"
    printf 'src/lib.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-file-types 0 \
        --sort path --files --type-add 'rust:*.rs' --type rust
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-file-types-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-file-types-gg"
)

# Ported from incremental::tests::nested_parent_gitignores.
(
    cd "$TASK_TMP/walk-incremental-nested-parent-gitignores/project/work"
    printf 'src/keep.tmp\nsrc/ok.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-nested-parent-gitignores 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-nested-parent-gitignores-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-nested-parent-gitignores-gg"
)

# Ported from incremental::tests::parent_ignore_and_custom_ignore.
(
    cd "$TASK_TMP/walk-incremental-parent-custom-ignore/project/work"
    printf 'src/keep.cache\nsrc/keep.svg\nsrc/ok.rs\n' \
        > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-parent-custom-ignore 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-parent-custom-ignore-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-parent-custom-ignore-gg"
)

# Ported from incremental::tests::parent_loading_can_be_disabled.
(
    cd "$TASK_TMP/walk-incremental-parent-loading/work"
    printf 'parent-rule\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-no-parent-ignore 0 \
        --sort path --files --no-ignore-parent
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-no-parent-ignore-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-no-parent-ignore-gg"

    : > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-parent-ignore-default 1 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-parent-ignore-default-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-parent-ignore-default-gg"
)

# Ported from incremental::tests::partial_errors_keep_valid_rules.
(
    cd "$JJ_TMP/walk-incremental-partial-errors/work"
    printf 'keep.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-partial-ignore-errors 2 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-partial-ignore-errors-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-partial-ignore-errors-gg"

    expect_upstream_walk_result upstream-incremental-partial-ignore-errors-quiet 2 \
        --no-messages --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-partial-ignore-errors-quiet-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-partial-ignore-errors-quiet-gg"
)

# Ported from incremental::tests::respects_git_repository_boundaries.
(
    cd "$TASK_TMP/walk-incremental-repository-boundaries/repo/src"
    printf 'ok.rs\noutside-rule\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-repository-boundaries 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-repository-boundaries-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-repository-boundaries-gg"

    printf 'ok.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-no-require-git 0 \
        --sort path --files --no-require-git
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-no-require-git-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-no-require-git-gg"
)

# Ported from incremental::tests::empty_directories_preserve_repository_boundaries.
(
    cd "$TASK_TMP/walk-incremental-empty-repository-boundaries"
    printf 'a/b/c/allowed\na/b/c/git-blocked\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-empty-repository-boundaries 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-empty-repository-boundaries-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-empty-repository-boundaries-gg"

    printf 'git-blocked\n' \
        > "$TASK_TMP/walk-incremental-empty-repository-boundaries/a/b/c/.ignore"
    printf 'a/b/c/allowed\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-empty-repository-boundaries-rebuilt 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-empty-repository-boundaries-rebuilt-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-empty-repository-boundaries-rebuilt-gg"
)

# Ported from incremental::tests::symlink_path_stays_under_lexical_root.
(
    cd "$TASK_TMP/walk-incremental-symlink-lexical-root/root"
    printf 'keep\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-symlink-lexical-root 0 \
        -L --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-symlink-lexical-root-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-symlink-lexical-root-gg"
)

# Ported from incremental::tests::multiple_roots_keep_their_own_context.
(
    cd "$TASK_TMP/walk-incremental-multiple-roots"
    printf 'a/keep.log\nb/keep.tmp\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-multiple-roots 0 \
        --sort path --files a b
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-multiple-roots-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-multiple-roots-gg"
)

# Ported from ignore::incremental::tests::anchored_child_rule_uses_child_root.
(
    cd "$TASK_TMP/walk-anchored-child-rule"
    printf 'a/b/foo\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-walk-anchored-child-rule 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-walk-anchored-child-rule-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-walk-anchored-child-rule-gg"
)

# Observable file selections from incremental cache tests. Their cached object
# and stale-snapshot assertions remain internal to the Rust matcher API.
for fixture in walk-cache-allowed walk-cache-ignored walk-cache-directory; do
    (
        cd "$TASK_TMP/$fixture"
        case "$fixture" in
            walk-cache-allowed) printf 'a/b/allowed\n' > "$TASK_TMP/expected-known" ;;
            walk-cache-ignored) printf 'open/allowed\n' > "$TASK_TMP/expected-known" ;;
            walk-cache-directory) printf 'a/b/keep\n' > "$TASK_TMP/expected-known" ;;
        esac
        expect_upstream_walk_result "upstream-$fixture" 0 --sort path --files
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-$fixture-rg"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-$fixture-gg"
    )
done

# Ported from incremental::tests::hidden_files_and_directories.
(
    cd "$TASK_TMP/walk-incremental-hidden"
    printf 'visible-dir/file\nvisible-file\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-hidden-default 0 \
        --sort path --files --glob '!**/.gitignore'
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-default-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-default-gg"

    printf '.hidden-dir/file\n.hidden-file\nvisible-dir/file\nvisible-file\n' \
        > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-hidden-enabled 0 \
        --hidden --sort path --files --glob '!**/.gitignore'
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-enabled-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-enabled-gg"
)

# Ported from incremental::tests::directly_ignored_directory_is_not_descended
# and ignored_ancestor_wins.
(
    cd "$TASK_TMP/walk-incremental-ignored-ancestor"
    printf 'open/keep.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-ignored-ancestor 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-ignored-ancestor-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-ignored-ancestor-gg"
)

# Ported from incremental::tests::descendants_of_hidden_directories_are_ignored.
(
    cd "$TASK_TMP/walk-incremental-hidden-descendants"
    printf 'visible/normal\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-hidden-descendants 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-descendants-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-descendants-gg"
)

# Ported from incremental::tests::gitignore_whitelist_overrides_hidden_filter.
(
    cd "$TASK_TMP/walk-incremental-hidden-whitelist"
    printf '.hidden-dir/file\n.hidden-file\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-hidden-whitelist 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-whitelist-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-whitelist-gg"
)

# Ported from incremental::tests::whitelisted_hidden_directory_allows_descendants.
(
    cd "$TASK_TMP/walk-incremental-hidden-whitelist-descendants"
    printf '.hidden/file\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-hidden-whitelist-descendants 0 \
        --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-whitelist-descendants-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-hidden-whitelist-descendants-gg"
)

# Ported from ignore::walk::tests::filter using the equivalent CLI glob.
(
    cd "$TASK_TMP/walk-filter"
    printf 'x/y/foo\n' > "$TASK_TMP/expected-known"
    run_isolated_rg --sort path --files --glob '!a/**' > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --glob '!a/**' > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

# Ported from ignore::walk::tests::from_iter; the CLI accepts the same root list.
(
    cd "$TASK_TMP/walk-from-iter"
    printf 'a/b/foo\nd/e/f/foo\nx/y/foo\n' > "$TASK_TMP/expected-known"
    run_isolated_rg --sort path --files a d x > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files a d x > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

# Ported from ignore::walk::tests::{explicit_ignore, explicit_ignore_exclusive_use}.
(
    cd "$TASK_TMP/walk-explicit-ignore"
    printf 'a/bar\nbar\n' > "$TASK_TMP/expected-known"
    run_isolated_rg --sort path --files --ignore-file .not-an-ignore > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --ignore-file .not-an-ignore > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

    printf '.not-an-ignore\na/bar\nbar\n' > "$TASK_TMP/expected-known"
    run_isolated_rg --sort path --files --hidden \
        --ignore-file .not-an-ignore > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --hidden \
        --ignore-file .not-an-ignore > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)

# Ported from flags::defs::test_no_ignore_files: disable ignore files, then restore them.
(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --ignore-file explicit-ignore/.myignore explicit-ignore > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
explicit-ignore/foo.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Explicit --ignore-file rules remain active under aggregate --no-ignore.
(
    cd "$TASK_TMP"
    run_isolated_rg --sort path --files --no-ignore \
        --ignore-file explicit-ignore/.myignore explicit-ignore > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --no-ignore \
        --ignore-file explicit-ignore/.myignore explicit-ignore > "$TASK_TMP/actual"
)
printf 'explicit-ignore/foo.txt\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --ignore-file explicit-ignore/.myignore --no-ignore-files explicit-ignore > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
explicit-ignore/bar.txt
explicit-ignore/foo.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --no-ignore-files --ignore-files --ignore-file explicit-ignore/.myignore explicit-ignore > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
explicit-ignore/foo.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/ignore-file-cwd/a/b/c"
    set +e
    "$TASK_TMP/gg" --files --ignore-file "$TASK_TMP/ignore-file-cwd/.test.gitignore" "$TASK_TMP/ignore-file-cwd" > "$TASK_TMP/actual"
    status=$?
    set -e
    [[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected cwd-relative explicit ignore to exclude the absolute-root haystack, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
)

(
    cd "$TASK_TMP"
    rg --sort path --files sort-path-prefix > "$TASK_TMP/expected"
    printf 'sort-path-prefix/escaped/child\nsort-path-prefix/escaped-after\n' > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files sort-path-prefix > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    rg --sortr path --files sort-path-prefix > "$TASK_TMP/expected"
    printf 'sort-path-prefix/escaped-after\nsort-path-prefix/escaped/child\n' > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sortr path --files sort-path-prefix > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

python3 "$ROOT/scripts/test_upstream_gitignore_cases.py" \
    --binary "$TASK_TMP/gg" \
    --cases "$ROOT/tests/data/upstream_gitignore_cases.json" \
    --scratch "$TASK_TMP/upstream-gitignore-cases"

(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --binary foo binary-report > "$TASK_TMP/actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
binary-report/hay: binary file matches (found "\0" byte around offset 3)
EOF
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP"
    expect_upstream_walk_result binary-auto-after-binary 1 \
        --binary --no-binary foo binary-report
    [[ ! -s "$TASK_TMP/binary-auto-after-binary-gg" ]]
    expect_upstream_walk_result binary-after-auto 0 \
        --no-binary --binary foo binary-report
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-after-auto-gg"
    expect_upstream_walk_result text-after-binary 0 \
        --binary -a foo binary-report
    printf 'binary-report/hay:foo\000bar\nbinary-report/hay:foo\000baz\n' \
        > "$TASK_TMP/expected-text"
    diff -a -u "$TASK_TMP/expected-text" "$TASK_TMP/text-after-binary-gg"
    expect_upstream_walk_result binary-after-text 0 \
        -a --binary foo binary-report
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-after-text-gg"
    expect_upstream_walk_result auto-after-text 1 \
        -a --no-binary foo binary-report
    [[ ! -s "$TASK_TMP/auto-after-text-gg" ]]
)
(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" -uuu foo binary-report > "$TASK_TMP/actual"
)
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-mmap -n match binary-late.txt > "$TASK_TMP/actual"
printf '1:match before\nbinary file matches (found "\\0" byte around offset 72013)\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

run_isolated_rg --mmap -n match "$TASK_TMP/data/binary-mmap-late.txt" > "$TASK_TMP/binary-mmap-rg"
run_isolated_gg --mmap -n match "$TASK_TMP/data/binary-mmap-late.txt" > "$TASK_TMP/binary-mmap-gg"
printf '1:match before\n9003:match after\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-mmap-rg"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-mmap-gg"

run_isolated_rg --mmap -n --binary match "$TASK_TMP/data/binary-mmap-late.txt" > "$TASK_TMP/binary-flag-mmap-rg"
run_isolated_gg --mmap -n --binary match "$TASK_TMP/data/binary-mmap-late.txt" > "$TASK_TMP/binary-flag-mmap-gg"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-flag-mmap-rg"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-flag-mmap-gg"

(
    cd "$TASK_TMP/binary-mmap-late"
    run_isolated_rg --mmap -n match -g hay > "$TASK_TMP/binary-mmap-implicit-rg"
    run_isolated_gg --mmap -n match -g hay > "$TASK_TMP/binary-mmap-implicit-gg"
)
printf 'hay:1:match before\nhay:9003:match after\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-mmap-implicit-rg"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/binary-mmap-implicit-gg"

"$TASK_TMP/gg" --mmap -n abcdef binary-mmap-near-nul.txt > "$TASK_TMP/actual"
printf 'binary file matches (found "\\0" byte around offset 13)\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf '1:match before\nbinary file matches (found "\\0" byte around offset 72013)\n' > "$TASK_TMP/expected"
cat binary-late.txt | "$TASK_TMP/gg" --no-mmap -n match > "$TASK_TMP/actual"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
(
    cd "$TASK_TMP/binary-late"
    "$TASK_TMP/gg" --no-mmap -n match -g hay > "$TASK_TMP/actual"
    printf 'hay:1:match before\nhay: WARNING: stopped searching binary file after match (found "\\0" byte around offset 72013)\n' > "$TASK_TMP/expected"
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    set +e
    "$TASK_TMP/gg" --no-mmap -c match -g hay > "$TASK_TMP/actual"
    status=$?
    set -e
    [[ "$status" -eq 1 ]] || { printf 'expected implicit binary count to be filtered (exit 1), got %s\n' "$status" >&2; exit 1; }
    [[ ! -s "$TASK_TMP/actual" ]] || { printf 'expected implicit binary count output to be suppressed\n' >&2; exit 1; }
)

"$TASK_TMP/gg" Sherlock max-bytes.txt --max-bytes=64 > "$TASK_TMP/actual"
printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" Sherlock max-bytes.txt --max-bytes 64 > "$TASK_TMP/actual"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -F Sherlock max-bytes.txt --max-bytes=63 --max-bytes 64 > "$TASK_TMP/actual"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
"$TASK_TMP/gg" -F Sherlock max-bytes.txt --max-bytes=63 > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected --max-bytes=63 to stop before the match, got %s\n' "$status" >&2; exit 1; }
[[ ! -s "$TASK_TMP/actual" ]] || { printf 'expected no match output past the byte limit\n' >&2; exit 1; }
set +e
"$TASK_TMP/gg" -F Sherlock max-bytes.txt --max-bytes=0 > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected --max-bytes=0 to search no input, got %s\n' "$status" >&2; exit 1; }
[[ ! -s "$TASK_TMP/actual" ]] || { printf 'expected --max-bytes=0 to print no matches\n' >&2; exit 1; }
printf 'Sherlock\nextra data that should be ignored\n' | "$TASK_TMP/gg" --max-bytes=16 Sherlock - > "$TASK_TMP/actual"
printf 'Sherlock\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --max-bytes=64 Sherlock max-bytes-binary.txt > /dev/null

"$TASK_TMP/gg" --column 'Sherlock|Watson' columns.txt > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
1:5:abc Sherlock and Watson Sherlock
2:7:plain Watson
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

expect_printer_output printer-line-number \
    $'1:For the Doctor Watsons of this world, as opposed to the Sherlock\n5:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --line-number Watson
expect_printer_output printer-line-number-multiline \
    $'1:For the Doctor Watsons of this world, as opposed to the Sherlock\n2:Holmeses, success in the province of detective work must always\n3:be, to a very large extent, the result of luck. Sherlock Holmes\n4:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --line-number --multiline '(?s)Watson.+Watson'
expect_printer_output printer-column-number \
    $'16:For the Doctor Watsons of this world, as opposed to the Sherlock\n12:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --column --no-line-number Watson
expect_printer_output printer-column-number-multiline \
    $'16:For the Doctor Watsons of this world, as opposed to the Sherlock\n16:Holmeses, success in the province of detective work must always\n16:be, to a very large extent, the result of luck. Sherlock Holmes\n16:can extract a clew from a wisp of straw or a flake of cigar ash;\n16:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --column --no-line-number --multiline '(?s)Watson.+Watson'
expect_printer_output printer-byte-offset \
    $'0:For the Doctor Watsons of this world, as opposed to the Sherlock\n258:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --byte-offset --no-line-number Watson
expect_printer_output printer-byte-offset-multiline \
    $'0:For the Doctor Watsons of this world, as opposed to the Sherlock\n65:Holmeses, success in the province of detective work must always\n129:be, to a very large extent, the result of luck. Sherlock Holmes\n193:can extract a clew from a wisp of straw or a flake of cigar ash;\n258:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --byte-offset --no-line-number --multiline '(?s)Watson.+Watson'
expect_printer_output printer-reports-match \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nbe, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --no-line-number 'Sherlock|opposed'
for printer_runner in run_isolated_rg run_isolated_gg; do
    if "$printer_runner" --no-heading --no-filename --no-line-number \
        zzzzz "$TASK_TMP/printer-sherlock.txt" \
        > "$TASK_TMP/printer-reports-no-match-$printer_runner-output"; then
        printer_status=0
    else
        printer_status=$?
    fi
    [[ "$printer_status" -eq 1 && ! -s "$TASK_TMP/printer-reports-no-match-$printer_runner-output" ]] || {
        printf 'expected %s no-match search to exit 1 without output, got status %s\n' \
            "$printer_runner" "$printer_status" >&2
        exit 1
    }
done
expect_printer_output printer-context-break \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n--abc--\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' \
    --before-context=1 --after-context=1 --context-separator=--abc-- Watson
expect_printer_output printer-context-line-numbered \
    $'1:For the Doctor Watsons of this world, as opposed to the Sherlock\n2-Holmeses, success in the province of detective work must always\n--\n4-can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n6-and exhibited clearly, with a label attached.\n' \
    --line-number --before-context=1 --after-context=1 Watson
expect_printer_path_output printer-separator-field \
    $'sherlock!!For the Doctor Watsons of this world, as opposed to the Sherlock\nsherlock^^Holmeses, success in the province of detective work must always\n--\nsherlock^^can extract a clew from a wisp of straw or a flake of cigar ash;\nsherlock!!but Doctor Watson has to have it taken out for him and dusted,\nsherlock^^and exhibited clearly, with a label attached.\n' \
    --with-filename --no-line-number --before-context=1 --after-context=1 \
    --field-match-separator '!!' --field-context-separator '^^' Watson
expect_printer_output printer-separator-field-number-column \
    $'1!!16!!For the Doctor Watsons of this world, as opposed to the Sherlock\n5!!12!!but Doctor Watson has to have it taken out for him and dusted,\n' \
    --line-number --column --field-match-separator '!!' Watson
expect_printer_path_output printer-heading \
    $'sherlock\nFor the Doctor Watsons of this world, as opposed to the Sherlock\nbut Doctor Watson has to have it taken out for him and dusted,\n' \
    --with-filename --heading --no-line-number Watson
expect_printer_path_output printer-no-heading \
    $'sherlock:For the Doctor Watsons of this world, as opposed to the Sherlock\nsherlock:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --with-filename --no-heading --no-line-number Watson
for pretty_option in --pretty -p; do
    run_isolated_rg "$pretty_option" --sort path Sherlock "$TASK_TMP/data/heading" > "$TASK_TMP/pretty-rg"
    run_isolated_gg "$pretty_option" --sort path Sherlock "$TASK_TMP/data/heading" > "$TASK_TMP/pretty-gg"
    sed -E 's/\x1B\[[0-9;]*[mGK]//g' "$TASK_TMP/pretty-rg" > "$TASK_TMP/pretty-rg-visible"
    sed -E 's/\x1B\[[0-9;]*[mGK]//g' "$TASK_TMP/pretty-gg" > "$TASK_TMP/pretty-gg-visible"
    diff -u "$TASK_TMP/pretty-rg-visible" "$TASK_TMP/pretty-gg-visible"
    rg -q $'\033' "$TASK_TMP/pretty-gg" || {
        printf 'expected %s to force ANSI color output\n' "$pretty_option" >&2
        exit 1
    }
done
run_isolated_rg --pretty --no-heading -N --color=never --sort path Sherlock \
    "$TASK_TMP/data/heading" > "$TASK_TMP/pretty-override-rg"
run_isolated_gg --pretty --no-heading -N --color=never --sort path Sherlock \
    "$TASK_TMP/data/heading" > "$TASK_TMP/pretty-override-gg"
diff -u "$TASK_TMP/pretty-override-rg" "$TASK_TMP/pretty-override-gg"
expect_printer_two_context_search_output printer-context-break-multiple-no-heading \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n--abc--\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n--xyz--\nFor the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n--abc--\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' \
    --no-heading
expect_printer_two_context_search_output printer-context-break-multiple-heading \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n--abc--\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n--xyz--\nFor the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n--abc--\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' \
    --heading
expect_printer_two_path_search_output printer-heading-multiple \
    $'sherlock\nFor the Doctor Watsons of this world, as opposed to the Sherlock\nbut Doctor Watson has to have it taken out for him and dusted,\nsherlock\nFor the Doctor Watsons of this world, as opposed to the Sherlock\nbe, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --heading
expect_printer_two_path_search_output printer-no-heading-multiple \
    $'sherlock:For the Doctor Watsons of this world, as opposed to the Sherlock\nsherlock:but Doctor Watson has to have it taken out for him and dusted,\nsherlock:For the Doctor Watsons of this world, as opposed to the Sherlock\nsherlock:be, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --no-heading
expect_printer_output printer-invert \
    $'2:Holmeses, success in the province of detective work must always\n4:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n6:and exhibited clearly, with a label attached.\n' \
    --line-number --invert-match Sherlock
expect_printer_output printer-invert-multiline \
    $'2:Holmeses, success in the province of detective work must always\n4:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n6:and exhibited clearly, with a label attached.\n' \
    --multiline --line-number --invert-match '(?s:.{0})Sherlock'
expect_printer_output printer-invert-context \
    $'1-For the Doctor Watsons of this world, as opposed to the Sherlock\n2:Holmeses, success in the province of detective work must always\n3-be, to a very large extent, the result of luck. Sherlock Holmes\n4:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n6:and exhibited clearly, with a label attached.\n' \
    --line-number --invert-match --before-context=1 --after-context=1 Sherlock
expect_printer_output printer-invert-context-multiline \
    $'1-For the Doctor Watsons of this world, as opposed to the Sherlock\n2:Holmeses, success in the province of detective work must always\n3-be, to a very large extent, the result of luck. Sherlock Holmes\n4:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n6:and exhibited clearly, with a label attached.\n' \
    --multiline --line-number --invert-match --before-context=1 --after-context=1 '(?s:.{0})Sherlock'
expect_printer_output printer-invert-context-multiline-max-count \
    $'1-For the Doctor Watsons of this world, as opposed to the Sherlock\n2:Holmeses, success in the province of detective work must always\n3-be, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --multiline --line-number --invert-match --before-context=1 --after-context=1 --max-count=1 '(?s:.{0})Sherlock'
expect_printer_output printer-invert-context-only-matching \
    $'1-Sherlock\n2:Holmeses, success in the province of detective work must always\n3-Sherlock\n4:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n6:and exhibited clearly, with a label attached.\n' \
    --only-matching --line-number --invert-match --before-context=1 --after-context=1 Sherlock
expect_printer_output printer-invert-context-only-matching-multiline \
    $'1-Sherlock\n2:Holmeses, success in the province of detective work must always\n3-Sherlock\n4:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but Doctor Watson has to have it taken out for him and dusted,\n6:and exhibited clearly, with a label attached.\n' \
    --multiline --only-matching --line-number --invert-match --before-context=1 --after-context=1 '(?s:.{0})Sherlock'
expect_printer_output printer-max-columns \
    $'[Omitted long matching line]\nbut Doctor Watson has to have it taken out for him and dusted,\n' \
    --max-columns=63 'ash|dusted'
expect_printer_output printer-max-columns-preview \
    $'but Doctor Watson has to have it taken out for [... omitted end of long line]\nand exhibited clearly, with a label attached.\n' \
    --max-columns=46 --max-columns-preview 'exhibited|dusted'
expect_printer_stats_output printer-reports-stats \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nbe, to a very large extent, the result of luck. Sherlock Holmes\n' \
    3 --stats --no-line-number 'Sherlock|opposed'
expect_printer_stats_output printer-max-columns-with-count \
    $'[Omitted long line with 2 matches]\nbut Doctor Watson has to have it taken out for him and dusted,\n' \
    3 \
    --stats --max-columns=63 'cigar|ash|dusted'
expect_printer_stats_output printer-max-columns-preview-count-no-match \
    $'but Doctor Watson has to have it taken out for [... 0 more matches]\nand exhibited clearly, with a label attached.\n' \
    2 \
    --stats --max-columns=46 --max-columns-preview 'exhibited|has to have it'
expect_printer_stats_output printer-max-columns-preview-count-one-match \
    $'but Doctor Watson has to have it taken out for [... 1 more match]\nand exhibited clearly, with a label attached.\n' \
    2 \
    --stats --max-columns=46 --max-columns-preview 'exhibited|dusted'
expect_printer_stats_output printer-max-columns-preview-count-two-matches \
    $'but Doctor Watson has to have it taken out for [... 1 more match]\nand exhibited clearly, with a label attached.\n' \
    3 \
    --stats --max-columns=46 --max-columns-preview 'exhibited|dusted|has to have it'
expect_printer_output printer-max-columns-multiline \
    $'[Omitted long matching line]\nbut Doctor Watson has to have it taken out for him and dusted,\n' \
    --multiline --max-columns=63 '(?s)ash.+dusted'
expect_printer_stats_output printer-max-columns-multiline-preview \
    $'can extract a clew from a wisp of straw or a f [... 1 more match]\nbut Doctor Watson has to have it taken out for [... 0 more matches]\nand exhibited clearly, with a label attached.\n' \
    3 \
    --stats --multiline --max-columns=46 --max-columns-preview \
    '(?s)clew|cigar ash.+have it|exhibited'
expect_printer_output printer-max-matches \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\n' \
    --max-count=1 Sherlock
expect_printer_output printer-max-matches-context-one \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n' \
    --max-count=1 --after-context=1 'Doctor Watsons'
expect_printer_output printer-max-matches-context-four \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\n' \
    --max-count=1 --after-context=4 'Doctor Watsons'
expect_printer_output printer-max-matches-context-gap \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n--\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' \
    --max-count=2 --after-context=1 'Doctor Watsons|but Doctor'
expect_printer_output printer-max-matches-context-contiguous \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' \
    --max-count=2 --after-context=4 'Doctor Watsons|but Doctor'
expect_printer_output printer-max-matches-context-invert-one \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n' \
    --invert-match --max-count=1 --after-context=1 'success|extent|clew|dusted|exhibited'
expect_printer_output printer-max-matches-context-invert-four \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\n' \
    --invert-match --max-count=1 --after-context=4 'success|extent|clew|dusted|exhibited'
expect_printer_output printer-max-matches-context-invert-gap \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n--\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' \
    --invert-match --max-count=2 --after-context=1 'success|extent|clew|exhibited'
expect_printer_output printer-max-matches-context-invert-contiguous \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' \
    --invert-match --max-count=2 --after-context=4 'success|extent|clew|exhibited'
expect_printer_output printer-max-matches-multiline-one-line \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\n' \
    --multiline --max-count=1 '(?s:.{0})Sherlock'
expect_printer_output printer-max-matches-multiline-across-lines \
    $'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\n' \
    --multiline --max-count=1 '(?s)Watson.+?(Holmeses|clearly)'
expect_printer_input_output printer-max-matches-multiline-trailing-line \
    $'line 2\nline 3 x\nline 2\nline 3\n' \
    $'line 2\nline 3 x\n' \
    --multiline --max-count=1 $'line 2\nline 3'
expect_printer_input_output printer-max-matches-multiline-alternative \
    $'line 2\nline 3 x\nline 2\nline 3 x\n' \
    $'line 2\nline 3 x\n' \
    --multiline --max-count=1 $'line 2\nline 3|x\nline 2\n'
# Ported from flags::defs::test_only_matching: disabled by default, enabled by -o and --only-matching.
run_isolated_rg --no-filename foo "$TASK_TMP/data/line-regexp" > "$TASK_TMP/expected"
run_isolated_gg --no-filename foo "$TASK_TMP/data/line-regexp" > "$TASK_TMP/actual"
printf 'foo\nfoobar\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
for flag in --only-matching -o; do
    run_isolated_rg --no-filename "$flag" foo "$TASK_TMP/data/line-regexp" > "$TASK_TMP/expected"
    run_isolated_gg --no-filename "$flag" foo "$TASK_TMP/data/line-regexp" > "$TASK_TMP/actual"
    printf 'foo\nfoo\n' > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done
expect_printer_output printer-only-matching \
    $'1:9:Doctor Watsons\n1:57:Sherlock\n3:49:Sherlock\n' \
    --only-matching --column --line-number 'Doctor Watsons|Sherlock'
expect_printer_output printer-only-matching-multiline-one-line \
    $'1:9:Doctor Watsons\n1:57:Sherlock\n3:49:Sherlock\n' \
    --multiline --only-matching --column --line-number '(?s:.{0})(Doctor Watsons|Sherlock)'
expect_printer_output printer-only-matching-multiline-across-lines \
    $'1:16:Watsons of this world, as opposed to the Sherlock\n2:16:Holmeses\n5:12:Watson has to have it taken out for him and dusted,\n6:12:and exhibited clearly\n' \
    --multiline --only-matching --column --line-number '(?s)Watson.+?(Holmeses|clearly)'
expect_printer_output printer-only-matching-max-columns \
    $'1:9:[Omitted long matching line]\n1:57:Sherlock\n3:49:Sherlock\n' \
    --only-matching --max-columns=10 --column --line-number 'Doctor Watsons|Sherlock'
expect_printer_output printer-only-matching-max-columns-preview \
    $'1:9:Doctor Wat [... 0 more matches]\n1:57:Sherlock\n3:49:Sherlock\n' \
    --only-matching --max-columns=10 --max-columns-preview --column --line-number 'Doctor Watsons|Sherlock'
expect_printer_output printer-only-matching-max-columns-multiline-one-line \
    $'1:9:[Omitted long matching line]\n1:57:Sherlock\n3:49:Sherlock\n' \
    --multiline --only-matching --max-columns=10 --column --line-number '(?s:.{0})(Doctor Watsons|Sherlock)'
expect_printer_output printer-only-matching-max-columns-preview-multiline-one-line \
    $'1:9:Doctor Wat [... 0 more matches]\n1:57:Sherlock\n3:49:Sherlock\n' \
    --multiline --only-matching --max-columns=10 --max-columns-preview --column --line-number '(?s:.{0})(Doctor Watsons|Sherlock)'
expect_printer_output printer-only-matching-max-columns-multiline-across-lines \
    $'1:16:Watsons of this world, as opposed to the Sherlock\n2:16:Holmeses\n5:12:[Omitted long matching line]\n6:12:and exhibited clearly\n' \
    --multiline --only-matching --max-columns=50 --column --line-number '(?s)Watson.+?(Holmeses|clearly)'
expect_printer_output printer-only-matching-max-columns-preview-multiline-across-lines \
    $'1:16:Watsons of this world, as opposed to the Sherlock\n2:16:Holmeses\n5:12:Watson has to have it taken out for him and dusted [... 0 more matches]\n6:12:and exhibited clearly\n' \
    --multiline --only-matching --max-columns=50 --max-columns-preview --column --line-number '(?s)Watson.+?(Holmeses|clearly)'
expect_printer_output printer-path-disabled \
    $'1:For the Doctor Watsons of this world, as opposed to the Sherlock\n5:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --line-number Watson
expect_printer_input_output printer-regression-after-context-with-match \
    $'a\nb\nc\nd\ne\nd\ne\nd\ne\nd\ne\n' \
    $'4:d\n5-e\n6:d\n' \
    --max-count=1 --line-number --after-context=2 d
expect_printer_input_output printer-regression-crlf-preserve \
    $'hello\nworld\r\n' \
    $'hello\nworld\r\n' \
    --crlf .
expect_printer_input_output printer-regression-crlf-preserve-replacement \
    $'hello\nworld\r\n' \
    $'hello\nworld\r\n' \
    --crlf '--replace=$0' .
expect_printer_nonempty_equal printer-regression-empty-crlf-color \
    $'\n' \
    --crlf --color=always 'x?'
expect_printer_nonempty_equal printer-regression-crlf-colored-preserve \
    $'hello\nworld\r\n' \
    --crlf --color=always --colors=match:none .
expect_printer_output printer-replacement-passthru \
    $'1:For the doctah Watsons MD of this world, as opposed to the doctah  MD\n2-Holmeses, success in the province of detective work must always\n3:be, to a very large extent, the result of luck. doctah  MD Holmes\n4-can extract a clew from a wisp of straw or a flake of cigar ash;\n5:but doctah Watson MD has to have it taken out for him and dusted,\n6-and exhibited clearly, with a label attached.\n' \
    --line-number --passthru --replace 'doctah $1 MD' 'Sherlock|Doctor (\w+)'
expect_printer_output printer-replacement \
    $'1:For the doctah Watsons MD of this world, as opposed to the doctah  MD\n3:be, to a very large extent, the result of luck. doctah  MD Holmes\n5:but doctah Watson MD has to have it taken out for him and dusted,\n' \
    --line-number --replace 'doctah $1 MD' 'Sherlock|Doctor (\w+)'
expect_printer_input_output printer-replacement-multiline-combine-lines \
    $'hello\nworld\n' \
    $'1:hello?world?\n' \
    --multiline --line-number --replace '?$1' $'\n(.)?'
expect_printer_input_output_nul printer-replacement-multiline-different-line-terminator \
    $'hello\nworld\n' \
    '1:hello?world?' \
    --multiline --null-data --line-number --replace '?' '\n'
expect_printer_input_output printer-replacement-max-columns-shorter \
    $'0123456789 Sherlock\n' \
    $'0123456789 x\n' \
    --max-columns=13 --replace x Sherlock
expect_printer_output printer-replacement-max-columns \
    $'1:[Omitted long line with 2 matches]\n3:be, to a very large extent, the result of luck. doctah  MD Holmes\n5:but doctah Watson MD has to have it taken out for him and dusted,\n' \
    --line-number --max-columns=67 --replace 'doctah $1 MD' 'Sherlock|Doctor (\w+)'
expect_printer_output printer-replacement-max-columns-preview1 \
    $'1:For the doctah Watsons MD of this world, as opposed to the doctah   [... 0 more matches]\n3:be, to a very large extent, the result of luck. doctah  MD Holmes\n5:but doctah Watson MD has to have it taken out for him and dusted,\n' \
    --line-number --max-columns=67 --max-columns-preview --replace 'doctah $1 MD' 'Sherlock|Doctor (\w+)'
expect_printer_output printer-replacement-max-columns-preview2 \
    $'but Doctor Watson xxx taken out for him and [... 1 more match]\nand xxx clearly, with a label attached.\n' \
    --no-line-number --max-columns=43 --max-columns-preview --replace xxx \
    'exhibited|dusted|has to have it'
# Ported from flags::defs::test_max_columns and test_max_columns_preview.
mkdir -p "$TASK_TMP/max-columns-flags"
printf 'abcdef\n' > "$TASK_TMP/max-columns-flags/input.txt"
for max_columns_case in default long-separate long-equals short-separate \
    short-attached zero-long-reset zero-equals-reset; do
    max_columns_args=()
    case "$max_columns_case" in
        long-separate) max_columns_args=(--max-columns 3) ;;
        long-equals) max_columns_args=(--max-columns=3) ;;
        short-separate) max_columns_args=(-M 3) ;;
        short-attached) max_columns_args=(-M3) ;;
        zero-long-reset) max_columns_args=(--max-columns 3 -M0) ;;
        zero-equals-reset) max_columns_args=(--max-columns=3 --max-columns=0) ;;
    esac
    if [[ "$max_columns_case" == long-separate || \
          "$max_columns_case" == long-equals || \
          "$max_columns_case" == short-separate || \
          "$max_columns_case" == short-attached ]]; then
        printf '[Omitted long matching line]\n' > "$TASK_TMP/max-columns-known"
    else
        printf 'abcdef\n' > "$TASK_TMP/max-columns-known"
    fi
    run_isolated_rg --no-heading --no-filename "${max_columns_args[@]}" abc \
        "$TASK_TMP/max-columns-flags/input.txt" > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename "${max_columns_args[@]}" abc \
        "$TASK_TMP/max-columns-flags/input.txt" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/max-columns-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/max-columns-known" "$TASK_TMP/actual"
done

for max_columns_preview_case in default enabled enabled-reset reset-enabled; do
    max_columns_preview_args=(--max-columns 3)
    case "$max_columns_preview_case" in
        enabled) max_columns_preview_args+=(--max-columns-preview) ;;
        enabled-reset) max_columns_preview_args+=(--max-columns-preview --no-max-columns-preview) ;;
        reset-enabled) max_columns_preview_args+=(--no-max-columns-preview --max-columns-preview) ;;
    esac
    if [[ "$max_columns_preview_case" == enabled || \
          "$max_columns_preview_case" == reset-enabled ]]; then
        printf 'abc [... omitted end of long line]\n' > "$TASK_TMP/max-columns-preview-known"
    else
        printf '[Omitted long matching line]\n' > "$TASK_TMP/max-columns-preview-known"
    fi
    run_isolated_rg --no-heading --no-filename \
        "${max_columns_preview_args[@]}" abc "$TASK_TMP/max-columns-flags/input.txt" \
        > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename \
        "${max_columns_preview_args[@]}" abc "$TASK_TMP/max-columns-flags/input.txt" \
        > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/max-columns-preview-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/max-columns-preview-known" "$TASK_TMP/actual"
done

expect_printer_output printer-replacement-only-matching \
    $'1:doctah Watsons MD\n1:doctah  MD\n3:doctah  MD\n5:doctah Watson MD\n' \
    --line-number --only-matching --replace 'doctah $1 MD' 'Sherlock|Doctor (\w+)'

"$TASK_TMP/gg" -o --column -n 'Sherlock|Watson' columns.txt > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
1:5:Sherlock
1:18:Watson
1:25:Sherlock
2:7:Watson
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/data/byte-offset"
    "$TASK_TMP/gg" -b -o Sherlock > "$TASK_TMP/actual"
    "$TASK_TMP/gg" --byte-offset -o Sherlock > "$TASK_TMP/long-option-actual"
    "$TASK_TMP/gg" -b Sherlock > "$TASK_TMP/line-actual"
    "$TASK_TMP/gg" -b -B1 Sherlock > "$TASK_TMP/context-actual"
    "$TASK_TMP/gg" -b -n --column -o Sherlock > "$TASK_TMP/column-actual"
)
cat > "$TASK_TMP/expected" <<'EOF'
sherlock:7:Sherlock
sherlock:26:Sherlock
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/long-option-actual"
cat > "$TASK_TMP/expected" <<'EOF'
sherlock:0:before Sherlock
sherlock:26:Sherlock after
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/line-actual"
cat > "$TASK_TMP/expected" <<'EOF'
sherlock:0:before Sherlock
sherlock-16-not match
sherlock:26:Sherlock after
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/context-actual"
cat > "$TASK_TMP/expected" <<'EOF'
sherlock:1:8:7:Sherlock
sherlock:3:1:26:Sherlock
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/column-actual"

(
    cd "$TASK_TMP/max-filesize/bytes"
    "$TASK_TMP/gg" --max-filesize 50 --files > "$TASK_TMP/actual"
    "$TASK_TMP/gg" --max-filesize=50 --files > "$TASK_TMP/equals-actual"
    "$TASK_TMP/gg" --max-filesize 50 --count needle . > "$TASK_TMP/search-actual"

    run_isolated_rg --sort path --max-filesize 1G --files > "$TASK_TMP/max-filesize-g-expected"
    run_isolated_gg --sort path --max-filesize 1G --files > "$TASK_TMP/max-filesize-g-actual"
    printf '%s\n' 'bar' 'foo' > "$TASK_TMP/max-filesize-g-known"
    compare_file_list_set max-filesize-g "$TASK_TMP/max-filesize-g-expected" \
        "$TASK_TMP/max-filesize-g-actual" "$TASK_TMP/max-filesize-g-known"
)
printf 'foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/equals-actual"
printf './foo:1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/search-actual"
printf 'foo\n' > "$TASK_TMP/expected"
(
    cd "$TASK_TMP/max-filesize/kib"
    "$TASK_TMP/gg" --max-filesize 4K --files > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
(
    cd "$TASK_TMP/max-filesize/mib"
    "$TASK_TMP/gg" --max-filesize 1M --files > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_max_filesize: byte/suffix parsing and last value.
for max_filesize_case in bytes suffix repeated; do
    max_filesize_args=()
    case "$max_filesize_case" in
        bytes) max_filesize_args=(--max-filesize 1024) ;;
        suffix) max_filesize_args=(--max-filesize 1K) ;;
        repeated) max_filesize_args=(--max-filesize 1K --max-filesize=1M) ;;
    esac
    (
        cd "$TASK_TMP/max-filesize/units"
        run_isolated_rg --sort path "${max_filesize_args[@]}" --files > "$TASK_TMP/expected"
        run_isolated_gg --sort path "${max_filesize_args[@]}" --files > "$TASK_TMP/actual"
    )
    if [[ "$max_filesize_case" == repeated ]]; then
        printf 'exact-1k\nover-1k\n' > "$TASK_TMP/max-filesize-known"
    else
        printf 'exact-1k\n' > "$TASK_TMP/max-filesize-known"
    fi
    diff -u "$TASK_TMP/max-filesize-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/max-filesize-known" "$TASK_TMP/actual"
done

set +e
"$TASK_TMP/gg" --max-filesize 44444444444444444444 --files > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected an oversized --max-filesize integer to fail, got %s\n' "$status" >&2; exit 1; }
rg -q 'number too large to fit in target type' "$TASK_TMP/error" || { printf 'expected a numeric overflow diagnostic for --max-filesize\n' >&2; exit 1; }

set +e
"$TASK_TMP/gg" --max-filesize 45k --files > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected an invalid --max-filesize suffix to fail, got %s\n' "$status" >&2; exit 1; }
rg -q 'invalid format for size' "$TASK_TMP/error" || { printf 'expected a format diagnostic for --max-filesize\n' >&2; exit 1; }

set +e
"$TASK_TMP/gg" --max-filesize 34359738368G --files > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected an overflowing --max-filesize suffix to fail, got %s\n' "$status" >&2; exit 1; }
rg -q 'size too big' "$TASK_TMP/error" || { printf 'expected a size overflow diagnostic for --max-filesize\n' >&2; exit 1; }

expect_bad_max_filesize '' 'invalid format for size'
expect_bad_max_filesize a 'invalid format for size'
expect_bad_max_filesize 123T 'invalid format for size'
expect_bad_max_filesize 9999999999999999G 'size too big'

# Ported from flags::defs::test_unrestricted: relax ignore, hidden, then binary filtering.
mkdir -p "$TASK_TMP/unrestricted/.git"
printf 'ignored.txt\n' > "$TASK_TMP/unrestricted/.gitignore"
printf 'needle\n' > "$TASK_TMP/unrestricted/visible.txt"
printf 'needle\n' > "$TASK_TMP/unrestricted/ignored.txt"
printf 'needle\n' > "$TASK_TMP/unrestricted/.hidden.txt"
printf 'prefix\000needle\n' > "$TASK_TMP/unrestricted/binary.txt"
run_isolated_rg --sort path --files-with-matches --unrestricted needle \
    "$TASK_TMP/unrestricted" > "$TASK_TMP/unrestricted-one-rg"
run_isolated_gg --sort path --files-with-matches --unrestricted needle \
    "$TASK_TMP/unrestricted" > "$TASK_TMP/unrestricted-one-gg"
printf '%s\n' "$TASK_TMP/unrestricted/ignored.txt" "$TASK_TMP/unrestricted/visible.txt" \
    > "$TASK_TMP/unrestricted-one-expected"
diff -u "$TASK_TMP/unrestricted-one-expected" "$TASK_TMP/unrestricted-one-rg"
diff -u "$TASK_TMP/unrestricted-one-expected" "$TASK_TMP/unrestricted-one-gg"
run_isolated_rg --sort path --files-with-matches --unrestricted -u needle \
    "$TASK_TMP/unrestricted" > "$TASK_TMP/unrestricted-two-rg"
run_isolated_gg --sort path --files-with-matches --unrestricted -u needle \
    "$TASK_TMP/unrestricted" > "$TASK_TMP/unrestricted-two-gg"
printf '%s\n' "$TASK_TMP/unrestricted/.hidden.txt" "$TASK_TMP/unrestricted/ignored.txt" \
    "$TASK_TMP/unrestricted/visible.txt" > "$TASK_TMP/unrestricted-two-expected"
diff -u "$TASK_TMP/unrestricted-two-expected" "$TASK_TMP/unrestricted-two-rg"
diff -u "$TASK_TMP/unrestricted-two-expected" "$TASK_TMP/unrestricted-two-gg"
run_isolated_rg --sort path --files-with-matches -uuu needle \
    "$TASK_TMP/unrestricted" > "$TASK_TMP/unrestricted-three-rg"
run_isolated_gg --sort path --files-with-matches -uuu needle \
    "$TASK_TMP/unrestricted" > "$TASK_TMP/unrestricted-three-gg"
printf '%s\n' "$TASK_TMP/unrestricted/.hidden.txt" "$TASK_TMP/unrestricted/binary.txt" \
    "$TASK_TMP/unrestricted/ignored.txt" "$TASK_TMP/unrestricted/visible.txt" \
    > "$TASK_TMP/unrestricted-three-expected"
diff -u "$TASK_TMP/unrestricted-three-expected" "$TASK_TMP/unrestricted-three-rg"
diff -u "$TASK_TMP/unrestricted-three-expected" "$TASK_TMP/unrestricted-three-gg"
set +e
run_isolated_rg -uuuu --files "$TASK_TMP/unrestricted" \
    > "$TASK_TMP/unrestricted-four-rg" 2> "$TASK_TMP/unrestricted-four-rg-error"
unrestricted_rg_status=$?
run_isolated_gg -uuuu --files "$TASK_TMP/unrestricted" \
    > "$TASK_TMP/unrestricted-four-gg" 2> "$TASK_TMP/unrestricted-four-gg-error"
unrestricted_gg_status=$?
set -e
[[ "$unrestricted_rg_status" -eq 2 && "$unrestricted_gg_status" -eq 2 ]] || {
    printf 'expected four unrestricted levels to fail, got rg=%s gg=%s\n' \
        "$unrestricted_rg_status" "$unrestricted_gg_status" >&2
    exit 1
}

"$TASK_TMP/gg" --vimgrep 'Sherlock|Watson' vimgrep > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
vimgrep/sherlock.txt:1:5:abc Sherlock and Watson Sherlock
vimgrep/sherlock.txt:1:18:abc Sherlock and Watson Sherlock
vimgrep/sherlock.txt:1:25:abc Sherlock and Watson Sherlock
vimgrep/sherlock.txt:2:7:plain Watson
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --vimgrep -N --no-column 'Sherlock|Watson' vimgrep > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
vimgrep/sherlock.txt:abc Sherlock and Watson Sherlock
vimgrep/sherlock.txt:abc Sherlock and Watson Sherlock
vimgrep/sherlock.txt:abc Sherlock and Watson Sherlock
vimgrep/sherlock.txt:plain Watson
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

run_isolated_rg --vimgrep 'Sherlock|Watson' vimgrep > "$TASK_TMP/vimgrep-rg"
run_isolated_gg --vimgrep 'Sherlock|Watson' vimgrep > "$TASK_TMP/vimgrep-gg"
diff -u "$TASK_TMP/vimgrep-rg" "$TASK_TMP/vimgrep-gg"

expect_printer_output printer-per-match-vimgrep \
    $'1:9:For the Doctor Watsons of this world, as opposed to the Sherlock\n1:57:For the Doctor Watsons of this world, as opposed to the Sherlock\n3:49:be, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --vimgrep --line-number --column 'Doctor Watsons|Sherlock'
expect_printer_output printer-per-match-multiline-vimgrep \
    $'1:9:For the Doctor Watsons of this world, as opposed to the Sherlock\n1:57:For the Doctor Watsons of this world, as opposed to the Sherlock\n3:49:be, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --vimgrep --multiline --line-number --column '(?s:.{0})(Doctor Watsons|Sherlock)'
expect_printer_output printer-per-match-multiline-vimgrep-first-line2 \
    $'1:16:For the Doctor Watsons of this world, as opposed to the Sherlock\n5:12:but Doctor Watson has to have it taken out for him and dusted,\n' \
    --vimgrep --multiline --line-number --column '(?s)Watson.+?(Holmeses|clearly)'
expect_printer_output printer-per-match-multiline-vimgrep-first-line3 \
    $'1:16:For the Doctor Watsons of this world, as opposed to the Sherlock\n2:58:Holmeses, success in the province of detective work must always\n' \
    --vimgrep --multiline --line-number --column '(?s)Watson.+?Holmeses|always.+?be'
expect_printer_output printer-replacement-per-match-vimgrep \
    $'1:For the doctah Watsons MD of this world, as opposed to the doctah  MD\n1:For the doctah Watsons MD of this world, as opposed to the doctah  MD\n3:be, to a very large extent, the result of luck. doctah  MD Holmes\n5:but doctah Watson MD has to have it taken out for him and dusted,\n' \
    --vimgrep --line-number --no-column --replace 'doctah $1 MD' 'Sherlock|Doctor (\w+)'

mkdir -p "$TASK_TMP/filename-option"
printf 'needle\n' > "$TASK_TMP/filename-option/one.txt"
for filename_mode in default with-long with-short without-long without-short short-enable-after short-disable-after; do
    case "$filename_mode" in
        default) filename_args=() ;;
        with-long) filename_args=(--with-filename) ;;
        with-short) filename_args=(-H) ;;
        without-long) filename_args=(--no-filename) ;;
        without-short) filename_args=(-I) ;;
        short-enable-after) filename_args=(-I -H) ;;
        short-disable-after) filename_args=(-H -I) ;;
    esac
    run_isolated_rg --no-heading --no-line-number "${filename_args[@]}" needle \
        "$TASK_TMP/filename-option/one.txt" > "$TASK_TMP/filename-$filename_mode-rg"
    run_isolated_gg --no-heading --no-line-number "${filename_args[@]}" needle \
        "$TASK_TMP/filename-option/one.txt" > "$TASK_TMP/filename-$filename_mode-gg"
    diff -u "$TASK_TMP/filename-$filename_mode-rg" "$TASK_TMP/filename-$filename_mode-gg"
done

"$TASK_TMP/gg" --sort path needle "$TASK_TMP/sort-order" > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<EOF
$TASK_TMP/sort-order/a-dir/child.txt:needle nested a
$TASK_TMP/sort-order/b.txt:needle root b
$TASK_TMP/sort-order/c-dir/child.txt:needle nested c
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort=path needle "$TASK_TMP/sort-order" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sortr=path needle "$TASK_TMP/sort-order" > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<EOF
$TASK_TMP/sort-order/c-dir/child.txt:needle nested c
$TASK_TMP/sort-order/b.txt:needle root b
$TASK_TMP/sort-order/a-dir/child.txt:needle nested a
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort-files --files "$TASK_TMP/sort-order" > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<EOF
$TASK_TMP/sort-order/a-dir/child.txt
$TASK_TMP/sort-order/b.txt
$TASK_TMP/sort-order/c-dir/child.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_sort, test_sort_files, and test_sortr.
mkdir -p "$TASK_TMP/sort-metadata"
printf 'older\n' > "$TASK_TMP/sort-metadata/b.txt"
sleep 0.02
printf 'newer\n' > "$TASK_TMP/sort-metadata/a.txt"
touch -m -d '2020-01-01 00:00:00 UTC' "$TASK_TMP/sort-metadata/b.txt"
touch -m -d '2020-01-02 00:00:00 UTC' "$TASK_TMP/sort-metadata/a.txt"
touch -a -d '2020-01-01 00:00:00 UTC' "$TASK_TMP/sort-metadata/b.txt"
touch -a -d '2020-01-02 00:00:00 UTC' "$TASK_TMP/sort-metadata/a.txt"
sort_metadata_paths=("$TASK_TMP/sort-metadata/b.txt" "$TASK_TMP/sort-metadata/a.txt")
printf '%s\n' "${sort_metadata_paths[@]}" > "$TASK_TMP/expected"
LC_ALL=C sort "$TASK_TMP/expected" > "$TASK_TMP/sort-metadata-set"
run_isolated_rg --files "$TASK_TMP/sort-metadata" > "$TASK_TMP/default-sort-rg"
run_isolated_gg --files "$TASK_TMP/sort-metadata" > "$TASK_TMP/default-sort-gg"
LC_ALL=C sort "$TASK_TMP/default-sort-rg" > "$TASK_TMP/default-sort-rg-sorted"
LC_ALL=C sort "$TASK_TMP/default-sort-gg" > "$TASK_TMP/default-sort-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/default-sort-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/default-sort-gg-sorted"
compare_sort_cli sort-none --sort none --files "$TASK_TMP/sort-metadata"
LC_ALL=C sort "$TASK_TMP/sort-none-rg" > "$TASK_TMP/sort-none-rg-sorted"
LC_ALL=C sort "$TASK_TMP/sort-none-gg" > "$TASK_TMP/sort-none-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-none-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-none-gg-sorted"
compare_sort_cli sortr-none --sortr none --files "$TASK_TMP/sort-metadata"
LC_ALL=C sort "$TASK_TMP/sortr-none-rg" > "$TASK_TMP/sortr-none-rg-sorted"
LC_ALL=C sort "$TASK_TMP/sortr-none-gg" > "$TASK_TMP/sortr-none-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sortr-none-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sortr-none-gg-sorted"
compare_sort_cli sort-reset --sort=path --sort=none --files "$TASK_TMP/sort-metadata"
compare_sort_cli sortr-reset --sortr=path --sortr=none --files "$TASK_TMP/sort-metadata"
LC_ALL=C sort "$TASK_TMP/sort-reset-rg" > "$TASK_TMP/sort-reset-rg-sorted"
LC_ALL=C sort "$TASK_TMP/sort-reset-gg" > "$TASK_TMP/sort-reset-gg-sorted"
LC_ALL=C sort "$TASK_TMP/sortr-reset-rg" > "$TASK_TMP/sortr-reset-rg-sorted"
LC_ALL=C sort "$TASK_TMP/sortr-reset-gg" > "$TASK_TMP/sortr-reset-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-reset-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-reset-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sortr-reset-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sortr-reset-gg-sorted"
printf '%s\n' "$TASK_TMP/sort-metadata/a.txt" "$TASK_TMP/sort-metadata/b.txt" > "$TASK_TMP/expected"
compare_sort_cli sort-path --sort path --files "$TASK_TMP/sort-metadata"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-path-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-path-gg"
compare_sort_cli sort-then-sortr --sort=path --sortr=path --files "$TASK_TMP/sort-metadata"
printf '%s\n' "$TASK_TMP/sort-metadata/b.txt" "$TASK_TMP/sort-metadata/a.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-then-sortr-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-then-sortr-gg"
compare_sort_cli sortr-then-sort --sortr=path --sort=path --files "$TASK_TMP/sort-metadata"
printf '%s\n' "$TASK_TMP/sort-metadata/a.txt" "$TASK_TMP/sort-metadata/b.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sortr-then-sort-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sortr-then-sort-gg"
printf '%s\n' "${sort_metadata_paths[@]}" > "$TASK_TMP/expected"
for timestamp_sort in modified accessed; do
    compare_sort_cli "sort-$timestamp_sort" --sort "$timestamp_sort" --files "$TASK_TMP/sort-metadata"
    compare_sort_cli "sortr-$timestamp_sort" --sortr "$timestamp_sort" --files "$TASK_TMP/sort-metadata"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-$timestamp_sort-rg"
    printf '%s\n' "$TASK_TMP/sort-metadata/a.txt" "$TASK_TMP/sort-metadata/b.txt" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sortr-$timestamp_sort-rg"
    printf '%s\n' "${sort_metadata_paths[@]}" > "$TASK_TMP/expected"
done
compare_sort_cli sort-created --sort created --files "$TASK_TMP/sort-metadata"
if [[ -s "$TASK_TMP/sort-created-rg-error" ]]; then
    rg -Fq "sorting by creation time isn't supported" "$TASK_TMP/sort-created-rg-error"
    if [[ ! -s "$TASK_TMP/sort-created-gg-error" ]]; then
        printf '%s\n' "$TASK_TMP/sort-metadata/b.txt" "$TASK_TMP/sort-metadata/a.txt" > "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-created-gg"
    fi
else
    printf '%s\n' "$TASK_TMP/sort-metadata/b.txt" "$TASK_TMP/sort-metadata/a.txt" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-created-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-created-gg"
fi
compare_sort_cli sort-created-overridden --sort created --sort-files --files "$TASK_TMP/sort-metadata"
printf '%s\n' "$TASK_TMP/sort-metadata/a.txt" "$TASK_TMP/sort-metadata/b.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-created-overridden-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-created-overridden-gg"
compare_sort_cli sortr-created-overridden --sortr created --sort-files --files "$TASK_TMP/sort-metadata"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sortr-created-overridden-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/sortr-created-overridden-gg"
compare_sort_cli sort-files-created --sort-files --sort created --files "$TASK_TMP/sort-metadata"
if [[ -s "$TASK_TMP/sort-files-created-rg-error" ]]; then
    rg -Fq "sorting by creation time isn't supported" "$TASK_TMP/sort-files-created-rg-error"
    if [[ ! -s "$TASK_TMP/sort-files-created-gg-error" ]]; then
        printf '%s\n' "$TASK_TMP/sort-metadata/b.txt" "$TASK_TMP/sort-metadata/a.txt" > "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-files-created-gg"
    fi
else
    printf '%s\n' "$TASK_TMP/sort-metadata/b.txt" "$TASK_TMP/sort-metadata/a.txt" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-files-created-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-files-created-gg"
fi
compare_sort_cli sort-files-sortr-created --sort-files --sortr created --files "$TASK_TMP/sort-metadata"
if [[ -s "$TASK_TMP/sort-files-sortr-created-rg-error" ]]; then
    rg -Fq "sorting by creation time isn't supported" "$TASK_TMP/sort-files-sortr-created-rg-error"
    if [[ ! -s "$TASK_TMP/sort-files-sortr-created-gg-error" ]]; then
        printf '%s\n' "$TASK_TMP/sort-metadata/a.txt" "$TASK_TMP/sort-metadata/b.txt" > "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-files-sortr-created-gg"
    fi
else
    printf '%s\n' "$TASK_TMP/sort-metadata/a.txt" "$TASK_TMP/sort-metadata/b.txt" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-files-sortr-created-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/sort-files-sortr-created-gg"
fi
compare_sort_cli sort-files-disabled --sort-files --no-sort-files --files "$TASK_TMP/sort-metadata"
LC_ALL=C sort "$TASK_TMP/sort-files-disabled-rg" > "$TASK_TMP/sort-files-disabled-rg-sorted"
LC_ALL=C sort "$TASK_TMP/sort-files-disabled-gg" > "$TASK_TMP/sort-files-disabled-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-files-disabled-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-files-disabled-gg-sorted"
compare_sort_cli sort-disabled-after-sort --sort=path --no-sort-files --files "$TASK_TMP/sort-metadata"
compare_sort_cli sort-disabled-after-sortr --sortr=path --no-sort-files --files "$TASK_TMP/sort-metadata"
LC_ALL=C sort "$TASK_TMP/sort-disabled-after-sort-rg" > "$TASK_TMP/sort-disabled-after-sort-rg-sorted"
LC_ALL=C sort "$TASK_TMP/sort-disabled-after-sort-gg" > "$TASK_TMP/sort-disabled-after-sort-gg-sorted"
LC_ALL=C sort "$TASK_TMP/sort-disabled-after-sortr-rg" > "$TASK_TMP/sort-disabled-after-sortr-rg-sorted"
LC_ALL=C sort "$TASK_TMP/sort-disabled-after-sortr-gg" > "$TASK_TMP/sort-disabled-after-sortr-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-disabled-after-sort-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-disabled-after-sort-gg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-disabled-after-sortr-rg-sorted"
diff -u "$TASK_TMP/sort-metadata-set" "$TASK_TMP/sort-disabled-after-sortr-gg-sorted"

"$TASK_TMP/gg" --sort path -t rust Sherlock "$TASK_TMP/filetypes-lang" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-lang/file.rs:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path -t rust Sherlock "$TASK_TMP/filetypes-lang/file.py" "$TASK_TMP/filetypes-lang/file.rs" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-lang/file.rs:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path -t all Sherlock "$TASK_TMP/filetypes-basic" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-basic/file.py:Sherlock" "$TASK_TMP/filetypes-basic/file.rs:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path -T rust Sherlock "$TASK_TMP/filetypes-lang" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-lang/file.py:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path -T all Sherlock "$TASK_TMP/filetypes-basic" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-basic/plain:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --type-add 'wat:*.wat' -t wat Sherlock "$TASK_TMP/filetypes-custom" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-custom/file.wat:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --type-add 'wat:*.wat' -t all Sherlock "$TASK_TMP/filetypes-custom" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-custom/file.py:Sherlock" "$TASK_TMP/filetypes-custom/file.rs:Sherlock" "$TASK_TMP/filetypes-custom/file.wat:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --type-add 'wat:*.wat' -T all Sherlock "$TASK_TMP/filetypes-custom" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-custom/plain:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --type-add 'wat:*.wat' --type-add 'combo:include:wat,py' -t combo Sherlock "$TASK_TMP/filetypes-custom" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-custom/file.py:Sherlock" "$TASK_TMP/filetypes-custom/file.wat:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from the four ignore::types documentation examples.
run_isolated_rg --sort path --files --type rust "$TASK_TMP/filetypes-rustdoc" \
    > "$TASK_TMP/rustdoc-types-rust-rg"
run_isolated_gg --sort path --files --type rust "$TASK_TMP/filetypes-rustdoc" \
    > "$TASK_TMP/rustdoc-types-rust-gg"
printf '%s\n' "$TASK_TMP/filetypes-rustdoc/foo.rs" > "$TASK_TMP/rustdoc-types-rust-expected"
diff -u "$TASK_TMP/rustdoc-types-rust-expected" "$TASK_TMP/rustdoc-types-rust-rg"
diff -u "$TASK_TMP/rustdoc-types-rust-expected" "$TASK_TMP/rustdoc-types-rust-gg"

run_isolated_rg --sort path --files --type-not c "$TASK_TMP/filetypes-rustdoc" \
    > "$TASK_TMP/rustdoc-types-negate-rg"
run_isolated_gg --sort path --files --type-not c "$TASK_TMP/filetypes-rustdoc" \
    > "$TASK_TMP/rustdoc-types-negate-gg"
printf '%s\n' "$TASK_TMP/filetypes-rustdoc/foo.rs" \
    "$TASK_TMP/filetypes-rustdoc/x.bar" "$TASK_TMP/filetypes-rustdoc/x.cpp" \
    "$TASK_TMP/filetypes-rustdoc/x.foo" > "$TASK_TMP/rustdoc-types-negate-expected"
diff -u "$TASK_TMP/rustdoc-types-negate-expected" "$TASK_TMP/rustdoc-types-negate-rg"
diff -u "$TASK_TMP/rustdoc-types-negate-expected" "$TASK_TMP/rustdoc-types-negate-gg"

run_isolated_rg --sort path --files --type-add 'foo:*.foo' --type-add 'bar:*.bar' \
    --type foo "$TASK_TMP/filetypes-rustdoc" > "$TASK_TMP/rustdoc-types-custom-rg"
run_isolated_gg --sort path --files --type-add 'foo:*.foo' --type-add 'bar:*.bar' \
    --type foo "$TASK_TMP/filetypes-rustdoc" > "$TASK_TMP/rustdoc-types-custom-gg"
printf '%s\n' "$TASK_TMP/filetypes-rustdoc/x.foo" > "$TASK_TMP/rustdoc-types-custom-expected"
diff -u "$TASK_TMP/rustdoc-types-custom-expected" "$TASK_TMP/rustdoc-types-custom-rg"
diff -u "$TASK_TMP/rustdoc-types-custom-expected" "$TASK_TMP/rustdoc-types-custom-gg"

run_isolated_rg --sort path --files --type-add 'foo:*.foo' \
    --type-add 'bar:include:foo,cpp' --type bar "$TASK_TMP/filetypes-rustdoc" \
    > "$TASK_TMP/rustdoc-types-include-rg"
run_isolated_gg --sort path --files --type-add 'foo:*.foo' \
    --type-add 'bar:include:foo,cpp' --type bar "$TASK_TMP/filetypes-rustdoc" \
    > "$TASK_TMP/rustdoc-types-include-gg"
printf '%s\n' "$TASK_TMP/filetypes-rustdoc/x.cpp" \
    "$TASK_TMP/filetypes-rustdoc/x.foo" > "$TASK_TMP/rustdoc-types-include-expected"
diff -u "$TASK_TMP/rustdoc-types-include-expected" "$TASK_TMP/rustdoc-types-include-rg"
diff -u "$TASK_TMP/rustdoc-types-include-expected" "$TASK_TMP/rustdoc-types-include-gg"

# Ported from flags::defs::{test_type, test_type_add, test_type_clear,
# test_type_list, test_type_not} through file-selection and type-list behavior.
expect_upstream_file_type_match flags-type-default-ada file.adb yes --type ada
expect_upstream_file_type_match flags-type-long file.rs yes --type rust
expect_upstream_file_type_match flags-type-equals file.rs yes --type=rust
expect_upstream_file_type_match flags-type-short-separated file.rs yes -t rust
expect_upstream_file_type_match flags-type-short-attached file.rs yes -trust
expect_upstream_file_type_match flags-type-repeated-short file.py yes -trust -tpython
expect_upstream_file_type_match flags-type-repeated-short-rust file.rs yes -trust -tpython

expect_upstream_file_type_match flags-type-not-long file.py yes --type-not rust
expect_upstream_file_type_match flags-type-not-equals file.py yes --type-not=rust
expect_upstream_file_type_match flags-type-not-short-separated file.py yes -T rust
expect_upstream_file_type_match flags-type-not-short-attached file.py yes -Trust
expect_upstream_file_type_match flags-type-not-mixed file.py yes -Trust -tpython
expect_upstream_file_type_match flags-type-not-mixed-rust file.rs no -Trust -tpython

expect_upstream_file_type_match flags-type-add-equals file.wat yes \
    --type-add=wat:*.wat -t wat
expect_upstream_file_type_match flags-type-add-repeated file.watter yes \
    --type-add 'wat:*.wat' --type-add=wat:*.watter -t wat
expect_upstream_file_type_match flags-type-clear-equals-readd file.py yes \
    --type-clear=rust --type-add=rust:*.py -t rust
expect_upstream_file_type_match flags-type-clear-equals-excludes-old file.rs no \
    --type-clear rust --type-add=rust:*.py -t rust

run_isolated_rg --type-add 'foo:*.foo' --type-add=bar:*.bar \
    --type-clear foo --type-clear=bar --type-list > "$TASK_TMP/flags-type-list-rg"
run_isolated_gg --type-add 'foo:*.foo' --type-add=bar:*.bar \
    --type-clear foo --type-clear=bar --type-list > "$TASK_TMP/flags-type-list-gg"
sed -n -e '/^foo:/p' -e '/^bar:/p' "$TASK_TMP/flags-type-list-rg" \
    > "$TASK_TMP/flags-type-list-rg-custom"
sed -n -e '/^foo:/p' -e '/^bar:/p' "$TASK_TMP/flags-type-list-gg" \
    > "$TASK_TMP/flags-type-list-gg-custom"
diff -u "$TASK_TMP/flags-type-list-rg-custom" "$TASK_TMP/flags-type-list-gg-custom"
[[ ! -s "$TASK_TMP/flags-type-list-gg-custom" ]] || {
    printf 'type-list included cleared custom types\n' >&2
    exit 1
}

# Ported from ignore::types::tests::match1-match11 and matchnot1-matchnot8.
UPSTREAM_TYPE_DEFS=(
    --type-add 'html:*.html'
    --type-add 'html:*.htm'
    --type-add 'rust:*.rs'
    --type-add 'js:*.js'
    --type-add 'py:*.py'
    --type-add 'python:*.py'
    --type-add 'foo:*.{rs,foo}'
    --type-add 'combo:include:html,rust'
)
expect_upstream_file_type_match upstream-types-match1 lib.rs yes "${UPSTREAM_TYPE_DEFS[@]}" -t rust
expect_upstream_file_type_match upstream-types-match2 index.html yes "${UPSTREAM_TYPE_DEFS[@]}" -t html
expect_upstream_file_type_match upstream-types-match3 index.htm yes "${UPSTREAM_TYPE_DEFS[@]}" -t html
expect_upstream_file_type_match upstream-types-match4 main.rs yes \
    "${UPSTREAM_TYPE_DEFS[@]}" -t html -t rust
expect_upstream_file_type_match upstream-types-match5 index.html yes "${UPSTREAM_TYPE_DEFS[@]}"
expect_upstream_file_type_match upstream-types-match6 index.html yes \
    "${UPSTREAM_TYPE_DEFS[@]}" -T rust
expect_upstream_file_type_match upstream-types-match7 main.foo yes \
    "${UPSTREAM_TYPE_DEFS[@]}" -t foo -T rust
expect_upstream_file_type_match upstream-types-match8 index.html yes \
    "${UPSTREAM_TYPE_DEFS[@]}" -t combo
expect_upstream_file_type_match upstream-types-match9 lib.rs yes \
    "${UPSTREAM_TYPE_DEFS[@]}" -t combo
expect_upstream_file_type_match upstream-types-match10 main.py yes \
    "${UPSTREAM_TYPE_DEFS[@]}" -t py
expect_upstream_file_type_match upstream-types-match11 main.py yes \
    "${UPSTREAM_TYPE_DEFS[@]}" -t python
expect_upstream_file_type_match upstream-types-matchnot1 index.html no \
    "${UPSTREAM_TYPE_DEFS[@]}" -t rust
expect_upstream_file_type_match upstream-types-matchnot2 main.rs no \
    "${UPSTREAM_TYPE_DEFS[@]}" -T rust
expect_upstream_file_type_match upstream-types-matchnot3 main.rs no \
    "${UPSTREAM_TYPE_DEFS[@]}" -t foo -T rust
expect_upstream_file_type_match upstream-types-matchnot4 main.rs no \
    "${UPSTREAM_TYPE_DEFS[@]}" -t rust -T foo
expect_upstream_file_type_match upstream-types-matchnot5 main.foo no \
    "${UPSTREAM_TYPE_DEFS[@]}" -t rust -T foo
expect_upstream_file_type_match upstream-types-matchnot6 leftpad.js no \
    "${UPSTREAM_TYPE_DEFS[@]}" -t combo
expect_upstream_file_type_match upstream-types-matchnot7 index.html no \
    "${UPSTREAM_TYPE_DEFS[@]}" -t py
expect_upstream_file_type_match upstream-types-matchnot8 doc.md no \
    "${UPSTREAM_TYPE_DEFS[@]}" -t python
expect_bad_file_type_definition upstream-types-invalid-unknown \
    'combo:include:html,qwerty' 'unrecognized file type: qwerty'
expect_bad_file_type_definition upstream-types-invalid-format \
    'combo:foobar:html,rust' 'invalid file type definition'
expect_bad_file_type_definition upstream-types-invalid-empty \
    '' 'invalid file type definition'

(
    cd "$TASK_TMP/pathutil-names"
    run_isolated_rg --sort path --files --hidden > "$TASK_TMP/pathutil-names-expected"
    run_isolated_gg --sort path --files --hidden > "$TASK_TMP/pathutil-names-actual"
    printf '%s\n' 'foo/bar' 'foo\bar/baz' 'single' > "$TASK_TMP/pathutil-names-known"
    compare_file_list_set pathutil-names-all "$TASK_TMP/pathutil-names-expected" \
        "$TASK_TMP/pathutil-names-actual" "$TASK_TMP/pathutil-names-known"

    run_isolated_rg --sort path --files --glob bar > "$TASK_TMP/pathutil-names-expected"
    run_isolated_gg --sort path --files --glob bar > "$TASK_TMP/pathutil-names-actual"
    printf 'foo/bar\n' > "$TASK_TMP/pathutil-names-known"
    compare_file_list_set pathutil-names-basename "$TASK_TMP/pathutil-names-expected" \
        "$TASK_TMP/pathutil-names-actual" "$TASK_TMP/pathutil-names-known"

    run_isolated_rg --sort path --files --glob single > "$TASK_TMP/pathutil-names-expected"
    run_isolated_gg --sort path --files --glob single > "$TASK_TMP/pathutil-names-actual"
    printf 'single\n' > "$TASK_TMP/pathutil-names-known"
    compare_file_list_set pathutil-names-single "$TASK_TMP/pathutil-names-expected" \
        "$TASK_TMP/pathutil-names-actual" "$TASK_TMP/pathutil-names-known"

    run_isolated_rg --sort path --files --hidden --path-separator Z > "$TASK_TMP/pathutil-names-expected"
    run_isolated_gg --sort path --files --hidden --path-separator Z > "$TASK_TMP/pathutil-names-actual"
    printf '%s\n' 'fooZbar' 'foo\barZbaz' 'single' > "$TASK_TMP/pathutil-names-known"
    compare_file_list_set pathutil-names-separators "$TASK_TMP/pathutil-names-expected" \
        "$TASK_TMP/pathutil-names-actual" "$TASK_TMP/pathutil-names-known"
)

(
    cd "$TASK_TMP/pathutil-ext"
    run_isolated_rg --sort path --files --hidden --type-add 'extensions:*.rs' -t extensions \
        > "$TASK_TMP/pathutil-ext-expected"
    run_isolated_gg --sort path --files --hidden --type-add 'extensions:*.rs' -t extensions \
        > "$TASK_TMP/pathutil-ext-actual"
    printf '%s\n' '..rs' '.rs' 'foo.rs' > "$TASK_TMP/pathutil-ext-known"
    compare_file_list_set pathutil-ext "$TASK_TMP/pathutil-ext-expected" \
        "$TASK_TMP/pathutil-ext-actual" "$TASK_TMP/pathutil-ext-known"
)

(
    cd "$TASK_TMP/pathutil-hidden"
    run_isolated_rg --sort path --files > "$TASK_TMP/pathutil-hidden-expected"
    run_isolated_gg --sort path --files > "$TASK_TMP/pathutil-hidden-actual"
    printf '%s\n' 'dir/foo.' 'foo.' 'visible' > "$TASK_TMP/pathutil-hidden-known"
    compare_file_list_set pathutil-hidden-default "$TASK_TMP/pathutil-hidden-expected" \
        "$TASK_TMP/pathutil-hidden-actual" "$TASK_TMP/pathutil-hidden-known"

    run_isolated_rg --sort path --files --hidden > "$TASK_TMP/pathutil-hidden-expected"
    run_isolated_gg --sort path --files --hidden > "$TASK_TMP/pathutil-hidden-actual"
    printf '%s\n' '...' '.dir./inner' '.foo' '.foo.' '.foo..' 'dir/...' 'dir/..b..' \
        'dir/.foo.' 'dir/foo.' 'foo.' 'visible' > "$TASK_TMP/pathutil-hidden-known"
    compare_file_list_set pathutil-hidden-all "$TASK_TMP/pathutil-hidden-expected" \
        "$TASK_TMP/pathutil-hidden-actual" "$TASK_TMP/pathutil-hidden-known"
)

(
    cd "$TASK_TMP/pathutil-hidden/dir"
    run_isolated_rg --sort path --files . > "$TASK_TMP/pathutil-dot-root-expected"
    run_isolated_gg --sort path --files . > "$TASK_TMP/pathutil-dot-root-actual"
    printf './foo.\n' > "$TASK_TMP/pathutil-dot-root-known"
    compare_file_list_set pathutil-dot-root "$TASK_TMP/pathutil-dot-root-expected" \
        "$TASK_TMP/pathutil-dot-root-actual" "$TASK_TMP/pathutil-dot-root-known"

    run_isolated_rg --sort path --files .. > "$TASK_TMP/pathutil-parent-root-expected"
    run_isolated_gg --sort path --files .. > "$TASK_TMP/pathutil-parent-root-actual"
    printf '%s\n' '../dir/foo.' '../foo.' '../visible' > "$TASK_TMP/pathutil-parent-root-known"
    compare_file_list_set pathutil-parent-root "$TASK_TMP/pathutil-parent-root-expected" \
        "$TASK_TMP/pathutil-parent-root-actual" "$TASK_TMP/pathutil-parent-root-known"
)

(
    cd "$TASK_TMP/pathutil-prefix/foo"
    run_isolated_rg --no-require-git --sort path --files ../foobar \
        > "$TASK_TMP/pathutil-prefix-sibling-expected"
    run_isolated_gg --no-require-git --sort path --files ../foobar \
        > "$TASK_TMP/pathutil-prefix-sibling-actual"
    printf '../foobar/secret\n' > "$TASK_TMP/pathutil-prefix-sibling-known"
    compare_file_list_set pathutil-prefix-sibling "$TASK_TMP/pathutil-prefix-sibling-expected" \
        "$TASK_TMP/pathutil-prefix-sibling-actual" "$TASK_TMP/pathutil-prefix-sibling-known"

    run_isolated_rg --no-require-git --sort path --files . \
        > "$TASK_TMP/pathutil-prefix-self-expected"
    run_isolated_gg --no-require-git --sort path --files . \
        > "$TASK_TMP/pathutil-prefix-self-actual"
    printf './visible\n' > "$TASK_TMP/pathutil-prefix-self-known"
    compare_file_list_set pathutil-prefix-self "$TASK_TMP/pathutil-prefix-self-expected" \
        "$TASK_TMP/pathutil-prefix-self-actual" "$TASK_TMP/pathutil-prefix-self-known"

    run_isolated_rg --no-require-git --sort path --files ../foobar/ \
        > "$TASK_TMP/pathutil-prefix-trailing-expected"
    run_isolated_gg --no-require-git --sort path --files ../foobar/ \
        > "$TASK_TMP/pathutil-prefix-trailing-actual"
    printf '../foobar/secret\n' > "$TASK_TMP/pathutil-prefix-trailing-known"
    compare_file_list_set pathutil-prefix-trailing "$TASK_TMP/pathutil-prefix-trailing-expected" \
        "$TASK_TMP/pathutil-prefix-trailing-actual" "$TASK_TMP/pathutil-prefix-trailing-known"
)

(
    cd "$TASK_TMP/globset-works"
    run_isolated_rg --sort path --files --glob 'src/**/*.rs' --glob '*.c' --glob 'src/lib.rs' \
        > "$TASK_TMP/globset-works-expected"
    run_isolated_gg --sort path --files --glob 'src/**/*.rs' --glob '*.c' --glob 'src/lib.rs' \
        > "$TASK_TMP/globset-works-actual"
    printf '%s\n' 'foo.c' 'src/a/b.c' 'src/foo.c' 'src/foo.rs' 'src/grep/src/main.rs' 'src/lib.rs' \
        > "$TASK_TMP/globset-works-known"
    compare_file_list_set globset-works "$TASK_TMP/globset-works-expected" \
        "$TASK_TMP/globset-works-actual" "$TASK_TMP/globset-works-known"
)

(
    cd "$TASK_TMP/globset-memory"
    run_isolated_rg --sort path --files --glob '*foo*' --glob '*bar*' --glob '*quux*' \
        > "$TASK_TMP/globset-memory-expected"
    run_isolated_gg --sort path --files --glob '*foo*' --glob '*bar*' --glob '*quux*' \
        > "$TASK_TMP/globset-memory-actual"
    printf '%s\n' 'XbarX' 'ZfooZquuxZ' > "$TASK_TMP/globset-memory-known"
    compare_file_list_set globset-memory "$TASK_TMP/globset-memory-expected" \
        "$TASK_TMP/globset-memory-actual" "$TASK_TMP/globset-memory-known"
)

(
    cd "$TASK_TMP/globset-docs/single"
    run_isolated_rg --sort path --files --glob '*.rs' > "$TASK_TMP/globset-doc-one-expected"
    run_isolated_gg --sort path --files --glob '*.rs' > "$TASK_TMP/globset-doc-one-actual"
    printf '%s\n' 'foo.rs' 'foo/bar.rs' > "$TASK_TMP/globset-doc-one-known"
    compare_file_list_set globset-doc-one "$TASK_TMP/globset-doc-one-expected" \
        "$TASK_TMP/globset-doc-one-actual" "$TASK_TMP/globset-doc-one-known"
)

(
    cd "$TASK_TMP/globset-docs/multiple"
    run_isolated_rg --sort path --files --glob '*.rs' --glob 'src/lib.rs' --glob 'src/**/foo.rs' \
        > "$TASK_TMP/globset-doc-multiple-expected"
    run_isolated_gg --sort path --files --glob '*.rs' --glob 'src/lib.rs' --glob 'src/**/foo.rs' \
        > "$TASK_TMP/globset-doc-multiple-actual"
    printf '%s\n' 'src/bar/baz/foo.rs' 'src/lib.rs' > "$TASK_TMP/globset-doc-multiple-known"
    compare_file_list_set globset-doc-multiple "$TASK_TMP/globset-doc-multiple-expected" \
        "$TASK_TMP/globset-doc-multiple-actual" "$TASK_TMP/globset-doc-multiple-known"
)

# Ported from ignore::default_types::default_types_are_sorted and
# default_types_aliases_are_sorted through exact public type-list parity.
run_isolated_rg --type-list > "$TASK_TMP/types-rg"
run_isolated_gg --type-list > "$TASK_TMP/types-gg"
diff -u "$TASK_TMP/types-rg" "$TASK_TMP/types-gg"
LC_ALL=C sort -c -t ':' -k1,1 "$TASK_TMP/types-gg"
run_isolated_rg --type-add 'zeta:*.z' --type-add 'zeta:*.a' \
    --type-add 'alpha:*.z' --type-add 'alpha:*.a' --type-list \
    > "$TASK_TMP/types-custom-rg"
run_isolated_gg --type-add 'zeta:*.z' --type-add 'zeta:*.a' \
    --type-add 'alpha:*.z' --type-add 'alpha:*.a' --type-list \
    > "$TASK_TMP/types-custom-gg"
diff -u "$TASK_TMP/types-custom-rg" "$TASK_TMP/types-custom-gg"
"$TASK_TMP/gg" --type-list > "$TASK_TMP/actual"
rg -q '^python: \*\.py, \*\.pyi$' "$TASK_TMP/actual" || { printf 'expected --type-list to show the complete Python type\n' >&2; exit 1; }
rg -q '^rust: \*\.rs$' "$TASK_TMP/actual" || { printf 'expected --type-list to show the Rust type\n' >&2; exit 1; }

set +e
"$TASK_TMP/gg" --type-clear rust -t rust Sherlock "$TASK_TMP/filetypes-lang" > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected selecting a cleared type to fail, got %s\n' "$status" >&2; exit 1; }
rg -q 'unrecognized file type: rust' "$TASK_TMP/error" || { printf 'expected cleared-type diagnostic\n' >&2; exit 1; }

"$TASK_TMP/gg" --sort path -G '*.rs' Sherlock "$TASK_TMP/filetypes-lang" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/filetypes-lang/file.py:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --glob-not '*.rs' Sherlock "$TASK_TMP/filetypes-lang" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path -G '!*.py' Sherlock "$TASK_TMP/filetypes-lang" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --glob '*.html' Sherlock "$TASK_TMP/glob-case" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/glob-case/file.html:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --iglob '*.html' Sherlock "$TASK_TMP/glob-case" > "$TASK_TMP/actual"
printf '%s\n' "$TASK_TMP/glob-case/file.HTML:Sherlock" "$TASK_TMP/glob-case/file.html:Sherlock" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sort path --glob-case-insensitive --glob '*.html' Sherlock "$TASK_TMP/glob-case" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_iglob, including separate/equal forms with a leading dash.
mkdir -p "$TASK_TMP/iglob-forms"
: > "$TASK_TMP/iglob-forms/-foo.special"
: > "$TASK_TMP/iglob-forms/-FOO.SPECIAL"
: > "$TASK_TMP/iglob-forms/unrelated.txt"
printf '%s\n' '-FOO.SPECIAL' '-foo.special' > "$TASK_TMP/iglob-forms-known"
printf '%s\n' '-FOO.SPECIAL' '-foo.special' 'unrelated.txt' > "$TASK_TMP/iglob-default-known"
(
    cd "$TASK_TMP/iglob-forms"
    run_isolated_rg --sort path --files > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files > "$TASK_TMP/actual"
    compare_file_list_set iglob-default "$TASK_TMP/expected" "$TASK_TMP/actual" \
        "$TASK_TMP/iglob-default-known"
    for iglob_option in '--iglob -foo.special' '--iglob=-foo.special'; do
        read -r -a iglob_args <<< "$iglob_option"
        run_isolated_rg --sort path --files "${iglob_args[@]}" > "$TASK_TMP/expected"
        run_isolated_gg --sort path --files "${iglob_args[@]}" > "$TASK_TMP/actual"
        compare_file_list_set iglob-leading-dash "$TASK_TMP/expected" \
            "$TASK_TMP/actual" "$TASK_TMP/iglob-forms-known"
    done
)

# Ported from flags::defs::{test_glob, test_glob_case_insensitive, test_glob_not}.
(
    cd "$TASK_TMP/glob-case"
    for glob_option in '--glob *.html' '--glob=*.html' '-g *.html' '-g*.html'; do
        read -r -a glob_args <<< "$glob_option"
        run_isolated_rg --sort path --files "${glob_args[@]}" > "$TASK_TMP/expected"
        run_isolated_gg --sort path --files "${glob_args[@]}" > "$TASK_TMP/actual"
        diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    done
    for glob_option in '--glob -glob.special' '--glob=-glob.special' '-g -glob.special' '-g-glob.special'; do
        read -r -a glob_args <<< "$glob_option"
        run_isolated_rg --sort path --files "${glob_args[@]}" > "$TASK_TMP/expected"
        run_isolated_gg --sort path --files "${glob_args[@]}" > "$TASK_TMP/actual"
        printf '%s\n' '-glob.special' > "$TASK_TMP/glob-leading-dash-expected"
        diff -u "$TASK_TMP/glob-leading-dash-expected" "$TASK_TMP/actual"
        diff -u "$TASK_TMP/glob-leading-dash-expected" "$TASK_TMP/expected"
    done
    run_isolated_rg --sort path --files --glob-case-insensitive --glob '*.html' \
        --no-glob-case-insensitive > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --glob-case-insensitive --glob '*.html' \
        --no-glob-case-insensitive > "$TASK_TMP/actual"
    printf '%s\n' 'file.html' > "$TASK_TMP/glob-sensitive-expected"
    diff -u "$TASK_TMP/glob-sensitive-expected" "$TASK_TMP/actual"
    diff -u "$TASK_TMP/glob-sensitive-expected" "$TASK_TMP/expected"
    run_isolated_rg --sort path --files --no-glob-case-insensitive \
        --glob-case-insensitive --glob '*.html' > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --no-glob-case-insensitive \
        --glob-case-insensitive --glob '*.html' > "$TASK_TMP/actual"
    printf '%s\n' 'file.HTML' 'file.html' > "$TASK_TMP/glob-insensitive-expected"
    diff -u "$TASK_TMP/glob-insensitive-expected" "$TASK_TMP/actual"
    diff -u "$TASK_TMP/glob-insensitive-expected" "$TASK_TMP/expected"

    for glob_option in '--glob-not *.html' '--glob-not=*.html' '-G *.html' '-G*.html'; do
        read -r -a glob_args <<< "$glob_option"
        run_isolated_rg --sort path --files "${glob_args[@]}" > "$TASK_TMP/expected"
        run_isolated_gg --sort path --files "${glob_args[@]}" > "$TASK_TMP/actual"
        printf '%s\n' '-glob.special' 'file.HTML' > "$TASK_TMP/glob-not-html-expected"
        diff -u "$TASK_TMP/glob-not-html-expected" "$TASK_TMP/actual"
        diff -u "$TASK_TMP/glob-not-html-expected" "$TASK_TMP/expected"
    done
    for glob_option in '--glob-not -glob.special' '--glob-not=-glob.special' \
        '-G -glob.special' '-G-glob.special'; do
        read -r -a glob_args <<< "$glob_option"
        run_isolated_rg --sort path --files "${glob_args[@]}" > "$TASK_TMP/expected"
        run_isolated_gg --sort path --files "${glob_args[@]}" > "$TASK_TMP/actual"
        printf '%s\n' 'file.HTML' 'file.html' > "$TASK_TMP/glob-not-leading-dash-expected"
        diff -u "$TASK_TMP/glob-not-leading-dash-expected" "$TASK_TMP/actual"
        diff -u "$TASK_TMP/glob-not-leading-dash-expected" "$TASK_TMP/expected"
    done
    run_isolated_rg --sort path --files --glob-not='!file.html' > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files --glob-not='!file.html' > "$TASK_TMP/actual"
    printf '%s\n' 'file.html' > "$TASK_TMP/glob-not-negated-value-expected"
    diff -u "$TASK_TMP/glob-not-negated-value-expected" "$TASK_TMP/actual"
    diff -u "$TASK_TMP/glob-not-negated-value-expected" "$TASK_TMP/expected"

    run_isolated_rg --sort path --files -G'*.HTML' -gfile.HTML -Gfile.html > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files -G'*.HTML' -gfile.HTML -Gfile.html > "$TASK_TMP/actual"
    printf '%s\n' 'file.HTML' > "$TASK_TMP/glob-not-order-expected"
    diff -u "$TASK_TMP/glob-not-order-expected" "$TASK_TMP/actual"
    diff -u "$TASK_TMP/glob-not-order-expected" "$TASK_TMP/expected"
    run_isolated_rg --sort path --files -g -glob.special -G file.HTML -g file.html > "$TASK_TMP/expected"
    run_isolated_gg --sort path --files -g -glob.special -G file.HTML -g file.html > "$TASK_TMP/actual"
    printf '%s\n' '-glob.special' 'file.html' > "$TASK_TMP/glob-order-expected"
    diff -u "$TASK_TMP/glob-order-expected" "$TASK_TMP/actual"
    diff -u "$TASK_TMP/glob-order-expected" "$TASK_TMP/expected"
)

# Ported from ignore::overrides::tests::{empty, simple, only_ignores,
# precedence, gitignore, allow_directories, case_insensitive,
# default_case_sensitive} through the public CLI.
(
    cd "$JJ_TMP/overrides-api-patterns"
    printf 'a.bar\na.bar.foo\na.foo\na.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-empty 0 --sort path --files
    compare_file_list_set upstream-overrides-empty \
        "$TASK_TMP/upstream-overrides-empty-rg" \
        "$TASK_TMP/upstream-overrides-empty-gg" "$TASK_TMP/expected-known"

    printf 'a.bar.foo\na.foo\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-simple 0 \
        --sort path --files --glob '*.foo' --glob '!*.bar'
    compare_file_list_set upstream-overrides-simple \
        "$TASK_TMP/upstream-overrides-simple-rg" \
        "$TASK_TMP/upstream-overrides-simple-gg" "$TASK_TMP/expected-known"

    printf 'a.bar.foo\na.foo\na.rs\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-only-ignores 0 \
        --sort path --files --glob '!*.bar'
    compare_file_list_set upstream-overrides-only-ignores \
        "$TASK_TMP/upstream-overrides-only-ignores-rg" \
        "$TASK_TMP/upstream-overrides-only-ignores-gg" "$TASK_TMP/expected-known"

    printf 'a.foo\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-precedence 0 \
        --sort path --files --glob '*.foo' --glob '!*.bar.foo'
    compare_file_list_set upstream-overrides-precedence \
        "$TASK_TMP/upstream-overrides-precedence-rg" \
        "$TASK_TMP/upstream-overrides-precedence-gg" "$TASK_TMP/expected-known"
)

(
    cd "$JJ_TMP/overrides-api-gitignore"
    printf 'bar/lib.rs\nbaz/a\nbaz/nested/b\nfoo\n' \
        > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-gitignore 0 \
        --sort path --files --glob '/foo' --glob 'bar/*.rs' --glob 'baz/**'
    compare_file_list_set upstream-overrides-gitignore \
        "$TASK_TMP/upstream-overrides-gitignore-rg" \
        "$TASK_TMP/upstream-overrides-gitignore-gg" "$TASK_TMP/expected-known"
)

(
    cd "$JJ_TMP/overrides-api-directories"
    printf 'foo.rs\nfoo/child.rs\nsrc/foo.rs\nsrc/foo/child.rs\n' \
        > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-allow-directories 0 \
        --sort path --files --glob '*.rs'
    compare_file_list_set upstream-overrides-allow-directories \
        "$TASK_TMP/upstream-overrides-allow-directories-rg" \
        "$TASK_TMP/upstream-overrides-allow-directories-gg" "$TASK_TMP/expected-known"
)

(
    cd "$TASK_TMP/glob-case"
    printf 'file.html\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-default-case-sensitive 0 \
        --no-ignore-parent --sort path --files --glob '*.html'
    compare_file_list_set upstream-overrides-default-case-sensitive \
        "$TASK_TMP/upstream-overrides-default-case-sensitive-rg" \
        "$TASK_TMP/upstream-overrides-default-case-sensitive-gg" "$TASK_TMP/expected-known"

    printf 'file.HTML\nfile.html\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-overrides-case-insensitive 0 \
        --no-ignore-parent --sort path --files --glob-case-insensitive --glob '*.html'
    compare_file_list_set upstream-overrides-case-insensitive \
        "$TASK_TMP/upstream-overrides-case-insensitive-rg" \
        "$TASK_TMP/upstream-overrides-case-insensitive-gg" "$TASK_TMP/expected-known"
)

"$TASK_TMP/gg" --sort accessed --files "$TASK_TMP/sort-accessed" > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<EOF
$TASK_TMP/sort-accessed/a
$TASK_TMP/sort-accessed/dir/c
$TASK_TMP/sort-accessed/b
$TASK_TMP/sort-accessed/dir/d
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --sortr accessed --files "$TASK_TMP/sort-accessed" > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<EOF
$TASK_TMP/sort-accessed/dir/d
$TASK_TMP/sort-accessed/b
$TASK_TMP/sort-accessed/dir/c
$TASK_TMP/sort-accessed/a
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/null-files"
    "$TASK_TMP/gg" --null --count Sherlock > "$TASK_TMP/actual"
    printf 'sherlock\0%s\n' '2' > "$TASK_TMP/expected"
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" --null -C1 Sherlock > "$TASK_TMP/actual"
    printf 'sherlock\0Sherlock\nsherlock\0Holmes\nsherlock\0Sherlock\n' > "$TASK_TMP/expected"
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

# Compare the CLI's NUL path separator with ripgrep; the Goose internal API test
# separately covers the arbitrary-byte `Z` terminator from standard::tests::path_terminator.
run_isolated_rg --null -H --no-heading --no-line-number Watson \
    "$TASK_TMP/printer-sherlock.txt" > "$TASK_TMP/path-terminator-rg"
run_isolated_gg --null -H --no-heading --no-line-number Watson \
    "$TASK_TMP/printer-sherlock.txt" > "$TASK_TMP/path-terminator-gg"
diff -a -u "$TASK_TMP/path-terminator-rg" "$TASK_TMP/path-terminator-gg"

# Port standard::tests::per_match_multi_line2 through multiline CLI output.
# Its two matches do not overlap, so both CLIs should emit the same four lines.
run_isolated_rg -U --line-number --column \
    '(?s)Watson.+?(Holmeses|clearly)' "$TASK_TMP/printer-sherlock.txt" \
    > "$TASK_TMP/per-match-multiline2-rg"
run_isolated_gg -U --line-number --column \
    '(?s)Watson.+?(Holmeses|clearly)' "$TASK_TMP/printer-sherlock.txt" \
    > "$TASK_TMP/per-match-multiline2-gg"
diff -a -u "$TASK_TMP/per-match-multiline2-rg" "$TASK_TMP/per-match-multiline2-gg"

mkdir -p "$TASK_TMP/parent-ignore/testdir/sub/sub2" "$TASK_TMP/git-boundary/foo/.git" \
    "$TASK_TMP/git-boundary/foo/bar" "$TASK_TMP/git-file-boundary/foo/bar" "$TASK_TMP/invalid-glob"
printf '/testdir/sub/sub2/\n' > "$TASK_TMP/parent-ignore/.ignore"
: > "$TASK_TMP/parent-ignore/testdir/sub/sub2/hidden.txt"
printf 'sherlock\n' > "$TASK_TMP/git-boundary/.gitignore"
printf 'Sherlock\n' > "$TASK_TMP/git-boundary/foo/bar/sherlock"
printf 'sherlock\n' > "$TASK_TMP/git-file-boundary/.gitignore"
: > "$TASK_TMP/git-file-boundary/foo/.git"
printf 'Sherlock\n' > "$TASK_TMP/git-file-boundary/foo/bar/sherlock"
: > "$TASK_TMP/invalid-glob/[abc"
: > "$TASK_TMP/invalid-glob/visible.txt"
(
    cd "$TASK_TMP/parent-ignore/testdir"
    if "$TASK_TMP/gg" --files > "$TASK_TMP/actual"; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected parent ignore to exclude every file, got exit %s and output:\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
)
(
    cd "$TASK_TMP/git-boundary/foo/bar"
    "$TASK_TMP/gg" Sherlock > "$TASK_TMP/actual"
    printf 'sherlock:Sherlock\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP/git-file-boundary/foo/bar"
    "$TASK_TMP/gg" Sherlock > "$TASK_TMP/actual"
    printf 'sherlock:Sherlock\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP/invalid-glob"
    if "$TASK_TMP/gg" --files -g '[abc' > "$TASK_TMP/actual" 2>&1; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 2 ]] || {
        printf 'expected an unclosed glob class to exit 2, got %s\n' "$status" >&2
        exit 1
    }
    if run_isolated_rg --files -g '{foo' > "$TASK_TMP/expected" 2> "$TASK_TMP/expected-warning"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --files -g '{foo' > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-warning"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq 2 && "$gg_status" -eq 2 ]] || {
        printf 'expected unmatched alternate globs to match ripgrep status 2, got rg=%s gg=%s\n' "$rg_status" "$gg_status" >&2
        exit 1
    }
    sed 's/^rg: //' "$TASK_TMP/expected-warning" > "$TASK_TMP/expected-warning-normalized"
    sed 's/^grip\/gg: //' "$TASK_TMP/actual-warning" > "$TASK_TMP/actual-warning-normalized"
    diff -u "$TASK_TMP/expected-warning-normalized" "$TASK_TMP/actual-warning-normalized"
)

"$TASK_TMP/gg" --no-mmap -F Needle alpha.txt > "$TASK_TMP/actual"
printf 'Needle three\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --mmap --text -n -F Needle binary-with-match.txt > "$TASK_TMP/actual"
printf '1:prefix\000Needle after nul\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/data"
    for pattern in '\x00' 'a\x00' '\x00b' 'a\x00b' '\x00|ab' 'ab|\x00' \
        '\x00?' '(\x00)' '[\x00]' '\u0000' '\u{0}'; do
        for runner in run_isolated_rg run_isolated_gg; do
            if "$runner" --with-filename "$pattern" nul-pattern.txt > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
                status=0
            else
                status=$?
            fi
            [[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" ]] || {
                printf 'expected %s to reject NUL-requiring pattern %s with status 2, got %s\n' \
                    "$runner" "$pattern" "$status" >&2
                exit 1
            }
            rg -iq 'NUL byte' "$TASK_TMP/error" || {
                printf '%s rejected NUL-pattern case for an unrelated reason: %s\n' \
                    "$runner" "$pattern" >&2
                exit 1
            }
        done
    done
    if run_isolated_rg --with-filename '[^[^\x00]]' nul-pattern.txt \
        > "$TASK_TMP/nested-class-rg" 2> "$TASK_TMP/nested-class-rg-error"; then
        nested_rg_status=0
    else
        nested_rg_status=$?
    fi
    if run_isolated_gg --with-filename '[^[^\x00]]' nul-pattern.txt \
        > "$TASK_TMP/nested-class-gg" 2> "$TASK_TMP/nested-class-gg-error"; then
        nested_gg_status=0
    else
        nested_gg_status=$?
    fi
    [[ "$nested_rg_status" -eq 2 && "$nested_gg_status" -eq 2 \
        && ! -s "$TASK_TMP/nested-class-rg" && ! -s "$TASK_TMP/nested-class-gg" ]] || {
        printf 'expected both programs to reject the nested NUL class, got rg=%s gg=%s\n' \
            "$nested_rg_status" "$nested_gg_status" >&2
        exit 1
    }
    rg -iq 'NUL byte' "$TASK_TMP/nested-class-rg-error"
    rg -iq 'NUL byte' "$TASK_TMP/nested-class-gg-error"
    "$TASK_TMP/gg" --with-filename -a 'foo\x00?' nul-pattern.txt > "$TASK_TMP/actual"
    printf 'nul-pattern.txt:foo\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    run_isolated_rg '[^\x00]' nul-class.txt > "$TASK_TMP/expected"
    run_isolated_gg '[^\x00]' nul-class.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    run_isolated_rg '[\x00a]' nul-class.txt > "$TASK_TMP/expected"
    run_isolated_gg '[\x00a]' nul-class.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

# Ported from flags::defs::test_path_separator: byte escapes, reset ordering, and invalid widths.
"$TASK_TMP/gg" -F separator --path-separator Z pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-rootZfooZbar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd pathsep-root
    "$TASK_TMP/gg" -F separator --path-separator Z > "$TASK_TMP/actual"
    printf 'fooZbar:separator hit\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

"$TASK_TMP/gg" -F separator pathsep-root --path-separator=Y > "$TASK_TMP/actual"
printf 'pathsep-rootYfooYbar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F separator --path-separator '' pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-root/foo/bar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F separator --path-separator '\0' pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-root\0foo\0bar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F separator --path-separator '\x00' pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-root\0foo\0bar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F separator --path-separator '\0' --path-separator=/ pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-root/foo/bar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F separator --path-separator '\\' pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-root\\foo\\bar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F separator --path-separator '\' pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-root\\foo\\bar:separator hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -l -F separator --path-separator=Y pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-rootYfooYbar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -c -F separator --path-separator=Y pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-rootYfooYbar:1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -F separator --path-separator=Y pathsep-root > "$TASK_TMP/actual"
printf 'pathsep-rootYfooYbar:separator\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

if "$TASK_TMP/gg" -F separator --path-separator multiple pathsep-root > "$TASK_TMP/actual" 2>&1; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 2 ]] || { printf 'expected multi-byte path separator exit 2, got %s\n' "$status" >&2; exit 1; }

if "$TASK_TMP/gg" -F separator --path-separator '\\x00' pathsep-root > "$TASK_TMP/actual" 2>&1; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 2 ]] || { printf 'expected escaped multi-byte path separator exit 2, got %s\n' "$status" >&2; exit 1; }

separator_escape='\a'
rg_status=0
gg_status=0
if rg --path-separator "$separator_escape" --files pathsep-root \
    > "$TASK_TMP/pathsep-unknown-escape-rg" 2> "$TASK_TMP/pathsep-unknown-escape-rg-error"; then
    rg_status=0
else
    rg_status=$?
fi
if "$TASK_TMP/gg" --path-separator "$separator_escape" --files pathsep-root \
    > "$TASK_TMP/pathsep-unknown-escape-gg" 2> "$TASK_TMP/pathsep-unknown-escape-gg-error"; then
    gg_status=0
else
    gg_status=$?
fi
[[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
    printf 'expected unknown path separator escape to exit 2; got rg=%s gg=%s\n' \
        "$rg_status" "$gg_status" >&2
    exit 1
}
sed -E 's/^[^:]+: //' "$TASK_TMP/pathsep-unknown-escape-rg-error" \
    > "$TASK_TMP/pathsep-unknown-escape-rg-normalized"
sed -E 's/^[^:]+: //' "$TASK_TMP/pathsep-unknown-escape-gg-error" \
    > "$TASK_TMP/pathsep-unknown-escape-gg-normalized"
diff -u "$TASK_TMP/pathsep-unknown-escape-rg-normalized" \
    "$TASK_TMP/pathsep-unknown-escape-gg-normalized"

"$TASK_TMP/gg" -i -n needle . > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
./alpha.txt:2:Needle three
./alpha.txt:3:needle four
./sub/beta.txt:1:needle nested
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf 'needle prefix\nmiddle needle\nneedle\nplain needle tail\n' > anchors.txt
printf 'prefix \002\001\001\001\001\001\001\001needle\n' >> anchors.txt
printf '\n^needle$\nNEEDLE\n' >> anchors.txt
printf 'foo\nfoo\n' > absolute-start.txt
printf '\n\ntest\n' > color-empty-match.txt
printf 'Sherlock\n' > color-style.txt
printf 'foo\nbar\n' > color-context-path.txt
printf 'x Sherlock\n' > column-option.txt

# Port the pinned flags::defs::test_column parser cases through the public CLI.
for column_flags in '' '--column' '--column --no-column' '--no-column --column'; do
    # Intentional word splitting: these are fixed CLI flag sequences.
    # shellcheck disable=SC2086
    run_isolated_rg --no-heading --no-filename -n $column_flags Sherlock column-option.txt > "$TASK_TMP/expected"
    # shellcheck disable=SC2086
    run_isolated_gg --no-heading --no-filename -n $column_flags Sherlock column-option.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

# Port flags::defs::test_color: accepted modes, repeated-option precedence,
# and invalid values. Compare visible color output with ripgrep in the same
# redirected-stdout environment (so auto mode is non-coloring).
for color_mode in never auto always ansi; do
    run_isolated_rg -H --no-heading --no-line-number --colors=match:none \
        --color "$color_mode" Sherlock color-style.txt > "$TASK_TMP/expected"
    run_isolated_gg -H --no-heading --no-line-number --colors=match:none \
        --color "$color_mode" Sherlock color-style.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done
run_isolated_rg -H --no-heading --no-line-number --colors=match:none \
    --color always --color never Sherlock color-style.txt > "$TASK_TMP/expected"
run_isolated_gg -H --no-heading --no-line-number --colors=match:none \
    --color always --color never Sherlock color-style.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg -H --no-heading --no-line-number --colors=match:none \
    --color never --color always Sherlock color-style.txt > "$TASK_TMP/expected"
run_isolated_gg -H --no-heading --no-line-number --colors=match:none \
    --color never --color always Sherlock color-style.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg -H --no-heading --no-line-number --colors=match:none \
    --color=never Sherlock color-style.txt > "$TASK_TMP/expected"
run_isolated_gg -H --no-heading --no-line-number --colors=match:none \
    --color=never Sherlock color-style.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
for invalid_color in foofoo Always; do
    rg_status=0
    gg_status=0
    if run_isolated_rg --color "$invalid_color" Sherlock color-style.txt \
        > /dev/null 2> "$TASK_TMP/rg-color-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --color "$invalid_color" Sherlock color-style.txt \
        > /dev/null 2> "$TASK_TMP/gg-color-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
        printf 'expected invalid --color %q to exit 2; got rg=%s gg=%s\n' \
            "$invalid_color" "$rg_status" "$gg_status" >&2
        exit 1
    }
done

# Port flags::defs::test_colors: all source-case specifications are accepted
# in order and can be combined, even when rendering is disabled.
for color_specs in '' \
    '--colors match:fg:magenta' \
    '--colors match:fg:magenta --colors line:bg:yellow' \
    '--colors highlight:bg:240' \
    '--colors match:fg:magenta --colors highlight:bg:blue'; do
    # Intentional word splitting: these are fixed CLI option/value pairs.
    # shellcheck disable=SC2086
    run_isolated_rg --color never --no-heading --no-filename $color_specs \
        Sherlock color-style.txt > "$TASK_TMP/expected"
    # shellcheck disable=SC2086
    run_isolated_gg --color never --no-heading --no-filename $color_specs \
        Sherlock color-style.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

# Port ripgrep's standard printer color behavior, including default path,
# line-number and match styles plus custom foreground/background/style specs.
for color_case in \
    'default|--color always -H -n --column Sherlock color-style.txt' \
    'user-color-spec-doc|--color always -H --no-heading --no-line-number --colors path:fg:blue --colors match:bg:0xff,0x7f,0x00 Sherlock color-style.txt' \
    'custom|--color always -H -n --column --colors path:fg:cyan --colors line:fg:yellow --colors column:fg:0x8a --colors match:fg:0xFF,0x7f,0 --colors match:bg:blue --colors match:style:italic Sherlock color-style.txt' \
    'highlight|--color always --no-heading --no-filename --colors highlight:bg:240 --colors match:fg:white Sherlock color-style.txt' \
    'only-matching|--color always --only-matching -H -n --column --colors path:fg:blue --colors line:fg:green --colors column:fg:red --colors match:fg:yellow --colors match:style:underline Sherlock color-style.txt' \
    'intense|--color always --no-heading --no-filename --colors match:fg:blue --colors match:style:intense Sherlock color-style.txt' \
    'style-reset|--color always --no-heading --no-filename --colors match:style:nobold --colors match:style:intense --colors match:style:nointense --colors match:style:underline --colors match:style:nounderline --colors match:style:italic --colors match:style:noitalic Sherlock color-style.txt' \
    'path-none|--color always -H --no-heading --no-line-number --colors path:none --colors match:none Sherlock color-style.txt' \
    'line-none|--color always -n --colors line:none --colors match:none Sherlock color-style.txt' \
    'context-highlight|--color always --no-filename --no-heading -A1 --colors highlight:bg:240 foo color-context-path.txt'; do
    color_args=${color_case#*|}
    # Intentional word splitting: each case contains a fixed CLI argument list.
    # shellcheck disable=SC2086
    run_isolated_rg $color_args > "$TASK_TMP/expected"
    # shellcheck disable=SC2086
    run_isolated_gg $color_args > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

for invalid_color_spec in 'color:fg:red' 'line:fg:orange' 'match:what:red' 'path:fg:1,2' 'path:fg' 'line:fg:red:extra'; do
    rg_status=0
    gg_status=0
    if run_isolated_rg --colors "$invalid_color_spec" Sherlock color-style.txt \
        > /dev/null 2> "$TASK_TMP/rg-color-spec-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --colors "$invalid_color_spec" Sherlock color-style.txt \
        > /dev/null 2> "$TASK_TMP/gg-color-spec-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
        printf 'expected invalid --colors %q to exit 2; got rg=%s gg=%s\n' \
            "$invalid_color_spec" "$rg_status" "$gg_status" >&2
        exit 1
    }
    diff -u "$TASK_TMP/rg-color-spec-error" "$TASK_TMP/gg-color-spec-error"
done

python3 "$ROOT/tests/test_color_terminal.py" "$(command -v rg)" "$TASK_TMP/gg" \
    "$TASK_TMP/data/color-style.txt" "$TASK_TMP/isolated-home"

mkdir -p parent-tree
printf 'parent-tree/parent-ignored.txt\n' > .gitignore
printf 'needle ignored by parent rule\n' > parent-tree/parent-ignored.txt
printf 'needle visible under parent rule\n' > parent-tree/visible.txt
"$TASK_TMP/gg" -n needle parent-tree | LC_ALL=C sort > "$TASK_TMP/actual"
rg --no-heading -n -- needle parent-tree | LC_ALL=C sort > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_fixed_strings, including both option orders.
"$TASK_TMP/gg" -F -c 'a+b' literal.txt > "$TASK_TMP/actual"
printf '2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-filename -F --no-fixed-strings 'a+b' literal.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-filename -F --no-fixed-strings 'a+b' literal.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-filename --no-fixed-strings -F 'a+b' literal.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-filename --no-fixed-strings -F 'a+b' literal.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Fixed-string search must resume after each match and preserve case behavior.
run_isolated_rg --no-heading --no-filename --fixed-strings --only-matching \
    needle ../fixed-search-offsets.txt > "$TASK_TMP/expected"
run_isolated_gg --no-heading --no-filename --fixed-strings --only-matching \
    needle ../fixed-search-offsets.txt > "$TASK_TMP/actual"
printf 'needle\nneedle\nneedle\nneedle\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg --no-heading --no-filename --fixed-strings --ignore-case --only-matching \
    needle ../fixed-search-offsets.txt > "$TASK_TMP/expected"
run_isolated_gg --no-heading --no-filename --fixed-strings --ignore-case --only-matching \
    needle ../fixed-search-offsets.txt > "$TASK_TMP/actual"
printf 'needle\nneedle\nneedle\nneedle\nNEEDLE\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg --no-heading --no-filename --fixed-strings --word-regexp --only-matching \
    needle ../fixed-search-offsets.txt > "$TASK_TMP/expected"
run_isolated_gg --no-heading --no-filename --fixed-strings --word-regexp --only-matching \
    needle ../fixed-search-offsets.txt > "$TASK_TMP/actual"
printf 'needle\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_generate, including generation-mode precedence.
for generation_case in \
    'man|^\.TH GG 1$' \
    'complete-bash|^complete -F _gg gg$' \
    'complete-zsh|^#compdef gg$' \
    'complete-fish|^complete -c gg' \
    'complete-powershell|^Register-ArgumentCompleter' \
    'complete-nushell|^export extern "gg"'; do
    generation_kind=${generation_case%%|*}
    generation_marker=${generation_case#*|}
    "$TASK_TMP/gg" --generate "$generation_kind" > "$TASK_TMP/generated"
    rg -q -- "$generation_marker" "$TASK_TMP/generated"
    case "$generation_kind" in
        complete-bash) bash -n "$TASK_TMP/generated" ;;
        complete-zsh) if [[ -x /usr/bin/zsh ]]; then /usr/bin/zsh -n "$TASK_TMP/generated"; fi ;;
        complete-fish) if [[ -x /usr/bin/fish ]]; then /usr/bin/fish -n "$TASK_TMP/generated"; fi ;;
    esac
    case "$generation_kind" in
        complete-bash|complete-zsh|complete-powershell)
            rg -q -- '--in0' "$TASK_TMP/generated"
            rg -q -- '--no-include-zero' "$TASK_TMP/generated"
            rg -q -- '--no-invert-match' "$TASK_TMP/generated"
            rg -q -- '--no-multiline-dotall' "$TASK_TMP/generated"
            rg -q -- '--no-stats' "$TASK_TMP/generated"
            rg -q -- '--no-text' "$TASK_TMP/generated"
            rg -q -- '--stop-on-nonmatch' "$TASK_TMP/generated"
            rg -q -- '--threads' "$TASK_TMP/generated"
            rg -q -- '-j' "$TASK_TMP/generated"
            rg -q -- '--no-sort-files' "$TASK_TMP/generated"
            rg -q -- '-V' "$TASK_TMP/generated"
            rg -q -- '-I' "$TASK_TMP/generated"
            rg -q -- '--pretty' "$TASK_TMP/generated"
            rg -q -- '--regex-size-limit' "$TASK_TMP/generated"
            ;;
        complete-fish)
            rg -q -- '-l in0 ' "$TASK_TMP/generated"
            rg -q -- '-l no-include-zero ' "$TASK_TMP/generated"
            rg -q -- '-l no-invert-match ' "$TASK_TMP/generated"
            rg -q -- '-l no-multiline-dotall ' "$TASK_TMP/generated"
            rg -q -- '-l no-stats ' "$TASK_TMP/generated"
            rg -q -- '-l no-text ' "$TASK_TMP/generated"
            rg -q -- '-l stop-on-nonmatch ' "$TASK_TMP/generated"
            rg -q -- '-s j -l threads ' "$TASK_TMP/generated"
            rg -q -- '-l no-sort-files ' "$TASK_TMP/generated"
            rg -q -- '-s V ' "$TASK_TMP/generated"
            rg -q -- '-s H -l with-filename ' "$TASK_TMP/generated"
            rg -q -- '-s I -l no-filename ' "$TASK_TMP/generated"
            rg -q -- '-l pretty ' "$TASK_TMP/generated"
            rg -q -- '-l regex-size-limit ' "$TASK_TMP/generated"
            ;;
        complete-nushell)
            rg -q -- '--in0: string' "$TASK_TMP/generated"
            rg -q -- '--no-include-zero' "$TASK_TMP/generated"
            rg -q -- '--no-invert-match' "$TASK_TMP/generated"
            rg -q -- '--no-multiline-dotall' "$TASK_TMP/generated"
            rg -q -- '--no-stats' "$TASK_TMP/generated"
            rg -q -- '--no-text' "$TASK_TMP/generated"
            rg -q -- '--stop-on-nonmatch' "$TASK_TMP/generated"
            rg -Fq -- '--threads(-j): int' "$TASK_TMP/generated"
            rg -q -- '--no-sort-files' "$TASK_TMP/generated"
            rg -Fq -- '--version(-V)' "$TASK_TMP/generated"
            rg -Fq -- '--with-filename(-H)' "$TASK_TMP/generated"
            rg -Fq -- '--no-filename(-I)' "$TASK_TMP/generated"
            rg -q -- '--pretty' "$TASK_TMP/generated"
            rg -q -- '--regex-size-limit' "$TASK_TMP/generated"
            ;;
    esac
    "$TASK_TMP/gg" "--generate=$generation_kind" > "$TASK_TMP/generated-equals"
    diff -u "$TASK_TMP/generated" "$TASK_TMP/generated-equals"
done
"$TASK_TMP/gg" --generate complete-bash --generate=man > "$TASK_TMP/generated-last"
"$TASK_TMP/gg" --generate man > "$TASK_TMP/generated-man"
diff -u "$TASK_TMP/generated-man" "$TASK_TMP/generated-last"

if "$TASK_TMP/gg" --generate unsupported > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
    printf 'expected an unsupported generation kind to fail\n' >&2
    exit 1
else
    status=$?
fi
[[ "$status" -eq 2 ]] || { printf 'expected unsupported generation status 2, got %s\n' "$status" >&2; exit 1; }
rg -q "choice 'unsupported' is unrecognized" "$TASK_TMP/error"

for later_mode in '-l' '--json --no-json'; do
    read -r -a mode_args <<< "$later_mode"
    if "$TASK_TMP/gg" --generate man "${mode_args[@]}" > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 2 ]] || { printf 'expected later mode to override generation, got status %s\n' "$status" >&2; exit 1; }
    rg -q 'a pattern is required' "$TASK_TMP/error"
done
printf 'Sherlock\n' > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --no-filename --json --no-json Sherlock "$TASK_TMP/glob-case/file.html" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_heading through forced-filename output.
mkdir -p "$TASK_TMP/heading-case"
printf 'Sherlock\n' > "$TASK_TMP/heading-case/alpha.txt"
printf 'Sherlock\n' > "$TASK_TMP/heading-case/beta.txt"
for heading_case in default enabled disabled enabled-then-disabled disabled-then-enabled; do
    heading_args=()
    case "$heading_case" in
        enabled) heading_args=(--heading) ;;
        disabled) heading_args=(--no-heading) ;;
        enabled-then-disabled) heading_args=(--heading --no-heading) ;;
        disabled-then-enabled) heading_args=(--no-heading --heading) ;;
    esac
    run_isolated_rg --threads 1 -H "${heading_args[@]}" Sherlock \
        "$TASK_TMP/heading-case/alpha.txt" "$TASK_TMP/heading-case/beta.txt" > "$TASK_TMP/expected"
    run_isolated_gg --threads 1 -H "${heading_args[@]}" Sherlock \
        "$TASK_TMP/heading-case/alpha.txt" "$TASK_TMP/heading-case/beta.txt" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

# Ported from flags::defs::test_hidden, including the short form and negation.
mkdir -p "$TASK_TMP/hidden-case/.inside"
printf 'Sherlock\n' > "$TASK_TMP/hidden-case/visible.txt"
printf 'Sherlock\n' > "$TASK_TMP/hidden-case/.hidden.txt"
printf 'Sherlock\n' > "$TASK_TMP/hidden-case/.inside/deep.txt"
for hidden_case in default enabled short enabled-then-disabled disabled-then-enabled; do
    hidden_args=()
    case "$hidden_case" in
        enabled) hidden_args=(--hidden) ;;
        short) hidden_args=(-.) ;;
        enabled-then-disabled) hidden_args=(-. --no-hidden) ;;
        disabled-then-enabled) hidden_args=(--no-hidden -.) ;;
    esac
    run_isolated_rg --threads 1 --no-heading "${hidden_args[@]}" Sherlock "$TASK_TMP/hidden-case" > "$TASK_TMP/expected"
    run_isolated_gg --threads 1 --no-heading "${hidden_args[@]}" Sherlock "$TASK_TMP/hidden-case" > "$TASK_TMP/actual"
    LC_ALL=C sort "$TASK_TMP/expected" > "$TASK_TMP/hidden-expected.sorted"
    LC_ALL=C sort "$TASK_TMP/actual" > "$TASK_TMP/hidden-actual.sorted"
    diff -u "$TASK_TMP/hidden-expected.sorted" "$TASK_TMP/hidden-actual.sorted"
done

# Ported from flags::defs::test_help: -h and --help differ, and the last wins.
run_isolated_rg -h > "$TASK_TMP/rg-help-short"
run_isolated_rg --help > "$TASK_TMP/rg-help-long"
if cmp -s "$TASK_TMP/rg-help-short" "$TASK_TMP/rg-help-long"; then
    printf 'ripgrep short and long help unexpectedly match\n' >&2
    exit 1
fi
run_isolated_gg -h > "$TASK_TMP/gg-help-short"
run_isolated_gg --help > "$TASK_TMP/gg-help-long"
if cmp -s "$TASK_TMP/gg-help-short" "$TASK_TMP/gg-help-long"; then
    printf 'gg short and long help unexpectedly match\n' >&2
    exit 1
fi
run_isolated_rg -h --help > "$TASK_TMP/rg-help-long-last"
run_isolated_gg -h --help > "$TASK_TMP/gg-help-long-last"
diff -u "$TASK_TMP/rg-help-long" "$TASK_TMP/rg-help-long-last" >/dev/null
diff -u "$TASK_TMP/gg-help-long" "$TASK_TMP/gg-help-long-last"
run_isolated_rg --help -h > "$TASK_TMP/rg-help-short-last"
run_isolated_gg --help -h > "$TASK_TMP/gg-help-short-last"
diff -u "$TASK_TMP/rg-help-short" "$TASK_TMP/rg-help-short-last" >/dev/null
diff -u "$TASK_TMP/gg-help-short" "$TASK_TMP/gg-help-short-last"

"$TASK_TMP/gg" -F -n aaab search-edges.txt > "$TASK_TMP/actual"
printf '1:aaaaab\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -n abcab search-edges.txt > "$TASK_TMP/actual"
printf '2:abcacabcab\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

set +e
"$TASK_TMP/gg" -n '^needle' anchors.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 0 ]] || { printf 'expected start-anchor search exit 0, got %s\n' "$status" >&2; exit 1; }
rg --no-heading -n -- '^needle' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --color ansi --colors path:none --colors line:none \
    --colors match:fg:red --colors match:style:nobold --line-number '^$' \
    color-empty-match.txt > "$TASK_TMP/actual"
printf '\033[0m1\033[0m:\n\033[0m2\033[0m:\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 -H --no-heading -N --colors=match:none --color=always \
    --hyperlink-format= foo color-context-path.txt > "$TASK_TMP/actual"
printf '\033[0m\033[35mcolor-context-path.txt\033[0m:foo\n\033[0m\033[35mcolor-context-path.txt\033[0m-bar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 -H --no-heading -N --colors=match:none --colors=path:none \
    --color=always --hyperlink-format none foo color-context-path.txt > "$TASK_TMP/actual"
printf '\033[0mcolor-context-path.txt\033[0m:foo\n\033[0mcolor-context-path.txt\033[0m-bar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -H --no-heading --color=auto --hyperlink-format=file foo color-context-path.txt > "$TASK_TMP/actual"
printf 'color-context-path.txt:foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -H --no-heading --color=never --hyperlink-format=file foo color-context-path.txt > "$TASK_TMP/actual"
printf 'color-context-path.txt:foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -H --no-heading --colors=path:none --colors=match:none \
    --color=always --hyperlink-format 'file://{path}' foo color-context-path.txt > "$TASK_TMP/actual"
printf '\033]8;;file://%s/color-context-path.txt\033\\\033[0mcolor-context-path.txt\033[0m\033]8;;\033\\:foo\n' \
    "$TASK_TMP/data" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -H --no-heading --colors=path:none --colors=match:none --color=always \
    --hyperlink-format=file foo color-context-path.txt > "$TASK_TMP/native-host-link"
"$TASK_TMP/gg" -H --no-heading --colors=path:none --colors=match:none --color=always \
    --hostname-bin="$TASK_TMP/missing-hostname-command" --hyperlink-format=file \
    foo color-context-path.txt > "$TASK_TMP/fallback-host-link"
diff -u "$TASK_TMP/native-host-link" "$TASK_TMP/fallback-host-link"

# The hostname helper is advisory. Whitespace-only output, non-zero exit, and
# over-capacity output must all fall back to the native hostname.
cat > "$TASK_TMP/hostname-fallback" <<'EOF'
#!/bin/sh
case "${GRIPGREP_TEST_HOSTNAME_MODE:-}" in
    whitespace) printf ' \t\r\n' ;;
    nonzero) printf 'partial-host\n'; exit 7 ;;
    overflow) printf '%4096s' x ;;
    stderr) printf 'hostname-command-stderr\n' >&2 ;;
    stdin) IFS= read -r value; printf '%s\n' "$value" ;;
    *) exit 9 ;;
esac
EOF
chmod +x "$TASK_TMP/hostname-fallback"
for hostname_failure in whitespace nonzero overflow; do
    GRIPGREP_TEST_HOSTNAME_MODE="$hostname_failure" "$TASK_TMP/gg" \
        -H --no-heading --colors=path:none --colors=match:none --color=always \
        --hostname-bin="$TASK_TMP/hostname-fallback" --hyperlink-format=file \
        foo color-context-path.txt > "$TASK_TMP/hostname-fallback-$hostname_failure"
    diff -u "$TASK_TMP/native-host-link" "$TASK_TMP/hostname-fallback-$hostname_failure"
done
GRIPGREP_TEST_HOSTNAME_MODE=stderr "$TASK_TMP/gg" \
    -H --no-heading --colors=path:none --colors=match:none --color=always \
    --hostname-bin="$TASK_TMP/hostname-fallback" --hyperlink-format=file \
    foo color-context-path.txt > "$TASK_TMP/hostname-stderr-fallback" \
    2> "$TASK_TMP/hostname-stderr-output"
diff -u "$TASK_TMP/native-host-link" "$TASK_TMP/hostname-stderr-fallback"
printf 'hostname-command-stderr\n' > "$TASK_TMP/expected-hostname-stderr"
diff -u "$TASK_TMP/expected-hostname-stderr" "$TASK_TMP/hostname-stderr-output"
printf 'must-not-reach-hostname\n' | GRIPGREP_TEST_HOSTNAME_MODE=stdin "$TASK_TMP/gg" \
    -H --no-heading --colors=path:none --colors=match:none --color=always \
    --hostname-bin="$TASK_TMP/hostname-fallback" --hyperlink-format=file \
    foo color-context-path.txt > "$TASK_TMP/hostname-stdin-fallback"
diff -u "$TASK_TMP/native-host-link" "$TASK_TMP/hostname-stdin-fallback"

"$TASK_TMP/gg" -H -n --no-heading --colors=path:none --colors=match:none \
    --color=always --hyperlink-format=file --hyperlink-format=grep+ \
    foo color-context-path.txt > "$TASK_TMP/actual"
printf '\033]8;;grep+://%s/color-context-path.txt:1\033\\\033[0mcolor-context-path.txt\033[0m\033]8;;\033\\:\033[0m\033[32m1\033[0m:foo\n' \
    "$TASK_TMP/data" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

hyperlink_aliases=(cursor default file 'grep+' kitty macvim none textmate vscode vscode-insiders vscodium zed)
printf '%s\n' "${hyperlink_aliases[@]}" > "$TASK_TMP/hyperlink-aliases"
LC_ALL=C sort "$TASK_TMP/hyperlink-aliases" > "$TASK_TMP/hyperlink-aliases-sorted"
diff -u "$TASK_TMP/hyperlink-aliases" "$TASK_TMP/hyperlink-aliases-sorted"
for hyperlink_alias in "${hyperlink_aliases[@]}"; do
    [[ "$hyperlink_alias" =~ ^[[:alnum:].+-]+$ ]]
    "$TASK_TMP/gg" --hyperlink-format="$hyperlink_alias" --version > /dev/null
done

for hyperlink_format in '' 'foo://{path}' 'foo://{path}/bar' 'f://{path}' \
    'f:{path}' 'f-+.:{path}' 'f42:{path}' '42:{path}' '+:{path}' \
    'F42:{path}' 'F42://foo{{bar}}{path}' \
    'foo://{host}/bar/{path}:{line}:{column}'; do
    "$TASK_TMP/gg" --hyperlink-format="$hyperlink_format" --version > /dev/null
done
expect_bad_hyperlink_format 'foo://bar' 'at least a {path} variable is required'
expect_bad_hyperlink_format 'foo://{line}' 'the {path} variable is required'
expect_bad_hyperlink_format 'foo://{path' 'unclosed variable'
expect_bad_hyperlink_format 'foo://{path}:{column}' 'no {line} variable is present'
expect_bad_hyperlink_format '{path}' 'valid URL scheme'
expect_bad_hyperlink_format ':{path}' 'valid URL scheme'
expect_bad_hyperlink_format 'f*:{path}' 'valid URL scheme'
expect_bad_hyperlink_format 'foo://{bar}' "invalid hyperlink format variable: 'bar'"
expect_bad_hyperlink_format 'foo://{}}bar}' "invalid hyperlink format variable: ''"
expect_bad_hyperlink_format 'foo://{b}}ar}' "invalid hyperlink format variable: 'b'"
expect_bad_hyperlink_format 'foo://{bar}}}' "invalid hyperlink format variable: 'bar'"
expect_bad_hyperlink_format 'foo://{{bar}' 'unopened variable'
expect_bad_hyperlink_format 'foo://{{{bar}' "invalid hyperlink format variable: 'bar'"
expect_bad_hyperlink_format 'foo://{b{{ar}' "invalid hyperlink format variable: 'b{{ar'"
expect_bad_hyperlink_format 'foo://{bar{{}' "invalid hyperlink format variable: 'bar{{'"

cat > "$TASK_TMP/hostname-bin" <<'EOF'
#!/bin/sh
printf ' fixture-host \n'
EOF
chmod +x "$TASK_TMP/hostname-bin"
"$TASK_TMP/gg" --hostname-bin "$TASK_TMP/hostname-bin" --version > /dev/null
"$TASK_TMP/gg" -H --no-heading --colors=path:none --colors=match:none \
    --color=always --hostname-bin="$TASK_TMP/hostname-bin" \
    --hyperlink-format='file://{host}{path}' foo color-context-path.txt > "$TASK_TMP/actual"
printf '\033]8;;file://fixture-host%s/color-context-path.txt\033\\\033[0mcolor-context-path.txt\033[0m\033]8;;\033\\:foo\n' \
    "$TASK_TMP/data" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -H --column --no-heading --colors=path:none --colors=match:none \
    --color=always --hostname-bin="$TASK_TMP/hostname-bin" \
    --hyperlink-format='foo://{host}/bar/{path}:{line}:{column}' oo color-context-path.txt > "$TASK_TMP/actual"
printf '\033]8;;foo://fixture-host/bar/%s/color-context-path.txt:1:2\033\\\033[0mcolor-context-path.txt\033[0m\033]8;;\033\\:\033[0m\033[32m1\033[0m:\033[0m2\033[0m:foo\n' \
    "$TASK_TMP/data" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -H --no-heading --colors=path:none --colors=match:none \
    --color=always --hostname-bin="$TASK_TMP/hostname-bin" \
    --hyperlink-format='foo://{host}/bar/{path}:{line}:{column}' oo color-context-path.txt > "$TASK_TMP/actual"
printf '\033]8;;foo://fixture-host/bar/%s/color-context-path.txt:1:2\033\\\033[0mcolor-context-path.txt\033[0m\033]8;;\033\\:foo\n' \
    "$TASK_TMP/data" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

WSL_DISTRO_NAME=Ubuntu "$TASK_TMP/gg" -H --no-heading --colors=path:none --colors=match:none \
    --color=always --hyperlink-format='file://{wslprefix}{path}' foo color-context-path.txt > "$TASK_TMP/actual"
printf '\033]8;;file://wsl$/Ubuntu%s/color-context-path.txt\033\\\033[0mcolor-context-path.txt\033[0m\033]8;;\033\\:foo\n' \
    "$TASK_TMP/data" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf -v hyperlink_special_name 'hyperlink caf\303\251 \302\234\302\233 bad %% \377\342\202.txt'
printf 'foo\n' > "$hyperlink_special_name"
"$TASK_TMP/gg" -H --no-heading --colors=path:none --colors=match:none \
    --color=always --hyperlink-format='file://{path}' foo "$hyperlink_special_name" > "$TASK_TMP/actual"
printf '\033]8;;file://%s/hyperlink%%20caf\303\251%%20%%C2%%9C%%C2%%9B%%20bad%%20%%25%%20%%FF%%E2%%82.txt\033\\\033[0m%s\033[0m\033]8;;\033\\:foo\n' \
    "$TASK_TMP/data" "$hyperlink_special_name" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

if "$TASK_TMP/gg" --colors=match:style: Sherlock color-style.txt > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 2 ]] || { printf 'expected invalid color style to exit 2, got %s\n' "$status" >&2; exit 1; }
printf "rg: error parsing flag --colors: unrecognized style attribute ''. Choose from: nobold, bold, nointense, intense, nounderline, underline, noitalic, italic.\n" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/error"

if "$TASK_TMP/gg" -n '\Afoo' absolute-start.txt > "$TASK_TMP/actual"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 0 ]] || { printf 'expected absolute-start search exit 0, got %s\n' "$status" >&2; exit 1; }
printf '1:foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_invert_match, including the negated reset.
mkdir -p "$TASK_TMP/invert-match"
printf 'hit\nkeep\n' > "$TASK_TMP/invert-match/input.txt"
for invert_case in default long short short-then-reset; do
    invert_args=()
    case "$invert_case" in
        long) invert_args=(--invert-match) ;;
        short) invert_args=(-v) ;;
        short-then-reset) invert_args=(-v --no-invert-match) ;;
    esac
    run_isolated_rg --no-filename "${invert_args[@]}" hit \
        "$TASK_TMP/invert-match/input.txt" > "$TASK_TMP/expected"
    run_isolated_gg --no-filename "${invert_args[@]}" hit \
        "$TASK_TMP/invert-match/input.txt" > "$TASK_TMP/actual"
    if [[ "$invert_case" == long || "$invert_case" == short ]]; then
        printf 'keep\n' > "$TASK_TMP/invert-known"
    else
        printf 'hit\n' > "$TASK_TMP/invert-known"
    fi
    diff -u "$TASK_TMP/invert-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/invert-known" "$TASK_TMP/actual"
done

# Ported from flags::defs::test_line_number and test_no_line_number.
mkdir -p "$TASK_TMP/line-number-flags"
printf 'hit\nkeep\nhit again\n' > "$TASK_TMP/line-number-flags/input.txt"
for line_number_case in default long short long-reset short-reset reset-then-enable; do
    line_number_args=()
    case "$line_number_case" in
        long) line_number_args=(--line-number) ;;
        short) line_number_args=(-n) ;;
        long-reset) line_number_args=(--line-number --no-line-number) ;;
        short-reset) line_number_args=(-n -N) ;;
        reset-then-enable) line_number_args=(-N --line-number) ;;
    esac
    if [[ "$line_number_case" == long || "$line_number_case" == short || \
          "$line_number_case" == reset-then-enable ]]; then
        printf '1:hit\n3:hit again\n' > "$TASK_TMP/line-number-known"
    else
        printf 'hit\nhit again\n' > "$TASK_TMP/line-number-known"
    fi
    run_isolated_rg --no-heading --no-filename "${line_number_args[@]}" hit \
        "$TASK_TMP/line-number-flags/input.txt" > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename "${line_number_args[@]}" hit \
        "$TASK_TMP/line-number-flags/input.txt" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/line-number-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/line-number-known" "$TASK_TMP/actual"
done

# Ported from flags::defs::test_line_regexp.
mkdir -p "$TASK_TMP/line-regexp-flags"
printf 'hit\nhit now\nsay hit\nother\n' > "$TASK_TMP/line-regexp-flags/input.txt"
for line_regexp_case in default long short; do
    line_regexp_args=()
    line_regexp_pattern='hit'
    case "$line_regexp_case" in
        long) line_regexp_args=(--line-regexp) ;;
        short) line_regexp_args=(-x); line_regexp_pattern='hit|other' ;;
    esac
    case "$line_regexp_case" in
        default) printf 'hit\nhit now\nsay hit\n' > "$TASK_TMP/line-regexp-known" ;;
        long) printf 'hit\n' > "$TASK_TMP/line-regexp-known" ;;
        short) printf 'hit\nother\n' > "$TASK_TMP/line-regexp-known" ;;
    esac
    run_isolated_rg --no-heading --no-filename "${line_regexp_args[@]}" \
        "$line_regexp_pattern" "$TASK_TMP/line-regexp-flags/input.txt" > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename "${line_regexp_args[@]}" \
        "$line_regexp_pattern" "$TASK_TMP/line-regexp-flags/input.txt" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/line-regexp-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/line-regexp-known" "$TASK_TMP/actual"
done

"$TASK_TMP/gg" -n -v '\Afoo' absolute-start.txt > "$TASK_TMP/actual"
printf '2:foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n 'needle$' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -n -- 'needle$' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n '^needle$' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -n -- '^needle$' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -i -n '^needle$' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -i -n -- '^needle$' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n '^$' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -n -- '^$' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n '\$' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -n -- '\$' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F '^needle$' anchors.txt > "$TASK_TMP/actual"
printf '^needle$\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n '^needle' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -- '^needle' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n 'needle$' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -- 'needle$' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n '^needle$' anchors.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -- '^needle$' anchors.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -i NEEDLE alpha.txt > "$TASK_TMP/actual"
printf 'Needle three\nneedle four\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

if "$TASK_TMP/gg" -F -c absent literal.txt > "$TASK_TMP/actual"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 1 ]] || { printf 'expected zero-count search exit 1, got %s\n' "$status" >&2; exit 1; }
[[ ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected default count mode to omit zero counts\n' >&2
    cat "$TASK_TMP/actual" >&2
    exit 1
}

"$TASK_TMP/gg" -i -v -n needle alpha.txt > "$TASK_TMP/actual"
printf '1:quiet\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -l needle . > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
./alpha.txt
./anchors.txt
./parent-tree/visible.txt
./sub/beta.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --hidden -F -l needle . > "$TASK_TMP/actual"
rg -Fxq './.hidden.txt' "$TASK_TMP/actual"
rg -Fxq './.hidden-dir/secret.txt' "$TASK_TMP/actual"

"$TASK_TMP/gg" -F tail-without-newline no-final-newline.txt > "$TASK_TMP/actual"
printf 'tail-without-newline\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -i -n needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/actual"
printf '2:needle from stdin\n3:NEEDLE second\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading -F -i -n -- needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -i -c needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/actual"
printf '2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg -F -i -c -- needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n needle ../ignore-tree | LC_ALL=C sort > "$TASK_TMP/actual"
rg --no-heading -n -- needle ../ignore-tree | LC_ALL=C sort > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/ignore-tree"
    "$TASK_TMP/gg" -g '*.txt' -n needle . | LC_ALL=C sort > "$TASK_TMP/actual"
    rg --no-heading -g '*.txt' -n -- needle . | LC_ALL=C sort > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" --glob='sub/*.txt' -n needle . | LC_ALL=C sort > "$TASK_TMP/actual"
    rg --no-heading --glob='sub/*.txt' -n -- needle . | LC_ALL=C sort > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" -g 'feature-[12].txt' -n needle . | LC_ALL=C sort > "$TASK_TMP/actual"
    rg --no-heading -g 'feature-[12].txt' -n -- needle . | LC_ALL=C sort > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" -g '**/nested-visible.txt' -n needle . | LC_ALL=C sort > "$TASK_TMP/actual"
    rg --no-heading -g '**/nested-visible.txt' -n -- needle . | LC_ALL=C sort > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" -g '*.txt' -g '!sub/nested-visible.txt' -n needle . | LC_ALL=C sort > "$TASK_TMP/actual"
    rg --no-heading -g '*.txt' -g '!sub/nested-visible.txt' -n -- needle . | LC_ALL=C sort > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" -g '!*.txt' -g visible.txt -n needle . > "$TASK_TMP/actual"
    rg --no-heading -g '!*.txt' -g visible.txt -n -- needle . > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" -g '!*.log' -n needle . | LC_ALL=C sort > "$TASK_TMP/actual"
    rg --no-heading -g '!*.log' -n -- needle . | LC_ALL=C sort > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

(
    cd "$TASK_TMP/glob-brace"
    "$TASK_TMP/gg" --no-ignore --hidden --follow --files \
        --glob '!{.git,node_modules,plugged}/**' \
        --glob '*.{js,json,php,md,styl,scss,sass,pug,html,config,py,cpp,c,go,hs}' > "$TASK_TMP/actual"
)
printf 'bar.py\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/glob-brace"
    "$TASK_TMP/gg" --no-ignore --hidden --files --glob '{bar.py}' > "$TASK_TMP/actual"
)
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

glob_status=0
"$TASK_TMP/gg" --no-ignore --hidden --files --glob '{}' > "$TASK_TMP/actual" || glob_status=$?
[[ "$glob_status" -eq 1 ]]
[[ ! -s "$TASK_TMP/actual" ]]

printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\nbe, to a very large extent, the result of luck. Sherlock Holmes\n' > "$TASK_TMP/expected"
"$TASK_TMP/gg" -z Sherlock "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -z Sherlock "$TASK_TMP/compressed/archive.tar.gz" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -z Sherlock "$TASK_TMP/compressed/archive.Z" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --search-zip Sherlock "$TASK_TMP/compressed/sherlock" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'Sherlock survives content sniffing.\n' > "$TASK_TMP/expected"
"$TASK_TMP/gg" -z Sherlock "$TASK_TMP/compressed/plain" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'needle passthrough\n' > "$TASK_TMP/expected"
for path in file file.txt archive.rar notes.md gzip-notes.txt my.gz.backup; do
    "$TASK_TMP/gg" -z needle "$TASK_TMP/compressed/$path" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done
glob_status=0
"$TASK_TMP/gg" -z --no-search-zip Sherlock "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/actual" || glob_status=$?
[[ "$glob_status" -eq 1 ]]
[[ ! -s "$TASK_TMP/actual" ]]
"$TASK_TMP/gg" --no-search-zip -z Sherlock "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/actual"
printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\nbe, to a very large extent, the result of luck. Sherlock Holmes\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -z needle "$TASK_TMP/compressed/binary.gz" > "$TASK_TMP/actual"
printf '%s\n' 'binary file matches (found "\0" byte around offset 6)' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# A child can produce more than a caller's requested read size. Preserve the
# max-bytes limit while streaming decompressor output.
mkdir -p "$TASK_TMP/fake-codec-bin"
cat > "$TASK_TMP/fake-codec-bin/gzip" <<'EOF'
#!/bin/sh
printf 'AAAAAA\n'
EOF
chmod +x "$TASK_TMP/fake-codec-bin/gzip"
printf 'fake compressed data\n' > "$TASK_TMP/compressed/limited.gz"
PATH="$TASK_TMP/fake-codec-bin:$PATH" "$TASK_TMP/gg" \
    --count-matches --max-bytes=4 -z A "$TASK_TMP/compressed/limited.gz" > "$TASK_TMP/actual"
printf '4\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_search_zip: enabling search-zip clears a prior
# preprocessor, and a later --pre disables search-zip.
cp "$TASK_TMP/compressed/sherlock.gz" "$TASK_TMP/compressed/sherlock.opaque"
run_isolated_rg --no-heading --no-filename --search-zip Sherlock \
    "$TASK_TMP/compressed/sherlock.opaque" > "$TASK_TMP/magic-compression-rg"
run_isolated_gg --no-heading --no-filename --search-zip Sherlock \
    "$TASK_TMP/compressed/sherlock.opaque" > "$TASK_TMP/magic-compression-gg"
diff -u "$TASK_TMP/magic-compression-rg" "$TASK_TMP/magic-compression-gg"
cat > "$TASK_TMP/preprocessor-emit-needle" <<'EOF'
#!/bin/sh
printf 'needle from the preprocessor\n'
EOF
chmod +x "$TASK_TMP/preprocessor-emit-needle"
run_isolated_rg --no-heading --no-filename --pre "$TASK_TMP/preprocessor-emit-needle" \
    --search-zip Sherlock "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/search-zip-order-rg"
run_isolated_gg --no-heading --no-filename --pre "$TASK_TMP/preprocessor-emit-needle" \
    --search-zip Sherlock "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/search-zip-order-gg"
diff -u "$TASK_TMP/search-zip-order-rg" "$TASK_TMP/search-zip-order-gg"
rg -q 'Sherlock' "$TASK_TMP/search-zip-order-gg"
run_isolated_rg --no-heading --no-filename --search-zip --pre "$TASK_TMP/preprocessor-emit-needle" \
    needle "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/search-zip-order-rg"
run_isolated_gg --no-heading --no-filename --search-zip --pre "$TASK_TMP/preprocessor-emit-needle" \
    needle "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/search-zip-order-gg"
diff -u "$TASK_TMP/search-zip-order-rg" "$TASK_TMP/search-zip-order-gg"
printf 'needle from the preprocessor\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/search-zip-order-gg"
run_isolated_rg --no-heading --no-filename --pre "$TASK_TMP/preprocessor-emit-needle" \
    --no-search-zip needle "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/search-zip-order-rg"
run_isolated_gg --no-heading --no-filename --pre "$TASK_TMP/preprocessor-emit-needle" \
    --no-search-zip needle "$TASK_TMP/compressed/sherlock.gz" > "$TASK_TMP/search-zip-order-gg"
diff -u "$TASK_TMP/search-zip-order-rg" "$TASK_TMP/search-zip-order-gg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/search-zip-order-gg"
search_zip_status=0
run_isolated_rg --no-heading --no-filename --pre "$TASK_TMP/preprocessor-emit-needle" \
    -z --no-search-zip needle "$TASK_TMP/compressed/sherlock.gz" \
    > "$TASK_TMP/search-zip-order-rg" || search_zip_status=$?
[[ "$search_zip_status" -eq 1 ]]
search_zip_status=0
run_isolated_gg --no-heading --no-filename --pre "$TASK_TMP/preprocessor-emit-needle" \
    -z --no-search-zip needle "$TASK_TMP/compressed/sherlock.gz" \
    > "$TASK_TMP/search-zip-order-gg" || search_zip_status=$?
[[ "$search_zip_status" -eq 1 ]]
diff -u "$TASK_TMP/search-zip-order-rg" "$TASK_TMP/search-zip-order-gg"
[[ ! -s "$TASK_TMP/search-zip-order-gg" ]]

if command -v xz >/dev/null 2>&1 && command -v xzcat >/dev/null 2>&1; then
    mkdir -p "$TASK_TMP/preprocessor"
    printf 'needle from compressed input\n' > "$TASK_TMP/preprocessor-source.txt"
    xz -c "$TASK_TMP/preprocessor-source.txt" > "$TASK_TMP/preprocessor/compressed.xz"
    printf 'needle from raw input\n' > "$TASK_TMP/preprocessor/raw.txt"

    "$TASK_TMP/gg" --pre xzcat needle "$TASK_TMP/preprocessor/compressed.xz" > "$TASK_TMP/actual"
    printf 'needle from compressed input\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

    cat > "$TASK_TMP/preprocessor-read-stdin" <<'EOF'
#!/bin/sh
cat
EOF
    chmod +x "$TASK_TMP/preprocessor-read-stdin"
    "$TASK_TMP/gg" --pre="$TASK_TMP/preprocessor-read-stdin" needle "$TASK_TMP/preprocessor-source.txt" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" --pre="$TASK_TMP/preprocessor-read-stdin" needle \
        "$TASK_TMP/preprocessor-source.txt" 0<&- > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

    cat > "$TASK_TMP/preprocessor-emit-match" <<'EOF'
#!/bin/sh
printf 'needle from the preprocessor\n'
EOF
    chmod +x "$TASK_TMP/preprocessor-emit-match"
    printf 'no match here\n' > "$TASK_TMP/preprocessor/no-match.txt"
    pre_status=0
    "$TASK_TMP/gg" --pre "$TASK_TMP/preprocessor-emit-match" --no-pre needle \
        "$TASK_TMP/preprocessor/no-match.txt" > "$TASK_TMP/actual" || pre_status=$?
    [[ "$pre_status" -eq 1 ]] || { printf 'expected --no-pre exit 1, got %s\n' "$pre_status" >&2; exit 1; }
    [[ ! -s "$TASK_TMP/actual" ]] || { printf '%s\n' '--no-pre unexpectedly printed output:' >&2; cat "$TASK_TMP/actual" >&2; exit 1; }

    for empty_pre in "" "--pre="; do
        pre_status=0
        if [[ "$empty_pre" == "--pre=" ]]; then
            "$TASK_TMP/gg" --pre "$TASK_TMP/preprocessor-emit-match" "$empty_pre" needle \
                "$TASK_TMP/preprocessor/no-match.txt" > "$TASK_TMP/actual" || pre_status=$?
        else
            "$TASK_TMP/gg" --pre "$TASK_TMP/preprocessor-emit-match" --pre "$empty_pre" needle \
                "$TASK_TMP/preprocessor/no-match.txt" > "$TASK_TMP/actual" || pre_status=$?
        fi
        [[ "$pre_status" -eq 1 ]] || { printf 'expected empty --pre to disable preprocessing (exit 1), got %s\n' "$pre_status" >&2; exit 1; }
        [[ ! -s "$TASK_TMP/actual" ]] || { printf '%s\n' 'empty --pre unexpectedly printed output:' >&2; cat "$TASK_TMP/actual" >&2; exit 1; }
    done

    xz -c "$TASK_TMP/preprocessor-source.txt" > "$TASK_TMP/preprocessor/other.archive"
    (
        cd "$TASK_TMP/preprocessor"
        "$TASK_TMP/gg" --pre xzcat --pre-glob '*.xz' --pre-glob '*.archive' -n needle | LC_ALL=C sort > "$TASK_TMP/actual"
    )
    printf 'compressed.xz:1:needle from compressed input\nother.archive:1:needle from compressed input\nraw.txt:1:needle from raw input\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
fi

# A preprocessor receives both the source path as argv[1] and the file bytes
# on stdin, and a non-zero child exit remains an input error.
printf 'needle from preprocessor stdin\n' > "$TASK_TMP/preprocessor-input-source.txt"
cat > "$TASK_TMP/preprocessor-check-input" <<'EOF'
#!/bin/sh
case "$1" in
    */preprocessor-input-source.txt) ;;
    *) exit 31 ;;
esac
cat
EOF
chmod +x "$TASK_TMP/preprocessor-check-input"
"$TASK_TMP/gg" --no-heading --no-filename --pre="$TASK_TMP/preprocessor-check-input" \
    needle "$TASK_TMP/preprocessor-input-source.txt" > "$TASK_TMP/actual"
printf 'needle from preprocessor stdin\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

cat > "$TASK_TMP/preprocessor-failing" <<'EOF'
#!/bin/sh
cat
printf 'preprocessor child diagnostic\n' >&2
exit 7
EOF
chmod +x "$TASK_TMP/preprocessor-failing"
pre_status=0
"$TASK_TMP/gg" --no-heading --no-filename --pre="$TASK_TMP/preprocessor-failing" \
    needle "$TASK_TMP/preprocessor-input-source.txt" > "$TASK_TMP/actual" \
    2> "$TASK_TMP/preprocessor-failing-error" || pre_status=$?
[[ "$pre_status" -eq 2 ]] || {
    printf 'expected a failing preprocessor to return 2, got %s\n' "$pre_status" >&2
    exit 1
}
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg -Fxq 'preprocessor child diagnostic' "$TASK_TMP/preprocessor-failing-error"
rg -Fq "input command failed for $TASK_TMP/preprocessor-input-source.txt" \
    "$TASK_TMP/preprocessor-failing-error"

# Ported from grep_cli::decompress::tests::last_matching_command_takes_precedence.
# Two matching preprocessing rules must select the command registered last.
cat > "$TASK_TMP/preprocessor-first-match" <<'EOF'
#!/bin/sh
printf 'first preprocessor\n'
EOF
chmod +x "$TASK_TMP/preprocessor-first-match"
cat > "$TASK_TMP/preprocessor-last-match" <<'EOF'
#!/bin/sh
printf 'second preprocessor\n'
EOF
chmod +x "$TASK_TMP/preprocessor-last-match"
printf 'not used by either preprocessor\n' > "$TASK_TMP/preprocessor-precedence.archive"
(
    cd "$TASK_TMP"
    run_isolated_rg --no-heading --no-filename \
        --pre "$TASK_TMP/preprocessor-first-match" --pre-glob '*.archive' \
        --pre "$TASK_TMP/preprocessor-last-match" --pre-glob '*.archive' \
        second preprocessor-precedence.archive > "$TASK_TMP/pre-precedence-rg"
    run_isolated_gg --no-heading --no-filename \
        --pre "$TASK_TMP/preprocessor-first-match" --pre-glob '*.archive' \
        --pre "$TASK_TMP/preprocessor-last-match" --pre-glob '*.archive' \
        second preprocessor-precedence.archive > "$TASK_TMP/pre-precedence-gg"
)
printf 'second preprocessor\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/pre-precedence-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/pre-precedence-gg"

"$TASK_TMP/gg" --help > "$TASK_TMP/actual"
rg -Fq -- '--pre COMMAND' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list --pre' >&2; exit 1; }
rg -Fq -- '--pre-glob GLOB' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list --pre-glob' >&2; exit 1; }
rg -Fq -- '--regex-size-limit SIZE' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list --regex-size-limit' >&2; exit 1; }
rg -Fq -- '-p, --pretty' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list --pretty' >&2; exit 1; }
rg -Fq -- '--no-sort-files' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list --no-sort-files' >&2; exit 1; }
rg -Fq -- '--no-stats' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list --no-stats' >&2; exit 1; }
rg -Fq -- '--no-text' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list --no-text' >&2; exit 1; }
rg -Fq -- '-V, --version' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list -V, --version' >&2; exit 1; }
rg -Fq -- '-I, --no-filename' "$TASK_TMP/actual" || { printf '%s\n' '--help does not list -I, --no-filename' >&2; exit 1; }
for buffer_option in --line-buffered --no-line-buffered --block-buffered --no-block-buffered; do
    rg -Fq -- "$buffer_option" "$TASK_TMP/actual" || {
        printf '%s\n' "--help does not list $buffer_option" >&2
        exit 1
    }
done

"$TASK_TMP/gg" -C1 -A2 5 context-override.txt > "$TASK_TMP/actual"
printf '4\n5\n6\n7\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A2 -C1 5 context-override.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -C 1 hit context.txt > "$TASK_TMP/actual"
rg --no-heading -n -C 1 -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -A 2 -B 1 hit context.txt > "$TASK_TMP/actual"
rg --no-heading -n -A 2 -B 1 -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --context=1 -n hit context.txt > "$TASK_TMP/actual"
rg --no-heading --context=1 -n -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --after-context=2 --before-context=1 -n hit context.txt > "$TASK_TMP/actual"
rg --no-heading --after-context=2 --before-context=1 -n -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A2 -B=1 -n hit context.txt > "$TASK_TMP/actual"
rg --no-heading -A2 -B=1 -n -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_after_context and test_before_context.
for option in '--after-context 5' '--after-context=5' '-A 5' '-A5'; do
    read -r -a context_args <<< "$option"
    expect_context_option_output "upstream-after-context-${context_args[0]}-${#context_args[@]}" \
        $'5\n6\n7\n8\n9\n' "${context_args[@]}" 5
done
for option in '--before-context 5' '--before-context=5' '-B 5' '-B5'; do
    read -r -a context_args <<< "$option"
    expect_context_option_output "upstream-before-context-${context_args[0]}-${#context_args[@]}" \
        $'1\n2\n3\n4\n5\n' "${context_args[@]}" 5
done
expect_context_option_output upstream-after-context-repeat-last-wins \
    $'2\n3\n4\n5\n6\n7\n8\n9\n' -A5 -A10 2
expect_context_option_output upstream-after-context-repeat-zero \
    $'5\n' -A5 -A0 5
expect_context_option_output upstream-before-context-repeat-last-wins \
    $'1\n2\n3\n4\n5\n6\n7\n8\n' -B5 -B10 8
expect_context_option_output upstream-before-context-repeat-zero \
    $'8\n' -B5 -B0 8
expect_context_option_output upstream-after-context-passthru-after-context \
    $'1\n2\n3\n4\n5\n6\n7\n8\n9\n' -A5 --passthru 5
expect_context_option_output upstream-after-context-after-passthru \
    $'5\n6\n7\n8\n9\n' --passthru -A5 5
expect_context_option_output upstream-before-context-passthru-after-context \
    $'1\n2\n3\n4\n5\n6\n7\n8\n9\n' -B5 --passthru 5
expect_context_option_output upstream-before-context-after-passthru \
    $'1\n2\n3\n4\n5\n' --passthru -B5 5

# Port flags::defs::test_context with the CLI's combined context mode.
printf '16\n' > "$TASK_TMP/context-mode-zero"
printf '%s\n' {11..21} > "$TASK_TMP/context-mode-five"
printf '%s\n' {6..26} > "$TASK_TMP/context-mode-ten"
printf '%s\n' {1..31} > "$TASK_TMP/context-mode-all"
expect_context_mode_output upstream-context-default "$TASK_TMP/context-mode-zero" 16
context_option_index=0
for option in '--context 5' '--context=5' '-C 5' '-C5'; do
    read -r -a context_args <<< "$option"
    context_option_index=$((context_option_index + 1))
    expect_context_mode_output "upstream-context-form-$context_option_index" \
        "$TASK_TMP/context-mode-five" "${context_args[@]}" 16
done
expect_context_mode_output upstream-context-repeat-last-wins \
    "$TASK_TMP/context-mode-ten" -C5 -C10 16
expect_context_mode_output upstream-context-repeat-zero \
    "$TASK_TMP/context-mode-zero" -C5 -C0 16
expect_context_mode_output upstream-context-passthru-after-context \
    "$TASK_TMP/context-mode-all" -C5 --passthru 16
expect_context_mode_output upstream-context-after-passthru \
    "$TASK_TMP/context-mode-five" --passthru -C5 16

expect_printer_file_parity upstream-byte-offset-disable-last \
    "$TASK_TMP/data/context-override.txt" --byte-offset --no-byte-offset 5
printf '5\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-byte-offset-disable-last-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-byte-offset-disable-last-gg"
expect_printer_file_parity upstream-byte-offset-enable-after-disable \
    "$TASK_TMP/data/context-override.txt" --no-byte-offset -b 5
printf '8:5\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-byte-offset-enable-after-disable-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-byte-offset-enable-after-disable-gg"

for option in -s --case-sensitive; do
    expect_printer_file_parity "upstream-case-sensitive-$option" \
        "$TASK_TMP/data/smart-case.txt" "$option" word
    printf 'word\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-case-sensitive-$option-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-case-sensitive-$option-gg"
done
expect_printer_file_parity upstream-case-sensitive-overrides-ignore-case \
    "$TASK_TMP/data/smart-case.txt" -i -s word
printf 'word\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" \
    "$TASK_TMP/upstream-case-sensitive-overrides-ignore-case-rg"
diff -u "$TASK_TMP/expected" \
    "$TASK_TMP/upstream-case-sensitive-overrides-ignore-case-gg"

# Ported from flags::defs::test_ignore_case through CLI output and reset order.
expect_printer_file_parity upstream-ignore-case-default \
    "$TASK_TMP/data/smart-case.txt" --no-filename word
printf 'word\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-ignore-case-default-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-ignore-case-default-gg"
for option in -i --ignore-case; do
    expect_printer_file_parity "upstream-ignore-case-$option" \
        "$TASK_TMP/data/smart-case.txt" --no-filename "$option" word
    printf 'Word\nword\nWORD\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-ignore-case-$option-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-ignore-case-$option-gg"
done
expect_printer_file_parity upstream-ignore-case-then-sensitive \
    "$TASK_TMP/data/smart-case.txt" --no-filename -i -s word
printf 'word\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-ignore-case-then-sensitive-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-ignore-case-then-sensitive-gg"
expect_printer_file_parity upstream-sensitive-then-ignore-case \
    "$TASK_TMP/data/smart-case.txt" --no-filename -s -i word
printf 'Word\nword\nWORD\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-sensitive-then-ignore-case-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-sensitive-then-ignore-case-gg"

# Ported from flags::defs::test_block_buffered and test_line_buffered.
expect_context_option_output upstream-block-buffered \
    $'5\n' --block-buffered 5
expect_context_option_output upstream-block-buffered-reset \
    $'5\n' --block-buffered --no-block-buffered 5
expect_context_option_output upstream-block-then-line-buffered \
    $'5\n' --block-buffered --line-buffered 5
expect_context_option_output upstream-line-buffered \
    $'5\n' --line-buffered 5
expect_context_option_output upstream-line-buffered-reset \
    $'5\n' --line-buffered --no-line-buffered 5
expect_context_option_output upstream-line-then-block-buffered \
    $'5\n' --line-buffered --block-buffered 5
expect_stream_buffering upstream-line-buffered-flushes 1 --line-buffered
expect_stream_buffering upstream-block-buffered-batches 0 --block-buffered
expect_stream_buffering upstream-block-then-line-buffered 1 \
    --block-buffered --line-buffered
expect_stream_buffering upstream-line-then-block-buffered 0 \
    --line-buffered --block-buffered
expect_stream_buffering upstream-line-buffered-reset 0 \
    --line-buffered --no-line-buffered
expect_stream_buffering upstream-block-buffered-reset 0 \
    --block-buffered --no-block-buffered

context_usize_max=18446744073709551615
if [[ "${GRIPGREP_TEST_BITS:-64}" -eq 32 ]]; then
    context_usize_max=4294967295
fi
expect_context_option_output upstream-after-context-usize-max \
    $'5\n6\n7\n8\n9\n' --after-context "$context_usize_max" 5
expect_context_option_output upstream-before-context-usize-max \
    $'1\n2\n3\n4\n5\n' --before-context "$context_usize_max" 5
expect_context_mode_output upstream-context-usize-max \
    "$TASK_TMP/context-mode-all" --context "$context_usize_max" 16

if [[ "${GRIPGREP_TEST_BITS:-64}" -eq 64 ]]; then
    for context_flag in --after-context --before-context --context; do
        context_flag_name=${context_flag#--}
        rg_status=0
        gg_status=0
        if run_isolated_rg "${context_flag}=18446744073709551616" --files \
            > "$TASK_TMP/upstream-context-overflow-$context_flag_name-rg" \
            2> "$TASK_TMP/upstream-context-overflow-$context_flag_name-rg-error"; then
            rg_status=0
        else
            rg_status=$?
        fi
        if run_isolated_gg "${context_flag}=18446744073709551616" --files \
            > "$TASK_TMP/upstream-context-overflow-$context_flag_name-gg" \
            2> "$TASK_TMP/upstream-context-overflow-$context_flag_name-gg-error"; then
            gg_status=0
        else
            gg_status=$?
        fi
        [[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
            printf 'expected both tools to reject %s above usize::MAX; got rg=%s gg=%s\n' \
                "$context_flag" "$rg_status" "$gg_status" >&2
            exit 1
        }
        sed -E 's/^[^:]+: //' \
            "$TASK_TMP/upstream-context-overflow-$context_flag_name-rg-error" \
            > "$TASK_TMP/upstream-context-overflow-$context_flag_name-rg-normalized"
        sed -E 's/^[^:]+: //' \
            "$TASK_TMP/upstream-context-overflow-$context_flag_name-gg-error" \
            > "$TASK_TMP/upstream-context-overflow-$context_flag_name-gg-normalized"
        diff -u "$TASK_TMP/upstream-context-overflow-$context_flag_name-rg-normalized" \
            "$TASK_TMP/upstream-context-overflow-$context_flag_name-gg-normalized"
        rg -Fq 'number too large to fit in target type' \
            "$TASK_TMP/upstream-context-overflow-$context_flag_name-gg-error"
    done
fi

"$TASK_TMP/gg" -m1 hit context.txt > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
alpha hit omega
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -j1 needle "$TASK_TMP/quiet/matched.txt" > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
needle here
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

RIPGREP_THREADS=1 "$TASK_TMP/gg" needle "$TASK_TMP/quiet/matched.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

set +e
RIPGREP_THREADS=nope "$TASK_TMP/gg" needle "$TASK_TMP/quiet/matched.txt" > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected invalid RIPGREP_THREADS to exit 2, got status %s\n' "$status" >&2
    exit 1
}

RIPGREP_THREADS=nope "$TASK_TMP/gg" --threads 1 needle "$TASK_TMP/quiet/matched.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

set +e
"$TASK_TMP/gg" -m0 hit context.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected -m0 to produce no matches and exit 1, got status %s\n' "$status" >&2
    exit 1
}

"$TASK_TMP/gg" --max-count 1 -A1 -n hit context.txt > "$TASK_TMP/actual"
rg --no-heading --max-count 1 --after-context 1 -n -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --count --max-count 5 hit context.txt > "$TASK_TMP/actual"
printf '3\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --count -m 5 hit context.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --count -m 5 --max-count=1 hit context.txt > "$TASK_TMP/actual"
printf '1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -U -r? -n '\n' multiline-term-replace.txt > "$TASK_TMP/actual"
printf '1:hello?world?\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-line-number --no-filename --multiline --max-count=1 --passthru --replace=B b max-count-multiline.txt > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
a
B
c
a
b
c
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -m1 -c hit context.txt > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
1
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --with-filename --heading Sherlock heading/foo > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
heading/foo
Sherlock Holmes lives on Baker Street.
Sherlock again
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -j1 --heading Sherlock heading > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
heading/bar
A second Sherlock story.

heading/foo
Sherlock Holmes lives on Baker Street.
Sherlock again
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-heading Sherlock heading > "$TASK_TMP/actual"
rg --no-heading --sort path Sherlock heading > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf 'minimum min amin\nmin\n' > "$TASK_TMP/data/word-boundary-order.txt"
for word_mode in long short word-after-line line-after-word; do
    case "$word_mode" in
        long) word_args=(--word-regexp) ;;
        short) word_args=(-w) ;;
        word-after-line) word_args=(-x -w) ;;
        line-after-word) word_args=(-w -x) ;;
    esac
    run_isolated_rg --no-heading --no-filename "${word_args[@]}" min \
        "$TASK_TMP/data/word-boundary-order.txt" > "$TASK_TMP/word-$word_mode-rg"
    run_isolated_gg --no-heading --no-filename "${word_args[@]}" min \
        "$TASK_TMP/data/word-boundary-order.txt" > "$TASK_TMP/word-$word_mode-gg"
    diff -u "$TASK_TMP/word-$word_mode-rg" "$TASK_TMP/word-$word_mode-gg"
done

"$TASK_TMP/gg" -w -o 'min|max' word > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
min
max
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -w -o min word > "$TASK_TMP/actual"
printf 'min\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -w --vimgrep min word > "$TASK_TMP/actual"
printf 'word:1:9:minimum min amin\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --no-unicode -w -o '(\w+\.)*domain\.(\w+)' no-unicode-word.txt > "$TASK_TMP/actual"
printf 'some.domain.com\nsome.domain.com\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -won 'min|max' word > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
1:min
2:max
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -ow '.' word-period > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
.
.
.
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -x 'foo|bar' line-regexp > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
foo
bar
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -x '^foo$' line-regexp > "$TASK_TMP/actual"
printf 'foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -0 -c --with-filename foo null-count.txt > "$TASK_TMP/actual"
printf 'null-count.txt\0002\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --null-data '.+' null-data.txt > "$TASK_TMP/actual"
printf 'foo\000bar\000baz\000' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --null-data --line-regexp --with-filename bar null-data.txt > "$TASK_TMP/actual"
printf 'null-data.txt:bar\000' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf 'foo\r\nbar\000' > "$TASK_TMP/data/crlf-null-data-precedence.txt"
expect_upstream_walk_result crlf-then-null-data-precedence 1 \
    --crlf --null-data '^bar' "$TASK_TMP/data/crlf-null-data-precedence.txt"

printf 'foo\000bar\r\n' > "$TASK_TMP/data/null-data-crlf-precedence.txt"
expect_upstream_walk_result null-data-then-crlf-precedence 1 \
    --null-data --crlf '^bar' "$TASK_TMP/data/null-data-crlf-precedence.txt"

printf 'foo\000bar\n' > "$TASK_TMP/data/null-data-no-crlf-precedence.txt"
expect_upstream_walk_result null-data-then-no-crlf 0 \
    --null-data --no-crlf '^foo$' "$TASK_TMP/data/null-data-no-crlf-precedence.txt"
expect_upstream_walk_result null-data-crlf-no-crlf-precedence 1 \
    --null-data --crlf --no-crlf '^foo$' "$TASK_TMP/data/null-data-no-crlf-precedence.txt"

"$TASK_TMP/gg" --null-data --with-filename -C 1 hit null-data-context.txt > "$TASK_TMP/actual"
rg --null-data --no-heading --with-filename -C 1 hit null-data-context.txt > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

head -c 131072 /dev/zero > "$TASK_TMP/data/null-data-large.bin"
printf 'ZQZQZQZQZQ' >> "$TASK_TMP/data/null-data-large.bin"
head -c 131072 /dev/zero >> "$TASK_TMP/data/null-data-large.bin"
"$TASK_TMP/gg" --null-data --no-mmap ZQZQZQZQZQ null-data-large.bin > "$TASK_TMP/actual"
printf 'ZQZQZQZQZQ\000' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -C 1 hit context.txt alpha.txt > "$TASK_TMP/actual"
rg --threads 1 --no-heading -C 1 -- hit context.txt alpha.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 foo context-separators.txt > "$TASK_TMP/actual"
printf 'foo\nctx\n--\nfoo\nctx\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --context-separator AAA foo context-separators.txt > "$TASK_TMP/actual"
printf 'foo\nctx\nAAA\nfoo\nctx\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --context-separator XYZ foo context-separators.txt > "$TASK_TMP/actual"
rg --no-heading -A1 --context-separator XYZ -- foo context-separators.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --context-separator '' foo context-separators.txt > "$TASK_TMP/actual"
printf 'foo\nctx\n\nfoo\nctx\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --context-separator='\xFF' foo context-separators.txt > "$TASK_TMP/actual"
rg --no-heading -A1 --context-separator='\xFF' -- foo context-separators.txt > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --context-separator '\xFF' foo context-separators.txt > "$TASK_TMP/actual"
rg --no-heading -A1 --context-separator '\xFF' -- foo context-separators.txt > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --no-context-separator foo context-separators.txt > "$TASK_TMP/actual"
printf 'foo\nctx\nfoo\nctx\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --context-separator AAA --no-context-separator foo context-separators.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A1 --no-context-separator --context-separator AAA foo context-separators.txt > "$TASK_TMP/actual"
printf 'foo\nctx\nAAA\nfoo\nctx\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

rg_status=0
gg_status=0
if rg --context-separator=$'\xff' --files > "$TASK_TMP/context-separator-invalid-rg" \
    2> "$TASK_TMP/context-separator-invalid-rg-error"; then
    rg_status=0
else
    rg_status=$?
fi
if "$TASK_TMP/gg" --context-separator=$'\xff' --files > "$TASK_TMP/context-separator-invalid-gg" \
    2> "$TASK_TMP/context-separator-invalid-gg-error"; then
    gg_status=0
else
    gg_status=$?
fi
[[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
    printf 'expected raw invalid UTF-8 context separators to exit 2; got rg=%s gg=%s\n' \
        "$rg_status" "$gg_status" >&2
    exit 1
}
sed -E 's/^[^:]+: //' "$TASK_TMP/context-separator-invalid-rg-error" \
    > "$TASK_TMP/context-separator-invalid-rg-normalized"
sed -E 's/^[^:]+: //' "$TASK_TMP/context-separator-invalid-gg-error" \
    > "$TASK_TMP/context-separator-invalid-gg-normalized"
diff -u "$TASK_TMP/context-separator-invalid-rg-normalized" \
    "$TASK_TMP/context-separator-invalid-gg-normalized"

invalid_separator=$'\xff'
for field_option in --field-context-separator --field-match-separator; do
    if rg "$field_option=$invalid_separator" --files > "$TASK_TMP/field-separator-invalid-rg" \
        2> "$TASK_TMP/field-separator-invalid-rg-error"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if "$TASK_TMP/gg" "$field_option=$invalid_separator" --files > "$TASK_TMP/field-separator-invalid-gg" \
        2> "$TASK_TMP/field-separator-invalid-gg-error"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq 2 && "$gg_status" -eq "$rg_status" ]] || {
        printf 'expected raw invalid UTF-8 %s to exit 2; got rg=%s gg=%s\n' \
            "$field_option" "$rg_status" "$gg_status" >&2
        exit 1
    }
    sed -E 's/^[^:]+: //' "$TASK_TMP/field-separator-invalid-rg-error" \
        > "$TASK_TMP/field-separator-invalid-rg-normalized"
    sed -E 's/^[^:]+: //' "$TASK_TMP/field-separator-invalid-gg-error" \
        > "$TASK_TMP/field-separator-invalid-gg-normalized"
    diff -u "$TASK_TMP/field-separator-invalid-rg-normalized" \
        "$TASK_TMP/field-separator-invalid-gg-normalized"
done

"$TASK_TMP/gg" -n -A1 --field-context-separator '!!' hit field-separators.txt > "$TASK_TMP/actual"
printf '2:hit\n3!!after\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n --field-match-separator '\x7F' hit field-separators.txt > "$TASK_TMP/actual"
printf '2\177hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n --field-match-separator '' hit field-separators.txt > "$TASK_TMP/actual"
printf '2hit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -A1 --field-context-separator='\t' hit field-separators.txt > "$TASK_TMP/actual"
printf '2:hit\n3\tafter\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n -A1 --field-context-separator='\x00' hit field-separators.txt > "$TASK_TMP/actual"
printf '2:hit\n3\000after\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n -A1 --field-context-separator='\xFF' hit field-separators.txt > "$TASK_TMP/actual"
printf '2:hit\n3\377after\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n -A1 --field-context-separator=XYZ --field-context-separator=ABC \
    hit field-separators.txt > "$TASK_TMP/actual"
printf '2:hit\n3ABCafter\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --field-match-separator=XYZ hit field-separators.txt > "$TASK_TMP/actual"
printf '2XYZhit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --field-match-separator=XYZ --field-match-separator=ABC \
    hit field-separators.txt > "$TASK_TMP/actual"
printf '2ABChit\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --field-match-separator='\x00' hit field-separators.txt > "$TASK_TMP/actual"
printf '2\000hit\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --field-match-separator='\xFF' hit field-separators.txt > "$TASK_TMP/actual"
printf '2\377hit\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n -A1 --field-context-separator=!! hit field-separators.txt > "$TASK_TMP/actual"
printf '2:hit\n3!!after\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --count-matches --with-filename the count-matches.txt > "$TASK_TMP/actual"
printf 'count-matches.txt:3\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

count_case=0
for count_flags in '--count' '-c' '--count-matches --count' '--count-matches -c'; do
    read -r -a count_args <<< "$count_flags"
    count_case=$((count_case + 1))
    count_label="upstream-count-$count_case"
    expect_printer_file_parity "$count_label" "$TASK_TMP/data/count-matches.txt" \
        --with-filename "${count_args[@]}" the
    printf '%s:2\n' "$TASK_TMP/data/count-matches.txt" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/$count_label-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/$count_label-gg"
done

count_case=0
for count_flags in '--count --count-matches' '-c --count-matches'; do
    read -r -a count_args <<< "$count_flags"
    count_case=$((count_case + 1))
    count_label="upstream-count-matches-$count_case"
    expect_printer_file_parity "$count_label" "$TASK_TMP/data/count-matches.txt" \
        --with-filename "${count_args[@]}" the
    printf '%s:3\n' "$TASK_TMP/data/count-matches.txt" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/$count_label-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/$count_label-gg"
done

printf 'needle needle\nplain padding\nneedle\n' > "$TASK_TMP/data/count-fused.txt"
for _ in {1..16}; do printf 'plain padding content\n' >> "$TASK_TMP/data/count-fused.txt"; done
expect_printer_file_parity count-fused-repeated-fixed "$TASK_TMP/data/count-fused.txt" \
    --count --fixed-strings needle
printf '2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/count-fused-repeated-fixed-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/count-fused-repeated-fixed-gg"

expect_printer_file_parity count-fused-binary "$TASK_TMP/binary-late/hay" \
    --count --fixed-strings match

"$TASK_TMP/gg" --count-matches --invert-match --with-filename the count-matches.txt > "$TASK_TMP/actual"
printf 'count-matches.txt:1\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --count --only-matching --with-filename the count-matches.txt > "$TASK_TMP/actual"
printf 'count-matches.txt:3\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for summary_runner in run_isolated_rg run_isolated_gg; do
    "$summary_runner" --count Watson < sherlock > "$TASK_TMP/summary-count-no-path-$summary_runner"
done
printf '2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/summary-count-no-path-run_isolated_rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/summary-count-no-path-run_isolated_gg"

expect_printer_path_output summary-count-no-filename \
    $'2\n' --count --no-filename Watson

for summary_runner in run_isolated_rg run_isolated_gg; do
    if "$summary_runner" --quiet 'Watson|Sherlock' sherlock \
        > "$TASK_TMP/summary-quiet-$summary_runner"; then
        summary_status=0
    else
        summary_status=$?
    fi
    [[ "$summary_status" -eq 0 && ! -s "$TASK_TMP/summary-quiet-$summary_runner" ]] || {
        printf 'expected %s quiet match to exit 0 without output, got status %s\n' \
            "$summary_runner" "$summary_status" >&2
        exit 1
    }
done

"$TASK_TMP/gg" -S word smart-case.txt > "$TASK_TMP/actual"
printf 'Word\nword\nWORD\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --smart-case Word smart-case.txt > "$TASK_TMP/actual"
printf 'Word\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from the pinned grep_regex::matcher unit tests through the CLI.
expect_printer_input_result upstream-regex-matcher-word \
    $'abc -2 foo\n' 0 $'abc -2 foo\n' -w -e -2
expect_printer_input_result upstream-regex-matcher-word-boundary \
    $'abc -2 foo\n' 1 '' '\b-2\b'
expect_printer_input_result upstream-regex-word-boundary-leading \
    $'foo\nfoobar\nxfoo\nfoo-bar\néfoo\nfooé\n_foo\n' 0 \
    $'foo\nfoobar\nfoo-bar\nfooé\n' '\bfoo'
expect_printer_input_result upstream-regex-word-boundary-trailing \
    $'foo\nfoobar\nxfoo\nfoo-bar\néfoo\nfooé\n_foo\n' 0 \
    $'foo\nxfoo\nfoo-bar\néfoo\n_foo\n' 'foo\b'
expect_printer_input_result upstream-regex-non-word-boundary-leading \
    $'foo\nfoobar\nxfoo\nfoo-bar\néfoo\nfooé\n_foo\n' 0 \
    $'xfoo\néfoo\n_foo\n' '\Bfoo'
expect_printer_input_result upstream-regex-non-word-boundary-trailing \
    $'foo\nfoobar\nxfoo\nfoo-bar\néfoo\nfooé\n_foo\n' 0 \
    $'foobar\nfooé\n' 'foo\B'
expect_printer_input_result upstream-regex-matcher-word-unicode \
    $'éfoo\nfooé\nfoo\n' 0 $'foo\n' -w foo
expect_printer_input_result upstream-regex-matcher-word-ascii \
    $'éfoo\nfooé\nfoo\n' 0 $'éfoo\nfooé\nfoo\n' --no-unicode -w foo
expect_printer_input_result upstream-regex-word-boundary-leading-ascii \
    $'foo\nfoobar\nxfoo\nfoo-bar\néfoo\nfooé\n_foo\n' 0 \
    $'foo\nfoobar\nfoo-bar\néfoo\nfooé\n' --no-unicode '\bfoo'
expect_printer_input_result upstream-regex-word-boundary-inline-ascii \
    $'foo\nxfoo\néfoo\nfooé\n_foo\n' 0 $'foo\néfoo\nfooé\n' '(?-u)\bfoo'
expect_printer_input_result upstream-regex-word-boundary-only \
    $' foo\nbar\n---\n' 0 $' foo\nbar\n' '\b'
expect_printer_input_result upstream-regex-non-word-boundary-only \
    $' foo\nbar\n---\n' 0 $' foo\nbar\n---\n' '\B'
expect_printer_input_result upstream-regex-escaped-literal-backslash-b \
    $'\\b\nfoo\\b\n' 0 $'\\b\nfoo\\b\n' '\\b'
expect_printer_input_result upstream-regex-multiline-word-boundary-lf-anchor \
    $'foo\nbar\n' 1 '' --multiline '\b^foo$\B'
expect_printer_input_result upstream-regex-multiline-word-boundary-crlf-anchor \
    $'foo\r\nbar\r\n' 1 '' --multiline --crlf '\b^foo$\B'
expect_printer_input_result upstream-regex-multiline-word-boundary-lf-anchor-positive \
    $'foo\nbar\n' 0 $'foo\n' --multiline '\b^foo$\b'
expect_printer_input_result upstream-regex-multiline-word-boundary-crlf-anchor-positive \
    $'foo\r\nbar\r\n' 0 $'foo\r\n' --multiline --crlf '\b^foo$\b'
expect_documented_regex_boundary_difference upstream-regex-inner-non-word-boundary \
    $'foobar\nfoo-bar\n' $'foobar\n' 'foo\Bbar'
expect_documented_regex_boundary_difference upstream-regex-branch-local-word-boundary \
    $'foo bar\nbar foo\n' $'foo bar\nbar foo\n' '\bfoo|bar\b'
expect_printer_input_result upstream-regex-matcher-line-terminator \
    $'abc\nxyz\n' 1 '' 'abc\sxyz'
expect_printer_input_result upstream-regex-line-terminator-literal-error \
    $'a\nz\n' 2 '' 'a\nz'
expect_printer_input_result upstream-regex-line-terminator-hex-error \
    $'a\nz\n' 2 '' 'a\x0az'
expect_printer_input_result upstream-regex-line-terminator-unicode-error \
    $'a\nz\n' 2 '' 'a\u{a}z'
expect_printer_input_result upstream-regex-line-terminator-class-error \
    $'a\nz\n' 2 '' '[\n]'
expect_printer_input_result upstream-regex-line-terminator-class-hex-error \
    $'a\nz\n' 2 '' '[\x0a]'
expect_printer_input_result upstream-regex-line-terminator-mixed-class \
    $'a\nz\n' 0 $'a\n' '[a\n]'
expect_printer_input_result upstream-regex-line-terminator-escaped-backslash \
    $'\\n\n' 0 $'\\n\n' '\\n'
expect_printer_input_result upstream-regex-line-terminator-fixed-string \
    $'a\\nz\n' 0 $'a\\nz\n' -F 'a\nz'
expect_printer_input_result upstream-regex-line-terminator-multiline \
    $'a\nz\n' 0 $'a\nz\n' --multiline 'a\nz'
expect_printer_input_result upstream-regex-line-terminator-pcre2 \
    $'a\nz\n' 1 '' -P 'a\nz'
expect_printer_input_result upstream-regex-line-terminator-auto-hybrid \
    $'a\nz\n' 1 '' --auto-hybrid-regex 'a\nz'
expect_printer_input_result upstream-regex-matcher-multiline-terminator \
    $'abc\nxyz\n' 0 $'abc\nxyz\n' --multiline 'abc\sxyz'
expect_printer_input_result upstream-regex-matcher-crlf-disabled \
    $'abc\r\n' 1 '' --multiline 'abc$'
expect_printer_input_result upstream-regex-matcher-crlf-enabled \
    $'abc\r\n' 0 $'abc\r\n' --crlf --multiline 'abc$'
expect_printer_input_output_nul_escaped upstream-regex-matcher-nul-terminator \
    'x\0abc\0y\0' abc --null-data '^abc$'
expect_printer_input_result upstream-regex-strip-newline-class \
    $'a\n' 0 $'a\n' -o '[a\n]'
expect_printer_input_result upstream-regex-strip-lf-class-keeps-cr \
    $'a\r\n' 0 $'\r\n' -o '[\r\n]'
expect_printer_input_result upstream-regex-matcher-smart-case \
    $'ABC\n' 0 $'ABC\n' --smart-case abc
expect_printer_input_result upstream-regex-matcher-smart-case-mixed \
    $'ABC\n' 1 '' --smart-case aBc

# Ported from grep_searcher::line_buffer tests through normal line searching.
expect_printer_json_input_lines upstream-line-buffer-basics1 \
    $'homer\nlisa\nmaggie' '["homer\n","lisa\n","maggie"]' '.'
expect_printer_json_input_lines upstream-line-buffer-basics2 \
    $'homer\nlisa\nmaggie\n' '["homer\n","lisa\n","maggie\n"]' '.'
expect_printer_json_input_lines upstream-line-buffer-basics3 \
    $'\n' '["\n"]' '^$'
expect_printer_json_input_lines upstream-line-buffer-basics4 \
    $'\n\n' '["\n","\n"]' '^$'
expect_printer_input_result upstream-line-buffer-empty \
    '' 1 '' '.'

# Ported from grep_searcher::lines::tests::line_iter through JSON line events.
expect_printer_json_input_lines upstream-lines-iter-abc \
    'abc' '["abc"]' '^'
expect_printer_json_input_lines upstream-lines-iter-abc-final-newline \
    $'abc\n' '["abc\n"]' '^'
expect_printer_json_input_lines upstream-lines-iter-two-lines-no-final-newline \
    $'abc\nxyz' '["abc\n","xyz"]' '^'
expect_printer_json_input_lines upstream-lines-iter-two-lines-final-newline \
    $'abc\nxyz\n' '["abc\n","xyz\n"]' '^'
expect_printer_json_input_lines upstream-lines-iter-trailing-empty-line \
    $'abc\n\n' '["abc\n","\n"]' '^'
expect_printer_json_input_lines upstream-lines-iter-two-trailing-empty-lines \
    $'abc\n\n\n' '["abc\n","\n","\n"]' '^'
expect_printer_json_input_lines upstream-lines-iter-empty-middle-no-final-newline \
    $'abc\n\nxyz' '["abc\n","\n","xyz"]' '^'
expect_printer_json_input_lines upstream-lines-iter-empty-middle-final-newline \
    $'abc\n\nxyz\n' '["abc\n","\n","xyz\n"]' '^'
expect_printer_json_input_lines upstream-lines-iter-empty-final-line \
    $'abc\nxyz\n\n' '["abc\n","xyz\n","\n"]' '^'
expect_printer_json_input_lines upstream-lines-iter-one-empty-line \
    $'\n' '["\n"]' '^'
expect_printer_input_result upstream-lines-iter-empty-input \
    '' 1 '' '^'

# Ported from grep_searcher::lines::tests::preceding_lines_* through -B output.
expect_printer_input_output upstream-lines-preceding-doc \
    $'abc\nxyz\n' $'abc\nxyz\n' --before-context=1 xyz
expect_printer_path_output upstream-lines-preceding-sherlock \
    $'can extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\n' \
    --before-context=1 dusted
expect_printer_input_output upstream-lines-preceding-short \
    $'a\nb\nc\nd\ne\nf\n' $'a\nb\nc\nd\ne\nf\n' --before-context=5 f
expect_printer_input_output upstream-lines-preceding-empty1 \
    $'\n\n\nd\ne\nf\n' $'\n\n\nd\ne\nf\n' --before-context=5 f
expect_printer_input_output upstream-lines-preceding-empty2 \
    $'a\n\n\nd\ne\nf\n' $'a\n\n\nd\ne\nf\n' --before-context=5 f

# Ported from grep_searcher::searcher::glue basic and empty-line tests.
expect_printer_path_output upstream-searcher-glue-basic1 \
    $'0:For the Doctor Watsons of this world, as opposed to the Sherlock\n129:be, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --byte-offset --no-line-number Sherlock
for runner in run_isolated_rg run_isolated_gg; do
    status=0
    if "$runner" --byte-offset --no-line-number NADA "$TASK_TMP/printer-sherlock.txt" \
        > "$TASK_TMP/upstream-searcher-glue-basic2-$runner"; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 1 && ! -s "$TASK_TMP/upstream-searcher-glue-basic2-$runner" ]] || {
        printf 'expected %s no-match search to exit 1 without output, got %s\n' "$runner" "$status" >&2
        exit 1
    }
done
expect_printer_path_output upstream-searcher-glue-basic3 \
    $'0:For the Doctor Watsons of this world, as opposed to the Sherlock\n65:Holmeses, success in the province of detective work must always\n129:be, to a very large extent, the result of luck. Sherlock Holmes\n193:can extract a clew from a wisp of straw or a flake of cigar ash;\n258:but Doctor Watson has to have it taken out for him and dusted,\n321:and exhibited clearly, with a label attached.\n' \
    --byte-offset --no-line-number a
expect_printer_input_output upstream-searcher-glue-basic4 \
    $'a\nb\n\nc\n\n\nd\n' $'0:a\n' --byte-offset --no-line-number a
expect_printer_path_output upstream-searcher-glue-invert1 \
    $'65:Holmeses, success in the province of detective work must always\n193:can extract a clew from a wisp of straw or a flake of cigar ash;\n258:but Doctor Watson has to have it taken out for him and dusted,\n321:and exhibited clearly, with a label attached.\n' \
    --byte-offset --no-line-number --invert-match Sherlock
expect_printer_path_output upstream-searcher-glue-line-number1 \
    $'1:0:For the Doctor Watsons of this world, as opposed to the Sherlock\n3:129:be, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --line-number --byte-offset Sherlock
expect_printer_path_output upstream-searcher-glue-line-number-invert1 \
    $'2:65:Holmeses, success in the province of detective work must always\n4:193:can extract a clew from a wisp of straw or a flake of cigar ash;\n5:258:but Doctor Watson has to have it taken out for him and dusted,\n6:321:and exhibited clearly, with a label attached.\n' \
    --line-number --byte-offset --invert-match Sherlock

# Ported from grep_searcher::searcher::glue empty_line1-6.
expect_printer_input_result upstream-searcher-glue-empty-line1 \
    '' 1 '' --line-number --byte-offset '^$'
expect_printer_input_result upstream-searcher-glue-empty-line2 \
    $'\n' 0 $'1:0:\n' --line-number --byte-offset '^$'
expect_printer_input_result upstream-searcher-glue-empty-line3 \
    $'\n\n' 0 $'1:0:\n2:1:\n' --line-number --byte-offset '^$'
expect_printer_input_output upstream-searcher-glue-empty-line4 \
    $'a\nb\n\nc\n\n\nd\n' $'3:4:\n5:7:\n6:8:\n' --line-number --byte-offset '^$'
expect_printer_input_output upstream-searcher-glue-empty-line5 \
    $'a\nb\n\nc\n\n\nd' $'3:4:\n5:7:\n6:8:\n' --line-number --byte-offset '^$'
expect_printer_input_output upstream-searcher-glue-empty-line6 \
    $'a\nb\n\nc\n\n\nd\n\n' $'3:4:\n5:7:\n6:8:\n8:11:\n' --line-number --byte-offset '^$'

# Ported from grep_searcher::searcher::glue multiline-overlap tests.
expect_printer_input_output upstream-searcher-glue-multiline-overlap1 \
    $'xxx\nabc\ndefxxxabc\ndefxxx\nxxx' $'4:abc\n8:defxxxabc\n18:defxxx\n' \
    --multiline --byte-offset --no-line-number $'abc\ndef'
expect_printer_input_output upstream-searcher-glue-multiline-overlap2 \
    $'xxx\nabc\ndefabc\ndefxxx\nxxx' $'4:abc\n8:defabc\n15:defxxx\n' \
    --multiline --byte-offset --no-line-number $'abc\ndef'
expect_printer_input_result upstream-searcher-glue-regression-2260 \
    $'GATC\n' 0 $'GATC\n' '^\w+$'

# Ported from grep_searcher::searcher::glue big1 across multiple read buffers.
{
    printf 'a\n'
    for ((index = 0; index < 262172; index++)); do
        printf 'zzz\n'
    done
    printf 'a\n'
} > "$TASK_TMP/upstream-searcher-glue-big1"
printf '0:a\n1048690:a\n' > "$TASK_TMP/upstream-searcher-glue-big1-expected"
for runner in run_isolated_rg run_isolated_gg; do
    "$runner" --byte-offset --no-line-number a "$TASK_TMP/upstream-searcher-glue-big1" \
        > "$TASK_TMP/upstream-searcher-glue-big1-$runner"
    diff -u "$TASK_TMP/upstream-searcher-glue-big1-expected" \
        "$TASK_TMP/upstream-searcher-glue-big1-$runner"
done

# Ported from grep_searcher::searcher::glue context_sherlock1-6 and invert1-2.
expect_printer_file_parity upstream-searcher-glue-context-sherlock1-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --before-context=1 --after-context=1 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock1-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --after-context=1 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock1-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --before-context=1 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock2-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --before-context=1 --after-context=1 ' a '
expect_printer_file_parity upstream-searcher-glue-context-sherlock2-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --after-context=1 ' a '
expect_printer_file_parity upstream-searcher-glue-context-sherlock2-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --before-context=1 ' a '
expect_printer_file_parity upstream-searcher-glue-context-sherlock3-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --before-context=2 --after-context=2 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock3-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --after-context=2 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock3-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --before-context=2 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock4-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --before-context=2 --after-context=2 dusted
expect_printer_file_parity upstream-searcher-glue-context-sherlock4-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --after-context=2 dusted
expect_printer_file_parity upstream-searcher-glue-context-sherlock4-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --before-context=2 dusted
expect_printer_file_parity upstream-searcher-glue-context-sherlock5-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --before-context=2 --after-context=2 'success|attached'
expect_printer_file_parity upstream-searcher-glue-context-sherlock5-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --after-context=2 'success|attached'
expect_printer_file_parity upstream-searcher-glue-context-sherlock5-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --before-context=2 'success|attached'
expect_printer_file_parity upstream-searcher-glue-context-sherlock6-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --before-context=3 --after-context=3 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock6-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --after-context=3 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock6-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --before-context=3 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock-invert1-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --invert-match --before-context=1 --after-context=1 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock-invert1-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --invert-match --before-context=1 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock-invert1-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --invert-match --after-context=1 Sherlock
expect_printer_file_parity upstream-searcher-glue-context-sherlock-invert2-both \
    "$TASK_TMP/data/sherlock" --line-number --byte-offset --invert-match --before-context=1 --after-context=1 ' a '
expect_printer_file_parity upstream-searcher-glue-context-sherlock-invert2-before \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --invert-match --before-context=1 ' a '
expect_printer_file_parity upstream-searcher-glue-context-sherlock-invert2-after \
    "$TASK_TMP/data/sherlock" --no-line-number --byte-offset --invert-match --after-context=1 ' a '

# Ported from grep_searcher::searcher::glue context_code1-3.
cat > "$TASK_TMP/upstream-searcher-glue-code.rs" <<'EOF'
extern crate snap;

use std::io;

fn main() {
    let stdin = io::stdin();
    let stdout = io::stdout();

    // Wrap the stdin reader in a Snappy reader.
    let mut rdr = snap::Reader::new(stdin.lock());
    let mut wtr = stdout.lock();
    io::copy(&mut rdr, &mut wtr).expect("I/O operation failed");
}
EOF
expect_printer_file_parity upstream-searcher-glue-context-code1-both \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --line-number --byte-offset --before-context=2 --after-context=2 stdin
expect_printer_file_parity upstream-searcher-glue-context-code1-after \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --no-line-number --byte-offset --after-context=2 stdin
expect_printer_file_parity upstream-searcher-glue-context-code1-before \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --no-line-number --byte-offset --before-context=2 stdin
expect_printer_file_parity upstream-searcher-glue-context-code2-both \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --line-number --byte-offset --before-context=2 --after-context=2 stdout
expect_printer_file_parity upstream-searcher-glue-context-code2-after \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --no-line-number --byte-offset --after-context=2 stdout
expect_printer_file_parity upstream-searcher-glue-context-code2-before \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --no-line-number --byte-offset --before-context=2 stdout
expect_printer_file_parity upstream-searcher-glue-context-code3-both \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --line-number --byte-offset --before-context=2 --after-context=2 'fn main|let mut rdr'
expect_printer_file_parity upstream-searcher-glue-context-code3-after \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --no-line-number --byte-offset --after-context=2 'fn main|let mut rdr'
expect_printer_file_parity upstream-searcher-glue-context-code3-before \
    "$TASK_TMP/upstream-searcher-glue-code.rs" --no-line-number --byte-offset --before-context=2 'fn main|let mut rdr'

# Ported from grep_searcher::searcher::glue passthru_sherlock1 and invert1.
expect_printer_file_parity upstream-searcher-glue-passthru \
    "$TASK_TMP/data/sherlock" --passthru --byte-offset --no-line-number Sherlock
expect_printer_file_parity upstream-searcher-glue-passthru-invert \
    "$TASK_TMP/data/sherlock" --passthru --byte-offset --no-line-number --invert-match Sherlock

# Ported from grep_searcher::searcher::glue::tests::scratch (lossy sink).
expect_printer_input_output upstream-searcher-glue-scratch-lossy \
    $'For the Doctor Wat\xffsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.' \
    $'1:For the Doctor Wat\uFFFDsons of this world, as opposed to the Sherlock\n3:be, to a very large extent, the result of luck. Sherlock Holmes\n' \
    --encoding utf-8 --line-number Sherlock

# Ported from grep_searcher::searcher::glue regression_3593_invert_max_count_after_context.
expect_printer_input_output upstream-searcher-glue-regression-3593 \
    $'a\nb\nfoo\nc\nfoo\nd\n' $'1:0:a\n2:2:b\n3-4-foo\n' \
    --line-number --byte-offset --invert-match --max-count=2 --after-context=1 '\Afoo'

# Ported from grep_searcher::searcher::glue::tests::regression_3593_invert_max_count_after_context_chunks.
# Goose's CLI stats expose the Rust test's expected 9-byte read count here.
expect_printer_chunked_input_output upstream-searcher-glue-regression-3593-chunks \
    $'a\n' $'NEEDLE\nb\nc\nd\n' $'1:0:a\n2-2-NEEDLE\n' \
    --line-number --byte-offset --invert-match --max-count=1 --after-context=1 NEEDLE

# Ported from grep_searcher::searcher::uft8_bom_sniffing (issue 1638).
expect_printer_input_output upstream-searcher-utf8-bom-sniffing \
    $'\xef\xbb\xbffoo' $'0:foo\n' --byte-offset --no-line-number foo

(
    cd "$TASK_TMP/config-test"
    RIPGREP_CONFIG_PATH=.ripgreprc "$TASK_TMP/gg" sherlock sherlock > "$TASK_TMP/actual"
)
printf 'Sherlock\nSHERLOCK\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

(
    cd "$TASK_TMP/config-test"
    RIPGREP_CONFIG_PATH=config-parser-basic \
        expect_upstream_walk_result upstream-config-parser-basic 2 Sherlock sherlock
)

(
    cd "$TASK_TMP/config-test"
    RIPGREP_CONFIG_PATH=config-parser-behavior \
        expect_upstream_walk_result upstream-config-parser-behavior 0 \
        --sort path --files-with-matches sherlock .
)
printf './.hidden\n./sherlock\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/upstream-config-parser-behavior-rg"

(
    cd "$TASK_TMP/config-test"
    RIPGREP_CONFIG_PATH=config-parser-invalid-utf8 \
        expect_upstream_walk_result upstream-config-parser-invalid-utf8 0
)
printf 'foo\xffbar\n' \
    > "$TASK_TMP/upstream-config-parser-invalid-utf8-known"
compare_file_list_set upstream-config-parser-invalid-utf8 \
    "$TASK_TMP/upstream-config-parser-invalid-utf8-rg" \
    "$TASK_TMP/upstream-config-parser-invalid-utf8-gg" \
    "$TASK_TMP/upstream-config-parser-invalid-utf8-known"

(
    cd "$TASK_TMP/config-test"
    RIPGREP_CONFIG_PATH=.ripgreprc "$TASK_TMP/gg" -e --no-config config-value > "$TASK_TMP/actual"
)
# Ported from flags::defs::test_no_config: --no-config ignores RIPGREP_CONFIG_PATH.
printf '%s\n' '--NO-CONFIG' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

if (
    cd "$TASK_TMP/config-test"
    RIPGREP_CONFIG_PATH=.ripgreprc "$TASK_TMP/gg" --case-sensitive sherlock sherlock > "$TASK_TMP/actual"
); then
    printf 'expected --case-sensitive to override config\n' >&2
    exit 1
else
    config_status=$?
    [[ "$config_status" -eq 1 ]] || exit "$config_status"
fi
[[ ! -s "$TASK_TMP/actual" ]]

if (
    cd "$TASK_TMP/config-test"
    RIPGREP_CONFIG_PATH=.ripgreprc "$TASK_TMP/gg" --no-config sherlock sherlock > "$TASK_TMP/actual"
); then
    printf 'expected --no-config to suppress config options\n' >&2
    exit 1
else
    config_status=$?
    [[ "$config_status" -eq 1 ]] || exit "$config_status"
fi
[[ ! -s "$TASK_TMP/actual" ]]

"$TASK_TMP/gg" --smart-case '\btest\b' regex-word-boundary.txt > "$TASK_TMP/actual"
printf 'tEsT\nnot-test\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o "\b 're \b" regex-word-boundary-space.txt > "$TASK_TMP/actual"
printf " 're \n" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -S word smart-case.txt > "$TASK_TMP/actual"
printf 'Word\nword\nWORD\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -i Word smart-case.txt > "$TASK_TMP/actual"
printf 'Word\nword\nWORD\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -i -S Word smart-case.txt > "$TASK_TMP/actual"
printf 'Word\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -S -i Word smart-case.txt > "$TASK_TMP/actual"
printf 'Word\nword\nWORD\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -S -s word smart-case.txt > "$TASK_TMP/actual"
printf 'word\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_smart_case: --smart-case/-S override prior
# case modes, while later -s/-i options take effect in order.
check_smart_case_order() {
    local label="$1" pattern="$2" expected="$3"
    shift 3
    run_isolated_rg --no-heading --no-filename "$@" "$pattern" \
        "$TASK_TMP/data/smart-case.txt" > "$TASK_TMP/$label-rg"
    run_isolated_gg --no-heading --no-filename "$@" "$pattern" \
        "$TASK_TMP/data/smart-case.txt" > "$TASK_TMP/$label-gg"
    printf '%s' "$expected" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/$label-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/$label-gg"
}
check_smart_case_order sensitive-default word $'word\n'
check_smart_case_order smart-case-long word $'Word\nword\nWORD\n' --smart-case
check_smart_case_order smart-case-short word $'Word\nword\nWORD\n' -S
check_smart_case_order smart-case-after-sensitive word $'Word\nword\nWORD\n' -s -S
check_smart_case_order sensitive-after-smart word $'word\n' -S -s
check_smart_case_order insensitive-after-smart word $'Word\nword\nWORD\n' -S -i
check_smart_case_order smart-after-insensitive Word $'Word\n' -i -S

run_isolated_rg --no-heading --no-filename -S éclair unicode-smart-case.txt \
    > "$TASK_TMP/expected"
run_isolated_gg --no-heading --no-filename -S éclair unicode-smart-case.txt \
    > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

run_isolated_rg --no-heading --no-filename -S Éclair unicode-smart-case.txt \
    > "$TASK_TMP/expected"
run_isolated_gg --no-heading --no-filename -S Éclair unicode-smart-case.txt \
    > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for pattern in '\u00E9clair' '\u{E9}clair' '\u00C9clair' '\u{C9}clair'; do
    run_isolated_rg --no-heading --no-filename --smart-case "$pattern" \
        unicode-smart-case.txt > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename --smart-case "$pattern" \
        unicode-smart-case.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

for pattern in '[é]clair' '[É]clair' '[\u{E9}]clair' '[\u{C9}]clair'; do
    run_isolated_rg --no-heading --no-filename -i "$pattern" \
        unicode-smart-case.txt > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename -i "$pattern" \
        unicode-smart-case.txt > "$TASK_TMP/actual"
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode case-fold mismatch for class pattern: %s\n' "$pattern" >&2
        exit 1
    fi
done

for pattern in '[k]elvin' '[K]elvin' '[\u{6B}]elvin' '[\u{212A}]elvin' \
    '[a-z]elvin' '[A-Z]elvin' '[\u{61}-\u{7A}]elvin' '[^a-z]elvin'; do
    run_isolated_rg --no-heading --no-filename -i "$pattern" \
        "$TASK_TMP/data/unicode-class-kelvin.txt" > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename -i "$pattern" \
        "$TASK_TMP/data/unicode-class-kelvin.txt" > "$TASK_TMP/actual"
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode case-fold mismatch for class pattern: %s\n' "$pattern" >&2
        exit 1
    fi
done

for pattern in '[À-Þ]x' '[\u{C0}-\u{DE}]x'; do
    run_isolated_rg --no-heading --no-filename -i "$pattern" \
        "$TASK_TMP/data/unicode-class-range.txt" > "$TASK_TMP/expected"
    run_isolated_gg --no-heading --no-filename -i "$pattern" \
        "$TASK_TMP/data/unicode-class-range.txt" > "$TASK_TMP/actual"
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode case-fold mismatch for class range: %s\n' "$pattern" >&2
        exit 1
    fi
done

for pattern in '' 'foo' 'Foo' 'foO' 'foo\\' 'foo\w' 'foo\S' \
    'foo[a-z]' 'foo[A-Z]' 'foo[\S\t]' 'foo\\S' 'aBc\w' 'a\u0061' '[\u0061]' \
    '\u0041a' 'a\u{61}'; do
    run_isolated_rg --smart-case "$pattern" "$TASK_TMP/data/smart-case-rust-ast.txt" \
        > "$TASK_TMP/expected"
    [[ -s "$TASK_TMP/expected" ]] || {
        printf 'expected the Rust reference to match smart-case pattern: %s\n' "$pattern" >&2
        exit 1
    }
    run_isolated_gg --smart-case "$pattern" "$TASK_TMP/data/smart-case-rust-ast.txt" \
        > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

for pattern in '\u00E9clair' '\u{E9}clair'; do
    run_isolated_rg "$pattern" "$TASK_TMP/data/unicode-smart-case.txt" > "$TASK_TMP/expected"
    run_isolated_gg "$pattern" "$TASK_TMP/data/unicode-smart-case.txt" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

run_isolated_rg -i '\u{E9}clair' "$TASK_TMP/data/unicode-smart-case.txt" > "$TASK_TMP/expected"
run_isolated_gg -i '\u{E9}clair' "$TASK_TMP/data/unicode-smart-case.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

run_isolated_rg '\u002e' "$TASK_TMP/data/unicode-escape-meta.txt" > "$TASK_TMP/expected"
run_isolated_gg '\u002e' "$TASK_TMP/data/unicode-escape-meta.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for pattern in '\p{Ll}'; do
    run_isolated_rg -s "$pattern" "$TASK_TMP/data/unicode-property.txt" > "$TASK_TMP/expected"
    run_isolated_gg -s "$pattern" "$TASK_TMP/data/unicode-property.txt" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

for pattern in '\p{Ll}' '\p{Lowercase_Letter}' '\p{gc=Ll}' \
    '\p{General_Category=Ll}' '\p{Letter}' '\pL' '\p{Lu}' '\p{Nd}' '\P{Lu}' 'foo\p{Ll}'; do
    run_isolated_rg --smart-case "$pattern" "$TASK_TMP/data/unicode-property.txt" \
        > "$TASK_TMP/expected"
    run_isolated_gg --smart-case "$pattern" "$TASK_TMP/data/unicode-property.txt" \
        > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

run_isolated_rg -i '\p{Ll}' "$TASK_TMP/data/unicode-property.txt" > "$TASK_TMP/expected"
run_isolated_gg -i '\p{Ll}' "$TASK_TMP/data/unicode-property.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for pattern in '\P{Lu}' '[\P{Lu}A]' '\P{Alphabetic}' \
    '[\P{Alphabetic}A]' '\P{Greek}'; do
    rg_status=0
    if run_isolated_rg -i "$pattern" "$TASK_TMP/data/unicode-casefold-property.txt" \
        > "$TASK_TMP/expected"; then
        rg_status=0
    else
        rg_status=$?
    fi
    gg_status=0
    if run_isolated_gg -i "$pattern" "$TASK_TMP/data/unicode-casefold-property.txt" \
        > "$TASK_TMP/actual"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$rg_status" -ne 0 || "$gg_status" -ne 0 ]]; then
        printf 'Unicode case-fold property exit mismatch: %s (rg=%s gg=%s)\n' \
            "$pattern" "$rg_status" "$gg_status" >&2
        exit 1
    fi
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode case-fold mismatch for negated property: %s\n' "$pattern" >&2
        exit 1
    fi
done

run_isolated_rg --smart-case -e '\P{Lu}' -e 'A' \
    "$TASK_TMP/data/unicode-casefold-property.txt" > "$TASK_TMP/expected"
run_isolated_gg --smart-case -e '\P{Lu}' -e 'A' \
    "$TASK_TMP/data/unicode-casefold-property.txt" > "$TASK_TMP/actual"
if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
    printf 'Unicode smart-case mismatch for a negated property pattern set\n' >&2
    exit 1
fi

run_isolated_rg --smart-case -e '\p{Ll}' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/expected"
run_isolated_gg --smart-case -e '\p{Ll}' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for pattern in '[\p{Ll}]' '[\p{gc=Ll}]' '[\pL]' \
    '[\p{Ll}0-9]' '[a-z\p{Lu}]' '[\p{Ll}\p{Lu}]' \
    '[\p{Ll}\]]'; do
    run_isolated_rg --smart-case "$pattern" "$TASK_TMP/data/unicode-property.txt" \
        > "$TASK_TMP/expected"
    run_isolated_gg --smart-case "$pattern" "$TASK_TMP/data/unicode-property.txt" \
        > "$TASK_TMP/actual"
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode property class parity mismatch: %s\n' "$pattern" >&2
        exit 1
    fi
done
run_isolated_rg --smart-case '[-\p{Ll}]' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/expected"
run_isolated_gg --smart-case '[-\p{Ll}]' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg -s '[\P{Lu}a]' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/expected"
run_isolated_gg -s '[\P{Lu}a]' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg -i '[\p{Ll}K]' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/expected"
run_isolated_gg -i '[\p{Ll}K]' "$TASK_TMP/data/unicode-property.txt" \
    > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for pattern in '[a-z&&b-y&&c-x]' '[[a-z]&&[m-z]]' '[a-w&&[^c-g]z]' \
    '[\p{Greek}&&\P{Lu}]' '[\p{Greek}--\P{Lu}]' \
    '[\p{Greek}~~\p{scx:Greek}]' '[[^\p{Greek}]&&[^\p{Lu}]]' \
    '[\p{Greek}--\p{Lu}]' '[\p{Greek}&&\p{Alphabetic}]' \
    '[[\p{Greek}]--[\P{Lu}]]' '[[:alpha:]--[:ascii:]]' \
    '[[\p{Greek}][\p{Cyrillic}]]' '[^[\p{Greek}&&\P{Lu}]]' \
    '[^\w&&\d]' '[[[^\w]&&[^\d]]]' '[\P{Lu}&&\p{Greek}]'; do
    rg_status=0
    if run_isolated_rg "$pattern" "$TASK_TMP/data/unicode-class-set.txt" \
        > "$TASK_TMP/expected"; then
        rg_status=0
    else
        rg_status=$?
    fi
    gg_status=0
    if run_isolated_gg "$pattern" "$TASK_TMP/data/unicode-class-set.txt" \
        > "$TASK_TMP/actual"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$rg_status" -gt 1 || "$gg_status" -gt 1 || "$rg_status" -ne "$gg_status" ]]; then
        printf 'Unicode class-set exit mismatch: %s (rg=%s gg=%s)\n' \
            "$pattern" "$rg_status" "$gg_status" >&2
        exit 1
    fi
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode class-set mismatch: %s\n' "$pattern" >&2
        exit 1
    fi
done

run_isolated_rg -i '[\p{Greek}&&\p{Lu}]' \
    "$TASK_TMP/data/unicode-class-set.txt" > "$TASK_TMP/expected"
run_isolated_gg -i '[\p{Greek}&&\p{Lu}]' \
    "$TASK_TMP/data/unicode-class-set.txt" > "$TASK_TMP/actual"
if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
    printf '%s\n' 'Case-insensitive Unicode class intersection mismatch' >&2
    exit 1
fi
run_isolated_rg -i '[abc&&b-c]' \
    "$TASK_TMP/data/unicode-class-set.txt" > "$TASK_TMP/expected"
run_isolated_gg -i '[abc&&b-c]' \
    "$TASK_TMP/data/unicode-class-set.txt" > "$TASK_TMP/actual"
if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
    printf '%s\n' 'Case-insensitive literal class intersection mismatch' >&2
    exit 1
fi

for pattern in '\p{Alphabetic}' '\p{alpha}' '\p{ahex}' '\p{White_Space}' \
    '\p{Emoji}' '\p{Join_Control}' '\p{ASCII}' '\p{Assigned}' '\p{Any}' \
    '\P{Alphabetic}' '\P{Assigned}' '\P{Any}' '[\p{Alphabetic}0-9]' \
    '[\p{ASCII}]' '[\p{Any}]'; do
    rg_status=0
    if run_isolated_rg -s "$pattern" "$TASK_TMP/data/unicode-binary-property.txt" \
        > "$TASK_TMP/expected"; then
        rg_status=0
    else
        rg_status=$?
    fi
    gg_status=0
    if run_isolated_gg -s "$pattern" "$TASK_TMP/data/unicode-binary-property.txt" \
        > "$TASK_TMP/actual"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$rg_status" -gt 1 || "$gg_status" -gt 1 || "$rg_status" -ne "$gg_status" ]]; then
        printf 'Unicode binary property exit mismatch: %s (rg=%s gg=%s)\n' \
            "$pattern" "$rg_status" "$gg_status" >&2
        exit 1
    fi
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode binary property parity mismatch: %s\n' "$pattern" >&2
        exit 1
    fi
done

for pattern in '\p{Greek}' '\p{Grek}' '\p{sc=Greek}' \
    '\p{Script=Grek}' '\p{sc:Greek}' '\P{sc=Greek}' \
    '\p{sc!=Greek}' '\P{sc!=Greek}' \
    '\p{scx=Hira}' '\p{Script_Extensions=Hiragana}' \
    '\p{scx:Hira}' '\P{scx=Hira}' '[\p{scx=Hira}0-9]' \
    '[\P{scx!=Hira}0-9]'; do
    rg_status=0
    if run_isolated_rg -s "$pattern" "$TASK_TMP/data/unicode-script-property.txt" \
        > "$TASK_TMP/expected"; then
        rg_status=0
    else
        rg_status=$?
    fi
    gg_status=0
    if run_isolated_gg -s "$pattern" "$TASK_TMP/data/unicode-script-property.txt" \
        > "$TASK_TMP/actual"; then
        gg_status=0
    else
        gg_status=$?
    fi
    if [[ "$rg_status" -gt 1 || "$gg_status" -gt 1 || "$rg_status" -ne "$gg_status" ]]; then
        printf 'Unicode script property exit mismatch: %s (rg=%s gg=%s)\n' \
            "$pattern" "$rg_status" "$gg_status" >&2
        exit 1
    fi
    if ! diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"; then
        printf 'Unicode script property parity mismatch: %s\n' "$pattern" >&2
        exit 1
    fi
done

# Ported from flags::defs::test_max_depth: aliases, attached forms, and precedence.
"$TASK_TMP/gg" --maxdepth 2 far max-depth > "$TASK_TMP/actual"
printf 'max-depth/one/pass:far\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -d 2 far max-depth > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --max-depth 3 --max-depth 2 far max-depth > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --max-depth=2 far max-depth > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --maxdepth=2 far max-depth > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf 'max-depth/one/pass:far\nmax-depth/one/too/many:far\n' \
    > "$TASK_TMP/max-depth-known"
for max_depth_args in '--max-depth 5' '-d 5' '--maxdepth 5' '--max-depth 5 --max-depth=10'; do
    read -r -a max_depth_options <<< "$max_depth_args"
    run_isolated_rg --sort path "${max_depth_options[@]}" far max-depth \
        > "$TASK_TMP/expected"
    run_isolated_gg --sort path "${max_depth_options[@]}" far max-depth \
        > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/max-depth-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/max-depth-known" "$TASK_TMP/actual"
done

# Ported from ignore::walk::tests::max_depth.
expect_upstream_walk_status upstream-walk-max-depth-zero 1 \
    --max-depth 0 "$TASK_TMP/walk-max-depth"
for depth in 1 2 3; do
    case "$depth" in
        1) printf '%s\n' "$TASK_TMP/walk-max-depth/foo" > "$TASK_TMP/expected-known" ;;
        2) printf '%s\n' "$TASK_TMP/walk-max-depth/a/foo" \
            "$TASK_TMP/walk-max-depth/foo" > "$TASK_TMP/expected-known" ;;
        3) printf '%s\n' "$TASK_TMP/walk-max-depth/a/b/foo" \
            "$TASK_TMP/walk-max-depth/a/foo" "$TASK_TMP/walk-max-depth/foo" \
            > "$TASK_TMP/expected-known" ;;
    esac
    run_isolated_rg --sort path --max-depth "$depth" --files \
        "$TASK_TMP/walk-max-depth" > "$TASK_TMP/expected"
    run_isolated_gg --sort path --max-depth "$depth" --files \
        "$TASK_TMP/walk-max-depth" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
done

# Port the CLI-visible hidden-directory depth boundary from
# incremental::tests::hidden_directories_outside_depth_limits.
for depth in 2 3; do
    case "$depth" in
        2) printf '%s\n' "$TASK_TMP/walk-max-depth/a/foo" \
            "$TASK_TMP/walk-max-depth/foo" > "$TASK_TMP/expected-known" ;;
        3) printf '%s\n' "$TASK_TMP/walk-max-depth/a/.hidden/file" \
            "$TASK_TMP/walk-max-depth/a/b/foo" "$TASK_TMP/walk-max-depth/a/foo" \
            "$TASK_TMP/walk-max-depth/foo" > "$TASK_TMP/expected-known" ;;
    esac
    run_isolated_rg --hidden --sort path --max-depth "$depth" --files \
        "$TASK_TMP/walk-max-depth" > "$TASK_TMP/expected"
    run_isolated_gg --hidden --sort path --max-depth "$depth" --files \
        "$TASK_TMP/walk-max-depth" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
done

# Ported from ignore::walk::tests::max_depth_does_not_load_unreachable_ignore_files.
run_isolated_rg --sort path --max-depth 1 --files \
    "$TASK_TMP/walk-max-depth-ignore" > "$TASK_TMP/expected" 2> "$TASK_TMP/expected-error"
run_isolated_gg --sort path --max-depth 1 --files \
    "$TASK_TMP/walk-max-depth-ignore" > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-error"
printf '%s\n' "$TASK_TMP/walk-max-depth-ignore/visible" > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/expected-error" && ! -s "$TASK_TMP/actual-error" ]] || {
    printf 'max-depth traversal parsed an unreachable invalid ignore file\n' >&2
    exit 1
}

# Ported from ignore::walk::tests::max_filesize.
for size in 0 500 50000; do
    case "$size" in
        0) printf '%s\n' "$TASK_TMP/walk-max-filesize/foo" > "$TASK_TMP/expected-known" ;;
        500) printf '%s\n' "$TASK_TMP/walk-max-filesize/a/bar" \
            "$TASK_TMP/walk-max-filesize/a/baz" "$TASK_TMP/walk-max-filesize/bar" \
            "$TASK_TMP/walk-max-filesize/foo" > "$TASK_TMP/expected-known" ;;
        50000) printf '%s\n' "$TASK_TMP/walk-max-filesize/a/bar" \
            "$TASK_TMP/walk-max-filesize/a/baz" "$TASK_TMP/walk-max-filesize/a/foo" \
            "$TASK_TMP/walk-max-filesize/bar" "$TASK_TMP/walk-max-filesize/baz" \
            "$TASK_TMP/walk-max-filesize/foo" > "$TASK_TMP/expected-known" ;;
    esac
    run_isolated_rg --sort path --max-filesize "$size" --files \
        "$TASK_TMP/walk-max-filesize" > "$TASK_TMP/expected"
    run_isolated_gg --sort path --max-filesize "$size" --files \
        "$TASK_TMP/walk-max-filesize" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
done

# Ported from ignore::incremental::tests::max_filesize.
(
    cd "$TASK_TMP/walk-incremental-max-filesize"
    printf 'at-limit\ndir/descendant\nempty\n' \
        > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-max-filesize 0 \
        --sort path --max-filesize 5 --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-max-filesize-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-max-filesize-gg"
)

# Ported from ignore::incremental::tests::max_filesize_respects_follow_links.
(
    cd "$TASK_TMP/walk-incremental-max-filesize-links"
    : > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-incremental-max-filesize-follow 1 \
        --sort path --max-filesize 10 --files -L
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-max-filesize-follow-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-incremental-max-filesize-follow-gg"
)

# Ported from ignore::walk::tests::max_filesize_respects_filter_entry.
for size in none 0 500; do
    options=(--glob '!**/skip' --glob '!**/skipdir/**')
    case "$size" in
        none)
            printf '%s\n' "$TASK_TMP/walk-max-filesize-filter/a/boundary" \
                "$TASK_TMP/walk-max-filesize-filter/a/keep" \
                "$TASK_TMP/walk-max-filesize-filter/keep" \
                "$TASK_TMP/walk-max-filesize-filter/large" > "$TASK_TMP/expected-known"
            ;;
        0)
            options+=(--max-filesize 0)
            printf '%s\n' "$TASK_TMP/walk-max-filesize-filter/a/keep" > "$TASK_TMP/expected-known"
            ;;
        500)
            options+=(--max-filesize 500)
            printf '%s\n' "$TASK_TMP/walk-max-filesize-filter/a/boundary" \
                "$TASK_TMP/walk-max-filesize-filter/a/keep" \
                "$TASK_TMP/walk-max-filesize-filter/keep" > "$TASK_TMP/expected-known"
            ;;
    esac
    run_isolated_rg --sort path "${options[@]}" --files \
        "$TASK_TMP/walk-max-filesize-filter" > "$TASK_TMP/expected"
    run_isolated_gg --sort path "${options[@]}" --files \
        "$TASK_TMP/walk-max-filesize-filter" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
done

if "$TASK_TMP/gg" -d 0 far max-depth > "$TASK_TMP/actual"; then
    printf '%s\n' 'expected --max-depth 0 to skip directory contents' >&2
    exit 1
else
    test "$?" -eq 1
fi

"$TASK_TMP/gg" -n -B1 target context-compact.txt > "$TASK_TMP/actual"
printf '10000-filler\n10001:target\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_trim: default, enabled, then reset.
for trim_mode in default enabled reset; do
    case "$trim_mode" in
        default) trim_args=() ;;
        enabled) trim_args=(--trim) ;;
        reset) trim_args=(--trim --no-trim) ;;
    esac
    run_isolated_rg -n -B1 -A2 "${trim_args[@]}" Holmeses trim.txt \
        > "$TASK_TMP/trim-$trim_mode-rg"
    run_isolated_gg -n -B1 -A2 "${trim_args[@]}" Holmeses trim.txt \
        > "$TASK_TMP/trim-$trim_mode-gg"
    diff -u "$TASK_TMP/trim-$trim_mode-rg" "$TASK_TMP/trim-$trim_mode-gg"
done

"$TASK_TMP/gg" -n -B1 -A2 --trim --no-trim Holmeses trim.txt > "$TASK_TMP/actual"
printf '2-    For the Doctor Watsons of this world, as opposed to the Sherlock\n3:  Holmeses, success in the province of detective work must always\n4-\tbe, to a very large extent, the result of luck. Sherlock Holmes\n5-     can extract a clew from a wisp of straw or a flake of cigar ash;\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -B1 -A2 --trim Holmeses trim.txt > "$TASK_TMP/actual"
printf '2-For the Doctor Watsons of this world, as opposed to the Sherlock\n3:Holmeses, success in the province of detective work must always\n4-be, to a very large extent, the result of luck. Sherlock Holmes\n5-can extract a clew from a wisp of straw or a flake of cigar ash;\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

expect_printer_input_output printer-trim-ascii \
    $'   Watson' $'Watson\n' --trim Watson
expect_printer_input_output printer-trim-ascii-multiline \
    $'   Watson' $'Watson\n' --multiline --trim '(?s:.{0})Watson'
expect_printer_input_output printer-trim-ascii-with-line-term \
    $'\n   Watson' $'1-\n2:Watson\n' --trim --line-number --before-context=1 Watson

"$TASK_TMP/gg" -n -B1 -A2 --trim '\s+Holmeses' trim.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --trim -o '\s+Holmeses' trim.txt > "$TASK_TMP/actual"
printf 'Holmeses\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --trim --vimgrep --no-filename Holmeses trim.txt > "$TASK_TMP/actual"
printf '3:1:Holmeses, success in the province of detective work must always\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --with-filename -M26 test max-columns-matches.txt > "$TASK_TMP/actual"
printf 'max-columns-matches.txt:test\nmax-columns-matches.txt:[Omitted long matching line]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --max-columns 26 test max-columns-matches.txt > "$TASK_TMP/actual"
printf 'test\n[Omitted long matching line]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --max-columns=26 test max-columns-matches.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -M 26 test max-columns-matches.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -M0 test max-columns-matches.txt > "$TASK_TMP/actual"
printf 'test\ntest abcdefghijklmnopqrstuvwxyz test\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --with-filename -M20 -C1 test max-columns-context.txt > "$TASK_TMP/actual"
printf 'max-columns-context.txt:test\nmax-columns-context.txt-[Omitted long context line]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --max-columns-preview -M8 test max-columns-matches.txt > "$TASK_TMP/actual"
printf 'test\ntest abc [... omitted end of long line]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --max-columns-preview -M8 -C1 test max-columns-context.txt > "$TASK_TMP/actual"
printf 'test\nabcdefgh [... omitted end of long line]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --trim --max-columns-preview -M8 Holmeses trim.txt > "$TASK_TMP/actual"
printf 'Holmeses [... omitted end of long line]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --trim --max-columns-preview -M8 --color=always --colors=path:none --no-filename abc trim-max-columns-preview.txt > "$TASK_TMP/actual"
printf '01234567 [... 1 more match]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for threads in 1 2; do
    for color_and_spec in 'ansi match:bg:blue true' 'ansi match:fg:white false' 'never match:bg:blue false'; do
        read -r color spec should_clear <<< "$color_and_spec"
        "$TASK_TMP/gg" --threads "$threads" --color "$color" --colors=match:none \
            --colors "$spec" me "$TASK_TMP/color-background" > "$TASK_TMP/actual"
        if rg -F -q $'\x1b[K' "$TASK_TMP/actual"; then
            has_clear=true
        else
            has_clear=false
        fi
        [[ "$has_clear" == "$should_clear" ]] || {
            printf 'expected color=%s spec=%s threads=%s clear=%s, got %s\n' \
                "$color" "$spec" "$threads" "$should_clear" "$has_clear" >&2
            exit 1
        }
    done
done

"$TASK_TMP/gg" --multiline --trim --max-columns-preview -M8 --color=always --colors=path:none --no-filename 'a\n?bc' trim-max-columns-preview.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --multiline --trim --max-columns-preview -M8 --only-matching --no-filename '.*a\n?bc.*' trim-max-columns-preview.txt > "$TASK_TMP/actual"
printf '01234567 [... 0 more matches]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --multiline --trim --max-columns-preview -M8 --vimgrep --no-filename '.*a\n?bc.*' trim-max-columns-preview.txt > "$TASK_TMP/actual"
printf '1:1:01234567 [... 0 more matches]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -r FooBar Sherlock replace.txt > "$TASK_TMP/actual"
printf 'FooBar met FooBar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --replace=FooBar Sherlock replace.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -rFooBar Sherlock replace.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -r '$2, $1' '([A-Z][a-z]+) ([A-Z][a-z]+)' replace.txt > "$TASK_TMP/actual"
printf 'Watson, Doctor\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -r '$last, $first' '(?P<first>[A-Z][a-z]+) (?P<last>[A-Z][a-z]+)' replace.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -o -r '$1' 'of (\w+)' replace.txt > "$TASK_TMP/actual"
printf 'this\nluck\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -F -r xxx foo replace.txt > "$TASK_TMP/actual"
printf 'xxx xxx xxx\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --with-filename -M26 -rfoo test max-columns-matches.txt > "$TASK_TMP/actual"
printf 'max-columns-matches.txt:foo\nmax-columns-matches.txt:[Omitted long line with 2 matches]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_replace: long form with a dash-leading value.
run_isolated_rg --no-filename --replace -foo foo replace.txt > "$TASK_TMP/replace-dash-rg"
run_isolated_gg --no-filename --replace -foo foo replace.txt > "$TASK_TMP/replace-dash-gg"
printf '%s\n' '-foo -foo -foo' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/replace-dash-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/replace-dash-gg"
"$TASK_TMP/gg" --no-filename -r -foo foo replace.txt > "$TASK_TMP/actual"
printf '%s\n' '-foo -foo -foo' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -r first -rsecond foo replace.txt > "$TASK_TMP/actual"
printf 'second second second\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename -r '' foo replace.txt > "$TASK_TMP/actual"
printf '  \n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

run_replace_case() {
    local path="$1" pattern="$2" replacement="$3" expected="$4"
    "$TASK_TMP/gg" --no-filename --replace "$replacement" "$pattern" "$path" > "$TASK_TMP/actual"
    printf '%s' "$expected" > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
}

run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test $foo test' $'test xxx test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test$footest' $'test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test${foo}test' $'testxxxtest\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test$2test' $'test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test${2}test' $'testtest\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test $$foo test' $'test $foo test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test $foo' $'test xxx\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' '$foo test' $'xxx test\n'
run_replace_case replace-adjacent.txt '(?P<bar>yyy)(?P<foo>xxx)' 'test $bar$foo' $'test yyyxxx\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test $ test' $'test $ test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test ${} test' $'test ${} test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test ${ } test' $'test ${ } test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test ${a b} test' $'test ${a b} test\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test ${foo' $'test ${foo\n'
run_replace_case replace-interpolation.txt '(?P<foo>xxx)' 'test ${foo} test' $'test xxx test\n'

printf 'x\na\ny\n' > "$TASK_TMP/data/multiline-anchor-simple.txt"
"$TASK_TMP/gg" --multiline '^a$' multiline-anchor-simple.txt > "$TASK_TMP/actual"
printf 'a\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

mkdir -p "$TASK_TMP/r3180"
printf ' b b b b b b b b\nc\n' > "$TASK_TMP/r3180/haystack"
(
    cd "$TASK_TMP/r3180"
    "$TASK_TMP/gg" '(^|[^a-z])((([a-z]+)?)\s)?b(\s([a-z]+)?)($|[^a-z])' haystack -U -rx > "$TASK_TMP/actual"
)
printf 'xbxbx\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

mkdir -p "$TASK_TMP/r251"
printf 'привет\nПривет\nПрИвЕт' > "$TASK_TMP/r251/foo"
(
    cd "$TASK_TMP/r251"
    "$TASK_TMP/gg" -i привет > "$TASK_TMP/actual"
)
printf 'foo:привет\nfoo:Привет\nfoo:ПрИвЕт\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf 'K\nk\nK\n' > "$TASK_TMP/data/unicode-case-fold.txt"
"$TASK_TMP/gg" --no-filename -i K "$TASK_TMP/data/unicode-case-fold.txt" > "$TASK_TMP/actual"
printf 'K\nk\nK\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --no-unicode -i K "$TASK_TMP/data/unicode-case-fold.txt" > "$TASK_TMP/actual"
printf 'K\nk\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --no-filename --no-unicode --unicode -i K "$TASK_TMP/data/unicode-case-fold.txt" > "$TASK_TMP/actual"
printf 'K\nk\nK\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_no_pcre2_unicode and test_no_unicode.
run_isolated_rg --no-filename -i --no-pcre2-unicode K "$TASK_TMP/data/unicode-case-fold.txt" > "$TASK_TMP/expected"
run_isolated_gg --no-filename -i --no-pcre2-unicode K "$TASK_TMP/data/unicode-case-fold.txt" > "$TASK_TMP/actual"
printf 'K\nk\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

for options in \
    '--no-pcre2-unicode --pcre2-unicode' \
    '--no-unicode --pcre2-unicode' \
    '--no-pcre2-unicode --unicode'; do
    read -r -a flags <<< "$options"
    run_isolated_rg --no-filename -i "${flags[@]}" K "$TASK_TMP/data/unicode-case-fold.txt" > "$TASK_TMP/expected"
    run_isolated_gg --no-filename -i "${flags[@]}" K "$TASK_TMP/data/unicode-case-fold.txt" > "$TASK_TMP/actual"
    printf 'K\nk\nK\n' > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

printf '%s\n' '#!/usr/bin/env bash' '' 'zero=one' '' 'a=one' '' 'if true; then' $'\ta=(' $'\t\ta' $'\t\tb' $'\t\tc' $'\t)' $'\ttrue' 'fi' '' 'a=two' '' 'b=one' '});' > "$TASK_TMP/data/regression-r2095.txt"
"$TASK_TMP/gg" --line-number --multiline --only-matching --replace '${value}' \
    '^(?P<indent>\s*)a=(?P<value>(?ms:[(].*?[)])|.*?)$' \
    regression-r2095.txt > "$TASK_TMP/actual"
printf '4:one\n8:(\n9:\t\ta\n10:\t\tb\n11:\t\tc\n12:\t)\n15:two\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

cat > "$TASK_TMP/data/regression-r2208.txt" <<'EOF'
# Compile requirements.txt files from all found or specified requirements.in files (compile).
# Use -h to include hashes, -u dep1,dep2... to upgrade specific dependencies, and -U to upgrade all.
pipc () {  # [-h] [-U|-u <pkgspec>[,<pkgspec>...]] [<reqs-in>...] [-- <pip-compile-arg>...]
    emulate -L zsh
    unset REPLY
    if [[ $1 == --help ]] { zpy $0; return }
    [[ $ZPY_PROCS ]] || return

    local gen_hashes upgrade upgrade_csv
    while [[ $1 == -[hUu] ]] {
        if [[ $1 == -h ]] { gen_hashes=--generate-hashes; shift   }
        if [[ $1 == -U ]] { upgrade=1;                    shift   }
        if [[ $1 == -u ]] { upgrade=1; upgrade_csv=$2;    shift 2 }
    }
}
EOF
r2208_pattern='^(?P<predoc>\n?(# .*\n)*)(alias (?P<aname>pipc)="[^"]+"|(?P<fname>pipc) \(\) \{)(  #(?P<usage> .+))?'
"$TASK_TMP/gg" -N -U -r '$usage' \
    "$r2208_pattern" \
    regression-r2208.txt > "$TASK_TMP/actual"
printf ' [-h] [-U|-u <pkgspec>[,<pkgspec>...]] [<reqs-in>...] [-- <pip-compile-arg>...]\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_json: JSON and its reset preserve later output modes.
mkdir -p "$TASK_TMP/json-mode-flags"
printf 'hit\nkeep\n' > "$TASK_TMP/json-mode-flags/one.txt"
(
    cd "$TASK_TMP/json-mode-flags"
    run_isolated_rg --json --no-json hit one.txt > "$TASK_TMP/json-mode-expected"
    run_isolated_gg --json --no-json hit one.txt > "$TASK_TMP/json-mode-actual"
    printf 'hit\n' > "$TASK_TMP/json-mode-known"
    diff -u "$TASK_TMP/json-mode-known" "$TASK_TMP/json-mode-expected"
    diff -u "$TASK_TMP/json-mode-known" "$TASK_TMP/json-mode-actual"

    run_isolated_rg --json --files --no-json > "$TASK_TMP/json-mode-expected"
    run_isolated_gg --json --files --no-json > "$TASK_TMP/json-mode-actual"
    printf 'one.txt\n' > "$TASK_TMP/json-mode-known"
    diff -u "$TASK_TMP/json-mode-known" "$TASK_TMP/json-mode-expected"
    diff -u "$TASK_TMP/json-mode-known" "$TASK_TMP/json-mode-actual"

    run_isolated_rg --json -l --no-json hit one.txt > "$TASK_TMP/json-mode-expected"
    run_isolated_gg --json -l --no-json hit one.txt > "$TASK_TMP/json-mode-actual"
    printf 'one.txt\n' > "$TASK_TMP/json-mode-known"
    diff -u "$TASK_TMP/json-mode-known" "$TASK_TMP/json-mode-expected"
    diff -u "$TASK_TMP/json-mode-known" "$TASK_TMP/json-mode-actual"
)

"$TASK_TMP/gg" --json -B1 hit json.txt > "$TASK_TMP/actual"
jq -e -s 'length == 5 and .[0].type == "begin" and .[0].data.path.text == "json.txt" and .[1].type == "context" and .[1].data.lines.text == "before\n" and .[1].data.absolute_offset == 0 and .[2].type == "match" and .[2].data.lines.text == "hit \"quoted\"\n" and .[2].data.line_number == 2 and .[2].data.absolute_offset == 7 and .[2].data.submatches[0].match.text == "hit" and .[2].data.submatches[0].start == 0 and .[2].data.submatches[0].end == 3 and .[3].type == "end" and .[4].type == "summary"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json --max-count 1 Watson json-max-matches.txt > "$TASK_TMP/actual"
jq -e -s 'length == 4 and .[0].type == "begin" and .[1].type == "match" and .[1].data.line_number == 1 and .[2].type == "end" and .[2].data.binary_offset == null and .[3].type == "summary"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json --after-context 2 --max-count 1 d json-max-matches-context.txt > "$TASK_TMP/actual"
jq -e -s 'length == 6 and .[0].type == "begin" and .[1].type == "match" and .[1].data.lines.text == "d\n" and .[2].type == "context" and .[2].data.lines.text == "e\n" and .[3].type == "context" and .[3].data.lines.text == "d\n" and .[4].type == "end" and .[5].type == "summary"' "$TASK_TMP/actual" > /dev/null

set +e
"$TASK_TMP/gg" --json DOES_NOT_MATCH json.txt > "$TASK_TMP/actual"
json_no_match_status=$?
set -e
[[ "$json_no_match_status" -eq 1 ]] || {
    printf 'expected a no-match JSON search to exit 1, got %s\n' "$json_no_match_status" >&2
    exit 1
}
jq -e -s 'length == 1 and .[0].type == "summary"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json -r '<$0>' hit json.txt > "$TASK_TMP/actual"
jq -e -s '.[1].type == "match" and .[1].data.submatches[0].replacement.text == "<hit>"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json '(?-u)\xFF' json-bytes.txt > "$TASK_TMP/actual"
jq -e -s 'length == 4 and .[1].type == "match" and .[1].data.lines.bytes == "/wo=" and .[1].data.submatches[0].match.bytes == "/w=="' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json --crlf -B1 'hit$' json-crlf.txt > "$TASK_TMP/actual"
jq -e -s 'length == 5 and .[1].type == "context" and .[1].data.lines.text == "before\r\n" and .[2].type == "match" and .[2].data.lines.text == "hit\r\n" and .[2].data.absolute_offset == 8 and .[2].data.submatches[0].match.text == "hit" and .[2].data.submatches[0].end == 3' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json hit json-crlf.txt > "$TASK_TMP/actual"
jq -e -s '.[1].type == "match" and .[1].data.lines.text == "hit\r\n" and .[1].data.submatches[0].match.text == "hit" and .[1].data.submatches[0].end == 3' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json '(?-u).+' json-base64.txt > "$TASK_TMP/actual"
jq -e -s '[.[] | select(.type == "match") | .data.submatches[0].match.bytes] == ["/w==", "/2Y=", "/2Zv", "/2Zvbw==", "/2Zvb2I=", "/2Zvb2Jh", "/2Zvb2Jhcg=="]' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json Watson json-binary.txt > "$TASK_TMP/actual"
jq -e -s 'length == 4 and .[0].type == "begin" and .[1].type == "match" and .[1].data.line_number == 1 and .[2].type == "end" and .[2].data.binary_offset == 212 and .[3].type == "summary"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json --multiline -C1 '\.a[0-9]\n\.b[0-9]|\.c[0-9]' json-multiline.txt > "$TASK_TMP/actual"
jq -e -s 'length == 7 and .[1].type == "context" and .[1].data.lines.text == "pre\n" and .[1].data.absolute_offset == 0 and .[2].type == "match" and .[2].data.lines.text == ".a1\n.b2 .a3\n.b4\n" and .[2].data.line_number == 2 and .[2].data.absolute_offset == 4 and .[2].data.submatches[0].match.text == ".a1\n.b2" and .[2].data.submatches[0].start == 0 and .[2].data.submatches[0].end == 7 and .[2].data.submatches[1].match.text == ".a3\n.b4" and .[2].data.submatches[1].start == 8 and .[2].data.submatches[1].end == 15 and .[3].data.lines.text == ".c5\n" and .[3].data.absolute_offset == 20 and .[4].type == "context" and .[4].data.lines.text == "post\n" and .[4].data.absolute_offset == 24 and .[5].type == "end" and .[6].type == "summary"' "$TASK_TMP/actual" > /dev/null

(
    cd "$TASK_TMP/data"
    run_isolated_rg --json --multiline -C1 --invert-match Sherlock sherlock
) > "$TASK_TMP/invert-json-expected"
(
    cd "$TASK_TMP/data"
    "$TASK_TMP/gg" --json --multiline -C1 --invert-match Sherlock sherlock
) > "$TASK_TMP/invert-json-actual"
jq -s -S -c '[.[] | select(.type == "match" or .type == "context") | {type, data: {lines: .data.lines.text, line_number: .data.line_number, absolute_offset: .data.absolute_offset, submatches: [.data.submatches[]? | {start, end, match: .match.text}]}}]' "$TASK_TMP/invert-json-expected" > "$TASK_TMP/invert-json-expected-events"
jq -s -S -c '[.[] | select(.type == "match" or .type == "context") | {type, data: {lines: .data.lines.text, line_number: .data.line_number, absolute_offset: .data.absolute_offset, submatches: [.data.submatches[]? | {start, end, match: .match.text}]}}]' "$TASK_TMP/invert-json-actual" > "$TASK_TMP/invert-json-actual-events"
diff -u "$TASK_TMP/invert-json-expected-events" "$TASK_TMP/invert-json-actual-events"
jq -e -s '[.[] | select(.type == "match") | .data.line_number] == [2, 4, 5, 6] and [.[] | select(.type == "context") | .data.line_number] == [1, 3] and ([.[] | select(.type == "match") | .data.submatches] | all(. == [])) and ([.[] | select(.type == "end") | .data.stats] | all(.matched_lines == 4 and .matches == 0))' "$TASK_TMP/invert-json-actual" > /dev/null

"$TASK_TMP/gg" --json --multiline -C1 -r '[$0]' '\.a[0-9]\n\.b[0-9]|\.c[0-9]' json-multiline.txt > "$TASK_TMP/actual"
jq -e -s '.[2].data.submatches[0].replacement.text == "[.a1\n.b2]" and .[2].data.submatches[1].replacement.text == "[.a3\n.b4]" and .[3].data.submatches[0].replacement.text == "[.c5]"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json --multiline '\n' --no-crlf json-crlf-empty.txt > "$TASK_TMP/actual"
jq -e -s 'length == 5 and .[1].data.lines.text == "test\r\n" and .[1].data.submatches[0].match.text == "\n" and .[2].data.lines.text == "\n" and .[2].data.submatches[0].match.text == "\n"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" --json --multiline 'left\p{Any}+?right' multiline-any.txt > "$TASK_TMP/actual"
jq -e -s '.[1].data.lines.text == "left\nright\n" and .[1].data.submatches[0].match.text == "left\nright"' "$TASK_TMP/actual" > /dev/null

"$TASK_TMP/gg" -n --multiline 'left\p{Any}+?right' multiline-any.txt > "$TASK_TMP/actual"
printf '1:left\n2:right\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.\n' > "$TASK_TMP/data/multiline-sherlock.txt"
"$TASK_TMP/gg" -n -U --only-matching 'Watson|Sherlock\p{Any}+?Holmes' multiline-sherlock.txt > "$TASK_TMP/actual"
printf '1:Watson\n1:Sherlock\n2:Holmes\n3:Sherlock Holmes\n5:Watson\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n -U --vimgrep 'Watson|Sherlock\p{Any}+?Holmes' multiline-sherlock.txt > "$TASK_TMP/actual"
printf 'multiline-sherlock.txt:1:16:For the Doctor Watsons of this world, as opposed to the Sherlock\nmultiline-sherlock.txt:1:57:For the Doctor Watsons of this world, as opposed to the Sherlock\nmultiline-sherlock.txt:3:49:be, to a very large extent, the result of luck. Sherlock Holmes\nmultiline-sherlock.txt:5:12:but Doctor Watson has to have it taken out for him and dusted,\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'Sherlock Holmes Sherlock\nSherlock' > "$TASK_TMP/data/only-match-mixed.txt"
printf '1:0:Sherlock\r\n1:16:Sherlock\r\n2:25:Sherlock\r\n' > "$TASK_TMP/expected"
for engine in -F --engine=default -P; do
    "$TASK_TMP/gg" "$engine" --crlf -onb Sherlock only-match-mixed.txt > "$TASK_TMP/actual"
    diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done
"$TASK_TMP/gg" -P --crlf -onb '(?<!x)Sherlock' only-match-mixed.txt > "$TASK_TMP/actual"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'Sherlock\r\n' > "$TASK_TMP/data/multiline-crlf.txt"
"$TASK_TMP/gg" --crlf -o 'Sherlock$' multiline-crlf.txt > "$TASK_TMP/actual"
printf 'Sherlock\r\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'Sherlock\r\nHolmes\r\n' > "$TASK_TMP/data/multiline-crlf-anchor.txt"
"$TASK_TMP/gg" --crlf -U 'Sherlock$' multiline-crlf-anchor.txt > "$TASK_TMP/actual"
printf 'Sherlock\r\n' > "$TASK_TMP/expected"
diff -a -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
printf '%s\n' 'For the Doctor Watsons of this world, as opposed to the Sherlock' 'Holmeses, success in the province of detective work must always' 'be, to a very large extent, the result of luck. Sherlock Holmes' 'can extract a clew from a wisp of straw or a flake of cigar ash;' 'but Doctor Watson has to have it taken out for him and dusted,' 'and exhibited clearly, with a label attached.' | "$TASK_TMP/gg" -n -U 'of this world\p{Any}+?detective work' > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 0 ]] || { printf 'expected multiline stdin match exit 0, got %s\n' "$status" >&2; exit 1; }
printf '1:For the Doctor Watsons of this world, as opposed to the Sherlock\n2:Holmeses, success in the province of detective work must always\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_in_in0, covering line/NUL lists and path forms.
"$TASK_TMP/gg" -l match --in input-list-crlf.txt > "$TASK_TMP/actual"
printf 'input-one.txt\ninput-two.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -l match --in0 input-list-nul.txt > "$TASK_TMP/actual"
printf 'input-two.txt\ninput-one.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -l match input-three.txt --in input-list-crlf.txt > "$TASK_TMP/actual"
printf 'input-three.txt\ninput-one.txt\ninput-two.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -l match --in=input-list-crlf.txt > "$TASK_TMP/actual"
printf 'input-one.txt\ninput-two.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -l match --in0=input-list-nul.txt > "$TASK_TMP/actual"
printf 'input-two.txt\ninput-one.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'input-three.txt\n' > -input-list-dashed.txt
printf 'input-two.txt\0' > -input-list-nul-dashed.txt
"$TASK_TMP/gg" -l match --in -input-list-dashed.txt > "$TASK_TMP/actual"
printf 'input-three.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -l match --in=-input-list-dashed.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -l match --in0 -input-list-nul-dashed.txt > "$TASK_TMP/actual"
printf 'input-two.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -l match --in0=-input-list-nul-dashed.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'input-three.txt\n' | "$TASK_TMP/gg" -l match --in - > "$TASK_TMP/actual"
printf 'input-three.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'input-two.txt\0' | "$TASK_TMP/gg" -l match --in0 - > "$TASK_TMP/actual"
printf 'input-two.txt\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
"$TASK_TMP/gg" -l match --in input-list-bad.txt > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected --in NUL input error exit 2, got %s\n' "$status" >&2; exit 1; }
rg -q 'NUL' "$TASK_TMP/error"
set +e
printf 'match\n' | "$TASK_TMP/gg" match - - > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected repeated stdin search error exit 2, got %s\n' "$status" >&2; exit 1; }
rg -q 'stdin has already been consumed' "$TASK_TMP/error"

# Ported from flags::defs::test_regexp: regexp aliases, dash-leading values,
# repeated expressions, and mixed regexp/pattern-file sources.
printf 'foo\nfoo\n' > "$TASK_TMP/expected"
for regexp_case in long-separate long-equals short-separate short-attached; do
    case "$regexp_case" in
        long-separate) regexp_args=(--regexp foo) ;;
        long-equals) regexp_args=(--regexp=foo) ;;
        short-separate) regexp_args=(-e foo) ;;
        short-attached) regexp_args=(-efoo) ;;
    esac
    run_isolated_rg --no-heading --no-filename --only-matching "${regexp_args[@]}" \
        "$TASK_TMP/data/regexp-flags.txt" > "$TASK_TMP/regexp-flags-rg"
    run_isolated_gg --no-heading --no-filename --only-matching "${regexp_args[@]}" \
        "$TASK_TMP/data/regexp-flags.txt" > "$TASK_TMP/regexp-flags-gg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-gg"
done
printf '%s\n' '-foo' > "$TASK_TMP/expected"
for regexp_case in long-separate long-equals short-separate short-attached; do
    case "$regexp_case" in
        long-separate) regexp_args=(--regexp -foo) ;;
        long-equals) regexp_args=(--regexp=-foo) ;;
        short-separate) regexp_args=(-e -foo) ;;
        short-attached) regexp_args=(-e-foo) ;;
    esac
    run_isolated_rg --no-heading --no-filename --only-matching "${regexp_args[@]}" \
        "$TASK_TMP/data/regexp-flags.txt" > "$TASK_TMP/regexp-flags-rg"
    run_isolated_gg --no-heading --no-filename --only-matching "${regexp_args[@]}" \
        "$TASK_TMP/data/regexp-flags.txt" > "$TASK_TMP/regexp-flags-gg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-rg"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-gg"
done
printf 'foo\nbar\n' > "$TASK_TMP/expected"
run_isolated_rg --no-heading --no-filename --only-matching --regexp=foo --regexp bar \
    pattern-multiple.txt > "$TASK_TMP/regexp-flags-rg"
run_isolated_gg --no-heading --no-filename --only-matching --regexp=foo --regexp bar \
    pattern-multiple.txt > "$TASK_TMP/regexp-flags-gg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-gg"
run_isolated_rg --no-heading --no-filename --only-matching -efoo -f pattern-file.txt -equux \
    pattern-multiple.txt > "$TASK_TMP/regexp-flags-rg"
run_isolated_gg --no-heading --no-filename --only-matching -efoo -f pattern-file.txt -equux \
    pattern-multiple.txt > "$TASK_TMP/regexp-flags-gg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-rg"
diff -u "$TASK_TMP/expected" "$TASK_TMP/regexp-flags-gg"

# The invalid UTF-8 regexp case from flags::defs::test_regexp is covered by
# expect_invalid_utf8_pattern below.
"$TASK_TMP/gg" --no-filename -e foo -e bar --only-matching pattern-multiple.txt > "$TASK_TMP/actual"
printf 'foo\nbar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename -f pattern-file.txt --only-matching pattern-multiple.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename --file=pattern-file.txt --only-matching pattern-multiple.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename -fpattern-file.txt --only-matching pattern-multiple.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename --file=-pattern-file.txt --only-matching pattern-multiple.txt > "$TASK_TMP/actual"
printf 'foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename --file -pattern-file.txt --only-matching pattern-multiple.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename -f pattern-file.txt -f pattern-file.txt --only-matching pattern-multiple.txt > "$TASK_TMP/actual"
printf 'foo\nbar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
run_isolated_rg --no-filename -f "$invalid_pattern_file_path" --only-matching \
    pattern-multiple.txt > "$TASK_TMP/pattern-file-path-rg"
run_isolated_gg --no-filename -f "$invalid_pattern_file_path" --only-matching \
    pattern-multiple.txt > "$TASK_TMP/pattern-file-path-gg"
diff -u "$TASK_TMP/pattern-file-path-rg" "$TASK_TMP/pattern-file-path-gg"
run_isolated_rg --no-filename -f "$TASK_TMP/data/pattern-reader.txt" \
    "$TASK_TMP/data/pattern-reader-input.txt" > "$TASK_TMP/pattern-reader-rg"
run_isolated_gg --no-filename -f "$TASK_TMP/data/pattern-reader.txt" \
    "$TASK_TMP/data/pattern-reader-input.txt" > "$TASK_TMP/pattern-reader-gg"
printf 'foo\nbar foo\nabc\n' > "$TASK_TMP/pattern-reader-known"
diff -u "$TASK_TMP/pattern-reader-known" "$TASK_TMP/pattern-reader-rg"
diff -u "$TASK_TMP/pattern-reader-known" "$TASK_TMP/pattern-reader-gg"
invalid_pattern=$'abc\xffxyz'
expect_invalid_utf8_pattern pattern-os -e "$invalid_pattern" "$TASK_TMP/data/pattern-reader-input.txt"
expect_invalid_utf8_pattern pattern-positional "$invalid_pattern" "$TASK_TMP/data/pattern-reader-input.txt"
expect_invalid_utf8_pattern pattern-file -f "$TASK_TMP/data/pattern-file-invalid-utf8.txt" \
    "$TASK_TMP/data/pattern-reader-input.txt"
rg -Fq "$TASK_TMP/data/pattern-file-invalid-utf8.txt:2: found invalid UTF-8 in pattern at byte offset 3" \
    "$TASK_TMP/pattern-file-gg-error"
# Port grep_matcher::interpolate::find_cap_ref1..13 through --replace output.
expect_interpolation find-cap-ref-1 '$foo' xxx xxx
expect_interpolation find-cap-ref-2 '${foo}' xxx xxx
expect_interpolation find-cap-ref-3 '$0' xxx xxx
expect_interpolation find-cap-ref-4 '$5' xxx ''
expect_interpolation find-cap-ref-5 '$10' xxx ''
expect_interpolation find-cap-ref-6 '$42a' xxx ''
expect_interpolation find-cap-ref-7 '${42}a' xxx a
expect_interpolation find-cap-ref-8 '${42' xxx '${42'
expect_interpolation find-cap-ref-9 '${42 ' xxx '${42 '
expect_interpolation find-cap-ref-10 ' $0 ' xxx ' xxx '
expect_interpolation find-cap-ref-11 '$' xxx '$'
expect_interpolation find-cap-ref-12 ' ' xxx ' '
expect_interpolation find-cap-ref-13 '' xxx ''
# Port grep_matcher::interpolate::interp1..14, including missing and escaped refs.
expect_interpolation interp-1 'test $foo test' xxx 'test xxx test'
expect_interpolation interp-2 'test$footest' xxx test
expect_interpolation interp-3 'test${foo}test' xxx testxxxtest
expect_interpolation interp-4 'test$2test' xxx test
expect_interpolation interp-5 'test${2}test' xxx testxxxtest
expect_interpolation interp-6 'test $$foo test' xxx 'test $foo test'
expect_interpolation interp-7 'test $foo' xxx 'test xxx'
expect_interpolation interp-8 '$foo test' xxx 'xxx test'
expect_interpolation interp-9 'test $bar$foo' yyyxxx 'test yyyxxx' '(?P<bar>yyy)(?P<foo>xxx)'
expect_interpolation interp-10 'test $ test' xxx 'test $ test'
expect_interpolation interp-11 'test ${} test' xxx 'test ${} test'
expect_interpolation interp-12 'test ${ } test' xxx 'test ${ } test'
expect_interpolation interp-13 'test ${a b} test' xxx 'test ${a b} test'
expect_interpolation interp-14 'test ${a} test' xxx 'test  test'
"$TASK_TMP/gg" -Ff pattern-literal.txt pattern-literal.txt > "$TASK_TMP/actual"
printf 'foo(bar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename -f pattern-no-final-newline.txt pattern-single.txt > "$TASK_TMP/actual"
printf 'fz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename -f pattern-final-newline.txt pattern-single.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
"$TASK_TMP/gg" --no-filename -f pattern-empty-file.txt pattern-single.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected empty pattern file to match nothing (exit 1), got %s\n' "$status" >&2; exit 1; }
"$TASK_TMP/gg" --no-filename -vf pattern-empty-file.txt pattern-single.txt > "$TASK_TMP/actual"
printf 'fz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --no-filename -f pattern-empty-line.txt pattern-single.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
printf 'needle\n' | "$TASK_TMP/gg" -f - - > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected pattern-file stdin reuse error exit 2, got %s\n' "$status" >&2; exit 1; }
rg -q 'stdin has already been consumed' "$TASK_TMP/error"

"$TASK_TMP/gg" -n --passthru foo passthru.txt > "$TASK_TMP/actual"
printf '1-\n2:foo\n3-bar\n4:foobar\n5-\n6-baz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
# Ported from flags::defs::test_passthru: the long alias also enables passthrough output.
run_isolated_rg -n --passthrough foo passthru.txt > "$TASK_TMP/expected"
run_isolated_gg -n --passthrough foo passthru.txt > "$TASK_TMP/actual"
printf '1-\n2:foo\n3-bar\n4:foobar\n5-\n6-baz\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --passthru -e foo -e bar passthru.txt > "$TASK_TMP/actual"
printf '1-\n2:foo\n3:bar\n4:foobar\n5-\n6-baz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --passthru -f pattern-file.txt passthru.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --passthru -c foo passthru.txt > "$TASK_TMP/actual"
printf '2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --passthru -o foo passthru.txt > "$TASK_TMP/actual"
printf '1-\n2:foo\n3-bar\n4:foo\n5-\n6-baz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -n --passthru -r wat foo passthru.txt > "$TASK_TMP/actual"
printf '1-\n2:wat\n3-bar\n4:watbar\n5-\n6-baz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --passthru -C 1 bar passthru-context.txt > "$TASK_TMP/actual"
printf 'foo\nbar\nbaz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -C 1 --passthru bar passthru-context.txt > "$TASK_TMP/actual"
printf 'foo\nbar\nbaz\nquux\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --passthru -B 1 bar passthru-context.txt > "$TASK_TMP/actual"
printf 'foo\nbar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -B 1 --passthru bar passthru-context.txt > "$TASK_TMP/actual"
printf 'foo\nbar\nbaz\nquux\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --passthru -A 1 bar passthru-context.txt > "$TASK_TMP/actual"
printf 'bar\nbaz\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" -A 1 --passthru bar passthru-context.txt > "$TASK_TMP/actual"
printf 'foo\nbar\nbaz\nquux\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_mmap, test_multiline, and test_multiline_dotall.
printf 'alpha\nbeta\ngamma\n' > "$TASK_TMP/flag-mode-input.txt"
assert_search_flag_parity() {
    local label="$1" expected_status="$2" pattern="$3"
    local rg_status gg_status
    shift 3
    if run_isolated_rg --no-heading --no-filename "$@" "$pattern" \
        "$TASK_TMP/flag-mode-input.txt" > "$TASK_TMP/expected"; then
        rg_status=0
    else
        rg_status=$?
    fi
    if run_isolated_gg --no-heading --no-filename "$@" "$pattern" \
        "$TASK_TMP/flag-mode-input.txt" > "$TASK_TMP/actual"; then
        gg_status=0
    else
        gg_status=$?
    fi
    [[ "$rg_status" -eq "$expected_status" ]] || {
        printf '%s: expected ripgrep status %s, got %s\n' "$label" \
            "$expected_status" "$rg_status" >&2
        return 1
    }
    [[ "$gg_status" -eq "$expected_status" ]] || {
        printf '%s: expected gg status %s, got %s\n' "$label" \
            "$expected_status" "$gg_status" >&2
        return 1
    }
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
}

assert_search_flag_parity mmap-default 0 'alpha|beta'
assert_search_flag_parity mmap-enabled 0 'alpha|beta' --mmap
assert_search_flag_parity mmap-disabled 0 'alpha|beta' --no-mmap
assert_search_flag_parity mmap-enabled-reset 0 'alpha|beta' --mmap --no-mmap
assert_search_flag_parity mmap-disabled-enabled 0 'alpha|beta' --no-mmap --mmap
printf 'alpha\nbeta\n' > "$TASK_TMP/mmap-known"
assert_search_flag_parity mmap-reset-output 0 'alpha|beta' --mmap --no-mmap
diff -u "$TASK_TMP/mmap-known" "$TASK_TMP/actual"

assert_search_flag_parity multiline-default 1 'alpha\p{Any}+?beta'
assert_search_flag_parity multiline-long 0 'alpha\p{Any}+?beta' --multiline
assert_search_flag_parity multiline-short 0 'alpha\p{Any}+?beta' -U
assert_search_flag_parity multiline-reset 1 'alpha\p{Any}+?beta' -U --no-multiline

assert_search_flag_parity dotall-only 1 'alpha.*beta' --multiline-dotall
assert_search_flag_parity dotall-multiline-without-dotall 1 'alpha.*beta' --multiline
assert_search_flag_parity dotall-enabled 0 'alpha.*beta' --multiline --multiline-dotall
assert_search_flag_parity dotall-reset 1 'alpha.*beta' --multiline --multiline-dotall --no-multiline-dotall
assert_search_flag_parity dotall-reenabled 0 'alpha.*beta' --multiline --no-multiline-dotall --multiline-dotall

"$TASK_TMP/gg" --with-filename --stop-on-nonmatch '[235]' stop-on-nonmatch.txt > "$TASK_TMP/actual"
printf 'stop-on-nonmatch.txt:line2\nstop-on-nonmatch.txt:line3\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --stop-on-nonmatch -U $'line1\nline2' stop-on-nonmatch-multiline.txt > "$TASK_TMP/actual"
printf 'line1\nline2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
"$TASK_TMP/gg" -U --stop-on-nonmatch $'line1\nline2' stop-on-nonmatch-multiline.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected stop-on-nonmatch to override multiline (exit 1), got %s\n' "$status" >&2; exit 1; }
set +e
"$TASK_TMP/gg" --stop-on-nonmatch --no-multiline $'line1\nline2' stop-on-nonmatch-multiline.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected --no-multiline input to have no matches (exit 1), got %s\n' "$status" >&2; exit 1; }

"$TASK_TMP/gg" --stats foo stats.txt > "$TASK_TMP/actual"
rg -q '^3 matches$' "$TASK_TMP/actual"
rg -q '3 matched lines' "$TASK_TMP/actual"
rg -q '1 files contained matches' "$TASK_TMP/actual"
rg -q '1 files searched' "$TASK_TMP/actual"
rg -q '^15 bytes printed$' "$TASK_TMP/actual"
rg -q '^15 bytes searched$' "$TASK_TMP/actual"
rg -q 'seconds' "$TASK_TMP/actual"
"$TASK_TMP/gg" --stats -j 2 foo stats.txt stats-two.txt > "$TASK_TMP/actual"
rg -q '^6 matches$' "$TASK_TMP/actual"
rg -q '6 matched lines' "$TASK_TMP/actual"
rg -q '2 files contained matches' "$TASK_TMP/actual"
rg -q '2 files searched' "$TASK_TMP/actual"
"$TASK_TMP/gg" --quiet --stats foo stats.txt > "$TASK_TMP/actual"
if rg -q '^foo[0-9]$' "$TASK_TMP/actual"; then
    printf 'quiet stats output included search results\n' >&2
    exit 1
fi
rg -q '^3 matches$' "$TASK_TMP/actual"
rg -q '3 matched lines' "$TASK_TMP/actual"
"$TASK_TMP/gg" --stats -m 2 foo stats-max-count.txt > "$TASK_TMP/actual"
rg -q '^10 bytes searched$' "$TASK_TMP/actual"
"$TASK_TMP/gg" --stats -m 1 -A 1 foo stats-context.txt > "$TASK_TMP/actual"
rg -q '^9 bytes searched$' "$TASK_TMP/actual"
rg -q '^1 matches$' "$TASK_TMP/actual"
if rg -q '^foo2$' "$TASK_TMP/actual"; then
    printf 'max-count context search continued past its requested context\n' >&2
    exit 1
fi
expect_stats_output_parity printer-reports-stats-multiple --no-filename foo \
    "$TASK_TMP/data/stats.txt" "$TASK_TMP/data/stats-unmatched.txt" "$TASK_TMP/data/stats-two.txt"
rg -q '^6 matches$' "$TASK_TMP/printer-reports-stats-multiple-gg"
rg -q '^6 matched lines$' "$TASK_TMP/printer-reports-stats-multiple-gg"
rg -q '^2 files contained matches$' "$TASK_TMP/printer-reports-stats-multiple-gg"
rg -q '^3 files searched$' "$TASK_TMP/printer-reports-stats-multiple-gg"
rg -q '^30 bytes printed$' "$TASK_TMP/printer-reports-stats-multiple-gg"
rg -q '^40 bytes searched$' "$TASK_TMP/printer-reports-stats-multiple-gg"
expect_stats_output_parity printer-quiet-with-stats --quiet --no-filename foo "$TASK_TMP/data/stats.txt"
rg -q '^3 matches$' "$TASK_TMP/printer-quiet-with-stats-gg"
rg -q '^0 bytes printed$' "$TASK_TMP/printer-quiet-with-stats-gg"

# Ported from flags::defs::test_stats and test_threads.
compare_search_option_output stats-disabled --stats --no-stats
compare_search_option_output threads-long --threads 5
compare_search_option_output threads-short-separated -j 5
compare_search_option_output threads-short-attached -j5
compare_search_option_output threads-last-wins -j5 -j10
compare_search_option_output threads-zero-long --threads 0
compare_search_option_output threads-zero-short -j0
RIPGREP_THREADS=0 compare_search_option_output threads-zero-environment
GRIPGREP_PARALLEL_TEST_BINARY="$TASK_TMP/gg" bash "$ROOT/scripts/test-parallel-search.sh"

# Ported from flags::defs::test_text; disabling --text restores binary detection.
run_isolated_rg --no-text -n match "$TASK_TMP/data/binary-late.txt" > "$TASK_TMP/no-text-rg"
run_isolated_gg --no-text -n match "$TASK_TMP/data/binary-late.txt" > "$TASK_TMP/no-text-gg"
diff -a -u "$TASK_TMP/no-text-rg" "$TASK_TMP/no-text-gg"
run_isolated_rg -a --no-text -n match "$TASK_TMP/data/binary-late.txt" > "$TASK_TMP/no-text-reset-rg"
run_isolated_gg -a --no-text -n match "$TASK_TMP/data/binary-late.txt" > "$TASK_TMP/no-text-reset-gg"
diff -a -u "$TASK_TMP/no-text-reset-rg" "$TASK_TMP/no-text-reset-gg"
run_isolated_rg --binary --no-text -n match "$TASK_TMP/data/binary-late.txt" > "$TASK_TMP/no-text-after-binary-rg"
run_isolated_gg --binary --no-text -n match "$TASK_TMP/data/binary-late.txt" > "$TASK_TMP/no-text-after-binary-gg"
diff -a -u "$TASK_TMP/no-text-after-binary-rg" "$TASK_TMP/no-text-after-binary-gg"

"$TASK_TMP/gg" --dfa-size-limit 10 'For\s' dfa-size-limit.txt > "$TASK_TMP/actual"
printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
if [[ "${GRIPGREP_TEST_BITS:-64}" -eq 32 ]]; then
    "$TASK_TMP/gg" --dfa-size-limit=3G --dfa-size-limit=0 'For\s' dfa-size-limit.txt > "$TASK_TMP/actual"
else
    "$TASK_TMP/gg" --dfa-size-limit=9G --dfa-size-limit=0 'For\s' dfa-size-limit.txt > "$TASK_TMP/actual"
fi
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
for dfa_zero in 0K 0M 0G; do
    "$TASK_TMP/gg" --dfa-size-limit "$dfa_zero" 'For\s' dfa-size-limit.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

if [[ "${GRIPGREP_TEST_BITS:-64}" -eq 32 ]]; then
    "$TASK_TMP/gg" --regex-size-limit=0G --regex-size-limit=0 -F Sherlock dfa-size-limit.txt > "$TASK_TMP/actual"
else
    "$TASK_TMP/gg" --regex-size-limit 9G --regex-size-limit=0 -F Sherlock dfa-size-limit.txt > "$TASK_TMP/actual"
fi
printf 'For the Doctor Watsons of this world, as opposed to the Sherlock\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
for regex_zero in 0K 0M 0G; do
    "$TASK_TMP/gg" --regex-size-limit "$regex_zero" -F Sherlock dfa-size-limit.txt > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done
set +e
"$TASK_TMP/gg" --regex-size-limit=9999999999999999999999 --files > /dev/null 2> "$TASK_TMP/regex-size-limit-error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected overflowing regex size limit to exit 2, got %s\n' "$status" >&2; exit 1; }
set +e
"$TASK_TMP/gg" --regex-size-limit=9999999999999999G --files > /dev/null 2> "$TASK_TMP/regex-size-limit-error"
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected overflowing regex size suffix to exit 2, got %s\n' "$status" >&2; exit 1; }
expect_regex_size_limit_difference "$TASK_TMP/data/regex-size-limit.txt"

rg --debug -F Sherlock dfa-size-limit.txt > "$TASK_TMP/expected" 2> "$TASK_TMP/upstream-debug-log"
"$TASK_TMP/gg" --debug -F Sherlock dfa-size-limit.txt > "$TASK_TMP/actual" 2> "$TASK_TMP/debug-log"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg -q 'DEBUG' "$TASK_TMP/debug-log" || { printf 'expected --debug to emit a debug diagnostic\n' >&2; exit 1; }
"$TASK_TMP/gg" --trace --debug -F Sherlock dfa-size-limit.txt > /dev/null 2> "$TASK_TMP/debug-precedence-log"
rg -q 'DEBUG' "$TASK_TMP/debug-precedence-log" || { printf 'expected --debug to override an earlier --trace\n' >&2; exit 1; }
if rg -q 'TRACE' "$TASK_TMP/debug-precedence-log"; then
    printf 'expected --debug to clear trace logging\n' >&2
    exit 1
fi
"$TASK_TMP/gg" --debug --trace -F Sherlock dfa-size-limit.txt > /dev/null 2> "$TASK_TMP/trace-precedence-log"
rg -q 'TRACE' "$TASK_TMP/trace-precedence-log" || { printf 'expected --trace to override an earlier --debug\n' >&2; exit 1; }
if rg -q 'DEBUG' "$TASK_TMP/trace-precedence-log"; then
    printf 'expected --trace to clear debug logging\n' >&2
    exit 1
fi

if [[ "${GRIPGREP_TEST_BITS:-64}" -eq 32 ]]; then
    "$TASK_TMP/gg" --dfa-size-limit=3G 'For\s' dfa-size-limit.txt > "$TASK_TMP/actual"
else
    "$TASK_TMP/gg" --dfa-size-limit=9G 'For\s' dfa-size-limit.txt > "$TASK_TMP/actual"
fi
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# This size fits a 64-bit usize but must be rejected on a 32-bit target.
if [[ "${GRIPGREP_TEST_BITS:-64}" -eq 32 ]]; then
    set +e
    "$TASK_TMP/gg" --dfa-size-limit=34359738368M --files > /dev/null 2> "$TASK_TMP/error"
    status=$?
    set -e
    [[ "$status" -eq 2 ]] || { printf 'expected the 32-bit DFA size limit to overflow, got %s\n' "$status" >&2; exit 1; }
    rg -q 'size is too big' "$TASK_TMP/error" || { printf 'expected the 32-bit DFA overflow diagnostic\n' >&2; exit 1; }
else
    "$TASK_TMP/gg" --dfa-size-limit=34359738368M --files > /dev/null
fi

"$TASK_TMP/gg" -n -C 1 hit context.txt alpha.txt > "$TASK_TMP/actual"
rg --threads 1 --no-heading -n -C 1 -- hit context.txt alpha.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -C 1 'hit|Needle' alpha.txt context.txt > "$TASK_TMP/actual"
rg --threads 1 --no-heading -n -C 1 -- 'hit|Needle' alpha.txt context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n -F hit context.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -F -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n 'hit|omega' context.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -- 'hit|omega' context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -F '' empty-match.txt > "$TASK_TMP/actual"
rg --no-heading -o -F -- '' empty-match.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n -C 1 -F hit context.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -C 1 -F -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Ported from flags::defs::test_version: short/long modes and last-option precedence.
"$TASK_TMP/gg" -V > "$TASK_TMP/version-short"
rg -qx 'grip/gg 0\.1\.0' "$TASK_TMP/version-short"
"$TASK_TMP/gg" --version > "$TASK_TMP/version-long"
rg -q '^grip/gg 0\.1\.0$' "$TASK_TMP/version-long"
rg -q '^features:' "$TASK_TMP/version-long"
"$TASK_TMP/gg" -V --version > "$TASK_TMP/version-long-last"
diff -u "$TASK_TMP/version-long" "$TASK_TMP/version-long-last"
"$TASK_TMP/gg" --version -V > "$TASK_TMP/version-short-last"
diff -u "$TASK_TMP/version-short" "$TASK_TMP/version-short-last"
RIPGREP_CONFIG_PATH="$TASK_TMP/nonexistent-config" "$TASK_TMP/gg" -V \
    > "$TASK_TMP/version-short-no-config"
diff -u "$TASK_TMP/version-short" "$TASK_TMP/version-short-no-config"

set +e
"$TASK_TMP/gg" -F absent alpha.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected no-match exit 1, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" '[' alpha.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected invalid-regex exit 2, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" -F needle missing.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected missing-path exit 2, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" --dfa-size-limit=18446744073709551616 --files > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected overflowing dfa size limit exit 2, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" --dfa-size-limit=9g --files > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected lowercase dfa size suffix exit 2, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" -C invalid hit context.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected invalid context count exit 2, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" -a '\x00' encoding-utf16le.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected automatic UTF-16 BOM decoding to remove NUL (exit 1), got %s\n' "$status" >&2; exit 1; }
[[ ! -s "$TASK_TMP/actual" ]] || { printf 'automatic UTF-16 BOM decoding unexpectedly matched a NUL byte\n' >&2; exit 1; }
"$TASK_TMP/gg" --with-filename 'Шерлок Холмс' encoding-russian-utf16le.txt > "$TASK_TMP/actual"
printf 'encoding-russian-utf16le.txt:Шерлок Холмс\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --with-filename -Eutf-16le 'Шерлок Холмс' encoding-russian-utf16le.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
"$TASK_TMP/gg" --encoding none -a '\x00' encoding-utf16le.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 0 ]] || { printf 'expected --encoding none to search raw UTF-16 bytes (exit 0), got %s\n' "$status" >&2; exit 1; }
set +e
"$TASK_TMP/gg" --encoding none --no-encoding -a '\x00' encoding-utf16le.txt > "$TASK_TMP/actual"
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected --no-encoding to reset BOM detection (exit 1), got %s\n' "$status" >&2; exit 1; }

expect_exit() {
    local expected_status="$1"
    shift
    local status
    set +e
    "$TASK_TMP/gg" "$@" > /dev/null 2>&1
    status=$?
    set -e
    [[ "$status" -eq "$expected_status" ]] || {
        printf 'expected exit %s for:' "$expected_status" >&2
        printf ' %q' "$@" >&2
        printf '; got %s\n' "$status" >&2
        exit 1
    }
}

# Ported from flags::defs::{test_auto_hybrid_regex,test_engine,test_pcre2,
# test_pcre2_version}: option order chooses the Rust regex engine, PCRE2, or
# hybrid fallback; the version command reports the runtime-loaded PCRE2 build.
printf 'Sherlock Watson\n' > "$TASK_TMP/data/engine-pcre2.txt"
printf 'foo 42\nxoyz\ncat\tdog\nfoo\n' > "$TASK_TMP/data/engine-pcre2-lookahead.txt"
run_isolated_gg --pcre2-version > "$TASK_TMP/actual"
rg -q '^PCRE2 [0-9]+(\.[0-9]+)+ is available \(JIT is (available|not available)\)$' "$TASK_TMP/actual"

for pattern in '^(Sherlock)' '(Watson)$' '^(.+)$'; do
    run_isolated_rg -P -r '$1:$0' "$pattern" "$TASK_TMP/data/engine-pcre2.txt" > "$TASK_TMP/expected"
    run_isolated_gg -P -r '$1:$0' "$pattern" "$TASK_TMP/data/engine-pcre2.txt" > "$TASK_TMP/actual"
    cmp "$TASK_TMP/expected" "$TASK_TMP/actual"
done

# PCRE2 is an optional runtime dependency: ordinary startup and the default
# regex engine still work if both supported sonames cannot be loaded.
mkdir -p "$TASK_TMP/pcre2-unavailable"
: > "$TASK_TMP/pcre2-unavailable/libpcre2-8.so.0"
: > "$TASK_TMP/pcre2-unavailable/libpcre2-8.so"
LD_LIBRARY_PATH="$TASK_TMP/pcre2-unavailable" run_isolated_gg Watson \
    "$TASK_TMP/data/engine-pcre2.txt" > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-error"
printf 'Sherlock Watson\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
LD_LIBRARY_PATH="$TASK_TMP/pcre2-unavailable" run_isolated_gg -P Watson \
    "$TASK_TMP/data/engine-pcre2.txt" > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-error"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
if LD_LIBRARY_PATH="$TASK_TMP/pcre2-unavailable" run_isolated_gg --pcre2-version \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-error"; then
    printf 'expected --pcre2-version to fail when PCRE2 is unavailable\n' >&2
    exit 1
fi
rg -q 'PCRE2 is not available in this build of grip/gg' "$TASK_TMP/actual-error"
if LD_LIBRARY_PATH="$TASK_TMP/pcre2-unavailable" run_isolated_gg -P '(?<=Sherlock )Watson' \
    "$TASK_TMP/data/engine-pcre2.txt" > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-error"; then
    printf 'expected -P to fail when PCRE2 is unavailable\n' >&2
    exit 1
fi
rg -q 'PCRE2 is not available in this build of grip/gg' "$TASK_TMP/actual-error"

expect_upstream_walk_result engine-pcre2-long 0 \
    --pcre2 '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_exit 2 --pcre2 --no-pcre2 '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_exit 2 --engine=auto -P --no-pcre2 \
    '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
rg --pcre2 -No '.*o(?!.*\s)' "$TASK_TMP/data/engine-pcre2-lookahead.txt" > "$TASK_TMP/expected"
"$TASK_TMP/gg" -P -No '.*o(?!.*\s)' "$TASK_TMP/data/engine-pcre2-lookahead.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'foo\nbar\n' > "$TASK_TMP/data/engine-pcre2-multiline-replace.txt"
rg --pcre2 -nU -rquux '(?<=foo\n)bar' "$TASK_TMP/data/engine-pcre2-multiline-replace.txt" > "$TASK_TMP/expected"
"$TASK_TMP/gg" -P -nU -rquux '(?<=foo\n)bar' "$TASK_TMP/data/engine-pcre2-multiline-replace.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'éc ébc\n' > "$TASK_TMP/data/engine-pcre2-capture-offset.txt"
run_isolated_rg -P --no-heading --no-filename --only-matching --replace='$1|$2|$3' \
    '(é)(b)?(c)' "$TASK_TMP/data/engine-pcre2-capture-offset.txt" > "$TASK_TMP/expected"
run_isolated_gg -P --no-heading --no-filename --only-matching --replace='$1|$2|$3' \
    '(é)(b)?(c)' "$TASK_TMP/data/engine-pcre2-capture-offset.txt" > "$TASK_TMP/actual"
printf 'é||c\né|b|c\n' > "$TASK_TMP/expected-known"
diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
if run_isolated_gg --pcre2 '[' "$TASK_TMP/data/engine-pcre2.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/actual-error"; then
    printf 'expected invalid PCRE2 syntax to fail compilation\n' >&2
    exit 1
fi
rg -q 'PCRE2 compilation failed at offset [0-9]+:' "$TASK_TMP/actual-error"
expect_upstream_walk_result engine-auto-hybrid 0 \
    --auto-hybrid-regex '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-auto-hybrid-only-matching 0 \
    --auto-hybrid-regex --only-matching '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-negated-then-auto 0 \
    --no-auto-hybrid-regex --auto-hybrid-regex '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-auto-then-pcre2-short 0 \
    --auto-hybrid-regex -P '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-pcre2-short-then-auto 0 \
    -P --auto-hybrid-regex '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-value-auto-then-auto-flag 0 \
    --engine=auto --auto-hybrid-regex '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-value-default-then-auto-flag 0 \
    --engine=default --auto-hybrid-regex '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-auto-then-value-pcre2 0 \
    --auto-hybrid-regex --engine=pcre2 '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-value-pcre2 0 \
    --engine=pcre2 '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-separate-value-pcre2 0 \
    --engine pcre2 '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-pcre2-only-matching 0 \
    --engine=pcre2 --only-matching '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-pcre2-capture-replacement 0 \
    -P --replace='$2$1' '(Wat)(son)' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-pcre2-then-auto 0 \
    --engine=pcre2 --auto-hybrid-regex '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_upstream_walk_result engine-auto-then-value-auto 0 \
    --auto-hybrid-regex --engine=auto '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_exit 2 --auto-hybrid-regex --no-auto-hybrid-regex \
    '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_exit 2 --auto-hybrid-regex --engine=default \
    '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_exit 2 --engine=pcre2 --no-auto-hybrid-regex \
    '(?<=Sherlock )Watson' "$TASK_TMP/data/engine-pcre2.txt"
expect_exit 2 --engine=invalid Watson "$TASK_TMP/data/engine-pcre2.txt"

expect_exit 1 --no-heading needle "$TASK_TMP/rgignore-root"
# Ported from ignore::walk::tests::{broken_symlink_follow_links_error,
# hidden_broken_symlink_follow_links_no_error,
# hidden_broken_symlink_not_hidden_follow_links_error,
# ignored_broken_symlink_follow_links_no_error,
# broken_symlink_root_follow_links_error}.
expect_upstream_walk_status upstream-walk-broken-symlink 2 \
    -L "$TASK_TMP/walk-broken-symlink"
expect_upstream_walk_status upstream-walk-broken-symlink-one-thread 2 \
    -L -j1 "$TASK_TMP/walk-broken-symlink"
expect_upstream_walk_status upstream-walk-ignored-broken-symlink 1 \
    -L "$TASK_TMP/walk-ignored-broken-symlink"
expect_upstream_walk_status upstream-walk-ignored-broken-symlink-one-thread 1 \
    -L -j1 "$TASK_TMP/walk-ignored-broken-symlink"
# Ported from ignore::incremental::tests::max_filesize_does_not_stat_ignored_file.
expect_upstream_walk_status upstream-walk-ignored-broken-symlink-max-filesize 1 \
    -L --max-filesize 0 "$TASK_TMP/walk-ignored-broken-symlink"
expect_upstream_walk_status upstream-walk-hidden-broken-symlink 1 \
    -L "$TASK_TMP/walk-hidden-broken-symlink"
expect_upstream_walk_status upstream-walk-hidden-broken-symlink-one-thread 1 \
    -L -j1 "$TASK_TMP/walk-hidden-broken-symlink"
expect_upstream_walk_status upstream-walk-visible-broken-symlink 2 \
    -L --hidden "$TASK_TMP/walk-hidden-broken-symlink"
expect_upstream_walk_status upstream-walk-visible-broken-symlink-one-thread 2 \
    -L --hidden -j1 "$TASK_TMP/walk-hidden-broken-symlink"
expect_upstream_walk_status upstream-walk-broken-symlink-root 2 \
    -L "$TASK_TMP/walk-broken-symlink-root/.hbroken"
expect_upstream_walk_status upstream-walk-broken-symlink-root-one-thread 2 \
    -L -j1 "$TASK_TMP/walk-broken-symlink-root/.hbroken"

(
    cd "$TASK_TMP/symlink-explicit-files"
    "$TASK_TMP/gg" -j1 --no-heading Sherlock ./ sym1 sym2 > "$TASK_TMP/actual"
    printf './sherlock:Sherlock one\n./sherlock:Sherlock two\nsym1:Sherlock one\nsym1:Sherlock two\nsym2:Sherlock one\nsym2:Sherlock two\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP/symlink-follow/work"
    if "$TASK_TMP/gg" --no-heading Sherlock > "$TASK_TMP/actual" 2> "$TASK_TMP/stderr"; then status=0; else status=$?; fi
    [[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected directory symlinks to be skipped by default, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
    for follow_flag in -L --follow; do
        "$TASK_TMP/gg" "$follow_flag" --no-heading Sherlock > "$TASK_TMP/actual"
        printf 'baz/sherlock:Sherlock Holmes\n' > "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    done
    "$TASK_TMP/gg" -L --files > "$TASK_TMP/actual"
    printf 'baz/sherlock\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    if "$TASK_TMP/gg" -L --no-follow --no-heading Sherlock > "$TASK_TMP/actual" 2> "$TASK_TMP/stderr"; then status=0; else status=$?; fi
    [[ "$status" -eq 2 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected --no-follow to override -L, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
    "$TASK_TMP/gg" --no-follow -L --no-heading Sherlock > "$TASK_TMP/actual"
    printf 'baz/sherlock:Sherlock Holmes\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)

# Ported from ignore::walk::tests::symlinks. Goose exposes the same file-list
# view, so the no-follow and follow cases can be compared directly.
(
    cd "$TASK_TMP/walk-symlinks"
    printf 'a/b/foo\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-walk-symlinks-no-follow 0 --sort path --files
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlinks-no-follow-rg"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlinks-no-follow-gg"

    printf 'a/b/foo\nz/foo\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-walk-symlinks-follow 0 -L --sort path --files
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlinks-follow-rg"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlinks-follow-gg"
)

# Ported from ignore::walk::tests::symlink_loop. The file makes loop behavior
# observable through --files, which does not print directory entries.
(
    cd "$TASK_TMP/walk-symlink-loop"
    printf 'a/b/foo\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-walk-symlink-loop 2 -L --sort path --files
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlink-loop-rg"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlink-loop-gg"
)

# Ported from ignore::walk::tests::{symlink_loop_above_root,
# symlink_loop_above_root_no_ignores}.
(
    cd "$TASK_TMP/walk-symlink-loop-above-root/root"
    printf 'file\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-walk-symlink-loop-above-root 2 \
        -L --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-walk-symlink-loop-above-root-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-walk-symlink-loop-above-root-gg"

    expect_upstream_walk_result upstream-walk-symlink-loop-above-root-no-ignores 2 \
        -L --no-ignore --sort path --files
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-walk-symlink-loop-above-root-no-ignores-rg"
    diff -u "$TASK_TMP/expected-known" \
        "$TASK_TMP/upstream-walk-symlink-loop-above-root-no-ignores-gg"
)

# Ported from ignore::walk::tests::symlink_outside_root_is_followed.
(
    cd "$TASK_TMP/walk-symlink-outside/root"
    printf 'link/stray\n' > "$TASK_TMP/expected-known"
    expect_upstream_walk_result upstream-walk-symlink-outside-root 0 \
        -L --sort path --files
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlink-outside-root-rg"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/upstream-walk-symlink-outside-root-gg"
)

# Ported from ignore::walk::tests::same_file_system and
# flags::defs::test_one_file_system. /sys is normally on another Linux file
# system; narrow the glob so the comparison never walks all of /sys.
if [[ -d /sys/kernel && -r /sys/kernel/uevent_seqnum ]] && \
    [[ "$(stat -c '%d' "$TASK_TMP")" != "$(stat -c '%d' /sys)" ]]; then
    (
        cd "$TASK_TMP/walk-one-file-system"
        printf 'same_file/alink/uevent_seqnum\n' > "$TASK_TMP/expected-known"

        expect_upstream_walk_result upstream-walk-one-file-system-disabled 0 \
            -L --no-ignore --max-depth 3 --sort path --files \
            --glob=same_file/alink/uevent_seqnum
        diff -u "$TASK_TMP/expected-known" \
            "$TASK_TMP/upstream-walk-one-file-system-disabled-rg"
        diff -u "$TASK_TMP/expected-known" \
            "$TASK_TMP/upstream-walk-one-file-system-disabled-gg"

        expect_upstream_walk_result upstream-walk-one-file-system-enabled 1 \
            -L --one-file-system --no-ignore --max-depth 3 --sort path --files \
            --glob=same_file/alink/uevent_seqnum
        : > "$TASK_TMP/expected-known"
        diff -u "$TASK_TMP/expected-known" \
            "$TASK_TMP/upstream-walk-one-file-system-enabled-rg"
        diff -u "$TASK_TMP/expected-known" \
            "$TASK_TMP/upstream-walk-one-file-system-enabled-gg"

        printf 'same_file/alink/uevent_seqnum\n' > "$TASK_TMP/expected-known"
        expect_upstream_walk_result upstream-walk-one-file-system-negated 0 \
            -L --one-file-system --no-one-file-system --no-ignore --max-depth 3 \
            --sort path --files --glob=same_file/alink/uevent_seqnum
        diff -u "$TASK_TMP/expected-known" \
            "$TASK_TMP/upstream-walk-one-file-system-negated-rg"
        diff -u "$TASK_TMP/expected-known" \
            "$TASK_TMP/upstream-walk-one-file-system-negated-gg"
    )
fi

# Ported from flags::defs::test_include_zero: count mode includes zero totals and resets.
(
    cd "$TASK_TMP/count-zero"
    if "$TASK_TMP/gg" --count nada > "$TASK_TMP/actual"; then status=0; else status=$?; fi
    [[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected default count mode to suppress zero counts, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
    if "$TASK_TMP/gg" --count --include-zero nada > "$TASK_TMP/actual"; then status=0; else status=$?; fi
    [[ "$status" -eq 1 ]] || {
        printf 'expected --count --include-zero to keep no-match exit status 1, got %s\n' "$status" >&2
        exit 1
    }
    printf 'sherlock:0\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    if "$TASK_TMP/gg" --count --include-zero --no-include-zero nada > "$TASK_TMP/actual"; then status=0; else status=$?; fi
    [[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected --no-include-zero to override include-zero, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
)
(
    cd "$TASK_TMP/rgignore-multi"
    "$TASK_TMP/gg" --files-with-matches AWS alpha beta > "$TASK_TMP/actual"
    printf 'alpha/a.txt\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    "$TASK_TMP/gg" --files-with-matches AWS beta alpha > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
if "$TASK_TMP/gg" --files --ignore-file "$TASK_TMP/rgignore-precedence-explicit" "$TASK_TMP/rgignore-precedence" > "$TASK_TMP/actual"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 1 && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected ignore precedence to exclude every file, got status %s\n' "$status" >&2
    cat "$TASK_TMP/actual" >&2
    exit 1
}
(
    cd "$TASK_TMP"
    "$TASK_TMP/gg" --sort path --files --no-ignore-dot --ignore-file rgignore-precedence-explicit rgignore-precedence > "$TASK_TMP/actual"
    printf 'rgignore-precedence/bar\nrgignore-precedence/foo\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP/rgignore-parent/foo/bar"
    expect_exit 1 --no-heading Sherlock .
)

(
    cd "$TASK_TMP/ignore-case"
    "$TASK_TMP/gg" test > "$TASK_TMP/actual"
    printf 'MYFILE:test\n' > "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    if "$TASK_TMP/gg" --ignore-file-case-insensitive test > "$TASK_TMP/actual"; then status=0; else status=$?; fi
    [[ "$status" -ne 0 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected case-insensitive ignore matching to exclude MYFILE, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
    if "$TASK_TMP/gg" --no-ignore-file-case-insensitive --ignore-file-case-insensitive test > "$TASK_TMP/actual"; then status=0; else status=$?; fi
    [[ "$status" -ne 0 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected the later case-insensitive option to take effect, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
    "$TASK_TMP/gg" --ignore-file-case-insensitive test --no-ignore-file-case-insensitive > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    rg --sort path --files > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --sort path --files > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    rg --ignore-file-case-insensitive --sort path --files > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --ignore-file-case-insensitive --sort path --files > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP/ignore-case-unicode"
    run_isolated_rg --no-ignore-parent --ignore-file-case-insensitive --sort path --files \
        > "$TASK_TMP/expected"
    run_isolated_gg --no-ignore-parent --ignore-file-case-insensitive --sort path --files \
        > "$TASK_TMP/actual"
    printf 'CAFÉ.txt\n' > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP/glob-case-unicode"
    printf 'CAFé.txt\ncafé.txt\n' > "$TASK_TMP/expected-known"
    for glob_option in '--iglob café.txt' '--glob-case-insensitive --glob café.txt'; do
        read -r -a glob_args <<< "$glob_option"
        run_isolated_rg --no-ignore-parent --sort path --files "${glob_args[@]}" \
            > "$TASK_TMP/expected"
        run_isolated_gg --no-ignore-parent --sort path --files "${glob_args[@]}" \
            > "$TASK_TMP/actual"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected-known" "$TASK_TMP/actual"
    done
)
(
    cd "$TASK_TMP"
    rg --hidden --glob '!**/.gitignore' --sort path --files ignore-bare-negation > "$TASK_TMP/expected"
    printf 'ignore-bare-negation/only/a/x.tmp\n' > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --hidden --glob '!**/.gitignore' --sort path --files ignore-bare-negation > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP"
    rg --files ignore-trailing-space | LC_ALL=C sort > "$TASK_TMP/expected"
    printf '%s\n' \
        'ignore-trailing-space/escaped/foo' \
        'ignore-trailing-space/escaped/foo  ' \
        'ignore-trailing-space/escaped-after/foo' \
        'ignore-trailing-space/escaped-after/foo  ' \
        'ignore-trailing-space/unescaped/foo ' \
        'ignore-trailing-space/unescaped/foo  ' | LC_ALL=C sort > "$TASK_TMP/expected-known"
    diff -u "$TASK_TMP/expected-known" "$TASK_TMP/expected"
    "$TASK_TMP/gg" --files ignore-trailing-space | LC_ALL=C sort > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
)
(
    cd "$TASK_TMP/ignore-escaped-slash"
    if "$TASK_TMP/gg" test > "$TASK_TMP/actual"; then status=0; else status=$?; fi
    [[ "$status" -ne 0 && ! -s "$TASK_TMP/actual" ]] || {
        printf 'expected an escaped trailing slash to ignore the foo directory, got status %s\n' "$status" >&2
        cat "$TASK_TMP/actual" >&2
        exit 1
    }
)

expect_exit 1 --encoding auto -a '\x00' encoding-utf16le.txt
expect_exit 0 --encoding=none -a '\x00' encoding-utf16le.txt
expect_exit 0 -E none -a '\x00' encoding-utf16le.txt
expect_exit 0 -Enone -a '\x00' encoding-utf16le.txt
expect_exit 1 -E none --no-encoding -a '\x00' encoding-utf16le.txt
expect_exit 0 --no-encoding -E none -a '\x00' encoding-utf16le.txt
expect_exit 0 -E utf-16 'Шерлок Холмс' encoding-russian-utf16le.txt
expect_exit 0 -E utf-16 --no-encoding 'Шерлок Холмс' encoding-russian-utf16le.txt
expect_exit 2 -E foo
expect_exit 2 --encoding cp932 A encoding-label-ascii.txt
expect_exit 2 --encoding euc_jp A encoding-label-ascii.txt
expect_exit 2 --encoding utf16le A encoding-label-ascii.txt
expect_exit 2 --encoding utf16be A encoding-label-ascii.txt
# Ported from flags::defs::test_no_ignore_parent: disable and restore ancestor ignore rules.
printf './sherlock:Sherlock from sherlock\n' > "$TASK_TMP/no-ignore-parent-expected"
(
    cd "$TASK_TMP/no-ignore-parent/foo"
    rg --no-heading --no-ignore-parent Sherlock . > "$TASK_TMP/no-ignore-parent-reference"
    "$TASK_TMP/gg" --no-heading --no-ignore-parent Sherlock . > "$TASK_TMP/no-ignore-parent-actual"
)
diff -u "$TASK_TMP/no-ignore-parent-expected" "$TASK_TMP/no-ignore-parent-reference"
diff -u "$TASK_TMP/no-ignore-parent-expected" "$TASK_TMP/no-ignore-parent-actual"
set +e
(
    cd "$TASK_TMP/no-ignore-parent/foo"
    rg --no-heading --no-ignore-parent --ignore-parent Sherlock . > "$TASK_TMP/no-ignore-parent-reference-reset"
)
no_ignore_parent_reference_status=$?
(
    cd "$TASK_TMP/no-ignore-parent/foo"
    "$TASK_TMP/gg" --no-heading --no-ignore-parent --ignore-parent Sherlock . > "$TASK_TMP/no-ignore-parent-actual-reset"
)
no_ignore_parent_actual_status=$?
set -e
[[ "$no_ignore_parent_reference_status" -eq 1 && "$no_ignore_parent_actual_status" -eq 1 ]] || {
    printf 'expected --ignore-parent to restore inherited ignores (rg=%s, gg=%s)\n' \
        "$no_ignore_parent_reference_status" "$no_ignore_parent_actual_status" >&2
    exit 1
}
diff -u "$TASK_TMP/no-ignore-parent-reference-reset" "$TASK_TMP/no-ignore-parent-actual-reset"
rg --no-heading --byte-offset --only-matching --encoding utf-16le B encoding-offset-utf16le.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --byte-offset --only-matching --encoding utf-16le B encoding-offset-utf16le.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --only-matching --encoding utf-16le B - < encoding-offset-utf16le.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --only-matching --encoding utf-16le B - < encoding-offset-utf16le.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --only-matching B - < encoding-offset-utf16le.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --only-matching B - < encoding-offset-utf16le.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --multiline --only-matching --encoding utf-16le B - < encoding-offset-utf16le.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --multiline --only-matching --encoding utf-16le B - < encoding-offset-utf16le.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --json --encoding utf-16le B - < encoding-offset-utf16le.txt > "$TASK_TMP/expected-json"
"$TASK_TMP/gg" --json --encoding utf-16le B - < encoding-offset-utf16le.txt > "$TASK_TMP/actual-json"
jq -S -c 'select(.type == "match") | .data | {lines: .lines.text, line_number, absolute_offset, submatches: [.submatches[] | {start, end, match: .match.text}]}' "$TASK_TMP/expected-json" > "$TASK_TMP/expected"
jq -S -c 'select(.type == "match") | .data | {lines: .lines.text, line_number, absolute_offset, submatches: [.submatches[] | {start, end, match: .match.text}]}' "$TASK_TMP/actual-json" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
set +e
rg --no-heading --only-matching --encoding utf-16le --max-bytes=4 B - < encoding-offset-utf16le.txt > "$TASK_TMP/expected"
rg_status=$?
"$TASK_TMP/gg" --no-heading --only-matching --encoding utf-16le --max-bytes=4 B - < encoding-offset-utf16le.txt > "$TASK_TMP/actual"
gg_status=$?
set -e
[[ "$rg_status" -eq 1 && "$gg_status" -eq 1 && ! -s "$TASK_TMP/expected" && ! -s "$TASK_TMP/actual" ]] || {
    printf 'expected --max-bytes=4 to stop before the UTF-16 match (rg=%s, gg=%s)\n' "$rg_status" "$gg_status" >&2
    exit 1
}
rg --no-heading --only-matching --encoding utf-16le --max-bytes=6 B - < encoding-offset-utf16le.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --only-matching --encoding utf-16le --max-bytes=6 B - < encoding-offset-utf16le.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --with-filename -Esjis 'Шерлок Холмс' encoding-russian-sjis.txt > "$TASK_TMP/actual"
printf 'encoding-russian-sjis.txt:Шерлок Холмс\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --only-matching --encoding sjis 'Шерлок Холмс' - < encoding-russian-sjis.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --only-matching --encoding sjis 'Шерлок Холмс' - < encoding-russian-sjis.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --only-matching --encoding sjis 'Ш' encoding-sjis-boundary.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --only-matching --encoding sjis 'Ш' encoding-sjis-boundary.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
# A two-byte Shift_JIS character split by the 64 KiB input chunk boundary must
# be carried across decoder calls. A final incomplete lead byte must become
# U+FFFD just like the pinned encoding_rs decoder.
printf '%65535s\202\240\n' '' > "$TASK_TMP/encoding-edge/sjis-chunk-boundary.txt"
run_isolated_rg --no-heading --no-filename --only-matching --encoding sjis 'あ' \
    "$TASK_TMP/encoding-edge/sjis-chunk-boundary.txt" > "$TASK_TMP/expected"
run_isolated_gg --no-heading --no-filename --only-matching --encoding sjis 'あ' \
    "$TASK_TMP/encoding-edge/sjis-chunk-boundary.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
printf 'A\202' > "$TASK_TMP/encoding-edge/truncated-sjis.txt"
run_isolated_rg --no-heading --no-filename --only-matching --fixed-strings --encoding sjis '�' \
    "$TASK_TMP/encoding-edge/truncated-sjis.txt" > "$TASK_TMP/expected"
run_isolated_gg --no-heading --no-filename --only-matching --fixed-strings --encoding sjis '�' \
    "$TASK_TMP/encoding-edge/truncated-sjis.txt" > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
"$TASK_TMP/gg" --with-filename -Eeuc-jp 'Шерлок Холмс' encoding-russian-eucjp.txt > "$TASK_TMP/actual"
printf 'encoding-russian-eucjp.txt:Шерлок Холмс\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --only-matching --encoding euc-jp 'Шерлок Холмс' - < encoding-russian-eucjp.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --only-matching --encoding euc-jp 'Шерлок Холмс' - < encoding-russian-eucjp.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --encoding windows-1251 'А' encoding-cyrillic-windows1251.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --encoding windows-1251 'А' encoding-cyrillic-windows1251.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --encoding ' ISO-8859-1 ' '€' encoding-euro-windows1252.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --encoding ' ISO-8859-1 ' '€' encoding-euro-windows1252.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --encoding WINDOWS-1251 'А' encoding-cyrillic-windows1251.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --encoding WINDOWS-1251 'А' encoding-cyrillic-windows1251.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --encoding x-user-defined $'\uF780' encoding-label-x-user-defined.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --encoding x-user-defined $'\uF780' encoding-label-x-user-defined.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading --encoding iso-2022-jp '日本' encoding-label-iso2022jp.txt > "$TASK_TMP/expected"
"$TASK_TMP/gg" --no-heading --encoding iso-2022-jp '日本' encoding-label-iso2022jp.txt > "$TASK_TMP/actual"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

# Malformed input should follow encoding_rs replacement behavior on Linux.
compare_malformed_encoding() {
    local label="$1"
    local encoding="$2"
    local pattern="$3"
    local path="$4"
    if ! run_isolated_rg --no-heading --no-filename --line-number --fixed-strings \
        --encoding "$encoding" "$pattern" "$path" > "$TASK_TMP/expected"; then
        printf 'pinned ripgrep did not match malformed %s input as expected\n' "$label" >&2
        return 1
    fi
    if ! run_isolated_gg --no-heading --no-filename --line-number --fixed-strings \
        --encoding "$encoding" "$pattern" "$path" > "$TASK_TMP/actual"; then
        printf 'grip/gg did not match malformed %s input as expected\n' "$label" >&2
        return 1
    fi
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
}
compare_malformed_encoding invalid-utf8 utf-8 'A�(�B' "$TASK_TMP/encoding-edge/invalid-utf8.txt"
for windows1252_control in $'\u0081' $'\u008D' $'\u008F' $'\u0090' $'\u009D'; do
    compare_malformed_encoding undefined-windows1252 windows-1252 "A${windows1252_control}B" \
        "$TASK_TMP/encoding-edge/invalid-windows1252.txt"
done
compare_malformed_encoding invalid-sjis sjis 'A� B' "$TASK_TMP/encoding-edge/invalid-sjis.txt"
compare_malformed_encoding unpaired-utf16le utf-16le 'A�' "$TASK_TMP/encoding-edge/unpaired-utf16le.txt"
compare_malformed_encoding truncated-utf8 utf-8 'A�' "$TASK_TMP/encoding-edge/truncated-utf8.txt"

encoding_label_count=0
while IFS=$'\t' read -r encoding_class encoding_label; do
    encoding_label_count=$((encoding_label_count + 1))
    if [[ "$encoding_class" == REPLACEMENT ]]; then
        expect_exit 2 --encoding "$encoding_label" A encoding-label-ascii.txt
        continue
    fi
    case "$encoding_class" in
        UTF_16LE) label_fixture=encoding-label-utf16le.txt ;;
        UTF_16BE) label_fixture=encoding-label-utf16be.txt ;;
        *) label_fixture=encoding-label-ascii.txt ;;
    esac
    rg --no-heading --encoding "$encoding_label" A "$label_fixture" > "$TASK_TMP/expected"
    "$TASK_TMP/gg" --no-heading --encoding "$encoding_label" A "$label_fixture" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done < <(sed -nE 's/^GG_ENCODING_LABEL\(([A-Z0-9_]+), "([^"]+)"\)$/\1\t\2/p' "$ROOT/src/encoding_labels.inc")
[[ "$encoding_label_count" -eq 228 ]] || {
    printf 'expected 228 encoding_rs label cases, found %s\n' "$encoding_label_count" >&2
    exit 1
}

python3 "$ROOT/scripts/test_upstream_glob_cases.py" \
    --binary "$TASK_TMP/gg" \
    --cases "$ROOT/tests/data/upstream_globset_cases.json"

printf '%s\n' 'All gripgrep CLI regression checks passed.'
