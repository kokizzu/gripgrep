# grip/gg search benchmark

Measured: 2026-12-19 12:21 +08
Source commit: 1eb6ef4
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and one-line-context matching. The fixed pattern was
needle; the regex was needle|target-[0-9]{2}. Context mode used `-C 1` with the fixed pattern.
Goose was measured with `-j1`, `-j4`, and its default thread count
(12); ripgrep and GNU grep used their defaults. Context mode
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
| Fixed string: grip/gg -j1 | 47.044 | 39.340–49.096 | 243.1 |
| Fixed string: grip/gg -j4 | 20.549 | 18.870–24.787 | 556.5 |
| Fixed string: grip/gg default (-j12) | 24.074 | 22.330–25.523 | 475.0 |
| Fixed string: rg | 7.007 | 6.478–7.807 | 1632.0 |
| Fixed string: GNU grep | 3.216 | 2.935–3.650 | 3555.5 |
| Regex: grip/gg -j1 | 57.880 | 53.767–59.412 | 197.6 |
| Regex: grip/gg -j4 | 22.833 | 21.004–25.809 | 500.8 |
| Regex: grip/gg default (-j12) | 27.439 | 25.301–28.969 | 416.7 |
| Regex: rg | 7.316 | 6.187–8.155 | 1562.9 |
| Regex: GNU grep | 3.346 | 2.716–3.542 | 3417.3 |
| Context (-C 1): grip/gg -j1 | 64.465 | 59.079–66.295 | 177.4 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 65.462 | 55.989–70.122 | 174.7 |
| Context (-C 1): rg | 7.256 | 6.946–8.756 | 1576.0 |
| Context (-C 1): GNU grep | 3.567 | 2.927–4.172 | 3205.8 |

The `-j1` / `-j4` median-time ratio was 2.29x for fixed
search and 2.53x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.93x the
rg median and 6.39x the GNU grep median. Regex search took
3.12x the rg median and 6.82x the GNU grep median.
The automatic `-j12` median was 1.17x
the `-j4` median for fixed search and
1.20x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 9.02x
the rg median and 18.35x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 48876452 39339712 47043771 49096048 46544277 47572836 46052554
- grip/gg -j4: 21442164 24786895 18870014 19580794 20374895 20549419 20692693
- grip/gg default: 23895251 22330248 24496707 24073735 25523495 22751499 24797326
- rg: 7427352 7807492 7275518 6754934 7006931 6761474 6478337
- grep: 3417233 3216188 3649909 3038463 3131095 3224978 2935040

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 59411888 57969508 57879687 53766714 58079082 55452751 57519487
- grip/gg -j4: 22960365 25808773 21004092 22843802 21826514 21571877 22832572
- grip/gg default: 25301009 26311057 28969479 28925988 26077050 27812307 27439038
- rg: 7316449 7370311 7577236 6187079 8154792 7309579 6927839
- grep: 3542347 3397923 3346231 2715714 3499436 3334061 3275069

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 63984573 66295186 65925435 64464736 59078789 60759685 65500824
- grip/gg -j4 request (sequential fallback): 64237700 67333094 69469882 65461593 63945591 55988765 70121660
- rg: 7070862 7045592 7349641 8755688 7255818 7410942 6945829
- grep: 4172353 3566997 3567398 3916687 2927120 3186957 3201197

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `1e2c21a`; current source: `1e2c21a plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 42.705 | 45.651 | +6.9% | 50.449 | 53.418 | +5.9% | 58.754 | 63.033 | +7.3% |
| 2 | 51.194 | 43.165 | -15.7% | 62.527 | 51.566 | -17.5% | 72.321 | 61.974 | -14.3% |
| 3 | 47.817 | 46.043 | -3.7% | 57.251 | 55.013 | -3.9% | 72.181 | 68.385 | -5.3% |
| Median of rounds | 47.817 | 45.651 | -4.5% | 57.251 | 53.418 | -6.7% | 72.181 | 63.033 | -12.7% |

Across the three-round medians, current-vs-baseline changes were -4.5% fixed, -6.7% regex, and -12.7% context; positive values are slower and remain optimization targets. Ignore walking changed +3.4%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `1e2c21a` | 75.135 | 65.036–81.491 |
| Goose working tree | 77.718 | 68.701–82.169 |
| ripgrep | 21.957 | 17.596–23.015 |

The Goose working-tree change versus baseline was +3.4%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

## Earlier performance follow-ups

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
