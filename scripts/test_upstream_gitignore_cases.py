#!/usr/bin/env python3

import argparse
import json
import subprocess
import sys
from pathlib import Path, PurePosixPath


def run_listing(binary: str, root_name: str, cwd: Path) -> list[str]:
    result = subprocess.run(
        [binary, "--files", root_name],
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
        text=True,
    )
    if result.returncode not in (0, 1):
        raise RuntimeError(
            f"{binary} exited {result.returncode}: {result.stderr.strip()}"
        )
    return result.stdout.splitlines()


def build_fixture(root: Path, cases: list[dict[str, object]]) -> set[str]:
    expected: set[str] = set()
    seen: set[str] = set()
    for case in cases:
        case_id = str(case["id"])
        if not case_id.replace("_", "").isalnum() or case_id in seen:
            raise ValueError(f"invalid or duplicate case ID: {case_id}")
        seen.add(case_id)

        case_root = root / case_id
        case_root.mkdir(parents=True)
        pattern = str(case["pattern"])
        if not pattern.endswith("\n"):
            pattern += "\n"
        if "probe_pattern" in case:
            pattern += str(case["probe_pattern"])
            if not pattern.endswith("\n"):
                pattern += "\n"
        ignore_root = PurePosixPath(str(case.get("ignore_root", ".")))
        if ignore_root.is_absolute() or ".." in ignore_root.parts:
            raise ValueError(f"ignore root must stay inside its fixture: {case_id}")
        pattern_root = case_root.joinpath(*ignore_root.parts)
        pattern_root.mkdir(parents=True, exist_ok=True)
        ignore_file = pattern_root / ".gitignore"
        if "pattern_bytes_hex" in case:
            ignore_file.write_bytes(bytes.fromhex(str(case["pattern_bytes_hex"])))
        else:
            ignore_file.write_text(pattern, encoding="utf-8")

        if "probes" in case:
            for probe in case["probes"]:
                relative_probe = PurePosixPath(str(probe["path"]))
                if relative_probe.is_absolute() or ".." in relative_probe.parts:
                    raise ValueError(f"probe path must stay inside its fixture: {case_id}")
                candidate = case_root.joinpath(*relative_probe.parts)
                candidate.parent.mkdir(parents=True, exist_ok=True)
                candidate.write_bytes(b"")
                if not bool(probe["ignored"]):
                    expected.add(candidate.relative_to(root.parent).as_posix())
            continue

        relative = PurePosixPath(str(case["path"]))
        if relative.is_absolute() or ".." in relative.parts:
            raise ValueError(f"case path must stay inside its fixture: {case_id}")
        candidate = case_root.joinpath(*relative.parts)
        is_dir = bool(case["is_dir"])
        ignored = bool(case["ignored"])
        if is_dir:
            candidate.mkdir(parents=True)
            if "probe_path" in case:
                probe_relative = PurePosixPath(str(case["probe_path"]))
                if probe_relative.is_absolute() or ".." in probe_relative.parts:
                    raise ValueError(f"probe path must stay inside its fixture: {case_id}")
                candidate = case_root.joinpath(*probe_relative.parts)
                candidate.parent.mkdir(parents=True, exist_ok=True)
                visible = bool(case["probe_visible"])
            else:
                candidate = candidate / "probe"
                visible = not ignored
        else:
            candidate.parent.mkdir(parents=True, exist_ok=True)
            visible = not ignored
        candidate.write_bytes(b"")
        if visible:
            expected.add(candidate.relative_to(root.parent).as_posix())
    return expected


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", required=True)
    parser.add_argument("--cases", required=True)
    parser.add_argument("--scratch", required=True)
    args = parser.parse_args()

    data = json.loads(Path(args.cases).read_text(encoding="utf-8"))
    if data.get("source_commit") != "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f":
        raise ValueError("fixture source commit does not match the pinned ripgrep revision")
    cases = data["cases"]
    root = Path(args.scratch)
    root.mkdir(parents=True, exist_ok=False)
    (root / ".git").mkdir()
    expected = build_fixture(root, cases)

    for name, binary in (("rg", "rg"), ("gg", args.binary)):
        actual = set(run_listing(binary, root.name, root.parent))
        missing = sorted(expected - actual)
        unexpected = sorted(actual - expected)
        if missing or unexpected:
            print(f"{name} upstream ignore case mismatch:", file=sys.stderr)
            for path in missing:
                print(f"  missing: {path}", file=sys.stderr)
            for path in unexpected:
                print(f"  unexpected: {path}", file=sys.stderr)
            return 1

    print(f"upstream gitignore matcher cases: {len(cases)} passed (ripgrep and gg)")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, RuntimeError, KeyError) as error:
        print(f"upstream gitignore cases: {error}", file=sys.stderr)
        sys.exit(1)
