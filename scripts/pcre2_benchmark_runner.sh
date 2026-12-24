#!/usr/bin/env bash

pcre2_benchmark_run_with_threads() {
    local thread_count="$1"
    shift
    env "RIPGREP_THREADS=$thread_count" "$@"
}
