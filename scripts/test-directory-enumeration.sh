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
mkdir -p "$dirent_tree/nested" "$dirent_tree/target-dir"
dirent_names=(omega alpha 'under_score' $'line\nbreak' $'tab\tname' 'backslash\\name' $'\xffbyte')
for name in "${dirent_names[@]}"; do
    : > "$dirent_tree/$name"
done
for name in 'prefix-123456789' 'prefix-123456789-a' 'prefix-123456789-a-long' 'prefix-123456789-b'; do
    : > "$dirent_tree/$name"
done
for index in {1..512}; do
    printf -v name 'generated-%04d' "$index"
    if (( index % 3 == 0 )); then name="$name-longer"; fi
    : > "$dirent_tree/$name"
done
: > "$dirent_tree/nested/child"
: > "$dirent_tree/target-file"
: > "$dirent_tree/target-dir/child.txt"
ln -s target-file "$dirent_tree/file-link"
ln -s target-dir "$dirent_tree/directory-link"
ln -s missing-target "$dirent_tree/dangling-link"

run_isolated_rg --sort path --null --files "$dirent_tree" > "$TASK_TMP/rg"
run_isolated_gg --sort path --null --files "$dirent_tree" > "$TASK_TMP/gg"
if ! cmp -s "$TASK_TMP/rg" "$TASK_TMP/gg"; then
    printf '%s\n' 'rg directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/rg"
    printf '%s\n' 'gg directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/gg"
    exit 1
fi

run_isolated_gg --null --files "$dirent_tree" > "$TASK_TMP/gg-default-order"
if ! LC_ALL=C sort -z -c "$TASK_TMP/gg-default-order"; then
    printf '%s\n' 'gg default directory listing was not sorted by raw path bytes' >&2
    exit 1
fi

small_dir="$TASK_TMP/dirent-small"
mkdir -p "$small_dir"
for name in 'small-prefix-123456789' 'small-prefix-123456789-a' 'small-prefix-123456789-a-long' 'small-prefix-123456789-b'; do
    : > "$small_dir/$name"
done
run_isolated_gg --null --files "$small_dir" > "$TASK_TMP/gg-small-default-order"
if ! LC_ALL=C sort -z -c "$TASK_TMP/gg-small-default-order"; then
    printf '%s\n' 'gg small-directory listing was not sorted by raw path bytes' >&2
    exit 1
fi

run_isolated_rg --sortr path --null --files "$dirent_tree" > "$TASK_TMP/rg-reverse"
run_isolated_gg --sortr path --null --files "$dirent_tree" > "$TASK_TMP/gg-reverse"
if ! cmp -s "$TASK_TMP/rg-reverse" "$TASK_TMP/gg-reverse"; then
    printf '%s\n' 'rg reverse-sorted directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/rg-reverse"
    printf '%s\n' 'gg reverse-sorted directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/gg-reverse"
    exit 1
fi

rg_follow_status=0
run_isolated_rg --follow --sort path --null --files "$dirent_tree" \
    > "$TASK_TMP/rg-follow" 2> "$TASK_TMP/rg-follow.err" || rg_follow_status=$?
gg_follow_status=0
run_isolated_gg --follow --sort path --null --files "$dirent_tree" \
    > "$TASK_TMP/gg-follow" 2> "$TASK_TMP/gg-follow.err" || gg_follow_status=$?
if [[ "$rg_follow_status" -ne 2 || "$gg_follow_status" -ne "$rg_follow_status" ]]; then
    printf 'followed symlink exit statuses differed (rg=%s, gg=%s; expected both 2)\n' \
        "$rg_follow_status" "$gg_follow_status" >&2
    cat "$TASK_TMP/rg-follow.err" "$TASK_TMP/gg-follow.err" >&2
    exit 1
fi
if ! cmp -s "$TASK_TMP/rg-follow" "$TASK_TMP/gg-follow"; then
    printf '%s\n' 'rg followed directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/rg-follow"
    printf '%s\n' 'gg followed directory entries:' >&2
    while IFS= read -r -d '' entry; do printf '  %q\n' "$entry" >&2; done < "$TASK_TMP/gg-follow"
    exit 1
fi

search_tree="$TASK_TMP/search-discovered-types"
mkdir -p "$search_tree/nested/deeper" "$search_tree/empty"
printf 'root needle\nroot skip\n' > "$search_tree/root.txt"
printf 'nested needle\n' > "$search_tree/nested/child.txt"
printf 'deep needle\n' > "$search_tree/nested/deeper/leaf.txt"
search_args=(--threads 1 --sort path --no-heading --line-number -F -- needle)
run_isolated_rg "${search_args[@]}" "$search_tree" > "$TASK_TMP/rg-search"
run_isolated_gg "${search_args[@]}" "$search_tree" > "$TASK_TMP/gg-search"
diff -u "$TASK_TMP/rg-search" "$TASK_TMP/gg-search"

onefs_args=(--threads 1 --sort path --one-file-system --no-heading --line-number -F -- needle)
run_isolated_rg "${onefs_args[@]}" "$search_tree" > "$TASK_TMP/rg-onefs"
run_isolated_gg "${onefs_args[@]}" "$search_tree" > "$TASK_TMP/gg-onefs"
diff -u "$TASK_TMP/rg-onefs" "$TASK_TMP/gg-onefs"

run_isolated_rg "${search_args[@]}" "$search_tree/root.txt" > "$TASK_TMP/rg-explicit"
run_isolated_gg "${search_args[@]}" "$search_tree/root.txt" > "$TASK_TMP/gg-explicit"
diff -u "$TASK_TMP/rg-explicit" "$TASK_TMP/gg-explicit"
