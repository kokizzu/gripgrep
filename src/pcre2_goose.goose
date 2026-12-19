namespace pcre2_goose;

import std;

const ERROR_BADOPTION = -34;

fn ascii_lower(value: u8) -> u8 {
    if value >= 'A' && value <= 'Z' { return (value as i64 + 32) as u8; }
    return value;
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
