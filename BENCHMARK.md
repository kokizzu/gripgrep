# grip/gg search benchmark

Measured: 2026-12-19 09:37 +08
Source commit: 8434149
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
| Fixed string: grip/gg -j1 | 41.100 | 40.701–41.699 | 278.2 |
| Fixed string: grip/gg -j4 | 18.214 | 17.732–19.424 | 627.8 |
| Fixed string: grip/gg default (-j12) | 23.252 | 21.878–24.096 | 491.8 |
| Fixed string: rg | 7.166 | 6.105–7.499 | 1595.7 |
| Fixed string: GNU grep | 2.958 | 2.859–3.476 | 3865.9 |
| Regex: grip/gg -j1 | 49.770 | 49.410–50.919 | 229.8 |
| Regex: grip/gg -j4 | 20.813 | 19.865–21.289 | 549.4 |
| Regex: grip/gg default (-j12) | 25.451 | 24.284–25.974 | 449.3 |
| Regex: rg | 6.579 | 6.227–7.944 | 1738.0 |
| Regex: GNU grep | 3.154 | 2.745–3.502 | 3626.0 |
| Context (-C 1): grip/gg -j1 | 57.649 | 56.011–59.819 | 198.4 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 57.866 | 56.892–58.744 | 197.6 |
| Context (-C 1): rg | 6.918 | 6.498–7.641 | 1653.0 |
| Context (-C 1): GNU grep | 3.261 | 3.003–3.476 | 3506.6 |

The `-j1` / `-j4` median-time ratio was 2.26x for fixed
search and 2.39x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.54x the
rg median and 6.16x the GNU grep median. Regex search took
3.16x the rg median and 6.60x the GNU grep median.
The automatic `-j12` median was 1.28x
the `-j4` median for fixed search and
1.22x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 8.37x
the rg median and 17.74x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 41074876 40700866 40853930 41099567 41699303 41259582 41259921
- grip/gg -j4: 18399939 18200514 19375267 18214165 17731641 17961778 19424328
- grip/gg default: 23251742 22460510 22689756 24024973 21878444 23979592 24095535
- rg: 7369560 7166124 6483956 6428975 6104706 7240607 7499113
- grep: 2957920 2986741 3271899 2858708 3476424 2957801 2881968

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 49769552 49410172 50919033 49472555 49768142 50011329 49998239
- grip/gg -j4: 21288888 20673352 20812595 20717023 21199996 19865190 20897998
- grip/gg default: 25974015 24283809 25663078 24690871 25450592 25567345 24381353
- rg: 6579308 6665311 6227359 6328642 7944276 6440835 7590506
- grep: 2959110 3382412 2855187 3153616 3204007 3501825 2744764

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 56011471 58148690 59818785 57307937 57583434 57758889 57648927
- grip/gg -j4 request (sequential fallback): 57866383 58744026 56891566 58152760 58256343 57654566 57190414
- rg: 6917588 6711312 6891867 7057592 6949649 6498026 7641217
- grep: 3261009 3003392 3476084 3231488 3327381 3456944 3186636

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Historical comparison with earlier Goose build

This comparison was measured at 2026-12-19 08:22, before the current benchmark
above. Baseline source commit: `66113e9`; measured working-tree source:
`66113e9` plus uncommitted Goose source changes. Each value is the median of
seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 41.305 | 40.904 | -1.0% | 51.298 | 49.982 | -2.6% | 58.176 | 57.908 | -0.5% |
| 2 | 45.748 | 44.772 | -2.1% | 56.029 | 50.912 | -9.1% | 63.725 | 63.275 | -0.7% |
| 3 | 41.008 | 41.549 | +1.3% | 48.090 | 49.920 | +3.8% | 63.677 | 57.805 | -9.2% |
| Median of rounds | 41.305 | 41.549 | +0.6% | 51.298 | 49.982 | -2.6% | 63.677 | 57.908 | -9.1% |

Across the three-round medians, current-vs-baseline changes were +0.6% fixed, -2.6% regex, and -9.1% context; positive values are slower and remain optimization targets. Ignore walking changed +0.6%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Historical ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `66113e9` | 68.022 | 61.087–69.527 |
| Goose working tree | 68.411 | 60.236–70.939 |
| ripgrep | 19.103 | 17.938–19.792 |

The Goose working-tree change versus baseline was +0.6%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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

A case-sensitive fixed-search experiment using Goose's built-in `find` was not
retained. In a three-round comparison against `cfba772`, fixed-search medians
were 47.229 ms for the baseline and 55.269 ms for the experiment (+17.0%). The
round deltas ranged from 2.6% faster to 21.2% slower. Regex (+9.7%), context
(+11.2%), and ignore walking (+4.2%) also moved slower, while concurrent
`llama-server` CPU use varied substantially (75% sampled before the run and
1,279% after). The run therefore showed no reliable improvement; the trial
source change was removed rather than accepted on these measurements.

The 2026-12-18 line-terminator validation comparison against `b7b1381` measured
regex +2.8%, fixed +3.1%, context -1.8%, and ignore walking -5.0%. The new check
runs only for the default regex engine, and fixed-string mode returns before it;
the similar fixed-search change indicates host/run variation. This result does
not establish a code-specific slowdown. Keep the regex delta as a monitoring
point for future benchmark runs.
