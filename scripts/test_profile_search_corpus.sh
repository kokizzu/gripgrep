#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-profile-corpus-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
GENERATOR="$ROOT/scripts/profile_search_corpus.awk"

awk -v rows=4 -v start_row=0 -v needle_every=6 -v target_every=7 \
    -v near_prefix_every=1 -v near_prefix_text=nexxxxxx -f "$GENERATOR" \
    > "$TASK_TMP/first.txt"
cat > "$TASK_TMP/first.expected" <<'EOF'
row-000001 nexxxxxx
row-000002 nexxxxxx
row-000003 nexxxxxx
row-000004 nexxxxxx
EOF
diff -u "$TASK_TMP/first.expected" "$TASK_TMP/first.txt"

awk -v rows=4 -v start_row=4 -v needle_every=6 -v target_every=7 \
    -v near_prefix_every=1 -v near_prefix_text=nexxxxxx -f "$GENERATOR" \
    > "$TASK_TMP/second.txt"
cat > "$TASK_TMP/second.expected" <<'EOF'
row-000005 nexxxxxx
row-000006 needle
row-000007 target-42
row-000008 nexxxxxx
EOF
diff -u "$TASK_TMP/second.expected" "$TASK_TMP/second.txt"

awk -v rows=2 -v start_row=8 -v needle_every=0 -v target_every=0 \
    -v near_prefix_every=0 -v near_prefix_text=nexxxxxx -f "$GENERATOR" \
    > "$TASK_TMP/disabled.txt"
cat > "$TASK_TMP/disabled.expected" <<'EOF'
row-000009 haystack
row-000010 haystack
EOF
diff -u "$TASK_TMP/disabled.expected" "$TASK_TMP/disabled.txt"

bash -n "$ROOT/scripts/profile_search_cpu.sh"
printf '%s\n' 'Profile corpus generator global intervals and token precedence passed.'
