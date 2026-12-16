import std;
import os;
import regex;
import json;
import base64;

// Query the process CWD directly; launchers do not always refresh PWD.
extern fn getcwd(buffer: u8[4096]&, size: u64) = "getcwd";
// Linux sysconf(_SC_LONG_BIT), used because Goose has no target-width integer cast.
extern fn sysconf(name: i32) -> i32 = "sysconf";
extern fn isatty(fd: i32) -> i32 = "isatty";
extern fn readlink(path: const u8[16]&, buffer: u8[4096]&, size: i32) -> i32 = "readlink";
extern fn statx(directory_fd: i32, path: u8[4096]&, flags: i32, mask: u32, info: Statx&) -> i32 = "statx";
extern fn gripgrep_encoding_label_kind(value: const u8[:]) -> i64;
extern fn gripgrep_iconv_open(encoding_kind: i64) -> i64;
extern fn gripgrep_iconv_decode(handle: i64, input: const u8[:], output: u8[>..]&) -> i32;
extern fn gripgrep_iconv_finish(handle: i64, output: u8[>..]&) -> i32;
extern fn gripgrep_iconv_close(handle: i64);
extern fn gripgrep_decompress_open(path: const u8[:]) -> i64;
extern fn gripgrep_decompress_read(handle: i64, limit: i64, output: u8[>..]&) -> i64;
extern fn gripgrep_decompress_close(handle: i64) -> i32;
extern fn gripgrep_preprocess_open(command: const u8[:], path: const u8[:]) -> i64;

fn stdin_is_readable() -> bool {
    if isatty(0) != 0 { return false; }
    var path: u8[16] = [0; 16];
    for index in 15 { path[index] = "/proc/self/fd/0"[index]; }
    var target: u8[4096] = [0; 4096];
    let length = readlink(path, target, 4096) as! i64;
    if length <= 0 { return false; }
    let name = target[..length];
    if name == "/dev/null" { return false; }
    return !(name.len >= 5 && name[..5] == "/dev/");
}

fn monotonic_ns() -> i64 {
    return clock_ns();
}

fn file_size(path: const u8[:]) -> u64, bool {
    if path.len >= 4096 { return 0, false; }
    var c_path: u8[4096] = [0; 4096];
    for index in path.len { c_path[index] = path[index]; }
    var info = Statx { .. };
    if statx(-100, c_path, 0, 0x200, info) != 0 { return 0, false; }
    return info.Size, true;
}

fn path_is_symlink(path: const u8[:]) -> bool {
    if path.len >= 4096 { return false; }
    var c_path: u8[4096] = [0; 4096];
    for index in path.len { c_path[index] = path[index]; }
    var info = Statx { .. };
    if statx(-100, c_path, 0x100, 0x1, info) != 0 { return false; }
    return info.Mode & 0xf000 == 0xa000;
}

fn file_accessed(path: const u8[:]) -> i64, i64, bool {
    if path.len >= 4096 { return 0, 0, false; }
    var c_path: u8[4096] = [0; 4096];
    for index in path.len { c_path[index] = path[index]; }
    var info = Statx { .. };
    if statx(-100, c_path, 0, 0x20, info) != 0 || info.Mask & 0x20 == 0 { return 0, 0, false; }
    return info.Atime[0] as i64, info.Atime[1] as i64, true;
}

let VERSION: const u8[:] = "0.1.0";
let CHUNK_BYTES = 1048576;
let BINARY_BUFFER_BYTES = 65536;
let BINARY_BYTE_SET = byte_set("\x00");
let MAX_DEPTH = 64;
let IGNORE_RANK_EXPLICIT = 0;
let IGNORE_RANK_GLOBAL_GITIGNORE = -1;
let IGNORE_RANK_GIT_EXCLUDE = 1;
let IGNORE_RANK_GITIGNORE = 2;
let IGNORE_RANK_IGNORE = 3;
let IGNORE_RANK_RGIGNORE = 4;
let OUTPUT_FLUSH_BYTES = 65536;
let ENCODING_AUTO = 0;
let ENCODING_NONE = 1;
let ENCODING_UTF8 = 2;
let ENCODING_UTF16LE = 3;
let ENCODING_UTF16BE = 4;
let ENCODING_RAW = 5;
let ENCODING_SJIS = 6;
let ENCODING_EUCJP = 7;
let ENCODING_WINDOWS_1250 = 8;
let ENCODING_WINDOWS_1251 = 9;
let ENCODING_WINDOWS_1252 = 10;
let ENCODING_WINDOWS_1253 = 11;
let ENCODING_WINDOWS_1254 = 12;
let ENCODING_WINDOWS_1255 = 13;
let ENCODING_WINDOWS_1256 = 14;
let ENCODING_WINDOWS_1257 = 15;
let ENCODING_WINDOWS_1258 = 16;
let ENCODING_WINDOWS_874 = 17;
let ENCODING_IBM866 = 18;
let ENCODING_ISO_8859_2 = 19;
let ENCODING_ISO_8859_3 = 20;
let ENCODING_ISO_8859_4 = 21;
let ENCODING_ISO_8859_5 = 22;
let ENCODING_ISO_8859_6 = 23;
let ENCODING_ISO_8859_7 = 24;
let ENCODING_ISO_8859_8 = 25;
let ENCODING_ISO_8859_8_I = 26;
let ENCODING_ISO_8859_10 = 27;
let ENCODING_ISO_8859_13 = 28;
let ENCODING_ISO_8859_14 = 29;
let ENCODING_ISO_8859_15 = 30;
let ENCODING_ISO_8859_16 = 31;
let ENCODING_GBK = 32;
let ENCODING_GB18030 = 33;
let ENCODING_BIG5 = 34;
let ENCODING_EUCKR = 35;
let ENCODING_ISO2022JP = 36;
let ENCODING_MACINTOSH = 37;
let ENCODING_KOI8R = 38;
let ENCODING_KOI8U = 39;
let ENCODING_XMACCYRILLIC = 40;
let ENCODING_XUSERDEFINED = 41;
// Plain --stats accounts for bytes written through the shared output buffer.
var plain_stats_enabled:       bool = false;
var plain_stats_bytes_printed: i64  = 0;
var no_require_git_enabled:    bool = false;
var no_ignore_exclude_enabled: bool = false;
var no_messages_enabled:       bool = false;

struct GlobRule {
    Include:         bool = true,
    DirectoryOnly:   bool = false,
    Anchored:        bool = false,
    CaseInsensitive: bool = false,
    PatternStart:    i64  = 0,
    PatternEnd:      i64  = 0,
}

struct FileTypeDef {
    Name:    const u8[:],
    Pattern: const u8[:],
    Active:  bool = true,
}

struct FileTypeSelection {
    Name:    const u8[:],
    Include: bool,
}

struct WorkPath {
    ShowFilename: bool,
    Implicit:     bool,
    Order:        i64,
    PathStart:    i64,
    PathLength:   i64,
    HasAccessed:  bool,
    AccessedSec:  i64,
    AccessedNsec: i64,
}

struct IgnoreRule {
    Include:          bool = false,
    DirectoryOnly:    bool = false,
    Anchored:         bool = false,
    HasSlash:         bool = false,
    CaseInsensitive:  bool = false,
    MatchPrefixStart: i64  = 0,
    MatchPrefixEnd:   i64  = 0,
    BaseStart:        i64  = 0,
    BaseEnd:          i64  = 0,
    PatternStart:     i64  = 0,
    PatternEnd:       i64  = 0,
    TypeRank:         i64  = 0,
    Depth:            i64  = 0,
    Sequence:         i64  = 0,
}

struct CaptureName { Name: const u8[:], Index: i64 }
struct MultiLineRecord { Start: i64, End: i64, BodyEnd: i64 }
struct MultiLineMatch { Start: i64, End: i64, StartLine: i64, EndLine: i64 }
struct MultiLineGroup { StartLine: i64, EndLine: i64, FirstMatch: i64, MatchEnd: i64 }
struct InputArg { Kind: i64, Position: i64, Value: const u8[:] }
struct PathRef { Start: i64, Length: i64 }
struct PatternArg { Kind: i64, Value: const u8[:] }
struct PatternRef { Start: i64, Length: i64 }
struct Statx {
    Mask:           u32,
    BlockSize:      u32,
    Attributes:     u64,
    LinkCount:      u32,
    Uid:            u32,
    Gid:            u32,
    Mode:           u16,
    Spare0:         u16,
    Inode:          u64,
    Size:           u64,
    Blocks:         u64,
    AttributesMask: u64,
    Atime:          u64[2],
    Btime:          u64[2],
    Ctime:          u64[2],
    Mtime:          u64[2],
    RdevMajor:      u32,
    RdevMinor:      u32,
    DeviceMajor:    u32,
    DeviceMinor:    u32,
    MountID:        u64,
    DioMemoryAlign: u32,
    DioOffsetAlign: u32,
    Reserved:       u64[12],
}

root struct SearchOptions {
    Pattern:                  const u8[:],
    PatternStorage:           u8[>..],
    PatternSet:               bool,
    NoPatterns:               bool,
    FixedStrings:             bool,
    IgnoreCase:               bool,
    SmartCase:                bool,
    WordRegexp:               bool,
    RegexWordBoundaries:      bool,
    LineRegexp:               bool,
    InvertMatch:              bool,
    Passthru:                 bool,
    StopOnNonmatch:           bool,
    LineNumber:               bool,
    Column:                   bool,
    ByteOffset:               bool,
    Vimgrep:                  bool,
    Count:                    bool,
    CountMatches:             bool,
    IncludeZero:              bool,
    Quiet:                    bool,
    ColorAlways:              bool,
    ColorPathNone:            bool,
    ColorMatchBackground:     bool,
    ColorLineNone:            bool,
    BinarySearchAndSuppress:  bool,
    Mmap:                     bool,
    SearchZip:                bool,
    Preprocessor:             const u8[:],
    PreGlobText:              u8[>..],
    PreGlobRules:             GlobRule[>..],
    Json:                     bool,
    Stats:                    bool,
    Files:                    bool,
    FilesWithMatches:         bool,
    FilesWithoutMatch:        bool,
    Null:                     bool,
    NullData:                 bool,
    Crlf:                     bool,
    Multiline:                bool,
    MultilineDotall:          bool,
    MultilineAnchors:         bool,
    OnlyMatching:             bool,
    Trim:                     bool,
    MaxColumnsPreview:        bool,
    Text:                     bool,
    EncodingMode:             i64 = ENCODING_AUTO,
    StartAnchor:              bool,
    EndAnchor:                bool,
    AbsoluteStartAnchor:      bool,
    BoundaryMarker:           u8[>..],
    Hidden:                   bool,
    FollowSymlinks:           bool,
    NoIgnore:                 bool,
    NoIgnoreVCS:              bool,
    NoIgnoreDot:              bool,
    NoIgnoreParent:           bool,
    NoIgnoreFiles:            bool,
    IgnoreCaseInsensitive:    bool,
    UnrestrictedLevel:        i64,
    ForceFilename:            bool,
    SuppressFilename:         bool,
    Heading:                  bool,
    ContextSeparator:         u8[>..],
    ContextSeparatorEnabled:  bool = true,
    FieldMatchSeparator:      u8[>..],
    FieldMatchSeparatorSet:   bool,
    FieldContextSeparator:    u8[>..],
    FieldContextSeparatorSet: bool,
    BeforeContext:            i64,
    AfterContext:             i64,
    BeforeContextSet:         bool,
    AfterContextSet:          bool,
    MaxCount:                 i64 = -1,
    MaxBytes:                 i64 = -1,
    MaxFilesize:              u64,
    MaxFilesizeSet:           bool,
    MaxColumns:               i64,
    MaxDepth:                 i64 = -1,
    Replacement:              const u8[:],
    ReplacementSet:           bool,
    ThreadCount:              i64,
    ThreadsSet:               bool,
    PathSeparator:            u8,
    PathSeparatorSet:         bool,
    SortPaths:                bool,
    SortAccessed:             bool,
    SortReverse:              bool,
    ImplicitPath:             bool,
    SkipTable:                i64[>..],
    GlobText:                 u8[>..],
    GlobRules:                GlobRule[>..],
    TypeDefinitions:          FileTypeDef[>..],
    TypeSelections:           FileTypeSelection[>..],
    TypeList:                 bool,
    GlobCaseInsensitive:      bool,
    IgnoreFiles:              const u8[:][>..],
    CaptureNames:             CaptureName[>..],
}

root struct SearchState {
    AnyMatch:               bool,
    HadError:               bool,
    SearchedAny:            bool,
    PreviousContextOutput:  bool,
    PreviousHeadingOutput:  bool,
    NoIgnoreVCS:            bool,
    NoIgnoreDot:            bool,
    NoIgnoreFiles:          bool,
    IgnoreCaseInsensitive:  bool,
    IgnoreText:             u8[>..],
    IgnoreRules:            IgnoreRule[>..],
    IgnoreSequence:         i64,
    MatchCount:             i64,
    JsonBeginPrinted:       bool,
    JsonFileBytesPrinted:   i64,
    JsonFileBytesSearched:  i64,
    JsonFileMatchedLines:   i64,
    JsonFileMatches:        i64,
    JsonFileStartNs:        i64,
    JsonSearches:           i64,
    JsonSearchesWithMatch:  i64,
    JsonBytesSearched:      i64,
    JsonBytesPrinted:       i64,
    JsonMatchedLines:       i64,
    JsonElapsedNs:          i64,
    JsonMatches:            i64,
    StatsSearches:          i64,
    StatsSearchesWithMatch: i64,
    StatsBytesSearched:     i64,
    StatsMatchedLines:      i64,
    StatsMatches:           i64,
}

root struct ContextState {
    // These offsets drop old context lines without shifting the retained window.
    BeforeText:        u8[>..]  = [],
    BeforeTextStart:   i64      = 0,
    BeforeNumbers:     i64[>..] = [],
    BeforeNumberStart: i64      = 0,
    BeforeOffsets:     i64[>..] = [],
    AfterUntil:        i64      = 0,
    LastPrinted:       i64      = 0,
    PrintedAny:        bool     = false,
    HeadingPrinted:    bool     = false,
    Stopped:           bool     = false,
}

root struct Utf16Decoder {
    LittleEndian: bool,
    PendingByte:  i64 = -1,
    PendingHigh:  i64 = -1,
}

fn usage() {
    write_stdout("Usage: grip/gg [OPTIONS] PATTERN [PATH ...]\n");
    write_stdout("Search text files recursively with Goose regex or fixed strings.\n\n");
    write_stdout("  -e PATTERN       Set the search pattern\n");
    write_stdout("  -F, --fixed-strings  Match a literal string\n");
    write_stdout("  -w, --word-regexp    Match whole ASCII words\n");
    write_stdout("  -x, --line-regexp    Match whole lines\n");
    write_stdout("      --no-unicode    Search using byte-oriented regex semantics\n");
    write_stdout("  -s, --case-sensitive  Search case sensitively\n");
    write_stdout("  -S, --smart-case     Search case insensitively for lowercase patterns\n");
    write_stdout("      --null-data     Treat NUL bytes as record terminators\n");
    write_stdout("  -z, --search-zip     Search in compressed files\n");
    write_stdout("      --no-search-zip  Stop searching compressed files\n");
    write_stdout("      --pre COMMAND    Search command output for each file\n");
    write_stdout("      --no-pre         Disable the preprocessor\n");
    write_stdout("      --pre-glob GLOB  Limit which files use the preprocessor\n");
    write_stdout("      --crlf          Treat CRLF as a line terminator\n");
    write_stdout("      --no-crlf       Treat only LF as a line terminator\n");
    write_stdout("  -U, --multiline     Search across line boundaries\n");
    write_stdout("      --multiline-dotall  Also let . match line terminators\n");
    write_stdout("  -i, --ignore-case    Ignore ASCII case\n");
    write_stdout("  -n, --line-number    Print line numbers\n");
    write_stdout("  -b, --byte-offset    Print 0-based byte offsets\n");
    write_stdout("      --column         Print one-based match columns\n");
    write_stdout("      --context-separator TEXT  Set the context group separator\n");
    write_stdout("      --no-context-separator    Do not separate context groups\n");
    write_stdout("      --dfa-size-limit SIZE     Validate the regex DFA size limit\n");
    write_stdout("      --vimgrep        Print path:line:column:line for each match\n");
    write_stdout("  -c, --count          Print matching line counts\n");
    write_stdout("      --count-matches  Print total matches per file\n");
    write_stdout("      --include-zero / --no-include-zero  Include / omit zero-count files\n");
    write_stdout("  -q, --quiet          Suppress normal output\n");
    write_stdout("      --no-messages / --messages  Suppress / show some error messages\n");
    write_stdout("      --json          Print search results as JSON Lines\n");
    write_stdout("      --stats         Print search statistics\n");
    write_stdout("  -m NUM, --max-count NUM  Stop after NUM matches per file\n");
    write_stdout("      --max-bytes NUM  Search at most NUM bytes from each file or stdin\n");
    write_stdout("      --max-filesize SIZE  Skip files larger than SIZE (K, M, or G suffixes)\n");
    write_stdout("  -M NUM, --max-columns NUM Omit lines longer than NUM bytes\n");
    write_stdout("      --max-columns-preview  Show a prefix of long lines\n");
    write_stdout("  -r TEXT, --replace TEXT  Replace each match with TEXT\n");
    write_stdout("  -d NUM, --max-depth NUM Descend at most NUM directories\n");
    write_stdout("  -j NUM, --threads NUM  Set the requested search thread count\n");
    write_stdout("      --heading       Print each file name as a heading\n");
    write_stdout("      --files          List files that would be searched\n");
    write_stdout("      --in PATH        Read input paths from a line-delimited file\n");
    write_stdout("      --in0 PATH       Read NUL-delimited input paths from a file\n");
    write_stdout("  -l, --files-with-matches  Print matching file names\n");
    write_stdout("      --files-without-match Print non-matching file names\n");
    write_stdout("      --null           Print a NUL after file names\n");
    write_stdout("  -o, --only-matching  Print only matched parts of lines\n");
    write_stdout("      --trim           Remove leading ASCII whitespace from printed lines\n");
    write_stdout("  -A, --after-context N  Print N lines after each match\n");
    write_stdout("  -B, --before-context N Print N lines before each match\n");
    write_stdout("  -C, --context N        Print N lines before and after each match\n");
    write_stdout("      --passthru      Print all lines, marking non-matches as context\n");
    write_stdout("      --stop-on-nonmatch  Stop after the first non-match following a match\n");
    write_stdout("      --no-require-git  Respect .gitignore outside a Git repository\n");
    write_stdout("      --require-git     Require a Git repository for .gitignore rules\n");
    write_stdout("  -g, --glob GLOB        Include or exclude paths with a glob\n");
    write_stdout("  -t, --type TYPE       Only search files matching a type\n");
    write_stdout("  -T, --type-not TYPE   Exclude files matching a type\n");
    write_stdout("      --type-add SPEC  Add a file type definition\n");
    write_stdout("      --type-clear TYPE Clear a file type definition\n");
    write_stdout("      --type-list      List supported file types\n");
    write_stdout("  -G, --glob-not GLOB  Exclude paths with a glob\n");
    write_stdout("      --iglob GLOB     Match a glob without ASCII case sensitivity\n");
    write_stdout("      --glob-case-insensitive\n");
    write_stdout("      --path-separator S Set the separator used when printing paths\n");
    write_stdout("      --sort path       Sort files by path\n");
    write_stdout("      --sortr path      Sort files by path in reverse order\n");
    write_stdout("      --sort accessed  Sort files by last access time\n");
    write_stdout("      --sortr accessed Sort files by last access time in reverse order\n");
    write_stdout("      --sort-files      Alias for --sort path\n");
    write_stdout("  -a, --text           Search binary files as text\n");
    write_stdout("  -E, --encoding TYPE  Decode text encodings; auto detects a BOM\n");
    write_stdout("      --no-encoding    Reset encoding detection to auto\n");
    write_stdout("      --mmap, --no-mmap Select memory mapping behavior (results are unchanged)\n");
    write_stdout("  -v, --invert-match   Select non-matching lines\n");
    write_stdout("      --hidden         Search hidden files and directories\n");
    write_stdout("  -L, --follow         Follow symbolic links while traversing\n");
    write_stdout("      --no-follow      Stop following symbolic links\n");
    write_stdout("      --no-ignore      Do not read or apply ignore rules\n");
    write_stdout("      --no-ignore-vcs  Do not read VCS ignore files\n");
    write_stdout("      --no-ignore-parent  Do not read ignore files from parent directories\n");
    write_stdout("      --no-ignore-exclude / --ignore-exclude  Disable / enable local exclude rules\n");
    write_stdout("      --no-ignore-dot  Do not read .ignore or .rgignore files\n");
    write_stdout("      --ignore-file P   Add ignore patterns from P\n");
    write_stdout("      --no-ignore-files / --ignore-files  Disable / enable ignore files\n");
    write_stdout("      --ignore-file-case-insensitive / --no-ignore-file-case-insensitive  Match ignore rules without case\n");
    write_stdout("  -u, --unrestricted  Relax ignore, hidden, and binary filtering\n");
    write_stdout("  -H                   Always print file names\n");
    write_stdout("      --no-filename    Suppress file names\n");
    write_stdout("      --no-config      Do not read RIPGREP_CONFIG_PATH\n");
    write_stdout("  -h, --help           Show this help\n");
    write_stdout("      --version        Show version information\n");
}

fn report_error(message: const u8[:]) {
    write_stderr(str("grip/gg: ", message, "\n"));
}

fn report_io_error(message: const u8[:]) {
    if !no_messages_enabled { report_error(message); }
}

fn report_nothing_searched_warning() {
    write_stderr("rg: No files were searched, which means ripgrep probably applied a filter you didn't expect.\nRunning with --debug will show why files are being skipped.\n");
}

fn lower_ascii(byte: u8) -> u8 {
    if byte >= 'A' && byte <= 'Z' { return byte + 32; }
    return byte;
}

fn fixed_find(text: const u8[:], from: i64, options: const SearchOptions&) -> i64 {
    let pattern = options.Pattern;
    let ignore_case = options.IgnoreCase;
    if from < 0 || from > text.len { return -1; }
    if pattern.len == 0 { return from; }
    if pattern.len > text.len - from { return -1; }

    let last_start = text.len - pattern.len;
    var start = from;
    while start <= last_start {
        var same = true;
        var index = pattern.len;
        while index > 0 {
            index -= 1;
            let left = text[start + index];
            let right = pattern[index];
            if ignore_case {
                if lower_ascii(left) != lower_ascii(right) { same = false; break; }
            } else if left != right { same = false; break; }
        }
        if same { return start; }
        let tail = if ignore_case { lower_ascii(text[start + pattern.len - 1]) } else { text[start + pattern.len - 1] };
        var step = options.SkipTable[tail];
        if step < 1 { step = 1; }
        start += step;
    }
    return -1;
}

fn fixed_matches(text: const u8[:], options: const SearchOptions&) -> bool {
    return fixed_find(text, 0, options) >= 0;
}

fn glob_class_contains(class: const u8[:], byte: u8) -> bool {
    if class.len == 0 { return false; }
    var index = 0;
    var negate = false;
    if class[0] == '!' || class[0] == '^' {
        negate = true;
        index = 1;
    }
    var found = false;
    while index < class.len {
        let first = class[index];
        if index + 2 < class.len && class[index + 1] == '-' {
            let last = class[index + 2];
            if byte >= first && byte <= last { found = true; }
            index += 3;
        } else {
            if byte == first { found = true; }
            index += 1;
        }
    }
    return if negate { !found } else { found };
}

recursive fn glob_match_from(pattern: const u8[:], pattern_at: i64, text: const u8[:], text_at: i64) -> bool {
    if pattern_at >= pattern.len { return text_at == text.len; }
    let current = pattern[pattern_at];
    if current == '*' {
        let doubled = pattern_at + 1 < pattern.len && pattern[pattern_at + 1] == '*';
        if doubled {
            let next_pattern = pattern_at + 2;
            if next_pattern < pattern.len && pattern[next_pattern] == '/' {
                let after_separator = next_pattern + 1;
                if glob_match_from(pattern, after_separator, text, text_at) { return true; }
                var scan = text_at;
                while scan < text.len {
                    if text[scan] == '/' && glob_match_from(pattern, after_separator, text, scan + 1) { return true; }
                    scan += 1;
                }
                return false;
            }
            if glob_match_from(pattern, next_pattern, text, text_at) { return true; }
            var scan = text_at;
            while scan < text.len {
                scan += 1;
                if glob_match_from(pattern, next_pattern, text, scan) { return true; }
            }
            return false;
        }
        if glob_match_from(pattern, pattern_at + 1, text, text_at) { return true; }
        var scan = text_at;
        while scan < text.len && text[scan] != '/' {
            scan += 1;
            if glob_match_from(pattern, pattern_at + 1, text, scan) { return true; }
        }
        return false;
    }
    if text_at >= text.len { return false; }
    if current == '?' {
        if text[text_at] == '/' { return false; }
        return glob_match_from(pattern, pattern_at + 1, text, text_at + 1);
    }
    if current == '[' {
        let close_offset = find(pattern[pattern_at + 1..], "]");
        if close_offset >= 0 && text[text_at] != '/' {
            let close = pattern_at + 1 + close_offset;
            if glob_class_contains(pattern[pattern_at + 1..close], text[text_at]) {
                return glob_match_from(pattern, close + 1, text, text_at + 1);
            }
            return false;
        }
    }
    if current == '\\' && pattern_at + 1 < pattern.len {
        if text[text_at] != pattern[pattern_at + 1] { return false; }
        return glob_match_from(pattern, pattern_at + 2, text, text_at + 1);
    }
    if text[text_at] != current { return false; }
    return glob_match_from(pattern, pattern_at + 1, text, text_at + 1);
}

fn glob_match_case(pattern: const u8[:], text: const u8[:], case_insensitive: bool) -> bool {
    if !case_insensitive { return glob_match_from(pattern, 0, text, 0); }
    var folded_pattern: u8[>..] = [];
    var folded_text:    u8[>..] = [];
    for byte in pattern { folded_pattern.push(lower_ascii(byte)); }
    for byte in text { folded_text.push(lower_ascii(byte)); }
    return glob_match_from(folded_pattern, 0, folded_text, 0);
}

fn strip_dot_slash(path: const u8[:]) -> const u8[:] {
    var result = path;
    while result.len >= 2 && result[..2] == "./" { result = result[2..]; }
    return result;
}

fn glob_matches_path(pattern: const u8[:], path: const u8[:], anchored: bool, has_slash: bool) -> bool {
    let clean_path = strip_dot_slash(path);
    if anchored || has_slash { return glob_match_from(pattern, 0, clean_path, 0); }
    var start = 0;
    while start <= clean_path.len {
        let relative_end = find(clean_path[start..], "/");
        let end = if relative_end < 0 { clean_path.len } else { start + relative_end };
        if glob_match_from(pattern, 0, clean_path[start..end], 0) { return true; }
        if relative_end < 0 { break; }
        start = end + 1;
    }
    return false;
}

fn glob_matches_path_case(pattern: const u8[:], path: const u8[:], anchored: bool, has_slash: bool) -> bool {
    var folded_pattern: u8[>..] = [];
    var folded_path:    u8[>..] = [];
    for byte in pattern { folded_pattern.push(lower_ascii(byte)); }
    for byte in path { folded_path.push(lower_ascii(byte)); }
    return glob_matches_path(folded_pattern, folded_path, anchored, has_slash);
}

fn add_file_type_rule(options: SearchOptions&, name: const u8[:], pattern: const u8[:]) {
    options.TypeDefinitions.push(FileTypeDef { Name: name, Pattern: pattern, Active: true });
}

fn add_default_file_types(options: SearchOptions&) {
    add_file_type_rule(options, "c", "*.c");
    add_file_type_rule(options, "c", "*.h");
    add_file_type_rule(options, "cpp", "*.cc");
    add_file_type_rule(options, "cpp", "*.cpp");
    add_file_type_rule(options, "cpp", "*.cxx");
    add_file_type_rule(options, "cpp", "*.hh");
    add_file_type_rule(options, "cpp", "*.hpp");
    add_file_type_rule(options, "cpp", "*.hxx");
    add_file_type_rule(options, "css", "*.css");
    add_file_type_rule(options, "dart", "*.dart");
    add_file_type_rule(options, "elixir", "*.ex");
    add_file_type_rule(options, "elixir", "*.exs");
    add_file_type_rule(options, "go", "*.go");
    add_file_type_rule(options, "haskell", "*.hs");
    add_file_type_rule(options, "html", "*.htm");
    add_file_type_rule(options, "html", "*.html");
    add_file_type_rule(options, "java", "*.java");
    add_file_type_rule(options, "js", "*.js");
    add_file_type_rule(options, "json", "*.json");
    add_file_type_rule(options, "kotlin", "*.kt");
    add_file_type_rule(options, "kotlin", "*.kts");
    add_file_type_rule(options, "lua", "*.lua");
    add_file_type_rule(options, "make", "Makefile");
    add_file_type_rule(options, "make", "*.mk");
    add_file_type_rule(options, "md", "*.md");
    add_file_type_rule(options, "perl", "*.pl");
    add_file_type_rule(options, "perl", "*.pm");
    add_file_type_rule(options, "php", "*.php");
    add_file_type_rule(options, "py", "*.py");
    add_file_type_rule(options, "python", "*.py");
    add_file_type_rule(options, "rb", "*.rb");
    add_file_type_rule(options, "rust", "*.rs");
    add_file_type_rule(options, "sh", "*.sh");
    add_file_type_rule(options, "sql", "*.sql");
    add_file_type_rule(options, "swift", "*.swift");
    add_file_type_rule(options, "toml", "*.toml");
    add_file_type_rule(options, "ts", "*.ts");
    add_file_type_rule(options, "ts", "*.tsx");
    add_file_type_rule(options, "xml", "*.xml");
    add_file_type_rule(options, "yaml", "*.yaml");
    add_file_type_rule(options, "yaml", "*.yml");
}

fn clear_file_type(name: const u8[:], options: SearchOptions&) {
    for index in options.TypeDefinitions.len {
        if options.TypeDefinitions[index].Name == name { options.TypeDefinitions[index].Active = false; }
    }
}

fn select_file_type(name: const u8[:], include: bool, options: SearchOptions&) -> bool {
    if name.len == 0 {
        report_error("file type name must not be empty");
        return false;
    }
    options.TypeSelections.push(FileTypeSelection { Name: name, Include: include });
    return true;
}

fn add_file_type_definition(specification: const u8[:], options: SearchOptions&) -> bool {
    let separator = find(specification, ":");
    if separator <= 0 || separator + 1 >= specification.len {
        report_error(str("invalid file type definition: ", specification));
        return false;
    }
    let name = specification[..separator];
    let definition = specification[separator + 1..];
    if definition.len >= 8 && definition[..8] == "include:" {
        let names = definition[8..];
        if names.len == 0 { report_error(str("invalid file type definition: ", specification)); return false; }
        var included_names: const u8[:][>..] = [];
        var start = 0;
        while start < names.len {
            let relative_end = find(names[start..], ",");
            let end = if relative_end < 0 { names.len } else { start + relative_end };
            if end == start { report_error(str("invalid file type definition: ", specification)); return false; }
            included_names.push(names[start..end]);
            if relative_end < 0 { break; }
            start = end + 1;
            if start >= names.len { report_error(str("invalid file type definition: ", specification)); return false; }
        }
        var included_patterns: const u8[:][>..] = [];
        let definition_count = options.TypeDefinitions.len;
        for included_name in included_names {
            var found = false;
            for index in definition_count {
                let existing = options.TypeDefinitions[index];
                if existing.Active && existing.Name == included_name {
                    included_patterns.push(existing.Pattern);
                    found = true;
                }
            }
            if !found { report_error(str("unrecognized file type: ", included_name)); return false; }
        }
        for pattern in included_patterns { add_file_type_rule(options, name, pattern); }
        return true;
    }
    add_file_type_rule(options, name, definition);
    return true;
}

fn file_type_exists(name: const u8[:], options: const SearchOptions&) -> bool {
    if name == "all" { return true; }
    for index in options.TypeDefinitions.len {
        if options.TypeDefinitions[index].Active && options.TypeDefinitions[index].Name == name { return true; }
    }
    return false;
}

fn file_type_matches(path: const u8[:], name: const u8[:], options: const SearchOptions&) -> bool {
    var filename_start = 0;
    for index in path.len { if path[index] == '/' { filename_start = index + 1; } }
    let filename = path[filename_start..];
    for index in options.TypeDefinitions.len {
        let definition = options.TypeDefinitions[index];
        if !definition.Active || (name != "all" && definition.Name != name) { continue; }
        if glob_match_from(definition.Pattern, 0, filename, 0) { return true; }
    }
    return false;
}

fn file_type_allowed(path: const u8[:], is_directory: bool, options: const SearchOptions&) -> bool {
    if is_directory || options.TypeSelections.len == 0 { return true; }
    var has_include = false;
    for selection in options.TypeSelections { if selection.Include { has_include = true; break; } }
    var allowed = !has_include;
    for selection in options.TypeSelections {
        if file_type_matches(path, selection.Name, options) { allowed = selection.Include; }
    }
    return allowed;
}

fn validate_file_type_selections(options: const SearchOptions&) -> bool {
    for selection in options.TypeSelections {
        if !file_type_exists(selection.Name, options) {
            report_error(str("unrecognized file type: ", selection.Name));
            return false;
        }
    }
    return true;
}

fn print_file_types(options: const SearchOptions&) {
    for index in options.TypeDefinitions.len {
        let definition = options.TypeDefinitions[index];
        if !definition.Active { continue; }
        var already_printed = false;
        for earlier in index {
            if options.TypeDefinitions[earlier].Active && options.TypeDefinitions[earlier].Name == definition.Name {
                already_printed = true;
                break;
            }
        }
        if already_printed { continue; }
        write_stdout(definition.Name);
        write_stdout(": ");
        var first_pattern = true;
        for candidate in options.TypeDefinitions {
            if !candidate.Active || candidate.Name != definition.Name { continue; }
            if !first_pattern { write_stdout(","); }
            write_stdout(candidate.Pattern);
            first_pattern = false;
        }
        write_stdout("\n");
    }
}

fn relative_to_base(path: const u8[:], base: const u8[:]) -> const u8[:], bool {
    if base == "." {
        if path == "." { return "", true; }
        if path.len >= 2 && path[..2] == "./" { return path[2..], true; }
        if path == ".." || (path.len >= 3 && path[..3] == "../") { return "", false; }
        if path.len > 0 && path[0] == '/' {
            var cwd_buffer: u8[4096] = [0; 4096];
            getcwd(cwd_buffer, 4096);
            var cwd_length = 0;
            while cwd_length < cwd_buffer.len && cwd_buffer[cwd_length] != 0 { cwd_length += 1; }
            if cwd_length == 0 || cwd_length == cwd_buffer.len { return "", false; }
            let cwd = cwd_buffer[..cwd_length];
            if path == cwd { return "", true; }
            if cwd == "/" && path[0] == '/' { return path[1..], true; }
            if path.len > cwd.len && path[..cwd.len] == cwd && path[cwd.len] == '/' {
                return path[cwd.len + 1..], true;
            }
            return "", false;
        }
        return path, true;
    }
    if base == "/" {
        if path.len > 0 && path[0] == '/' { return path[1..], true; }
        return "", false;
    }
    if path == base { return "", true; }
    if path.len > base.len && path[..base.len] == base && path[base.len] == '/' {
        return path[base.len + 1..], true;
    }
    return "", false;
}

fn ignore_rule_matches_one(
    rule: const IgnoreRule&, pattern: const u8[:], relative: const u8[:], is_directory: bool,
) -> bool {
    if rule.DirectoryOnly && !is_directory { return false; }
    if rule.CaseInsensitive { return glob_matches_path_case(pattern, relative, rule.Anchored, rule.HasSlash); }
    return glob_matches_path(pattern, relative, rule.Anchored, rule.HasSlash);
}

fn ignore_rule_matches(
    rule: const IgnoreRule&, path: const u8[:], is_directory: bool, rules_text: const u8[:],
) -> bool {
    let relative, inside = relative_to_base(path, rules_text[rule.BaseStart..rule.BaseEnd]);
    if !inside || relative.len == 0 { return false; }
    let pattern = rules_text[rule.PatternStart..rule.PatternEnd];
    let prefix = rules_text[rule.MatchPrefixStart..rule.MatchPrefixEnd];
    if prefix.len > 0 {
        var match_path: u8[>..] = [];
        match_path.append(prefix);
        match_path.push('/');
        match_path.append(relative);
        if ignore_rule_matches_one(rule, pattern, match_path, is_directory) { return true; }
        for slash in match_path.len {
            if match_path[slash] == '/' && ignore_rule_matches_one(rule, pattern, match_path[..slash], true) {
                return true;
            }
        }
        return false;
    }
    if ignore_rule_matches_one(rule, pattern, relative, is_directory) { return true; }
    for slash in relative.len {
        if relative[slash] == '/' && ignore_rule_matches_one(rule, pattern, relative[..slash], true) { return true; }
    }
    return false;
}

fn analyze_line_anchors(pattern: const u8[:]) -> bool, bool, bool {
    var start_anchor = false;
    var end_anchor = false;
    var valid = true;
    var escaped = false;
    var in_class = false;
    var depth = 0;
    var top_level_alternation = false;
    var index = 0;
    while index < pattern.len {
        let current = pattern[index];
        if escaped {
            escaped = false;
            index += 1;
            continue;
        }
        if current == '\\' {
            escaped = true;
            index += 1;
            continue;
        }
        if in_class {
            if current == ']' { in_class = false; }
            index += 1;
            continue;
        }
        if current == '[' { in_class = true; }
        else if current == '(' { depth += 1; }
        else if current == ')' { depth -= 1; }
        else if current == '|' && depth == 0 { top_level_alternation = true; }
        else if current == '^' {
            if index == 0 { start_anchor = true; }
            else { valid = false; }
        } else if current == '$' {
            if index + 1 == pattern.len { end_anchor = true; }
            else { valid = false; }
        }
        index += 1;
    }
    if (start_anchor || end_anchor) && top_level_alternation { valid = false; }
    return start_anchor, end_anchor, valid;
}

fn marker_for_attempt(attempt: i64) -> u8[>..] {
    var marker: u8[>..] = [];
    var value = attempt;
    for index in 8 {
        marker.push(((value % 255) + 1) as u8);
        value /= 255;
    }
    return marker;
}

fn marker_has_overlap(marker: const u8[:]) -> bool {
    var overlap = 1;
    while overlap < marker.len {
        if marker[..overlap] == marker[marker.len - overlap..] { return true; }
        overlap += 1;
    }
    return false;
}

fn marker_is_boundary_unique(text: const u8[:], marker: const u8[:], prefix: bool, suffix: bool) -> bool {
    if marker_has_overlap(marker) { return false; }
    var padded: u8[>..] = [];
    if prefix { padded.append(marker); }
    padded.append(text);
    if suffix { padded.append(marker); }
    let suffix_start = (if prefix { marker.len } else { 0 }) + text.len;
    let expected_count = (if prefix { 1 } else { 0 }) + (if suffix { 1 } else { 0 });
    var seen_count = 0;
    var offset = 0;
    while offset + marker.len <= padded.len {
        let relative = find(padded[offset..], marker);
        if relative < 0 { break; }
        let position = offset + relative;
        if (prefix && position == 0) || (suffix && position == suffix_start) { seen_count += 1; }
        else { return false; }
        offset = position + 1;
    }
    return seen_count == expected_count;
}

fn default_boundary_marker(prefix: bool, suffix: bool) -> u8[>..] {
    var attempt = 0;
    while true {
        let marker = marker_for_attempt(attempt);
        if marker_is_boundary_unique("", marker, prefix, suffix) { return marker; }
        attempt += 1;
    }
    return marker_for_attempt(0);
}

fn append_marker_pattern(pattern: u8[>..]&, marker: const u8[:]) {
    let hex = "0123456789ABCDEF";
    for index in marker.len {
        let byte = marker[index] as i64;
        pattern.append("\\x");
        pattern.push(hex[byte / 16]);
        pattern.push(hex[byte % 16]);
    }
}

fn regex_pattern_body(pattern: const u8[:]) -> const u8[:] {
    if pattern.len >= 5 && pattern[..5] == "(?-u)" { return pattern[5..]; }
    return pattern;
}

fn normalize_outer_word_boundaries(options: SearchOptions&) {
    if options.FixedStrings || options.PatternSet || options.LineRegexp { return; }
    let pattern = options.Pattern;
    let prefix_length = if pattern.len >= 5 && pattern[..5] == "(?-u)" { 5 } else { 0 };
    if pattern.len < prefix_length + 5 { return; }
    if pattern[prefix_length..prefix_length + 2] != "\\b"
        || pattern[pattern.len - 2..] != "\\b" { return; }
    options.Pattern = pattern[prefix_length + 2..pattern.len - 2];
    options.RegexWordBoundaries = true;
}

fn normalize_absolute_start_anchor(options: SearchOptions&) {
    if options.FixedStrings || options.PatternSet { return; }
    let pattern = options.Pattern;
    let prefix_length = if pattern.len >= 5 && pattern[..5] == "(?-u)" { 5 } else { 0 };
    let body = pattern[prefix_length..];
    if body.len < 2 || body[..2] != "\\A" { return; }
    options.AbsoluteStartAnchor = true;
}

fn scoped_multiline_flag_end(pattern: const u8[:], start: i64) -> i64 {
    if start + 2 >= pattern.len || pattern[start..start + 2] != "(?" { return -1; }
    var index = start + 2;
    var has_multiline = false;
    while index < pattern.len {
        let byte = pattern[index];
        if byte == ':' { return if has_multiline { index } else { -1 }; }
        if byte == 'm' { has_multiline = true; }
        else if byte != '-' && byte != 'i' && byte != 's' && byte != 'U' && byte != 'u' && byte != 'x' {
            return -1;
        }
        index += 1;
    }
    return -1;
}

fn scoped_group_has_line_anchor(pattern: const u8[:], body_start: i64) -> bool {
    var depth = 1;
    var index = body_start;
    var in_class = false;
    var escaped = false;
    while index < pattern.len {
        let byte = pattern[index];
        if escaped { escaped = false; }
        else if byte == '\\' { escaped = true; }
        else if in_class {
            if byte == ']' { in_class = false; }
        } else if byte == '[' { in_class = true; }
        else if byte == '^' || byte == '$' { return true; }
        else if byte == '(' { depth += 1; }
        else if byte == ')' {
            depth -= 1;
            if depth == 0 { return false; }
        }
        index += 1;
    }
    return true;
}

fn append_scoped_flags_without_multiline(output: u8[>..]&, pattern: const u8[:], start: i64, colon: i64) {
    let flags_start = start + 2;
    var negative_start = -1;
    var index = flags_start;
    while index < colon {
        if pattern[index] == '-' { negative_start = index; break; }
        index += 1;
    }
    output.append("(?");
    let positive_end = if negative_start >= 0 { negative_start } else { colon };
    for flag_index in flags_start..positive_end {
        if pattern[flag_index] != 'm' { output.push(pattern[flag_index]); }
    }
    if negative_start >= 0 {
        var has_negative_flag = false;
        for flag_index in (negative_start + 1)..colon {
            if pattern[flag_index] != 'm' { has_negative_flag = true; break; }
        }
        if has_negative_flag {
            output.push('-');
            for flag_index in (negative_start + 1)..colon {
                if pattern[flag_index] != 'm' { output.push(pattern[flag_index]); }
            }
        }
    }
    output.push(':');
}

fn append_regex_pattern_mode(
    output: u8[>..]&, pattern: const u8[:], multiline_anchors: bool, marker: const u8[:],
) {
    let body = regex_pattern_body(pattern);
    var index = 0;
    var in_class = false;
    while index < body.len {
        if !in_class && index + 7 <= body.len && body[index..index + 7] == "\\p{Any}" {
            output.append("(?s:.)");
            index += 7;
        } else if !in_class && index + 2 <= body.len && body[index..index + 2] == "(?" {
            let colon = scoped_multiline_flag_end(body, index);
            if colon >= 0 && (multiline_anchors || !scoped_group_has_line_anchor(body, colon + 1)) {
                append_scoped_flags_without_multiline(output, body, index, colon);
                index = colon + 1;
            } else {
                output.push(body[index]);
                index += 1;
            }
        } else if body[index] == '\\' && index + 1 < body.len {
            output.append(body[index..index + 2]);
            index += 2;
        } else if multiline_anchors && !in_class && body[index] == '^' {
            output.append("(?:\\n|");
            append_marker_pattern(output, marker);
            output.push(')');
            index += 1;
        } else if multiline_anchors && !in_class && body[index] == '$' {
            output.append("(?:\\n|");
            append_marker_pattern(output, marker);
            output.push(')');
            index += 1;
        } else {
            if body[index] == '[' { in_class = true; }
            else if body[index] == ']' { in_class = false; }
            output.push(body[index]);
            index += 1;
        }
    }
}

fn append_regex_pattern(output: u8[>..]&, pattern: const u8[:]) {
    append_regex_pattern_mode(output, pattern, false, "");
}

fn regex_hex_escape_is_zero(pattern: const u8[:], start: i64) -> bool {
    let digits_start = start + 2;
    if digits_start >= pattern.len { return false; }
    if pattern[digits_start] == '{' {
        var cursor = digits_start + 1;
        var has_digit = false;
        while cursor < pattern.len && pattern[cursor] != '}' {
            let digit = hex_digit(pattern[cursor]);
            if digit < 0 || digit != 0 { return false; }
            has_digit = true;
            cursor += 1;
        }
        return has_digit && cursor < pattern.len && pattern[cursor] == '}';
    }
    if pattern[start + 1] != 'x' || digits_start + 1 >= pattern.len { return false; }
    return hex_digit(pattern[digits_start]) == 0 && hex_digit(pattern[digits_start + 1]) == 0;
}

fn regex_pattern_contains_nul_escape(pattern: const u8[:]) -> bool {
    var index = 0;
    var in_class = false;
    var negated_class = false;
    while index < pattern.len {
        if pattern[index] == '\\' && index + 1 < pattern.len {
            let escaped = pattern[index + 1];
            let is_zero_hex = (escaped == 'x' || escaped == 'u') && regex_hex_escape_is_zero(pattern, index);
            let is_zero_unicode = escaped == 'u' && index + 2 < pattern.len
                && pattern[index + 2] == '{' && regex_hex_escape_is_zero(pattern, index);
            if (!in_class || !negated_class)
                && (is_zero_hex || is_zero_unicode || escaped == '0') { return true; }
            index += 2;
            continue;
        }
        if in_class {
            if pattern[index] == ']' { in_class = false; negated_class = false; }
            index += 1;
            continue;
        }
        if pattern[index] == '[' {
            in_class = true;
            negated_class = index + 1 < pattern.len && pattern[index + 1] == '^';
            index += if negated_class { 2 } else { 1 };
            continue;
        }
        index += 1;
    }
    return false;
}

fn regex_has_prefix_anchor(pattern: const u8[:]) -> bool {
    let body = regex_pattern_body(pattern);
    return body.len > 0 && body[0] == '^';
}

fn regex_has_suffix_anchor(pattern: const u8[:]) -> bool {
    let body = regex_pattern_body(pattern);
    if body.len == 0 || body[body.len - 1] != '$' { return false; }
    var slashes = 0;
    var index = body.len - 1;
    while index > 0 {
        index -= 1;
        if body[index] != '\\' { break; }
        slashes += 1;
    }
    return slashes % 2 == 0;
}

fn regex_pattern_has_line_anchors(pattern: const u8[:]) -> bool {
    let body = regex_pattern_body(pattern);
    var index = 0;
    var in_class = false;
    while index < body.len {
        if body[index] == '\\' {
            index += 2;
            continue;
        }
        if in_class {
            if body[index] == ']' { in_class = false; }
        } else if body[index] == '[' { in_class = true; }
        else if body[index] == '^' || body[index] == '$' { return true; }
        index += 1;
    }
    return false;
}

fn regex_pattern_has_scoped_multiline_flag(pattern: const u8[:]) -> bool {
    let body = regex_pattern_body(pattern);
    var index = 0;
    var in_class = false;
    while index < body.len {
        if body[index] == '\\' { index += 2; continue; }
        if in_class {
            if body[index] == ']' { in_class = false; }
        } else if body[index] == '[' { in_class = true; }
        else if index + 2 <= body.len && body[index..index + 2] == "(?"
            && scoped_multiline_flag_end(body, index) >= 0 { return true; }
        index += 1;
    }
    return false;
}

fn regex_pattern_with_line_anchors(options: const SearchOptions&, marker: const u8[:]) -> u8[>..] {
    var pattern: u8[>..] = [];
    if options.MultilineDotall { pattern.append("(?s)"); }
    if options.IgnoreCase { pattern.append("(?i)"); }
    if options.LineRegexp {
        append_marker_pattern(pattern, marker);
        pattern.append("(?:");
        var body = regex_pattern_body(options.Pattern);
        if options.AbsoluteStartAnchor && body.len >= 2 && body[..2] == "\\A" { body = body[2..]; }
        let start_anchor, end_anchor, valid_anchors = analyze_line_anchors(body);
        if valid_anchors {
            if start_anchor { body = body[1..]; }
            if end_anchor { body = body[..body.len - 1]; }
        }
        append_regex_pattern(pattern, body);
        pattern.push(')');
        append_marker_pattern(pattern, marker);
        return pattern;
    }
    if options.StartAnchor { append_marker_pattern(pattern, marker); }
    pattern.append("(?:");
    var body = regex_pattern_body(options.Pattern);
    if options.AbsoluteStartAnchor && body.len >= 2 && body[..2] == "\\A" { body = body[2..]; }
    if options.StartAnchor && body.len > 0 && body[0] == '^' { body = body[1..]; }
    if options.EndAnchor { body = body[..body.len - 1]; }
    append_regex_pattern(pattern, body);
    pattern.push(')');
    if options.EndAnchor { append_marker_pattern(pattern, marker); }
    return pattern;
}

fn regex_pattern_with_multiline_anchors(options: const SearchOptions&, marker: const u8[:]) -> u8[>..] {
    var pattern: u8[>..] = [];
    if options.MultilineDotall { pattern.append("(?s)"); }
    if options.IgnoreCase { pattern.append("(?i)"); }
    append_regex_pattern_mode(pattern, options.Pattern, true, marker);
    return pattern;
}

fn compile_search_expression(options: const SearchOptions&, compile_error: u8[>..]&) -> regex::Regex {
    if options.FixedStrings { return regex::nothing(); }
    var pattern: u8[>..] = [];
    if options.MultilineAnchors {
        pattern = regex_pattern_with_multiline_anchors(options, options.BoundaryMarker);
    } else if options.LineRegexp {
        pattern = regex_pattern_with_line_anchors(options, options.BoundaryMarker);
    } else if options.StartAnchor || options.EndAnchor {
        pattern = regex_pattern_with_line_anchors(options, options.BoundaryMarker);
    } else {
        if options.MultilineDotall { pattern.append("(?s)"); }
        if options.IgnoreCase { pattern.append("(?i)"); }
        append_regex_pattern(pattern, options.Pattern);
    }
    return regex::compile(pattern, compile_error);
}

fn find_marker_match(
    text:   const u8[:], offset: i64, prefix: bool, suffix: bool,
    marker: const u8[:], expression: regex::Regex&,
) -> i64, i64 {
    var padded: u8[>..] = [];
    if prefix { padded.append(marker); }
    padded.append(text);
    if suffix { padded.append(marker); }
    let data_start = if prefix { marker.len } else { 0 };
    let search_start = if prefix { 0 } else { offset };
    let relative_start, relative_end = regex::find(expression, padded[search_start..]);
    if relative_start < 0 { return -1, -1; }
    let raw_start = search_start + relative_start;
    let raw_end = search_start + relative_end;
    let start = max(0, min(text.len, raw_start - data_start));
    let end = max(0, min(text.len, raw_end - data_start));
    return start, end;
}

fn find_line_regex_match(
    text: const u8[:], offset: i64, options: const SearchOptions&, expression: regex::Regex&,
) -> i64, i64 {
    if !options.StartAnchor && !options.EndAnchor {
        let relative_start, relative_end = regex::find(expression, text[offset..]);
        if relative_start < 0 { return -1, -1; }
        return offset + relative_start, offset + relative_end;
    }
    if options.StartAnchor && offset > 0 { return -1, -1; }
    var marker: u8[>..] = [];
    marker.append(options.BoundaryMarker);
    if !marker_is_boundary_unique(text, marker, options.StartAnchor, options.EndAnchor) {
        var attempt = 1;
        while true {
            marker = marker_for_attempt(attempt);
            if marker_is_boundary_unique(text, marker, options.StartAnchor, options.EndAnchor) { break; }
            attempt += 1;
        }
        let alternate_pattern = regex_pattern_with_line_anchors(options, marker);
        var compile_error: u8[>..] = [];
        let alternate = regex::compile(alternate_pattern, compile_error);
        if compile_error.len > 0 { return -1, -1; }
        return find_marker_match(text, offset, options.StartAnchor, options.EndAnchor, marker, alternate);
    }
    return find_marker_match(text, offset, options.StartAnchor, options.EndAnchor, marker, expression);
}

fn is_ascii_word_byte(byte: u8) -> bool {
    return (byte >= 'a' && byte <= 'z') || (byte >= 'A' && byte <= 'Z')
        || (byte >= '0' && byte <= '9') || byte == '_';
}

fn has_word_boundaries(text: const u8[:], start: i64, end: i64) -> bool {
    let left_ok = start == 0 || !is_ascii_word_byte(text[start - 1]);
    let right_ok = end >= text.len || !is_ascii_word_byte(text[end]);
    return left_ok && right_ok;
}

fn has_regex_word_boundaries(text: const u8[:], start: i64, end: i64) -> bool {
    if start == end {
        let before = start > 0 && is_ascii_word_byte(text[start - 1]);
        let after = start < text.len && is_ascii_word_byte(text[start]);
        return before != after;
    }
    let before = start > 0 && is_ascii_word_byte(text[start - 1]);
    let first = is_ascii_word_byte(text[start]);
    let last = is_ascii_word_byte(text[end - 1]);
    let after = end < text.len && is_ascii_word_byte(text[end]);
    return before != first && last != after;
}

fn find_fixed_word_match(text: const u8[:], offset: i64, options: const SearchOptions&) -> i64, i64 {
    var search_from = offset;
    while search_from <= text.len {
        let start = fixed_find(text, search_from, options);
        if start < 0 { return -1, -1; }
        let end = start + options.Pattern.len;
        if has_word_boundaries(text, start, end) { return start, end; }
        search_from = start + 1;
    }
    return -1, -1;
}

fn find_word_regex_match(
    text: const u8[:], offset: i64, options: const SearchOptions&, expression: regex::Regex&,
) -> i64, i64 {
    var search_from = offset;
    while search_from <= text.len {
        let start, end = find_line_regex_match(text, search_from, options, expression);
        if start < 0 { return -1, -1; }
        if has_word_boundaries(text, start, end) { return start, end; }
        search_from = start + 1;
    }
    return -1, -1;
}

fn find_regex_word_boundary_match(
    text: const u8[:], offset: i64, options: const SearchOptions&, expression: regex::Regex&,
) -> i64, i64 {
    var search_from = offset;
    while search_from <= text.len {
        let start, end = find_line_regex_match(text, search_from, options, expression);
        if start < 0 { return -1, -1; }
        if has_regex_word_boundaries(text, start, end) { return start, end; }
        search_from = start + 1;
    }
    return -1, -1;
}

fn find_multiline_padded_match(
    padded: const u8[:], marker_length: i64, text_length: i64,
    offset: i64, expression: regex::Regex&,
) -> i64, i64 {
    let logical_offset = min(max(0, offset), text_length);
    let scan_offset = if logical_offset > 0 { logical_offset - 1 } else { 0 };
    let search_start = if logical_offset == 0 { 0 } else { marker_length + scan_offset };
    let relative_start, relative_end = regex::find(expression, padded[search_start..]);
    if relative_start < 0 { return -1, -1; }
    let raw_start = search_start + relative_start;
    let raw_end = search_start + relative_end;
    let start = max(0, min(text_length, raw_start - marker_length));
    let end = max(0, min(text_length, raw_end - marker_length));
    return start, end;
}

fn find_search_match(
    text: const u8[:], offset: i64, options: const SearchOptions&, expression: regex::Regex&,
) -> i64, i64 {
    if options.NoPatterns { return -1, -1; }
    if options.LineRegexp {
        if offset > 0 { return -1, -1; }
        if options.FixedStrings {
            if text.len == options.Pattern.len && fixed_matches(text, options) { return 0, text.len; }
            return -1, -1;
        }
        let start, end = find_line_regex_match(text, 0, options, expression);
        if start == 0 && end == text.len { return start, end; }
        return -1, -1;
    }
    if options.FixedStrings {
        if options.WordRegexp { return find_fixed_word_match(text, offset, options); }
        let start = fixed_find(text, offset, options);
        if start < 0 { return -1, -1; }
        return start, start + options.Pattern.len;
    }
    if options.RegexWordBoundaries { return find_regex_word_boundary_match(text, offset, options, expression); }
    if options.WordRegexp { return find_word_regex_match(text, offset, options, expression); }
    return find_line_regex_match(text, offset, options, expression);
}

fn count_line_matches_after(
    text: const u8[:], start_offset: i64, options: const SearchOptions&, expression: regex::Regex&,
) -> i64 {
    let threshold = min(max(0, start_offset), text.len);
    var offset = 0;
    var last_end = -1;
    var count = 0;
    while offset <= text.len {
        var match_start, match_end = find_search_match(text, offset, options, expression);
        if match_start < 0 { break; }
        if match_start == match_end && match_end == last_end {
            if offset == text.len { break; }
            match_start, match_end = find_search_match(text, offset + 1, options, expression);
            if match_start < 0 { break; }
        }
        if match_start >= threshold { count += 1; }
        offset = match_end;
        last_end = match_end;
    }
    return count;
}

fn count_line_matches(
    text: const u8[:], options: const SearchOptions&, expression: regex::Regex&,
) -> i64 {
    return count_line_matches_after(text, 0, options, expression);
}

fn collect_capture_names(pattern: const u8[:], names: CaptureName[>..]&) {
    var index = 0;
    var group_index = 0;
    var in_class = false;
    while index < pattern.len {
        let byte = pattern[index];
        if byte == '\\' { index += 2; continue; }
        if in_class {
            if byte == ']' { in_class = false; }
            index += 1;
            continue;
        }
        if byte == '[' { in_class = true; index += 1; continue; }
        if byte != '(' { index += 1; continue; }
        if index + 4 <= pattern.len && pattern[index..index + 4] == "(?P<" {
            group_index += 1;
            var name_end = index + 4;
            while name_end < pattern.len && pattern[name_end] != '>' { name_end += 1; }
            if name_end < pattern.len {
                names.push(CaptureName { Name: pattern[index + 4..name_end], Index: group_index });
                index = name_end + 1;
                continue;
            }
        } else if index + 3 <= pattern.len && pattern[index..index + 3] == "(?<" {
            if index + 3 < pattern.len && (pattern[index + 3] == '=' || pattern[index + 3] == '!') {
                index += 3;
                continue;
            }
            group_index += 1;
            var name_end = index + 3;
            while name_end < pattern.len && pattern[name_end] != '>' { name_end += 1; }
            if name_end < pattern.len {
                names.push(CaptureName { Name: pattern[index + 3..name_end], Index: group_index });
                index = name_end + 1;
                continue;
            }
        } else if index + 1 < pattern.len && pattern[index + 1] == '?' {
            // Non-capturing groups and inline flags do not consume an index.
        } else {
            group_index += 1;
        }
        index += 1;
    }
}

fn capture_name_index(name: const u8[:], options: const SearchOptions&) -> i64 {
    for capture in options.CaptureNames {
        if capture.Name == name { return capture.Index; }
    }
    return -1;
}

fn append_replacement_template(
    output: u8[>..]&, template: const u8[:], captures: regex::Captures, options: const SearchOptions&,
) {
    var index = 0;
    while index < template.len {
        if template[index] != '$' { output.push(template[index]); index += 1; continue; }
        if index + 1 < template.len && template[index + 1] == '$' {
            output.push('$');
            index += 2;
            continue;
        }
        var token_start = index + 1;
        var braced = false;
        if token_start < template.len && template[token_start] == '{' {
            braced = true;
            token_start += 1;
        }
        var token_end = token_start;
        while token_end < template.len {
            let byte = template[token_end];
            if !((byte >= '0' && byte <= '9') || (byte >= 'a' && byte <= 'z')
                || (byte >= 'A' && byte <= 'Z') || byte == '_') { break; }
            token_end += 1;
        }
        if token_end == token_start || (braced && (token_end >= template.len || template[token_end] != '}')) {
            output.push('$');
            index += 1;
            continue;
        }
        let token = template[token_start..token_end];
        var numeric = true;
        var group_index = 0;
        var numeric_valid = true;
        for token_index in token.len {
            let byte = token[token_index];
            if byte < '0' || byte > '9' {
                numeric = false;
                break;
            }
            if group_index > 1000000 { numeric_valid = false; }
            else { group_index = group_index * 10 + byte - '0'; }
        }
        if !numeric { group_index = capture_name_index(token, options); }
        else if !numeric_valid { group_index = -1; }
        if group_index >= 0 && group_index * 2 + 1 < captures.slots.len {
            let value = regex::group(captures, group_index);
            if options.MultilineAnchors {
                var unmarked: u8[>..] = [];
                var copied = 0;
                while copied < value.len {
                    let relative = find(value[copied..], options.BoundaryMarker);
                    if relative < 0 {
                        unmarked.append(value[copied..]);
                        break;
                    }
                    let marker_start = copied + relative;
                    unmarked.append(value[copied..marker_start]);
                    copied = marker_start + options.BoundaryMarker.len;
                }
                output.append(unmarked);
            } else {
                output.append(value);
            }
        }
        index = if braced { token_end + 1 } else { token_end };
    }
}

fn append_replacement_from_capture_text(
    output: u8[>..]&, capture_text: const u8[:], options: const SearchOptions&, expression: regex::Regex&,
) -> bool {
    var captures_found = false;
    regex::each_captures(expression, capture_text) { captures =>
        if !captures_found && captures.slots[0] == 0 && captures.slots[1] == capture_text.len {
            append_replacement_template(output, options.Replacement, captures, options);
            captures_found = true;
        }
    };
    return captures_found;
}

fn append_replacement_for_match(
    output: u8[>..]&, matched_text: const u8[:], options: const SearchOptions&, expression: regex::Regex&,
) {
    var captures_found = false;
    if !options.FixedStrings {
        if options.MultilineAnchors {
            var padded_capture_text: u8[>..] = [];
            if matched_text.len == 0 || matched_text[0] != '\n' {
                padded_capture_text.append(options.BoundaryMarker);
            }
            padded_capture_text.append(matched_text);
            if matched_text.len == 0 || matched_text[matched_text.len - 1] != '\n' {
                padded_capture_text.append(options.BoundaryMarker);
            }
            captures_found = append_replacement_from_capture_text(
                output, padded_capture_text, options, expression);
        } else if options.StartAnchor || options.EndAnchor {
            var padded_capture_text: u8[>..] = [];
            if options.StartAnchor { padded_capture_text.append(options.BoundaryMarker); }
            padded_capture_text.append(matched_text);
            if options.EndAnchor { padded_capture_text.append(options.BoundaryMarker); }
            captures_found = append_replacement_from_capture_text(
                output, padded_capture_text, options, expression);
        } else {
            captures_found = append_replacement_from_capture_text(
                output, matched_text, options, expression);
        }
    }
    if !captures_found {
        let slots: i64[2] = [0, matched_text.len];
        let fallback = regex::Captures { text: matched_text, slots: slots };
        append_replacement_template(output, options.Replacement, fallback, options);
    }
}

fn append_replaced_text(
    output: u8[>..]&, text: const u8[:], options: const SearchOptions&, expression: regex::Regex&,
) {
    var offset = 0;
    var output_start = 0;
    var last_end = -1;
    while offset <= text.len {
        var match_start, match_end = find_search_match(text, offset, options, expression);
        if match_start < 0 { break; }
        if match_start == match_end && match_end == last_end {
            if offset == text.len { break; }
            match_start, match_end = find_search_match(text, offset + 1, options, expression);
            if match_start < 0 { break; }
        }
        output.append(text[output_start..match_start]);
        append_replacement_for_match(output, text[match_start..match_end], options, expression);
        output_start = match_end;
        offset = match_end;
        last_end = match_end;
    }
    output.append(text[output_start..]);
}

fn append_replaced_preview(
    output: u8[>..]&, text: const u8[:], options: const SearchOptions&, expression: regex::Regex&,
) {
    let limit = min(text.len, options.MaxColumns);
    var replaced: u8[>..] = [];
    var offset = 0;
    var output_start = 0;
    var last_end = -1;
    var remaining = 0;
    while offset <= text.len {
        var match_start, match_end = find_search_match(text, offset, options, expression);
        if match_start < 0 { break; }
        if match_start == match_end && match_end == last_end {
            if offset == text.len { break; }
            match_start, match_end = find_search_match(text, offset + 1, options, expression);
            if match_start < 0 { break; }
        }
        replaced.append(text[output_start..match_start]);
        if replaced.len >= limit { remaining += 1; }
        append_replacement_for_match(replaced, text[match_start..match_end], options, expression);
        output_start = match_end;
        offset = match_end;
        last_end = match_end;
    }
    replaced.append(text[output_start..]);
    let preview_length = min(replaced.len, limit);
    output.append(replaced[..preview_length]);
    if replaced.len > limit {
        var marker: u8[>..] = [];
        marker.append(" [... ");
        format_int(marker, remaining);
        marker.append(if remaining == 1 { " more match]" } else { " more matches]" });
        output.append(marker);
    }
}

fn append_counted_preview(
    output: u8[>..]&, text: const u8[:], options: const SearchOptions&, expression: regex::Regex&,
) {
    let limit = min(text.len, options.MaxColumns);
    output.append(text[..limit]);
    if text.len > limit {
        var marker: u8[>..] = " [... ";
        let remaining = count_line_matches_after(text, limit, options, expression);
        format_int(marker, remaining);
        marker.append(if remaining == 1 { " more match]" } else { " more matches]" });
        output.append(marker);
    }
}

fn matches_line(text: const u8[:], options: const SearchOptions&, expression: regex::Regex&) -> bool {
    let start, _ = find_search_match(text, 0, options, expression);
    var found = start >= 0;
    if options.InvertMatch { return !found; }
    return found;
}

fn flush_output(output: u8[>..]&) {
    if output.len > 0 {
        write_stdout(output);
        output = [];
    }
}

fn append_stats_seconds(output: u8[>..]&, nanoseconds: i64) {
    let elapsed = max(0, nanoseconds);
    format_int(output, elapsed / 1000000000);
    output.push('.');
    let micros = (elapsed % 1000000000) / 1000;
    var divisor = 100000;
    for _ in 6 {
        output.push('0' + ((micros / divisor) % 10) as! u8);
        divisor /= 10;
    }
}

fn print_search_stats(
    state: const SearchState&, search_elapsed_ns: i64, process_elapsed_ns: i64,
) {
    var row: u8[>..] = [];
    row.push('\n');
    format_int(row, state.StatsMatches);
    row.append(" matches\n");
    format_int(row, state.StatsMatchedLines);
    row.append(" matched lines\n");
    format_int(row, state.StatsSearchesWithMatch);
    row.append(" files contained matches\n");
    format_int(row, state.StatsSearches);
    row.append(" files searched\n");
    format_int(row, plain_stats_bytes_printed);
    row.append(" bytes printed\n");
    format_int(row, state.StatsBytesSearched);
    row.append(" bytes searched\n");
    append_stats_seconds(row, search_elapsed_ns);
    row.append(" seconds spent searching\n");
    append_stats_seconds(row, process_elapsed_ns);
    row.append(" seconds total\n");
    write_stdout(row);
}

fn append_display_path(output: u8[>..]&, path: const u8[:], options: const SearchOptions&) {
    var index = 0;
    if options.ImplicitPath && path.len >= 2 && path[..2] == "./" { index = 2; }
    let colorize_path = options.ColorAlways && !options.ColorPathNone && index < path.len;
    if colorize_path { output.append("\x1b[0m\x1b[35m"); }
    while index < path.len {
        let byte = path[index];
        output.push(if byte == '/' && options.PathSeparatorSet { options.PathSeparator } else { byte });
        index += 1;
    }
    if colorize_path { output.append("\x1b[0m"); }
}

fn append_line_field_separator(row: u8[>..]&, options: const SearchOptions&, context_line: bool) {
    if context_line && options.FieldContextSeparatorSet {
        row.append(options.FieldContextSeparator);
    } else if !context_line && options.FieldMatchSeparatorSet {
        row.append(options.FieldMatchSeparator);
    } else {
        row.push(if context_line { '-' } else { ':' });
    }
}

fn append_line_number(row: u8[>..]&, line_number: i64, options: const SearchOptions&) {
    if options.ColorAlways && options.ColorLineNone { row.append("\x1b[0m"); }
    format_int(row, line_number);
    if options.ColorAlways && options.ColorLineNone { row.append("\x1b[0m"); }
}

fn append_output(output: u8[>..]&, value: const u8[:]) {
    if plain_stats_enabled { plain_stats_bytes_printed += value.len; }
    output.append(value);
    if output.len >= OUTPUT_FLUSH_BYTES { flush_output(output); }
}

fn valid_utf8(text: const u8[:]) -> bool {
    var index = 0;
    while index < text.len {
        let first = text[index];
        if first < 0x80 { index += 1; continue; }
        if first >= 0xC2 && first <= 0xDF {
            if index + 1 >= text.len || text[index + 1] < 0x80 || text[index + 1] > 0xBF { return false; }
            index += 2;
            continue;
        }
        if first >= 0xE0 && first <= 0xEF {
            if index + 2 >= text.len { return false; }
            let second = text[index + 1];
            let third = text[index + 2];
            if third < 0x80 || third > 0xBF { return false; }
            if first == 0xE0 {
                if second < 0xA0 || second > 0xBF { return false; }
            } else if first == 0xED {
                if second < 0x80 || second > 0x9F { return false; }
            } else if second < 0x80 || second > 0xBF { return false; }
            index += 3;
            continue;
        }
        if first >= 0xF0 && first <= 0xF4 {
            if index + 3 >= text.len { return false; }
            let second = text[index + 1];
            if text[index + 2] < 0x80 || text[index + 2] > 0xBF
                || text[index + 3] < 0x80 || text[index + 3] > 0xBF { return false; }
            if first == 0xF0 {
                if second < 0x90 || second > 0xBF { return false; }
            } else if first == 0xF4 {
                if second < 0x80 || second > 0x8F { return false; }
            } else if second < 0x80 || second > 0xBF { return false; }
            index += 4;
            continue;
        }
        return false;
    }
    return true;
}

fn append_json_data(output: u8[>..]&, data: const u8[:]) {
    if valid_utf8(data) {
        output.append("{\"text\":");
        json::format_string(output, data);
        output.push('}');
    } else {
        var encoded: u8[>..] = [];
        base64::encode(encoded, data);
        output.append("{\"bytes\":");
        json::format_string(output, encoded);
        output.push('}');
    }
}

fn append_json_path(output: u8[>..]&, path: const u8[:], options: const SearchOptions&) {
    if path == "-" { output.append("null"); }
    else {
        var displayed = path;
        if options.ImplicitPath && path.len >= 2 && path[..2] == "./" { displayed = path[2..]; }
        append_json_data(output, displayed);
    }
}

fn append_json_duration(output: u8[>..]&, nanoseconds: i64) {
    let elapsed = max(0, nanoseconds);
    let seconds = elapsed / 1000000000;
    let fraction = (elapsed % 1000000000) / 100000;
    output.append("{\"secs\":");
    format_int(output, seconds);
    output.append(",\"nanos\":");
    format_int(output, elapsed % 1000000000);
    output.append(",\"human\":\"");
    format_int(output, seconds);
    output.push('.');
    output.push('0' + (fraction / 1000) as! u8);
    output.push('0' + (fraction / 100 % 10) as! u8);
    output.push('0' + (fraction / 10 % 10) as! u8);
    output.push('0' + (fraction % 10) as! u8);
    output.append("s\"}");
}

fn append_json_stats(
    output:         u8[>..]&, elapsed_ns: i64, searches: i64, searches_with_match: i64,
    bytes_searched: i64, bytes_printed: i64, matched_lines: i64, matches: i64,
) {
    output.append("{\"elapsed\":");
    append_json_duration(output, elapsed_ns);
    output.append(",\"searches\":");
    format_int(output, searches);
    output.append(",\"searches_with_match\":");
    format_int(output, searches_with_match);
    output.append(",\"bytes_searched\":");
    format_int(output, bytes_searched);
    output.append(",\"bytes_printed\":");
    format_int(output, bytes_printed);
    output.append(",\"matched_lines\":");
    format_int(output, matched_lines);
    output.append(",\"matches\":");
    format_int(output, matches);
    output.push('}');
}

fn append_json_event(output: u8[>..]&, row: const u8[:], state: SearchState&) {
    state.JsonFileBytesPrinted += row.len;
    append_output(output, row);
}

fn ensure_json_begin(path: const u8[:], options: const SearchOptions&, state: SearchState&, output: u8[>..]&) {
    if state.JsonBeginPrinted || options.Quiet { return; }
    var row: u8[>..] = [];
    row.append("{\"type\":\"begin\",\"data\":{\"path\":");
    append_json_path(row, path, options);
    row.append("}}\n");
    append_json_event(output, row, state);
    state.JsonBeginPrinted = true;
}

fn emit_json_line(
    path:         const u8[:], raw_line: const u8[:], line_number: i64, absolute_offset: i64,
    context_line: bool, options: const SearchOptions&, expression: regex::Regex&,
    state:        SearchState&, output: u8[>..]&,
) {
    if options.Quiet { return; }
    ensure_json_begin(path, options, state, output);
    var row: u8[>..] = [];
    row.append(if context_line { "{\"type\":\"context\",\"data\":{\"path\":" } else { "{\"type\":\"match\",\"data\":{\"path\":" });
    append_json_path(row, path, options);
    row.append(",\"lines\":");
    append_json_data(row, raw_line);
    row.append(",\"line_number\":");
    format_int(row, line_number);
    row.append(",\"absolute_offset\":");
    format_int(row, absolute_offset);
    row.append(",\"submatches\":[");
    var separator = false;
    if !context_line && !options.InvertMatch {
        var text = raw_line;
        if text.len > 0 && text[text.len - 1] == record_terminator(options) { text = text[..text.len - 1]; }
        if options.Crlf && text.len > 0 && text[text.len - 1] == '\r' { text = text[..text.len - 1]; }
        var offset = 0;
        var last_end = -1;
        while offset <= text.len {
            var match_start, match_end = find_search_match(text, offset, options, expression);
            if match_start < 0 { break; }
            if match_start == match_end && match_end == last_end {
                if offset == text.len { break; }
                match_start, match_end = find_search_match(text, offset + 1, options, expression);
                if match_start < 0 { break; }
            }
            if separator { row.push(','); }
            row.append("{\"match\":");
            append_json_data(row, text[match_start..match_end]);
            if options.ReplacementSet {
                var replaced: u8[>..] = [];
                append_replacement_for_match(replaced, text[match_start..match_end], options, expression);
                row.append(",\"replacement\":");
                append_json_data(row, replaced);
            }
            row.append(",\"start\":");
            format_int(row, match_start);
            row.append(",\"end\":");
            format_int(row, match_end);
            row.push('}');
            separator = true;
            offset = match_end;
            last_end = match_end;
        }
    }
    row.append("]}}\n");
    append_json_event(output, row, state);
}

fn finish_json_path(path: const u8[:], file_matches: i64, options: const SearchOptions&, state: SearchState&, output: u8[>..]&) {
    let elapsed_ns = max(0, monotonic_ns() - state.JsonFileStartNs);
    state.JsonSearches += 1;
    if file_matches > 0 { state.JsonSearchesWithMatch += 1; }
    state.JsonBytesSearched += state.JsonFileBytesSearched;
    state.JsonBytesPrinted += state.JsonFileBytesPrinted;
    state.JsonMatchedLines += state.JsonFileMatchedLines;
    state.JsonMatches += state.JsonFileMatches;
    state.JsonElapsedNs += elapsed_ns;
    if state.JsonBeginPrinted && !options.Quiet {
        var row: u8[>..] = [];
        row.append("{\"type\":\"end\",\"data\":{\"path\":");
        append_json_path(row, path, options);
        row.append(",\"binary_offset\":null,\"stats\":");
        append_json_stats(row, elapsed_ns, 1, if file_matches > 0 { 1 } else { 0 }, state.JsonFileBytesSearched,
            state.JsonFileBytesPrinted, state.JsonFileMatchedLines, state.JsonFileMatches);
        row.append("}}\n");
        append_output(output, row);
    }
}

fn emit_json_summary(options: const SearchOptions&, state: SearchState&, output: u8[>..]&) {
    if !options.Json { return; }
    var row: u8[>..] = [];
    row.append("{\"type\":\"summary\",\"data\":{\"elapsed_total\":");
    append_json_duration(row, state.JsonElapsedNs);
    row.append(",\"stats\":");
    append_json_stats(row, state.JsonElapsedNs, state.JsonSearches, state.JsonSearchesWithMatch, state.JsonBytesSearched,
        state.JsonBytesPrinted, state.JsonMatchedLines, state.JsonMatches);
    row.append("}}\n");
    append_output(output, row);
}

fn collect_multiline_records(data: const u8[:], options: const SearchOptions&, records: MultiLineRecord[>..]&) {
    var start = 0;
    while start < data.len {
        let relative_end = find_record_terminator(data, start, options);
        let end = if relative_end < 0 { data.len } else { start + relative_end + 1 };
        var body_end = if relative_end < 0 { data.len } else { start + relative_end };
        if options.Crlf && body_end > start && data[body_end - 1] == '\r' { body_end -= 1; }
        records.push(MultiLineRecord { Start: start, End: end, BodyEnd: body_end });
        start = end;
    }
}

fn multiline_line_at(records: const MultiLineRecord[:], offset: i64) -> i64 {
    if records.len == 0 { return -1; }
    var low = 0;
    var high = records.len;
    while low < high {
        let mid = (low + high) / 2;
        if offset < records[mid].End { high = mid; }
        else { low = mid + 1; }
    }
    if low >= records.len { return records.len - 1; }
    return low;
}

fn collect_multiline_matches(
    data:       const u8[:], records: const MultiLineRecord[:], options: const SearchOptions&,
    expression: regex::Regex&, matches: MultiLineMatch[>..]&,
) {
    if options.NoPatterns { return; }
    if options.Pattern == "^" && !options.FixedStrings {
        for line_index in records.len {
            let record = records[line_index];
            matches.push(MultiLineMatch { Start: record.Start, End: record.Start, StartLine: line_index, EndLine: line_index });
        }
        return;
    }
    if options.Pattern == "$" && !options.FixedStrings {
        for line_index in records.len {
            let record = records[line_index];
            matches.push(MultiLineMatch { Start: record.BodyEnd, End: record.BodyEnd, StartLine: line_index, EndLine: line_index });
        }
        return;
    }
    let body = regex_pattern_body(options.Pattern);
    let line_anchored = !options.MultilineAnchors
        && (regex_has_prefix_anchor(options.Pattern) || regex_has_suffix_anchor(options.Pattern));
    if line_anchored && find(body, "\\n") < 0 {
        for line_index in records.len {
            let record = records[line_index];
            let text = data[record.Start..record.BodyEnd];
            var offset = 0;
            var last_end = -1;
            while offset <= text.len {
                var start, end = find_search_match(text, offset, options, expression);
                if start < 0 { break; }
                if start == end && end == last_end {
                    if offset >= text.len { break; }
                    start, end = find_search_match(text, offset + 1, options, expression);
                    if start < 0 { break; }
                }
                matches.push(MultiLineMatch {
                    Start:     record.Start + start, End: record.Start + end,
                    StartLine: line_index, EndLine: line_index,
                });
                offset = if end > start { end } else { start + 1 };
                last_end = end;
            }
        }
        return;
    }
    var padded: u8[>..] = [];
    if options.MultilineAnchors {
        padded.append(options.BoundaryMarker);
        padded.append(data);
        padded.append(options.BoundaryMarker);
    }
    var offset = 0;
    var last_end = -1;
    while offset <= data.len {
        var start: i64 = -1;
        var end:   i64 = -1;
        if options.MultilineAnchors {
            start, end = find_multiline_padded_match(padded, options.BoundaryMarker.len, data.len, offset, expression);
        } else {
            start, end = find_search_match(data, offset, options, expression);
        }
        if start < 0 { break; }
        if start == end && end == last_end {
            if offset >= data.len { break; }
            if options.MultilineAnchors {
                start, end = find_multiline_padded_match(padded, options.BoundaryMarker.len, data.len, offset + 1, expression);
            } else {
                start, end = find_search_match(data, offset + 1, options, expression);
            }
            if start < 0 { break; }
        }
        var first_line = multiline_line_at(records, start);
        if options.MultilineAnchors && start < data.len && data[start] == '\n' {
            first_line = min(records.len - 1, first_line + 1);
        }
        let last_line = multiline_line_at(records, if end > start { end - 1 } else { start });
        if first_line >= 0 && last_line >= first_line {
            matches.push(MultiLineMatch { Start: start, End: end, StartLine: first_line, EndLine: last_line });
        }
        offset = if end > start { end } else { start + 1 };
        last_end = end;
    }
}

fn group_multiline_matches(matches: const MultiLineMatch[:], groups: MultiLineGroup[>..]&) {
    for match_index in matches.len {
        let matched = matches[match_index];
        if groups.len > 0 && groups[groups.len - 1].EndLine + 1 >= matched.StartLine {
            groups[groups.len - 1].EndLine = max(groups[groups.len - 1].EndLine, matched.EndLine);
            groups[groups.len - 1].MatchEnd = match_index + 1;
        } else {
            groups.push(MultiLineGroup {
                StartLine:  matched.StartLine, EndLine: matched.EndLine,
                FirstMatch: match_index, MatchEnd: match_index + 1,
            });
        }
    }
}

fn limit_multiline_matches(matches: const MultiLineMatch[:], max_count: i64) -> MultiLineMatch[>..] {
    var limited: MultiLineMatch[>..] = [];
    if max_count < 0 { limited.append(matches); return limited; }
    var selected_lines = 0;
    var previous_start_line = -1;
    for matched in matches {
        if matched.StartLine != previous_start_line {
            if selected_lines >= max_count { break; }
            selected_lines += 1;
            previous_start_line = matched.StartLine;
        }
        limited.push(matched);
    }
    return limited;
}

fn emit_json_multiline_group(
    path:  const u8[:], data: const u8[:], records: const MultiLineRecord[:], matches: const MultiLineMatch[:],
    group: MultiLineGroup, options: const SearchOptions&, expression: regex::Regex&,
    state: SearchState&, output: u8[>..]&,
) {
    if options.Quiet { return; }
    ensure_json_begin(path, options, state, output);
    var message_start = group.StartLine;
    var first_match = group.FirstMatch;
    for line_index in group.StartLine..group.EndLine + 1 {
        let line_end = records[line_index].End;
        var match_end = first_match;
        while match_end < group.MatchEnd && matches[match_end].Start < line_end { match_end += 1; }
        if match_end > first_match && matches[match_end - 1].End > line_end { continue; }
        if match_end > first_match {
            let message_start_byte = records[message_start].Start;
            let message_end_byte = records[line_index].End;
            var row: u8[>..] = [];
            row.append("{\"type\":\"match\",\"data\":{\"path\":");
            append_json_path(row, path, options);
            row.append(",\"lines\":");
            append_json_data(row, data[message_start_byte..message_end_byte]);
            row.append(",\"line_number\":");
            format_int(row, message_start + 1);
            row.append(",\"absolute_offset\":");
            format_int(row, message_start_byte);
            row.append(",\"submatches\":[");
            for match_index in first_match..match_end {
                if match_index > first_match { row.push(','); }
                let matched = matches[match_index];
                row.append("{\"match\":");
                append_json_data(row, data[matched.Start..matched.End]);
                if options.ReplacementSet {
                    var replaced: u8[>..] = [];
                    append_replacement_for_match(replaced, data[matched.Start..matched.End], options, expression);
                    row.append(",\"replacement\":");
                    append_json_data(row, replaced);
                }
                row.append(",\"start\":");
                format_int(row, matched.Start - message_start_byte);
                row.append(",\"end\":");
                format_int(row, matched.End - message_start_byte);
                row.push('}');
            }
            row.append("]}}\n");
            append_json_event(output, row, state);
            first_match = match_end;
            message_start = line_index + 1;
        }
    }
}

fn search_multiline_json(
    path:    const u8[:], data: const u8[:], file_matches: i64&,
    options: const SearchOptions&, expression: regex::Regex&,
    state:   SearchState&, output: u8[>..]&,
) {
    var records: MultiLineRecord[>..] = [];
    var matches: MultiLineMatch[>..]  = [];
    var groups:  MultiLineGroup[>..]  = [];
    collect_multiline_records(data, options, records);
    collect_multiline_matches(data, records, options, expression, matches);
    let limited_matches = limit_multiline_matches(matches, options.MaxCount);
    matches = copy(limited_matches);
    group_multiline_matches(matches, groups);
    file_matches = matches.len;
    if matches.len > 0 { state.AnyMatch = true; }
    var is_match:   bool[>..] = [];
    var is_context: bool[>..] = [];
    is_match.resize(records.len, false);
    is_context.resize(records.len, false);
    for group in groups {
        state.JsonFileMatchedLines += group.EndLine - group.StartLine + 1;
        for line_index in group.StartLine..group.EndLine + 1 { is_match[line_index] = true; }
        let before_start = max(0, group.StartLine - options.BeforeContext);
        let after_end = min(records.len - 1, group.EndLine + options.AfterContext);
        if options.BeforeContext > 0 {
            for line_index in before_start..group.StartLine { is_context[line_index] = true; }
        }
        if options.AfterContext > 0 {
            for line_index in group.EndLine + 1..after_end + 1 { is_context[line_index] = true; }
        }
    }
    state.JsonFileMatches += matches.len;
    var line_index = 0;
    var group_index = 0;
    while line_index < records.len {
        if group_index < groups.len && line_index == groups[group_index].StartLine {
            emit_json_multiline_group(path, data, records, matches, groups[group_index], options, expression, state, output);
            line_index = groups[group_index].EndLine + 1;
            group_index += 1;
            continue;
        }
        if !is_match[line_index] && is_context[line_index] {
            let record = records[line_index];
            emit_json_line(path, data[record.Start..record.End], line_index + 1, record.Start,
                true, options, expression, state, output);
        }
        line_index += 1;
    }
}

fn append_multiline_line_prefix(
    row:           u8[>..]&, path: const u8[:], show_filename: bool, line_number: i64,
    column_number: i64, options: const SearchOptions&,
) {
    if (show_filename || options.Vimgrep) && !options.SuppressFilename && !options.Heading {
        append_display_path(row, path, options);
        row.push(':');
    }
    if options.LineNumber {
        append_line_number(row, line_number, options);
        row.push(':');
    }
    if options.Column {
        format_int(row, max(1, column_number));
        row.push(':');
    }
}

fn print_multiline_vimgrep(
    path:    const u8[:], show_filename: bool, data: const u8[:], records: const MultiLineRecord[:],
    matched: MultiLineMatch, options: const SearchOptions&, expression: regex::Regex&, output: u8[>..]&,
) {
    let record = records[matched.StartLine];
    var end = record.End;
    if end > record.Start && data[end - 1] == record_terminator(options) { end -= 1; }
    if options.Crlf && end > record.Start && data[end - 1] == '\r' { end -= 1; }
    let raw_text = data[record.Start..end];
    let leading = if options.Trim { leading_ascii_whitespace_len(raw_text) } else { 0 };
    let display_text = raw_text[leading..];
    let column = max(1, matched.Start - record.Start + 1 - leading);
    var row: u8[>..] = [];
    if !options.SuppressFilename {
        append_display_path(row, path, options);
        row.push(':');
    }
    format_int(row, matched.StartLine + 1);
    row.push(':');
    format_int(row, column);
    row.push(':');
    if options.MaxColumns > 0 && display_text.len > options.MaxColumns {
        if options.MaxColumnsPreview {
            append_counted_preview(row, display_text, options, expression);
        } else {
            row.append("[Omitted long matching line]");
        }
    } else {
        row.append(display_text);
    }
    if options.Crlf && record.End >= 2 && data[record.End - 2] == '\r' && data[record.End - 1] == '\n' {
        row.append("\r\n");
    } else {
        row.push(record_terminator(options));
    }
    append_output(output, row);
}

fn print_multiline_only_match(
    path:    const u8[:], show_filename: bool, data: const u8[:], records: const MultiLineRecord[:],
    matched: MultiLineMatch, options: const SearchOptions&, expression: regex::Regex&,
    output:  u8[>..]&,
) {
    if options.ReplacementSet {
        var replaced: u8[>..] = [];
        append_replacement_for_match(replaced, data[matched.Start..matched.End], options, expression);
        var replaced_records: MultiLineRecord[>..] = [];
        collect_multiline_records(replaced, options, replaced_records);
        for replacement_line in replaced_records.len {
            let record = replaced_records[replacement_line];
            var row: u8[>..] = [];
            append_multiline_line_prefix(row, path, show_filename, matched.StartLine + replacement_line + 1,
                if replacement_line == 0 { max(1, matched.Start - records[matched.StartLine].Start + 1) } else { 1 }, options);
            row.append(replaced[record.Start..record.BodyEnd]);
            row.push(record_terminator(options));
            append_output(output, row);
        }
        return;
    }
    for line_index in matched.StartLine..matched.EndLine + 1 {
        let record = records[line_index];
        let start = max(matched.Start, record.Start);
        let end = min(matched.End, record.BodyEnd);
        if end <= start { continue; }
        var row: u8[>..] = [];
        let line_text = data[start..end];
        let leading = if options.Trim { leading_ascii_whitespace_len(line_text) } else { 0 };
        append_multiline_line_prefix(row, path, show_filename, line_index + 1,
            max(1, start - record.Start + 1 - leading), options);
        let display_text = line_text[leading..];
        if options.MaxColumns > 0 && display_text.len > options.MaxColumns {
            if options.MaxColumnsPreview {
                append_counted_preview(row, display_text, options, expression);
            } else {
                row.append("[Omitted long matching line]");
            }
        } else {
            row.append(display_text);
        }
        if options.Crlf && record.End >= 2 && data[record.End - 2] == '\r' && data[record.End - 1] == '\n' {
            row.append("\r\n");
        } else { row.push(record_terminator(options)); }
        append_output(output, row);
    }
}

fn print_multiline_replaced_group(
    path:       const u8[:], show_filename: bool, data: const u8[:], records: const MultiLineRecord[:],
    matches:    const MultiLineMatch[:], group: MultiLineGroup, options: const SearchOptions&,
    expression: regex::Regex&, output: u8[>..]&,
) {
    let first_record = records[group.StartLine];
    let last_record = records[group.EndLine];
    let first_match = matches[group.FirstMatch];
    var row: u8[>..] = [];
    append_multiline_line_prefix(row, path, show_filename, group.StartLine + 1,
        max(1, first_match.Start - first_record.Start + 1), options);
    if options.ByteOffset {
        format_int(row, first_record.Start);
        append_line_field_separator(row, options, false);
    }
    append_replaced_text(row, data[first_record.Start..last_record.End], options, expression);
    if options.ColorAlways && options.ColorMatchBackground {
        let match_start, _ = find_search_match(data[first_record.Start..last_record.End], 0, options, expression);
        if match_start >= 0 { row.append("\x1b[K"); }
    }
    if row.len == 0 || row[row.len - 1] != record_terminator(options) { row.push(record_terminator(options)); }
    append_output(output, row);
}

fn search_multiline_standard(
    path:    const u8[:], show_filename: bool, data: const u8[:], file_matches: i64&,
    options: const SearchOptions&, expression: regex::Regex&,
    state:   SearchState&, output: u8[>..]&,
) {
    var records: MultiLineRecord[>..] = [];
    var matches: MultiLineMatch[>..]  = [];
    var groups:  MultiLineGroup[>..]  = [];
    collect_multiline_records(data, options, records);
    collect_multiline_matches(data, records, options, expression, matches);
    let limited_matches = limit_multiline_matches(matches, options.MaxCount);
    matches = copy(limited_matches);
    group_multiline_matches(matches, groups);
    file_matches = matches.len;
    if matches.len > 0 && !options.FilesWithoutMatch { state.AnyMatch = true; }
    if options.Stats && !options.Json { state.StatsMatches += matches.len; }
    if options.Count && (options.CountMatches || options.OnlyMatching) { state.MatchCount = matches.len; }
    if options.Quiet && !options.Stats && matches.len > 0 && !options.FilesWithoutMatch { exit(0); }
    var is_match:   bool[>..] = [];
    var is_context: bool[>..] = [];
    is_match.resize(records.len, false);
    is_context.resize(records.len, false);
    for group in groups {
        for line_index in group.StartLine..group.EndLine + 1 { is_match[line_index] = true; }
        let before_start = max(0, group.StartLine - options.BeforeContext);
        let after_end = min(records.len - 1, group.EndLine + options.AfterContext);
        if options.BeforeContext > 0 {
            for line_index in before_start..group.StartLine { is_context[line_index] = true; }
        }
        if options.AfterContext > 0 {
            for line_index in group.EndLine + 1..after_end + 1 { is_context[line_index] = true; }
        }
    }
    if options.Passthru {
        for line_index in records.len {
            if !is_match[line_index] { is_context[line_index] = true; }
        }
    }
    if options.Stats && !options.Json {
        for line_index in records.len {
            if is_match[line_index] { state.StatsMatchedLines += 1; }
        }
    }
    if options.Quiet && options.Stats {
        finish_search_path(path, show_filename, options, file_matches, state, output);
        return;
    }
    let merge_replaced_groups = options.ReplacementSet && !options.OnlyMatching && !options.Vimgrep && !options.InvertMatch
        && !options.Passthru && !options.Trim && options.MaxColumns <= 0
        && options.BeforeContext == 0 && options.AfterContext == 0 && !options.Quiet && !options.Stats;
    var merged_group_for_start: i64[>..]  = [];
    var skip_merged_group_line: bool[>..] = [];
    if merge_replaced_groups {
        merged_group_for_start.resize(records.len, -1);
        skip_merged_group_line.resize(records.len, false);
        for group_index in groups.len {
            let group = groups[group_index];
            if group.EndLine <= group.StartLine { continue; }
            var replaces_record_terminator = false;
            for matched in matches[group.FirstMatch..group.MatchEnd] {
                if matched.EndLine > matched.StartLine || matched.End > records[matched.StartLine].BodyEnd {
                    replaces_record_terminator = true;
                    break;
                }
            }
            if !replaces_record_terminator { continue; }
            merged_group_for_start[group.StartLine] = group_index;
            for line_index in group.StartLine + 1..group.EndLine + 1 { skip_merged_group_line[line_index] = true; }
        }
    }
    var context = ContextState { .. };
    for line_index in records.len {
        if merge_replaced_groups && skip_merged_group_line[line_index] { continue; }
        if !is_match[line_index] && !is_context[line_index] { continue; }
        let line_number = line_index + 1;
        if !options.Vimgrep && (!options.OnlyMatching || options.BeforeContext > 0 || options.AfterContext > 0) {
            separate_context_group(context, line_number, options, output);
        }
        let record = records[line_index];
        var last_printed_line = line_number;
        if is_match[line_index] {
            ensure_heading(path, show_filename, options, state, context, output);
            var merged_group_index: i64 = -1;
            if merge_replaced_groups { merged_group_index = merged_group_for_start[line_index]; }
            if merged_group_index >= 0 {
                let group = groups[merged_group_index];
                print_multiline_replaced_group(path, show_filename, data, records, matches, group,
                    options, expression, output);
                last_printed_line = group.EndLine + 1;
            } else if options.OnlyMatching && !options.InvertMatch {
                for matched in matches {
                    if line_index == matched.StartLine {
                        print_multiline_only_match(path, show_filename, data, records, matched, options, expression, output);
                    }
                }
            } else if options.Vimgrep && !options.InvertMatch {
                for matched in matches {
                    if matched.StartLine == line_index { print_multiline_vimgrep(path, show_filename, data, records, matched, options, expression, output); }
                }
            } else {
                var column = 0;
                for matched in matches {
                    if matched.StartLine <= line_index && matched.EndLine >= line_index {
                        column = if matched.StartLine == line_index { matched.Start - record.Start + 1 } else { 0 };
                        break;
                    }
                }
                print_line_marked(path, show_filename, line_number, record.Start, data[record.Start..record.End], false, column,
                    options, expression, output);
            }
            context.PrintedAny = true;
        } else {
            ensure_heading(path, show_filename, options, state, context, output);
            print_line_marked(path, show_filename, line_number, record.Start, data[record.Start..record.End], true, 0,
                options, expression, output);
        }
        context.LastPrinted = last_printed_line;
    }
    if context.PrintedAny { state.PreviousContextOutput = true; }
    finish_search_path(path, show_filename, options, file_matches, state, output);
}

fn search_multiline(
    path:    const u8[:], show_filename: bool, data: const u8[:],
    options: const SearchOptions&, expression: regex::Regex&,
    state:   SearchState&, output: u8[>..]&,
) {
    if options.Stats && !options.Json { state.StatsBytesSearched += data.len; }
    var file_matches = 0;
    if options.Json {
        search_multiline_json(path, data, file_matches, options, expression, state, output);
    } else {
        search_multiline_standard(path, show_filename, data, file_matches, options, expression, state, output);
    }
    if options.Json { finish_search_path(path, show_filename, options, file_matches, state, output); }
}

fn leading_ascii_whitespace_len(text: const u8[:]) -> i64 {
    var length = 0;
    while length < text.len {
        let byte = text[length];
        if byte != 32 && byte != 9 && byte != 10 && byte != 11 && byte != 12 && byte != 13 { break; }
        length += 1;
    }
    return length;
}

fn record_terminator(options: const SearchOptions&) -> u8 {
    return if options.NullData { 0 } else { '\n' };
}

fn find_record_terminator(text: const u8[:], offset: i64, options: const SearchOptions&) -> i64 {
    let delimiter = if options.NullData { "\x00" } else { "\n" };
    return find(text[offset..], delimiter);
}

fn first_match_start(text: const u8[:], options: const SearchOptions&, expression: regex::Regex&) -> i64 {
    let start, _ = find_search_match(text, 0, options, expression);
    return start;
}

fn print_line_marked(
    path:            const u8[:], show_filename: bool, line_number: i64,
    absolute_offset: i64, raw_line: const u8[:], context_line: bool, column_number: i64,
    options:         const SearchOptions&, expression: regex::Regex&, output: u8[>..]&,
) {
    var text = raw_line;
    if text.len > 0 && text[text.len - 1] == record_terminator(options) { text = text[..text.len - 1]; }
    var display_column = column_number;
    let leading = if options.Trim { leading_ascii_whitespace_len(text) } else { 0 };
    if options.Trim {
        if options.Column && !context_line && display_column > 0 { display_column = max(1, display_column - leading); }
    }
    var row: u8[>..] = [];
    if (show_filename || options.Vimgrep) && !options.SuppressFilename && !options.Heading {
        append_display_path(row, path, options);
        row.push(if options.Null { 0 } else if context_line { '-' } else { ':' });
    }
    if options.LineNumber {
        append_line_number(row, line_number, options);
        append_line_field_separator(row, options, context_line);
    }
    if options.Column && !context_line {
        format_int(row, display_column);
        row.push(':');
    }
    if options.ByteOffset {
        format_int(row, absolute_offset);
        append_line_field_separator(row, options, context_line);
    }
    let display_text = text[leading..];
    if options.MaxColumns > 0 && display_text.len > options.MaxColumns {
        if options.MaxColumnsPreview {
            if options.ReplacementSet && !context_line {
                append_replaced_preview(row, display_text, options, expression);
            } else if options.ColorAlways && !context_line {
                append_counted_preview(row, display_text, options, expression);
            } else {
                row.append(display_text[..options.MaxColumns]);
                row.append(" [... omitted end of long line]");
            }
        } else if options.ReplacementSet && !context_line {
            row.append(str("[Omitted long line with ", count_line_matches(display_text, options, expression), " matches]"));
        } else {
            row.append(if context_line { "[Omitted long context line]" } else { "[Omitted long matching line]" });
        }
    } else if options.ReplacementSet && !context_line {
        append_replaced_text(row, display_text, options, expression);
    } else {
        row.append(display_text);
    }
    if options.ColorAlways && options.ColorMatchBackground && !context_line {
        let match_start, _ = find_search_match(text, 0, options, expression);
        if match_start >= 0 { row.append("\x1b[K"); }
    }
    row.push(record_terminator(options));
    append_output(output, row);
}

fn print_only_matching(
    path:            const u8[:], show_filename: bool, line_number: i64,
    absolute_offset: i64, text: const u8[:], options: const SearchOptions&,
    expression:      regex::Regex&, output: u8[>..]&, context_line: bool, crlf_terminated: bool,
) {
    var offset = 0;
    var last_end = -1;
    while offset <= text.len {
        var search_from = offset;
        var match_start, match_end = find_search_match(text, search_from, options, expression);
        if match_start < 0 { break; }
        if match_start == match_end && match_end == last_end {
            if offset == text.len { break; }
            search_from = offset + 1;
            match_start, match_end = find_search_match(text, search_from, options, expression);
            if match_start < 0 { break; }
        }
        var row: u8[>..] = [];
        if (show_filename || options.Vimgrep) && !options.SuppressFilename && !options.Heading {
            append_display_path(row, path, options);
            row.push(if options.Null { 0 } else { ':' });
        }
        if options.LineNumber {
            append_line_number(row, line_number, options);
            append_line_field_separator(row, options, context_line);
        }
        if options.Column {
            format_int(row, match_start + 1);
            row.push(':');
        }
        if options.ByteOffset {
            format_int(row, absolute_offset + match_start);
            append_line_field_separator(row, options, context_line);
        }
        let matched_text = text[match_start..match_end];
        let leading = if options.Trim { leading_ascii_whitespace_len(matched_text) } else { 0 };
        if options.ReplacementSet { append_replacement_for_match(row, matched_text, options, expression); }
        else { row.append(matched_text[leading..]); }
        if crlf_terminated {
            row.append("\r\n");
        } else {
            row.push(record_terminator(options));
        }
        append_output(output, row);
        offset = match_end;
        last_end = match_end;
    }
}

fn print_vimgrep_line(
    path:    const u8[:], show_filename: bool, line_number: i64, absolute_offset: i64, text: const u8[:],
    options: const SearchOptions&, expression: regex::Regex&, output: u8[>..]&,
) {
    let leading = if options.Trim { leading_ascii_whitespace_len(text) } else { 0 };
    var offset = 0;
    var last_end = -1;
    while offset <= text.len {
        var match_start, match_end = find_search_match(text, offset, options, expression);
        if match_start < 0 { break; }
        if match_start == match_end && match_end == last_end {
            if offset == text.len { break; }
            match_start, match_end = find_search_match(text, offset + 1, options, expression);
            if match_start < 0 { break; }
        }
        var row: u8[>..] = [];
        if (show_filename || options.Vimgrep) && !options.SuppressFilename && !options.Heading {
            append_display_path(row, path, options);
            row.push(':');
        }
        if options.LineNumber {
            append_line_number(row, line_number, options);
            append_line_field_separator(row, options, false);
        }
        if options.Column {
            format_int(row, max(1, match_start - leading + 1));
            row.push(':');
        }
        if options.ByteOffset {
            format_int(row, absolute_offset + match_start);
            append_line_field_separator(row, options, false);
        }
        if options.ReplacementSet { append_replaced_text(row, text[leading..], options, expression); }
        else { row.append(text[leading..]); }
        row.push(record_terminator(options));
        append_output(output, row);
        offset = match_end;
        last_end = match_end;
    }
}

fn context_enabled(options: const SearchOptions&) -> bool {
    return options.BeforeContext > 0 || options.AfterContext > 0;
}

fn max_count_reached(options: const SearchOptions&, file_matches: i64) -> bool {
    return options.MaxCount >= 0 && file_matches >= options.MaxCount;
}

fn append_context_separator(options: const SearchOptions&, output: u8[>..]&) {
    if !options.ContextSeparatorEnabled { return; }
    var separator: u8[>..] = [];
    separator.append(options.ContextSeparator);
    separator.push(record_terminator(options));
    append_output(output, separator);
}

fn separate_context_group(
    context: ContextState&, line_number: i64, options: const SearchOptions&, output: u8[>..]&,
) {
    if context.LastPrinted > 0 && line_number > context.LastPrinted + 1 {
        append_context_separator(options, output);
    }
}

fn remember_context_line(
    text:    const u8[:], line_number: i64, absolute_offset: i64,
    options: const SearchOptions&, context: ContextState&,
) {
    if options.BeforeContext <= 0 { return; }
    context.BeforeText.append(text);
    context.BeforeText.push(record_terminator(options));
    context.BeforeNumbers.push(line_number);
    context.BeforeOffsets.push(absolute_offset);
    while context.BeforeNumbers.len - context.BeforeNumberStart > options.BeforeContext {
        let first_newline = find(context.BeforeText[context.BeforeTextStart..], if options.NullData { "\x00" } else { "\n" });
        if first_newline < 0 { break; }
        context.BeforeTextStart += first_newline + 1;
        context.BeforeNumberStart += 1;
    }
    // Compact occasionally so discarded history stays bounded without moving
    // the retained bytes on every input line.
    if context.BeforeTextStart > 65536 && context.BeforeTextStart >= context.BeforeText.len / 2 {
        var retained_text: u8[>..] = [];
        retained_text.append(context.BeforeText[context.BeforeTextStart..]);
        context.BeforeText = copy(retained_text);
        context.BeforeTextStart = 0;
    }
    if context.BeforeNumberStart > 1024 && context.BeforeNumberStart >= context.BeforeNumbers.len / 2 {
        var retained_numbers: i64[>..] = [];
        retained_numbers.append(context.BeforeNumbers[context.BeforeNumberStart..]);
        context.BeforeNumbers = copy(retained_numbers);
        var retained_offsets: i64[>..] = [];
        retained_offsets.append(context.BeforeOffsets[context.BeforeNumberStart..]);
        context.BeforeOffsets = copy(retained_offsets);
        context.BeforeNumberStart = 0;
    }
}

fn emit_before_context(
    path:       const u8[:], show_filename: bool, options: const SearchOptions&,
    expression: regex::Regex&, state: SearchState&, context: ContextState&, output: u8[>..]&,
) {
    var start = context.BeforeTextStart;
    var number_index = context.BeforeNumberStart;
    while start < context.BeforeText.len {
        let newline = find(context.BeforeText[start..], if options.NullData { "\x00" } else { "\n" });
        if newline < 0 { break; }
        let end = start + newline;
        let number = context.BeforeNumbers[number_index];
        if number > context.LastPrinted {
            if options.Json {
                var raw: u8[>..] = [];
                raw.append(context.BeforeText[start..end]);
                if options.Crlf { raw.push('\r'); }
                raw.push(record_terminator(options));
                emit_json_line(path, raw, number, context.BeforeOffsets[number_index], true, options, expression, state, output);
            } else {
                separate_context_group(context, number, options, output);
                print_line_marked(path, show_filename, number, context.BeforeOffsets[number_index], context.BeforeText[start..end], true, 0, options, expression, output);
            }
            context.LastPrinted = number;
        }
        number_index += 1;
        start = end + 1;
    }
}

fn ensure_heading(
    path:  const u8[:], show_filename: bool, options: const SearchOptions&,
    state: SearchState&, context: ContextState&, output: u8[>..]&,
) {
    if !options.Heading || !(show_filename || options.Vimgrep) || options.SuppressFilename || context.HeadingPrinted { return; }
    if state.PreviousHeadingOutput { append_output(output, "\n"); }
    append_display_path(output, path, options);
    append_output(output, "\n");
    context.HeadingPrinted = true;
    state.PreviousHeadingOutput = true;
}

fn process_line(
    path:            const u8[:], show_filename: bool, raw_line: const u8[:], line_number: i64, absolute_offset: i64,
    crlf_terminated: bool, options: const SearchOptions&, expression: regex::Regex&, file_matches: i64&,
    state:           SearchState&, context: ContextState&, output: u8[>..]&,
) {
    if context.Stopped { return; }
    if options.Stats && !options.Json { state.StatsBytesSearched += raw_line.len; }
    var text = raw_line;
    if text.len > 0 && text[text.len - 1] == record_terminator(options) { text = text[..text.len - 1]; }
    if options.Crlf && text.len > 0 && text[text.len - 1] == '\r' { text = text[..text.len - 1]; }
    var selected = options.AbsoluteStartAnchor && options.InvertMatch;
    if !options.AbsoluteStartAnchor || line_number == 1 { selected = matches_line(text, options, expression); }
    if selected && max_count_reached(options, file_matches) { selected = false; }
    if options.StopOnNonmatch && file_matches > 0 && !selected {
        context.Stopped = true;
        return;
    }
    let summaries_only = options.Count || options.FilesWithMatches || options.FilesWithoutMatch;
    var remembered_text: u8[>..] = [];
    if context_enabled(options) && !summaries_only { remembered_text.append(text); }
    if selected {
        if !options.FilesWithoutMatch && !options.Count { state.AnyMatch = true; }
        file_matches += 1;
        if options.Stats && !options.Json {
            state.StatsMatchedLines += 1;
            state.StatsMatches += if options.InvertMatch { 1 } else { count_line_matches(text, options, expression) };
        }
        if options.Json {
            state.JsonFileMatchedLines += 1;
            if !options.InvertMatch { state.JsonFileMatches += count_line_matches(text, options, expression); }
        }
        if options.Count && (options.CountMatches || options.OnlyMatching) {
            state.MatchCount += if options.InvertMatch { 1 } else { count_line_matches(text, options, expression) };
        }
        if options.Quiet && !options.FilesWithoutMatch && !options.Stats { exit(0); }
        if options.Mmap && !options.Text && !options.NullData && !options.InvertMatch
            && !options.Count && !options.FilesWithMatches && !options.FilesWithoutMatch && !options.Json {
            let nul_relative = find_any(raw_line, BINARY_BYTE_SET);
            if nul_relative >= 0 {
                print_binary_notice(path, show_filename, options, absolute_offset + nul_relative, false, output);
                context.Stopped = true;
                return;
            }
        }
        if options.FilesWithMatches { context.Stopped = true; return; }
        if !summaries_only && !options.Quiet {
            if !options.Json { ensure_heading(path, show_filename, options, state, context, output); }
            if context_enabled(options) {
                if !options.Json && !options.Heading && !context.PrintedAny && state.PreviousContextOutput {
                    append_context_separator(options, output);
                }
                emit_before_context(path, show_filename, options, expression, state, context, output);
                if !options.Json { separate_context_group(context, line_number, options, output); }
            }
            if options.Json {
                emit_json_line(path, raw_line, line_number, absolute_offset, false, options, expression, state, output);
            } else if options.OnlyMatching && !options.InvertMatch {
                print_only_matching(path, show_filename, line_number, absolute_offset, text, options, expression, output, false, crlf_terminated);
            } else {
                if options.Vimgrep && !options.InvertMatch {
                    print_vimgrep_line(path, show_filename, line_number, absolute_offset, text, options, expression, output);
                } else {
                    let match_start = first_match_start(text, options, expression);
                    let column_number = if match_start < 0 { 0 } else { match_start + 1 };
                    print_line_marked(path, show_filename, line_number, absolute_offset, raw_line, false, column_number, options, expression, output);
                }
            }
            if context_enabled(options) {
                context.LastPrinted = line_number;
                context.AfterUntil = max(context.AfterUntil, line_number + options.AfterContext);
                context.PrintedAny = true;
            }
        }
    } else if options.Passthru && !summaries_only && !options.Quiet {
        if options.Json {
            emit_json_line(path, raw_line, line_number, absolute_offset, true, options, expression, state, output);
        } else {
            ensure_heading(path, show_filename, options, state, context, output);
            print_line_marked(path, show_filename, line_number, absolute_offset, raw_line, true, 0, options, expression, output);
        }
        context.LastPrinted = line_number;
        context.PrintedAny = true;
    } else if context_enabled(options) && !summaries_only && !options.Quiet
        && line_number <= context.AfterUntil && line_number > context.LastPrinted {
        if options.Json {
            emit_json_line(path, raw_line, line_number, absolute_offset, true, options, expression, state, output);
        } else {
            ensure_heading(path, show_filename, options, state, context, output);
            separate_context_group(context, line_number, options, output);
            print_line_marked(path, show_filename, line_number, absolute_offset, raw_line, true, 0, options, expression, output);
        }
        context.LastPrinted = line_number;
    }
    if context_enabled(options) && !summaries_only { remember_context_line(remembered_text, line_number, absolute_offset, options, context); }
}

fn process_chunk(
    path:         const u8[:], show_filename: bool, chunk: const u8[:],
    line:         u8[>..]&, next_line: i64&, next_offset: i64&,
    options:      const SearchOptions&, expression: regex::Regex&,
    file_matches: i64&, state: SearchState&, context: ContextState&, output: u8[>..]&,
) {
    if options.MaxCount == 0 {
        context.Stopped = true;
        return;
    }
    var start = 0;
    while start < chunk.len {
        let relative_newline = find_record_terminator(chunk, start, options);
        if relative_newline < 0 {
            line.append(chunk[start..]);
            break;
        }
        let newline = start + relative_newline;
        line.append(chunk[start..newline + 1]);
        let crlf_terminated = options.Crlf && line.len >= 2 && line[line.len - 2] == '\r' && line[line.len - 1] == '\n';
        process_line(path, show_filename, line, next_line, next_offset, crlf_terminated,
            options, expression, file_matches, state, context, output);
        next_offset += line.len;
        line = [];
        next_line += 1;
        if context.Stopped { return; }
        if max_count_reached(options, file_matches)
            && (options.AfterContext <= 0 || next_line > context.AfterUntil) {
            context.Stopped = true;
            return;
        }
        start = newline + 1;
    }
}

fn count_binary_chunk(
    chunk:       const u8[:], line: u8[>..]&, file_matches: i64&,
    match_count: i64&, line_number: i64&,
    options:     const SearchOptions&, expression: regex::Regex&,
) {
    var start = 0;
    while start < chunk.len {
        let relative_newline = find_record_terminator(chunk, start, options);
        if relative_newline < 0 {
            line.append(chunk[start..]);
            break;
        }
        let newline = start + relative_newline;
        line.append(chunk[start..newline]);
        var selected = options.AbsoluteStartAnchor && options.InvertMatch;
        if !options.AbsoluteStartAnchor || line_number == 1 { selected = matches_line(line, options, expression); }
        if selected && !max_count_reached(options, file_matches) {
            file_matches += 1;
            if options.Count && (options.CountMatches || options.OnlyMatching) {
                match_count += if options.InvertMatch { 1 } else { count_line_matches(line, options, expression) };
            }
        }
        line = [];
        line_number += 1;
        start = newline + 1;
    }
}

fn search_read_size(offset: i64, maximum: i64, requested: i64) -> i64 {
    if maximum < 0 { return requested; }
    return min(requested, max(0, maximum - offset));
}

fn read_search_chunk(path: const u8[:], reader_handle: i64, offset: i64, limit: i64, output: u8[>..]&) -> i64 {
    if reader_handle != 0 { return gripgrep_decompress_read(reader_handle, limit, output); }
    return read_file(path, offset, limit, output);
}

fn finish_search_reader(path: const u8[:], handle: i64, state: SearchState&) {
    if handle == 0 { return; }
    if gripgrep_decompress_close(handle) != 0 {
        report_io_error(str("input command failed for ", path));
        state.HadError = true;
    }
}

fn search_binary_file(
    path:       const u8[:], show_filename: bool, options: const SearchOptions&,
    expression: regex::Regex&, state: SearchState&, output: u8[>..]&, reader_handle: i64, nul_offset: i64,
) {
    if reader_handle < 0 {
        report_io_error(str("cannot run preprocessor ", options.Preprocessor, " for ", path));
        state.HadError = true;
        return;
    }
    var offset = 0;
    var line: u8[>..] = [];
    var file_matches = 0;
    var line_number = 1;
    state.MatchCount = 0;
    while true {
        var chunk: u8[>..] = [];
        let count = if options.MaxBytes < 0 {
            read_search_chunk(path, reader_handle, offset, CHUNK_BYTES, chunk)
        } else {
            let request_size = search_read_size(offset, options.MaxBytes, CHUNK_BYTES);
            if request_size == 0 { break; }
            read_search_chunk(path, reader_handle, offset, request_size, chunk)
        };
        if count < 0 {
            gripgrep_decompress_close(reader_handle);
            report_io_error(str("cannot read ", path));
            state.HadError = true;
            return;
        }
        if count == 0 { break; }
        offset += count;
        if options.Json { state.JsonFileBytesSearched = offset; }
        count_binary_chunk(chunk, line, file_matches, state.MatchCount, line_number, options, expression);
    }
    finish_search_reader(path, reader_handle, state);
    var selected = options.AbsoluteStartAnchor && options.InvertMatch;
    if line.len > 0 && (!options.AbsoluteStartAnchor || line_number == 1) { selected = matches_line(line, options, expression); }
    if line.len > 0 && selected && !max_count_reached(options, file_matches) {
        file_matches += 1;
        if options.Count && (options.CountMatches || options.OnlyMatching) {
            state.MatchCount += if options.InvertMatch { 1 } else { count_line_matches(line, options, expression) };
        }
    }
    if file_matches > 0 && !options.FilesWithoutMatch { state.AnyMatch = true; }
    finish_search_path(path, show_filename, options, file_matches, state, output);
    if file_matches > 0 && !options.Quiet && !options.Count
        && !options.FilesWithMatches && !options.FilesWithoutMatch {
        print_binary_notice(path, show_filename, options, nul_offset, false, output);
    }
}

fn print_binary_notice(
    path:       const u8[:], show_filename: bool, options: const SearchOptions&,
    nul_offset: i64, warning: bool, output: u8[>..]&,
) {
    var row: u8[>..] = [];
    if (show_filename || options.Vimgrep) && !options.SuppressFilename {
        append_display_path(row, path, options);
        row.append(": ");
    }
    if warning {
        row.append("WARNING: stopped searching binary file after match (found \"\\0\" byte around offset ");
    } else {
        row.append("binary file matches (found \"\\0\" byte around offset ");
    }
    format_int(row, nul_offset);
    row.append(")\n");
    append_output(output, row);
    flush_output(output);
}

fn finish_search_path(
    path:         const u8[:], show_filename: bool, options: const SearchOptions&,
    file_matches: i64, state: SearchState&, output: u8[>..]&,
) {
    if file_matches > 0 && !options.FilesWithoutMatch { state.AnyMatch = true; }
    if options.Stats && !options.Json && file_matches > 0 {
        state.StatsSearchesWithMatch += 1;
    }
    if options.Json {
        finish_json_path(path, file_matches, options, state, output);
        return;
    }
    if options.FilesWithMatches && file_matches > 0 {
        if !options.Quiet {
            var row: u8[>..] = [];
            append_display_path(row, path, options);
            row.push(if options.Null { 0 } else { '\n' });
            append_output(output, row);
            flush_output(output);
        }
    } else if options.FilesWithoutMatch && file_matches == 0 {
        if !options.Quiet {
            var row: u8[>..] = [];
            append_display_path(row, path, options);
            row.push(if options.Null { 0 } else { '\n' });
            append_output(output, row);
            flush_output(output);
        }
        state.AnyMatch = true;
    } else if options.Count && !options.Quiet && (file_matches > 0 || options.IncludeZero) {
        var row: u8[>..] = [];
        if show_filename && !options.SuppressFilename {
            append_display_path(row, path, options);
            row.push(if options.Null { 0 } else { ':' });
        }
        format_int(row, if options.CountMatches || options.OnlyMatching { state.MatchCount } else { file_matches });
        row.push('\n');
        append_output(output, row);
        flush_output(output);
    }
}

fn detect_file_encoding(
    path: const u8[:], options: const SearchOptions&, kind: i64&, skip: i64&,
) -> bool {
    if options.EncodingMode == ENCODING_NONE { return true; }
    if options.MaxBytes == 0 { return true; }
    var request = 4;
    if options.MaxBytes >= 0 { request = min(request, options.MaxBytes); }
    if request == 0 { return true; }
    var prefix: u8[>..] = [];
    let count = read_file(path, 0, request, prefix);
    if count < 0 { return false; }
    detect_encoding_prefix(prefix, options, kind, skip);
    return true;
}

fn detect_encoding_prefix(
    prefix: const u8[:], options: const SearchOptions&, kind: i64&, skip: i64&,
) {
    kind = ENCODING_RAW;
    skip = 0;
    if options.EncodingMode == ENCODING_NONE { return; }
    if options.EncodingMode != ENCODING_AUTO { kind = options.EncodingMode; }
    if prefix.len >= 3 && prefix[0] == 0xEF && prefix[1] == 0xBB && prefix[2] == 0xBF {
        kind = ENCODING_UTF8;
        skip = 3;
    } else if prefix.len >= 2 && prefix[0] == 0xFF && prefix[1] == 0xFE {
        kind = ENCODING_UTF16LE;
        skip = 2;
    } else if prefix.len >= 2 && prefix[0] == 0xFE && prefix[1] == 0xFF {
        kind = ENCODING_UTF16BE;
        skip = 2;
    }
}

fn utf16_emit_unit(unit: i64, decoder: Utf16Decoder&, output: u8[>..]&) {
    if decoder.PendingHigh >= 0 {
        if unit >= 0xDC00 && unit <= 0xDFFF {
            let codepoint = 0x10000 + ((decoder.PendingHigh - 0xD800) << 10) + (unit - 0xDC00);
            push_utf8(output, codepoint);
            decoder.PendingHigh = -1;
            return;
        }
        push_utf8(output, 0xFFFD);
        decoder.PendingHigh = -1;
    }
    if unit >= 0xD800 && unit <= 0xDBFF { decoder.PendingHigh = unit; }
    else if unit >= 0xDC00 && unit <= 0xDFFF { push_utf8(output, 0xFFFD); }
    else { push_utf8(output, unit); }
}

fn utf16_decode_chunk(input: const u8[:], decoder: Utf16Decoder&, output: u8[>..]&) {
    var index = 0;
    if decoder.PendingByte >= 0 && input.len > 0 {
        let first = decoder.PendingByte;
        let second = input[0] as! i64;
        let unit = if decoder.LittleEndian { first | (second << 8) } else { (first << 8) | second };
        utf16_emit_unit(unit, decoder, output);
        decoder.PendingByte = -1;
        index = 1;
    }
    while index + 1 < input.len {
        let first = input[index] as! i64;
        let second = input[index + 1] as! i64;
        let unit = if decoder.LittleEndian { first | (second << 8) } else { (first << 8) | second };
        utf16_emit_unit(unit, decoder, output);
        index += 2;
    }
    if index < input.len { decoder.PendingByte = input[index]; }
}

fn utf16_finish(decoder: Utf16Decoder&, output: u8[>..]&) {
    if decoder.PendingHigh >= 0 { push_utf8(output, 0xFFFD); decoder.PendingHigh = -1; }
    if decoder.PendingByte >= 0 { push_utf8(output, 0xFFFD); decoder.PendingByte = -1; }
}

fn decode_text_chunk(
    kind:  i64, decoder: Utf16Decoder&, iconv_handle: i64,
    input: const u8[:], output: u8[>..]&,
) -> bool {
    if kind == ENCODING_UTF16LE || kind == ENCODING_UTF16BE {
        utf16_decode_chunk(input, decoder, output);
    } else if iconv_handle != 0 {
        return iconv_decode_chunk(iconv_handle, input, output);
    } else {
        output.append(input);
    }
    return true;
}

fn finish_text_decoder(
    kind: i64, decoder: Utf16Decoder&, iconv_handle: i64, output: u8[>..]&,
) -> bool {
    if kind == ENCODING_UTF16LE || kind == ENCODING_UTF16BE {
        utf16_finish(decoder, output);
    } else if iconv_handle != 0 {
        return iconv_finish(iconv_handle, output);
    }
    return true;
}

fn iconv_decode_chunk(handle: i64, input: const u8[:], output: u8[>..]&) -> bool {
    return gripgrep_iconv_decode(handle, input, output) == 0;
}

fn iconv_finish(handle: i64, output: u8[>..]&) -> bool {
    return gripgrep_iconv_finish(handle, output) == 0;
}

fn iconv_close(handle: i64) {
    if handle != 0 { gripgrep_iconv_close(handle); }
}

fn encoding_uses_iconv(kind: i64) -> bool {
    return kind == ENCODING_SJIS || kind == ENCODING_EUCJP
        || (kind >= ENCODING_WINDOWS_1250 && kind <= ENCODING_XUSERDEFINED);
}

fn search_file(
    path:       const u8[:], show_filename: bool, implicit: bool, options: const SearchOptions&,
    expression: regex::Regex&, state: SearchState&, output: u8[>..]&,
) {
    state.SearchedAny = true;
    state.MatchCount = 0;
    if options.Json {
        state.JsonBeginPrinted = false;
        state.JsonFileBytesPrinted = 0;
        state.JsonFileBytesSearched = 0;
        state.JsonFileMatchedLines = 0;
        state.JsonFileMatches = 0;
        state.JsonFileStartNs = monotonic_ns();
    }
    if options.Stats && !options.Json { state.StatsSearches += 1; }

    let reader_handle = open_search_reader(path, options);
    if reader_handle < 0 {
        report_io_error(str("cannot run preprocessor ", options.Preprocessor, " for ", path));
        state.HadError = true;
        return;
    }
    var compressed_prefix: u8[>..] = [];
    var encoding_kind = ENCODING_RAW;
    var encoding_skip = 0;
    if reader_handle != 0 {
        let prefix_limit = if options.MaxBytes < 0 { 4 } else { min(4, options.MaxBytes) };
        if read_search_chunk(path, reader_handle, 0, prefix_limit, compressed_prefix) < 0 {
            gripgrep_decompress_close(reader_handle);
            report_io_error(str("cannot read ", path));
            state.HadError = true;
            return;
        }
        detect_encoding_prefix(compressed_prefix, options, encoding_kind, encoding_skip);
    } else if !detect_file_encoding(path, options, encoding_kind, encoding_skip) {
        report_io_error(str("cannot read ", path));
        state.HadError = true;
        return;
    }
    var iconv_handle = 0;
    if encoding_uses_iconv(encoding_kind) {
        iconv_handle = gripgrep_iconv_open(encoding_kind);
        if iconv_handle == 0 {
            gripgrep_decompress_close(reader_handle);
            report_error(str("encoding conversion is unavailable for ", path));
            state.HadError = true;
            return;
        }
    }

    if reader_handle == 0 && encoding_kind == ENCODING_RAW && options.Mmap && !options.Text && !options.NullData {
        var prefix: u8[>..] = [];
        let prefix_size = if options.MaxBytes < 0 {
            read_file(path, 0, BINARY_BUFFER_BYTES, prefix)
        } else {
            let request_size = search_read_size(0, options.MaxBytes, BINARY_BUFFER_BYTES);
            if request_size == 0 { 0 } else { read_file(path, 0, request_size, prefix) }
        };
        if prefix_size < 0 {
            report_io_error(str("cannot read ", path));
            state.HadError = true;
            return;
        }
        let nul_offset = find_any(prefix, BINARY_BYTE_SET);
        if nul_offset >= 0 {
            if !implicit || options.BinarySearchAndSuppress {
                search_binary_file(path, show_filename, options, expression, state, output, 0, nul_offset);
            }
            return;
        }
    }

    if options.Multiline {
        var data: u8[>..] = [];
        var raw_offset = encoding_skip;
        var compressed_prefix_pending = reader_handle != 0;
        var decoder = Utf16Decoder { LittleEndian: encoding_kind == ENCODING_UTF16LE };
        while true {
            var chunk: u8[>..] = [];
            var count = 0;
            if compressed_prefix_pending {
                compressed_prefix_pending = false;
                if compressed_prefix.len > encoding_skip { chunk.append(compressed_prefix[encoding_skip..]); }
                count = chunk.len;
            } else if options.MaxBytes < 0 {
                count = read_search_chunk(path, reader_handle, raw_offset, CHUNK_BYTES, chunk);
            } else {
                let request_size = search_read_size(raw_offset, options.MaxBytes, CHUNK_BYTES);
                if request_size == 0 { break; }
                count = read_search_chunk(path, reader_handle, raw_offset, request_size, chunk);
            }
            if count < 0 {
                iconv_close(iconv_handle);
                gripgrep_decompress_close(reader_handle);
                report_io_error(str("cannot read ", path));
                state.HadError = true;
                return;
            }
            if count == 0 { break; }
            raw_offset += count;
            if encoding_kind == ENCODING_UTF16LE || encoding_kind == ENCODING_UTF16BE {
                var decoded: u8[>..] = [];
                utf16_decode_chunk(chunk, decoder, decoded);
                chunk = copy(decoded);
            } else if iconv_handle != 0 {
                var decoded: u8[>..] = [];
                if !iconv_decode_chunk(iconv_handle, chunk, decoded) {
                    iconv_close(iconv_handle);
                    gripgrep_decompress_close(reader_handle);
                    report_error(str("cannot decode ", path));
                    state.HadError = true;
                    return;
                }
                chunk = copy(decoded);
            }
            if !options.Text && !options.NullData {
                let relative_nul = find_any(chunk, BINARY_BYTE_SET);
                if relative_nul >= 0 {
                    iconv_close(iconv_handle);
                    if !implicit || options.BinarySearchAndSuppress {
                        var binary_handle = 0;
                        if reader_handle != 0 {
                            gripgrep_decompress_close(reader_handle);
                            binary_handle = open_search_reader(path, options);
                        }
                        search_binary_file(path, show_filename, options, expression, state, output,
                            binary_handle, data.len + relative_nul);
                    } else { gripgrep_decompress_close(reader_handle); }
                    return;
                }
            }
            data.append(chunk);
            if options.Json { state.JsonFileBytesSearched = data.len; }
        }
        if encoding_kind == ENCODING_UTF16LE || encoding_kind == ENCODING_UTF16BE {
            var final_chunk: u8[>..] = [];
            utf16_finish(decoder, final_chunk);
            data.append(final_chunk);
        } else if iconv_handle != 0 {
            var final_chunk: u8[>..] = [];
            if !iconv_finish(iconv_handle, final_chunk) {
                iconv_close(iconv_handle);
                gripgrep_decompress_close(reader_handle);
                report_error(str("cannot finish decoding ", path));
                state.HadError = true;
                return;
            }
            data.append(final_chunk);
            iconv_close(iconv_handle);
        }
        finish_search_reader(path, reader_handle, state);
        search_multiline(path, show_filename, data, options, expression, state, output);
        return;
    }

    var raw_offset = encoding_skip;
    var offset = 0;
    var decoder = Utf16Decoder { LittleEndian: encoding_kind == ENCODING_UTF16LE };
    var next_line = 1;
    var next_offset = 0;
    var line: u8[>..] = [];
    var file_matches = 0;
    var context = ContextState { .. };
    var reached_end = false;
    var compressed_prefix_pending = reader_handle != 0;
    while true {
        var chunk: u8[>..] = [];
        var count = 0;
        if compressed_prefix_pending {
            compressed_prefix_pending = false;
            if compressed_prefix.len > encoding_skip { chunk.append(compressed_prefix[encoding_skip..]); }
            count = chunk.len;
        } else if options.MaxBytes < 0 {
            count = read_search_chunk(path, reader_handle, raw_offset, CHUNK_BYTES, chunk);
        } else {
            let request_size = search_read_size(raw_offset, options.MaxBytes, CHUNK_BYTES);
            if request_size == 0 { reached_end = true; break; }
            count = read_search_chunk(path, reader_handle, raw_offset, request_size, chunk);
        }
        if count < 0 {
            iconv_close(iconv_handle);
            gripgrep_decompress_close(reader_handle);
            report_io_error(str("cannot read ", path));
            state.HadError = true;
            return;
        }
        if count == 0 { reached_end = true; break; }
        raw_offset += count;
        if encoding_kind == ENCODING_UTF16LE || encoding_kind == ENCODING_UTF16BE {
            var decoded: u8[>..] = [];
            utf16_decode_chunk(chunk, decoder, decoded);
            chunk = copy(decoded);
        } else if iconv_handle != 0 {
            var decoded: u8[>..] = [];
            if !iconv_decode_chunk(iconv_handle, chunk, decoded) {
                iconv_close(iconv_handle);
                gripgrep_decompress_close(reader_handle);
                report_error(str("cannot decode ", path));
                state.HadError = true;
                return;
            }
            chunk = copy(decoded);
        }
        let chunk_start = offset;
        offset += chunk.len;
        if options.Json { state.JsonFileBytesSearched = offset; }
        let relative_nul = if !options.Text && !options.NullData && (!options.Mmap || reader_handle != 0) {
            find_any(chunk, BINARY_BYTE_SET)
        } else { -1 };
        if relative_nul >= 0 {
            let detection_boundary = (chunk_start + relative_nul) / BINARY_BUFFER_BYTES * BINARY_BUFFER_BYTES;
            let safe_bytes = max(0, detection_boundary - chunk_start);
            if safe_bytes > 0 {
                process_chunk(path, show_filename, chunk[..safe_bytes], line, next_line, next_offset,
                    options, expression, file_matches, state, context, output);
            }
            if context.Stopped || (max_count_reached(options, file_matches)
                && (options.AfterContext <= 0 || next_line > context.AfterUntil)) { break; }
            iconv_close(iconv_handle);
            if !implicit || options.BinarySearchAndSuppress {
                var binary_handle = 0;
                if reader_handle != 0 {
                    gripgrep_decompress_close(reader_handle);
                    binary_handle = open_search_reader(path, options);
                }
                search_binary_file(path, show_filename, options, expression, state, output,
                    binary_handle, chunk_start + relative_nul);
            } else if file_matches > 0 && !options.Count && !options.FilesWithoutMatch
                && !options.Quiet && !options.Json {
                gripgrep_decompress_close(reader_handle);
                print_binary_notice(path, show_filename, options,
                    chunk_start + relative_nul, true, output);
            } else {
                gripgrep_decompress_close(reader_handle);
            }
            return;
        }
        process_chunk(path, show_filename, chunk, line, next_line, next_offset,
            options, expression, file_matches, state, context, output);
        if context.Stopped || (max_count_reached(options, file_matches)
            && (options.AfterContext <= 0 || next_line > context.AfterUntil)) { break; }
    }
    if reached_end && (encoding_kind == ENCODING_UTF16LE || encoding_kind == ENCODING_UTF16BE) {
        var final_chunk: u8[>..] = [];
        utf16_finish(decoder, final_chunk);
        if final_chunk.len > 0 {
            process_chunk(path, show_filename, final_chunk, line, next_line, next_offset,
                options, expression, file_matches, state, context, output);
        }
    } else if reached_end && iconv_handle != 0 {
        var final_chunk: u8[>..] = [];
        if !iconv_finish(iconv_handle, final_chunk) {
            iconv_close(iconv_handle);
            gripgrep_decompress_close(reader_handle);
            report_error(str("cannot finish decoding ", path));
            state.HadError = true;
            return;
        }
        if final_chunk.len > 0 {
            process_chunk(path, show_filename, final_chunk, line, next_line, next_offset,
                options, expression, file_matches, state, context, output);
        }
    }
    iconv_close(iconv_handle);
    finish_search_reader(path, reader_handle, state);
    if line.len > 0 {
        process_line(path, show_filename, line, next_line, next_offset, false,
            options, expression, file_matches, state, context, output);
    }
    if context.PrintedAny { state.PreviousContextOutput = true; }
    finish_search_path(path, show_filename, options, file_matches, state, output);
}

fn search_stdin(
    path:       const u8[:], show_filename: bool, options: const SearchOptions&,
    expression: regex::Regex&, state: SearchState&, output: u8[>..]&,
) {
    state.SearchedAny = true;
    state.MatchCount = 0;
    if options.Stats && !options.Json { state.StatsSearches += 1; }
    if options.Json {
        state.JsonBeginPrinted = false;
        state.JsonFileBytesPrinted = 0;
        state.JsonFileBytesSearched = 0;
        state.JsonFileMatchedLines = 0;
        state.JsonFileMatches = 0;
        state.JsonFileStartNs = monotonic_ns();
    }

    var prefix: u8[>..] = [];
    var raw_offset = 0;
    var stdin_ended = false;
    var prefix_limit = 4;
    if options.MaxBytes >= 0 { prefix_limit = min(prefix_limit, options.MaxBytes); }
    while prefix.len < prefix_limit {
        var prefix_chunk: u8[>..] = [];
        let request_size = prefix_limit - prefix.len;
        if !read_stdin(prefix_chunk, request_size) || prefix_chunk.len == 0 {
            stdin_ended = true;
            break;
        }
        raw_offset += prefix_chunk.len;
        prefix.append(prefix_chunk);
    }
    var encoding_kind = ENCODING_RAW;
    var encoding_skip = 0;
    detect_encoding_prefix(prefix, options, encoding_kind, encoding_skip);
    var decoder = Utf16Decoder { LittleEndian: encoding_kind == ENCODING_UTF16LE };
    var iconv_handle = 0;
    if encoding_uses_iconv(encoding_kind) {
        iconv_handle = gripgrep_iconv_open(encoding_kind);
        if iconv_handle == 0 {
            report_error(str("encoding conversion is unavailable for ", path));
            state.HadError = true;
            return;
        }
    }
    var initial_chunk: u8[>..] = [];
    if !decode_text_chunk(encoding_kind, decoder, iconv_handle, prefix[encoding_skip..], initial_chunk) {
        iconv_close(iconv_handle);
        report_error(str("cannot decode ", path));
        state.HadError = true;
        return;
    }

    if options.Multiline {
        var data: u8[>..] = [];
        data.append(initial_chunk);
        if options.Json { state.JsonFileBytesSearched = data.len; }
        var reached_end = stdin_ended;
        while !reached_end {
            let request_size = search_read_size(raw_offset, options.MaxBytes, CHUNK_BYTES);
            if request_size == 0 { reached_end = true; break; }
            var raw_chunk: u8[>..] = [];
            if !read_stdin(raw_chunk, request_size) || raw_chunk.len == 0 {
                reached_end = true;
                break;
            }
            raw_offset += raw_chunk.len;
            var chunk: u8[>..] = [];
            if !decode_text_chunk(encoding_kind, decoder, iconv_handle, raw_chunk, chunk) {
                iconv_close(iconv_handle);
                report_error(str("cannot decode ", path));
                state.HadError = true;
                return;
            }
            data.append(chunk);
            if options.Json { state.JsonFileBytesSearched = data.len; }
        }
        if reached_end {
            var final_chunk: u8[>..] = [];
            if !finish_text_decoder(encoding_kind, decoder, iconv_handle, final_chunk) {
                iconv_close(iconv_handle);
                report_error(str("cannot finish decoding ", path));
                state.HadError = true;
                return;
            }
            data.append(final_chunk);
            if options.Json { state.JsonFileBytesSearched = data.len; }
        }
        if !options.Text && !options.NullData && find_any(data, BINARY_BYTE_SET) >= 0 {
            iconv_close(iconv_handle);
            return;
        }
        search_multiline(path, show_filename, data, options, expression, state, output);
        iconv_close(iconv_handle);
        return;
    }
    var line: u8[>..] = [];
    var next_line = 1;
    var next_offset = 0;
    var file_matches = 0;
    var input_offset = 0;
    var binary_mode = false;
    var nul_offset = -1;
    var context = ContextState { .. };
    var first_chunk = true;
    var reached_end = stdin_ended;
    while true {
        var chunk: u8[>..] = [];
        if first_chunk {
            chunk = copy(initial_chunk);
            first_chunk = false;
        } else {
            if stdin_ended { reached_end = true; break; }
            let request_size = search_read_size(raw_offset, options.MaxBytes, CHUNK_BYTES);
            if request_size == 0 { reached_end = true; break; }
            var raw_chunk: u8[>..] = [];
            if !read_stdin(raw_chunk, request_size) || raw_chunk.len == 0 {
                reached_end = true;
                break;
            }
            raw_offset += raw_chunk.len;
            if !decode_text_chunk(encoding_kind, decoder, iconv_handle, raw_chunk, chunk) {
                iconv_close(iconv_handle);
                report_error(str("cannot decode ", path));
                state.HadError = true;
                return;
            }
        }
        if options.Json { state.JsonFileBytesSearched += chunk.len; }
        let relative_nul = if !binary_mode && !options.Text && !options.NullData && !options.Mmap {
            find_any(chunk, BINARY_BYTE_SET)
        } else { -1 };
        if relative_nul >= 0 {
            let detection_boundary = (input_offset + relative_nul) / BINARY_BUFFER_BYTES * BINARY_BUFFER_BYTES;
            let safe_bytes = max(0, detection_boundary - input_offset);
            if safe_bytes > 0 {
                process_chunk(path, show_filename, chunk[..safe_bytes], line, next_line, next_offset,
                    options, expression, file_matches, state, context, output);
            }
            if context.Stopped || max_count_reached(options, file_matches)
                && (options.AfterContext <= 0 || next_line > context.AfterUntil) { break; }
            binary_mode = true;
            nul_offset = input_offset + relative_nul;
            count_binary_chunk(chunk[safe_bytes..], line, file_matches, state.MatchCount, next_line, options, expression);
        } else if binary_mode {
            count_binary_chunk(chunk, line, file_matches, state.MatchCount, next_line, options, expression);
        } else {
            process_chunk(path, show_filename, chunk, line, next_line, next_offset,
                options, expression, file_matches, state, context, output);
        }
        input_offset += chunk.len;
        if context.Stopped { break; }
        if !binary_mode && max_count_reached(options, file_matches)
            && (options.AfterContext <= 0 || next_line > context.AfterUntil) { break; }
    }
    if reached_end {
        var final_chunk: u8[>..] = [];
        if !finish_text_decoder(encoding_kind, decoder, iconv_handle, final_chunk) {
            iconv_close(iconv_handle);
            report_error(str("cannot finish decoding ", path));
            state.HadError = true;
            return;
        }
        if final_chunk.len > 0 {
            if options.Json { state.JsonFileBytesSearched += final_chunk.len; }
            if binary_mode {
                count_binary_chunk(final_chunk, line, file_matches, state.MatchCount, next_line, options, expression);
            } else {
                process_chunk(path, show_filename, final_chunk, line, next_line, next_offset,
                    options, expression, file_matches, state, context, output);
            }
            input_offset += final_chunk.len;
        }
    }
    iconv_close(iconv_handle);
    if line.len > 0 {
        if binary_mode {
            var end = line.len;
            if end > 0 && line[end - 1] == record_terminator(options) { end -= 1; }
            if options.Crlf && end > 0 && line[end - 1] == '\r' { end -= 1; }
            let text = line[..end];
            var selected = options.AbsoluteStartAnchor && options.InvertMatch;
            if !options.AbsoluteStartAnchor || next_line == 1 { selected = matches_line(text, options, expression); }
            if selected {
                file_matches += 1;
                if options.Count && (options.CountMatches || options.OnlyMatching) {
                    state.MatchCount += if options.InvertMatch { 1 } else { count_line_matches(text, options, expression) };
                }
            }
        } else {
            process_line(path, show_filename, line, next_line, next_offset, false,
                options, expression, file_matches, state, context, output);
        }
    }
    if binary_mode && file_matches > 0 && !options.Quiet && !options.Count
        && !options.FilesWithMatches && !options.FilesWithoutMatch && !options.Json {
        print_binary_notice(path, show_filename, options, nul_offset, false, output);
    }
    if binary_mode && options.Quiet && file_matches > 0 { exit(0); }
    if context.PrintedAny { state.PreviousContextOutput = true; }
    finish_search_path(path, show_filename, options, file_matches, state, output);
}

fn process_file_path(
    path:       const u8[:], show_filename: bool, implicit: bool, options: const SearchOptions&,
    expression: regex::Regex&, state: SearchState&, output: u8[>..]&,
) {
    if options.MaxFilesizeSet {
        let size, ok = file_size(path);
        if !ok {
            report_io_error(str("cannot get file size of ", path));
            state.HadError = true;
            return;
        }
        if size > options.MaxFilesize { return; }
    }
    if options.Files {
        if !options.Quiet {
            var row: u8[>..] = [];
            append_display_path(row, path, options);
            row.push(if options.Null { 0 } else { '\n' });
            append_output(output, row);
            flush_output(output);
        }
        state.AnyMatch = true;
    } else {
        search_file(path, show_filename, implicit, options, expression, state, output);
    }
}

fn push_sorted_path(paths: WorkPath[>..]&, path_data: u8[>..]&, path: const u8[:], show_filename: bool, implicit: bool, accessed: bool, order: i64&) {
    let path_start = path_data.len;
    path_data.append(path);
    path_data.push(0);
    var accessed_sec = 0;
    var accessed_nsec = 0;
    var has_accessed = false;
    if accessed { accessed_sec, accessed_nsec, has_accessed = file_accessed(path); }
    paths.push(WorkPath { ShowFilename: show_filename, Implicit: implicit, Order: order, PathStart: path_start, PathLength: path.len, HasAccessed: has_accessed, AccessedSec: accessed_sec, AccessedNsec: accessed_nsec });
    order += 1;
}

fn work_path_less(left: WorkPath, right: WorkPath, path_data: u8[:], accessed: bool, reverse: bool) -> bool {
    if accessed {
        if left.HasAccessed != right.HasAccessed { return if reverse { !left.HasAccessed } else { left.HasAccessed }; }
        if left.HasAccessed {
            if left.AccessedSec != right.AccessedSec { return if reverse { left.AccessedSec > right.AccessedSec } else { left.AccessedSec < right.AccessedSec }; }
            if left.AccessedNsec != right.AccessedNsec { return if reverse { left.AccessedNsec > right.AccessedNsec } else { left.AccessedNsec < right.AccessedNsec }; }
        }
        return left.Order < right.Order;
    }
    let left_path = path_data[left.PathStart..left.PathStart + left.PathLength];
    let right_path = path_data[right.PathStart..right.PathStart + right.PathLength];
    let shared_length = min(left_path.len, right_path.len);
    for index in shared_length {
        if left_path[index] == right_path[index] { continue; }
        return if reverse { left_path[index] > right_path[index] } else { left_path[index] < right_path[index] };
    }
    if left_path.len != right_path.len {
        return if reverse { left_path.len > right_path.len } else { left_path.len < right_path.len };
    }
    return left.Order < right.Order;
}

fn work_paths_sift_down(paths: WorkPath[>..]&, path_data: u8[:], root_start: i64, end: i64, accessed: bool, reverse: bool) {
    var root = root_start;
    loop {
        let left = root * 2 + 1;
        if left >= end { break; }
        var largest = left;
        let right = left + 1;
        if right < end && work_path_less(paths[largest], paths[right], path_data, accessed, reverse) { largest = right; }
        if !work_path_less(paths[root], paths[largest], path_data, accessed, reverse) { break; }
        swap(paths[root], paths[largest]);
        root = largest;
    }
}

fn work_paths_heap_sort(paths: WorkPath[>..]&, path_data: u8[:], accessed: bool, reverse: bool) {
    var start = paths.len / 2;
    while start > 0 {
        start -= 1;
        work_paths_sift_down(paths, path_data, start, paths.len, accessed, reverse);
    }
    var end = paths.len;
    while end > 1 {
        end -= 1;
        swap(paths[0], paths[end]);
        work_paths_sift_down(paths, path_data, 0, end, accessed, reverse);
    }
}

fn set_path_sort(value: const u8[:], reverse: bool, options: SearchOptions&) -> bool {
    if value == "path" {
        options.SortPaths = true;
        options.SortAccessed = false;
        options.SortReverse = reverse;
        return true;
    }
    if value == "accessed" {
        options.SortPaths = true;
        options.SortAccessed = true;
        options.SortReverse = reverse;
        return true;
    }
    if value == "none" && !reverse {
        options.SortPaths = false;
        options.SortAccessed = false;
        options.SortReverse = false;
        return true;
    }
    report_error(str("unsupported sort type: ", value, " (supported: path, accessed)"));
    return false;
}

fn set_color_mode(value: const u8[:], options: SearchOptions&) -> bool {
    if value == "always" || value == "ansi" || value == "decorated" {
        options.ColorAlways = true;
        return true;
    }
    if value == "auto" || value == "never" {
        options.ColorAlways = false;
        return true;
    }
    report_error(str("unsupported color mode: ", value));
    return false;
}

fn set_hyperlink_format(value: const u8[:]) -> bool {
    if value.len == 0 || value == "none" { return true; }
    report_error(str("unsupported hyperlink format: ", value));
    return false;
}

fn set_preprocessor(value: const u8[:], options: SearchOptions&) {
    options.Preprocessor = value;
    if value.len > 0 { options.SearchZip = false; }
}

fn set_encoding_mode(value: const u8[:], options: SearchOptions&) -> bool {
    if value == "auto" { options.EncodingMode = ENCODING_AUTO; }
    else if value == "none" { options.EncodingMode = ENCODING_NONE; }
    else {
        let kind = gripgrep_encoding_label_kind(value);
        if kind < 0 { report_error(str("unsupported encoding: ", value)); return false; }
        options.EncodingMode = kind;
    }
    return true;
}

fn is_supported_color_style(value: const u8[:]) -> bool {
    return ascii_equal_ignore_case(value, "bold")
        || ascii_equal_ignore_case(value, "nobold")
        || ascii_equal_ignore_case(value, "intense")
        || ascii_equal_ignore_case(value, "nointense")
        || ascii_equal_ignore_case(value, "underline")
        || ascii_equal_ignore_case(value, "nounderline")
        || ascii_equal_ignore_case(value, "italic")
        || ascii_equal_ignore_case(value, "noitalic");
}

fn report_unrecognized_color_style(value: const u8[:]) {
    write_stderr(str(
        "rg: error parsing flag --colors: unrecognized style attribute '", value,
        "'. Choose from: nobold, bold, nointense, intense, nounderline, underline, noitalic, italic.\n"));
}

fn set_color_spec(value: const u8[:], options: SearchOptions&) -> bool {
    if value.len == 0 {
        report_error("--colors requires a non-empty style specification");
        return false;
    }
    let first_separator = find(value, ":");
    if first_separator >= 0 {
        let remainder = value[first_separator + 1..];
        let second_separator = find(remainder, ":");
        if second_separator >= 0 {
            let spec_type = remainder[..second_separator];
            if ascii_equal_ignore_case(spec_type, "style") {
                let style = remainder[second_separator + 1..];
                if !is_supported_color_style(style) {
                    report_unrecognized_color_style(style);
                    return false;
                }
            }
        }
    }
    if value == "match:none" { options.ColorMatchBackground = false; }
    else if value.len >= 9 && value[..9] == "match:bg:" { options.ColorMatchBackground = true; }
    if value == "path:none" { options.ColorPathNone = true; }
    else if value.len >= 5 && value[..5] == "path:" { options.ColorPathNone = false; }
    if value == "line:none" { options.ColorLineNone = true; }
    else if value.len >= 5 && value[..5] == "line:" { options.ColorLineNone = false; }
    return true;
}

fn append_child_path(parent: const u8[:], name: const u8[:]) -> u8[>..] {
    var child: u8[>..] = [];
    child.append(parent);
    if parent.len == 0 || parent[parent.len - 1] != '/' { child.push('/'); }
    child.append(name);
    return child;
}

fn find_glob_brace_group(pattern: const u8[:]) -> i64, i64 {
    var opening = -1;
    var depth = 0;
    var in_class = false;
    var escaped = false;
    for index in pattern.len {
        let byte = pattern[index];
        if escaped { escaped = false; continue; }
        if byte == '\\' { escaped = true; continue; }
        if in_class {
            if byte == ']' { in_class = false; }
            continue;
        }
        if byte == '[' { in_class = true; }
        else if byte == '{' {
            if depth == 0 { opening = index; }
            depth += 1;
        } else if byte == '}' && depth > 0 {
            depth -= 1;
            if depth == 0 { return opening, index; }
        }
    }
    return -1, -1;
}

fn find_glob_brace_separator(pattern: const u8[:], close: i64, start: i64) -> i64 {
    var depth = 0;
    var in_class = false;
    var escaped = false;
    var index = start;
    while index < close {
        let byte = pattern[index];
        if escaped { escaped = false; index += 1; continue; }
        if byte == '\\' { escaped = true; index += 1; continue; }
        if in_class {
            if byte == ']' { in_class = false; }
            index += 1;
            continue;
        }
        if byte == '[' { in_class = true; }
        else if byte == '{' { depth += 1; }
        else if byte == '}' { depth -= 1; }
        else if byte == ',' && depth == 0 { return index; }
        index += 1;
    }
    return close;
}

fn expand_glob_alternatives(pattern: const u8[:], output: u8[>..]&, references: PatternRef[>..]&) {
    var pending:      u8[>..]         = [];
    var pending_refs: PatternRef[>..] = [];
    pending.append(pattern);
    pending.push(0);
    pending_refs.push(PatternRef { Start: 0, Length: pattern.len });
    var cursor = 0;
    while cursor < pending_refs.len {
        let reference = pending_refs[cursor];
        var candidate: u8[>..] = [];
        candidate.append(pending[reference.Start..reference.Start + reference.Length]);
        let opening, close = find_glob_brace_group(candidate);
        if opening < 0 {
            let start = output.len;
            output.append(candidate);
            output.push(0);
            references.push(PatternRef { Start: start, Length: candidate.len });
        } else {
            var alternate_start = opening + 1;
            var expanded_any = false;
            while alternate_start <= close {
                let separator = find_glob_brace_separator(candidate, close, alternate_start);
                if separator > alternate_start {
                    var expanded: u8[>..] = [];
                    expanded.append(candidate[..opening]);
                    expanded.append(candidate[alternate_start..separator]);
                    expanded.append(candidate[close + 1..]);
                    let start = pending.len;
                    pending.append(expanded);
                    pending.push(0);
                    pending_refs.push(PatternRef { Start: start, Length: expanded.len });
                    expanded_any = true;
                }
                if separator == close { break; }
                alternate_start = separator + 1;
            }
            if !expanded_any {
                var expanded: u8[>..] = [];
                expanded.append(candidate[..opening]);
                expanded.append(candidate[close + 1..]);
                let start = pending.len;
                pending.append(expanded);
                pending.push(0);
                pending_refs.push(PatternRef { Start: start, Length: expanded.len });
            }
        }
        cursor += 1;
    }
}

fn add_command_glob(value: const u8[:], default_include: bool, case_insensitive: bool, options: SearchOptions&) -> bool {
    var pattern = value;
    var include = default_include;
    var anchored = false;
    var directory_only = false;
    if pattern.len > 0 && pattern[0] == '!' {
        include = !include;
        pattern = pattern[1..];
    }
    if pattern.len > 0 && pattern[0] == '/' {
        anchored = true;
        pattern = pattern[1..];
    }
    if pattern.len > 0 && pattern[pattern.len - 1] == '/' {
        directory_only = true;
        pattern = pattern[..pattern.len - 1];
    }
    if pattern.len == 0 {
        report_error("glob must not be empty");
        return false;
    }
    var in_class = false;
    var escaped = false;
    for index in pattern.len {
        let byte = pattern[index];
        if escaped { escaped = false; continue; }
        if byte == '\\' { escaped = true; continue; }
        if byte == '[' && !in_class { in_class = true; }
        else if byte == ']' && in_class { in_class = false; }
    }
    if in_class {
        report_error("invalid glob pattern: unclosed character class");
        return false;
    }
    var expanded_data: u8[>..]         = [];
    var expanded_refs: PatternRef[>..] = [];
    expand_glob_alternatives(pattern, expanded_data, expanded_refs);
    for reference in expanded_refs {
        var rule = GlobRule { .. };
        rule.Include = include;
        rule.DirectoryOnly = directory_only;
        rule.Anchored = anchored;
        rule.CaseInsensitive = case_insensitive;
        rule.PatternStart = options.GlobText.len;
        options.GlobText.append(expanded_data[reference.Start..reference.Start + reference.Length]);
        rule.PatternEnd = options.GlobText.len;
        options.GlobRules.push(rule);
    }
    return true;
}

fn add_pre_glob(value: const u8[:], options: SearchOptions&) -> bool {
    var pattern = value;
    var include = true;
    var anchored = false;
    var directory_only = false;
    if pattern.len > 0 && pattern[0] == '!' { include = false; pattern = pattern[1..]; }
    if pattern.len > 0 && pattern[0] == '/' { anchored = true; pattern = pattern[1..]; }
    if pattern.len > 0 && pattern[pattern.len - 1] == '/' {
        directory_only = true;
        pattern = pattern[..pattern.len - 1];
    }
    if pattern.len == 0 { report_error("glob must not be empty"); return false; }
    var in_class = false;
    var escaped = false;
    for index in pattern.len {
        let byte = pattern[index];
        if escaped { escaped = false; continue; }
        if byte == '\\' { escaped = true; continue; }
        if byte == '[' && !in_class { in_class = true; }
        else if byte == ']' && in_class { in_class = false; }
    }
    if in_class { report_error("invalid glob pattern: unclosed character class"); return false; }
    var expanded_data: u8[>..]         = [];
    var expanded_refs: PatternRef[>..] = [];
    expand_glob_alternatives(pattern, expanded_data, expanded_refs);
    for reference in expanded_refs {
        var rule = GlobRule { .. };
        rule.Include = include;
        rule.DirectoryOnly = directory_only;
        rule.Anchored = anchored;
        rule.PatternStart = options.PreGlobText.len;
        options.PreGlobText.append(expanded_data[reference.Start..reference.Start + reference.Length]);
        rule.PatternEnd = options.PreGlobText.len;
        options.PreGlobRules.push(rule);
    }
    return true;
}

fn command_glob_matches(
    rule: const GlobRule&, path: const u8[:], is_directory: bool, patterns: const u8[:], global_case_insensitive: bool,
) -> bool {
    if rule.DirectoryOnly && !is_directory { return false; }
    let pattern = patterns[rule.PatternStart..rule.PatternEnd];
    let has_slash = find(pattern, "/") >= 0;
    let clean_path = strip_dot_slash(path);
    if rule.Anchored || has_slash { return glob_match_case(pattern, clean_path, rule.CaseInsensitive || global_case_insensitive); }
    var component_start = 0;
    for index in clean_path.len {
        if clean_path[index] == '/' { component_start = index + 1; }
    }
    return glob_match_case(pattern, clean_path[component_start..], rule.CaseInsensitive || global_case_insensitive);
}

fn command_glob_matches_parent(rule: const GlobRule&, path: const u8[:], patterns: const u8[:], global_case_insensitive: bool) -> bool {
    for slash in path.len {
        if path[slash] == '/' && slash > 0 && command_glob_matches(rule, path[..slash], true, patterns, global_case_insensitive) { return true; }
    }
    return false;
}

fn command_glob_decision(path: const u8[:], is_directory: bool, options: const SearchOptions&) -> bool, bool {
    var has_include = false;
    for index in options.GlobRules.len {
        if options.GlobRules[index].Include { has_include = true; break; }
    }
    var allowed = !has_include;
    var matched = false;
    for index in options.GlobRules.len {
        let rule = options.GlobRules[index];
        let direct_match = command_glob_matches(rule, path, is_directory, options.GlobText, options.GlobCaseInsensitive);
        let inherited_exclusion = !rule.Include && command_glob_matches_parent(rule, path, options.GlobText, options.GlobCaseInsensitive);
        if direct_match || inherited_exclusion {
            matched = true;
            allowed = rule.Include;
        }
    }
    if is_directory && has_include && !matched { allowed = true; }
    if !is_directory && has_include && !matched { allowed = false; }
    return allowed, matched;
}

fn preprocessor_applies(path: const u8[:], options: const SearchOptions&) -> bool {
    if options.Preprocessor.len == 0 || path == "-" { return false; }
    if options.PreGlobRules.len == 0 { return true; }
    var has_include = false;
    for index in options.PreGlobRules.len {
        if options.PreGlobRules[index].Include { has_include = true; break; }
    }
    var allowed = !has_include;
    var matched = false;
    for index in options.PreGlobRules.len {
        let rule = options.PreGlobRules[index];
        let direct_match = command_glob_matches(rule, path, false, options.PreGlobText, false);
        let inherited_exclusion = !rule.Include && command_glob_matches_parent(rule, path, options.PreGlobText, false);
        if direct_match || inherited_exclusion {
            matched = true;
            allowed = rule.Include;
        }
    }
    if has_include && !matched { return false; }
    return allowed;
}

fn open_search_reader(path: const u8[:], options: const SearchOptions&) -> i64 {
    if preprocessor_applies(path, options) { return gripgrep_preprocess_open(options.Preprocessor, path); }
    if options.SearchZip { return gripgrep_decompress_open(path); }
    return 0;
}

fn trim_ignore_trailing_spaces(raw_line: const u8[:]) -> const u8[:] {
    var end = raw_line.len;
    while end > 0 && raw_line[end - 1] == ' ' {
        var cursor = end - 1;
        var backslashes = 0;
        while cursor > 0 && raw_line[cursor - 1] == '\\' {
            cursor -= 1;
            backslashes += 1;
        }
        if backslashes % 2 == 1 { break; }
        end -= 1;
    }
    return raw_line[..end];
}

fn ignore_file_line(
    raw_line: const u8[:], base: const u8[:], type_rank: i64,
    depth:    i64, state: SearchState&, inherited_prefix: const u8[:],
) {
    var line = raw_line;
    if line.len > 0 && line[line.len - 1] == '\r' { line = line[..line.len - 1]; }
    line = trim_ignore_trailing_spaces(line);
    if line.len == 0 || line[0] == '#' { return; }
    var include = false;
    var anchored = false;
    var directory_only = false;
    if line[0] == '!' {
        include = true;
        line = line[1..];
    }
    if line.len > 0 && line[0] == '/' {
        anchored = true;
        line = line[1..];
    }
    if line.len > 0 && line[line.len - 1] == '/' {
        directory_only = true;
        line = line[..line.len - 1];
        if line.len > 0 && line[line.len - 1] == '\\' { line = line[..line.len - 1]; }
    }
    var inherited_all = false;
    var match_prefix: u8[>..] = [];
    if inherited_prefix.len > 0 && (anchored || find(line, "/") >= 0) {
        if line == inherited_prefix {
            if !directory_only { return; }
            inherited_all = true;
            anchored = true;
            directory_only = false;
        } else if line.len > inherited_prefix.len
            && line[..inherited_prefix.len] == inherited_prefix
            && line[inherited_prefix.len] == '/' {
            line = line[inherited_prefix.len + 1..];
            anchored = true;
        } else if line.len >= 3 && line[..3] == "**/" {
            match_prefix.append(inherited_prefix);
        } else {
            return;
        }
    }
    if line.len == 0 { return; }
    var rule = IgnoreRule { .. };
    rule.Include = include;
    rule.DirectoryOnly = directory_only;
    rule.Anchored = anchored;
    rule.HasSlash = inherited_all || find(line, "/") >= 0;
    rule.CaseInsensitive = state.IgnoreCaseInsensitive;
    rule.TypeRank = type_rank;
    rule.Depth = depth;
    state.IgnoreSequence += 1;
    rule.Sequence = state.IgnoreSequence;
    rule.MatchPrefixStart = state.IgnoreText.len;
    state.IgnoreText.append(match_prefix);
    rule.MatchPrefixEnd = state.IgnoreText.len;
    rule.BaseStart = state.IgnoreText.len;
    state.IgnoreText.append(base);
    rule.BaseEnd = state.IgnoreText.len;
    rule.PatternStart = state.IgnoreText.len;
    if inherited_all { state.IgnoreText.append("**"); }
    else { state.IgnoreText.append(line); }
    rule.PatternEnd = state.IgnoreText.len;
    state.IgnoreRules.push(rule);
}

fn load_ignore_file(
    base:           const u8[:], filename: const u8[:], type_rank: i64, depth: i64,
    no_require_git: bool, state: SearchState&,
) {
    var path: u8[>..] = [];
    if filename.len > 0 && filename[0] == '/' { path.append(filename); }
    else { path.append(append_child_path(base, filename)); }
    if !file_exists(path) { return; }
    if type_rank == IGNORE_RANK_GITIGNORE && !no_require_git && !path_has_git_marker(base) { return; }
    var contents: u8[>..] = [];
    var offset = 0;
    while true {
        var chunk: u8[>..] = [];
        let count = read_file(path, offset, CHUNK_BYTES, chunk);
        if count < 0 {
            report_io_error(str("cannot read ignore file ", path));
            state.HadError = true;
            return;
        }
        if count == 0 { break; }
        contents.append(chunk);
        offset += count;
    }
    var start = 0;
    while start < contents.len {
        let relative_newline = find(contents[start..], "\n");
        let end = if relative_newline < 0 { contents.len } else { start + relative_newline };
        ignore_file_line(contents[start..end], base, type_rank, depth, state, "");
        if relative_newline < 0 { break; }
        start = end + 1;
    }
}

fn is_git_config_whitespace(byte: u8) -> bool {
    return byte == ' ' || byte == '\t' || byte == '\r' || byte == '\n' || byte == 12 || byte == 11;
}

fn is_terminal_config_quote(line: const u8[:], cursor: i64) -> bool {
    if line[cursor] != '"' { return false; }
    var after = cursor + 1;
    while after < line.len && is_git_config_whitespace(line[after]) { after += 1; }
    return after == line.len;
}

fn ascii_equal_ignore_case(left: const u8[:], right: const u8[:]) -> bool {
    if left.len != right.len { return false; }
    for index in left.len { if lower_ascii(left[index]) != lower_ascii(right[index]) { return false; } }
    return true;
}

fn parse_git_excludes_config(contents: const u8[:], home: const u8[:], path: u8[>..]&) -> bool {
    var line_start = 0;
    while line_start < contents.len {
        let newline = find(contents[line_start..], "\n");
        let line_end = if newline < 0 { contents.len } else { line_start + newline };
        let line = contents[line_start..line_end];
        line_start = if newline < 0 { contents.len } else { line_end + 1 };
        var cursor = 0;
        while cursor < line.len && is_git_config_whitespace(line[cursor]) { cursor += 1; }
        if cursor + 12 > line.len || !ascii_equal_ignore_case(line[cursor..cursor + 12], "excludesfile") { continue; }
        cursor += 12;
        while cursor < line.len && is_git_config_whitespace(line[cursor]) { cursor += 1; }
        if cursor >= line.len || line[cursor] != '=' { continue; }
        cursor += 1;
        while cursor < line.len && is_git_config_whitespace(line[cursor]) { cursor += 1; }
        if cursor < line.len && line[cursor] == '"' { cursor += 1; }
        while cursor < line.len && is_git_config_whitespace(line[cursor]) { cursor += 1; }
        let candidate_start = cursor;
        while cursor < line.len && !is_git_config_whitespace(line[cursor]) && !is_terminal_config_quote(line, cursor) { cursor += 1; }
        if cursor == candidate_start { continue; }
        let candidate = line[candidate_start..cursor];
        while cursor < line.len && is_git_config_whitespace(line[cursor]) { cursor += 1; }
        if cursor < line.len && line[cursor] == '"' { cursor += 1; }
        while cursor < line.len && is_git_config_whitespace(line[cursor]) { cursor += 1; }
        if cursor != line.len || !valid_utf8(candidate) { continue; }
        if home.len > 0 && candidate[0] == '~' && (candidate.len == 1 || candidate[1] == '/') {
            path.append(home);
            if candidate.len > 1 { path.append(candidate[1..]); }
        } else {
            path.append(candidate);
        }
        return path.len > 0;
    }
    return false;
}

fn read_git_excludes_config(config_path: const u8[:], home: const u8[:], excludes_path: u8[>..]&) -> bool {
    if config_path.len == 0 { return false; }
    var contents: u8[>..] = [];
    if !read_file(config_path, contents) { return false; }
    return parse_git_excludes_config(contents, home, excludes_path);
}

fn load_global_gitignore(state: SearchState&) {
    var home: u8[>..] = [];
    env("HOME", home);
    var config_path:   u8[>..] = [];
    var excludes_path: u8[>..] = [];
    if env("GIT_CONFIG_GLOBAL", config_path)
        && read_git_excludes_config(config_path, home, excludes_path) {
        load_ignore_file(".", excludes_path, IGNORE_RANK_GLOBAL_GITIGNORE, 0, true, state);
        return;
    }

    config_path = [];
    excludes_path = [];
    if home.len > 0 {
        config_path = append_child_path(home, ".gitconfig");
        if read_git_excludes_config(config_path, home, excludes_path) {
            load_ignore_file(".", excludes_path, IGNORE_RANK_GLOBAL_GITIGNORE, 0, true, state);
            return;
        }
    }

    var xdg_config_home: u8[>..] = [];
    let has_xdg_config_home = env("XDG_CONFIG_HOME", xdg_config_home) && xdg_config_home.len > 0;
    config_path = [];
    excludes_path = [];
    var xdg_git_config: u8[>..] = [];
    if has_xdg_config_home {
        xdg_git_config = append_child_path(append_child_path(xdg_config_home, "git"), "config");
    } else if home.len > 0 {
        xdg_git_config = append_child_path(append_child_path(append_child_path(home, ".config"), "git"), "config");
    }
    if read_git_excludes_config(xdg_git_config, home, excludes_path) {
        load_ignore_file(".", excludes_path, IGNORE_RANK_GLOBAL_GITIGNORE, 0, true, state);
        return;
    }

    config_path = [];
    excludes_path = [];
    var system_config: u8[>..] = [];
    if !env("GIT_CONFIG_SYSTEM", system_config) || system_config.len == 0 {
        system_config.append("/etc/gitconfig");
    }
    if read_git_excludes_config(system_config, home, excludes_path) {
        load_ignore_file(".", excludes_path, IGNORE_RANK_GLOBAL_GITIGNORE, 0, true, state);
        return;
    }

    if has_xdg_config_home {
        excludes_path = append_child_path(append_child_path(xdg_config_home, "git"), "ignore");
    } else if home.len > 0 {
        excludes_path = append_child_path(append_child_path(append_child_path(home, ".config"), "git"), "ignore");
    }
    if excludes_path.len > 0 {
        load_ignore_file(".", excludes_path, IGNORE_RANK_GLOBAL_GITIGNORE, 0, true, state);
    }
}

fn git_marker_exists_at(path: const u8[:]) -> bool {
    let marker = append_child_path(path, ".git");
    let _, exists = file_size(marker);
    return exists;
}

fn path_has_git_marker(path: const u8[:]) -> bool {
    var current: u8[>..] = [];
    if path.len > 0 && path[0] == '/' {
        current.append(path);
    } else {
        var cwd_buffer: u8[4096] = [0; 4096];
        getcwd(cwd_buffer, 4096);
        var cwd_len = 0;
        while cwd_len < cwd_buffer.len && cwd_buffer[cwd_len] != 0 { cwd_len += 1; }
        if cwd_len == 0 || cwd_len == cwd_buffer.len { return false; }
        current.append(cwd_buffer[0..cwd_len]);
        if path.len > 0 && path != "." {
            let joined = append_child_path(current, path);
            current = copy(joined);
        }
    }
    while true {
        if git_marker_exists_at(current) { return true; }
        if current == "/" { return false; }
        var slash = -1;
        for index in current.len { if current[index] == '/' { slash = index; } }
        if slash <= 0 {
            var root: u8[>..] = [];
            root.push('/');
            current = copy(root);
        } else {
            var parent: u8[>..] = [];
            for index in slash { parent.push(current[index]); }
            current = copy(parent);
        }
    }
    return false;
}

fn load_ancestor_ignore_file(
    ancestor_path: const u8[:], cwd_prefix: const u8[:], filename: const u8[:],
    type_rank:     i64, depth: i64, no_require_git: bool, state: SearchState&,
) {
    let path = append_child_path(ancestor_path, filename);
    if !file_exists(path) { return; }
    if filename == ".gitignore" && !no_require_git && !path_has_git_marker(ancestor_path) { return; }
    var contents: u8[>..] = [];
    var offset = 0;
    while true {
        var chunk: u8[>..] = [];
        let count = read_file(path, offset, CHUNK_BYTES, chunk);
        if count < 0 {
            report_io_error(str("cannot read ignore file ", path));
            state.HadError = true;
            return;
        }
        if count == 0 { break; }
        contents.append(chunk);
        offset += count;
    }
    var start = 0;
    while start < contents.len {
        let relative_newline = find(contents[start..], "\n");
        let end = if relative_newline < 0 { contents.len } else { start + relative_newline };
        ignore_file_line(contents[start..end], ".", type_rank, depth, state, cwd_prefix);
        if relative_newline < 0 { break; }
        start = end + 1;
    }
}

fn load_ancestor_ignores(no_require_git: bool, state: SearchState&) {
    var cwd_buffer: u8[4096] = [0; 4096];
    getcwd(cwd_buffer, 4096);
    var cwd: u8[>..] = [];
    var cwd_at = 0;
    while cwd_at < cwd_buffer.len && cwd_buffer[cwd_at] != 0 {
        cwd.push(cwd_buffer[cwd_at]);
        cwd_at += 1;
    }
    if cwd_at == 0 || cwd_at == cwd_buffer.len || cwd[0] != '/' { return; }
    let cwd_end = cwd.len;

    var ancestor_path: u8[>..] = "..";
    var depth = -1;
    var cursor = cwd_end;
    var stop_parent_git_and_dot_ignores = is_dir(".git") || file_exists(".git");
    while cursor > 1 {
        var slash = -1;
        for index in cursor {
            if cwd[index] == '/' { slash = index; }
        }
        if slash < 0 || slash + 1 >= cursor { break; }
        let cwd_prefix = cwd[slash + 1..cwd_end];
        if !state.NoIgnoreFiles {
            if !stop_parent_git_and_dot_ignores && !state.NoIgnoreVCS {
                load_ancestor_ignore_file(ancestor_path, cwd_prefix, ".gitignore", IGNORE_RANK_GITIGNORE, depth, no_require_git, state);
            }
            if !stop_parent_git_and_dot_ignores && !state.NoIgnoreDot {
                load_ancestor_ignore_file(ancestor_path, cwd_prefix, ".ignore", IGNORE_RANK_IGNORE, depth, no_require_git, state);
            }
            if !state.NoIgnoreDot {
                load_ancestor_ignore_file(ancestor_path, cwd_prefix, ".rgignore", IGNORE_RANK_RGIGNORE, depth, no_require_git, state);
            }
        }
        if !stop_parent_git_and_dot_ignores {
            let git_marker = append_child_path(ancestor_path, ".git");
            if is_dir(git_marker) || file_exists(git_marker) { stop_parent_git_and_dot_ignores = true; }
        }
        cursor = slash;
        var next_ancestor_path: u8[>..] = [];
        next_ancestor_path.append(ancestor_path);
        next_ancestor_path.append("/..");
        ancestor_path = copy(next_ancestor_path);
        depth -= 1;
    }
}

fn directory_depth(path: const u8[:]) -> i64 {
    var depth = 0;
    var in_component = false;
    for index in path.len {
        if path[index] == '/' {
            if in_component { depth += 1; }
            in_component = false;
        } else {
            in_component = true;
        }
    }
    if in_component { depth += 1; }
    return depth;
}

fn read_first_line(path: const u8[:], line: u8[>..]&) -> bool {
    var contents: u8[>..] = [];
    let count = read_file(path, 0, 4096, contents);
    if count <= 0 { return false; }
    let newline = find(contents, "\n");
    let end = if newline < 0 { contents.len } else { newline };
    var first = contents[..end];
    if first.len > 0 && first[first.len - 1] == '\r' { first = first[..first.len - 1]; }
    line.append(first);
    return true;
}

fn absolute_path(path: const u8[:]) -> u8[>..] {
    var result: u8[>..] = [];
    if path.len > 0 && path[0] == '/' {
        result.append(path);
        return result;
    }
    var cwd_buffer: u8[4096] = [0; 4096];
    getcwd(cwd_buffer, 4096);
    var cwd_len = 0;
    while cwd_len < cwd_buffer.len && cwd_buffer[cwd_len] != 0 { cwd_len += 1; }
    if cwd_len == 0 || cwd_len == cwd_buffer.len {
        result.append(path);
        return result;
    }
    result.append(cwd_buffer[..cwd_len]);
    if path.len > 0 {
        if result[result.len - 1] != '/' { result.push('/'); }
        result.append(path);
    }
    return result;
}

fn resolve_git_exclude_path(repo_path: const u8[:], exclude_path: u8[>..]&) -> bool {
    let git_marker = append_child_path(repo_path, ".git");
    var common_dir: u8[>..] = [];
    if is_dir(git_marker) {
        common_dir = absolute_path(git_marker);
    } else {
        var git_marker_line: u8[>..] = [];
        if !read_first_line(git_marker, git_marker_line)
            || git_marker_line.len < 8 || git_marker_line[..8] != "gitdir: " {
            return false;
        }
        let git_dir = absolute_path(git_marker_line[8..]);
        let commondir_file = append_child_path(git_dir, "commondir");
        var commondir_line: u8[>..] = [];
        if !read_first_line(commondir_file, commondir_line) { return false; }
        if commondir_line.len > 0 && commondir_line[0] == '.' {
            common_dir = append_child_path(git_dir, commondir_line);
        } else {
            common_dir = absolute_path(commondir_line);
        }
    }
    exclude_path.append(append_child_path(common_dir, "info/exclude"));
    return true;
}

fn load_directory_ignores(path: const u8[:], no_require_git: bool, state: SearchState&) {
    if state.NoIgnoreFiles { return; }
    let depth = directory_depth(path);
    let git_marker = append_child_path(path, ".git");
    if !state.NoIgnoreVCS && !no_ignore_exclude_enabled && (is_dir(git_marker) || file_exists(git_marker)) {
        var exclude_path: u8[>..] = [];
        if resolve_git_exclude_path(path, exclude_path) {
            load_ignore_file(path, exclude_path, IGNORE_RANK_GIT_EXCLUDE, depth, no_require_git, state);
        }
    }
    if !state.NoIgnoreVCS { load_ignore_file(path, ".gitignore", IGNORE_RANK_GITIGNORE, depth, no_require_git, state); }
    if !state.NoIgnoreDot {
        load_ignore_file(path, ".ignore", IGNORE_RANK_IGNORE, depth, no_require_git, state);
        load_ignore_file(path, ".rgignore", IGNORE_RANK_RGIGNORE, depth, no_require_git, state);
    }
}

fn load_parent_ignores(path: const u8[:], no_require_git: bool, state: SearchState&) {
    if path == "." || path == "-" { return; }
    if path.len == 0 || path[0] != '/' { load_directory_ignores(".", no_require_git, state); }
    for slash in path.len {
        if path[slash] != '/' { continue; }
        if slash == 0 {
            load_directory_ignores("/", no_require_git, state);
        } else {
            let parent = path[..slash];
            if is_dir(parent) { load_directory_ignores(parent, no_require_git, state); }
        }
    }
}

fn ignored_path(path: const u8[:], is_directory: bool, state: const SearchState&) -> bool, bool {
    var found = false;
    var include = false;
    var best_type = -1;
    var best_depth = -1;
    var best_sequence = -1;
    for index in state.IgnoreRules.len {
        let rule = state.IgnoreRules[index];
        if !ignore_rule_matches(rule, path, is_directory, state.IgnoreText) { continue; }
        let more_precedent = rule.TypeRank > best_type
            || (rule.TypeRank == best_type && rule.Depth > best_depth)
            || (rule.TypeRank == best_type && rule.Depth == best_depth && rule.Sequence > best_sequence);
        if more_precedent {
            found = true;
            include = rule.Include;
            best_type = rule.TypeRank;
            best_depth = rule.Depth;
            best_sequence = rule.Sequence;
        }
    }
    return found, include;
}

fn path_is_hidden(path: const u8[:]) -> bool {
    let clean_path = strip_dot_slash(path);
    for index in clean_path.len {
        if clean_path[index] != '.' || (index > 0 && clean_path[index - 1] != '/') { continue; }
        let single_dot = index + 1 == clean_path.len || clean_path[index + 1] == '/';
        let parent_dot = index + 1 < clean_path.len && clean_path[index + 1] == '.'
            && (index + 2 == clean_path.len || clean_path[index + 2] == '/');
        if !single_dot && !parent_dot { return true; }
    }
    return false;
}

fn path_is_allowed(path: const u8[:], is_directory: bool, options: const SearchOptions&, state: const SearchState&) -> bool {
    if !file_type_allowed(path, is_directory, options) { return false; }
    let glob_allowed, glob_matched = command_glob_decision(path, is_directory, options);
    if !glob_allowed { return false; }
    if glob_matched { return true; }
    var ignore_whitelisted = false;
    if !options.NoIgnore {
        let ignore_matched, whitelisted = ignored_path(path, is_directory, state);
        ignore_whitelisted = whitelisted;
        if ignore_matched && !ignore_whitelisted { return false; }
    }
    if !options.Hidden && path_is_hidden(path) && !ignore_whitelisted { return false; }
    return true;
}

fn hex_digit(byte: u8) -> i64 {
    if byte >= '0' && byte <= '9' { return byte - '0'; }
    if byte >= 'a' && byte <= 'f' { return byte - 'a' + 10; }
    if byte >= 'A' && byte <= 'F' { return byte - 'A' + 10; }
    return -1;
}

fn decode_path_separator(value: const u8[:]) -> u8[>..] {
    var decoded: u8[>..] = [];
    var index = 0;
    while index < value.len {
        if value[index] == '\\' && index + 1 < value.len {
            let escaped = value[index + 1];
            if escaped == '0' { decoded.push(0); index += 2; continue; }
            if escaped == 'n' { decoded.push('\n'); index += 2; continue; }
            if escaped == 'r' { decoded.push('\r'); index += 2; continue; }
            if escaped == 't' { decoded.push('\t'); index += 2; continue; }
            if escaped == 'a' { decoded.push(7); index += 2; continue; }
            if escaped == 'b' { decoded.push(8); index += 2; continue; }
            if escaped == 'f' { decoded.push(12); index += 2; continue; }
            if escaped == 'v' { decoded.push(11); index += 2; continue; }
            if escaped == '\\' { decoded.push('\\'); index += 2; continue; }
            if escaped == 'x' && index + 3 < value.len {
                let high = hex_digit(value[index + 2]);
                let low = hex_digit(value[index + 3]);
                if high >= 0 && low >= 0 {
                    decoded.push((high * 16 + low) as u8);
                    index += 4;
                    continue;
                }
            }
        }
        decoded.push(value[index]);
        index += 1;
    }
    return decoded;
}

fn set_path_separator(value: const u8[:], options: SearchOptions&) -> bool {
    let separator = decode_path_separator(value);
    if separator.len > 1 {
        var message: u8[>..] = [];
        message.append("path separator must be exactly one byte, got ");
        format_int(message, separator.len);
        report_error(message);
        return false;
    }
    options.PathSeparatorSet = separator.len == 1;
    if options.PathSeparatorSet { options.PathSeparator = separator[0]; }
    return true;
}

fn parse_context_count(value: const u8[:], option_name: const u8[:]) -> i64, bool {
    let count, valid = parse_int(value);
    if !valid || count < 0 {
        report_error(str(option_name, " requires a non-negative integer"));
        return 0, false;
    }
    return count, true;
}

fn set_before_context(options: SearchOptions&, count: i64) {
    options.Passthru = false;
    options.BeforeContext = count;
    options.BeforeContextSet = true;
}

fn set_after_context(options: SearchOptions&, count: i64) {
    options.Passthru = false;
    options.AfterContext = count;
    options.AfterContextSet = true;
}

fn set_both_context(options: SearchOptions&, count: i64) {
    options.Passthru = false;
    if !options.BeforeContextSet { options.BeforeContext = count; }
    if !options.AfterContextSet { options.AfterContext = count; }
}

fn set_passthru(options: SearchOptions&) {
    options.Passthru = true;
    options.BeforeContext = 0;
    options.AfterContext = 0;
    options.BeforeContextSet = false;
    options.AfterContextSet = false;
}

fn pattern_has_non_ascii(pattern: const u8[:]) -> bool {
    for byte in pattern { if byte >= 128 { return true; } }
    return false;
}

fn smart_case_ignore_case(pattern: const u8[:]) -> bool {
    // Goose's regex engine currently folds ASCII only and has no Unicode
    // property support. Keep non-ASCII patterns sensitive instead of
    // guessing whether a Unicode scalar is uppercase.
    if pattern_has_non_ascii(pattern) { return false; }
    var has_literal = false;
    var in_class = false;
    var index = 0;
    while index < pattern.len {
        let byte = pattern[index];
        if byte == '\\' {
            index += 1;
            if index >= pattern.len { break; }
            let escaped = pattern[index];
            if escaped == 'Q' {
                index += 1;
                while index < pattern.len {
                    if pattern[index] == '\\' && index + 1 < pattern.len && pattern[index + 1] == 'E' {
                        index += 2;
                        break;
                    }
                    let quoted = pattern[index];
                    if quoted >= 'A' && quoted <= 'Z' { return false; }
                    has_literal = true;
                    index += 1;
                }
                continue;
            }
            if (escaped == 'p' || escaped == 'P') && index + 1 < pattern.len && pattern[index + 1] == '{' {
                index += 2;
                while index < pattern.len && pattern[index] != '}' { index += 1; }
                if index < pattern.len { index += 1; }
                continue;
            }
            if escaped >= 128 {
                has_literal = true;
                index += 1;
                continue;
            }
            if (escaped >= 'a' && escaped <= 'z') || (escaped >= 'A' && escaped <= 'Z') || (escaped >= '0' && escaped <= '9') {
                // Regex classes, assertions, and character escapes are not literal letters.
            } else {
                has_literal = true;
            }
            index += 1;
            continue;
        }
        if byte >= 128 {
            has_literal = true;
            index += 1;
            continue;
        }
        if in_class {
            if byte == ']' { in_class = false; }
            else if byte != '^' && byte != '-' {
                if byte >= 'A' && byte <= 'Z' { return false; }
                has_literal = true;
            }
        } else if byte == '[' {
            in_class = true;
        } else if byte == '.' || byte == '^' || byte == '$' || byte == '*' || byte == '+'
            || byte == '?' || byte == '(' || byte == ')' || byte == '{' || byte == '}' || byte == '|' {
            // Regex syntax does not count as a literal for smart case.
        } else {
            if byte >= 'A' && byte <= 'Z' { return false; }
            has_literal = true;
        }
        index += 1;
    }
    return has_literal;
}

fn parse_dfa_size_limit(value: const u8[:]) -> u64, bool, bool {
    if value.len == 0 { return 0, false, false; }
    var number_text = value;
    var multiplier: u64 = 1;
    let suffix = value[value.len - 1];
    if suffix == 'K' {
        number_text = value[..value.len - 1];
        multiplier = 1024;
    } else if suffix == 'M' {
        number_text = value[..value.len - 1];
        multiplier = 1048576;
    } else if suffix == 'G' {
        number_text = value[..value.len - 1];
        multiplier = 1073741824;
    }
    let number, valid = parse_uint(number_text, 10);
    if !valid { return 0, false, false; }
    if number > 18446744073709551615 / multiplier { return 0, false, false; }
    let size = number * multiplier;
    // _SC_LONG_BIT is 106 on the Linux libc targets used by our builds.
    if sysconf(106) == 32 && size > 4294967295 { return 0, false, true; }
    return size, true, false;
}

fn parse_max_filesize(value: const u8[:]) -> u64, i64 {
    if value.len == 0 { return 0, 1; }
    var number_text = value;
    var multiplier: u64 = 1;
    let suffix = value[value.len - 1];
    if suffix == 'K' {
        number_text = value[..value.len - 1];
        multiplier = 1024;
    } else if suffix == 'M' {
        number_text = value[..value.len - 1];
        multiplier = 1048576;
    } else if suffix == 'G' {
        number_text = value[..value.len - 1];
        multiplier = 1073741824;
    }
    if number_text.len == 0 { return 0, 1; }
    for index in number_text.len {
        if number_text[index] < '0' || number_text[index] > '9' { return 0, 1; }
    }
    let number, valid = parse_uint(number_text, 10);
    if !valid { return 0, 2; }
    if number > 18446744073709551615 / multiplier { return 0, 3; }
    return number * multiplier, 0;
}

fn set_max_filesize(value: const u8[:], options: SearchOptions&) -> bool {
    let size, error_kind = parse_max_filesize(value);
    if error_kind == 1 {
        report_error(str("error parsing flag --max-filesize: invalid size: invalid format for size '", value, "'"));
        return false;
    }
    if error_kind == 2 {
        report_error(str("error parsing flag --max-filesize: invalid size: invalid integer found in size '", value,
            "': number too large to fit in target type"));
        return false;
    }
    if error_kind == 3 {
        report_error(str("error parsing flag --max-filesize: invalid size: size too big in '", value, "'"));
        return false;
    }
    options.MaxFilesize = size;
    options.MaxFilesizeSet = true;
    return true;
}

fn parse_attached_context_count(argument: const u8[:], option_name: const u8[:]) -> i64, bool {
    var value = argument[2..];
    if value.len > 0 && value[0] == '=' { value = value[1..]; }
    return parse_context_count(value, option_name);
}

fn append_input_path(
    path:        const u8[:], path_data: u8[>..]&, paths: PathRef[>..]&, stdin_consumed: bool&,
    source_flag: const u8[:],
) -> bool {
    if path == "-" {
        if stdin_consumed {
            report_error(str("error: attempted to read stdin from ", source_flag, ": stdin has already been consumed"));
            return false;
        }
        stdin_consumed = true;
    }
    let start = path_data.len;
    path_data.append(path);
    path_data.push(0);
    paths.push(PathRef { Start: start, Length: path.len });
    return true;
}

fn append_input_list(
    source:          const u8[:], kind: i64, source_flag: const u8[:],
    path_data:       u8[>..]&, paths: PathRef[>..]&, stdin_consumed: bool&,
    input_had_error: bool&,
) -> bool {
    var contents: u8[>..] = [];
    if source == "-" {
        if stdin_consumed {
            report_error(str("error: attempted to read ", source_flag, " from stdin: stdin has already been consumed"));
            return false;
        }
        stdin_consumed = true;
        read_stdin(contents);
    } else if !read_file(source, contents) {
        report_io_error(str(source_flag, ": cannot read ", source));
        input_had_error = true;
        return true;
    }
    if kind == 1 && find(contents, "\x00") >= 0 {
        report_error(str(source_flag, ": input contains a NUL byte; use --in0 instead"));
        input_had_error = true;
        return true;
    }
    let delimiter = if kind == 2 { "\x00" } else { "\n" };
    var start = 0;
    while start < contents.len {
        let relative_end = find(contents[start..], delimiter);
        let end = if relative_end < 0 { contents.len } else { start + relative_end };
        var path = contents[start..end];
        if kind == 1 && path.len > 0 && path[path.len - 1] == '\r' { path = path[..path.len - 1]; }
        if !append_input_path(path, path_data, paths, stdin_consumed, source_flag) { return false; }
        if relative_end < 0 { break; }
        start = end + 1;
    }
    return true;
}

fn append_pattern(pattern: const u8[:], pattern_data: u8[>..]&, patterns: PatternRef[>..]&) {
    let start = pattern_data.len;
    pattern_data.append(pattern);
    pattern_data.push(0);
    patterns.push(PatternRef { Start: start, Length: pattern.len });
}

fn append_pattern_file(
    source:         const u8[:], pattern_data: u8[>..]&, patterns: PatternRef[>..]&,
    stdin_consumed: bool&,
) -> bool {
    var contents: u8[>..] = [];
    if source == "-" {
        if stdin_consumed {
            report_error("error: attempted to read pattern file from stdin: stdin has already been consumed");
            return false;
        }
        stdin_consumed = true;
        read_stdin(contents);
    } else if !read_file(source, contents) {
        report_io_error(str("cannot read pattern file ", source));
        return false;
    }
    var start = 0;
    while start < contents.len {
        let relative_end = find(contents[start..], "\n");
        let end = if relative_end < 0 { contents.len } else { start + relative_end };
        var pattern = contents[start..end];
        if pattern.len > 0 && pattern[pattern.len - 1] == '\r' { pattern = pattern[..pattern.len - 1]; }
        append_pattern(pattern, pattern_data, patterns);
        if relative_end < 0 { break; }
        start = end + 1;
    }
    return true;
}

fn append_fixed_pattern_as_regex(output: u8[>..]&, pattern: const u8[:]) {
    for byte in pattern {
        if byte == '.' || byte == '^' || byte == '$' || byte == '*' || byte == '+' || byte == '?'
            || byte == '(' || byte == ')' || byte == '[' || byte == ']' || byte == '{' || byte == '}'
            || byte == '|' || byte == '\\' {
            output.push('\\');
        }
        output.push(byte);
    }
}

fn append_pattern_set(
    pattern_data: const u8[:], patterns: const PatternRef[:], fixed_strings: bool,
    expression:   u8[>..]&,
) {
    expression.append("(?:");
    for pattern_index in patterns.len {
        if pattern_index > 0 { expression.push('|'); }
        let reference = patterns[pattern_index];
        let pattern = pattern_data[reference.Start..reference.Start + reference.Length];
        expression.append("(?:");
        if fixed_strings { append_fixed_pattern_as_regex(expression, pattern); }
        else { append_regex_pattern(expression, pattern); }
        expression.push(')');
    }
    expression.push(')');
}

fn is_config_whitespace(byte: u8) -> bool {
    return byte == ' ' || byte == '\t' || byte == '\r' || byte == 0x0b || byte == 0x0c;
}

fn append_config_arguments(contents: const u8[:], argv: const u8[:][>..]&) {
    var start = 0;
    while start < contents.len {
        let relative_end = find(contents[start..], "\n");
        let end = if relative_end < 0 { contents.len } else { start + relative_end };
        var line = contents[start..end];
        while line.len > 0 && is_config_whitespace(line[0]) { line = line[1..]; }
        while line.len > 0 && is_config_whitespace(line[line.len - 1]) { line = line[..line.len - 1]; }
        if line.len > 0 && line[0] != '#' { argv.push(line); }
        if relative_end < 0 { break; }
        start = end + 1;
    }
}

fn option_takes_separate_value(argument: const u8[:]) -> bool {
    return argument == "--encoding" || argument == "-E" || argument == "--path-separator"
        || argument == "--sort" || argument == "--sortr" || argument == "--color" || argument == "--colors"
        || argument == "--type-add" || argument == "--type-clear" || argument == "-t" || argument == "--type"
        || argument == "-T" || argument == "--type-not" || argument == "--iglob" || argument == "-iglob"
        || argument == "-G" || argument == "--glob-not" || argument == "-g" || argument == "--glob"
        || argument == "-A" || argument == "--after-context" || argument == "-B" || argument == "--before-context"
        || argument == "-C" || argument == "--context" || argument == "--context-separator"
        || argument == "--dfa-size-limit" || argument == "--field-match-separator" || argument == "--field-context-separator"
        || argument == "--max-bytes" || argument == "--max-filesize" || argument == "-m" || argument == "--max-count"
        || argument == "-r" || argument == "--replace" || argument == "-M" || argument == "--max-columns"
        || argument == "-d" || argument == "--max-depth" || argument == "--maxdepth" || argument == "-j" || argument == "--threads"
        || argument == "--ignore-file" || argument == "--in" || argument == "--in0" || argument == "-f" || argument == "--file"
        || argument == "-Ff" || argument == "-vf" || argument == "-e" || argument == "--regexp";
}

fn cli_disables_config(cli_argv: u8[:][>..]&) -> bool {
    var index = 1;
    while index < cli_argv.len {
        let argument = cli_argv[index];
        if argument == "--" { break; }
        if option_takes_separate_value(argument) { index += 2; continue; }
        if argument == "--no-config" || argument == "--help" || argument == "-h" || argument == "--version" {
            return true;
        }
        index += 1;
    }
    return false;
}

fn main() {
    let process_started_ns = monotonic_ns();
    let cli_argv = args();
    var argv: const u8[:][>..] = [];
    if cli_argv.len > 0 { argv.push(cli_argv[0]); }
    var config_contents: u8[>..] = [];
    var config_path:     u8[>..] = [];
    let skip_config = cli_disables_config(cli_argv);
    if !skip_config && env("RIPGREP_CONFIG_PATH", config_path) && config_path.len > 0 {
        if read_file(config_path, config_contents) {
            append_config_arguments(config_contents, argv);
        } else {
            report_error(str("failed to read the file specified in RIPGREP_CONFIG_PATH: ", config_path));
        }
    }
    for argument_index in 1..cli_argv.len { argv.push(cli_argv[argument_index]); }
    var options = SearchOptions { .. };
    add_default_file_types(options);
    options.ContextSeparator.append("--");
    var paths:        const u8[:][>..] = [];
    var positionals:  const u8[:][>..] = [];
    var input_args:   InputArg[>..]    = [];
    var pattern_args: PatternArg[>..]  = [];
    var stdin_consumed = false;
    var input_had_error = false;
    var has_pattern = false;
    var after_double_dash = false;
    var index = 1;

    while index < argv.len {
        let argument = argv[index];
        if !after_double_dash && argument == "--" {
            after_double_dash = true;
            index += 1;
            continue;
        }
        if !after_double_dash && (argument == "-h" || argument == "--help") {
            usage();
            exit(0);
        }
        if !after_double_dash && argument == "--version" {
            write_stdout(str("grip/gg ", VERSION, "\n"));
            exit(0);
        } else if !after_double_dash && argument == "--no-config" {
            // Config loading was disabled before argument parsing began.
        } else if !after_double_dash && (argument == "--mmap" || argument == "--no-mmap") {
            options.Mmap = argument == "--mmap";
        } else if !after_double_dash && (argument == "-a" || argument == "--text") {
            options.Text = true;
            options.BinarySearchAndSuppress = false;
        } else if !after_double_dash && argument == "--binary" {
            options.Text = false;
            options.BinarySearchAndSuppress = true;
        } else if !after_double_dash && argument == "--no-encoding" {
            options.EncodingMode = ENCODING_AUTO;
        } else if !after_double_dash && (argument == "--encoding" || argument == "-E") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires an encoding")); exit(2); }
            if !set_encoding_mode(argv[index], options) { exit(2); }
        } else if !after_double_dash && argument.len >= 11 && argument[..11] == "--encoding=" {
            if !set_encoding_mode(argument[11..], options) { exit(2); }
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-E" {
            if !set_encoding_mode(argument[2..], options) { exit(2); }
        } else if !after_double_dash && argument == "--path-separator" {
            index += 1;
            if index >= argv.len {
                report_error("--path-separator requires a value");
                exit(2);
            }
            if !set_path_separator(argv[index], options) { exit(2); }
        } else if !after_double_dash && argument.len >= 17 && argument[..17] == "--path-separator=" {
            if !set_path_separator(argument[17..], options) { exit(2); }
        } else if !after_double_dash && argument == "--sort-files" {
            if !set_path_sort("path", false, options) { exit(2); }
        } else if !after_double_dash && (argument == "--sort" || argument == "--sortr") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a sort type")); exit(2); }
            if !set_path_sort(argv[index], argument == "--sortr", options) { exit(2); }
        } else if !after_double_dash && argument.len >= 7 && argument[..7] == "--sort=" {
            if !set_path_sort(argument[7..], false, options) { exit(2); }
        } else if !after_double_dash && argument.len >= 8 && argument[..8] == "--sortr=" {
            if !set_path_sort(argument[8..], true, options) { exit(2); }
        } else if !after_double_dash && (argument == "-F" || argument == "--fixed-strings") {
            options.FixedStrings = true;
        } else if !after_double_dash && (argument == "-i" || argument == "--ignore-case") {
            options.IgnoreCase = true;
            options.SmartCase = false;
        } else if !after_double_dash && (argument == "-S" || argument == "--smart-case") {
            options.IgnoreCase = false;
            options.SmartCase = true;
        } else if !after_double_dash && (argument == "-s" || argument == "--case-sensitive") {
            options.IgnoreCase = false;
            options.SmartCase = false;
        } else if !after_double_dash && argument == "--no-unicode" {
            // The regex engine is byte-oriented and uses ASCII classes already.
        } else if !after_double_dash && (argument == "-n" || argument == "--line-number") {
            options.LineNumber = true;
        } else if !after_double_dash && (argument == "-b" || argument == "--byte-offset") {
            options.ByteOffset = true;
        } else if !after_double_dash && (argument == "-N" || argument == "--no-line-number") {
            options.LineNumber = false;
        } else if !after_double_dash && argument == "--column" {
            options.Column = true;
            options.LineNumber = true;
        } else if !after_double_dash && argument == "--no-column" {
            options.Column = false;
        } else if !after_double_dash && argument == "--vimgrep" {
            options.Vimgrep = true;
            options.Column = true;
            options.LineNumber = true;
        } else if !after_double_dash && (argument == "-q" || argument == "--quiet") {
            options.Quiet = true;
        } else if !after_double_dash && (
            argument == "--no-messages" || argument == "--messages"
        ) {
            no_messages_enabled = argument == "--no-messages";
        } else if !after_double_dash && argument == "--color" {
            index += 1;
            if index >= argv.len { report_error("--color requires a mode"); exit(2); }
            if !set_color_mode(argv[index], options) { exit(2); }
        } else if !after_double_dash && argument.len >= 8 && argument[..8] == "--color=" {
            if !set_color_mode(argument[8..], options) { exit(2); }
        } else if !after_double_dash && argument == "--colors" {
            index += 1;
            if index >= argv.len { report_error("--colors requires a style specification"); exit(2); }
            if !set_color_spec(argv[index], options) { exit(2); }
        } else if !after_double_dash && argument.len >= 9 && argument[..9] == "--colors=" {
            if !set_color_spec(argument[9..], options) { exit(2); }
        } else if !after_double_dash && argument == "--hyperlink-format" {
            index += 1;
            if index >= argv.len { report_error("--hyperlink-format requires a format"); exit(2); }
            if !set_hyperlink_format(argv[index]) { exit(2); }
        } else if !after_double_dash && argument.len >= 19 && argument[..19] == "--hyperlink-format=" {
            if !set_hyperlink_format(argument[19..]) { exit(2); }
        } else if !after_double_dash && argument == "--json" {
            options.Json = true;
        } else if !after_double_dash && argument == "--stats" {
            options.Stats = true;
        } else if !after_double_dash && argument == "--include-zero" {
            options.IncludeZero = true;
        } else if !after_double_dash && argument == "--no-include-zero" {
            options.IncludeZero = false;
        } else if !after_double_dash && (argument == "-c" || argument == "--count") {
            options.Count = true;
        } else if !after_double_dash && argument == "--count-matches" {
            options.Count = true;
            options.CountMatches = true;
        } else if !after_double_dash && argument == "--files" {
            options.Files = true;
        } else if !after_double_dash && (argument == "-l" || argument == "--files-with-matches") {
            options.FilesWithMatches = true;
            options.FilesWithoutMatch = false;
        } else if !after_double_dash && argument == "--files-without-match" {
            options.FilesWithoutMatch = true;
            options.FilesWithMatches = false;
        } else if !after_double_dash && (argument == "-0" || argument == "--null") {
            options.Null = true;
        } else if !after_double_dash && argument == "--null-data" {
            options.NullData = true;
        } else if !after_double_dash && argument == "--crlf" {
            options.Crlf = true;
        } else if !after_double_dash && argument == "--no-crlf" {
            options.Crlf = false;
        } else if !after_double_dash && argument == "--stop-on-nonmatch" {
            options.StopOnNonmatch = true;
            options.Multiline = false;
        } else if !after_double_dash && (argument == "-U" || argument == "--multiline") {
            options.Multiline = true;
            options.StopOnNonmatch = false;
        } else if !after_double_dash && argument == "--no-multiline" {
            options.Multiline = false;
        } else if !after_double_dash && argument == "--multiline-dotall" {
            options.Multiline = true;
            options.MultilineDotall = true;
            options.StopOnNonmatch = false;
        } else if !after_double_dash && (argument == "-o" || argument == "--only-matching") {
            options.OnlyMatching = true;
        } else if !after_double_dash && argument == "-ow" {
            options.OnlyMatching = true;
            options.WordRegexp = true;
        } else if !after_double_dash && argument == "-won" {
            options.WordRegexp = true;
            options.OnlyMatching = true;
            options.LineNumber = true;
        } else if !after_double_dash && (argument == "-w" || argument == "--word-regexp") {
            options.WordRegexp = true;
        } else if !after_double_dash && (argument == "-x" || argument == "--line-regexp") {
            options.LineRegexp = true;
        } else if !after_double_dash && (argument == "-v" || argument == "--invert-match") {
            options.InvertMatch = true;
        } else if !after_double_dash && argument == "--type-list" {
            options.TypeList = true;
        } else if !after_double_dash && argument == "--type-add" {
            index += 1;
            if index >= argv.len { report_error("--type-add requires a definition"); exit(2); }
            if !add_file_type_definition(argv[index], options) { exit(2); }
        } else if !after_double_dash && argument.len >= 11 && argument[..11] == "--type-add=" {
            if !add_file_type_definition(argument[11..], options) { exit(2); }
        } else if !after_double_dash && argument == "--type-clear" {
            index += 1;
            if index >= argv.len { report_error("--type-clear requires a file type"); exit(2); }
            clear_file_type(argv[index], options);
        } else if !after_double_dash && argument.len >= 13 && argument[..13] == "--type-clear=" {
            clear_file_type(argument[13..], options);
        } else if !after_double_dash && (argument == "-t" || argument == "--type") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a file type")); exit(2); }
            if !select_file_type(argv[index], true, options) { exit(2); }
        } else if !after_double_dash && argument.len >= 7 && argument[..7] == "--type=" {
            if !select_file_type(argument[7..], true, options) { exit(2); }
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-t" {
            if !select_file_type(argument[2..], true, options) { exit(2); }
        } else if !after_double_dash && (argument == "-T" || argument == "--type-not") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a file type")); exit(2); }
            if !select_file_type(argv[index], false, options) { exit(2); }
        } else if !after_double_dash && argument.len >= 11 && argument[..11] == "--type-not=" {
            if !select_file_type(argument[11..], false, options) { exit(2); }
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-T" {
            if !select_file_type(argument[2..], false, options) { exit(2); }
        } else if !after_double_dash && argument == "--glob-case-insensitive" {
            options.GlobCaseInsensitive = true;
        } else if !after_double_dash && (argument == "--iglob" || argument == "-iglob") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a glob")); exit(2); }
            if !add_command_glob(argv[index], true, true, options) { exit(2); }
        } else if !after_double_dash && argument.len >= 8 && argument[..8] == "--iglob=" {
            if !add_command_glob(argument[8..], true, true, options) { exit(2); }
        } else if !after_double_dash && argument.len > 6 && argument[..6] == "-iglob" {
            var value = argument[6..];
            if value[0] == '=' { value = value[1..]; }
            if !add_command_glob(value, true, true, options) { exit(2); }
        } else if !after_double_dash && (argument == "-G" || argument == "--glob-not") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a glob")); exit(2); }
            if !add_command_glob(argv[index], false, false, options) { exit(2); }
        } else if !after_double_dash && argument.len >= 11 && argument[..11] == "--glob-not=" {
            if !add_command_glob(argument[11..], false, false, options) { exit(2); }
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-G" {
            var value = argument[2..];
            if value[0] == '=' { value = value[1..]; }
            if !add_command_glob(value, false, false, options) { exit(2); }
        } else if !after_double_dash && (argument == "-g" || argument == "--glob") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a glob")); exit(2); }
            if !add_command_glob(argv[index], true, false, options) { exit(2); }
        } else if !after_double_dash && argument.len >= 7 && argument[..7] == "--glob=" {
            if !add_command_glob(argument[7..], true, false, options) { exit(2); }
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-g" {
            var value = argument[2..];
            if value[0] == '=' { value = value[1..]; }
            if !add_command_glob(value, true, false, options) { exit(2); }
        } else if !after_double_dash && argument == "--passthru" {
            set_passthru(options);
        } else if !after_double_dash && (argument == "-A" || argument == "--after-context") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a line count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            set_after_context(options, count);
        } else if !after_double_dash && (argument == "-B" || argument == "--before-context") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a line count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            set_before_context(options, count);
        } else if !after_double_dash && (argument == "-C" || argument == "--context") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a line count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            set_both_context(options, count);
        } else if !after_double_dash && argument == "--context-separator" {
            index += 1;
            if index >= argv.len { report_error("--context-separator requires text"); exit(2); }
            options.ContextSeparator = [];
            options.ContextSeparator.append(argv[index]);
            options.ContextSeparatorEnabled = true;
        } else if !after_double_dash && argument.len >= 20 && argument[..20] == "--context-separator=" {
            options.ContextSeparator = [];
            options.ContextSeparator.append(argument[20..]);
            options.ContextSeparatorEnabled = true;
        } else if !after_double_dash && argument == "--no-context-separator" {
            options.ContextSeparatorEnabled = false;
        } else if !after_double_dash && argument == "--dfa-size-limit" {
            index += 1;
            if index >= argv.len { report_error("--dfa-size-limit requires a size"); exit(2); }
            let _, valid, too_big = parse_dfa_size_limit(argv[index]);
            if !valid {
                if too_big { report_error("size is too big"); }
                else { report_error("--dfa-size-limit requires a valid size"); }
                exit(2);
            }
        } else if !after_double_dash && argument.len >= 17 && argument[..17] == "--dfa-size-limit=" {
            let _, valid, too_big = parse_dfa_size_limit(argument[17..]);
            if !valid {
                if too_big { report_error("size is too big"); }
                else { report_error("--dfa-size-limit requires a valid size"); }
                exit(2);
            }
        } else if !after_double_dash && argument == "--field-match-separator" {
            index += 1;
            if index >= argv.len { report_error("--field-match-separator requires text"); exit(2); }
            options.FieldMatchSeparator = decode_path_separator(argv[index]);
            options.FieldMatchSeparatorSet = true;
        } else if !after_double_dash && argument.len >= 24 && argument[..24] == "--field-match-separator=" {
            options.FieldMatchSeparator = decode_path_separator(argument[24..]);
            options.FieldMatchSeparatorSet = true;
        } else if !after_double_dash && argument == "--field-context-separator" {
            index += 1;
            if index >= argv.len { report_error("--field-context-separator requires text"); exit(2); }
            options.FieldContextSeparator = decode_path_separator(argv[index]);
            options.FieldContextSeparatorSet = true;
        } else if !after_double_dash && argument.len >= 26 && argument[..26] == "--field-context-separator=" {
            options.FieldContextSeparator = decode_path_separator(argument[26..]);
            options.FieldContextSeparatorSet = true;
        } else if !after_double_dash && argument == "--max-bytes" {
            index += 1;
            if index >= argv.len { report_error("--max-bytes requires a byte limit"); exit(2); }
            let limit, valid = parse_context_count(argv[index], "--max-bytes");
            if !valid { exit(2); }
            options.MaxBytes = limit;
        } else if !after_double_dash && argument.len >= 12 && argument[..12] == "--max-bytes=" {
            let limit, valid = parse_context_count(argument[12..], "--max-bytes");
            if !valid { exit(2); }
            options.MaxBytes = limit;
        } else if !after_double_dash && argument == "--max-filesize" {
            index += 1;
            if index >= argv.len { report_error("--max-filesize requires a size"); exit(2); }
            if !set_max_filesize(argv[index], options) { exit(2); }
        } else if !after_double_dash && argument.len >= 15 && argument[..15] == "--max-filesize=" {
            if !set_max_filesize(argument[15..], options) { exit(2); }
        } else if !after_double_dash && (argument == "-m" || argument == "--max-count") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a match count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            options.MaxCount = count;
        } else if !after_double_dash && argument.len >= 12 && argument[..12] == "--max-count=" {
            let count, valid = parse_context_count(argument[12..], "--max-count");
            if !valid { exit(2); }
            options.MaxCount = count;
        } else if !after_double_dash && (argument == "-r" || argument == "--replace") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires replacement text")); exit(2); }
            options.Replacement = argv[index];
            options.ReplacementSet = true;
        } else if !after_double_dash && argument.len >= 10 && argument[..10] == "--replace=" {
            options.Replacement = argument[10..];
            options.ReplacementSet = true;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-r" {
            var replacement = argument[2..];
            if replacement.len > 0 && replacement[0] == '=' { replacement = replacement[1..]; }
            options.Replacement = replacement;
            options.ReplacementSet = true;
        } else if !after_double_dash && (argument == "-M" || argument == "--max-columns") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a byte limit")); exit(2); }
            let limit, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            options.MaxColumns = limit;
        } else if !after_double_dash && argument == "--max-columns-preview" {
            options.MaxColumnsPreview = true;
        } else if !after_double_dash && argument == "--no-max-columns-preview" {
            options.MaxColumnsPreview = false;
        } else if !after_double_dash && argument.len >= 14 && argument[..14] == "--max-columns=" {
            let limit, valid = parse_context_count(argument[14..], "--max-columns");
            if !valid { exit(2); }
            options.MaxColumns = limit;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-M" {
            let limit, valid = parse_attached_context_count(argument, "-M");
            if !valid { exit(2); }
            options.MaxColumns = limit;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-m" {
            let count, valid = parse_attached_context_count(argument, "-m");
            if !valid { exit(2); }
            options.MaxCount = count;
        } else if !after_double_dash && (argument == "-d" || argument == "--max-depth" || argument == "--maxdepth") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a directory depth")); exit(2); }
            let depth, valid = parse_context_count(argv[index], argument);
            if !valid { exit(2); }
            options.MaxDepth = depth;
        } else if !after_double_dash && argument.len >= 12 && argument[..12] == "--max-depth=" {
            let depth, valid = parse_context_count(argument[12..], "--max-depth");
            if !valid { exit(2); }
            options.MaxDepth = depth;
        } else if !after_double_dash && argument.len >= 11 && argument[..11] == "--maxdepth=" {
            let depth, valid = parse_context_count(argument[11..], "--maxdepth");
            if !valid { exit(2); }
            options.MaxDepth = depth;
        } else if !after_double_dash && (argument == "-j" || argument == "--threads") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a thread count")); exit(2); }
            let count, valid = parse_context_count(argv[index], argument);
            if !valid || count <= 0 {
                if valid { report_error(str(argument, " requires a positive thread count")); }
                exit(2);
            }
            options.ThreadCount = count;
            options.ThreadsSet = true;
        } else if !after_double_dash && argument.len >= 10 && argument[..10] == "--threads=" {
            let count, valid = parse_context_count(argument[10..], "--threads");
            if !valid || count <= 0 {
                if valid { report_error("--threads requires a positive thread count"); }
                exit(2);
            }
            options.ThreadCount = count;
            options.ThreadsSet = true;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-j" {
            let count, valid = parse_attached_context_count(argument, "-j");
            if !valid || count <= 0 {
                if valid { report_error("-j requires a positive thread count"); }
                exit(2);
            }
            options.ThreadCount = count;
            options.ThreadsSet = true;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-A" {
            let count, valid = parse_attached_context_count(argument, "-A");
            if !valid { exit(2); }
            set_after_context(options, count);
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-B" {
            let count, valid = parse_attached_context_count(argument, "-B");
            if !valid { exit(2); }
            set_before_context(options, count);
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-C" {
            let count, valid = parse_attached_context_count(argument, "-C");
            if !valid { exit(2); }
            set_both_context(options, count);
        } else if !after_double_dash && argument.len >= 16 && argument[..16] == "--after-context=" {
            let count, valid = parse_context_count(argument[16..], "--after-context");
            if !valid { exit(2); }
            set_after_context(options, count);
        } else if !after_double_dash && argument.len >= 17 && argument[..17] == "--before-context=" {
            let count, valid = parse_context_count(argument[17..], "--before-context");
            if !valid { exit(2); }
            set_before_context(options, count);
        } else if !after_double_dash && argument.len >= 10 && argument[..10] == "--context=" {
            let count, valid = parse_context_count(argument[10..], "--context");
            if !valid { exit(2); }
            set_both_context(options, count);
        } else if !after_double_dash && argument == "--hidden" {
            options.Hidden = true;
        } else if !after_double_dash && (argument == "-z" || argument == "--search-zip") {
            options.SearchZip = true;
        } else if !after_double_dash && argument == "--no-search-zip" {
            options.SearchZip = false;
        } else if !after_double_dash && argument == "--pre" {
            index += 1;
            if index >= argv.len { report_error("--pre requires a command"); exit(2); }
            set_preprocessor(argv[index], options);
        } else if !after_double_dash && argument.len >= 6 && argument[..6] == "--pre=" {
            set_preprocessor(argument[6..], options);
        } else if !after_double_dash && argument == "--no-pre" {
            set_preprocessor("", options);
        } else if !after_double_dash && argument == "--pre-glob" {
            index += 1;
            if index >= argv.len { report_error("--pre-glob requires a glob"); exit(2); }
            if !add_pre_glob(argv[index], options) { exit(2); }
        } else if !after_double_dash && argument.len >= 11 && argument[..11] == "--pre-glob=" {
            if !add_pre_glob(argument[11..], options) { exit(2); }
        } else if !after_double_dash && (argument == "-L" || argument == "--follow") {
            options.FollowSymlinks = true;
        } else if !after_double_dash && argument == "--no-follow" {
            options.FollowSymlinks = false;
        } else if !after_double_dash && argument == "--no-ignore" {
            options.NoIgnore = true;
            options.NoIgnoreVCS = true;
            options.NoIgnoreDot = true;
            no_ignore_exclude_enabled = true;
        } else if !after_double_dash && argument == "--no-ignore-vcs" {
            options.NoIgnoreVCS = true;
        } else if !after_double_dash && argument == "--no-ignore-dot" {
            options.NoIgnoreDot = true;
        } else if !after_double_dash && argument == "--ignore-file-case-insensitive" {
            options.IgnoreCaseInsensitive = true;
        } else if !after_double_dash && argument == "--no-ignore-file-case-insensitive" {
            options.IgnoreCaseInsensitive = false;
        } else if !after_double_dash && argument == "--no-ignore-parent" {
            options.NoIgnoreParent = true;
        } else if !after_double_dash && argument == "--ignore-parent" {
            options.NoIgnoreParent = false;
        } else if !after_double_dash && (
            (argument.len == 19 && argument == "--no-ignore-exclude")
            || (argument.len == 16 && argument == "--ignore-exclude")
        ) {
            no_ignore_exclude_enabled = argument.len == 19;
        } else if !after_double_dash && (
            (argument.len == 16 && argument == "--no-require-git")
            || (argument.len == 13 && argument == "--require-git")
        ) {
            no_require_git_enabled = argument.len == 16;
        } else if !after_double_dash && argument == "--ignore-file" {
            index += 1;
            if index >= argv.len { report_error("--ignore-file requires a path"); exit(2); }
            options.IgnoreFiles.push(argv[index]);
        } else if !after_double_dash && argument.len >= 14 && argument[..14] == "--ignore-file=" {
            options.IgnoreFiles.push(argument[14..]);
        } else if !after_double_dash && (argument == "--in" || argument == "--in0") {
            let kind = if argument == "--in0" { 2 } else { 1 };
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a path")); exit(2); }
            input_args.push(InputArg { Kind: kind, Position: -1, Value: argv[index] });
        } else if !after_double_dash && argument.len >= 5 && argument[..5] == "--in=" {
            input_args.push(InputArg { Kind: 1, Position: -1, Value: argument[5..] });
        } else if !after_double_dash && argument.len >= 6 && argument[..6] == "--in0=" {
            input_args.push(InputArg { Kind: 2, Position: -1, Value: argument[6..] });
        } else if !after_double_dash && (argument == "-f" || argument == "--file") {
            index += 1;
            if index >= argv.len { report_error(str(argument, " requires a path")); exit(2); }
            pattern_args.push(PatternArg { Kind: 1, Value: argv[index] });
            has_pattern = true;
        } else if !after_double_dash && argument.len >= 7 && argument[..7] == "--file=" {
            pattern_args.push(PatternArg { Kind: 1, Value: argument[7..] });
            has_pattern = true;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-f" {
            pattern_args.push(PatternArg { Kind: 1, Value: argument[2..] });
            has_pattern = true;
        } else if !after_double_dash && argument == "-Ff" {
            options.FixedStrings = true;
            index += 1;
            if index >= argv.len { report_error("-Ff requires a pattern file path"); exit(2); }
            pattern_args.push(PatternArg { Kind: 1, Value: argv[index] });
            has_pattern = true;
        } else if !after_double_dash && argument.len > 3 && argument[..3] == "-Ff" {
            options.FixedStrings = true;
            pattern_args.push(PatternArg { Kind: 1, Value: argument[3..] });
            has_pattern = true;
        } else if !after_double_dash && argument == "-vf" {
            options.InvertMatch = true;
            index += 1;
            if index >= argv.len { report_error("-vf requires a pattern file path"); exit(2); }
            pattern_args.push(PatternArg { Kind: 1, Value: argv[index] });
            has_pattern = true;
        } else if !after_double_dash && argument.len > 3 && argument[..3] == "-vf" {
            options.InvertMatch = true;
            pattern_args.push(PatternArg { Kind: 1, Value: argument[3..] });
            has_pattern = true;
        } else if !after_double_dash && argument == "--no-ignore-files" {
            options.NoIgnoreFiles = true;
        } else if !after_double_dash && argument == "--ignore-files" {
            options.NoIgnoreFiles = false;
        } else if !after_double_dash && (argument == "-u" || argument == "--unrestricted") {
            options.UnrestrictedLevel += 1;
            if options.UnrestrictedLevel >= 3 { options.Text = false; options.BinarySearchAndSuppress = true; }
        } else if !after_double_dash && argument == "-uu" {
            options.UnrestrictedLevel += 2;
            if options.UnrestrictedLevel >= 3 { options.Text = false; options.BinarySearchAndSuppress = true; }
        } else if !after_double_dash && argument == "-uuu" {
            options.UnrestrictedLevel += 3;
            options.Text = false;
            options.BinarySearchAndSuppress = true;
        } else if !after_double_dash && argument == "-H" {
            options.ForceFilename = true;
            options.SuppressFilename = false;
        } else if !after_double_dash && argument == "--with-filename" {
            options.ForceFilename = true;
            options.SuppressFilename = false;
        } else if !after_double_dash && argument == "--heading" {
            options.Heading = true;
        } else if !after_double_dash && argument == "--no-heading" {
            options.Heading = false;
        } else if !after_double_dash && argument == "--trim" {
            options.Trim = true;
        } else if !after_double_dash && argument == "--no-trim" {
            options.Trim = false;
        } else if !after_double_dash && argument == "--no-filename" {
            options.SuppressFilename = true;
        } else if !after_double_dash && (argument == "-e" || argument == "--regexp") {
            index += 1;
            if index >= argv.len {
                report_error("-e requires a pattern");
                exit(2);
            }
            pattern_args.push(PatternArg { Kind: 0, Value: argv[index] });
            has_pattern = true;
        } else if !after_double_dash && argument.len >= 9 && argument[..9] == "--regexp=" {
            pattern_args.push(PatternArg { Kind: 0, Value: argument[9..] });
            has_pattern = true;
        } else if !after_double_dash && argument.len > 2 && argument[..2] == "-e" {
            pattern_args.push(PatternArg { Kind: 0, Value: argument[2..] });
            has_pattern = true;
        } else if !after_double_dash && argument.len > 1 && argument[0] == '-' {
            report_error(str("unsupported option: ", argument));
            exit(2);
        } else {
            positionals.push(argument);
            input_args.push(InputArg { Kind: 0, Position: positionals.len - 1, Value: argument });
        }
        index += 1;
    }

    if options.TypeList { print_file_types(options); exit(0); }
    if !validate_file_type_selections(options) { exit(2); }

    if !options.ThreadsSet {
        var environment_threads: u8[>..] = [];
        if env("RIPGREP_THREADS", environment_threads) {
            let count, valid = parse_context_count(environment_threads, "RIPGREP_THREADS");
            if !valid || count <= 0 {
                if valid { report_error("RIPGREP_THREADS requires a positive thread count"); }
                exit(2);
            }
            options.ThreadCount = count;
        }
    }

    if options.UnrestrictedLevel >= 1 {
        options.NoIgnoreVCS = true;
        options.NoIgnoreDot = true;
        no_ignore_exclude_enabled = true;
    }
    if options.UnrestrictedLevel >= 2 { options.Hidden = true; }

    let pattern_from_positionals = !options.Files && !has_pattern && positionals.len > 0;
    if options.Files {
        if !has_pattern { options.Pattern = ""; has_pattern = true; }
    } else if pattern_from_positionals {
        options.Pattern = positionals[0];
        has_pattern = true;
    }

    if !has_pattern {
        report_error("a pattern is required");
        usage();
        exit(2);
    }
    var pattern_data: u8[>..]         = [];
    var pattern_refs: PatternRef[>..] = [];
    if pattern_args.len > 0 {
        for pattern_arg in pattern_args {
            if pattern_arg.Kind == 0 {
                append_pattern(pattern_arg.Value, pattern_data, pattern_refs);
            } else if !append_pattern_file(pattern_arg.Value, pattern_data, pattern_refs, stdin_consumed) {
                exit(2);
            }
        }
        options.PatternSet = true;
        if pattern_refs.len == 0 {
            options.NoPatterns = true;
            options.Pattern = "";
        } else {
            append_pattern_set(pattern_data, pattern_refs, options.FixedStrings, options.PatternStorage);
            options.Pattern = options.PatternStorage;
            if options.FixedStrings { options.FixedStrings = false; }
        }
    }
    normalize_outer_word_boundaries(options);
    normalize_absolute_start_anchor(options);
    if options.ReplacementSet { collect_capture_names(options.Pattern, options.CaptureNames); }

    var path_data: u8[>..]      = [];
    var path_refs: PathRef[>..] = [];
    var has_input_list = false;
    var has_path_positional = false;
    for input in input_args {
        if input.Kind == 0 {
            if pattern_from_positionals && input.Position == 0 { continue; }
            has_path_positional = true;
            if !append_input_path(input.Value, path_data, path_refs, stdin_consumed, "path") { exit(2); }
        } else {
            has_input_list = true;
            let source_flag = if input.Kind == 2 { "--in0" } else { "--in" };
            if !append_input_list(input.Value, input.Kind, source_flag, path_data, path_refs,
                stdin_consumed, input_had_error) { exit(2); }
        }
    }
    for path_ref in path_refs {
        paths.push(path_data[path_ref.Start..path_ref.Start + path_ref.Length]);
    }
    if has_input_list && !has_path_positional && paths.len == 0 {
        report_error("when --in or --in0 are used, at least one path is required");
        input_had_error = true;
    }
    if paths.len == 0 && !has_input_list {
        if !options.Files && !stdin_consumed && stdin_is_readable() {
            paths.push("-");
        } else {
            paths.push(".");
            options.ImplicitPath = true;
        }
    }
    if options.FilesWithMatches || options.FilesWithoutMatch || options.Files { options.Count = false; }
    if options.SmartCase { options.IgnoreCase = smart_case_ignore_case(options.Pattern); }
    if options.LineRegexp {
        if !options.FixedStrings && !options.PatternSet {
            let _, _, valid_anchors = analyze_line_anchors(options.Pattern);
            if !valid_anchors {
                report_error("line anchors are supported only at outer pattern boundaries without top-level alternation");
            }
        }
        options.StartAnchor = true;
        options.EndAnchor = true;
        options.BoundaryMarker = default_boundary_marker(true, true);
    } else if !options.FixedStrings && !options.PatternSet {
        if options.Multiline && !options.AbsoluteStartAnchor && regex_pattern_has_line_anchors(options.Pattern)
            && regex_pattern_has_scoped_multiline_flag(options.Pattern) {
            options.MultilineAnchors = true;
            options.BoundaryMarker = default_boundary_marker(true, true);
        } else {
            let start_anchor, end_anchor, valid_anchors = analyze_line_anchors(options.Pattern);
            if !valid_anchors {
                report_error("line anchors are supported only at outer pattern boundaries without top-level alternation");
                exit(2);
            }
            options.StartAnchor = start_anchor || options.AbsoluteStartAnchor;
            options.EndAnchor = end_anchor;
            if options.StartAnchor || options.EndAnchor {
                options.BoundaryMarker = default_boundary_marker(options.StartAnchor, options.EndAnchor);
            }
        }
    }

    var compile_error: u8[>..] = [];
    let expression = compile_search_expression(options, compile_error);
    if compile_error.len > 0 { report_error(compile_error); exit(2); }
    if !options.Text && !options.FixedStrings && regex_pattern_contains_nul_escape(options.Pattern) {
        report_error("regex can match a NUL byte; use --text (-a) to search binary data");
        exit(2);
    }
    if options.FixedStrings {
        // Build Horspool skips once per invocation, not once per input line.
        for byte in 256 { options.SkipTable.push(options.Pattern.len); }
        for pattern_index in options.Pattern.len {
            if pattern_index + 1 >= options.Pattern.len { continue; }
            let byte = if options.IgnoreCase { lower_ascii(options.Pattern[pattern_index]) } else { options.Pattern[pattern_index] };
            options.SkipTable[byte] = options.Pattern.len - pattern_index - 1;
        }
    }

    var state = SearchState { .. };
    state.HadError = input_had_error;
    state.NoIgnoreVCS = options.NoIgnoreVCS;
    state.NoIgnoreDot = options.NoIgnoreDot;
    state.NoIgnoreFiles = options.NoIgnoreFiles;
    state.IgnoreCaseInsensitive = options.IgnoreCaseInsensitive;
    plain_stats_enabled = options.Stats && !options.Json;
    plain_stats_bytes_printed = 0;
    var output:           u8[>..]       = [];
    var pending:          u8[>..]       = [];
    var sorted_paths:     WorkPath[>..] = [];
    var sorted_path_data: u8[>..]       = [];
    var sorted_path_order = 0;
    var has_relative_root = false;
    for path_index in paths.len {
        let path = paths[path_index];
        if path != "-" && (path.len == 0 || path[0] != '/') { has_relative_root = true; }
    }
    if !options.NoIgnore && !options.NoIgnoreFiles {
        if !options.NoIgnoreVCS { load_global_gitignore(state); }
        for ignore_index in options.IgnoreFiles.len {
            load_ignore_file(".", options.IgnoreFiles[ignore_index], IGNORE_RANK_EXPLICIT, 0, no_require_git_enabled, state);
        }
    }
    if has_relative_root && !options.NoIgnore && !options.NoIgnoreFiles && !options.NoIgnoreParent {
        load_ancestor_ignores(no_require_git_enabled, state);
    }
    for path_index in paths.len {
        let path = paths[path_index];
        if !options.NoIgnore && !options.NoIgnoreFiles && !options.NoIgnoreParent {
            load_parent_ignores(path, no_require_git_enabled, state);
        }
        let show_filename = options.ForceFilename || paths.len > 1 || (path != "-" && is_dir(path));
        pending.push(if show_filename { 1 } else { 0 });
        pending.push(0);
        pending.push(0);
        pending.append(path);
        pending.push('\n');
    }
    let search_started_ns = monotonic_ns();
    var pending_index = 0;
    while pending_index < pending.len {
        var path: u8[>..] = [];
        let show_filename = pending[pending_index] != 0;
        let depth = pending[pending_index + 1] as i64;
        let implicit = pending[pending_index + 2] != 0;
        let path_start = pending_index + 3;
        let path_end_offset = find(pending[path_start..], "\n");
        if path_end_offset < 0 { report_error("internal path queue is invalid"); exit(2); }
        let path_end = path_start + path_end_offset;
        path.append(pending[path_start..path_end]);
        pending_index = path_end + 1;

        if path == "-" {
            if options.SortPaths { push_sorted_path(sorted_paths, sorted_path_data, path, show_filename, false, options.SortAccessed, sorted_path_order); }
            else { search_stdin(path, show_filename, options, expression, state, output); }
        } else if is_dir(path) {
            if depth >= MAX_DEPTH || (options.MaxDepth >= 0 && depth >= options.MaxDepth) { continue; }
            if !options.NoIgnore && !options.NoIgnoreFiles { load_directory_ignores(path, no_require_git_enabled, state); }
            var names: u8[>..] = [];
            if !list_dir(path, names) {
                report_io_error(str("cannot list ", path));
                state.HadError = true;
                continue;
            }
            var child_pending: u8[>..] = [];
            var name_start = 0;
            for name_end in names.len {
                if names[name_end] != '\n' { continue; }
                let name = names[name_start..name_end];
                name_start = name_end + 1;
                if name.len == 0 { continue; }
                let child = append_child_path(path, name);
                let child_is_symlink = path_is_symlink(child);
                if child_is_symlink && !options.FollowSymlinks { continue; }
                let child_is_directory = is_dir(child);
                let child_exists = child_is_directory || file_exists(child);
                let child_allowed = path_is_allowed(child, child_is_directory, options, state);
                if child_is_symlink && options.FollowSymlinks && !child_exists {
                    if child_allowed {
                        report_io_error(str("cannot follow broken symbolic link ", child));
                        state.HadError = true;
                    }
                    continue;
                }
                if child_exists && child_allowed {
                    child_pending.push(1);
                    child_pending.push((depth + 1) as u8);
                    child_pending.push(1);
                    child_pending.append(child);
                    child_pending.push('\n');
                }
            }
            if child_pending.len > 0 {
                var next_pending: u8[>..] = [];
                next_pending.append(child_pending);
                next_pending.append(pending[pending_index..]);
                pending = copy(next_pending);
                pending_index = 0;
            }
        } else if file_exists(path) {
            let glob_allowed, _ = command_glob_decision(path, false, options);
            if glob_allowed && file_type_allowed(path, false, options) {
                if options.SortPaths { push_sorted_path(sorted_paths, sorted_path_data, path, show_filename, implicit, options.SortAccessed, sorted_path_order); }
                else { process_file_path(path, show_filename, implicit, options, expression, state, output); }
            }
        } else {
            report_io_error(str("path does not exist: ", path));
            state.HadError = true;
        }
    }
    if options.SortPaths {
        work_paths_heap_sort(sorted_paths, sorted_path_data, options.SortAccessed, options.SortReverse);
        for path_index in sorted_paths.len {
            let entry = sorted_paths[path_index];
            let file_path = sorted_path_data[entry.PathStart..entry.PathStart + entry.PathLength];
            if file_path == "-" { search_stdin(file_path, entry.ShowFilename, options, expression, state, output); }
            else { process_file_path(file_path, entry.ShowFilename, entry.Implicit, options, expression, state, output); }
        }
    }
    if options.ImplicitPath && !options.Files && !state.SearchedAny {
        state.HadError = true;
        if !no_messages_enabled { report_nothing_searched_warning(); }
    }
    emit_json_summary(options, state, output);
    flush_output(output);
    if options.Stats && !options.Json {
        let finished_ns = monotonic_ns();
        plain_stats_enabled = false;
        print_search_stats(state, finished_ns - search_started_ns, finished_ns - process_started_ns);
    }
    if state.HadError { exit(2); }
    if state.AnyMatch { exit(0); }
    exit(1);
}
