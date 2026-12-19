import std;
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
    require_literal_parity("bad start offset", "a", "abc", 4, false);
    require_literal_parity("negative start offset", "a", "abc", -1, false);
    var binary_literal: u8[>..] = [0xff, 'a'];
    var binary_text:    u8[>..] = ['x', 0xff, 'a', 'y'];
    require_literal_parity("arbitrary byte pattern", binary_literal, binary_text, 0, false);
    require_compiled_literal_reuse();
    require_literal_close_and_slot_limit();

    print("PCRE2 Goose API probe passed (39 semantic cases).\n");
}
