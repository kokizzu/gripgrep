# grip/gg search benchmark

Measured: 2026-12-18 17:41 +08
Source commit: 446a704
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
| Fixed string: grip/gg -j1 | 42.250 | 38.577–49.447 | 270.7 |
| Fixed string: grip/gg -j4 | 19.273 | 18.245–19.804 | 593.3 |
| Fixed string: grip/gg default (-j12) | 23.999 | 22.877–25.487 | 476.5 |
| Fixed string: rg | 6.966 | 6.262–8.956 | 1641.6 |
| Fixed string: GNU grep | 3.299 | 2.949–3.630 | 3466.5 |
| Regex: grip/gg -j1 | 52.624 | 44.987–54.449 | 217.3 |
| Regex: grip/gg -j4 | 21.939 | 20.871–22.965 | 521.2 |
| Regex: grip/gg default (-j12) | 26.213 | 24.618–28.610 | 436.2 |
| Regex: rg | 7.134 | 6.385–7.506 | 1602.9 |
| Regex: GNU grep | 3.639 | 3.224–4.157 | 3142.8 |
| Context (-C 1): grip/gg -j1 | 57.671 | 48.707–62.898 | 198.3 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 58.520 | 53.925–59.785 | 195.4 |
| Context (-C 1): rg | 7.138 | 6.987–8.259 | 1602.1 |
| Context (-C 1): GNU grep | 3.312 | 2.983–3.626 | 3452.1 |

The `-j1` / `-j4` median-time ratio was 2.19x for fixed
search and 2.40x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.77x the
rg median and 5.84x the GNU grep median. Regex search took
3.08x the rg median and 6.03x the GNU grep median.
The automatic `-j12` median was 1.25x
the `-j4` median for fixed search and
1.19x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 8.20x
the rg median and 17.67x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 44410727 42243117 38576628 41710172 49447003 42250277 42620428
- grip/gg -j4: 18656237 18244835 19491420 19804238 19344335 19273044 18556964
- grip/gg default: 23230271 23998822 24483345 25487232 24280850 23135879 22877351
- rg: 7481933 6262391 8955883 7871154 6813755 6965679 6934479
- grep: 3186067 3629519 3463214 3062003 3358601 3298729 2948950

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 52623759 48222709 44987492 54448959 53964936 53095282 52535487
- grip/gg -j4: 20871287 21939206 22861331 21353180 22161372 22965254 21449223
- grip/gg default: 24617868 26212612 25857063 26620733 24673141 27576979 28609917
- rg: 6775584 6754014 7133863 6384944 7505744 7505094 7506334
- grep: 3245558 3320911 3638519 3772743 4156983 3224208 3881805

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 62365484 53874533 48707023 62897649 54458410 57670927 59715892
- grip/gg -j4 request (sequential fallback): 59731903 58032377 58519800 58726055 58310804 59784944 53924715
- rg: 7313378 7072722 8258934 7137524 7272048 7001531 6986589
- grep: 3312450 3285800 3422153 3625599 3086753 3576637 2982841

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `ecaf4f7`; current source: `446a704`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 40.412 | 38.038 | -5.9% | 46.852 | 48.222 | +2.9% | 52.922 | 53.988 | +2.0% |
| 2 | 39.747 | 38.763 | -2.5% | 50.512 | 48.247 | -4.5% | 53.496 | 54.169 | +1.3% |
| 3 | 38.854 | 42.250 | +8.7% | 47.769 | 52.624 | +10.2% | 52.914 | 57.671 | +9.0% |
| Median of rounds | 39.747 | 38.763 | -2.5% | 47.769 | 48.247 | +1.0% | 52.922 | 54.169 | +2.4% |

Across the three-round medians, current-vs-baseline changes were -2.5% fixed, +1.0% regex, and +2.4% context; positive values are slower and remain optimization targets. Ignore walking changed -7.7%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `ecaf4f7` | 68.377 | 63.312–73.076 |
| Goose working tree | 63.093 | 58.837–75.923 |
| ripgrep | 20.370 | 18.032–22.107 |

The Goose working-tree change versus baseline was -7.7%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
