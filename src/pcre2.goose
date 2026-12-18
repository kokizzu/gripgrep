namespace pcre2;

import std;
import ffi;

// The build script selects these constants in private source variants. The
// ordinary executable has no eager PCRE2 imports; helpers bind one soname.
const PCRE2_HELPER = false;
const PCRE2_TARGET_64 = true;
const PCRE2_MATCHER_SLOTS = 256;

const PCRE2_CASELESS = 0x00000008;
const PCRE2_DOTALL = 0x00000020;
const PCRE2_MULTILINE = 0x00000400;
const PCRE2_UCP = 0x00020000;
const PCRE2_UTF = 0x00080000;
const PCRE2_LITERAL = 0x02000000;
const PCRE2_NEWLINE_ANYCRLF = 5;
const PCRE2_INFO_CAPTURECOUNT = 4;
const PCRE2_CONFIG_JIT = 1;
const PCRE2_CONFIG_VERSION = 11;
const PCRE2_ERROR_NOMATCH = -1;
const PCRE2_ERROR_BADOPTION = -34;

var PCRE2_CODES: u64[256] = [0; 256];
var PCRE2_MATCH_DATA: u64[256] = [0; 256];
var PCRE2_CAPTURE_COUNTS: u32[256] = [0; 256];
// A zeroed pthread_mutex_t is PTHREAD_MUTEX_INITIALIZER on the supported
// Linux/glibc targets. Only slot allocation and release need this lock.
var PCRE2_MATCHER_MUTEX: u8[40] = [0; 40];
var PCRE2_EMPTY_BYTE: u8[1] = [0];

extern "libc.so.6" {
    fn pcre2_sysconf(name: i32) -> i32 = "sysconf";
    fn pcre2_mutex_lock(mutex: u8[40]&) -> i32 = "pthread_mutex_lock";
    fn pcre2_mutex_unlock(mutex: u8[40]&) -> i32 = "pthread_mutex_unlock";
}

extern "libdl.so.2" {
    fn pcre2_dlopen_64(name: u8[128]&, flags: i32) -> u64 = "dlopen";
    fn pcre2_dlsym_64(handle: u64, name: u8[128]&) -> u64 = "dlsym";
    fn pcre2_dlclose_64(handle: u64) -> i32 = "dlclose";
}
extern "libdl.so.2" {
    fn pcre2_dlopen_32(name: u8[128]&, flags: i32) -> u32 = "dlopen";
    fn pcre2_dlsym_32(handle: u32, name: u8[128]&) -> u32 = "dlsym";
    fn pcre2_dlclose_32(handle: u32) -> i32 = "dlclose";
}

extern "libpcre2-8.so.0" {
    fn pcre2_compile_64(pattern: const u8&, length: u64, options: u32, error_code: i32&, error_offset: u64&, context: u64) -> u64 = "pcre2_compile_8";
    fn pcre2_code_free_64(code: u64) = "pcre2_code_free_8";
    fn pcre2_error_message_64(error_code: i32, output: u8[256]&, length: u64) -> i32 = "pcre2_get_error_message_8";
    fn pcre2_config_version_64(what: u32, output: u8[64]&) -> i32 = "pcre2_config_8";
    fn pcre2_config_jit_64(what: u32, output: i32&) -> i32 = "pcre2_config_8";
    fn pcre2_compile_context_create_64(context: u64) -> u64 = "pcre2_compile_context_create_8";
    fn pcre2_compile_context_free_64(context: u64) = "pcre2_compile_context_free_8";
    fn pcre2_set_newline_64(context: u64, newline: u32) -> i32 = "pcre2_set_newline_8";
    fn pcre2_pattern_info_64(code: u64, what: u32, output: u32&) -> i32 = "pcre2_pattern_info_8";
    fn pcre2_match_data_create_64(code: u64, context: u64) -> u64 = "pcre2_match_data_create_from_pattern_8";
    fn pcre2_match_data_free_64(data: u64) = "pcre2_match_data_free_8";
    fn pcre2_match_64(code: u64, subject: const u8&, length: u64, start_offset: u64, options: u32, data: u64, context: u64) -> i32 = "pcre2_match_8";
    fn pcre2_ovector_64(data: u64) -> u64 = "pcre2_get_ovector_pointer_8";
}

extern "libpcre2-8.so.0" {
    fn pcre2_compile_32(pattern: const u8&, length: u32, options: u32, error_code: i32&, error_offset: u32&, context: u32) -> u32 = "pcre2_compile_8";
    fn pcre2_code_free_32(code: u32) = "pcre2_code_free_8";
    fn pcre2_error_message_32(error_code: i32, output: u8[256]&, length: u32) -> i32 = "pcre2_get_error_message_8";
    fn pcre2_config_version_32(what: u32, output: u8[64]&) -> i32 = "pcre2_config_8";
    fn pcre2_config_jit_32(what: u32, output: i32&) -> i32 = "pcre2_config_8";
    fn pcre2_compile_context_create_32(context: u32) -> u32 = "pcre2_compile_context_create_8";
    fn pcre2_compile_context_free_32(context: u32) = "pcre2_compile_context_free_8";
    fn pcre2_set_newline_32(context: u32, newline: u32) -> i32 = "pcre2_set_newline_8";
    fn pcre2_pattern_info_32(code: u32, what: u32, output: u32&) -> i32 = "pcre2_pattern_info_8";
    fn pcre2_match_data_create_32(code: u32, context: u32) -> u32 = "pcre2_match_data_create_from_pattern_8";
    fn pcre2_match_data_free_32(data: u32) = "pcre2_match_data_free_8";
    fn pcre2_match_32(code: u32, subject: const u8&, length: u32, start_offset: u32, options: u32, data: u32, context: u32) -> i32 = "pcre2_match_8";
    fn pcre2_ovector_32(data: u32) -> u32 = "pcre2_get_ovector_pointer_8";
}

fn api_compile_context_create() -> u64 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_compile_context_create_64(0); }
        else { return pcre2_compile_context_create_32(0) as u64; }
    }
    return 0;
}

fn api_compile_context_free(context: u64) {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { pcre2_compile_context_free_64(context); }
        else { pcre2_compile_context_free_32(context as u32); }
    }
}

fn api_set_newline(context: u64, newline: u32) -> i32 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_set_newline_64(context, newline); }
        else { return pcre2_set_newline_32(context as u32, newline); }
    }
    return -1;
}

fn api_compile(
    pattern: const u8&, length: i64, options: u32, error_code: i32&,
    error_offset: i64&, context: u64,
) -> u64 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 {
            var offset: u64 = 0;
            let code = pcre2_compile_64(pattern, length as u64, options, error_code, offset, context);
            error_offset = offset as i64;
            return code;
        } else {
            var offset: u32 = 0;
            let code = pcre2_compile_32(pattern, length as u32, options, error_code, offset, context as u32);
            error_offset = offset as i64;
            return code as u64;
        }
    }
    return 0;
}

fn api_code_free(code: u64) {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { pcre2_code_free_64(code); }
        else { pcre2_code_free_32(code as u32); }
    }
}

fn api_error_message(error_code: i32, output: u8[256]&, length: i64) -> i32 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_error_message_64(error_code, output, length as u64); }
        else { return pcre2_error_message_32(error_code, output, length as u32); }
    }
    return -1;
}

fn api_config_version(output: u8[64]&) -> i32 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_config_version_64(PCRE2_CONFIG_VERSION, output); }
        else { return pcre2_config_version_32(PCRE2_CONFIG_VERSION, output); }
    }
    return -1;
}

fn api_config_jit(output: i32&) -> i32 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_config_jit_64(PCRE2_CONFIG_JIT, output); }
        else { return pcre2_config_jit_32(PCRE2_CONFIG_JIT, output); }
    }
    return -1;
}

fn api_pattern_info(code: u64, capture_count: u32&) -> i32 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_pattern_info_64(code, PCRE2_INFO_CAPTURECOUNT, capture_count); }
        else { return pcre2_pattern_info_32(code as u32, PCRE2_INFO_CAPTURECOUNT, capture_count); }
    }
    return -1;
}

fn api_match_data_create(code: u64) -> u64 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_match_data_create_64(code, 0); }
        else { return pcre2_match_data_create_32(code as u32, 0) as u64; }
    }
    return 0;
}

fn api_match_data_free(data: u64) {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { pcre2_match_data_free_64(data); }
        else { pcre2_match_data_free_32(data as u32); }
    }
}

fn api_match(code: u64, subject: const u8&, length: i64, start: i64, data: u64) -> i32 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 {
            return pcre2_match_64(code, subject, length as u64, start as u64, 0, data, 0);
        } else {
            return pcre2_match_32(code as u32, subject, length as u32, start as u32, 0, data as u32, 0);
        }
    }
    return PCRE2_ERROR_BADOPTION;
}

fn api_ovector(data: u64) -> u64 {
    const if PCRE2_HELPER {
        const if PCRE2_TARGET_64 { return pcre2_ovector_64(data); }
        else { return pcre2_ovector_32(data as u32) as u64; }
    }
    return 0;
}

fn append_c_name(name: const u8[:], output: u8[128]&) -> bool {
    if name.len <= 0 || name.len >= output.len { return false; }
    for index in output.len { output[index] = 0; }
    for index in name.len { output[index] = name[index]; }
    return true;
}

fn api_dlopen(name: u8[128]&) -> u64 {
    const if PCRE2_TARGET_64 { return pcre2_dlopen_64(name, 2); }
    else { return pcre2_dlopen_32(name, 2) as u64; }
}

fn api_dlsym(handle: u64, name: u8[128]&) -> u64 {
    const if PCRE2_TARGET_64 { return pcre2_dlsym_64(handle, name); }
    else { return pcre2_dlsym_32(handle as u32, name) as u64; }
}

fn api_dlclose(handle: u64) {
    const if PCRE2_TARGET_64 { pcre2_dlclose_64(handle); }
    else { pcre2_dlclose_32(handle as u32); }
}

fn has_symbol(handle: u64, name: const u8[:]) -> bool {
    var native_name: u8[128] = [0; 128];
    if !append_c_name(name, native_name) { return false; }
    return api_dlsym(handle, native_name) != 0;
}

fn probe_library(name: const u8[:]) -> bool {
    var native_name: u8[128] = [0; 128];
    if !append_c_name(name, native_name) { return false; }
    let handle = api_dlopen(native_name);
    if handle == 0 { return false; }
    let complete = has_symbol(handle, "pcre2_compile_8")
        && has_symbol(handle, "pcre2_code_free_8")
        && has_symbol(handle, "pcre2_get_error_message_8")
        && has_symbol(handle, "pcre2_config_8")
        && has_symbol(handle, "pcre2_compile_context_create_8")
        && has_symbol(handle, "pcre2_compile_context_free_8")
        && has_symbol(handle, "pcre2_set_newline_8")
        && has_symbol(handle, "pcre2_pattern_info_8")
        && has_symbol(handle, "pcre2_match_data_create_from_pattern_8")
        && has_symbol(handle, "pcre2_match_data_free_8")
        && has_symbol(handle, "pcre2_match_8")
        && has_symbol(handle, "pcre2_get_ovector_pointer_8");
    api_dlclose(handle);
    return complete;
}

fn runtime_available() -> bool {
    if probe_library("libpcre2-8.so.0") { return true; }
    return probe_library("libpcre2-8.so");
}

fn write_error(output: u8[1024]&, message: const u8[:]) {
    for index in output.len { output[index] = 0; }
    if output.len <= 1 { return; }
    let length = min(message.len, output.len - 1);
    for index in length { output[index] = message[index]; }
}

fn report_error(output: u8[1024]&, message: const u8[:]) -> i64 {
    write_error(output, message);
    return 0;
}

fn available() -> i64 {
    const if PCRE2_HELPER { return 1; }
    else { return if runtime_available() { 1 } else { 0 }; }
}

fn helper_mode() -> bool {
    const if PCRE2_HELPER { return true; }
    else { return false; }
}

fn version(output: u8[512]&, capacity: i64) -> i64 {
    if capacity <= 0 || capacity > output.len { return 0; }
    const if PCRE2_HELPER {
        var version_buffer: u8[64] = [0; 64];
        var jit_available: i32 = 0;
        if api_config_version(version_buffer) < 0 || api_config_jit(jit_available) < 0 { return 0; }
        var version_length = 0;
        while version_length < version_buffer.len && version_buffer[version_length] != 0
            && version_buffer[version_length] != ' ' { version_length += 1; }
        var result: u8[>..] = [];
        result.append("PCRE2 ");
        result.append(version_buffer[..version_length]);
        result.append(" is available (JIT is ");
        result.append(if jit_available != 0 { "available" } else { "not available" });
        result.append(")\n");
        if result.len >= capacity { return 0; }
        for index in result.len { output[index] = result[index]; }
        return result.len;
    }
    return 0;
}

fn compile(pattern: const u8[:], flags: i64, error_output: u8[1024]&) -> i64 {
    for index in error_output.len { error_output[index] = 0; }
    const if !PCRE2_HELPER {
        return report_error(error_output, "PCRE2 is not available in this build of grip/gg");
    }

    var options: u32 = 0;
    if flags & 1 != 0 { options |= PCRE2_CASELESS; }
    if flags & 2 != 0 { options |= PCRE2_MULTILINE; }
    if flags & 4 != 0 { options |= PCRE2_DOTALL; }
    if flags & 8 != 0 { options |= PCRE2_UTF; }
    if flags & 16 != 0 { options |= PCRE2_UCP; }
    if flags & 64 != 0 { options |= PCRE2_LITERAL; }

    let context = api_compile_context_create();
    if context == 0 { return report_error(error_output, "could not allocate PCRE2 compile context"); }
    if flags & 32 != 0 && api_set_newline(context, PCRE2_NEWLINE_ANYCRLF) != 0 {
        api_compile_context_free(context);
        return report_error(error_output, "could not configure PCRE2 CRLF mode");
    }

    var error_code: i32 = 0;
    var error_offset: i64 = 0;
    let code = if pattern.len == 0 {
        api_compile(PCRE2_EMPTY_BYTE[0], pattern.len, options, error_code, error_offset, context)
    } else {
        api_compile(pattern[0], pattern.len, options, error_code, error_offset, context)
    };
    api_compile_context_free(context);
    if code == 0 {
        var message: u8[256] = [0; 256];
        let message_status = api_error_message(error_code, message, 256);
        var message_length = 0;
        while message_length < message.len && message[message_length] != 0 { message_length += 1; }
        var error: u8[>..] = [];
        error.append("PCRE2 compilation failed at offset ");
        format_int(error, error_offset);
        if message_status >= 0 && message_length > 0 {
            error.append(": ");
            error.append(message[..message_length]);
        }
        return report_error(error_output, error);
    }

    let match_data = api_match_data_create(code);
    var capture_count: u32 = 0;
    if match_data == 0 || api_pattern_info(code, capture_count) != 0 {
        if match_data != 0 { api_match_data_free(match_data); }
        api_code_free(code);
        return report_error(error_output, "could not initialize PCRE2 matcher");
    }

    pcre2_mutex_lock(PCRE2_MATCHER_MUTEX);
    for index in PCRE2_MATCHER_SLOTS {
        if PCRE2_CODES[index] == 0 {
            PCRE2_CODES[index] = code;
            PCRE2_MATCH_DATA[index] = match_data;
            PCRE2_CAPTURE_COUNTS[index] = capture_count;
            pcre2_mutex_unlock(PCRE2_MATCHER_MUTEX);
            return index + 1;
        }
    }
    pcre2_mutex_unlock(PCRE2_MATCHER_MUTEX);
    api_match_data_free(match_data);
    api_code_free(code);
    return report_error(error_output, "could not allocate PCRE2 matcher");
}

fn matcher_for(handle: i64, code: u64&, data: u64&, capture_count: u32&) -> bool {
    if handle <= 0 || handle > PCRE2_MATCHER_SLOTS { return false; }
    let index = handle - 1;
    code = PCRE2_CODES[index];
    data = PCRE2_MATCH_DATA[index];
    capture_count = PCRE2_CAPTURE_COUNTS[index];
    return code != 0 && data != 0;
}

fn read_offset(ovector: u64, item: i64) -> i64 {
    let width = if pcre2_sysconf(106) == 32 { 4 } else { 8 };
    let bytes = ffi::bytes(ovector + (item * width) as u64, width);
    if bytes.len != width { return -1; }
    var value: u64 = 0;
    var is_unset = true;
    for index in width {
        if bytes[index] != 255 { is_unset = false; }
        value |= (bytes[index] as u64) << (index * 8);
    }
    if is_unset || value > 9223372036854775807 { return -1; }
    return value as i64;
}

fn match_once(handle: i64, text: const u8[:], start_offset: i64, ovector: u64&) -> i32 {
    var code: u64 = 0;
    var data: u64 = 0;
    var capture_count: u32 = 0;
    if !matcher_for(handle, code, data, capture_count)
        || start_offset < 0 || start_offset > text.len {
        return PCRE2_ERROR_BADOPTION;
    }
    let result = if text.len == 0 {
        api_match(code, PCRE2_EMPTY_BYTE[0], text.len, start_offset, data)
    } else {
        api_match(code, text[0], text.len, start_offset, data)
    };
    if result >= 0 { ovector = api_ovector(data); }
    return result;
}

fn find(handle: i64, text: const u8[:], start_offset: i64, output: i64[2]&) -> i64 {
    output[0] = -1;
    output[1] = -1;
    var ovector: u64 = 0;
    let result = match_once(handle, text, start_offset, ovector);
    if result == PCRE2_ERROR_NOMATCH { return 0; }
    if result < 0 || ovector == 0 { return result; }
    output[0] = read_offset(ovector, 0);
    output[1] = read_offset(ovector, 1);
    return 1;
}

fn captures(handle: i64, text: const u8[:], slots: i64[>..]&) -> i64 {
    var capture_count: u32 = 0;
    var code: u64 = 0;
    var data: u64 = 0;
    if !matcher_for(handle, code, data, capture_count) { return 0; }
    var ovector: u64 = 0;
    let result = match_once(handle, text, 0, ovector);
    if result < 0 || ovector == 0 { return 0; }
    let count = capture_count as i64 + 1;
    for group in count {
        slots.push(read_offset(ovector, group * 2));
        slots.push(read_offset(ovector, group * 2 + 1));
    }
    return count;
}

fn close(handle: i64) {
    if handle <= 0 || handle > PCRE2_MATCHER_SLOTS { return; }
    let index = handle - 1;
    pcre2_mutex_lock(PCRE2_MATCHER_MUTEX);
    let code = PCRE2_CODES[index];
    let data = PCRE2_MATCH_DATA[index];
    PCRE2_CODES[index] = 0;
    PCRE2_MATCH_DATA[index] = 0;
    PCRE2_CAPTURE_COUNTS[index] = 0;
    pcre2_mutex_unlock(PCRE2_MATCHER_MUTEX);
    if data != 0 { api_match_data_free(data); }
    if code != 0 { api_code_free(code); }
}
