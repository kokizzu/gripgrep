#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BINARY=${1:-"$ROOT/build/gg"}
EXPECTED_PCRE2_WORKERS=4
if [[ ${GRIPGREP_TEST_BITS:-} == 32 ]]; then
    # The 32-bit build intentionally keeps search single-threaded.
    EXPECTED_PCRE2_WORKERS=1
fi
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-pcre2-helper.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

expect_helper_dispatch() {
    local label="$1"
    shift
    local status=0
    if "$TASK_TMP/fake/gg" "$@" < /dev/null > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 37 ]] || fail "$label: expected helper exit 37, got $status"
    printf 'HELPER_ARGS\n' > "$TASK_TMP/expected"
    for argument in "$@"; do printf '<%s>\n' "$argument" >> "$TASK_TMP/expected"; done
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
    [[ ! -s "$TASK_TMP/error" ]] || fail "$label: helper wrote unexpected stderr"
}

[[ -x "$BINARY" ]] || fail "candidate binary is not executable: $BINARY"

# Exercise the launcher and real helper with the exact bundled-context case.
printf 'first\nneedle\nthird\n' > "$TASK_TMP/context"
for engine in rg grep "$BINARY"; do
    for flags in -PC1 '-P -C1' '-PC 1' -PA1 -PB1 -PC0 -nPC1; do
        case "$flags" in
            -nPC1) printf '1-first\n2:needle\n3-third\n' ;;
            -PA1) printf 'needle\nthird\n' ;;
            -PB1) printf 'first\nneedle\n' ;;
            -PC0) printf 'needle\n' ;;
            *) cat "$TASK_TMP/context" ;;
        esac > "$TASK_TMP/expected"
        read -r -a args <<< "$flags"
        status=0
        "$engine" "${args[@]}" 'needle|target-[0-9][0-9]' - < "$TASK_TMP/context" \
            > "$TASK_TMP/actual" 2> "$TASK_TMP/error" || status=$?
        [[ $status -eq 0 ]] || fail "$engine $flags: expected exit 0, got $status"
        diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
        [[ ! -s "$TASK_TMP/error" ]] || fail "$engine $flags: unexpected stderr"
    done
    status=0
    "$engine" -PC1 'needle|target-[0-9][0-9]' - < /dev/null \
        > "$TASK_TMP/actual" 2> "$TASK_TMP/error" || status=$?
    [[ $status -eq 1 && ! -s "$TASK_TMP/actual" && ! -s "$TASK_TMP/error" ]] \
        || fail "$engine -PC1: expected silent exit 1 on empty input"
    status=0
    "$engine" -PCbad needle - < "$TASK_TMP/context" \
        > "$TASK_TMP/actual" 2> "$TASK_TMP/error" || status=$?
    [[ $status -eq 2 && ! -s "$TASK_TMP/actual" && -s "$TASK_TMP/error" ]] \
        || fail "$engine -PCbad: expected a context count error"
done
printf '%s\n' 'Bundled PCRE2 context passed: gg, rg and grep agree on 19 bytes and exit 0 for -PC1.'

mkdir -p "$TASK_TMP/fake" "$TASK_TMP/real" "$TASK_TMP/unavailable" "$TASK_TMP/unversioned"
cp -- "$BINARY" "$TASK_TMP/fake/gg"
cat > "$TASK_TMP/fake/gg-pcre2" <<'EOF'
#!/bin/sh
printf 'HELPER_ARGS\n'
for argument do printf '<%s>\n' "$argument"; done
cat
exit 37
EOF
chmod +x "$TASK_TMP/fake/gg-pcre2"

printf 'needle with spaces\nfoo bar\n' > "$TASK_TMP/input with spaces.txt"

# A fake colocated helper makes forwarding and process replacement observable.
# Keep this pattern outside the Goose literal route so helper forwarding remains
# observable as a distinct behavior.
expect_helper_dispatch explicit -P '(?i)needle with spaces' "$TASK_TMP/input with spaces.txt"
expect_helper_dispatch version --version
expect_helper_dispatch pcre2-version --pcre2-version
expect_helper_dispatch auto-hybrid --auto-hybrid-regex '(?<=foo )bar' "$TASK_TMP/input with spaces.txt"

printf '%s\n' '--pcre2' > "$TASK_TMP/config"
RIPGREP_CONFIG_PATH="$TASK_TMP/config" \
    expect_helper_dispatch config '(?i)needle with spaces' "$TASK_TMP/input with spaces.txt"

set +e
printf 'stdin marker\n' | "$TASK_TMP/fake/gg" -P needle - > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 37 ]] || fail "stdin dispatch: expected helper exit 37, got $status"
printf 'HELPER_ARGS\n<-P>\n<needle>\n<->\nstdin marker\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/error" ]] || fail "stdin dispatch: helper wrote unexpected stderr"

# Pattern files read from stdin must reach the helper intact. The base process
# must dispatch before option parsing consumes this stream.
set +e
printf 'needle with spaces\n' | "$TASK_TMP/fake/gg" -nP -f- "$TASK_TMP/input with spaces.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
status=$?
set -e
[[ "$status" -eq 37 ]] || fail "stdin pattern dispatch: expected helper exit 37, got $status"
printf 'HELPER_ARGS\n<-nP>\n<-f->\n<%s>\nneedle with spaces\n' \
    "$TASK_TMP/input with spaces.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/error" ]] || fail "stdin pattern dispatch: helper wrote unexpected stderr"

if "$TASK_TMP/fake/gg" -e-P "$TASK_TMP/input with spaces.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 1 ]] || fail "pattern value -P must not trigger helper dispatch, got exit $status"
[[ ! -s "$TASK_TMP/actual" && ! -s "$TASK_TMP/error" ]] \
    || fail "pattern value -P unexpectedly invoked helper or wrote output"

# Later options that reset PCRE2 stay in the base executable.
if "$TASK_TMP/fake/gg" -P --no-pcre2 needle "$TASK_TMP/input with spaces.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 0 ]] || fail "final --no-pcre2 should stay in the base executable, got $status"
printf 'needle with spaces\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/error" ]] || fail "final --no-pcre2 wrote unexpected stderr"

# An invalid library in each supported lookup name must leave ordinary search
# available and retain the explicit-PCRE2 diagnostic without invoking helper.
: > "$TASK_TMP/unavailable/libpcre2-8.so.0"
: > "$TASK_TMP/unavailable/libpcre2-8.so"
LD_LIBRARY_PATH="$TASK_TMP/unavailable" \
    "$TASK_TMP/fake/gg" needle "$TASK_TMP/input with spaces.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/error"
printf 'needle with spaces\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/error" ]] || fail "default search wrote unexpected stderr without PCRE2"
if LD_LIBRARY_PATH="$TASK_TMP/unavailable" \
    "$TASK_TMP/fake/gg" -P '(?i)needle' "$TASK_TMP/input with spaces.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 2 ]] || fail "explicit PCRE2 should fail with status 2 when unavailable"
rg -q 'PCRE2 is not available in this build of grip/gg' "$TASK_TMP/error" \
    || fail "explicit PCRE2 should retain the unavailable-library diagnostic"
if rg -q '^HELPER_ARGS$' "$TASK_TMP/actual"; then
    fail "unavailable PCRE2 unexpectedly invoked the helper"
fi

bash "$ROOT/scripts/test_pcre2_api.sh"

# Real helper binaries exercise direct Goose PCRE2 calls through both sonames.
if [[ ! -x "${BINARY}-pcre2" || ! -x "${BINARY}-pcre2-unversioned" ]]; then
    fail "build must produce ${BINARY}-pcre2 and ${BINARY}-pcre2-unversioned"
fi
cp -- "$BINARY" "$TASK_TMP/real/gg"
cp -- "${BINARY}-pcre2" "$TASK_TMP/real/gg-pcre2"
cp -- "${BINARY}-pcre2-unversioned" "$TASK_TMP/real/gg-pcre2-unversioned"

# An invalid byte elsewhere in the record must not hide an ASCII match.
printf '\377target-42\ntarget-42\377\ntarget-4x\ntarget-42 target-43\n' > "$TASK_TMP/digit-lines"
for pattern in 'target-[0-9][0-9]' 'target-[0-9]{2}'; do
    for engine in "$TASK_TMP/real/gg" rg; do
        "$engine" -j1 --no-mmap -P -c --include-zero "$pattern" "$TASK_TMP/digit-lines" \
            > "$TASK_TMP/actual" 2> "$TASK_TMP/error" || fail "digit count failed for $pattern"
        printf '3\n' > "$TASK_TMP/expected"
        diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
        [[ ! -s "$TASK_TMP/error" ]] || fail "unexpected digit count diagnostic for $pattern"
    done
done

UNVERSIONED_PCRE2_AVAILABLE=true
if ! "$TASK_TMP/real/gg-pcre2-unversioned" --pcre2-version \
    > "$TASK_TMP/unversioned-version" 2> "$TASK_TMP/unversioned-error"; then
    if [[ ${GRIPGREP_TEST_BITS:-} == 32 ]] \
        && rg -q 'cannot load libpcre2-8\.so' "$TASK_TMP/unversioned-error"; then
        UNVERSIONED_PCRE2_AVAILABLE=false
        printf '%s\n' 'Skipping the 32-bit unversioned PCRE2 helper: libpcre2-8.so is unavailable.'
    else
        cat "$TASK_TMP/unversioned-error" >&2
        fail 'unversioned Goose PCRE2 helper could not load its configured soname'
    fi
fi

if "$TASK_TMP/real/gg-pcre2" -P --only-matching 'foo' "$TASK_TMP/input with spaces.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 0 ]] || { cat "$TASK_TMP/error" >&2; fail "Goose helper simple-pattern status was $status"; }
printf 'foo\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/error" ]] || fail "Goose helper rejected a simple PCRE2 pattern"

mkdir -p "$TASK_TMP/parallel-pcre2"
for ((file_number = 1; file_number <= 64; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    printf 'foo bar\nfoo baz\nfoo bar\n' > "$TASK_TMP/parallel-pcre2/$filename"
done
if "$TASK_TMP/real/gg-pcre2" --threads 4 --debug --no-heading -n -P \
    '(?<=foo )bar' "$TASK_TMP/parallel-pcre2" \
    > "$TASK_TMP/parallel-pcre2-actual" 2> "$TASK_TMP/parallel-pcre2-debug"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 0 ]] || {
    cat "$TASK_TMP/parallel-pcre2-debug" >&2
    fail "Goose helper parallel PCRE2 search returned status $status"
}
rg --threads 1 --no-heading -n -P -- '(?<=foo )bar' "$TASK_TMP/parallel-pcre2" \
    > "$TASK_TMP/parallel-pcre2-rg"
grep -r -H -n -P -- '(?<=foo )bar' "$TASK_TMP/parallel-pcre2" \
    > "$TASK_TMP/parallel-pcre2-grep"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-actual" > "$TASK_TMP/parallel-pcre2-actual.sorted"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-rg" > "$TASK_TMP/parallel-pcre2-rg.sorted"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-grep" > "$TASK_TMP/parallel-pcre2-grep.sorted"
diff -u "$TASK_TMP/parallel-pcre2-rg.sorted" "$TASK_TMP/parallel-pcre2-actual.sorted"
diff -u "$TASK_TMP/parallel-pcre2-grep.sorted" "$TASK_TMP/parallel-pcre2-actual.sorted"
rg -Fq "using $EXPECTED_PCRE2_WORKERS thread(s)" "$TASK_TMP/parallel-pcre2-debug" \
    || fail "Goose helper selected an unexpected worker count for explicit PCRE2 search"
[[ $(wc -l < "$TASK_TMP/parallel-pcre2-actual") -eq 128 ]] \
    || fail "Goose helper PCRE2 search returned an unexpected match count"
if [[ "$UNVERSIONED_PCRE2_AVAILABLE" == true ]]; then
    if "$TASK_TMP/real/gg-pcre2-unversioned" --threads 4 --debug --no-heading -n -P \
        '(?<=foo )bar' "$TASK_TMP/parallel-pcre2" \
        > "$TASK_TMP/parallel-pcre2-unversioned-actual" \
        2> "$TASK_TMP/parallel-pcre2-unversioned-debug"; then
        status=0
    else
        status=$?
    fi
    [[ "$status" -eq 0 ]] || {
        cat "$TASK_TMP/parallel-pcre2-unversioned-debug" >&2
        fail "unversioned Goose helper PCRE2 search returned status $status"
    }
    LC_ALL=C sort "$TASK_TMP/parallel-pcre2-unversioned-actual" \
        > "$TASK_TMP/parallel-pcre2-unversioned-actual.sorted"
    diff -u "$TASK_TMP/parallel-pcre2-rg.sorted" \
        "$TASK_TMP/parallel-pcre2-unversioned-actual.sorted"
    rg -Fq "using $EXPECTED_PCRE2_WORKERS thread(s)" "$TASK_TMP/parallel-pcre2-unversioned-debug" \
        || fail "unversioned Goose helper selected an unexpected worker count for explicit PCRE2 search"
fi

mkdir -p "$TASK_TMP/parallel-pcre2-auto"
for ((file_number = 1; file_number <= 1024; file_number++)); do
    printf -v filename 'file-%04d.txt' "$file_number"
    printf 'foo bar\nfoo baz\nfoo bar\n' > "$TASK_TMP/parallel-pcre2-auto/$filename"
done
if env -u RIPGREP_THREADS "$TASK_TMP/real/gg-pcre2" --debug --no-heading -n -P \
    '(?<=foo )bar' "$TASK_TMP/parallel-pcre2-auto" \
    > "$TASK_TMP/parallel-pcre2-auto-actual" \
    2> "$TASK_TMP/parallel-pcre2-auto-debug"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 0 ]] || {
    cat "$TASK_TMP/parallel-pcre2-auto-debug" >&2
    fail "Goose helper automatic PCRE2 search returned status $status"
}
rg --threads 1 --no-heading -n -P -- '(?<=foo )bar' "$TASK_TMP/parallel-pcre2-auto" \
    > "$TASK_TMP/parallel-pcre2-auto-rg"
grep -r -H -n -P -- '(?<=foo )bar' "$TASK_TMP/parallel-pcre2-auto" \
    > "$TASK_TMP/parallel-pcre2-auto-grep"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-auto-actual" \
    > "$TASK_TMP/parallel-pcre2-auto-actual.sorted"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-auto-rg" \
    > "$TASK_TMP/parallel-pcre2-auto-rg.sorted"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-auto-grep" \
    > "$TASK_TMP/parallel-pcre2-auto-grep.sorted"
diff -u "$TASK_TMP/parallel-pcre2-auto-rg.sorted" \
    "$TASK_TMP/parallel-pcre2-auto-actual.sorted"
diff -u "$TASK_TMP/parallel-pcre2-auto-grep.sorted" \
    "$TASK_TMP/parallel-pcre2-auto-actual.sorted"
EXPECTED_PCRE2_DEFAULT_WORKERS=$(getconf _NPROCESSORS_ONLN)
if (( EXPECTED_PCRE2_WORKERS == 1 )); then
    EXPECTED_PCRE2_DEFAULT_WORKERS=1
elif (( EXPECTED_PCRE2_DEFAULT_WORKERS > 4 )); then
    EXPECTED_PCRE2_DEFAULT_WORKERS=4
fi
rg -Fq "using $EXPECTED_PCRE2_DEFAULT_WORKERS thread(s)" \
    "$TASK_TMP/parallel-pcre2-auto-debug" \
    || fail "Goose helper automatic PCRE2 search did not choose the expected worker count"
[[ $(wc -l < "$TASK_TMP/parallel-pcre2-auto-actual") -eq 2048 ]] \
    || fail "Goose helper automatic PCRE2 search returned an unexpected match count"

mkdir -p "$TASK_TMP/parallel-pcre2-auto-12mb"
for ((file_number = 1; file_number <= 24; file_number++)); do
    printf -v filename 'file-%02d.txt' "$file_number"
    awk 'BEGIN { for (row = 1; row <= 25000; row++) {
        if (row % 101 == 1) print "needle"
        else print "ordinary sample row"
    } }' > "$TASK_TMP/parallel-pcre2-auto-12mb/$filename"
done
if env -u RIPGREP_THREADS "$TASK_TMP/real/gg-pcre2" --debug --no-heading -n -P \
    'needle|target-[0-9]{2}' "$TASK_TMP/parallel-pcre2-auto-12mb" \
    > "$TASK_TMP/parallel-pcre2-auto-12mb-actual" \
    2> "$TASK_TMP/parallel-pcre2-auto-12mb-debug"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 0 ]] || {
    cat "$TASK_TMP/parallel-pcre2-auto-12mb-debug" >&2
    fail "Goose helper automatic PCRE2 search on the measured-size corpus returned status $status"
}
rg --threads 1 --no-heading -n -P -- 'needle|target-[0-9]{2}' \
    "$TASK_TMP/parallel-pcre2-auto-12mb" > "$TASK_TMP/parallel-pcre2-auto-12mb-rg"
grep -r -H -n -P -- 'needle|target-[0-9]{2}' \
    "$TASK_TMP/parallel-pcre2-auto-12mb" > "$TASK_TMP/parallel-pcre2-auto-12mb-grep"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-auto-12mb-actual" \
    > "$TASK_TMP/parallel-pcre2-auto-12mb-actual.sorted"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-auto-12mb-rg" \
    > "$TASK_TMP/parallel-pcre2-auto-12mb-rg.sorted"
LC_ALL=C sort "$TASK_TMP/parallel-pcre2-auto-12mb-grep" \
    > "$TASK_TMP/parallel-pcre2-auto-12mb-grep.sorted"
diff -u "$TASK_TMP/parallel-pcre2-auto-12mb-rg.sorted" \
    "$TASK_TMP/parallel-pcre2-auto-12mb-actual.sorted"
diff -u "$TASK_TMP/parallel-pcre2-auto-12mb-grep.sorted" \
    "$TASK_TMP/parallel-pcre2-auto-12mb-actual.sorted"
rg -Fq "using $EXPECTED_PCRE2_DEFAULT_WORKERS thread(s)" \
    "$TASK_TMP/parallel-pcre2-auto-12mb-debug" \
    || fail "Goose helper did not parallelize the measured-size automatic PCRE2 workload"
[[ $(wc -l < "$TASK_TMP/parallel-pcre2-auto-12mb-actual") -eq 5952 ]] \
    || fail "Goose helper automatic PCRE2 measured-size search returned an unexpected match count"

if "$TASK_TMP/real/gg" -P --only-matching '(?<=foo )bar' "$TASK_TMP/input with spaces.txt" \
    > "$TASK_TMP/actual" 2> "$TASK_TMP/error"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 0 ]] || { cat "$TASK_TMP/error" >&2; fail "Goose helper lookbehind status was $status"; }
printf 'bar\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
[[ ! -s "$TASK_TMP/error" ]] || fail "Goose helper rejected a lookbehind PCRE2 pattern"
"$TASK_TMP/real/gg" --pcre2-version > "$TASK_TMP/actual"
rg -q '^PCRE2 [0-9]+(\.[0-9]+)+ is available \(JIT is (available|not available)\)$' "$TASK_TMP/actual" \
    || fail "Goose helper returned an invalid PCRE2 version line"

if [[ "$UNVERSIONED_PCRE2_AVAILABLE" != true ]]; then
    :
elif command -v ldconfig >/dev/null 2>&1; then
    ldconfig -p > "$TASK_TMP/ldconfig-cache"
    PCRE2_LIBRARY=$(awk '$1 == "libpcre2-8.so.0" { print $NF; exit }' "$TASK_TMP/ldconfig-cache")
    [[ -f "$PCRE2_LIBRARY" ]] || fail "could not locate the installed libpcre2-8.so.0 for soname fallback"
    : > "$TASK_TMP/unversioned/libpcre2-8.so.0"
    ln -s "$PCRE2_LIBRARY" "$TASK_TMP/unversioned/libpcre2-8.so"
    LD_LIBRARY_PATH="$TASK_TMP/unversioned" \
        "$TASK_TMP/real/gg-pcre2-unversioned" -P --only-matching '(?<=foo )bar' "$TASK_TMP/input with spaces.txt" \
        > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
else
    fail "ldconfig is required to verify the unversioned PCRE2 soname fallback"
fi

# A trailing word assertion must let PCRE2 backtrack past an empty arm.
printf '%s\n' target-42 target-39 target-4 target- target-43 Target-42 pretarget-42x > "$TASK_TMP/words"
for pattern in 'target-(?:|39)' 'target-(?:42||39)'; do
    rg -P -c -w "$pattern" "$TASK_TMP/words" > "$TASK_TMP/expected"
    "$TASK_TMP/real/gg" -P -c -w "$pattern" "$TASK_TMP/words" > "$TASK_TMP/actual"
    diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
done

printf '%s\n' 'Goose PCRE2 helper and optional-loading checks passed.'
