// Exhaustive proof that the firmware's reciprocal divisions are exact for every
// 32-bit input:  gcc -O2 -o build/recip div_recip_check.c && build/recip   (~20 s)
#include <stdio.h>
#include <stdint.h>
static int check(uint32_t d, uint64_t m, int s) {
    uint64_t bad = 0;
    for (uint64_t x = 0; x <= 0xFFFFFFFFu; x++)
        if ((uint32_t)(((x * m) >> 32) >> s) != x / d) { if (!bad) printf("  first mismatch x=%llu\n", (unsigned long long)x); bad++; }
    printf("x / %u == mulhu(x, 0x%08llX) >> %d for all 2^32 x: %s (%llu mismatches)\n", d, (unsigned long long)m, s, bad ? "NO" : "YES", (unsigned long long)bad);
    return bad != 0;
}
int main(void) { return check(100, 0x51EB851FULL, 5) | check(18000, 0xE90452D5ULL, 14); }
