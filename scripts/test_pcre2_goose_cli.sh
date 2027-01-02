#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
    printf '%s\n' 'usage: test_pcre2_goose_cli.sh GG_BINARY' >&2
    exit 2
fi

binary="$1"
TASK_TMP=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-pcre2-goose-cli.XXXXXX")
trap 'rm -rf -- "$TASK_TMP"' EXIT
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$script_dir/pcre2_benchmark_runner.sh"

thread_policy_output=$(RIPGREP_THREADS=8 \
    pcre2_benchmark_run_with_threads 1 /usr/bin/printenv RIPGREP_THREADS)
if [[ "$thread_policy_output" != 1 ]]; then
    printf 'PCRE2 benchmark runner did not pin both Goose binaries to the requested thread count\n' >&2
    exit 1
fi
if thread_policy_output=$(RIPGREP_THREADS=8 \
    pcre2_benchmark_run_with_threads auto /usr/bin/printenv RIPGREP_THREADS); then
    printf 'PCRE2 benchmark runner did not clear the thread override for automatic mode\n' >&2
    exit 1
else
    thread_policy_status=$?
fi
if [[ "$thread_policy_status" -ne 1 || -n "$thread_policy_output" ]]; then
    printf 'PCRE2 benchmark runner automatic mode kept RIPGREP_THREADS=%s (status %s)\n' \
        "$thread_policy_output" "$thread_policy_status" >&2
    exit 1
fi

cp -- "$binary" "$TASK_TMP/gg"
printf 'prefix foo\nno match\nbyte-case FOO\n\xc3\xa9foo\nalpha-beta\none:two;three, four\npath/to_file#tag=100%%@host\npunct ! # : _ - %%\nliteral: . + * ? ^ $ { } [ ] ( ) | \\ slash A\nliteral.bar\na*b+\nabc\nfoo bar\nleftright\n' > "$TASK_TMP/valid.txt"
printf 'nul:\000x\nno-nul\n' > "$TASK_TMP/nul.txt"
printf 'Unicode code points: café € 😀 Ā ÿ\n' >> "$TASK_TMP/valid.txt"
printf 'literal\\bar\nliteral]bar\nliteral-bar\n' >> "$TASK_TMP/valid.txt"
printf '\377foo\n' > "$TASK_TMP/invalid-utf8.txt"
printf 'tab before\tafter\n' >> "$TASK_TMP/valid.txt"
printf 'controls:\a\e\f\n' >> "$TASK_TMP/valid.txt"
printf 'carriage\rafter\n' >> "$TASK_TMP/valid.txt"
printf 'control-A:\001\ncontrol-Z:\032\npunctuation:\033 \037\nsymbol:>\n' >> "$TASK_TMP/valid.txt"
printf 'backspace-class:\b\n' >> "$TASK_TMP/valid.txt"
printf 'class-escaped-letter-g:g\nclass-escaped-letter-k:k\n' >> "$TASK_TMP/valid.txt"
printf 'hex-controls:\004\037\nhex-short-g:\004g\n' >> "$TASK_TMP/valid.txt"
printf 'quoted-controls:\001\177\n' >> "$TASK_TMP/valid.txt"
printf 'high-bytes:\200\377\n' >> "$TASK_TMP/nul.txt"
printf -v quoted_control_pattern '\\Q\001\\E'
printf -v quoted_del_pattern '\\Q\177\\E'
printf 'foo\nbar\n' > "$TASK_TMP/patterns.txt"

compare_with_ripgrep() {
    local description="$1" pattern="$2" subject="$3"
    shift 3
    local expected actual expected_status actual_status
    if expected=$(rg -P --color never "$pattern" < "$TASK_TMP/$subject"); then
        expected_status=0
    else
        expected_status=$?
    fi
    if actual=$(RIPGREP_THREADS=1 "$TASK_TMP/gg" "$@" < "$TASK_TMP/$subject"); then
        actual_status=0
    else
        actual_status=$?
    fi
    if [[ "$expected_status" -gt 1 || "$actual_status" -gt 1 ]]; then
        printf 'PCRE2 Goose CLI search error for %s: rg=%s gg=%s\n' \
            "$description" "$expected_status" "$actual_status" >&2
        exit 1
    fi
    if [[ "$actual_status" -ne "$expected_status" ]]; then
        printf 'PCRE2 Goose CLI exit status mismatch for %s: rg=%s gg=%s\n' \
            "$description" "$expected_status" "$actual_status" >&2
        printf 'expected output: %q\nactual output:   %q\n' "$expected" "$actual" >&2
        exit 1
    fi
    if [[ "$actual" != "$expected" ]]; then
        printf 'PCRE2 Goose CLI mismatch for %s\n' "$description" >&2
        printf 'expected bytes: %s\n' "$(printf '%s' "$expected" | wc -c)" >&2
        printf 'actual bytes:   %s\n' "$(printf '%s' "$actual" | wc -c)" >&2
        exit 1
    fi
}

compare_exact_byte_mode_option_with_ripgrep() {
    local description="$1" pattern="$2" subject="$3"
    shift 3
    local rg_case_flags=()
    if [[ "${1:-}" == '--rg-ignore-case' ]]; then
        rg_case_flags=(-i)
        shift
    fi
    local expected_status actual_status
    if rg --no-unicode -P "${rg_case_flags[@]}" --color never "$pattern" < "$TASK_TMP/$subject" \
        > "$TASK_TMP/inline-option.expected" 2> "$TASK_TMP/inline-option.expected.err"; then
        expected_status=0
    else
        expected_status=$?
    fi
    if RIPGREP_THREADS=1 "$TASK_TMP/gg" "$@" < "$TASK_TMP/$subject" \
        > "$TASK_TMP/inline-option.actual" 2> "$TASK_TMP/inline-option.actual.err"; then
        actual_status=0
    else
        actual_status=$?
    fi
    if [[ "$expected_status" -gt 1 || "$actual_status" -gt 1 \
        || "$actual_status" -ne "$expected_status" ]] \
        || ! cmp -s -- "$TASK_TMP/inline-option.expected" "$TASK_TMP/inline-option.actual" \
        || ! cmp -s -- "$TASK_TMP/inline-option.expected.err" "$TASK_TMP/inline-option.actual.err"; then
        printf 'PCRE2 Goose exact parity mismatch for %s (rg=%s gg=%s)\n' \
            "$description" "$expected_status" "$actual_status" >&2
        printf 'expected stdout bytes: %s; actual stdout bytes: %s\n' \
            "$(wc -c < "$TASK_TMP/inline-option.expected")" \
            "$(wc -c < "$TASK_TMP/inline-option.actual")" >&2
        if [[ -s "$TASK_TMP/inline-option.expected.err" ]]; then
            printf 'ripgrep stderr:\n' >&2
            cat -- "$TASK_TMP/inline-option.expected.err" >&2
        fi
        if [[ -s "$TASK_TMP/inline-option.actual.err" ]]; then
            printf 'gg stderr:\n' >&2
            cat -- "$TASK_TMP/inline-option.actual.err" >&2
        fi
        exit 1
    fi
}

compare_binary_with_ripgrep() {
    local description="$1" pattern="$2"
    shift 2
    local unicode_args=()
    if [[ "${1:-}" == '--no-pcre2-unicode' || "${1:-}" == '--no-unicode' ]]; then
        unicode_args=("$1")
        shift
    fi
    local expected_status actual_status
    if rg --text "${unicode_args[@]}" -P --color never -o "$pattern" < "$TASK_TMP/nul.txt" \
        > "$TASK_TMP/binary.expected" 2> "$TASK_TMP/binary.expected.err"; then
        expected_status=0
    else
        expected_status=$?
    fi
    if RIPGREP_THREADS=1 "$TASK_TMP/gg" "${unicode_args[@]}" "$@" "$pattern" \
        < "$TASK_TMP/nul.txt" > "$TASK_TMP/binary.actual" 2> "$TASK_TMP/binary.actual.err"; then
        actual_status=0
    else
        actual_status=$?
    fi
    if [[ "$expected_status" -gt 1 || "$actual_status" -gt 1 \
        || "$actual_status" -ne "$expected_status" ]] \
        || ! cmp -s -- "$TASK_TMP/binary.expected" "$TASK_TMP/binary.actual" \
        || ! cmp -s -- "$TASK_TMP/binary.expected.err" "$TASK_TMP/binary.actual.err"; then
        printf 'PCRE2 Goose binary parity mismatch for %s (rg=%s gg=%s)\n' \
            "$description" "$expected_status" "$actual_status" >&2
        printf 'expected stdout bytes: %s; actual stdout bytes: %s\n' \
            "$(wc -c < "$TASK_TMP/binary.expected")" \
            "$(wc -c < "$TASK_TMP/binary.actual")" >&2
        if [[ -s "$TASK_TMP/binary.expected.err" ]]; then
            printf 'ripgrep stderr:\n' >&2
            cat -- "$TASK_TMP/binary.expected.err" >&2
        fi
        if [[ -s "$TASK_TMP/binary.actual.err" ]]; then
            printf 'gg stderr:\n' >&2
            cat -- "$TASK_TMP/binary.actual.err" >&2
        fi
        exit 1
    fi
}

compare_with_ripgrep 'short -P form on valid UTF-8 input' foo valid.txt -P foo
compare_with_ripgrep 'bracketed comment between literal fragments' 'left(?#ignored)right' \
    valid.txt -P 'left(?#ignored)right'
compare_exact_byte_mode_option_with_ripgrep \
    'byte-mode leading inline caseless option' '(?i)foo' valid.txt --no-pcre2-unicode -P '(?i)foo'
compare_exact_byte_mode_option_with_ripgrep \
    'byte-mode whole-pattern scoped caseless option' '(?i:foo)' valid.txt --no-pcre2-unicode -P '(?i:foo)'
compare_exact_byte_mode_option_with_ripgrep \
    'inline global caseless option with command-line -i' '(?i)foo' valid.txt \
    --rg-ignore-case --no-pcre2-unicode -i -P '(?i)foo'
compare_exact_byte_mode_option_with_ripgrep \
    'inline scoped caseless option with command-line --ignore-case' '(?i:foo)' valid.txt \
    --rg-ignore-case --no-pcre2-unicode --ignore-case -P '(?i:foo)'
compare_exact_byte_mode_option_with_ripgrep \
    'leading byte case reset overrides command-line ignore-case' '(?-i)foo' valid.txt \
    --rg-ignore-case --no-pcre2-unicode -i -P '(?-i)foo'
compare_exact_byte_mode_option_with_ripgrep \
    'leading option set then unset overrides command-line ignore-case' '(?i-i)foo' valid.txt \
    --rg-ignore-case --no-pcre2-unicode -i -P '(?i-i)foo'
compare_with_ripgrep '--engine=pcre2 -e form on valid UTF-8 input' foo valid.txt --engine=pcre2 -e foo
compare_with_ripgrep 'separate --engine form on invalid UTF-8 input' foo invalid-utf8.txt --engine pcre2 foo
compare_with_ripgrep 'long --regexp form' alpha-beta valid.txt --pcre2 --regexp alpha-beta
compare_with_ripgrep '--regexp= form with punctuation literals' 'one:two;three, four' valid.txt --engine=pcre2 '--regexp=one:two;three, four'
compare_with_ripgrep 'short -e form with path punctuation literals' 'path/to_file#tag=100%@host' valid.txt -P -e 'path/to_file#tag=100%@host'
compare_with_ripgrep 'escaped non-alphanumeric punctuation literals' 'punct ! # : _ - %' valid.txt -P 'punct \! \# \: \_ \- \%'
compare_with_ripgrep 'escaped dot literal' '\.' valid.txt -P '\.'
compare_with_ripgrep 'single-member ASCII character class literal' 'literal[.]bar' valid.txt -P 'literal[.]bar'
compare_with_ripgrep 'single-member hexadecimal character class literal' 'literal[.]bar' valid.txt -P 'literal[\x2E]bar'
compare_with_ripgrep 'escaped closing bracket in singleton class' 'literal]bar' valid.txt -P 'literal[\]]bar'
compare_with_ripgrep 'escaped backslash in singleton class' 'literal\\bar' valid.txt -P 'literal[\\]bar'
compare_with_ripgrep 'escaped hyphen in singleton class' 'literal-bar' valid.txt -P 'literal[\-]bar'
compare_with_ripgrep 'escaped g in singleton class' 'class-escaped-letter-g:g' valid.txt -P 'class-escaped-letter-g:[\g]'
compare_with_ripgrep 'backspace in singleton class' 'backspace-class:[\x08]' valid.txt -P 'backspace-class:[\b]'
compare_with_ripgrep 'bell in singleton class' 'controls:[\x07]' valid.txt -P 'controls:[\a]'
compare_with_ripgrep 'escape in singleton class' 'controls:[\x1B]' valid.txt -P 'controls:[\e]'
compare_with_ripgrep 'form feed in singleton class' 'controls:[\x0C]' valid.txt -P 'controls:[\f]'
compare_with_ripgrep 'newline singleton class matches no line payload' '[\x0A]' valid.txt -P '[\n]'
compare_with_ripgrep 'carriage return in singleton class' 'carriage[\x0D]after' valid.txt -P 'carriage[\r]after'
compare_with_ripgrep 'tab in singleton class' 'tab before[\x09]after' valid.txt -P 'tab before[\t]after'
compare_with_ripgrep 'escaped plus literal' '\+' valid.txt -P '\+'
compare_with_ripgrep 'escaped backslash literal' '\\' valid.txt -P '\\'
compare_with_ripgrep 'escaped tab literal' 'before\tafter' valid.txt -P 'before\tafter'
compare_with_ripgrep 'escaped BEL literal' '\a' valid.txt -P '\a'
compare_with_ripgrep 'escaped escape literal' '\e' valid.txt -P '\e'
compare_with_ripgrep 'escaped form-feed literal' '\f' valid.txt -P '\f'
compare_with_ripgrep 'escaped carriage-return literal' '\r' valid.txt -P '\r'
compare_with_ripgrep 'escaped newline data literal' '\n' valid.txt -P '\n'
compare_with_ripgrep 'control-A escape' '\cA' valid.txt -P '\cA'
compare_with_ripgrep 'lowercase control-A escape' '\ca' valid.txt -P '\ca'
compare_with_ripgrep 'control-Z escape' '\cZ' valid.txt -P '\cZ'
compare_with_ripgrep 'control escape opening bracket' '\c[' valid.txt -P '\c['
compare_with_ripgrep 'control escape underscore' '\c_' valid.txt -P '\c_'
compare_with_ripgrep 'control escape bang' '\c!' valid.txt -P '\c!'
compare_with_ripgrep 'control escape tilde' '\c~' valid.txt -P '\c~'
compare_with_ripgrep 'quoted regex metacharacters' '\Qa*b+\E' valid.txt -P '\Qa*b+\E'
compare_with_ripgrep 'adjacent and empty quote spans' '\Qab\E\Q\Ec' valid.txt -P '\Qab\E\Q\Ec'
compare_with_ripgrep 'quoted backslash' '\Q\\E' valid.txt -P '\Q\\E'
compare_with_ripgrep 'unterminated quote to pattern end' 'literal[.]bar' valid.txt -P '\Qliteral.bar'
compare_with_ripgrep 'UTF Unicode ASCII code point literal' 'A' valid.txt -P '\N{U+0041}'
compare_with_ripgrep 'UTF Unicode two-byte code point literal' 'é' valid.txt -P '\N{U+00E9}'
compare_with_ripgrep 'UTF Unicode three-byte code point literal' '€' valid.txt -P '\N{U+20AC}'
compare_with_ripgrep 'UTF Unicode four-byte code point literal' '😀' valid.txt -P '\N{U+1F600}'
compare_with_ripgrep 'UTF two-byte braced hex code point literal' 'é' valid.txt -P '\x{00E9}'
compare_with_ripgrep 'UTF three-byte braced hex code point literal' '€' valid.txt -P '\x{20AC}'
compare_with_ripgrep 'UTF four-byte braced hex code point literal' '😀' valid.txt -P '\x{1F600}'
compare_with_ripgrep 'UTF first non-ASCII braced hex code point literal' 'Ā' valid.txt -P '\x{100}'
compare_with_ripgrep 'UTF two-digit hexadecimal U+00FF code point literal' 'ÿ' valid.txt -P '\xFF'
compare_with_ripgrep 'UTF braced hexadecimal U+00FF code point literal' 'ÿ' valid.txt -P '\x{FF}'
compare_with_ripgrep 'UTF three-digit octal U+00FF code point literal' 'ÿ' valid.txt -P '\377'
compare_with_ripgrep 'UTF three-digit octal U+0100 code point literal' 'Ā' valid.txt -P '\400'
compare_with_ripgrep 'UTF braced octal U+0100 code point literal' 'Ā' valid.txt -P '\o{400}'
compare_with_ripgrep 'UTF mixed raw and braced hex code points' 'café €' valid.txt -P 'caf\x{E9} \x{20AC}'
compare_with_ripgrep 'noncapturing literal wrapper' 'foo bar' valid.txt -P '(?:foo bar)'
compare_with_ripgrep 'nested noncapturing literal wrappers' 'prefix' valid.txt -P 'pre(?:(?:fix))'
compare_with_ripgrep 'braced hexadecimal ASCII literal' 'literal[.]bar' valid.txt -P 'literal\x{2E}bar'
compare_with_ripgrep 'braced hexadecimal any-position literal' '\x{2E}' valid.txt -P '\x{2E}'
compare_with_ripgrep 'braced hexadecimal spaces and leading zeroes' 'foo bar' valid.txt -P 'foo\x{ 0020 }bar'
compare_with_ripgrep 'braced octal ASCII literal' 'literal[.]bar' valid.txt -P 'literal\o{056}bar'
compare_with_ripgrep 'braced octal any-position literal' '\o{056}' valid.txt -P '\o{056}'
compare_with_ripgrep 'braced octal spaces and leading zeroes' 'foo bar' valid.txt -P 'foo\o{ 0040 }bar'
compare_with_ripgrep 'two-digit hex escape for ASCII' 'A' valid.txt -P '\x41'
compare_with_ripgrep 'one-digit hex escape' '\x4' valid.txt -P '\x4'
compare_with_ripgrep 'one-digit hex before non-hex suffix' '\x4g' valid.txt -P '\x4g'
compare_with_ripgrep 'two-digit hex escape for control byte' '\x1F' valid.txt -P '\x1F'
compare_with_ripgrep 'braced hex escape for control byte' '\x{1F}' valid.txt -P '\x{1F}'
compare_with_ripgrep 'two-digit hex escape for newline control byte' '\x0A' valid.txt -P '\x0A'
compare_with_ripgrep 'braced hex escape for newline control byte' '\x{0A}' valid.txt -P '\x{0A}'
compare_binary_with_ripgrep 'one-digit hex NUL escape' '\x0' -P -a -o
compare_binary_with_ripgrep 'two-digit hex NUL escape' '\x00' -P -a -o
compare_binary_with_ripgrep 'braced hex NUL escape' '\x{0}' -P -a -o
compare_binary_with_ripgrep 'octal NUL escape' '\0' -P -a -o
compare_binary_with_ripgrep 'three-digit octal NUL escape' '\000' -P -a -o
compare_binary_with_ripgrep 'braced octal NUL escape' '\o{0}' -P --text --only-matching
compare_binary_with_ripgrep 'control NUL escape' '\c@' -P -a -o
compare_binary_with_ripgrep 'UTF Unicode NUL code point' '\N{U+0000}' -P --text --only-matching
compare_binary_with_ripgrep 'non-UTF hexadecimal high byte 0x80' '\x80' --no-pcre2-unicode -P -a -o
compare_binary_with_ripgrep 'non-UTF hexadecimal high byte 0xFF' '\xFF' --no-pcre2-unicode -P -a -o
compare_binary_with_ripgrep 'non-UTF hexadecimal high byte via Unicode alias' '\xFF' --no-unicode -P -a -o
compare_binary_with_ripgrep 'non-UTF braced hexadecimal byte 0xFF' '\x{FF}' --no-pcre2-unicode -P -a -o
compare_binary_with_ripgrep 'non-UTF braced octal byte 0xFF' '\o{377}' --no-pcre2-unicode -P -a -o
compare_binary_with_ripgrep 'non-UTF three-digit octal byte 0xFF' '\377' --no-pcre2-unicode -P -a -o
compare_with_ripgrep 'braced octal escape for control A' '\o{1}' valid.txt -P '\o{1}'
compare_with_ripgrep 'braced octal escape for newline control byte' '\o{12}' valid.txt -P '\o{12}'
compare_with_ripgrep 'braced octal escape for control maximum' '\o{37}' valid.txt -P '\o{37}'
compare_with_ripgrep 'leading-zero octal escape for bell' '\007' valid.txt -P '\007'
compare_with_ripgrep 'three-digit leading-zero octal escape for control maximum' '\037' valid.txt -P '\037'
compare_with_ripgrep 'two-digit octal escape for tab' '\11' valid.txt -P '\11'
compare_with_ripgrep 'three-digit octal escape for DEL' '\177' valid.txt -P '\177'
compare_with_ripgrep 'DEL hex escape' '\x7F' valid.txt -P '\x7F'
compare_with_ripgrep 'braced DEL hex escape' '\x{7F}' valid.txt -P '\x{7F}'
compare_with_ripgrep 'braced octal DEL escape' '\o{177}' valid.txt -P '\o{177}'
compare_with_ripgrep 'quoted control byte' "$quoted_control_pattern" valid.txt -P "$quoted_control_pattern"
compare_with_ripgrep 'quoted DEL byte' "$quoted_del_pattern" valid.txt -P "$quoted_del_pattern"
compare_with_ripgrep 'control escape DEL' '\c?' valid.txt -P '\c?'
compare_with_ripgrep 'mixed hex escape and raw literal' 'literal\.bar' valid.txt -P 'literal\x2Ebar'
compare_with_ripgrep 'raw literal no-match exit status' 'not-present' valid.txt -P 'not-present'

awk 'BEGIN { for (i = 0; i < 40000; i++) print "dldldlne"; print "needle" }' \
    > "$TASK_TMP/mixed-false-prefix.txt"
compare_with_ripgrep 'raw -P literal after mixed false-prefix overflow' \
    'needle' mixed-false-prefix.txt -P needle

awk 'BEGIN { for (i = 0; i < 40000; i++) print "needl"; print "needle" }' \
    > "$TASK_TMP/repeated-suffix-false-prefix.txt"
compare_with_ripgrep 'raw -P literal after repeated-suffix false-prefix overflow' \
    'needle' repeated-suffix-false-prefix.txt -P needle

assert_uses_fallback() {
    local description="$1"
    shift
    if "$TASK_TMP/gg" "$@" < "$TASK_TMP/valid.txt" > "$TASK_TMP/fallback.out" 2> "$TASK_TMP/fallback.err"; then
        printf 'Expected unsupported PCRE2 form to require the helper: %s\n' "$description" >&2
        exit 1
    fi
    if [[ -s "$TASK_TMP/fallback.out" ]]; then
        printf 'Unsupported PCRE2 form produced output without its helper: %s\n' "$description" >&2
        exit 1
    fi
    if ! rg -q 'could not execute the PCRE2 helper next to grip/gg|PCRE2 is not available in this build of grip/gg' "$TASK_TMP/fallback.err"; then
        printf 'Unsupported PCRE2 form failed for an unexpected reason: %s\n' "$description" >&2
        exit 1
    fi
}

assert_uses_fallback 'regex metacharacters' -P 'f.o'
assert_uses_fallback 'case-insensitive mode' -P -i foo
assert_uses_fallback 'word-boundary mode' -P -w foo
assert_uses_fallback 'line-regexp mode' -P -x foo
assert_uses_fallback 'replacement mode' -P -r bar foo
assert_uses_fallback 'multiline mode' -P -U foo
assert_uses_fallback 'pattern files' -P -f "$TASK_TMP/patterns.txt"
assert_uses_fallback 'multiple patterns' -P -e foo -e bar
assert_uses_fallback 'capturing group' -P '(foo)'
assert_uses_fallback 'lookahead group' -P '(?=foo)foo'
assert_uses_fallback 'scoped option group' -P '(?i:foo)'
assert_uses_fallback 'global inline caseless option in UTF mode' -P '(?i)foo'
assert_uses_fallback 'global inline caseless escaped high byte' -P --no-pcre2-unicode '(?i)\xE9'
assert_uses_fallback 'inline caseless followed by option unset' -P --no-pcre2-unicode '(?i)foo(?-i)bar'
assert_uses_fallback 'partial scoped caseless option in byte mode' -P --no-pcre2-unicode 'prefix(?i:foo)'
assert_uses_fallback 'combined byte case reset and re-enable' -P --no-pcre2-unicode '(?-i)foo(?i)'
assert_uses_fallback 'leading option reset followed by re-enable' -P --no-pcre2-unicode '(?i-i)foo(?i)'
assert_uses_fallback 'quantifier after noncapturing group' -P '(?:foo)+'
assert_uses_fallback 'UTF code point escape with Unicode disabled' -P --no-pcre2-unicode '\N{U+0041}'
assert_uses_fallback 'spaced Unicode code point syntax' -P '\N{ U+0041 }'
assert_uses_fallback 'character class escape' -P '\d'
assert_uses_fallback 'set escape in singleton class' -P '[\d]'
assert_uses_fallback 'native PCRE2 k escape in singleton class' -P '[\k]'
assert_uses_fallback 'unknown escape in singleton class' -P '[\j]'
assert_uses_fallback 'character class range' -P '[a-z]'
assert_uses_fallback 'character class with multiple members' -P '[ab]'
assert_uses_fallback 'non-ASCII hexadecimal singleton class' -P '[\xFF]'
assert_uses_fallback 'non-UTF non-ASCII hexadecimal singleton class' -P --no-pcre2-unicode '[\xFF]'
assert_uses_fallback 'negated character class' -P '[^a]'
assert_uses_fallback 'single-digit backreference' -P '\1'
assert_uses_fallback 'quantifier after a quoted literal' -P '\Qa*b\E+'
assert_uses_fallback 'braced hex value above byte range without UTF mode' -P --no-pcre2-unicode '\x{100}'
assert_uses_fallback 'malformed braced hex' -P '\x{4z}'
assert_uses_fallback 'incomplete braced hex' -P '\x{41'
assert_uses_fallback 'braced octal value above byte range without UTF mode' -P --no-pcre2-unicode '\o{400}'
assert_uses_fallback 'leading octal value above byte range without UTF mode' -P --no-pcre2-unicode '\400'
assert_uses_fallback 'malformed braced octal' -P '\o{128}'
assert_uses_fallback 'incomplete braced octal' -P '\o{56'
assert_uses_fallback 'CRLF mode with escaped carriage return' -P --crlf '\r'
assert_uses_fallback 'unterminated bracketed comment' -P 'left(?#ignored'
assert_uses_fallback 'non-ASCII bracketed comment' -P 'left(?#é)right'
assert_uses_fallback 'regex operator after bracketed comment' -P 'left(?#note)right+'
printf '%s\n' 'PCRE2 Goose CLI parity passed (107 literal cases; 42 unsupported forms retained helper fallback; no helper copied).'
