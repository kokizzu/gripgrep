#!/usr/bin/env python3

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from scripts.upstream_test_matrix import update_narrow_test_result


TEST_ID = "tests/feature.rs::f362_u64_to_narrow_usize_overflow"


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


if __name__ == "__main__":
    unittest.main()
