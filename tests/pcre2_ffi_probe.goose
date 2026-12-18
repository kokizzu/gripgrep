import std;
import .pcre2;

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
    var direct_error_code: i32 = 0;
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

    var api_error_code: i32 = 0;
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
    print("PCRE2 Goose FFI probe passed.\n");
}
