#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
REAL_CC=${GRIPGREP_REAL_CC:-/usr/bin/cc}
CONTEXT_COUNT_SOURCE=${GRIPGREP_CONTEXT_COUNT_SOURCE:-$ROOT/src/context_count.c}
compile_only=false
has_c_source=false
has_object=false
for argument in "$@"; do
    case "$argument" in
        -c|-E|-S) compile_only=true ;;
        *.c) has_c_source=true ;;
        *.o) has_object=true ;;
    esac
done

if [[ "$compile_only" == false && "$has_c_source" == true && "$has_object" == true ]]; then
    exec "$REAL_CC" "$@" "$CONTEXT_COUNT_SOURCE"
fi
exec "$REAL_CC" "$@"
