# grip/gg search benchmark

Measured: 2026-12-16 02:31 +08
Source commit: working tree based on 07c88ec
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
| Fixed string: grip/gg | 38.294 | 31.931–38.906 | 298.6 |
| Fixed string: rg | 6.762 | 6.282–7.836 | 1691.0 |
| Fixed string: GNU grep | 3.265 | 2.920–3.627 | 3502.0 |
| Regex: grip/gg | 45.395 | 39.224–46.787 | 251.9 |
| Regex: rg | 7.163 | 6.292–10.386 | 1596.3 |
| Regex: GNU grep | 3.390 | 3.127–3.997 | 3373.3 |

For fixed-string search, grip/gg was 5.66x the rg median and 11.73x
the GNU grep median. For regex search, it was 6.34x the rg median and
13.39x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 38905995 38294019 38720461 37803196 38493725 31930506 37336143
- rg: 6537037 6762253 7665328 6805495 7836153 6281550 6400524
- grep: 3115214 3413773 3556236 3626719 3265329 3218318 2919830

Raw regex samples in nanoseconds (run order):

- grip/gg: 46676897 40455597 45892645 46786859 40825048 39223785 45395002
- rg: 7273367 7163345 10385942 6291901 7085773 6945579 7813332
- grep: 3248308 3568397 3816774 3126665 3996749 3170256 3389882

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: 07c88ec. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 38.197 | 37.761 | -1.1% | 46.882 | 42.712 | -8.9% |
| 2 | 38.010 | 38.235 | +0.6% | 45.886 | 46.480 | +1.3% |
| 3 | 38.090 | 38.294 | +0.5% | 45.609 | 45.395 | -0.5% |
| Median of rounds | 38.090 | 38.235 | +0.4% | 45.886 | 45.395 | -1.1% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.
