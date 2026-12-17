# grip/gg search benchmark

Measured: 2026-12-18 00:40 +08
Source commit: 75ad100 plus uncommitted Goose source changes
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and one-line-context matching. The fixed pattern was
needle; the regex was needle|target-[0-9]{2}. Context mode used `-C 1` with the fixed pattern.
Goose was measured with `-j1`, `-j4`, and its default thread count
(12); ripgrep and GNU grep used their defaults. Context mode
requested both Goose thread counts, and debug output confirmed that context
search fell back to one thread.
The corpus has 24 files, each with 25000 lines
(600000 lines total), and 11990520 bytes on disk.
Fixed search matched 5928 lines; regex search matched 8304
lines; context output contained 23711 lines, including group
separators. Outputs were sorted and compared byte-for-byte before timing. One
warm-up run preceded 7 measured runs per tool/mode combination. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg -j1 | 41.779 | 39.384–47.085 | 273.7 |
| Fixed string: grip/gg -j4 | 20.457 | 18.531–24.810 | 559.0 |
| Fixed string: grip/gg default (-j12) | 26.985 | 24.001–31.303 | 423.8 |
| Fixed string: rg | 8.300 | 7.704–12.470 | 1377.6 |
| Fixed string: GNU grep | 3.695 | 3.249–3.982 | 3094.9 |
| Regex: grip/gg -j1 | 53.155 | 49.461–56.931 | 215.1 |
| Regex: grip/gg -j4 | 24.416 | 22.082–26.084 | 468.3 |
| Regex: grip/gg default (-j12) | 31.042 | 27.005–45.606 | 368.4 |
| Regex: rg | 8.303 | 8.037–18.585 | 1377.2 |
| Regex: GNU grep | 3.794 | 3.105–4.291 | 3013.8 |
| Context (-C 1): grip/gg -j1 | 58.633 | 54.492–62.202 | 195.0 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 55.542 | 52.827–58.828 | 205.9 |
| Context (-C 1): rg | 8.916 | 7.936–9.793 | 1282.5 |
| Context (-C 1): GNU grep | 3.651 | 2.876–4.397 | 3132.2 |

The `-j1` / `-j4` median-time ratio was 2.04x for fixed
search and 2.18x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.46x the
rg median and 5.54x the GNU grep median. Regex search took
2.94x the rg median and 6.44x the GNU grep median.
The automatic `-j12` median was 1.32x
the `-j4` median for fixed search and
1.27x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 6.23x
the rg median and 15.21x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 47084778 41779373 40243932 39477110 45347680 42059951 39384268
- grip/gg -j4: 21228476 20364132 22989673 24809903 20457035 18530622 19618462
- grip/gg default: 28042110 31302569 29278694 26668074 26985313 24000820 25788219
- rg: 7704349 12470388 7776111 8530521 8734667 8300405 8280734
- grep: 3783872 3792593 3694810 3982018 3472214 3286180 3249358

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 51306302 53350467 56930714 51337262 56186144 53155042 49461241
- grip/gg -j4: 26084458 24542366 24793122 23341073 24416242 22082399 22780588
- grip/gg default: 29350476 45605647 31041552 32912063 34095005 27005392 29879201
- rg: 9432806 18585054 8088410 9816146 8303415 8117280 8037348
- grep: 3565876 3877655 4291296 4197864 3105024 3255468 3794244

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 54492428 58633330 62202147 59568546 58916698 57486469 57405847
- grip/gg -j4 request (sequential fallback): 54382255 55925037 55541677 52827203 58828016 55179736 56720198
- rg: 9520218 8915982 9165469 8119480 8469420 7936335 9792885
- grep: 3383861 3650749 3858784 4397459 3474024 2875828 3883705

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `75ad100`; current source: `75ad100 plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 46.666 | 40.259 | -13.7% | 56.638 | 52.956 | -6.5% | 61.751 | 63.885 | +3.5% |
| 2 | 55.340 | 48.200 | -12.9% | 72.345 | 56.921 | -21.3% | 81.033 | 61.482 | -24.1% |
| 3 | 42.971 | 41.779 | -2.8% | 51.084 | 53.155 | +4.1% | 59.812 | 58.633 | -2.0% |
| Median of rounds | 46.666 | 41.779 | -10.5% | 56.638 | 53.155 | -6.1% | 61.751 | 61.482 | -0.4% |

Across the three-round medians, current-vs-baseline changes were -10.5% fixed, -6.1% regex, and -0.4% context; positive values are slower and remain optimization targets. Ignore walking changed -7.2%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `75ad100` | 72.262 | 61.295–74.987 |
| Goose working tree | 67.030 | 59.664–75.732 |
| ripgrep | 20.189 | 18.296–21.525 |

The Goose working-tree change versus baseline was -7.2%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
