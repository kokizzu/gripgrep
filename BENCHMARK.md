# grip/gg search benchmark

Measured: 2026-12-16 04:28 +08
Source commit: working tree based on dc6c5d8
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string and
regular-expression matching. The fixed pattern was needle; the regex was
needle|target-[0-9]{2}. The corpus has 24 files, each with 25000 lines
(600000 lines total), and 11990520 bytes on disk.
Fixed search matched 5928 lines; regex search matched 8304
lines. Outputs were sorted and compared byte-for-byte before timing. One warm-up
run preceded 7 measured runs per tool. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg | 34.782 | 34.095–36.295 | 328.8 |
| Fixed string: rg | 7.418 | 6.157–7.845 | 1541.5 |
| Fixed string: GNU grep | 3.385 | 3.254–3.660 | 3378.0 |
| Regex: grip/gg | 42.014 | 41.284–43.207 | 272.2 |
| Regex: rg | 7.057 | 6.558–7.935 | 1620.5 |
| Regex: GNU grep | 3.355 | 3.195–3.473 | 3408.4 |

For fixed-string search, grip/gg was 4.69x the rg median and 10.27x
the GNU grep median. For regex search, it was 5.95x the rg median and
12.52x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 34502426 36294964 34667180 34781744 34094855 35541964 35792071
- rg: 7595426 7845263 6682431 6157257 7418001 7063712 7631667
- grep: 3585927 3530766 3253789 3375902 3385152 3659639 3307740

Raw regex samples in nanoseconds (run order):

- grip/gg: 42014080 43163421 41481456 42002610 42415370 41283510 43207073
- rg: 7056682 7120623 7934545 6558388 7242647 6955799 6855896
- grep: 3472514 3400812 3351361 3354961 3469074 3213527 3194617

This port has partial ignore support; `.rgignore`, global Git excludes, and
some ignore syntax remain unimplemented. It also lacks parallel search, true
memory mapping, PCRE2, and other compatibility features. Treat these numbers as
a baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: dc6c5d8. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 35.000 | 35.117 | +0.3% | 41.748 | 42.390 | +1.5% |
| 2 | 35.673 | 35.449 | -0.6% | 42.150 | 42.206 | +0.1% |
| 3 | 35.459 | 34.782 | -1.9% | 42.378 | 42.014 | -0.9% |
| Median of rounds | 35.459 | 35.117 | -1.0% | 42.150 | 42.206 | +0.1% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.

## Earlier performance follow-ups

The `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0%
slower regex search versus `538c87b`; this remains unresolved. The subsequent
`.git/info/exclude` checkpoint measured 5.5% faster fixed search but 2.7%
slower regex search versus `e04a2d9`; the regex delta also remains an
optimization target.
