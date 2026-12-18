namespace process;

import std;
import ffi;

const ENDED = 0;
const NOT_STARTED = 1;
const STOPPED = 2;
const REFUSED = 3;
const RUNNING = 4;

const MAX_ARGS = 64;
const PIPE_CLOEXEC = 524288;
const NONBLOCK = 2048;
const F_GETFL = 3;
const F_SETFL = 4;
const E_INTR = 4;
const E_AGAIN = 11;
const E_CHILD = 10;
const E_PIPE = 32;
const SIGNAL_PIPE = 13;
const SIGNAL_KILL = 9;
const SIGNAL_BLOCK = 0;
const SIGNAL_SETMASK = 2;
const WAIT_NOHANG = 1;

extern "libc.so.6" {
    fn process_sysconf(name: i32) -> i32 = "sysconf";
    fn process_access(path: const u8[4096]&, mode: i32) -> i32 = "access";
    fn process_pipe2(fds: i32[2]&, flags: i32) -> i32 = "pipe2";
    fn process_fork() -> i32 = "fork";
    fn process_dup2(old_fd: i32, new_fd: i32) -> i32 = "dup2";
    fn process_close(fd: i32) -> i32 = "close";
    fn process_execv(path: const u8[4096]&, argv: const u8[:]) -> i32 = "execv";
    fn process_exit(code: i32) = "_exit";
    fn process_strndup(value: const u8[:]) -> u64 = "strndup";
    fn process_free(pointer: u64) = "free";
    fn process_fcntl(fd: i32, command: i32, argument: i32) -> i32 = "fcntl";
    fn process_read(fd: i32, buffer: u8[65536]&, size: u64) -> i32 = "read";
    fn process_write(fd: i32, bytes: const u8[:]) -> i32 = "write";
    fn process_waitpid(pid: i32, status: i32&, options: i32) -> i32 = "waitpid";
    fn process_kill(pid: i32, signal: i32) -> i32 = "kill";
    fn process_errno_pointer() -> u64 = "__errno_location";
    fn process_sigemptyset(set: u64[16]&) -> i32 = "sigemptyset";
    fn process_sigaddset(set: u64[16]&, signal: i32) -> i32 = "sigaddset";
    fn process_sigpending(set: u64[16]&) -> i32 = "sigpending";
    fn process_sigismember(set: const u64[16]&, signal: i32) -> i32 = "sigismember";
    fn process_sigwait(set: const u64[16]&, signal: i32&) -> i32 = "sigwait";
    fn process_pthread_sigmask(how: i32, set: const u64[16]&, old_set: u64[16]&) -> i32 = "pthread_sigmask";
}

struct Options {
    separate: bool = false,
}

struct Outcome {
    status: i32 = 0,
    code:   i32 = 0,
}

struct Child {
    pid:           i32     = -1,
    InputFd:       i32     = -1,
    OutputFd:      i32     = -1,
    ErrorFd:       i32     = -1,
    Status:        i32     = NOT_STARTED,
    Ended:         bool    = false,
    ExitCode:      i32     = 0,
    ReadFailed:    bool    = false,
    PendingOffset: i64     = 0,
    Pending:       u8[>..] = [],
}

fn options() -> Options {
    return Options {};
}

fn process_pointer_bytes() -> i64 {
    return if process_sysconf(106) == 32 { 4 } else { 8 };
}

fn process_errno() -> i64 {
    var pointer = process_errno_pointer();
    if process_sysconf(106) == 32 { pointer = pointer & 0xffffffff; }
    let bytes = ffi::bytes(pointer, 4);
    if bytes.len != 4 { return -1; }
    let byte0: i64 = bytes[0];
    let byte1: i64 = bytes[1];
    let byte2: i64 = bytes[2];
    let byte3: i64 = bytes[3];
    return byte0 + (byte1 << 8) + (byte2 << 16) + (byte3 << 24);
}

fn cut_at_nul(value: const u8[:]) -> i64 {
    for index in value.len {
        if value[index] == 0 { return index; }
    }
    return value.len;
}

fn copy_c_string(output: u8[4096]&, value: const u8[:]) -> bool {
    let length = cut_at_nul(value);
    if length <= 0 || length >= 4096 { return false; }
    for index in length { output[index] = value[index]; }
    output[length] = 0;
    return true;
}

fn executable_path(command: const u8[:], output: u8[4096]&) -> bool {
    let command_length = cut_at_nul(command);
    if command_length <= 0 || command_length >= 4096 { return false; }

    var has_slash = false;
    for index in command_length {
        if command[index] == '/' { has_slash = true; }
    }
    if has_slash {
        if !copy_c_string(output, command[..command_length]) { return false; }
        return process_access(output, 1) == 0;
    }

    var search_path: u8[>..] = [];
    if !env("PATH", search_path) { search_path = "/bin:/usr/bin"; }
    var start = 0;
    while start <= search_path.len {
        var end = start;
        while end < search_path.len && search_path[end] != ':' { end += 1; }
        var candidate: u8[>..] = [];
        if end == start { candidate.append("./"); }
        else { candidate.append(search_path[start..end]); }
        if candidate.len > 0 && candidate[candidate.len - 1] != '/' { candidate.push('/'); }
        candidate.append(command[..command_length]);
        if candidate.len < 4096 {
            var check_path: u8[4096] = [0; 4096];
            for index in candidate.len { check_path[index] = candidate[index]; }
            if process_access(check_path, 1) == 0 {
                for index in candidate.len { output[index] = candidate[index]; }
                output[candidate.len] = 0;
                return true;
            }
        }
        if end == search_path.len { break; }
        start = end + 1;
    }
    return false;
}

fn store_pointer_slot(output: u8[520]&, offset: i64, pointer: u64, width: i64) {
    for index in width {
        output[offset + index] = ((pointer >> (index * 8)) & 255) as u8;
    }
}

fn free_argument_pointers(pointers: u64[64]&, count: i64) {
    for index in count {
        if pointers[index] != 0 { process_free(pointers[index]); }
    }
}

fn store_dynamic_pointer_slot(output: u8[>..]&, offset: i64, pointer: u64, width: i64) {
    for index in width {
        output[offset + index] = ((pointer >> (index * 8)) & 255) as u8;
    }
}

// Replace the current process with path, preserving the supplied argv and all
// inherited standard streams. Returns false only when execv fails.
fn exec_replace(path: const u8[:], arguments: const u8[:][>..]&) -> bool {
    if arguments.len <= 0 || arguments.len > 4095 { return false; }
    var native_path: u8[4096] = [0; 4096];
    if !copy_c_string(native_path, path) { return false; }

    let pointer_width = process_pointer_bytes();
    var argv: u8[>..] = [];
    var offset = 0;
    while offset < (arguments.len + 1) * pointer_width {
        argv.push(0);
        offset += 1;
    }
    var pointers: u64[>..] = [];
    for index in arguments.len {
        let length = cut_at_nul(arguments[index]);
        let pointer = process_strndup(arguments[index][..length]);
        if pointer == 0 {
            for allocated in pointers { process_free(allocated); }
            return false;
        }
        pointers.push(pointer);
        store_dynamic_pointer_slot(argv, index * pointer_width, pointer, pointer_width);
    }

    process_execv(native_path, argv[..]);
    for pointer in pointers { process_free(pointer); }
    return false;
}

fn set_nonblocking(fd: i32) -> bool {
    let flags = process_fcntl(fd, F_GETFL, 0);
    if flags < 0 { return false; }
    return process_fcntl(fd, F_SETFL, flags | NONBLOCK) == 0;
}

fn close_pipe(fds: i32[2]&) {
    for index in 2 {
        if fds[index] >= 0 {
            process_close(fds[index]);
            fds[index] = -1;
        }
    }
}

fn cleanup_spawn_pipes(input_pipe: i32[2]&, output_pipe: i32[2]&, error_pipe: i32[2]&) {
    close_pipe(input_pipe);
    close_pipe(output_pipe);
    close_pipe(error_pipe);
}

fn options_refused(command: const u8[:], arguments: const u8[:][>..]&) -> bool {
    return cut_at_nul(command) == 0 || arguments.len + 1 > MAX_ARGS;
}

fn spawn(command: const u8[:], arguments: const u8[:][>..]&, opts: Options&) -> Child {
    var child = Child {};
    if options_refused(command, arguments) {
        child.Status = REFUSED;
        return child;
    }

    var path: u8[4096] = [0; 4096];
    if !executable_path(command, path) {
        child.Status = NOT_STARTED;
        return child;
    }

    let pointer_width = process_pointer_bytes();
    var argv:     u8[520] = [0; 520];
    var pointers: u64[64] = [0; 64];
    let command_length = cut_at_nul(command);
    pointers[0] = process_strndup(command[..command_length]);
    if pointers[0] == 0 {
        child.Status = NOT_STARTED;
        return child;
    }
    store_pointer_slot(argv, 0, pointers[0], pointer_width);
    var pointer_count = 1;
    var argv_offset = pointer_width;
    for argument in arguments {
        let argument_length = cut_at_nul(argument);
        pointers[pointer_count] = process_strndup(argument[..argument_length]);
        if pointers[pointer_count] == 0 {
            free_argument_pointers(pointers, pointer_count);
            child.Status = NOT_STARTED;
            return child;
        }
        store_pointer_slot(argv, argv_offset, pointers[pointer_count], pointer_width);
        argv_offset += pointer_width;
        pointer_count += 1;
    }

    var input_pipe:  i32[2] = [-1; 2];
    var output_pipe: i32[2] = [-1; 2];
    var error_pipe:  i32[2] = [-1; 2];
    if process_pipe2(input_pipe, PIPE_CLOEXEC) != 0
        || process_pipe2(output_pipe, PIPE_CLOEXEC) != 0
        || (opts.separate && process_pipe2(error_pipe, PIPE_CLOEXEC) != 0) {
        cleanup_spawn_pipes(input_pipe, output_pipe, error_pipe);
        free_argument_pointers(pointers, pointer_count);
        child.Status = NOT_STARTED;
        return child;
    }

    let pid = process_fork();
    if pid == 0 {
        if process_dup2(input_pipe[0], 0) < 0 { process_exit(127); }
        if process_dup2(output_pipe[1], 1) < 0 { process_exit(127); }
        let error_target = if opts.separate { error_pipe[1] } else { output_pipe[1] };
        if process_dup2(error_target, 2) < 0 { process_exit(127); }
        for index in 2 {
            if input_pipe[index] > 2 { process_close(input_pipe[index]); }
            if output_pipe[index] > 2 { process_close(output_pipe[index]); }
            if error_pipe[index] > 2 { process_close(error_pipe[index]); }
        }
        process_execv(path, argv[..]);
        process_exit(127);
    }

    free_argument_pointers(pointers, pointer_count);
    if pid < 0 {
        cleanup_spawn_pipes(input_pipe, output_pipe, error_pipe);
        child.Status = NOT_STARTED;
        return child;
    }

    process_close(input_pipe[0]);
    input_pipe[0] = -1;
    process_close(output_pipe[1]);
    output_pipe[1] = -1;
    if opts.separate {
        process_close(error_pipe[1]);
        error_pipe[1] = -1;
    }
    if !set_nonblocking(input_pipe[1]) || !set_nonblocking(output_pipe[0])
        || (opts.separate && !set_nonblocking(error_pipe[0])) {
        process_kill(pid, SIGNAL_KILL);
        var wait_status: i32 = 0;
        process_waitpid(pid, wait_status, 0);
        cleanup_spawn_pipes(input_pipe, output_pipe, error_pipe);
        child.Status = NOT_STARTED;
        return child;
    }

    child.pid = pid;
    child.InputFd = input_pipe[1];
    child.OutputFd = output_pipe[0];
    child.ErrorFd = if opts.separate { error_pipe[0] } else { -1 };
    child.Status = RUNNING;
    return child;
}

fn append_pending(pending: u8[>..]&, stream: u8, bytes: const u8[:]) {
    pending.push(stream);
    pending.push((bytes.len & 255) as u8);
    pending.push(((bytes.len >> 8) & 255) as u8);
    pending.push(((bytes.len >> 16) & 255) as u8);
    pending.push(((bytes.len >> 24) & 255) as u8);
    pending.append(bytes);
}

fn drain_pipe(fd: i32&, stream: u8, pending: u8[>..]&) -> i64 {
    if fd < 0 { return 0; }
    var buffer: u8[65536] = [0; 65536];
    var total:  i64       = 0;
    loop {
        let count = process_read(fd, buffer, 65536);
        if count > 0 {
            append_pending(pending, stream, buffer[..count]);
            total += count;
            continue;
        }
        if count == 0 {
            process_close(fd);
            fd = -1;
            return total;
        }
        let error = process_errno();
        if error == E_INTR { continue; }
        if error == E_AGAIN { return total; }
        return -1;
    }
}

fn drain_output(child: Child&) -> i64 {
    if child.ReadFailed { return -1; }
    let output_count = drain_pipe(child.OutputFd, 0, child.Pending);
    if output_count < 0 {
        child.ReadFailed = true;
        return -1;
    }
    let error_count = drain_pipe(child.ErrorFd, 1, child.Pending);
    if error_count < 0 {
        child.ReadFailed = true;
        return -1;
    }
    return output_count + error_count;
}

fn update_exit(child: Child&) -> bool {
    if child.pid < 0 || child.Ended { return false; }
    var wait_status: i32 = 0;
    let result = process_waitpid(child.pid, wait_status, WAIT_NOHANG);
    if result == 0 { return true; }
    if result == child.pid {
        if (wait_status & 127) == 0 { child.ExitCode = (wait_status >> 8) & 255; }
        else { child.ExitCode = 1; }
        child.Ended = true;
        child.Status = ENDED;
        return false;
    }
    if result < 0 {
        let error = process_errno();
        if error == E_INTR { return true; }
        if error == E_CHILD {
            child.Ended = true;
            child.Status = ENDED;
            child.ExitCode = 1;
        }
    }
    return !child.Ended;
}

fn alive(child: Child&) -> bool {
    if child.pid < 0 || child.Ended { return false; }
    drain_output(child);
    let running = update_exit(child);
    if !running { drain_output(child); }
    return running;
}

fn read(child: Child&, output: u8[>..]&, errors: u8[>..]&) -> i32 {
    if drain_output(child) < 0 { return -1; }
    var cursor = child.PendingOffset;
    var count: i64 = 0;
    while cursor + 5 <= child.Pending.len {
        let stream = child.Pending[cursor];
        let byte0: i64 = child.Pending[cursor + 1];
        let byte1: i64 = child.Pending[cursor + 2];
        let byte2: i64 = child.Pending[cursor + 3];
        let byte3: i64 = child.Pending[cursor + 4];
        let length = byte0 + (byte1 << 8) + (byte2 << 16) + (byte3 << 24);
        let start = cursor + 5;
        let end = start + length;
        if end > child.Pending.len { break; }
        if stream == 0 { output.append(child.Pending[start..end]); }
        else { errors.append(child.Pending[start..end]); }
        count += length;
        cursor = end;
    }
    child.PendingOffset = cursor;
    if child.PendingOffset == child.Pending.len {
        child.Pending = [];
        child.PendingOffset = 0;
    }
    if count > 2147483647 { return 2147483647; }
    return count as i32;
}

fn process_safe_write(fd: i32, bytes: const u8[:], saved_error: i64&) -> i32 {
    var signal_set: u64[16] = [0; 16];
    var old_set:    u64[16] = [0; 16];
    if process_sigemptyset(signal_set) != 0 || process_sigaddset(signal_set, SIGNAL_PIPE) != 0 {
        saved_error = 5;
        return -1;
    }
    if process_pthread_sigmask(SIGNAL_BLOCK, signal_set, old_set) != 0 {
        saved_error = 5;
        return -1;
    }

    var pending_before: u64[16] = [0; 16];
    let had_pending = process_sigpending(pending_before) == 0
        && process_sigismember(pending_before, SIGNAL_PIPE) == 1;
    let written = process_write(fd, bytes);
    saved_error = if written < 0 { process_errno() } else { 0 };
    if written < 0 && saved_error == E_PIPE && !had_pending {
        var pending_after: u64[16] = [0; 16];
        if process_sigpending(pending_after) == 0
            && process_sigismember(pending_after, SIGNAL_PIPE) == 1 {
            var received_signal: i32 = 0;
            process_sigwait(signal_set, received_signal);
        }
    }
    var ignored_old_set: u64[16] = [0; 16];
    process_pthread_sigmask(SIGNAL_SETMASK, old_set, ignored_old_set);
    return written;
}

fn write(child: Child&, bytes: const u8[:]) -> i32 {
    if child.InputFd < 0 || child.pid < 0 { return -1; }
    var written_total: i64 = 0;
    while written_total < bytes.len {
        if !alive(child) { return if written_total > 0 { written_total as i32 } else { -1 }; }
        let remaining = bytes.len - written_total;
        let count = min(65536, remaining);
        var saved_error: i64 = 0;
        let written = process_safe_write(child.InputFd, bytes[written_total..written_total + count], saved_error);
        if written > 0 {
            written_total += written;
            continue;
        }
        if written < 0 && (saved_error == E_AGAIN || saved_error == E_INTR) {
            drain_output(child);
            sleep(0.001);
            continue;
        }
        if written == 0 {
            drain_output(child);
            sleep(0.001);
            continue;
        }
        return if written_total > 0 { written_total as i32 } else { -1 };
    }
    return written_total as i32;
}

fn close_input(child: Child&) -> i32 {
    if child.InputFd >= 0 {
        process_close(child.InputFd);
        child.InputFd = -1;
    }
    return 0;
}

fn wait(child: Child&, timeout_ms: i32) -> Outcome {
    var outcome = Outcome {};
    if child.pid < 0 {
        outcome.status = child.Status;
        outcome.code = child.ExitCode;
        return outcome;
    }
    let deadline = if timeout_ms > 0 { clock_ns() + timeout_ms * 1000000 } else { 0 };
    while alive(child) {
        if timeout_ms > 0 && clock_ns() >= deadline {
            process_kill(child.pid, SIGNAL_KILL);
            var wait_status: i32 = 0;
            loop {
                let result = process_waitpid(child.pid, wait_status, 0);
                if result == child.pid { break; }
                if result < 0 && process_errno() != E_INTR { break; }
            }
            child.Ended = true;
            child.Status = STOPPED;
            child.ExitCode = 1;
            drain_output(child);
            outcome.status = STOPPED;
            outcome.code = 1;
            return outcome;
        }
        sleep(0.001);
    }
    outcome.status = child.Status;
    outcome.code = child.ExitCode;
    return outcome;
}

fn kill(child: Child&) -> i32 {
    if child.pid < 0 || child.Ended { return child.Status; }
    if process_kill(child.pid, SIGNAL_KILL) == 0 { return STOPPED; }
    return child.Status;
}

fn free(child: Child&) -> i32 {
    if child.pid >= 0 && !child.Ended {
        process_kill(child.pid, SIGNAL_KILL);
        var wait_status: i32 = 0;
        loop {
            let result = process_waitpid(child.pid, wait_status, 0);
            if result == child.pid { break; }
            if result < 0 && process_errno() != E_INTR { break; }
        }
        child.Ended = true;
        child.Status = STOPPED;
        child.ExitCode = 1;
    }
    drain_output(child);
    if child.InputFd >= 0 { process_close(child.InputFd); child.InputFd = -1; }
    if child.OutputFd >= 0 { process_close(child.OutputFd); child.OutputFd = -1; }
    if child.ErrorFd >= 0 { process_close(child.ErrorFd); child.ErrorFd = -1; }
    child.Pending = [];
    child.PendingOffset = 0;
    child.pid = -1;
    return child.Status;
}
