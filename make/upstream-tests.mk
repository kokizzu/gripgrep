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

upstream-test-codecs: check-upstream-test-matrix test-lz4-frame
	@bash scripts/upstream-test-codecs.sh "$(UPSTREAM_TEST_CODEC_BIN)"

test-codec-helper: upstream-test-codecs test-brotli-decoder
	@bash scripts/test-codec-helper.sh "$(abspath $(UPSTREAM_TEST_CODEC_BIN))"

test-lz4-frame:
	@bash scripts/test-lz4-frame.sh

test-brotli-decoder:
	@bash scripts/test-brotli-decoder.sh

import-brotli-test-data:
	@test -n "$(BROTLI_REFERENCE_ROOT)" || (printf '%s\n' 'Set BROTLI_REFERENCE_ROOT to the reviewed Burli source checkout.' >&2; exit 2)
	@PYTHONDONTWRITEBYTECODE=1 python3 scripts/import_brotli_dictionary.py --reference-root "$(BROTLI_REFERENCE_ROOT)" --output-dir tests/support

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

plan-clean-upstream-test-scratch:
	@python3 scripts/upstream_test_matrix.py plan-clean --scratch "$(UPSTREAM_TEST_SCRATCH)"

clean-upstream-test-scratch:
	@python3 scripts/upstream_test_matrix.py clean --scratch "$(UPSTREAM_TEST_SCRATCH)"
