#define _POSIX_C_SOURCE 200809L

#include <brotli/decode.h>
#include <lz4frame.h>

#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static int fail(const char *message) {
    fprintf(stderr, "test decompressor: %s\n", message);
    return 1;
}

static int write_output(const uint8_t *data, size_t size) {
    if (size == 0) return 0;
    return fwrite(data, 1, size, stdout) == size ? 0 : -1;
}

static int decompress_brotli(FILE *input) {
    uint8_t in_buffer[32768];
    uint8_t out_buffer[32768];
    BrotliDecoderState *state = BrotliDecoderCreateInstance(NULL, NULL, NULL);
    if (state == NULL) return fail("could not initialize Brotli decoder");

    size_t available_in = 0;
    const uint8_t *next_in = in_buffer;
    int eof = 0;
    int status = 1;
    for (;;) {
        if (available_in == 0 && !eof) {
            available_in = fread(in_buffer, 1, sizeof(in_buffer), input);
            next_in = in_buffer;
            if (available_in == 0) {
                if (ferror(input)) {
                    fail("could not read Brotli input");
                    break;
                }
                eof = 1;
            }
        }

        size_t available_out = sizeof(out_buffer);
        uint8_t *next_out = out_buffer;
        BrotliDecoderResult result = BrotliDecoderDecompressStream(
            state, &available_in, &next_in, &available_out, &next_out, NULL);
        if (write_output(out_buffer, sizeof(out_buffer) - available_out) != 0) {
            fail("could not write Brotli output");
            break;
        }
        if (result == BROTLI_DECODER_RESULT_SUCCESS) {
            status = 0;
            break;
        }
        if (result == BROTLI_DECODER_RESULT_ERROR) {
            fail("invalid Brotli input");
            break;
        }
        if (result == BROTLI_DECODER_RESULT_NEEDS_MORE_INPUT && eof) {
            fail("truncated Brotli input");
            break;
        }
    }
    BrotliDecoderDestroyInstance(state);
    return status;
}

static int decompress_lz4(FILE *input) {
    uint8_t in_buffer[32768];
    uint8_t out_buffer[32768];
    LZ4F_dctx *context = NULL;
    size_t result = LZ4F_createDecompressionContext(&context, LZ4F_VERSION);
    if (LZ4F_isError(result)) return fail("could not initialize LZ4 decoder");

    size_t available_in = 0;
    size_t consumed = 0;
    int eof = 0;
    int status = 1;
    for (;;) {
        if (consumed == available_in && !eof) {
            available_in = fread(in_buffer, 1, sizeof(in_buffer), input);
            consumed = 0;
            if (available_in == 0) {
                if (ferror(input)) {
                    fail("could not read LZ4 input");
                    break;
                }
                eof = 1;
            }
        }

        size_t source_size = available_in - consumed;
        size_t output_size = sizeof(out_buffer);
        result = LZ4F_decompress(context, out_buffer, &output_size,
                                 in_buffer + consumed, &source_size, NULL);
        if (LZ4F_isError(result)) {
            fail(LZ4F_getErrorName(result));
            break;
        }
        consumed += source_size;
        if (write_output(out_buffer, output_size) != 0) {
            fail("could not write LZ4 output");
            break;
        }
        if (result == 0) {
            status = 0;
            break;
        }
        if (eof && consumed == available_in && output_size == 0) {
            fail("truncated LZ4 input");
            break;
        }
    }
    LZ4F_freeDecompressionContext(context);
    return status;
}

static void record_successful_decode(const char *program_path) {
    const char *marker_dir = getenv("GRIPGREP_TEST_CODEC_MARKER_DIR");
    if (marker_dir == NULL || marker_dir[0] == '\0') return;
    const char *program = strrchr(program_path, '/');
    program = program == NULL ? program_path : program + 1;
    size_t dir_len = strlen(marker_dir);
    size_t program_len = strlen(program);
    if (dir_len > SIZE_MAX - program_len - sizeof("/.calls")) return;
    size_t length = dir_len + 1 + program_len;
    char *marker_path = malloc(length + sizeof(".calls"));
    if (marker_path == NULL) return;
    memcpy(marker_path, marker_dir, dir_len);
    marker_path[dir_len] = '/';
    memcpy(marker_path + dir_len + 1, program, program_len);
    memcpy(marker_path + length, ".calls", sizeof(".calls"));
    FILE *marker = fopen(marker_path, "a");
    if (marker != NULL) {
        fputs("decoded\n", marker);
        fclose(marker);
    }
    free(marker_path);
}

int main(int argc, char **argv) {
    const char *program = strrchr(argv[0], '/');
    program = program == NULL ? argv[0] : program + 1;
    if (argc == 2 && strcmp(argv[1], "--help") == 0) {
        printf("%s test adapter: -d -c -- FILE\n", program);
        return 0;
    }
    if (argc != 5 || strcmp(argv[1], "-d") != 0 || strcmp(argv[2], "-c") != 0
        || strcmp(argv[3], "--") != 0) {
        return fail("expected -d -c -- FILE");
    }

    FILE *input = fopen(argv[4], "rb");
    if (input == NULL) return fail("could not open input file");
    int status;
    if (strcmp(program, "brotli") == 0) status = decompress_brotli(input);
    else if (strcmp(program, "lz4") == 0) status = decompress_lz4(input);
    else status = fail("adapter must be invoked as brotli or lz4");
    fclose(input);
    if (fflush(stdout) != 0) return fail("could not flush output");
    if (status == 0) record_successful_decode(argv[0]);
    return status;
}
