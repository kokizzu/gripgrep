# grip/gg search benchmark

Measured: 2026-12-16 17:46 +08
Source commit: working tree based on 620e197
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
| Fixed string: grip/gg | 36.895 | 36.086–67.763 | 309.9 |
| Fixed string: rg | 8.226 | 7.210–12.595 | 1390.1 |
| Fixed string: GNU grep | 3.724 | 3.338–13.511 | 3070.2 |
| Regex: grip/gg | 44.858 | 44.098–45.733 | 254.9 |
| Regex: rg | 7.952 | 7.423–9.354 | 1438.0 |
| Regex: GNU grep | 3.603 | 3.223–4.220 | 3174.1 |

For fixed-string search, grip/gg was 4.49x the rg median and 9.91x
the GNU grep median. For regex search, it was 5.64x the rg median and
12.45x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 36086062 36856504 38737214 36371551 36894935 67762937 50362798
- rg: 7210405 8351455 7437520 7329338 8226042 9616649 12595329
- grep: 3337850 3724481 3788282 3870455 3628878 3361891 13511434

Raw regex samples in nanoseconds (run order):

- grip/gg: 44858259 45732892 45661051 44455818 45670161 44666104 44097599
- rg: 7484131 8797038 7519443 7423200 8520929 9354282 7951925
- grep: 3751751 3598117 3223097 3491524 3602647 4219513 3714450

This report measures the default plain-text search path, not every ripgrep
feature. See README.md for the current compatibility differences.

## Comparison with pre-change Goose build

Baseline source commit: 620e197. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 37.153 | 36.835 | -0.9% | 45.299 | 44.671 | -1.4% |
| 2 | 37.399 | 37.425 | +0.1% | 44.120 | 45.806 | +3.8% |
| 3 | 37.062 | 36.895 | -0.5% | 45.903 | 44.858 | -2.3% |
| Median of rounds | 37.153 | 36.895 | -0.7% | 45.299 | 44.858 | -1.0% |

The comparison uses default fixed-string and regex modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `620e197` | 67.488 | 65.716–71.421 |
| Goose working tree | 67.149 | 66.176–68.519 |
| ripgrep | 19.762 | 17.986–20.229 |

The Goose working-tree change versus baseline was -0.5%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string and regex search comparisons above.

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
