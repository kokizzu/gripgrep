#define _GNU_SOURCE

#include "goose.h"

#include <errno.h>
#include <dirent.h>
#include <stdint.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct {
    const uint8_t *data;
    int64_t len;
} gripgrep_bytes;

static int gripgrep_compare_directory_names(const void *left, const void *right) {
    const char *const *left_name = left;
    const char *const *right_name = right;
    return strcmp(*left_name, *right_name);
}

int32_t gripgrep_list_dir(gripgrep_bytes input, gs_rref output) {
    if (!input.data || input.len <= 0 || memchr(input.data, '\0', (size_t)input.len)) return 0;
    if ((uint64_t)input.len >= SIZE_MAX) return 0;
    char *path = malloc((size_t)input.len + 1);
    if (!path) return 0;
    memcpy(path, input.data, (size_t)input.len);
    path[input.len] = '\0';

    DIR *directory = opendir(path);
    free(path);
    if (!directory) return 0;

    char **entries = NULL;
    size_t count = 0;
    size_t capacity = 0;
    int success = 1;
    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(directory);
        if (!entry) {
            if (errno != 0) success = 0;
            break;
        }
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        if (count == capacity) {
            size_t next_capacity = capacity == 0 ? 16 : capacity * 2;
            if (next_capacity < capacity || next_capacity > SIZE_MAX / sizeof(*entries)) {
                success = 0;
                break;
            }
            char **next_entries = realloc(entries, next_capacity * sizeof(*entries));
            if (!next_entries) {
                success = 0;
                break;
            }
            entries = next_entries;
            capacity = next_capacity;
        }
        entries[count] = strdup(entry->d_name);
        if (!entries[count]) {
            success = 0;
            break;
        }
        count += 1;
    }
    closedir(directory);

    if (success) {
        qsort(entries, count, sizeof(*entries), gripgrep_compare_directory_names);
        for (size_t index = 0; index < count; index += 1) {
            size_t length = strlen(entries[index]);
            uint8_t delimiter = 0;
            gs_bld_append(output, entries[index], length);
            gs_bld_append(output, &delimiter, 1);
        }
    }
    for (size_t index = 0; index < count; index += 1) free(entries[index]);
    free(entries);
    return success;
}

static pthread_mutex_t gripgrep_parallel_output_mutex = PTHREAD_MUTEX_INITIALIZER;
static int64_t gripgrep_parallel_printed_bytes;

void gripgrep_parallel_stats_reset(void) {
    pthread_mutex_lock(&gripgrep_parallel_output_mutex);
    gripgrep_parallel_printed_bytes = 0;
    pthread_mutex_unlock(&gripgrep_parallel_output_mutex);
}

void gripgrep_parallel_stats_add(int64_t bytes) {
    pthread_mutex_lock(&gripgrep_parallel_output_mutex);
    gripgrep_parallel_printed_bytes += bytes;
    pthread_mutex_unlock(&gripgrep_parallel_output_mutex);
}

int64_t gripgrep_parallel_stats_total(void) {
    pthread_mutex_lock(&gripgrep_parallel_output_mutex);
    int64_t total = gripgrep_parallel_printed_bytes;
    pthread_mutex_unlock(&gripgrep_parallel_output_mutex);
    return total;
}

int64_t gripgrep_parallel_write_stdout(gripgrep_bytes input) {
    if (input.len < 0 || (input.len > 0 && !input.data)) return -EINVAL;
    if (input.len == 0) return 0;

    pthread_mutex_lock(&gripgrep_parallel_output_mutex);
    int64_t written = 0;
    while (written < input.len) {
        ssize_t count = write(STDOUT_FILENO, input.data + written, (size_t)(input.len - written));
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) {
            int error = count < 0 ? errno : EIO;
            pthread_mutex_unlock(&gripgrep_parallel_output_mutex);
            return -error;
        }
        written += count;
    }
    pthread_mutex_unlock(&gripgrep_parallel_output_mutex);
    return written;
}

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

static int gripgrep_matches_target(const struct stat *target, const char *path) {
    struct stat info;
    return stat(path, &info) == 0
        && target->st_dev == info.st_dev
        && target->st_ino == info.st_ino;
}

static int gripgrep_parent_path(char *path) {
    size_t length = strlen(path);
    while (length > 1 && path[length - 1] == '/') path[--length] = '\0';
    char *slash = strrchr(path, '/');
    if (!slash) {
        if (strcmp(path, ".") == 0) return 0;
        strcpy(path, ".");
        return 1;
    }
    if (slash == path) {
        if (path[1] == '\0') return 0;
        slash[1] = '\0';
        return 1;
    }
    *slash = '\0';
    return 1;
}

int64_t gripgrep_symlink_loop_ancestor(
    gripgrep_bytes input, uint8_t *output, int64_t capacity
) {
    if (!input.data || input.len <= 0 || input.len >= 4096 || !output || capacity <= 0) {
        return -1;
    }
    char child[4096];
    memcpy(child, input.data, (size_t)input.len);
    child[input.len] = '\0';

    struct stat target_info;
    if (stat(child, &target_info) != 0 || !S_ISDIR(target_info.st_mode)) return 0;

    char ancestor[4096];
    memcpy(ancestor, child, (size_t)input.len + 1);
    char *slash = strrchr(ancestor, '/');
    if (!slash) strcpy(ancestor, ".");
    else if (slash == ancestor) slash[1] = '\0';
    else *slash = '\0';

    for (;;) {
        if (gripgrep_matches_target(&target_info, ancestor)) {
            size_t length = strlen(ancestor);
            if ((int64_t)length >= capacity) return -1;
            memcpy(output, ancestor, length);
            return (int64_t)length;
        }
        if (strcmp(ancestor, ".") == 0 || strcmp(ancestor, "/") == 0) break;
        if (!gripgrep_parent_path(ancestor)) break;
    }

    char cwd[4096];
    if (!getcwd(cwd, sizeof(cwd))) return 0;
    while (strcmp(cwd, "/") != 0) {
        if (gripgrep_matches_target(&target_info, cwd)) {
            size_t length = strlen(cwd);
            if ((int64_t)length >= capacity) return -1;
            memcpy(output, cwd, length);
            return (int64_t)length;
        }
        if (!gripgrep_parent_path(cwd)) break;
    }
    if (gripgrep_matches_target(&target_info, "/")) {
        if (capacity < 2) return -1;
        memcpy(output, "/", 1);
        return 1;
    }
    return 0;
}
