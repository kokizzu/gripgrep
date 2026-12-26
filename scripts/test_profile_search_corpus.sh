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

source "$ROOT/scripts/profile_search_modes.sh"
profile_modes_valid 'fixed regex context pcre2 traversal'
profile_mode_selected 'fixed regex context pcre2 traversal' pcre2
profile_mode_selected 'fixed regex context pcre2 traversal' traversal
if profile_mode_selected 'fixed regex context' pcre2; then
    printf '%s\n' 'unselected profile mode was reported as enabled' >&2
    exit 1
fi
if profile_modes_valid 'fixed mystery'; then
    printf '%s\n' 'unknown profile mode was accepted' >&2
    exit 1
fi
if profile_modes_valid ''; then
    printf '%s\n' 'empty profile mode list was accepted' >&2
    exit 1
fi

printf '%s\n' 'const PCRE2_HELPER = false;' 'const PCRE2_TARGET_64 = true;' > "$TASK_TMP/pcre2.goose"
profile_prepare_pcre2_source "$TASK_TMP/pcre2.goose" "$TASK_TMP/pcre2-profile.goose"
printf '%s\n' 'const PCRE2_HELPER = true;' 'const PCRE2_TARGET_64 = true;' > "$TASK_TMP/pcre2.expected"
diff -u "$TASK_TMP/pcre2.expected" "$TASK_TMP/pcre2-profile.goose"

bash -n "$ROOT/scripts/profile_search_cpu.sh"
printf '%s\n' 'Profile corpus generator global intervals and token precedence passed.'
