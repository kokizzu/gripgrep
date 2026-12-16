#define _GNU_SOURCE
#include "goose.h"

#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct {
    const uint8_t *data;
    int64_t len;
} gripgrep_bytes;

typedef struct {
    pid_t pid;
    int stdout_fd;
    int waited;
    int reached_eof;
    int exit_code;
} gripgrep_decompress_reader;

enum {
    GG_DECOMPRESS_NONE = 0,
    GG_DECOMPRESS_GZIP,
    GG_DECOMPRESS_BZIP2,
    GG_DECOMPRESS_XZ,
    GG_DECOMPRESS_LZ4,
    GG_DECOMPRESS_LZMA,
    GG_DECOMPRESS_BROTLI,
    GG_DECOMPRESS_ZSTD,
    GG_DECOMPRESS_UNCOMPRESS,
};

extern char **environ;

static int gripgrep_has_suffix(gripgrep_bytes path, const char *suffix) {
    size_t length = strlen(suffix);
    return path.len >= 0 && (uint64_t)path.len >= length
        && memcmp(path.data + path.len - (int64_t)length, suffix, length) == 0;
}

static int gripgrep_extension_codec(gripgrep_bytes path) {
    if (gripgrep_has_suffix(path, ".gz") || gripgrep_has_suffix(path, ".tgz")) return GG_DECOMPRESS_GZIP;
    if (gripgrep_has_suffix(path, ".bz2") || gripgrep_has_suffix(path, ".tbz2")) return GG_DECOMPRESS_BZIP2;
    if (gripgrep_has_suffix(path, ".xz") || gripgrep_has_suffix(path, ".txz")) return GG_DECOMPRESS_XZ;
    if (gripgrep_has_suffix(path, ".lz4")) return GG_DECOMPRESS_LZ4;
    if (gripgrep_has_suffix(path, ".lzma")) return GG_DECOMPRESS_LZMA;
    if (gripgrep_has_suffix(path, ".br")) return GG_DECOMPRESS_BROTLI;
    if (gripgrep_has_suffix(path, ".zst") || gripgrep_has_suffix(path, ".zstd")) return GG_DECOMPRESS_ZSTD;
    if (gripgrep_has_suffix(path, ".Z")) return GG_DECOMPRESS_UNCOMPRESS;
    return GG_DECOMPRESS_NONE;
}

static int gripgrep_magic_codec(const char *path) {
    uint8_t header[8];
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return GG_DECOMPRESS_NONE;
    ssize_t count;
    do {
        count = read(fd, header, sizeof(header));
    } while (count < 0 && errno == EINTR);
    close(fd);
    if (count >= 2 && header[0] == 0x1F && header[1] == 0x8B) return GG_DECOMPRESS_GZIP;
    if (count >= 3 && memcmp(header, "BZh", 3) == 0) return GG_DECOMPRESS_BZIP2;
    if (count >= 6 && memcmp(header, "\xFD" "7zXZ\0", 6) == 0) return GG_DECOMPRESS_XZ;
    if (count >= 4 && memcmp(header, "\x04\x22\x4D\x18", 4) == 0) return GG_DECOMPRESS_LZ4;
    if (count >= 4 && memcmp(header, "\x28\xB5\x2F\xFD", 4) == 0) return GG_DECOMPRESS_ZSTD;
    if (count >= 2 && header[0] == 0x1F && header[1] == 0x9D) return GG_DECOMPRESS_UNCOMPRESS;
    return GG_DECOMPRESS_NONE;
}

static char *gripgrep_copy_path(gripgrep_bytes path) {
    if (path.len < 0 || (uint64_t)path.len > SIZE_MAX - 1) return NULL;
    char *result = malloc((size_t)path.len + 1);
    if (!result) return NULL;
    if (path.len > 0) memcpy(result, path.data, (size_t)path.len);
    result[path.len] = '\0';
    return result;
}

static int gripgrep_spawn_decompressor(int codec, const char *path, pid_t *pid, int *stdout_fd) {
    int pipefd[2];
    if (pipe(pipefd) != 0) return -1;
    if (fcntl(pipefd[0], F_SETFD, FD_CLOEXEC) != 0 || fcntl(pipefd[1], F_SETFD, FD_CLOEXEC) != 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }

    char *argv[8];
    size_t argc = 0;
    const char *program = NULL;
    switch (codec) {
        case GG_DECOMPRESS_GZIP:
            program = "gzip";
            argv[argc++] = (char *)program;
            argv[argc++] = "-d";
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        case GG_DECOMPRESS_BZIP2:
            program = "bzip2";
            argv[argc++] = (char *)program;
            argv[argc++] = "-d";
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        case GG_DECOMPRESS_XZ:
            program = "xz";
            argv[argc++] = (char *)program;
            argv[argc++] = "-d";
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        case GG_DECOMPRESS_LZ4:
            program = "lz4";
            argv[argc++] = (char *)program;
            argv[argc++] = "-d";
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        case GG_DECOMPRESS_LZMA:
            program = "xz";
            argv[argc++] = (char *)program;
            argv[argc++] = "--format=lzma";
            argv[argc++] = "-d";
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        case GG_DECOMPRESS_BROTLI:
            program = "brotli";
            argv[argc++] = (char *)program;
            argv[argc++] = "-d";
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        case GG_DECOMPRESS_ZSTD:
            program = "zstd";
            argv[argc++] = (char *)program;
            argv[argc++] = "-q";
            argv[argc++] = "-d";
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        case GG_DECOMPRESS_UNCOMPRESS:
            program = "uncompress";
            argv[argc++] = (char *)program;
            argv[argc++] = "-c";
            argv[argc++] = "--";
            break;
        default:
            close(pipefd[0]);
            close(pipefd[1]);
            return -1;
    }
    argv[argc++] = (char *)path;
    argv[argc] = NULL;

    posix_spawn_file_actions_t actions;
    int error = posix_spawn_file_actions_init(&actions);
    if (error != 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        errno = error;
        return -1;
    }
    error = posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDOUT_FILENO);
    if (error == 0) error = posix_spawn_file_actions_addclose(&actions, pipefd[0]);
    if (error == 0) error = posix_spawn_file_actions_addclose(&actions, pipefd[1]);
    if (error == 0) error = posix_spawnp(pid, program, &actions, NULL, argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    close(pipefd[1]);
    if (error != 0) {
        close(pipefd[0]);
        errno = error;
        return -1;
    }
    *stdout_fd = pipefd[0];
    return 0;
}

static int gripgrep_spawn_preprocessor(const char *program, const char *path, pid_t *pid, int *stdout_fd) {
    int input_fd = open(path, O_RDONLY | O_CLOEXEC);
    if (input_fd < 0) return -1;
    int pipefd[2];
    if (pipe(pipefd) != 0) {
        close(input_fd);
        return -1;
    }
    if (fcntl(pipefd[0], F_SETFD, FD_CLOEXEC) != 0 || fcntl(pipefd[1], F_SETFD, FD_CLOEXEC) != 0) {
        close(input_fd);
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }

    char *argv[] = {(char *)program, (char *)path, NULL};
    posix_spawn_file_actions_t actions;
    int error = posix_spawn_file_actions_init(&actions);
    if (error != 0) {
        close(input_fd);
        close(pipefd[0]);
        close(pipefd[1]);
        errno = error;
        return -1;
    }
    error = posix_spawn_file_actions_adddup2(&actions, input_fd, STDIN_FILENO);
    if (error == 0) error = posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDOUT_FILENO);
    if (error == 0 && input_fd != STDIN_FILENO) error = posix_spawn_file_actions_addclose(&actions, input_fd);
    if (error == 0) error = posix_spawn_file_actions_addclose(&actions, pipefd[0]);
    if (error == 0) error = posix_spawn_file_actions_addclose(&actions, pipefd[1]);
    if (error == 0) error = posix_spawnp(pid, program, &actions, NULL, argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    close(input_fd);
    close(pipefd[1]);
    if (error != 0) {
        close(pipefd[0]);
        errno = error;
        return -1;
    }
    *stdout_fd = pipefd[0];
    return 0;
}

static int gripgrep_wait_child(gripgrep_decompress_reader *reader) {
    if (reader->waited) return reader->exit_code;
    int status = 0;
    pid_t result;
    do {
        result = waitpid(reader->pid, &status, 0);
    } while (result < 0 && errno == EINTR);
    reader->waited = 1;
    if (result < 0) reader->exit_code = 2;
    else if (WIFEXITED(status)) reader->exit_code = WEXITSTATUS(status);
    else if (WIFSIGNALED(status)) reader->exit_code = 128 + WTERMSIG(status);
    else reader->exit_code = 2;
    return reader->exit_code;
}

int64_t gripgrep_decompress_open(gripgrep_bytes path) {
    if (!path.data || path.len <= 0 || (path.len == 1 && path.data[0] == '-')) return 0;
    char *c_path = gripgrep_copy_path(path);
    if (!c_path) return 0;
    int codec = gripgrep_extension_codec(path);
    if (codec == GG_DECOMPRESS_NONE) codec = gripgrep_magic_codec(c_path);
    if (codec == GG_DECOMPRESS_NONE) {
        free(c_path);
        return 0;
    }

    gripgrep_decompress_reader *reader = calloc(1, sizeof(*reader));
    if (!reader) {
        free(c_path);
        return 0;
    }
    reader->stdout_fd = -1;
    if (gripgrep_spawn_decompressor(codec, c_path, &reader->pid, &reader->stdout_fd) != 0) {
        free(reader);
        free(c_path);
        return 0;
    }
    free(c_path);
    return (int64_t)(intptr_t)reader;
}

int64_t gripgrep_preprocess_open(gripgrep_bytes command, gripgrep_bytes path) {
    if (!command.data || command.len <= 0 || !path.data || path.len <= 0
        || (path.len == 1 && path.data[0] == '-')) return -1;
    char *c_command = gripgrep_copy_path(command);
    char *c_path = gripgrep_copy_path(path);
    if (!c_command || !c_path) {
        free(c_command);
        free(c_path);
        return -1;
    }
    gripgrep_decompress_reader *reader = calloc(1, sizeof(*reader));
    if (!reader) {
        free(c_command);
        free(c_path);
        return -1;
    }
    reader->stdout_fd = -1;
    if (gripgrep_spawn_preprocessor(c_command, c_path, &reader->pid, &reader->stdout_fd) != 0) {
        free(reader);
        free(c_command);
        free(c_path);
        return -1;
    }
    free(c_command);
    free(c_path);
    return (int64_t)(intptr_t)reader;
}

int64_t gripgrep_decompress_read(int64_t handle, int64_t limit, gs_rref output) {
    gripgrep_decompress_reader *reader = (gripgrep_decompress_reader *)(intptr_t)handle;
    if (!reader || reader->stdout_fd < 0 || limit <= 0) return 0;
    uint8_t buffer[65536];
    int64_t total = 0;
    while (total < limit) {
        size_t request = (size_t)(limit - total);
        if (request > sizeof(buffer)) request = sizeof(buffer);
        ssize_t count = read(reader->stdout_fd, buffer, request);
        if (count > 0) {
            gs_bld_append(output, buffer, (size_t)count);
            total += count;
            continue;
        }
        if (count == 0) {
            reader->reached_eof = 1;
            close(reader->stdout_fd);
            reader->stdout_fd = -1;
            gripgrep_wait_child(reader);
            return total;
        }
        if (errno == EINTR) continue;
        return -1;
    }
    return total;
}

int32_t gripgrep_decompress_close(int64_t handle) {
    gripgrep_decompress_reader *reader = (gripgrep_decompress_reader *)(intptr_t)handle;
    if (!reader) return 0;
    if (reader->stdout_fd >= 0) {
        close(reader->stdout_fd);
        reader->stdout_fd = -1;
    }
    int exit_code = gripgrep_wait_child(reader);
    int result = reader->reached_eof ? exit_code : 0;
    free(reader);
    return result;
}
