#!/usr/bin/env bash

pcre2_benchmark_pattern() {
    local pattern="${BENCH_PCRE2_PATTERN:-needle}"
    printf '%s' "$pattern"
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
