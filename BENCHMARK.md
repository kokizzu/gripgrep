# grip/gg search benchmark

Measured: 2026-12-20 01:21 +08
Source commit: e2aef94
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and one-line-context matching. The fixed pattern was
needle; the regex was needle|target-[0-9]{2}. The generator emits needle every
101 lines and target-42 every 251 lines by default; set `BENCH_NEEDLE_EVERY` and
`BENCH_TARGET_EVERY` to vary match density, with 0 disabling a token. Context
mode used `-C 1` with the fixed pattern.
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
| Fixed string: grip/gg -j1 | 12.674 | 12.215–14.644 | 902.3 |
| Fixed string: grip/gg -j4 | 13.533 | 12.763–14.010 | 845.0 |
| Fixed string: grip/gg default (-j4) | 14.045 | 13.736–14.752 | 814.2 |
| Fixed string: rg | 7.229 | 6.255–8.679 | 1581.9 |
| Fixed string: GNU grep | 5.580 | 4.912–5.914 | 2049.4 |
| Regex: grip/gg -j1 | 13.310 | 12.285–13.743 | 859.1 |
| Regex: grip/gg -j4 | 14.360 | 13.615–14.993 | 796.4 |
| Regex: grip/gg default (-j4) | 15.037 | 13.976–15.690 | 760.5 |
| Regex: rg | 7.495 | 6.768–8.369 | 1525.7 |
| Regex: GNU grep | 5.233 | 4.861–6.611 | 2185.2 |
| Context (-C 1): grip/gg -j1 | 22.033 | 21.174–24.769 | 519.0 |
| Context (-C 1): grip/gg -j4 request, fallback to -j1 | 22.682 | 21.463–23.301 | 504.2 |
| Context (-C 1): rg | 7.396 | 6.915–7.674 | 1546.1 |
| Context (-C 1): GNU grep | 5.339 | 5.123–5.657 | 2141.8 |

The `-j1` / `-j4` median-time ratio was 0.94x for fixed
search and 0.93x for regex search; values below 1 indicate a lower
`-j1` median. At `-j4`, fixed search took 1.87x the
rg median and 2.43x the GNU grep median. Regex search took
1.92x the rg median and 2.74x the GNU grep median.
The automatic `-j4` median was 1.04x
the `-j4` median for fixed search and
1.05x for regex search, so the automatic count
did not select the fastest setting on this 192-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used the sequential fallback and took 3.07x
the rg median and 4.25x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 12673915 14643939 12995554 12215203 12528530 12220592 12877600
- grip/gg -j4: 12762637 13532569 13426355 13484357 13984190 14009861 13922259
- grip/gg default: 14310709 14037912 14751862 13931409 14045103 14207937 13736124
- rg: 6992051 6982740 7229007 7631387 6255130 8679096 7622497
- grep: 5579732 5914011 5358636 4911784 5042037 5588592 5681475

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 12745356 13623401 13743314 12284514 12583922 13310152 13487697
- grip/gg -j4: 14359520 13932619 14519465 14992728 14043242 14596237 13614651
- grip/gg default: 15679167 15690317 13975811 14696050 14232777 15036859 15211003
- rg: 8013588 8368758 7105133 6982170 6768214 8329687 7495214
- grep: 4860972 4871902 6610950 5388906 5482189 5233002 5034347

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 21789793 22309707 24769044 21174436 23518030 22030440 22033209
- grip/gg -j4 request (sequential fallback): 21769533 22673247 21462904 22681887 23126049 23300644 22897733
- rg: 7396261 7673769 6915369 7135044 7422472 7374090 7591416
- grep: 5326955 5339195 5656774 5451848 5122759 5208761 5372986

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Comparison with earlier Goose build

Baseline source commit: `3f0bb8a`; current source: `e2aef94`. Each value is the median of seven warm-cache samples; the order alternated across three rounds.

| Round | Baseline fixed (ms) | Current fixed (ms) | Fixed change | Baseline regex (ms) | Current regex (ms) | Regex change | Baseline context (ms) | Current context (ms) | Context change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 16.977 | 12.806 | -24.6% | 16.290 | 13.230 | -18.8% | 22.055 | 22.210 | +0.7% |
| 2 | 17.443 | 13.031 | -25.3% | 16.451 | 14.434 | -12.3% | 24.457 | 24.962 | +2.1% |
| 3 | 18.523 | 12.674 | -31.6% | 17.520 | 13.310 | -24.0% | 22.878 | 22.033 | -3.7% |
| Median of rounds | 17.443 | 12.806 | -26.6% | 16.451 | 13.310 | -19.1% | 22.878 | 22.210 | -2.9% |

Across the three-round medians, fixed search improved 26.6% and regex improved 19.1%. Context changed -2.9% and ignore walking +0.3%, both within this run's noise. The candidate applies only to simple context-free scans without line metadata; context, ignore walking, and feature-rich modes remain optimization targets.

The comparison uses fixed-string, regex, and `-C 1` context modes on generated plain text. It does not measure encoded input, capped-file throughput for `--max-bytes`, or binary-input performance.

## Ignore-walk comparison

The generated Git repository has 5000 ignored `.tmp` files and 5000 visible `.txt` files under `data/deep`. All three file lists were compared byte-for-byte and contained 5000 visible paths. One warm-up preceded seven alternating wall-clock runs; each timing includes process startup and path traversal.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `3f0bb8a` | 72.353 | 63.935–73.971 |
| Goose working tree `e2aef94` | 72.558 | 70.430–75.181 |
| ripgrep | 19.797 | 18.133–20.539 |

The Goose working-tree change versus baseline was +0.3%. GNU grep is omitted here because its recursive file listing does not apply `.gitignore`; it remains covered by the fixed-string, regex, and context search comparisons above.

## Match-density comparison

Paired three-round comparisons against `3f0bb8a` used the same 192-file,
600,000-line corpus and seven warm-cache samples per tool and round. Outputs
were byte-identical across gg, ripgrep, and GNU grep. The sparse default hits
0.96% of lines for fixed search and 1.34% for regex; intervals 2/0 produce
50%-density fixed and regex hits.

| Match density | Fixed hits | Regex hits | Fixed baseline → current (change) | Regex baseline → current (change) | Context baseline → current (change) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Sparse (101/251) | 5,760 | 8,064 | 17.443 → 12.806 ms (-26.6%) | 16.451 → 13.310 ms (-19.1%) | 22.878 → 22.210 ms (-2.9%) |
| Dense (2/0) | 299,904 | 299,904 | 40.774 → 38.072 ms (-6.6%) | 42.819 → 40.857 ms (-4.6%) | 71.854 → 71.532 ms (-0.4%) |

The sparse candidate path remains faster in the dense workload, with smaller
gains. Context is unchanged within measurement noise in both cases and remains
the largest search-path gap.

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
