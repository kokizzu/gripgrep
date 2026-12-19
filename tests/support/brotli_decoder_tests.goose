import os;
import .brotli_decoder;
import .brotli_dictionary;
import .brotli_huffman;

var brotli_test_cases = 0;

fn brotli_test_fail(id: const u8[:], detail: const u8[:]) {
    print(str("BROTLI_TEST_FAILED ", id, ": ", detail, "\n"));
    exit(1);
}

fn brotli_test_pass(id: const u8[:]) {
    brotli_test_cases++;
    print(str("BROTLI_TEST ", id, "\n"));
}

fn brotli_test_require(id: const u8[:], condition: bool, detail: const u8[:]) {
    if !condition { brotli_test_fail(id, detail); }
    brotli_test_pass(id);
}

fn brotli_test_bytes_equal(left: const u8[:], right: const u8[:]) -> bool {
    if left.len != right.len { return false; }
    for index in left.len {
        if left[index] != right[index] { return false; }
    }
    return true;
}

fn brotli_test_stored_stream() -> u8[>..] {
    return [0x50, 0x00, 0x10, 's', 't', 'o', 'r', 'e', 'd', 0x03];
}

fn brotli_test_append_bits(bytes: u8[>..]&, bit_position: i64&, value: u64, width: i64) {
    for offset in width {
        if bit_position % 8 == 0 { bytes.push(0); }
        if ((value >> offset) & 1) != 0 {
            bytes[bit_position / 8] |= (1 as u8) << (bit_position % 8);
        }
        bit_position++;
    }
}

fn brotli_test_append_one_symbol_tree(bytes: u8[>..]&, bit_position: i64&, symbol: u64, alphabet_bits: i64) {
    brotli_test_append_bits(bytes, bit_position, 1, 2);
    brotli_test_append_bits(bytes, bit_position, 0, 2);
    brotli_test_append_bits(bytes, bit_position, symbol, alphabet_bits);
}

fn brotli_test_compressed_one_literal() -> u8[>..] {
    var stream: u8[>..] = [];
    var bit_position = 0;
    // A one-byte final compressed meta-block containing one literal 'A'.
    brotli_test_append_bits(stream, bit_position, 0, 1);
    brotli_test_append_bits(stream, bit_position, 1, 1);
    brotli_test_append_bits(stream, bit_position, 0, 1);
    brotli_test_append_bits(stream, bit_position, 0, 2);
    brotli_test_append_bits(stream, bit_position, 0, 16);
    // One block type in each category; no postfix/direct distance codes.
    brotli_test_append_bits(stream, bit_position, 0, 3);
    brotli_test_append_bits(stream, bit_position, 0, 2);
    brotli_test_append_bits(stream, bit_position, 0, 4);
    // Literal context mode zero, one literal tree, one distance tree.
    brotli_test_append_bits(stream, bit_position, 0, 2);
    brotli_test_append_bits(stream, bit_position, 0, 1);
    brotli_test_append_bits(stream, bit_position, 0, 1);
    // One-symbol literal, command and distance prefix codes.
    brotli_test_append_one_symbol_tree(stream, bit_position, 'A', 8);
    brotli_test_append_one_symbol_tree(stream, bit_position, 8, 10);
    brotli_test_append_one_symbol_tree(stream, bit_position, 0, 4);
    return stream;
}

fn test_bit_reader_lsb_order() {
    var position = 0;
    var value: u64 = 0;
    let first = brotli_decoder::read_bits([0x96], position, 4, value);
    brotli_test_require("bit_reader_low_nibble", first && value == 6 && position == 4, "low four bits were not read LSB first");
    let second = brotli_decoder::read_bits([0x96], position, 4, value);
    brotli_test_require("bit_reader_high_nibble", second && value == 9 && position == 8, "high four bits were not read after the low nibble");
}

fn test_bit_reader_zero_width_and_truncation() {
    var position = 3;
    var value: u64 = 7;
    let zero_width = brotli_decoder::read_bits([0xff], position, 0, value);
    brotli_test_require("bit_reader_zero_width", zero_width && value == 0 && position == 3, "zero-width read changed the position or value");
    value = 123;
    let truncated = brotli_decoder::read_bits([0xff], position, 6, value);
    brotli_test_require("bit_reader_truncated_no_advance", !truncated && value == 123 && position == 3, "truncated read changed state");
    let bad_width = brotli_decoder::read_bits([0xff], position, 57, value);
    brotli_test_require("bit_reader_width_bound", !bad_width && position == 3, "read wider than 56 bits was accepted");
}

fn test_window_bits() {
    var position = 0;
    var window_bits: i64 = 0;
    var result = brotli_decoder::read_window_bits([0x00], position, window_bits);
    brotli_test_require("window_default_16", result && window_bits == 16 && position == 1, "zero window flag did not select 16 bits");
    position = 0;
    result = brotli_decoder::read_window_bits([0x01], position, window_bits);
    brotli_test_require("window_default_17", result && window_bits == 17 && position == 7, "zero extended window did not select 17 bits");
    position = 0;
    result = brotli_decoder::read_window_bits([0x21], position, window_bits);
    brotli_test_require("window_minimum_10", result && window_bits == 10, "minimum encoded window did not select 10 bits");
    position = 0;
    result = brotli_decoder::read_window_bits([0x11], position, window_bits);
    brotli_test_require("window_large_extension_rejected", !result, "unsupported large-window marker was accepted");
}

fn test_meta_block_header_stored_length() {
    let stream = brotli_test_stored_stream();
    var position = 0;
    var window_bits: i64 = 0;
    var kind = -1;
    var length: i64 = 0;
    var is_last = true;
    let window_ok = brotli_decoder::read_window_bits(stream, position, window_bits);
    let header_ok = brotli_decoder::read_meta_block_header(stream, position, kind, length, is_last);
    brotli_test_require("stored_header_fields", window_ok && header_ok && kind == brotli_decoder::HEADER_UNCOMPRESSED && length == 6 && !is_last, "stored meta-block header fields differed");
}

fn test_decode_empty_and_stored_blocks() {
    var output: u8[>..] = [];
    let empty_ok = brotli_decoder::decode([0x06], output, 0);
    brotli_test_require("last_empty_block", empty_ok && output.len == 0, "empty final meta-block was not accepted");
    let nonzero_padding_ok = brotli_decoder::decode([0xff], output, 0);
    brotli_test_require("nonzero_final_padding_rejected", !nonzero_padding_ok, "nonzero unused bits in the final byte were accepted");
    let trailing_ok = brotli_decoder::decode([0x06, 0x01], output, 0);
    brotli_test_require("nonzero_trailing_byte_compatibility", trailing_ok && output.len == 0, "existing nonzero trailing-byte behavior changed");
    let stored_ok = brotli_decoder::decode(brotli_test_stored_stream(), output, 6);
    brotli_test_require("stored_block_status", stored_ok, "uncompressed meta-block failed");
    brotli_test_require("stored_block_output", brotli_test_bytes_equal(output, "stored"), "uncompressed meta-block output differed");
}

fn test_stored_block_output_limit() {
    var output: u8[>..] = [];
    let success = brotli_decoder::decode(brotli_test_stored_stream(), output, 6);
    brotli_test_require("stored_limit_exact", success && brotli_test_bytes_equal(output, "stored"), "output at the exact limit failed");
    let limited = brotli_decoder::decode(brotli_test_stored_stream(), output, 5);
    brotli_test_require("stored_limit_partial_failure", !limited && brotli_test_bytes_equal(output, "store"), "one-byte-under limit did not retain the allowed prefix");
}

fn test_truncated_stored_stream_prefixes() {
    let stream = brotli_test_stored_stream();
    for prefix_length in stream.len {
        var output: u8[>..] = [];
        let result = brotli_decoder::decode(stream[..prefix_length], output, 16);
        let id = str("stored_truncated_prefix_", prefix_length);
        brotli_test_require(id, !result, "truncated stored stream was accepted");
    }
}

fn test_malformed_streams() {
    var output: u8[>..] = [];
    brotli_test_require("empty_input_rejected", !brotli_decoder::decode([], output, 16), "zero-byte input was accepted");
    brotli_test_require("short_window_rejected", !brotli_decoder::decode([0x01], output, 16), "truncated window header was accepted");
    brotli_test_require("truncated_compressed_body_rejected", !brotli_decoder::decode([0x00, 0x00, 0x00], output, 16), "compressed block without its code tables was accepted");
    let partial_stream: u8[6] = [0x21, 0x03, 0x20, 0x00, 0x08, 'h'];
    let partial_ok = brotli_decoder::decode(partial_stream, output, 16);
    brotli_test_require("truncated_multitree_partial_output", !partial_ok && brotli_test_bytes_equal(output, "h"), "truncated multi-tree block did not preserve its decoded literal");
}

fn test_huffman_canonical_decode() {
    var tree = brotli_huffman::Huffman { .. };
    for symbol in 4 { tree.lengths[symbol] = 2; }
    let built = brotli_huffman::build(tree, 4);
    var position = 0;
    var symbol = -1;
    let first = brotli_huffman::decode_symbol([0xd8], position, tree, symbol);
    brotli_test_require("huffman_canonical_first", built && first && symbol == 0 && position == 2, "first canonical code did not decode");
    let second = brotli_huffman::decode_symbol([0xd8], position, tree, symbol);
    brotli_test_require("huffman_canonical_second", second && symbol == 1 && position == 4, "second canonical code did not decode");
    let third = brotli_huffman::decode_symbol([0xd8], position, tree, symbol);
    brotli_test_require("huffman_canonical_third", third && symbol == 2 && position == 6, "third canonical code did not decode");
    let fourth = brotli_huffman::decode_symbol([0xd8], position, tree, symbol);
    brotli_test_require("huffman_canonical_fourth", fourth && symbol == 3 && position == 8, "fourth canonical code did not decode");
}

fn test_huffman_single_symbol_and_invalid_tables() {
    var one = brotli_huffman::Huffman { .. };
    one.lengths[2] = 1;
    let one_built = brotli_huffman::build(one, 3);
    var position = 0;
    var symbol = -1;
    let one_decoded = brotli_huffman::decode_symbol([], position, one, symbol);
    brotli_test_require("huffman_single_symbol_zero_bits", one_built && one_decoded && symbol == 2 && position == 0, "single-symbol code consumed input or chose the wrong symbol");

    var incomplete = brotli_huffman::Huffman { .. };
    incomplete.lengths[0] = 2;
    incomplete.lengths[1] = 2;
    brotli_test_require("huffman_incomplete_rejected", !brotli_huffman::build(incomplete, 2), "incomplete prefix code was accepted");
    var oversubscribed = brotli_huffman::Huffman { .. };
    for symbol in 3 { oversubscribed.lengths[symbol] = 1; }
    brotli_test_require("huffman_oversubscribed_rejected", !brotli_huffman::build(oversubscribed, 3), "oversubscribed prefix code was accepted");
}

fn test_huffman_simple_header() {
    var tree = brotli_huffman::Huffman { .. };
    var position = 0;
    // hskip=1, two symbols (0 and 1) in a four-symbol alphabet.
    let parsed = brotli_huffman::read([0x45], position, 4, tree);
    var symbol = -1;
    let first = brotli_huffman::decode_symbol([0x45, 0x02], position, tree, symbol);
    brotli_test_require("huffman_simple_header_first", parsed && first && symbol == 0 && position == 9, "first simple-code symbol differed");
    let second = brotli_huffman::decode_symbol([0x45, 0x02], position, tree, symbol);
    brotli_test_require("huffman_simple_header_second", second && symbol == 1 && position == 10, "second simple-code symbol differed");
}

fn test_dictionary_words_and_transforms() {
    var output: u8[>..] = [];
    var copied: i64     = 0;
    let identity = brotli_dictionary::append_word(output, 1, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_first_word", identity && brotli_test_bytes_equal(output, "time") && copied == 4, "first static dictionary word differed");

    output.resize(0, 0);
    let second_word = brotli_dictionary::append_word(output, 2, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_second_word", second_word && brotli_test_bytes_equal(output, "down"), "second static dictionary word differed");
    output.resize(0, 0);
    let last_word = brotli_dictionary::append_word(output, 1024, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_last_len4_word", last_word && output.len == 4, "last four-byte dictionary word was out of bounds");

    output.resize(0, 0);
    let suffix_space = brotli_dictionary::append_word(output, 1025, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_suffix_transform", suffix_space && brotli_test_bytes_equal(output, "time "), "space suffix transform differed");
    output.resize(0, 0);
    let prefix_suffix = brotli_dictionary::append_word(output, 2049, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_prefix_suffix_transform", prefix_suffix && brotli_test_bytes_equal(output, " time "), "space prefix/suffix transform differed");
    output.resize(0, 0);
    let omit_first = brotli_dictionary::append_word(output, 3073, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_omit_first_transform", omit_first && brotli_test_bytes_equal(output, "ime"), "omit-first transform differed");
    output.resize(0, 0);
    let uppercase_first = brotli_dictionary::append_word(output, 4097, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_uppercase_first_transform", uppercase_first && brotli_test_bytes_equal(output, "Time "), "uppercase-first transform differed");
    output.resize(0, 0);
    let omit_last = brotli_dictionary::append_word(output, 12289, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_omit_last_transform", omit_last && brotli_test_bytes_equal(output, "tim"), "omit-last transform differed");
    output.resize(0, 0);
    let omit_last_three = brotli_dictionary::append_word(output, 23553, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_omit_last_three_transform", omit_last_three && brotli_test_bytes_equal(output, "t"), "three-byte omission transform differed");
}

fn test_dictionary_transforms_and_limits() {
    for transform_index in 0..121 {
        var output: u8[>..] = [];
        var copied: i64     = 0;
        let distance = (transform_index << 10) + 1;
        let decoded = brotli_dictionary::append_word(output, distance, 0, 4, 64, 64, copied);
        let id = str("dictionary_transform_", transform_index);
        brotli_test_require(id, decoded && copied == output.len && output.len <= 40, "valid transform was rejected or exceeded its bounded output");
    }

    var output: u8[>..] = [];
    var copied: i64     = 0;
    let partial = brotli_dictionary::append_word(output, 1, 0, 4, 2, 64, copied);
    brotli_test_require("dictionary_output_limit_partial", !partial && copied == 2 && brotli_test_bytes_equal(output, "ti"), "dictionary copy did not preserve the allowed output prefix");
    output.resize(0, 0);
    let block_overrun = brotli_dictionary::append_word(output, 1, 0, 4, 64, 3, copied);
    brotli_test_require("dictionary_meta_block_overrun", !block_overrun && output.len == 0, "dictionary copy crossed the meta-block boundary");
    let bad_short = brotli_dictionary::append_word(output, 1, 0, 3, 64, 64, copied);
    brotli_test_require("dictionary_short_word_rejected", !bad_short, "dictionary word shorter than four bytes was accepted");
    let bad_long = brotli_dictionary::append_word(output, 1, 0, 25, 64, 64, copied);
    brotli_test_require("dictionary_long_word_rejected", !bad_long, "dictionary word longer than 24 bytes was accepted");
    let bad_transform = brotli_dictionary::append_word(output, (121 << 10) + 1, 0, 4, 64, 64, copied);
    brotli_test_require("dictionary_unknown_transform_rejected", !bad_transform, "unknown transform index was accepted");
}

fn test_dictionary_distance_base_and_unicode_case() {
    var output: u8[>..] = [];
    var copied: i64     = 0;
    let shifted_base = brotli_dictionary::append_word(output, 1001, 1000, 4, 64, 64, copied);
    brotli_test_require("dictionary_distance_base", shifted_base && brotli_test_bytes_equal(output, "time"), "dictionary distance was not relative to the allowed-history boundary");

    var utf8: u8[>..] = [0xc3, 0xa9];
    var position = 0;
    let upper_ok = brotli_dictionary::uppercase_one(utf8, position, utf8.len);
    brotli_test_require("dictionary_uppercase_utf8_first", upper_ok && position == 2 && brotli_test_bytes_equal(utf8, [0xc3, 0x89]), "two-byte UTF-8 uppercase transform differed");
}

fn test_compressed_single_literal_meta_block() {
    var output: u8[>..] = [];
    let stream = brotli_test_compressed_one_literal();
    let decoded = brotli_decoder::decode(stream, output, 1);
    brotli_test_require("compressed_single_literal_status", decoded, "single-literal compressed meta-block failed");
    brotli_test_require("compressed_single_literal_output", brotli_test_bytes_equal(output, "A"), "single-literal compressed output differed");
}

fn test_pinned_sherlock_fixture() {
    var encoded: u8[>..] = [];
    if !read_file("tests/data/sherlock.br", encoded) {
        brotli_test_fail("sherlock_fixture_read", "could not read the pinned compressed fixture");
    }
    var position = 0;
    var window_bits: i64 = 0;
    let window_ok = brotli_decoder::read_window_bits(encoded, position, window_bits);
    brotli_test_require("sherlock_fixture_window", window_ok, "pinned stream window header was rejected");
    var kind = -1;
    var block_length: i64 = 0;
    var is_last = false;
    let block_ok = brotli_decoder::read_meta_block_header(encoded, position, kind, block_length, is_last);
    brotli_test_require("sherlock_fixture_meta_header", block_ok && kind == brotli_decoder::HEADER_COMPRESSED, "pinned stream did not start with a compressed meta-block");
    var literal_trees: brotli_huffman::Huffman[>..] = [];
    var command_tree = brotli_huffman::Huffman { .. };
    var distance_trees:       brotli_huffman::Huffman[>..] = [];
    var literal_context_map:  i64[>..]                     = [];
    var distance_context_map: i64[>..]                     = [];
    var context_mode:         i64                          = -1;
    var npostfix:             i64                          = 0;
    var ndirect:              i64                          = 0;
    var distance_alphabet:    i64                          = 0;
    let header_ok = brotli_decoder::read_single_block_compressed_header(
        encoded,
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
    );
    brotli_test_require("sherlock_fixture_compressed_header", header_ok, "pinned compressed header needs multi-block or multi-tree support");
    var command_code = -1;
    let command_ok = brotli_huffman::decode_symbol(encoded, position, command_tree, command_code);
    var insert_length: i64 = 0;
    var copy_length:   i64 = 0;
    let lengths_ok = command_ok && brotli_decoder::command_lengths(encoded, position, command_code, insert_length, copy_length);
    brotli_test_require("sherlock_fixture_first_command", lengths_ok && insert_length == 0 && copy_length == 7, "pinned stream's first command did not request a seven-byte dictionary copy");
    var distance_symbol = -1;
    let distance_tree_index = distance_context_map[3];
    let distance_ok = distance_tree_index >= 0 && distance_tree_index < distance_trees.len
        && brotli_huffman::decode_symbol(encoded, position, distance_trees[distance_tree_index], distance_symbol);
    brotli_test_require("sherlock_fixture_first_distance_symbol", distance_ok && distance_symbol == 43, "pinned stream's first distance symbol changed");
    var ring:     i64[4] = [16, 15, 11, 4];
    var distance: i64    = 0;
    let distance_value_ok = distance_ok && brotli_decoder::read_distance(encoded, position, distance_symbol, npostfix, ndirect, ring, distance);
    var first_output: u8[>..] = [];
    var first_copied: i64     = 0;
    let dictionary_ok = distance_value_ok && brotli_dictionary::append_word(first_output, distance, 0, copy_length, 67108864, block_length, first_copied);
    brotli_test_require("sherlock_fixture_first_dictionary_word", dictionary_ok && distance == 556 && first_output == "For the", "pinned stream's first static-dictionary word changed");
    var output: u8[>..] = [];
    let decoded = brotli_decoder::decode(encoded, output, 67108864);
    brotli_test_require("sherlock_fixture_status", decoded, "pinned compressed fixture did not decode");
    brotli_test_require("sherlock_fixture_output_size", output.len > 64, "pinned fixture did not produce the expected long text output");
}

fn main() {
    test_bit_reader_lsb_order();
    test_bit_reader_zero_width_and_truncation();
    test_window_bits();
    test_meta_block_header_stored_length();
    test_decode_empty_and_stored_blocks();
    test_stored_block_output_limit();
    test_truncated_stored_stream_prefixes();
    test_malformed_streams();
    test_huffman_canonical_decode();
    test_huffman_single_symbol_and_invalid_tables();
    test_huffman_simple_header();
    test_dictionary_words_and_transforms();
    test_dictionary_transforms_and_limits();
    test_dictionary_distance_base_and_unicode_case();
    test_compressed_single_literal_meta_block();
    test_pinned_sherlock_fixture();
    print(str("BROTLI_DECODER_TESTS_PASSED cases=", brotli_test_cases, "\n"));
}
