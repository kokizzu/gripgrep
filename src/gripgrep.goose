import std;
import os;
import regex;

let VERSION: const u8[:] = "0.1.0";
let CHUNK_BYTES = 1048576;
let MAX_DEPTH = 64;
let OUTPUT_FLUSH_BYTES = 65536;

struct SearchOptions {
    Pattern:          const u8[:],
    FixedStrings:     bool,
    IgnoreCase:       bool,
    InvertMatch:      bool,
    LineNumber:       bool,
    Count:            bool,
    FilesWithMatches: bool,
    OnlyMatching:     bool,
    Hidden:           bool,
    ForceFilename:    bool,
    SuppressFilename: bool,
    BeforeContext:    i64,
    AfterContext:     i64,
    SkipTable:        i64[>..],
}

struct SearchState { AnyMatch: bool, HadError: bool, PreviousContextOutput: bool }

root struct ContextState {
    BeforeText:    u8[>..]  = [],
    BeforeNumbers: i64[>..] = [],
    AfterUntil:    i64      = 0,
    LastPrinted:   i64      = 0,
    PrintedAny:    bool     = false,
}

fn usage() {
    write_stdout("Usage: grip/gg [OPTIONS] PATTERN [PATH ...]\n");
    write_stdout("Search text files recursively with Goose regex or fixed strings.\n\n");
    write_stdout("  -e PATTERN       Set the search pattern\n");
    write_stdout("  -F, --fixed-strings  Match a literal string\n");
    write_stdout("  -i, --ignore-case    Ignore ASCII case\n");
    write_stdout("  -n, --line-number    Print line numbers\n");
    write_stdout("  -c, --count          Print matching line counts\n");
    write_stdout("  -l, --files-with-matches  Print matching file names\n");
    write_stdout("  -o, --only-matching  Print only matched parts of lines\n");
    write_stdout("  -A, --after-context N  Print N lines after each match\n");
    write_stdout("  -B, --before-context N Print N lines before each match\n");
    write_stdout("  -C, --context N        Print N lines before and after each match\n");
    write_stdout("  -v, --invert-match   Select non-matching lines\n");
    write_stdout("      --hidden         Search hidden files and directories\n");
    write_stdout("  -H                   Always print file names\n");
    write_stdout("      --no-filename    Suppress file names\n");
    write_stdout("  -h, --help           Show this help\n");
    write_stdout("      --version        Show version information\n");
}

fn report_error(message: const u8[:]) {
    write_stderr(str("grip/gg: ", message, "\n"));
}

fn lower_ascii(byte: u8) -> u8 {
    if byte >= 'A' && byte <= 'Z' { return byte + 32; }
    return byte;
}

fn fixed_find(text: const u8[:], from: i64, options: const SearchOptions&) -> i64 {
    let pattern = options.Pattern;
    let ignore_case = options.IgnoreCase;
    if from < 0 || from > text.len { return -1; }
    if pattern.len == 0 { return from; }
    if pattern.len > text.len - from { return -1; }

    let last_start = text.len - pattern.len;
    var start = from;
    while start <= last_start {
        var same = true;
        var index = pattern.len;
        while index > 0 {
            index -= 1;
            let left = text[start + index];
            let right = pattern[index];
            if ignore_case {
                if lower_ascii(left) != lower_ascii(right) { same = false; break; }
            } else if left != right { same = false; break; }
        }
        if same { return start; }
        let tail = if ignore_case { lower_ascii(text[start + pattern.len - 1]) } else { text[start + pattern.len - 1] };
        var step = options.SkipTable[tail];
        if step < 1 { step = 1; }
        start += step;
    }
    return -1;
}

fn fixed_matches(text: const u8[:], options: const SearchOptions&) -> bool {
    return fixed_find(text, 0, options) >= 0;
}

fn matches_line(text: const u8[:], options: const SearchOptions&, expression: regex::Regex&) -> bool {
    var found = false;
    if options.FixedStrings { found = fixed_matches(text, options); }
    else { found = regex::matches(expression, text); }
    if options.InvertMatch { return !found; }
    return found;
}

fn flush_output(output: u8[>..]&) {
    if output.len > 0 {
        write_stdout(output);
        output = [];
    }
}

fn append_output(output: u8[>..]&, value: const u8[:]) {
    output.append(value);
    if output.len >= OUTPUT_FLUSH_BYTES { flush_output(output); }
}

fn print_line_marked(
    path:     const u8[:], show_filename: bool, line_number: i64,
    raw_line: const u8[:], context_line: bool,
    options:  const SearchOptions&, output: u8[>..]&,
) {
    var text = raw_line;
    if text.len > 0 && text[text.len - 1] == '\n' { text = text[..text.len - 1]; }
    var row: u8[>..] = [];
    if show_filename && !options.SuppressFilename {
        row.append(path);
        row.push(if context_line { '-' } else { ':' });
    }
    if options.LineNumber {
        format_int(row, line_number);
        row.push(if context_line { '-' } else { ':' });
    }
    row.append(text);
    row.push('\n');
    append_output(output, row);
}

fn print_only_matching(
    path:       const u8[:], show_filename: bool, line_number: i64,
    text:       const u8[:], options: const SearchOptions&,
    expression: regex::Regex&, output: u8[>..]&, context_line: bool,
) {
    var offset = 0;
    var last_end = -1;
    while offset <= text.len {
        var search_from = offset;
        var match_start = -1;
        var match_end = -1;
        if options.FixedStrings {
            match_start = fixed_find(text, search_from, options);
            if match_start < 0 { break; }
            match_end = match_start + options.Pattern.len;
        } else {
            let relative_start, relative_end = regex::find(expression, text[search_from..]);
            if relative_start < 0 { break; }
            match_start = search_from + relative_start;
            match_end = search_from + relative_end;
        }
        if match_start == match_end && match_end == last_end {
            if offset == text.len { break; }
            search_from = offset + 1;
            if options.FixedStrings {
                match_start = fixed_find(text, search_from, options);
                if match_start < 0 { break; }
                match_end = match_start + options.Pattern.len;
            } else {
                let relative_start, relative_end = regex::find(expression, text[search_from..]);
                if relative_start < 0 { break; }
                match_start = search_from + relative_start;
                match_end = search_from + relative_end;
            }
        }
        var row: u8[>..] = [];
        if show_filename && !options.SuppressFilename { row.append(path); row.push(':'); }
        if options.LineNumber {
            format_int(row, line_number);
            row.push(if context_line { '-' } else { ':' });
        }
        row.append(text[match_start..match_end]);
        row.push('\n');
        append_output(output, row);
        offset = match_end;
        last_end = match_end;
    }
}

fn context_enabled(options: const SearchOptions&) -> bool {
    return options.BeforeContext > 0 || options.AfterContext > 0;
}

fn separate_context_group(context: ContextState&, line_number: i64, output: u8[>..]&) {
    if context.LastPrinted > 0 && line_number > context.LastPrinted + 1 {
        append_output(output, "--\n");
    }
}

fn remember_context_line(
    text:    const u8[:], line_number: i64,
    options: const SearchOptions&, context: ContextState&,
) {
    if options.BeforeContext <= 0 { return; }
    context.BeforeText.append(text);
    context.BeforeText.push('\n');
    context.BeforeNumbers.push(line_number);
    while context.BeforeNumbers.len > options.BeforeContext {
        let first_newline = find(context.BeforeText, "\n");
        if first_newline < 0 { break; }
        context.BeforeText = context.BeforeText[first_newline + 1..];
        context.BeforeNumbers = context.BeforeNumbers[1..];
    }
}

fn emit_before_context(
    path:    const u8[:], show_filename: bool, options: const SearchOptions&,
    context: ContextState&, output: u8[>..]&,
) {
    var start = 0;
    var number_index = 0;
    while start < context.BeforeText.len {
        let newline = find(context.BeforeText[start..], "\n");
        if newline < 0 { break; }
        let end = start + newline;
        let number = context.BeforeNumbers[number_index];
        if number > context.LastPrinted {
            separate_context_group(context, number, output);
            print_line_marked(path, show_filename, number, context.BeforeText[start..end], true, options, output);
            context.LastPrinted = number;
        }
        number_index += 1;
        start = end + 1;
    }
}

fn process_line(
    path:    const u8[:], show_filename: bool, raw_line: const u8[:], line_number: i64,
    options: const SearchOptions&, expression: regex::Regex&, file_matches: i64&,
    state:   SearchState&, context: ContextState&, output: u8[>..]&,
) {
    var text = raw_line;
    if text.len > 0 && text[text.len - 1] == '\n' { text = text[..text.len - 1]; }
    let selected = matches_line(text, options, expression);
    let summaries_only = options.Count || options.FilesWithMatches;
    if selected {
        state.AnyMatch = true;
        file_matches += 1;
        if !summaries_only {
            if context_enabled(options) {
                if !context.PrintedAny && state.PreviousContextOutput { append_output(output, "--\n"); }
                emit_before_context(path, show_filename, options, context, output);
                separate_context_group(context, line_number, output);
            }
            if options.OnlyMatching && !options.InvertMatch {
                print_only_matching(path, show_filename, line_number, text, options, expression, output, false);
            } else {
                print_line_marked(path, show_filename, line_number, raw_line, false, options, output);
            }
            if context_enabled(options) {
                context.LastPrinted = line_number;
                context.AfterUntil = max(context.AfterUntil, line_number + options.AfterContext);
                context.PrintedAny = true;
            }
        }
    } else if context_enabled(options) && !summaries_only && line_number <= context.AfterUntil && line_number > context.LastPrinted {
        separate_context_group(context, line_number, output);
        print_line_marked(path, show_filename, line_number, raw_line, true, options, output);
        context.LastPrinted = line_number;
    }
    if context_enabled(options) && !summaries_only { remember_context_line(text, line_number, options, context); }
}

fn process_chunk(
    path:         const u8[:], show_filename: bool, chunk: const u8[:],
    line:         u8[>..]&, next_line: i64&,
    options:      const SearchOptions&, expression: regex::Regex&,
    file_matches: i64&, state: SearchState&, context: ContextState&, output: u8[>..]&,
) {
    var start = 0;
    while start < chunk.len {
        let relative_newline = find(chunk[start..], "\n");
        if relative_newline < 0 {
            line.append(chunk[start..]);
            break;
        }
        let newline = start + relative_newline;
        line.append(chunk[start..newline + 1]);
        process_line(path, show_filename, line, next_line, options, expression, file_matches, state, context, output);
        line = [];
        next_line += 1;
        start = newline + 1;
    }
}

fn finish_search_path(
    path:         const u8[:], show_filename: bool, options: const SearchOptions&,
    file_matches: i64, output: u8[>..]&,
) {
    if options.FilesWithMatches && file_matches > 0 {
        var row: u8[>..] = [];
        row.append(path);
        row.push('\n');
        append_output(output, row);
        flush_output(output);
    } else if options.Count {
        var row: u8[>..] = [];
        if show_filename && !options.SuppressFilename {
            row.append(path);
            row.push(':');
        }
        format_int(row, file_matches);
        row.push('\n');
        append_output(output, row);
        flush_output(output);
    }
}

fn search_file(
    path:       const u8[:], show_filename: bool, options: const SearchOptions&,
    expression: regex::Regex&, state: SearchState&, output: u8[>..]&,
) {
    var probe: u8[>..] = [];
    let probe_size = read_file(path, 0, 4096, probe);
    if probe_size < 0 {
        report_error(str("cannot read ", path));
        state.HadError = true;
        return;
    }
    if find(probe, "\x00") >= 0 { return; }

    var offset = 0;
    var next_line = 1;
    var line: u8[>..] = [];
    var file_matches = 0;
    var context = ContextState { .. };
    while true {
        var chunk: u8[>..] = [];
        let count = read_file(path, offset, CHUNK_BYTES, chunk);
        if count < 0 {
            report_error(str("cannot read ", path));
            state.HadError = true;
            return;
        }
        if count == 0 { break; }
        offset += count;
        process_chunk(path, show_filename, chunk, line, next_line, options, expression, file_matches, state, context, output);
    }
    if line.len > 0 {
        process_line(path, show_filename, line, next_line, options, expression, file_matches, state, context, output);
    }
    if context.PrintedAny { state.PreviousContextOutput = true; }
    finish_search_path(path, show_filename, options, file_matches, output);
}

fn search_stdin(
    path:       const u8[:], show_filename: bool, options: const SearchOptions&,
    expression: regex::Regex&, state: SearchState&, output: u8[>..]&,
) {
    var line: u8[>..] = [];
    var next_line = 1;
    var file_matches = 0;
    var checked_binary_prefix = false;
    var context = ContextState { .. };
    while true {
        var chunk: u8[>..] = [];
        if !read_stdin(chunk, CHUNK_BYTES) { break; }
        if !checked_binary_prefix {
            let probe = if chunk.len > 4096 { chunk[..4096] } else { chunk };
            if find(probe, "\x00") >= 0 { return; }
            checked_binary_prefix = true;
        }
        process_chunk(path, show_filename, chunk, line, next_line, options, expression, file_matches, state, context, output);
    }
    if line.len > 0 {
        process_line(path, show_filename, line, next_line, options, expression, file_matches, state, context, output);
    }
    if context.PrintedAny { state.PreviousContextOutput = true; }
    finish_search_path(path, show_filename, options, file_matches, output);
}

fn hidden_name(name: const u8[:]) -> bool { return name.len > 0 && name[0] == '.'; }

fn append_child_path(parent: const u8[:], name: const u8[:]) -> u8[>..] {
    var child: u8[>..] = [];
    child.append(parent);
    if parent.len == 0 || parent[parent.len - 1] != '/' { child.push('/'); }
    child.append(name);
    return child;
}

fn parse_context_count(value: const u8[:], option_name: const u8[:]) -> i64, bool {
    let count, valid = parse_int(value);
    if !valid || count < 0 {
        report_error(str(option_name, " requires a non-negative integer"));
        return 0, false;
    }
    return count, true;
}

fn parse_attached_context_count(argument: const u8[:], option_name: const u8[:]) -> i64, bool {
    var value = argument[2..];
    if value.len > 0 && value[0] == '=' { value = value[1..]; }
    return parse_context_count(value, option_name);
}

fn main() {
    let argv = args();
    var options = SearchOptions { .. };
    var paths: const u8[:][>..] = [];
    var has_pattern = false;
    var after_double_dash = false;
    var index = 1;

    while index < argv.len {
        let argument = argv[index];
        if !after_double_dash && argument == "--" {
            after_double_dash = true;
            index += 1;
            continue;
        }
        if !after_double_dash && (argument == "-h" || argument == "--help") {
            usage();
            exit(0);
        }
        if !after_double_dash && argument == "--version" {
            write_stdout(str("grip/gg ", VERSION, "\n"));
            exit(0);
        }
        if !after_double_dash && (argument == "-F" || argument == "--fixed-strings") {
            options.FixedStrings = true;
        } else if !after_double_dash && (argument == "-i" || argument == "--ignore-case") {
            options.IgnoreCase = true;
        } else if !after_double_dash && (argument == "-n" || argument == "--line-number") {
            options.LineNumber = true;
        } else if !after_double_dash && (argument == "-c" || argument == "--count") {
            options.Count = true;
        } else if !after_double_dash && (argument == "-l" || argument == "--files-with-matches") {
            options.FilesWithMatches = true;
        } else if !after_double_dash && (argument == "-o" || argument == "--only-matching") {
            options.OnlyMatching = true;
        } else if !after_double_dash && (argument == "-v" || argument == "--invert-match") {
            options.InvertMatch = true;
        } else if !after_double_dash && (argument == "-A" || argument == "--after-context") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a line count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            options.AfterContext = count;
        } else if !after_double_dash && (argument == "-B" || argument == "--before-context") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a line count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            options.BeforeContext = count;
        } else if !after_double_dash && (argument == "-C" || argument == "--context") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a line count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            options.BeforeContext = count;
            options.AfterContext = count;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-A" {
            let count, valid = parse_attached_context_count(argument, "-A");
            if !valid { exit(2); }
            options.AfterContext = count;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-B" {
            let count, valid = parse_attached_context_count(argument, "-B");
            if !valid { exit(2); }
            options.BeforeContext = count;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-C" {
            let count, valid = parse_attached_context_count(argument, "-C");
            if !valid { exit(2); }
            options.BeforeContext = count;
            options.AfterContext = count;
        } else if !after_double_dash && argument.len >= 16 && argument[..16] == "--after-context=" {
            let count, valid = parse_context_count(argument[16..], "--after-context");
            if !valid { exit(2); }
            options.AfterContext = count;
        } else if !after_double_dash && argument.len >= 17 && argument[..17] == "--before-context=" {
            let count, valid = parse_context_count(argument[17..], "--before-context");
            if !valid { exit(2); }
            options.BeforeContext = count;
        } else if !after_double_dash && argument.len >= 10 && argument[..10] == "--context=" {
            let count, valid = parse_context_count(argument[10..], "--context");
            if !valid { exit(2); }
            options.BeforeContext = count;
            options.AfterContext = count;
        } else if !after_double_dash && argument == "--hidden" {
            options.Hidden = true;
        } else if !after_double_dash && argument == "-H" {
            options.ForceFilename = true;
        } else if !after_double_dash && argument == "--no-filename" {
            options.SuppressFilename = true;
        } else if !after_double_dash && (argument == "-e" || argument == "--regexp") {
            index += 1;
            if index >= argv.len {
                report_error("-e requires a pattern");
                exit(2);
            }
            if has_pattern {
                report_error("only one pattern is supported");
                exit(2);
            }
            options.Pattern = argv[index];
            has_pattern = true;
        } else if !after_double_dash && argument.len > 1 && argument[0] == '-' {
            report_error(str("unsupported option: ", argument));
            exit(2);
        } else if !has_pattern {
            options.Pattern = argument;
            has_pattern = true;
        } else {
            paths.push(argument);
        }
        index += 1;
    }

    if !has_pattern {
        report_error("a pattern is required");
        usage();
        exit(2);
    }
    if paths.len == 0 { paths.push("."); }
    if options.FilesWithMatches { options.Count = false; }

    var compile_pattern: u8[>..] = [];
    if options.IgnoreCase && !options.FixedStrings { compile_pattern.append("(?i)"); }
    compile_pattern.append(options.Pattern);
    var compile_error: u8[>..] = [];
    let expression = if options.FixedStrings { regex::nothing() } else { regex::compile(compile_pattern, compile_error) };
    if compile_error.len > 0 { report_error(compile_error); exit(2); }
    if options.FixedStrings {
        // Build Horspool skips once per invocation, not once per input line.
        for byte in 256 { options.SkipTable.push(options.Pattern.len); }
        for pattern_index in options.Pattern.len {
            if pattern_index + 1 >= options.Pattern.len { continue; }
            let byte = if options.IgnoreCase { lower_ascii(options.Pattern[pattern_index]) } else { options.Pattern[pattern_index] };
            options.SkipTable[byte] = options.Pattern.len - pattern_index - 1;
        }
    }

    var state = SearchState { .. };
    var output:  u8[>..] = [];
    var pending: u8[>..] = [];
    var path_index = paths.len;
    while path_index > 0 {
        path_index -= 1;
        let path = paths[path_index];
        let show_filename = options.ForceFilename || paths.len > 1 || (path != "-" && is_dir(path));
        pending.push(if show_filename { 1 } else { 0 });
        pending.push(0);
        pending.append(path);
        pending.push('\n');
    }
    var pending_index = 0;
    while pending_index < pending.len {
        var path: u8[>..] = [];
        let show_filename = pending[pending_index] != 0;
        let depth = pending[pending_index + 1] as i64;
        let path_start = pending_index + 2;
        let path_end_offset = find(pending[path_start..], "\n");
        if path_end_offset < 0 { report_error("internal path queue is invalid"); exit(2); }
        let path_end = path_start + path_end_offset;
        path.append(pending[path_start..path_end]);
        pending_index = path_end + 1;

        if path == "-" {
            search_stdin(path, show_filename, options, expression, state, output);
        } else if is_dir(path) {
            if depth >= MAX_DEPTH { continue; }
            var names: u8[>..] = [];
            if !list_dir(path, names) {
                report_error(str("cannot list ", path));
                state.HadError = true;
                continue;
            }
            var name_start = 0;
            for name_end in names.len {
                if names[name_end] != '\n' { continue; }
                let name = names[name_start..name_end];
                name_start = name_end + 1;
                if name.len == 0 || (!options.Hidden && hidden_name(name)) { continue; }
                let child = append_child_path(path, name);
                if is_dir(child) || file_exists(child) {
                    pending.push(1);
                    pending.push((depth + 1) as u8);
                    pending.append(child);
                    pending.push('\n');
                }
            }
        } else if file_exists(path) {
            search_file(path, show_filename, options, expression, state, output);
        } else {
            report_error(str("path does not exist: ", path));
            state.HadError = true;
        }
    }
    flush_output(output);
    if state.HadError { exit(2); }
    if state.AnyMatch { exit(0); }
    exit(1);
}
