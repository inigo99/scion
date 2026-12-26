// libFuzzer target: what arrives from the network about new versions, and an app's fonts (src/readers, Rust): GitHub's answers,
// appcasts, addresses, keys and signatures. The first byte picks which. tests/fuzz/run.sh
#include "../../src/readers.h"
#include <string>
static size_t sum;
static void told(void *, const ScionUpdate *u) {
    for (const ScionText *t : {&u->version, &u->url, &u->sha256, &u->signature}) for (size_t i = 0; i < t->n; i++) sum += t->p[i];
}
static void text(void *, const uint8_t *s, size_t n) { for (size_t i = 0; i < n; i++) sum += s[i]; }
extern "C" int LLVMFuzzerTestOneInput(const uint8_t *d, size_t n) {
    if (!n) return 0;
    const uint8_t *b = d + 1; const std::string s((const char *)b, n - 1); const char *c = s.c_str(), *half = c + s.size() / 2;
    switch (d[0]) {
    case 'r': scion_release(b, n - 1, "-x86_64.AppImage", "https://f/", nullptr, told); scion_github(b, n - 1, "1.0", nullptr, told); scion_asset(b, n - 1, "a.zip", nullptr, told); break;
    case 'a': scion_appcast(b, n - 1, "1.0", "", nullptr, told); scion_appcast(b, n - 1, "1.0", "100", nullptr, told); break;
    case 'f': scion_font_faces(b, n - 1, nullptr, [](void *, const char *f, const char *s, const char *u, const char *p) { for (const char *x : {f, s, u, p}) sum += std::string(x).size(); }); break;
    case 'k': if (ScionCheck *k = scion_check_new(half, c)) { scion_check_add(k, b, n - 1); sum += scion_check_end(k, nullptr); } break;
    default: scion_https(c, nullptr, text); scion_leaf(c, nullptr, text); sum += scion_newer(c, half) + scion_runs(c);
    }
    return 0;
}
