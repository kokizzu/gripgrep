#!/usr/bin/env bash

pcre2_benchmark_pattern() {
    local pattern="${BENCH_PCRE2_PATTERN:-needle}"
    printf '%s' "$pattern"
}

pcre2_benchmark_literal_text() {
    local text="${BENCH_PCRE2_LITERAL_TEXT:-needle}"
    printf '%s' "$text"
}

pcre2_benchmark_false_prefix_text() {
    local text="${BENCH_PCRE2_FALSE_PREFIX_TEXT:-dldldlne}"
    printf '%s' "$text"
}

pcre2_benchmark_repeated_suffix_text() {
    local text="${BENCH_PCRE2_REPEATED_SUFFIX_TEXT:-needl}"
    printf '%s' "$text"
}

pcre2_benchmark_ignore_case_flag() {
    case "${BENCH_PCRE2_IGNORE_CASE:-0}" in
        0) return 0 ;;
        1) printf '%s' '-i' ;;
        *) printf 'invalid PCRE2 ignore-case setting: %s\n' "$BENCH_PCRE2_IGNORE_CASE" >&2; return 2 ;;
    esac
}

pcre2_benchmark_helper_binary() {
    printf '%s-pcre2' "$1"
}

pcre2_benchmark_enable_helper_source() {
    local source="$1"
    sed -i 's/^const PCRE2_HELPER = false;$/const PCRE2_HELPER = true;/' "$source"
    rg -q '^const PCRE2_HELPER = true;$' "$source"
}

pcre2_benchmark_run_with_threads() {
    local thread_count="$1"
    shift
    if [[ "$thread_count" == auto ]]; then
        env -u RIPGREP_THREADS "$@"
        return
    fi
    env "RIPGREP_THREADS=$thread_count" "$@"
}

pcre2_benchmark_files_match() {
    local stream="$1" scenario="$2" baseline="$3" candidate
    shift 3
    for candidate in "$@"; do
        if ! cmp -s -- "$baseline" "$candidate"; then
            printf 'PCRE2 %s byte mismatch in %s: %s differs from baseline\n' \
                "$stream" "$scenario" "$candidate" >&2
            return 1
        fi
    done
}
