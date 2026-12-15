# grip/gg search benchmark

Measured: 2026-12-16 05:35 +08
Source commit: working tree based on 864dfaa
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
| Fixed string: grip/gg | 36.950 | 34.780–40.867 | 309.5 |
| Fixed string: rg | 7.324 | 6.912–8.161 | 1561.2 |
| Fixed string: GNU grep | 3.093 | 2.905–4.178 | 3697.4 |
| Regex: grip/gg | 43.472 | 41.063–49.955 | 263.0 |
| Regex: rg | 7.388 | 6.710–8.140 | 1547.7 |
| Regex: GNU grep | 3.251 | 2.779–3.632 | 3517.4 |

For fixed-string search, grip/gg was 5.04x the rg median and 11.95x
the GNU grep median. For regex search, it was 5.88x the rg median and
13.37x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 38829894 38956186 40866509 34974668 36950142 34779623 35772081
- rg: 6930928 7732140 7324419 6912098 6914307 8161071 7333289
- grep: 2904649 2934410 3369561 4177643 2922210 3092724 3428532

Raw regex samples in nanoseconds (run order):

- grip/gg: 41062774 46849601 43735507 49954615 41436985 43472460 43216502
- rg: 6980600 8140461 7388491 6927718 6709952 7554485 7415721
- grep: 3624518 3438344 3632178 2881959 2778716 3251029 3166836

This report measures the default plain-text search path, not every ripgrep
feature. See README.md for the current compatibility differences.

## Comparison with pre-change Goose build

Baseline source commit: 864dfaa. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 34.611 | 38.286 | +10.6% | 42.904 | 45.896 | +7.0% |
| 2 | 38.529 | 36.897 | -4.2% | 46.238 | 43.302 | -6.3% |
| 3 | 38.462 | 36.950 | -3.9% | 45.577 | 43.472 | -4.6% |
| Median of rounds | 38.462 | 36.950 | -3.9% | 45.577 | 43.472 | -4.6% |

The comparison uses default fixed-string and regex modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Earlier performance follow-ups

The `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0%
slower regex search versus `538c87b`; this remains unresolved. The subsequent
`.git/info/exclude` checkpoint measured 5.5% faster fixed search but 2.7%
slower regex search versus `e04a2d9`; the regex delta is an optimization target.
