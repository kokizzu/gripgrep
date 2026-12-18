import .gripgrep;

// RegexInnerSequence stores literal records as [exact, byte-length, bytes].
// Lengths are capped at 100 bytes, matching ripgrep's extractor limits.
struct RegexInnerSequence {
    Count:      i64  = 0,
    DataLength: i64  = 0,
    Infinite:   bool = false,
    Prefix:     bool = true,
    Data:       u8[6528],
}

struct RegexInnerParser {
    Pattern:         const u8[:],
    Position:        i64  = 0,
    CaseInsensitive: bool = false,
    Unicode:         bool = true,
    Failed:          bool = false,
}

// Byte-frequency ranks ported from the pinned regex-syntax 0.8.12 table.
// InnerLiterals treats ranks >= 250 as poisonous and uses < 200 for its
// short-common-prefix optimization.
var REGEX_INNER_BYTE_RANKS: u8[256] = [
    55, 52, 51, 50, 49, 48, 47, 46, 45, 103, 242, 66, 67, 229, 44, 43,
    42, 41, 40, 39, 38, 37, 36, 35, 34, 33, 56, 32, 31, 30, 29, 28,
    255, 148, 164, 149, 136, 160, 155, 173, 221, 222, 134, 122, 232, 202, 215, 224,
    208, 220, 204, 187, 183, 179, 177, 168, 178, 200, 226, 195, 154, 184, 174, 126,
    120, 191, 157, 194, 170, 189, 162, 161, 150, 193, 142, 137, 171, 176, 185, 167,
    186, 112, 175, 192, 188, 156, 140, 143, 123, 133, 128, 147, 138, 146, 114, 223,
    151, 249, 216, 238, 236, 253, 227, 218, 230, 247, 135, 180, 241, 233, 246, 244,
    231, 139, 245, 243, 251, 235, 201, 196, 240, 214, 152, 182, 205, 181, 127, 27,
    212, 211, 210, 213, 228, 197, 169, 159, 131, 172, 105, 80, 98, 96, 97, 81,
    207, 145, 116, 115, 144, 130, 153, 121, 107, 132, 109, 110, 124, 111, 82, 108,
    118, 141, 113, 129, 119, 125, 165, 117, 92, 106, 83, 72, 99, 93, 65, 79,
    166, 237, 163, 199, 190, 225, 209, 203, 198, 217, 219, 206, 234, 248, 158, 239,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
];

fn regex_inner_empty() -> RegexInnerSequence {
    return RegexInnerSequence { .. };
}

fn regex_inner_infinite() -> RegexInnerSequence {
    var seq = RegexInnerSequence { .. };
    seq.Infinite = true;
    return seq;
}

fn regex_inner_clone(source: const RegexInnerSequence&) -> RegexInnerSequence {
    return source;
}

fn regex_inner_data_push(seq: RegexInnerSequence&, byte: u8) {
    if seq.DataLength >= 6528 { regex_inner_make_infinite(seq); return; }
    seq.Data[seq.DataLength] = byte;
    seq.DataLength++;
}

fn regex_inner_copy_data(seq: RegexInnerSequence&, source: const u8[:], length: i64) {
    seq.DataLength = 0;
    for index in length {
        seq.Data[seq.DataLength] = source[index];
        seq.DataLength++;
    }
}

fn regex_inner_entry_length(data: const u8[:], offset: i64) -> i64 {
    return data[offset + 1] as i64;
}

fn regex_inner_entry_end(data: const u8[:], offset: i64) -> i64 {
    return offset + 2 + regex_inner_entry_length(data, offset);
}

fn regex_inner_entry_bytes(data: const u8[:], offset: i64) -> const u8[:] {
    let end = regex_inner_entry_end(data, offset);
    return data[offset + 2..end];
}

fn regex_inner_entry_exact(data: const u8[:], offset: i64) -> bool {
    return data[offset] != 0;
}

fn regex_inner_push(seq: RegexInnerSequence&, bytes: const u8[:], exact: bool) {
    if seq.Infinite { return; }
    if seq.Count >= 64 { regex_inner_make_infinite(seq); return; }
    var length = bytes.len;
    var is_exact = exact;
    if length > 100 { length = 100; is_exact = false; }
    if seq.Count > 0 {
        var offset = 0;
        for index in seq.Count {
            if index == seq.Count - 1 {
                let previous = regex_inner_entry_bytes(seq.Data, offset);
                if regex_inner_entry_exact(seq.Data, offset) == is_exact && previous == bytes[..length] {
                    return;
                }
            }
            offset = regex_inner_entry_end(seq.Data, offset);
        }
    }
    regex_inner_data_push(seq, if is_exact { 1 } else { 0 });
    regex_inner_data_push(seq, length as u8);
    for index in length { regex_inner_data_push(seq, bytes[index]); }
    if seq.Infinite { return; }
    seq.Count++;
}

fn regex_inner_singleton(bytes: const u8[:], exact: bool) -> RegexInnerSequence {
    var seq = regex_inner_empty();
    regex_inner_push(seq, bytes, exact);
    return seq;
}

fn regex_inner_empty_literal() -> RegexInnerSequence {
    return regex_inner_singleton("", true);
}

fn regex_inner_item_at(seq: const RegexInnerSequence&, wanted: i64) -> i64 {
    var offset = 0;
    for index in wanted {
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return offset;
}

fn regex_inner_make_infinite(seq: RegexInnerSequence&) {
    seq.DataLength = 0;
    seq.Count = 0;
    seq.Infinite = true;
}

fn regex_inner_make_inexact(seq: RegexInnerSequence&) {
    if seq.Infinite { return; }
    var offset = 0;
    for index in seq.Count {
        seq.Data[offset] = 0;
        offset = regex_inner_entry_end(seq.Data, offset);
    }
}

fn regex_inner_has_empty(seq: const RegexInnerSequence&) -> bool {
    if seq.Infinite { return false; }
    var offset = 0;
    for index in seq.Count {
        if regex_inner_entry_length(seq.Data, offset) == 0 { return true; }
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return false;
}

fn regex_inner_min_length(seq: const RegexInnerSequence&) -> i64 {
    if seq.Infinite || seq.Count == 0 { return -1; }
    var minimum = 101;
    var offset = 0;
    for index in seq.Count {
        let length = regex_inner_entry_length(seq.Data, offset);
        if length < minimum { minimum = length; }
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return minimum;
}

fn regex_inner_max_length(seq: const RegexInnerSequence&) -> i64 {
    if seq.Infinite || seq.Count == 0 { return -1; }
    var maximum = 0;
    var offset = 0;
    for index in seq.Count {
        let length = regex_inner_entry_length(seq.Data, offset);
        if length > maximum { maximum = length; }
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return maximum;
}

fn regex_inner_is_exact(seq: const RegexInnerSequence&) -> bool {
    if seq.Infinite { return false; }
    var offset = 0;
    for index in seq.Count {
        if !regex_inner_entry_exact(seq.Data, offset) { return false; }
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return true;
}

fn regex_inner_is_inexact(seq: const RegexInnerSequence&) -> bool {
    if seq.Infinite { return true; }
    var offset = 0;
    for index in seq.Count {
        if regex_inner_entry_exact(seq.Data, offset) { return false; }
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return true;
}

fn regex_inner_same_bytes(left: const u8[:], right: const u8[:]) -> bool {
    return left.len == right.len && left == right;
}

fn regex_inner_dedup(seq: RegexInnerSequence&) {
    if seq.Infinite || seq.Count < 2 { return; }
    var output = regex_inner_empty();
    output.Prefix = seq.Prefix;
    var offset = 0;
    for index in seq.Count {
        let bytes = regex_inner_entry_bytes(seq.Data, offset);
        let exact = regex_inner_entry_exact(seq.Data, offset);
        if output.Count > 0 {
            let last = regex_inner_item_at(output, output.Count - 1);
            let previous = regex_inner_entry_bytes(output.Data, last);
            if regex_inner_same_bytes(previous, bytes) {
                if regex_inner_entry_exact(output.Data, last) != exact { output.Data[last] = 0; }
                offset = regex_inner_entry_end(seq.Data, offset);
                continue;
            }
        }
        regex_inner_push(output, bytes, exact);
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    regex_inner_copy_data(seq, output.Data, output.DataLength);
    seq.Count = output.Count;
}

fn regex_inner_keep_first_bytes(seq: RegexInnerSequence&, limit: i64) {
    if seq.Infinite { return; }
    var output = regex_inner_empty();
    output.Prefix = seq.Prefix;
    var offset = 0;
    for index in seq.Count {
        let bytes = regex_inner_entry_bytes(seq.Data, offset);
        var length = bytes.len;
        var exact = regex_inner_entry_exact(seq.Data, offset);
        if length > limit { length = limit; exact = false; }
        regex_inner_push(output, bytes[..length], exact);
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    regex_inner_copy_data(seq, output.Data, output.DataLength);
    seq.Count = output.Count;
}

fn regex_inner_poisonous_byte(byte: u8) -> bool {
    return REGEX_INNER_BYTE_RANKS[byte as i64] >= 250;
}

fn regex_inner_rank_below_200(byte: u8) -> bool {
    return REGEX_INNER_BYTE_RANKS[byte as i64] < 200;
}

fn regex_inner_has_poison(seq: const RegexInnerSequence&) -> bool {
    if seq.Infinite { return false; }
    var offset = 0;
    for index in seq.Count {
        let bytes = regex_inner_entry_bytes(seq.Data, offset);
        if bytes.len == 0 || (bytes.len == 1 && regex_inner_poisonous_byte(bytes[0])) { return true; }
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return false;
}

fn regex_inner_is_good(seq: const RegexInnerSequence&) -> bool {
    if seq.Infinite || regex_inner_has_poison(seq) { return false; }
    let minimum = regex_inner_min_length(seq);
    if minimum < 0 { return false; }
    if minimum <= 1 { return seq.Count <= 3; }
    return minimum >= 2 && seq.Count <= 64;
}

fn regex_inner_is_really_good(seq: const RegexInnerSequence&) -> bool {
    if seq.Infinite || regex_inner_has_poison(seq) { return false; }
    return regex_inner_min_length(seq) >= 3 && seq.Count <= 8;
}

fn regex_inner_choose(first: const RegexInnerSequence&, second: const RegexInnerSequence&) -> RegexInnerSequence {
    var left = regex_inner_clone(first);
    var right = regex_inner_clone(second);
    regex_inner_make_inexact(left);
    regex_inner_make_inexact(right);
    if left.Infinite { return right; }
    if right.Infinite { return left; }
    if regex_inner_has_poison(left) { return right; }
    if regex_inner_has_poison(right) { return left; }
    let minimum_left = regex_inner_min_length(left);
    let minimum_right = regex_inner_min_length(right);
    if minimum_left < 0 { return right; }
    if minimum_right < 0 { return left; }
    if minimum_left < minimum_right { return right; }
    if minimum_right < minimum_left { return left; }
    if left.Count < right.Count { return right; }
    if right.Count < left.Count { return left; }
    return left;
}

fn regex_inner_cross_forward(left: RegexInnerSequence&, right: RegexInnerSequence&) {
    if right.Infinite {
        if regex_inner_has_empty(left) { regex_inner_make_infinite(left); }
        else { regex_inner_make_inexact(left); }
        return;
    }
    if left.Infinite { return; }
    var output = regex_inner_empty();
    output.Prefix = left.Prefix;
    var left_offset = 0;
    for left_index in left.Count {
        let left_bytes = regex_inner_entry_bytes(left.Data, left_offset);
        let left_exact = regex_inner_entry_exact(left.Data, left_offset);
        if !left_exact {
            regex_inner_push(output, left_bytes, false);
            left_offset = regex_inner_entry_end(left.Data, left_offset);
            continue;
        }
        var right_offset = 0;
        for right_index in right.Count {
            let right_bytes = regex_inner_entry_bytes(right.Data, right_offset);
            let right_exact = regex_inner_entry_exact(right.Data, right_offset);
            var combined: u8[>..] = [];
            combined.append(left_bytes);
            combined.append(right_bytes);
            regex_inner_push(output, combined, right_exact);
            right_offset = regex_inner_entry_end(right.Data, right_offset);
        }
        left_offset = regex_inner_entry_end(left.Data, left_offset);
    }
    regex_inner_dedup(output);
    regex_inner_copy_data(left, output.Data, output.DataLength);
    left.Count = output.Count;
    left.Infinite = output.Infinite;
}

fn regex_inner_cross(left_input: const RegexInnerSequence&, right_input: const RegexInnerSequence&) -> RegexInnerSequence {
    var first = regex_inner_clone(left_input);
    var second = regex_inner_clone(right_input);
    if !second.Prefix { return regex_inner_choose(first, second); }
    if !first.Infinite && !second.Infinite && first.Count * second.Count > 64 {
        regex_inner_make_infinite(second);
    }
    regex_inner_cross_forward(first, second);
    regex_inner_keep_first_bytes(first, 100);
    return first;
}

fn regex_inner_suffix_candidates_cover(candidates: const RegexInnerSequence&, literals: const RegexInnerSequence&) -> bool {
    if candidates.Infinite || literals.Infinite || candidates.Count == 0 || literals.Count == 0 { return false; }
    var literal_offset = 0;
    for literal_index in literals.Count {
        let literal = regex_inner_entry_bytes(literals.Data, literal_offset);
        var candidate_offset = 0;
        var covered = false;
        for candidate_index in candidates.Count {
            let candidate = regex_inner_entry_bytes(candidates.Data, candidate_offset);
            if candidate.len <= literal.len && literal[literal.len - candidate.len..] == candidate {
                covered = true;
                break;
            }
            candidate_offset = regex_inner_entry_end(candidates.Data, candidate_offset);
        }
        if !covered { return false; }
        literal_offset = regex_inner_entry_end(literals.Data, literal_offset);
    }
    return true;
}

fn regex_inner_union(first_input: const RegexInnerSequence&, second_input: const RegexInnerSequence&) -> RegexInnerSequence {
    var left = regex_inner_clone(first_input);
    var right = regex_inner_clone(second_input);
    if left.Infinite || right.Infinite { return regex_inner_infinite(); }
    if !left.Prefix && regex_inner_is_inexact(left) && right.Prefix
        && regex_inner_suffix_candidates_cover(left, right) { return left; }
    if !right.Prefix && regex_inner_is_inexact(right) && left.Prefix
        && regex_inner_suffix_candidates_cover(right, left) { return right; }
    if left.Count + right.Count > 64 {
        regex_inner_keep_first_bytes(left, 4);
        regex_inner_keep_first_bytes(right, 4);
        regex_inner_dedup(left);
        regex_inner_dedup(right);
        if left.Count + right.Count > 64 { regex_inner_make_infinite(right); }
    }
    let prefix = left.Prefix && right.Prefix;
    var result = regex_inner_clone(left);
    var offset = 0;
    for index in right.Count {
        regex_inner_push(result, regex_inner_entry_bytes(right.Data, offset), regex_inner_entry_exact(right.Data, offset));
        offset = regex_inner_entry_end(right.Data, offset);
    }
    regex_inner_dedup(result);
    result.Prefix = prefix;
    return result;
}

fn regex_inner_repeat(subsequence_input: const RegexInnerSequence&, minimum: i64, maximum: i64, greedy: bool) -> RegexInnerSequence {
    if minimum == 0 && maximum == 0 { return regex_inner_empty_literal(); }
    if minimum == 0 {
        var optional = regex_inner_clone(subsequence_input);
        if maximum != 1 { regex_inner_make_inexact(optional); }
        var empty = regex_inner_empty_literal();
        if !greedy {
            var swap = regex_inner_clone(optional);
            optional = regex_inner_clone(empty);
            empty = regex_inner_clone(swap);
        }
        return regex_inner_union(optional, empty);
    }
    if maximum >= 0 && minimum == maximum {
        var seq = regex_inner_empty_literal();
        let count = if minimum < 10 { minimum } else { 10 };
        for index in count {
            if regex_inner_is_inexact(seq) { break; }
            let next = regex_inner_cross(seq, subsequence_input);
            seq = copy(next);
        }
        if minimum > 10 { regex_inner_make_inexact(seq); }
        return seq;
    }
    if maximum >= 0 && minimum < maximum {
        var seq = regex_inner_empty_literal();
        let count = if minimum < 10 { minimum } else { 10 };
        for index in count {
            if regex_inner_is_inexact(seq) { break; }
            let next = regex_inner_cross(seq, subsequence_input);
            seq = copy(next);
        }
        regex_inner_make_inexact(seq);
        return seq;
    }
    var seq = regex_inner_clone(subsequence_input);
    regex_inner_make_inexact(seq);
    return seq;
}

fn regex_inner_summary(pattern: const u8[:], output: u8[>..]&) {
    var parser = RegexInnerParser { Pattern: pattern, .. };
    var seq = regex_inner_parse_alternation(parser);
    regex_inner_optimize(seq);
    if !regex_inner_is_good(seq) { regex_inner_make_infinite(seq); }
    if seq.Infinite { output.append("*"); return; }
    var offset = 0;
    for index in seq.Count {
        if index > 0 { output.push('|'); }
        output.append(if regex_inner_entry_exact(seq.Data, offset) { "E:" } else { "I:" });
        output.append(regex_inner_entry_bytes(seq.Data, offset));
        offset = regex_inner_entry_end(seq.Data, offset);
    }
}

fn regex_inner_literal_summary(pattern: const u8[:], output: u8[>..]&) {
    regex_inner_summary(pattern, output);
}

fn regex_inner_is_hex(byte: u8) -> bool {
    return (byte >= '0' && byte <= '9') || (byte >= 'a' && byte <= 'f') || (byte >= 'A' && byte <= 'F');
}

fn regex_inner_hex_value(byte: u8) -> i64 {
    if byte >= '0' && byte <= '9' { return (byte - '0') as i64; }
    if byte >= 'a' && byte <= 'f' { return (byte - 'a' + 10) as i64; }
    if byte >= 'A' && byte <= 'F' { return (byte - 'A' + 10) as i64; }
    return -1;
}

fn regex_inner_has_codepoint(values: const i64[:], codepoint: i64) -> bool {
    for value in values { if value == codepoint { return true; } }
    return false;
}

fn regex_inner_sort_unique_codepoints(values: i64[>..]&) {
    for index in 1..values.len {
        var cursor = index;
        while cursor > 0 && values[cursor - 1] > values[cursor] {
            let swap = values[cursor - 1];
            values[cursor - 1] = values[cursor];
            values[cursor] = swap;
            cursor--;
        }
    }
    if values.len < 2 { return; }
    var output: i64[>..] = [];
    for value in values {
        if output.len == 0 || output[output.len - 1] != value { output.push(value); }
    }
    values = [];
    values.append(output);
}

fn regex_inner_case_variants(codepoint: i64, unicode: bool) -> i64[>..] {
    var variants: i64[>..] = [];
    variants.push(codepoint);
    if !unicode {
        if codepoint >= 'A' && codepoint <= 'Z' { variants.push(codepoint + ('a' - 'A')); }
        else if codepoint >= 'a' && codepoint <= 'z' { variants.push(codepoint - ('a' - 'A')); }
        regex_inner_sort_unique_codepoints(variants);
        return variants;
    }
    let pair_count = UNICODE_CASEFOLD_PAIRS.len / 2;
    var changed = true;
    var passes = 0;
    while changed && passes < 4 {
        changed = false;
        for pair_index in pair_count {
            let source = UNICODE_CASEFOLD_PAIRS[pair_index * 2];
            let variant = UNICODE_CASEFOLD_PAIRS[pair_index * 2 + 1];
            let source_present = regex_inner_has_codepoint(variants, source);
            let variant_present = regex_inner_has_codepoint(variants, variant);
            if source_present && !variant_present {
                variants.push(variant);
                changed = true;
            } else if variant_present && !source_present {
                variants.push(source);
                changed = true;
            }
        }
        passes++;
    }
    regex_inner_sort_unique_codepoints(variants);
    return variants;
}

fn regex_inner_codepoint_bytes(codepoint: i64, unicode: bool) -> u8[>..] {
    var bytes: u8[>..] = [];
    if !unicode && codepoint <= 0xff { bytes.push(codepoint as u8); }
    else { append_utf8_codepoint(bytes, codepoint); }
    return bytes;
}

fn regex_inner_literal_codepoint(codepoint: i64, original: const u8[:], parser: const RegexInnerParser&) -> RegexInnerSequence {
    if !parser.CaseInsensitive { return regex_inner_singleton(original, true); }
    let variants = regex_inner_case_variants(codepoint, parser.Unicode);
    var seq = regex_inner_empty();
    for variant in variants {
        let bytes = regex_inner_codepoint_bytes(variant, parser.Unicode);
        regex_inner_push(seq, bytes, true);
    }
    return seq;
}

fn regex_inner_read_class_codepoint(parser: RegexInnerParser&, codepoint: i64&) -> bool {
    if parser.Position >= parser.Pattern.len { return false; }
    if parser.Pattern[parser.Position] != '\\' {
        let length = utf8_sequence_length(parser.Pattern, parser.Position);
        codepoint = decode_utf8_codepoint(parser.Pattern, parser.Position, length);
        parser.Position += length;
        return true;
    }
    parser.Position++;
    if parser.Position >= parser.Pattern.len { return false; }
    let escaped = parser.Pattern[parser.Position];
    parser.Position++;
    if escaped == 'n' { codepoint = 10; return true; }
    if escaped == 'r' { codepoint = 13; return true; }
    if escaped == 't' { codepoint = 9; return true; }
    if escaped == 'f' { codepoint = 12; return true; }
    if escaped == 'v' { codepoint = 11; return true; }
    if escaped == 'x' {
        if parser.Position + 2 > parser.Pattern.len
            || !regex_inner_is_hex(parser.Pattern[parser.Position])
            || !regex_inner_is_hex(parser.Pattern[parser.Position + 1]) { return false; }
        codepoint = regex_inner_hex_value(parser.Pattern[parser.Position]) * 16
            + regex_inner_hex_value(parser.Pattern[parser.Position + 1]);
        parser.Position += 2;
        return true;
    }
    if escaped == 'u' {
        let value, consumed, ok = parse_unicode_regex_escape(parser.Pattern, parser.Position - 2);
        if !ok { return false; }
        codepoint = value;
        parser.Position = parser.Position - 2 + consumed;
        return true;
    }
    if escaped == 'd' || escaped == 'D' || escaped == 's' || escaped == 'S'
        || escaped == 'w' || escaped == 'W' || escaped == 'p' || escaped == 'P' { return false; }
    codepoint = escaped as i64;
    return true;
}

fn regex_inner_parse_class_part(
    parser: RegexInnerParser&, values: i64[>..]&, exceeded: bool&,
) -> bool {
    while parser.Position < parser.Pattern.len {
        if parser.Pattern[parser.Position] == ']' { break; }
        if parser.Position + 1 < parser.Pattern.len && parser.Pattern[parser.Position] == '&'
            && parser.Pattern[parser.Position + 1] == '&' { break; }
        if parser.Pattern[parser.Position] == '\\' && parser.Position + 1 < parser.Pattern.len {
            let escape = parser.Pattern[parser.Position + 1];
            if escape == 'd' {
                parser.Position += 2;
                if values.len + 10 > 10 { exceeded = true; }
                else { for digit in 10 { values.push('0' as i64 + digit); } }
                continue;
            }
            if escape == 'D' || escape == 's' || escape == 'S' || escape == 'w' || escape == 'W'
                || escape == 'p' || escape == 'P' { return false; }
        }
        var first: i64 = 0;
        if !regex_inner_read_class_codepoint(parser, first) { return false; }
        if parser.Position + 1 < parser.Pattern.len && parser.Pattern[parser.Position] == '-'
            && parser.Pattern[parser.Position + 1] != ']' {
            parser.Position++;
            var last: i64 = 0;
            if !regex_inner_read_class_codepoint(parser, last) { return false; }
            if last < first { return false; }
            if last - first + 1 + values.len > 10 { exceeded = true; }
            else { for codepoint in first..(last + 1) { values.push(codepoint); } }
        } else {
            if values.len >= 10 { exceeded = true; }
            else { values.push(first); }
        }
    }
    return true;
}

fn regex_inner_intersect_codepoints(left: i64[>..]&, right: const i64[:]) {
    var intersection: i64[>..] = [];
    for value in left { if regex_inner_has_codepoint(right, value) { intersection.push(value); } }
    left = [];
    left.append(intersection);
}

fn regex_inner_parse_class(parser: RegexInnerParser&) -> RegexInnerSequence {
    parser.Position++;
    var negated = false;
    if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == '^' {
        negated = true;
        parser.Position++;
    }
    var values: i64[>..] = [];
    var exceeded = false;
    if !regex_inner_parse_class_part(parser, values, exceeded) { return regex_inner_infinite(); }
    while parser.Position + 1 < parser.Pattern.len && parser.Pattern[parser.Position] == '&'
        && parser.Pattern[parser.Position + 1] == '&' {
        parser.Position += 2;
        var right: i64[>..] = [];
        var right_exceeded = false;
        if !regex_inner_parse_class_part(parser, right, right_exceeded) { return regex_inner_infinite(); }
        exceeded = exceeded || right_exceeded;
        regex_inner_intersect_codepoints(values, right);
    }
    if parser.Position >= parser.Pattern.len || parser.Pattern[parser.Position] != ']' { return regex_inner_infinite(); }
    parser.Position++;
    if negated || exceeded { return regex_inner_infinite(); }
    if parser.CaseInsensitive {
        var folded: i64[>..] = [];
        for codepoint in values {
            let variants = regex_inner_case_variants(codepoint, parser.Unicode);
            for variant in variants {
                if !regex_inner_has_codepoint(folded, variant) {
                    if folded.len >= 10 { return regex_inner_infinite(); }
                    folded.push(variant);
                }
            }
        }
        values = [];
        values.append(folded);
    }
    regex_inner_sort_unique_codepoints(values);
    if values.len > 10 { return regex_inner_infinite(); }
    var seq = regex_inner_empty();
    for codepoint in values {
        let bytes = regex_inner_codepoint_bytes(codepoint, parser.Unicode);
        regex_inner_push(seq, bytes, true);
    }
    return seq;
}

recursive fn regex_inner_parse_group(parser: RegexInnerParser&) -> RegexInnerSequence {
    parser.Position++;
    if parser.Position >= parser.Pattern.len || parser.Pattern[parser.Position] != '?' {
        let body = regex_inner_parse_alternation(parser);
        if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == ')' { parser.Position++; }
        else { parser.Failed = true; }
        return body;
    }
    parser.Position++;
    if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == ':' {
        parser.Position++;
        let body = regex_inner_parse_alternation(parser);
        if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == ')' { parser.Position++; }
        else { parser.Failed = true; }
        return body;
    }
    let old_case = parser.CaseInsensitive;
    let old_unicode = parser.Unicode;
    var enable = true;
    while parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] != ':'
        && parser.Pattern[parser.Position] != ')' {
        let flag = parser.Pattern[parser.Position];
        parser.Position++;
        if flag == '-' { enable = false; }
        else if flag == 'i' { parser.CaseInsensitive = enable; }
        else if flag == 'u' { parser.Unicode = enable; }
    }
    if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == ')' {
        parser.Position++;
        return regex_inner_empty_literal();
    }
    if parser.Position >= parser.Pattern.len || parser.Pattern[parser.Position] != ':' {
        parser.Failed = true;
        return regex_inner_infinite();
    }
    parser.Position++;
    let body = regex_inner_parse_alternation(parser);
    if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == ')' { parser.Position++; }
    else { parser.Failed = true; }
    parser.CaseInsensitive = old_case;
    parser.Unicode = old_unicode;
    return body;
}

fn regex_inner_parse_escape(parser: RegexInnerParser&) -> RegexInnerSequence {
    let start = parser.Position;
    parser.Position++;
    if parser.Position >= parser.Pattern.len { parser.Failed = true; return regex_inner_infinite(); }
    let escaped = parser.Pattern[parser.Position];
    parser.Position++;
    if escaped == 'A' || escaped == 'z' || escaped == 'b' || escaped == 'B' { return regex_inner_empty_literal(); }
    if escaped == 'd' || escaped == 'D' || escaped == 's' || escaped == 'S'
        || escaped == 'w' || escaped == 'W' || escaped == 'p' || escaped == 'P' {
        if (escaped == 'p' || escaped == 'P') && parser.Position < parser.Pattern.len
            && parser.Pattern[parser.Position] == '{' {
            while parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] != '}' { parser.Position++; }
            if parser.Position < parser.Pattern.len { parser.Position++; }
        }
        return regex_inner_infinite();
    }
    if escaped == 'n' { return regex_inner_literal_codepoint(10, "\n", parser); }
    if escaped == 'r' { return regex_inner_literal_codepoint(13, "\r", parser); }
    if escaped == 't' { return regex_inner_literal_codepoint(9, "\t", parser); }
    if escaped == 'f' { return regex_inner_literal_codepoint(12, "\x0c", parser); }
    if escaped == 'v' { return regex_inner_literal_codepoint(11, "\x0b", parser); }
    var codepoint: i64     = 0;
    var bytes:     u8[>..] = [];
    if escaped == 'x' {
        if parser.Position + 2 > parser.Pattern.len
            || !regex_inner_is_hex(parser.Pattern[parser.Position])
            || !regex_inner_is_hex(parser.Pattern[parser.Position + 1]) {
            parser.Failed = true;
            return regex_inner_infinite();
        }
        codepoint = regex_inner_hex_value(parser.Pattern[parser.Position]) * 16
            + regex_inner_hex_value(parser.Pattern[parser.Position + 1]);
        parser.Position += 2;
        if !parser.Unicode && codepoint <= 0xff { bytes.push(codepoint as u8); }
        else { append_utf8_codepoint(bytes, codepoint); }
    } else if escaped == 'u' {
        codepoint, parser.Position, parser.Failed = regex_inner_unicode_escape(parser.Pattern, start);
        if parser.Failed { return regex_inner_infinite(); }
        if !parser.Unicode && codepoint <= 0xff { bytes.push(codepoint as u8); }
        else { append_utf8_codepoint(bytes, codepoint); }
    } else {
        codepoint = escaped as i64;
        bytes.push(escaped);
    }
    return regex_inner_literal_codepoint(codepoint, bytes, parser);
}

fn regex_inner_unicode_escape(pattern: const u8[:], start: i64) -> i64, i64, bool {
    let value, consumed, ok = parse_unicode_regex_escape(pattern, start);
    if !ok { return 0, start, true; }
    return value, start + consumed, false;
}

recursive fn regex_inner_parse_atom(parser: RegexInnerParser&) -> RegexInnerSequence {
    if parser.Position >= parser.Pattern.len { return regex_inner_empty_literal(); }
    let byte = parser.Pattern[parser.Position];
    if byte == '(' { return regex_inner_parse_group(parser); }
    if byte == '[' { return regex_inner_parse_class(parser); }
    if byte == '\\' { return regex_inner_parse_escape(parser); }
    if byte == '.' { parser.Position++; return regex_inner_infinite(); }
    if byte == '^' || byte == '$' { parser.Position++; return regex_inner_empty_literal(); }
    let length = utf8_sequence_length(parser.Pattern, parser.Position);
    let codepoint = decode_utf8_codepoint(parser.Pattern, parser.Position, length);
    let bytes = parser.Pattern[parser.Position..parser.Position + length];
    parser.Position += length;
    return regex_inner_literal_codepoint(codepoint, bytes, parser);
}

recursive fn regex_inner_parse_quantified(parser: RegexInnerParser&) -> RegexInnerSequence {
    var seq = regex_inner_parse_atom(parser);
    while parser.Position < parser.Pattern.len {
        let start = parser.Position;
        let quantifier = parser.Pattern[parser.Position];
        var minimum: i64 = 0;
        var maximum: i64 = -1;
        var greedy = true;
        if quantifier == '?' { minimum = 0; maximum = 1; parser.Position++; }
        else if quantifier == '*' { minimum = 0; maximum = -1; parser.Position++; }
        else if quantifier == '+' { minimum = 1; maximum = -1; parser.Position++; }
        else if quantifier == '{' {
            parser.Position++;
            if parser.Position >= parser.Pattern.len || parser.Pattern[parser.Position] < '0' || parser.Pattern[parser.Position] > '9' {
                parser.Position = start;
                break;
            }
            minimum = 0;
            while parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] >= '0' && parser.Pattern[parser.Position] <= '9' {
                if minimum < 1_000_000_000 { minimum = minimum * 10 + (parser.Pattern[parser.Position] - '0') as i64; }
                parser.Position++;
            }
            maximum = minimum;
            if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == ',' {
                parser.Position++;
                maximum = -1;
                if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] >= '0' && parser.Pattern[parser.Position] <= '9' {
                    maximum = 0;
                    while parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] >= '0' && parser.Pattern[parser.Position] <= '9' {
                        if maximum < 1_000_000_000 { maximum = maximum * 10 + (parser.Pattern[parser.Position] - '0') as i64; }
                        parser.Position++;
                    }
                }
            }
            if parser.Position >= parser.Pattern.len || parser.Pattern[parser.Position] != '}' {
                parser.Position = start;
                break;
            }
            parser.Position++;
        } else { break; }
        if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == '?' {
            greedy = false;
            parser.Position++;
        }
        seq = regex_inner_repeat(seq, minimum, maximum, greedy);
    }
    return seq;
}

recursive fn regex_inner_parse_concat(parser: RegexInnerParser&) -> RegexInnerSequence {
    var seq = regex_inner_empty_literal();
    var previous = regex_inner_empty();
    var has_previous = false;
    while parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] != ')'
        && parser.Pattern[parser.Position] != '|' {
        if regex_inner_is_inexact(seq) {
            if !seq.Infinite && seq.Count == 0 {
                regex_inner_parse_quantified(parser);
                continue;
            }
            if regex_inner_is_really_good(seq) { return seq; }
            if has_previous {
                let chosen = regex_inner_choose(previous, seq);
                previous = copy(chosen);
            }
            else { previous = regex_inner_clone(seq); has_previous = true; }
            seq = regex_inner_empty_literal();
            seq.Prefix = false;
        }
        let atom = regex_inner_parse_quantified(parser);
        seq = regex_inner_cross(seq, atom);
    }
    if has_previous { return regex_inner_choose(previous, seq); }
    return seq;
}

recursive fn regex_inner_parse_alternation(parser: RegexInnerParser&) -> RegexInnerSequence {
    var seq = regex_inner_empty();
    while true {
        let branch = regex_inner_parse_concat(parser);
        seq = regex_inner_union(seq, branch);
        if seq.Infinite { break; }
        if parser.Position < parser.Pattern.len && parser.Pattern[parser.Position] == '|' {
            parser.Position++;
            continue;
        }
        break;
    }
    return seq;
}

fn regex_inner_common_prefix_length(seq: const RegexInnerSequence&) -> i64 {
    if seq.Infinite || seq.Count == 0 { return -1; }
    let first_offset = 0;
    let first = regex_inner_entry_bytes(seq.Data, first_offset);
    var common = first.len;
    var offset = regex_inner_entry_end(seq.Data, first_offset);
    for index in 1..seq.Count {
        let bytes = regex_inner_entry_bytes(seq.Data, offset);
        if bytes.len < common { common = bytes.len; }
        var cursor = 0;
        while cursor < common && bytes[cursor] == first[cursor] { cursor++; }
        common = cursor;
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    return common;
}

fn regex_inner_preference_minimize(seq: RegexInnerSequence&) {
    if seq.Infinite || seq.Count < 2 { return; }
    var output = regex_inner_empty();
    var offset = 0;
    for index in seq.Count {
        let bytes = regex_inner_entry_bytes(seq.Data, offset);
        var has_prefix = false;
        var previous_offset = 0;
        for previous_index in output.Count {
            let previous = regex_inner_entry_bytes(output.Data, previous_offset);
            if previous.len <= bytes.len && bytes[..previous.len] == previous { has_prefix = true; break; }
            previous_offset = regex_inner_entry_end(output.Data, previous_offset);
        }
        if !has_prefix { regex_inner_push(output, bytes, regex_inner_entry_exact(seq.Data, offset)); }
        offset = regex_inner_entry_end(seq.Data, offset);
    }
    regex_inner_copy_data(seq, output.Data, output.DataLength);
    seq.Count = output.Count;
}

fn regex_inner_optimize(seq: RegexInnerSequence&) {
    if seq.Infinite { return; }
    if regex_inner_has_empty(seq) { regex_inner_make_infinite(seq); return; }
    regex_inner_preference_minimize(seq);
    let common = regex_inner_common_prefix_length(seq);
    if common > 0 {
        let first_offset = 0;
        let first = regex_inner_entry_bytes(seq.Data, first_offset);
        if seq.Count > 1 && common <= 3 && regex_inner_rank_below_200(first[0]) {
            regex_inner_keep_first_bytes(seq, 1);
            regex_inner_dedup(seq);
            return;
        }
        let fast_exact = regex_inner_is_exact(seq) && seq.Count <= 16;
        if common > 4 || (common > 1 && !fast_exact) {
            regex_inner_keep_first_bytes(seq, common);
            regex_inner_dedup(seq);
        }
    }
    if regex_inner_has_poison(seq) { regex_inner_make_infinite(seq); }
}
