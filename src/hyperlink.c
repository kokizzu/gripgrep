#define _GNU_SOURCE

#include <errno.h>
#include <stdint.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct {
    const uint8_t *data;
    int64_t len;
} gripgrep_bytes;

extern char **environ;

static char *gripgrep_hyperlink_copy(gripgrep_bytes input) {
    if (!input.data || input.len <= 0 || input.len >= 4096) return NULL;
    char *copy = malloc((size_t)input.len + 1);
    if (!copy) return NULL;
    memcpy(copy, input.data, (size_t)input.len);
    copy[input.len] = '\0';
    return copy;
}

int64_t gripgrep_hyperlink_canonical_path(
    gripgrep_bytes input, uint8_t *output, int64_t capacity
) {
    if (!input.data || input.len <= 0 || input.len >= 4096 || !output || capacity <= 0) {
        return -1;
    }
    char path[4096];
    memcpy(path, input.data, (size_t)input.len);
    path[input.len] = '\0';
    char *canonical = realpath(path, NULL);
    if (!canonical) return -1;
    size_t length = strlen(canonical);
    if (length >= (size_t)capacity) {
        free(canonical);
        return -1;
    }
    memcpy(output, canonical, length);
    free(canonical);
    return (int64_t)length;
}

int64_t gripgrep_hyperlink_hostname(uint8_t *output, int64_t capacity) {
    if (!output || capacity < 2 || (uint64_t)capacity > SIZE_MAX) return -1;
    memset(output, 0, (size_t)capacity);
    if (gethostname((char *)output, (size_t)capacity) != 0) return -1;
    output[capacity - 1] = '\0';
    size_t length = strnlen((char *)output, (size_t)capacity);
    if (length == (size_t)capacity) return -1;
    return (int64_t)length;
}

int64_t gripgrep_hyperlink_hostname_command(
    gripgrep_bytes command, uint8_t *output, int64_t capacity
) {
    if (!output || capacity < 2 || (uint64_t)capacity > SIZE_MAX) return -1;
    char *binary = gripgrep_hyperlink_copy(command);
    if (!binary) return -1;
    int pipefd[2];
    if (pipe(pipefd) != 0) {
        free(binary);
        return -1;
    }
    posix_spawn_file_actions_t actions;
    int status = posix_spawn_file_actions_init(&actions);
    if (status != 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        free(binary);
        return -1;
    }
    status = posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDOUT_FILENO);
    if (status == 0) status = posix_spawn_file_actions_addclose(&actions, pipefd[0]);
    if (status == 0) status = posix_spawn_file_actions_addclose(&actions, pipefd[1]);
    if (status == 0) status = posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0);
    if (status != 0) {
        posix_spawn_file_actions_destroy(&actions);
        close(pipefd[0]);
        close(pipefd[1]);
        free(binary);
        return -1;
    }
    char *argv[] = {binary, NULL};
    pid_t child = 0;
    status = posix_spawnp(&child, binary, &actions, NULL, argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    close(pipefd[1]);
    if (status != 0) {
        close(pipefd[0]);
        free(binary);
        return -1;
    }
    size_t used = 0;
    int overflow = 0;
    uint8_t chunk[512];
    for (;;) {
        ssize_t count = read(pipefd[0], chunk, sizeof(chunk));
        if (count < 0) {
            if (errno == EINTR) continue;
            overflow = 1;
            break;
        }
        if (count == 0) break;
        size_t available = (size_t)(capacity - 1) - used;
        size_t copy = (size_t)count < available ? (size_t)count : available;
        if (copy > 0) memcpy(output + used, chunk, copy);
        used += copy;
        if (copy != (size_t)count) overflow = 1;
    }
    close(pipefd[0]);
    int child_status = 0;
    while (waitpid(child, &child_status, 0) < 0) {
        if (errno == EINTR) continue;
        overflow = 1;
        break;
    }
    free(binary);
    if (overflow || !WIFEXITED(child_status) || WEXITSTATUS(child_status) != 0) return -1;
    size_t start = 0;
    while (start < used && (output[start] == ' ' || output[start] == '\t' || output[start] == '\n' || output[start] == '\r' || output[start] == '\f' || output[start] == '\v')) start += 1;
    while (used > start && (output[used - 1] == ' ' || output[used - 1] == '\t' || output[used - 1] == '\n' || output[used - 1] == '\r' || output[used - 1] == '\f' || output[used - 1] == '\v')) used -= 1;
    if (used == start) return -1;
    if (start > 0) memmove(output, output + start, used - start);
    return (int64_t)(used - start);
}
