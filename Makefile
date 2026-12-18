.DEFAULT_GOAL := help
.PHONY: build build-32 test test-32 test-pcre2-api test-pcre2-helper test-codec-helper test-encoding-parity test-encoding-exhaustive test-encoding-exhaustive-baseline generate-encoding-tables check-encoding-tables


# Goose toolchain and app commands
help:
	@printf '%s\n' 'gripgrep: Goose-based recursive search' '  make goose-version  Show the installed Goose compiler version' '  make goose-help     Show Goose compiler commands' '  make build          Build build/gg and optional PCRE2 helpers' '  make build-32       Build a 32-bit Linux build/gg-i686 for portability tests' '  make run ARGS="..." Run gg with arguments' '  make test           Run focused CLI regression tests' '  make test-32        Run focused CLI tests with the 32-bit build' '  make test-internals Run internal Goose unit tests ported from ripgrep' '  make clean-test-internal-scratch TASK_TMP=/tmp/... Remove a reviewed empty test scratch directory' '  make test-parallel-search  Check parallel search behavior and output' '  make format         Format Goose source' '  make format-check   Check Goose source formatting' '  make benchmark      Compare gg with rg and grep' '  make benchmark-compare Compare a baseline Goose build with the working tree' '  make install-upstream-rust-toolchain Install pinned Rust 1.96 for the upstream test suite' '  make upstream-test-matrix  Inventory every test built by pinned ripgrep' '  make refresh-upstream-test-matrix  Rebuild the matrix and reset run statuses' '  make check-upstream-test-matrix  Verify inventory completeness' '  make upstream-test-codecs Build real Brotli/LZ4 command adapters for upstream tests' '  make upstream-integration-test  Run all 387 upstream CLI cases against gg' '  make upstream-pcre2-integration-test Run all upstream integration cases with PCRE2 enabled' '  make upstream-integration-32-test  Run the 32-bit-only upstream CLI case' '  make upstream-pcre2-integration-32-test Run the 32-bit-only PCRE2 integration case' '  make upstream-workspace-test  Run all upstream workspace tests including ignored cases' '  make plan-clean-upstream-test-scratch  Preview exact disposable scratch' '  make clean-upstream-test-scratch  Remove reviewed upstream test scratch' '  make plan-source-prune PLAN=/tmp/...  Preview cloned Rust source removal' '  make apply-source-prune PLAN=/tmp/... Apply the reviewed removal plan' '  make clean          Remove the generated build/ directory'
	@printf '%s\n' '  make test-pcre2-helper  Check optional Goose PCRE2 helper dispatch and both sonames'
	@printf '%s\n' '  make test-pcre2-api  Check Goose PCRE2 compile, match, and capture FFI'
	@printf '%s\n' '  make test-codec-helper  Run focused Brotli/LZ4 adapter compatibility tests'
	@printf '%s\n' '  make test-encoding-parity  Differential-test all encoding labels and stream boundaries against pinned ripgrep'
	@printf '%s\n' '  make test-encoding-exhaustive  Compare exhaustive byte-domain decoder corpora with pinned ripgrep'
	@printf '%s\n' '  make test-encoding-exhaustive-baseline  Report current host-decoder differences without failing'
	@printf '%s\n' '  make generate-encoding-tables  Generate Goose decoder tables from pinned ripgrep'
	@printf '%s\n' '  make check-encoding-tables  Verify generated Goose decoder tables against pinned ripgrep'
	@printf '%s\n' '  make test-upstream-matrix  Test upstream matrix result tracking'
	@printf '%s\n' '  make test-directory-enumeration  Check byte-safe directory traversal parity'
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
	@printf '%s\n' '  make record-file-type-api-tests  Run and record invalid file type definition rollback in the upstream matrix'
	@printf '%s\n' '  make record-escape-api-tests  Run and record byte escape/unescape cases in the upstream matrix'
	@printf '%s\n' '  make record-printer-path-tests  Run and record terminal path escaping in the upstream matrix'
	@printf '%s\n' '  make record-printer-number-tests  Run and record decimal formatter parity in the upstream matrix'
	@printf '%s\n' '  make record-printer-api-tests  Run and record Goose printer API parity in the upstream matrix'
	@printf '%s\n' '  make record-json-printer-tests  Run and record JSON begin/end printer behavior in the upstream matrix'
	@printf '%s\n' '  make record-cli-flag-tests  Run and record completion option-name invariants in the upstream matrix'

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
test-directory-enumeration: build
	@GRIPGREP_TEST_BINARY="$(abspath $(UPSTREAM_TEST_BINARY))" bash scripts/test-directory-enumeration.sh

test-pcre2-helper: build
	@bash scripts/test_pcre2_helper.sh "$(abspath $(UPSTREAM_TEST_BINARY))"

test-pcre2-api:
	@bash scripts/test_pcre2_api.sh

# Encoding compatibility tests
ENCODING_TEST_RG ?= $(UPSTREAM_TEST_SCRATCH)/cargo-target/debug/rg

test-encoding-parity: build
	@python3 scripts/test_encoding_parity.py --reference "$(ENCODING_TEST_RG)" --candidate "$(abspath $(UPSTREAM_TEST_BINARY))" --labels src/encoding_labels.inc --upstream-ref "$(UPSTREAM_TEST_REF)"

test-encoding-exhaustive: build
	@python3 scripts/test_encoding_parity.py --reference "$(ENCODING_TEST_RG)" --candidate "$(abspath $(UPSTREAM_TEST_BINARY))" --labels src/encoding_labels.inc --upstream-ref "$(UPSTREAM_TEST_REF)" --exhaustive

test-encoding-exhaustive-baseline: build
	@python3 scripts/test_encoding_parity.py --reference "$(ENCODING_TEST_RG)" --candidate "$(abspath $(UPSTREAM_TEST_BINARY))" --labels src/encoding_labels.inc --upstream-ref "$(UPSTREAM_TEST_REF)" --exhaustive --allow-differences

generate-encoding-tables:
	@python3 scripts/generate_encoding_tables.py --reference "$(ENCODING_TEST_RG)" --labels src/encoding_labels.inc --upstream-ref "$(UPSTREAM_TEST_REF)" --output src/encoding_tables.goose

check-encoding-tables:
	@python3 scripts/generate_encoding_tables.py --reference "$(ENCODING_TEST_RG)" --labels src/encoding_labels.inc --upstream-ref "$(UPSTREAM_TEST_REF)" --output src/encoding_tables.goose --check

clean-test-internal-scratch:
	@test -n "$(TASK_TMP)" || (printf '%s\n' 'Usage: make clean-test-internal-scratch TASK_TMP=/tmp/gripgrep-internal-test.*' >&2; exit 2)
	@bash scripts/test-internals.sh clean "$(TASK_TMP)"

test-parallel-search:
	@bash scripts/test-parallel-search.sh

test-upstream-matrix:
	@PYTHONDONTWRITEBYTECODE=1 python3 tests/test_upstream_test_matrix.py

format:
	@bash scripts/gripgrep.sh goose format src/gripgrep.goose

format-check:
	@bash scripts/gripgrep.sh goose format --check src/gripgrep.goose

# Unicode compatibility data
UNICODE_CASEFOLD_SOURCE ?= $(firstword $(wildcard $(HOME)/.cargo/registry/src/*/regex-syntax-0.8.12/src/unicode_tables/case_folding_simple.rs))
UNICODE_PROPERTIES_SOURCE ?= $(firstword $(wildcard $(HOME)/.cargo/registry/src/*/regex-syntax-0.8.12/src/unicode_tables/property_bool.rs))
UNICODE_GENERAL_CATEGORY_SOURCE ?= $(firstword $(wildcard $(HOME)/.cargo/registry/src/*/regex-syntax-0.8.12/src/unicode_tables/general_category.rs))
UNICODE_PROPERTY_VALUES_SOURCE ?= $(firstword $(wildcard $(HOME)/.cargo/registry/src/*/regex-syntax-0.8.12/src/unicode_tables/property_values.rs))
UNICODE_PROPERTY_NAMES_SOURCE ?= $(firstword $(wildcard $(HOME)/.cargo/registry/src/*/regex-syntax-0.8.12/src/unicode_tables/property_names.rs))
UNICODE_SCRIPT_SOURCE ?= $(firstword $(wildcard $(HOME)/.cargo/registry/src/*/regex-syntax-0.8.12/src/unicode_tables/script.rs))
UNICODE_SCRIPT_EXTENSION_SOURCE ?= $(firstword $(wildcard $(HOME)/.cargo/registry/src/*/regex-syntax-0.8.12/src/unicode_tables/script_extension.rs))

unicode-casefold-table:
	@test -n "$(UNICODE_CASEFOLD_SOURCE)" -a -f "$(UNICODE_CASEFOLD_SOURCE)" || (printf '%s\n' 'Set UNICODE_CASEFOLD_SOURCE to regex-syntax 0.8.12 unicode_tables/case_folding_simple.rs' >&2; exit 2)
	@test -n "$(UNICODE_PROPERTIES_SOURCE)" -a -f "$(UNICODE_PROPERTIES_SOURCE)" || (printf '%s\n' 'Set UNICODE_PROPERTIES_SOURCE to regex-syntax 0.8.12 unicode_tables/property_bool.rs' >&2; exit 2)
	@python3 scripts/generate_unicode_casefold.py "$(UNICODE_CASEFOLD_SOURCE)" "$(UNICODE_PROPERTIES_SOURCE)" src/gripgrep.goose

unicode-general-category-table:
	@test -n "$(UNICODE_GENERAL_CATEGORY_SOURCE)" -a -f "$(UNICODE_GENERAL_CATEGORY_SOURCE)" || (printf '%s\n' 'Set UNICODE_GENERAL_CATEGORY_SOURCE to regex-syntax 0.8.12 unicode_tables/general_category.rs' >&2; exit 2)
	@test -n "$(UNICODE_PROPERTY_VALUES_SOURCE)" -a -f "$(UNICODE_PROPERTY_VALUES_SOURCE)" || (printf '%s\n' 'Set UNICODE_PROPERTY_VALUES_SOURCE to regex-syntax 0.8.12 unicode_tables/property_values.rs' >&2; exit 2)
	@python3 scripts/generate_unicode_general_categories.py "$(UNICODE_GENERAL_CATEGORY_SOURCE)" "$(UNICODE_PROPERTY_VALUES_SOURCE)" src/gripgrep.goose

check-unicode-general-category-table:
	@python3 scripts/generate_unicode_general_categories.py "$(UNICODE_GENERAL_CATEGORY_SOURCE)" "$(UNICODE_PROPERTY_VALUES_SOURCE)" src/gripgrep.goose --check

unicode-binary-property-table:
	@test -n "$(UNICODE_PROPERTIES_SOURCE)" -a -f "$(UNICODE_PROPERTIES_SOURCE)" || (printf '%s\n' 'Set UNICODE_PROPERTIES_SOURCE to regex-syntax 0.8.12 unicode_tables/property_bool.rs' >&2; exit 2)
	@test -n "$(UNICODE_PROPERTY_NAMES_SOURCE)" -a -f "$(UNICODE_PROPERTY_NAMES_SOURCE)" || (printf '%s\n' 'Set UNICODE_PROPERTY_NAMES_SOURCE to regex-syntax 0.8.12 unicode_tables/property_names.rs' >&2; exit 2)
	@python3 scripts/generate_unicode_binary_properties.py "$(UNICODE_PROPERTIES_SOURCE)" "$(UNICODE_PROPERTY_NAMES_SOURCE)" src/gripgrep.goose

check-unicode-binary-property-table:
	@python3 scripts/generate_unicode_binary_properties.py "$(UNICODE_PROPERTIES_SOURCE)" "$(UNICODE_PROPERTY_NAMES_SOURCE)" src/gripgrep.goose --check

unicode-script-properties:
	@test -n "$(UNICODE_SCRIPT_SOURCE)" -a -f "$(UNICODE_SCRIPT_SOURCE)" || (printf '%s\n' 'Set UNICODE_SCRIPT_SOURCE to regex-syntax 0.8.12 unicode_tables/script.rs' >&2; exit 2)
	@test -n "$(UNICODE_SCRIPT_EXTENSION_SOURCE)" -a -f "$(UNICODE_SCRIPT_EXTENSION_SOURCE)" || (printf '%s\n' 'Set UNICODE_SCRIPT_EXTENSION_SOURCE to regex-syntax 0.8.12 unicode_tables/script_extension.rs' >&2; exit 2)
	@test -n "$(UNICODE_PROPERTY_VALUES_SOURCE)" -a -f "$(UNICODE_PROPERTY_VALUES_SOURCE)" || (printf '%s\n' 'Set UNICODE_PROPERTY_VALUES_SOURCE to regex-syntax 0.8.12 unicode_tables/property_values.rs' >&2; exit 2)
	@python3 scripts/generate_unicode_script_properties.py "$(UNICODE_SCRIPT_SOURCE)" "$(UNICODE_SCRIPT_EXTENSION_SOURCE)" "$(UNICODE_PROPERTY_VALUES_SOURCE)" src/gripgrep.goose

check-unicode-script-properties:
	@python3 scripts/generate_unicode_script_properties.py "$(UNICODE_SCRIPT_SOURCE)" "$(UNICODE_SCRIPT_EXTENSION_SOURCE)" "$(UNICODE_PROPERTY_VALUES_SOURCE)" src/gripgrep.goose --check

# Performance comparison
BENCH_BINARY ?=
BENCH_REPORT ?=
BENCH_SOURCE_COMMIT ?=
BENCH_BASELINE_REF ?= HEAD

benchmark:
	@GRIPGREP_BENCH_BINARY="$(BENCH_BINARY)" GRIPGREP_BENCH_REPORT="$(BENCH_REPORT)" GRIPGREP_BENCH_SOURCE_COMMIT="$(BENCH_SOURCE_COMMIT)" bash scripts/benchmark.sh

benchmark-compare: build
	@BENCH_CURRENT_BINARY="$(abspath $(UPSTREAM_TEST_BINARY))" BENCH_BASELINE_REF="$(BENCH_BASELINE_REF)" bash scripts/benchmark-compare.sh

clean:
	@bash scripts/gripgrep.sh clean

# Upstream conversion
plan-source-prune:
	@test -n "$(PLAN)" || (printf '%s\n' 'Usage: make plan-source-prune PLAN=/tmp/private-plan' >&2; exit 2)
	@bash scripts/prune-upstream.sh plan "$(PLAN)"

apply-source-prune:
	@test -n "$(PLAN)" || (printf '%s\n' 'Usage: make apply-source-prune PLAN=/tmp/private-plan' >&2; exit 2)
	@bash scripts/prune-upstream.sh apply "$(PLAN)"

clean-prune-scratch:
	@test -n "$(SCRATCH)" || (printf '%s\n' 'Usage: make clean-prune-scratch SCRATCH=/tmp/gripgrep-prune.task-id' >&2; exit 2)
	@bash scripts/prune-upstream.sh clean "$(SCRATCH)"

# Upstream test inventory
UPSTREAM_TEST_REF ?= 3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f
UPSTREAM_TEST_MATRIX ?= UPSTREAM_TEST_MATRIX.md
UPSTREAM_TEST_SCRATCH ?= /tmp/gripgrep-upstream-tests-3e85c6c1
UPSTREAM_TEST_BINARY ?= build/gg
UPSTREAM_TEST_BINARY_32 ?= build/gg-i686
UPSTREAM_TEST_ROLE ?= gg
UPSTREAM_TEST_CODEC_BIN ?= $(UPSTREAM_TEST_SCRATCH)/codec-bin

install-upstream-rust-toolchain:
	@python3 scripts/upstream_test_matrix.py install-toolchain --rust-version 1.96.0

upstream-test-matrix: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py create --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

refresh-upstream-test-matrix: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py refresh --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

check-upstream-test-matrix: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py check --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

upstream-test-codecs: check-upstream-test-matrix
	@bash scripts/upstream-test-codecs.sh "$(UPSTREAM_TEST_CODEC_BIN)"

test-codec-helper: upstream-test-codecs
	@bash scripts/test-codec-helper.sh "$(abspath $(UPSTREAM_TEST_CODEC_BIN))"

upstream-integration-test: build install-upstream-rust-toolchain upstream-test-codecs
	@bash scripts/run-upstream-integration.sh "$(abspath $(UPSTREAM_TEST_CODEC_BIN))" "$(UPSTREAM_TEST_REF)" "$(UPSTREAM_TEST_MATRIX)" "$(UPSTREAM_TEST_SCRATCH)" "$(UPSTREAM_TEST_BINARY)" "$(UPSTREAM_TEST_ROLE)"

upstream-pcre2-integration-test: build install-upstream-rust-toolchain upstream-test-codecs
	@bash scripts/run-upstream-pcre2-integration.sh "$(abspath $(UPSTREAM_TEST_CODEC_BIN))" "$(UPSTREAM_TEST_REF)" "$(UPSTREAM_TEST_MATRIX)" "$(UPSTREAM_TEST_SCRATCH)" "$(UPSTREAM_TEST_BINARY)" "$(UPSTREAM_TEST_ROLE)"

upstream-integration-32-test: build-32 install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py integration-32 --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)" --binary "$(UPSTREAM_TEST_BINARY_32)" --role "$(UPSTREAM_TEST_ROLE)"

upstream-pcre2-integration-32-test: build-32 install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py integration-pcre2-32 --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)" --binary "$(UPSTREAM_TEST_BINARY_32)" --role "$(UPSTREAM_TEST_ROLE)"

upstream-workspace-test: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py workspace-test --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

# Pinned upstream compatibility data generation
generate-upstream-default-types:
	@python3 scripts/generate_default_types.py --ref "$(UPSTREAM_TEST_REF)" --write

check-upstream-default-types:
	@python3 scripts/generate_default_types.py --ref "$(UPSTREAM_TEST_REF)" --check

generate-upstream-glob-cases:
	@python3 scripts/generate_upstream_glob_cases.py --input "$(UPSTREAM_TEST_SCRATCH)/source/crates/globset/src/glob.rs" --library-input "$(UPSTREAM_TEST_SCRATCH)/source/crates/globset/src/lib.rs" --output tests/data/upstream_globset_cases.json

upstream-glob-port-test: build
	@python3 scripts/test_upstream_glob_cases.py --binary "$(abspath $(UPSTREAM_TEST_BINARY))" --cases tests/data/upstream_globset_cases.json --report build/upstream_globset_results.json

record-upstream-glob-port-cases: upstream-glob-port-test
	@python3 scripts/upstream_test_matrix.py record-glob-port-cases --output "$(UPSTREAM_TEST_MATRIX)" --report build/upstream_globset_results.json

UPSTREAM_GLOB_INTERNAL_REPORT ?= build/upstream_glob_internal_results.log
record-glob-internal-tests:
	@GLOB_INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_GLOB_INTERNAL_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-glob-internal-test-results

record-glob-internal-test-results:
	@python3 scripts/upstream_test_matrix.py record-glob-internal-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_GLOB_INTERNAL_REPORT)"

UPSTREAM_IGNORE_INTERNAL_REPORT ?= build/upstream_ignore_internal_results.log
record-ignore-internal-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_IGNORE_INTERNAL_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-ignore-internal-test-results

record-ignore-internal-test-results:
	@python3 scripts/upstream_test_matrix.py record-ignore-internal-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_IGNORE_INTERNAL_REPORT)"

UPSTREAM_LINE_HELPER_INTERNAL_REPORT ?= build/upstream_line_helper_internal_results.log
record-line-helper-internal-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_LINE_HELPER_INTERNAL_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-line-helper-internal-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_LINE_HELPER_INTERNAL_REPORT)"

UPSTREAM_MATCHER_API_REPORT ?= build/upstream_matcher_api_results.log
record-matcher-api-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_MATCHER_API_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-matcher-api-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_MATCHER_API_REPORT)"

UPSTREAM_PCRE2_WRAPPER_REPORT ?= build/upstream_pcre2_wrapper_results.log
record-pcre2-wrapper-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_PCRE2_WRAPPER_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-pcre2-wrapper-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_PCRE2_WRAPPER_REPORT)"

UPSTREAM_SEARCHER_BINARY_REPORT ?= build/upstream_searcher_binary_results.log
record-searcher-binary-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_SEARCHER_BINARY_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-searcher-binary-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_SEARCHER_BINARY_REPORT)"

UPSTREAM_FILE_TYPE_API_REPORT ?= build/upstream_file_type_api_results.log
record-file-type-api-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_FILE_TYPE_API_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-file-type-api-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_FILE_TYPE_API_REPORT)"

UPSTREAM_ESCAPE_API_REPORT ?= build/upstream_escape_api_results.log
record-escape-api-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_ESCAPE_API_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-escape-api-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_ESCAPE_API_REPORT)"

UPSTREAM_PRINTER_PATH_REPORT ?= build/upstream_printer_path_results.log
record-printer-path-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_PRINTER_PATH_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-printer-path-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_PRINTER_PATH_REPORT)"

UPSTREAM_PRINTER_NUMBER_REPORT ?= build/upstream_printer_number_results.log
record-printer-number-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_PRINTER_NUMBER_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-printer-number-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_PRINTER_NUMBER_REPORT)"

UPSTREAM_PRINTER_API_REPORT ?= build/upstream_printer_api_results.log
record-printer-api-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_PRINTER_API_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-printer-api-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_PRINTER_API_REPORT)"

UPSTREAM_JSON_PRINTER_REPORT ?= build/upstream_json_printer_results.log
record-json-printer-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_JSON_PRINTER_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-json-printer-test-results

record-json-printer-test-results:
	@python3 scripts/upstream_test_matrix.py record-json-printer-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_JSON_PRINTER_REPORT)"

UPSTREAM_CLI_FLAG_REPORT ?= build/upstream_cli_flag_results.log
record-cli-flag-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_CLI_FLAG_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-cli-flag-test-results

record-cli-flag-test-results:
	@python3 scripts/upstream_test_matrix.py record-cli-flag-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_CLI_FLAG_REPORT)"

plan-clean-upstream-test-scratch:
	@python3 scripts/upstream_test_matrix.py plan-clean --scratch "$(UPSTREAM_TEST_SCRATCH)"

clean-upstream-test-scratch:
	@python3 scripts/upstream_test_matrix.py clean --scratch "$(UPSTREAM_TEST_SCRATCH)"
