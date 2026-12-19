# grip/gg search benchmark

Measured: 2026-12-19 20:52 +08
Source commit: 9fdd81b plus uncommitted Goose source changes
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
| Fixed string: grip/gg -j1 | 16.135 | 14.695–17.017 | 708.7 |
| Fixed string: grip/gg -j4 | 14.350 | 13.449–15.942 | 796.9 |
| Fixed string: grip/gg default (-j4) | 15.325 | 14.543–15.987 | 746.2 |
| Fixed string: rg | 6.866 | 6.141–8.173 | 1665.4 |
| Fixed string: GNU grep | 3.082 | 2.485–3.258 | 3710.0 |
| Regex: grip/gg -j1 | 12.270 | 11.965–13.868 | 932.0 |
| Regex: grip/gg -j4 | 14.324 | 13.841–16.196 | 798.3 |
| Regex: grip/gg default (-j4) | 15.421 | 14.486–16.285 | 741.5 |
| Regex: rg | 6.971 | 6.570–7.937 | 1640.5 |
| Regex: GNU grep | 3.081 | 2.889–3.635 | 3711.7 |
| Context (-C 1): grip/gg -j1 | 22.572 | 20.029–24.145 | 506.6 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 21.136 | 20.446–23.329 | 541.0 |
| Context (-C 1): rg | 7.189 | 6.843–7.649 | 1590.6 |
| Context (-C 1): GNU grep | 3.301 | 3.077–3.390 | 3463.8 |

The `-j1` / `-j4` median-time ratio was 1.12x for fixed
search and 0.86x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 2.09x the
rg median and 4.66x the GNU grep median. Regex search took
2.05x the rg median and 4.65x the GNU grep median.
The automatic `-j4` median was 1.07x
the `-j4` median for fixed search and
1.08x for regex search, so the automatic count
did not select the fastest setting on this 24-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 2.94x
the rg median and 6.40x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 17016723 16135269 14803283 15461271 16773426 14694519 16344805
- grip/gg -j4: 15942244 14350181 15146762 13448696 14631258 13983911 14042972
- grip/gg default: 14543186 15716857 15324687 15494321 15986735 14627788 14972117
- rg: 7571376 6866397 6288251 8172942 6140577 6328983 7477013
- grep: 2484738 2841238 3212417 3258029 2990121 3206147 3082204

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 11965396 12270014 12747557 12608513 13867808 12084768 12223293
- grip/gg -j4: 16196461 14860264 13902319 14324419 15058660 13898548 13841047
- grip/gg default: 16284563 15742948 15144652 15421360 16138059 14486135 14632268
- rg: 7375950 6858717 7036852 7936596 6570119 6970560 6634511
- grep: 3634579 2988201 2889399 3374712 2967121 3351501 3080784

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 24037984 22572195 21680060 22684497 24145327 20028885 20590190
- grip/gg -j4 request (sequential fallback): 23328755 22941104 20446337 20972731 22847972 20514938 21136085
- rg: 7188935 7648588 7288658 6843306 7004510 6853727 7194016
- grep: 3224237 3077364 3376412 3301310 3239438 3390272 3382932

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `9fdd81b`; current source: `9fdd81b plus uncommitted Goose source changes`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 23.031 | 16.366 | -28.9% | 14.519 | 13.714 | -5.5% | 29.263 | 22.689 | -22.5% |
| 2 | 20.329 | 15.677 | -22.9% | 13.486 | 12.855 | -4.7% | 26.115 | 21.953 | -15.9% |
| 3 | 21.172 | 16.135 | -23.8% | 13.742 | 12.270 | -10.7% | 29.325 | 22.572 | -23.0% |
| Median of rounds | 21.172 | 16.135 | -23.8% | 13.742 | 12.855 | -6.5% | 29.263 | 22.572 | -22.9% |

Across the three-round medians, current-vs-baseline changes were -23.8% fixed, -6.5% regex, and -22.9% context; positive values are slower and remain optimization targets. Ignore walking changed -3.2%.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `9fdd81b` | 71.781 | 66.086–75.221 |
| Goose working tree | 69.478 | 65.589–87.234 |
| ripgrep | 20.913 | 19.590–26.230 |

The Goose working-tree change versus baseline was -3.2%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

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
