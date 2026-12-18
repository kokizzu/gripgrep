#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GG_BINARY=${1:-${GRIPGREP_TEST_BINARY:-$ROOT/build/gg}}
[[ -x "$GG_BINARY" ]] || {
    printf 'test binary is not executable: %s\n' "$GG_BINARY" >&2
    exit 2
}

TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-dirent-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

run_isolated_rg() {
    RIPGREP_THREADS=1 HOME="$TASK_TMP/home" XDG_CONFIG_HOME="$TASK_TMP/xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null rg "$@"
}

run_isolated_gg() {
    RIPGREP_THREADS=1 HOME="$TASK_TMP/home" XDG_CONFIG_HOME="$TASK_TMP/xdg" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null "$GG_BINARY" "$@"
}

dirent_tree="$TASK_TMP/dirent-byte-order"
mkdir -p "$dirent_tree/nested"
dirent_names=(omega alpha 'under_score' $'line\nbreak' $'tab\tname' 'backslash\\name' $'\xffbyte')
for name in "${dirent_names[@]}"; do
    : > "$dirent_tree/$name"
done
: > "$dirent_tree/nested/child"

run_isolated_rg --sort path --null --files "$dirent_tree" > "$TASK_TMP/rg"
run_isolated_gg --sort path --null --files "$dirent_tree" > "$TASK_TMP/gg"
if ! cmp -s "$TASK_TMP/rg" "$TASK_TMP/gg"; then
    printf '%s\n' 'rg directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/rg"
    printf '%s\n' 'gg directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/gg"
    exit 1
fi
