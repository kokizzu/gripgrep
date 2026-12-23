#include <stdint.h>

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

/* Return every pair candidate while checking the whole chunk for NUL. The
   positions are written in ascending order as 32-bit offsets (search chunks
   are at most 1 MiB). Return -1 when a NUL is present, -3 when the caller's
   candidate buffer is too small, and -2 when AVX2 is unavailable. */
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2")))
static int64_t gripgrep_scan_pair_and_nul_all_avx2(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, uint32_t *pair_offsets, int64_t pair_capacity,
    int64_t *nul_offset) {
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

        const unsigned first_matches0 = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes0, first_byte));
        if (first_matches0) {
            const __m256i shifted0 = _mm256_loadu_si256(
                (const __m256i *)(text + index + distance));
            unsigned pairs0 = first_matches0 & (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(shifted0, second_byte));
            while (pairs0) {
                const unsigned bit = (unsigned)__builtin_ctz(pairs0);
                if (pair_count < pair_capacity) {
                    pair_offsets[pair_count++] = (uint32_t)(index + bit);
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

        const unsigned first_matches1 = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes1, first_byte));
        if (first_matches1) {
            const __m256i shifted1 = _mm256_loadu_si256(
                (const __m256i *)(text + index + 32 + distance));
            unsigned pairs1 = first_matches1 & (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(shifted1, second_byte));
            while (pairs1) {
                const unsigned bit = (unsigned)__builtin_ctz(pairs1);
                if (pair_count < pair_capacity) {
                    pair_offsets[pair_count++] = (uint32_t)(index + 32 + bit);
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
        const unsigned first_matches = (unsigned)_mm256_movemask_epi8(
            _mm256_cmpeq_epi8(bytes, first_byte));
        if (first_matches) {
            const __m256i shifted = _mm256_loadu_si256(
                (const __m256i *)(text + index + distance));
            unsigned pairs = first_matches & (unsigned)_mm256_movemask_epi8(
                _mm256_cmpeq_epi8(shifted, second_byte));
            while (pairs) {
                const unsigned bit = (unsigned)__builtin_ctz(pairs);
                if (pair_count < pair_capacity) {
                    pair_offsets[pair_count++] = (uint32_t)(index + bit);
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

int64_t gripgrep_scan_pair_and_nul_all(
    const uint8_t *text, int64_t length, uint8_t first, int64_t distance,
    uint8_t second, uint32_t *pair_offsets, int64_t pair_capacity,
    int64_t *nul_offset) {
    if (!nul_offset || length < 0 || distance < 0 || pair_capacity < 0
        || (pair_capacity > 0 && !pair_offsets)) {
        return -2;
    }
    *nul_offset = -1;
    if (length == 0) return 0;
#if (defined(__x86_64__) || defined(__i386__)) && \
    (defined(__GNUC__) || defined(__clang__))
    __builtin_cpu_init();
    if (__builtin_cpu_supports("avx2")) {
        return gripgrep_scan_pair_and_nul_all_avx2(
            text, length, first, distance, second, pair_offsets,
            pair_capacity, nul_offset);
    }
#endif
    return -2;
}
