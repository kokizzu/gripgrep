import os;
import .lz4_frame;
import .brotli_decoder;

const BROTLI_OUTPUT_LIMIT = 67108864;

fn brotli_output_limit() -> i64 {
    var raw: u8[>..] = [];
    if !env("GRIPGREP_TEST_BROTLI_OUTPUT_LIMIT", raw) || raw.len == 0 {
        return BROTLI_OUTPUT_LIMIT;
    }
    var value = 0;
    for i in raw.len {
        let digit = raw[i];
        if digit < '0' || digit > '9' { return BROTLI_OUTPUT_LIMIT; }
        if value > BROTLI_OUTPUT_LIMIT / 10 { return BROTLI_OUTPUT_LIMIT; }
        value = value * 10 + (digit - '0');
        if value > BROTLI_OUTPUT_LIMIT { return BROTLI_OUTPUT_LIMIT; }
    }
    if value <= 0 { return BROTLI_OUTPUT_LIMIT; }
    return value;
}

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
    var output: u8[>..] = [];
    let success = brotli_decoder::decode(input, output, brotli_output_limit());
    if output.len > 0 { write_stdout(output); }
    return success;
}

fn write_lz4(input: const u8[:]) -> bool {
    var output: u8[>..] = [];
    let success = lz4_frame::decode_frame(input, output);
    if output.len > 0 { write_stdout(output); }
    return success;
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
