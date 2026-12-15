#!/usr/bin/env python3
"""Inventory and run the pinned upstream ripgrep test suite against gg."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path


INTEGRATION_COUNT = 387
DEFAULT_REF = "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f"
UPSTREAM_RUST = "1.96.0"
DEFAULT_SCRATCH = "/tmp/gripgrep-upstream-tests-3e85c6c1"
RGTEST = re.compile(r"\brgtest!\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)", re.S)
LISTED_TEST = re.compile(r"^\s*(.*?)\s*:\s+test\s*$")
RESULT_TEST = re.compile(r"^\s*test\s+([^\s]+)\s+\.\.\.\s+(ok|FAILED)\b")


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


def prepare_source(commit: str, scratch: Path) -> Path:
    source = scratch / "source"
    marker = scratch / "UPSTREAM_COMMIT"
    if scratch.exists():
        if not marker.is_file() or marker.read_text(encoding="utf-8").strip() != commit:
            raise ValueError(f"refusing to reuse unverified scratch directory: {scratch}")
        if not (source / "Cargo.toml").is_file():
            raise ValueError(f"verified scratch is missing its upstream source tree: {source}")
        return source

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
    env = os.environ.copy()
    (scratch / "tmp").mkdir(parents=True, exist_ok=True)
    env["TMPDIR"] = str(scratch / "tmp")
    env["CARGO_TARGET_DIR"] = str(scratch / "cargo-target")
    env["CARGO_TERM_COLOR"] = "never"
    env["RUSTUP_TOOLCHAIN"] = UPSTREAM_RUST
    return env


def install_toolchain(version: str) -> None:
    rustup = shutil.which("rustup")
    if rustup is None:
        raise ValueError("rustup is not installed or is not on PATH")
    log = state_dir() / f"rustup-install-{version}.log"
    run_capture([rustup, "toolchain", "install", version, "--profile", "minimal"],
                cwd=repo_root(), env=os.environ.copy(), log=log)
    version_output = run([rustup, "run", version, "rustc", "--version"], cwd=repo_root()).stdout.strip()
    print(version_output)
    print(f"Toolchain installation log: {log}")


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


def make_matrix(commit: str, integration: list[tuple[str, str]],
                runnable_integration: set[str], other: list[tuple[str, str]]) -> str:
    rows = [
        "# Upstream ripgrep test-port matrix", "", f"Source commit: `{commit}`", "",
        f"Default upstream tests: {len(integration)} CLI integration source cases ({len(runnable_integration)} built on this Linux host) + {len(other)} compiled non-integration cases = {len(integration) + len(other)} source/listed cases.",
        f"Optional PCRE2 variants: {len(integration)} additional integration executions. Every variant is listed; Goose has no PCRE2 backend, so these remain an explicit compatibility difference until implemented.",
        "Rust unit and doc tests are listed individually because they target ripgrep's internal Rust APIs. Map each to a Goose CLI behavior test where applicable; mark only truly implementation-specific cases `internal-only` with a reason.",
        "Statuses: `pending`, `ported`, `expected-difference`, or `internal-only`. Every source case remains listed.", "",
        "| Upstream test ID | Kind | Port status | GG result | Notes |", "| --- | --- | --- | --- | --- |",
    ]
    for path, name in integration:
        module_name = f"{Path(path).stem}::{name}"
        if module_name in runnable_integration:
            rows.append(f"| `{path}::{name}` | CLI integration | pending | not-run | |")
        else:
            rows.append(f"| `{path}::{name}` | CLI integration | pending | platform-gated | Not built by upstream Cargo test target on this Linux host |")
    for target, name in other:
        rows.append(f"| `{target}::{name}` | Rust unit/doc | pending | not-applicable | |")
    for path, name in integration:
        rows.append(f"| `PCRE2::{path}::{name}` | Optional PCRE2 integration | pending | unsupported | No Goose PCRE2 backend |")
    return "\n".join(rows) + "\n"


def create_matrix(ref: str, output: Path, scratch: Path) -> None:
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
    if output.exists():
        raise FileExistsError(f"refusing to replace existing matrix: {output}")
    output.write_text(make_matrix(commit, integration, runnable, other), encoding="utf-8")
    print(f"Created {output}: {len(runnable)} Linux integration + {len(integration)-len(runnable)} platform-gated + {len(other)} Rust unit/doc + {len(integration)} optional PCRE2 cases.")
    print(f"Cargo inventory log: {log}")


def check_matrix(ref: str, output: Path) -> None:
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
    if not any(" | Rust unit/doc | " in line for line in text.splitlines()):
        raise ValueError("matrix has no compiled Rust unit/doc test rows")
    print(f"Verified {len(expected_cli)} CLI and {len(pcre2)} PCRE2 rows, plus the Cargo-enumerated unit/doc rows.")


def update_integration_results(output: Path, test_output: str, log: Path) -> tuple[int, int, int]:
    results = {match.group(1): match.group(2) for line in test_output.splitlines()
               if (match := RESULT_TEST.match(line))}
    lines = output.read_text(encoding="utf-8").splitlines()
    changed: list[str] = []
    passed = failed = 0
    for line in lines:
        identifier = row_id(line)
        if identifier is None or "| CLI integration |" not in line:
            changed.append(line)
            continue
        source_path, _, test_name = identifier.rpartition("::")
        name = f"{Path(source_path).stem}::{test_name}"
        result = results.get(name)
        if result == "ok":
            passed += 1
            result_text = "pass"
            note = ""
        elif result == "FAILED":
            failed += 1
            result_text = "fail"
            note = f"See {log}"
        elif "| platform-gated |" in line:
            changed.append(line)
            continue
        else:
            result_text = "not-run"
            note = f"No result in this run; see {log}"
        parts = line.split("|")
        parts[4] = f" {result_text} "
        parts[5] = f" {note} "
        changed.append("|".join(parts))
    total = sum(1 for line in lines if "| CLI integration |" in line)
    platform_gated = sum(1 for line in lines if "| CLI integration |" in line and "| platform-gated |" in line)
    output.write_text("\n".join(changed) + "\n", encoding="utf-8")
    return passed, failed, max(0, total - platform_gated - passed - failed)


def run_integration(ref: str, binary: Path, output: Path, scratch: Path) -> None:
    commit = resolve_commit(ref)
    source = prepare_source(commit, scratch)
    patched_test_util(source)
    binary = binary.expanduser().resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise ValueError(f"test binary is missing or not executable: {binary}")
    log = state_dir() / f"upstream-integration-{binary.name}.log"
    env = cargo_env(scratch)
    env["GRIPGREP_TEST_BINARY"] = str(binary)
    env.pop("RIPGREP_CONFIG_PATH", None)
    started = time.monotonic()
    output_text, exit_code = run_capture(["cargo", "test", "--package", "ripgrep", "--test", "integration", "--", "--test-threads=1"],
                                         cwd=source, env=env, log=log, allow_failure=True)
    elapsed = time.monotonic() - started
    with log.open("a", encoding="utf-8") as stream:
        stream.write(f"\nMeasured elapsed time: {elapsed:.3f} seconds; exit={exit_code}.\n")
    passed, failed, not_run = update_integration_results(output, output_text, log)
    platform_gated = sum(1 for line in output.read_text(encoding="utf-8").splitlines()
                         if "| CLI integration |" in line and "| platform-gated |" in line)
    print(f"Integration result against {binary}: {passed} passed, {failed} failed, {not_run} runnable not reported, {platform_gated} platform-gated; elapsed {elapsed:.3f}s.")
    print(f"Full test log: {log}")
    if exit_code != 0 or passed + failed + not_run != INTEGRATION_COUNT - platform_gated or failed or not_run:
        raise RuntimeError(f"expected every Linux-buildable integration case to report a result")


def plan_clean(scratch: Path) -> None:
    if not scratch.exists():
        print(f"Nothing to remove: {scratch}")
        return
    if not (scratch / "UPSTREAM_COMMIT").is_file():
        raise ValueError(f"refusing to inspect unowned scratch directory: {scratch}")
    size = sum(p.stat().st_size for p in scratch.rglob("*") if p.is_file())
    print(f"Reviewed task-owned scratch directory: {scratch} ({size} bytes of files)")
    for child in sorted(scratch.iterdir()):
        kind = "directory" if child.is_dir() else "file"
        print(f"{kind}: {child}")


def clean(scratch: Path) -> None:
    if not scratch.exists():
        print(f"Already absent: {scratch}")
        return
    if not (scratch / "UPSTREAM_COMMIT").is_file():
        raise ValueError(f"refusing to remove unowned scratch directory: {scratch}")
    shutil.rmtree(scratch)
    print(f"Removed reviewed task-owned scratch: {scratch}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("create", "check", "integration", "install-toolchain", "plan-clean", "clean"))
    parser.add_argument("--ref", default=DEFAULT_REF)
    parser.add_argument("--rust-version", default=UPSTREAM_RUST)
    parser.add_argument("--output", default="UPSTREAM_TEST_MATRIX.md")
    parser.add_argument("--binary", default="build/gg")
    parser.add_argument("--scratch", default=DEFAULT_SCRATCH)
    args = parser.parse_args()
    output = Path(args.output).expanduser()
    if not output.is_absolute():
        output = repo_root() / output
    scratch = scratch_root(args.scratch)

    if args.mode == "create":
        create_matrix(args.ref, output, scratch)
    elif args.mode == "check":
        check_matrix(args.ref, output)
    elif args.mode == "integration":
        run_integration(args.ref, Path(args.binary), output, scratch)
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
