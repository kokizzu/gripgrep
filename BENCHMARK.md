# grip/gg search benchmark

Measured: 2026-12-16 03:43 +08
Source commit: working tree based on 538c87b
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
| Fixed string: grip/gg | 40.331 | 34.327–41.546 | 283.5 |
| Fixed string: rg | 7.514 | 6.923–8.259 | 1521.8 |
| Fixed string: GNU grep | 3.488 | 3.116–3.689 | 3278.0 |
| Regex: grip/gg | 45.647 | 41.226–51.213 | 250.5 |
| Regex: rg | 7.029 | 6.734–7.605 | 1626.9 |
| Regex: GNU grep | 3.283 | 3.118–3.806 | 3482.6 |

For fixed-string search, grip/gg was 5.37x the rg median and 11.56x
the GNU grep median. For regex search, it was 6.49x the rg median and
13.90x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 40330504 40560840 41546468 38625428 34327131 40998533 40240192
- rg: 7771280 6922818 7181605 8258754 8028578 7046982 7513924
- grep: 3229897 3584648 3116395 3150176 3688840 3645739 3488394

Raw regex samples in nanoseconds (run order):

- grip/gg: 51212539 41225518 42270187 42270827 45647028 46237975 47773646
- rg: 6938558 6733603 6819145 7073862 7605086 7028621 7166785
- grep: 3118024 3806413 3309600 3219407 3241767 3283449 3561986

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: 538c87b. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 36.217 | 37.148 | +2.6% | 42.045 | 43.669 | +3.9% |
| 2 | 35.059 | 37.343 | +6.5% | 42.405 | 42.999 | +1.4% |
| 3 | 34.444 | 40.331 | +17.1% | 42.881 | 45.647 | +6.5% |
| Median of rounds | 35.059 | 37.343 | +6.5% | 42.405 | 43.669 | +3.0% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.

The working-tree change measures 6.5% slower fixed search and 3.0% slower regex search at the median versus `538c87b`. The generated corpus contains no ignore files, so ignore-file traversal does not explain this cost. The flag was kept to preserve ripgrep's CLI behavior; this measured regression remains a follow-up optimization target.
