#include "goose.h"

#include <errno.h>
#include <iconv.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    const uint8_t *data;
    int64_t len;
} gripgrep_bytes;

enum {
    GG_ENCODING_UTF_8 = 2,
    GG_ENCODING_UTF_16LE = 3,
    GG_ENCODING_UTF_16BE = 4,
    GG_ENCODING_SHIFT_JIS = 6,
    GG_ENCODING_EUC_JP = 7,
    GG_ENCODING_WINDOWS_1250 = 8,
    GG_ENCODING_WINDOWS_1251 = 9,
    GG_ENCODING_WINDOWS_1252 = 10,
    GG_ENCODING_WINDOWS_1253 = 11,
    GG_ENCODING_WINDOWS_1254 = 12,
    GG_ENCODING_WINDOWS_1255 = 13,
    GG_ENCODING_WINDOWS_1256 = 14,
    GG_ENCODING_WINDOWS_1257 = 15,
    GG_ENCODING_WINDOWS_1258 = 16,
    GG_ENCODING_WINDOWS_874 = 17,
    GG_ENCODING_IBM866 = 18,
    GG_ENCODING_ISO_8859_2 = 19,
    GG_ENCODING_ISO_8859_3 = 20,
    GG_ENCODING_ISO_8859_4 = 21,
    GG_ENCODING_ISO_8859_5 = 22,
    GG_ENCODING_ISO_8859_6 = 23,
    GG_ENCODING_ISO_8859_7 = 24,
    GG_ENCODING_ISO_8859_8 = 25,
    GG_ENCODING_ISO_8859_8_I = 26,
    GG_ENCODING_ISO_8859_10 = 27,
    GG_ENCODING_ISO_8859_13 = 28,
    GG_ENCODING_ISO_8859_14 = 29,
    GG_ENCODING_ISO_8859_15 = 30,
    GG_ENCODING_ISO_8859_16 = 31,
    GG_ENCODING_GBK = 32,
    GG_ENCODING_GB18030 = 33,
    GG_ENCODING_BIG5 = 34,
    GG_ENCODING_EUC_KR = 35,
    GG_ENCODING_ISO_2022_JP = 36,
    GG_ENCODING_MACINTOSH = 37,
    GG_ENCODING_KOI8_R = 38,
    GG_ENCODING_KOI8_U = 39,
    GG_ENCODING_X_MAC_CYRILLIC = 40,
    GG_ENCODING_X_USER_DEFINED = 41,
    GG_ENCODING_REPLACEMENT = -1,
};

typedef struct {
    iconv_t converter;
    uint8_t pending[8];
    size_t pending_len;
    int64_t encoding_kind;
    int x_user_defined;
} gripgrep_iconv_state;

typedef struct {
    const char *label;
    int64_t kind;
} gripgrep_encoding_label;

#define GG_ENCODING_LABEL(name, value) {value, GG_ENCODING_##name},
static const gripgrep_encoding_label gripgrep_encoding_labels[] = {
#include "encoding_labels.inc"
};
#undef GG_ENCODING_LABEL

int64_t gripgrep_encoding_label_kind(gripgrep_bytes input) {
    if (input.len < 0 || (!input.data && input.len != 0)) return -1;
    size_t start = 0;
    size_t end = (size_t)input.len;
    while (start < end) {
        uint8_t byte = input.data[start];
        if (byte != '\t' && byte != '\n' && byte != '\f' && byte != '\r' && byte != ' ') break;
        start += 1;
    }
    while (end > start) {
        uint8_t byte = input.data[end - 1];
        if (byte != '\t' && byte != '\n' && byte != '\f' && byte != '\r' && byte != ' ') break;
        end -= 1;
    }
    if (end - start > 127) return -1;
    char normalized[128];
    size_t length = end - start;
    for (size_t index = 0; index < length; index += 1) {
        uint8_t byte = input.data[start + index];
        normalized[index] = (byte >= 'A' && byte <= 'Z') ? (char)(byte + ('a' - 'A')) : (char)byte;
    }
    for (size_t index = 0; index < sizeof(gripgrep_encoding_labels) / sizeof(gripgrep_encoding_labels[0]); index += 1) {
        const gripgrep_encoding_label *entry = &gripgrep_encoding_labels[index];
        size_t label_len = strlen(entry->label);
        if (label_len == length && memcmp(normalized, entry->label, length) == 0) return entry->kind;
    }
    return -1;
}

static gripgrep_iconv_state *gripgrep_iconv_state_from_handle(int64_t handle) {
    return (gripgrep_iconv_state *)(intptr_t)handle;
}

static void gripgrep_iconv_append_replacement(gs_rref output) {
    static const uint8_t replacement[] = {0xEF, 0xBF, 0xBD};
    gs_bld_append(output, replacement, sizeof(replacement));
}

static int gripgrep_iconv_append_output(gs_rref output, const char *buffer, size_t used) {
    if (used == 0) return 0;
    gs_bld_append(output, buffer, used);
    return 0;
}

/* Convert one complete byte sequence and retain incomplete tails and decoder
 * state across calls. Invalid input is represented by U+FFFD. */
static int gripgrep_iconv_convert(
    gripgrep_iconv_state *state,
    char *input,
    size_t input_len,
    gs_rref output
) {
    if (state->x_user_defined) {
        for (size_t index = 0; index < input_len; index += 1) {
            uint8_t byte = (uint8_t)input[index];
            if (byte < 0x80) {
                gs_bld_append(output, &byte, 1);
            } else {
                uint32_t codepoint = 0xF780 + byte - 0x80;
                char encoded[3] = {
                    (char)(0xE0 | (codepoint >> 12)),
                    (char)(0x80 | ((codepoint >> 6) & 0x3F)),
                    (char)(0x80 | (codepoint & 0x3F)),
                };
                gs_bld_append(output, encoded, sizeof(encoded));
            }
        }
        return 0;
    }
    while (input_len > 0) {
        char buffer[8192];
        char *out = buffer;
        size_t out_left = sizeof(buffer);
        char *before = input;
        size_t before_left = input_len;
        errno = 0;
        size_t result = iconv(state->converter, &input, &input_len, &out, &out_left);
        size_t used = sizeof(buffer) - out_left;
        gripgrep_iconv_append_output(output, buffer, used);

        if (result != (size_t)-1) {
            if (input_len == before_left && used == 0) return -1;
            continue;
        }
        if (errno == E2BIG) continue;
        if (errno == EINVAL) {
            if (input_len > sizeof(state->pending)) return -1;
            memcpy(state->pending, input, input_len);
            state->pending_len = input_len;
            return 0;
        }
        if (errno == EILSEQ) {
            uint8_t byte = (uint8_t)*input;
            if (state->encoding_kind == GG_ENCODING_WINDOWS_1252
                && (byte == 0x81 || byte == 0x8D || byte == 0x8F || byte == 0x90 || byte == 0x9D)) {
                uint8_t control[2] = {0xC2, byte};
                gs_bld_append(output, control, sizeof(control));
            } else {
                gripgrep_iconv_append_replacement(output);
            }
            input += 1;
            input_len -= 1;
            continue;
        }
        return -1;
    }
    return 0;
}

int64_t gripgrep_iconv_open(int64_t encoding_kind) {
    const char *name = NULL;
    gripgrep_iconv_state *state = calloc(1, sizeof(*state));
    if (!state) return 0;
    state->encoding_kind = encoding_kind;
    if (encoding_kind == GG_ENCODING_X_USER_DEFINED) {
        state->x_user_defined = 1;
    } else {
        switch (encoding_kind) {
            case GG_ENCODING_UTF_8: name = "UTF-8"; break;
            case GG_ENCODING_SHIFT_JIS: name = "SHIFT_JIS"; break;
            case GG_ENCODING_EUC_JP: name = "EUC-JP"; break;
            case GG_ENCODING_WINDOWS_1250: name = "CP1250"; break;
            case GG_ENCODING_WINDOWS_1251: name = "CP1251"; break;
            case GG_ENCODING_WINDOWS_1252: name = "CP1252"; break;
            case GG_ENCODING_WINDOWS_1253: name = "CP1253"; break;
            case GG_ENCODING_WINDOWS_1254: name = "CP1254"; break;
            case GG_ENCODING_WINDOWS_1255: name = "CP1255"; break;
            case GG_ENCODING_WINDOWS_1256: name = "CP1256"; break;
            case GG_ENCODING_WINDOWS_1257: name = "CP1257"; break;
            case GG_ENCODING_WINDOWS_1258: name = "CP1258"; break;
            case GG_ENCODING_WINDOWS_874: name = "CP874"; break;
            case GG_ENCODING_IBM866: name = "CP866"; break;
            case GG_ENCODING_ISO_8859_2: name = "ISO-8859-2"; break;
            case GG_ENCODING_ISO_8859_3: name = "ISO-8859-3"; break;
            case GG_ENCODING_ISO_8859_4: name = "ISO-8859-4"; break;
            case GG_ENCODING_ISO_8859_5: name = "ISO-8859-5"; break;
            case GG_ENCODING_ISO_8859_6: name = "ISO-8859-6"; break;
            case GG_ENCODING_ISO_8859_7: name = "ISO-8859-7"; break;
            case GG_ENCODING_ISO_8859_8: name = "ISO-8859-8"; break;
            case GG_ENCODING_ISO_8859_8_I: name = "ISO-8859-8"; break;
            case GG_ENCODING_ISO_8859_10: name = "ISO-8859-10"; break;
            case GG_ENCODING_ISO_8859_13: name = "ISO-8859-13"; break;
            case GG_ENCODING_ISO_8859_14: name = "ISO-8859-14"; break;
            case GG_ENCODING_ISO_8859_15: name = "ISO-8859-15"; break;
            case GG_ENCODING_ISO_8859_16: name = "ISO-8859-16"; break;
            case GG_ENCODING_GBK: name = "GBK"; break;
            case GG_ENCODING_GB18030: name = "GB18030"; break;
            case GG_ENCODING_BIG5: name = "BIG5"; break;
            case GG_ENCODING_EUC_KR: name = "EUC-KR"; break;
            case GG_ENCODING_ISO_2022_JP: name = "ISO-2022-JP"; break;
            case GG_ENCODING_MACINTOSH: name = "MACINTOSH"; break;
            case GG_ENCODING_KOI8_R: name = "KOI8-R"; break;
            case GG_ENCODING_KOI8_U: name = "KOI8-U"; break;
            case GG_ENCODING_X_MAC_CYRILLIC: name = "MAC-CYRILLIC"; break;
            default:
                free(state);
                return 0;
        }
        state->converter = iconv_open("UTF-8", name);
        if (state->converter == (iconv_t)-1) {
            free(state);
            return 0;
        }
    }
    return (int64_t)(intptr_t)state;
}

int32_t gripgrep_iconv_decode(int64_t handle, gripgrep_bytes input, gs_rref output) {
    gripgrep_iconv_state *state = gripgrep_iconv_state_from_handle(handle);
    if (!state || input.len < 0 || (!input.data && input.len != 0)) return -1;
    if ((uint64_t)input.len > SIZE_MAX - state->pending_len) return -1;

    size_t total = state->pending_len + (size_t)input.len;
    char *combined = malloc(total ? total : 1);
    if (!combined) return -1;
    memcpy(combined, state->pending, state->pending_len);
    if (input.len > 0) memcpy(combined + state->pending_len, input.data, (size_t)input.len);
    state->pending_len = 0;
    int result = gripgrep_iconv_convert(state, combined, total, output);
    free(combined);
    return result;
}

int32_t gripgrep_iconv_finish(int64_t handle, gs_rref output) {
    gripgrep_iconv_state *state = gripgrep_iconv_state_from_handle(handle);
    if (!state) return -1;
    if (state->x_user_defined) return 0;
    if (state->pending_len > 0) {
        gripgrep_iconv_append_replacement(output);
        state->pending_len = 0;
    }
    for (;;) {
        char buffer[64];
        char *out = buffer;
        size_t out_left = sizeof(buffer);
        errno = 0;
        size_t result = iconv(state->converter, NULL, NULL, &out, &out_left);
        gripgrep_iconv_append_output(output, buffer, sizeof(buffer) - out_left);
        if (result != (size_t)-1) return 0;
        if (errno != E2BIG) return -1;
    }
}

void gripgrep_iconv_close(int64_t handle) {
    gripgrep_iconv_state *state = gripgrep_iconv_state_from_handle(handle);
    if (!state) return;
    if (!state->x_user_defined) iconv_close(state->converter);
    free(state);
}
