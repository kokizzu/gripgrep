# grip/gg search benchmark

Measured: 2026-12-16 01:04 +08
Source commit: working tree based on 3c85b7c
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
| Fixed string: grip/gg | 34.959 | 33.870–37.310 | 327.1 |
| Fixed string: rg | 7.817 | 6.989–8.440 | 1462.8 |
| Fixed string: GNU grep | 3.463 | 3.270–3.719 | 3301.7 |
| Regex: grip/gg | 41.693 | 41.342–44.355 | 274.3 |
| Regex: rg | 7.592 | 6.821–8.349 | 1506.3 |
| Regex: GNU grep | 3.377 | 3.140–3.434 | 3386.3 |

For fixed-string search, grip/gg was 4.47x the rg median and 10.09x
the GNU grep median. For regex search, it was 5.49x the rg median and
12.35x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 37310092 35125684 34958799 34666660 35144663 33870249 34556738
- rg: 7817092 8439948 6989370 7214705 7965676 7713119 8005977
- grep: 3269649 3527596 3463394 3581388 3355331 3719411 3335140

Raw regex samples in nanoseconds (run order):

- grip/gg: 41693372 41657450 41661461 41341972 42178194 42701519 44354814
- rg: 7472253 7591586 7634647 8099909 8349116 6820895 7558695
- grep: 3433563 3139575 3215337 3376841 3380012 3203027 3384802

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: 3c85b7c. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 34.574 | 34.840 | +0.8% | 41.019 | 41.810 | +1.9% |
| 2 | 34.744 | 34.875 | +0.4% | 41.212 | 42.045 | +2.0% |
| 3 | 36.415 | 34.959 | -4.0% | 40.355 | 41.693 | +3.3% |
| Median of rounds | 34.744 | 34.875 | +0.4% | 41.019 | 41.810 | +1.9% |

Scanning for NUL bytes beyond the initial buffer is intentional compatibility work: ripgrep detects binary content throughout a file. The measured text-search impact is shown above; this synthetic corpus contains no NUL bytes and does not isolate binary-file performance.
