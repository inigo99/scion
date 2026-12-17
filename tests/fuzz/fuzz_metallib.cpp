// libFuzzer target: the .metallib container reader (src/readers, Rust) air2spv takes its functions from. tests/fuzz/run.sh
#include "../../src/readers.h"
#include <cstring>
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *d, size_t n) {
    struct C { const uint8_t *d; size_t n; unsigned sum; } c{d, n, 0};
    scion_metallib_functions(d, n, &c, [](void *ctx, const uint8_t *name, size_t len, size_t off, size_t size) {
        C &c = *(C *)ctx;   // touch what the reader hands out: it must all lie inside the file
        for (size_t i = 0; i < len; i++) c.sum += name[i];
        if (size) c.sum += c.d[off] + c.d[off + size - 1];
    });
    return c.sum == 1234567 ? 1 : 0;
}
