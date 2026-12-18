# grip/gg search benchmark

Measured: 2026-12-19 03:51 +08
Source commit: b2ae68b plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 40.109 | 39.219–48.171 | 285.1 |
| Fixed string: grip/gg -j4 | 18.815 | 17.809–19.382 | 607.8 |
| Fixed string: grip/gg default (-j12) | 22.836 | 21.787–23.667 | 500.7 |
| Fixed string: rg | 7.742 | 6.105–8.142 | 1477.1 |
| Fixed string: GNU grep | 3.211 | 2.759–3.569 | 3561.2 |
| Regex: grip/gg -j1 | 48.685 | 47.907–55.237 | 234.9 |
| Regex: grip/gg -j4 | 21.791 | 20.677–22.550 | 524.8 |
| Regex: grip/gg default (-j12) | 25.347 | 24.571–27.276 | 451.1 |
| Regex: rg | 7.381 | 6.717–8.096 | 1549.3 |
| Regex: GNU grep | 3.111 | 2.982–3.869 | 3675.2 |
| Context (-C 1): grip/gg -j1 | 58.839 | 56.087–62.199 | 194.3 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 57.434 | 56.556–59.723 | 199.1 |
| Context (-C 1): rg | 6.875 | 6.755–8.147 | 1663.2 |
| Context (-C 1): GNU grep | 2.983 | 2.847–3.720 | 3832.8 |

The `-j1` / `-j4` median-time ratio was 2.13x for fixed
search and 2.23x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.43x the
rg median and 5.86x the GNU grep median. Regex search took
2.95x the rg median and 7.00x the GNU grep median.
The automatic `-j12` median was 1.21x
the `-j4` median for fixed search and
1.16x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 8.35x
the rg median and 19.25x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 39868272 40108629 40127291 39530313 39218776 40726206 48171209
- grip/gg -j4: 18993626 19381576 17808544 18814721 18867543 18408970 17874266
- grip/gg default: 23667033 21786622 22816450 22835910 22289346 23382665 23641992
- rg: 7867663 7741780 6892847 8141981 6427254 6105416 8070720
- grep: 2758585 3211007 2937579 3568817 3122075 3323101 3569297

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 48992621 48014994 48685393 47907091 49618568 48046585 55236591
- grip/gg -j4: 22549803 21243887 22358597 21956896 21312689 21791022 20676822
- grip/gg default: 27276211 24697471 25293767 24570677 25551464 25347388 25453351
- rg: 6771444 8036189 6717152 7380780 8032609 8096080 7158655
- grep: 2981562 3484624 3274719 3111424 3063493 3096904 3868765

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 61113240 60676288 57351698 56087483 56802253 58838528 62198900
- grip/gg -j4 request (sequential fallback): 56555916 57233874 57064170 58542891 57433510 59723002 57441931
- rg: 6875437 6862987 8146712 6755444 7790531 7878555 6801225
- grep: 2911159 3204337 2860258 2983461 2847468 3719600 3043863

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `b2ae68b`; current source: `b2ae68b plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 38.373 | 42.225 | +10.0% | 47.845 | 48.891 | +2.2% | 53.671 | 57.840 | +7.8% |
| 2 | 42.709 | 41.440 | -3.0% | 47.859 | 53.013 | +10.8% | 58.321 | 60.243 | +3.3% |
| 3 | 41.396 | 40.109 | -3.1% | 50.913 | 48.685 | -4.4% | 56.934 | 58.839 | +3.3% |
| Median of rounds | 41.396 | 41.440 | +0.1% | 47.859 | 48.891 | +2.2% | 56.934 | 58.839 | +3.3% |

Across the three-round medians, current-vs-baseline changes were +0.1% fixed, +2.2% regex, and +3.3% context; positive values are slower and remain optimization targets. Ignore walking changed +4.5%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `b2ae68b` | 68.005 | 61.972–70.659 |
| Goose working tree | 71.052 | 59.623–72.875 |
| ripgrep | 18.174 | 17.348–20.319 |

The Goose working-tree change versus baseline was +4.5%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
