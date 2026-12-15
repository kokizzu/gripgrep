# grip/gg search benchmark

Measured: 2026-12-16 04:16 +08
Source commit: working tree based on ac8794b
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
| Fixed string: grip/gg | 34.936 | 33.529–37.312 | 327.3 |
| Fixed string: rg | 6.980 | 6.324–7.637 | 1638.3 |
| Fixed string: GNU grep | 3.450 | 2.844–3.704 | 3314.9 |
| Regex: grip/gg | 42.293 | 40.448–43.222 | 270.4 |
| Regex: rg | 7.356 | 7.074–8.475 | 1554.6 |
| Regex: GNU grep | 3.506 | 3.120–3.921 | 3261.8 |

For fixed-string search, grip/gg was 5.01x the rg median and 10.13x
the GNU grep median. For regex search, it was 5.75x the rg median and
12.06x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 34935638 37312033 35873223 33528800 34019333 34530087 35196815
- rg: 6730993 7637247 7217996 6979659 6443345 6323912 7594126
- grep: 3637668 3451903 3449613 3370112 3388732 3704111 2843667

Raw regex samples in nanoseconds (run order):

- grip/gg: 43222203 42293177 42956035 40447688 41082815 42423941 42279007
- rg: 7355690 7202235 8475300 8026828 7073662 7312768 7389851
- grep: 3429053 3921047 3657829 3254558 3505776 3718061 3120205

This port has partial ignore support; `.rgignore`, global Git excludes, and
some ignore syntax remain unimplemented. It also lacks parallel search, true
memory mapping, PCRE2, and other compatibility features. Treat these numbers as
a baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: ac8794b. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 35.555 | 35.027 | -1.5% | 45.912 | 42.233 | -8.0% |
| 2 | 35.511 | 34.831 | -1.9% | 44.212 | 42.551 | -3.8% |
| 3 | 36.090 | 34.936 | -3.2% | 44.603 | 42.293 | -5.2% |
| Median of rounds | 35.555 | 34.936 | -1.7% | 44.603 | 42.293 | -5.2% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.

## Earlier performance follow-ups

The `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0%
slower regex search versus `538c87b`; this remains unresolved. The subsequent
`.git/info/exclude` checkpoint measured 5.5% faster fixed search but 2.7%
slower regex search versus `e04a2d9`; the regex delta also remains an
optimization target.
