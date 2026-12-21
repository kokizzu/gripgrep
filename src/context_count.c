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
