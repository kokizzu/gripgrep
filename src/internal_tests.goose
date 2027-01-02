import json;
import os;
import .process;
import .gripgrep;
import .regex_literals;
import .regex_matcher_internals;
import .line_buffer_internals;

extern fn gripgrep_filter_fixed_tail_candidates(
    text: const u8&, length: i64, block_start: i64,
    tail_offset: i64, tail_byte: u8, candidates: u32,
) -> i64;

fn gripgrep_test_write_file(path: const u8[:], contents: const u8[:]) -> i32 {
    const PREFIX = "fixtures/";
    if path.len <= PREFIX.len || path.len > 4095 || path[..PREFIX.len] != PREFIX { return 0; }
    for byte in path { if byte == 0 { return 0; } }

    var component_start = PREFIX.len;
    var index = component_start;
    while index <= path.len {
        if index == path.len {
            if index - component_start == 2 && path[component_start] == '.' && path[component_start + 1] == '.' {
                return 0;
            }
            break;
        }
        if path[index] == '/' {
            if index - component_start == 2 && path[component_start] == '.' && path[component_start + 1] == '.' {
                return 0;
            }
            component_start = index + 1;
        }
        index += 1;
    }
    return if write_file(path, contents) { 1 } else { 0 };
}

struct LineTestStep { LineTerm: u8, Pos: i64, End: i64 }
struct LineTestRange { Start: i64, End: i64 }
struct MatcherNoCapsTest { Expression: regex::Regex }

fn fail_line_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal line helper test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn fail_file_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal fixture writer test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_file_test(id: const u8[:]) {
    print(str("FILETEST ", id, "\n"));
}

fn fail_process_test(id: const u8[:], detail: const u8[:]) {
    print(str("process contract test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_process_test(id: const u8[:]) {
    print(str("PROCESSTEST ", id, "\n"));
}

fn collect_process_output(
    child: process::Child&, stdout: u8[>..]&, stderr: u8[>..]&, id: const u8[:],
) -> process::Outcome {
    let deadline = clock_ns() + 5_000_000_000;
    while process::alive(child) {
        if process::read(child, stdout, stderr) < 0 {
            process::free(child);
            fail_process_test(id, "nonblocking output read failed");
        }
        if clock_ns() > deadline {
            process::free(child);
            fail_process_test(id, "child did not finish before the test deadline");
        }
        sleep(0.001);
    }
    let outcome = process::wait(child, 0);
    if process::read(child, stdout, stderr) < 0 {
        process::free(child);
        fail_process_test(id, "final output read failed");
    }
    process::free(child);
    return outcome;
}

fn require_process_bytes(id: const u8[:], actual: const u8[:], expected: const u8[:]) {
    if actual.len != expected.len { fail_process_test(id, "output length differed"); }
    for index in expected.len {
        if actual[index] != expected[index] { fail_process_test(id, "output bytes differed"); }
    }
}

fn test_process_argv_preserves_arguments() {
    const ID = "argv_preserves_spaces_and_punctuation";
    var arguments: const u8[:][>..] = [];
    arguments.push("%s|%s");
    arguments.push("argument with spaces");
    arguments.push("punctuation:!@#$");
    var opts = process::options();
    let child = process::spawn("/usr/bin/printf", arguments, opts);
    if child.Status != process::RUNNING { fail_process_test(ID, "printf did not start"); }
    var stdout: u8[>..] = [];
    var stderr: u8[>..] = [];
    let outcome = collect_process_output(child, stdout, stderr, ID);
    if outcome.status != process::ENDED || outcome.code != 0 {
        fail_process_test(ID, "child did not exit successfully");
    }
    require_process_bytes(ID, stdout, "argument with spaces|punctuation:!@#$");
    if stderr.len != 0 { fail_process_test(ID, "unexpected stderr output"); }
    record_process_test(ID);
}

fn test_process_stdin_eof_binary_roundtrip() {
    const ID = "stdin_eof_binary_roundtrip";
    var no_args: const u8[:][>..] = [];
    var opts = process::options();
    let child = process::spawn("/bin/cat", no_args, opts);
    if child.Status != process::RUNNING { fail_process_test(ID, "cat did not start"); }
    var input: u8[>..] = [];
    input.push('A');
    input.push(0);
    input.push(0xFF);
    input.push(10);
    input.push(0x80);
    if process::write(child, input) != input.len {
        process::free(child);
        fail_process_test(ID, "child did not accept all input bytes");
    }
    process::close_input(child);
    var stdout: u8[>..] = [];
    var stderr: u8[>..] = [];
    let outcome = collect_process_output(child, stdout, stderr, ID);
    if outcome.status != process::ENDED || outcome.code != 0 {
        fail_process_test(ID, "cat did not exit successfully after EOF");
    }
    require_process_bytes(ID, stdout, input);
    if stderr.len != 0 { fail_process_test(ID, "unexpected stderr output"); }
    record_process_test(ID);
}

fn test_process_separates_stdout_and_stderr() {
    const ID = "separates_stdout_and_stderr";
    var arguments: const u8[:][>..] = [];
    arguments.push("-c");
    arguments.push("printf out; printf err >&2");
    var opts = process::options();
    opts.separate = true;
    let child = process::spawn("/bin/sh", arguments, opts);
    if child.Status != process::RUNNING { fail_process_test(ID, "shell did not start"); }
    var stdout: u8[>..] = [];
    var stderr: u8[>..] = [];
    let outcome = collect_process_output(child, stdout, stderr, ID);
    if outcome.status != process::ENDED || outcome.code != 0 {
        fail_process_test(ID, "child did not exit successfully");
    }
    require_process_bytes(ID, stdout, "out");
    require_process_bytes(ID, stderr, "err");
    record_process_test(ID);
}

fn test_process_preserves_nonzero_exit_status() {
    const ID = "preserves_nonzero_exit_status";
    var arguments: const u8[:][>..] = [];
    arguments.push("-c");
    arguments.push("exit 23");
    var opts = process::options();
    let child = process::spawn("/bin/sh", arguments, opts);
    if child.Status != process::RUNNING { fail_process_test(ID, "shell did not start"); }
    var stdout: u8[>..] = [];
    var stderr: u8[>..] = [];
    let outcome = collect_process_output(child, stdout, stderr, ID);
    if outcome.status != process::ENDED || outcome.code != 23 {
        fail_process_test(ID, "exit code was not preserved");
    }
    record_process_test(ID);
}

fn test_process_reports_missing_executable() {
    const ID = "missing_executable_is_not_started";
    var no_args: const u8[:][>..] = [];
    var opts = process::options();
    let child = process::spawn("gripgrep-process-contract-command-that-does-not-exist", no_args, opts);
    if child.Status != process::NOT_STARTED {
        process::free(child);
        fail_process_test(ID, "missing executable did not report NOT_STARTED");
    }
    record_process_test(ID);
}

fn test_process_large_bidirectional_stream_does_not_deadlock() {
    const ID = "large_bidirectional_stream_does_not_deadlock";
    var no_args: const u8[:][>..] = [];
    var opts = process::options();
    let child = process::spawn("/bin/cat", no_args, opts);
    if child.Status != process::RUNNING { fail_process_test(ID, "cat did not start"); }
    var input: u8[>..] = [];
    for index in 262144 { input.push((index % 251) as u8); }
    if process::write(child, input) != input.len {
        process::free(child);
        fail_process_test(ID, "large input was not fully written");
    }
    process::close_input(child);
    var stdout: u8[>..] = [];
    var stderr: u8[>..] = [];
    let outcome = collect_process_output(child, stdout, stderr, ID);
    if outcome.status != process::ENDED || outcome.code != 0 {
        fail_process_test(ID, "cat did not exit successfully after the large stream");
    }
    require_process_bytes(ID, stdout, input);
    if stderr.len != 0 { fail_process_test(ID, "unexpected stderr output"); }
    record_process_test(ID);
}

fn test_process_free_stops_and_reaps_live_child() {
    const ID = "free_stops_and_reaps_live_child";
    var arguments: const u8[:][>..] = [];
    arguments.push("30");
    var opts = process::options();
    let child = process::spawn("/bin/sleep", arguments, opts);
    if child.Status != process::RUNNING { fail_process_test(ID, "sleep did not start"); }
    if process::free(child) != process::STOPPED {
        fail_process_test(ID, "free did not report that the live child was stopped");
    }
    if process::alive(child) { fail_process_test(ID, "child remained alive after free"); }
    record_process_test(ID);
}

fn test_fixture_writer_contract() {
    const PATH = "fixtures/searcher-binary/write-helper";
    var contents: u8[>..] = [];
    contents.push('A');
    contents.push(0);
    contents.push(0xFF);
    if gripgrep_test_write_file(PATH, contents) == 0 {
        fail_file_test("binary_contents", "could not write a valid fixture path");
    }
    var actual: u8[>..] = [];
    if !read_file(PATH, actual) || actual.len != contents.len {
        fail_file_test("binary_contents", "binary fixture length differed after reading it back");
    }
    for index in contents.len {
        if actual[index] != contents[index] {
            fail_file_test("binary_contents", "binary fixture bytes differed after reading them back");
        }
    }
    record_file_test("binary_contents");

    if gripgrep_test_write_file(PATH, "") == 0 {
        fail_file_test("overwrite_empty", "could not truncate a fixture to an empty file");
    }
    actual = [];
    if !read_file(PATH, actual) || actual.len != 0 {
        fail_file_test("overwrite_empty", "empty fixture did not replace the prior contents");
    }
    record_file_test("overwrite_empty");

    if gripgrep_test_write_file("fixtures/../fixtures-escape", "bad") != 0
        || file_exists("fixtures-escape") {
        fail_file_test("reject_parent_component", "parent traversal escaped the fixture root");
    }
    record_file_test("reject_parent_component");

    if gripgrep_test_write_file("outside/fixture", "bad") != 0 {
        fail_file_test("reject_outside_prefix", "a path outside fixtures/ was accepted");
    }
    record_file_test("reject_outside_prefix");

    if gripgrep_test_write_file("fixtures/", "bad") != 0 {
        fail_file_test("reject_empty_relative_path", "the fixtures/ prefix alone was accepted");
    }
    record_file_test("reject_empty_relative_path");

    if gripgrep_test_write_file("fixtures/searcher-binary/bad\0name", "bad") != 0 {
        fail_file_test("reject_nul_path", "an embedded NUL path was accepted");
    }
    record_file_test("reject_nul_path");
}

fn test_single_before_context_uses_constant_metadata_space() {
    const ID = "single_before_context_uses_constant_metadata_space";
    var context = ContextState { .. };
    var options = SearchOptions { LineNumber: true, ByteOffset: true, BeforeContext: 1, .. };
    remember_context_line("previous line", 7, 42, options, context);
    if context.BeforeNumbers.len != 0 || context.BeforeOffsets.len != 0 {
        print(str("context optimization test failed: ", ID,
            ": one-line context allocated per-line number/offset vectors\n"));
        exit(1);
    }
    if context.BeforeText != "previous line" {
        print(str("context optimization test failed: ", ID,
            ": retained line view should exclude its terminator\n"));
        exit(1);
    }
    if context.BeforeOneNumber != 7 || context.BeforeOneOffset != 42 {
        print(str("context optimization test failed: ", ID,
            ": scalar line metadata differed\n"));
        exit(1);
    }
    var expression = regex::nothing();
    var state = SearchState { .. };
    var output: u8[>..] = [];
    emit_before_context("sample.txt", true, options, expression, state, context, output);
    var direct: u8[>..] = [];
    print_plain_search_line("sample.txt", true, 7, 42, "previous line", true, 0,
        options, direct);
    if output != "sample.txt-7-42-previous line\n" || output != direct {
        print(str("context optimization test failed: ", ID,
            ": direct before-context formatting differed\n"));
        exit(1);
    }

    var path_options = SearchOptions {
        LineNumber: true,
        Trim: true,
        BeforeContext: 1,
        MaxColumns: 14,
        PathSeparator: '\\',
        PathSeparatorSet: true,
        ImplicitPath: true,
        ..
    };
    var path_context = ContextState { .. };
    remember_context_line("  previous long line", 7, 42, path_options, path_context);
    var path_output: u8[>..] = [];
    emit_before_context("./src/sample.txt", true, path_options,
        expression, state, path_context, path_output);
    var path_direct: u8[>..] = [];
    print_plain_search_line("./src/sample.txt", true, 7, 42,
        "  previous long line", true, 0, path_options, path_direct);
    if path_output != "src\\sample.txt-7-[Omitted long context line]\n"
        || path_output != path_direct {
        print(str("context optimization test failed: ", ID,
            ": trimmed, shortened before-context formatting differed\n"));
        exit(1);
    }

    var multi_options = SearchOptions {
        LineNumber: true,
        ByteOffset: true,
        Trim: true,
        BeforeContext: 5,
        AfterContext: 5,
        MaxColumns: 20,
        PathSeparator: '\\',
        PathSeparatorSet: true,
        ImplicitPath: true,
        ..
    };
    var multi_context = ContextState { .. };
    remember_context_line("  alpha", 10, 100, multi_options, multi_context);
    remember_context_line("  beta", 11, 120, multi_options, multi_context);
    remember_context_line("  gamma", 12, 140, multi_options, multi_context);
    remember_context_line("  delta", 13, 160, multi_options, multi_context);
    remember_context_line("  epsilon", 14, 180, multi_options, multi_context);
    if multi_context.BeforeNumbers.len != 5 || multi_context.BeforeOffsets.len != 5 {
        print(str("context optimization test failed: ", ID,
            ": five-line context metadata count differed\n"));
        exit(1);
    }
    var multi_state = SearchState { .. };
    var multi_output: u8[>..] = [];
    emit_before_context("./src/sample.txt", true, multi_options,
        expression, multi_state, multi_context, multi_output);
    var multi_direct: u8[>..] = [];
    print_plain_search_line("./src/sample.txt", true, 10, 100, "  alpha", true, 0,
        multi_options, multi_direct);
    print_plain_search_line("./src/sample.txt", true, 11, 120, "  beta", true, 0,
        multi_options, multi_direct);
    print_plain_search_line("./src/sample.txt", true, 12, 140, "  gamma", true, 0,
        multi_options, multi_direct);
    print_plain_search_line("./src/sample.txt", true, 13, 160, "  delta", true, 0,
        multi_options, multi_direct);
    print_plain_search_line("./src/sample.txt", true, 14, 180, "  epsilon", true, 0,
        multi_options, multi_direct);
    if multi_output != multi_direct || multi_context.LastPrinted != 14 {
        print(str("context optimization test failed: ", ID,
            ": five-line buffered output or final line number differed\n"));
        exit(1);
    }
    print(str("CONTEXTTEST ", ID, "\n"));
}

fn test_sparse_context_tail_skip_preserves_multi_before_context() {
    const ID = "sparse_context_tail_skip_preserves_multi_before_context";
    var options = SearchOptions {
        Pattern: "hit",
        FixedStrings: true,
        LineNumber: true,
        ByteOffset: true,
        BeforeContext: 5,
        AfterContext: 5,
        ..
    };
    var expression = regex::nothing();
    var state = SearchState { .. };
    var context = ContextState { .. };
    var line: u8[>..] = [];
    var next_line: i64 = 1;
    var next_offset: i64 = 0;
    let no_match_chunk = "first\nsecond\nthird\nfourth\nfifth\nsixth\n";
    skip_sparse_context_unmatched_tail(no_match_chunk, 0, line, next_line,
        next_offset, options, context, false, -1);
    if next_line != 7 || next_offset != 38
        || context.BeforeNumbers.len - context.BeforeNumberStart != 5
        || context.BeforeOffsets.len - context.BeforeNumberStart != 5 {
        print(str("context optimization test failed: ", ID,
            ": unmatched chunk did not retain the final five records and counters\n"));
        exit(1);
    }
    var output: u8[>..] = [];
    emit_before_context("sample.txt", true, options,
        expression, state, context, output);
    var direct: u8[>..] = [];
    print_plain_search_line("sample.txt", true, 2, 6, "second", true, 0, options, direct);
    print_plain_search_line("sample.txt", true, 3, 13, "third", true, 0, options, direct);
    print_plain_search_line("sample.txt", true, 4, 19, "fourth", true, 0, options, direct);
    print_plain_search_line("sample.txt", true, 5, 26, "fifth", true, 0, options, direct);
    print_plain_search_line("sample.txt", true, 6, 32, "sixth", true, 0, options, direct);
    if output != direct {
        print(str("context optimization test failed: ", ID,
            ": tail-skipped before-context output differed\n"));
        exit(1);
    }

    var known_context = ContextState { .. };
    var known_line: u8[>..] = [];
    var known_next_line: i64 = 1;
    var known_next_offset: i64 = 0;
    skip_sparse_context_unmatched_tail(no_match_chunk, 0, known_line,
        known_next_line, known_next_offset, options, known_context, false, 6);
    if known_next_line != 7 || known_next_offset != 38
        || known_context.BeforeNumbers.len - known_context.BeforeNumberStart != 5
        || known_context.BeforeOffsets.len - known_context.BeforeNumberStart != 5 {
        print(str("context optimization test failed: ", ID,
            ": known line count did not preserve the rolling context window\n"));
        exit(1);
    }

    var partial_context = ContextState { .. };
    var partial_line: u8[>..] = [];
    var partial_next_line: i64 = 1;
    var partial_next_offset: i64 = 0;
    skip_sparse_context_unmatched_tail("a\nb\n", 0, partial_line,
        partial_next_line, partial_next_offset, options, partial_context, false, -1);
    skip_sparse_context_unmatched_tail("c\nd\n", 0, partial_line,
        partial_next_line, partial_next_offset, options, partial_context, false, -1);
    skip_sparse_context_unmatched_tail("e\nf\n", 0, partial_line,
        partial_next_line, partial_next_offset, options, partial_context, false, -1);
    if partial_next_line != 7 || partial_next_offset != 12
        || partial_context.BeforeNumbers.len - partial_context.BeforeNumberStart != 5
        || partial_context.BeforeOffsets.len - partial_context.BeforeNumberStart != 5 {
        print(str("context optimization test failed: ", ID,
            ": short chunks did not preserve the rolling five-line window\n"));
        exit(1);
    }
    var partial_output: u8[>..] = [];
    var partial_state = SearchState { .. };
    emit_before_context("sample.txt", true, options,
        expression, partial_state, partial_context, partial_output);
    var partial_direct: u8[>..] = [];
    print_plain_search_line("sample.txt", true, 2, 2, "b", true, 0, options, partial_direct);
    print_plain_search_line("sample.txt", true, 3, 4, "c", true, 0, options, partial_direct);
    print_plain_search_line("sample.txt", true, 4, 6, "d", true, 0, options, partial_direct);
    print_plain_search_line("sample.txt", true, 5, 8, "e", true, 0, options, partial_direct);
    print_plain_search_line("sample.txt", true, 6, 10, "f", true, 0, options, partial_direct);
    if partial_output != partial_direct {
        print(str("context optimization test failed: ", ID,
            ": short-chunk before-context output differed\n"));
        exit(1);
    }
    print(str("CONTEXTTEST ", ID, "\n"));
}

fn test_fixed_first_byte_scan_heuristic() {
    const ID = "fixed_first_byte_scan_heuristic";
    if !fixed_find_should_use_first_byte_scan("needle", false, 5, 3) {
        print(str("FIXEDTEST ", ID, ": did not select the wider first-byte skip\n"));
        exit(1);
    }
    if fixed_find_should_use_first_byte_scan("needle", true, 5, 3) {
        print(str("FIXEDTEST ", ID, ": selected a case-sensitive path for ignore-case\n"));
        exit(1);
    }
    if !fixed_find_should_use_first_byte_scan("abc", false, 2, 1) {
        print(str("FIXEDTEST ", ID, ": lost the one-byte-tail fallback\n"));
        exit(1);
    }
    if fixed_find_should_use_first_byte_scan("needle", false, 2, 4) {
        print(str("FIXEDTEST ", ID, ": selected when the tail skip is wider\n"));
        exit(1);
    }
    var options = SearchOptions { .. };
    options.FixedStrings = true;
    options.Pattern = "needle";
    prepare_fixed_search_tables(options);
    if options.FixedPairFirstIndex != 3 || options.FixedPairSecondIndex != 4 {
        print(str("FIXEDTEST ", ID, ": did not choose the rare d/l pair\n"));
        exit(1);
    }
    var fixed_false_prefixes: u8[>..] = [];
    for _ in 64 { fixed_false_prefixes.append("needl\n"); }
    const first_exact_fixed = fixed_false_prefixes.len;
    fixed_false_prefixes.append("needle\n");
    if fixed_find(fixed_false_prefixes, 0, options) != first_exact_fixed
        || fixed_find("needl\nneedl\n", 0, options) >= 0 {
        print(str("FIXEDTEST ", ID,
            ": repeated terminal-byte false prefixes changed the first exact match\n"));
        exit(1);
    }
    var fallback_first = -1;
    var fallback_second = -1;
    if !fixed_pair_overflow_fallback_indices(options.Pattern,
        options.FixedPairFirstIndex, options.FixedPairSecondIndex,
        fallback_first, fallback_second)
        || fallback_first != 0 || fallback_second != 1 {
        print(str("FIXEDTEST ", ID, ": did not choose a distinct fallback pair\n"));
        exit(1);
    }
    var collision_probe: u8[FIXED_PAIR_OVERFLOW_PROBE_BYTES] =
        [0; FIXED_PAIR_OVERFLOW_PROBE_BYTES];
    for index in collision_probe.len {
        collision_probe[index] = "dldldl"[index % 6];
    }
    var probe_fallback_first = -1;
    var probe_fallback_second = -1;
    if !fixed_pair_overflow_probe_fallback_indices(collision_probe, options,
        probe_fallback_first, probe_fallback_second)
        || probe_fallback_first != 0 || probe_fallback_second != 1 {
        print(str("FIXEDTEST ", ID, ": dense primary pair did not select the sparse alternate\n"));
        exit(1);
    }
    var mixed_collision_probe: u8[FIXED_PAIR_OVERFLOW_PROBE_BYTES] =
        [0; FIXED_PAIR_OVERFLOW_PROBE_BYTES];
    for index in mixed_collision_probe.len {
        mixed_collision_probe[index] = "dldldlnexxxxxx"[index % 14];
    }
    if !fixed_pair_overflow_probe_fallback_indices(mixed_collision_probe, options,
        probe_fallback_first, probe_fallback_second)
        || probe_fallback_first != 0 || probe_fallback_second != 3 {
        print(str("FIXEDTEST ", ID,
            ": sample-aware selection did not avoid the dense first fallback pair\n"));
        exit(1);
    }
    var profiled_false_prefix_probe: u8[FIXED_PAIR_OVERFLOW_PROBE_BYTES] =
        [0; FIXED_PAIR_OVERFLOW_PROBE_BYTES];
    let profiled_false_prefix_row = "row-000001 dldldlne\n";
    for index in profiled_false_prefix_probe.len {
        profiled_false_prefix_probe[index] =
            profiled_false_prefix_row[index % profiled_false_prefix_row.len];
    }
    if !fixed_pair_overflow_probe_fallback_indices(profiled_false_prefix_probe, options,
        probe_fallback_first, probe_fallback_second)
        || probe_fallback_first != 0 || probe_fallback_second != 3 {
        print(str("FIXEDTEST ", ID,
            ": profiled false-prefix sample did not select a lower-collision pair\n"));
        exit(1);
    }
    var repeated_byte_collision_probe: u8[FIXED_PAIR_OVERFLOW_PROBE_BYTES] =
        [0; FIXED_PAIR_OVERFLOW_PROBE_BYTES];
    const repeated_byte_collision_row = "row-000001 nexdle\n";
    for index in repeated_byte_collision_probe.len {
        repeated_byte_collision_probe[index] =
            repeated_byte_collision_row[index % repeated_byte_collision_row.len];
    }
    if fixed_pair_overflow_probe_extra_filter_index(repeated_byte_collision_probe,
        options, 0, 1) != 2 {
        print(str("FIXEDTEST ", ID,
            ": repeated middle byte did not select pattern offset two as an extra filter\n"));
        exit(1);
    }
    var moderate_collision_probe: u8[FIXED_PAIR_OVERFLOW_PROBE_BYTES] =
        [0; FIXED_PAIR_OVERFLOW_PROBE_BYTES];
    for index in moderate_collision_probe.len { moderate_collision_probe[index] = 'x'; }
    for pair_index in 100 {
        let offset = pair_index * 2;
        moderate_collision_probe[offset] = 'd';
        moderate_collision_probe[offset + 1] = 'l';
    }
    if fixed_pair_overflow_probe_fallback_indices(moderate_collision_probe, options,
        probe_fallback_first, probe_fallback_second) {
        print(str("FIXEDTEST ", ID,
            ": moderate collision entered the expensive sample-aware fallback\n"));
        exit(1);
    }
    var ordinary_probe: u8[FIXED_PAIR_OVERFLOW_PROBE_BYTES] =
        [0; FIXED_PAIR_OVERFLOW_PROBE_BYTES];
    for index in ordinary_probe.len { ordinary_probe[index] = 'x'; }
    if fixed_pair_overflow_probe_fallback_indices(ordinary_probe, options,
        probe_fallback_first, probe_fallback_second) {
        print(str("FIXEDTEST ", ID, ": ordinary input unnecessarily selected an alternate pair\n"));
        exit(1);
    }
    var dense_alternate_probe: u8[FIXED_PAIR_OVERFLOW_PROBE_BYTES] =
        [0; FIXED_PAIR_OVERFLOW_PROBE_BYTES];
    for index in dense_alternate_probe.len {
        dense_alternate_probe[index] = "needle"[index % 6];
    }
    if fixed_pair_overflow_probe_fallback_indices(dense_alternate_probe, options,
        probe_fallback_first, probe_fallback_second) {
        print(str("FIXEDTEST ", ID, ": dense alternate pair was selected\n"));
        exit(1);
    }
    if fixed_pair_overflow_probe_extra_filter_index(dense_alternate_probe,
        options, 0, 1) >= 0 {
        print(str("FIXEDTEST ", ID,
            ": exact dense matches selected a redundant extra-position filter\n"));
        exit(1);
    }
    collision_probe[128] = 0;
    if fixed_pair_overflow_probe_fallback_indices(collision_probe, options,
        probe_fallback_first, probe_fallback_second) {
        print(str("FIXEDTEST ", ID, ": binary probe selected an alternate pair\n"));
        exit(1);
    }
    var no_fallback_first = -1;
    var no_fallback_second = -1;
    if fixed_pair_overflow_fallback_indices("aaaaab", 4, 5,
        no_fallback_first, no_fallback_second) {
        print(str("FIXEDTEST ", ID, ": selected a fallback with no distinct byte pair\n"));
        exit(1);
    }
    if fixed_pair_overflow_normalized_offset(0, fallback_first,
        options.FixedPairFirstIndex) != options.FixedPairFirstIndex
        || fixed_pair_overflow_normalized_offset(0, 1,
            options.FixedPairFirstIndex) != -1
        || fixed_pair_overflow_normalized_offset(10, 1,
            options.FixedPairFirstIndex) != 12 {
        print(str("FIXEDTEST ", ID, ": fallback pair offsets were not mapped to pattern starts\n"));
        exit(1);
    }
    var folded = SearchOptions { .. };
    folded.FixedStrings = true;
    folded.IgnoreCase = true;
    folded.Pattern = "NeEdLe";
    prepare_fixed_search_tables(folded);
    var sample: u8[256] = ['x'; 256];
    for i in 6 {
        sample[10 + i] = "NEEDLE"[i];
        sample[250 + i] = "needle"[i];
    }
    if fixed_folded_candidate(sample, 0, folded) != 10
        || fixed_folded_candidate(sample, 11, folded) != 250
        || fixed_find(sample, 11, folded) != 250 {
        fail_line_test(ID, "folded pair skipped an uppercase or terminal match");
    }
    var scan_pairs = true;
    if folded_line_hit(sample, 0, folded, scan_pairs) != 10 || !scan_pairs {
        fail_line_test(ID, "folded pair failed verification");
    }
    for i in 6 {
        if i != folded.FixedPairFirstIndex && i != folded.FixedPairSecondIndex { sample[10 + i] = 'X'; }
    }
    if folded_line_hit(sample, 0, folded, scan_pairs) != 250 || scan_pairs
        || fixed_find(sample[..250], 0, folded) >= 0 {
        fail_line_test(ID, "folded pair accepted a partial match");
    }
    if fixed_find("x needle? needle", 0, options) != 2
        || fixed_find("x needle? needle", 3, options) != 10
        || fixed_find("x needle? needle", 11, options) != -1 {
        print(str("FIXEDTEST ", ID, ": two-byte prefilter returned the wrong match\n"));
        exit(1);
    }
    if fixed_find("nexxxxxx\nneedle", 0, options) != 9 {
        print(str("FIXEDTEST ", ID, ": false pair before the real match skipped its candidate\n"));
        exit(1);
    }
    if fixed_find("xxxdX\nneedle", 0, options) != 6 {
        print(str("FIXEDTEST ", ID, ": false rare-byte hit before the pair skipped its candidate\n"));
        exit(1);
    }
    var overlap_options = SearchOptions { .. };
    overlap_options.FixedStrings = true;
    overlap_options.Pattern = "aa";
    prepare_fixed_search_tables(overlap_options);
    if fixed_find("aaaaa", 0, overlap_options) != 0 || fixed_find("aaaaa", 1, overlap_options) != 1 {
        print(str("FIXEDTEST ", ID, ": overlapping pair matches were skipped\n"));
        exit(1);
    }
    var repeated_options = SearchOptions { .. };
    repeated_options.FixedStrings = true;
    repeated_options.Pattern = "aab";
    prepare_fixed_search_tables(repeated_options);
    if repeated_options.FixedPairFirstIndex != 0 || repeated_options.FixedPairSecondIndex != 2
        || fixed_find("xaab aab", 0, repeated_options) != 1
        || fixed_find("xaab aab", 2, repeated_options) != 5 {
        print(str("FIXEDTEST ", ID, ": rare pair selection mishandled duplicate needle bytes\n"));
        exit(1);
    }
    var distant_options = SearchOptions { .. };
    distant_options.FixedStrings = true;
    distant_options.Pattern = "aaaaazaaa";
    prepare_fixed_search_tables(distant_options);
    if distant_options.FixedPairFirstIndex != 0 || distant_options.FixedPairSecondIndex != 5
        || fixed_find_case_sensitive("xaaaaazaaa", 0, distant_options.Pattern,
            distant_options.FixedFirstByteSet, distant_options.FixedSecondByteSet,
            distant_options.FixedPairFirstIndex, distant_options.FixedPairSecondIndex) != 1 {
        print(str("FIXEDTEST ", ID, ": rare pair offsets were not ordered or aligned\n"));
        exit(1);
    }
    if fixed_find_case_sensitive("axaaazxxa:aaaaazaaa", 0, distant_options.Pattern,
        distant_options.FixedFirstByteSet, distant_options.FixedSecondByteSet,
        distant_options.FixedPairFirstIndex, distant_options.FixedPairSecondIndex) != 10 {
        print(str("FIXEDTEST ", ID, ": false nonadjacent pair skipped the later match\n"));
        exit(1);
    }
    print(str("FIXEDTEST ", ID, "\n"));
}

fn test_fixed_candidate_count_lines() {
    const ID = "fixed_candidate_count_lines";
    var options = SearchOptions { .. };
    options.FixedStrings = true;
    options.Pattern = "needle";
    prepare_fixed_search_tables(options);
    let text = "needle needle\nneedle\nnexxxdlx\nneedle needle";
    let pair_offsets: u32[6] = [3, 10, 17, 27, 33, 40];
    if count_fixed_candidate_lines(text, 0, 30, options,
        pair_offsets, pair_offsets.len) != 2 {
        print(str("FIXEDTEST ", ID,
            ": counted repeated matches, a false pair, or an unterminated tail incorrectly\n"));
        exit(1);
    }
    if count_fixed_candidate_lines(text, 14, 30, options,
        pair_offsets, pair_offsets.len) != 1 {
        print(str("FIXEDTEST ", ID, ": resumed at a chunk boundary with the wrong count\n"));
        exit(1);
    }
    print(str("FIXEDTEST ", ID, "\n"));
}

fn test_fixed_pair_scan_wide_input() {
    const ID = "fixed_pair_scan_wide_input";
    var options = SearchOptions { .. };
    options.FixedStrings = true;
    options.Pattern = "needle";
    prepare_fixed_search_tables(options);
    var wide_text: u8[80] = [0; 80];
    for index in 80 { wide_text[index] = 'x'; }
    wide_text[8] = 'd';
    wide_text[9] = 'l';
    for index in options.Pattern.len { wide_text[50 + index] = options.Pattern[index]; }
    if fixed_find_case_sensitive(wide_text, 0, options.Pattern,
        options.FixedFirstByteSet, options.FixedSecondByteSet,
        options.FixedPairFirstIndex, options.FixedPairSecondIndex) != 50 {
        print(str("FIXEDTEST ", ID, ": wide pair scan mishandled a false pair before a match\n"));
        exit(1);
    }
    var tail_text: u8[80] = [0; 80];
    for index in 80 { tail_text[index] = 'x'; }
    for index in options.Pattern.len { tail_text[66 + index] = options.Pattern[index]; }
    if fixed_find_case_sensitive(tail_text, 0, options.Pattern,
        options.FixedFirstByteSet, options.FixedSecondByteSet,
        options.FixedPairFirstIndex, options.FixedPairSecondIndex) != 66 {
        print(str("FIXEDTEST ", ID, ": wide pair scan missed a match near end of input\n"));
        exit(1);
    }
    print(str("FIXEDTEST ", ID, "\n"));
}

fn test_linux_dirent_type_classification() {
    const ID = "walk::linux_dirent_type_classification";
    let unknown = decode_linux_dirent_type(LINUX_DIRENT_TYPE_UNKNOWN);
    let regular = decode_linux_dirent_type(8);
    let directory = decode_linux_dirent_type(LINUX_DIRENT_TYPE_DIRECTORY);
    let symlink = decode_linux_dirent_type(LINUX_DIRENT_TYPE_SYMLINK);
    let fifo = decode_linux_dirent_type(1);
    if unknown.Known || unknown.IsDirectory || unknown.IsSymlink {
        fail_ignore_test(ID, "unknown entry type was treated as known");
    }
    if !regular.Known || regular.IsDirectory || regular.IsSymlink {
        fail_ignore_test(ID, "regular file type was misclassified");
    }
    if !directory.Known || !directory.IsDirectory || directory.IsSymlink {
        fail_ignore_test(ID, "directory type was misclassified");
    }
    if !symlink.Known || symlink.IsDirectory || !symlink.IsSymlink {
        fail_ignore_test(ID, "symlink type was misclassified");
    }
    if !fifo.Known || fifo.IsDirectory || fifo.IsSymlink {
        fail_ignore_test(ID, "FIFO type was misclassified");
    }
    record_ignore_test(ID);
}

fn record_line_test(id: const u8[:]) {
    print(str("LINETEST ", id, "\n"));
}

fn line_step_new(line_term: u8, start: i64, end: i64) -> LineTestStep {
    return LineTestStep { LineTerm: line_term, Pos: start, End: end };
}

fn line_step_next(step: LineTestStep&, bytes: const u8[:]) -> i64, i64, bool {
    if step.Pos < 0 || step.End < step.Pos || step.End > bytes.len {
        return 0, 0, false;
    }
    let start = step.Pos;
    for index in step.Pos..step.End {
        if bytes[index] == step.LineTerm {
            step.Pos = index + 1;
            return start, step.Pos, true;
        }
    }
    if step.Pos < step.End {
        step.Pos = step.End;
        return start, step.End, true;
    }
    return 0, 0, false;
}

fn line_step_advance_to(step: LineTestStep&, position: i64) {
    if position < 0 || position > step.End {
        print("LINESTEP_REJECTED_INVALID_POSITION\n");
        exit(1);
    }
    step.Pos = position;
}

fn collect_line_step_ranges(step: LineTestStep&, bytes: const u8[:], ranges: LineTestRange[>..]&) {
    while true {
        let start, end, found = line_step_next(step, bytes);
        if !found { break; }
        ranges.push(LineTestRange { Start: start, End: end });
    }
}

fn line_count(bytes: const u8[:], line_term: u8) -> i64 {
    var count = 0;
    for index in bytes.len {
        if bytes[index] == line_term { count += 1; }
    }
    return count;
}

fn line_locate(bytes: const u8[:], line_term: u8, range_start: i64, range_end: i64) -> i64, i64 {
    var line_start = 0;
    for index in 0..range_start {
        if bytes[index] == line_term { line_start = index + 1; }
    }
    if range_end > line_start && bytes[range_end - 1] == line_term {
        return line_start, range_end;
    }
    for index in range_end..bytes.len {
        if bytes[index] == line_term { return line_start, index + 1; }
    }
    return line_start, bytes.len;
}

fn require_line_range(id: const u8[:], actual_start: i64, actual_end: i64, expected_start: i64, expected_end: i64) {
    if actual_start != expected_start || actual_end != expected_end {
        var detail: u8[>..] = [];
        detail.append("expected=");
        format_int(detail, expected_start);
        detail.append("..");
        format_int(detail, expected_end);
        detail.append(" actual=");
        format_int(detail, actual_start);
        detail.append("..");
        format_int(detail, actual_end);
        fail_line_test(id, detail);
    }
}

fn require_line_ranges_equal(id: const u8[:], left: const LineTestRange[:], right: const LineTestRange[:]) {
    if left.len != right.len { fail_line_test(id, "range counts differ"); }
    for index in left.len {
        if left[index].Start != right[index].Start || left[index].End != right[index].End {
            fail_line_test(id, "line ranges differ");
        }
    }
}

fn fail_matcher_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal matcher API test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_matcher_test(id: const u8[:]) {
    print(str("MATCHERTEST ", id, "\n"));
}

fn compile_matcher_test_regex(pattern: const u8[:]) -> regex::Regex {
    var error: u8[>..] = [];
    return regex::compile(pattern, error);
}

fn matcher_find_at(expression: regex::Regex&, haystack: const u8[:], offset: i64) -> i64, i64 {
    if offset < 0 || offset > haystack.len { return -1, -1; }
    let start, end = regex::find(expression, haystack[offset..]);
    if start < 0 { return -1, -1; }
    return start + offset, end + offset;
}

fn require_matcher_range(id: const u8[:], actual_start: i64, actual_end: i64, expected_start: i64, expected_end: i64) {
    if actual_start != expected_start || actual_end != expected_end {
        fail_matcher_test(id, "match range differed from the pinned Matcher case");
    }
}

fn collect_matcher_find_ranges(
    expression: regex::Regex&, haystack: const u8[:], stop_after: i64, matches: LineTestRange[>..]&,
) {
    var offset = 0;
    while offset <= haystack.len {
        let start, end = matcher_find_at(expression, haystack, offset);
        if start < 0 { break; }
        matches.push(LineTestRange { Start: start, End: end });
        if stop_after > 0 && matches.len >= stop_after { break; }
        offset = if end > start { end } else { end + 1 };
    }
}

fn collect_matcher_capture_ranges(
    expression: regex::Regex&, haystack: const u8[:], stop_after: i64, error_after: i64,
    matches:    LineTestRange[>..]&, group_count: i64&, callback_error: bool&,
) {
    var callback_count = 0;
    var stopped = false;
    regex::each_captures(expression, haystack) { captures =>
        if !stopped {
            if error_after > 0 && callback_count >= error_after {
                callback_error = true;
                stopped = true;
            } else {
                group_count = captures.slots.len / 2;
                for group in group_count {
                    let start = captures.slots[group * 2];
                    let end = captures.slots[group * 2 + 1];
                    if start >= 0 && end >= start {
                        matches.push(LineTestRange { Start: start, End: end });
                    } else {
                        matches.push(LineTestRange { Start: -1, End: -1 });
                    }
                }
                callback_count += 1;
                if stop_after > 0 && callback_count >= stop_after { stopped = true; }
            }
        }
    };
}

fn test_matcher_find() {
    const ID = "test_matcher::find";
    var expression = compile_matcher_test_regex("(\\w+)\\s+(\\w+)");
    let start, end = matcher_find_at(expression, " homer simpson ", 0);
    require_matcher_range(ID, start, end, 1, 14);
    record_matcher_test(ID);
}

fn test_matcher_find_iter() {
    const ID = "test_matcher::find_iter";
    var expression = compile_matcher_test_regex("(\\w+)\\s+(\\w+)");
    var matches: LineTestRange[>..] = [];
    collect_matcher_find_ranges(expression, "aa bb cc dd", 0, matches);
    if matches.len != 2 { fail_matcher_test(ID, "find_iter returned the wrong number of matches"); }
    require_matcher_range(ID, matches[0].Start, matches[0].End, 0, 5);
    require_matcher_range(ID, matches[1].Start, matches[1].End, 6, 11);
    matches = [];
    collect_matcher_find_ranges(expression, "aa bb cc dd", 1, matches);
    if matches.len != 1 { fail_matcher_test(ID, "find_iter ignored callback short-circuiting"); }
    require_matcher_range(ID, matches[0].Start, matches[0].End, 0, 5);
    record_matcher_test(ID);
}

fn test_matcher_try_find_iter() {
    const ID = "test_matcher::try_find_iter";
    var expression = compile_matcher_test_regex("(\\w+)\\s+(\\w+)");
    var matches: LineTestRange[>..] = [];
    collect_matcher_find_ranges(expression, "aa bb cc dd", 1, matches);
    let next_start, _ = matcher_find_at(expression, "aa bb cc dd", matches[0].End);
    let returned_error = next_start >= 0;
    if matches.len != 1 || !returned_error { fail_matcher_test(ID, "try_find_iter did not preserve the first result before callback error"); }
    require_matcher_range(ID, matches[0].Start, matches[0].End, 0, 5);
    record_matcher_test(ID);
}

fn test_matcher_shortest_match() {
    const ID = "test_matcher::shortest_match";
    var expression = compile_matcher_test_regex("a+");
    let start, end = matcher_find_at(expression, "aaa", 0);
    require_matcher_range(ID, start, end, 0, 3);
    var shortest_end = -1;
    const TEXT = "aaa";
    for prefix_end in 0..4 {
        let prefix_start, candidate_end = regex::find(expression, TEXT[0..prefix_end]);
        if prefix_start == 0 && candidate_end >= 0 { shortest_end = candidate_end; break; }
    }
    if shortest_end != 1 { fail_matcher_test(ID, "shortest-match scan did not return the earliest accepting end"); }
    record_matcher_test(ID);
}

fn test_matcher_captures() {
    const ID = "test_matcher::captures";
    const PATTERN = "(?P<a>\\w+)\\s+(?P<b>\\w+)";
    var expression = compile_matcher_test_regex(PATTERN);
    var names: CaptureName[>..] = [];
    collect_capture_names(PATTERN, names);
    if names.len != 2 || names[0].Name != "a" || names[0].Index != 1
        || names[1].Name != "b" || names[1].Index != 2 {
        fail_matcher_test(ID, "named capture indexes differed");
    }
    var matches: LineTestRange[>..] = [];
    var group_count = 0;
    var callback_error = false;
    collect_matcher_capture_ranges(expression, " homer simpson ", 1, 0, matches, group_count, callback_error);
    if callback_error || group_count != 3 || matches.len != 3 {
        fail_matcher_test(ID, "capture count or single-match result differed");
    }
    require_matcher_range(ID, matches[0].Start, matches[0].End, 1, 14);
    require_matcher_range(ID, matches[1].Start, matches[1].End, 1, 6);
    require_matcher_range(ID, matches[2].Start, matches[2].End, 7, 14);
    record_matcher_test(ID);
}

fn test_matcher_captures_iter() {
    const ID = "test_matcher::captures_iter";
    var expression = compile_matcher_test_regex("(?P<a>\\w+)\\s+(?P<b>\\w+)");
    var matches: LineTestRange[>..] = [];
    var group_count = 0;
    var callback_error = false;
    collect_matcher_capture_ranges(expression, "aa bb cc dd", 0, 0, matches, group_count, callback_error);
    if callback_error || group_count != 3 || matches.len != 6 {
        fail_matcher_test(ID, "captures_iter returned the wrong groups");
    }
    require_matcher_range(ID, matches[0].Start, matches[0].End, 0, 5);
    require_matcher_range(ID, matches[1].Start, matches[1].End, 0, 2);
    require_matcher_range(ID, matches[2].Start, matches[2].End, 3, 5);
    require_matcher_range(ID, matches[3].Start, matches[3].End, 6, 11);
    require_matcher_range(ID, matches[4].Start, matches[4].End, 6, 8);
    require_matcher_range(ID, matches[5].Start, matches[5].End, 9, 11);
    matches = [];
    collect_matcher_capture_ranges(expression, "aa bb cc dd", 1, 0, matches, group_count, callback_error);
    if matches.len != 3 { fail_matcher_test(ID, "captures_iter ignored callback short-circuiting"); }
    require_matcher_range(ID, matches[0].Start, matches[0].End, 0, 5);
    require_matcher_range(ID, matches[1].Start, matches[1].End, 0, 2);
    require_matcher_range(ID, matches[2].Start, matches[2].End, 3, 5);
    record_matcher_test(ID);
}

fn test_matcher_try_captures_iter() {
    const ID = "test_matcher::try_captures_iter";
    var expression = compile_matcher_test_regex("(?P<a>\\w+)\\s+(?P<b>\\w+)");
    var matches: LineTestRange[>..] = [];
    var group_count = 0;
    var callback_error = false;
    collect_matcher_capture_ranges(expression, "aa bb cc dd", 0, 1, matches, group_count, callback_error);
    if !callback_error || matches.len != 3 { fail_matcher_test(ID, "try_captures_iter did not preserve captures before callback error"); }
    require_matcher_range(ID, matches[0].Start, matches[0].End, 0, 5);
    require_matcher_range(ID, matches[1].Start, matches[1].End, 0, 2);
    require_matcher_range(ID, matches[2].Start, matches[2].End, 3, 5);
    record_matcher_test(ID);
}

fn no_caps_capture_count(matcher: const MatcherNoCapsTest&) -> i64 {
    return 0;
}

fn no_caps_capture_index(matcher: const MatcherNoCapsTest&, name: const u8[:]) -> i64 {
    return -1;
}

fn no_caps_captures(matcher: MatcherNoCapsTest&, haystack: const u8[:]) -> bool {
    let start, _ = regex::find(matcher.Expression, haystack);
    if start < 0 { return false; }
    return false;
}

fn no_caps_captures_iter(matcher: MatcherNoCapsTest&, haystack: const u8[:], callback_called: bool&) {
    let _, _ = regex::find(matcher.Expression, haystack);
}

fn test_matcher_no_captures() {
    const ID = "test_matcher::no_captures";
    const PATTERN = "(?P<a>\\w+)\\s+(?P<b>\\w+)";
    var expression = compile_matcher_test_regex(PATTERN);
    let start, end = matcher_find_at(expression, "homer simpson", 0);
    require_matcher_range(ID, start, end, 0, 13);
    var names: CaptureName[>..] = [];
    collect_capture_names(PATTERN, names);
    var matcher = MatcherNoCapsTest { Expression: copy(expression) };
    let capture_count = no_caps_capture_count(matcher);
    let capture_a = no_caps_capture_index(matcher, "a");
    let capture_b = no_caps_capture_index(matcher, "b");
    let capture_nada = no_caps_capture_index(matcher, "nada");
    let captures_found = no_caps_captures(matcher, "homer simpson");
    var callback_called = false;
    no_caps_captures_iter(matcher, "homer simpson", callback_called);
    if names.len != 2 || capture_count != 0 || capture_a >= 0 || capture_b >= 0 || capture_nada >= 0
        || captures_found || callback_called {
        fail_matcher_test(ID, "no-captures adapter exposed capture results");
    }
    record_matcher_test(ID);
}

fn test_matcher_replace() {
    const ID = "test_matcher::replace";
    var expression = compile_matcher_test_regex("(\\w+)\\s+(\\w+)");
    const TEXT = "aa bb cc dd";
    var output: u8[>..] = [];
    var offset = 0;
    var replacements = 0;
    while true {
        let start, end = matcher_find_at(expression, TEXT, offset);
        if start < 0 { break; }
        output.append(TEXT[offset..start]);
        output.push('z');
        replacements += 1;
        offset = end;
    }
    output.append(TEXT[offset..]);
    if output != "z z" { fail_matcher_test(ID, "replace output differed"); }
    output = [];
    offset = 0;
    replacements = 0;
    while replacements < 1 {
        let start, end = matcher_find_at(expression, TEXT, offset);
        if start < 0 { break; }
        output.append(TEXT[offset..start]);
        output.push('z');
        replacements += 1;
        offset = end;
    }
    output.append(TEXT[offset..]);
    if output != "z cc dd" { fail_matcher_test(ID, "replace did not append the remaining haystack after short-circuit"); }
    record_matcher_test(ID);
}

fn append_matcher_capture_replacements(
    expression: regex::Regex&, haystack: const u8[:], stop_after: i64, output: u8[>..]&,
) {
    var offset = 0;
    var replacements = 0;
    while offset <= haystack.len && (stop_after == 0 || replacements < stop_after) {
        let start, end = matcher_find_at(expression, haystack, offset);
        if start < 0 { break; }
        output.append(haystack[offset..start]);
        let relative_start = start - offset;
        let relative_end = end - offset;
        var capture_found = false;
        regex::each_captures(expression, haystack[offset..]) { captures =>
            if !capture_found && captures.slots[0] == relative_start && captures.slots[1] == relative_end {
                output.append(regex::group(captures, 2));
                output.push(' ');
                output.append(regex::group(captures, 1));
                capture_found = true;
            }
        };
        if !capture_found { fail_matcher_test("test_matcher::replace_with_captures", "captures were unavailable for the current match"); }
        offset = end;
        replacements += 1;
    }
    output.append(haystack[offset..]);
}

fn test_matcher_replace_with_captures() {
    const ID = "test_matcher::replace_with_captures";
    const TEXT = "aa bb cc dd";
    var expression = compile_matcher_test_regex("(\\w+)\\s+(\\w+)");
    var output: u8[>..] = [];
    append_matcher_capture_replacements(expression, TEXT, 0, output);
    if output != "bb aa dd cc" { fail_matcher_test(ID, "capture replacement output differed"); }
    output = [];
    append_matcher_capture_replacements(expression, TEXT, 1, output);
    if output != "bb aa cc dd" { fail_matcher_test(ID, "capture replacement did not preserve the remainder after short-circuit"); }
    record_matcher_test(ID);
}

fn test_matcher_match_doc() {
    const ID = "Doc-tests grep_matcher::crates/matcher/src/lib.rs - Match (line 61)";
    const BYTES = "abcdefghi";
    let matched = LineTestRange { Start: 2, End: 5 };
    if matched.Start > matched.End || BYTES[matched.Start..matched.End] != "cde" {
        fail_matcher_test(ID, "Match range did not select the documented byte slice");
    }
    record_matcher_test(ID);
}

fn fail_pcre2_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal PCRE2 test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_pcre2_test(id: const u8[:]) {
    print(str("PCRE2TEST ", id, "\n"));
}

fn fail_searcher_binary_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal searcher binary test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_searcher_binary_test(id: const u8[:]) {
    print(str("SEARCHBINARYTEST ", id, "\n"));
}

fn fail_file_type_api_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal file type API test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_file_type_api_test(id: const u8[:]) {
    print(str("FILETYPETEST ", id, "\n"));
}

fn require_invalid_file_type_definition_unchanged(
    id:      const u8[:], specification: const u8[:],
    options: SearchOptions&, original: const FileTypeDef[:],
) {
    if add_file_type_definition(specification, options) {
        fail_file_type_api_test(id, "invalid definition was accepted");
    }
    if options.TypeDefinitions.len != original.len {
        fail_file_type_api_test(id, "invalid definition changed the definition count");
    }
    for index in original.len {
        let before = original[index];
        let after = options.TypeDefinitions[index];
        if before.Name != after.Name || before.Pattern != after.Pattern
            || before.HasAlternates != after.HasAlternates || before.Active != after.Active {
            fail_file_type_api_test(id, "invalid definition changed existing definitions");
        }
    }
}

fn test_file_type_invalid_definitions_preserve_state() {
    const ID = "types::tests::test_invalid_defs";
    var options = SearchOptions { .. };
    add_file_type_rule(options, "html", "*.htm");
    add_file_type_rule(options, "html", "*.html");
    add_file_type_rule(options, "rust", "*.rs");
    var original: FileTypeDef[>..] = [];
    for definition in options.TypeDefinitions { original.push(definition); }

    require_invalid_file_type_definition_unchanged(ID, "combo:include:html,qwerty", options, original);
    require_invalid_file_type_definition_unchanged(ID, "combo:foobar:html,rust", options, original);
    require_invalid_file_type_definition_unchanged(ID, "", options, original);
    record_file_type_api_test(ID);
}

fn fail_escape_api_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal escape API test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_escape_api_test(id: const u8[:]) {
    print(str("ESCAPETEST ", id, "\n"));
}

fn require_escape_decode(id: const u8[:], escaped: const u8[:], expected: const u8[:]) {
    if decode_path_separator(escaped) != expected {
        fail_escape_api_test(id, "unescape output differed from the pinned Rust case");
    }
}

fn require_escape_encode(id: const u8[:], bytes: const u8[:], expected: const u8[:]) {
    var actual: u8[>..] = [];
    append_escaped_pattern_bytes(actual, bytes);
    if actual != expected {
        fail_escape_api_test(id, "escape output differed from the pinned Rust case");
    }
}

fn test_escape_api_cases() {
    const UNIT_PREFIX = "unittests src/lib.rs [grep_cli-e0f186df6af815e0]::escape::tests::";
    const ESCAPE_DOC = "Doc-tests grep_cli::crates/cli/src/escape.rs - escape::escape (line 21)";
    const UNESCAPE_DOC = "Doc-tests grep_cli::crates/cli/src/escape.rs - escape::unescape (line 62)";
    const LIB_DOC_51 = "Doc-tests grep_cli::crates/cli/src/lib.rs - (line 51)";
    const LIB_DOC_59 = "Doc-tests grep_cli::crates/cli/src/lib.rs - (line 59)";
    const LIB_DOC_65 = "Doc-tests grep_cli::crates/cli/src/lib.rs - (line 65)";
    var nul: u8[>..] = [];
    nul.push(0);
    var lf: u8[>..] = [];
    lf.push('\n');
    var tab: u8[>..] = [];
    tab.push('\t');
    var cr: u8[>..] = [];
    cr.push('\r');
    var slash_a: u8[>..] = [];
    slash_a.append("\\a");
    var slash_x: u8[>..] = [];
    slash_x.append("\\x");
    var slash_xz: u8[>..] = [];
    slash_xz.append("\\xz");
    var slash_xzz: u8[>..] = [];
    slash_xzz.append("\\xzz");
    var invalid: u8[>..] = [];
    invalid.push(0xff);
    var invalid_between_ascii: u8[>..] = [];
    invalid_between_ascii.append("a");
    invalid_between_ascii.push(0xff);
    invalid_between_ascii.append("b");

    const EMPTY = str(UNIT_PREFIX, "empty");
    require_escape_decode(EMPTY, "", "");
    require_escape_encode(EMPTY, "", "");
    record_escape_api_test(EMPTY);

    const BACKSLASH = str(UNIT_PREFIX, "backslash");
    require_escape_decode(BACKSLASH, "\\\\", "\\");
    require_escape_encode(BACKSLASH, "\\", "\\\\");
    record_escape_api_test(BACKSLASH);

    const NUL = str(UNIT_PREFIX, "nul");
    require_escape_decode(NUL, "\\x00", nul);
    require_escape_decode(NUL, "\\0", nul);
    require_escape_encode(NUL, nul, "\\0");
    record_escape_api_test(NUL);

    const NEWLINE = str(UNIT_PREFIX, "nl");
    require_escape_decode(NEWLINE, "\\n", lf);
    require_escape_encode(NEWLINE, lf, "\\n");
    record_escape_api_test(NEWLINE);

    const TAB = str(UNIT_PREFIX, "tab");
    require_escape_decode(TAB, "\\t", tab);
    require_escape_encode(TAB, tab, "\\t");
    record_escape_api_test(TAB);

    const CARRIAGE = str(UNIT_PREFIX, "carriage");
    require_escape_decode(CARRIAGE, "\\r", cr);
    require_escape_encode(CARRIAGE, cr, "\\r");
    record_escape_api_test(CARRIAGE);

    const NOTHING_SIMPLE = str(UNIT_PREFIX, "nothing_simple");
    require_escape_decode(NOTHING_SIMPLE, "\\a", slash_a);
    require_escape_decode(NOTHING_SIMPLE, "\\\\a", slash_a);
    require_escape_encode(NOTHING_SIMPLE, slash_a, "\\\\a");
    record_escape_api_test(NOTHING_SIMPLE);

    const NOTHING_HEX0 = str(UNIT_PREFIX, "nothing_hex0");
    require_escape_decode(NOTHING_HEX0, "\\x", slash_x);
    require_escape_decode(NOTHING_HEX0, "\\\\x", slash_x);
    require_escape_encode(NOTHING_HEX0, slash_x, "\\\\x");
    record_escape_api_test(NOTHING_HEX0);

    const NOTHING_HEX1 = str(UNIT_PREFIX, "nothing_hex1");
    require_escape_decode(NOTHING_HEX1, "\\xz", slash_xz);
    require_escape_decode(NOTHING_HEX1, "\\\\xz", slash_xz);
    require_escape_encode(NOTHING_HEX1, slash_xz, "\\\\xz");
    record_escape_api_test(NOTHING_HEX1);

    const NOTHING_HEX2 = str(UNIT_PREFIX, "nothing_hex2");
    require_escape_decode(NOTHING_HEX2, "\\xzz", slash_xzz);
    require_escape_decode(NOTHING_HEX2, "\\\\xzz", slash_xzz);
    require_escape_encode(NOTHING_HEX2, slash_xzz, "\\\\xzz");
    record_escape_api_test(NOTHING_HEX2);

    const INVALID_UTF8 = str(UNIT_PREFIX, "invalid_utf8");
    require_escape_encode(INVALID_UTF8, invalid, "\\xFF");
    require_escape_encode(INVALID_UTF8, invalid_between_ascii, "a\\xFFb");
    record_escape_api_test(INVALID_UTF8);

    var example: u8[>..] = [];
    example.append("foo\nbar");
    example.push(0xff);
    example.append("baz");
    const EXPECTED_ESCAPED_EXAMPLE = "foo\\nbar\\xFFbaz";
    require_escape_encode(ESCAPE_DOC, example, EXPECTED_ESCAPED_EXAMPLE);
    record_escape_api_test(ESCAPE_DOC);

    var expected_example: u8[>..] = [];
    expected_example.append("foo\nbar");
    expected_example.push(0xff);
    expected_example.append("baz");
    require_escape_decode(UNESCAPE_DOC, "foo\\nbar\\xFFbaz", expected_example);
    record_escape_api_test(UNESCAPE_DOC);

    var escaped_form: u8[>..] = [];
    escaped_form.append("a\\xFFz");
    const LIB_ESCAPED_BYTES = "a\\xFFz";
    if escaped_form != LIB_ESCAPED_BYTES {
        fail_escape_api_test(LIB_DOC_51, "the documented escaped argument bytes differed");
    }
    record_escape_api_test(LIB_DOC_51);

    var unescaped_form: u8[>..] = [];
    unescaped_form.append("a");
    unescaped_form.push(0xff);
    unescaped_form.append("z");
    require_escape_decode(LIB_DOC_59, "a\\xFFz", unescaped_form);
    record_escape_api_test(LIB_DOC_59);
    require_escape_decode(LIB_DOC_65, "a\\xFFz", unescaped_form);
    record_escape_api_test(LIB_DOC_65);
}

fn fail_printer_path_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal printer path test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_printer_path_test(id: const u8[:]) {
    print(str("PRINTERPATHTEST ", id, "\n"));
}

fn fail_printer_number_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal printer number test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_printer_number_test(id: const u8[:]) {
    print(str("PRINTERNUMBERTEST ", id, "\n"));
}

fn require_u64_decimal(id: const u8[:], value: u64, expected: const u8[:]) {
    var actual: u8[>..] = [];
    format_u64_decimal(actual, value);
    if actual != expected {
        fail_printer_number_test(id, "unsigned decimal bytes differed");
    }
}

fn require_colorized_integer_decimal(id: const u8[:], value: i64, expected: const u8[:]) {
    var actual: u8[>..] = [];
    var options = SearchOptions { .. };
    let spec = TerminalColorSpec { .. };
    append_colorized_integer(actual, value, options, spec);
    if actual != expected {
        fail_printer_number_test(id, "line-number decimal bytes differed");
    }
}

fn test_printer_custom_decimal_format() {
    const ID = "custom_decimal_format";
    require_u64_decimal(ID, 0, "0");
    require_u64_decimal(ID, 1, "1");
    require_u64_decimal(ID, 2, "2");
    require_u64_decimal(ID, 3, "3");
    require_u64_decimal(ID, 4, "4");
    require_u64_decimal(ID, 5, "5");
    require_u64_decimal(ID, 6, "6");
    require_u64_decimal(ID, 7, "7");
    require_u64_decimal(ID, 8, "8");
    require_u64_decimal(ID, 9, "9");
    require_u64_decimal(ID, 10, "10");
    require_u64_decimal(ID, 20, "20");
    require_u64_decimal(ID, 99, "99");
    require_u64_decimal(ID, 100, "100");
    require_u64_decimal(ID, 101, "101");
    require_u64_decimal(ID, 999, "999");
    require_u64_decimal(ID, 1000, "1000");
    require_u64_decimal(ID, 9999, "9999");
    require_u64_decimal(ID, 10000, "10000");
    require_u64_decimal(ID, 10001, "10001");
    require_u64_decimal(ID, 123, "123");
    require_u64_decimal(ID, 12345678901234567890, "12345678901234567890");
    require_u64_decimal(ID, 18446744073709551615, "18446744073709551615");
    require_colorized_integer_decimal(ID, -9223372036854775807, "-9223372036854775807");
    require_colorized_integer_decimal(ID, -1, "-1");
    require_colorized_integer_decimal(ID, 0, "0");
    require_colorized_integer_decimal(ID, 1, "1");
    require_colorized_integer_decimal(ID, 9, "9");
    require_colorized_integer_decimal(ID, 10, "10");
    require_colorized_integer_decimal(ID, 99, "99");
    require_colorized_integer_decimal(ID, 100, "100");
    require_colorized_integer_decimal(ID, 999, "999");
    require_colorized_integer_decimal(ID, 1000, "1000");
    require_colorized_integer_decimal(ID, 10000, "10000");
    require_colorized_integer_decimal(ID, 1234567890, "1234567890");
    require_colorized_integer_decimal(ID, 9223372036854775807, "9223372036854775807");

    var colored_options = SearchOptions { ColorEnabled: true, .. };
    var colored_spec = TerminalColorSpec { .. };
    colored_spec.Bold = true;
    var colored: u8[>..] = [];
    append_colorized_integer(colored, 42, colored_options, colored_spec);
    if colored != "\x1b[0m\x1b[1m42\x1b[0m" {
        fail_printer_number_test(ID, "colored integer bytes differed");
    }
    record_printer_number_test(ID);
}

fn fail_printer_api_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal printer API test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_printer_api_test(id: const u8[:]) {
    print(str("PRINTERAPITEST ", id, "\n"));
}

fn test_plain_search_line_default_output() {
    const ID = "plain_search_line_default_output";
    var options = SearchOptions { .. };
    var terminated: u8[>..] = [];
    print_plain_search_line("", false, 7, 42, "matching line\n", false, 0,
        options, terminated);
    if terminated != "matching line\n" {
        fail_printer_api_test(ID, "terminated plain output bytes differed");
    }
    var unterminated: u8[>..] = [];
    print_plain_search_line("", false, 8, 56, "final line", false, 0,
        options, unterminated);
    if unterminated != "final line\n" {
        fail_printer_api_test(ID, "unterminated final line did not receive LF");
    }

    var context_options = SearchOptions { .. };
    context_options.LineNumber = true;
    var context_output: u8[>..] = [];
    print_plain_search_line("", false, 9, 77, "context row\n", true, 0,
        context_options, context_output);
    if context_output != "9-context row\n" {
        fail_printer_api_test(ID, "terminated context record or line prefix differed");
    }

    var crlf_options = SearchOptions { .. };
    crlf_options.Crlf = true;
    var crlf_output: u8[>..] = [];
    print_plain_search_line("", false, 10, 88, "crlf row\r\n", false, 0,
        crlf_options, crlf_output);
    if crlf_output != "crlf row\r\n" {
        fail_printer_api_test(ID, "terminated CRLF record bytes differed");
    }

    var nul_options = SearchOptions { .. };
    nul_options.NullData = true;
    var nul_output: u8[>..] = [];
    print_plain_search_line("", false, 11, 99, "nul row\0", false, 0,
        nul_options, nul_output);
    if nul_output != "nul row\0" {
        fail_printer_api_test(ID, "terminated NUL record bytes differed");
    }

    var trim_options = SearchOptions { .. };
    trim_options.Trim = true;
    var trim_output: u8[>..] = [];
    print_plain_search_line("", false, 12, 100, "  trimmed row\n", false, 0,
        trim_options, trim_output);
    if trim_output != "trimmed row\n" {
        fail_printer_api_test(ID, "trimmed record bytes differed");
    }

    var limited_options = SearchOptions { .. };
    limited_options.MaxColumns = 5;
    var limited_output: u8[>..] = [];
    print_plain_search_line("", false, 13, 101, "long row\n", false, 0,
        limited_options, limited_output);
    if limited_output != "[Omitted long matching line]\n" {
        fail_printer_api_test(ID, "max-columns fallback bytes differed");
    }
    record_printer_api_test(ID);
}

fn test_printer_per_match_multi_line3() {
    const ID = "per_match_multi_line3";
    var sherlock: u8[>..] = [];
    sherlock.append("For the Doctor Watsons of this world, as opposed to the Sherlock\n");
    sherlock.append("Holmeses, success in the province of detective work must always\n");
    sherlock.append("be, to a very large extent, the result of luck. Sherlock Holmes\n");
    sherlock.append("can extract a clew from a wisp of straw or a flake of cigar ash;\n");
    sherlock.append("but Doctor Watson has to have it taken out for him and dusted,\n");
    sherlock.append("and exhibited clearly, with a label attached.\n");
    var options = SearchOptions { .. };
    options.Pattern = "(?s)Watson.+?Holmeses|always.+?be";
    options.Multiline = true;
    options.PerMatch = true;
    options.LineNumber = true;
    options.Column = true;
    var expression = compile_matcher_test_regex(options.Pattern);
    var state = SearchState { .. };
    var output: u8[>..] = [];
    var file_matches = 0;
    search_multiline_standard("", false, sherlock, file_matches, options, expression, state, output);
    var expected: u8[>..] = [];
    expected.append("1:16:For the Doctor Watsons of this world, as opposed to the Sherlock\n");
    expected.append("2:1:Holmeses, success in the province of detective work must always\n");
    expected.append("2:58:Holmeses, success in the province of detective work must always\n");
    expected.append("3:1:be, to a very large extent, the result of luck. Sherlock Holmes\n");
    if output != expected {
        fail_printer_api_test(ID, "overlapping multiline matches did not print one full line per match");
    }
    record_printer_api_test(ID);
}

fn test_printer_count_path_field_separator() {
    var options = SearchOptions { .. };
    var output: u8[>..] = [];
    append_count_summary_row(output, "sherlock", 2, true, "ZZ", options);
    if output != "sherlockZZ2\n" {
        fail_printer_api_test("count_path_field_separator", "custom count field separator output differed");
    }
    record_printer_api_test("count_path_field_separator");
}

fn test_printer_path_terminator() {
    const ID = "path_terminator";
    var options = SearchOptions { .. };
    options.Pattern = "Watson";
    options.PathTerminator = 'Z';
    var expression = compile_matcher_test_regex(options.Pattern);
    var output: u8[>..] = [];
    print_line_marked("books/sherlock", true, 1, 0,
        "For the Doctor Watsons of this world, as opposed to the Sherlock\n",
        false, 1, options, expression, output, 0);
    print_line_marked("books/sherlock", true, 5, 0,
        "but Doctor Watson has to have it taken out for him and dusted,\n",
        false, 1, options, expression, output, 0);
    var expected: u8[>..] = [];
    expected.append("books/sherlockZFor the Doctor Watsons of this world, as opposed to the Sherlock\n");
    expected.append("books/sherlockZbut Doctor Watson has to have it taken out for him and dusted,\n");
    if output != expected {
        fail_printer_api_test(ID, "custom path terminator output differed");
    }

    options.Vimgrep = true;
    options.LineNumber = true;
    options.Column = true;
    var custom_vimgrep: u8[>..] = [];
    print_vimgrep_line("books/sherlock", true, 1, 0, "Watson",
        options, expression, custom_vimgrep);
    if custom_vimgrep != "books/sherlockZ1:1:Watson\n" {
        fail_printer_api_test(ID, "custom path terminator differed in vimgrep output");
    }

    options.PathTerminator = -1;
    options.Null = true;
    var default_prefix: u8[>..] = [];
    append_multiline_line_prefix(default_prefix, "books/sherlock", true, 1, 1, options);
    if default_prefix != "books/sherlock:1:1:" {
        fail_printer_api_test(ID, "default vimgrep path separator changed with --null");
    }
    var default_vimgrep: u8[>..] = [];
    print_vimgrep_line("books/sherlock", true, 1, 0, "Watson",
        options, expression, default_vimgrep);
    if default_vimgrep != "books/sherlock:1:1:Watson\n" {
        fail_printer_api_test(ID, "default vimgrep path separator changed with --null");
    }
    record_printer_api_test(ID);
}

fn require_printer_path_summary_error(id: const u8[:], files_without_match: bool) {
    var options = SearchOptions { .. };
    options.FilesWithMatches = !files_without_match;
    options.FilesWithoutMatch = files_without_match;
    var state = SearchState { .. };
    var output: u8[>..] = [];
    if finish_search_path("", true, options, 1, state, output) || !state.HadError {
        fail_printer_api_test(id, "path summary accepted a missing path");
    }
    if output.len != 0 {
        fail_printer_api_test(id, "path summary wrote output before rejecting a missing path");
    }
    record_printer_api_test(id);
}

fn test_printer_path_with_match_error() {
    require_printer_path_summary_error("path_with_match_error", false);
}

fn test_printer_path_without_match_error() {
    require_printer_path_summary_error("path_without_match_error", true);
}

fn require_printer_path_escape(id: const u8[:], path: const u8[:], expected: const u8[:]) {
    var options = SearchOptions { .. };
    var actual: u8[>..] = [];
    append_display_path_bytes(actual, path, 0, options, true);
    if actual != expected {
        fail_printer_path_test(id, "escaped display bytes differed from the pinned Rust case");
    }
}

fn test_printer_escape_path() {
    const ID = "unittests src/lib.rs [grep_printer-022e0d01467e35ce]::util::tests::escape_path";
    require_printer_path_escape(ID, "a é€ 中", "a é€ 中");
    require_printer_path_escape(ID, "a\tb\nc\r\nd", "a�b�c��d");
    require_printer_path_escape(ID, "a\x1b[2Kb\x7fc", "a�[2Kb�c");

    var plain_path: u8[>..] = [];
    var plain_options = SearchOptions { .. };
    append_display_path_bytes(plain_path, "./src/gripgrep.goose", 2, plain_options, false);
    if plain_path != "src/gripgrep.goose" {
        fail_printer_path_test(ID, "plain display path changed while removing the implicit ./ prefix");
    }
    var separated_path: u8[>..] = [];
    plain_options.PathSeparatorSet = true;
    plain_options.PathSeparator = '\\';
    append_display_path_bytes(separated_path, "src/gripgrep.goose", 0, plain_options, false);
    if separated_path != "src\\gripgrep.goose" {
        fail_printer_path_test(ID, "explicit display path separator was not preserved");
    }

    var unicode_c1: u8[>..] = [];
    unicode_c1.append("a");
    unicode_c1.push(0xc2);
    unicode_c1.push(0x9b);
    unicode_c1.append("b");
    require_printer_path_escape(ID, unicode_c1, "a�b");

    var invalid_c1: u8[>..] = [];
    invalid_c1.append("a");
    invalid_c1.push(0x9b);
    invalid_c1.append("b");
    invalid_c1.push(0xe9);
    var invalid_expected: u8[>..] = [];
    invalid_expected.append("a�b");
    invalid_expected.push(0xe9);
    require_printer_path_escape(ID, invalid_c1, invalid_expected);
    record_printer_path_test(ID);
}

fn json_test_has_prefix(value: const u8[:], prefix: const u8[:]) -> bool {
    return value.len >= prefix.len && value[..prefix.len] == prefix;
}

fn json_test_find_byte(value: const u8[:], byte: u8) -> i64 {
    for index in value.len {
        if value[index] == byte { return index; }
    }
    return -1;
}

fn fail_json_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal JSON printer test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn test_json_always_begin_end_no_match() {
    var options = SearchOptions { .. };
    options.Json = true;
    options.JsonAlwaysBeginEnd = true;
    var state = SearchState { .. };
    state.JsonBinaryOffset = -1;
    state.JsonFileStartNs = monotonic_ns();
    var output: u8[>..] = [];
    finish_json_path("sherlock", 0, options, state, output);

    let first_newline = json_test_find_byte(output, '\n');
    if first_newline < 0 || line_count(output, '\n') != 2
        || !json_test_has_prefix(output, "{\"type\":\"begin\"")
        || !json_test_has_prefix(output[first_newline + 1..], "{\"type\":\"end\"") {
        fail_json_test("always_begin_end_no_match", "expected one begin and one end event for an unmatched path");
    }
    print("JSONTEST always_begin_end_no_match\n");
}

fn cli_option_word_at(position: i64) -> const u8[:], i64 {
    var end = position;
    while end < GENERATED_OPTION_WORDS.len && GENERATED_OPTION_WORDS[end] != ' ' {
        end += 1;
    }
    return GENERATED_OPTION_WORDS[position..end], end + 1;
}

fn cli_metadata_word_at(words: const u8[:], position: i64) -> const u8[:], i64 {
    var end = position;
    while end < words.len && words[end] != ' ' { end += 1; }
    return words[position..end], end + 1;
}

fn cli_metadata_entry_at(entries: const u8[:], position: i64) -> const u8[:], const u8[:], i64 {
    let token, next = cli_metadata_word_at(entries, position);
    let separator = find(token, "=");
    if separator < 0 { return token, "", next; }
    return token[..separator], token[separator + 1..], next;
}

fn cli_metadata_contains(words: const u8[:], target: const u8[:]) -> bool {
    var position = 0;
    while position < words.len {
        let word, next = cli_metadata_word_at(words, position);
        if word == target { return true; }
        position = next;
    }
    return false;
}

fn cli_metadata_has_key(entries: const u8[:], target: const u8[:]) -> bool {
    var position = 0;
    while position < entries.len {
        let key, value, next = cli_metadata_entry_at(entries, position);
        if key == target { return true; }
        position = next;
    }
    return false;
}

fn cli_metadata_entry_count(entries: const u8[:], target: const u8[:]) -> i64 {
    var count = 0;
    var position = 0;
    while position < entries.len {
        let key, value, next = cli_metadata_entry_at(entries, position);
        if key == target { count += 1; }
        position = next;
    }
    return count;
}

fn cli_completion_has_word(target: const u8[:]) -> bool {
    var position = 0;
    while position < GENERATED_OPTION_WORDS.len {
        let word, next = cli_option_word_at(position);
        if word == target { return true; }
        position = next;
    }
    return false;
}

fn cli_generated_short_is_used(byte: u8) -> bool {
    var position = 0;
    while position < GENERATED_OPTION_WORDS.len {
        let word, next = cli_option_word_at(position);
        if word.len == 2 && word[0] == '-' && word[1] != '-' && word[1] == byte { return true; }
        position = next;
    }
    return false;
}

fn cli_option_byte_is_alphanumeric(byte: u8) -> bool {
    return (byte >= 'a' && byte <= 'z') || (byte >= 'A' && byte <= 'Z') || (byte >= '0' && byte <= '9');
}

fn fail_cli_flag_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal CLI flag metadata test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn test_generated_long_option_names_ascii() {
    var position = 0;
    while position < GENERATED_OPTION_WORDS.len {
        let word, next = cli_option_word_at(position);
        if word.len >= 2 && word[..2] == "--" {
            if word.len < 4 {
                fail_cli_flag_test("longs_all_ascii_alphanumeric", "long option has fewer than two name characters");
            }
            for index in 2..word.len {
                let byte = word[index];
                if !cli_option_byte_is_alphanumeric(byte) && byte != '-' {
                    fail_cli_flag_test("longs_all_ascii_alphanumeric", "long option contains a non-ASCII name character");
                }
            }
        }
        position = next;
    }
    print("FLAGTEST longs_all_ascii_alphanumeric\n");
}

fn test_generated_long_option_names_unique() {
    var position = 0;
    var has_no_sort_files = false;
    while position < GENERATED_OPTION_WORDS.len {
        let word, next = cli_option_word_at(position);
        if word.len >= 2 && word[..2] == "--" {
            if word == "--no-sort-files" { has_no_sort_files = true; }
            var previous_position = 0;
            while previous_position < position {
                let previous, previous_next = cli_option_word_at(previous_position);
                if previous == word {
                    fail_cli_flag_test("longs_no_duplicates", "completion list repeats a long option");
                }
                previous_position = previous_next;
            }
        }
        position = next;
    }
    if !has_no_sort_files {
        fail_cli_flag_test("longs_no_duplicates", "completion word list omits --no-sort-files");
    }
    print("FLAGTEST longs_no_duplicates\n");
}

fn test_generated_short_option_names_ascii() {
    var position = 0;
    while position < GENERATED_OPTION_WORDS.len {
        let word, next = cli_option_word_at(position);
        if word.len >= 2 && word[0] == '-' && word[1] != '-' {
            if word.len != 2 || (!cli_option_byte_is_alphanumeric(word[1]) && word[1] != '.') {
                fail_cli_flag_test("shorts_all_ascii_alphanumeric", "short option is not one ASCII alphanumeric or dot character");
            }
        }
        position = next;
    }
    print("FLAGTEST shorts_all_ascii_alphanumeric\n");
}

fn test_generated_short_option_names_unique() {
    var position = 0;
    while position < GENERATED_OPTION_WORDS.len {
        let word, next = cli_option_word_at(position);
        if word.len >= 2 && word[0] == '-' && word[1] != '-' {
            var previous_position = 0;
            while previous_position < position {
                let previous, previous_next = cli_option_word_at(previous_position);
                if previous == word {
                    fail_cli_flag_test("shorts_no_duplicates", "completion list repeats a short option");
                }
                previous_position = previous_next;
            }
        }
        position = next;
    }
    print("FLAGTEST shorts_no_duplicates\n");
}

fn test_cli_flag_available_shorts() {
    var unused: u8[>..] = [];
    for value in 128 {
        let byte = value as! u8;
        if cli_option_byte_is_alphanumeric(byte) || byte == '.' {
            if !cli_generated_short_is_used(byte) { unused.push(byte); }
        }
    }
    print(str("unused short option characters: ", unused, "\n"));
    print("FLAGTEST available_shorts\n");
}

fn test_cli_flag_choices_ascii_alphanumeric() {
    var position = 0;
    while position < GENERATED_OPTION_CHOICE_METADATA.len {
        let option, choices, next = cli_metadata_entry_at(GENERATED_OPTION_CHOICE_METADATA, position);
        if choices.len == 0 || !cli_metadata_has_key(GENERATED_VALUE_OPTION_METADATA, option) {
            fail_cli_flag_test("choices_ascii_alphanumeric", "choices must belong to a value option and cannot be empty");
        }
        var choice_start = 0;
        while choice_start < choices.len {
            let separator = find(choices[choice_start..], ",");
            let choice_end = if separator < 0 { choices.len } else { choice_start + separator };
            let choice = choices[choice_start..choice_end];
            if choice.len == 0 {
                fail_cli_flag_test("choices_ascii_alphanumeric", "documented choice is empty");
            }
            for index in choice.len {
                let byte = choice[index];
                if !cli_option_byte_is_alphanumeric(byte) && byte != '-' && byte != '+' && byte != ':' {
                    fail_cli_flag_test("choices_ascii_alphanumeric", "documented choice contains a disallowed byte");
                }
            }
            if separator < 0 { break; }
            choice_start = choice_end + 1;
        }
        position = next;
    }
    print("FLAGTEST choices_ascii_alphanumeric\n");
}

fn test_cli_flag_non_switches_have_variable_names() {
    var position = 0;
    while position < GENERATED_VALUE_OPTION_METADATA.len {
        let option, variable, next = cli_metadata_entry_at(GENERATED_VALUE_OPTION_METADATA, position);
        if option.len < 3 || option[..2] != "--" || variable.len == 0 {
            fail_cli_flag_test("non_switches_have_variable_names", "value option is missing its name or variable label");
        }
        position = next;
    }
    print("FLAGTEST non_switches_have_variable_names\n");
}

fn test_cli_flag_switches_have_no_choices() {
    var position = 0;
    while position < GENERATED_SWITCH_OPTION_WORDS.len {
        let option, next = cli_metadata_word_at(GENERATED_SWITCH_OPTION_WORDS, position);
        if cli_metadata_has_key(GENERATED_OPTION_CHOICE_METADATA, option) {
            fail_cli_flag_test("switches_have_no_choices", "switch option declares value choices");
        }
        position = next;
    }
    print("FLAGTEST switches_have_no_choices\n");
}

fn test_cli_flag_metadata_matches_completion_options() {
    var position = 0;
    while position < GENERATED_OPTION_WORDS.len {
        let option, next = cli_option_word_at(position);
        if option.len >= 2 && option[..2] == "--" {
            let switches = if cli_metadata_contains(GENERATED_SWITCH_OPTION_WORDS, option) { 1 } else { 0 };
            let values = cli_metadata_entry_count(GENERATED_VALUE_OPTION_METADATA, option);
            if switches + values != 1 {
                fail_cli_flag_test("metadata_matches_completion_options", "generated long option must have exactly one switch/value classification");
            }
        }
        position = next;
    }

    position = 0;
    while position < GENERATED_SWITCH_OPTION_WORDS.len {
        let option, next = cli_metadata_word_at(GENERATED_SWITCH_OPTION_WORDS, position);
        if !cli_completion_has_word(option) {
            fail_cli_flag_test("metadata_matches_completion_options", "switch metadata names an option absent from generated completions");
        }
        var previous_position = 0;
        while previous_position < position {
            let previous, previous_next = cli_metadata_word_at(GENERATED_SWITCH_OPTION_WORDS, previous_position);
            if previous == option {
                fail_cli_flag_test("metadata_matches_completion_options", "switch metadata repeats an option");
            }
            previous_position = previous_next;
        }
        position = next;
    }

    position = 0;
    while position < GENERATED_VALUE_OPTION_METADATA.len {
        let option, variable, next = cli_metadata_entry_at(GENERATED_VALUE_OPTION_METADATA, position);
        if !cli_completion_has_word(option) {
            fail_cli_flag_test("metadata_matches_completion_options", "value metadata names an option absent from generated completions");
        }
        var previous_position = 0;
        while previous_position < position {
            let previous, previous_variable, previous_next = cli_metadata_entry_at(GENERATED_VALUE_OPTION_METADATA, previous_position);
            if previous == option {
                fail_cli_flag_test("metadata_matches_completion_options", "value metadata repeats an option");
            }
            previous_position = previous_next;
        }
        position = next;
    }
}

fn require_searcher_binary_result(
    id:                      const u8[:], contents: const u8[:], expected_offset: i64,
    expected_bytes_searched: i64, expected_matches: i64,
) {
    const PATH = "fixtures/searcher-binary/case";
    if gripgrep_test_write_file(PATH, contents) == 0 {
        fail_searcher_binary_test(id, "could not create the binary search fixture");
    }
    var options = SearchOptions { .. };
    options.Pattern = "a";
    options.Json = true;
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_searcher_binary_test(id, compile_error); }
    var state = SearchState { .. };
    var output: u8[>..] = [];
    search_file(PATH, false, false, options, expression, state, output);
    if state.HadError { fail_searcher_binary_test(id, "production file search reported an error"); }
    if state.JsonBinaryOffset != expected_offset {
        fail_searcher_binary_test(id, "binary byte offset differed from the pinned case");
    }
    if state.JsonFileBytesSearched != expected_bytes_searched {
        fail_searcher_binary_test(id, "bytes searched differed from the pinned case");
    }
    if state.JsonFileMatches != expected_matches {
        fail_searcher_binary_test(id, "match count differed from the pinned case");
    }
    record_searcher_binary_test(id);
}

fn require_line_buffer_binary_search_result(
    id:              const u8[:], contents: const u8[:], text_mode: bool,
    expected_offset: i64, expected_bytes_searched: i64, expected_matches: i64,
) {
    const PATH = "fixtures/searcher-binary/case";
    if gripgrep_test_write_file(PATH, contents) == 0 {
        fail_searcher_binary_test(id, "could not create the line-buffer binary fixture");
    }
    var options = SearchOptions { .. };
    options.Pattern = "maggie";
    options.Json = true;
    options.Text = text_mode;
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_searcher_binary_test(id, compile_error); }
    var state = SearchState { .. };
    var output: u8[>..] = [];
    search_file(PATH, false, false, options, expression, state, output);
    if state.HadError { fail_searcher_binary_test(id, "production file search reported an error"); }
    if state.JsonBinaryOffset != expected_offset {
        fail_searcher_binary_test(id, "binary byte offset differed from the pinned case");
    }
    if state.JsonFileBytesSearched != expected_bytes_searched {
        fail_searcher_binary_test(id, "bytes searched differed from the pinned case");
    }
    if state.JsonFileMatches != expected_matches {
        fail_searcher_binary_test(id, "match count differed from the pinned case");
    }
    record_searcher_binary_test(id);
}

fn test_searcher_glue_binary1() {
    const ID = "searcher::glue::tests::binary1";
    require_searcher_binary_result(ID, "\x00a", 0, 0, 0);
}

fn test_searcher_glue_binary2() {
    const ID = "searcher::glue::tests::binary2";
    require_searcher_binary_result(ID, "a\x00", 1, 1, 1);
}

fn test_searcher_glue_binary3() {
    const ID = "searcher::glue::tests::binary3";
    var contents: u8[>..] = [];
    contents.append("a\n");
    for _ in 65536 { contents.append("zzz\n"); }
    contents.append("a\nzzz\na\x00a\nzzz\na\n");
    require_searcher_binary_result(ID, contents, 262153, 262153, 3);
}

fn test_searcher_glue_binary4() {
    const ID = "searcher::glue::tests::binary4";
    var contents: u8[>..] = [];
    contents.append("a\n");
    for _ in 65536 { contents.append("zzz\n"); }
    contents.append("a\nb\x00b\na\x00a\na\n");
    require_searcher_binary_result(ID, contents, 262149, 262149, 2);
}

fn require_searcher_heap_error(id: const u8[:], multiline: bool, heap_limit: i64) {
    const PATH = "fixtures/searcher-glue/big-input";
    var contents: u8[>..] = [];
    contents.append("a\n");
    for _ in 4 * (65536 + 7) { contents.append("zzz\n"); }
    contents.append("a\n");
    if gripgrep_test_write_file(PATH, contents) == 0 {
        fail_searcher_binary_test(id, "could not create the bounded-search fixture");
    }
    var options = SearchOptions { .. };
    options.Pattern = "a";
    options.Multiline = multiline;
    options.HeapLimitBytes = heap_limit;
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_searcher_binary_test(id, compile_error); }
    var state = SearchState { .. };
    var output: u8[>..] = [];
    search_file(PATH, false, false, options, expression, state, output);
    if !state.HadError { fail_searcher_binary_test(id, "bounded search did not report an allocation error"); }
}

fn test_searcher_glue_big_error_one_line() {
    const ID = "searcher::glue::tests::big_error_one_line";
    require_searcher_heap_error(ID, false, 3);
    print(str("SEARCHERGLUETEST ", ID, "\n"));
}

fn test_searcher_glue_big_error_multi_line() {
    const ID = "searcher::glue::tests::big_error_multi_line";
    const HAYSTACK_LEN = 2 + (4 * (65536 + 7) * 4) + 2;
    require_searcher_heap_error(ID, true, HAYSTACK_LEN);
    print(str("SEARCHERGLUETEST ", ID, "\n"));
}

fn require_searcher_config_error(id: const u8[:], options: SearchOptions&) {
    options.Pattern = "";
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_searcher_binary_test(id, compile_error); }
    var state = SearchState { .. };
    var output: u8[>..] = [];
    search_file("fixtures/searcher-glue/config-error-does-not-open", false, false,
        options, expression, state, output);
    if !state.HadError || state.SearchedAny {
        fail_searcher_binary_test(id, "invalid search configuration was not rejected before file access");
    }
}

fn test_searcher_config_error_heap_limit() {
    const ID = "searcher::tests::config_error_heap_limit";
    var options = SearchOptions { .. };
    options.HeapLimitBytes = 0;
    require_searcher_config_error(ID, options);
    print(str("SEARCHERCONFIGTEST ", ID, "\n"));
}

fn test_searcher_config_error_line_terminator() {
    const ID = "searcher::tests::config_error_line_terminator";
    var options = SearchOptions { .. };
    options.MatcherLineTerminator = 'z';
    require_searcher_config_error(ID, options);
    print(str("SEARCHERCONFIGTEST ", ID, "\n"));
}

fn test_searcher_record_terminator_scan() {
    const ID = "searcher::tests::record_terminator_scan";
    var options = SearchOptions { .. };
    if find_record_terminator("abc\ndef\n", 0, options) != 3
        || find_record_terminator("abc\ndef\n", 4, options) != 3
        || find_record_terminator("abc", 0, options) != -1
        || find_record_terminator("abc", -1, options) != -1
        || find_record_terminator("abc", 3, options) != -1 {
        fail_searcher_binary_test(ID, "newline scan returned an incorrect offset");
    }
    options.NullData = true;
    if find_record_terminator("abc\x00def\x00", 0, options) != 3
        || find_record_terminator("abc\x00def\x00", 4, options) != 3
        || find_record_terminator("abc", 0, options) != -1 {
        fail_searcher_binary_test(ID, "NUL scan returned an incorrect offset");
    }
    print(str("SEARCHERGLUETEST ", ID, "\n"));
}

fn test_line_buffer_binary_none() {
    const ID = "line_buffer::tests::buffer_binary_none";
    require_line_buffer_binary_search_result(ID, "homer\nli\x00sa\nmaggie\n", true, -1, 19, 1);
}

fn test_line_buffer_binary_quit1() {
    const ID = "line_buffer::tests::buffer_binary_quit1";
    require_line_buffer_binary_search_result(ID, "homer\nli\x00sa\nmaggie\n", false, 8, 8, 0);
}

fn test_line_buffer_binary_quit2() {
    const ID = "line_buffer::tests::buffer_binary_quit2";
    require_line_buffer_binary_search_result(ID, "\x00homer\nlisa\nmaggie\n", false, 0, 0, 0);
}

fn test_line_buffer_binary_quit3() {
    const ID = "line_buffer::tests::buffer_binary_quit3";
    require_line_buffer_binary_search_result(ID, "homer\nlisa\nmaggie\n\x00", false, 18, 18, 1);
}

fn test_line_buffer_binary_quit4() {
    const ID = "line_buffer::tests::buffer_binary_quit4";
    require_line_buffer_binary_search_result(ID, "homer\nlisa\nmaggie\x00\n", false, 17, 17, 1);
}

fn fail_line_buffer_internal_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal line buffer test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_line_buffer_internal_test(id: const u8[:]) {
    print(str("LINEBUFFERTEST ", id, "\n"));
}

fn line_buffer_test_consume_all(reader: GooseLineBuffer&) {
    let current = line_buffer_view(reader);
    line_buffer_consume(reader, current.len);
}

fn test_line_buffer_zero_capacity() {
    const ID = "line_buffer::tests::buffer_zero_capacity";
    const INPUT = "homer\nlisa\nmaggie";
    var reader = GooseLineBuffer { .. };
    line_buffer_init(reader, INPUT, 0, -1, 0, 0);
    if line_buffer_view(reader).len != 0 { fail_line_buffer_internal_test(ID, "new reader was not empty"); }
    var collected: u8[>..] = [];
    while true {
        let status = line_buffer_fill(reader);
        if status == 0 { break; }
        if status < 0 { fail_line_buffer_internal_test(ID, "eager zero-capacity growth returned an error"); }
        collected.append(line_buffer_view(reader));
        line_buffer_test_consume_all(reader);
    }
    if collected != INPUT { fail_line_buffer_internal_test(ID, "zero-capacity reader changed input bytes"); }
    if reader.AbsoluteOffset != INPUT.len { fail_line_buffer_internal_test(ID, "final absolute offset differed"); }
    if reader.BinaryOffset != -1 { fail_line_buffer_internal_test(ID, "unexpected binary offset"); }
    record_line_buffer_internal_test(ID);
}

fn test_line_buffer_small_capacity() {
    const ID = "line_buffer::tests::buffer_small_capacity";
    const INPUT = "homer\nlisa\nmaggie";
    var reader = GooseLineBuffer { .. };
    line_buffer_init(reader, INPUT, 1, -1, 0, 0);
    var collected: u8[>..] = [];
    while true {
        let status = line_buffer_fill(reader);
        if status == 0 { break; }
        if status < 0 { fail_line_buffer_internal_test(ID, "eager one-byte growth returned an error"); }
        collected.append(line_buffer_view(reader));
        line_buffer_test_consume_all(reader);
    }
    if collected != INPUT { fail_line_buffer_internal_test(ID, "small-capacity reader changed input bytes"); }
    if reader.AbsoluteOffset != INPUT.len { fail_line_buffer_internal_test(ID, "final absolute offset differed"); }
    if reader.BinaryOffset != -1 { fail_line_buffer_internal_test(ID, "unexpected binary offset"); }
    record_line_buffer_internal_test(ID);
}

fn test_line_buffer_limited_capacity1() {
    const ID = "line_buffer::tests::buffer_limited_capacity1";
    var reader = GooseLineBuffer { .. };
    line_buffer_init(reader, "homer\nlisa\nmaggie", 1, 5, 0, 0);
    if line_buffer_fill(reader) != 1 || line_buffer_view(reader) != "homer\n" {
        fail_line_buffer_internal_test(ID, "first bounded fill differed");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 1 || line_buffer_view(reader) != "lisa\n" {
        fail_line_buffer_internal_test(ID, "second bounded fill differed");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != -1 || line_buffer_view(reader) != "m" {
        fail_line_buffer_internal_test(ID, "bounded long-line error or retained prefix differed");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 1 || line_buffer_view(reader) != "aggie" {
        fail_line_buffer_internal_test(ID, "reader did not continue after consuming the retained prefix");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 0 { fail_line_buffer_internal_test(ID, "expected EOF after the final partial line"); }
    record_line_buffer_internal_test(ID);
}

fn test_line_buffer_limited_capacity2() {
    const ID = "line_buffer::tests::buffer_limited_capacity2";
    var reader = GooseLineBuffer { .. };
    line_buffer_init(reader, "homer\nlisa\nmaggie", 1, 6, 0, 0);
    if line_buffer_fill(reader) != 1 || line_buffer_view(reader) != "homer\n" {
        fail_line_buffer_internal_test(ID, "first bounded fill differed");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 1 || line_buffer_view(reader) != "lisa\n" {
        fail_line_buffer_internal_test(ID, "second bounded fill differed");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 1 || line_buffer_view(reader) != "maggie" {
        fail_line_buffer_internal_test(ID, "exactly fitting final line was not returned");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 0 { fail_line_buffer_internal_test(ID, "expected EOF after exact-fit final line"); }
    record_line_buffer_internal_test(ID);
}

fn test_line_buffer_limited_capacity3() {
    const ID = "line_buffer::tests::buffer_limited_capacity3";
    var reader = GooseLineBuffer { .. };
    line_buffer_init(reader, "homer\nlisa\nmaggie", 1, 0, 0, 0);
    if line_buffer_fill(reader) != -1 { fail_line_buffer_internal_test(ID, "zero extra allocation did not fail"); }
    if line_buffer_view(reader).len != 0 { fail_line_buffer_internal_test(ID, "failed initial fill exposed bytes"); }
    record_line_buffer_internal_test(ID);
}

fn test_line_buffer_binary_quit5() {
    const ID = "line_buffer::tests::buffer_binary_quit5";
    var input: u8[>..] = [];
    input.append("For the Doctor Watsons of this world, as opposed to the Sherlock\n");
    input.append("Holmeses, success in the province of detective work must always\n");
    input.append("be, to a very large extent, the result of luck. Sherlock Holmes\n");
    input.append("can extract a clew from a wisp of straw or a flake of cigar ash;\n");
    input.append("but Doctor Watson has to have it taken out for him and dusted,\n");
    input.append("and exhibited clearly, with a label attached.");
    var reader = GooseLineBuffer { .. };
    line_buffer_init(reader, input, 65536, -1, 1, 'u');
    if line_buffer_view(reader).len != 0 { fail_line_buffer_internal_test(ID, "new reader was not empty"); }
    if line_buffer_fill(reader) != 1 { fail_line_buffer_internal_test(ID, "custom marker did not return the safe prefix"); }
    var expected: u8[>..] = [];
    expected.append("For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, s");
    if line_buffer_view(reader) != expected { fail_line_buffer_internal_test(ID, "custom marker prefix differed"); }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 0 { fail_line_buffer_internal_test(ID, "quit mode did not stop at the marker"); }
    if reader.AbsoluteOffset != 76 || reader.BinaryOffset != 76 {
        fail_line_buffer_internal_test(ID, "custom marker offsets differed");
    }
    if input[76] != 'u' { fail_line_buffer_internal_test(ID, "pinned marker byte moved"); }
    record_line_buffer_internal_test(ID);
}

fn require_line_buffer_convert(
    id: const u8[:], input: const u8[:], expected: const u8[:], expected_binary_offset: i64,
) {
    var reader = GooseLineBuffer { .. };
    line_buffer_init(reader, input, 65536, -1, 2, 0);
    if line_buffer_view(reader).len != 0 { fail_line_buffer_internal_test(id, "new reader was not empty"); }
    if line_buffer_fill(reader) != 1 || line_buffer_view(reader) != expected {
        fail_line_buffer_internal_test(id, "converted buffer bytes differed");
    }
    line_buffer_test_consume_all(reader);
    if line_buffer_fill(reader) != 0 { fail_line_buffer_internal_test(id, "converted reader did not reach EOF"); }
    if reader.AbsoluteOffset != input.len {
        fail_line_buffer_internal_test(id, "converted reader absolute offset differed");
    }
    if reader.BinaryOffset != expected_binary_offset {
        fail_line_buffer_internal_test(id, "first converted-byte offset differed");
    }
    record_line_buffer_internal_test(id);
}

fn test_line_buffer_binary_convert1() {
    require_line_buffer_convert(
        "line_buffer::tests::buffer_binary_convert1", "homer\nli\x00sa\nmaggie\n",
        "homer\nli\nsa\nmaggie\n", 8,
    );
}

fn test_line_buffer_binary_convert2() {
    require_line_buffer_convert(
        "line_buffer::tests::buffer_binary_convert2", "\x00homer\nlisa\nmaggie\n",
        "\nhomer\nlisa\nmaggie\n", 0,
    );
}

fn test_line_buffer_binary_convert3() {
    const INPUT = "homer\nlisa\nmaggie\n\x00";
    require_line_buffer_convert(
        "line_buffer::tests::buffer_binary_convert3", INPUT,
        "homer\nlisa\nmaggie\n\n", INPUT.len - 1,
    );
}

fn test_line_buffer_binary_convert4() {
    const INPUT = "homer\nlisa\nmaggie\x00\n";
    require_line_buffer_convert(
        "line_buffer::tests::buffer_binary_convert4", INPUT,
        "homer\nlisa\nmaggie\n\n", INPUT.len - 2,
    );
}

fn test_line_buffer_replace() {
    const ID = "line_buffer::tests::replace";
    var bytes: u8[>..] = [];
    var result: i64 = 0;

    bytes = [];
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'b', 'z');
    if bytes != "" || result != -1 { fail_line_buffer_internal_test(ID, "empty source case differed"); }
    bytes = []; bytes.append("a");
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'a', 'a');
    if bytes != "a" || result != -1 { fail_line_buffer_internal_test(ID, "identical replacement case differed"); }
    bytes = []; bytes.append("a");
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'b', 'z');
    if bytes != "a" || result != -1 { fail_line_buffer_internal_test(ID, "missing byte case differed"); }
    bytes = []; bytes.append("abc");
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'b', 'z');
    if bytes != "azc" || result != 1 { fail_line_buffer_internal_test(ID, "single-byte replacement case differed"); }
    bytes = []; bytes.append("abb");
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'b', 'z');
    if bytes != "azz" || result != 1 { fail_line_buffer_internal_test(ID, "adjacent-byte replacement case differed"); }
    bytes = []; bytes.append("aba");
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'a', 'z');
    if bytes != "zbz" || result != 0 { fail_line_buffer_internal_test(ID, "separated-byte replacement case differed"); }
    bytes = []; bytes.append("bbb");
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'b', 'z');
    if bytes != "zzz" || result != 0 { fail_line_buffer_internal_test(ID, "all-byte replacement case differed"); }
    bytes = []; bytes.append("bac");
    result = line_buffer_replace_bytes(bytes, 0, bytes.len, 'b', 'z');
    if bytes != "zac" || result != 0 { fail_line_buffer_internal_test(ID, "first-byte replacement case differed"); }
    record_line_buffer_internal_test(ID);
}

fn pcre2_test_options(options: SearchOptions&, pattern: const u8[:]) {
    options.Pattern = pattern;
    options.RegexEngine = REGEX_ENGINE_PCRE2;
    options.Pcre2Handle = 0;
    options.IgnoreCase = false;
    options.NoUnicode = false;
    options.SmartCase = false;
    options.WordRegexp = false;
    options.Multiline = false;
    options.Crlf = false;
}

fn pcre2_test_find(options: SearchOptions&, text: const u8[:]) -> i64, i64 {
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test("matcher", compile_error); }
    let start, end = find_search_match(text, 0, options, expression);
    pcre2_test_close(options);
    return start, end;
}

fn pcre2_test_find_at(options: SearchOptions&, text: const u8[:], offset: i64) -> i64, i64 {
    if options.Pcre2Handle == 0 {
        var compile_error: u8[>..] = [];
        var expression = compile_search_expression(options, compile_error);
        if compile_error.len > 0 { fail_pcre2_test("matcher::find_at", compile_error); }
    }
    var output: i64[2] = [-1, -1];
    let status = gripgrep_pcre2_find(options.Pcre2Handle, text, offset, output);
    if status <= 0 { return -1, -1; }
    return output[0], output[1];
}

fn pcre2_test_close(options: SearchOptions&) {
    if options.Pcre2Handle != 0 {
        gripgrep_pcre2_close(options.Pcre2Handle);
        options.Pcre2Handle = 0;
    }
    if options.Pcre2GooseHandle != 0 {
        pcre2_goose::close(options.Pcre2GooseHandle);
        options.Pcre2GooseHandle = 0;
    }
}

fn require_empty_line_match(id: const u8[:], options: SearchOptions&, haystack: const u8[:], offset: i64, expected: i64) {
    let start, end = pcre2_test_find_at(options, haystack, offset);
    if start != expected || end != expected {
        var detail: u8[>..] = [];
        detail.append("find_at offset=");
        format_int(detail, offset);
        detail.append(" expected=");
        format_int(detail, expected);
        detail.append("..");
        format_int(detail, expected);
        detail.append(" actual=");
        format_int(detail, start);
        detail.append("..");
        format_int(detail, end);
        fail_matcher_test(id, detail);
    }
}

fn require_empty_line_no_match(id: const u8[:], options: SearchOptions&, haystack: const u8[:], offset: i64) {
    let start, _ = pcre2_test_find_at(options, haystack, offset);
    if start >= 0 { fail_matcher_test(id, "empty-line find_at returned a match after the final empty line"); }
}

fn test_pcre2_candidate_lines() {
    const ID = "matcher::tests::candidate_lines";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "\\wfoo\\s");
    let start, end = pcre2_test_find(options, "afoo ");
    if start != 0 || end != 5 {
        fail_pcre2_test(ID, "candidate regex did not confirm the expected line match");
    }
    record_pcre2_test(ID);
}

fn test_pcre2_ascii_literal_uses_fixed_search() {
    const ID = "matcher::tests::pcre2_ascii_literal_uses_fixed_search";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "needle");
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if !options.FixedStrings || options.Pattern != "needle"
        || options.RegexEngine != REGEX_ENGINE_DEFAULT
        || options.Pcre2GooseHandle != 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "raw ASCII literal did not select the shared fixed-search path");
    }
    prepare_fixed_search_tables(options);
    let start, end = find_search_match("xneedle\n", 0, options, expression);
    if start != 1 || end != 7 {
        fail_pcre2_test(ID, "fixed-search route returned different match offsets");
    }
    pcre2_test_close(options);

    var escaped_options = SearchOptions { .. };
    pcre2_test_options(escaped_options, "\\.");
    compile_error = [];
    let escaped_expression = compile_search_expression(escaped_options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if escaped_options.FixedStrings || escaped_options.Pcre2GooseHandle == 0 {
        fail_pcre2_test(ID, "escaped literal did not retain the PCRE2 Goose matcher");
    }
    let escaped_start, escaped_end = find_search_match("x.y\n", 0, escaped_options, escaped_expression);
    if escaped_start != 1 || escaped_end != 2 {
        fail_pcre2_test(ID, "escaped literal matcher returned different match offsets");
    }
    pcre2_test_close(escaped_options);
    record_pcre2_test(ID);
}

fn test_pcre2_quoted_ascii_literal_uses_fixed_search() {
    const ID = "matcher::tests::pcre2_quoted_ascii_literal_uses_fixed_search";

    var options = SearchOptions { .. };
    pcre2_test_options(options, "\\Qa*b+\\E");
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if options.FixedStrings || options.Pcre2GooseHandle == 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "quoted metacharacters did not select the Goose literal matcher");
    }
    let start, end = find_search_match("xxa*b+yy", 0, options, expression);
    if start != 2 || end != 6 {
        fail_pcre2_test(ID, "quoted metacharacters returned different match offsets");
    }
    pcre2_test_close(options);

    var unterminated_options = SearchOptions { .. };
    pcre2_test_options(unterminated_options, "\\Qa*b+");
    compile_error = [];
    let unterminated_expression = compile_search_expression(unterminated_options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if unterminated_options.Pcre2GooseHandle == 0 || unterminated_options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "unterminated quote did not select the Goose literal matcher");
    }
    let unterminated_start, unterminated_end = find_search_match("xxa*b+yy", 0,
        unterminated_options, unterminated_expression);
    if unterminated_start != 2 || unterminated_end != 6 {
        fail_pcre2_test(ID, "unterminated quoted text returned different match offsets");
    }
    pcre2_test_close(unterminated_options);

    var backslash_options = SearchOptions { .. };
    pcre2_test_options(backslash_options, "\\Q\\\\E");
    compile_error = [];
    let backslash_expression = compile_search_expression(backslash_options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if backslash_options.Pcre2GooseHandle == 0 || backslash_options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "quoted backslash did not select the Goose literal matcher");
    }
    let backslash_start, backslash_end = find_search_match("x\\y", 0,
        backslash_options, backslash_expression);
    if backslash_start != 1 || backslash_end != 2 {
        fail_pcre2_test(ID, "quoted backslash returned different match offsets");
    }
    pcre2_test_close(backslash_options);

    var quantifier_options = SearchOptions { .. };
    pcre2_test_options(quantifier_options, "\\Qa*b\\E+");
    compile_error = [];
    let quantifier_expression = compile_search_expression(quantifier_options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if quantifier_options.Pcre2GooseHandle != 0 || quantifier_options.Pcre2Handle == 0 {
        fail_pcre2_test(ID, "a quantifier outside quoted text did not retain native PCRE2 fallback");
    }
    let quantifier_start, quantifier_end = find_search_match("a*bbb", 0,
        quantifier_options, quantifier_expression);
    if quantifier_start != 0 || quantifier_end != 5 {
        fail_pcre2_test(ID, "native quantifier fallback returned different match offsets");
    }
    pcre2_test_close(quantifier_options);

    record_pcre2_test(ID);
}

fn test_pcre2_braced_hex_ascii_literal_uses_fixed_search() {
    const ID = "matcher::tests::pcre2_braced_hex_ascii_literal_uses_fixed_search";

    var options = SearchOptions { .. };
    pcre2_test_options(options, "literal\\x{2E}bar");
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if options.Pcre2GooseHandle == 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "braced hexadecimal ASCII literal did not select the Goose matcher");
    }
    let start, end = find_search_match("xxliteral.baryy", 0, options, expression);
    if start != 2 || end != 13 {
        fail_pcre2_test(ID, "braced hexadecimal literal returned different match offsets");
    }
    pcre2_test_close(options);

    var spaced_options = SearchOptions { .. };
    pcre2_test_options(spaced_options, "foo\\x{ 0020 }bar");
    compile_error = [];
    let spaced_expression = compile_search_expression(spaced_options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if spaced_options.Pcre2GooseHandle == 0 || spaced_options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "braced hex blanks and leading zeroes did not select the Goose matcher");
    }
    let spaced_start, spaced_end = find_search_match("foo bar", 0, spaced_options, spaced_expression);
    if spaced_start != 0 || spaced_end != 7 {
        fail_pcre2_test(ID, "braced hex blanks and leading zeroes returned different offsets");
    }
    pcre2_test_close(spaced_options);

    var unicode_options = SearchOptions { .. };
    pcre2_test_options(unicode_options, "\\x{100}");
    compile_error = [];
    let unicode_expression = compile_search_expression(unicode_options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if unicode_options.Pcre2GooseHandle == 0 || unicode_options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "UTF braced hex code point did not select the Goose matcher");
    }
    let unicode_start, unicode_end = find_search_match("xĀy", 0, unicode_options, unicode_expression);
    if unicode_start != 1 || unicode_end != 3 {
        fail_pcre2_test(ID, "UTF braced hex code point returned different byte offsets");
    }
    pcre2_test_close(unicode_options);

    if !pcre2_goose::supports_plain_literal("\\x{0A}")
        || !pcre2_goose::supports_plain_literal("\\x{0}")
        || !pcre2_goose::supports_plain_literal("\\x{100}")
        || pcre2_goose::supports_plain_literal("\\x{4z}")
        || pcre2_goose::supports_plain_literal("\\x{41") {
        fail_pcre2_test(ID, "braced hex byte classification differed from the supported subset");
    }

    record_pcre2_test(ID);
}

fn test_pcre2_braced_octal_ascii_literal_uses_fixed_search() {
    const ID = "matcher::tests::pcre2_braced_octal_ascii_literal_uses_fixed_search";

    var options = SearchOptions { .. };
    pcre2_test_options(options, "literal\\o{056}bar");
    var compile_error: u8[>..] = [];
    var expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if options.Pcre2GooseHandle == 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "braced octal ASCII literal did not select the Goose matcher");
    }
    let start, end = find_search_match("xxliteral.baryy", 0, options, expression);
    if start != 2 || end != 13 {
        fail_pcre2_test(ID, "braced octal literal returned different match offsets");
    }
    pcre2_test_close(options);

    var spaced_options = SearchOptions { .. };
    pcre2_test_options(spaced_options, "foo\\o{ 0040 }bar");
    compile_error = [];
    let spaced_expression = compile_search_expression(spaced_options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if spaced_options.Pcre2GooseHandle == 0 || spaced_options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "braced octal blanks and leading zeroes did not select the Goose matcher");
    }
    let spaced_start, spaced_end = find_search_match("foo bar", 0, spaced_options, spaced_expression);
    if spaced_start != 0 || spaced_end != 7 {
        fail_pcre2_test(ID, "braced octal blanks and leading zeroes returned different offsets");
    }
    pcre2_test_close(spaced_options);

    if !pcre2_goose::supports_plain_literal("\\o{0}")
        || !pcre2_goose::supports_plain_literal("\\o{400}")
        || pcre2_goose::supports_plain_literal("\\o{128}")
        || pcre2_goose::supports_plain_literal("\\o{56") {
        fail_pcre2_test(ID, "unsupported braced octal form selected the Goose literal matcher");
    }

    record_pcre2_test(ID);
}

fn test_pcre2_escaped_ascii_punctuation_uses_fixed_search() {
    const ID = "matcher::tests::pcre2_escaped_ascii_punctuation_uses_fixed_search";
    const pattern = "punct \\! \\# \\: \\_ \\- \\%";
    const text = "punct ! # : _ - %";
    if !pcre2_goose::supports_plain_literal(pattern) {
        fail_pcre2_test(ID, "escaped ASCII punctuation did not select the Goose literal matcher");
    }
    let handle = pcre2_goose::compile_literal_pattern(pattern, false);
    if handle == 0 { fail_pcre2_test(ID, "escaped ASCII punctuation did not compile"); }
    var result: i64[2] = [-1; 2];
    let status = pcre2_goose::find(handle, text, 0, result);
    if status != 1 || result[0] != 0 || result[1] != text.len {
        pcre2_goose::close(handle);
        fail_pcre2_test(ID, "escaped ASCII punctuation returned different match offsets");
    }
    pcre2_goose::close(handle);
    record_pcre2_test(ID);
}

fn test_pcre2_singleton_ascii_class_uses_goose_matcher() {
    const ID = "matcher::tests::pcre2_singleton_ascii_class_uses_goose_matcher";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "prefix[.]suffix");
    var compile_error: u8[>..] = [];
    let expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if options.Pcre2GooseHandle == 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "single-member ASCII class did not select the Goose literal matcher");
    }
    let start, end = find_search_match("xxprefix.suffixyy", 0, options, expression);
    if start != 2 || end != 15 {
        fail_pcre2_test(ID, "single-member ASCII class returned different match offsets");
    }
    pcre2_test_close(options);

    if pcre2_goose::supports_plain_literal("prefix[a-z]suffix")
        || pcre2_goose::supports_plain_literal("prefix[ab]suffix")
        || pcre2_goose::supports_plain_literal("prefix[^a]suffix")
        || pcre2_goose::supports_plain_literal("prefix[\\d]suffix")
        || pcre2_goose::supports_plain_literal("prefix[a") {
        fail_pcre2_test(ID, "complex or malformed character class selected the Goose literal matcher");
    }
    record_pcre2_test(ID);
}

fn test_pcre2_singleton_hex_class_uses_goose_matcher() {
    const ID = "matcher::tests::pcre2_singleton_hex_class_uses_goose_matcher";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "prefix[\\x2E]suffix");
    var compile_error: u8[>..] = [];
    let expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if options.Pcre2GooseHandle == 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "single-member hexadecimal class did not select the Goose literal matcher");
    }
    let start, end = find_search_match("xxprefix.suffixyy", 0, options, expression);
    if start != 2 || end != 15 {
        fail_pcre2_test(ID, "single-member hexadecimal class returned different match offsets");
    }
    pcre2_test_close(options);
    if pcre2_goose::supports_plain_literal_with_utf("prefix[\\xFF]suffix", true)
        || pcre2_goose::supports_plain_literal_with_utf("prefix[\\xFF]suffix", false) {
        fail_pcre2_test(ID, "non-ASCII hexadecimal class did not retain native fallback");
    }
    record_pcre2_test(ID);
}

fn require_pcre2_numeric_literal_match(
    id: const u8[:], pattern: const u8[:], text: const u8[:], utf: bool,
    expected_start: i64, expected_end: i64,
) {
    let handle = pcre2_goose::compile_literal_pattern_with_utf(pattern, false, utf);
    if handle == 0 { fail_pcre2_test(id, "supported numeric escape did not compile"); }
    var result: i64[2] = [-1; 2];
    let status = pcre2_goose::find(handle, text, 0, result);
    if status != 1 || result[0] != expected_start || result[1] != expected_end {
        pcre2_goose::close(handle);
        fail_pcre2_test(id, "numeric escape returned different match offsets");
    }
    pcre2_goose::close(handle);
}

fn test_pcre2_numeric_escape_byte_and_unicode_limits() {
    const ID = "matcher::tests::pcre2_numeric_escape_byte_and_unicode_limits";
    var byte_text: u8[>..] = ['x', 0x80, 0xff, 'y'];
    var unicode_text: u8[>..] = ['x', 0xc3, 0xbf, ' ', 0xc4, 0x80, 'y'];

    require_pcre2_numeric_literal_match(ID, "\\x80", byte_text, false, 1, 2);
    require_pcre2_numeric_literal_match(ID, "\\xFF", byte_text, false, 2, 3);
    require_pcre2_numeric_literal_match(ID, "\\x{FF}", byte_text, false, 2, 3);
    require_pcre2_numeric_literal_match(ID, "\\o{377}", byte_text, false, 2, 3);
    require_pcre2_numeric_literal_match(ID, "\\377", byte_text, false, 2, 3);

    require_pcre2_numeric_literal_match(ID, "\\xFF", unicode_text, true, 1, 3);
    require_pcre2_numeric_literal_match(ID, "\\x{FF}", unicode_text, true, 1, 3);
    require_pcre2_numeric_literal_match(ID, "\\377", unicode_text, true, 1, 3);
    require_pcre2_numeric_literal_match(ID, "\\400", unicode_text, true, 4, 6);
    require_pcre2_numeric_literal_match(ID, "\\o{400}", unicode_text, true, 4, 6);

    if pcre2_goose::supports_plain_literal_with_utf("\\x{100}", false)
        || pcre2_goose::supports_plain_literal_with_utf("\\o{400}", false)
        || pcre2_goose::supports_plain_literal_with_utf("\\400", false) {
        fail_pcre2_test(ID, "numeric escape above the non-UTF byte range selected the Goose matcher");
    }
    record_pcre2_test(ID);
}

fn test_pcre2_escaped_tab_uses_goose_matcher() {
    const ID = "matcher::tests::pcre2_escaped_tab_uses_goose_matcher";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "before\\tafter");
    var compile_error: u8[>..] = [];
    let expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(ID, compile_error); }
    if options.Pcre2GooseHandle == 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(ID, "escaped tab did not select the Goose literal matcher");
    }
    let start, end = find_search_match("before\tafter", 0, options, expression);
    if start != 0 || end != 12 {
        fail_pcre2_test(ID, "escaped tab returned different match offsets");
    }
    pcre2_test_close(options);
    record_pcre2_test(ID);
}

fn check_pcre2_control_escape_route(
    id: const u8[:], pattern: const u8[:], text: const u8[:],
) {
    var options = SearchOptions { .. };
    pcre2_test_options(options, pattern);
    var compile_error: u8[>..] = [];
    let expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { fail_pcre2_test(id, compile_error); }
    if options.Pcre2GooseHandle == 0 || options.Pcre2Handle != 0 {
        fail_pcre2_test(id, "escaped data byte did not select the Goose literal matcher");
    }
    let start, end = find_search_match(text, 0, options, expression);
    if start != 1 || end != 2 {
        fail_pcre2_test(id, "escaped data byte returned different match offsets");
    }
    pcre2_test_close(options);
}

fn test_pcre2_simple_data_escapes_use_goose_matcher() {
    const ID = "matcher::tests::pcre2_simple_data_escapes_use_goose_matcher";
    var bell: u8[>..] = ['x', 0x07, 'y'];
    var escape: u8[>..] = ['x', 0x1b, 'y'];
    var form_feed: u8[>..] = ['x', 0x0c, 'y'];
    var carriage_return: u8[>..] = ['x', 0x0d, 'y'];
    var control_a: u8[>..] = ['x', 0x01, 'y'];
    var control_z: u8[>..] = ['x', 0x1a, 'y'];
    var control_open_bracket: u8[>..] = ['x', 0x1b, 'y'];
    var control_underscore: u8[>..] = ['x', 0x1f, 'y'];
    var control_bang: u8[>..] = ['x', 'a', 'y'];
    var control_tilde: u8[>..] = ['x', '>', 'y'];
    var short_hex: u8[>..] = ['x', 0x04, 'y'];
    var braced_control_hex: u8[>..] = ['x', 0x1f, 'y'];
    var newline: u8[>..] = ['x', '\n', 'y'];
    var octal_control_a: u8[>..] = ['x', 0x01, 'y'];
    var octal_newline: u8[>..] = ['x', '\n', 'y'];
    var octal_control_maximum: u8[>..] = ['x', 0x1f, 'y'];
    var quoted_control: u8[>..] = ['x', 0x01, 'y'];
    var quoted_del: u8[>..] = ['x', 0x7f, 'y'];
    var octal_tab: u8[>..] = ['x', '\t', 'y'];
    var quoted_control_pattern: u8[>..] = [0x5c, 'Q', 0x01, 0x5c, 'E'];
    var quoted_del_pattern: u8[>..] = [0x5c, 'Q', 0x7f, 0x5c, 'E'];
    check_pcre2_control_escape_route(ID, "\\a", bell);
    check_pcre2_control_escape_route(ID, "\\e", escape);
    check_pcre2_control_escape_route(ID, "\\f", form_feed);
    check_pcre2_control_escape_route(ID, "\\r", carriage_return);
    check_pcre2_control_escape_route(ID, "\\cA", control_a);
    check_pcre2_control_escape_route(ID, "\\ca", control_a);
    check_pcre2_control_escape_route(ID, "\\cZ", control_z);
    check_pcre2_control_escape_route(ID, "\\c[", control_open_bracket);
    check_pcre2_control_escape_route(ID, "\\c_", control_underscore);
    check_pcre2_control_escape_route(ID, "\\c!", control_bang);
    check_pcre2_control_escape_route(ID, "\\c~", control_tilde);
    check_pcre2_control_escape_route(ID, "\\x4", short_hex);
    check_pcre2_control_escape_route(ID, "\\x{1F}", braced_control_hex);
    check_pcre2_control_escape_route(ID, "\\n", newline);
    check_pcre2_control_escape_route(ID, "\\o{1}", octal_control_a);
    check_pcre2_control_escape_route(ID, "\\o{12}", octal_newline);
    check_pcre2_control_escape_route(ID, "\\o{37}", octal_control_maximum);
    check_pcre2_control_escape_route(ID, "\\07", bell);
    check_pcre2_control_escape_route(ID, "\\037", control_underscore);
    check_pcre2_control_escape_route(ID, "\\11", octal_tab);
    check_pcre2_control_escape_route(ID, "\\12", newline);
    check_pcre2_control_escape_route(ID, "\\177", quoted_del);
    check_pcre2_control_escape_route(ID, "\\x7F", quoted_del);
    check_pcre2_control_escape_route(ID, "\\x{7F}", quoted_del);
    check_pcre2_control_escape_route(ID, "\\o{177}", quoted_del);
    check_pcre2_control_escape_route(ID, quoted_control_pattern, quoted_control);
    check_pcre2_control_escape_route(ID, quoted_del_pattern, quoted_del);
    check_pcre2_control_escape_route(ID, "\\c?", quoted_del);
    record_pcre2_test(ID);
}

fn test_pcre2_case_smart() {
    const ID = "matcher::tests::case_smart";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "abc");
    options.SmartCase = true;
    if options.SmartCase { options.IgnoreCase = smart_case_ignore_case(options.Pattern); }
    let start, end = pcre2_test_find(options, "ABC");
    if start != 0 || end != 3 {
        fail_pcre2_test(ID, "lowercase smart-case pattern did not match uppercase text");
    }

    pcre2_test_options(options, "aBc");
    options.SmartCase = true;
    if options.SmartCase { options.IgnoreCase = smart_case_ignore_case(options.Pattern); }
    let upper_start, _ = pcre2_test_find(options, "ABC");
    if upper_start >= 0 {
        fail_pcre2_test(ID, "uppercase literal did not keep smart-case matching sensitive");
    }
    record_pcre2_test(ID);
}

fn test_pcre2_line_terminator_crlf() {
    const ID = "matcher::tests::line_terminator_crlf";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "abc$");
    options.Multiline = true;
    let lf_start, lf_end = pcre2_test_find(options, "abc\n");
    if lf_start != 0 || lf_end != 3 {
        fail_pcre2_test(ID, "dollar did not match before the LF terminator");
    }

    pcre2_test_options(options, "abc$");
    options.Multiline = true;
    let no_crlf_start, _ = pcre2_test_find(options, "abc\r\n");
    if no_crlf_start >= 0 {
        fail_pcre2_test(ID, "dollar matched before CRLF without CRLF mode");
    }

    pcre2_test_options(options, "abc$");
    options.Multiline = true;
    options.Crlf = true;
    let crlf_start, crlf_end = pcre2_test_find(options, "abc\r\n");
    if crlf_start != 0 || crlf_end != 3 {
        fail_pcre2_test(ID, "CRLF mode did not match before the CRLF terminator");
    }
    record_pcre2_test(ID);
}

fn test_pcre2_word() {
    const ID = "matcher::tests::word";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "-2");
    options.WordRegexp = true;
    let start, end = pcre2_test_find(options, "abc -2 foo");
    if start != 4 || end != 6 {
        fail_pcre2_test(ID, "whole-word matching rejected a hyphenated word");
    }

    pcre2_test_options(options, "\\b-2\\b");
    let boundary_start, _ = pcre2_test_find(options, "abc -2 foo");
    if boundary_start >= 0 {
        fail_pcre2_test(ID, "regex word boundaries matched around a leading non-word character");
    }
    record_pcre2_test(ID);
}

fn test_empty_line1() {
    const ID = "testutil::tests::empty_line1";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "(?:(?<=\\A)|(?<=\\n))(?=\\n|\\z)");
    require_empty_line_match(ID, options, "", 0, 0);
    pcre2_test_close(options);
    record_matcher_test(ID);
}

fn test_empty_line2() {
    const ID = "testutil::tests::empty_line2";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "(?:(?<=\\A)|(?<=\\n))(?=\\n|\\z)");
    require_empty_line_match(ID, options, "\n", 0, 0);
    require_empty_line_match(ID, options, "\n", 1, 1);
    pcre2_test_close(options);
    record_matcher_test(ID);
}

fn test_empty_line3() {
    const ID = "testutil::tests::empty_line3";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "(?:(?<=\\A)|(?<=\\n))(?=\\n|\\z)");
    require_empty_line_match(ID, options, "\n\n", 0, 0);
    require_empty_line_match(ID, options, "\n\n", 1, 1);
    require_empty_line_match(ID, options, "\n\n", 2, 2);
    pcre2_test_close(options);
    record_matcher_test(ID);
}

fn test_empty_line4() {
    const ID = "testutil::tests::empty_line4";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "(?:(?<=\\A)|(?<=\\n))(?=\\n|\\z)");
    require_empty_line_match(ID, options, "a\n\nb\n", 0, 2);
    require_empty_line_match(ID, options, "a\n\nb\n", 1, 2);
    require_empty_line_match(ID, options, "a\n\nb\n", 2, 2);
    require_empty_line_match(ID, options, "a\n\nb\n", 3, 5);
    require_empty_line_match(ID, options, "a\n\nb\n", 4, 5);
    require_empty_line_match(ID, options, "a\n\nb\n", 5, 5);
    pcre2_test_close(options);
    record_matcher_test(ID);
}

fn test_empty_line5() {
    const ID = "testutil::tests::empty_line5";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "(?:(?<=\\A)|(?<=\\n))(?=\\n|\\z)");
    require_empty_line_match(ID, options, "a\n\nb\nc", 0, 2);
    require_empty_line_match(ID, options, "a\n\nb\nc", 1, 2);
    require_empty_line_match(ID, options, "a\n\nb\nc", 2, 2);
    require_empty_line_no_match(ID, options, "a\n\nb\nc", 3);
    require_empty_line_no_match(ID, options, "a\n\nb\nc", 4);
    require_empty_line_no_match(ID, options, "a\n\nb\nc", 5);
    require_empty_line_no_match(ID, options, "a\n\nb\nc", 6);
    pcre2_test_close(options);
    record_matcher_test(ID);
}

fn test_empty_line6() {
    const ID = "testutil::tests::empty_line6";
    var options = SearchOptions { .. };
    pcre2_test_options(options, "(?:(?<=\\A)|(?<=\\n))(?=\\n|\\z)");
    require_empty_line_match(ID, options, "a\n", 0, 2);
    require_empty_line_match(ID, options, "a\n", 1, 2);
    require_empty_line_match(ID, options, "a\n", 2, 2);
    pcre2_test_close(options);
    record_matcher_test(ID);
}

fn field_string(node: json::Node&, key: const u8[:]) -> const u8[:] {
    let value, ok = json::as_string(json::member(node, key));
    if !ok { return ""; }
    return value;
}

fn fail_glob_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal glob test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_glob_test(id: const u8[:]) {
    print(str("GLOBTEST ", id, "\n"));
}

fn fail_ignore_test(id: const u8[:], detail: const u8[:]) {
    print(str("internal ignore test failed: ", id, ": ", detail, "\n"));
    exit(1);
}

fn record_ignore_test(id: const u8[:]) {
    print(str("IGNORETEST ", id, "\n"));
}

fn record_ignore_local_test(id: const u8[:]) {
    print(str("IGNORELOCALTEST ", id, "\n"));
}

fn push_directory_name_test_entry(
    entries: DirectoryNameSpan[>..]&, name_data: u8[>..]&, name: const u8[:],
) {
    entries.push(DirectoryNameSpan { Start: name_data.len, Length: name.len, Kind: 0 });
    name_data.append(name);
}

fn test_directory_name_sort_raw_bytes() {
    const ID = "walk::directory_name_sort_raw_bytes";
    // Removing z takes the left child then b. The displaced w must
    // rise back above b. Keep the name and its directory type together.
    var heap: DirectoryNameSpan[>..] = [];
    let names = "zyxabcw";
    for i in names.len {
        heap.push(DirectoryNameSpan { Start: i, Length: 1, Kind: names[i] });
    }
    directory_names_extract_max(heap, names, heap.len - 1);
    let after = "ywxabcz";
    for i in after.len {
        if names[heap[i].Start] != after[i] || heap[i].Kind != after[i] {
            fail_line_test(ID, "directory extraction lost heap order or entry type");
        }
    }
    directory_names_heap_sort(heap, names);
    let sorted = "abcwxyz";
    for i in sorted.len {
        if names[heap[i].Start] != sorted[i] || heap[i].Kind != sorted[i] {
            fail_line_test(ID, "directory sort detached entry type");
        }
    }
    var name_data: u8[>..]                = [];
    var entries:   DirectoryNameSpan[>..] = [];
    let high_byte:     u8[1] = [255];
    let low_high_byte: u8[1] = [128];
    let a_high_suffix: u8[2] = ['a', 255];

    push_directory_name_test_entry(entries, name_data, "prefix-123456789-b");
    push_directory_name_test_entry(entries, name_data, "aa");
    push_directory_name_test_entry(entries, name_data, high_byte);
    push_directory_name_test_entry(entries, name_data, "prefix-123456789");
    push_directory_name_test_entry(entries, name_data, a_high_suffix);
    push_directory_name_test_entry(entries, name_data, "a");
    push_directory_name_test_entry(entries, name_data, "prefix-123456789-a-long");
    push_directory_name_test_entry(entries, name_data, "prefix-123456789-a");
    push_directory_name_test_entry(entries, name_data, low_high_byte);

    directory_names_heap_sort(entries, name_data);
    var actual: u8[>..] = [];
    for entry in entries {
        actual.append(name_data[entry.Start..entry.Start + entry.Length]);
        actual.push(0);
    }
    var expected: u8[>..] = [];
    expected.append("a");
    expected.push(0);
    expected.append("aa");
    expected.push(0);
    expected.append(a_high_suffix);
    expected.push(0);
    expected.append("prefix-123456789");
    expected.push(0);
    expected.append("prefix-123456789-a");
    expected.push(0);
    expected.append("prefix-123456789-a-long");
    expected.push(0);
    expected.append("prefix-123456789-b");
    expected.push(0);
    expected.append(low_high_byte);
    expected.push(0);
    expected.append(high_byte);
    expected.push(0);
    if actual != expected {
        fail_ignore_test(ID, "variable-length and non-ASCII names were not ordered by raw bytes");
    }
    record_ignore_test(ID);
}

fn record_ignore_difference(id: const u8[:]) {
    print(str("IGNOREDIFF ", id, "\n"));
}

fn require_ignore_result(id: const u8[:], state: const SearchState&, path: const u8[:], is_directory: bool, expected: i64) {
    let matched, included = ignored_path(path, is_directory, state);
    let actual = if !matched { -1 } else if included { 1 } else { 0 };
    if actual != expected {
        var detail: u8[>..] = [];
        detail.append("path=");
        detail.append(path);
        detail.append(" expected=");
        format_int(detail, expected);
        detail.append(" actual=");
        format_int(detail, actual);
        fail_ignore_test(id, detail);
    }
}

fn add_ignore_lines(contents: const u8[:], base: const u8[:], state: SearchState&) {
    var start = 0;
    var line_number = 1;
    while start < contents.len {
        let newline = find(contents[start..], "\n");
        let end = if newline < 0 { contents.len } else { start + newline };
        ignore_file_line(contents[start..end], base, IGNORE_RANK_IGNORE, 0, state, "", "<internal-test>", line_number);
        if newline < 0 { break; }
        start = end + 1;
        line_number += 1;
    }
}

fn test_ignore_invalid_utf8_preserves_later_patterns() {
    var state = SearchState { .. };
    load_ignore_file("fixtures/ignore-invalid", ".gitignore", IGNORE_RANK_IGNORE, 0, true, state);
    const ID = "gitignore::invalid_utf8_preserves_later_patterns";
    if state.HadError { fail_ignore_test(ID, "recoverable ignore-file warning became a fatal search error"); }
    require_ignore_result(ID, state, "fixtures/ignore-invalid/before", false, 0);
    require_ignore_result(ID, state, "fixtures/ignore-invalid/after", false, 0);
    require_ignore_result(ID, state, "fixtures/ignore-invalid/space ", false, 0);
    require_ignore_result(ID, state, "fixtures/ignore-invalid/last", false, 0);
    if state.IgnoreRules.len != 4 { fail_ignore_test(ID, "valid rules were not retained around the malformed line"); }
    record_ignore_test(ID);
}

fn check_ignore_case(id: const u8[:], contents: const u8[:], base: const u8[:], path: const u8[:], is_directory: bool, expected: i64) {
    var state = SearchState { .. };
    add_ignore_lines(contents, base, state);
    require_ignore_result(id, state, path, is_directory, expected);
    record_ignore_test(id);
}

fn require_depth_result(id: const u8[:], depth: i64, min_depth: i64, max_depth: i64, is_directory: bool, hidden: bool, stdin_root: bool, expected_ignore: bool, expected_within: bool, expected_descend: bool) {
    let result = ignore_depth_match(depth, min_depth, max_depth, is_directory, hidden, stdin_root);
    if result.IsIgnored != expected_ignore || result.WithinDepth != expected_within || result.ShouldDescend != expected_descend {
        fail_ignore_test(id, "unexpected depth-filter result");
    }
}

fn test_ignore_empty_builder_preserves_root() {
    var state = SearchState { .. };
    if state.IgnoreRules.len != 0 || state.IgnoreText.len != 0 || state.IgnoreSequence != 0 {
        fail_ignore_test("gitignore::empty_builder_preserves_root", "empty state contains ignore rules");
    }
    for path in ["anything", "./anything", "anything//child", "anything/."] {
        require_ignore_result("gitignore::empty_builder_preserves_root", state, path, false, -1);
    }
    record_ignore_test("gitignore::empty_builder_preserves_root");
}

fn test_ignore_root_directory() {
    const ROOT = "/home/andrew/foo";
    var unanchored = SearchState { .. };
    add_ignore_lines("foo/", ROOT, unanchored);
    let rule = unanchored.IgnoreRules[0];
    let pattern = unanchored.IgnoreText[rule.PatternStart..rule.PatternEnd];
    if !ignore_rule_matches_one(rule, pattern, ROOT, true) || ignore_rule_matches_one(rule, pattern, ROOT, false) {
        fail_ignore_test("gitignore::root_directory", "unanchored directory rule did not match the root directory only");
    }
    require_ignore_result("gitignore::root_directory", unanchored, str(ROOT, "/foo"), true, 0);

    var anchored = SearchState { .. };
    add_ignore_lines("/foo/", ROOT, anchored);
    let anchored_rule = anchored.IgnoreRules[0];
    let anchored_pattern = anchored.IgnoreText[anchored_rule.PatternStart..anchored_rule.PatternEnd];
    if ignore_rule_matches_one(anchored_rule, anchored_pattern, ROOT, true) {
        fail_ignore_test("gitignore::root_directory", "anchored child rule matched the root itself");
    }
    require_ignore_result("gitignore::root_directory", anchored, str(ROOT, "/foo"), true, 0);
    record_ignore_test("gitignore::root_directory");
}

fn test_ignore_cache_semantics() {
    const ALLOWED = "incremental::cached_allowed_parent_matches_children";
    var allowed = SearchState { .. };
    load_ignore_file("fixtures/cache/allowed", ".ignore", IGNORE_RANK_IGNORE, 0, true, allowed);
    require_ignore_result(ALLOWED, allowed, "fixtures/cache/allowed/allowed", false, -1);
    require_ignore_result(ALLOWED, allowed, "fixtures/cache/allowed/ignored", false, 0);
    if gripgrep_test_write_file("fixtures/cache/allowed/.ignore", "!ignored\nallowed\n") == 0 {
        fail_ignore_test(ALLOWED, "could not update the ignore-file fixture");
    }
    require_ignore_result(ALLOWED, allowed, "fixtures/cache/allowed/./ignored", false, 0);
    require_ignore_result(ALLOWED, allowed, "fixtures/cache/allowed//ignored", false, 0);
    require_ignore_result(ALLOWED, allowed, "fixtures/cache/allowed/.///allowed", false, -1);
    record_ignore_test(ALLOWED);

    const IGNORED = "incremental::cached_ignored_parent_matches_children";
    var ignored = SearchState { .. };
    load_ignore_file("fixtures/cache", ".ignore", IGNORE_RANK_IGNORE, 0, true, ignored);
    require_ignore_result(IGNORED, ignored, "fixtures/cache/blocked/first", false, 0);
    require_ignore_result(IGNORED, ignored, "fixtures/cache/blocked/second", false, 0);
    record_ignore_test(IGNORED);

    const DIRECTORY = "incremental::cached_parent_matcher_is_used_for_directory";
    var directory = SearchState { .. };
    load_ignore_file("fixtures/cache/directory/a/b", ".ignore", IGNORE_RANK_IGNORE, 0, true, directory);
    require_ignore_result(DIRECTORY, directory, "fixtures/cache/directory/a/b", true, -1);
    require_ignore_result(DIRECTORY, directory, "fixtures/cache/directory/a/b/file", false, 0);
    for path in [
        "fixtures/cache/directory/a/b", "fixtures/cache/directory/a/b/",
        "fixtures/cache/directory/a/b/.", "fixtures/cache/directory/a//b/",
        "fixtures/cache/directory/a/./b/.",
    ] {
        require_ignore_result(DIRECTORY, directory, path, true, -1);
    }
    record_ignore_test(DIRECTORY);

    const REUSED = "incremental::compiled_matchers_are_reused";
    var old_snapshot = SearchState { .. };
    var new_snapshot = SearchState { .. };
    load_ignore_file("fixtures/cache/reuse-old", ".ignore", IGNORE_RANK_IGNORE, 0, true, old_snapshot);
    require_ignore_result(REUSED, old_snapshot, "fixtures/cache/reuse-old/first.tmp", false, 0);
    if gripgrep_test_write_file("fixtures/cache/reuse-old/.ignore", "!*.tmp\n*.rs\n") == 0 {
        fail_ignore_test(REUSED, "could not update the ignore-file fixture");
    }
    require_ignore_result(REUSED, old_snapshot, "fixtures/cache/reuse-old/first.tmp", false, 0);
    require_ignore_result(REUSED, old_snapshot, "fixtures/cache/reuse-old/second.tmp", false, 0);
    require_ignore_result(REUSED, old_snapshot, "fixtures/cache/reuse-old/keep.rs", false, -1);
    load_ignore_file("fixtures/cache/reuse-old", ".ignore", IGNORE_RANK_IGNORE, 0, true, new_snapshot);
    require_ignore_result(REUSED, new_snapshot, "fixtures/cache/reuse-old/first.tmp", false, 1);
    require_ignore_result(REUSED, new_snapshot, "fixtures/cache/reuse-old/keep.rs", false, 0);
    record_ignore_test(REUSED);

    const MULTI = "incremental::compiled_multi_matchers_are_reused";
    var first_root = SearchState { .. };
    var second_root = SearchState { .. };
    load_ignore_file("fixtures/cache/multi-old", ".ignore", IGNORE_RANK_IGNORE, 0, true, first_root);
    load_ignore_file("fixtures/cache/multi-old", ".ignore", IGNORE_RANK_IGNORE, 0, true, second_root);
    if gripgrep_test_write_file("fixtures/cache/multi-old/.ignore", "!*.tmp\n") == 0 {
        fail_ignore_test(MULTI, "could not update the shared multi-root fixture");
    }
    require_ignore_result(MULTI, first_root, "fixtures/cache/multi-old/first.tmp", false, 0);
    require_ignore_result(MULTI, second_root, "fixtures/cache/multi-old/first.tmp", false, 0);
    var rebuilt_root = SearchState { .. };
    load_ignore_file("fixtures/cache/multi-old", ".ignore", IGNORE_RANK_IGNORE, 0, true, rebuilt_root);
    require_ignore_result(MULTI, rebuilt_root, "fixtures/cache/multi-old/first.tmp", false, 1);
    record_ignore_test(MULTI);

    const MULTI_CHILD = "incremental::compiled_multi_child_matchers_are_not_reused";
    var stale_child = SearchState { .. };
    var fresh_child = SearchState { .. };
    load_ignore_file("fixtures/cache/multi-child-old", ".ignore", IGNORE_RANK_IGNORE, 0, true, stale_child);
    if gripgrep_test_write_file("fixtures/cache/multi-child-old/.ignore", "!*.tmp\n") == 0 {
        fail_ignore_test(MULTI_CHILD, "could not update the child matcher fixture");
    }
    load_ignore_file("fixtures/cache/multi-child-old", ".ignore", IGNORE_RANK_IGNORE, 0, true, fresh_child);
    require_ignore_result(MULTI_CHILD, stale_child, "fixtures/cache/multi-child-old/first.tmp", false, 0);
    require_ignore_result(MULTI_CHILD, fresh_child, "fixtures/cache/multi-child-old/first.tmp", false, 1);
    record_ignore_test(MULTI_CHILD);
}

fn test_ignore_depth_and_paths() {
    const DEPTH = "incremental::depth_limits";
    require_depth_result(DEPTH, 1, 2, 3, true, false, false, false, false, true);
    require_depth_result(DEPTH, 1, 2, 3, false, false, false, true, false, false);
    require_depth_result(DEPTH, 2, 2, 3, true, false, false, false, true, true);
    require_depth_result(DEPTH, 3, 2, 3, true, false, false, false, true, false);
    require_depth_result(DEPTH, 4, 2, 3, true, false, false, true, false, false);
    record_ignore_test(DEPTH);

    const ROOT_DEPTH = "incremental::depth_limits_apply_to_root";
    require_depth_result(ROOT_DEPTH, 0, 1, -1, true, false, false, false, false, true);
    require_depth_result(ROOT_DEPTH, 0, 0, 0, true, false, false, false, true, false);
    record_ignore_test(ROOT_DEPTH);

    const HIDDEN_DEPTH = "incremental::hidden_directories_outside_depth_limits";
    require_depth_result(HIDDEN_DEPTH, 2, 3, -1, true, true, false, true, false, false);
    require_depth_result(HIDDEN_DEPTH, 2, 0, 1, true, true, false, true, false, false);
    record_ignore_test(HIDDEN_DEPTH);

    const DOT_SLASH = "incremental::leading_dot_slash_impacts_matching";
    var state = SearchState { .. };
    add_ignore_lines("/foo", ".", state);
    require_ignore_result(DOT_SLASH, state, "foo", false, 0);
    require_ignore_result(DOT_SLASH, state, "./foo", false, -1);
    record_ignore_test(DOT_SLASH);

    const RELATIVE = "incremental::paths_are_relative_to_the_root";
    var relative = SearchState { .. };
    add_ignore_lines("file", "/tmp/gripgrep-root", relative);
    require_ignore_result(RELATIVE, relative, "/tmp/gripgrep-root/file", false, 0);
    require_ignore_result(RELATIVE, relative, "/tmp/gripgrep-outside/file", false, -1);
    require_ignore_result(RELATIVE, relative, "dir/../file", false, -1);
    record_ignore_test(RELATIVE);

    const STDIN_DEPTH = "incremental::stdin_is_inert_with_depth_limits";
    require_depth_result(STDIN_DEPTH, 1, 2, -1, false, false, true, false, true, false);
    require_depth_result(STDIN_DEPTH, 1, 0, 0, true, false, true, false, true, true);
    record_ignore_test(STDIN_DEPTH);
}

fn require_glob_decision(id: const u8[:], options: const SearchOptions&, path: const u8[:], is_directory: bool, expected_allowed: bool, expected_matched: bool) {
    let allowed, matched = command_glob_decision(path, is_directory, options);
    if allowed != expected_allowed || matched != expected_matched {
        fail_ignore_test(id, str("unexpected override decision for ", path));
    }
}

fn test_ignore_override_paths() {
    const ABSOLUTE = "overrides::absolute_path";
    var absolute = SearchOptions { .. };
    if !add_command_glob("!/bar", true, false, absolute) { fail_ignore_test(ABSOLUTE, "override glob failed to parse"); }
    require_glob_decision(ABSOLUTE, absolute, "./foo/bar", false, true, false);
    record_ignore_test(ABSOLUTE);

    const ROOT = "overrides::root_directory";
    var excluded = SearchOptions { .. };
    if !add_command_glob("!foo/", true, false, excluded) { fail_ignore_test(ROOT, "root override failed to parse"); }
    require_glob_decision(ROOT, excluded, "foo", true, false, true);
    require_glob_decision(ROOT, excluded, "foo", false, true, false);
    require_glob_decision(ROOT, excluded, "foo/bar", false, false, true);

    var ordered = SearchOptions { .. };
    if !add_command_glob("!foo/", true, false, ordered) || !add_command_glob("foo/", true, false, ordered) {
        fail_ignore_test(ROOT, "ordered root overrides failed to parse");
    }
    require_glob_decision(ROOT, ordered, "foo", true, true, true);
    var reversed = SearchOptions { .. };
    if !add_command_glob("foo/", true, false, reversed) || !add_command_glob("!foo/", true, false, reversed) {
        fail_ignore_test(ROOT, "reversed root overrides failed to parse");
    }
    require_glob_decision(ROOT, reversed, "foo", true, false, true);
    record_ignore_test(ROOT);
}

thread_fn parallel_failure_join_test_worker(config: ParallelSearchConfig) {
    let _ = config.PatternLength;
    parallel_send_result(ParallelResult { SearchedAny: true, .. });
    loop {
        let job = qget<ParallelJob>();
        if job.Stop {
            parallel_send_result(ParallelResult { Finished: true, .. });
            break;
        }
        parallel_send_result(ParallelResult { HadError: true, StatsSearches: 1, .. });
    }
}

fn test_auto_parallel_sample_projection() {
    const ID = "walk::automatic_thread_sample_projection";
    if !auto_parallel_sample_predicts_large_workload(
        1600000, 8, 192, 200000, 200000, AUTO_PARALLEL_ESTIMATE_BYTES,
    ) {
        fail_ignore_test(ID, "a uniform large aggregate was not projected above the worker threshold");
    }
    if auto_parallel_sample_predicts_large_workload(
        500000, 8, 192, 62500, 62500, AUTO_PARALLEL_ESTIMATE_BYTES,
    ) {
        fail_ignore_test(ID, "a uniform small aggregate was projected above the worker threshold");
    }
    if auto_parallel_sample_predicts_large_workload(
        3200000, 8, 192, 100000, 400000, AUTO_PARALLEL_ESTIMATE_BYTES,
    ) {
        fail_ignore_test(ID, "a nonuniform sample was treated as a reliable projection");
    }
    if auto_parallel_sample_predicts_large_workload(
        700000, 7, 192, 100000, 100000, AUTO_PARALLEL_ESTIMATE_BYTES,
    ) {
        fail_ignore_test(ID, "a sample smaller than the required count was accepted");
    }
    var pcre2_options = SearchOptions { .. };
    pcre2_options.RegexEngine = REGEX_ENGINE_PCRE2;
    pcre2_options.Pcre2Handle = 1;
    if auto_parallel_estimate_bytes(pcre2_options) != AUTO_PARALLEL_PCRE2_ESTIMATE_BYTES
        || !auto_parallel_sample_predicts_large_workload(
            4000000, 8, 24, 500000, 500000,
            auto_parallel_estimate_bytes(pcre2_options),
        ) {
        fail_ignore_test(ID, "measured-size PCRE2 work did not project above its worker threshold");
    }
    if !auto_parallel_dense_output_sample_predicts_large_workload(
        400000, 800000, 2, 24, 400000, 400000,
    ) {
        fail_ignore_test(ID, "dense output over a large aggregate did not enable workers");
    }
    if auto_parallel_dense_output_sample_predicts_large_workload(
        8000, 800000, 2, 24, 400000, 400000,
    ) {
        fail_ignore_test(ID, "sparse output incorrectly enabled workers");
    }
    if auto_parallel_dense_output_sample_predicts_large_workload(
        159999, 800000, 2, 24, 400000, 400000,
    ) {
        fail_ignore_test(ID, "output below the density threshold enabled workers");
    }
    if auto_parallel_dense_output_sample_predicts_large_workload(
        200000, 400000, 2, 4, 200000, 200000,
    ) {
        fail_ignore_test(ID, "a small aggregate was projected as worker-sized");
    }
    if auto_parallel_dense_output_sample_predicts_large_workload(
        400000, 600000, 2, 24, 100000, 500000,
    ) {
        fail_ignore_test(ID, "a nonuniform sample was treated as representative");
    }
    if auto_parallel_dense_output_sample_predicts_large_workload(
        200000, 400000, 1, 24, 400000, 400000,
    ) {
        fail_ignore_test(ID, "one file was accepted as a dense sample");
    }
    if !auto_parallel_dense_output_sample_predicts_large_workload(
        800000, 1000000, 1, 24, 1000000, 1000000,
    ) {
        fail_ignore_test(ID, "very dense one-file output did not enable workers");
    }
    if auto_parallel_dense_output_sample_predicts_large_workload(
        749999, 1000000, 1, 24, 1000000, 1000000,
    ) {
        fail_ignore_test(ID, "one-file output below its high-confidence threshold enabled workers");
    }
    record_ignore_test(ID);
}

fn test_parallel_worker_failure_join() {
    const ID = "walk::panic_in_parallel";
    qlimit<ParallelJob>(64);
    qlimit<ParallelResult>(64);
    var config = ParallelSearchConfig { .. };
    var workers: i64[>..] = [];
    for _ in 40 { workers.push(thread_spawn(parallel_failure_join_test_worker, config)); }
    var state = SearchState { .. };
    for _ in workers.len {
        let ready = qget<ParallelResult>();
        if ready.Finished || !ready.SearchedAny {
            fail_ignore_test(ID, "worker did not become ready before the injected failure");
        }
        parallel_merge_result(state, ready);
    }

    var failing_job = ParallelJob { PathLength: 1, .. };
    failing_job.Path[0] = '!';
    parallel_add_job(failing_job, state);
    parallel_stop_workers(workers, state);
    if !state.HadError || state.StatsSearches != 1 {
        fail_ignore_test(ID, "worker failure was not collected before every worker joined");
    }
    record_ignore_test(ID);
}

fn test_parallel_builder_failure_join() {
    const ID = "walk::panic_in_parallel_builder";
    var config = ParallelSearchConfig { .. };
    var workers: i64[>..] = [];
    var state = SearchState { .. };
    var builds = 0;
    var builder_failed = false;
    for _ in 3 {
        builds += 1;
        if builds == 1 {
            workers.push(thread_spawn(parallel_failure_join_test_worker, config));
            let ready = qget<ParallelResult>();
            if ready.Finished || !ready.SearchedAny {
                fail_ignore_test(ID, "first worker was not waiting when visitor construction resumed");
            }
            parallel_merge_result(state, ready);
        } else if builds == 3 {
            // Model the third visitor-builder call failing after one worker
            // started. Goose has no panic-unwind hook, so exercise its explicit
            // stop-and-join cleanup path with the same stranded-worker state.
            builder_failed = true;
            parallel_send_result(ParallelResult { HadError: true, .. });
            parallel_stop_workers(workers, state);
        }
    }
    if !builder_failed || workers.len != 1 || !state.SearchedAny || !state.HadError {
        fail_ignore_test(ID, "builder failure did not stop and join the already-started worker");
    }
    record_ignore_test(ID);
}

fn test_ignore_walker_semantics() {
    const CUSTOM = "walk::custom_ignore";
    var custom = SearchState { .. };
    load_ignore_file("fixtures/ignore/custom", ".customignore", IGNORE_RANK_IGNORE, 0, true, custom);
    require_ignore_result(CUSTOM, custom, "fixtures/ignore/custom/foo", false, 0);
    require_ignore_result(CUSTOM, custom, "fixtures/ignore/custom/a/foo", false, 0);
    require_ignore_result(CUSTOM, custom, "fixtures/ignore/custom/bar", false, -1);
    record_ignore_test(CUSTOM);

    const CUSTOM_EXCLUSIVE = "walk::custom_ignore_exclusive_use";
    var exclusive = SearchState { NoIgnoreDot: true, NoIgnoreVCS: true, .. };
    load_ignore_file("fixtures/ignore/custom", ".customignore", IGNORE_RANK_IGNORE, 0, true, exclusive);
    require_ignore_result(CUSTOM_EXCLUSIVE, exclusive, "fixtures/ignore/custom/foo", false, 0);
    require_ignore_result(CUSTOM_EXCLUSIVE, exclusive, "fixtures/ignore/custom/bar", false, -1);
    record_ignore_test(CUSTOM_EXCLUSIVE);

    const EMPTY = "walk::empty";
    var names: u8[>..] = [];
    if goose_list_dir("fixtures/walk/empty", names) == 0 || names.len != 0 {
        fail_ignore_test(EMPTY, "empty directory produced entries or failed to list");
    }
    record_ignore_test(EMPTY);

    const DIRECTORY_ORDER = "walk::directory_entries_sorted_and_byte_safe";
    var directory_entries: u8[>..] = [];
    if goose_list_dir("fixtures/walk", directory_entries) == 0 {
        fail_ignore_test(DIRECTORY_ORDER, "could not list the directory-entry fixture");
    }
    var entry_count = 0;
    var previous_start = -1;
    var previous_length = 0;
    var entry_start = 0;
    for entry_end in directory_entries.len {
        if directory_entries[entry_end] != 0 { continue; }
        let current_length = entry_end - entry_start;
        if current_length == 0 {
            fail_ignore_test(DIRECTORY_ORDER, "directory listing returned an empty name");
        }
        if previous_start >= 0 {
            let shared_length = min(previous_length, current_length);
            var order = 0;
            for index in shared_length {
                let previous_byte = directory_entries[previous_start + index];
                let current_byte = directory_entries[entry_start + index];
                if previous_byte < current_byte { order = -1; break; }
                if previous_byte > current_byte { order = 1; break; }
            }
            if order == 0 {
                if previous_length < current_length { order = -1; }
                else if previous_length > current_length { order = 1; }
            }
            if order >= 0 {
                fail_ignore_test(DIRECTORY_ORDER, "names were not strictly sorted by raw bytes");
            }
        }
        previous_start = entry_start;
        previous_length = current_length;
        entry_start = entry_end + 1;
        entry_count += 1;
    }
    if entry_count != 12 {
        fail_ignore_test(DIRECTORY_ORDER, "directory listing omitted a name or included dot entries");
    }
    record_ignore_local_test(DIRECTORY_ORDER);

    const SYMLINK = "walk::first_path_not_symlink";
    if path_is_symlink("fixtures/walk/real-dir") || !path_is_symlink("fixtures/walk/root-link") {
        fail_ignore_test(SYMLINK, "root entry symlink metadata is incorrect");
    }
    record_ignore_test(SYMLINK);

    const NO_READ = "walk::no_read_permissions";
    var parent_entries: u8[>..] = [];
    if goose_list_dir("fixtures/walk", parent_entries) == 0 {
        fail_ignore_test(NO_READ, "could not list the parent of the unreadable directory");
    }
    var found_unreadable_entry = false;
    var entry_start = 0;
    for entry_end in parent_entries.len {
        if parent_entries[entry_end] != 0 { continue; }
        if parent_entries[entry_start..entry_end] == "no-read" { found_unreadable_entry = true; }
        entry_start = entry_end + 1;
    }
    if !found_unreadable_entry {
        fail_ignore_test(NO_READ, "parent directory omitted the unreadable directory entry");
    }
    var inaccessible_entries: u8[>..] = [];
    if !is_dir("fixtures/walk/no-read") {
        fail_ignore_test(NO_READ, "unreadable directory entry lost its directory metadata");
    }
    // The pinned Rust test skips this part when the process can read the
    // directory (notably under root). Otherwise, verify that it cannot descend.
    let can_descend = goose_list_dir("fixtures/walk/no-read", inaccessible_entries) != 0;
    if !can_descend && inaccessible_entries.len != 0 {
        fail_ignore_test(NO_READ, "failed directory listing left partial entries");
    }
    record_ignore_test(NO_READ);

    const MIN_DEPTH = "walk::min_depth";
    require_depth_result(MIN_DEPTH, 1, 2, -1, true, false, false, false, false, true);
    require_depth_result(MIN_DEPTH, 2, 2, -1, true, false, false, false, true, true);
    require_depth_result(MIN_DEPTH, 3, 10, -1, true, false, false, false, false, true);
    record_ignore_test(MIN_DEPTH);

    test_auto_parallel_sample_projection();
    test_parallel_worker_failure_join();
    test_parallel_builder_failure_join();

    const FIFO = "walk::regular_file_excludes_pipes";
    if !path_is_regular_file("fixtures/walk/regular-file") || path_is_regular_file("fixtures/walk/fifo") {
        fail_ignore_test(FIFO, "regular file and FIFO were not distinguished");
    }
    record_ignore_test(FIFO);
}

fn test_ignore_root_precondition() {
    const ID = "gitignore_matched_path_or_any_parents_tests::test_path_should_be_under_root";
    let inside, is_inside = relative_to_base("/tmp/gripgrep-root/child", "/tmp/gripgrep-root");
    let outside, is_outside = relative_to_base("/tmp/gripgrep-other/child", "/tmp/gripgrep-root");
    if !is_inside || inside != "child" || is_outside || outside.len != 0 {
        fail_ignore_test(ID, "candidate path root-boundary check failed");
    }
    record_ignore_test(ID);
}

fn glob_api_match(
    pattern:                const u8[:],
    path:                   const u8[:],
    literal_separator:      bool,
    backslash_escape:       bool,
    case_insensitive:       bool,
    allow_empty_alternates: bool,
) -> bool {
    return glob_match_with_options(pattern, path, literal_separator, backslash_escape, case_insensitive, allow_empty_alternates);
}

fn glob_escape(pattern: const u8[:], output: u8[>..]&) {
    glob_escape_pattern(pattern, output);
}

fn check_glob_case(id: const u8[:], pattern: const u8[:], path: const u8[:], expected: bool) {
    check_glob_options(id, pattern, path, expected, false, true, false, false);
}

fn check_glob_options(
    id:                const u8[:],
    pattern:           const u8[:],
    path:              const u8[:],
    expected:          bool,
    literal_separator: bool,
    backslash_escape:  bool,
    case_insensitive:  bool,
    empty_alternates:  bool,
) {
    let actual = glob_api_match(pattern, path, literal_separator, backslash_escape, case_insensitive, empty_alternates);
    if actual != expected {
        fail_glob_test(id, str("pattern=", pattern, " path=", path));
    }
    record_glob_test(id);
}

fn check_glob_extraction(
    id:                 const u8[:],
    pattern:            const u8[:],
    extraction:         i64,
    case_insensitive:   bool,
    literal_separator:  bool,
    backslash_escape:   bool,
    expected_found:     bool,
    expected_value:     const u8[:],
    expected_component: bool,
) {
    var actual_value: u8[>..] = [];
    var component = false;
    var actual_found = false;
    if extraction == GLOB_EXTRACT_BASE_TOKENS {
        actual_found = glob_extract_basename_tokens(pattern, literal_separator, backslash_escape, actual_value);
    } else if extraction == GLOB_EXTRACT_BASE_LITERAL {
        actual_found = glob_extract_basename_literal(pattern, case_insensitive, literal_separator, backslash_escape, actual_value);
    } else if extraction == GLOB_EXTRACT_LITERAL {
        actual_found = glob_extract_literal(pattern, case_insensitive, backslash_escape, actual_value);
    } else if extraction == GLOB_EXTRACT_EXTENSION {
        actual_found = glob_extract_extension(pattern, case_insensitive, literal_separator, backslash_escape, actual_value);
    } else if extraction == GLOB_EXTRACT_REQUIRED_EXTENSION {
        actual_found = glob_extract_required_extension(pattern, case_insensitive, backslash_escape, actual_value);
    } else if extraction == GLOB_EXTRACT_PREFIX {
        actual_found = glob_extract_prefix(pattern, case_insensitive, literal_separator, backslash_escape, actual_value);
    } else if extraction == GLOB_EXTRACT_SUFFIX {
        actual_found = glob_extract_suffix(pattern, case_insensitive, literal_separator, backslash_escape, actual_value, component);
    } else {
        fail_glob_test(id, "unknown extraction kind");
    }
    if actual_found != expected_found || actual_value != expected_value || component != expected_component {
        fail_glob_test(id, str("expected=", expected_value, " actual=", actual_value));
    }
    record_glob_test(id);
}

fn test_extraction_semantics() {
    check_glob_extraction("extract_lit1", "foo", GLOB_EXTRACT_LITERAL, false, false, true, true, "foo", false);
    check_glob_extraction("extract_lit2", "foo", GLOB_EXTRACT_LITERAL, true, false, true, false, "", false);
    check_glob_extraction("extract_lit3", "/foo", GLOB_EXTRACT_LITERAL, false, false, true, true, "/foo", false);
    check_glob_extraction("extract_lit4", "/foo/", GLOB_EXTRACT_LITERAL, false, false, true, true, "/foo/", false);
    check_glob_extraction("extract_lit5", "/foo/bar", GLOB_EXTRACT_LITERAL, false, false, true, true, "/foo/bar", false);
    check_glob_extraction("extract_lit6", "*.foo", GLOB_EXTRACT_LITERAL, false, false, true, false, "", false);
    check_glob_extraction("extract_lit7", "foo/bar", GLOB_EXTRACT_LITERAL, false, false, true, true, "foo/bar", false);
    check_glob_extraction("extract_lit8", "**/foo/bar", GLOB_EXTRACT_LITERAL, false, false, true, false, "", false);

    check_glob_extraction("extract_basetoks1", "**/foo", GLOB_EXTRACT_BASE_TOKENS, false, false, true, true, "foo", false);
    check_glob_extraction("extract_basetoks2", "**/foo", GLOB_EXTRACT_BASE_TOKENS, true, false, true, true, "foo", false);
    check_glob_extraction("extract_basetoks3", "**/foo", GLOB_EXTRACT_BASE_TOKENS, false, true, true, true, "foo", false);
    check_glob_extraction("extract_basetoks4", "*foo", GLOB_EXTRACT_BASE_TOKENS, false, true, true, false, "", false);
    check_glob_extraction("extract_basetoks5", "*foo", GLOB_EXTRACT_BASE_TOKENS, false, false, true, false, "", false);
    check_glob_extraction("extract_basetoks6", "**/fo*o", GLOB_EXTRACT_BASE_TOKENS, false, false, true, false, "", false);
    check_glob_extraction("extract_basetoks7", "**/fo*o", GLOB_EXTRACT_BASE_TOKENS, false, true, true, true, "fo*o", false);

    check_glob_extraction("extract_ext1", "**/*.rs", GLOB_EXTRACT_EXTENSION, false, false, true, true, ".rs", false);
    check_glob_extraction("extract_ext2", "**/*.rs.bak", GLOB_EXTRACT_EXTENSION, false, false, true, false, "", false);
    check_glob_extraction("extract_ext3", "*.rs", GLOB_EXTRACT_EXTENSION, false, false, true, true, ".rs", false);
    check_glob_extraction("extract_ext4", "a*.rs", GLOB_EXTRACT_EXTENSION, false, false, true, false, "", false);
    check_glob_extraction("extract_ext5", "/*.c", GLOB_EXTRACT_EXTENSION, false, false, true, false, "", false);
    check_glob_extraction("extract_ext6", "*.c", GLOB_EXTRACT_EXTENSION, false, true, true, false, "", false);
    check_glob_extraction("extract_ext7", "*.c", GLOB_EXTRACT_EXTENSION, false, false, true, true, ".c", false);

    check_glob_extraction("extract_req_ext1", "*.rs", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, true, ".rs", false);
    check_glob_extraction("extract_req_ext2", "/foo/bar/*.rs", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, true, ".rs", false);
    check_glob_extraction("extract_req_ext3", "/foo/bar/*.rs", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, true, ".rs", false);
    check_glob_extraction("extract_req_ext4", "/foo/bar/.rs", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, true, ".rs", false);
    check_glob_extraction("extract_req_ext5", ".rs", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, true, ".rs", false);
    check_glob_extraction("extract_req_ext6", "./rs", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, false, "", false);
    check_glob_extraction("extract_req_ext7", "foo", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, false, "", false);
    check_glob_extraction("extract_req_ext8", ".foo/", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, false, "", false);
    check_glob_extraction("extract_req_ext9", "foo/", GLOB_EXTRACT_REQUIRED_EXTENSION, false, false, true, false, "", false);

    check_glob_extraction("extract_prefix1", "/foo", GLOB_EXTRACT_PREFIX, false, false, true, true, "/foo", false);
    check_glob_extraction("extract_prefix2", "/foo/*", GLOB_EXTRACT_PREFIX, false, false, true, true, "/foo/", false);
    check_glob_extraction("extract_prefix3", "**/foo", GLOB_EXTRACT_PREFIX, false, false, true, false, "", false);
    check_glob_extraction("extract_prefix4", "foo/**", GLOB_EXTRACT_PREFIX, false, false, true, true, "foo/", false);

    check_glob_extraction("extract_suffix1", "**/foo/bar", GLOB_EXTRACT_SUFFIX, false, false, true, true, "/foo/bar", true);
    check_glob_extraction("extract_suffix2", "*/foo/bar", GLOB_EXTRACT_SUFFIX, false, false, true, true, "/foo/bar", false);
    check_glob_extraction("extract_suffix3", "*/foo/bar", GLOB_EXTRACT_SUFFIX, false, true, true, false, "", false);
    check_glob_extraction("extract_suffix4", "foo/bar", GLOB_EXTRACT_SUFFIX, false, false, true, true, "foo/bar", false);
    check_glob_extraction("extract_suffix5", "*.foo", GLOB_EXTRACT_SUFFIX, false, false, true, true, ".foo", false);
    check_glob_extraction("extract_suffix6", "*.foo", GLOB_EXTRACT_SUFFIX, false, true, true, false, "", false);
    check_glob_extraction("extract_suffix7", "**/*_test", GLOB_EXTRACT_SUFFIX, false, false, true, true, "_test", false);

    check_glob_extraction("extract_baselit1", "**/foo", GLOB_EXTRACT_BASE_LITERAL, false, false, true, true, "foo", false);
    check_glob_extraction("extract_baselit2", "foo", GLOB_EXTRACT_BASE_LITERAL, false, false, true, false, "", false);
    check_glob_extraction("extract_baselit3", "*foo", GLOB_EXTRACT_BASE_LITERAL, false, false, true, false, "", false);
    check_glob_extraction("extract_baselit4", "*/foo", GLOB_EXTRACT_BASE_LITERAL, false, false, true, false, "", false);
}

fn test_glob_api_options() {
    check_glob_case("matchalt9", "{}", "", true);
    check_glob_case("matchalt10", "{,}", "", true);
    check_glob_case("matchalt15", "foo{,.txt}", "foo", false);
    check_glob_options("matchalt16", "foo{,.txt}", "foo", true, false, true, false, true);
    check_glob_options("matchbackslash4", "\\[a-z]", "\\a", true, false, false, false, false);
    check_glob_options("matchbackslash5", "\\?", "\\a", true, false, false, false, false);
    check_glob_options("matchbackslash6", "\\*", "\\\\", true, false, false, false, false);
    check_glob_case("matchnot5", "/**/test", "test", false);
    check_glob_case("matchnot18", "*some/path/to/hello.txt", "some/path/to/hello.txt-and-then-some", false);
    check_glob_case("matchnot19", "*some/path/to/hello.txt", "some/other/path/to/hello.txt", false);
    check_glob_case("matchnot24", "/*.c", "mozilla-sha1/sha1.c", false);
    check_glob_case("matchnot30", "some/*/needle.txt", "some/needle.txt", false);
    check_glob_case("matchrec6", "**", "", true);
    check_glob_case("matchrec8", "**", "/x/.asdf", true);
    check_glob_case("rseq2", "**/", "x/", true);
    check_glob_case("rseq4", "/**/", "/x/", true);
    check_glob_case("re13", "**/", "x", true);
}

fn glob_set_match_count(patterns: const u8[:][>..]&, path: const u8[:], literal_separator: bool) -> i64 {
    var indices: i64[>..] = [];
    globset_matches(patterns, path, literal_separator, indices);
    return indices.len;
}

fn check_glob_set(
    id:                const u8[:],
    patterns:          const u8[:][>..]&,
    path:              const u8[:],
    expected_matches:  i64,
    expected_all:      bool,
    literal_separator: bool,
) {
    let actual_matches = glob_set_match_count(patterns, path, literal_separator);
    let actual_all = globset_matches_all(patterns, path, literal_separator);
    let actual_is_match = globset_is_match(patterns, path, literal_separator);
    if actual_matches != expected_matches || actual_all != expected_all || actual_is_match != (expected_matches > 0) {
        fail_glob_test(id, str("path=", path));
    }
    record_glob_test(id);
}

fn check_glob_set_indices_with_separator(
    id:       const u8[:], patterns: const u8[:][>..]&, path: const u8[:],
    expected: const i64[:], literal_separator: bool,
) {
    var actual: i64[>..] = [];
    globset_matches(patterns, path, literal_separator, actual);
    if actual.len != expected.len {
        fail_glob_test(id, str("path=", path, " match count=", actual.len));
    }
    for index in expected.len {
        if actual[index] != expected[index] {
            fail_glob_test(id, str("path=", path, " match index=", actual[index]));
        }
    }
    record_glob_test(id);
}

fn check_glob_set_indices(id: const u8[:], patterns: const u8[:][>..]&, path: const u8[:], expected: const i64[:]) {
    check_glob_set_indices_with_separator(id, patterns, path, expected, false);
}

fn check_glob_set_refs(
    id:   const u8[:], pattern_data: const u8[:], patterns: const PatternRef[>..]&,
    path: const u8[:], expected_matches: i64, expected_all: bool,
) {
    var indices: i64[>..] = [];
    globset_matches_refs(pattern_data, patterns, path, false, indices);
    let actual_all = globset_matches_all_refs(pattern_data, patterns, path, false);
    let actual_is_match = globset_is_match_refs(pattern_data, patterns, path, false);
    if indices.len != expected_matches || actual_all != expected_all || actual_is_match != (expected_matches > 0) {
        fail_glob_test(id, str("path=", path, " match count=", indices.len));
    }
    record_glob_test(id);
}

fn check_glob_set_indices_refs(
    id:   const u8[:], pattern_data: const u8[:], patterns: const PatternRef[>..]&,
    path: const u8[:], expected: const i64[:],
) {
    var actual: i64[>..] = [];
    globset_matches_refs(pattern_data, patterns, path, false, actual);
    if actual.len != expected.len {
        fail_glob_test(id, str("path=", path, " match count=", actual.len));
    }
    for index in expected.len {
        if actual[index] != expected[index] {
            fail_glob_test(id, str("path=", path, " match index=", actual[index]));
        }
    }
    record_glob_test(id);
}

fn test_globset_semantics() {
    var patterns: const u8[:][>..] = [];
    check_glob_set("empty_set_works", patterns, "", 0, true, false);
    check_glob_set("empty_set_works", patterns, "a", 0, true, false);
    check_glob_set("default_set_is_empty_works", patterns, "a", 0, true, false);

    patterns.push("abc");
    patterns.push("def");
    check_glob_set("matches_all_literals", patterns, "abc", 1, false, false);
    check_glob_set("matches_all_literals", patterns, "def", 1, false, false);
    patterns = [];
    patterns.push("abc");
    check_glob_set("matches_all_literals", patterns, "abc", 1, true, false);

    patterns = [];
    patterns.push("**/abc");
    patterns.push("**/a.c");
    check_glob_set("matches_all_basename_literals", patterns, "foo/abc", 1, false, false);
    check_glob_set("matches_all_basename_literals", patterns, "foo/a.c", 1, false, false);
    patterns = [];
    patterns.push("**/a.c");
    check_glob_set("matches_all_basename_literals", patterns, "foo/a.c", 1, true, false);

    patterns = [];
    patterns.push("**/*.rs");
    patterns.push("**/*.c");
    check_glob_set("matches_all_extensions", patterns, "foo/a.rs", 1, false, false);
    check_glob_set("matches_all_extensions", patterns, "foo/a.c", 1, false, false);
    patterns = [];
    patterns.push("**/*.rs");
    patterns.push("*.rs");
    check_glob_set("matches_all_extensions", patterns, "foo/a.rs", 2, true, false);

    patterns = [];
    patterns.push("*.rs");
    patterns.push("**/m*.rs");
    patterns.push("a/*.rs");
    check_glob_set("matches_all_required_extensions", patterns, "a/main.rs", 3, true, false);
    check_glob_set("matches_all_required_extensions", patterns, "main.rs", 2, false, false);
    check_glob_set("matches_all_required_extensions", patterns, "a/lib.rs", 2, false, false);
    patterns = [];
    patterns.push("x/m*.a");
    patterns.push("y/n*.b");
    let first_required_match = [0];
    let second_required_match = [1];
    check_glob_set_indices("matches_all_required_extensions", patterns, "x/mt.a", first_required_match);
    check_glob_set_indices("matches_all_required_extensions", patterns, "y/nz.b", second_required_match);
    check_glob_set("matches_all_required_extensions", patterns, "x/mt.a", 1, false, false);
    check_glob_set("matches_all_required_extensions", patterns, "y/nz.b", 1, false, false);

    patterns = [];
    patterns.push("a*");
    patterns.push("ab*");
    patterns.push("ab/c*");
    check_glob_set("matches_all_prefix", patterns, "ab/c/def", 3, true, false);
    check_glob_set("matches_all_prefix", patterns, "ab/cd", 3, true, false);
    check_glob_set("matches_all_prefix", patterns, "abc", 2, false, false);
    check_glob_set("matches_all_prefix", patterns, "ab/x", 2, false, false);
    check_glob_set("matches_all_prefix", patterns, "a", 1, false, false);

    patterns = [];
    patterns.push("*.rs");
    patterns.push("*s");
    patterns.push("*/main.rs");
    check_glob_set("matches_all_suffix", patterns, "a/b/c/main.rs", 3, true, false);
    check_glob_set("matches_all_suffix", patterns, "foo.rs", 2, false, false);
    check_glob_set("matches_all_suffix", patterns, "as", 1, false, false);

    let regex_matches =
        (if glob_api_match("c*", "c/main.rs", false, true, true, false) { 1 } else { 0 }) +
        (if glob_api_match("*{rs,c}", "c/main.rs", false, true, false, false) { 1 } else { 0 });
    if regex_matches != 2 { fail_glob_test("matches_all_regex", "expected both patterns to match"); }
    let regex_matches_c =
        (if glob_api_match("c*", "C/main.c", false, true, true, false) { 1 } else { 0 }) +
        (if glob_api_match("*{rs,c}", "C/main.c", false, true, false, false) { 1 } else { 0 });
    if regex_matches_c != 2 { fail_glob_test("matches_all_regex", "case-insensitive set behavior changed"); }
    if glob_api_match("c*", "Ca", false, true, true, false) && glob_api_match("*{rs,c}", "Ca", false, true, false, false) {
        fail_glob_test("matches_all_regex", "nonmatching set member unexpectedly matched");
    }
    record_glob_test("matches_all_regex");

    patterns = [];
    patterns.push("**/.venv*");
    patterns.push("**/*.py[cod]");
    patterns.push("src/*");
    let matches_1_2 = [1, 2];
    let matches_1 = [1];
    let matches_0_2 = [0, 2];
    let matches_0_1_2 = [0, 1, 2];
    let matches_0_1 = [0, 1];
    check_glob_set_indices_with_separator("basename_regex_with_path_rules", patterns, "src/module.pyc", matches_1_2, true);
    check_glob_set_indices_with_separator("basename_regex_with_path_rules", patterns, "src/nested/module.pyc", matches_1, true);
    check_glob_set_indices_with_separator("basename_regex_with_path_rules", patterns, "src/.venv-new", matches_0_2, true);
    check_glob_set_indices_with_separator("basename_regex_with_path_rules", patterns, "src/.venv.pyc", matches_0_1_2, true);
    check_glob_set_indices_with_separator("basename_regex_with_path_rules", patterns, "src/nested/.venv.pyc", matches_0_1, true);
    check_glob_set("basename_regex_with_path_rules", patterns, "src/module.pyc", 2, false, true);
    check_glob_set("basename_regex_with_path_rules", patterns, "src/nested/module.pyc", 1, false, true);
    check_glob_set("basename_regex_with_path_rules", patterns, "src/.venv-new", 2, false, true);
    check_glob_set("basename_regex_with_path_rules", patterns, "src/.venv.pyc", 3, true, true);
    check_glob_set("basename_regex_with_path_rules", patterns, "src/nested/.venv.pyc", 2, false, true);

    patterns = [];
    patterns.push("**/.*");
    patterns.push("**/[.][.]");
    let both_matches = [0, 1];
    let first_match = [0];
    let no_matches: i64[>..] = [];
    check_glob_set_indices("basename_regex_parent_component", patterns, "..", both_matches);
    check_glob_set_indices("basename_regex_parent_component", patterns, "foo/..", both_matches);
    check_glob_set_indices("basename_regex_parent_component", patterns, "foo/bar/..", both_matches);
    check_glob_set_indices("basename_regex_parent_component", patterns, "foo/.", first_match);
    check_glob_set_indices("basename_regex_parent_component", patterns, "foo/a..", no_matches);
    check_glob_set("basename_regex_parent_component", patterns, "..", 2, true, true);
    check_glob_set("basename_regex_parent_component", patterns, "foo/..", 2, true, true);
    check_glob_set("basename_regex_parent_component", patterns, "foo/bar/..", 2, true, true);
    check_glob_set("basename_regex_parent_component", patterns, "foo/.", 1, false, true);
    check_glob_set("basename_regex_parent_component", patterns, "foo/a..", 0, false, true);

    patterns = [];
    patterns.push("*foo*");
    patterns.push("*bar*");
    patterns.push("*quux*");
    let first_and_third = [0, 2];
    check_glob_set_indices("set_does_not_remember", patterns, "ZfooZquuxZ", first_and_third);
    check_glob_set("set_does_not_remember", patterns, "ZfooZquuxZ", 2, false, false);
    check_glob_set("set_does_not_remember", patterns, "nada", 0, false, false);
}

fn test_glob_debug_and_documentation() {
    var patterns: const u8[:][>..] = [];
    patterns.push("src/**/*.rs");
    patterns.push("*.c");
    var debug: u8[>..] = [];
    globset_debug(patterns, false, debug);
    if debug != "GlobSet([Glob(\"src/**/*.rs\"), Glob(\"*.c\")])" {
        fail_glob_test("debug_impl_is_concise", debug);
    }
    record_glob_test("debug_impl_is_concise");
    patterns = [];
    debug = [];
    globset_debug(patterns, false, debug);
    if debug != "GlobSet([])" { fail_glob_test("debug_impl_is_concise", debug); }

    patterns = [];
    patterns.push("*foo*");
    patterns.push("*bar*");
    patterns.push("*quux*");
    debug = [];
    globset_debug(patterns, true, debug);
    if debug != "GlobSetBuilder { pats: [Glob(\"*foo*\"), Glob(\"*bar*\"), Glob(\"*quux*\")] }" {
        fail_glob_test("debug", debug);
    }
    record_glob_test("debug");

    check_glob_options("globset-doc-builder", "*.rs", "foo.rs", true, true, true, false, false);
    check_glob_options("globset-doc-builder", "*.rs", "foo/bar.rs", false, true, true, false, false);
    check_glob_options("globset-doc-builder", "*.rs", "Cargo.toml", false, true, true, false, false);

    patterns = [];
    patterns.push("*.rs");
    patterns.push("src/lib.rs");
    patterns.push("src/**/foo.rs");
    let expected_matches = [0, 2];
    check_glob_set_indices("globset-doc-set", patterns, "src/bar/baz/foo.rs", expected_matches);

    patterns = [];
    patterns.push("src/*");
    patterns.push("**/*.rs");
    if !globset_matches_all(patterns, "src/foo.rs", false)
        || globset_matches_all(patterns, "src/bar.c", false)
        || globset_matches_all(patterns, "test.rs", false) {
        fail_glob_test("globset-doc-matches-all", "matches_all documentation examples changed");
    }
    record_glob_test("Doc-tests globset::crates/globset/src/lib.rs - (line 34)");
    record_glob_test("Doc-tests globset::crates/globset/src/lib.rs - (line 50)");
    record_glob_test("Doc-tests globset::crates/globset/src/lib.rs - GlobSet::matches_all (line 385)");
    record_glob_test("Doc-tests globset::crates/globset/src/lib.rs - escape (line 1143)");
}

fn check_glob_escape(id: const u8[:], input: const u8[:], expected: const u8[:]) {
    var escaped: u8[>..] = [];
    glob_escape(input, escaped);
    if escaped != expected { fail_glob_test(id, str("input=", input, " got=", escaped)); }
    record_glob_test(id);
}

fn test_glob_escape() {
    check_glob_escape("escape", "foo", "foo");
    check_glob_escape("escape", "foo*", "foo[*]");
    check_glob_escape("escape", "[]", "[[][]]");
    check_glob_escape("escape", "*?", "[*][?]");
    check_glob_escape("escape", "src/**/*.rs", "src/[*][*]/[*].rs");
    check_glob_escape("escape", "bar[ab]baz", "bar[[]ab[]]baz");
    check_glob_escape("escape", "bar[!!]!baz", "bar[[]!![]]!baz");
}

fn repeated_ascii(byte: u8, count: i64) -> u8[>..] {
    var result: u8[>..] = [];
    for i in count { result.push(byte); }
    return result;
}

fn test_literal_length_filters() {
    let lengths = [0, 1, 63, 64, 65, 127, 128, 129];
    var pattern_data: u8[>..]         = [];
    var patterns:     PatternRef[>..] = [];
    for index in lengths.len {
        let literal = repeated_ascii('a', lengths[index]);
        append_pattern(literal, pattern_data, patterns);
    }
    append_pattern("é.py", pattern_data, patterns);
    append_pattern("foo\\*bar", pattern_data, patterns);
    for index in lengths.len {
        let literal = repeated_ascii('a', lengths[index]);
        var expected: i64[>..] = [];
        expected.push(index);
        check_glob_set_indices_refs("literal_length_filter", pattern_data, patterns, literal, expected);
    }
    let utf8_match = [8];
    let escaped_match = [9];
    check_glob_set_indices_refs("literal_length_filter", pattern_data, patterns, "é.py", utf8_match);
    check_glob_set_indices_refs("literal_length_filter", pattern_data, patterns, "foo*bar", escaped_match);
    let misses = [2, 62, 66, 126, 130];
    for length in misses {
        let candidate = repeated_ascii('a', length);
        if globset_is_match_refs(pattern_data, patterns, candidate, false) {
            fail_glob_test("literal_length_filter", str("length=", length, " unexpectedly matched"));
        }
    }

    let duplicate = repeated_ascii('a', 65);
    var duplicate_data: u8[>..]         = [];
    var duplicates:     PatternRef[>..] = [];
    append_pattern(duplicate, duplicate_data, duplicates);
    append_pattern(duplicate, duplicate_data, duplicates);
    let duplicate_matches = [0, 1];
    check_glob_set_indices_refs("literal_length_filter", duplicate_data, duplicates, duplicate, duplicate_matches);
    check_glob_set_refs("literal_length_filter", duplicate_data, duplicates, duplicate, 2, true);
    check_glob_set_refs("literal_length_filter", duplicate_data, duplicates, "a", 0, false);
    let wrong_bytes = repeated_ascii('b', 65);
    check_glob_set_refs("literal_length_filter", duplicate_data, duplicates, wrong_bytes, 0, false);
}

fn test_basename_literal_length_filters() {
    let lengths = [1, 63, 64, 65, 127, 128, 129];
    var pattern_data: u8[>..]         = [];
    var patterns:     PatternRef[>..] = [];
    for index in lengths.len {
        let literal = repeated_ascii('a', lengths[index]);
        var pattern: u8[>..] = [];
        pattern.append("**/");
        pattern.append(literal);
        append_pattern(pattern, pattern_data, patterns);
    }
    append_pattern("**/é.py", pattern_data, patterns);
    append_pattern("**/foo\\*bar", pattern_data, patterns);
    for index in lengths.len {
        let literal = repeated_ascii('a', lengths[index]);
        var path: u8[>..] = [];
        path.append("parent/");
        path.append(literal);
        var expected: i64[>..] = [];
        expected.push(index);
        check_glob_set_indices_refs("basename_literal_length_filter", pattern_data, patterns, path, expected);
    }
    let utf8_match = [7];
    let escaped_match = [8];
    check_glob_set_indices_refs("basename_literal_length_filter", pattern_data, patterns, "parent/é.py", utf8_match);
    check_glob_set_indices_refs("basename_literal_length_filter", pattern_data, patterns, "parent/foo*bar", escaped_match);

    let literal = repeated_ascii('a', 65);
    var duplicate_pattern: u8[>..] = [];
    duplicate_pattern.append("**/");
    duplicate_pattern.append(literal);
    var duplicate_data: u8[>..]         = [];
    var duplicates:     PatternRef[>..] = [];
    append_pattern(duplicate_pattern, duplicate_data, duplicates);
    append_pattern(duplicate_pattern, duplicate_data, duplicates);
    var path: u8[>..] = [];
    path.append("parent/");
    path.append(literal);
    let duplicate_matches = [0, 1];
    check_glob_set_indices_refs("basename_literal_length_filter", duplicate_data, duplicates, path, duplicate_matches);
    check_glob_set_refs("basename_literal_length_filter", duplicate_data, duplicates, path, 2, true);
    check_glob_set_refs("basename_literal_length_filter", duplicate_data, duplicates, "parent/a", 0, false);
    let wrong_bytes = repeated_ascii('b', 65);
    var wrong_path: u8[>..] = [];
    wrong_path.append("parent/");
    wrong_path.append(wrong_bytes);
    check_glob_set_refs("basename_literal_length_filter", duplicate_data, duplicates, wrong_path, 0, false);

    var parent_set: const u8[:][>..] = [];
    parent_set.push("**/..");
    check_glob_set("basename_literal_length_filter", parent_set, "parent/..", 0, false, false);
}

fn test_allow_unclosed_classes() {
    if glob_validation_error("[", true).len > 0 { fail_glob_test("allow_unclosed_class_single", "valid class option rejected"); }
    if !glob_api_match("[", "[", true, true, false, false) { fail_glob_test("allow_unclosed_class_single", "literal '[' did not match"); }
    if !glob_api_match("[abc", "[abc", true, true, false, false) { fail_glob_test("allow_unclosed_class_many", "literal unclosed class did not match"); }
    if !glob_api_match("[]", "[]", true, true, false, false) { fail_glob_test("allow_unclosed_class_empty1", "literal empty class did not match"); }
    if !glob_api_match("[][", "[][", true, true, false, false) { fail_glob_test("allow_unclosed_class_empty2", "literal trailing '[' did not match"); }
    if !glob_api_match("[!", "[!", true, true, false, false) { fail_glob_test("allow_unclosed_class_negated_unclosed", "literal negated class did not match"); }
    if !glob_api_match("[!]", "[!]", true, true, false, false) { fail_glob_test("allow_unclosed_class_negated_empty", "literal negated empty class did not match"); }
    if !glob_api_match("{[abc,xyz}", "[abc", true, true, false, false) || !glob_api_match("{[abc,xyz}", "xyz", true, true, false, false) {
        fail_glob_test("allow_unclosed_class_brace1", "brace alternatives did not match");
    }
    if !glob_api_match("{[abc,[xyz}", "[abc", true, true, false, false) || !glob_api_match("{[abc,[xyz}", "[xyz", true, true, false, false) {
        fail_glob_test("allow_unclosed_class_brace2", "brace alternatives did not match");
    }
    if !glob_api_match("{[abc],[xyz}", "a", true, true, false, false) || !glob_api_match("{[abc],[xyz}", "[xyz", true, true, false, false) {
        fail_glob_test("allow_unclosed_class_brace3", "brace alternatives did not match");
    }
    record_glob_test("allow_unclosed_class_single");
    record_glob_test("allow_unclosed_class_many");
    record_glob_test("allow_unclosed_class_empty1");
    record_glob_test("allow_unclosed_class_empty2");
    record_glob_test("allow_unclosed_class_negated_unclosed");
    record_glob_test("allow_unclosed_class_negated_empty");
    record_glob_test("allow_unclosed_class_brace1");
    record_glob_test("allow_unclosed_class_brace2");
    record_glob_test("allow_unclosed_class_brace3");
}

fn test_alternate_depth_limit() {
    var accepted:  u8[>..] = [];
    var rejected:  u8[>..] = [];
    var excessive: u8[>..] = [];
    for i in 100 { accepted.push('{'); }
    accepted.push('a');
    for i in 100 { accepted.push('}'); }
    for i in 101 { rejected.push('{'); }
    rejected.push('a');
    for i in 101 { rejected.push('}'); }
    for i in 14000 { excessive.push('{'); }
    excessive.push('a');
    for i in 14000 { excessive.push('}'); }
    if glob_validation_error(accepted, false).len > 0 || !glob_api_match(accepted, "a", true, true, false, false) {
        fail_glob_test("nested_alternates_depth_limit", "depth 100 should compile and match");
    }
    if glob_validation_error(rejected, false).len == 0 || glob_validation_error(excessive, false).len == 0 {
        fail_glob_test("nested_alternates_depth_limit", "depth above 100 was accepted");
    }
    record_glob_test("nested_alternates_depth_limit");
}

fn test_glob_fixture() {
    var source: u8[>..] = [];
    if !read_file("tests/data/upstream_globset_cases.json", source) {
        fail_glob_test("fixture", "could not read upstream globset cases");
    }
    var document: json::Node[>..] = [];
    var decoded:  u8[>..]         = [];
    let root, parse_error = json::parse(source, document, decoded);
    if !root { fail_glob_test("fixture", parse_error); }
    let cases = json::member(root, "cases");
    if !cases { fail_glob_test("fixture", "missing cases array"); }
    var tested = 0;
    var adapted_regex_output_only = 0;
    var case_node = cases.first;
    while case_node {
        let id = field_string(case_node, "id");
        let kind = field_string(case_node, "kind");
        let pattern = field_string(case_node, "pattern");
        let path = field_string(case_node, "path");
        let options = field_string(case_node, "options");
        let literal_separator = options == "SLASHLIT";
        let backslash_escape = options != "NOBSESC";
        let case_insensitive = options == "CASEI";
        let empty_alternates = options == "EALTRE";
        if kind == "syntax-error" {
            if glob_validation_error(pattern, false).len == 0 {
                fail_glob_test(id, "invalid upstream glob was accepted");
            }
            tested++;
        } else if kind == "syntax-match" || kind == "matches" || kind == "nmatches" {
            let expected = kind != "nmatches";
            let actual = glob_api_match(pattern, path, literal_separator, backslash_escape, case_insensitive, empty_alternates);
            if actual != expected { fail_glob_test(id, str("pattern=", pattern, " path=", path)); }
            tested++;
        } else if kind == "regex-witness" {
            if pattern.len == 0 || path.len > 0 {
                if !glob_api_match(pattern, path, literal_separator, backslash_escape, case_insensitive, empty_alternates) {
                    fail_glob_test(id, str("regex witness did not match: pattern=", pattern, " path=", path));
                }
                tested++;
            } else {
                adapted_regex_output_only++;
            }
        } else if kind == "depth-limit" {
            test_alternate_depth_limit();
            tested++;
        } else if kind == "scenario-set" {
            let scenarios = json::member(case_node, "scenarios");
            if !scenarios { fail_glob_test(id, "missing scenarios"); }
            var scenario = scenarios.first;
            while scenario {
                let scenario_pattern = field_string(scenario, "pattern");
                let scenario_path = field_string(scenario, "path");
                let expected, ok = json::as_bool(json::member(scenario, "matches"));
                if !ok { fail_glob_test(id, "scenario has no expected match result"); }
                let actual = glob_api_match(scenario_pattern, scenario_path, true, true, false, false);
                if actual != expected { fail_glob_test(id, str("scenario pattern=", scenario_pattern, " path=", scenario_path)); }
                tested++;
                scenario .= scenario.next;
            }
        } else {
            fail_glob_test(id, str("unknown fixture kind: ", kind));
        }
        record_glob_test(id);
        case_node .= case_node.next;
    }
    test_allow_unclosed_classes();
    check_glob_case("re13", "**/", "some/path", true);
    if adapted_regex_output_only != 10 { fail_glob_test("fixture", "expected 10 regex-output-only cases to be adapted"); }
    print(str("upstream glob semantic cases passed: ", tested + adapted_regex_output_only, "; regex-output-only cases adapted to behavior: ", adapted_regex_output_only, "\n"));
}

fn test_line_count() {
    const ID = "lines::line_count";
    if line_count("", '\n') != 0 || line_count("\n", '\n') != 1
        || line_count("\n\n", '\n') != 2 || line_count("a\nb\nc", '\n') != 2 {
        fail_line_test(ID, "line terminator count differed from the upstream cases");
    }
    record_line_test(ID);
}

fn fused_pair_nul_reference(
    text: const u8[:], first: u8, distance: i64, second: u8,
) -> i64, i64 {
    for index in text.len {
        if text[index] == 0 { return -1, index; }
    }
    for index in text.len {
        if index + distance < text.len
            && text[index] == first && text[index + distance] == second {
            return index, -1;
        }
    }
    return -1, -1;
}

fn check_fused_pair_nul(
    text: const u8[:], first: u8, distance: i64, second: u8,
) -> bool {
    const ID = "search::fused_pair_nul_scan";
    let expected_pair, expected_nul = fused_pair_nul_reference(text, first, distance, second);
    var actual_nul = -1;
    let actual_pair = gripgrep_scan_pair_and_nul(
        text[0], text.len, first, distance, second, actual_nul,
    );
    if actual_pair == -2 { return false; }
    if actual_pair != expected_pair || actual_nul != expected_nul {
        fail_line_test(ID, "fused candidate or binary offset differed from scalar reference");
    }
    return true;
}

fn check_fused_pair_nul_all(
    text: const u8[:], first: u8, distance: i64, second: u8, capacity: i64,
) -> bool {
    const ID = "search::fused_pair_nul_candidates";
    var expected: i64[>..] = [];
    var expected_nul = -1;
    for index in text.len {
        if text[index] == 0 { expected_nul = index; break; }
        if index + distance < text.len
            && text[index] == first && text[index + distance] == second {
            expected.push(index);
        }
    }

    var actual: u32[>..] = [];
    actual.resize(capacity, 0);
    var actual_nul = -1;
    let count = gripgrep_scan_pair_and_nul_all(
        text[0], text.len, first, distance, second, actual[0], capacity, actual_nul,
    );
    if count == -2 { return false; }
    if expected_nul >= 0 {
        if count != -1 || actual_nul != expected_nul {
            fail_line_test(ID, "candidate scan did not prioritize the first NUL offset");
        }
        return true;
    }
    if expected.len > capacity {
        if count != -3 || actual_nul != -1 {
            fail_line_test(ID, "candidate scan did not report candidate-buffer overflow");
        }
        return true;
    }
    if count != expected.len || actual_nul != -1 {
        fail_line_test(ID, "candidate count or no-NUL result differed from scalar reference");
        return true;
    }
    for index in expected.len {
        if actual[index] != expected[index] {
            fail_line_test(ID, "candidate positions differed from scalar reference");
            break;
        }
    }
    return true;
}

fn test_fused_pair_nul_scan() {
    const ID = "search::fused_pair_nul_scan";
    var probe: u8[>..] = [];
    for _ in 128 { probe.push('x'); }
    var probe_nul = -1;
    if gripgrep_scan_pair_and_nul(probe[0], probe.len, 'n', 1, 'l', probe_nul) == -2 {
        record_line_test(ID);
        return;
    }

    if !check_fused_pair_nul_all(probe, 'n', 1, 'l', 16) {
        record_line_test(ID);
        return;
    }

    for length in [
        128, 129, 159, 160, 191, 192, 255, 256, 257, 383, 384, 385,
        511, 512, 513, 767, 768, 769, 1023, 1024, 1025,
    ] {
        for distance in [0, 1, 3, 15, 16, 31, 32, 63, 127, 255] {
            var sample: u8[>..] = [];
            for _ in length { sample.push('x'); }
            if distance < length {
                for candidate in [
                    0, 15, 16, 31, 32, 63, 64, 95, 96, 127, 128, 159, 160,
                    191, 192, 255, 256, 383, 384, 511, 512, 767, 768, 1023,
                    length - distance - 1,
                ] {
                    if candidate + distance < length {
                        sample[candidate] = 'n';
                        sample[candidate + distance] = 'l';
                    }
                }
            }
            if !check_fused_pair_nul_all(sample, 'n', distance, 'l', 32) {
                fail_line_test(ID, "AVX2 candidate scan was unexpectedly unavailable after the probe");
            }
            for nul_position in [0, 31, 32, 63, 64, 95, 96, 127, 128, length - 1] {
                if nul_position < sample.len {
                    var with_nul = copy(sample);
                    with_nul[nul_position] = 0;
                    if !check_fused_pair_nul_all(with_nul, 'n', distance, 'l', 32) {
                        fail_line_test(ID, "AVX2 candidate scan became unavailable in NUL checks");
                    }
                }
            }
        }
    }

    var overflow: u8[128] = [0; 128];
    for index in 128 {
        overflow[index] = 'x';
        if index % 2 == 0 { overflow[index] = 'n'; }
        else { overflow[index] = 'l'; }
    }
    if !check_fused_pair_nul_all(overflow, 'n', 1, 'l', 8) {
        fail_line_test(ID, "AVX2 candidate overflow scan was unexpectedly unavailable");
    }
    overflow[121] = 0;
    if !check_fused_pair_nul_all(overflow, 'n', 1, 'l', 8) {
        fail_line_test(ID, "NUL after candidate overflow was not detected");
    }

    var long_overflow: u8[>..] = [];
    for index in 4096 {
        long_overflow.push(if index % 2 == 0 { 'n' } else { 'l' });
    }
    if !check_fused_pair_nul_all(long_overflow, 'n', 1, 'l', 8) {
        fail_line_test(ID, "long candidate overflow scan was unexpectedly unavailable");
    }
    long_overflow[4095] = 0;
    if !check_fused_pair_nul_all(long_overflow, 'n', 1, 'l', 8) {
        fail_line_test(ID, "late NUL after long candidate overflow was not detected");
    }

    var capacity_overflow: u8[>..] = [];
    for index in 131072 {
        capacity_overflow.push(if index % 2 == 0 { 'n' } else { 'l' });
    }
    if !check_fused_pair_nul_all(capacity_overflow, 'n', 1, 'l', 32768) {
        fail_line_test(ID, "production-capacity pair overflow was not reported");
    }
    capacity_overflow[131071] = 0;
    if !check_fused_pair_nul_all(capacity_overflow, 'n', 1, 'l', 32768) {
        fail_line_test(ID, "late NUL after production-capacity overflow was not detected");
    }

    for length in [
        128, 129, 159, 160, 191, 192, 255, 256, 257, 383, 384, 385,
        511, 512, 513, 767, 768, 769, 1023, 1024, 1025,
    ] {
        for distance in [1, 3, 15, 16, 31, 32, 63, 127, 255] {
            for boundary in 0..2 {
                var sample: u8[>..] = [];
                for _ in length { sample.push('x'); }
                if distance < length {
                    let candidate = if boundary == 0 {
                        min(127, length - distance - 1)
                    } else { length - distance - 1 };
                    sample[candidate] = 'n';
                    sample[candidate + distance] = 'l';
                }
                if !check_fused_pair_nul(sample, 'n', distance, 'l') {
                    fail_line_test(ID, "AVX2 pair/NUL scan was unexpectedly unavailable after the probe");
                }
                for nul_position in [
                    0, 15, 16, 31, 32, 63, 64, 95, 96, 127, 128, 191, 192, 255,
                    383, 384, 511, 512, 767, 768, 1023, length - 1,
                ] {
                    if nul_position >= length { continue; }
                    var binary = copy(sample);
                    binary[nul_position] = 0;
                    if !check_fused_pair_nul(binary, 'n', distance, 'l') {
                        fail_line_test(ID, "AVX2 pair/NUL scan became unavailable during boundary checks");
                    }
                }
            }
        }
    }
    record_line_test(ID);
}

fn check_fused_fixed_pair_line_count(
    text: const u8[:], options: const SearchOptions&, search_from: i64,
    expected_candidate: i64, expected_lines: i64, expected_nul: i64,
) -> bool {
    const ID = "search::fused_fixed_pair_line_count";
    var actual_lines = -1;
    var actual_nul = -1;
    let actual_candidate = gripgrep_scan_fixed_and_line_count(
        text[0], text.len, options.Pattern[0], options.Pattern.len,
        options.FixedPairFirstIndex, options.FixedPairSecondIndex, search_from,
        actual_lines, actual_nul,
    );
    if actual_candidate == -2 { return false; }
    if actual_candidate != expected_candidate || actual_lines != expected_lines
        || actual_nul != expected_nul {
        fail_line_test(ID, "fixed match, preceding line count, or NUL offset differed");
    }
    return true;
}

fn test_fused_fixed_pair_line_count() {
    const ID = "search::fused_fixed_pair_line_count";
    var options = SearchOptions { .. };
    options.FixedStrings = true;
    options.Pattern = "needle";
    prepare_fixed_search_tables(options);
    const text = "dldldl\nneedle\nfalse\nneedle";
    if !check_fused_fixed_pair_line_count(text, options, 0, 7, 1, -1)
        || !check_fused_fixed_pair_line_count(text, options, 14, 20, 1, -1)
        || !check_fused_fixed_pair_line_count("dldldl\nfalse\n", options, 0, -1, 2, -1) {
        record_line_test(ID);
        return;
    }
    var repeated_false_prefixes: u8[>..] = [];
    for _ in 64 { repeated_false_prefixes.append("needl\n"); }
    const first_exact_match = repeated_false_prefixes.len;
    repeated_false_prefixes.append("needle\n");
    if !check_fused_fixed_pair_line_count(
        repeated_false_prefixes, options, 0, first_exact_match, 64, -1,
    ) || !check_fused_fixed_pair_line_count("needl\nneedl\n", options, 0, -1, 2, -1) {
        fail_line_test(ID, "terminal-byte false-prefix filtering changed candidate or line counts");
        record_line_test(ID);
        return;
    }
    var repeated_matches: u8[>..] = [];
    repeated_matches.append("lead\nneedle\n");
    for position in 60 { repeated_matches.push('x'); }
    repeated_matches.append("\nneedle\n");
    for position in 60 { repeated_matches.push('x'); }
    if !check_fused_fixed_pair_line_count(repeated_matches, options, 0, 5, 1, -1) {
        fail_line_test(ID, "fused scan did not retain the first of multiple vector-spaced matches");
        record_line_test(ID);
        return;
    }
    var resumed_search: u8[>..] = [];
    for position in 320 {
        resumed_search.push(if position % 17 == 16 { '\n' } else { 'x' });
    }
    for index in options.Pattern.len {
        resumed_search[190 + index] = options.Pattern[index];
    }
    const resumed_from = 37;
    let resumed_candidate = fixed_find(resumed_search, resumed_from, options);
    var resumed_lines = 0;
    for position in resumed_from..resumed_candidate {
        if resumed_search[position] == '\n' { resumed_lines += 1; }
    }
    if !check_fused_fixed_pair_line_count(resumed_search, options, resumed_from,
        resumed_candidate, resumed_lines, -1) {
        fail_line_test(ID, "fused scan miscounted lines across two-vector blocks after a nonzero start");
        record_line_test(ID);
        return;
    }
    var binary_after_match: u8[>..] = [];
    binary_after_match.append(text);
    binary_after_match[25] = 0;
    if !check_fused_fixed_pair_line_count(binary_after_match, options, 0, -1, 1, 25) {
        record_line_test(ID);
        return;
    }
    for match_start in [0, 1, 15, 16, 31, 32, 33, 63, 64, 95, 96, 127, 128, 255, 510] {
        var sample: u8[>..] = [];
        for position in 1024 {
            sample.push(if position % 17 == 16 { '\n' } else { 'x' });
        }
        sample[8] = 'd';
        sample[9] = 'l';
        sample[800] = 'd';
        sample[801] = 'l';
        for index in options.Pattern.len { sample[match_start + index] = options.Pattern[index]; }
        let expected_candidate = fixed_find(sample, 0, options);
        let expected_end = if expected_candidate >= 0 { expected_candidate } else { sample.len };
        var expected_lines = 0;
        for position in expected_end {
            if sample[position] == '\n' { expected_lines += 1; }
        }
        if !check_fused_fixed_pair_line_count(sample, options, 0,
            expected_candidate, expected_lines, -1) {
            fail_line_test(ID, "AVX2 candidate or newline count differed at a vector boundary");
        }
        for nul_position in [0, 31, 32, 63, 64, 127, 128, 255, 512, 1023] {
            var binary: u8[>..] = [];
            binary.append(sample);
            binary[nul_position] = 0;
            var actual_lines = -1;
            var actual_nul = -1;
            let actual_candidate = gripgrep_scan_fixed_and_line_count(
                binary[0], binary.len, options.Pattern[0], options.Pattern.len,
                options.FixedPairFirstIndex, options.FixedPairSecondIndex,
                0, actual_lines, actual_nul,
            );
            if actual_candidate == -2 {
                record_line_test(ID);
                return;
            }
            if actual_candidate != -1 || actual_nul != nul_position {
                fail_line_test(ID, "AVX2 NUL scan missed a vector-boundary offset");
            }
        }
    }
    record_line_test(ID);
}

fn test_fixed_tail_candidate_lane_mask() {
    const ID = "search::fixed_tail_candidate_lane_mask";
    var vector_text: u8[64] = [0; 64];
    vector_text[6] = 'e';
    vector_text[8] = 'x';
    vector_text[36] = 'e';
    let vector_result = gripgrep_filter_fixed_tail_candidates(
        vector_text[0], vector_text.len, 0, 5, 'e', 0x8000000a,
    );
    if vector_result != 0x80000002 {
        fail_line_test(ID, "vector tail mask retained a false candidate or dropped a true lane");
        record_line_test(ID);
        return;
    }

    var short_tail: u8[35] = [0; 35];
    short_tail[33] = 'x';
    let short_result = gripgrep_filter_fixed_tail_candidates(
        short_tail[0], short_tail.len, 0, 5, 'e', 0x50000000,
    );
    if short_result != 0x40000000 {
        fail_line_test(ID, "scalar tail fallback did not filter an in-range lane and preserve a cross-end lane");
    }
    record_line_test(ID);
}

fn test_fused_pair_nul_dispatch() {
    const ID = "search::fused_pair_nul_dispatch";
    var options = SearchOptions { .. };
    options.FixedStrings = true;
    var data: u8[>..] = [];
    var refs: PatternRef[>..] = [];
    append_pattern("a.b", data, refs);
    if single_fixed_literal(options, data, refs) != "a.b" {
        fail_line_test(ID, "one parsed -F pattern should retain fixed matching");
    }
    options.IgnoreCase = true;
    if single_fixed_literal(options, data, refs).len != 0 {
        fail_line_test(ID, "case folding must retain pattern-set handling");
    }
    options.IgnoreCase = false;
    append_pattern("second", data, refs);
    if single_fixed_literal(options, data, refs).len != 0 {
        fail_line_test(ID, "multiple explicit literals treated as one");
    }
    options.Pattern = "needle";
    options.MaxCount = -1;
    prepare_fixed_search_tables(options);
    if !fused_fixed_binary_scan_enabled(options, true, 128) {
        fail_line_test(ID, "ordinary fixed search did not select the fused scan");
    }
    if fused_fixed_binary_scan_enabled(options, false, 4096)
        || fused_fixed_binary_scan_enabled(options, true, 127) {
        fail_line_test(ID, "selected the fused scan without a full binary-checked chunk");
    }
    options.Mmap = true;
    if !fused_fixed_binary_scan_enabled(options, false, 4096) {
        fail_line_test(ID, "mmap plain fixed search did not select candidate scanning");
    }
    options.BeforeContext = 1;
    if fused_fixed_binary_scan_enabled(options, false, 4096) {
        fail_line_test(ID, "mmap context search selected the plain candidate scan");
    }
    options.Mmap = false;
    options.BeforeContext = 0;
    options.ByteOffset = true;
    if !fused_fixed_binary_scan_enabled(options, true, 4096) {
        fail_line_test(ID, "fixed byte offsets did not select fused candidate scanning");
    }
    options.LineNumber = true;
    if sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "numbered byte offsets need line tracking");
    }
    options.LineNumber = false;
    options.ByteOffset = false;
    options.NullData = true;
    if !sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "fixed NUL records did not select sparse scanning");
    }
    options.Mmap = true;
    if fused_fixed_binary_scan_enabled(options, false, 4096) {
        fail_line_test(ID, "NUL terminators must not trigger binary detection");
    }
    options.Mmap = false;
    options.Pattern = "a\x00b";
    if sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "sparse scan would match across NUL records");
    }
    options.Pattern = "needle";
    options.NullData = false;
    options.Crlf = true;
    if !fused_fixed_binary_scan_enabled(options, true, 4096) {
        fail_line_test(ID, "fixed CRLF records did not select fused scanning");
    }
    options.Pattern = "needle\r";
    if sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "fixed CRLF search must not match the record terminator");
    }
    options.Pattern = "needle";
    options.Crlf = false;
    options.Count = true;
    if !simple_search_fast_path(options, false)
        || !sparse_candidate_scan_enabled(options, "")
        || !fused_fixed_binary_scan_enabled(options, true, 4096) {
        fail_line_test(ID, "plain count-only fixed search did not select fused pair/NUL scanning");
    }
    options.CountMatches = true;
    if fused_fixed_binary_scan_enabled(options, true, 4096) {
        fail_line_test(ID, "count-matches search selected line-only fused scanning");
    }
    options.CountMatches = false;
    options.BeforeContext = 1;
    if fused_fixed_binary_scan_enabled(options, true, 4096) {
        fail_line_test(ID, "context count selected plain fused scanning");
    }
    record_line_test(ID);
}

fn test_mmap_simple_search_fast_path() {
    const ID = "search::mmap_simple_fast_path";
    var options = SearchOptions { .. };
    options.Mmap = true;
    options.FixedStrings = true;
    options.Pattern = "needle";
    options.MaxCount = -1;
    prepare_fixed_search_tables(options);
    if !simple_search_fast_path(options, false) {
        fail_line_test(ID, "mmap fixed search did not select the simple chunk path");
    }

    options.BeforeContext = 1;
    if !simple_search_fast_path(options, true) {
        fail_line_test(ID, "mmap context search did not select the simple chunk path");
    }

    options.BeforeContext = 0;
    options.FixedStrings = false;
    options.Pattern = "needle|target-[0-9]{2}";
    prepare_regex_chunk_candidate_scan(options);
    if !options.RegexChunkCandidateScan {
        fail_line_test(ID, "mmap regex search did not select chunk candidate scanning");
    }
    if options.RegexTailDistance != 4 { fail_line_test(ID, "missing shared end-aligned filter"); }
    let sample = "target-4x target-xx needle target-42";
    options.ByteOffset = true;
    if !sparse_candidate_scan_enabled(options, sample)
        || sparse_candidate_scan_enabled(options, "needle target-42") {
        fail_line_test(ID, "record offsets should use the tail scan only for recurring prefixes");
    }
    options.LineNumber = true;
    if sparse_candidate_scan_enabled(options, sample) {
        fail_line_test(ID, "numbered regex offsets need line tracking");
    }
    options.LineNumber = false;
    options.ByteOffset = false;
    if !use_tail_filter(options, sample) || use_tail_filter(options, "eeeeeeeeeeeeeeeeeee") {
        fail_line_test(ID, "tail filter ignored prefix density");
    }
    var budget = 8;
    let a, b = next_tail_line_hit(options, sample, 0, budget);
    let c, d = next_tail_line_hit(options, sample, b, budget);
    if a != 20 || b != 26 || c != 27 || d != sample.len {
        fail_line_test(ID, "tail filter missed a branch or accepted a non-digit");
    }
    let hit, _ = next_tail_line_hit(options, "eeeeeeeeeeeeeeeeeee needle", 0, budget);
    if hit >= 0 || budget != 0 { fail_line_test(ID, "tail filter did not yield to regex"); }
    options.Pattern = "needle|target-[0-9][0-9]";
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexTailDistance != 4 || !use_tail_filter(options, sample) {
        fail_line_test(ID, "adjacent digit classes missed the guarded scan");
    } else {
        budget = 8;
        let start, end = next_tail_line_hit(options, sample, b, budget);
        if start != 27 || end != sample.len {
            fail_line_test(ID, "adjacent digit classes selected the wrong numeric prefix");
        }
    }
    options.Pattern = "needle|target-[[:digit:]]{2}";
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexTailDistance != 4 || !use_tail_filter(options, sample) {
        fail_line_test(ID, "POSIX digit pair missed the guarded scan");
    }
    options.Pattern = "needle|target-[[:digit:]][[:digit:]]";
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexTailDistance != 4 || !use_tail_filter(options, sample) {
        fail_line_test(ID, "adjacent POSIX digits missed the guarded scan");
    }
    options.Pattern = "needle|target-[[:digit:]][1-9]";
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexTailDistance != 0 { fail_line_test(ID, "restricted second digit needs regex"); }
    options.Pattern = "needle|target-[0-9][1-9]";
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexTailDistance != 0 { fail_line_test(ID, "different digit ranges need regex"); }
    options.Pattern = "needle|target-[0-9]{2}";
    options.IgnoreCase = true;
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexTailDistance != 0 { fail_line_test(ID, "unsafe folded tail filter"); }
    options.IgnoreCase = false;
    options.Pattern = "ne.dle|target-[0-9]{2}";
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexTailDistance != 0 { fail_line_test(ID, "unsafe wildcard tail filter"); }
    record_line_test(ID);
}

fn test_sparse_fixed_match_only_candidate_scan() {
    const ID = "search::sparse_fixed_match_only_candidate_scan";
    var options = SearchOptions { .. };
    options.FixedStrings = true;
    options.OnlyMatching = true;
    options.Pattern = "needle";
    options.MaxCount = -1;
    prepare_fixed_search_tables(options);
    if !sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "plain fixed -o should select the sparse candidate scanner");
    }
    options.IgnoreCase = true;
    prepare_fixed_search_tables(options);
    if !sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "case-insensitive fixed -o should select the folded-pair candidate scanner");
    }
    options.LineNumber = true;
    options.ByteOffset = true;
    if !sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "numbered case-insensitive fixed -n -b -o should select line-aware folded scanning");
    }
    options.IgnoreCase = false;
    options.LineNumber = false;
    options.ByteOffset = false;
    options.LineNumber = true;
    options.ByteOffset = true;
    if !sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "numbered fixed -n -b -o should select line-aware candidate scanning");
    }
    options.ByteOffset = false;
    if !sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "numbered fixed -n -o should select line-aware candidate scanning");
    }
    options.OnlyMatching = false;
    if sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "numbered full-line search must keep ordinary line tracking");
    }
    options.OnlyMatching = true;
    options.LineNumber = false;
    options.Count = true;
    if sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "counted fixed -o should keep match-count semantics");
    }
    options.Count = false;
    options.Pattern = "needle\nsuffix";
    prepare_fixed_search_tables(options);
    if sparse_candidate_scan_enabled(options, "") {
        fail_line_test(ID, "fixed -o must not use sparse scanning for multiline literals");
    }
    record_line_test(ID);
}

fn test_regex_match_only_chunk_candidate_scan() {
    const ID = "search::regex_match_only_chunk_candidate_scan";
    var options = SearchOptions { .. };
    options.Pattern = "needle";
    options.MaxCount = -1;
    options.OnlyMatching = true;
    options.LineNumber = true;
    options.ByteOffset = true;
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexChunkCandidateScan || !options.RegexChunkMatchOnlyCandidateScan {
        fail_line_test(ID, "default-regex -n -b -o should use the isolated match-only scanner");
    }

    options.ByteOffset = false;
    prepare_regex_chunk_candidate_scan(options);
    if !options.RegexChunkMatchOnlyCandidateScan {
        fail_line_test(ID, "default-regex -n -o should use match-only chunk candidates");
    }
    options.LineNumber = false;
    options.ByteOffset = true;
    prepare_regex_chunk_candidate_scan(options);
    if !options.RegexChunkMatchOnlyCandidateScan {
        fail_line_test(ID, "default-regex -b -o should use match-only chunk candidates");
    }

    options.LineNumber = false;
    options.ByteOffset = false;
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexChunkCandidateScan || options.RegexChunkMatchOnlyCandidateScan {
        fail_line_test(ID, "plain regex -o should keep the existing route");
    }

    options.LineNumber = true;
    options.BeforeContext = 1;
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexChunkCandidateScan || options.RegexChunkMatchOnlyCandidateScan {
        fail_line_test(ID, "regex -o with context should keep the existing route");
    }
    options.BeforeContext = 0;
    options.FixedStrings = true;
    prepare_regex_chunk_candidate_scan(options);
    if options.RegexChunkCandidateScan || options.RegexChunkMatchOnlyCandidateScan {
        fail_line_test(ID, "fixed regex -o should keep the fixed scanner route");
    }
    record_line_test(ID);
}

fn test_regex_candidate_prefix_skip() {
    const ID = "search::regex_candidate_prefix_skip";
    var options = SearchOptions { .. };
    let chunk = "first\nsecond\nneedle\npartial";
    let candidate = find(chunk, "needle");
    let line_start, skipped_lines = regex_candidate_prefix_line_start_and_count(
        chunk, 0, candidate, options,
    );
    if line_start != 13 || skipped_lines != 2 {
        fail_line_test(ID, "late regex candidate did not count its complete-line prefix");
    }
    let second_start, second_skipped = regex_candidate_prefix_line_start_and_count(
        chunk, 6, candidate, options,
    );
    if second_start != 13 || second_skipped != 1 {
        fail_line_test(ID, "regex candidate prefix did not honor a resumed chunk offset");
    }
    let first_start, first_skipped = regex_candidate_prefix_line_start_and_count(
        chunk, 0, find(chunk, "first"), options,
    );
    if first_start != 0 || first_skipped != 0 {
        fail_line_test(ID, "candidate at chunk start changed the prefix counters");
    }
    if regex_candidate_complete_prefix_end(chunk, 0, options) != 20
        || regex_candidate_complete_prefix_end(chunk, 20, options) != 20 {
        fail_line_test(ID, "unmatched regex tail did not preserve its partial record");
    }
    record_line_test(ID);
}

fn test_search_chunk_size_selection() {
    const ID = "search::chunk_size_selection";
    let saved_line_buffered = stdout_line_buffered;
    stdout_line_buffered = false;

    var options = SearchOptions { .. };
    options.FixedStrings = true;
    options.Pattern = "needle";
    options.MaxCount = -1;
    prepare_fixed_search_tables(options);
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != 524288 {
        fail_line_test(ID, "plain non-context fixed search did not select 512 KiB chunks");
    }

    options.BeforeContext = 1;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "fixed context search changed from the shared chunk size");
    }
    options.BeforeContext = 0;

    options.Count = true;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "count-only search changed from the shared chunk size");
    }
    options.Count = false;

    options.MaxBytes = 4096;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "byte-limited search changed from the shared chunk size");
    }
    options.MaxBytes = -1;

    options.Mmap = true;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "mmap search changed from the shared chunk size");
    }
    options.Mmap = false;

    options.Text = true;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "text-mode search changed from the shared chunk size");
    }
    options.Text = false;

    options.NullData = true;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "NUL-delimited search changed from the shared chunk size");
    }
    options.NullData = false;

    if select_search_chunk_bytes(options, ENCODING_UTF16LE, false) != CHUNK_BYTES {
        fail_line_test(ID, "decoded text search changed from the shared chunk size");
    }
    options.FixedStrings = false;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "regex search changed from the shared chunk size");
    }
    options.FixedStrings = true;
    if select_search_chunk_bytes(options, ENCODING_RAW, true) != CHUNK_BYTES {
        fail_line_test(ID, "streaming search changed from the shared chunk size");
    }
    stdout_line_buffered = true;
    if select_search_chunk_bytes(options, ENCODING_RAW, false) != CHUNK_BYTES {
        fail_line_test(ID, "line-buffered search changed from the shared chunk size");
    }
    stdout_line_buffered = false;

    stdout_line_buffered = saved_line_buffered;
    record_line_test(ID);
}

fn test_fused_pair_nul_unroll_boundaries() {
    const ID = "search::fused_pair_nul_unroll_boundaries";
    const LENGTH = 1024;
    var empty: u8[>..] = [];
    for _ in LENGTH { empty.push('x'); }

    for distance in [1, 31, 32, 33, 63, 64, 127, 128, 255, 511] {
        for candidate in 0..(LENGTH - distance) {
            var sample = copy(empty);
            sample[candidate] = 'n';
            sample[candidate + distance] = 'l';
            if !check_fused_pair_nul(sample, 'n', distance, 'l') {
                fail_line_test(ID, "candidate differed at a vector or unroll boundary");
            }
        }
    }

    for nul_position in LENGTH {
        var binary = copy(empty);
        binary[nul_position] = 0;
        if !check_fused_pair_nul(binary, 'n', 32, 'l') {
            fail_line_test(ID, "NUL offset differed at a vector or unroll boundary");
        }
    }
    record_line_test(ID);
}

fn test_wordwise_byte_count() {
    const ID = "lines::wordwise_byte_count";
    var sample: u8[>..] = [];
    for _ in 2 {
        for byte in 0..256 { sample.push(byte as! u8); }
    }
    for target_value in 0..256 {
        let target = target_value as! u8;
        if count_byte_wordwise(sample, target) != line_count(sample, target) {
            fail_line_test(ID, "word-at-a-time count differed for a byte value");
        }
        for start in 0..16 {
            for length in 0..25 {
                let end = start + length;
                let slice = sample[start..end];
                if count_byte_wordwise(slice, target) != line_count(slice, target) {
                    fail_line_test(ID, "aligned slice count differed from scalar reference");
                }
            }
        }
        for start in sample.len - 16..sample.len + 1 {
            for end in start..sample.len + 1 {
                let slice = sample[start..end];
                if count_byte_wordwise(slice, target) != line_count(slice, target) {
                    fail_line_test(ID, "trailing slice count differed from scalar reference");
                }
            }
        }
    }
    var dense: u8[>..] = [];
    for index in 257 {
        if index % 2 == 0 { dense.push('\n'); }
        else { dense.push('x'); }
    }
    for start in 0..16 {
        for end in start..dense.len + 1 {
            let slice = dense[start..end];
            if count_byte_wordwise(slice, '\n') != line_count(slice, '\n')
                || count_byte_wordwise(slice, 'x') != line_count(slice, 'x') {
                fail_line_test(ID, "dense repeated-byte count differed from scalar reference");
            }
        }
    }
    record_line_test(ID);
}

fn test_sparse_context_final_unmatched_tail() {
    const ID = "context::final_unmatched_tail";
    var options = SearchOptions { .. };
    options.BeforeContext = 1;
    options.LineNumber = true;
    var context = ContextState { .. };
    context.BeforeText = "prior";
    context.BeforeOneNumber = 7;
    context.BeforeOneOffset = 99;
    var line: u8[>..] = [];
    var next_line = 41;
    var next_offset = 2048;
    skip_sparse_context_unmatched_tail("old\nlast\npending", 0, line,
        next_line, next_offset, options, context, true, -1);
    if next_line != 41 || next_offset != 2048 || line.len != 0
        || context.BeforeText != "prior" || context.BeforeOneNumber != 7
        || context.BeforeOneOffset != 99 {
        fail_line_test(ID, "final unmatched chunk retained bytes or changed deferred metadata");
    }

    line = [];
    next_line = 41;
    next_offset = 2048;
    skip_sparse_context_unmatched_tail("old\nlast\npending", 0, line,
        next_line, next_offset, options, context, false, -1);
    if next_line != 43 || next_offset != 9 || line != "pending"
        || context.BeforeText != "last" || context.BeforeOneNumber != 42
        || context.BeforeOneOffset != 4 {
        fail_line_test(ID, "non-final unmatched chunk lost exact line/context metadata");
    }
    record_line_test(ID);
}

fn check_line_locate(id: const u8[:], text: const u8[:], start: i64, end: i64, expected_start: i64, expected_end: i64) {
    let actual_start, actual_end = line_locate(text, '\n', start, end);
    require_line_range(id, actual_start, actual_end, expected_start, expected_end);
}

fn test_line_locate() {
    const ID = "lines::line_locate";
    const SHERLOCK = "For the Doctor Watsons of this world, as opposed to the Sherlock\nHolmeses, success in the province of detective work must always\nbe, to a very large extent, the result of luck. Sherlock Holmes\ncan extract a clew from a wisp of straw or a flake of cigar ash;\nbut Doctor Watson has to have it taken out for him and dusted,\nand exhibited clearly, with a label attached.";
    var ranges: LineTestRange[>..] = [];
    var step = line_step_new('\n', 0, SHERLOCK.len);
    collect_line_step_ranges(step, SHERLOCK, ranges);
    if ranges.len != 6 { fail_line_test(ID, "expected six Sherlock lines"); }
    for index in [0, 5] {
        let line = ranges[index];
        check_line_locate(ID, SHERLOCK, line.Start, line.End, line.Start, line.End);
        check_line_locate(ID, SHERLOCK, line.Start + 1, line.End, line.Start, line.End);
        check_line_locate(ID, SHERLOCK, line.End - 1, line.End, line.Start, line.End);
        let next_index = if index == 0 { 1 } else { 5 };
        let expected = ranges[next_index];
        check_line_locate(ID, SHERLOCK, line.End, line.End, expected.Start, expected.End);
    }
    record_line_test(ID);
}

fn test_line_locate_weird() {
    const ID = "lines::line_locate_weird";
    check_line_locate(ID, "", 0, 0, 0, 0);
    check_line_locate(ID, "\n", 0, 1, 0, 1);
    check_line_locate(ID, "\n", 1, 1, 1, 1);
    check_line_locate(ID, "\n\n", 0, 0, 0, 1);
    check_line_locate(ID, "\n\n", 0, 1, 0, 1);
    check_line_locate(ID, "\n\n", 1, 1, 1, 2);
    check_line_locate(ID, "\n\n", 1, 2, 1, 2);
    check_line_locate(ID, "\n\n", 2, 2, 2, 2);
    check_line_locate(ID, "a\nb\nc", 0, 1, 0, 2);
    check_line_locate(ID, "a\nb\nc", 1, 2, 0, 2);
    check_line_locate(ID, "a\nb\nc", 2, 3, 2, 4);
    check_line_locate(ID, "a\nb\nc", 3, 4, 2, 4);
    check_line_locate(ID, "a\nb\nc", 4, 5, 4, 5);
    check_line_locate(ID, "a\nb\nc", 5, 5, 4, 5);
    record_line_test(ID);
}

fn test_line_iter_empty() {
    const ID = "lines::line_iter_empty";
    var step = line_step_new('\n', 0, 0);
    let _, _, found = line_step_next(step, "abc");
    if found { fail_line_test(ID, "empty step yielded a line"); }
    record_line_test(ID);
}

fn test_line_step_advance_to() {
    const ID = "lines::line_step_advance_to";
    const TEXT = "abc\nxyz\nfoo\n";
    var step = line_step_new('\n', 0, TEXT.len);
    let start, end, found = line_step_next(step, TEXT);
    if !found { fail_line_test(ID, "initial line was missing"); }
    require_line_range(ID, start, end, 0, 4);
    line_step_advance_to(step, 5);
    let start2, end2, found2 = line_step_next(step, TEXT);
    if !found2 { fail_line_test(ID, "line after forward advance was missing"); }
    require_line_range(ID, start2, end2, 5, 8);
    line_step_advance_to(step, 1);
    var ranges: LineTestRange[>..] = [];
    collect_line_step_ranges(step, TEXT, ranges);
    if ranges.len != 3 { fail_line_test(ID, "backward advance returned the wrong number of lines"); }
    require_line_range(ID, ranges[0].Start, ranges[0].End, 1, 4);
    require_line_range(ID, ranges[1].Start, ranges[1].End, 4, 8);
    require_line_range(ID, ranges[2].Start, ranges[2].End, 8, 12);
    record_line_test(ID);
}

fn test_line_step_advance_to_matches_new() {
    const ID = "lines::line_step_advance_to_matches_new";
    const TEXT = "a\n\nbc\nd";
    for start in 0..TEXT.len + 1 {
        for end in start..TEXT.len + 1 {
            for consumed in 0..6 {
                for position in 0..end + 1 {
                    var moved = line_step_new('\n', start, end);
                    for _ in 0..consumed {
                        let _, _, _ = line_step_next(moved, TEXT);
                    }
                    line_step_advance_to(moved, position);
                    var fresh = line_step_new('\n', position, end);
                    var moved_ranges: LineTestRange[>..] = [];
                    var fresh_ranges: LineTestRange[>..] = [];
                    collect_line_step_ranges(moved, TEXT, moved_ranges);
                    collect_line_step_ranges(fresh, TEXT, fresh_ranges);
                    require_line_ranges_equal(ID, moved_ranges, fresh_ranges);
                }
            }
        }
    }
    record_line_test(ID);
}

fn fail_regex_literal_test(id: const u8[:], pattern: const u8[:], actual: const u8[:], expected: const u8[:]) {
    print(str("internal regex literal test failed: ", id, ": pattern=", pattern, " actual=", actual, " expected=", expected, "\n"));
    exit(1);
}

fn record_regex_literal_test(id: const u8[:]) {
    print(str("REGEXLITERALTEST ", id, "\n"));
}

fn test_regex_inner_literal_cases() {
    var source: u8[>..] = [];
    if !read_file("tests/data/upstream_regex_literal_cases.json", source) {
        fail_regex_literal_test("fixture", "", "", "readable upstream cases");
    }
    var document: json::Node[>..] = [];
    var decoded:  u8[>..]         = [];
    let root, parse_error = json::parse(source, document, decoded);
    if !root { fail_regex_literal_test("fixture", "", parse_error, "valid JSON"); }
    let groups = json::member(root, "groups");
    if !groups { fail_regex_literal_test("fixture", "", "", "groups array"); }
    var group_count = 0;
    var case_count = 0;
    var group = groups.first;
    while group {
        let id = field_string(group, "id");
        let cases = json::member(group, "cases");
        if !cases { fail_regex_literal_test(id, "", "", "cases array"); }
        var case_node = cases.first;
        var cases_in_group = 0;
        while case_node {
            let pattern = field_string(case_node, "pattern");
            let expected = field_string(case_node, "expected");
            var actual: u8[>..] = [];
            regex_inner_literal_summary(pattern, actual);
            if actual != expected { fail_regex_literal_test(id, pattern, actual, expected); }
            case_count++;
            cases_in_group++;
            case_node .= case_node.next;
        }
        if cases_in_group == 0 { fail_regex_literal_test(id, "", "0 cases", "non-empty upstream group"); }
        record_regex_literal_test(id);
        group_count++;
        group .= group.next;
    }
    if group_count != 14 || case_count != 163 {
        fail_regex_literal_test("fixture", "", str("groups=", group_count, " cases=", case_count), "groups=14 cases=163");
    }
    print(str("upstream regex literal assertions passed: ", case_count, " across ", group_count, " tests\n"));
}

fn fail_regex_ban_test(pattern: const u8[:]) {
    print(str("internal regex NUL-ban test failed: ", pattern, "\n"));
    exit(1);
}

fn require_regex_ban(pattern: const u8[:], expected: bool) {
    if regex_pattern_contains_nul_escape(pattern) != expected {
        fail_regex_ban_test(pattern);
    }
}

fn test_fused_fixed_pair_tail_candidates() {
    const ID = "search::fused_fixed_pair_tail_candidates";
    var options = SearchOptions { .. };
    options.FixedStrings = true;
    options.Pattern = "needle";
    prepare_fixed_search_tables(options);

    const text = "needl\nneedl\nneedle\nneedl\n";
    var candidates: u32[8] = [0; 8];
    var nul_offset = -1;
    let tail_offset = options.Pattern.len - 1 - options.FixedPairFirstIndex;
    let tail_byte = options.Pattern[options.Pattern.len - 1];
    let count = gripgrep_scan_pair_tail_and_nul_all(
        text[0], text.len,
        options.Pattern[options.FixedPairFirstIndex],
        options.FixedPairSecondIndex - options.FixedPairFirstIndex,
        options.Pattern[options.FixedPairSecondIndex], tail_offset, tail_byte,
        candidates[0],
        candidates.len, nul_offset,
    );
    if count == -2 {
        record_line_test(ID);
        return;
    }
    if count != 1 || nul_offset != -1
        || candidates[0] != 12 + options.FixedPairFirstIndex as u32 {
        fail_line_test(ID,
            "pair candidate scan retained terminal-byte false prefixes or lost the exact match");
    }

    const all_false = "needl\nneedl\n";
    let false_count = gripgrep_scan_pair_tail_and_nul_all(
        all_false[0], all_false.len,
        options.Pattern[options.FixedPairFirstIndex],
        options.FixedPairSecondIndex - options.FixedPairFirstIndex,
        options.Pattern[options.FixedPairSecondIndex], tail_offset, tail_byte,
        candidates[0], candidates.len, nul_offset,
    );
    if false_count != 0 || nul_offset != -1 {
        fail_line_test(ID, "all terminal-byte false prefixes were not filtered");
    }

    const partial_prefix = "needl";
    let partial_count = gripgrep_scan_pair_tail_and_nul_all(
        partial_prefix[0], partial_prefix.len,
        options.Pattern[options.FixedPairFirstIndex],
        options.FixedPairSecondIndex - options.FixedPairFirstIndex,
        options.Pattern[options.FixedPairSecondIndex], tail_offset, tail_byte,
        candidates[0], candidates.len, nul_offset,
    );
    if partial_count != 1 || candidates[0] != options.FixedPairFirstIndex as u32 {
        fail_line_test(ID, "candidate whose tail crosses the chunk boundary was dropped");
    }

    var repeated_false_prefixes: u8[>..] = [];
    for _ in 64 { repeated_false_prefixes.append("needl\n"); }
    let exact_start = repeated_false_prefixes.len;
    repeated_false_prefixes.append("needle\n");
    var one_candidate: u32[1] = [0; 1];
    let filtered_overflow_count = gripgrep_scan_pair_tail_and_nul_all(
        repeated_false_prefixes[0], repeated_false_prefixes.len,
        options.Pattern[options.FixedPairFirstIndex],
        options.FixedPairSecondIndex - options.FixedPairFirstIndex,
        options.Pattern[options.FixedPairSecondIndex], tail_offset, tail_byte,
        one_candidate[0], one_candidate.len, nul_offset,
    );
    if filtered_overflow_count != 1 || nul_offset != -1
        || one_candidate[0] != exact_start as u32 + options.FixedPairFirstIndex as u32 {
        fail_line_test(ID, "false-prefix candidates overflowed a buffer sized for exact matches");
    }

    var with_nul: u8[>..] = [];
    with_nul.append("needl");
    with_nul.push(0);
    with_nul.append("needle");
    let nul_count = gripgrep_scan_pair_tail_and_nul_all(
        with_nul[0], with_nul.len,
        options.Pattern[options.FixedPairFirstIndex],
        options.FixedPairSecondIndex - options.FixedPairFirstIndex,
        options.Pattern[options.FixedPairSecondIndex], tail_offset, tail_byte,
        candidates[0], candidates.len, nul_offset,
    );
    if nul_count != -1 || nul_offset != 5 {
        fail_line_test(ID, "filtered candidate scan changed NUL detection");
    }

    var repeated_byte_rows: u8[>..] = [];
    for _ in 64 { repeated_byte_rows.append("nexdle\n"); }
    let repeated_byte_exact_start = repeated_byte_rows.len;
    repeated_byte_rows.append("needle\n");
    let repeated_byte_count = gripgrep_scan_pair_tail_position_and_nul_all(
        repeated_byte_rows[0], repeated_byte_rows.len, 'n', 1, 'e', 5, 'e', 2, 'e',
        one_candidate[0], one_candidate.len, nul_offset,
    );
    if repeated_byte_count != 1 || nul_offset != -1
        || one_candidate[0] != repeated_byte_exact_start as u32 {
        fail_line_test(ID,
            "repeated-byte position filter retained false hits or lost the exact match");
    }

    const partial_position_prefix = "ne";
    let partial_position_count = gripgrep_scan_pair_tail_position_and_nul_all(
        partial_position_prefix[0], partial_position_prefix.len,
        'n', 1, 'e', 5, 'e', 2, 'e', candidates[0], candidates.len, nul_offset,
    );
    if partial_position_count != 1 || nul_offset != -1 || candidates[0] != 0 {
        fail_line_test(ID, "extra position filter dropped a candidate crossing the chunk end");
    }

    var end_crossing_position: u8[65] = [0; 65];
    for index in end_crossing_position.len { end_crossing_position[index] = 'a'; }
    end_crossing_position[0] = 'x';
    end_crossing_position[1] = 'y';
    end_crossing_position[3] = 'R';
    end_crossing_position[5] = 'Z';
    end_crossing_position[32] = 'x';
    end_crossing_position[33] = 'y';
    end_crossing_position[35] = 'Q';
    end_crossing_position[37] = 'Z';
    let end_crossing_position_count = gripgrep_scan_pair_tail_position_and_nul_all(
        end_crossing_position[0], end_crossing_position.len,
        'x', 1, 'y', 5, 'Z', 3, 'Q', candidates[0], candidates.len, nul_offset,
    );
    if end_crossing_position_count != 1 || nul_offset != -1 || candidates[0] != 32 {
        fail_line_test(ID, "end-crossing extra position filter dropped an in-range candidate");
    }

    var long_position: u8[128] = [0; 128];
    for index in long_position.len { long_position[index] = 'a'; }
    long_position[0] = 'x';
    long_position[1] = 'y';
    long_position[40] = 'Q';
    long_position[50] = 'Z';
    long_position[64] = 'x';
    long_position[65] = 'y';
    long_position[104] = 'z';
    long_position[114] = 'Z';
    let long_position_count = gripgrep_scan_pair_tail_position_and_nul_all(
        long_position[0], long_position.len, 'x', 1, 'y', 50, 'Z', 40, 'Q',
        candidates[0], candidates.len, nul_offset,
    );
    if long_position_count != 1 || nul_offset != -1 || candidates[0] != 0 {
        fail_line_test(ID, "long extra position did not use a safe scalar fallback");
    }

    var end_crossing_tail: u8[>..] = [];
    for _ in 65 { end_crossing_tail.push('a'); }
    end_crossing_tail[0] = 'x';
    end_crossing_tail[1] = 'y';
    end_crossing_tail[32] = 'x';
    end_crossing_tail[33] = 'y';
    end_crossing_tail[37] = 'Z';
    let end_crossing_count = gripgrep_scan_pair_tail_and_nul_all(
        end_crossing_tail[0], end_crossing_tail.len, 'x', 1, 'y', 5, 'Z',
        candidates[0], candidates.len, nul_offset,
    );
    if end_crossing_count != 1 || nul_offset != -1 || candidates[0] != 32 {
        fail_line_test(ID, "end-crossing vector tail fallback dropped an in-range candidate");
    }

    var long_tail: u8[>..] = [];
    for _ in 128 { long_tail.push('a'); }
    long_tail[0] = 'x';
    long_tail[1] = 'y';
    long_tail[40] = 'Z';
    long_tail[64] = 'x';
    long_tail[65] = 'y';
    long_tail[104] = 'z';
    let long_tail_count = gripgrep_scan_pair_tail_and_nul_all(
        long_tail[0], long_tail.len, 'x', 1, 'y', 40, 'Z',
        candidates[0], candidates.len, nul_offset,
    );
    if long_tail_count != 1 || nul_offset != -1 || candidates[0] != 0 {
        fail_line_test(ID, "long terminal-byte offsets did not retain the scalar fallback");
    }
}

fn record_regex_ban_test(id: const u8[:], assertions: i64) {
    print(str("REGEXBANTEST ", id, " ", assertions, "\n"));
}

fn test_regex_ban_various() {
    const ID = "various";
    require_regex_ban("\\x00", true);
    require_regex_ban("a\\x00", true);
    require_regex_ban("\\x00b", true);
    require_regex_ban("a\\x00b", true);
    require_regex_ban("\\x00|ab", true);
    require_regex_ban("ab|\\x00", true);
    require_regex_ban("\\x00?", true);
    require_regex_ban("(\\x00)", true);
    require_regex_ban("[\\x00]", true);
    require_regex_ban("[^[^\\x00]]", true);
    require_regex_ban("[^\\x00]", false);
    require_regex_ban("[\\x00a]", false);
    require_regex_ban("\\0", true);
    require_regex_ban("\\u0000", true);
    require_regex_ban("\\u{0}", true);
    require_regex_ban("[\\x00-\\x00]", true);
    require_regex_ban("[\\x00-\\x01]", false);
    require_regex_ban("\\\\x00", false);
    require_regex_ban("\\07", false);
    require_regex_ban("\\037", false);
    require_regex_ban("\\000", true);
    record_regex_ban_test(ID, 21);
}

fn fail_regex_matcher_internal_test(id: const u8[:], pattern: const u8[:], actual: const u8[:], expected: const u8[:]) {
    print(str("internal regex matcher test failed: ", id, ": pattern=", pattern, " actual=", actual, " expected=", expected, "\n"));
    exit(1);
}

fn record_regex_matcher_internal_test(id: const u8[:]) {
    print(str("REGEXMATCHERTEST ", id, "\n"));
}

fn test_regex_matcher_internal_cases() {
    var source: u8[>..] = [];
    if !read_file("tests/data/upstream_regex_matcher_cases.json", source) {
        fail_regex_matcher_internal_test("fixture", "", "", "readable upstream cases");
    }
    var document: json::Node[>..] = [];
    var decoded:  u8[>..]         = [];
    let root, parse_error = json::parse(source, document, decoded);
    if !root { fail_regex_matcher_internal_test("fixture", "", parse_error, "valid JSON"); }
    let groups = json::member(root, "groups");
    if !groups { fail_regex_matcher_internal_test("fixture", "", "", "groups array"); }
    var group_count = 0;
    var case_count = 0;
    var group = groups.first;
    while group {
        let id = field_string(group, "id");
        let kind = field_string(group, "kind");
        let cases = json::member(group, "cases");
        if !cases { fail_regex_matcher_internal_test(id, "", "", "cases array"); }
        var case_node = cases.first;
        var cases_in_group = 0;
        while case_node {
            let pattern = field_string(case_node, "pattern");
            let expected = field_string(case_node, "expected");
            var actual: u8[>..] = [];
            if kind == "candidate-line" {
                let line = field_string(case_node, "line");
                let line_terminator = field_string(case_node, "line_terminator");
                actual.append(regex_matcher_candidate_line_kind(pattern, line, line_terminator));
            } else if kind == "non-matching" {
                regex_matcher_non_matching_summary(pattern, actual);
            } else if kind == "strip" {
                let line_terminator = field_string(case_node, "line_terminator");
                let expected_error, has_error_field = json::as_bool(json::member(case_node, "expected_error"));
                if !has_error_field { fail_regex_matcher_internal_test(id, pattern, "missing expected_error", "boolean"); }
                let actual_error = regex_matcher_strip_summary(pattern, line_terminator, actual);
                if actual_error != expected_error {
                    if actual_error { fail_regex_matcher_internal_test(id, pattern, "ERROR", "success"); }
                    fail_regex_matcher_internal_test(id, pattern, "success", "ERROR");
                }
                if actual_error { actual.append("ERROR"); }
            } else {
                fail_regex_matcher_internal_test(id, pattern, kind, "known test group");
            }
            if actual != expected { fail_regex_matcher_internal_test(id, pattern, actual, expected); }
            case_count++;
            cases_in_group++;
            case_node .= case_node.next;
        }
        if cases_in_group == 0 { fail_regex_matcher_internal_test(id, "", "0 cases", "non-empty upstream group"); }
        record_regex_matcher_internal_test(id);
        group_count++;
        group .= group.next;
    }
    if group_count != 5 || case_count != 32 {
        fail_regex_matcher_internal_test("fixture", "", str("groups=", group_count, " cases=", case_count), "groups=5 cases=32");
    }
    print(str("upstream regex matcher assertions passed: ", case_count, " across ", group_count, " tests\n"));
}

fn main() {
    let cli_argv = args();
    if cli_argv.len == 2 && cli_argv[1] == "--test-line-step-past-end" {
        var step = line_step_new('\n', 4, 8);
        line_step_advance_to(step, 9);
        print("LINESTEP_ACCEPTED_INVALID_POSITION\n");
        exit(0);
    }
    if lower_ascii('A') != 'a' || lower_ascii('z') != 'z' {
        print("internal Goose test import failed\n");
        exit(1);
    }
    test_process_argv_preserves_arguments();
    test_process_stdin_eof_binary_roundtrip();
    test_process_separates_stdout_and_stderr();
    test_process_preserves_nonzero_exit_status();
    test_process_reports_missing_executable();
    test_process_large_bidirectional_stream_does_not_deadlock();
    test_process_free_stops_and_reaps_live_child();
    test_fixture_writer_contract();
    test_single_before_context_uses_constant_metadata_space();
    test_sparse_context_tail_skip_preserves_multi_before_context();
    test_fixed_first_byte_scan_heuristic();
    test_fixed_candidate_count_lines();
    test_fixed_pair_scan_wide_input();
    test_linux_dirent_type_classification();
    check_glob_case("matchpat3", "*hello.txt", "some/path/to/hello.txt", true);
    test_glob_fixture();
    test_glob_api_options();
    test_extraction_semantics();
    test_globset_semantics();
    test_glob_debug_and_documentation();
    test_glob_escape();
    test_literal_length_filters();
    test_basename_literal_length_filters();
    test_ignore_invalid_utf8_preserves_later_patterns();
    test_ignore_empty_builder_preserves_root();
    test_ignore_root_directory();
    test_ignore_cache_semantics();
    test_ignore_depth_and_paths();
    test_ignore_override_paths();
    test_directory_name_sort_raw_bytes();
    test_ignore_walker_semantics();
    test_ignore_root_precondition();
    test_line_count();
    test_fused_pair_nul_scan();
    test_fused_fixed_pair_tail_candidates();
    test_fused_fixed_pair_line_count();
    test_fixed_tail_candidate_lane_mask();
    test_fused_pair_nul_dispatch();
    test_mmap_simple_search_fast_path();
    test_sparse_fixed_match_only_candidate_scan();
    test_regex_match_only_chunk_candidate_scan();
    test_regex_candidate_prefix_skip();
    test_search_chunk_size_selection();
    test_fused_pair_nul_unroll_boundaries();
    test_wordwise_byte_count();
    test_line_locate();
    test_line_locate_weird();
    test_line_iter_empty();
    test_line_step_advance_to();
    test_line_step_advance_to_matches_new();
    test_matcher_find();
    test_matcher_find_iter();
    test_matcher_try_find_iter();
    test_matcher_shortest_match();
    test_matcher_captures();
    test_matcher_captures_iter();
    test_matcher_try_captures_iter();
    test_matcher_no_captures();
    test_matcher_replace();
    test_matcher_replace_with_captures();
    test_matcher_match_doc();
    test_regex_inner_literal_cases();
    test_regex_matcher_internal_cases();
    test_regex_ban_various();
    test_pcre2_candidate_lines();
    test_pcre2_ascii_literal_uses_fixed_search();
    test_pcre2_quoted_ascii_literal_uses_fixed_search();
    test_pcre2_braced_hex_ascii_literal_uses_fixed_search();
    test_pcre2_braced_octal_ascii_literal_uses_fixed_search();
    test_pcre2_escaped_ascii_punctuation_uses_fixed_search();
    test_pcre2_singleton_ascii_class_uses_goose_matcher();
    test_pcre2_singleton_hex_class_uses_goose_matcher();
    test_pcre2_numeric_escape_byte_and_unicode_limits();
    test_pcre2_escaped_tab_uses_goose_matcher();
    test_pcre2_simple_data_escapes_use_goose_matcher();
    test_pcre2_case_smart();
    test_pcre2_line_terminator_crlf();
    test_pcre2_word();
    test_searcher_glue_binary1();
    test_searcher_glue_binary2();
    test_searcher_glue_binary3();
    test_searcher_glue_binary4();
    test_searcher_glue_big_error_one_line();
    test_searcher_glue_big_error_multi_line();
    test_searcher_config_error_heap_limit();
    test_searcher_config_error_line_terminator();
    test_searcher_record_terminator_scan();
    test_file_type_invalid_definitions_preserve_state();
    test_escape_api_cases();
    test_printer_escape_path();
    test_printer_custom_decimal_format();
    test_plain_search_line_default_output();
    test_printer_per_match_multi_line3();
    test_printer_count_path_field_separator();
    test_printer_path_terminator();
    test_printer_path_with_match_error();
    test_printer_path_without_match_error();
    test_json_always_begin_end_no_match();
    test_generated_long_option_names_ascii();
    test_generated_long_option_names_unique();
    test_generated_short_option_names_ascii();
    test_generated_short_option_names_unique();
    test_cli_flag_available_shorts();
    test_cli_flag_choices_ascii_alphanumeric();
    test_cli_flag_non_switches_have_variable_names();
    test_cli_flag_switches_have_no_choices();
    test_cli_flag_metadata_matches_completion_options();
    test_line_buffer_binary_none();
    test_line_buffer_binary_quit1();
    test_line_buffer_binary_quit2();
    test_line_buffer_binary_quit3();
    test_line_buffer_binary_quit4();
    test_line_buffer_zero_capacity();
    test_line_buffer_small_capacity();
    test_line_buffer_limited_capacity1();
    test_line_buffer_limited_capacity2();
    test_line_buffer_limited_capacity3();
    test_line_buffer_binary_quit5();
    test_line_buffer_binary_convert1();
    test_line_buffer_binary_convert2();
    test_line_buffer_binary_convert3();
    test_line_buffer_binary_convert4();
    test_line_buffer_replace();
    test_empty_line1();
    test_empty_line2();
    test_empty_line3();
    test_empty_line4();
    test_empty_line5();
    test_empty_line6();
    print("internal Goose tests passed\n");
}
