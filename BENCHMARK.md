# grip/gg search benchmark

Measured: 2026-12-17 13:21 +08
Source commit: ced4ddd
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and one-line-context matching. The fixed pattern was
needle; the regex was needle|target-[0-9]{2}. Context mode used `-C 1` with the fixed pattern.
The corpus has 24 files, each with 25000 lines
(600000 lines total), and 11990520 bytes on disk.
Fixed search matched 5928 lines; regex search matched 8304
lines; context output contained 23711 lines, including group
separators. Outputs were sorted and compared byte-for-byte before timing. One
warm-up run preceded 7 measured runs per tool. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg | 36.663 | 36.069–39.352 | 311.9 |
| Fixed string: rg | 6.762 | 6.364–7.967 | 1691.0 |
| Fixed string: GNU grep | 3.238 | 2.979–3.526 | 3531.4 |
| Regex: grip/gg | 46.177 | 45.081–46.741 | 247.6 |
| Regex: rg | 7.096 | 6.797–8.030 | 1611.6 |
| Regex: GNU grep | 3.409 | 2.933–3.817 | 3354.7 |
| Context (-C 1): grip/gg | 52.766 | 51.608–58.707 | 216.7 |
| Context (-C 1): rg | 7.114 | 6.881–7.984 | 1607.4 |
| Context (-C 1): GNU grep | 3.372 | 2.838–3.454 | 3391.0 |

For fixed-string search, grip/gg was 5.42x the rg median and 11.32x
the GNU grep median. For regex search, it was 6.51x the rg median and
13.55x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation. For `-C 1` context search, it was
7.42x the rg median and 15.65x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg: 39352021 37064039 36068881 36828892 36105283 36163675 36662618
- rg: 7420682 6762474 6744494 6414335 7967036 6364264 6836756
- grep: 3240738 3421373 3238149 3132545 2979311 3199387 3525766

Raw regex samples in nanoseconds (run order):

- grip/gg: 45864868 46328971 45917600 45080567 46176597 46741452 46357391
- rg: 6926028 7752841 6796825 7619547 8029629 7021031 7095533
- grep: 3702521 3274360 3525766 2933460 3408703 3248359 3816604

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg: 58707348 51608445 51824480 51861811 53592979 53273980 52766257
- rg: 6971100 7983957 7923785 7114083 6973469 7264188 6881387
- grep: 3122346 3432193 3453824 3116485 3372152 3373262 2838097

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `c391703`; current source: `ced4ddd`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 36.743 | 37.399 | +1.8% | 44.320 | 45.470 | +2.6% | 52.254 | 52.581 | +0.6% |
| 2 | 35.463 | 36.424 | +2.7% | 43.668 | 45.862 | +5.0% | 51.583 | 52.373 | +1.5% |
| 3 | 35.392 | 36.663 | +3.6% | 43.716 | 46.177 | +5.6% | 50.562 | 52.766 | +4.4% |
| Median of rounds | 35.463 | 36.663 | +3.4% | 43.716 | 45.862 | +4.9% | 51.583 | 52.581 | +1.9% |

Across the three-round medians, current-vs-baseline changes were +3.4% fixed, +4.9% regex, and +1.9% context; positive values are slower and remain optimization targets. Ignore walking changed -2.8%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `c391703` | 65.450 | 63.484–65.824 |
| Goose working tree | 63.628 | 62.499–65.962 |
| ripgrep | 19.025 | 18.486–19.364 |

The Goose working-tree change versus baseline was -2.8%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
