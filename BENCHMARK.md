# grip/gg search benchmark

Measured: 2026-12-16 20:45 +08
Source commit: working tree based on a1ac0ba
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
| Fixed string: grip/gg | 35.883 | 34.739–38.310 | 318.7 |
| Fixed string: rg | 6.961 | 6.580–7.692 | 1642.8 |
| Fixed string: GNU grep | 3.332 | 3.216–3.704 | 3431.9 |
| Regex: grip/gg | 43.687 | 42.792–44.211 | 261.7 |
| Regex: rg | 8.034 | 7.045–8.401 | 1423.3 |
| Regex: GNU grep | 3.473 | 2.926–3.891 | 3292.6 |

For fixed-string search, grip/gg was 5.16x the rg median and 10.77x
the GNU grep median. For regex search, it was 5.44x the rg median and
12.58x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 36498509 35433390 35882573 38309789 34738981 35777430 36002806
- rg: 6698821 6960568 7590296 6580039 7678628 7692489 6790034
- grep: 3703720 3685140 3216288 3302260 3456084 3331940 3256038

Raw regex samples in nanoseconds (run order):

- grip/gg: 44079564 42980304 43687044 44211158 43736625 42792470 42822950
- rg: 8034458 7044681 7641617 7340069 8312055 8401338 8167571
- grep: 3669579 3212027 3472934 2925589 3455083 3891186 3621428

This report measures the default plain-text search path, not every ripgrep
feature. See README.md for the current compatibility differences.

## Comparison with pre-change Goose build

Baseline source commit: a1ac0ba. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 35.297 | 35.997 | +2.0% | 43.273 | 44.640 | +3.2% |
| 2 | 39.631 | 37.462 | -5.5% | 49.376 | 44.175 | -10.5% |
| 3 | 35.504 | 35.883 | +1.1% | 44.365 | 43.687 | -1.5% |
| Median of rounds | 35.504 | 35.997 | +1.4% | 44.365 | 44.175 | -0.4% |

The comparison uses default fixed-string and regex modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `a1ac0ba` | 67.043 | 61.277–69.691 |
| Goose working tree | 66.918 | 62.150–70.649 |
| ripgrep | 19.499 | 17.203–20.151 |

The Goose working-tree change versus baseline was -0.2%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string and regex search comparisons above.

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
