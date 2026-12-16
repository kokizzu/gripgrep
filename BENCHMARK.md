# grip/gg search benchmark

Measured: 2026-12-16 18:43 +08
Source commit: working tree based on 1755b54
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
| Fixed string: grip/gg | 37.303 | 36.315–38.536 | 306.5 |
| Fixed string: rg | 7.418 | 6.658–9.300 | 1541.5 |
| Fixed string: GNU grep | 3.688 | 3.292–3.914 | 3100.3 |
| Regex: grip/gg | 46.764 | 44.118–48.620 | 244.5 |
| Regex: rg | 7.529 | 7.154–8.598 | 1518.9 |
| Regex: GNU grep | 3.545 | 3.301–4.018 | 3226.1 |

For fixed-string search, grip/gg was 5.03x the rg median and 10.11x
the GNU grep median. For regex search, it was 6.21x the rg median and
13.19x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 37302999 36983761 36993431 37553815 36315442 37327590 38535773
- rg: 6673900 9300152 7925855 7696358 6658340 7047301 7418320
- grep: 3291959 3688320 3913896 3791073 3803723 3673649 3642638

Raw regex samples in nanoseconds (run order):

- grip/gg: 44118464 47628208 46763626 46514148 47418052 48619915 44526974
- rg: 7392560 7500963 7528644 7154343 7697658 8175042 8597893
- grep: 3398132 3301279 3750062 3618268 4018309 3544586 3453954

This report measures the default plain-text search path, not every ripgrep
feature. See README.md for the current compatibility differences.

## Comparison with pre-change Goose build

Baseline source commit: 1755b54. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 36.486 | 36.421 | -0.2% | 43.560 | 44.527 | +2.2% |
| 2 | 36.093 | 36.900 | +2.2% | 44.139 | 44.731 | +1.3% |
| 3 | 36.329 | 37.303 | +2.7% | 44.947 | 46.764 | +4.0% |
| Median of rounds | 36.329 | 36.900 | +1.6% | 44.139 | 44.731 | +1.3% |

The comparison uses default fixed-string and regex modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `1755b54` | 67.176 | 65.746–78.299 |
| Goose working tree | 67.612 | 65.847–70.611 |
| ripgrep | 20.032 | 18.887–21.714 |

The Goose working-tree change versus baseline was +0.6%, with overlapping ranges and no reproducible ignore-walk regression. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string and regex search comparisons above.

## Earlier performance follow-ups

The `--no-require-git` checkpoint measured 6.5% slower fixed search and 3.0%
slower regex search versus `538c87b`; this remains unresolved. The subsequent
`.git/info/exclude` checkpoint measured 5.5% faster fixed search but 2.7%
slower regex search versus `e04a2d9`; the regex delta is an optimization target.

The first nested-repository boundary implementation checked marker paths for
every matching file and regressed ignore traversal by 26.2% (81.999 ms versus
64.978 ms on 5,000 ignored and 5,000 visible files). That approach was rejected.
Recording repository markers during directory discovery reduced the final
measurement to 67.149 ms versus 67.488 ms for the pre-change build (-0.5%); the
sample ranges overlap, so this is effectively unchanged performance.
