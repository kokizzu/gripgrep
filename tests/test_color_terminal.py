#!/usr/bin/env python3
"""Compare ripgrep and grip/gg color mode behavior on a real pseudo-terminal."""

import errno
import os
import pty
import select
import subprocess
import sys
import time
import tty


def run_on_pty(binary, args, env):
    master, slave = pty.openpty()
    tty.setraw(slave)
    process = subprocess.Popen([binary, *args], stdout=slave, stderr=subprocess.PIPE, env=env)
    os.close(slave)
    output = bytearray()
    deadline = time.monotonic() + 10
    try:
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                process.kill()
                raise TimeoutError(f"{binary} did not finish within 10 seconds")
            ready, _, _ = select.select([master], [], [], min(remaining, 0.25))
            if ready:
                try:
                    chunk = os.read(master, 4096)
                except OSError as error:
                    if error.errno == errno.EIO:
                        break
                    raise
                if not chunk:
                    break
                output.extend(chunk)
            elif process.poll() is not None:
                break
        status = process.wait(timeout=max(0.1, deadline - time.monotonic()))
        error = process.stderr.read()
        return status, bytes(output), error
    finally:
        os.close(master)
        if process.poll() is None:
            process.kill()
            process.wait()


def main():
    rg_binary, gg_binary, fixture, home = sys.argv[1:]
    cases = (
        ("auto on tty", "auto", {"TERM": "xterm"}, True),
        ("auto with NO_COLOR", "auto", {"TERM": "xterm", "NO_COLOR": "1"}, False),
        ("auto with TERM=dumb", "auto", {"TERM": "dumb"}, False),
        ("always overrides NO_COLOR", "always", {"TERM": "dumb", "NO_COLOR": "1"}, True),
        ("never on tty", "never", {"TERM": "xterm"}, False),
    )
    for label, mode, terminal_env, expect_color in cases:
        env = os.environ.copy()
        env.pop("NO_COLOR", None)
        env.update(terminal_env)
        env.update(
            HOME=home,
            XDG_CONFIG_HOME=os.path.join(home, "xdg"),
            GIT_CONFIG_GLOBAL=os.devnull,
            GIT_CONFIG_SYSTEM=os.devnull,
        )
        args = [
            "--no-heading",
            "--no-line-number",
            "--with-filename",
            "--color",
            mode,
            "Sherlock",
            fixture,
        ]
        rg_result = run_on_pty(rg_binary, args, env)
        gg_result = run_on_pty(gg_binary, args, env)
        if rg_result != gg_result:
            raise AssertionError(
                f"{label}: ripgrep and gg terminal output differ; "
                f"rg={rg_result!r}; gg={gg_result!r}"
            )
        if rg_result[0] != 0:
            raise AssertionError(f"{label}: expected exit 0, got {rg_result[0]}")
        has_color = b"\x1b[" in rg_result[1]
        if has_color != expect_color:
            raise AssertionError(f"{label}: expected color={expect_color}, got {has_color}")
    print("terminal color environment parity passed (5 PTY cases)")


if __name__ == "__main__":
    main()
