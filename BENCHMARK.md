# grip/gg search benchmark

Measured: 2026-12-19 18:25 +08
Source commit: 240173f plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 20.648 | 19.034–21.611 | 553.8 |
| Fixed string: grip/gg -j4 | 14.694 | 14.158–16.261 | 778.2 |
| Fixed string: grip/gg default (-j4) | 15.354 | 13.793–16.822 | 744.8 |
| Fixed string: rg | 7.382 | 6.458–7.915 | 1549.1 |
| Fixed string: GNU grep | 3.058 | 2.814–3.967 | 3738.9 |
| Regex: grip/gg -j1 | 40.646 | 35.399–43.782 | 281.3 |
| Regex: grip/gg -j4 | 20.709 | 19.494–21.025 | 552.2 |
| Regex: grip/gg default (-j4) | 20.531 | 18.948–22.173 | 557.0 |
| Regex: rg | 7.484 | 6.781–8.144 | 1527.9 |
| Regex: GNU grep | 3.250 | 2.742–3.430 | 3518.4 |
| Context (-C 1): grip/gg -j1 | 29.531 | 28.668–31.120 | 387.2 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 28.641 | 25.726–29.527 | 399.2 |
| Context (-C 1): rg | 7.318 | 6.867–7.665 | 1562.7 |
| Context (-C 1): GNU grep | 3.113 | 2.976–3.810 | 3673.0 |

The `-j1` / `-j4` median-time ratio was 1.41x for fixed
search and 1.96x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 1.99x the
rg median and 4.80x the GNU grep median. Regex search took
2.77x the rg median and 6.37x the GNU grep median.
The automatic `-j4` median was 1.04x
the `-j4` median for fixed search and
0.99x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 3.91x
the rg median and 9.20x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 19033938 20648002 21259939 21505726 19579483 21611468 20366404
- grip/gg -j4: 14797292 14592147 14693880 15164293 16261263 14596707 14157725
- grip/gg default: 13792865 15208254 15353628 16822468 15940634 15523782 14825283
- rg: 7107014 6525108 6458405 7897465 7914745 7386201 7381641
- grep: 3967078 2814326 3058413 3401453 3017573 2998451 3184167

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 41888990 40646326 39682640 37252544 35398963 40768079 43782312
- grip/gg -j4: 20440616 20722444 19494291 20394065 20708504 21006712 21024953
- grip/gg default: 18948316 19407518 20530879 22150423 21553347 19879201 22173333
- rg: 7607657 6823926 7484374 6836826 8143581 6781094 8141582
- grep: 2912100 3250068 3349531 3430324 3027732 3275589 2741994

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 29607626 28668041 29567135 31119827 29194214 29530534 29015390
- grip/gg -j4 request (sequential fallback): 25725960 25784802 28641499 27675393 29527444 29269026 28682401
- rg: 6867467 7052552 7664869 7317730 7598997 7346830 6878077
- grep: 2994462 3327810 3045823 3113245 2975501 3809583 3251048

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `240173f`; current source: `240173f plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 43.123 | 19.761 | -54.2% | 52.832 | 40.043 | -24.2% | 57.867 | 29.525 | -49.0% |
| 2 | 44.047 | 19.552 | -55.6% | 51.739 | 40.130 | -22.4% | 58.299 | 28.639 | -50.9% |
| 3 | 42.863 | 20.648 | -51.8% | 55.454 | 40.646 | -26.7% | 61.182 | 29.531 | -51.7% |
| Median of rounds | 43.123 | 19.761 | -54.2% | 52.832 | 40.130 | -24.0% | 58.299 | 29.525 | -49.4% |

Across the three-round medians, current-vs-baseline changes were -54.2% fixed, -24.0% regex, and -49.4% context; positive values are slower and remain optimization targets. Ignore walking changed +2.6%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `240173f` | 67.265 | 60.957–72.288 |
| Goose working tree | 69.016 | 61.049–72.025 |
| ripgrep | 19.935 | 17.466–20.654 |

The Goose working-tree change versus baseline was +2.6%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
