import .gripgrep;
import .regex_literals;

fn regex_matcher_candidate_line_kind(pattern: const u8[:], line: const u8[:], line_terminator: const u8[:]) -> const u8[:] {
    if line_terminator.len == 0 { return "confirmed"; }

    var summary: u8[>..] = [];
    regex_inner_literal_summary(pattern, summary);
    var offset = 0;
    while offset < summary.len {
        let remaining = summary[offset..];
        let separator = find(remaining, "|");
        let end = if separator < 0 { summary.len } else { offset + separator };
        let entry = summary[offset..end];
        if entry.len > 2 && entry[..2] == "I:" && find(line, entry[2..]) >= 0 {
            return "candidate";
        }
        offset = if separator < 0 { summary.len } else { end + 1 };
    }
    return "confirmed";
}

fn regex_matcher_hex_value(byte: u8) -> i64 {
    if byte >= '0' && byte <= '9' { return byte - '0'; }
    if byte >= 'a' && byte <= 'f' { return byte - 'a' + 10; }
    if byte >= 'A' && byte <= 'F' { return byte - 'A' + 10; }
    return -1;
}

fn regex_matcher_read_hex(pattern: const u8[:], offset: i64&, count: i64, value: i64&) -> bool {
    value = 0;
    if offset + count > pattern.len { return false; }
    for _ in count {
        let digit = regex_matcher_hex_value(pattern[offset]);
        if digit < 0 { return false; }
        value = value * 16 + digit;
        offset++;
    }
    return true;
}

fn regex_matcher_parse_escape(pattern: const u8[:], offset: i64&, codepoint: i64&) -> bool {
    if offset >= pattern.len || pattern[offset] != '\\' { return false; }
    offset++;
    if offset >= pattern.len { return false; }
    let escaped = pattern[offset];
    offset++;
    if escaped == 'n' { codepoint = 10; return true; }
    if escaped == 'r' { codepoint = 13; return true; }
    if escaped == 't' { codepoint = 9; return true; }
    if escaped == 'f' { codepoint = 12; return true; }
    if escaped == 'a' { codepoint = 7; return true; }
    if escaped == 'x' { return regex_matcher_read_hex(pattern, offset, 2, codepoint); }
    if escaped == 'u' || escaped == 'U' {
        if escaped == 'u' && offset < pattern.len && pattern[offset] == '{' {
            offset++;
            codepoint = 0;
            var digits = 0;
            while offset < pattern.len && pattern[offset] != '}' {
                let digit = regex_matcher_hex_value(pattern[offset]);
                if digit < 0 || digits >= 6 { return false; }
                codepoint = codepoint * 16 + digit;
                digits++;
                offset++;
            }
            if digits == 0 || offset >= pattern.len || pattern[offset] != '}' { return false; }
            offset++;
            return true;
        }
        return regex_matcher_read_hex(pattern, offset, if escaped == 'u' { 4 } else { 8 }, codepoint);
    }
    codepoint = escaped;
    return true;
}

fn regex_matcher_append_literal(pattern: const u8[:], unicode: bool, output: u8[>..]&) {
    var offset = 0;
    while offset < pattern.len {
        if pattern[offset] != '\\' {
            output.push(pattern[offset]);
            offset++;
            continue;
        }
        let start = offset;
        var codepoint: i64 = 0;
        if !regex_matcher_parse_escape(pattern, offset, codepoint) {
            offset = start + 1;
            output.push('\\');
            continue;
        }
        if !unicode && codepoint <= 255 { output.push(codepoint as u8); }
        else { append_utf8_codepoint(output, codepoint); }
    }
}

fn regex_matcher_append_set_summary(set: const bool[:], output: u8[>..]&) {
    var count = 0;
    for present in set { if present { count++; } }
    if count == 0 { output.append("empty"); return; }
    let use_complement = count > set.len / 2;
    output.append(if use_complement { "all-except:" } else { "only:" });
    var first = true;
    for byte in set.len {
        if set[byte] == use_complement { continue; }
        if !first { output.push(','); }
        format_int(output, byte);
        first = false;
    }
}

fn regex_matcher_non_matching_summary(pattern: const u8[:], output: u8[>..]&) {
    var nonmatching: bool[>..] = [];
    for _ in 256 { nonmatching.push(true); }

    var body = pattern;
    var unicode = true;
    var dotall = false;
    if pattern.len >= 6 && pattern[..6] == "(?s-u)" {
        body = pattern[6..];
        unicode = false;
        dotall = true;
    } else if pattern.len >= 5 && pattern[..5] == "(?-u)" {
        body = pattern[5..];
        unicode = false;
    } else if pattern.len >= 4 && pattern[..4] == "(?s)" {
        body = pattern[4..];
        dotall = true;
    } else if pattern.len >= 4 && pattern[..4] == "(?m)" {
        body = pattern[4..];
    }

    if body == "." {
        if unicode {
            if dotall {
                for byte in 192 { nonmatching[byte] = false; }
            } else {
                for byte in 10 { nonmatching[byte] = false; }
                nonmatching[10] = true;
                for byte in 11..192 { nonmatching[byte] = false; }
            }
            for byte in 194..245 { nonmatching[byte] = false; }
        } else if dotall {
            for byte in 256 { nonmatching[byte] = false; }
        } else {
            for byte in 256 { nonmatching[byte] = false; }
            nonmatching[10] = true;
        }
    } else if body == "^" || body == "$" || body == "\\A" || body == "\\z" {
        nonmatching[10] = false;
    } else {
        var literal: u8[>..] = [];
        regex_matcher_append_literal(body, unicode, literal);
        for byte in literal { nonmatching[byte] = false; }
    }
    regex_matcher_append_set_summary(nonmatching, output);
}

fn regex_matcher_is_line_byte(byte: u8, line_terminator: const u8[:]) -> bool {
    for terminator_byte in line_terminator {
        if byte == terminator_byte { return true; }
    }
    return false;
}

fn regex_matcher_hex_upper_digit(value: i64) -> u8 {
    if value < 10 { return ('0' + value) as u8; }
    return ('A' + value - 10) as u8;
}

fn regex_matcher_append_hex_byte(output: u8[>..]&, byte: i64) {
    output.append("\\x");
    output.push(regex_matcher_hex_upper_digit((byte >> 4) & 0xf));
    output.push(regex_matcher_hex_upper_digit(byte & 0xf));
}

fn regex_matcher_strip_byte_whitespace(line_terminator: const u8[:], output: u8[>..]&) -> bool {
    var whitespace: bool[>..] = [];
    for _ in 256 { whitespace.push(false); }
    for byte in 9..14 { whitespace[byte] = true; }
    whitespace[32] = true;
    for byte in line_terminator { whitespace[byte] = false; }

    output.append("(?-u:[");
    var byte = 0;
    var first = true;
    while byte < whitespace.len {
        if !whitespace[byte] { byte++; continue; }
        let start = byte;
        while byte + 1 < whitespace.len && whitespace[byte + 1] { byte++; }
        regex_matcher_append_hex_byte(output, start);
        if byte > start {
            output.push('-');
            regex_matcher_append_hex_byte(output, byte);
        }
        first = false;
        byte++;
    }
    if first { return false; }
    output.append("])");
    return true;
}

fn regex_matcher_strip_class(pattern: const u8[:], line_terminator: const u8[:], output: u8[>..]&) -> bool {
    if pattern.len < 2 || pattern[0] != '[' || pattern[pattern.len - 1] != ']' { return false; }
    var retained: u8[>..] = [];
    var offset = 1;
    while offset < pattern.len - 1 {
        var codepoint: i64 = 0;
        if pattern[offset] == '\\' {
            if !regex_matcher_parse_escape(pattern, offset, codepoint) { return false; }
        } else {
            codepoint = pattern[offset];
            offset++;
        }
        if codepoint > 255 || !regex_matcher_is_line_byte(codepoint as u8, line_terminator) {
            append_utf8_codepoint(retained, codepoint);
        }
    }
    if retained.len == 0 { return false; }
    if retained.len == 1 { output.append(retained); return true; }
    output.push('[');
    output.append(retained);
    output.push(']');
    return true;
}

fn regex_matcher_contains_line_literal(pattern: const u8[:], line_terminator: const u8[:]) -> bool {
    var offset = 0;
    while offset < pattern.len {
        var codepoint: i64 = 0;
        if pattern[offset] == '\\' {
            let start = offset;
            if regex_matcher_parse_escape(pattern, offset, codepoint) {
                if codepoint <= 255 && regex_matcher_is_line_byte(codepoint as u8, line_terminator) { return true; }
            } else {
                offset = start + 1;
            }
        } else {
            codepoint = pattern[offset];
            if codepoint <= 255 && regex_matcher_is_line_byte(codepoint as u8, line_terminator) { return true; }
            offset++;
        }
    }
    return false;
}

fn regex_matcher_strip_summary(pattern: const u8[:], line_terminator: const u8[:], output: u8[>..]&) -> bool {
    if line_terminator.len == 0 || line_terminator.len > 2 { return true; }
    if line_terminator.len == 2 && line_terminator != "\r\n" { return true; }
    for byte in line_terminator { if byte >= 128 { return true; } }

    if pattern == "(?-u)\\s" {
        return !regex_matcher_strip_byte_whitespace(line_terminator, output);
    }
    if pattern.len > 0 && pattern[0] == '[' {
        if !regex_matcher_strip_class(pattern, line_terminator, output) { return true; }
        return false;
    }
    if regex_matcher_contains_line_literal(pattern, line_terminator) { return true; }
    output.append(pattern);
    return false;
}
