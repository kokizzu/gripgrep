# grip/gg search benchmark

Measured: 2026-12-15 14:48 +08
Source commit: 81d883c
Goose compiler: goose v2026.5 (runtime e5a0f153665a)
Reference tools: ripgrep 16.0.0 (rev 669cb4c755); grep (GNU grep) 3.11
Host: Linux 7.2.15-76070215-generic x86_64 GNU/Linux; 32 logical CPUs

## Method

All three tools searched the same generated text corpus with fixed-string and
regular-expression matching. The fixed pattern was needle; the regex was
needle|target-[0-9]{2}. The corpus has 24 files, each with 25000 lines
(600000 lines total), and 11990520 bytes on disk.
Fixed search matched 5928 lines; regex search matched 8304
lines. Outputs were sorted and compared byte-for-byte before timing. One warm-up
run preceded 7 measured runs per tool. Timings use wall-clock nanoseconds
with the file cache warm; output was discarded during timing. The median and
range are reported. This is a single-host CLI comparison, not a broad workload
suite.

## Results

| Mode / tool | Median (ms) | Range (ms) | Throughput (MiB/s) |
| --- | ---: | ---: | ---: |
| Fixed string: grip/gg | 16.859 | 16.458–18.341 | 678.3 |
| Fixed string: rg | 7.389 | 6.731–9.310 | 1547.6 |
| Fixed string: GNU grep | 3.507 | 3.301–4.125 | 3260.7 |
| Regex: grip/gg | 21.466 | 20.478–21.881 | 532.7 |
| Regex: rg | 7.613 | 7.118–8.905 | 1502.1 |
| Regex: GNU grep | 3.551 | 3.173–3.990 | 3220.4 |

For fixed-string search, grip/gg was 2.28x the rg median and 4.81x
the GNU grep median. For regex search, it was 2.82x the rg median and
6.05x the GNU grep median. These measurements identify optimization
opportunities for the Goose implementation.

Raw samples in nanoseconds (run order):

- grip/gg: 16536739 16859288 17195937 16804606 16457548 17589528 18340789
- rg: 7897575 7034651 7388891 9310374 6730783 8462310 6861206
- grep: 3300810 3891996 3497856 4125452 3506945 3458254 4031809

Raw regex samples in nanoseconds (run order):

- grip/gg: 21731271 21881175 21835764 21466364 20634191 20477506 20898409
- rg: 7991607 7282978 8795289 7420281 8905062 7118083 7612547
- grep: 3517265 3532446 3989878 3173136 3550867 3841525 3757942

This port currently omits ripgrep's ignore-file handling, parallel search,
memory mapping, and many compatibility features. Treat these numbers as a
baseline for the implemented workloads only.
