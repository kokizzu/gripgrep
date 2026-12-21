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
