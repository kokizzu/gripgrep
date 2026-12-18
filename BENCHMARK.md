# grip/gg search benchmark

Measured: 2026-12-18 16:02 +08
Source commit: 5b19436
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
| Fixed string: grip/gg -j1 | 42.090 | 39.744–44.324 | 271.7 |
| Fixed string: grip/gg -j4 | 20.434 | 19.636–21.586 | 559.6 |
| Fixed string: grip/gg default (-j12) | 26.662 | 24.986–28.083 | 428.9 |
| Fixed string: rg | 7.860 | 6.549–8.690 | 1454.9 |
| Fixed string: GNU grep | 3.813 | 3.202–4.152 | 2999.1 |
| Regex: grip/gg -j1 | 56.039 | 50.235–60.256 | 204.1 |
| Regex: grip/gg -j4 | 23.492 | 22.345–26.358 | 486.8 |
| Regex: grip/gg default (-j12) | 29.546 | 28.751–34.863 | 387.0 |
| Regex: rg | 8.130 | 6.854–9.409 | 1406.6 |
| Regex: GNU grep | 3.766 | 3.334–4.243 | 3036.8 |
| Context (-C 1): grip/gg -j1 | 63.526 | 59.793–74.916 | 180.0 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 61.937 | 60.246–64.319 | 184.6 |
| Context (-C 1): rg | 7.702 | 7.310–9.731 | 1484.6 |
| Context (-C 1): GNU grep | 3.719 | 3.186–4.392 | 3074.5 |

The `-j1` / `-j4` median-time ratio was 2.06x for fixed
search and 2.39x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.60x the
rg median and 5.36x the GNU grep median. Regex search took
2.89x the rg median and 6.24x the GNU grep median.
The automatic `-j12` median was 1.30x
the `-j4` median for fixed search and
1.26x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 8.04x
the rg median and 16.65x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 42089753 42079722 42451483 39744009 43505881 41025654 44324463
- grip/gg -j4: 19635702 20799885 20016864 21585886 20139387 20433774 21136644
- grip/gg default: 25098001 25306197 28083442 26662444 28061902 24986168 27203649
- rg: 8050058 8689966 8102270 7216346 7859944 6549228 6629290
- grep: 3201777 3472854 4152483 4092521 3991778 3812863 3536496

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 51841627 50234993 51654292 59117874 56755040 60256235 56039231
- grip/gg -j4: 22344747 23491817 23438016 24093794 22928082 23808726 26358116
- grip/gg default: 28751420 28945716 30494618 31419823 34862806 29066768 29546142
- rg: 8625774 8129561 9409016 8979934 7628997 6853766 7977527
- grep: 3856665 4242746 3464324 3334191 3765502 4182894 3596827

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 74915553 63887944 61554471 59793043 60588894 63526344 68651484
- grip/gg -j4 request (sequential fallback): 61295593 63104533 60246165 61949111 61936921 61833408 64318585
- rg: 9731364 7702499 9298612 7319258 7949666 7676728 7309728
- grep: 3719351 4391800 3756792 3725821 3383602 3186336 3452734

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `4b1098d`; current source: `5b19436`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 42.114 | 41.694 | -1.0% | 54.995 | 50.050 | -9.0% | 58.354 | 61.221 | +4.9% |
| 2 | 39.992 | 41.744 | +4.4% | 50.935 | 52.521 | +3.1% | 59.732 | 62.324 | +4.3% |
| 3 | 38.903 | 42.090 | +8.2% | 49.889 | 56.039 | +12.3% | 55.614 | 63.526 | +14.2% |
| Median of rounds | 39.992 | 41.744 | +4.4% | 50.935 | 52.521 | +3.1% | 58.354 | 62.324 | +6.8% |

Across the three-round medians, current-vs-baseline changes were +4.4% fixed, +3.1% regex, and +6.8% context; positive values are slower and remain optimization targets. Ignore walking changed +0.1%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `4b1098d` | 65.004 | 60.209–73.768 |
| Goose working tree | 65.043 | 61.129–77.411 |
| ripgrep | 18.516 | 16.847–19.414 |

The Goose working-tree change versus baseline was +0.1%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
