namespace lz4_frame;

// Minimal bounded LZ4 Frame and Block decoder for pinned upstream-test inputs.
// This lives in the test adapter, not gripgrep's search runtime.
const MAX_OUTPUT = 67108864;
const XXH32_MASK = 0xffffffff;
const XXH32_PRIME1: u64 = 0x9e3779b1;
const XXH32_PRIME2: u64 = 0x85ebca77;
const XXH32_PRIME3: u64 = 0xc2b2ae3d;
const XXH32_PRIME4: u64 = 0x27d4eb2f;
const XXH32_PRIME5: u64 = 0x165667b1;

fn xxh32_rotate_left(value: u64, count: i64) -> u64 {
    return ((value << count) | (value >> (32 - count))) & XXH32_MASK;
}

fn xxh32_round(accumulator: u64, input: u64) -> u64 {
    var value = (accumulator + input * XXH32_PRIME2) & XXH32_MASK;
    value = xxh32_rotate_left(value, 13);
    return (value * XXH32_PRIME1) & XXH32_MASK;
}

fn read_u32(input: const u8[:], offset: i64) -> u64 {
    let byte0: u64 = input[offset];
    let byte1: u64 = input[offset + 1];
    let byte2: u64 = input[offset + 2];
    let byte3: u64 = input[offset + 3];
    return byte0 | (byte1 << 8) | (byte2 << 16) | (byte3 << 24);
}

fn read_u64(input: const u8[:], offset: i64) -> u64 {
    var value: u64 = 0;
    for index in 8 { value |= (input[offset + index] as u64) << (index * 8); }
    return value;
}

fn xxhash32(input: const u8[:]) -> u32 {
    var offset = 0;
    var hash: u64 = 0;
    if input.len >= 16 {
        var v1: u64 = (XXH32_PRIME1 + XXH32_PRIME2) & XXH32_MASK;
        var v2: u64 = XXH32_PRIME2;
        var v3: u64 = 0;
        var v4: u64 = (0x100000000 - XXH32_PRIME1) & XXH32_MASK;
        while offset <= input.len - 16 {
            v1 = xxh32_round(v1, read_u32(input, offset));
            v2 = xxh32_round(v2, read_u32(input, offset + 4));
            v3 = xxh32_round(v3, read_u32(input, offset + 8));
            v4 = xxh32_round(v4, read_u32(input, offset + 12));
            offset += 16;
        }
        hash = (xxh32_rotate_left(v1, 1) + xxh32_rotate_left(v2, 7)
            + xxh32_rotate_left(v3, 12) + xxh32_rotate_left(v4, 18)) & XXH32_MASK;
    } else {
        hash = XXH32_PRIME5;
    }
    hash = (hash + (input.len as u64)) & XXH32_MASK;
    while offset <= input.len - 4 {
        hash = (hash + read_u32(input, offset) * XXH32_PRIME3) & XXH32_MASK;
        hash = xxh32_rotate_left(hash, 17) * XXH32_PRIME4 & XXH32_MASK;
        offset += 4;
    }
    while offset < input.len {
        hash = (hash + input[offset] * XXH32_PRIME5) & XXH32_MASK;
        hash = xxh32_rotate_left(hash, 11) * XXH32_PRIME1 & XXH32_MASK;
        offset += 1;
    }
    hash ^= hash >> 15;
    hash = hash * XXH32_PRIME2 & XXH32_MASK;
    hash ^= hash >> 13;
    hash = hash * XXH32_PRIME3 & XXH32_MASK;
    hash ^= hash >> 16;
    return hash as u32;
}

fn read_extended_length(input: const u8[:], position: i64&, base: i64) -> i64 {
    var length = base;
    if base < 15 { return length; }
    loop {
        if position >= input.len { return -1; }
        let extension = input[position] as i64;
        position += 1;
        if length > MAX_OUTPUT - extension { return -1; }
        length += extension;
        if extension != 255 { return length; }
    }
}

fn decode_block(input: const u8[:], output: u8[>..]&, history_start: i64) -> bool {
    if input.len == 0 || history_start < 0 || history_start > output.len { return false; }
    var position = 0;
    var saw_match = false;
    var last_match_start = -1;
    var final_literal_length = 0;
    loop {
        if position >= input.len { return false; }
        let token = input[position];
        position += 1;

        var literal_length = read_extended_length(input, position, token >> 4);
        if literal_length < 0 || literal_length > input.len - position
            || literal_length > MAX_OUTPUT - output.len { return false; }
        for index in literal_length {
            output.push(input[position + index]);
        }
        position += literal_length;
        if position == input.len {
            final_literal_length = literal_length;
            break;
        }
        if position + 2 > input.len { return false; }

        let offset_low:  u64 = input[position];
        let offset_high: u64 = input[position + 1];
        let offset = (offset_low | (offset_high << 8)) as i64;
        position += 2;
        if offset == 0 || offset > output.len - history_start { return false; }

        var match_length = read_extended_length(input, position, ((token & 15) as i64) + 4);
        if match_length < 0 || match_length > MAX_OUTPUT - output.len { return false; }
        last_match_start = output.len;
        for index in match_length {
            output.push(output[output.len - offset]);
        }
        saw_match = true;
    }

    if saw_match && (final_literal_length < 5 || output.len - last_match_start < 12) { return false; }
    return output.len <= MAX_OUTPUT;
}

fn append_bytes(output: u8[>..]&, input: const u8[:]) -> bool {
    if input.len > MAX_OUTPUT - output.len { return false; }
    for byte in input { output.push(byte); }
    return true;
}

fn decode_frame(input: const u8[:], output: u8[>..]&) -> bool {
    output.resize(0, 0);
    if input.len < 7 { return false; }
    if input[0] != 0x04 || input[1] != 0x22 || input[2] != 0x4d || input[3] != 0x18 { return false; }

    let flags = input[4];
    let descriptor = input[5];
    if flags & 0xc0 != 0x40 || flags & 0x02 != 0 { return false; }
    if descriptor & 0x8f != 0 { return false; }
    let block_size_id = (descriptor >> 4) & 7;
    if block_size_id < 4 { return false; }
    var max_block_size = 65536;
    if block_size_id == 5 { max_block_size = 262144; }
    if block_size_id == 6 { max_block_size = 1048576; }
    if block_size_id == 7 { max_block_size = 4194304; }

    var position = 6;
    var has_content_size = flags & 0x08 != 0;
    var content_size: u64 = 0;
    if has_content_size {
        if position + 8 > input.len { return false; }
        content_size = read_u64(input, position);
        position += 8;
        if content_size > MAX_OUTPUT { return false; }
    }
    if flags & 0x01 != 0 {
        if position + 4 > input.len { return false; }
        return false;
    }
    if position >= input.len { return false; }
    let header_checksum = ((xxhash32(input[4..position]) >> 8) & 255) as u8;
    if input[position] != header_checksum { return false; }
    position += 1;

    let independent_blocks = flags & 0x20 != 0;
    let block_checksums = flags & 0x10 != 0;
    let content_checksum = flags & 0x04 != 0;
    loop {
        if position + 4 > input.len { return false; }
        let block_field = read_u32(input, position);
        position += 4;
        if block_field == 0 {
            if content_checksum {
                if position + 4 > input.len { return false; }
                let expected_checksum = read_u32(input, position);
                if expected_checksum != xxhash32(output) { return false; }
                position += 4;
            }
            if has_content_size && content_size != output.len as u64 { return false; }
            return true;
        }

        let uncompressed = block_field & 0x80000000 != 0;
        let block_length = (block_field & 0x7fffffff) as i64;
        if block_length < 0 || (!uncompressed && block_length == 0)
            || block_length > max_block_size || block_length > input.len - position { return false; }
        let block_end = position + block_length;
        let block_data = input[position..block_end];
        position = block_end;
        if block_checksums {
            if position + 4 > input.len { return false; }
            let expected_checksum = read_u32(input, position);
            if expected_checksum != xxhash32(block_data) { return false; }
            position += 4;
        }

        let output_block_start = output.len;
        if uncompressed {
            if !append_bytes(output, block_data) { return false; }
        } else {
            let history_start = if independent_blocks { output.len } else { 0 };
            if !decode_block(block_data, output, history_start) { return false; }
        }
        if output.len - output_block_start > max_block_size { return false; }
    }
}
