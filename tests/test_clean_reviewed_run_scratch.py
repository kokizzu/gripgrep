from __future__ import annotations

import secrets
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "scripts" / "clean_reviewed_run_scratch.py"


class ReviewedRunScratchCleanupTests(unittest.TestCase):
    def setUp(self) -> None:
        self.scratch = Path(tempfile.mkdtemp(prefix="gripgrep-run.test."))
        self.scratch.chmod(0o700)
        self.plan = Path("/tmp") / f"gripgrep-clean-plan.test-{secrets.token_hex(8)}.json"

    def tearDown(self) -> None:
        if self.scratch.exists() and not self.scratch.is_symlink():
            shutil.rmtree(self.scratch)
        if self.plan.exists() or self.plan.is_symlink():
            self.plan.unlink()

    def invoke(
        self, mode: str, scratch: Path | None = None, plan: Path | None = None,
    ) -> subprocess.CompletedProcess[str]:
        actual_scratch = self.scratch if scratch is None else scratch
        actual_plan = self.plan if plan is None else plan
        return subprocess.run(
            [sys.executable, str(HELPER), mode, "--scratch", str(actual_scratch), "--plan", str(actual_plan)],
            check=False,
            capture_output=True,
            text=True,
        )

    def test_plan_and_apply_remove_exact_unchanged_tree(self) -> None:
        nested = self.scratch / "build" / "src"
        nested.mkdir(parents=True)
        artifact = nested / "generated.goose"
        artifact.write_text("temporary generated source\n", encoding="utf-8")

        planned = self.invoke("plan")
        self.assertEqual(planned.returncode, 0, planned.stderr)
        self.assertIn(str(self.scratch), planned.stdout)
        self.assertIn(str(artifact), planned.stdout)
        self.assertTrue(self.plan.is_file())
        self.assertEqual(self.plan.stat().st_mode & 0o777, 0o600)

        applied = self.invoke("apply")
        self.assertEqual(applied.returncode, 0, applied.stderr)
        self.assertFalse(self.scratch.exists())
        self.assertFalse(self.plan.exists())

    def test_plan_and_apply_remove_exact_benchmark_tree(self) -> None:
        scratch = Path(tempfile.mkdtemp(prefix="gripgrep-bench.test."))
        scratch.chmod(0o700)
        plan = Path("/tmp") / f"gripgrep-clean-plan.bench-{secrets.token_hex(8)}.json"
        artifact = scratch / "generated.out"
        artifact.write_text("benchmark output\n", encoding="utf-8")
        try:
            planned = subprocess.run(
                [sys.executable, str(HELPER), "plan", "--scratch", str(scratch), "--plan", str(plan)],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(planned.returncode, 0, planned.stderr)
            self.assertIn(str(artifact), planned.stdout)
            self.assertTrue(plan.is_file())

            applied = subprocess.run(
                [sys.executable, str(HELPER), "apply", "--scratch", str(scratch), "--plan", str(plan)],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(applied.returncode, 0, applied.stderr)
            self.assertFalse(scratch.exists())
            self.assertFalse(plan.exists())
        finally:
            if scratch.exists():
                shutil.rmtree(scratch)
            if plan.exists() or plan.is_symlink():
                plan.unlink()

    def test_plan_and_apply_remove_exact_reviewed_selector_tree(self) -> None:
        scratch = Path(tempfile.mkdtemp(prefix="gripgrep-r-o-selector.test."))
        scratch.chmod(0o700)
        plan = Path("/tmp") / f"gripgrep-clean-plan.selector-{secrets.token_hex(8)}.json"
        artifact = scratch / "fixture" / "cases.json"
        artifact.parent.mkdir()
        artifact.write_bytes(b"generated fixture data\n")
        try:
            planned = self.invoke("plan", scratch, plan)
            self.assertEqual(planned.returncode, 0, planned.stderr)
            self.assertIn(str(scratch), planned.stdout)
            self.assertIn(str(artifact), planned.stdout)
            self.assertTrue(plan.is_file())

            applied = self.invoke("apply", scratch, plan)
            self.assertEqual(applied.returncode, 0, applied.stderr)
            self.assertFalse(scratch.exists())
            self.assertFalse(plan.exists())
        finally:
            if scratch.exists():
                shutil.rmtree(scratch)
            if plan.exists() or plan.is_symlink():
                plan.unlink()

    def test_plan_and_apply_remove_exact_pcre2_debug_tree(self) -> None:
        scratch = Path(tempfile.mkdtemp(prefix="gripgrep-pcre2-debug.test."))
        scratch.chmod(0o700)
        plan = Path("/tmp") / f"gripgrep-clean-plan.pcre2-debug-{secrets.token_hex(8)}.json"
        artifact = scratch / "trace.log"
        artifact.write_text("diagnostic trace\n", encoding="utf-8")
        try:
            planned = self.invoke("plan", scratch, plan)
            self.assertEqual(planned.returncode, 0, planned.stderr)
            self.assertIn(str(scratch), planned.stdout)
            self.assertIn(str(artifact), planned.stdout)
            self.assertTrue(plan.is_file())

            applied = self.invoke("apply", scratch, plan)
            self.assertEqual(applied.returncode, 0, applied.stderr)
            self.assertFalse(scratch.exists())
            self.assertFalse(plan.exists())
        finally:
            if scratch.exists():
                shutil.rmtree(scratch)
            if plan.exists() or plan.is_symlink():
                plan.unlink()

    def test_apply_refuses_tree_changed_after_preview(self) -> None:
        artifact = self.scratch / "artifact.bin"
        artifact.write_bytes(b"before\n")
        planned = self.invoke("plan")
        self.assertEqual(planned.returncode, 0, planned.stderr)

        artifact.write_bytes(b"changed after preview\n")
        applied = self.invoke("apply")
        self.assertNotEqual(applied.returncode, 0)
        self.assertIn("changed since the cleanup plan", applied.stderr)
        self.assertTrue(artifact.exists())
        self.assertTrue(self.plan.exists())

    def test_apply_unlinks_symlink_without_following_target(self) -> None:
        handle = tempfile.NamedTemporaryFile(prefix="gripgrep-cleanup-link-target.", delete=False)
        handle.close()
        external = Path(handle.name)
        try:
            external.write_text("preserve outside target\n", encoding="utf-8")
            link = self.scratch / "source-link"
            link.symlink_to(external)
            planned = self.invoke("plan")
            self.assertEqual(planned.returncode, 0, planned.stderr)

            applied = self.invoke("apply")
            self.assertEqual(applied.returncode, 0, applied.stderr)
            self.assertFalse(self.scratch.exists())
            self.assertEqual(external.read_text(encoding="utf-8"), "preserve outside target\n")
        finally:
            if external.exists():
                external.unlink()

    def test_apply_resumes_after_a_planned_child_was_removed(self) -> None:
        nested = self.scratch / "partial" / "source"
        nested.mkdir(parents=True)
        artifact = nested / "generated.goose"
        artifact.write_text("generated\n", encoding="utf-8")
        planned = self.invoke("plan")
        self.assertEqual(planned.returncode, 0, planned.stderr)

        artifact.unlink()
        applied = self.invoke("apply")
        self.assertEqual(applied.returncode, 0, applied.stderr)
        self.assertFalse(self.scratch.exists())
        self.assertFalse(self.plan.exists())

    def test_plan_refuses_unapproved_scratch_name(self) -> None:
        other = self.scratch.parent / f"not-gripgrep-run.{secrets.token_hex(4)}"
        other.mkdir(mode=0o700)
        try:
            result = subprocess.run(
                [sys.executable, str(HELPER), "plan", "--scratch", str(other), "--plan", str(self.plan)],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("unexpected scratch path", result.stderr)
            self.assertTrue(other.exists())
        finally:
            if other.exists():
                other.rmdir()


if __name__ == "__main__":
    unittest.main()
