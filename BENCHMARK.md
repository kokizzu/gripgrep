# grip/gg search benchmark

Measured: 2026-12-16 12:25 +08
Source commit: working tree based on 79a31ac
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
| Fixed string: grip/gg | 36.009 | 34.822–36.505 | 317.6 |
| Fixed string: rg | 6.988 | 6.266–7.461 | 1636.3 |
| Fixed string: GNU grep | 3.429 | 2.923–3.982 | 3334.5 |
| Regex: grip/gg | 43.742 | 42.923–44.352 | 261.4 |
| Regex: rg | 7.271 | 6.464–8.536 | 1572.7 |
| Regex: GNU grep | 3.252 | 3.008–3.465 | 3516.7 |

For fixed-string search, grip/gg was 5.15x the rg median and 10.50x
the GNU grep median. For regex search, it was 6.02x the rg median and
13.45x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 36008612 34944903 36124184 34822159 36223637 36504635 35178659
- rg: 6468346 7461443 7276028 7238858 6859617 6265990 6988341
- grep: 3507555 3400362 3502026 3300000 3429274 3982358 2923369

Raw regex samples in nanoseconds (run order):

- grip/gg: 43742373 42923190 43842035 44351619 44173384 43041383 43415754
- rg: 7942686 7270938 7165376 6463866 7640409 8536163 6843547
- grep: 3464744 3251638 3265009 3434464 3170436 3231909 3007822

This report measures the default plain-text search path, not every ripgrep
feature. See README.md for the current compatibility differences.

## Comparison with pre-change Goose build

Baseline source commit: 79a31ac. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 39.087 | 35.153 | -10.1% | 44.775 | 42.632 | -4.8% |
| 2 | 37.731 | 35.422 | -6.1% | 44.527 | 43.925 | -1.4% |
| 3 | 37.853 | 36.009 | -4.9% | 43.933 | 43.742 | -0.4% |
| Median of rounds | 37.853 | 35.422 | -6.4% | 44.527 | 43.742 | -1.8% |

The comparison uses default fixed-string and regex modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Earlier performance follow-ups

The `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0%
slower regex search versus `538c87b`; this remains unresolved. The subsequent
`.git/info/exclude` checkpoint measured 5.5% faster fixed search but 2.7%
slower regex search versus `e04a2d9`; the regex delta is an optimization target.
