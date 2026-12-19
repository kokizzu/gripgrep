# Performance comparison
BENCH_BINARY ?=
BENCH_REPORT ?=
BENCH_SOURCE_COMMIT ?=
BENCH_THREADS ?= 4
BENCH_CONTEXT_THREADS ?= $(BENCH_THREADS)
BENCH_FILES ?= 24
BENCH_ROWS_PER_FILE ?= 25000
BENCH_NEEDLE_EVERY ?= 101
BENCH_TARGET_EVERY ?= 251
BENCH_BASELINE_REF ?= HEAD
PROFILE_REPORT ?=

.PHONY: benchmark benchmark-pcre2-goose-cli benchmark-compare profile-search-syscalls profile-search-cpu test-benchmark-density clean
profile-search-syscalls: build-main
	@GRIPGREP_PROFILE_BINARY="$(abspath $(UPSTREAM_TEST_BINARY))" GRIPGREP_PROFILE_REPORT="$(PROFILE_REPORT)" bash scripts/profile_search_syscalls.sh

profile-search-cpu:
	@GRIPGREP_PROFILE_REPORT="$(PROFILE_REPORT)" bash scripts/profile_search_cpu.sh

benchmark:
	@GRIPGREP_BENCH_BINARY="$(BENCH_BINARY)" GRIPGREP_BENCH_REPORT="$(BENCH_REPORT)" GRIPGREP_BENCH_SOURCE_COMMIT="$(BENCH_SOURCE_COMMIT)" GRIPGREP_BENCH_THREADS="$(BENCH_THREADS)" GRIPGREP_BENCH_CONTEXT_THREADS="$(BENCH_CONTEXT_THREADS)" GRIPGREP_BENCH_FILES="$(BENCH_FILES)" GRIPGREP_BENCH_ROWS_PER_FILE="$(BENCH_ROWS_PER_FILE)" GRIPGREP_BENCH_NEEDLE_EVERY="$(BENCH_NEEDLE_EVERY)" GRIPGREP_BENCH_TARGET_EVERY="$(BENCH_TARGET_EVERY)" bash scripts/benchmark.sh

benchmark-pcre2-goose-cli: build-main
	@bash scripts/benchmark_pcre2_goose_cli.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

benchmark-compare: build-main
	@BENCH_CURRENT_BINARY="$(abspath $(UPSTREAM_TEST_BINARY))" BENCH_BASELINE_REF="$(BENCH_BASELINE_REF)" BENCH_REPORT="$(BENCH_REPORT)" BENCH_THREADS="$(BENCH_THREADS)" BENCH_CONTEXT_THREADS="$(BENCH_CONTEXT_THREADS)" BENCH_FILES="$(BENCH_FILES)" BENCH_ROWS_PER_FILE="$(BENCH_ROWS_PER_FILE)" BENCH_NEEDLE_EVERY="$(BENCH_NEEDLE_EVERY)" BENCH_TARGET_EVERY="$(BENCH_TARGET_EVERY)" bash scripts/benchmark-compare.sh

test-benchmark-density: build-main
	@bash scripts/test_benchmark_density.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

clean:
	@bash scripts/gripgrep.sh clean
