#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-pcre2-api.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

mkdir -p "$TASK_TMP/src"
cp -- "$ROOT/src/pcre2.goose" "$TASK_TMP/src/pcre2.goose"
cp -- "$ROOT/src/pcre2_goose.goose" "$TASK_TMP/src/pcre2_goose.goose"
cp -- "$ROOT/tests/pcre2_ffi_probe.goose" "$TASK_TMP/src/pcre2_ffi_probe.goose"
sed -i 's/^const PCRE2_HELPER = false;$/const PCRE2_HELPER = true;/' "$TASK_TMP/src/pcre2.goose"
make -C "$ROOT" goose ARGS="build $TASK_TMP/src/pcre2_ffi_probe.goose -o $TASK_TMP/probe"
"$TASK_TMP/probe"
