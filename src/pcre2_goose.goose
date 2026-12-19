namespace pcre2_goose;

import std;

const ERROR_BADOPTION = -34;
const MATCHER_SLOTS = 256;
const MAX_LITERAL_PATTERN = 1024;

var LITERAL_PATTERNS: u8[262144] = [0; 262144];
var LITERAL_LENGTHS:  i64[256]   = [0; 256];
var LITERAL_CASELESS: u8[256]    = [0; 256];
var LITERAL_USED:     u8[256]    = [0; 256];

fn ascii_lower(value: u8) -> u8 {
    if value >= 'A' && value <= 'Z' { return (value as i64 + 32) as u8; }
    return value;
}

fn regex_metacharacter(value: u8) -> bool {
    return value == '.' || value == '^' || value == '$' || value == '*'
        || value == '+' || value == '?' || value == '{' || value == '}'
        || value == '[' || value == ']' || value == '(' || value == ')'
        || value == '|' || value == '\\';
}

fn ascii_hex_value(value: u8) -> i64 {
    if value >= '0' && value <= '9' { return value as i64 - '0'; }
    if value >= 'a' && value <= 'f' { return value as i64 - 'a' + 10; }
    if value >= 'A' && value <= 'F' { return value as i64 - 'A' + 10; }
    return -1;
}

// Decodes the Rust reference parser's ASCII literal subset: escaped PCRE2
// metacharacters and exactly two hexadecimal digits after \x. Incomplete,
// non-ASCII, control-byte, and semantic escapes remain on native PCRE2.
fn decode_ascii_literal_pattern(pattern: const u8[:], output: u8[MAX_LITERAL_PATTERN]&) -> i64 {
    if pattern.len == 0 || pattern.len > MAX_LITERAL_PATTERN * 4 { return 0; }
    var input_index = 0;
    var output_length = 0;
    while input_index < pattern.len {
        if output_length >= MAX_LITERAL_PATTERN { return 0; }
        let value = pattern[input_index];
        if value == '\\' {
            if input_index + 1 >= pattern.len { return 0; }
            let escaped = pattern[input_index + 1];
            if escaped == 'x' {
                if input_index + 3 >= pattern.len { return 0; }
                let high = ascii_hex_value(pattern[input_index + 2]);
                let low = ascii_hex_value(pattern[input_index + 3]);
                if high < 0 || low < 0 { return 0; }
                let decoded = high * 16 + low;
                if decoded < 0x20 || decoded > 0x7e { return 0; }
                output[output_length] = decoded as u8;
                output_length += 1;
                input_index += 4;
                continue;
            }
            if !regex_metacharacter(escaped) { return 0; }
            output[output_length] = escaped;
            output_length += 1;
            input_index += 2;
        } else {
            if value < 0x20 || value > 0x7e || regex_metacharacter(value) { return 0; }
            output[output_length] = value;
            output_length += 1;
            input_index += 1;
        }
    }
    return output_length;
}

// Returns whether a PCRE2 pattern can be decoded to one printable ASCII
// literal without interpreting regex operators.
fn supports_plain_literal(pattern: const u8[:]) -> bool {
    var decoded: u8[MAX_LITERAL_PATTERN] = [0; MAX_LITERAL_PATTERN];
    return decode_ascii_literal_pattern(pattern, decoded) > 0;
}

// Searches a byte subject for the first occurrence of a literal PCRE2 pattern.
// The optional caseless mode uses PCRE2's default ASCII byte folding.
fn find_literal(
    pattern:  const u8[:], text: const u8[:], start_offset: i64,
    caseless: bool, output: i64[2]&,
) -> i64 {
    output[0] = -1;
    output[1] = -1;
    if start_offset < 0 || start_offset > text.len { return ERROR_BADOPTION; }

    var candidate = start_offset;
    let last_candidate = text.len - pattern.len;
    while candidate <= last_candidate {
        var matched = true;
        for index in pattern.len {
            let pattern_byte = if caseless { ascii_lower(pattern[index]) } else { pattern[index] };
            let text_byte = if caseless { ascii_lower(text[candidate + index]) } else { text[candidate + index] };
            if pattern_byte != text_byte {
                matched = false;
                break;
            }
        }
        if matched {
            output[0] = candidate;
            output[1] = candidate + pattern.len;
            return 1;
        }
        candidate += 1;
    }
    return 0;
}

// Compiles a byte-exact literal into a reusable immutable matcher slot.
// A zero handle means the pattern exceeds this first slice's bounded storage.
fn compile_literal(pattern: const u8[:], caseless: bool) -> i64 {
    if pattern.len > MAX_LITERAL_PATTERN { return 0; }
    for index in MATCHER_SLOTS {
        if LITERAL_USED[index] != 0 { continue; }
        let base = index * MAX_LITERAL_PATTERN;
        for offset in pattern.len { LITERAL_PATTERNS[base + offset] = pattern[offset]; }
        LITERAL_LENGTHS[index] = pattern.len;
        LITERAL_CASELESS[index] = if caseless { 1 } else { 0 };
        LITERAL_USED[index] = 1;
        return index + 1;
    }
    return 0;
}

// Compiles the supported ASCII literal-regex subset into a reusable matcher.
fn compile_ascii_literal_pattern(pattern: const u8[:], caseless: bool) -> i64 {
    var decoded: u8[MAX_LITERAL_PATTERN] = [0; MAX_LITERAL_PATTERN];
    let length = decode_ascii_literal_pattern(pattern, decoded);
    if length <= 0 { return 0; }
    return compile_literal(decoded[..length], caseless);
}

// Finds the first match with PCRE2-compatible byte offsets.
fn find(handle: i64, text: const u8[:], start_offset: i64, output: i64[2]&) -> i64 {
    output[0] = -1;
    output[1] = -1;
    if handle <= 0 || handle > MATCHER_SLOTS { return ERROR_BADOPTION; }
    let index = handle - 1;
    if LITERAL_USED[index] == 0 { return ERROR_BADOPTION; }
    let length = LITERAL_LENGTHS[index];
    let base = index * MAX_LITERAL_PATTERN;
    return find_literal(LITERAL_PATTERNS[base..base + length], text, start_offset,
        LITERAL_CASELESS[index] != 0, output);
}

// Releases a matcher slot. Call only after all searches using the handle end.
fn close(handle: i64) {
    if handle <= 0 || handle > MATCHER_SLOTS { return; }
    let index = handle - 1;
    if LITERAL_USED[index] == 0 { return; }
    let base = index * MAX_LITERAL_PATTERN;
    for offset in MAX_LITERAL_PATTERN { LITERAL_PATTERNS[base + offset] = 0; }
    LITERAL_LENGTHS[index] = 0;
    LITERAL_CASELESS[index] = 0;
    LITERAL_USED[index] = 0;
}
