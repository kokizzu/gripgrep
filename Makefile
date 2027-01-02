.DEFAULT_GOAL := help
.PHONY: clean-reviewed-task-scratch
.PHONY: plan-clean-reviewed-run-scratch apply-clean-reviewed-run-scratch test-clean-reviewed-run-scratch
.PHONY: build build-main build-native build-32 test test-32 test-pcre2-api test-pcre2-helper test-pcre2-goose-cli test-search-chunk-boundary test-match-only-output test-benchmark-density test-benchmark-compare-pcre2-helper test-benchmark-fixed-multifold benchmark-fixed-multifold-pinned benchmark-pcre2-goose-cli benchmark-pcre2-goose-cli-pinned test-pcre2-benchmark-pattern test-codec-helper test-lz4-frame test-brotli-decoder import-brotli-test-data test-encoding-parity test-encoding-exhaustive test-encoding-exhaustive-baseline generate-encoding-tables check-encoding-tables record-regex-literal-tests record-regex-matcher-tests record-regex-matcher-test-results record-regex-ban-tests record-regex-ban-test-results record-line-buffer-internal-tests record-line-buffer-internal-test-results record-searcher-error-internal-tests record-searcher-error-internal-test-results


# Goose toolchain and app commands
help:
	@printf '%s\n' 'gripgrep: Goose-based recursive search' '  make goose-version  Show the installed Goose compiler version' '  make goose-help     Show Goose compiler commands' '  make build          Build build/gg and optional PCRE2 helpers' '  make build-32       Build a 32-bit Linux build/gg-i686 for portability tests' '  make run ARGS="..." Run gg with arguments' '  make test           Run focused CLI regression tests' '  make test-32        Run focused CLI tests with the 32-bit build' '  make test-internals Run internal Goose unit tests ported from ripgrep' '  make clean-test-internal-scratch TASK_TMP=/tmp/... Remove a reviewed empty test scratch directory' '  make clean-reviewed-task-scratch TASK_TMP=/tmp/codex-gripgrep-... Remove a reviewed empty task scratch directory' '  make plan-clean-reviewed-run-scratch TASK_TMP=/tmp/gripgrep-run.ID|/tmp/gripgrep-bench.ID|/tmp/gripgrep-r-o-selector.ID|/tmp/gripgrep-pcre2-debug.ID TASK_PLAN=/tmp/gripgrep-clean-plan.ID.json Preview one non-empty generated scratch tree' '  make apply-clean-reviewed-run-scratch TASK_TMP=/tmp/gripgrep-run.ID|/tmp/gripgrep-bench.ID|/tmp/gripgrep-r-o-selector.ID|/tmp/gripgrep-pcre2-debug.ID TASK_PLAN=/tmp/gripgrep-clean-plan.ID.json Remove the unchanged reviewed tree' '  make test-clean-reviewed-run-scratch  Test reviewed run-scratch cleanup on fixtures' '  make test-parallel-search  Check parallel search behavior and output' '  make format         Format Goose source' '  make format-check   Check Goose source formatting' '  make benchmark      Compare gg with rg and grep' '  make benchmark-compare Compare a baseline Goose build with the working tree' '  make install-upstream-rust-toolchain Install pinned Rust 1.96 for the upstream test suite' '  make upstream-test-matrix  Inventory every test built by pinned ripgrep' '  make refresh-upstream-test-matrix  Rebuild the matrix and reset run statuses' '  make check-upstream-test-matrix  Verify inventory completeness' '  make upstream-test-codecs Build real Brotli/LZ4 command adapters for upstream tests' '  make upstream-integration-test  Run all 387 upstream CLI cases against gg' '  make upstream-pcre2-integration-test Run all upstream integration cases with PCRE2 enabled' '  make upstream-integration-32-test  Run the 32-bit-only upstream CLI case' '  make upstream-pcre2-integration-32-test Run the 32-bit-only PCRE2 integration case' '  make upstream-workspace-test  Run all upstream workspace tests including ignored cases' '  make plan-clean-upstream-test-scratch  Preview exact disposable scratch' '  make clean-upstream-test-scratch  Remove reviewed upstream test scratch' '  make plan-source-prune PLAN=/tmp/...  Preview cloned Rust source removal' '  make apply-source-prune PLAN=/tmp/... Apply the reviewed removal plan' '  make clean          Remove the generated build/ directory'
	@printf '%s\n' '  make test-pcre2-helper  Check optional Goose PCRE2 helper dispatch and both sonames'
	@printf '%s\n' '  make test-pcre2-api  Check PCRE2 API and Goose literal-engine parity'
	@printf '%s\n' '  make build-main     Build only the primary Goose binary'
	@printf '%s\n' '  make build-native   Build build/gg-native with host-specific GCC optimization flags'
	@printf '%s\n' '  make benchmark-pcre2-goose-cli BENCH_CURRENT_THREADS=4|auto [BENCH_PCRE2_PATTERN=REGEX BENCH_PCRE2_IGNORE_CASE=1 BENCH_PCRE2_LITERAL_TEXT=TEXT BENCH_PCRE2_FALSE_PREFIX_TEXT=TEXT BENCH_PCRE2_REPEATED_SUFFIX_TEXT=TEXT]  Compare PCRE2 throughput with exact stdout/stderr byte and status parity across tools'
	@printf '%s\n' '  make benchmark-pcre2-count-sparse  Measure helper-enabled sparse PCRE2 digit-pair count against ripgrep and GNU grep'
	@printf '%s\n' '  make test-benchmark-pcre2-count-sparse  Check sparse PCRE2 count parity and benchmark reporting'
	@printf '%s\n' '  make benchmark-pcre2-goose-cli-pinned BENCH_CPUS=8-15 BENCH_CURRENT_THREADS=4|auto [BENCH_PCRE2_PATTERN=REGEX BENCH_PCRE2_IGNORE_CASE=1 BENCH_PCRE2_LITERAL_TEXT=TEXT BENCH_PCRE2_FALSE_PREFIX_TEXT=TEXT BENCH_PCRE2_REPEATED_SUFFIX_TEXT=TEXT]  Pin the PCRE2 comparison tools to one CPU set'
	@printf '%s\n' '  make benchmark BENCH_THREADS=8 BENCH_RIPGREP_THREADS=8 BENCH_FILES=192 BENCH_ROWS_PER_FILE=3125 BENCH_NEEDLE_EVERY=101 BENCH_TARGET_EVERY=251 BENCH_NEAR_PREFIX_EVERY=17 BENCH_NEAR_PREFIX_TEXT=nexxxxxx  Compare worker counts, corpus shapes, match rates, and false-prefix collisions'
	@printf '%s\n' '  make benchmark-pinned BENCH_CPUS=8,10,12,13  Pin the search-only benchmark tools to one CPU set'
	@printf '%s\n' '  make benchmark BENCH_CONTEXT_LINE_NUMBERS=0  Compare -C 1 throughput without line-number output'
	@printf '%s\n' '  make benchmark BENCH_CONTEXT_LINES=5  Compare multi-line context throughput'
	@printf '%s\n' '  make benchmark BENCH_CONTEXT_REGEX=1  Benchmark regex context instead of fixed context'
	@printf '%s\n' '  make benchmark BENCH_CONTEXT_PCRE=1  Benchmark native PCRE2 context instead of fixed context'
	@printf '%s\n' '  make benchmark BENCH_MMAP=1  Compare explicit mmap-mode search throughput'
	@printf '%s\n' '  make benchmark BENCH_TEXT=1  Compare text-mode throughput with binary detection disabled'
	@printf '%s\n' '  make benchmark BENCH_COUNT_ONLY=1  Add count-only fixed/regex runs to separate scanning from per-match output cost'
	@printf '%s\n' '  make benchmark-pinned BENCH_SINK=file  Time full writes to a private regular file (default null)'
	@printf '%s\n' '  make benchmark BENCH_COLOR=always  Compare forced-color output through the rendered-line printer'
	@printf '%s\n' '  make benchmark BENCH_REGEX="needle"  Measure a selected regex expression'
	@printf '%s\n' '  make benchmark-compare-pinned BENCH_BASELINE_REF=<commit> BENCH_CURRENT_REF=<commit> BENCH_CPUS=0-7  Compare exact source commits, or omit BENCH_CURRENT_REF to compare the working tree'
	@printf '%s\n' '  make benchmark-compare-native-pinned BENCH_CPUS=0-7  Compare a native-target GCC build with the default GCC build'
	@printf '%s\n' '  make benchmark-inline-level-pinned BENCH_INLINE_LEVEL=1 BENCH_CPUS=0-7 BENCH_REPORT=/absolute/report.md  Compare a supplied Goose inlining level with the default build'
	@printf '%s\n' '  make benchmark-fixed-fold-numbered-pinned  Compare fixed -i -n -b -o against a Goose baseline, rg, and GNU grep'
	@printf '%s\n' '  make profile-search-syscalls  Compare syscall counts across search modes'
	@printf '%s\n' '  make profile-search-cpu  Profile Goose CPU hot paths with gprof'
	@printf '%s\n' '  make profile-search-gprofng  Profile current Goose search paths with gprofng sampling'
	@printf '%s\n' '    GRIPGREP_PROFILE_MODE=traversal GRIPGREP_PROFILE_TRAVERSAL_FILES=25000 GRIPGREP_PROFILE_TRAVERSAL_REPEATS=1 make profile-search-syscalls  Count directory-listing syscalls'
	@printf '%s\n' '    PROFILE_MODES="regex regex-count" PROFILE_CPUS=9  Pin regex output and count profiles to one CPU'
	@printf '%s\n' '    PROFILE_MODES="fixed fixed-match-only fixed-two-literal-match-only-n fixed-two-literal-match-only-b regex context context-two-literal-fixed pcre2 traversal" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=0 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile high-collision paths; repeat input paths to collect more samples without enlarging the fixture'
	@printf '%s\n' '    PROFILE_BUILD_TARGET=build-main PROFILE_MODES="fixed-fold-match-only" PROFILE_NEEDLE_EVERY=101 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx PROFILE_CPUS=9  Profile case-insensitive fixed -o with exact parity'
	@printf '%s\n' '    PROFILE_BUILD_TARGET=build-main PROFILE_MODES="fixed-fold-numbered-match-only" PROFILE_NEEDLE_EVERY=101 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx PROFILE_CPUS=9  Profile case-insensitive fixed -n -b -o with exact parity'
	@printf '%s\n' '    PROFILE_BUILD_TARGET=build-main PROFILE_MODES="fixed-multifold" PROFILE_FIXED_MULTIFOLD_CASE=sparse PROFILE_FILES=24 PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_CPUS=9  Profile multi-pattern case-insensitive fixed search (sparse, dense, or miss) with exact parity'
	@printf '%s\n' '    PROFILE_MODES="pcre2-sparse pcre2-match-only-n-sparse pcre2-match-only-b-sparse pcre2-context-sparse pcre2-context-c5-sparse" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=128 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile sparse PCRE2 match, line/byte-numbered match-only, C1, and C5 context modes'
	@printf '%s\n' '    PROFILE_MODES="pcre2-case-reset-sparse" PROFILE_PCRE_PATTERN="(?-i)needle" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=128 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile sparse full-line PCRE2 case reset with command-line -i and exact parity'
	@printf '%s\n' '    PROFILE_MODES="pcre2-match-only-sparse" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=128 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile sparse PCRE2 -o match-only without line/byte numbers'
	@printf '%s\n' '    PROFILE_MODES="regex-match-only-n-sparse regex-match-only-b-sparse" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=128 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile sparse default-regex line/byte-numbered match-only modes'
	@printf '%s\n' '    PROFILE_MODES="regex-context-c5-sparse fixed-context-c5-sparse" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=128 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile sparse default-regex and fixed-string five-line context'
	@printf '%s\n' '    PROFILE_MODES="fixed-count-sparse" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=128 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile sparse fixed-string count'
	@printf '%s\n' '    PROFILE_MODES="regex-count-sparse" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=128 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile sparse default-regex count'
	@printf '%s\n' '    PROFILE_MODES="pcre2-digit-pair-count-sparse" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=20 PROFILE_NEEDLE_EVERY=0 PROFILE_TARGET_EVERY=128 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=target-4x PROFILE_PCRE_PATTERN="target-[0-9]{2}" UPSTREAM_TEST_BINARY=build/gg-pcre2 PROFILE_CPUS=9  Profile helper-enabled sparse PCRE2 digit-pair count'
	@printf '%s\n' '    PROFILE_MODES="regex-all-miss" PROFILE_ROWS_PER_FILE=250000 PROFILE_INPUT_REPEATS=100 PROFILE_NEEDLE_EVERY=0 PROFILE_TARGET_EVERY=0 PROFILE_NEAR_PREFIX_EVERY=1 PROFILE_NEAR_PREFIX_TEXT=nexxxxxx  Profile all-miss default-regex full-line with exact parity'
	@printf '%s\n' '    PROFILE_MODES="traversal" PROFILE_TRAVERSAL_FILES=25000 PROFILE_TRAVERSAL_REPEATS=100  Profile directory traversal without a multi-million-file fixture'
	@printf '%s\n' '    PROFILE_MODES="recursive-fixed-match-only" PROFILE_TRAVERSAL_ROOT=/tmp/gripgrep-run.ID/D2 PROFILE_TRAVERSAL_REPEATS=200 PROFILE_CPUS=9  Profile a verified recursive fixed -o tree with exact rg/grep parity'
	@printf '%s\n' '    PROFILE_MODES="recursive-regex-match-only" PROFILE_TRAVERSAL_ROOT=/tmp/gripgrep-run.ID/D2 PROFILE_TRAVERSAL_REPEATS=800 PROFILE_CPUS=9  Profile current recursive regex -o with exact rg/grep parity'
	@printf '%s\n' '    PROFILE_BUILD_TARGET=build-main PROFILE_MODES="fixed regex context traversal recursive-regex-match-only"  Skip unused PCRE2 helper builds for profiles that do not require PCRE2'
	@printf '%s\n' '    PROFILE_MODES="recursive-pcre2-match-only" PROFILE_TRAVERSAL_ROOT=/tmp/gripgrep-run.ID/D2 PROFILE_TRAVERSAL_REPEATS=800 PROFILE_CPUS=9  Profile current recursive PCRE2 -o with exact rg/grep parity before sampling'
	@printf '%s\n' '  make test-profile-search-corpus  Test global rows and token precedence in CPU profile fixtures'
	@printf '%s\n' '  make test-profile-search-gprofng  Test gprofng profiling and exact mode parity'
	@printf '%s\n' '  make test-profile-search-syscalls  Test syscall profiler fixtures and arguments'
	@printf '%s\n' '  make test-pcre2-goose-cli  Check Goose literal -P routing without helpers'
	@printf '%s\n' '  make test-pcre2-benchmark-pattern  Test raw -P benchmark configuration and byte-parity checks'
	@printf '%s\n' '  make test-codec-helper  Run focused Brotli/LZ4 adapter compatibility tests'
	@printf '%s\n' '  make test-lz4-frame  Run Goose LZ4 block and frame decoder tests'
	@printf '%s\n' '  make test-brotli-decoder  Run Goose Brotli decoder and Huffman tests'
	@printf '%s\n' '  make import-brotli-test-data BROTLI_REFERENCE_ROOT=/path/to/burli  Import attributed Brotli tables from the reviewed Rust reference'
	@printf '%s\n' '  make test-encoding-parity  Differential-test all encoding labels and stream boundaries against pinned ripgrep'
	@printf '%s\n' '  make test-encoding-exhaustive  Compare exhaustive byte-domain decoder corpora with pinned ripgrep'
	@printf '%s\n' '  make test-encoding-exhaustive-baseline  Report current host-decoder differences without failing'
	@printf '%s\n' '  make generate-encoding-tables  Generate Goose decoder tables from pinned ripgrep'
	@printf '%s\n' '  make check-encoding-tables  Verify generated Goose decoder tables against pinned ripgrep'
	@printf '%s\n' '  make test-upstream-matrix  Test upstream matrix result tracking'
	@printf '%s\n' '  make test-directory-enumeration  Check byte-safe directory traversal parity'
	@printf '%s\n' '  make test-search-chunk-boundary  Check fixed and regex matching across input chunks'
	@printf '%s\n' '  make test-match-only-output  Check fixed -o output parity for repeated matches and printer options'
	@printf '%s\n' '  make test-benchmark-density  Verify benchmark corpus match-rate settings'
	@printf '%s\n' '  make test-benchmark-fixed-multifold  Verify multi-pattern fixed-fold parity and report generation'
	@printf '%s\n' '  make benchmark-fixed-multifold-pinned BENCH_FIXED_MULTIFOLD_CPU=9  Compare `-F -i -f` throughput against exact Goose sources, ripgrep and GNU grep'
	@printf '%s\n' '  make test-benchmark-compare-pcre2-helper  Verify exact-source PCRE2 context comparison builds helper siblings'
	@printf '%s\n' '  make unicode-casefold-table  Import Unicode 16 case-fold and uppercase data from regex-syntax 0.8.12'
	@printf '%s\n' '  make unicode-script-properties  Import Unicode 16 Script and Script_Extensions ranges and aliases'
	@printf '%s\n' '  make check-unicode-script-properties Verify imported Unicode 16 Script and Script_Extensions data'
	@printf '%s\n' '  make unicode-general-category-table Import Unicode 16 General_Category ranges and aliases'
	@printf '%s\n' '  make check-unicode-general-category-table Verify imported Unicode 16 General_Category data'
	@printf '%s\n' '  make unicode-binary-property-table Import Unicode 16 binary-property ranges and aliases'
	@printf '%s\n' '  make check-unicode-binary-property-table Verify imported Unicode 16 binary properties'
	@printf '%s\n' '  make generate-upstream-default-types  Import the pinned ripgrep file-type table' '  make check-upstream-default-types  Verify the generated type table'
	@printf '%s\n' '  make generate-upstream-glob-cases  Port globset match examples into Goose CLI fixtures'
	@printf '%s\n' '  make upstream-glob-port-test  Run the pinned globset match examples against gg'
	@printf '%s\n' '  make record-upstream-glob-port-cases  Record tested glob cases in the upstream matrix'
	@printf '%s\n' '  make record-glob-internal-tests  Run and record Goose globset API tests in the upstream matrix'
	@printf '%s\n' '  make record-glob-internal-test-results  Apply a previously captured Goose glob test report to the upstream matrix'
	@printf '%s\n' '  make record-ignore-internal-tests  Run and record Goose ignore matcher and walker tests in the upstream matrix'
	@printf '%s\n' '  make record-ignore-internal-test-results  Apply a captured Goose ignore test report to the upstream matrix'
	@printf '%s\n' '  make record-line-helper-internal-tests  Run and record Goose line count, location, and LineStep ports in the upstream matrix'
	@printf '%s\n' '  make record-matcher-api-tests  Run and record Goose matcher, capture, replacement, and empty-line API tests in the upstream matrix'
	@printf '%s\n' '  make record-pcre2-wrapper-tests  Run and record Goose PCRE2 matcher cases in the upstream matrix'
	@printf '%s\n' '  make record-searcher-binary-tests  Run and record Goose binary offset cases in the upstream matrix'
	@printf '%s\n' '  make record-searcher-error-internal-tests  Run and record Goose searcher glue/config error cases'
	@printf '%s\n' '  make record-searcher-error-internal-test-results  Apply a captured searcher error report to the upstream matrix'
	@printf '%s\n' '  make record-file-type-api-tests  Run and record invalid file type definition rollback in the upstream matrix'
	@printf '%s\n' '  make record-escape-api-tests  Run and record byte escape/unescape cases in the upstream matrix'
	@printf '%s\n' '  make record-printer-path-tests  Run and record terminal path escaping in the upstream matrix'
	@printf '%s\n' '  make record-printer-number-tests  Run and record decimal formatter parity in the upstream matrix'
	@printf '%s\n' '  make record-printer-api-tests  Run and record Goose printer API parity in the upstream matrix'
	@printf '%s\n' '  make record-regex-literal-tests  Run and record all 14 Goose regex literal parity groups'
	@printf '%s\n' '  make record-regex-matcher-tests  Run and record the five Goose regex matcher parity groups'
	@printf '%s\n' '  make record-regex-matcher-test-results  Apply a captured regex matcher report to the upstream matrix'
	@printf '%s\n' '  make record-regex-ban-tests  Run and record Goose NUL-ban matcher parity cases'
	@printf '%s\n' '  make record-regex-ban-test-results  Apply a captured regex NUL-ban report to the upstream matrix'
	@printf '%s\n' '  make record-line-buffer-internal-tests  Run and record the 11 Goose line-buffer parity cases'
	@printf '%s\n' '  make record-line-buffer-internal-test-results  Apply a captured line-buffer report to the upstream matrix'
	@printf '%s\n' '  make record-json-printer-tests  Run and record JSON begin/end printer behavior in the upstream matrix'
	@printf '%s\n' '  make record-cli-flag-tests  Run and record Goose CLI option metadata and completion invariants in the upstream matrix'

goose-version:
	@bash scripts/gripgrep.sh version

goose-help:
	@bash scripts/gripgrep.sh help

goose:
	@test -n "$(ARGS)" || (printf '%s\n' 'Usage: make goose ARGS="help [topic]"' >&2; exit 2)
	@bash scripts/gripgrep.sh goose $(ARGS)

# Application lifecycle
build:
	@bash scripts/gripgrep.sh build "$(OUT)"

build-main:
	@bash scripts/gripgrep.sh build-main "$(OUT)"

build-native:
	@bash scripts/build-native.sh "$(OUT)"

GOOSE_STACK_RESERVE_32 ?= 32M

build-32:
	@GOOSE_STACK_RESERVE_32="$(GOOSE_STACK_RESERVE_32)" bash scripts/gripgrep.sh build-32 "$(OUT)"

run:
	@test -n "$(ARGS)" || (printf '%s\n' 'Usage: make run ARGS="PATTERN [PATH ...]"' >&2; exit 2)
	@bash scripts/gripgrep.sh run $(ARGS)

test: build test-upstream-matrix check-unicode-general-category-table check-unicode-binary-property-table check-unicode-script-properties
	@GRIPGREP_TEST_BINARY="$(abspath $(UPSTREAM_TEST_BINARY))" bash scripts/test.sh

test-32: build-32 test-upstream-matrix check-unicode-general-category-table check-unicode-binary-property-table check-unicode-script-properties
	@GRIPGREP_TEST_BINARY="$(abspath $(UPSTREAM_TEST_BINARY_32))" GRIPGREP_TEST_BITS=32 bash scripts/test.sh

test-internals:
	@bash scripts/test-internals.sh

# Application regression tests
test-directory-enumeration: build-main
	@GRIPGREP_TEST_BINARY="$(abspath $(UPSTREAM_TEST_BINARY))" bash scripts/test-directory-enumeration.sh

test-search-chunk-boundary: build-main
	@bash scripts/test_search_chunk_boundary.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

test-match-only-output: build-main
	@bash scripts/test_match_only_output.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

test-pcre2-helper: build
	@bash scripts/test_pcre2_helper.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

test-pcre2-api:
	@bash scripts/test_pcre2_api.sh

test-pcre2-goose-cli: build-main
	@bash scripts/test_pcre2_goose_cli.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

clean-test-internal-scratch:
	@test -n "$(TASK_TMP)" || (printf '%s\n' 'Usage: make clean-test-internal-scratch TASK_TMP=/tmp/gripgrep-internal-test.*' >&2; exit 2)
	@bash scripts/test-internals.sh clean "$(TASK_TMP)"

clean-reviewed-task-scratch:
	@test -n "$(TASK_TMP)" || (printf '%s\n' 'Usage: make clean-reviewed-task-scratch TASK_TMP=/tmp/codex-gripgrep-...' >&2; exit 2)
	@bash scripts/clean-reviewed-task-scratch.sh "$(TASK_TMP)"

plan-clean-reviewed-run-scratch:
	@test -n "$(TASK_TMP)" -a -n "$(TASK_PLAN)" || (printf '%s\n' 'Usage: make plan-clean-reviewed-run-scratch TASK_TMP=/tmp/gripgrep-run.ID, /tmp/gripgrep-bench.ID, /tmp/gripgrep-r-o-selector.ID, or /tmp/gripgrep-pcre2-debug.ID TASK_PLAN=/tmp/gripgrep-clean-plan.ID.json' >&2; exit 2)
	@python3 scripts/clean_reviewed_run_scratch.py plan --scratch "$(TASK_TMP)" --plan "$(TASK_PLAN)"

apply-clean-reviewed-run-scratch:
	@test -n "$(TASK_TMP)" -a -n "$(TASK_PLAN)" || (printf '%s\n' 'Usage: make apply-clean-reviewed-run-scratch TASK_TMP=/tmp/gripgrep-run.ID, /tmp/gripgrep-bench.ID, /tmp/gripgrep-r-o-selector.ID, or /tmp/gripgrep-pcre2-debug.ID TASK_PLAN=/tmp/gripgrep-clean-plan.ID.json' >&2; exit 2)
	@python3 scripts/clean_reviewed_run_scratch.py apply --scratch "$(TASK_TMP)" --plan "$(TASK_PLAN)"

test-clean-reviewed-run-scratch:
	@PYTHONDONTWRITEBYTECODE=1 python3 tests/test_clean_reviewed_run_scratch.py

test-parallel-search:
	@bash scripts/test-parallel-search.sh

test-upstream-matrix:
	@PYTHONDONTWRITEBYTECODE=1 python3 tests/test_upstream_test_matrix.py

format:
	@bash scripts/gripgrep.sh goose format src/gripgrep.goose
	@bash scripts/gripgrep.sh goose format src/pcre2_goose.goose
	@bash scripts/gripgrep.sh goose format tests/pcre2_ffi_probe.goose
	@bash scripts/gripgrep.sh goose format tests/support/decompress_tool.goose
	@bash scripts/gripgrep.sh goose format tests/support/lz4_frame.goose
	@bash scripts/gripgrep.sh goose format tests/support/lz4_frame_tests.goose
	@bash scripts/gripgrep.sh goose format tests/support/brotli_decoder.goose
	@bash scripts/gripgrep.sh goose format tests/support/brotli_huffman.goose
	@test ! -f tests/support/brotli_dictionary_tables.goose || bash scripts/gripgrep.sh goose format tests/support/brotli_dictionary_tables.goose
	@test ! -f tests/support/brotli_dictionary.goose || bash scripts/gripgrep.sh goose format tests/support/brotli_dictionary.goose
	@bash scripts/gripgrep.sh goose format tests/support/brotli_decoder_tests.goose

format-check:
	@bash scripts/gripgrep.sh goose format --check src/gripgrep.goose
	@bash scripts/gripgrep.sh goose format --check src/pcre2_goose.goose
	@bash scripts/gripgrep.sh goose format --check tests/pcre2_ffi_probe.goose
	@bash scripts/gripgrep.sh goose format --check tests/support/decompress_tool.goose
	@bash scripts/gripgrep.sh goose format --check tests/support/lz4_frame.goose
	@bash scripts/gripgrep.sh goose format --check tests/support/lz4_frame_tests.goose
	@bash scripts/gripgrep.sh goose format --check tests/support/brotli_decoder.goose
	@bash scripts/gripgrep.sh goose format --check tests/support/brotli_huffman.goose
	@test ! -f tests/support/brotli_dictionary_tables.goose || bash scripts/gripgrep.sh goose format --check tests/support/brotli_dictionary_tables.goose
	@test ! -f tests/support/brotli_dictionary.goose || bash scripts/gripgrep.sh goose format --check tests/support/brotli_dictionary.goose
	@bash scripts/gripgrep.sh goose format --check tests/support/brotli_decoder_tests.goose


include make/encoding.mk
include make/unicode.mk
include make/benchmarks.mk
include make/upstream-source.mk
include make/upstream-tests.mk
include make/upstream-internal-tests.mk
