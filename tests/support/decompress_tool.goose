import ffi;
import os;

extern "brotlidec" {
    fn BrotliDecoderDecompress(
        encoded_size:   u64,
        encoded_buffer: const u8&,
        decoded_size:   u64&,
        decoded_buffer: u8&,
    ) -> i32;
}

extern "lz4" {
    fn LZ4F_isError(code: u64) -> u32;
    fn LZ4F_getErrorName(code: u64) -> u64;
    fn LZ4F_createDecompressionContext(context: u64&, version: u32) -> u64;
    fn LZ4F_freeDecompressionContext(context: u64) -> u64;
    fn LZ4F_decompress(
        context:          u64,
        destination:      u8&,
        destination_size: u64&,
        source:           const u8&,
        source_size:      u64&,
        options:          u64,
    ) -> u64;
}

const LZ4F_VERSION = 100;
const IO_CHUNK_SIZE = 32768;
const BROTLI_INITIAL_OUTPUT = 64;
const BROTLI_OUTPUT_LIMIT = 67108864;

fn fail(message: const u8[:]) {
    write_stderr(str("test decompressor: ", message, "\n"));
    flush_stdout();
    exit(1);
}

fn program_name(path: const u8[:]) -> const u8[:] {
    var start = 0;
    for i in path.len {
        if path[i] == '/' || path[i] == '\\' {
            start = i + 1;
        }
    }
    return path[start..];
}

fn record_successful_decode(program: const u8[:]) {
    var directory: u8[>..] = [];
    if !env("GRIPGREP_TEST_CODEC_MARKER_DIR", directory) || directory.len == 0 {
        return;
    }
    let marker_path = str(directory, "/", program, ".calls");
    append_file(marker_path, "decoded\n");
}

fn write_brotli(input: const u8[:]) -> bool {
    if input.len == 0 { return false; }
    var output: u8[>..] = [];
    // Start small so the pinned fixture exercises output-buffer growth.
    var capacity = BROTLI_INITIAL_OUTPUT;
    loop {
        output.resize(capacity, 0);
        var output_size = capacity as! u64;
        let status = BrotliDecoderDecompress(
            input.len as! u64, input[0], output_size, output[0]);
        if status == 1 {
            output.resize(output_size as! i64, 0);
            write_stdout(output);
            return true;
        }
        if output_size == capacity as! u64 && capacity < BROTLI_OUTPUT_LIMIT {
            capacity *= 2;
            if capacity > BROTLI_OUTPUT_LIMIT { capacity = BROTLI_OUTPUT_LIMIT; }
            continue;
        }
        output.resize(output_size as! i64, 0);
        write_stdout(output);
        return false;
    }
}

fn lz4_error_name(code: u64) -> u8[>..] {
    var message: u8[>..] = [];
    ffi::cstr(LZ4F_getErrorName(code), message);
    return message;
}

fn write_lz4(input: const u8[:]) -> bool {
    var context: u64 = 0;
    let initialized = LZ4F_createDecompressionContext(context, LZ4F_VERSION);
    if LZ4F_isError(initialized) != 0 {
        fail(lz4_error_name(initialized));
    }
    if input.len == 0 {
        LZ4F_freeDecompressionContext(context);
        return false;
    }

    var empty_source: u8[1]             = [0];
    var destination:  u8[IO_CHUNK_SIZE] = [0; IO_CHUNK_SIZE];
    var consumed:     i64               = 0;
    loop {
        var source_size:      u64 = 0;
        var destination_size: u64 = IO_CHUNK_SIZE;
        var hint:             u64 = 0;
        if consumed < input.len {
            source_size = (input.len - consumed) as! u64;
            hint = LZ4F_decompress(
                context, destination[0], destination_size,
                input[consumed], source_size, 0);
        } else {
            hint = LZ4F_decompress(
                context, destination[0], destination_size,
                empty_source[0], source_size, 0);
        }
        consumed += source_size as! i64;
        if destination_size > 0 {
            write_stdout(destination[..(destination_size as! i64)]);
        }
        if LZ4F_isError(hint) != 0 {
            LZ4F_freeDecompressionContext(context);
            fail(lz4_error_name(hint));
        }
        if hint == 0 {
            LZ4F_freeDecompressionContext(context);
            return true;
        }
        if consumed == input.len && destination_size == 0 {
            LZ4F_freeDecompressionContext(context);
            return false;
        }
        if source_size == 0 && destination_size == 0 {
            LZ4F_freeDecompressionContext(context);
            return false;
        }
    }
}

fn main() {
    let arguments = args();
    let program = program_name(arguments[0]);
    if arguments.len == 2 && arguments[1] == "--help" {
        write_stdout(str(program, " test adapter: -d -c -- FILE\n"));
        return;
    }
    if arguments.len != 5 || arguments[1] != "-d" || arguments[2] != "-c" || arguments[3] != "--" {
        fail("expected -d -c -- FILE");
    }

    var input: u8[>..] = [];
    if !read_file(arguments[4], input) {
        fail("could not open input file");
    }

    var succeeded = false;
    if program == "brotli" {
        succeeded = write_brotli(input);
        if !succeeded { fail("invalid or truncated Brotli input"); }
    } else if program == "lz4" {
        succeeded = write_lz4(input);
        if !succeeded { fail("invalid or truncated LZ4 input"); }
    } else {
        fail("adapter must be invoked as brotli or lz4");
    }

    flush_stdout();
    record_successful_decode(program);
}
