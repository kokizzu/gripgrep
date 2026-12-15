# Upstream ripgrep test-port matrix

Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`

Default upstream tests: 387 CLI integration source cases (386 built on this Linux host) + 1006 compiled non-integration cases = 1393 source/listed cases.
Optional PCRE2 variants: 387 additional integration executions. Every variant is listed; Goose has no PCRE2 backend, so these remain an explicit compatibility difference until implemented.
Rust unit and doc tests are listed individually because they target ripgrep's internal Rust APIs. Map each to a Goose CLI behavior test where applicable; mark only truly implementation-specific cases `internal-only` with a reason.
Statuses: `pending`, `ported`, `expected-difference`, or `internal-only`. Every source case remains listed.


## Rust unit/doc coverage map

Every Cargo-enumerated Rust unit/doc ID below has a deterministic coverage key. Keys point to black-box CLI cases where the behavior is public; `internal-only` keys explain Rust-only APIs or implementation assertions that do not exist in the Goose CLI.
The `Coverage: <key>` note on every Rust unit/doc row is checked by `make check-upstream-test-matrix`.

| Coverage key | Goose CLI cases or internal-only reason |
| --- | --- |
| `cli-options` | Goose CLI behavior: option parsing, precedence, config, and help-visible options; see tests/feature.rs::* and tests/regression.rs::*flag* rows. |
| `compressed-input` | Goose CLI behavior: archive/decompression selection; see tests/misc.rs::compressed_* rows. |
| `diagnostics` | Goose CLI behavior: option and search error messages/exit status; see tests/feature.rs::*invalid* and tests/regression.rs::*error* rows. |
| `file-types` | Goose CLI behavior: file-type selection and type defaults; see tests/misc.rs::*type* and tests/feature.rs::*type* rows. |
| `glob-filtering` | Goose CLI behavior: -g include/exclude, glob case, and path matching; see tests/misc.rs::glob*, tests/feature.rs::*glob*, and tests/regression.rs::*glob* rows. |
| `glob-internals` | Internal-only: Rust GlobSet literal-prefix and prefilter APIs are not exposed by the Goose CLI. Their public result semantics map to glob-filtering cases. |
| `hyperlink-output` | Goose CLI behavior: OSC 8 hyperlink formatting. The upstream CLI suite has no standalone case; add focused Goose-only regression coverage for this user-visible behavior. |
| `ignore-cache` | Internal-only: Rust incremental matcher reuse and cache identity are implementation details. User-visible ignore results map to ignore-walking cases. |
| `ignore-walking` | Goose CLI behavior: hidden files, ignore files, repository boundaries, and directory traversal; see tests/misc.rs::ignore_*, tests/feature.rs::*ignore*, and tests/regression.rs::*gitignore* rows. |
| `json-output` | Goose CLI behavior: JSON event schema and escaping; see every tests/json.rs::* row. |
| `line-search` | Goose CLI behavior: line boundaries, stdin, context, and multiline scanning; see tests/input.rs::*, tests/multiline.rs::*, and tests/max_bytes.rs::* rows. |
| `matcher-api` | Internal-only: ripgrep's Rust Matcher trait is not part of the Goose command interface. Its matching semantics map to regex-matching cases. |
| `path-helpers` | Goose CLI behavior: Rust path helper assertions map to path display and relative-path behavior in tests/feature.rs::f275_pathsep and tests/regression.rs::*path* rows. |
| `pcre2-wrapper` | Internal-only: Rust PCRE2 FFI and wrapper lifecycle do not exist in Goose. Public PCRE2 compatibility is exhaustively enumerated in the 387 Optional PCRE2 integration rows. |
| `preprocessor` | Goose CLI behavior: --pre child-process input; see tests/misc.rs::*pre* and tests/regression.rs::*pre* rows. |
| `printer-output` | Goose CLI behavior: line, context, filename, color, trim, and printer summaries; see tests/binary.rs::*, tests/feature.rs::*, and tests/misc.rs::* output rows. |
| `regex-matching` | Goose CLI behavior: regular-expression matching, captures, Unicode, and multiline patterns; see tests/misc.rs::literal/case_insensitive, tests/multiline.rs::*, and tests/regression.rs::*regex* or *look* rows. |
| `replacement` | Goose CLI behavior: capture interpolation and replacement; see tests/feature.rs::f129_replace, tests/json.rs::replacement, and tests/regression.rs::*replace* rows. |
| `statistics` | Goose CLI behavior: human-readable counters and search summaries; see tests/feature.rs::*stats* and tests/misc.rs::*stats* rows. |
| `test-helper` | Internal-only: test fixture and assertion helpers are Rust test infrastructure, not product behavior. Their observable scenarios are represented by the CLI integration rows. |

| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |
| --- | --- | --- | --- | --- | --- |
| `tests/binary.rs::after_match1_explicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::after_match1_explicit_count` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::after_match1_explicit_text` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::after_match1_implicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::after_match1_implicit_binary` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::after_match1_implicit_count` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::after_match1_implicit_count_binary` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::after_match1_implicit_path` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::after_match1_implicit_quiet` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::after_match1_implicit_text` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::after_match1_stdin` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::after_match2_implicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::after_match2_implicit_text` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::before_match1_explicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::before_match1_implicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::before_match1_implicit_binary` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::before_match1_implicit_text` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::before_match2_explicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::before_match2_implicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::before_match2_implicit_text` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::matching_files_inconsistent_with_count` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::mmap_after_nul_match` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::mmap_binary_flag` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::mmap_match_count` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::mmap_match_explicit` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::mmap_match_implicit` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::mmap_match_multiple` | CLI integration | ported | pass | pass |  |
| `tests/binary.rs::mmap_match_near_nul` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/binary.rs::mmap_text_flag` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::color_background_cleanup` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::context_sep` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::context_sep_default` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::context_sep_empty` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1078_max_columns_preview1` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1078_max_columns_preview2` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f109_case_sensitive_part1` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f109_case_sensitive_part2` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f109_max_depth` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1138_no_ignore_dot` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1155_auto_hybrid_regex` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f1207_auto_encoding` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1207_ignore_encoding` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f129_context` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f129_matches` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f129_replace` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1404_nothing_searched_ignored` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1404_nothing_searched_warning` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1414_no_require_git` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1420_no_ignore_exclude` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1466_no_ignore_files` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f159_max_count` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f159_max_count_zero` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f1842_field_context_separator` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1842_field_match_separator` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f196_persistent_config` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1_eucjp` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1_replacement_encoding` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f1_sjis` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1_unknown_encoding` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f1_utf16_auto` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f1_utf16_explicit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f20_no_filename` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f2288_context_partial_override` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f2288_context_partial_override_rev` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f2361_sort_nested_files` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f243_column_line` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f263_sort_files` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f263_sort_files_reverse` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f275_pathsep` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f3317_ripgrep_threads_cli_overrides_env` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f3317_ripgrep_threads_env` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f3317_ripgrep_threads_env_invalid` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f34_only_matching` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f34_only_matching_line_column` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f362_dfa_size_limit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f362_exceeds_regex_size_limit` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f362_u64_to_narrow_usize_overflow` | CLI integration | pending | pass | fail | probe blocked because --dfa-size-limit is unsupported; see /home/kyz/.local/state/codex/gripgrep/upstream-integration-32-gg-gg-i686.log |
| `tests/feature.rs::f411_parallel_quiet_search_stats` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f411_parallel_search_stats` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f411_single_threaded_quiet_search_stats` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f411_single_threaded_search_stats` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f416_crlf` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f416_crlf_multiline` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f416_crlf_only_matching` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f419_zero_as_shortcut_for_null` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f45_precedence_internal` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f45_precedence_with_others` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f45_relative_cwd` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f68_no_ignore_vcs` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f7` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f70_smart_case` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f740_passthru` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f7_stdin` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f89_count` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f89_files` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f89_files_with_matches` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f89_files_without_match` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f89_match` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim_match` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim_max_columns_matches` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim_max_columns_multi_only_matching` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim_max_columns_multi_per_match` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim_max_columns_multi_standard` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim_max_columns_normal` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f917_trim_multi_standard` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::f948_exit_code_error` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f948_exit_code_match` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f948_exit_code_no_match` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::f993_null_data` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::no_context_sep` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::no_context_sep_overridden` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::no_context_sep_overrides` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/feature.rs::no_unicode` | CLI integration | ported | pass | pass |  |
| `tests/feature.rs::stop_on_nonmatch` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/input.rs::arg_stdin_consumed_by_file` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::arg_stdin_consumed_by_in` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::arg_stdin_consumed_by_in0` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::arg_stdin_consumed_by_search` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/input.rs::in0_contains_non_existing_file` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in0_non_existing_file` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in0_stdin_consumed_by_file` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in0_stdin_consumed_by_in` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in0_stdin_consumed_by_in0` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in0_stdin_consumed_by_search` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in0_terminated` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/input.rs::in0_unterminated` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/input.rs::in_contains_non_existing_file` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_contains_stdin_in0_in` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_contains_stdin_in_in0` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_empty` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_non_existing_file` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_stdin_consumed_by_file` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_stdin_consumed_by_in` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_stdin_consumed_by_in0` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_stdin_consumed_by_search` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::in_terminated` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/input.rs::in_unterminated` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/input.rs::in_with_nul_byte` | CLI integration | ported | pass | pass |  |
| `tests/input.rs::input_order` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/input.rs::positional_args` | CLI integration | ported | pass | pass |  |
| `tests/json.rs::basic` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::crlf` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::multiline_empty_matches` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::multiline_line_terminators` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::multiline_match_groups` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::notutf8` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::notutf8_file` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::quiet_stats` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::r1095_crlf_empty_match` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::r1095_missing_crlf` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::r1412_look_behind_match_missing` | CLI integration | ported | pass | pass |  |
| `tests/json.rs::r1983_multiline_adjacent_matches` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::r3364_multiline_adjacent_matches` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/json.rs::replacement` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/max_bytes.rs::max_bytes_binary_quick` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/max_bytes.rs::max_bytes_full` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/max_bytes.rs::max_bytes_limit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/max_bytes.rs::max_bytes_stdin` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::after_context` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::after_context_line_numbers` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::before_context` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::before_context_line_numbers` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::binary_convert` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::binary_convert_mmap` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::binary_quit` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::binary_quit_mmap` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::binary_search_mmap` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::binary_search_no_mmap` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::byte_offset_only_matching` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::case_insensitive` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::columns` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_brotli` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::compressed_bzip2` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_failing_gzip` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::compressed_gzip` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_gzip_by_magic` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_lz4` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::compressed_lzma` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_magic_plain_passthru` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_magic_requires_search_zip` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::compressed_uncompress` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_xz` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::compressed_zstd` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::context` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::context_line_numbers` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::count` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::count_matches` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::count_matches_inverted` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::count_matches_via_only` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::dir` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::file_type_add` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::file_type_add_compose` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::file_type_clear` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::file_types` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::file_types_all` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::file_types_negate` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::file_types_negate_all` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::files` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::files_with_matches` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::files_without_match` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::glob` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::glob_always_case_insensitive` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::glob_case_insensitive` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::glob_case_sensitive` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::glob_negate` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::glob_not` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::glob_not_long` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::glob_not_negated` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::ignore_generic` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::ignore_git` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::ignore_git_multi_root_order` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::ignore_git_parent` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::ignore_git_parent_stop` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::ignore_git_parent_stop_file` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::ignore_hidden` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::ignore_rgignore_multi_root_order` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::ignore_ripgrep` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::ignore_ripgrep_parent_no_stop` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::include_zero` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::include_zero_override` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::inverted` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::inverted_line_numbers` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::line` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::line_numbers` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::literal` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::max_filesize_parse_error_length` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::max_filesize_parse_error_suffix` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::max_filesize_parse_k_suffix` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::max_filesize_parse_m_suffix` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::max_filesize_parse_no_suffix` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::max_filesize_suffix_overflow` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::no_ignore` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::no_ignore_hidden` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::no_parent_ignore_git` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::preprocessing` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::preprocessing_glob` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::quiet` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::replace` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::replace_groups` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::replace_named_groups` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::replace_with_only_matching` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::single_file` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::sort_accessed` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::sort_files` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::sortr_accessed` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::symlink_follow` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::symlink_nofollow` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::type_list` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::unrestricted1` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::unrestricted2` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::unrestricted3` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::vimgrep` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::vimgrep_no_line` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::vimgrep_no_line_no_column` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::with_filename` | CLI integration | ported | pass | pass |  |
| `tests/misc.rs::with_heading` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::with_heading_default` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::word` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/misc.rs::word_period` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/multiline.rs::context` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/multiline.rs::dot_all` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/multiline.rs::dot_no_newline` | CLI integration | ported | pass | pass |  |
| `tests/multiline.rs::only_matching` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/multiline.rs::overlap1` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/multiline.rs::overlap2` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/multiline.rs::stdin` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/multiline.rs::vimgrep` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::f1757` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r105_part1` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r105_part2` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1064` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1098` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1130` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1159_exit_status` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1159_invalid_flag` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1163` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1164` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1173` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1174` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1176_line_regex` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1176_literal_file` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1203_reverse_suffix_literal` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1223_no_dir_check_for_default_path` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1259_drop_last_byte_nonl` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r127` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r128` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r131` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1311_multi_line_term_replace` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1319` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1334_crazy_literals` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1334_invert_empty_patterns` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r137` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1380` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1389_bad_symlinks_no_biscuit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1401_look_ahead_only_matching_1` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1401_look_ahead_only_matching_2` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1412_look_behind_no_replacement` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1446_respect_excludes_in_worktree` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1537` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1559` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r156` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1573` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r16` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1638` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1739_replacement_lineterm_match` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1764_glob_matches_cwd` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1765` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1838_nul_error_with_binary_detection` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r184` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r1866` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1868_context_passthru_override` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1878` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r1891` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r199` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r206` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r2094` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2095` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r210` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r2198` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2208` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2236` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r228` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r229` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r2480` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r25` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r251` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2552_broken_symlink_root_follow` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r2552_ignored_broken_symlink_follow` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r256` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r256_j1` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2574` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2658_null_data_line_regexp` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r270` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r2711` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2770_gitignore_error` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r279` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2832_null_data_fast_path` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2944_incorrect_bytes_searched` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r2990_trip_over_trailing_dot` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r30` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r3067_gitignore_error` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r3108_files_without_match_quiet_exit` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3127_gitignore_allow_unclosed_class` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3127_glob_flag_not_allow_unclosed_class` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r3139_multiline_lookahead_files_with_matches` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r3173_hidden_whitelist_only_dot` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3179_global_gitignore_cwd` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r3180_look_around_panic` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3275_git_global_config_env` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3382_truncated_zstd` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3503` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r3527` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3591_excludes_file_inner_tilde` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r3593` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r391` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r405` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r428_color_context_path` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r428_unrecognized_style` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r451_only_matching` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r451_only_matching_as_in_issue` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r483_matching_no_stdout` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r483_non_matching_exit_code` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r49` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r493` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r50` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r506_word_not_parenthesized` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r553_flag` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r553_switch` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r568_leading_hyphen_option_args` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r599` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r64` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r65` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r67` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r693_context_in_contextless_mode` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r807` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r829_2731` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r829_2747` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r829_2778` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r829_2836` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r829_2933` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r829_original` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `tests/regression.rs::r87` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r90` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r900` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r93` | CLI integration | ported | pass | pass |  |
| `tests/regression.rs::r99` | CLI integration | pending | pass | fail | See /home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_brace1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_brace2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_brace3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_empty1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_empty2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_many` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_negated_empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_negated_unclosed` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::allow_unclosed_class_single` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::any1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::any2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::basename_class` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::basename_class_miss` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::basename_empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::basename_negated_class` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::basename_parent_component` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::basename_trailing_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::class_excludes_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::class_excludes_separator_range` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::class_includes_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::class_literal_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::class_separator_range` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls11` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls12` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls13` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls14` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls15` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls16` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls17` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls18` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls19` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls20` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls21` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::cls9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_alt1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_alt2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_alt3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_alt4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_range1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_range2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_unclosed1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_unclosed2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_unclosed3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::err_unclosed4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_baselit1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_baselit2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_baselit3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_baselit4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_basetoks1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_basetoks2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_basetoks3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_basetoks4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_basetoks5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_basetoks6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_basetoks7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_ext1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_ext2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_ext3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_ext4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_ext5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_ext6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_ext7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_lit8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_prefix1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_prefix2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_prefix3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_prefix4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_req_ext9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_suffix1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_suffix2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_suffix3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_suffix4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_suffix5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_suffix6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::extract_suffix7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::literal1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::literal2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::match9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt11` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt12` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt13` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt14` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt15` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt16` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt17` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt18` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt19` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchalt9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchbackslash1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchbackslash2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchbackslash3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchbackslash4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchbackslash5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchbackslash6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchbackslash7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchcasei1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchcasei2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchcasei3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchcasei4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchescape` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot11` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot12` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot13` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot14` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot15` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot16` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot17` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot18` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot19` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot20` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot21` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot22` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot23` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot24` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot25` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot26` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot27` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot28` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot29` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot30` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchnot9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchpat1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchpat2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchpat3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchpat4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchpat5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchpat6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchpat7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange11` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange12` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrange9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec11` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec12` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec13` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec14` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec15` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec16` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec17` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec18` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec19` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec20` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec21` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec22` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec23` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec24` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec25` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec26` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec31` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec32` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec33` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec34` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchrec9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchslash1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchslash2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchslash3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchslash4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::matchslash5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::nested_alternates_depth_limit` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_dash1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_dash2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_dash3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_dash4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_file1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_file2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_file3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_file4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_file5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match11` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match12` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_match9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_mix1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_mix2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_mix3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_mix4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_mix5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_multi1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_multi2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_multi3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_neg1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_neg2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_neg3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_neg4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_nomatch1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_nomatch2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_nomatch3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::posix_nomatch4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re10` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re11` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re12` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re13` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re14` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re15` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re16` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re17` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re18` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re19` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re20` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re21` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re22` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re23` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re24` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re25` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re26` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re27` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re28` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re29` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re30` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re31` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re32` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re33` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re34` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re35` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re36` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re37` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re6` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re7` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re8` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re9` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re_casei` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re_empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re_slash1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::re_slash2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::rseq1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::rseq2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::rseq3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::rseq4` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::rseq5` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::seq1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::seq2` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::glob::tests::seq3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::ext1` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::ext2` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::ext3` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::ext4` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::ext5` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::name1` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::name2` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::name3` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::name4` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::normal1` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::normal2` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::normal3` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::pathutil::tests::normal4` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::basename_literal_length_filter` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::basename_regex_parent_component` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::basename_regex_with_path_rules` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::debug` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::debug_impl_is_concise` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::default_set_is_empty_works` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::empty_set_works` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::escape` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::literal_length_filter` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::matches_all_basename_literals` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::matches_all_extensions` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::matches_all_literals` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::matches_all_prefix` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::matches_all_regex` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::matches_all_required_extensions` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::matches_all_suffix` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::set_does_not_remember` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [globset-bc54bc9929a02454]::tests::set_works` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::decompress::tests::empty_matcher_without_defaults_matches_nothing` | Rust unit/doc | pending | pass | not-applicable | Coverage: compressed-input |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::decompress::tests::ignores_unassociated_extensions` | Rust unit/doc | pending | pass | not-applicable | Coverage: compressed-input |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::decompress::tests::last_matching_command_takes_precedence` | Rust unit/doc | pending | pass | not-applicable | Coverage: compressed-input |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::decompress::tests::matches_associated_extensions` | Rust unit/doc | pending | pass | not-applicable | Coverage: compressed-input |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::decompress::tests::matching_uses_full_extension_not_substring` | Rust unit/doc | pending | pass | not-applicable | Coverage: compressed-input |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::backslash` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::carriage` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::invalid_utf8` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::nl` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::nothing_hex0` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::nothing_hex1` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::nothing_hex2` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::nothing_simple` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::nul` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::tab` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::hostname::tests::print_hostname` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::invalid_empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::invalid_non_digit` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::invalid_overflow` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::invalid_suffix` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::suffix_g` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::suffix_k` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::suffix_m` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::human::tests::suffix_none` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::pattern::tests::bytes` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_cli-e0f186df6af815e0]::pattern::tests::os` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref1` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref10` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref11` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref12` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref13` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref2` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref3` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref4` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref5` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref6` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref7` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref8` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::find_cap_ref9` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp1` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp10` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp11` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp12` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp13` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp14` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp2` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp3` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp4` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp5` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp6` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp7` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp8` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `unittests src/lib.rs [grep_matcher-9ddc4e8af3923851]::interpolate::tests::interp9` | Rust unit/doc | pending | pass | not-applicable | Coverage: replacement |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::captures` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::captures_iter` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::find` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::find_iter` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::no_captures` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::replace` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::replace_with_captures` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::shortest_match` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::try_captures_iter` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `tests/tests.rs [integration-6631710a10ed4251]::test_matcher::try_find_iter` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: matcher-api |
| `unittests src/lib.rs [grep_pcre2-52f8db70ffced31f]::matcher::tests::candidate_lines` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: pcre2-wrapper |
| `unittests src/lib.rs [grep_pcre2-52f8db70ffced31f]::matcher::tests::case_smart` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: pcre2-wrapper |
| `unittests src/lib.rs [grep_pcre2-52f8db70ffced31f]::matcher::tests::line_terminator_crlf` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: pcre2-wrapper |
| `unittests src/lib.rs [grep_pcre2-52f8db70ffced31f]::matcher::tests::word` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: pcre2-wrapper |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::alias_names_are_reasonable` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::aliases_are_sorted` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::aliases_are_valid_formats` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::build_empty_format` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::build_format` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::encode_c1` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::encode_invalid_utf8` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::handle_alias` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::parse_format` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::parse_invalid` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::hyperlink::tests::parse_valid` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::json::tests::always_begin_end_no_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: json-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::json::tests::binary_detection` | Rust unit/doc | pending | pass | not-applicable | Coverage: json-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::json::tests::max_matches` | Rust unit/doc | pending | pass | not-applicable | Coverage: json-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::json::tests::max_matches_after_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: json-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::json::tests::missing_crlf` | Rust unit/doc | pending | pass | not-applicable | Coverage: json-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::json::tests::no_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: json-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::jsont::tests::base64_basic` | Rust unit/doc | pending | pass | not-applicable | Coverage: json-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::byte_offset` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::byte_offset_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::column_number` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::column_number_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::context_break` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::context_break_multiple_heading` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::context_break_multiple_no_heading` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::heading` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::heading_multiple` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::invert` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::invert_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::invert_context_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::invert_context_only_matching` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::invert_context_only_matching_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::invert_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::line_number` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::line_number_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns_multi_line_preview` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns_preview` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns_with_count` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns_with_count_preview_no_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns_with_count_preview_one_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_columns_with_count_preview_two_matches` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_matches` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_matches_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_matches_context_invert` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_matches_multi_line1` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_matches_multi_line2` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_matches_multi_line3` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::max_matches_multi_line4` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::no_heading` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::no_heading_multiple` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_max_columns` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_max_columns_multi_line1` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_max_columns_multi_line2` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_max_columns_preview` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_max_columns_preview_multi_line1` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_max_columns_preview_multi_line2` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_multi_line1` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::only_matching_multi_line2` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::path` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::path_terminator` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::per_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::per_match_multi_line1` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::per_match_multi_line1_only_first_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::per_match_multi_line2` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::per_match_multi_line2_only_first_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::per_match_multi_line3` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::per_match_multi_line3_only_first_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::regression_after_context_with_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::regression_crlf_preserve` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::regression_search_empty_with_crlf` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_max_columns` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_max_columns_preview1` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_max_columns_preview2` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_multi_line_combine_lines` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_multi_line_diff_line_term` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_only_matching` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_passthru` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::replacement_per_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::reports_binary` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::reports_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::reports_stats` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::reports_stats_multiple` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::separator_field` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::separator_path` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::trim_ascii` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::trim_ascii_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::standard::tests::trim_ascii_with_line_term` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_matches` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_max_matches` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_no_path` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_no_path_even_with_path` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_path` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_path_field_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_path_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_path_terminator` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_path_with_zero` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::count_path_without_zero` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::path_with_match_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::path_with_match_found` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::path_with_match_not_found` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::path_without_match_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::path_without_match_found` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::path_without_match_not_found` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::quiet` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::summary::tests::quiet_with_stats` | Rust unit/doc | pending | pass | not-applicable | Coverage: statistics |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::util::tests::custom_decimal_format` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_printer-022e0d01467e35ce]::util::tests::escape_path` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::ast::tests::various` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::ban::tests::various` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::alternation` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::anything` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::case_insensitive_alternation` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::class` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::concat` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::crazy_repeats` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::heuristics` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::impossible` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::literal` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::look` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::optimize` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::repetition` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::literal::tests::various` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::matcher::tests::candidate_lines` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::matcher::tests::case_smart` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::matcher::tests::line_terminator` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::matcher::tests::line_terminator_crlf` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::matcher::tests::line_terminator_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::matcher::tests::line_terminator_nul` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::matcher::tests::word` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::non_matching::tests::anchor` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::non_matching::tests::dot` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::non_matching::tests::literal` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::strip::tests::various` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_basics1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_basics2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_basics3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_basics4` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_convert1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_convert2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_convert3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_convert4` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_none` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_quit1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_quit2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_quit3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_quit4` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_binary_quit5` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_limited_capacity1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_limited_capacity2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_limited_capacity3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_small_capacity` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::buffer_zero_capacity` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::line_buffer::tests::replace` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_count` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_iter` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_iter_empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_locate` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_locate_weird` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_step_advance_to` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_step_advance_to_matches_new` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::line_step_advance_to_past_end` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::preceding_lines_doc` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::preceding_lines_empty1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::preceding_lines_empty2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::preceding_lines_sherlock` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::lines::tests::preceding_lines_short` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::basic1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::basic2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::basic3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::basic4` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::big1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::big_error_multi_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::big_error_one_line` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::binary1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::binary2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::binary3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::binary4` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_code1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_code2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_code3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock4` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock5` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock6` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock_invert1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::context_sherlock_invert2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::empty_line1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::empty_line2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::empty_line3` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::empty_line4` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::empty_line5` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::empty_line6` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::invert1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::line_number1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::line_number_invert1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::multi_line_overlap1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::multi_line_overlap2` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::passthru_sherlock1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::passthru_sherlock_invert1` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::regression_2260` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::regression_3593_invert_max_count_after_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::regression_3593_invert_max_count_after_context_chunks` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::glue::tests::scratch` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::tests::config_error_heap_limit` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::tests::config_error_line_terminator` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::searcher::tests::uft8_bom_sniffing` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::testutil::tests::empty_line1` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: test-helper |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::testutil::tests::empty_line2` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: test-helper |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::testutil::tests::empty_line3` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: test-helper |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::testutil::tests::empty_line4` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: test-helper |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::testutil::tests::empty_line5` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: test-helper |
| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::testutil::tests::empty_line6` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: test-helper |
| `unittests src/lib.rs [ignore-870a608db37e3249]::default_types::tests::default_types_aliases_are_sorted` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::default_types::tests::default_types_are_sorted` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::absolute_parent` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::absolute_parent_anchored` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::absolute_parent_matchers_are_cached_across_roots` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::absolute_parent_repository_without_rules` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::absolute_parent_rules_through_empty_directories` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::custom_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::custom_ignore_over_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::custom_ignore_precedence` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::errored` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::errored_both` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::errored_partial` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::errored_partial_and_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::exclude_lowest` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::explicit_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::git_exclude` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::git_info_exclude_in_linked_worktree` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::gitignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::gitignore_allowed_no_git` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::gitignore_no_git` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::gitignore_with_jj` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::ignore_over_gitignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::multi_root_custom_ignore_order_independent` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::multi_root_gitignore_order_independent` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::not_present_empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::dir::tests::stops_at_git_dir` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::case_insensitive` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::cs1` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::cs2` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::cs3` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::cs4` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::empty_builder_preserves_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::expand_tilde_leading` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::expand_tilde_not_leading` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig1` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig10` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig11` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig12` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig13` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig14` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig15` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig16` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig17` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig18` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig19` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig2` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig20` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig21` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig22` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig23` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig24` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig25` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig26` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig27` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig28` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig29` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig3` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig30` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig31` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig32` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig33` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig34` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig35` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig36` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig37` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig38` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig39` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig4` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig40` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig41` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig42` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig43` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig44` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig5` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig6` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig7` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig8` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig9` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig_bare_negation_after_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig_bare_negation_cancels_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig_bare_negation_only` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ig_ignore_after_bare_negation` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot1` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot10` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot11` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot12` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot13` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot14` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot15` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot16` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot17` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot18` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot19` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot2` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot3` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot4` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot5` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot6` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot7` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot8` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::ignot9` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::invalid_utf8_preserves_later_patterns` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::parse_excludes_file1` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::parse_excludes_file2` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::parse_excludes_file3` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::parse_excludes_file4` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::parse_excludes_file5` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::parse_excludes_file6` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::regression_106` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::root_directory` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::test_issue_2745` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::trailing_escaped_space` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::trailing_spaces_after_escaped_space` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::trailing_unescaped_spaces` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::anchored_child_rule_uses_child_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::cached_allowed_parent_matches_children` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::cached_ignored_parent_matches_children` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::cached_parent_matcher_is_used_for_directory` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::compiled_matchers_are_reused` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-cache |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::compiled_multi_child_matchers_are_not_reused` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-cache |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::compiled_multi_matchers_are_reused` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-cache |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::depth_limits` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::depth_limits_apply_to_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::descendants_of_hidden_directories_are_ignored` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::directly_ignored_directory_is_not_descended` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::dot_dash_root_is_not_stdin` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::empty_directories_preserve_repository_boundaries` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::file_types_are_applied` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::gitignore_whitelist_overrides_hidden_filter` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::glob_overrides_apply_to_ancestors` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::glob_overrides_are_applied` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::hidden_directories_outside_depth_limits` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::hidden_files_and_directories` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::ignored_ancestor_wins` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::leading_dot_slash_impacts_matching` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::max_filesize` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::max_filesize_does_not_stat_ignored_file` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::max_filesize_respects_follow_links` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::multiple_roots_keep_their_own_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::nested_parent_gitignores` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::parent_ignore_and_custom_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::parent_loading_can_be_disabled` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::partial_errors_keep_valid_rules` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::paths_are_relative_to_the_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::respects_git_repository_boundaries` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::stdin_is_inert_with_depth_limits` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::symlink_path_stays_under_lexical_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::incremental::tests::whitelisted_hidden_directory_allows_descendants` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::absolute_path` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::allow_directories` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::case_insensitive` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::default_case_sensitive` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::gitignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::only_ignores` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::precedence` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::root_directory` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::overrides::tests::simple` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::pathutil::tests::file_name_basic` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [ignore-870a608db37e3249]::pathutil::tests::file_name_dot_components` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [ignore-870a608db37e3249]::pathutil::tests::file_name_trailing_dot` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [ignore-870a608db37e3249]::pathutil::tests::hidden_trailing_dot` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [ignore-870a608db37e3249]::pathutil::tests::strip_prefix_component_boundary` | Rust unit/doc | pending | pass | not-applicable | Coverage: path-helpers |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match1` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match10` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match11` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match2` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match3` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match4` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match5` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match6` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match7` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match8` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::match9` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot1` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot2` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot3` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot4` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot5` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot6` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot7` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::matchnot8` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::test_invalid_defs` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::broken_symlink_follow_links_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::broken_symlink_root_follow_links_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::custom_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::custom_ignore_exclusive_use` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::empty` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::explicit_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::explicit_ignore_exclusive_use` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::filter` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::first_path_not_symlink` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::from_iter` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::gitignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::gitignore_parent` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::hidden_broken_symlink_follow_links_no_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::hidden_broken_symlink_not_hidden_follow_links_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::hidden_with_trailing_dot` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::ignored_broken_symlink_follow_links_no_error` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::max_depth` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::max_depth_does_not_load_unreachable_ignore_files` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::max_filesize` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::max_filesize_respects_filter_entry` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::min_depth` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::no_ignores` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::no_read_permissions` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::panic_in_parallel` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::panic_in_parallel_builder` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::regular_file_excludes_pipes` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::same_file_system` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::symlink_loop` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::symlink_loop_above_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::symlink_loop_above_root_no_ignores` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::symlink_outside_root_is_followed` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests src/lib.rs [ignore-870a608db37e3249]::walk::tests::symlinks` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `tests/gitignore_matched_path_or_any_parents_tests.rs [gitignore_matched_path_or_any_parents_tests-69ff4afef4c0ab83]::test_dirs_in_deep` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `tests/gitignore_matched_path_or_any_parents_tests.rs [gitignore_matched_path_or_any_parents_tests-69ff4afef4c0ab83]::test_dirs_in_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `tests/gitignore_matched_path_or_any_parents_tests.rs [gitignore_matched_path_or_any_parents_tests-69ff4afef4c0ab83]::test_files_in_deep` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `tests/gitignore_matched_path_or_any_parents_tests.rs [gitignore_matched_path_or_any_parents_tests-69ff4afef4c0ab83]::test_files_in_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `tests/gitignore_matched_path_or_any_parents_tests.rs [gitignore_matched_path_or_any_parents_tests-69ff4afef4c0ab83]::test_path_should_be_under_root` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `tests/gitignore_skip_bom.rs [gitignore_skip_bom-76c43f072d7a5989]::gitignore_skip_bom` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::config::tests::basic` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::config::tests::error` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_after_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_auto_hybrid_regex` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_before_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_binary` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_block_buffered` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_byte_offset` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_case_sensitive` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_color` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_colors` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_column` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_context` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_context_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_count` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_count_matches` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_crlf` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_debug` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_dfa_size_limit` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_encoding` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_engine` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_field_context_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_field_match_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_file` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_files` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_files_with_matches` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_files_without_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_fixed_strings` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_follow` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_generate` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_glob` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_glob_case_insensitive` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_glob_not` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_heading` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_help` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_hidden` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_hostname_bin` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_hyperlink_format` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_iglob` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_ignore_case` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_ignore_file` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_ignore_file_case_insensitive` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_in_in0` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_include_zero` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_invert_match` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_json` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_line_buffered` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_line_number` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_line_regexp` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_max_bytes` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_max_columns` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_max_columns_preview` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_max_count` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_max_depth` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_max_filesize` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_mmap` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_multiline` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_multiline_dotall` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_config` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore_dot` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore_exclude` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore_files` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore_global` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore_messages` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore_parent` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_ignore_vcs` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_line_number` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_messages` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_pcre2_unicode` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_require_git` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_no_unicode` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_null` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_null_data` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_one_file_system` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_only_matching` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_passthru` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_path_separator` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_pcre2` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_pcre2_version` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_pre` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_pre_glob` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_pretty` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_quiet` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_regex_size_limit` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_regexp` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_replace` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_search_zip` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_smart_case` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_sort` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_sort_files` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_sortr` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_stats` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_stop_on_nonmatch` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_text` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_threads` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_trace` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_trim` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_type` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_type_add` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_type_clear` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_type_list` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_type_not` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_unrestricted` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_version` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_vimgrep` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_with_filename` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_with_filename_no` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::test_word_regexp` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::available_shorts` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::choices_ascii_alphanumeric` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::longs_all_ascii_alphanumeric` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::longs_no_duplicates` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::non_switches_have_variable_names` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::shorts_all_ascii_alphanumeric` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::shorts_no_duplicates` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::flags::defs::tests::switches_have_no_choices` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `unittests crates/core/main.rs [rg-adec4f15ac163288]::messages::tests::escape_error_paths` | Rust unit/doc | pending | pass | not-applicable | Coverage: diagnostics |
| `Doc-tests globset::crates/globset/src/lib.rs - (line 18)` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `Doc-tests globset::crates/globset/src/lib.rs - (line 34)` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `Doc-tests globset::crates/globset/src/lib.rs - (line 50)` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `Doc-tests globset::crates/globset/src/lib.rs - GlobSet::matches_all (line 385)` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `Doc-tests globset::crates/globset/src/lib.rs - escape (line 1143)` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |
| `Doc-tests grep_cli::crates/cli/src/decompress.rs - decompress::DecompressionReader (line 395)` | Rust unit/doc | pending | pass | not-applicable | Coverage: compressed-input |
| `Doc-tests grep_cli::crates/cli/src/escape.rs - escape::escape (line 21)` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `Doc-tests grep_cli::crates/cli/src/escape.rs - escape::unescape (line 62)` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `Doc-tests grep_cli::crates/cli/src/lib.rs - (line 51)` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `Doc-tests grep_cli::crates/cli/src/lib.rs - (line 59)` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `Doc-tests grep_cli::crates/cli/src/lib.rs - (line 65)` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `Doc-tests grep_cli::crates/cli/src/pattern.rs - pattern::patterns_from_reader (line 125)` | Rust unit/doc | pending | pass | not-applicable | Coverage: cli-options |
| `Doc-tests grep_cli::crates/cli/src/process.rs - process::CommandReader (line 157)` | Rust unit/doc | pending | pass | not-applicable | Coverage: preprocessor |
| `Doc-tests grep_matcher::crates/matcher/src/lib.rs - Match (line 61)` | Rust unit/doc | pending | pass | not-applicable | Coverage: regex-matching |
| `Doc-tests grep_printer::crates/printer/src/color.rs - color::UserColorSpec (line 136)` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `Doc-tests grep_printer::crates/printer/src/hyperlink/mod.rs - hyperlink::HyperlinkFormat (line 62)` | Rust unit/doc | pending | pass | not-applicable | Coverage: hyperlink-output |
| `Doc-tests grep_printer::crates/printer/src/lib.rs - (line 26)` | Rust unit/doc | pending | pass | not-applicable | Coverage: printer-output |
| `Doc-tests grep_searcher::crates/searcher/src/lib.rs - (line 39)` | Rust unit/doc | pending | pass | not-applicable | Coverage: line-search |
| `Doc-tests ignore::crates/ignore/src/incremental.rs - incremental::IncrementalIgnore (line 45)` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `Doc-tests ignore::crates/ignore/src/lib.rs - (line 17)` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `Doc-tests ignore::crates/ignore/src/lib.rs - (line 35)` | Rust unit/doc | pending | pass | not-applicable | Coverage: ignore-walking |
| `Doc-tests ignore::crates/ignore/src/types.rs - types (line 16)` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `Doc-tests ignore::crates/ignore/src/types.rs - types (line 34)` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `Doc-tests ignore::crates/ignore/src/types.rs - types (line 51)` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `Doc-tests ignore::crates/ignore/src/types.rs - types (line 71)` | Rust unit/doc | pending | pass | not-applicable | Coverage: file-types |
| `PCRE2::tests/binary.rs::after_match1_explicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_explicit_count` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_explicit_text` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_implicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_implicit_binary` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_implicit_count` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_implicit_count_binary` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_implicit_path` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_implicit_quiet` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_implicit_text` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match1_stdin` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match2_implicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::after_match2_implicit_text` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::before_match1_explicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::before_match1_implicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::before_match1_implicit_binary` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::before_match1_implicit_text` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::before_match2_explicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::before_match2_implicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::before_match2_implicit_text` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::matching_files_inconsistent_with_count` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_after_nul_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_binary_flag` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_match_count` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_match_explicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_match_implicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_match_multiple` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_match_near_nul` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/binary.rs::mmap_text_flag` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::color_background_cleanup` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::context_sep` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::context_sep_default` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::context_sep_empty` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1078_max_columns_preview1` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1078_max_columns_preview2` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f109_case_sensitive_part1` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f109_case_sensitive_part2` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f109_max_depth` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1138_no_ignore_dot` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1155_auto_hybrid_regex` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1207_auto_encoding` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1207_ignore_encoding` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f129_context` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f129_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f129_replace` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1404_nothing_searched_ignored` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1404_nothing_searched_warning` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1414_no_require_git` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1420_no_ignore_exclude` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1466_no_ignore_files` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f159_max_count` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f159_max_count_zero` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1842_field_context_separator` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1842_field_match_separator` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f196_persistent_config` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1_eucjp` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1_replacement_encoding` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1_sjis` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1_unknown_encoding` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1_utf16_auto` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f1_utf16_explicit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f20_no_filename` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f2288_context_partial_override` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f2288_context_partial_override_rev` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f2361_sort_nested_files` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f243_column_line` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f263_sort_files` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f263_sort_files_reverse` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f275_pathsep` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f3317_ripgrep_threads_cli_overrides_env` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f3317_ripgrep_threads_env` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f3317_ripgrep_threads_env_invalid` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f34_only_matching` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f34_only_matching_line_column` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f362_dfa_size_limit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f362_exceeds_regex_size_limit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f362_u64_to_narrow_usize_overflow` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f411_parallel_quiet_search_stats` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f411_parallel_search_stats` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f411_single_threaded_quiet_search_stats` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f411_single_threaded_search_stats` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f416_crlf` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f416_crlf_multiline` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f416_crlf_only_matching` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f419_zero_as_shortcut_for_null` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f45_precedence_internal` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f45_precedence_with_others` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f45_relative_cwd` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f68_no_ignore_vcs` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f7` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f70_smart_case` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f740_passthru` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f7_stdin` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f89_count` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f89_files` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f89_files_with_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f89_files_without_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f89_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim_max_columns_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim_max_columns_multi_only_matching` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim_max_columns_multi_per_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim_max_columns_multi_standard` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim_max_columns_normal` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f917_trim_multi_standard` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f948_exit_code_error` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f948_exit_code_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f948_exit_code_no_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::f993_null_data` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::no_context_sep` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::no_context_sep_overridden` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::no_context_sep_overrides` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::no_unicode` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/feature.rs::stop_on_nonmatch` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::arg_stdin_consumed_by_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::arg_stdin_consumed_by_in` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::arg_stdin_consumed_by_in0` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::arg_stdin_consumed_by_search` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_contains_non_existing_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_non_existing_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_stdin_consumed_by_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_stdin_consumed_by_in` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_stdin_consumed_by_in0` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_stdin_consumed_by_search` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_terminated` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in0_unterminated` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_contains_non_existing_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_contains_stdin_in0_in` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_contains_stdin_in_in0` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_empty` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_non_existing_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_stdin_consumed_by_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_stdin_consumed_by_in` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_stdin_consumed_by_in0` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_stdin_consumed_by_search` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_terminated` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_unterminated` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::in_with_nul_byte` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::input_order` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/input.rs::positional_args` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::basic` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::crlf` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::multiline_empty_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::multiline_line_terminators` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::multiline_match_groups` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::notutf8` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::notutf8_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::quiet_stats` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::r1095_crlf_empty_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::r1095_missing_crlf` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::r1412_look_behind_match_missing` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::r1983_multiline_adjacent_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::r3364_multiline_adjacent_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/json.rs::replacement` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/max_bytes.rs::max_bytes_binary_quick` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/max_bytes.rs::max_bytes_full` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/max_bytes.rs::max_bytes_limit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/max_bytes.rs::max_bytes_stdin` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::after_context` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::after_context_line_numbers` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::before_context` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::before_context_line_numbers` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::binary_convert` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::binary_convert_mmap` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::binary_quit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::binary_quit_mmap` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::binary_search_mmap` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::binary_search_no_mmap` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::byte_offset_only_matching` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::case_insensitive` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::columns` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_brotli` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_bzip2` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_failing_gzip` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_gzip` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_gzip_by_magic` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_lz4` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_lzma` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_magic_plain_passthru` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_magic_requires_search_zip` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_uncompress` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_xz` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::compressed_zstd` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::context` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::context_line_numbers` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::count` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::count_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::count_matches_inverted` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::count_matches_via_only` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::dir` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::file_type_add` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::file_type_add_compose` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::file_type_clear` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::file_types` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::file_types_all` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::file_types_negate` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::file_types_negate_all` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::files` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::files_with_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::files_without_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob_always_case_insensitive` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob_case_insensitive` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob_case_sensitive` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob_negate` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob_not` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob_not_long` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::glob_not_negated` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_generic` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_git` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_git_multi_root_order` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_git_parent` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_git_parent_stop` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_git_parent_stop_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_hidden` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_rgignore_multi_root_order` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_ripgrep` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::ignore_ripgrep_parent_no_stop` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::include_zero` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::include_zero_override` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::inverted` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::inverted_line_numbers` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::line` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::line_numbers` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::literal` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::max_filesize_parse_error_length` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::max_filesize_parse_error_suffix` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::max_filesize_parse_k_suffix` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::max_filesize_parse_m_suffix` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::max_filesize_parse_no_suffix` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::max_filesize_suffix_overflow` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::no_ignore` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::no_ignore_hidden` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::no_parent_ignore_git` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::preprocessing` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::preprocessing_glob` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::quiet` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::replace` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::replace_groups` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::replace_named_groups` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::replace_with_only_matching` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::single_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::sort_accessed` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::sort_files` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::sortr_accessed` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::symlink_follow` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::symlink_nofollow` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::type_list` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::unrestricted1` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::unrestricted2` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::unrestricted3` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::vimgrep` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::vimgrep_no_line` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::vimgrep_no_line_no_column` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::with_filename` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::with_heading` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::with_heading_default` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::word` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/misc.rs::word_period` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::context` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::dot_all` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::dot_no_newline` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::only_matching` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::overlap1` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::overlap2` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::stdin` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/multiline.rs::vimgrep` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::f1757` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r105_part1` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r105_part2` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1064` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1098` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1130` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1159_exit_status` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1159_invalid_flag` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1163` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1164` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1173` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1174` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1176_line_regex` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1176_literal_file` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1203_reverse_suffix_literal` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1223_no_dir_check_for_default_path` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1259_drop_last_byte_nonl` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r127` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r128` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r131` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1311_multi_line_term_replace` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1319` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1334_crazy_literals` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1334_invert_empty_patterns` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r137` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1380` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1389_bad_symlinks_no_biscuit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1401_look_ahead_only_matching_1` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1401_look_ahead_only_matching_2` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1412_look_behind_no_replacement` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1446_respect_excludes_in_worktree` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1537` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1559` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r156` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1573` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r16` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1638` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1739_replacement_lineterm_match` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1764_glob_matches_cwd` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1765` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1838_nul_error_with_binary_detection` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r184` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1866` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1868_context_passthru_override` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1878` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r1891` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r199` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r206` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2094` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2095` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r210` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2198` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2208` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2236` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r228` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r229` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2480` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r25` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r251` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2552_broken_symlink_root_follow` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2552_ignored_broken_symlink_follow` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r256` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r256_j1` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2574` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2658_null_data_line_regexp` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r270` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2711` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2770_gitignore_error` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r279` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2832_null_data_fast_path` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2944_incorrect_bytes_searched` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r2990_trip_over_trailing_dot` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r30` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3067_gitignore_error` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3108_files_without_match_quiet_exit` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3127_gitignore_allow_unclosed_class` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3127_glob_flag_not_allow_unclosed_class` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3139_multiline_lookahead_files_with_matches` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3173_hidden_whitelist_only_dot` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3179_global_gitignore_cwd` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3180_look_around_panic` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3275_git_global_config_env` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3382_truncated_zstd` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3503` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3527` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3591_excludes_file_inner_tilde` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r3593` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r391` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r405` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r428_color_context_path` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r428_unrecognized_style` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r451_only_matching` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r451_only_matching_as_in_issue` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r483_matching_no_stdout` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r483_non_matching_exit_code` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r49` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r493` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r50` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r506_word_not_parenthesized` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r553_flag` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r553_switch` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r568_leading_hyphen_option_args` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r599` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r64` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r65` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r67` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r693_context_in_contextless_mode` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r807` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r829_2731` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r829_2747` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r829_2778` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r829_2836` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r829_2933` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r829_original` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r87` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r90` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r900` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r93` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
| `PCRE2::tests/regression.rs::r99` | Optional PCRE2 integration | pending | not-run | unsupported | No Goose PCRE2 backend |
