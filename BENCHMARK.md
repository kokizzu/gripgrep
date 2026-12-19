# grip/gg search benchmark

Measured: 2026-12-20 00:04 +08
Source commit: 99224af
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and one-line-context matching. The fixed pattern was
needle; the regex was needle|target-[0-9]{2}. Context mode used `-C 1` with the fixed pattern.
Goose was measured with `-j1`, `-j4`, and its default thread count
(4); ripgrep and GNU grep used their defaults. Context mode
requested both Goose thread counts, and debug output confirmed that context
search fell back to one thread.
The corpus has 192 files, each with 3125 lines
(600000 lines total), and 11990784 bytes on disk.
Fixed search matched 5760 lines; regex search matched 8064
lines; context output contained 23039 lines, including group
separators. Outputs were sorted and compared byte-for-byte before timing. One
warm-up run preceded 7 measured runs per tool/mode combination. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg -j1 | 17.703 | 16.908–18.973 | 645.9 |
| Fixed string: grip/gg -j4 | 15.782 | 15.081–16.130 | 724.6 |
| Fixed string: grip/gg default (-j4) | 16.477 | 16.062–17.324 | 694.0 |
| Fixed string: rg | 7.903 | 7.134–8.601 | 1447.0 |
| Fixed string: GNU grep | 5.995 | 5.755–6.214 | 1907.4 |
| Regex: grip/gg -j1 | 17.142 | 16.304–18.081 | 667.1 |
| Regex: grip/gg -j4 | 16.749 | 15.746–17.522 | 682.8 |
| Regex: grip/gg default (-j4) | 16.787 | 15.527–17.533 | 681.2 |
| Regex: rg | 8.519 | 7.845–8.670 | 1342.3 |
| Regex: GNU grep | 6.089 | 5.543–6.500 | 1878.2 |
| Context (-C 1): grip/gg -j1 | 23.408 | 22.170–24.664 | 488.5 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 23.302 | 22.754–25.022 | 490.7 |
| Context (-C 1): rg | 8.452 | 7.184–9.112 | 1353.0 |
| Context (-C 1): GNU grep | 6.229 | 5.792–6.526 | 1835.7 |

The `-j1` / `-j4` median-time ratio was 1.12x for fixed
search and 1.02x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.00x the
rg median and 2.63x the GNU grep median. Regex search took
1.97x the rg median and 2.75x the GNU grep median.
The automatic `-j4` median was 1.04x
the `-j4` median for fixed search and
1.00x for regex search, so the automatic count
did not select the fastest setting on this 192-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 2.76x
the rg median and 3.74x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 17237069 17897087 17734073 17096095 17703151 16908180 18973216
- grip/gg -j4: 15781999 15990036 16129529 15849011 15135812 15565894 15081221
- grip/gg default: 17323522 16549211 16477088 16706625 16402257 16325184 16062227
- rg: 8600723 7133914 8029878 7695309 7902535 8345207 7314789
- grep: 5754766 5995303 5844079 6214099 6045805 6131267 5862769

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 18080833 17393103 16758126 16578991 17455655 16303614 17141536
- grip/gg -j4: 17300681 16589272 16835238 16264713 15746489 16748816 17521577
- grip/gg default: 17532947 17359303 15527323 16787447 16558471 16735065 17312221
- rg: 7844514 8338287 8603814 8670166 8340217 8624045 8519382
- grep: 5925392 6500307 6088546 6209389 5542990 6333633 6062295

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 24202419 22998206 23407947 23132819 22170194 23645574 24663871
- grip/gg -j4 request (sequential fallback): 25022171 24148007 23071567 23302443 22753979 23088509 23507350
- rg: 7537005 8870461 7183995 8451920 8239494 8476490 9111638
- grep: 6398604 5973043 6445915 6525588 5791927 6054914 6229329

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `b7a3740`; current source: `99224af`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 19.687 | 17.468 | -11.3% | 17.036 | 17.294 | +1.5% | 25.799 | 23.322 | -9.6% |
| 2 | 20.179 | 18.031 | -10.6% | 17.563 | 17.746 | +1.0% | 26.780 | 24.146 | -9.8% |
| 3 | 19.944 | 17.703 | -11.2% | 17.680 | 17.142 | -3.0% | 25.782 | 23.408 | -9.2% |
| Median of rounds | 19.944 | 17.703 | -11.2% | 17.563 | 17.294 | -1.5% | 25.799 | 23.408 | -9.3% |

Across the three-round medians, current-vs-baseline changes were -11.2% fixed, -1.5% regex, and -9.3% context; positive values are slower and remain optimization targets. Ignore walking changed -1.1%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `b7a3740` | 69.272 | 65.695–74.116 |
| Goose working tree | 68.536 | 63.749–72.162 |
| ripgrep | 20.554 | 18.419–21.943 |

The Goose working-tree change versus baseline was -1.1%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

## Earlier performance follow-ups

For `-C 1`, the before-context path previously updated dynamic line-number and
byte-offset vectors on every input row. Storing that one line's metadata in
scalars reduced the paired context median from 28.415 ms to 25.967 ms (-8.6%)
versus `b0c978c`; fixed changed +1.3% and regex -1.7%, with byte-identical
search output. Ignore-walk ranges overlap, so its -9.4% delta is not attributed
to this search-path change.

The case-sensitive fixed matcher keeps its existing short-tail fallback and
also uses the first-byte candidate scan for patterns of at least four bytes
when that byte's precomputed skip is wider than the tail-byte skip. Paired
three-round medians versus `9fdd81b` improved fixed search by 23.8% and `-C 1`
by 22.9%, with byte-identical output. Regex (-6.5%) and ignore walking (-3.2%)
also measured faster, but do not use the changed matcher branch and are not
attributed to this change.

A chunk-wide regex candidate-scan experiment initially included `-C 1` context.
It reduced plain-regex time by 67.7% but made context 20.5% slower versus
`d582211`; that variant was rejected. The published scan is restricted to
context-free plain regex. In the accepted comparison, fixed changed +1.5%,
context -1.3%, and ignore walking +0.1%, with byte-identical search output.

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

## PCRE2 plain-literal Goose route

Measured 2026-12-19 15:44–15:46 SGT on Goose v2026.5, Linux x86_64. The C-free
CLI path at that time accepted only a single printable-ASCII literal with no
PCRE2 operators and no case, word, line, replacement, multiline, or CRLF mode.
Its output was compared with ripgrep PCRE2 on the same 24-file, 600000-line,
11990520-byte corpus. Seven warm-cache samples alternated order; both tools
used one thread.

| Tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Goose `gg -P needle` | 48.133 | 47.281–51.065 | 237.6 |
| ripgrep `rg --threads 1 -P needle` | 24.158 | 22.516–25.124 | 473.3 |

Outputs matched byte-for-byte after sorting. Goose took 1.99x the ripgrep time
on this end-to-end scan. Raw samples in nanoseconds (run order): Goose
47449992 51064930 49043775 49495538 48132771 47280757 47776560; ripgrep
24160368 22516463 24158478 25124133 24023325 23930101 24853586.

A separate API-level comparison in `make test-pcre2-api` timed seven alternating
samples of 100000 searches over short lines. The Goose matcher median was
3.649 ms (3.554–4.550 ms) versus 9.104 ms (8.781–11.403 ms) for the native
PCRE2 wrapper on a no-match line, and 2.911 ms (2.860–3.341 ms) versus 9.563
ms (9.345–9.626 ms) when the match was near the end (0.40x and 0.30x the
native-wrapper time). That microbenchmark isolates matcher calls and does not
represent filesystem or CLI costs; it does not erase the end-to-end gap above.
The native adapter remains the fallback for all unsupported patterns and
options, so this checkpoint does not remove the PCRE2 C library requirement.

On 2026-12-19, the Goose route was extended to escaped regex metacharacters and
two-digit \xHH escapes that decode to printable ASCII. The 95-case API probe
and 11 CLI output comparisons pass; 12 unsupported CLI forms still verify the
native-helper fallback. These escapes are decoded once when compiling the
pattern, so the recorded search-loop benchmark above still measures the same
Goose byte matcher.
