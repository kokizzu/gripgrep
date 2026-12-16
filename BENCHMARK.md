# grip/gg search benchmark

Measured: 2026-12-16 21:45 +08
Source commit: working tree based on c391703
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
| Fixed string: grip/gg | 35.870 | 35.189–38.304 | 318.8 |
| Fixed string: rg | 6.991 | 6.309–7.982 | 1635.7 |
| Fixed string: GNU grep | 3.229 | 2.905–3.430 | 3541.1 |
| Regex: grip/gg | 43.419 | 42.572–44.376 | 263.4 |
| Regex: rg | 8.045 | 6.798–8.218 | 1421.3 |
| Regex: GNU grep | 3.188 | 3.058–3.468 | 3586.7 |

For fixed-string search, grip/gg was 5.13x the rg median and 11.11x
the GNU grep median. For regex search, it was 5.40x the rg median and
13.62x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 36805576 35188803 35396468 35870371 35274514 38304187 36331764
- rg: 6990930 6309181 7648767 7530314 6450475 7982376 6415234
- grep: 2999771 3189857 3397742 3229197 3429813 3304279 2905219

Raw regex samples in nanoseconds (run order):

- grip/gg: 43606711 43419045 42572302 43072775 44376201 43602750 43165818
- rg: 8045317 7933595 8091639 6986529 8054428 6797994 8217612
- grep: 3058173 3154815 3171116 3188147 3467794 3300260 3237328

This report measures the default plain-text search path, not every ripgrep
feature. See README.md for the current compatibility differences.

## Comparison with pre-change Goose build

Baseline source commit: c391703. Each table value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 36.037 | 35.871 | -0.5% | 43.873 | 43.924 | +0.1% |
| 2 | 35.943 | 36.157 | +0.6% | 44.831 | 43.941 | -2.0% |
| 3 | 35.789 | 35.870 | +0.2% | 44.061 | 43.419 | -1.5% |
| Median of rounds | 35.943 | 35.871 | -0.2% | 44.061 | 43.924 | -0.3% |

The comparison uses default fixed-string and regex modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `c391703` | 65.881 | 63.925–67.197 |
| Goose working tree | 66.204 | 64.749–66.869 |
| ripgrep | 18.820 | 17.921–19.000 |

The Goose working-tree change versus baseline was +0.5%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string and regex search comparisons above.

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
