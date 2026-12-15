# grip/gg search benchmark

Measured: 2026-12-16 01:37 +08
Source commit: working tree based on 506a61a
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
| Fixed string: grip/gg | 34.639 | 34.229–35.133 | 330.1 |
| Fixed string: rg | 7.239 | 6.562–8.427 | 1579.7 |
| Fixed string: GNU grep | 3.236 | 3.129–3.775 | 3533.6 |
| Regex: grip/gg | 42.352 | 41.351–43.892 | 270.0 |
| Regex: rg | 7.293 | 6.944–8.620 | 1568.0 |
| Regex: GNU grep | 3.415 | 3.204–3.690 | 3348.7 |

For fixed-string search, grip/gg was 4.79x the rg median and 10.70x
the GNU grep median. For regex search, it was 5.81x the rg median and
12.40x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 34639490 34925508 34228940 34476435 34422574 35133293 35132773
- rg: 6686951 6562058 7923075 8158681 7238646 8427078 7200885
- grep: 3201097 3129445 3236067 3233848 3619718 3774932 3517235

Raw regex samples in nanoseconds (run order):

- grip/gg: 42068161 42351879 41351252 41920547 43835529 42412571 43892322
- rg: 6944358 7119333 7392321 7290298 7292948 7591246 8619584
- grep: 3414783 3466074 3456144 3303380 3320910 3690280 3204206

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: 506a61a. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 35.306 | 35.661 | +1.0% | 42.357 | 42.511 | +0.4% |
| 2 | 35.495 | 35.458 | -0.1% | 43.541 | 42.590 | -2.2% |
| 3 | 35.021 | 34.639 | -1.1% | 42.888 | 42.352 | -1.2% |
| Median of rounds | 35.306 | 35.458 | +0.4% | 42.888 | 42.511 | -0.9% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.
