# grip/gg search benchmark

Measured: 2026-12-18 19:29 +08
Source commit: f4be1f4 plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 43.542 | 40.689–48.005 | 262.6 |
| Fixed string: grip/gg -j4 | 22.364 | 19.516–29.117 | 511.3 |
| Fixed string: grip/gg default (-j12) | 32.491 | 23.226–35.884 | 351.9 |
| Fixed string: rg | 9.230 | 7.240–10.201 | 1238.9 |
| Fixed string: GNU grep | 3.979 | 3.602–4.316 | 2874.1 |
| Regex: grip/gg -j1 | 56.191 | 47.474–66.473 | 203.5 |
| Regex: grip/gg -j4 | 25.863 | 21.630–30.540 | 442.1 |
| Regex: grip/gg default (-j12) | 34.247 | 28.652–41.332 | 333.9 |
| Regex: rg | 8.861 | 7.978–11.049 | 1290.5 |
| Regex: GNU grep | 3.850 | 3.485–4.634 | 2969.8 |
| Context (-C 1): grip/gg -j1 | 55.376 | 51.362–69.229 | 206.5 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 60.033 | 56.246–75.868 | 190.5 |
| Context (-C 1): rg | 8.641 | 7.355–9.763 | 1323.3 |
| Context (-C 1): GNU grep | 4.238 | 3.730–4.740 | 2698.3 |

The `-j1` / `-j4` median-time ratio was 1.95x for fixed
search and 2.17x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.42x the
rg median and 5.62x the GNU grep median. Regex search took
2.92x the rg median and 6.72x the GNU grep median.
The automatic `-j12` median was 1.45x
the `-j4` median for fixed search and
1.32x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 6.95x
the rg median and 14.17x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 43541913 44380005 43056479 42791202 46224726 48005075 40688815
- grip/gg -j4: 19515810 21635258 24732912 23925790 22364238 29116911 20459895
- grip/gg default: 23225991 28228427 33006727 35884085 32491272 27911648 33826458
- rg: 7239997 8017778 9922710 9342884 10200667 7404521 9229651
- grep: 3939027 4316417 4082681 3789243 4123822 3601768 3978628

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 47473869 57245275 56247448 66473006 56191336 54119961 55744194
- grip/gg -j4: 21630357 23521919 29338767 28580616 30539750 23931800 25862823
- grip/gg default: 28651919 32143903 34247211 36262935 41332153 31895847 36899312
- rg: 7978056 11049410 9200920 9713854 8860631 8548212 8824999
- grep: 3548316 3850484 3886936 3484844 4633956 3757542 4203185

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 51361846 55376085 69228601 54811119 53982276 60198016 62833026
- grip/gg -j4 request (sequential fallback): 60717719 58066367 75867901 56245548 56753532 60406931 60032661
- rg: 7355130 8050289 8641444 8693466 9080996 7985357 9763146
- grep: 4004599 4455271 4237895 4739859 4102392 3730382 4259456

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `f4be1f4`; current source: `f4be1f4 plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 44.011 | 41.463 | -5.8% | 51.958 | 49.815 | -4.1% | 58.637 | 56.799 | -3.1% |
| 2 | 42.195 | 42.535 | +0.8% | 54.672 | 53.262 | -2.6% | 62.745 | 59.699 | -4.9% |
| 3 | 44.875 | 43.542 | -3.0% | 50.962 | 56.191 | +10.3% | 55.595 | 55.376 | -0.4% |
| Median of rounds | 44.011 | 42.535 | -3.4% | 51.958 | 53.262 | +2.5% | 58.637 | 56.799 | -3.1% |

Across the three-round medians, current-vs-baseline changes were -3.4% fixed, +2.5% regex, and -3.1% context; positive values are slower and remain optimization targets. Ignore walking changed -2.6%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `f4be1f4` | 68.173 | 65.223–75.024 |
| Goose working tree | 66.408 | 63.569–69.807 |
| ripgrep | 19.924 | 19.186–23.568 |

The Goose working-tree change versus baseline was -2.6%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
