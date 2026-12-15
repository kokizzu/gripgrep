# grip/gg search benchmark

Measured: 2026-12-16 01:55 +08
Source commit: working tree based on b0c9f40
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
| Fixed string: grip/gg | 34.599 | 33.480–36.787 | 330.5 |
| Fixed string: rg | 7.624 | 6.604–7.963 | 1499.9 |
| Fixed string: GNU grep | 3.457 | 3.241–3.711 | 3307.5 |
| Regex: grip/gg | 41.880 | 41.010–42.234 | 273.0 |
| Regex: rg | 7.304 | 6.710–8.228 | 1565.5 |
| Regex: GNU grep | 3.454 | 3.115–3.701 | 3310.8 |

For fixed-string search, grip/gg was 4.54x the rg median and 10.01x
the GNU grep median. For regex search, it was 5.73x the rg median and
12.13x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 35371090 36787339 33880629 33480179 33781417 34776164 34599459
- rg: 6633670 6633820 6603589 7624117 7963406 7810082 7679309
- grep: 3537856 3407463 3284779 3463794 3457274 3710801 3240627

Raw regex samples in nanoseconds (run order):

- grip/gg: 42042581 42234066 41010083 41998530 41157527 41879837 41321221
- rg: 8228254 6710482 7024960 6826175 7930456 7304388 7709459
- grep: 3701070 3128075 3585068 3209247 3114544 3453894 3637659

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: b0c9f40. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 35.286 | 34.693 | -1.7% | 43.002 | 42.720 | -0.7% |
| 2 | 34.470 | 34.251 | -0.6% | 41.729 | 41.769 | +0.1% |
| 3 | 34.991 | 34.599 | -1.1% | 42.248 | 41.880 | -0.9% |
| Median of rounds | 34.991 | 34.599 | -1.1% | 42.248 | 41.880 | -0.9% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.
