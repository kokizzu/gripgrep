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

UPSTREAM_LINE_BUFFER_INTERNAL_REPORT ?= build/upstream_line_buffer_internal_results.log
record-line-buffer-internal-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_LINE_BUFFER_INTERNAL_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-line-buffer-internal-test-results

record-line-buffer-internal-test-results:
	@python3 scripts/upstream_test_matrix.py record-line-buffer-internal-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_LINE_BUFFER_INTERNAL_REPORT)"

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

UPSTREAM_SEARCHER_ERROR_REPORT ?= build/upstream_searcher_error_internal_results.log
record-searcher-error-internal-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_SEARCHER_ERROR_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-searcher-error-internal-test-results

record-searcher-error-internal-test-results:
	@python3 scripts/upstream_test_matrix.py record-searcher-error-internal-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_SEARCHER_ERROR_REPORT)"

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

UPSTREAM_REGEX_LITERAL_REPORT ?= build/upstream_regex_literal_results.log
record-regex-literal-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_REGEX_LITERAL_REPORT))" bash scripts/test-internals.sh
	@python3 scripts/upstream_test_matrix.py record-regex-literal-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_REGEX_LITERAL_REPORT)"

UPSTREAM_REGEX_MATCHER_REPORT ?= build/upstream_regex_matcher_results.log
record-regex-matcher-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_REGEX_MATCHER_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-regex-matcher-test-results

record-regex-matcher-test-results:
	@python3 scripts/upstream_test_matrix.py record-regex-matcher-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_REGEX_MATCHER_REPORT)"

UPSTREAM_REGEX_BAN_REPORT ?= build/upstream_regex_ban_results.log
record-regex-ban-tests:
	@INTERNAL_TEST_REPORT="$(abspath $(UPSTREAM_REGEX_BAN_REPORT))" bash scripts/test-internals.sh
	@$(MAKE) --no-print-directory record-regex-ban-test-results

record-regex-ban-test-results:
	@python3 scripts/upstream_test_matrix.py record-regex-ban-tests --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --report "$(UPSTREAM_REGEX_BAN_REPORT)"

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
