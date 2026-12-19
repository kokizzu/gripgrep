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

// Returns whether a PCRE2 pattern is an ASCII literal with no regex syntax.
// This deliberately accepts a small subset so the CLI can avoid its native
// PCRE2 adapter without changing behavior for less-trivial expressions.
fn supports_plain_literal(pattern: const u8[:]) -> bool {
    if pattern.len == 0 || pattern.len > MAX_LITERAL_PATTERN { return false; }
    for value in pattern {
        if value < 0x20 || value > 0x7e { return false; }
        if value == '.' || value == '^' || value == '$' || value == '*'
            || value == '+' || value == '?' || value == '{' || value == '}'
            || value == '[' || value == ']' || value == '(' || value == ')'
            || value == '|' || value == '\\' {
            return false;
        }
    }
    return true;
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
