import std;
import ffi;
import .pcre2;
import .pcre2_goose;

extern "libc.so.6" {
    fn pcre2_probe_memcmp(left: const u8&, right: const u8&, length: u64) -> i32 = "memcmp";
}
extern "libpcre2-8.so.0" {
    fn pcre2_probe_compile(pattern: const u8&, length: u64, options: u32, error_code: i32&, error_offset: u64&, context: u64) -> u64 = "pcre2_compile_8";
    fn pcre2_probe_code_free(code: u64) = "pcre2_code_free_8";
    fn pcre2_probe_match_data(code: u64, context: u64) -> u64 = "pcre2_match_data_create_from_pattern_8";
    fn pcre2_probe_match(code: u64, subject: const u8&, length: u64, start_offset: u64, options: u32, data: u64, context: u64) -> i32 = "pcre2_match_8";
    fn pcre2_probe_match_data_free(data: u64) = "pcre2_match_data_free_8";
}

struct ProbeTimespec { Seconds: i64, Nanoseconds: i64 }
extern "libc.so.6" {
    fn pcre2_probe_clock_gettime(clock_id: i32, output: ProbeTimespec&) -> i32 = "clock_gettime";
}

fn probe_monotonic_ns() -> i64 {
    var timestamp = ProbeTimespec { Seconds: 0, Nanoseconds: 0 };
    if pcre2_probe_clock_gettime(1, timestamp) != 0 { return 0; }
    return timestamp.Seconds * 1000000000 + timestamp.Nanoseconds;
}

fn require_match(id: const u8[:], handle: i64, text: const u8[:], expected_start: i64, expected_end: i64) {
    var output: i64[2] = [-1, -1];
    let status = pcre2::find(handle, text, 0, output);
    if status != 1 || output[0] != expected_start || output[1] != expected_end {
        print(str("PCRE2 FFI probe failed: ", id, " status=", status, " offsets=", output[0], "..", output[1], "\n"));
        exit(1);
    }
}

fn require_match_case(
    id:           const u8[:], pattern: const u8[:], flags: i64, text: const u8[:],
    start_offset: i64, expected_status: i64, expected_start: i64, expected_end: i64,
) {
    var error_output: u8[1024] = [0; 1024];
    let handle = pcre2::compile(pattern, flags, error_output);
    if handle == 0 {
        print(str("PCRE2 API probe failed: ", id, " did not compile\n"));
        exit(1);
    }
    var output: i64[2] = [-1, -1];
    let status = pcre2::find(handle, text, start_offset, output);
    if status != expected_status || output[0] != expected_start || output[1] != expected_end {
        print(str("PCRE2 API probe failed: ", id, " status=", status,
            " offsets=", output[0], "..", output[1], "\n"));
        pcre2::close(handle);
        exit(1);
    }
    pcre2::close(handle);
}

fn require_capture_case(
    id:       const u8[:], pattern: const u8[:], flags: i64, text: const u8[:],
    expected: const i64[:], expected_count: i64,
) {
    var error_output: u8[1024] = [0; 1024];
    let handle = pcre2::compile(pattern, flags, error_output);
    if handle == 0 {
        print(str("PCRE2 API probe failed: ", id, " did not compile\n"));
        exit(1);
    }
    var actual: i64[>..] = [];
    let count = pcre2::captures(handle, text, actual);
    if count != expected_count || actual.len != expected.len {
        print(str("PCRE2 API probe failed: ", id, " capture count=", count,
            " slots=", actual.len, "\n"));
        pcre2::close(handle);
        exit(1);
    }
    for index in expected.len {
        if actual[index] != expected[index] {
            print(str("PCRE2 API probe failed: ", id, " slot ", index,
                " expected=", expected[index], " actual=", actual[index], "\n"));
            pcre2::close(handle);
            exit(1);
        }
    }
    pcre2::close(handle);
}

fn require_compile_error_offset(id: const u8[:], pattern: const u8[:], expected_offset: const u8[:]) {
    var error_output: u8[1024] = [0; 1024];
    if pcre2::compile(pattern, 0, error_output) != 0 {
        print(str("PCRE2 API probe failed: ", id, " unexpectedly compiled\n"));
        exit(1);
    }
    for index in expected_offset.len {
        if error_output[index] != expected_offset[index] {
            print(str("PCRE2 API probe failed: ", id, " diagnostic offset prefix differed\n"));
            exit(1);
        }
    }
}

fn require_literal_parity(
    id:           const u8[:], pattern: const u8[:], text: const u8[:],
    start_offset: i64, caseless: bool,
) {
    var error_output: u8[1024] = [0; 1024];
    var flags:        i64      = 64;
    if caseless { flags |= 1; }
    let handle = pcre2::compile(pattern, flags, error_output);
    if handle == 0 {
        print(str("PCRE2 API probe failed: native literal ", id, " did not compile\n"));
        exit(1);
    }
    let goose_handle = pcre2_goose::compile_literal(pattern, caseless);
    if goose_handle == 0 {
        print(str("PCRE2 API probe failed: Goose literal ", id, " did not compile\n"));
        pcre2::close(handle);
        exit(1);
    }
    var expected: i64[2] = [-1, -1];
    var actual:   i64[2] = [-1, -1];
    let expected_status = pcre2::find(handle, text, start_offset, expected);
    let actual_status = pcre2_goose::find(goose_handle, text, start_offset, actual);
    if actual_status != expected_status || actual[0] != expected[0] || actual[1] != expected[1] {
        print(str("PCRE2 API probe failed: Goose literal ", id, " status=", actual_status,
            " offsets=", actual[0], "..", actual[1], " expected=", expected_status,
            " ", expected[0], "..", expected[1], "\n"));
        pcre2_goose::close(goose_handle);
        pcre2::close(handle);
        exit(1);
    }
    pcre2_goose::close(goose_handle);
    pcre2::close(handle);
}

fn require_plain_literal_support(id: const u8[:], pattern: const u8[:], expected: bool) {
    let actual = pcre2_goose::supports_plain_literal(pattern);
    if actual != expected {
        print(str("PCRE2 API probe failed: plain-literal classification for ", id,
            " expected=", expected, " actual=", actual, "\n"));
        exit(1);
    }
}

fn require_plain_literal_support_with_utf(
    id: const u8[:], pattern: const u8[:], utf: bool, expected: bool,
) {
    let actual = pcre2_goose::supports_plain_literal_with_utf(pattern, utf);
    if actual != expected {
        print(str("PCRE2 API probe failed: plain-literal classification for ", id,
            " expected=", expected, " actual=", actual, "\n"));
        exit(1);
    }
}

fn require_ascii_pattern_parity(
    id: const u8[:], pattern: const u8[:], text: const u8[:], start_offset: i64, caseless: bool,
) {
    require_pattern_parity_with_utf(id, pattern, text, start_offset, caseless, false);
}

fn require_pattern_parity_with_utf(
    id:       const u8[:], pattern: const u8[:], text: const u8[:], start_offset: i64,
    caseless: bool, utf: bool,
) {
    var error_output: u8[1024] = [0; 1024];
    var flags:        i64      = 0;
    if caseless { flags |= 1; }
    if utf { flags |= 8; }
    let reference = pcre2::compile(pattern, flags, error_output);
    if reference == 0 {
        var error_length = 0;
        while error_length < error_output.len && error_output[error_length] != 0 {
            error_length += 1;
        }
        print(str("PCRE2 API probe failed: reference pattern ", id, " did not compile: ",
            error_output[..error_length], "\n"));
        exit(1);
    }
    let candidate = pcre2_goose::compile_literal_pattern_with_utf(pattern, caseless, utf);
    if candidate == 0 {
        print(str("PCRE2 API probe failed: Goose literal pattern ", id, " did not compile\n"));
        pcre2::close(reference);
        exit(1);
    }
    var expected: i64[2] = [-1, -1];
    var actual:   i64[2] = [-1, -1];
    let expected_status = pcre2::find(reference, text, start_offset, expected);
    let actual_status = pcre2_goose::find(candidate, text, start_offset, actual);
    if actual_status != expected_status || actual[0] != expected[0] || actual[1] != expected[1] {
        print(str("PCRE2 API probe failed: Goose literal pattern ", id, " status=", actual_status,
            " offsets=", actual[0], "..", actual[1], " expected=", expected_status,
            " ", expected[0], "..", expected[1], "\n"));
        pcre2_goose::close(candidate);
        pcre2::close(reference);
        exit(1);
    }
    pcre2_goose::close(candidate);
    pcre2::close(reference);
}

fn require_compiled_literal_reuse() {
    var error_output: u8[1024] = [0; 1024];
    let reference = pcre2::compile("aa", 64, error_output);
    let candidate = pcre2_goose::compile_literal("aa", false);
    if reference == 0 || candidate == 0 {
        print("PCRE2 API probe failed: reusable literal did not compile\n");
        if reference != 0 { pcre2::close(reference); }
        if candidate != 0 { pcre2_goose::close(candidate); }
        exit(1);
    }
    let text = "zaa-aa";
    var offsets: i64[4] = [0, 2, 4, 6];
    for index in offsets.len {
        var expected: i64[2] = [-1, -1];
        var actual:   i64[2] = [-1, -1];
        let expected_status = pcre2::find(reference, text, offsets[index], expected);
        let actual_status = pcre2_goose::find(candidate, text, offsets[index], actual);
        if actual_status != expected_status || actual[0] != expected[0] || actual[1] != expected[1] {
            print(str("PCRE2 API probe failed: compiled literal reuse at offset ", offsets[index], "\n"));
            pcre2_goose::close(candidate);
            pcre2::close(reference);
            exit(1);
        }
    }
    pcre2_goose::close(candidate);
    pcre2::close(reference);
}

fn time_native_literal_matcher(
    handle: i64, text: const u8[:], expected_status: i64, expected_start: i64, expected_end: i64,
) -> i64 {
    var output: i64[2] = [-1, -1];
    let started = probe_monotonic_ns();
    for _ in 100000 {
        let status = pcre2::find(handle, text, 0, output);
        if status != expected_status || output[0] != expected_start || output[1] != expected_end {
            print("PCRE2 API probe failed: native benchmark semantics differed\n");
            exit(1);
        }
    }
    return max(1, probe_monotonic_ns() - started);
}

fn time_goose_literal_matcher(
    handle: i64, text: const u8[:], expected_status: i64, expected_start: i64, expected_end: i64,
) -> i64 {
    var output: i64[2] = [-1, -1];
    let started = probe_monotonic_ns();
    for _ in 100000 {
        let status = pcre2_goose::find(handle, text, 0, output);
        if status != expected_status || output[0] != expected_start || output[1] != expected_end {
            print("PCRE2 API probe failed: Goose benchmark semantics differed\n");
            exit(1);
        }
    }
    return max(1, probe_monotonic_ns() - started);
}

fn report_literal_matcher_timing(
    id:              const u8[:], pattern: const u8[:], text: const u8[:],
    expected_status: i64, expected_start: i64, expected_end: i64,
) {
    var error_output: u8[1024] = [0; 1024];
    let native = pcre2::compile(pattern, 26, error_output);
    let goose = pcre2_goose::compile_literal(pattern, false);
    if native == 0 || goose == 0 {
        print(str("PCRE2 API probe failed: benchmark matcher setup for ", id, "\n"));
        if native != 0 { pcre2::close(native); }
        if goose != 0 { pcre2_goose::close(goose); }
        exit(1);
    }
    var native_samples: i64[7] = [0; 7];
    var goose_samples:  i64[7] = [0; 7];
    for sample in 7 {
        if sample % 2 == 0 {
            native_samples[sample] = time_native_literal_matcher(
                native, text, expected_status, expected_start, expected_end,
            );
            goose_samples[sample] = time_goose_literal_matcher(
                goose, text, expected_status, expected_start, expected_end,
            );
        } else {
            goose_samples[sample] = time_goose_literal_matcher(
                goose, text, expected_status, expected_start, expected_end,
            );
            native_samples[sample] = time_native_literal_matcher(
                native, text, expected_status, expected_start, expected_end,
            );
        }
    }
    for left in 7 {
        for right in left + 1..7 {
            if native_samples[right] < native_samples[left] {
                let swap = native_samples[left];
                native_samples[left] = native_samples[right];
                native_samples[right] = swap;
            }
            if goose_samples[right] < goose_samples[left] {
                let swap = goose_samples[left];
                goose_samples[left] = goose_samples[right];
                goose_samples[right] = swap;
            }
        }
    }
    let native_elapsed = native_samples[3];
    let goose_elapsed = goose_samples[3];
    let ratio_x100 = goose_elapsed * 100 / native_elapsed;
    print(str("PCRE2 matcher timing (median of 7 x 100k, ", id, "): Goose=", goose_elapsed,
        "ns native-PCRE2=", native_elapsed, "ns ratio=", ratio_x100 / 100, ".",
        ratio_x100 % 100, "x\n"));
    print(str("  ranges ns: Goose=", goose_samples[0], "-", goose_samples[6],
        " native-PCRE2=", native_samples[0], "-", native_samples[6], "\n"));
    pcre2::close(native);
    pcre2_goose::close(goose);
}

fn require_literal_close_and_slot_limit() {
    let closed = pcre2_goose::compile_literal("a", false);
    if closed == 0 {
        print("PCRE2 API probe failed: Goose literal did not allocate a slot\n");
        exit(1);
    }
    pcre2_goose::close(closed);
    var closed_output: i64[2] = [-1, -1];
    if pcre2_goose::find(closed, "a", 0, closed_output) != -34
        || closed_output[0] != -1 || closed_output[1] != -1 {
        print("PCRE2 API probe failed: closed Goose literal remained usable\n");
        exit(1);
    }

    var error_output:      u8[1024] = [0; 1024];
    var reference_handles: i64[>..] = [];
    var goose_handles:     i64[>..] = [];
    for index in 256 {
        let reference = pcre2::compile("x", 64, error_output);
        let candidate = pcre2_goose::compile_literal("x", false);
        if reference == 0 || candidate == 0 {
            print(str("PCRE2 API probe failed: matcher slot allocation at ", index, "\n"));
            if reference != 0 { pcre2::close(reference); }
            if candidate != 0 { pcre2_goose::close(candidate); }
            for prior in reference_handles.len { pcre2::close(reference_handles[prior]); }
            for prior in goose_handles.len { pcre2_goose::close(goose_handles[prior]); }
            exit(1);
        }
        reference_handles.push(reference);
        goose_handles.push(candidate);
    }
    let reference_overflow = pcre2::compile("x", 64, error_output);
    let goose_overflow = pcre2_goose::compile_literal("x", false);
    if reference_overflow != 0 || goose_overflow != 0 {
        print("PCRE2 API probe failed: matcher slot overflow behavior differed\n");
        if reference_overflow != 0 { pcre2::close(reference_overflow); }
        if goose_overflow != 0 { pcre2_goose::close(goose_overflow); }
        for index in reference_handles.len { pcre2::close(reference_handles[index]); }
        for index in goose_handles.len { pcre2_goose::close(goose_handles[index]); }
        exit(1);
    }
    for index in reference_handles.len { pcre2::close(reference_handles[index]); }
    for index in goose_handles.len { pcre2_goose::close(goose_handles[index]); }
}

fn main() {
    if pcre2::available() != 1 {
        print("PCRE2 FFI probe failed: helper did not report PCRE2 available\n");
        exit(1);
    }

    var error_output: u8[1024] = [0; 1024];
    let subject = "foo bar";
    if pcre2_probe_memcmp(subject[0], "foo bar"[0], subject.len as u64) != 0 {
        print("PCRE2 FFI probe failed: byte reference did not reach C intact\n");
        exit(1);
    }
    var direct_error_code:   i32 = 0;
    var direct_error_offset: u64 = 0;
    let direct_code = pcre2_probe_compile("foo"[0], 3, 0, direct_error_code, direct_error_offset, 0);
    let direct_data = pcre2_probe_match_data(direct_code, 0);
    let direct_status = pcre2_probe_match(direct_code, subject[0], subject.len as u64, 0, 0, direct_data, 0);
    if direct_status != 1 {
        print(str("PCRE2 FFI probe failed: direct external match status=", direct_status, "\n"));
        exit(1);
    }
    pcre2_probe_match_data_free(direct_data);
    pcre2_probe_code_free(direct_code);

    var api_error_code:   i32 = 0;
    var api_error_offset: i64 = 0;
    let api_code = pcre2::api_compile("foo"[0], 3, 0, api_error_code, api_error_offset, 0);
    let api_data = pcre2::api_match_data_create(api_code);
    let api_status = pcre2::api_match(api_code, subject[0], subject.len, 0, api_data);
    if api_status != 1 {
        print(str("PCRE2 FFI probe failed: wrapped external match status=", api_status, "\n"));
        exit(1);
    }
    pcre2::api_match_data_free(api_data);
    pcre2::api_code_free(api_code);
    let simple = pcre2::compile("foo", 26, error_output);
    if simple == 0 {
        print("PCRE2 FFI probe failed to compile simple pattern\n");
        exit(1);
    }
    require_match("simple", simple, subject, 0, 3);
    var no_match: i64[2] = [-1, -1];
    if pcre2::find(simple, subject, 4, no_match) != 0 {
        print("PCRE2 FFI probe failed: nonmatching start offset returned a match\n");
        exit(1);
    }
    pcre2::close(simple);

    let lookbehind = pcre2::compile("(?<=foo )bar", 26, error_output);
    if lookbehind == 0 {
        print("PCRE2 FFI probe failed to compile lookbehind\n");
        exit(1);
    }
    require_match("lookbehind", lookbehind, subject, 4, 7);
    pcre2::close(lookbehind);

    let captures = pcre2::compile("(foo) (bar)", 26, error_output);
    if captures == 0 {
        print("PCRE2 FFI probe failed to compile captures\n");
        exit(1);
    }
    var capture_slots: i64[>..] = [];
    let capture_count = pcre2::captures(captures, subject, capture_slots);
    if capture_count != 3 || capture_slots.len != 6
        || capture_slots[0] != 0 || capture_slots[1] != 7
        || capture_slots[2] != 0 || capture_slots[3] != 3
        || capture_slots[4] != 4 || capture_slots[5] != 7 {
        print(str("PCRE2 FFI probe failed: capture count=", capture_count, " slots=", capture_slots.len, "\n"));
        exit(1);
    }
    pcre2::close(captures);

    // Characterize the byte-oriented compile/match boundary before replacing
    // the native adapter. Expected offsets are byte offsets, as in PCRE2.
    require_match_case("start offset finds following match", "bar", 0, subject, 4, 1, 4, 7);
    require_match_case("start offset skips earlier match", "foo", 0, subject, 1, 0, -1, -1);
    require_match_case("empty pattern", "", 0, "abc", 0, 1, 0, 0);
    require_match_case("empty pattern at start offset", "(?:)", 0, "abc", 2, 1, 2, 2);
    require_match_case("greedy quantifier", "a+", 0, "zaaaa!", 0, 1, 1, 5);
    require_match_case("lazy quantifier", "a+?", 0, "zaaaa!", 0, 1, 1, 2);
    require_match_case("backreference", "(ab)\\1", 0, "zabab!", 0, 1, 1, 5);
    require_match_case("positive lookahead", "foo(?=bar)", 0, "foobar", 0, 1, 0, 3);
    require_match_case("lookbehind", "(?<=foo )bar", 0, subject, 0, 1, 4, 7);
    require_match_case("caseless", "FOO", 1, "foo", 0, 1, 0, 3);
    require_match_case("dot excludes newline", "a.*z", 0, "a\nz", 0, 0, -1, -1);
    require_match_case("dotall crosses newline", "a.*z", 4, "a\nz", 0, 1, 0, 3);
    require_match_case("multiline CRLF anchors", "^bar$", 34, "foo\r\nbar\r\nbaz", 0, 1, 5, 8);
    require_match_case("Unicode word character offsets", "\\w+", 24, "πλ!", 0, 1, 0, 4);
    require_match_case("Unicode case fold offsets", "é", 25, "É", 0, 1, 0, 2);
    require_match_case("literal mode", "a.b", 64, "xa.bz", 0, 1, 1, 4);

    var invalid_subject: u8[>..] = ['a', 0xff, 'b'];
    require_match_case("byte subject at invalid UTF byte", ".", 0, invalid_subject, 1, 1, 1, 2);
    var invalid_pattern: u8[>..] = [0xff];
    require_match_case("byte pattern", invalid_pattern, 0, invalid_subject, 0, 1, 1, 2);
    require_capture_case("unset optional group", "(a)?(b)", 0, "b", [0, 1, -1, -1, 0, 1], 3);
    require_capture_case("nested capture offsets", "((ab)c)", 0, "zabc!", [1, 4, 1, 4, 1, 3], 3);
    require_compile_error_offset("unclosed group diagnostic", "(", "PCRE2 compilation failed at offset 1:");

    // Differential checks for the first C-free Goose engine slice.
    require_literal_parity("metacharacters stay literal", "a.b", "xa.by", 0, false);
    require_literal_parity("find after earlier occurrence", "aa", "zaa-aa", 4, false);
    require_literal_parity("empty literal at offset", "", "abc", 2, false);
    require_literal_parity("empty subject and pattern", "", "", 0, false);
    require_literal_parity("empty literal at end", "", "abc", 3, false);
    require_literal_parity("no match", "xyz", "abc", 0, false);
    require_literal_parity("pattern longer than remaining subject", "abcd", "abc", 0, false);
    require_literal_parity("overlapping occurrences choose first", "aba", "ababa", 0, false);
    require_literal_parity("ASCII caseless", "FOO", "xfoo!", 0, true);
    require_literal_parity("long skip before match", "needle", "haystack--needle", 0, false);
    require_literal_parity("caseless skip before match", "NEEDLE", "haystack--nEeDle", 0, true);
    require_literal_parity("bad start offset", "a", "abc", 4, false);
    require_literal_parity("negative start offset", "a", "abc", -1, false);
    var binary_literal: u8[>..] = [0xff, 'a'];
    var binary_text:    u8[>..] = ['x', 0xff, 'a', 'y'];
    require_literal_parity("arbitrary byte pattern", binary_literal, binary_text, 0, false);
    require_ascii_pattern_parity("escaped dot", "\\.", "x.y", 0, false);
    require_ascii_pattern_parity("escaped plus", "\\+", "x+y", 0, false);
    require_ascii_pattern_parity("escaped star", "\\*", "x*y", 0, false);
    require_ascii_pattern_parity("escaped braces", "\\{\\}", "x{}y", 0, false);
    require_ascii_pattern_parity("escaped brackets", "\\[x\\]", "x[x]y", 0, false);
    require_ascii_pattern_parity("escaped parentheses", "\\(x\\)", "x(x)y", 0, false);
    require_ascii_pattern_parity(
        "single-member hexadecimal character class", "literal[\\x2E]bar", "literal.bar", 0, false,
    );
    require_ascii_pattern_parity(
        "escaped closing bracket in singleton class", "literal[\\]]bar", "xliteral]bar!", 0, false,
    );
    require_ascii_pattern_parity(
        "escaped hyphen in singleton class", "literal[\\-]bar", "xliteral-bar!", 0, false,
    );
    require_ascii_pattern_parity(
        "escaped backslash in singleton class", "literal[\\\\]bar", "xliteral\\bar!", 0, false,
    );
    require_ascii_pattern_parity(
        "escaped g in singleton class", "literal[\\g]bar", "xliteralgbar!", 0, false,
    );
    require_pattern_parity_with_utf(
        "UTF braced Unicode ASCII code point", "\\N{U+0041}", "xAy", 0, false, true,
    );
    require_pattern_parity_with_utf(
        "UTF braced Unicode two-byte code point", "\\N{U+00E9}", "xéy", 0, false, true,
    );
    require_pattern_parity_with_utf(
        "UTF braced Unicode three-byte code point", "\\N{U+20AC}", "x€y", 0, false, true,
    );
    require_pattern_parity_with_utf(
        "UTF braced Unicode four-byte code point", "\\N{U+1F600}", "x😀y", 0, false, true,
    );
    var nul_subject: u8[>..] = ['x', 0, 'y'];
    require_pattern_parity_with_utf("NUL one-digit hex escape", "\\x0", nul_subject, 0, false, false);
    require_pattern_parity_with_utf("NUL two-digit hex escape", "\\x00", nul_subject, 0, false, false);
    require_pattern_parity_with_utf("NUL braced hex escape", "\\x{0}", nul_subject, 0, false, false);
    require_pattern_parity_with_utf("NUL octal escape", "\\0", nul_subject, 0, false, false);
    require_pattern_parity_with_utf("NUL three-digit octal escape", "\\000", nul_subject, 0, false, false);
    require_pattern_parity_with_utf("NUL braced octal escape", "\\o{0}", nul_subject, 0, false, false);
    require_pattern_parity_with_utf("NUL control escape", "\\c@", nul_subject, 0, false, false);
    require_pattern_parity_with_utf("UTF NUL Unicode code point", "\\N{U+0000}", nul_subject, 0, false, true);
    require_pattern_parity_with_utf(
        "UTF braced hex two-byte code point", "\\x{00E9}", "xéy", 0, false, true,
    );
    require_pattern_parity_with_utf(
        "UTF braced hex three-byte code point", "\\x{20AC}", "x€y", 0, false, true,
    );
    require_pattern_parity_with_utf(
        "UTF braced hex four-byte code point", "\\x{1F600}", "x😀y", 0, false, true,
    );
    require_pattern_parity_with_utf(
        "UTF braced hex first non-ASCII code point", "\\x{100}", "xĀy", 0, false, true,
    );
    require_pattern_parity_with_utf(
        "UTF mixed raw and braced hex code points", "caf\\x{E9} \\x{20AC}", "café €", 0, false, true,
    );
    require_ascii_pattern_parity("noncapturing literal wrapper", "(?:foo)", "xfoo!", 0, false);
    require_ascii_pattern_parity("nested noncapturing literal wrappers", "pre(?:(?:fix))", "prefix!", 0, false);
    require_ascii_pattern_parity(
        "bracketed comment between literal fragments", "left(?#ignored)right", "xleftright!", 0, false,
    );
    require_pattern_parity_with_utf(
        "leading inline caseless byte-mode literal", "(?i)foo", "xFOO!", 0, false, false,
    );
    require_pattern_parity_with_utf(
        "whole-pattern scoped caseless byte-mode literal", "(?i:foo)", "xFOO!", 0, false, false,
    );
    require_pattern_parity_with_utf(
        "leading case reset disables external byte caseless flag", "(?-i)foo", "xFOO!", 0, true, false,
    );
    require_pattern_parity_with_utf(
        "leading option set then unset disables external byte caseless flag", "(?i-i)foo", "xFOO!", 0, true, false,
    );
    require_pattern_parity_with_utf(
        "leading case reset keeps lowercase byte literal", "(?-i)foo", "xfoo!", 0, true, false,
    );
    require_pattern_parity_with_utf(
        "leading option set then unset keeps lowercase byte literal", "(?i-i)foo", "xfoo!", 0, true, false,
    );
    require_pattern_parity_with_utf(
        "leading case reset disables external UTF caseless flag", "(?-i)foo", "xFOO!", 0, true, true,
    );
    require_pattern_parity_with_utf(
        "leading option set then unset disables external UTF caseless flag", "(?i-i)foo", "xFOO!", 0, true, true,
    );
    require_ascii_pattern_parity("escaped alternation", "\\|", "x|y", 0, false);
    require_ascii_pattern_parity("escaped backslash", "\\\\", "x\\y", 0, false);
    require_ascii_pattern_parity("escaped tab", "\\t", "x\ty", 0, false);
    var bell_subject:                 u8[>..] = ['x', 0x07, 'y'];
    var escape_subject:               u8[>..] = ['x', 0x1b, 'y'];
    var form_feed_subject:            u8[>..] = ['x', 0x0c, 'y'];
    var carriage_subject:             u8[>..] = ['x', 0x0d, 'y'];
    var control_a_subject:            u8[>..] = ['x', 0x01, 'y'];
    var control_z_subject:            u8[>..] = ['x', 0x1a, 'y'];
    var control_open_bracket_subject: u8[>..] = ['x', 0x1b, 'y'];
    var control_underscore_subject:   u8[>..] = ['x', 0x1f, 'y'];
    var control_bang_subject:         u8[>..] = ['x', 'a', 'y'];
    var control_tilde_subject:        u8[>..] = ['x', '>', 'y'];
    var short_hex_subject:            u8[>..] = ['x', 0x04, 'y'];
    var short_hex_suffix_subject:     u8[>..] = ['x', 0x04, 'g', 'y'];
    var control_hex_subject:          u8[>..] = ['x', 0x1f, 'y'];
    var newline_hex_subject:          u8[>..] = ['x', '\n', 'y'];
    var singleton_backspace_subject:  u8[>..] = ['x', 0x08, 'y'];
    var quoted_control_subject:       u8[>..] = ['x', 0x01, 'y'];
    var quoted_del_subject:           u8[>..] = ['x', 0x7f, 'y'];
    var quoted_control_pattern:       u8[>..] = [0x5c, 'Q', 0x01, 0x5c, 'E'];
    var quoted_del_pattern:           u8[>..] = [0x5c, 'Q', 0x7f, 0x5c, 'E'];
    var quoted_nul_pattern:           u8[>..] = [0x5c, 'Q', 0, 0x5c, 'E'];
    var quoted_non_ascii_pattern:     u8[>..] = [0x5c, 'Q', 0x80, 0x5c, 'E'];
    require_ascii_pattern_parity(
        "singleton class backspace", "[\\b]", singleton_backspace_subject, 0, false,
    );
    require_ascii_pattern_parity("singleton class bell", "[\\a]", bell_subject, 0, false);
    require_ascii_pattern_parity("singleton class escape", "[\\e]", escape_subject, 0, false);
    require_ascii_pattern_parity("singleton class form feed", "[\\f]", form_feed_subject, 0, false);
    require_ascii_pattern_parity("singleton class newline", "[\\n]", newline_hex_subject, 0, false);
    require_ascii_pattern_parity("singleton class carriage return", "[\\r]", carriage_subject, 0, false);
    require_ascii_pattern_parity("singleton class tab", "[\\t]", "x\ty", 0, false);
    require_ascii_pattern_parity("escaped bell", "\\a", bell_subject, 0, false);
    require_ascii_pattern_parity("escaped escape", "\\e", escape_subject, 0, false);
    require_ascii_pattern_parity("escaped form feed", "\\f", form_feed_subject, 0, false);
    require_ascii_pattern_parity("escaped carriage return", "\\r", carriage_subject, 0, false);
    require_ascii_pattern_parity("control escape uppercase A", "\\cA", control_a_subject, 0, false);
    require_ascii_pattern_parity("control escape lowercase a", "\\ca", control_a_subject, 0, false);
    require_ascii_pattern_parity("control escape uppercase Z", "\\cZ", control_z_subject, 0, false);
    require_ascii_pattern_parity("control escape opening bracket", "\\c[", control_open_bracket_subject, 0, false);
    require_ascii_pattern_parity("control escape underscore", "\\c_", control_underscore_subject, 0, false);
    require_ascii_pattern_parity("control escape bang", "\\c!", control_bang_subject, 0, false);
    require_ascii_pattern_parity("control escape tilde", "\\c~", control_tilde_subject, 0, false);
    require_ascii_pattern_parity("escaped newline", "\\n", newline_hex_subject, 0, false);
    require_ascii_pattern_parity("one-digit hex", "\\x4", short_hex_subject, 0, false);
    require_ascii_pattern_parity("one-digit hex before non-hex", "\\x4g", short_hex_suffix_subject, 0, false);
    require_ascii_pattern_parity("two-digit control hex", "\\x1f", control_hex_subject, 0, false);
    require_ascii_pattern_parity("braced control hex", "\\x{1F}", control_hex_subject, 0, false);
    require_ascii_pattern_parity("two-digit newline hex", "\\x0A", newline_hex_subject, 0, false);
    require_ascii_pattern_parity("braced newline hex", "\\x{A}", newline_hex_subject, 0, false);
    require_ascii_pattern_parity("braced octal control A", "\\o{1}", control_a_subject, 0, false);
    require_ascii_pattern_parity("braced octal newline", "\\o{12}", newline_hex_subject, 0, false);
    require_ascii_pattern_parity("braced octal control maximum", "\\o{37}", control_underscore_subject, 0, false);
    require_ascii_pattern_parity("leading-zero octal control A", "\\07", bell_subject, 0, false);
    require_ascii_pattern_parity("three-digit leading-zero octal control maximum", "\\037", control_underscore_subject, 0, false);
    require_ascii_pattern_parity("two-digit octal tab", "\\11", "x\ty", 0, false);
    require_ascii_pattern_parity("two-digit octal newline", "\\12", newline_hex_subject, 0, false);
    require_ascii_pattern_parity("three-digit octal DEL", "\\177", quoted_del_subject, 0, false);
    require_ascii_pattern_parity("DEL hex escape", "\\x7F", quoted_del_subject, 0, false);
    require_ascii_pattern_parity("braced DEL hex escape", "\\x{7F}", quoted_del_subject, 0, false);
    require_ascii_pattern_parity("braced octal DEL escape", "\\o{177}", quoted_del_subject, 0, false);
    require_ascii_pattern_parity("quoted control byte", quoted_control_pattern, quoted_control_subject, 0, false);
    require_ascii_pattern_parity("quoted DEL byte", quoted_del_pattern, quoted_del_subject, 0, false);
    require_ascii_pattern_parity("control escape DEL", "\\c?", quoted_del_subject, 0, false);
    require_ascii_pattern_parity("unterminated quote to pattern end", "\\Qliteral.bar", "literal.bar", 0, false);
    require_ascii_pattern_parity("hex uppercase", "\\x41", "xAy", 0, false);
    require_ascii_pattern_parity("hex lowercase", "\\x2e", "x.y", 0, false);
    require_ascii_pattern_parity("hex and raw literal", "literal\\x2Ebar", "literal.bar", 0, false);
    require_ascii_pattern_parity("braced hex", "\\x{41}", "xAy", 0, false);
    require_ascii_pattern_parity("braced hex and raw literal", "literal\\x{2E}bar", "literal.bar", 0, false);
    require_ascii_pattern_parity("braced octal", "\\o{056}", "x.y", 0, false);
    require_ascii_pattern_parity("braced octal and raw literal", "literal\\o{056}bar", "literal.bar", 0, false);
    require_ascii_pattern_parity("hex caseless", "\\x41", "xay", 0, true);
    require_ascii_pattern_parity("start offset", "\\.", "x.x.", 2, false);
    require_ascii_pattern_parity("no match", "\\.", "xyz", 0, false);
    require_ascii_pattern_parity("bad start offset", "\\.", "x.y", 4, false);
    require_compiled_literal_reuse();
    require_literal_close_and_slot_limit();

    // The CLI may bypass native PCRE2 only for the tested ASCII literal subset.
    require_plain_literal_support("plain word", "foo", true);
    require_plain_literal_support("hyphen", "alpha-beta", true);
    require_plain_literal_support("punctuation and spaces", "one:two;three, four", true);
    require_plain_literal_support("path and URL punctuation", "path/to_file#tag=100%@host", true);
    require_plain_literal_support("leading dash", "-starts-with-dash", true);
    require_plain_literal_support("ampersand", "a&b", true);
    require_plain_literal_support("equals", "a=b", true);
    require_plain_literal_support("apostrophe", "quoted's", true);
    require_plain_literal_support("escaped dot literal", "\\.", true);
    require_plain_literal_support("escaped plus literal", "\\+", true);
    require_plain_literal_support("escaped backslash literal", "\\\\", true);
    require_plain_literal_support("escaped newline", "\\n", true);
    require_plain_literal_support("ASCII hex escape", "\\x41", true);
    require_plain_literal_support("mixed hex and raw ASCII", "literal\\x2Ebar", true);
    require_plain_literal_support("braced hex escape", "\\x{41}", true);
    require_plain_literal_support("braced hex blanks and leading zeroes", "\\x{ 0041 }", true);
    require_plain_literal_support("mixed braced hex and raw ASCII", "literal\\x{2E}bar", true);
    require_plain_literal_support("braced octal escape", "\\o{056}", true);
    require_plain_literal_support("braced octal control A", "\\o{1}", true);
    require_plain_literal_support("braced octal newline", "\\o{12}", true);
    require_plain_literal_support("braced octal control maximum", "\\o{37}", true);
    require_plain_literal_support("leading-zero octal control A", "\\07", true);
    require_plain_literal_support("three-digit leading-zero octal control maximum", "\\037", true);
    require_plain_literal_support("two-digit octal tab", "\\11", true);
    require_plain_literal_support("two-digit octal newline", "\\12", true);
    require_plain_literal_support("three-digit octal DEL", "\\177", true);
    require_plain_literal_support("quoted control byte", quoted_control_pattern, true);
    require_plain_literal_support("quoted DEL byte", quoted_del_pattern, true);
    require_plain_literal_support("braced octal blanks and leading zeroes", "\\o{ 0040 }", true);
    require_plain_literal_support("mixed braced octal and raw ASCII", "literal\\o{056}bar", true);
    require_plain_literal_support("character class escape", "\\d", false);
    require_plain_literal_support("non-ASCII hexadecimal singleton class remains fallback", "literal[\\xFF]bar", false);
    require_plain_literal_support("escaped closing bracket singleton class", "literal[\\]]bar", true);
    require_plain_literal_support("escaped hyphen singleton class", "literal[\\-]bar", true);
    require_plain_literal_support("escaped backslash singleton class", "literal[\\\\]bar", true);
    require_plain_literal_support("escaped g singleton class", "literal[\\g]bar", true);
    require_plain_literal_support("native PCRE2 k escape in singleton class remains fallback", "literal[\\k]bar", false);
    require_plain_literal_support("unknown escaped singleton class remains fallback", "[\\j]", false);
    require_plain_literal_support("character class range remains fallback", "literal[a-z]bar", false);
    require_plain_literal_support("multi-member character class remains fallback", "literal[ab]bar", false);
    require_plain_literal_support("singleton class backspace", "[\\b]", true);
    require_plain_literal_support("singleton class bell", "[\\a]", true);
    require_plain_literal_support("singleton class escape", "[\\e]", true);
    require_plain_literal_support("singleton class form feed", "[\\f]", true);
    require_plain_literal_support("singleton class newline", "[\\n]", true);
    require_plain_literal_support("singleton class carriage return", "[\\r]", true);
    require_plain_literal_support("singleton class tab", "[\\t]", true);
    require_plain_literal_support("set escape in singleton class remains fallback", "[\\d]", false);
    require_plain_literal_support("braced hex control byte", "\\x{0A}", true);
    require_plain_literal_support("UTF braced Unicode ASCII code point", "\\N{U+0041}", true);
    require_plain_literal_support("spaced Unicode code point syntax remains fallback", "\\N{ U+0041 }", false);
    require_plain_literal_support("UTF braced Unicode DEL code point", "\\N{U+007F}", true);
    require_plain_literal_support("UTF braced Unicode NUL code point", "\\N{U+0000}", true);
    require_plain_literal_support("UTF braced Unicode two-byte code point", "\\N{U+0080}", true);
    require_plain_literal_support("UTF braced Unicode three-byte code point", "\\N{U+20AC}", true);
    require_plain_literal_support("UTF braced Unicode four-byte code point", "\\N{U+1F600}", true);
    require_plain_literal_support("UTF surrogate code point remains fallback", "\\N{U+D800}", false);
    require_plain_literal_support("UTF out-of-range code point remains fallback", "\\N{U+110000}", false);
    require_plain_literal_support("malformed UTF braced Unicode code point", "\\N{U+ZZ}", false);
    require_plain_literal_support("incomplete UTF braced Unicode code point", "\\N{U+0041", false);
    require_plain_literal_support("Unicode character name remains fallback", "\\N{LATIN CAPITAL LETTER A}", false);
    require_plain_literal_support("not-newline escape remains semantic", "\\N", false);
    require_plain_literal_support_with_utf(
        "Unicode code point requires UTF mode", "\\N{U+0041}", false, false,
    );
    require_plain_literal_support_with_utf("UTF braced hex two-byte code point", "\\x{00E9}", true, true);
    require_plain_literal_support_with_utf("UTF braced hex three-byte code point", "\\x{20AC}", true, true);
    require_plain_literal_support_with_utf("UTF braced hex four-byte code point", "\\x{1F600}", true, true);
    require_plain_literal_support_with_utf("non-UTF braced hex byte 0xE9", "\\x{00E9}", false, true);
    require_plain_literal_support_with_utf("UTF braced hex NUL", "\\x{0}", true, true);
    require_plain_literal_support_with_utf("UTF braced hex surrogate remains fallback", "\\x{D800}", true, false);
    require_plain_literal_support_with_utf("UTF braced hex out of range remains fallback", "\\x{110000}", true, false);
    require_plain_literal_support("UTF braced hex non-ASCII code point", "\\x{100}", true);
    require_plain_literal_support_with_utf("braced hex non-ASCII byte requires UTF mode", "\\x{100}", false, false);
    require_plain_literal_support("malformed braced hex", "\\x{4z}", false);
    require_plain_literal_support("incomplete braced hex", "\\x{41", false);
    require_plain_literal_support("braced octal NUL", "\\o{0}", true);
    require_plain_literal_support("octal NUL", "\\0", true);
    require_plain_literal_support("three-digit octal NUL", "\\000", true);
    require_plain_literal_support("UTF braced octal U+0100 code point", "\\o{400}", true);
    require_plain_literal_support("braced octal DEL", "\\o{177}", true);
    require_plain_literal_support("UTF braced octal U+0080 code point", "\\o{200}", true);
    require_plain_literal_support("quoted NUL byte", quoted_nul_pattern, false);
    require_plain_literal_support("quoted non-ASCII byte", quoted_non_ascii_pattern, false);
    require_plain_literal_support("malformed braced octal", "\\o{128}", false);
    require_plain_literal_support("incomplete braced octal", "\\o{56", false);
    require_plain_literal_support("control-byte hex escape", "\\x0A", true);
    require_plain_literal_support("short hex escape", "\\x4", true);
    require_plain_literal_support("one-digit NUL hex escape", "\\x0", true);
    require_plain_literal_support("two-digit NUL hex escape", "\\x00", true);
    require_plain_literal_support("braced NUL hex escape", "\\x{0}", true);
    require_plain_literal_support("UTF hex U+0080 code point", "\\x80", true);
    require_plain_literal_support("DEL hex escape", "\\x7F", true);
    require_plain_literal_support("braced DEL hex escape", "\\x{7F}", true);
    require_plain_literal_support("invalid hex escape", "\\xGG", false);
    require_plain_literal_support("escaped tab", "\\t", true);
    require_plain_literal_support("escaped bell", "\\a", true);
    require_plain_literal_support("escaped escape", "\\e", true);
    require_plain_literal_support("escaped form feed", "\\f", true);
    require_plain_literal_support("escaped carriage return", "\\r", true);
    require_plain_literal_support("control escape uppercase A", "\\cA", true);
    require_plain_literal_support("control escape lowercase a", "\\ca", true);
    require_plain_literal_support("control escape uppercase Z", "\\cZ", true);
    require_plain_literal_support("control escape opening bracket", "\\c[", true);
    require_plain_literal_support("control escape underscore", "\\c_", true);
    require_plain_literal_support("control escape bang", "\\c!", true);
    require_plain_literal_support("control escape tilde", "\\c~", true);
    require_plain_literal_support("control escape NUL", "\\c@", true);
    require_plain_literal_support("control escape DEL", "\\c?", true);
    require_plain_literal_support("unterminated quote to pattern end", "\\Qliteral.bar", true);
    require_plain_literal_support("incomplete control escape remains fallback", "\\c", false);
    require_plain_literal_support("single-digit backreference remains fallback", "\\1", false);
    require_plain_literal_support("dot operator", ".", false);
    require_plain_literal_support("start anchor", "^", false);
    require_plain_literal_support("end anchor", "$", false);
    require_plain_literal_support("star quantifier", "*", false);
    require_plain_literal_support("plus quantifier", "+", false);
    require_plain_literal_support("optional quantifier", "?", false);
    require_plain_literal_support("open repetition", "{", false);
    require_plain_literal_support("close repetition", "}", false);
    require_plain_literal_support("open character class", "[", false);
    require_plain_literal_support("close character class", "]", false);
    require_plain_literal_support("open group", "(", false);
    require_plain_literal_support("close group", ")", false);
    require_plain_literal_support("noncapturing literal wrapper", "(?:literal)", true);
    require_plain_literal_support("nested noncapturing literal wrappers", "pre(?:(?:fix))", true);
    require_plain_literal_support("bracketed comment between literal fragments", "left(?#ignored)right", true);
    require_plain_literal_support("unterminated bracketed comment remains native", "left(?#ignored", false);
    require_plain_literal_support("non-ASCII bracketed comment remains native", "left(?#é)right", false);
    require_plain_literal_support("regex operator after bracketed comment remains native", "left(?#note)right+", false);
    require_plain_literal_support_with_utf(
        "leading inline caseless UTF stays native", "(?i)foo", true, false,
    );
    require_plain_literal_support_with_utf(
        "leading inline caseless escaped high byte stays native", "(?i)\\xE9", false, false,
    );
    require_plain_literal_support_with_utf(
        "whole-pattern scoped caseless byte-mode literal", "(?i:literal)", false, true,
    );
    require_plain_literal_support_with_utf(
        "whole-pattern scoped caseless UTF stays native", "(?i:literal)", true, false,
    );
    require_plain_literal_support_with_utf(
        "partial scoped caseless byte stays native", "prefix(?i:literal)", false, false,
    );
    require_plain_literal_support_with_utf(
        "leading global case reset byte literal", "(?-i)literal", false, true,
    );
    require_plain_literal_support_with_utf(
        "leading option set then unset byte literal", "(?i-i)literal", false, true,
    );
    require_plain_literal_support_with_utf(
        "leading global case reset UTF literal", "(?-i)literal", true, true,
    );
    require_plain_literal_support_with_utf(
        "leading option set then unset UTF literal", "(?i-i)literal", true, true,
    );
    require_plain_literal_support_with_utf(
        "leading option set then unset followed by re-enable remains native",
        "(?i-i)literal(?i)", false, false,
    );
    require_plain_literal_support_with_utf(
        "combined case reset and re-enable stays native", "(?-i)literal(?i)", false, false,
    );
    require_plain_literal_support("capturing group remains fallback", "(literal)", false);
    require_plain_literal_support("lookahead remains fallback", "(?=literal)literal", false);
    require_plain_literal_support("scoped options remain fallback", "(?i:literal)", false);
    require_plain_literal_support("unclosed noncapturing group", "(?:literal", false);
    require_plain_literal_support("unmatched close group", "literal)", false);
    require_plain_literal_support("alternation", "|", false);
    require_plain_literal_support("escape", "\\", false);
    require_plain_literal_support("empty pattern", "", false);
    require_plain_literal_support("tab control byte", "\t", false);
    require_plain_literal_support("newline control byte", "\n", false);
    require_plain_literal_support("non-ASCII UTF-8", "é", false);
    var invalid_pattern_byte: u8[1] = [0xff];
    require_plain_literal_support("invalid UTF-8 byte", invalid_pattern_byte, false);
    var max_literal: u8[>..] = [];
    for _ in 1024 { max_literal.push('x'); }
    require_plain_literal_support("maximum supported length", max_literal, true);
    max_literal.push('x');
    require_plain_literal_support("over maximum supported length", max_literal, false);

    print("PCRE2 Goose API probe passed (234 semantic cases).\n");
    report_literal_matcher_timing("no-match 55-byte line", "needle",
        "row-000001 haystack is a short input without any target", 0, -1, -1);
    report_literal_matcher_timing("late-match 42-byte line", "needle",
        "row-000001 haystack with the target needle", 1, 36, 42);
}
