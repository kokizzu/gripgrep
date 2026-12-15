# grip/gg search benchmark

Measured: 2026-12-16 03:54 +08
Source commit: working tree based on e04a2d9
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
| Fixed string: grip/gg | 35.915 | 34.660–36.793 | 318.4 |
| Fixed string: rg | 7.481 | 7.167–8.980 | 1528.5 |
| Fixed string: GNU grep | 3.585 | 3.145–3.913 | 3190.0 |
| Regex: grip/gg | 44.590 | 43.270–46.535 | 256.5 |
| Regex: rg | 7.627 | 7.429–8.752 | 1499.2 |
| Regex: GNU grep | 3.567 | 3.111–3.858 | 3206.1 |

For fixed-string search, grip/gg was 4.80x the rg median and 10.02x
the GNU grep median. For regex search, it was 5.85x the rg median and
12.50x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 35914734 35785301 36235783 36353766 34660450 35837982 36792798
- rg: 8020907 7372440 7167495 8980083 7481073 7929895 7220846
- grep: 3556546 3584707 3145235 3695270 3771593 3912976 3471504

Raw regex samples in nanoseconds (run order):

- grip/gg: 43269853 43411308 44589510 44574839 46471680 45232318 46534732
- rg: 7496003 8362847 7428822 8751508 7627207 7873433 7597646
- grep: 3581288 3487845 3858124 3110684 3794743 3466574 3566687

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: e04a2d9. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 37.064 | 35.562 | -4.1% | 43.427 | 44.279 | +2.0% |
| 2 | 37.679 | 35.625 | -5.5% | 43.417 | 45.929 | +5.8% |
| 3 | 37.773 | 35.915 | -4.9% | 43.069 | 44.590 | +3.5% |
| Median of rounds | 37.679 | 35.625 | -5.5% | 43.417 | 44.590 | +2.7% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.

This checkpoint is 5.5% faster for fixed search and 2.7% slower for regex search at the median versus `e04a2d9`. Keep the regex delta visible as a follow-up optimization target; `.git/info/exclude` behavior is required for ripgrep compatibility.

The previous `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0% slower regex search versus `538c87b`; that recorded performance cost remains unresolved.
