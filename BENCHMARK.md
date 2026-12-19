# grip/gg search benchmark

Measured: 2026-12-19 19:52 +08
Source commit: 21422ae
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and one-line-context matching. The fixed pattern was
needle; the regex was needle|target-[0-9]{2}. Context mode used `-C 1` with the fixed pattern.
Goose was measured with `-j1`, `-j4`, and its default thread count
(4); ripgrep and GNU grep used their defaults. Context mode
requested both Goose thread counts, and debug output confirmed that context
search fell back to one thread.
The corpus has 24 files, each with 25000 lines
(600000 lines total), and 11990520 bytes on disk.
Fixed search matched 5928 lines; regex search matched 8304
lines; context output contained 23711 lines, including group
separators. Outputs were sorted and compared byte-for-byte before timing. One
warm-up run preceded 7 measured runs per tool/mode combination. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg -j1 | 19.892 | 19.709–23.684 | 574.9 |
| Fixed string: grip/gg -j4 | 14.638 | 14.353–15.577 | 781.2 |
| Fixed string: grip/gg default (-j4) | 15.666 | 14.893–18.590 | 729.9 |
| Fixed string: rg | 7.211 | 6.695–8.277 | 1585.9 |
| Fixed string: GNU grep | 3.551 | 2.884–3.969 | 3220.5 |
| Regex: grip/gg -j1 | 12.867 | 12.212–13.993 | 888.7 |
| Regex: grip/gg -j4 | 13.852 | 13.487–15.962 | 825.5 |
| Regex: grip/gg default (-j4) | 14.479 | 14.204–15.900 | 789.7 |
| Regex: rg | 8.053 | 7.107–8.968 | 1420.0 |
| Regex: GNU grep | 3.524 | 3.214–3.805 | 3244.6 |
| Context (-C 1): grip/gg -j1 | 27.560 | 27.194–28.385 | 414.9 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 28.467 | 27.150–29.352 | 401.7 |
| Context (-C 1): rg | 7.530 | 6.954–8.249 | 1518.5 |
| Context (-C 1): GNU grep | 3.749 | 3.151–3.858 | 3049.8 |

The `-j1` / `-j4` median-time ratio was 1.36x for fixed
search and 0.93x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.03x the
rg median and 4.12x the GNU grep median. Regex search took
1.72x the rg median and 3.93x the GNU grep median.
The automatic `-j4` median was 1.07x
the `-j4` median for fixed search and
1.05x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 3.78x
the rg median and 7.59x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 19891791 20146928 22160303 19708847 19873921 19774228 23684004
- grip/gg -j4: 14551776 14722621 14440543 14638438 14353451 15171533 15576964
- grip/gg default: 16636232 15665946 15025009 15388839 14893135 18590185 17025284
- rg: 6694702 7210517 8034158 6823075 7036201 8277436 8119981
- grep: 3340900 3969028 3797683 2985682 3550706 3706540 2884239

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 13020805 13042205 13992991 12212142 12867190 12631323 12415448
- grip/gg -j4: 14541506 13486617 13852367 13789835 13621310 15961954 14975358
- grip/gg default: 15899933 14928156 14203897 14479364 14419662 15242015 14353291
- rg: 8213043 7379931 8052959 8285805 7426092 8967564 7107403
- grep: 3282520 3524376 3296450 3804634 3598928 3642149 3214328

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 27429027 28384553 27573630 27193620 27543209 28112245 27559960
- grip/gg -j4 request (sequential fallback): 28857175 28310130 27880579 27149798 29351828 28466834 29001059
- rg: 7530385 8248865 7230547 6953939 8122101 7628688 7422381
- grep: 3749442 3418803 3772443 3631659 3750192 3858255 3150695

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `d582211`; current source: `21422ae`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 19.456 | 20.016 | +2.9% | 38.299 | 13.174 | -65.6% | 27.028 | 28.760 | +6.4% |
| 2 | 21.615 | 19.859 | -8.1% | 42.299 | 13.251 | -68.7% | 29.954 | 27.568 | -8.0% |
| 3 | 19.603 | 19.892 | +1.5% | 37.810 | 12.867 | -66.0% | 27.926 | 27.560 | -1.3% |
| Median of rounds | 19.603 | 19.892 | +1.5% | 38.299 | 13.174 | -65.6% | 27.926 | 27.568 | -1.3% |

Across the three-round medians, current-vs-baseline changes were +1.5% fixed, -65.6% regex, and -1.3% context; positive values are slower and remain optimization targets. Ignore walking changed +0.1%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `d582211` | 65.124 | 59.526–66.779 |
| Goose working tree | 65.165 | 61.819–66.351 |
| ripgrep | 19.154 | 18.657–19.583 |

The Goose working-tree change versus baseline was +0.1%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

## Earlier performance follow-ups

A chunk-wide regex candidate-scan experiment initially included `-C 1` context.
It reduced plain-regex time by 67.7% but made context 20.5% slower versus
`d582211`; that variant was rejected. The published scan is restricted to
context-free plain regex. In the accepted comparison, fixed changed +1.5%,
context -1.3%, and ignore walking +0.1%, with byte-identical search output.

The `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0%
slower regex search versus `538c87b`; this remains unresolved. The subsequent
`.git/info/exclude` checkpoint measured 5.5% faster fixed search but 2.7%
slower regex search versus `e04a2d9`; the regex delta is an optimization target.

The first nested-repository boundary implementation checked marker paths for
every matching file and regressed ignore traversal by 26.2% (81.999 ms versus
64.978 ms on 5,000 ignored and 5,000 visible files). That approach was rejected.
Recording repository markers during directory discovery reduced the final
measurement to 67.149 ms versus 67.488 ms for the pre-change build (-0.5%); the
sample ranges overlap, so this is effectively unchanged performance.

A case-sensitive fixed-search experiment using Goose's built-in `find` was not
retained. In a three-round comparison against `cfba772`, fixed-search medians
were 47.229 ms for the baseline and 55.269 ms for the experiment (+17.0%). The
round deltas ranged from 2.6% faster to 21.2% slower. Regex (+9.7%), context
(+11.2%), and ignore walking (+4.2%) also moved slower, while concurrent
`llama-server` CPU use varied substantially (75% sampled before the run and
1,279% after). The run therefore showed no reliable improvement; the trial
source change was removed rather than accepted on these measurements.

The 2026-12-18 line-terminator validation comparison against `b7b1381` measured
regex +2.8%, fixed +3.1%, context -1.8%, and ignore walking -5.0%. The new check
runs only for the default regex engine, and fixed-string mode returns before it;
the similar fixed-search change indicates host/run variation. This result does
not establish a code-specific slowdown. Keep the regex delta as a monitoring
point for future benchmark runs.

## PCRE2 plain-literal Goose route

Measured 2026-12-19 15:44–15:46 SGT on Goose v2026.5, Linux x86_64. The C-free
CLI path at that time accepted only a single printable-ASCII literal with no
PCRE2 operators and no case, word, line, replacement, multiline, or CRLF mode.
Its output was compared with ripgrep PCRE2 on the same 24-file, 600000-line,
11990520-byte corpus. Seven warm-cache samples alternated order; both tools
used one thread.

| Tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Goose `gg -P needle` | 48.133 | 47.281–51.065 | 237.6 |
| ripgrep `rg --threads 1 -P needle` | 24.158 | 22.516–25.124 | 473.3 |

Outputs matched byte-for-byte after sorting. Goose took 1.99x the ripgrep time
on this end-to-end scan. Raw samples in nanoseconds (run order): Goose
47449992 51064930 49043775 49495538 48132771 47280757 47776560; ripgrep
24160368 22516463 24158478 25124133 24023325 23930101 24853586.

A separate API-level comparison in `make test-pcre2-api` timed seven alternating
samples of 100000 searches over short lines. The Goose matcher median was
3.649 ms (3.554–4.550 ms) versus 9.104 ms (8.781–11.403 ms) for the native
PCRE2 wrapper on a no-match line, and 2.911 ms (2.860–3.341 ms) versus 9.563
ms (9.345–9.626 ms) when the match was near the end (0.40x and 0.30x the
native-wrapper time). That microbenchmark isolates matcher calls and does not
represent filesystem or CLI costs; it does not erase the end-to-end gap above.
The native adapter remains the fallback for all unsupported patterns and
options, so this checkpoint does not remove the PCRE2 C library requirement.

On 2026-12-19, the Goose route was extended to escaped regex metacharacters and
two-digit \xHH escapes that decode to printable ASCII. The 95-case API probe
and 11 CLI output comparisons pass; 12 unsupported CLI forms still verify the
native-helper fallback. These escapes are decoded once when compiling the
pattern, so the recorded search-loop benchmark above still measures the same
Goose byte matcher.
