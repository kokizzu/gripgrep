#!/usr/bin/env bash
set -euo pipefail
exec /usr/bin/gcc "$@" -march=native -mtune=native
