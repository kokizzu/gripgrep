# grip/gg search benchmark

Measured: 2026-12-16 04:49 +08
Source commit: working tree based on 9069806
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
| Fixed string: grip/gg | 36.957 | 36.640–38.655 | 309.4 |
| Fixed string: rg | 7.663 | 6.436–8.050 | 1492.2 |
| Fixed string: GNU grep | 3.546 | 3.187–3.703 | 3224.3 |
| Regex: grip/gg | 44.827 | 42.467–50.290 | 255.1 |
| Regex: rg | 7.966 | 7.298–8.344 | 1435.5 |
| Regex: GNU grep | 3.427 | 3.146–4.023 | 3336.3 |

For fixed-string search, grip/gg was 4.82x the rg median and 10.42x
the GNU grep median. For regex search, it was 5.63x the rg median and
13.08x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 37324472 36956592 36939142 36639574 38064103 36840769 38655418
- rg: 7663148 8049828 8028908 7153234 7025671 6436035 7703809
- grep: 3546476 3676919 3702751 3215757 3566166 3480054 3186617

Raw regex samples in nanoseconds (run order):

- grip/gg: 44396764 46006728 50290435 45092804 44827417 42467482 44502598
- rg: 8343967 7482183 7298468 7978026 7573456 8307536 7965786
- grep: 3427463 3375152 3919406 3399502 3624358 3145885 4022969

This port has partial ignore support; `.rgignore`, global Git excludes, and
some ignore syntax remain unimplemented. It also lacks parallel search, true
memory mapping, PCRE2, and many compatibility features. Treat these numbers as
a baseline for the implemented workloads only.

## Comparison with pre-change Goose build

Baseline source commit: 9069806. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 36.993 | 36.915 | -0.2% | 46.103 | 42.993 | -6.7% |
| 2 | 34.885 | 37.522 | +7.6% | 43.545 | 44.322 | +1.8% |
| 3 | 36.341 | 36.957 | +1.7% | 42.805 | 44.827 | +4.7% |
| Median of rounds | 36.341 | 36.957 | +1.7% | 43.545 | 44.322 | +1.8% |

The comparison uses default fixed-string and regex modes on generated plain text. It checks the default search path and does not measure capped-file throughput for `--max-bytes` or binary-input performance.

The medians are 1.7% slower for fixed search and 1.8% slower for regex search
than the pre-change Goose build. The change adds per-file BOM sniffing to the
default mode; this overhead is recorded for follow-up optimization.
This comparison was measured before a final decoder end-of-input guard was
added. A later rerun was excluded because a concurrent C++ build and Python
task were using CPU, which made the round-to-round timings unstable.

## Earlier performance follow-ups

The `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0%
slower regex search versus `538c87b`; this remains unresolved. The subsequent
`.git/info/exclude` checkpoint measured 5.5% faster fixed search but 2.7%
slower regex search versus `e04a2d9`; the regex delta also remains an
optimization target.
