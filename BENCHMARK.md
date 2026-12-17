# grip/gg search benchmark

Measured: 2026-12-18 02:26 +08
Source commit: a3f9df1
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
| Fixed string: grip/gg -j1 | 42.438 | 39.789–50.514 | 269.5 |
| Fixed string: grip/gg -j4 | 21.338 | 18.802–22.012 | 535.9 |
| Fixed string: grip/gg default (-j12) | 28.446 | 26.295–36.928 | 402.0 |
| Fixed string: rg | 8.367 | 7.491–11.164 | 1366.7 |
| Fixed string: GNU grep | 3.519 | 2.911–4.634 | 3249.6 |
| Regex: grip/gg -j1 | 51.435 | 49.801–57.497 | 222.3 |
| Regex: grip/gg -j4 | 25.063 | 22.828–27.476 | 456.3 |
| Regex: grip/gg default (-j12) | 31.093 | 26.004–41.533 | 367.8 |
| Regex: rg | 8.981 | 7.963–10.443 | 1273.3 |
| Regex: GNU grep | 3.356 | 2.993–4.212 | 3407.1 |
| Context (-C 1): grip/gg -j1 | 57.186 | 55.104–70.546 | 200.0 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 57.495 | 55.601–62.571 | 198.9 |
| Context (-C 1): rg | 8.563 | 7.631–11.445 | 1335.5 |
| Context (-C 1): GNU grep | 3.620 | 3.391–4.018 | 3158.5 |

The `-j1` / `-j4` median-time ratio was 1.99x for fixed
search and 2.05x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.55x the
rg median and 6.06x the GNU grep median. Regex search took
2.79x the rg median and 7.47x the GNU grep median.
The automatic `-j12` median was 1.33x
the `-j4` median for fixed search and
1.24x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 6.71x
the rg median and 15.88x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 50390941 39789363 40601245 44449740 50514434 42438045 42110306
- grip/gg -j4: 20347344 21686200 21322010 22012289 21921276 21338251 18801912
- grip/gg default: 26682576 35030503 36928475 35430354 28445744 27917049 26294746
- rg: 8024468 11164304 8367207 8521001 8483431 7922516 7491024
- grep: 3408052 3518906 3657829 3843965 4633866 2910829 3398232

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 55460579 52062396 51434580 57496965 49800755 51165442 51186583
- grip/gg -j4: 24631850 27177040 25062552 25277418 24852806 27475898 22828222
- grip/gg default: 30817568 36928775 32996458 41533080 31093106 26003598 29053160
- rg: 9341184 8980545 10442874 9330775 8488501 7962977 8563084
- grep: 2993192 3017032 3356271 3948547 4211694 3259468 4016440

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 57186396 70546379 56537709 60531127 55985423 62464750 55103619
- grip/gg -j4 request (sequential fallback): 56695733 62571253 56479197 62232013 58215984 55601153 57494565
- rg: 8934103 8756758 11445421 8354617 8562513 7631278 7967497
- grep: 3390682 3589427 4017869 3631459 3547956 3620448 3767583

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `cc23d1c`; current source: `a3f9df1`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 43.920 | 51.990 | +18.4% | 53.826 | 54.185 | +0.7% | 58.567 | 65.856 | +12.4% |
| 2 | 48.171 | 48.888 | +1.5% | 57.257 | 60.219 | +5.2% | 65.747 | 61.506 | -6.5% |
| 3 | 48.398 | 42.438 | -12.3% | 54.055 | 51.435 | -4.8% | 62.502 | 57.186 | -8.5% |
| Median of rounds | 48.171 | 48.888 | +1.5% | 54.055 | 54.185 | +0.2% | 62.502 | 61.506 | -1.6% |

Across the three-round medians, current-vs-baseline changes were +1.5% fixed, +0.2% regex, and -1.6% context. Individual rounds varied substantially (fixed -12.3% to +18.4%, regex -4.8% to +5.2%, context -8.5% to +12.4%). An unrelated GPU-heavy Ollama benchmark was active during this run (about 1.4% CPU when sampled), so treat these small median changes as inconclusive; the paired samples show no consistent regression. Ignore walking changed -0.4%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `cc23d1c` | 77.376 | 70.557–85.432 |
| Goose working tree | 77.038 | 69.710–86.295 |
| ripgrep | 23.488 | 21.231–26.323 |

The Goose working-tree change versus baseline was -0.4%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
