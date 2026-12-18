/* bundle.h — what the host reads from an app bundle before any guest code runs: Info.plist (XML and binary) and the
 * PNG images of an .icns. Shared by install.cpp (Windows) and install_linux.cpp. */
#pragma once
#include <string>
#include <vector>
#include <cstring>
#include <cstdint>
#include <algorithm>
#include <cstdlib>
#include "readers.h"

/* ======================================================================= Info.plist: strings, arrays and dictionaries */
struct PVal {
    enum { NONE, STR, ARR, DICT } t = NONE;
    std::string s; std::vector<PVal> a; std::vector<std::pair<std::string, PVal>> d;
    const PVal *get(const char *k) const { for (auto &kv : d) if (kv.first == k) return &kv.second; return nullptr; }
    std::string str(const char *k) const { const PVal *v = get(k); return v && v->t == STR ? v->s : ""; }
};
/* XML and binary (bplist00), read by scion-readers (src/readers, Rust): numbers, dates and data are kept as text */
static bool parse_plist(const std::string &f, PVal &out) {
    struct B { std::vector<PVal *> st; PVal *top; std::string key; } b{{}, &out};
    auto ev = [](void *ctx, uint32_t kind, const uint8_t *s, size_t n) {
        B &b = *(B *)ctx;
        if (kind == SCION_PLIST_KEY) { b.key.assign((const char *)s, n); return; }
        if (kind == SCION_PLIST_END) { b.st.pop_back(); return; }
        PVal *v;   /* where the new value goes: the top, the next element or the value of the last key */
        if (b.st.empty()) v = b.top;
        else if (b.st.back()->t == PVal::ARR) { b.st.back()->a.emplace_back(); v = &b.st.back()->a.back(); }
        else { b.st.back()->d.emplace_back(b.key, PVal{}); v = &b.st.back()->d.back().second; }
        if (kind == SCION_PLIST_STR) { v->t = PVal::STR; v->s.assign((const char *)s, n); }
        else { v->t = kind == SCION_PLIST_ARRAY ? PVal::ARR : PVal::DICT; b.st.push_back(v); }
    };
    return scion_plist_parse((const uint8_t *)f.data(), f.size(), &b, ev);
}

/* the PNG images an .icns carries (modern ones do, 16 to 1024 px), one per width */
struct IcnsPng { unsigned w; std::string png; };
static std::vector<IcnsPng> icns_pngs(const std::string &icns) {
    struct C { const std::string &f; std::vector<IcnsPng> imgs; } c{icns, {}};
    scion_icns_pngs((const uint8_t *)icns.data(), icns.size(), &c, [](void *ctx, uint32_t w, size_t off, size_t len) {
        C &c = *(C *)ctx; c.imgs.push_back({w, c.f.substr(off, len)});
    });
    return c.imgs;
}
