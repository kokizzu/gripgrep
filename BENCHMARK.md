# grip/gg search benchmark

Measured: 2026-12-19 08:22 +08
Source commit: 66113e9 plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 41.549 | 40.513–42.551 | 275.2 |
| Fixed string: grip/gg -j4 | 18.520 | 17.036–19.445 | 617.4 |
| Fixed string: grip/gg default (-j12) | 22.995 | 22.233–23.909 | 497.3 |
| Fixed string: rg | 6.696 | 6.221–7.494 | 1707.7 |
| Fixed string: GNU grep | 3.115 | 2.931–3.449 | 3670.7 |
| Regex: grip/gg -j1 | 49.920 | 49.283–50.768 | 229.1 |
| Regex: grip/gg -j4 | 21.647 | 20.777–23.072 | 528.3 |
| Regex: grip/gg default (-j12) | 26.222 | 24.255–26.596 | 436.1 |
| Regex: rg | 6.856 | 6.472–7.444 | 1668.0 |
| Regex: GNU grep | 3.266 | 2.729–3.581 | 3501.5 |
| Context (-C 1): grip/gg -j1 | 57.805 | 57.045–59.012 | 197.8 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 58.555 | 57.270–61.093 | 195.3 |
| Context (-C 1): rg | 7.120 | 6.818–9.918 | 1606.1 |
| Context (-C 1): GNU grep | 3.472 | 2.938–4.112 | 3293.5 |

The `-j1` / `-j4` median-time ratio was 2.24x for fixed
search and 2.31x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.77x the
rg median and 5.95x the GNU grep median. Regex search took
3.16x the rg median and 6.63x the GNU grep median.
The automatic `-j12` median was 1.24x
the `-j4` median for fixed search and
1.21x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 8.22x
the rg median and 16.87x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 41253741 40512881 41549119 40766188 41649052 42255699 42550606
- grip/gg -j4: 18631107 17770613 19445228 17036303 18635366 17971288 18520463
- grip/gg default: 22742068 22443230 22995095 23017166 22233054 23909300 23143360
- rg: 6296011 7346690 7494494 6696242 6360843 6221409 7075753
- grep: 3115254 3082934 3048383 3265279 3273889 2931360 3448824

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 49344542 49557068 50228406 50136853 49282980 50767531 49920097
- grip/gg -j4: 23072387 21646728 20777045 21354121 21436733 21807142 21709740
- grip/gg default: 24990519 25172395 26339476 26221763 24255249 26493930 26595783
- rg: 6758804 6472096 6855656 7049582 7330629 6768774 7444453
- grep: 2834546 3334791 3106505 3265729 3362801 2729124 3581417

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 58659114 57805022 57469273 59012105 57440121 57045441 58108130
- grip/gg -j4 request (sequential fallback): 57270247 58555012 58319575 58444519 61092881 59162388 58845240
- rg: 6842736 6817765 9917939 7119694 7337820 6995801 8367158
- grep: 2937830 3255469 3106014 3471954 3496165 4111932 3940667

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `66113e9`; current source: `66113e9 plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 41.305 | 40.904 | -1.0% | 51.298 | 49.982 | -2.6% | 58.176 | 57.908 | -0.5% |
| 2 | 45.748 | 44.772 | -2.1% | 56.029 | 50.912 | -9.1% | 63.725 | 63.275 | -0.7% |
| 3 | 41.008 | 41.549 | +1.3% | 48.090 | 49.920 | +3.8% | 63.677 | 57.805 | -9.2% |
| Median of rounds | 41.305 | 41.549 | +0.6% | 51.298 | 49.982 | -2.6% | 63.677 | 57.908 | -9.1% |

Across the three-round medians, current-vs-baseline changes were +0.6% fixed, -2.6% regex, and -9.1% context; positive values are slower and remain optimization targets. Ignore walking changed +0.6%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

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
