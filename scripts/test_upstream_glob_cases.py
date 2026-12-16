#!/usr/bin/env python3
"""Run upstream globset match examples through the Goose CLI."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path, PurePosixPath


UNREPRESENTABLE = {
    "": "the CLI cannot name an empty filesystem path",
    ".": "the CLI reports directory contents rather than a directory path as a file",
    "..": "parent components are normalized by filesystem traversal",
}


def run_case(binary: Path, root: Path, case: dict[str, object], number: int) -> tuple[str, str]:
    name = str(case["id"])
    if case["kind"] == "scenario-set":
        for scenario_number, scenario in enumerate(case["scenarios"]):
            pattern = str(scenario["pattern"])
            path = str(scenario["path"])
            case_root = root / f"{number:04d}-{name}-{scenario_number:02d}"
            case_root.mkdir()
            target = case_root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("probe\n", encoding="utf-8")
            cli_pattern = pattern
            if not cli_pattern.startswith("/") and "/" not in cli_pattern:
                cli_pattern = "/" + cli_pattern
            command = [str(binary), "--files", "--hidden", "--no-ignore", "--glob", cli_pattern, "."]
            environment = os.environ.copy()
            environment.pop("RIPGREP_CONFIG_PATH", None)
            completed = subprocess.run(
                command,
                cwd=case_root,
                env=environment,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )
            output = completed.stdout.decode("utf-8", errors="replace").splitlines()
            normalized = {line[2:] if line.startswith("./") else line for line in output}
            observed = path in normalized
            expected = bool(scenario["matches"])
            if completed.returncode not in (0, 1) or observed != expected:
                detail = completed.stderr.decode("utf-8", errors="replace").strip()
                return "fail", (
                    f"scenario {scenario_number} pattern {pattern!r} path {path!r}: "
                    f"expected {'match' if expected else 'no match'}, observed "
                    f"{'match' if observed else 'no match'}; exit {completed.returncode}: {detail}"
                )
        unrepresented = case.get("unrepresented_assertions", [])
        if unrepresented:
            return "pass-with-option-note", "; ".join(map(str, unrepresented))
        return "pass", ""
    path = str(case["path"])
    pattern = str(case["pattern"])
    option = str(case["options"])
    if case["kind"] == "syntax-match" and name in {"rseq2", "rseq4"}:
        return "internal-only", "GlobBuilder's trailing-slash regex semantics are not expressible by ripgrep CLI's directory-only glob handling"
    if case["kind"] == "regex-witness" and option == "UNCCLS":
        return "internal-only", "GlobBuilder's allow_unclosed_class setting has no ripgrep CLI equivalent"
    if case["kind"] == "regex-witness" and name == "re_empty":
        return "internal-only", "GlobBuilder accepts an empty pattern, while the CLI rejects empty glob arguments"
    if case["kind"] == "regex-witness" and name == "re13":
        return "internal-only", "GlobBuilder's trailing-slash regex semantics are not expressible by ripgrep CLI's directory-only glob handling"
    if case["kind"] == "regex-witness":
        expected_regex = str(case["expected_regex"]).removeprefix("(?-u)")

        def decode_bytes(match: re.Match[str]) -> str:
            values = re.findall(r"\\x([0-9a-fA-F]{2})", match.group(0))
            try:
                return re.escape(bytes(int(value, 16) for value in values).decode("utf-8"))
            except UnicodeDecodeError:
                return match.group(0)

        expected_regex = re.sub(r"(?:\\x[0-9a-fA-F]{2})+", decode_bytes, expected_regex)
        try:
            expected_match = re.fullmatch(expected_regex, path) is not None
        except re.error as error:
            return "fail", f"cannot evaluate pinned regex witness: {error}"
        if not expected_match:
            return "fail", f"the pinned Rust regex does not match generated witness {path!r}"
    if case["kind"] == "depth-limit":
        case_root = root / f"{number:04d}-{name}"
        case_root.mkdir()
        (case_root / path).write_text("probe\n", encoding="utf-8")
        environment = os.environ.copy()
        environment.pop("RIPGREP_CONFIG_PATH", None)
        for depth, should_match in ((100, True), (101, False), (14_000, False)):
            nested = "{" * depth + path + "}" * depth
            completed = subprocess.run(
                [str(binary), "--files", "--hidden", "--no-ignore", "--glob", "/" + nested, "."],
                cwd=case_root,
                env=environment,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )
            diagnostic = completed.stderr.decode("utf-8", errors="replace").lower()
            matched = completed.returncode == 0 and bool(completed.stdout.strip())
            if should_match and not matched:
                return "fail", f"depth {depth} should match; exit {completed.returncode}: {diagnostic.strip()}"
            if not should_match and (completed.returncode != 2 or "glob" not in diagnostic):
                return "fail", f"depth {depth} should be rejected as a glob; exit {completed.returncode}: {diagnostic.strip()}"
        return "pass", "accepted depth 100; rejected depths 101 and 14000"
    if case["kind"] == "syntax-error":
        case_root = root / f"{number:04d}-{name}"
        case_root.mkdir()
        environment = os.environ.copy()
        environment.pop("RIPGREP_CONFIG_PATH", None)
        completed = subprocess.run(
            [str(binary), "--files", "--glob", pattern, "."],
            cwd=case_root,
            env=environment,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        diagnostic = completed.stderr.decode("utf-8", errors="replace").lower()
        if completed.returncode == 2 and "glob" in diagnostic:
            return "pass", ""
        return "fail", f"expected invalid-glob exit 2, got {completed.returncode}: {diagnostic.strip()}"
    if option in {"NOBSESC", "EALTRE"}:
        return "internal-only", f"GlobBuilder option {option} has no ripgrep CLI flag"
    if pattern.startswith("/") != path.startswith("/"):
        return "internal-only", "GlobBuilder matches the literal leading slash; ripgrep CLI globs use it as a search-root anchor"
    if path in UNREPRESENTABLE or any(part == ".." for part in PurePosixPath(path).parts):
        return "internal-only", UNREPRESENTABLE.get(path, "parent components cannot be reproduced by normal traversal")
    if path.startswith("/"):
        path = path[1:]
    if not path:
        return "internal-only", "the CLI cannot represent this path"
    if "/" in path and option != "SLASHLIT" and "**" not in pattern and any(token in pattern for token in ("*", "?", "[")):
        return "internal-only", "GlobBuilder default lets wildcards match separators; the ripgrep CLI glob builder uses literal separators"

    case_root = root / f"{number:04d}-{name}"
    case_root.mkdir()
    directory = path.endswith("/")
    relative = path.rstrip("/") if directory else path
    target = case_root / relative
    if directory:
        target.mkdir(parents=True)
        (target / ".gripgrep-glob-probe").write_text("probe\n", encoding="utf-8")
    else:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("probe\n", encoding="utf-8")

    cli_pattern = pattern
    if not cli_pattern.startswith("/") and "/" not in cli_pattern:
        cli_pattern = "/" + cli_pattern
    command = [str(binary), "--files", "--hidden", "--no-ignore"]
    if option == "CASEI":
        command.append("--glob-case-insensitive")
    command.extend(["--glob", cli_pattern, "."])
    environment = os.environ.copy()
    environment.pop("RIPGREP_CONFIG_PATH", None)
    completed = subprocess.run(
        command,
        cwd=case_root,
        env=environment,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    output = completed.stdout.decode("utf-8", errors="replace").splitlines()
    normalized = {line[2:] if line.startswith("./") else line for line in output}
    if directory:
        observed = any(line.startswith(relative + "/") for line in normalized)
    else:
        observed = relative in normalized
    expected = case["kind"] in {"matches", "syntax-match", "regex-witness"}
    if completed.returncode not in (0, 1):
        detail = completed.stderr.decode("utf-8", errors="replace").strip()
        return "fail", f"gg exited {completed.returncode}: {detail}"
    if observed != expected:
        detail = completed.stderr.decode("utf-8", errors="replace").strip()
        return "fail", f"expected {'match' if expected else 'no match'}, observed {'match' if observed else 'no match'}; {detail}"
    if option in {"BSESC", "SLASHLIT"}:
        return "pass-with-option-note", f"CLI uses its public glob defaults; upstream builder option was {option}"
    return "pass", ""


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--cases", type=Path, default=Path("tests/data/upstream_globset_cases.json"))
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    binary = args.binary.resolve()
    data = json.loads(args.cases.read_text(encoding="utf-8"))
    if data.get("upstream_commit") != "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f":
        raise SystemExit("glob case fixture is not pinned to the expected upstream commit")
    counts = {"pass": 0, "pass-with-option-note": 0, "internal-only": 0, "fail": 0}
    failures: list[str] = []
    results: list[dict[str, object]] = []
    with tempfile.TemporaryDirectory(prefix="gripgrep-upstream-globs.") as temporary:
        root = Path(temporary)
        for number, case in enumerate(data["cases"]):
            status, detail = run_case(binary, root, case, number)
            counts[status] += 1
            results.append({"id": case["id"], "source_line": case["source_line"], "status": status, "detail": detail})
            if status == "fail":
                failures.append(f"{case['id']} ({case['pattern']!r}, {case['path']!r}): {detail}")
            elif status == "internal-only":
                print(f"internal-only {case['id']}: {detail}")
    print(
        "upstream globset CLI cases: "
        f"{counts['pass']} pass, {counts['pass-with-option-note']} pass with builder-option note, "
        f"{counts['internal-only']} API-only, {counts['fail']} fail"
    )
    for failure in failures:
        print(f"FAIL {failure}")
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(json.dumps({"upstream_commit": data["upstream_commit"], "results": results}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"result report: {args.report}")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
