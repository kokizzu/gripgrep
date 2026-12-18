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
