# grip/gg search benchmark

Measured: 2026-12-18 16:23 +08
Source commit: ecaf4f7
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
| Fixed string: grip/gg -j1 | 37.951 | 37.110–38.818 | 301.3 |
| Fixed string: grip/gg -j4 | 17.858 | 17.459–18.551 | 640.3 |
| Fixed string: grip/gg default (-j12) | 21.947 | 21.454–23.632 | 521.0 |
| Fixed string: rg | 7.164 | 6.130–7.627 | 1596.2 |
| Fixed string: GNU grep | 3.222 | 2.837–3.756 | 3549.1 |
| Regex: grip/gg -j1 | 47.532 | 46.422–49.006 | 240.6 |
| Regex: grip/gg -j4 | 20.848 | 20.086–21.835 | 548.5 |
| Regex: grip/gg default (-j12) | 24.711 | 24.062–25.117 | 462.7 |
| Regex: rg | 6.917 | 6.543–8.341 | 1653.1 |
| Regex: GNU grep | 3.191 | 2.905–3.833 | 3583.9 |
| Context (-C 1): grip/gg -j1 | 52.455 | 51.772–53.793 | 218.0 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 52.692 | 51.965–53.290 | 217.0 |
| Context (-C 1): rg | 6.911 | 6.703–8.210 | 1654.5 |
| Context (-C 1): GNU grep | 3.068 | 2.872–3.273 | 3727.2 |

The `-j1` / `-j4` median-time ratio was 2.13x for fixed
search and 2.28x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.49x the
rg median and 5.54x the GNU grep median. Regex search took
3.01x the rg median and 6.53x the GNU grep median.
The automatic `-j12` median was 1.23x
the `-j4` median for fixed search and
1.19x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 7.62x
the rg median and 17.17x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 37109597 37686693 37951190 38550646 37586071 38787232 38817554
- grip/gg -j4: 17857755 18272236 18550574 17459004 17727362 18505982 17843124
- grip/gg default: 21784192 22953303 21947486 23631691 22978884 21932786 21453512
- rg: 7500073 6548788 7626897 7163714 6130406 6275820 7226137
- grep: 3112235 3461714 2837357 3129875 3756132 3310160 3221978

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 46691278 49006200 47531951 47555461 47465048 46422170 48171708
- grip/gg -j4: 20086215 20338033 21835423 21034481 20582639 20848196 20899238
- grip/gg default: 24970178 24197657 24718621 25116601 24062424 24711111 24469944
- rg: 6790485 6748014 6543297 6922808 8340906 7397101 6917488
- grep: 2904629 3051223 3833324 3190687 3090983 3359951 3202967

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 53546273 52455224 53793380 52268149 51771936 52397093 52821194
- grip/gg -j4 request (sequential fallback): 52960957 51965391 52236507 52044503 52691930 52995048 53290196
- rg: 6829705 6820495 6911378 8209513 6702722 6932429 7974236
- grep: 3031523 3146735 2872458 3272789 3068013 3109194 3018232

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `4b1098d`; current source: `ecaf4f7`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 38.250 | 41.594 | +8.7% | 47.640 | 48.042 | +0.8% | 52.552 | 56.631 | +7.8% |
| 2 | 38.110 | 38.179 | +0.2% | 48.103 | 48.540 | +0.9% | 53.203 | 52.645 | -1.0% |
| 3 | 37.887 | 37.951 | +0.2% | 47.459 | 47.532 | +0.2% | 52.983 | 52.455 | -1.0% |
| Median of rounds | 38.110 | 38.179 | +0.2% | 47.640 | 48.042 | +0.8% | 52.983 | 52.645 | -0.6% |

Across the three-round medians, current-vs-baseline changes were +0.2% fixed, +0.8% regex, and -0.6% context; ignore walking changed -1.2%. The change caches stdout terminal state once per process and keeps a direct byte-copy path for non-terminal path output.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `4b1098d` | 69.534 | 58.672–70.040 |
| Goose working tree | 68.732 | 60.030–70.599 |
| ripgrep | 19.705 | 18.363–20.324 |

The Goose working-tree change versus baseline was -1.2%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
