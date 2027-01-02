# grip/gg search benchmark

Measured: 2026-12-20 02:57 +08
Source commit: 6e774ef
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string,
regular-expression, and one-line-context matching. The fixed pattern was
needle; the regex was needle|target-[0-9]{2}. The generator uses a global row index across files,
emitting needle every 101 lines and target-42 every 251 lines,
with 0 disabling that token. Context
mode used `-C 1` with the fixed pattern.
Goose was measured with `-j1`, `-j4`, and its default thread count
(4); ripgrep and GNU grep used their defaults. Context mode
requested both Goose thread counts, and debug output confirmed that its
multi-file search used 4 threads.
These are default-command comparisons, so ripgrep may use a different worker
count from each Goose row. For per-thread throughput comparisons, set
`BENCH_RIPGREP_THREADS` to the same count as the Goose `-j` value; the default
rows remain useful for comparing each tool's out-of-box behavior. The results
below have not yet been rerun with matched ripgrep thread counts.
The corpus has 192 files, each with 3125 lines
(600000 lines total), and 11990487 bytes on disk.
Fixed search matched 5940 lines; regex search matched 8307
lines; context output contained 23756 lines, including group
separators. Outputs were sorted and compared byte-for-byte before timing. One
warm-up run preceded 7 measured runs per tool/mode combination. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg -j1 | 11.757 | 11.048–12.427 | 972.6 |
| Fixed string: grip/gg -j4 | 13.073 | 12.158–13.289 | 874.7 |
| Fixed string: grip/gg default (-j4) | 13.680 | 13.180–15.144 | 835.9 |
| Fixed string: rg | 6.943 | 6.651–7.952 | 1646.9 |
| Fixed string: GNU grep | 5.157 | 4.782–5.848 | 2217.4 |
| Regex: grip/gg -j1 | 12.401 | 12.112–13.309 | 922.1 |
| Regex: grip/gg -j4 | 14.214 | 14.016–14.752 | 804.5 |
| Regex: grip/gg default (-j4) | 14.908 | 14.508–15.190 | 767.0 |
| Regex: rg | 7.977 | 6.700–8.505 | 1433.5 |
| Regex: GNU grep | 4.960 | 4.466–5.783 | 2305.6 |
| Context (-C 1): grip/gg -j1 | 21.198 | 20.641–22.177 | 539.4 |
| Context (-C 1): grip/gg -j4 (uses -j4) | 15.730 | 15.233–16.191 | 726.9 |
| Context (-C 1): rg | 7.430 | 7.148–9.160 | 1539.1 |
| Context (-C 1): GNU grep | 5.381 | 4.819–5.874 | 2125.0 |

The `-j1` / `-j4` median-time ratio was 0.90x for fixed
search and 0.87x for regex search; values above 1 indicate a lower
`-j4` median. At `-j4`, fixed search took 1.88x the
rg median and 2.54x the GNU grep median. Regex search took
1.78x the rg median and 2.87x the GNU grep median.
The automatic `-j4` median was 1.05x
the `-j4` median for fixed search and
1.05x for regex search, so the automatic count
did not select the fastest setting on this 192-file workload.
These figures show the measured scaling on this workload and host; they do not
predict speedup for other file sizes, storage, or CPU counts. In context mode,
the `-j4` request used 4 thread(s) and took 2.12x
the rg median and 2.92x the GNU grep median.

Raw samples in nanoseconds (run order):

- grip/gg -j1: 12392496 11757159 11749739 12427037 11620465 12007066 11047629
- grip/gg -j4: 13222619 12958432 13176737 12157669 13288880 12159390 13073444
- grip/gg default: 14109563 13188478 13179887 13730633 13679991 15144021 13292481
- rg: 6943299 7458122 6687062 7398771 6792734 7952446 6651491
- grep: 5596032 4782140 5156930 5134069 5606132 5848279 4943224

Raw regex samples in nanoseconds (run order):

- grip/gg -j1: 12757826 12111579 13144337 12401406 12131599 12296753 13309461
- grip/gg -j4: 14751590 14604207 14381090 14213765 14016301 14129073 14151034
- grip/gg default: 14959446 14938156 14508494 14907805 14886123 15190192 14580506
- rg: 8068579 6700492 7977047 7120284 8038628 7932296 8504970
- grep: 5458498 5658214 4737539 4887753 4959614 5783417 4466341

Raw `-C 1` context samples in nanoseconds (run order):

- grip/gg -j1: 20975230 20892047 21197835 20640730 21257797 22176601 21750760
- grip/gg -j4 (uses -j4): 15637644 15233103 15730497 15765617 16190940 15977674 15479580
- rg: 7250516 8075019 7429742 9159939 7302938 7148183 8270824
- grep: 5116808 5534710 5541651 5381296 5874349 4872522 4818871

This report measures fixed-string, regex, and one-line-context plain-text
search, not every ripgrep feature. See README.md for the current compatibility
differences.

## Profiled false-prefix selector check (2026-12-27)

The CLI regression uses the profiled `nexdle` token on every row of 24 files ×
25,000 rows (10,800,000 bytes). Fixed `needle`, literal regex `needle`, and
full regex `needle|target-[0-9]{2}` each returned status 1 with empty output;
the automatic selector stayed at one worker. Output and status matched a
single-worker run, ripgrep, and GNU grep. The same test script retains the
same-shape dense context control, which selects four workers and checks the
600,023 output lines. The regression passed on the existing source, so it
records the intended selector boundary without a source change.

One seven-sample screen compared automatic and explicit thread counts on that
false-prefix input and an equal-file-count dense control. The workload was
generated by `make benchmark`; fixed, regex, and context bytes and statuses
matched across Goose, ripgrep 16.0.0, and GNU grep 3.11. Ripgrep used four
threads. Times are medians in milliseconds:

| Workload | Mode | Goose `-j1` | Goose `-j4` | Goose automatic | ripgrep | GNU grep |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `nexdle` no-match | Fixed | 12.802 | 15.837 | 12.727 (`-j1`) | 8.194 | 10.972 |
| `nexdle` no-match | Full regex | 15.779 | 17.139 | 16.407 (`-j1`) | 7.968 | 14.891 |
| `nexdle` no-match | `-C 1` | 12.732 | 15.489 | 13.409 (`-j1`) | 8.194 | 12.877 |
| 50% dense | Fixed | 25.673 | 18.395 | 21.570 (`-j4`) | 14.930 | 4.021 |
| 50% dense | Full regex | 31.332 | 21.110 | 23.223 (`-j4`) | 19.103 | 3.639 |
| 50% dense | `-C 1` | 55.688 | 31.090 | 36.274 (`-j4`) | 29.203 | 3.621 |

The no-match sample supports keeping the selector at one thread: automatic
medians were 19.6% lower for fixed, 4.3% lower for regex, and 13.4% lower for
context than explicit four-worker medians. The dense
control confirms four workers beat one by 28.3%, 32.6%, and 44.1% for fixed,
regex, and context. Automatic dense timings were 10–17% slower than explicit
four-worker timings despite reporting the same worker count; that discrepancy
needs a separate, quieter follow-up before changing the sampler. At the time
of this short screen, unrelated compilation and video-decoding work was active,
so treat the rates as a selector screen rather than a source-performance
acceptance result. No scanner or worker-selection source was changed.

Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-profiled-false-prefix-49caa4c-20261227.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dense-control-49caa4c-20261227.md`

### Dense automatic-sampler follow-up (2026-12-27)

A three-round same-source screen compared automatic dense selection with an
explicit four-worker request on the 24-file, 50%-match workload. Both selected
four workers. Output bytes and exit status matched for fixed, regex, and
context modes across grip/gg, ripgrep, and GNU grep. Median-of-seven samples
were 17.963 ms fixed, 19.658 ms regex, and 31.923 ms context for explicit
`-j4`; automatic medians were 21.265, 23.886, and 36.654 ms respectively
(18.4%, 21.5%, and 14.8% slower). The context ranges were especially wide
(27.811–93.407 ms for explicit `-j4`; 31.548–76.411 ms automatic), and fixed
and regex ranges overlapped. This screen therefore does not isolate the
sampler as the cause or justify changing the selector. Keep the profiled
false-prefix no-match control at one worker while investigating a safer
startup path.

In the alternating same-source rounds, baseline/current medians moved -2.0%
fixed, -2.2% regex, and -5.9% context, while automatic fixed/regex moved
-7.1%/-4.5%. Those shifts show measurable host/run-order variation even
without a source change. The comparison was pinned to CPUs 8, 10, 11, and 12;
all raw samples, ranges, controls, and commands are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-dense-selector-paired-e9425e2-20261227.md`.

### Pinned 10.8 MB sampler recheck (2026-12-28)

Three interleaved rounds rechecked the dense automatic-selection gap and its
false-prefix no-match control on source `c7710fe`. Each corpus used 24 files ×
25,000 rows (11.4 MB), one warm-up and seven timed samples per tool. The dense
input matched `needle` every other row. The no-match input used `nexdle` every
other row, with no true match. All fixed, regex, and context output bytes and
exit statuses matched across grip/gg, ripgrep 16.0.0, and GNU grep 3.11. The
benchmark tools were pinned to CPUs 8, 10, 12, and 13. Automatic selection
chose four workers for dense input and one for the false-prefix control.

Dense median times by round (ms):

| Mode | Explicit `-j4` | Automatic | Median paired automatic change |
| --- | --- | --- | ---: |
| Fixed | 21.049 / 22.555 / 24.523 | 23.531 / 24.769 / 26.812 | +9.8% |
| Regex | 22.659 / 23.618 / 26.119 | 27.271 / 27.012 / 28.533 | +14.4% |
| Context `-C 1` | 39.118 / 38.893 / 38.588 | 41.447 / 42.784 / 43.070 | +10.0% |

False-prefix median times by round (ms):

| Mode | Explicit `-j1` | Explicit `-j4` | Automatic (`-j1`) | Median paired automatic change vs `-j4` |
| --- | --- | --- | --- | ---: |
| Fixed | 11.666 / 11.348 / 10.828 | 18.039 / 15.063 / 14.114 | 12.600 / 12.585 / 12.372 | -16.4% |
| Regex | 14.376 / 12.852 / 11.899 | 18.159 / 15.789 / 16.682 | 14.529 / 13.471 / 13.262 | -20.0% |
| Context `-C 1` | 12.823 / 10.960 / 10.370 | 15.401 / 15.350 / 14.915 | 12.566 / 11.959 / 12.512 | -18.4% |

The dense overhead persisted across all three rounds even though the automatic
and explicit runs selected four workers; sampler work is now the leading
follow-up candidate, but no selector change is accepted yet. Automatic
false-prefix selection remained at one worker and was faster than explicit
four-worker search. Relative to explicit one-worker search, automatic
false-prefix medians changed +10.9% fixed, +4.8% regex, and +9.1% context,
with visible round drift. The next test-first candidate should reduce or reuse
the sample work while preserving the one-worker false-prefix behavior, then
repeat these paired controls before deciding.

The search-only pinned wrapper `make benchmark-pinned BENCH_CPUS=...` avoids the
comparison runner's unrelated 25,000-entry listing fixture and records CPU
affinity and source commit in each report. The first run took about 1:50
including a stale main-binary rebuild; the next five took 3–8 seconds each.
Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dense-selector-r1-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-selector-false-prefix-r1-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dense-selector-r2-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-selector-false-prefix-r2-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dense-selector-r3-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-selector-false-prefix-r3-20261228.md`

### One-file high-density selector sample (2026-12-28)

The selector now accepts a one-file output-density sample only when emitted
output is at least 75% of sampled input bytes. This lets a clearly dense search
start parallel processing after its first serial file. The ordinary two-file
sample retains its existing 20% threshold, and empty-output samples still
cannot enable workers.

The internal regression was added before the implementation and failed on the
published source with `very dense one-file output did not enable workers`.
After the change, `heavy TARGET=test-internals` passed in 98.90s after a 87.52s
expected-red run; both had zero scheduler wait. `make format-check` and
`git diff --check` passed. `heavy TARGET=build-main` took 125.01s. The end-to-end
`heavy TARGET=test-parallel-search` passed after a 36.47s scheduler wait and
ran for 363.67s while building its base and two PCRE2 helper variants. Its
dense fixed/regex/context cases selected workers and matched byte-for-byte;
its `nexdle` false-prefix fixed, literal-regex, and full-regex cases retained
empty output, status 1, and one worker.

Three pinned search-only rounds used CPUs 8, 10, 12, and 13, with 24 files ×
25,000 rows (11,400,000 bytes), one warm-up, and seven timed samples per tool
and mode. The dense corpus matched `needle` every other row. The equal-size
false-prefix control used `nexdle` on every row and had no matches. Fixed,
`needle|target-[0-9]{2}` regex, and line-numbered `-C 1` output and exit status
matched grip/gg, ripgrep 16.0.0, and GNU grep 3.11 in all six runs. Automatic
selection used four workers for the dense corpus and one for the no-match
control.

The table compares each round's automatic median against its explicit `-j4`
median, then reports the median of those three percentages. Positive values
mean automatic selection was slower. The published-source values are the
preceding `c7710fe` three-round screen above; candidate values use the same
corpus, CPUs, and settings in separate later rounds, so small differences are
not interleaved causal estimates.

| Mode | Published source auto penalty | One-sample candidate auto penalty |
| --- | ---: | ---: |
| Fixed | +9.8% | +7.4% |
| Regex | +14.4% | +2.5% |
| Context `-C 1` | +10.0% | +2.6% |

The candidate reduced the median automatic penalty in all three modes, with
the clearest change in regex and context. Per-round timing ranges overlap and
host load varied, so treat the fixed improvement as modest. Keep this targeted
selector change; it does not eliminate the dense automatic-vs-`-j4` gap.
Automatic false-prefix runs continued to favor one worker and remained faster
than explicit `-j4` in the median for fixed, regex, and context. Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-sample-selector-dense-r1-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-sample-selector-false-prefix-r1-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-sample-selector-dense-r2-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-sample-selector-false-prefix-r2-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-sample-selector-dense-r3-20261228.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-sample-selector-false-prefix-r3-20261228.md`

### Current-source high-collision CPU profile (2026-12-28)

GNU gprofng 2.42 profiled published source `0644ecb` on 24 files × 2,500,000
rows (1,189,000,002 bytes), with the `nexdle` false prefix on every row.
Fixed, full-regex, and line-numbered `-C 1` modes used one search thread and
20 repeated path arguments per mode; a separate traversal fixture used 25,000
empty files. The 1 ms sampling data is diagnostic, not an uninstrumented
throughput comparison. Collection took 10.996s fixed, 17.843s regex, 12.941s
context, and 9.070s traversal, with 109/176/128/88 ms of sampled CPU.

Fixed search attributed 39.45% to reads, 22.02% to the AVX2 pair/NUL scan,
15.60% to `gs_memeq`, and 11.93% to sparse-candidate processing. Regex
attributed 40.91% exclusive (63.64% inclusive) to `regex_find_end`, 30.68% to
reads, and 22.73% to `gs_scan_pair`. Context attributed 39.84% to reads and
34.38% exclusive (57.03% inclusive) to the AVX2 fixed/line-count scan. The
traversal sample contained 88 ms total CPU: 45.45% syscalls and 31.82% directory
name heapsort. These results do not establish a new source candidate: the
regex matcher was already the leading sample in the prior repeat-20 profile,
and the relevant AVX2 byte-set, regex-prefix, match-only, and candidate-density
experiments are already documented as rejected. The low traversal sample is
also insufficient to justify another sort change. Profile raw data:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-candidate-0644ecb-120m-repeat20-20261228.md`

Next distinct measurement: profile raw PCRE2 (`-P`) separately before choosing
another implementation candidate.

### Current-source raw PCRE2 high-collision CPU profile (2026-12-28)

GNU gprofng 2.42 profiled published source `508eec6` with raw `-P` on the same
24-file, 60-million-row, 1,189,000,002-byte `nexdle` false-prefix corpus. The
pattern was `needle|target-[0-9]{2}`, search used one thread, and each path was
passed 20 times (480 file arguments). The instrumented collection took
159.956s and yielded 1.594s of sampled CPU. This is a diagnostic profile, not a
throughput comparison.

`pcre2_match_8` accounted for 25.22% exclusive (56.15% inclusive), with another
native PCRE2 symbol at 21.89% exclusive. Goose's `gripgrep_pcre2_find` wrapper
was 0.75% exclusive (58.66% inclusive); `process_line` was 11.73% exclusive,
and the existing `gs_scan_any` scan was 4.20%. The measured cost is centered in
the native matcher rather than an obvious Goose wrapper path, so the profile
does not support a new Goose-side source optimization. Before selecting any
candidate, compare current end-to-end raw `-P` output, status, and rates with
ripgrep and GNU grep on equivalent false-prefix and dense inputs. Full profile:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-pcre2-508eec6-120m-repeat20-20261228.md`

### End-to-end raw PCRE2 current-source comparison (2026-12-28)

The pinned `benchmark-pcre2-goose-cli-pinned` target used CPU 8, 24 files ×
25,000 rows, one search thread for each tool, one warm-up, and seven timed
warm-cache samples per tool and scenario. It used
`needle|target-[0-9]{2}` and checked no-match, sparse, 50%-dense, false-prefix,
and repeated-suffix inputs. Sorted output lines and exit statuses matched for
the Goose baseline, Goose candidate, ripgrep, and GNU grep in all five cases.
The baseline was source `0644ecb`; candidate source `2f8c0ab` changes only
documentation, so the same-source baseline is a timing control, not a source
optimization comparison. The unpaired candidate/baseline median changes were
about +1%, +3%, +15%, -3%, and -1%; every range overlapped.

Throughput in MiB/s (higher is faster):

| Scenario | grip/gg current | ripgrep | GNU grep | grip/gg slower than ripgrep | grip/gg slower than GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| No match | 181.3 | 475.9 | 388.6 | 2.63× | 2.14× |
| Sparse | 167.1 | 434.7 | 3,323.8 | 2.60× | 19.89× |
| Dense, 50% matches | 61.7 | 170.9 | 2,705.3 | 2.77× | 43.87× |
| False prefix, one final match | 175.1 | 457.7 | 374.9 | 2.61× | 2.14× |
| Repeated suffix, one final match | 151.3 | 349.0 | 327.5 | 2.31× | 2.16× |

The CLI versions were Goose v2026.5, ripgrep 16.0.0, and GNU grep 3.11. The
profiled grip/gg build used the installed PCRE2 10.42-4ubuntu2.2 library, while
`rg --pcre2-version` reported PCRE2 10.45; the comparison therefore includes
an engine-version difference. The benchmark target waited 0s and ran for
117.68s, including a 103.225s baseline build. These measurements
confirm raw `-P` remains slower than ripgrep in every tested workload and far
slower than GNU grep on match-heavy input. Combined with the current profile,
they identify native PCRE2 matching as a large cost but do not establish a new
Goose-side optimization. The rejected JIT experiment already showed a dense
gain with a repeated-suffix regression; do not repeat it without a selective
design and new evidence. Full samples and ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-throughput-0644ecb-2f8c0ab-cpu8-r1-20261228.md`

### 120 MB selector scale controls (2026-12-27)

Two 24-file, six-million-row screens checked the selector on a larger input.
The false-prefix corpus had `nexdle` on every row and no true matches; the
dense corpus matched `needle` on every other row. All fixed, regex, and
context outputs and exit statuses matched across grip/gg, ripgrep, and GNU
grep. Each file is about 4.5 MB, above the existing 1 MiB per-file threshold,
so automatic selection chooses four workers before sampling match density.
That is why the large false-prefix no-match case uses four workers while the
10.8 MB total / 450 KB-per-file no-match control stays at one.

Median wall times in milliseconds (warm cache):

| False-prefix no-match | Goose `-j1` | Goose `-j4` | Goose automatic | ripgrep | GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed | 60.757 | 30.217 | 31.764 | 16.614 | 96.716 |
| Regex | 84.959 | 38.313 | 39.091 | 16.560 | 113.703 |
| Context `-C 1` | 67.585 | 30.479 | 31.157 | 17.198 | 122.549 |

| 50% dense | Goose `-j1` | Goose `-j4` | Goose automatic | ripgrep | GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed | 184.094 | 74.465 | 76.137 | 95.866 | 3.854 |
| Regex | 232.644 | 84.989 | 85.402 | 125.872 | 3.692 |
| Context `-C 1` | 491.654 | 223.461 | 226.294 | 225.110 | 3.944 |

Automatic medians were within 0.5–5.1% of explicit `-j4` across these six
cases. For the 120 MB no-match input, `-j4` was 2.0–2.2× faster than `-j1`.
On the dense input, four-worker grip/gg beat ripgrep on fixed and regex, and
was near ripgrep for context. GNU grep's dense medians were 3.7–3.9 ms while
writing 194–195 MB of output; this large contrast is recorded as observed and
needs a quieter repeat before drawing a general throughput conclusion. These
un-pinned screens diagnose the size threshold and worker choice; they do not
resolve the smaller dense sampler gap, so no selector source change was made.

Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-profiled-false-prefix-120mb-e9425e2-20261227.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dense-control-120mb-e9425e2-20261227.md`

## Earlier sparse-scan comparison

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
gains. Context was unchanged within measurement noise in these comparisons;
the later multi-file context worker change is measured below.

## Multi-file context parallelism

Commit `6e774ef` enables file workers for multi-file context searches and
serializes completed-file output so context separators remain intact. Against
`864390c`, the comparison used the same 192-file, 600,000-line corpus, seven
warm-cache samples per round, and three alternating rounds. Output matched
byte-for-byte across grip/gg, ripgrep, and GNU grep.

| Mode (`-j4`) | Baseline `864390c` (ms) | `6e774ef` (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed string | 13.790 | 13.933 | +1.0% |
| Regex | 14.642 | 14.666 | +0.2% |
| Context (`-C 1`) | 23.784 (fell back to `-j1`) | 16.356 (used four threads) | -31.2% |

Fixed and regex stayed within measurement noise. The change cuts `-j4` context
time by about one-third on this workload; it remains roughly 2x ripgrep and
2.9x GNU grep. Context now uses the requested workers on multi-file searches.

## Earlier performance follow-ups

Plain fixed-string `--count` now consumes the already-sorted rare-pair
candidates directly. It verifies each full literal and advances past the
matching record without walking backward to that record's start or invoking
the output-oriented line handler. Internal coverage checks repeated hits on a
line, a false pair, resumed input, and an unterminated tail; the chunk-boundary
CLI suite also matched ripgrep's count output. On 24 files / 11.4 MB with
300,000 fixed matches, three alternating rounds of seven warm-cache samples
improved the count-only fixed median by 15.0% (11.351 to 9.650 ms) against
`310830d`. Regex count changed -1.0%; full-output fixed, regex, and context
controls changed -2.0%, -2.8%, and -5.3%. Count outputs were byte-identical
across grip/gg, ripgrep, and GNU grep. Full measurements:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-countopt-20261222.md`.

Inlining the validated fixed-candidate bookkeeping and print call was screened
to remove a large wrapper call from the non-count hot loop. Internal and
chunk-boundary parity passed, but a pinned three-round comparison against
`9f55803` on the dense 24-file / 11.4 MB workload regressed fixed output
6.8% (14.126 to 15.086 ms) and regex output 5.9% (16.357 to 17.327 ms);
context changed +0.7%, and count controls also moved slower. The candidate was
removed. Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-output-inline-dense-12mb-20261222.md`.

A base-100 digit-pair formatter was tested for nonnegative line and column
numbers to reduce the per-digit division and append work in dense numbered
context output. It passed decimal edge cases and byte-for-byte output checks,
but three paired rounds on 24 files / 119 MB with 50% matching rows measured
round-median changes of +8.8% fixed, -1.0% regex, and -0.1% numbered context
versus `4fcd7ca`; fixed and regex were controls, and context had no measurable
gain. The source optimization was removed. Tests covering zero, digit-pair
boundaries, `u64` maximum, and signed printer values remain. Full per-round
samples and environment details: `/home/kyz/.local/state/codex/benchmarks/gripgrep-decimal-format-dense-120mb-20261222.md`.

A test-first colorized-integer candidate routed nonnegative line, column, and
byte numbers through the existing fixed-array decimal formatter. Its
decimal-boundary, negative-value, zero, maximum-signed-value, and ANSI tests
passed. A pinned, forced-color comparison against `7c26161` used 24 files ×
250,000 rows (119,011,953 bytes), with `needle` every 2 lines, `target-42`
every 251 lines, and line-numbered `-C 1` context. In all three rounds, fixed,
regex, and context output matched ripgrep and GNU grep after ANSI color
normalization, and exit statuses matched. The context request used one worker
on both revisions; color mode forces that path despite the four-thread request.

| Mode | Baseline median (ms) | Candidate median (ms) | Change | Candidate throughput; `rg`; GNU grep (MiB/s) |
| --- | ---: | ---: | ---: | ---: |
| Fixed `-j4` | 967.110 | 954.573 | -1.3% | 109.9; 819.6; 24,755.2 |
| Regex `-j4` | 1,238.425 | 1,279.247 | +3.3% | 88.9; 567.3; 22,984.0 |
| Context `-C 1` (`-j4` request, one worker) | 1,469.846 | 1,468.836 | -0.1% | 76.6; 434.3; 21,056.9 |

Fixed rounds changed +1.7%, -2.6%, and +6.8%; regex changed +3.3%, +8.8%,
and +2.6%; context changed -1.5%, -1.0%, and +5.8%. Default-thread fixed
changed +0.4%, default regex +4.2%, and ignore walking +3.6%. The small fixed
median change was inconsistent, context was flat, and regex regressed, so the
two-line source candidate was removed. Keep its characterization tests.
The comparison waited 272.45s for the exclusive benchmark slot and ran
2446.63s. Full samples, ranges, commands, and method:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-colorized-integer-120mb-7c26161-20261226.md`.

For ordinary case-sensitive fixed searches, an AVX2 helper can find the
configured rare byte-pair candidate while checking the whole raw chunk for
NULs. This replaces separate binary-detection and sparse-candidate passes for
eligible chunks of at least 128 bytes. Count-only searches stay on the old path:
an initial fused-count trial regressed fixed count by 5.4%, while a follow-up
with the gate enabled measured count fixed +0.7% and count regex +1.1% across
the paired-round medians. The helper is runtime-dispatched and the old Goose
path remains the fallback when AVX2 is unavailable.

Exhaustive pair offsets/distances and NUL positions around vector and chunk
edges passed internal parity tests. `make test-search-chunk-boundary`,
`make test-internals`, and the full `make test-32` suite passed. On 24 files /
120 MiB with no matches, a repeated paired comparison improved fixed search
12.4% (22.971 to 20.116 ms) and `-C 1` context 8.6% (22.656 to 20.712 ms).
The first comparison showed smaller fixed/context gains of 6.3%/1.7%; a sparse
hit run was essentially flat (-1.0% fixed, -1.1% regex, -1.4% context), as was
the dense run (-3.5% fixed, -0.8% regex, -1.2% context). Regex and traversal
changes are controls, not attributed to this helper. The result improves the
large no-match case but does not close the overall gap: grip/gg still measured
1.40x/6.77x ripgrep/GNU grep for fixed search, 1.37x/7.76x for regex, and
1.41x/8.64x for context on the corresponding 120 MiB comparison. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-pair-nul-nomatch-120mb-equal4-20261221.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-pair-nul-nomatch-repeat-120mb-equal4-20261221.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-pair-nul-sparse-120mb-equal4-20261221.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-pair-nul-dense-120mb-equal4-20261221.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-pair-nul-count-sparse-120mb-equal4-20261221.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-pair-nul-count-gated-sparse-120mb-equal4-20261221.md`.

A final raw-file chunk now skips exact line-count and before-context metadata
updates when the candidate scan found no match and pending after-context is
complete. The optimization is limited to uncompressed raw input; a final tail
with a candidate still reaches the EOF matcher. Internal tests and the
chunk-boundary CLI suite passed fixed and regex comparisons with ripgrep,
including final-tail matches and unmatched tails. The published source `afd5c83`
was then rebuilt from archived source and compared with its parent `070fb4a` in
three alternating rounds, with seven warm-cache samples per mode. Both builds
passed byte-for-byte output checks on 24 files × 250,000 rows (125,000,001
bytes), pinned to CPUs 8, 11, 12, and 15 with equal `-j4` settings. In the
no-match case, median-of-round medians changed fixed search from 21.370 to
20.250 ms (-5.2%), regex from 21.930 to 22.137 ms (+0.9%), and context from
28.669 to 26.686 ms (-6.9%). Default-thread fixed/regex changed -8.8%/-10.8%;
ignore walking changed +2.2%. Context was faster in two of three paired rounds,
but fixed search also improved, so the context result is directional rather
than isolated.

The sparse-hit corpus emitted a match every 170,000 global rows (35 hits total
across 24 files) and 138 context lines. Context changed from 27.853 to 27.492 ms
(-1.3%) but was slower in two of three rounds; fixed changed +4.7%, regex -2.7%,
and ignore walking -12.7%. Treat the sparse-hit result as effectively flat with
visible round/control movement. These exact-source results do not establish a
broad speedup; they support keeping the final-tail shortcut as a narrow
no-match optimization without a median context regression on sparse hits.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-final-tail-no-match-exact-120mb-20261223.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-final-tail-one-hit-exact-120mb-20261223.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-final-tail-no-match-120mb-equal4-20261221.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-final-tail-one-hit-120mb-equal4-20261221.md`.

An initial-read reuse candidate cached the first ordinary-file chunk for both
encoding detection and search and reused one dynamic buffer for later chunks.
It passed the focused chunk, byte-limit, UTF-16 BOM, and mmap parity checks, but
did not improve throughput broadly. Against `8ff30c6`, three paired rounds on
192 sparse files (600,000 lines) measured fixed search -9.0%, regex +1.0%, and
`-C 1` context +2.2%. On 24 files / 120 MiB with no matches, the changes were
fixed +2.1%, regex +2.1%, and context +9.7%. The source change was rejected;
the focused correctness cases remain in `scripts/test_search_chunk_boundary.sh`.
Reports: `/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-read-buffer-sparse-192files-20261220.md`
and `/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-read-buffer-nomatch-120mb-20261220.md`.

A later initial-read reuse experiment (2026-12-27) read the first ordinary-file
chunk once for both encoding detection and search. Output and exit status
matched the published `131ad8e` baseline, ripgrep, and GNU grep. On 8,192
single-line files, the uncapped version improved sparse fixed/regex/context
`-j4` medians by 22–26%; the dense control also improved, but default behavior
and the ignore-walk control varied. On 24 files × 50,000 rows with 70,588
false-prefix collisions and no matches, it regressed fixed/regex/context
`-j4` by 15.0%/21.7%/15.3%. A 4 KiB file-size gate still regressed those large
`-j4` modes by 13.4%/15.6%/6.9%; a 4 KiB initial-read cap regressed them by
roughly 3–13%, including count-only modes. The separate `-P` screen was mixed:
candidate/baseline median ratios were 1.22× no-match, 1.08× sparse, 1.07× dense,
0.97× false-prefix, and 1.01× repeated-suffix. The source candidate was
removed. A large matched-context comparison also exposed an existing parity
failure between default and explicit-thread output (one extra `--` separator),
so that case remains blocked until the harness or behavior is resolved.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-chunk-final-sparse-8192-collision-20261227.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-chunk-final-dense-8192-control-20261227.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-chunk-final-multichunk-24x50000-falseprefix-no-match-20261227.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-chunk-gated-multichunk-24x50000-falseprefix-no-match-20261227.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-chunk-capped4k-multichunk-24x50000-falseprefix-no-match-20261227.md`,
and `/home/kyz/.local/state/codex/benchmarks/gripgrep-initial-chunk-pcre2-final-20261227.log`.

A 4 MiB ordinary-file chunk was also tested against the published 1 MiB chunk
on a 24-file, 120 MiB no-match corpus. Boundary, byte-limit, UTF-16 BOM, and
context parity passed, but paired three-round medians regressed fixed search
18.5%, regex 9.2%, and context 17.0%. The larger chunk was removed without
running the sparse comparison because it already lost in all three modes.
Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-chunk4-nomatch-120mb-20261220.md`.

At the same checkpoint, eight requested workers were slower than the automatic
four-worker default on the same 120 MiB no-match workload: fixed was 28.480 ms
versus 26.297 ms (+8.3%), and regex was 31.281 ms versus 27.956 ms (+11.9%).
The automatic cap remains four. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-workers-8-nomatch-120mb-20261220.md`.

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

A 2026-12-20 persistent-descriptor reader trial replaced repeated stdio range
opens with `pread64` after the first 1 MiB. Paired three-round 192-file runs
showed mixed changes: sparse fixed +0.4%, regex -0.9%, and context +1.8%; dense
fixed -2.1%, regex -0.3%, and context -0.4%. On the 120 MiB no-match corpus,
the first run measured fixed -1.4%, regex -0.2%, context -3.7%, and ignore
walking +1.1%. A repeat after the 32-bit ABI and descriptor-cleanup fixes
measured fixed +3.1%, regex -1.1%, context -0.5%, and ignore walking -2.9%.
The fixed-search result reversed and the search-mode deltas were small, so the
reader implementation was removed rather than treated as a throughput gain.
Both 32-bit issues were caught by the test suite. Full paired reports remain
under `/home/kyz/.local/state/codex/benchmarks/gripgrep-simd-tie-*` and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-reader-postabi-120mb-20261220.md`.

A 2026-12-20 traversal checkpoint stores the already-known file/directory kind
in the existing pending-path tag. Recursive discovery no longer repeats
`is_dir` and `file_exists` checks when dequeuing each child. Against `a12aee2`,
three paired runs over 5,000 ignored and 5,000 visible files reduced Goose
ignore-walk medians by 19.9%–23.3% (72.453 to 56.903 ms on the sparse run,
71.636 to 57.406 ms on the dense run, and 70.230 to 53.840 ms on the dense
repeat). All runs listed the same 5,000 paths as ripgrep. Fixed, regex, and
context search deltas varied across those paired runs; the trials do not
establish a scan-throughput improvement. No matcher or file-reading loop was
changed. Native and i686 test suites, including the new nested traversal,
explicit-file, and `--one-file-system` parity cases, pass. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-traversal-compact-sparse-20261220.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-traversal-compact-dense-20261220.md`,
and `/home/kyz/.local/state/codex/benchmarks/gripgrep-traversal-compact-dense-repeat-20261220.md`.

A single-byte `find` replacement for the generic record-terminator byte-set
scan was rejected on 2026-12-20. On the 120 MiB zero-match corpus, its
three-round medians versus `b3deb24` were 1.9% faster fixed, 3.0% faster regex,
and 43.5% slower context; ignore walking was 4.4% slower. The large, repeated
context regression outweighs the small scan changes, so the generic
`find_any` path remains. Added parity coverage for the final unterminated
NUL-data record. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-byte-terminator-120mb-20261220.md`.

A separate fixed-matcher trial replaced the SIMD-backed two-byte candidate
scan with a single-byte `find` plus scalar suffix comparison when the pattern
had a unique first byte and a favorable skip-table heuristic. The new internal
parity cases passed, as did the fixed/regex/context CLI output comparisons.
However, three paired one-worker rounds on 192 sparse files measured fixed
search +44.3%, +99.9%, and +47.2% slower (median of round medians +55.5%) and
context +8.0%, +46.4%, and +27.0% slower (+32.4%). Regex was the control at
-1.9% by its median of round medians; ignore walking changed +4.7%. The host
was busy, but fixed and context regressed in every paired round, so the
single-byte candidate was removed and the two-byte scan retained. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-byte-fixed-scan-equal1-sparse-192files-20261220.md`.

A word-wise two-byte candidate scan was also tested against `512f010` on the
same 192-file sparse corpus. Exhaustive pair/start-offset checks and output
parity passed, but three paired rounds regressed fixed search by 27.3% and
context by 19.3%; regex changed +3.3% as a control. Fixed and context were
slower in each round, so the experiment was removed and the existing
SIMD-backed `find_pair` path retained. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-wordwise-pair-sparse-equal1-20261220.md`.

A fixed-search candidate routed case-sensitive substring lookups through
glibc `memmem`. The Goose boundary and embedded-NUL tests, internal suite, and
fixed/regex/context byte-output checks passed. On the 120 MiB, 24-file corpus,
three alternating paired rounds regressed fixed search by 13.4% at the median
of round medians (21.198 to 24.038 ms) and context by 14.0% (31.933 to
36.414 ms). Regex changed +1.5% with round deltas from -5.5% to +7.3%; ignore
walking changed +0.1%. Fixed and context were slower in all three rounds, so
the libc path was removed and the existing Goose `find_pair` matcher retained.
The host was busy with Firefox, browser workers, and ClickHouse during the run.
Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-memmem-fast-fixed-120mb-equal4-20261221.md`.

An opt-in native-target GCC build was measured on the Ryzen 9 5950X with the
same source (`5a58142`) and one worker in both builds. Three paired rounds on
the 192-file, 600,000-row sparse corpus passed byte-for-byte output checks for
fixed, regex, and context modes. The median of round medians changed as
follows:

| Mode | Default GCC (ms) | Native GCC (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed string | 13.137 | 12.452 | -5.2% |
| Regex | 13.445 | 12.296 | -8.5% |
| Context (`-C 1`) | 26.939 | 25.816 | -4.2% |
| Ignore walk | 57.439 | 55.980 | -2.5% |

The native build still trailed both `rg` and GNU `grep` on this corpus. The
host-specific `make build-native` target is opt-in and writes `build/gg-native`;
the portable build flags remain the default. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-native-gcc-march-native-equal1-sparse-192files-20261220.md`.

A scalar summary of record terminators in the unmatched context tail was also
tested with an adaptive case-sensitive fixed prefilter. On 24 files × 250,000
rows with no matches, the first pinned equal-one-worker comparison showed
context baseline/current times of 99.137/156.708, 67.463/152.693, and
63.463/177.564 ms across three rounds. The scalar summary was removed and the
existing SIMD-backed record-terminator loop restored. Focused internal and
chunk-boundary tests pass. A rerun with the adaptive prefilter still present
had paired fixed/regex/context changes of +3.9%/+11.6%/+8.5%,
-26.3%/-30.8%/-26.6%, and +13.2%/+12.3%/+13.2%; ignore walking changed
-10.1%. An `llama-server` used about 11 CPUs during this run, and the controls
moved with the search modes, so no gain is attributed to the fixed prefilter.
The prefilter was restored to the published two-byte candidate scan after the
one- and four-worker comparisons also showed no consistent improvement. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-summary-nomatch-120mb-equal1-20261220-run1.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-summary-removed-nomatch-120mb-equal1-20261220-run1.md`.

The 2026-12-20 CPU profile target now accepts file count, rows per file, and
match intervals so profiling can run beyond the earlier 12 MiB fixture. On a
warm 120 MiB corpus, 20 instrumented scans per mode were profiled with both
sparse matches and no matches. The no-match fixed and regex profiles collected
only 15–16 timer samples each, too few to rank individual functions. The
no-match context profile attributed 29.5% of its sampled time to `gs_scan_any`
and 15.0% to `gs_memcpy`, with 120,004,320 and 120,028,680 calls respectively
across 20 runs. The sparse context profile sampled time in `print_context_line`
(50.2%), `gs_scan_any` (20.4%), and `gs_memcpy` (12.1%). These gprof results are
instrumented, coarse, and specific to this generated corpus; use them to select
scan and context candidates, then decide with uninstrumented paired benchmarks.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-profile-120mb-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-profile-120mb-no-match-20261220.md`.

A line-number-aware sparse-candidate trial added a bulk newline counter so
fixed and regex searches could skip per-record dispatch when finding sparse
hits. The chunk-boundary parity suite and internal tests passed. Against
`55bfd4b`, three paired rounds on a 192-file sparse corpus measured fixed
1.6% slower and regex 1.2% slower; on a 24-file, 120 MiB zero-match corpus,
fixed was 1.5% faster and regex 1.2% faster. Context showed no repeatable
improvement. The small no-match changes did not offset sparse-hit regressions,
so the source trial was removed. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-line-number-candidates-192files-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-line-number-candidates-no-match-120mb-20261220.md`.

A Goose `-O1` versus `-O2` build comparison used identical source commit
`2086f27`, 192 sparse files / 600,000 rows, four workers for Goose and
ripgrep, and three paired rounds of seven warm-cache samples. Fixed, regex,
context, and ignore-walk outputs matched. Median-of-round changes for `-O1`
were -2.4% fixed, +2.9% regex, -0.8% context, and -1.7% ignore walking;
individual rounds varied in direction, so these small mixed changes do not
justify changing the `-O2` default. The benchmark target now checks that the
baseline and working-tree `src/` trees are identical before comparing compiler
levels. An earlier equal-one-worker no-match run was noisy under concurrent
CPU load and is not used to claim a gain. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-inline-o1-vs-o2-sparse-192files-equal4-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-inline-o1-vs-o2-120mb-equal1-20261220.md`.

## Thread-count sweep

Seven-sample comparisons show no single worker count wins across these corpus
shapes. On 192 sparse 12 MiB files, fixed/regex medians were 12.681/13.677 ms
at `-j1`, 15.567/15.594 ms at `-j2`, and 15.431/17.216 ms with the default
`-j4`; context was 24.938 ms at `-j1` and 20.030 ms at `-j2`. On 24 zero-match
120 MiB files, fixed/regex were 40.782/42.760 ms at `-j1`, 28.607/29.748 ms
at `-j2`, and 25.283/27.678 ms at default `-j4`. Context was 118.138 ms at
`-j1` and 69.734 ms at `-j2`; a separate `-j4` run measured 44.336 ms.

The 32-logical-CPU host was busy during these runs (`llama-server` used about
10 CPUs, and several other processes were active); sample ranges widened. The
results are directional: small-file fixed/regex work favors one worker, while
larger no-match and context searches benefit from more. At this point no global
default change was justified; the later adaptive-default result is recorded
below. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-threads-2-sparse-192files-20261220.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-threads-2-no-match-120mb-20261220.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-threads-4-no-match-120mb-20261220.md`.

A pinned follow-up on the 24-file, 125 MB no-match workload measured eight
workers against the automatic four-worker mode. Fixed search medians were
28.021 ms at `-j8` and 24.614 ms at default `-j4` (+13.8%); regex was
28.737 ms and 26.439 ms (+8.7%). Their sample ranges overlap, so treat these
as directional evidence against raising the automatic cap, not a universal
worker-count result. The run measured context at `-j8` (26.875 ms) but did not
include a same-run `-j4` context row. No worker-count source change was made.
Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-threads-8-nomatch-120mb-equal8-20261221.md`.

## Chunk-level context candidate scan

The plain fixed-string and eligible default-regex context path now finds match
candidates across each reader chunk and keeps the existing record-by-record
context printer for matching and nearby records. With at most one line of
before-context and no pending after-context, a chunk with no candidates only
counts its complete records and retains the last complete record for a later
match. Empty-match or cross-record regex candidates fall back to the
per-record matcher. Other modes keep the existing path.

Three paired rounds against `a54cc23` used a 24-file, 6,000,000-line
no-match corpus (125,000,001 bytes). All outputs matched byte-for-byte and
contained zero lines. The `-j4 -C 1` context medians changed from 44.482 to
31.590 ms (-29.0%), 41.923 to 29.589 ms (-29.4%), and 43.822 to 28.557 ms
(-34.8%); the median of round medians improved 32.5%. Fixed and regex changed
-2.5% each, within run-to-run noise. A separate sparse 12 MiB context run
verified 23,759 output lines and measured -1.7% by median of round medians;
its individual round changes varied, so treat that case as neutral. The sparse
report's older filename includes `120mb`, but its corpus was 11,990,487 bytes.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-tail-no-match-120mb-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-tail-sparse-120mb-20261220.md`.

A follow-up limits line-counter work when one before-context line is needed and
line numbers, columns, and byte offsets are not requested. It caps skipped-line
counters after the context window has ended and retains the last preceding
record; metadata-printing modes keep exact counters. Three paired, equal-one-
worker rounds against `b15ef99` passed byte-for-byte output checks:

- On 24 files / 6,000,000 rows / 125,000,001 bytes with no matches, metadata-free
  `-C 1` context improved from 59.280 ms to 35.959 ms (-39.3%). Both outputs
  were empty. Fixed and regex controls moved +1.7% and +4.3% in this run.
- On 192 files / 600,000 rows / 11,990,487 bytes with sparse matches, metadata-
  free context output (23,756 lines) improved from 23.667 ms to 12.557 ms
  (-46.9%). Fixed and regex controls moved -5.0% and -1.9%.
- With line numbers enabled on the sparse corpus, context changed from 25.717
  ms to 25.023 ms (-2.7%); the exact-counter path remains active.

The uninstrumented results support the metadata-free context optimization. The
fixed and regex controls varied between corpora and are not attributed to it.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-skip-no-match-120mb-metadatafree-20261220.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-skip-sparse-192files-metadatafree-20261220.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-skip-sparse-192files-line-numbers-20261220.md`.

## Word-wise line-number context counting

The line-numbered one-before-context path now counts record terminators in
eight-byte words when it skips unmatched prefixes and tails. The equality mask
is exact for every byte value; a focused internal test compares it with the
scalar counter across byte values, slice lengths, and alignments. Existing
multi-chunk context cases still verify numbered output against ripgrep and the
line-buffered path.

Three paired equal-one-worker rounds against `01237f9` used the same 192-file,
600,000-row sparse corpus with line numbers enabled for context. Fixed, regex,
and context output matched the baseline, ripgrep, and GNU grep byte-for-byte.
The median of round medians changed fixed search from 11.868 to 11.514 ms
(-3.0%), regex from 12.346 to 11.806 ms (-4.4%), and line-numbered context
from 24.572 to 16.643 ms (-32.3%). Ignore walking changed -3.6%. Only the
context improvement is attributed to this change; fixed, regex, and ignore
walking are controls and may reflect host variation. The host was also running
a browser test from another project, so small deltas are inconclusive.

`make test-internals`, `make test-search-chunk-boundary`, `make format-check`,
and `git diff --check` passed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-wordwise-192files-equal1-20261220.md`.

## Automatic workers for small-file searches

For automatic non-context searches without `--max-filesize`, grip/gg now stays
sequential while each eligible file is smaller than 1 MiB and their combined
size is below 16 MiB.
It starts the existing worker pool as soon as a file reaches 1 MiB or the
combined size reaches 16 MiB. Explicit thread counts and context searches keep
their previous behavior. This avoids worker overhead on the sparse small-file
case while preserving parallel search for large inputs.

Three paired rounds against `3bc6aae` used 192 files, 600,000 lines, and
11,990,487 bytes, with exact fixed/regex/context output parity. Automatic mode
changed from four to one worker. The fixed-string default median improved from
14.136 to 13.115 ms (-7.2%); regex improved from 15.161 to 13.488 ms (-11.0%).
Explicit `-j4` medians changed -0.4% fixed and +1.8% regex, within the measured
spread; context changed -0.5%.

On 24 files and 125,000,001 no-match bytes, automatic mode still selected four
workers. The explicit `-j4` paired medians changed +0.8% fixed, +0.7% regex,
and +0.6% context. Automatic no-match medians were noisier (+3.9% fixed and
+1.0% regex), while the unrelated ignore-walk control changed -7.0%; treat the
automatic no-match delta as inconclusive, not a confirmed regression. Repeat
that comparison after the host is quieter. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-autothreads-sparse-192files-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-autothreads-no-match-120mb-20261220.md`.

On the current `9f55803` source, a 24-file / 11.4 MB dense workload benefited
from four workers in fixed output (-15.9%), regex output (-31.2%), and `-C 1`
context (-45.2%). Fixed count remained faster with one worker: the new
count-only candidate path measured 9.960 ms at `-j1` and 12.826 ms at `-j4`.
On the same-sized sparse workload, `-j4` was 39–62% slower across fixed,
regex, context, and count modes. Since the dense and sparse directories have
the same file count and byte size, a lower size-only automatic threshold would
trade a dense win for a broad sparse regression. Keep the current conservative
threshold unless a match-density signal can select workers safely. Both runs
passed byte/count parity; reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-countopt-current-threads-12mb-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-workers-24files-sparse-12mb-20261222.md`.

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

### Goose PCRE2 ASCII-literal skip table — 2026-12-23

Added a per-matcher Boyer–Moore–Horspool skip table to the Goose literal scan.
The case-insensitive path builds and probes the table with the existing ASCII
folding. On an archived clean `8d712aa` baseline and the working-tree candidate,
three 24-file corpora were compared with seven alternating warm-cache samples;
output parity passed against the baseline, ripgrep, and GNU grep in every mode.

| Corpus | Bytes | Baseline (ms) | Candidate (ms) | ripgrep (ms) | GNU grep (ms) | Candidate / baseline | Candidate / ripgrep |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| No match | 12,000,000 | 44.989 | 41.423 | 24.148 | 30.738 | 0.92x | 1.72x |
| Sparse, every 101 rows | 11,988,144 | 43.835 | 41.803 | 26.433 | 3.675 | 0.95x | 1.58x |
| Dense, every 2 rows | 11,400,000 | 73.413 | 66.968 | 51.990 | 3.667 | 0.91x | 1.29x |

The skip table improves the Goose CLI median by 4.6–8.8% against the baseline.
It still trails ripgrep in all three modes, and GNU grep remains much faster on
sparse and dense output. This is a measured incremental improvement, not a fix
for the broader throughput gap. The API microprobe measured 2.022 ms versus
11.528 ms for native PCRE2 on 100,000 no-match searches, and 1.813 ms versus
11.308 ms on 100,000 late-match searches. Full ranges and raw samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-horspool-cli-12mb-20261223.md`.

### Route raw Goose PCRE2 literals through fixed search — 2026-12-23

Exact raw printable-ASCII literals selected by `-P` now use the shared fixed
search scanner. Escaped literals keep the Goose PCRE2 matcher, and unsupported
forms and options retain the helper fallback. The test-first route assertion
failed before the change, then the full internal suite and the 12-case CLI
output/status suite passed; 12 unsupported forms still use the helper fallback.

On the same 24-file, 12 MB no-match/sparse/dense corpus, a one-thread candidate
matched exit status and sorted output from the serial Goose adapter, `rg
--threads 1`, and GNU grep in all three modes. Against the old Goose adapter,
the candidate medians improved 4.3× on no-match, 4.1× on sparse matches, and
3.0× on dense matches. It was 2.4×–2.7× faster than ripgrep on this workload.
GNU grep still led by 2.3× on sparse and 5.2× on dense matches, leaving a
dense-output throughput gap.

Full timings and samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-fixed-route-12mb-20261223.md`.

### Route balanced noncapturing PCRE2 literal groups through Goose — 2026-12-29

The Goose PCRE2 literal decoder now accepts balanced `(?:...)` wrappers around
literal data, including nested wrappers. Captures, lookarounds, scoped options,
quantifiers, and malformed groups still use the native-helper fallback. The
expected-red API test failed before the decoder change. The API probe then
passed 187 semantic cases, the full internal suite passed, and CLI output and
exit status matched ripgrep for 57 literal cases while 30 unsupported forms
retained fallback behavior.

The pinned comparison used pattern `(?:needle)`, 24 files × 25,000 rows, one
thread on CPUs 8–15, and seven samples per tool. It compared the previous
`7378dc1` helper-backed source with the working-tree Goose route, ripgrep 16.0.0,
and GNU grep 3.11. Output and status parity passed for all five inputs.

| Input | Bytes | Native-helper baseline (ms) | Goose candidate (ms) | ripgrep (ms) | GNU grep (ms) | Candidate / baseline | Candidate / ripgrep |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| No match | 12,000,000 | 69.145 | 47.623 | 28.630 | 35.072 | 0.69× | 1.66× |
| Sparse, every 101 rows | 11,988,144 | 67.290 | 46.422 | 28.527 | 4.448 | 0.69× | 1.63× |
| Dense, every 2 rows | 11,400,000 | 162.000 | 76.035 | 60.896 | 4.680 | 0.47× | 1.25× |
| False prefix | 11,999,998 | 64.580 | 47.784 | 28.855 | 31.150 | 0.74× | 1.66× |
| Repeated suffix | 10,200,001 | 60.098 | 40.639 | 28.330 | 31.460 | 0.68× | 1.43× |

The Goose route was 26–53% faster than the native-helper baseline across these
cases. It remains slower than ripgrep in every case, so this slice does not
close the broader `-P` throughput gap. The baseline build took 109.824 seconds;
the scheduled benchmark target took 449.93 seconds with no queue wait. Goose
was v2026.5 (runtime e5a0f153665a). Full ranges and raw samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-noncapturing-groups-20261229.txt`.

### Route UTF PCRE2 ASCII codepoint escapes through Goose — 2026-12-29

In UTF mode, the literal decoder now handles `\N{U+...}` when the codepoint is
a non-NUL ASCII byte. Non-ASCII and NUL codepoints, character names, plain
`\N`, malformed or spaced forms, and patterns with PCRE2 Unicode disabled stay
on native fallback. The unchanged-source API classification failed first on
`\N{U+0041}`; the implemented path then passed 197 API semantic cases, the full
internal suite, and 58 CLI literal parity cases while retaining 32 fallback
forms.

The pinned comparison used `\N{U+006E}eedle`, 24 files × 25,000 rows, one thread
on CPUs 8–15, and seven samples per tool. It compared the `2a02cd2`
helper-backed baseline with the working-tree Goose route, ripgrep 16.0.0, and
GNU grep 3.11. Output and status parity passed for all five inputs.

| Input | Bytes | Native-helper baseline (ms) | Goose candidate (ms) | ripgrep (ms) | GNU grep (ms) | Candidate / baseline | Candidate / ripgrep |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| No match | 12,000,000 | 72.042 | 46.737 | 30.951 | 35.702 | 0.65× | 1.51× |
| Sparse, every 101 rows | 11,988,144 | 67.199 | 49.012 | 29.739 | 4.419 | 0.73× | 1.65× |
| Dense, every 2 rows | 11,400,000 | 170.338 | 78.765 | 60.822 | 4.552 | 0.46× | 1.29× |
| False prefix | 11,999,998 | 77.549 | 54.584 | 29.671 | 38.099 | 0.70× | 1.84× |
| Repeated suffix | 10,200,001 | 64.696 | 43.959 | 29.818 | 35.886 | 0.68× | 1.47× |

The candidate was 27–54% faster than the native-helper baseline on these cases.
It remains 1.29–1.84× slower than ripgrep. The baseline build took 107.430
seconds; the scheduled benchmark target took 449.07 seconds with no queue wait.
Goose was v2026.5 (runtime e5a0f153665a). Full ranges and raw samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-unicode-escape-20261229.txt`.

### Route UTF PCRE2 non-ASCII codepoint escapes through Goose — 2026-12-29

Extended the literal decoder to encode valid non-NUL Unicode scalar values from
`\N{U+...}` as UTF-8 bytes for the Goose literal matcher. The API regression
failed first for U+00E9; then all three 2-, 3-, and 4-byte codepoint parity
cases passed. NUL, surrogate, out-of-range, malformed, and no-Unicode forms
remain on fallback. The API probe passes 204 semantic cases, the full internal
suite, 386-case upstream PCRE2 integration, and the 32-bit-only overflow case
pass; CLI parity passes 61 literal cases plus 32 fallback checks.

The pinned comparison used `\N{U+00E9}eedle`, UTF-8 target `éeedle`, false-prefix
control `éeedlx`, repeated-suffix control `éeedl`, 24 × 25,000 rows, one thread,
and seven samples per tool on CPUs 8–15. All five inputs passed byte-output and
status parity. The candidate was 36–57% faster than the `e1547c2` native-helper
baseline, but remained 1.28–1.56× slower than ripgrep. GNU grep remained much
faster on sparse and dense inputs (4.546 ms and 4.654 ms versus Goose at 43.207
ms and 75.316 ms), so the general throughput gap remains unresolved.

The benchmark target now accepts literal fixture text, false-prefix text, and
repeated-suffix text and verifies that intended-hit workloads actually match.
Full ranges and raw samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-unicode-codepoints-20261229.md`.

The initial pinned upstream PCRE2 integration run completed 381/386 cases, with
five mmap/NUL cases failing. A test-first late-NUL regression reproduced the
failure. The fix defers mmap binary detection to the matched-line check and
keeps the plain fast path from bypassing it. Added explicit, implicit, and
`--binary` late-NUL checks. The follow-up `make test`,
`make upstream-integration-test`, and `make upstream-pcre2-integration-test`
all pass; both pinned integration variants now report 386/386 with no expected
differences or failures. The matrix records the resolved cases in
`UPSTREAM_TEST_MATRIX.md`; the run logs are
`/home/kyz/.local/state/codex/gripgrep/upstream-integration-gg-gg.log` and
`/home/kyz/.local/state/codex/gripgrep/upstream-pcre2-integration-gg-gg.log`.

## Linux directory-entry metadata reuse

The Linux walker now keeps the `d_type` byte returned by `getdents64` beside
each raw filename. For known non-symlink entry types, it skips the previous
per-child symlink, directory, and existence `statx` checks. `DT_UNKNOWN`
retains the previous metadata fallback, and followed symlinks resolve their target
and preserve dangling-link errors. The public filename list remains sorted by
raw bytes.

Against `f18a9e8`, the paired traversal comparison used 5,000 ignored `.tmp`
files and 5,000 visible `.txt` files under `data/deep`. The baseline, candidate,
and ripgrep file lists matched byte-for-byte and contained all 5,000 visible
paths. One warm-up preceded seven alternating warm-cache samples.

| Tool | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| Goose baseline `f18a9e8` | 56.099 | 50.386–63.062 |
| grip/gg with entry types | 17.762 | 15.064–18.959 |
| ripgrep | 22.391 | 17.959–23.461 |

The candidate reduced traversal time by 68.3% against the Goose baseline and
measured 20.7% lower wall time than ripgrep on this generated local tree. This
result applies to this traversal workload; it does not imply a general search
throughput gain. In the same run, fixed, regex, and line-numbered context
controls still trailed ripgrep and GNU grep on the sparse search corpus; their
paired candidate-vs-baseline changes were small and are not attributed to the
directory metadata change. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-dirent-type-walk-20261220.md`.

## Rarest-pair fixed-search candidate (rejected)

The fixed scanner was changed experimentally to choose an adjacent byte pair
from anywhere in the literal pattern using estimated text-byte frequencies,
then verify candidate matches around that pair. Internal tests covered pair
selection, overlaps, and a false internal-pair candidate before a real match.
`make test-internals`, `make test-search-chunk-boundary`, `make format-check`,
and output comparisons against the baseline, ripgrep, and GNU grep passed.

Two paired comparisons against `3744348` used the same 24-file, 600,000-row
sparse corpus, one warm-up and seven samples per tool in each of three rounds.
All fixed, regex, and context outputs matched byte-for-byte. The first run's
median of round medians changed fixed search by -2.2%, regex by -2.6% as an
unaffected control, and line-numbered context by +0.1%. The repeat changed
fixed search by +2.7%, regex by -3.2%, and context by -3.4%. Ignore walking
changed +0.1% and -1.3%, respectively. The fixed-search result reversed on the
repeat, and unrelated controls moved with run conditions; the candidate was
removed instead of accepting an unrepeatable change. Fixed, regex, and context
still trail ripgrep and GNU grep on this corpus. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-offset-192files-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-offset-192files-run2-20261220.md`.

## False-prefix-resistant rare pair (targeted gain)

The fixed scanner now adapts ripgrep's `memchr` 2.8.3 byte-frequency ranking
to choose two low-frequency byte positions, preferring distinct byte values,
and preserve their actual offsets in the first 255 pattern bytes. This also
handles nonadjacent selected bytes.
The internal regression verifies `needle` selects the `d`/`l` pair, duplicate
bytes, a five-byte gap, and a false `ne` candidate (`nexxxxxx`) before a real
match. The benchmark's false-prefix token now reproduces that `ne` collision.

On 24 files × 250,000 rows (125 MB on disk) with every row set to `nexxxxxx`,
three alternating rounds of seven warm-cache samples verified identical empty
outputs across baseline, working tree, ripgrep, and GNU grep. Against `c7acc5f`,
median-of-round medians improved fixed search from 27.018 to 21.210 ms
(-21.5%) and `-C 1` context from 35.226 to 28.199 ms (-19.9%). Regex was an
unaffected control (-0.8%). On the normal sparse 124.9 MB corpus, fixed, regex,
and context changed -0.8%, -0.8%, and -0.5%, within run noise; grip/gg still
took 1.72×, 1.70×, and 2.10× ripgrep's median in those modes. This is a
targeted improvement for false-prefix-heavy fixed searches, not a broad fix
for the remaining throughput gap. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-rare-pair-collisions-120mb-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-rare-pair-sparse-120mb-equal4-20261221.md`.

### Single-byte prefilter trial (rejected)

To test whether the pair-search primitive caused the remaining no-match cost,
an experimental scanner searched only the selected rare first byte and checked
the partner byte directly. A new regression covers a false first-byte hit
before the real rare pair. Output parity passed on 24 × 250,000 rows (125 MB)
with no matches, using three paired rounds and seven samples per tool and mode.
However, compared with published `3b82494`, median-of-round-median time was
57.8% slower for fixed search and 45.6% slower for `-C 1` context. Regex, an
unchanged control, moved by +0.4%. The single-byte candidate was removed; the
rare-pair scanner remains. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-rare-single-byte-nomatch-120mb-equal4-20261221.md`.

### `find_any` rare-byte scan (rejected)

The generic substring `find` trial above was followed by a distinct
memchr-backed `find_any` scan for the selected rare first byte, with the
second pair byte checked at each candidate. Internal tests and fixed/regex
chunk-boundary parity passed. On the same 125 MB no-match corpus, three paired
four-worker rounds passed output parity but each round was slower in fixed,
regex, and context modes. Median-of-round-median changes were +5.9% fixed,
+4.1% regex, and +3.4% context. The `find_any` candidate was removed; the
two-byte `find_pair` prefilter remains. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-find-any-pair-nomatch-120mb-equal4-20261221.md`.

### Popcount reduction for context delimiter counting (rejected)

The no-match context profile on `bd79d79` attributed 68.8% of sampled CPU to
`count_byte_wordwise`. The counter was experimentally changed to reduce its
per-word match mask with Goose `popcount` instead of the existing lane
multiply. An added dense alternating-byte characterization checks multiple
matches per 64-bit word and arbitrary slice ends. Three paired four-worker
rounds on the 125 MB no-match corpus passed fixed, regex, and context output
parity. The median-of-round-median context time regressed from 27.536 to
33.339 ms (+21.1%); fixed changed -2.4% and regex -1.3%. The `popcount` change
was removed and the existing lane-multiply implementation remains. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-popcount-nomatch-120mb-equal4-20261221.md`.

## `--mmap` worker support and reader experiment

`--mmap` was excluded from the multi-file worker path. The flag and its search
settings now reach each worker, so explicit mmap-mode searches can use the
requested workers. Against `03ace0e`, three paired rounds on the same 24-file,
600,000-line corpus improved `--mmap -j4` fixed, regex, and `-C 1` context
medians by 48.0%, 55.4%, and 52.2%. Sorted output matched byte-for-byte across
grip/gg, ripgrep, and GNU grep, and the context run used four workers.

This remains an opt-in worker improvement: the 24-file `--mmap` medians
(20.206 / 22.244 / 20.491 ms) still trail the default non-mmap `-j4` medians
(12.034 / 13.294 / 13.328 ms) for fixed, regex, and context respectively.

A separate real `mmap`/`munmap` reader candidate passed output parity and the
32-bit chunk-boundary check, but did not improve on the non-mmap path. Its
three-round `--mmap` medians were 20.046 / 22.759 / 21.373 ms, approximately
67% / 71% / 60% slower than the default non-mmap medians above. The syscall
reader was removed; only the measured worker support remains. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-workers-24files-20261220.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-24files-20261220.md`,
and `/home/kyz/.local/state/codex/benchmarks/gripgrep-default-24files-20261220.md`.

The two no-mmap paired controls changed fixed/regex/context by +4.2%/+2.5%/
-1.0% in the first run and -6.5%/-6.5%/-3.1% in the repeat, so they did not
show a stable default-path effect. Multi-file parallel output can arrive in a
different file order; result parity checks sort the records. Use `--sort path`
when deterministic path order is needed; that option disables file workers.
Control reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-no-mmap-worker-control-24files-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-no-mmap-worker-control-run2-24files-20261220.md`.

## Generic Goose substring fixed-search trial (rejected)

The case-sensitive fixed matcher was briefly routed through Goose's generic
whole-substring `find` operation instead of the existing SIMD-backed
two-byte candidate scan. A focused internal test covered start offsets,
embedded NUL bytes, empty patterns, and invalid offsets; the full internal
suite passed and output parity held for fixed, regex, and context searches.

Three paired one-worker rounds against `132e248` used the same 24-file,
600,000-row sparse corpus. The median of round medians regressed fixed search
from 9.175 to 15.323 ms (+66.9%) and line-numbered context from 14.251 to
20.812 ms (+46.0%). Regex changed from 10.207 to 10.412 ms (+2.0%) as a
control. The generic path was removed; the SIMD-backed candidate scan remains.
Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-runtime-find-sparse-24files-20261220.md`.

## GCC link-time optimization trial (rejected)

A separate GCC `-flto` build was compared with the same Goose source built with
the default compiler settings. Three paired rounds used 24 files × 25,000 rows
and one search worker. Fixed, regex, and context output matched the baseline,
ripgrep, and GNU grep byte-for-byte. The median of round medians changed fixed
search from 9.086 to 9.247 ms (+1.8%), regex from 9.485 to 9.380 ms (-1.1%),
and line-numbered context from 13.757 to 14.110 ms (+2.6%). Ignore walking
changed by -3.6%, but that isolated result does not improve search throughput.
LTO left all three search modes slower than ripgrep and GNU grep and was
rejected as a general throughput fix. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gcc-lto-equal1-20261220.md`.

## Native GCC `-O3` trial (rejected)

A candidate built with GCC `-O3 -march=native -mtune=native` was compared with
the default GCC build of the same Goose source. Three paired rounds used 24
files × 25,000 rows and one worker. Fixed, regex, and context outputs matched
the baseline, ripgrep, and GNU grep byte-for-byte. The median of round medians
changed fixed search from 9.568 to 9.754 ms (+1.9%), regex from 9.894 to
10.056 ms (+1.6%), and line-numbered context from 14.159 to 14.451 ms (+2.1%).
Ignore walking changed by -7.9%, but this did not improve search modes. The
candidate remained slower than ripgrep and GNU grep across all three search
modes and was rejected. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-native-o3-equal1-20261220.md`.

A repeat on the pinned 120 MiB corpus compared native GCC `-O3` against native
GCC `-O2`, both with four search workers. Output parity passed. Median-of-round
medians changed fixed search by -3.1%, regex by -0.6%, and context by +2.9%;
context was slower in all three rounds, and fixed/regex reversed direction in
the last round. This does not establish a broad gain, so the `-O3` candidate
was removed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gcc-o3-120mb-equal4-20261221.md`.

## Native GCC target flags (inconclusive)

The same `5bd90d0` Goose source was built with the default GCC target flags and
with `-march=native -mtune=native`, then compared in three paired rounds of
seven warm-cache samples on the 120 MiB no-match and sparse corpora. Four
search workers were used and fixed, regex, and context output parity passed.

On no-match input, median-of-round medians changed fixed search by -3.1%,
regex by +5.3%, and context by -1.1%. On sparse input, the changes were +5.5%,
+3.4%, and +11.7%, respectively; the first sparse round was much slower for
the native build, while later rounds moved in mixed directions. Ignore walking
changed -9.7% on no-match and +0.7% on sparse input. These large round swings
and mixed search results do not establish a reliable broad gain, so the
project's default build flags remain unchanged. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-native-nomatch-120mb-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-native-sparse-120mb-equal4-20261221.md`.

## Plain display path fast path

When path control escaping and a custom path separator are both disabled, the
printer now appends the original path slice directly instead of copying its
bytes one by one. Tests cover the ordinary path, removal of the implicit `./`
prefix, custom separators, and escaped control bytes. `make test-internals`,
`make format-check`, and the full `make test` CLI suite pass.

Three paired one-worker rounds on 24 files × 25,000 rows preserved output
against the baseline, ripgrep, and GNU grep. Median-of-round changes were:

| Workload | Fixed | Regex | Line-numbered context |
| --- | ---: | ---: | ---: |
| Sparse (needle every 101 rows) | 9.941 → 9.557 ms (-3.9%) | 10.609 → 9.778 ms (-7.8%) | 15.956 → 13.655 ms (-14.4%) |
| Dense (needle every 5, target every 13) | 19.205 → 14.213 ms (-26.0%) | 25.438 → 18.334 ms (-27.9%) | 52.760 → 40.316 ms (-23.5%) |
| Dense, four workers | 14.522 → 13.448 ms (-7.4%) | 17.158 → 15.395 ms (-10.3%) | 25.377 → 21.648 ms (-14.7%) |

Two additional sparse four-worker comparisons were mixed and near measurement
noise: fixed ranged from 0.1% to 1.3% faster, regex from 1.1% to 2.7% slower,
and context from 0.4% faster to 1.2% slower. The repeatable gains are in
single-worker and dense-output cases. No gain is claimed for no-match searches,
which do not print paths. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-path-display-fastpath-equal1-20261220.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-path-display-fastpath-equal4-20261220.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-path-display-fastpath-equal4-run2-20261220.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-path-display-fastpath-dense-equal1-20261220.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-path-display-fastpath-dense-equal4-20261220.md`.

## One-line before-context plain-printer trial (rejected)

For one-line before-context output, a temporary fast path routed buffered
records through the existing plain printer when the current options met its
simple-search conditions. Internal parity coverage includes line numbers and
byte offsets, implicit `./` removal, custom path separators, trimming, and
max-column omission. The test passed both before and during the trial.

Three paired four-worker rounds used 24 files × 25,000 rows with a dense
`-C 1` workload. Fixed, regex, and context output matched byte-for-byte across
the baseline, candidate, ripgrep, and GNU grep. Median-of-round context time
changed from 20.417 to 20.051 ms (-1.8%); individual rounds moved -0.7%,
-5.8%, and +0.4%. Fixed and regex controls changed -1.2% each, within the
same run variation. The small context movement is not distinguishable from
noise, so the production branch was removed and the characterization test was
kept. The dense context case remains slower than ripgrep and GNU grep. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-before-context-plain-printer-dense-equal4-20261220.md`.

## Multi-line before-context plain-printer fast path

For buffered before-context with more than one line, simple plain-text options
now use the existing plain printer after the context-group separator check.
The TDD characterization covers five buffered lines with line numbers, byte
offsets, trimming, an implicit path prefix, a custom path separator, and
max-column handling. `make test-internals` passed before and after the change,
and the paired benchmark verified byte-identical fixed, regex, and context
output against the baseline, ripgrep, and GNU grep.

Three paired four-worker rounds used 24 files × 25,000 rows, `-C 5`, and one
match every 11 rows so both before- and after-context lines were printed. The
output contained 599,955 context lines. Median-of-rounds context time improved
from 37.499 to 34.798 ms (-7.2%), with round changes of -1.0%, -7.7%, and
-10.0%. Fixed search changed -3.2% and regex +1.0% as controls, so those small
movements are not attributed to the printer change. Context remains slower
than ripgrep and much slower than GNU grep on this output-heavy workload.
Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-before-context-plain-printer-c5-spaced-equal4-20261220.md`.

## Multi-line before-context unmatched-chunk skip

When the sparse context scanner finds no candidate in a complete input chunk,
the multi-line before-context path now counts record terminators in bulk and
keeps only the final requested context records and their metadata. Short chunks
still use the rolling per-record window. Chunk-boundary acceptance coverage
compares fixed and regex context output, line numbers, byte offsets, and
before-only context with both ripgrep and grip/gg's line-buffered path.

Two paired four-worker C5 comparisons used 24 files × 25,000 rows. With no
matches, context output remained empty and its median changed from 18.305 to
12.789 ms (-30.1%). With one match on the final row, the six output lines
matched the baseline, ripgrep, and GNU grep byte-for-byte; median context time
changed from 22.083 to 12.632 ms (-42.8%). Fixed and regex control timings in
the final-match run also moved faster, so those changes are not attributed to
this context-only optimization. The context mode still trails both reference
tools on these workloads. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-multiline-context-no-match-equal4-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-multiline-context-final-match-equal4-20261221.md`.

## Simple plain-output printer specialization (rejected)

A test-first fast path tried to bypass the general row formatter when output
had no line metadata, color, path escaping, custom separators, or column limit.
Internal coverage checked default and implicit path formatting; the benchmark
verified fixed, regex, and context output byte-for-byte against the baseline,
ripgrep, and GNU grep.

Three pinned four-worker rounds used the 24-file × 25,000-row dense corpus.
Against `4baad1b`, median-of-round fixed search regressed from 13.918 to
14.969 ms (+7.6%), regex from 15.742 to 17.677 ms (+12.3%), and context as a
control from 32.656 to 37.322 ms (+14.3%). Ignore traversal also moved 6.8%
slower. The specialization was removed because it regressed the targeted
search modes. Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-plain-output-fastpath-dense-equal4-20261221.md`.

### Cached eligibility follow-up (no reliable gain)

A second test-first version computed output-path eligibility once per
invocation and used one cached boolean in the row printer. Internal tests,
benchmark-density checks, chunk-boundary checks, and byte-for-byte output
comparisons passed. In three four-worker rounds, fixed and regex medians moved
4.6% and 4.0% faster, but the context control moved 4.4% faster and ignore
walking 1.4% slower. Three one-worker rounds moved fixed 8.0% and regex 5.5%
faster, while context also moved 8.9% faster and ignore walking 6.9% faster.
Because the unrelated controls moved by similar amounts, the measurements do
not establish an output-printer gain. The cached variant was removed. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cached-plain-output-fastpath-dense-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cached-plain-output-fastpath-dense-equal1-20261221.md`.

## Sparse context-free newline scan specialization (rejected)

A context-free sparse candidate scanner can only run with LF records: its
eligibility excludes NUL data and CRLF mode. A test-first candidate replaced
the general record-terminator byte-set search with a single-byte newline
search in that branch. It passed the internal suite, fixed/regex chunk-boundary
parity, and formatting checks after correcting a relative-offset mistake found
by the first CLI parity run. Both benchmark runs then passed byte-for-byte
output checks against the baseline, ripgrep, and GNU grep.

Three pinned four-worker rounds on the 24-file, 600,000-row sparse corpus
changed the median of round medians from 11.954 to 12.157 ms for fixed search
(+1.7%), 12.878 to 12.955 ms for regex (+0.6%), and 12.763 to 13.125 ms for
line-numbered `-C 1` context as a control (+2.8%). Ignore walking moved 4.4%
slower. On the dense corpus, fixed changed from 13.263 to 13.012 ms (-1.9%),
regex from 15.214 to 15.536 ms (+2.1%), and context as a control from 21.227
to 21.174 ms (-0.2%); ignore walking moved 1.4% slower. Round changes were
inconsistent, so neither run establishes a scanner gain. The candidate was
removed. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-sparse-newline-scan-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-sparse-newline-scan-dense-equal4-20261221.md`.

## Cached fixed-search strategy selection (rejected)

A test-first candidate cached whether fixed search should use the pair scan
when the pattern skip table was prepared, rather than re-reading two skip
entries and reevaluating the strategy for each search. The internal suite,
chunk-boundary parity, and formatting checks passed; dense output matched the
baseline, ripgrep, and GNU grep byte-for-byte in both paired comparisons.

Three pinned four-worker rounds on the dense 24-file corpus moved fixed-search
median of round medians from 13.015 to 13.905 ms (+6.8%), regex from 15.233 to
17.152 ms (+12.6%), and line-numbered `-C 1` context from 22.174 to 23.646 ms
(+6.6%); ignore walking moved 8.1% slower. A one-worker repeat showed fixed
12.603 to 13.502 ms (+7.1%), regex 17.161 to 18.495 ms (+7.8%), context 34.115
to 36.702 ms (+7.6%), and ignore walking 4.0% slower. Fixed search's median
regressed at both worker counts, while unrelated controls also moved slower,
so the cached strategy was removed. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-dispatch-cache-dense-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-dispatch-cache-dense-equal1-20261221.md`.

## SIMD context byte counter (rejected)

A test-first Goose `simd fn` byte counter replaced the wordwise line counter
for bulk context skips. Internal parity checked every target byte value and
aligned, unaligned, and trailing slices; `make test-internals`, format checks,
and fixed/regex chunk-boundary tests passed. Three paired four-worker
comparisons used a 120 MiB, 6-million-line no-match corpus and verified output
parity. The median of round medians regressed context from 28.465 to 35.834 ms
(+25.9%). Fixed changed 22.208 to 22.503 ms (+1.3%) and regex 23.131 to 24.175
ms (+4.5%); the unrelated ignore-walk control improved 1.1%. The counter was
removed because its context regression was clear and the controls did not
support an attributable gain. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-simd-byte-count-nomatch-120mb-equal4-20261221.md`.

## Binary-detection benchmark control

The benchmark harness accepts `BENCH_TEXT=1` to disable binary detection for
grip/gg and ripgrep (`--text`) and force GNU grep to treat the same generated
corpus as text (`--binary-files=text`). On the source-pinned 120 MiB no-match
corpus, the same prebuilt `gg` measured 21.268 / 22.258 / 27.577 ms with
default binary handling and 20.385 / 20.802 / 26.207 ms in text mode for fixed,
regex, and context. The ripgrep controls also moved from 13.390 / 14.788 / 14.630
to 13.048 / 14.082 / 13.479 ms. Text mode therefore narrows the fixed and
regex ratios only slightly (1.59x to 1.56x and 1.51x to 1.48x) and widens the
context ratio (1.89x to 1.94x). The run-to-run controls moved enough that these
small changes do not establish binary detection as the main throughput gap.
Output parity passed in both runs. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-default-control-nomatch-120mb-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-textmode-nomatch-120mb-equal4-20261221.md`.

## AVX2 byte and pair scanner experiment (rejected)

A C helper with runtime AVX2 dispatch replaced Goose's 16-byte runtime scanner
for exact-byte line/binary checks and fixed-string pair candidates. Exhaustive
byte and pair parity tests, fixed/regex chunk-boundary parity, and the 32-bit
CLI suite passed. Three pinned paired rounds on the 120 MiB sparse corpus
verified identical fixed, regex, and context output against grip/gg's
published baseline and the external tools.

The first helper version dispatched through function pointers. Its median of
round medians changed fixed search from 19.263 to 20.084 ms (+4.3%), regex
from 20.804 to 22.206 ms (+6.7%), context from 29.779 to 29.511 ms (-0.9%),
and ignore walking from 13.811 to 13.929 ms (+0.9%). A second version used a
cached CPU-feature flag and a direct branch. Its medians changed fixed from
19.832 to 19.537 ms (-1.5%), regex from 21.788 to 21.621 ms (-0.8%), context
from 30.350 to 29.659 ms (-2.3%), and ignore walking from 13.590 to 13.846 ms
(+1.9%). Those small mixed changes do not establish a repeatable win, so both
versions and their C dependency were removed. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-scan-120mb-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-scan-branch-120mb-equal4-20261221.md`.

## Count-only fast path

`make benchmark BENCH_COUNT_ONLY=1` checks per-file fixed and regex count
totals against full line output, verifies normalized output across grip/gg,
ripgrep, and GNU grep, and records seven-sample timings. GNU grep's zero-count
rows are omitted for parity when files have no matches. The source-pinned
120 MiB comparison pinned all processes to CPUs 24–31, with grip/gg and ripgrep
both at four threads. The original implementation measured 86.740 ms fixed
and 99.378 ms regex in count-only mode, versus 21.679 and 22.827 ms for full
line output. Count mode used the generic per-line matcher because `Count`
disabled `simple_search_fast_path`, preventing the optimized chunk-candidate
scans. A restricted count fast path now uses that scanner when context,
count-matches, pattern-set, and max-count options do not require the generic
path. It returns after updating each file's match total and preserves
implicit-binary suppression.

Against source commit `df05cc6`, three paired 120 MiB rounds reduced `-j4`
count-only medians from 85.162 to 19.620 ms for fixed search (-77.0%) and from
98.425 to 20.811 ms for regex (-78.9%). Ordinary fixed, regex, and context
medians changed by -0.4%, -0.1%, and +0.4%, within the observed run variation.
Output/count parity passed across grip/gg, ripgrep, and GNU grep. Regression
coverage includes fixed and regex count output across the 1 MiB reader boundary
and implicit-binary count suppression. `make test`, `make test-32`,
`make test-search-chunk-boundary`, `make test-benchmark-density`, and
`make format-check` passed. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-count-fast-path-120mb-equal4-20261221.md`.

## Nonadjacent fixed scan pair (rejected)

A test-first fixed-search candidate changed the pair scanner from the first two
literal bytes to the first and last bytes at a gap of `pattern.len - 1`, then
verified the bytes between them. The focused chunk-boundary suite, internal
suite, formatting check, and output parity against the baseline, ripgrep, and
GNU grep passed on the 120 MiB sparse and dense corpora.

Against `da89376`, three pinned sparse rounds changed the median of round
medians from 20.668 to 22.000 ms for fixed search (+6.4%), from 22.179 to
22.988 ms for regex (+3.6%), and from 30.801 to 31.834 ms for context (+3.4%).
The regex and ignore-walk controls also moved slower, so the sparse result is
noisy. On the dense corpus, fixed changed from 26.512 to 26.586 ms (+0.3%),
while regex and context changed -2.2% and -2.9%; the controls provide no
evidence that the fixed scanner improved. The candidate was removed. The
false first/last-byte pair parity fixture remains in the chunk-boundary suite.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-last-pair-120mb-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-last-pair-dense-120mb-equal4-20261221.md`.

## Parallel output flush guard (rejected)

A candidate skipped `flush_output` calls from `print_plain_search_line` while
inside parallel workers, where the helper immediately returns. A new parallel
fixture writes more than the 64 KiB flush threshold per file and compares
single-worker and four-worker output with ripgrep. `make test-parallel-search`
and `make format-check` passed with the candidate.

Against `da89376`, three pinned dense 120 MiB rounds changed median-of-round
medians from 26.168 to 26.527 ms for fixed search (+1.4%), from 28.784 to
29.143 ms for regex (+1.2%), and from 66.525 to 67.516 ms for context (+1.5%).
All search controls moved similarly, and ignore walking changed -0.5%; the
candidate has no attributable gain and was removed. The large-output parity
fixture remains. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-worker-flush-guard-dense-120mb-equal4-20261221.md`.

## Two-word context byte-count unroll (rejected)

The context profile on the sparse-hit corpus still attributed 63.2% of sampled
CPU to `count_byte_wordwise`. A candidate processed two 64-bit words per loop
iteration while keeping the existing SWAR lane count. The internal byte-count
suite, including all byte targets and arbitrary slice boundaries, passed, as
did `make format-check` and `git diff --check`.

Against `5bf900c`, three paired rounds on the same 120 MiB sparse-hit corpus
changed median-of-round medians from 22.326 to 22.643 ms for fixed search
(+1.4%), from 23.750 to 24.187 ms for regex (+1.8%), and from 32.901 to
32.814 ms for line-numbered `-C 1` context (-0.3%). Ignore walking changed
-4.6%, so the small context shift is not an attributable improvement. The
unroll was removed. The comparison also shows the remaining broad gap on this
workload: current grip/gg is 1.44x, 1.30x, and 1.52x slower than ripgrep for
fixed, regex, and context search respectively. The baseline comparison report
with all samples is:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-wordwise-unroll2-sparse-120mb-equal4-20261221.md`.

## 32-lane fixed pair scan (rejected)

A Goose `simd fn` candidate compared two rare pattern bytes across 32 candidate
positions before verifying the full literal. Its wide-block false-pair and
scalar-tail tests passed in the GCC and Clang-backed internal suites. The
candidate replaced the existing Goose runtime pair scan, which already uses
16-byte SSE2 blocks on this host.

Against `0be9357`, three paired no-match rounds on 24 files / 6,000,000 lines /
125,000,001 bytes changed median-of-round medians from 29.656 to 68.432 ms for
fixed search (+130.8%), from 33.302 to 29.411 ms for regex (-11.7%), and from
39.283 to 64.550 ms for line-numbered `-C 1` context (+64.3%). The regex change
does not use the fixed scanner and is not attributed to it. All outputs matched
byte-for-byte; ignore walking changed -6.0%, which is unrelated. The fixed and
context regressions reject the candidate, so its implementation was removed.
The wide-block regression test remains against the existing pair scanner.
Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-simd-32lane-nomatch-120mb-20261221.md`.

A follow-up moved the full 32-lane candidate loop inside one `simd fn` call per
chunk, instead of dispatching once for every block. This avoided the first
version's call frequency but still replaced Goose's runtime `find_pair` scan
with scalar lane loads and lane checks inside the dispatched function. On the
same no-match workload (24 files, 125,000,001 bytes), against `acc1c1c`, the
median of three paired rounds regressed fixed search from 29.466 to 52.227 ms
(+77.2%) and line-numbered `-C 1` context from 41.061 to 59.969 ms (+46.0%).
Regex changed -18.9%, but it does not use this fixed scanner; ignore walking
was unchanged (-0.1%). Output parity passed. The large fixed and context
regressions reject this dispatch-level variant too; the existing `find_pair`
implementation remains. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-simd-chunk-dispatch-nomatch-120mb-20261221.md`.

## Eight-worker sparse-hit comparison

A matched eight-worker comparison on 24 files / 6,000,000 rows / 124.9 MB
measured grip/gg `-j8` at 28.325 ms fixed, 30.680 ms regex, and 33.472 ms for
line-numbered `-C 1` context. Ripgrep `--threads 8` measured 16.409, 15.941,
and 17.961 ms. GNU grep's default single-process run measured 3.783, 3.537,
and 3.752 ms. Output parity passed for all modes.

Grip/gg's automatic four-worker default was faster than `-j8` in fixed and
regex modes (25.533 and 28.334 ms), so increasing the default worker cap is
not supported by this run. At eight workers, grip/gg remained 1.73x / 1.92x /
1.86x slower than ripgrep for fixed / regex / context. This confirms that
worker count alone does not close the scan-throughput gap on this corpus; the
existing profile still points to the shared `gs_scan_pair` path for fixed and
regex and to context byte counting for context. This is one warm-cache,
single-host workload, not a general scaling result. Full samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-threads8-sparse-120mb-20261221.md`.

## Adaptive Horspool selection (rejected)

A test-first candidate sampled the first 128 bytes of each search slice and
chose the existing Horspool matcher when the average skip was at least three
quarters of the pattern length; otherwise it kept the SIMD pair scan. Internal
strategy and match-position tests, format checks, and fixed/regex chunk-boundary
parity passed.

Against `943972f`, three paired four-worker rounds on the 24-file / 124.9 MB
sparse-hit corpus verified identical output, but the median of round medians
regressed fixed search from 21.724 to 40.256 ms (+85.3%) and line-numbered
`-C 1` context from 33.290 to 54.045 ms (+62.3%). Fixed and context were
slower in every round. Regex, which does not use the fixed matcher, changed
-1.5% as a control, and ignore walking changed +3.2%. The sampled Horspool
selection was removed; the existing SIMD pair scan remains. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-bmh-adaptive-sparse-120mb-equal4-20261221.md`.

## Skip redundant per-directory sorting for path-sorted output

When `--sort path` or `--sortr path` is requested, the walker now skips sorting
each directory's entries before the complete discovered path list is sorted.
Other sort modes and unsorted traversal retain their per-directory ordering.
Ascending and reverse path-sort output still matches ripgrep byte-for-byte,
including names with control and non-ASCII bytes.

Two pinned comparisons used 5,000 ignored `.tmp` files and 5,000 visible
`.txt` files under one directory, one warm-up, and seven alternating samples.
The optimized walker was faster in both runs: 17.241 to 15.052 ms (-12.7%),
then 17.220 to 15.666 ms (-9.0%). Ripgrep measured 21.411 and 21.349 ms;
the optimized grip/gg run was 29.7% and 26.6% faster on this sorted ignore-walk
fixture. Fixed, regex, and context output parity also passed. Their control
timings moved by a few percent and are not attributed to the walker change.
This result covers sorted output for the measured directory shape, not every
filesystem or traversal mode. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-sortpath-skip-directory-sort-pinned-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-sortpath-skip-directory-sort-repeat-pinned-20261221.md`.

## Reused child-path buffer trial (rejected)

The directory walker was changed experimentally to reuse a dynamic buffer
while checking successive child paths. A 512-name varied-length stress fixture
passed ascending and reverse path-sort parity with ripgrep. Against `5b96854`,
three pinned rounds on the 5,000-ignored / 5,000-visible-file walk measured
13.495 ms before and 13.241 ms after (-1.9%); the ranges overlap
(12.823–14.298 and 12.743–15.626 ms). Fixed, regex, and context controls moved
12.7–23.9% slower in this run, so the buffer change did not establish a
repeatable traversal win and was removed. The 512-name parity case remains.
Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-reuse-child-path-buffer-pinned-20261221.md`.

## Slice equality for rare-pair verification (rejected)

After the existing rare-byte pair scan found a candidate, a test-first change
compared the remaining prefix, gap, and suffix with slice equality instead of
checking each byte in a loop. Internal coverage includes a false nonadjacent
pair with mismatches in the gap and suffix; the internal suite passed both
before and after the implementation change. The paired benchmark also verified
fixed, regex, and context output byte-for-byte against the baseline, ripgrep,
and GNU grep.

Against `5cf9121`, three pinned rounds on 24 files / 6,000,000 rows /
124,904,859 bytes measured fixed-search medians of round medians at 27.618 ms
before and 27.630 ms after (+0.0%). Context moved from 41.141 to 42.708 ms
(+3.8%). Regex changed -8.0% as an unrelated control, and ignore walking
changed +0.8%. The host load average was about 9 during the run and sample
ranges were wide; there is no repeatable fixed-search gain to support the new
comparisons, so the implementation was removed. The false-pair regression
coverage remains. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-slice-compare-120mb-equal4-20261221.md`.

## AVX2 bulk context byte count

Sparse context skips previously counted line terminators with a Goose loop
that assembled each 64-bit word from eight byte-index operations. For slices
of at least 128 bytes, x86 builds now use a runtime-dispatched AVX2 plus POPCNT
helper to compare 32 bytes at once and count the resulting mask. CPUs without
both instructions retain the existing Goose wordwise counter.

Two pinned three-round comparisons used 24 files, 6,000,000 rows, and
124,904,859 bytes with two search workers pinned to CPUs 24–25. The first
contained no matches; the second used the sparse fixed and regex matches. All
fixed, regex, and context outputs matched the baseline, ripgrep, and GNU grep
byte-for-byte.

| Workload / mode | Baseline median (ms) | AVX2 median (ms) | Change |
| --- | ---: | ---: | ---: |
| No-match fixed | 25.648 | 24.928 | -2.8% |
| No-match regex | 27.103 | 26.837 | -1.0% |
| No-match context | 41.675 | 25.556 | -38.7% |
| Sparse fixed | 25.753 | 25.470 | -1.1% |
| Sparse regex | 28.245 | 28.024 | -0.8% |
| Sparse context | 47.153 | 32.768 | -30.5% |

Context improved in every paired round in both workloads, while the fixed and
regex controls stayed near baseline. The no-match context median remains about
19% slower than ripgrep (21.407 ms); on the sparse workload it is about 10%
slower (29.720 ms). This is a measured context improvement, not closure of the
overall search-throughput gap. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-avx2-count-nomatch-120mb-equal2-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-avx2-count-sparse-120mb-equal2-20261221.md`.

## 128-byte fused scan unroll (rejected)

A candidate unrolled the fused AVX2 pair/NUL scan to process four 32-byte
vectors per loop iteration, retaining the existing 32-byte loop and scalar
tail. The exhaustive pair and NUL boundary characterization, internal tests,
format checks, and chunk-boundary parity had already passed on both the
published scan and this candidate.

Two pinned no-match comparisons against `50d298c` produced mixed results.
The first median-of-round-medians reported -5.3% fixed and -3.1% context, but
its third round regressed fixed, regex, and context by 54.1%, 71.8%, and 35.8%.
A repeat reported -2.5% fixed, +0.7% regex, and +2.0% context; its third round
also slowed the ignore-walk control by 7.6%. The sparse-hit comparison reported
+3.8% fixed, +2.3% regex, and +0.1% context, with the third round 17.4–46.3%
slower across search modes. All outputs matched byte-for-byte, but the controls
and repeated runs do not establish a stable throughput gain. The unroll was
removed; the existing 32-byte scan remains.

Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-scan-unroll128-nomatch-120mb-equal3-20261221.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-scan-unroll128-nomatch-repeat-120mb-equal3-20261221.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-scan-unroll128-sparse-120mb-equal3-20261221.md`.

## AVX2 Goose regex-module prefilter replacement (rejected)

A local copy of the Goose v2026.5 regex module routed its `find_any` and
`find_pair` prefilters through an AVX2 C helper for byte sets the helper could
represent, falling back to the original runtime for short inputs, complex sets,
and CPUs without AVX2. Internal byte-set parity, the full internal suite,
fixed/regex chunk-boundary parity, and format checks passed.

Against `7cfaaaf`, three pinned rounds on the 24-file / 125 MB no-match corpus
verified byte-identical output across the baseline, working tree, ripgrep, and
GNU grep. Median-of-round-medians changed fixed search from 22.260 to 21.598 ms
(-3.0%), regex from 23.753 to 24.887 ms (+4.8%), and line-numbered `-C 1`
context from 21.275 to 21.833 ms (+2.6%). The regex candidate was slower in two
of three paired rounds (+4.8%, -12.2%, and +4.7%); ignore walking changed +3.0%.
The no-match result does not justify the copied module and AVX2 path, so the
candidate was removed without spending another full run on sparse hits. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-avx2-byteset-nomatch-120mb-equal3-20261221.md`.

## One-line before-context plain-printer rerun (rejected)

The existing one-line before-context characterization passed before and during
a repeat of the plain-printer dispatch on a 24-file / 125 MB corpus with a
match every other line. The full internal suite, format checks, and fixed,
regex, and context output parity passed across the baseline, working tree,
ripgrep, and GNU grep.

Against `1ac9d6e`, three pinned four-worker rounds changed median-of-round
medians from 188.251 to 191.701 ms for line-numbered `-C 1` context (+1.8%
slower). The paired context changes were -0.1%, +18.5%, and +0.5%; fixed and
regex controls changed +4.4% and +1.0%, and ignore walking changed +6.5%. The
context path did not improve repeatably and the second round moved broadly, so
the shortcut was removed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-before-context-fastpath-dense-120mb-equal4-rerun-20261221.md`.

## AVX2 regex prefix candidate scan (rejected)

A runtime-dispatched AVX2 scan searched the regex compiler's one- or two-byte
prefix sets before calling the existing Goose regex matcher. Internal coverage
checked empty and inverted sets, vector tails, false prefix candidates, and a
real match after a false candidate. `make test-internals`,
`make test-search-chunk-boundary`, and `make format-check` passed, and both
benchmark runs verified fixed, regex, and context output byte-for-byte against
the baseline, ripgrep, and GNU grep.

On two pinned three-round no-match runs against `84f12f9`, the regex
median-of-round-medians improved by 8.7% and 2.5%. The repeat had mixed paired
rounds (-2.4%, +6.1%, -2.5%) while the untouched fixed/context controls and
ignore-walk result also moved. On the sparse-hit corpus, the regex median moved
by -4.3%, but the paired rounds were -9.3%, +1.2%, and +4.2%, so two of three
rounds were slower. Fixed and context controls shifted as well. The source
candidate was removed because these results do not establish a repeatable
regex gain without a common-case regression. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-prefix-avx2-nomatch-120mb-equal3-20261221.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-prefix-avx2-nomatch-repeat-120mb-equal3-20261221.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-prefix-avx2-sparse-120mb-equal3-20261221.md`.

## 64-byte fused scan unroll (rejected)

A test-first experiment unrolled the fused AVX2 fixed-pair/NUL scan from one
32-byte vector to two vectors per iteration. Expanded NUL-offset coverage at
the 32-byte and 64-byte boundaries passed in `make test-internals`, as did
`make test-search-chunk-boundary`; `make format-check` passed. The full CLI
comparison verified byte-identical fixed, regex, and context output on a
24-file / 125 MB no-match corpus.

Three paired rounds against `84f12f9` measured fixed search at a median-of-round
medians of 23.284 ms baseline and 23.398 ms with the unroll (+0.5% slower),
regex at 25.985 and 25.897 ms (-0.3%), and line-numbered `-C 1` context at
22.188 and 24.086 ms (+8.6% slower). Fixed improved in two rounds and regressed
in one; context improved only slightly in one round and regressed in two.
Ignore walking also moved -6.7% as an unrelated control under host load, so it
does not establish a traversal improvement. The unroll was removed; the
published one-vector loop remains. The expanded boundary characterization is
kept. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-scan-unroll64-nomatch-120mb-equal3-20261221.md`.

## Function-scoped GCC O3 for AVX2 helpers (rejected)

The profile-dominant C helpers, the fused pair/NUL scan and AVX2 newline
counter, were tested with GCC `-O3` applied only to those functions; the rest
of the build retained its existing flags. Exhaustive internal helper parity
and `make test-internals` passed, as did format and diff checks.

Against `563c7f3`, three pinned four-worker rounds on the 24-file / 125 MB
no-match corpus verified byte-identical fixed, regex, and context output.
Median-of-round medians changed fixed search from 22.854 to 23.989 ms (+5.0%
slower), regex as an untouched control from 24.923 to 28.394 ms (+13.9%), and
line-numbered `-C 1` context from 22.404 to 23.624 ms (+5.4%). Ignore walking
changed +9.3%, and fixed was slower in all three paired rounds. The wide
control movement gives no evidence of a scoped optimization, so it was removed
without a dense rerun. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-scoped-o3-nomatch-120mb-equal4-20261221.md`.

## AVX2 testz mask gates (rejected)

The fused pair/NUL scan tried `_mm256_testz_si256` before extracting a movemask
for NUL and first-byte matches. Exhaustive helper tests, the full internal
suite, the end-to-end fixed/regex chunk-boundary check, format checks, and
byte-for-byte benchmark output parity passed.

Against `0fb9643`, three pinned four-worker rounds on the 24-file / 125 MB
no-match corpus changed the median-of-round medians by +0.5% fixed and -2.2%
line-numbered `-C 1` context. Fixed paired rounds were -4.9%, +7.7%, and -7.1%;
context rounds were -9.2%, +2.5%, and -7.5%. Regex, which does not use this
helper, moved -5.0%, and ignore walking moved -2.7%, so the small aggregate
context change is not repeatable evidence of a gain. The candidate was
removed; sparse and dense reruns were not warranted. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-testz-nomatch-120mb-equal4-20261221.md`.

## Published-source sparse prefix-collision throughput

Commit `9d3cba4` was measured on 24 files × 250,000 rows (124,904,859 bytes),
with `needle` every 101 lines, `target-42` every 251, and false `ne` prefixes
every 17 lines. Grip/gg and ripgrep used four workers. Fixed, regex, and
line-numbered context output matched byte-for-byte across grip/gg, ripgrep,
and GNU grep.

| Mode | grip/gg `-j4` (ms) | ripgrep (ms) | GNU grep (ms) | grip/gg / rg | grip/gg / grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed | 21.661 | 15.893 | 3.376 | 1.36× | 6.42× |
| Regex | 23.564 | 21.042 | 3.153 | 1.12× | 7.47× |
| `-C 1` context | 26.109 | 23.627 | 3.518 | 1.11× | 7.42× |

This is one pinned single-host comparison with seven warm-cache samples per
tool and mode; it confirms that the remaining gap against ripgrep is modest on
this sparse workload and that GNU grep is much faster on this particular
corpus. It does not establish performance on other storage, data, or machines.
Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-sparse-prefix-collisions-120mb-equal4-20261221.md`.

The corresponding coarse, instrumented single-worker profile attributes fixed
search samples to Goose `gs_scan_pair` (40.0%) and the fused AVX2 pair/NUL
helper (26.7%). Regex samples are dominated by `gs_scan_any` (33.3%) and
`gs_scan_pair` (29.6%). Context samples include `gs_scan_pair` (29.3%), the
AVX2 newline counter (17.1%), and `gs_memcpy` (12.2%). These profiles select
candidate areas; they are not uninstrumented timing claims. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-sparse-120mb-20261221.md`.

## GCC profile-guided optimization training (unusable)

The GCC-instrumented Goose build completed, and the instrumented `gg-pgo`
binary passed output-parity checks for fixed, regex, context, and count-only
search on the 24-file / 125 MB sparse-prefix corpus. After those benchmark
runs, the requested GCC profile directory was still empty: no `.gcda` data was
written. The binary contains GCC profile runtime symbols, but there is no
training profile to feed into a profile-use build, so no PGO performance
comparison was possible and no speedup is claimed. The temporary build and
profile directory were removed. Revisit only after finding a reliable way to
collect profile data from the Goose-generated executable.

## glibc memmem fixed-search path (rejected)

A test-first C helper used glibc `memmem` to find fixed matches in slices of at
least 128 bytes, with a portable `memcmp` fallback. New internal tests covered
offsets, embedded NULs, empty needles, and invalid offsets; the existing fixed
scanner tests cover overlapping matches. The full internal suite, fixed/regex
chunk-boundary check, format checks, and byte-identical output comparison
passed.

Against `9d3cba4`, three pinned rounds on the sparse prefix-collision corpus
made fixed search 9.5% slower and line-numbered `-C 1` context 4.3% slower by
median; fixed and context were slower in every paired round. Regex, an
unmodified control, moved 7.2% faster, and ignore walking moved 1.0% faster.
The helper and candidate-only tests were removed. A dense follow-up was not
warranted. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-memmem-fixed-sparse-120mb-equal4-20261221.md`.

## AVX2 fixed pair-search replacement (rejected)

A test-first candidate replaced Goose's pair scanner with an AVX2 32-byte
candidate scan for case-sensitive fixed searches over slices of at least 128
bytes. It validated every pair candidate against the full pattern and retained
the existing Goose path when AVX2 was unavailable. Internal parity cases
covered false candidates, vector boundaries, the final valid position, and a
nonadjacent pair. The full internal suite, format checks, and fixed/regex
chunk-boundary comparisons passed with byte-identical outputs.

Against `081f1d6`, three pinned rounds on the 24-file / 125 MB sparse
prefix-collision corpus measured fixed search 4.9% slower by the median of
round medians. Regex, an untouched control, changed 1.6% slower; context changed
2.0% slower. Individual rounds varied, and ignore walking changed 2.4% faster.
The candidate did not improve the shared workload, so its helper and tests were
removed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-avx2-pair-scan-sparse-120mb-equal4-20261221.md`.

## Eight-worker sparse search comparison

Against `300f4a4`, the 24-file / 125 MB sparse prefix-collision corpus was
measured with eight search workers and eight workers for ripgrep. All fixed,
regex, and context outputs matched byte-for-byte. In this run, fixed search
measured 24.283 ms at `-j8` versus 21.464 ms with the automatic `-j4` setting;
regex measured 26.504 ms at `-j8` versus 23.858 ms at `-j4`. Eight-worker
context measured 26.984 ms, 1.62x ripgrep and 7.82x GNU grep; the nearest
four-worker context comparison was 25.218 ms in the preceding paired report,
so this cross-run comparison is directional. The extra workers did not improve
fixed or regex throughput on this corpus, and no default change was made.
Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-threads8-sparse-prefix-120mb-equal4-20261221.md`.

## AVX2 bulk fixed-pair candidates

For eligible case-sensitive fixed searches, the binary-detection pass now
records every rare byte-pair candidate in the current chunk while checking the
whole chunk for NUL. The searcher verifies each complete literal before using
the candidate. A bounded 32,768-offset buffer falls back to the existing
candidate search after overflow; CPUs without AVX2 keep the existing path.
Context search verifies its initial candidate through the same full literal
check.

Test-first coverage reproduced two incorrect cases in the prior hint path: a
rare pair on a long nonmatching line could select that line, and a false pair
before a real literal could map to the no-candidate sentinel. The boundary
script now checks both cases with and without context, plus output parity after
40,000 matches overflow the offset buffer. The internal helper tests compare
ordered offsets, NUL positions, vector boundaries, and overflow with a scalar
reference. `make test-internals`, `make test-search-chunk-boundary`,
`make test-32`, `make format-check`, and `git diff --check` pass.

Against `01665b7`, three pinned paired rounds on the 24-file / 125 MB sparse
prefix-collision corpus improved fixed search from 20.121 ms to 19.586 ms
(-2.7%). Regex changed +0.8%, context -1.0%, and ignore walking +0.7%; these
are controls and are not attributed to the fixed path. On a 119 MB dense corpus
with `needle` every other line (3,000,000 fixed matches), fixed search improved
from 59.277 ms to 52.597 ms (-11.3%). The three paired fixed changes were
-11.3%, -16.7%, and -4.3%. Regex changed +1.1%, context -0.9%, and ignore
walking +1.8%, with wider round-to-round movement in the dense run. Outputs
matched byte-for-byte in both comparisons. The gain is limited to eligible
fixed searches; this does not close the overall gap to GNU grep or address the
separate regex and `-P` results. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-bulk-sparse-120mb-equal4-20261221.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-bulk-dense-120mb-equal4-20261221.md`.

## Default-regex mandatory-literal prefilter (rejected)

A test-first prefilter extracted a mandatory literal from each top-level regex
branch and scanned candidate byte pairs before verifying each candidate line
with the real regex. The internal and CLI regressions passed after the prefilter
was changed to inspect the same normalized regex expression used by the CLI;
parity also covered Unicode escapes and false candidate lines.

Against `d492d4a`, three pinned paired rounds on the 24-file / 125 MB sparse
prefix-collision corpus increased four-worker regex time from a 26.841 ms
baseline median to 43.477 ms (+62.0%). The candidate was slower in every paired
round. Fixed search was effectively flat (-1.6% by median), context improved
9.4%, and ignore walking improved 1.0%; these controls do not offset the regex
regression. All fixed, regex, and context outputs matched byte-for-byte. The
prefilter and its candidate-only tests were removed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-mandatory-literal-sparse-120mb-equal4-20261222.md`.

## Fused default-regex prefilter and binary scan (rejected)

A test-first AVX2 helper attempted to fuse NUL detection with Goose's compiled
regex byte-pair filter, then pass the first candidate into the existing regex
matcher. Internal byte-set parity and CLI output checks passed, including
false-prefix, context, dense-match, and large multi-chunk fixtures. A 120 MiB
sparse-prefix comparison initially measured a 13.8% regex improvement by the
median of three round medians, but all modes regressed in its third round and
the external tool controls also slowed. One pinned repeat showed fixed/regex/
context changes of -1.8%/-0.7%/-0.1%, with overlapping round variation. The
dedicated no-match comparison regressed fixed/regex/context by 3.3%/9.2%/3.8%
by median, despite output parity. The helper was removed; the large-chunk CLI
characterization remains. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-prefilter-fused-sparse-120mb-equal4-20261222.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-prefilter-fused-sparse-120mb-equal4-20261222-run2.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-prefilter-fused-nomatch-120mb-equal4-20261222.md`.

## Direct output-buffer printing (rejected)

A test-first printer change removed the temporary per-row byte vector and
copied each rendered row directly into the shared output buffer. Internal
accounting, chunk-boundary, formatting, and full CLI regression checks passed;
fixed, regex, and context outputs matched byte-for-byte in the comparisons.

Three paired rounds on the 24-file / 120 MiB corpus produced inconsistent
results. On sparse matches, median-of-round medians changed fixed search by
-0.0%, regex by +11.8%, and line-numbered `-C 1` context by +1.6%; the regex
paired deltas were +13.3%, -12.4%, and +14.5%. On dense matches, the same
medians changed fixed/regex/context by -4.1%/-7.0%/-5.9%, but round three
contained unusually large changes across all modes (-18.1%/-9.6%/-20.4%), and
the seven-sample timing ranges overlapped. Ignore walking changed +2.1% on the
sparse corpus and -0.1% on the dense corpus. These runs do not establish an
attributable, repeatable gain and include a material sparse regex regression,
so the source change and its candidate-only test were removed. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-direct-output-buffer-sparse-120mb-equal4-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-direct-output-buffer-dense-120mb-equal4-20261222.md`.

## Fused pair overflow short-circuit (rejected)

The AVX2 helper that collects fixed-search pair offsets continues scanning for
NUL bytes after its 32,768-entry candidate buffer fills. The caller discards
that partial list and falls back to finding candidates per line, so a
test-first change stopped enumerating further pair hits while retaining the
NUL scan. Internal tests cover a NUL after overflow; `make test-internals`
passed against both the published helper and the candidate. The benchmark
verified byte-identical fixed, regex, and context output in every round.

Against `6a948bd`, three pinned sparse rounds improved fixed medians in every
pair (20.540/20.466/23.846 ms versus 23.794/21.221/24.954 ms). However, regex
and context controls also moved substantially, so the 13.7% median fixed gain
is not fully attributable. Dense fixed search regressed in two of three pairs:
median-of-round medians rose from 53.650 ms to 62.832 ms (+17.1%). Regex and
context controls changed -0.2% and +4.1% by median, and ignore walking changed
+0.6%. The candidate was removed because the dense fixed regression outweighs
the noisy sparse result. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-nul-only-sparse-120mb-equal4-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-nul-only-dense-120mb-equal4-20261222.md`.

A follow-up all-hit overflow comparison against `b402f2f` used 24 files ×
50,000 rows (1.2 million matches), forcing the same 32,768-entry buffer to
overflow in each file. Output parity passed for fixed, regex, context, and
count-only modes. Fixed full-output changed -0.8% by the median of three paired
rounds. Count-only fixed changed -5.4%, but its regex count control changed
-2.8%; the paired fixed-count deltas (-12.2%, -5.3%, -5.4%) track the control
shifts (-12.0%, -8.0%, -2.8%) and do not establish an attributable gain. The
helper remains unchanged. Added count-output overflow parity to the boundary
suite. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-scan-all-hit-25mb-equal4-20261222.md`.

## Fixed-pair density sampling (rejected)

A test-first adaptive route sampled the first 4 KiB of each eligible fixed
search chunk into a 64-position buffer. Sparse samples kept the full candidate
collection path; dense samples switched to the existing first-candidate scan.
The internal suite and fixed/regex chunk-boundary parity passed, and the
benchmark verified byte-identical output for fixed, regex, and context modes.

Against `db31d61`, three paired rounds on the 24-file / 120 MiB sparse corpus
changed fixed median-of-round medians from 32.254 to 28.140 ms (-12.8%). The
untouched regex and context controls also shifted sharply between rounds, so
the sparse change is inconclusive. On the dense corpus, fixed time rose from
51.086 to 61.434 ms (+20.3%) and was slower in all three pairs (+18.6%,
+21.5%, and +25.2%). That consistent fixed-search regression rejects the
adaptive route. Its production code and wrapper-only test were removed; the
existing fused-helper test still covers candidate overflow followed by NUL
detection. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-adaptive-density-sparse-120mb-equal4-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-adaptive-density-dense-120mb-equal4-20261222.md`.

## Regex no-match chunk line counting (rejected)

A test-first characterization adds more than one input chunk of nonmatching
regex lines followed by a match, and checks both its line number and byte
offset against ripgrep. A candidate shortcut used the existing SIMD byte
counter to advance through a complete chunk after the chunk-wide regex scan
found no match, retaining any incomplete final line. The boundary suite passed
before and after the candidate; paired runs verified exact output parity.

The no-match comparison changed the fixed/regex/context median-of-round
medians from 22.847/25.408/22.083 ms to 21.813/24.417/21.942 ms (-4.5%/-3.9%/
-0.6%). On a one-hit-per-million-lines corpus, the first run changed those
medians from 20.823/24.106/22.314 ms to 20.587/22.845/19.801 ms (-1.1%/-5.2%/
-11.3%). A repeat changed them from 19.198/21.582/20.950 ms to 20.977/23.721/
20.087 ms (+9.3%/+9.9%/-4.1%). The large cross-run and control variation does
not establish a repeatable regex gain, so the shortcut was removed and the
line/offset characterization remains. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-no-match-chunk-skip-120mb-equal4-20261222.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-one-hit-chunk-skip-120mb-equal4-20261222.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-one-hit-chunk-skip-120mb-equal4-20261222-run2.md`.

## Early automatic workers for large flat directories

Automatic non-context searches previously scanned small files sequentially
until they had actually read 16 MiB. On a large flat directory of similarly
sized sub-1-MiB files, this delayed the worker pool even when the total input
was already known to be much larger. The automatic path now samples file sizes
and starts workers once the projected total is at least 32 MiB, with file sizes
within a 2x range. Larger individual files and the existing observed 16 MiB
threshold retain their immediate behavior. Nested trees keep the existing
observed-size fallback.

The regression fixture has 40 files, each about 1 MB, and verifies exact
output parity with ripgrep. It also checks that automatic workers start within
10 search-path log entries, including the root directory. The internal suite,
parallel CLI regression, format check, and main build passed. A test-first
nested variant confirmed that this early projection is currently limited to
flat directories; it fell back to the 16 MiB observed-size threshold and was
removed from the early-start assertion.

Three paired rounds against `15c144a` used a 40-file / 39.3 MB flat corpus and
a 192-file / 12 MB corpus. Every fixed, regex, context, and count output
comparison matched; automatic worker selection is disabled for context mode.
Default-thread medians improved in every measured mode:

| Corpus / mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| 39.3 MB fixed | 20.378 | 16.987 | -16.6% |
| 39.3 MB regex | 22.616 | 18.554 | -18.0% |
| 39.3 MB count fixed | 20.691 | 17.579 | -15.0% |
| 39.3 MB count regex | 22.084 | 19.192 | -13.1% |
| 12 MB fixed | 12.685 | 12.529 | -1.2% |
| 12 MB regex | 14.139 | 13.330 | -5.7% |
| 12 MB count fixed | 13.291 | 12.396 | -6.7% |
| 12 MB count regex | 13.020 | 12.744 | -2.1% |

These are three-round medians from one warm-cache host and apply to automatic
thread selection on the tested flat-directory workloads. Explicit `-j4`
measurements were noisy and do not show an attributable improvement. The
heuristic does not address the broader per-file scan and matcher gap to rg and
GNU grep. Paired reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-auto-workers-estimate-many-small-files-40mb-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-auto-workers-estimate-small-files-12mb-20261222.md`.

## Larger output flush threshold (rejected)

A candidate raised `OUTPUT_FLUSH_BYTES` from 64 KiB to 256 KiB to reduce
write calls for dense output. The pinned 24-file / 119 MB corpus matched 50%
of lines. Fixed, regex, context, and count output matched byte-for-byte across
the baseline, candidate, ripgrep, and GNU grep.

Against `cb6fe29`, three paired four-worker rounds changed the median-of-round
medians by +1.6% fixed, -0.8% regex, and +0.8% context; count-only fixed and
regex changed -2.9% and -1.1%. The four-worker paths do not use this flush
threshold. Single-worker medians changed -2.9% fixed, -2.2% regex, and -2.3%
context, but paired deltas reversed across rounds. Count-only controls moved
despite not using the threshold, indicating enough run variation to make the
small single-worker shifts inconclusive. The candidate was removed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-flush-threshold-256k-dense-120mb-equal4-20261222.md`.

## mmap chunk fast path

`simple_search_fast_path` previously rejected `--mmap`, leaving fixed, regex,
and context search on the generic per-line path. The fast path now accepts
mmap input and enables fixed pair scanning, regex candidate scanning, and
context candidate scanning. The initial 64 KiB binary probe remains. For later
NUL bytes, the current path checks selected lines before printing them; a NUL
on a selected line emits the binary notice and stops that file. This avoids a
full chunk-wide NUL scan before optimized candidate dispatch.

Test-first coverage first failed because mmap fixed, regex, and context options
did not select the simple chunk path. The new internal dispatch check passes.
The chunk-boundary suite compares mmap fixed, regex, and context output with
ripgrep and checks a NUL after the initial 64 KiB binary probe for fixed,
regex, and context modes, including its file-relative binary notice offset.
`make test-internals`, `make test-search-chunk-boundary`,
`make format-check`, `make test`, and `git diff --check` passed. All tested
outputs matched byte-for-byte.

Three pinned paired rounds against `cf07484` used 24 files, 6,000,000 rows,
and 119,904,888 bytes with `--mmap` enabled. The change reduced the
median-of-round medians by 78.9% for fixed search (103.752 to 21.888 ms),
79.5% for regex (118.523 to 24.321 ms), and 75.7% for `-C 1` context
(113.570 to 27.641 ms). Ignore walking changed +1.4% as a control. Output
parity passed against the baseline, ripgrep, and GNU grep in every round.
Grip/gg remains 1.59x, 1.63x, and 1.47x slower than ripgrep in fixed, regex,
and context modes on this mmap workload; this narrows that mode's gap but does
not close the broader throughput gaps. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-fastpath-120mb-20261222.md`.

### Current mmap candidate: high-collision and dense matches

The current candidate was compared with published baseline `f13877f`, ripgrep
16.0.0, and GNU grep 3.11. Both workloads used `--mmap`, CPUs 8,10,12,13,
seven warm samples per tool and mode, and three alternating baseline/candidate
rounds. Every fixed, regex, and context output and exit status matched across
the tools; no correctness gap appeared in these tested cases.

The 113 MB high-collision corpus had 5,999,999 false-prefix rows and one final
match. Output contained one fixed line, one regex line, and two context lines;
all statuses were 0. Candidate `-j4` throughput was 2241.1/4326.8/2180.8
MiB/s for fixed/regex/context, versus 5979.8/6348.5/5904.0 MiB/s for ripgrep
and 4406.5/4516.9/2201.0 MiB/s for GNU grep. Candidate medians improved over
the baseline by 62.0% fixed, 81.0% regex, and 63.8% context. It remains slower
than ripgrep in all three modes, slower than GNU grep for fixed and regex, and
effectively tied with GNU grep for context.

The 119 MB dense corpus matched every other row. Output contained 3,000,000
fixed lines, 3,000,000 regex lines, and 6,000,023 context lines; all statuses
were 0. Candidate `-j4` throughput was 1495.7/1310.9/528.8 MiB/s, versus
1128.8/854.7/459.8 MiB/s for ripgrep and 29339.8/31037.1/31616.5 MiB/s for
GNU grep. Candidate medians improved over the baseline by 62.4% fixed, 63.1%
regex, and 29.9% context. It beat ripgrep in each dense mode, while GNU grep
was much faster on this all-lines-hit workload. These are synthetic,
single-host warm-cache measurements.

Full ranges, samples, statuses, and paired results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-mmap-fastpath-f13877f-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-dense-113mb-mmap-fastpath-f13877f-20261223.md`

## Fused fixed scan for per-file counts

Plain fixed-string `-c` searches now use the existing fused pair/NUL candidate
scanner when their full-chunk binary check is required. Per-file line counts
still count each matching line once even when the literal occurs multiple
times on that line. `--count-matches` and context-count combinations remain on
their existing paths.

Test-first dispatch coverage first failed because plain fixed `-c` did not
select the fused scanner. The internal dispatch test now checks that eligibility
and excludes `--count-matches` and context. CLI regressions check repeated
literal hits on one line and a late NUL in binary input. Native and 32-bit full
tests, format validation, benchmark-density parity, and `git diff --check`
passed.

Three pinned paired rounds against `a0633f9` used the 24-file, 6,000,000-row,
119,904,888-byte warm-cache corpus with `-j4`; each cell is a seven-sample
median. Fixed count-only medians changed by -2.2%, +2.7%, and +0.5% on sparse
matches, -7.3%, -4.8%, and -0.3% on no-match input, and -25.5%, -24.8%, and
-26.2% on dense input. The median-of-round medians were -1.3%, -6.4%, and
-26.2%, respectively. Dense fixed counts improved in all rounds while the
regex count control stayed within +0.6%; the sparse result is neutral, and
no-match controls also moved, so those cases do not establish an attributable
gain. Normalized per-file output and counts matched the published baseline,
ripgrep, and GNU grep; explicit repeated-hit and late-NUL cases passed. The
change is retained for the consistent dense-count improvement. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-count-fused-sparse-120mb-equal4-20261222.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-count-fused-nomatch-120mb-equal4-20261222.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-count-fused-dense-120mb-equal4-20261222.md`.

## Direct fused fixed line counter (rejected)

A follow-up tried to count complete fixed-match lines inside the AVX2 C
candidate scan, avoiding the candidate-offset buffer and per-candidate Goose
line handling. Internal tests covered vector boundaries, repeated matches,
NUL positions, and a carried line prefix. The chunk-boundary regression now
also checks 180,001 matching records across multiple chunks, including a
record split at a chunk boundary and a final unterminated match.

On the 600,000-row dense corpus, fixed count improved 3.3% but the regex count
control improved 2.8%, so that run did not isolate an attributable gain. On a
6,000,000-row, 100%-match corpus, the baseline's final two fixed-count medians
were 24.910 and 25.950 ms. The candidate measured 52.055 and 52.678 ms, about
2.1x slower than the warmed baseline. The first baseline round was a 49.821 ms
outlier. The candidate was removed after two rounds; the CLI regression test
remains. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-count-direct-fused-dense-120mb-partial-20261222.md`.
The smaller dense and default-density comparisons are recorded in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-count-direct-fused-dense-12mb-equal3-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-count-direct-fused-12mb-equal3-20261222.md`.

## Current cross-tool throughput baseline (2026-12-22)

The published source `a5e1563` was remeasured against ripgrep 16.0.0 and GNU
grep 3.11 on the 5950X host. The comparisons use 24 files × 250,000 rows,
warm cache, seven samples per tool and mode, grip/gg `-j4`, and ripgrep
`--threads 4`; output parity passed in every run. These are workload-specific
results, not a general ranking:

| Workload / mode | grip/gg (ms) | ripgrep (ms) | GNU grep (ms) | grip/gg / rg | grip/gg / grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| No match, fixed | 19.866 | 12.761 | 22.883 | 1.56× | 0.87× |
| No match, regex | 21.708 | 14.546 | 23.235 | 1.49× | 0.93× |
| No match, `-C 1` | 20.194 | 14.118 | 50.885 | 1.43× | 0.40× |
| Sparse, fixed | 21.247 | 14.602 | 3.306 | 1.45× | 6.43× |
| Sparse, regex | 23.777 | 17.523 | 3.600 | 1.36× | 6.61× |
| Sparse, `-C 1` | 25.171 | 20.551 | 3.529 | 1.22× | 7.13× |
| Sparse count, fixed | 20.805 | 13.536 | 3.312 | 1.54× | 6.28× |
| Sparse count, regex | 23.238 | 16.681 | 3.224 | 1.39× | 7.21× |
| 50% match, fixed | 54.590 | 87.949 | 3.599 | 0.62× | 15.17× |
| 50% match, regex | 68.772 | 110.059 | 3.480 | 0.62× | 19.76× |
| 50% match, `-C 1` | 173.678 | 207.555 | 3.467 | 0.84× | 50.09× |

Grip/gg loses to both external tools on sparse and sparse count cases, but
wins against ripgrep on the 50% match cases. On no-match data, it is slower
than ripgrep and close to GNU grep for fixed and regex. The largest ripgrep
ratios here are 1.56× for no-match fixed and 1.54× for sparse fixed count.
GNU grep's very low sparse and dense medians are repeatable within each
seven-sample run; they are retained as measured and need separate
investigation before drawing cross-workload conclusions. The no-match `--mmap`
control changed grip/gg's
fixed/regex/context medians from 19.866/21.708/20.194 ms to
20.198/22.209/20.231 ms, so it did not close the gap on that workload.

The 120 MB no-match CPU profile attributes fixed-search samples to the AVX2
pair/NUL scan and regex samples primarily to Goose's `gs_scan_pair` and
`gs_scan_any`. Sparse profiles show the same scanner families, with more
per-match work. These gprof samples are coarse and instrumented; use them to
choose candidates, not as uninstrumented timing evidence. A small syscall
profile shows grip/gg using substantially more `read` calls than GNU grep on
its 12 MB fixture, while ripgrep's read count is similar to grip/gg. It does not
by itself explain the scan-throughput gap. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-nomatch-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-sparse-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-dense-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-count-sparse-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-mmap-nomatch-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-nomatch-120mb-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-sparse-120mb-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-syscalls-current-sparse-12mb-20261222.md`

## Default-regex pair prefilter (rejected)

A prototype extracted the first two literal bytes from every top-level branch
of eligible case-sensitive regexes, scanned the pair union with AVX2 while
checking NULs, then verified candidate lines with the existing regex matcher.
The internal scanner/parser checks and CLI parity tests passed.

Three pinned paired rounds against `889d274` used 24 files × 25,000 rows
(11,990,487 bytes), four search threads, seven warm-cache samples per tool,
and count-only controls. Output matched byte-for-byte. Median-of-round medians:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Regex | 16.010 | 23.983 | +49.8% |
| Regex count | 14.928 | 24.204 | +62.1% |
| Fixed control | 14.245 | 13.560 | -4.8% |
| Fixed count control | 14.320 | 14.819 | +3.5% |
| `-C 1` context control | 14.301 | 14.960 | +4.6% |

The candidate regex run remained 2.84× slower than ripgrep and 7.03× slower
than GNU grep. The controls stayed near baseline, while regex regressed in all
three rounds. The extra pair-union pass and per-candidate line verification
cost more than the existing regex engine's chunk scan on this workload, so the
prototype was removed. Do not repeat this design without changing its scan or
verification strategy. The report path includes `120mb`, but this run's corpus
was 11,990,487 bytes:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-pair-prefilter-120mb-equal4-20261222.md`.

## AVX2 Goose runtime scan interposition (rejected)

A temporary wrapper used AVX2 for large Goose `gs_scan_any` and `gs_scan_pair`
calls with simple byte sets, falling back to the compiler runtime for short
inputs and unsupported set forms. The wrapped build passed `make test-internals`,
the full `make test` suite, and the CLI chunk-boundary comparison. Three pinned
paired rounds used 24 files × 250,000 rows, four search threads, and byte-for-byte
output checks. Median-of-round medians:

| Workload | Fixed (baseline → candidate) | Regex (baseline → candidate) | Context (baseline → candidate) |
| --- | ---: | ---: | ---: |
| Sparse | 27.432 → 25.761 ms (-6.1%) | 30.765 → 27.205 ms (-11.6%) | 30.667 → 31.013 ms (+1.1%) |
| No match | 24.206 → 24.699 ms (+2.0%) | 25.711 → 26.642 ms (+3.6%) | 23.681 → 24.369 ms (+2.9%) |
| 50% match | 60.142 → 63.288 ms (+5.2%) | 79.367 → 88.094 ms (+11.0%) | 210.520 → 217.158 ms (+3.2%) |

Ignore walking changed +2.3% on sparse, -3.6% on no-match, and +4.3% on dense
data. The sparse regex win did not carry to no-match or dense workloads; dense
regex regressed in all three paired rounds. The wrapper was removed. Long-chunk
regex literal-union and range parity cases remain in
`scripts/test_search_chunk_boundary.sh`. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-runtime-avx2-scan-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-runtime-avx2-nomatch-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-runtime-avx2-dense-120mb-equal4-20261222.md`

## Four-vector AVX2 fixed-candidate scan (inconclusive, removed)

A candidate unrolled the fused fixed-search pair/NUL scanner across four AVX2
vectors, checking all four NUL masks before collecting pair offsets. Expanded
the internal parity coverage through 1 KiB, including pair and NUL positions at
the unroll boundaries. `make test-internals` passed both before and after the
candidate, and the paired benchmark verified fixed, regex, context, and count
output against the references.

Three pinned paired rounds on the 24-file / 120 MiB sparse corpus used four
workers and seven warm-cache samples per tool. The fixed median-of-round
medians changed from 20.354 to 22.101 ms (+8.6%); fixed count changed from
19.317 to 20.987 ms (+8.6%). Regex and context controls also moved slower by
16.2% and 6.2%, and regex count by 8.0%, so the host shifts prevent attributing
the fixed deltas cleanly. The unroll showed no throughput gain and was removed;
the expanded boundary tests remain. No-match and dense follow-up runs were
skipped because the sparse screen did not show a candidate win. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-unroll-sparse-120mb-20261222.md`.

## Goose `-O1` inlining level (inconclusive)

This setting was screened on source `2086f27` on 2026-12-20. On a 120 MiB
no-match corpus at one worker, `-O1` changed fixed/regex/context by
-6.5%/-9.0%/+3.1%; on a 192-file sparse corpus, it changed them by
-2.4%/+2.9%/-0.8%. The earlier reports are
`/home/kyz/.local/state/codex/benchmarks/gripgrep-inline-o1-vs-o2-120mb-equal1-20261220.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-inline-o1-vs-o2-sparse-192files-equal4-20261220.md`.

On current source `9257911`, an `-O1` Goose build was compared with the default
`-O2` build on the same 24-file, 120 MiB sparse corpus. Fixed, regex, context,
and normalized count outputs matched ripgrep and GNU grep byte-for-byte.
Median-of-round medians favored `-O1` by 7.9% fixed, 11.9% regex, 8.8%
context, 9.2% fixed count, and 8.4% regex count. Ignore walking regressed
6.2%.

The paired deltas were mixed: the first round was slower for `-O1` in every
search mode, while later rounds were faster. Ripgrep and GNU grep timings also
shifted substantially between rounds. A concurrent `llama-server` used about
3.5 CPU cores during the run, alongside browser and ClickHouse activity, and
the sample ranges overlap. These measurements cannot attribute the apparent
search gains to the inlining level, so the default remains `-O2`. Revisit on a
quieter host before changing build settings. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-inline-o1-cross-120mb-equal4-20261222.md`.

The current-source dense screen used source `2b50e25` for both binaries and
compared the normal `-O2` build with a Goose `-O1` candidate on 24 × 25,000
rows (11.4 MB), with `needle` every other row. Three pinned paired rounds used
seven warm samples per tool and mode. Fixed, regex, and line-numbered `-C 1`
context output and exit status matched across both Goose builds, ripgrep, and
GNU grep (300,000 fixed hits, 300,000 regex hits, and 600,023 context lines).

Median-of-round medians for `-O1` versus `-O2` were +2.5% fixed, +3.7% regex,
and -0.8% context; the default-thread fixed and regex controls were each
0.5% slower. Ignore walking was 16.4% slower. These small, mixed changes do
not support changing the compiler setting, so retain `-O2`. The pinned run
took 305.36 seconds with no scheduler wait. Full samples and commands:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-inline-o1-current-dense-12mb-2b50e25-20261225.md`

## Single before-context plain-printer fast path (rejected)

A candidate routed the one-line before-context case through the plain search
printer whenever simple output was eligible. The existing exact-output
characterization passed, and the paired 120 MiB dense comparison verified
fixed, regex, and context outputs byte-for-byte across tools. Three paired
rounds used 24 files, four search workers, and seven warm-cache samples per
tool. Median-of-round medians:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed | 57.018 | 54.960 | -3.6% |
| Regex | 79.277 | 85.229 | +7.5% |
| `-C 1` context | 221.612 | 231.905 | +4.6% |
| Ignore walk | 13.691 | 13.559 | -1.0% |

Context was slower in each paired round (+6.3%, +1.3%, and +2.8%). The fixed
gain does not apply to the changed path. Regex was also slower in all rounds
(+23.8%, +1.5%, and +7.5%); this control's variable magnitude shows the host
was noisy, but it does not change the context regression. The candidate was
removed; retain the characterization test. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-before-context-plain-printer-dense-120mb-20261222.md`.

## Eight-worker no-match screen (rejected)

The current source `31e9b87` was measured against itself in three pinned
paired rounds on the 120 MiB no-match corpus. Every fixed, regex, and context
output matched across the tools. For fixed and regex, the six interleaved
seven-sample medians compared explicit `-j8` with the automatic `-j4` setting:

| Mode | `-j8` (ms) | Automatic `-j4` (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed | 30.900 | 25.330 | +22.0% |
| Regex | 34.619 | 29.868 | +15.9% |

Eight workers were slower in all six individual comparisons for both modes,
so the automatic four-worker cap stays. The run's context comparison used
`-j8` versus `-j1`, not automatic `-j4`, and is not used to choose the context
default. The host had active background workloads and external-tool controls
shifted between rounds; treat these as workload-specific paired timings.
Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-nomatch-threads8-120mb-20261222.md`.

## Regex no-match chunk skipping (rejected)

A candidate skipped per-line splitting when the regex pre-scan found no
candidate in a complete reader chunk. It counted record terminators and kept
the trailing incomplete line so later chunks retained exact line numbers and
byte offsets. The candidate passed `make test-internals` and
`make test-search-chunk-boundary`; the boundary case now includes 400,000
no-match lines before a final match, spanning several chunks and a split line.

Three pinned paired rounds on the 120 MiB no-match corpus changed regex
median-of-round medians from 22.908 to 22.093 ms (-3.6%). Fixed search, an
unchanged control, also improved 3.8%; context changed +0.7%. On the sparse
corpus, regex changed +1.0%, while fixed and context changed +2.9% and +4.6%;
round-to-round movement was large across all modes. These controls do not show
an attributable regex throughput gain, so the fast path was removed. Keep the
expanded boundary regression case. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-no-match-skip-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-sparse-skip-120mb-equal4-20261222.md`

## Whole-record output append (rejected; CRLF parity fixed)

A candidate appended complete raw records in the plain printer when trimming
and `--max-columns` were disabled, avoiding a separate record-terminator push.
A new boundary fixture exposed a separate output mismatch: with `--crlf`, a
final unterminated matching record ended in LF in grip/gg but CRLF in ripgrep.
The generic and plain printers now emit CRLF for that final record; complete
input records retain their original terminators, and NUL-delimited records
remain NUL-delimited. The candidate-only append fast path was removed.

Three pinned paired rounds on a 120 MiB, 50%-match corpus produced these
median-of-round medians:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed | 57.710 | 58.163 | +0.8% |
| Regex | 76.346 | 77.440 | +1.4% |
| `-C 1` context | 204.910 | 204.294 | -0.3% |
| Ignore walk | 13.063 | 14.656 | +12.2% |

The unrelated ignore-walk control moved substantially, and the search modes
showed no repeatable gain. Reject the output fast path and retain only the
CRLF correctness fix. `make test-search-chunk-boundary` and `make test` passed
after removing the fast path. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-raw-record-append-dense-120mb-20261222.md`.

## libc `memchr` binary-detection scan (rejected)

A candidate routed large binary-NUL checks through libc `memchr` instead of
Goose's `find_any` set scan. The candidate passed internal NUL-boundary tests,
chunk-boundary tests, format checks, and byte-for-byte output comparisons
against ripgrep and GNU grep.

Across three pinned paired rounds on 120 MiB corpora, the full-output sparse
and no-match workloads appeared faster in every mode:

| Workload | Fixed | Regex | `-C 1` context |
| --- | ---: | ---: | ---: |
| Sparse change | -13.6% | -17.5% | -17.9% |
| No-match change | -12.4% | -12.4% | -12.9% |
| Dense 50%-match change | +3.5% | -0.8% | +3.0% |

However, count-only controls did not corroborate a consistent scan gain:
sparse changed -4.0% fixed and +0.1% regex; no-match changed +5.3% fixed and
+5.1% regex. On this host, eligible fixed/context chunks use the existing
fused AVX2 pair/NUL scan, so their sparse/no-match movement is not attributable
to the new helper. Search and traversal controls also moved materially between
rounds, and dense results were mixed. The full-output gains therefore do not
establish a repeatable benefit from libc `memchr`; the candidate and its tests
were removed.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-find-nul-memchr-sparse-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-find-nul-memchr-nomatch-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-find-nul-memchr-dense-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-find-nul-memchr-count-sparse-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-find-nul-memchr-count-nomatch-120mb-equal4-20261222.md`

## Context fused scan with full tail counting (rejected)

The first context variant fused fixed-pair, NUL, and full-chunk newline
counting. It could reuse that total after a candidate match, but the count
added work to chunks after the first pair. Internal and chunk-boundary tests
passed. On the 120 MiB no-match corpus, three pinned paired rounds against
`2c7dcff` changed median-of-round medians by +6.1% fixed, +4.8% regex, and
+3.8% context. The context candidate median was 23.470 ms versus 22.619 ms
baseline; the controls also moved across rounds, so this did not establish a
repeatable throughput gain. Removed total-after-pair counting. The narrower
follow-up returns prefix counts for pair hits and full counts only when no
pair is found.

Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-fused-newline-nomatch-120mb-equal4-20261222.md`.

A narrower variant counted only through the first pair, or through the whole
chunk when no pair existed. It also passed internal and chunk-boundary tests,
but three pinned paired rounds changed context median-of-round medians from
19.785 to 20.979 ms (+6.0%). Fixed changed +6.8% and regex -0.2%; the controls
varied, and context was slower in all three individual rounds. This did not
show an attributable gain, so the fused context scan was removed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-fused-prefix-newline-nomatch-120mb-equal4-20261222.md`.

## 4 MiB search chunks (rejected)

Raised the shared reader chunk size from 1 MiB to 4 MiB and moved the
chunk-boundary fixture to the new boundary. `make test-search-chunk-boundary`
passed with fixed and regex output matching ripgrep, including mmap and
context. Three pinned paired rounds on the 120 MiB no-match workload verified
all outputs but regressed each search mode in every round:

| Mode | Baseline median (ms) | 4 MiB median (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed | 21.370 | 25.130 | +17.6% |
| Regex | 23.365 | 25.844 | +10.6% |
| `-C 1` context | 21.977 | 24.663 | +12.2% |

Ignore walking changed -3.6%, which does not explain the slower search paths.
Restored the 1 MiB chunk size and original boundary fixture. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-chunk4m-nomatch-120mb-equal4-20261222.md`.

## 512 KiB reader chunk for plain fixed search (retained)

Reduced the shared reader chunk from 1 MiB to 512 KiB and moved the fixed and
regex boundary fixture to the new edge. `make test-search-chunk-boundary`
passed. Three pinned paired comparisons used 24 files / 125 MB, four search
workers, seven warm samples per tool, and byte-for-byte output checks against
ripgrep and GNU grep. The sparse corpus used `needle` every 101 lines and
`target-42` every 251; the dense corpus matched every other line.

Median-of-round medians:

| Workload | Mode | 1 MiB baseline (ms) | 512 KiB (ms) | Change |
| --- | --- | ---: | ---: | ---: |
| No-match | Fixed | 25.811 | 22.673 | -12.2% |
| No-match | Regex | 26.483 | 27.041 | +2.1% |
| No-match | `-C 1` context | 23.900 | 23.357 | -2.3% |
| Sparse | Fixed | 26.002 | 24.597 | -5.4% |
| Sparse | Regex | 28.732 | 27.292 | -5.0% |
| Sparse | `-C 1` context | 31.443 | 28.951 | -7.9% |
| Dense (50%) | Fixed | 63.740 | 61.311 | -3.8% |
| Dense (50%) | Regex | 81.249 | 85.419 | +5.1% |
| Dense (50%) | `-C 1` context | 198.070 | 204.592 | +3.3% |

The global reader setting had no safe broad win: dense regex and context
regressed, with large paired-round swings. Keep 1 MiB for regex, context,
count-only, decoded, mmap, compressed, and other special paths. Route only plain,
non-context fixed-string file search through 512 KiB chunks. This is the same
fixed, non-context read loop measured above; the selector runs once per file
and does not change that loop. The focused boundary regression puts a fixed
match across 512 KiB and a regex match across 1 MiB. Internal selector tests
check that context, count-only, byte-limited, mmap, text, NUL-delimited,
decoded, streaming, regex, and line-buffered searches keep 1 MiB.

The no-match and sparse ignore-walk controls moved -0.2% and +6.7%,
respectively, and do not explain the search-specific results. Reused these
measurements for the scoped fixed path rather than repeating the costly full
set: the matched fixed path and 512 KiB read size are identical; dense regex
and context remain on their measured 1 MiB path. Output parity is rechecked by
`make test-search-chunk-boundary` against ripgrep for both chunk edges.
Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-chunk512k-nomatch-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-chunk512k-sparse-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-chunk512k-dense-120mb-equal4-20261222.md`

The chunk-boundary check took 1:28. The paired no-match, sparse, and dense
comparisons took 2:17, 2:51, and 7:31 respectively (12:39 total); dense timing
includes formatting three million match lines per tool. The benchmark targets
trap-cleaned their private scratch. Reuse these reports and rerun a dense
full-output comparison only when a later candidate changes the matched-output
path or when a focused dense check is required.

## 256 KiB fixed-only reader chunk (rejected)

Screened a 256 KiB fixed-only chunk against published `919d28e` with the same
plain fixed-search path. The expected-red selector test failed against the
512 KiB baseline, then passed after the candidate change. The chunk-boundary
suite matched ripgrep at the 256 KiB fixed and 1 MiB regex boundaries, and the
format check passed.

The first paired timing gate used 24 files × 25,000 rows (12 MB), four search
workers, three alternating rounds, seven warm samples, and output parity across
grip/gg, ripgrep, and GNU grep. On no-match fixed search, round medians were:

| Round | 512 KiB baseline (ms) | 256 KiB candidate (ms) | Change |
| ---: | ---: | ---: | ---: |
| 1 | 12.103 | 12.020 | -0.7% |
| 2 | 14.174 | 13.379 | -5.6% |
| 3 | 11.786 | 12.905 | +9.5% |
| Median of rounds | 12.103 | 12.905 | +6.6% |

The fixed result did not repeat: the candidate was slower in round three and
6.6% slower by the median of round medians. Untouched regex and context control
medians also shifted (-4.6% and +0.6%), indicating substantial host variation.
Reject 256 KiB without running the slower sparse and dense follow-ups; restore
the published 512 KiB fixed-only chunk. The candidate boundary and internal
checks passed before restoration, and the restored-source chunk-boundary check
passed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-chunk256k-nomatch-12mb-equal4-20261222.md`.

## Exact-source dense CPU profile (diagnostic)

Profiled source `4bfde7b` on 24 files / 6,000,000 rows / 114 MB with a match
every other row, 20 instrumented single-thread runs per mode. The profile
reported 46.9% self time in `print_context_line` for dense context; fixed and
regex samples also named Goose runtime and output helpers alongside scanner
functions. This profile is not an uninstrumented timing result.

The gprof call graph attributes millions of calls to functions whose source
call sites cannot account for those counts (for example, canonical-path
resolution while hyperlinks are inactive). Treat its per-function attribution
as suspect and do not select an optimization from these percentages alone.
Use direct paired benchmarks for candidate decisions. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-4bfde7b-dense-120mb-20261222.md`.
The instrumented build took 1:27 and the complete profiling target took 1:56;
its private `/tmp` fixture was trap-cleaned.

## Per-worker fixed-candidate buffer reuse (rejected)

A behavior-preserving refactor reused the 32,768-entry fixed pair-offset
buffer across files handled by each search worker, instead of allocating a new
buffer for each file. A new reused-buffer characterization checked that later
candidate scans overwrite earlier offsets and that an empty scan does not
report stale positions. The candidate passed `make test-internals`,
`make format-check`, and `make test-search-chunk-boundary`; all three tools
also returned identical empty output in the timing run.

The first timing gate used 24 files × 25,000 rows (12 MB), no matches, four
search workers, three alternating rounds, and seven warm samples. Fixed
`-j4` round medians were:

| Round | Baseline `7c551d6` (ms) | Candidate (ms) | Change |
| ---: | ---: | ---: | ---: |
| 1 | 11.867 | 12.015 | +1.2% |
| 2 | 11.989 | 13.066 | +9.0% |
| 3 | 11.399 | 13.604 | +19.3% |
| Median of rounds | 11.867 | 13.066 | +10.1% |

The fixed path was slower in all three pairs. Regex and context controls were
also +2.4% and +3.7% by median, with wide round movement, while ignore walking
was -2.5%; these controls show host variation but do not explain away the
repeated fixed regression. Reject the buffer reuse and stop before sparse and
dense runs. Restored the published source, rebuilt it, and passed the
chunk-boundary check again. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-candidate-worker-buffer-nomatch-12mb-equal4-20261222.md`.

## Reusable regular-file read chunk (rejected)

A test-first refactor moved the raw search chunk buffer outside the read loop
and reset its length before each read, attempting to reuse its allocation
across chunks. The stale-tail characterization failed first on the missing
reset helper, then passed with the implementation. The candidate passed
`make test-internals`, `make format-check`, and `make test-search-chunk-boundary`;
the restored source passed the chunk-boundary check again.

The first timing gate used 24 files × 250,000 rows (120 MB), no matches, four
search workers, three alternating rounds, and seven warm samples. Fixed
`-j4` round medians were:

| Round | Baseline `f784971` (ms) | Candidate (ms) | Change |
| ---: | ---: | ---: | ---: |
| 1 | 21.729 | 23.796 | +9.5% |
| 2 | 19.654 | 18.505 | -5.8% |
| 3 | 20.310 | 21.528 | +6.0% |
| Median of rounds | 20.310 | 21.528 | +6.0% |

Fixed improved in only one pair and was 6.0% slower by median of round
medians. Regex and context controls also moved (+0.8% and +2.4% by median),
and ignore walking changed +7.3%. There is no repeatable gain to attribute to
the buffer reuse, so reject it and skip sparse/dense follow-ups. Restored the
published implementation. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-candidate-reusable-chunk-nomatch-120mb-equal4-20261222.md`.

## Full-pattern verification in the AVX2 fixed scan (rejected)

A test-first C helper fused full fixed-pattern verification into the AVX2
pair/NUL scan and returned only exact match offsets. Its internal scalar
reference covered false pair hits, overlapping matches, vector boundaries,
match-buffer overflow, and NUL detection after overflow. The missing-helper
link failure reproduced first; the implementation then passed
`make test-internals`, `make format-check`, `make test-search-chunk-boundary`,
and the full `make test` suite. The CLI parity checks matched all three tools.

Two 24-file × 250,000-row (120 MB) no-match comparisons against `be80f6c` each
used four search workers, three alternating rounds, and seven warm samples.
The first run's median-of-round-medians changed fixed from 18.749 to 21.073 ms
(+12.4%), regex from 20.531 to 23.104 ms (+12.5%), and context from 19.167 to
21.206 ms (+10.6%); ignore walking was +0.2%. The second run changed fixed from
20.578 to 22.320 ms (+8.5%), regex from 23.711 to 23.689 ms (-0.1%), and
context from 21.701 to 22.643 ms (+4.3%); ignore walking was +1.3%.

The second run's fixed paired changes varied from +0.1% to +26.6%, while regex
and context controls also moved widely. Neither run shows a repeatable fixed
search gain, and the reports do not isolate an effect from host variation.
The candidate was removed, the published source was rebuilt and its
chunk-boundary parity passed again. Sparse and dense follow-ups were skipped.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-full-pattern-nomatch-120mb-equal4-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-full-pattern-nomatch-120mb-equal4-20261222-run2.md`.

## Repeated CPU dispatch initialization (rejected)

A small dispatch cleanup removed `__builtin_cpu_init()` from the two AVX2
pair/NUL runtime-dispatch wrappers, leaving `__builtin_cpu_supports("avx2")`
in place. The candidate passed `make test-internals`, including scalar parity
coverage for both pair scanners, and `make test-search-chunk-boundary`.

Two pinned first-gate comparisons used 24 files × 25,000 rows (12 MB), no
matches, four search workers, three alternating rounds, and seven warm samples.
The first run changed fixed search from 13.515 to 12.796 ms (-5.3%) by the
median of round medians; regex changed -1.2% and context -0.1%. The repeat
changed fixed search from 12.949 to 14.029 ms (+8.3%), while regex changed
-3.8% and context -3.1%. Ignore walking changed -8.3% in the first run and
+2.6% in the repeat. The opposing fixed results and control movement provide
no repeatable gain, so the cleanup was removed and the 120 MB follow-up was
skipped. The restored published source passed the chunk-boundary parity check.
Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-init-dispatch-nomatch-12mb-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-init-dispatch-nomatch-12mb-20261222-run2.md`.

## Combined AVX2 testz mask for empty candidate vectors (rejected)

A candidate combined the NUL and first-pattern-byte equality vectors and used
one `_mm256_testz_si256` check to skip movemask extraction when neither byte
occurred in the current vector. The existing internal scanner parity suite
and fixed/regex chunk-boundary output checks passed.

The pinned first gate used 24 files × 25,000 rows (12 MB), no matches, four
search workers, three alternating rounds, and seven warm samples. The fixed
median of round medians regressed from 13.502 to 14.460 ms (+7.1%). Regex and
context controls also moved slower by 12.6% and 10.6%; ignore walking was flat.
The candidate was removed after the no-match gate failed, and the dense
follow-up was skipped. The restored published source passed the chunk-boundary
check. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-combined-testz-fixed-nomatch-12mb-20261222.md`.

## Dense fixed-candidate line-range map (rejected)

A test-first AVX2 helper mapped sorted fixed-pair candidates to their complete
LF-delimited records, so dense candidate chunks could skip repeated per-match
newline and backward line-start scans. Internal coverage checked candidates
around vector boundaries and in an unterminated tail. A CLI regression used
3,001 pair candidates, multiple matches on some lines, and a final unterminated
matching row. `make test-internals` and `make test-search-chunk-boundary`
passed with the candidate.

Two pinned first-gate comparisons used 24 files × 25,000 rows (12 MB), a match
every other row, four search workers, three alternating rounds, and seven warm
samples. The first run changed fixed search from 16.406 to 14.927 ms (-9.0%),
but regex and context controls also improved 6.4% and 4.3%. In the repeat,
fixed search regressed from 16.095 to 16.594 ms (+3.1%) and was slower in all
three paired rounds; regex changed +2.9% and context -0.8%. The results do not
show a repeatable fixed-search gain, so the candidate was removed and the
120 MB dense run was skipped. The restored published source passed the
chunk-boundary check. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-candidate-line-map-dense-12mb-20261222.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-candidate-line-map-dense-12mb-20261222-run2.md`.

## Single-file no-match throughput diagnostic

Three repeated runs compared the published-source `gg` binary with ripgrep and
GNU grep on one 125,000,001-byte file containing 6,000,000 nonmatching lines.
Each tool used one search thread, default binary detection, a warm file cache,
and seven samples per mode. All three produced zero matching lines and passed
the benchmark's output and status parity checks. This isolates the one-file
scan path from multi-file worker scaling; process startup remains part of the
timing, and concurrent host work was present.

| Mode | `gg` medians (ms) | `rg` medians (ms) | GNU grep medians (ms) | `gg` vs `rg` | `gg` vs GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed | 34.474 / 32.971 / 31.517 | 29.246 / 28.667 / 26.932 | 27.863 / 26.953 / 24.222 | 15–18% slower | 22–30% slower |
| Regex | 41.234 / 39.221 / 39.422 | 36.676 / 34.915 / 33.532 | 26.161 / 26.589 / 23.665 | 12–18% slower | 48–67% slower |
| `-C 1` context | 36.143 / 34.859 / 34.233 | 32.546 / 31.873 / 30.393 | 53.670 / 53.278 / 52.378 | 9–13% slower | 33–35% faster |

On one large file, the remaining gap against ripgrep is modest across these
three no-match modes. GNU grep is faster for fixed and regex scans, while
grip/gg is faster for context. This does not explain the much larger GNU grep
lead observed on some dense multi-file cases; those need a separate matched-
output and worker-scaling diagnosis. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-singlefile-nomatch-120mb-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-singlefile-nomatch-120mb-20261222-run2.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-singlefile-nomatch-120mb-20261222-run3.md`

## Dense multi-file and count-only diagnostics

Two runs used 24 files × 25,000 rows (11.4 MB), with `needle` on every other
row. Each run used seven warm samples per tool and mode. Fixed and regex
outputs contained 300,000 matching rows; context output contained 600,023
rows. Output and status parity passed against both reference tools. Debug
output showed the automatic Goose worker count was one; explicitly requesting
four workers used four.

| Mode | `gg -j4` medians (ms) | `rg --threads 4` (ms) | GNU grep (ms) | `gg` vs `rg` | `gg` vs GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed | 15.720 / 15.478 | 12.709 / 12.742 | 3.376 / 3.441 | 21–24% slower | 4.5–4.7× slower |
| Regex | 17.876 / 17.841 | 15.845 / 16.047 | 3.424 / 3.518 | 11–13% slower | 5.1–5.2× slower |
| `-C 1` context | 26.905 / 27.834 | 25.674 / 24.760 | 3.588 / 3.433 | 5–12% slower | 7.5–8.1× slower |

The small-corpus comparison shows explicit parallelism improves full-output
fixed, regex, and context searches versus one worker by about 18%, 30%, and
45%. Count-only shows a different pattern:

| Count mode | `gg -j1` (ms) | `gg -j4` (ms) | `rg --threads 4` (ms) | GNU grep (ms) |
| --- | ---: | ---: | ---: | ---: |
| Fixed | 11.685 / 11.097 | 13.503 / 13.467 | 8.596 / 8.363 | 3.383 / 3.256 |
| Regex | 17.732 / 17.049 | 15.565 / 15.154 | 11.500 / 11.170 | 3.602 / 3.425 |

For fixed count, four workers were 16–21% slower than one worker. For regex
count, four workers were 11–12% faster. Fixed count remained 57–61% slower
than ripgrep and about 4× slower than GNU grep; regex count was about 36%
slower than ripgrep and 4.3× slower than GNU grep. Since the large count-only
gap persists without per-match output, printer cost alone does not explain it.

A separate one-file 119 MB dense run matched 3,000,000 rows and passed output
parity. `gg -j1` was faster than single-thread ripgrep in fixed, regex, and
context modes (128.316 / 202.639 / 417.024 ms versus 301.226 / 399.427 /
775.860 ms), but GNU grep medians were only 3.079 / 2.906 / 3.004 ms. Those
dense GNU grep fixed/regex values are about 8–9× lower than the recent one-file
no-match medians; dense context is about 17× lower, despite printing millions
of rows. Similar values appear in the existing dense reports, but this
inversion remains a workload-specific result that should be checked with
interleaved identical-fixture measurements before generalizing it. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-multifile-dense-12mb-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-multifile-dense-12mb-20261222-run2.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-multifile-dense-count-12mb-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-multifile-dense-count-12mb-20261222-run2.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-singlefile-dense-120mb-20261222.md`

## Explicit mmap screen on one-file 120 MB searches

Compared the existing read path with explicit `--mmap` on one 124,904,859-byte
file containing 6,000,000 rows, with one worker, warm cache, seven samples per
mode, and byte-for-byte output/status checks. Both grip/gg and ripgrep received
the same mmap setting. The no-match screen was one pair; sparse search was
repeated in three alternating pairs. The table uses the first explicit `-j1`
measurement from each report.

| Workload / mode | Read path (ms) | `--mmap` (ms) | Change |
| --- | ---: | ---: | ---: |
| No match, fixed | 32.778 | 34.249 | +4.5% |
| No match, regex | 39.807 | 42.265 | +6.2% |
| No match, `-C 1` | 34.155 | 35.499 | +3.9% |
| Sparse round 1, fixed | 30.436 | 35.528 | +16.7% |
| Sparse round 2, fixed | 33.943 | 32.823 | -3.3% |
| Sparse round 3, fixed | 31.891 | 32.791 | +2.8% |
| Sparse round 1, regex | 40.796 | 46.147 | +13.1% |
| Sparse round 2, regex | 40.159 | 44.300 | +10.3% |
| Sparse round 3, regex | 41.032 | 44.201 | +7.7% |
| Sparse round 1, `-C 1` | 46.899 | 55.193 | +17.7% |
| Sparse round 2, `-C 1` | 47.472 | 52.681 | +11.0% |
| Sparse round 3, `-C 1` | 47.927 | 49.972 | +4.3% |

The median of the three paired sparse changes was +2.8% for fixed, +10.3% for
regex, and +11.0% for context. Fixed movement was mixed, while regex and
context were slower in every pair. Keep mmap opt-in; these measurements do not
support changing the default read path. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-nomatch-120mb-read-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-nomatch-120mb-mmap-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-sparse-120mb-read-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-sparse-120mb-mmap-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-sparse-120mb-mmap-run2-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-sparse-120mb-read-run2-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-sparse-120mb-read-run3-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-sparse-120mb-mmap-run3-20261222.md`

## Raw-line printer append path (rejected)

A test-first candidate added an eligibility helper at the start of
`print_plain_search_line` to append complete, unmodified LF-terminated lines
directly. The expected-red internal test failed on the missing helper; the
candidate then passed the full internal suite, format check, and fixed/regex
chunk-boundary parity.

Three pinned rounds compared the candidate with `87a518f` on one 12 MB file
with 50% matches, one worker, seven warm samples per tool and mode, and
byte-for-byte output/status parity. Median-of-round medians:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed output | 15.845 | 17.373 | +9.6% |
| Regex output | 21.567 | 23.737 | +10.1% |
| `-C 1` context | 41.534 | 44.369 | +6.8% |
| Ignore walk control | 11.612 | 11.659 | +0.4% |

The candidate was slower in every paired round for all three search modes. It
was removed. Restored-source format, diff, and chunk-boundary checks passed.
Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-plain-raw-append-dense-12mb-20261222.md`.

## Inline raw-line printer branch (rejected)

A follow-up kept the raw-line eligibility conditions directly in
`print_plain_search_line`, avoiding the separate helper call. The terminated
and unterminated default-output characterization passed against both the
baseline and candidate; the candidate also passed the full internal suite,
format check, and chunk-boundary parity.

Three pinned rounds compared it with `d52b541` on one 12 MB file with 50%
matches, one worker, seven warm samples per tool and mode, and byte-for-byte
output/status parity. Median-of-round medians:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed output | 16.089 | 16.467 | +2.3% |
| Regex output | 22.258 | 22.500 | +1.1% |
| `-C 1` context | 42.457 | 42.737 | +0.7% |
| Ignore walk control | 11.421 | 11.455 | +0.3% |

Only the final paired round improved; the candidate medians were slower in all
three search modes, so the branch was removed. Keep the added printer
characterization test. Restored-source checks passed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-plain-raw-inline-dense-12mb-20261222.md`.

## Direct file chunk reads (rejected)

A test-first helper used `pread64` to fill the requested search chunk directly
instead of Goose's `read_file` path. Offset, short-EOF, append-to-existing-output,
and selector cases passed the internal suite; fixed and regex chunk-boundary
parity also passed. The initial version enabled direct reads for all ordinary
file search modes. Three pinned one-worker rounds on 24 files × 25,000 rows
(12 MB), with output and status parity, improved fixed search by 5.8% at the
median but regressed regex by 29.5% and context by 33.9%. The generic reader
change was removed.

A scoped follow-up used the helper only for the existing plain, raw, non-context
fixed-search path. Its first three-round screen changed fixed/regex/context by
-5.2%/-3.8%/-6.9%, while ignore walking changed -3.7%; the search modes and
controls moved together, and fixed search lost its final paired round. A repeat
on a quieter CPU set changed fixed/regex/context by +1.7%/+2.6%/+0.2%, with
ignore walking -0.6%. This does not establish a repeatable fixed-search gain.
The helper, its tests, and its selector were removed. The published source was
rebuilt and its chunk-boundary parity passed.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-direct-pread-sparse-12mb-equal1-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-direct-pread-fixed-only-sparse-12mb-equal1-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-direct-pread-fixed-only-sparse-12mb-equal1-run2-20261222.md`

## AVX2 NUL-only binary scan (rejected)

A test-first candidate added a dedicated AVX2 scan for the NUL-only default
binary check, with the existing Goose byte-set scan as the portable fallback.
The new unit test covered empty input, 16/32-byte vector edges, scalar tails,
and the 64 KiB boundary. Internal tests, the full CLI regression suite,
chunk-boundary parity, and format checks passed. Search outputs and normalized
count-only results matched the reference tools in every benchmark round.

The first unpinned default-vs-text screens suggested that skipping the binary
check could help regex scans, but the fixed and context controls were noisy.
The candidate was therefore tested with three pinned one-worker pairs on one
120 MiB no-match file, all pinned to CPUs 8–10. Each round used seven warm
samples and checked output parity. Median-of-round medians were:

| Mode | HEAD source (ms) | AVX2 candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed output | 30.094 | 29.978 | -0.4% |
| Regex output | 35.451 | 33.750 | -4.8% |
| `-C 1` context | 31.094 | 33.144 | +6.6% |
| Count-only fixed | 28.615 | 30.140 | +5.3% |
| Count-only regex | 35.456 | 34.930 | -1.5% |

Ignore walking changed +0.7%. The regex-output improvement was not supported
by the count-only regex control, while count-only fixed and context output
regressed. The AVX2 helper was removed; no repeatable benefit was established.
The published source was rebuilt and chunk-boundary parity passed.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-binary-detection-nomatch-120mb-default-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-binary-detection-nomatch-120mb-text-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-binary-detection-nomatch-120mb-text-run2-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-binary-detection-nomatch-120mb-default-run2-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-avx2-nul-nomatch-120mb-equal1-20261222.md`

## Parallel output streaming (rejected)

A test-first change let parallel workers flush accumulated plain-search output
once it reached a threshold instead of retaining each file's output until the
worker completed. The 64 KiB threshold improved dense 120 MiB fixed and regex
medians by 8.0% and 7.9%, but sparse fixed output regressed by 8.1%; sparse
regex improved 1.1% while context regressed 1.2%. A smaller dense 12 MiB screen
also improved fixed/regex/context by 7.7%/4.3%/2.7%, so the dense gains did not
generalize to sparse output.

Raising the threshold to 1 MiB did not remove the sparse regression. On a dense
48 MiB run, one helper implementation improved fixed and regex by 2.8% and
5.6%, with context 0.6% slower. On sparse 120 MiB, that implementation was
3.3% slower for fixed and 3.5% slower for regex. A later branch-refined helper
reduced the sparse regex movement to 0.6% slower and left context effectively
flat (-0.2%), but fixed remained 3.0% slower. The dense 48 MiB result is from
the earlier helper and is not attributed to the branch-refined version. The
repeated fixed-output regression rejects streaming as a general optimization.

The candidate's internal tests and large-output parallel parity check passed.
After removing the production change, `make format-check`,
`make test-internals`, `make build-main`, and
`GRIPGREP_PARALLEL_TEST_BINARY=/home/kyz/go/src/gripgrep/build/gg make -s test-parallel-search`
passed. The parallel fixture still emits more than 1 MiB per worker and checks
byte-for-byte parity.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-parallel-output-streaming-dense-12mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-parallel-output-streaming-dense-120mb-equal4-20261222.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-parallel-output-streaming-sparse-120mb-equal4-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-parallel-output-streaming-dense-48mb-equal4-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-parallel-output-streaming-sparse-120mb-1m-threshold-equal4-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-parallel-output-streaming-sparse-120mb-1m-branch-optimized-equal4-20261223.md`

## Skip no-op parallel output flush checks (rejected)

A test-first candidate made parallel workers skip the output-flush threshold
check after each append; workers flush their completed file output once. The
multi-megabyte parallel parity fixture was corrected in `c208479` to emit
1,260,000 bytes per worker. Candidate and baseline passed byte-for-byte output
checks against ripgrep and GNU grep.

Three pinned paired rounds compared baseline `c208479` with the candidate on
24 files × 25,000 rows (11.4 MB), with `needle` every other row and four search
workers. Each result is the median of seven warm-cache samples; the benchmark
ran on CPUs 16–23. Positive changes are slower:

| Mode | Round 1 | Round 2 | Round 3 | Median of round medians |
| --- | ---: | ---: | ---: | ---: |
| Fixed | +11.0% | +2.2% | +7.6% | +5.8% |
| Regex | -0.5% | +1.7% | +0.0% | +1.7% |
| `-C 1` context | +10.4% | +2.3% | -1.0% | +2.4% |

The candidate regressed fixed search in all three rounds and did not improve
regex or context; ignore-walk control changed -0.3%. Removed the source change.
After restoration, format, build, and multi-megabyte parallel output checks
passed. Full report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-worker-output-flush-guard-dense-12mb-equal4-20261223.md`.

## Current scanner and thread baseline (2026-12-23)

Measured the published `595388f` binary against ripgrep 16.0.0 and GNU grep
3.11. Each report uses seven warm-cache samples, validates output and exit
status parity, and compares `gg` at one and four workers plus its default. The
12 MB corpus has 24 files × 25,000 rows; the 120 MB corpus has 24 files ×
250,000 rows. Sparse runs match `needle` every 101 rows and `target-42` every
251 rows. Dense runs match every other row.

Full-output medians in milliseconds:

| Corpus | Mode | gg `-j1` | gg `-j4` | gg default | rg `-j4` | GNU grep |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 12 MB no-match | Fixed | 8.425 | 12.497 | 9.386 | 6.428 | 5.358 |
| 12 MB no-match | Regex | 8.834 | 13.366 | 9.997 | 7.245 | 5.275 |
| 12 MB no-match | `-C 1` | 7.353 | 12.066 | — | 6.518 | 7.440 |
| 12 MB sparse | Fixed | 7.923 | 12.080 | 8.939 | 6.491 | 3.360 |
| 12 MB sparse | Regex | 8.794 | 13.318 | 9.847 | 7.057 | 3.422 |
| 12 MB sparse | `-C 1` | 9.489 | 12.973 | — | 7.281 | 3.412 |
| 12 MB dense | Fixed | 19.327 | 15.350 | 19.965 | 12.712 | 3.146 |
| 12 MB dense | Regex | 25.569 | 17.153 | 25.990 | 15.492 | 2.965 |
| 12 MB dense | `-C 1` | 48.137 | 27.035 | — | 23.999 | 3.289 |
| 120 MB no-match | Fixed | 32.876 | 20.722 | 20.789 | 13.811 | 24.859 |
| 120 MB no-match | Regex | 39.997 | 22.517 | 24.773 | 15.254 | 24.744 |
| 120 MB no-match | `-C 1` | 34.358 | 21.424 | — | 15.373 | 52.627 |
| 120 MB sparse | Fixed | 33.312 | 21.022 | 21.502 | 13.905 | 3.438 |
| 120 MB sparse | Regex | 42.036 | 24.077 | 24.209 | 17.057 | 3.464 |
| 120 MB sparse | `-C 1` | 51.395 | 24.644 | — | 19.548 | 3.685 |

Count-only medians in milliseconds:

| Corpus | Mode | gg `-j1` | gg `-j4` | gg default | rg `-j4` | GNU grep |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 12 MB no-match | Fixed | 8.235 | 12.411 | 8.776 | 6.479 | 5.037 |
| 12 MB no-match | Regex | 8.851 | 13.033 | 9.380 | 6.687 | 4.767 |
| 12 MB sparse | Fixed | 7.706 | 12.281 | 8.525 | 6.502 | 3.371 |
| 12 MB sparse | Regex | 8.260 | 13.132 | 9.769 | 7.014 | 3.152 |
| 12 MB dense | Fixed | 9.798 | 12.905 | 10.334 | 8.008 | 3.197 |
| 12 MB dense | Regex | 16.924 | 15.424 | 19.062 | 11.161 | 2.963 |
| 120 MB no-match | Fixed | 35.372 | 21.201 | 22.357 | 13.710 | 24.468 |
| 120 MB no-match | Regex | 38.589 | 22.321 | 24.581 | 15.251 | 24.875 |
| 120 MB sparse | Fixed | 31.593 | 20.833 | 21.072 | 13.096 | 3.549 |
| 120 MB sparse | Regex | 40.180 | 23.024 | 23.547 | 15.640 | 3.216 |

The current default correctly stays at one worker for the 12 MB no-match and
sparse cases: four workers slow fixed/regex output by 48–52% and context by
37–64% there. At 12 MB dense, four workers improve fixed, regex, and context
output by 20.6%, 32.9%, and 43.9%, but
slow dense fixed count by 32%. On 120 MB, four workers improve all measured
search modes, while `gg` remains 1.26–1.59x slower than ripgrep. GNU grep is
much faster on sparse and dense matching workloads but slower than `gg` on
120 MB no-match fixed and regex searches. A blanket lower auto-parallel
threshold would therefore regress no-match, sparse, and count-only workloads;
these results point to separate scan and output costs.

The exact-source no-match gprof profile identifies those scan paths: fixed
search samples were entirely in `gripgrep_scan_pair_and_nul_all_avx2`; regex
samples split between `gs_scan_pair` (61.1%) and `gs_scan_any` (38.9%); context
samples were 77.8% in the AVX2 pair/NUL scan and 22.2% in the AVX2 delimiter
counter. Instrumented timings are diagnostic only.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-595388f-nomatch-120mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-nomatch-count-12mb-595388f-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-sparse-count-12mb-595388f-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-dense-count-12mb-595388f-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-nomatch-count-120mb-595388f-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-sparse-count-120mb-595388f-20261223.md`

## Combined AVX2 pair-mask scan (rejected)

A test-first scanner experiment removed the first-byte mask extraction and
data-dependent branch. It always loaded the shifted vector, compared both
pattern bytes in SIMD registers, and extracted one combined pair mask. The
existing internal scanner suite passed on the candidate, covering vector and
scalar tails, nonadjacent byte pairs, NUL detection, and candidate overflow;
format validation and `git diff --check` also passed.

Three pinned paired rounds compared the candidate with `b3b2bf2` on the 12 MB
no-match corpus (24 files × 25,000 rows), using seven warm samples per run and
CPUs 24–31. Candidate and baseline output/status parity passed against all
tools. Median-of-round medians:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed | 11.112 | 11.292 | +1.6% |
| Regex control | 12.123 | 11.825 | -2.5% |
| Context control | 10.932 | 10.862 | -0.6% |
| Ignore walk control | 12.513 | 12.288 | -1.8% |

Fixed changed +1.6%, -2.6%, and +2.0% in the individual rounds, so the
candidate did not show an attributable improvement. The source change was
removed and the published scanner rebuilt; `make test-search-chunk-boundary`
passed afterward. Larger follow-ups were skipped. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-mask-combined-nomatch-12mb-20261223.md`.

## Output-density sample for automatic threading (2026-12-23)

The default byte-only selector kept 24-file dense workloads at one worker even
though explicit `-j4` was faster. A test-first candidate samples the printed
bytes from the first two similarly sized files for simple, context-free plain
search. It enables the existing workers when at least 20% of sampled input is
printed and the projected aggregate is at least 8 MiB. No-match and sparse
searches stay sequential; count, context, and feature-rich output paths do not
use the sample.

On 24 files × 25,000 rows (11.4 MB on disk, 50% matching), output parity passed
against the pinned baseline, ripgrep 16.0.0, and GNU grep 3.11. The candidate
selected four workers. Median-of-round automatic-default timings improved
11.7% for fixed output (17.638 → 15.570 ms) and 24.7% for regex output
(23.549 → 17.736 ms). Explicit `-j4` changed -1.9% fixed, +1.0% regex, and
-1.1% context; ignore walking changed -1.4%.

At the same 11.4 MB size, the no-match default stayed sequential and changed
-2.7% fixed and -1.3% regex. Sparse search also stayed sequential and changed
+0.1% fixed and -2.3% regex. A 7.3 MB dense control stayed below the 8 MiB
projection threshold and remained sequential. The sparse and no-match results
show no material regression from sampling; the 7.3 MB run was noisy and is
retained only as threshold evidence.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-auto-dense-parallel-sample-11mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-auto-dense-parallel-sample-nomatch-11mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-auto-dense-parallel-sample-sparse-11mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-auto-dense-parallel-sample-12mb-20261223.md` (7.3 MB threshold control)

## Plain-literal regex direct search (rejected)

A test-first candidate routed case-sensitive regex patterns containing only
literal bytes through Goose's generic byte `find`. It excluded patterns with
regex metacharacters, case folding, boundaries, line anchors, multiline mode,
or a non-default engine. Candidate-only eligibility and match-offset assertions,
`make test-internals`, and the full `make test` CLI differential suite passed.

The benchmark harness now accepts `BENCH_REGEX` so a plain literal regex can be
measured directly; its default expression remains `needle|target-[0-9]{2}`.
Three pinned rounds used 24 files × 250,000 rows (125,000,001 bytes), no matches,
seven warm samples per mode, and CPUs 24–31. Output and exit-status parity
passed against ripgrep and GNU grep. Median-of-round medians:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Plain regex `-j4` | 20.107 | 34.500 | +71.6% |
| Plain regex default | 20.471 | 34.843 | +70.2% |
| Fixed default control | 18.751 | 18.870 | +0.6% |
| Context `-j4` control | 18.910 | 19.376 | +2.5% |
| Ignore-walk control | 12.462 | 12.381 | -0.7% |

The repeated regex regression is attributable: the fixed and context controls
stayed close, while the literal byte search was substantially slower than the
regex engine's SIMD scanner. The source optimization was removed. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-plain-regex-nomatch-120mb-c86d5c2-20261223.md`.

## Plain-literal regex rare-pair search (rejected)

A second test-first candidate routed safe, case-sensitive, exact-literal regex
patterns through the existing SIMD rare-pair matcher, including chunk-level
candidate searches. It excluded regex metacharacters, case folding, boundaries,
anchors, multiline mode, and non-default engines. `make -s test-internals` and
`make -s test-parallel-search` passed on the candidate, including literal match
offsets and a two-worker CLI parity case.

Three pinned paired rounds compared the candidate with `cfe2b7b` on 12 MB and
120 MB no-match corpora, each with 24 files and seven warm samples per mode.
CPUs 24–25 and 27–31 were pinned. Output and exit status matched ripgrep and
GNU grep in every round. Median-of-round medians:

| Mode | Size | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: | ---: |
| Regex `-j4` | 12 MB | 13.031 | 13.495 | +3.6% |
| Regex default | 12 MB | 9.017 | 8.899 | -1.3% |
| Regex `-j4` | 120 MB | 19.131 | 20.441 | +6.8% |
| Regex default | 120 MB | 19.791 | 20.778 | +5.0% |
| Fixed default control | 120 MB | 17.273 | 18.633 | +7.9% |
| Context `-j4` control | 120 MB | 17.579 | 18.793 | +6.9% |
| Ignore-walk control | n/a | 12.728 | 12.884 | +1.2% |

The 12 MB `-j4` regex change was slower in all three rounds (+3.6%, +3.6%,
and +9.4%); default regex varied from -11.6% to +10.0%. At 120 MB, regex,
fixed, and context controls all shifted slower in rounds two and three, so the
overall drift prevents attributing the full regression to this candidate. The
candidate showed no repeatable benefit and was removed. The separate two-worker
exact-literal regex test remains in `scripts/test-parallel-search.sh`.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-plain-literal-regex-pair-nomatch-12mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-plain-literal-regex-pair-nomatch-120mb-20261223.md`

## Plain-search path-prefix fast path (rejected)

A test-first candidate combined ordinary path rendering and its match/context
separator into one append path, while retaining the general renderer for
implicit paths, escaping, custom separators or terminators, NUL output, color,
and hyperlinks. The internal reference test covered both match and context
prefixes and each fallback. `make -s test-internals` and `make -s format-check`
passed, and the benchmark verified byte-identical output against the baseline,
ripgrep, and GNU grep.

Three pinned rounds compared `25fdbd6` with the working tree on 24 files ×
25,000 rows (600,000 rows, 11.4 MB), matching every second row (300,000 matches).
Each mode used seven warm samples per round on CPUs 2, 19, 25, and 28. Values
below are medians of the three round medians; positive changes are slower.

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed `-j4` | 16.478 | 16.865 | +2.3% |
| Regex `-j4` | 18.314 | 19.843 | +8.3% |
| Context `-j4` | 29.386 | 30.667 | +4.4% |
| Fixed default | 17.236 | 18.005 | +4.5% |
| Regex default | 20.857 | 22.051 | +5.7% |
| Ignore walk | 11.902 | 11.761 | -1.2% |

The candidate did not show a repeatable win. The primary search medians and
default-thread controls were slower, with round-to-round variation; the small
ignore-walk improvement is unrelated to path printing. The source fast path and
its candidate-only test were removed.

Detailed samples and parity results:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-path-prefix-fastpath-dense-600krows-20261223.md`

## Cached plain-search path-prefix eligibility (rejected)

A test-first follow-up cached the ordinary path-prefix eligibility once after
CLI options were finalized and copied the flag to parallel workers. The test
checked match and context prefixes plus every formatting fallback. The expected
red internal test failed on the missing field/helper; after implementation,
`make -s test-internals` and `make -s format-check` passed. Both benchmark
corpora passed byte-for-byte output and status parity against the baseline,
ripgrep, and GNU grep.

Three pinned rounds compared `cf37f10` with the candidate on the same 24-file,
600,000-row corpus shape, using seven warm samples per round on CPUs 0, 8, 25,
and 28. Dense mode matched 300,000 rows; sparse mode matched 5,940 fixed and
8,307 regex rows. Values below are medians of round medians; positive changes
are slower.

| Mode | Dense baseline (ms) | Dense candidate (ms) | Dense change | Sparse baseline (ms) | Sparse candidate (ms) | Sparse change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Fixed `-j4` | 18.069 | 16.736 | -7.4% | 11.244 | 12.233 | +8.8% |
| Regex `-j4` | 20.623 | 20.019 | -2.9% | 12.420 | 13.099 | +5.5% |
| Context `-j4` | 34.712 | 31.332 | -9.7% | 11.947 | 13.165 | +10.2% |
| Fixed default | 19.510 | 18.652 | -4.4% | 7.916 | 7.959 | +0.5% |
| Regex default | 23.275 | 21.095 | -9.4% | 8.796 | 8.854 | +0.7% |
| Ignore walk | 13.259 | 13.005 | -1.9% | 12.094 | 12.166 | +0.6% |

The dense gains did not hold on sparse input: all explicit `-j4` modes became
5.5–10.2% slower, while default fixed and regex were effectively flat. The
candidate is therefore rejected and its source and candidate-only test were
removed. The earlier path-prefix experiment and this cache both show that this
printer micro-optimization is not a reliable throughput win across match
densities.

Detailed samples and parity results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-path-prefix-cache-dense-600krows-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-path-prefix-cache-sparse-600krows-20261223.md`

## Two-vector AVX2 fused pair/NUL scan unroll (kept for fixed search)

A test-first candidate unrolled the fused fixed pair/NUL AVX2 scanner to
consume two vectors per loop iteration. The internal characterization expanded
pair and NUL positions around 32-, 64-, and 128-byte boundaries; it passed on
both the published scanner and the candidate. Candidate `make -s test-internals`
and `make -s format-check` passed. Fixed, regex, and context output and status
matched the baseline, ripgrep, and GNU grep in every comparison. Source call
sites show that the unrolled `*_all` helper runs only for non-context fixed-
string searches; regex, context, and ignore-walk changes below are controls.

Four pinned comparisons used 24 files × 250,000 rows (119 MB), seven warm
samples per round, three alternating rounds, and CPUs 0, 8, 25, and 28.
Values are median-of-round medians; negative changes are faster.

| Workload | Fixed `-j4` | Regex `-j4` control | Context `-j4` control | Fixed default | Regex default control | Ignore-walk control |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| No-match, first screen | -6.4% | +7.5% | -0.0% | -1.6% | +5.1% | +1.1% |
| No-match, confirmation | -6.6% | -8.2% | -14.0% | -2.0% | +1.4% | -2.9% |
| Sparse | -12.3% | -1.7% | -5.4% | -6.1% | -4.3% | +0.7% |
| Dense, 50% matches | -4.3% | +24.0% | -2.3% | +9.1% | -2.2% | +1.3% |
| Dense follow-up, CPUs 8,25,28,29 | -0.9% | -0.2% | -1.6% | -0.8% | +2.3% | -0.2% |

Do not attribute the regex or context movement to this candidate: their paths
do not call the unrolled helper. Explicit fixed `-j4` improved in every paired
round, with median gains of 6.4% and 6.6% in the two no-match screens, 12.3% on
sparse input, and 4.3% on dense input. Default fixed improved 1.6% and 2.0% in
the no-match screens and 6.1% on sparse input, but its dense median regressed
9.1% in the first dense screen; the three round changes were +14.9%, +9.1%,
and -8.9%. The same dense workload was repeated on CPUs 8, 25, 28, and 29.
Default fixed then improved 0.8% and was faster in all three rounds (-1.5%,
-1.8%, and -0.8%); explicit `-j4` improved 0.9%. The earlier default loss did
not reproduce, so the unroll is kept for the fixed-string path. This comparison
does not establish why the CPU-set follow-up differed. The expanded boundary
characterization remains and passes on both baseline and candidate.

Detailed samples and parity results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-scan-unroll-2x-nomatch-120mb-equal4-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-scan-unroll-2x-nomatch-120mb-equal4-run2-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-scan-unroll-2x-sparse-120mb-equal4-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-scan-unroll-2x-dense-120mb-equal4-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-scan-unroll-2x-dense-default-check-120mb-20261223.md`

## Stop fixed pair enumeration after candidate overflow

The fixed pair/NUL scanner previously kept enumerating pair bits after its
32,768-entry candidate buffer filled. A test-first characterization covers
overflow on alternating pairs in 128-byte and 4 KiB inputs, with NUL bytes
after overflow including at byte 4,095. The candidate now stops pair work at
the first excess candidate and scans the remaining bytes for NUL, preserving
the existing binary-detection and overflow results. `make -s test-internals`
and `make -s test-search-chunk-boundary` passed, as did format and diff checks.

The high-collision corpus used `needle` with no true matches and emitted
`dldldl` on every row; its repeated `dl` pair fills the candidate buffer.
Three alternating rounds of seven warm samples on CPUs 8, 25, 28, and 29
compared `211edab` with the candidate on 24 files × 250,000 rows (113 MB).
Fixed `-j1` improved 5.5% (134.689 to 127.302 ms), faster in all three rounds
(-7.9%, -4.0%, -5.5%). Automatic fixed improved 2.4%; regex, context, and
ignore-walk controls changed +1.6%, +0.9%, and +1.4%. A smaller 12 MB screen
was mixed: automatic fixed improved 6.3%, while explicit `-j4` was 2.0%
slower. Both comparisons passed byte-for-byte output and status parity across
grip/gg, ripgrep, and GNU grep.

A dense 12 MB comparison without false-prefix collisions also passed parity.
Fixed medians did not regress, but the third round and regex/context controls
moved sharply, so no dense performance gain is attributed. This change is
kept for the repeatable single-worker high-collision result, not as a general
throughput claim. grip/gg remains 3.2× slower than ripgrep and 5.7× slower
than GNU grep on the 113 MB adversarial fixed-search workload.

Detailed samples and parity results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-dldldl-12mb-equal4-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-dldldl-108mb-equal1-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-dense-12mb-equal4-20261223.md`

## Lower fixed-pair capacity trial (rejected)

A follow-up lowered the fixed-pair candidate capacity from 32,768 to 16,384
and added a 64 KiB alternating-pair overflow test. On the same 113 MB
high-collision corpus, three pinned rounds of seven warm samples compared
`63ade37` with the candidate on CPUs 8, 25, 28, and 29. Fixed, regex, and
context outputs matched byte-for-byte against the baseline, ripgrep, and GNU
grep; all tools returned the expected exit status 1 for zero matches. Fixed
`-j1` changed only -0.6% by median of round medians (126.660 to 125.945 ms).
The default fixed path regressed 4.3% (43.292 to 45.160 ms); regex and context
changes are controls, as is the 4.8% ignore-walk improvement. The candidate
therefore does not deliver a meaningful high-collision gain and slows the
default fixed mode. The 16,384 setting was removed. The retained scanner test
now exercises overflow and late-NUL detection at the production capacity of
32,768. No dense follow-up was needed after the high-collision result.

On the measured candidate, single-worker fixed throughput was 873.2 MiB/s,
versus 2,646.1 MiB/s for ripgrep and 5,292.9 MiB/s for GNU grep. Full samples
and the output/status-checked report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-cap16384-108mb-equal1-20261223.md`

## Current high-collision fixed search

On published source `ee17ff5`, the 24-file / 113 MB corpus placed the
`dldldl` false prefix on 5,999,999 rows and one true `needle` on the final
row. Fixed, regex, and `-C 1` output and exit status matched ripgrep and GNU
grep; the match after repeated candidate overflow was preserved. Single-worker
fixed search measured 130.033–139.596 ms (772–829 MiB/s), versus 41.901 ms
(2,571.9 MiB/s) for ripgrep and 24.891 ms (4,329.5 MiB/s) for GNU grep.
Automatic four-worker fixed search measured 45.749 ms (2,355.6 MiB/s). No
correctness gap appeared in these tested modes; this remains a focused
high-collision workload, not a general throughput comparison.

Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-finalrow-20261223.md`.

A fresh repeat on the same published source `ee17ff5` used the same 24-file,
113 MB corpus. Fixed and regex output each contained one line and context
output contained two; output matched ripgrep and GNU grep byte-for-byte after
sorting, and every tested command returned status 0. In fixed mode, grip/gg
`-j1` measured 140.435 and 144.648 ms across the two harness slots (both slots
are `-j1` because the requested worker count was one), with default four-worker
throughput at 2,021.5 MiB/s. Ripgrep `--threads 1` measured 42.001 ms
(2,565.8 MiB/s); GNU grep measured 27.593 ms (3,905.6 MiB/s). The repeat
confirms the high-collision fixed-search gap: default grip/gg took 1.27x the
ripgrep median and 1.93x the GNU grep median. Full fixed, regex, context,
status, and raw-sample results are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-finalrow-rerun-20261223.md`.
This is one fresh warm-cache sample set on one host, not evidence of a source
regression; ranges vary between tools and overlap at the margins.

After the raw `-P` literal experiment, the current working tree was measured
again on the same 24-file, 113 MB final-row corpus; the fixed scanner source
was unchanged by that experiment. Fixed, regex, and context output matched
byte-for-byte after sorting, and all tools returned status 0 (one fixed and
regex line, two context lines). Fixed medians were 43.409 ms for `gg -j1`,
25.221 ms for `gg -j4`, 28.158 ms for automatic `gg`, 43.743 ms for `rg
--threads 1`, and 25.911 ms for GNU grep. The explicit four-worker result was
within the GNU grep timing range and nearly tied it; the single-worker result
nearly tied ripgrep and took 1.67x GNU grep's median. Regex medians were 27.500
ms for `gg -j4`, 34.680 ms for ripgrep, and 26.901 ms for GNU grep. Context
medians were 49.641 ms for `gg -j4`, 44.993 ms for ripgrep, and 52.900 ms for
GNU grep. This run found no correctness gap on the tested high-collision
inputs; it remains a single-host warm-cache measurement.

Full ranges, throughput, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-finalrow-post-pcre2-20261223.md`.

A current-source rerun on published commit `6da5376` used the same 24-file,
113,000,001-byte final-row corpus, with mmap disabled. Fixed and regex output
each contained one line, context contained two, and all three tools returned
status 0 with byte-identical sorted output. At `-j4`, fixed search measured
4,985.4 MiB/s for grip/gg, 2,564.8 MiB/s for ripgrep, and 4,514.6 MiB/s for
GNU grep. Regex measured 4,378.4 / 3,284.4 / 4,584.2 MiB/s respectively;
context measured 2,318.3 / 2,380.0 / 2,033.2 MiB/s. Thus grip/gg led both
references on fixed search and ripgrep on regex, while GNU grep led regex and
ripgrep was slightly faster on context. No correctness gap appeared in these
tested modes. This is a fresh single-host warm-cache sample set, not an
attribution of timing changes to the mmap fix. Full medians, ranges, default
thread results, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-post-mmap-fix-20261223.md`.

## Alternate fixed pair after candidate overflow (rejected)

A test-first experiment selected a different byte pair from the fixed literal
only after the primary pair candidate buffer overflowed. The selector and
search helper tests passed, and the 113 MB final-row workload above matched
the reference output and status. In that candidate build, single-worker fixed
search improved from 126.200 ms to 35.291 ms (-72.0%); the candidate measured
3,053.6 MiB/s versus 2,981.5 MiB/s for ripgrep and 5,074.0 MiB/s for GNU grep.
Its default fixed median improved 50.1%.

The boolean-dispatch candidate's 12 MB sparse fixed screen was effectively
flat (-1.7% at `-j4`, -0.5% default). Dense output parity passed, but fixed
`-j4` medians regressed 3.0% and 4.5% in two screens; after moving dispatch to
the existing hint field, the dense screen still regressed 1.5% at `-j4` and
1.9% by default. The optimization was removed because the small dense loss
repeated. The candidate's hint-based version did not receive another sparse
run after the dense gate failed.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-alternate-pair-highcollision-113mb-final-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-alternate-pair-sparse-12mb-verify2-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-alternate-pair-dense-12mb-verify2-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-alternate-pair-dense-12mb-verify3-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pair-overflow-alternate-pair-dense-12mb-verify4-20261223.md`

## Overflow-only alternate pair with a short density probe

A later test-first version runs only after the existing 32,768-candidate
buffer overflows and the fused scan finds no NUL. It chooses a distinct pair
from the fixed literal, probes the first 4 KiB with a 16-offset buffer, and
keeps the original hint path if that probe overflows. Otherwise it scans the
full chunk for the alternate pair and normalizes offsets for the existing
full-literal verification. If the second scan also overflows, the original
hint path remains in effect. The common non-overflow path is unchanged.

Internal tests cover fallback-pair selection, the no-distinct-pair case, and
offset normalization. A CLI fixture forces 40,000 `dldldl` false-prefix rows
before one final `needle`; `make -s test-internals`,
`make -s test-search-chunk-boundary`, `make -s format-check`, and
`git diff --check` passed. The three-round high-collision comparison checked
fixed, regex, and context output and status against the baseline, ripgrep, and
GNU grep on 24 files × 250,000 rows (113 MB); the final-row match was retained.

Against baseline `7a16039`, pinned three-round single-thread fixed medians
improved from 130.576 to 39.965 ms (-69.4%); default fixed improved from
51.674 to 26.898 ms (-47.9%). In the final candidate run, fixed `gg -j1`
measured 2,507.4 MiB/s, ripgrep `--threads 1` 2,286.6 MiB/s, and GNU grep
4,086.5 MiB/s. Default four-worker `gg` measured 3,939.5 MiB/s, near GNU
grep's result for this high-collision input.

The initial 64 KiB / 256-candidate probe showed a 5.2% slower default fixed
dense median, while regex also moved 5.5% slower; its sparse default fixed
result was 5.9% slower with larger control shifts. Reducing the probe to 4 KiB
and 16 candidates limited dense probe work. The final dense fixed `-j4`
median improved 6.0%, and default fixed was 1.4% slower with regex and context
controls moving as well.

The 12 MB dense comparison passed output/status parity. Regex and context
controls moved as well, so the small default fixed difference is not an
attributable dense regression. The sparse 12 MB comparison passed parity with
5,940 fixed matches, below candidate capacity, so the overflow path was not
entered; its result remains applicable after the later probe-size reduction
because that path is unreachable on this input.

Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-alt-pair-highcollision-113mb-probe4k-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-alt-pair-dense-12mb-probe4k-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-alt-pair-sparse-12mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-alt-pair-highcollision-113mb-20261223.md` (initial 64 KiB probe)
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-alt-pair-dense-12mb-20261223.md` (initial 64 KiB probe)

A 2 KiB density probe was compared with the committed 4 KiB probe on the same
113 MB final-row high-collision corpus. Three pinned rounds of seven samples
preserved fixed, regex, and context output and exit-status parity across the
baseline, candidate, ripgrep, and GNU grep. Explicit `-j4` fixed search moved
3.0% faster, while default fixed was 1.4% slower, regex was 0.2% slower at
`-j4` and 3.4% slower by default, and context was 1.7% slower. The mixed
round-to-round changes do not show a repeatable general win, so the 2 KiB
candidate was rejected and the 4 KiB probe retained. Full measurements:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-overflow-alt-pair-highcollision-113mb-probe2k-vs4k-20261223-run1.md`.

## Current 120 MB no-match throughput

On source `0424f7d`, the same 24-file, 125,000,001-byte no-match corpus was
searched with fixed, regex, and `-C 1` modes. `gg -j1`, `gg -j4`, automatic
`gg`, ripgrep, and GNU grep produced identical empty output and the expected
no-match exit status 1 in all three modes. No correctness gap appeared.

At `-j4`, throughput was 4,740.6 MiB/s for grip/gg, 7,768.2 MiB/s for
ripgrep, and 4,198.2 MiB/s for GNU grep on fixed search; regex measured
4,286.6 / 7,314.0 / 4,259.3 MiB/s; context measured 4,529.2 / 7,400.3 /
2,002.7 MiB/s. Grip/gg therefore took 1.64x ripgrep's fixed median, 1.71x its
regex median, and 1.63x its context median. It was faster than GNU grep on
fixed and context, and effectively tied on regex. This is a single-host,
warm-cache no-match workload, not a general throughput claim. Full ranges and
samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-throughput-nomatch-120mb-0424f7d-20261223-run1.md`.

The benchmark target took 285.16 seconds because it built default, PCRE2, and
unversioned Goose binaries before measuring. Its private scratch was removed
on exit. Subsequent iterations should build `build/gg` once with the existing
`build-main` target and pass it through `BENCH_BINARY` to avoid repeating the
unneeded helper builds.

## Mmap fixed-pair scan for high-collision input (2026-12-23)

A test-first candidate enables the existing fixed-pair candidate scan for
plain fixed searches with `--mmap`. Context searches retain the prior path.
An internal dispatch assertion and a CLI false-prefix-overflow case cover the
new route; existing late-NUL boundary cases remain in the same CLI suite. The
measured high-collision corpus contains no NUL bytes.

The high-collision comparison used 24 files × 250,000 lines (113,000,001
bytes), with 5,999,999 `dldldl` false-prefix rows and one final `needle`
match. `--mmap` was enabled for grip/gg and ripgrep. Three pinned rounds used
seven warm-cache samples per tool and mode. Outputs matched byte-for-byte and
all commands returned status 0: one fixed line, one regex line, and two
context lines. At four workers, throughput was:

| Mode | grip/gg | ripgrep | GNU grep |
| --- | ---: | ---: | ---: |
| Fixed | 4572.8 MiB/s | 6709.4 MiB/s | 4666.0 MiB/s |
| Regex | 4659.6 MiB/s | 6642.3 MiB/s | 4926.9 MiB/s |
| Context (`-C 1`) | 2299.1 MiB/s | 6636.5 MiB/s | 2213.1 MiB/s |

Against the pinned Goose baseline `16613c2`, paired medians improved 53.3%
for fixed search, 6.8% for regex, and 2.5% for context. Against ripgrep,
candidate throughput was 31.8% lower for fixed, 29.8% lower for regex, and
65.4% lower for context. It was 2.0% and 5.4% below GNU grep for fixed and
regex, and 3.9% above GNU grep for context. The remaining high-collision
gap is therefore largest for context and remains material for fixed and
regex versus ripgrep; this focused workload does not imply general parity.

Dense and no-match mmap controls found no correctness gaps or repeatable
regressions. The 119,000,001-byte dense input matched byte-for-byte with
status 0 (3,000,000 fixed and regex lines; 6,000,023 context lines); paired
candidate changes versus `16613c2` were -0.3% fixed, -0.3% regex, and +1.4%
context, with context varying from -5.5% to +4.2% across rounds. The
125,000,001-byte no-match input produced identical empty output and status 1
for all tools; paired changes were -1.6% fixed, -0.2% regex, and -2.4%
context. Treat these small control movements as noise, not attributable gains.

Internal tests, mmap chunk-boundary parity, format checks, and full 64-bit
tests passed. The full 32-bit suite also passed after correcting an existing
parallel-search assertion that hardcoded two workers even though the 32-bit
runtime selects one worker. Detailed measurements and raw samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-candidate-highcollision-113mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-candidate-dense-119mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-candidate-nomatch-125mb-20261223.md`

A separate NUL-bearing mmap context fixture found a pre-existing correctness
gap in the published `2a0a142`: grip/gg returns status 0 but emits the
NUL-containing line and a later match, while ripgrep returns status 0 after
the pre-NUL match and binary notice. The fixture uses 40,000 false-prefix
rows, a match before the NUL, and a match after it. A trial that enabled full
chunk binary detection for mmap made the existing late-NUL context check drop
its pre-context line, so that change was reverted and no context throughput
claim is made. The next dependency for mmap context optimization is to match
ripgrep's context-before-binary-notice behavior, then rerun byte/status parity
before benchmarking it.

## Four-vector AVX2 fixed-pair/NUL scan (rejected)

A test-first experiment widened the fixed-pair/NUL scanner from two AVX2
vectors per iteration to four. The characterization now checks every candidate
and NUL offset across 1,024 bytes, including pair distances through 511. The
expanded internal suite and CLI chunk-boundary parity passed on the candidate.

Three pinned rounds compared the candidate with `de3eaac` on the same
24-file, 113,000,001-byte high-collision mmap corpus. Fixed, regex, and context
output matched byte-for-byte against the baseline, ripgrep, and GNU grep; all
statuses were 0 with one fixed line, one regex line, and two context lines.
The baseline/candidate median-of-round-medians were 23.103/23.637 ms for fixed
`-j4` (+2.3% slower), and 22.807/24.851 ms for default fixed (+9.0% slower).
Default regex, a control unaffected by this fixed-search helper, also moved
8.4% slower. The four-vector candidate was removed; the two-vector scanner is
retained. Full samples and parity results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-unroll4-highcollision-113mb-20261223.md`

## High-collision worker-count screen (2026-12-23)

The current source `3c34cef` was screened on the same 24-file, 6,000,000-line,
113,000,001-byte mmap corpus described above, with 5,999,999 `dldldl`
false-prefix rows and one final `needle`. Each worker-count run used one warm-up
and seven warm-cache samples. Before timing, the benchmark target compared
sorted output and checked exit statuses across grip/gg, ripgrep, and GNU grep.
Every run matched byte-for-byte and returned status 0 in fixed, regex, and
context modes (one fixed line, one regex line, and two context lines).

Measured grip/gg throughput by requested worker count:

| Workers | Fixed (MiB/s) | Regex (MiB/s) | Context (`-C 1`, MiB/s) |
| ---: | ---: | ---: | ---: |
| 4 | 4769.8 | 4503.5 | 2440.0 |
| 8 | 4272.3 | 4055.3 | 3174.1 |
| 16 | 3007.2 | 2761.7 | 2684.0 |
| 24 | 2233.7 | 2132.9 | 2104.4 |

In the four-worker run, ripgrep / GNU grep measured 7054.4 / 4505.9 MiB/s
for fixed search, 7648.7 / 4583.4 MiB/s for regex, and 7347.3 / 2078.1 MiB/s
for context. Thus `gg -j4` was 32.4% below ripgrep for fixed, 41.1% below for
regex, and 66.8% below for context; it was 5.9% above GNU grep for fixed,
1.7% below for regex, and 17.4% above for context. In the eight-worker run,
context reached 3174.1 MiB/s versus ripgrep's 7330.4 and GNU grep's 2116.8
MiB/s. This is the fastest context result in the sampled worker counts, but
these were separate unpinned screens. Treat the apparent context gain over
four workers as a candidate for a matched-round check, not as grounds to
change the default. Eight, sixteen, and twenty-four workers all reduced fixed
and regex throughput versus the four-worker screen.

The plain-text high-collision input showed no correctness gap. The separate
NUL-bearing mmap context mismatch documented above remains unresolved. Full
samples, ranges, and per-run reference throughput:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-threads4-highcollision-113mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-threads8-highcollision-113mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-threads16-highcollision-113mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-threads24-highcollision-113mb-20261223.md`

## Matched high-collision context worker comparison

The separate unpinned worker screens suggested that context might benefit from
eight workers. A three-round follow-up pinned both variants to CPUs 8–15 and
used seven warm-cache samples per round on the same 113,000,001-byte mmap
corpus. The baseline and candidate used identical search source: baseline
`3c34cef` and the candidate binary from `d09873e` have the same `src` tree.
Only the context worker request changed, from four to eight. Fixed, regex, and
context output matched byte-for-byte and every tool returned status 0 in every
round (one fixed line, one regex line, and two context lines).

| Round | Context `-j4` (ms) | Context `-j8` (ms) | Change |
| ---: | ---: | ---: | ---: |
| 1 | 50.820 | 52.717 | +3.7% |
| 2 | 51.026 | 50.382 | -1.3% |
| 3 | 47.924 | 49.894 | +4.1% |
| Median of rounds | 50.820 | 50.382 | -0.9% |

The median-of-rounds corresponds to 2120.5 MiB/s at four workers and 2139.0
MiB/s at eight (+0.9%). Eight workers were faster in only one of three rounds.
The fixed `-j4` control moved +3.1%, regex `-j4` -0.2%, default fixed +0.4%,
default regex -3.4%, and ignore walking +5.4%. The small context median shift
does not establish a repeatable gain, so the worker-count change was rejected
and the default remains unchanged.

This comparison exposed a benchmark-runner defect: `BENCH_CONTEXT_THREADS`
was checked against the observed count but the context command still used
`BENCH_THREADS`. `scripts/benchmark.sh` now applies the independent context
count, and `scripts/test_benchmark_density.sh` covers four search workers with
two context workers. The regression test first failed on the expected
four-versus-two mismatch; `make -s -f /home/kyz/.local/opt/agent-tools/Makefile
heavy TARGET=test-benchmark-density` then passed in 19.24s. The search engine
was not changed. Full paired samples and reference throughput:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-workers4-vs8-highcollision-113mb-20261223.md`

## High-collision equal-worker ripgrep screen

To separate the default worker-pool difference from search throughput, the
same current binary and 113,000,001-byte mmap high-collision input were
screened with grip/gg `-j4` and `rg --threads 4`; GNU grep used its default.
The benchmark used one warm-up and seven warm-cache samples. Sorted output
matched byte-for-byte, and all tools returned status 0 in every mode (one fixed
line, one regex line, and two context lines).

| Mode | grip/gg `-j4` (MiB/s) | ripgrep `--threads 4` (MiB/s) | GNU grep (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed | 4640.9 | 5863.1 | 4464.9 |
| Regex | 4632.7 | 6225.9 | 4589.3 |
| Context (`-C 1`) | 2374.8 | 6084.6 | 2085.7 |

Even at equal four-worker settings, grip/gg measured 20.8% below ripgrep for
fixed search, 25.6% below for regex, and 61.0% below for context. It measured
3.9%, 1.0%, and 13.9% above GNU grep in those modes. This single unpinned
screen still leaves the largest measured gap in context; it does not by itself
identify which context implementation stage causes that gap. Full ranges and
samples: `/home/kyz/.local/state/codex/benchmarks/gripgrep-highcollision-rg4-equal4-113mb-20261223.md`.

## mmap context fused-candidate scan (rejected)

The large context gap prompted a test-first trial that enabled the existing
AVX2 pair/NUL candidate scan for fixed mmap-context searches. The new internal
dispatch assertion failed at the expected baseline check. After the change,
`make -s format-check`, `make -s -f /home/kyz/.local/opt/agent-tools/Makefile
heavy TARGET=test-internals`, and the chunk-boundary suite passed. The latter
includes mmap late-NUL context comparisons.

Three pinned, alternating rounds compared the candidate against `7cfe456` on
the same 113,000,001-byte high-collision mmap corpus, CPUs 8–15, with fixed,
regex, and `-C 1` context controls. All output and exit statuses matched across
baseline, candidate, ripgrep, and GNU grep. Candidate context was slower in all
three rounds: +0.2%, +1.4%, and +1.1%; the median-of-round medians changed from
51.169 to 51.862 ms (+1.4%). Fixed and regex controls also moved faster by
4.9% and 9.5% at their median-of-round medians, so those movements do not
support an attributable gain. The candidate was removed and the existing mmap
context dispatch retained.

The pinned comparison took 168.55s. Its private scratch directory
`/tmp/gripgrep-bench-compare.2NMcDl` was absent after the target's cleanup trap;
no benchmark process remained. Full samples and ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-context-fused-candidate-highcollision-113mb-20261223.md`

## mmap context all-candidate scan (rejected)

A test-first follow-up collected up to 65,536 fixed-pair offsets per chunk for
context searches and resumed with `fixed_find` after the buffer overflowed.
The helper test first failed because the cursor helper was not implemented;
after implementation, `make -s format-check`, the internal suite, and the
chunk-boundary suite passed. The internal target took 90.13s and the
chunk-boundary target took 93.20s. The known two-match late-NUL mmap-context
mismatch remains unresolved and was not changed by this trial.

Three pinned alternating rounds compared `f8af2ef` with the candidate on the
same 113,000,001-byte, 24-file high-collision mmap corpus, CPUs 8–15. Every
round verified byte-identical fixed, regex, and context output and status 0
across baseline gg, candidate gg, ripgrep, and GNU grep (1/1/2 lines). The
measured candidate-vs-baseline changes were:

| Mode | Round 1 | Round 2 | Round 3 | Median-of-rounds |
| --- | ---: | ---: | ---: | ---: |
| Fixed `-j4` | +9.6% | +1.4% | +2.4% | +2.4% |
| Regex `-j4` control | +2.4% | +8.3% | +1.3% | +6.6% |
| Context `-C 1`, `-j4` | -1.9% | +1.6% | +3.3% | +1.6% |

Positive values are slower. Context improved in only one round and its
median-of-rounds was slower, so the candidate was rejected. In the final
candidate screen, `gg -j4` measured 4,625.4/4,618.0/2,402.0 MiB/s for fixed,
regex, and context; ripgrep measured 7,100.1/7,572.5/6,944.3 MiB/s and GNU
grep 4,326.7/4,310.7/2,211.5 MiB/s. Ripgrep and GNU grep used their default
thread settings in this candidate screen; the earlier equal-four-worker screen
is the matched worker comparison. Treat these cross-tool throughputs as one
screen because the paired source rounds showed host movement. The plain-text
input had no correctness gap. The previously recorded NUL-context gap remains
separate and unresolved.

The pinned run took about 2:06. Its private scratch directory
`/tmp/gripgrep-bench-compare.Lpx3oo` was removed by the target's cleanup trap.
Full samples and ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-context-all-candidates-highcollision-113mb-20261223.md`

## Binary-checked fixed-context fused scan

The equal-worker mmap screen above does not enter this path. This follow-up
used the same 113,000,001-byte, 24-file, high-collision corpus with mmap
disabled, pinned to CPUs 8–15, and requested four search workers for both
grip/gg and ripgrep. The scan fuses exact fixed-literal candidate discovery,
preceding LF counting, and whole-chunk NUL detection for sparse fixed-string
context search. It keeps the first exact match while continuing the NUL check.

The first chunk-boundary run exposed an implementation bug: later AVX2 vectors
overwrote the first exact candidate, dropping earlier context groups. The
scanner now latches the first match. The existing context-gap CLI regression
and a new multi-vector internal regression cover this case. `make -s
format-check`, `make -s -f /home/kyz/.local/opt/agent-tools/Makefile heavy
TARGET=test-internals` (94.98s), `make -s test-search-chunk-boundary`, and
`make -s test` passed.

Three alternating, pinned rounds compared the current source with `1cdb03a`.
Every round verified byte-identical output and status 0 against baseline gg,
candidate gg, ripgrep, and GNU grep (one fixed line, one regex line, and two
context lines). Context improved in every round; the median of round medians
fell from 55.970 ms to 42.648 ms (-23.8%). The fixed and regex controls were
noisy and do not establish attributable changes:

| Mode | Baseline median-of-round medians (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed `-j4` | 28.106 | 27.227 | -3.1% |
| Regex `-j4` | 30.079 | 28.021 | -6.8% |
| Context `-C 1`, `-j4` | 55.970 | 42.648 | -23.8% |
| Fixed default | 29.646 | 28.008 | -5.5% |
| Regex default | 30.185 | 29.143 | -3.5% |

In the final cross-tool screen, candidate grip/gg throughput was 3387.4/2969.0/
2211.5 MiB/s for fixed/regex/context. Ripgrep measured 4432.4/5022.4/4169.9
MiB/s; GNU grep measured 3411.3/3488.6/1843.3 MiB/s. Thus grip/gg remained
23.6%/40.9%/47.0% slower than ripgrep. Against GNU grep, it was 0.7% slower
for fixed search, 14.9% slower for regex, and 20.0% faster for context.
These cross-tool values are one screen; use the paired rounds above for the
source-change comparison. The plain-text workload had no output or status gap.
This path does not change mmap context search; the previously documented
late-NUL mmap context gap remains open.

The pinned comparison took 289.04s. Its private scratch directory
`/tmp/gripgrep-bench-compare.NnEqrm` was absent after the benchmark cleanup
trap. The reusable `build/gg` binary remains (2,703,200 bytes). Full samples,
ranges, and per-round results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-context-fused-highcollision-113mb-nonmmap-20261223.md`

## Published-source high-collision cross-tool rerun

After publishing `0eac73e`, a fresh single-host screen compared that committed
binary with ripgrep 16.0.0 and GNU grep 3.11 on the same generated, plain-text
113,000,001-byte corpus. It contained 24 files with 250,000 rows each; 5,999,999
rows were near-prefix false positives (`dldldl`), and the exact fixed needle
occurred once. The mmap option was disabled. grip/gg and ripgrep both used four
workers; GNU grep used its default. The run was unpinned and completed in 9.71s.

Before timing, normalized output matched byte-for-byte and every tool returned
status 0: one fixed line, one regex line, and two context lines. Median
throughput was:

| Mode | grip/gg `-j4` (MiB/s) | ripgrep `--threads 4` (MiB/s) | GNU grep (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed | 4815.3 | 5964.8 | 4636.9 |
| Regex | 4463.1 | 6967.8 | 4720.0 |
| Context (`-C 1`) | 2999.7 | 5754.9 | 2080.6 |

On this screen, grip/gg was 19.3%/35.9%/47.9% slower than ripgrep for
fixed/regex/context, and 3.8% faster/5.4% slower/44.2% faster than GNU grep.
The plain-text no-mmap input showed no correctness gap. The separate late-NUL
mmap-context mismatch remains unresolved and is not exercised by this run.
This one unpinned screen is a current cross-tool measurement, not a broad
workload or repeatability claim. Full ranges and samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-0eac73e-20261223.md`

## Fixed-pair overflow preflight

The fixed scanner now probes up to the first 4 KiB when binary checking is
active. It selects the existing alternate byte pair when the primary pair
overflows its 16-candidate probe and the alternate pair remains sparse with no
NUL in the probe. Sparse context searches keep that selected pair for later
matches. The no-context path normalizes alternate-pair offsets before handing
them to the existing candidate processor.

The high-collision run used 24 files × 250,000 rows (113,000,001 bytes), with
5,999,999 `dldldl` false-prefix rows and one exact match at the end. Mmap was
disabled; Goose and ripgrep used four workers; runs were pinned to CPUs 8–15.
Three alternating source-comparison rounds used seven warm-cache samples per
tool and mode. Outputs matched byte-for-byte and all tools returned status 0
(one fixed line, one regex line, two context lines).

| Mode (`-j4`) | Baseline median (ms) | Candidate (ms) | Change | Candidate MiB/s | ripgrep MiB/s | GNU grep MiB/s |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Fixed | 26.734 | 24.801 | -7.2% | 4296.3 | 5443.8 | 3810.9 |
| Regex | 28.738 | 28.579 | -0.6% | 3768.7 | 5954.2 | 3721.3 |
| Context (`-C 1`) | 41.053 | 25.628 | -37.6% | 4219.7 | 5663.8 | 2003.3 |

On this single cross-tool screen, grip/gg was 21.1%/36.7%/25.5% slower than
ripgrep for fixed/regex/context, and 12.7%/1.3%/110.6% faster than GNU grep.
The paired context result improved in every round. The NUL-bearing mmap context
gap recorded earlier remains unresolved; this plain-text, no-mmap run does not
exercise it.

Controls used the same high-collision corpus with no exact match, then a
11,990,487-byte ordinary corpus with recurring matches and no synthetic
collisions. The no-match run had empty, byte-identical output and status 1 for
all tools in all modes. Its candidate-vs-baseline median changes were +0.5%
fixed, +12.4% regex, and -33.5% context. The regex timing varied between rounds
and does not isolate the fixed scanner change. The ordinary control had
byte-identical output, status 0, and 5,940 fixed, 8,307 regex, and 23,759
context lines; paired median changes were +2.4% fixed, -2.6% regex, and -1.6%
context. Default fixed changed +3.0% on this small input. No repeatable
ordinary-input regression appeared in these controls.

Focused internal tests, chunk-boundary parity, format-check, and the full
`make test` suite passed. Full sample ranges, per-round timings, throughput,
and command status checks:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-preflight-highcollision-113mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-preflight-highcollision-nomatch-113mb-20261223.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-pair-preflight-ordinary-12mb-20261223.md`

## Published-source high-collision rerun (`fd3fec4`)

A fresh screen measured the published `fd3fec4` source against ripgrep 16.0.0
and GNU grep 3.11 on the same generated, plain-text 113,000,001-byte corpus:
24 files × 250,000 rows, with 5,999,999 `dldldl` false-prefix rows and one
exact `needle` on the final row. Mmap was disabled. grip/gg and ripgrep used
four workers; GNU grep used its default. One warmup preceded seven timed runs.

Before timing, output matched byte-for-byte and all three tools returned status
0: one fixed line, one regex line, and two context lines. Median throughput:

| Mode | grip/gg `-j4` (MiB/s) | ripgrep `--threads 4` (MiB/s) | GNU grep (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed | 4609.6 | 5089.0 | 3529.1 |
| Regex | 3713.8 | 5587.5 | 3628.9 |
| Context (`-C 1`) | 3969.1 | 5009.5 | 1944.1 |

In this screen, grip/gg was 9.4%/33.5%/20.8% slower than ripgrep for
fixed/regex/context and 30.6%/2.3%/104.2% faster than GNU grep. A separate
Goose benchmark was compiling multiple C files during setup and overlapped the
sample window. Treat this unpinned result as provisional; the sample ranges
show the run-to-run spread. This plain-text, no-mmap input exposed no output or
status gap. The existing late-NUL mmap-context mismatch remains unresolved and
was not exercised here. Full samples and ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-fd3fec4-20261223.md`

## Current-source CPU profile (`667e8bb`, 2026-12-24)

A GCC gprof diagnostic profile used the published `667e8bb` source and a warm
120,000,000-byte no-match corpus (24 files × 250,000 rows). Each mode ran 20
times with one search thread and explicit file paths. Instrumentation changes
elapsed time, so these percentages identify sampled hot paths and are not
throughput measurements.

| Mode | Sampled hot path |
| --- | --- |
| Fixed | 83.3% in the AVX2 pair/NUL scan; 16.7% in stream reads |
| Regex | 53.3% in `gs_scan_pair`; 46.7% in `gs_scan_any` |
| Context | 94.4% in the AVX2 fixed/line-count scan |

The profile target took 97.73s wall time; rebuilding the stale instrumented
binary accounted for 93s. Its private `/tmp` corpus was removed by the target.
The current `build/gg-gprof` and `build/gprof-src` are ignored, reusable profile
artifacts and will be rebuilt when their source becomes newer. Full profile:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-fd3fec4-nomatch-120mb-20261224.md`

## Idle-host high-collision rerun (`df952e2`, 2026-12-24)

Repeated the 113,000,001-byte high-collision screen after the earlier
`fd3fec4` run overlapped an unrelated Goose compile. The existing `build/gg`
was reused; `df952e2` changes only benchmark documentation relative to the
binary's `fd3fec4` code. No competing process was active at launch. The same
24-file corpus contained 250,000 rows per file, 5,999,999 `dldldl`
false-prefix rows, and one final `needle`. Mmap was disabled. grip/gg and
ripgrep used four workers; GNU grep used its default. One warmup preceded
seven measured runs per tool and mode.

Sorted output matched byte-for-byte across all three tools before timing, and
all exit statuses were 0: one fixed line, one regex line, and two context
lines. Median throughput:

| Mode | grip/gg `-j4` (MiB/s) | ripgrep `--threads 4` (MiB/s) | GNU grep (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed | 4722.7 | 5657.3 | 3812.9 |
| Regex | 4204.7 | 6040.6 | 4129.3 |
| Context (`-C 1`) | 4492.7 | 5197.2 | 1886.0 |

grip/gg had lower throughput than ripgrep in all three modes; it exceeded GNU
grep in fixed and context modes and was close to parity in regex mode. This
plain-text, no-mmap corpus exposed no output or exit-status gap. The separate
late-NUL mmap-context mismatch remains unresolved and was not exercised. The
benchmark target took 9.51s. Full samples and ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-113mb-df952e2-20261224.md`

## mmap late-NUL after-context parity fix (2026-12-24)

A test-first CLI regression placed a NUL-bearing line in the after-context
between `needle-before` and `needle-after`, after 40,000 `dldldl` false-pair
rows. Against published `7d1d847`, ripgrep stopped at the NUL and emitted its
binary notice; grip/gg printed the NUL line and the later match. Both commands
returned status 0, so output comparison exposed the gap. The mmap context path
now checks each unmatched after-context line for a binary byte before printing
it. The regression passes byte-for-byte and with matching status.

The focused chunk-boundary target passed in 98.72s, `format-check` and
`git diff --check` passed, and the full 64-bit and 32-bit suites passed in
303.05s and 353.80s. A three-round mmap high-collision comparison then checked
the current source against the published `7d1d847` baseline, ripgrep, and GNU
grep on identical 113,000,001-byte inputs. Each mode produced matching output
and status across tools (100 fixed lines, 100 regex lines, and 395 context
lines). Context median-of-round medians was 52.555 ms at baseline and 52.504 ms
with the fix (-0.1%). Fixed and regex timings were noisy and are not evidence of
a performance change. The fix adds no measurable context regression on this
screen. Full samples and method:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-nul-context-mmap-compare-7d1d847-working-tree-20261224.md`

## Post-fix dense and no-match controls (2026-12-24)

Compared published `868926f` with its immediate pre-fix source `7d1d847` on
the same 113,000,001-byte mmap corpus (24 files × 250,000 rows), pinned to
CPUs 0–7. Each source used three alternating rounds of seven warm-cache samples
per tool and mode. The dense corpus matched every other row and included a
`dldldl` false-prefix on every row; both fixed and regex searches returned
3,000,000 lines, context returned 6,000,023 lines, and all statuses were 0.
The no-match corpus disabled both true-match tokens while retaining the false
prefix on every row; all outputs were empty and all statuses were 1. The
runner verified byte-identical output and matching status across grip/gg,
ripgrep, and GNU grep for both workloads.

For dense `-j4`, the median of the three round medians changed from 98.980 to
103.711 ms for fixed search (+4.8%), 103.142 to 101.333 ms for regex (-1.8%),
and 349.112 to 356.977 ms for context (+2.3%). Context's per-round changes
were +4.3%, -10.3%, and +29.0%; the ignore-walk control moved +2.0%. The
spread does not isolate a repeatable effect from the after-context NUL check.

For no-match `-j4`, fixed changed 39.233→34.198 ms (-12.8%), regex
47.069→35.175 ms (-25.3%), and context 68.818→65.396 ms (-5.0%); ignore
walking changed -8.9%. This workload does not execute the after-context check,
and the large round variation means these results are not evidence of a gain.
Keep the correctness fix; these controls show no repeatable attributable
throughput regression. The dense comparison took 576.53s and the no-match
comparison 221.13s. Full method, samples, ranges, and per-round results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-dense-compare-7d1d847-868926f-20261224.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-mmap-nomatch-compare-7d1d847-868926f-20261224.md`

## Current dense CPU profile (`fae2567`, 2026-12-24)

The current-source diagnostic used 24 warm-cache files, 6,000,000 rows and
114,000,000 bytes, with `needle` on every second row. It collected 20
single-thread instrumented runs per fixed, regex and context mode; the
instrumented build took 150s. The runs took 9.376s, 10.194s and 22.943s,
respectively, but those durations are not comparable with uninstrumented
throughput measurements.

The flat profile attributes 47.49% of sampled context time to
`print_context_line`, followed by `process_alive` at 20.24% and `gs_memcpy` at
7.61%. Fixed and regex profiles also attribute substantial time to context
printing. However, the profiles report tens of millions of calls to helpers
whose source call sites do not support those counts, including
`process_alive` and the regex canonical-path helper. Treat these samples as
diagnostic only: they do not establish a trustworthy hot-path ranking or a
performance improvement. Choose future changes from source inspection and
un-instrumented paired benchmarks with correctness checks.

Full gprof output:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-dense-868926f-20261224.md`

## Near-prefix collision screen (`5ba99ad`, 2026-12-24)

Compared fixed `needle`, regex `needle|target-[0-9]{2}`, and fixed `-C 1`
search on 24 files × 250,000 rows (124,999,999 bytes). The corpus placed the
nonmatching `nexxxxxx` near-prefix on 5,999,999 rows and one true `needle`
match at the end. This exercises frequent regex-prefix candidates separately
from the `dldldl` fixed-pair collision screen above. The runner checked sorted
output bytes and exit status across grip/gg, ripgrep and GNU grep: fixed and
regex each emitted one line; context emitted two; every status was 0.

Median throughput for grip/gg `-j4`, ripgrep with four threads and GNU grep:

| Mode | grip/gg (MiB/s) | ripgrep (MiB/s) | GNU grep (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed | 3221.4 | 4843.6 | 934.6 |
| Regex | 2742.9 | 4712.1 | 748.6 |
| Context (`-C 1`) | 2954.0 | 4510.0 | 790.5 |

The grip/gg medians were 1.50×/1.72×/1.53× the ripgrep times for
fixed/regex/context. The run was unpinned and the sample ranges overlap, so
these medians identify a follow-up workload but do not establish a repeatable
regression or select a code change. Compare again with CPU affinity and
interleaved paired rounds before attributing the gap. Full samples and method:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-near-prefix-highcollision-113mb-5ba99ad-20261224.md`

The benchmark target took 333.07s because it built the main binary and both
PCRE2 variants even though this screen only measured the default engine. The
exact scratch `/tmp/gripgrep-bench.PYvZXi` was removed by the target. Reuse a
current main binary for future default-engine screens to avoid those unused
builds.

The default `benchmark` target now depends on `build-main` and passes that
binary to the runner; an explicit `BENCH_BINARY` still selects a caller's
binary. Re-running this same 125 MB workload after the change reused the
current `build/gg`, built no PCRE2 variants, and again verified all three
outputs and statuses. The scheduled target took 11.72s. This recheck confirms
the benchmark workflow and is not an interleaved performance comparison; full
samples are in:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-main-only-build-near-prefix-125mb-21ea0a8-20261224.md`

## Pinned near-prefix throughput and same-source control (2026-12-24)

Repeated the 124,999,999-byte near-prefix workload pinned to CPUs 0–7, with
three alternating rounds of seven warm-cache samples. The corpus has 24 files
of 250,000 rows, `nexxxxxx` on 5,999,999 rows, and one final `needle`. Fixed,
regex, and context outputs and exit statuses matched byte-for-byte across
grip/gg, ripgrep, and GNU grep (1, 1, and 2 output lines; status 0).

Median throughput in MiB/s (`gg -j4` / `rg --threads 4` / GNU grep) was
5068.0 / 7434.6 / 1240.5 for fixed search, 4569.4 / 7001.5 / 1019.1 for
regex, and 4874.8 / 7235.3 / 934.2 for context. grip/gg took 1.47×, 1.53×,
and 1.48× ripgrep's median time. This confirms the near-prefix workload is a
useful throughput target under pinned CPUs; it does not identify a code fix.

As a noise control, the paired source comparison used `fae2567` and `120c6e7`;
their `src/` trees are identical. Across the three round medians, current
versus baseline changed +7.6% fixed, -2.0% regex, and +2.6% context. These
differences with identical source show the comparison's run-to-run variation,
not a source regression. The run took about six minutes. Full samples and
method:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pinned-near-prefix-125mb-same-source-20261224.md`

## Exploratory eight-worker near-prefix screen (2026-12-24)

An ordinary benchmark-target run measured the same 124,999,999-byte,
24-file near-prefix corpus with grip/gg `-j8`, its default `-j4`, ripgrep
`--threads 8`, and GNU grep. Output and status matched across tools (one fixed
line, one regex line, two context lines; every status 0). This run was not
CPU-pinned: the job scheduler serializes benchmarks but does not apply its
`BENCH_CPUS` input to the ordinary `benchmark` target. Treat these numbers as
an exploratory screen, not a pinned comparison.

The unpinned median times (ms) for `gg -j8` / ripgrep with eight threads were
26.751 / 14.479 fixed, 29.817 / 15.494 regex, and 27.802 / 15.036 context.
In the same run, grip/gg's default four-worker medians were 23.056 ms fixed
and 26.249 ms regex, faster than the eight-worker medians by 16.0% and 13.6%.
This screen gives no reason to raise the default worker count; a pinned
comparison would be needed before treating the small-workload scaling as
stable.

The target took 11.32s and reused the current `build/gg`. The report filename
below contains `pinned` in error; the run itself was unpinned:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pinned-near-prefix-125mb-threads8-33086d9-20261224.md`

## Regex unmatched-prefix chunk skip (2026-12-24)

When the default-regex chunk scan finds a match far into a chunk, grip/gg can
count complete unmatched records in the prefix in bulk and resume at the
matching record. When there is no candidate in a chunk, it bulk-counts complete
records and retains only the trailing partial record. This change is limited to
the existing simple default-regex path.

The characterization test uses 250,000 unmatched rows followed by one regex
match and checks line number and byte offset against ripgrep, then checks
line-buffered output against grip/gg's normal output. `make -s test-internals`,
`make -s test-search-chunk-boundary`, and `make -s format-check` passed; the
paired benchmark also checked sorted output and exit status against the
baseline, ripgrep, and GNU grep.

On the 125 MB near-prefix corpus pinned to CPUs 0–7, three paired rounds of
seven warm-cache samples measured the candidate against `6107be1`. Fixed,
regex, and context output and status matched across all tools. By the median of
round medians, explicit `-j4` changed fixed by -1.4%, regex by -5.2%, and
context by -2.8%. Default regex changed +1.7%, so this is a narrow sparse-regex
result and not evidence of an overall throughput improvement.

A pinned 11.4 MB control with a match on every other row also passed output and
status parity. Across three paired rounds, explicit `-j4` changed fixed by
-6.2%, regex by -1.2%, and context by -0.7%. Default fixed changed -4.9% and
default regex changed +3.1%. The ranges and control movement are wide enough
that the dense test does not establish a repeatable change. Keep the candidate
for the measured sparse-regex workload; make no default-thread or general
performance claim from these screens.

Full reports and samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-sparse-prefix-skip-125mb-6107be1-20261224.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-sparse-prefix-skip-dense-12mb-6107be1-20261224.md`

The dense paired run waited 352.54s for the exclusive benchmark slot and ran
for 157.79s. Its exact scratch directory `/tmp/gripgrep-bench-compare.M2B4Kl`
was removed by the benchmark target. Both full reports are retained under
`/home/kyz/.local/state/codex/benchmarks/` as requested evidence.

## Goose SIMD byte-count trial (2026-12-24)

A test-first trial replaced the `gripgrep_count_byte_avx2` call for inputs at
least 128 bytes with a plain counting loop in a Goose `simd fn`. Exhaustive
byte-value, offset, trailing-slice, and dense-byte checks passed in
`make -s test-internals` (97.00s). In all three rounds, both baseline and
candidate fixed, regex, and context runs passed byte-for-byte output and exit
status checks against ripgrep and GNU grep.

The pinned source comparison used baseline `4fd1f72`, CPUs 0–7, and three
alternating rounds of seven warm-cache samples. The generated corpus had 24
files × 25,000 rows (600,000 rows, 11,990,487 bytes), with 84,528 false
`nexxxxxx` prefixes. The report filename includes `125mb` by mistake; this
particular run used the benchmark target's 25,000-row default and measured
about 11.4 MiB, not 125 MB.

Median-of-round-median times in ms (baseline → candidate) changed by +5.5%
fixed `-j4` (14.155 → 14.928), +3.2% regex `-j4` (15.748 → 16.249), and +23.4%
context `-j4` (14.535 → 17.930). Default fixed changed +7.9%; default regex
changed -3.4%, with its three rounds split between two slower results and one
faster result. The 5,000-file ignore-walk control changed +4.2%. On this
workload the candidate's `-j4` median was also 1.85×/2.05×/2.22× ripgrep's and
4.16×/4.41×/4.74× GNU grep's for fixed/regex/context. The repeated context
regression and lack of a consistent overall gain reject this implementation
for this workload. The AVX2 helper remains in use; no C helper was removed.

The comparison took 210.03s after waiting 94.12s for the exclusive benchmark
slot. Its exact scratch `/tmp/gripgrep-bench-compare.LscwjB` was removed by
the target. Full samples and raw round comparisons:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-byte-count-simd-125mb-4fd1f72-20261224.md`

## Clang C backend comparison (rejected, 2026-12-24)

The Goose source was held constant at `a64f0c0`; only the C compiler passed
through Goose's `GOOSE_CC` wrapper changed. The baseline used the default
`/usr/bin/cc` backend and the candidate used Clang 18.1.3. The Clang-backed
`make test-internals` suite passed. No project source or default compiler
setting was changed.

The pinned comparison used CPUs 0–7 and three alternating paired rounds of
seven warm-cache samples on 24 files × 250,000 rows (124,999,999 bytes). The
corpus contained 5,999,999 false `nexxxxxx` prefixes and one final `needle`;
the `target-42` token was disabled. Fixed, regex, and line-numbered `-C 1`
outputs matched byte-for-byte and statuses matched for the default-compiler
build, Clang build, ripgrep, and GNU grep (1/1/2 output lines, status 0).
Mmap was disabled. This is one high-collision workload, not a broad compiler
suite.

| Round | Default fixed (ms) | Clang fixed (ms) | Change | Default regex (ms) | Clang regex (ms) | Change | Default context (ms) | Clang context (ms) | Change |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 22.662 | 24.341 | +7.4% | 24.671 | 25.589 | +3.7% | 23.255 | 24.737 | +6.4% |
| 2 | 22.167 | 21.588 | -2.6% | 24.473 | 25.242 | +3.1% | 21.820 | 22.707 | +4.1% |
| 3 | 22.015 | 22.012 | -0.0% | 25.138 | 25.165 | +0.1% | 23.828 | 23.908 | +0.3% |
| Median of rounds | 22.167 | 22.012 | -0.7% | 24.671 | 25.242 | +2.3% | 23.255 | 23.908 | +2.8% |

Clang was slower in every paired regex and context round. Fixed search was
mixed and effectively flat by the median. Default-thread fixed changed +2.5%
and default-thread regex -0.1%. The 5,000-file ignore-walk control changed
-9.4%, but its sample ranges overlap (13.126–15.835 ms default compiler;
11.257–15.190 ms Clang), so that isolated result does not establish a
repeatable traversal gain. The Clang backend is rejected as a general search
throughput fix; the project keeps its current compiler setting.

The Clang candidate's explicit `-j4` medians were 1.54×/1.69×/1.64× ripgrep's
and 0.22×/0.20×/0.19× GNU grep's for fixed/regex/context. The candidate
therefore remains slower than ripgrep on all three measured search modes.

The internal suite waited 355.73s for a shared job slot and ran for 178.68s;
the Clang build took 165.68s. The pinned comparison waited 13.61s and ran for
164.05s. Its benchmark scratch and the exact private candidate scratch were
reviewed and removed after the report was saved. Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-clang-backend-near-prefix-125mb-20261224.md`

## Sparse-context chunk-boundary fix and corrected ordinary sparse comparison (2026-12-24)

A test-first CLI reproduction on five files of 250,000 rows found that the
optimized sparse-context path could label records one line too high after a
chunk completed a carried partial record. The exact corpus contains 1,250,000
rows and 25,230,180 bytes, with `needle` every 101 rows and `target-42` every
251 rows. Fixed, regex, and context results were compared byte-for-byte, with
exit statuses checked, against ripgrep and GNU grep. The regression failed
before the fix and passed after the chunk-boundary prefix recount correction.
The focused chunk-boundary target, internal tests, full 64-bit suite, full
32-bit suite, and format check passed for source commit `3d6351f`.

The corrected current-source comparison emitted 12,376 fixed-match lines,
17,307 regex-match lines, and 49,502 context lines including group separators;
all output and status checks matched both reference tools. This was a single-
host warm-cache comparison with one warm-up and seven measured runs per tool
and mode, not a CPU-pinned or broad workload suite.

| Mode | grip/gg `-j4` (MiB/s) | ripgrep (MiB/s) | GNU grep (MiB/s) | `gg` time vs ripgrep | `gg` time vs GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed string | 1,687.3 | 2,835.1 | 7,823.8 | 1.68× | 4.64× |
| Regex | 1,520.9 | 2,712.2 | 7,463.4 | 1.78× | 4.91× |
| Context (`-C 1`) | 1,521.9 | 2,532.1 | 7,709.4 | 1.66× | 5.07× |

The comparison against pre-fix source `a64f0c0` stopped at context output
parity before timing, so these numbers do not claim a source-to-source speedup
or regression. The corrected result confirms that grip/gg remains slower than
both tools on this workload. Full samples and command details:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-sparse-context-corrected-25mb-20261224.md`

## Current ordinary-sparse CPU profile (2026-12-24)

GCC `gprof` instrumented source HEAD `74eef6c` (search source unchanged from
`3d6351f`) on 24 files × 250,000 rows (119,904,888 bytes), warm cache, with
`needle` every 101 lines and `target-42` every 251 lines. Each fixed, regex,
and context mode ran 20 times with one search thread and explicit file paths.
Instrumentation changes elapsed time, so these percentages identify sample
hotspots only; they are not throughput measurements.

| Mode | Largest gprof samples |
| --- | --- |
| Fixed | AVX2 pair scan 45.45%; output formatting 36.36% |
| Regex | `gs_scan_any` 33.33%; `goose_hyperlink_canonical_path` 29.63%; `gs_scan_pair` 22.22%; output formatting 11.11% |
| Context | output formatting 33.33%; AVX2 byte count 12.12%; AVX2 fixed-and-line count 12.12%; `gs_memcpy`, line marking, and `gs_scan_pair` 9.09% each |

The hyperlink-path sample is unexpected beside the corrected plain-output
parity check. A control profile with `RIPGREP_CONFIG_PATH=/dev/null` still
recorded 1,683,260 calls (20.83% of the regex samples), so the sample is not
explained by ripgrep configuration. Source inspection shows the canonical-path
helper behind hyperlink handling and ignore-parse warnings; it is not a
confirmed ordinary-search hotspot. Keep it out of optimization decisions until
the gprof attribution is explained. No optimization was selected from this
profile alone. Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-ordinary-sparse-120mb-3d6351f-20261224.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-ordinary-sparse-120mb-no-config-20261224.md`

## Current high-collision comparison (2026-12-24)

The corrected source `3d6351f` was measured on 24 files × 250,000 rows
(124,999,999 bytes). The generator emitted one final `needle`, disabled
`target-42`, and emitted the false-prefix `nexxxxxx` on every row except the
true match (5,999,999 false-prefix rows). Mmap was disabled. Each tool searched
the same corpus with fixed, regex, and line-numbered `-C 1` modes. One warm-up preceded
seven warm-cache samples per tool and mode; this run was not CPU-pinned.

Sorted output matched byte-for-byte and exit statuses matched across grip/gg,
ripgrep 16.0.0, and GNU grep 3.11: fixed and regex each emitted one line, and
context emitted two lines including its separator; every status was 0. No
correctness gap appeared in these tested modes.

| Mode | grip/gg `-j4` (MiB/s) | ripgrep `--threads 4` (MiB/s) | GNU grep (MiB/s) | grip/gg median time vs ripgrep | grip/gg median time vs GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed string | 5,625.0 | 8,728.6 | 1,197.9 | 1.55× slower | 4.70× faster |
| Regex | 5,121.9 | 7,894.5 | 993.4 | 1.54× slower | 5.16× faster |
| Context (`-C 1`) | 5,222.5 | 8,133.8 | 955.8 | 1.56× slower | 5.46× faster |

This confirms a remaining 1.54–1.56× median-time gap behind ripgrep on this
single-hit high-collision workload. It does not establish performance on
other match densities, file sizes, storage, or CPU placements. GNU grep used
its default threading. The full report includes all medians, ranges, raw
samples, tool versions, and exact corpus settings:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-120mb-3d6351f-20261224.md`

## High-collision CPU profile (2026-12-24)

GCC `gprof` profiled search source unchanged since `3d6351f` on the same
24-file, 6,000,000-row, 124,999,999-byte high-collision corpus above. It had a
single final `needle`, 5,999,999 false `nexxxxxx` prefixes, and no `target-42`.
Each fixed, regex, and line-numbered context mode ran 20 instrumented times
with one search thread. Instrumented elapsed time was 1,543 ms fixed, 919 ms
regex, and 858 ms context; these are profile-run costs, not throughput results.

| Mode | Sampled functions | Samples |
| --- | --- | ---: |
| Fixed | `gripgrep_scan_pair_and_nul_all_avx2` 100% | 5 |
| Regex | `gs_scan_pair` 60.87%; `gs_scan_any` 39.13% | 23 |
| Context | `gripgrep_scan_fixed_and_line_count_avx2` 100% | 19 |

The sample counts are coarse, especially for fixed search; use this as
directional evidence that the search scanners dominate this workload, not as
precise cycle attribution. The profile suggested sample-aware selection of a
rarer first byte for the fixed pair scan. Its test-first evaluation and
parity-gated workload comparisons follow.

Full gprof output and exact fixture settings:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-highcollision-125mb-7ca15ca-20261224.md`

## Sample-aware fixed-pair selection (2026-12-24)

The profile-led change samples alternative fixed-pattern byte pairs when the
primary pair saturates its probe. The selector regression first failed on a
mixed false-prefix probe because it chose the dense `n/e` pair; the CLI test
uses 40,000 `dldldlne` lines and a final `needle`, and compares output and exit
status with ripgrep. A second selector regression exposed extra work on
moderate collisions with the first 16-hit sample cap. At this checkpoint the
selector used a 768-hit sample cap; the separate full-chunk fallback kept its
existing 16-entry cap. The 2026-12-25 threshold follow-up below changes that
selector sample.

The internal suite passed with both selector regressions, and the focused
chunk-boundary CLI target passed. Both pinned comparisons below used the same
baseline source `1a3809f`, 24 files × 25,000 rows, warm cache, and three paired
rounds of seven measured samples. Every round verified sorted output and exit
status against baseline grip/gg, ripgrep, and GNU grep. The candidate remained
slower than the references on these 12 MB workloads; its high-collision fixed
search improved against its own baseline without the prior dense fixed-search
regression.

| Workload / mode | grip/gg `-j4` (MiB/s) | ripgrep (MiB/s) | GNU grep (MiB/s) | candidate vs baseline `-j4` median |
| --- | ---: | ---: | ---: | ---: |
| False-prefix fixed | 641.7 | 1,520.5 | 839.8 | 7.7% faster |
| False-prefix regex | 675.1 | 1,455.8 | 676.0 | 2.5% slower control |
| False-prefix context (`-C 1`) | 675.3 | 1,436.0 | 676.3 | 1.8% faster control |
| Dense fixed | 589.3 | 864.6 | 2,385.1 | 0.4% faster |
| Dense regex | 525.6 | 717.5 | 2,588.3 | 3.4% faster control |
| Dense context (`-C 1`) | 336.7 | 440.2 | 2,682.8 | 3.6% faster control |

The false-prefix fixture had one final `needle`, `dldldlne` on every
nonmatching record, and no target tokens. The dense fixture matched `needle`
every two records. Both produced byte-identical output and matching statuses;
the fixed and regex modes each emitted 1 line on the false-prefix corpus, and
its context mode emitted 2 lines. Dense fixed and regex each emitted 300,000
matches; dense context emitted 600,023 lines. The ordinary sparse control was
already measured in the sample-aware run: its fixed search was about 1.5%
faster by median-of-round
medians with mixed per-round movement. Its primary pair stays below the old
16-hit cap, so changing the selector-only cap does not change that path.
Regex and context movements in the tables are controls, not claimed effects of
the fixed-only selector.

Full paired samples and command details:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-sample-pair-highcollision-adjusted-12mb-1a3809f-20261224.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-sample-pair-dense-adjusted-12mb-1a3809f-20261224.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-sample-pair-sparse-repeat-12mb-1a3809f-20261224.md`

### Selector threshold and raw `-P` follow-up (2026-12-25)

The selector threshold changed from a 4 KiB / 768-candidate sample to a 1 KiB
/ 128-candidate sample. The internal regression uses the profiled
`row-000001 dldldlne` false-prefix input and fails with the old threshold. The
focused raw `-P needle` CLI parity case and internal dense, moderate-collision,
and ordinary-input selector guards pass. The benchmark runner now sets one
explicit worker count for both Goose builds; the runner regression verifies
that an inherited `RIPGREP_THREADS` value is overridden.

#### Raw `-P` against the pre-selector baseline

Both Goose binaries used one worker. Each scenario used 24 files × 25,000
rows and seven warm-cache samples. Output and exit status matched baseline
grip/gg, ripgrep, and GNU grep in all four scenarios.

| `-P needle` scenario | Baseline median ms (range) | Candidate median ms (range) | ripgrep ms | GNU grep ms | Candidate change |
| --- | ---: | ---: | ---: | ---: | ---: |
| No match | 9.984 (8.783–10.169) | 9.651 (8.847–10.562) | 25.699 | 30.590 | -3.3% |
| Sparse, every 101 rows | 10.233 (9.220–10.687) | 10.493 (9.591–13.045) | 26.392 | 4.203 | +2.5% |
| Dense, every 2 rows | 25.874 (24.184–27.111) | 24.741 (21.677–27.130) | 54.426 | 3.800 | -4.4% |
| False prefix, every row | 18.560 (16.858–20.918) | 8.775 (8.179–9.526) | 23.897 | 28.704 | -52.7% |

#### Direct comparison of the threshold change

The candidate with the 1 KiB / 128 threshold was compared with its published
`daecfeb` predecessor (4 KiB / 768), again with one worker for both builds.
Output and status matched the predecessor, ripgrep, and GNU grep. The first
three scenarios have overlapping seven-sample ranges; the false-prefix ranges
do not overlap.

| `-P needle` scenario | `daecfeb` median ms (range) | Candidate median ms (range) | Candidate change |
| --- | ---: | ---: | ---: |
| No match | 9.328 (8.582–10.507) | 9.753 (8.690–10.547) | +4.6% |
| Sparse, every 101 rows | 9.692 (9.254–9.890) | 10.013 (9.611–11.096) | +3.3% |
| Dense, every 2 rows | 23.929 (23.150–28.766) | 24.864 (22.535–30.690) | +3.9% |
| False prefix, every row | 20.252 (18.835–22.758) | 10.474 (9.096–11.585) | -48.3% |

#### Fixed, regex, context, and traversal controls

Against `1a3809f`, three paired rounds of seven samples on the same 12 MB
corpus preserved output and status for baseline grip/gg, the candidate,
ripgrep, and GNU grep. These `-j4` medians show the false-prefix and dense
controls; positive changes are slower.

| Workload | Fixed baseline → candidate (change) | Regex baseline → candidate (change) | Context baseline → candidate (change) |
| --- | ---: | ---: | ---: |
| False prefix, `dldldlne` every row and one final match | 16.104 → 13.164 ms (-18.3%) | 14.650 → 15.094 ms (+3.0%, mixed rounds) | 15.011 → 13.423 ms (-10.6%) |
| Dense, `needle` every two rows | 18.148 → 17.213 ms (-5.2%) | 19.624 → 19.274 ms (-1.8%) | 29.576 → 28.950 ms (-2.1%) |

The 5,000-file ignore-walk control changed +0.9% on the false-prefix run and
-0.6% on the dense run. File traversal code did not change; these are controls.
The small direct-predecessor `-P` movements for no-match, sparse, and dense
overlap their sample ranges, while the false-prefix improvement is large and
has non-overlapping ranges. No dense regression appeared in the broader
fixed/regex/context controls.

Full matched-worker reports and samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-sample-1kb128-matched-12mb-daecfeb-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-sample-1kb128-vs-daecfeb-matched-12mb-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-selector-threshold-highcollision-12mb-1a3809f-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-selector-threshold-dense-12mb-1a3809f-20261225.md`

Earlier `-P` diagnostic reports used different worker counts. Their parity
checks remain valid, but their rates are superseded by these matched-worker
runs:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-sample-1kb128-12mb-daecfeb-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-sample-1kb128-vs-daecfeb-12mb-20261225.md`

#### 125 MB false-prefix scale check

The published 1 KiB / 128 selector was compared with `daecfeb` on the same
24-file, 124,999,999-byte corpus used by the current CPU profile. Each file had
250,000 rows, `dldldlne` on every nonmatching row, and one final `needle`.
Across three paired rounds of seven warm samples, all fixed, regex, and
line-numbered context output and exit statuses matched both Goose builds,
ripgrep, and GNU grep. The threshold change reduced median `-j4` time by
52.5% for fixed search and 40.6% for context. Regex changed by -0.8%, with
mixed per-round results. Default fixed changed -50.7%; default regex changed
-2.1%. The 5,000-file ignore-walk control changed -4.5%.

At the current source, throughput was 5,335 MiB/s fixed, 4,814 MiB/s regex,
and 5,311 MiB/s for context. On this host, ripgrep measured 8,217, 8,524, and
8,066 MiB/s respectively, so grip/gg remained 1.54×, 1.77×, and 1.52× slower.
GNU grep measured 1,300, 1,020, and 1,000 MiB/s, respectively. The ignore-walk
candidate median was 13.499 ms versus 14.136 ms for `daecfeb` and 19.134 ms
for ripgrep. These are single-host results with concurrent CPU work present;
the fixed and context improvement directions were consistent in all three
paired rounds, while regex remains within a small mixed change.

Full samples and commands:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-selector-threshold-highcollision-125mb-daecfeb-20261225.md`

#### Skip shifted pair loads without a first-byte hit (rejected)

A test-first candidate guarded the shifted AVX2 load in the fused fixed/context
scanner when the current vector has no first-byte matches. `test-internals`,
the chunk-boundary CLI suite (including the line-numbered false-prefix context
case), and `format-check` passed. The 125 MB, three-round, seven-sample
comparison against `0dfc30c` preserved output and status across both Goose
builds, ripgrep, and GNU grep. Context `-j4` median-of-round medians changed
from 23.821 ms to 24.701 ms (+3.7%); the candidate lost in two rounds and won
in one. Other controls also moved, so this did not establish an attributable
gain. The code change was removed. The run waited 126.60s and ran 158.11s; its
scratch directory was removed. Full samples and commands:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-scan-first-byte-125mb-0dfc30c-20261225.md`

## Eight-worker high-collision and dense controls (no win; 2026-12-25)

After the sample-aware selector change, the current source was screened at
`-j8` on the 124,999,999-byte false-prefix corpus and the 11,400,000-byte
dense corpus. The default remained `-j4`; ripgrep was held at four threads.
Output and exit status matched across fixed, full-regex, and context modes.

| Workload | Mode | grip/gg `-j8` median | Automatic `-j4` median | `-j8` change |
| --- | --- | ---: | ---: | ---: |
| 125 MB false prefix | Fixed | 26.603 ms | 24.624 ms | +8.0% |
| 125 MB false prefix | Regex | 30.393 ms | 27.085 ms | +12.2% |
| 12 MB dense | Fixed | 21.201 ms | 20.957 ms | +1.2% |
| 12 MB dense | Regex | 23.778 ms | 22.794 ms | +4.3% |

The fixed and regex timing ranges overlap in both screens, so these medians do
not establish a significant worker-count difference. Context `-j8` measured
27.737 ms on the high-collision corpus and 34.635 ms on the dense corpus; the
respective four-thread references were not captured in the same run. A separate
CPU benchmark was active around these measurements, so the results are a
scouting check only. Keep the automatic four-worker cap; do not change the
thread policy based on these runs. Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-threads8-highcollision-125mb-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-threads8-dense-12mb-20261225.md`

## Current-source dense CPU profile (diagnostic; 2026-12-25)

GCC `gprof` profiled `f212418` on 24 files × 250,000 rows, 119,000,001
bytes, with `needle` on every other row. Fixed, full-regex, and line-numbered
`-C 1` modes each ran 20 times with one search thread. This is instrumentation
data, not an uninstrumented throughput comparison.

The flat profile attributed 48.92% of fixed-search samples and 44.59% of
context samples to `print_context_line`; the AVX2 fixed pair/NUL scan accounted
for 3.90% of fixed samples and the fused context scan 1.19% of context samples.
The regex profile attributed 20.33% to `print_context_line` and 12.64% combined
to `gs_scan_pair` / `gs_scan_any`. It also attributed 39.56% to
`goose_hyperlink_canonical_path_g.constprop.0`, with 60,019,100 calls. The run
redirected plain output to `/dev/null`, did not request color or hyperlinks,
and the profile source calls this helper only for hyperlink formatting. Treat
that regex attribution as suspect; it is not used to pick an optimization.
The dense fixed/context profiles suggest output handling is a separate target
from the high-collision scanner paths; no source change was selected from this
profile alone.

The profile took 33.39 seconds with the reusable instrumented build; the
profile script removed its exact temporary corpus and run files. Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-dense-125mb-f212418-20261225.md`

## Current-source high-collision CPU profile (diagnostic; 2026-12-25)

GCC `gprof` profiled published source `76dcee8` on 24 files × 250,000 rows
(107,000,002 bytes), with `needl` on every row and one final `needle`. Fixed,
full-regex, and line-numbered `-C 1` modes each ran 20 times with one search
thread and explicit file paths. This is instrumentation data, not an
uninstrumented throughput comparison.

The fixed profile had only five samples; all five landed in
`gripgrep_scan_pair_and_nul_all_avx2`. Treat it as directional evidence that
the pair/NUL scanner family still dominates this high-collision fixed path,
not precise attribution within that function. The context profile recorded
31 samples, all in `gripgrep_scan_fixed_and_line_count_avx2`. The regex profile
sampled `gs_scan_pair` at 23.27% and `gs_scan_any` at 5.03%; its largest
attribution (71.70%) was `goose_hyperlink_canonical_path_g.constprop.0`, even
though the run did not request hyperlinks. Treat that regex attribution as
suspect and do not use it to select an optimization.

The instrumented build took 115s. Each mode ran 20 times with measured costs
of 999ms fixed, 2,432ms regex, and 1,125ms context. The profile target waited
86.95s for a shared heavy slot and ran 126.09s; its temporary corpus and run
files were removed by the script. Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-highcollision-125mb-76dcee8-20261225.md`

## Adaptive regex candidate-density fallback (rejected; 2026-12-25)

A test-first candidate switched from chunk candidate scans to line-wise regex
matching after at least 16 candidate lines covered at least half of the lines
scanned so far. The internal threshold test first failed before the helper was
implemented; internal, chunk-boundary, and parallel-search suites passed with
the candidate. On the 11.4 MB dense corpus (24 × 25,000 rows, `needle` every
other row), fixed, regex, and context output and exit status matched the prior
Goose build, ripgrep, and GNU grep. Three pinned paired rounds used seven warm
samples per mode on CPUs 20–27.

The `-j4` median-of-round medians changed from 18.434 to 18.924 ms for fixed
search (+2.7%), 20.131 to 27.263 ms for regex (+35.4%), and 31.496 to 34.099
ms for context (+8.3%). Automatic-thread regex changed from 23.155 to 31.779
ms (+37.2%). Regex was slower in all three paired rounds, so the candidate
implementation and its threshold test were removed. The ignore-walk control
changed by -7.1%; traversal code was unchanged. This candidate affected the
default regex path; `-P` was not part of this comparison. No correctness gap
appeared in the tested modes.

Full samples and commands:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-density-fallback-dense-12mb-c0347c1-20261225.md`

## Two-vector fixed/context scan unroll (rejected; 2026-12-25)

A behavior-preserving candidate unrolled the AVX2 fixed-pair and newline-count
scanner from one 32-byte vector to two vectors per loop. The new internal case
starts scanning at byte 37 and checks a match at byte 190 across multiple
vectors. Internal tests passed on both the published implementation and the
candidate; the candidate also passed the chunk-boundary CLI comparison. The
three-round, seven-sample pinned high-collision comparison preserved output
and exit status against the baseline, ripgrep, and GNU grep (one fixed hit, one
regex hit, two context lines).

On the 125 MB false-prefix corpus, median-of-round medians changed -0.2% fixed,
-3.3% regex, and -3.1% context. Context improved in two of three paired rounds.
The first 12 MB dense run overlapped an unrelated multifx Emscripten build, so
it is retained as contaminated evidence and not used for the decision. A
repeat started after that build exited and passed dense output/status parity
(300,000 fixed hits, 300,000 regex hits, 600,023 context lines). Its
median-of-round medians changed +6.8% fixed, -4.7% regex, and +2.0% context;
context improved in two rounds and lost 9.4% in the third. The automatic-thread
fixed/regex controls were +0.2%/+0.9%, which points to round-to-round host
variation as well as a possible dense-context cost.

The small high-collision context gain did not repeat on the dense control, so
the unroll was removed; `src/context_count.c` is restored to the published
implementation. The nonzero-start characterization case remains in
`src/internal_tests.goose`. Exact reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-scan-unroll2-highcollision-125mb-4cfd955-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-scan-unroll2-dense-12mb-4cfd955-20261225.md` (overlapped build; not used for decision)
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-scan-unroll2-dense-12mb-4cfd955-idle-20261225.md`

## Reusable rendered-row buffer (rejected; 2026-12-25)

A test-first candidate reused one rendered-row buffer per file in the marked
printer. The full suite passed with the candidate. Because ordinary plain-text
benchmarks use a separate fast printer, the comparison harness gained
`BENCH_COLOR=always` to exercise the marked path. It confirms colored output is
present, strips ANSI CSI controls for cross-tool semantic parity, and checks
raw baseline/candidate ANSI bytes for line-numbered context output.

The pinned dense run used 24 files × 25,000 rows (11.4 MB), `needle` every
other row, one worker for Goose and ripgrep, and seven warm samples per mode
across three alternating rounds on CPUs 8–15. All fixed, regex, and context
output and exit statuses matched after CSI normalization; raw colored context
output also matched baseline and candidate. Median-of-round medians changed
-1.1% fixed (112.518→111.248 ms), +8.7% regex (135.232→147.057 ms), and +6.4%
context (157.658→167.780 ms). Default-thread fixed and regex changed +4.2% and
+15.6%; ignore walking changed +3.0%. Round-to-round timings varied, and no
useful improvement repeated across modes, so the source candidate was removed.
The line-numbered context-output regression remains as ordinary printer
coverage. The benchmark test suite covers forced-color mode and rejects an
invalid color setting.

The comparison took 367.22 seconds. Full samples and commands:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-row-buffer-reuse-color-dense-12mb-c90c213-20261225.md`

## Later-position fixed-pair sampling (rejected; 2026-12-25)

After first-occurrence-per-byte sampling, a follow-up candidate also probed
selected later positions in repeated-byte patterns. New fixed and raw `-P`
CLI cases use 40,000 `needl` records followed by `needle`, comparing output
and exit status with ripgrep. The candidate passed its internal and CLI tests,
but the multi-mode screens did not show a repeatable throughput gain. The
position-aware selector and its expected-red internal assertion were removed;
the end-to-end parity cases and raw `-P` benchmark scenario remain.

The pinned 125 MB high-collision comparison used 24 × 250,000 rows, seven
warm samples in three paired rounds, and baseline `66630cd`. Output and status
matched baseline grip/gg, ripgrep, and GNU grep for fixed, regex, and
line-numbered `-C 1` context searches. Candidate `-j4` throughput was
3205/2047/3006 MiB/s for fixed/regex/context. Median-of-round medians changed
-2.3% fixed, +8.1% regex, and -2.5% context; round movements were mixed, so
these results do not establish a selector win.

The pinned dense control used the same tool versions and three paired rounds
on 24 × 25,000 rows with a match every other row. Parity passed for 300,000
fixed hits, 300,000 regex hits, and 600,023 context lines. Candidate `-j4`
throughput was 459.7/384.7/270.8 MiB/s for fixed/regex/context. Median-of-round
medians were 6.1% slower for fixed and 1.7% slower for context, with the
candidate losing all three paired rounds in both modes. Regex was 9.6% slower;
the unchanged ignore-walk control was 6.0% slower. These controls reinforce
that the high-collision movement is noise rather than a general benefit.

The one-worker raw `-P` comparison covered no-match, sparse, dense, the
existing `dldldlne` false-prefix, and repeated-suffix scenarios, with seven
samples per tool. Output and status matched baseline grip/gg, ripgrep, and GNU
grep throughout. Repeated-suffix changed from 12.483 to 12.559 ms (+0.6%); the
dense control changed from 27.662 to 27.714 ms (+0.2%). The other scenarios
also moved in both directions, so there is no meaningful raw `-P` improvement.

These single-host screens justify rejecting the added selector work, not a
general performance claim. On the restored source, `format-check`,
`test-internals`, `test-search-chunk-boundary`, and `test-pcre2-goose-cli` pass;
the chunk-boundary target rebuilt `build/gg` from the restored implementation.
Exact paired samples and commands:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-later-pair-highcollision-125mb-66630cd-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-later-pair-dense-12mb-66630cd-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-later-pair-pcre2-12mb-66630cd-20261225.txt`

## Terminal-only suffix-pair fallback (rejected; 2026-12-25)

A narrower test-first follow-up checked just the final adjacent pattern pair
when the existing unique-byte pairs all overflowed and a suffix byte repeated
earlier in the pattern. The new internal regression first failed on the
published source with `terminal-pair fallback did not select the rare suffix
pair`; it passed with the candidate. Chunk-boundary and raw `-P` CLI parity
also passed. The candidate added at most one bounded suffix-pair scan in this
case; it did not produce a consistent speedup, so both the implementation and
its internal assertion were removed. The fixed and raw `-P` end-to-end parity
cases and the `-P` benchmark scenario remain.

Three pinned seven-sample rounds on the 125 MB repeated-`needl` high-collision
corpus preserved output and status against the baseline, ripgrep, and GNU
grep. Median-of-round medians (`-O2` baseline `12400bf` versus the candidate)
were:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed `-j4` | 28.407 | 29.132 | +2.6% |
| Regex `-j4` control | 43.877 | 46.786 | +6.6% |
| Context `-j4` | 31.026 | 30.169 | -2.8% |
| Default fixed | 28.772 | 30.512 | +6.0% |
| Default regex | 46.456 | 46.944 | +1.1% |
| Ignore-walk control | 16.988 | 16.118 | -5.1% |

Context was faster in all three paired rounds, but fixed, regex, and the
default fixed path did not improve. The pinned dense 12 MB control also
preserved output and status (300,000 fixed hits, 300,000 regex hits, and
600,023 context lines):

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed `-j4` | 21.530 | 20.989 | -2.5% |
| Regex `-j4` control | 23.167 | 23.478 | +1.3% |
| Context `-j4` | 35.817 | 34.122 | -4.7% |
| Default fixed | 23.397 | 23.292 | -0.4% |
| Default regex | 26.968 | 26.688 | -1.0% |
| Ignore-walk control | 15.980 | 15.689 | -1.8% |

Dense fixed and context rounds were mixed. A seven-sample, one-worker raw
`-P` comparison also preserved output and status against all references; the
repeated-suffix median regressed from 12.026 to 12.664 ms (+5.3%). No-match
was +4.6%, sparse -7.8%, dense -6.2%, and the existing false-prefix case
-0.8%. These raw `-P` samples were unpinned and their ranges overlap; they do
not establish a benefit for the targeted suffix case.

The high-collision and dense comparisons took 173.11s and 171.04s with no
queue wait; raw `-P` took 104.34s including a 97.49s baseline build. After
removing the candidate, `format-check`, internal tests (100.60s),
chunk-boundary parity (101.69s), and raw `-P` parity (0.22s after 57.09s queue
wait) passed, and the chunk target rebuilt `build/gg` from restored source.
Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-terminal-pair-highcollision-125mb-2b50e25-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-terminal-pair-dense-12mb-12400bf-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-terminal-pair-pcre2-12mb-12400bf-20261225.txt`

## Terminal-byte guard in fused fixed/context scan (kept; 2026-12-25)

After choosing a rare fixed-pair candidate, the fused AVX2 fixed/context scan
now checks the pattern's last byte before comparing the remaining bytes. This
rejects the profiled repeated `needl` false prefixes without changing output.
The guard is confined to the C fixed/context helper; ordinary fixed search,
regex, raw `-P`, and traversal use separate paths. Internal tests cover 64
repeated false prefixes followed by the first exact match, plus an all-false
input. `test-internals` and `test-search-chunk-boundary` passed on the exact
final source.

Pinned comparisons used 24 files and three paired rounds of seven warm samples
on CPUs 20–27. Each run checked fixed, regex, and line-numbered `-C 1` output
and exit status against the published Goose baseline, ripgrep, and GNU grep.
The 125 MB high-collision corpus contained one final exact match and six
million `needl` false-prefix rows. Median-of-round medians changed:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed `-j4` | 31.274 | 29.921 | -4.3% |
| Regex `-j4` control | 46.565 | 45.145 | -3.0% |
| Context `-j4` | 32.336 | 28.597 | -11.6% |
| Default fixed | 30.803 | 30.269 | -1.7% |
| Default regex | 48.671 | 46.116 | -5.2% |
| Ignore walk control | 17.329 | 18.201 | +5.0% |

Context improved in all three paired rounds. The fixed and regex changes are
controls because this helper does not serve those modes; ignore walking also
moved slower and is unrelated. On the 12 MB dense control (300,000 fixed hits,
300,000 regex hits, and 600,023 context lines), output/status parity also
passed. Context changed +1.0% by median of round medians (37.260→37.644 ms),
with two rounds slightly slower and one slightly faster. Fixed changed -1.2%,
regex -1.1%, default fixed -0.2%, and default regex +5.0%; these are separate
controls. The dense context change stayed within -0.6% to +1.2% across the
three paired rounds. Keep the C-only change for the repeatable high-collision
context gain; the dense control does not show a material regression.

The high-collision and dense runs took 297.77s and 144.77s. `format-check`,
`git diff --check`, `test-internals` (115.77s), and
`test-search-chunk-boundary` (5.47s) passed. Exact reports and per-round
samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-terminal-byte-filter-c-only-final-highcollision-125mb-c1b7e5e-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-terminal-byte-filter-c-only-final-dense-12mb-c1b7e5e-20261225.md`

## Rejection-count-gated tail check in ordinary fixed search (rejected; 2026-12-25)

A follow-up enabled the fixed scanner's final-byte rejection only after eight
failed pair candidates. This was intended to avoid the cost on dense exact
matches while filtering repeated `needl` false prefixes. The existing CLI
false-prefix fixture, internal threshold checks, and chunk-boundary suite
passed; high-collision and dense output/status also matched the baseline,
ripgrep, and GNU grep. The candidate was removed after the dense control
showed a repeatable fixed-search regression.

On the pinned 125 MB repeated-`needl` workload, fixed `-j4` changed from
33.550 to 31.816 ms by median of three paired round medians (-5.2%), but the
round changes were -7.4%, +11.7%, and -11.3%. Default fixed changed -5.3%,
while default regex and ignore-walk controls also changed -6.2% and -6.7%;
these broad control movements do not establish an attributable fixed gain.
On the pinned 12 MB dense workload, fixed `-j4` changed from 20.437 to 21.715
ms (+6.3%) and lost all three paired rounds; default fixed changed +5.1%.
Reject the candidate and its threshold test. The previous published fixed
scanner remains, and the existing end-to-end false-prefix CLI coverage stays.

Both comparisons used 24 files, three paired rounds of seven warm samples,
and CPUs 8–15. A long-running HakuNeko cleanup was active across the runs, so
the paired control movement is retained as a caveat. The high-collision and
dense runs took 203.27s and 188.89s. After restoring the published source,
`format-check` and chunk-boundary parity passed; the exact benchmark scratch
directories were removed by the targets. Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-gate-highcollision-125mb-8a7fbaa-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-gate-dense-12mb-8a7fbaa-20261225.md`

## Terminal-byte filter in ordinary fixed search (kept; 2026-12-25)

The ordinary fixed-string candidate scan now checks the pattern's final byte
after a selected AVX2 pair and before adding that candidate to the bounded
buffer. It retains a pair when the final byte lies past the current chunk so
cross-chunk matches can still complete. The public pair/NUL helper remains
unfiltered; Goose calls the new filtered helper only for its fixed scan. Raw
`-P` printable-ASCII literals also route through this fixed path.

Internal coverage checks repeated false-prefix rejection, all-false input,
cross-chunk tail retention, candidate-capacity overflow after filtering, and
NUL detection. The CLI suite checks a final exact match after 40,000 `needl`
rows, including count-only output. `test-internals`,
`test-search-chunk-boundary`, `test-pcre2-goose-cli`, `format-check`, and
`git diff --check` passed on the candidate.

The pinned 125 MB high-collision comparison used 24 × 250,000 rows, with
`needl` on every row and one final `needle`. Output and exit status matched
the published Goose baseline `d4b4820`, ripgrep 16.0.0, and GNU grep 3.11.
Across three paired rounds of seven warm samples on CPUs 24–31, fixed `-j4`
median-of-round medians changed from 30.869 to 25.901 ms (-16.1%); default
fixed changed -15.0%. The fixed round changes were -18.2%, -20.5%, and +0.9%.

The 12 MB dense control had 300,000 fixed hits, 300,000 regex hits, and
600,023 context output lines; parity passed for every tool. Fixed `-j4`
changed +1.5% by median of round medians (21.203 to 21.513 ms) with mixed
rounds; default fixed changed +0.1%. Regex and context controls changed
+4.0% and +2.2%, and ignore-walk +8.5%. On the high-collision run the regex,
context, and ignore-walk controls changed -0.4%, +2.1%, and -7.4%. Those modes
do not establish candidate-path effects. The dense fixed movement is small
and does not show a material regression that invalidates the repeatable
high-collision gain.

The five-scenario raw `-P` comparison used one thread for both Goose binaries
and seven warm samples per scenario, with output/status parity against
`d4b4820`, ripgrep, and GNU grep:

| Scenario | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| No match | 14.713 | 14.344 | -2.5% |
| Sparse | 18.291 | 17.843 | -2.4% |
| Dense | 32.743 | 33.370 | +1.9% |
| False prefix | 24.783 | 22.574 | -8.9% |
| Repeated suffix | 15.042 | 13.656 | -9.2% |

The dense raw `-P` ranges overlap (baseline 30.152–35.444 ms, candidate
30.697–42.075 ms); treat its +1.9% median movement as inconclusive. The
false-prefix and repeated-suffix cases exercise the targeted filtered-pair
path and improved. Keep the candidate; no measured dense control shows a
material regression.

The high-collision benchmark ran 189.56s with no queue wait. The dense run
waited 29.89s and ran 178.94s. The raw `-P` run waited 955.88s for a shared
benchmark slot, then ran 133.13s including a 123.49s baseline build. All
target-owned scratch directories are absent. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-filter-highcollision-125mb-d4b4820-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-filter-dense-12mb-d4b4820-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-filter-pcre2-12mb-d4b4820-20261225.txt`

## Vector terminal-byte mask in ordinary fixed search (kept; 2026-12-25)

The ordinary fixed pair scanner now compares the final pattern byte across
32 AVX2 lanes before extracting pair candidates when the tail offset is within
one vector and all tail bytes are in the current chunk. Long offsets and
vectors near a chunk end retain the scalar check. Internal coverage exercises
the long-offset fallback, an end-crossing second vector, false-prefix
filtering, filtered capacity, NUL detection, and chunk-edge retention.
`format-check`, `test-internals`, `test-search-chunk-boundary`, and
`test-pcre2-goose-cli` passed; the boundary tests were published separately in
`e2a8241`.

The pinned comparisons used the published `e2a8241` source as baseline and the
working-tree scanner on CPUs 0–7. Output and exit status matched ripgrep and
GNU grep in all fixed, regex, and context runs. Each value below is the median
of seven warm samples, paired in three rounds. The 125 MB corpus contained
six million `needl` false-prefix rows followed by one `needle` match:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed `-j4` | 25.727 | 24.728 | -3.9% |
| Regex `-j4` control | 45.450 | 44.497 | -2.1% |
| Context `-j4` | 27.044 | 26.213 | -3.1% |
| Default fixed | 26.239 | 24.665 | -6.0% |
| Default regex | 45.021 | 44.512 | -1.1% |
| Ignore-walk control | 15.735 | 14.958 | -4.9% |

Fixed `-j4` was faster in each paired round (-0.2%, -4.9%, and -3.4%), though
the regex, context, and traversal controls also improved. On the 12 MB dense
control (300,000 fixed and regex hits, 600,023 context lines), fixed `-j4`
changed +2.1% (21.298→21.750 ms) with one faster and two slower rounds;
default fixed changed -1.2%. Regex changed +4.0%, context -2.8%, and ignore
walking -12.8%, so the dense fixed movement is inconclusive rather than a
repeatable regression.

The five-scenario raw `-P` comparison used one thread for both Goose binaries,
24 files × 25,000 rows, and seven warm samples per scenario. Output/status
parity passed against the baseline, ripgrep, and GNU grep. This run was
unpinned:

| Scenario | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| No match | 11.391 | 11.256 | -1.2% |
| Sparse | 11.228 | 12.021 | +7.1% |
| Dense | 28.046 | 28.205 | +0.6% |
| False prefix | 12.487 | 12.245 | -1.9% |
| Repeated suffix | 11.609 | 10.591 | -8.8% |

The sparse ranges overlap (baseline 9.685–12.164 ms; candidate
11.003–12.208 ms), as do the dense and repeated-suffix ranges. Keep the mask
as a targeted improvement: the high-collision fixed path improved in every
paired round and raw `-P` repeated-suffix median improved, while dense fixed
showed no material regression. The controls do not support a broad throughput
claim, and the remaining fixed, regex, and context gaps against ripgrep are
still present.

The high-collision run waited 566.50s and ran 293.93s; the dense control had
no queue wait and ran 154.18s. Raw `-P` waited 211.34s and ran 113.10s,
including a 106.080s baseline build. Benchmark targets removed their private
scratch on exit. Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-tail-mask-highcollision-125mb-e2a8241-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-tail-mask-dense-12mb-e2a8241-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-tail-mask-pcre2-12mb-e2a8241-20261225.txt`

## Recheck of rejected whole-record output append (redundant repeat; 2026-12-25)

The whole-record append strategy was already rejected in the earlier section
`Whole-record output append (rejected; CRLF parity fixed)` on a 120 MiB dense
workload. This 12 MB current-source rerun repeated that same strategy after
failing to consult the earlier rejection. It is retained as an audit of the
newer source, not as a new optimization candidate. Do not repeat or reopen
this strategy. The one-append condition was that the record already contain
its terminator with trimming and max-column truncation disabled; the fallback
handled transformed and unterminated records. Characterization covers
terminated and unterminated LF, context prefixes, CRLF, NUL records, trimming,
and max-columns. Internal and chunk-boundary tests passed with the candidate;
the same characterization passed against the unchanged published printer.

The pinned comparison used exact source `d1d7ea5` as baseline and 24 files ×
25,000 rows (11.4 MB) with a match every other row. Fixed, regex, and
line-numbered `-C 1` context output/status matched the baseline, ripgrep, and
GNU grep (300,000 fixed lines, 300,000 regex lines, and 600,023 context lines).
Median-of-round medians changed:

| Mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| Fixed `-j4` | 18.426 | 18.825 | +2.2% |
| Regex `-j4` | 19.568 | 21.077 | +7.7% |
| Context `-j4` | 29.953 | 33.403 | +11.5% |
| Default fixed | 19.999 | 21.400 | +7.0% |
| Default regex | 22.081 | 23.616 | +7.0% |

The seven-sample round changes varied: fixed was -0.9%, +11.3%, and +19.0%;
regex +0.7%, +10.1%, and +20.2%; context -4.7%, +11.5%, and +30.4%. Ignore
walking changed -3.0%, and ripgrep also moved across rounds. Those controls
make attribution noisy. This rerun shows no new benefit, consistent with the
earlier larger workload; reject the printer change and retain its output
characterization tests. Full samples and ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-plain-line-direct-append-dense-12mb-d1d7ea5-20261225.md`

The comparison waited 0.00s and ran 161.99s. Candidate internal tests took
90.20s after 21.03s queued, and chunk-boundary parity took 103.29s. The exact
benchmark scratch was removed by the script and verified absent.

## Repeated-byte position filter in ordinary fixed search (kept; 2026-12-25)

The sample-aware fixed-pair overflow fallback can still collide on every
distinct pattern-byte pair and its terminal byte. The `nexdle` row preserves
the `d/l` pair and terminal `e` for the `needle` pattern, while differing at
the repeated interior `e`. After the fallback probe overflows, the selector
checks whether a repeated interior pattern byte has zero candidates in its
1 KiB sample. If so, an added AVX2 position mask filters candidate offsets
before they consume the result buffer. Scalar checks preserve candidates whose
extra position crosses a chunk boundary. This is gated to case-sensitive
ordinary fixed search; the regex, context, raw `-P`, and traversal paths do
not use the added filter.

Test-first coverage checks selector choice and dense-match rejection, AVX2
filtered candidates, NUL handling, scalar long-offset fallback, vector and
chunk-end boundaries, and a 40,000-row CLI false-prefix input. The internal
suite and chunk-boundary parity passed; the CLI matched ripgrep for output,
status, line/byte offsets, context, and line-buffered output. Raw `-P` parity
passed its 12 supported literals and 12 unsupported-form fallback checks.
Directory enumeration parity passed byte-safe sorting, reverse sorting,
symlink-follow behavior, and recursive search discovery.

The high-collision comparison used 24 files × 250,000 rows (113,000,001
bytes), with `nexdle` on every row and a single final `needle`. Two pinned
comparisons against `0a3eedb` ran on CPUs 8–15 with four Goose search workers,
three alternating rounds, and seven warm samples per mode and round. Fixed,
regex, and context output/status matched grip/gg, ripgrep, and GNU grep.
Explicit fixed `-j4` medians across all six paired rounds were:

| Paired round | Baseline (ms) | Candidate (ms) | Change |
| ---: | ---: | ---: | ---: |
| 1 | 26.295 | 25.508 | -3.0% |
| 2 | 25.487 | 26.812 | +5.2% |
| 3 | 26.551 | 23.649 | -10.9% |
| 4 | 25.739 | 26.557 | +3.2% |
| 5 | 25.611 | 24.248 | -5.3% |
| 6 | 25.104 | 24.616 | -1.9% |
| Median of six | 25.675 | 25.062 | -2.4% |

The candidate was faster in four of six paired rounds. The improvement is
small and the per-round values are noisy; this is a targeted collision-path
gain, not a general throughput claim. On the 11.4 MB dense control (`needle`
every other row, 300,000 fixed/regex hits, and 600,023 context lines), fixed
`-j4` was 16.962 ms baseline versus 16.969 ms candidate (+0.0% by the median
of round medians). Default fixed and regex controls moved +5.3% and +5.9%,
and context moved +3.4%; treat those movements as host noise. The two
high-collision ignore-walk controls moved -1.3% and -0.9%, while the dense
ignore-walk control moved -2.0%; traversal code was not changed.

The raw `-P` throughput control used five scenarios, 24 files × 25,000 rows,
one worker for each Goose build, and seven samples. All output/status parity
passed against baseline, ripgrep, and GNU grep. The changed scanner is not
called by this path, and every sample range overlapped:

| Scenario | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| No match | 9.909 | 9.696 | -2.1% |
| Sparse | 8.924 | 10.084 | +13.0% |
| Dense | 24.378 | 24.880 | +2.1% |
| False prefix | 9.853 | 9.394 | -4.7% |
| Repeated suffix | 9.471 | 8.934 | -5.7% |

Keep this candidate for the measured high-collision fixed improvement and
flat dense fixed control. Grip/gg remains roughly 1.8–1.9× slower than
ripgrep on the high-collision corpus, so the broader throughput work remains
open. Full benchmark reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-nexdle-extra-position-125mb-0a3eedb-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-nexdle-extra-position-rerun-125mb-0a3eedb-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-nexdle-extra-position-dense-12mb-0a3eedb-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-nexdle-extra-position-pcre2-12mb-0a3eedb-20261225.txt`

The high-collision runs waited 11.40s and 79.84s and ran 160.10s and
160.33s. The dense control waited 290.29s for the exclusive slot and ran
155.93s. The raw `-P` control waited 41.56s and ran 98.45s, including a
92.372s baseline build. Benchmark scripts removed their exact private scratch
directories on exit; each absence was verified.

## Plain-regex match-only path (rejected; 2026-12-25)

Test-first work explored using the regex engine's boolean `matches` call in
line-buffered plain-regex output, where grip/gg does not need exact match
spans. Internal and large-regex CLI parity passed with the candidate, including
column and line-buffered output. The candidate was compared with the published
`782eea3` source using the same pinned commands and line-buffered mode across
grip/gg, ripgrep, and GNU grep. The new `BENCH_LINE_BUFFERED=1` setting reaches
all three tools and is recorded in each benchmark report. Line-buffered
context output uses one Goose worker.

The 125,000,001-byte false-prefix workload had 24 files × 250,000 rows, with
`nexxxxxx` on every row and no true matches. All three tools produced empty
fixed/regex/context outputs with matching exit status. On the 11.4 MB dense
control (24 × 25,000 rows, `needle` every other row), output and status matched
with 300,000 fixed lines, 300,000 regex lines, and 600,023 context lines.
Three paired rounds of seven warm-cache samples gave these median-of-round
results:

| Workload and mode | Baseline (ms) | Candidate (ms) | Change |
| --- | ---: | ---: | ---: |
| False-prefix regex `-j4` | 385.242 | 397.340 | +3.1% |
| False-prefix default regex | 398.391 | 402.365 | +1.0% |
| Dense regex `-j4` | 270.793 | 276.676 | +2.2% |
| Dense default regex | 269.753 | 271.981 | +0.8% |

The boolean path did not improve either regex workload and was slower in both;
remove it. Fixed/context controls moved between -7.5% and +2.5% across the two
comparisons, so small movements are within host noise. Keep the benchmark
harness support because future fallback-mode comparisons need equivalent
line-buffering across tools. Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-match-only-line-buffered-highcollision-120mb-782eea3-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-match-only-line-buffered-dense-12mb-782eea3-20261225.md`

The high-collision benchmark first stopped at its context-worker assertion
after 137.94s; after the harness fix it waited 0.00s and ran 312.37s. The
dense run waited 128.94s for the shared bench slot and ran 301.59s. The density
regression passed in 20.55s; format and diff checks passed. The exact task
scratch paths were removed by the benchmark scripts and verified absent.

## Multi-candidate terminal-byte mask in fused context scan (kept; 2026-12-25)

The fused fixed/context AVX2 scan now applies a vector terminal-byte mask when
at least two pair candidates are present in a vector. A single candidate keeps
the scalar terminal-byte check, avoiding overhead on dense input. The scalar
fallback filters only in-range candidates and retains candidates whose tail
crosses the current chunk boundary. An expected-red internal test first failed
to link because the candidate helper was missing; after implementation, its
vector-mask and cross-chunk fallback cases passed. The full internal suite,
fixed/regex chunk-boundary parity, the 32-bit suite, format check, and diff
check passed.

Pinned comparisons used CPUs 8–15, three alternating paired rounds, and seven
warm-cache samples per mode and round. On the 107,000,001-byte high-collision
workload (`needl` on every row, no true hits), fixed, regex, and context output
and exit status matched the published baseline, ripgrep, and GNU grep. Context
`-j4` median-of-round medians improved in all three rounds, from 29.058 ms to
27.404 ms (-5.7%). On the 11,400,000-byte dense control (`needle` every other
row; 300,000 fixed/regex lines and 600,023 context lines), output and status
also matched; context improved in all three rounds, from 39.062 ms to 36.200
ms (-7.3%).

| Workload | Context baseline (ms) | Context candidate (ms) | Change | Fixed / regex controls | Ignore-walk control |
| --- | ---: | ---: | ---: | --- | ---: |
| High-collision, 107 MB | 29.058 | 27.404 | -5.7% | -2.1% / -3.6% | +0.8% |
| Dense, 11.4 MB | 39.062 | 36.200 | -7.3% | -3.6% / -0.4% | +1.4% |

The measured change is in the fused context scanner; the fixed/regex and
ignore-walk movements are controls, and traversal code is unchanged. The raw
`-P` implementation is also untouched, so its previously verified results
remain applicable. Keep this narrowly measured context candidate; it does not
close the broader throughput gap. Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-context-tail-mask-gated-highcollision-107mb-c4aec54-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-context-tail-mask-gated-dense-12mb-c4aec54-20261225.md`

The final high-collision comparison waited 0.00s and ran 300.62s; the dense
control waited 280.56s and ran 156.54s. Final internal tests ran 100.95s with
no queue wait, chunk-boundary parity ran 2.73s, and the 32-bit suite ran
388.48s. Benchmark and test scripts removed their exact private scratch paths;
the path audit found them absent.

## Repeated-interior-byte mask in fused context scan (rejected; 2026-12-25)

After the terminal-byte mask, a test-first candidate added a second vector
position mask for a repeated interior pattern byte. The `nexdle` false-prefix
rows preserve the selected pair and final byte for `needle`, but differ at a
repeated interior `e`. The candidate passed internal lane-mask tests and
fixed/regex/context chunk-boundary output and status parity.

Pinned comparisons used published baseline `5d4976a`, CPUs 0–7, three
alternating rounds, and seven warm-cache samples per mode and round. The
113,000,001-byte high-collision input had `nexdle` on all 6,000,000 rows and no
matches. The 11,400,000-byte dense control had `needle` every other row,
300,000 fixed and regex matches, and 600,023 context output lines. Baseline,
candidate, ripgrep, and GNU grep produced matching output and exit status in
fixed, regex, and context modes.

The context `-j4` median-of-round medians did not improve:

| Workload | Baseline context (ms) | Candidate context (ms) | Change |
| --- | ---: | ---: | ---: |
| High-collision, 113 MB | 33.919 | 34.768 | +2.5% slower |
| Dense, 11.4 MB | 38.547 | 38.870 | +0.8% slower |

Round-to-round context changes varied from +2.5% slower to 10.9% faster on
high-collision and from 4.5% faster to 0.8% slower on dense. Fixed and regex
controls also moved substantially, while ignore-walk was -5.8% on
high-collision and -0.1% on dense. The results show no stable context gain;
remove this candidate and do not repeat it. Previously measured raw `-P` and
traversal results remain applicable because those paths are unchanged.

Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-context-tail-position-nexdle-highcollision-113mb-5d4976a-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fused-context-tail-position-dense-12mb-5d4976a-20261225.md`

The high-collision benchmark waited 661.93s and ran 314.14s; the dense
control waited 1.11s and ran 155.27s. Both exact benchmark scratch directories
were absent after exit.

## Fixed scanner tail-byte gate before shifted-pair load (2026-12-25)

The fixed pair/NUL scan already uses the pattern's terminal byte to reject
candidate lanes. This candidate applies that mask to the first-byte lanes
before loading the shifted second-byte vector, when the entire terminal-byte
vector is in bounds. Long tails and chunk-edge candidates retain the existing
later or scalar checks. The raw `-P` printable-ASCII literal route can fall
back to ordinary fixed search, so it was included as a separate control.

Existing internal coverage for false prefixes, NUL detection, candidate-buffer
overflow, and tails beyond the current chunk passed, as did the CLI
chunk-boundary suite. `test-internals` took 111.47s, the chunk-boundary target
104.82s, and the 32-bit suite 405.19s after 71.12s in the shared queue;
`format-check` passed. This was a behavior-preserving scan-order change, so no
additional test-only dispatch path was added.

The fixed-mode comparison used exact baseline source `25be238`, candidate
source `25be238` plus this working-tree change, CPUs 0–7, and three alternating
rounds of seven warm samples. The high-collision corpus was 107,000,001 bytes
(24 × 250,000 `needl` false-prefix rows); fixed, regex, and context output was
empty and all four tools returned status 1. The dense control was 11,400,000
bytes, with 300,000 fixed and regex output lines and 600,023 context lines.
Baseline, candidate, ripgrep, and GNU grep had matching output and status in
both workloads.

| Workload / mode | Baseline (ms) | Candidate (ms) | Change | Throughput baseline → candidate (MiB/s) |
| --- | ---: | ---: | ---: | ---: |
| High-collision fixed `-j4` | 27.642 | 25.442 | -8.0% | 3691.6 → 4010.8 |
| High-collision regex `-j4` control | 45.243 | 45.724 | +1.1% | — |
| High-collision context `-j4` control | 25.898 | 27.535 | +6.3% | — |
| Dense fixed `-j4` | 21.404 | 21.395 | -0.0% | 507.9 → 508.2 |
| Dense regex `-j4` control | 23.644 | 23.705 | +0.3% | — |
| Dense context `-j4` control | 36.294 | 36.241 | -0.1% | — |

The fixed scanner improves materially on the targeted no-match input and is
flat on the dense control. Regex and context are controls and their changes
are not attributed to this fixed path. The candidate's fixed `-j4` medians
remain 1.39× ripgrep on high-collision and 1.36× ripgrep on dense; the change
does not close the broader throughput gap.

The raw `-P` comparison used one worker per Goose binary, seven samples, and
five generated cases. Output and status matched across baseline, candidate,
ripgrep, and GNU grep. The change versus baseline is mixed; all candidate and
baseline sample ranges overlap.

| Raw `-P` case | Baseline (ms) | Candidate (ms) | Change | Candidate / ripgrep / GNU grep (MiB/s) |
| --- | ---: | ---: | ---: | ---: |
| No-match (12,000,000 bytes) | 10.727 | 10.555 | -1.6% | 1084.3 / 419.9 / 352.6 |
| Sparse (11,988,144 bytes) | 12.240 | 12.669 | +3.5% | 902.4 / 416.5 / 2091.7 |
| Dense (11,400,000 bytes) | 27.298 | 28.163 | +3.2% | 386.0 / 187.0 / 2322.0 |
| False-prefix (11,999,998 bytes) | 11.704 | 12.114 | +3.5% | 944.7 / 390.8 / 327.9 |
| Repeated suffix (10,200,001 bytes) | 11.679 | 10.977 | -6.0% | 886.2 / 332.0 / 277.9 |

Keep the candidate for the measured fixed high-collision gain and neutral dense
control; do not claim a broad raw `-P` speedup. These plain-text workloads do
not revisit the previously recorded late-NUL mmap context discrepancy.

The high-collision benchmark waited 5.07s and ran 193.03s; dense waited 0.00s
and ran 204.05s. The raw `-P` target waited 0.00s and ran 112.09s, including a
104.893s baseline build. Exact benchmark scratch paths were absent after each
run. Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-prefilter-before-pair-highcollision-113mb-25be238-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-prefilter-before-pair-dense-12mb-25be238-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-tail-prefilter-before-pair-pcre2-12mb-25be238-20261225.txt`

## Pre-pair terminal-byte mask in fused context scan (rejected; 2026-12-25)

The high-collision context profile sampled the fused fixed/line-count AVX2
scanner in all 31 context samples. A candidate moved the existing terminal-byte
lane filter ahead of the shifted-pair load when multiple first-byte lanes were
present and the terminal-byte vector was fully in bounds. Long tails, vector
edges, and single-lane cases retained their existing checks. The existing
internal false-prefix and line-count cases and the line-numbered 65,000-row
context CLI parity regression cover this path. `test-internals` and
`test-search-chunk-boundary` passed on the candidate; `format-check` passed.

Pinned comparisons used the exact published baseline `66b81f3` and the working
tree candidate, CPUs 0–7, three alternating rounds, and seven warm-cache
samples. On the 107,000,002-byte high-collision corpus (`needl` on every row
except the final `needle`), fixed, regex, and context output and status matched
the baseline, ripgrep, and GNU grep (1, 1, and 2 output lines). Context
median-of-round medians changed from 27.615 to 27.561 ms (-0.2%); its paired
round changes were -0.2%, -4.5%, and +31.0%. The fixed and regex controls
changed -1.3% and +2.7%, with large third-round movement across unrelated
controls. This does not establish a context gain.

The 11,400,000-byte dense control also preserved output and status (300,000
fixed and regex hits, 600,023 context lines). Context median-of-round medians
changed from 36.443 to 39.306 ms (+7.9%); paired round changes were +7.9%,
-0.4%, and -26.0%. Baseline fixed, regex, and context all had large third-round
outliers, so the dense result is noisy, but its median does not support keeping
the candidate. The implementation was removed. The raw `-P` scanner and file
traversal code are unchanged; the benchmark's ignore-walk control changed
-4.2% on high-collision and -1.9% on dense.

The high-collision and dense comparisons took 203.61s and 205.09s. Candidate
internal tests took 104.27s; candidate chunk-boundary parity took 148.41s. After
restoring the published scanner, chunk-boundary parity passed again in 127.35s
and rebuilt `build/gg` from `66b81f3`. Exact benchmark scratch directories were
verified absent. Full samples and commands:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-tail-before-pair-highcollision-107mb-66b81f3-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-tail-before-pair-dense-12mb-66b81f3-20261225.md`

## Plain printer for unmatched after-context rows (rejected; 2026-12-25)

The dense CPU profile attributed 44.59% of context samples to
`print_context_line`, while the fused scanner accounted for 1.19%. A test-first
CLI characterization covers after-context line numbers, byte offsets, trim,
max-columns, and line-buffered parity.

An initial candidate put the plain-printer dispatch in `process_line`. Source
routing review showed the ordinary regular-file benchmark bypasses that
function when the simple context path is eligible; it reaches
`process_plain_context_line` instead. The first 11.4 MB screen therefore did
not exercise the changed branch. Its -0.8% context result is a no-op/noise
measurement, not evidence for or against the optimization. The exact run and
samples are retained in:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-after-plain-dense-12mb-c79c2f5-20261225.md`

The candidate was retargeted to the unmatched-context branch in
`search_multiline_standard`, which the dense regular-file search uses. The
focused chunk-boundary suite passed on this candidate; `format-check` passed.
Comparisons used baseline `5c265f0` and three alternating rounds of seven
warm-cache samples on CPUs 0–7. Fixed and regex each produced 300,000 lines;
context produced 600,023. Output bytes and exit statuses matched for baseline,
candidate, ripgrep, and GNU grep.

The first actual-path version checked fast-path eligibility for each context
row. Context round medians changed from 36.155 / 37.931 / 35.241 ms to 38.990 /
39.686 / 39.099 ms (+8.1% by median-of-rounds; slower in all three rounds).
The check was hoisted once per search. On the same 11,400,000-byte dense
corpus, context round medians changed from 41.157 / 38.857 / 34.042 ms to
36.296 / 37.575 / 34.947 ms. The median-of-rounds improved 6.6%, but paired
changes were -11.8%, -3.3%, and +2.7%. Fixed and regex controls also improved,
while ignore-walk slowed 6.3%, so this small-corpus result was inconclusive.

A profile-sized dense control used 24 files × 250,000 rows (119,000,001
bytes), with 3,000,000 fixed/regex matches and 6,000,023 context output lines.
Parity held across all tools. Context round medians changed from 285.027 /
248.193 / 272.456 ms to 273.930 / 309.842 / 285.616 ms (+4.8% by
median-of-rounds; two rounds slower). Default fixed and regex were +7.7% and
2.5%, and ignore-walk changed -7.5%. The control movement and opposing round
results show no repeatable context gain; remove the dispatch. Keep the
characterization test. The raw `-P` route was not changed.

Durations: the no-op screen waited 1,261.94s and ran 184.97s; the first
actual-path 11.4 MB run waited 10.82s and ran 207.89s; the hoisted 11.4 MB
run waited 99.66s and ran 303.32s; the 119 MB run waited 355.05s and ran
620.82s. The exact benchmark scratch directories were absent after each run.
Full actual-path reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-after-plain-multiline-dense-12mb-5c265f0-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-after-plain-multiline-hoisted-dense-12mb-5c265f0-20261225.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-after-plain-multiline-hoisted-dense-120mb-5c265f0-20261225.md`

## Current-source ordinary-sparse CPU profile (diagnostic; 2026-12-26)

GCC `gprof` profiled source `741d09e` on 24 files × 250,000 rows
(124,904,859 bytes), with `needle` every 101 rows and `target` every 251
rows. The profile ran 20 instrumented single-thread searches per fixed, regex,
and context mode. The target took 113.99s after waiting 292.62s for the
exclusive benchmark slot; instrumented build time was 103s. Wall time includes
the queue wait.

In the fixed profile, the AVX2 pair/NUL scanner received 55.56% of sampled
time. Regex samples split between `gs_scan_pair` (37.50%) and `gs_scan_any`
(20.00%); `goose_hyperlink_canonical_path` was also attributed 20.00%, but
that remains suspect because this search did not enable hyperlinks. Context
samples included `gs_scan_pair` (26.92%), `print_context_line` (21.15%),
`gs_memcpy` (7.69%), byte counting (7.69%), and the fixed/count scanner
(7.69%). The sampled CPU totals were only 0.18s, 0.40s, and 0.52s across the
20 runs per mode. Gprof's coarse samples and inflated recursive helper counts
are diagnostic only; they do not establish exact costs or throughput.

This repeats previously investigated scanner and context-printer areas and
does not isolate a new actionable bottleneck. Do not rerun a rejected scanner
or printer candidate based on this profile alone. Continue with a distinct
measured mode or workload and preserve output/status parity.

Full samples: `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-ordinary-sparse-120mb-741d09e-20261226.md`.

## Current-source PCRE2 and traversal CPU profile (diagnostic; 2026-12-26)

GCC `gprof` profiled published source `075c7bd` on the current 24 × 250,000-row
corpus (124,904,859 bytes), using the non-literal PCRE2 expression
`needle|target-[0-9]{2}` and a separate traversal fixture with 25,000 empty
files. Each mode ran 20 instrumented, single-thread iterations. The profile
target waited 249.56s for the shared exclusive slot and ran in 22.05s; both
instrumented binaries were reused. The full report is
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-pcre2-traversal-120mb-075c7bd-20261226.md`.

The PCRE2 runs took 14.746s total and accumulated 5.44s of samples. Gprof
attributed 49.63% to `search_file`, 9.56% to `gs_scan_any`, 6.62% to
`gripgrep_pcre2_find`, and 4.41% to `pcre2_match_once`. It also attributed
27.57% and 121,661,460 calls to `encoding_label_kind`, although the source
calls that function only while parsing an explicit `--encoding` option; this
profile does not pass that option. Treat that symbol and call count as a
gprof attribution anomaly, not evidence for an optimization.

The traversal run took 645ms total and accumulated 0.28s of samples. Its
largest attribution was 60.71% to `goose_hyperlink_canonical_path`, but this
invocation did not request hyperlinks and the source calls that helper only
from hyperlink formatting and ignore-parse warning paths. The profile also
does not compare output/status or throughput against ripgrep and GNU grep.
These call-graph anomalies leave no trustworthy new traversal candidate.
Do not optimize from these attributions; use an equivalent-workload benchmark
with byte/status parity for throughput decisions.

## Current-source high-collision and traversal profiles (diagnostic; 2026-12-26)

GCC `gprof` profiled clean source `a2e7f37` after the PCRE2 offset-width
candidate was rejected. The high-collision fixture was 24 files × 250,000
rows (113,000,001 bytes), with the false-prefix `nexdle` on every row and no
matches. Fixed, regex, and context modes each ran 20 single-thread iterations.
The target waited 0s and ran in 10.97s, reusing the current instrumented build.

The fixed profile sampled `gripgrep_scan_pair_and_nul_all_avx2` at 45.21%, but
also attributed 30.14% to `process_free_argument_pointers_g7` and 24.66% to
`print_context_line_g_776`; their reported call counts and the fixed-mode
context-printer attribution do not fit this workload. The regex profile split
43.09% to `gs_scan_pair` and 6.50% to `gs_scan_any`, while assigning 50.41% to
`goose_hyperlink_canonical_path_g` despite no hyperlink request. The context
profile assigned all 0.43s of samples to the fused AVX2 fixed/line-count scan.
Treat these profiles as diagnostic only. The scanner shares repeat known hot
paths; no distinct, untested optimization is selected. In particular, this is
not evidence to repeat the rejected repeated-interior-position mask.

A separate `--files` profile traversed 25,000 empty files in one directory for
100 instrumented runs (3.188s total). The target ran in 5.12s with the current
instrumented binary. Gprof assigned 53.66% and 2,500,100 calls to
`goose_hyperlink_canonical_path_g`, and 16.26% to
`append_unicode_property_any_suffix_g`. The profile invoked plain `--files`
without a hyperlink option, and `RIPGREP_CONFIG_PATH` was unset. Source review
shows the canonical-path helper is called only from hyperlink formatting and
invalid ignore-glob warning handling, neither exercised by this fixture.
Treat this attribution as another gprof anomaly, not a traversal candidate.

An initial invocation used unprefixed profile variable names and therefore
ran the default 1-file fixed/regex/context profile with no accumulated samples;
it spent 101.69s rebuilding instrumentation. The corrected traversal run
reused that build. Full corrected samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-traversal-25k-a2e7f37-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-current-highcollision-120mb-a2e7f37-20261226.md`

## Dense native-PCRE2 offset profile (2026-12-26)

To evaluate the `read_offset` ABI-width candidate, GCC `gprof` profiled the
working tree at `41af85a` on 24 files × 25,000 rows (11,400,000 bytes), with
`needle|target-[0-9]{2}` and `needle` on every other row. Twenty instrumented
single-thread native-PCRE2 searches took 5.358s total. `pcre2_read_offset`
accounted for 16.67% of samples and 24,000,000 calls. This is profile evidence
that offset decoding is exercised and merits a paired benchmark; it is not
evidence that replacing `sysconf` improves end-to-end throughput. As in the
other current PCRE2 profile, gprof attributed 18,000,000 calls to
`encoding_label_kind` although the command did not pass `--encoding`; treat
the sample as directional and do not rely on that call graph for accounting.
The profile reused the instrumented builds, waited 0s for the shared slot, ran
in 6.54s, and removed its exact scratch directory. Full samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-pcre2-dense-regex-41af85a-20261226.md`.

A separate dense profile with the pattern `needle` took the Goose literal
fast path instead of native PCRE2, so it does not exercise `read_offset` and
is excluded from this candidate's evidence. Its exact scratch was removed;
full samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-cpu-pcre2-dense-literal-41af85a-20261226.md`.

## PCRE2 offset-width candidate CLI screens and rejection (2026-12-26)

The uncommitted `read_offset` ABI-width candidate was compared with baseline
`0b44393` at four threads on the same five native-PCRE2 CLI scenarios. All
sorted output and exit statuses matched the baseline, ripgrep, and GNU grep.
Candidate/baseline unpaired median time ratios were 0.99× no-match, 1.07×
sparse, 0.96× dense, 1.08× false-prefix, and 0.94× repeated-suffix. Pairing
same-index rounds instead gave median time changes of +7.2%, +2.5%, +0.6%,
+6.5%, and +1.4%, with wide ranges in every scenario. The no-match control
also moved despite not reaching `read_offset`. Around the run, aggregate CPU
idle ranged from 54.60% to 59.54%, with ffmpeg and multiple gopls processes
active. The mixed medians, moving control, and round spread do not establish
a repeatable gain or regression; keep this screen as parity evidence only.

Elapsed target time was 107.82s, including a 99.067s baseline build. Full
raw samples and paired-round calculations:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-offset-width-screen-20261226.md`.

A second screen used the new `benchmark-pcre2-goose-cli-pinned` target through
the exclusive benchmark scheduler, pinning all tools to CPUs `8,20,23,24`.
All five parity gates passed. Unpaired candidate/baseline time ratios were
0.97× no-match, 0.96× sparse, 1.01× dense, 1.01× false-prefix, and 0.94×
repeated-suffix. Same-index paired median changes were -3.0%, -4.0%, -5.2%,
+4.3%, and -2.9%; false-prefix rounds 6–7 had large +101.9%/+130.4% outliers.
The four selected CPUs averaged 70.30–74.11% idle in the preceding sample,
with ffmpeg and gopls processes still active. The paired result suggests small
gains in some modes but is not repeatable enough to accept the candidate;
the no-match control also shifts. Target time was 109.50s, including a
100.057s baseline build. This screen alone remains inconclusive. Raw samples
for both screens are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-offset-width-screen-20261226.md`.

A third screen used the same baseline and pinned target on CPUs `12,13,20,25`.
All five parity gates again passed. Unpaired candidate/baseline median time
ratios were 0.92× no-match, 1.02× sparse, 1.02× dense, 1.02× false-prefix,
and 1.06× repeated-suffix. Same-index paired median changes were +1.1%,
-0.9%, +4.2%, +2.8%, and +7.2%, with wide per-scenario ranges of
-12.1%..+31.4%, -11.7%..+19.9%, -8.8%..+18.9%, -37.4%..+14.2%, and
-12.6%..+68.0%. The unpaired no-match median looked 8% faster while its
paired median was 1.1% slower, confirming substantial order/host noise. The
selected CPUs started at 68.93–76.02% idle, but CPU 25 later reached 17.21%
iowait and aggregate host idle was 58.60% with 4.46% iowait. Target time was
105.43s, including a 96.191s baseline build.

Across three screens this source change has no repeatable benefit on the
native-PCRE2 scenarios; dense, false-prefix, and repeated-suffix paired medians
were slower in this latest run. Keep the parity evidence, reject the
offset-width performance candidate, and restore the original runtime width
lookup. Do not rerun this candidate absent new profile or compiler evidence.
Full samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-offset-width-screen-20261226.md`.

## Full-PCRE2 CLI throughput (2026-12-26)

Measured on Goose v2026.5 and Linux x86_64 with `needle|target-[0-9]{2}`,
which exercises the native PCRE2 route. The corpus has 24 files × 25,000 rows;
each tool ran single-threaded with seven alternating samples. ripgrep was
16.0.0 and GNU grep was 3.11. Sorted output and exit status matched for
grip/gg, ripgrep, and GNU grep in all five scenarios.

| Scenario | grip/gg MiB/s (median ms) | ripgrep MiB/s (median ms) | GNU grep MiB/s (median ms) | gg/ripgrep time | gg/GNU grep time |
| --- | ---: | ---: | ---: | ---: | ---: |
| No match | 142.2 (80.492) | 345.8 (33.094) | 328.6 (34.827) | 2.43× | 2.31× |
| Sparse | 150.0 (76.242) | 344.6 (33.179) | 2574.1 (4.441) | 2.30× | 17.17× |
| Dense, 50% matches | 68.9 (157.695) | 195.6 (55.582) | 2313.5 (4.699) | 2.84× | 33.56× |
| False prefix | 152.5 (75.039) | 404.2 (28.310) | 342.1 (33.455) | 2.65× | 2.24× |
| Repeated suffix | 129.2 (75.319) | 335.1 (29.029) | 288.0 (33.775) | 2.59× | 2.23× |

The baseline and candidate both used source commit `cc7ba23`. Their measured
median times differed by 1–8% across scenarios, so this same-source comparison
does not demonstrate a source-level gain or regression. grip/gg was slower
than ripgrep in every scenario and substantially slower than GNU grep on the
sparse and dense cases. This run establishes the full-PCRE2 CLI gap; it does
not isolate a safe optimization candidate. Do not change the PCRE2 matcher or
scanner based only on this end-to-end result.

The benchmark target now builds current PCRE2 helpers and compiles the baseline
snapshot with `PCRE2_HELPER=true` before measuring. This fixes the earlier
attempt, which stopped at the no-match parity gate because the baseline binary
had no adjacent PCRE2 helper. The slot wait was 0.00s, the target ran 461.01s,
and the baseline build took 111.056s. Exact scratch was removed by the target.
Full ranges and raw samples: `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-full-regex-12mb-cc7ba23-helperfix-20261226.md`.

## PCRE2 JIT candidate (rejected; 2026-12-26)

A test-first trial compiled complete-match PCRE2 JIT code when the native
library reported JIT support. `pcre2_match` retained its interpreter fallback
when JIT was unavailable or could not compile a pattern. The internal
regression was red before the implementation because the JIT status API did
not exist; afterward `heavy TARGET=test-internals` passed in 105.45s and
`heavy TARGET=test-pcre2-helper` passed in 328.37s, exercising both supported
helper library names. `make -s format-check` and `git diff --check` passed.

Two comparisons used baseline `f86cd50` and the same source plus the uncommitted
JIT candidate: 24 files × 25,000 rows, one thread, seven alternating samples.
Sorted output and exit status matched baseline grip/gg, ripgrep 16.0.0, and GNU
grep 3.11 in all five scenarios in both runs.

| Scenario | Run 1 baseline → JIT (ms) | Change | Run 2 baseline → JIT (ms) | Change |
| --- | ---: | ---: | ---: | ---: |
| No match | 70.769 → 69.171 | -2.3% | 67.729 → 70.258 | +3.7% |
| Sparse | 75.121 → 69.800 | -7.1% | 70.383 → 68.533 | -2.6% |
| Dense, 50% matches | 159.059 → 124.412 | -21.8% | 143.436 → 117.016 | -18.4% |
| False prefix | 75.323 → 75.456 | +0.2% | 70.437 → 70.508 | +0.1% |
| Repeated suffix | 69.044 → 71.021 | +2.9% | 64.598 → 72.167 | +11.7% |

The dense workload improved in both runs, but repeated-suffix regressed in both
and no-match moved in opposite directions. Reject the general JIT change rather
than trade those modes for the dense-only gain. Reconsider only with new
evidence for a design that preserves repeated-suffix throughput. The first
comparison waited 102.27s and ran 124.90s, including a 111.191s baseline build;
the second waited 37.27s and ran 120.89s, including a 107.151s baseline build.
Exact benchmark scratch was removed after both runs. Full results:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-jit-full-regex-12mb-f86cd50-20261226.txt`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-jit-full-regex-12mb-f86cd50-run2-20261226.txt`

## High-fanout tiny-file search (2026-12-26)

The current default-thread selector was compared on 25,000 one-line files
(499,605 bytes). Both runs used seven alternating warm-cache samples, Goose
`-j1` and `-j4`, ripgrep `--threads 4`, and GNU grep's default. The sparse
corpus emitted `needle` every 101 rows and `target-42` every 251 rows; the
dense control emitted `needle` every two rows. grip/gg's automatic selector
reported one thread for both corpora. Before timing, the benchmark verified
sorted output and exit status against both reference tools for fixed, regex,
and context modes: 247/346/493 output lines on the sparse corpus and
12,500/12,500/24,999 on the dense control.

| Corpus | Mode | grip/gg -j1 (ms) | grip/gg -j4 (ms) | grip/gg default -j1 (ms) | ripgrep -j4 (ms) | GNU grep (ms) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Sparse | Fixed | 476.238 | 202.380 | 519.953 | 79.915 | 174.662 |
| Sparse | Regex | 484.485 | 194.437 | 509.974 | 85.054 | 174.578 |
| Sparse | Context, -C 1 | 495.138 | 192.391 | not measured | 78.510 | 175.486 |
| Dense, 50% hits | Fixed | 495.018 | 198.902 | 514.081 | 83.547 | 158.134 |
| Dense, 50% hits | Regex | 481.126 | 192.629 | 535.974 | 81.433 | 164.170 |
| Dense, 50% hits | Context, -C 1 | 482.024 | 188.546 | not measured | 90.182 | 164.353 |

Across sparse and dense controls, the default's fixed/regex medians were
2.57–2.78 times slower than explicit `-j4`; the context `-j4` medians were
2.09–2.45 times slower than ripgrep. The automatic selector's current
byte-based estimates leave this sub-megabyte, high-file-count workload
sequential even though parallel search wins consistently. This supports a
test-first investigation of a file-count-aware default, with low-fanout and
dense controls retained. It does not establish a general traversal win or a
safe threshold; the explicit four-worker grip/gg path still trails ripgrep.

The benchmark wrapper reported the reused `build/gg` as current at clean
`d3c637e` for the sparse run; the dense run recorded `d3c637e` explicitly.
The runs waited 24.96s/0.00s for the shared benchmark slot and took
103.33s/103.07s after starting. Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-high-fanout-25k-files-1line-d3c637e-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-high-fanout-25k-files-1line-dense-d3c637e-20261226.md`

## File-count-aware default threading (2026-12-26)

The expected-red CLI regression added 1,024 one-line files under one directory
and compared sorted output with ripgrep. On the unchanged source, parity passed
but automatic search selected one worker instead of four. The focused target
waited 63.51s and ran 314.13s because its script built three Goose binary
variants. Its exact scratch was removed by the script trap.

The selector now enables parallel search when its supported single-directory
estimate reaches 1,024 files, even if aggregate bytes remain below the
existing byte-based thresholds. A 24-, 128-, and 512-file screen showed that
four workers still lost at those smaller counts; at 1,024, `-j4` improved fixed,
regex, and context medians over `-j1`. At 2,048 files the same three modes
improved further. Candidate runs verified sorted output and exit status against
ripgrep 16.0.0 and GNU grep 3.11 at every tested size.

| Files / workload | Default workers, baseline → candidate | Fixed default ms, baseline → candidate | Regex default ms, baseline → candidate |
| --- | ---: | ---: | ---: |
| 24 one-line files | 1 → 1 | 7.985 → 7.532 | 8.427 → 8.131 |
| 512 one-line files | 1 → 1 | 18.901 → 17.691 | 18.864 → 18.291 |
| 1,024 one-line files | 1 → 4 | 28.339 → 24.904 (-12.1%) | 28.847 → 24.543 (-14.9%) |
| 2,048 one-line files | 1 → 4 | 49.853 → 31.102 (-37.6%) | 50.366 → 29.097 (-42.2%) |
| 25,000 one-line files, sparse | 1 → 4 | 519.953 → 186.340 (-64.2%) | 509.974 → 186.426 (-63.4%) |
| 25,000 one-line files, 50% hits | 1 → 4 | 514.081 → 182.431 (-64.5%) | 535.974 → 182.445 (-66.0%) |

The 24- and 512-file cases retained one worker; their small median shifts are
control movement, not gains from the selector. Context remains outside this
adaptation path and kept its existing worker behavior. At 25,000 files the
default now approaches the explicit four-worker result, but grip/gg remains
about 2.1–2.3 times slower than ripgrep. This is a measured default-selection
improvement, not a claim that traversal is fully optimized.

`make format-check` passed. The candidate `build-main` waited 308.31s and ran
105.31s. The focused `test-parallel-search` passed in 2.41s with no scheduler
wait after reusing that binary; the new 1,024-file case and existing low-file,
dense, sparse, context, and large-input checks all passed. The 25,000-file
candidate sparse and dense runs took 109.53s and 96.15s with no slot wait.

Full baseline and candidate reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-24-1line-d3c637e-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-128-1line-d3c637e-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-512-1line-d3c637e-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-1024-1line-d3c637e-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-2048-1line-d3c637e-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-candidate-24-1line-ef0a2ef-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-candidate-512-1line-ef0a2ef-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-candidate-1024-1line-ef0a2ef-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-candidate-2048-1line-ef0a2ef-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-high-fanout-candidate-25k-files-1line-sparse-ef0a2ef-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-high-fanout-candidate-25k-files-1line-dense-ef0a2ef-20261226.md`

## Adaptive context worker selection (2026-12-26)

Context searches were excluded from the file-count-aware automatic selector,
so even a 24-file no-match context search used four workers. The test-first
CLI regression failed on the unchanged source at that worker-count assertion;
the low-fanout case now stays at one worker while 1,024-file sparse and dense
context cases use four and preserve output and exit status against ripgrep.
The focused `test-parallel-search` target passed in 326.78s, including builds
of both PCRE2 helper variants; `test-benchmark-density` passed in 27.86s.
`format-check` and `git diff --check` passed.

Seven warm-cache samples compared the candidate on identical one-line corpora.
The 24-file case had no matches, the 1,024-file case emitted `needle` every
101 rows and `target-42` every 251 rows, and the 25,000-file dense control
matched every other row. Each run verified output and exit status against
ripgrep and GNU grep for fixed, regex, and context modes. Reported context
line counts were 0, 19, and 24,999 respectively.

| Corpus | Context workers, old default → candidate default | Candidate `-j1` (ms) | Candidate `-j4` (ms) | Candidate default (ms) | ripgrep (ms) | GNU grep (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 24 files, no match | 4 → 1 | 7.118 | 14.993 | 7.531 | 8.282 | 3.916 |
| 1,024 files, sparse | 4 → 4 | 30.366 | 25.060 | 25.245 | 10.546 | 11.003 |
| 25,000 files, 50% hits | 4 → 4 | 508.572 | 220.898 | 213.733 | 73.365 | 178.662 |

On 24 files, the default context median fell from 15.873 ms on the old
four-worker path to 7.531 ms on the candidate one-worker path (2.11× faster).
The candidate default was 5.8% slower than its same-run explicit `-j1`
control, and their sample ranges overlap. At 1,024 and 25,000 files, the
candidate still selected four workers; separate baseline and candidate ranges
overlap, so the median shifts at those sizes do not establish a gain or a
regression. Fixed and regex selector behavior was unchanged. The measured
high-fanout context path remains slower than ripgrep.

The initial 25,000-file control stopped before timing after 71.87s because the
benchmark passed all fixture paths to one `awk` invocation and hit the
argument-size limit. `scripts/benchmark.sh` now batches fixture paths through
`find -exec`; the identical retry passed after a 106.97s shared-slot wait and
ran for 106.35s. This is a benchmark-harness correction, not a search-path
change.

Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-adaptive-24x1-nomatch-470bdeb-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-adaptive-1024x1-sparse-470bdeb-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-context-adaptive-25000x1-dense-470bdeb-20261226.md`
- Baselines: `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-24-1line-d3c637e-20261226.md`, `/home/kyz/.local/state/codex/benchmarks/gripgrep-filecount-1024-1line-d3c637e-20261226.md`, and `/home/kyz/.local/state/codex/benchmarks/gripgrep-high-fanout-candidate-25k-files-1line-dense-ef0a2ef-20261226.md`.

## Skip ignore-path normalization when no rules exist (2026-12-26)

The 25,000-empty-file CPU profile recorded 500,000 calls to
`ignore_path_needs_normalization` over 20 `--files` runs (10.6% of its 0.28s
sampled traversal time). `path_is_allowed` called the ignore matcher for each
child even when the active rule list was empty. `ignored_path_with_candidate`
now returns the existing “not ignored” result before scanning the candidate
path in that case. Ignore rules, whitelists, and normalization behavior remain
on the existing path whenever a rule is present.

Expanded the empty-ignore-state characterization to ordinary and noncanonical
paths (`anything`, `./anything`, `anything//child`, and `anything/.`). The
internal suite passed both before and after the fast path; `format-check` and
`git diff --check` passed. Three pinned, alternating source-comparison rounds
used seven warm-cache samples per run on CPUs 0–7. Sparse input had 25,000
one-line files (499,605 bytes, 247 fixed matches); the dense control had
25,000 one-line files (475,000 bytes, 12,500 fixed matches). Fixed, regex, and
context output and exit status matched the baseline, ripgrep 16.0.0, and GNU
grep 3.11 in both workloads. Context output counts were 493 sparse and 24,999
dense.

Candidate change versus source `6b6ec4e`, using the median of each round:

| Corpus | Fixed `-j4` | Regex `-j4` | Context `-j4` | Fixed default | Regex default | Context default |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Sparse | -6.6% | -0.4% | -8.2% | -1.1% | -0.8% | +0.5% |
| Dense, 50% hits | +0.4% | -7.9% | -8.7% | +1.2% | -0.5% | +7.9% |

Positive values are slower. The explicit dense fixed result is effectively
flat; the default fixed and regex changes are small. Default dense context
rounds were mixed (+8.3%, +10.2%, and -6.2%), while the same four-worker
explicit context path improved in all three rounds. Ripgrep's dense context
timings moved +6.4%, +6.1%, and -0.9% in those paired rounds, so the default
context shift is treated as host variation and no default-context gain is
claimed. The separate ignore-walk control contains 5,000 ignored and 5,000
visible files, so it exercises nonempty ignore rules; its -1.8% sparse and
-4.2% dense movements are not attributed to this fast path.

The change is retained as a narrow, semantics-preserving traversal reduction.
It does not close the larger high-fanout gap against ripgrep: candidate `-j4`
medians remained 3.37×/3.61×/3.34× slower on sparse fixed/regex/context and
3.46×/3.39×/2.63× slower on the dense control. Full baseline, candidate,
reference-tool, and raw-sample reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-ignore-empty-fastpath-sparse-25k-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-ignore-empty-fastpath-dense-25k-20261226.md`

## Parallel PCRE2 multi-file search (2026-12-26)

The native PCRE2 path previously forced `parallel_search_supported` to false,
even when the caller requested multiple workers. The worker configuration now
preserves the regex engine and each PCRE2 worker compiles its own matcher and
match-data object. Workers release their matcher when they stop; no mutable
PCRE2 match data is shared between threads.

The test-first lookbehind regression searched 64 files with `-P
(?<=foo )bar --threads 4`, compared sorted output with ripgrep and GNU grep,
checked all 128 expected matches, and asserted four workers. On the unchanged
source, output was correct but debug output showed one worker, so the regression
failed at the worker-count assertion. After the implementation, the case passed
with both PCRE2 soname variants. The existing default-engine parallel search
suite also passed, including the 1,024-file automatic threshold case. A
separate 1,024-file PCRE2 default-count regression selected the four-worker cap
and matched ripgrep and GNU grep output.

The full PCRE2 comparison used baseline source `310a6a5` and that source plus
the working-tree candidate. It searched 24 files × 25,000 rows (about 12 MB)
with `needle|target-[0-9]{2}`. Seven alternating warm-cache samples were
collected for no-match, sparse, 50%-dense, false-prefix, and repeated-suffix
corpora. Sorted output and exit status matched the baseline, candidate,
ripgrep 16.0.0, and GNU grep 3.11 in all five scenarios. The baseline received
`RIPGREP_THREADS=4` but still used one worker because PCRE2 parallelism was not
supported; the candidate used four workers, confirmed by the CLI regression.

| Scenario | Sequential baseline (ms) | Four-worker candidate (ms) | Change | ripgrep (ms) | GNU grep (ms) | Candidate / ripgrep |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| No match | 73.020 | 34.977 | -52.1% | 30.121 | 36.263 | 1.16× |
| Sparse | 79.035 | 33.987 | -57.0% | 28.819 | 5.356 | 1.18× |
| Dense, 50% matches | 152.211 | 58.592 | -61.5% | 54.052 | 4.812 | 1.08× |
| False prefix | 73.158 | 33.107 | -54.7% | 29.758 | 35.769 | 1.11× |
| Repeated suffix | 64.878 | 31.169 | -52.0% | 28.759 | 30.528 | 1.08× |

The four-worker candidate was 2.1–2.6× faster than the baseline across these
PCRE2 workloads and came within 8–18% of ripgrep. GNU grep remained much faster
on sparse and dense input. The benchmark target takes
`BENCH_CURRENT_THREADS=4` to measure this path; the default remains one worker
unless the existing automatic selector activates parallel search.

`make format-check`, `make test-pcre2-helper`, `make test-parallel-search`,
and the 32-bit parallel fallback regression passed. The PCRE2 helper target
also passed its 97-case API probe. The full benchmark waited 0.00s for the
exclusive slot and ran in 115.25s, including a 103.951s baseline build. Exact
benchmark scratch was removed. Full samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-parallel-12mb-310a6a5-candidate-20261226.md`

## Rejected automatic eight-worker high-fanout selector (2026-12-26)

A test-first selector candidate raised automatic workers from four to eight for
flat single-directory searches after the file estimate crossed 8,192, then
25,000 files. The 8,192-file threshold was slower than source `81e6109` in all
three modes on both sparse and 50%-dense corpora. At 25,000 files, the
automatic-default result was mixed and showed no consistent gain:

| Corpus | Automatic fixed change | Automatic regex change | Automatic context change |
| --- | ---: | ---: | ---: |
| 8,192 files, sparse | +13.2% | +12.7% | +8.6% |
| 8,192 files, 50% hits | +14.0% | +11.7% | +8.1% |
| 25,000 files, sparse | +6.8% | -0.0% | +2.0% |
| 25,000 files, 50% hits | +3.0% | -4.0% | +5.8% |

Each value is the change in the median of three rounds; positive is slower.
Comparisons used seven warm samples per tool and round on CPUs 8–15.
Sorted output and exit status passed against the baseline, candidate, ripgrep
16.0.0, and GNU grep 3.11. The candidate selected eight workers, while the
baseline selected four. At 25,000 sparse files explicit `-j8` improved the
fixed/regex/context medians by 10.9%/7.3%/5.6%, but that did not carry over to
the automatic path. In the dense run, the third candidate round and reference
tools all slowed together, so that round is treated as host drift; the median
results still show no consistent default benefit. Ignore-walk controls moved
-4.2%/-3.3% for the 8,192-file sparse/dense screens and -2.2%/+1.2% for the
25,000-file sparse/dense screens.

Reject both automatic thresholds and keep the existing four-worker default.
The CLI regression for 25,000 files failed on the unchanged source because it
selected four workers, then passed on the candidate; the 8,192-file checks
confirmed the lower threshold stayed at four after the candidate moved to
25,000. `make format-check` and the focused parallel-search test passed. The
candidate source and test edits were removed, `build/gg` was rebuilt from the
baseline, and the original focused test passed.

The test-first red run took 7.11s; the candidate build and focused test took
100.03s and 9.44s. The pinned 25,000-file sparse and dense comparisons took
627.24s and 601.81s. Rebuilding the restored baseline and rerunning the
original focused test took 115.62s and 2.37s. Their exact `/tmp` comparison
scratch directories were removed.

Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-highfanout-worker8-selector-candidate-8192-sparse-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-highfanout-worker8-selector-candidate-8192-dense-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-highfanout-worker8-selector-candidate-25k-sparse-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-highfanout-worker8-selector-candidate-25k-dense-20261226.md`

## Reusing directory-entry name lengths (rejected; 2026-12-26)

Directory enumeration already stores each basename length in its internal
`DirectoryNameSpan`, but the traversal loop searched the flattened NUL-ended
name buffer a second time to recover that length. A candidate passed the
stored lengths alongside entry kinds and used them directly in the loop. The
existing `test-directory-enumeration` parity cases and an updated internal
characterization for sorted names, lengths, terminators, and entry-kind count
passed; `test-internals`, `format-check`, and `git diff --check` also passed.

Pinned source comparisons against `2242b2a` used CPUs 8–15, 25,000 one-line
files, three alternating rounds, and seven warm samples per tool and round.
All fixed, regex, and line-numbered `-C 1` outputs and statuses matched the
baseline, candidate, ripgrep 16.0.0, and GNU grep 3.11. The sparse corpus had
247 fixed, 346 regex, and 493 context output lines. The 50%-dense control had
12,500 fixed and regex matches and 24,999 context output lines.

| Corpus | Mode | Baseline round medians (ms) | Candidate round medians (ms) | Median-of-round change |
| --- | --- | ---: | ---: | ---: |
| Sparse | Fixed `-j4` | 176.048 / 178.113 / 191.024 | 182.081 / 193.106 / 208.964 | +8.4% |
| Sparse | Regex `-j4` | 180.758 / 184.792 / 187.337 | 186.950 / 180.802 / 188.811 | +1.2% |
| Sparse | Context `-j4` | 178.331 / 188.911 / 175.293 | 180.965 / 195.368 / 186.508 | +4.6% |
| 50%-dense | Fixed `-j4` | 179.011 / 198.714 / 199.805 | 192.673 / 197.285 / 180.415 | -3.0% |
| 50%-dense | Regex `-j4` | 180.941 / 186.045 / 200.254 | 201.205 / 188.827 / 183.471 | +1.5% |
| 50%-dense | Context `-j4` | 182.337 / 193.175 / 190.069 | 199.500 / 181.766 / 184.326 | -3.0% |

The sparse run slowed fixed and context, while dense fixed/context improvements
were mixed by round and regex remained slower. Default-thread and ignore-walk
controls also moved in both directions. Reject the candidate: the duplicate
basename scan removal has no consistent end-to-end benefit on these traversal
workloads. The source and test edits were restored; `build/gg` was rebuilt
from `2242b2a`, and `test-directory-enumeration` passed again on that source.

The sparse and dense comparisons took 670.95s and 684.24s, respectively.
Their exact benchmark scratch directories are absent. Full samples and tool
ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dirent-lengths-sparse-25k-2242b2a-20261226.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dirent-lengths-dense-25k-2242b2a-20261226.md`

### Profile-backed retest on current source (rejected; 2026-12-27)

A fresh gprofng profile of `72d87c0` used one directory with 25,000 empty
files, traversed 500 times. It collected 92 ms of CPU samples: syscalls were
35.9%, directory heap sort 27.2%, and `find_g_86` 12.0%. The length-carrying
candidate was re-tested against `72d87c0` on CPUs 8–15 with the pinned
three-round, seven-warm-sample comparison. Both 24 × 25,000-row corpora used
four threads: 50%-dense (`needle` every 2 rows, 11.4 MB) and sparse (`needle`
every 101 rows, `target-42` every 251 rows, 11.99 MB). All fixed, regex, and
line-numbered `-C 1` output and status checks passed against baseline,
candidate, ripgrep 16.0.0, and GNU grep 3.11. File-list and ignore-walk parity
also passed.

| Corpus | Fixed `-j4` | Regex `-j4` | Context `-j4` | Default listing | Ignore walk |
| --- | ---: | ---: | ---: | ---: | ---: |
| 50%-dense | -13.3% | -13.7% | -8.4% | -6.9% | -4.8% |
| Sparse | -1.4% | -2.3% | -4.6% | +9.5% | -3.5% |

Values are candidate median-of-round changes from the same-source baseline;
positive means slower. The search corpus also traverses its input directory,
but its 24-entry root is not the 25,000-entry profile shape. The dedicated
25,000-entry listing measurements changed in opposite directions and their
baseline/candidate ranges overlap in both runs. Ignore-walk ranges also
overlap. Search medians moved faster, but round-to-round drift was large and
does not isolate a traversal benefit. Reject this candidate again: the fresh
profile identifies a hot function, while these end-to-end measurements do
not establish a repeatable win. The source and characterization edits were
restored to `72d87c0`.

Full inputs, timings, and samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dirent-length-cache-retest-72d87c0-dense-20261227.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-dirent-length-cache-retest-72d87c0-sparse-20261227.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-traversal-72d87c0-repeat500-20261227.md`

## Current-source high-collision no-match comparison (2026-12-28)

Source `452530b` was measured on 24 files × 250,000 rows (113,000,001
bytes), with the false-prefix `nexdle` on all 6,000,000 rows and no true
matches. Fixed `needle`, regex `needle|target-[0-9]{2}`, and line-numbered
`-C 1` context all returned zero output lines. Exit status 1 matched across
grip/gg (single-thread, four-thread, and automatic), ripgrep 16.0.0, and GNU
grep 3.11; output bytes and statuses passed the benchmark's parity gates.

| Mode | grip/gg `-j4` median / MiB/s | ripgrep median / MiB/s | GNU grep median / MiB/s |
| --- | ---: | ---: | ---: |
| Fixed | 33.479 ms / 3,218.9 | 15.848 ms / 6,799.8 | 100.473 ms / 1,072.6 |
| Regex | 39.843 ms / 2,704.7 | 16.032 ms / 6,721.9 | 125.120 ms / 861.3 |
| Context `-C 1` | 32.348 ms / 3,331.5 | 15.858 ms / 6,795.8 | 127.444 ms / 845.6 |

Automatic grip/gg selected four threads and measured 32.288/40.238/33.663 ms
for fixed/regex/context. On this no-match collision workload, explicit four-
thread grip/gg was 2.04–2.49× slower than ripgrep and 3.0–4.0× faster than
GNU grep. The single-thread medians were 64.358/89.671/74.702 ms. No
correctness gaps appeared in these three tested modes; this is a single-host
measurement and does not cover other ripgrep features or input types.

Full samples and ranges:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-highcollision-120mb-452530b-20261228.md`.

## Dense context without line numbers (2026-12-27)

A current-source cross-tool screen used 24 files × 25,000 rows (11,401,195
bytes), with `needle` on every other row and `-C 1` context. Context line
numbers were disabled. Fixed, regex, and context output and exit status matched
byte-for-byte across grip/gg, ripgrep 16.0.0, and GNU grep 3.11: 300,000 fixed
matches, 301,195 regex matches, and 600,023 context output lines.

| Context `-C 1` | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| grip/gg `-j1` | 52.294 | 51.006–59.823 |
| grip/gg `-j4` (four workers) | 30.417 | 26.686–31.059 |
| grip/gg default (one worker) | 53.353 | 51.710–59.022 |
| ripgrep | 16.356 | 15.262–18.877 |
| GNU grep | 3.776 | 2.856–3.891 |

Explicit four-worker context was 1.72× faster than one worker on this dense
output, but still 1.86× slower than ripgrep and 8.06× slower than GNU grep.
Disabling line numbers did not close the output-path gap. The automatic
selector chose one worker for this 24-file / 11.4 MB case. The fixed and regex
controls also lagged: `-j4` medians were 17.234 ms versus 11.013 ms for ripgrep
and 3.816 ms for GNU grep on fixed search, and 19.666 ms versus 12.415 ms and
3.641 ms on regex search.

This establishes a dense-output worker-selection signal, not a source-change
result. Compare a same-size high-collision no-match control before changing the
selector; output density cannot be inferred from file count alone. The benchmark
waited 10.13s for the shared slot and ran 97.99s. Full ranges and samples are
in `/home/kyz/.local/state/codex/benchmarks/gripgrep-dense-context-no-line-numbers-120mb-20261227.md`;
the filename suffix says `120mb`, but the corpus was 11.4 MB.

## High-collision no-match context control (2026-12-27)

To control for context output density, a second current-source screen used the
same 24-file × 25,000-row shape with a near-prefix `nexxxxxx` every two rows,
no true matches, and context line numbers disabled. The corpus was 12,000,000
bytes. Fixed, regex, and context output and exit status matched across grip/gg,
ripgrep 16.0.0, and GNU grep 3.11; all three emitted zero matching/context
lines.

| Context `-C 1` | Median (ms) | Range (ms) |
| --- | ---: | ---: |
| grip/gg `-j1` | 9.725 | 9.533–10.691 |
| grip/gg `-j4` (four workers) | 14.817 | 13.874–17.005 |
| grip/gg default (one worker) | 10.029 | 9.680–11.203 |
| ripgrep | 7.912 | 7.781–9.505 |
| GNU grep | 11.712 | 10.603–12.476 |

Four workers were 1.52× slower than one on this no-output context case; the
automatic one-worker choice stayed close to `-j1`. At the same file count and
row count, the preceding 50%-dense context screen measured `-j4` 1.72× faster
than `-j1`. Fixed and regex also favored one worker here. The two controls show
that a file-count/size-only rule cannot choose the best context worker count
for both output densities. A context output-density sample is a separate
candidate; this screen makes no source change. The run waited 0s and took
2.72s. Full ranges and samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-highcollision-no-match-context-12mb-no-lines-20261227.md`.

## Automatic worker selection for dense plain context (2026-12-27)

Added output-density sampling to simple plain `-C 1` searches. The selector
samples the first two comparable files and enables the configured worker count
only when printed context reaches the existing 20% threshold and the projected
input is at least 8 MiB. A CLI regression checks the measured 24 × 25,000-row
shape and its equally sized every-other-row `nexxxxxx` no-match control. The
dense case selected four workers; the no-match case stayed at one. Both
preserved exit status and byte-for-byte output against the single-thread
baseline, ripgrep, and GNU grep. The first parity run caught one missing `--`
separator between sequentially sampled files and the first parallel file; the
parallel context queue now starts with the prior output state, and the
regression verifies all 23 separators.

Three paired rounds against `8b4a080` used 24 files × 25,000 rows, 50% `needle`
matches, 600,000 total rows, and line-number-free `-C 1` context. Output and
status parity passed for fixed, regex, and context modes in all six baseline
and candidate runs. Default context switched from one to four workers. Its
median of round medians improved from 53.735 ms to 32.556 ms (-39.4%). The
candidate default remained 1.13× slower than explicit `-j4` and 1.86× slower
than ripgrep; the output path still needs work. Default fixed changed -2.0%,
default regex +3.0%, and explicit `-j4` context -1.7% across the three-round
medians. Those controls show no consistent broad throughput change. The
benchmark waited 0s and ran 153.77s. Full measurements:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-density-auto-12mb-baseline-8b4a080-20261227.md`.

The paired no-match control used the same file and row counts with `nexxxxxx`
on every other row, 12,000,000 input bytes, and zero true matches. All output
and status comparisons passed, and default context remained at one worker. The
three-round median changes were -2.1% default fixed, -7.8% default regex,
-7.2% default context, and -4.3% ignore walking; timings varied by round, so
these are not claimed as improvements. The benchmark waited 0s and ran 108.85s.
Full measurements:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-context-density-no-match-12mb-baseline-8b4a080-20261227.md`.

## Automatic worker selection for PCRE2 multi-file search (2026-12-27)

The current gprof reports do not support another scanner or traversal change:
the apparent hot symbols either repeat rejected work or have attribution
anomalies. A distinct mode-level gap was already measured for native `-P`:
explicit four-worker search on 24 × 25,000 rows ran 2.1–2.6× faster than the
single-worker baseline. The automatic projected-work estimate was still 32 MiB,
so the same roughly 12 MB workload remained at one worker.

Added a failing CLI regression for that 24-file workload. Before the change,
output/status parity passed but the test failed because default PCRE2 selected
one worker. The projection now uses an 8 MiB estimate for active native PCRE2
matchers after the existing eight-file size sample. Other modes retain the
32 MiB estimate. The regression confirms the capped four-worker default and
byte/status parity with ripgrep and GNU grep. The internal projection test,
97-case PCRE2 API probe, helper loading checks, and CLI checks passed.

Seven alternating warm-cache samples per tool compared the published baseline
`a32e1e7` with the working candidate using the normal automatic selector, on
CPUs 8–15. The expression was `needle|target-[0-9]{2}`. Output and exit status
matched for all five PCRE2 scenarios:

| Scenario | Baseline (ms) | Candidate (ms) | Change | Candidate / ripgrep | Candidate / GNU grep |
| --- | ---: | ---: | ---: | ---: | ---: |
| No match | 73.908 | 49.585 | -32.9% | 1.66× | 1.36× |
| Sparse | 71.995 | 45.940 | -36.2% | 1.71× | 10.29× |
| Dense, 50% matches | 158.655 | 89.457 | -43.6% | 1.58× | 20.27× |
| False prefix | 75.012 | 47.608 | -36.5% | 1.60× | 1.30× |
| Repeated suffix | 72.021 | 44.816 | -37.8% | 1.52× | 1.22× |

Candidate PCRE2 throughput increased from 154.8 to 230.8 MiB/s on no-match,
158.8 to 248.9 MiB/s sparse, 68.5 to 121.5 MiB/s dense, 152.6 to 240.4 MiB/s
false-prefix, and 135.1 to 217.1 MiB/s repeated-suffix. The candidate remains
1.52–1.71× slower than ripgrep; GNU grep remains much faster on sparse and
dense input. The ordinary fixed, regex and dense-context controls showed
median-of-round changes of +2.2%, -1.5% and +1.9%, respectively, with no
material regression signal. Their report is
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-auto-threshold-dense-controls-20261227.md`.

The paired PCRE2 run waited 0s and took 113.21s, including a 100.841s baseline
build. The full PCRE2 measurements and sample ranges are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-auto-threshold-20261227.md`.

## Directory-name merge sort (rejected; 2026-12-27)

The repeat-500 traversal profile sampled `directory_names_heap_sort` at 38.4%
on a 25,000-file directory. A stable bottom-up merge sort for directories with
at least 64 entries was tested against baseline `de54466`; directories below
the threshold retained heapsort. Raw-byte ordering and CLI parity passed,
including common-prefix names, variable lengths, non-ASCII bytes, and the
512-entry fixture. All fixed, regex, and `-C 1` outputs and exit statuses also
matched the Goose baseline, ripgrep, and GNU grep.

Both pinned comparisons used 24 files × 25,000 lines (11,400,000 bytes),
`needle` every 2 rows, no `target` or synthetic false-prefix rows, `-j4`,
ripgrep `--threads 4`, GNU grep defaults, and line-numbered `-C 1` context.
Each mode had one warm-up and seven measured warm-cache samples per round;
three baseline/candidate rounds alternated on CPUs 8–15. Output was discarded
for timing after byte and exit-status parity checks. The listing fixture had
12,500 ignored and 12,500 visible names sharing the `file-` prefix; default
listing output/status and the visible path set matched. The ignore-walk
control used `--files --sort path` on that same fixture.

| Workload | Baseline median of round medians (ms) | First candidate (ms) | First change | Direct-dispatch candidate (ms) | Direct-dispatch change |
| --- | ---: | ---: | ---: | ---: | ---: |
| Default directory listing | 25.477 | 23.930 | -6.1% | 24.444 | -5.5% |
| Ignore walk | 25.477 | 25.800 | +1.3% | 25.820 | -0.2% |
| Dense fixed `-j4` | 15.936 | 17.057 | +7.0% | 16.529 | +3.4% |
| Dense regex `-j4` | 17.668 | 18.418 | +4.2% | 17.720 | +1.0% |
| Dense context `-j4` | 26.477 | 27.794 | +5.0% | 27.192 | +0.9% |
| Default fixed | 18.117 | 19.758 | +9.1% | 18.145 | +0.0% |
| Default regex | 19.456 | 20.942 | +7.6% | 21.264 | +7.4% |

Moving the threshold dispatch directly into the enumeration call site removed
the first version's default fixed and most explicit-mode slowdown, but default
regex remained 7.4% slower in the second comparison. Reject the sort change:
the 5.5–6.1% listing win does not justify the repeated default-regex
regression. The merge-sort code was removed; the raw-byte ordering test and
existing high-fanout CLI checks remain.

Full measurements and per-sample ranges:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-directory-merge-sort-dense-controls-de54466-20261227.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-directory-merge-sort-dense-controls-de54466-20261227-repeat2.md`

The targets waited 0s and ran for 201.53s and 170.75s. The first selected-CPU
screen averaged 90–97% idle; the second averaged 79–92% idle with 0.3–0.7%
iowait. Keep the result as a rejection, not a traversal performance claim.

## Directory-name prefix keys (rejected; 2026-12-27)

The repeat-500 traversal profile sampled `directory_names_heap_sort` at 38.4%
on the existing 25,000-file fixture. Ordering checks cover
common-prefix names in both a four-entry directory and a 500-plus-entry
directory. The paired listing workload uses 12,500 ignored and 12,500 visible
names sharing the `file-` prefix; Goose output and status matched its baseline,
and its visible path set matched ripgrep after byte sorting.

The first candidate stored two 64-bit prefix keys on each directory entry and
used them to skip common byte comparisons. It improved the seven-sample
default listing median from 29.537 ms to 24.908 ms (-15.7%), but the dense
search controls regressed: explicit fixed/regex/context changed +7.9%/+1.7%/
+7.4%, and automatic fixed/regex changed +1.5%/+7.2%. Ignore walking changed
-1.2%. The full measurements are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-directory-prefixkey-ba2f9c6-dense-20261227.md`.

A corrected fanout-gated candidate populated keys only for directories with
at least 64 entries. Its listing median was 25.610 ms versus 27.179 ms for the
baseline (-5.8%), but the ranges overlapped (24.429–32.009 ms candidate,
26.450–31.145 ms baseline). Dense explicit fixed/regex/context changed
-3.1%/+6.2%/+4.2%; default fixed/regex were effectively flat (-0.0%/-0.6%),
while ignore walking changed +4.5%. The full comparison is in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-directory-prefixkey-fanout64-corrected-ba2f9c6-dense-20261227.md`.

Reject both source variants: the listing gain did not survive fanout gating
with clear evidence, and the explicit regex/context controls regressed. The
original byte comparator is restored. Keep the small/large raw-byte ordering
regressions and the benchmark's default-listing parity and timing checks for a
future traversal candidate. The first two-key run took 190.84s; the corrected
fanout-gated comparison took 185.09s, both with zero slot wait. The focused
ordering test on the corrected candidate took 95.07s, also with zero wait.
Exact private benchmark scratch was removed by the scripts' exit traps. One
intermediate fanout trial was invalid because it initialized keys on every
entry and recomputed them for large directories; its results were excluded.

## UTF-mode braced hex Unicode codepoints (2026-12-29)

The PCRE2 Goose literal decoder now turns valid non-NUL Unicode scalar values
from braced `\x{...}` escapes into UTF-8 in UTF mode. NUL, malformed,
surrogate, out-of-range, and non-UTF forms retain the native-helper fallback.
The API regression failed first on a two-byte scalar. The final API probe passed
204 semantic cases, the internal suite passed, and CLI parity passed 68 literal
cases with 32 fallback cases. The 386-case upstream PCRE2 integration and its
32-bit overflow case passed.

On five pinned 24-file × 25,000-row inputs, seven samples per tool passed byte
and exit-status parity. Against the prior `057bb9d` source, the Goose candidate
was 23–52% faster. It remains 1.23–1.82× slower than ripgrep, and substantially
slower than GNU grep for sparse and dense output. The selected cores were
moderately loaded, and only medians were retained; treat this as a screening
result. Full setup and results:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-unicode-hex-codepoints-20261229.md`.

## Current high-collision CPU profiles (2026-12-29)

Fresh gprofng profiles of published source `2827beb` used 24 files × 250,000
rows (113,000,001 bytes), with false-prefix `nexdle` on every row, one search
thread, and 200 repeated file-path arguments. The fixed profile sampled 0.110
seconds of CPU: `read` 39.1%, the fused AVX2 pair/NUL scanner 28.2%, and
`gs_memeq` 12.7%. Regex sampled 0.178 seconds: `regex_find_end` 37.6%, `read`
30.9%, and `gs_scan_pair` 22.5%. Context sampled 0.121 seconds: `read` 35.5%,
the fused fixed/newline scanner 33.1%, and an unresolved libc static symbol
26.5%.

These are the same read and scanner paths seen in the 2026-12-27 profile; the
new sample does not identify a distinct optimization candidate. The native
PCRE2 workload was profiled separately with 60 repeats: `pcre2_match_8` used
22.2% exclusive and 55.4% inclusive CPU, with another 20.6% exclusive in the
PCRE2 library. This is the existing native-regex path, not a new Goose parser
hotspot. Keep the broad throughput item open until a new workload or profile
supports a different candidate.

The 200-repeat gprofng PCRE2 attempt failed to execute its companion helper
during the 4,800-argument run; the cause is unresolved. The isolated
60-repeat profile completed. The earlier 20-repeat fixed/regex/context screen
had too few samples and is not used for conclusions. Detailed reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-multimode-120mb-repeat200-20261229.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-pcre2-120mb-repeat60-20261229.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-multimode-120mb-20261229.md` (low-sample screen, inconclusive for fixed/regex/context)

## Late digit mismatch in regex counts (2026-12-29)

The pattern `needle|target-[0-9]{2}` rejects `target-4x` on the second digit.
Controls substitute `xxxxxx-4x` at the same positions. Each pair has identical
byte size and match positions. Sparse inputs have 12,582,180 bytes and 8,307
regex matches. Dense inputs have 11,700,000 bytes and 301,195 matches.
Sorted output matched byte for byte and exit status was zero across gg
(8faae0f), ripgrep 16.0.0 and GNU grep 3.11 for fixed, regex, context and both
count modes. Sorting removes file ordering differences.

Use `make benchmark-pinned` with `BENCH_CPUS=9 BENCH_THREADS=1 BENCH_RIPGREP_THREADS=1
BENCH_COUNT_ONLY=1 BENCH_SINK=file BENCH_NEAR_PREFIX_EVERY=1` and a separate
`BENCH_REPORT` per run. Set `BENCH_NEAR_PREFIX_TEXT` as above and
`BENCH_NEEDLE_EVERY` to 101 or 2. Keep 24 files × 25,000 rows and target-42
every 251 rows. Warmups and timings overwrite one regular file in private
scratch. Exclude preliminary null runs because output suppression can change
the amount of work performed. Each cell gives median ms / MiB/s from seven
samples using the first explicit single-thread series for gg.

| Input | Mode | gg | rg | GNU grep |
| --- | --- | ---: | ---: | ---: |
| sparse-control | Regex | 10.216 / 1174.5 | 9.380 / 1279.2 | 6.999 / 1714.5 |
| sparse-control | Count-only regex | 9.927 / 1208.7 | 8.271 / 1450.7 | 5.855 / 2049.3 |
| sparse | Regex | 20.770 / 577.7 | 30.287 / 396.2 | 22.364 / 536.5 |
| sparse | Count-only regex | 20.675 / 580.4 | 29.110 / 412.2 | 20.776 / 577.6 |
| dense-control | Regex | 54.530 / 204.6 | 82.597 / 135.1 | 67.270 / 165.9 |
| dense-control | Count-only regex | 22.536 / 495.1 | 28.854 / 386.7 | 19.860 / 561.8 |
| dense | Regex | 57.585 / 193.8 | 85.936 / 129.8 | 74.349 / 150.1 |
| dense | Count-only regex | 27.402 / 407.2 | 39.264 / 284.2 | 26.157 / 426.6 |

gg regex count median in ms, one block per rounded millisecond

```text
sparse-control   ██████████ 9.927
sparse           █████████████████████ 20.675
dense-control    ███████████████████████ 22.536
dense            ███████████████████████████ 27.402
```

Sparse near misses doubled gg count time while full output cost nearly the
same as counting. Investigate rejection of the second digit before optimizing
printing. The smaller dense difference needs confirmation on a quieter host.
This measures input sensitivity with an unchanged search binary. No search
optimization was accepted.

### Where the near misses cost time (2026-12-29)

On the sparse corpus above, compare a first-digit miss (`target-xx`) with
the second-digit miss and the equal-width unrelated control. Use
`make profile-search-gprofng PROFILE_CPUS=9 PROFILE_MODES="regex regex-count"
PROFILE_INPUT_REPEATS=600 PROFILE_NEAR_PREFIX_EVERY=1` with
`PROFILE_NEAR_PREFIX_TEXT` set to each token and distinct `PROFILE_REPORT` paths.
Each run passes the same 24 files 600 times to one worker. All three inputs
have 591,693 filler rows in 12,582,180 bytes. The profiler changes were local
on ac2c198. Search code and binaries were unchanged from the preceding screen.

Exclusive gprofng samples in regex_find_end, in sampled ms / total sampled ms

| Filler | Full regex | Regex count |
| --- | ---: | ---: |
| xxxxxx-4x | 0 / 37 | 0 / 30 |
| target-xx | 52 / 95 | 45 / 87 |
| target-4x | 58 / 105 | 55 / 94 |

Zero means no exclusive samples in a short profile. Both near misses spend
over half their samples in forward regex matching. The profile includes
inlined code and cannot isolate a particular transition. In both count
profiles the pair scanner alone took another 13 sampled ms.

The new first-digit case passed sorted byte and status parity (exit 0)
across all three tools for fixed, regex, context and both counts. Using
the same seven-run regular-file method as above, the medians were

| Mode | gg ms / MiB/s | rg ms / MiB/s | GNU grep ms / MiB/s |
| --- | ---: | ---: | ---: |
| Regex | 21.158 / 567.1 | 27.417 / 437.7 | 24.495 / 489.9 |
| Regex count | 19.725 / 608.3 | 25.520 / 470.2 | 19.833 / 605.0 |

The two near-miss ranges overlap for both modes. A second-digit-specific
change lacks support. Investigate how the prefix filter admits candidates
before changing the matcher. Reuse the dense and sparse controls above
for any future candidate.

## Guarded shared-byte scan (2026-12-29)

Against `40b1b6c`, test the same pattern and corpus above with two near
misses and two controls. At distance four from the last byte, both branches
require `e`. Scan for this byte paired with a possible ending, then verify
the whole branch. This ordering works for selecting lines and counting them.
It does not establish the leftmost match on a line.

Reject the unconditional version. On sparse `eeeeeeeee` count it took
35.709 ms versus 10.698 ms. Require two numeric-branch prefixes in the
first KiB of a chunk and fall back to the normal matcher after eight false
pairs. The tests cover restart, both branches and an unterminated last line.

Use the corpus generator above, CPU 9, one worker and explicit file arguments
in numeric order. Before each series compare raw stdout and status across
both builds, rg 16 and GNU grep 3.11 with extended regex. All 16 cases
matched exactly with status 0 for both sinks. Alternate baseline first and
candidate first for 16 pairs per case. Each timed process writes its full
output to a fresh memory file or a truncated regular file. Include startup,
exclude reading back the result. Medians below run from baseline to candidate.
Disk timings include large stalls, especially in sparse near-miss cases.

| Density | Filler | Output | Memory ms | Memory MiB/s | Disk ms |
| --- | --- | --- | ---: | ---: | ---: |
| Sparse | target-4x | lines | 24.076 → 12.398 | 498 → 968 | 67.323 → 13.344 |
| Sparse | target-4x | count | 20.247 → 9.833 | 593 → 1220 | 76.818 → 68.781 |
| Sparse | target-xx | lines | 19.591 → 10.345 | 612 → 1160 | 62.912 → 54.794 |
| Sparse | target-xx | count | 19.868 → 10.01 | 604 → 1199 | 150.628 → 65.94 |
| Sparse | xxxxxx-4x | lines | 10.133 → 9.469 | 1184 → 1267 | 11.137 → 9.839 |
| Sparse | xxxxxx-4x | count | 9.422 → 8.977 | 1274 → 1337 | 8.035 → 8.162 |
| Sparse | eeeeeeeee | lines | 9.773 → 9.706 | 1228 → 1236 | 11.015 → 10.876 |
| Sparse | eeeeeeeee | count | 9.732 → 8.953 | 1233 → 1340 | 9.1 → 8.903 |
| Dense | target-4x | lines | 43.48 → 34.517 | 257 → 323 | 41.36 → 32.875 |
| Dense | target-4x | count | 26.615 → 16.417 | 419 → 680 | 24.838 → 14.879 |
| Dense | target-xx | lines | 38.496 → 29.338 | 290 → 380 | 39.799 → 29.958 |
| Dense | target-xx | count | 23.834 → 14.315 | 468 → 779 | 24.228 → 15.173 |
| Dense | xxxxxx-4x | lines | 38.935 → 39.5 | 287 → 282 | 34.581 → 34.603 |
| Dense | xxxxxx-4x | count | 19.439 → 19.216 | 574 → 581 | 18.264 → 18.338 |
| Dense | eeeeeeeee | lines | 40.659 → 39.75 | 274 → 281 | 36.307 → 37.01 |
| Dense | eeeeeeeee | count | 18.908 → 18.65 | 590 → 598 | 19.811 → 18.827 |

Memory throughput relative to baseline, one block per 0.1×, rounded

```text
sparse target-4x lines ███████████████████ 1.94×
sparse target-4x count █████████████████████ 2.06×
sparse target-xx lines ███████████████████ 1.89×
sparse target-xx count ████████████████████ 1.98×
dense  target-4x lines █████████████ 1.26×
dense  target-4x count ████████████████ 1.62×
dense  target-xx lines █████████████ 1.31×
dense  target-xx count █████████████████ 1.66×
```

Keep the guarded scan for the repeatable gains on both near misses.
The dense unrelated line control needs monitoring. In 64 additional memory
pairs its medians were 34.481 → 35.268 ms (+2.3%), but the candidate won
35 pairs and the regular-file series split 8–8. These results cannot rule
out a small regression. No speedup claim for unrelated text or other modes.

## Bottom-up directory heap extraction (2026-12-29)

The traversal profiles above put 27–38% of samples in directory heap sort.
Keep heap construction unchanged. During extraction, promote the larger
child down to a leaf, then insert the displaced entry up that path. This
saves repeated comparisons of shared name prefixes without allocating keys.

Compared with `c3d14e2`, default listing went from 28.025 to 25.855 ms
(7.7% lower median wall time). Across matched pairs the median reduction
was 4.4%. Explicit path sorting bypasses this heap and showed no clear gain.

Use the ignore fixture from `scripts/benchmark-compare.sh` with 12,500
visible and 12,500 ignored files. Run `--files data` with default ordering,
`--no-ignore` (all), or `--sort path` (sorted). Both builds returned
identical bytes in all three cases. For rg, compare sorted records when
ordering is unspecified and raw bytes for explicit path sorting.

Generate 24 × 25,000 rows with `scripts/profile_search_corpus.awk`, global
row numbering, target every 251 and needle every 101 (sparse, 11,990,487
bytes) or 2 (dense, 11,401,195 bytes). Pass all files in numeric order.
Use `-F needle`, `needle|target-[0-9]{2}`, and `-n -C 1 -F needle`.
Both builds, rg and GNU grep agreed on stdout and exit 0. Compare raw bytes
for one worker and byte-sorted lines for parallel or automatic file order.

Pin single-worker runs to CPU 9. Four and auto use the dense corpus on
CPUs 8–15. Alternate baseline and candidate first, writing complete stdout
to a fresh memory file per process. Include startup. Use 32 warm pairs,
adding 64 for four-worker fixed and context to check possible slowdowns.
Rates use thousands of input entries/s for walks and MiB/s for searches.
The last column uses the median of within-pair elapsed-time changes.

| Group | Mode | Median ms | Rate | Candidate wins | Paired change |
| --- | --- | ---: | ---: | ---: | ---: |
| walk | default | 28.025 → 25.855 | 892 → 967 | 23/32 | -4.4% |
| walk | all | 22.563 → 21.720 | 1108 → 1151 | 26/32 | -3.9% |
| walk | sorted | 28.297 → 28.062 | 883 → 891 | 17/32 | -1.0% |
| sparse | fixed | 7.378 → 7.204 | 1550 → 1587 | 16/32 | 0.1% |
| sparse | regex | 9.851 → 9.665 | 1161 → 1183 | 20/32 | -1.3% |
| sparse | context | 10.108 → 10.008 | 1131 → 1143 | 17/32 | -1.3% |
| dense | fixed | 28.505 → 26.695 | 381 → 407 | 20/32 | -2.4% |
| dense | regex | 34.895 → 32.617 | 312 → 333 | 24/32 | -4.1% |
| dense | context | 66.784 → 65.734 | 163 → 165 | 18/32 | -0.5% |
| four | fixed | 21.946 → 22.302 | 495 → 488 | 46/96 | 0.2% |
| four | regex | 22.741 → 22.699 | 478 → 479 | 17/32 | -0.7% |
| four | context | 33.782 → 33.834 | 322 → 321 | 42/96 | 1.2% |
| auto | fixed | 30.246 → 29.564 | 359 → 368 | 18/32 | -2.0% |
| auto | regex | 36.452 → 35.730 | 298 → 304 | 17/32 | -1.8% |
| auto | context | 75.031 → 71.400 | 145 → 152 | 20/32 | -4.2% |

Traversal rate in thousands of entries per second (one block ≈ 50)

```text
default  baseline  ██████████████████ 892
default  candidate ███████████████████ 967
all      baseline  ██████████████████████ 1108
all      candidate ███████████████████████ 1151
sorted   baseline  ██████████████████ 883
sorted   candidate ██████████████████ 891
```

The four-worker controls remain noisy. For fixed and context, the 38th
through 59th ordered paired changes out of 96 span −2.06% to +1.94% and
−0.76% to +2.67% respectively. Small slowdowns remain possible. Explicit
file arguments do not exercise directory sorting. Claim gains only for
the two listing workloads that use the directory heap.

## ASCII case-insensitive fixed search (2026-12-29)

Compared with `5630564`, skip impossible starts in plain `-F -i` line and
count searches using two byte sets that include both ASCII cases. Keep
the existing skip table to verify the complete pattern. After a false
pair, use the table alone for the rest of the chunk. One-byte patterns
and context searches keep their existing matching paths.

Reject the earlier trial in the shared matcher. A randomized follow-up
of 72 pairs showed 2.2% higher paired elapsed time on dense context and
2.3% higher on collisions. The narrower version below avoids both losses.

Use CPU 9 and one worker with 24 ordered files of 25,000 lines each.
Format global rows from 1 as `row-%06d %s` plus LF. Use haystack as
filler and needle every 101 rows (sparse), every two (dense) or never
(miss). Mixed uses NeEdLe every 101 rows. False uses nEeDlX with NEEDLE
every 101 rows. Collision contains dldldlne only. Fold uses `-F -i needle`,
count uses `-F -i -H -c NeEdLe`, exact uses `-F needle`, regex uses
`nee[d]le` and context uses `-n -F -C 1 needle`.

All single-worker checks matched raw stdout and status with the baseline,
rg and GNU grep, including status 1 for misses. Alternate order for 24
pairs. Add 72 randomized pairs interleaved with baseline self-comparisons
for dense regex, dense context and collision. Write all output to fresh
memory files and include process startup. Rates use median wall time.
The last column is the median within-pair elapsed change.

| Input bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-fold | 19.733 → 10.494 | 579 → 1090 | 24/24 | -47.6% |
| 11988120 | sparse-exact | 9.393 → 8.219 | 1217 → 1391 | 12/24 | 0.9% |
| 11988120 | sparse-count | 17.054 → 8.192 | 670 → 1396 | 24/24 | -52.5% |
| 11988120 | sparse-regex | 8.350 → 8.024 | 1369 → 1425 | 17/24 | -4.1% |
| 11988120 | sparse-context | 10.587 → 10.497 | 1080 → 1089 | 14/24 | -2.0% |
| 11400000 | dense-fold | 33.061 → 27.241 | 329 → 399 | 23/24 | -16.4% |
| 11400000 | dense-exact | 25.865 → 25.809 | 420 → 421 | 13/24 | -2.3% |
| 11400000 | dense-count | 19.007 → 14.000 | 572 → 777 | 24/24 | -25.9% |
| 11400000 | dense-regex | 28.338 → 28.361 | 384 → 383 | 43/96 | 0.4% |
| 11400000 | dense-context | 56.197 → 56.994 | 193 → 191 | 50/96 | -0.1% |
| 12000000 | miss-fold | 13.937 → 5.875 | 821 → 1948 | 24/24 | -57.9% |
| 12000000 | miss-exact | 4.816 → 4.758 | 2376 → 2405 | 15/24 | -3.1% |
| 11988120 | mixed-fold | 14.320 → 6.083 | 798 → 1879 | 24/24 | -57.2% |
| 10800000 | false-fold | 13.615 → 13.532 | 757 → 761 | 17/24 | -1.4% |
| 12000000 | collision-fold | 19.319 → 18.446 | 592 → 620 | 88/96 | -4.2% |

Dense input on CPUs 8–15, four workers or automatic selection. The regex
control uses `needle|target-[0-9]{2}`. Compare sorted output lines to
normalize parallel file order. Use 32 pairs plus 64 more for four-worker
regex and context. All parity checks passed.

| Workers | Case | Median ms | MiB/s | Wins | Paired change |
| --- | --- | ---: | ---: | ---: | ---: |
| four | fold | 19.639 → 18.166 | 554 → 598 | 27/32 | -7.6% |
| four | regex | 19.344 → 19.064 | 562 → 570 | 44/96 | 0.9% |
| four | context | 31.902 → 31.131 | 341 → 349 | 53/96 | -1.5% |
| auto | fold | 32.651 → 27.538 | 333 → 395 | 32/32 | -16.5% |
| auto | regex | 37.887 → 37.357 | 287 → 291 | 18/32 | -1.8% |
| auto | context | 67.000 → 65.159 | 162 → 167 | 19/32 | -1.5% |

Folded throughput relative to baseline (one block ≈ 0.1×)

```text
sparse-fold     ███████████████████ 1.88×
dense-fold      ████████████ 1.21×
miss-fold       ████████████████████████ 2.37×
mixed-fold      ████████████████████████ 2.35×
false-fold      ██████████ 1.01×
collision-fold  ██████████ 1.05×
```

The largest gains were on sparse and absent matches. Four-worker regex
was mixed (44 wins in 96, +0.9% paired). Small changes in unrelated
modes remain uncertain. These tests cover ASCII case folding only.

## Fixed-string record offsets (2026-12-29)

Against c6a9e77, use the existing sparse scan for plain fixed-string
byte offsets. A line starts at the chunk's absolute byte position plus
its local record start. Numbered output still needs the skipped line
count. Regex dispatch is unchanged.

Use CPU 9, one worker, 24 ordered files of 25,000 lines each. Each
line is "row-%06d %s" plus LF, global index 1 through 600,000, haystack
unless replaced by needle every 101st (sparse) or second (dense) row.
Miss has no hits. Mixed uses NeEdLe every 101st line, false uses NEEDLE
every 101st among nEeDlX, collision uses only dldldlne. Search needle
with -F, adding -b for offset and -i for fold. Exact means -F alone.
Regex uses nee[d]le and context uses -n -F -C 1.

Check raw stdout and status (1 for miss and collision, otherwise 0)
against rg 16.0.0 and GNU grep 3.11 before timing each case. Time
whole processes writing to fresh memory files. Alternate order over
24 warm pairs. Wins and median paired wall-time changes compare the
candidate with c6a9e77. Negative changes mean faster. For sparse-exact,
dense-fold and dense-regex, pool 72 more randomized pairs interleaved
with 72 baseline-only pairs per case. Those controls moved +0.5%,
+0.4% and +0.9% respectively, comparable to the small pooled changes.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-offset | 10.737 → 6.339 | 1065 → 1803 | 24/24 | -41.3% |
| 11988120 | sparse-fold-offset | 18.232 → 6.509 | 627 → 1757 | 24/24 | -64.6% |
| 11988120 | sparse-exact | 6.466 → 6.511 | 1768 → 1756 | 45/96 | 0.6% |
| 11988120 | sparse-fold | 5.959 → 5.954 | 1919 → 1920 | 13/24 | -0.1% |
| 11988120 | sparse-regex | 6.182 → 6.082 | 1849 → 1880 | 14/24 | -2.0% |
| 11988120 | sparse-context | 7.009 → 7.001 | 1631 → 1633 | 14/24 | -0.1% |
| 11400000 | dense-offset | 29.225 → 27.675 | 372 → 393 | 22/24 | -6.0% |
| 11400000 | dense-fold-offset | 34.214 → 28.286 | 318 → 384 | 22/24 | -16.9% |
| 11400000 | dense-exact | 23.574 → 23.475 | 461 → 463 | 15/24 | -0.4% |
| 11400000 | dense-fold | 26.051 → 26.275 | 417 → 414 | 43/96 | 0.4% |
| 11400000 | dense-regex | 28.650 → 28.498 | 379 → 381 | 42/96 | 0.6% |
| 11400000 | dense-context | 56.159 → 56.132 | 194 → 194 | 11/24 | 0.0% |
| 12000000 | miss-offset | 9.343 → 5.313 | 1225 → 2154 | 24/24 | -44.7% |
| 12000000 | miss-fold-offset | 18.642 → 6.820 | 614 → 1678 | 24/24 | -63.3% |
| 12000000 | miss-exact | 5.401 → 5.142 | 2119 → 2226 | 14/24 | -3.2% |
| 11988120 | mixed-fold-offset | 18.580 → 7.166 | 615 → 1595 | 24/24 | -61.8% |
| 10800000 | false-fold-offset | 17.900 → 14.142 | 575 → 728 | 24/24 | -20.0% |
| 12000000 | collision-offset | 18.858 → 5.900 | 607 → 1940 | 24/24 | -68.0% |
| 12000000 | collision-fold-offset | 22.597 → 18.410 | 506 → 622 | 24/24 | -18.7% |

Offset throughput in MiB/s, with the reference tools measured in
24 alternating pairs after the corresponding gg pairs each round.

| Case | Old gg | New gg | rg | GNU grep |
| --- | ---: | ---: | ---: | ---: |
| sparse-offset | 1065 | 1803 | 2204 | 2662 |
| sparse-fold-offset | 627 | 1757 | 1971 | 2196 |
| dense-offset | 372 | 393 | 248 | 250 |
| dense-fold-offset | 318 | 384 | 186 | 257 |
| miss-offset | 1225 | 2154 | 2949 | 3969 |
| miss-fold-offset | 614 | 1678 | 2161 | 2415 |
| mixed-fold-offset | 615 | 1595 | 1784 | 2071 |
| false-fold-offset | 575 | 728 | 430 | 1197 |
| collision-offset | 607 | 1940 | 2081 | 1298 |
| collision-fold-offset | 506 | 622 | 2157 | 1219 |

Offset throughput relative to c6a9e77 (one block ≈ 0.1×)

```text
sparse-offset          █████████████████ 1.69×
sparse-fold-offset     ████████████████████████████ 2.80×
dense-offset           ███████████ 1.06×
dense-fold-offset      ████████████ 1.21×
miss-offset            ██████████████████ 1.76×
miss-fold-offset       ███████████████████████████ 2.73×
mixed-fold-offset      ██████████████████████████ 2.59×
false-fold-offset      █████████████ 1.27×
collision-offset       ████████████████████████████████ 3.20×
collision-fold-offset  ████████████ 1.23×
```

Dense controls on CPUs 8–15, 32 pairs with four or automatic workers.
Use needle|target-[0-9]{2} for regex. Compare status and sorted lines
including delimiters to allow parallel file ordering.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11400000 | four-offset | 17.184 → 16.781 | 633 → 648 | 19/32 | -2.0% |
| 11400000 | four-fold-offset | 18.681 → 17.149 | 582 → 634 | 28/32 | -8.3% |
| 11400000 | four-regex | 19.527 → 19.775 | 557 → 550 | 17/32 | -0.3% |
| 11400000 | four-context | 27.817 → 26.874 | 391 → 405 | 21/32 | -3.2% |
| 11400000 | auto-offset | 29.398 → 27.765 | 370 → 392 | 30/32 | -5.7% |
| 11400000 | auto-fold-offset | 36.867 → 30.509 | 295 → 356 | 31/32 | -17.2% |
| 11400000 | auto-regex | 29.932 → 30.309 | 363 → 359 | 14/32 | 0.7% |
| 11400000 | auto-context | 59.482 → 59.536 | 183 → 183 | 17/32 | -0.2% |

All offset cases improved over c6a9e77. Dense offsets beat both
references here. Sparse offsets still trail both, and folded collision
search remains particularly slow. Sub-percent changes on unrelated
controls are inconclusive.

## Regex record offsets with repeated prefixes (2026-12-29)

Compared with 313fac2, let plain regex -b use the existing end-aligned
filter when the numeric branch prefix appears twice in the first KiB.
The reported position is the record start. Keep line numbers, match
positions and context on their existing paths.

Use the preceding 24-file generator on CPU 9. Search
`needle|target-[0-9]{2}` with GNU grep -E and the default rg and gg
engines. Offset adds -b. Class uses `nee[dx]le` instead. Fixed uses
-F -b needle and context uses -n -C 1 with the alternation.
Sparse, dense and miss are unchanged. Digits and frequent replace
needle with target-42 in sparse and dense respectively. Near and false
replace haystack with target-xx in sparse and miss. Fallback uses
target-xxeeeeeeeeeeee in place of haystack on sparse input.

Require identical stdout bytes and status (1 for false and miss, 0
otherwise) before timing. Measure whole processes writing to memory
files in 24 alternating warm pairs. Wins and median paired changes
compare gg with 313fac2, negative is faster. Rows with 96 pairs pool
72 additional randomized pairs interleaved with 72 baseline-only
pairs each. The latter shifted by −0.1% to +1.3%.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-regex-offset | 7.638 → 7.254 | 1497 → 1576 | 19/24 | -5.4% |
| 11988120 | sparse-regex | 6.741 → 6.574 | 1696 → 1739 | 16/24 | -1.2% |
| 11988120 | sparse-class-offset | 7.409 → 7.103 | 1543 → 1610 | 13/24 | -1.1% |
| 11988120 | sparse-fixed | 6.735 → 6.628 | 1697 → 1725 | 12/24 | 0.0% |
| 11988120 | sparse-context | 9.592 → 9.633 | 1192 → 1187 | 14/24 | -1.7% |
| 11400000 | dense-regex-offset | 38.497 → 38.558 | 282 → 282 | 50/96 | -0.1% |
| 11400000 | dense-regex | 31.694 → 31.584 | 343 → 344 | 51/96 | -0.5% |
| 11400000 | dense-class-offset | 35.773 → 35.343 | 304 → 308 | 57/96 | -1.2% |
| 11400000 | dense-fixed | 27.928 → 27.111 | 389 → 401 | 18/24 | -2.1% |
| 11400000 | dense-context | 72.471 → 70.964 | 150 → 153 | 14/24 | -1.0% |
| 12000000 | miss-regex-offset | 6.938 → 6.678 | 1649 → 1714 | 15/24 | -2.4% |
| 12000000 | miss-regex | 6.875 → 7.010 | 1665 → 1633 | 43/96 | 1.3% |
| 12000000 | miss-class-offset | 6.251 → 6.198 | 1831 → 1846 | 13/24 | -1.6% |
| 12582180 | near-regex-offset | 15.693 → 8.051 | 765 → 1490 | 24/24 | -47.6% |
| 12582180 | near-regex | 7.201 → 6.935 | 1666 → 1730 | 18/24 | -2.3% |
| 12005940 | digits-regex-offset | 7.649 → 7.434 | 1497 → 1540 | 15/24 | -1.8% |
| 12005940 | digits-regex | 6.692 → 6.766 | 1711 → 1692 | 13/24 | -0.3% |
| 12300000 | frequent-regex-offset | 37.887 → 28.770 | 310 → 408 | 23/24 | -24.0% |
| 12300000 | frequent-regex | 25.466 → 25.136 | 461 → 467 | 15/24 | -1.4% |
| 12600000 | false-regex-offset | 14.672 → 7.554 | 819 → 1591 | 24/24 | -49.9% |
| 12600000 | false-regex | 8.414 → 8.090 | 1428 → 1485 | 15/24 | -3.5% |
| 19710900 | fallback-regex-offset | 18.750 → 18.089 | 1003 → 1039 | 17/24 | -2.5% |
| 19710900 | fallback-regex | 17.832 → 17.552 | 1054 → 1071 | 13/24 | -0.1% |

Offset throughput in MiB/s for the initial 24 rounds only. Each
round timed both gg builds followed by the two reference tools.

| Case | Old gg | New gg | rg | GNU grep |
| --- | ---: | ---: | ---: | ---: |
| sparse-regex-offset | 1497 | 1576 | 1816 | 2580 |
| sparse-class-offset | 1543 | 1610 | 1894 | 2603 |
| dense-regex-offset | 309 | 305 | 190 | 218 |
| dense-class-offset | 309 | 310 | 215 | 206 |
| miss-regex-offset | 1649 | 1714 | 2258 | 3411 |
| miss-class-offset | 1831 | 1846 | 2472 | 3702 |
| near-regex-offset | 765 | 1490 | 541 | 712 |
| digits-regex-offset | 1497 | 1540 | 1810 | 2544 |
| frequent-regex-offset | 310 | 408 | 208 | 229 |
| false-regex-offset | 819 | 1591 | 577 | 788 |
| fallback-regex-offset | 1003 | 1039 | 765 | 749 |

Offset throughput relative to 313fac2 (one block ≈ 0.1×)

```text
sparse-regex-offset    ███████████ 1.05×
sparse-class-offset    ██████████ 1.04×
dense-regex-offset     ██████████ 1.00×
dense-class-offset     ██████████ 1.01×
miss-regex-offset      ██████████ 1.04×
miss-class-offset      ██████████ 1.01×
near-regex-offset      ███████████████████ 1.95×
digits-regex-offset    ██████████ 1.03×
frequent-regex-offset  █████████████ 1.32×
false-regex-offset     ███████████████████ 1.94×
fallback-regex-offset  ██████████ 1.04×
```

Near and frequent controls on CPUs 8–15, 32 pairs with four or automatic workers.
Compare status and sorted lines
including delimiters to allow parallel file ordering.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 12582180 | four-near-offset | 16.054 → 14.097 | 747 → 851 | 30/32 | -13.4% |
| 12582180 | four-near-context | 15.250 → 15.136 | 787 → 793 | 14/32 | 0.2% |
| 12582180 | auto-near-offset | 17.619 → 9.272 | 681 → 1294 | 32/32 | -47.8% |
| 12582180 | auto-near-context | 18.615 → 18.123 | 645 → 662 | 21/32 | -3.3% |
| 12300000 | four-frequent-offset | 26.534 → 23.759 | 442 → 494 | 31/32 | -12.7% |
| 12300000 | four-frequent-context | 37.291 → 36.884 | 315 → 318 | 17/32 | -0.3% |
| 12300000 | auto-frequent-offset | 48.217 → 35.337 | 243 → 332 | 31/32 | -23.8% |
| 12300000 | auto-frequent-context | 79.857 → 79.996 | 147 → 147 | 21/32 | -3.7% |

The near and false cases nearly doubled throughput. Frequent numeric
matches improved too. Sparse and miss offsets still trail both tools.
Plain miss without offsets moved +1.3% in paired time. The central
order statistics (38th and 59th of 96, −0.9% to +4.2%) span zero,
so a small regression there cannot be ruled out.

## Fixed strings in NUL-delimited records (2026-12-29)

Compare against 13d9b43, which already terminates --null-data counts
with NUL like ripgrep. GNU grep terminates counts with LF, so check
those separately against ripgrep and exclude counts from timing.

Use CPU 9, one worker, 24 ordered files of 25,000 records each.
Write "row-%06d %s" followed by NUL, indices 1 through 600,000.
Replace haystack with needle every 101st record (sparse), every second
record (dense), or never (miss). Mixed uses NeEdLe every 101st record,
false uses NEEDLE every 101st among nEeDlX, collision uses dldldlne
throughout. Search needle with --null-data -F, adding -i for fold
and -b for offset. Check stdout byte for byte and exit status against
rg 16 and GNU grep 3.11 before timing (1 for miss and collision, 0
otherwise). Time whole processes writing to fresh memory files over
24 warm rounds, alternating the two gg builds and then the two
references. Negative paired wall-time changes mean faster.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-fold | 20.029 → 6.913 | 571 → 1654 | 24/24 | -66.1% |
| 11988120 | sparse-exact | 10.294 → 6.353 | 1111 → 1800 | 24/24 | -39.0% |
| 11988120 | sparse-offset | 10.458 → 5.862 | 1093 → 1950 | 24/24 | -41.9% |
| 11988120 | sparse-fold-offset | 19.056 → 6.326 | 600 → 1807 | 24/24 | -67.5% |
| 11400000 | dense-fold | 34.588 → 28.972 | 314 → 375 | 23/24 | -17.9% |
| 11400000 | dense-exact | 25.865 → 24.391 | 420 → 446 | 20/24 | -6.6% |
| 11400000 | dense-offset | 28.633 → 26.814 | 380 → 405 | 21/24 | -6.1% |
| 11400000 | dense-fold-offset | 34.179 → 27.675 | 318 → 393 | 24/24 | -18.6% |
| 12000000 | miss-fold | 16.684 → 5.175 | 686 → 2211 | 24/24 | -69.3% |
| 12000000 | miss-exact | 8.141 → 4.589 | 1406 → 2494 | 24/24 | -43.1% |
| 11988120 | mixed-fold | 17.405 → 5.869 | 657 → 1948 | 24/24 | -66.2% |
| 10800000 | false-fold | 15.907 → 12.351 | 647 → 834 | 24/24 | -22.2% |
| 12000000 | collision-fold | 21.179 → 18.362 | 540 → 623 | 24/24 | -12.5% |
| 12000000 | collision-exact | 18.579 → 14.351 | 616 → 797 | 23/24 | -23.6% |

| MiB/s | Old gg | New gg | rg | GNU grep |
| --- | ---: | ---: | ---: | ---: |
| sparse-fold | 571 | 1654 | 1935 | 2245 |
| sparse-exact | 1111 | 1800 | 2491 | 3318 |
| sparse-offset | 1093 | 1950 | 2298 | 2975 |
| sparse-fold-offset | 600 | 1807 | 1988 | 2292 |
| dense-fold | 314 | 375 | 209 | 388 |
| dense-exact | 420 | 446 | 343 | 436 |
| dense-offset | 380 | 405 | 250 | 253 |
| dense-fold-offset | 318 | 393 | 186 | 256 |
| miss-fold | 686 | 2211 | 2850 | 3398 |
| miss-exact | 1406 | 2494 | 3726 | 5388 |
| mixed-fold | 657 | 1948 | 2245 | 2674 |
| false-fold | 647 | 834 | 465 | 1510 |
| collision-fold | 540 | 623 | 2712 | 1379 |
| collision-exact | 616 | 797 | 2324 | 1401 |

Throughput relative to 13d9b43 (one block ≈ 0.1×)

```text
sparse-fold          █████████████████████████████ 2.90×
sparse-exact         ████████████████ 1.62×
sparse-offset        ██████████████████ 1.78×
sparse-fold-offset   ██████████████████████████████ 3.01×
dense-fold           ████████████ 1.19×
dense-exact          ███████████ 1.06×
dense-offset         ███████████ 1.07×
dense-fold-offset    ████████████ 1.24×
miss-fold            ████████████████████████████████ 3.22×
miss-exact           ██████████████████ 1.77×
mixed-fold           ██████████████████████████████ 2.97×
false-fold           █████████████ 1.29×
collision-fold       ████████████ 1.15×
collision-exact      █████████████ 1.29×
```

All 14 cases improved. Sparse and collision searches still trail
both references. Dense exact and offset searches beat both here.

### Newline controls

Use the same sparse and dense inputs with LF. Regex uses nee[dx]le,
context adds -n -C 1, pcre uses -P needle with identical companion
helpers, walk searches the directory recursively with -F needle.
Compare sorted lines including delimiters only for walk to allow file
ordering. For the two 96-pair rows, add 72 randomized pairs interleaved
with baseline-only pairs (sparse fold +1.4%, dense regex context −1.0%).

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-exact | 6.340 → 6.247 | 1803 → 1830 | 15/24 | -1.1% |
| 11988120 | sparse-context | 7.973 → 8.176 | 1434 → 1398 | 8/24 | 2.3% |
| 11988120 | sparse-fold | 6.348 → 6.311 | 1801 → 1812 | 47/96 | 0.4% |
| 11988120 | sparse-regex | 6.123 → 6.100 | 1867 → 1874 | 13/24 | -0.7% |
| 11988120 | sparse-regex-context | 8.070 → 7.933 | 1417 → 1441 | 15/24 | -0.8% |
| 11400000 | dense-exact | 24.176 → 24.112 | 450 → 451 | 13/24 | -0.8% |
| 11400000 | dense-context | 56.047 → 56.172 | 194 → 194 | 12/24 | 0.0% |
| 11400000 | dense-fold | 25.369 → 25.396 | 429 → 428 | 10/24 | 0.3% |
| 11400000 | dense-regex | 27.306 → 27.447 | 398 → 396 | 8/24 | 0.6% |
| 11400000 | dense-regex-context | 59.480 → 59.838 | 183 → 182 | 47/96 | 0.0% |
| 11988120 | sparse-pcre | 10.909 → 11.234 | 1048 → 1018 | 9/24 | 1.7% |
| 11988120 | sparse-walk | 7.325 → 6.998 | 1561 → 1634 | 11/24 | 0.2% |
| 11400000 | dense-pcre | 29.186 → 28.454 | 373 → 382 | 17/24 | -1.7% |
| 11400000 | dense-walk | 25.312 → 25.241 | 430 → 431 | 12/24 | 0.1% |

CPU 10 cross-check with 72 randomized pairs and baseline-only controls
(self). Use explicit file arguments in this run. Dense regex context
was essentially tied on both CPUs (47/96 and 36/72 wins). The initial
sparse context and -P slowdowns did not consistently repeat.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-context-self | 7.672 → 7.701 | 1490 → 1485 | 25/72 | 1.1% |
| 11988120 | sparse-context | 7.717 → 7.772 | 1482 → 1471 | 34/72 | 0.4% |
| 11988120 | sparse-pcre-self | 8.122 → 8.027 | 1408 → 1424 | 42/72 | -0.7% |
| 11988120 | sparse-pcre | 8.367 → 8.206 | 1366 → 1393 | 40/72 | -0.9% |
| 11400000 | dense-regex-self | 27.650 → 27.776 | 393 → 391 | 31/72 | 0.5% |
| 11400000 | dense-regex | 27.788 → 27.638 | 391 → 393 | 37/72 | -0.1% |
| 11400000 | dense-regex-context-self | 57.165 → 56.767 | 190 → 192 | 41/72 | -0.4% |
| 11400000 | dense-regex-context | 57.277 → 57.412 | 190 → 189 | 36/72 | 0.0% |

## Fixed strings in CRLF records (2026-12-29)

Compare with c6b9874, which already matches ripgrep's CRLF count
terminator. Reuse the preceding 24-file generator with CRLF replacing
NUL. Use --crlf -F with gg and rg, and -F on the same bytes with GNU
grep. Patterns contain neither CR nor LF. Fold adds -i and offset
adds -b. Exclude counts from timings since GNU grep emits LF there.

Pin to CPU 9 with one worker. Require exact stdout and status against
rg 16 and GNU grep 3.11 before timing. Time whole processes to fresh
memory files over 24 warm rounds. Alternate order in each gg pair and
then in each reference pair. Negative paired time changes are faster.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 12588120 | sparse-fold | 20.253 → 7.474 | 593 → 1606 | 24/24 | -63.0% |
| 12588120 | sparse-exact | 12.184 → 7.141 | 985 → 1681 | 24/24 | -39.6% |
| 12588120 | sparse-offset | 10.462 → 6.420 | 1147 → 1870 | 24/24 | -40.2% |
| 12588120 | sparse-fold-offset | 19.266 → 7.144 | 623 → 1680 | 24/24 | -63.2% |
| 12000000 | dense-fold | 32.083 → 25.289 | 357 → 453 | 24/24 | -20.3% |
| 12000000 | dense-exact | 26.434 → 24.012 | 433 → 477 | 24/24 | -9.5% |
| 12000000 | dense-offset | 29.125 → 26.078 | 393 → 439 | 24/24 | -11.6% |
| 12000000 | dense-fold-offset | 37.252 → 30.883 | 307 → 371 | 22/24 | -18.4% |
| 12600000 | miss-fold | 19.711 → 7.191 | 610 → 1671 | 24/24 | -64.2% |
| 12600000 | miss-exact | 10.462 → 6.311 | 1149 → 1904 | 24/24 | -41.4% |
| 12588120 | mixed-fold | 19.493 → 7.431 | 616 → 1616 | 24/24 | -62.4% |
| 11400000 | false-fold | 20.622 → 16.932 | 527 → 642 | 24/24 | -17.9% |
| 12600000 | collision-fold | 21.529 → 17.697 | 558 → 679 | 24/24 | -17.5% |
| 12600000 | collision-exact | 18.156 → 5.500 | 662 → 2185 | 24/24 | -69.9% |

| MiB/s | Old gg | New gg | rg | GNU grep |
| --- | ---: | ---: | ---: | ---: |
| sparse-fold | 593 | 1606 | 1933 | 2371 |
| sparse-exact | 985 | 1681 | 2194 | 2958 |
| sparse-offset | 1147 | 1870 | 2281 | 3023 |
| sparse-fold-offset | 623 | 1680 | 2024 | 2296 |
| dense-fold | 357 | 453 | 240 | 433 |
| dense-exact | 433 | 477 | 353 | 447 |
| dense-offset | 393 | 439 | 265 | 267 |
| dense-fold-offset | 307 | 371 | 180 | 248 |
| miss-fold | 610 | 1671 | 2270 | 2624 |
| miss-exact | 1149 | 1904 | 2850 | 3492 |
| mixed-fold | 616 | 1616 | 2072 | 2333 |
| false-fold | 527 | 642 | 462 | 1210 |
| collision-fold | 558 | 679 | 2697 | 1361 |
| collision-exact | 662 | 2185 | 2361 | 1406 |

Throughput relative to c6b9874 (one block ≈ 0.1×)

```text
sparse-fold          ███████████████████████████ 2.71×
sparse-exact         █████████████████ 1.71×
sparse-offset        ████████████████ 1.63×
sparse-fold-offset   ███████████████████████████ 2.70×
dense-fold           █████████████ 1.27×
dense-exact          ███████████ 1.10×
dense-offset         ███████████ 1.12×
dense-fold-offset    ████████████ 1.21×
miss-fold            ███████████████████████████ 2.74×
miss-exact           █████████████████ 1.66×
mixed-fold           ██████████████████████████ 2.62×
false-fold           ████████████ 1.22×
collision-fold       ████████████ 1.22×
collision-exact      █████████████████████████████████ 3.30×
```

All 14 CRLF cases improved. Dense throughput exceeded both references.
Sparse and absent matches still trailed both.

### LF controls for the CRLF change

Same newline controls as above, including the identical -P helper and
sorted lines with delimiters for recursive file order only. Pool 72
randomized pairs with the 24 alternating pairs for sparse fold and
dense regex context. Dense regex context won 70 of 96 comparisons.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-exact | 5.968 → 6.081 | 1916 → 1880 | 17/24 | -1.3% |
| 11988120 | sparse-context | 8.096 → 7.973 | 1412 → 1434 | 14/24 | -1.4% |
| 11988120 | sparse-fold | 6.433 → 6.434 | 1777 → 1777 | 45/96 | 0.6% |
| 11988120 | sparse-regex | 6.139 → 6.196 | 1862 → 1845 | 10/24 | 1.1% |
| 11988120 | sparse-regex-context | 8.144 → 7.942 | 1404 → 1440 | 17/24 | -2.4% |
| 11400000 | dense-exact | 23.714 → 23.997 | 458 → 453 | 10/24 | 0.2% |
| 11400000 | dense-context | 56.717 → 56.856 | 192 → 191 | 16/24 | -0.4% |
| 11400000 | dense-fold | 25.971 → 26.338 | 419 → 413 | 9/24 | 0.7% |
| 11400000 | dense-regex | 28.623 → 28.959 | 380 → 375 | 11/24 | 0.1% |
| 11400000 | dense-regex-context | 60.974 → 59.678 | 178 → 182 | 70/96 | -1.9% |
| 11988120 | sparse-pcre | 9.297 → 9.293 | 1230 → 1230 | 15/24 | -0.4% |
| 11988120 | sparse-walk | 6.637 → 6.655 | 1723 → 1718 | 13/24 | -1.8% |
| 11400000 | dense-pcre | 27.857 → 27.850 | 390 → 390 | 15/24 | -1.7% |
| 11400000 | dense-walk | 25.100 → 24.555 | 433 → 443 | 16/24 | -0.7% |

Reject the first implementation that moved CRLF checks into separate
fixed and regex branches. Sparse LF fold slowed 1.3% on CPU 9, 0.7%
on CPU 10 and 1.6% with eight repetitions of the input file list on
CPU 9. Keeping the check in the original guard reduced the paired
changes to +0.6%, +0.3% and +0.3%. Small effects remain uncertain.
Below are the CPU 10 checks followed by the longer CPU 9 run, with
interleaved baseline-only pairs (self).

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-context-self | 7.622 → 7.661 | 1500 → 1492 | 28/72 | 1.6% |
| 11988120 | sparse-context | 7.919 → 7.789 | 1444 → 1468 | 38/72 | -0.4% |
| 11988120 | sparse-fold-self | 6.303 → 6.382 | 1814 → 1791 | 35/72 | 0.7% |
| 11988120 | sparse-fold | 6.317 → 6.276 | 1810 → 1822 | 35/72 | 0.3% |
| 95904960 | sparse-fold-self | 35.314 → 35.034 | 2590 → 2611 | 40/72 | -1.0% |
| 95904960 | sparse-fold | 34.320 → 34.684 | 2665 → 2637 | 33/72 | 0.3% |

## One explicit fixed pattern (2026-12-29)

Compare with 3fa0d87. A single nonempty case-sensitive -F -e pattern
without CR or LF can use the fixed matcher for simple searches. Keep
pattern files, multiple patterns, case folding and other engines on
their existing paths. The CLI accepts separate -F -n -C 1 here.
The combined spelling -FnC1 remains unsupported.

Pin one worker to CPU 9. Use the same 24 ordered files of 25,000 LF
records each for all tools. Format each as "row-%06d %s" plus LF,
global indices 1 through 600,000. Replace haystack with needle every
101st record (sparse), every second (dense) or never (miss). Collision
uses dldldlne throughout. Run -F -e needle, adding -b for offset,
-n -C 1 for context or -H -c for count. Require identical stdout bytes
and status with rg 16 and GNU grep 3.11 before timing (1 for miss
and collision, otherwise 0). Measure whole processes writing to fresh
memory files. Alternate build order and then reference order for 24
warm rounds. Negative paired time changes are faster.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-literal | 36.392 → 6.928 | 314 → 1650 | 24/24 | -81.1% |
| 11988120 | sparse-offset | 34.892 → 6.600 | 328 → 1732 | 24/24 | -80.9% |
| 11988120 | sparse-context | 44.311 → 8.703 | 258 → 1314 | 24/24 | -80.5% |
| 11988120 | sparse-count | 39.041 → 6.480 | 293 → 1764 | 24/24 | -83.5% |
| 11400000 | dense-literal | 50.419 → 24.504 | 216 → 444 | 24/24 | -51.5% |
| 11400000 | dense-offset | 56.393 → 28.703 | 193 → 379 | 24/24 | -49.3% |
| 11400000 | dense-context | 88.777 → 61.447 | 122 → 177 | 23/24 | -30.0% |
| 11400000 | dense-count | 48.691 → 10.846 | 223 → 1002 | 24/24 | -78.3% |
| 12000000 | miss-literal | 37.513 → 7.842 | 305 → 1459 | 24/24 | -79.4% |
| 12000000 | collision-literal | 37.330 → 7.766 | 307 → 1474 | 24/24 | -79.4% |

| MiB/s | Old gg | New gg | rg | GNU grep |
| --- | ---: | ---: | ---: | ---: |
| sparse-literal | 314 | 1650 | 2081 | 2540 |
| sparse-offset | 328 | 1732 | 2090 | 2465 |
| sparse-context | 258 | 1314 | 1447 | 1299 |
| sparse-count | 293 | 1764 | 2276 | 2649 |
| dense-literal | 216 | 444 | 331 | 415 |
| dense-offset | 193 | 379 | 233 | 241 |
| dense-context | 122 | 177 | 118 | 139 |
| dense-count | 223 | 1002 | 784 | 781 |
| miss-literal | 305 | 1459 | 1929 | 2454 |
| collision-literal | 307 | 1474 | 1635 | 1104 |

Throughput relative to 3fa0d87 (one block ≈ 0.2×)

```text
sparse-literal      ██████████████████████████ 5.25×
sparse-offset       ██████████████████████████ 5.29×
sparse-context      █████████████████████████ 5.09×
sparse-count        ██████████████████████████████ 6.03×
dense-literal       ██████████ 2.06×
dense-offset        ██████████ 1.96×
dense-context       ███████ 1.44×
dense-count         ██████████████████████ 4.49×
miss-literal        ████████████████████████ 4.78×
collision-literal   ████████████████████████ 4.81×
```

The explicit pattern won 239 of 240 pairs. Dense throughput beat both
references. Sparse literal and count searches still trail both.

### Positional pattern controls

Use the LF controls above without -e, including recursive file order
normalization only for walk. Pool 72 randomized pairs with the 24
alternating pairs for dense fixed and regex context. Baseline-only
pairs shifted +0.7% and −0.3% respectively. The first prototype checked
every invocation and lost 48 of 72 randomized dense fixed context pairs
(+1.0%). Reject that version. The selected version checks only inside
the explicit pattern branch. Small control changes remain uncertain.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-exact | 8.501 → 8.274 | 1345 → 1382 | 14/24 | -2.4% |
| 11988120 | sparse-context | 9.074 → 9.500 | 1260 → 1203 | 10/24 | 3.7% |
| 11988120 | sparse-fold | 8.538 → 8.012 | 1339 → 1427 | 18/24 | -6.3% |
| 11988120 | sparse-regex | 7.750 → 8.000 | 1475 → 1429 | 9/24 | 4.3% |
| 11988120 | sparse-regex-context | 10.463 → 10.559 | 1093 → 1083 | 12/24 | 0.0% |
| 11400000 | dense-exact | 26.788 → 26.709 | 406 → 407 | 12/24 | -0.0% |
| 11400000 | dense-context | 58.011 → 58.358 | 187 → 186 | 45/96 | 0.4% |
| 11400000 | dense-fold | 27.364 → 26.955 | 397 → 403 | 14/24 | -1.2% |
| 11400000 | dense-regex | 29.529 → 29.313 | 368 → 371 | 15/24 | -1.0% |
| 11400000 | dense-regex-context | 60.616 → 61.035 | 179 → 178 | 47/96 | 0.1% |
| 11988120 | sparse-pcre | 8.707 → 8.530 | 1313 → 1340 | 16/24 | -1.5% |
| 11988120 | sparse-walk | 5.440 → 5.395 | 2102 → 2119 | 10/24 | 1.8% |
| 11400000 | dense-pcre | 26.806 → 26.649 | 406 → 408 | 17/24 | -1.0% |
| 11400000 | dense-walk | 24.494 → 24.438 | 444 → 445 | 14/24 | -0.2% |

CPU 10 cross-check with 72 randomized pairs per case interleaved with
baseline-only pairs (self).

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-context-self | 7.611 → 7.557 | 1502 → 1513 | 31/72 | 0.8% |
| 11988120 | sparse-context | 7.756 → 7.785 | 1474 → 1469 | 31/72 | 0.5% |
| 11988120 | sparse-regex-self | 6.354 → 6.390 | 1799 → 1789 | 41/72 | -0.9% |
| 11988120 | sparse-regex | 6.310 → 6.160 | 1812 → 1856 | 44/72 | -1.5% |
| 11400000 | dense-context-self | 54.737 → 54.722 | 199 → 199 | 36/72 | -0.0% |
| 11400000 | dense-context | 54.813 → 55.218 | 198 → 197 | 31/72 | 0.4% |

## One fixed pattern from a file (2026-12-29)

Compare with a88b01c on the preceding explicit-pattern corpus, using
-F -f patterns.txt with one line (needle plus LF) instead of -F -e needle.
The selector uses the parsed literal after loading all patterns. Empty
patterns, multiple patterns, CR/LF or NUL in the literal, folding and
non-default engines keep pattern-set handling.

Use 24 ordered files of 25,000 rows each, one worker on CPU 9, fresh
memory files for stdout and 24 warm pairs alternating build order.
Run rg 16 and GNU grep 3.11 in alternating order after each pair.
Check exact stdout and status across all four binaries before timing.
Miss and collision exit 1, all other cases exit 0. Offset adds -b,
context adds -n -C 1 and count adds -H -c. Measure end-to-end time.
Wins count faster candidate runs. Paired change is the median of
individual elapsed-time changes, so negative is faster.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-literal | 35.341 → 6.264 | 323 → 1825 | 24/24 | -82.3% |
| 11988120 | sparse-offset | 34.260 → 6.282 | 334 → 1820 | 24/24 | -81.7% |
| 11988120 | sparse-context | 43.377 → 8.342 | 264 → 1370 | 24/24 | -80.8% |
| 11988120 | sparse-count | 38.987 → 6.956 | 293 → 1644 | 24/24 | -82.1% |
| 11400000 | dense-literal | 49.425 → 23.853 | 220 → 456 | 24/24 | -51.8% |
| 11400000 | dense-offset | 52.638 → 26.824 | 207 → 405 | 24/24 | -48.9% |
| 11400000 | dense-context | 78.574 → 55.671 | 138 → 195 | 24/24 | -29.0% |
| 11400000 | dense-count | 44.522 → 9.080 | 244 → 1197 | 24/24 | -79.4% |
| 12000000 | miss-literal | 38.200 → 6.981 | 300 → 1639 | 24/24 | -82.9% |
| 12000000 | collision-literal | 34.017 → 6.293 | 336 → 1819 | 24/24 | -81.5% |

| MiB/s | Old gg | New gg | rg | GNU grep |
| --- | ---: | ---: | ---: | ---: |
| sparse-literal | 323 | 1825 | 2186 | 2706 |
| sparse-offset | 334 | 1820 | 2085 | 2551 |
| sparse-context | 264 | 1370 | 1483 | 1358 |
| sparse-count | 293 | 1644 | 2068 | 2553 |
| dense-literal | 220 | 456 | 342 | 430 |
| dense-offset | 207 | 405 | 248 | 255 |
| dense-context | 138 | 195 | 131 | 155 |
| dense-count | 244 | 1197 | 928 | 899 |
| miss-literal | 300 | 1639 | 2254 | 2923 |
| collision-literal | 336 | 1819 | 1979 | 1245 |

Throughput relative to a88b01c (one block ≈ 0.2×)

```text
sparse-literal      ████████████████████████████ 5.64×
sparse-offset       ███████████████████████████ 5.45×
sparse-context      ██████████████████████████ 5.20×
sparse-count        ████████████████████████████ 5.60×
dense-literal       ██████████ 2.07×
dense-offset        ██████████ 1.96×
dense-context       ███████ 1.41×
dense-count         █████████████████████████ 4.90×
miss-literal        ███████████████████████████ 5.47×
collision-literal   ███████████████████████████ 5.41×
```

The new path wins every pair, including dense context. Plain sparse and
miss searches still trail both references. Dense searches beat both
on this corpus. Collision falls between rg and GNU grep.

### Controls

Use positional needle for fixed, folded (-i), recursive walk and -P,
-e needle for explicit and nee[dx]le for regex. Keep the same PCRE2
helper. Compare walk output as sorted complete lines including LF
because discovery order varies. For dense positional fixed and regex
context, pool 24 pairs with 72 randomized pairs interleaved with
72 baseline-only pairs per case. Randomized changes were -0.2% and
-0.4% against baseline-only variation of +0.3% and -0.2% respectively.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-exact | 6.346 → 6.268 | 1802 → 1824 | 16/24 | -3.4% |
| 11988120 | sparse-explicit | 6.700 → 6.559 | 1706 → 1743 | 16/24 | -2.8% |
| 11988120 | sparse-context | 8.110 → 7.966 | 1410 → 1435 | 12/24 | -0.1% |
| 11988120 | sparse-fold | 6.185 → 6.221 | 1848 → 1838 | 14/24 | -1.9% |
| 11988120 | sparse-regex | 6.364 → 6.320 | 1796 → 1809 | 15/24 | -0.6% |
| 11988120 | sparse-regex-context | 8.034 → 7.752 | 1423 → 1475 | 18/24 | -2.6% |
| 11400000 | dense-exact | 24.309 → 24.240 | 447 → 449 | 15/24 | -0.3% |
| 11400000 | dense-explicit | 23.921 → 23.658 | 454 → 460 | 16/24 | -1.3% |
| 11400000 | dense-context | 56.461 → 56.196 | 193 → 193 | 60/96 | -0.7% |
| 11400000 | dense-fold | 26.401 → 26.110 | 412 → 416 | 18/24 | -1.3% |
| 11400000 | dense-regex | 28.156 → 28.590 | 386 → 380 | 12/24 | -0.1% |
| 11400000 | dense-regex-context | 59.936 → 59.470 | 181 → 183 | 56/96 | -0.6% |
| 11988120 | sparse-pcre | 10.886 → 10.434 | 1050 → 1096 | 16/24 | -3.0% |
| 11988120 | sparse-walk | 7.555 → 7.511 | 1513 → 1522 | 14/24 | -2.1% |
| 11400000 | dense-pcre | 33.354 → 32.161 | 326 → 338 | 15/24 | -3.0% |
| 11400000 | dense-walk | 30.981 → 30.584 | 351 → 355 | 14/24 | -1.5% |

### Four workers

Repeat plain -F -f on CPUs 8–15 with -j 4 for gg and rg. GNU grep
remains serial for parity. Compare sorted complete lines including LF
and status because parallel file order varies.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-four | 18.857 → 11.196 | 606 → 1021 | 24/24 | -39.9% |
| 11400000 | dense-four | 23.070 → 15.793 | 471 → 688 | 24/24 | -30.2% |
| 12000000 | miss-four | 20.215 → 11.930 | 566 → 959 | 24/24 | -40.5% |
| 12000000 | collision-four | 18.410 → 10.826 | 622 → 1057 | 24/24 | -41.6% |

## Adjacent ASCII digit classes (2026-12-29)

Compare against 3aa5b60. The guarded shared-byte scan now accepts the
exact suffix `[0-9][0-9]` as well as `[0-9]{2}`. Record the prefix end
once during preparation. Keep the two-prefix sample, eight false-pair
budget, fallback, and line-only constraints. Other digit ranges stay on
the regular regex path.

### Project benchmark

Run make benchmark on each prebuilt binary on CPUs 8–15 with
`BENCH_REGEX='needle|target-[0-9][0-9]' BENCH_COUNT_ONLY=1 BENCH_THREADS=4 BENCH_RIPGREP_THREADS=4 BENCH_NEAR_PREFIX_EVERY=3 BENCH_NEAR_PREFIX_TEXT=target-4x`.
Both runs verified fixed, regex, context and per-file count outputs
and statuses with rg 16 and GNU grep 3.11. The suite sorts lines to
allow parallel output order. The 24-file, 600,000-row corpus had
197,231 false prefixes. Output totals were 5,940 fixed, 8,307 regex
and 23,759 context lines.

Seven-run medians, separate runs per build. Default used one thread.

| Mode | Old ms | New ms | Old MiB/s | New MiB/s |
| --- | ---: | ---: | ---: | ---: |
| Fixed string -j1 | 9.183 | 8.616 | 1265.7 | 1349.1 |
| Fixed string -j4 | 13.394 | 13.455 | 867.8 | 863.8 |
| Fixed string default (-j1) | 10.047 | 9.618 | 1156.9 | 1208.5 |
| Regex -j1 | 12.924 | 9.838 | 899.3 | 1181.5 |
| Regex -j4 | 14.866 | 13.418 | 781.9 | 866.2 |
| Regex default (-j1) | 13.624 | 10.775 | 853.1 | 1078.8 |
| Context (-C 1) -j1 | 10.793 | 10.350 | 1076.9 | 1123.0 |
| Context (-C 1) -j4 (uses -j4) | 14.575 | 13.099 | 797.5 | 887.3 |
| Context (-C 1) default (uses -j1) | 10.950 | 11.382 | 1061.5 | 1021.2 |
| Count-only fixed -j1 | 8.496 | 8.798 | 1368.1 | 1321.1 |
| Count-only fixed -j4 | 14.124 | 12.487 | 822.9 | 930.8 |
| Count-only fixed default (-j1) | 9.968 | 9.192 | 1166.1 | 1264.4 |
| Count-only regex -j1 | 13.406 | 10.492 | 867.0 | 1107.8 |
| Count-only regex -j4 | 14.379 | 14.214 | 808.3 | 817.7 |
| Count-only regex default (-j1) | 13.529 | 10.642 | 859.1 | 1092.2 |

The small increases for four-worker fixed output, single-worker fixed
counts and default context did not repeat in 72 randomized pairs on
the same directory workload (−0.5%, −0.1%, −0.9% respectively).

### Paired tests

Pin one worker to CPU 9. Use 24 ordered files of 25,000 LF records,
`row-%06d %s` numbered globally from 1. Use target-4x throughout,
replacing it with needle every 101 rows (sparse), target-42 every
second row (dense), or never (miss). Guard replaces target-4x with
eeeeeeeee on the sparse corpus. Recursive walk uses no hits or a
single target-42 on the last row. Match the project regex above,
adding -b for offset, -H -c for count or -n -C 1 for context.
Braces uses the original two-digit repetition on both builds.

Check raw stdout and status against both references (GNU grep -E)
before timing. Miss cases exit 1, others 0. Alternate build order
over 24 warm pairs followed each time by alternating references.
Time whole processes writing to fresh memory files. Negative paired
median time change is faster. All ten targeted cases (plain, offset,
count and recursive near misses with recurring prefixes) won 24/24.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 12582180 | sparse-plain | 16.372 → 7.852 | 733 → 1528 | 24/24 | -52.1% |
| 12582180 | sparse-offset | 15.928 → 7.291 | 753 → 1646 | 24/24 | -53.8% |
| 12582180 | sparse-count | 15.387 → 7.209 | 780 → 1664 | 24/24 | -54.2% |
| 12582180 | sparse-context | 17.376 → 17.349 | 691 → 692 | 12/24 | -0.4% |
| 12582180 | sparse-braces | 7.157 → 7.016 | 1677 → 1710 | 13/24 | -1.5% |
| 12600000 | dense-plain | 33.893 → 24.051 | 355 → 500 | 24/24 | -29.0% |
| 12600000 | dense-offset | 39.959 → 26.776 | 301 → 449 | 24/24 | -32.9% |
| 12600000 | dense-count | 21.562 → 11.919 | 557 → 1008 | 24/24 | -44.4% |
| 12600000 | dense-context | 63.636 → 63.371 | 189 → 190 | 15/24 | -0.7% |
| 12600000 | dense-braces | 25.013 → 25.409 | 480 → 473 | 10/24 | 0.3% |
| 12600000 | miss-plain | 15.665 → 7.528 | 767 → 1596 | 24/24 | -52.4% |
| 12600000 | miss-offset | 14.687 → 6.605 | 818 → 1819 | 24/24 | -55.4% |
| 12582180 | guard-plain | 7.323 → 6.987 | 1639 → 1717 | 17/24 | -3.1% |
| 12582180 | guard-offset | 7.046 → 6.861 | 1703 → 1749 | 13/24 | -1.0% |
| 12582180 | guard-count | 6.165 → 6.178 | 1946 → 1942 | 14/24 | -2.0% |
| 12582180 | guard-context | 8.018 → 7.777 | 1497 → 1543 | 16/24 | -1.1% |
| 12600000 | miss-walk-regex | 14.468 → 6.326 | 831 → 1899 | 24/24 | -55.9% |
| 12600000 | late-walk-regex | 14.792 → 6.666 | 812 → 1803 | 24/24 | -53.8% |

| MiB/s | Old gg | New gg | rg | GNU grep |
| --- | ---: | ---: | ---: | ---: |
| sparse-plain | 733 | 1528 | 507 | 685 |
| sparse-offset | 753 | 1646 | 537 | 714 |
| sparse-count | 780 | 1664 | 559 | 738 |
| sparse-context | 691 | 692 | 490 | 572 |
| sparse-braces | 1677 | 1710 | 560 | 743 |
| dense-plain | 355 | 500 | 232 | 324 |
| dense-offset | 301 | 449 | 193 | 226 |
| dense-count | 557 | 1008 | 386 | 553 |
| dense-context | 189 | 190 | 116 | 146 |
| dense-braces | 480 | 473 | 228 | 316 |
| miss-plain | 767 | 1596 | 561 | 739 |
| miss-offset | 818 | 1819 | 583 | 768 |
| guard-plain | 1639 | 1717 | 1990 | 1050 |
| guard-offset | 1703 | 1749 | 2011 | 1038 |
| guard-count | 1946 | 1942 | 2395 | 1128 |
| guard-context | 1497 | 1543 | 1563 | 804 |
| miss-walk-regex | 831 | 1899 | 585 | 778 |
| late-walk-regex | 812 | 1803 | 571 | 755 |

Throughput relative to 3aa5b60 (one block ≈ 0.1×)

```text
sparse-plain        █████████████████████ 2.09×
sparse-offset       ██████████████████████ 2.18×
sparse-count        █████████████████████ 2.13×
sparse-context      ██████████ 1.00×
sparse-braces       ██████████ 1.02×
dense-plain         ██████████████ 1.41×
dense-offset        ███████████████ 1.49×
dense-count         ██████████████████ 1.81×
dense-context       ██████████ 1.00×
dense-braces        ██████████ 0.98×
miss-plain          █████████████████████ 2.08×
miss-offset         ██████████████████████ 2.22×
guard-plain         ██████████ 1.05×
guard-offset        ██████████ 1.03×
guard-count         ██████████ 1.00×
guard-context       ██████████ 1.03×
miss-walk-regex     ███████████████████████ 2.29×
late-walk-regex     ██████████████████████ 2.22×
```

### Other modes

Use the preceding positional control corpus, fixed needle, explicit
-F -e needle, folded -F -i needle, regex nee[dx]le, -n -C 1 context,
-P needle with unchanged helpers and recursive fixed search. Only the
multi-hit walk control sorts complete lines including terminators.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-exact | 5.467 → 5.507 | 2091 → 2076 | 14/24 | -0.6% |
| 11988120 | sparse-explicit | 5.652 → 5.648 | 2023 → 2024 | 11/24 | 0.5% |
| 11988120 | sparse-context | 7.319 → 7.122 | 1562 → 1605 | 14/24 | -0.8% |
| 11988120 | sparse-fold | 6.162 → 6.097 | 1855 → 1875 | 15/24 | -0.5% |
| 11988120 | sparse-regex | 5.964 → 5.925 | 1917 → 1930 | 13/24 | -0.2% |
| 11988120 | sparse-regex-context | 7.694 → 7.673 | 1486 → 1490 | 17/24 | -2.5% |
| 11400000 | dense-exact | 23.444 → 23.668 | 464 → 459 | 9/24 | 0.2% |
| 11400000 | dense-explicit | 23.204 → 23.253 | 469 → 468 | 11/24 | 0.1% |
| 11400000 | dense-context | 55.320 → 54.262 | 197 → 200 | 19/24 | -1.8% |
| 11400000 | dense-fold | 25.666 → 25.617 | 424 → 424 | 13/24 | -0.4% |
| 11400000 | dense-regex | 27.503 → 27.896 | 395 → 390 | 9/24 | 0.5% |
| 11400000 | dense-regex-context | 56.233 → 56.228 | 193 → 193 | 17/24 | -1.2% |
| 11988120 | sparse-pcre | 8.164 → 8.054 | 1400 → 1419 | 13/24 | -2.0% |
| 11988120 | sparse-walk | 5.214 → 5.232 | 2193 → 2185 | 13/24 | -0.4% |
| 11400000 | dense-pcre | 26.173 → 25.752 | 415 → 422 | 18/24 | -1.7% |
| 11400000 | dense-walk | 23.722 → 23.358 | 458 → 465 | 12/24 | -0.1% |

Randomized checks used 72 pairs interleaved with 72 baseline-only
pairs per case. Dense fixed and regex context on CPU 9 changed
−1.2% and −0.6% (baseline-only −0.1% and +0.1%). On CPU 10 the
dense braces, exact, explicit, positional regex and sparse explicit
controls changed −1.0%, −1.7%, −0.1%, −1.0% and −1.9%.

## Anchored whole-match replacement (2026-12-30)

The old build at 20a872f emitted internal anchor bytes in group zero.
Its timing is excluded because its output differed. The corrected build
matched ripgrep 16.0.0 on all 440 recorded cases and 250 additional checks.

CPU 9, one thread, one warmup and 24 alternating pairs per tool.
Input repeats the LF-terminated lines `needle` and `other` 12500 times
(162500 bytes). Both tools ran `-j1 -r '$0' -- '^(needle)$'` on one file.
Each run had to exit 0 and write exactly 12500 copies of `needle\n`
to a pipe. GNU grep has no equivalent replacement command.

| Tool | Median ms | MiB/s | Approximate MiB/s (one block per unit) |
| --- | ---: | ---: | --- |
| grip/gg | 10.798 | 14.35 | ██████████████ |
| rg | 6.082 | 25.48 | █████████████████████████ |

## POSIX digit-pair scan (2026-12-30)

The POSIX spelling won all 144 pairs against a675a0c. The first pass
showed slower dense fixed search (+3.0%) and traversal (+1.7%). Randomized
pairs on CPU 10 gave −0.8% and −0.6% respectively. Dense regex (+0.5%)
was within baseline self variation (+0.9%). No reproducible cross-mode
slowdown emerged. Both builds used the same helper for the -P control.

All 264 edge cases matched both references in bytes and exit status,
using `--include-zero` for gg and rg to match GNU grep on zero counts.

Recognize the ASCII POSIX digit pair in the existing two-digit scan.

### Mixed directory corpus

Both builds used the same settings with mmap disabled, CPUs 8–15, 24 files of 25000 rows, seven
runs per build after warmup. Fixed needle, regex needle|target-[0-9][0-9],
197231 target-4x near misses. Compare sorted output and counts before timing with a null sink.

| Mode | Old ms | Trial ms | Old MiB/s | Trial MiB/s |
| --- | ---: | ---: | ---: | ---: |
| Fixed string -j1 | 11.166 | 11.055 | 1041.0 | 1051.4 |
| Fixed string -j4 | 16.015 | 15.856 | 725.8 | 733.0 |
| Fixed string default (-j1) | 12.411 | 11.972 | 936.5 | 970.8 |
| Regex -j1 | 12.523 | 12.938 | 928.2 | 898.4 |
| Regex -j4 | 17.792 | 16.655 | 653.3 | 697.9 |
| Regex default (-j1) | 14.335 | 13.695 | 810.8 | 848.7 |
| Context (-C 1) -j1 | 14.219 | 12.580 | 817.4 | 923.9 |
| Context (-C 1) -j4 (uses -j4) | 17.165 | 17.284 | 677.1 | 672.5 |
| Context (-C 1) default (uses -j1) | 15.074 | 13.924 | 771.1 | 834.8 |
| Count-only fixed -j1 | 10.723 | 10.371 | 1083.9 | 1120.7 |
| Count-only fixed -j4 | 16.189 | 15.586 | 718.0 | 745.7 |
| Count-only fixed default (-j1) | 12.065 | 11.877 | 963.4 | 978.6 |
| Count-only regex -j1 | 12.437 | 12.285 | 934.5 | 946.1 |
| Count-only regex -j4 | 17.599 | 17.675 | 660.4 | 657.6 |
| Count-only regex default (-j1) | 14.877 | 14.387 | 781.3 | 807.9 |

### POSIX digit comparisons

CPU 9, one thread, C locale, 24 alternating pairs per case. One file with
250000 LF-terminated rows, target-4x except every 101st (sparse) or second
(dense) row starting at zero, alternating target-42 and needle. Search
`needle|target-[[:digit:]]{2}` with plain output, -b or -c. Compare raw
stdout and exit status with rg 16.0.0 and GNU grep 3.11 -E.
Negative paired elapsed change means faster.

| Mode | Old ms | Trial ms | rg ms | grep ms | Old MiB/s | Trial MiB/s | rg MiB/s | grep MiB/s | Wins | Change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| sparse-plain | 10.334 | 6.032 | 11.990 | 6.244 | 230 | 395 | 199 | 381 | 24/24 | -40.5% |
| sparse-offset | 10.877 | 5.886 | 11.881 | 6.817 | 219 | 404 | 200 | 349 | 24/24 | -44.0% |
| sparse-count | 9.090 | 5.233 | 10.701 | 5.688 | 262 | 455 | 222 | 419 | 24/24 | -43.7% |
| dense-plain | 14.347 | 10.182 | 20.249 | 11.250 | 154 | 217 | 109 | 196 | 24/24 | -29.8% |
| dense-offset | 17.321 | 12.082 | 26.667 | 19.366 | 127 | 183 | 83 | 114 | 24/24 | -30.5% |
| dense-count | 13.442 | 6.935 | 18.014 | 8.317 | 164 | 318 | 122 | 265 | 24/24 | -41.9% |

Throughput relative to a675a0c (one block ≈ 0.1×)

```text
sparse-plain        █████████████████ 1.71×
sparse-offset       ██████████████████ 1.85×
sparse-count        █████████████████ 1.74×
dense-plain         ██████████████ 1.41×
dense-offset        ██████████████ 1.43×
dense-count         ███████████████████ 1.94×
```

### Controls

Plain fixed, explicit -e, fixed context, -i, regex nee[dx]le with and
without context, -P needle and fixed directory traversal. For unordered
multi-hit directory output compare sorted complete lines including LF.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-exact | 9.221 → 9.338 | 1240 → 1224 | 15/24 | -1.1% |
| 11988120 | sparse-explicit | 7.985 → 8.107 | 1432 → 1410 | 10/24 | 1.1% |
| 11988120 | sparse-context | 10.357 → 9.960 | 1104 → 1148 | 16/24 | -3.6% |
| 11988120 | sparse-fold | 7.972 → 7.957 | 1434 → 1437 | 11/24 | 0.2% |
| 11988120 | sparse-regex | 7.687 → 7.775 | 1487 → 1470 | 11/24 | 0.6% |
| 11988120 | sparse-regex-context | 10.480 → 9.932 | 1091 → 1151 | 19/24 | -2.1% |
| 11400000 | dense-exact | 29.418 → 29.691 | 370 → 366 | 10/24 | 3.0% |
| 11400000 | dense-explicit | 25.698 → 25.512 | 423 → 426 | 16/24 | -2.1% |
| 11400000 | dense-context | 63.992 → 62.417 | 170 → 174 | 15/24 | -3.6% |
| 11400000 | dense-fold | 28.578 → 27.574 | 380 → 394 | 18/24 | -3.7% |
| 11400000 | dense-regex | 32.093 → 32.587 | 339 → 334 | 11/24 | 0.9% |
| 11400000 | dense-regex-context | 67.746 → 68.056 | 160 → 160 | 12/24 | 0.0% |
| 11988120 | sparse-pcre | 11.200 → 10.784 | 1021 → 1060 | 14/24 | -2.0% |
| 11988120 | sparse-walk | 8.029 → 7.782 | 1424 → 1469 | 15/24 | -1.8% |
| 11400000 | dense-pcre | 31.725 → 31.098 | 343 → 350 | 14/24 | -4.7% |
| 11400000 | dense-walk | 28.643 → 30.333 | 380 → 358 | 8/24 | 1.7% |

### Randomized checks

CPU 9 for dense context, CPUs 8–15 for mixed workloads, CPU 10 for
other confirmations. Timed paired comparisons write to memory files.
72 pairs interleaved with 72 baseline-only self pairs per case.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11400000 | dense-context-self | 65.351 → 64.085 | 166 → 170 | 42/72 | -1.3% |
| 11400000 | dense-context | 64.682 → 65.622 | 168 → 166 | 39/72 | -1.1% |
| 11400000 | dense-regex-context-self | 61.647 → 61.763 | 176 → 176 | 36/72 | 0.0% |
| 11400000 | dense-regex-context | 61.917 → 61.745 | 176 → 176 | 40/72 | -0.8% |
| 12187718 | mixed-fixed-1-self | 8.356 → 8.562 | 1391 → 1358 | 30/72 | 2.1% |
| 12187718 | mixed-fixed-1 | 8.660 → 8.205 | 1342 → 1417 | 49/72 | -4.6% |
| 12187718 | mixed-regex-1-self | 9.555 → 9.418 | 1216 → 1234 | 42/72 | -0.7% |
| 12187718 | mixed-regex-1 | 9.623 → 9.376 | 1208 → 1240 | 42/72 | -1.1% |
| 12187718 | mixed-fixed-count-1-self | 7.842 → 7.773 | 1482 → 1495 | 36/72 | -0.5% |
| 12187718 | mixed-fixed-count-1 | 7.496 → 7.554 | 1551 → 1539 | 34/72 | 0.9% |
| 12187718 | mixed-regex-count-1-self | 8.736 → 8.794 | 1331 → 1322 | 39/72 | -0.8% |
| 12187718 | mixed-regex-count-1 | 8.642 → 8.766 | 1345 → 1326 | 32/72 | 0.9% |
| 12187718 | mixed-fixed-4-self | 13.697 → 13.527 | 849 → 859 | 41/72 | -0.8% |
| 12187718 | mixed-fixed-4 | 13.517 → 13.625 | 860 → 853 | 36/72 | 0.1% |
| 12187718 | mixed-context-default-self | 12.206 → 12.260 | 952 → 948 | 37/72 | -0.3% |
| 12187718 | mixed-context-default | 12.158 → 12.028 | 956 → 966 | 37/72 | -0.6% |
| 11988120 | sparse-regex-context-self | 9.460 → 9.546 | 1209 → 1198 | 31/72 | 1.1% |
| 11988120 | sparse-regex-context | 9.717 → 9.430 | 1177 → 1212 | 49/72 | -2.9% |
| 11400000 | dense-exact-self | 27.353 → 27.222 | 397 → 399 | 34/72 | 0.6% |
| 11400000 | dense-exact | 27.029 → 27.437 | 402 → 396 | 39/72 | -0.8% |
| 11400000 | dense-explicit-self | 27.768 → 27.621 | 392 → 394 | 39/72 | -1.6% |
| 11400000 | dense-explicit | 27.607 → 28.046 | 394 → 388 | 44/72 | -1.0% |
| 11400000 | dense-regex-self | 31.043 → 31.334 | 350 → 347 | 32/72 | 0.9% |
| 11400000 | dense-regex | 30.717 → 31.287 | 354 → 347 | 33/72 | 0.5% |
| 11988120 | sparse-explicit-self | 7.609 → 7.659 | 1502 → 1493 | 37/72 | -0.2% |
| 11988120 | sparse-explicit | 7.724 → 7.404 | 1480 → 1544 | 48/72 | -2.6% |
| 11988120 | sparse-context-self | 9.102 → 8.994 | 1256 → 1271 | 36/72 | -0.2% |
| 11988120 | sparse-context | 9.268 → 8.971 | 1234 → 1274 | 51/72 | -2.5% |
| 11400000 | dense-context-self | 59.072 → 58.185 | 184 → 187 | 35/72 | 0.1% |
| 11400000 | dense-context | 58.183 → 58.734 | 187 → 185 | 37/72 | -0.3% |
| 11400000 | dense-walk-self | 27.258 → 27.448 | 399 → 396 | 33/72 | 0.6% |
| 11400000 | dense-walk | 27.510 → 27.842 | 395 → 390 | 39/72 | -0.6% |
| 12187718 | mixed-context-4-self | 14.745 → 14.662 | 788 → 793 | 38/72 | -0.7% |
| 12187718 | mixed-context-4 | 14.918 → 14.523 | 779 → 800 | 40/72 | -0.5% |
| 12187718 | mixed-regex-count-4-self | 14.688 → 14.741 | 791 → 788 | 41/72 | -1.1% |
| 12187718 | mixed-regex-count-4 | 14.644 → 14.518 | 794 → 801 | 38/72 | -0.5% |

## Adjacent POSIX digit classes (2026-12-30)

Against a8bc0d5, the candidate won all 144 target pairs. Median paired
elapsed time fell 33.0–47.4%. Dense regex context took 1.4% less time
on CPU 9 and 0.2% less on CPU 10. The slower mixed-corpus medians below
did not show a consistent slowdown in randomized follow-ups.

All 440 edge cases matched both references and the baseline on stdout
bytes and exit status. For counts we used `--include-zero` on gg and rg
to match GNU grep. Both gg builds used the same PCRE2 helper.

The guarded scan now recognizes two adjacent POSIX digit classes. The
prefix, case and fallback checks are unchanged.

### Mixed directory corpus

Both builds with mmap disabled, CPUs 8–15, 24 files of 25000 rows, seven
runs per build after warmup. Fixed needle, regex needle|target-[0-9][0-9],
197231 target-4x near misses. Compare sorted output and counts.

| Mode | Old ms | Trial ms | Old MiB/s | Trial MiB/s |
| --- | ---: | ---: | ---: | ---: |
| Fixed string -j1 | 9.976 | 9.936 | 1165.1 | 1169.8 |
| Fixed string -j4 | 16.465 | 16.903 | 705.9 | 687.6 |
| Fixed string default (-j1) | 11.519 | 10.919 | 1009.1 | 1064.5 |
| Regex -j1 | 12.790 | 11.770 | 908.8 | 987.5 |
| Regex -j4 | 16.705 | 17.220 | 695.8 | 675.0 |
| Regex default (-j1) | 13.268 | 13.568 | 876.0 | 856.7 |
| Context (-C 1) -j1 | 12.723 | 13.026 | 913.5 | 892.3 |
| Context (-C 1) -j4 (uses -j4) | 16.248 | 16.912 | 715.4 | 687.3 |
| Context (-C 1) default (uses -j1) | 13.363 | 13.602 | 869.8 | 854.5 |
| Count-only fixed -j1 | 10.738 | 9.805 | 1082.5 | 1185.4 |
| Count-only fixed -j4 | 16.296 | 15.223 | 713.3 | 763.5 |
| Count-only fixed default (-j1) | 10.993 | 11.807 | 1057.3 | 984.4 |
| Count-only regex -j1 | 12.166 | 11.781 | 955.3 | 986.6 |
| Count-only regex -j4 | 16.547 | 17.013 | 702.4 | 683.2 |
| Count-only regex default (-j1) | 12.899 | 13.234 | 901.1 | 878.3 |

### POSIX digit comparisons

CPU 9, one thread, C locale, 24 alternating pairs per case. One file with
250000 LF-terminated rows, target-4x except every 101st (sparse) or second
(dense) row starting at zero, alternating target-42 and needle. Search
`needle|target-[[:digit:]][[:digit:]]` with plain output, -b or -c. Compare raw
stdout and exit status with rg 16.0.0 and GNU grep 3.11 -E.
Negative paired elapsed change means faster.

| Mode | Old ms | Trial ms | rg ms | grep ms | Old MiB/s | Trial MiB/s | rg MiB/s | grep MiB/s | Wins | Change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| sparse-plain | 9.767 | 5.369 | 11.324 | 5.675 | 244 | 443 | 210 | 420 | 24/24 | -46.6% |
| sparse-offset | 9.432 | 5.103 | 11.200 | 5.819 | 252 | 466 | 213 | 409 | 24/24 | -47.4% |
| sparse-count | 9.287 | 5.091 | 10.722 | 5.573 | 256 | 468 | 222 | 427 | 24/24 | -44.4% |
| dense-plain | 15.818 | 10.590 | 20.994 | 11.152 | 139 | 208 | 105 | 198 | 24/24 | -33.5% |
| dense-offset | 18.393 | 12.275 | 27.488 | 20.024 | 120 | 180 | 80 | 110 | 24/24 | -33.0% |
| dense-count | 12.046 | 7.139 | 16.629 | 8.482 | 183 | 309 | 133 | 260 | 24/24 | -41.4% |

Throughput relative to a8bc0d5 (one block ≈ 0.1×)

```text
sparse-plain        ██████████████████ 1.82×
sparse-offset       ██████████████████ 1.85×
sparse-count        ██████████████████ 1.82×
dense-plain         ███████████████ 1.49×
dense-offset        ███████████████ 1.50×
dense-count         █████████████████ 1.69×
```

### Controls

Plain fixed, explicit -e, fixed context, -i, regex nee[dx]le with and
without context, -P needle and fixed directory traversal. For unordered
multi-hit directory output compare sorted complete lines including LF.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11988120 | sparse-exact | 10.403 → 10.554 | 1099 → 1083 | 13/24 | -0.2% |
| 11988120 | sparse-explicit | 10.311 → 10.045 | 1109 → 1138 | 15/24 | -6.2% |
| 11988120 | sparse-context | 11.558 → 11.018 | 989 → 1038 | 17/24 | -3.1% |
| 11988120 | sparse-fold | 11.323 → 11.664 | 1010 → 980 | 11/24 | 1.2% |
| 11988120 | sparse-regex | 10.326 → 9.999 | 1107 → 1143 | 15/24 | -5.0% |
| 11988120 | sparse-regex-context | 11.460 → 11.503 | 998 → 994 | 12/24 | 0.7% |
| 11400000 | dense-exact | 33.078 → 32.172 | 329 → 338 | 12/24 | -0.4% |
| 11400000 | dense-explicit | 29.189 → 28.280 | 372 → 384 | 18/24 | -2.8% |
| 11400000 | dense-context | 63.559 → 65.055 | 171 → 167 | 11/24 | 0.4% |
| 11400000 | dense-fold | 31.317 → 29.939 | 347 → 363 | 18/24 | -2.1% |
| 11400000 | dense-regex | 33.285 → 34.077 | 327 → 319 | 9/24 | 1.1% |
| 11400000 | dense-regex-context | 72.284 → 68.739 | 150 → 158 | 13/24 | -0.9% |
| 11988120 | sparse-pcre | 11.618 → 11.455 | 984 → 998 | 15/24 | -1.6% |
| 11988120 | sparse-walk | 8.686 → 8.370 | 1316 → 1366 | 13/24 | -0.7% |
| 11400000 | dense-pcre | 33.623 → 34.366 | 323 → 316 | 13/24 | -1.6% |
| 11400000 | dense-walk | 28.250 → 28.208 | 385 → 385 | 15/24 | -2.1% |

### Randomized checks

CPU 9 for the first fixed and regex context checks, CPU 10 for the second
regex context check, CPUs 8–15 for mixed workloads and CPU 10 for the rest.
Times are medians per build. Paired changes are medians of per-pair
ratios, which can differ from the ratio of the individual medians.
72 pairs interleaved with 72 baseline-only self pairs per case.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 11400000 | dense-context-self | 62.203 → 62.947 | 175 → 173 | 34/72 | 1.2% |
| 11400000 | dense-context | 62.151 → 62.698 | 175 → 173 | 36/72 | 0.0% |
| 11400000 | dense-regex-context-self | 71.471 → 71.674 | 152 → 152 | 29/72 | 3.1% |
| 11400000 | dense-regex-context | 71.602 → 71.902 | 152 → 151 | 39/72 | -1.4% |
| 11400000 | dense-regex-context-self | 69.466 → 70.754 | 157 → 154 | 37/72 | -0.1% |
| 11400000 | dense-regex-context | 70.548 → 69.646 | 154 → 156 | 36/72 | -0.2% |
| 12187718 | mixed-fixed-1-self | 9.181 → 9.327 | 1266 → 1246 | 33/72 | 1.8% |
| 12187718 | mixed-fixed-1 | 9.200 → 9.103 | 1263 → 1277 | 43/72 | -1.8% |
| 12187718 | mixed-regex-1-self | 10.779 → 10.683 | 1078 → 1088 | 37/72 | -0.1% |
| 12187718 | mixed-regex-1 | 11.022 → 10.865 | 1055 → 1070 | 40/72 | -2.0% |
| 12187718 | mixed-fixed-count-1-self | 8.836 → 8.987 | 1315 → 1293 | 29/72 | 1.7% |
| 12187718 | mixed-fixed-count-1 | 8.908 → 8.634 | 1305 → 1346 | 38/72 | -1.6% |
| 12187718 | mixed-regex-count-1-self | 9.861 → 9.728 | 1179 → 1195 | 37/72 | -1.1% |
| 12187718 | mixed-regex-count-1 | 9.469 → 9.595 | 1228 → 1211 | 35/72 | 0.4% |
| 12187718 | mixed-fixed-4-self | 14.195 → 14.213 | 819 → 818 | 32/72 | 0.6% |
| 12187718 | mixed-fixed-4 | 14.398 → 14.345 | 807 → 810 | 32/72 | 1.2% |
| 12187718 | mixed-context-default-self | 12.354 → 12.127 | 941 → 958 | 43/72 | -2.8% |
| 12187718 | mixed-context-default | 12.121 → 12.035 | 959 → 966 | 35/72 | 0.0% |
| 11988120 | sparse-regex-context-self | 11.394 → 11.463 | 1003 → 997 | 38/72 | -0.3% |
| 11988120 | sparse-regex-context | 11.407 → 11.122 | 1002 → 1028 | 42/72 | -1.5% |
| 11400000 | dense-exact-self | 27.321 → 27.823 | 398 → 391 | 37/72 | -0.1% |
| 11400000 | dense-exact | 27.596 → 27.739 | 394 → 392 | 35/72 | 0.1% |
| 11400000 | dense-explicit-self | 29.093 → 29.293 | 374 → 371 | 34/72 | 0.1% |
| 11400000 | dense-explicit | 30.329 → 30.234 | 358 → 360 | 40/72 | -0.5% |
| 11400000 | dense-regex-self | 33.336 → 33.905 | 326 → 321 | 30/72 | 1.3% |
| 11400000 | dense-regex | 33.163 → 33.362 | 328 → 326 | 34/72 | 0.1% |
| 11988120 | sparse-explicit-self | 7.710 → 7.724 | 1483 → 1480 | 36/72 | -0.1% |
| 11988120 | sparse-explicit | 7.351 → 7.453 | 1555 → 1534 | 38/72 | -1.0% |
| 11988120 | sparse-context-self | 9.911 → 9.798 | 1154 → 1167 | 42/72 | -1.3% |
| 11988120 | sparse-context | 9.968 → 9.619 | 1147 → 1189 | 40/72 | -0.7% |
| 11400000 | dense-context-self | 63.904 → 64.583 | 170 → 168 | 35/72 | 0.6% |
| 11400000 | dense-context | 66.054 → 64.842 | 165 → 168 | 42/72 | -1.6% |
| 11400000 | dense-walk-self | 30.253 → 30.705 | 359 → 354 | 35/72 | 0.1% |
| 11400000 | dense-walk | 29.365 → 29.959 | 370 → 363 | 31/72 | 0.8% |
| 12187718 | mixed-context-4-self | 14.229 → 13.881 | 817 → 837 | 46/72 | -1.3% |
| 12187718 | mixed-context-4 | 14.197 → 13.957 | 819 → 833 | 40/72 | -1.0% |
| 12187718 | mixed-regex-count-4-self | 15.299 → 15.464 | 760 → 752 | 41/72 | -1.2% |
| 12187718 | mixed-regex-count-4 | 15.601 → 15.128 | 745 → 768 | 38/72 | -0.4% |
| 11988120 | sparse-pcre-self | 10.747 → 10.730 | 1064 → 1065 | 41/72 | -1.1% |
| 11988120 | sparse-pcre | 11.026 → 10.577 | 1037 → 1081 | 48/72 | -2.6% |
| 11988120 | sparse-walk-self | 8.089 → 8.255 | 1413 → 1385 | 34/72 | 1.2% |
| 11988120 | sparse-walk | 8.329 → 8.360 | 1373 → 1368 | 37/72 | -0.2% |
| 11400000 | dense-pcre-self | 33.062 → 31.989 | 329 → 340 | 45/72 | -1.4% |
| 11400000 | dense-pcre | 33.236 → 32.235 | 327 → 337 | 42/72 | -2.0% |
| 11988120 | sparse-fold-self | 8.281 → 8.240 | 1381 → 1388 | 39/72 | -0.8% |
| 11988120 | sparse-fold | 8.403 → 8.128 | 1361 → 1407 | 43/72 | -1.3% |
| 11988120 | sparse-regex-self | 8.488 → 8.595 | 1347 → 1330 | 36/72 | 0.0% |
| 11988120 | sparse-regex | 8.354 → 8.319 | 1369 → 1374 | 50/72 | -2.0% |
| 11400000 | dense-fold-self | 30.427 → 30.274 | 357 → 359 | 41/72 | -1.2% |
| 11400000 | dense-fold | 30.359 → 30.205 | 358 → 360 | 38/72 | -0.5% |

### Mixed-corpus follow-up

For the nine slower medians, repeat the same corpus, thread settings and
null output sink on CPUs 8–15. Verify sorted output bytes and exit status
before timing. Each case interleaves 72 pairs with 72 baseline self pairs.

| Bytes | Case | Median ms | MiB/s | Wins | Paired change |
| ---: | --- | ---: | ---: | ---: | ---: |
| 12187718 | null-context-1-self | 11.478 → 11.319 | 1013 → 1027 | 37/72 | -0.6% |
| 12187718 | null-context-1 | 11.432 → 11.655 | 1017 → 997 | 37/72 | -0.4% |
| 12187718 | null-fixed-4-self | 13.287 → 13.242 | 875 → 878 | 38/72 | -0.1% |
| 12187718 | null-fixed-4 | 13.391 → 13.279 | 868 → 875 | 50/72 | -1.6% |
| 12187718 | null-regex-4-self | 14.857 → 14.776 | 782 → 787 | 43/72 | -1.4% |
| 12187718 | null-regex-4 | 14.699 → 14.593 | 791 → 796 | 36/72 | 0.0% |
| 12187718 | null-context-4-self | 13.886 → 13.851 | 837 → 839 | 38/72 | -0.4% |
| 12187718 | null-context-4 | 13.736 → 13.645 | 846 → 852 | 37/72 | -0.2% |
| 12187718 | null-regex-count-4-self | 14.492 → 14.403 | 802 → 807 | 43/72 | -2.0% |
| 12187718 | null-regex-count-4 | 14.390 → 14.501 | 808 → 802 | 37/72 | -0.5% |
| 12187718 | null-regex-default-self | 10.307 → 10.495 | 1128 → 1107 | 34/72 | 0.2% |
| 12187718 | null-regex-default | 10.166 → 10.186 | 1143 → 1141 | 36/72 | -0.0% |
| 12187718 | null-context-default-self | 10.627 → 10.348 | 1094 → 1123 | 32/72 | 2.8% |
| 12187718 | null-context-default | 10.481 → 10.468 | 1109 → 1110 | 34/72 | 0.6% |
| 12187718 | null-fixed-count-default-self | 6.717 → 6.786 | 1730 → 1713 | 37/72 | -1.1% |
| 12187718 | null-fixed-count-default | 6.861 → 6.842 | 1694 → 1699 | 34/72 | 0.5% |
| 12187718 | null-regex-count-default-self | 9.069 → 8.869 | 1282 → 1311 | 35/72 | 0.3% |
| 12187718 | null-regex-count-default | 8.716 → 8.778 | 1334 → 1324 | 37/72 | -0.3% |

## Two literal patterns on 72c4221 (2026-12-30)

gg trailed ripgrep in all 15 cases. It exceeded GNU grep in dense regex
and in no-match regex with and without context. These results cover only
the two literals below. No search code changed in this measurement.

### Median end-to-end throughput in MiB/s

| Input | Search | gg | rg 16.0.0 | GNU grep 3.11 |
| --- | --- | ---: | ---: | ---: |
| sparse | fixed | 237.6 | 854.0 | 510.2 |
| sparse | regex | 508.6 | 1031.1 | 541.2 |
| sparse | context | 547.2 | 1062.3 | 554.4 |
| sparse | pcre | 94.0 | 521.2 | 642.7 |
| sparse | recursive | 313.0 | 1110.0 | 705.3 |
| dense | fixed | 256.5 | 446.9 | 400.6 |
| dense | regex | 408.2 | 433.2 | 392.3 |
| dense | context | 255.9 | 290.2 | 296.5 |
| dense | pcre | 65.6 | 345.0 | 412.1 |
| dense | recursive | 274.2 | 698.5 | 608.7 |
| miss | fixed | 308.2 | 1186.3 | 685.3 |
| miss | regex | 611.2 | 1285.6 | 565.4 |
| miss | context | 674.9 | 1284.3 | 565.5 |
| miss | pcre | 91.4 | 489.8 | 625.2 |
| miss | recursive | 258.3 | 950.5 | 505.8 |

Each block represents approximately 50 MiB/s, rounded to the nearest block.
The order within each row is gg, rg, GNU grep.

```text
sparse fixed     #####                     | #################         | ##########
sparse regex     ##########                | #####################     | ###########
sparse context   ###########               | #####################     | ###########
sparse pcre      ##                        | ##########                | #############
sparse recursive ######                    | ######################    | ##############
dense fixed      #####                     | #########                 | ########
dense regex      ########                  | #########                 | ########
dense context    #####                     | ######                    | ######
dense pcre       #                         | #######                   | ########
dense recursive  #####                     | ##############            | ############
miss fixed       ######                    | ########################  | ##############
miss regex       ############              | ##########################| ###########
miss context     #############             | ##########################| ###########
miss pcre        ##                        | ##########                | #############
miss recursive   #####                     | ###################       | ##########
```

### Workload and validation

Use CPU 9, LC_ALL=C, one worker and --no-mmap for gg and rg. Each input
has 192000 rows of 33 bytes (6336000 bytes total). Start each row with
`00000000 event `, append `target-4x`, then ` payload` and LF.
For sparse and dense inputs replace the middle field every 101 or 2 rows
respectively, starting at row zero and alternating `needle   ` (three
trailing spaces) with `target-42`. Miss keeps every near miss unchanged.

- Fixed uses `-F -e needle -e target-42`. Regex uses `needle|target-42`
  with -E for grep. Context adds -C1 to regex. PCRE uses -P on all tools.
- Recursive uses the fixed arguments and -c on six directories of eight
  consecutive 4000-row files each. Add -r for grep and --include-zero
  for gg and rg. This measures traversal with search and count output.
- Compare stdout bytes and status before timing, sorting whole count
  records only for traversal. All cases passed (status 0 for matches,
  1 for miss). Verify bytes and status again on every timed run.
- Randomize tool order (Python Random seed 724221), discard one warmup
  per tool, then take the median of 12 launches including startup and
  output to a regular file. Open and truncate before timing. Exclude
  verification and corpus generation. Discard the initial null-sink
  screen because GNU grep could avoid output work.

### Isolating the fixed-pattern gap

The same gg binary on the same inputs, randomized again with the same
protocol, produced identical bytes and statuses for all three forms.

| Input | Two fixed -e | Grouped regex | Plain regex |
| --- | ---: | ---: | ---: |
| sparse | 215.7 | 438.1 | 450.0 |
| dense | 239.0 | 373.8 | 385.8 |
| miss | 304.4 | 680.9 | 628.8 |

The grouped regex `(?:(?:needle)|(?:target-42))` matches the expression
built by `append_pattern_set` for these literals. It ran 1.56–2.24× as
fast as two fixed arguments. The CLI also sets `PatternSet` for multiple
patterns, excluding them from `regex_chunk_candidate_scan`. Isolate that
guard before attributing the whole gap to it. Keep multiline disabled
for any such experiment and check dense context before accepting changes.

## Two fixed literals through the grouped scanner (2026-12-30)

Against 789a672, the candidate kept the compiled grouped expression and
allowed it through the ordinary regex search gates for exactly two nonempty
printable ASCII fixed patterns. The trial excluded case folding, CRLF,
NUL records, multiline and non-default engines.

The candidate won all 216 pairs on the two-literal fixed, fixed-context
and recursive count workloads. Median paired elapsed time fell 33–53%
for fixed output, 22–59% for fixed context and 46–55% for recursive counts.
These results do not establish a speedup in other modes.

### Checks and controls

Use the previous two-literal corpus, regular-file sink and CPU 9 protocol.
Time only the two gg builds in random order after warmup. Add fixed context
with -C1. Verify output bytes and status against both references before
timing and against the expected output on each run. Compare whole recursive
count records after sorting. The 18 workloads passed, as did the two extra
dense controls with 24 explicit files, 25000 rows each, alternating
`row-000001 haystack` and `row-000002 needle` with increasing six-digit
indices. Use -n -C1, default mmap policy and either `nee[dx]le` (control)
or `-F needle` (literal).

All 480 CLI edge comparisons preserved baseline bytes and exit status.
Twelve cases differed from at least one reference with an empty pattern
followed by x, using -o or -w via repeated -e or a pattern file. In
particular, -w can miss a standalone x and return 1 instead of 0.
These cases are outside the changed path.

The table reports MiB/s from median run times, candidate wins and median
paired elapsed change. A positive change is slower. Follow-ups on CPU 9
cover all lower initial rates on the two-literal corpus. CPU 10 repeats
the dense regex context and dense -P checks alongside baseline pairs
(self). Both builds use identical PCRE2 helper binaries.

| Run | Mode | Baseline | Trial | Wins | Paired time |
| --- | --- | ---: | ---: | ---: | ---: |
| Initial | sparse-fixed | 278.6 | 557.0 | 24/24 | -52.79% |
| Initial | sparse-regex | 653.1 | 689.9 | 14/24 | -1.33% |
| Initial | sparse-context | 651.2 | 668.3 | 14/24 | -0.19% |
| Initial | sparse-pcre | 95.6 | 101.4 | 16/24 | -2.58% |
| Initial | sparse-recursive | 318.9 | 717.9 | 24/24 | -55.07% |
| Initial | sparse-fixedcontext | 281.8 | 671.2 | 24/24 | -58.40% |
| Initial | dense-fixed | 281.8 | 425.1 | 24/24 | -33.38% |
| Initial | dense-regex | 434.6 | 436.5 | 13/24 | -1.10% |
| Initial | dense-context | 264.3 | 268.6 | 15/24 | -0.96% |
| Initial | dense-pcre | 67.9 | 66.2 | 9/24 | 2.06% |
| Initial | dense-recursive | 281.0 | 519.0 | 24/24 | -45.53% |
| Initial | dense-fixedcontext | 210.4 | 267.3 | 24/24 | -21.60% |
| Initial | miss-fixed | 328.7 | 693.3 | 24/24 | -53.38% |
| Initial | miss-regex | 738.5 | 727.8 | 9/24 | 3.62% |
| Initial | miss-context | 796.4 | 790.9 | 13/24 | -0.75% |
| Initial | miss-pcre | 102.3 | 100.2 | 10/24 | 0.52% |
| Initial | miss-recursive | 292.7 | 664.5 | 24/24 | -54.42% |
| Initial | miss-fixedcontext | 301.1 | 726.5 | 24/24 | -59.24% |
| Dense | dense-control | 173.4 | 172.8 | 22/48 | 0.56% |
| Dense | dense-literal | 177.2 | 186.6 | 30/48 | -2.02% |
| Follow-up | dense-pcre | 69.2 | 67.5 | 31/72 | 1.40% |
| Follow-up | miss-regex | 746.1 | 758.2 | 34/72 | 0.40% |
| Follow-up | miss-context | 749.6 | 757.6 | 41/72 | -0.46% |
| Follow-up | miss-pcre | 101.5 | 100.4 | 36/72 | 0.05% |
| CPU 10 | dense-control-self | 184.5 | 181.5 | 31/72 | 0.80% |
| CPU 10 | dense-control-trial | 186.5 | 185.3 | 38/72 | -0.07% |
| CPU 10 | dense-pcre-self | 70.2 | 68.1 | 28/72 | 1.76% |
| CPU 10 | dense-pcre-trial | 67.9 | 66.4 | 31/72 | 0.57% |
| Balanced | pcre-balanced-9 | 68.4 | 68.4 | 26/60 | 1.78% |
| Balanced | pcre-balanced-10 | 69.6 | 69.0 | 30/60 | 0.17% |

Fixed workloads only, baseline on the left and trial on the right.
One block represents approximately 25 MiB/s.

```text
sparse-fixed         ###########     | ######################
sparse-recursive     #############   | #############################
sparse-fixedcontext  ###########     | ###########################
dense-fixed          ###########     | #################
dense-recursive      ###########     | #####################
dense-fixedcontext   ########        | ###########
miss-fixed           #############   | ############################
miss-recursive       ############    | ###########################
miss-fixedcontext    ############    | #############################
```

### Decision

Rejected. Dense -P median paired time increased in the initial run
(+2.06%), follow-up (+1.40%) and CPU 10 trial (+0.57%). Baseline
versus baseline also varied (+1.76% on CPU 10). For the final dense -P
check, put both builds and identical helpers in the same directory and
balance launch order with 30 ABBA and 30 BAAB blocks per CPU, shuffled.
Compare the two means within each block. Median paired time still rose
1.78% on CPU 9 and 0.17% on CPU 10. This does not isolate a causal
regression, but the trial did not clear the cross-mode acceptance gate.
The dense regex context result changed sign on CPU 10. Keep the existing
scanner selection. Do not retry this guard alone without new evidence.

## Record width on 748f815 (2026-12-30)

The same gg binary searched 8 MiB at two record widths with identical
match offsets. Across the six inputs, -P count had the largest proportional throughput
gap to rg in every input. For dense matches gg reached 204 and 375 MiB/s
with -P, versus 899 and 1892 for rg. This suggests profiling PCRE2 count
on short records. The experiment does not isolate per-record costs from
other engine or startup costs.

### Median end-to-end MiB/s

| Input | Mode | gg 64 B | rg 64 B | grep 64 B | gg 4096 B | rg 4096 B | grep 4096 B |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| sparse | fixed | 1197 | 1704 | 2819 | 1210 | 1840 | 2919 |
| sparse | regex | 723 | 978 | 634 | 776 | 1061 | 785 |
| sparse | context | 840 | 1229 | 838 | 896 | 1071 | 880 |
| sparse | pcre | 192 | 785 | 1026 | 243 | 1374 | 1786 |
| sparse | tree | 1082 | 1588 | 2497 | 1062 | 1511 | 2605 |
| dense | fixed | 1483 | 2221 | 3757 | 1436 | 2245 | 3581 |
| dense | regex | 1047 | 1398 | 869 | 1218 | 1808 | 1694 |
| dense | context | 938 | 1149 | 789 | 707 | 727 | 611 |
| dense | pcre | 204 | 899 | 1148 | 375 | 1892 | 2535 |
| dense | tree | 1280 | 1710 | 2936 | 1289 | 1870 | 2640 |
| miss | fixed | 1229 | 1871 | 3209 | 1265 | 1891 | 3377 |
| miss | regex | 959 | 1319 | 854 | 985 | 1327 | 1070 |
| miss | context | 899 | 1268 | 827 | 899 | 1362 | 1044 |
| miss | pcre | 209 | 896 | 1085 | 306 | 1619 | 2120 |
| miss | tree | 1591 | 2073 | 3582 | 1531 | 2231 | 3678 |

### gg throughput relative to rg

Each block represents approximately five percentage points, rounded.
Columns show 64-byte and 4096-byte rows respectively.

```text
sparse fixed    ##############        | #############
sparse regex    ###############       | ###############
sparse context  ##############        | #################
sparse pcre     #####                 | ####
sparse tree     ##############        | ##############
dense fixed     #############         | #############
dense regex     ###############       | #############
dense context   ################      | ###################
dense pcre      #####                 | ####
dense tree      ###############       | ##############
miss fixed      #############         | #############
miss regex      ###############       | ###############
miss context    ##############        | #############
miss pcre       #####                 | ####
miss tree       ###############       | ##############
```

### Interpretation and reproduction

Wider dense records changed gg fixed count from 1483 to 1436 MiB/s
and regex count from 1047 to 1218 MiB/s. Dense context fell from 938 to
707 MiB/s while output grew from 199677 to 8388608 bytes. The latter
includes the cost of writing more data. These are workload comparisons
on one build. No scanner change was tested.

- Repeat `event target-4x` plus 49 spaces 131072 times. Replace the x
  with 2 starting at zero-based block 64, then every 2048 blocks for
  sparse or 128 for dense. Miss has no substitutions. Set the last byte
  of each 64- or 4096-byte record to LF. Expected counts are 64, 1024
  and 0 respectively.
- Fixed uses `-F -c target-42`. Regex uses `-c 'target-[0-9]{2}'`
  with -E for GNU grep. Context replaces -c with -C1. PCRE adds -P
  to regex count in place of -E. Tree uses recursive fixed count on
  32 consecutive 256 KiB slices, eight per directory. Use -r for grep
  and --include-zero on all gg and rg counts.
- CPU 9, LC_ALL=C, gg and rg 16.0.0 with -j1 --no-mmap, GNU grep 3.11.
  Warm each command once. Shuffle two copies of all six tool orders
  and balance which width runs first (Python Random seed 748815).
  Time launch through exit to a regular file opened before timing.
  Divide 8 MiB by median seconds over 12 runs per tool and input.
- All 30 cases matched stdout and status across tools, sorting whole
  records only for tree counts. Verify each timed output against the
  warmup outside timing. All 1080 timed launches passed.

## Empty-first whole-word fix controls (2026-12-30)

Compared the correctness fix with 46b583c on the same two-literal
workloads and dense controls described in the fixed-pair trial above.
The rejected scanner change remains excluded. No speedup is claimed.
The fixed input for the reported bug has different correct output, so
it is covered by CLI tests instead of a throughput comparison.

All 18 corpus cases and both dense controls matched rg and GNU grep
on output and status, sorting whole recursive count records only.
CPU 9, regular file output, randomized pairs with one warmup, equal
PCRE2 helpers. Throughput uses median elapsed time. Paired time is
the median of per-pair percentage changes, positive for slower runs.

| Run | Mode | Old MiB/s | New MiB/s | Wins | Paired time |
| --- | --- | ---: | ---: | ---: | ---: |
| matrix | sparse-fixed | 274.7 | 278.1 | 14/24 | -1.64% |
| matrix | sparse-regex | 683.1 | 678.9 | 11/24 | 0.77% |
| matrix | sparse-context | 695.8 | 710.5 | 15/24 | -0.82% |
| matrix | sparse-pcre | 100.0 | 92.6 | 7/24 | 4.29% |
| matrix | sparse-recursive | 333.7 | 332.9 | 11/24 | 0.48% |
| matrix | sparse-fixedcontext | 307.4 | 308.5 | 14/24 | -0.66% |
| matrix | dense-fixed | 272.8 | 274.7 | 13/24 | -1.65% |
| matrix | dense-regex | 446.2 | 455.3 | 15/24 | -1.21% |
| matrix | dense-context | 279.9 | 282.2 | 15/24 | -0.29% |
| matrix | dense-pcre | 74.6 | 74.7 | 10/24 | 0.40% |
| matrix | dense-recursive | 304.6 | 298.4 | 12/24 | -0.05% |
| matrix | dense-fixedcontext | 218.8 | 219.8 | 15/24 | -0.46% |
| matrix | miss-fixed | 370.6 | 371.3 | 11/24 | 0.49% |
| matrix | miss-regex | 718.9 | 735.6 | 17/24 | -2.39% |
| matrix | miss-context | 729.9 | 741.2 | 14/24 | -3.37% |
| matrix | miss-pcre | 108.0 | 108.5 | 10/24 | 0.80% |
| matrix | miss-recursive | 288.6 | 292.2 | 12/24 | -0.52% |
| matrix | miss-fixedcontext | 274.1 | 295.7 | 12/24 | -0.31% |
| dense | dense-control | 173.8 | 174.5 | 22/48 | 1.12% |
| dense | dense-literal | 190.5 | 190.5 | 21/48 | 1.01% |
| follow | sparse-regex | 755.9 | 759.9 | 45/72 | -1.78% |
| follow | sparse-pcre | 101.8 | 103.8 | 43/72 | -0.84% |
| follow | sparse-recursive | 319.5 | 316.8 | 40/72 | -0.70% |
| follow | dense-pcre | 70.9 | 69.2 | 34/72 | 0.07% |
| follow | dense-recursive | 276.7 | 279.4 | 36/72 | 0.07% |
| follow | miss-fixed | 332.8 | 344.8 | 40/72 | -0.87% |
| follow | miss-pcre | 99.2 | 102.7 | 37/72 | -0.26% |

The largest initial slowdown, sparse -P (+4.29%), reversed in the
72-pair check (-0.84%). Dense -P and dense recursive count each had
a +0.07% follow-up median. The 24-file dense regex and fixed context
controls had +1.12% and +1.01% paired changes, with little difference
in median throughput. These short runs cannot rule out small effects.

Follow-up median paired elapsed change, one block per 0.1 percentage
point rounded, with the sign shown for each mode.

```text
sparse-regex       -##################
sparse-pcre        -########
sparse-recursive   -#######
dense-pcre         +#
dense-recursive    +#
miss-fixed         -#########
miss-pcre          -###
```

## Short-record count profiles and reader flags (2026-12-30)

Keep the existing defaults. On 8474250, switching gg from `--no-mmap`
to `--mmap` reduced median paired time for dense regex counts by 6.85%
but increased it for dense and no-match recursive counts by 6.03% and
2.82%. For -P counts the paired change was +1.65% dense and -0.29%
without hits. This tests the two CLI settings on text data. It does
not establish which operating-system read mechanism handled each file.

### End-to-end MiB/s

B means `--no-mmap`, M means `--mmap`. Wins count faster M launches
for gg. The last column gives median paired elapsed change for gg,
positive for slower M runs. The rates use separate medians and can
differ in direction from the paired statistic.

| Corpus | Mode | gg B | gg M | rg B | rg M | grep | M wins | Time |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| dense | fixed | 1232.1 | 1263.7 | 1933.9 | 2145.8 | 3133.3 | 18/30 | -3.43% |
| dense | regex | 835.2 | 886.9 | 1160.0 | 1353.5 | 708.2 | 24/30 | -6.85% |
| dense | context | 911.5 | 949.8 | 1219.2 | 1406.2 | 801.5 | 14/30 | 0.89% |
| dense | pcre | 212.7 | 211.9 | 894.4 | 987.2 | 1108.7 | 13/30 | 1.65% |
| dense | tree | 1443.5 | 1320.1 | 1928.0 | 1857.8 | 3010.6 | 8/30 | 6.03% |
| miss | fixed | 1482.4 | 1404.0 | 2247.0 | 2498.8 | 3708.7 | 12/30 | 4.53% |
| miss | regex | 962.5 | 986.6 | 1336.0 | 1570.8 | 831.9 | 18/30 | -2.59% |
| miss | context | 1008.3 | 1021.1 | 1368.1 | 1619.5 | 824.0 | 17/30 | -2.46% |
| miss | pcre | 215.0 | 219.8 | 944.5 | 1048.8 | 1188.5 | 16/30 | -0.29% |
| miss | tree | 1543.4 | 1447.1 | 2002.3 | 1994.8 | 3481.3 | 11/30 | 2.82% |

### Native -P count samples

The following bars show the inclusive share of samples in
`pcre2_match_8` (one block per two percentage points).

```text
   64 B  #######################################       156/201  77.61%
 4096 B  ############################################  149/168  88.69%
```

The inclusive share for `gs_os_read_file_range` was 2.49% and 7.14%
respectively. The match call dominates both profiles. These samples
cannot separate invocation overhead from work inside the PCRE2 engine.
The earlier rejected JIT and native matching changes remain excluded.

### Method

- Reuse the record-width recipe above with 64-byte dense and no-match
  rows, 8 MiB each. Use the same five commands, including context
  output and recursive fixed counts over 32 slices. CPU 9, LC_ALL=C,
  one worker. Compare gg and rg with each flag and GNU grep as a
  common reference. Warm each command once, then shuffle five commands
  and rotate through all five starting positions in each of six blocks
  (Python Random seed 748815). Time launch to exit with regular-file
  output, checking bytes after each run. Sort only recursive count
  records. All 1500 timed launches matched bytes and status. Counts
  totaled 1024 or zero as expected.
- For sampling use the dense 64- and 4096-byte inputs with the same
  match offsets. Verify gg, its native helper, rg and GNU grep with 64
  repeated paths, filename prefixes and `-P -c 'target-[0-9]{2}'`.
  Profile the helper directly with `-j1 --no-mmap` and gprofng
  `collect app -p 1`. Initial profiles yielded only 20 and 8 samples.
  Reuse the verified files for 640 and 1280 path arguments respectively,
  verifying all output counts. Different repeat counts serve sampling
  only. No throughput comparison uses those collection times.

## Unicode mode and PCRE2 count cost (2026-12-30)

Keep Unicode enabled by default. On 2c14c58, byte mode reduced median
paired elapsed time for gg PCRE2 counts by 21.06% on dense ASCII records
and 19.48% on misses, winning all 60 pairs. Even in byte mode, gg trailed
rg on these counts. Changing the default would break compatibility.
For a UTF-8 file containing `é` and LF, both gg and rg printed the line
and exited 0 with `--unicode -P '^\w$'`. With `--no-unicode` both printed
nothing and exited 1. Exclude that unequal workload from timing.

### Five-mode ASCII controls

U and B mean `--unicode` and `--no-unicode`. Rates in MiB/s use median
elapsed times. Wins and time change compare B against U within each gg
pair. Positive means slower. Separate medians and paired changes can
differ in direction. No consistent benefit appeared outside -P.

| Corpus | Mode | gg U | gg B | rg U | rg B | grep | B wins | Paired time |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| dense | fixed | 1422.5 | 1413.4 | 2204.5 | 2046.5 | 3544.5 | 16/30 | -0.37% |
| dense | regex | 1039.2 | 1037.9 | 1388.5 | 1374.4 | 856.4 | 11/30 | 0.98% |
| dense | context | 1076.9 | 1110.5 | 1422.3 | 1417.8 | 878.3 | 18/30 | -3.77% |
| dense | pcre | 204.3 | 266.7 | 913.8 | 908.7 | 1139.8 | 30/30 | -21.06% |
| dense | tree | 1608.1 | 1596.5 | 2177.0 | 2195.2 | 3524.9 | 16/30 | -1.27% |
| miss | fixed | 1415.2 | 1433.6 | 2137.5 | 2185.3 | 3714.2 | 20/30 | -3.87% |
| miss | regex | 957.0 | 986.2 | 1429.0 | 1365.5 | 850.5 | 17/30 | -2.62% |
| miss | context | 1056.4 | 1058.9 | 1480.7 | 1402.8 | 889.9 | 13/30 | 0.31% |
| miss | pcre | 196.6 | 247.3 | 871.7 | 873.0 | 1088.6 | 30/30 | -19.48% |
| miss | tree | 1530.4 | 1527.4 | 2066.6 | 2103.4 | 3411.8 | 15/30 | -0.74% |

### Separating UTF decoding from Unicode character properties

For gg `-P -c`, compare the default with four `--no-unicode` runs using
the same expression and one of four prefixes (none, `(*UTF)`, `(*UCP)`,
`(*UTF)(*UCP)`). Values are MiB/s. The last column compares plain byte
mode to default, using median paired elapsed time.

| Corpus | Row bytes | Default | Byte | UTF only | UCP only | Both | Paired time |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| dense | 64 | 196.5 | 241.5 | 193.4 | 237.0 | 193.6 | -19.56% |
| dense | 4096 | 377.5 | 491.4 | 379.0 | 499.7 | 373.9 | -24.42% |
| miss | 64 | 216.4 | 268.9 | 213.7 | 265.4 | 216.6 | -20.12% |
| miss | 4096 | 301.2 | 390.1 | 295.4 | 389.8 | 298.2 | -22.67% |

Dense 64-byte PCRE2 count throughput, one block per 10 MiB/s.

```text
Default   ####################      196.5
Byte      ########################  241.5
UTF only  ###################       193.4
UCP only  ########################  237.0
Both      ###################       193.6
```

Across all four inputs, the throughput difference tracked the UTF flag.
These runs do not distinguish validation from other UTF processing.
The expression uses ASCII digits explicitly. This comparison cannot
establish the cost of property lookups for Unicode character classes.

### Reproduction

Use the 8 MiB dense and no-match inputs from the record-width recipe
above. Repeat the preceding five-mode reader experiment with 64-byte
records, fixing `--no-mmap` and varying Unicode mode instead. Keep GNU
grep 3.11 as a single common reference. Use CPU 9, LC_ALL=C, one
worker, regular-file output and 30 runs per command after warmup.
Shuffle and rotate the five launch positions as before, with seed 21458.
Check exact bytes and exit status outside timing, sorting only whole
recursive count records. All 1500 launches passed.

For the flag comparison, repeat the launch protocol on 64- and 4096-byte
records. Use `target-[0-9]{2}` with filename output disabled by the single
input path. Include zero counts on gg and rg 16.0.0. Check rg and GNU
grep before timing each input. All 600 timed gg launches printed 1024
with status 0 for dense input or 0 with status 1 for misses.

## UTF-8 placement at constant byte counts (2026-12-30)

On 66391d0, spreading the same UTF-8 text over more rows changed gg
dense PCRE2 count time by −2.73% and dense recursive fixed count time
by +4.26% on CPU 9. Both effects changed direction on CPU 10. These
measurements give no consistent reason to select a search strategy
based on how many rows contain multibyte characters. No change to the
matcher or Unicode defaults was made.

### Paired end-to-end measurements

C means clustered, S means spread. Rates in MiB/s use median elapsed
time. Wins count faster S launches for gg. The final column is the
median of the individual gg time changes from C to S, positive for
slower S runs. Its direction can differ from the two separate medians.

| Input | Mode | gg C | gg S | rg C | rg S | grep C | grep S | S wins | Time |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| dense | fixed | 1508.8 | 1519.0 | 2295.6 | 2251.3 | 3976.1 | 3963.1 | 15/30 | 1.34% |
| dense | regex | 1103.4 | 1088.0 | 1520.3 | 1534.0 | 901.7 | 916.2 | 12/30 | 1.58% |
| dense | context | 1010.8 | 975.0 | 1321.7 | 1354.1 | 839.6 | 855.6 | 15/30 | 0.10% |
| dense | pcre | 211.8 | 217.2 | 943.2 | 937.5 | 1198.5 | 1193.4 | 22/30 | -2.73% |
| dense | tree | 1589.5 | 1561.7 | 2153.2 | 2229.4 | 3608.9 | 3459.3 | 12/30 | 4.26% |
| miss | fixed | 1673.4 | 1660.4 | 2467.6 | 2475.3 | 4076.3 | 4134.2 | 14/30 | 0.64% |
| miss | regex | 1057.9 | 1037.1 | 1428.7 | 1413.0 | 873.6 | 872.2 | 11/30 | 1.79% |
| miss | context | 1054.8 | 1071.8 | 1434.5 | 1467.3 | 860.6 | 870.8 | 18/30 | -1.73% |
| miss | pcre | 198.1 | 203.9 | 910.6 | 896.7 | 1158.6 | 1119.2 | 18/30 | -0.99% |
| miss | tree | 1514.5 | 1494.7 | 2016.1 | 2064.0 | 3317.7 | 3443.4 | 17/30 | -2.50% |

### Dense follow-up on CPU 10

Each block compares gg on the two layouts and gg on the clustered
input twice (self). Balance the order of pairs and the order within
pairs using all four combinations 18 times each, shuffled with seed
66391. The self comparison measures variation even on identical files.

| Mode | Second input | First MiB/s | Second MiB/s | Second wins | Paired time |
| --- | --- | ---: | ---: | ---: | ---: |
| pcre | self | 211.6 | 212.6 | 38/72 | -0.81% |
| pcre | spread | 214.2 | 218.7 | 35/72 | 0.22% |
| tree | self | 1581.3 | 1535.6 | 22/72 | 3.18% |
| tree | spread | 1542.9 | 1524.9 | 40/72 | -0.42% |

Dense gg median paired time change, one block per 0.25 percentage
points rounded. Left is faster on spread, right is slower.

```text
CPU  9 pcre  ###########|                   -2.73%
CPU  9 tree             |#################  4.26%
CPU 10 pcre             |#                  0.22%
CPU 10 tree           ##|                   -0.42%
```

### Reproduction and parity

- Use the 8 MiB, 64-byte dense and no-match inputs from the record-width
  recipe. Keep Unicode enabled, CPU 9, LC_ALL=C, one worker, --no-mmap
  for gg and rg 16.0.0. Use the same fixed and regex counts, regex
  context, PCRE2 count and 32-file recursive fixed count commands.
- In each 128-row block leave zero-based rows 60 through 67 unchanged.
  Number the remaining 120 rows from zero. At byte offset 24 replace
  spaces with eight UTF-8 copies of é on every eighth eligible row for
  C, or one copy on each eligible row for S. Both layouts contain 122880
  copies and have equal byte histograms. Match offsets and the adjacent
  context rows stay unchanged.
- Warm each command and check against GNU grep 3.11 on C. For each
  mode shuffle five copies of all six tool orders and independently
  shuffle 15 starts of each layout (Python Random seed 748815).
  Run the layouts consecutively for each tool. Time launch to exit,
  opening the regular output file before timing. Check stdout bytes
  afterward, sorting whole recursive count records only. Require status
  0 on dense input and 1 on misses, with count totals of 1024 and 0.
  All 1800 timed launches and 576 follow-up launches passed.

## PCRE2 singleton ASCII classes (2026-12-30)

**Rejected.** Decoding printable single-member classes and routing
eligible positional literals through fixed search won all 288 pairs
for `-P 'target-[4][2]'`. Dense two-pattern fixed context took 3.33%
longer in the screen and 2.96% longer on follow-up. Sparse regex
context also slowed twice. Regex misses reversed direction. Keep the
8009858 implementation. These measurements do not establish why the
unrelated modes changed.

### End-to-end results

Rates use median launch-to-exit time. Paired time is the median of
100 × (trial seconds / baseline seconds − 1) within each pair.
Negative means faster. The two statistics can differ in direction.

| Workload | 8009858 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| sparse-fixed | 342.1 | 334.8 | +1.28% | 8/24 |
| sparse-regex | 591.4 | 598.8 | -1.00% | 13/24 |
| sparse-context | 643.2 | 644.5 | +1.62% | 10/24 |
| sparse-pcre | 99.9 | 96.2 | +0.90% | 10/24 |
| sparse-recursive | 299.1 | 296.6 | +3.01% | 7/24 |
| sparse-fixedcontext | 287.3 | 285.6 | -1.71% | 14/24 |
| sparse-single | 244.3 | 866.7 | -72.38% | 24/24 |
| sparse-singlecount | 242.8 | 813.2 | -71.17% | 24/24 |
| sparse-singlectx | 215.1 | 566.3 | -62.09% | 24/24 |
| sparse-direct | 232.0 | 1240.4 | -81.69% | 24/24 |
| dense-fixed | 263.0 | 268.0 | +1.19% | 10/24 |
| dense-regex | 422.8 | 418.3 | +0.96% | 11/24 |
| dense-context | 262.6 | 266.8 | -1.87% | 14/24 |
| dense-pcre | 66.8 | 67.3 | +1.70% | 10/24 |
| dense-recursive | 301.5 | 286.8 | +4.49% | 7/24 |
| dense-fixedcontext | 197.3 | 194.6 | +3.33% | 10/24 |
| dense-single | 133.0 | 556.6 | -77.94% | 24/24 |
| dense-singlecount | 191.1 | 696.1 | -72.19% | 24/24 |
| dense-singlectx | 110.6 | 254.6 | -57.82% | 24/24 |
| dense-direct | 120.1 | 702.0 | -81.68% | 24/24 |
| miss-fixed | 341.9 | 347.2 | +0.44% | 10/24 |
| miss-regex | 581.1 | 562.5 | +3.91% | 2/24 |
| miss-context | 660.2 | 681.8 | +0.96% | 12/24 |
| miss-pcre | 92.7 | 96.9 | -1.92% | 14/24 |
| miss-recursive | 311.3 | 305.2 | +2.83% | 5/24 |
| miss-fixedcontext | 253.6 | 272.1 | -3.94% | 17/24 |
| miss-single | 230.5 | 805.0 | -72.54% | 24/24 |
| miss-singlecount | 224.1 | 748.0 | -71.33% | 24/24 |
| miss-singlectx | 219.9 | 709.5 | -69.28% | 24/24 |
| miss-direct | 222.4 | 1167.2 | -81.09% | 24/24 |
| dense-control | 177.0 | 174.6 | +1.04% | 23/48 |
| dense-literal | 178.1 | 178.0 | +1.37% | 20/48 |

Singleton throughput relative to baseline, one # per 0.25×.

```text
sparse-single       ##############            3.55x
sparse-singlecount  #############             3.35x
sparse-singlectx    ###########               2.63x
sparse-direct       #####################     5.35x
dense-single        #################         4.18x
dense-singlecount   ###############           3.64x
dense-singlectx     #########                 2.30x
dense-direct        #######################   5.85x
miss-single         ##############            3.49x
miss-singlecount    #############             3.34x
miss-singlectx      #############             3.23x
miss-direct         #####################     5.25x
```

### Follow-up

Repeat the 24-pair workloads where either statistic indicated a loss.
Keep the original measurements separate.

| Workload | 8009858 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| sparse-fixed | 347.9 | 348.3 | +0.33% | 35/72 |
| sparse-context | 727.6 | 712.3 | +1.74% | 26/72 |
| sparse-pcre | 104.2 | 107.3 | +0.36% | 34/72 |
| sparse-recursive | 321.8 | 316.7 | +0.97% | 27/72 |
| sparse-fixedcontext | 262.9 | 264.8 | -0.39% | 41/72 |
| dense-fixed | 286.8 | 285.8 | +0.47% | 35/72 |
| dense-regex | 440.3 | 442.6 | -0.08% | 36/72 |
| dense-pcre | 66.5 | 65.7 | +0.84% | 34/72 |
| dense-recursive | 282.0 | 283.9 | +0.55% | 35/72 |
| dense-fixedcontext | 175.3 | 172.7 | +2.96% | 27/72 |
| miss-fixed | 359.0 | 355.2 | +1.24% | 24/72 |
| miss-regex | 711.8 | 731.6 | -2.80% | 43/72 |
| miss-context | 748.5 | 755.2 | -0.59% | 40/72 |
| miss-recursive | 322.9 | 320.6 | +0.44% | 34/72 |

### Reproduction and correctness

- Compare 8009858 and the trial with their own matching PCRE2 helpers.
  Exclude a preliminary run that reused an old helper. Pin CPU 9,
  `LC_ALL=C`, `RIPGREP_THREADS=1` for the flat and tree matrix.
  Shuffle each pair with Python Random(724221) after seeding once
  per run, including one discarded warm-up pair per workload.
  Open a regular output file before timing and check it afterward.
- Generate 192,000 LF lines of `00000000 event target-4x payload`
  (6,336,000 bytes). Starting at index zero replace target-4x every
  101st row (sparse), every second row (dense) or never (miss).
  Alternate needle padded with three spaces and target-42, needle first.
- Use `-j1 --no-mmap` on gg and rg except direct. Fixed uses
  `-F -e needle -e target-42`, regex uses `needle|target-42` (grep -E),
  pcre adds -P to the alternation. Context and fixedcontext add -C1
  to regex and fixed respectively. Recursive counts fixed matches on
  six directories of eight 4,000-line files each. Use grep -r and
  request --include-zero on gg and rg for counts.
- Single uses the singleton pattern above. Singlecount adds -c with
  zero counts, singlectx adds -C1 and direct uses only -P and the
  pattern. Dense-control and dense-literal instead use 24 explicit
  files with 25,000 rows each (11,400,000 bytes). Format rows 1 to
  600,000 as `row-%06d %s` plus LF, needle on even rows and haystack
  on odd rows. Use -n -C1 with `nee[dx]le` or `-F needle` respectively,
  adding -j1 --no-heading for gg and rg.
- Both builds matched rg and GNU grep stdout and status on every
  workload, sorting only recursive count records. Require empty
  stderr, status 1 for misses and 0 otherwise. All 3,648 timed
  launches matched. Another 485 class/flag cases matched all four
  tools and 104 boundary cases matched both builds and rg. The
  existing eight whole-word differences remain outside this matrix.

## Match spacing at constant output (2026-12-30)

On 6e7da19, changing hit spacing alone did not reliably predict PCRE2
count time. On CPU 9, gg took 8.58% longer for bursts, winning 8/24 pairs.
On CPU 10, the paired change was -0.67% (29/48 wins). Both runs showed
a substantial -P gap to rg on both layouts. No scanner change justified.

### Median MiB/s on CPU 9

Each cell lists gg / rg / GNU grep. Dense and miss are separate controls.

| Mode | Steady | Burst | Dense | Miss |
|---|---:|---:|---:|---:|
| fixed | 1267.2 / 1865.5 / 2831.4 | 1285.7 / 1859.5 / 2686.7 | 1245.8 / 1317.9 / 1586.2 | 1337.2 / 1957.9 / 3331.3 |
| regex | 884.9 / 1222.1 / 738.0 | 893.6 / 1165.0 / 736.7 | 718.7 / 894.4 / 842.7 | 913.2 / 1311.7 / 739.3 |
| context | 701.4 / 846.2 / 647.9 | 681.6 / 839.6 / 649.6 | 417.4 / 428.0 / 399.3 | 967.2 / 1331.5 / 818.6 |
| pcre | 199.9 / 828.7 / 1057.4 | 188.6 / 887.6 / 1060.1 | 184.2 / 812.3 / 1029.7 | 203.4 / 837.2 / 1056.4 |
| tree | 1563.5 / 2224.4 / 3162.5 | 1554.1 / 2192.8 / 3203.6 | 1482.7 / 1542.6 / 1757.1 | 1630.3 / 2225.9 / 3569.7 |

Steady gg throughput relative to rg, one # per five percentage points.

```text
fixed    ##############       67.9%
regex    ##############       72.4%
context  #################    82.9%
pcre     #####                24.1%
tree     ##############       70.3%
```

On CPU 10 the PCRE2 rates were 227.2 / 959.8 / 1215.7 steady
and 226.2 / 965.0 / 1240.5 burst. Paired changes use the median of
100 × (burst time / steady time − 1).

### Reproduction

- Create 131072 rows of `event target-4x payload`, right-padded with
  spaces to 63 bytes plus LF. Replace 4x with 42 on zero-based rows
  where i % 16 = 2 for steady, or i % 256 < 64 and i % 4 = 2 for
  burst. Both have 8192 hits and identical -C1 bytes. Dense hits on
  every even row and miss has none. Tree uses 32 consecutive 4096-row
  files named 00 through 31 under tree.
- Set LC_ALL=C. Use gg and rg 16.0.0 with -j1 --no-mmap and
  --include-zero for counts. Use GNU grep 3.11 with -E for ordinary
  regex. Fixed and tree use -F target-42, tree adds -r for grep.
  Regex, context and pcre use `target-[0-9][0-9]`, pcre adds -P.
  Count with -c except context, which uses -C1.
- Warm each command once. Shuffle four copies of all permutations of
  gg, rg, grep with Python Random(63019). For each order shuffle
  steady, burst, dense, miss once and run those layouts for each tool.
  Repeat only pcre on CPU 10 with steady and burst, seed 63020 and
  eight copies. Time launch to exit using an already-open regular file.
- All 1440 timed launches and 288 follow-ups matched GNU grep stdout
  and exit status (1 on misses, 0 otherwise), with empty stderr. Sort
  whole tree count records only. Validate counts and context hit totals
  before timing. Rates include startup and use 8 MiB per launch.

## PCRE2 counts with an ASCII prefix and two digits (2026-12-30)

For eligible single-worker `-P -c` searches the Goose helper now uses
the ordinary regex scanner for a prefix of 1–64 ASCII letters, digits,
underscores or hyphens followed by `[0-9][0-9]` or `[0-9]{2}`. The CLI
still dispatches the helper. Case folding, sets, multiline, explicit
line or word boundaries and other complex searches skip this route.

The two spellings won all 384 pairs against e21412d. This result
does not generalize to arbitrary PCRE2 expressions. The earlier
singleton-class optimization remains excluded.

### Correctness

With a raw FF byte before or after target-42 on the same line, the
baseline UTF matcher missed the hit (count 0, exit 1). Both spellings
now produce count 1 and exit 0 like rg. The helper regression fixture
counts three matching lines including two malformed records. The
144-case comparison against rg and GNU grep covered four prefix
lengths, both spellings, default and byte modes, and nine inputs
including empty files, non-ASCII digits and a 1 MiB split. All passed,
including 16 corrections to the baseline. This does not resolve
malformed UTF-8 handling for general PCRE2 patterns.

### Matched CLI results

Use the preceding match-spacing inputs and flags. Compare the same
commands on baseline and trial, checking each against rg and GNU grep.
Add two -P counts, braced for `target-[0-9]{2}` and alt for
`target-(?:42|39)`. The latter stays on native PCRE2. Use one warmup,
then shuffle equal copies of both build orders with Python Random(63019)
per run. For each pair shuffle the four layouts and run the same order
for both builds. Check all 8,064 timed launches for exact stdout
(sorting recursive count records only), empty stderr and status 0
or 1 as appropriate. All passed. Rates use 8 MiB divided by median
elapsed seconds. Paired time is the median of 100 × (trial / baseline
elapsed − 1). Negative values mean less time.

CPU 9, 24 pairs per layout. One # represents 0.2× baseline throughput.

```text
pcre-steady     ##################    3.57x
pcre-burst      ###################   3.72x
pcre-dense      #################     3.42x
pcre-miss       ###################   3.82x
braced-steady   ###################   3.79x
braced-burst    ###################   3.89x
braced-dense    ###################   3.71x
braced-miss     ##################    3.61x
```

| Workload | e21412d MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed-steady | 1558.1 | 1706.7 | -0.59% | 13/24 |
| fixed-burst | 1527.7 | 1568.7 | -0.98% | 13/24 |
| fixed-dense | 1414.4 | 1475.4 | +2.32% | 11/24 |
| fixed-miss | 1596.7 | 1668.6 | -4.31% | 18/24 |
| regex-steady | 1028.1 | 1013.6 | +1.16% | 10/24 |
| regex-burst | 1011.1 | 1050.2 | -2.63% | 13/24 |
| regex-dense | 895.6 | 880.0 | -0.89% | 14/24 |
| regex-miss | 1050.0 | 1025.2 | +1.89% | 10/24 |
| context-steady | 769.5 | 762.8 | +1.18% | 9/24 |
| context-burst | 792.1 | 790.0 | +4.67% | 8/24 |
| context-dense | 451.3 | 458.3 | -1.54% | 13/24 |
| context-miss | 1061.4 | 1077.1 | -0.03% | 12/24 |
| pcre-steady | 220.5 | 787.2 | -72.78% | 24/24 |
| pcre-burst | 214.8 | 799.5 | -73.57% | 24/24 |
| pcre-dense | 211.6 | 723.0 | -69.77% | 24/24 |
| pcre-miss | 215.7 | 823.3 | -72.65% | 24/24 |
| tree-steady | 1803.1 | 1733.2 | +0.07% | 12/24 |
| tree-burst | 1758.6 | 1783.0 | -0.83% | 14/24 |
| tree-dense | 1614.5 | 1619.7 | -0.20% | 12/24 |
| tree-miss | 1812.4 | 1778.5 | +1.67% | 8/24 |
| alt-steady | 216.4 | 206.9 | +3.89% | 7/24 |
| alt-burst | 214.2 | 207.7 | +1.25% | 11/24 |
| alt-dense | 196.9 | 199.2 | -2.25% | 16/24 |
| alt-miss | 210.3 | 215.7 | -1.48% | 15/24 |
| braced-steady | 217.2 | 823.3 | -73.53% | 24/24 |
| braced-burst | 214.3 | 834.0 | -75.14% | 24/24 |
| braced-dense | 194.7 | 723.1 | -73.93% | 24/24 |
| braced-miss | 221.2 | 798.9 | -72.92% | 24/24 |

### Control checks

The initial screen overlapped the final helper build. With compilation
finished, repeat controls on CPU 10, 72 pairs each. Dense context time
moved from −1.54% to +0.92%. The initial +4.67% burst context and
+3.89% steady alternation losses did not repeat at that magnitude.

| Workload | e21412d MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed-steady | 1700.9 | 1672.4 | -0.77% | 38/72 |
| fixed-burst | 1676.1 | 1697.1 | -0.57% | 38/72 |
| fixed-dense | 1548.1 | 1549.1 | +0.12% | 36/72 |
| fixed-miss | 1687.0 | 1717.8 | -0.37% | 37/72 |
| regex-steady | 1091.5 | 1126.9 | -0.96% | 37/72 |
| regex-burst | 1105.6 | 1148.1 | -3.77% | 45/72 |
| regex-dense | 933.0 | 958.3 | -0.76% | 38/72 |
| regex-miss | 1131.3 | 1157.1 | -0.50% | 38/72 |
| context-steady | 766.4 | 733.4 | +0.50% | 34/72 |
| context-burst | 755.5 | 770.9 | -1.70% | 40/72 |
| context-dense | 442.2 | 421.3 | +0.92% | 32/72 |
| context-miss | 1021.6 | 986.3 | +0.95% | 32/72 |
| tree-steady | 1633.1 | 1654.8 | +1.46% | 35/72 |
| tree-burst | 1676.1 | 1654.5 | -0.89% | 38/72 |
| tree-dense | 1521.8 | 1502.5 | +0.84% | 28/72 |
| tree-miss | 1632.1 | 1653.3 | +1.24% | 33/72 |
| alt-steady | 210.4 | 213.2 | +0.07% | 36/72 |
| alt-burst | 212.0 | 212.1 | -0.30% | 37/72 |
| alt-dense | 201.5 | 196.0 | -0.54% | 36/72 |
| alt-miss | 212.8 | 213.8 | +2.46% | 34/72 |

Next, pair the two builds back to back within each layout on CPU 9
with equal-length executable paths, seed 21412 and 144 pairs each.
Dense context improved 0.70%. The largest remaining paired slowdown
was 0.53% for context misses (61 wins in 144). No repeatable material
loss emerged, though sub-percent changes remain uncertain.

| Workload | e21412d MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| context-steady | 793.0 | 812.4 | -1.34% | 85/144 |
| context-burst | 818.7 | 818.1 | +0.01% | 72/144 |
| context-dense | 463.6 | 466.1 | -0.70% | 81/144 |
| context-miss | 1120.0 | 1110.0 | +0.53% | 61/144 |
| tree-steady | 1668.3 | 1665.2 | +0.36% | 69/144 |
| tree-burst | 1664.7 | 1699.0 | -0.58% | 77/144 |
| tree-dense | 1527.0 | 1513.8 | -0.10% | 74/144 |
| tree-miss | 1648.4 | 1667.0 | -0.30% | 74/144 |
| alt-steady | 216.3 | 217.8 | -0.70% | 76/144 |
| alt-burst | 216.2 | 216.3 | -0.08% | 75/144 |
| alt-dense | 205.4 | 205.3 | -0.32% | 79/144 |
| alt-miss | 218.2 | 221.8 | -0.09% | 73/144 |

### Target confirmation after compilation

Use back-to-back launches on CPU 9, 24 pairs per layout and seed
63020 with the completed binaries. Both spellings retained the gain
across all four layouts (3.23–3.74× baseline throughput).

| Workload | e21412d MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| pcre-steady | 203.5 | 715.4 | -71.30% | 24/24 |
| pcre-burst | 208.9 | 757.0 | -72.71% | 24/24 |
| pcre-dense | 199.5 | 644.1 | -70.03% | 24/24 |
| pcre-miss | 203.8 | 762.1 | -72.40% | 24/24 |
| braced-steady | 209.4 | 723.5 | -69.70% | 24/24 |
| braced-burst | 208.3 | 770.0 | -71.98% | 24/24 |
| braced-dense | 183.5 | 644.1 | -70.46% | 24/24 |
| braced-miss | 208.3 | 777.6 | -72.24% | 24/24 |

## PCRE2 counts with literal alternatives (rejected, 2026-12-30)

The f113040 alternation control `-P -c 'target-(?:42|39)'` remained on
native PCRE2. A trial reused the Goose scanner for the preceding
single-worker count subset with a trailing noncapturing group of
2–8 nonempty ASCII word or hyphen literals (128 pattern bytes maximum).
It won all 96 target pairs. Reject it because three unrelated slowdowns
repeated on another CPU: dense regex (+6.80%, +3.56%), burst traversal
(+4.93%, +4.45%) and dense braced digit counts (+4.09%, +2.20%).
The measurements do not establish the cause. Keep f113040 unchanged.

### Parity and remaining differences

- On the timed inputs all 5,568 launches matched rg and GNU grep
  stdout and status, with no stderr. Sort only recursive count records.
  Require status 1 for misses and 0 otherwise.
- In 360 additional cases the trial agreed with both references,
  correcting 40 baseline errors. Use target-, X, a9_B and 64 copies
  of a as prefixes. Cross them with the preceding nine
  input shapes and two Unicode settings with suffixes `(?:42|39)`,
  `(?:4|42)`, `(?:42|4)`, `(?:00|7|42|N|2|-|_|y)` and `(?:42|42)`.
  Use 3x as the near miss. In C locale compare gg and rg with explicit
  byte mode as well as defaults against GNU grep in the same locale.
- Reproduce the unresolved count error with five LF-terminated lines:
  `\xFFtarget-42`, `target-39\xFF`, `target-43`, `target-42 target-39`,
  `target-390`. Each \xFF denotes one raw byte. With the alternation
  above f113040 counts 2 and the references count 4. With only the
  first line f113040 exits 1, while the references exit 0.
- The trial preserved all 84 fallback comparisons with baseline.
  Two pre-existing `-P -c -w` differences remain. Use these LF lines
  in order: target-42, target-39, target-4, target-, target-43,
  Target-42, pretarget-42x. For `target-(?:|39)` gg counts 1 versus 2,
  and for `target-(?:42||39)` it counts 2 versus 3. All exit 0.

### Paired measurements

Use the preceding 8 MiB match-spacing layouts, flags and rate
definitions. Add native `-P -c 'target-(?:4[2]|39)'` as an unchanged
fallback control. Warm each command once. Shuffle equal numbers of
both build orders using Python Random(63019) per run, then shuffle
the four layouts within each pair. Launch builds back to back per
layout with regular-file output. Positive paired time means slower.

CPU 9, 24 pairs. Trial alternation throughput relative to f113040,
one # per 0.2×.

```text
alt-steady   #################    3.34x
alt-burst    ##################   3.70x
alt-dense    ################     3.23x
alt-miss     #################    3.47x
```

| Workload | f113040 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed-steady | 1278.5 | 1244.4 | +0.50% | 11/24 |
| fixed-burst | 1304.8 | 1228.1 | +2.36% | 9/24 |
| fixed-dense | 1171.3 | 1185.5 | +3.68% | 9/24 |
| fixed-miss | 1280.6 | 1249.6 | +2.87% | 11/24 |
| regex-steady | 916.7 | 914.3 | +1.82% | 8/24 |
| regex-burst | 946.6 | 980.2 | -1.31% | 14/24 |
| regex-dense | 834.1 | 772.4 | +6.80% | 7/24 |
| regex-miss | 984.3 | 948.6 | -0.48% | 15/24 |
| context-steady | 743.3 | 745.2 | +2.52% | 9/24 |
| context-burst | 736.1 | 734.7 | -1.58% | 14/24 |
| context-dense | 431.5 | 425.9 | +2.70% | 11/24 |
| context-miss | 1032.4 | 1029.0 | +0.30% | 10/24 |
| pcre-steady | 742.0 | 758.2 | -1.94% | 15/24 |
| pcre-burst | 752.4 | 727.7 | +2.22% | 8/24 |
| pcre-dense | 661.7 | 649.6 | +0.36% | 12/24 |
| pcre-miss | 756.8 | 740.4 | +1.64% | 10/24 |
| tree-steady | 1494.2 | 1481.5 | +0.67% | 11/24 |
| tree-burst | 1428.0 | 1404.2 | +4.93% | 7/24 |
| tree-dense | 1290.2 | 1333.6 | -1.54% | 13/24 |
| tree-miss | 1474.1 | 1515.5 | -3.78% | 19/24 |
| alt-steady | 195.2 | 652.9 | -71.43% | 24/24 |
| alt-burst | 187.6 | 693.4 | -72.20% | 24/24 |
| alt-dense | 182.7 | 589.5 | -68.98% | 24/24 |
| alt-miss | 198.8 | 688.9 | -72.06% | 24/24 |
| braced-steady | 643.6 | 650.9 | -0.60% | 14/24 |
| braced-burst | 678.7 | 664.3 | +2.57% | 9/24 |
| braced-dense | 620.9 | 584.5 | +4.09% | 6/24 |
| braced-miss | 674.6 | 656.9 | +4.15% | 9/24 |
| native-steady | 184.6 | 185.5 | +2.69% | 9/24 |
| native-burst | 184.6 | 181.3 | -0.37% | 13/24 |
| native-dense | 180.5 | 175.1 | +1.13% | 10/24 |
| native-miss | 187.4 | 176.0 | +2.38% | 9/24 |

CPU 10, 72 pairs for all seven controls. Use byte-verified copies of
the same binaries and helpers at equal-length paths.

| Workload | f113040 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed-steady | 1538.4 | 1486.7 | +2.55% | 26/72 |
| fixed-burst | 1491.9 | 1521.6 | -1.02% | 39/72 |
| fixed-dense | 1419.5 | 1405.4 | +1.35% | 25/72 |
| fixed-miss | 1556.9 | 1536.4 | +1.32% | 35/72 |
| regex-steady | 980.4 | 966.8 | +1.20% | 31/72 |
| regex-burst | 974.6 | 990.0 | -1.88% | 43/72 |
| regex-dense | 861.0 | 847.6 | +3.56% | 26/72 |
| regex-miss | 1005.7 | 1016.5 | +0.10% | 36/72 |
| context-steady | 770.9 | 727.0 | +2.77% | 28/72 |
| context-burst | 764.2 | 775.0 | -0.60% | 39/72 |
| context-dense | 431.8 | 435.2 | +0.43% | 34/72 |
| context-miss | 1053.3 | 1040.2 | +2.79% | 31/72 |
| pcre-steady | 741.9 | 725.8 | +2.55% | 29/72 |
| pcre-burst | 752.4 | 723.5 | +2.91% | 26/72 |
| pcre-dense | 662.0 | 656.1 | +2.75% | 26/72 |
| pcre-miss | 760.7 | 744.5 | +2.02% | 29/72 |
| tree-steady | 1290.9 | 1242.2 | +3.69% | 21/72 |
| tree-burst | 1300.4 | 1239.0 | +4.45% | 20/72 |
| tree-dense | 1188.7 | 1151.7 | +0.36% | 33/72 |
| tree-miss | 1380.4 | 1361.1 | +3.15% | 26/72 |
| braced-steady | 688.7 | 675.1 | +1.77% | 35/72 |
| braced-burst | 693.3 | 674.1 | +1.93% | 27/72 |
| braced-dense | 609.1 | 596.3 | +2.20% | 24/72 |
| braced-miss | 710.8 | 700.7 | +0.34% | 34/72 |
| native-steady | 196.6 | 201.9 | -2.30% | 44/72 |
| native-burst | 197.9 | 200.5 | +0.23% | 35/72 |
| native-dense | 184.8 | 183.3 | +1.04% | 33/72 |
| native-miss | 196.5 | 197.9 | -1.03% | 42/72 |

## Searching tracked source at two sizes (2026-12-30)

On 36c3388 the largest dense-input gap to rg was in PCRE2 counts.
The gap persisted with eight times the input and the same file count.
These are end-to-end measurements of the published build. No engine
change or previously rejected alternation trial is involved.

### Median throughput in MiB/s

Each cell lists gg / rg / GNU grep. The right column repeats each
file eight times before concatenation or traversal.

| Workload | Original | Eight copies per file |
|---|---:|---:|
| field-fixed | 614.8 / 1056.0 / 1499.4 | 2004.1 / 3146.1 / 2771.4 |
| field-regex | 548.7 / 960.9 / 1323.2 | 2119.9 / 3495.4 / 3013.7 |
| field-context | 510.8 / 898.8 / 1194.7 | 1879.1 / 2723.7 / 2541.7 |
| field-pcre | 259.1 / 583.3 / 797.4 | 619.1 / 1193.2 / 1395.0 |
| field-tree | 490.7 / 823.8 / 1214.3 | 2183.7 / 3500.7 / 3123.3 |
| field-tree-regex | 510.6 / 821.5 / 1217.0 | 2410.5 / 3789.2 / 3313.1 |
| field-tree-pcre | 225.7 / 492.3 / 690.2 | 603.0 / 1173.5 / 1382.4 |
| dense-fixed | 498.5 / 754.5 / 1038.3 | 1412.1 / 1656.7 / 1754.6 |
| dense-regex | 466.0 / 745.7 / 1045.1 | 1404.0 / 1719.5 / 1811.2 |
| dense-context | 311.7 / 343.8 / 429.8 | 545.4 / 493.2 / 580.5 |
| dense-pcre | 175.5 / 495.2 / 675.1 | 290.6 / 998.2 / 1163.8 |
| dense-tree | 390.5 / 590.5 / 817.6 | 1249.9 / 1397.4 / 1685.2 |
| dense-tree-regex | 331.0 / 508.7 / 736.4 | 1198.8 / 1349.7 / 1599.0 |
| dense-tree-pcre | 151.4 / 438.6 / 622.1 | 270.2 / 846.1 / 1032.2 |
| miss-fixed | 559.5 / 966.1 / 1504.8 | 2958.4 / 4562.3 / 4413.2 |
| miss-regex | 574.9 / 1047.3 / 1633.3 | 2039.2 / 3644.6 / 3873.5 |
| miss-context | 573.4 / 1048.1 / 1626.4 | 2311.9 / 3966.8 / 3865.0 |
| miss-pcre | 261.9 / 555.7 / 790.1 | 738.7 / 1139.2 / 1326.6 |
| miss-tree | 430.2 / 707.3 / 1135.9 | 2238.7 / 2990.6 / 3532.5 |
| miss-tree-regex | 454.0 / 786.0 / 1185.2 | 2044.6 / 3269.3 / 3373.9 |
| miss-tree-pcre | 246.2 / 481.0 / 692.6 | 688.2 / 1031.1 / 1247.8 |

### Equivalent PCRE2 spellings

On CPU 10 compare one ASCII space followed by `{4}` with four literal
spaces, both under -P. Both return 278368 matching lines across 51
files. Only the spelling changes within each pair.

| Search | Quantified | Literal |
|---|---:|---:|
| dense-pcre | 290.1 / 921.5 / 1077.6 | 1140.7 / 996.4 / 1098.2 |
| dense-tree-pcre | 208.4 / 681.7 / 814.5 | 991.1 / 695.0 / 798.6 |

gg MiB/s on the larger input, one # per 50 MiB/s.

```text
dense-pcre quantified         ######                   290.1
dense-pcre literal            #######################  1140.7
dense-tree-pcre quantified    ####                     208.4
dense-tree-pcre literal       ####################     991.1
```

### Reproduction

- Read Git blobs in recursive ls-tree order at 36c3388 under src and
  tests ending in .goose and under scripts ending in .sh. Preserve
  relative paths below tree. All 54 files end in LF. Concatenate for
  flat searches. The original has 3202748 bytes and 46756 lines,
  SHA-256 `65a7a65eef01c6659d165fcfa6a3a739951a97daf3d957443cec035921ac5180`.
- Field searches use `options.`, dense uses four consecutive spaces
  and miss uses `options.NoSuchFieldXYZ`. Escape the dot for regex
  and use a space followed by `{4}` for dense regex. The original
  counts are 1504, 34796 and 0. Use -c except for ordinary regex
  context (-C1). Fixed and tree use -F. Tree-regex and tree-pcre
  count per file. Use -P for pcre, -E for ordinary GNU grep regex
  and -r for GNU grep traversal. Set LC_ALL=C, gg and rg 16.0.0
  -j1 --no-mmap and --include-zero for counts. GNU grep is 3.11.
- Warm commands, shuffle four copies of all six tool orders on CPU 9
  with Python Random(363388) for the original and two for the larger
  run. Iterate in table order. For the spelling check use four copies,
  shuffling both spellings per tool in each round. Time launch through
  exit with regular-file output opened beforehand. Divide input MiB by
  median elapsed time. Keep the sizes separate because startup cost
  and cache effects are included.
- All 2556 timed launches passed. Require status 1 for misses and 0
  otherwise with empty stderr. Check exact output against independent
  literal line counts or GNU grep context bytes, sorting only complete
  recursive count records.

## Single-character exact repetition counts (rejected, 2026-12-30)

A trial routed eligible single-worker -P line counts for one printable
ASCII literal with an exact repetition of 1–9 through the ordinary
Goose regex scanner. The four-space pattern won all 132 pairs.
Reject this change because dense recursive regex counts slowed on
both CPUs (+2.03%, +1.64%). Flat PCRE2 misses also took longer
(+2.40%, +1.15%). These timings are a conservative rejection gate.
They do not establish a cause for changes outside the selected route.

### Parity

The trial passed all 511 targeted comparisons with rg and GNU grep in
C locale. Test each of 81 printable non-metacharacters at 1, 4 and 9
repetitions on normal and malformed input, plus nine misses, nine
1 MiB boundary cases and seven fallback expressions. The baseline
missed 243 malformed cases. This issue remains open. To reproduce,
use four LF records with the following bytes, where FF is a raw byte:

```text
FF 20 20 20 20 78
78 20 20 20 20 FF
20 20 20
20 20 20 20 20 20 20 20 20
```

For `-P -c ' {4}'`, gg reports 1 and both references report 3.
With just the first record gg exits 1 and the references exit 0.

### Equivalent workloads

Reuse the preceding 54-file, eight-copy corpus from 36c3388 with
exactly the same patterns, flags and validation. Compare 6eb2372
with the trial at equal-length paths. Check binary copies before
timing, warm both builds and both references, then shuffle equal
copies of both launch orders with Random(363388) per run. Check
stdout, stderr and status after every launch. All 2100 timed launches
passed, sorting only whole recursive count records. Compute paired time
as the median of 100 × (trial seconds / baseline seconds − 1).
Positive values mean slower.

Quantified four-space throughput relative to baseline, one # per 0.2×.

```text
CPU 9  dense-pcre       ###################### 4.31x
CPU 9  dense-tree-pcre  #####################  4.20x
CPU 10 dense-pcre       ####################   4.10x
CPU 10 dense-tree-pcre  ####################   3.97x
```

CPU 9, 18 pairs per workload.

| Workload | 6eb2372 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| field-fixed | 2475.4 | 2484.6 | -1.41% | 10/18 |
| field-regex | 2580.5 | 2659.6 | -1.82% | 11/18 |
| field-context | 2032.6 | 2058.8 | -0.23% | 10/18 |
| field-pcre | 608.1 | 606.2 | +1.71% | 8/18 |
| field-tree | 2175.0 | 2192.2 | -1.06% | 11/18 |
| field-tree-regex | 2328.2 | 2338.1 | -0.35% | 10/18 |
| field-tree-pcre | 603.2 | 605.8 | -0.21% | 10/18 |
| dense-fixed | 1459.0 | 1463.7 | +0.78% | 8/18 |
| dense-regex | 1423.9 | 1494.4 | +1.27% | 8/18 |
| dense-context | 578.3 | 588.4 | -0.23% | 9/18 |
| dense-pcre | 321.3 | 1386.1 | -76.73% | 18/18 |
| dense-tree | 1284.1 | 1306.8 | -2.23% | 12/18 |
| dense-tree-regex | 1283.3 | 1219.1 | +2.03% | 7/18 |
| dense-tree-pcre | 294.0 | 1234.7 | -76.06% | 18/18 |
| miss-fixed | 3643.2 | 3612.5 | +0.04% | 9/18 |
| miss-regex | 3030.9 | 3009.6 | -0.92% | 10/18 |
| miss-context | 2641.3 | 2742.0 | +0.86% | 7/18 |
| miss-pcre | 721.4 | 714.7 | +2.40% | 8/18 |
| miss-tree | 2458.4 | 2479.1 | -0.87% | 10/18 |
| miss-tree-regex | 2560.5 | 2533.4 | +0.16% | 8/18 |
| miss-tree-pcre | 689.5 | 677.9 | -0.59% | 9/18 |

CPU 10, 48 pairs per workload. Include all dense controls and any
other workload where either initial timing statistic showed a loss.

| Workload | 6eb2372 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| field-pcre | 560.9 | 558.4 | -0.25% | 26/48 |
| dense-fixed | 1410.1 | 1416.9 | -0.04% | 25/48 |
| dense-regex | 1430.3 | 1431.7 | +0.28% | 22/48 |
| dense-context | 549.3 | 551.4 | +0.85% | 22/48 |
| dense-pcre | 278.4 | 1141.1 | -75.77% | 48/48 |
| dense-tree | 1305.5 | 1257.6 | +3.67% | 16/48 |
| dense-tree-regex | 1293.1 | 1263.4 | +1.64% | 16/48 |
| dense-tree-pcre | 278.5 | 1106.8 | -74.71% | 48/48 |
| miss-fixed | 2767.3 | 2741.5 | +0.97% | 20/48 |
| miss-regex | 2646.4 | 2578.8 | +0.20% | 23/48 |
| miss-context | 2470.7 | 2463.8 | +0.51% | 21/48 |
| miss-pcre | 731.5 | 717.4 | +1.15% | 22/48 |
| miss-tree-regex | 2191.0 | 2184.9 | +0.91% | 22/48 |
| miss-tree-pcre | 680.7 | 680.7 | -0.08% | 24/48 |

## Input delivery and path enumeration (2026-12-30)

On d05088a, fixed counts on redirected regular files reached 54–62%
of named-file throughput. Both routes read identical data. A separate
pipe test includes producer costs, so its rates describe the whole
pipeline. Neither timing isolates a single source of overhead.

### Median MiB/s

Each cell lists gg / rg / GNU grep.

| Workload | File | Redirected stdin | Pipe |
|---|---:|---:|---:|
| steady-fixed | 1452.7 / 2046.3 / 3144.3 | 788.8 / 2142.7 / 3147.2 | 381.5 / 448.7 / 443.5 |
| steady-regex | 1113.1 / 1435.5 / 922.1 | 985.3 / 1475.4 / 922.3 | 413.5 / 501.5 / 493.9 |
| steady-context | 789.8 / 945.8 / 718.1 | 733.0 / 960.5 / 709.6 | 389.0 / 483.0 / 416.0 |
| steady-pcre | 747.1 / 928.4 / 1079.6 | 695.5 / 932.6 / 1154.8 | 340.6 / 480.3 / 515.4 |
| dense-fixed | 1478.2 / 1669.3 / 1883.3 | 911.2 / 1643.1 / 1840.7 | 399.4 / 488.6 / 501.9 |
| dense-regex | 643.3 / 705.5 / 719.6 | 570.3 / 712.4 / 709.7 | 287.0 / 361.0 / 365.3 |
| dense-context | 437.7 / 443.1 / 422.7 | 422.6 / 447.0 / 411.5 | 270.6 / 298.1 / 298.8 |
| dense-pcre | 671.5 / 831.2 / 1064.9 | 574.2 / 858.2 / 1079.5 | 319.4 / 452.4 / 484.5 |
| miss-fixed | 1406.1 / 2195.4 / 3649.6 | 798.5 / 2227.7 / 3533.3 | 356.5 / 436.2 / 443.7 |
| miss-regex | 1091.5 / 1464.0 / 885.1 | 957.1 / 1376.1 / 892.3 | 388.7 / 451.6 / 469.4 |
| miss-context | 994.2 / 1419.9 / 861.3 | 907.2 / 1354.5 / 835.1 | 372.4 / 447.9 / 448.9 |
| miss-pcre | 874.8 / 996.1 / 1281.6 | 801.1 / 1017.5 / 1281.9 | 372.6 / 514.6 / 547.3 |

| Fixed traversal | Explicit files | Recursive directory |
|---|---:|---:|
| steady | 1490.3 / 2241.3 / 3260.1 | 1611.4 / 2194.9 / 3259.3 |
| dense | 1069.2 / 1184.7 / 1404.9 | 1143.3 / 1226.0 / 1409.5 |
| miss | 1430.2 / 1996.4 / 3353.6 | 1530.4 / 2227.9 / 3384.4 |

gg fixed counts in MiB/s, one # per 75 MiB/s.

```text
steady-fixed-file    ###################   1452.7
steady-fixed-stdin   ###########           788.8
steady-fixed-pipe    #####                 381.5
dense-fixed-file     ####################  1478.2
dense-fixed-stdin    ############          911.2
dense-fixed-pipe     #####                 399.4
miss-fixed-file      ###################   1406.1
miss-fixed-stdin     ###########           798.5
miss-fixed-pipe      #####                 356.5
```

### Reproduction

- Reuse the steady, dense and miss 8 MiB inputs from the match-spacing
  recipe. Use LC_ALL=C on CPU 9, -j1 --no-mmap on gg and rg 16.0.0.
  Count with -c --include-zero (GNU grep 3.11 uses -c). Fixed uses
  -F target-42. Ordinary regex, context and -P use
  `target-[0-9][0-9]` (grep -E for ordinary regex). Context uses -C1
  instead of count flags.
- Compare a named file with an explicit dash reading either an open
  regular file or Python subprocess.run input bytes over a pipe. The
  producer shares the same CPU. For fixed traversal compare 32 paths
  with their parent directory, adding -r for GNU grep. Suppress file
  names with -I (grep -h). Each shard has 256, 2048 or zero matching
  lines respectively. Check all 32 count records without sorting.
- Warm each command. Shuffle three copies of all six tool orders per
  workload with Python Random(50388). Shuffle input routes once per
  round and run them in that order for each tool. Time launch to exit
  with a regular output file opened beforehand. Verify bytes afterward
  against independent counts or the GNU grep named-file context output.
  All 2268 timed launches matched stdout and status (1 on misses,
  0 otherwise) with empty stderr.

## Direct reads for raw stdin (2026-12-30)

After encoding detection, read raw stdin directly into the search
buffer in the line-oriented loop. Previously the decoder copied the
whole chunk. Encoded input, multiline search and the initial four-byte
probe keep their previous paths. The steady fixed-count gap to named
files narrowed but remains.

On CPU 10 the trial won 138 of 144 redirected fixed-count pairs.
Median paired elapsed time fell 11.77–15.69%. Pipe throughput also
depends on the writer. Do not extrapolate to other input methods.

Redirected fixed counts on CPU 10 in MiB/s, one # per 50 MiB/s.

```text
steady-fixed-stdin  #################   843.9 (was 715.4)
dense-fixed-stdin   ##################  877.5 (was 749.4)
miss-fixed-stdin    ##################  889.7 (was 786.0)
```

### Paired results

Reuse the preceding three layouts and command lines. Check the bytes
of both builds and their helpers after copying to equal-length paths.
Warm all four tools, timing only baseline and trial. Shuffle equal
numbers of both build orders with Python Random(50388) per run.
Shuffle routes within each round and run the builds back to back.
Paired time is the median of 100 × (trial seconds / baseline seconds − 1).
Positive values mean slower. Rates use median launch-to-exit times.
All 3528 timed launches matched exact stdout, empty stderr and expected
exit status, including unsorted traversal output.

CPU 9, 18 pairs per workload.

| Workload | 2c29c96 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| steady-fixed-file | 1475.1 | 1450.4 | +0.35% | 9/18 |
| steady-fixed-stdin | 774.6 | 867.4 | -9.35% | 18/18 |
| steady-fixed-pipe | 360.4 | 367.3 | -3.66% | 17/18 |
| steady-regex-file | 1058.1 | 1057.6 | +0.40% | 8/18 |
| steady-regex-stdin | 923.2 | 1085.2 | -10.98% | 16/18 |
| steady-regex-pipe | 393.1 | 412.6 | -5.41% | 13/18 |
| steady-context-file | 816.1 | 776.6 | +3.07% | 4/18 |
| steady-context-stdin | 735.4 | 815.0 | -10.59% | 15/18 |
| steady-context-pipe | 389.1 | 396.5 | -2.33% | 11/18 |
| steady-pcre-file | 793.5 | 736.8 | +2.07% | 8/18 |
| steady-pcre-stdin | 673.5 | 732.2 | -9.41% | 16/18 |
| steady-pcre-pipe | 340.4 | 360.6 | -4.57% | 15/18 |
| steady-tree-explicit | 1287.4 | 1277.6 | -0.35% | 9/18 |
| steady-tree-recursive | 1360.0 | 1406.4 | -0.89% | 11/18 |
| dense-fixed-file | 1383.8 | 1449.2 | -2.57% | 13/18 |
| dense-fixed-stdin | 901.5 | 1031.4 | -10.93% | 16/18 |
| dense-fixed-pipe | 386.9 | 399.1 | -5.55% | 13/18 |
| dense-regex-file | 838.6 | 857.8 | +0.72% | 8/18 |
| dense-regex-stdin | 762.1 | 844.8 | -11.14% | 17/18 |
| dense-regex-pipe | 369.4 | 388.8 | -6.91% | 14/18 |
| dense-context-file | 378.5 | 391.7 | -1.81% | 10/18 |
| dense-context-stdin | 374.5 | 371.5 | +0.64% | 9/18 |
| dense-context-pipe | 246.5 | 256.2 | -4.15% | 15/18 |
| dense-pcre-file | 664.8 | 677.3 | -2.36% | 12/18 |
| dense-pcre-stdin | 564.3 | 647.7 | -8.74% | 16/18 |
| dense-pcre-pipe | 326.8 | 345.0 | -4.94% | 16/18 |
| dense-tree-explicit | 1205.5 | 1170.2 | +1.31% | 9/18 |
| dense-tree-recursive | 1204.6 | 1299.0 | -5.76% | 13/18 |
| miss-fixed-file | 1228.4 | 1291.7 | -3.36% | 17/18 |
| miss-fixed-stdin | 701.5 | 786.7 | -10.11% | 17/18 |
| miss-fixed-pipe | 278.8 | 290.0 | -2.13% | 15/18 |
| miss-regex-file | 1072.9 | 1090.8 | -1.04% | 11/18 |
| miss-regex-stdin | 926.6 | 1089.0 | -13.21% | 16/18 |
| miss-regex-pipe | 384.0 | 399.7 | -3.41% | 15/18 |
| miss-context-file | 1078.1 | 1052.7 | +0.95% | 9/18 |
| miss-context-stdin | 970.0 | 1123.5 | -12.70% | 18/18 |
| miss-context-pipe | 392.0 | 403.0 | -2.05% | 15/18 |
| miss-pcre-file | 797.8 | 830.8 | -3.07% | 12/18 |
| miss-pcre-stdin | 718.9 | 830.7 | -13.64% | 15/18 |
| miss-pcre-pipe | 343.1 | 361.9 | -4.33% | 16/18 |
| miss-tree-explicit | 1343.0 | 1329.2 | -5.17% | 11/18 |
| miss-tree-recursive | 1441.4 | 1503.8 | -1.61% | 11/18 |

CPU 10, 48 pairs. Include redirected fixed counts, all dense context
routes and any initial loss in either timing statistic.

| Workload | 2c29c96 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| steady-fixed-file | 1403.9 | 1361.0 | +0.79% | 22/48 |
| steady-fixed-stdin | 715.4 | 843.9 | -15.69% | 47/48 |
| steady-regex-file | 1017.9 | 999.4 | +2.47% | 20/48 |
| steady-context-file | 694.1 | 721.0 | -0.20% | 25/48 |
| steady-pcre-file | 730.1 | 741.2 | -1.12% | 28/48 |
| steady-tree-explicit | 1431.6 | 1421.6 | -0.74% | 25/48 |
| dense-fixed-stdin | 749.4 | 877.5 | -14.20% | 44/48 |
| dense-regex-file | 785.0 | 816.7 | -3.28% | 30/48 |
| dense-context-file | 455.6 | 454.1 | +0.38% | 21/48 |
| dense-context-stdin | 438.9 | 446.9 | -3.62% | 30/48 |
| dense-context-pipe | 291.7 | 303.1 | -3.00% | 34/48 |
| dense-tree-explicit | 1241.7 | 1251.9 | -0.40% | 26/48 |
| miss-fixed-stdin | 786.0 | 889.7 | -11.77% | 47/48 |
| miss-context-file | 1074.7 | 1068.3 | -0.01% | 24/48 |
| miss-tree-explicit | 1403.6 | 1398.2 | -1.43% | 27/48 |

CPU 9, seed 50389, 144 more pairs for the two steady named-file
controls with positive paired changes in both runs.

| Workload | 2c29c96 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| steady-fixed-file | 1310.4 | 1302.6 | +0.29% | 70/144 |
| steady-regex-file | 901.0 | 907.7 | -2.47% | 86/144 |

The regex change reversed. Fixed time remained slightly higher in
all three runs (+0.35%, +0.79%, +0.29%). In the last run the trial
won 70/144 pairs and the 60th and 85th ordered changes were −2.22%
and +2.54%. This leaves a small fixed-file slowdown uncertain. Dense
context on redirected input changed from +0.64% to −3.62%.

### Additional checks

Compare both builds to rg on redirected input and pipes for empty
and short records, unterminated lines, UTF-8 and UTF-16 BOMs, a
1 MiB boundary and 32 byte limits. All 42 input cases and 32 limit
cases passed. The project chunk suite retains eight known whole-word
differences unrelated to this change.

## UTF-8 leading ASCII copy (rejected, 2026-12-30)

The raw stdin change left explicit UTF-8 decoding untouched. A trial
copied the leading ASCII run in bulk when the decoder had no pending
sequence. Reject the trial despite the explicit UTF-8 gains. With
automatic encoding on ASCII input, steady fixed counts took 3.75%
and 4.73% longer on CPUs 9 and 10. Dense recursive fixed counts took
7.43% and 4.59% longer. The timings do not establish why performance
changed outside the decoder.

Dense explicit UTF-8 throughput on CPU 10, one # per 25 MiB/s.

```text
dense-fixed-utf8     #######################  568.7 (was 324.3)
dense-fixed-stdin    ###################      486.1 (was 298.8)
dense-regex-utf8     ##################       447.4 (was 276.8)
dense-context-utf8   ##########               238.9 (was 170.8)
dense-pcre-utf8      #############            312.7 (was 229.8)
dense-tree-utf8      #####################    527.3 (was 305.5)
```

### Matched workloads

- Start with the preceding input delivery recipe and halve each flat
  file to 65536 rows (4 MiB). Use eight identical 8192-row shards.
  Steady has 4096 hits, dense 32768 and miss zero. Mixed uses dense
  hits with the UTF-8 word café instead of payload, retaining the
  space before the word and right-padding each row to 63 bytes plus LF.
- Raw uses automatic encoding without a BOM. UTF8 uses explicit
  --encoding utf-8. Stdin uses the explicit encoding and an open
  regular file redirected to a dash operand. Tree uses recursive
  counts without filenames. Compare gg builds and rg 16.0.0 with
  identical flags. GNU grep 3.11 reads the same valid bytes directly
  as a correctness reference under LC_ALL=C. Keep the preceding
  fixed, regex, context and -P patterns and count flags.
- Verify equal-length binary path copies, warm each command, then
  shuffle equal numbers of both build orders with Random(50388) per
  run. Shuffle input routes per round. Run the builds back to back.
  Compare raw stdout against expected counts or GNU grep context
  bytes without sorting. Require empty stderr and status 1 on misses
  or 0 otherwise. All 3552 timed launches passed.
- Divide 4 MiB by median launch-to-exit seconds. Paired time is the
  median of 100 × (trial seconds / baseline seconds − 1). Positive
  values mean slower. The CPU 9 screen uses 16 pairs per workload.

| Workload | e8397a2 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| steady-fixed-raw | 769.3 | 748.9 | +3.75% | 4/16 |
| steady-fixed-utf8 | 274.0 | 497.8 | -44.25% | 16/16 |
| steady-fixed-stdin | 237.1 | 420.0 | -40.70% | 16/16 |
| steady-regex-raw | 647.1 | 664.5 | -0.17% | 9/16 |
| steady-regex-utf8 | 276.3 | 451.7 | -38.79% | 16/16 |
| steady-context-raw | 482.1 | 442.7 | +3.46% | 5/16 |
| steady-context-utf8 | 238.8 | 361.9 | -33.10% | 15/16 |
| steady-pcre-raw | 467.7 | 489.4 | -1.48% | 10/16 |
| steady-pcre-utf8 | 258.1 | 371.0 | -31.94% | 16/16 |
| steady-tree-raw | 814.7 | 826.2 | +0.37% | 8/16 |
| steady-tree-utf8 | 325.6 | 596.9 | -44.12% | 15/16 |
| dense-fixed-raw | 750.6 | 739.4 | +1.37% | 7/16 |
| dense-fixed-utf8 | 303.5 | 533.2 | -44.36% | 16/16 |
| dense-fixed-stdin | 288.0 | 466.1 | -38.78% | 16/16 |
| dense-regex-raw | 559.4 | 559.8 | +2.29% | 6/16 |
| dense-regex-utf8 | 255.3 | 391.4 | -34.89% | 16/16 |
| dense-context-raw | 321.0 | 331.6 | +1.92% | 6/16 |
| dense-context-utf8 | 197.2 | 278.9 | -29.29% | 15/16 |
| dense-pcre-raw | 403.8 | 390.6 | +0.48% | 7/16 |
| dense-pcre-utf8 | 236.2 | 317.5 | -26.80% | 16/16 |
| dense-tree-raw | 706.1 | 687.3 | +7.43% | 2/16 |
| dense-tree-utf8 | 306.4 | 521.6 | -41.70% | 16/16 |
| miss-fixed-raw | 841.4 | 806.4 | +5.59% | 4/16 |
| miss-fixed-utf8 | 306.9 | 543.7 | -43.69% | 16/16 |
| miss-fixed-stdin | 272.7 | 422.7 | -35.57% | 16/16 |
| miss-regex-raw | 658.2 | 638.6 | +8.98% | 7/16 |
| miss-regex-utf8 | 283.3 | 456.8 | -37.17% | 16/16 |
| miss-context-raw | 612.2 | 587.8 | +1.38% | 6/16 |
| miss-context-utf8 | 264.4 | 427.1 | -37.38% | 16/16 |
| miss-pcre-raw | 451.1 | 451.2 | -1.60% | 11/16 |
| miss-pcre-utf8 | 241.1 | 347.6 | -28.36% | 16/16 |
| miss-tree-raw | 869.4 | 800.1 | +9.29% | 4/16 |
| miss-tree-utf8 | 336.5 | 606.9 | -43.58% | 16/16 |
| mixed-fixed-utf8 | 286.5 | 305.4 | -2.67% | 12/16 |
| mixed-fixed-stdin | 276.1 | 292.3 | -3.69% | 11/16 |
| mixed-regex-utf8 | 267.1 | 276.0 | -2.60% | 10/16 |
| mixed-context-utf8 | 197.2 | 199.0 | +0.80% | 6/16 |
| mixed-pcre-utf8 | 226.0 | 232.3 | -1.97% | 10/16 |
| mixed-tree-utf8 | 314.6 | 329.9 | -3.12% | 9/16 |

CPU 10, 48 pairs. Repeat dense and mixed cases plus every other
workload where either initial timing statistic showed a loss.

| Workload | e8397a2 MiB/s | Trial MiB/s | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| steady-fixed-raw | 922.6 | 903.7 | +4.73% | 18/48 |
| steady-context-raw | 543.2 | 555.1 | +1.80% | 17/48 |
| steady-tree-raw | 953.3 | 948.4 | -0.70% | 25/48 |
| dense-fixed-raw | 847.6 | 844.3 | +0.07% | 24/48 |
| dense-fixed-utf8 | 324.3 | 568.7 | -44.95% | 48/48 |
| dense-fixed-stdin | 298.8 | 486.1 | -40.47% | 48/48 |
| dense-regex-raw | 615.5 | 595.6 | +1.56% | 21/48 |
| dense-regex-utf8 | 276.8 | 447.4 | -39.01% | 48/48 |
| dense-context-raw | 273.8 | 272.7 | +0.71% | 21/48 |
| dense-context-utf8 | 170.8 | 238.9 | -26.01% | 45/48 |
| dense-pcre-raw | 403.2 | 408.0 | +0.09% | 23/48 |
| dense-pcre-utf8 | 229.8 | 312.7 | -27.64% | 48/48 |
| dense-tree-raw | 751.8 | 719.7 | +4.59% | 17/48 |
| dense-tree-utf8 | 305.5 | 527.3 | -41.63% | 48/48 |
| miss-fixed-raw | 794.5 | 780.6 | +1.68% | 23/48 |
| miss-regex-raw | 612.0 | 595.1 | +1.73% | 21/48 |
| miss-context-raw | 614.7 | 618.4 | -0.93% | 26/48 |
| miss-tree-raw | 598.8 | 618.1 | -3.22% | 31/48 |
| mixed-fixed-utf8 | 317.5 | 323.0 | -1.42% | 32/48 |
| mixed-fixed-stdin | 289.1 | 297.2 | -3.09% | 33/48 |
| mixed-regex-utf8 | 267.6 | 268.4 | -2.25% | 26/48 |
| mixed-context-utf8 | 199.3 | 203.0 | -0.65% | 28/48 |
| mixed-pcre-utf8 | 241.3 | 245.4 | +0.17% | 22/48 |
| mixed-tree-utf8 | 281.5 | 303.0 | -5.32% | 36/48 |

### Decoder checks

Both builds matched rg on 64 cases across files, redirected stdin
and pipes. These include malformed and incomplete sequences, BOMs,
and 1 MiB boundaries. The retained stdin regression splits the
two-byte encoding of é after the four-byte probe, checking both
a valid continuation and an ASCII byte after the pending lead.

## Command glob order after a83df88

The baseline checks every command glob even after the last applicable
override is known. The trial scans backwards and stops at the first
direct match or inherited exclusion. It tracks positive rules for
the unmatched-file default. No UTF-8 decoder changes were included.

The initial eight-pair fixed count screen (gg / rg median ms) measured
11.831 / 7.483 with one glob, 14.650 / 7.644 with the matching glob
first and 14.668 / 7.132 with it last. These are separate from the
paired trial below.

* The tree contains group00 through group15, each with
  component_generated_module_00 through _15 in both .goose and .txt.
  Each file repeats 128 LF-terminated lines of `event target-42 payload`
  or `wrong target-42 ignored` respectively. Each filter selects the
  same 256 Goose files (768 KiB). One uses `-g '*.goose'`, first and
  last place it before or after extension globs for rs cc h hpp go
  java js ts py sh rb zig lua kt c. Exclude uses `-g '!*.txt'`.
  Plain searches one unfiltered 3 MiB file of 131072 event lines.
* C locale, `-j1 --no-mmap -I`, counts with `-c --include-zero`,
  fixed `-F target-42`, miss `-F absent`, regex `target-[0-9][0-9]`,
  pcre adds `-P`, dense context uses the regex with `-C1` instead of
  counting. List uses `--files --sort path`. GNU grep uses recursive
  filename suppression, equivalent include/exclude flags and ERE or
  PCRE where applicable. It has no equivalent listing mode.
* Each launch checked exact stdout against fixture bytes, empty stderr
  and status 1 for misses or 0 otherwise. Both builds, rg and applicable
  GNU grep references passed after correcting the harness to translate
  the negative glob to `--exclude=*.txt`. The first three completed
  workloads were retained. Both builds also matched rg on
  60 sorted-path precedence and ancestor cases.
* End-to-end wall time to a regular file, warm caches, balanced shuffled
  launch order (seed 83973), 20 pairs on CPU 9 and 64 on CPU 10,
  4872 timed launches in these two runs. Times are medians in ms. Paired time is the
  median trial change within pairs, negative is faster.

Rejected. Matching last repeatedly reduced elapsed time, including
24.83% for listing and 10.35% for dense context on CPU 10. However,
unfiltered fixed search rose 1.20% on CPU 10 and 3.57% in the longer
CPU 9 control, losing 86 of 128 pairs there. The initial 20 pairs
had shown a small win. The cause is unresolved. The plain PCRE
slowdown did not repeat. Keep the precedence tests and baseline code.

### CPU 9 screen

| Workload | a83df88 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed-one | 12.432 | 12.711 | +2.82% | 7/20 |
| fixed-first | 12.324 | 12.371 | -0.85% | 11/20 |
| fixed-last | 12.107 | 10.481 | -12.04% | 19/20 |
| fixed-exclude | 12.748 | 13.288 | +0.55% | 8/20 |
| fixed-plain | 9.855 | 9.719 | -0.85% | 10/20 |
| regex-one | 12.523 | 13.214 | +0.72% | 9/20 |
| regex-first | 15.169 | 14.843 | +2.40% | 9/20 |
| regex-last | 15.065 | 13.177 | -12.06% | 17/20 |
| regex-exclude | 13.113 | 12.830 | -0.27% | 11/20 |
| regex-plain | 13.475 | 13.462 | -2.74% | 12/20 |
| context-one | 16.933 | 17.039 | -1.90% | 12/20 |
| context-first | 18.691 | 18.777 | -0.44% | 13/20 |
| context-last | 16.879 | 15.222 | -10.10% | 18/20 |
| context-exclude | 13.701 | 13.092 | -2.60% | 12/20 |
| context-plain | 20.173 | 20.030 | +0.97% | 9/20 |
| pcre-one | 15.331 | 15.589 | -0.31% | 10/20 |
| pcre-first | 20.003 | 18.965 | -3.27% | 13/20 |
| pcre-last | 17.075 | 16.485 | -5.24% | 17/20 |
| pcre-exclude | 15.690 | 16.096 | -0.98% | 13/20 |
| pcre-plain | 15.891 | 16.454 | +0.56% | 10/20 |
| miss-one | 11.567 | 11.623 | -0.05% | 10/20 |
| miss-first | 14.612 | 14.655 | +0.05% | 9/20 |
| miss-last | 14.177 | 12.499 | -11.27% | 19/20 |
| miss-exclude | 13.742 | 13.465 | -0.54% | 11/20 |
| miss-plain | 6.424 | 6.491 | -2.00% | 11/20 |
| list-one | 5.203 | 5.198 | +2.32% | 9/20 |
| list-first | 7.345 | 6.959 | -1.88% | 12/20 |
| list-last | 8.787 | 6.763 | -22.48% | 20/20 |
| list-exclude | 5.972 | 5.877 | -4.19% | 13/20 |

### CPU 10 verification

| Workload | a83df88 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed-one | 12.349 | 12.542 | +0.63% | 28/64 |
| fixed-first | 15.132 | 15.283 | +0.68% | 24/64 |
| fixed-last | 13.091 | 11.581 | -12.06% | 56/64 |
| fixed-exclude | 10.944 | 11.142 | -0.58% | 33/64 |
| fixed-plain | 7.447 | 7.520 | +1.20% | 28/64 |
| regex-one | 11.121 | 10.742 | -1.90% | 37/64 |
| regex-first | 12.672 | 12.550 | -1.08% | 35/64 |
| regex-last | 13.153 | 12.029 | -11.39% | 59/64 |
| regex-exclude | 10.843 | 10.538 | -1.22% | 37/64 |
| regex-plain | 9.281 | 9.310 | +0.26% | 30/64 |
| context-one | 12.019 | 12.133 | -0.93% | 36/64 |
| context-first | 13.910 | 14.167 | +0.80% | 30/64 |
| context-last | 14.598 | 12.962 | -10.35% | 61/64 |
| context-exclude | 11.326 | 11.358 | -0.17% | 36/64 |
| context-plain | 17.386 | 17.229 | -0.23% | 33/64 |
| pcre-one | 12.454 | 12.754 | +0.86% | 29/64 |
| pcre-first | 14.249 | 14.111 | -0.11% | 32/64 |
| pcre-last | 15.784 | 14.527 | -9.05% | 57/64 |
| pcre-exclude | 16.080 | 15.576 | -2.26% | 39/64 |
| pcre-plain | 14.810 | 14.623 | +2.02% | 31/64 |
| miss-one | 9.134 | 8.961 | -1.22% | 36/64 |
| miss-first | 12.774 | 12.478 | +0.79% | 29/64 |
| miss-last | 11.070 | 9.724 | -13.15% | 61/64 |
| miss-exclude | 8.561 | 8.653 | +0.29% | 31/64 |
| miss-plain | 4.054 | 4.066 | -0.51% | 34/64 |
| list-one | 3.939 | 3.812 | +0.42% | 31/64 |
| list-first | 6.008 | 6.302 | +0.91% | 26/64 |
| list-last | 5.814 | 4.300 | -24.83% | 64/64 |
| list-exclude | 3.576 | 3.567 | +0.30% | 31/64 |

### Throughput relative to a83df88, matching glob last

CPU 10, ratio of median times for identical work. Each # is 0.05x.

```text
baseline         ####################           1.00x
fixed-last       #######################        1.13x
regex-last       ######################         1.09x
context-last     #######################        1.13x
pcre-last        ######################         1.09x
miss-last        #######################        1.14x
list-last        ###########################    1.35x
```

### CPU 9 control follow-up, seed 83974, 2304 additional parity-checked launches

| Workload | a83df88 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed-one | 10.814 | 10.506 | -1.22% | 70/128 |
| fixed-first | 11.713 | 11.748 | +0.47% | 62/128 |
| fixed-plain | 7.105 | 7.326 | +3.57% | 42/128 |
| context-first | 14.754 | 14.730 | +0.57% | 59/128 |
| pcre-one | 13.787 | 13.948 | +0.73% | 57/128 |
| pcre-plain | 12.583 | 12.197 | -0.48% | 71/128 |
| miss-first | 11.921 | 11.784 | +0.77% | 56/128 |
| list-one | 3.960 | 3.838 | -1.41% | 74/128 |
| list-first | 6.140 | 5.950 | -0.23% | 65/128 |

## Guarded scan fallback position on 68f4e8a

The guarded scan from c3d14e2 and 20a872f falls back after eight
false byte pairs. Move just the eighth pair from row 4090 to row 9
by swapping two nonmatching records. The inputs have identical byte
frequencies, line counts, match positions and output. Dense regex counts
took 22.86% longer in the median pair on CPU 9 and 20.95% longer on
CPU 10. This compares input orders within the same binary.

* Sixteen files named 00 through 15, each 4096 rows of 63 bytes
  (right-padded with spaces) plus LF, 4 MiB total. Start with
  `target-4x` throughout. Zero-based rows 2 through 8 contain
  `e---0`. The eighth such row moves as above. Sparse matches
  are `needle` on row 32 and `target-42` on row 2080. Dense replaces
  every fourth row starting at 32 with alternating `needle` and
  `target-42` (1016 matches per file).
* C locale, explicit files in numeric order, `-j1 --no-mmap -I`
  for gg and rg, `-h` for GNU grep. Count with `-c` and include
  zero counts. Regex is `needle|target-[0-9][0-9]` (grep -E).
  Context uses `-C1` instead of counting, pcre uses `-P`,
  walk passes the directory instead of files (grep -r).
  Fixed and miss use `-F needle` and `-F missing` respectively.
* Warm end-to-end process time including output to a truncated
  regular file. Check raw stdout against rg, empty stderr and
  exit 0 for hits or 1 for misses on every timed run. Each tool
  runs 18 late/early pairs, alternating order and shuffling tool
  order (CPU 9, seed 9201). Rates below use early median time.
  Paired time is median percentage change from late to early.

| Mode | gg MiB/s | rg MiB/s | grep MiB/s | gg paired time |
|---|---:|---:|---:|---:|
| fixed | 637.2 | 1026.2 | 1076.7 | 1.15% |
| regex | 576.5 | 667.4 | 700.6 | 3.41% |
| context | 624.0 | 688.1 | 743.5 | -1.45% |
| pcre | 159.3 | 617.0 | 863.6 | 1.57% |
| walk | 587.8 | 683.8 | 719.3 | 6.14% |
| dense | 536.6 | 563.6 | 753.3 | 22.86% |
| dense-context | 305.0 | 313.5 | 395.3 | -1.07% |
| miss | 780.2 | 1198.7 | 1280.4 | 2.18% |

CPU 10 (seed 9202) varied the total number N of false pairs, keeping
rows 2 through N fixed and swapping row 4090 with N+1. With 7, 8,
9 and 16 pairs the respective dense gg changes were +6.01%, +20.95%,
+0.46% and +0.89%. Only N=8 crosses the fallback threshold before
the first match in one ordering alone. Early lost all 18 pairs there.

### Budget trial

Compare the unchanged binary against a trial raising the limit from
8 to 32 when at least 256 KiB remain at chunk entry. The sample guard
and ordinary matcher are unchanged. Each pair now uses identical
input bytes and flags. Use the early ordering unless labeled late.
Seven and sixteen use the corresponding early dense input. Burst
cases have only nonmatches, starting with two prefix rows, followed
by the specified number of false pairs and then prefix rows to EOF.
List uses `-j1 --files --sort path` on the sparse directory with
rg as reference. GNU grep also checked all search cases.
Balanced shuffled build order, median elapsed ms, negative paired
time favors the trial.

**Rejected.** The trial cut dense count time by 16.90% and 15.42%
on the two CPUs. But with one false pair at the end of every 128
rows (spread, 32 total, all other rows `target-4x`, no matches),
it lost 71 of 96 pairs and took 5.60% longer. Exhausting the larger
budget near EOF can restart ordinary matching over almost the entire
file. PCRE also showed small positive time changes across runs.
Keep the eight-pair limit. Any new approach should bound rescanning
and preserve matches overlapping the last rejected pair.

All 6144 timed launches across the input-order and build comparisons
passed byte and exit checks. The chunk-boundary suite passed on both
builds with the same eight known whole-word differences outside these
benchmarks. New cases bracket both limits and include a final numeric
match without a newline.

### CPU 9, seed 9233

| Workload | 68f4e8a ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 5.524 | 5.011 | -2.45% | 16/24 |
| regex | 6.966 | 5.958 | -14.71% | 24/24 |
| context | 7.512 | 7.400 | +0.02% | 12/24 |
| pcre | 27.818 | 28.947 | +1.59% | 11/24 |
| walk | 5.998 | 5.227 | -13.61% | 22/24 |
| dense | 6.982 | 5.944 | -16.90% | 24/24 |
| dense-context | 12.132 | 11.936 | -1.93% | 13/24 |
| miss | 4.576 | 4.606 | -2.58% | 14/24 |
| late | 5.521 | 5.484 | -0.20% | 13/24 |
| seven | 6.122 | 5.774 | -2.55% | 16/24 |
| sixteen | 7.621 | 6.124 | -18.69% | 23/24 |
| burst32 | 6.994 | 6.801 | +0.46% | 12/24 |
| burst33 | 7.126 | 6.708 | -4.92% | 15/24 |
| burst128 | 7.497 | 7.073 | +1.10% | 11/24 |
| list | 3.530 | 3.445 | -1.70% | 13/24 |

### CPU 10, seed 9234

| Workload | 68f4e8a ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 4.619 | 4.523 | -1.59% | 36/64 |
| regex | 6.648 | 5.629 | -13.99% | 61/64 |
| context | 6.617 | 6.788 | +0.70% | 31/64 |
| pcre | 23.516 | 23.722 | +0.79% | 28/64 |
| walk | 5.957 | 4.994 | -17.64% | 60/64 |
| dense | 8.917 | 7.505 | -15.42% | 57/64 |
| dense-context | 12.485 | 12.130 | -1.32% | 35/64 |
| miss | 4.055 | 3.983 | -0.74% | 35/64 |
| late | 4.772 | 4.678 | +0.64% | 30/64 |
| seven | 5.741 | 5.618 | -1.47% | 36/64 |
| sixteen | 6.801 | 5.707 | -15.85% | 62/64 |
| burst32 | 6.263 | 6.466 | +2.18% | 27/64 |
| burst33 | 6.670 | 6.475 | -0.09% | 32/64 |
| burst128 | 5.989 | 5.937 | -0.40% | 34/64 |
| list | 2.903 | 2.807 | -2.79% | 41/64 |

### CPU 9 extended controls, seed 9235

| Workload | 68f4e8a ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 5.927 | 5.907 | +0.20% | 44/96 |
| context | 6.022 | 6.045 | -0.77% | 51/96 |
| pcre | 23.278 | 23.512 | +0.84% | 38/96 |
| dense-context | 11.617 | 11.514 | -2.02% | 56/96 |
| late | 5.546 | 5.568 | +0.65% | 45/96 |
| burst32 | 5.793 | 5.844 | -0.21% | 51/96 |
| spread | 5.527 | 5.766 | +5.60% | 25/96 |

### Extended control throughput relative to baseline

Ratios of median times for the same input. Each # represents 0.025x.

```text
baseline         ########################################     1.000x
fixed            ########################################     1.003x
context          ########################################     0.996x
pcre             ########################################     0.990x
dense-context    ########################################     1.009x
late             ########################################     0.996x
burst32          ########################################     0.991x
spread           ######################################       0.959x
```

## Overlapping fallback on 9eca184

Keep the eight-pair budget. The trial records the exclusive end E of
the eighth rejected pair. All matches through that ending have been
ruled out, so the earliest remaining start is E + 1 minus the longer
branch length, clamped to the original search offset. Line extraction
still uses the full chunk. The numeric branch can start exactly at this
limit when its first digit forms the rejected ending.

Use the preceding 4 MiB matrix and flags on identical inputs for both
builds. Spread repeats a false pair every 128 rows. Spread8 moves to
one every 512 rows, putting the eighth near EOF. Hit replaces its last
false row with `e--needle`, so an actual match overlaps the rejected
pair. All three otherwise use `target-4x`. Check stdout byte for byte,
empty stderr and exit status on every launch against rg and, except for
listing, GNU grep. Fixed miss, bursts, spread and spread8 exit 1.
All other cases exit 0. Time one process per sample to a regular file
with warm caches and balanced shuffled build order. Report medians in
ms and median within-pair time changes. Negative favors the trial.

Keep the bounded restart. In the two full runs it reduced paired
time by 19.66–20.81% for spread8, 19.01–21.38% for hit and
4.75–5.78% for spread. These gains apply to late exhaustion.
Early exhaustion gives little room to skip work. The first PCRE
losses did not persist in the longer controls. Flat context paired
time rose 0.23% and 0.21%, with 63/128 and 94/192 wins respectively
and opposite median-time directions. No clear unrelated regression
emerged. No general speedup is inferred.

Flat controls use a single 4 MiB file containing 65536 rows of
`event target-42 payload` padded to the same width. Flat fixed
searches for `needle` and exits 1. All 7264 timed processes passed
the output and status checks. Another 96 cases compared counts,
lines, offsets and context across four digit spellings and six
padding lengths (0, 1, 31, 63, 4095 and 1048573). Both builds agreed
with rg and GNU grep. The boundary suite retained its eight known
whole-word differences outside this scan.

### CPU 9, seed 9409

| Workload | 9eca184 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 6.102 | 5.986 | -1.55% | 13/24 |
| regex | 7.678 | 7.333 | -3.74% | 15/24 |
| context | 6.298 | 6.159 | +0.30% | 12/24 |
| pcre | 24.249 | 24.156 | +0.31% | 9/24 |
| walk | 7.251 | 6.823 | -1.79% | 13/24 |
| dense | 7.371 | 7.391 | -0.91% | 14/24 |
| dense-context | 11.778 | 11.749 | -1.23% | 14/24 |
| miss | 4.048 | 4.012 | +0.69% | 10/24 |
| late | 4.888 | 4.948 | +2.15% | 9/24 |
| seven | 4.952 | 4.852 | +1.51% | 11/24 |
| sixteen | 6.019 | 6.357 | +3.28% | 10/24 |
| burst32 | 5.652 | 6.032 | +0.74% | 11/24 |
| burst33 | 5.677 | 5.684 | +0.58% | 11/24 |
| burst128 | 5.138 | 5.198 | +2.13% | 9/24 |
| list | 2.587 | 2.599 | -2.00% | 15/24 |
| spread | 5.579 | 5.079 | -5.78% | 20/24 |
| spread8 | 5.591 | 4.502 | -20.81% | 24/24 |
| hit | 6.266 | 5.001 | -19.01% | 24/24 |

### CPU 10, seed 9410

| Workload | 9eca184 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 4.095 | 4.074 | -1.48% | 36/64 |
| regex | 5.315 | 5.220 | -1.18% | 40/64 |
| context | 5.143 | 5.167 | +0.01% | 32/64 |
| pcre | 21.855 | 22.151 | +1.09% | 24/64 |
| walk | 5.260 | 5.214 | +0.52% | 28/64 |
| dense | 6.041 | 5.950 | -0.88% | 37/64 |
| dense-context | 10.331 | 10.558 | +0.22% | 30/64 |
| miss | 4.425 | 4.458 | -0.15% | 32/64 |
| late | 4.537 | 4.524 | +0.18% | 30/64 |
| seven | 4.668 | 4.666 | +0.17% | 32/64 |
| sixteen | 6.335 | 6.393 | +0.33% | 29/64 |
| burst32 | 5.390 | 5.335 | -1.01% | 36/64 |
| burst33 | 5.139 | 5.049 | -0.82% | 39/64 |
| burst128 | 5.086 | 5.017 | -1.28% | 38/64 |
| list | 2.574 | 2.566 | -1.30% | 35/64 |
| spread | 5.868 | 5.499 | -4.75% | 53/64 |
| spread8 | 5.383 | 4.299 | -19.66% | 62/64 |
| hit | 5.070 | 3.973 | -21.38% | 63/64 |

### CPU 10 throughput compared with 9eca184 (seed 9410)

Median baseline time divided by median trial time, 0.05x per #.

```text
baseline         ####################         1.000x
fixed            ####################         1.005x
regex            ####################         1.018x
context          ####################         0.995x
pcre             ####################         0.987x
walk             ####################         1.009x
dense            ####################         1.015x
dense-context    ####################         0.978x
miss             ####################         0.993x
late             ####################         1.003x
seven            ####################         1.000x
sixteen          ####################         0.991x
burst32          ####################         1.010x
burst33          ####################         1.018x
burst128         ####################         1.014x
list             ####################         1.003x
spread           #####################        1.067x
spread8          #########################    1.252x
hit              ##########################   1.276x
```

### CPU 9 controls, seed 9411

| Workload | 9eca184 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| pcre | 23.247 | 23.242 | -0.50% | 66/128 |
| walk | 5.386 | 5.434 | -0.00% | 64/128 |
| dense-context | 11.320 | 11.466 | -0.20% | 66/128 |
| late | 6.616 | 6.557 | -0.98% | 69/128 |
| seven | 5.492 | 5.382 | -0.21% | 66/128 |
| sixteen | 6.338 | 6.274 | -0.56% | 73/128 |
| flat-fixed | 4.029 | 4.054 | -0.83% | 70/128 |
| flat-regex | 5.784 | 5.821 | +0.03% | 63/128 |
| flat-context | 11.564 | 11.607 | +0.23% | 63/128 |
| flat-pcre | 26.526 | 26.412 | +0.55% | 55/128 |

### CPU 10 controls, seed 9412

| Workload | 9eca184 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| flat-regex | 7.578 | 7.584 | -1.49% | 109/192 |
| flat-context | 12.523 | 12.497 | +0.21% | 94/192 |
| flat-pcre | 26.926 | 27.030 | -0.55% | 100/192 |
| pcre | 24.251 | 24.107 | -0.23% | 100/192 |

## Header placement and prefix sampling on 18d36fb

On the published build, moving a 4 KiB block from the end to the
start of each file hid the recurring numeric prefix from the first
KiB. The same lines, match positions and count outputs produced the
following times on CPU 9 (seed 181, 24 alternating-order pairs shuffled
in equal proportions). Paired time compares header to footer.

| Regex count | Footer ms | Header ms | Paired time | Header wins |
|---|---:|---:|---:|---:|
| regex | 7.106 | 8.377 | +16.25% | 0/24 |
| dense | 7.652 | 8.861 | +13.80% | 2/24 |
| absent | 7.327 | 8.336 | +15.66% | 1/24 |

The trial checks a second 1 KiB sample starting halfway through a
chunk of at least 64 KiB only when the first sample fails. It requires
two occurrences within one sample. The eight-false-pair budget and
overlap-safe restart stay unchanged.

* Use the 4 MiB layout, C locale, flags and output checks from the
  preceding fallback experiment. Each file contains 4096 space-padded
  64-byte rows including LF. Fill with `target-4x` and replace the first
  64 rows with `header` (last 64 for footer). Sparse adds `needle` at
  zero-based row 128 and `target-42` at 2176. Dense alternates those
  matches every fourth row from 128 through 3996. Absent has neither.
* Plain replaces all sparse nonmatches with `nothing`. Trap starts
  with 2048 such rows, two prefix misses and then 2046 rows of ten
  lowercase e bytes. Fallback adds `e---0` to absent in place of every
  512th row. Miss, absent, trap and fallback exit 1, others exit 0.
* Compare builds on identical bytes, command flags and regular-file
  output, with warm caches and balanced shuffled order. The tables give
  median elapsed ms and median paired changes, negative favoring the
  trial. Check stdout bytes and exit status against rg with empty
  stderr, plus GNU grep for all searches except sorted file listing.

**Rejected.** Header regex counts took 13.07% and 13.64% less
time in the two runs. But a misleading midpoint (trap) cost 2.96%
and 3.22%, losing 62 of 88 pairs. PCRE also took 2.24% and 2.35%
longer, though these runs do not establish a cause. Keep the original
first-KiB selector and the new regression fixtures.

All 2784 timed launches passed output and status checks, including
144 in the placement screen. Another 96 checks compared both builds,
rg and GNU grep on four digit spellings with counts, byte offsets,
lines and context at 64 KiB and 1 MiB and one byte on either side.
The chunk-boundary suite passed on both builds with the same eight
previously recorded whole-word differences.

### CPU 9, seed 182

| Workload | 18d36fb ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 5.141 | 5.330 | +2.40% | 10/24 |
| regex | 7.132 | 6.113 | -13.07% | 24/24 |
| context | 5.705 | 5.492 | -0.48% | 13/24 |
| pcre | 23.593 | 23.906 | +2.24% | 9/24 |
| walk | 5.127 | 4.584 | -11.88% | 24/24 |
| dense | 5.722 | 4.830 | -16.01% | 24/24 |
| dense-context | 12.403 | 12.002 | -2.36% | 15/24 |
| miss | 4.479 | 4.424 | -0.18% | 13/24 |
| list | 2.694 | 2.672 | -1.93% | 15/24 |
| absent | 5.618 | 4.986 | -14.02% | 22/24 |
| footer | 4.415 | 4.481 | +1.38% | 8/24 |
| dense-footer | 4.605 | 4.675 | -1.18% | 13/24 |
| plain | 4.232 | 4.222 | +0.33% | 11/24 |
| trap | 4.251 | 4.565 | +2.96% | 6/24 |
| fallback | 5.819 | 4.952 | -14.60% | 24/24 |

### CPU 10, seed 183

| Workload | 18d36fb ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 6.395 | 6.403 | +0.96% | 28/64 |
| regex | 8.629 | 7.496 | -13.64% | 59/64 |
| context | 6.602 | 6.447 | -2.29% | 35/64 |
| pcre | 25.064 | 26.251 | +2.35% | 28/64 |
| walk | 5.983 | 5.079 | -13.99% | 59/64 |
| dense | 6.635 | 5.612 | -15.23% | 63/64 |
| dense-context | 12.078 | 11.586 | -0.25% | 32/64 |
| miss | 5.527 | 5.553 | +1.59% | 29/64 |
| list | 3.413 | 3.402 | -0.59% | 34/64 |
| absent | 6.893 | 5.931 | -10.96% | 59/64 |
| footer | 5.061 | 5.084 | +0.93% | 26/64 |
| dense-footer | 5.436 | 5.370 | -0.68% | 35/64 |
| plain | 5.453 | 5.403 | -2.31% | 36/64 |
| trap | 5.778 | 6.102 | +3.22% | 20/64 |
| fallback | 6.745 | 6.118 | -9.61% | 57/64 |

### CPU 10 throughput relative to 18d36fb

Ratio of median elapsed times for identical work, 0.05x per #.

```text
baseline         ####################       1.000x
fixed            ####################       0.999x
regex            #######################    1.151x
context          ####################       1.024x
pcre             ###################        0.955x
walk             ########################   1.178x
dense            ########################   1.182x
dense-context    #####################      1.042x
miss             ####################       0.995x
list             ####################       1.003x
absent           #######################    1.162x
footer           ####################       0.995x
dense-footer     ####################       1.012x
plain            ####################       1.009x
trap             ###################        0.947x
fallback         ######################     1.102x
```

## Shared byte 16 positions from the end on c5f52a8

Test one regex count workload with `Zbbbbbbbbbbbbbbbe|ZZaaaaaaaaaaaaa[0-9][0-9]`.
The only common aligned byte is Z at distance 16. The trial extends
the maximum distance by one byte. It keeps the eight-hit limit,
first-KiB sampling and overlap-safe restart.

The initial screen on CPU 9 (seed 181) used the original build
with two different literals, `bZbbbbbbbbbbbbbbe` and
`Zbbbbbbbbbbbbbbbe`, keeping the numeric branch and matching
lines identical. This screen isolates a workload for testing.
Only the subsequent same-pattern build comparisons measure the change.

| Screen | Distance 15 ms | Distance 16 ms | Paired time | Distance 16 wins |
|---|---:|---:|---:|---:|
| sparse | 5.668 | 5.650 | -0.47% | 17/32 |
| dense | 6.347 | 6.605 | +5.30% | 5/32 |
| miss | 5.658 | 5.647 | -1.80% | 23/32 |

* One 4 MiB file of 65536 rows, each padded with spaces to 63
  bytes plus LF. Start with the numeric prefix followed by `4x`.
  For sparse, replace every 2048th row starting at zero-based row 32.
  For dense, replace every fourth starting there. At replaced indices
  congruent to 32 modulo 4096 use the numeric prefix and `42`,
  otherwise both literals separated by a space. Expected counts
  are 32 and 16376. Miss has no replacements. Poison replaces
  everything after the first 16 rows with Z, 15 hyphens and 0
  on each row. Plain uses `nothing` for sparse nonmatching rows.
* Warm, C locale, one worker, `--no-mmap -I -c --include-zero`,
  regular file output. Distance15 uses the sparse file and the
  first literal, fixed uses the second with `-F`, pcre uses `-P`
  on sparse, and context uses dense with `-C1` instead of counts.
  Compare unmodified stdout bytes, empty stderr and status 1
  for miss and poison, 0 otherwise, with rg and GNU grep
  (ERE, fixed or PCRE as appropriate).
* Each pair runs the same pattern and input with balanced shuffled
  build order. Median wall time includes process startup. Negative
  median paired changes favor the trial.

**Rejected under the cross-mode performance gate.** Dense counts
took 34.56–35.01% less time, sparse counts 24.38–28.21% less and
no-match counts 26.64–27.94% less. But on CPU 9 the PCRE control
rose 0.90% then 0.93%. The trial lost 99 of the 160 follow-up pairs.
CPU 10 was inconclusive (−0.13%, then +0.25%). This is evidence of
a small CPU-specific risk. The cause remains unknown. Keep the distance limit at 15.

All 4480 timed launches including the 192 screening launches passed
output and exit checks. Both builds also matched rg and GNU grep in
96 combinations of four digit spellings, six padding lengths and
four output modes with an unterminated final line. The chunk-boundary
suite passed with its eight previously recorded whole-word differences.

### CPU 9, seed 182

| Workload | c5f52a8 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| sparse | 6.352 | 4.631 | -28.21% | 32/32 |
| dense | 7.922 | 5.234 | -35.01% | 32/32 |
| miss | 6.804 | 5.019 | -26.64% | 32/32 |
| poison | 4.396 | 4.443 | -0.55% | 16/32 |
| plain | 4.620 | 4.662 | +0.84% | 14/32 |
| distance15 | 5.719 | 5.767 | -0.27% | 17/32 |
| context | 10.859 | 11.183 | -0.00% | 16/32 |
| fixed | 3.476 | 3.438 | -0.93% | 17/32 |
| pcre | 19.926 | 20.013 | +0.90% | 12/32 |

### CPU 10, seed 183

| Workload | c5f52a8 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| sparse | 7.055 | 5.267 | -24.38% | 94/96 |
| dense | 6.224 | 4.115 | -34.56% | 96/96 |
| miss | 5.304 | 3.817 | -27.94% | 96/96 |
| poison | 3.385 | 3.372 | +0.43% | 45/96 |
| plain | 4.198 | 4.237 | +0.97% | 42/96 |
| distance15 | 5.586 | 5.515 | +0.37% | 45/96 |
| context | 12.017 | 12.175 | +0.26% | 48/96 |
| fixed | 3.752 | 3.724 | -0.14% | 51/96 |
| pcre | 20.598 | 20.744 | -0.13% | 50/96 |

### CPU 10 throughput relative to c5f52a8 (seed 183)

Ratio of median elapsed times for identical work, 0.05x per #.

```text
baseline         ####################             1.000x
sparse           ###########################      1.339x
dense            ##############################   1.513x
miss             ############################     1.390x
poison           ####################             1.004x
plain            ####################             0.991x
distance15       ####################             1.013x
context          ####################             0.987x
fixed            ####################             1.008x
pcre             ####################             0.993x
```

### CPU 9 controls, seed 184

| Workload | c5f52a8 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| plain | 4.478 | 4.436 | +0.11% | 79/160 |
| context | 12.333 | 12.359 | -0.05% | 81/160 |
| pcre | 21.428 | 21.661 | +0.93% | 61/160 |
| distance15 | 5.975 | 5.952 | -0.23% | 82/160 |
| poison | 4.130 | 4.177 | +0.06% | 79/160 |

### CPU 10 PCRE confirmation, seed 185

| Workload | c5f52a8 ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| pcre | 21.000 | 20.948 | +0.25% | 93/192 |

## Whole-word alternative correctness controls on 6a27a6a

Use separate correctness and timing inputs. The old binary misses
matches on the reported inputs, so comparing its time on those inputs
would reward doing less work. Require the same stdout bytes and status
as rg before and during timing. All timed cases exit 0 with empty stderr.

* C locale, `-j1 --no-mmap -I`, output to a regular file, warm caches.
  Each 2 MiB file has 32768 rows padded to 63 bytes plus LF.
  Write `needle target-42` every 256 rows on sparse and every four on
  dense, starting at zero. Other rows contain `target-4x`.
* Sparse uses fixed `-F -c needle`, regex `-c 'needle|target-[0-9][0-9]'`
  and pcre `-P -c 'target-(?:42|39)'`. Dense uses the regex with
  `-C1` instead of counting, word `-F -wc -e needle -e target` and
  pcword `-P -wc 'target-(?:42|39)'`. Empty uses
  `-F -wc -e '' -e x` on 1024 repetitions of `x\n!\nxx\nx x\n`.
* Balanced shuffled pairs. Report median wall time in ms and median
  within-pair elapsed time changes. Negative favors the candidate.

Reject the unconditional literal retry and PCRE assertion. Word,
empty and pcword rose 2.00%, 3.78% and 4.45% on CPU 9 and 2.15%,
2.64% and 5.81% on CPU 10. The next version narrowed the retry but
retained 14 Unicode discrepancies in the extended comparison and
slowed dense context by 4.37% and 1.23%. Both screens used 32 pairs
on CPU 9 and 64 on CPU 10 (seeds 232 and 233).

A third trial fixed the Unicode retry but raised PCRE count time
by 2.81% and 3.42% (96 and 128 pairs, seeds 236 and 237). Reject
that layout. The final version places the new fields after existing
fields, with an additional guard for case-insensitive PCRE alternatives.
These measurements do not isolate the effect of field placement.

The final version matched rg in all 282 additional cases, correcting
133 baseline differences. These cover fixed sets via repeated -e and
-f, empty and nonempty branches, Unicode, parallel counts, and PCRE
alternation. The two previously recorded PCRE empty-arm counts now
give 2 and 3. Strict chunk tests include the eight former misses.

On the final version all 4864 timed launches matched the reference.
The main PCRE control changed by −1.48% and +1.70%. In a separate
CPU 10 run, shuffle all six orders of baseline, candidate and a
byte-identical baseline copy 32 times each. The paired changes
for the candidate were smaller in magnitude than the differences
between the baseline copies on each control. The PCRE result still
leans slower on CPU 10. Small effects remain uncertain. Treat this
as a correctness fix without a speed claim.

### CPU 9, seed 238

| Workload | 6a27a6a ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 3.533 | 3.445 | -2.87% | 64/96 |
| regex | 3.479 | 3.393 | -1.80% | 62/96 |
| context | 6.457 | 6.426 | -0.19% | 50/96 |
| pcre | 11.546 | 11.421 | -1.48% | 56/96 |
| word | 5.931 | 5.991 | +0.48% | 46/96 |
| empty | 2.835 | 2.755 | -1.93% | 65/96 |
| pcword | 12.645 | 12.646 | +0.82% | 42/96 |

### CPU 10, seed 239

| Workload | 6a27a6a ms | Trial ms | Paired time | Trial wins |
|---|---:|---:|---:|---:|
| fixed | 3.826 | 3.725 | -1.62% | 77/128 |
| regex | 3.804 | 3.657 | -1.84% | 78/128 |
| context | 6.620 | 6.553 | -0.72% | 70/128 |
| pcre | 12.099 | 12.077 | +1.70% | 53/128 |
| word | 5.881 | 5.943 | +0.46% | 58/128 |
| empty | 2.982 | 2.930 | -2.49% | 74/128 |
| pcword | 11.806 | 11.808 | +0.91% | 53/128 |

### CPU 10, seed 240, shared baseline per triple

| Workload | 6a27a6a ms | Compared ms | Paired time | Compared wins |
|---|---:|---:|---:|---:|
| word-trial | 6.429 | 6.411 | +0.23% | 93/192 |
| word-copy | 6.429 | 6.288 | -1.91% | 115/192 |
| pcword-trial | 12.542 | 12.598 | +0.05% | 96/192 |
| pcword-copy | 12.542 | 12.419 | -0.73% | 105/192 |
| pcre-trial | 11.581 | 11.752 | +0.94% | 81/192 |
| pcre-copy | 11.581 | 11.431 | -1.23% | 116/192 |

### CPU 10 throughput relative to 6a27a6a (seed 239)

Median baseline time divided by median candidate time, 0.05x per #.

```text
baseline       ####################      1.000x
fixed          #####################     1.027x
regex          #####################     1.040x
context        ####################      1.010x
pcre           ####################      1.002x
word           ####################      0.990x
empty          ####################      1.018x
pcword         ####################      1.000x
```

## Mixed-chunk regex count on 3ae4ecf

Measure the existing guarded scan against an ordinary-scan control
on one 16 MiB file. The control uses the same Goose build recipe and
source except that `use_tail_filter` returns false for every valid
distance. The published build retains the first-KiB guard, eight
false pairs and overlap-safe restart. This comparison includes any
code layout effects from compiling the control.

* Write 262144 rows of 64 bytes. Begin each with the zero-based row
  number as six decimal digits and a space, append the payload, pad
  to 63 bytes with spaces and terminate with LF. Repeat this sequence
  of four 1 MiB blocks four times, indexing rows within each from zero.
  1. Fill with `target-4x`, replacing rows 128 and 8320 with
     `needle` and `target-42` respectively.
  2. Use `ordinary row` with those same replacements.
  3. Fill with `target-4x` and replace every 2048th row starting
     at 2047 with `e---0`. The eighth false pair is in the final row.
  4. Fill with `target-4x`. Replace every fourth row starting at
     zero with `needle` in the first half and `target-42` in the second.
* SHA-256 of the input is
  `f854b89bd404125787e4fbbc9d9b8feb23deb9fd9ecb31113de9270aa141cca0`.
* In the C locale search for `needle|target-[0-9][0-9]`. Use
  `-j1 --no-mmap -I -c --include-zero` for gg and rg 16.0.0 and
  `-E -c` for GNU grep 3.11. Before timing require identical selected
  lines in order (1049600 bytes), count 16400 with status 0, and
  count 0 with status 1 on block three alone. Require empty stderr.
* Warm each tool once per CPU. Shuffle all 24 four-tool orders twice
  as one list with Python Random(3100 + CPU). Time end-to-end launches
  with captured output. Check exact count bytes and exit status on
  every run. Report median elapsed ms and MiB/s from unrounded medians.

| CPU | Tool | Median ms | MiB/s |
|---:|---|---:|---:|
| 9 | gg ordinary | 11.053 | 1447.5 |
| 9 | gg guarded | 8.613 | 1857.7 |
| 9 | rg | 11.960 | 1337.8 |
| 9 | GNU grep | 12.559 | 1274.0 |
| 10 | gg ordinary | 11.303 | 1415.6 |
| 10 | gg guarded | 8.808 | 1816.4 |
| 10 | rg | 12.011 | 1332.1 |
| 10 | GNU grep | 12.591 | 1270.8 |

Throughput in MiB/s, rounded to one # per 50 MiB/s.

```text
 9  gg ordinary  #############################            1447.5
 9  gg guarded   #####################################    1857.7
 9  rg           ###########################              1337.8
 9  GNU grep     #########################                1274.0
10  gg ordinary  ############################             1415.6
10  gg guarded   ####################################     1816.4
10  rg           ###########################              1332.1
10  GNU grep     #########################                1270.8
```

All 384 timed launches passed. The published guard won 47 of 48
paired rounds on each CPU. Median within-round elapsed time fell
21.33% on CPU 9 and 21.60% on CPU 10 relative to the ordinary scan.
Keep the existing implementation. This measures the combined effect
on this file, without attributing the gain to an individual block or
extrapolating to other search modes.

## Recursive traversal with guarded counts on 49509fd

Split the preceding mixed-chunk file into 256 consecutive 64 KiB files.
For file number n from 0 to 255 use directory d followed by the
two-digit quotient of n divided by 16, then p followed by the
three-digit n and .log, starting at `tree/d00/p000.log`. Concatenation
in path order reproduced the preceding SHA-256. This workload
includes directory walking, file opens, scanning and path sorting.
The guard-disabled control and published scanner use the preceding
build procedure. The source is unchanged since 3ae4ecf.

Run `-j1 --no-mmap --sort path -H -c --include-zero 'needle|target-[0-9][0-9]' tree`
in the C locale. Before timing compare each tool with independently
selected fixture lines and counts. Require all 16400 path-prefixed
lines (1344800 bytes) and 256 counts (5248 bytes) with exit 0.
Require 16 zero counts (320 bytes) and exit 1 on `tree/d02`. Check
empty stderr throughout. GNU grep 3.11 uses `-r -H -E` with or without
`-c`. Its untimed output is stably sorted by path. All timed tools
produce the required byte order directly.

Warm each tool once per CPU. Shuffle eight copies of the six tool
orders with Python Random(4200 + CPU). Each of the 48 rounds times
one end-to-end launch per tool and checks the raw count bytes and
exit status. Throughput uses the unrounded median elapsed time.

| CPU | Tool | Median ms | MiB/s |
|---:|---|---:|---:|
| 9 | gg ordinary | 15.225 | 1050.9 |
| 9 | gg guarded | 12.871 | 1243.1 |
| 9 | rg | 15.430 | 1036.9 |
| 10 | gg ordinary | 13.644 | 1172.6 |
| 10 | gg guarded | 11.560 | 1384.0 |
| 10 | rg | 14.275 | 1120.9 |

Throughput in MiB/s, rounded to one # per 50 MiB/s.

```text
 9  gg ordinary  #####################          1050.9
 9  gg guarded   #########################      1243.1
 9  rg           #####################          1036.9
10  gg ordinary  #######################        1172.6
10  gg guarded   ############################   1384.0
10  rg           ######################         1120.9
```

All 288 timed launches passed. The guard won 46 of 48 rounds on
CPU 9 and 47 of 48 on CPU 10. Median paired elapsed time fell
16.90% and 16.39% respectively against the ordinary scan. Retain
the existing guard. These figures cover the complete recursive
count command and do not isolate directory traversal cost.

## Mixed-chunk regex byte offsets and context on 24125d2

Reuse the 16 MiB mixed-chunk count input from 3ae4ecf, verified by
SHA-256, and the same ordinary (guard disabled) and published builds.
Run `-b` and `-C1` separately with `needle|target-[0-9][0-9]` in the
C locale. Both gg builds and rg use `-j1 --no-mmap -I`. GNU grep
uses `-E`. Byte offsets exercise the guard on repeated prefixes.
Context follows a separate path and serves as a regression control.

For each selected row i, expect the decimal value of 64 × i, a colon
and the original row for `-b` (1188992 bytes). For `-C1`, take the
union of selected rows and their immediate neighbors in file order,
inserting `--` and LF between disjoint groups (3197997 bytes).
Require exact output, exit 0 and empty stderr. Also check empty output,
exit 1 and empty stderr on the third MiB alone before timing.

Warm each tool once per mode and CPU. Shuffle two copies of all 24
tool orders with Python Random(5200 + CPU) for each mode. Time each
process through output capture and validate every result afterward.
Rates use 16 MiB divided by unrounded median seconds.

| CPU-mode | Tool | Median ms | MiB/s |
|---|---|---:|---:|
| 9-offset | gg ordinary | 12.402 | 1290.1 |
| 9-offset | gg guarded | 9.593 | 1667.9 |
| 9-offset | rg | 15.905 | 1006.0 |
| 9-offset | GNU grep | 16.301 | 981.5 |
| 9-context | gg ordinary | 15.761 | 1015.2 |
| 9-context | gg guarded | 15.767 | 1014.8 |
| 9-context | rg | 18.430 | 868.2 |
| 9-context | GNU grep | 19.970 | 801.2 |
| 10-offset | gg ordinary | 13.233 | 1209.1 |
| 10-offset | gg guarded | 10.563 | 1514.7 |
| 10-offset | rg | 16.733 | 956.2 |
| 10-offset | GNU grep | 17.126 | 934.3 |
| 10-context | gg ordinary | 16.350 | 978.6 |
| 10-context | gg guarded | 16.317 | 980.6 |
| 10-context | rg | 18.907 | 846.2 |
| 10-context | GNU grep | 20.519 | 779.8 |

Throughput in MiB/s, rounded to one # per 50 MiB/s.

```text
9-offset   gg ordinary  ##########################          1290.1
9-offset   gg guarded   #################################   1667.9
9-offset   rg           ####################                1006.0
9-offset   GNU grep     ####################                 981.5
9-context  gg ordinary  ####################                1015.2
9-context  gg guarded   ####################                1014.8
9-context  rg           #################                    868.2
9-context  GNU grep     ################                     801.2
10-offset  gg ordinary  ########################            1209.1
10-offset  gg guarded   ##############################      1514.7
10-offset  rg           ###################                  956.2
10-offset  GNU grep     ###################                  934.3
10-context gg ordinary  ####################                 978.6
10-context gg guarded   ####################                 980.6
10-context rg           #################                    846.2
10-context GNU grep     ################                     779.8
```

All 768 timed launches passed. For offsets the guarded build won
47/48 and 41/48 rounds on CPUs 9 and 10. Median paired elapsed time
fell 22.02% and 20.13%. Context wins were 25/48 and 30/48 with
paired changes of −0.14% and −1.09%. CPU 9's separate context
medians show a 0.006 ms slowdown, reversed on CPU 10. No consistent
context regression or guard benefit is evident there. Keep the
existing implementation and limit the speedup claim to offsets
on this input.

## Filename and line-number output on d8fc799

Use the SHA-256 verified 16 MiB mixed file from 3ae4ecf and the
same guard-disabled control build. Search `mixed` in the C locale
for `needle|target-[0-9][0-9]`. Add either `-H` or `-n` to
`-j1 --no-mmap -I` for gg and rg and to `-E` for GNU grep.
Filename output can use the guarded scan. Line numbering prevents
sparse skipping and serves as a cross-mode control.

Prefix each of the 16400 expected rows with `mixed:` (1148000 bytes
total) or its one-based decimal line number and a colon (1160293
bytes). Require byte equality, exit 0 and empty stderr. Before timing,
check the third MiB alone for empty stdout and stderr and exit 1.

Use the d8fc799 protocol on each CPU and mode. Warm each tool once,
shuffle two copies of all 24 tool orders with Python Random(5200 + CPU)
and measure through output capture. Verify each result outside timing.
Throughput uses the unrounded median of 48 launches per tool.

| CPU-mode | Tool | Median ms | MiB/s |
|---|---|---:|---:|
| 9-H | gg ordinary | 12.366 | 1293.9 |
| 9-H | gg guarded | 9.942 | 1609.4 |
| 9-H | rg | 14.791 | 1081.7 |
| 9-H | GNU grep | 15.541 | 1029.5 |
| 9-n | gg ordinary | 12.893 | 1241.0 |
| 9-n | gg guarded | 12.924 | 1238.0 |
| 9-n | rg | 16.391 | 976.2 |
| 9-n | GNU grep | 17.290 | 925.4 |
| 10-H | gg ordinary | 12.828 | 1247.3 |
| 10-H | gg guarded | 10.404 | 1537.8 |
| 10-H | rg | 15.113 | 1058.7 |
| 10-H | GNU grep | 16.197 | 987.8 |
| 10-n | gg ordinary | 12.711 | 1258.7 |
| 10-n | gg guarded | 12.705 | 1259.3 |
| 10-n | rg | 16.403 | 975.4 |
| 10-n | GNU grep | 17.116 | 934.8 |

Throughput in MiB/s, rounded to one # per 50 MiB/s.

```text
9-H    gg ordinary  ##########################          1293.9
9-H    gg guarded   ################################    1609.4
9-H    rg           ######################              1081.7
9-H    GNU grep     #####################               1029.5
9-n    gg ordinary  #########################           1241.0
9-n    gg guarded   #########################           1238.0
9-n    rg           ####################                 976.2
9-n    GNU grep     ###################                  925.4
10-H   gg ordinary  #########################           1247.3
10-H   gg guarded   ###############################     1537.8
10-H   rg           #####################               1058.7
10-H   GNU grep     ####################                 987.8
10-n   gg ordinary  #########################           1258.7
10-n   gg guarded   #########################           1259.3
10-n   rg           ####################                 975.4
10-n   GNU grep     ###################                  934.8
```

All 768 timed launches passed. For `-H` the guard won 48/48 and
46/48 rounds on CPUs 9 and 10. Median paired elapsed time fell
19.72% and 18.16% respectively.

For `-n` the guarded build won only 22/48 and 21/48 rounds.
Median paired elapsed time rose 0.76% and 1.06%. The middle 16
paired changes spanned −1.80% to +3.01% and −1.29% to +2.92%.
Treat this as a possible small regression. The separate tool
medians move in opposite directions across CPUs, and this path
bypasses the guard, so the cause remains uncertain. Keep the
scanner unchanged and limit the gain to filename output here.

## Full matching lines across engines on bd24a75

Use the SHA-256 verified 16 MiB mixed input from 3ae4ecf. Its previous
count benchmark checked full lines before timing. Here each timed
command emits all 16400 matching lines in file order (1049600 bytes).
In the C locale use `-j1 --no-mmap -I` with both gg builds and rg.
Use the following searches on the same file for all four tools.

* Regex uses `needle|target-[0-9][0-9]` with `-E` for GNU grep.
* Fixed uses `-F -e needle -e target-42`. These literals select the
  same rows on this fixture only.
* PCRE uses `-P 'needle|target-[0-9][0-9]'`.

Compare the published scanner with the ordinary build from the
3ae4ecf protocol. Only the regex mode exercises the scan guard.
Both gg launchers use byte-identical copies of the published PCRE2
helper, so PCRE measures the whole command including dispatch.
Fixed and PCRE are controls for timing variation across modes.

Check stdout against the generator's selected rows, require empty
stderr and exit 0, and verify empty output and exit 1 on the third
MiB alone before timing. Follow the d8fc799 schedule on each CPU
and mode with one warmup per tool and 48 balanced rounds. Check
each result after timing through output capture. Compute rates
from unrounded median elapsed times.

| CPU-mode | Tool | Median ms | MiB/s |
|---|---|---:|---:|
| 9-regex | gg ordinary | 14.036 | 1139.9 |
| 9-regex | gg guarded | 11.598 | 1379.5 |
| 9-regex | rg | 16.988 | 941.9 |
| 9-regex | GNU grep | 18.833 | 849.6 |
| 9-F | gg ordinary | 24.520 | 652.5 |
| 9-F | gg guarded | 24.331 | 657.6 |
| 9-F | rg | 9.606 | 1665.7 |
| 9-F | GNU grep | 13.719 | 1166.3 |
| 9-P | gg ordinary | 68.116 | 234.9 |
| 9-P | gg guarded | 68.027 | 235.2 |
| 9-P | rg | 16.917 | 945.8 |
| 9-P | GNU grep | 15.430 | 1036.9 |
| 10-regex | gg ordinary | 15.013 | 1065.7 |
| 10-regex | gg guarded | 12.564 | 1273.5 |
| 10-regex | rg | 17.975 | 890.1 |
| 10-regex | GNU grep | 22.234 | 719.6 |
| 10-F | gg ordinary | 23.840 | 671.1 |
| 10-F | gg guarded | 23.749 | 673.7 |
| 10-F | rg | 9.271 | 1725.8 |
| 10-F | GNU grep | 13.229 | 1209.5 |
| 10-P | gg ordinary | 67.725 | 236.2 |
| 10-P | gg guarded | 67.638 | 236.6 |
| 10-P | rg | 16.867 | 948.6 |
| 10-P | GNU grep | 15.466 | 1034.5 |

Throughput in MiB/s, rounded to one # per 50 MiB/s.

```text
9-regex   gg ordinary  #######################              1139.9
9-regex   gg guarded   ############################         1379.5
9-regex   rg           ###################                   941.9
9-regex   GNU grep     #################                     849.6
9-F       gg ordinary  #############                         652.5
9-F       gg guarded   #############                         657.6
9-F       rg           #################################    1665.7
9-F       GNU grep     #######################              1166.3
9-P       gg ordinary  #####                                 234.9
9-P       gg guarded   #####                                 235.2
9-P       rg           ###################                   945.8
9-P       GNU grep     #####################                1036.9
10-regex  gg ordinary  #####################                1065.7
10-regex  gg guarded   #########################            1273.5
10-regex  rg           ##################                    890.1
10-regex  GNU grep     ##############                        719.6
10-F      gg ordinary  #############                         671.1
10-F      gg guarded   #############                         673.7
10-F      rg           ###################################  1725.8
10-F      GNU grep     ########################             1209.5
10-P      gg ordinary  #####                                 236.2
10-P      gg guarded   #####                                 236.6
10-P      rg           ###################                   948.6
10-P      GNU grep     #####################                1034.5
```

All 1152 timed results passed. On CPUs 9 and 10 the guarded build
won 47/48 and 45/48 regex rounds. Median paired elapsed time fell
18.61% and 22.72%. Fixed fell 1.20% and 0.61% (30 and 28 wins).
PCRE fell 0.16% and rose 0.09% (25 and 23 wins). Neither control
shows a consistent slowdown. Attribute no control gain to the guard.

On this input gg led both references for regex. For two fixed
patterns rg delivered about 2.5 times gg's throughput. For PCRE
rg delivered about 4 times and GNU grep about 4.4 times gg's
throughput. These gaps warrant separate profiling. The timings
alone do not distinguish helper startup from scanning cost.

## Cost of near misses in fixed and PCRE searches on 87e34f8

Compare inputs with the same published executables. Generate 262144
rows using the 64-byte numbered format from 3ae4ecf. For the zero
case fill every payload with `zarget-4x` (far) or `target-4x` (near).
For dense output replace every fourth payload starting at row zero
with alternating `needle` and `target-42` in both files. Each pair
differs only in the first payload byte of each nonmatching row.

Use the full-line fixed and PCRE commands from 87e34f8, C locale,
`-j1 --no-mmap -I` for gg and rg. Require empty stderr. Check empty
stdout and exit 1 for zero matches, or all 65536 selected rows in
order (4194304 bytes) and exit 0 for dense. Check before timing
and after every timed capture against independently generated bytes.

Pin each run to the listed CPU. Warm each command once and shuffle
two copies of all six tool orders crossed with both input orders
using Python Random(6300 + CPU) per mode and density. Run each
tool's pair consecutively. Report 16 MiB divided by median seconds,
the median paired elapsed change (near / far − 1), and the number
of pairs with slower near searches out of 24.

| CPU-case-mode | Tool | Far MiB/s | Near MiB/s | Time change | Slower |
|---|---|---:|---:|---:|---:|
| 9-zero-F | gg | 863.8 | 702.2 | 22.28% | 22 |
| 9-zero-F | rg | 3634.1 | 3013.2 | 21.05% | 24 |
| 9-zero-F | GNU grep | 2831.7 | 1581.5 | 77.25% | 24 |
| 9-zero-P | gg | 302.2 | 235.8 | 26.89% | 24 |
| 9-zero-P | rg | 1344.2 | 1175.3 | 15.62% | 19 |
| 9-zero-P | GNU grep | 1596.4 | 1435.0 | 11.26% | 23 |
| 9-dense-F | gg | 691.4 | 604.4 | 14.45% | 24 |
| 9-dense-F | rg | 1172.5 | 1125.4 | 3.25% | 18 |
| 9-dense-F | GNU grep | 1012.9 | 802.1 | 27.14% | 24 |
| 9-dense-P | gg | 226.6 | 198.5 | 13.91% | 24 |
| 9-dense-P | rg | 787.9 | 744.1 | 5.72% | 23 |
| 9-dense-P | GNU grep | 795.4 | 753.0 | 4.45% | 22 |
| 10-zero-F | gg | 864.1 | 698.8 | 22.41% | 23 |
| 10-zero-F | rg | 3487.0 | 2967.5 | 19.07% | 24 |
| 10-zero-F | GNU grep | 2756.4 | 1573.3 | 76.66% | 24 |
| 10-zero-P | gg | 307.1 | 243.1 | 26.70% | 24 |
| 10-zero-P | rg | 1426.2 | 1239.0 | 15.90% | 23 |
| 10-zero-P | GNU grep | 1614.7 | 1476.7 | 9.37% | 23 |
| 10-dense-F | gg | 649.4 | 581.2 | 12.43% | 24 |
| 10-dense-F | rg | 1092.8 | 1013.6 | 6.72% | 22 |
| 10-dense-F | GNU grep | 939.9 | 752.9 | 23.57% | 24 |
| 10-dense-P | gg | 228.9 | 199.4 | 15.48% | 22 |
| 10-dense-P | rg | 775.0 | 733.8 | 5.89% | 21 |
| 10-dense-P | GNU grep | 771.4 | 753.7 | 3.97% | 21 |

Median paired increase in gg elapsed time, one # per percentage point.

```text
9-zero-F     ######################        22.28%
9-zero-P     ###########################   26.89%
9-dense-F    ##############                14.45%
9-dense-P    ##############                13.91%
10-zero-F    ######################        22.41%
10-zero-P    ###########################   26.70%
10-dense-F   ############                  12.43%
10-dense-P   ###############               15.48%
```

All 1152 timed launches passed. Near misses increased gg elapsed
time in 187 of 192 pairs. The largest relative effect was PCRE
with no output (26.70–26.89%). Even on far misses with no output,
rg sustained over 4× gg throughput in both modes on both CPUs.
Output volume and this prefix alone cannot explain the gap.
Profile the no-output scans separately from process startup.
These are input effects within a single revision.

## Startup and prefix sensitivity on 9e42b68

Keep the previous two-literal fixed and PCRE commands, binaries,
C locale and CPU pins. Use empty, 2 MiB and 12 MiB regular files.
Each nonempty timing input repeats one payload in the previous
64-byte numbered format. Compare `zarget-4x` (far) with `target-4x`
(near). Also compare `zxrget-4x` with `txrget-4x` to test the same
first-byte change when the second byte rules out the match.

Before timing each mode check 1024 alternating matching rows
starting with `needle` then `target-42` (65536 exact bytes, exit 0).
Warm every timing case and require empty stdout, empty stderr and
exit 1 on every miss, including the empty file. Time through output
capture. For each CPU and mode shuffle four copies of the six tool
orders, all 24 payload orders and 12 copies of both size orders
in sequence with Python Random(7310 + CPU). Within each tool's turn
run empty first, then both sizes in the same shuffled payload order.

Median elapsed ms over 24 rounds and end-to-end near throughput
at 12 MiB. Empty includes launch, setup and file handling, so use
it as a reference only.

| CPU-mode | Tool | Empty | 2 far | 2 near | 12 far | 12 near | Near MiB/s |
|---|---|---:|---:|---:|---:|---:|---:|
| 9-F | gg | 2.903 | 4.993 | 5.440 | 14.278 | 17.307 | 693.4 |
| 9-F | rg | 2.173 | 2.063 | 2.212 | 3.645 | 4.256 | 2819.7 |
| 9-F | grep | 0.997 | 1.462 | 2.051 | 4.407 | 7.561 | 1587.0 |
| 9-P | gg | 5.160 | 10.843 | 12.499 | 40.561 | 51.358 | 233.7 |
| 9-P | rg | 2.182 | 2.895 | 3.144 | 8.547 | 10.124 | 1185.3 |
| 9-P | grep | 1.227 | 2.096 | 2.202 | 7.662 | 8.316 | 1443.0 |
| 10-F | gg | 2.750 | 4.773 | 5.270 | 14.129 | 16.965 | 707.4 |
| 10-F | rg | 2.055 | 1.940 | 2.079 | 3.464 | 4.139 | 2899.1 |
| 10-F | grep | 0.939 | 1.384 | 1.948 | 4.294 | 7.524 | 1594.9 |
| 10-P | gg | 4.890 | 11.072 | 12.599 | 40.103 | 50.773 | 236.3 |
| 10-P | rg | 2.163 | 2.888 | 3.083 | 8.567 | 9.868 | 1216.1 |
| 10-P | grep | 1.063 | 2.009 | 2.118 | 7.395 | 8.178 | 1467.4 |

For each round compute incremental ms/MiB as (12 MiB time − 2 MiB
time) / 10. Take medians after computing each paired difference.
The last two columns show the cost of changing z to t with either
a or x in position two. These estimates include file I/O and
scanning and assume comparable launch costs within a round.

| CPU-mode | Tool | Far | Near | ta − za | tx − zx |
|---|---|---:|---:|---:|---:|
| 9-F | gg | 0.944 | 1.173 | 0.237 | 0.097 |
| 9-F | rg | 0.162 | 0.207 | 0.045 | -0.002 |
| 9-F | grep | 0.289 | 0.557 | 0.268 | 0.107 |
| 9-P | gg | 2.955 | 3.867 | 0.884 | 0.478 |
| 9-P | rg | 0.568 | 0.696 | 0.134 | -0.004 |
| 9-P | grep | 0.561 | 0.616 | 0.074 | -0.002 |
| 10-F | gg | 0.931 | 1.146 | 0.253 | 0.096 |
| 10-F | rg | 0.150 | 0.201 | 0.052 | -0.007 |
| 10-F | grep | 0.289 | 0.558 | 0.262 | 0.100 |
| 10-P | gg | 2.904 | 3.816 | 0.893 | 0.479 |
| 10-P | rg | 0.572 | 0.672 | 0.109 | -0.001 |
| 10-P | grep | 0.535 | 0.598 | 0.062 | 0.000 |

Extra gg time per MiB for the first-byte change, one # per 0.025 ms.

```text
9-F   ta  #########                             0.237
9-F   tx  ####                                  0.097
9-P   ta  ###################################   0.884
9-P   tx  ###################                   0.478
10-F  ta  ##########                            0.253
10-F  tx  ####                                  0.096
10-P  ta  ####################################  0.893
10-P  tx  ###################                   0.479
```

All 2592 timed launches passed. The near penalty grows with bytes
read. Even when byte two fails, changing just the first byte adds
0.096–0.097 ms/MiB for gg fixed and 0.478–0.479 ms/MiB for gg PCRE.
Matching further into the prefix increases both penalties. Constant
startup cost cannot explain this pattern.

In gg, `single_fixed_literal` requires one pattern. The two fixed
arguments go through `append_pattern_set` as escaped alternatives
and clear `FixedStrings`. The PCRE pattern goes through
`dispatch_pcre2_helper`. Profile candidate checks in these separate
paths before changing either. These measurements do not identify
a specific hot function or establish a change between revisions.

## Default regex and context prefix sensitivity on 2b8d947

Extend the previous 24-round protocol with two new commands.
Use `needle|target-[0-9][0-9]` with and without `-C1`, retaining
`-j1 --no-mmap -I` for gg and rg and using `-E` for GNU grep.
Keep the same payloads, sizes, tool and input ordering, CPU pins,
locale and output checks. In addition to the all-matching fixture,
check 11 near-miss rows with matches at zero-based rows 2 and 8.
Require those two rows alone for regex and rows 1–3 and 7–9 with
a `--` separator line for context, exit 0 and empty stderr.

Median elapsed ms and 12 MiB near throughput from the same runs.

| CPU-mode | Tool | Empty | 2 far | 2 near | 12 far | 12 near | Near MiB/s |
|---|---|---:|---:|---:|---:|---:|---:|
| 9-regex | gg | 2.889 | 3.314 | 3.405 | 5.274 | 5.681 | 2112.3 |
| 9-regex | rg | 2.146 | 2.156 | 3.065 | 3.627 | 8.962 | 1339.0 |
| 9-regex | grep | 0.955 | 2.083 | 2.539 | 7.677 | 10.560 | 1136.3 |
| 9-C1 | gg | 3.018 | 3.694 | 4.037 | 5.432 | 8.765 | 1369.1 |
| 9-C1 | rg | 2.395 | 2.246 | 3.161 | 3.815 | 9.101 | 1318.5 |
| 9-C1 | grep | 1.149 | 2.140 | 2.603 | 7.929 | 10.856 | 1105.4 |
| 10-regex | gg | 3.870 | 4.678 | 4.276 | 7.099 | 7.991 | 1501.7 |
| 10-regex | rg | 2.713 | 2.720 | 3.467 | 4.569 | 10.138 | 1183.6 |
| 10-regex | grep | 1.374 | 2.646 | 3.232 | 8.784 | 12.669 | 947.2 |
| 10-C1 | gg | 3.184 | 3.871 | 4.184 | 5.856 | 8.927 | 1344.3 |
| 10-C1 | rg | 2.606 | 2.305 | 3.270 | 4.053 | 9.541 | 1257.7 |
| 10-C1 | grep | 1.143 | 2.203 | 2.765 | 8.591 | 11.148 | 1076.4 |

Incremental ms/MiB and paired changes as defined above.

| CPU-mode | Tool | Far | Near | ta − za | tx − zx |
|---|---|---:|---:|---:|---:|
| 9-regex | gg | 0.188 | 0.209 | 0.034 | 0.103 |
| 9-regex | rg | 0.145 | 0.589 | 0.444 | 0.003 |
| 9-regex | grep | 0.565 | 0.799 | 0.235 | 0.032 |
| 9-C1 | gg | 0.170 | 0.447 | 0.279 | 0.125 |
| 9-C1 | rg | 0.150 | 0.588 | 0.432 | 0.003 |
| 9-C1 | grep | 0.577 | 0.811 | 0.219 | 0.023 |
| 10-regex | gg | 0.242 | 0.285 | 0.053 | 0.162 |
| 10-regex | rg | 0.188 | 0.676 | 0.472 | 0.002 |
| 10-regex | grep | 0.649 | 0.951 | 0.284 | 0.040 |
| 10-C1 | gg | 0.203 | 0.495 | 0.307 | 0.092 |
| 10-C1 | rg | 0.178 | 0.617 | 0.447 | -0.005 |
| 10-C1 | grep | 0.617 | 0.843 | 0.210 | 0.016 |

Extra gg time per MiB, one # per 0.01 ms.

```text
9-regex   ta  ###                              0.034
9-regex   tx  ##########                       0.103
9-C1      ta  ############################     0.279
9-C1      tx  #############                    0.125
10-regex  ta  #####                            0.053
10-regex  tx  ################                 0.162
10-C1     ta  ###############################  0.307
10-C1     tx  #########                        0.092
```

All 2592 timed searches returned empty stdout and stderr and exit 1.
The paired near penalty was positive in 37/48 gg regex rounds and
47/48 context rounds. With no selected lines to print, context
still added sensitivity to the repeated prefix on both CPUs.
On gg the second-byte mismatch cost more than the longer near
match in plain regex. The repeated `target-` prefix can activate
`use_tail_filter`, while `txrget-` cannot. Context bypasses this
guard. This is a reason to profile the context candidate scan.
These timings do not establish guard activation or a revision regression.

## Recursive full-line searches at two file counts on 86ebcdf

Hold the directory count and input bytes constant. Use four directories
d0 through d3 with 32768 rows each in the 64-byte format from 3ae4ecf.
Number rows from zero across directories and use `target-4x` throughout,
except in d1 through d3. In each of their 2048-row blocks replace rows
zero and one with `000000 needle` and `000001 target-42`, padded as usual.
Split each directory into one 2 MiB file or 16 consecutive 128 KiB
files, named p00.log onward. Verify both concatenations in path order
against the generated 8 MiB input with SHA-256
`644e07424c7c8a2b081d801393b941c633a47455e958e963c2e3ca1e5c20bf4e`.

Use the three full-line patterns and engine flags from 87e34f8 in
the C locale. Search each tree with `-j1 --no-mmap -I --no-filename`
for gg and rg and `-r -h` for GNU grep. Each matching block emits
the same pair, so native traversal order preserves exact output
without sorting. Require all 48 pairs (6144 bytes), exit 0 and
empty stderr. Also check d0 separately for empty output and exit 1.

Warm each tool and layout once per CPU and mode. Shuffle two copies
of the six tool permutations crossed with both layout orders using
Python Random(8400 + CPU). Run each tool's layouts consecutively.
Time through output capture and validate each result afterward.
Compute rates from unrounded median seconds. Report median paired
elapsed change from 4 to 64 files and slower rounds out of 24.

| CPU-mode | Tool | 4 files (ms) | 64 files (ms) | 4 files (MiB/s) | 64 files (MiB/s) | Time change | Slower |
|---|---|---:|---:|---:|---:|---:|---:|
| 9-regex | gg | 5.599 | 5.907 | 1428.9 | 1354.2 | 5.89% | 17 |
| 9-regex | rg | 7.307 | 7.558 | 1094.8 | 1058.5 | 3.63% | 16 |
| 9-regex | GNU grep | 7.952 | 8.328 | 1006.1 | 960.6 | 4.55% | 18 |
| 9-F | gg | 13.517 | 13.825 | 591.9 | 578.7 | 5.15% | 16 |
| 9-F | rg | 3.794 | 4.152 | 2108.5 | 1926.8 | 11.37% | 18 |
| 9-F | GNU grep | 5.760 | 6.262 | 1388.9 | 1277.6 | 6.30% | 22 |
| 9-P | gg | 39.076 | 40.656 | 204.7 | 196.8 | -0.75% | 11 |
| 9-P | rg | 8.345 | 8.663 | 958.7 | 923.5 | 3.98% | 15 |
| 9-P | GNU grep | 6.519 | 7.070 | 1227.2 | 1131.5 | 8.34% | 18 |
| 10-regex | gg | 5.981 | 6.249 | 1337.5 | 1280.2 | 3.54% | 16 |
| 10-regex | rg | 7.526 | 7.908 | 1062.9 | 1011.6 | 4.92% | 21 |
| 10-regex | GNU grep | 8.455 | 8.899 | 946.2 | 899.0 | 4.45% | 17 |
| 10-F | gg | 14.272 | 14.026 | 560.5 | 570.4 | 0.40% | 13 |
| 10-F | rg | 4.118 | 4.393 | 1942.8 | 1821.0 | 9.62% | 18 |
| 10-F | GNU grep | 5.827 | 6.338 | 1372.9 | 1262.2 | 11.64% | 23 |
| 10-P | gg | 39.797 | 39.678 | 201.0 | 201.6 | 0.79% | 13 |
| 10-P | rg | 8.690 | 8.930 | 920.6 | 895.9 | 6.35% | 17 |
| 10-P | GNU grep | 6.963 | 7.143 | 1149.0 | 1119.9 | 4.80% | 18 |

Throughput for 64 files in MiB/s, one # per 50 MiB/s.

```text
9-regex   gg        ###########################              1354.2
9-regex   rg        #####################                    1058.5
9-regex   GNU grep  ###################                       960.6
9-F       gg        ############                              578.7
9-F       rg        #######################################  1926.8
9-F       GNU grep  ##########################               1277.6
9-P       gg        ####                                      196.8
9-P       rg        ##################                        923.5
9-P       GNU grep  #######################                  1131.5
10-regex  gg        ##########################               1280.2
10-regex  rg        ####################                     1011.6
10-regex  GNU grep  ##################                        899.0
10-F      gg        ###########                               570.4
10-F      rg        ####################################     1821.0
10-F      GNU grep  #########################                1262.2
10-P      gg        ####                                      201.6
10-P      rg        ##################                        895.9
10-P      GNU grep  ######################                   1119.9
```

All 864 timed launches passed. For gg, regex elapsed time rose
3.54–5.89% and fixed rose 0.40–5.15% by paired medians. PCRE
moved in opposite directions (−0.75% and +0.79%) and was slower
in 24 of 48 pairs overall. Separate time medians can differ in
direction from paired changes.

On both layouts gg led for regex, while rg exceeded 3× gg's fixed
throughput and 4× its PCRE throughput. The two gaps already exist
at four files. Profile the matching paths before changing directory
handling. This measures whole commands including per-file setup,
reads and matching. It does not isolate directory enumeration.

## Recursive match-only and context output on 97730e2

Reuse the four-directory, 8 MiB layouts and 24 paired rounds per
CPU and mode from the preceding full-line comparison. To preserve
context across file splits, number the 64-byte rows from 0 to 2047
within every block. Move the same two replacement rows to positions
1024 and 1025 in each block of d1 through d3. Keep d0 match-free.
Both trees concatenated in path order matched the generated bytes
with SHA-256
`2679b48d5ad53e0537bba432060bdd0740bde5981df23b18bea1d4a50077756c`.

Use the preceding tool flags and patterns in the C locale. Add
`-o` to default regex (o), two fixed literals (Fo) and PCRE (Po).
For C1 use default regex with `-C1` alone as the output option.
Expect 48 pairs of LF-terminated matches (816 bytes) or 48 groups
of rows 1023 through 1026 with 47 separator lines (12429 bytes).
Require exit 0, empty stderr and exact stdout after each timed
capture. Before timing also check empty output and exit 1 on d0.
The change column is median paired elapsed change from 4 to 64
files. Slower counts pairs out of 24. Compute throughput from
unrounded median seconds.

| CPU-mode | Tool | 4 files (ms) | 64 files (ms) | 4 files (MiB/s) | 64 files (MiB/s) | Time change | Slower |
|---|---|---:|---:|---:|---:|---:|---:|
| 9-o | gg | 17.856 | 17.707 | 448.0 | 451.8 | 1.61% | 15 |
| 9-o | rg | 9.173 | 9.522 | 872.1 | 840.1 | 3.36% | 19 |
| 9-o | GNU grep | 10.106 | 10.323 | 791.6 | 774.9 | 4.67% | 19 |
| 9-Fo | gg | 14.787 | 14.840 | 541.0 | 539.1 | 0.92% | 16 |
| 9-Fo | rg | 3.891 | 4.430 | 2056.2 | 1805.8 | 11.31% | 19 |
| 9-Fo | GNU grep | 5.911 | 6.176 | 1353.4 | 1295.3 | 6.44% | 20 |
| 9-Po | gg | 38.077 | 38.573 | 210.1 | 207.4 | 0.73% | 15 |
| 9-Po | rg | 8.225 | 8.619 | 972.7 | 928.1 | 7.24% | 21 |
| 9-Po | GNU grep | 6.440 | 6.899 | 1242.3 | 1159.5 | 5.30% | 20 |
| 9-C1 | gg | 7.276 | 7.447 | 1099.5 | 1074.2 | 2.79% | 16 |
| 9-C1 | rg | 7.254 | 7.681 | 1102.9 | 1041.5 | 7.18% | 21 |
| 9-C1 | GNU grep | 7.877 | 8.281 | 1015.6 | 966.1 | 6.58% | 21 |
| 10-o | gg | 13.435 | 13.611 | 595.4 | 587.8 | 1.39% | 15 |
| 10-o | rg | 6.767 | 7.060 | 1182.2 | 1133.1 | 5.75% | 19 |
| 10-o | GNU grep | 7.391 | 7.756 | 1082.5 | 1031.4 | 4.86% | 21 |
| 10-Fo | gg | 13.293 | 13.470 | 601.8 | 593.9 | 1.61% | 20 |
| 10-Fo | rg | 3.450 | 3.889 | 2318.8 | 2057.3 | 9.38% | 21 |
| 10-Fo | GNU grep | 5.281 | 5.745 | 1514.9 | 1392.5 | 9.01% | 23 |
| 10-Po | gg | 35.814 | 36.123 | 223.4 | 221.5 | 1.05% | 15 |
| 10-Po | rg | 7.463 | 8.025 | 1072.0 | 996.9 | 6.90% | 19 |
| 10-Po | GNU grep | 5.952 | 6.356 | 1344.2 | 1258.6 | 7.37% | 23 |
| 10-C1 | gg | 6.737 | 6.927 | 1187.5 | 1154.9 | 3.55% | 16 |
| 10-C1 | rg | 6.866 | 7.173 | 1165.2 | 1115.3 | 4.13% | 21 |
| 10-C1 | GNU grep | 7.545 | 7.837 | 1060.4 | 1020.9 | 4.96% | 24 |

Throughput for 64 files in MiB/s, one # per 50 MiB/s.

```text
9-o     gg        #########                                   451.8
9-o     rg        #################                           840.1
9-o     GNU grep  ###############                             774.9
9-Fo    gg        ###########                                 539.1
9-Fo    rg        ####################################       1805.8
9-Fo    GNU grep  ##########################                 1295.3
9-Po    gg        ####                                        207.4
9-Po    rg        ###################                         928.1
9-Po    GNU grep  #######################                    1159.5
9-C1    gg        #####################                      1074.2
9-C1    rg        #####################                      1041.5
9-C1    GNU grep  ###################                         966.1
10-o    gg        ############                                587.8
10-o    rg        #######################                    1133.1
10-o    GNU grep  #####################                      1031.4
10-Fo   gg        ############                                593.9
10-Fo   rg        #########################################  2057.3
10-Fo   GNU grep  ############################               1392.5
10-Po   gg        ####                                        221.5
10-Po   rg        ####################                        996.9
10-Po   GNU grep  #########################                  1258.6
10-C1   gg        #######################                    1154.9
10-C1   rg        ######################                     1115.3
10-C1   GNU grep  ####################                       1020.9
```

All 1152 timed launches passed. With 64 files gg led both references
for context on both CPUs. For match-only output rg delivered
1.86–1.93× gg throughput in default regex, 3.35–3.46× in fixed
and 4.48–4.50× in PCRE. The paired gg time increases for match-only
output were at most 1.61%. Profile match extraction and the engine
paths before attributing these gaps to file count. The changed
block contents preclude a direct timing comparison with full lines.

## Recursive line-boundary sensitivity on 1fc52d1

Use the preceding 8 MiB match-only and context workload with two
1 MiB files in each of four directories. Keep the same patterns,
candidate positions, output, flags and 24-round paired schedule
(Random seed 8400 + CPU), varying line boundaries instead of file
count. The short input has the previous SHA-256 and 131072 lines.
Within each 2048-row block preserve rows 1016 through 1031 and
replace LF with space on all other rows except every eighth row
(zero-based index 7 modulo 8). This yields 17280 lines, mostly
512 bytes, with SHA-256
`28e51cefdcc210a7b7c16cbe59a3230bbce014152149873ffdba1d456f1fa34d`.

Require 816 exact bytes for match-only modes and 12429 for context,
exit 0 and empty stderr after each timed capture. Check d0 alone
for empty output and exit 1 before timing. Rates use 8 MiB divided
by median seconds. Time change is the median paired change from
short to long, with slower rounds out of 24.

| CPU-mode | Tool | Short ms | Long ms | Short MiB/s | Long MiB/s | Time change | Slower |
|---|---|---:|---:|---:|---:|---:|---:|
| 9-o | gg | 17.766 | 10.244 | 450.3 | 780.9 | -41.97% | 0 |
| 9-o | rg | 8.894 | 8.855 | 899.5 | 903.5 | 0.99% | 14 |
| 9-o | GNU grep | 9.620 | 8.579 | 831.6 | 932.6 | -12.34% | 1 |
| 9-Fo | gg | 14.775 | 9.047 | 541.5 | 884.3 | -40.54% | 0 |
| 9-Fo | rg | 4.183 | 4.133 | 1912.5 | 1935.8 | -0.29% | 11 |
| 9-Fo | GNU grep | 5.844 | 5.968 | 1368.8 | 1340.6 | 0.10% | 12 |
| 9-Po | gg | 38.598 | 29.236 | 207.3 | 273.6 | -23.99% | 0 |
| 9-Po | rg | 8.144 | 5.190 | 982.3 | 1541.3 | -37.86% | 0 |
| 9-Po | GNU grep | 6.465 | 3.866 | 1237.3 | 2069.4 | -40.38% | 0 |
| 9-C1 | gg | 7.767 | 7.711 | 1030.0 | 1037.4 | -2.28% | 9 |
| 9-C1 | rg | 7.484 | 7.663 | 1068.9 | 1044.0 | -0.97% | 11 |
| 9-C1 | GNU grep | 8.017 | 7.148 | 997.9 | 1119.2 | -11.83% | 0 |
| 10-o | gg | 14.239 | 8.472 | 561.8 | 944.3 | -40.84% | 0 |
| 10-o | rg | 7.183 | 7.179 | 1113.7 | 1114.4 | 1.43% | 15 |
| 10-o | GNU grep | 7.873 | 6.944 | 1016.2 | 1152.0 | -11.74% | 0 |
| 10-Fo | gg | 13.899 | 8.128 | 575.6 | 984.3 | -41.36% | 0 |
| 10-Fo | rg | 3.712 | 3.801 | 2155.3 | 2104.9 | 1.13% | 13 |
| 10-Fo | GNU grep | 5.565 | 5.619 | 1437.4 | 1423.7 | 0.64% | 14 |
| 10-Po | gg | 36.844 | 27.478 | 217.1 | 291.1 | -24.96% | 1 |
| 10-Po | rg | 7.792 | 5.105 | 1026.7 | 1567.0 | -37.69% | 0 |
| 10-Po | GNU grep | 6.356 | 3.683 | 1258.7 | 2172.4 | -42.40% | 0 |
| 10-C1 | gg | 7.616 | 7.502 | 1050.4 | 1066.3 | 1.03% | 14 |
| 10-C1 | rg | 7.382 | 7.270 | 1083.6 | 1100.4 | -0.02% | 12 |
| 10-C1 | GNU grep | 7.851 | 6.788 | 1019.0 | 1178.6 | -12.90% | 0 |

gg throughput in MiB/s, one # per 50 MiB/s.

```text
9-o     short #########                450.3
9-o     long  ################         780.9
9-Fo    short ###########              541.5
9-Fo    long  ##################       884.3
9-Po    short ####                     207.3
9-Po    long  #####                    273.6
9-C1    short #####################   1030.0
9-C1    long  #####################   1037.4
10-o    short ###########              561.8
10-o    long  ###################      944.3
10-Fo   short ############             575.6
10-Fo   long  ####################     984.3
10-Po   short ####                     217.1
10-Po   long  ######                   291.1
10-C1   short #####################   1050.4
10-C1   long  #####################   1066.3
```

All 1152 timed launches passed. Fewer line boundaries reduced gg
paired time by 40.84–41.97% for regex match-only, 40.54–41.36%
for fixed match-only and 23.99–24.96% for PCRE match-only.
Context moved in opposite directions across CPUs. PCRE still
trailed rg by more than 5× on long lines. Reducing the number
of line boundaries alone does not close that gap.

Separately sample the published PCRE2 helper directly on CPU 9 with
`gprofng collect app -p 1` and `display text -functions`. Pass the
same recursive Po arguments with each tree repeated 768 times per
launch. Verify exit 0, empty stderr and 626688 exact output bytes
after separating the profiler banner. Exclude these instrumented
runs from the timing table.

| Layout | Reported sample total | Inclusive pcre2_match_8 | Exclusive process_line |
|---|---:|---:|---:|
| Short | 0.259 s | 69.88% | 8.88% |
| Long | 0.171 s | 91.23% | 0.00% |

The sample totals are small relative to wall time. Treat the shares
as directional. Both profiles point to the native matcher and its
callees. Next test whether a cheap rejection check can safely avoid
calls on near misses. No scanner change was tested here.

## Full lines and context on the 86000a3 boundary fixtures

Reuse both verified 8 MiB inputs, binary versions, three engines,
recursive flags and paired 24-round schedule above. Drop `-o` for
default regex (R), two fixed literals (F) and PCRE (P). For FC
and PC add `-C1` to F and P. Require 48 pairs of full rows (6144
bytes) or the same 48 context groups (12429 bytes), exit 0 and
empty stderr. Check d0 separately for empty output and exit 1.
Check exact bytes after every timed capture. Rates use unrounded
median seconds. Change is median paired elapsed time from short
to long lines. Slower counts rounds out of 24.

| CPU-mode | Tool | Short ms | Long ms | Short MiB/s | Long MiB/s | Change | Slower |
|---|---|---:|---:|---:|---:|---:|---:|
| 9-R | gg | 5.424 | 5.526 | 1474.8 | 1447.6 | -0.01% | 12 |
| 9-R | rg | 7.165 | 7.223 | 1116.5 | 1107.6 | 1.23% | 16 |
| 9-R | GNU grep | 7.894 | 6.939 | 1013.4 | 1152.8 | -12.56% | 0 |
| 9-F | gg | 13.178 | 8.209 | 607.1 | 974.5 | -38.09% | 0 |
| 9-F | rg | 3.976 | 3.864 | 2011.9 | 2070.6 | -1.56% | 11 |
| 9-F | GNU grep | 5.781 | 5.718 | 1383.9 | 1399.0 | 0.22% | 12 |
| 9-P | gg | 39.907 | 29.126 | 200.5 | 274.7 | -24.58% | 2 |
| 9-P | rg | 8.260 | 5.169 | 968.6 | 1547.8 | -39.18% | 0 |
| 9-P | GNU grep | 6.730 | 3.898 | 1188.8 | 2052.5 | -41.38% | 0 |
| 9-FC | gg | 14.806 | 8.548 | 540.3 | 935.9 | -42.97% | 0 |
| 9-FC | rg | 3.966 | 4.081 | 2016.9 | 1960.1 | 1.22% | 12 |
| 9-FC | GNU grep | 5.690 | 5.781 | 1406.0 | 1383.8 | 0.55% | 13 |
| 9-PC | gg | 38.749 | 28.312 | 206.5 | 282.6 | -26.33% | 0 |
| 9-PC | rg | 8.088 | 5.118 | 989.1 | 1563.1 | -38.16% | 0 |
| 9-PC | GNU grep | 6.635 | 3.952 | 1205.7 | 2024.5 | -40.93% | 0 |
| 10-R | gg | 6.637 | 7.001 | 1205.3 | 1142.7 | 3.72% | 16 |
| 10-R | rg | 8.522 | 8.034 | 938.7 | 995.7 | -1.73% | 11 |
| 10-R | GNU grep | 9.325 | 7.630 | 857.9 | 1048.5 | -15.23% | 2 |
| 10-F | gg | 15.017 | 9.427 | 532.7 | 848.6 | -36.64% | 0 |
| 10-F | rg | 4.909 | 4.559 | 1629.5 | 1754.8 | -7.04% | 10 |
| 10-F | GNU grep | 6.669 | 6.504 | 1199.5 | 1230.0 | -0.87% | 11 |
| 10-P | gg | 39.947 | 29.909 | 200.3 | 267.5 | -26.32% | 0 |
| 10-P | rg | 8.522 | 5.213 | 938.7 | 1534.6 | -40.01% | 0 |
| 10-P | GNU grep | 6.455 | 3.848 | 1239.4 | 2079.2 | -43.00% | 0 |
| 10-FC | gg | 16.191 | 9.347 | 494.1 | 855.9 | -42.26% | 0 |
| 10-FC | rg | 4.248 | 4.262 | 1883.4 | 1876.9 | -3.73% | 11 |
| 10-FC | GNU grep | 6.052 | 6.208 | 1321.8 | 1288.7 | 0.02% | 12 |
| 10-PC | gg | 38.626 | 29.303 | 207.1 | 273.0 | -24.84% | 2 |
| 10-PC | rg | 8.314 | 5.293 | 962.2 | 1511.4 | -36.76% | 0 |
| 10-PC | GNU grep | 6.554 | 3.862 | 1220.6 | 2071.3 | -41.69% | 0 |

gg throughput in MiB/s, one # per 50 MiB/s.

```text
9-R     short #############################   1474.8
9-R     long  #############################   1447.6
9-F     short ############                     607.1
9-F     long  ###################              974.5
9-P     short ####                             200.5
9-P     long  #####                            274.7
9-FC    short ###########                      540.3
9-FC    long  ###################              935.9
9-PC    short ####                             206.5
9-PC    long  ######                           282.6
10-R    short ########################        1205.3
10-R    long  #######################         1142.7
10-F    short ###########                      532.7
10-F    long  #################                848.6
10-P    short ####                             200.3
10-P    long  #####                            267.5
10-FC   short ##########                       494.1
10-FC   long  #################                855.9
10-PC   short ####                             207.1
10-PC   long  #####                            273.0
```

All 1440 timed launches passed. On long lines gg led both references
for default regex, though paired time rose 3.72% on CPU 10 and
was flat on CPU 9. Two-literal time fell 36.64–38.09% and fixed
context fell 42.26–42.97%. PCRE time fell 24.58–26.32% without
context and 24.84–26.33% with it. In both PCRE modes rg still
exceeded 5× gg throughput on long lines. This gap persists when
printing entire lines, so match extraction alone cannot explain it.

## Native PCRE2 ending filter on 1fb0b01 (rejected)

The 86000a3 profiles and full-line timings above motivated a private
helper trial. Keep the published launcher byte-identical. In the
versioned helper only, reuse the shared-byte ending sets for simple
case-sensitive literal alternatives ending in a literal or a prefix
plus two ASCII digits. At offset zero skip the native call when
`find_pair` finds no possible ending. Leave positive candidates
to PCRE2. This tests a necessary ending condition distinct from the
earlier branch-prefix filter.

Compare the two launchers on the same recursive short and long
trees for P, Po and PC (full lines, match-only and one-line context).
Use separate `-P -C1` flags. Add four single-file 4 MiB controls,
each with 65536 copies of one payload padded to 63 bytes plus LF.
Dense uses `target-42`, literal uses `needle`, collision uses
`e---0` and fallback uses `ordinary` with `needle|other[0-9]+`.
Use the same C locale, flags and pinned CPUs as above.

Check both builds against rg on 48 focused CLI cases each. For
each timing case check rg against GNU grep, warm each build once
and require exact stdout, empty stderr and matching status on every
launch (1 for collision and fallback, 0 otherwise). Shuffle 12 copies
of both build orders with Python Random(9250 + CPU). Report median
ms through output capture, candidate wins out of 24 and median
paired elapsed change. All 960 timed launches passed parity.

| CPU-case | Published ms | Trial ms | Wins | Change |
|---|---:|---:|---:|---:|
| 9-short-P | 37.991 | 14.516 | 24 | -62.34% |
| 9-long-P | 28.058 | 8.900 | 24 | -67.90% |
| 9-short-Po | 36.811 | 13.963 | 24 | -62.24% |
| 9-long-Po | 26.863 | 8.280 | 24 | -69.33% |
| 9-short-PC | 38.107 | 14.867 | 24 | -61.82% |
| 9-long-PC | 29.517 | 9.608 | 24 | -67.37% |
| 9-dense | 36.159 | 36.565 | 9 | 0.35% |
| 9-literal | 33.642 | 34.012 | 7 | 0.78% |
| 9-collision | 15.708 | 15.693 | 9 | 0.89% |
| 9-fallback | 19.543 | 18.932 | 16 | -2.05% |
| 10-short-P | 36.540 | 13.700 | 24 | -62.33% |
| 10-long-P | 27.179 | 8.712 | 24 | -67.91% |
| 10-short-Po | 36.762 | 13.926 | 24 | -62.15% |
| 10-long-Po | 28.485 | 9.353 | 24 | -67.02% |
| 10-short-PC | 38.652 | 15.467 | 24 | -60.21% |
| 10-long-PC | 29.040 | 9.715 | 24 | -66.53% |
| 10-dense | 36.267 | 37.675 | 12 | 2.92% |
| 10-literal | 36.248 | 37.726 | 9 | 4.10% |
| 10-collision | 15.637 | 16.012 | 3 | 3.87% |
| 10-fallback | 20.286 | 19.879 | 19 | -2.97% |

Median paired elapsed change on controls, one # per 0.25 percentage
points. Positive means slower.

```text
9-dense         0.35%  #
9-literal       0.78%  ###
9-collision     0.89%  ####
9-fallback     -2.05%  ########
10-dense        2.92%  ############
10-literal      4.10%  ################
10-collision    3.87%  ###############
10-fallback    -2.97%  ############
```

Despite 60.21–69.33% lower paired time on the recursive near misses,
both dense cases and the collision control slowed on both CPUs.
On CPU 10 literal time rose 4.10% and collision time rose 3.87%.
Reject the per-line filter. A future trial should avoid extra work
on dense inputs and repeated false candidates.

On the build tested in e39d091, `-PC1` exited 2 while
rg and GNU grep exited 0 for `needle|target-[0-9][0-9]` on three LF-terminated
lines containing first, needle and third. All three agreed with
`-P -C1`. The combined spelling is excluded from the timing claims.
The subsequent parser fix is covered by `make test-pcre2-helper`,
which checks both spellings against rg and GNU grep.

## Dense match position on 771b62c

The preceding sparse boundary tests left a large PCRE gap. Keep
their four directories, two 1 MiB files per directory, C locale,
single-worker recursive flags and balanced 24-round schedule.
Use 2048 lines per file, each 512 bytes with one match. For global
line number i starting at zero, concatenate eight 64-byte slots,
each starting with i as six decimal digits and a space, followed
by its payload and space padding. Replace the final space with LF.
Seven payloads are `target-4x`. Place the remaining payload
(`needle` on even lines and `target-42` on odd lines) in slot
zero or seven. Thus the match moves from byte 7 to 455 without
changing the line length, payload multiset or expected output.

The input hashes use SHA-256 in directory and file order.

* Early `b3d74d8f246657e2d74c5262261c05c6e730a372bbe3b9ecf4db77bf0529d8a6`
* Late `4a582e682e732bcf740b4f386f33e77a85cc468e08a34a5e69b92ab9e6ea0d57`

Use `needle|target-[0-9][0-9]` with default regex (R, GNU grep
`-E`) or PCRE (P, `-P`), and `-F -e needle -e target-42` for F.
Append c for `-c` with `--include-zero` on gg and rg, or o for `-o`.
Use `-j1 --no-mmap -I --no-filename` for gg and rg and `-r -h`
for GNU grep. Check eight LF-terminated counts of 2048 (40 bytes)
or 8192 pairs of LF-terminated matches (139264 bytes), exit 0
and empty stderr after every timed launch. Before timing, check
one all-miss row for exit 1 and either a zero count or empty output.

Warm each tool and layout once. Per CPU and mode shuffle two copies
of all six tool orders crossed with both input orders using Python
Random(8400 + CPU). Time each tool's pair consecutively through
output capture. Report 8 MiB divided by unrounded median seconds,
median paired elapsed change from early to late, and slower rounds.

| CPU-mode | Tool | Early MiB/s | Late MiB/s | Change | Slower / 24 |
|---|---|---:|---:|---:|---:|
| 9-Rc | gg | 1611.8 | 1081.8 | 55.18% | 24 |
| 9-Rc | rg | 2106.7 | 1023.7 | 104.94% | 24 |
| 9-Rc | GNU grep | 3139.6 | 1224.0 | 159.13% | 24 |
| 9-Fc | gg | 1339.2 | 982.7 | 36.35% | 24 |
| 9-Fc | rg | 2376.3 | 1857.1 | 29.71% | 24 |
| 9-Fc | GNU grep | 3567.8 | 1393.1 | 161.84% | 24 |
| 9-Pc | gg | 607.2 | 308.9 | 97.28% | 24 |
| 9-Pc | rg | 2513.5 | 1815.2 | 33.13% | 24 |
| 9-Pc | GNU grep | 3357.6 | 2429.6 | 42.37% | 24 |
| 9-Ro | gg | 806.7 | 665.9 | 20.96% | 24 |
| 9-Ro | rg | 773.5 | 558.3 | 38.60% | 24 |
| 9-Ro | GNU grep | 579.3 | 447.5 | 29.29% | 24 |
| 9-Fo | gg | 765.1 | 652.2 | 19.33% | 24 |
| 9-Fo | rg | 1273.6 | 1153.2 | 11.55% | 23 |
| 9-Fo | GNU grep | 1123.5 | 761.4 | 50.46% | 24 |
| 9-Po | gg | 208.7 | 167.7 | 23.84% | 24 |
| 9-Po | rg | 1254.5 | 1035.2 | 19.28% | 24 |
| 9-Po | GNU grep | 1540.0 | 1219.3 | 25.32% | 24 |
| 10-Rc | gg | 1589.6 | 1076.2 | 53.79% | 24 |
| 10-Rc | rg | 2050.0 | 1021.7 | 101.26% | 24 |
| 10-Rc | GNU grep | 3039.4 | 1220.6 | 151.16% | 24 |
| 10-Fc | gg | 1313.7 | 959.8 | 37.83% | 24 |
| 10-Fc | rg | 2224.6 | 1771.1 | 26.75% | 22 |
| 10-Fc | GNU grep | 3331.7 | 1359.9 | 151.89% | 24 |
| 10-Pc | gg | 579.8 | 301.3 | 90.17% | 24 |
| 10-Pc | rg | 2247.0 | 1698.5 | 32.44% | 24 |
| 10-Pc | GNU grep | 3115.0 | 2287.1 | 38.55% | 24 |
| 10-Ro | gg | 822.9 | 666.7 | 21.70% | 23 |
| 10-Ro | rg | 786.1 | 568.0 | 39.50% | 24 |
| 10-Ro | GNU grep | 583.4 | 453.8 | 28.91% | 24 |
| 10-Fo | gg | 807.6 | 675.0 | 20.48% | 24 |
| 10-Fo | rg | 1359.1 | 1195.9 | 15.72% | 24 |
| 10-Fo | GNU grep | 1176.5 | 779.5 | 50.67% | 24 |
| 10-Po | gg | 207.5 | 169.5 | 23.61% | 23 |
| 10-Po | rg | 1216.6 | 1035.3 | 19.82% | 23 |
| 10-Po | GNU grep | 1513.8 | 1230.5 | 26.06% | 24 |

Paired gg time increase, one # per three percentage points.

```text
9-Rc    ##################                 55.18%
9-Fc    ############                       36.35%
9-Pc    ################################   97.28%
9-Ro    #######                            20.96%
9-Fo    ######                             19.33%
9-Po    ########                           23.84%
10-Rc   ##################                 53.79%
10-Fc   #############                      37.83%
10-Pc   ##############################     90.17%
10-Ro   #######                            21.70%
10-Fo   #######                            20.48%
10-Po   ########                           23.61%
```

All 1728 timed searches passed. PCRE counts showed the largest
relative increase for gg (90.17–97.28% versus 32.44–33.13% for rg).
With late matches rg achieved 5.6–5.9× gg throughput for PCRE
counts and over 6× for PCRE match-only output. In default regex
match-only mode gg led both references on both layouts.

For match-only output, `process_line` selects via `matches_line`,
then `print_only_matching` repeats the initial search at offset zero.
Test reusing the first span separately. This does not account for
the count gap. These measurements compare inputs within one build
and do not measure a scanner change.

## Sparse recursive match position and context on c327662

Extend the preceding dense count and match-only measurements with
whole lines and actual context neighbors. Keep the 512-byte line
and slot format. Repeat a 256-line block 64 times. Restart numbering
at zero in each block. Use eight `target-4x` slots on nonmatching
lines. On lines 8, 24, …, 248 replace one slot with alternating
`needle` and `target-42`, starting with `needle`. Move that slot
from first (E, byte 7) to last (L, byte 455). Split the same 8 MiB
into eight 1 MiB files or 64 files of 128 KiB, evenly distributed
across four directories. Each file contains complete blocks.

* Early SHA-256 `3669d117be25fee7258411e0b588d3032ab4c290b14ad86d30d90d676bee4625`
* Late SHA-256 `14d4f4153bc8c4c00d2d6e93be367c8be918b168856706d9f0000ae836caaf48`

Use the preceding recursive R, F and P commands without count or
match-only flags. C adds `-C1`. Check each captured result against
the corresponding input's 1024 matching lines (524288 bytes) or
1024 three-line groups joined by 1023 separator lines (1575933
bytes). The identical blocks remove dependence on file order.
Require exit 0 and empty stderr. Check one all-miss line for exit 1
and empty streams. Warm every case once per CPU before timing.

Per CPU and mode, use Python Random(8400 + CPU) to shuffle four
copies of all six tool orders, then all 24 permutations of 8E, 8L,
64E and 64L. Each tool runs all four layouts consecutively per
round. Rates are 8 MiB divided by unrounded median seconds.
The last four columns are median paired elapsed changes. Move
from E to L at fixed file count, then from eight to 64 files at
fixed match position. Positive means slower.

| CPU-mode | Tool | 8E MiB/s | 8L | 64E | 64L | Late (8) | Late (64) | More files (E) | More files (L) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 9-R | gg | 1448.3 | 1370.7 | 1317.9 | 1301.2 | 3.97% | 2.53% | 8.75% | 6.37% |
| 9-R | rg | 1023.2 | 972.6 | 947.5 | 921.3 | 2.80% | 3.65% | 7.32% | 6.34% |
| 9-R | GNU grep | 995.2 | 965.1 | 937.1 | 901.7 | 3.35% | 2.60% | 8.15% | 6.90% |
| 9-F | gg | 987.3 | 992.3 | 970.9 | 958.9 | 1.02% | 0.24% | 3.11% | 3.91% |
| 9-F | rg | 1745.0 | 1788.9 | 1588.8 | 1561.5 | 0.53% | 1.39% | 12.02% | 13.15% |
| 9-F | GNU grep | 1215.3 | 1192.3 | 1147.7 | 1115.2 | 2.43% | 4.20% | 6.09% | 7.17% |
| 9-P | gg | 298.0 | 285.0 | 293.3 | 280.1 | 5.48% | 5.20% | 0.15% | 1.62% |
| 9-P | rg | 1530.8 | 1524.7 | 1382.1 | 1391.1 | 1.20% | 1.04% | 9.74% | 8.90% |
| 9-P | GNU grep | 1774.5 | 1765.8 | 1629.5 | 1607.4 | 1.64% | 0.87% | 9.91% | 9.21% |
| 9-RC | gg | 962.1 | 902.1 | 907.2 | 857.3 | 2.93% | 3.76% | 6.22% | 7.15% |
| 9-RC | rg | 827.3 | 811.1 | 782.9 | 761.6 | 1.72% | 3.21% | 8.04% | 6.07% |
| 9-RC | GNU grep | 785.8 | 771.9 | 754.0 | 740.6 | 2.22% | 2.03% | 4.04% | 4.43% |
| 9-FC | gg | 833.3 | 824.5 | 791.7 | 804.8 | 2.99% | -2.37% | 6.36% | 3.13% |
| 9-FC | rg | 1193.7 | 1152.7 | 1066.9 | 1056.2 | 2.95% | -0.42% | 10.23% | 10.11% |
| 9-FC | GNU grep | 888.5 | 843.4 | 828.7 | 799.7 | 3.91% | 4.66% | 5.90% | 5.27% |
| 9-PC | gg | 271.9 | 261.0 | 274.6 | 255.8 | 6.77% | 7.02% | 0.91% | 0.68% |
| 9-PC | rg | 1026.0 | 1050.1 | 965.6 | 959.7 | -0.81% | 0.18% | 7.54% | 10.02% |
| 9-PC | GNU grep | 1139.4 | 1147.5 | 1044.8 | 1036.5 | -0.77% | 1.37% | 8.32% | 9.40% |
| 10-R | gg | 1402.2 | 1416.7 | 1349.7 | 1311.3 | 1.57% | 3.58% | 3.64% | 8.60% |
| 10-R | rg | 1063.5 | 1019.3 | 990.6 | 940.9 | 1.19% | 3.85% | 6.69% | 6.73% |
| 10-R | GNU grep | 1050.5 | 1012.8 | 975.3 | 961.5 | 2.50% | 2.51% | 6.75% | 7.14% |
| 10-F | gg | 985.8 | 969.6 | 967.4 | 938.6 | 1.40% | 1.70% | 3.59% | 3.04% |
| 10-F | rg | 1757.2 | 1767.3 | 1578.2 | 1562.8 | 0.80% | 1.46% | 10.10% | 11.77% |
| 10-F | GNU grep | 1239.1 | 1196.4 | 1145.8 | 1127.7 | 3.02% | 1.22% | 7.03% | 6.48% |
| 10-P | gg | 301.7 | 283.3 | 297.6 | 279.0 | 5.84% | 5.64% | 0.86% | 1.28% |
| 10-P | rg | 1498.9 | 1479.2 | 1365.4 | 1357.3 | 1.43% | -0.55% | 10.76% | 6.86% |
| 10-P | GNU grep | 1782.4 | 1763.3 | 1617.9 | 1593.8 | 0.65% | -0.13% | 9.31% | 9.34% |
| 10-RC | gg | 964.3 | 930.9 | 942.0 | 897.4 | 3.86% | 5.84% | 2.91% | 3.66% |
| 10-RC | rg | 849.3 | 845.1 | 803.6 | 780.6 | 2.03% | 3.72% | 6.59% | 8.73% |
| 10-RC | GNU grep | 811.0 | 791.4 | 775.6 | 758.7 | 1.96% | 1.88% | 4.08% | 4.36% |
| 10-FC | gg | 883.3 | 856.7 | 840.7 | 833.4 | 0.84% | 1.44% | 4.10% | 3.89% |
| 10-FC | rg | 1229.1 | 1224.3 | 1130.0 | 1118.9 | -0.25% | 0.76% | 9.78% | 9.91% |
| 10-FC | GNU grep | 907.1 | 890.8 | 866.0 | 841.9 | 1.84% | 1.71% | 6.45% | 6.50% |
| 10-PC | gg | 289.2 | 272.3 | 283.1 | 269.4 | 5.88% | 5.09% | 1.82% | 0.87% |
| 10-PC | rg | 1105.7 | 1076.3 | 1008.9 | 1005.6 | 1.02% | 0.22% | 8.63% | 9.56% |
| 10-PC | GNU grep | 1188.3 | 1165.9 | 1113.9 | 1093.7 | 1.81% | 0.84% | 6.14% | 7.06% |

gg throughput for 64 files with late matches in MiB/s, one # per 50.

```text
9-R     ##########################   1301.2
9-F     ###################           958.9
9-P     ######                        280.1
9-RC    #################             857.3
9-FC    ################              804.8
9-PC    #####                         255.8
10-R    ##########################   1311.3
10-F    ###################           938.6
10-P    ######                        279.0
10-RC   ##################            897.4
10-FC   #################             833.4
10-PC   #####                         269.4
```

All 3456 timed runs passed. For gg PCRE with context the late
penalty was 5.09–7.02%, versus 0.68–1.82% for increasing file
count. With 64 files and late matches, rg sustained 3.73–3.75×
gg throughput in PCRE context. Fixed context had mixed position
effects (−2.37% to +2.99%). Prioritize the PCRE matching path.
These sparse timings cannot isolate density effects against the
previous dense cases because output modes also changed.

## Near misses outside printed lines on 108b7c1

Keep the preceding sparse 8 MiB corpus, byte positions E (7) and
L (455), commands, parity checks and balanced timing order. Split
each corpus into 16 files of 512 KiB across four directories.
Leave matches and their immediate neighbors unchanged. On each
of the 13312 unprinted lines, either keep all eight `target-4x`
slots (N) or replace them with `zzzzzz-4x` (Z). This isolates
106496 false prefixes at constant line length, traversal and output.
Assert identical expected bytes between Z and N for each position.

The N hashes match the preceding section. Z SHA-256 values follow.

* E `a106528aa7c86bb8daf707492d807241cfef60ced5b2d1c4f00e5758e2d6e145`
* L `4035fc865f3721b442fa7f0dd1fcfdc2cd97c97f45151d8f4d1d8ed3bfd92754`

All rates in MiB/s. The final four columns show median paired
elapsed changes for moving the match later or adding near misses.
Positive means slower.

| CPU-mode | Tool | ZE | ZL | NE | NL | Late (Z) | Late (N) | Near (E) | Near (L) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 9-R | gg | 1331.4 | 1271.0 | 1367.4 | 1351.4 | 2.16% | 0.22% | 0.08% | -3.50% |
| 9-R | rg | 1458.2 | 1450.0 | 981.6 | 926.3 | 2.22% | 1.99% | 53.83% | 52.30% |
| 9-R | GNU grep | 1882.3 | 1803.1 | 980.6 | 938.1 | 6.70% | 3.24% | 96.76% | 91.91% |
| 9-F | gg | 1227.4 | 1221.5 | 1014.3 | 1015.8 | 2.49% | 0.35% | 24.64% | 22.33% |
| 9-F | rg | 1812.7 | 1823.2 | 1736.7 | 1693.5 | 0.22% | 3.25% | 6.97% | 8.28% |
| 9-F | GNU grep | 1838.5 | 1782.1 | 1218.5 | 1188.4 | 4.97% | 2.59% | 53.87% | 51.94% |
| 9-P | gg | 443.1 | 403.1 | 302.1 | 280.2 | 9.13% | 7.14% | 48.58% | 44.24% |
| 9-P | rg | 1730.6 | 1690.5 | 1483.9 | 1473.8 | 1.88% | 0.11% | 16.44% | 16.56% |
| 9-P | GNU grep | 2002.7 | 2020.1 | 1756.4 | 1745.0 | 0.20% | 1.66% | 15.11% | 16.66% |
| 9-RC | gg | 1168.5 | 1106.0 | 978.0 | 934.3 | 7.40% | 3.33% | 22.90% | 19.25% |
| 9-RC | rg | 1135.5 | 1083.1 | 816.3 | 799.3 | 1.05% | 3.24% | 37.18% | 39.23% |
| 9-RC | GNU grep | 1275.3 | 1255.9 | 773.3 | 752.0 | 3.66% | 3.67% | 64.54% | 64.83% |
| 9-FC | gg | 1010.5 | 986.9 | 846.8 | 839.0 | 2.07% | 1.41% | 18.11% | 15.34% |
| 9-FC | rg | 1246.9 | 1235.8 | 1186.5 | 1150.1 | 2.13% | 1.27% | 5.72% | 5.90% |
| 9-FC | GNU grep | 1175.3 | 1137.5 | 849.5 | 823.2 | 1.43% | 3.67% | 35.80% | 38.54% |
| 9-PC | gg | 414.7 | 385.4 | 283.4 | 271.4 | 7.41% | 5.52% | 43.51% | 41.76% |
| 9-PC | rg | 1242.2 | 1175.5 | 1090.3 | 1080.1 | 5.13% | 0.59% | 10.69% | 8.72% |
| 9-PC | GNU grep | 1295.0 | 1308.6 | 1161.3 | 1152.6 | -0.64% | 0.43% | 11.54% | 12.92% |
| 10-R | gg | 1448.1 | 1383.7 | 1460.1 | 1447.7 | 6.77% | 0.92% | 2.38% | -2.49% |
| 10-R | rg | 1582.5 | 1494.1 | 1013.8 | 983.9 | 5.04% | 2.36% | 54.84% | 51.06% |
| 10-R | GNU grep | 2038.4 | 1912.2 | 1002.6 | 973.1 | 7.54% | 3.44% | 102.54% | 96.32% |
| 10-F | gg | 1322.5 | 1294.0 | 1059.9 | 1038.0 | 2.78% | 2.57% | 25.51% | 24.24% |
| 10-F | rg | 1899.5 | 1872.3 | 1785.1 | 1748.7 | 0.98% | 1.57% | 7.56% | 7.61% |
| 10-F | GNU grep | 1929.1 | 1820.5 | 1243.6 | 1200.2 | 4.98% | 4.42% | 54.54% | 51.20% |
| 10-P | gg | 441.0 | 411.1 | 301.2 | 285.9 | 9.07% | 5.58% | 47.23% | 43.62% |
| 10-P | rg | 1721.0 | 1709.3 | 1477.4 | 1447.9 | 2.45% | 1.35% | 15.92% | 16.29% |
| 10-P | GNU grep | 2000.2 | 2000.1 | 1754.3 | 1738.3 | -0.06% | 0.63% | 15.08% | 15.25% |
| 10-RC | gg | 1203.0 | 1185.6 | 993.3 | 947.5 | 4.42% | 5.96% | 21.12% | 24.30% |
| 10-RC | rg | 1169.5 | 1116.5 | 835.8 | 817.9 | 3.97% | 1.88% | 40.04% | 36.98% |
| 10-RC | GNU grep | 1327.5 | 1258.1 | 790.6 | 772.1 | 4.88% | 2.14% | 68.99% | 63.27% |
| 10-FC | gg | 1148.6 | 1110.6 | 938.3 | 937.6 | 3.56% | -0.57% | 22.20% | 18.85% |
| 10-FC | rg | 1375.9 | 1340.2 | 1287.4 | 1268.9 | 2.34% | 1.88% | 6.10% | 5.17% |
| 10-FC | GNU grep | 1298.0 | 1261.3 | 931.1 | 907.8 | 3.66% | 2.26% | 41.02% | 39.49% |
| 10-PC | gg | 407.6 | 376.5 | 288.9 | 271.7 | 8.75% | 7.07% | 43.82% | 40.36% |
| 10-PC | rg | 1204.2 | 1194.4 | 1081.6 | 1041.1 | 0.36% | 1.50% | 10.75% | 13.14% |
| 10-PC | GNU grep | 1284.5 | 1265.5 | 1158.7 | 1143.7 | 1.17% | 0.12% | 11.32% | 11.21% |

gg throughput with late matches, one # per 50 MiB/s.

```text
9-R Z     #########################                 1271.0
9-R N     ###########################               1351.4
9-F Z     ########################                  1221.5
9-F N     ####################                      1015.8
9-P Z     ########                                   403.1
9-P N     ######                                     280.2
9-RC Z    ######################                    1106.0
9-RC N    ###################                        934.3
9-FC Z    ####################                       986.9
9-FC N    #################                          839.0
9-PC Z    ########                                   385.4
9-PC N    #####                                      271.4
10-R Z    ############################              1383.7
10-R N    #############################             1447.7
10-F Z    ##########################                1294.0
10-F N    #####################                     1038.0
10-P Z    ########                                   411.1
10-P N    ######                                     285.9
10-RC Z   ########################                  1185.6
10-RC N   ###################                        947.5
10-FC Z   ######################                    1110.6
10-FC N   ###################                        937.6
10-PC Z   ########                                   376.5
10-PC N   #####                                      271.7
```

All 3456 timed launches passed byte and status checks. Adding near
misses increased gg elapsed time by 43.62–48.58% for P and
40.36–43.82% for PC. For PC the increases were 8.72–13.14% for rg
and 11.21–12.92% for GNU grep. Even with Z, gg PC lost throughput
when moving matches later. Investigate PCRE candidate rejection
first. These are workload sensitivities within one build.

## False prefix length at constant byte frequencies on a21fc47

Use the preceding 16-file recursive workload with matches at byte
263 (fifth slot, zero-based). Change only the eight payloads on
each unprinted line. Within each slot permute the same nine bytes
to share 1, 4, 7 or 8 leading bytes with `target-42`. C fails
on the first required digit and D on the second. All four
inputs have the same number of candidate initial bytes and the
same expected output, including context. The test measures elapsed
time for each input without assuming how the engines reject it.

| Input | Payload | SHA-256 of 8 MiB |
|---|---|---|
| A | `txrget-4a` | `17964b587c859ddd6c1a997e7964e5e35cb49843e6907dc9b44e26872faf8f8c` |
| B | `targxt-4e` | `003cea786446c59840647e75bea9c8014b1c2f8510b2de91c6134af160af9e02` |
| C | `target-x4` | `56cc365aaa106e982cba0770b3528113d9a9e43028490751ba1ce18a38da2d52` |
| D | `target-4x` | `3ca874e027e79499af0aa9db360cd6f6ff6db3e44124a9e3e3b4ff92a96754af` |

Use the same flags, tools and parity checks as above. Shuffle tool
orders then all permutations of ABCD with Python Random(9300 + CPU).
Report median-based MiB/s and median paired elapsed changes for
24 rounds per CPU. Positive means slower.

| CPU-mode | Tool | A | B | C | D | A→B | B→C | C→D | A→D |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 9-R | gg | 1060.1 | 999.5 | 942.8 | 1164.2 | 6.69% | 4.21% | -19.75% | -9.21% |
| 9-R | rg | 1303.5 | 1220.2 | 846.3 | 837.8 | 7.67% | 42.45% | 2.06% | 59.05% |
| 9-R | GNU grep | 975.4 | 858.1 | 856.2 | 815.4 | 14.96% | -1.15% | 5.91% | 19.91% |
| 9-F | gg | 1055.4 | 1029.1 | 974.6 | 966.4 | 3.13% | 5.79% | -0.24% | 8.55% |
| 9-F | rg | 1802.9 | 1664.8 | 1669.0 | 1635.2 | 7.55% | 0.28% | 0.61% | 8.00% |
| 9-F | GNU grep | 1362.4 | 1327.8 | 1284.5 | 1148.7 | 2.78% | 3.30% | 10.39% | 17.42% |
| 9-P | gg | 306.6 | 305.9 | 290.0 | 287.1 | 0.85% | 5.13% | 1.72% | 7.68% |
| 9-P | rg | 1702.3 | 1460.6 | 1463.6 | 1453.7 | 13.93% | 1.45% | 0.61% | 16.55% |
| 9-P | GNU grep | 1965.3 | 1741.1 | 1728.0 | 1694.3 | 11.69% | -0.40% | 1.72% | 15.46% |
| 9-RC | gg | 980.6 | 977.9 | 921.5 | 934.1 | 2.68% | 5.99% | 1.25% | 7.21% |
| 9-RC | rg | 1125.7 | 1079.0 | 828.1 | 813.9 | 5.11% | 30.22% | 1.58% | 40.09% |
| 9-RC | GNU grep | 890.7 | 793.7 | 792.4 | 765.1 | 12.06% | -0.51% | 3.50% | 15.70% |
| 9-FC | gg | 953.4 | 902.2 | 869.7 | 863.3 | 5.78% | 4.90% | 0.58% | 11.86% |
| 9-FC | rg | 1274.9 | 1178.7 | 1164.8 | 1196.2 | 7.52% | 2.56% | -1.19% | 4.65% |
| 9-FC | GNU grep | 985.5 | 952.8 | 934.2 | 868.9 | 2.25% | 2.73% | 7.46% | 13.83% |
| 9-PC | gg | 291.9 | 282.3 | 277.5 | 262.3 | 3.71% | 1.72% | 3.36% | 10.45% |
| 9-PC | rg | 1170.6 | 1035.9 | 1079.7 | 1039.5 | 12.63% | -2.31% | 2.50% | 10.69% |
| 9-PC | GNU grep | 1254.2 | 1132.2 | 1140.7 | 1109.8 | 10.14% | 0.02% | 3.31% | 12.37% |
| 10-R | gg | 1330.8 | 1291.8 | 1196.7 | 1529.1 | 5.69% | 6.54% | -19.94% | -10.30% |
| 10-R | rg | 1625.9 | 1523.3 | 1061.7 | 1026.3 | 5.29% | 42.59% | 2.46% | 57.49% |
| 10-R | GNU grep | 1252.1 | 1089.8 | 1094.2 | 1027.4 | 15.61% | 0.07% | 6.11% | 21.81% |
| 10-F | gg | 1097.1 | 1091.1 | 1006.8 | 997.1 | 4.04% | 7.62% | 0.54% | 11.41% |
| 10-F | rg | 1762.1 | 1672.9 | 1665.0 | 1678.2 | 6.14% | 1.12% | -1.49% | 5.24% |
| 10-F | GNU grep | 1382.8 | 1349.3 | 1298.0 | 1184.6 | 1.53% | 3.35% | 11.48% | 17.57% |
| 10-P | gg | 316.0 | 300.8 | 292.5 | 285.6 | 3.18% | 3.49% | 1.14% | 10.95% |
| 10-P | rg | 1647.5 | 1427.5 | 1430.7 | 1441.9 | 14.12% | -0.13% | 1.37% | 14.02% |
| 10-P | GNU grep | 1934.9 | 1722.0 | 1710.4 | 1717.9 | 13.15% | -0.49% | 0.50% | 14.45% |
| 10-RC | gg | 1033.6 | 1013.3 | 956.5 | 980.2 | 5.04% | 5.34% | -0.08% | 10.10% |
| 10-RC | rg | 1136.6 | 1092.3 | 832.7 | 811.3 | 4.65% | 30.24% | 2.52% | 40.48% |
| 10-RC | GNU grep | 892.6 | 805.4 | 808.6 | 765.9 | 11.32% | 0.11% | 5.28% | 17.08% |
| 10-FC | gg | 944.5 | 898.9 | 856.3 | 863.5 | 3.77% | 4.18% | 1.87% | 10.24% |
| 10-FC | rg | 1228.1 | 1154.8 | 1155.6 | 1157.8 | 5.65% | -0.36% | 0.69% | 5.83% |
| 10-FC | GNU grep | 960.3 | 940.9 | 905.9 | 864.3 | 2.14% | 3.84% | 7.47% | 13.19% |
| 10-PC | gg | 307.0 | 294.6 | 278.6 | 279.1 | 3.70% | 5.82% | -0.83% | 9.36% |
| 10-PC | rg | 1186.6 | 1078.1 | 1077.7 | 1074.2 | 9.02% | 1.05% | -0.05% | 9.91% |
| 10-PC | GNU grep | 1286.4 | 1169.3 | 1141.8 | 1155.3 | 10.69% | 0.75% | -0.24% | 11.40% |

gg throughput for A and D, one # per 50 MiB/s.

```text
9-R A     #####################             1060.1
9-R D     #######################           1164.2
9-F A     #####################             1055.4
9-F D     ###################                966.4
9-P A     ######                             306.6
9-P D     ######                             287.1
9-RC A    ####################               980.6
9-RC D    ###################                934.1
9-FC A    ###################                953.4
9-FC D    #################                  863.3
9-PC A    ######                             291.9
9-PC D    #####                              262.3
10-R A    ###########################       1330.8
10-R D    ###############################   1529.1
10-F A    ######################            1097.1
10-F D    ####################               997.1
10-P A    ######                             316.0
10-P D    ######                             285.6
10-RC A   #####################             1033.6
10-RC D   ####################               980.2
10-FC A   ###################                944.5
10-FC D   #################                  863.5
10-PC A   ######                             307.0
10-PC D   ######                             279.1
```

All 3456 timed launches matched expected bytes, exit 0 and empty
stderr. All negative controls returned 1 with empty streams.
Moving from A to D increased gg time by 7.68–10.95% for P and
9.36–10.45% for PC. Even A took over five times as long for gg
as for rg in P by median duration. Investigate the cost of scanning
frequent candidate starts before specializing later digit checks.
The default regex path was sensitive to digit order. From C to D
gg time fell 19.75–19.94% without context, while context changes
ranged from −0.08% to +1.25%. This comparison varies inputs only.

## Frequent candidate starts on b6e970e

Keep the same 16-file recursive workload, 8 MiB total, match byte
263 and 106496 unprinted slots. Replace each unprinted payload as
below. B adds two false starts for `target`, C adds two for
`needle`, and D combines them. All fail on the second character.
The printed lines are invariant. The eight-hit budget is unchanged.

| Input | Payload | SHA-256 of 8 MiB |
|---|---|---|
| A | `zzzzzzzzz` | `55a3f033267a70ccab1d7018a0ee0f1106208b1027818195e98a26b40732fb70` |
| B | `tzzztzzzz` | `a88a2d3dd1aec89786f3f9be7bb436cd001d04169aded2255c15659844fbc0ab` |
| C | `zznzzznzz` | `c8ab6311710bfa560c2e5fa24ce8df300c451c98dbe7df80d5dc3290c948fc79` |
| D | `tznztznzz` | `12cbefb65be4e7ff3c4ee84014292835f7b7d0af10b88e54931610b25c461137` |

Use the preceding commands and checks, adding Po (P with `-o`,
512 repetitions of `needle\ntarget-42\n`, 8704 bytes). Shuffle
as above with Random(9400 + CPU). Median-based MiB/s and paired
median elapsed changes versus A, 24 rounds per CPU. Positive
means slower. All 4032 timed launches passed exact stdout, empty
stderr and status 0. Negative controls passed with empty streams
and status 1.

| CPU-mode | Tool | A | B | C | D | A→B | A→C | A→D |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| 9-R | gg | 1357.1 | 1324.9 | 1332.9 | 1355.0 | 0.91% | 2.32% | -0.42% |
| 9-R | rg | 1474.9 | 1472.8 | 1474.7 | 1452.3 | 1.34% | 0.64% | 0.38% |
| 9-R | GNU grep | 1844.6 | 1830.8 | 1815.3 | 1801.7 | 1.53% | 1.19% | 2.26% |
| 9-F | gg | 1192.4 | 1202.7 | 1195.7 | 1226.6 | -2.95% | -1.25% | -2.47% |
| 9-F | rg | 1763.9 | 1816.4 | 1783.7 | 1779.8 | -2.26% | -1.09% | -1.50% |
| 9-F | GNU grep | 1784.8 | 1323.9 | 1414.0 | 1165.7 | 33.88% | 25.50% | 53.18% |
| 9-P | gg | 385.7 | 296.1 | 299.6 | 242.3 | 31.19% | 30.53% | 60.78% |
| 9-P | rg | 1526.7 | 1569.6 | 1553.3 | 1549.2 | -0.01% | -1.58% | -0.85% |
| 9-P | GNU grep | 1836.6 | 1829.5 | 1852.3 | 1864.1 | 0.77% | 0.72% | 0.34% |
| 9-RC | gg | 1088.5 | 1110.3 | 1133.8 | 1084.7 | 2.76% | 0.43% | 0.74% |
| 9-RC | rg | 1122.4 | 1102.3 | 1088.7 | 1067.4 | 0.65% | 1.80% | 0.61% |
| 9-RC | GNU grep | 1219.5 | 1242.8 | 1230.0 | 1271.2 | -0.05% | 1.57% | 0.20% |
| 9-FC | gg | 936.3 | 930.2 | 924.4 | 901.9 | 1.12% | -0.68% | 0.92% |
| 9-FC | rg | 1092.0 | 1097.5 | 1093.5 | 1089.1 | 0.45% | -1.27% | 3.31% |
| 9-FC | GNU grep | 1081.3 | 881.0 | 917.9 | 792.9 | 22.91% | 18.62% | 37.52% |
| 9-PC | gg | 374.7 | 288.2 | 291.5 | 236.1 | 30.54% | 28.28% | 59.23% |
| 9-PC | rg | 1130.3 | 1138.2 | 1136.5 | 1104.3 | 1.06% | -0.99% | 1.22% |
| 9-PC | GNU grep | 1215.9 | 1227.8 | 1219.5 | 1219.1 | -0.85% | 0.26% | 1.16% |
| 9-Po | gg | 390.9 | 299.3 | 299.2 | 243.2 | 31.02% | 31.20% | 61.50% |
| 9-Po | rg | 1861.6 | 1938.0 | 1931.3 | 1928.2 | -4.19% | -0.67% | -1.33% |
| 9-Po | GNU grep | 2529.8 | 2473.4 | 2517.3 | 2530.2 | 0.94% | 2.42% | 0.60% |
| 10-R | gg | 1339.4 | 1312.0 | 1321.3 | 1316.0 | 2.74% | 1.12% | -1.44% |
| 10-R | rg | 1451.2 | 1432.0 | 1464.4 | 1439.8 | 1.96% | -0.36% | 1.41% |
| 10-R | GNU grep | 1808.5 | 1840.8 | 1790.8 | 1804.2 | 1.73% | -0.88% | 0.50% |
| 10-F | gg | 1179.0 | 1185.0 | 1122.9 | 1209.1 | 0.51% | 0.76% | 2.03% |
| 10-F | rg | 1752.4 | 1722.5 | 1689.4 | 1722.0 | -1.52% | -2.01% | -2.13% |
| 10-F | GNU grep | 1757.3 | 1315.5 | 1406.5 | 1148.2 | 34.15% | 23.69% | 52.97% |
| 10-P | gg | 402.4 | 301.7 | 308.5 | 250.2 | 32.29% | 30.81% | 60.81% |
| 10-P | rg | 1569.6 | 1571.0 | 1569.9 | 1632.6 | 0.78% | -0.89% | -3.87% |
| 10-P | GNU grep | 1867.0 | 1850.6 | 1863.3 | 1906.1 | 2.10% | 0.58% | -0.26% |
| 10-RC | gg | 1059.3 | 1045.5 | 1049.1 | 1063.3 | -0.08% | 1.16% | 0.76% |
| 10-RC | rg | 1092.4 | 1068.5 | 1060.4 | 1072.6 | 1.24% | 0.56% | 0.92% |
| 10-RC | GNU grep | 1208.3 | 1216.5 | 1221.8 | 1217.3 | -0.49% | -0.89% | -0.67% |
| 10-FC | gg | 1018.9 | 1010.3 | 993.7 | 1007.8 | 1.14% | 1.88% | 1.29% |
| 10-FC | rg | 1194.4 | 1222.8 | 1218.4 | 1225.5 | -1.61% | -2.03% | 0.93% |
| 10-FC | GNU grep | 1191.6 | 954.9 | 996.8 | 866.6 | 23.60% | 18.72% | 38.34% |
| 10-PC | gg | 379.9 | 291.1 | 291.0 | 240.8 | 29.45% | 28.80% | 57.32% |
| 10-PC | rg | 1165.5 | 1146.2 | 1148.5 | 1152.3 | -1.01% | -0.16% | 1.39% |
| 10-PC | GNU grep | 1242.8 | 1248.9 | 1236.1 | 1205.1 | 1.27% | 0.24% | 0.33% |
| 10-Po | gg | 403.4 | 311.1 | 312.6 | 253.6 | 31.58% | 30.45% | 62.35% |
| 10-Po | rg | 2028.4 | 2021.4 | 1997.6 | 2013.1 | 2.52% | 1.34% | -1.34% |
| 10-Po | GNU grep | 2700.6 | 2698.9 | 2744.4 | 2591.0 | 2.80% | -0.62% | 2.79% |

gg throughput for A and D, one # per 50 MiB/s.

```text
9-R A     ###########################     1357.1
9-R D     ###########################     1355.0
9-F A     ########################        1192.4
9-F D     #########################       1226.6
9-P A     ########                         385.7
9-P D     #####                            242.3
9-RC A    ######################          1088.5
9-RC D    ######################          1084.7
9-FC A    ###################              936.3
9-FC D    ##################               901.9
9-PC A    #######                          374.7
9-PC D    #####                            236.1
9-Po A    ########                         390.9
9-Po D    #####                            243.2
10-R A    ###########################     1339.4
10-R D    ##########################      1316.0
10-F A    ########################        1179.0
10-F D    ########################        1209.1
10-P A    ########                         402.4
10-P D    #####                            250.2
10-RC A   #####################           1059.3
10-RC D   #####################           1063.3
10-FC A   ####################            1018.9
10-FC D   ####################            1007.8
10-PC A   ########                         379.9
10-PC D   #####                            240.8
10-Po A   ########                         403.4
10-Po D   #####                            253.6
```

Going from A to D increased gg elapsed time by 60.78–60.81% for
P, 57.32–59.23% for PC and 61.50–62.35% for Po. The fixed and
default regex controls with and without context stayed within 3%.
For P the same change measured −3.87% to −0.85% for rg and
−0.26% to +0.34% for GNU grep.

For a separate diagnostic, run gg-pcre2 directly on CPU 9 with
the P flags and 128 copies of the same directory argument. Check
exit 0, empty stderr and identical 64 MiB stdout before and during
gprofng collection after removing its experiment announcement.
A 1 ms pilot produced only 6 and 13 samples. At 10 ms, inclusive
stacks through pcre2_match_8 accounted for 12/17 samples on A and
33/37 on D. These small samples point to native matching but cannot
reliably apportion CPU cost. The timing evidence supports testing
ways to reduce native work on lines with frequent false starts.
No implementation change or speedup is claimed.

## Required single byte on long PCRE lines on 9cfa24a (rejected)

Keep the published launcher byte-identical. In a private versioned
helper, look for a required byte shared by two case-sensitive ASCII
literal alternatives where the second ends in two ASCII digit
classes. For the preceding pattern this byte is `e`. On lines of
at least 256 bytes at start offset zero, skip native matching if
the byte is absent. Unlike the earlier ending-pair trial, there
is no second position constraint. Keep the eight-hit budget.

An initial private build incorrectly used index zero for automatic
engine fallback. On a 295-byte line (254 z bytes followed by
`needle TARGET-42 target-43 cat22 xy ty-36` and then LF),
`--engine auto '(?=needle)needle'` exited 1 instead of 0.
Discard that build. Default the index to −1 in the timed revision.
Check 48 focused CLI cases and 25 more cases against rg including
the fallback and the 255/256/257-byte boundary.

Use the preceding A and D recursive fixtures and all seven modes.
Add single-file 4 MiB controls with 8192 copies of a token padded
to 511 bytes plus LF. Dense uses `target-42`, miss uses `target-4x`,
rare uses `zzzzzzzz` and fallback uses `ordinary` with
`-P 'needle|other[0-9]+'` (X). Verify against rg and GNU grep.
Require exact stdout, empty stderr and exit 0 for positive or
1 for negative cases on each launch. Warm both builds once per
case. Shuffle 12 copies of both build orders with Python
Random(9500 + CPU + zero-based case index in table order per CPU).
Include process start and output capture. Report MiB/s from median
time, trial wins out of 24 and median paired elapsed change.
Positive means slower.

| CPU-input-mode | Published | Trial | Wins | Change |
|---|---:|---:|---:|---:|
| 9-D16-R | 1258.4 | 1237.4 | 3 | 3.33% |
| 9-D16-F | 1020.7 | 1031.2 | 13 | -0.91% |
| 9-D16-P | 243.2 | 474.0 | 24 | -49.27% |
| 9-D16-RC | 1135.0 | 1145.0 | 8 | 2.38% |
| 9-D16-FC | 904.5 | 904.3 | 13 | -0.96% |
| 9-D16-PC | 222.3 | 409.1 | 24 | -46.20% |
| 9-D16-Po | 230.7 | 457.0 | 24 | -49.65% |
| 9-A16-R | 1417.0 | 1387.1 | 14 | -1.42% |
| 9-A16-F | 1058.9 | 1024.2 | 7 | 2.29% |
| 9-A16-P | 399.9 | 497.5 | 23 | -19.22% |
| 9-A16-RC | 1140.5 | 1126.2 | 13 | -0.84% |
| 9-A16-FC | 990.0 | 969.6 | 10 | 1.86% |
| 9-A16-PC | 372.0 | 447.1 | 24 | -17.26% |
| 9-A16-Po | 411.7 | 501.3 | 24 | -18.35% |
| 9-dense-P | 252.2 | 242.9 | 8 | 2.34% |
| 9-dense-PC | 236.2 | 235.7 | 10 | 2.06% |
| 9-dense-RC | 569.4 | 563.4 | 10 | 0.99% |
| 9-miss-P | 345.3 | 340.5 | 9 | 1.03% |
| 9-rare-P | 387.5 | 496.0 | 23 | -20.55% |
| 9-fallback-X | 361.0 | 357.4 | 9 | 0.80% |
| 10-D16-R | 1219.7 | 1085.0 | 10 | 0.60% |
| 10-D16-F | 889.0 | 871.5 | 12 | 0.45% |
| 10-D16-P | 198.6 | 370.7 | 24 | -46.46% |
| 10-D16-RC | 909.0 | 837.7 | 8 | 4.31% |
| 10-D16-FC | 899.0 | 888.3 | 10 | 2.89% |
| 10-D16-PC | 248.0 | 480.2 | 24 | -48.55% |
| 10-D16-Po | 248.5 | 478.4 | 24 | -47.98% |
| 10-A16-R | 1459.7 | 1420.0 | 11 | 1.62% |
| 10-A16-F | 1218.8 | 1217.2 | 11 | 0.94% |
| 10-A16-P | 382.9 | 479.0 | 24 | -20.94% |
| 10-A16-RC | 1053.6 | 999.0 | 12 | -0.81% |
| 10-A16-FC | 1000.2 | 993.5 | 10 | 0.75% |
| 10-A16-PC | 385.9 | 464.5 | 22 | -16.11% |
| 10-A16-Po | 371.4 | 450.7 | 22 | -17.81% |
| 10-dense-P | 230.2 | 223.9 | 10 | 1.80% |
| 10-dense-PC | 222.6 | 214.1 | 7 | 3.97% |
| 10-dense-RC | 421.0 | 413.6 | 13 | -1.98% |
| 10-miss-P | 310.6 | 303.7 | 8 | 2.03% |
| 10-rare-P | 346.7 | 424.0 | 24 | -18.76% |
| 10-fallback-X | 381.6 | 379.2 | 13 | -0.10% |

PCRE full-line throughput in MiB/s, one # per 20.

```text
9-D16-P base       ############                243.2
9-D16-P trial      ########################    474.0
9-A16-P base       ####################        399.9
9-A16-P trial      #########################   497.5
9-dense-P base     #############               252.2
9-dense-P trial    ############                242.9
9-miss-P base      #################           345.3
9-miss-P trial     #################           340.5
9-rare-P base      ###################         387.5
9-rare-P trial     #########################   496.0
10-D16-P base      ##########                  198.6
10-D16-P trial     ###################         370.7
10-A16-P base      ###################         382.9
10-A16-P trial     ########################    479.0
10-dense-P base    ############                230.2
10-dense-P trial   ###########                 223.9
10-miss-P base     ################            310.6
10-miss-P trial    ###############             303.7
10-rare-P base     #################           346.7
10-rare-P trial    #####################       424.0
```

All 1920 timed launches passed. The revision won all 144 pairs
across the three D16 PCRE modes, cutting elapsed time by
46.20–49.65%. Dense P slowed 1.80–2.34%, dense PC slowed
2.06–3.97% and miss P slowed 1.03–2.03%. The required byte is
present on every line in those controls. Unchanged launcher-only
modes also varied, so small differences may reflect noise. Reject
the revision because the dense and miss controls consistently
moved in the wrong direction on both CPUs. Keep the published helper.

## Reuse the first match for -o against 653cb49

Pass the span found during line selection to the match-only printer.
Keep later searches and the inverted context search unchanged.
The eight-hit budget is unchanged. The rejected required-byte
filter remains absent.

An initial helper-only screen with the original launcher passed
2304 timed byte and status checks across the first 24 cases below.
Dense PCRE match-only elapsed time fell 13.22–15.06% for early
matches and 35.45–35.50% for late matches. The following tables
use the subsequent full build, including the CRLF correction.

With LF input and `--crlf -o`, gg previously printed LF where rg
16.0.0 printed CRLF. Use the requested terminator even on the last
unterminated line. All 106 focused cases passed, including the
five PCRE cases that showed this difference. A separate untimed
probe, `-P --crlf -onb 'Sherlock(?= |$)'` on
`Sherlock Holmes Sherlock\nSherlock`, still exits 2 in both gg
builds and 0 in rg. The anchor inside the lookahead is unsupported.
The regression uses `(?<!x)Sherlock` to exercise PCRE output.

Use the preceding 20 cases with identical flags, corpus hashes and
output checks. Add early and late 4 MiB files with 8192 rows of
eight 64-byte slots. Each slot starts with `target-4x` and is
space padded. Replace the first or last slot with seven spaces and
alternating `needle` and `target-42` starting with `needle`, pad
and change the final byte of each row to LF. Test full lines (P)
and match-only (Po), with matches at byte 7 or 455. The full
build adds fixed (Fo) and default regex (Ro) match-only controls.
Check published
gg, rg and GNU grep against expected bytes and status before timing.
Use the preceding 24-round procedure with Random(9600 + CPU +
zero-based case index per CPU). Rates are MiB/s. Positive paired
elapsed changes mean slower.

| CPU-input-mode | Published | Trial | Wins | Change |
|---|---:|---:|---:|---:|
| 9-D16-R | 1201.6 | 1190.3 | 12 | 0.33% |
| 9-D16-F | 1055.3 | 1050.9 | 14 | -0.99% |
| 9-D16-P | 237.6 | 239.7 | 14 | -0.61% |
| 9-D16-RC | 913.9 | 950.4 | 14 | -1.69% |
| 9-D16-FC | 903.7 | 893.5 | 11 | 1.68% |
| 9-D16-PC | 223.2 | 226.7 | 10 | 0.27% |
| 9-D16-Po | 230.0 | 234.6 | 18 | -2.03% |
| 9-A16-R | 1096.3 | 1144.1 | 15 | -5.15% |
| 9-A16-F | 885.6 | 931.6 | 17 | -4.51% |
| 9-A16-P | 372.3 | 367.3 | 14 | -1.73% |
| 9-A16-RC | 968.6 | 977.4 | 12 | -0.06% |
| 9-A16-FC | 940.5 | 947.4 | 15 | -0.41% |
| 9-A16-PC | 371.1 | 374.2 | 13 | -0.96% |
| 9-A16-Po | 360.6 | 379.7 | 22 | -4.50% |
| 9-dense-P | 217.1 | 208.7 | 13 | -0.46% |
| 9-dense-PC | 232.1 | 223.1 | 11 | 0.55% |
| 9-dense-RC | 496.4 | 514.8 | 20 | -3.39% |
| 9-miss-P | 302.6 | 304.1 | 16 | -2.98% |
| 9-rare-P | 318.1 | 327.9 | 14 | -3.07% |
| 9-fallback-X | 319.9 | 319.2 | 11 | 0.73% |
| 9-early-Po | 154.3 | 180.0 | 23 | -11.97% |
| 9-early-P | 212.1 | 213.5 | 12 | 0.68% |
| 9-late-Po | 128.5 | 196.1 | 24 | -36.11% |
| 9-late-P | 134.9 | 134.8 | 15 | -0.29% |
| 9-early-Fo | 614.8 | 661.3 | 24 | -6.91% |
| 9-early-Ro | 611.4 | 663.4 | 19 | -8.53% |
| 9-late-Fo | 479.3 | 599.2 | 22 | -19.90% |
| 9-late-Ro | 503.1 | 641.5 | 24 | -21.18% |
| 10-D16-R | 1298.4 | 1293.5 | 15 | -3.57% |
| 10-D16-F | 1177.9 | 1210.6 | 17 | -3.18% |
| 10-D16-P | 238.2 | 238.7 | 13 | -0.44% |
| 10-D16-RC | 1073.7 | 1096.2 | 18 | -2.98% |
| 10-D16-FC | 967.2 | 965.5 | 14 | -1.79% |
| 10-D16-PC | 242.3 | 240.4 | 11 | 0.09% |
| 10-D16-Po | 243.2 | 252.8 | 23 | -3.82% |
| 10-A16-R | 1463.0 | 1470.7 | 13 | -0.08% |
| 10-A16-F | 1283.3 | 1286.8 | 12 | 0.22% |
| 10-A16-P | 406.3 | 414.1 | 17 | -1.50% |
| 10-A16-RC | 1227.7 | 1244.6 | 17 | -2.14% |
| 10-A16-FC | 1106.9 | 1137.5 | 19 | -1.47% |
| 10-A16-PC | 394.0 | 398.4 | 11 | 0.03% |
| 10-A16-Po | 418.2 | 445.5 | 22 | -5.44% |
| 10-dense-P | 240.0 | 242.5 | 13 | -1.02% |
| 10-dense-PC | 231.6 | 239.6 | 11 | 0.95% |
| 10-dense-RC | 564.0 | 578.6 | 13 | -1.56% |
| 10-miss-P | 355.3 | 357.6 | 14 | -0.10% |
| 10-rare-P | 371.3 | 373.1 | 18 | -2.08% |
| 10-fallback-X | 378.3 | 382.2 | 15 | -1.54% |
| 10-early-Po | 181.2 | 214.0 | 24 | -14.69% |
| 10-early-P | 265.6 | 267.8 | 13 | -1.00% |
| 10-late-Po | 149.9 | 234.0 | 24 | -36.57% |
| 10-late-P | 137.0 | 137.4 | 10 | 0.48% |
| 10-early-Fo | 569.4 | 618.1 | 21 | -6.29% |
| 10-early-Ro | 602.3 | 647.2 | 23 | -6.73% |
| 10-late-Fo | 500.7 | 624.4 | 24 | -20.13% |
| 10-late-Ro | 534.0 | 669.1 | 24 | -20.25% |

Full build match-only throughput, one # per 25 MiB/s.

```text
9-D16-Po base      #########                     230.0
9-D16-Po new       #########                     234.6
9-A16-Po base      ##############                360.6
9-A16-Po new       ###############               379.7
9-early-Po base    ######                        154.3
9-early-Po new     #######                       180.0
9-late-Po base     #####                         128.5
9-late-Po new      ########                      196.1
9-early-Fo base    #########################     614.8
9-early-Fo new     ##########################    661.3
9-early-Ro base    ########################      611.4
9-early-Ro new     ###########################   663.4
9-late-Fo base     ###################           479.3
9-late-Fo new      ########################      599.2
9-late-Ro base     ####################          503.1
9-late-Ro new      ##########################    641.5
10-D16-Po base     ##########                    243.2
10-D16-Po new      ##########                    252.8
10-A16-Po base     #################             418.2
10-A16-Po new      ##################            445.5
10-early-Po base   #######                       181.2
10-early-Po new    #########                     214.0
10-late-Po base    ######                        149.9
10-late-Po new     #########                     234.0
10-early-Fo base   #######################       569.4
10-early-Fo new    #########################     618.1
10-early-Ro base   ########################      602.3
10-early-Ro new    ##########################    647.2
10-late-Fo base    ####################          500.7
10-late-Fo new     #########################     624.4
10-late-Ro base    #####################         534.0
10-late-Ro new     ###########################   669.1
```

All 2688 timed launches matched exact stdout, empty stderr and
expected status. Match-only won 361 of 384 pairs. For late matches,
reuse reduced paired elapsed time by 19.90–20.13% fixed, 20.25–21.18%
default regex and 36.11–36.57% PCRE. Sparse recursive Po gains
were smaller at 2.03–5.44%.

### PCRE context confirmation

D16 and dense PC had small paired slowdowns on both CPUs above.
To check for drift, shuffle 12 ABBA and 12 BAAB blocks using
Random(9700 + CPU + original case index). Average each build's
two times within each block before applying the same statistics.
All 576 launches passed the same parity checks.

| CPU-input-mode | Published | Trial | Wins | Change |
|---|---:|---:|---:|---:|
| 9-D16-PC | 225.3 | 227.7 | 13 | -0.58% |
| 9-A16-PC | 385.5 | 387.3 | 14 | -0.29% |
| 9-dense-PC | 231.0 | 232.5 | 14 | -0.70% |
| 10-D16-PC | 209.2 | 216.3 | 11 | 0.55% |
| 10-A16-PC | 397.6 | 395.9 | 11 | 0.56% |
| 10-dense-PC | 247.2 | 250.3 | 15 | -1.97% |

Dense PC was faster on both CPUs in this check. D16 and A16
changed direction between CPUs, within 0.6%. No repeatable context
regression emerged. Limit the speedup claim to match-only output.

## False pairs distributed across recursive files on 1ceb5e0

Keep the eight-pair budget and the shipped binaries. Compare four
8 MiB trees with the same multiset of rows, matches and file sizes.
Number the 16 files from 0 to 15, four per directory. Each file
has 8192 rows padded with spaces to 63 bytes plus LF. Fill with
`target-4x`. Starting at row 64, replace every 128th row with
alternating `needle` and `target-42`, starting with `needle`.
All indices are zero based.

For group size g, put 7 + g copies of `e---0` starting at row 16
in each file whose index is divisible by g. Put seven copies there
in each other file. All layouts have 128 false pairs. The first
KiB always contains repeated numeric prefixes. For the guarded
default regex path the eighth false pair triggers fallback before
the first match. Each file fits in one 1 MiB chunk. The file counts
below are predicted from the fixture and source, without runtime
instrumentation.

| Tree | g | Files reaching eight | Concatenated SHA-256 |
|---|---:|---:|---|
| A | 1 | 16 | `f5d1cfb0b8e506b0ebff41d82d2fa4ebcfeab68465a68b72bcef13547da16f77` |
| B | 2 | 8 | `2a2a897e12413c3eaae44544b2ceb8c13067f4adf15ea46e5a5df91e84297f26` |
| C | 4 | 4 | `ca0ff95ada7d6224164f1ab94a2000a9d40cca0e2ee794eb40e61df5f7d45f81` |
| D | 8 | 2 | `fe79a5cdbab8073839454b45dd582fe61db460ef49d1d33fe0da95fcfe683674` |

Use the same recursive R, F and P commands as above. Lowercase c
adds `-c`, uppercase C adds `-C1`. Check status 0, empty stderr
and exact stdout on every launch. Expect 16 copies of `64\n` for
counts, 65536 bytes for matching lines and 199677 for context.
All files produce identical output within each mode regardless of
traversal order. Check exit 1 and empty streams separately on one
miss for full lines and context.

Warm each case once per CPU. Use Random(9800 + CPU) to shuffle
four copies of all six tool orders then all 24 tree permutations.
Each tool runs all four trees in sequence per round. Report 8 MiB
divided by median seconds including startup and output capture,
then median paired elapsed changes from A. Positive means slower.

| CPU-mode | Tool | A MiB/s | B | C | D | A→B | A→C | A→D |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| 9-Rc | gg | 1151.4 | 1285.8 | 1385.6 | 1405.0 | -9.53% | -16.85% | -17.71% |
| 9-Rc | rg | 1064.9 | 1077.8 | 1092.9 | 1061.1 | -1.16% | -0.91% | 1.27% |
| 9-Rc | GNU grep | 1031.1 | 1010.4 | 1026.8 | 1017.9 | 0.72% | 0.85% | 0.48% |
| 9-Fc | gg | 549.5 | 545.6 | 553.7 | 555.4 | -0.94% | -0.39% | -1.20% |
| 9-Fc | rg | 1991.3 | 2015.8 | 1963.3 | 1997.6 | -1.02% | 2.64% | 0.22% |
| 9-Fc | GNU grep | 1582.1 | 1563.3 | 1592.1 | 1542.9 | 1.40% | -0.62% | 1.03% |
| 9-Pc | gg | 217.8 | 219.0 | 219.7 | 218.9 | -0.25% | -0.48% | -0.07% |
| 9-Pc | rg | 1012.6 | 978.1 | 988.6 | 986.0 | 3.09% | 0.79% | 2.93% |
| 9-Pc | GNU grep | 1254.0 | 1223.1 | 1231.0 | 1247.6 | 1.06% | 1.41% | -1.33% |
| 9-R | gg | 1094.5 | 1222.0 | 1285.3 | 1367.0 | -8.86% | -15.71% | -16.28% |
| 9-R | rg | 1048.4 | 1063.0 | 1055.0 | 1044.7 | -1.02% | 1.06% | -1.60% |
| 9-R | GNU grep | 992.7 | 987.2 | 1000.1 | 997.3 | 0.58% | -1.02% | 0.35% |
| 9-F | gg | 594.0 | 591.9 | 585.0 | 588.6 | 1.21% | 2.49% | 2.51% |
| 9-F | rg | 2000.4 | 2001.0 | 1983.0 | 1969.1 | 0.11% | -1.48% | 2.01% |
| 9-F | GNU grep | 1561.3 | 1562.6 | 1576.9 | 1549.1 | -1.53% | -1.04% | 1.28% |
| 9-P | gg | 216.1 | 212.8 | 215.8 | 216.4 | 1.02% | 0.08% | 0.22% |
| 9-P | rg | 966.7 | 969.7 | 948.4 | 966.5 | -1.67% | -0.45% | 0.52% |
| 9-P | GNU grep | 1156.8 | 1183.3 | 1190.3 | 1186.4 | -1.49% | -3.38% | -2.24% |
| 9-RC | gg | 1104.4 | 1102.2 | 1114.7 | 1131.5 | 0.23% | -1.65% | -1.20% |
| 9-RC | rg | 1031.1 | 1037.7 | 1035.8 | 1031.6 | -0.05% | -0.12% | 0.52% |
| 9-RC | GNU grep | 966.3 | 973.3 | 974.0 | 942.4 | -0.07% | 0.33% | 2.08% |
| 9-FC | gg | 506.6 | 511.6 | 511.1 | 510.8 | -1.22% | 0.37% | 0.95% |
| 9-FC | rg | 1780.9 | 1748.5 | 1784.6 | 1759.8 | 0.85% | -0.05% | 2.10% |
| 9-FC | GNU grep | 1454.5 | 1429.3 | 1450.4 | 1429.5 | 1.01% | 1.12% | 0.77% |
| 9-PC | gg | 209.4 | 210.6 | 208.5 | 212.5 | -0.11% | 0.80% | -0.66% |
| 9-PC | rg | 898.2 | 904.2 | 899.5 | 911.0 | -0.94% | -0.03% | 0.37% |
| 9-PC | GNU grep | 1061.4 | 1079.7 | 1080.5 | 1076.0 | 1.48% | -1.85% | -0.71% |
| 10-Rc | gg | 1135.5 | 1243.1 | 1361.0 | 1432.9 | -11.04% | -17.79% | -20.38% |
| 10-Rc | rg | 1085.9 | 1110.0 | 1082.3 | 1091.4 | -2.01% | 0.58% | -3.48% |
| 10-Rc | GNU grep | 1031.3 | 1018.4 | 1030.6 | 1027.4 | 1.10% | 1.71% | 0.36% |
| 10-Fc | gg | 559.8 | 562.4 | 561.1 | 563.8 | -0.07% | -0.42% | -0.49% |
| 10-Fc | rg | 2007.3 | 2077.0 | 2020.5 | 1920.4 | 0.55% | 1.28% | 1.17% |
| 10-Fc | GNU grep | 1628.2 | 1610.8 | 1656.2 | 1618.3 | 1.21% | -1.39% | -0.75% |
| 10-Pc | gg | 223.7 | 223.2 | 224.2 | 220.8 | 0.87% | 0.74% | -0.26% |
| 10-Pc | rg | 1020.3 | 1020.5 | 998.2 | 1030.3 | -0.29% | 0.01% | 0.13% |
| 10-Pc | GNU grep | 1223.4 | 1269.8 | 1250.5 | 1257.7 | -0.33% | -0.91% | -2.84% |
| 10-R | gg | 1176.4 | 1316.3 | 1372.9 | 1433.4 | -9.99% | -14.67% | -18.06% |
| 10-R | rg | 1107.1 | 1089.2 | 1076.4 | 1096.7 | 1.81% | 0.68% | 1.83% |
| 10-R | GNU grep | 1033.5 | 1040.4 | 1032.7 | 1025.0 | -0.45% | -0.74% | 0.71% |
| 10-F | gg | 560.7 | 554.7 | 561.6 | 563.7 | 1.04% | -0.66% | 0.28% |
| 10-F | rg | 1844.4 | 1835.8 | 1860.3 | 1857.4 | -0.12% | -0.17% | 2.97% |
| 10-F | GNU grep | 1476.9 | 1493.9 | 1514.2 | 1519.7 | -1.29% | -0.73% | -1.50% |
| 10-P | gg | 224.7 | 224.9 | 223.1 | 222.4 | 0.02% | 0.06% | -0.26% |
| 10-P | rg | 1029.3 | 1001.5 | 1013.4 | 1011.2 | 2.03% | 1.24% | -0.02% |
| 10-P | GNU grep | 1254.4 | 1256.6 | 1262.9 | 1234.2 | -1.16% | -0.91% | -0.70% |
| 10-RC | gg | 966.4 | 994.0 | 991.3 | 950.3 | -0.23% | -1.30% | 0.36% |
| 10-RC | rg | 965.0 | 971.7 | 965.3 | 941.9 | 0.02% | 1.14% | -0.24% |
| 10-RC | GNU grep | 915.4 | 939.6 | 912.2 | 943.3 | -0.45% | 0.33% | -1.51% |
| 10-FC | gg | 503.4 | 497.2 | 499.0 | 502.9 | 0.46% | -0.14% | 0.70% |
| 10-FC | rg | 1727.0 | 1734.5 | 1733.5 | 1703.0 | -0.47% | -0.17% | 0.58% |
| 10-FC | GNU grep | 1418.1 | 1410.0 | 1418.9 | 1398.4 | -1.88% | 1.23% | 1.75% |
| 10-PC | gg | 207.5 | 206.1 | 206.0 | 204.9 | 1.06% | 1.09% | 0.26% |
| 10-PC | rg | 890.8 | 886.0 | 860.8 | 859.4 | -0.19% | 2.77% | 0.80% |
| 10-PC | GNU grep | 1026.7 | 1043.4 | 1030.8 | 1064.7 | -1.44% | -1.76% | -2.26% |

gg throughput for layouts A and D, one # per 50 MiB/s.

```text
9-Rc A    #######################         1151.4
9-Rc D    ############################    1405.0
9-Fc A    ###########                      549.5
9-Fc D    ###########                      555.4
9-Pc A    ####                             217.8
9-Pc D    ####                             218.9
9-R A     ######################          1094.5
9-R D     ###########################     1367.0
9-F A     ############                     594.0
9-F D     ############                     588.6
9-P A     ####                             216.1
9-P D     ####                             216.4
9-RC A    ######################          1104.4
9-RC D    #######################         1131.5
9-FC A    ##########                       506.6
9-FC D    ##########                       510.8
9-PC A    ####                             209.4
9-PC D    ####                             212.5
10-Rc A   #######################         1135.5
10-Rc D   #############################   1432.9
10-Fc A   ###########                      559.8
10-Fc D   ###########                      563.8
10-Pc A   ####                             223.7
10-Pc D   ####                             220.8
10-R A    ########################        1176.4
10-R D    #############################   1433.4
10-F A    ###########                      560.7
10-F D    ###########                      563.7
10-P A    ####                             224.7
10-P D    ####                             222.4
10-RC A   ###################              966.4
10-RC D   ###################              950.3
10-FC A   ##########                       503.4
10-FC D   ##########                       502.9
10-PC A   ####                             207.5
10-PC D   ####                             204.9
```

All 5184 timed launches passed. From A to D, gg elapsed time fell
17.71–20.38% for regex counts and 16.28–18.06% for full lines.
Regex context changed by −1.20% and +0.36%. Fixed and PCRE modes
stayed within 2.51% on the same comparison. For regex counts, gg
exceeded both references even in A. Fixed and PCRE counts still
lagged both. The largest sensitivity was in modes using the guarded
scan. This is an input distribution effect within one build. A future
trial could test whether a short burst of rejected pairs predicts
the cost of scanning the rest of the chunk. Keep the eight-pair
limit and include sustained collisions as a regression control.

## Switching byte positions after four false pairs on 237318f (rejected)

Use the same four 16-file trees as the distribution measurements.
In a private launcher build, change the pair test after the fourth
rejected ending within a scan. For `needle|target-[0-9][0-9]`
switch from `e` four positions before the ending to `n` or `g`
five positions before it. Start from the next unchecked ending.
Keep full verification, the total eight-rejection budget per chunk,
overlap-safe fallback and both published PCRE helpers. The alternate
pair applies until this search returns. Each new line search starts
with the original pair and the remaining budget.

Compare regex counts and full lines on A through D. Include fixed,
context and PCRE controls on A and D. Add 4 MiB single-file cases
of 65536 rows in the same format, initially all `target-4x`.

* Burst replaces rows 16 through 23 with `e---0`.
* Sustained replaces all rows from 16 onward with `ne---0`, a
  false positive for both pair tests.
* Late uses `ne---0` on each 8192nd row, ending at EOF.
* Dense uses `target-42` on every fourth row starting at index 16.

Check exact stdout, empty stderr and exit status against the
fixture oracle with rg and GNU grep. Burst, sustained and late
exit 1, all others exit 0. Warm both builds per CPU and case, then
shuffle 12 copies of both build orders with Random(9900 + CPU +
zero-based case index per CPU in table order). Report MiB/s from
median times through output capture, wins out of 24 and median
paired elapsed changes. Positive means slower.

| CPU-input-mode | Published | Trial | Wins | Change |
|---|---:|---:|---:|---:|
| 9-A16-Rc | 1148.0 | 1436.8 | 23 | -20.49% |
| 9-B16-Rc | 1274.3 | 1416.2 | 21 | -9.16% |
| 9-C16-Rc | 1327.0 | 1395.9 | 21 | -4.86% |
| 9-D16-Rc | 1558.0 | 1606.4 | 14 | -2.27% |
| 9-A16-Fc | 596.4 | 592.4 | 11 | 0.25% |
| 9-D16-Fc | 603.8 | 608.4 | 13 | -0.48% |
| 9-A16-Pc | 219.3 | 221.2 | 12 | 0.11% |
| 9-D16-Pc | 220.4 | 222.0 | 12 | -0.16% |
| 9-A16-R | 1201.8 | 1535.7 | 24 | -22.28% |
| 9-B16-R | 1365.8 | 1565.8 | 24 | -13.28% |
| 9-C16-R | 1509.4 | 1584.1 | 22 | -4.72% |
| 9-D16-R | 1601.2 | 1636.2 | 17 | -2.94% |
| 9-A16-F | 618.6 | 616.2 | 13 | -0.19% |
| 9-D16-F | 639.5 | 643.6 | 15 | -0.25% |
| 9-A16-P | 224.9 | 224.3 | 7 | 0.75% |
| 9-D16-P | 220.7 | 221.7 | 12 | -0.17% |
| 9-A16-RC | 1253.7 | 1136.1 | 1 | 10.24% |
| 9-D16-RC | 1240.3 | 1126.9 | 1 | 10.09% |
| 9-A16-FC | 535.6 | 538.0 | 15 | -0.49% |
| 9-D16-FC | 525.8 | 524.1 | 11 | 0.25% |
| 9-A16-PC | 207.8 | 206.5 | 11 | 0.74% |
| 9-D16-PC | 216.5 | 219.4 | 14 | -0.30% |
| 9-burst-R | 1083.0 | 1132.3 | 22 | -5.25% |
| 9-sustained-R | 1000.9 | 1036.5 | 12 | 0.77% |
| 9-dense-Rc | 951.4 | 885.4 | 3 | 9.44% |
| 9-dense-RC | 403.6 | 402.7 | 11 | 0.91% |
| 9-late-R | 1110.5 | 1085.4 | 10 | 1.33% |
| 10-A16-Rc | 1257.9 | 1647.4 | 24 | -23.94% |
| 10-B16-Rc | 1309.1 | 1462.5 | 21 | -9.71% |
| 10-C16-Rc | 1486.4 | 1583.6 | 22 | -6.87% |
| 10-D16-Rc | 1562.1 | 1571.2 | 19 | -3.85% |
| 10-A16-Fc | 598.8 | 600.5 | 13 | -0.51% |
| 10-D16-Fc | 562.7 | 551.6 | 12 | 0.29% |
| 10-A16-Pc | 222.5 | 221.6 | 10 | 0.62% |
| 10-D16-Pc | 216.1 | 216.6 | 11 | 0.18% |
| 10-A16-R | 1350.7 | 1732.1 | 24 | -22.64% |
| 10-B16-R | 1536.1 | 1740.2 | 24 | -12.18% |
| 10-C16-R | 1666.1 | 1783.7 | 24 | -6.91% |
| 10-D16-R | 1602.5 | 1634.6 | 17 | -2.30% |
| 10-A16-F | 633.2 | 641.6 | 15 | -1.04% |
| 10-D16-F | 654.1 | 659.5 | 19 | -1.05% |
| 10-A16-P | 228.6 | 225.1 | 8 | 0.83% |
| 10-D16-P | 222.1 | 223.9 | 13 | -0.13% |
| 10-A16-RC | 1153.1 | 1059.7 | 2 | 8.53% |
| 10-D16-RC | 1158.5 | 1051.5 | 1 | 9.84% |
| 10-A16-FC | 551.5 | 553.5 | 13 | -0.25% |
| 10-D16-FC | 549.0 | 551.9 | 10 | 0.53% |
| 10-A16-PC | 224.5 | 224.6 | 12 | 0.03% |
| 10-D16-PC | 225.7 | 226.3 | 12 | 0.06% |
| 10-burst-R | 994.5 | 1078.9 | 20 | -7.51% |
| 10-sustained-R | 1207.3 | 1252.7 | 18 | -2.98% |
| 10-dense-Rc | 1069.5 | 1006.3 | 3 | 7.90% |
| 10-dense-RC | 387.6 | 387.8 | 12 | 0.24% |
| 10-late-R | 1097.8 | 1092.7 | 12 | 0.83% |

Throughput for layout A and dense regex counts in MiB/s,
one # per 50 MiB/s.

```text
9-A16-Rc base       #######################               1148.0
9-A16-Rc trial      #############################         1436.8
9-A16-R base        ########################              1201.8
9-A16-R trial       ###############################       1535.7
9-A16-RC base       #########################             1253.7
9-A16-RC trial      #######################               1136.1
9-dense-Rc base     ###################                    951.4
9-dense-Rc trial    ##################                     885.4
10-A16-Rc base      #########################             1257.9
10-A16-Rc trial     #################################     1647.4
10-A16-R base       ###########################           1350.7
10-A16-R trial      ###################################   1732.1
10-A16-RC base      #######################               1153.1
10-A16-RC trial     #####################                 1059.7
10-dense-Rc base    #####################                 1069.5
10-dense-Rc trial   ####################                  1006.3
```

All 2592 timed launches passed byte and exit-status checks. Both
builds also passed 72 CLI checks around the rejection thresholds
and 96 checks with overlapping numeric endings, including EOF
without LF. The latter use `needle|tareet-[0-9][0-9]` and three
equivalent digit spellings. The first digit of `tareet-42` can
itself trigger a rejection before the second digit completes a hit.

A16 count time fell 20.49–23.94% and full-line time fell
22.28–22.64%. But dense regex counts lost 42 of 48 pairs and
took 7.90–9.44% longer. Recursive regex context on A and D lost
91 of 96 pairs and took 8.53–10.24% longer. The context path
does not use the modified pair test directly, so these results
do not isolate a cause. Reject this build under the cross-mode
regression gate. The existing internal repeated-e test also expects
fallback after eight original-pair hits, which switching positions
would change. Leave the original scanner and its tests intact.

## Branch order at the fallback threshold on 7d56671

Use two new 8 MiB trees with the preceding 16-file layout. Fill
each file with 8192 rows of `target-4x` padded to 63 bytes plus LF.
Replace zero-based rows 16 through 22 with `e---0`. Row 23 holds
`e--0-` in A and `e---0` in B, keeping byte frequencies identical.
Starting at row 32, replace every 16th row with alternating `needle`
and `target-42`, starting with `needle`. Both trees contain 510
matches per file. The first KiB satisfies the numeric prefix guard.

* A (seven false pairs) `f1f89d3bc81797a4d7287891d8c3f1d83acd13b5bd82f071da74fb953646a875`
* B (eight false pairs) `1e5e5863e75487b5a756a68117f53094c8df7a60463ef8432d0ab3392e15449a`

Use the same recursive flags and C locale as above. Forward (+)
uses `needle|target-[0-9][0-9]` for R and P and
`-F -e needle -e target-42` for F. Reverse (−) swaps the two
alternatives or the two fixed arguments. The branches are disjoint
and the selected records are identical. Only the forward default
regex meets the trailing digit-class requirement of
`prepare_regex_chunk_candidate_scan`. The reversed regex also
changes alternative order in the underlying matcher. The comparison therefore captures
both effects.

Lowercase c adds `-c` and uppercase C adds `-C1`. Require status 0,
empty stderr and the oracle bytes for every timed search (64 bytes
for counts, 522240 for lines and 1591197 for context). Also verify
exit 1 and empty streams for a single miss in both orders for lines
and context. Warm every configuration once on each CPU. For each
mode shuffle four copies of all six tool orders then all permutations
of A+, A−, B+, B− with Random(10000 + CPU). Each tool runs the four
cases consecutively. Report 8 MiB divided by median elapsed seconds
including startup and capture over 24 rounds. The last columns show
median paired elapsed changes for reversing each tree's pattern order
and for adding the eighth false pair with each order. Positive means
slower.

| CPU-mode | Tool | A+ MiB/s | A− | B+ | B− | Reverse A | Reverse B | Eighth + | Eighth − |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 9-Rc | gg | 1481.5 | 1147.5 | 1115.2 | 1171.7 | 32.72% | -0.43% | 33.57% | 0.46% |
| 9-Rc | rg | 1064.5 | 1072.7 | 1017.2 | 1018.3 | -0.17% | 2.02% | -0.78% | -0.24% |
| 9-Rc | GNU grep | 1057.7 | 1062.0 | 1053.6 | 1050.8 | -1.09% | -0.44% | 0.07% | 0.24% |
| 9-Fc | gg | 541.5 | 528.7 | 540.8 | 534.2 | 1.58% | -0.88% | -1.13% | -0.04% |
| 9-Fc | rg | 1815.2 | 1726.1 | 1685.6 | 1731.7 | -0.91% | 0.32% | 1.49% | -3.13% |
| 9-Fc | GNU grep | 1521.5 | 1491.7 | 1520.3 | 1535.7 | -1.08% | -1.31% | 0.42% | -0.59% |
| 9-Pc | gg | 215.5 | 219.1 | 215.7 | 218.6 | -1.03% | 0.78% | 0.31% | -0.35% |
| 9-Pc | rg | 936.5 | 929.4 | 927.9 | 912.3 | 0.58% | 0.52% | 1.69% | 1.88% |
| 9-Pc | GNU grep | 1160.8 | 1141.8 | 1170.2 | 1163.4 | 2.68% | 0.61% | -1.04% | -1.40% |
| 9-R | gg | 1228.4 | 970.7 | 941.2 | 944.5 | 24.12% | -0.05% | 26.30% | 2.37% |
| 9-R | rg | 841.3 | 843.2 | 838.6 | 834.3 | -0.89% | -0.47% | -1.10% | 1.61% |
| 9-R | GNU grep | 834.8 | 813.0 | 823.0 | 843.2 | -1.04% | -1.92% | -0.88% | -1.94% |
| 9-F | gg | 572.2 | 570.2 | 576.6 | 574.9 | 0.52% | -0.46% | 0.53% | -1.01% |
| 9-F | rg | 1495.1 | 1513.7 | 1481.9 | 1484.8 | -0.22% | 1.38% | -1.15% | 0.46% |
| 9-F | GNU grep | 1249.4 | 1303.9 | 1281.9 | 1284.0 | -1.56% | -0.36% | -0.58% | 0.75% |
| 9-P | gg | 209.1 | 213.0 | 209.3 | 213.8 | -1.03% | -1.48% | 0.46% | -0.35% |
| 9-P | rg | 860.4 | 855.1 | 865.0 | 879.5 | 1.25% | -0.36% | 0.11% | -0.78% |
| 9-P | GNU grep | 1024.6 | 1018.2 | 1019.3 | 1023.1 | -0.86% | 1.46% | -1.75% | 0.35% |
| 9-RC | gg | 786.7 | 802.7 | 756.0 | 793.7 | 0.08% | -1.32% | 2.59% | 1.01% |
| 9-RC | rg | 695.8 | 690.3 | 694.2 | 702.8 | -0.75% | -1.47% | -0.04% | -1.97% |
| 9-RC | GNU grep | 661.7 | 660.3 | 667.6 | 684.9 | 0.05% | -1.05% | -0.33% | -1.38% |
| 9-FC | gg | 467.3 | 473.5 | 482.2 | 478.2 | 0.67% | 0.83% | -0.39% | 0.43% |
| 9-FC | rg | 1065.7 | 1058.8 | 1047.5 | 1052.5 | 0.83% | 0.04% | -1.25% | 1.39% |
| 9-FC | GNU grep | 924.6 | 895.3 | 905.2 | 912.7 | -0.39% | -0.64% | 0.60% | 1.04% |
| 9-PC | gg | 198.9 | 202.3 | 197.9 | 202.8 | 0.29% | -2.08% | 0.26% | -0.48% |
| 9-PC | rg | 665.5 | 679.8 | 680.1 | 675.3 | 0.01% | -0.31% | -0.83% | -0.04% |
| 9-PC | GNU grep | 743.2 | 738.4 | 743.1 | 735.5 | -0.76% | 1.09% | -1.71% | 0.88% |
| 10-Rc | gg | 1493.6 | 1137.3 | 1128.5 | 1137.4 | 30.21% | 1.70% | 30.88% | 2.19% |
| 10-Rc | rg | 1049.1 | 1067.9 | 1027.9 | 1060.5 | -0.86% | -0.12% | -0.93% | -0.56% |
| 10-Rc | GNU grep | 1046.1 | 1042.1 | 1063.2 | 1018.9 | 1.01% | 1.69% | -1.50% | 0.51% |
| 10-Fc | gg | 536.1 | 542.2 | 525.2 | 529.0 | -2.55% | -3.09% | 0.48% | -0.50% |
| 10-Fc | rg | 1736.7 | 1806.2 | 1793.3 | 1783.8 | -1.25% | 1.10% | -6.00% | -1.86% |
| 10-Fc | GNU grep | 1463.0 | 1553.7 | 1512.2 | 1602.0 | -6.76% | -3.94% | -3.98% | 1.47% |
| 10-Pc | gg | 226.5 | 229.5 | 226.5 | 229.7 | -2.26% | -0.88% | -0.49% | -0.16% |
| 10-Pc | rg | 1032.5 | 1024.6 | 1030.0 | 1041.2 | 0.11% | -0.12% | -0.12% | -1.55% |
| 10-Pc | GNU grep | 1261.6 | 1249.3 | 1259.0 | 1269.2 | 1.24% | 0.55% | -0.23% | -0.56% |
| 10-R | gg | 1474.7 | 1123.6 | 1133.2 | 1147.2 | 28.09% | -1.35% | 27.80% | -0.66% |
| 10-R | rg | 964.9 | 970.1 | 968.3 | 963.9 | -0.73% | 1.57% | -1.04% | 0.51% |
| 10-R | GNU grep | 923.7 | 930.9 | 923.5 | 920.5 | 0.05% | -1.20% | 0.44% | -0.78% |
| 10-F | gg | 575.1 | 567.9 | 574.3 | 567.5 | -0.41% | -0.12% | -0.03% | 1.40% |
| 10-F | rg | 1528.8 | 1498.7 | 1504.3 | 1538.1 | 0.24% | -2.83% | 0.92% | -0.12% |
| 10-F | GNU grep | 1252.3 | 1236.3 | 1255.1 | 1287.9 | -0.27% | -1.68% | 0.38% | -1.28% |
| 10-P | gg | 215.6 | 218.3 | 215.2 | 219.3 | -0.69% | -1.76% | 0.47% | 0.39% |
| 10-P | rg | 919.3 | 913.9 | 906.7 | 902.7 | -0.73% | -0.35% | 0.15% | 1.01% |
| 10-P | GNU grep | 1045.3 | 1062.1 | 1075.0 | 1079.0 | 0.53% | -0.82% | 0.21% | -0.37% |
| 10-RC | gg | 883.5 | 874.7 | 867.4 | 892.3 | 2.58% | -2.38% | 1.38% | -0.50% |
| 10-RC | rg | 749.7 | 737.0 | 746.4 | 744.6 | -1.14% | -0.30% | 0.60% | 0.11% |
| 10-RC | GNU grep | 704.1 | 719.7 | 713.5 | 720.0 | -0.13% | 0.56% | -0.10% | -0.34% |
| 10-FC | gg | 495.8 | 495.1 | 493.1 | 498.8 | -0.40% | -0.28% | 0.32% | -0.12% |
| 10-FC | rg | 1112.7 | 1079.4 | 1100.6 | 1105.7 | 1.46% | 0.67% | -0.32% | -0.22% |
| 10-FC | GNU grep | 950.3 | 962.6 | 960.2 | 963.7 | -1.05% | -0.20% | -0.95% | -0.54% |
| 10-PC | gg | 203.6 | 204.0 | 203.7 | 205.3 | -0.52% | -1.43% | 0.02% | -0.80% |
| 10-PC | rg | 689.5 | 700.1 | 694.0 | 680.4 | -0.61% | 1.55% | -0.84% | 0.60% |
| 10-PC | GNU grep | 764.3 | 752.5 | 756.9 | 755.6 | 1.81% | -0.70% | 0.91% | 0.45% |

gg count throughput in MiB/s, one # per 50.

```text
9-Rc A+    ##############################   1481.5
9-Rc A-    #######################          1147.5
9-Rc B+    ######################           1115.2
9-Rc B-    #######################          1171.7
9-Fc A+    ###########                       541.5
9-Fc A-    ###########                       528.7
9-Fc B+    ###########                       540.8
9-Fc B-    ###########                       534.2
9-Pc A+    ####                              215.5
9-Pc A-    ####                              219.1
9-Pc B+    ####                              215.7
9-Pc B-    ####                              218.6
10-Rc A+   ##############################   1493.6
10-Rc A-   #######################          1137.3
10-Rc B+   #######################          1128.5
10-Rc B-   #######################          1137.4
10-Fc A+   ###########                       536.1
10-Fc A-   ###########                       542.2
10-Fc B+   ###########                       525.2
10-Fc B-   ###########                       529.0
10-Pc A+   #####                             226.5
10-Pc A-   #####                             229.5
10-Pc B+   #####                             226.5
10-Pc B-   #####                             229.7
```

All 5184 timed launches passed. The eighth false pair increased
forward gg regex count time by 30.88–33.57% and full-line time by
26.30–27.80%. Reversed count time increased only 0.46–2.19%.
With seven false pairs, reversing the regex increased count time
30.21–32.72%. With eight, the difference was −0.43% to +1.70%.

Reversing fixed patterns changed gg count time by −3.09% to +1.58%.
Across all four cases gg sustained 525–542 MiB/s against 1686–1815
for rg and 1463–1602 for GNU grep. Branch order alone cannot explain
the fixed count gap. Keep the earlier numeric-first trial
rejected because of its context regression. The eight-pair budget
is unchanged. These are measurements of one build only.

## Cost of nonmatching records on e2810a3

Keep the preceding 16-file layout, seven or eight false pairs per
file and forward patterns. Move the hits to slots 32, 96, …, 8160
(128 per file, alternating `needle` and `target-42`). Each slot
is still 64 bytes. In B and D replace LF with a space except at
indices 30, 31, 32, 33 and 63 modulo 64. This joins only unprinted
records. Both layouts have identical payload offsets, printed
bytes, file sizes and first-KiB prefix counts.

| Tree | False pairs per file | Lines per file | Concatenated SHA-256 |
|---|---:|---:|---|
| A | 7 | 8192 | `3c37aaeabc519f22efc2becc0c87ab741786e9ee4b7a492310802911c3126e3c` |
| B | 7 | 640 | `2b36848b0e3b63c98edf3ceec422a45ddb2ef40608fde58b51652dc49c98d734` |
| C | 8 | 8192 | `ff4c139dde4bcab088cdfba298370109662a07e5d4b0fc05f6f2fff6c94f568e` |
| D | 8 | 640 | `203a115c06216c3fdf442e3c5063283c614452c22b8c2239a5daf9e4b49a64ca` |

Use the preceding forward R, F and P commands with the same count
(c), full-line and context (C) flags, CPU pins and C locale. Require
empty stderr, exit 0 and exact output for every timed invocation.
Expect 64 bytes for counts (16 copies of `128\n`), 131072 for full
lines and 399357 for context. Check a separate miss for status 1
and empty streams in line and context modes. Warm each case once
per CPU. Shuffle four copies of all six tool orders then all 24
tree permutations with Random(10100 + CPU). Each tool searches all
four trees per round. Rates are 8 MiB divided by median seconds
through output capture. The final columns give median paired time
changes for joining lines at seven and eight pairs, then adding
the eighth pair on short and joined inputs. Positive means slower.

| CPU-mode | Tool | A MiB/s | B | C | D | Join 7 | Join 8 | Eighth short | Eighth joined |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 9-Rc | gg | 1558.8 | 1583.9 | 1202.9 | 1207.8 | -3.30% | 0.07% | 29.67% | 32.95% |
| 9-Rc | rg | 1143.3 | 1120.9 | 1111.1 | 1118.1 | 1.70% | -0.49% | 2.36% | 0.84% |
| 9-Rc | GNU grep | 1060.0 | 1247.8 | 1056.7 | 1249.2 | -14.86% | -14.98% | 0.47% | -0.62% |
| 9-Fc | gg | 615.4 | 1105.2 | 609.5 | 1110.7 | -46.11% | -45.34% | 0.44% | 2.57% |
| 9-Fc | rg | 2231.1 | 2225.5 | 2182.2 | 2209.2 | -0.66% | 0.22% | 1.23% | 0.24% |
| 9-Fc | GNU grep | 1736.5 | 1759.6 | 1716.0 | 1748.7 | -0.53% | -1.33% | 0.50% | -0.56% |
| 9-Pc | gg | 231.5 | 307.5 | 231.3 | 307.6 | -24.43% | -25.24% | 0.45% | -0.60% |
| 9-Pc | rg | 1074.9 | 1835.1 | 1064.5 | 1765.0 | -41.65% | -40.92% | 0.59% | 1.18% |
| 9-Pc | GNU grep | 1307.9 | 2332.4 | 1305.9 | 2330.4 | -44.58% | -44.57% | -0.04% | -1.94% |
| 9-R | gg | 1569.9 | 1618.1 | 1235.0 | 1252.9 | 0.14% | 0.00% | 29.04% | 30.07% |
| 9-R | rg | 1117.8 | 1125.2 | 1117.4 | 1122.7 | 0.03% | -0.53% | -0.49% | 0.40% |
| 9-R | GNU grep | 1060.2 | 1219.5 | 1049.0 | 1237.5 | -14.19% | -15.55% | 0.84% | -0.47% |
| 9-F | gg | 607.4 | 1024.5 | 605.3 | 1027.2 | -42.03% | -42.00% | 0.02% | 1.21% |
| 9-F | rg | 1871.7 | 1971.3 | 1867.1 | 1882.7 | -2.04% | -2.73% | 1.51% | 3.54% |
| 9-F | GNU grep | 1574.0 | 1549.7 | 1528.6 | 1548.2 | 1.20% | -0.27% | 2.60% | -0.93% |
| 9-P | gg | 216.8 | 286.6 | 214.9 | 287.9 | -24.98% | -24.58% | 0.17% | 1.41% |
| 9-P | rg | 969.0 | 1584.6 | 969.4 | 1552.4 | -39.21% | -37.28% | 0.09% | 6.80% |
| 9-P | GNU grep | 1177.8 | 1996.4 | 1164.1 | 1969.5 | -40.10% | -40.62% | 3.04% | 1.75% |
| 9-RC | gg | 1054.8 | 1021.5 | 1068.7 | 1013.9 | 1.21% | 5.22% | -1.04% | 0.62% |
| 9-RC | rg | 977.6 | 980.2 | 980.0 | 956.6 | 0.42% | 1.61% | 0.02% | 0.50% |
| 9-RC | GNU grep | 902.6 | 1042.0 | 912.1 | 1041.9 | -12.98% | -11.61% | -0.10% | -0.64% |
| 9-FC | gg | 531.8 | 997.4 | 532.0 | 992.2 | -47.09% | -46.35% | -0.41% | 1.10% |
| 9-FC | rg | 1686.4 | 1725.6 | 1712.8 | 1683.3 | -2.71% | 3.32% | -1.54% | 2.22% |
| 9-FC | GNU grep | 1397.6 | 1392.7 | 1361.2 | 1385.3 | 0.70% | -0.85% | 0.80% | -0.86% |
| 9-PC | gg | 215.5 | 284.4 | 212.9 | 288.1 | -24.76% | -25.73% | 0.80% | -0.16% |
| 9-PC | rg | 901.2 | 1424.2 | 907.3 | 1424.9 | -37.63% | -37.23% | -0.16% | -0.74% |
| 9-PC | GNU grep | 1072.6 | 1721.9 | 1082.3 | 1677.3 | -37.24% | -36.95% | -0.57% | 0.68% |
| 10-Rc | gg | 1597.0 | 1589.0 | 1252.9 | 1225.6 | -0.43% | 1.93% | 29.62% | 31.36% |
| 10-Rc | rg | 1141.7 | 1137.0 | 1108.1 | 1142.9 | 0.69% | -1.03% | 0.08% | -0.55% |
| 10-Rc | GNU grep | 1063.1 | 1269.9 | 1072.0 | 1249.4 | -15.36% | -15.05% | 0.32% | 0.76% |
| 10-Fc | gg | 612.1 | 1144.1 | 615.2 | 1105.6 | -45.59% | -45.17% | -0.20% | 0.78% |
| 10-Fc | rg | 2219.0 | 2229.3 | 2177.5 | 2204.3 | -0.07% | -0.36% | -1.28% | 0.04% |
| 10-Fc | GNU grep | 1760.1 | 1759.5 | 1753.1 | 1749.2 | -0.94% | 0.50% | -0.41% | 0.55% |
| 10-Pc | gg | 228.5 | 305.0 | 229.9 | 304.4 | -24.45% | -24.19% | -0.17% | -0.88% |
| 10-Pc | rg | 1047.7 | 1782.8 | 1052.8 | 1773.5 | -40.66% | -40.74% | 0.20% | -0.94% |
| 10-Pc | GNU grep | 1295.6 | 2338.1 | 1299.7 | 2317.9 | -44.87% | -44.19% | 0.92% | 0.44% |
| 10-R | gg | 1624.3 | 1625.3 | 1246.1 | 1243.5 | -1.01% | 0.04% | 29.55% | 30.04% |
| 10-R | rg | 1147.4 | 1143.5 | 1131.0 | 1131.7 | -0.14% | -0.32% | -0.24% | 1.08% |
| 10-R | GNU grep | 1057.5 | 1240.6 | 1058.6 | 1235.0 | -15.10% | -14.30% | -0.32% | 0.78% |
| 10-F | gg | 634.4 | 1096.2 | 638.8 | 1100.4 | -42.41% | -41.76% | -0.08% | 0.46% |
| 10-F | rg | 2026.5 | 2003.6 | 2017.0 | 2009.5 | 1.20% | 0.36% | 0.72% | 0.76% |
| 10-F | GNU grep | 1617.0 | 1629.5 | 1622.3 | 1613.6 | -1.36% | -0.34% | -0.45% | 0.52% |
| 10-P | gg | 226.6 | 297.9 | 225.5 | 299.3 | -24.53% | -24.49% | -0.53% | -0.18% |
| 10-P | rg | 1018.9 | 1673.5 | 1011.5 | 1653.1 | -39.03% | -39.39% | 0.41% | -1.61% |
| 10-P | GNU grep | 1228.7 | 2165.1 | 1227.1 | 2102.7 | -43.24% | -41.86% | -1.01% | -0.03% |
| 10-RC | gg | 1122.6 | 1100.1 | 1117.7 | 1089.7 | 2.39% | 2.47% | -0.10% | 0.88% |
| 10-RC | rg | 1020.8 | 1018.2 | 1029.4 | 1029.7 | -0.17% | -1.18% | 0.59% | -0.56% |
| 10-RC | GNU grep | 948.7 | 1097.4 | 958.9 | 1096.7 | -13.82% | -13.22% | -1.24% | 0.52% |
| 10-FC | gg | 545.1 | 1019.8 | 543.5 | 989.8 | -47.06% | -44.63% | -0.27% | 2.02% |
| 10-FC | rg | 1684.1 | 1699.4 | 1701.7 | 1697.3 | -0.06% | 0.35% | 1.32% | 1.12% |
| 10-FC | GNU grep | 1405.6 | 1395.9 | 1397.0 | 1398.0 | -0.57% | -0.17% | 0.23% | 0.70% |
| 10-PC | gg | 221.9 | 298.9 | 222.2 | 297.5 | -25.61% | -25.37% | 0.07% | 0.06% |
| 10-PC | rg | 944.4 | 1474.8 | 934.0 | 1470.1 | -36.88% | -35.16% | -0.23% | 2.42% |
| 10-PC | GNU grep | 1121.7 | 1776.0 | 1114.8 | 1785.2 | -37.53% | -36.37% | -0.91% | 0.99% |

gg count throughput, one # per 50 MiB/s.

```text
9-Rc A     ###############################    1558.8
9-Rc B     ################################   1583.9
9-Rc C     ########################           1202.9
9-Rc D     ########################           1207.8
9-Fc A     ############                        615.4
9-Fc B     ######################             1105.2
9-Fc C     ############                        609.5
9-Fc D     ######################             1110.7
9-Pc A     #####                               231.5
9-Pc B     ######                              307.5
9-Pc C     #####                               231.3
9-Pc D     ######                              307.6
10-Rc A    ################################   1597.0
10-Rc B    ################################   1589.0
10-Rc C    #########################          1252.9
10-Rc D    #########################          1225.6
10-Fc A    ############                        612.1
10-Fc B    #######################            1144.1
10-Fc C    ############                        615.2
10-Fc D    ######################             1105.6
10-Pc A    #####                               228.5
10-Pc B    ######                              305.0
10-Pc C    #####                               229.9
10-Pc D    ######                              304.4
```

All 5184 timed launches passed. Joining unprinted lines cut gg
elapsed time by 45.17–46.11% for fixed counts and 24.19–25.24%
for PCRE counts. For fixed counts neither reference changed by
more than 1.33%. Default regex count time changed by −3.30% to
+1.93% when joining lines, but rose 29.62–32.95% with the eighth
false pair. The eight-pair budget and published code stayed fixed.

### Grouped fixed count samples

On CPU 9 pass the same tree argument 512 times to one gg fixed
count process, first directly and then with gprofng at 10 ms.
Check exit 0, empty stderr and exactly 8192 copies of `128\n`
after removing the profiler announcement. These separate profiles
are diagnostic only.

| Inclusive samples | A short | B joined |
|---|---:|---:|
| Total | 58 | 23 |
| process_line | 21 | 1 |
| regex_find_end | 20 | 14 |
| gs_scan_pair | 6 | 7 |

Inclusive stacks overlap and the sample counts are small. Two
fixed arguments use `append_pattern_set` and set `PatternSet`,
which excludes counts from `simple_search_fast_path`. The timings
and samples support investigating overhead per nonmatching record
in this path. They do not establish a speedup between builds.

## Two-literal fixed counts against 2ff48b2

Test a separate count path for two case-sensitive simple ASCII
literals of 2–64 bytes. On complete LF chunks without a carried
line, search for adjacent bytes from the two sets of penultimate
and final bytes. Verify either full suffix at each candidate end,
count at most once per line and skip to the next line on success.
Discard the partial count and replay the original chunk after eight
false candidates. Leave the existing guarded regex budget unchanged.
Build only the trial launcher and reuse identical PCRE helpers.

Reuse the four 8 MiB recursive trees above (same hashes and expected
output). F uses `-F -e needle -e target-42`, R uses
`needle|target-[0-9][0-9]` and P adds `-P`. Suffix c means `-c`,
C means `-C1`. Use `-j1 --no-mmap -I --no-filename` in the C locale.
The 4 MiB controls have 65536 space-padded 64-byte LF records.
Dense repeats `target-42 needle`. False1 repeats `noodle-42` and
miss1 repeats `target-4x`, both ending with one replacement record
containing `needle`.

Check the 28 workloads against rg, GNU grep (recursive, no filenames,
ERE for R) and the expected bytes. Require exit 0, exact stdout and
empty stderr on every timed run. Check status 1 separately for all
three pattern modes. Also compare 60 stdin cases with rg and test
20 fixed counts with 0, 1, 7, 8 or 9 false records before each probe.
On zero hits gg and rg emit nothing while GNU grep emits `0\n`.
All exit 1 in that case.

Warm each executable once per row. Shuffle 12 pairs in each order
with Python Random seeded by 10200 + CPU + zero-based workload index
in table order per CPU. Include launch and output capture. Rates use
median wall time in MiB/s. Wins count faster trials out of 24.
Positive median paired time changes mean slower trials.

| CPU-input-mode | Baseline | Trial | Wins | Time change |
|---|---:|---:|---:|---:|
| 9-A16-Fc | 466.3 | 1103.0 | 24 | -59.21% |
| 9-B16-Fc | 928.1 | 1376.2 | 22 | -32.25% |
| 9-C16-Fc | 453.4 | 1201.7 | 24 | -62.46% |
| 9-D16-Fc | 1042.8 | 1591.6 | 24 | -35.20% |
| 9-A16-Rc | 1625.9 | 1635.8 | 14 | -1.00% |
| 9-B16-Rc | 1548.6 | 1538.2 | 10 | 1.03% |
| 9-C16-Rc | 1175.3 | 1139.0 | 9 | 2.84% |
| 9-D16-Rc | 1214.2 | 1191.1 | 6 | 2.34% |
| 9-A16-Pc | 203.0 | 200.6 | 7 | 1.58% |
| 9-D16-Pc | 270.4 | 271.3 | 12 | 0.15% |
| 9-A16-R | 1292.0 | 1292.6 | 12 | -0.27% |
| 9-D16-R | 1065.7 | 1042.6 | 9 | 1.30% |
| 9-A16-F | 562.4 | 555.5 | 11 | 1.48% |
| 9-D16-F | 1020.9 | 965.9 | 3 | 3.25% |
| 9-A16-P | 200.1 | 203.1 | 11 | 0.61% |
| 9-D16-P | 274.6 | 273.4 | 10 | 0.49% |
| 9-A16-RC | 948.9 | 955.9 | 12 | 0.57% |
| 9-D16-RC | 945.4 | 920.6 | 10 | 0.79% |
| 9-A16-FC | 460.4 | 456.9 | 10 | 1.87% |
| 9-D16-FC | 835.8 | 820.2 | 13 | -0.18% |
| 9-A16-PC | 164.1 | 154.7 | 7 | 2.60% |
| 9-D16-PC | 239.2 | 244.0 | 14 | -0.80% |
| 9-dense-Fc | 364.0 | 610.6 | 24 | -40.68% |
| 9-dense-Rc | 662.0 | 631.7 | 8 | 2.27% |
| 9-dense-RC | 306.6 | 308.2 | 10 | 2.43% |
| 9-dense-PC | 103.0 | 103.2 | 12 | 0.92% |
| 9-false1-Fc | 450.3 | 455.9 | 11 | 1.51% |
| 9-miss1-Fc | 408.9 | 724.0 | 24 | -50.46% |
| 10-A16-Fc | 544.6 | 1466.9 | 24 | -63.16% |
| 10-B16-Fc | 930.3 | 1386.6 | 24 | -35.22% |
| 10-C16-Fc | 495.4 | 1273.6 | 24 | -62.46% |
| 10-D16-Fc | 870.1 | 1330.0 | 24 | -35.33% |
| 10-A16-Rc | 1309.2 | 1310.2 | 9 | 1.33% |
| 10-B16-Rc | 1367.0 | 1332.0 | 8 | 3.45% |
| 10-C16-Rc | 1025.0 | 1042.8 | 10 | 1.88% |
| 10-D16-Rc | 1125.8 | 1136.8 | 11 | 1.14% |
| 10-A16-Pc | 218.1 | 217.1 | 9 | 1.94% |
| 10-D16-Pc | 287.4 | 284.8 | 10 | 0.82% |
| 10-A16-R | 1478.6 | 1471.6 | 10 | 2.14% |
| 10-D16-R | 1139.5 | 1124.9 | 10 | 2.12% |
| 10-A16-F | 603.3 | 591.2 | 9 | 0.86% |
| 10-D16-F | 936.9 | 940.7 | 9 | 1.32% |
| 10-A16-P | 207.5 | 199.4 | 3 | 2.64% |
| 10-D16-P | 288.7 | 292.2 | 16 | -0.54% |
| 10-A16-RC | 1087.2 | 1083.7 | 12 | 0.21% |
| 10-D16-RC | 1120.8 | 1118.7 | 9 | 1.01% |
| 10-A16-FC | 495.5 | 487.8 | 11 | 0.77% |
| 10-D16-FC | 969.2 | 954.1 | 10 | 1.20% |
| 10-A16-PC | 210.4 | 212.8 | 16 | -1.46% |
| 10-D16-PC | 287.8 | 288.5 | 10 | 0.35% |
| 10-dense-Fc | 460.2 | 945.3 | 24 | -51.34% |
| 10-dense-Rc | 793.9 | 767.5 | 8 | 2.78% |
| 10-dense-RC | 327.2 | 327.0 | 14 | -0.93% |
| 10-dense-PC | 113.5 | 111.2 | 8 | 2.32% |
| 10-false1-Fc | 547.3 | 542.7 | 13 | -0.10% |
| 10-miss1-Fc | 511.9 | 1060.0 | 24 | -54.11% |

Dense count throughput from the same runs (one block ≈ 50 MiB/s).

```text
9-dense-Fc   base  ███████ 364.0
9-dense-Fc   trial ████████████ 610.6
9-dense-Rc   base  █████████████ 662.0
9-dense-Rc   trial █████████████ 631.7
10-dense-Fc  base  █████████ 460.2
10-dense-Fc  trial ███████████████████ 945.3
10-dense-Rc  base  ████████████████ 793.9
10-dense-Rc  trial ███████████████ 767.5
```

Reject the trial. All 2688 timed calls passed parity. Recursive
fixed counts took 32.25–63.16% less paired time and dense fixed
counts took 40.68–51.34% less. Dense regex counts took 2.27% and
2.78% longer, winning only 8/24 pairs on each CPU. Recursive D
fixed full-line output also slowed by 3.25% and 1.32%. The results
do not isolate the cause of these cross-mode losses. A future
experiment should isolate count dispatch from the shared chunk
loop and avoid growing the shared options structure.

## Shared-line multiline parity against 01d1bae

With `-a -U`, compare fixed `aa` + LF + `bb` and regex `aa\nbb`
on ` aa\nbb aa\nbb\ngap\ngap\naa\nbb` (no trailing LF).
Both patterns fail four ways in the baseline. The second match
starts on the final excluded record of the first match. Inverted
output should resume on line 3, retaining `bb` before both gap
lines. Numbered inversion should start with `3:bb`, and inverted
count should be 3 instead of 2. The first spanning match sets
column 2 for the entire group, including line 3 where gg prints 4.
All eight commands exit 0 in both tools.

Trial A extended the shared match collector with record-based
resume for inverted standard output and tracked the column group
while printing. JSON retained its original search semantics.
Trial B kept the collector untouched, advanced a single record
cursor to mark exclusions directly and skipped two copies of the
match list for unlimited searches. Both restrict record resume to
explicit line breaks outside anchored, whole-line and NUL modes.
The tests cover standard output, without a claim for arbitrary
nullable patterns or JSON.

### Matched workloads

Use one worker in the C locale. For multiline, write 25000 pairs of
lines, numbered from 1. Every second (dense) or 101st (sparse) pair
is ` aa\nbb\n`, the rest `other\nrow\n`. Use the two patterns above
(F and R), with `--column`, `-v` or `-n -C1`. These timed inputs
give identical output across builds. Keep the eight mismatches
out of timing.

Controls use 24 explicit files of 25000 consecutive rows starting
at 1, formatted as `row-%06d %s\n`, alternating haystack and needle.
Use fixed needle or regex `nee[dx]le`, adding `-n -C 1` for context
or `-P` for PCRE. Recursive count uses four directories of six
files each with `-F -c --no-filename needle`. Keep the PCRE helpers
identical. Warm each workload against rg and also GNU grep for
non-multiline controls. Require byte-identical stdout, empty stderr
and exit 0 on every timed invocation.

Pin each row to the listed CPU, shuffle balanced pairs using Python
Random seeded with CPU digits followed by workload name, and time
launch through process exit with output to a memory file. Read back
bytes outside timing. Self rows compare the baseline with itself.
Rates are MiB/s from median wall times. Wins count faster second
builds. Positive median paired time changes indicate slowdowns.

### Trial A and confirmation

Against rg the baseline failed 40/96 targeted cases, 8/480 broader
cases and 28/84 resume and limit cases. A passed all 660 and the
chunk-boundary CLI suite. Both compiled sparse-context variants
shifted by 0x7b0 with unchanged sizes and instruction counts.
Dense regex context did not reproduce the previous slowdown.
Recursive counts did regress, including on confirmation with
self-controls. Reject A.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | dense-F-col | 212500 | 281949 | 1.4 | 24.0 | 12/12 | -94.09% |
| 9 | dense-F-inv | 212500 | 125000 | 0.9 | 30.0 | 12/12 | -97.06% |
| 9 | dense-F-ctx | 212500 | 501386 | 1.7 | 23.9 | 12/12 | -92.97% |
| 9 | dense-R-col | 212500 | 281949 | 1.6 | 26.4 | 12/12 | -94.07% |
| 9 | dense-R-inv | 212500 | 125000 | 0.9 | 29.3 | 12/12 | -96.93% |
| 9 | dense-R-ctx | 212500 | 501386 | 1.7 | 24.0 | 12/12 | -93.17% |
| 9 | sparse-F-col | 249259 | 5575 | 62.8 | 60.0 | 3/12 | 4.05% |
| 9 | sparse-F-inv | 249259 | 247530 | 16.9 | 41.8 | 12/12 | -59.87% |
| 9 | sparse-F-ctx | 249259 | 10653 | 61.4 | 61.3 | 3/12 | 1.09% |
| 9 | sparse-R-col | 249259 | 5575 | 63.8 | 64.0 | 4/12 | 1.26% |
| 9 | sparse-R-inv | 249259 | 247530 | 16.0 | 38.8 | 12/12 | -59.12% |
| 9 | sparse-R-ctx | 249259 | 10653 | 65.1 | 65.0 | 6/12 | -0.03% |
| 9 | regex-context-self | 11400000 | 21933525 | 192.0 | 191.3 | 21/48 | 0.41% |
| 9 | regex-context | 11400000 | 21933525 | 191.9 | 193.0 | 29/48 | -0.60% |
| 9 | fixed-context | 11400000 | 21933525 | 207.4 | 204.5 | 7/24 | 0.77% |
| 10 | regex-context-self | 11400000 | 21933525 | 193.3 | 193.3 | 27/48 | -0.20% |
| 10 | regex-context | 11400000 | 21933525 | 192.7 | 192.4 | 29/48 | -0.72% |
| 10 | fixed-context | 11400000 | 21933525 | 190.3 | 184.8 | 7/24 | 2.65% |
| 9 | fixed | 11400000 | 9000000 | 372.5 | 364.0 | 14/24 | -0.36% |
| 9 | regex | 11400000 | 9000000 | 363.7 | 374.7 | 11/24 | 0.60% |
| 9 | PCRE | 11400000 | 9000000 | 81.9 | 81.1 | 14/24 | -1.23% |
| 9 | recursive-count | 11400000 | 144 | 1507.4 | 1490.4 | 7/24 | 3.05% |

Confirmation on the identical fixtures, with extra pairs and self
controls on both CPUs for the initial slower cases.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 10 | fixed-context-self | 11400000 | 21933525 | 202.2 | 202.8 | 27/48 | -0.25% |
| 10 | fixed-context | 11400000 | 21933525 | 200.3 | 198.7 | 17/48 | 0.43% |
| 10 | recursive-count-self | 11400000 | 144 | 1569.8 | 1557.5 | 18/48 | 1.63% |
| 10 | recursive-count | 11400000 | 144 | 1582.3 | 1533.2 | 7/48 | 2.70% |
| 10 | regex-self | 11400000 | 9000000 | 403.7 | 408.6 | 23/36 | -0.46% |
| 10 | regex | 11400000 | 9000000 | 409.1 | 410.5 | 25/36 | -0.63% |
| 10 | sparse-F-col-self | 249259 | 5575 | 69.5 | 69.3 | 34/72 | 0.52% |
| 10 | sparse-F-col | 249259 | 5575 | 68.7 | 68.6 | 31/72 | 1.02% |
| 10 | sparse-F-ctx-self | 249259 | 10653 | 69.0 | 69.2 | 32/72 | 0.88% |
| 10 | sparse-F-ctx | 249259 | 10653 | 69.3 | 68.7 | 35/72 | 0.30% |
| 10 | sparse-R-col-self | 249259 | 5575 | 68.8 | 68.2 | 28/72 | 0.95% |
| 10 | sparse-R-col | 249259 | 5575 | 68.0 | 66.2 | 20/72 | 2.40% |
| 10 | sparse-R-ctx-self | 249259 | 10653 | 63.9 | 63.3 | 31/72 | 0.71% |
| 10 | sparse-R-ctx | 249259 | 10653 | 63.1 | 61.8 | 24/72 | 2.66% |
| 9 | fixed-context-self | 11400000 | 21933525 | 194.4 | 196.0 | 28/48 | -0.83% |
| 9 | fixed-context | 11400000 | 21933525 | 194.7 | 190.9 | 14/48 | 2.17% |
| 9 | recursive-count-self | 11400000 | 144 | 1648.9 | 1627.8 | 18/48 | 0.67% |
| 9 | recursive-count | 11400000 | 144 | 1637.0 | 1590.6 | 11/48 | 3.14% |
| 9 | regex-self | 11400000 | 9000000 | 393.7 | 391.0 | 16/36 | 0.34% |
| 9 | regex | 11400000 | 9000000 | 393.8 | 393.3 | 19/36 | -0.48% |
| 9 | sparse-F-col-self | 249259 | 5575 | 61.5 | 61.1 | 35/72 | 0.57% |
| 9 | sparse-F-col | 249259 | 5575 | 62.4 | 59.9 | 26/72 | 2.56% |
| 9 | sparse-F-ctx-self | 249259 | 10653 | 64.7 | 64.9 | 36/72 | -0.03% |
| 9 | sparse-F-ctx | 249259 | 10653 | 65.6 | 66.0 | 30/72 | 1.44% |
| 9 | sparse-R-col-self | 249259 | 5575 | 66.7 | 66.6 | 40/72 | -0.50% |
| 9 | sparse-R-col | 249259 | 5575 | 66.1 | 64.8 | 34/72 | 1.47% |
| 9 | sparse-R-ctx-self | 249259 | 10653 | 67.6 | 68.1 | 42/72 | -0.45% |
| 9 | sparse-R-ctx | 249259 | 10653 | 66.3 | 66.2 | 32/72 | 0.36% |

### Trial B and confirmation

B also passed the 660 cases and the CLI suite. Both sparse-context
variants shifted by 0x610 with unchanged sizes and instruction counts.
The address shifts alone do not explain the timing differences.
The dense multiline improvements held for fixed and regex. Neither
CPU showed a dense regex context slowdown. Recursive fixed counts
were slower again. Check these and other apparent losses with a
fresh order (prefix the seed with `confirm`).

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | dense-F-col | 212500 | 281949 | 1.6 | 27.9 | 12/12 | -94.13% |
| 9 | dense-F-inv | 212500 | 125000 | 0.8 | 38.8 | 12/12 | -97.89% |
| 9 | dense-F-ctx | 212500 | 501386 | 1.7 | 25.3 | 12/12 | -93.24% |
| 9 | dense-R-col | 212500 | 281949 | 1.5 | 26.5 | 12/12 | -94.35% |
| 9 | dense-R-inv | 212500 | 125000 | 0.8 | 36.9 | 12/12 | -97.73% |
| 9 | dense-R-ctx | 212500 | 501386 | 1.7 | 24.1 | 12/12 | -92.98% |
| 9 | sparse-F-col | 249259 | 5575 | 71.6 | 72.9 | 36/48 | -1.79% |
| 9 | sparse-F-inv | 249259 | 247530 | 16.2 | 39.8 | 48/48 | -59.17% |
| 9 | sparse-F-ctx | 249259 | 10653 | 62.0 | 61.8 | 23/48 | 0.14% |
| 9 | sparse-R-col | 249259 | 5575 | 60.2 | 60.8 | 27/48 | -0.69% |
| 9 | sparse-R-inv | 249259 | 247530 | 17.0 | 43.3 | 48/48 | -59.59% |
| 9 | sparse-R-ctx | 249259 | 10653 | 68.1 | 69.0 | 31/48 | -1.53% |
| 9 | regex-context-self | 11400000 | 21933525 | 195.0 | 194.3 | 28/48 | -0.35% |
| 9 | regex-context | 11400000 | 21933525 | 193.9 | 195.9 | 34/48 | -1.09% |
| 9 | fixed-context-self | 11400000 | 21933525 | 195.8 | 196.4 | 22/48 | 0.12% |
| 9 | fixed-context | 11400000 | 21933525 | 196.9 | 196.5 | 21/48 | 0.60% |
| 10 | regex-context-self | 11400000 | 21933525 | 189.7 | 188.2 | 22/48 | 0.79% |
| 10 | regex-context | 11400000 | 21933525 | 186.7 | 191.6 | 32/48 | -1.25% |
| 10 | fixed-context-self | 11400000 | 21933525 | 197.8 | 196.4 | 26/48 | -0.21% |
| 10 | fixed-context | 11400000 | 21933525 | 192.6 | 189.3 | 21/48 | 0.49% |
| 9 | fixed | 11400000 | 9000000 | 442.5 | 430.6 | 9/24 | 1.23% |
| 9 | regex | 11400000 | 9000000 | 392.2 | 406.6 | 19/24 | -2.10% |
| 9 | PCRE | 11400000 | 9000000 | 81.2 | 81.4 | 13/24 | -0.02% |
| 9 | recursive-count-self | 11400000 | 144 | 1544.2 | 1551.7 | 28/48 | -0.81% |
| 9 | recursive-count | 11400000 | 144 | 1528.7 | 1522.8 | 16/48 | 1.87% |
| 10 | recursive-count-self | 11400000 | 144 | 1255.4 | 1249.9 | 21/48 | 0.26% |
| 10 | recursive-count | 11400000 | 144 | 1221.6 | 1232.9 | 23/48 | 0.26% |

Confirmation with 96 trial pairs per CPU for recursive counts.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 10 | fixed-context-self | 11400000 | 21933525 | 196.8 | 199.1 | 26/48 | -0.51% |
| 10 | fixed-context | 11400000 | 21933525 | 200.0 | 199.2 | 21/48 | 0.56% |
| 10 | recursive-count-self | 11400000 | 144 | 1512.6 | 1506.4 | 47/96 | 0.08% |
| 10 | recursive-count | 11400000 | 144 | 1493.0 | 1454.7 | 27/96 | 2.67% |
| 10 | fixed-self | 11400000 | 9000000 | 465.0 | 464.8 | 26/48 | -0.33% |
| 10 | fixed | 11400000 | 9000000 | 456.7 | 462.8 | 30/48 | -0.87% |
| 10 | sparse-F-ctx-self | 249259 | 10653 | 62.4 | 61.1 | 32/72 | 1.03% |
| 10 | sparse-F-ctx | 249259 | 10653 | 59.9 | 59.5 | 27/72 | 1.71% |
| 9 | fixed-context-self | 11400000 | 21933525 | 193.4 | 193.5 | 26/48 | -0.09% |
| 9 | fixed-context | 11400000 | 21933525 | 193.6 | 193.9 | 25/48 | -0.06% |
| 9 | recursive-count-self | 11400000 | 144 | 1562.5 | 1542.7 | 45/96 | 0.32% |
| 9 | recursive-count | 11400000 | 144 | 1552.5 | 1514.1 | 28/96 | 1.99% |
| 9 | fixed-self | 11400000 | 9000000 | 441.1 | 441.6 | 24/48 | -0.04% |
| 9 | fixed | 11400000 | 9000000 | 447.5 | 434.0 | 22/48 | 0.35% |
| 9 | sparse-F-ctx-self | 249259 | 10653 | 68.1 | 68.1 | 40/72 | -0.79% |
| 9 | sparse-F-ctx | 249259 | 10653 | 67.5 | 66.4 | 34/72 | 0.72% |

Recursive count confirmation, extra median paired time (0.1% per block).

```text
A CPU 10  ███████████████████████████ +2.70%
A CPU  9  ███████████████████████████████ +3.14%
B CPU 10  ███████████████████████████ +2.67%
B CPU  9  ████████████████████ +1.99%
```

Reject B as well. Recursive counts lost 68/96 and 69/96 pairs
on CPUs 9 and 10, with paired slowdowns of 1.99% and 2.67%
against self changes of +0.32% and +0.08%. All 8448 timed calls
across both trials and confirmations passed output and status checks.
Keep the eight failures open. Before another implementation, isolate
the count cost with the same files passed explicitly and recursively,
then compare the affected code paths.

## Separating traversal from fixed counts on 59ad403

Rebuild trial B from the shared-line experiment for a new comparison.
Its original 660-case parity result stands. Compare the same 24 files
by explicit paths and by their parent directory. Keep filenames off
and require 24 copies of `12500\n`. Tree is the preceding 11.4 MB
fixture. Suffix replaces the space before needle with an exclamation
point after it, keeping row lengths and counts fixed. Use the same
timing protocol, CPU pins, C locale, single worker, PCRE helpers and
balanced order as above. Base and trial columns report median MiB/s,
positive paired time changes mean slower. Self pairs run the baseline
twice.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | tree-explicit-self | 11400000 | 144 | 1379.0 | 1398.2 | 27/48 | -0.32% |
| 9 | tree-explicit | 11400000 | 144 | 1358.5 | 1342.5 | 18/48 | 0.77% |
| 9 | tree-recursive-self | 11400000 | 144 | 1665.8 | 1667.6 | 20/48 | 0.93% |
| 9 | tree-recursive | 11400000 | 144 | 1641.3 | 1594.5 | 12/48 | 2.97% |
| 10 | tree-explicit-self | 11400000 | 144 | 1585.6 | 1572.9 | 24/48 | 0.00% |
| 10 | tree-explicit | 11400000 | 144 | 1564.8 | 1511.2 | 10/48 | 2.95% |
| 10 | tree-recursive-self | 11400000 | 144 | 1620.7 | 1626.1 | 30/48 | -0.46% |
| 10 | tree-recursive | 11400000 | 144 | 1606.3 | 1575.6 | 7/48 | 2.48% |
| 9 | suffix-explicit-self | 11400000 | 144 | 1568.4 | 1571.4 | 25/48 | -0.10% |
| 9 | suffix-explicit | 11400000 | 144 | 1558.5 | 1533.2 | 8/48 | 2.30% |
| 9 | suffix-recursive-self | 11400000 | 144 | 1707.5 | 1701.8 | 17/48 | 0.59% |
| 9 | suffix-recursive | 11400000 | 144 | 1713.3 | 1668.0 | 9/48 | 2.71% |
| 10 | suffix-explicit-self | 11400000 | 144 | 1561.4 | 1552.2 | 26/48 | -0.24% |
| 10 | suffix-explicit | 11400000 | 144 | 1560.6 | 1535.3 | 9/48 | 2.15% |
| 10 | suffix-recursive-self | 11400000 | 144 | 1734.3 | 1727.1 | 26/48 | -0.29% |
| 10 | suffix-recursive | 11400000 | 144 | 1746.9 | 1705.4 | 9/48 | 1.96% |

B slowed down with explicit files too, including +2.30% and +2.15%
on suffix. Directory enumeration alone cannot explain these losses.

### Trial C

Keep B's multiline changes. In the fixed count candidate loop, skip
the verified literal, check for a separator at its end and one byte
later, then scan the remaining suffix if necessary. The selector
already excludes literals containing the record separator. Add a
longer control with hits formatted as `needle %06d row\n` and the
same misses. All three layouts have equal byte and match counts.

The combined trial matched rg in all 660 cases and passed the CLI
suite. Separately compare 180 fixed count cases to rg and the
baseline with two mapping settings, LF, CRLF and NUL, three literal
lengths, five suffix lengths and both final terminator states.
Require 7203 with the corresponding separator. Check every timed
output and exit status as above.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | dense-F-col | 212500 | 281949 | 1.7 | 28.2 | 12/12 | -94.03% |
| 9 | dense-F-inv | 212500 | 125000 | 0.9 | 39.7 | 12/12 | -97.69% |
| 9 | dense-F-ctx | 212500 | 501386 | 1.6 | 24.7 | 12/12 | -93.28% |
| 9 | dense-R-col | 212500 | 281949 | 1.7 | 28.1 | 12/12 | -93.84% |
| 9 | dense-R-inv | 212500 | 125000 | 0.8 | 38.6 | 12/12 | -97.88% |
| 9 | dense-R-ctx | 212500 | 501386 | 1.7 | 23.9 | 12/12 | -93.08% |
| 9 | sparse-F-col | 249259 | 5575 | 63.2 | 64.5 | 30/48 | -1.79% |
| 9 | sparse-F-inv | 249259 | 247530 | 15.8 | 39.2 | 48/48 | -60.13% |
| 9 | sparse-F-ctx | 249259 | 10653 | 61.2 | 61.2 | 25/48 | -0.32% |
| 9 | sparse-R-col | 249259 | 5575 | 60.4 | 61.9 | 29/48 | -1.37% |
| 9 | sparse-R-inv | 249259 | 247530 | 16.6 | 41.1 | 48/48 | -59.01% |
| 9 | sparse-R-ctx | 249259 | 10653 | 61.9 | 63.2 | 27/48 | -0.82% |
| 9 | regex-context-self | 11400000 | 26133525 | 188.5 | 188.9 | 25/48 | -0.16% |
| 9 | regex-context | 11400000 | 26133525 | 187.6 | 188.8 | 33/48 | -1.84% |
| 9 | fixed-context-self | 11400000 | 26133525 | 198.1 | 198.3 | 28/48 | -0.42% |
| 9 | fixed-context | 11400000 | 26133525 | 198.8 | 199.4 | 28/48 | -0.54% |
| 10 | regex-context-self | 11400000 | 26133525 | 188.9 | 187.8 | 20/48 | 0.43% |
| 10 | regex-context | 11400000 | 26133525 | 189.9 | 192.9 | 36/48 | -1.49% |
| 10 | fixed-context-self | 11400000 | 26133525 | 195.7 | 195.6 | 23/48 | 0.04% |
| 10 | fixed-context | 11400000 | 26133525 | 195.7 | 195.0 | 31/48 | -0.42% |
| 9 | fixed | 11400000 | 11100000 | 430.1 | 428.5 | 10/24 | 0.46% |
| 9 | regex | 11400000 | 11100000 | 377.5 | 384.3 | 19/24 | -2.54% |
| 9 | PCRE | 11400000 | 11100000 | 77.6 | 77.2 | 13/24 | -0.72% |
| 9 | tree-explicit-count-self | 11400000 | 144 | 1359.8 | 1375.7 | 25/48 | -0.19% |
| 9 | tree-explicit-count | 11400000 | 144 | 1394.5 | 1483.6 | 40/48 | -8.33% |
| 9 | tree-recursive-count-self | 11400000 | 144 | 1438.5 | 1453.9 | 25/48 | -0.15% |
| 9 | tree-recursive-count | 11400000 | 144 | 1415.7 | 1552.6 | 41/48 | -10.49% |
| 10 | tree-explicit-count-self | 11400000 | 144 | 1328.3 | 1321.0 | 26/48 | -0.99% |
| 10 | tree-explicit-count | 11400000 | 144 | 1438.4 | 1573.7 | 46/48 | -9.01% |
| 10 | tree-recursive-count-self | 11400000 | 144 | 1539.2 | 1535.8 | 25/48 | -0.07% |
| 10 | tree-recursive-count | 11400000 | 144 | 1510.8 | 1672.8 | 43/48 | -9.33% |
| 9 | suffix-explicit-count-self | 11400000 | 144 | 1361.8 | 1344.5 | 23/48 | 0.34% |
| 9 | suffix-explicit-count | 11400000 | 144 | 1327.9 | 1438.9 | 44/48 | -7.76% |
| 9 | suffix-recursive-count-self | 11400000 | 144 | 1588.4 | 1593.7 | 28/48 | -1.07% |
| 9 | suffix-recursive-count | 11400000 | 144 | 1574.2 | 1726.7 | 41/48 | -6.88% |
| 10 | suffix-explicit-count-self | 11400000 | 144 | 1443.9 | 1439.9 | 24/48 | -0.12% |
| 10 | suffix-explicit-count | 11400000 | 144 | 1472.9 | 1564.4 | 40/48 | -6.76% |
| 10 | suffix-recursive-count-self | 11400000 | 144 | 1592.4 | 1576.5 | 24/48 | 0.08% |
| 10 | suffix-recursive-count | 11400000 | 144 | 1606.4 | 1734.0 | 42/48 | -7.22% |
| 9 | long-explicit-count-self | 11400000 | 144 | 1254.9 | 1221.2 | 25/48 | -0.46% |
| 9 | long-explicit-count | 11400000 | 144 | 1283.2 | 1204.9 | 8/48 | 4.34% |
| 9 | long-recursive-count-self | 11400000 | 144 | 1543.8 | 1523.1 | 23/48 | 0.16% |
| 9 | long-recursive-count | 11400000 | 144 | 1520.2 | 1484.2 | 12/48 | 4.38% |
| 10 | long-explicit-count-self | 11400000 | 144 | 1314.0 | 1268.9 | 23/48 | 0.37% |
| 10 | long-explicit-count | 11400000 | 144 | 1354.5 | 1298.4 | 7/48 | 4.01% |
| 10 | long-recursive-count-self | 11400000 | 144 | 1576.1 | 1552.4 | 24/48 | 0.00% |
| 10 | long-recursive-count | 11400000 | 144 | 1583.2 | 1506.1 | 5/48 | 5.76% |

Reject C. It reduced recursive count time by 9.33–10.49% on
the original files and 6.88–7.22% with the one-byte suffix.
The longer suffix cost 4.38–5.76% more time recursively and
4.01–4.34% more on explicit files. For these and subsequent
cross-mode rows the explicit paths include the tree subdirectories.
This changes printed path lengths from the previous section equally
for both executables.

### Trial D

Replace the short-suffix branches with one single-byte search
between the end of the verified literal and the end of the last
complete record. Preserve the original tail handling. Use the same
fixed-count, multiline and cross-mode inputs as C.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | dense-F-col | 212500 | 281949 | 1.5 | 24.2 | 12/12 | -93.88% |
| 9 | dense-F-inv | 212500 | 125000 | 0.9 | 33.9 | 12/12 | -97.48% |
| 9 | dense-F-ctx | 212500 | 501386 | 1.7 | 24.3 | 12/12 | -93.25% |
| 9 | dense-R-col | 212500 | 281949 | 1.7 | 26.3 | 12/12 | -93.80% |
| 9 | dense-R-inv | 212500 | 125000 | 0.9 | 34.6 | 12/12 | -97.33% |
| 9 | dense-R-ctx | 212500 | 501386 | 1.6 | 23.3 | 12/12 | -92.80% |
| 9 | sparse-F-col | 249259 | 5575 | 71.1 | 70.9 | 25/48 | -0.54% |
| 9 | sparse-F-inv | 249259 | 247530 | 17.0 | 44.5 | 48/48 | -61.45% |
| 9 | sparse-F-ctx | 249259 | 10653 | 65.7 | 66.9 | 31/48 | -1.91% |
| 9 | sparse-R-col | 249259 | 5575 | 62.9 | 63.5 | 32/48 | -3.16% |
| 9 | sparse-R-inv | 249259 | 247530 | 16.1 | 38.5 | 48/48 | -56.60% |
| 9 | sparse-R-ctx | 249259 | 10653 | 66.2 | 66.5 | 26/48 | -1.37% |
| 9 | regex-context-self | 11400000 | 26133525 | 184.3 | 182.6 | 21/48 | 0.49% |
| 9 | regex-context | 11400000 | 26133525 | 181.9 | 182.9 | 29/48 | -0.28% |
| 9 | fixed-context-self | 11400000 | 26133525 | 193.3 | 193.2 | 19/48 | 0.56% |
| 9 | fixed-context | 11400000 | 26133525 | 192.6 | 188.7 | 10/48 | 2.37% |
| 10 | regex-context-self | 11400000 | 26133525 | 179.7 | 177.6 | 22/48 | 0.65% |
| 10 | regex-context | 11400000 | 26133525 | 179.2 | 179.4 | 23/48 | 0.13% |
| 10 | fixed-context-self | 11400000 | 26133525 | 191.6 | 192.3 | 21/48 | 0.52% |
| 10 | fixed-context | 11400000 | 26133525 | 191.9 | 188.1 | 9/48 | 2.50% |
| 9 | fixed | 11400000 | 11100000 | 422.7 | 424.8 | 12/24 | -0.06% |
| 9 | regex | 11400000 | 11100000 | 375.9 | 381.8 | 13/24 | -1.49% |
| 9 | PCRE | 11400000 | 11100000 | 78.1 | 78.3 | 12/24 | -0.15% |
| 9 | tree-explicit-count-self | 11400000 | 144 | 1435.2 | 1443.7 | 24/48 | 0.04% |
| 9 | tree-explicit-count | 11400000 | 144 | 1405.1 | 1336.5 | 8/48 | 5.31% |
| 9 | tree-recursive-count-self | 11400000 | 144 | 1352.2 | 1342.8 | 25/48 | -0.36% |
| 9 | tree-recursive-count | 11400000 | 144 | 1387.9 | 1297.2 | 7/48 | 5.40% |
| 10 | tree-explicit-count-self | 11400000 | 144 | 1373.5 | 1334.4 | 21/48 | 0.14% |
| 10 | tree-explicit-count | 11400000 | 144 | 1384.1 | 1301.1 | 6/48 | 6.37% |
| 10 | tree-recursive-count-self | 11400000 | 144 | 1436.7 | 1460.1 | 26/48 | -0.21% |
| 10 | tree-recursive-count | 11400000 | 144 | 1433.1 | 1352.3 | 10/48 | 6.99% |
| 9 | suffix-explicit-count-self | 11400000 | 144 | 1163.1 | 1174.7 | 19/48 | 1.24% |
| 9 | suffix-explicit-count | 11400000 | 144 | 1275.3 | 1099.2 | 6/48 | 10.06% |
| 9 | suffix-recursive-count-self | 11400000 | 144 | 1505.9 | 1490.3 | 24/48 | 0.20% |
| 9 | suffix-recursive-count | 11400000 | 144 | 1496.3 | 1356.4 | 4/48 | 9.49% |
| 10 | suffix-explicit-count-self | 11400000 | 144 | 1356.2 | 1333.5 | 23/48 | 0.16% |
| 10 | suffix-explicit-count | 11400000 | 144 | 1369.5 | 1250.1 | 6/48 | 9.42% |
| 10 | suffix-recursive-count-self | 11400000 | 144 | 1309.5 | 1309.1 | 24/48 | -0.09% |
| 10 | suffix-recursive-count | 11400000 | 144 | 1320.2 | 1225.2 | 6/48 | 8.70% |
| 9 | long-explicit-count-self | 11400000 | 144 | 1172.8 | 1169.7 | 24/48 | -0.14% |
| 9 | long-explicit-count | 11400000 | 144 | 1170.0 | 940.2 | 2/48 | 23.91% |
| 9 | long-recursive-count-self | 11400000 | 144 | 1533.8 | 1516.5 | 18/48 | 1.46% |
| 9 | long-recursive-count | 11400000 | 144 | 1520.7 | 1200.8 | 1/48 | 26.31% |
| 10 | long-explicit-count-self | 11400000 | 144 | 1396.1 | 1413.0 | 30/48 | -1.43% |
| 10 | long-explicit-count | 11400000 | 144 | 1391.5 | 1091.7 | 0/48 | 24.12% |
| 10 | long-recursive-count-self | 11400000 | 144 | 1421.7 | 1430.9 | 27/48 | -0.69% |
| 10 | long-recursive-count | 11400000 | 144 | 1455.8 | 1135.6 | 0/48 | 26.67% |

Reject D despite passing the same 660 multiline and 180 count cases
and CLI suite. The long layout cost 26.31–26.67% more recursive
time. Fixed context also cost 2.37–2.50% more.

### Trial E

Count the first verified hit and then check for a separator between
consecutive nonoverlapping hits. When the previous literal ends at
a separator or the next starts immediately after one, skip the gap
search. Check repeated hits and interior hits on 120000 copies of
`needle needle\n` and `before needle after\n`, respectively.
Keep the three tree layouts and all prior controls.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | dense-F-col | 212500 | 281949 | 1.7 | 27.5 | 12/12 | -93.98% |
| 9 | dense-F-inv | 212500 | 125000 | 0.9 | 40.1 | 12/12 | -97.63% |
| 9 | dense-F-ctx | 212500 | 501386 | 1.6 | 22.6 | 12/12 | -92.79% |
| 9 | dense-R-col | 212500 | 281949 | 1.7 | 28.6 | 12/12 | -94.12% |
| 9 | dense-R-inv | 212500 | 125000 | 0.9 | 36.7 | 12/12 | -97.69% |
| 9 | dense-R-ctx | 212500 | 501386 | 1.7 | 25.4 | 12/12 | -93.27% |
| 9 | sparse-F-col | 249259 | 5575 | 65.4 | 65.5 | 26/48 | -0.57% |
| 9 | sparse-F-inv | 249259 | 247530 | 15.9 | 38.7 | 48/48 | -58.25% |
| 9 | sparse-F-ctx | 249259 | 10653 | 62.2 | 63.1 | 30/48 | -2.01% |
| 9 | sparse-R-col | 249259 | 5575 | 66.9 | 66.3 | 21/48 | 0.85% |
| 9 | sparse-R-inv | 249259 | 247530 | 15.8 | 37.7 | 48/48 | -58.03% |
| 9 | sparse-R-ctx | 249259 | 10653 | 65.6 | 66.7 | 27/48 | -0.72% |
| 9 | regex-context-self | 11400000 | 26133525 | 186.9 | 187.9 | 29/48 | -0.27% |
| 9 | regex-context | 11400000 | 26133525 | 185.7 | 186.1 | 29/48 | -0.32% |
| 9 | fixed-context-self | 11400000 | 26133525 | 196.3 | 196.1 | 27/48 | -0.44% |
| 9 | fixed-context | 11400000 | 26133525 | 196.8 | 194.5 | 12/48 | 1.16% |
| 10 | regex-context-self | 11400000 | 26133525 | 186.3 | 186.4 | 19/48 | 0.75% |
| 10 | regex-context | 11400000 | 26133525 | 188.4 | 188.5 | 25/48 | -0.13% |
| 10 | fixed-context-self | 11400000 | 26133525 | 200.0 | 200.6 | 26/48 | -0.13% |
| 10 | fixed-context | 11400000 | 26133525 | 199.9 | 196.2 | 16/48 | 0.92% |
| 9 | fixed | 11400000 | 11100000 | 453.1 | 448.6 | 14/24 | -0.78% |
| 9 | regex | 11400000 | 11100000 | 402.1 | 406.9 | 15/24 | -0.85% |
| 9 | PCRE | 11400000 | 11100000 | 82.5 | 81.9 | 8/24 | 1.19% |
| 9 | tree-explicit-count-self | 11400000 | 144 | 1546.4 | 1564.7 | 25/48 | -0.11% |
| 9 | tree-explicit-count | 11400000 | 144 | 1552.5 | 1700.1 | 47/48 | -9.60% |
| 9 | tree-recursive-count-self | 11400000 | 144 | 1659.9 | 1639.3 | 22/48 | 0.33% |
| 9 | tree-recursive-count | 11400000 | 144 | 1651.8 | 1835.3 | 46/48 | -10.91% |
| 10 | tree-explicit-count-self | 11400000 | 144 | 1471.9 | 1463.4 | 23/48 | 0.48% |
| 10 | tree-explicit-count | 11400000 | 144 | 1472.4 | 1657.6 | 44/48 | -10.04% |
| 10 | tree-recursive-count-self | 11400000 | 144 | 1463.7 | 1451.1 | 23/48 | 0.24% |
| 10 | tree-recursive-count | 11400000 | 144 | 1397.1 | 1566.2 | 43/48 | -9.40% |
| 9 | suffix-explicit-count-self | 11400000 | 144 | 1115.1 | 1153.4 | 28/48 | -1.85% |
| 9 | suffix-explicit-count | 11400000 | 144 | 1136.9 | 1155.0 | 20/48 | 1.48% |
| 9 | suffix-recursive-count-self | 11400000 | 144 | 1464.5 | 1464.7 | 25/48 | -0.29% |
| 9 | suffix-recursive-count | 11400000 | 144 | 1465.2 | 1439.0 | 21/48 | 1.43% |
| 10 | suffix-explicit-count-self | 11400000 | 144 | 1367.9 | 1327.7 | 22/48 | 0.99% |
| 10 | suffix-explicit-count | 11400000 | 144 | 1312.2 | 1324.3 | 24/48 | -0.04% |
| 10 | suffix-recursive-count-self | 11400000 | 144 | 1536.8 | 1545.5 | 20/48 | 0.48% |
| 10 | suffix-recursive-count | 11400000 | 144 | 1506.8 | 1471.9 | 17/48 | 1.49% |
| 9 | long-explicit-count-self | 11400000 | 144 | 1173.0 | 1165.7 | 24/48 | 0.18% |
| 9 | long-explicit-count | 11400000 | 144 | 1162.8 | 1281.4 | 42/48 | -8.61% |
| 9 | long-recursive-count-self | 11400000 | 144 | 1425.5 | 1437.5 | 22/48 | 0.68% |
| 9 | long-recursive-count | 11400000 | 144 | 1409.4 | 1551.5 | 44/48 | -9.35% |
| 10 | long-explicit-count-self | 11400000 | 144 | 1380.3 | 1376.1 | 21/48 | 0.54% |
| 10 | long-explicit-count | 11400000 | 144 | 1409.4 | 1549.5 | 44/48 | -8.99% |
| 10 | long-recursive-count-self | 11400000 | 144 | 1655.2 | 1645.4 | 24/48 | 0.15% |
| 10 | long-recursive-count | 11400000 | 144 | 1648.2 | 1832.0 | 47/48 | -10.07% |
| 9 | repeat-count-self | 1680000 | 7 | 291.4 | 290.2 | 21/48 | 0.50% |
| 9 | repeat-count | 1680000 | 7 | 291.6 | 283.5 | 16/48 | 3.19% |
| 10 | repeat-count-self | 1680000 | 7 | 304.4 | 304.6 | 22/48 | 0.35% |
| 10 | repeat-count | 1680000 | 7 | 298.1 | 291.0 | 13/48 | 3.13% |
| 9 | middle-count-self | 2400000 | 7 | 408.5 | 406.6 | 20/48 | 0.72% |
| 9 | middle-count | 2400000 | 7 | 409.3 | 393.5 | 19/48 | 1.17% |
| 10 | middle-count-self | 2400000 | 7 | 411.5 | 408.1 | 23/48 | 0.37% |
| 10 | middle-count | 2400000 | 7 | 408.8 | 402.6 | 16/48 | 1.39% |

Reject E. The original and long recursive cases improved by
9.35–10.91%, but one-byte suffixes took 1.43–1.49% longer.
Repeated hits took 3.13–3.19% longer, and fixed context took
0.92–1.16% longer.

### Trial F

Keep E's gap test, check for a separator one byte after a hit too,
and avoid reconstructing a line's start in the fallback count loop.
The fallback already has a verified hit and a record end. This
matters when the offset array overflows. Use E's exact inputs.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | dense-F-col | 212500 | 281949 | 1.6 | 27.0 | 12/12 | -94.07% |
| 9 | dense-F-inv | 212500 | 125000 | 0.9 | 36.3 | 12/12 | -97.59% |
| 9 | dense-F-ctx | 212500 | 501386 | 1.7 | 25.7 | 12/12 | -93.48% |
| 9 | dense-R-col | 212500 | 281949 | 1.7 | 27.5 | 12/12 | -93.94% |
| 9 | dense-R-inv | 212500 | 125000 | 0.9 | 34.7 | 12/12 | -97.45% |
| 9 | dense-R-ctx | 212500 | 501386 | 1.7 | 23.9 | 12/12 | -93.28% |
| 9 | sparse-F-col | 249259 | 5575 | 69.2 | 69.9 | 33/48 | -1.24% |
| 9 | sparse-F-inv | 249259 | 247530 | 17.2 | 45.3 | 48/48 | -62.26% |
| 9 | sparse-F-ctx | 249259 | 10653 | 68.7 | 70.3 | 29/48 | -1.44% |
| 9 | sparse-R-col | 249259 | 5575 | 67.7 | 70.1 | 34/48 | -1.75% |
| 9 | sparse-R-inv | 249259 | 247530 | 17.2 | 43.6 | 48/48 | -59.90% |
| 9 | sparse-R-ctx | 249259 | 10653 | 66.7 | 67.7 | 25/48 | -0.63% |
| 9 | regex-context-self | 11400000 | 26133525 | 183.8 | 182.7 | 28/48 | -0.32% |
| 9 | regex-context | 11400000 | 26133525 | 185.5 | 186.3 | 30/48 | -0.26% |
| 9 | fixed-context-self | 11400000 | 26133525 | 188.9 | 189.5 | 29/48 | -0.80% |
| 9 | fixed-context | 11400000 | 26133525 | 190.3 | 188.8 | 13/48 | 1.24% |
| 10 | regex-context-self | 11400000 | 26133525 | 176.7 | 175.4 | 20/48 | 0.62% |
| 10 | regex-context | 11400000 | 26133525 | 177.5 | 180.0 | 28/48 | -0.88% |
| 10 | fixed-context-self | 11400000 | 26133525 | 195.3 | 195.5 | 21/48 | 0.35% |
| 10 | fixed-context | 11400000 | 26133525 | 196.4 | 194.5 | 17/48 | 0.68% |
| 9 | fixed | 11400000 | 11100000 | 449.8 | 448.8 | 14/24 | -0.15% |
| 9 | regex | 11400000 | 11100000 | 378.5 | 380.4 | 16/24 | -0.90% |
| 9 | PCRE | 11400000 | 11100000 | 82.4 | 82.4 | 9/24 | 0.22% |
| 9 | tree-explicit-count-self | 11400000 | 144 | 1432.9 | 1450.2 | 26/48 | -0.13% |
| 9 | tree-explicit-count | 11400000 | 144 | 1448.0 | 1598.2 | 42/48 | -8.47% |
| 9 | tree-recursive-count-self | 11400000 | 144 | 1665.3 | 1682.2 | 21/48 | 0.70% |
| 9 | tree-recursive-count | 11400000 | 144 | 1690.0 | 1891.7 | 47/48 | -10.95% |
| 10 | tree-explicit-count-self | 11400000 | 144 | 1496.2 | 1475.1 | 19/48 | 0.90% |
| 10 | tree-explicit-count | 11400000 | 144 | 1519.0 | 1725.8 | 46/48 | -10.63% |
| 10 | tree-recursive-count-self | 11400000 | 144 | 1543.0 | 1549.5 | 22/48 | 0.16% |
| 10 | tree-recursive-count | 11400000 | 144 | 1554.0 | 1726.6 | 47/48 | -9.27% |
| 9 | suffix-explicit-count-self | 11400000 | 144 | 1241.0 | 1229.5 | 24/48 | -0.01% |
| 9 | suffix-explicit-count | 11400000 | 144 | 1265.4 | 1370.9 | 40/48 | -6.55% |
| 9 | suffix-recursive-count-self | 11400000 | 144 | 1695.6 | 1676.8 | 24/48 | -0.02% |
| 9 | suffix-recursive-count | 11400000 | 144 | 1698.7 | 1855.5 | 44/48 | -8.65% |
| 10 | suffix-explicit-count-self | 11400000 | 144 | 1425.0 | 1452.0 | 24/48 | -0.01% |
| 10 | suffix-explicit-count | 11400000 | 144 | 1454.9 | 1574.4 | 43/48 | -8.97% |
| 10 | suffix-recursive-count-self | 11400000 | 144 | 1497.7 | 1497.7 | 24/48 | -0.21% |
| 10 | suffix-recursive-count | 11400000 | 144 | 1482.2 | 1617.2 | 40/48 | -7.42% |
| 9 | long-explicit-count-self | 11400000 | 144 | 1318.8 | 1324.6 | 27/48 | -0.25% |
| 9 | long-explicit-count | 11400000 | 144 | 1332.0 | 1482.6 | 45/48 | -8.46% |
| 9 | long-recursive-count-self | 11400000 | 144 | 1506.9 | 1499.9 | 27/48 | -0.75% |
| 9 | long-recursive-count | 11400000 | 144 | 1524.0 | 1682.2 | 47/48 | -9.87% |
| 10 | long-explicit-count-self | 11400000 | 144 | 1329.8 | 1356.8 | 28/48 | -1.40% |
| 10 | long-explicit-count | 11400000 | 144 | 1370.5 | 1525.3 | 43/48 | -9.45% |
| 10 | long-recursive-count-self | 11400000 | 144 | 1591.5 | 1597.4 | 23/48 | 0.55% |
| 10 | long-recursive-count | 11400000 | 144 | 1598.7 | 1763.4 | 48/48 | -9.63% |
| 9 | repeat-count-self | 1680000 | 7 | 286.8 | 286.8 | 24/48 | 0.05% |
| 9 | repeat-count | 1680000 | 7 | 282.4 | 289.6 | 37/48 | -1.99% |
| 10 | repeat-count-self | 1680000 | 7 | 275.3 | 278.3 | 22/48 | 0.33% |
| 10 | repeat-count | 1680000 | 7 | 282.7 | 287.1 | 38/48 | -2.98% |
| 9 | middle-count-self | 2400000 | 7 | 397.8 | 395.6 | 21/48 | 1.89% |
| 9 | middle-count | 2400000 | 7 | 408.1 | 426.9 | 43/48 | -4.23% |
| 10 | middle-count-self | 2400000 | 7 | 394.8 | 392.9 | 25/48 | -0.26% |
| 10 | middle-count | 2400000 | 7 | 402.2 | 421.1 | 36/48 | -4.37% |

All count rows improved, including the repeated and interior
controls. Confirm fixed context and PCRE with seed prefix `check`.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 10 | fixed-context-self | 11400000 | 26133525 | 193.6 | 194.8 | 35/72 | 0.07% |
| 10 | fixed-context | 11400000 | 26133525 | 194.4 | 193.9 | 24/72 | 0.68% |
| 10 | PCRE-self | 11400000 | 11100000 | 81.7 | 82.1 | 13/24 | -0.44% |
| 10 | PCRE | 11400000 | 11100000 | 82.4 | 81.9 | 10/24 | 0.89% |
| 9 | fixed-context-self | 11400000 | 26133525 | 184.7 | 186.6 | 37/72 | -0.12% |
| 9 | fixed-context | 11400000 | 26133525 | 184.1 | 183.6 | 34/72 | 0.46% |
| 9 | PCRE-self | 11400000 | 11100000 | 78.2 | 79.2 | 13/24 | -0.26% |
| 9 | PCRE | 11400000 | 11100000 | 78.8 | 77.0 | 8/24 | 1.92% |

Reject F. Fixed context took 0.46–0.68% longer on confirmation.
PCRE took 0.89–1.92% longer even with identical helper binaries.
These measurements do not establish the cause of that difference.

### Trial G

Keep F and reuse the end of a fixed match in the one-line
before-context path when the backward walk places it on the current
line and the next byte is LF. Otherwise retain the separator scan.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 9 | dense-F-col | 212500 | 281949 | 1.6 | 27.8 | 12/12 | -94.27% |
| 9 | dense-F-inv | 212500 | 125000 | 0.9 | 38.6 | 12/12 | -97.82% |
| 9 | dense-F-ctx | 212500 | 501386 | 1.7 | 24.4 | 12/12 | -93.19% |
| 9 | dense-R-col | 212500 | 281949 | 1.7 | 27.0 | 12/12 | -93.71% |
| 9 | dense-R-inv | 212500 | 125000 | 0.9 | 35.8 | 12/12 | -97.55% |
| 9 | dense-R-ctx | 212500 | 501386 | 1.7 | 23.7 | 12/12 | -92.94% |
| 9 | sparse-F-col | 249259 | 5575 | 62.1 | 61.4 | 29/48 | -0.71% |
| 9 | sparse-F-inv | 249259 | 247530 | 16.7 | 42.1 | 48/48 | -59.97% |
| 9 | sparse-F-ctx | 249259 | 10653 | 61.3 | 61.3 | 29/48 | -1.94% |
| 9 | sparse-R-col | 249259 | 5575 | 62.7 | 64.9 | 28/48 | -1.83% |
| 9 | sparse-R-inv | 249259 | 247530 | 15.5 | 38.2 | 48/48 | -59.38% |
| 9 | sparse-R-ctx | 249259 | 10653 | 56.0 | 56.5 | 31/48 | -0.94% |
| 9 | regex-context-self | 11400000 | 26133525 | 179.1 | 181.4 | 29/48 | -0.56% |
| 9 | regex-context | 11400000 | 26133525 | 184.1 | 182.4 | 21/48 | 0.42% |
| 9 | fixed-context-self | 11400000 | 26133525 | 191.3 | 192.4 | 24/48 | -0.03% |
| 9 | fixed-context | 11400000 | 26133525 | 194.0 | 196.9 | 36/48 | -1.64% |
| 10 | regex-context-self | 11400000 | 26133525 | 186.3 | 187.2 | 25/48 | -0.10% |
| 10 | regex-context | 11400000 | 26133525 | 186.8 | 187.5 | 32/48 | -0.58% |
| 10 | fixed-context-self | 11400000 | 26133525 | 189.2 | 187.7 | 28/48 | -1.00% |
| 10 | fixed-context | 11400000 | 26133525 | 192.8 | 193.2 | 32/48 | -1.23% |
| 9 | fixed | 11400000 | 11100000 | 413.0 | 420.3 | 12/24 | 0.03% |
| 9 | regex | 11400000 | 11100000 | 338.8 | 343.9 | 17/24 | -3.99% |
| 9 | PCRE | 11400000 | 11100000 | 76.9 | 72.4 | 9/24 | 0.45% |
| 9 | tree-explicit-count-self | 11400000 | 144 | 1458.7 | 1449.7 | 23/48 | 0.19% |
| 9 | tree-explicit-count | 11400000 | 144 | 1472.9 | 1627.8 | 46/48 | -9.38% |
| 9 | tree-recursive-count-self | 11400000 | 144 | 1590.0 | 1585.2 | 29/48 | -0.69% |
| 9 | tree-recursive-count | 11400000 | 144 | 1553.8 | 1736.0 | 47/48 | -10.60% |
| 10 | tree-explicit-count-self | 11400000 | 144 | 1416.9 | 1396.2 | 27/48 | -0.39% |
| 10 | tree-explicit-count | 11400000 | 144 | 1460.7 | 1626.3 | 44/48 | -10.55% |
| 10 | tree-recursive-count-self | 11400000 | 144 | 1416.4 | 1411.1 | 27/48 | -0.83% |
| 10 | tree-recursive-count | 11400000 | 144 | 1378.0 | 1538.5 | 42/48 | -10.76% |
| 9 | suffix-explicit-count-self | 11400000 | 144 | 1411.2 | 1414.9 | 20/48 | 0.46% |
| 9 | suffix-explicit-count | 11400000 | 144 | 1406.6 | 1497.8 | 45/48 | -7.39% |
| 9 | suffix-recursive-count-self | 11400000 | 144 | 1637.6 | 1633.1 | 22/48 | 0.44% |
| 9 | suffix-recursive-count | 11400000 | 144 | 1629.8 | 1790.4 | 48/48 | -8.45% |
| 10 | suffix-explicit-count-self | 11400000 | 144 | 1356.2 | 1341.2 | 26/48 | -0.45% |
| 10 | suffix-explicit-count | 11400000 | 144 | 1365.5 | 1471.4 | 44/48 | -8.68% |
| 10 | suffix-recursive-count-self | 11400000 | 144 | 1618.0 | 1624.4 | 27/48 | -0.40% |
| 10 | suffix-recursive-count | 11400000 | 144 | 1609.0 | 1776.4 | 46/48 | -8.98% |
| 9 | long-explicit-count-self | 11400000 | 144 | 1501.8 | 1503.8 | 26/48 | -0.36% |
| 9 | long-explicit-count | 11400000 | 144 | 1489.6 | 1655.5 | 48/48 | -10.21% |
| 9 | long-recursive-count-self | 11400000 | 144 | 1579.8 | 1577.3 | 25/48 | -0.23% |
| 9 | long-recursive-count | 11400000 | 144 | 1557.2 | 1744.6 | 48/48 | -10.18% |
| 10 | long-explicit-count-self | 11400000 | 144 | 1039.1 | 1063.7 | 28/48 | -2.10% |
| 10 | long-explicit-count | 11400000 | 144 | 1057.5 | 1148.0 | 36/48 | -7.76% |
| 10 | long-recursive-count-self | 11400000 | 144 | 1417.7 | 1420.4 | 25/48 | -0.52% |
| 10 | long-recursive-count | 11400000 | 144 | 1387.1 | 1580.0 | 43/48 | -9.82% |
| 9 | repeat-count-self | 1680000 | 7 | 262.6 | 256.6 | 25/48 | -0.12% |
| 9 | repeat-count | 1680000 | 7 | 270.4 | 286.8 | 33/48 | -3.30% |
| 10 | repeat-count-self | 1680000 | 7 | 295.6 | 297.8 | 25/48 | -0.17% |
| 10 | repeat-count | 1680000 | 7 | 294.2 | 298.7 | 35/48 | -2.66% |
| 9 | middle-count-self | 2400000 | 7 | 378.1 | 366.0 | 19/48 | 0.70% |
| 9 | middle-count | 2400000 | 7 | 366.8 | 389.3 | 40/48 | -4.68% |
| 10 | middle-count-self | 2400000 | 7 | 422.1 | 415.7 | 16/48 | 1.34% |
| 10 | middle-count | 2400000 | 7 | 417.3 | 438.5 | 42/48 | -4.45% |

Confirmation with seed prefix `validate` for the small apparent
losses on CPU 9, including self comparisons on both CPUs.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 10 | regex-context-self | 11400000 | 26133525 | 184.5 | 185.1 | 38/72 | -0.12% |
| 10 | regex-context | 11400000 | 26133525 | 184.5 | 184.8 | 38/72 | -0.13% |
| 10 | fixed-self | 11400000 | 11100000 | 434.2 | 438.0 | 25/48 | -0.15% |
| 10 | fixed | 11400000 | 11100000 | 437.4 | 442.2 | 27/48 | -0.72% |
| 10 | PCRE-self | 11400000 | 11100000 | 81.5 | 81.7 | 28/48 | -0.80% |
| 10 | PCRE | 11400000 | 11100000 | 81.7 | 81.7 | 25/48 | -0.24% |
| 9 | regex-context-self | 11400000 | 26133525 | 183.2 | 183.0 | 41/72 | -0.55% |
| 9 | regex-context | 11400000 | 26133525 | 185.6 | 186.1 | 39/72 | -0.13% |
| 9 | fixed-self | 11400000 | 11100000 | 454.7 | 453.5 | 22/48 | 0.54% |
| 9 | fixed | 11400000 | 11100000 | 454.3 | 454.1 | 23/48 | 0.05% |
| 9 | PCRE-self | 11400000 | 11100000 | 80.9 | 81.4 | 26/48 | -0.52% |
| 9 | PCRE | 11400000 | 11100000 | 81.0 | 80.3 | 21/48 | 0.09% |

Recursive count time saved in G, about 0.5 percentage points per block.

```text
 9 tree-recursive-count   █████████████████████ -10.60%
10 tree-recursive-count   ██████████████████████ -10.76%
 9 suffix-recursive-count █████████████████ -8.45%
10 suffix-recursive-count ██████████████████ -8.98%
 9 long-recursive-count   ████████████████████ -10.18%
10 long-recursive-count   ████████████████████ -9.82%
```

Retain G. All 16 paired count comparisons improved, with recursive
time down 8.45–10.76%. Fixed context improved 1.23–1.64%. Dense
multiline time fell 92.94–97.82%. The initial CPU 9 regex context
loss reversed on confirmation. CPU 9 fixed and PCRE changes on
confirmation (+0.05% and +0.09%) were smaller than self variation
and went the other way on CPU 10. Treat these as inconclusive.
No consistent cross-mode regression remained on these inputs.

All 25632 timed invocations passed byte and exit checks. Each of C–G
passed the 660 multiline cases and 180 count cases against rg.
G also passed 48 context cases. The original eight failures are
covered by the chunk-boundary CLI test. These findings concern
standard multiline output with explicit line breaks. JSON and
general nullable or anchored patterns are outside the correction.

### Production rebuild

The standard build passed all 660 cases. Raw launcher text differed
from G. All 257114 disassembled instructions matched after removing
comments and normalizing RIP-relative displacements. For PCRE, G
used the original helpers. Check the production build including its
rebuilt helpers against G with seed prefix `rebuilt`. The extra
192 timed calls passed parity. The paired differences have opposite
signs across CPUs, with 11 and 16 wins in 24 comparisons. No PCRE
speedup is claimed.

| CPU | Case | Input B | Output B | Base | Trial | Wins | Time change |
|---:|---|---:|---:|---:|---:|---:|---:|
| 10 | PCRE-self | 11400000 | 11100000 | 84.2 | 83.9 | 12/24 | 0.07% |
| 10 | PCRE | 11400000 | 11100000 | 83.8 | 82.9 | 16/24 | -0.77% |
| 9 | PCRE-self | 11400000 | 11100000 | 80.0 | 77.7 | 10/24 | 0.36% |
| 9 | PCRE | 11400000 | 11100000 | 78.3 | 77.8 | 11/24 | 1.02% |

## Match-only throughput across sparse high-collision and dense controls

Date: 2026-12-31 Asia/Singapore. Build: `2df306d` (`grip/gg 0.1.0`).
Comparators: ripgrep 16.0.0 (rev `669cb4c755`) and GNU grep 3.11.
Locale inherited by all tools: `LC_ALL=C.UTF-8`, `LANG=en_CA.UTF-8`.

### Corpus and commands

Each case is a recursive tree with 16 files in four directories, 8192 64-byte rows per file, and 8 MiB total input. Rows start with a six-digit decimal index and a space. A and D2 are sparse high-collision cases with 128 total `e---0` false-pair rows; A puts eight in each file, while D2 puts 15 in files 0 and 8 and seven in the others. `dense-v2` has an alternating `needle`/`target-42` match on every row. `miss` has no matches.

All four trees are fresh deterministic fixtures. A and D2 have the intended historical layouts, but their hashes differ from the old A/D corpus; this report makes no before/after claim against the historical timings. All three tools in each row scanned identical bytes. Exact fixture hashes:

| Tree | SHA-256 |
|---|---|
| A | `ae1de8e3b69dc712bbf355cee26242188aa23d464f97bdcf6d9f091f574765d1` |
| D2 | `dc2633ba171d829b6ea6569550579063db7f336246ada72a23276cc9c1d9290f` |
| dense-v2 | `4d853b03f3821d533c1f9d9b64cd274bf5c4833fdbf3cf2ddde03d6e5101dd86` |
| miss | `32d6f2848b2a69989d981457c91ae20e421fccccc4a678f06c589cacf405d078` |

Patterns: fixed `needle` and `target-42`; default regex `needle|target-[0-9][0-9]`; PCRE `-P needle|target-[0-9][0-9]`. Mode labels use F for fixed, R for default regex and P for PCRE; `-o` emits matches, while `-nbo` adds `-n -b`. gg and rg used one worker and `--no-mmap`; GNU grep used recursive `-r -h -o`. All outputs, stderr and exit statuses were checked against an independent fixture oracle. Sparse output is 8704 bytes for `-o` and 20640 bytes for `-n -b -o`; dense output is 1,114,112 and 2,641,440 bytes respectively.

Each case was warmed once per CPU. Then 24 randomized rounds used all six tool orders, repeated four times, with the process pinned to CPU 9 or CPU 10. Rates are 8 MiB divided by median launch-to-captured-output time. Paired change is median `(gg elapsed / comparator elapsed - 1)` over 24 rounds; positive means gg was slower. Every timed launch rechecked exact stdout, empty stderr and status.

The first timing batch used an incorrect D distribution (114, not 128, false-pair rows); those D results were discarded. The corrected D2 case was verified and measured separately. A, dense and miss rows from the first batch passed the oracle unchanged.

### Measured throughput

| CPU | Tree | Mode | gg MiB/s | rg MiB/s | GNU grep MiB/s | elapsed Δ vs rg | elapsed Δ vs grep |
|---:|---|---|---:|---:|---:|---:|---:|
| 9 | A | `F-o` | 584.9 | 2093.6 | 1368.2 | +254.78% | +135.72% |
| 9 | A | `R-o` | 572.7 | 1084.1 | 914.6 | +90.25% | +60.68% |
| 9 | A | `P-o` | 228.2 | 1009.2 | 705.0 | +343.22% | +209.35% |
| 9 | A | `F-nbo` | 593.5 | 2024.7 | 1245.3 | +238.62% | +110.22% |
| 9 | A | `R-nbo` | 610.8 | 1139.1 | 908.8 | +86.28% | +47.62% |
| 9 | A | `P-nbo` | 234.5 | 992.8 | 684.2 | +326.19% | +191.91% |
| 9 | D2 | `F-o` | 491.9 | 1578.9 | 1103.9 | +214.56% | +127.31% |
| 9 | D2 | `R-o` | 480.8 | 870.8 | 773.1 | +81.32% | +61.97% |
| 9 | D2 | `P-o` | 214.2 | 891.7 | 647.6 | +313.56% | +204.31% |
| 9 | D2 | `F-nbo` | 549.5 | 1712.6 | 1127.2 | +210.29% | +106.42% |
| 9 | D2 | `R-nbo` | 552.0 | 996.6 | 808.6 | +80.09% | +47.44% |
| 9 | D2 | `P-nbo` | 210.4 | 875.0 | 608.3 | +306.93% | +191.50% |
| 9 | dense-v2 | `F-o` | 366.9 | 396.8 | 574.5 | +8.61% | +55.90% |
| 9 | dense-v2 | `R-o` | 361.4 | 253.7 | 109.6 | -30.49% | -69.79% |
| 9 | dense-v2 | `P-o` | 161.1 | 372.3 | 232.7 | +131.49% | +45.68% |
| 9 | dense-v2 | `F-nbo` | 323.3 | 267.7 | 296.8 | -17.36% | -7.96% |
| 9 | dense-v2 | `R-nbo` | 322.3 | 190.7 | 90.0 | -40.95% | -71.98% |
| 9 | dense-v2 | `P-nbo` | 140.5 | 229.9 | 164.7 | +67.42% | +13.88% |
| 9 | miss | `F-o` | 534.5 | 1705.1 | 1216.0 | +221.55% | +128.71% |
| 9 | miss | `R-o` | 549.3 | 1033.6 | 947.3 | +88.84% | +70.95% |
| 9 | miss | `P-o` | 218.3 | 963.5 | 681.7 | +337.90% | +211.30% |
| 9 | miss | `F-nbo` | 586.4 | 2013.8 | 1242.5 | +251.50% | +113.86% |
| 9 | miss | `R-nbo` | 572.2 | 1117.7 | 934.6 | +92.40% | +62.90% |
| 9 | miss | `P-nbo` | 225.9 | 964.1 | 673.5 | +327.37% | +195.24% |
| 10 | A | `F-o` | 544.3 | 1792.7 | 1248.0 | +234.67% | +134.17% |
| 10 | A | `R-o` | 496.5 | 920.6 | 802.8 | +86.48% | +62.55% |
| 10 | A | `P-o` | 227.6 | 975.4 | 685.1 | +328.84% | +204.92% |
| 10 | A | `F-nbo` | 584.9 | 1829.8 | 1207.1 | +225.89% | +105.94% |
| 10 | A | `R-nbo` | 571.3 | 1049.1 | 864.4 | +84.81% | +51.30% |
| 10 | A | `P-nbo` | 233.9 | 1001.1 | 675.0 | +329.31% | +189.53% |
| 10 | D2 | `F-o` | 545.3 | 1742.0 | 1258.8 | +230.55% | +127.86% |
| 10 | D2 | `R-o` | 541.6 | 996.2 | 869.4 | +85.03% | +60.38% |
| 10 | D2 | `P-o` | 220.5 | 934.3 | 670.5 | +322.79% | +203.34% |
| 10 | D2 | `F-nbo` | 576.8 | 1814.9 | 1191.3 | +214.91% | +106.81% |
| 10 | D2 | `R-nbo` | 567.5 | 1034.7 | 837.5 | +82.79% | +47.50% |
| 10 | D2 | `P-nbo` | 221.7 | 909.6 | 636.3 | +315.63% | +186.07% |
| 10 | dense-v2 | `F-o` | 369.5 | 403.5 | 577.2 | +9.57% | +56.83% |
| 10 | dense-v2 | `R-o` | 363.9 | 250.2 | 112.2 | -30.93% | -69.27% |
| 10 | dense-v2 | `P-o` | 160.7 | 373.8 | 232.3 | +133.05% | +45.04% |
| 10 | dense-v2 | `F-nbo` | 322.9 | 265.1 | 296.6 | -17.38% | -7.82% |
| 10 | dense-v2 | `R-nbo` | 319.2 | 186.9 | 88.0 | -41.25% | -72.53% |
| 10 | dense-v2 | `P-nbo` | 146.8 | 245.6 | 164.2 | +69.14% | +12.70% |
| 10 | miss | `F-o` | 594.9 | 2093.9 | 1373.1 | +251.22% | +131.54% |
| 10 | miss | `R-o` | 609.3 | 1202.2 | 1051.9 | +98.25% | +73.07% |
| 10 | miss | `P-o` | 231.5 | 1004.3 | 722.3 | +335.52% | +211.19% |
| 10 | miss | `F-nbo` | 593.1 | 2010.9 | 1248.1 | +237.66% | +112.31% |
| 10 | miss | `R-nbo` | 584.0 | 1093.9 | 941.8 | +87.84% | +62.05% |
| 10 | miss | `P-nbo` | 233.1 | 996.3 | 689.5 | +328.10% | +195.26% |

### gg throughput chart

One `#` per 50 MiB/s, generated from the same medians above.

```text
CPU9 A        F-o    ############                             584.9
CPU9 A        R-o    ###########                              572.7
CPU9 A        P-o    #####                                    228.2
CPU9 A        F-nbo  ############                             593.5
CPU9 A        R-nbo  ############                             610.8
CPU9 A        P-nbo  #####                                    234.5
CPU9 D2       F-o    ##########                               491.9
CPU9 D2       R-o    ##########                               480.8
CPU9 D2       P-o    ####                                     214.2
CPU9 D2       F-nbo  ###########                              549.5
CPU9 D2       R-nbo  ###########                              552.0
CPU9 D2       P-nbo  ####                                     210.4
CPU9 dense-v2 F-o    #######                                  366.9
CPU9 dense-v2 R-o    #######                                  361.4
CPU9 dense-v2 P-o    ###                                      161.1
CPU9 dense-v2 F-nbo  ######                                   323.3
CPU9 dense-v2 R-nbo  ######                                   322.3
CPU9 dense-v2 P-nbo  ###                                      140.5
CPU9 miss     F-o    ###########                              534.5
CPU9 miss     R-o    ###########                              549.3
CPU9 miss     P-o    ####                                     218.3
CPU9 miss     F-nbo  ############                             586.4
CPU9 miss     R-nbo  ###########                              572.2
CPU9 miss     P-nbo  #####                                    225.9
CPU10 A        F-o    ###########                              544.3
CPU10 A        R-o    ##########                               496.5
CPU10 A        P-o    #####                                    227.6
CPU10 A        F-nbo  ############                             584.9
CPU10 A        R-nbo  ###########                              571.3
CPU10 A        P-nbo  #####                                    233.9
CPU10 D2       F-o    ###########                              545.3
CPU10 D2       R-o    ###########                              541.6
CPU10 D2       P-o    ####                                     220.5
CPU10 D2       F-nbo  ############                             576.8
CPU10 D2       R-nbo  ###########                              567.5
CPU10 D2       P-nbo  ####                                     221.7
CPU10 dense-v2 F-o    #######                                  369.5
CPU10 dense-v2 R-o    #######                                  363.9
CPU10 dense-v2 P-o    ###                                      160.7
CPU10 dense-v2 F-nbo  ######                                   322.9
CPU10 dense-v2 R-nbo  ######                                   319.2
CPU10 dense-v2 P-nbo  ###                                      146.8
CPU10 miss     F-o    ############                             594.9
CPU10 miss     R-o    ############                             609.3
CPU10 miss     P-o    #####                                    231.5
CPU10 miss     F-nbo  ############                             593.1
CPU10 miss     R-nbo  ############                             584.0
CPU10 miss     P-nbo  #####                                    233.1
```

### Findings

On both sparse high-collision trees, gg trailed both comparators in every measured mode. Across `-o` and `-n -b -o`, fixed throughput was about 3.1–3.6× below rg and 2.1–2.4× below GNU grep. PCRE was about 4.1–4.4× below rg and 2.9–3.1× below GNU grep. Default regex was about 1.8–1.9× below rg and 1.5–1.6× below GNU grep.

On dense input, gg default-regex `-o` throughput was about 1.4× rg and 3.2× grep; with `-n -b`, it was about 1.7× rg and 3.6× grep. Fixed and PCRE match-only remained slower on dense input. Adding line and byte prefixes did not close the sparse-case gaps. gg also trailed on the all-miss control, so these fixed and PCRE gaps are not limited to false-pair rows.

No implementation changed in this measurement. The result identifies fixed and PCRE scanning on sparse and all-miss recursive inputs as follow-up profiling targets. Require dense controls and exact parity for any candidate. Do not extrapolate these fixture-specific rates to other patterns or input sizes.

### Timing

- Fixture generation and all 72 untimed oracle checks: 2.17 s.
- Valid measured launches: 3456, each checked for parity; first batch 71.29 s including the discarded D records, corrected D2 batch 12.43 s.
- Full process output capture used `memfd`, so result checks did not depend on output truncation in the terminal.

## Match-only profile on fixed and native PCRE paths (2026-12-31)

The preceding matrix showed repeatable `-o` gaps for fixed and PCRE search on
sparse high-collision and no-match trees. I profiled those paths on CPU 9 with
GNU gprofng 2.42 using the same 16 explicit files and exact bytes from D2,
dense-v2, and miss. Each of the six profiles scanned 500 repetitions of the
8 MiB tree (4 GiB per profile); stdout went to `/dev/null`. The launcher, the
explicit file list, repeated operand semantics, and each expected status passed
exact checks before collection. Dense and miss inputs provide controls for the
sparse collision case.

| Tree | Mode | Sampled CPU | Largest relevant exclusive sample |
|---|---|---:|---|
| D2 | fixed `-F -o` | 0.055 s | `regex_find_end_g` 27.27%; `gs_scan_pair` 9.09% |
| D2 | PCRE `-P -o` | 0.155 s | PCRE2 `pcre2_match_8` 27.10%; another PCRE2 library function 31.61% |
| dense-v2 | fixed `-F -o` | 0.097 s | `print_only_matching` 10.31%; `process_line` 19.59% |
| dense-v2 | PCRE `-P -o` | 0.237 s | PCRE2 `pcre2_match_8` 18.99%; `print_only_matching` 4.64% |
| miss | fixed `-F -o` | 0.054 s | `regex_find_end_g` 29.63%; `gs_scan_any` 12.96% |
| miss | PCRE `-P -o` | 0.158 s | PCRE2 `pcre2_match_8` 33.54%; another PCRE2 library function 27.22% |

These profiles are attribution data, not throughput comparisons. They show the
native PCRE2 engine dominates the sparse and miss PCRE samples. In the dense
fixed case, the match-only printer is a measurable local cost, but its sample
share alone does not establish an optimization. The next bounded experiment is
to test a single-line match-only output-buffer path against this dense fixed
case, with sparse and miss fixed controls and representative regex, PCRE,
context, and traversal parity/performance controls. No multiline scanner or
line-number behavior is part of that experiment; accept no change without exact
byte/status parity and equivalent-workload results across controls.

The full report and function tables are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-profile-confirmed-20261231.md`.
The first profile attempt reused old gprofng experiment names and yielded no
samples. A second attempt profiled the launcher; gprofng's archived executable
path prevented it finding its adjacent PCRE2 helper. Both attempts were
discarded. The final PCRE runs profiled the same built helper directly after
both launcher and helper passed exact output/status checks. Valid profile
collection and display took 77.14 s; the invalid attempts took 0.77 s and
5.95 s.

## Match-only shared-buffer row append (2026-12-31)

From `49c91d4`, the candidate removes the per-match temporary row in
`print_only_matching`: it appends the existing path, line, column, byte, match,
and terminator fields to the shared output buffer, then accounts the same row
length for `--stats` and uses the same flush threshold. Matching and multiline
paths are unchanged. The prior generic printer and marked-printer row-buffer
trials remain rejected; this candidate is limited to the profiled `-o` printer.

The candidate passed the published match-only characterization plus a new
`--stats` case that compares deterministic counters and checks the known 41
printed bytes. `make -s format-check test-match-only-output test-pcre2-helper`
passed; the PCRE2 helper suite passed 204 semantic cases. The fixed multiline
chunk-boundary suite was not rerun.

Compare baseline `49c91d4` with the candidate source SHA-256
`cd9b9c7183f1bfac82a6d01b0e03a3c627357f06df4438c5dca65d7519b08987` on the
same four 16-file, 8 MiB recursive trees (A, D2, dense-v2, miss). The 24
match-only cases covered fixed, default regex, and PCRE with and without
line/byte prefixes; 12 `-C1` cases without `-o` served as controls. CPUs 9 and
10 each ran all 24 tool-order permutations for each case. Every timed launch
matched baseline, ripgrep 16.0.0, and GNU grep 3.11 on stdout bytes, empty
stderr, and exit status: 6,912 launches total. The timing phase was 137.90 s;
the coordinated target took 141.38 s with no queue wait.

Median paired elapsed-time change by mode across both CPUs and all four trees
(negative is faster):

| Mode | Change |
|---|---:|
| fixed `-o` | -0.49% |
| default regex `-o` | -0.68% |
| PCRE `-o` | -0.58% |
| fixed `-n -b -o` | -0.02% |
| default regex `-n -b -o` | -0.89% |
| PCRE `-n -b -o` | -0.50% |
| fixed `-C1` control | -0.38% |
| default regex `-C1` control | -4.00% |
| PCRE `-C1` control | +0.56% |

On dense-v2, all 12 CPU/mode paired medians improved by 1.5–3.1%; their
aggregate median change was -2.18%. Sparse A/D2 and miss match-only results
were mixed and generally near zero, so no sparse-case gain is claimed. The
non-match-only controls bypass `print_only_matching`; their small/mixed timing
movement is control noise, not a claimed effect. This is a modest dense,
multi-hit improvement with no measured cross-mode regression, so retain the
candidate. Do not generalize these fixture-specific rates to other input sizes
or patterns.

Full per-case table and raw launch records:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/row-buffer-report-20261231-r1.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/row-buffer-raw-20261231-r1.jsonl`.

## Direct two-literal fixed `-o` matcher (rejected, 2027-01-01)

From `410dcd8`, a mode-local matcher for exactly two eligible case-sensitive
fixed literals replaced the grouped regex end-finder with two literal searches
per input line. It was limited to `-F -o` and fell back for unsupported flags
and parallel search. Focused internal and CLI tests passed, including ordering,
overlap, repeated matches, and no-match status.

The equivalent comparison used the same 16-file, 8 MiB recursive A, D2,
dense-v2, and miss trees as the preceding match-only matrix. It covered fixed,
default-regex, and PCRE match-only output with and without line/byte prefixes,
plus `-C1` controls, across CPUs 9 and 10. Baseline `410dcd8`, candidate,
ripgrep 16.0.0, and GNU grep 3.11 were checked for exact stdout, empty stderr,
and exit-status parity on every one of 6,912 timed launches. The timing phase
took 136.09 s; the exclusive benchmark target took 139.58 s with no queue wait.

The candidate regressed the target fixed modes on both CPUs and all four
trees: median paired elapsed time was 20.04% slower for `-F -o` and 19.08%
slower for `-F -n -b -o`. Per-case paired changes ranged from 12.83% to 23.34%
slower for `-F -o`, and 11.78% to 20.33% slower for `-F -n -b -o`. Default
regex, PCRE, and context controls were near baseline; they did not offset the
fixed-path regression. Reject and remove this matcher. Keep only the
independent CLI characterization cases for fixed pattern order and overlap.

Full table and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-literal-pair-20270101/fixed-literal-pair-report-20270101-r1.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-literal-pair-20270101/fixed-literal-pair-raw-20270101-r1.jsonl`.

## Current traversal profile on c1296c2 (diagnostic; 2027-01-01)

Ran the current `build/gg` with gprofng 2.42 on CPU 9, traversing one
directory of 25,000 empty files 100 times through `--files`. The target
collected only 0.020 s of sampled CPU: `syscall` was 35%, `main` 20%,
`directory_names_heap_sort` 15%, and `gs_memcpy` and `write` 10% each. With
only 20 sampled milliseconds, these shares are too sparse to rank a new
optimization. The heap-sort attribution also overlaps the previously tested
and rejected directory-name merge-sort change. Select no traversal candidate
from this profile and make no throughput claim.

The profile collection took 2.11 s after the normal build target completed;
the full target, including build, took 5:07. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-traversal-25000-20270101.md`.

A follow-up on the same 25,000-file fixture increased root repeats to 1,000.
It collected 0.154 s of samples in 15.72 s: syscalls were 42.86%,
`directory_names_heap_sort` 27.92%, `main` 14.29%, and writes 3.90%. The
larger sample confirms that sorting and kernel work dominate this synthetic
single-directory listing, but the sort is the previously rejected candidate
and the syscall bucket does not identify a specific operation. This still
does not justify a new traversal change or a throughput claim. The current
build was reused. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-current-traversal-25000-repeat1000-20270101.md`.

A one-shot `strace -f -c` follow-up used one root on a fresh directory with
25,000 empty files. The current directory reader uses a 32,768-byte
`getdents64` buffer. It made 32 `getdents64` calls (7.647 ms, 79.62% of
9.604 ms total traced syscall time) among 447 calls. The traced command's
stdout went to `/dev/null`; these counts and ptrace timings are diagnostic,
not an end-to-end benchmark or a comparison with rg/grep. The result makes a
64 KiB directory-buffer trial measurable, but does not support retaining it
without matched listing and search controls. The syscall-profile script now
has tested search and traversal modes. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-syscalls-traversal-25000-20270101.md`.

## 64 KiB directory buffer (rejected, 2027-01-01)

To reduce `getdents64` calls, temporarily doubled the directory buffer from
32,768 to 65,536 bytes. The paired `benchmark-compare-pinned` run used CPU 9,
one worker, three alternating rounds of seven warm-cache samples, a
25,000-entry directory listing fixture, and the same fixed, regex, and context
search fixture. All Goose baseline/candidate and reference output and status
checks passed. The 64 KiB candidate reduced one-root `getdents64` calls from
32 to 17, but the traced syscall time moved only from 7.647 to 6.485 ms; total
traced syscall time moved from 9.604 to 9.562 ms. This is not end-to-end timing.

In the paired end-to-end run, the median-of-rounds changes were +11.9% fixed,
+13.1% regex, and +11.6% context; default fixed and regex moved +12.0% and
+4.8%. Ignore walking improved 1.0%, while default directory enumeration
regressed 1.2%. The small listing movement does not compensate for search
regressions. Rejected and reverted the 64 KiB buffer. The comparison took
202.10 s with no scheduler wait. Full per-round measurements:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-getdents64-buffer-64k-20270101.md`.
The candidate syscall counts are recorded at:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-syscalls-traversal-25000-64k-20270101.md`.

## Single-literal fixed `-o` profile (diagnostic, 2027-01-01)

Added a separate gprofng mode for one case-sensitive fixed literal with
`--only-matching`; this exercises the direct `fixed_find` path rather than the
grouped multi-pattern regex path. A one-pass 120 MB dense profile collected
only 7 ms of CPU samples and was not used to rank functions. The follow-up
profile used 24 files, 6,000,000 rows, a 1% exact-match interval, the existing
`nexxxxxx` false-prefix on 5,940,595 rows, and 20 repeats of the 24 explicit
file arguments. It collected 72 ms of CPU samples on CPU 9 in 7.285 s, with
the binary warm in cache.

Exclusive samples were `process_line` 26.39%, `process_chunk_with_fixed_hint`
18.06%, `gs_scan_pair` 13.89%, `gs_scan_any` 12.50%, `find_search_match`
9.72%, `read` 9.72%, `fixed_find_case_sensitive` 4.17%, and
`print_only_matching` 5.56%. The profile indicates shared per-line and scan
costs, but does not isolate a new optimization point from the already tested
fixed scanner and match-only paths. Select no candidate or throughput claim
from these instrumented samples. Continue with another measured mode or a
newly isolated fixed-path cost, requiring byte/status parity and matched
end-to-end controls.

The initial one-pass dense pilot, which collected only 7 ms of samples, is
preserved at
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-fixed-match-only-dense-120mb-only-matching-20270101.md`.
A 20-repeat 1%-match control without false prefixes collected the same 72 ms
total and showed similar shared scanner/per-line costs; its table is at
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-fixed-match-only-sparse-120mb-20x-20270101.md`.

The reproducible profile command is exposed as `fixed-match-only` through the
existing `profile-search-gprofng` target, and its fake-profiler regression
checks that application arguments are not parsed as profiler options. Report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-fixed-match-only-highcollision-120mb-20x-20270101.md`.

## Single-literal fixed `-o` current-source baseline (2027-01-01)

Compared source `8dceec7` on CPU 9 against ripgrep 16.0.0 and GNU grep 3.11.
The workload used the same 24 × 250,000-row, 124,881,191-byte shape as the
profile above: one literal `needle`, 59,405 matches (0.990%), and the
`nexxxxxx` false-prefix on the remaining 5,940,595 rows. All tools ran one
thread with 24 explicit file operands and no filename prefixes. Every timed
launch returned status 0, empty stderr, and the same 415,835 output bytes.
Three rounds of seven warm samples used rotated tool order.

| Tool | Median of round medians | Throughput | Round medians |
|---|---:|---:|---|
| grip/gg | 392.215 ms | 303.6 MiB/s | 392.215, 334.053, 412.934 ms |
| ripgrep | 34.972 ms | 3405.5 MiB/s | 34.972, 34.234, 41.290 ms |
| GNU grep | 100.737 ms | 1182.2 MiB/s | 98.003, 100.737, 108.196 ms |

The paired median-of-rounds elapsed change was +900.08% for gg versus rg and
+281.65% versus GNU grep. This is a current-source measurement, not a
candidate comparison. It establishes a large one-literal fixed match-only gap
on this high-collision sparse input; it does not establish why the gap occurs
or justify a code change. Run equivalent dense and all-miss controls before
selecting a candidate.

Full measurements, input hash, tool versions, parity checks, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-report-20270101-r1.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-raw-20270101-r1.jsonl`.
The reproducible runner is `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/run.py`, called by that directory's `make run` target.

## Single-literal fixed `-o` density controls (2027-01-01)

Ran dense-match and all-miss controls on `ea66a5a` with the same one-thread,
no-mmap, 24-file fixed `-F -o` commands, CPU 9 affinity, and three rounds of
seven warm samples per tool used by the sparse baseline. Every one of the 63
timed launches in each case produced the expected exact bytes, empty stderr,
and expected status. The dense case emitted 21,000,000 bytes with status 0;
the all-miss case emitted no bytes with status 1.

| Control | Corpus bytes | Output bytes | Tool | Median of round medians | Throughput | Round medians |
|---|---:|---:|---|---:|---:|---|
| Dense, 50% match | 119,000,001 | 21,000,000 | grip/gg | 461.186 ms | 246.1 MiB/s | 461.186, 451.297, 461.857 ms |
| Dense, 50% match | 119,000,001 | 21,000,000 | ripgrep | 343.598 ms | 330.3 MiB/s | 353.261, 338.715, 343.598 ms |
| Dense, 50% match | 119,000,001 | 21,000,000 | GNU grep | 274.813 ms | 413.0 MiB/s | 280.363, 271.787, 274.813 ms |
| All miss, false prefix | 125,000,001 | 0 | grip/gg | 344.891 ms | 345.6 MiB/s | 344.891, 336.671, 355.987 ms |
| All miss, false prefix | 125,000,001 | 0 | ripgrep | 29.203 ms | 4082.1 MiB/s | 29.203, 27.758, 31.657 ms |
| All miss, false prefix | 125,000,001 | 0 | GNU grep | 94.516 ms | 1261.3 MiB/s | 96.125, 94.516, 92.438 ms |

The paired median-of-rounds elapsed changes for gg were +33.24% versus rg and
+66.05% versus GNU grep on the dense case, and +1081.01% and +258.80% on the
all-miss case. The large all-miss gap shows output volume alone does not
explain the single-literal fixed-path deficit. These are current-source
measurements, not candidate comparisons; no code change is selected from
them. The cases have different byte counts because the generated match and
false-prefix strings differ in length. Compare tools within each exact case,
not rates between cases. The runner exposes `make run-dense` and `make run-miss`.

Dense input hash, parity details, tool versions, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-dense-report-20270101-r1.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-dense-raw-20270101-r1.jsonl`.
All-miss details and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-miss-report-20270101-r1.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-miss-raw-20270101-r1.jsonl`.

## Current-source all-miss mode profiles (2027-01-01)

Collected diagnostic gprofng profiles on `e70540e`, CPU 9, using the same
24-file, 6,000,000-row, 125,000,001-byte warm all-miss corpus from the
single-literal controls. Every row contained the false-prefix `nexxxxxx` and
none matched. The profiler passed repeated explicit file operands so it could
collect enough samples; these are attribution runs, not throughput results.

| Mode | Path repeats | Sampled CPU | Collection and report time | Largest exclusive samples |
|---|---:|---:|---:|---|
| regex | 500 (12,000 file arguments) | 0.188 s | 19.026 s | `read` 61.17%; `gs_scan_pair` 19.15%; `gs_scan_any` 7.45% |
| context | 500 (12,000 file arguments) | 0.178 s | 17.927 s | `read` 64.04%; `gripgrep_scan_fixed_and_line_count_avx2` 23.03% |
| native `-P` | 20 (480 file arguments) | 0.155 s | 15.686 s | `pcre2_match_8` 24.52%; PCRE2 internal functions 30.96%; `process_line` 13.55% |

A 20-repeat regex/context pilot sampled only 7 ms and 6 ms respectively, so it
was not used for attribution; the 500-repeat follow-up produced 188 ms and
178 ms. Repeating path arguments may inflate file-open/read work, especially
the `read` share. The native `-P` result puts most samples in PCRE2 and its
internal functions. These profiles isolate no new optimization candidate:
the repeated-read share is a harness limitation, and the scanner/PCRE2 paths
are already covered by prior experiments. No source change or throughput
claim follows from these profiles.

Full profile tables and run details:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-all-miss-regex-context-120mb-500x-20270101.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-all-miss-multimode-120mb-20x-20270101.md`.

## Fixed single-literal `-o` sparse candidate scan (2027-01-01)

The current-source profile above did not identify a new scanner primitive, but
the end-to-end fixed `-F -o` comparison exposed a large, mode-specific gap.
The existing sparse chunk candidate scan excluded `--only-matching`, forcing
this narrow mode through the per-line scan. Extended its existing selector for
case-sensitive fixed literals of at least two bytes when the normal simple
search restrictions apply. Candidate lines still go through `process_line`
and the existing match-only printer so repeated matches and exact output
semantics remain unchanged. Numbered, column, count, multiline, and other
unsupported variants remain outside the selector.

Added an expected-red internal selector test and CLI characterization for
sparse repeated matches and false prefixes across the 512 KiB chunk boundary,
byte offsets, multiple-file filename prefixes, and an all-miss control. The
unchanged-source internal suite failed at the new selector expectation. After
the implementation, the focused internal suite and match-only CLI suite
passed; full `make test` passed 99 internal tests, Unicode table checks,
parallel search, and the upstream CLI regression suite. The final selector
also explicitly excludes case-insensitive fixed match-only searches, because
they use a different scan route; the internal and match-only CLI targets were
rerun and passed after adding this guard.

Compared the candidate with an exact Goose build of `b72978d`, ripgrep 16.0.0,
and GNU grep 3.11 on CPU 9. Each tool used one thread, no mmap, `-F -o needle`,
no filename prefixes, and the same 24 explicit files. Each case used three
rounds of seven warm samples per tool with rotated command order. All four
preflight runs and all 84 timed launches per case matched exact output bytes,
empty stderr, and expected exit status.

| Case | Input bytes | Output bytes | Tool | Median of round medians | MiB/s |
|---|---:|---:|---|---:|---:|
| Sparse, 0.990% matches | 124,881,191 | 415,835 | baseline `b72978d` | 342.377 ms | 347.9 |
| Sparse, 0.990% matches | 124,881,191 | 415,835 | candidate | 42.825 ms | 2,781.0 |
| Sparse, 0.990% matches | 124,881,191 | 415,835 | ripgrep | 39.940 ms | 2,981.9 |
| Sparse, 0.990% matches | 124,881,191 | 415,835 | GNU grep | 101.661 ms | 1,171.5 |
| Dense, 50% matches | 119,000,001 | 21,000,000 | baseline `b72978d` | 505.812 ms | 224.4 |
| Dense, 50% matches | 119,000,001 | 21,000,000 | candidate | 354.094 ms | 320.5 |
| Dense, 50% matches | 119,000,001 | 21,000,000 | ripgrep | 391.087 ms | 290.2 |
| Dense, 50% matches | 119,000,001 | 21,000,000 | GNU grep | 299.804 ms | 378.5 |
| All miss, false prefix | 125,000,001 | 0 | baseline `b72978d` | 350.418 ms | 340.2 |
| All miss, false prefix | 125,000,001 | 0 | candidate | 37.091 ms | 3,214.0 |
| All miss, false prefix | 125,000,001 | 0 | ripgrep | 30.905 ms | 3,857.3 |
| All miss, false prefix | 125,000,001 | 0 | GNU grep | 98.474 ms | 1,210.6 |

Against the exact Goose baseline, the candidate reduced elapsed time by
87.90% sparse, 27.52% dense, and 89.42% all-miss. It was 6.30% and 20.02%
slower than ripgrep on sparse and all-miss, while 4.49% faster on dense. It
was faster than GNU grep on sparse and all-miss, and 19.04% slower on dense.
The candidate improves every matched workload versus the baseline and has no
dense-control regression; keep it. These measurements apply only to this
single-literal fixed `-o` mode and do not establish a general search speedup.

Full per-round measurements, corpus hashes, tool versions, and raw samples for
the final-source repeat:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-20270101-132409.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-20270101-132409.jsonl`.
The reusable candidate runner is `run_candidate.py` in that benchmark
directory; its `run-candidate` Make target builds the exact baseline source,
checks parity, measures all three controls, and removes its private scratch.

## Fixed single-literal `-o -b` candidate controls (2027-01-01)

Measured the same final-source candidate with byte-offset output enabled. The
baseline was the exact `b72978d` Goose source; ripgrep 16.0.0 and GNU grep 3.11
were the external references. Runs used CPU 9, one thread, no mmap, the same
24 explicit files and corpus shapes as the plain `-F -o` comparison, and three
rounds of seven warm samples per tool. All four preflight runs and all 84
timed launches per case matched exact bytes, empty stderr, and exit status.

| Case | Input bytes | Output bytes | Tool | Median of round medians | MiB/s |
|---|---:|---:|---|---:|---:|
| Sparse, 0.990% matches | 124,881,191 | 878,380 | baseline `b72978d` | 354.363 ms | 336.1 |
| Sparse, 0.990% matches | 124,881,191 | 878,380 | candidate | 44.586 ms | 2,671.2 |
| Sparse, 0.990% matches | 124,881,191 | 878,380 | ripgrep | 45.379 ms | 2,624.5 |
| Sparse, 0.990% matches | 124,881,191 | 878,380 | GNU grep | 110.022 ms | 1,082.5 |
| Dense, 50% matches | 119,000,001 | 44,327,512 | baseline `b72978d` | 525.534 ms | 215.9 |
| Dense, 50% matches | 119,000,001 | 44,327,512 | candidate | 400.523 ms | 283.3 |
| Dense, 50% matches | 119,000,001 | 44,327,512 | ripgrep | 556.696 ms | 203.9 |
| Dense, 50% matches | 119,000,001 | 44,327,512 | GNU grep | 526.391 ms | 215.6 |
| All miss, false prefix | 125,000,001 | 0 | baseline `b72978d` | 330.554 ms | 360.6 |
| All miss, false prefix | 125,000,001 | 0 | candidate | 33.006 ms | 3,611.7 |
| All miss, false prefix | 125,000,001 | 0 | ripgrep | 28.568 ms | 4,172.8 |
| All miss, false prefix | 125,000,001 | 0 | GNU grep | 94.831 ms | 1,257.1 |

Against `b72978d`, the candidate reduced elapsed time by 87.45% sparse,
23.36% dense, and 89.89% all-miss. It was 1.75% faster than ripgrep sparse,
26.78% faster dense, and 15.54% slower all-miss. It was faster than GNU grep
in all three cases. Keep byte-offset output eligible for this scan; the
measurement is specific to single-literal fixed `-F -o -b` and its controls.

Full per-round measurements, corpus hashes, tool versions, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-byte-offset-20270101-133425.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-byte-offset-20270101-133425.jsonl`.
The reusable runner exposes `run-byte-offset-candidate` in its local Makefile.

## Fixed single-literal numbered match-only scan (2027-01-01)

Extended the fixed single-literal sparse `-o` path to `-n -o` and `-n -b -o`.
It counts complete records skipped between verified candidate lines. The fast
path is used only when the full candidate list is available; candidate-list
overflow, binary input, and unsupported options retain the ordinary per-line
route. Added selector coverage and CLI comparisons against ripgrep on a
40,000-row sparse fixture crossing the 512 KiB search chunk boundary. The new
selector assertion failed on unchanged source before the implementation.
`format-check`, `test-internals`, and `test-match-only-output` passed after the
change.

The numbered run compared the uncommitted candidate with exact parent source
`5765326`, ripgrep 16.0.0, and GNU grep 3.11 on CPU 9. Each tool used one
thread, no mmap, fixed literal `needle`, `-F -n -b -o`, no filename output,
and 24 explicit files. Each of sparse, dense, and all-miss cases had three
rounds of seven samples per tool with rotated order. All four preflight runs
per case and all 252 timed launches matched exact output bytes, empty stderr,
and exit status.

| Case | Input bytes | Output bytes | Tool | Median of round medians | MiB/s |
|---|---:|---:|---|---:|---:|
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | baseline `5765326` | 345.181 ms | 345.0 |
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | candidate | 46.007 ms | 2,588.6 |
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | ripgrep | 48.496 ms | 2,455.8 |
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | GNU grep | 134.937 ms | 882.6 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | baseline `5765326` | 594.377 ms | 190.9 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | candidate | 471.830 ms | 240.5 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | ripgrep | 792.414 ms | 143.2 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | GNU grep | 718.232 ms | 158.0 |
| All miss, false prefix | 125,000,001 | 0 | baseline `5765326` | 328.561 ms | 362.8 |
| All miss, false prefix | 125,000,001 | 0 | candidate | 36.223 ms | 3,290.9 |
| All miss, false prefix | 125,000,001 | 0 | ripgrep | 31.494 ms | 3,785.1 |
| All miss, false prefix | 125,000,001 | 0 | GNU grep | 118.756 ms | 1,003.8 |

The candidate reduced elapsed time versus `5765326` by 86.67% sparse, 17.77%
dense, and 89.30% all-miss. It was 5.60% faster than ripgrep sparse and
40.30% faster dense, and 15.02% slower on all-miss. It beat GNU grep in all
three cases.

The same parent/candidate run with `-F -b -o` and no line numbers passed parity
on all 252 timed launches. Candidate elapsed deltas were -1.88% sparse, -3.62%
dense, and +1.90% all-miss; this is no measured unnumbered regression. Keep the
numbered selector for the measured fixed match-only modes; claims are limited
to these workloads.

Full reports and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-line-byte-offset-20270101-135749.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-line-byte-offset-20270101-135749.jsonl`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-byte-offset-20270101-140209.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-byte-offset-20270101-140209.jsonl`.
The benchmark Makefile exposes `run-line-byte-offset-candidate` and
`run-byte-offset-control`; both build exact parent `5765326` and the runner
removes its private corpus/build scratch on exit.

## Default-regex numbered match-only throughput screen (2027-01-01)

Measured default-regex `-n -b -o` on the same sparse, dense, and all-miss
corpora, with the same single-thread, no-mmap, 24-file settings as the fixed
screen. This is a current-source gap measurement, not a regex optimization:
the parent is exact source `5765326` and the candidate is `18a6d2e`, whose
numbered fast path is restricted to `-F`. All four preflight runs per case and
all 252 timed launches matched exact output bytes, empty stderr, and exit
status against both sources, ripgrep 16.0.0, and GNU grep 3.11.

| Case | Input bytes | Output bytes | Tool | Median of round medians | MiB/s |
|---|---:|---:|---|---:|---:|
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | baseline `5765326` | 395.591 ms | 301.1 |
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | `18a6d2e` | 381.409 ms | 312.3 |
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | ripgrep | 46.698 ms | 2,550.3 |
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | GNU grep | 145.158 ms | 820.5 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | baseline `5765326` | 690.289 ms | 164.4 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | `18a6d2e` | 696.775 ms | 162.9 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | ripgrep | 783.231 ms | 144.9 |
| Dense, 50% matches | 119,000,001 | 63,994,312 | GNU grep | 1,169.007 ms | 97.1 |
| All miss, false prefix | 125,000,001 | 0 | baseline `5765326` | 389.564 ms | 306.0 |
| All miss, false prefix | 125,000,001 | 0 | `18a6d2e` | 387.626 ms | 307.5 |
| All miss, false prefix | 125,000,001 | 0 | ripgrep | 32.516 ms | 3,666.1 |
| All miss, false prefix | 125,000,001 | 0 | GNU grep | 122.079 ms | 976.5 |

The candidate moved -3.82%/+1.63%/-0.50% against parent on sparse/dense/miss;
there is no material regression from the fixed-only change. The default-regex
path remains 8.17× slower than ripgrep on sparse input and 11.92× slower on
all-miss, while it is 9.92% faster than ripgrep on dense input. Profile this
specific current-source path before considering a new optimization; do not
revive the previously rejected shared scanner changes without new evidence.

Full per-round measurements, corpus hashes, versions, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-line-byte-offset-20270101-141451.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-line-byte-offset-20270101-141451.jsonl`.
The reusable runner exposes `run-regex-line-byte-offset-screen` in the same
benchmark Makefile.

## Default-regex numbered match-only profile (2027-01-01)

Added the `regex-match-only-nbo` mode to the existing `profile-search-gprofng`
workflow. It profiles the exact default-regex `-n -b -o needle` path, with one
thread and one pass over each explicit file. The fake-profiler workflow test
first failed because the mode was unsupported, then passed after adding the
mode and its exact-argument assertion.

The initial 113,000,001-byte, 6,000,000-row corpus collected only 4 ms of
samples in 518 ms, so it was too small for attribution and was not used to
choose a candidate. The follow-up used 24 files, 144,000,000 rows, and
2,913,000,003 bytes, with the false-prefix token `nexdle` on every row and no
matches. It scanned each file once, avoiding the repeated-path read skew in
the earlier all-miss profiles. On CPU 9, GNU gprofng 2.42 collected 109 ms of
samples during an 11.067 s instrumented run. Exclusive samples were:

| Function | Share |
|---|---:|
| `process_line` | 22.94% |
| `find_search_match` | 13.76% |
| `process_chunk_with_fixed_hint` | 13.76% |
| `gs_scan_pair` | 12.84% |
| `regex_find_end` | 11.93% |
| `find_line_regex_match` | 9.17% |
| `read` | 6.42% |

This diagnostic profile is not a throughput result. It shows the no-match
match-only path processes every line and repeatedly reaches the regex matcher.
The follow-up below evaluates the existing regex chunk-candidate path for
numbered/byte-offset match-only output, routing selected lines through the
established match-only printer. The selector stays separate from the ordinary
full-line regex scanner. The profile does not justify changes to the shared
scan primitive or its budget.

Reproduction report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-regex-match-only-nbo-20270101-1540-large.md`.
The target took 308.87 s on its first run including all build variants; the
profile follow-up took 130.73 s with builds already current, including corpus
generation and cleanup. The exact profile scratch is owned and removed by the
existing script trap.

## Default-regex numbered match-only candidate (2027-01-01)

Added an isolated candidate selector for default-regex `-o` when `-n` or `-b`
is also requested. Plain `-o`, fixed strings, PCRE, context, count modes,
multiline, pattern sets, and anchored patterns keep their existing routes. The
ordinary full-line regex selector and scanner return through their original
path; the match-only scanner is placed after the ordinary search functions so
its implementation does not enlarge their hot section. Internal selector tests
cover `-n -o`, `-b -o`, and `-n -b -o`, plus exclusions. The CLI test covers
cross-chunk sparse output, repeated matches, alternatives, all-miss status,
CRLF byte offsets, and multiple files.

The final candidate was compared on CPU 9 with one thread and no mmap against
the exact parent `9593e3d`, ripgrep 16.0.0, and GNU grep 3.11. All 12
preflight commands and 252 timed launches matched exact stdout, empty stderr,
and exit status. The measured command was default-regex `-n -b -o needle` on
24 explicit files, three rounds × seven timed samples per tool, with rotated
command order:

| Case | Input bytes | Output bytes | Parent median | Candidate median | ripgrep median | GNU grep median | Candidate paired change vs parent / rg / grep |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Sparse, 0.990% matches | 124,881,191 | 1,267,807 | 414.563 ms | 59.086 ms | 54.987 ms | 149.316 ms | -85.23% / +8.12% / -60.43% |
| Dense, 50% matches | 119,000,001 | 63,994,312 | 749.020 ms | 666.828 ms | 830.722 ms | 1,205.343 ms | -10.97% / -19.59% / -46.81% |
| All miss, false prefix | 125,000,001 | 0 | 408.763 ms | 51.906 ms | 35.151 ms | 131.276 ms | -88.55% / +27.64% / -60.46% |

The paired change is the median of same-round candidate/reference ratios, so a
negative value is faster. The exact workload matrix shows large gains over the
parent, but ripgrep remains 8.12% faster on sparse matches and 27.64% faster on
all misses. The single-prefix `-n -o` and `-b -o` forms were measured separately
after this combined-form run; their results follow below.

The full-line default-regex `-n -b` control used the same three corpora with
five rounds × seven timed samples. All output and status checks passed. The
same-sample median candidate/parent ratios were 1.005 sparse, 0.974 dense, and
1.003 all-miss (35 paired samples each); the paired round-median changes were
+1.06%, -2.08%, and +1.94%. On a separate 1,045,000,002-byte all-miss corpus
(SHA-256 `3fc80a8217cc21eed8f9d05e9211ceefd78160229a1af0a4206c487ef7a01730`),
the same-sample median ratio was 1.003 across 35 pairs and the paired
round-median change was +3.32%. The middle half of paired ratios covered
0.941–1.058 sparse, 0.923–1.016 dense, 0.925–1.039 all-miss, and 0.925–1.039
on the large miss control. Those distributions straddle 1.0, so there is no
repeatable full-line regression or speedup claim. The earlier shared-scanner
version was rejected after its large miss control measured +8.77% and +4.40%
slower paired round medians; the final separated selector reduced that shift
to near-neutral sample-level medians.

`make -s format-check`, `test-internals` (113.22 s), and
`test-match-only-output` (103.99 s) passed on the final source. The final
match-only benchmark took 231.59 s including a 106.23 s parent build. The
full-line three-case control took 228.32 s, and the large all-miss control took
229.86 s. Exact per-round measurements, corpus hashes, versions, and raw
samples are in:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-line-byte-offset-20270101-171919.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-line-byte-offset-20270101-171919.jsonl`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-full-line-byte-offset-20270101-172327.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-full-line-byte-offset-20270101-172327.jsonl`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-full-line-byte-offset-20270101-172743.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-full-line-byte-offset-20270101-172743.jsonl`

## Current-source fixed `-F -o` profile after the numbered regex selector (diagnostic, 2027-01-01)

Profiled source `cfe7eb4` on CPU 9 using the existing sparse high-collision
corpus: 24 files, 6,000,000 rows, 124,881,191 bytes, 0.990% exact matches, and
`nexxxxxx` false prefixes on 5,940,595 rows. The first run with 20 repeated
path sets collected only 10 ms of samples in 1.122 s and was too small to rank.
The 500-repeat follow-up took 21.649 s and collected 211 ms, but the repeated
file arguments dominated the profile: `read` 59.72%, the AVX2 pair/NUL scan
8.06%, and `print_only_matching` 5.21%. This profile does not establish a new
untried CPU bottleneck or a throughput result.

The first Make target took 319.04 s because its `build` prerequisite rebuilt
all three binary variants; the follow-up reused that verified build. Reports:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-fixed-match-only-post-cfe7eb4-20270101.md`
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-fixed-match-only-post-cfe7eb4-500x-20270101.md`.

## Default-regex single-prefix match-only throughput (2027-01-01)

Measured the two selector forms that were not timed in the combined `-n -b -o`
run: `-n -o` and `-b -o`. Both use source `cfe7eb4`, exact parent `9593e3d`,
one thread, no mmap, literal `needle`, 24 explicit files, and the same sparse,
dense, and all-miss corpus hashes as the combined-form report. Each case used
three rounds × seven timed samples per tool on CPU 9. All 12 preflight
commands and 252 timed launches per mode matched exact stdout, empty stderr,
and exit status; the all-miss status was 1.

| Mode | Case | Output bytes | Parent ms | gg ms / MiB/s | rg ms | GNU grep ms | gg paired change vs parent / rg / grep |
|---|---|---:|---:|---:|---:|---:|---|
| `-n -o` | sparse, 0.990% matches | 805,262 | 401.719 | 53.976 / 2,206.5 | 48.030 | 142.453 | -86.21% / +12.38% / -61.83% |
| `-n -o` | dense, 50% matches | 40,666,800 | 665.795 | 618.871 / 183.4 | 616.549 | 984.708 | -7.59% / -4.80% / -40.01% |
| `-n -o` | all miss, false prefix | 0 | 377.986 | 41.825 / 2,850.2 | 31.808 | 120.738 | -89.17% / +35.17% / -65.20% |
| `-b -o` | sparse, 0.990% matches | 878,380 | 408.954 | 53.397 / 2,230.4 | 43.834 | 119.914 | -86.94% / +23.38% / -55.47% |
| `-b -o` | dense, 50% matches | 44,327,512 | 668.167 | 618.707 / 183.4 | 569.855 | 978.212 | -6.13% / +5.82% / -36.75% |
| `-b -o` | all miss, false prefix | 0 | 430.784 | 47.110 / 2,530.4 | 31.537 | 101.042 | -89.11% / +50.88% / -52.18% |

Both forms improve substantially over the parent and beat GNU grep in these
fixtures. Ripgrep remains faster on sparse matches and all misses; the `-n -o`
dense result is close, while `-b -o` trails ripgrep by 5.82% on dense input.
These are mode-specific rates, not a claim that the candidate beats ripgrep
generally. No source changed in this measurement.

Full rounds, hashes, versions, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-line-number-20270101-175743.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-line-number-20270101-175743.jsonl`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-byte-offset-20270101-180156.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-regex-byte-offset-20270101-180156.jsonl`.

## PCRE literal single-prefix match-only throughput (2027-01-01)

Measured the remaining single-prefix PCRE match-only forms, `-P -o -n` and
`-P -o -b`, with literal pattern `needle`. These runs compare candidate source
`0a5df7e` with its exact parent `9593e3d`, ripgrep 16.0.0, and GNU grep 3.11.
They use one thread, no mmap, 24 explicit files, and the same deterministic
sparse, dense, and all-miss corpora as the preceding single-prefix reports.
Each case used three rounds of seven timed samples per tool on CPU 9. All 12
preflight commands and 252 timed launches per mode matched exact output bytes,
empty stderr, and expected exit status; the all-miss status was 1.

| Mode | Case | Output bytes | Parent ms | gg ms / MiB/s | rg ms | GNU grep ms | gg paired change vs parent / rg / grep |
|---|---|---:|---:|---:|---:|---:|---|
| `-P -o -n` | sparse, 0.990% matches | 805,262 | 47.975 | 50.434 / 2,361.4 | 281.130 | 271.203 | +0.04% / -81.85% / -81.40% |
| `-P -o -n` | dense, 50% matches | 40,666,800 | 425.116 | 418.359 / 271.3 | 860.255 | 772.911 | +0.06% / -50.12% / -43.42% |
| `-P -o -n` | all miss, false prefix | 0 | 45.667 | 45.265 / 2,633.6 | 265.396 | 280.643 | -0.88% / -82.94% / -83.87% |
| `-P -o -b` | sparse, 0.990% matches | 878,380 | 52.449 | 53.941 / 2,207.9 | 283.537 | 276.905 | +2.84% / -80.98% / -79.55% |
| `-P -o -b` | dense, 50% matches | 44,327,512 | 425.037 | 431.432 / 263.0 | 818.987 | 775.799 | +0.12% / -47.10% / -45.61% |
| `-P -o -b` | all miss, false prefix | 0 | 40.600 | 45.215 / 2,636.5 | 268.150 | 246.521 | +4.42% / -84.44% / -82.65% |

The table's elapsed values are medians of the three per-round medians. The
paired-change column is the median of the three within-round candidate/reference
ratios, so it can differ from a ratio calculated from the displayed medians.
Candidate timings stayed within 4.42% of the parent in these paired
comparisons. These are measurements of literal `needle` while `-P` is enabled;
they do not represent the separate alternation-pattern PCRE workload. No source
optimization is claimed from this coverage run.

The first line-number attempt stopped in preflight because the baseline build
did not include its adjacent PCRE2 helper. The runner was updated to build the
helper and the successful retry completed all parity checks. Successful
baseline builds took 210.39 s and 217.02 s for the line-number and byte-offset
runs, respectively.

Full rounds, hashes, versions, and raw samples:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-pcre-line-number-20270101-181543.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-pcre-line-number-20270101-181543.jsonl`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-pcre-byte-offset-20270101-182250.md`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-pcre-byte-offset-20270101-182250.jsonl`.

## High-collision PCRE separate-prefix modes (2027-01-01)

Filled the two prefix combinations missing from the preserved high-collision
PCRE matrix: `-P -n -o` (`P-no`) and `-P -b -o` (`P-bo`). The exact pattern
was `needle|target-[0-9][0-9]`. The run used current `build/gg` code from
`cfe7eb4` (checkout HEAD `60c1539`), ripgrep 16.0.0, and GNU grep 3.11.

Fixtures were identical to the prior high-collision suite: four 8 MiB recursive
trees, each with 16 files and 64-byte rows. Their hashes were A
`ae1de8e3b69dc712bbf355cee26242188aa23d464f97bdcf6d9f091f574765d1`, D2
`dc2633ba171d829b6ea6569550579063db7f336246ada72a23276cc9c1d9290f`, dense-v2
`4d853b03f3821d533c1f9d9b64cd274bf5c4833fdbf3cf2ddde03d6e5101dd86`, and miss
`32d6f2848b2a69989d981457c91ae20e421fccccc4a678f06c589cacf405d078`.
gg and ripgrep used one thread and `--no-mmap`; GNU grep used `-r -h -o` plus
the same `-n` or `-b` prefix as applicable. All tools used `C.UTF-8`. The full
fixture verifier passed 96 output/stderr/status checks. The matrix added 48
untimed preflights and 1,152 timed launches, each checking exact bytes, empty
stderr, and exit status. Each CPU/case used 24 randomized orderings of all
three tools, with 24 samples per tool. Timing phase: 36.83 s.

| CPU | Tree | Mode | Output bytes | gg MiB/s | rg MiB/s | GNU grep MiB/s | gg elapsed Δ vs rg | gg elapsed Δ vs grep |
|---:|---|---|---:|---:|---:|---:|---:|---:|
| 9 | A | `P-no` | 13,680 | 197.8 | 778.7 | 555.6 | +305.31% | +183.58% |
| 9 | A | `P-bo` | 15,664 | 188.1 | 794.3 | 549.8 | +312.42% | +210.11% |
| 9 | D2 | `P-no` | 13,680 | 187.1 | 779.9 | 560.2 | +309.64% | +194.22% |
| 9 | D2 | `P-bo` | 15,664 | 202.1 | 832.1 | 602.7 | +321.17% | +202.14% |
| 9 | dense-v2 | `P-no` | 1,751,760 | 147.5 | 278.7 | 182.4 | +87.92% | +24.04% |
| 9 | dense-v2 | `P-bo` | 2,003,792 | 141.8 | 277.0 | 178.2 | +92.83% | +26.15% |
| 9 | miss | `P-no` | 0 | 184.9 | 746.3 | 547.9 | +308.83% | +194.21% |
| 9 | miss | `P-bo` | 0 | 197.3 | 782.6 | 586.2 | +308.97% | +195.59% |
| 10 | A | `P-no` | 13,680 | 205.4 | 818.4 | 598.5 | +303.42% | +190.53% |
| 10 | A | `P-bo` | 15,664 | 216.4 | 886.4 | 636.8 | +312.94% | +196.24% |
| 10 | D2 | `P-no` | 13,680 | 193.6 | 794.8 | 564.6 | +326.03% | +193.96% |
| 10 | D2 | `P-bo` | 15,664 | 203.4 | 833.7 | 607.8 | +312.53% | +194.73% |
| 10 | dense-v2 | `P-no` | 1,751,760 | 89.3 | 178.5 | 107.9 | +99.60% | +21.37% |
| 10 | dense-v2 | `P-bo` | 2,003,792 | 135.3 | 276.2 | 174.4 | +95.34% | +27.26% |
| 10 | miss | `P-no` | 0 | 198.7 | 822.5 | 563.6 | +298.51% | +192.42% |
| 10 | miss | `P-bo` | 0 | 203.9 | 882.4 | 643.2 | +324.60% | +208.39% |

Both separate-prefix modes retain the same large PCRE gap: gg is about 4×
slower than ripgrep and 2.8–3.2× slower than GNU grep on sparse and miss cases;
on dense input it is about 1.9–2.0× slower than ripgrep and 1.2–1.3× slower
than GNU grep. This is measurement-only evidence, not a prefix optimization
candidate. Existing profiles place most native `-P` samples in PCRE2, but this
run does not isolate a new Goose-side cost. A six-second CPU sample roughly
four minutes before the run showed 83.7% and 76.6% idle on CPUs 9 and 10. The
interleaved paired runs reduce but do not remove host-load noise, especially
in the CPU 10 dense `P-no` row.

The generated report, per-case summaries, and all per-launch samples are at
`/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/report-20270101-pcre-separated-full.md`,
`/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/raw-20270101-pcre-separated-full.jsonl`,
and
`/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/samples-20270101-pcre-separated-full.jsonl`.

## High-collision fixed and default-regex separate-prefix modes (2027-01-01)

Filled the four remaining single-prefix combinations on the same two-pattern
high-collision fixture: fixed F-no/F-bo and default-regex R-no/R-bo. Fixed
search used the pattern set needle and target-42; default regex used
needle|target-[0-9][0-9]. The build/gg binary was built from source cfe7eb4;
the checkout was at 7c32f9e. Comparators were ripgrep 16.0.0 and GNU grep
3.11.

The A, D2, dense-v2, and miss trees were each 8 MiB with the same fixture
hashes recorded above. gg and ripgrep used one worker and disabled mmap; GNU
grep used recursive search with filenames suppressed. All tools used C.UTF-8.
The full fixture verification passed 144 stdout, stderr, and status checks
across 48 cases. The timed run made 96 exact-parity preflights and 2,304
timed launches, checking exact bytes, empty stderr, and exit status on every
launch. Each CPU/case used 24 randomized tool orders. The timing phase took
41.38 s.

| CPU | Tree | Mode | Output bytes | gg MiB/s | rg MiB/s | GNU grep MiB/s | gg elapsed Δ vs rg | gg elapsed Δ vs grep |
|---:|---|---|---:|---:|---:|---:|---:|---:|
| 9 | A | F-no | 13,680 | 451.2 | 1,488.4 | 940.5 | +231.91% | +109.37% |
| 9 | A | F-bo | 15,664 | 445.0 | 1,522.9 | 999.3 | +239.70% | +123.49% |
| 9 | A | R-no | 13,680 | 964.7 | 996.2 | 825.7 | +3.46% | -15.40% |
| 9 | A | R-bo | 15,664 | 963.7 | 1,027.8 | 875.5 | +7.60% | -7.97% |
| 9 | D2 | F-no | 13,680 | 560.0 | 1,808.8 | 1,175.3 | +221.19% | +110.03% |
| 9 | D2 | F-bo | 15,664 | 554.4 | 1,877.3 | 1,282.0 | +238.61% | +130.03% |
| 9 | D2 | R-no | 13,680 | 952.6 | 992.9 | 810.2 | +4.32% | -15.98% |
| 9 | D2 | R-bo | 15,664 | 938.5 | 1,000.9 | 854.9 | +6.58% | -7.87% |
| 9 | dense-v2 | F-no | 1,751,760 | 338.6 | 305.8 | 355.1 | -9.50% | +4.16% |
| 9 | dense-v2 | F-bo | 2,003,792 | 333.7 | 306.4 | 362.3 | -6.54% | +10.20% |
| 9 | dense-v2 | R-no | 1,751,760 | 287.8 | 209.8 | 92.6 | -26.39% | -67.91% |
| 9 | dense-v2 | R-bo | 2,003,792 | 275.0 | 211.2 | 92.4 | -23.43% | -66.97% |
| 9 | miss | F-no | 0 | 556.9 | 1,872.5 | 1,167.3 | +236.60% | +107.59% |
| 9 | miss | F-bo | 0 | 560.9 | 1,984.2 | 1,272.4 | +255.75% | +129.87% |
| 9 | miss | R-no | 0 | 970.7 | 991.4 | 814.3 | +1.40% | -14.02% |
| 9 | miss | R-bo | 0 | 1,027.0 | 1,072.7 | 959.7 | +3.92% | -6.66% |
| 10 | A | F-no | 13,680 | 499.1 | 1,570.0 | 1,092.1 | +221.83% | +113.76% |
| 10 | A | F-bo | 15,664 | 552.7 | 1,837.6 | 1,252.2 | +230.92% | +132.47% |
| 10 | A | R-no | 13,680 | 1,050.3 | 1,069.0 | 878.6 | +2.00% | -16.82% |
| 10 | A | R-bo | 15,664 | 1,057.9 | 1,125.3 | 942.4 | +6.58% | -10.10% |
| 10 | D2 | F-no | 13,680 | 570.1 | 1,830.7 | 1,195.9 | +221.80% | +110.20% |
| 10 | D2 | F-bo | 15,664 | 547.7 | 1,802.9 | 1,259.1 | +235.86% | +131.67% |
| 10 | D2 | R-no | 13,680 | 946.9 | 1,005.5 | 813.3 | +5.45% | -12.75% |
| 10 | D2 | R-bo | 15,664 | 1,012.4 | 1,069.2 | 927.8 | +4.14% | -8.80% |
| 10 | dense-v2 | F-no | 1,751,760 | 340.6 | 316.6 | 360.8 | -8.47% | +4.99% |
| 10 | dense-v2 | F-bo | 2,003,792 | 343.7 | 317.5 | 374.9 | -8.58% | +8.28% |
| 10 | dense-v2 | R-no | 1,751,760 | 293.3 | 217.4 | 95.4 | -26.50% | -67.72% |
| 10 | dense-v2 | R-bo | 2,003,792 | 283.4 | 212.5 | 94.5 | -24.80% | -67.07% |
| 10 | miss | F-no | 0 | 553.4 | 1,832.5 | 1,192.0 | +235.14% | +114.36% |
| 10 | miss | F-bo | 0 | 545.7 | 1,901.0 | 1,262.6 | +258.21% | +133.82% |
| 10 | miss | R-no | 0 | 1,095.7 | 1,060.5 | 930.1 | -1.30% | -15.06% |
| 10 | miss | R-bo | 0 | 1,010.2 | 1,067.2 | 940.1 | +2.56% | -9.02% |

Fixed modes were about 3.3–3.5× slower than ripgrep and 2.1–2.3× slower than
GNU grep on sparse and miss trees. On dense input, gg was about 7–10% faster
than ripgrep and 4–10% slower than GNU grep. Default regex was close to
ripgrep on sparse and miss input, within roughly -1 to +8% paired elapsed time;
it was 8–17% faster than GNU grep there. On dense input, gg was 23–27% faster
than ripgrep and about 68% faster than GNU grep.

This is measurement-only evidence; no implementation candidate was tested.
The six-second CPU sample before the run averaged 73.15% idle on CPU 9 and
79.83% on CPU 10, so host load may have affected individual rows. The paired
randomized orders reduce but do not eliminate that noise. Full report and
per-launch samples are at
/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/report-20270101-fixed-regex-separated-full.md,
/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/raw-20270101-fixed-regex-separated-full.jsonl,
and
/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/samples-20270101-fixed-regex-separated-full.jsonl.

## Two-literal fixed match-only profiles (2027-01-01)

The high-collision F-no/F-bo measurements above show a large sparse/miss gap.
Existing current-source fixed profiles exercised one literal without line or
byte prefixes, so the profile workflow now supports two-literal fixed
match-only modes with each prefix separately. Added regression coverage for
the exact command arguments and report sections. The test failed first on the
new mode name, then passed with both modes. The profiling run used the existing
Make target and current build/gg from source cfe7eb4; repository HEAD was
cb88a85.

On CPU 9, gprofng 2.42 sampled 24 files × 250,000 rows (6 million rows,
124,906,251 bytes) with 20 repeats of the 24 file operands. The fixed pattern
set was needle and target-42; needle appeared every 128 rows, target-42 was
disabled, and the nexdle false-prefix appeared on 5,953,125 rows. Each mode
collected 75 ms of sampled CPU with 1 ms clock sampling. Collection/report
times were 7.657 s for F-no and 7.640 s for F-bo; this is diagnostic data, not
a throughput comparison.

| Mode | process_line | find_search_match | find_line_regex_match | regex_find_end | gs_scan_pair | gs_scan_any | print_only_matching |
|---|---:|---:|---:|---:|---:|---:|---:|
| F-no | 22.67% | 16.00% | 9.33% | 12.00% | 9.33% | 9.33% | 1.33% |
| F-bo | 28.00% | 17.33% | 10.67% | 6.67% | 12.00% | 5.33% | not in the sampled top rows |

The profile points to the shared line, grouped-regex, and byte-scan path; it
does not isolate a new candidate. The already-rejected direct two-literal
matcher remains rejected, and the match-only printer is a small share here.
No source optimization is selected from these samples. Full function tables:
/home/kyz/.local/state/codex/benchmarks/gripgrep-profile-fixed-two-literal-match-only-highcollision-120mb-20x-20270101.md.

The two-literal fixed F-no/F-bo profile is a null result for selecting a new
optimization: it shows shared line, grouped-regex, and byte-scan costs only.
The next distinct mode was sparse-hit two-literal fixed context (`-n -C 1`)
using the same 24 × 250,000-row corpus, `needle` every 128 rows, disabled
`target-42`, `nexxxxxx` on 5,953,125 rows, and 20 repeats of the file operands.
On CPU 9, gprofng 2.42 collected 87 ms of samples during the 8.796 s profile
collection. Before profiling, grip/gg, ripgrep, and GNU grep produced byte-
identical 77,967,597-byte stdout, empty stderr, and exit status 0 across all
480 repeated file operands. The complete profile workflow took 22.857 s,
including the 14.042 s parity preflight. This is diagnostic data, not a
throughput comparison.

The largest exclusive samples were `process_chunk_with_fixed_hint` (19.54%),
`find_search_match` (17.24%), `regex_find_end` (13.79%),
`find_line_regex_match` (11.49%), and `plain_search_line_match_start` (10.34%).
The pair and byte-set scans each accounted for 8.05%, and context-line
processing for 6.90%. These remain shared matcher and scanner paths already
investigated; the context profile exposes no distinct, untested candidate.
Keep the rejected direct matcher and scanner candidates rejected. An initial
profile using `nexdle` was excluded because the preceding fixed profile used
`nexxxxxx`; the corrected run above uses the matching token. Full profile:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-context-two-literal-fixed-125mb-20x-nexxxxxx-b9af17c-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-context-two-literal-fixed-125mb-20x-b9af17c-20270102.md` (non-comparable token; excluded)

### Sparse-hit native PCRE2 profile (2027-01-02)

The current-source raw `-P` profile above used an all-miss corpus. This follow-
up keeps the 24 × 250,000-row, 124,906,251-byte corpus, false-prefix token,
CPU, and 20 repeats of the 24 explicit file operands, but inserts `needle`
every 128 rows; `target-42` remains disabled. The pattern is
`needle|target-[0-9]{2}`, so this samples successful sparse native PCRE2
matches among the false-prefix rows.

Before profiling, grip/gg, ripgrep, and GNU grep produced byte-identical
62,656,260-byte stdout, empty stderr, and exit status 0 across all 480 repeated
operands. GNU gprofng 2.42 collected 184 ms of samples on CPU 9; profile
collection took 18.573 s and the complete workflow, including 27.161 s of
parity checks, took 45.751 s. This is diagnostic data, not a throughput
comparison.

The largest exclusive samples were `pcre2_match_8` (30.43%) and a PCRE2 shared
library function (18.48%). Goose's `gripgrep_pcre2_find` wrapper accounted for
0.54%, and `pcre2_match_once` for 3.26%. The successful-match profile still
centers on the native PCRE2 engine and shared line processing; it does not
identify a distinct Goose-side bottleneck. Retain the rejected native PCRE2
optimization results without retrying them. Full profile:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-sparse-125mb-20x-nexxxxxx-74be90d-20270102.md`

### Sparse regex-context throughput (2027-01-02)

Added regex context as a separate option to the existing benchmark workflow.
The workload matches the recent sparse profiles: 24 files × 250,000 rows,
124,906,251 bytes total, `needle` every 128 rows, `target-42` disabled, and
`nexxxxxx` on every nonmatching row. The search was
`-n -C 1 'needle|target-[0-9]{2}'`. All tools were pinned to CPU 9, used one
search thread, and wrote complete output to a private regular file. Seven
warm-cache samples followed one warm-up.

Before timing, the directory-output checks passed for gg, ripgrep, and GNU
grep. A second check ran every explicit file operand separately, compared its
stdout byte-for-byte, checked empty stderr and equal status, then compared the
concatenated per-file output. The exact check matched 3,898,308 stdout bytes
and status 0 across all 24 files. The focused benchmark regression passed for
fixed and regex context, including the exact-output and empty-stderr checks.

| Context mode/tool | Median | Range | Throughput |
|---|---:|---:|---:|
| gg, one thread | 63.760 ms | 58.293–98.192 ms | 1,868.2 MiB/s |
| gg, explicit one-thread context request | 65.463 ms | 61.224–80.163 ms | 1,819.7 MiB/s |
| ripgrep, one thread | 74.255 ms | 68.480–79.574 ms | 1,604.2 MiB/s |
| GNU grep | 172.646 ms | 165.833–221.016 ms | 690.0 MiB/s |

The two gg medians are both below ripgrep's, but the sample ranges overlap and
the single-thread series includes a high sample. Treat this as no measured
regex-context throughput gap on this corpus, not as a general win. The final
benchmark pass took 15.58 s, including corpus and parity checks. The new mode
does not select a code candidate. Full command, versions, parity evidence, and
raw samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-context-sparse-125mb-20270102.md`.

### Sparse PCRE2-context throughput (2027-01-02)

Added native PCRE2 context as an option in the existing benchmark workflow.
This used the same 24 × 250,000-row, 124,906,251-byte corpus as sparse
regex-context: `needle` every 128 rows, no `target-42`, and `nexxxxxx` on
nonmatch rows. The context search was `-P -n -C 1
'needle|target-[0-9]{2}'`. All three tools were pinned to CPU 9 and the output
was written to a private regular file. One warm-up preceded seven warm-cache
samples.

The pre-timing check compared every explicit file operand separately and then
compared concatenated output. It matched 3,898,308 stdout bytes, empty stderr,
and status 0 across all 24 operands. Directory output was also byte-identical
after ordering normalization. The focused benchmark regression passed exact
PCRE2-context output, stderr, and status checks.

| Context mode/tool | Median | Range | Throughput |
|---|---:|---:|---:|
| gg, explicit one thread | 991.935 ms | 843.476–1,280.616 ms | 120.1 MiB/s |
| gg, explicit one-thread context request | 927.677 ms | 794.929–1,136.443 ms | 128.4 MiB/s |
| gg, default one thread | 904.264 ms | 800.270–934.176 ms | 131.7 MiB/s |
| ripgrep | 279.941 ms | 263.742–310.781 ms | 425.5 MiB/s |
| GNU grep | 383.354 ms | 335.711–481.658 ms | 310.7 MiB/s |

On this corpus, gg's default context median was 3.23× ripgrep and 2.36× GNU
grep. This is a measured gap, not a general claim. The benchmark took about
50 seconds. Keep code changes parked until a current-source profile isolates a
distinct Goose-side bottleneck. Full command settings and raw samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-context-sparse-125mb-20270102.md`.

### Sparse PCRE2 five-line context throughput (2027-01-02)

Extended the existing sparse PCRE2 context comparison from `-C 1` to `-C 5`
on the same 24-file, 6,000,000-row, 124,906,251-byte corpus. The pattern was
`needle|target-[0-9]{2}`; `needle` appeared every 128 rows, `target-42` was
disabled, and `nexxxxxx` occupied other rows. The source checkout was clean at
`84a77ab`; Make reported `build/gg` current. All tools used CPU 9, one search
thread, warm-cache samples, and a regular-file output sink. One warm-up
preceded seven measured runs.

The runner verified fixed, regex, and context output across all tools. For the
selected context mode, each explicit operand and the concatenated output were
byte-identical: 14,168,874 stdout bytes, empty stderr, and status 0 across all
24 files. The benchmark took 52.08 seconds.

| Context `-P -n -C 5` tool | Median | Range | Throughput |
|---|---:|---:|---:|
| grip/gg default (one thread) | 1,066.798 ms | 1,001.045–1,594.948 ms | 111.7 MiB/s |
| ripgrep | 343.797 ms | 337.792–538.626 ms | 346.5 MiB/s |
| GNU grep | 424.911 ms | 397.726–539.803 ms | 280.3 MiB/s |

On this workload gg was 3.10× slower than ripgrep and 2.51× slower than GNU
grep. This extends the measured PCRE2-context gap to a larger output window; it
does not isolate a new Goose-side cost. The prior `-C 1` profile was dominated
by native PCRE2 and sampled no context printing, so no code change is selected.
Full samples and tool versions:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-context-c5-sparse-125mb-20270102.md`.

### Sparse regex five-line context throughput (2027-01-02)

Measured default-regex context with `-n -C 5 'needle|target-[0-9]{2}'` on the
same 24-file, 6,000,000-row, 124,906,251-byte sparse corpus as the PCRE2 C5
comparison. `needle` appeared every 128 rows, `target-42` was disabled, and
`nexxxxxx` occupied other rows. All tools used CPU 9, one search thread, a
regular-file output sink, and warm-cache timing; one warm-up preceded seven
measured runs. The clean checkout was at `d8980ac` and Make reported `build/gg`
current.

The runner verified fixed, regex, and context output across the tools. Each
explicit operand and the concatenated regex-context output matched exactly:
14,168,874 stdout bytes, empty stderr, and status 0 across all 24 files. The
benchmark took 26.36 seconds.

| Context `-n -C 5` tool | Median | Range | Throughput |
|---|---:|---:|---:|
| grip/gg default (one thread) | 328.924 ms | 315.640–429.499 ms | 362.2 MiB/s |
| ripgrep | 159.833 ms | 152.650–199.037 ms | 745.3 MiB/s |
| GNU grep | 255.021 ms | 246.576–286.055 ms | 467.1 MiB/s |

On this output-heavy workload, gg was 2.06× slower than ripgrep and 1.29×
slower than GNU grep. Sparse regex context at `-C 1` was near ripgrep, so this
is a gap specific to the measured five-line window and corpus. It does not
identify the cause; profile this path before selecting an implementation
change. Full samples and versions:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-regex-context-c5-sparse-125mb-20270102.md`.

### Sparse regex five-line context CPU profile (diagnostic, 2027-01-02)

Added a parity-gated gprofng mode for the sparse default-regex C5 path above.
The current `build/gg` came from source `f10516f`; only Makefile and
profiler/test tooling were dirty. The profile used CPU 9, the same 24 files,
6,000,000 rows, 124,906,251 bytes, token schedule, and 20 repeated operand
sets. Before sampling, gg, ripgrep, and GNU grep matched 283,378,917 stdout
bytes, empty stderr, and status 0 over 480 operands. Parity took 13.708 s;
gprofng 2.42 collected 62 ms of CPU samples in 6.355 s. The full profile
workflow took 20.084 s.

The largest exclusive samples were `find_g_90.part.0` (30.65%),
`process_plain_context_line` (19.35%),
`process_sparse_context_candidate_chunk` (12.90%), and `gs_scan_any` (11.29%).
The context functions are visible in the measured path, but the plain-printer
optimization for unmatched after-context rows was already rejected. The
compiler-generated `find_g_90.part.0` symbol does not identify a new source
candidate, and this profile does not justify retrying any rejected printer or
scanner change. No code change is selected. Full sample table:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-regex-context-c5-sparse-125mb-20x-20270102.md`.

### Sparse PCRE2-context CPU profile (diagnostic, 2027-01-02)

Added `pcre2-context-sparse` to the existing gprofng workflow. The profile
used the same pinned 24-file, 6,000,000-row, 124,906,251-byte corpus and
`-P -n -C 1 'needle|target-[0-9]{2}'` workload as the throughput comparison,
with 20 repeats of the 24 file operands. Before sampling, gg, ripgrep, and GNU
grep matched 77,967,597 stdout bytes, empty stderr, and status 0 across all
480 operands. The parity preflight took 28.290 s; the gprofng collection took
18.333 s; the full workflow took 46.644 s and sampled 182 ms of CPU on CPU 9.

PCRE2's `pcre2_match_8` accounted for 26.37% exclusive / 53.30% inclusive
CPU. Other static symbols from `libpcre2-8` accounted for 17.58% and 8.24%
exclusive. `process_line` was 14.29% exclusive / 86.81% inclusive;
`find_line_regex_match` was 7.14% exclusive. The Goose wrapper
`gripgrep_pcre2_find` accounted for 1.10% exclusive, and
`print_context_line` received no samples. This profile does not identify a
distinct Goose context-output hotspot; it points primarily into native PCRE2
and does not justify a code change by itself. Full sample table:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-context-sparse-125mb-20x-d7f7de7-20270102.md`

### Sparse fixed-string five-line context throughput (2027-01-02)

Measured the fixed-string C5 context mode on the same sparse corpus as the
default-regex and PCRE2 C5 comparisons: 24 files, 6,000,000 rows, and
124,906,251 bytes. `needle` appeared every 128 rows, `target-42` was disabled,
and `nexxxxxx` occupied the other rows. All tools used CPU 9, one search
thread, a regular-file output sink, and warm-cache timings; one warm-up
preceded seven samples. The benchmark source was `44566e1`.

The runner checked each explicit file operand and the concatenated output.
Fixed-context output matched byte-for-byte across gg, ripgrep, and GNU grep:
14,168,874 stdout bytes, empty stderr, and exit status 0 across all 24 files.
The complete output contained 562,484 lines including context group
separators. Fixed and regex search controls also passed the runner's exact
output and status checks.

| Context `-F -n -C 5` tool | Median | Range | Throughput |
|---|---:|---:|---:|
| grip/gg default (one thread) | 377.447 ms | 341.848–428.092 ms | 315.6 MiB/s |
| ripgrep | 176.473 ms | 141.041–214.231 ms | 675.0 MiB/s |
| GNU grep | 248.925 ms | 217.048–270.437 ms | 478.5 MiB/s |

On this workload, gg was 2.14× slower than ripgrep and 1.52× slower than GNU
grep. This extends the measured five-line context gap to the fixed-string
pattern but does not isolate its source or justify a code change. Keep code
changes parked until profiling supports a distinct candidate. Full samples and
tool versions:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-context-c5-sparse-125mb-20270102.md`.

### Sparse fixed-string five-line context CPU profile (diagnostic, 2027-01-02)

Added and test-gated `fixed-context-c5-sparse` in the existing gprofng
workflow. The profile used the current `build/gg` from `fa3ac45`; only the
Makefile and profiler/test tooling were dirty. It reused the fixed C5
throughput corpus and settings, with 20 repeats of the 24 explicit file
operands. Before sampling, gg, ripgrep, and GNU grep matched 283,378,917
stdout bytes, empty stderr, and status 0 across 480 operands. The exact parity
preflight took 28.144 s; gprofng 2.42 collected 66 ms of CPU samples during a
20.083 s collection on CPU 9. The full workflow took 48.283 s.

The largest exclusive samples were `process_plain_context_line_g_855.isra.0`
(33.33%), the compiler-generated `find_g_90.part.0` (27.27%),
`process_sparse_context_candidate_chunk_g_854.isra.0` (13.64%), and
`gs_scan_any` (7.58%). These match the shared context and scanner families in
the default-regex C5 profile; the generated `find_g_90` symbol still has no
source mapping. The existing plain-printer and scanner candidates remain
rejected. No distinct implementation candidate is supported, so no code
change was selected. Full sample table:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-fixed-context-c5-sparse-125mb-20x-20270102.md`.

### Sparse fixed-count throughput and CPU profile (diagnostic, 2027-01-02)

Measured count-only fixed-string search (`-c -H -F needle`) on the same
24-file, 6,000,000-row, 124,906,251-byte high-collision corpus. Each file
contained sparse `needle` matches every 128 rows, with `nexxxxxx` on each
nonmatch row and `target-42` disabled. The tools ran on CPU 9 with one Goose
thread, warm cache, a regular-file output sink, one warmup, and seven samples.
Per-file count totals matched the full-output matching-line totals; normalized
count output was byte-identical across grip/gg, ripgrep, and GNU grep.

| Count-only fixed tool | Median | Range | Throughput |
|---|---:|---:|---:|
| grip/gg `-j1` | 37.799 ms | 35.280–43.736 ms | 3151.4 MiB/s |
| ripgrep | 33.891 ms | 32.990–38.895 ms | 3514.8 MiB/s |
| GNU grep | 102.447 ms | 100.174–107.193 ms | 1162.7 MiB/s |

On this input, gg took 1.12× ripgrep's median and 0.37× GNU grep's median.
This is a small mode-specific gap and does not by itself identify a code
change. The complete benchmark report, including all count-only fixed and
regex samples, is `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-count-sparse-125mb-20270102.md`.

Added and test-gated `fixed-count-sparse` to the existing gprofng workflow.
With 20 repeats of the same 24 explicit operands (480 file arguments), the
preflight compared exact count output, stderr, and exit status: 25,440 stdout
bytes, empty stderr, and status 0 for all three tools. The parity stage took
3.446 s; gprofng 2.42 collected 7 ms of CPU samples in an 835 ms collection on
CPU 9. The complete Make target took 14.84 s including the build/wrapper; the
profiler script measured 4.313 s for its workflow.

The sampled rows were `read` (71.43%), one libc static symbol (14.29%), and
`gripgrep_scan_pair_and_nul_all_avx2` (14.29%). Seven milliseconds is too few
samples to attribute a distinct Goose-side bottleneck, so no search-code
change was selected. The test covers exact parity and rejects an all-miss
corpus for this sparse-hit profile mode. Full sample table:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-fixed-count-sparse-125mb-20x-20270102.md`.

Extended the fixed-count profile to 200 repeats because the first run collected
only 7 ms of CPU samples. This kept the same 24-file corpus, count pattern,
false-prefix schedule, and CPU; `src/` is unchanged since profile source
`f27bf9c`. Exact preflight parity matched 254,400 stdout bytes, empty stderr,
and status 0 across 4,800 operands in 31.817 s. GNU gprofng 2.42 collected
60 ms of samples in a 6.127 s collection; the full profile workflow took
38.006 s and the heavy target 43.20 s with no scheduler wait. `read` accounted
for 75.00% exclusive CPU and the AVX2 pair/NUL scan 13.33%. This higher-sample
run still shows shared input-read and scan costs, not a distinct count-output
candidate. The throughput comparison remains 3,151.4 MiB/s for gg versus
3,514.8 for ripgrep and 1,162.7 for GNU grep; no source change is selected.
Full sample table:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-fixed-count-sparse-125mb-200x-20270102.md`.

### Sparse default-regex count throughput and CPU profile (diagnostic, 2027-01-02)

Measured count-only default-regex search (`-c -H needle|target-[0-9]{2}`) on
the same 24-file, 6,000,000-row, 124,906,251-byte high-collision corpus.
Each file contained sparse `needle` matches every 128 rows, with `nexxxxxx`
on each nonmatch row and `target-42` disabled. Tools ran on CPU 9 with one
Goose thread, warm cache, regular-file output, one warmup, and seven samples.
Per-file totals matched the full-output regex line totals; normalized count
output was byte-identical across grip/gg, ripgrep, and GNU grep.

| Count-only regex tool | Median | Range | Throughput |
|---|---:|---:|---:|
| grip/gg `-j1` | 45.444 ms | 40.994–61.907 ms | 2621.3 MiB/s |
| ripgrep | 39.881 ms | 38.270–44.170 ms | 2986.9 MiB/s |
| GNU grep | 139.579 ms | 121.354–184.145 ms | 853.4 MiB/s |

On this input, gg took 1.14× ripgrep's median and 0.33× GNU grep's median.
This is a modest mode-specific gap, not an implementation diagnosis. The
timings and remaining count-only fixed/regex samples are in
`/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-count-sparse-125mb-20270102.md`.

Added and test-gated `regex-count-sparse` to the existing gprofng workflow.
The first profile used 20 repeats of the 24 explicit operands (480 file
arguments) and passed exact parity: 25,440 stdout bytes, empty stderr, and
status 0 across gg, ripgrep, and GNU grep. The preflight took 3.871 s; only
7 ms of CPU samples were collected during the 804 ms profile collection, so
that run is retained as a low-resolution check rather than used to rank code.

A second run changed only the repeated operand count to 200, giving 4,800
file arguments. Exact count-output parity passed at 254,400 stdout bytes,
empty stderr, and status 0. The parity stage took 43.043 s; gprofng 2.42
collected 75 ms of CPU samples in 7.733 s on CPU 9; the complete profile
workflow took 50.832 s. `read` accounted for 62.67% exclusive CPU, followed
by `gs_scan_any` at 14.67% and `gs_scan_pair` at 10.67%;
`process_sparse_candidate_chunk` was 13.33% inclusive. These samples repeat
shared file-read and scanner costs and do not isolate a distinct eligible
Goose-side candidate. No search-code change was selected. Full profile tables:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-regex-count-sparse-125mb-20x-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-regex-count-sparse-125mb-200x-20270102.md`

### Current-source recursive fixed match-only throughput (2027-01-02)

Measured the fixed `-o` route through recursive directory traversal on the
preserved 8 MiB A, D2, dense-v2, and miss trees. Each tree has 16 files in a
small nested directory layout. gg and ripgrep used one worker with mmap
disabled; GNU grep used recursive `-r -h -o`. The fixed pattern set was
`needle` and `target-42`; the sparse trees contain high-collision false
prefixes, dense-v2 is a true-match control, and miss is an all-miss control.
The current source was `34a1a81`; runs used CPU 9 and CPU 10 in `C.UTF-8`.

The fixture verifier passed all 144 output/stderr/status checks. The timed
matrix used 24 randomized tool orders per CPU and tree. All 576 timed launches
matched exact stdout bytes, empty stderr, and expected exit status. On sparse
trees gg took 3.14–3.28× as long as ripgrep and 2.22–2.29× as long as GNU
grep. The all-miss control showed similar gaps.
Dense-v2 was near ripgrep (7.0–9.4% slower) and about 1.53× slower than grep.
This reproduces the fixed match-only gap on a recursive input and does not
separate directory traversal from scanning or output; it selects no code
change by itself.

| CPU | Tree | gg MiB/s | ripgrep MiB/s | GNU grep MiB/s | gg elapsed Δ vs rg | gg elapsed Δ vs grep |
|---:|---|---:|---:|---:|---:|---:|
| 9 | A | 428.6 | 1394.7 | 979.4 | +223.85% | +128.03% |
| 9 | D2 | 486.4 | 1485.1 | 1131.8 | +219.51% | +125.89% |
| 9 | dense-v2 | 339.8 | 354.3 | 497.7 | +7.00% | +52.84% |
| 9 | miss | 503.0 | 1636.3 | 1149.3 | +219.72% | +123.80% |
| 10 | A | 435.9 | 1413.3 | 1002.5 | +214.21% | +126.88% |
| 10 | D2 | 494.9 | 1592.3 | 1128.2 | +227.77% | +125.58% |
| 10 | dense-v2 | 336.2 | 371.9 | 514.9 | +9.42% | +53.39% |
| 10 | miss | 457.2 | 1481.4 | 1033.9 | +226.21% | +121.83% |

The complete matrix took 8.42 s for 576 timed launches. Exact commands,
versions, per-case summaries, and raw samples are preserved in:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/report-20270102-current-recursive-f-o-full-full.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/raw-20270102-current-recursive-f-o-full-full.jsonl`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/samples-20270102-current-recursive-f-o-full-full.jsonl`

Follow-up profiling used current source at `7b99b89` and the same D2 tree.
The 200-repeat profile passed exact gg/rg/GNU grep preflight but collected
only 25 ms of sampled CPU, so it is retained as a low-resolution run. A second
run changed only the repeat count to 800: the tools matched 6,963,200 stdout
bytes, empty stderr, and status 0 across all root operands; preflight took
17.911 s, gprofng collection took 10.602 s, the full workflow took 28.563 s,
and 105 ms of CPU samples were collected. The largest exclusive samples were
`regex_find_end` (17.14%), `gs_scan_pair` (16.19%), `read` (14.29%),
`process_line` (13.33%), and `find_search_match` (11.43%). Directory-related
samples (`fstatat` and ignore-file loading) were about 2% combined, and no
distinct output routine appeared in the sample table. The profile therefore
does not isolate a separate traversal or output bottleneck; no search-code
change was selected. Keep rejected directory-sort and buffer-size changes out
of the candidate set. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-fixed-match-only-d2-200x-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-fixed-match-only-d2-800x-20270102.md`

### Current-source standalone `--files` traversal (2027-01-02)

Ran the existing pinned comparison on CPU 9 with a 12,500-visible-path
ignore-walk fixture and a 12,500-visible-path default enumeration. The
baseline `7b99b89` and candidate `e34c556` have identical Goose search source;
the latter only adds profile support, parity checks, and documentation. The
runner now captures listing stderr and exit status for both modes and rejects
nonzero status or any stderr before timing. All three sorted ignore-aware
lists were byte-identical with empty stderr and status 0. Default enumeration
also had empty stderr and status 0; its sorted path set matched ripgrep even
though native output order differs. `make test-directory-enumeration` passed.

Each value below is a seven-run warm-cache median. Throughput is visible paths
per second, computed from the 12,500-path list and the same measured median.

| Listing mode | Goose baseline (ms) | Goose current (ms) | ripgrep (ms) | Goose current (k paths/s) | ripgrep (k paths/s) |
|---|---:|---:|---:|---:|---:|
| Ignore-aware sorted list | 27.985 | 27.342 | 46.314 | 457.2 | 269.9 |
| Default enumeration | 27.340 | 27.413 | 29.065 | 456.0 | 430.1 |

On this fixture current gg listed 1.69× as many paths per second as ripgrep
with explicit sorting and 1.06× as many in default enumeration. The baseline
to candidate changes were -2.3% and +0.3%, which do not indicate a search-code
effect because the Goose source was unchanged. GNU grep has no equivalent
`--files` listing mode. This current-source traversal comparison identifies
no eligible traversal optimization; keep the rejected directory-sort and
directory-buffer candidates parked. The full report, including ranges and
control-mode measurements, is
`/home/kyz/.local/state/codex/benchmarks/gripgrep-current-list-traversal-20270102.md`.

### Current-source default-regex match-only throughput (2027-01-02)

Reused the preserved A, D2, dense-v2, and miss trees for current-source
default-regex match-only (`-o`) search with
`needle|target-[0-9][0-9]`. gg and ripgrep used one worker with mmap disabled;
GNU grep used recursive `-r -h -o`. The same deterministic fixture and oracle
were checked by the full verifier before timing. The `R-o` matrix used CPUs 9
and 10, 24 randomized tool orders per tree and CPU, and checked exact stdout,
empty stderr, and exit status on every timed launch: all 576 passed. The
preceding full fixture verification passed 144 checks across all 48 cases.

| CPU | Tree | gg MiB/s | ripgrep MiB/s | GNU grep MiB/s | gg elapsed Δ vs rg | gg elapsed Δ vs grep |
|---:|---|---:|---:|---:|---:|---:|
| 9 | A | 464.1 | 873.3 | 744.3 | +85.31% | +61.28% |
| 9 | D2 | 475.3 | 892.1 | 795.0 | +84.09% | +70.02% |
| 9 | dense-v2 | 300.1 | 223.6 | 88.2 | -26.98% | -68.76% |
| 9 | miss | 510.8 | 968.5 | 862.4 | +92.68% | +73.91% |
| 10 | A | 513.1 | 982.0 | 846.1 | +93.06% | +66.35% |
| 10 | D2 | 519.4 | 999.5 | 855.5 | +92.77% | +65.16% |
| 10 | dense-v2 | 309.7 | 219.5 | 95.4 | -27.12% | -70.12% |
| 10 | miss | 515.5 | 977.9 | 890.4 | +93.01% | +72.33% |

On sparse A/D2 and all-miss trees, gg took 1.84–1.93× ripgrep's elapsed time
and 1.61–1.74× GNU grep's in the paired runs. On dense-v2, gg throughput was
1.34–1.41× ripgrep's and 3.25–3.40× GNU grep's. This is a
mode-specific current-source result; it makes no before/after claim against
the older `2df306d` matrix. No code changed. The next diagnostic should profile
this exact default-regex `-o` workload with parity preflight before selecting
a search or output candidate.

The timing phase took 13.71 s for 576 launches. Reports and raw samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/report-20270102-current-source-R-o-full.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/raw-20270102-current-source-R-o-full.jsonl`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/samples-20270102-current-source-R-o-full.jsonl`

### Current-source recursive default-regex match-only profile (diagnostic, 2027-01-02)

Profiled the D2 tree from the `R-o` matrix above with gprofng 2.42 on CPU 9.
The profiler ran one worker with mmap disabled and repeated the same absolute
root 800 times. Before sampling, gg, ripgrep, and GNU grep produced identical
6,963,200-byte stdout, empty stderr, and status 0 across those root operands.
That exact parity preflight took 21.926 s. The instrumented run collected 106
ms of CPU samples in 10.722 s; the complete profile workflow took 32.672 s.
Profile timing is diagnostic and is not included in the throughput table above.

The largest exclusive samples were `regex_find_end_g5` (19.81%),
`process_line_g_828` (18.87%), `find_line_regex_match_g` (10.38%),
`find_search_match_g` (9.43%), `gs_scan_pair` (9.43%), and
`process_chunk_with_fixed_hint_g` (9.43%). `read` accounted for 8.49% and
`gs_scan_any` for 6.60%. The mode's measured sparse and miss throughput gap
remains visible in the preceding matrix, but these samples repeat the shared
regex, line-processing, read, and scan path and do not isolate a distinct
eligible Goose-side candidate. No search-code change was selected. Full
profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-regex-match-only-d2-800x-20270102.md`

### Current-source PCRE match-only throughput (2027-01-02)

Refreshed the `P-o` (`-P -o needle|target-[0-9][0-9]`) row on current source
`a88ea4e` using the same A, D2, dense-v2, and miss fixture trees as the
default-regex `R-o` measurement. gg and ripgrep used one thread with mmap
disabled; GNU grep used recursive `-r -h -o`. The complete fixture verifier
passed 144 output/stderr/status checks. The timed matrix used CPUs 9 and 10
with 24 randomized tool orders per tree and checked exact stdout, empty
stderr, and exit status on all 576 launches.

| CPU | Tree | gg MiB/s | ripgrep MiB/s | GNU grep MiB/s | gg elapsed Δ vs rg | gg elapsed Δ vs grep |
|---:|---|---:|---:|---:|---:|---:|
| 9 | A | 174.7 | 775.5 | 551.1 | +341.05% | +210.44% |
| 9 | D2 | 200.3 | 872.9 | 627.4 | +328.31% | +205.69% |
| 9 | dense-v2 | 146.1 | 337.8 | 217.9 | +122.27% | +45.81% |
| 9 | miss | 205.2 | 879.5 | 643.6 | +326.85% | +206.77% |
| 10 | A | 214.3 | 900.7 | 654.9 | +319.23% | +205.82% |
| 10 | D2 | 208.8 | 869.8 | 621.6 | +313.14% | +201.38% |
| 10 | dense-v2 | 151.1 | 323.3 | 210.7 | +122.72% | +39.27% |
| 10 | miss | 184.1 | 769.3 | 588.4 | +321.97% | +215.06% |

On sparse A/D2 and miss, gg took 4.13–4.41× as long as ripgrep and
3.01–3.15× as long as GNU grep in paired elapsed time. On dense-v2 it took
2.22–2.23× as long as ripgrep and 1.39–1.46× as long as GNU grep. This is the
current-source measurement for this mode, not a before/after claim. The
earlier exact `-P -o` profile is dominated by native PCRE2 functions; this
refresh does not isolate a distinct Goose-side candidate. Keep the rejected
native PCRE2 optimization rejected. The timing phase took 16.32s; the
exclusive scheduler waited 49.11s and ran the matrix for 16.50s. Full report
and samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/report-20270102-current-source-P-o-full-full.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/raw-20270102-current-source-P-o-full-full.jsonl`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/samples-20270102-current-source-P-o-full-full.jsonl`

### Sparse PCRE2 five-line context profile (diagnostic, 2027-01-02)

Added and test-gated `pcre2-context-c5-sparse` in the existing gprofng
workflow, using the exact `-P -n -C 5 'needle|target-[0-9]{2}'` workload from
the sparse PCRE2 C5 comparison above. On the same 24-file, 6,000,000-row,
124,906,251-byte corpus, with 20 repeats of each file operand, gg, ripgrep,
and GNU grep matched 283,378,917 stdout bytes, empty stderr, and status 0
across 480 operands before sampling. The parity preflight took 41.025 s;
gprofng 2.42 collected 221 ms of CPU samples in 22.247 s on CPU 9. The full
profile workflow took 63.295 s; the exclusive benchmark target reported
68.68 s including its wrapper.

Native `pcre2_match_8` accounted for 25.79% exclusive / 51.58% inclusive CPU,
and another static `libpcre2-8` symbol accounted for 14.93% / 17.65%.
`process_line` accounted for 13.12% exclusive / 90.05% inclusive. In
particular, `print_context_line` accounted for just 0.45% exclusive / 2.71%
inclusive. This profile does not expose a distinct Goose context-output
hotspot; the measured gap remains primarily in native matching and shared
line processing. No search-code change is selected, and the rejected native
PCRE2 optimization remains rejected. Profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-context-c5-sparse-125mb-20x-e975320-20270102.md`

### Sparse native PCRE2 P-no profile (diagnostic, 2027-01-02)

Added and test-gated `pcre2-match-only-n-sparse` for line-numbered
match-only (`-n -o -P needle|target-[0-9]{2}`). The profile used the same
24-file, 6,000,000-row, 124,906,251-byte sparse corpus and 20 repeats of each
operand. Before sampling, gg, ripgrep, and GNU grep matched 12,708,540 stdout
bytes, empty stderr, and status 0 across 480 operands. The exact parity
preflight took 28.847 s; gprofng 2.42 collected 161 ms of CPU samples in
16.277 s on CPU 9. Total workflow time was 45.145 s; the exclusive benchmark
target reported 50.22 s after an 11.52 s scheduler wait.

Native PCRE2 library samples accounted for 24.84% exclusive CPU, and
`pcre2_match_8` for another 19.25% exclusive / 52.17% inclusive. `process_line`
accounted for 13.66% exclusive / 83.23% inclusive; scanner and read functions
were each 4.35%. This does not isolate a distinct line-number or match-only
output cost. The current-source P-no throughput matrix already records exact
parity on all 1,152 timed launches and remains applicable because no search
source changed after its build revision `cfe7eb4`; its large sparse/miss and
dense gaps remain measurement evidence, not a code-change justification.
Keep the rejected native PCRE2 optimization rejected. Profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-match-only-n-sparse-125mb-20x-8f2ae1f-20270102.md`

### Sparse native PCRE2 P-bo profile (diagnostic, 2027-01-02)

Added and test-gated `pcre2-match-only-b-sparse` for byte-numbered match-only
(`-b -o -P needle|target-[0-9]{2}`). It used the same 24-file,
6,000,000-row, 124,906,251-byte sparse corpus and 20 repeats of each operand.
Before sampling, gg, ripgrep, and GNU grep matched 13,862,380 stdout bytes,
empty stderr, and status 0 across 480 operands. The parity preflight took
27.186 s; gprofng 2.42 collected 162 ms of CPU samples in 16.340 s on CPU 9.
Total workflow time was 43.549 s; the exclusive benchmark target reported
48.48 s after a 2.51 s scheduler wait.

Native PCRE2 library samples accounted for 23.46% exclusive CPU, and
`pcre2_match_8` for 21.60% exclusive / 55.56% inclusive. `process_line`
accounted for 15.43% exclusive / 85.19% inclusive. The profile does not
isolate a distinct byte-offset or match-only output cost. Existing current-
source P-bo throughput already has exact parity on all 1,152 timed launches;
no search-source changes have followed its build revision `cfe7eb4`. Retain
those measured gaps as evidence and keep the rejected native PCRE2
optimization rejected. Profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-match-only-b-sparse-125mb-20x-7acdc89-20270102.md`

### Sparse default-regex R-no/R-bo profile (diagnostic, 2027-01-02)

Added and test-gated sparse default-regex match-only profiles for line-numbered
`R-no` (`-n -o`) and byte-numbered `R-bo` (`-b -o`), using the existing
`needle|target-[0-9]{2}` alternation and the 24-file, 6,000,000-row,
124,906,251-byte false-prefix corpus. The initial 20-repeat diagnostic matched
12,708,540 and 13,862,380 stdout bytes, respectively, with empty stderr and
status 0 across 480 file operands. Its 10 ms of sampled CPU per mode was too
coarse for hotspot attribution, so a second run used 100 path repeats.

The 100-repeat parity preflight matched 63,542,700 `R-no` stdout bytes and
69,311,900 `R-bo` stdout bytes, with empty stderr and status 0 across 2,400
file operands per mode. The preflights took 27.119 s and 26.833 s. On CPU 9,
gprofng 2.42 collected 51 ms for `R-no` in 5.244 s and 49 ms for `R-bo` in
5.039 s; total workflow time was 64.301 s. These instrumented runs are
diagnostic, not throughput measurements.

The largest exclusive sample was `read` (43.14% for `R-no`, 44.90% for
`R-bo`), followed by `gs_scan_pair` (19.61%, 16.33%) and `gs_scan_any`
(5.88%, 14.29%). The match-only candidate chunk processor received 35.29%
and 28.57% inclusive CPU. The samples repeat read and shared scanning costs;
they do not isolate a distinct line-prefix, byte-prefix, or match-output
candidate. The current-source `R-no`/`R-bo` throughput rows above remain the
relevant performance measurements. No search-code change was selected.

The 20-repeat diagnostic report is
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-regex-match-only-nb-sparse-125mb-20x-301a045-20270102.md`.
The longer profile report is
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-regex-match-only-nb-sparse-125mb-100x-301a045-20270102.md`.

### Current-source default-regex full-line throughput (file sink, 2027-01-02)

Measured source `4db02503e7b0f4ea22af12cea7bfcf0dd080fd7f` with the pinned
`benchmark-pinned` target on CPU 9. Each case used 24 files × 250,000 rows
(6,000,000 rows; 124,906,251 bytes), one search thread, mmap disabled, one
warm-up, and seven warm-cache samples. The regex was
`needle|target-[0-9]{2}`; `target-42` was disabled and `nexxxxxx` occupied each
nonmatch row. A regular-file output sink includes match-output work in the
timings. Matched `/dev/null` timings are excluded because GNU grep 3.11 has a
fast path for stdout directed to `/dev/null`; on this workload it stopped
after the first matching line per file. The all-miss case cannot take that
path, but all three rows below use the file sink for consistent measurement.

Before timing, the benchmark checked sorted stdout byte-for-byte across gg,
ripgrep, and GNU grep, required empty stderr, and checked matching exit
statuses. Sparse and dense output returned status 0; the all-miss case
returned status 1. Fixed-string and context controls passed the same checks.

| Workload | Regex matches | Sorted stdout bytes | gg default median (ms) | ripgrep median (ms) | GNU grep median (ms) |
|---|---:|---:|---:|---:|---:|
| Sparse hit (`needle` every 128 rows) | 46,875 | 3,039,063 | 49.266 | 45.915 | 134.037 |
| Dense hit (`needle` every 2 rows) | 3,000,000 | 194,500,001 | 523.698 | 704.683 | 658.045 |
| All miss | 0 | 0 | 48.009 | 37.792 | 128.713 |

On sparse input gg was about 7% slower than ripgrep and their timing ranges
overlapped. Dense medians favored gg, but the samples were highly variable:
the default regex range was 443–664 ms for gg, 658–850 ms for ripgrep, and
615 ms–23.2 s for GNU grep. Treat the dense result as inconclusive and do not
claim a performance win from it. On all-miss input gg was about 27% slower
than ripgrep while remaining faster than GNU grep; the ranges were nearly
separated. The miss result is the next profile candidate because it isolates
scanning with no match-output work. No search code changed in this comparison.
The pinned runs took 16.53 s (sparse), 378.82 s (dense), and 13.79 s (miss).

Per-case reports with raw samples and parity details:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-regex-full-line-sparse-125mb-file-sink-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-regex-full-line-dense-125mb-file-sink-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-current-regex-full-line-miss-125mb-file-sink-20270102.md`

### All-miss default-regex full-line profile (diagnostic, 2027-01-02)

Added and test-gated the `regex-all-miss` gprofng mode in `23d3cde`. It uses
the same current-source full-line regex workload above: 24 files × 250,000
rows (6,000,000 rows; 125,000,001 bytes), `needle|target-[0-9]{2}`, no true
match tokens, and the `nexxxxxx` false-prefix on every row. The profile ran on
CPU 9 with 100 repeats of each file operand (2,400 operands). The exact parity
preflight matched 0 stdout bytes, empty stderr, and exit status 1 across gg,
ripgrep, and GNU grep; the preflight took 18.965 s.

GNU gprofng 2.42 collected 35 ms of CPU samples during a 3.580 s collection;
the full profile workflow took 22.583 s. `read` accounted for 60.00% of the
samples, `gs_scan_pair` 22.86%, and `gs_scan_any` 11.43%. With only 35 ms of
sampled CPU, treat these percentages as coarse. They do not isolate a distinct
source-level optimization candidate; no search-code change was selected. The
all-miss throughput gap recorded above remains open. Sparse PCRE2 `-o`
profiling is recorded below; the diagnostic did not isolate a source-level
optimization candidate.

Profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-regex-full-line-all-miss-120mb-20270102.md`

### Sparse PCRE2 match-only profile (diagnostic, 2027-01-02)

Added and test-gated the `pcre2-match-only-sparse` gprofng mode in `3741127`.
The run used the existing 24-file sparse corpus (6,000,000 rows;
124,906,251 bytes), `needle|target-[0-9]{2}`, disabled `target-42`, and the
`nexxxxxx` false-prefix on every non-hit row. It repeated each of the 24 file
operands 20 times (480 operands total) on CPU 9 with warm cache. Before
sampling, gg, ripgrep, and GNU grep matched 6,562,500 stdout bytes, empty
stderr, and exit status 0; the parity preflight took 24.042 s.

GNU gprofng 2.42 collected 154 ms of CPU samples during a 15.550 s collection;
the complete workflow took 39.609 s. `pcre2_match_8` accounted for 29.22% of
exclusive and 53.90% of inclusive CPU. Other visible costs included
`find_search_match` (9.74% exclusive), chunk and line processing (8.44% each),
`find_line_regex_match` (7.14%), `gs_scan_any` (5.19%), and `read` (4.55%). The
native PCRE2 matcher is the largest sampled cost; the short sample does not
isolate a distinct Goose-side match-output hotspot. Treat this as diagnostic,
not a throughput result. The saved P-o throughput matrix remains applicable:
search source is unchanged since `a88ea4e`. No source optimization was
selected. The shared worktree had concurrent profiler-harness edits, but no
`src/` changes; the sampled executable was current at `3741127`.

Profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-match-only-sparse-125mb-20x-20270102.md`

### Recursive PCRE2 match-only profile (diagnostic, 2027-01-02)

Added and test-gated `recursive-pcre2-match-only` in `b1a8d10`, then profiled
the exact recursive `P-o` workload from the current-source throughput matrix:
`-o -P 'needle|target-[0-9][0-9]'` on the D2 tree regenerated from the saved
fixture generator. The 16-file tree is 8,388,608 bytes and has the matrix SHA-256
`dc2633ba171d829b6ea6569550579063db7f336246ada72a23276cc9c1d9290f`. gg and
ripgrep used one thread with mmap disabled; GNU grep used recursive PCRE2
`-r -h -P -o`. Each tool received the same root 800 times on CPU 9.

Before sampling, the tools matched 6,963,200 stdout bytes, empty stderr, and
exit status 0 across all 800 root operands. The exact parity preflight took
33.344 s. GNU gprofng 2.42 collected 247 ms of CPU samples in a 24.805 s
collection; the complete workflow took 58.168 s. Two native PCRE2 symbols
accounted for 46.16% exclusive CPU and `pcre2_match_8` another 28.74%.
`process_line_g` accounted for 5.67%, while `gripgrep_pcre2_find_g` accounted
for 0.81%. This confirms the large measured PCRE2 `-o` gap remains centered in
native matching; it does not select a distinct Goose-side optimization.
Keep the rejected native PCRE2 optimization rejected. The throughput goal
remains open for another independently measured mode.

Profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-pcre2-match-only-d2-800x-20270102.md`

### Recursive PCRE2 all-miss profile (diagnostic, 2027-01-02)

Profiled the current-source recursive PCRE2 match-only path (`-o -P
'needle|target-[0-9][0-9]'`) on the preserved 16-file, 8,388,608-byte `miss`
tree. Its SHA-256 is
`32d6f2848b2a69989d981457c91ae20e421fccccc4a678f06c589cacf405d078`, matching
the tree used by the current-source `P-o` throughput matrix. The exact old
PCRE2 miss profile used source `23e8338`; `src/` changed by 312 insertions and
41 deletions through
`cfe7eb4`. `git diff --quiet cfe7eb4 HEAD -- src` confirms no later search
source changes. The matrix shows gg took 4.18–4.29× as long as ripgrep and
3.14–3.20× as long as GNU grep on this all-miss tree. This is a diagnostic
profile, not a new timing comparison.

Each tool received the same recursive root 800 times on CPU 9. Before
sampling, gg, ripgrep, and GNU grep matched 0 stdout bytes, empty stderr, and
exit status 1 across all 800 root operands; exact parity preflight took
32.725 s. GNU gprofng 2.42 collected 246 ms of CPU samples during a 24.708 s
collection. The complete profile workflow took 57.453 s; the exclusive
benchmark target reported 58.01 s.

Two native PCRE2 symbols accounted for 58.13% exclusive CPU, with a third
native PCRE2 symbol at 11.38%; `gripgrep_pcre2_find_g` accounted for 0.41%
exclusive CPU. The all-miss profile therefore repeats the native matcher
finding and does not isolate a distinct Goose-side optimization. Keep the
rejected native PCRE2 optimization rejected and make no source change.

Profile report:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-pcre2-match-only-miss-8m-800x-20270102.md`

### Sparse PCRE2 digit-pair count profile (diagnostic, 2027-01-02)

Profiled `-c -H -P 'target-[0-9]{2}'` on the 24-file, 6,000,000-row,
131,000,001-byte high-collision corpus: `target-42` every 128 rows and
`target-4x` on each non-hit row. Each tool received the same 4,800 file
operands. Exact stdout parity was 254,400 bytes across grip/gg, ripgrep, and
GNU grep; all stderr was empty and all exit statuses were 0. The preflight took
120.263 s. GNU gprofng 2.42 collected 250 ms of CPU samples over 25.211 s; the
complete profile workflow took 145.524 s and the exclusive target took 150.61
s.

The helper-enabled build switches this supported ASCII digit-pair count
pattern from `-P` to its default-engine path in `compile_search_expression`.
The profile therefore showed `regex_find_end_g5` at 57.60% exclusive CPU,
`read` at 20.00%, `gs_scan_pair` at 14.80%, and `gs_scan_any` at 4.00%; it did
not show native `pcre2_match_8`. The 200-repeat run collected enough samples to
confirm the regex end-search, read, and scanner costs. The first 20-repeat run
collected only 27 ms and is retained as low-resolution evidence. No distinct
count-output hotspot was isolated, so this profile selects no source change;
the wider parity-gated throughput queue remains open.

Profile reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-digit-pair-count-sparse-125mb-20x-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-pcre2-digit-pair-count-sparse-125mb-200x-20270102.md`

### Sparse PCRE2 digit-pair count throughput (2027-01-02)

Measured the helper-enabled `-P -c 'target-[0-9]{2}'` path on the same
24-file, 6,000,000-row, 131,000,001-byte corpus used by the diagnostic profile:
`target-42` every 128 rows and `target-4x` on every other row. Each tool read
the same 480 file operands (2,620,000,020 corpus bytes per tool). Exact stdout
parity was 27,360 bytes with 937,500 matching lines counted; stderr was empty
and exit status was 0 for grip/gg, ripgrep 16.0.0, and GNU grep 3.11. Settings
were `LC_ALL=C`, warm cache, CPU 9, one worker, one warmup, seven samples, and
deterministically rotated tool order.

| Tool | Median | Range | Throughput |
|---|---:|---:|---:|
| grip/gg | 2,493.559 ms | 2,400.943–2,653.566 ms | 1,002.0 MiB/s |
| ripgrep | 4,909.794 ms | 4,719.424–5,233.979 ms | 508.9 MiB/s |
| GNU grep | 4,420.399 ms | 4,381.217–4,464.318 ms | 565.2 MiB/s |

On this exact workload, gg used 50.8% of ripgrep's median time and 56.4% of
GNU grep's. This mode does not show a current throughput gap, so no source
change was selected. The wider parity-gated throughput queue remains open.
Fixture generation took 3.267 s, the parity preflight 11.963 s, and timed
samples 83.468 s; the complete workflow took 111.109 s.

Report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-count-sparse-125mb-20x-20270102.md`.

### Recursive default-regex all-miss profile (diagnostic, 2027-01-02)

Profiled recursive default-regex match-only (`-o
needle|target-[0-9][0-9]`) on the preserved 16-file, 8,388,608-byte `miss`
tree from the current-source `R-o` matrix. Its SHA-256 is
`32d6f2848b2a69989d981457c91ae20e421fccccc4a678f06c589cacf405d078`. The
matrix source was `eedc13b`; `src/` is unchanged through current source
`41b60a9`.

The saved fixture verifier passed all 144 output/stderr/status checks. Before
sampling, gg, ripgrep, and GNU grep matched 0 stdout bytes, empty stderr, and
exit status 1 across the same 800 root operands; the parity preflight took
18.260 s. GNU gprofng 2.42 collected 88 ms of CPU samples in an 8.928 s
collection; the complete profile workflow took 27.208 s.

The largest exclusive samples were `regex_find_end_g5` (25.00%),
`process_line_g_828` (18.18%), `read` (12.50%), and
`find_search_match_g` (11.36%). `gs_scan_pair` and `gs_scan_any` accounted for
7.95% and 5.68%. As in the D2 hit profile, the samples show shared regex,
line-processing, read, and scanner costs without isolating a separate output
hotspot. No source change was selected; the measured sparse and all-miss R-o
throughput gap remains open for later candidate work.

Profile report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-regex-match-only-miss-8m-800x-20270102.md`.

### Recursive PCRE2 dense-v2 match-only profile (diagnostic, 2027-01-02)

Profiled current-source recursive PCRE2 match-only (`-o -P
needle|target-[0-9][0-9]`) on the preserved 16-file, 8,388,608-byte dense-v2
tree from the current-source `P-o` matrix. Its tree hash is
`4d853b03f3821d533c1f9d9b64cd274bf5c4833fdbf3cf2ddde03d6e5101dd86`. The
matrix source `a88ea4e` has no later `src/` changes through profile source
`a89e0e3`. The existing throughput matrix measured 146.1 MiB/s for gg,
337.8 MiB/s for ripgrep, and 217.9 MiB/s for GNU grep on CPU 9; this profile
is diagnostic and not a throughput measurement.

The saved fixture verifier passed all 144 output/stderr/status checks. Before
sampling, gg, ripgrep, and GNU grep matched 222,822,400 stdout bytes, empty
stderr, and exit status 0 across the same 200 root operands; parity took
16.859 s. GNU gprofng 2.42 collected 86 ms of CPU samples in an 8.769 s
collection; the full workflow took 25.644 s.

The largest exclusive samples were `pcre2_match_8` (23.26%) and two PCRE2
shared-library functions (18.60% and 13.95%). Goose's
`find_line_regex_match` and `print_only_matching` each accounted for 5.81%
exclusive, while `gripgrep_pcre2_find` accounted for 1.16%. The sampled time
remains concentrated in native PCRE2 and shared line processing; it does not
isolate a distinct Goose-side candidate. No source change was selected, and
the rejected native PCRE2 optimization remains rejected.

Profile report: `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-pcre2-match-only-dense-v2-8m-200x-20270102.md`.

### Recursive fixed dense-v2 match-only profile (diagnostic, 2027-01-02)

Profiled current-source recursive fixed match-only (`-F -o -e needle -e
target-42`) on the same preserved dense-v2 tree and fixture hash as the PCRE2
profile above. The source matches the current fixed `-o` throughput matrix at
`34a1a81`; no later search-source changes occurred through profile source
`1db5627`. The measured matrix rates were 339.8/354.3/497.7 MiB/s for
gg/ripgrep/GNU grep on CPU 9 and 336.2/371.9/514.9 MiB/s on CPU 10. The saved
fixture verifier passed all 144 output/stderr/status checks.

A 200-root run passed exact parity with 222,822,400 stdout bytes, empty
stderr, and exit status 0; it collected 40 ms of CPU samples in a 4.086 s
collection, too little to rank nearby functions. The 400-root repeat matched
445,644,800 stdout bytes, empty stderr, and status 0; parity took 20.992 s.
Gprofng 2.42 collected 75 ms of CPU samples in 7.733 s, and the full workflow
took 28.743 s.

The largest exclusive samples in the 400-root run were `process_line` at
17.33%, `regex_find_end` at 16.00%, `find_line_regex_match` and
`find_search_match` at 10.67% each, `print_only_matching` at 8.00%, and
`gs_scan_pair` at 5.33%. The cost is spread across matching, line processing,
scanning, and output; this does not isolate a distinct candidate. No source
change was selected. The script and regression test now label successful
recursive profiles `recursive match-only`, so dense fixtures are not
misreported as high-collision. The rejected fixed matcher and output-path
optimizations remain parked.

Profile reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-fixed-match-only-dense-v2-8m-200x-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-fixed-match-only-dense-v2-8m-400x-20270102.md`

### Recursive default-regex plain match-only selector candidate (rejected, 2027-01-02)

The sparse and all-miss recursive `R-o` profiles showed repeated line and
regex work but no output-only hotspot. The existing regex chunk-candidate
route was already used for numbered and byte-offset `-o`; plain `-o` remained
on the per-line path. A test-first candidate enabled that existing route for
eligible plain default-regex match-only searches. The candidate changed only
selector eligibility and reused the existing chunk search and line printer.

The baseline was `23411aa`; the candidate was built from the same source with
only that selector change. The exact preserved 8 MiB `A`, `D2`, `dense-v2`, and
`miss` trees were used with pattern `needle|target-[0-9][0-9]`, one worker,
mmap disabled, and `C.UTF-8`. The fixture verifier passed 144 parity checks.
The paired run used CPUs 9 and 10, all 24 randomized orders of baseline,
candidate, ripgrep, and GNU grep for each tree, and checked exact stdout,
stderr, and exit status on every timed launch (768 launches).

| CPU | Tree | Baseline median | Candidate median | Candidate paired elapsed change |
|---:|---|---:|---:|---:|
| 9 | A | 14.536 ms | 7.957 ms | -45.57% |
| 9 | D2 | 15.197 ms | 8.483 ms | -44.43% |
| 9 | dense-v2 | 22.548 ms | 26.915 ms | +19.62% |
| 9 | miss | 13.709 ms | 7.012 ms | -49.27% |
| 10 | A | 14.405 ms | 7.957 ms | -45.11% |
| 10 | D2 | 13.923 ms | 7.590 ms | -45.46% |
| 10 | dense-v2 | 21.491 ms | 25.711 ms | +19.96% |
| 10 | miss | 13.960 ms | 7.331 ms | -47.89% |

The broad selector expansion materially improved both sparse trees and the
all-miss tree, but regressed dense-v2 by about 20% on both CPUs. It fails the
dense-control gate, so the source selector change was removed. The plain
default-regex `-o` CLI parity cases remain as characterization coverage. Do
not retry this unconditional selector expansion. A density-aware fallback
would be a different candidate and needs a new design that preserves dense
throughput before any implementation.

The comparison completed all 768 timed launches and wrote the raw samples,
then its report-generation stage failed because the baseline binary's
`--version` query returned status 2. No measurement or parity run was lost;
the version-query handling was corrected to record the status without failing
the comparison. Full per-launch samples are retained at
`/home/kyz/.local/state/codex/benchmarks/gripgrep-match-only-high-collision-20261231/selector-raw-20270102-r-o-selector.jsonl`.

### Recursive fixed all-miss match-only profile (diagnostic, 2027-01-02)

Profiled current-source recursive fixed match-only (`-F -o -e needle -e
target-42`) on the preserved 16-file, 8,388,608-byte `miss` tree from the
current-source F-o matrix. Its SHA-256 is
`32d6f2848b2a69989d981457c91ae20e421fccccc4a678f06c589cacf405d078`. The
matrix source `34a1a81` has no later search implementation changes through
profile source `23411aa`. The existing throughput results on CPU 9 were
503.0/1,636.3/1,149.3 MiB/s for gg/ripgrep/GNU grep; CPU 10 measured
457.2/1,481.4/1,033.9 MiB/s. This shows a substantial gap for this exact
all-miss workload; the profile itself is diagnostic, not a throughput run.

The saved fixture verifier passed all 144 output/stderr/status checks. Before
sampling, gg, ripgrep, and GNU grep matched zero stdout bytes, empty stderr,
and exit status 1 across the same 800 root operands; parity took 15.072 s.
GNU gprofng 2.42 collected 95 ms of CPU samples in a 9.628 s collection; the
full profile workflow took 24.721 s. The shared heavy slot waited 157.66 s
before the target ran for 25.31 s.

The largest exclusive samples were `regex_find_end` (25.26%),
`process_line` (18.95%), `gs_scan_any` (10.53%),
`process_chunk_with_fixed_hint` (9.47%), and `find_search_match` and
`gs_scan_pair` (7.37% each). These samples point to shared regex-end search,
line processing, and scanning costs, without isolating a distinct candidate.
No source change was selected; keep the rejected shared-scan candidates
parked until new evidence identifies a separate mechanism.

Profile report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-fixed-match-only-miss-8m-800x-20270102.md`.

### Recursive fixed high-collision match-only profile (diagnostic, 2027-01-02)

Profiled the recursive fixed match-only path (`-F -o -e needle -e target-42`)
on the preserved 16-file, 8,388,608-byte `A` tree. The profile used source
`18176f0`, CPU 9, and 800 repeats of the same root path. The current-source
throughput matrix at `34a1a81` has no intervening search-source changes through
`18176f0` or the current documentation-only `532ae7b`. On CPU 9, gg/ripgrep/GNU
grep measured 428.6/1,394.7/979.4 MiB/s for this exact workload; the full
matrix passed exact stdout/stderr/exit-status parity for all 576 timed launches.

The profile's preflight matched 6,963,200 stdout bytes, empty stderr, and
status 0 across the same 800 root operands. GNU gprofng 2.42 collected 92 ms
of CPU samples in 9.316 s; the full profile workflow took 23.923 s. The heavy
target took 310.19 s overall because it rebuilt the main binary and both
PCRE2 variants. The largest exclusive samples were `process_line` and
`regex_find_end` (19.57% each), `find_line_regex_match` (14.13%),
`process_chunk_with_fixed_hint` (11.96%), and `gs_scan_any` (8.70%).
`print_only_matching` was 1.09%. The profile repeats shared line, regex-end,
and chunk costs seen in the dense and all-miss fixed profiles; it isolates no
new Goose-side bottleneck, so no source change was selected. Keep all rejected
shared-scan candidates parked.

Profile report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-fixed-match-only-a-8m-800x-20270102.md`.

### Recursive default-regex high-collision match-only profile (diagnostic, 2027-01-02)

Profiled recursive default-regex match-only (`-o needle|target-[0-9][0-9]`)
on the same preserved 16-file, 8,388,608-byte `A` tree. The profile used
source `01616b8`, CPU 9, and 800 repeats of the same root path. The current
R-o throughput matrix used source `f5c9954`; no search-source changes occurred
through `01616b8`. CPU 9 measured 464.1/873.3/744.3 MiB/s for gg/ripgrep/GNU
grep. The full matrix passed exact stdout, stderr, and exit-status parity on
all 576 timed launches.

The profile preflight matched 6,963,200 stdout bytes, empty stderr, and status
0 across the same 800 operands. GNU gprofng 2.42 collected 92 ms of CPU
samples in 9.330 s; the profile workflow took 28.623 s. The heavy target took
29.22 s using `PROFILE_BUILD_TARGET=build-main`, compared with 310.19 s for
the prior fixed profile that rebuilt both unused PCRE2 variants; this saved
280.97 s. The largest exclusive samples were `regex_find_end` (25.00%),
`process_line` (15.22%), `process_chunk_with_fixed_hint` (13.04%),
`find_search_match` and `gs_scan_any` (9.78% each), and `gs_scan_pair`
(8.70%). `find_line_regex_match` and `read` were 7.61% each. The result
repeats shared regex-end, line-processing, and scan costs, with no distinct
output-only hotspot. No source change was selected; keep the rejected plain
regex selector expansion out because it regressed dense-v2 by about 20%.

Profile report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-regex-match-only-a-8m-800x-20270102.md`.

### Recursive PCRE2 high-collision match-only profile (diagnostic, 2027-01-02)

Profiled recursive PCRE2 match-only (`-o -P needle|target-[0-9][0-9]`) on the
same preserved 16-file, 8,388,608-byte `A` tree used by the current-source
`P-o` throughput matrix. The profile used source `0e65c71`; the matrix used
`a88ea4e`, and `src/` is unchanged between them. On CPU 9, the matrix measured
174.7/775.5/551.1 MiB/s for gg/ripgrep/GNU grep. The full two-CPU matrix passed
exact stdout, stderr, and exit-status parity on all 576 timed launches.

The profile repeated the same root 800 times on CPU 9. Its parity preflight
matched 6,963,200 stdout bytes, empty stderr, and status 0 in 38.911 s. GNU
gprofng 2.42 collected 286 ms of CPU samples; collection and report took
28.864 s, and the profile workflow took 67.800 s. Native PCRE2 symbols led:
`pcre2_match_8` accounted for 30.77% exclusive CPU and two other native
symbols for 27.62% and 13.99%. The Goose wrapper `gripgrep_pcre2_find`
accounted for 0.35%; `print_only_matching` received no exclusive samples. This
repeats the native-matcher result from D2, dense-v2, and all-miss profiles and
does not isolate a new Goose-side candidate. No source change was selected;
keep the rejected native PCRE2 optimization rejected.

The exclusive heavy target waited 440.93 s for a scheduler slot and ran for
68.54 s. Profile report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-pcre2-match-only-a-8m-800x-20270102.md`.

### Recursive default-regex dense-v2 match-only profile (diagnostic, 2027-01-02)

Profiled the current-source recursive default-regex match-only path
(`-o needle|target-[0-9][0-9]`) on the preserved 16-file, 8,388,608-byte
`dense-v2` tree (SHA-256
`4d853b03f3821d533c1f9d9b64cd274bf5c4833fdbf3cf2ddde03d6e5101dd86`). The
profile used source `8475a14`; the current `R-o` matrix used `f5c9954`, and no
search-source changes occurred between them. On CPU 9 the matrix measured
300.1/223.6/88.2 MiB/s for gg/ripgrep/GNU grep, with 1,114,112 output bytes
per root. The full matrix passed exact stdout, stderr, and exit-status parity
on all 576 timed launches.

The 200-root parity run matched 222,822,400 stdout bytes, empty stderr, and
status 0; gprofng collected 38 ms of CPU samples in 3.934 s and the workflow
took 21.138 s. That sample was too small to rank functions, so one equivalent
400-root follow-up was run. It matched 445,644,800 stdout bytes, empty stderr,
and status 0 in 34.237 s; gprofng 2.42 collected 79 ms in an 8.164 s
collection. The full workflow took 42.418 s and the heavy target 43.25 s with
no scheduler wait.

The largest exclusive samples were `regex_find_end` (16.46%), `process_line`
(13.92%), `find_line_regex_match` (12.66%), `read` (10.13%), and
`find_search_match` and `print_only_matching` (8.86% each). The output printer
is visible but does not dominate the shared regex and line-matching path; no
distinct actionable output cost emerged. No source change was selected. Keep
the plain-regex selector expansion rejected because its sparse gains came
with about a 20% dense-v2 regression. Reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-regex-match-only-dense-v2-8m-200x-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-recursive-regex-match-only-dense-v2-8m-400x-20270102.md`

### Fixed case-insensitive match-only throughput (2027-01-02)

Measured `-F -i -o needle` on the current `build/gg` from `e8e9bf0` and
compared it with the `5630564` baseline, ripgrep, and GNU grep. The executable
was built at 17:48:47 SGT, before the checkout's later PCRE2 runtime-source
edit; those unrelated PCRE2 edits were not included in this binary and do not
affect the measured fixed-search route. Runs used CPU 9, one thread, no mmap,
24 ordered files, and three rounds of seven rotated samples per tool. The
corpora used uppercase `NEEDLE` hit tokens with a lowercase pattern so the
case-insensitive path and match output casing were exercised. All preflight
and timed runs preserved exact stdout bytes, empty stderr, and expected exit
status.

| Workload | Input / output bytes | Baseline ms | gg ms / MiB/s | rg ms / MiB/s | GNU grep ms / MiB/s |
|---|---:|---:|---:|---:|---:|
| Sparse high-collision, 59,405 matches | 124,881,191 / 415,835 | 298.943 | 291.879 / 408.0 | 49.491 / 2,406.4 | 101.584 / 1,172.4 |
| Dense, 3,000,000 matches | 119,000,001 / 21,000,000 | 523.399 | 431.077 / 263.3 | 640.659 / 177.1 | 287.606 / 394.6 |
| All miss, false-prefix control | 125,000,001 / 0 | 292.352 | 286.454 / 416.2 | 34.240 / 3,481.6 | 95.855 / 1,243.6 |

The `gg` medians were 1.72%, 18.09%, and 1.26% faster than the baseline for
sparse, dense, and miss respectively; these are version comparisons and do
not isolate a single change. Sparse `gg` was 5.90× slower than `rg` and 2.87×
slower than GNU grep. Miss `gg` was 8.37× slower than `rg` and 2.99× slower
than GNU grep. Dense `gg` was 1.49× faster than `rg`, but 1.50× slower than
GNU grep. This identifies the sparse and miss fixed-fold match-only path as a
throughput gap while retaining dense output as a required control. The
follow-up profiles and candidate comparison are recorded below.

Full report and raw samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-fixed-fold-20270102-175904.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-fixed-fold-20270102-175904.jsonl`

### Folded pair scan for case-insensitive fixed match-only (2027-01-02)

The sparse, dense, and all-miss `-F -i -o` profiles sampled 60, 92, and
62 ms of CPU. Match search and per-line processing led the sparse and miss
profiles; dense added a 16.3% match-only printer share. The 1-repeat sparse
pilot sampled only 2 ms and was excluded. The diagnostic profiles ran on the
pre-candidate fixed-search source at `0585be8`; concurrent PCRE2-only edits
were later published as `1976fd7` and do not change this fixed route.

The existing sparse fixed match-only selector previously excluded
case-insensitive patterns, despite the chunk candidate loop already having a
folded-pair probe and full-matcher fallback. The selector now admits the
case-insensitive case when the existing simple-search gates pass. It retains
the normal match-only printer and does not change count, multi-pattern,
multiline, or other ineligible routes.

Characterization covers sparse mixed-case matches and false prefixes across
the 512 KiB chunk boundary, dense match output, all-miss status, numbered byte
offsets, CRLF records, and NUL-delimited records. `test-internals` asserts
selector eligibility for folded fixed `-o` with and without line/byte numbers.
`make format-check`, `make test-internals`, and `make test-match-only-output`
passed; output, stderr, and status match ripgrep on the focused CLI fixtures.

Compared candidate source against the immediately preceding `1976fd7`,
ripgrep 16.0.0, and GNU grep 3.11. Runs used CPU 9, one thread, no mmap, 24
explicit files, 250,000 rows per file, three rounds of seven rotated warm
samples, and exact output/stderr/status parity for all preflights and timed
launches.

| Case | Input / output bytes | Baseline ms / MiB/s | Candidate ms / MiB/s | rg ms / MiB/s | GNU grep ms / MiB/s |
|---|---:|---:|---:|---:|---:|
| Sparse high-collision, 59,405 matches | 124,881,191 / 415,835 | 298.256 / 399.3 | 49.322 / 2,414.7 | 49.730 / 2,394.8 | 102.415 / 1,162.9 |
| Dense, 3,000,000 matches | 119,000,001 / 21,000,000 | 444.461 / 255.3 | 373.149 / 304.1 | 659.626 / 172.0 | 286.843 / 395.6 |
| All miss, false-prefix control | 125,000,001 / 0 | 282.015 / 422.7 | 39.189 / 3,041.9 | 34.519 / 3,453.5 | 93.410 / 1,276.2 |

The candidate was 83.39% faster than the immediate baseline on sparse input,
16.94% faster on dense, and 86.04% faster on miss. Sparse throughput was
within 0.82% of ripgrep; miss remains 18.71% slower than ripgrep. Dense
throughput improved while remaining 26.59% slower than GNU grep, so the
measured dense control did not regress. Keep this mode-specific change; these
results do not establish gains for other search modes.

Profile reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-fold-match-only-sparse-20x-current-20270102-1841.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-fold-match-only-dense-20x-current-20270102-1844.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-fixed-fold-match-only-miss-20x-current-20270102-1845.md`

Candidate comparison and raw samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-fixed-fold-20270102-190636.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-single-literal-fixed-match-only-20270101/single-literal-fixed-match-only-candidate-fixed-fold-20270102-190636.jsonl`

### Current fixed-fold match-only all-miss profile (diagnostic, 2027-01-02)

Profiled the published `9e73605` `-F -i -o NEEDLE` path on the 125,000,001-byte
all-miss corpus with the `nexxxxxx` false-prefix on every row. The fixture had
24 files and 6,000,000 rows; the profile repeated those file operands 200 times
on CPU 9 with warm cache. Before sampling, grip/gg, ripgrep, and GNU grep
matched 0 stdout bytes, empty stderr, and exit status 1 across all 4,800 file
operands.

GNU gprofng 2.42 collected 75 ms of CPU samples during a 7.598 s instrumented
run. Exclusive samples were `read` 61.33%, `gs_scan_pair` 21.33%, and
`gs_scan_any` 12.00%. An initial 20-repeat pilot collected only 7 ms and was
too small to rank; it is retained only as a cost note. The 200-repeat profile
workflow took 43.050 s and the exclusive target took 47.66 s with no scheduler
wait. The sampling result shows input reads and scanning dominate this
all-miss mode, but does not isolate a new Goose-side optimization. Keep the
published candidate, do not revive rejected scanner changes, and require new
evidence before selecting another candidate.

Profile report:
`/home/kyz/go/src/gripgrep/build/.codex-checklists/gripgrep-fixed-fold-match-only-miss-postscan-200x-20270102.md`.

## Fixed-fold numbered match-only comparison (2027-01-02)

Measured the published case-insensitive fixed match-only route with both line
and byte prefixes (`-F -i -n -b -o needle`). The exact Goose sources were
baseline `1976fd7` and candidate `9e73605`; current `src/` is unchanged from
the candidate. All tools used one search thread and `LC_ALL=C`. Goose and
ripgrep disabled mmap. GNU grep has no equivalent mmap switch.

The deterministic corpus had 24 explicit files with 250,000 rows each. Every
row contained uppercase `NEEDLE` or the near-prefix `nexxxxxx`. Sparse input
matched every 101 rows; dense input matched every second row; the miss control
had no true matches. The near-prefix appeared on every nonmatching row. Each
workload was checked for exact stdout, empty stderr, and exit-status parity
across both Goose sources, ripgrep, and GNU grep before timing. Every timed
launch rechecked expected status and empty stderr. Three rounds of seven
samples per tool used rotated tool order; reported times are median-of-round
medians.

| Case | Input bytes | Output bytes | Baseline ms / MiB/s | Candidate ms / MiB/s | rg ms / MiB/s | GNU grep ms / MiB/s |
|---|---:|---:|---:|---:|---:|---:|
| Sparse, 59,405 matches | 124,881,191 | 1,980,667 | 297.254 / 400.7 | 289.957 / 410.7 | 56.184 / 2,119.7 | 3.115 / 38,227.0 |
| Dense, 3,000,000 matches | 119,000,001 | 99,994,312 | 489.916 / 231.6 | 473.786 / 239.5 | 963.731 / 117.8 | 3.038 / 37,353.5 |
| All miss, false prefix | 125,000,001 | 0 | 290.436 / 410.4 | 286.549 / 416.0 | 40.530 / 2,941.3 | 124.482 / 957.6 |

Candidate median-of-rounds changed by -2.45% sparse, -3.29% dense, and -1.34%
miss against baseline. Paired per-round changes were -1.89%, +0.17%, and
-3.22% sparse; -0.99%, -3.42%, and -6.74% dense; and -1.34%, +5.79%, and
-10.39% miss. Treat these small, mixed fixed-fold differences as no separate
numbered-mode gain. Candidate elapsed time remained 5.16× ripgrep on sparse
and 7.07× on miss; it was 50.84% lower than ripgrep on dense. It was slower
than GNU grep in all three timed runs. Timed stdout went to `/dev/null`; the
preflight captured stdout and checked exact bytes. No new source change was
selected from this screen.

The coordinated benchmark waited 21.15 s and ran for 281.32 s, including both
exact-source Goose builds. Full report and 264 raw warm-up/timed records are
kept locally at `build/.codex-checklists/gripgrep-fixed-fold-numbered-9e73605-20270102-195431.md`
and its `.tsv` sidecar.

### Current-source fixed-fold numbered profile (2027-01-02)

GNU gprofng 2.42 profiled the `-F -i -n -b -o NEEDLE` route on CPU 9 with the
published `de47cb1` search source; the `src/` tree matched that commit. Only
the profiling harness, its test and help entry, and this report changed. Each
warm-cache run used the same 24-file, 6,000,000-row
corpus, 20 repeated path passes (480 operands), and a `nexxxxxx` near-prefix on
every non-hit row. An initial one-pass pilot collected only 3–4 ms of CPU
samples, so it was not used to rank functions.

Before sampling, grip/gg, ripgrep, and GNU grep had exact stdout, empty-stderr,
and exit-status parity: sparse (needle every 101 rows) matched 25,356,140 bytes
and exited 0; dense (every second row) matched 1,279,886,240 bytes and exited
0; the near-prefix-only miss control matched 0 bytes and exited 1. The
20-repeat profiles collected 64 ms sparse, 100 ms dense, and 58 ms miss CPU.
Sparse and miss were led by line processing, literal search, and chunk
processing. Dense samples were 28% literal search, 23% line processing, 13%
chunk processing, 10% match-only printing, and 4% integer formatting
(`gs_fmt_u64`). This does not isolate a numbering-specific cost; no source
candidate was selected. The parity preflight and collection/report stages took
10.671 s + 6.508 s sparse, 55.865 s + 10.294 s dense, and 10.267 s + 5.907 s
miss. The coordinated targets ran 22.54 s, 71.78 s, and 20.91 s respectively.

The three full profiles are retained locally under
`build/.codex-checklists/gripgrep-fixed-fold-numbered-{sparse,dense,miss}-20x-20270102.md`.

## Cross-mode source controls after folded fixed match-only (2027-01-02)

Compared exact source snapshots `1976fd7` and `9e73605` after the fixed
case-insensitive match-only selector change. The run used CPU 24, 24 files ×
250,000 rows (124,904,859 bytes), one warm-up and three alternating rounds of
seven warm-cache samples, with a regular-file output sink. It covered explicit
`-j4` fixed, regex, and `-C 1` context, plus default-thread fixed and regex.
The preflight matched fixed, regex, and context output across both Goose
builds, ripgrep, and GNU grep: 59,405 fixed lines, 83,073 regex lines, and
237,618 context lines (4,940,880 bytes), with empty stderr and matching exit
status.

| Mode | Baseline median (ms) | Candidate median (ms) | Change |
|---|---:|---:|---:|
| Fixed `-j4` | 52.696 | 55.159 | +4.7% |
| Default fixed | 43.479 | 43.561 | +0.2% |
| Regex `-j4` | 62.831 | 62.553 | -0.4% |
| Default regex | 50.832 | 49.653 | -2.3% |
| Context `-C 1` | 76.970 | 74.046 | -3.8% |

The explicit fixed `-j4` median was slower in all three paired rounds
(+1.3%, +9.5%, and +4.7%); default fixed was essentially flat, while the
regex and context controls did not regress. This leaves a mode-specific fixed
control to monitor and does not show a broad regression from the selector
change.

On the same 12,500-visible-entry traversal fixture, ignore walking changed
from 24.525 to 24.123 ms (-1.6%). Default enumeration changed from 23.929 to
23.439 ms (-2.1%); ripgrep took 19.713 ms. The existing traversal profile
identified sort and syscall work but no trustworthy new candidate. Together
with the current sparse PCRE2 profiles, this pass selected no additional
source optimization; PCRE2 and AVX2 ports remain deferred. Full samples and
settings: `/home/kyz/.local/state/codex/benchmarks/gripgrep-fold-candidate-cross-mode-file-sink-cpu24-20270102.md`.

### PCRE2-context source control on the 12 MB corpus (2027-01-02)

Extended the exact `1976fd7` versus `9e73605` source comparison to PCRE2
context, using CPU 24, `-P -n -C 1 'needle|target-[0-9]{2}'`, and 24 files ×
25,000 rows (11,990,487 bytes). The 24 explicit operands produced identical
648,173-byte context output across the baseline, candidate, ripgrep, and GNU
grep, with empty stderr and status 0. Fixed and regex outputs and statuses also
matched byte-for-byte.

| Mode | Baseline median of rounds (ms) | Candidate median of rounds (ms) | Change |
|---|---:|---:|---:|
| Fixed `-j4` | 21.072 | 21.030 | -0.2% |
| Regex `-j4` | 22.058 | 22.362 | +1.4% |
| PCRE2 context `-C 1 -j4` | 79.629 | 80.278 | +0.8% |

Context changed -1.4%, +2.4%, and -0.9% across the paired rounds, so the
0.8% median change is not a repeatable source regression. The final candidate
run measured 144.9 MiB/s, versus 399.2 MiB/s for ripgrep and 3,247.5 MiB/s for
GNU grep on this corpus. The measured context gap remains open; no Goose-side
optimization was selected from this control. Both exact-source revisions built
their PCRE2 helper siblings. The coordinated comparison took 408.95 s including
the four source builds. Full settings and raw samples:
`/home/kyz/go/src/gripgrep/build/.codex-checklists/gripgrep-pcre2-context-raw-source-1976fd7-9e73605-20270102.md`.

### All-miss mmap control (2027-01-02)

Checked whether mmap addresses the current read-heavy all-miss profile. The
current `0145366` build and the same pinned `benchmark-pinned` target searched
24 files × 250,000 rows (6,000,000 rows; 125,000,001 bytes), with `nexxxxxx`
on every row and no true match. CPU 9, one worker, warm cache, and seven
samples per tool/mode were used. Mmap was toggled for both gg and ripgrep;
GNU grep remained at its default. Every setting passed byte-for-byte stdout,
empty-stderr, and exit-status parity: all modes emitted 0 bytes and returned
status 1. The fixed, regex, and `-C 1` context modes used the same corpus.

| Pass and setting order | Mode | gg default median, mmap off/on (ms) | rg median, mmap off/on (ms) | GNU grep median (ms) |
|---|---|---:|---:|---:|
| 1: off then on | Fixed | 33.972 / 33.834 | 27.911 / 28.132 | 93.628 / 96.059 |
| 1: off then on | Regex | 37.286 / 37.296 | 33.893 / 29.585 | 119.607 / 116.462 |
| 1: off then on | Context `-C 1` | 37.637 / 37.256 | 29.619 / 29.040 | 120.922 / 118.735 |
| 2: on then off | Fixed | 35.052 / 35.646 | 27.838 / 30.239 | 96.774 / 97.793 |
| 2: on then off | Regex | 37.883 / 42.998 | 32.331 / 35.552 | 120.178 / 120.611 |
| 2: on then off | Context `-C 1` | 36.467 / 38.834 | 26.845 / 31.983 | 121.399 / 119.554 |

Default-thread gg medians changed by -0.4%, 0.0%, and -1.0% with mmap in the
first pass; in the reverse-order pass they changed by -1.7%, -11.9%, and -6.1%
for fixed, regex, and context. The large difference between passes and the
overlapping seven-sample ranges do not establish a repeatable mmap gain; the
external-tool medians also moved between passes. Although `read` led the
regex profile's 35 ms of sampled CPU, this test does not isolate a Goose-side
fix for that cost. The four target runs took 12.30, 12.34, 12.56, and 13.73 s.
Keep the measured all-miss gap open and do not change mmap defaults from this
result. Full reports:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-all-miss-regex-mmap-off-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-all-miss-regex-mmap-on-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-all-miss-regex-mmap-on-r2-20270102.md`
- `/home/kyz/.local/state/codex/benchmarks/gripgrep-all-miss-regex-mmap-off-r2-20270102.md`

### Current-source full-line raw `-P` throughput (2027-01-02)

Measured the current `86cc38e` source with the pinned PCRE2 CLI runner on CPU
9, one search thread, 24 files × 25,000 rows, and seven warm-cache samples.
The explicit pattern `needle|target-[0-9]{2}` exercises the native PCRE2
alternation route. The runner compared baseline and candidate builds of the
same source, plus ripgrep 16.0.0 and GNU grep 3.11. All five scenarios passed
sorted-stdout and exit-status parity. No tool stderr appeared in the captured
run log; this runner does not compare stderr in separate files.

| Scenario | Input bytes | gg median ms / MiB/s | ripgrep median ms / MiB/s | GNU grep median ms / MiB/s | gg / same-source baseline time |
|---|---:|---:|---:|---:|---:|
| No match, status 1 | 12,000,000 | 8.448 / 1,354.7 | 22.507 / 508.5 | 27.825 / 411.3 | 0.98× |
| Sparse, status 0 | 11,988,144 | 9.949 / 1,149.1 | 23.867 / 479.0 | 3.451 / 3,313.2 | 1.01× |
| Dense, status 0 | 11,400,000 | 25.168 / 432.0 | 48.883 / 222.4 | 3.603 / 3,017.2 | 0.98× |
| False-prefix with final hit, status 0 | 11,999,998 | 8.855 / 1,292.3 | 23.956 / 477.7 | 27.931 / 409.7 | 0.96× |
| Repeated-suffix with final hit, status 0 | 10,200,001 | 8.010 / 1,214.4 | 23.839 / 408.0 | 27.923 / 348.4 | 0.92× |

The no-match median is 2.66× faster than ripgrep and 3.29× faster than GNU
grep on this 12 MB corpus. Sparse and dense medians are 2.40× and 1.94× faster
than ripgrep, while GNU grep is 2.88× and 6.98× faster than gg there. These
are workload-specific measurements, not a general ranking. Baseline and
candidate use identical source, so their small differences are run variation,
not source gains. The baseline build took 101.085 s; the benchmark target ran
106.95 s after a 0.50 s scheduler wait. Full output and sample arrays:

- `/home/kyz/go/src/gripgrep/build/.codex-checklists/gripgrep-current-full-line-raw-p-12mb-20270102.md`

The initial runner invocation used its default literal pattern `needle`, not
the alternation needed for raw PCRE2. That separate literal-route control is
preserved at `/home/kyz/go/src/gripgrep/build/.codex-checklists/gripgrep-current-full-line-p-allmiss-20270102.md`
and is excluded from the raw-`-P` results above.

### Full-line raw `-P` source comparison with exact byte parity (2027-01-02)

Compared baseline `1976fd7` with current candidate `e4ec192` (whose `src/`
matches `9e73605`) on CPU 9, one worker, the explicit pattern
`needle|target-[0-9]{2}`, and five 24-file × 25,000-row scenarios. Each search
received the same lexicographically ordered list of 24 explicit file operands.
This avoids recursive traversal-order differences and keeps raw stdout
byte-comparable across tools. The updated runner uses `cmp` on stdout and
stderr and compares exit status before timing. Exact stdout, stderr, and
status parity passed for all 20 tool/scenario combinations (baseline, current
gg, ripgrep, GNU grep × five scenarios); stderr was empty in every case.

| Scenario | Input bytes | gg baseline/current median ms | ripgrep median ms | GNU grep median ms | current gg / rg time | current gg / grep time |
|---|---:|---:|---:|---:|---:|---:|
| No match, status 1 | 12,000,000 | 59.404 / 59.432 | 24.585 | 29.454 | 2.42× | 2.02× |
| Sparse, status 0 | 11,988,144 | 61.891 / 62.286 | 25.121 | 3.561 | 2.48× | 17.49× |
| Dense, status 0 | 11,400,000 | 156.232 / 144.793 | 48.323 | 3.585 | 3.00× | 40.39× |
| False-prefix with final hit, status 0 | 11,999,998 | 61.655 / 61.017 | 23.946 | 28.688 | 2.55× | 2.13× |
| Repeated-suffix with final hit, status 0 | 10,200,001 | 56.785 / 57.285 | 24.445 | 27.692 | 2.34× | 2.07× |

Current-source raw `-P` remains slower than both external tools in all five
scenarios on this corpus. The dense median improved 7.3% against baseline,
while the other candidate changes ranged from 1.0% faster to 1.0% slower; all
baseline/current sample ranges overlap, so this does not establish a source
gain. Sparse and dense GNU grep results are especially far ahead and warrant
profiling the full-line PCRE path before choosing another Goose-side change.
Do not start the deferred PCRE2 engine port from this timing alone. A preceding
directory-based exact-byte attempt stopped at sparse because traversal order
differed; its completed no-match samples and stop reason are recorded at
`/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-byte-parity-throughput-20270102.md`.
The successful exact-parity run took 102.46 s, including a 90.784 s baseline
build and no scheduler wait. Full output and samples:

- `/home/kyz/.local/state/codex/benchmarks/gripgrep-pcre2-byte-parity-explicit-operands-20270102.md`

### Current-source full-line raw `-P` sparse near-miss profile (2027-01-02)

Profiled the current `daef8e3` source with the exact pattern
`needle|target-[0-9]{2}`, one search thread, CPU 9, and 24 files × 250,000
rows (124,906,251 bytes). Each of the 24 files was supplied 20 times (480
operands); the corpus had 5,953,125 `nexxxxxx` false-prefix rows and sparse
`needle` hits. The run was warm-cache. Before sampling, gg, ripgrep, and GNU
grep matched all 62,656,260 stdout bytes, with empty stderr and status 0.

GNU gprofng collected 178 ms of CPU samples during a 17.904 s collection; the
parity preflight took 27.477 s and the profile workflow took 45.408 s (the
exclusive benchmark target took 50.57 s). The largest exclusive samples were:

| Function | Exclusive CPU |
|---|---:|
| `pcre2_match_8` (native PCRE2) | 24.72% |
| Native PCRE2 static symbol at `0x51516` | 17.98% |
| `process_line_g_847` | 15.73% |
| Native PCRE2 static symbol at `0x64fed` | 10.11% |
| `find_line_regex_match_g` | 6.74% |
| `find_search_match_g` | 6.74% |
| `process_chunk_with_fixed_hint_g_1042` | 6.18% |
| `gs_scan_any` | 3.93% |

Native PCRE2 symbols account for 52.81% of exclusive samples; Goose work is
spread across line processing, match lookup, and chunk handling, with no
distinct new Goose-side hotspot selected. This is diagnostic profiling, not a
throughput measurement. Keep the existing exact-parity raw `-P` throughput gap
open and do not infer a general speed ratio from this larger profile corpus.
Full profile report:
`/home/kyz/.local/state/codex/benchmarks/gripgrep-gprofng-full-pcre2-sparse-current-20270102.md`.

### Multi-pattern case-insensitive fixed search (2027-01-02)

Measured current `-F -i -f` with three ASCII literals (`needle`, `target-42`,
`other-17`) against exact Goose sources `1976fd7` and `83ffd9a`, ripgrep 16.0.0,
and GNU grep 3.11. The corpus used 24 explicit files × 250,000 rows, one search
thread, and warm-cache measurements pinned to CPU 9. Sparse input included
case-folded hits for all three patterns and false prefixes for each; the dense
control matched every second row; the miss control contained only false
prefixes. Goose and ripgrep disabled mmap. Each of three rounds used seven
rotated samples per tool, plus one warm-up per case and tool.

Preflight stdout, stderr, and exit status matched across both Goose sources,
ripgrep, and GNU grep. Every timed launch checked status and empty stderr. The
full-line output sizes and median-of-round rates were:

| Case | Input / output bytes | Baseline ms / MiB/s | Current gg ms / MiB/s | rg ms / MiB/s | GNU grep ms / MiB/s |
|---|---:|---:|---:|---:|---:|
| Sparse | 126,873,294 / 3,014,109 | 365.175 / 331.3 | 367.739 / 329.0 | 310.202 / 390.1 | 3.268 / 37,025.1 |
| Dense | 124,000,001 / 96,500,001 | 509.433 / 232.1 | 498.286 / 237.3 | 659.464 / 179.3 | 3.264 / 36,226.0 |
| All miss | 127,000,001 / 0 | 369.323 / 327.9 | 376.079 / 322.1 | 306.510 / 395.1 | 142.612 / 849.3 |

Current gg was 18.55% slower than ripgrep on sparse and 22.70% slower on the
all-miss false-prefix control, while it was 24.44% faster on dense input. The
baseline-to-current medians moved +0.70%, -2.19%, and +1.83% for sparse, dense,
and miss; these mixed, small changes do not isolate a source effect. Keep the
sparse and miss gap open for profiling, with dense as the regression control.
No source optimization is selected from this comparison.

The target ran for 298.85 s after a 9.82 s scheduler wait, including both
snapshot builds. Its exact `/tmp/gripgrep-fixed-multifold.1HcbKi` scratch was
removed by the runner's exit trap and verified absent. Report and raw samples:

- `build/.codex-checklists/gripgrep-fixed-multifold-83ffd9a-20270102-233049.md`
- `build/.codex-checklists/gripgrep-fixed-multifold-83ffd9a-20270102-233049.tsv`

### Multi-pattern fixed-fold gprofng follow-up (2027-01-03)

Added categorized `fixed-multifold` coverage to the existing gprofng profile
workflow for the sparse gap, dense control, and all-miss gap. The first sparse
pilot used absolute scratch paths, which added long path prefixes to every
printed match and produced 158,768,100 parity bytes. It is retained as
diagnostic-only evidence at
`build/.codex-checklists/gripgrep-gprofng-fixed-multifold-sparse-20270103.md`.
The runner and regression now execute from the generated corpus directory with
the same relative file operands as the throughput benchmark; the profiles below
use that corrected setup.

Each run used 24 files × 250,000 rows, 20 repeated input-path sets (480 file
operands), one thread, warm cache, and CPU 9. Exact stdout, empty stderr, and
exit-status parity passed for current gg, ripgrep, and GNU grep before sampling:

| Case | Parity stdout bytes | Status | Sampled CPU | Collection + report | Full target |
|---|---:|---:|---:|---:|---:|
| Sparse | 60,282,180 | 0 | 78 ms | 7.933 s | 33.05 s |
| Dense | 1,930,000,020 | 0 | 104 ms | 10.547 s | 53.29 s |
| All miss | 0 | 1 | 81 ms | 8.177 s | 29.12 s |

The sparse sample split across `regex_find_end` (20.51%),
`find_search_match` (17.95%), line matching (14.10%), chunk processing
(14.10%), and the two scanner helpers (16.66% combined). Dense samples were
also distributed across regex end-search (18.27%), line matching (12.50%),
search lookup (11.54%), `gs_scan_pair` (11.54%), and chunk processing (11.54%);
printing was 6.73%. All-miss samples put 28.40% in search lookup, 23.46% in
regex end-search, 11.11% in chunk processing, and 14.82% across `gs_scan_any`
and `gs_scan_pair`. No isolated Goose-side hotspot or source change is
justified by these profiles. Keep the measured sparse and miss throughput gaps
open; retain dense as a control.

Profiles were collected at `b89c60c` with profile-tooling and separate PCRE2
worktree edits present. The profiled fixed-search path was unchanged by the
PCRE2 edits. Reports:

- `build/.codex-checklists/gripgrep-gprofng-fixed-multifold-sparse-20270103-relative.md`
- `build/.codex-checklists/gripgrep-gprofng-fixed-multifold-dense-20270103-relative.md`
- `build/.codex-checklists/gripgrep-gprofng-fixed-multifold-miss-20270103-relative.md`

The full profile test target passed in 308.26 s on its first complete run. A
later rebuild-and-test attempt took 299.17 s and exposed only a trailing-space
assertion in the new command check; after fixing the assertion,
`make -s -o build test-profile-search-gprofng` passed in 7.2 s using the already
verified build outputs.

### Leading PCRE2 case reset with command-line `-i` (2027-01-03)

Added separate PCRE2-context pattern and ignore-case settings to the benchmark
runner so it can measure `-P -i '(?-i)needle'` without changing the ordinary
regex control. A test-first benchmark-density regression checks Make variable
forwarding, the recorded invocation, output parity, stderr, status, and the
single-worker PCRE2 context setting. The focused target passed in 31.55 s; an
initial red run caught the missing option forwarding, and a follow-up caught
the PCRE2 context worker count being one rather than the four-worker test
default.

The exact-source comparison used baseline `b89c60c` and candidate `0dd4403`,
CPU 9, 24 files × 25,000 rows (11,990,487 bytes), seven samples per tool in
three alternating rounds, and one PCRE2 context worker. Fixed and ordinary
regex controls retained their default four-worker comparisons. Exact stdout,
empty stderr, and exit-status parity passed for all three modes across both
Goose sources, ripgrep 16.0.0, and GNU grep 3.11. The context output was
461,328 bytes (23,759 lines; status 0).
Later commits `3b186395`, `cfcdece4`, and `c0f318a1` add separate inline-option
and comment forms; source review confirms they retain the same leading
`(?-i)` literal route. This result measures that route, not the later forms.

| Mode | Baseline median (ms) | Current median (ms) | Change | Current gg (MiB/s) | ripgrep (MiB/s) | GNU grep (MiB/s) |
|---|---:|---:|---:|---:|---:|---:|
| PCRE2 context, `-i '(?-i)needle'` | 74.302 | 46.010 | -38.1% | 263.8 | 435.6 | 3562.8 |

The context median improved in each paired round by 25.5–40.9%. Fixed and
regex controls changed +12.0% and +6.3%, with default-thread controls moving
more, so this is a mode-specific measurement rather than a general speed claim.
The current route remains slower than ripgrep and GNU grep on this corpus; no
additional source optimization was selected. The exact report and raw samples
are at `build/.codex-checklists/gripgrep-pcre2-case-reset-b89c60c-0dd4403-20270103.md`.
The pinned target took 426.72 s including exact snapshot builds; its private
scratch was removed by the runner's exit trap.

### Full-line PCRE2 case reset with command-line `-i` (2027-01-03)

Extended the exact-source CLI benchmark to apply command-line `-i` consistently
to both Goose builds, ripgrep, and GNU grep. The regression checks default,
enabled, invalid, and Make-provided flag settings; the benchmark itself checks
exact stdout, stderr, and status parity before timing. The target
`make -s test-pcre2-benchmark-pattern BENCH_PCRE2_IGNORE_CASE=1` passed.

The exact baseline was `b89c60c`; the candidate was `1138db4c`, whose search
source is unchanged from `c0f318a`. The run used `-i -P '(?-i)needle'`, one
worker, CPU 9, 24 files × 25,000 rows, seven samples after
warm-up, and the existing no-match, sparse, dense, false-prefix, and
repeated-suffix scenarios. Exact stdout, empty stderr, and status parity passed
in all five scenarios.

| Scenario | Baseline ms | Current gg ms | Change | Current gg MiB/s | ripgrep MiB/s | GNU grep MiB/s |
|---|---:|---:|---:|---:|---:|---:|
| No match | 60.272 | 43.794 | -27.3% | 261.3 | 404.7 | 364.4 |
| Sparse | 59.891 | 41.669 | -30.4% | 274.4 | 452.2 | 2794.2 |
| Dense | 130.225 | 63.302 | -51.4% | 171.7 | 228.8 | 2715.8 |
| False-prefix | 54.901 | 41.901 | -23.7% | 273.1 | 472.0 | 402.4 |
| Repeated-suffix | 56.852 | 37.854 | -33.4% | 257.0 | 391.2 | 343.1 |

The Goose route beat the exact baseline in each scenario but remained 1.33–1.73×
slower than ripgrep. GNU grep was 1.34–1.47× faster for no-match, false-prefix,
and repeated-suffix; its advantage widened to 10.18–15.81× on sparse and dense
matches. Keep the parity-safe route; this comparison does not establish
reference-level throughput. Full raw samples and timing details:
`build/.codex-checklists/gripgrep-pcre2-case-reset-full-line-b89c60c-1138db4-20270103.md`.
The target took 399.55 s, including a 97.774 s baseline build; private scratch
was removed by the runner's exit trap.

### Full-line PCRE2 case-reset sparse profile (2027-01-03)

Profiled the current `ca87f635` main binary with the exact full-line route
`-i -P '(?-i)needle'`. A fresh main-only build completed before sampling;
the PCRE2 Goose matcher handles this supported literal case. The run used CPU
9, one search worker, 24 files × 250,000 rows (124,906,251 bytes), and 20
repeats of the same 24 explicit operands. The corpus contained 5,953,125
`nexxxxxx` false-prefix rows and sparse `needle` hits. gg, ripgrep, and GNU
grep matched exactly 62,656,260 stdout bytes, empty stderr, and status 0 across
all 480 operands.

Gprofng collected 66 ms of samples during a 6.832 s profile. The leading
exclusive costs were `find_search_match` (24.24%), `process_line` (24.24%),
`pcre2_goose_find` (21.21%), and chunk processing (13.64%); `gs_scan_any` was
7.58%. The work is spread across search lookup, line handling, the Goose PCRE2
matcher, and chunk processing. No distinct Goose-side hotspot was isolated,
so no source optimization was selected. This is diagnostic profile data, not
a throughput result; use the five-scenario comparison above for measured
throughput.

The full target ran in 126.11 s, including the fresh main build; the profile
workflow took 23.151 s and its parity preflight 16.300 s. The focused
`test-profile-search-gprofng` regression passed in 6.923 s against the rebuilt
binary. The gprofng report is
`build/.codex-checklists/gripgrep-gprofng-pcre2-case-reset-sparse-ca87f635-20270103.md`.

An earlier attempt used the `553025c4` binary after upstream had advanced to
`ca87f635`; its profile is superseded and excluded. The preserved diagnostic
report is
`build/.codex-checklists/gripgrep-gprofng-pcre2-case-reset-sparse-20270103.md`.
