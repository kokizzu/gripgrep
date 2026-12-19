# grip/gg search benchmark

Measured: 2026-12-19 20:25 +08
Source commit: b0c978c plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 21.068 | 19.485–24.577 | 542.8 |
| Fixed string: grip/gg -j4 | 16.660 | 15.020–18.196 | 686.4 |
| Fixed string: grip/gg default (-j4) | 16.818 | 16.104–17.886 | 679.9 |
| Fixed string: rg | 6.854 | 6.334–7.865 | 1668.4 |
| Fixed string: GNU grep | 3.359 | 2.984–3.574 | 3404.4 |
| Regex: grip/gg -j1 | 13.966 | 13.034–15.104 | 818.8 |
| Regex: grip/gg -j4 | 15.259 | 14.386–16.050 | 749.4 |
| Regex: grip/gg default (-j4) | 16.975 | 15.258–17.586 | 673.7 |
| Regex: rg | 7.382 | 6.923–8.183 | 1549.0 |
| Regex: GNU grep | 3.487 | 2.871–4.181 | 3279.1 |
| Context (-C 1): grip/gg -j1 | 27.090 | 25.462–27.972 | 422.1 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 27.143 | 25.240–31.075 | 421.3 |
| Context (-C 1): rg | 7.636 | 7.120–8.780 | 1497.4 |
| Context (-C 1): GNU grep | 3.500 | 3.266–3.775 | 3266.9 |

The `-j1` / `-j4` median-time ratio was 1.26x for fixed
search and 0.92x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.43x the
rg median and 4.96x the GNU grep median. Regex search took
2.07x the rg median and 4.38x the GNU grep median.
The automatic `-j4` median was 1.01x
the `-j4` median for fixed search and
1.11x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 3.55x
the rg median and 7.75x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 24576739 21512325 24186239 21067763 20594470 19485290 20353054
- grip/gg -j4: 18196285 15932544 17162777 15297527 17196638 15020179 16660344
- grip/gg default: 17740973 17885987 16818037 16984952 16103688 16168730 16676764
- rg: 7646998 7459283 7865474 6511008 6334172 6853866 6508307
- grep: 3306680 3327961 3500025 3574097 3509285 3358872 2983941

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 13966250 15104441 13978180 13033975 13456776 13600970 14367221
- grip/gg -j4: 15706977 16049567 15258675 15404309 14405982 15126242 14386071
- grip/gg default: 17135126 17586138 17452825 16974742 15656306 15281896 15258425
- rg: 7670599 7382161 6923099 7334790 7026911 8182822 7988758
- grep: 2871268 4180944 3502685 3546197 3473204 3487285 3308740

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 25461703 27089837 27950451 27329394 26344407 25524875 27972282
- grip/gg -j4 request (sequential fallback): 27952041 31074606 27407765 25675278 26455700 27142818 25239847
- rg: 7804642 8779789 7636458 7797442 7404111 7238507 7120483
- grep: 3413323 3348141 3266329 3514696 3715471 3775243 3500325

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `b0c978c`; current source: `b0c978c plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 19.828 | 19.695 | -0.7% | 12.931 | 12.582 | -2.7% | 28.311 | 25.610 | -9.5% |
| 2 | 21.475 | 20.125 | -6.3% | 13.757 | 13.164 | -4.3% | 28.415 | 25.967 | -8.6% |
| 3 | 19.869 | 21.068 | +6.0% | 13.398 | 13.966 | +4.2% | 28.852 | 27.090 | -6.1% |
| Median of rounds | 19.869 | 20.125 | +1.3% | 13.398 | 13.164 | -1.7% | 28.415 | 25.967 | -8.6% |

Across the three-round medians, current-vs-baseline changes were +1.3% fixed, -1.7% regex, and -8.6% context; positive values are slower and remain optimization targets. Ignore walking changed -9.4%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `b0c978c` | 72.195 | 64.583–78.697 |
| Goose working tree | 65.389 | 62.522–73.474 |
| ripgrep | 20.510 | 18.665–22.827 |

The Goose working-tree change versus baseline was -9.4%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

## Earlier performance follow-ups

For `-C 1`, the before-context path previously updated dynamic line-number and
byte-offset vectors on every input row. Storing that one line's metadata in
scalars reduced the paired context median from 28.415 ms to 25.967 ms (-8.6%)
versus `b0c978c`; fixed changed +1.3% and regex -1.7%, with byte-identical
search output. Ignore-walk ranges overlap, so its -9.4% delta is not attributed
to this search-path change.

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
