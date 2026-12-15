# grip/gg search benchmark

Measured: 2026-12-16 02:41 +08
Source commit: working tree based on 6d9ef09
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
| Fixed string: grip/gg | 36.491 | 34.340–41.389 | 313.4 |
| Fixed string: rg | 8.115 | 7.300–9.197 | 1409.2 |
| Fixed string: GNU grep | 3.708 | 3.378–4.251 | 3083.7 |
| Regex: grip/gg | 46.733 | 42.597–56.041 | 244.7 |
| Regex: rg | 7.800 | 7.371–10.648 | 1466.0 |
| Regex: GNU grep | 3.590 | 3.246–4.498 | 3185.1 |

For fixed-string search, grip/gg was 4.50x the rg median and 9.84x
the GNU grep median. For regex search, it was 5.99x the rg median and
13.02x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 41389283 36490800 40892269 34339932 34976770 35666098 39227574
- rg: 7577585 9197469 8686815 7299938 8110181 8114540 8782198
- grep: 4251496 4014429 3708250 3500285 3566047 3378461 3942927

Raw regex samples in nanoseconds (run order):

- grip/gg: 56041391 46732978 42596775 51539509 45025542 50224103 44194240
- rg: 8431519 8021508 7800072 10647879 7658178 7370510 7595796
- grep: 3373261 4070880 4497962 3590208 3253058 3245748 3796013

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: 6d9ef09. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 37.493 | 38.696 | +3.2% | 44.534 | 48.001 | +7.8% |
| 2 | 40.310 | 39.055 | -3.1% | 50.702 | 44.777 | -11.7% |
| 3 | 40.927 | 36.491 | -10.8% | 48.213 | 46.733 | -3.1% |
| Median of rounds | 40.310 | 38.696 | -4.0% | 48.213 | 46.733 | -3.1% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.
