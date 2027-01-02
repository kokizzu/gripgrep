# gripgrep

`grip/gg` is a small recursive text search program written in Goose. It began
from a clone of [ripgrep](https://github.com/BurntSushi/ripgrep) at commit
`3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f`; the current source tree contains
the Goose implementation, while the original ripgrep history remains in Git.
The upstream `LICENSE-MIT`, `UNLICENSE`, and `COPYING` files are retained.

## Build and run

The build requires the Goose language compiler and a supported C compiler.
The Makefile finds the local compiler automatically when available; set
`GOOSE_BIN` if it is installed elsewhere.

```sh
make goose-version
make build
./build/gg -n 'TODO|FIXME' ./src
make test
```

To choose another binary path, use `make build OUT=/path/to/gg`. The full build
places optional PCRE2 helper executables beside the main binary; keep those
three files together when moving an installation. `make build-main` builds
only the primary binary, which starts even when PCRE2 is absent. A single
printable-ASCII literal pattern selected with `-P` uses the Goose byte matcher
directly. This includes raw literal text; escaped ASCII punctuation; two-digit
and braced `\x` escapes; braced `\o` escapes; and closed `\Q...\E` quoted
spans when their decoded values are printable ASCII. Closed printable-ASCII
`(?#...)` comments may appear between literal fragments. With
`--no-pcre2-unicode`, ASCII literals may also use a leading global `(?i)` or a
whole-pattern scoped `(?i:...)` caseless option. UTF-mode caseless patterns,
partial or mixed scoped options, and other PCRE2 patterns still use the helper
when `libpcre2-8.so.0` or the unversioned `.so` is available. A leading
`(?-i)` and `(?i-i)` options are also supported for literal patterns and disable
inherited case-insensitive matching in either byte or UTF mode.
`make run` builds the temporary binary and helpers, runs the supplied `ARGS`,
and removes those temporary files when the command exits.

For a host-specific primary binary, `make build-native` writes
`build/gg-native` with GCC `-march=native -mtune=native`. It can use CPU
instructions unavailable on another machine, so keep it on the build host;
the regular `make build` target remains portable.

## Native dependency boundary

The repository tracks no C or C++ source. With the current Goose v2026.5
compiler, `goose build` emits C and needs a host C compiler; this is a compiler
backend requirement, not unconverted gripgrep code. Goose's embedded TinyCC
`run` path is not a substitute for the standalone build: v2026.5 cannot run
programs that create threads, and gripgrep supports threaded searches.

The process and Linux filesystem adapters are Goose code that call POSIX/Linux
APIs through FFI. The Goose byte matcher handles a supported literal subset:
printable ASCII text, escaped punctuation, singleton ASCII character classes
with escaped punctuation, the class-specific `\\g` literal escape, and simple
control/data-byte escapes. It also decodes two-digit and braced hexadecimal
escapes, braced octal escapes, closed quoted spans, balanced noncapturing groups,
and closed printable-ASCII `(?#...)` comments.
Byte mode also handles leading global `(?i)` and whole-pattern scoped `(?i:...)`
on ASCII literals. A leading global `(?-i)` disables inherited caseless
matching for otherwise supported literals in either byte or UTF mode. The
leading `(?i-i)` form has the same effect because PCRE2 applies the set list
before the unset list.
`libpcre2-8` remains an optional runtime dependency for other PCRE2 behavior.
The built-in Goose regex module follows Rust's `regex` syntax, which does not
support look-around or backreferences. Removing `libpcre2-8` before a Goose
engine covers those remaining PCRE2 forms would break `-P` and auto-hybrid
search. Any replacement needs to pass the full pinned PCRE2 compatibility
matrix and comparable performance checks. The upstream-test Brotli and LZ4
adapters are pure Goose helpers for the pinned fixture corpus, not general
purpose codec commands; their imported data retains its upstream license
notices. `make test-brotli-decoder` and `make test-lz4-frame` check them
independently. Neither codec library is a `gg` runtime dependency.

## Supported search options

- Regular-expression search, or literal matching with `-F` / `--fixed-strings`;
  `--no-fixed-strings` restores regex matching when options are combined.
- Fixed-width `\uNNNN` and braced `\u{...}` escapes are translated to literal
  Unicode scalars outside character classes; ASCII escapes also work inside
  classes, and escaped regex metacharacters remain literal.
- Whole-line matching with `-x` / `--line-regexp` and whole-word matching
  with `-w` / `--word-regexp`; word checks are Unicode-aware by default and
  ASCII-only with `--no-unicode`. When both are supplied, the last boundary
  option wins.
- NUL-terminated input records with `--null-data`.
- Unicode simple case-insensitive folding for regex literals and character
  classes, including ranges with raw Unicode or `\u` endpoints, using `-i` /
  `--ignore-case`; case-sensitive search with `-s` / `--case-sensitive`; and
  Unicode-aware smart case with `-S` / `--smart-case`. `--no-unicode` disables
  Unicode folding and `--unicode` re-enables it; `--no-pcre2-unicode` and
  `--pcre2-unicode` are aliases with the same ordering behavior.
- `RIPGREP_CONFIG_PATH` reads one argument per line before command-line options;
  blank lines and comments are ignored, and `--no-config` disables the file.
- Line numbers (`-n`), zero-based byte offsets (`-b`), and one-based match
  columns (`--column`). `--vimgrep` emits the full line for each match; `-N`
  and `--no-column` suppress line numbers and columns.
- `-p` / `--pretty` enables always-on color, headings, and line numbers, with
  later color, heading, and line-number flags overriding those defaults.
- Per-file matching line counts (`-c`) or total match counts (`--count-matches`),
  with `--include-zero` for files with no matches; matching file names (`-l`),
  non-matching file names (`--files-without-match`), or matched substrings (`-o`).
- File enumeration without a pattern (`--files`) and NUL-separated file names
  or path-to-content separators (`--null`).
- Before and after context (`-A`, `-B`, `-C`, and their long forms); specific
  `-A` / `-B` values override `-C` regardless of argument order, as in ripgrep.
- `--passthru` / `--passthrough` print every input line, marking non-matching
  lines as context; a later context option overrides this mode, matching
  ripgrep's option ordering.
- Custom context-group separators and match/context field separators.
- `--dfa-size-limit` and `--regex-size-limit` validate byte values and `K`/`M`/`G`
  suffixes. The bundled Goose regex engine does not expose configurable limits,
  so these values do not change its fixed compile bounds.
- `-E` / `--encoding` supports raw bytes with `none`, UTF-8/16, Shift-JIS,
  EUC-JP, Windows-1250 through 1258 and 874, IBM866, ISO-8859-2/-3/-4/-5/-6/
  7/-8/-8-I/-10/-13/-14/-15/-16, GBK/GB18030, Big5, EUC-KR, ISO-2022-JP,
  Macintosh, KOI8-R/U, Mac Cyrillic, and x-user-defined. It accepts the labels
  and aliases from the pinned ripgrep `encoding_rs` version; replacement
  encodings remain rejected. Goose uses bundled WHATWG mapping tables and
  decoder state machines for platform-independent mappings and malformed-byte
  recovery. `make generate-encoding-tables`
  regenerates the tables from the pinned ripgrep binary; see `LICENSE-WHATWG`.
  The default `auto` mode detects and strips UTF-8/UTF-16 BOMs;
  `--no-encoding` resets to that mode.
- Quiet mode (`-q`, `--quiet`) suppresses results while preserving grep-style
  exit statuses, including file-only modes; with `--json`, it emits only the
  final summary event.
- Parallel file search with `-j` / `--threads` and `RIPGREP_THREADS`; an explicit
  CLI value takes precedence over the environment, and `0` selects an automatic
  worker count capped at 4. Automatic non-context searches without
  `--max-filesize` stay sequential
  while each eligible file is smaller than 1 MiB and their combined size is
  below 16 MiB; a larger file or total activates parallel search. In one flat
  directory with at least eight similarly sized eligible files, an early size
  sample can activate workers when the projected total is at least 32 MiB.
  Context searches retain the normal automatic worker count. Stdin and a single
  explicitly named file run on one thread. Modes that need other ordered or
  shared output fall back to one thread, including path sorting, quiet and
  heading output, file enumeration, hyperlinks, replacement, preprocessors,
  compressed input, custom field separators, and line-buffered output. Supported
  multi-file `-P` searches use one private PCRE2 matcher per worker.
  Explicit `--mmap` searches remain eligible for file workers, so multi-file
  results may arrive in worker completion order; use `--sort path` for stable
  path order, which falls back to one thread.
  The current 32-bit Linux Goose runtime aborts when it creates workers, so
  32-bit builds always use the sequential path.
- OSC 8 hyperlinks with `--hyperlink-format`, built-in aliases, custom
  `{path}`, `{host}`, `{line}`, `{column}`, and `{wslprefix}` variables, and
  `--hostname-bin`; hyperlinks follow color/terminal enablement rules.
- An implicit directory search with no files searched reports ripgrep's filter
  warning and error status; `--no-messages` suppresses that warning and file
  I/O error text while preserving the error status. Pattern syntax diagnostics
  remain visible, and `--messages` restores suppressed messages.
- `--stats` prints match, line, file, byte, and elapsed-time statistics;
  `--no-stats` disables them. Statistics are still collected with `--quiet` and
  respect `--max-count` when accounting for searched bytes.
  In the two-chunk stdin regression, Goose reports the upstream Searcher test's
  9 bytes searched; the local ripgrep 16.0.0 CLI reports all 15 fixture bytes.
  Printed match and context lines are identical.
- Per-file match limits with `-m N` / `--max-count N`, including count and
  context output.
- `--max-bytes NUM` stops reading each file or stdin after the configured byte
  limit, including when checking binary input.
- `--max-filesize SIZE` skips files larger than a byte limit with optional
  uppercase `K`, `M`, or `G` suffixes.
- `-M NUM` / `--max-columns NUM` omit overlong printed lines;
  `--max-columns-preview` prints the configured byte prefix with a marker, and
  `--stats` adds the number of matches hidden by a truncated line.
- `-r TEXT` / `--replace TEXT` replace matched text in output, with `$0`,
  numbered and named capture references, and `$$` for a literal dollar sign.
- `--json` emits JSON Lines begin/match/context/end/summary messages with match
  offsets, replacement data, UTF-8 or Base64 payloads, and CRLF line handling.
  Multiline matches are grouped into ripgrep-compatible match messages;
  `--no-json` restores standard text output.
- `--generate man|complete-bash|complete-zsh|complete-fish|complete-powershell|complete-nushell`
  emits a compact Goose manual or basic shell completion for supported options;
  these do not include ripgrep's full flag metadata.
- `-h` shows concise help and `--help` shows the full option list; if both are
  present, the last help form determines which output is shown. `--hidden` / `-.`
  includes hidden paths, and `--no-hidden` restores the default filtering.
- `-V` prints a one-line version; `--version` adds build feature and available
  PCRE2 details. If both are given, the last version flag selects the output.
- `-u` / `--unrestricted` disables ignore filtering; a second level also searches
  hidden paths, and a third searches binary files. More than three levels fail.
- `-v` / `--invert-match` selects nonmatching lines; `--no-invert-match` restores
  regular matching. `--in` and `--in0` read line- or NUL-delimited file lists.
- `-U` / `--multiline` searches across line boundaries; `--multiline-dotall`
  also lets `.` match newline, and `--no-multiline-dotall` restores the default.
  Dot-all only applies while multiline search is enabled. `--crlf` and
  `--no-crlf` control CRLF handling.
- `-P` / `--pcre2` selects PCRE2-compatible matching; a single printable-ASCII
  literal pattern, including escaped metacharacters and printable \xHH
  escapes, uses the Goose matcher. In byte mode, a leading global `(?i)` or a
  whole-pattern scoped `(?i:...)` on an ASCII literal also uses Goose; other
  PCRE2 forms use `libpcre2-8` when installed. A leading `(?-i)` also uses
  Goose to disable inherited `-i` for a supported literal in either mode;
  `(?i-i)` has the same effect because PCRE2 applies option sets before unsets.
  `--engine=auto` and `--auto-hybrid-regex` fall back to PCRE2 when the default
  engine cannot compile a pattern. `--no-pcre2` resets to the default engine,
  and a later `--engine` selection takes precedence. `--pcre2-version` prints
  the runtime-loaded PCRE2 version and JIT availability. The native adapter is
  implemented in Goose; the external PCRE2 shared library remains optional.
- `--debug` and `--trace` write per-path diagnostics to stderr; the last logging
  flag on the command line selects the mode.
- `--stop-on-nonmatch` stops each file after its first non-matching line that
  follows a match; it overrides multiline mode according to option order.
- `--trim` removes leading ASCII whitespace from printed lines; `--no-trim`
  disables it.
- Include/exclude path globs (`-g`, `-G`, `--glob-not`), case-insensitive
  globs (`--iglob`, `--glob-case-insensitive`, reset by
  `--no-glob-case-insensitive`), and nested `.gitignore`,
  `.ignore`, and `.rgignore` rules. `.git/info/exclude` is also honored; `--no-ignore-exclude`
  disables it and `--ignore-exclude` restores it. `.gitignore` applies only
  inside a Git repository by default; `--no-require-git` also applies it outside,
  and `--require-git` restores the default.
- Inverted matching (`-v`), explicit patterns (`-e`), hidden paths
  (`--hidden`), filename controls (`-H`, `--with-filename`,
  `-I`, `--no-filename`), per-file headings (`--heading`, `--no-heading`), and
  standard input when `-` is given as a path or piped to a search without a
  path.
- Multiple `-e` / `--regexp` patterns and line-delimited `-f` / `--file`
  pattern files, including fixed-string pattern files with `-Ff`.
- Ordered input path lists from `--in PATH` (LF/CRLF) and `--in0 PATH` (NUL);
  stdin is rejected when more than one input source tries to consume it.
- `-z` / `--search-zip` detects supported compressed suffixes and magic headers,
  then streams output from available `gzip`, `bzip2`, `xz`, `lz4`, `brotli`,
  `zstd`, or `uncompress` programs. Missing decoder programs leave input
  untouched; `--no-search-zip` disables decompression.
- `--pre COMMAND` searches each file's preprocessor output, connecting the file
  to the command's stdin and appending its path argument. Repeated `--pre-glob`
  patterns limit which files invoke it; stdin is not preprocessed.
  `--search-zip` clears a previously configured `--pre`; a later nonempty
  `--pre` disables `--search-zip`.
- `--no-ignore` disables VCS, global, dotfile, parent, and local-exclude rules;
  `--ignore` resets those switches. Hidden paths remain controlled by
  `--hidden`.
- `--no-ignore-vcs` disables VCS and global ignore sources; `--ignore-vcs`
  restores them unless `--no-ignore-global` remains set. `--no-ignore-global`
  disables global sources, and `--ignore-global` restores them unless
  `--no-ignore-vcs` remains set. `--no-ignore-dot` disables `.ignore` and
  `.rgignore` rules; `--ignore-dot` restores those rules.
- `--no-ignore-parent` skips ignore files above each search root while retaining
  rules inside the searched directory; `--ignore-parent` restores parent rules.
- `--no-ignore-messages` suppresses ignore-file parse warnings, and
  `--ignore-messages` restores them.
- `--ignore-file PATH` adds patterns from an explicit ignore file relative to the
  current working directory. `--no-ignore-files` disables ignore files,
  including explicit files, and `--ignore-files` re-enables them.
  `--ignore-file-case-insensitive` matches ASCII letters in ignore rules without
  case sensitivity; `--no-ignore-file-case-insensitive` restores case-sensitive
  matching. `-u`, `-uu`,
  and `-uuu` progressively disable VCS/dot ignore files, include hidden paths,
  and report matching binary files.
- Globs support `*`, `?`, character classes, `**`, leading `/` anchoring,
  trailing `/` directory rules, `{a,b}` alternatives, and `!` exclusions;
  later matching `-g`/`-G` rules take precedence. Case-insensitive glob
  matching folds ASCII only.
  Nested `.ignore` rules take precedence over `.gitignore`; `.rgignore` rules
  take precedence over both and continue to apply above Git repository roots.
- Recursive directory traversal, sorted directory entries, and exit statuses
  `0` for a match, `1` for no matches, and `2` for an error.
- Recursive traversal skips symbolic links by default; `-L` / `--follow` enables
  following them, and `--no-follow` resets the setting.
- `--one-file-system` prevents recursive descent into directories on a different
  filesystem from each search root; `--no-one-file-system` resets the setting.
- `-d NUM`, `--max-depth NUM`, and `--maxdepth NUM` limit recursive traversal
  depth; a depth of zero searches only explicitly named files.
- Path ordering with `--sort path`, `--sortr path`, or `--sort-files`; use
  `--no-sort-files` to disable sorting. Timestamp ordering supports `modified`,
  `accessed`, and Linux `statx` creation time with `created`, in either direction.
  Goose reads birth time directly with `statx`; ripgrep may report `created` as
  unsupported when its Rust metadata API cannot read birth time on that system.
- File type filters with `-t`/`--type`, `-T`/`--type-not`, custom glob types,
  composed types, `--type-clear`, and `--type-list`. The built-in type registry
  contains all 231 names and their patterns from the pinned ripgrep registry.

For fixed whole-word searches, an empty first pattern can match an empty
position without hiding a standalone word. With `LC_ALL=C`, both
`-F -w -o -e '' -e x input` and `-F -w -o -f patterns input` give the
following results when the pattern file contains the three bytes `\nx\n`.
Each cell gives exact stdout and exit status. Here `\n` denotes LF and
`""` denotes zero bytes.

| Input | gg and ripgrep 16.0.0 | GNU grep 3.11 |
| --- | --- | --- |
| `x\n` | `x\n`, 0 | `x\n`, 0 |
| `x x\n` | `x\nx\n`, 0 | `x\nx\n`, 0 |
| `xx\n` | `""`, 1 | `""`, 1 |
| `\n` | `\n`, 0 | `""`, 0 |
| `!\n` | `\n\n`, 0 | `""`, 0 |

On `x\n`, removing `-w` gives `\n\n` in gg and ripgrep and `x\n` in
GNU grep, all with status 0. GNU grep suppresses empty matches with `-o`.
Run `make test-search-chunk-boundary` to check both pattern sources and
orders against ripgrep.

For case-sensitive single-line fixed sets, a rejected whole-word
alternative can now yield to another literal at the same position.
For example, `-F -wo -e '' -e x -e xy` prints `xy` on a line containing
`xy`. With `-F -wo -e '!' -e '' -e x`, a line containing `x` prints
`x`. A pattern file with those same literals in order gives the same
results. The chunk-boundary suite requires exact output and status for
both sources. Folded, multiline and embedded-NUL sets keep their
previous matching paths.

For PCRE2 whole-word searches, a right-edge assertion lets the engine
retry an overlapping or empty branch. For example, `-P -w 'target-(?:|39)'`
matches both `target-` and `target-39` on separate lines. Patterns
containing `(*`, `\Q` or `#` retain the previous handling to avoid
changing directive, quoting or comment syntax.

This is an early port with known compatibility gaps:

- The default regex engine is byte-oriented; use PCRE2 for look-around and
  backreferences when its runtime library is available. Regex literal
  case-insensitive matching uses Unicode simple folding from the pinned
  `regex-syntax 0.8.12` Unicode 16.0.0 table, including class members and
  ranges. `--no-unicode` disables that folding and `--unicode` restores it.
  Unicode General_Category properties are generated from the pinned Unicode 16
  tables; short and long aliases, `gc=`/`General_Category=` forms, and `\P`
  negation are supported. Positive properties also work inside non-negated
  bracket classes, including unions with literals and ranges, and expand simple
  case-fold equivalents with `-i`. Unicode binary properties from the pinned
  Unicode 16 tables are also supported. Script and Script_Extensions properties
  use their separate pinned Unicode 16 tables, with bare script aliases and
  `sc=`/`Script=` or `scx=`/`Script_Extensions=` forms; `:`, `!=`, and `\P`
  negation are supported in the same property positions. Unicode classes support
  nesting, outer negation, and set union, intersection (`&&`), difference (`--`),
  and symmetric difference (`~~`), including positive and negative Unicode,
  Perl, and POSIX operands. Negated Unicode properties use case-fold closure
  with `-i` and smart case, including inside set expressions. Ordinary
  case-insensitive class-range expansion recognizes `\u` endpoints; other
  escaped endpoints are not expanded by that folding path.
- Smart case detects uppercase Unicode literals using the pinned Unicode 16
  property table. Case-insensitive path globs fold ASCII only; non-ASCII case
  pairs such as `é`/`É` remain distinct, matching pinned globset's byte-mode
  case-insensitive regex generation.
- The Goose standard regex engine does not implement `\b` or `\B` assertions
  internally. The CLI translates leading or trailing assertions at the outer
  pattern boundary when there is no top-level alternation; inner and
  branch-local assertions fail at regex compilation. Differential regressions
  preserve this known difference against ripgrep. Boundary classification for
  the supported outer form follows Unicode `\w` by default and ASCII rules
  with `--no-unicode`. For ordinary single-line
  expressions without a top-level alternation, `^`/`$` work at the outer
  boundaries. Multiline mode also supports anchors inside groups and
  alternatives, including CRLF input.
- Goose v2026.5's bundled regex engine has fixed compile bounds (10,000
  instructions, 10,000 DFA states, and 50,000,000 DFA-build work units), but
  does not expose per-command size-limit controls or ripgrep's NFA fallback.
  Consequently `--dfa-size-limit` cannot constrain a run to the requested cap,
  and `--regex-size-limit=10K '[0-9]\\w+'` is a known expected difference:
  ripgrep rejects that pattern while Goose compiles it. The regression suite
  checks this difference explicitly.
- Parallel file search supports the default regex engine and supported PCRE2
  multi-file searches. Unsupported output or input modes fall back to the
  sequential path as listed above. Stdin and a single named file remain
  sequential.
- The pinned encoding labels and aliases are accepted for files and stdin.
  Differential coverage checks all supported aliases, malformed and truncated
  input, streamed boundaries, every single-byte mapping, all two-byte sequences
  for the multibyte decoders, all UTF-8 scalars and UTF-16 code units, the full
  GB18030 four-byte range, and ISO-2022-JP shifted pairs against pinned
  ripgrep. Mapping behavior is platform-independent.
- Binary detection scans throughout each file. A directly named binary file
  reports a summary when it matches; recursive search stops after a match
  before a binary byte and prints a warning. `--binary` and `-uuu` search
  binary input and report matching files without printing raw bytes. Use
  `-a` / `--text` to bypass binary detection, and `--no-text` to restore
  automatic detection.
- ANSI color output supports `auto`, `always`/`ansi`/`decorated`, and `never`;
  ripgrep's default path, line-number and match styles; custom foreground and
  background colors (named, 256-color and RGB forms); style toggles; and
  highlighting the entire matching line, including in context output.
  Automatic mode respects `NO_COLOR`, `TERM=dumb`, and whether stdout is a
  terminal. Color specs are
  differentially tested against the pinned ripgrep CLI; unsupported details
  remain listed in the compatibility matrix.
- Generated man pages and shell completions are compact Goose output; they do
  not reproduce ripgrep's full flag metadata.

Global Git exclude files are loaded, and command-line glob patterns support
comma-separated brace alternatives. OSC-8 hyperlinks support ripgrep's built-in
aliases and custom format parser. Paths are canonicalized and URI-encoded, and
hostname lookup supports both the system hostname and `--hostname-bin`.

`make benchmark` compares fixed-string, regular-expression, and one-line-context
searches against the installed `rg` and GNU `grep` using the same generated
fixture, checks matching output, and writes the methodology and results to
`BENCHMARK.md`.
