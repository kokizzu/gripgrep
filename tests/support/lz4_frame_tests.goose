import os;
import .lz4_frame;

var lz4_test_cases = 0;

fn lz4_test_fail(id: const u8[:], detail: const u8[:]) {
    print(str("LZ4_FRAME_TEST_FAILED ", id, ": ", detail, "\n"));
    exit(1);
}

fn lz4_test_pass(id: const u8[:]) {
    lz4_test_cases++;
    print(str("LZ4TEST ", id, "\n"));
}

fn lz4_test_require(id: const u8[:], condition: bool, detail: const u8[:]) {
    if !condition { lz4_test_fail(id, detail); }
    lz4_test_pass(id);
}

fn lz4_test_bytes_equal(left: const u8[:], right: const u8[:]) -> bool {
    if left.len != right.len { return false; }
    for index in left.len {
        if left[index] != right[index] { return false; }
    }
    return true;
}

fn lz4_test_u32(output: u8[>..]&, value: u32) {
    output.push((value & 255) as u8);
    output.push(((value >> 8) & 255) as u8);
    output.push(((value >> 16) & 255) as u8);
    output.push(((value >> 24) & 255) as u8);
}

fn lz4_test_u64(output: u8[>..]&, value: u64) {
    for index in 8 {
        output.push(((value >> (index * 8)) & 255) as u8);
    }
}

fn lz4_test_frame_start(flags: u8, block_descriptor: u8, content_size: u64) -> u8[>..] {
    var frame: u8[>..] = [];
    frame.push(0x04); frame.push(0x22); frame.push(0x4d); frame.push(0x18);
    frame.push(flags);
    frame.push(block_descriptor);
    if (flags & 0x08) != 0 { lz4_test_u64(frame, content_size); }
    if (flags & 0x01) != 0 { lz4_test_u32(frame, 1); }
    frame.push(((lz4_frame::xxhash32(frame[4..]) >> 8) & 255) as u8);
    return frame;
}

fn lz4_test_append_block(frame: u8[>..]&, block_bytes: const u8[:], uncompressed: bool, checksum: bool) {
    var size = block_bytes.len as u32;
    if uncompressed { size |= 0x80000000; }
    lz4_test_u32(frame, size);
    for byte in block_bytes { frame.push(byte); }
    if checksum { lz4_test_u32(frame, lz4_frame::xxhash32(block_bytes)); }
}

fn lz4_test_finish_frame(frame: u8[>..]&, content: const u8[:], checksum: bool) {
    lz4_test_u32(frame, 0);
    if checksum { lz4_test_u32(frame, lz4_frame::xxhash32(content)); }
}

fn lz4_test_fix_header_checksum(frame: u8[>..]&) {
    var header_end = 6;
    if (frame[4] & 0x08) != 0 { header_end += 8; }
    if (frame[4] & 0x01) != 0 { header_end += 4; }
    frame[header_end] = ((lz4_frame::xxhash32(frame[4..header_end]) >> 8) & 255) as u8;
}

fn test_xxhash_empty() {
    lz4_test_require("xxhash_empty", lz4_frame::xxhash32("") == 0x02cc5d05, "known empty-input digest differed");
}

fn test_xxhash_single_byte() {
    lz4_test_require("xxhash_single_byte", lz4_frame::xxhash32("a") == 0x550d7456, "known one-byte digest differed");
}

fn test_xxhash_three_bytes() {
    lz4_test_require("xxhash_three_bytes", lz4_frame::xxhash32("abc") == 0x32d153ff, "known three-byte digest differed");
}

fn test_xxhash_message_digest() {
    let actual = lz4_frame::xxhash32("message digest");
    lz4_test_require("xxhash_message_digest", actual == 0x7c948494, str("expected 7c948494, got ", actual));
}

fn test_xxhash_multiple_stripes() {
    lz4_test_require(
        "xxhash_multiple_stripes",
        lz4_frame::xxhash32("12345678901234567890123456789012345678901234567890123456789012345678901234567890") == 0x9c05f475,
        "known eighty-byte digest differed",
    );
}

fn test_block_literals() {
    var block_bytes: u8[>..] = [0x50, 'h', 'e', 'l', 'l', 'o'];
    var output:      u8[>..] = [];
    lz4_test_require("block_literals_status", lz4_frame::decode_block(block_bytes, output, 0), "literal-only block_bytes failed");
    lz4_test_require("block_literals_output", lz4_test_bytes_equal(output, "hello"), "literal-only bytes differed");
}

fn test_block_literal_length_extension() {
    var block_bytes: u8[>..] = [0xf0, 5];
    var expected:    u8[>..] = [];
    for index in 20 {
        let byte = (index + 32) as u8;
        block_bytes.push(byte);
        expected.push(byte);
    }
    var output: u8[>..] = [];
    lz4_test_require("block_literal_extension_status", lz4_frame::decode_block(block_bytes, output, 0), "extended literal block_bytes failed");
    lz4_test_require("block_literal_extension_output", lz4_test_bytes_equal(output, expected), "extended literal bytes differed");
}

fn test_block_extended_literal_255_boundary() {
    var block_bytes: u8[>..] = [0xf0, 255, 0];
    for index in 270 { block_bytes.push((index * 29) as u8); }
    var output: u8[>..] = [];
    lz4_test_require("block_literal_extension_255", lz4_frame::decode_block(block_bytes, output, 0) && output.len == 270, "255-byte extension was not accumulated correctly");
}

fn test_block_match_and_final_literals() {
    var block_bytes: u8[>..] = [0xc3];
    for byte in "abcdefghijkl" { block_bytes.push(byte); }
    block_bytes.push(12); block_bytes.push(0);
    block_bytes.push(0x50);
    for byte in "vwxyz" { block_bytes.push(byte); }
    var output: u8[>..] = [];
    lz4_test_require("block_match_status", lz4_frame::decode_block(block_bytes, output, 0), "offset match block_bytes failed");
    lz4_test_require("block_match_output", lz4_test_bytes_equal(output, "abcdefghijklabcdefgvwxyz"), "offset match bytes differed");
}

fn test_block_overlapping_copy() {
    var block_bytes: u8[>..] = [0xc3];
    for index in 12 { block_bytes.push('a'); }
    block_bytes.push(1); block_bytes.push(0);
    block_bytes.push(0x50);
    for byte in "bcdef" { block_bytes.push(byte); }
    var expected: u8[>..] = [];
    for index in 19 { expected.push('a'); }
    for byte in "bcdef" { expected.push(byte); }
    var output: u8[>..] = [];
    lz4_test_require("block_overlap_status", lz4_frame::decode_block(block_bytes, output, 0), "overlapping match failed");
    lz4_test_require("block_overlap_output", lz4_test_bytes_equal(output, expected), "overlapping copy did not repeat newly emitted bytes");
}

fn test_block_match_length_extension() {
    var block_bytes: u8[>..] = [0xcf];
    for index in 12 { block_bytes.push('q'); }
    block_bytes.push(1); block_bytes.push(0); block_bytes.push(4);
    block_bytes.push(0x50);
    for byte in "vwxyz" { block_bytes.push(byte); }
    var expected: u8[>..] = [];
    for index in 35 { expected.push('q'); }
    for byte in "vwxyz" { expected.push(byte); }
    var output: u8[>..] = [];
    lz4_test_require("block_match_extension_status", lz4_frame::decode_block(block_bytes, output, 0), "extended match block_bytes failed");
    lz4_test_require("block_match_extension_output", lz4_test_bytes_equal(output, expected), "extended match length differed");
}

fn test_block_255_match_extension_boundary() {
    var block_bytes: u8[>..] = [0xcf];
    for index in 12 { block_bytes.push('r'); }
    block_bytes.push(1); block_bytes.push(0); block_bytes.push(255); block_bytes.push(0);
    block_bytes.push(0x50);
    for byte in "vwxyz" { block_bytes.push(byte); }
    var output: u8[>..] = [];
    lz4_test_require("block_match_extension_255", lz4_frame::decode_block(block_bytes, output, 0) && output.len == 12 + 274 + 5, "255-byte match extension boundary differed");
}

fn test_block_two_sequences() {
    var block_bytes: u8[>..] = [0xc3];
    for byte in "abcdefghijkl" { block_bytes.push(byte); }
    block_bytes.push(12); block_bytes.push(0);
    block_bytes.push(0x50);
    for byte in "12345" { block_bytes.push(byte); }
    var output: u8[>..] = [];
    lz4_test_require("block_two_sequences", lz4_frame::decode_block(block_bytes, output, 0) && output.len == 24, "two-sequence block_bytes did not decode");
}

fn test_block_nonzero_high_offset_byte() {
    var block_bytes: u8[>..] = [0xf3, 241];
    var prefix:      u8[>..] = [];
    for index in 256 {
        let byte = (index * 13) as u8;
        block_bytes.push(byte);
        prefix.push(byte);
    }
    block_bytes.push(0); block_bytes.push(1);
    block_bytes.push(0x50);
    for index in 5 { block_bytes.push((index + 90) as u8); }
    var output: u8[>..] = [];
    lz4_test_require("block_high_offset_status", lz4_frame::decode_block(block_bytes, output, 0), "256-byte offset failed");
    lz4_test_require("block_high_offset_prefix", lz4_test_bytes_equal(output[..256], prefix), "256-byte literal prefix differed");
    lz4_test_require("block_high_offset_match", lz4_test_bytes_equal(output[256..263], prefix[..7]), "offset high byte was not decoded little-endian");
}

fn test_block_uses_prior_linked_history() {
    var output: u8[>..] = [];
    for byte in "abcdefghijkl" { output.push(byte); }
    var block_bytes: u8[>..] = [0x03, 12, 0, 0x50, 'v', 'w', 'x', 'y', 'z'];
    lz4_test_require("block_prior_history", lz4_frame::decode_block(block_bytes, output, 0) && output.len == 24, "linked block_bytes could not reference prior history");
}

fn test_block_rejects_prior_independent_history() {
    var output: u8[>..] = [];
    for byte in "abcdefghijkl" { output.push(byte); }
    var block_bytes: u8[>..] = [0x03, 12, 0, 0x50, 'v', 'w', 'x', 'y', 'z'];
    lz4_test_require("block_independent_history", !lz4_frame::decode_block(block_bytes, output, output.len), "independent block_bytes referenced previous block_bytes data");
}

fn test_block_rejects_empty_input() {
    var block_bytes: u8[>..] = [];
    var output:      u8[>..] = [];
    lz4_test_require("block_empty_rejected", !lz4_frame::decode_block(block_bytes, output, 0), "empty compressed block_bytes was accepted");
}

fn test_block_rejects_truncated_literals() {
    var block_bytes: u8[>..] = [0x30, 'a', 'b'];
    var output:      u8[>..] = [];
    lz4_test_require("block_truncated_literals", !lz4_frame::decode_block(block_bytes, output, 0), "truncated literal run was accepted");
}

fn test_block_rejects_missing_literal_extension() {
    var block_bytes: u8[>..] = [0xf0];
    var output:      u8[>..] = [];
    lz4_test_require("block_missing_literal_extension", !lz4_frame::decode_block(block_bytes, output, 0), "missing literal extension was accepted");
}

fn test_block_rejects_truncated_offset() {
    var block_bytes: u8[>..] = [0x10, 'a', 1];
    var output:      u8[>..] = [];
    lz4_test_require("block_truncated_offset", !lz4_frame::decode_block(block_bytes, output, 0), "one-byte offset was accepted");
}

fn test_block_rejects_zero_offset() {
    var block_bytes: u8[>..] = [0x10, 'a', 0, 0];
    var output:      u8[>..] = [];
    lz4_test_require("block_zero_offset", !lz4_frame::decode_block(block_bytes, output, 0), "zero match offset was accepted");
}

fn test_block_rejects_offset_before_history() {
    var block_bytes: u8[>..] = [0x10, 'a', 2, 0];
    var output:      u8[>..] = [];
    lz4_test_require("block_offset_before_history", !lz4_frame::decode_block(block_bytes, output, 0), "offset beyond available history was accepted");
}

fn test_block_rejects_missing_match_extension() {
    var block_bytes: u8[>..] = [0x1f, 'a', 1, 0];
    var output:      u8[>..] = [];
    lz4_test_require("block_missing_match_extension", !lz4_frame::decode_block(block_bytes, output, 0), "missing match extension was accepted");
}

fn test_block_rejects_too_short_final_literals() {
    var block_bytes: u8[>..] = [0x03, 1, 0];
    var output:      u8[>..] = [];
    lz4_test_require("block_short_final_literals", !lz4_frame::decode_block(block_bytes, output, 0), "block_bytes ending immediately after a match was accepted");
}

fn test_block_rejects_match_too_close_to_end() {
    var block_bytes: u8[>..] = [0x03, 1, 0, 0x40, 'a', 'b', 'c', 'd'];
    var output:      u8[>..] = [];
    lz4_test_require("block_match_too_close_to_end", !lz4_frame::decode_block(block_bytes, output, 0), "last match started less than twelve bytes before end");
}

fn test_fixture_frame() {
    var input: u8[>..] = [];
    if !read_file("tests/data/sherlock.lz4", input) { lz4_test_fail("fixture_read", "pinned LZ4 frame could not be read"); }
    var output: u8[>..] = [];
    let success = lz4_frame::decode_frame(input, output);
    lz4_test_require("fixture_frame", success && output.len == 367, "pinned compressed frame did not decode to 367 bytes");
}

fn test_fixture_rejects_every_truncated_prefix() {
    var input: u8[>..] = [];
    if !read_file("tests/data/sherlock.lz4", input) { lz4_test_fail("fixture_truncations_read", "pinned LZ4 frame could not be read"); }
    for length in input.len {
        if length < input.len {
            var output: u8[>..] = [];
            let success = lz4_frame::decode_frame(input[..length], output);
            if success {
                let id = str("fixture_truncated_prefix_", length);
                lz4_test_fail(id, "truncated frame prefix was accepted");
            }
        }
    }
    lz4_test_pass("fixture_all_truncated_prefixes_rejected");
}

fn test_frame_uncompressed_block() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var block_bytes: u8[>..] = [];
    for byte in "uncompressed payload" { block_bytes.push(byte); }
    lz4_test_append_block(frame, block_bytes, true, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_uncompressed", lz4_frame::decode_frame(frame, output) && lz4_test_bytes_equal(output, "uncompressed payload"), "uncompressed frame block_bytes differed");
}

fn test_frame_empty_content_checksum() {
    var frame = lz4_test_frame_start(0x44, 0x40, 0);
    lz4_test_finish_frame(frame, "", true);
    var output: u8[>..] = [];
    lz4_test_require("frame_empty_content_checksum", lz4_frame::decode_frame(frame, output) && output.len == 0, "empty checksummed frame failed");
}

fn test_frame_empty_uncompressed_block() {
    var frame = lz4_test_frame_start(0x50, 0x40, 0);
    var empty: u8[>..] = [];
    lz4_test_append_block(frame, empty, true, true);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_empty_uncompressed_block", lz4_frame::decode_frame(frame, output) && output.len == 0, "valid empty uncompressed block failed");
}

fn test_frame_content_size() {
    var frame = lz4_test_frame_start(0x68, 0x40, 3);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_content_size", lz4_frame::decode_frame(frame, output) && lz4_test_bytes_equal(output, "abc"), "declared content size frame failed");
}

fn test_frame_content_checksum() {
    var frame = lz4_test_frame_start(0x44, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    lz4_test_finish_frame(frame, "abc", true);
    var output: u8[>..] = [];
    lz4_test_require("frame_content_checksum", lz4_frame::decode_frame(frame, output) && lz4_test_bytes_equal(output, "abc"), "valid content checksum frame failed");
}

fn test_frame_block_checksum() {
    var frame = lz4_test_frame_start(0x50, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, true);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_block_checksum", lz4_frame::decode_frame(frame, output) && lz4_test_bytes_equal(output, "abc"), "valid block_bytes checksum frame failed");
}

fn test_frame_compressed_block_checksum() {
    var frame = lz4_test_frame_start(0x50, 0x40, 0);
    var compressed: u8[>..] = [0xc3];
    for byte in "abcdefghijkl" { compressed.push(byte); }
    compressed.push(12); compressed.push(0);
    compressed.push(0x50);
    for byte in "vwxyz" { compressed.push(byte); }
    lz4_test_append_block(frame, compressed, false, true);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require(
        "frame_compressed_block_checksum",
        lz4_frame::decode_frame(frame, output) && lz4_test_bytes_equal(output, "abcdefghijklabcdefgvwxyz"),
        "compressed block checksum frame differed",
    );
}

fn test_frame_combines_size_and_checksums() {
    var frame = lz4_test_frame_start(0x7c, 0x40, 6);
    var content: u8[>..] = ['h', 'e', 'l', 'l', 'o', '!'];
    lz4_test_append_block(frame, content, true, true);
    lz4_test_finish_frame(frame, content, true);
    var output: u8[>..] = [];
    lz4_test_require(
        "frame_combined_size_checksums",
        lz4_frame::decode_frame(frame, output) && lz4_test_bytes_equal(output, "hello!"),
        "frame with content size and both checksums differed",
    );
}

fn test_frame_linked_blocks() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var first: u8[>..] = [];
    for byte in "abcdefghijkl" { first.push(byte); }
    lz4_test_append_block(frame, first, true, false);
    var second: u8[>..] = [0x03, 12, 0, 0x50, 'v', 'w', 'x', 'y', 'z'];
    lz4_test_append_block(frame, second, false, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_linked_blocks", lz4_frame::decode_frame(frame, output) && output.len == 24, "second linked block_bytes could not reference the first");
}

fn test_frame_independent_blocks() {
    var frame = lz4_test_frame_start(0x60, 0x40, 0);
    var first: u8[>..] = [];
    for byte in "abcdefghijkl" { first.push(byte); }
    lz4_test_append_block(frame, first, true, false);
    var second: u8[>..] = [0x60, 'x', 'y', 'z', 'u', 'v', 'w'];
    lz4_test_append_block(frame, second, false, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_independent_blocks", lz4_frame::decode_frame(frame, output) && output.len == 18, "valid independent blocks differed");
}

fn test_frame_rejects_independent_cross_block_offset() {
    var frame = lz4_test_frame_start(0x60, 0x40, 0);
    var first: u8[>..] = [];
    for byte in "abcdefghijkl" { first.push(byte); }
    lz4_test_append_block(frame, first, true, false);
    var second: u8[>..] = [0x03, 12, 0, 0x50, 'v', 'w', 'x', 'y', 'z'];
    lz4_test_append_block(frame, second, false, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_independent_history_rejected", !lz4_frame::decode_frame(frame, output), "independent frame block_bytes referenced previous block_bytes data");
}

fn test_frame_rejects_bad_magic() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    frame[0] = 0;
    lz4_test_fix_header_checksum(frame);
    var output: u8[>..] = [];
    lz4_test_require("frame_bad_magic", !lz4_frame::decode_frame(frame, output), "bad frame magic was accepted");
}

fn test_frame_rejects_short_headers() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    for length in 7 {
        var output: u8[>..] = [];
        let success = lz4_frame::decode_frame(frame[..length], output);
        let id = str("frame_short_header_", length);
        lz4_test_require(id, !success, "short frame header was accepted");
    }
}

fn test_frame_rejects_bad_header_checksum() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    frame[6] ^= 0x80;
    var output: u8[>..] = [];
    lz4_test_require("frame_bad_header_checksum", !lz4_frame::decode_frame(frame, output), "bad descriptor checksum was accepted");
}

fn test_frame_rejects_reserved_flag() {
    var frame = lz4_test_frame_start(0x42, 0x40, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_reserved_flag", !lz4_frame::decode_frame(frame, output), "reserved frame flag was accepted");
}

fn test_frame_rejects_bad_version() {
    var frame = lz4_test_frame_start(0x00, 0x40, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_bad_version", !lz4_frame::decode_frame(frame, output), "unsupported frame version was accepted");
}

fn test_frame_rejects_reserved_block_descriptor() {
    var frame = lz4_test_frame_start(0x40, 0x41, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_reserved_block_descriptor", !lz4_frame::decode_frame(frame, output), "reserved block_bytes descriptor bit was accepted");
}

fn test_frame_rejects_invalid_block_size_id() {
    var frame = lz4_test_frame_start(0x40, 0x00, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_invalid_block_size_id", !lz4_frame::decode_frame(frame, output), "invalid block_bytes size ID was accepted");
}

fn test_frame_rejects_truncated_content_size() {
    var frame = lz4_test_frame_start(0x68, 0x40, 3);
    var output: u8[>..] = [];
    lz4_test_require("frame_truncated_content_size", !lz4_frame::decode_frame(frame[..10], output), "truncated content size field was accepted");
}

fn test_frame_rejects_content_size_mismatch() {
    var frame = lz4_test_frame_start(0x68, 0x40, 4);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_content_size_mismatch", !lz4_frame::decode_frame(frame, output), "declared content size mismatch was accepted");
}

fn test_frame_rejects_bad_content_checksum() {
    var frame = lz4_test_frame_start(0x44, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    lz4_test_finish_frame(frame, "abc", true);
    frame[frame.len - 1] ^= 0x01;
    var output: u8[>..] = [];
    lz4_test_require("frame_bad_content_checksum", !lz4_frame::decode_frame(frame, output), "bad content checksum was accepted");
}

fn test_frame_rejects_truncated_content_checksum() {
    var frame = lz4_test_frame_start(0x44, 0x40, 0);
    lz4_test_finish_frame(frame, "", true);
    frame.resize(frame.len - 1, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_truncated_content_checksum", !lz4_frame::decode_frame(frame, output), "truncated content checksum was accepted");
}

fn test_frame_rejects_bad_block_checksum() {
    var frame = lz4_test_frame_start(0x50, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, true);
    lz4_test_finish_frame(frame, "", false);
    frame[frame.len - 5] ^= 0x01;
    var output: u8[>..] = [];
    lz4_test_require("frame_bad_block_checksum", !lz4_frame::decode_frame(frame, output), "bad block_bytes checksum was accepted");
}

fn test_frame_rejects_truncated_block_checksum() {
    var frame = lz4_test_frame_start(0x50, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    frame.push(0x12);
    frame.push(0x34);
    var output: u8[>..] = [];
    lz4_test_require("frame_truncated_block_checksum", !lz4_frame::decode_frame(frame, output), "truncated block_bytes checksum was accepted");
}

fn test_frame_rejects_dictionary_id() {
    var frame = lz4_test_frame_start(0x41, 0x40, 0);
    lz4_test_u32(frame, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_dictionary_id", !lz4_frame::decode_frame(frame, output), "unsupported dictionary frame was accepted");
}

fn test_frame_rejects_truncated_dictionary_id() {
    var frame = lz4_test_frame_start(0x41, 0x40, 0);
    frame.resize(8, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_truncated_dictionary_id", !lz4_frame::decode_frame(frame, output), "truncated dictionary ID was accepted");
}

fn test_frame_rejects_missing_block_size() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var output: u8[>..] = [];
    lz4_test_require("frame_missing_block_size", !lz4_frame::decode_frame(frame, output), "missing block_bytes size was accepted");
}

fn test_frame_rejects_truncated_uncompressed_block() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    lz4_test_finish_frame(frame, "", false);
    frame[7] = 8;
    var output: u8[>..] = [];
    lz4_test_require("frame_truncated_block", !lz4_frame::decode_frame(frame, output), "truncated block_bytes bytes were accepted");
}

fn test_frame_rejects_missing_end_mark() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    var output: u8[>..] = [];
    lz4_test_require("frame_missing_end_mark", !lz4_frame::decode_frame(frame, output), "frame without end mark was accepted");
}

fn test_frame_rejects_corrupt_compressed_block() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var block_bytes: u8[>..] = [0x10, 'a', 0, 0];
    lz4_test_append_block(frame, block_bytes, false, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_corrupt_compressed_block", !lz4_frame::decode_frame(frame, output), "compressed block_bytes with zero offset was accepted");
}

fn test_frame_rejects_compressed_block_over_limit() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var compressed: u8[>..] = [0x1f, 'a', 1, 0];
    for index in 256 { compressed.push(255); }
    compressed.push(232);
    compressed.push(0x50);
    for byte in "vwxyz" { compressed.push(byte); }
    lz4_test_append_block(frame, compressed, false, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = [];
    lz4_test_require("frame_compressed_block_over_limit", !lz4_frame::decode_frame(frame, output), "compressed output above the advertised 64 KiB limit was accepted");
}

fn test_frame_resets_output_before_decode() {
    var frame = lz4_test_frame_start(0x40, 0x40, 0);
    var block_bytes: u8[>..] = ['a', 'b', 'c'];
    lz4_test_append_block(frame, block_bytes, true, false);
    lz4_test_finish_frame(frame, "", false);
    var output: u8[>..] = ['x', 'y'];
    lz4_test_require("frame_output_reset", lz4_frame::decode_frame(frame, output) && lz4_test_bytes_equal(output, "abc"), "decoder appended to preexisting output");
}

fn main() {
    test_xxhash_empty();
    test_xxhash_single_byte();
    test_xxhash_three_bytes();
    test_xxhash_message_digest();
    test_xxhash_multiple_stripes();
    test_block_literals();
    test_block_literal_length_extension();
    test_block_extended_literal_255_boundary();
    test_block_match_and_final_literals();
    test_block_overlapping_copy();
    test_block_match_length_extension();
    test_block_255_match_extension_boundary();
    test_block_two_sequences();
    test_block_nonzero_high_offset_byte();
    test_block_uses_prior_linked_history();
    test_block_rejects_prior_independent_history();
    test_block_rejects_empty_input();
    test_block_rejects_truncated_literals();
    test_block_rejects_missing_literal_extension();
    test_block_rejects_truncated_offset();
    test_block_rejects_zero_offset();
    test_block_rejects_offset_before_history();
    test_block_rejects_missing_match_extension();
    test_block_rejects_too_short_final_literals();
    test_block_rejects_match_too_close_to_end();
    test_fixture_frame();
    test_fixture_rejects_every_truncated_prefix();
    test_frame_uncompressed_block();
    test_frame_empty_content_checksum();
    test_frame_empty_uncompressed_block();
    test_frame_content_size();
    test_frame_content_checksum();
    test_frame_block_checksum();
    test_frame_compressed_block_checksum();
    test_frame_combines_size_and_checksums();
    test_frame_linked_blocks();
    test_frame_independent_blocks();
    test_frame_rejects_independent_cross_block_offset();
    test_frame_rejects_bad_magic();
    test_frame_rejects_short_headers();
    test_frame_rejects_bad_header_checksum();
    test_frame_rejects_reserved_flag();
    test_frame_rejects_bad_version();
    test_frame_rejects_reserved_block_descriptor();
    test_frame_rejects_invalid_block_size_id();
    test_frame_rejects_truncated_content_size();
    test_frame_rejects_content_size_mismatch();
    test_frame_rejects_bad_content_checksum();
    test_frame_rejects_truncated_content_checksum();
    test_frame_rejects_bad_block_checksum();
    test_frame_rejects_truncated_block_checksum();
    test_frame_rejects_dictionary_id();
    test_frame_rejects_truncated_dictionary_id();
    test_frame_rejects_missing_block_size();
    test_frame_rejects_truncated_uncompressed_block();
    test_frame_rejects_missing_end_mark();
    test_frame_rejects_corrupt_compressed_block();
    test_frame_rejects_compressed_block_over_limit();
    test_frame_resets_output_before_decode();
    print(str("LZ4_FRAME_TESTS_PASSED cases=", lz4_test_cases, "\n"));
}
