namespace brotli_decoder;

import .brotli_huffman;
import .brotli_dictionary;

// Goose test-decoder port of Burli's Brotli stream, Huffman, context-map, and
// dictionary logic. Each compressed meta-block currently uses one block type
// per category; its literal and distance context maps may select multiple trees.
const MAX_META_BLOCK_SIZE = 16777216;

const HEADER_LAST_EMPTY = 0;
const HEADER_METADATA = 1;
const HEADER_UNCOMPRESSED = 2;
const HEADER_COMPRESSED = 3;

const INSERT_BASES:        i64[24] = [0, 1, 2, 3, 4, 5, 6, 8, 10, 14, 18, 26, 34, 50, 66, 98, 130, 194, 322, 578, 1090, 2114, 6210, 22594];
const INSERT_EXTRA:        i64[24] = [0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 12, 14, 24];
const COPY_BASES:          i64[24] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198, 326, 582, 1094, 2118];
const COPY_EXTRA:          i64[24] = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 24];
const COMMAND_INSERT_BASE: i64[11] = [0, 0, 0, 0, 8, 8, 0, 16, 8, 16, 16];
const COMMAND_COPY_BASE:   i64[11] = [0, 8, 0, 8, 0, 8, 16, 0, 16, 8, 16];

fn read_bits(input: const u8[:], position: i64&, width: i64, value: u64&) -> bool {
    if width < 0 || width > 56 || position < 0 || position > input.len * 8
        || width > input.len * 8 - position { return false; }
    var result: u64 = 0;
    for offset in width {
        let bit_position = position + offset;
        let byte = input[bit_position / 8] as u64;
        let bit = (byte >> (bit_position % 8)) & 1;
        result |= bit << offset;
    }
    position += width;
    value = result;
    return true;
}

fn read_window_bits(input: const u8[:], position: i64&, window_bits: i64&) -> bool {
    var bit: u64 = 0;
    if !read_bits(input, position, 1, bit) { return false; }
    if bit == 0 {
        window_bits = 16;
        return true;
    }
    var high: u64 = 0;
    if !read_bits(input, position, 3, high) { return false; }
    if high != 0 {
        window_bits = 17 + high as i64;
        return true;
    }
    var low: u64 = 0;
    if !read_bits(input, position, 3, low) || low == 1 { return false; }
    if low == 0 {
        window_bits = 17;
        return true;
    }
    window_bits = 8 + low as i64;
    return window_bits >= 10 && window_bits <= 15;
}

fn align_to_byte(input: const u8[:], position: i64&) -> bool {
    let padding = (8 - position % 8) % 8;
    var bits: u64 = 0;
    return read_bits(input, position, padding, bits) && bits == 0;
}

fn read_meta_block_length(input: const u8[:], position: i64&, nibble_code: u64, length: i64&) -> bool {
    let nibble_count = 4 + nibble_code;
    var length_minus_one: u64 = 0;
    for index in nibble_count {
        var nibble: u64 = 0;
        if !read_bits(input, position, 4, nibble) { return false; }
        if index + 1 == nibble_count && nibble_count > 4 && nibble == 0 { return false; }
        length_minus_one |= nibble << (index * 4);
    }
    length = length_minus_one as i64 + 1;
    return length <= MAX_META_BLOCK_SIZE;
}

fn read_metadata_length(input: const u8[:], position: i64&, length: i64&) -> bool {
    var size_bytes: u64 = 0;
    if !read_bits(input, position, 2, size_bytes) { return false; }
    if size_bytes == 0 {
        length = 0;
        return true;
    }
    var length_minus_one: u64 = 0;
    for index in size_bytes {
        var byte: u64 = 0;
        if !read_bits(input, position, 8, byte) { return false; }
        if index + 1 == size_bytes && size_bytes > 1 && byte == 0 { return false; }
        length_minus_one |= byte << (index * 8);
    }
    length = length_minus_one as i64 + 1;
    return true;
}

fn read_meta_block_header(
    input:    const u8[:],
    position: i64&,
    kind:     i64&,
    length:   i64&,
    is_last:  bool&,
) -> bool {
    var bit: u64 = 0;
    if !read_bits(input, position, 1, bit) { return false; }
    is_last = bit != 0;
    if is_last {
        if !read_bits(input, position, 1, bit) { return false; }
        if bit != 0 {
            kind = HEADER_LAST_EMPTY;
            length = 0;
            return true;
        }
    }

    var nibble_code: u64 = 0;
    if !read_bits(input, position, 2, nibble_code) { return false; }
    if nibble_code == 3 {
        if !read_bits(input, position, 1, bit) || bit != 0 { return false; }
        if !read_metadata_length(input, position, length) { return false; }
        kind = HEADER_METADATA;
        return true;
    }
    if !read_meta_block_length(input, position, nibble_code, length) { return false; }
    if is_last {
        kind = HEADER_COMPRESSED;
        return true;
    }
    if !read_bits(input, position, 1, bit) { return false; }
    kind = if bit != 0 { HEADER_UNCOMPRESSED } else { HEADER_COMPRESSED };
    return true;
}

fn skip_aligned_bytes(input: const u8[:], position: i64&, length: i64) -> bool {
    if position % 8 != 0 || length < 0 { return false; }
    let byte_position = position / 8;
    if byte_position > input.len || length > input.len - byte_position { return false; }
    position += length * 8;
    return true;
}

fn check_final_padding(input: const u8[:], position: i64&) -> bool {
    let padding_bits = (8 - position % 8) % 8;
    var padding: u64 = 0;
    return read_bits(input, position, padding_bits, padding) && padding == 0;
}

fn read_var_len_u8(input: const u8[:], position: i64&, value: i64&) -> bool {
    var bit: u64 = 0;
    if !read_bits(input, position, 1, bit) { return false; }
    if bit == 0 {
        value = 0;
        return true;
    }
    var width: u64 = 0;
    if !read_bits(input, position, 3, width) { return false; }
    if width == 0 {
        value = 1;
        return true;
    }
    var extra: u64 = 0;
    if !read_bits(input, position, width as i64, extra) { return false; }
    value = (1 << width) + extra as i64;
    return true;
}

fn inverse_move_to_front(map: i64[>..]&) -> bool {
    var mtf: i64[256] = [0; 256];
    for index in 256 { mtf[index] = index; }
    for map_index in map.len {
        let value = map[map_index];
        if value < 0 || value >= mtf.len { return false; }
        let resolved = mtf[value];
        for shift in value { mtf[value - shift] = mtf[value - shift - 1]; }
        mtf[0] = resolved;
        map[map_index] = resolved;
    }
    return true;
}

fn read_context_map(
    input:      const u8[:],
    position:   i64&,
    size:       i64,
    tree_count: i64,
    map:        i64[>..]&,
) -> bool {
    if size < 0 || size > 16384 || tree_count <= 0 || tree_count > 256 { return false; }
    map.resize(0, 0);
    if tree_count == 1 {
        map.resize(size, 0);
        return true;
    }

    var bit: u64 = 0;
    if !read_bits(input, position, 1, bit) { return false; }
    var rlemax: i64 = 0;
    if bit != 0 {
        var encoded_rlemax: u64 = 0;
        if !read_bits(input, position, 4, encoded_rlemax) { return false; }
        rlemax = encoded_rlemax as i64 + 1;
    }
    var code = brotli_huffman::Huffman { .. };
    if !brotli_huffman::read(input, position, tree_count + rlemax, code) { return false; }
    while map.len < size {
        var symbol = 0;
        if !brotli_huffman::decode_symbol(input, position, code, symbol) { return false; }
        if rlemax != 0 && symbol >= 1 && symbol <= rlemax {
            var extra: u64 = 0;
            if !read_bits(input, position, symbol, extra) { return false; }
            let repeat = (1 << symbol) + extra as i64;
            if repeat > size - map.len { return false; }
            for _ in repeat { map.push(0); }
        } else {
            let tree_index = if rlemax == 0 { symbol } else { symbol - rlemax };
            if tree_index < 0 || tree_index >= tree_count { return false; }
            map.push(tree_index);
        }
    }
    if !read_bits(input, position, 1, bit) { return false; }
    return bit == 0 || inverse_move_to_front(map);
}

fn read_huffman_trees(
    input:         const u8[:],
    position:      i64&,
    count:         i64,
    alphabet_size: i64,
    trees:         brotli_huffman::Huffman[>..]&,
) -> bool {
    if count <= 0 || count > 256 { return false; }
    trees.resize(0, brotli_huffman::Huffman { .. });
    for _ in count {
        var tree = brotli_huffman::Huffman { .. };
        if !brotli_huffman::read(input, position, alphabet_size, tree) { return false; }
        trees.push(tree);
    }
    return true;
}

fn read_single_block_compressed_header(
    input:                const u8[:],
    position:             i64&,
    literal_trees:        brotli_huffman::Huffman[>..]&,
    command_tree:         brotli_huffman::Huffman&,
    distance_trees:       brotli_huffman::Huffman[>..]&,
    literal_context_map:  i64[>..]&,
    distance_context_map: i64[>..]&,
    context_mode:         i64&,
    npostfix_out:         i64&,
    ndirect_out:          i64&,
    distance_alphabet:    i64&,
) -> bool {
    var block_types: i64 = 0;
    if !read_var_len_u8(input, position, block_types) || block_types != 0 { return false; }
    if !read_var_len_u8(input, position, block_types) || block_types != 0 { return false; }
    if !read_var_len_u8(input, position, block_types) || block_types != 0 { return false; }

    var npostfix: u64 = 0;
    var ndirect:  u64 = 0;
    if !read_bits(input, position, 2, npostfix) || !read_bits(input, position, 4, ndirect) { return false; }
    let direct_codes = ndirect << npostfix;
    npostfix_out = npostfix as i64;
    ndirect_out = direct_codes as i64;

    var context_mode_value: u64 = 0;
    if !read_bits(input, position, 2, context_mode_value) { return false; }
    context_mode = context_mode_value as i64;
    var literal_tree_count: i64 = 0;
    if !read_var_len_u8(input, position, literal_tree_count) { return false; }
    literal_tree_count++;
    if !read_context_map(input, position, 64, literal_tree_count, literal_context_map) { return false; }
    var distance_tree_count: i64 = 0;
    if !read_var_len_u8(input, position, distance_tree_count) { return false; }
    distance_tree_count++;
    if !read_context_map(input, position, 4, distance_tree_count, distance_context_map) { return false; }

    distance_alphabet = 16 + direct_codes as i64 + (48 << npostfix);
    return read_huffman_trees(input, position, literal_tree_count, 256, literal_trees)
        && brotli_huffman::read(input, position, 704, command_tree)
        && read_huffman_trees(input, position, distance_tree_count, distance_alphabet, distance_trees);
}

fn push_distance(ring: i64[4]&, distance: i64) {
    ring[0] = ring[1];
    ring[1] = ring[2];
    ring[2] = ring[3];
    ring[3] = distance;
}

fn read_distance(
    input:    const u8[:],
    position: i64&,
    symbol:   i64,
    npostfix: i64,
    ndirect:  i64,
    ring:     i64[4]&,
    distance: i64&,
) -> bool {
    if symbol < 0 { return false; }
    if symbol < 16 {
        if symbol < 4 {
            distance = ring[3 - symbol];
            return distance > 0;
        }
        var base:       i64 = 0;
        var adjustment: i64 = 0;
        if symbol <= 9 {
            base = ring[3];
            let step = (symbol - 4) / 2 + 1;
            adjustment = if symbol % 2 == 0 { -step } else { step };
        } else {
            base = ring[2];
            let step = (symbol - 10) / 2 + 1;
            adjustment = if symbol % 2 == 0 { -step } else { step };
        }
        distance = base + adjustment;
        return distance > 0;
    }
    if symbol < 16 + ndirect {
        distance = symbol - 15;
        return true;
    }
    let adjusted = symbol - ndirect - 16;
    let distance_bits = 1 + (adjusted >> (npostfix + 1));
    if distance_bits > 24 { return false; }
    var extra: u64 = 0;
    if !read_bits(input, position, distance_bits, extra) { return false; }
    let high_code = adjusted >> npostfix;
    let low_code = adjusted & ((1 << npostfix) - 1);
    let offset = ((2 + (high_code & 1)) << distance_bits) - 4;
    distance = ((offset + extra as i64) << npostfix) + low_code + ndirect + 1;
    return distance > 0;
}

fn command_lengths(input: const u8[:], position: i64&, code: i64, insert_length: i64&, copy_length: i64&) -> bool {
    if code < 0 || code >= 704 { return false; }
    let low = code & 7;
    let high = (code >> 3) & 7;
    let cell = code >> 6;
    let insert_code = COMMAND_INSERT_BASE[cell] + high;
    let copy_code = COMMAND_COPY_BASE[cell] + low;
    var extra: u64 = 0;
    if !read_bits(input, position, INSERT_EXTRA[insert_code], extra) { return false; }
    insert_length = INSERT_BASES[insert_code] + extra as i64;
    if !read_bits(input, position, COPY_EXTRA[copy_code], extra) { return false; }
    copy_length = COPY_BASES[copy_code] + extra as i64;
    return true;
}

fn decode_single_block_compressed_block(
    input:                const u8[:],
    position:             i64&,
    block_length:         i64,
    output:               u8[>..]&,
    output_limit:         i64,
    literal_trees:        const brotli_huffman::Huffman[>..]&,
    command_tree:         const brotli_huffman::Huffman&,
    distance_trees:       const brotli_huffman::Huffman[>..]&,
    literal_context_map:  const i64[>..]&,
    distance_context_map: const i64[>..]&,
    context_mode:         i64,
    window_bits:          i64,
    npostfix:             i64,
    ndirect:              i64,
) -> bool {
    var produced = 0;
    var distance_ring: i64[4] = [16, 15, 11, 4];
    while produced < block_length {
        var command_code = 0;
        if !brotli_huffman::decode_symbol(input, position, command_tree, command_code) { return false; }
        var insert_length: i64 = 0;
        var copy_length:   i64 = 0;
        if !command_lengths(input, position, command_code, insert_length, copy_length)
            || insert_length > block_length - produced { return false; }
        for literal_index in insert_length {
            var previous:        u8 = 0;
            var second_previous: u8 = 0;
            if output.len > 0 { previous = output[output.len - 1]; }
            if output.len > 1 { second_previous = output[output.len - 2]; }
            let context = brotli_dictionary::literal_context(context_mode, previous, second_previous);
            if context < 0 || context >= literal_context_map.len { return false; }
            let tree_index = literal_context_map[context];
            if tree_index < 0 || tree_index >= literal_trees.len { return false; }
            var literal = 0;
            if !brotli_huffman::decode_symbol(input, position, literal_trees[tree_index], literal) { return false; }
            if output.len >= output_limit { return false; }
            output.push(literal as u8);
            produced++;
        }
        if produced == block_length { return true; }
        if copy_length < 2 { return false; }
        let reuse_last = command_code < 128;
        var distance_symbol = 0;
        let command_cell = (command_code >> 6) & 1;
        let command_low = command_code & 7;
        let distance_context = if command_cell == 1 || command_low >= 4 { 3 } else { command_low };
        let distance_tree_index = distance_context_map[distance_context];
        if distance_tree_index < 0 || distance_tree_index >= distance_trees.len { return false; }
        if !reuse_last && !brotli_huffman::decode_symbol(input, position, distance_trees[distance_tree_index], distance_symbol) { return false; }
        var distance: i64 = 0;
        if !read_distance(input, position, distance_symbol, npostfix, ndirect, distance_ring, distance) { return false; }
        let window_size = (1 << window_bits) - 16;
        let max_allowed_distance = if output.len < window_size { output.len } else { window_size };
        let remaining = block_length - produced;
        if distance <= max_allowed_distance {
            if copy_length > remaining { return false; }
            let available = output_limit - output.len;
            let bytes_to_copy = if copy_length < available { copy_length } else { available };
            for copy_index in bytes_to_copy {
                output.push(output[output.len - distance]);
                produced++;
            }
            if bytes_to_copy != copy_length { return false; }
        } else {
            var copied: i64 = 0;
            if !brotli_dictionary::append_word(
                output,
                distance,
                max_allowed_distance,
                copy_length,
                output_limit,
                remaining,
                copied,
            ) {
                produced += copied;
                return false;
            }
            produced += copied;
        }
        if distance_symbol != 0 && distance <= max_allowed_distance { push_distance(distance_ring, distance); }
        if produced > block_length { return false; }
    }
    return true;
}

fn decode_compressed_block(
    input:        const u8[:],
    position:     i64&,
    block_length: i64,
    output:       u8[>..]&,
    output_limit: i64,
    window_bits:  i64,
) -> bool {
    var literal_trees: brotli_huffman::Huffman[>..] = [];
    var command_tree = brotli_huffman::Huffman { .. };
    var distance_trees:       brotli_huffman::Huffman[>..] = [];
    var literal_context_map:  i64[>..]                     = [];
    var distance_context_map: i64[>..]                     = [];
    var context_mode:         i64                          = 0;
    var npostfix:             i64                          = 0;
    var ndirect:              i64                          = 0;
    var distance_alphabet:    i64                          = 0;
    if !read_single_block_compressed_header(
        input,
        position,
        literal_trees,
        command_tree,
        distance_trees,
        literal_context_map,
        distance_context_map,
        context_mode,
        npostfix,
        ndirect,
        distance_alphabet,
    ) {
        return false;
    }
    if distance_alphabet <= 0 { return false; }
    return decode_single_block_compressed_block(
        input,
        position,
        block_length,
        output,
        output_limit,
        literal_trees,
        command_tree,
        distance_trees,
        literal_context_map,
        distance_context_map,
        context_mode,
        window_bits,
        npostfix,
        ndirect,
    );
}

fn append_aligned_bytes(
    input:        const u8[:],
    position:     i64&,
    length:       i64,
    output:       u8[>..]&,
    output_limit: i64,
) -> bool {
    if position % 8 != 0 || length < 0 || output_limit < output.len { return false; }
    let byte_position = position / 8;
    if byte_position > input.len { return false; }
    let input_available = input.len - byte_position;
    let output_available = output_limit - output.len;
    let available = if input_available < output_available { input_available } else { output_available };
    let copy_length = if length < available { length } else { available };
    for index in copy_length { output.push(input[byte_position + index]); }
    position += copy_length * 8;
    return copy_length == length;
}

// Bytes after a completed stream are ignored to preserve the behavior of the
// existing Brotli C adapter, but unused bits in its final byte must be zero.
fn decode(input: const u8[:], output: u8[>..]&, output_limit: i64) -> bool {
    output.resize(0, 0);
    if input.len == 0 || output_limit < 0 { return false; }
    var position = 0;
    var window_bits: i64 = 0;
    if !read_window_bits(input, position, window_bits) { return false; }
    loop {
        var kind = -1;
        var length: i64 = 0;
        var is_last = false;
        if !read_meta_block_header(input, position, kind, length, is_last) { return false; }
        if kind == HEADER_LAST_EMPTY { return check_final_padding(input, position); }
        if kind == HEADER_METADATA {
            if !align_to_byte(input, position) || !skip_aligned_bytes(input, position, length) { return false; }
            if is_last { return check_final_padding(input, position); }
        } else if kind == HEADER_UNCOMPRESSED {
            if !align_to_byte(input, position)
                || !append_aligned_bytes(input, position, length, output, output_limit) { return false; }
        } else {
            if !decode_compressed_block(input, position, length, output, output_limit, window_bits) { return false; }
            if is_last { return check_final_padding(input, position); }
        }
    }
}
