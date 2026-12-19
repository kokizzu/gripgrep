#!/usr/bin/env python3

import sys
import json
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import scripts.upstream_test_matrix as matrix_module
from scripts.upstream_test_matrix import (
    DEFAULT_REF,
    is_codec_bootstrap_scratch,
    coverage_section,
    make_matrix,
    unit_doc_coverage_key,
    update_glob_internal_test_results,
    update_glob_port_results,
    update_ignore_internal_test_results,
    update_line_helper_internal_test_results,
    update_line_buffer_internal_test_results,
    update_matcher_api_test_results,
    update_pcre2_wrapper_test_results,
    update_searcher_binary_test_results,
    update_file_type_api_test_results,
    update_escape_api_test_results,
    update_printer_path_test_results,
    update_printer_number_test_results,
    update_printer_api_test_results,
    update_regex_literal_test_results,
    update_cli_flag_test_results,
    update_searcher_error_internal_test_results,
    update_integration_results,
    update_narrow_test_result,
    update_pcre2_integration_results,
    update_pcre2_narrow_test_result,
    update_unit_doc_results,
)


TEST_ID = "tests/feature.rs::f362_u64_to_narrow_usize_overflow"


class CodecBootstrapScratchTests(unittest.TestCase):
    def test_accepts_only_the_codec_target_outputs(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-upstream-tests-") as temporary:
            scratch = Path(temporary)
            codec_bin = scratch / "codec-bin"
            codec_bin.mkdir()
            (codec_bin / "brotli").touch()
            (codec_bin / "lz4").touch()
            self.assertTrue(is_codec_bootstrap_scratch(scratch))

    def test_rejects_unrelated_scratch_contents(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-upstream-tests-") as temporary:
            scratch = Path(temporary)
            codec_bin = scratch / "codec-bin"
            codec_bin.mkdir()
            (codec_bin / "brotli").touch()
            (scratch / "unrelated.txt").touch()
            self.assertFalse(is_codec_bootstrap_scratch(scratch))


class NarrowTestResultTests(unittest.TestCase):
    def run_update(self, result: str, behavior_ok: bool) -> str:
        with tempfile.TemporaryDirectory(prefix="gripgrep-matrix-test-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            matrix.write_text(
                f"| `{TEST_ID}` | CLI integration | pending | pass | pass |  |\n",
                encoding="utf-8",
            )
            output = f"test feature::f362_u64_to_narrow_usize_overflow ... {result}\n"
            status = update_narrow_test_result(
                matrix, output, Path(temporary) / "test.log", "gg", behavior_ok, "probe"
            )
            self.assertEqual(status, "pass" if result == "ok" and behavior_ok else "fail")
            return matrix.read_text(encoding="utf-8")

    def test_success_marks_the_case_ported(self) -> None:
        matrix = self.run_update("ok", True)
        self.assertIn("| CLI integration | ported | pass | pass |", matrix)

    def test_failure_keeps_the_case_pending(self) -> None:
        matrix = self.run_update("FAILED", False)
        self.assertIn("| CLI integration | pending | pass | fail |", matrix)


class ExpectedDifferenceIntegrationResultTests(unittest.TestCase):
    test_id = "tests/feature.rs::f362_exceeds_regex_size_limit"

    def test_broad_nonzero_assertion_does_not_erase_known_behavior_difference(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-integration-matrix-test-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            matrix.write_text(
                f"| `{self.test_id}` | CLI integration | expected-difference | pass | not-run | Goose has fixed regex compiler limits. |\n"
                f"| `tests/feature.rs::f362_u64_to_narrow_usize_overflow` | CLI integration | ported | platform-gated | platform-gated | Requires 32-bit target. |\n",
                encoding="utf-8",
            )
            output = "test feature::f362_exceeds_regex_size_limit ... ok\n"
            result = update_integration_results(
                matrix, output, Path(temporary) / "gg.log", "gg"
            )
            self.assertEqual(result, (1, 0, 0, 0))
            updated = matrix.read_text(encoding="utf-8")
            self.assertIn(
                "| CLI integration | expected-difference | pass | pass |",
                updated,
            )
            self.assertIn("Goose has fixed regex compiler limits.", updated)

    def test_known_goose_difference_is_recorded_without_failing_the_suite(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-integration-matrix-test-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            matrix.write_text(
                f"| `{self.test_id}` | CLI integration | expected-difference | pass | not-run | Goose has fixed regex compiler limits. |\n"
                f"| `tests/feature.rs::f362_u64_to_narrow_usize_overflow` | CLI integration | ported | platform-gated | platform-gated | Requires 32-bit target. |\n",
                encoding="utf-8",
            )
            output = "test feature::f362_exceeds_regex_size_limit ... FAILED\n"
            result = update_integration_results(
                matrix, output, Path(temporary) / "gg.log", "gg"
            )
            self.assertEqual(result, (0, 0, 1, 0))
            updated = matrix.read_text(encoding="utf-8")
            self.assertIn(
                "| CLI integration | expected-difference | pass | expected-difference |",
                updated,
            )
            self.assertIn("Goose has fixed regex compiler limits.", updated)

    def test_matrix_generation_preserves_known_expected_difference(self) -> None:
        generated = make_matrix(
            "fixture",
            [("tests/feature.rs", "f362_exceeds_regex_size_limit")],
            {"feature::f362_exceeds_regex_size_limit"},
            [],
        )
        self.assertIn(
            "| `tests/feature.rs::f362_exceeds_regex_size_limit` | CLI integration | expected-difference | not-run | not-run |",
            generated,
        )
        self.assertIn("no configurable regex-size limit", generated)


class CliFlagMetadataCoverageTests(unittest.TestCase):
    target = "unittests crates/core/main.rs [rg-adec4f15ac163288]"
    ported_names = (
        "longs_all_ascii_alphanumeric",
        "longs_no_duplicates",
        "shorts_all_ascii_alphanumeric",
        "shorts_no_duplicates",
    )
    metadata_names = (
        "available_shorts",
        "choices_ascii_alphanumeric",
        "non_switches_have_variable_names",
        "switches_have_no_choices",
    )

    def test_flag_tests_map_to_goose_completion_or_metadata_checks(self) -> None:
        for name in self.ported_names:
            with self.subTest(name=name):
                identifier = f"{self.target}::flags::defs::tests::{name}"
                self.assertEqual(unit_doc_coverage_key(identifier), "cli-completion-option-tests")
        for name in self.metadata_names:
            with self.subTest(name=name):
                identifier = f"{self.target}::flags::defs::tests::{name}"
                self.assertEqual(
                    unit_doc_coverage_key(identifier), "cli-option-metadata-tests"
                )

    def test_matrix_generation_classifies_each_flag_metadata_group(self) -> None:
        generated = make_matrix(
            "fixture",
            [],
            set(),
            [(self.target, f"flags::defs::tests::{name}") for name in self.ported_names + self.metadata_names],
        )
        self.assertIn(
            "| Rust unit/doc | pending | not-run | not-applicable | Coverage: cli-completion-option-tests |",
            generated,
        )
        self.assertIn(
            "| Rust unit/doc | pending | not-run | not-applicable | Coverage: cli-option-metadata-tests |",
            generated,
        )

    def test_reference_results_leave_metadata_cases_pending_until_goose_passes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            identifier = f"{self.target}::flags::defs::tests::{self.metadata_names[0]}"
            matrix.write_text(
                "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |\n"
                "| --- | --- | --- | --- | --- | --- |\n"
                f"| {chr(96)}{identifier}{chr(96)} | Rust unit/doc | pending | not-run | not-run | Coverage: cli-option-metadata-tests |\n",
                encoding="utf-8",
            )
            output = (
                "Running unittests crates/core/main.rs (rg-adec4f15ac163288)\n"
                "test flags::defs::tests::available_shorts ... ok\n"
            )
            update_unit_doc_results(matrix, output, root / "test.log")
            self.assertIn(
                "| Rust unit/doc | pending | pass | not-run | Coverage: cli-option-metadata-tests |",
                matrix.read_text(encoding="utf-8"),
            )

    def test_cli_flag_results_require_and_record_all_eight_upstream_ids(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            all_names = self.ported_names + self.metadata_names
            identifiers = [f"{self.target}::flags::defs::tests::{name}" for name in all_names]
            matrix.write_text(
                make_matrix(DEFAULT_REF, [], set(), [(self.target, name) for name in (
                    f"flags::defs::tests::{name}" for name in self.ported_names
                )] + [(self.target, f"flags::defs::tests::{name}") for name in self.metadata_names]),
                encoding="utf-8",
            )
            report = root / "flags.log"
            report.write_text("".join(f"FLAGTEST {name}\n" for name in all_names), encoding="utf-8")
            self.assertEqual(update_cli_flag_test_results(matrix, report), len(all_names))
            contents = matrix.read_text(encoding="utf-8")
            for identifier in identifiers:
                name = identifier.rsplit("::", 1)[-1]
                coverage = "cli-option-metadata-tests" if name in self.metadata_names else "cli-completion-option-tests"
                self.assertIn(
                    f"| `{identifier}` | Rust unit/doc | ported | pass | pass | Coverage: {coverage} |",
                    contents,
                )

    def test_cli_flag_results_reject_missing_metadata_test(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            all_names = self.ported_names + self.metadata_names
            matrix.write_text(
                make_matrix(DEFAULT_REF, [], set(), [(self.target, f"flags::defs::tests::{name}") for name in all_names]),
                encoding="utf-8",
            )
            report = root / "flags.log"
            report.write_text("".join(f"FLAGTEST {name}\n" for name in all_names[:-1]), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report upstream IDs"):
                update_cli_flag_test_results(matrix, report)


class Pcre2IntegrationResultTests(unittest.TestCase):
    test_id = "PCRE2::tests/feature.rs::f1155_auto_hybrid_regex"

    def test_marks_case_ported_only_after_reference_and_goose_pass(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-pcre2-matrix-test-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            matrix.write_text(
                f"| `{self.test_id}` | Optional PCRE2 integration | pending | not-run | not-run |  |\n",
                encoding="utf-8",
            )
            output = "test feature::f1155_auto_hybrid_regex ... ok\n"
            self.assertEqual(
                update_pcre2_integration_results(matrix, output, Path(temporary) / "reference.log", "reference"),
                (1, 0, 0),
            )
            self.assertIn("| Optional PCRE2 integration | pending | pass | not-run |", matrix.read_text(encoding="utf-8"))
            self.assertEqual(
                update_pcre2_integration_results(matrix, output, Path(temporary) / "gg.log", "gg"),
                (1, 0, 0),
            )
            self.assertIn("| Optional PCRE2 integration | ported | pass | pass |", matrix.read_text(encoding="utf-8"))

    def test_keeps_a_failed_case_pending_with_a_log_reference(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-pcre2-matrix-test-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            matrix.write_text(
                f"| `{self.test_id}` | Optional PCRE2 integration | pending | pass | not-run |  |\n",
                encoding="utf-8",
            )
            log = Path(temporary) / "gg.log"
            result = update_pcre2_integration_results(
                matrix, "test feature::f1155_auto_hybrid_regex ... FAILED\n", log, "gg")
            self.assertEqual(result, (0, 1, 0))
            contents = matrix.read_text(encoding="utf-8")
            self.assertIn("| Optional PCRE2 integration | pending | pass | fail |", contents)
            self.assertIn(str(log), contents)

    def test_marks_32_bit_pcre2_case_ported_after_both_sides_pass(self) -> None:
        test_id = "PCRE2::tests/feature.rs::f362_u64_to_narrow_usize_overflow"
        with tempfile.TemporaryDirectory(prefix="gripgrep-pcre2-matrix-test-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            matrix.write_text(
                f"| `{test_id}` | Optional PCRE2 integration | pending | platform-gated | platform-gated | Requires a 32-bit target |\n",
                encoding="utf-8",
            )
            output = "test feature::f362_u64_to_narrow_usize_overflow ... ok\n"
            self.assertEqual(
                update_pcre2_narrow_test_result(matrix, output, Path(temporary) / "reference.log", "reference", True, "probe"),
                "pass",
            )
            self.assertEqual(
                update_pcre2_narrow_test_result(matrix, output, Path(temporary) / "gg.log", "gg", True, "probe"),
                "pass",
            )
            self.assertIn("| Optional PCRE2 integration | ported | pass | pass |", matrix.read_text(encoding="utf-8"))


class GlobPortResultTests(unittest.TestCase):
    def test_records_cli_and_api_only_cases(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-glob-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            matrix.write_text(
                "\n".join((
                    "| `unittests src/lib.rs [globset-test]::glob::tests::match1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |",
                    "| `unittests src/lib.rs [globset-test]::glob::tests::matchpat3` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |",
                )) + "\n",
                encoding="utf-8",
            )
            report = root / "results.json"
            report.write_text(json.dumps({
                "upstream_commit": "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f",
                "results": [
                    {"id": "match1", "status": "pass"},
                    {"id": "matchpat3", "status": "internal-only"},
                ],
            }), encoding="utf-8")
            self.assertEqual(update_glob_port_results(matrix, report), (1, 1, 0))
            result = matrix.read_text(encoding="utf-8")
            self.assertIn("| Rust unit/doc | ported | pass |", result)
            self.assertIn("| Rust unit/doc | internal-only | not-applicable |", result)
            self.assertIn("Coverage: glob-internal-tests", result)

    def test_keeps_failing_glob_case_pending(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-glob-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            matrix.write_text(
                "| `unittests src/lib.rs [globset-test]::glob::tests::match1` | Rust unit/doc | pending | pass | not-applicable | Coverage: glob-filtering |\n",
                encoding="utf-8",
            )
            report = root / "results.json"
            report.write_text(json.dumps({
                "upstream_commit": "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f",
                "results": [{"id": "match1", "status": "fail"}],
            }), encoding="utf-8")
            self.assertEqual(update_glob_port_results(matrix, report), (0, 0, 1))
            self.assertIn("| Rust unit/doc | pending | fail |", matrix.read_text(encoding="utf-8"))


class GlobInternalTestResultTests(unittest.TestCase):
    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        rows = [
            "| `unittests src/lib.rs [globset-test]::glob::tests::extract_basename1` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-internals |",
            "| `Doc-tests globset::crates/globset/src/lib.rs - (line 34)` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: glob-api-internals |",
            "| `unittests src/lib.rs [globset-test]::glob::tests::literal1` | Rust unit/doc | ported | pass | pass | Coverage: glob-filtering |",
        ]
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"glob-internal-tests", "glob-filtering"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            *rows,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_only_observed_glob_internal_rows_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-glob-internal-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text(
                "GLOBTEST extract_basename1\n"
                "GLOBTEST Doc-tests globset::crates/globset/src/lib.rs - (line 34)\n",
                encoding="utf-8",
            )
            self.assertEqual(update_glob_internal_test_results(matrix, report, expected_count=2), 2)
            result = matrix.read_text(encoding="utf-8")
            self.assertIn("| Rust unit/doc | ported | pass | pass | Coverage: glob-internal-tests |", result)
            self.assertIn("| Rust unit/doc | ported | pass | pass | Coverage: glob-filtering |", result)
            self.assertIn("| `glob-internal-tests` |", result)
            self.assertNotIn("| `glob-api-internals` |", result)
            self.assertNotIn("| `glob-internals` |", result)

    def test_missing_goose_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-glob-internal-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("GLOBTEST extract_basename1\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 1 upstream IDs"):
                update_glob_internal_test_results(matrix, report, expected_count=2)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)

    def test_rejects_a_matrix_for_a_different_upstream_revision(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-glob-internal-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            matrix.write_text(matrix.read_text(encoding="utf-8").replace(
                "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f", "other-revision"
            ), encoding="utf-8")
            report = root / "internal.log"
            report.write_text("", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "pinned ripgrep revision"):
                update_glob_internal_test_results(matrix, report, expected_count=2)


class IgnoreInternalTestResultTests(unittest.TestCase):
    def test_records_all_goose_ignore_internal_cases(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-ignore-internal-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            rows = [
                "| `unittests src/lib.rs [ignore-test]::gitignore::tests::root_directory` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-api-internals |",
                "| `unittests src/lib.rs [ignore-test]::incremental::tests::depth_limits` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-api-internals |",
                "| `unittests src/lib.rs [ignore-test]::walk::tests::panic_in_parallel` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-api-internals |",
                "| `unittests src/lib.rs [ignore-test]::walk::tests::panic_in_parallel_builder` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-api-internals |",
            ]
            matrix.write_text("\n".join((
                "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
                *coverage_section({"ignore-api-internals", "ignore-internal-tests"}), "",
                "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
                "| --- | --- | --- | --- | --- | --- |",
                *rows,
            )) + "\n", encoding="utf-8")
            report = root / "internal.log"
            report.write_text(
                "IGNORETEST gitignore::root_directory\n"
                "IGNORETEST incremental::depth_limits\n"
                "IGNORETEST walk::panic_in_parallel\n"
                "IGNORETEST walk::panic_in_parallel_builder\n"
                "IGNORELOCALTEST walk::directory_entries_sorted_and_byte_safe\n",
                encoding="utf-8",
            )
            self.assertEqual(update_ignore_internal_test_results(matrix, report, expected_count=4), (4, 0))
            result = matrix.read_text(encoding="utf-8")
            self.assertEqual(result.count("| Rust unit/doc | ported | pass | pass | Coverage: ignore-internal-tests |"), 4)
            self.assertNotIn("expected-difference | pass | not-applicable | Coverage: ignore-internal-tests", result)
            self.assertNotIn("| `ignore-api-internals` |", result)

    def test_records_parallel_worker_failure_and_join_ports(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-ignore-panic-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            matrix.write_text("\n".join((
                "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
                *coverage_section({"ignore-internal-tests"}), "",
                "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
                "| --- | --- | --- | --- | --- | --- |",
                "| `unittests src/lib.rs [ignore-test]::walk::tests::panic_in_parallel` | Rust unit/doc | expected-difference | pass | not-applicable | Coverage: ignore-internal-tests |",
                "| `unittests src/lib.rs [ignore-test]::walk::tests::panic_in_parallel_builder` | Rust unit/doc | expected-difference | pass | not-applicable | Coverage: ignore-internal-tests |",
            )) + "\n", encoding="utf-8")
            report = root / "internal.log"
            report.write_text(
                "IGNORETEST walk::panic_in_parallel\n"
                "IGNORETEST walk::panic_in_parallel_builder\n",
                encoding="utf-8",
            )
            self.assertEqual(update_ignore_internal_test_results(matrix, report, expected_count=2), (2, 0))
            result = matrix.read_text(encoding="utf-8")
            self.assertEqual(
                result.count("| Rust unit/doc | ported | pass | pass | Coverage: ignore-internal-tests |"),
                2,
            )

    def test_rejects_unknown_local_ignore_test_report_ids(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-ignore-local-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            matrix.write_text("\n".join((
                "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
                *coverage_section({"ignore-internal-tests"}), "",
                "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
                "| --- | --- | --- | --- | --- | --- |",
                "| `unittests src/lib.rs [ignore-test]::gitignore::tests::root_directory` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-internal-tests |",
            )) + "\n", encoding="utf-8")
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text(
                "IGNORETEST gitignore::root_directory\n"
                "IGNORELOCALTEST walk::unknown_local_case\n",
                encoding="utf-8",
            )
            with self.assertRaisesRegex(ValueError, "unexpected Goose-only ignore test IDs"):
                update_ignore_internal_test_results(matrix, report, expected_count=1)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)

    def test_missing_ignore_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-ignore-internal-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            matrix.write_text("\n".join((
                "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
                "| `unittests src/lib.rs [ignore-test]::gitignore::tests::root_directory` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: ignore-api-internals |",
            )) + "\n", encoding="utf-8")
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 1 upstream IDs"):
                update_ignore_internal_test_results(matrix, report, expected_count=1)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class LineHelperInternalTestResultTests(unittest.TestCase):
    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        rows = [
            "| `unittests src/lib.rs [grep_searcher-test]::lines::tests::line_count` | Rust unit/doc | pending | not-run | not-run | Coverage: line-helper-tests |",
            "| `unittests src/lib.rs [grep_searcher-test]::lines::tests::line_step_advance_to` | Rust unit/doc | pending | not-run | not-run | Coverage: line-helper-tests |",
        ]
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"line-helper-tests"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            *rows,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_only_reported_line_helper_rows_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-line-helper-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text(
                "LINETEST lines::line_count\n"
                "LINETEST lines::line_step_advance_to\n",
                encoding="utf-8",
            )
            self.assertEqual(update_line_helper_internal_test_results(matrix, report, expected_count=2), 2)
            result = matrix.read_text(encoding="utf-8")
            self.assertEqual(result.count("| Rust unit/doc | ported | pass | pass | Coverage: line-helper-tests |"), 2)

    def test_missing_line_helper_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-line-helper-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("LINETEST lines::line_count\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 1 upstream IDs"):
                update_line_helper_internal_test_results(matrix, report, expected_count=2)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class MatcherAPITestResultTests(unittest.TestCase):
    EMPTY_LINE_NAMES = (
        "empty_line1",
        "empty_line2",
        "empty_line3",
        "empty_line4",
        "empty_line5",
        "empty_line6",
    )

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        rows = [
            "| `tests/tests.rs [integration-test]::test_matcher::find` | Rust unit/doc | pending | not-run | not-run | Coverage: matcher-api-tests |",
            "| `Doc-tests grep_matcher::crates/matcher/src/lib.rs - Match (line 61)` | Rust unit/doc | pending | not-run | not-run | Coverage: matcher-api-tests |",
            *[
                f"| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::testutil::tests::{name}` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: test-helper |"
                for name in self.EMPTY_LINE_NAMES
            ],
        ]
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"matcher-api-tests", "test-helper"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            *rows,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_reported_matcher_api_rows_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-matcher-api-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text(
                "MATCHERTEST test_matcher::find\n"
                "MATCHERTEST Doc-tests grep_matcher::crates/matcher/src/lib.rs - Match (line 61)\n"
                + "".join(f"MATCHERTEST testutil::tests::{name}\n" for name in self.EMPTY_LINE_NAMES),
                encoding="utf-8",
            )
            self.assertEqual(update_matcher_api_test_results(matrix, report, expected_count=8), 8)
            result = matrix.read_text(encoding="utf-8")
            self.assertEqual(result.count("| Rust unit/doc | ported | pass | pass | Coverage: matcher-api-tests |"), 2)
            self.assertEqual(result.count("| Rust unit/doc | ported | pass | pass | Coverage: test-helper |"), 6)

    def test_missing_matcher_api_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-matcher-api-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("MATCHERTEST test_matcher::find\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 7 upstream IDs"):
                update_matcher_api_test_results(matrix, report, expected_count=8)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class Pcre2WrapperTestResultTests(unittest.TestCase):
    TEST_NAMES = (
        "candidate_lines",
        "case_smart",
        "line_terminator_crlf",
        "word",
    )

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        rows = [
            f"| `unittests src/lib.rs [grep_pcre2-52f8db70ffced31f]::matcher::tests::{name}` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: pcre2-wrapper |"
            for name in self.TEST_NAMES
        ]
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"pcre2-wrapper"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            *rows,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_all_reported_pcre2_wrapper_rows_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-pcre2-wrapper-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text("".join(
                f"PCRE2TEST matcher::tests::{name}\n" for name in self.TEST_NAMES
            ), encoding="utf-8")
            self.assertEqual(update_pcre2_wrapper_test_results(matrix, report), 4)
            result = matrix.read_text(encoding="utf-8")
            self.assertEqual(
                result.count("| Rust unit/doc | ported | pass | pass | Coverage: pcre2-wrapper |"),
                4,
            )

    def test_missing_pcre2_wrapper_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-pcre2-wrapper-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("PCRE2TEST matcher::tests::word\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 3 upstream IDs"):
                update_pcre2_wrapper_test_results(matrix, report)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class SearcherBinaryTestResultTests(unittest.TestCase):
    TEST_IDS = (
        "searcher::glue::tests::binary1",
        "searcher::glue::tests::binary2",
        "searcher::glue::tests::binary3",
        "searcher::glue::tests::binary4",
        "line_buffer::tests::buffer_binary_none",
        "line_buffer::tests::buffer_binary_quit1",
        "line_buffer::tests::buffer_binary_quit2",
        "line_buffer::tests::buffer_binary_quit3",
        "line_buffer::tests::buffer_binary_quit4",
    )

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        rows = [
            f"| `unittests src/lib.rs [grep_searcher-50d0e799f360a88f]::{test_id}` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: searcher-binary-tests |"
            for test_id in self.TEST_IDS
        ]
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"searcher-binary-tests"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            *rows,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_reported_searcher_binary_rows_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-searcher-binary-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text("".join(
                f"SEARCHBINARYTEST {test_id}\n" for test_id in self.TEST_IDS
            ), encoding="utf-8")
            self.assertEqual(update_searcher_binary_test_results(matrix, report), 9)
            result = matrix.read_text(encoding="utf-8")
            self.assertEqual(
                result.count("| Rust unit/doc | ported | pass | pass | Coverage: searcher-binary-tests |"),
                9,
            )

    def test_missing_searcher_binary_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-searcher-binary-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("SEARCHBINARYTEST searcher::glue::tests::binary2\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 8 upstream IDs"):
                update_searcher_binary_test_results(matrix, report)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class SearcherErrorInternalTestResultsTests(unittest.TestCase):
    crate_prefix = "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
    report = (
        ("SEARCHERGLUETEST", "searcher::glue::tests::big_error_one_line"),
        ("SEARCHERGLUETEST", "searcher::glue::tests::big_error_multi_line"),
        ("SEARCHERCONFIGTEST", "searcher::tests::config_error_heap_limit"),
        ("SEARCHERCONFIGTEST", "searcher::tests::config_error_line_terminator"),
    )

    def make_matrix(self, path: Path) -> None:
        test_ids = [identifier for _, identifier in self.report]
        path.write_text(
            make_matrix(DEFAULT_REF, [], set(), [(self.crate_prefix, name) for name in test_ids]),
            encoding="utf-8",
        )

    def test_all_four_searcher_errors_map_to_their_specific_coverage(self) -> None:
        for prefix, identifier in self.report:
            with self.subTest(identifier=identifier):
                expected = (
                    "searcher-glue-internals"
                    if prefix == "SEARCHERGLUETEST"
                    else "searcher-config-internals"
                )
                self.assertEqual(
                    unit_doc_coverage_key(self.crate_prefix + "::" + identifier), expected
                )

    def test_recorder_marks_all_four_searcher_errors_ported_and_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-searcher-error-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "searcher-errors.log"
            self.make_matrix(matrix)
            report.write_text(
                "".join(f"{prefix} {identifier}\n" for prefix, identifier in self.report),
                encoding="utf-8",
            )
            self.assertEqual(update_searcher_error_internal_test_results(matrix, report), 4)
            contents = matrix.read_text(encoding="utf-8")
            self.assertEqual(
                contents.count("| Rust unit/doc | ported | pass | pass | Coverage: searcher-glue-internals |"),
                2,
            )
            self.assertEqual(
                contents.count("| Rust unit/doc | ported | pass | pass | Coverage: searcher-config-internals |"),
                2,
            )

    def test_recorder_rejects_missing_duplicate_extra_or_reordered_results(self) -> None:
        reports = (
            self.report[:-1],
            (*self.report, self.report[0]),
            (*self.report, ("SEARCHERGLUETEST", "searcher::glue::tests::unexpected")),
            (self.report[1], self.report[0], *self.report[2:]),
        )
        for rows in reports:
            with self.subTest(rows=rows):
                with tempfile.TemporaryDirectory(prefix="gripgrep-searcher-error-matrix-") as temporary:
                    root = Path(temporary)
                    matrix = root / "matrix.md"
                    report = root / "searcher-errors.log"
                    self.make_matrix(matrix)
                    before = matrix.read_text(encoding="utf-8")
                    report.write_text(
                        "".join(f"{prefix} {identifier}\n" for prefix, identifier in rows),
                        encoding="utf-8",
                    )
                    with self.assertRaises(ValueError):
                        update_searcher_error_internal_test_results(matrix, report)
                    self.assertEqual(matrix.read_text(encoding="utf-8"), before)

    def test_recorder_rejects_missing_or_duplicate_matrix_rows(self) -> None:
        for duplicate in (False, True):
            with self.subTest(duplicate=duplicate):
                with tempfile.TemporaryDirectory(prefix="gripgrep-searcher-error-matrix-") as temporary:
                    root = Path(temporary)
                    matrix = root / "matrix.md"
                    report = root / "searcher-errors.log"
                    self.make_matrix(matrix)
                    lines = matrix.read_text(encoding="utf-8").splitlines()
                    target = next(line for line in lines if self.report[0][1] in line)
                    if duplicate:
                        lines.append(target)
                    else:
                        lines.remove(target)
                    matrix.write_text("\n".join(lines) + "\n", encoding="utf-8")
                    report.write_text(
                        "".join(f"{prefix} {identifier}\n" for prefix, identifier in self.report),
                        encoding="utf-8",
                    )
                    with self.assertRaises(ValueError):
                        update_searcher_error_internal_test_results(matrix, report)

    def test_searcher_error_coverage_no_longer_claims_internal_only(self) -> None:
        self.assertNotIn("searcher-glue-internals", matrix_module.INTERNAL_ONLY_COVERAGE)
        self.assertNotIn("searcher-config-internals", matrix_module.INTERNAL_ONLY_COVERAGE)


class FileTypeApiTestResultTests(unittest.TestCase):
    TEST_ID = "types::tests::test_invalid_defs"

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        row = (
            "| `unittests src/lib.rs [ignore-870a608db37e3249]::types::tests::test_invalid_defs` "
            "| Rust unit/doc | internal-only | pass | not-applicable | Coverage: file-type-api-tests |"
        )
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"file-type-api-tests"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            row,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_reported_invalid_definition_test_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-file-type-api-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text(f"FILETYPETEST {self.TEST_ID}\n", encoding="utf-8")
            self.assertEqual(update_file_type_api_test_results(matrix, report), 1)
            self.assertIn(
                "| Rust unit/doc | ported | pass | pass | Coverage: file-type-api-tests |",
                matrix.read_text(encoding="utf-8"),
            )

    def test_missing_invalid_definition_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-file-type-api-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 1 upstream IDs"):
                update_file_type_api_test_results(matrix, report)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class EscapeApiTestResultTests(unittest.TestCase):
    UNIT_ID = (
        "unittests src/lib.rs [grep_cli-e0f186df6af815e0]"
        "::escape::tests::nothing_simple"
    )
    DOC_ID = "Doc-tests grep_cli::crates/cli/src/escape.rs - escape::escape (line 21)"

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        rows = (
            f"| `{self.UNIT_ID}` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: escape-api-tests |",
            f"| `{self.DOC_ID}` | Rust unit/doc | internal-only | pass | not-applicable | Coverage: escape-api-tests |",
        )
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"escape-api-tests"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            *rows,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_unit_and_doc_escape_cases_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-escape-api-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text(
                f"ESCAPETEST {self.UNIT_ID}\nESCAPETEST {self.DOC_ID}\n",
                encoding="utf-8",
            )
            self.assertEqual(update_escape_api_test_results(matrix, report, expected_count=2), 2)
            updated = matrix.read_text(encoding="utf-8")
            self.assertEqual(updated.count("| Rust unit/doc | ported | pass | pass | Coverage: escape-api-tests |"), 2)

    def test_missing_escape_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-escape-api-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text(f"ESCAPETEST {self.UNIT_ID}\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report 1 upstream IDs"):
                update_escape_api_test_results(matrix, report, expected_count=2)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)

class PrinterPathTestResultTests(unittest.TestCase):
    TEST_ID = (
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::util::tests::escape_path"
    )

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        row = (
            f"| `{self.TEST_ID}` | Rust unit/doc | internal-only | pass | "
            "not-applicable | Coverage: printer-path-escape-tests |"
        )
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"printer-path-escape-tests"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            row,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_printer_path_case_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-printer-path-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text(f"PRINTERPATHTEST {self.TEST_ID}\n", encoding="utf-8")
            self.assertEqual(update_printer_path_test_results(matrix, report), 1)
            self.assertIn(
                "| Rust unit/doc | ported | pass | pass | Coverage: printer-path-escape-tests |",
                matrix.read_text(encoding="utf-8"),
            )

    def test_missing_printer_path_result_leaves_matrix_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-printer-path-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            before = matrix.read_text(encoding="utf-8")
            report = root / "internal.log"
            report.write_text("", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "did not report upstream IDs"):
                update_printer_path_test_results(matrix, report)
            self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class PrinterNumberTestResultTests(unittest.TestCase):
    TEST_ID = (
        "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
        "::util::tests::custom_decimal_format"
    )

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        row = (
            f"| `{self.TEST_ID}` | Rust unit/doc | internal-only | pass | "
            "not-applicable | Coverage: printer-number-tests |"
        )
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"printer-number-tests"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            row,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_decimal_formatter_case_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-printer-number-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text("PRINTERNUMBERTEST custom_decimal_format\n", encoding="utf-8")
            self.assertEqual(update_printer_number_test_results(matrix, report), 1)
            self.assertIn(
                "| Rust unit/doc | ported | pass | pass | Coverage: printer-number-tests |",
                matrix.read_text(encoding="utf-8"),
            )

    def test_missing_or_ambiguous_decimal_result_leaves_matrix_unchanged(self) -> None:
        reports = ("", "PRINTERNUMBERTEST custom_decimal_format\nPRINTERNUMBERTEST custom_decimal_format\n",
                   "PRINTERNUMBERTEST custom_decimal_format\nPRINTERNUMBERTEST other\n")
        for report_text in reports:
            with self.subTest(report=report_text):
                with tempfile.TemporaryDirectory(prefix="gripgrep-printer-number-matrix-test-") as temporary:
                    root = Path(temporary)
                    matrix = self.make_matrix(root)
                    before = matrix.read_text(encoding="utf-8")
                    report = root / "internal.log"
                    report.write_text(report_text, encoding="utf-8")
                    with self.assertRaises(ValueError):
                        update_printer_number_test_results(matrix, report)
                    self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class PrinterApiTestResultTests(unittest.TestCase):
    TEST_IDS = (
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
    )
    REPORT_IDS = (
        "per_match_multi_line3",
        "count_path_field_separator",
        "path_terminator",
        "path_with_match_error",
        "path_without_match_error",
    )

    def make_matrix(self, root: Path) -> Path:
        matrix = root / "matrix.md"
        rows = [
            f"| `{identifier}` | Rust unit/doc | internal-only | pass | "
            "not-applicable | Coverage: printer-api-tests |"
            for identifier in self.TEST_IDS
        ]
        matrix.write_text("\n".join((
            "Source commit: `3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`", "",
            *coverage_section({"printer-api-tests"}), "",
            "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |",
            "| --- | --- | --- | --- | --- | --- |",
            *rows,
        )) + "\n", encoding="utf-8")
        return matrix

    def test_marks_all_printer_api_cases_as_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-printer-api-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = self.make_matrix(root)
            report = root / "internal.log"
            report.write_text(
                "".join(f"PRINTERAPITEST {test_id}\n" for test_id in self.REPORT_IDS),
                encoding="utf-8",
            )
            self.assertEqual(update_printer_api_test_results(matrix, report), 5)
            result = matrix.read_text(encoding="utf-8")
            self.assertEqual(result.count("| Rust unit/doc | ported | pass | pass | Coverage: printer-api-tests |"), 5)

    def test_incomplete_or_ambiguous_printer_api_report_leaves_matrix_unchanged(self) -> None:
        complete = tuple(f"PRINTERAPITEST {test_id}\n" for test_id in self.REPORT_IDS)
        reports = (
            "",
            "".join(complete[:-1]),
            "".join((*complete, complete[0])),
            "".join((*complete, "PRINTERAPITEST unexpected\n")),
        )
        for report_text in reports:
            with self.subTest(report=report_text):
                with tempfile.TemporaryDirectory(prefix="gripgrep-printer-api-matrix-test-") as temporary:
                    root = Path(temporary)
                    matrix = self.make_matrix(root)
                    before = matrix.read_text(encoding="utf-8")
                    report = root / "internal.log"
                    report.write_text(report_text, encoding="utf-8")
                    with self.assertRaises(ValueError):
                        update_printer_api_test_results(matrix, report)
                    self.assertEqual(matrix.read_text(encoding="utf-8"), before)


class UnitDocResultTests(unittest.TestCase):
    def test_incremental_hidden_and_ignored_cases_map_to_cli_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [ignore-870a608db37e3249]"
            "::incremental::tests::"
        )
        for name in (
            "descendants_of_hidden_directories_are_ignored",
            "directly_ignored_directory_is_not_descended",
            "hidden_files_and_directories",
            "gitignore_whitelist_overrides_hidden_filter",
            "ignored_ancestor_wins",
            "whitelisted_hidden_directory_allows_descendants",
        ):
            with self.subTest(name=name):
                self.assertEqual(unit_doc_coverage_key(prefix + name), "ignore-walking")

    def test_incremental_cache_state_cases_map_to_goose_internal_tests(self) -> None:
        prefix = (
            "unittests src/lib.rs [ignore-870a608db37e3249]"
            "::incremental::tests::"
        )
        for name in (
            "cached_allowed_parent_matches_children",
            "cached_ignored_parent_matches_children",
            "cached_parent_matcher_is_used_for_directory",
            "compiled_matchers_are_reused",
            "compiled_multi_matchers_are_reused",
        ):
            with self.subTest(name=name):
                self.assertEqual(unit_doc_coverage_key(prefix + name), "ignore-internal-tests")

    def test_one_file_system_cases_map_to_cli_coverage(self) -> None:
        walker = (
            "unittests src/lib.rs [ignore-870a608db37e3249]"
            "::walk::tests::same_file_system"
        )
        flag = (
            "unittests crates/core/main.rs [rg-adec4f15ac163288]"
            "::flags::defs::test_one_file_system"
        )
        self.assertEqual(unit_doc_coverage_key(walker), "ignore-walking")
        self.assertEqual(unit_doc_coverage_key(flag), "cli-options")

    def test_gitignore_path_parent_cases_map_to_cli_or_api_coverage(self) -> None:
        prefix = "tests/gitignore_matched_path_or_any_parents_tests.rs [gitignore_matched_path_or_any_parents_tests-test]::"
        self.assertEqual(unit_doc_coverage_key(prefix + "test_files_in_root"), "ignore-walking")
        self.assertEqual(unit_doc_coverage_key(prefix + "test_dirs_in_deep"), "ignore-walking")
        self.assertEqual(unit_doc_coverage_key(prefix + "test_path_should_be_under_root"), "ignore-internal-tests")

    def test_invalid_utf8_builder_error_maps_to_goose_internal_coverage(self) -> None:
        identifier = (
            "unittests src/lib.rs [ignore-870a608db37e3249]"
            "::gitignore::tests::invalid_utf8_preserves_later_patterns"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "ignore-internal-tests")

    def test_gitignore_root_builder_cases_map_to_goose_internal_coverage(self) -> None:
        prefix = "unittests src/lib.rs [ignore-870a608db37e3249]::gitignore::tests::"
        for name in ("empty_builder_preserves_root", "root_directory"):
            with self.subTest(name=name):
                self.assertEqual(unit_doc_coverage_key(prefix + name), "ignore-internal-tests")

    def test_printer_per_match_replacement_maps_to_cli_coverage(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::standard::tests::replacement_per_match"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "printer-output")

    def test_non_overlapping_multiline_per_match_maps_to_cli_coverage(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::standard::tests::per_match_multi_line2"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "printer-output")

    def test_overlapping_multiline_per_match_maps_to_goose_api_tests(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::standard::tests::per_match_multi_line3"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "printer-api-tests")

    def test_printer_path_terminator_maps_to_goose_api_tests(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::standard::tests::path_terminator"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "printer-api-tests")

    def test_printer_sink_stats_map_to_cli_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::standard::tests::"
        )
        for name in ("reports_stats", "reports_stats_multiple"):
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "statistics"
                )

    def test_summary_sink_api_cases_map_to_goose_api_tests(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::summary::tests::"
        )
        for name in (
            "count_path_field_separator",
            "path_with_match_error",
            "path_without_match_error",
        ):
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "printer-api-tests"
                )
        self.assertEqual(
            unit_doc_coverage_key(prefix + "quiet_with_stats"), "statistics"
        )

    def test_printer_util_helpers_map_to_api_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::util::tests::"
        )
        self.assertEqual(
            unit_doc_coverage_key(prefix + "custom_decimal_format"),
            "printer-number-tests",
        )

    def test_line_buffer_private_cases_map_to_internal_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::line_buffer::tests::"
        )
        names = (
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
        for name in names:
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "line-buffer-internals"
                )

    def test_line_buffer_production_search_cases_map_to_searcher_binary_tests(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::line_buffer::tests::"
        )
        for name in (
            "buffer_binary_none",
            "buffer_binary_quit1",
            "buffer_binary_quit2",
            "buffer_binary_quit3",
            "buffer_binary_quit4",
        ):
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "searcher-binary-tests"
                )

    def test_line_helper_private_cases_map_to_goose_tests(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::lines::tests::"
        )
        names = (
            "line_count",
            "line_locate",
            "line_locate_weird",
            "line_iter_empty",
            "line_step_advance_to",
            "line_step_advance_to_matches_new",
            "line_step_advance_to_past_end",
        )
        for name in names:
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "line-helper-tests"
                )

    def test_searcher_glue_private_cases_map_to_internal_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::searcher::glue::tests::"
        )
        names = ("big_error_multi_line", "big_error_one_line")
        for name in names:
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "searcher-glue-internals"
                )

    def test_searcher_binary_cases_map_to_production_path_tests(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::searcher::glue::tests::"
        )
        for name in ("binary1", "binary2", "binary3", "binary4"):
            with self.subTest(name=name):
                self.assertEqual(unit_doc_coverage_key(prefix + name), "searcher-binary-tests")

    def test_searcher_lossy_sink_case_maps_to_cli_coverage(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::searcher::glue::tests::scratch"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "line-search")

    def test_searcher_chunked_max_count_context_maps_to_cli_coverage(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::searcher::glue::tests::regression_3593_invert_max_count_after_context_chunks"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "line-search")

    def test_searcher_configuration_private_cases_map_to_internal_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
            "::searcher::tests::"
        )
        names = ("config_error_heap_limit", "config_error_line_terminator")
        for name in names:
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "searcher-config-internals"
                )

    def test_invalid_type_builder_definition_maps_to_file_type_api_tests(self) -> None:
        identifier = (
            "unittests src/lib.rs [ignore-870a608db37e3249]"
            "::types::tests::test_invalid_defs"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "file-type-api-tests")

    def test_grep_cli_escape_units_and_docs_map_to_escape_api_tests(self) -> None:
        unit = (
            "unittests src/lib.rs [grep_cli-e0f186df6af815e0]"
            "::escape::tests::invalid_utf8"
        )
        doc = "Doc-tests grep_cli::crates/cli/src/lib.rs - (line 65)"
        self.assertEqual(unit_doc_coverage_key(unit), "escape-api-tests")
        self.assertEqual(unit_doc_coverage_key(doc), "escape-api-tests")

    def test_last_matching_decompression_command_maps_to_cli_coverage(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_cli-e0f186df6af815e0]"
            "::decompress::tests::last_matching_command_takes_precedence"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "compressed-input")

    def test_walk_builder_only_cases_map_to_internal_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [ignore-870a608db37e3249]"
            "::walk::tests::"
        )
        names = (
            "custom_ignore",
            "custom_ignore_exclusive_use",
            "empty",
            "first_path_not_symlink",
            "min_depth",
            "no_read_permissions",
            "panic_in_parallel",
            "panic_in_parallel_builder",
            "regular_file_excludes_pipes",
        )
        for name in names:
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "ignore-internal-tests"
                )

    def test_regex_inner_literal_cases_map_to_recorded_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]"
            "::literal::tests::"
        )
        self.assertEqual(
            unit_doc_coverage_key(prefix + "alternation"), "regex-literal-internals"
        )


class RegexLiteralInternalTestResultsTests(unittest.TestCase):
    prefix = (
        "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]"
        "::literal::tests::"
    )
    fixture_path = Path(__file__).resolve().parent / "data/upstream_regex_literal_cases.json"

    @classmethod
    def fixture_ids(cls) -> list[str]:
        fixture = json.loads(cls.fixture_path.read_text(encoding="utf-8"))
        return [group["id"] for group in fixture["groups"]]

    def make_matrix(self, path: Path) -> None:
        names = [identifier.removeprefix(self.prefix) for identifier in self.fixture_ids()]
        path.write_text(
            make_matrix(
                DEFAULT_REF,
                [],
                set(),
                [(self.prefix.removesuffix("::literal::tests::"), f"literal::tests::{name}") for name in names],
            ),
            encoding="utf-8",
        )

    def test_pinned_fixture_has_all_14_groups_and_163_assertions(self) -> None:
        fixture = json.loads(self.fixture_path.read_text(encoding="utf-8"))
        self.assertEqual(len(fixture["groups"]), 14)
        self.assertEqual(sum(len(group["cases"]) for group in fixture["groups"]), 163)

    def test_matrix_generation_leaves_regex_literal_rows_pending(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-literal-matrix-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            self.make_matrix(matrix)
            contents = matrix.read_text(encoding="utf-8")
            self.assertEqual(contents.count("| Rust unit/doc | pending | not-run | not-applicable | Coverage: regex-literal-internals |"), 14)

    def test_recorder_marks_all_14_pinned_groups_ported_and_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-literal-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "regex-literal.log"
            self.make_matrix(matrix)
            report.write_text(
                "".join(f"REGEXLITERALTEST {identifier}\n" for identifier in self.fixture_ids()),
                encoding="utf-8",
            )
            self.assertEqual(update_regex_literal_test_results(matrix, report), 14)
            contents = matrix.read_text(encoding="utf-8")
            self.assertEqual(contents.count("| Rust unit/doc | ported | pass | pass | Coverage: regex-literal-internals |"), 14)

    def test_recorder_rejects_incomplete_duplicate_or_extra_reports(self) -> None:
        report_cases = (
            self.fixture_ids()[:-1],
            [*self.fixture_ids(), self.fixture_ids()[0]],
            [*self.fixture_ids(), self.prefix + "unexpected"],
        )
        for identifiers in report_cases:
            with self.subTest(count=len(identifiers), last=identifiers[-1]):
                with tempfile.TemporaryDirectory(prefix="gripgrep-regex-literal-matrix-") as temporary:
                    root = Path(temporary)
                    matrix = root / "matrix.md"
                    report = root / "regex-literal.log"
                    self.make_matrix(matrix)
                    report.write_text(
                        "".join(f"REGEXLITERALTEST {identifier}\n" for identifier in identifiers),
                        encoding="utf-8",
                    )
                    with self.assertRaises(ValueError):
                        update_regex_literal_test_results(matrix, report)

    def test_recorder_rejects_a_matrix_missing_a_pinned_group(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-literal-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "regex-literal.log"
            self.make_matrix(matrix)
            matrix.write_text(
                "\n".join(
                    line for line in matrix.read_text(encoding="utf-8").splitlines()
                    if self.fixture_ids()[0] not in line
                ) + "\n",
                encoding="utf-8",
            )
            report.write_text(
                "".join(f"REGEXLITERALTEST {identifier}\n" for identifier in self.fixture_ids()),
                encoding="utf-8",
            )
            with self.assertRaises(ValueError):
                update_regex_literal_test_results(matrix, report)

    def test_regex_private_helper_cases_map_to_internal_coverage(self) -> None:
        prefix = (
            "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::"
        )
        names = (
            "matcher::tests::candidate_lines",
            "non_matching::tests::anchor",
            "non_matching::tests::dot",
            "non_matching::tests::literal",
            "strip::tests::various",
        )
        for name in names:
            with self.subTest(name=name):
                self.assertEqual(
                    unit_doc_coverage_key(prefix + name), "regex-matcher-internals"
                )

    def test_printer_escape_path_maps_to_its_goose_internal_test(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_printer-022e0d01467e35ce]"
            "::util::tests::escape_path"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "printer-path-escape-tests")

    def test_user_color_spec_doc_maps_to_cli_coverage(self) -> None:
        identifier = (
            "Doc-tests grep_printer::crates/printer/src/color.rs - "
            "color::UserColorSpec (line 136)"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "printer-output")

    def test_regex_line_terminator_error_maps_to_cli_coverage(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::"
            "matcher::tests::line_terminator_error"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "regex-matching")

    def test_regex_nul_ban_maps_to_its_goose_internal_test(self) -> None:
        identifier = (
            "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]::"
            "ban::tests::various"
        )
        self.assertEqual(unit_doc_coverage_key(identifier), "regex-ban-tests")

    def test_preserves_verified_goose_port_status(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-matrix-test-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            matrix.write_text(
                "| Upstream test ID | Kind | Port status | Reference result | GG result | Notes |\n"
                "| --- | --- | --- | --- | --- | --- |\n"
                "| `unittests src/lib.rs [grep_printer-test]::json::tests::missing_crlf` | Rust unit/doc | ported | pass | not-applicable | Coverage: json-output |\n",
                encoding="utf-8",
            )
            output = "Running unittests src/lib.rs (grep_printer-test)\ntest json::tests::missing_crlf ... ok\n"
            update_unit_doc_results(matrix, output, root / "test.log")
            self.assertIn("| Rust unit/doc | ported | pass | not-applicable |", matrix.read_text(encoding="utf-8"))


class RegexMatcherInternalTestResultsTests(unittest.TestCase):
    fixture_path = Path(__file__).resolve().parent / "data/upstream_regex_matcher_cases.json"
    crate_prefix = "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]"

    @classmethod
    def fixture_ids(cls) -> list[str]:
        fixture = json.loads(cls.fixture_path.read_text(encoding="utf-8"))
        return [group["id"] for group in fixture["groups"]]

    def make_matrix(self, path: Path) -> None:
        names = [identifier.removeprefix(self.crate_prefix + "::") for identifier in self.fixture_ids()]
        path.write_text(
            make_matrix(DEFAULT_REF, [], set(), [(self.crate_prefix, name) for name in names]),
            encoding="utf-8",
        )

    def test_pinned_fixture_has_all_five_groups_and_32_assertions(self) -> None:
        fixture = json.loads(self.fixture_path.read_text(encoding="utf-8"))
        self.assertEqual(len(fixture["groups"]), 5)
        self.assertEqual(sum(len(group["cases"]) for group in fixture["groups"]), 32)

    def test_matrix_generation_leaves_matcher_rows_pending(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-matcher-matrix-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            self.make_matrix(matrix)
            contents = matrix.read_text(encoding="utf-8")
            self.assertEqual(
                contents.count("| Rust unit/doc | pending | not-run | not-applicable | Coverage: regex-matcher-internals |"),
                5,
            )

    def test_recorder_marks_all_five_matcher_groups_ported_and_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-matcher-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "regex-matcher.log"
            self.make_matrix(matrix)
            report.write_text(
                "".join(f"REGEXMATCHERTEST {identifier}\n" for identifier in self.fixture_ids()),
                encoding="utf-8",
            )
            self.assertEqual(matrix_module.update_regex_matcher_test_results(matrix, report), 5)
            contents = matrix.read_text(encoding="utf-8")
            self.assertEqual(
                contents.count("| Rust unit/doc | ported | pass | pass | Coverage: regex-matcher-internals |"),
                5,
            )

    def test_recorder_rejects_incomplete_duplicate_or_extra_reports(self) -> None:
        report_cases = (
            self.fixture_ids()[:-1],
            [*self.fixture_ids(), self.fixture_ids()[0]],
            [*self.fixture_ids(), self.crate_prefix + "::unexpected"],
        )
        for identifiers in report_cases:
            with self.subTest(count=len(identifiers), last=identifiers[-1]):
                with tempfile.TemporaryDirectory(prefix="gripgrep-regex-matcher-matrix-") as temporary:
                    root = Path(temporary)
                    matrix = root / "matrix.md"
                    report = root / "regex-matcher.log"
                    self.make_matrix(matrix)
                    report.write_text(
                        "".join(f"REGEXMATCHERTEST {identifier}\n" for identifier in identifiers),
                        encoding="utf-8",
                    )
                    with self.assertRaises(ValueError):
                        matrix_module.update_regex_matcher_test_results(matrix, report)

    def test_recorder_rejects_a_matrix_missing_a_pinned_group(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-matcher-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "regex-matcher.log"
            self.make_matrix(matrix)
            matrix.write_text(
                "\n".join(
                    line for line in matrix.read_text(encoding="utf-8").splitlines()
                    if self.fixture_ids()[0] not in line
                ) + "\n",
                encoding="utf-8",
            )
            report.write_text(
                "".join(f"REGEXMATCHERTEST {identifier}\n" for identifier in self.fixture_ids()),
                encoding="utf-8",
            )
            with self.assertRaises(ValueError):
                matrix_module.update_regex_matcher_test_results(matrix, report)

    def test_regex_matcher_coverage_is_not_left_internal_only(self) -> None:
        self.assertNotIn("regex-matcher-internals", matrix_module.INTERNAL_ONLY_COVERAGE)
        self.assertIn("32 assertions", matrix_module.COVERAGE_DESCRIPTIONS["regex-matcher-internals"])
        self.assertNotIn("Internal-only:", matrix_module.COVERAGE_DESCRIPTIONS["regex-matcher-internals"])


class RegexBanInternalTestResultsTests(unittest.TestCase):
    crate_prefix = "unittests src/lib.rs [grep_regex-dae2b277d179d6a7]"
    upstream_id = f"{crate_prefix}::ban::tests::various"

    def make_matrix(self, path: Path) -> None:
        path.write_text(
            make_matrix(DEFAULT_REF, [], set(), [(self.crate_prefix, "ban::tests::various")]),
            encoding="utf-8",
        )

    def test_matrix_generation_maps_and_waits_for_the_pinned_case(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-ban-matrix-") as temporary:
            matrix = Path(temporary) / "matrix.md"
            self.make_matrix(matrix)
            contents = matrix.read_text(encoding="utf-8")
            self.assertIn("| Rust unit/doc | pending | not-run | not-applicable | Coverage: regex-ban-tests |", contents)

    def test_recorder_marks_all_pinned_ban_assertions_ported(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-ban-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "regex-ban.log"
            self.make_matrix(matrix)
            report.write_text("REGEXBANTEST various 18\n", encoding="utf-8")
            self.assertEqual(matrix_module.update_regex_ban_test_results(matrix, report), 1)
            contents = matrix.read_text(encoding="utf-8")
            self.assertIn("| Rust unit/doc | ported | pass | pass | Coverage: regex-ban-tests |", contents)

    def test_recorder_rejects_missing_duplicate_extra_and_wrong_assertion_count(self) -> None:
        reports = (
            "",
            "REGEXBANTEST various 17\n",
            "REGEXBANTEST various 18\nREGEXBANTEST various 18\n",
            "REGEXBANTEST various 18\nREGEXBANTEST unexpected 1\n",
        )
        for report_text in reports:
            with self.subTest(report=report_text):
                with tempfile.TemporaryDirectory(prefix="gripgrep-regex-ban-matrix-") as temporary:
                    root = Path(temporary)
                    matrix = root / "matrix.md"
                    report = root / "regex-ban.log"
                    self.make_matrix(matrix)
                    before = matrix.read_text(encoding="utf-8")
                    report.write_text(report_text, encoding="utf-8")
                    with self.assertRaises(ValueError):
                        matrix_module.update_regex_ban_test_results(matrix, report)
                    self.assertEqual(matrix.read_text(encoding="utf-8"), before)

    def test_recorder_rejects_a_matrix_missing_the_pinned_row(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-regex-ban-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "regex-ban.log"
            self.make_matrix(matrix)
            matrix.write_text(
                "\n".join(
                    line for line in matrix.read_text(encoding="utf-8").splitlines()
                    if self.upstream_id not in line
                ) + "\n",
                encoding="utf-8",
            )
            report.write_text("REGEXBANTEST various 18\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                matrix_module.update_regex_ban_test_results(matrix, report)


class LineBufferInternalTestResultsTests(unittest.TestCase):
    crate_prefix = "unittests src/lib.rs [grep_searcher-50d0e799f360a88f]"
    names = (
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

    @classmethod
    def identifiers(cls) -> list[str]:
        return [f"{cls.crate_prefix}::line_buffer::tests::{name}" for name in cls.names]

    @classmethod
    def report_ids(cls) -> list[str]:
        return [f"line_buffer::tests::{name}" for name in cls.names]

    def make_matrix(self, path: Path) -> None:
        path.write_text(
            make_matrix(
                DEFAULT_REF,
                [],
                set(),
                [
                    (self.crate_prefix, f"line_buffer::tests::{name}")
                    for name in self.names
                ],
            ),
            encoding="utf-8",
        )

    def test_matrix_maps_all_eleven_cases_to_portable_coverage(self) -> None:
        self.assertEqual(len(self.identifiers()), 11)
        for identifier in self.identifiers():
            self.assertEqual(unit_doc_coverage_key(identifier), "line-buffer-internals")

    def test_recorder_marks_all_eleven_cases_ported_and_passing(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-line-buffer-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "line-buffer.log"
            self.make_matrix(matrix)
            report.write_text(
                "".join(f"LINEBUFFERTEST {identifier}\n" for identifier in self.report_ids()),
                encoding="utf-8",
            )
            self.assertEqual(update_line_buffer_internal_test_results(matrix, report), 11)
            contents = matrix.read_text(encoding="utf-8")
            self.assertEqual(
                contents.count("| Rust unit/doc | ported | pass | pass | Coverage: line-buffer-internals |"),
                11,
            )

    def test_recorder_rejects_missing_duplicate_extra_or_unmapped_cases(self) -> None:
        report_cases = (
            self.report_ids()[:-1],
            [*self.report_ids(), self.report_ids()[0]],
            [*self.report_ids(), "line_buffer::tests::unexpected"],
        )
        for identifiers in report_cases:
            with self.subTest(count=len(identifiers), last=identifiers[-1]):
                with tempfile.TemporaryDirectory(prefix="gripgrep-line-buffer-matrix-") as temporary:
                    root = Path(temporary)
                    matrix = root / "matrix.md"
                    report = root / "line-buffer.log"
                    self.make_matrix(matrix)
                    report.write_text(
                        "".join(f"LINEBUFFERTEST {identifier}\n" for identifier in identifiers),
                        encoding="utf-8",
                    )
                    with self.assertRaises(ValueError):
                        update_line_buffer_internal_test_results(matrix, report)

    def test_recorder_rejects_a_matrix_missing_a_pinned_case(self) -> None:
        with tempfile.TemporaryDirectory(prefix="gripgrep-line-buffer-matrix-") as temporary:
            root = Path(temporary)
            matrix = root / "matrix.md"
            report = root / "line-buffer.log"
            self.make_matrix(matrix)
            matrix.write_text(
                "\n".join(
                    line for line in matrix.read_text(encoding="utf-8").splitlines()
                    if self.identifiers()[0] not in line
                ) + "\n",
                encoding="utf-8",
            )
            report.write_text(
                "".join(f"LINEBUFFERTEST {identifier}\n" for identifier in self.report_ids()),
                encoding="utf-8",
            )
            with self.assertRaises(ValueError):
                update_line_buffer_internal_test_results(matrix, report)

    def test_line_buffer_coverage_is_not_left_internal_only(self) -> None:
        self.assertNotIn("line-buffer-internals", matrix_module.INTERNAL_ONLY_COVERAGE)
        description = matrix_module.COVERAGE_DESCRIPTIONS["line-buffer-internals"]
        self.assertIn("all 11 pinned", description)
        self.assertIn("bounded-allocation errors", description)
        self.assertNotIn("Internal-only:", description)


if __name__ == "__main__":
    unittest.main()
