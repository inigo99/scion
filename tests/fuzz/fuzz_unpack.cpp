// libFuzzer target: the archive readers of `scion Foo.zip` / `scion Foo.pkg` (src/readers, Rust, and the Sink of src/unpack.h): zip,
// xar, gzip, cpio and inflate. Nothing is written: the sink only checks names and counts sizes. tests/fuzz/run.sh
#include "../../src/unpack.h"
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *d, size_t n) {
    unpack::max_inflate = 64 << 20;   /* a bomb must stop well inside the fuzzer's memory limit */
    unpack::max_total = 256 << 20;
    std::string data((const char *)d, n);
    try {
        unpack::Sink out("fuzz", true);
        unpack::unarchive(data, out);
        out.finish();
    } catch (const unpack::Err &) {
    }
    return 0;
}
