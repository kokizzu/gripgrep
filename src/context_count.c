#include <stdint.h>
#include <string.h>

#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
#include <immintrin.h>

__attribute__((target("avx2,popcnt")))
static int64_t gripgrep_count_byte_avx2_impl(const uint8_t *text, int64_t length, uint8_t target) {
    const __m256i needle = _mm256_set1_epi8((char)target);
    int64_t count = 0;
    int64_t index = 0;
    for (; index <= length - 32; index += 32) {
        const __m256i bytes = _mm256_loadu_si256((const __m256i *)(text + index));
        const unsigned matches = (unsigned)_mm256_movemask_epi8(_mm256_cmpeq_epi8(bytes, needle));
        count += __builtin_popcount(matches);
    }
    for (; index < length; index++) count += text[index] == target;
    return count;
}
#endif

int64_t gripgrep_count_byte_avx2(const uint8_t *text, int64_t length, uint8_t target) {
    if (length <= 0) return 0;
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
    if (__builtin_cpu_supports("avx2") && __builtin_cpu_supports("popcnt")) {
        return gripgrep_count_byte_avx2_impl(text, length, target);
    }
#endif
    return -1;
}

static unsigned gripgrep_filter_fixed_tail_candidates_scalar(
    const uint8_t *text, int64_t length, int64_t block_start,
    int64_t tail_offset, uint8_t tail_byte, unsigned candidates) {
    unsigned filtered = 0;
    while (candidates) {
        const unsigned bit = (unsigned)__builtin_ctz(candidates);
        const int64_t pair_offset = block_start + (int64_t)bit;
        if (pair_offset < block_start || pair_offset >= length
            || tail_offset >= length - pair_offset
            || text[pair_offset + tail_offset] == tail_byte) {
            filtered |= 1U << bit;
        }
        candidates &= candidates - 1;
    }
    return filtered;
}

#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2")))
static inline unsigned gripgrep_filter_fixed_tail_candidates_avx2(
    const uint8_t *text, int64_t length, int64_t block_start,
    int64_t tail_offset, uint8_t tail_byte, unsigned candidates) {
    if (!candidates) return 0;
    if (tail_offset < 32 && length >= 32 + tail_offset
        && block_start <= length - 32 - tail_offset) {
        const __m256i tails = _mm256_loadu_si256(
            (const __m256i *)(text + block_start + tail_offset));
        const __m256i expected_tail = _mm256_set1_epi8((char)tail_byte);
        return candidates & (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(tails, expected_tail));
    }
    return gripgrep_filter_fixed_tail_candidates_scalar(
        text, length, block_start, tail_offset, tail_byte, candidates);
}
#endif

int64_t gripgrep_filter_fixed_tail_candidates(
    const uint8_t *text, int64_t length, int64_t block_start,
    int64_t tail_offset, uint8_t tail_byte, uint32_t candidates) {
    if (length < 0 || block_start < 0 || block_start > length
        || tail_offset < 0 || (candidates && !text)) {
        return -1;
    }
    if (!candidates) return 0;
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
    __builtin_cpu_init();
    if (__builtin_cpu_supports("avx2")) {
        return (int64_t)gripgrep_filter_fixed_tail_candidates_avx2(
            text, length, block_start, tail_offset, tail_byte, candidates);
    }
#endif
    return (int64_t)gripgrep_filter_fixed_tail_candidates_scalar(
        text, length, block_start, tail_offset, tail_byte, candidates);
}

/* Search for the first occurrence of a byte pair while also checking the
   complete input for NUL. A -2 result means AVX2 is unavailable; otherwise
   the return value is the first pair offset or -1, and nul_offset is either
   the first NUL offset or -1. The caller can use this in place of separate
   binary detection and pair-candidate scans. */
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2")))
static int64_t gripgrep_scan_pair_and_nul_avx2(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, int64_t *nul_offset) {
    const __m256i zeroes = _mm256_setzero_si256();
    const __m256i first_byte = _mm256_set1_epi8((char)first);
    const __m256i second_byte = _mm256_set1_epi8((char)second);
    int64_t first_pair = -1;
    int64_t pair_positions = distance < length ? length - distance : 0;
    int64_t index = 0;

    for (; index <= pair_positions - 32; index += 32) {
        const __m256i bytes = _mm256_loadu_si256((const __m256i *)(text + index));
        const unsigned nul = (unsigned)_mm256_movemask_epi8(_mm256_cmpeq_epi8(bytes, zeroes));
        if (nul) {
            *nul_offset = index + __builtin_ctz(nul);
            return -1;
        }
        if (first_pair < 0) {
            const unsigned first_matches = (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(bytes, first_byte));
            if (first_matches) {
                const __m256i shifted = _mm256_loadu_si256(
                    (const __m256i *)(text + index + distance));
                const unsigned second_matches = (unsigned)_mm256_movemask_epi8(
                    _mm256_cmpeq_epi8(shifted, second_byte));
                const unsigned pairs = first_matches & second_matches;
                if (pairs) first_pair = index + __builtin_ctz(pairs);
            }
        }
    }

    for (; index < length; index++) {
        if (text[index] == 0) {
            *nul_offset = index;
            return -1;
        }
        if (first_pair < 0 && index < pair_positions
            && text[index] == first && text[index + distance] == second) {
            first_pair = index;
        }
    }
    *nul_offset = -1;
    return first_pair;
}
#endif

int64_t gripgrep_scan_pair_and_nul(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, int64_t *nul_offset) {
    if (!nul_offset || length < 0 || distance < 0) return -2;
    *nul_offset = -1;
    if (length == 0) return -1;
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
    __builtin_cpu_init();
    if (__builtin_cpu_supports("avx2")) {
        return gripgrep_scan_pair_and_nul_avx2(
            text, length, first, distance, second, nul_offset);
    }
#endif
    return -2;
}

/* Find the first complete fixed literal, count preceding LF bytes, and check
   the whole chunk for NUL in one pass. The caller uses the line count to skip
   sparse context prefixes without rescanning them. */
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2,popcnt")))
static int64_t gripgrep_scan_fixed_and_line_count_avx2(
    const uint8_t *text, int64_t length, const uint8_t *pattern,
    int64_t pattern_length, int64_t first_index, int64_t second_index,
    int64_t search_from, int64_t *preceding_lines, int64_t *nul_offset) {
    if (!preceding_lines || !nul_offset || length < 0 || !pattern
        || pattern_length < 2 || pattern_length > length
        || first_index < 0 || second_index <= first_index
        || second_index >= pattern_length || search_from < 0 || search_from > length) {
        return -2;
    }
    *preceding_lines = 0;
    *nul_offset = -1;

    const int64_t last_start = length - pattern_length;
    const int64_t last_pattern_index = pattern_length - 1;
    const int64_t last_pair = last_start + first_index;
    const int64_t distance = second_index - first_index;
    const __m256i zeroes = _mm256_setzero_si256();
    const __m256i newlines = _mm256_set1_epi8('\n');
    const __m256i first_byte = _mm256_set1_epi8((char)pattern[first_index]);
    const __m256i second_byte = _mm256_set1_epi8((char)pattern[second_index]);
    int64_t line_count = 0;
    int64_t candidate = -1;
    int64_t index = 0;

    for (; index + 31 <= last_pair; index += 32) {
        const __m256i bytes = _mm256_loadu_si256((const __m256i *)(text + index));
        const unsigned nul = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes, zeroes));
        if (nul) {
            *nul_offset = index + __builtin_ctz(nul);
            if (candidate < 0) *preceding_lines = line_count;
            return -1;
        }

        const unsigned newline_mask = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes, newlines));
        if (candidate < 0) {
            const __m256i shifted = _mm256_loadu_si256(
                (const __m256i *)(text + index + distance));
            unsigned pairs = (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(bytes, first_byte))
                & (unsigned)_mm256_movemask_epi8(_mm256_cmpeq_epi8(shifted, second_byte));
            int tail_vector_filtered = 0;
            if ((pairs & (pairs - 1)) != 0 && last_pattern_index != first_index
                && last_pattern_index != second_index) {
                pairs = gripgrep_filter_fixed_tail_candidates_avx2(
                    text, length, index, last_pattern_index - first_index,
                    pattern[last_pattern_index], pairs);
                tail_vector_filtered = 1;
            }
            while (pairs) {
                const unsigned bit = (unsigned)__builtin_ctz(pairs);
                const int64_t pair_position = index + bit;
                const int64_t match_start = pair_position - first_index;
                if (match_start >= search_from
                    && match_start <= last_start
                    && (last_pattern_index == first_index || last_pattern_index == second_index
                        || tail_vector_filtered
                        || text[match_start + last_pattern_index] == pattern[last_pattern_index])
                    && memcmp(text + match_start, pattern, (size_t)last_pattern_index) == 0) {
                    if (match_start >= index) {
                        const unsigned before = (unsigned)(match_start - index) == 0
                            ? 0U : ((1U << (unsigned)(match_start - index)) - 1U);
                        unsigned eligible = UINT32_MAX;
                        const int64_t first_eligible = search_from - index;
                        if (first_eligible >= 32) eligible = 0;
                        else if (first_eligible > 0) eligible <<= (unsigned)first_eligible;
                        *preceding_lines = line_count
                            + __builtin_popcount(newline_mask & eligible & before);
                    } else {
                        int64_t prefix_lines = 0;
                        for (int64_t prefix = search_from; prefix < match_start; prefix++) {
                            prefix_lines += text[prefix] == '\n';
                        }
                        *preceding_lines = prefix_lines;
                    }
                    candidate = match_start;
                    break;
                }
                pairs &= pairs - 1;
            }
        }
        if (candidate >= 0) continue;

        unsigned eligible = UINT32_MAX;
        const int64_t first_eligible = search_from - index;
        if (first_eligible >= 32) eligible = 0;
        else if (first_eligible > 0) eligible <<= (unsigned)first_eligible;
        line_count += __builtin_popcount(newline_mask & eligible);
    }

    for (; index < length; index++) {
        const uint8_t byte = text[index];
        if (byte == 0) {
            *nul_offset = index;
            if (candidate < 0) *preceding_lines = line_count;
            return -1;
        }
        if (candidate >= 0) continue;
        const int64_t pair_position = index;
        const int64_t match_start = pair_position - first_index;
        if (match_start >= search_from && match_start <= last_start
            && byte == pattern[first_index]
            && text[pair_position + distance] == pattern[second_index]
            && (last_pattern_index == first_index || last_pattern_index == second_index
                || text[match_start + last_pattern_index] == pattern[last_pattern_index])
            && memcmp(text + match_start, pattern, (size_t)last_pattern_index) == 0) {
            candidate = match_start;
            int64_t prefix_lines = 0;
            for (int64_t prefix = search_from; prefix < match_start; prefix++) {
                prefix_lines += text[prefix] == '\n';
            }
            *preceding_lines = prefix_lines;
        } else if (index >= search_from && byte == '\n') {
            line_count++;
        }
    }

    if (candidate < 0) *preceding_lines = line_count;
    return candidate;
}
#endif

int64_t gripgrep_scan_fixed_and_line_count(
    const uint8_t *text, int64_t length, const uint8_t *pattern,
    int64_t pattern_length, int64_t first_index, int64_t second_index,
    int64_t search_from, int64_t *preceding_lines, int64_t *nul_offset) {
    if (!preceding_lines || !nul_offset || length < 0 || pattern_length < 0
        || (length > 0 && !text)) {
        return -2;
    }
    *preceding_lines = 0;
    *nul_offset = -1;
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
    __builtin_cpu_init();
    if (__builtin_cpu_supports("avx2") && __builtin_cpu_supports("popcnt")) {
        return gripgrep_scan_fixed_and_line_count_avx2(
            text, length, pattern, pattern_length, first_index, second_index,
            search_from, preceding_lines, nul_offset);
    }
#endif
    return -2;
}

/* Return every pair candidate while checking the whole chunk for NUL. The
   positions are written in ascending order as 32-bit offsets (search chunks
   are at most 1 MiB). Return -1 when a NUL is present, -3 when the caller's
   candidate buffer is too small, and -2 when AVX2 is unavailable. */
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2")))
static inline int gripgrep_pair_tail_matches(
    const uint8_t *text, int64_t length, int64_t pair_offset,
    int64_t tail_offset, uint8_t tail_byte) {
    if (tail_offset < 0 || tail_offset >= length - pair_offset) return 1;
    return text[pair_offset + tail_offset] == tail_byte;
}

__attribute__((target("avx2")))
static inline int gripgrep_pair_position_matches(
    const uint8_t *text, int64_t length, int64_t pair_offset,
    int64_t position_offset, uint8_t position_byte) {
    if (position_offset < 0 || position_offset >= length - pair_offset) return 1;
    return text[pair_offset + position_offset] == position_byte;
}

__attribute__((target("avx2")))
static inline unsigned gripgrep_filter_pair_tail_avx2(
    const uint8_t *text, int64_t length, int64_t index,
    int64_t tail_offset, uint8_t tail_byte, unsigned pairs,
    int *tail_filtered) {
    *tail_filtered = 0;
    if (pairs && tail_offset >= 0 && tail_offset < 32
        && index <= length - 32 - tail_offset) {
        const __m256i tails = _mm256_loadu_si256(
            (const __m256i *)(text + index + tail_offset));
        const __m256i expected_tail = _mm256_set1_epi8((char)tail_byte);
        pairs &= (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(tails, expected_tail));
        *tail_filtered = 1;
    }
    return pairs;
}

__attribute__((target("avx2")))
static inline unsigned gripgrep_filter_pair_position_avx2(
    const uint8_t *text, int64_t length, int64_t index,
    int64_t position_offset, uint8_t position_byte, unsigned pairs,
    int *position_filtered) {
    *position_filtered = 0;
    if (pairs && position_offset >= 0 && position_offset < 32
        && index <= length - 32 - position_offset) {
        const __m256i positions = _mm256_loadu_si256(
            (const __m256i *)(text + index + position_offset));
        const __m256i expected_position = _mm256_set1_epi8((char)position_byte);
        pairs &= (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(positions, expected_position));
        *position_filtered = 1;
    }
    return pairs;
}

__attribute__((target("avx2")))
static int64_t gripgrep_scan_pair_and_nul_all_avx2(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, int64_t tail_offset, uint8_t tail_byte,
    int64_t position_offset, uint8_t position_byte,
    uint32_t *pair_offsets, int64_t pair_capacity, int64_t *nul_offset) {
    const __m256i zeroes = _mm256_setzero_si256();
    const __m256i first_byte = _mm256_set1_epi8((char)first);
    const __m256i second_byte = _mm256_set1_epi8((char)second);
    const int64_t pair_positions = distance < length ? length - distance : 0;
    int64_t pair_count = 0;
    int overflow = 0;
    int64_t index = 0;

    /* Consume two vectors per iteration. The common no-match path still
       checks NUL and the first pair byte in each vector, but pays half as
       many loop branches and index updates. */
    for (; index <= pair_positions - 64; index += 64) {
        const __m256i bytes0 = _mm256_loadu_si256((const __m256i *)(text + index));
        const __m256i bytes1 = _mm256_loadu_si256((const __m256i *)(text + index + 32));
        const unsigned nul0 = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes0, zeroes));
        const unsigned nul1 = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes1, zeroes));
        if (nul0) {
            *nul_offset = index + __builtin_ctz(nul0);
            return -1;
        }
        if (nul1) {
            *nul_offset = index + 32 + __builtin_ctz(nul1);
            return -1;
        }

        unsigned first_matches0 = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes0, first_byte));
        int tail_filtered0 = 0;
        if (first_matches0 && tail_offset >= 0 && tail_offset < 32
            && index <= length - 32 - tail_offset) {
            first_matches0 = gripgrep_filter_pair_tail_avx2(
                text, length, index, tail_offset, tail_byte, first_matches0,
                &tail_filtered0);
        }
        if (first_matches0) {
            const __m256i shifted0 = _mm256_loadu_si256(
                (const __m256i *)(text + index + distance));
            unsigned pairs0 = first_matches0 & (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(shifted0, second_byte));
            if (!tail_filtered0) {
                pairs0 = gripgrep_filter_pair_tail_avx2(
                    text, length, index, tail_offset, tail_byte, pairs0,
                    &tail_filtered0);
            }
            int position_filtered0 = position_offset < 0;
            if (!position_filtered0) {
                pairs0 = gripgrep_filter_pair_position_avx2(
                    text, length, index, position_offset, position_byte, pairs0,
                    &position_filtered0);
            }
            while (pairs0) {
                const unsigned bit = (unsigned)__builtin_ctz(pairs0);
                const int64_t pair_offset = index + bit;
                if (!tail_filtered0 && !gripgrep_pair_tail_matches(
                        text, length, pair_offset, tail_offset, tail_byte)
                    || (!position_filtered0 && !gripgrep_pair_position_matches(
                        text, length, pair_offset, position_offset, position_byte))) {
                    pairs0 &= pairs0 - 1;
                    continue;
                }
                if (pair_count < pair_capacity) {
                    pair_offsets[pair_count++] = (uint32_t)pair_offset;
                } else {
                    overflow = 1;
                    break;
                }
                pairs0 &= pairs0 - 1;
            }
            if (overflow) {
                index += 64;
                goto scan_nul_only;
            }
        }

        unsigned first_matches1 = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes1, first_byte));
        int tail_filtered1 = 0;
        if (first_matches1 && tail_offset >= 0 && tail_offset < 32
            && index + 32 <= length - 32 - tail_offset) {
            first_matches1 = gripgrep_filter_pair_tail_avx2(
                text, length, index + 32, tail_offset, tail_byte, first_matches1,
                &tail_filtered1);
        }
        if (first_matches1) {
            const __m256i shifted1 = _mm256_loadu_si256(
                (const __m256i *)(text + index + 32 + distance));
            unsigned pairs1 = first_matches1 & (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(shifted1, second_byte));
            if (!tail_filtered1) {
                pairs1 = gripgrep_filter_pair_tail_avx2(
                    text, length, index + 32, tail_offset, tail_byte, pairs1,
                    &tail_filtered1);
            }
            int position_filtered1 = position_offset < 0;
            if (!position_filtered1) {
                pairs1 = gripgrep_filter_pair_position_avx2(
                    text, length, index + 32, position_offset, position_byte, pairs1,
                    &position_filtered1);
            }
            while (pairs1) {
                const unsigned bit = (unsigned)__builtin_ctz(pairs1);
                const int64_t pair_offset = index + 32 + bit;
                if (!tail_filtered1 && !gripgrep_pair_tail_matches(
                        text, length, pair_offset, tail_offset, tail_byte)
                    || (!position_filtered1 && !gripgrep_pair_position_matches(
                        text, length, pair_offset, position_offset, position_byte))) {
                    pairs1 &= pairs1 - 1;
                    continue;
                }
                if (pair_count < pair_capacity) {
                    pair_offsets[pair_count++] = (uint32_t)pair_offset;
                } else {
                    overflow = 1;
                    break;
                }
                pairs1 &= pairs1 - 1;
            }
            if (overflow) {
                index += 64;
                goto scan_nul_only;
            }
        }
    }

    for (; index <= pair_positions - 32; index += 32) {
        const __m256i bytes = _mm256_loadu_si256((const __m256i *)(text + index));
        const unsigned nul = (unsigned)_mm256_movemask_epi8(_mm256_cmpeq_epi8(bytes, zeroes));
        if (nul) {
            *nul_offset = index + __builtin_ctz(nul);
            return -1;
        }
        unsigned first_matches = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes, first_byte));
        int tail_filtered = 0;
        if (first_matches && tail_offset >= 0 && tail_offset < 32
            && index <= length - 32 - tail_offset) {
            first_matches = gripgrep_filter_pair_tail_avx2(
                text, length, index, tail_offset, tail_byte, first_matches,
                &tail_filtered);
        }
        if (first_matches) {
            const __m256i shifted = _mm256_loadu_si256(
                (const __m256i *)(text + index + distance));
            unsigned pairs = first_matches & (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(shifted, second_byte));
            if (!tail_filtered) {
                pairs = gripgrep_filter_pair_tail_avx2(
                    text, length, index, tail_offset, tail_byte, pairs,
                    &tail_filtered);
            }
            int position_filtered = position_offset < 0;
            if (!position_filtered) {
                pairs = gripgrep_filter_pair_position_avx2(
                    text, length, index, position_offset, position_byte, pairs,
                    &position_filtered);
            }
            while (pairs) {
                const unsigned bit = (unsigned)__builtin_ctz(pairs);
                const int64_t pair_offset = index + bit;
                if (!tail_filtered && !gripgrep_pair_tail_matches(
                        text, length, pair_offset, tail_offset, tail_byte)
                    || (!position_filtered && !gripgrep_pair_position_matches(
                        text, length, pair_offset, position_offset, position_byte))) {
                    pairs &= pairs - 1;
                    continue;
                }
                if (pair_count < pair_capacity) {
                    pair_offsets[pair_count++] = (uint32_t)pair_offset;
                } else {
                    overflow = 1;
                    break;
                }
                pairs &= pairs - 1;
            }
            if (overflow) {
                index += 32;
                goto scan_nul_only;
            }
        }
    }

    for (; index < length; index++) {
        if (text[index] == 0) {
            *nul_offset = index;
            return -1;
        }
        if (!overflow && index < pair_positions && text[index] == first
            && text[index + distance] == second) {
            if (!gripgrep_pair_tail_matches(
                    text, length, index, tail_offset, tail_byte)
                || !gripgrep_pair_position_matches(
                    text, length, index, position_offset, position_byte)) {
                continue;
            }
            if (pair_count < pair_capacity) {
                pair_offsets[pair_count++] = (uint32_t)index;
            } else {
                overflow = 1;
            }
        }
    }
    *nul_offset = -1;
    return overflow ? -3 : pair_count;

scan_nul_only:
    for (; index <= length - 32; index += 32) {
        const __m256i bytes = _mm256_loadu_si256((const __m256i *)(text + index));
        const unsigned nul = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes, zeroes));
        if (nul) {
            *nul_offset = index + __builtin_ctz(nul);
            return -1;
        }
    }
    for (; index < length; index++) {
        if (text[index] == 0) {
            *nul_offset = index;
            return -1;
        }
    }
    *nul_offset = -1;
    return -3;
}
#endif

static int64_t gripgrep_scan_pair_and_nul_all_impl(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, int64_t tail_offset, uint8_t tail_byte,
    int64_t position_offset, uint8_t position_byte,
    uint32_t *pair_offsets, int64_t pair_capacity, int64_t *nul_offset) {
    if (!nul_offset || length < 0 || distance < 0 || tail_offset < -1
        || position_offset < -1
        || pair_capacity < 0
        || (pair_capacity > 0 && !pair_offsets)) {
        return -2;
    }
    if ((tail_offset == 0 && tail_byte == first)
        || (tail_offset == distance && tail_byte == second)) {
        tail_offset = -1;
    }
    if ((position_offset == 0 && position_byte == first)
        || (position_offset == distance && position_byte == second)
        || (position_offset == tail_offset && position_byte == tail_byte)) {
        position_offset = -1;
    }
    *nul_offset = -1;
    if (length == 0) return 0;
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
    __builtin_cpu_init();
    if (__builtin_cpu_supports("avx2")) {
        return gripgrep_scan_pair_and_nul_all_avx2(
            text, length, first, distance, second, tail_offset, tail_byte,
            position_offset, position_byte, pair_offsets, pair_capacity, nul_offset);
    }
#endif
    return -2;
}

int64_t gripgrep_scan_pair_and_nul_all(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, uint32_t *pair_offsets, int64_t pair_capacity,
    int64_t *nul_offset) {
    return gripgrep_scan_pair_and_nul_all_impl(
        text, length, first, distance, second, -1, 0, -1, 0,
        pair_offsets, pair_capacity, nul_offset);
}

/* Filter pair candidates by a later terminal byte before consuming candidate
   buffer capacity. Keep candidates whose terminal byte is beyond this chunk;
   the caller may have a cross-chunk match to finish. */
int64_t gripgrep_scan_pair_tail_and_nul_all(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, int64_t tail_offset, uint8_t tail_byte,
    uint32_t *pair_offsets, int64_t pair_capacity, int64_t *nul_offset) {
    if (tail_offset < 0) return -2;
    return gripgrep_scan_pair_and_nul_all_impl(
        text, length, first, distance, second, tail_offset, tail_byte, -1, 0,
        pair_offsets, pair_capacity, nul_offset);
}

/* Filter a rare-pair candidate by the terminal byte and one repeated
   interior position before consuming candidate buffer capacity. */
int64_t gripgrep_scan_pair_tail_position_and_nul_all(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, int64_t tail_offset, uint8_t tail_byte,
    int64_t position_offset, uint8_t position_byte,
    uint32_t *pair_offsets, int64_t pair_capacity, int64_t *nul_offset) {
    if (tail_offset < 0 || position_offset < 0) return -2;
    return gripgrep_scan_pair_and_nul_all_impl(
        text, length, first, distance, second, tail_offset, tail_byte,
        position_offset, position_byte, pair_offsets, pair_capacity, nul_offset);
}
