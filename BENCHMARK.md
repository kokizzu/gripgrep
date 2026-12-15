# grip/gg search benchmark

Measured: 2026-12-16 01:21 +08
Source commit: working tree based on 99d67d6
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
| Fixed string: grip/gg | 35.042 | 34.233–36.083 | 326.3 |
| Fixed string: rg | 7.346 | 6.380–7.746 | 1556.7 |
| Fixed string: GNU grep | 3.292 | 3.022–4.131 | 3474.0 |
| Regex: grip/gg | 42.747 | 41.797–43.813 | 267.5 |
| Regex: rg | 7.514 | 6.982–8.392 | 1521.8 |
| Regex: GNU grep | 3.431 | 3.113–3.990 | 3333.2 |

For fixed-string search, grip/gg was 4.77x the rg median and 10.65x
the GNU grep median. For regex search, it was 5.69x the rg median and
12.46x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 34328222 35950275 35858303 35041521 34233429 36082729 34849535
- rg: 6379813 7345879 7686339 6713852 7661538 7745690 6577608
- grep: 3367161 3077064 3135656 3291630 4131473 3021912 3298120

Raw regex samples in nanoseconds (run order):

- grip/gg: 42198315 42973856 43812559 43466730 42746660 41993239 41797334
- rg: 6981859 7514364 8392278 7012401 7626417 7863694 7203595
- grep: 3558487 3112905 3421443 3989588 3903466 3395232 3430604

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: 99d67d6. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 37.055 | 34.744 | -6.2% | 42.662 | 42.433 | -0.5% |
| 2 | 34.878 | 35.340 | +1.3% | 42.346 | 42.959 | +1.4% |
| 3 | 35.386 | 35.042 | -1.0% | 43.577 | 42.747 | -1.9% |
| Median of rounds | 35.386 | 35.042 | -1.0% | 42.662 | 42.747 | +0.2% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.
