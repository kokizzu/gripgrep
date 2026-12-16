#!/usr/bin/env python3
"""Extract public matching examples from ripgrep's pinned globset tests."""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


INVOCATION = re.compile(r"\b(matches|nmatches|syntaxerr|syntax|toregex)!\s*\(")
IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
CHAR_LITERAL = r"'(?:\\.|[^'\\])*'"
TOKEN = re.compile(
    rf"Literal\((?P<literal>{CHAR_LITERAL})\)"
    r"|(?P<any>\bAny\b)"
    r"|(?P<zero>\bZeroOrMore\b)"
    r"|(?P<recursive_prefix>\bRecursivePrefix\b)"
    r"|(?P<recursive_suffix>\bRecursiveSuffix\b)"
    r"|(?P<recursive_zero>\bRecursiveZeroOrMore\b)"
    r"|(?P<class_call>\b(?P<class_name>rclassn?|classn?)\s*\()"
)
CHAR_RANGE = re.compile(rf"\(\s*({CHAR_LITERAL})\s*,\s*({CHAR_LITERAL})\s*\)")


def split_arguments(source: str) -> list[str]:
    result: list[str] = []
    start = 0
    depth = 0
    quote: str | None = None
    escaped = False
    for index, char in enumerate(source):
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'"}:
            quote = char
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
    raw_prefix = re.match(r'^r(#+)?"', expression)
    if raw_prefix:
        hashes = raw_prefix.group(1) or ""
        closing = '"' + hashes
        if not expression.endswith(closing):
            raise ValueError(f"unterminated Rust raw string, got {expression!r}")
        return expression[raw_prefix.end():-len(closing)]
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


def rust_char(expression: str) -> str:
    body = expression[1:-1].replace('"', '\\"')
    decoded = rust_string('"' + body + '"')
    if len(decoded) != 1:
        raise ValueError(f"expected one Rust character, got {expression!r}")
    return decoded


def class_witness(name: str, arguments: list[str]) -> str:
    if name.startswith("r"):
        ranges = [
            (rust_char(start), rust_char(end))
            for start, end in CHAR_RANGE.findall(arguments[0])
        ]
    else:
        ranges = [(rust_char(arguments[0]), rust_char(arguments[1]))]
    if not ranges:
        raise ValueError(f"no ranges found in glob class expression {arguments!r}")
    if name.endswith("n"):
        for candidate in "x0A!_ " + "z9":
            if not any(start <= candidate <= end for start, end in ranges):
                return candidate
        raise ValueError(f"could not choose a witness outside glob class {ranges!r}")
    return ranges[0][0]


def syntax_witness(pattern: str, expected_tokens: str) -> str:
    witness: list[str] = []
    for match in TOKEN.finditer(expected_tokens):
        if match.group("literal") is not None:
            witness.append(rust_char(match.group("literal")))
        elif match.group("any") is not None or match.group("zero") is not None:
            witness.append("x")
        elif match.group("recursive_prefix") is not None:
            witness.append("x/" if pattern.endswith("/") else "x")
        elif match.group("recursive_suffix") is not None:
            witness.append("/x")
        elif match.group("recursive_zero") is not None:
            witness.append("/x/" if not witness else "/")
        elif match.group("class_call") is not None:
            end = invocation_end(expected_tokens, match.end() - 1)
            arguments = split_arguments(expected_tokens[match.end():end])
            witness.append(class_witness(match.group("class_name"), arguments))
    if not witness:
        raise ValueError(f"no glob token witnesses found for {pattern!r}: {expected_tokens!r}")
    return "".join(witness)


def find_glob_class_close(pattern: str, start: int) -> int:
    index = start + 1
    if index < len(pattern) and pattern[index] in "!^":
        index += 1
    if index < len(pattern) and pattern[index] == "]":
        index += 1
    while index < len(pattern):
        if pattern.startswith("[:", index):
            posix_end = pattern.find(":]", index + 2)
            if posix_end >= 0:
                index = posix_end + 2
                continue
        if pattern[index] == "]":
            return index
        index += 1
    return -1


def glob_class_pattern_witness(contents: str) -> str:
    if contents.startswith("[:"):
        posix_end = contents.find(":]")
        if posix_end >= 0:
            name = contents[2:posix_end]
            witnesses = {
                "alnum": "a", "alpha": "A", "blank": " ", "cntrl": "\t",
                "digit": "0", "graph": "!", "lower": "a", "print": " ",
                "punct": "!", "space": " ", "upper": "A", "xdigit": "0",
            }
            if name in witnesses:
                return witnesses[name]
    negated = contents.startswith(("!", "^"))
    if negated:
        contents = contents[1:]
    if contents.startswith("]"):
        positive = "]"
    elif contents.startswith("-"):
        positive = "-"
    elif len(contents) >= 3 and contents[1] == "-":
        positive = contents[0]
    elif contents:
        positive = contents[0]
    else:
        raise ValueError("cannot choose a witness for an empty glob class")
    if not negated:
        return positive
    for candidate in "x0A!_ z9-":
        if candidate not in contents:
            return candidate
    raise ValueError(f"could not choose a witness outside glob class {contents!r}")


def find_glob_alternate(pattern: str, start: int) -> tuple[str, int]:
    depth = 1
    first_separator = -1
    index = start + 1
    escaped = False
    while index < len(pattern):
        char = pattern[index]
        if escaped:
            escaped = False
            index += 1
            continue
        if char == "\\":
            escaped = True
        elif char == "[":
            close = find_glob_class_close(pattern, index)
            if close >= 0:
                index = close + 1
                continue
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                branch_end = first_separator if first_separator >= 0 else index
                return pattern[start + 1:branch_end], index
        elif char == "," and depth == 1 and first_separator < 0:
            first_separator = index
        index += 1
    raise ValueError(f"unclosed glob alternate in {pattern!r}")


def glob_pattern_witness(pattern: str) -> str:
    witness: list[str] = []
    index = 0
    while index < len(pattern):
        char = pattern[index]
        if char == "\\" and index + 1 < len(pattern):
            witness.append(pattern[index + 1])
            index += 2
        elif pattern.startswith("**/", index):
            index += 3
        elif pattern.startswith("**", index):
            witness.append("x")
            index += 2
        elif char == "*" or char == "?":
            witness.append("x")
            index += 1
        elif char == "[":
            close = find_glob_class_close(pattern, index)
            if close < 0:
                raise ValueError(f"cannot make a CLI witness for unclosed class {pattern!r}")
            witness.append(glob_class_pattern_witness(pattern[index + 1:close]))
            index = close + 1
        elif char == "{":
            branch, close = find_glob_alternate(pattern, index)
            witness.append(glob_pattern_witness(branch))
            index = close + 1
        elif char == "}":
            index += 1
        else:
            witness.append(char)
            index += 1
    return "".join(witness)


def invocation_end(source: str, open_paren: int) -> int:
    depth = 1
    quote: str | None = None
    escaped = False
    index = open_paren + 1
    while index < len(source) and depth:
        char = source[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
        elif char in {'"', "'"}:
            quote = char
        elif char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
        index += 1
    if depth:
        raise ValueError("unterminated glob test invocation")
    return index - 1


def extract(source_path: Path, library_path: Path | None = None) -> list[dict[str, object]]:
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
        is_syntax = match.group(1) == "syntax"
        is_regex = match.group(1) == "toregex"
        pattern = rust_string(arguments[1])
        if is_syntax_error:
            path = ""
        elif is_syntax:
            path = syntax_witness(pattern, arguments[2])
        elif is_regex:
            path = "" if option_name == "UNCCLS" else glob_pattern_witness(pattern)
            if option_name == "CASEI":
                path = path.swapcase()
        else:
            path = rust_string(arguments[2])
        case = {
            "id": name,
            "kind": "syntax-error" if is_syntax_error else "syntax-match" if is_syntax else "regex-witness" if is_regex else match.group(1),
            "pattern": pattern,
            "path": path,
            "options": option_name,
            "source_line": source.count("\n", 0, match.start()) + 1,
        }
        if is_syntax_error:
            case["expected_error"] = arguments[2]
        if is_syntax:
            case["expected_tokens"] = arguments[2]
        if is_regex:
            case["expected_regex"] = rust_string(arguments[2])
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
    separator_test = re.search(r"(?m)^\s*fn class_literal_separator\(\)\s*\{", source)
    if separator_test:
        cases.append({
            "id": "class_literal_separator",
            "kind": "scenario-set",
            "scenarios": [
                {"pattern": "*[/]*", "path": "a/b", "matches": False},
                {"pattern": "[ -~]", "path": "a", "matches": True},
            ],
            "unrepresented_assertions": [
                "The API-only assertions use '/' as a candidate byte in '[^a]*' and '[ -~]'; filesystem traversal cannot produce that absolute-style path as a relative file."
            ],
            "source_line": source.count("\n", 0, separator_test.start()) + 1,
        })
    if library_path is not None:
        library_source = library_path.read_text(encoding="utf-8")
        basename_test = re.search(r"(?m)^\s*fn basename_regex_with_path_rules\(\)\s*\{", library_source)
        if basename_test:
            scenarios = []
            for pattern, expected_paths in (
                ("**/.venv*", {"src/.venv-new", "src/.venv.pyc", "src/nested/.venv.pyc"}),
                ("**/*.py[cod]", {"src/module.pyc", "src/nested/module.pyc", "src/.venv.pyc", "src/nested/.venv.pyc"}),
                ("src/*", {"src/module.pyc", "src/.venv-new", "src/.venv.pyc"}),
            ):
                for path in (
                    "src/module.pyc", "src/nested/module.pyc", "src/.venv-new",
                    "src/.venv.pyc", "src/nested/.venv.pyc",
                ):
                    scenarios.append({"pattern": pattern, "path": path, "matches": path in expected_paths})
            cases.append({
                "id": "basename_regex_with_path_rules",
                "kind": "scenario-set",
                "scenarios": scenarios,
                "source_line": library_source.count("\n", 0, basename_test.start()) + 1,
            })
    if not cases:
        raise ValueError(f"no glob match examples found in {source_path}")
    return cases


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--library-input", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    cases = extract(args.input, args.library_input)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps({"upstream_commit": "3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f", "cases": cases}, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"extracted {len(cases)} glob match cases to {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
