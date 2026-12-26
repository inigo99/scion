// libFuzzer target: disk images (src/readers, Rust): the UDIF container, its compressions, HFS+ and APFS. tests/fuzz/run.sh
// The first byte picks what the rest is: a whole image, or one compressed stream (which a changed byte would otherwise stop
// at the container's door).
#include "../../src/readers.h"
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *d, size_t n) {
    if (!n) return 0;
    size_t sum = 0;
    if (d[0] == 'x') { scion_xz(d + 1, n - 1, 1 << 20, &sum, [](void *s, const uint8_t *, size_t k) { *(size_t *)s += k; }); return 0; }
    ScionOut o{&sum,
        [](void *, uint32_t, const uint8_t *, size_t len, const uint8_t *, size_t) { return len < 100000; },
        [](void *s, const uint8_t *p, size_t k) { *(size_t *)s += k + (k ? p[0] + p[k - 1] : 0); return *(size_t *)s < (64u << 20); },
        [](void *, uint64_t) {}};
    scion_dmg_extract(d, n, &o);
    return 0;
}
