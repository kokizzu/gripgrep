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
