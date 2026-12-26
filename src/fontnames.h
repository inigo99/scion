/* fontnames.h — the names in a TrueType/OpenType font file (or collection), and turning the names apps ask for
 * ("Inter-SemiBold", "ArialMT", "HelveticaNeue-Bold") into a family, a weight and a slant. For ui.cpp and ui_linux.cpp. */
#pragma once
#include <algorithm>
#include <cctype>
#include <cstdint>
#include <cstring>
#include <map>
#include <mutex>
#include <string>
#include <vector>
#include "readers.h"

struct FontFace { std::string family, style, full, postscript; int weight = 400; bool italic = false; };

static inline bool style_has(const std::string &s, const char *w) {
    std::string a, b(w);
    for (char c : s) if (c != ' ' && c != '-' && c != '_') a += (char)tolower((unsigned char)c);
    for (char &c : b) c = (char)tolower((unsigned char)c);
    return a.find(b) != std::string::npos;
}
/* the weight (100..900) and slant a style name says ("Bold Italic", "SemiBold", "Light") */
static inline void style_traits(const std::string &style, int &weight, bool &italic) {
    if (style_has(style, "italic") || style_has(style, "oblique")) italic = true;
    if (style_has(style, "thin") || style_has(style, "hairline")) weight = 100;
    else if (style_has(style, "extralight") || style_has(style, "ultralight")) weight = 200;
    else if (style_has(style, "light")) weight = 300;
    else if (style_has(style, "medium")) weight = 500;
    else if (style_has(style, "semibold") || style_has(style, "demibold")) weight = 600;
    else if (style_has(style, "extrabold") || style_has(style, "ultrabold")) weight = 800;
    else if (style_has(style, "black") || style_has(style, "heavy")) weight = 900;
    else if (style_has(style, "bold")) weight = 700;
}

/* the faces of a font file in memory (read in Rust: readers.h); empty if it is not one */
static inline std::vector<FontFace> sfnt_faces(const uint8_t *d, size_t n) {
    std::vector<FontFace> out;
    scion_font_faces(d, n, &out, [](void *to, const char *family, const char *style, const char *full, const char *postscript) {
        FontFace f; f.family = family; f.style = style; f.full = full; f.postscript = postscript;
        style_traits(f.style, f.weight, f.italic);
        ((std::vector<FontFace> *)to)->push_back(f);
    });
    return out;
}

/* fonts registered by the app (CTFontManagerRegisterFontsForURL, ATSApplicationFontsPath): their names, lower case */
struct FontRegistry {
    std::mutex m;
    std::map<std::string, FontFace> by_name;
    void add(const FontFace &f) {
        std::lock_guard<std::mutex> l(m);
        for (const std::string *k : {&f.postscript, &f.full}) if (!k->empty()) by_name[lower(*k)] = f;
    }
    bool find(const std::string &name, FontFace &out) {
        std::lock_guard<std::mutex> l(m);
        auto it = by_name.find(lower(name));
        if (it == by_name.end()) return false;
        out = it->second;
        return true;
    }
    static std::string lower(std::string s) { for (char &c : s) c = (char)tolower((unsigned char)c); return s; }
};

/* the families a name may stand for, most likely first: "Inter-SemiBold" -> Inter; "ArialMT" -> Arial;
 * "HelveticaNeue-Bold" -> HelveticaNeue, Helvetica Neue; and the weight and slant its style part says */
static inline std::vector<std::string> font_candidates(const std::string &name, int &weight, bool &italic) {
    std::vector<std::string> out;
    std::string base = name, style;
    size_t dash = name.find('-');
    if (dash != std::string::npos) { base = name.substr(0, dash); style = name.substr(dash + 1); }
    if (!style.empty()) { int w = weight; style_traits(style, w, italic); if (w != 400) weight = w; }
    for (const char *suf : {"PSMT", "MT", "PS"})
        if (base.size() > strlen(suf) + 1 && base.compare(base.size() - strlen(suf), strlen(suf), suf) == 0) { base.erase(base.size() - strlen(suf)); break; }
    if (base.empty() || base[0] == '.') return out;
    out.push_back(base);
    std::string spaced;   /* CamelCase -> Camel Case */
    for (size_t i = 0; i < base.size(); i++) {
        if (i && isupper((unsigned char)base[i]) && islower((unsigned char)base[i - 1])) spaced += ' ';
        spaced += base[i];
    }
    if (spaced != base) out.push_back(spaced);
    return out;
}
