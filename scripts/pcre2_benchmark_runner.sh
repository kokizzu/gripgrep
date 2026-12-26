#!/usr/bin/env bash

pcre2_benchmark_pattern() {
    local pattern="${BENCH_PCRE2_PATTERN:-needle}"
    printf '%s' "$pattern"
}

pcre2_benchmark_run_with_threads() {
    local thread_count="$1"
    shift
    env "RIPGREP_THREADS=$thread_count" "$@"
}
