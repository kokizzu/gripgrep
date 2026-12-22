#!/usr/bin/env bash
set -euo pipefail

scratch="${1:-}"
if [[ $# -ne 1 || ! "$scratch" =~ ^/tmp/codex-gripgrep-[A-Za-z0-9._-]+$ ]]; then
    printf 'Refusing unexpected task scratch path: %s\n' "$scratch" >&2
    printf '%s\n' 'Usage: clean-reviewed-task-scratch /tmp/codex-gripgrep-<task>' >&2
    exit 2
fi

if [[ -L "$scratch" ]]; then
    printf 'Refusing symlink task scratch path: %s\n' "$scratch" >&2
    exit 2
fi
if [[ ! -e "$scratch" ]]; then
    printf 'Task scratch path is already absent: %s\n' "$scratch"
    exit 0
fi
if [[ ! -d "$scratch" ]]; then
    printf 'Refusing non-directory task scratch path: %s\n' "$scratch" >&2
    exit 2
fi
if [[ ! -r "$scratch" || ! -x "$scratch" ]]; then
    printf 'Refusing unreadable task scratch directory: %s\n' "$scratch" >&2
    exit 2
fi

owner_uid=$(stat -c '%u' -- "$scratch")
if [[ "$owner_uid" != "$EUID" ]]; then
    printf 'Refusing task scratch owned by uid %s (current uid %s): %s\n' \
        "$owner_uid" "$EUID" "$scratch" >&2
    exit 2
fi

shopt -s dotglob nullglob
contents=("$scratch"/*)
if [[ ${#contents[@]} -gt 0 ]]; then
    printf 'Refusing to remove non-empty task scratch directory:\n' >&2
    printf '  %s\n' "${contents[@]}" >&2
    exit 2
fi

printf 'Removing reviewed empty task scratch directory: %s\n' "$scratch"
rmdir -- "$scratch"
