#!/usr/bin/env python3
"""Inventory and run the pinned upstream ripgrep test suite against gg."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path


INTEGRATION_COUNT = 387
DEFAULT_REF = "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f"
UPSTREAM_RUST = "1.96.0"
DEFAULT_SCRATCH = "/tmp/gripgrep-upstream-tests-3e85c6c1"
EXPECTED_INTEGRATION_DIFFERENCES = {
    "tests/feature.rs::f362_exceeds_regex_size_limit":
        "Goose v2026.5's bundled regex engine has fixed compile limits and no configurable regex-size limit; the pinned 10K case is rejected by ripgrep but compiles in Goose.",
}
RGTEST = re.compile(r"\brgtest!\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)", re.S)
LISTED_TEST = re.compile(r"^\s*(.*?)\s*:\s+test\s*$")
RESULT_TEST = re.compile(r"^\s*test\s+(.+?)\s+\.\.\.\s+(ok|FAILED|ignored)\b")

COVERAGE_DESCRIPTIONS = {
    "glob-filtering": "Goose CLI behavior: -g/-G include/exclude parsing (separate, equals, attached, leading-dash, and alternating precedence forms), glob-case enable/reset ordering, and path matching; 238 pinned globset match, syntax-error, token-witness, regex-witness, path-matrix, and nesting-boundary cases run through tests/data/upstream_globset_cases.json. The eight CLI-expressible ignore::overrides matcher cases cover empty overrides, include/exclude precedence, Gitignore-style anchoring, directory traversal, and case sensitivity in scripts/test.sh; see also tests/misc.rs::glob*, tests/feature.rs::*glob*, and tests/regression.rs::*glob*.",
    "glob-internal-tests": "Goose internal tests port the pinned globset API cases: GlobBuilder matching options, empty and non-empty GlobSet match indices and `matches_all`, glob escaping, MatchStrategy literal/basename/extension/prefix/suffix extraction, literal-length boundaries, parent-component matching, and concise debug formatting. Tests call Goose production matcher/extractor code; the application keeps its CLI-specific separator and path-root rules. The 275 extracted matching cases remain in `tests/data/upstream_globset_cases.json`, including 37 API-only cases exercised by the internal runner.",
    "path-helpers": "Goose CLI behavior: Rust path helpers map to filename/type filtering, hidden and trailing-dot handling, relative path display, Unix backslash path preservation, and component-boundary ignore rules; see tests/feature.rs::f275_pathsep, tests/regression.rs::*path*, and the `pathutil-*` fixtures in scripts/test.sh.",
    "ignore-walking": "Goose CLI behavior: hidden files, case-sensitive and case-insensitive ignore matching, Git and Jujutsu repository markers and boundaries, absolute parent rules, multi-root order independence, anchored matching, malformed ignore-file glob diagnostics with later valid-rule handling, broken symlink behavior with -L, symlink aliases, ancestor-loop detection including ancestors above the search root, following non-ancestor targets outside the root, one-file-system boundary pruning, max-depth pruning, max-filesize filtering, and directory traversal; see tests/misc.rs::ignore_*, tests/feature.rs::*ignore*, tests/regression.rs::*gitignore* and broken-symlink rows, the 66 pinned pattern cases in tests/data/upstream_gitignore_cases.json, and tests/test.sh's isolated .git/.jj/no-repository markers, ignore precedence including .rgignore over .ignore and repeated explicit ignore-file ordering, nested repository boundaries, absolute parent/no-parent and anchored rules, parent rules through empty directories for .ignore/.gitignore/.git/info/exclude/custom files, repository roots without ancestor rules, relative/absolute multi-root .gitignore/.rgignore order fixtures, path/parent, negation, whitespace, global excludesFile tilde-expansion, basic no-ignore traversal, hidden trailing-dot, same-filesystem versus crossed-filesystem `--files -L` fixture, max-depth/unreachable-ignore, max-filesize/filtering, and hidden/ignored/broken symlink traversal fixtures. The ignore crate's `Walk` and `WalkBuilder::hidden(false)` examples map to `--files` and `--hidden`; the `IncrementalIgnore` `.rgignore` example maps to filtered `--files` output in the Rust-doc fixtures in scripts/test.sh.",
    "ignore-internal-tests": "Goose internal tests port 27 ignore matcher, snapshot, depth, override, and walker scenarios against the corresponding production helpers, including rewriting ignore files after a rules snapshot is loaded and checking both the retained and freshly loaded results. The two pinned parallel panic tests are adapted to controlled worker-error and post-spawn builder-failure stimuli that exercise the production result queue, stop, and join path under a 30-second timeout; Goose has no Rust-style visitor callback or panic unwinding. A Goose-only raw-byte directory-entry ordering regression also runs in this harness. The tests cover invalid UTF-8 line recovery, path normalization, root-relative matching, custom ignore filenames, symlink metadata, empty and unreadable directory listing, regular-file/FIFO path classification, and depth traversal decisions.",
    "ignore-api-internals": "Internal-only: Gitignore::matched_path_or_any_parents requires candidate paths to be under a configured Rust matcher root and panics otherwise. The Goose CLI accepts search roots through its own path traversal and exposes no equivalent matcher API or panic precondition. Direct root matching and empty-builder root/count metadata are library-only. WalkBuilder::add_custom_ignore_filename auto-discovers arbitrary ignore filenames but has no corresponding ripgrep CLI option; explicit --ignore-file behavior is tested through the CLI. WalkBuilder::empty creates a zero-root iterator, while the CLI defaults to . when no roots are supplied. WalkBuilder::min_depth changes which directory entries its iterator yields, but ripgrep/Goose expose no matching CLI option or Goose builder API. IncrementalIgnore's matched/normalize APIs accept caller-supplied root-relative candidates and return minimum-depth, within-depth, should-descend, and stdin-root results that the CLI does not expose; CLI --max-depth traversal, including hidden-directory boundaries, is covered separately. Override::matched tests for absolute candidate paths and matching the search root as a directory are also library-only; the remaining override matcher cases are exercised through glob-filtering CLI tests. The no_read_permissions assertion inspects an emitted DirEntry, so it cannot be compared through --files, which emits files rather than directory entries; the Goose internal test checks parent enumeration, retained directory metadata, and the unreadable-child listing boundary. Parallel visitor panic recovery tests require WalkBuilder::build_parallel callbacks, which the CLI does not expose. Rust's is_regular_file checks an opened file descriptor against an anonymous pipe; the Goose internal adaptation checks regular path versus FIFO classification, while Goose has no corresponding descriptor predicate. DirEntry::path_is_symlink exposes library metadata that the CLI does not print. GitignoreBuilder::add partial errors for malformed UTF-8 are also library-only; the CLI preserves later valid rules, covered in tests/data/upstream_gitignore_cases.json.",
    "file-types": "Goose CLI behavior: exact `--type-list` parity for all 231 pinned default names and sorted patterns, custom definitions, included types, alias matching, and include/exclude precedence; see tests/misc.rs::*type* and tests/feature.rs::*type* rows plus the pinned matching cases in scripts/test.sh. The four ignore::types documentation examples are exercised with --type rust, --type-not c, custom foo/bar definitions, and include:foo,cpp.",
    "file-type-api-tests": "Goose internal tests call the production `add_file_type_definition` helper with a partially valid include and malformed definitions, then verify that rejected definitions leave every existing type unchanged. This ports the rollback guarantee of `TypesBuilder::add_def` without requiring a CLI process to continue after an invalid option.",
    "ignore-cache": "Internal-only: Rust incremental matcher tests inspect private CachedDir state and retain stale compiled ignore snapshots after files change. The CLI exposes neither the IncrementalIgnore object nor cache lifetime controls, so those assertions cannot be reproduced through its normal interface; current filtering decisions remain covered by ignore-walking CLI cases.",
    "cli-options": "Goose CLI behavior: option parsing and precedence, short/long help mode and last-flag precedence, heading selection/reset, hidden-file switch aliases and ordering, case-insensitive glob argument forms, case-insensitive search and reset ordering, repeated explicit ignore-file precedence, aggregate `--no-ignore`/`--ignore`, `--no-ignore-files`/`--ignore-files`, `--no-ignore-global`/`--ignore-global`, `--no-ignore-messages`/`--ignore-messages`, `--no-ignore-parent`/`--ignore-parent`, `--no-ignore-vcs`/`--ignore-vcs`, and `--no-ignore-dot`/`--ignore-dot` reset orderings, Unicode switch aliases and reset ordering, NUL-terminated filename switch aliases, only-matching short/long forms, passthru/passthrough aliases and context precedence, path-separator byte escapes/reset/invalid widths, line/NUL-delimited input-list forms and ordering, invert-match aliases/reset, zero-count inclusion and reset, JSON mode/reset and output-mode precedence, line-number aliases/reset, whole-line matching, maximum-column argument forms/zero reset and preview toggling, max-depth aliases/order, max-filesize byte and K/M/G suffix parsing/precedence, mmap mode selection/order, multiline aliases/reset, multiline dot-all dependency/reset, fixed-string enable/reset ordering, symlink-follow enable/reset ordering, path/modified/accessed/created sort values, reverse sorting, `--sort-files`/`--no-sort-files` and option precedence, smart-case ordering, man/completion generation mode selection and precedence, debug/trace logging modes and ordering, DFA size-limit validation, field separators including escaped arbitrary bytes, pattern-file forms and repeated sources, `--files`/`--files-with-matches`/`--files-without-match`, automatic/line/block output buffering, binary auto/search/text mode, CRLF/NUL delimiter precedence, `-A`/`-B` aliases and repeated values, passthru interaction and platform-`usize` context bounds, byte-offset toggling, case-sensitive overrides, type aliases and attached short forms, type add/clear/list parsing and precedence, statistics enable/disable, stop-on-nonmatch and multiline precedence, binary text reset ordering, zero thread-count default, debug/trace precedence, version short/long aliases and precedence, filename aliases and precedence, unrestricted levels and their limit, word/line regexp precedence, PCRE2 engine aliases/reset order and automatic fallback, runtime PCRE2 version/JIT reporting; config-file comments/whitespace and invalid UTF-8 argument preservation through RIPGREP_CONFIG_PATH, invalid UTF-8 pattern diagnostics for -e, positional patterns, the `--one-file-system`/`--no-one-file-system` switch and order, and help-visible options; Goose flag metadata invariants are checked against the generated option catalog by `cli-option-metadata-tests`, tests/feature.rs::* and tests/regression.rs::*flag* rows plus the pattern fixtures in scripts/test.sh.",
    "escape-api-tests": "Goose internal tests port all 11 pinned grep_cli escape unit cases and five doc examples through the production byte escape and CLI separator decode helpers. They check empty values, backslashes, NUL/LF/CR/TAB, unknown and incomplete escapes, invalid UTF-8 bytes, and the documented round trips.",
    "compressed-input": "Goose CLI behavior: archive/decompression selection; tests/test.sh verifies gzip, tar.gz, .Z, --pre/--search-zip precedence, last-match precedence for overlapping --pre-glob rules with distinct commands, --no-search-zip ordering, unassociated suffixes, and suffixes containing but not ending in .gz; upstream integration also covers compressed files.",
    "statistics": "Goose CLI behavior: human-readable counters, `--stats` summary aggregation across matching and non-matching files, and quiet searches that continue collecting statistics; see stats rows in the Rust matrix and parity checks in scripts/test.sh.",
    "replacement": "Goose CLI behavior: capture interpolation and replacement; see tests/feature.rs::f129_replace, tests/json.rs::replacement, tests/regression.rs::*replace* rows, and the upstream interpolation cases in scripts/test.sh.",
    "regex-matching": "Goose CLI behavior: regular-expression matching, captures, Unicode, multiline patterns, PCRE2 look-around and replacement, and automatic engine fallback; all 387 pinned optional PCRE2 integration variants are run, including the 32-bit-only case. See tests/misc.rs::literal/case_insensitive, tests/multiline.rs::*, tests/regression.rs::*regex* or *look* rows, and scripts/test.sh's Rust matcher and AstAnalysis::various cases (word boundaries, smart case, line/CRLF/NUL terminators, fixed-width/braced Unicode escapes, explicit Unicode-property/nested-class differences, and the matcher::tests::line_terminator_error CLI diagnostic parity case). NUL-pattern CLI diagnostics and `--text` behavior are also covered there; the exact matcher ban assertions are recorded under `regex-ban-tests`.",
    "regex-literal-internals": "Goose internal tests port all 14 pinned grep_regex::literal::InnerLiterals groups through a Goose matcher helper and compare all 163 exact mandatory-literal cases, including alternation, classes, flags, Unicode, look assertions, repetition, impossible branches, and extraction heuristics. This validates the private prefilter representation; public regex behavior is separately covered by regex-matching and performance by the comparative benchmark.",
    "regex-matcher-internals": "Goose internal tests port all five pinned grep_regex matcher-internal groups with 32 assertions: candidate-line confirmation, non-matching byte sets for Unicode and byte-mode dots/literals/anchors, and line-terminator stripping and diagnostics. The candidate-line test is ignored upstream but is exercised here. Cases compare against the pinned Rust test expectations; public matching behavior is also covered by regex-matching CLI and PCRE2 suites.",
    "regex-ban-tests": "Goose internal tests exercise the production NUL-pattern ban predicate against all 12 assertions from pinned `grep_regex::ban::tests::various`, plus six escape and character-range boundary cases. The existing CLI suite verifies the rejection status and diagnostic, `--text` override, and the non-banned complement and mixed-class behavior.",
    "line-buffer-internals": "Goose internal tests port all 11 pinned grep_searcher LineBufferReader cases with a byte-accurate reader model: zero and small capacities, eager growth, bounded-allocation errors and continuation, custom-byte quit offsets, NUL-to-line-terminator conversion, and byte replacement including adjacent matches. This private reader configuration is not exposed by the gg CLI; its user-facing binary behavior remains covered separately by searcher-binary-tests.",
    "line-helper-tests": "Goose internal tests port the pinned lines::count, locate, and LineStep cases against byte slices, including empty lines, terminator boundaries, forward and backward repositioning, and rejection of offsets past the configured end.",
    "searcher-glue-internals": "Goose internal tests call the production file-search path with a private heap limit and verify errors for oversized single-line and multiline input. This compatibility setting is not a CLI flag; ordinary search behavior remains covered by the CLI matrix.",
    "searcher-binary-tests": "Goose internal tests call production file search in JSON mode on NUL-at-start, match-before-NUL, large files crossing the 64 KiB detection boundary, and the pinned LineBufferReader no-detection/NUL-quit fixtures; they check binary offsets, bytes searched, and matches. JSON may report a match on the partial line before NUL; this matches ripgrep's JSON behavior, while its lower-level Searcher KitchenSink test does not emit incomplete lines. Goose has no alternate private slice-reader adapter.",
    "searcher-config-internals": "Goose internal tests call the production file-search path with a zero heap limit and a matcher/searcher line-terminator mismatch, verifying both invalid configurations fail before file access. These settings are private compatibility controls, not CLI flags.",
    "pcre2-wrapper": "Goose internal tests port the pinned PCRE2 matcher cases through the production compile and match path: candidate matching, smart case, CRLF line termination, and whole-word matching. The Goose adapter owns PCRE2 code and match-data lifetimes through its explicit compile, match, and free operations.",
    "json-output": "Goose CLI behavior: JSON event schema and escaping; see every tests/json.rs::* row.",
    "json-printer-internals": "Goose internal tests port JSONBuilder::always_begin_end through the production JSON path finalizer: when enabled, an unmatched file emits exactly one begin event and one end event; the CLI default remains unchanged.",
    "printer-api-tests": "Goose internal tests port the printer API cases through production output/search helpers: per-match multiline output preserves duplicate lines for overlapping matches, arbitrary-byte path termination matches the pinned Sherlock output, count summaries accept a custom path separator, and path-list summaries reject missing paths.",
    "printer-number-tests": "Goose internal tests exercise the production unsigned-decimal formatter used by binary-match notices, checking every single digit, decimal transitions and representative multi-digit values through the full u64 maximum.",
    "printer-path-escape-tests": "Goose internal tests port the pinned `PrinterPath::with_escape(true)` behavior for ordinary Unicode, C0/DEL controls, valid UTF-8 C1, invalid lone C1 bytes, and preserved invalid non-control bytes. The PTY regression also verifies that CLI path escaping is enabled on a terminal regardless of color mode and remains absent from non-terminal output.",
    "hyperlink-output": "Goose CLI behavior: OSC 8 formatting and aliases, path canonicalization and URI encoding, hostname and WSL interpolation, line/column variables, hyperlink-format validation, and --hostname-bin fallback; covered by focused black-box cases in scripts/test.sh.",
    "printer-output": "Goose CLI behavior: line, inverted selection, context, filename, color, trim, and printer summaries, including multiline and JSON inversion; see tests/binary.rs::*, tests/feature.rs::*, tests/misc.rs::* output rows, and scripts/test.sh. The `UserColorSpec` doc's blue path foreground and RGB match background are checked through the `--colors` CLI. `standard::tests::path_terminator` is also covered by an executable Goose internal test for the arbitrary-byte path terminator. `per_match_multi_line2` is compared through `-U --line-number --column` on its non-overlapping matches. Four upstream multiple-search printer cases compose successive CLI invocations to compare the emitted sequence; Rust Standard sink reuse and its independent search-separator setting are not exposed as Goose CLI APIs.",
    "line-search": "Goose CLI behavior: line boundaries, stdin, context, and multiline scanning; see tests/input.rs::*, tests/multiline.rs::*, tests/max_bytes.rs::*, tests/binary.rs::*, and scripts/test.sh's upstream-lines iteration/preceding cases plus upstream-searcher-glue basic, empty-line, invert, line-number, multiline-overlap, context, passthru, big-buffer, lossy invalid-UTF-8 output, regression-2260, regression-3593 (including the two-chunk FIFO case and its 9-byte Searcher count), and UTF-8 BOM sniffing cases. On the same fixture, local ripgrep 16.0.0 reports all 15 bytes searched while Goose reports the unit test's 9-byte count; printed match and context lines are identical.",
    "cli-option-metadata-tests": "Goose internal tests validate its generated option catalog: unused short-option inventory, ASCII documented choices, argument names for every value option, no choices on switches, and exact catalog coverage of generated long-option spellings.",
    "cli-completion-option-tests": "Goose internal tests validate the actual option-word list used by Bash, Zsh, and PowerShell completion: long names are ASCII alphanumeric/hyphen, short names are one ASCII alphanumeric/dot, and neither spelling is duplicated.",
    "preprocessor": "Goose CLI behavior: --pre child-process input; see tests/misc.rs::*pre* and tests/regression.rs::*pre* rows.",
    "diagnostics": "Goose CLI behavior: option and search error messages/exit status; path control bytes are replaced with U+FFFD. The upstream escape-path assertion is covered by tests/test.sh; newline-containing paths remain unsupported by Goose's traversal queue.",
    "test-helper": "Goose matcher tests port the six pinned empty-line find_at cases through production PCRE2 start-offset matching. Since PCRE2's `^` treats a trailing LF boundary differently, the tests use a lookaround-equivalent empty-line pattern while preserving the pinned haystacks, offsets, and match ranges.",
    "matcher-api-tests": "Goose internal tests port the pinned Matcher cases through the regex API: find and shortest-match ranges, iterator short-circuit/error behavior, named and numbered captures, no-capture adaptation, replacement and remainder handling, and the documented match-range slice. Rust Result callbacks are represented by explicit stop/error state in the Goose harness.",
}
IGNORE_INTERNAL_EXPECTED_DIFFERENCES: set[str] = set()
IGNORE_INTERNAL_LOCAL_TESTS = {"walk::directory_entries_sorted_and_byte_safe"}
INTERNAL_ONLY_COVERAGE: set[str] = set()
CLI_FLAG_METADATA_TESTS = {
    "flags::defs::tests::available_shorts",
    "flags::defs::tests::choices_ascii_alphanumeric",
    "flags::defs::tests::longs_all_ascii_alphanumeric",
    "flags::defs::tests::longs_no_duplicates",
    "flags::defs::tests::non_switches_have_variable_names",
    "flags::defs::tests::shorts_all_ascii_alphanumeric",
    "flags::defs::tests::shorts_no_duplicates",
    "flags::defs::tests::switches_have_no_choices",
}
CLI_COMPLETION_FLAG_TESTS = {
    "flags::defs::tests::longs_all_ascii_alphanumeric",
    "flags::defs::tests::longs_no_duplicates",
    "flags::defs::tests::shorts_all_ascii_alphanumeric",
    "flags::defs::tests::shorts_no_duplicates",
}
LINE_BUFFER_INTERNAL_TESTS = {
    "line_buffer::tests::buffer_zero_capacity", "line_buffer::tests::buffer_small_capacity",
    "line_buffer::tests::buffer_limited_capacity1", "line_buffer::tests::buffer_limited_capacity2",
    "line_buffer::tests::buffer_limited_capacity3", "line_buffer::tests::buffer_binary_quit5",
    "line_buffer::tests::buffer_binary_convert1",
    "line_buffer::tests::buffer_binary_convert2", "line_buffer::tests::buffer_binary_convert3",
    "line_buffer::tests::buffer_binary_convert4", "line_buffer::tests::replace",
}
LINE_HELPER_INTERNAL_TESTS = {
    "lines::tests::line_count", "lines::tests::line_locate", "lines::tests::line_locate_weird",
    "lines::tests::line_iter_empty", "lines::tests::line_step_advance_to",
    "lines::tests::line_step_advance_to_matches_new", "lines::tests::line_step_advance_to_past_end",
}
SEARCHER_GLUE_INTERNAL_TESTS = {
    "searcher::glue::tests::big_error_multi_line", "searcher::glue::tests::big_error_one_line",
}
SEARCHER_BINARY_PORTED_TESTS = {
    "searcher::glue::tests::binary1", "searcher::glue::tests::binary2",
    "searcher::glue::tests::binary3", "searcher::glue::tests::binary4",
    "line_buffer::tests::buffer_binary_none", "line_buffer::tests::buffer_binary_quit1",
    "line_buffer::tests::buffer_binary_quit2", "line_buffer::tests::buffer_binary_quit3",
    "line_buffer::tests::buffer_binary_quit4",
}
SEARCHER_CONFIG_INTERNAL_TESTS = {
    "searcher::tests::config_error_heap_limit",
    "searcher::tests::config_error_line_terminator",
}
GLOB_API_INTERNAL_TESTS = {
    "allow_unclosed_class_brace1", "allow_unclosed_class_brace2", "allow_unclosed_class_brace3",
    "allow_unclosed_class_empty1", "allow_unclosed_class_empty2", "allow_unclosed_class_many",
    "allow_unclosed_class_negated_empty", "allow_unclosed_class_negated_unclosed", "allow_unclosed_class_single",
    "basename_empty", "basename_parent_component", "class_excludes_separator",
    "class_excludes_separator_range", "class_includes_separator", "class_separator_range", "rseq2", "rseq4",
    "matchalt9", "matchalt10", "matchalt16", "matchbackslash4", "matchbackslash5",
    "matchbackslash6", "matchnot5", "matchnot18", "matchnot19", "matchnot24",
    "matchnot30", "matchpat3", "matchpat5", "matchpat6", "matchpat7", "matchrec6",
    "re13", "re_empty",
    "matchrec8", "matchrec26",
}
GLOBSET_API_INTERNAL_TESTS = {
    "tests::basename_regex_parent_component", "tests::default_set_is_empty_works",
    "tests::empty_set_works", "tests::escape",
}
GLOBSET_INTERNAL_TESTS = {"tests::debug"}
GLOBSET_API_DOC_TESTS = {
    "Doc-tests globset::crates/globset/src/lib.rs - (line 34)",
    "Doc-tests globset::crates/globset/src/lib.rs - (line 50)",
    "Doc-tests globset::crates/globset/src/lib.rs - GlobSet::matches_all (line 385)",
    "Doc-tests globset::crates/globset/src/lib.rs - escape (line 1143)",
}


def unit_doc_coverage_key(identifier: str) -> str:
    if identifier.startswith("Doc-tests "):
        crate = identifier.removeprefix("Doc-tests ").split("::", 1)[0]
        if crate == "globset":
            return "glob-internal-tests" if identifier in GLOBSET_API_DOC_TESTS else "glob-filtering"
        if crate == "grep_cli":
            if "decompress.rs" in identifier:
                return "compressed-input"
            if "process.rs" in identifier:
                return "preprocessor"
            if "escape.rs" in identifier or "lib.rs" in identifier:
                return "escape-api-tests"
            return "cli-options"
        if crate == "grep_matcher":
            return "matcher-api-tests" if "Match (line 61)" in identifier else "regex-matching"
        if crate == "grep_regex":
            return "regex-matching"
        if crate == "grep_printer":
            if "hyperlink" in identifier:
                return "hyperlink-output"
            return "printer-output"
        if crate == "grep_searcher":
            return "line-search"
        if crate == "ignore":
            if "types.rs" in identifier:
                return "file-types"
            return "ignore-walking"
        raise ValueError(f"no Goose behavior mapping for Rust doc test: {identifier}")

    target, separator, name = identifier.partition("]::")
    if not separator:
        raise ValueError(f"unrecognized Rust unit/doc test ID: {identifier}")
    if "[globset-" in target:
        if name.startswith("pathutil::"):
            return "path-helpers"
        if name in GLOBSET_API_INTERNAL_TESTS:
            return "glob-internal-tests"
        if name in GLOBSET_INTERNAL_TESTS:
            return "glob-internal-tests"
        if name.startswith("glob::tests::") and name.rsplit("::", 1)[-1] in GLOB_API_INTERNAL_TESTS:
            return "glob-internal-tests"
        if name.startswith("glob::tests::extract_"):
            return "glob-internal-tests"
        if any(token in name for token in ("debug_impl", "literal_length_filter", "matches_all_")):
            return "glob-internal-tests"
        return "glob-filtering"
    if "[ignore-" in target:
        if name.startswith("pathutil::"):
            return "path-helpers"
        if name.startswith("overrides::tests::"):
            if name in {"overrides::tests::absolute_path", "overrides::tests::root_directory"}:
                return "ignore-internal-tests"
            return "glob-filtering"
        if name in {
            "incremental::tests::depth_limits",
            "incremental::tests::depth_limits_apply_to_root",
            "incremental::tests::hidden_directories_outside_depth_limits",
            "incremental::tests::leading_dot_slash_impacts_matching",
            "incremental::tests::paths_are_relative_to_the_root",
            "incremental::tests::stdin_is_inert_with_depth_limits",
        }:
            return "ignore-internal-tests"
        if name in {
            "walk::tests::custom_ignore",
            "walk::tests::custom_ignore_exclusive_use",
            "walk::tests::empty",
            "walk::tests::first_path_not_symlink",
            "walk::tests::min_depth",
            "walk::tests::no_read_permissions",
            "walk::tests::panic_in_parallel",
            "walk::tests::panic_in_parallel_builder",
            "walk::tests::regular_file_excludes_pipes",
        }:
            return "ignore-internal-tests"
        if name == "types::tests::test_invalid_defs":
            return "file-type-api-tests"
        if name.startswith(("default_types::", "types::")):
            return "file-types"
        if name in {
            "gitignore::tests::empty_builder_preserves_root",
            "gitignore::tests::invalid_utf8_preserves_later_patterns",
            "gitignore::tests::root_directory",
        }:
            return "ignore-internal-tests"
        if name.startswith("incremental::") and any(token in name for token in (
            "cached_allowed_parent_matches_children", "cached_ignored_parent_matches_children",
            "cached_parent_matcher_is_used_for_directory", "compiled_matchers_are_reused",
            "compiled_multi",
        )):
            return "ignore-internal-tests"
        return "ignore-walking"
    if "gitignore_matched_path_or_any_parents_tests.rs" in target:
        if name == "test_path_should_be_under_root":
            return "ignore-internal-tests"
        return "ignore-walking"
    if "[grep_cli-" in target:
        if name.startswith("escape::"):
            return "escape-api-tests"
        if name.startswith("decompress::"):
            return "compressed-input"
        if name.startswith("hostname::"):
            return "hyperlink-output"
        if name.startswith("human::"):
            return "cli-options"
        if name.startswith("process::"):
            return "preprocessor"
        return "cli-options"
    if "[grep_matcher-" in target:
        return "replacement"
    if "[grep_regex-" in target:
        if name == "ban::tests::various":
            return "regex-ban-tests"
        if name.startswith("literal::tests::"):
            return "regex-literal-internals"
        if name == "matcher::tests::line_terminator_error":
            return "regex-matching"
        if (
            name == "matcher::tests::candidate_lines"
            or name.startswith("non_matching::tests::")
            or name == "strip::tests::various"
        ):
            return "regex-matcher-internals"
        return "regex-matching"
    if "[grep_pcre2-" in target:
        return "pcre2-wrapper"
    if "[grep_printer-" in target:
        if name == "util::tests::escape_path":
            return "printer-path-escape-tests"
        if name == "util::tests::custom_decimal_format":
            return "printer-number-tests"
        if name in {
            "standard::tests::per_match_multi_line3",
            "standard::tests::path_terminator",
            "summary::tests::count_path_field_separator",
            "summary::tests::path_with_match_error",
            "summary::tests::path_without_match_error",
        }:
            return "printer-api-tests"
        if name == "json::tests::always_begin_end_no_match":
            return "json-printer-internals"
        if name in {"standard::tests::reports_stats", "standard::tests::reports_stats_multiple"}:
            return "statistics"
        if name.startswith(("json::", "jsont::")):
            return "json-output"
        if name.startswith("hyperlink::"):
            return "hyperlink-output"
        if name.startswith("summary::"):
            return "statistics"
        return "printer-output"
    if "[grep_searcher-" in target:
        if name.startswith("testutil::"):
            return "test-helper"
        if name in SEARCHER_BINARY_PORTED_TESTS:
            return "searcher-binary-tests"
        if name in LINE_BUFFER_INTERNAL_TESTS:
            return "line-buffer-internals"
        if name in LINE_HELPER_INTERNAL_TESTS:
            return "line-helper-tests"
        if name in SEARCHER_GLUE_INTERNAL_TESTS:
            return "searcher-glue-internals"
        if name in SEARCHER_CONFIG_INTERNAL_TESTS:
            return "searcher-config-internals"
        return "line-search"
    if "[rg-" in target:
        if name.startswith("messages::"):
            return "diagnostics"
        if name in CLI_COMPLETION_FLAG_TESTS:
            return "cli-completion-option-tests"
        if name in CLI_FLAG_METADATA_TESTS:
            return "cli-option-metadata-tests"
        if name in ("flags::defs::test_hostname_bin", "flags::defs::test_hyperlink_format"):
            return "hyperlink-output"
        return "cli-options"
    if identifier.startswith("tests/gitignore_"):
        return "ignore-walking"
    if identifier.startswith("tests/tests.rs "):
        return "matcher-api-tests"
    raise ValueError(f"no Goose behavior mapping for Rust unit/doc test: {identifier}")


def run(args: list[str], *, cwd: Path | None = None, env: dict[str, str] | None = None,
        stdout: int | None = subprocess.PIPE, stderr: int | None = subprocess.STDOUT) -> subprocess.CompletedProcess[str]:
    return subprocess.run(args, cwd=cwd, env=env, text=True, stdout=stdout,
                          stderr=stderr, check=True)


def repo_root() -> Path:
    return Path(run(["git", "rev-parse", "--show-toplevel"]).stdout.strip())


def resolve_commit(ref: str) -> str:
    return run(["git", "rev-parse", "--verify", f"{ref}^{{commit}}"], cwd=repo_root()).stdout.strip()


def source_integration_tests(commit: str) -> list[tuple[str, str]]:
    root = repo_root()
    files = run(["git", "ls-tree", "-r", "--name-only", commit, "--", "tests"], cwd=root).stdout.splitlines()
    cases: list[tuple[str, str]] = []
    counts: dict[str, int] = {}
    for path in files:
        if not path.endswith(".rs") or path in ("tests/macros.rs", "tests/util.rs"):
            continue
        text = run(["git", "show", f"{commit}:{path}"], cwd=root).stdout
        found = [(path, match.group(1)) for match in RGTEST.finditer(text)]
        counts[path] = len(found)
        cases.extend(found)
    cases.sort()
    if len(cases) != INTEGRATION_COUNT:
        raise ValueError(f"expected {INTEGRATION_COUNT} rgtest! cases, found {len(cases)} by file {counts}")
    if len(set(cases)) != len(cases):
        raise ValueError("duplicate upstream integration test ID")
    return cases


def scratch_root(value: str) -> Path:
    path = Path(value).expanduser().resolve()
    if path == Path("/") or not str(path).startswith("/tmp/gripgrep-upstream-tests-"):
        raise ValueError(f"scratch path must be a task-owned /tmp/gripgrep-upstream-tests-* directory: {path}")
    return path


def is_codec_bootstrap_scratch(scratch: Path) -> bool:
    if scratch.is_symlink() or not scratch.is_dir():
        return False
    children = list(scratch.iterdir())
    if len(children) != 1 or children[0].name != "codec-bin":
        return False
    codec_bin = children[0]
    if codec_bin.is_symlink() or not codec_bin.is_dir():
        return False
    allowed_names = {"brotli", "lz4", "brotli.calls", "lz4.calls"}
    return all(
        child.name in allowed_names and not child.is_symlink() and child.is_file()
        for child in codec_bin.iterdir()
    )


def prepare_source(commit: str, scratch: Path) -> Path:
    source = scratch / "source"
    marker = scratch / "UPSTREAM_COMMIT"
    if scratch.exists():
        if marker.is_file():
            if marker.read_text(encoding="utf-8").strip() != commit:
                raise ValueError(f"refusing to reuse scratch directory for a different upstream commit: {scratch}")
            if not (source / "Cargo.toml").is_file():
                raise ValueError(f"verified scratch is missing its upstream source tree: {source}")
            return source
        if not is_codec_bootstrap_scratch(scratch):
            raise ValueError(f"refusing to reuse unverified scratch directory: {scratch}")
    else:
        scratch.mkdir(parents=True)
    source.mkdir()
    archive = subprocess.Popen(["git", "archive", "--format=tar", commit], cwd=repo_root(), stdout=subprocess.PIPE)
    assert archive.stdout is not None
    try:
        extracted = subprocess.run(["tar", "-xf", "-", "-C", str(source)], stdin=archive.stdout,
                                   text=False, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        archive.stdout.close()
        archive_status = archive.wait()
    except BaseException:
        archive.kill()
        archive.wait()
        raise
    if archive_status != 0 or extracted.returncode != 0:
        raise RuntimeError(f"upstream source extraction failed (git archive={archive_status}, tar={extracted.returncode})")
    marker.write_text(commit + "\n", encoding="utf-8")
    return source


def state_dir() -> Path:
    path = Path.home() / ".local/state/codex/gripgrep"
    path.mkdir(parents=True, exist_ok=True)
    return path


def test_temp_dir(scratch: Path) -> Path:
    marker = scratch / "UPSTREAM_COMMIT"
    if not marker.is_file():
        raise ValueError(f"verified upstream scratch marker is missing: {marker}")
    commit = marker.read_text(encoding="utf-8").strip()
    path = Path("/dev/shm") / f"{scratch.name}-temp"
    temp_marker = path / "UPSTREAM_COMMIT"
    if path.exists():
        if not temp_marker.is_file() and not any(path.iterdir()):
            temp_marker.write_text(commit + "\n", encoding="utf-8")
        if not temp_marker.is_file() or temp_marker.read_text(encoding="utf-8").strip() != commit:
            raise ValueError(f"refusing to reuse unverified test temporary directory: {path}")
    else:
        path.mkdir(parents=True)
        temp_marker.write_text(commit + "\n", encoding="utf-8")
    return path


def patched_test_util(source: Path) -> None:
    path = source / "tests/util.rs"
    text = path.read_text(encoding="utf-8")
    old = 'let rg = std::env::var_os("CARGO_BIN_EXE_rg")'
    new = ('let rg = std::env::var_os("GRIPGREP_TEST_BINARY")\n'
           '            .or_else(|| std::env::var_os("CARGO_BIN_EXE_rg"))')
    if new in text:
        return
    if text.count(old) != 1:
        raise ValueError("could not make the one expected test-harness binary-selection change")
    path.write_text(text.replace(old, new), encoding="utf-8")


def cargo_env(scratch: Path) -> dict[str, str]:
    test_tmp = test_temp_dir(scratch)
    home = scratch / "test-home"
    (home / ".config").mkdir(parents=True, exist_ok=True)
    env = {
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "HOME": str(home),
        "TMPDIR": str(test_tmp),
        "XDG_CONFIG_HOME": str(home / ".config"),
        "CARGO_HOME": os.environ.get("CARGO_HOME", str(Path.home() / ".cargo")),
        "RUSTUP_HOME": os.environ.get("RUSTUP_HOME", str(Path.home() / ".rustup")),
        "CARGO_TARGET_DIR": str(scratch / "cargo-target"),
        "CARGO_TERM_COLOR": "never",
        "RUSTUP_TOOLCHAIN": UPSTREAM_RUST,
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "LANG": "C.UTF-8",
        "LC_ALL": "C.UTF-8",
    }
    codec_marker_dir = os.environ.get("GRIPGREP_TEST_CODEC_MARKER_DIR")
    if codec_marker_dir:
        env["GRIPGREP_TEST_CODEC_MARKER_DIR"] = codec_marker_dir
    return env


def install_toolchain(version: str) -> None:
    rustup = shutil.which("rustup")
    if rustup is None:
        raise ValueError("rustup is not installed or is not on PATH")
    installed = subprocess.run([rustup, "run", version, "rustc", "--version"], cwd=repo_root(),
                               env=os.environ.copy(), text=True, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, check=False)
    if installed.returncode == 0:
        print(installed.stdout.strip())
        print(f"Using installed Rust toolchain {version}.")
        return
    log = state_dir() / f"rustup-install-{version}.log"
    run_capture([rustup, "toolchain", "install", version, "--profile", "minimal"],
                cwd=repo_root(), env=os.environ.copy(), log=log)
    version_output = run([rustup, "run", version, "rustc", "--version"], cwd=repo_root()).stdout.strip()
    print(version_output)
    print(f"Toolchain installation log: {log}")


def install_rust_target(target: str) -> None:
    rustup = shutil.which("rustup")
    if rustup is None:
        raise ValueError("rustup is not installed or is not on PATH")
    installed = run([rustup, "target", "list", "--installed", "--toolchain", UPSTREAM_RUST],
                    cwd=repo_root()).stdout.splitlines()
    if target in installed:
        print(f"Rust target {target} is already installed for Rust {UPSTREAM_RUST}.")
        return
    log = state_dir() / f"rustup-target-{target}.log"
    started = time.monotonic()
    run_capture([rustup, "target", "add", "--toolchain", UPSTREAM_RUST, target],
                cwd=repo_root(), env=os.environ.copy(), log=log)
    print(f"Installed/verified Rust target {target} for Rust {UPSTREAM_RUST} in {time.monotonic() - started:.3f}s.")
    print(f"Target installation log: {log}")


def run_capture(command: list[str], *, cwd: Path, env: dict[str, str], log: Path,
                allow_failure: bool = False) -> tuple[str, int]:
    proc = subprocess.run(command, cwd=cwd, env=env, text=True, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT)
    log.parent.mkdir(parents=True, exist_ok=True)
    log.write_text(proc.stdout, encoding="utf-8")
    if proc.returncode != 0 and not allow_failure:
        tail = "\n".join(proc.stdout.splitlines()[-100:])
        raise RuntimeError(f"command exited {proc.returncode}; full output: {log}\n{tail}")
    return proc.stdout, proc.returncode


def parse_cargo_list(output: str, expected_integration_names: set[str]) -> tuple[list[tuple[str, str]], list[tuple[str, str]]]:
    current = "unknown target"
    all_tests: list[tuple[str, str]] = []
    groups: dict[str, list[tuple[str, str]]] = {}
    for line in output.splitlines():
        stripped = line.strip()
        if stripped.startswith("Running "):
            target, separator, executable = stripped.removeprefix("Running ").rpartition(" (")
            current = f"{target} [{Path(executable[:-1]).name}]" if separator and executable.endswith(")") else target
            continue
        if stripped.startswith("Doc-tests "):
            current = stripped
            continue
        match = LISTED_TEST.match(line)
        if not match:
            continue
        name = match.group(1).removeprefix("test ").strip()
        if not name:
            continue
        item = (current, name)
        all_tests.append(item)
        groups.setdefault(current, []).append(item)
    candidates = [(len({name for _, name in items} & expected_integration_names), items)
                  for target, items in groups.items() if "tests/tests.rs" in target]
    if not candidates:
        raise ValueError("Cargo output contained no tests/tests.rs target")
    candidates.sort(key=lambda candidate: candidate[0], reverse=True)
    overlap, integration = candidates[0]
    integration_names = {name for _, name in integration}
    missing = expected_integration_names - integration_names
    extra = integration_names - expected_integration_names
    if overlap < len(expected_integration_names) - 1 or extra or len(missing) > 1:
        sizes = sorted(len(items) for _, items in candidates)
        raise ValueError(f"Cargo integration target differs from the source inventory: overlap={overlap}/{len(expected_integration_names)}, missing={sorted(missing)}, extra={sorted(extra)}, candidate target sizes={sizes}")
    if len(all_tests) != len(set(all_tests)):
        raise ValueError("Cargo test listing contained duplicate target/test IDs")
    return all_tests, integration


def row_id(line: str) -> str | None:
    if not line.startswith("| `"):
        return None
    return line.split("|", 2)[1].strip().strip("`")


def coverage_section(keys: set[str]) -> list[str]:
    rows = [
        "## Rust unit/doc coverage map", "",
        "Every Cargo-enumerated Rust unit/doc ID below has a deterministic coverage key. Keys point to black-box CLI cases where the behavior is public; `internal-only` keys explain Rust-only APIs or implementation assertions that do not exist in the Goose CLI.",
        "The `Coverage: <key>` note on every Rust unit/doc row is checked by `make check-upstream-test-matrix`.", "",
        "| Coverage key | Goose CLI cases or internal-only reason |", "| --- | --- |",
    ]
    for key in sorted(keys):
        description = COVERAGE_DESCRIPTIONS.get(key)
        if description is None:
            raise ValueError(f"Rust unit/doc coverage key has no explanation: {key}")
        rows.append(f"| `{key}` | {description} |")
    return rows


def refresh_coverage_section(text: str) -> str:
    lines = text.splitlines()
    heading = "## Rust unit/doc coverage map"
    if heading not in lines:
        raise ValueError("matrix is missing the Rust unit/doc coverage map")
    heading_index = lines.index(heading)
    table_index = next(
        (index for index, line in enumerate(lines) if line.startswith("| Upstream test ID |")),
        None,
    )
    if table_index is None or table_index <= heading_index:
        raise ValueError("matrix is missing the upstream test table after its coverage map")
    keys: set[str] = set()
    for line in lines:
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None:
            raise ValueError("Rust unit/doc row has no test ID")
        keys.add(unit_doc_coverage_key(identifier))
    lines[heading_index:table_index] = [*coverage_section(keys), ""]
    return "\n".join(lines) + "\n"


def make_matrix(commit: str, integration: list[tuple[str, str]],
                runnable_integration: set[str], other: list[tuple[str, str]]) -> str:
    coverage_keys = {unit_doc_coverage_key(f"{target}::{name}") for target, name in other}
    rows = [
        "# Upstream ripgrep test-port matrix", "", f"Source commit: `{commit}`", "",
        f"Default upstream tests: {len(integration)} CLI integration source cases ({len(runnable_integration)} built on this Linux host) + {len(other)} compiled non-integration cases = {len(integration) + len(other)} source/listed cases.",
        f"Optional PCRE2 variants: {len(integration)} additional integration executions. Every variant is listed and run separately with the pinned upstream PCRE2 feature.",
        "Rust unit and doc tests are listed individually. Each is mapped below to Goose CLI behavior coverage or a specific Rust-only implementation assertion.",
        "Statuses: `pending`, `ported`, `expected-difference`, or `internal-only`. Every source case remains listed.", "",
    ]
    rows.extend(coverage_section(coverage_keys))
    rows.extend([
        "",
        "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |", "| --- | --- | --- | --- | --- | --- |",
    ])
    for path, name in integration:
        module_name = f"{Path(path).stem}::{name}"
        identifier = f"{path}::{name}"
        if module_name in runnable_integration:
            expected_difference = EXPECTED_INTEGRATION_DIFFERENCES.get(identifier)
            if expected_difference:
                rows.append(f"| `{identifier}` | CLI integration | expected-difference | not-run | not-run | {expected_difference} |")
            else:
                rows.append(f"| `{identifier}` | CLI integration | pending | not-run | not-run | |")
        else:
            rows.append(f"| `{path}::{name}` | CLI integration | pending | platform-gated | platform-gated | Requires 32-bit target; upstream source has `#[cfg(target_pointer_width = \"32\")]` |")
    for target, name in other:
        identifier = f"{target}::{name}"
        key = unit_doc_coverage_key(identifier)
        status = "internal-only" if key in INTERNAL_ONLY_COVERAGE else "pending"
        rows.append(f"| `{identifier}` | Rust unit/doc | {status} | not-run | not-applicable | Coverage: {key} |")
    for path, name in integration:
        rows.append(f"| `PCRE2::{path}::{name}` | Optional PCRE2 integration | pending | not-run | not-run | |")
    return "\n".join(rows) + "\n"


def create_matrix(ref: str, output: Path, scratch: Path, *, replace: bool = False) -> None:
    commit = resolve_commit(ref)
    integration = source_integration_tests(commit)
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    log = state_dir() / "upstream-cargo-test-list.log"
    output_text, exit_code = run_capture(["cargo", "test", "--workspace", "--", "--list"], cwd=source,
                                         env=cargo_env(scratch), log=log)
    if exit_code != 0:
        raise RuntimeError(f"Cargo test inventory failed; full output: {log}")
    source_names = {f"{Path(path).stem}::{name}" for path, name in integration}
    all_tests, cargo_integration = parse_cargo_list(output_text, source_names)
    other = [item for item in all_tests if item not in cargo_integration]
    if not other:
        raise ValueError("Cargo listed no non-integration upstream tests")
    runnable = {name for _, name in cargo_integration}
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists() and not replace:
        raise FileExistsError(f"refusing to replace existing matrix: {output}")
    staged = output.with_name(output.name + f".tmp.{os.getpid()}")
    try:
        staged.write_text(make_matrix(commit, integration, runnable, other), encoding="utf-8")
        os.replace(staged, output)
    finally:
        if staged.exists():
            staged.unlink()
    print(f"Created {output}: {len(runnable)} Linux integration + {len(integration)-len(runnable)} platform-gated + {len(other)} Rust unit/doc + {len(integration)} optional PCRE2 cases.")
    print(f"Cargo inventory log: {log}")


def check_matrix(ref: str, output: Path, scratch: Path) -> None:
    commit = resolve_commit(ref)
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{commit}`" not in text:
        raise ValueError(f"matrix source commit does not match {commit}")
    ids = [row_id(line) for line in text.splitlines()]
    ids = [item for item in ids if item is not None]
    if len(ids) != len(set(ids)):
        raise ValueError("matrix has duplicate test IDs")
    integration = source_integration_tests(commit)
    expected_cli = {f"{path}::{name}" for path, name in integration}
    actual_cli = {row_id(line) for line in text.splitlines() if "| CLI integration |" in line}
    pcre2 = {row_id(line) for line in text.splitlines() if "| Optional PCRE2 integration |" in line}
    if actual_cli != expected_cli:
        raise ValueError(f"CLI matrix mismatch: {len(expected_cli-actual_cli)} missing, {len(actual_cli-expected_cli)} extra")
    if len(pcre2) != len(integration):
        raise ValueError(f"expected {len(integration)} explicit PCRE2 cases, found {len(pcre2)}")
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    log = state_dir() / "upstream-cargo-test-list.log"
    cargo_output, exit_code = run_capture(["cargo", "test", "--workspace", "--", "--list"],
                                          cwd=source, env=cargo_env(scratch), log=log)
    if exit_code != 0:
        raise RuntimeError(f"Cargo test inventory check failed; full output: {log}")
    source_names = {f"{Path(path).stem}::{name}" for path, name in integration}
    all_tests, cargo_integration = parse_cargo_list(cargo_output, source_names)
    expected_other = {f"{target}::{name}" for target, name in all_tests if (target, name) not in cargo_integration}
    actual_other = {row_id(line) for line in text.splitlines() if "| Rust unit/doc |" in line}
    if actual_other != expected_other:
        raise ValueError(f"unit/doc matrix mismatch: {len(expected_other-actual_other)} missing, {len(actual_other-expected_other)} extra")
    if "## Rust unit/doc coverage map" not in text:
        raise ValueError("matrix is missing the Rust unit/doc coverage map")
    coverage_keys: set[str] = set()
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None:
            raise ValueError("Rust unit/doc row has no test ID")
        key = unit_doc_coverage_key(identifier)
        if key not in COVERAGE_DESCRIPTIONS:
            raise ValueError(f"Rust unit/doc test has no coverage explanation: {identifier}")
        parts = line.split("|")
        if parts[6].strip() != f"Coverage: {key}":
            raise ValueError(f"Rust unit/doc test is not mapped to {key}: {identifier}")
        expected_status = "internal-only" if key in INTERNAL_ONLY_COVERAGE else parts[3].strip()
        if key in INTERNAL_ONLY_COVERAGE and expected_status != parts[3].strip():
            raise ValueError(f"Rust-only test must be marked internal-only: {identifier}")
        coverage_keys.add(key)
    for key in coverage_keys:
        coverage_row = next((line for line in text.splitlines() if line.startswith(f"| `{key}` |")), None)
        if coverage_row is None:
            raise ValueError(f"coverage map has no explanation row for {key}")
        description = coverage_row.split("|", 2)[2].rsplit("|", 1)[0].strip()
        if description != COVERAGE_DESCRIPTIONS[key]:
            raise ValueError(f"coverage map description differs from the generator: {key}")
    print(f"Verified {len(expected_cli)} CLI, {len(pcre2)} PCRE2, and {len(expected_other)} Cargo unit/doc test IDs.")


def update_integration_results(
    output: Path, test_output: str, log: Path, role: str
) -> tuple[int, int, int, int]:
    results = {match.group(1): match.group(2) for line in test_output.splitlines()
               if (match := RESULT_TEST.match(line))}
    narrow_test = "f362_u64_to_narrow_usize_overflow"
    narrow_missing = not any(name.endswith(narrow_test) for name in results)
    lines = output.read_text(encoding="utf-8").splitlines()
    changed: list[str] = []
    passed = failed = expected_differences = 0
    for line in lines:
        identifier = row_id(line)
        if identifier is None or "| CLI integration |" not in line:
            changed.append(line)
            continue
        source_path, _, test_name = identifier.rpartition("::")
        name = f"{Path(source_path).stem}::{test_name}"
        result = results.get(name)
        parts = line.split("|")
        if result == "ok":
            passed += 1
            result_text = "pass"
            note = parts[6].strip() if parts[3].strip() == "expected-difference" else ""
        elif (
            result == "FAILED"
            and role == "gg"
            and parts[3].strip() == "expected-difference"
        ):
            expected_differences += 1
            result_text = "expected-difference"
            note = parts[6].strip()
        elif result == "FAILED":
            failed += 1
            result_text = "fail"
            note = f"See {log}"
        elif identifier == "tests/feature.rs::f362_u64_to_narrow_usize_overflow":
            changed.append(line)
            continue
        elif "| platform-gated |" in line:
            changed.append(line)
            continue
        else:
            result_text = "not-run"
            note = f"No result in this run; see {log}"
        if role == "gg" and result_text == "pass" and parts[3].strip() == "pending":
            parts[3] = " ported "
        result_index = 4 if role == "reference" else 5
        other_result_index = 5 if role == "reference" else 4
        if result_text == "pass" and parts[other_result_index].strip() == "fail":
            other_role = "gg" if role == "reference" else "reference"
            other_binary = "gg" if role == "reference" else "rg"
            note = parts[6].strip() or f"Other-side failure; see {state_dir() / f'upstream-integration-{other_role}-{other_binary}.log'}"
        parts[result_index] = f" {result_text} "
        parts[6] = f" {note} "
        changed.append("|".join(parts))
    total = sum(1 for line in lines if "| CLI integration |" in line)
    platform_gated = matrix_platform_gated_count(lines, role)
    narrow_result = matrix_narrow_result(lines, role)
    output.write_text("\n".join(changed) + "\n", encoding="utf-8")
    excluded_narrow = int(narrow_missing and narrow_result in ("pass", "fail"))
    not_run = max(
        0,
        total - platform_gated - passed - failed - expected_differences - excluded_narrow,
    )
    return passed, failed, expected_differences, not_run


def matrix_narrow_result(lines: list[str], role: str) -> str:
    identifier = "tests/feature.rs::f362_u64_to_narrow_usize_overflow"
    result_index = 4 if role == "reference" else 5
    for line in lines:
        if row_id(line) == identifier:
            return line.split("|")[result_index].strip()
    raise ValueError(f"matrix is missing 32-bit-only case {identifier}")


def matrix_platform_gated_count(lines: list[str], role: str) -> int:
    result_index = 4 if role == "reference" else 5
    return sum(1 for line in lines if "| CLI integration |" in line
               and line.split("|")[result_index].strip() == "platform-gated")


def update_narrow_test_result(output: Path, test_output: str, log: Path, role: str,
                              behavior_ok: bool, probe_note: str) -> str:
    identifier = "tests/feature.rs::f362_u64_to_narrow_usize_overflow"
    matching = [match for line in test_output.splitlines()
                if (match := RESULT_TEST.match(line)) and match.group(1).endswith("f362_u64_to_narrow_usize_overflow")]
    if len(matching) != 1:
        raise RuntimeError(f"expected exactly one 32-bit-only test result, found {len(matching)}; see {log}")
    result = "pass" if matching[0].group(2) == "ok" and behavior_ok else "fail"
    lines = output.read_text(encoding="utf-8").splitlines()
    changed: list[str] = []
    found = False
    result_index = 4 if role == "reference" else 5
    note = "" if result == "pass" else f"{probe_note}; see {log}"
    for line in lines:
        if row_id(line) == identifier:
            parts = line.split("|")
            if role == "gg" and result == "pass" and parts[3].strip() == "pending":
                parts[3] = " ported "
            parts[result_index] = f" {result} "
            parts[6] = f" {note} "
            changed.append("|".join(parts))
            found = True
        else:
            changed.append(line)
    if not found:
        raise ValueError(f"matrix is missing 32-bit-only case {identifier}")
    output.write_text("\n".join(changed) + "\n", encoding="utf-8")
    return result


def parse_workspace_results(test_output: str) -> dict[str, str]:
    current = "unknown target"
    results: dict[str, str] = {}
    for line in test_output.splitlines():
        stripped = line.strip()
        if stripped.startswith("Running "):
            target, separator, executable = stripped.removeprefix("Running ").rpartition(" (")
            current = f"{target} [{Path(executable[:-1]).name}]" if separator and executable.endswith(")") else target
            continue
        if stripped.startswith("Doc-tests "):
            current = stripped
            continue
        match = RESULT_TEST.match(line)
        if match:
            name = re.sub(r" - (?:should panic|compile)$", "", match.group(1))
            results[f"{current}::{name}"] = match.group(2)
    return results


def update_glob_port_results(output: Path, report: Path, expected_ids: set[str] | None = None) -> tuple[int, int, int]:
    data = json.loads(report.read_text(encoding="utf-8"))
    if data.get("upstream_commit") != DEFAULT_REF:
        raise ValueError("glob port results are not from the pinned ripgrep revision")
    results: dict[str, str] = {}
    for result in data.get("results", []):
        identifier = str(result["id"])
        if identifier in results:
            raise ValueError(f"duplicate upstream glob test result: {identifier}")
        status = str(result["status"])
        if status not in ("pass", "pass-with-option-note", "internal-only", "fail"):
            raise ValueError(f"invalid upstream glob test status for {identifier}: {status}")
        results[identifier] = status
    if expected_ids is not None and set(results) != expected_ids:
        raise ValueError(f"glob port result inventory mismatch: {len(expected_ids - set(results))} missing, {len(set(results) - expected_ids)} extra")
    lines = output.read_text(encoding="utf-8").splitlines()
    changed: list[str] = []
    matched: set[str] = set()
    ported = internal = failed = 0
    for line in lines:
        identifier = row_id(line)
        is_globset_test = (
            identifier is not None
            and "[globset-" in identifier
            and (
                "]::glob::tests::" in identifier
                or "]::tests::" in identifier
            )
        )
        if not is_globset_test:
            changed.append(line)
            continue
        test_name = identifier.rsplit("::", 1)[-1]
        status = results.get(test_name)
        if status is None:
            changed.append(line)
            continue
        matched.add(test_name)
        parts = line.split("|")
        key = "glob-internal-tests" if status == "internal-only" else "glob-filtering"
        if status in ("pass", "pass-with-option-note"):
            parts[3] = " ported "
            parts[4] = " pass "
            parts[5] = " pass "
            ported += 1
        elif status == "internal-only":
            parts[3] = " internal-only "
            parts[4] = " not-applicable "
            parts[5] = " not-applicable "
            internal += 1
        else:
            parts[3] = " pending "
            parts[4] = " fail "
            parts[5] = " fail "
            failed += 1
        parts[6] = f" Coverage: {key} "
        changed.append("|".join(parts))
    missing = set(results) - matched
    if missing:
        raise ValueError(f"glob port results have no Rust unit/doc rows: {sorted(missing)}")
    output.write_text("\n".join(changed) + "\n", encoding="utf-8")
    return ported, internal, failed


def update_glob_internal_test_results(
    output: Path, report: Path, *, expected_count: int = 102
) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")
    observed = {
        line.removeprefix("GLOBTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("GLOBTEST ")
    }
    target_rows: dict[str, str] = {}
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) != "glob-internal-tests":
            continue
        test_key = identifier if identifier.startswith("Doc-tests ") else identifier.rsplit("::", 1)[-1]
        target_rows[identifier] = test_key
    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} glob internal test rows, found {len(target_rows)}")
    if len(set(target_rows.values())) != expected_count:
        raise ValueError("glob internal test IDs are not unique by Goose result key")
    missing = set(target_rows.values()) - observed
    if missing:
        raise ValueError(f"glob internal Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")

    changed: list[str] = []
    updated = 0
    for line in text.splitlines():
        identifier = row_id(line)
        if identifier not in target_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: glob-internal-tests "
        changed.append("|".join(parts))
        updated += 1
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return updated


def ignore_internal_test_result_key(identifier: str) -> str:
    target, separator, name = identifier.partition("]::")
    if not separator:
        raise ValueError(f"unrecognized ignore unit/doc test ID: {identifier}")
    if "[ignore-" in target:
        suite, marker, case = name.partition("::tests::")
        if marker:
            return f"{suite}::{case}"
    if "gitignore_matched_path_or_any_parents_tests.rs" in target:
        return f"gitignore_matched_path_or_any_parents_tests::{name}"
    raise ValueError(f"ignore internal test has no Goose result key: {identifier}")


def update_ignore_internal_test_results(
    output: Path, report: Path, *, expected_count: int = 27
) -> tuple[int, int]:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    def observed(prefix: str) -> list[str]:
        return [
            line.removeprefix(prefix).strip()
            for line in report.read_text(encoding="utf-8").splitlines()
            if line.startswith(prefix)
        ]

    passed_rows = observed("IGNORETEST ")
    difference_rows = observed("IGNOREDIFF ")
    local_rows = observed("IGNORELOCALTEST ")
    if len(set(passed_rows)) != len(passed_rows) or len(set(difference_rows)) != len(difference_rows):
        raise ValueError("ignore internal Goose report contains duplicate test IDs")
    if len(set(local_rows)) != len(local_rows):
        raise ValueError("ignore internal Goose report contains duplicate Goose-only test IDs")
    unknown_local = sorted(set(local_rows) - IGNORE_INTERNAL_LOCAL_TESTS)
    if unknown_local:
        raise ValueError(f"unexpected Goose-only ignore test IDs: {unknown_local}")
    if set(passed_rows) & set(difference_rows):
        raise ValueError("ignore internal Goose test is both passing and an expected difference")

    target_rows: dict[str, str] = {}
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) != "ignore-internal-tests":
            continue
        test_key = ignore_internal_test_result_key(identifier)
        if test_key in target_rows:
            raise ValueError(f"duplicate ignore internal Goose result key: {test_key}")
        target_rows[test_key] = identifier

    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} ignore internal test rows, found {len(target_rows)}")
    expected_differences = IGNORE_INTERNAL_EXPECTED_DIFFERENCES & set(target_rows)
    if set(difference_rows) != expected_differences:
        raise ValueError(
            "ignore internal expected-difference IDs do not match the documented Goose API gaps: "
            f"expected {sorted(expected_differences)}, observed {sorted(set(difference_rows))}"
        )
    observed_ids = set(passed_rows) | set(difference_rows)
    missing = set(target_rows) - observed_ids
    if missing:
        raise ValueError(f"ignore internal Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")
    unknown = observed_ids - set(target_rows)
    if unknown:
        raise ValueError(f"ignore internal Goose report contains unknown upstream IDs: {sorted(unknown)}")

    differences = set(difference_rows)
    changed: list[str] = []
    ported = 0
    for line in text.splitlines():
        identifier = row_id(line)
        if identifier is None or identifier not in target_rows.values():
            changed.append(line)
            continue
        test_key = ignore_internal_test_result_key(identifier)
        parts = line.split("|")
        parts[3] = " expected-difference " if test_key in differences else " ported "
        parts[4] = " pass "
        parts[5] = " not-applicable " if test_key in differences else " pass "
        parts[6] = " Coverage: ignore-internal-tests "
        changed.append("|".join(parts))
        if test_key not in differences:
            ported += 1
    difference_count = len(differences)
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return ported, difference_count


def line_helper_internal_test_result_key(identifier: str) -> str:
    target, separator, name = identifier.partition("]::")
    if not separator or "[grep_searcher-" not in target or not name.startswith("lines::tests::"):
        raise ValueError(f"unrecognized line helper unit test ID: {identifier}")
    return f"lines::{name.removeprefix('lines::tests::')}"


def update_line_helper_internal_test_results(
    output: Path, report: Path, *, expected_count: int = 7
) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("LINETEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("LINETEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("line helper Goose report contains duplicate test IDs")

    target_rows: dict[str, str] = {}
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) != "line-helper-tests":
            continue
        test_key = line_helper_internal_test_result_key(identifier)
        if test_key in target_rows:
            raise ValueError(f"duplicate line helper Goose result key: {test_key}")
        target_rows[test_key] = identifier

    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} line helper test rows, found {len(target_rows)}")
    missing = set(target_rows) - set(observed)
    if missing:
        raise ValueError(f"line helper Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")
    unknown = set(observed) - set(target_rows)
    if unknown:
        raise ValueError(f"line helper Goose report contains unknown upstream IDs: {sorted(unknown)}")

    changed: list[str] = []
    for line in text.splitlines():
        identifier = row_id(line)
        if identifier not in target_rows.values():
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: line-helper-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def matcher_api_test_result_key(identifier: str) -> str:
    if identifier.startswith("Doc-tests grep_matcher::") and "Match (line 61)" in identifier:
        return identifier
    target, separator, name = identifier.partition("]::")
    if separator and "[grep_searcher-" in target and name.startswith("testutil::tests::empty_line"):
        return name
    if not separator or "tests/tests.rs " not in target or not name.startswith("test_matcher::"):
        raise ValueError(f"unrecognized Matcher API unit/doc test ID: {identifier}")
    return name


def update_matcher_api_test_results(
    output: Path, report: Path, *, expected_count: int = 17
) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("MATCHERTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("MATCHERTEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("Matcher API Goose report contains duplicate test IDs")

    target_rows: dict[str, str] = {}
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) not in {"matcher-api-tests", "test-helper"}:
            continue
        test_key = matcher_api_test_result_key(identifier)
        if test_key in target_rows:
            raise ValueError(f"duplicate Matcher API Goose result key: {test_key}")
        target_rows[test_key] = identifier

    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} Matcher API test rows, found {len(target_rows)}")
    missing = set(target_rows) - set(observed)
    if missing:
        raise ValueError(f"Matcher API Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")
    unknown = set(observed) - set(target_rows)
    if unknown:
        raise ValueError(f"Matcher API Goose report contains unknown upstream IDs: {sorted(unknown)}")

    changed: list[str] = []
    for line in text.splitlines():
        identifier = row_id(line)
        if identifier not in target_rows.values():
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = f" Coverage: {unit_doc_coverage_key(identifier)} "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_pcre2_wrapper_test_results(
    output: Path, report: Path, *, expected_count: int = 4
) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("PCRE2TEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("PCRE2TEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("PCRE2 wrapper Goose report contains duplicate test IDs")

    target_rows: dict[str, str] = {}
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) != "pcre2-wrapper":
            continue
        _, separator, test_key = identifier.partition("]::")
        if not separator:
            raise ValueError(f"unrecognized PCRE2 wrapper unit test ID: {identifier}")
        if test_key in target_rows:
            raise ValueError(f"duplicate PCRE2 wrapper Goose result key: {test_key}")
        target_rows[test_key] = identifier

    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} PCRE2 wrapper test rows, found {len(target_rows)}")
    missing = set(target_rows) - set(observed)
    if missing:
        raise ValueError(f"PCRE2 wrapper Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")
    unknown = set(observed) - set(target_rows)
    if unknown:
        raise ValueError(f"PCRE2 wrapper Goose report contains unknown upstream IDs: {sorted(unknown)}")

    changed: list[str] = []
    for line in text.splitlines():
        identifier = row_id(line)
        if identifier not in target_rows.values():
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: pcre2-wrapper "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_searcher_binary_test_results(
    output: Path, report: Path, *, expected_count: int = 9
) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("SEARCHBINARYTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("SEARCHBINARYTEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("searcher binary Goose report contains duplicate test IDs")

    target_rows: dict[str, str] = {}
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) != "searcher-binary-tests":
            continue
        _, separator, test_key = identifier.partition("]::")
        if not separator:
            raise ValueError(f"unrecognized searcher binary unit test ID: {identifier}")
        if test_key in target_rows:
            raise ValueError(f"duplicate searcher binary Goose result key: {test_key}")
        target_rows[test_key] = identifier

    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} searcher binary test rows, found {len(target_rows)}")
    missing = set(target_rows) - set(observed)
    if missing:
        raise ValueError(f"searcher binary Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")
    unknown = set(observed) - set(target_rows)
    if unknown:
        raise ValueError(f"searcher binary Goose report contains unknown upstream IDs: {sorted(unknown)}")

    changed: list[str] = []
    for line in text.splitlines():
        identifier = row_id(line)
        if identifier not in target_rows.values():
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: searcher-binary-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_searcher_error_internal_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    expected_report = [
        ("SEARCHERGLUETEST", "searcher::glue::tests::big_error_one_line"),
        ("SEARCHERGLUETEST", "searcher::glue::tests::big_error_multi_line"),
        ("SEARCHERCONFIGTEST", "searcher::tests::config_error_heap_limit"),
        ("SEARCHERCONFIGTEST", "searcher::tests::config_error_line_terminator"),
    ]
    observed: list[tuple[str, str]] = []
    for line in report.read_text(encoding="utf-8").splitlines():
        if line.startswith(("SEARCHERGLUETEST", "SEARCHERCONFIGTEST")):
            fields = line.split(maxsplit=1)
            observed.append((fields[0], fields[1].strip() if len(fields) == 2 else ""))
    if observed != expected_report:
        raise ValueError(
            "expected all four searcher glue/config Goose tests once and in runner order, "
            f"observed {observed}"
        )

    crate_prefix = "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::"
    expected_rows = {crate_prefix + identifier for _, identifier in expected_report}
    target_rows = [
        row_id(line)
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        and row_id(line) in expected_rows
        and unit_doc_coverage_key(row_id(line)) in {
            "searcher-glue-internals", "searcher-config-internals"
        }
    ]
    if len(target_rows) != len(expected_rows) or set(target_rows) != expected_rows:
        raise ValueError(
            "expected the four pinned searcher glue/config matrix rows exactly once, "
            f"found {target_rows}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in expected_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = f" Coverage: {unit_doc_coverage_key(row_id(line))} "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(expected_rows)


def update_file_type_api_test_results(
    output: Path, report: Path, *, expected_count: int = 1
) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("FILETYPETEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("FILETYPETEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("file type API Goose report contains duplicate test IDs")

    target_rows: dict[str, str] = {}
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) != "file-type-api-tests":
            continue
        _, separator, test_key = identifier.partition("]::")
        if not separator:
            raise ValueError(f"unrecognized file type API unit test ID: {identifier}")
        target_rows[test_key] = identifier

    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} file type API test rows, found {len(target_rows)}")
    missing = set(target_rows) - set(observed)
    if missing:
        raise ValueError(f"file type API Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")
    unknown = set(observed) - set(target_rows)
    if unknown:
        raise ValueError(f"file type API Goose report contains unknown upstream IDs: {sorted(unknown)}")

    changed: list[str] = []
    for line in text.splitlines():
        identifier = row_id(line)
        if identifier not in target_rows.values():
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: file-type-api-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_escape_api_test_results(
    output: Path, report: Path, *, expected_count: int = 16
) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("ESCAPETEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("ESCAPETEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("escape API Goose report contains duplicate test IDs")

    target_rows: set[str] = set()
    for line in text.splitlines():
        if "| Rust unit/doc |" not in line:
            continue
        identifier = row_id(line)
        if identifier is None or unit_doc_coverage_key(identifier) != "escape-api-tests":
            continue
        target_rows.add(identifier)

    if len(target_rows) != expected_count:
        raise ValueError(f"expected {expected_count} escape API test rows, found {len(target_rows)}")
    missing = target_rows - set(observed)
    if missing:
        raise ValueError(f"escape API Goose tests did not report {len(missing)} upstream IDs: {sorted(missing)}")
    unknown = set(observed) - target_rows
    if unknown:
        raise ValueError(f"escape API Goose report contains unknown upstream IDs: {sorted(unknown)}")

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in target_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: escape-api-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_printer_path_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("PRINTERPATHTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("PRINTERPATHTEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("printer path Goose report contains duplicate test IDs")

    target_rows = {
        identifier
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        if (identifier := row_id(line)) is not None
        and unit_doc_coverage_key(identifier) == "printer-path-escape-tests"
    }
    if len(target_rows) != 1:
        raise ValueError(f"expected one printer path test row, found {len(target_rows)}")
    missing = target_rows - set(observed)
    if missing:
        raise ValueError(f"printer path Goose tests did not report upstream IDs: {sorted(missing)}")
    unknown = set(observed) - target_rows
    if unknown:
        raise ValueError(f"printer path Goose report contains unknown upstream IDs: {sorted(unknown)}")

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in target_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: printer-path-escape-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_printer_number_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    observed = [
        line.removeprefix("PRINTERNUMBERTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("PRINTERNUMBERTEST ")
    ]
    if observed != ["custom_decimal_format"]:
        raise ValueError(
            "expected the decimal formatter Goose test exactly once, "
            f"observed {observed}"
        )

    target_rows = {
        identifier
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        if (identifier := row_id(line)) is not None
        and unit_doc_coverage_key(identifier) == "printer-number-tests"
    }
    expected = (
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::util::tests::custom_decimal_format"
    )
    if target_rows != {expected}:
        raise ValueError(
            "expected the pinned decimal formatter test row exactly once, "
            f"found {sorted(target_rows)}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) != expected:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: printer-number-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return 1


def update_printer_api_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    expected_report_ids = [
        "per_match_multi_line3",
        "count_path_field_separator",
        "path_terminator",
        "path_with_match_error",
        "path_without_match_error",
    ]
    observed = [
        line.removeprefix("PRINTERAPITEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("PRINTERAPITEST ")
    ]
    if observed != expected_report_ids:
        raise ValueError(
            "expected the five printer API Goose tests once and in runner order, "
            f"observed {observed}"
        )

    expected_rows = {
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::standard::tests::per_match_multi_line3",
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::standard::tests::path_terminator",
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::summary::tests::count_path_field_separator",
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::summary::tests::path_with_match_error",
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::summary::tests::path_without_match_error",
    }
    target_rows = [
        identifier
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        if (identifier := row_id(line)) is not None
        and unit_doc_coverage_key(identifier) == "printer-api-tests"
    ]
    if len(target_rows) != len(expected_rows) or set(target_rows) != expected_rows:
        raise ValueError(
            "expected the five pinned printer API test rows exactly once, "
            f"found {target_rows}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in expected_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: printer-api-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(expected_rows)


def update_regex_literal_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    fixture_path = repo_root() / "tests/data/upstream_regex_literal_cases.json"
    fixture = json.loads(fixture_path.read_text(encoding="utf-8"))
    expected_ids = [str(group["id"]) for group in fixture["groups"]]
    if len(expected_ids) != 14 or len(set(expected_ids)) != len(expected_ids):
        raise ValueError("regex literal fixture must contain the 14 unique pinned upstream groups")

    observed = [
        line.removeprefix("REGEXLITERALTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("REGEXLITERALTEST ")
    ]
    if observed != expected_ids:
        raise ValueError(
            "expected all 14 regex literal Goose tests once and in fixture order, "
            f"observed {observed}"
        )

    expected_rows = set(expected_ids)
    target_rows = [
        identifier
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        if (identifier := row_id(line)) is not None
        and unit_doc_coverage_key(identifier) == "regex-literal-internals"
    ]
    if len(target_rows) != len(expected_rows) or set(target_rows) != expected_rows:
        raise ValueError(
            "expected the 14 pinned regex literal matrix rows exactly once, "
            f"found {target_rows}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in expected_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: regex-literal-internals "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(expected_rows)


def update_regex_matcher_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    fixture_path = repo_root() / "tests/data/upstream_regex_matcher_cases.json"
    fixture = json.loads(fixture_path.read_text(encoding="utf-8"))
    expected_ids = [str(group["id"]) for group in fixture["groups"]]
    if len(expected_ids) != 5 or len(set(expected_ids)) != len(expected_ids):
        raise ValueError("regex matcher fixture must contain the five unique pinned upstream groups")

    observed = [
        line.removeprefix("REGEXMATCHERTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("REGEXMATCHERTEST ")
    ]
    if observed != expected_ids:
        raise ValueError(
            "expected all five regex matcher Goose tests once and in fixture order, "
            f"observed {observed}"
        )

    expected_rows = set(expected_ids)
    target_rows = [
        identifier
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        if (identifier := row_id(line)) is not None
        and unit_doc_coverage_key(identifier) == "regex-matcher-internals"
    ]
    if len(target_rows) != len(expected_rows) or set(target_rows) != expected_rows:
        raise ValueError(
            "expected the five pinned regex matcher matrix rows exactly once, "
            f"found {target_rows}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in expected_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: regex-matcher-internals "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(expected_rows)


def update_regex_ban_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    expected_report = ["various 18"]
    observed = [
        line.removeprefix("REGEXBANTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("REGEXBANTEST ")
    ]
    if observed != expected_report:
        raise ValueError(
            "expected the 18-assertion NUL-ban Goose test exactly once, "
            f"observed {observed}"
        )

    expected_row = (
        "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]"
        "::ban::tests::various"
    )
    target_rows = [
        identifier
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        if (identifier := row_id(line)) is not None
        and unit_doc_coverage_key(identifier) == "regex-ban-tests"
    ]
    if target_rows != [expected_row]:
        raise ValueError(
            "expected the pinned NUL-ban matrix row exactly once, "
            f"found {target_rows}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) != expected_row:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: regex-ban-tests "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return 1


def update_line_buffer_internal_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    crate_prefix = "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
    expected_report_ids = [
        f"line_buffer::tests::{name}"
        for name in (
            "buffer_zero_capacity",
            "buffer_small_capacity",
            "buffer_limited_capacity1",
            "buffer_limited_capacity2",
            "buffer_limited_capacity3",
            "buffer_binary_quit5",
            "buffer_binary_convert1",
            "buffer_binary_convert2",
            "buffer_binary_convert3",
            "buffer_binary_convert4",
            "replace",
        )
    ]
    observed = [
        line.removeprefix("LINEBUFFERTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("LINEBUFFERTEST ")
    ]
    if observed != expected_report_ids:
        raise ValueError(
            "expected all 11 line-buffer Goose tests once and in runner order, "
            f"observed {observed}"
        )

    expected_rows = {f"{crate_prefix}::{identifier}" for identifier in expected_report_ids}
    target_rows = [
        identifier
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        if (identifier := row_id(line)) is not None
        and unit_doc_coverage_key(identifier) == "line-buffer-internals"
    ]
    if len(target_rows) != len(expected_rows) or set(target_rows) != expected_rows:
        raise ValueError(
            "expected the 11 pinned line-buffer matrix rows exactly once, "
            f"found {target_rows}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in expected_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: line-buffer-internals "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(expected_rows)


def update_json_printer_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    expected = "unittests src/lib.rs [grep_printer-022e0d01467e35ce]::json::tests::always_begin_end_no_match"
    observed = [
        line.removeprefix("JSONTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("JSONTEST ")
    ]
    if observed != ["always_begin_end_no_match"]:
        raise ValueError(f"expected the JSON printer Goose test exactly once, observed {observed}")

    target_rows = {
        row_id(line)
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        and row_id(line) == expected
        and unit_doc_coverage_key(expected) == "json-printer-internals"
    }
    if len(target_rows) != 1:
        raise ValueError(f"expected one JSON always-begin-end upstream test row, found {len(target_rows)}")

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in target_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = " Coverage: json-printer-internals "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_cli_flag_test_results(output: Path, report: Path) -> int:
    text = output.read_text(encoding="utf-8")
    if f"Source commit: `{DEFAULT_REF}`" not in text:
        raise ValueError("matrix does not use the pinned ripgrep revision")

    expected_names = {
        name.rsplit("::", 1)[-1]
        for name in CLI_COMPLETION_FLAG_TESTS | CLI_FLAG_METADATA_TESTS
    }
    observed = [
        line.removeprefix("FLAGTEST ").strip()
        for line in report.read_text(encoding="utf-8").splitlines()
        if line.startswith("FLAGTEST ")
    ]
    if len(set(observed)) != len(observed):
        raise ValueError("CLI flag Goose report contains duplicate test IDs")
    missing = expected_names - set(observed)
    if missing:
        raise ValueError(f"CLI flag Goose tests did not report upstream IDs: {sorted(missing)}")
    unknown = set(observed) - expected_names
    if unknown:
        raise ValueError(f"CLI flag Goose report contains unknown upstream IDs: {sorted(unknown)}")

    expected_rows = {
        f"unittests crates/core/main.rs [rg-adec4f15ac163288]::{name}"
        for name in CLI_COMPLETION_FLAG_TESTS | CLI_FLAG_METADATA_TESTS
    }
    target_rows = {
        row_id(line)
        for line in text.splitlines()
        if "| Rust unit/doc |" in line
        and row_id(line) is not None
        and unit_doc_coverage_key(row_id(line))
        in ("cli-completion-option-tests", "cli-option-metadata-tests")
    }
    if target_rows != expected_rows:
        raise ValueError(
            f"CLI flag metadata matrix rows differ from the pinned set: "
            f"{sorted(target_rows ^ expected_rows)}"
        )

    changed: list[str] = []
    for line in text.splitlines():
        if row_id(line) not in target_rows:
            changed.append(line)
            continue
        parts = line.split("|")
        parts[3] = " ported "
        parts[4] = " pass "
        parts[5] = " pass "
        parts[6] = f" Coverage: {unit_doc_coverage_key(row_id(line))} "
        changed.append("|".join(parts))
    output.write_text(refresh_coverage_section("\n".join(changed) + "\n"), encoding="utf-8")
    return len(target_rows)


def update_unit_doc_results(output: Path, test_output: str, log: Path) -> tuple[int, int, int, set[str]]:
    results = parse_workspace_results(test_output)
    lines = output.read_text(encoding="utf-8").splitlines()
    if "## Rust unit/doc coverage map" not in lines:
        table_index = next((index for index, line in enumerate(lines) if line.startswith("| Upstream test ID |")), None)
        if table_index is None:
            raise ValueError("matrix is missing its upstream test table")
        unit_ids = [row_id(line) for line in lines if "| Rust unit/doc |" in line]
        keys = {unit_doc_coverage_key(identifier) for identifier in unit_ids if identifier is not None}
        lines[table_index:table_index] = ["", *coverage_section(keys), ""]
    expected = {row_id(line) for line in lines if "| Rust unit/doc |" in line}
    expected.discard(None)
    passed = failed = ignored = 0
    missing: set[str] = set()
    changed: list[str] = []
    for line in lines:
        if "| Rust unit/doc |" not in line:
            changed.append(line)
            continue
        identifier = row_id(line)
        result = results.get(identifier or "")
        key = unit_doc_coverage_key(identifier or "")
        if result == "ok":
            result_text = "pass"
            note = f"Coverage: {key}"
            passed += 1
        elif result == "FAILED":
            result_text = "fail"
            note = f"Coverage: {key}; reference failure; see {log}"
            failed += 1
        elif result == "ignored":
            result_text = "ignored"
            note = f"Coverage: {key}; Cargo reported ignored despite --include-ignored"
            ignored += 1
        else:
            result_text = "not-run"
            note = f"Coverage: {key}; no result in this run; see {log}"
            if identifier is not None:
                missing.add(identifier)
        parts = line.split("|")
        if key in INTERNAL_ONLY_COVERAGE:
            parts[3] = " internal-only "
        elif parts[3].strip() not in ("ported", "expected-difference", "internal-only"):
            parts[3] = " pending "
        parts[4] = f" {result_text} "
        parts[6] = f" {note} "
        changed.append("|".join(parts))
    output.write_text("\n".join(changed) + "\n", encoding="utf-8")
    extra = {identifier for identifier in results if identifier not in expected
             and not identifier.startswith("tests/tests.rs ")}
    return passed, failed, ignored, missing | extra


def probe_narrow_overflow(binary: Path, env: dict[str, str]) -> tuple[bool, str, str]:
    with tempfile.TemporaryDirectory(prefix="narrow-overflow-", dir=env["TMPDIR"]) as directory:
        root = Path(directory)
        (root / "foo").write_bytes(b"x" * 1_000_000)
        result = subprocess.run(
            [str(binary), "--path-separator", "/", "--dfa-size-limit", "34359738368M", "--files"],
            cwd=root, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    expected_error = "size is too big" in result.stderr.lower()
    if expected_error and result.returncode != 0:
        note = f"overflow probe exit={result.returncode}, expected diagnostic present"
    elif "unsupported option: --path-separator" in result.stderr:
        note = "probe blocked because --path-separator is unsupported"
    elif "unsupported option: --dfa-size-limit" in result.stderr:
        note = "probe blocked because --dfa-size-limit is unsupported"
    elif "cannot reserve data stack address space" in result.stderr:
        note = "probe blocked by Goose 32-bit data-stack reservation"
    else:
        note = f"overflow probe exit={result.returncode}, expected diagnostic missing"
    return result.returncode != 0 and expected_error, note, result.stderr


def probe_ignore_behavior(binary: Path, env: dict[str, str]) -> tuple[str, tuple[int, str], tuple[int, str], tuple[int, str]]:
    version = subprocess.run([str(binary), "--version"], cwd=env["TMPDIR"], env=env,
                             text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=True).stdout.splitlines()[0]
    with tempfile.TemporaryDirectory(prefix="probe-", dir=env["TMPDIR"]) as directory:
        root = Path(directory)
        (root / ".gitignore").write_text("foo\n", encoding="utf-8")
        (root / "foo").write_text("", encoding="utf-8")
        (root / "bar").write_text("", encoding="utf-8")
        common = [str(binary), "--path-separator", "/", "--sort", "path", "--files"]
        default = subprocess.run(common, cwd=root, env=env, text=True, stdout=subprocess.PIPE,
                                 stderr=subprocess.PIPE, check=False)
        required = subprocess.run(common + ["--require-git"], cwd=root, env=env, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
        optional = subprocess.run(common + ["--no-require-git"], cwd=root, env=env, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
        default_result = (default.returncode, default.stdout)
        required_result = (required.returncode, required.stdout)
        optional_result = (optional.returncode, optional.stdout)
    return version, default_result, required_result, optional_result


def run_integration(ref: str, binary: Path, output: Path, scratch: Path, role: str) -> None:
    commit = resolve_commit(ref)
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    binary = binary.expanduser().resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise ValueError(f"test binary is missing or not executable: {binary}")
    log = state_dir() / f"upstream-integration-{role}-{binary.name}.log"
    env = cargo_env(scratch)
    env["GRIPGREP_TEST_BINARY"] = str(binary)
    env.pop("RIPGREP_CONFIG_PATH", None)
    version, default_probe, required_probe, optional_probe = probe_ignore_behavior(binary, env)
    print(f"{role} binary: {version}")
    print(f"Ignore probe default: {default_probe}")
    print(f"Ignore probe --require-git: {required_probe}")
    print(f"Ignore probe --no-require-git: {optional_probe}")
    expected_default = (0, "bar\nfoo\n")
    expected_optional = (0, "bar\n")
    if role == "reference" and (default_probe != expected_default or required_probe != expected_default or optional_probe != expected_optional):
        raise RuntimeError("upstream reference probe did not match the isolated fixture expectations")
    started = time.monotonic()
    output_text, exit_code = run_capture(["cargo", "test", "--package", "ripgrep", "--test", "integration", "--", "--test-threads=1"],
                                         cwd=source, env=env, log=log, allow_failure=True)
    elapsed = time.monotonic() - started
    with log.open("a", encoding="utf-8") as stream:
        stream.write(f"\nMeasured elapsed time: {elapsed:.3f} seconds; exit={exit_code}.\n")
    passed, failed, expected_differences, not_run = update_integration_results(
        output, output_text, log, role
    )
    platform_gated = matrix_platform_gated_count(output.read_text(encoding="utf-8").splitlines(), role)
    print(f"{role} integration result against {binary}: {passed} passed, {expected_differences} expected differences, {failed} failed, {not_run} runnable not reported, {platform_gated} platform-gated; elapsed {elapsed:.3f}s.")
    print(f"Full test log: {log}")
    narrow_reported = any((match := RESULT_TEST.match(line)) and match.group(1).endswith("f362_u64_to_narrow_usize_overflow")
                          for line in output_text.splitlines())
    narrow_previously_run = matrix_narrow_result(output.read_text(encoding="utf-8").splitlines(), role) in ("pass", "fail")
    excluded_narrow = int(not narrow_reported and narrow_previously_run)
    expected_failure_only = role == "gg" and expected_differences > 0 and failed == 0 and not_run == 0
    if (
        (exit_code != 0 and not expected_failure_only)
        or passed + failed + expected_differences + not_run
        != INTEGRATION_COUNT - platform_gated - excluded_narrow
        or failed
        or not_run
    ):
        raise RuntimeError(f"expected every Linux-buildable integration case to report a result")


def update_pcre2_integration_results(output: Path, test_output: str, log: Path,
                                     role: str) -> tuple[int, int, int]:
    results = {match.group(1): match.group(2) for line in test_output.splitlines()
               if (match := RESULT_TEST.match(line))}
    lines = output.read_text(encoding="utf-8").splitlines()
    changed: list[str] = []
    passed = failed = not_run = 0
    result_index = 4 if role == "reference" else 5
    other_result_index = 5 if role == "reference" else 4
    for line in lines:
        identifier = row_id(line)
        if identifier is None or "| Optional PCRE2 integration |" not in line:
            changed.append(line)
            continue
        source_id = identifier.removeprefix("PCRE2::")
        source_path, _, test_name = source_id.rpartition("::")
        test_id = f"{Path(source_path).stem}::{test_name}"
        result = results.get(test_id)
        if result == "ok":
            passed += 1
            result_text = "pass"
            note = ""
        elif result == "FAILED":
            failed += 1
            result_text = "fail"
            note = f"See {log}"
        elif test_name == "f362_u64_to_narrow_usize_overflow":
            result_text = "platform-gated"
            note = "Requires a 32-bit target"
        else:
            not_run += 1
            result_text = "not-run"
            note = f"No PCRE2 result in this run; see {log}"
        parts = line.split("|")
        parts[result_index] = f" {result_text} "
        if result == "ok" and role == "gg" and parts[other_result_index].strip() == "pass":
            if parts[3].strip() == "pending":
                parts[3] = " ported "
            note = ""
        elif result_text in ("fail", "not-run"):
            if parts[6].strip():
                note = f"{parts[6].strip()}; {note}"
        parts[6] = f" {note} "
        changed.append("|".join(parts))
    output.write_text("\n".join(changed) + "\n", encoding="utf-8")
    return passed, failed, not_run


def run_pcre2_integration(ref: str, binary: Path, output: Path, scratch: Path,
                          role: str) -> None:
    commit = resolve_commit(ref)
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    env = cargo_env(scratch)
    if role == "reference":
        build_log = state_dir() / "upstream-pcre2-reference-build.log"
        started = time.monotonic()
        _, build_status = run_capture(
            ["cargo", "build", "--package", "ripgrep", "--features", "pcre2", "--bin", "rg"],
            cwd=source, env=env, log=build_log)
        binary = Path(env["CARGO_TARGET_DIR"]) / "debug" / "rg"
        print(f"Built pinned PCRE2 reference in {time.monotonic() - started:.3f}s; log: {build_log}")
        if build_status != 0:
            raise RuntimeError(f"pinned PCRE2 reference build failed; full output: {build_log}")
    binary = binary.expanduser().resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise ValueError(f"test binary is missing or not executable: {binary}")
    log = state_dir() / f"upstream-pcre2-integration-{role}-{binary.name}.log"
    env["GRIPGREP_TEST_BINARY"] = str(binary)
    env.pop("RIPGREP_CONFIG_PATH", None)
    started = time.monotonic()
    test_output, exit_code = run_capture(
        ["cargo", "test", "--package", "ripgrep", "--test", "integration",
         "--features", "pcre2", "--", "--test-threads=1"],
        cwd=source, env=env, log=log, allow_failure=True)
    elapsed = time.monotonic() - started
    with log.open("a", encoding="utf-8") as stream:
        stream.write(f"\nMeasured elapsed time: {elapsed:.3f} seconds; exit={exit_code}.\n")
    passed, failed, not_run = update_pcre2_integration_results(output, test_output, log, role)
    print(f"{role} PCRE2 integration result against {binary}: {passed} passed, {failed} failed, {not_run} not reported; elapsed {elapsed:.3f}s.")
    print(f"Full test log: {log}")
    expected = INTEGRATION_COUNT - 1  # f362_u64_to_narrow_usize_overflow is 32-bit only.
    if exit_code != 0 or passed + failed + not_run != expected or failed or not_run:
        raise RuntimeError("expected every Linux-buildable PCRE2 integration case to report a result")


def update_pcre2_narrow_test_result(output: Path, test_output: str, log: Path,
                                    role: str, behavior_ok: bool,
                                    probe_note: str) -> str:
    identifier = "PCRE2::tests/feature.rs::f362_u64_to_narrow_usize_overflow"
    matching = [match for line in test_output.splitlines()
                if (match := RESULT_TEST.match(line))
                and match.group(1).endswith("f362_u64_to_narrow_usize_overflow")]
    if len(matching) != 1:
        raise RuntimeError(f"expected exactly one PCRE2 32-bit-only test result, found {len(matching)}; see {log}")
    result = "pass" if matching[0].group(2) == "ok" and behavior_ok else "fail"
    lines = output.read_text(encoding="utf-8").splitlines()
    changed: list[str] = []
    found = False
    result_index = 4 if role == "reference" else 5
    other_result_index = 5 if role == "reference" else 4
    note = "" if result == "pass" else f"{probe_note}; see {log}"
    for line in lines:
        if row_id(line) == identifier:
            parts = line.split("|")
            if role == "gg" and result == "pass" and parts[other_result_index].strip() == "pass":
                if parts[3].strip() == "pending":
                    parts[3] = " ported "
            parts[result_index] = f" {result} "
            parts[6] = f" {note} "
            changed.append("|".join(parts))
            found = True
        else:
            changed.append(line)
    if not found:
        raise ValueError(f"matrix is missing PCRE2 32-bit-only case {identifier}")
    output.write_text("\n".join(changed) + "\n", encoding="utf-8")
    return result


def run_pcre2_narrow_integration(ref: str, binary: Path, output: Path,
                                 scratch: Path, role: str) -> None:
    commit = resolve_commit(ref)
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    install_rust_target("i686-unknown-linux-gnu")
    env = cargo_env(scratch)
    if role == "reference":
        build_log = state_dir() / "upstream-pcre2-build-reference-i686.log"
        build_started = time.monotonic()
        build_output, build_exit = run_capture(
            ["cargo", "build", "--target", "i686-unknown-linux-gnu", "--package", "ripgrep",
             "--features", "pcre2", "--bin", "rg"],
            cwd=source, env=env, log=build_log, allow_failure=True)
        build_elapsed = time.monotonic() - build_started
        with build_log.open("a", encoding="utf-8") as stream:
            stream.write(f"\nMeasured elapsed time: {build_elapsed:.3f} seconds; exit={build_exit}.\n")
        if build_exit != 0:
            tail = "\n".join(build_output.splitlines()[-100:])
            raise RuntimeError(f"32-bit PCRE2 reference build failed; full output: {build_log}\n{tail}")
        print(f"Built 32-bit PCRE2 reference in {build_elapsed:.3f}s; log: {build_log}")
        binary = scratch / "cargo-target/i686-unknown-linux-gnu/debug/rg"
    else:
        binary = binary.expanduser().resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise ValueError(f"test binary is missing or not executable: {binary}")
    log = state_dir() / f"upstream-pcre2-integration-32-{role}-{binary.name}.log"
    env["GRIPGREP_TEST_BINARY"] = str(binary)
    env.pop("RIPGREP_CONFIG_PATH", None)
    behavior_ok, probe_note, probe_stderr = probe_narrow_overflow(binary, env)
    command = ["cargo", "test", "--target", "i686-unknown-linux-gnu", "--package", "ripgrep",
               "--test", "integration", "--features", "pcre2",
               "f362_u64_to_narrow_usize_overflow", "--", "--test-threads=1"]
    started = time.monotonic()
    test_output, exit_code = run_capture(command, cwd=source, env=env, log=log, allow_failure=True)
    elapsed = time.monotonic() - started
    with log.open("a", encoding="utf-8") as stream:
        stream.write(f"\nBehavior probe: {probe_note}; stderr={probe_stderr!r}\n")
        stream.write(f"Measured elapsed time: {elapsed:.3f} seconds; exit={exit_code}.\n")
    result = update_pcre2_narrow_test_result(output, test_output, log, role, behavior_ok, probe_note)
    print(f"{role} 32-bit PCRE2-only case: {result}; {probe_note}; elapsed {elapsed:.3f}s; binary {binary}.")
    print(f"Full test log: {log}")
    if exit_code != 0 or result != "pass":
        raise RuntimeError("expected the 32-bit-only PCRE2 integration case to pass")


def run_narrow_integration(ref: str, binary: Path, output: Path, scratch: Path, role: str) -> None:
    commit = resolve_commit(ref)
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    install_rust_target("i686-unknown-linux-gnu")
    env = cargo_env(scratch)
    if role == "reference":
        build_log = state_dir() / "upstream-build-reference-i686.log"
        build_started = time.monotonic()
        build_output, build_exit = run_capture(
            ["cargo", "build", "--target", "i686-unknown-linux-gnu", "--package", "ripgrep", "--bin", "rg"],
            cwd=source, env=env, log=build_log, allow_failure=True)
        build_elapsed = time.monotonic() - build_started
        with build_log.open("a", encoding="utf-8") as stream:
            stream.write(f"\nMeasured elapsed time: {build_elapsed:.3f} seconds; exit={build_exit}.\n")
        if build_exit != 0:
            tail = "\n".join(build_output.splitlines()[-100:])
            raise RuntimeError(f"32-bit upstream reference build failed; full output: {build_log}\n{tail}")
        print(f"Built 32-bit upstream reference in {build_elapsed:.3f}s; log: {build_log}")
        binary = scratch / "cargo-target/i686-unknown-linux-gnu/debug/rg"
    else:
        binary = binary.expanduser().resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise ValueError(f"test binary is missing or not executable: {binary}")
    log = state_dir() / f"upstream-integration-32-{role}-{binary.name}.log"
    env["GRIPGREP_TEST_BINARY"] = str(binary)
    env.pop("RIPGREP_CONFIG_PATH", None)
    behavior_ok, probe_note, probe_stderr = probe_narrow_overflow(binary, env)
    command = ["cargo", "test", "--target", "i686-unknown-linux-gnu", "--package", "ripgrep", "--test", "integration",
               "f362_u64_to_narrow_usize_overflow", "--", "--test-threads=1"]
    started = time.monotonic()
    test_output, exit_code = run_capture(command, cwd=source, env=env, log=log, allow_failure=True)
    elapsed = time.monotonic() - started
    with log.open("a", encoding="utf-8") as stream:
        stream.write(f"\nBehavior probe: {probe_note}; stderr={probe_stderr!r}\n")
        stream.write(f"Measured elapsed time: {elapsed:.3f} seconds; exit={exit_code}.\n")
    result = update_narrow_test_result(output, test_output, log, role, behavior_ok, probe_note)
    print(f"{role} 32-bit-only case: {result}; {probe_note}; elapsed {elapsed:.3f}s; binary {binary}.")
    print(f"Full test log: {log}")
    if exit_code != 0 or result != "pass":
        raise RuntimeError("expected the 32-bit-only upstream integration case to pass")


def run_workspace_test(ref: str, output: Path, scratch: Path) -> None:
    commit = resolve_commit(ref)
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    env = cargo_env(scratch)
    log = state_dir() / "upstream-workspace-tests.log"
    command = ["cargo", "test", "--workspace", "--", "--include-ignored", "--test-threads=1"]
    started = time.monotonic()
    test_output, exit_code = run_capture(command, cwd=source, env=env, log=log, allow_failure=True)
    elapsed = time.monotonic() - started
    with log.open("a", encoding="utf-8") as stream:
        stream.write(f"\nMeasured elapsed time: {elapsed:.3f} seconds; exit={exit_code}.\n")
    unit_passed, unit_failed, unit_ignored, unit_missing = update_unit_doc_results(output, test_output, log)
    cli_passed, cli_failed, cli_expected_differences, cli_missing = update_integration_results(
        output, test_output, log, "reference"
    )
    platform_gated = matrix_platform_gated_count(output.read_text(encoding="utf-8").splitlines(), "reference")
    cli_reported = cli_passed + cli_failed + cli_expected_differences + cli_missing
    narrow_reported = any((match := RESULT_TEST.match(line)) and match.group(1).endswith("f362_u64_to_narrow_usize_overflow")
                          for line in test_output.splitlines())
    excluded_narrow = int(not narrow_reported and matrix_narrow_result(output.read_text(encoding="utf-8").splitlines(), "reference") in ("pass", "fail"))
    expected_cli = INTEGRATION_COUNT - platform_gated - excluded_narrow
    print(f"Workspace tests: Rust unit/doc {unit_passed} passed, {unit_failed} failed, {unit_ignored} ignored, {len(unit_missing)} ID mismatches; CLI {cli_passed} passed, {cli_expected_differences} expected differences, {cli_failed} failed, {cli_missing} missing, {platform_gated} platform-gated; elapsed {elapsed:.3f}s.")
    print(f"Full test log: {log}")
    if unit_missing or unit_passed + unit_failed + unit_ignored != 1006 or cli_reported != expected_cli:
        raise RuntimeError("workspace test output did not account for every inventoried test ID")
    if exit_code != 0:
        raise RuntimeError(f"pinned upstream workspace suite exited {exit_code}; see {log}")


def plan_clean(scratch: Path) -> None:
    if scratch.exists() and not (scratch / "UPSTREAM_COMMIT").is_file():
        raise ValueError(f"refusing to inspect unowned scratch directory: {scratch}")
    if scratch.exists():
        size = sum(p.stat().st_size for p in scratch.rglob("*") if p.is_file())
        print(f"Reviewed task-owned scratch directory: {scratch} ({size} bytes of files)")
        for child in sorted(scratch.iterdir()):
            kind = "directory" if child.is_dir() else "file"
            print(f"{kind}: {child}")
    else:
        print(f"Scratch directory is absent: {scratch}")
    temp_dir = Path("/dev/shm") / f"{scratch.name}-temp"
    if temp_dir.exists():
        marker = temp_dir / "UPSTREAM_COMMIT"
        if not marker.is_file() or (scratch.exists() and marker.read_text(encoding="utf-8").strip() != (scratch / "UPSTREAM_COMMIT").read_text(encoding="utf-8").strip()):
            raise ValueError(f"refusing to inspect unverified test temporary directory: {temp_dir}")
        size = sum(p.stat().st_size for p in temp_dir.rglob("*") if p.is_file())
        print(f"Reviewed test temporary directory: {temp_dir} ({size} bytes of files)")
        for child in sorted(temp_dir.iterdir()):
            kind = "directory" if child.is_dir() else "file"
            print(f"{kind}: {child}")


def clean(scratch: Path) -> None:
    if scratch.exists() and not (scratch / "UPSTREAM_COMMIT").is_file():
        raise ValueError(f"refusing to remove unowned scratch directory: {scratch}")
    temp_dir = Path("/dev/shm") / f"{scratch.name}-temp"
    if temp_dir.exists():
        if not (temp_dir / "UPSTREAM_COMMIT").is_file():
            raise ValueError(f"refusing to remove unowned test temporary directory: {temp_dir}")
        if scratch.exists() and (temp_dir / "UPSTREAM_COMMIT").read_text(encoding="utf-8").strip() != (scratch / "UPSTREAM_COMMIT").read_text(encoding="utf-8").strip():
            raise ValueError(f"test temporary directory belongs to another upstream commit: {temp_dir}")
        shutil.rmtree(temp_dir)
        print(f"Removed reviewed task-owned test temporary directory: {temp_dir}")
    if scratch.exists():
        shutil.rmtree(scratch)
        print(f"Removed reviewed task-owned scratch: {scratch}")
    else:
        print(f"Already absent: {scratch}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("create", "refresh", "check", "integration", "integration-pcre2", "integration-32", "integration-pcre2-32", "workspace-test", "record-glob-port-cases", "record-glob-internal-tests", "record-ignore-internal-tests", "record-line-helper-internal-tests", "record-matcher-api-tests", "record-pcre2-wrapper-tests", "record-searcher-binary-tests", "record-searcher-error-internal-tests", "record-file-type-api-tests", "record-escape-api-tests", "record-printer-path-tests", "record-printer-number-tests", "record-printer-api-tests", "record-regex-literal-tests", "record-regex-matcher-tests", "record-regex-ban-tests", "record-line-buffer-internal-tests", "record-json-printer-tests", "record-cli-flag-tests", "install-toolchain", "plan-clean", "clean"))
    parser.add_argument("--ref", default=DEFAULT_REF)
    parser.add_argument("--rust-version", default=UPSTREAM_RUST)
    parser.add_argument("--output", default="UPSTREAM_TEST_MATRIX.md")
    parser.add_argument("--binary", default="build/gg")
    parser.add_argument("--report", default="build/upstream_globset_results.json")
    parser.add_argument("--role", choices=("reference", "gg"), default="gg")
    parser.add_argument("--scratch", default=DEFAULT_SCRATCH)
    args = parser.parse_args()
    output = Path(args.output).expanduser()
    if not output.is_absolute():
        output = repo_root() / output
    scratch = scratch_root(args.scratch)

    if args.mode in ("create", "refresh"):
        create_matrix(args.ref, output, scratch, replace=args.mode == "refresh")
    elif args.mode == "check":
        check_matrix(args.ref, output, scratch)
    elif args.mode == "integration":
        run_integration(args.ref, Path(args.binary), output, scratch, args.role)
    elif args.mode == "integration-pcre2":
        run_pcre2_integration(args.ref, Path(args.binary), output, scratch, args.role)
    elif args.mode == "integration-32":
        run_narrow_integration(args.ref, Path(args.binary), output, scratch, args.role)
    elif args.mode == "integration-pcre2-32":
        run_pcre2_narrow_integration(args.ref, Path(args.binary), output, scratch, args.role)
    elif args.mode == "workspace-test":
        run_workspace_test(args.ref, output, scratch)
    elif args.mode == "record-glob-port-cases":
        fixture = json.loads((repo_root() / "tests/data/upstream_globset_cases.json").read_text(encoding="utf-8"))
        expected_ids = {str(case["id"]) for case in fixture["cases"]}
        ported, internal, failed = update_glob_port_results(output, Path(args.report).expanduser(), expected_ids)
        print(f"Recorded globset cases: {ported} ported, {internal} API-only, {failed} failed.")
    elif args.mode == "record-glob-internal-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("glob internal results can only be recorded for the pinned ripgrep revision")
        ported = update_glob_internal_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose glob internal tests: {ported} ported and passing.")
    elif args.mode == "record-ignore-internal-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("ignore internal results can only be recorded for the pinned ripgrep revision")
        ported, differences = update_ignore_internal_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose ignore internal tests: {ported} ported and passing, {differences} expected differences.")
    elif args.mode == "record-line-helper-internal-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("line helper results can only be recorded for the pinned ripgrep revision")
        ported = update_line_helper_internal_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose line helper tests: {ported} ported and passing.")
    elif args.mode == "record-matcher-api-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("Matcher API results can only be recorded for the pinned ripgrep revision")
        ported = update_matcher_api_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose Matcher API tests: {ported} ported and passing.")
    elif args.mode == "record-pcre2-wrapper-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("PCRE2 wrapper results can only be recorded for the pinned ripgrep revision")
        ported = update_pcre2_wrapper_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose PCRE2 wrapper tests: {ported} ported and passing.")
    elif args.mode == "record-searcher-binary-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("searcher binary results can only be recorded for the pinned ripgrep revision")
        ported = update_searcher_binary_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose searcher binary tests: {ported} ported and passing.")
    elif args.mode == "record-searcher-error-internal-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("searcher error results can only be recorded for the pinned ripgrep revision")
        ported = update_searcher_error_internal_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose searcher glue/config tests: {ported} ported and passing.")
    elif args.mode == "record-file-type-api-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("file type API results can only be recorded for the pinned ripgrep revision")
        ported = update_file_type_api_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose file type API tests: {ported} ported and passing.")
    elif args.mode == "record-escape-api-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("escape API results can only be recorded for the pinned ripgrep revision")
        ported = update_escape_api_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose escape API tests: {ported} ported and passing.")
    elif args.mode == "record-printer-path-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("printer path results can only be recorded for the pinned ripgrep revision")
        ported = update_printer_path_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose printer path tests: {ported} ported and passing.")
    elif args.mode == "record-printer-number-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("printer number results can only be recorded for the pinned ripgrep revision")
        ported = update_printer_number_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose printer number tests: {ported} ported and passing.")
    elif args.mode == "record-printer-api-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("printer API results can only be recorded for the pinned ripgrep revision")
        ported = update_printer_api_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose printer API tests: {ported} ported and passing.")
    elif args.mode == "record-regex-literal-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("regex literal results can only be recorded for the pinned ripgrep revision")
        ported = update_regex_literal_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose regex literal tests: {ported} ported and passing.")
    elif args.mode == "record-regex-matcher-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("regex matcher results can only be recorded for the pinned ripgrep revision")
        ported = update_regex_matcher_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose regex matcher tests: {ported} ported and passing.")
    elif args.mode == "record-regex-ban-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("regex ban results can only be recorded for the pinned ripgrep revision")
        ported = update_regex_ban_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose regex NUL-ban tests: {ported} ported and passing.")
    elif args.mode == "record-line-buffer-internal-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("line-buffer results can only be recorded for the pinned ripgrep revision")
        ported = update_line_buffer_internal_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose line-buffer tests: {ported} ported and passing.")
    elif args.mode == "record-json-printer-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("JSON printer results can only be recorded for the pinned ripgrep revision")
        ported = update_json_printer_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose JSON printer tests: {ported} ported and passing.")
    elif args.mode == "record-cli-flag-tests":
        if args.ref != DEFAULT_REF:
            raise ValueError("CLI flag results can only be recorded for the pinned ripgrep revision")
        ported = update_cli_flag_test_results(output, Path(args.report).expanduser())
        print(f"Recorded Goose CLI flag tests: {ported} ported and passing.")
    elif args.mode == "install-toolchain":
        install_toolchain(args.rust_version)
    elif args.mode == "plan-clean":
        plan_clean(scratch)
    else:
        clean(scratch)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, subprocess.CalledProcessError, RuntimeError, ValueError) as error:
        print(f"upstream test matrix: {error}", file=sys.stderr)
        sys.exit(1)
