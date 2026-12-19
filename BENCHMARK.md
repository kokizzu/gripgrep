# grip/gg search benchmark

Measured: 2026-12-19 10:31 +08
Source commit: 1e2c21a plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 46.043 | 40.077–63.425 | 248.4 |
| Fixed string: grip/gg -j4 | 24.812 | 20.523–30.981 | 460.9 |
| Fixed string: grip/gg default (-j12) | 34.665 | 24.245–40.778 | 329.9 |
| Fixed string: rg | 10.912 | 7.090–12.846 | 1048.0 |
| Fixed string: GNU grep | 3.998 | 3.381–4.790 | 2860.1 |
| Regex: grip/gg -j1 | 55.013 | 48.334–66.558 | 207.9 |
| Regex: grip/gg -j4 | 26.030 | 22.657–33.495 | 439.3 |
| Regex: grip/gg default (-j12) | 37.193 | 27.891–41.318 | 307.4 |
| Regex: rg | 9.882 | 7.307–13.833 | 1157.2 |
| Regex: GNU grep | 4.029 | 3.829–7.574 | 2838.2 |
| Context (-C 1): grip/gg -j1 | 68.385 | 60.351–74.767 | 167.2 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 66.491 | 61.602–70.588 | 172.0 |
| Context (-C 1): rg | 9.916 | 7.856–14.142 | 1153.2 |
| Context (-C 1): GNU grep | 3.913 | 3.612–5.704 | 2922.3 |

The `-j1` / `-j4` median-time ratio was 1.86x for fixed
search and 2.11x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.27x the
rg median and 6.21x the GNU grep median. Regex search took
2.63x the rg median and 6.46x the GNU grep median.
The automatic `-j12` median was 1.40x
the `-j4` median for fixed search and
1.43x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 6.71x
the rg median and 16.99x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 49219778 47314826 46042662 40077069 44121370 40978684 63425004
- grip/gg -j4: 20523278 22520592 24058744 30980722 24887817 24811595 25963986
- grip/gg default: 40778259 29118181 40577293 34664542 24245399 35733761 31884857
- rg: 10911607 12845839 12016136 7090243 8073150 11581045 9796277
- grep: 3969167 4011599 4086011 3572538 3380691 4790191 3998199

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 53354510 56039453 57380120 50092252 55012515 48333714 66558400
- grip/gg -j4: 29186543 26030398 25870774 33494850 22657226 23879819 28108984
- grip/gg default: 37193462 40858291 38970470 36159343 27890958 36325517 41318083
- rg: 9454517 10691421 9881669 7306779 8243034 13833326 10133945
- grep: 4028950 3828614 4167213 3985878 3836614 7573946 4787910

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 60350531 66227961 68283587 71698610 71529035 68384580 74767052
- grip/gg -j4 request (sequential fallback): 70588469 64479683 61601664 67340541 66490968 67829345 65256764
- rg: 10008752 14142405 9870178 8132122 7856004 11221965 9915529
- grep: 3611668 3932927 4929024 3748182 3784533 5704045 3913097

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `1e2c21a`; current source: `1e2c21a plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 42.705 | 45.651 | +6.9% | 50.449 | 53.418 | +5.9% | 58.754 | 63.033 | +7.3% |
| 2 | 51.194 | 43.165 | -15.7% | 62.527 | 51.566 | -17.5% | 72.321 | 61.974 | -14.3% |
| 3 | 47.817 | 46.043 | -3.7% | 57.251 | 55.013 | -3.9% | 72.181 | 68.385 | -5.3% |
| Median of rounds | 47.817 | 45.651 | -4.5% | 57.251 | 53.418 | -6.7% | 72.181 | 63.033 | -12.7% |

Across the three-round medians, current-vs-baseline changes were -4.5% fixed, -6.7% regex, and -12.7% context; positive values are slower and remain optimization targets. Ignore walking changed +3.4%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `1e2c21a` | 75.135 | 65.036–81.491 |
| Goose working tree | 77.718 | 68.701–82.169 |
| ripgrep | 21.957 | 17.596–23.015 |

The Goose working-tree change versus baseline was +3.4%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
