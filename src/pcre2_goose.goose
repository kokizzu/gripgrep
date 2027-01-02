namespace pcre2_goose;

import std;

const ERROR_BADOPTION = -34;
const MATCHER_SLOTS = 256;
const MAX_LITERAL_PATTERN = 1024;

var LITERAL_PATTERNS:    u8[262144] = [0; 262144];
var LITERAL_LENGTHS:     i64[256]   = [0; 256];
var LITERAL_CASELESS:    u8[256]    = [0; 256];
var LITERAL_USED:        u8[256]    = [0; 256];
var LITERAL_SKIP_TABLES: u16[65536] = [0; 65536];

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

fn ascii_punctuation(value: u8) -> bool {
    return (value >= '!' && value <= '/') || (value >= ':' && value <= '@')
        || (value >= '[' && value <= '`') || (value >= '{' && value <= '~');
}

fn ascii_hex_value(value: u8) -> i64 {
    if value >= '0' && value <= '9' { return value as i64 - '0'; }
    if value >= 'a' && value <= 'f' { return value as i64 - 'a' + 10; }
    if value >= 'A' && value <= 'F' { return value as i64 - 'A' + 10; }
    return -1;
}

fn ascii_data_escape(value: u8) -> i64 {
    if value == 'a' { return 0x07; }
    if value == 'e' { return 0x1b; }
    if value == 'f' { return 0x0c; }
    if value == 'n' { return 0x0a; }
    if value == 'r' { return 0x0d; }
    if value == 't' { return 0x09; }
    return -1;
}

fn append_utf8_codepoint(
    codepoint: i64, output: u8[MAX_LITERAL_PATTERN]&, output_length: i64,
) -> i64 {
    if codepoint < 0 || codepoint > 0x10ffff
        || (codepoint >= 0xd800 && codepoint <= 0xdfff) {
        return -1;
    }
    if codepoint <= 0x7f {
        if output_length >= MAX_LITERAL_PATTERN { return -1; }
        output[output_length] = codepoint as u8;
        return output_length + 1;
    }
    if codepoint <= 0x7ff {
        if output_length + 2 > MAX_LITERAL_PATTERN { return -1; }
        output[output_length] = (0xc0 + codepoint / 64) as u8;
        output[output_length + 1] = (0x80 + codepoint % 64) as u8;
        return output_length + 2;
    }
    if codepoint <= 0xffff {
        if output_length + 3 > MAX_LITERAL_PATTERN { return -1; }
        output[output_length] = (0xe0 + codepoint / 4096) as u8;
        output[output_length + 1] = (0x80 + (codepoint / 64) % 64) as u8;
        output[output_length + 2] = (0x80 + codepoint % 64) as u8;
        return output_length + 3;
    }
    if output_length + 4 > MAX_LITERAL_PATTERN { return -1; }
    output[output_length] = (0xf0 + codepoint / 262144) as u8;
    output[output_length + 1] = (0x80 + (codepoint / 4096) % 64) as u8;
    output[output_length + 2] = (0x80 + (codepoint / 64) % 64) as u8;
    output[output_length + 3] = (0x80 + codepoint % 64) as u8;
    return output_length + 4;
}

fn append_numeric_literal(
    value: i64, utf: bool, output: u8[MAX_LITERAL_PATTERN]&, output_length: i64,
) -> i64 {
    if utf { return append_utf8_codepoint(value, output, output_length); }
    if value < 0 || value > 0xff || output_length >= MAX_LITERAL_PATTERN { return -1; }
    output[output_length] = value as u8;
    return output_length + 1;
}

// Returns whether a pattern starts with PCRE2's global caseless option.
fn has_leading_byte_caseless_option(pattern: const u8[:]) -> bool {
    return pattern.len >= 4 && pattern[0] == '(' && pattern[1] == '?'
        && pattern[2] == 'i' && pattern[3] == ')';
}

// Returns whether a pattern starts with PCRE2's global caseless-unset option.
fn leading_case_sensitive_option_length(pattern: const u8[:]) -> i64 {
    if pattern.len >= 5 && pattern[0] == '(' && pattern[1] == '?'
        && pattern[2] == '-' && pattern[3] == 'i' && pattern[4] == ')' {
        return 5;
    }
    // PCRE2 applies the set list before the unset list, so (?i-i) ends with
    // caseless matching disabled even when the inherited option was enabled.
    if pattern.len >= 6 && pattern[0] == '(' && pattern[1] == '?'
        && pattern[2] == 'i' && pattern[3] == '-' && pattern[4] == 'i'
        && pattern[5] == ')' {
        return 6;
    }
    return 0;
}

fn has_leading_case_sensitive_option(pattern: const u8[:]) -> bool {
    return leading_case_sensitive_option_length(pattern) > 0;
}

// Returns whether a scoped caseless group wraps the entire pattern.
fn has_full_byte_scoped_caseless_group(pattern: const u8[:]) -> bool {
    if pattern.len < 5 { return false; }
    return pattern[0] == '(' && pattern[1] == '?' && pattern[2] == 'i'
        && pattern[3] == ':' && pattern[pattern.len - 1] == ')';
}

// Returns whether byte-mode inline options make the complete literal caseless.
fn has_byte_inline_caseless_option(pattern: const u8[:]) -> bool {
    return has_leading_byte_caseless_option(pattern)
        || has_full_byte_scoped_caseless_group(pattern);
}

// Decodes a literal subset from the Rust reference parser and encodes Unicode
// codepoints as UTF-8. It supports escaped PCRE2 metacharacters, simple data
// and \c escapes, and numeric hex/octal escapes through 0xff in byte mode or
// through valid Unicode scalar values in UTF mode,
// quoted text from \Q through \E or pattern end, balanced noncapturing groups
// and closed printable-ASCII (?#...) comments around those literals, singleton
// ASCII character classes with escaped punctuation, literal `\\g`, simple
// control/data bytes, and UTF-mode \N{U+...} escapes for Unicode scalar values.
// Escaped NUL data is supported.
// Raw non-ASCII text, raw NUL, invalid scalars, malformed patterns, ranges,
// multi-member classes, and character-set escapes remain native.
fn decode_literal_pattern(
    pattern: const u8[:], utf: bool, output: u8[MAX_LITERAL_PATTERN]&,
) -> i64 {
    if pattern.len == 0 || pattern.len > MAX_LITERAL_PATTERN * 4 { return 0; }
    var input_index = 0;
    var output_length = 0;
    var group_depth = 0;
    var quoted = false;
    while input_index < pattern.len {
        let value = pattern[input_index];
        if quoted {
            if value == '\\' && input_index + 1 < pattern.len && pattern[input_index + 1] == 'E' {
                quoted = false;
                input_index += 2;
                continue;
            }
            if value == 0 || value > 0x7f || output_length >= MAX_LITERAL_PATTERN { return 0; }
            output[output_length] = value;
            output_length += 1;
            input_index += 1;
            continue;
        }
        if value == '\\' {
            if input_index + 1 >= pattern.len { return 0; }
            let escaped = pattern[input_index + 1];
            if escaped == 'Q' {
                quoted = true;
                input_index += 2;
                continue;
            }
            if escaped == 'E' {
                input_index += 2;
                continue;
            }
            let decoded_data_byte = ascii_data_escape(escaped);
            if decoded_data_byte >= 0 {
                if output_length >= MAX_LITERAL_PATTERN { return 0; }
                output[output_length] = decoded_data_byte as u8;
                output_length += 1;
                input_index += 2;
                continue;
            }
            if escaped == '0' {
                var decoded = 0;
                var digits = 1;
                var octal_index = input_index + 2;
                while octal_index < pattern.len && digits < 3 {
                    let octal = pattern[octal_index];
                    if octal < '0' || octal > '7' { break; }
                    decoded = decoded * 8 + (octal - '0');
                    digits += 1;
                    octal_index += 1;
                }
                let next_length = append_numeric_literal(decoded, utf, output, output_length);
                if next_length < 0 { return 0; }
                output_length = next_length;
                input_index = octal_index;
                continue;
            }
            if escaped >= '1' && escaped <= '7' {
                var decoded = 0;
                decoded = escaped - '0';
                var digits = 1;
                var octal_index = input_index + 2;
                while octal_index < pattern.len && digits < 3 {
                    let octal = pattern[octal_index];
                    if octal < '0' || octal > '7' { break; }
                    decoded = decoded * 8 + (octal - '0');
                    digits += 1;
                    octal_index += 1;
                }
                if digits < 2 { return 0; }
                let next_length = append_numeric_literal(decoded, utf, output, output_length);
                if next_length < 0 { return 0; }
                output_length = next_length;
                input_index = octal_index;
                continue;
            }
            if escaped == 'c' {
                if input_index + 2 >= pattern.len { return 0; }
                let control = pattern[input_index + 2];
                let uppercase = if control >= 'a' && control <= 'z' {
                    control - ('a' - 'A')
                } else {
                    control
                };
                if uppercase < ' ' || uppercase > '~' || output_length >= MAX_LITERAL_PATTERN {
                    return 0;
                }
                output[output_length] = if uppercase >= '@' {
                    uppercase - 0x40
                } else {
                    uppercase + 0x40
                };
                output_length += 1;
                input_index += 3;
                continue;
            }
            if escaped == 'x' {
                if input_index + 2 < pattern.len && pattern[input_index + 2] == '{' {
                    var brace_index = input_index + 3;
                    while brace_index < pattern.len
                        && (pattern[brace_index] == ' ' || pattern[brace_index] == '\t') {
                        brace_index += 1;
                    }
                    var decoded = 0;
                    var digits = 0;
                    while brace_index < pattern.len {
                        let hex = ascii_hex_value(pattern[brace_index]);
                        if hex < 0 { break; }
                        let maximum = if utf { 0x10ffff } else { 0xff };
                        if decoded > (maximum - hex) / 16 { return 0; }
                        decoded = decoded * 16 + hex;
                        digits += 1;
                        brace_index += 1;
                    }
                    while brace_index < pattern.len
                        && (pattern[brace_index] == ' ' || pattern[brace_index] == '\t') {
                        brace_index += 1;
                    }
                    if digits == 0 || brace_index >= pattern.len || pattern[brace_index] != '}' {
                        return 0;
                    }
                    let next_length = append_numeric_literal(decoded, utf, output, output_length);
                    if next_length < 0 { return 0; }
                    output_length = next_length;
                    input_index = brace_index + 1;
                    continue;
                }
                var decoded = 0;
                var digits = 0;
                var hex_index = input_index + 2;
                while hex_index < pattern.len && digits < 2 {
                    let digit = ascii_hex_value(pattern[hex_index]);
                    if digit < 0 { break; }
                    decoded = decoded * 16 + digit;
                    digits += 1;
                    hex_index += 1;
                }
                if digits == 0 { return 0; }
                let next_length = append_numeric_literal(decoded, utf, output, output_length);
                if next_length < 0 { return 0; }
                output_length = next_length;
                input_index = hex_index;
                continue;
            }
            if escaped == 'o' {
                if input_index + 2 >= pattern.len || pattern[input_index + 2] != '{' { return 0; }
                var brace_index = input_index + 3;
                while brace_index < pattern.len
                    && (pattern[brace_index] == ' ' || pattern[brace_index] == '\t') {
                    brace_index += 1;
                }
                var decoded = 0;
                var digits = 0;
                while brace_index < pattern.len {
                    let value = pattern[brace_index];
                    if value < '0' || value > '7' { break; }
                    let digit = value - '0';
                    let maximum = if utf { 0x10ffff } else { 0xff };
                    if decoded > (maximum - digit) / 8 { return 0; }
                    decoded = decoded * 8 + digit;
                    digits += 1;
                    brace_index += 1;
                }
                while brace_index < pattern.len
                    && (pattern[brace_index] == ' ' || pattern[brace_index] == '\t') {
                    brace_index += 1;
                }
                if digits == 0 || brace_index >= pattern.len || pattern[brace_index] != '}' {
                    return 0;
                }
                let next_length = append_numeric_literal(decoded, utf, output, output_length);
                if next_length < 0 { return 0; }
                output_length = next_length;
                input_index = brace_index + 1;
                continue;
            }
            if escaped == 'N' {
                if !utf || input_index + 2 >= pattern.len || pattern[input_index + 2] != '{' {
                    return 0;
                }
                var codepoint_index = input_index + 3;
                if codepoint_index + 1 >= pattern.len
                    || pattern[codepoint_index] != 'U' || pattern[codepoint_index + 1] != '+' {
                    return 0;
                }
                codepoint_index += 2;
                var decoded = 0;
                var digits = 0;
                while codepoint_index < pattern.len {
                    let hex = ascii_hex_value(pattern[codepoint_index]);
                    if hex < 0 { break; }
                    if decoded > (0x10ffff - hex) / 16 { return 0; }
                    decoded = decoded * 16 + hex;
                    digits += 1;
                    codepoint_index += 1;
                }
                if digits == 0 || codepoint_index >= pattern.len || pattern[codepoint_index] != '}' {
                    return 0;
                }
                let next_length = append_utf8_codepoint(decoded, output, output_length);
                if next_length < 0 { return 0; }
                output_length = next_length;
                input_index = codepoint_index + 1;
                continue;
            }
            // The reviewed Rust parser treats escaped non-alphanumeric ASCII
            // as literal data. Keep semantic letter and digit escapes on native
            // PCRE2, while routing escaped punctuation through the literal path.
            if !ascii_punctuation(escaped) || output_length >= MAX_LITERAL_PATTERN { return 0; }
            output[output_length] = escaped;
            output_length += 1;
            input_index += 2;
        } else {
            if value == '(' && input_index + 2 < pattern.len
                && pattern[input_index + 1] == '?' && pattern[input_index + 2] == '#' {
                var comment_index = input_index + 3;
                while comment_index < pattern.len && pattern[comment_index] != ')' {
                    let comment_byte = pattern[comment_index];
                    if comment_byte < ' ' || comment_byte > '~' { return 0; }
                    comment_index += 1;
                }
                if comment_index >= pattern.len { return 0; }
                input_index = comment_index + 1;
                continue;
            }
            if value == '[' {
                if input_index + 3 < pattern.len && pattern[input_index + 1] == '\\'
                    && pattern[input_index + 3] == ']' {
                    let class_escape = pattern[input_index + 2];
                    var class_value: i64 = -1;
                    if ascii_punctuation(class_escape) {
                        class_value = class_escape;
                    } else if class_escape == 'g' {
                        class_value = class_escape;
                    } else if class_escape == 'b' {
                        class_value = 0x08;
                    } else {
                        class_value = ascii_data_escape(class_escape);
                    }
                    if class_value < 0 || output_length >= MAX_LITERAL_PATTERN {
                        return 0;
                    }
                    output[output_length] = class_value as u8;
                    output_length += 1;
                    input_index += 4;
                    continue;
                }
                if input_index + 5 < pattern.len && pattern[input_index + 1] == '\\'
                    && pattern[input_index + 2] == 'x' && pattern[input_index + 5] == ']' {
                    let high = ascii_hex_value(pattern[input_index + 3]);
                    let low = ascii_hex_value(pattern[input_index + 4]);
                    let class_value = high * 16 + low;
                    if high < 0 || low < 0 || class_value > 0x7f
                        || output_length >= MAX_LITERAL_PATTERN { return 0; }
                    output[output_length] = class_value as u8;
                    output_length += 1;
                    input_index += 6;
                    continue;
                }
                if input_index + 2 >= pattern.len || pattern[input_index + 2] != ']' {
                    return 0;
                }
                let class_value = pattern[input_index + 1];
                if class_value < 0x20 || class_value > 0x7e
                    || class_value == '\\' || class_value == '[' || class_value == ']'
                    || class_value == '^' || class_value == '-' || output_length >= MAX_LITERAL_PATTERN {
                    return 0;
                }
                output[output_length] = class_value;
                output_length += 1;
                input_index += 3;
                continue;
            }
            if value == '(' {
                if input_index + 2 >= pattern.len
                    || pattern[input_index + 1] != '?'
                    || pattern[input_index + 2] != ':' {
                    return 0;
                }
                group_depth += 1;
                input_index += 3;
                continue;
            }
            if value == ')' {
                if group_depth == 0 { return 0; }
                group_depth -= 1;
                input_index += 1;
                continue;
            }
            if value < 0x20 || value > 0x7e || regex_metacharacter(value)
                || output_length >= MAX_LITERAL_PATTERN { return 0; }
            output[output_length] = value;
            output_length += 1;
            input_index += 1;
        }
    }
    if group_depth != 0 { return 0; }
    return output_length;
}

// Decodes the source-backed ASCII literal subset for byte-mode global (?i).
fn decode_ascii_byte_caseless_literal(
    pattern: const u8[:], output: u8[MAX_LITERAL_PATTERN]&,
) -> i64 {
    let length = decode_literal_pattern(pattern, false, output);
    if length <= 0 { return 0; }
    for index in length {
        if output[index] > 0x7f { return 0; }
    }
    return length;
}

// Returns whether a PCRE2 pattern can be decoded to one UTF-8 literal without
// interpreting regex operators.
fn supports_plain_literal(pattern: const u8[:]) -> bool {
    return supports_plain_literal_with_utf(pattern, true);
}

fn supports_plain_literal_with_utf(pattern: const u8[:], utf: bool) -> bool {
    var decoded: u8[MAX_LITERAL_PATTERN] = [0; MAX_LITERAL_PATTERN];
    if has_leading_case_sensitive_option(pattern) {
        return decode_literal_pattern(pattern[leading_case_sensitive_option_length(pattern)..], utf, decoded) > 0;
    }
    if has_leading_byte_caseless_option(pattern) {
        if utf { return false; }
        return decode_ascii_byte_caseless_literal(pattern[4..], decoded) > 0;
    }
    if has_full_byte_scoped_caseless_group(pattern) {
        if utf { return false; }
        return decode_ascii_byte_caseless_literal(pattern[4..pattern.len - 1], decoded) > 0;
    }
    return decode_literal_pattern(pattern, utf, decoded) > 0;
}

// Returns whether PCRE2's pattern bytes already are the decoded printable
// ASCII literal. This strict subset can use the shared fixed-search scanner.
fn supports_raw_ascii_literal(pattern: const u8[:]) -> bool {
    if pattern.len == 0 { return false; }
    for value in pattern {
        if value < 0x20 || value > 0x7e || regex_metacharacter(value) { return false; }
    }
    return true;
}

// Searches a byte subject for the first occurrence of a literal PCRE2 pattern.
// The optional caseless mode uses PCRE2's default ASCII byte folding.
fn find_literal(
    pattern:  const u8[:], text: const u8[:], start_offset: i64,
    caseless: bool, skip_table: const u16[:], output: i64[2]&,
) -> i64 {
    output[0] = -1;
    output[1] = -1;
    if start_offset < 0 || start_offset > text.len { return ERROR_BADOPTION; }

    if pattern.len == 0 {
        output[0] = start_offset;
        output[1] = start_offset;
        return 1;
    }
    var candidate = start_offset;
    let last_candidate = text.len - pattern.len;
    while candidate <= last_candidate {
        let tail = if caseless { ascii_lower(text[candidate + pattern.len - 1]) } else { text[candidate + pattern.len - 1] };
        if tail == (if caseless { ascii_lower(pattern[pattern.len - 1]) } else { pattern[pattern.len - 1] }) {
            var pattern_index = pattern.len - 1;
            while pattern_index > 0 {
                pattern_index -= 1;
                let pattern_byte = if caseless { ascii_lower(pattern[pattern_index]) } else { pattern[pattern_index] };
                let text_byte = if caseless { ascii_lower(text[candidate + pattern_index]) } else { text[candidate + pattern_index] };
                if pattern_byte != text_byte { break; }
            }
            if pattern_index == 0 {
                let first_pattern_byte = if caseless { ascii_lower(pattern[0]) } else { pattern[0] };
                let first_text_byte = if caseless { ascii_lower(text[candidate]) } else { text[candidate] };
                if first_pattern_byte == first_text_byte {
                    output[0] = candidate;
                    output[1] = candidate + pattern.len;
                    return 1;
                }
            }
        }
        var step = skip_table[tail] as i64;
        if step < 1 { step = 1; }
        candidate += step;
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
        let skip_base = index * 256;
        for byte in 256 { LITERAL_SKIP_TABLES[skip_base + byte] = pattern.len as u16; }
        for offset in pattern.len {
            if offset + 1 >= pattern.len { continue; }
            let byte = if caseless { ascii_lower(pattern[offset]) } else { pattern[offset] };
            LITERAL_SKIP_TABLES[skip_base + byte] = (pattern.len - offset - 1) as u16;
        }
        LITERAL_USED[index] = 1;
        return index + 1;
    }
    return 0;
}

// Compiles the supported literal-regex subset into a reusable matcher. Leading
// global (?i) and full-pattern scoped (?i:...) are supported only in byte mode;
// leading global (?-i) disables inherited caseless matching in either mode.
fn compile_literal_pattern_with_utf(pattern: const u8[:], caseless: bool, utf: bool) -> i64 {
    var literal_pattern = pattern;
    var literal_caseless = caseless;
    var inline_caseless = false;
    if has_leading_case_sensitive_option(pattern) {
        literal_pattern = pattern[leading_case_sensitive_option_length(pattern)..];
        literal_caseless = false;
    } else if has_leading_byte_caseless_option(pattern) {
        if utf { return 0; }
        literal_pattern = pattern[4..];
        literal_caseless = true;
        inline_caseless = true;
    } else if has_full_byte_scoped_caseless_group(pattern) {
        if utf { return 0; }
        literal_pattern = pattern[4..pattern.len - 1];
        literal_caseless = true;
        inline_caseless = true;
    }
    var decoded: u8[MAX_LITERAL_PATTERN] = [0; MAX_LITERAL_PATTERN];
    let length = if inline_caseless {
        decode_ascii_byte_caseless_literal(literal_pattern, decoded)
    } else {
        decode_literal_pattern(literal_pattern, utf, decoded)
    };
    if length <= 0 { return 0; }
    return compile_literal(decoded[..length], literal_caseless);
}

fn compile_literal_pattern(pattern: const u8[:], caseless: bool) -> i64 {
    return compile_literal_pattern_with_utf(pattern, caseless, true);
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
    let skip_base = index * 256;
    return find_literal(LITERAL_PATTERNS[base..base + length], text, start_offset,
        LITERAL_CASELESS[index] != 0, LITERAL_SKIP_TABLES[skip_base..skip_base + 256], output);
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
