# grip/gg search benchmark

Measured: 2026-12-18 07:11 +08
Source commit: 7a3201e plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 37.961 | 37.398–38.877 | 301.2 |
| Fixed string: grip/gg -j4 | 17.962 | 17.317–18.342 | 636.6 |
| Fixed string: grip/gg default (-j12) | 22.645 | 21.733–24.323 | 505.0 |
| Fixed string: rg | 7.230 | 6.349–7.843 | 1581.5 |
| Fixed string: GNU grep | 3.203 | 2.865–3.659 | 3570.6 |
| Regex: grip/gg -j1 | 47.764 | 47.507–49.455 | 239.4 |
| Regex: grip/gg -j4 | 22.399 | 21.766–23.538 | 510.5 |
| Regex: grip/gg default (-j12) | 26.150 | 23.684–27.407 | 437.3 |
| Regex: rg | 7.065 | 6.544–8.045 | 1618.5 |
| Regex: GNU grep | 3.275 | 3.055–3.685 | 3492.0 |
| Context (-C 1): grip/gg -j1 | 52.738 | 51.522–54.025 | 216.8 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 53.077 | 52.673–58.010 | 215.4 |
| Context (-C 1): rg | 7.330 | 6.738–8.040 | 1560.0 |
| Context (-C 1): GNU grep | 3.218 | 3.015–3.595 | 3553.1 |

The `-j1` / `-j4` median-time ratio was 2.11x for fixed
search and 2.13x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.48x the
rg median and 5.61x the GNU grep median. Regex search took
3.17x the rg median and 6.84x the GNU grep median.
The automatic `-j12` median was 1.26x
the `-j4` median for fixed search and
1.17x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 7.24x
the rg median and 16.49x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 37760784 37398443 38601937 37961469 37645660 38037042 38877114
- grip/gg -j4: 17729011 17962476 17316579 18341767 17814733 18150442 18064269
- grip/gg default: 22978633 21812171 21732819 21943565 22692405 22644994 24322880
- rg: 7393991 6458275 6348912 7843213 6702422 7603966 7230446
- grep: 3327630 3175616 2865177 3022092 3202587 3473074 3659479

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 48396562 47689413 47764435 48646309 47745544 47507178 49455400
- grip/gg -j4: 22938762 22192921 21766280 22399387 23538228 22374886 22803308
- grip/gg default: 26150429 26785386 23684082 24137694 27407323 26619252 26082567
- rg: 7685308 6658140 7065092 6543627 6856686 7196065 8045458
- grep: 3543906 3256488 3054913 3171486 3394622 3274639 3684550

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 52520023 54025065 51522397 52738389 53266264 52544514 53359796
- grip/gg -j4 request (sequential fallback): 52672658 58009592 52747190 55118194 52974426 53487510 53077019
- rg: 8040408 7095753 7068432 7329929 7533924 6737633 7816762
- grep: 3560777 3595117 3087284 3096414 3218328 3336781 3015452

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `7a3201e`; current source: `7a3201e plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 37.494 | 38.053 | +1.5% | 47.035 | 48.419 | +2.9% | 51.853 | 53.345 | +2.9% |
| 2 | 37.691 | 38.076 | +1.0% | 47.827 | 48.064 | +0.5% | 52.228 | 52.595 | +0.7% |
| 3 | 37.842 | 37.961 | +0.3% | 48.128 | 47.764 | -0.8% | 52.031 | 52.738 | +1.4% |
| Median of rounds | 37.691 | 38.053 | +1.0% | 47.827 | 48.064 | +0.5% | 52.031 | 52.738 | +1.4% |

Across the three-round medians, current-vs-baseline changes were +1.0% fixed, +0.5% regex, and +1.4% context; positive values are slower and remain optimization targets. Ignore walking changed -8.1%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `7a3201e` | 64.721 | 60.961–67.204 |
| Goose working tree | 59.496 | 57.273–64.786 |
| ripgrep | 18.857 | 17.212–19.972 |

The Goose working-tree change versus baseline was -8.1%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
