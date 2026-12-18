// This module ports ripgrep's private LineBufferReader behavior for parity
// tests. The CLI's production reader remains chunk-based and does not expose
// these library-only allocation policies.

const LINE_BUFFER_BINARY_NONE = 0;
const LINE_BUFFER_BINARY_QUIT = 1;
const LINE_BUFFER_BINARY_CONVERT = 2;

root struct GooseLineBuffer {
    Source:             u8[>..] = [],
    SourceOffset:       i64 = 0,
    Position:           i64 = 0,
    LastLineTerminator: i64 = 0,
    End:                i64 = 0,
    InitialCapacity:    i64 = 0,
    AllocationLimit:    i64 = -1,
    LineTerminator:     u8 = '\n',
    BinaryMode:         i64 = LINE_BUFFER_BINARY_NONE,
    BinaryByte:         u8 = 0,
    AbsoluteOffset:     i64 = 0,
    BinaryOffset:       i64 = -1,
    Buffer:             u8[>..] = [],
}

fn line_buffer_init(
    reader: GooseLineBuffer&, source: const u8[:], capacity: i64,
    allocation_limit: i64, binary_mode: i64, binary_byte: u8,
) {
    reader.Source = [];
    reader.Source.append(source);
    reader.SourceOffset = 0;
    reader.Buffer = [];
    reader.InitialCapacity = max(0, capacity);
    for _ in reader.InitialCapacity { reader.Buffer.push(0); }
    reader.Position = 0;
    reader.LastLineTerminator = 0;
    reader.End = 0;
    reader.AllocationLimit = allocation_limit;
    reader.LineTerminator = '\n';
    reader.BinaryMode = binary_mode;
    reader.BinaryByte = binary_byte;
    reader.AbsoluteOffset = 0;
    reader.BinaryOffset = -1;
}

fn line_buffer_view(reader: const GooseLineBuffer&) -> const u8[:] {
    return reader.Buffer[reader.Position..reader.LastLineTerminator];
}

fn line_buffer_find_byte(bytes: const u8[:], needle: u8) -> i64 {
    for index in bytes.len { if bytes[index] == needle { return index; } }
    return -1;
}

fn line_buffer_find_last_byte(bytes: const u8[:], needle: u8) -> i64 {
    var index = bytes.len;
    while index > 0 {
        index -= 1;
        if bytes[index] == needle { return index; }
    }
    return -1;
}

fn line_buffer_replace_bytes(
    bytes: u8[>..]&, start: i64, end: i64, source: u8, replacement: u8,
) -> i64 {
    if source == replacement { return -1; }
    var first = -1;
    for index in start..end {
        if bytes[index] != source { continue; }
        if first < 0 { first = index - start; }
        bytes[index] = replacement;
    }
    return first;
}

fn line_buffer_roll(reader: GooseLineBuffer&) {
    if reader.Position == reader.End {
        reader.Position = 0;
        reader.LastLineTerminator = 0;
        reader.End = 0;
        return;
    }
    let roll_length = reader.End - reader.Position;
    for index in roll_length { reader.Buffer[index] = reader.Buffer[reader.Position + index]; }
    reader.Position = 0;
    reader.LastLineTerminator = roll_length;
    reader.End = roll_length;
}

fn line_buffer_ensure_capacity(reader: GooseLineBuffer&) -> bool {
    if reader.End < reader.Buffer.len { return true; }
    let current_length = max(1, reader.Buffer.len);
    var additional = current_length * 2;
    if reader.AllocationLimit >= 0 {
        let used = reader.Buffer.len - reader.InitialCapacity;
        let remaining = reader.AllocationLimit - used;
        if remaining <= 0 { return false; }
        additional = min(additional, remaining);
    }
    if additional <= 0 { return false; }
    for _ in additional { reader.Buffer.push(0); }
    return reader.End < reader.Buffer.len;
}

// Returns 1 when a complete line buffer is available, 0 at EOF, and -1 when
// the configured extra-allocation limit is exceeded.
fn line_buffer_fill(reader: GooseLineBuffer&) -> i64 {
    if reader.BinaryMode == LINE_BUFFER_BINARY_QUIT && reader.BinaryOffset >= 0 {
        return if line_buffer_view(reader).len > 0 { 1 } else { 0 };
    }

    line_buffer_roll(reader);
    loop {
        if !line_buffer_ensure_capacity(reader) { return -1; }
        if reader.SourceOffset >= reader.Source.len {
            reader.LastLineTerminator = reader.End;
            return if line_buffer_view(reader).len > 0 { 1 } else { 0 };
        }

        let old_end = reader.End;
        let available = reader.Buffer.len - reader.End;
        let remaining = reader.Source.len - reader.SourceOffset;
        let read_length = min(available, remaining);
        for index in read_length {
            reader.Buffer[old_end + index] = reader.Source[reader.SourceOffset + index];
        }
        reader.SourceOffset += read_length;
        reader.End += read_length;

        if reader.BinaryMode == LINE_BUFFER_BINARY_QUIT {
            let marker = line_buffer_find_byte(reader.Buffer[old_end..reader.End], reader.BinaryByte);
            if marker >= 0 {
                reader.End = old_end + marker;
                reader.LastLineTerminator = reader.End;
                reader.BinaryOffset = reader.AbsoluteOffset + reader.End;
                return if reader.Position < reader.End { 1 } else { 0 };
            }
        } else if reader.BinaryMode == LINE_BUFFER_BINARY_CONVERT {
            let marker = line_buffer_replace_bytes(
                reader.Buffer, old_end, reader.End, reader.BinaryByte, reader.LineTerminator,
            );
            if marker >= 0 && reader.BinaryOffset < 0 {
                reader.BinaryOffset = reader.AbsoluteOffset + old_end + marker;
            }
        }

        let terminator = line_buffer_find_last_byte(reader.Buffer[old_end..reader.End], reader.LineTerminator);
        if terminator >= 0 {
            reader.LastLineTerminator = old_end + terminator + 1;
            return 1;
        }
    }
}

fn line_buffer_consume(reader: GooseLineBuffer&, amount: i64) {
    let available = line_buffer_view(reader).len;
    if amount < 0 || amount > available { return; }
    reader.Position += amount;
    reader.AbsoluteOffset += amount;
}
