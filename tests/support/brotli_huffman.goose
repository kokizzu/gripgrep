namespace brotli_huffman;

const MAX_CODE_BITS = 15;
const CODE_LENGTH_ORDER:        i64[18] = [1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15];
const CODE_LENGTH_PREFIX_LEN:   i64[16] = [2, 2, 2, 3, 2, 2, 2, 4, 2, 2, 2, 3, 2, 2, 2, 4];
const CODE_LENGTH_PREFIX_VALUE: i64[16] = [0, 4, 3, 2, 0, 4, 3, 1, 0, 4, 3, 2, 0, 4, 3, 5];

fn read_bits(input: const u8[:], position: i64&, width: i64, value: u64&) -> bool {
    if width < 0 || width > 56 || position < 0 || position > input.len * 8
        || width > input.len * 8 - position { return false; }
    var result: u64 = 0;
    for offset in width {
        let bit_position = position + offset;
        let bit = ((input[bit_position / 8] as u64) >> (bit_position % 8)) & 1;
        result |= bit << offset;
    }
    position += width;
    value = result;
    return true;
}

struct Huffman {
    lengths:       u8[704]  = [0; 704],
    symbols:       u16[704] = [0; 704],
    counts:        u16[16]  = [0; 16],
    first_codes:   u16[16]  = [0; 16],
    first_offsets: u16[16]  = [0; 16],
    alphabet_size: i64      = 0,
    symbol_count:  i64      = 0,
    max_bits:      i64      = 0,
}

fn clear(huffman: Huffman&) {
    huffman.lengths = [0; 704];
    huffman.symbols = [0; 704];
    huffman.counts = [0; 16];
    huffman.first_codes = [0; 16];
    huffman.first_offsets = [0; 16];
    huffman.alphabet_size = 0;
    huffman.symbol_count = 0;
    huffman.max_bits = 0;
}

fn build(huffman: Huffman&, alphabet_size: i64) -> bool {
    if alphabet_size <= 0 || alphabet_size > 704 { return false; }
    huffman.counts = [0; 16];
    huffman.first_codes = [0; 16];
    huffman.first_offsets = [0; 16];
    huffman.symbol_count = 0;
    huffman.max_bits = 0;
    for symbol in alphabet_size {
        let length = huffman.lengths[symbol] as i64;
        if length > MAX_CODE_BITS { return false; }
        if length > 0 {
            huffman.counts[length]++;
            huffman.symbol_count++;
            if length > huffman.max_bits { huffman.max_bits = length; }
        }
    }
    huffman.alphabet_size = alphabet_size;
    if huffman.symbol_count == 0 {
        return false;
    }
    if huffman.symbol_count == 1 {
        for symbol in alphabet_size {
            if huffman.lengths[symbol] == 0 { continue; }
            huffman.symbols[0] = symbol as u16;
            huffman.lengths[symbol] = 0;
            huffman.max_bits = 0;
            return true;
        }
        return false;
    }

    var space = 1 << MAX_CODE_BITS;
    for length in 1..16 {
        space -= (huffman.counts[length] as i64) << (MAX_CODE_BITS - length);
        if space < 0 { return false; }
    }
    if space != 0 { return false; }

    var code:   i64 = 0;
    var offset: i64 = 0;
    for length in 1..16 {
        code = (code + huffman.counts[length - 1]) << 1;
        huffman.first_codes[length] = code as u16;
        huffman.first_offsets[length] = offset as u16;
        offset += huffman.counts[length];
    }
    var write_offset = 0;
    for length in 1..16 {
        for symbol in alphabet_size {
            if huffman.lengths[symbol] == length {
                huffman.symbols[write_offset] = symbol as u16;
                write_offset++;
            }
        }
    }
    return write_offset == huffman.symbol_count;
}

fn read_code_length_code_length(input: const u8[:], position: i64&, length: i64&) -> bool {
    var available = input.len * 8 - position;
    if available > 4 { available = 4; }
    if available < 2 { return false; }
    var index: u64 = 0;
    if !read_bits(input, position, available, index) { return false; }
    let used = CODE_LENGTH_PREFIX_LEN[index];
    if used > available { return false; }
    position -= available;
    var ignored: u64 = 0;
    if !read_bits(input, position, used, ignored) { return false; }
    length = CODE_LENGTH_PREFIX_VALUE[index];
    return true;
}

fn decode_symbol(input: const u8[:], position: i64&, huffman: const Huffman&, symbol: i64&) -> bool {
    if huffman.symbol_count == 1 {
        symbol = huffman.symbols[0];
        return true;
    }
    var code: i64 = 0;
    for length in 1..(huffman.max_bits + 1) {
        var bit: u64 = 0;
        if !read_bits(input, position, 1, bit) { return false; }
        code = (code << 1) | bit as i64;
        let first = huffman.first_codes[length] as i64;
        let count = huffman.counts[length] as i64;
        if code >= first && code - first < count {
            let index = huffman.first_offsets[length] + code - first;
            if index < 0 || index >= huffman.symbol_count { return false; }
            symbol = huffman.symbols[index];
            return true;
        }
    }
    return false;
}

fn read(input: const u8[:], position: i64&, alphabet_size: i64, huffman: Huffman&) -> bool {
    clear(huffman);
    if alphabet_size <= 0 || alphabet_size > 704 { return false; }
    var hskip: u64 = 0;
    if !read_bits(input, position, 2, hskip) { return false; }
    huffman.alphabet_size = alphabet_size;

    if hskip == 1 {
        var count_value: u64 = 0;
        if !read_bits(input, position, 2, count_value) { return false; }
        let symbol_count = count_value as i64 + 1;
        var alphabet_bits = 0;
        var range = 1;
        while range < alphabet_size { alphabet_bits++; range <<= 1; }
        var selected: i64[4] = [0; 4];
        for index in symbol_count {
            var selected_symbol: u64 = 0;
            if !read_bits(input, position, alphabet_bits, selected_symbol) { return false; }
            if selected_symbol >= alphabet_size as u64 { return false; }
            for prior in index {
                if selected[prior] == selected_symbol as i64 { return false; }
            }
            selected[index] = selected_symbol as i64;
        }
        var lengths: u8[4] = [0; 4];
        if symbol_count == 2 {
            lengths[0] = 1;
            lengths[1] = 1;
        } else if symbol_count == 3 {
            lengths[0] = 1;
            lengths[1] = 2;
            lengths[2] = 2;
        } else if symbol_count == 4 {
            var long_first: u64 = 0;
            if !read_bits(input, position, 1, long_first) { return false; }
            if long_first != 0 {
                lengths = [1, 2, 3, 3];
            } else {
                lengths = [2, 2, 2, 2];
            }
        }
        if symbol_count == 1 {
            huffman.lengths[selected[0]] = 1;
        } else {
            for index in symbol_count { huffman.lengths[selected[index]] = lengths[index]; }
        }
        return build(huffman, alphabet_size);
    }

    var code_lengths: u8[18] = [0; 18];
    var code_space = 32;
    var non_zero = 0;
    var start = hskip as i64;
    for order_index in start..18 {
        var length = 0;
        if !read_code_length_code_length(input, position, length) { return false; }
        let symbol = CODE_LENGTH_ORDER[order_index];
        code_lengths[symbol] = length as u8;
        if length != 0 {
            non_zero++;
            code_space -= 32 >> length;
            if code_space < 0 { return false; }
            if non_zero >= 2 && code_space == 0 { break; }
        }
    }
    if non_zero != 1 && code_space != 0 { return false; }

    var length_huffman = Huffman { .. };
    for symbol in 18 { length_huffman.lengths[symbol] = code_lengths[symbol]; }
    if !build(length_huffman, 18) { return false; }

    var symbol_index = 0;
    var code_space_left = 1 << MAX_CODE_BITS;
    var previous_non_zero = 8;
    var repeat = 0;
    var repeat_length = 0;
    while symbol_index < alphabet_size && code_space_left > 0 {
        var code_symbol = 0;
        if !decode_symbol(input, position, length_huffman, code_symbol) { return false; }
        if code_symbol <= 15 {
            repeat = 0;
            if code_symbol != 0 {
                huffman.lengths[symbol_index] = code_symbol as u8;
                previous_non_zero = code_symbol;
                code_space_left -= 1 << (MAX_CODE_BITS - code_symbol);
            }
            symbol_index++;
            continue;
        }
        if code_symbol != 16 && code_symbol != 17 { return false; }
        let extra_bits = code_symbol - 14;
        let repeated_length = if code_symbol == 16 { previous_non_zero } else { 0 };
        if repeated_length != repeat_length {
            repeat = 0;
            repeat_length = repeated_length;
        }
        let before = repeat;
        if repeat > 0 { repeat = (repeat - 2) << extra_bits; }
        var extra: u64 = 0;
        if !read_bits(input, position, extra_bits, extra) { return false; }
        repeat += extra as i64 + 3;
        let run_length = repeat - before;
        if run_length <= 0 || run_length > alphabet_size - symbol_index { return false; }
        for repeated_symbol in run_length {
            huffman.lengths[symbol_index + repeated_symbol] = repeated_length as u8;
        }
        if repeated_length != 0 {
            code_space_left -= run_length << (MAX_CODE_BITS - repeated_length);
        }
        symbol_index += run_length;
    }
    if code_space_left != 0 || symbol_index > alphabet_size { return false; }
    return build(huffman, alphabet_size);
}
