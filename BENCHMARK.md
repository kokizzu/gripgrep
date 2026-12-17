# grip/gg search benchmark

Measured: 2026-12-17 23:02 +08
Source commit: 2f8e7d4 plus parallel-search implementation, implicit-path fix, and shared-flag cleanup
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
| Fixed string: grip/gg -j1 | 47.280 | 36.347–50.437 | 241.9 |
| Fixed string: grip/gg -j4 | 20.569 | 18.020–21.545 | 555.9 |
| Fixed string: grip/gg default (-j12) | 27.369 | 24.528–32.184 | 417.8 |
| Fixed string: rg | 8.212 | 6.414–9.267 | 1392.4 |
| Fixed string: GNU grep | 3.672 | 2.970–4.171 | 3113.8 |
| Regex: grip/gg -j1 | 57.882 | 48.015–62.203 | 197.6 |
| Regex: grip/gg -j4 | 24.917 | 21.188–27.480 | 458.9 |
| Regex: grip/gg default (-j12) | 33.958 | 26.848–40.246 | 336.7 |
| Regex: rg | 8.480 | 6.677–9.063 | 1348.5 |
| Regex: GNU grep | 3.544 | 3.201–4.294 | 3226.5 |
| Context (-C 1): grip/gg -j1 | 58.925 | 55.490–67.448 | 194.1 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 64.757 | 56.693–66.828 | 176.6 |
| Context (-C 1): rg | 8.689 | 7.189–12.339 | 1316.0 |
| Context (-C 1): GNU grep | 3.653 | 2.989–4.230 | 3130.7 |

The `-j1` / `-j4` median-time ratio was 2.30x for fixed
search and 2.32x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.50x the
rg median and 5.60x the GNU grep median. Regex search took
2.94x the rg median and 7.03x the GNU grep median.
The automatic `-j12` median was 1.33x
the `-j4` median for fixed search and
1.36x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 7.45x
the rg median and 17.73x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 39511050 49800490 47280171 47293552 36347195 39537102 50436827
- grip/gg -j4: 20569258 21335289 21018850 21544594 20525146 19182990 18020048
- grip/gg default: 28565364 27250988 32183722 24527754 28676508 24701279 27369352
- rg: 9006844 7756240 8212392 9267441 6413733 8003727 8971793
- grep: 3135725 3890005 4171293 3247538 3675450 2970111 3672330

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 59369019 57881779 57163429 57275722 48015171 60782398 62203476
- grip/gg -j4: 27480455 27147406 25854210 22188721 24916905 21188444 24105433
- grip/gg default: 36616252 34099914 40245851 26847547 32123710 27713361 33957680
- rg: 9063105 8779638 8544412 8479520 6676921 6741842 8178022
- grep: 3544116 3761712 3619029 3218068 3201236 3543116 4294007

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 62537195 65795373 67448278 55490444 58925107 56192793 57581131
- grip/gg -j4 request (sequential fallback): 56692937 66827712 64756515 64979001 64986651 57108418 59877623
- rg: 8983934 8688976 11406319 7209795 7827942 7188675 12339014
- grep: 3652560 4061420 4091571 4230395 2989061 3131485 3297329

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
