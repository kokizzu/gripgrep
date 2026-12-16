#define _GNU_SOURCE

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>

typedef struct {
    const uint8_t *data;
    int64_t len;
} gripgrep_bytes;

int64_t gripgrep_path_os_error(
    gripgrep_bytes input, uint8_t *output, int64_t capacity
) {
    if (!input.data || input.len <= 0 || input.len >= 4096 || !output || capacity <= 0) {
        return -1;
    }
    char path[4096];
    memcpy(path, input.data, (size_t)input.len);
    path[input.len] = '\0';

    struct stat info;
    if (stat(path, &info) == 0) return 0;
    int error = errno;
    const char *message = strerror(error);
    if (!message) return -1;
    int64_t length = snprintf(
        (char *)output, (size_t)capacity, "%s (os error %d)", message, error
    );
    if (length < 0 || length >= capacity) return -1;
    return length;
}
