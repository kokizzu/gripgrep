#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GRIPGREP_REAL_CC="$ROOT/scripts/gcc-32.sh" \
    exec "$ROOT/scripts/gcc-context-count.sh" "$@"
