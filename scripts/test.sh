#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-test.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT

bash "$ROOT/scripts/gripgrep.sh" build "$TASK_TMP/gg"
mkdir -p "$TASK_TMP/data/sub" "$TASK_TMP/data/.hidden-dir"
printf 'quiet\nNeedle three\nneedle four\n' > "$TASK_TMP/data/alpha.txt"
printf 'needle nested\n' > "$TASK_TMP/data/sub/beta.txt"
printf 'needle hidden\n' > "$TASK_TMP/data/.hidden.txt"
printf 'needle secret\n' > "$TASK_TMP/data/.hidden-dir/secret.txt"
printf 'a+b\nab\na+b\n' > "$TASK_TMP/data/literal.txt"
printf 'aaaaab\nabcacabcab\n' > "$TASK_TMP/data/search-edges.txt"
printf 'abc\n' > "$TASK_TMP/data/empty-match.txt"
printf 'before-one\nalpha hit omega\nbetween-one\nhit twice hit\nbetween-two\ngap-one\ngap-two\nhit last\nafter-last\n' > "$TASK_TMP/data/context.txt"
printf 'first\nneedle from stdin\nNEEDLE second\n' > "$TASK_TMP/stdin.txt"
printf 'tail-without-newline' > "$TASK_TMP/data/no-final-newline.txt"

cd "$TASK_TMP/data"

"$TASK_TMP/gg" -i -n needle . > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
./alpha.txt:2:Needle three
./alpha.txt:3:needle four
./sub/beta.txt:1:needle nested
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -c 'a+b' literal.txt > "$TASK_TMP/actual"
printf '2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -n aaab search-edges.txt > "$TASK_TMP/actual"
printf '1:aaaaab\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -n abcab search-edges.txt > "$TASK_TMP/actual"
printf '2:abcacabcab\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -i NEEDLE alpha.txt > "$TASK_TMP/actual"
printf 'Needle three\nneedle four\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

if "$TASK_TMP/gg" -F -c absent literal.txt > "$TASK_TMP/actual"; then
    status=0
else
    status=$?
fi
[[ "$status" -eq 1 ]] || { printf 'expected zero-count search exit 1, got %s\n' "$status" >&2; exit 1; }
printf '0\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -i -v -n needle alpha.txt > "$TASK_TMP/actual"
printf '1:quiet\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -l needle . > "$TASK_TMP/actual"
cat > "$TASK_TMP/expected" <<'EOF'
./alpha.txt
./sub/beta.txt
EOF
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --hidden -F -l needle . > "$TASK_TMP/actual"
rg -Fxq './.hidden.txt' "$TASK_TMP/actual"
rg -Fxq './.hidden-dir/secret.txt' "$TASK_TMP/actual"

"$TASK_TMP/gg" -F tail-without-newline no-final-newline.txt > "$TASK_TMP/actual"
printf 'tail-without-newline\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -i -n needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/actual"
printf '2:needle from stdin\n3:NEEDLE second\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg --no-heading -F -i -n -- needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -F -i -c needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/actual"
printf '2\n' > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"
rg -F -i -c -- needle - < "$TASK_TMP/stdin.txt" > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -C 1 hit context.txt > "$TASK_TMP/actual"
rg --no-heading -n -C 1 -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -A 2 -B 1 hit context.txt > "$TASK_TMP/actual"
rg --no-heading -n -A 2 -B 1 -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --context=1 -n hit context.txt > "$TASK_TMP/actual"
rg --no-heading --context=1 -n -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --after-context=2 --before-context=1 -n hit context.txt > "$TASK_TMP/actual"
rg --no-heading --after-context=2 --before-context=1 -n -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -A2 -B=1 -n hit context.txt > "$TASK_TMP/actual"
rg --no-heading -A2 -B=1 -n -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -C 1 hit context.txt alpha.txt > "$TASK_TMP/actual"
rg --no-heading -C 1 -- hit context.txt alpha.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -C 1 hit context.txt alpha.txt > "$TASK_TMP/actual"
rg --no-heading -n -C 1 -- hit context.txt alpha.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -n -C 1 'hit|Needle' alpha.txt context.txt > "$TASK_TMP/actual"
rg --no-heading -n -C 1 -- 'hit|Needle' alpha.txt context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n -F hit context.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -F -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n 'hit|omega' context.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -- 'hit|omega' context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -F '' empty-match.txt > "$TASK_TMP/actual"
rg --no-heading -o -F -- '' empty-match.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" -o -n -C 1 -F hit context.txt > "$TASK_TMP/actual"
rg --no-heading -o -n -C 1 -F -- hit context.txt > "$TASK_TMP/expected"
diff -u "$TASK_TMP/expected" "$TASK_TMP/actual"

"$TASK_TMP/gg" --version | rg -qx 'grip/gg 0\.1\.0'

set +e
"$TASK_TMP/gg" -F absent alpha.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 1 ]] || { printf 'expected no-match exit 1, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" '[' alpha.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected invalid-regex exit 2, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" -F needle missing.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected missing-path exit 2, got %s\n' "$status" >&2; exit 1; }

set +e
"$TASK_TMP/gg" -C invalid hit context.txt > /dev/null 2>&1
status=$?
set -e
[[ "$status" -eq 2 ]] || { printf 'expected invalid context count exit 2, got %s\n' "$status" >&2; exit 1; }

printf '%s\n' 'All gripgrep CLI regression checks passed.'
