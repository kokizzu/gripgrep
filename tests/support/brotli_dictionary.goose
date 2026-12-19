namespace brotli_dictionary;

import .brotli_dictionary_tables;

fn literal_context(mode: i64, previous: u8, second_previous: u8) -> i64 {
    if mode < 0 || mode >= 4 || brotli_dictionary_tables::CONTEXT_LOOKUP.len != 2048 { return -1; }
    let base = mode * 512;
    let a = brotli_dictionary_tables::CONTEXT_LOOKUP[base + previous];
    let b = brotli_dictionary_tables::CONTEXT_LOOKUP[base + 256 + second_previous];
    return (a | b) & 63;
}

fn append_affix(bytes: u8[>..]&, offset: i64) {
    var index = offset;
    while index < brotli_dictionary_tables::PREFIX_SUFFIX.len && brotli_dictionary_tables::PREFIX_SUFFIX[index] != 0 {
        bytes.push(brotli_dictionary_tables::PREFIX_SUFFIX[index]);
        index++;
    }
}

fn uppercase_one(bytes: u8[>..]&, position: i64&, end: i64) -> bool {
    if position >= end { return false; }
    let first = bytes[position];
    if first < 0xc0 {
        if first >= 'a' && first <= 'z' { bytes[position] ^= 32; }
        position++;
        return true;
    }
    if first < 0xe0 {
        if position + 1 >= end { return false; }
        bytes[position + 1] ^= 32;
        position += 2;
        return true;
    }
    if position + 2 >= end { return false; }
    bytes[position + 2] ^= 5;
    position += 3;
    return true;
}

fn append_word(
    output:               u8[>..]&,
    distance:             i64,
    max_allowed_distance: i64,
    word_length:          i64,
    output_limit:         i64,
    meta_block_remaining: i64,
    copied:               i64&,
) -> bool {
    copied = 0;
    if word_length < 4 || word_length > 24 || distance <= max_allowed_distance
        || output_limit < output.len || meta_block_remaining < 0 { return false; }
    let word_id = distance - max_allowed_distance - 1;
    let size_bits = brotli_dictionary_tables::DICTIONARY_SIZE_BITS[word_length] as i64;
    let word_count = 1 << size_bits;
    let word_index = word_id & (word_count - 1);
    let transform_index = word_id >> size_bits;
    if transform_index < 0 || transform_index >= 121 { return false; }
    let dictionary_offset = brotli_dictionary_tables::DICTIONARY_OFFSETS[word_length] + word_index * word_length;
    if dictionary_offset < 0 || dictionary_offset + word_length > brotli_dictionary_tables::STATIC_DICTIONARY.len { return false; }

    let kind = brotli_dictionary_tables::TRANSFORM_KINDS[transform_index] as i64;
    var word_start = 0;
    var word_end = word_length;
    if kind >= 12 {
        word_start = kind - 11;
        if word_start > word_end { word_start = word_end; }
    } else if kind >= 1 && kind <= 9 {
        word_end -= kind;
        if word_end < 0 { word_end = 0; }
    }
    if word_start > word_end { word_start = word_end; }

    var transformed: u8[>..] = [];
    append_affix(transformed, brotli_dictionary_tables::PREFIX_OFFSETS[transform_index]);
    let transformed_word_start = transformed.len;
    for index in word_start..word_end {
        transformed.push(brotli_dictionary_tables::STATIC_DICTIONARY[dictionary_offset + index]);
    }
    let transformed_word_end = transformed.len;
    if kind == 10 || kind == 11 {
        var position = transformed_word_start;
        if !uppercase_one(transformed, position, transformed_word_end) { return false; }
        if kind == 11 {
            while position < transformed_word_end {
                if !uppercase_one(transformed, position, transformed_word_end) { return false; }
            }
        }
    }
    append_affix(transformed, brotli_dictionary_tables::SUFFIX_OFFSETS[transform_index]);

    if transformed.len > meta_block_remaining { return false; }
    let available = output_limit - output.len;
    copied = if transformed.len < available { transformed.len } else { available };
    for index in copied { output.push(transformed[index]); }
    return copied == transformed.len;
}
