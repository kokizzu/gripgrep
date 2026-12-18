#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    const uint8_t *data;
    int64_t len;
} gripgrep_bytes;

int32_t gripgrep_test_write_file(gripgrep_bytes path, gripgrep_bytes contents) {
    static const char allowed_prefix[] = "fixtures/";
    if (!path.data || path.len <= (int64_t)(sizeof(allowed_prefix) - 1)
        || path.len > 4095 || contents.len < 0
        || (contents.len > 0 && !contents.data)
        || memcmp(path.data, allowed_prefix, sizeof(allowed_prefix) - 1) != 0
        || memchr(path.data, '\0', (size_t)path.len)) {
        return 0;
    }
    size_t component_start = sizeof(allowed_prefix) - 1;
    for (size_t index = component_start; index <= (size_t)path.len; index++) {
        if (index != (size_t)path.len && path.data[index] != '/') continue;
        size_t component_length = index - component_start;
        if (component_length == 2 && path.data[component_start] == '.'
            && path.data[component_start + 1] == '.') {
            return 0;
        }
        component_start = index + 1;
    }
    char *path_z = malloc((size_t)path.len + 1);
    if (!path_z) return 0;
    memcpy(path_z, path.data, (size_t)path.len);
    path_z[path.len] = '\0';
    FILE *file = fopen(path_z, "wb");
    free(path_z);
    if (!file) return 0;
    size_t written = 0;
    if (contents.len > 0 && contents.data) {
        written = fwrite(contents.data, 1, (size_t)contents.len, file);
    }
    int close_error = fclose(file);
    return written == (size_t)contents.len && close_error == 0;
}
