#!/usr/bin/env python3
"""Extract public matching examples from ripgrep's pinned globset tests."""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


INVOCATION = re.compile(r"\b(matches|nmatches|syntaxerr)!\s*\(")
IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def split_arguments(source: str) -> list[str]:
    result: list[str] = []
    start = 0
    depth = 0
    in_string = False
    escaped = False
    for index, char in enumerate(source):
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            continue
        if char == '"':
            in_string = True
        elif char in "([{":
            depth += 1
        elif char in ")]}":
            depth -= 1
        elif char == "," and depth == 0:
            result.append(source[start:index].strip())
            start = index + 1
    if source[start:].strip():
        result.append(source[start:].strip())
    return result


def rust_string(expression: str) -> str:
    expression = expression.strip()
    raw = re.fullmatch(r'r(#+)?"([\s\S]*)"\1', expression)
    if raw:
        return raw.group(2)
    if len(expression) < 2 or expression[0] != '"' or expression[-1] != '"':
        raise ValueError(f"expected Rust string literal, got {expression!r}")
    body = expression[1:-1]
    decoded: list[str] = []
    index = 0
    while index < len(body):
        char = body[index]
        index += 1
        if char != "\\":
            decoded.append(char)
            continue
        if index >= len(body):
            raise ValueError("trailing backslash in Rust string")
        escape = body[index]
        index += 1
        simple = {"\\": "\\", '"': '"', "'": "'", "n": "\n", "r": "\r", "t": "\t", "0": "\0"}
        if escape in simple:
            decoded.append(simple[escape])
        elif escape == "x":
            decoded.append(chr(int(body[index:index + 2], 16)))
            index += 2
        elif escape == "u" and index < len(body) and body[index] == "{":
            end = body.index("}", index)
            digits = body[index + 1:end].replace("_", "").split()[0]
            decoded.append(chr(int(digits, 16)))
            index = end + 1
        elif escape == "\n":
            while index < len(body) and body[index].isspace():
                index += 1
        else:
            raise ValueError(f"unsupported Rust string escape \\{escape}")
    return "".join(decoded)


def invocation_end(source: str, open_paren: int) -> int:
    depth = 1
    in_string = False
    escaped = False
    index = open_paren + 1
    while index < len(source) and depth:
        char = source[index]
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
        elif char == '"':
            in_string = True
        elif char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
        index += 1
    if depth:
        raise ValueError("unterminated glob test invocation")
    return index - 1


def extract(source_path: Path) -> list[dict[str, object]]:
    source = source_path.read_text(encoding="utf-8")
    cases: list[dict[str, object]] = []
    for match in INVOCATION.finditer(source):
        preceding = source[:match.start()].splitlines()[-2:]
        if any(line.strip() == "#[cfg(not(unix))]" for line in preceding):
            continue
        end = invocation_end(source, match.end() - 1)
        arguments = split_arguments(source[match.end():end])
        if len(arguments) not in (3, 4):
            continue
        name = arguments[0]
        if not IDENTIFIER.fullmatch(name):
            continue
        options = arguments[3] if len(arguments) == 4 else "Options::default()"
        option_name = options.removeprefix("&").removeprefix("Options::")
        if option_name == "default()":
            option_name = "default"
        is_syntax_error = match.group(1) == "syntaxerr"
        case = {
            "id": name,
            "kind": "syntax-error" if is_syntax_error else match.group(1),
            "pattern": rust_string(arguments[1]),
            "path": "" if is_syntax_error else rust_string(arguments[2]),
            "options": option_name,
            "source_line": source.count("\n", 0, match.start()) + 1,
        }
        if is_syntax_error:
            case["expected_error"] = arguments[2]
        cases.append(case)
    depth_test = re.search(r"(?m)^\s*fn nested_alternates_depth_limit\(\)\s*\{", source)
    if depth_test:
        cases.append({
            "id": "nested_alternates_depth_limit",
            "kind": "depth-limit",
            "pattern": "",
            "path": "a",
            "options": "default",
            "source_line": source.count("\n", 0, depth_test.start()) + 1,
        })
    if not cases:
        raise ValueError(f"no glob match examples found in {source_path}")
    return cases


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    cases = extract(args.input)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps({"upstream_commit": "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f", "cases": cases}, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"extracted {len(cases)} glob match cases to {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
