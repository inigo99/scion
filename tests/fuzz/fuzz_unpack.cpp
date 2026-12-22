// libFuzzer target: the archive readers of `scion Foo.zip` / `scion Foo.pkg` (src/unpack.h): zip, xar, gzip, cpio and
// inflate. Nothing is written: the sink only checks names and counts sizes. tests/fuzz/run.sh
#include "../../src/unpack.h"
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *d, size_t n) {
    unpack::max_inflate = 64 << 20;   /* a bomb must stop well inside the fuzzer's memory limit */
    unpack::max_total = 256 << 20;
    std::string data((const char *)d, n);
    try {
        unpack::Sink out("fuzz", true);
        if (n >= 4 && !memcmp(d, "xar!", 4)) unpack::unxar(data, out);
        else unpack::unzip(data, out);
        out.finish();
    } catch (const unpack::Err &) {
    } catch (const std::exception &) {   /* std::stoull on a bad number in a .pkg's table of contents */
    }
    return 0;
}
