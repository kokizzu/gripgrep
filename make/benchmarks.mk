# Performance comparison
BENCH_BINARY ?=
BENCH_REPORT ?=
BENCH_SOURCE_COMMIT ?=
BENCH_BASELINE_REF ?= HEAD

benchmark:
	@GRIPGREP_BENCH_BINARY="$(BENCH_BINARY)" GRIPGREP_BENCH_REPORT="$(BENCH_REPORT)" GRIPGREP_BENCH_SOURCE_COMMIT="$(BENCH_SOURCE_COMMIT)" bash scripts/benchmark.sh

benchmark-pcre2-goose-cli: build-main
	@bash scripts/benchmark_pcre2_goose_cli.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

benchmark-compare: build
	@BENCH_CURRENT_BINARY="$(abspath $(UPSTREAM_TEST_BINARY))" BENCH_BASELINE_REF="$(BENCH_BASELINE_REF)" bash scripts/benchmark-compare.sh

clean:
	@bash scripts/gripgrep.sh clean
