#define PCRE2_CODE_UNIT_WIDTH 8

#include "goose.h"
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pcre2.h>

typedef struct {
    const uint8_t *data;
    int64_t len;
} gripgrep_bytes;

typedef struct {
    void *library;
    pcre2_code *(*compile)(PCRE2_SPTR, PCRE2_SIZE, uint32_t, int *, PCRE2_SIZE *, pcre2_compile_context *);
    void (*code_free)(pcre2_code *);
    int (*get_error_message)(int, PCRE2_UCHAR *, PCRE2_SIZE);
    int (*config)(uint32_t, void *);
    pcre2_compile_context *(*compile_context_create)(pcre2_general_context *);
    void (*compile_context_free)(pcre2_compile_context *);
    int (*set_newline)(pcre2_compile_context *, uint32_t);
    int (*pattern_info)(const pcre2_code *, uint32_t, void *);
    pcre2_match_data *(*match_data_create_from_pattern)(const pcre2_code *, pcre2_general_context *);
    void (*match_data_free)(pcre2_match_data *);
    int (*match)(const pcre2_code *, PCRE2_SPTR, PCRE2_SIZE, PCRE2_SIZE, uint32_t, pcre2_match_data *, pcre2_match_context *);
    PCRE2_SIZE *(*get_ovector_pointer)(pcre2_match_data *);
    int loaded;
} gripgrep_pcre2_api;

typedef struct {
    pcre2_code *code;
    pcre2_match_data *match_data;
    uint32_t capture_count;
} gripgrep_pcre2_matcher;

enum {
    GG_PCRE2_CASELESS = 1,
    GG_PCRE2_MULTILINE = 2,
    GG_PCRE2_DOTALL = 4,
    GG_PCRE2_UTF = 8,
    GG_PCRE2_UCP = 16,
    GG_PCRE2_CRLF = 32,
    GG_PCRE2_LITERAL = 64,
};

static gripgrep_pcre2_api gripgrep_pcre2;

static int gripgrep_pcre2_load(void) {
    if (gripgrep_pcre2.loaded) return gripgrep_pcre2.compile != NULL;
    gripgrep_pcre2.loaded = 1;
    gripgrep_pcre2.library = dlopen("libpcre2-8.so.0", RTLD_NOW | RTLD_LOCAL);
    if (!gripgrep_pcre2.library) {
        gripgrep_pcre2.library = dlopen("libpcre2-8.so", RTLD_NOW | RTLD_LOCAL);
    }
    if (!gripgrep_pcre2.library) return 0;

#define GG_PCRE2_LOAD(member, symbol) \
    do { \
        *(void **)(&gripgrep_pcre2.member) = dlsym(gripgrep_pcre2.library, symbol); \
        if (!gripgrep_pcre2.member) goto fail; \
    } while (0)
    GG_PCRE2_LOAD(compile, "pcre2_compile_8");
    GG_PCRE2_LOAD(code_free, "pcre2_code_free_8");
    GG_PCRE2_LOAD(get_error_message, "pcre2_get_error_message_8");
    GG_PCRE2_LOAD(config, "pcre2_config_8");
    GG_PCRE2_LOAD(compile_context_create, "pcre2_compile_context_create_8");
    GG_PCRE2_LOAD(compile_context_free, "pcre2_compile_context_free_8");
    GG_PCRE2_LOAD(set_newline, "pcre2_set_newline_8");
    GG_PCRE2_LOAD(pattern_info, "pcre2_pattern_info_8");
    GG_PCRE2_LOAD(match_data_create_from_pattern, "pcre2_match_data_create_from_pattern_8");
    GG_PCRE2_LOAD(match_data_free, "pcre2_match_data_free_8");
    GG_PCRE2_LOAD(match, "pcre2_match_8");
    GG_PCRE2_LOAD(get_ovector_pointer, "pcre2_get_ovector_pointer_8");
#undef GG_PCRE2_LOAD
    return 1;

fail:
#undef GG_PCRE2_LOAD
    dlclose(gripgrep_pcre2.library);
    gripgrep_pcre2.library = NULL;
    return 0;
}

int64_t gripgrep_pcre2_available(void) {
    return gripgrep_pcre2_load();
}

int64_t gripgrep_pcre2_version(uint8_t *output, int64_t capacity) {
    if (!output || capacity <= 0 || !gripgrep_pcre2_load()) return 0;

    PCRE2_UCHAR version[64] = {0};
    int jit_available = 0;
    if (gripgrep_pcre2.config(PCRE2_CONFIG_VERSION, version) < 0) return 0;
    if (gripgrep_pcre2.config(PCRE2_CONFIG_JIT, &jit_available) < 0) return 0;
    char *version_suffix = strchr((char *)version, ' ');
    if (version_suffix) *version_suffix = '\0';

    int length = snprintf((char *)output, (size_t)capacity,
        "PCRE2 %s is available (JIT is %s)\n",
        (const char *)version, jit_available ? "available" : "not available");
    if (length < 0 || (int64_t)length >= capacity) return 0;
    return (int64_t)length;
}

int64_t gripgrep_pcre2_compile(
    gripgrep_bytes pattern, int64_t flags, uint8_t *error_output, int64_t error_capacity
) {
    if (error_output && error_capacity > 0) error_output[0] = '\0';
    if (!gripgrep_pcre2_load()) {
        if (error_output && error_capacity > 0) {
            snprintf((char *)error_output, (size_t)error_capacity,
                "PCRE2 is not available in this build of grip/gg");
        }
        return 0;
    }
    if (pattern.len < 0 || (!pattern.data && pattern.len != 0)) return 0;

    uint32_t options = 0;
    if (flags & GG_PCRE2_CASELESS) options |= PCRE2_CASELESS;
    if (flags & GG_PCRE2_MULTILINE) options |= PCRE2_MULTILINE;
    if (flags & GG_PCRE2_DOTALL) options |= PCRE2_DOTALL;
    if (flags & GG_PCRE2_UTF) options |= PCRE2_UTF;
    if (flags & GG_PCRE2_UCP) options |= PCRE2_UCP;
    if (flags & GG_PCRE2_LITERAL) options |= PCRE2_LITERAL;

    pcre2_compile_context *context = gripgrep_pcre2.compile_context_create(NULL);
    if (!context) {
        if (error_output && error_capacity > 0) {
            snprintf((char *)error_output, (size_t)error_capacity,
                "could not allocate PCRE2 compile context");
        }
        return 0;
    }
    if ((flags & GG_PCRE2_CRLF)
        && gripgrep_pcre2.set_newline(context, PCRE2_NEWLINE_ANYCRLF) != 0) {
        gripgrep_pcre2.compile_context_free(context);
        if (error_output && error_capacity > 0) {
            snprintf((char *)error_output, (size_t)error_capacity,
                "could not configure PCRE2 CRLF mode");
        }
        return 0;
    }

    int error_code = 0;
    PCRE2_SIZE error_offset = 0;
    static const PCRE2_UCHAR empty_pattern[] = {0};
    const PCRE2_UCHAR *pattern_bytes = pattern.data ? (const PCRE2_UCHAR *)pattern.data : empty_pattern;
    pcre2_code *code = gripgrep_pcre2.compile(
        pattern_bytes, (PCRE2_SIZE)pattern.len, options,
        &error_code, &error_offset, context);
    gripgrep_pcre2.compile_context_free(context);
    if (!code) {
        if (error_output && error_capacity > 0) {
            PCRE2_UCHAR message[256] = {0};
            int message_length = gripgrep_pcre2.get_error_message(
                error_code, message, sizeof(message));
            if (message_length < 0) {
                snprintf((char *)error_output, (size_t)error_capacity,
                    "PCRE2 compilation failed at offset %zu", (size_t)error_offset);
            } else {
                snprintf((char *)error_output, (size_t)error_capacity,
                    "PCRE2 compilation failed at offset %zu: %s",
                    (size_t)error_offset, (const char *)message);
            }
        }
        return 0;
    }

    gripgrep_pcre2_matcher *matcher = calloc(1, sizeof(*matcher));
    if (!matcher) {
        gripgrep_pcre2.code_free(code);
        if (error_output && error_capacity > 0) {
            snprintf((char *)error_output, (size_t)error_capacity,
                "could not allocate PCRE2 matcher");
        }
        return 0;
    }
    matcher->code = code;
    matcher->match_data = gripgrep_pcre2.match_data_create_from_pattern(code, NULL);
    if (!matcher->match_data
        || gripgrep_pcre2.pattern_info(code, PCRE2_INFO_CAPTURECOUNT, &matcher->capture_count) != 0) {
        if (matcher->match_data) gripgrep_pcre2.match_data_free(matcher->match_data);
        gripgrep_pcre2.code_free(code);
        free(matcher);
        if (error_output && error_capacity > 0) {
            snprintf((char *)error_output, (size_t)error_capacity,
                "could not initialize PCRE2 matcher");
        }
        return 0;
    }
    return (int64_t)(intptr_t)matcher;
}

static int gripgrep_pcre2_match_once(
    gripgrep_pcre2_matcher *matcher, gripgrep_bytes text, PCRE2_SIZE start_offset,
    PCRE2_SIZE **ovector
) {
    if (!matcher || text.len < 0 || (!text.data && text.len != 0)
        || start_offset > (PCRE2_SIZE)text.len) return PCRE2_ERROR_BADOPTION;
    static const PCRE2_UCHAR empty_subject[] = {0};
    const PCRE2_UCHAR *subject = text.data ? (const PCRE2_UCHAR *)text.data : empty_subject;
    int result = gripgrep_pcre2.match(
        matcher->code, subject, (PCRE2_SIZE)text.len, start_offset, 0,
        matcher->match_data, NULL);
    if (result >= 0 && ovector) *ovector = gripgrep_pcre2.get_ovector_pointer(matcher->match_data);
    return result;
}

int64_t gripgrep_pcre2_find(
    int64_t handle, gripgrep_bytes text, int64_t start_offset, int64_t output[2]
) {
    gripgrep_pcre2_matcher *matcher = (gripgrep_pcre2_matcher *)(intptr_t)handle;
    if (output) output[0] = output[1] = -1;
    PCRE2_SIZE *ovector = NULL;
    if (start_offset < 0) return PCRE2_ERROR_BADOPTION;
    int result = gripgrep_pcre2_match_once(matcher, text, (PCRE2_SIZE)start_offset, &ovector);
    if (result == PCRE2_ERROR_NOMATCH) return 0;
    if (result < 0 || !ovector || !output) return result;
    output[0] = ovector[0] == PCRE2_UNSET ? -1 : (int64_t)ovector[0];
    output[1] = ovector[1] == PCRE2_UNSET ? -1 : (int64_t)ovector[1];
    return 1;
}

int64_t gripgrep_pcre2_captures(
    int64_t handle, gripgrep_bytes text, gs_rref output
) {
    gripgrep_pcre2_matcher *matcher = (gripgrep_pcre2_matcher *)(intptr_t)handle;
    PCRE2_SIZE *ovector = NULL;
    int result = gripgrep_pcre2_match_once(matcher, text, 0, &ovector);
    if (result < 0 || !ovector) return 0;
    uint32_t count = matcher->capture_count + 1;
    for (uint32_t group = 0; group < count; group += 1) {
        int64_t slots[2];
        PCRE2_SIZE start = ovector[group * 2];
        PCRE2_SIZE end = ovector[group * 2 + 1];
        slots[0] = start == PCRE2_UNSET ? -1 : (int64_t)start;
        slots[1] = end == PCRE2_UNSET ? -1 : (int64_t)end;
        gs_bld_append(output, slots, sizeof(slots));
    }
    return (int64_t)count;
}

void gripgrep_pcre2_close(int64_t handle) {
    gripgrep_pcre2_matcher *matcher = (gripgrep_pcre2_matcher *)(intptr_t)handle;
    if (!matcher) return;
    if (matcher->match_data) gripgrep_pcre2.match_data_free(matcher->match_data);
    if (matcher->code) gripgrep_pcre2.code_free(matcher->code);
    free(matcher);
}
