#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUTPUT=${1:-"$ROOT/build/gg-native"}
[[ -n "$OUTPUT" ]] || OUTPUT="$ROOT/build/gg-native"
if [[ "$OUTPUT" != /* ]]; then OUTPUT="$ROOT/$OUTPUT"; fi
case "$OUTPUT" in
    "$ROOT"/build/*|/tmp/*) ;;
    *) printf 'native build output must be under %s/build or /tmp: %s\n' "$ROOT" "$OUTPUT" >&2; exit 2 ;;
esac

OUTPUT_DIR=$(dirname "$OUTPUT")
mkdir -p "$OUTPUT_DIR"
MARKER="$OUTPUT.native"
TOOLCHAIN_FINGERPRINT=$(
    printf '%s\n' \
        "$("$ROOT/scripts/gcc-native.sh" -dumpfullversion -dumpversion)" \
        "$("$ROOT/scripts/gcc-native.sh" -dumpmachine)" \
        "$(uname -m)" \
        '-march=native -mtune=native' | sha256sum | awk '{ print $1 }'
)
if [[ -x "$OUTPUT" && -f "$MARKER" ]]; then
    expected_hash=$(sed -n '1p' "$MARKER")
    expected_toolchain=$(sed -n '2p' "$MARKER")
    actual_hash=$(sha256sum "$OUTPUT" | awk '{ print $1 }')
    if [[ "$expected_hash" == "$actual_hash" && "$expected_toolchain" == "$TOOLCHAIN_FINGERPRINT" ]]; then
        stale=false
        for source in "$ROOT"/src/*.goose "$ROOT"/src/*.build "$ROOT"/src/*.c \
            "$ROOT/scripts/gripgrep.sh" "$ROOT/scripts/gcc-context-count.sh" \
            "$ROOT/scripts/gcc-native.sh" "$ROOT/scripts/build-native.sh"; do
            if [[ -e "$source" && "$source" -nt "$OUTPUT" ]]; then stale=true; break; fi
        done
        if [[ "$stale" == false ]]; then
            printf 'Native build output is current: %s\n' "$OUTPUT"
            exit 0
        fi
    fi
fi

TASK_TMP=$(mktemp -d "$OUTPUT_DIR/.native-build.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

chmod 755 "$ROOT/scripts/gcc-native.sh"
GOOSE_CC="$ROOT/scripts/gcc-native.sh" make -C "$ROOT" --no-print-directory \
    build-main OUT="$TASK_TMP/gg-native"
mv -- "$TASK_TMP/gg-native" "$OUTPUT"
printf '%s\n%s\n' \
    "$(sha256sum "$OUTPUT" | awk '{ print $1 }')" \
    "$TOOLCHAIN_FINGERPRINT" > "$TASK_TMP/native-hash"
mv -- "$TASK_TMP/native-hash" "$MARKER"
printf 'Built native-target Goose binary %s (GCC -march=native -mtune=native)\n' "$OUTPUT"
