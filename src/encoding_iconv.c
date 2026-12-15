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

typedef struct {
    iconv_t converter;
    uint8_t pending[8];
    size_t pending_len;
} gripgrep_iconv_state;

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

/* Convert one complete byte sequence, retaining an incomplete tail for the
 * next call. Shift_JIS and EUC-JP are stateless, so invalid bytes can be
 * replaced and skipped one at a time without losing decoder state. */
static int gripgrep_iconv_convert(
    gripgrep_iconv_state *state,
    char *input,
    size_t input_len,
    gs_rref output
) {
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
            gripgrep_iconv_append_replacement(output);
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
    if (encoding_kind == 6) name = "SHIFT_JIS";
    else if (encoding_kind == 7) name = "EUC-JP";
    else return 0;

    iconv_t converter = iconv_open("UTF-8", name);
    if (converter == (iconv_t)-1) return 0;
    gripgrep_iconv_state *state = calloc(1, sizeof(*state));
    if (!state) {
        iconv_close(converter);
        return 0;
    }
    state->converter = converter;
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
    iconv_close(state->converter);
    free(state);
}
