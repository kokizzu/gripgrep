# grip/gg search benchmark

Measured: 2026-12-18 23:47 +08
Source commit: 2806d6b plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 38.898 | 38.175–42.042 | 294.0 |
| Fixed string: grip/gg -j4 | 19.289 | 18.500–20.048 | 592.8 |
| Fixed string: grip/gg default (-j12) | 24.044 | 23.239–26.190 | 475.6 |
| Fixed string: rg | 7.123 | 6.496–8.286 | 1605.5 |
| Fixed string: GNU grep | 3.383 | 3.172–4.050 | 3379.9 |
| Regex: grip/gg -j1 | 49.754 | 48.330–51.061 | 229.8 |
| Regex: grip/gg -j4 | 22.026 | 21.461–22.520 | 519.2 |
| Regex: grip/gg default (-j12) | 28.252 | 25.864–31.252 | 404.8 |
| Regex: rg | 7.208 | 6.785–8.651 | 1586.4 |
| Regex: GNU grep | 3.387 | 3.083–4.009 | 3376.4 |
| Context (-C 1): grip/gg -j1 | 54.919 | 54.244–55.790 | 208.2 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 54.970 | 53.592–55.945 | 208.0 |
| Context (-C 1): rg | 7.774 | 6.873–8.409 | 1470.9 |
| Context (-C 1): GNU grep | 3.401 | 3.019–3.672 | 3362.5 |

The `-j1` / `-j4` median-time ratio was 2.02x for fixed
search and 2.26x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.71x the
rg median and 5.70x the GNU grep median. Regex search took
3.06x the rg median and 6.50x the GNU grep median.
The automatic `-j12` median was 1.25x
the `-j4` median for fixed search and
1.28x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 7.07x
the rg median and 16.16x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 38898146 38827705 38174527 42042002 38253489 40210892 39290487
- grip/gg -j4: 19533791 19288984 18500243 19102799 19305884 19125019 20048035
- grip/gg default: 23445727 24731342 23239131 23596041 24926907 24043794 26189641
- rg: 7726970 6496066 8286435 7726990 7086382 7122524 7076782
- grep: 3383252 3202057 3366022 4050450 3828454 3649699 3172396

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 49754212 48832536 48330333 50228334 49968167 51060947 48850657
- grip/gg -j4: 22025958 22263485 21460793 21877775 22314386 21825793 22520142
- grip/gg default: 28229606 25864253 28251637 27733343 31251969 28284508 28314539
- rg: 6833885 6998000 6785295 7208266 8650665 7682559 7929245
- grep: 3232518 3826144 3489495 3351061 3082924 4009419 3386722

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 54520751 55790075 54935582 54919281 54601643 55486577 54243563
- grip/gg -j4 request (sequential fallback): 54223453 54970093 53592126 55944950 54462399 54990233 55519658
- rg: 6873357 7375971 8067129 7099083 8409289 7774431 7777951
- grep: 3422213 3246918 3400712 3018652 3371252 3671980 3534676

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `2806d6b`; current source: `2806d6b plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 39.473 | 40.400 | +2.3% | 49.774 | 51.159 | +2.8% | 54.592 | 56.568 | +3.6% |
| 2 | 39.809 | 38.891 | -2.3% | 49.307 | 49.124 | -0.4% | 55.099 | 54.727 | -0.7% |
| 3 | 40.044 | 38.898 | -2.9% | 49.243 | 49.754 | +1.0% | 54.969 | 54.919 | -0.1% |
| Median of rounds | 39.809 | 38.898 | -2.3% | 49.307 | 49.754 | +0.9% | 54.969 | 54.919 | -0.1% |

Across the three-round medians, current-vs-baseline changes were -2.3% fixed, +0.9% regex, and -0.1% context; positive values are slower and remain optimization targets. Ignore walking changed +0.6%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `2806d6b` | 66.127 | 64.657–66.993 |
| Goose working tree | 66.532 | 64.672–69.016 |
| ripgrep | 19.399 | 18.970–20.464 |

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
