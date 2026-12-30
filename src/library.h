/* library.h — the window of apps (scion library), drawn: the list of apps at the left, the page of the chosen one at the right, on the
 * color of its icon; the page of updates; and what a window without apps says. Windows (install.cpp) and Linux (library_linux.cpp) share
 * it. Each one brings the text (text_width, text), the icons and the window, asks hits() what can be clicked and does it. */
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include "catalog.h"
#include "glass.h"
#include "i18n.h"
#include "known.h"
#include "profile.h"

namespace view {

/* ------------------------------------------------------------------ colors: light, or dark_colors() */
struct Palette { uint32_t bg, side, sel, hover, ink, soft, line, border, green, amber, red, primary, on_primary, mint, on_mint; };
const Palette LIGHT = {0xFFFFFFFF, 0xFFECF3EE, 0xFFFFFFFF, 0xFFDDE9E1, 0xFF14231C, 0xFF3C4C44, 0xFFD9E4DC, 0xFFC4D3C9, 0xFF1B7F56, 0xFF96610A, 0xFFA3362E, 0xFF14231C, 0xFFFFFFFF, 0xFFBFE6CC, 0xFF1F3A2C};
const Palette DARK  = {0xFF141D19, 0xFF1D2924, 0xFF2C3D35, 0xFF26352E, 0xFFEAF3ED, 0xFFB9C7BF, 0xFF33443B, 0xFF4A5D53, 0xFF5FD38A, 0xFFF0B54A, 0xFFF0877E, 0xFFEAF3ED, 0xFF0F1A15, 0xFF173D2C, 0xFFCFE5D7};
inline Palette C = LIGHT;
inline bool is_dark() { return C.bg == DARK.bg; }
inline double S = 1;   /* the screen's scale */
inline int px_(double v) { return (int)(v * S + 0.5); }

/* ------------------------------------------------------------------ the picture: ARGB pixels, its own or a bitmap's */
struct Pic {
    int w = 0, h = 0; uint32_t *px = nullptr; std::vector<uint32_t> own;
    void resize(int W, int H, uint32_t *at = nullptr) { w = W; h = H; if (at) px = at; else { own.assign((size_t)W * H, C.bg); px = own.data(); } }
    void blend(int x, int y, uint32_t c, int a) {   /* c's color at a/255 */
        if (x < 0 || y < 0 || x >= w || y >= h || a <= 0) return;
        uint32_t &d = px[(size_t)y * w + x];
        if (a >= 255) { d = c | 0xFF000000; return; }
        uint32_t r = ((c >> 16 & 255) * a + (d >> 16 & 255) * (255 - a)) / 255, g = ((c >> 8 & 255) * a + (d >> 8 & 255) * (255 - a)) / 255,
                 b = ((c & 255) * a + (d & 255) * (255 - a)) / 255;
        d = 0xFF000000 | r << 16 | g << 8 | b;
    }
    void rect(int x, int y, int W, int H, uint32_t c) { for (int j = std::max(0, y); j < std::min(h, y + H); j++) for (int i = std::max(0, x); i < std::min(w, x + W); i++) px[(size_t)j * w + i] = c; }
    /* a rounded rectangle, filled (and, with a border color, outlined 1 px wide), edges antialiased; the fill at alpha/255 */
    void round(int x, int y, int W, int H, int r, uint32_t fill, uint32_t border = 0, int alpha = 255) {
        for (int pass = border ? 0 : 1; pass < 2; pass++) {
            int in = pass == 0 ? 0 : (border ? 1 : 0); uint32_t c = pass == 0 ? border : fill;
            for (int j = in; j < H - in; j++) for (int i = in; i < W - in; i++) {
                int rr = std::max(0, std::min(r, std::min(W, H) / 2) - in);
                double dx = i < in + rr ? in + rr - i - 0.5 : i >= W - in - rr ? i - (W - in - rr) + 0.5 : 0;
                double dy = j < in + rr ? in + rr - j - 0.5 : j >= H - in - rr ? j - (H - in - rr) + 0.5 : 0;
                double cov = rr && (dx || dy) ? std::min(1.0, std::max(0.0, rr - std::sqrt(dx * dx + dy * dy) + 0.5)) : 1.0;
                blend(x + i, y + j, c, (int)(cov * alpha));
            }
        }
    }
};

/* the glass look (glass.h), in this window too: the person's setting for every app */
inline bool GLASS = false;
inline void glass(Pic &pic, int x, int y, int w, int h, int r, uint32_t dye = 0, bool held = false) {
    long X, Y, n, o; float k[4] = {(float)(dye >> 16 & 255) / 255, (float)(dye >> 8 & 255) / 255, (float)(dye & 255) / 255, 1};
    uint32_t *g = glass_make((const uint8_t *)pic.px, pic.w, pic.h, pic.w * 4L, (float)x, (float)y, (float)w, (float)h, (float)r, (float)S, is_dark(), dye ? k : nullptr, held ? 2 : 0, &X, &Y, &n, &o); if (!g) return;
    for (long j = 0; j < o; j++) for (long i = 0; i < n; i++) if (uint32_t c = g[j * n + i], a = c >> 24; a && X + i >= 0 && Y + j >= 0 && X + i < pic.w && Y + j < pic.h) {   /* premultiplied */
        uint32_t &d = pic.px[(size_t)(Y + j) * (size_t)pic.w + (size_t)(X + i)], q = 255 - a;
        d = 0xFF000000 | ((c >> 16 & 255) + (d >> 16 & 255) * q / 255) << 16 | ((c >> 8 & 255) + (d >> 8 & 255) * q / 255) << 8 | ((c & 255) + (d & 255) * q / 255);
    }
    free(g);
}

/* the platform's: a line of UTF-8, `px` high; text() has its left edge at x and its middle line at y */
int text_width(const std::string &s, int px, bool bold = false);
void text(Pic &pic, int x, int y, const std::string &s, int px, uint32_t color, bool bold = false);

inline std::string ellipsize(std::string s, int px, int maxw, bool bold = false) {
    if (text_width(s, px, bold) <= maxw) return s;
    while (!s.empty()) {
        do s.pop_back(); while (!s.empty() && ((unsigned char)s.back() & 0xC0) == 0x80);
        if (text_width(s + "...", px, bold) <= maxw) break;
    }
    return s + "...";
}
inline std::vector<std::string> wrap(const std::string &s, int px, int maxw, bool bold = false) {
    std::vector<std::string> out; size_t p = 0;
    while (p <= s.size()) {
        size_t e = s.find('\n', p); if (e == std::string::npos) e = s.size();
        std::string para = s.substr(p, e - p), line;
        size_t q = 0;
        while (q < para.size()) {
            size_t sp = para.find(' ', q); if (sp == std::string::npos) sp = para.size();
            std::string word = para.substr(q, sp - q), cand = line.empty() ? word : line + " " + word;
            if (text_width(cand, px, bold) <= maxw || line.empty()) {
                if (line.empty() && text_width(word, px, bold) > maxw) {   /* one word wider than the box (a path): cut it */
                    std::string part;
                    for (size_t c = 0; c < word.size();) { size_t b = c++; while (c < word.size() && ((unsigned char)word[c] & 0xC0) == 0x80) c++; std::string ch = word.substr(b, c - b); if (text_width(part + ch, px, bold) > maxw && !part.empty()) { out.push_back(part); part.clear(); } part += ch; }
                    line = part;
                } else line = cand;
            } else { out.push_back(line); line = word; }
            q = sp + 1;
        }
        out.push_back(line);
        p = e + 1;
    }
    return out;
}

/* ------------------------------------------------------------------ drawings: SVG paths (M L H V C Q Z, absolute) */
struct Pt { double x, y; };
typedef std::vector<std::vector<Pt>> Lines;
inline Lines path(const char *d, double k, double tx, double ty) {
    Lines out; Pt p{0, 0}; char cmd = 0;
    auto num = [&] { while (*d == ' ' || *d == ',') d++; char *e; double v = strtod(d, &e); d = e; return v; };
    auto add = [&](Pt q) { out.back().push_back({q.x * k + tx, q.y * k + ty}); };
    for (;;) {
        while (*d == ' ' || *d == ',') d++;
        if (!*d) return out;
        if (isalpha((unsigned char)*d)) cmd = *d++;
        if (cmd == 'Z') { if (!out.back().empty()) out.back().push_back(out.back()[0]); continue; }
        if (cmd == 'M') { p.x = num(); p.y = num(); out.emplace_back(); add(p); cmd = 'L'; }
        else if (cmd == 'L') { p.x = num(); p.y = num(); add(p); }
        else if (cmd == 'H') { p.x = num(); add(p); }
        else if (cmd == 'V') { p.y = num(); add(p); }
        else if (cmd == 'C' || cmd == 'Q') {
            Pt a, b, c; a.x = num(); a.y = num(); b.x = num(); b.y = num();
            if (cmd == 'C') { c.x = num(); c.y = num(); }
            else { c = b; b = {c.x + (a.x - c.x) * 2 / 3, c.y + (a.y - c.y) * 2 / 3}; a = {p.x + (a.x - p.x) * 2 / 3, p.y + (a.y - p.y) * 2 / 3}; }
            for (int i = 1; i <= 16; i++) { double t = i / 16.0, u = 1 - t; add({u * u * u * p.x + 3 * u * u * t * a.x + 3 * u * t * t * b.x + t * t * t * c.x, u * u * u * p.y + 3 * u * u * t * a.y + 3 * u * t * t * b.y + t * t * t * c.y}); }
            p = c;
        } else return out;
    }
}
inline uint32_t mix(uint32_t a, uint32_t b, double t) {
    auto ch = [&](int s) { return (uint32_t)((a >> s & 255) * (1 - t) + (b >> s & 255) * t + 0.5) << s; };
    return 0xFF000000 | ch(16) | ch(8) | ch(0);
}
inline void fill(Pic &pic, const Lines &ls, uint32_t c, uint32_t c2 = 0, double x0 = 0, double x1 = 0) {   /* nonzero winding; c2: a gradient from x0 to x1 */
    double top = 1e9, bottom = -1e9; for (auto &l : ls) for (auto &p : l) { top = std::min(top, p.y); bottom = std::max(bottom, p.y); }
    std::vector<double> cov((size_t)pic.w + 1);
    for (int y = std::max(0, (int)top); y <= std::min(pic.h - 1, (int)bottom); y++) {
        std::fill(cov.begin(), cov.end(), 0.0);
        for (int s = 0; s < 4; s++) {
            double sy = y + (s + 0.5) / 4; std::vector<std::pair<double, int>> cross;
            for (auto &l : ls) for (size_t i = 0; i + 1 < l.size(); i++) if ((l[i].y <= sy) != (l[i + 1].y <= sy)) cross.push_back({l[i].x + (sy - l[i].y) / (l[i + 1].y - l[i].y) * (l[i + 1].x - l[i].x), l[i].y < l[i + 1].y ? 1 : -1});
            std::sort(cross.begin(), cross.end()); int wind = 0;
            for (size_t i = 0; i + 1 < cross.size(); i++) if (wind += cross[i].second) {
                double a = std::max(0.0, cross[i].first), b = std::min((double)pic.w, cross[i + 1].first);
                for (int x = (int)a; x < b; x++) cov[(size_t)x] += std::max(0.0, std::min(b, x + 1.0) - std::max(a, (double)x)) / 4;
            }
        }
        for (int x = 0; x < pic.w; x++) if (cov[(size_t)x] > 0) pic.blend(x, y, c2 ? mix(c, c2, std::min(1.0, std::max(0.0, (x - x0) / (x1 - x0)))) : c, (int)(std::min(1.0, cov[(size_t)x]) * 255));
    }
}
inline void stroke(Pic &pic, const Lines &ls, double width, uint32_t c) {   /* round caps and joins */
    for (auto &l : ls) {
        double x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9; for (auto &p : l) { x0 = std::min(x0, p.x); y0 = std::min(y0, p.y); x1 = std::max(x1, p.x); y1 = std::max(y1, p.y); }
        for (int y = std::max(0, (int)(y0 - width)); y <= std::min(pic.h - 1, (int)(y1 + width)); y++) for (int x = std::max(0, (int)(x0 - width)); x <= std::min(pic.w - 1, (int)(x1 + width)); x++) {
            double best = 1e9;
            for (size_t i = 0; i + 1 < l.size(); i++) {
                double dx = l[i + 1].x - l[i].x, dy = l[i + 1].y - l[i].y, n = dx * dx + dy * dy, px = x + 0.5 - l[i].x, py = y + 0.5 - l[i].y, t = n ? std::min(1.0, std::max(0.0, (px * dx + py * dy) / n)) : 0;
                best = std::min(best, (px - t * dx) * (px - t * dx) + (py - t * dy) * (py - t * dy));
            }
            pic.blend(x, y, c, (int)(std::min(1.0, std::max(0.0, width / 2 - std::sqrt(best) + 0.5)) * 255));
        }
    }
}
inline Lines round_outline(double x, double y, double w, double h, double r) {   /* a point every pixel or so */
    std::vector<Pt> o; r = std::min(r, std::min(w, h) / 2);
    auto side = [&](double ax, double ay, double bx, double by) { int n = std::max(1, (int)std::hypot(bx - ax, by - ay)); for (int i = 0; i < n; i++) o.push_back({ax + (bx - ax) * i / n, ay + (by - ay) * i / n}); };
    auto corner = [&](double cx, double cy, double from) { int n = std::max(4, (int)(r * 1.6)); for (int i = 0; i < n; i++) { double a = (from + 90.0 * i / n) * 3.14159265 / 180; o.push_back({cx + r * std::cos(a), cy + r * std::sin(a)}); } };
    side(x + r, y, x + w - r, y); corner(x + w - r, y + r, 270); side(x + w, y + r, x + w, y + h - r); corner(x + w - r, y + h - r, 0);
    side(x + w - r, y + h, x + r, y + h); corner(x + r, y + h - r, 90); side(x, y + h - r, x, y + r); corner(x + r, y + r, 180); o.push_back(o[0]);
    return {o};
}
/* how an app goes, as the sprout of the logo: two leaves, it works; one, with problems; a bent stem, it does not start; a seed, nobody has said */
inline void sprout(Pic &pic, double x, double y, double size, known::State st, uint32_t c) {
    double k = size / 24;
    if (st == known::UNKNOWN) { pic.round((int)(x + 8 * k), (int)(y + 8 * k), (int)(8 * k), (int)(8 * k), (int)(4 * k), c); return; }
    if (st == known::NO) { stroke(pic, path("M12 21V12C12 8 9 6.5 6 9.5", k, x, y), 2.2 * k, c); return; }
    if (st == known::WORKS) fill(pic, path("M12 13C7 13 4 10 3.5 5.5C8.5 5.5 12 8 12 13Z", k, x, y), c);
    fill(pic, path("M12 11C12.4 6.6 15.5 4 20.5 4.2C20.2 9 17 11.6 12 11Z", k, x, y), c);
    stroke(pic, path("M12 21V11", k, x, y), 1.9 * k, c);
}
inline void logo(Pic &pic, double x, double y, double h) {   /* docs/images/logo.svg */
    double k = h / 134, g = 0.68182 * k, ax = x - 22 * k, ay = y + (30.91 - 48) * k, bx = x + 248.45 * k, by = y + (170 - 48) * k, w = 13 * g; y -= 48 * k;
    stroke(pic, path("M170 74 C150 56 96 58 94 92 C92 126 166 122 164 162 C162 198 104 202 84 180", g, ax, ay), w, 0xFF1F9D6B);
    fill(pic, path("M170 74 C172 52 188 38 210 38 C208 60 192 74 170 74Z", g, ax, ay), 0xFF7EE08A);
    fill(pic, path("M84 180 C76 194 62 200 46 198 C50 182 64 174 84 180Z", g, ax, ay), 0xFF1F9D6B);
    static const char *const letters[] = {
        "M166.8 86.9Q181.9 86.9 191.7 94.4Q201.6 101.9 204.4 114.8H193.2Q191.1 106 184.1 100.9Q177.1 95.9 166.8 95.9Q158.5 95.9 151.9 99.7Q145.3 103.4 141.5 110.8Q137.7 118.3 137.7 129.1Q137.7 139.9 141.5 147.4Q145.3 154.9 151.9 158.6Q158.5 162.4 166.8 162.4Q177.1 162.4 184.1 157.3Q191.1 152.3 193.2 143.3H204.4Q201.6 155.9 191.7 163.6Q181.8 171.2 166.8 171.2Q155.2 171.2 146.2 166Q137.2 160.9 132.1 151.3Q127 141.8 127 129.1Q127 116.3 132.1 106.8Q137.2 97.3 146.2 92.1Q155.2 86.9 166.8 86.9Z",
        "M291.1 129.1Q291.1 116.3 296.5 106.8Q301.9 97.3 311.2 92.1Q320.5 86.9 332.1 86.9Q343.6 86.9 353 92.1Q362.4 97.3 367.7 106.8Q373 116.3 373 129.1Q373 141.7 367.6 151.3Q362.2 160.9 352.8 166Q343.3 171.2 331.8 171.2Q320.2 171.2 311 166Q301.8 160.9 296.4 151.3Q291.1 141.8 291.1 129.1ZM362.2 129.1Q362.2 118.3 358 110.8Q353.8 103.4 346.9 99.7Q340 96.1 331.9 96.1Q323.8 96.1 316.9 99.7Q310 103.4 305.9 110.8Q301.8 118.3 301.8 129.1Q301.8 139.9 305.9 147.3Q310 154.7 316.8 158.4Q323.7 162.1 331.8 162.1Q339.9 162.1 346.8 158.4Q353.7 154.7 357.9 147.3Q362.2 139.9 362.2 129.1Z",
        "M462.4 122V170H452.1V123.2Q452.1 109.9 445.4 102.8Q438.7 95.8 427.2 95.8Q415.3 95.8 408.3 103.3Q401.2 110.8 401.2 125.3V170H390.7V88.1H401.2V102.1Q405.1 94.6 412.5 90.6Q419.8 86.6 429.1 86.6Q443.8 86.6 453.1 95.7Q462.4 104.8 462.4 122Z"};
    for (auto *d : letters) fill(pic, path(d, k, x, y), 0xFF1F9D6B, 0xFF5FD38A, x + 10 * k, x + 472 * k);
    stroke(pic, path("M0 -6.5 V-114.6", g, bx, by), w, 0xFF24C27A);
    fill(pic, path("M0 -112.6 C-22 -112.6 -38 -126.6 -40 -150.6 C-16 -150.6 -1 -134.6 0 -112.6Z", g, bx, by), 0xFF7EE08A);
    fill(pic, path("M0 -122.6 C2 -146.6 18 -162.6 42 -160.6 C40 -136.6 22 -122.6 0 -122.6Z", g, bx, by), 0xFF1F9D6B);
}

/* ------------------------------------------------------------------ icons */
struct Icon { int w = 0, h = 0; std::vector<uint32_t> px; };   /* straight ARGB */
inline void draw_icon(Pic &pic, const Icon &ic, int x, int y, int size) {   /* scaled to size x size, averaging the source pixels under each one */
    if (ic.w * 2 < size) { x += size / 2 - ic.w; y += size / 2 - ic.w; size = ic.w * 2; }   /* a small icon is not blown up */
    for (int j = 0; j < size; j++) for (int i = 0; i < size; i++) {
        int x0 = i * ic.w / size, x1 = std::max(x0 + 1, (i + 1) * ic.w / size), y0 = j * ic.h / size, y1 = std::max(y0 + 1, (j + 1) * ic.h / size);
        uint64_t a = 0, r = 0, g = 0, b = 0, n = 0;
        for (int sy = y0; sy < y1 && sy < ic.h; sy++) for (int sx = x0; sx < x1 && sx < ic.w; sx++) {
            uint32_t c = ic.px[(size_t)sy * ic.w + sx], ca = c >> 24;
            a += ca; r += (c >> 16 & 255) * ca; g += (c >> 8 & 255) * ca; b += (c & 255) * ca; n++;
        }
        if (!n || !a) continue;
        pic.blend(x + i, y + j, (uint32_t)(r / a) << 16 | (uint32_t)(g / a) << 8 | (uint32_t)(b / a), (int)(a / n));
    }
}
/* the color behind an app: that of its icon's vivid parts that most agree in hue (two opposite ones would make a grey), as light (or as dark) as text
 * on it needs */
inline uint32_t tint(const Icon &ic) {
    double sum[14][4] = {};   /* r, g, b, weight: twelve hues, in a ring with one more at each end; [0] greys too */
    for (size_t i = 0; i < ic.px.size(); i += 1 + ic.px.size() / 20000) {
        uint32_t p = ic.px[i]; if ((p >> 24) < 128) continue;
        double c[3] = {(p >> 16 & 255) / 255.0, (p >> 8 & 255) / 255.0, (p & 255) / 255.0}, hi = std::max({c[0], c[1], c[2]}), v = hi - std::min({c[0], c[1], c[2]}), w = 0.02 + v * v;
        double hue = v <= 0 ? 0 : hi == c[0] ? std::fmod((c[1] - c[2]) / v + 6, 6) : hi == c[1] ? (c[2] - c[0]) / v + 2 : (c[0] - c[1]) / v + 4;
        double *b = sum[1 + std::min(11, (int)(hue * 2))]; for (int k = 0; k < 3; k++) b[k] += c[k] * w;
        b[3] += w;
    }
    memcpy(sum[0], sum[12], sizeof sum[0]); memcpy(sum[13], sum[1], sizeof sum[0]); int best = 1;
    auto around = [&](int b, int k) { return sum[b - 1][k] + sum[b][k] + sum[b + 1][k]; };
    for (int b = 2; b < 13; b++) if (around(b, 3) > around(best, 3)) best = b;
    double r = around(best, 0), g = around(best, 1), b = around(best, 2), n = around(best, 3);
    if (!n) return is_dark() ? 0xFF1F4A37 : 0xFFBFE6CC;   /* no icon: Scion's green */
    r /= n; g /= n; b /= n;
    double hi = std::max({r, g, b}), lo = std::min({r, g, b}), L = (hi + lo) / 2, sat = hi > lo ? (hi - lo) / (1 - std::fabs(2 * L - 1) + 1e-9) : 0;
    double to = is_dark() ? 0.25 : 0.86, want = std::min(sat, is_dark() ? 0.55 : 0.8) * (1 - std::fabs(2 * to - 1)), k = hi > lo ? want / (hi - lo) : 0;
    auto ch = [&](double v) { return (uint32_t)(std::min(1.0, std::max(0.0, to + (v - (hi + lo) / 2) * k)) * 255 + 0.5); };
    return 0xFF000000 | ch(r) << 16 | ch(g) << 8 | ch(b);
}

/* ------------------------------------------------------------------ what the window shows */
struct App { std::string id, name, version; Icon icon; bool universal = false, fixes = false; int arch = 0; uint32_t color = 0; };   /* arch: 0 as it comes, 1 Intel, 2 Apple Silicon */
struct Row { std::string text, note; bool on, can; std::string id; };   /* a new version to tick; can: false, it only says so; id: the app's, "" Scion's */
struct Updates { std::string title, text, ok, close; std::vector<Row> rows; int top = 0, percent = -1; };
enum Page { AN_APP, NEW_VERSIONS, GET_APPS, SETTINGS_PAGE };
struct State { std::vector<App> apps; int sel = 0, top = 0, hover = 0, focus = 0; Page page = AN_APP; Updates upd; int get_top = 0, getting = -1, got = 0; };   /* top, get_top: the first in sight; hover, focus: an act; getting: the one of catalog.h that is on its way, got: how much, in % */
inline State G;
enum Act { OPEN = 10, MORE, ARCH, ARCH_LAST = ARCH + 2, FIX, LOG, REPORT, GET, ADD, RUN_FILE, UPDATES, UPD_OK, UPD_CLOSE, COMPAT, SETTINGS, SET_GLASS, ROW = 1000, OFFER_ = 2000, APP = 5000 };
enum Kind { SIDE_APP, SIDE, PRIMARY, ROUND_, SEGMENT, CHIP, QUIET, LINK, TICK, OFFER, ROUND_TEXT, SWITCH };
struct Hit { int act, x, y, w, h; std::string label; Kind kind; bool on = false; std::string say = ""; };   /* say: for a screen reader, when the label is not enough */

inline std::string T(const char *en) { return i18n::tr8(en); }
inline std::string Tf(const char *en, std::initializer_list<std::string> args) {   /* each %s, in order */
    std::string s = T(en); size_t p = 0;
    for (auto &a : args) if ((p = s.find("%s", p)) != std::string::npos) { s.replace(p, 2, a); p += a.size(); }
    return s;
}
inline App *chosen() { return G.sel >= 0 && G.sel < (int)G.apps.size() ? &G.apps[(size_t)G.sel] : nullptr; }
inline known::State state_of(const App &a) { const known::App *k = known::find(a.id); return k ? k->state : known::UNKNOWN; }
inline std::string label_of(known::State s) { return T(s == known::UNKNOWN ? "Not tried yet" : known::label(s)); }
inline uint32_t color_of(known::State s) { return s == known::WORKS ? C.green : s == known::PROBLEMS ? C.amber : s == known::NO ? C.red : C.border; }
inline bool welcome() { return G.apps.empty() && G.page == AN_APP; }

/* sizes that the drawing and the clicks share */
struct Geo { int side, x, w, pad, head, icon, list, rows; };
inline Geo geo(int W, int H) {
    Geo g; g.side = px_(264); g.pad = W < px_(920) ? px_(28) : px_(44); g.x = g.side + g.pad; g.w = W - g.x - g.pad;
    g.head = std::max(px_(176), std::min(px_(286), H * 45 / 100)); g.icon = g.head * 55 / 100;
    g.list = px_(70); g.rows = std::max(1, (H - g.list - px_(245)) / px_(56));
    return g;
}
inline const char OFFERS_TEXT[] = "They work with Scion. Each one comes from its author, in the version that was tried, and is checked before it is added.";
inline std::string note_of(const App &a) {
    const known::App *k = known::find(a.id); known::State s = state_of(a);
    return T(s == known::UNKNOWN ? "Nobody has said yet how it goes with Scion. Open it and see." : s == known::NO ? "It needs something Scion does not have yet. A report helps to add it." : *k->note ? k->note : "There is no problem with it that we know of.");
}
inline void app_in_sight(int H) { int n = geo(0, H).rows; if (G.sel < G.top) G.top = G.sel; if (G.sel >= G.top + n) G.top = G.sel - n + 1; G.top = std::max(0, std::min(G.top, (int)G.apps.size() - n)); }
inline int rows_y(int W, int H) { Geo g = geo(W, H); return px_(44) + (int)wrap(G.upd.title, px_(32), g.w, true).size() * px_(40) + px_(8) + (int)wrap(G.upd.text, px_(15), g.w).size() * px_(23) + px_(20); }
inline int rows_shown(int W, int H) { return std::min((int)G.upd.rows.size(), std::max(1, (H - px_(100) - rows_y(W, H)) / px_(76))); }

/* the page of apps to get */
inline const App *have(const catalog::Item &i) { for (auto &a : G.apps) if (a.id == i.id) return &a; return nullptr; }
inline int offers_y(int W, int H) { Geo g = geo(W, H); return px_(94) + (int)wrap(T(OFFERS_TEXT), px_(15), g.w).size() * px_(23) + px_(16); }
inline int offers_shown(int W, int H) { return std::min((int)catalog::all().size(), std::max(1, (H - px_(76) - offers_y(W, H)) / px_(76))); }

/* the clear pixels at the left of an icon drawn at a size */
inline int clear_left(const Icon &ic, int size) {
    for (int x = 0; x < ic.w / 4; x++) for (int y = ic.h / 4; y < ic.h * 3 / 4; y++) if ((ic.px[(size_t)y * (size_t)ic.w + (size_t)x] >> 24) > 128) return x * size / ic.w;
    return 0;
}
/* everything that can be clicked, in the order Tab goes */
inline std::vector<Hit> hits(int W, int H) {
    std::vector<Hit> out; Geo g = geo(W, H); const int fs = px_(14);
    if (welcome()) {
        int x = px_(84), y = H / 2 + px_(56), w1 = text_width(T("Get apps"), px_(16), true) + px_(60), w2 = text_width(T("Choose a file"), px_(15), true) + px_(48), w3 = text_width(T("Run a file once"), px_(15));
        out.push_back({GET, x, y, w1, px_(50), T("Get apps"), PRIMARY}); x += w1 + px_(14);
        out.push_back({ADD, x, y, w2, px_(50), T("Choose a file"), ROUND_TEXT}); x += w2 + px_(24);
        out.push_back({RUN_FILE, x, y + px_(3), w3, px_(44), T("Run a file once"), LINK});
        int r = W - px_(24);
        for (auto [act, en] : {std::pair<int, const char *>{REPORT, "Report a problem"}, {UPDATES, "Updates"}, {SETTINGS, "Settings"}}) { int w = text_width(T(en), fs, true) + px_(32); r -= w; out.push_back({act, r, px_(18), w, px_(44), T(en), QUIET}); }
        return out;
    }
    G.top = std::max(0, std::min(G.top, (int)G.apps.size() - g.rows));
    for (int i = G.top; i < std::min((int)G.apps.size(), G.top + g.rows); i++) {
        const App &a = G.apps[(size_t)i];
        out.push_back({APP + i, px_(12), g.list + (i - G.top) * px_(56), g.side - px_(24), px_(54), a.name, SIDE_APP, i == G.sel && G.page == AN_APP, a.name + ", " + label_of(state_of(a))});
    }
    int sy = H - px_(235);
    for (auto [act, en] : {std::pair<int, const char *>{GET, "Get apps"}, {ADD, "Add an app"}, {RUN_FILE, "Run a file once"}, {UPDATES, "Updates"}, {SETTINGS, "Settings"}}) { out.push_back({act, px_(12), sy, g.side - px_(24), px_(44), T(en), SIDE, (act == UPDATES && G.page == NEW_VERSIONS) || (act == SETTINGS && G.page == SETTINGS_PAGE) || (act == GET && G.page == GET_APPS)}); sy += px_(45); }
    if (G.page == NEW_VERSIONS) {
        if (!G.upd.rows.empty()) {
            int n = rows_shown(W, H), y = rows_y(W, H); G.upd.top = std::max(0, std::min(G.upd.top, (int)G.upd.rows.size() - n));
            for (int i = G.upd.top; i < G.upd.top + n; i++) { const Row &r = G.upd.rows[(size_t)i]; out.push_back({ROW + i, g.x, y + (i - G.upd.top) * px_(76), g.w, px_(76), r.text, TICK, r.on, r.text + ", " + r.note}); }
        }
        int x = g.x, y = H - px_(78);
        if (!G.upd.ok.empty()) { int w = text_width(G.upd.ok, px_(16), true) + px_(64); out.push_back({UPD_OK, x, y, w, px_(50), G.upd.ok, PRIMARY}); x += w + px_(12); }
        if (!G.upd.close.empty()) out.push_back({UPD_CLOSE, x, y, text_width(G.upd.close, fs, true) + px_(44), px_(50), G.upd.close, G.upd.ok.empty() ? CHIP : QUIET});
        return out;
    }
    if (G.page == GET_APPS) {
        const auto &all = catalog::all(); int n = offers_shown(W, H), y = offers_y(W, H); G.get_top = std::max(0, std::min(G.get_top, (int)all.size() - n));
        for (int i = G.get_top; i < G.get_top + n; i++) {
            const auto &o = all[(size_t)i]; std::string get = i == G.getting ? std::to_string(G.got) + " %" : have(o) ? T("Open") : T("Get");
            out.push_back({OFFER_ + i, g.x, y + (i - G.get_top) * px_(76), g.w, px_(76), get, OFFER, false, std::string(o.name) + ", " + T(o.what) + ", " + get});
        }
        out.push_back({COMPAT, g.x, H - px_(60), text_width(T("See which apps work"), px_(15)), px_(44), T("See which apps work"), LINK});
        return out;
    }
    if (G.page == SETTINGS_PAGE) { out.push_back({SET_GLASS, g.x, px_(104), g.w, px_(84), T("Glass look"), SWITCH, GLASS}); return out; }
    const App *a = chosen(); if (!a) return out;
    int x = g.x + g.icon + px_(34), y = g.head / 2 + px_(24), w = text_width(T("Open"), px_(16), true) + px_(76);
    out.push_back({OPEN, x, y, w, px_(48), T("Open"), PRIMARY}); out.push_back({MORE, x + w + px_(12), y, px_(48), px_(48), T("More"), ROUND_});
    y = g.head + px_(H < px_(600) ? 20 : 30) + px_(30) + std::max(1, (int)wrap(note_of(*a), px_(15), g.w - px_(50)).size()) * px_(23) + px_(H < px_(600) ? 14 : 22) * 2;
    if (a->universal) {
        const char *en[3] = {"Automatic", "Intel", "Apple Silicon"}; int all = px_(8), ws[3];
        for (int i = 0; i < 3; i++) all += ws[i] = text_width(T(en[i]), fs) + px_(36);
        int bx = g.x + g.w - all + px_(4);
        for (int i = 0; i < 3; i++) { out.push_back({ARCH + i, bx, y + px_(4), ws[i], px_(42), T(en[i]), SEGMENT, a->arch == i}); bx += ws[i]; }
        y += px_(50) + px_(H < px_(600) ? 14 : 22);
    }
    x = g.x;
    for (auto [act, en] : {std::pair<int, const char *>{FIX, a->fixes ? "Remove the fixes" : "Try with fixes"}, {LOG, "Show its log"}, {REPORT, "Report a problem"}}) {
        int cw = text_width(T(en), fs) + px_(36); if (x > g.x && x + cw > g.x + g.w) { x = g.x; y += px_(50); }
        out.push_back({act, x, y, cw, px_(42), T(en), CHIP}); x += cw + px_(10);
    }
    return out;
}
inline int hit_at(int W, int H, int mx, int my) { for (auto &h : hits(W, H)) if (mx >= h.x && my >= h.y && mx < h.x + h.w && my < h.y + h.h) return h.act; return 0; }

/* ------------------------------------------------------------------ drawing it */
inline void letter_or_icon(Pic &pic, const App &a, int x, int y, int size, uint32_t color = 0xFF1B7F56) {
    if (!a.icon.px.empty()) { draw_icon(pic, a.icon, x, y, size); return; }
    int m = size / 12; pic.round(x + m, y + m, size - 2 * m, size - 2 * m, size / 5, color);   /* no icon in the bundle: a green square with the app's first letter */
    std::string ini = a.name.empty() ? "?" : a.name.substr(0, 1);
    while (ini.size() < a.name.size() && ((unsigned char)a.name[ini.size()] & 0xC0) == 0x80) ini += a.name[ini.size()];
    text(pic, x + (size - text_width(ini, size / 2, true)) / 2, y + size / 2, ini, size / 2, 0xFFFFFFFF, true);
}
inline void draw_hit(Pic &pic, const Hit &h) {
    const bool hot = h.act == G.hover; const int fs = px_(14), mid = h.y + h.h / 2; int r = h.h / 2;
    auto centered = [&](int px, uint32_t c, bool bold) { std::string l = ellipsize(h.label, px, h.w - px_(12), bold); text(pic, h.x + (h.w - text_width(l, px, bold)) / 2, mid, l, px, c, bold); };
    auto back = [&](const Hit &b, int radius, bool lit) { if (GLASS) glass(pic, b.x, b.y, b.w, b.h, radius, 0, lit); else pic.round(b.x, b.y, b.w, b.h, radius, 0xFFFFFFFF, 0, is_dark() ? (lit ? 70 : 36) : (lit ? 230 : 150)); };
    switch (h.kind) {
    case SIDE_APP: {
        r = px_(12); const App &a = G.apps[(size_t)(h.act - APP)]; known::State s = state_of(a);
        if (h.on || hot) pic.round(h.x, h.y, h.w, h.h, r, h.on ? C.sel : C.hover, 0, GLASS ? h.on ? 235 : 170 : 255);
        letter_or_icon(pic, a, h.x + px_(10), mid - px_(19), px_(38));
        text(pic, h.x + px_(59), mid, ellipsize(a.name, fs, h.w - px_(59 + 38), true), fs, C.ink, true);
        sprout(pic, h.x + h.w - px_(31), mid - px_(10), px_(20), s, color_of(s));
        break; }
    case SIDE: {
        r = px_(12); if (h.on || hot) pic.round(h.x, h.y, h.w, h.h, r, h.on ? C.sel : C.hover, 0, GLASS ? h.on ? 235 : 170 : 255);
        double k = px_(20) / 24.0, x = h.x + px_(12), y = mid - px_(10);
        stroke(pic, path(h.act == GET ? "M12 4V15M7 10.5L12 15.5L17 10.5M5 20H19" : h.act == ADD ? "M12 5V19M5 12H19" : h.act == RUN_FILE ? "M8 5L18 12L8 19Z" : h.act == SETTINGS ? "M4 7H13M19 7H20M4 17H5M11 17H20M13 7L14 5H18L19 7L18 9H14ZM5 17L6 15H10L11 17L10 19H6Z" : "M20 11C19 6.5 15.5 4 12 4C7.5 4 4 7.5 4 12C4 16.5 7.5 20 12 20C14.5 20 16.5 19 17.7 17.3M20 5V11H14", k, x, y), 2 * k, C.green);
        text(pic, h.x + px_(44), mid, ellipsize(h.label, fs, h.w - px_(h.act == UPDATES ? 84 : 52)), fs, C.ink);
        if (size_t n = G.upd.rows.size(); h.act == UPDATES && n && G.upd.percent < 0) { std::string t = std::to_string(n); int w = std::max(px_(24), text_width(t, px_(13), true) + px_(12)); pic.round(h.x + h.w - w - px_(9), mid - px_(12), w, px_(24), px_(12), C.green); text(pic, h.x + h.w - px_(9) - (w + text_width(t, px_(13), true)) / 2, mid, t, px_(13), C.bg, true); }
        break; }
    case PRIMARY: if (GLASS) glass(pic, h.x, h.y, h.w, h.h, r, hot ? mix(C.primary, C.green, 0.45) : C.primary); else pic.round(h.x, h.y, h.w, h.h, r, hot ? mix(C.primary, C.green, 0.45) : C.primary); centered(px_(16), C.on_primary, true); break;
    case ROUND_:
        back(h, r, hot);
        for (int i = -1; i < 2; i++) pic.round(h.x + h.w / 2 + i * px_(7) - px_(2), mid - px_(2), px_(4), px_(4), px_(2), C.ink);
        break;
    case ROUND_TEXT: back(h, r, hot); centered(px_(15), C.ink, true); break;
    case SEGMENT: r = px_(10); if (h.on || hot) pic.round(h.x, h.y, h.w, h.h, r, h.on ? C.sel : C.hover, 0, GLASS ? h.on ? 235 : 170 : 255); centered(fs, C.ink, h.on); break;
    case CHIP: if (GLASS) back(h, r, hot); else pic.round(h.x, h.y, h.w, h.h, r, hot ? C.side : C.bg, C.border); centered(fs, C.ink, false); break;
    case QUIET: if (hot) pic.round(h.x, h.y, h.w, h.h, r, 0xFF808080, 0, 40); centered(fs, C.ink, true); break;
    case LINK: r = px_(6); text(pic, h.x, mid, h.label, px_(15), C.ink); pic.rect(h.x, mid + px_(10), h.w, std::max(1, px_(hot ? 2 : 1)), C.ink); break;
    case SWITCH: {
        r = px_(12); int w = px_(50), t = px_(28), x = h.x + h.w - w - px_(20), y = mid - t / 2; if (GLASS) glass(pic, h.x, h.y, h.w, h.h, r = px_(16)); else pic.round(h.x, h.y, h.w, h.h, r = px_(16), hot ? C.hover : C.side);
        text(pic, h.x + px_(20), mid - px_(13), h.label, px_(16), C.ink, true); text(pic, h.x + px_(20), mid + px_(13), ellipsize(T("Buttons, bars and side panels like glass, in every app"), fs, h.w - w - px_(56)), fs, C.soft);
        pic.round(x, y, w, t, t / 2, h.on ? C.green : C.border); pic.round(h.on ? x + w - t + px_(3) : x + px_(3), y + px_(3), t - px_(6), t - px_(6), t / 2, h.on ? C.bg : 0xFFFFFFFF);
        break; }
    case TICK: {
        r = px_(12); const Row &w = G.upd.rows[(size_t)(h.act - ROW)]; int is = px_(48), tx = h.x + is + px_(18), room = h.x + h.w - px_(52) - tx, b = px_(24), bx = h.x + h.w - px_(10) - b, by = mid - b / 2;
        pic.rect(h.x, h.y, h.w, 1, C.line); if (hot && w.can) pic.round(h.x, h.y + px_(4), h.w, h.h - px_(8), r, C.side);
        for (auto &a : G.apps) if (a.id == w.id) letter_or_icon(pic, a, h.x + px_(4), mid - is / 2, is);
        if (w.id.empty()) { pic.round(h.x + px_(8), mid - px_(20), px_(40), px_(40), px_(9), 0xFF16202B); sprout(pic, h.x + px_(14), mid - px_(15), px_(28), known::WORKS, 0xFF5FD38A); }
        text(pic, tx, mid - px_(12), ellipsize(w.text, px_(16), room, true), px_(16), w.can ? C.ink : C.soft, true); text(pic, tx, mid + px_(13), ellipsize(w.note, fs, room), fs, w.on || !w.can ? C.soft : C.amber);
        if (w.can) { pic.round(bx, by, b, b, px_(6), w.on ? C.green : C.bg, w.on ? C.green : C.soft); if (w.on) stroke(pic, path("M6 12.5L10.5 17L18.5 7.5", b / 24.0, bx, by), px_(3), C.bg); }
        break; }
    case OFFER: {
        r = px_(12); const auto &o = catalog::all()[(size_t)(h.act - OFFER_)]; const App *mine = have(o); int is = px_(48), tx = h.x + is + px_(18), bw = std::max(px_(84), text_width(h.label, fs, true) + px_(36)), bx = h.x + h.w - bw - px_(4), room = bx - px_(14) - tx;
        pic.rect(h.x, h.y, h.w, 1, C.line); App a; a.name = o.name; letter_or_icon(pic, mine ? *mine : a, h.x + px_(4), mid - is / 2, is, o.color);
        text(pic, tx, mid - px_(12), ellipsize(o.name, px_(16), room, true), px_(16), C.ink, true); text(pic, tx, mid + px_(13), ellipsize(T(o.what), fs, room), fs, C.soft);
        const bool busy = h.act - OFFER_ == G.getting; pic.round(bx, mid - px_(20), bw, px_(40), px_(20), busy ? C.side : mine ? (hot ? C.side : C.bg) : hot ? mix(C.primary, C.green, 0.45) : C.primary, mine && !busy ? C.border : 0);
        text(pic, bx + (bw - text_width(h.label, fs, true)) / 2, mid, h.label, fs, busy || mine ? C.ink : C.on_primary, true);
        break; }
    }
    if (h.act == G.focus) stroke(pic, round_outline(h.x - px_(3), h.y - px_(3), h.w + px_(6), h.h + px_(6), r + px_(3)), std::max(2, px_(2)), C.green);
}
inline void draw(Pic &pic) {
    const int W = pic.w, H = pic.h; Geo g = geo(W, H); pic.rect(0, 0, W, H, C.bg);
    if (welcome()) {
        pic.rect(0, 0, W, H, C.mint); logo(pic, px_(30), px_(22), px_(34));
        Lines o = round_outline(px_(26), px_(76), W - px_(52), H - px_(102), px_(28)), dash; const int on = px_(9), gap = px_(7);
        for (size_t i = 0; i + (size_t)on < o[0].size(); i += (size_t)(on + gap)) dash.push_back(std::vector<Pt>(o[0].begin() + (long)i, o[0].begin() + (long)i + on));
        stroke(pic, dash, px_(3), C.green);
        const bool plant = W >= px_(900); int room = W - px_(168) - (plant ? px_(280) : 0), y = H / 2 - px_(6);
        auto say = wrap(T("A .dmg, an .app or a .zip, and Scion adds it to your menu of apps. Have none? Get one of those that work."), px_(17), std::min(room, px_(470))); auto big = wrap(T("Drop a Mac app here"), px_(42), room, true);
        y -= (int)say.size() * px_(26) - px_(26); int by = y - px_(38) - (int)(big.size() - 1) * px_(48);
        for (auto &l : big) { text(pic, px_(84), by, l, px_(42), C.ink, true); by += px_(48); }
        for (auto &l : say) { text(pic, px_(84), y + px_(8), l, px_(17), C.on_mint); y += px_(26); }
        if (plant) sprout(pic, W - px_(350), H / 2 - px_(110), px_(270), known::WORKS, C.green);
    } else {
        if (GLASS) {   /* the color of the page comes down behind everything, and the list of apps floats over it */
            const uint32_t c = G.page == AN_APP && chosen() ? (chosen()->color ? chosen()->color : tint(chosen()->icon)) : C.mint;
            for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) pic.px[(size_t)y * (size_t)W + (size_t)x] = 0xFF000000 | mix(c, C.bg, std::min(0.78, std::max(0.0, (y + x * 0.25) / (H * 1.05) - 0.12)));
            glass(pic, px_(6), px_(6), g.side - px_(12), H - px_(12), px_(18));
        } else pic.rect(0, 0, g.side, H, C.side);
        logo(pic, px_(20), px_(21), px_(30));
        if (int n = (int)G.apps.size(); n > g.rows) { int all = g.rows * px_(56); pic.round(g.side - px_(8), g.list + all * G.top / n, px_(4), all * g.rows / n, px_(2), C.border); }
    }
    const App *a = chosen();
    if (G.page == NEW_VERSIONS) {
        int y = px_(44) + px_(18);
        for (auto &l : wrap(G.upd.title, px_(32), g.w, true)) { text(pic, g.x, y, l, px_(32), C.ink, true); y += px_(40); }
        y += px_(2); for (auto &l : wrap(G.upd.text, px_(15), g.w)) { text(pic, g.x, y, l, px_(15), C.soft); y += px_(23); }
        if (G.upd.percent >= 0) { pic.round(g.x, y + px_(10), g.w, px_(8), px_(4), C.side); pic.round(g.x, y + px_(10), std::max(px_(8), g.w * G.upd.percent / 100), px_(8), px_(4), C.green); }
        if (int n = (int)G.upd.rows.size(), v = n ? rows_shown(W, H) : 0; v < n) { int all = v * px_(76); pic.round(W - px_(12), rows_y(W, H) + all * G.upd.top / n, px_(4), all * v / n, px_(2), C.border); }
    } else if (G.page == GET_APPS) {
        text(pic, g.x, px_(62), ellipsize(T("Get apps"), px_(32), g.w, true), px_(32), C.ink, true);
        int y = px_(104); for (auto &l : wrap(T(OFFERS_TEXT), px_(15), g.w)) { text(pic, g.x, y, l, px_(15), C.soft); y += px_(23); }
        if (int n = (int)catalog::all().size(), v = offers_shown(W, H); v < n) { int all = v * px_(76); pic.round(W - px_(12), offers_y(W, H) + all * G.get_top / n, px_(4), all * v / n, px_(2), C.border); }
    } else if (G.page == SETTINGS_PAGE) {
        text(pic, g.x, px_(62), T("Settings"), px_(32), C.ink, true);
    } else if (a) {
        if (!GLASS) pic.rect(g.side, 0, W - g.side, g.head, a->color ? a->color : tint(a->icon));
        int gone = clear_left(a->icon, g.icon); letter_or_icon(pic, *a, g.x - gone, (g.head - g.icon) / 2, g.icon);   /* what is seen of it starts where the text under it does */
        int x = g.x + g.icon + px_(34), room = W - g.pad - x, big = px_(40); while (big > px_(24) && text_width(a->name, big, true) > room) big -= px_(4);
        text(pic, x, g.head / 2 - px_(38), ellipsize(a->name, big, room, true), big, C.ink, true);
        if (!a->version.empty()) text(pic, x, g.head / 2 - px_(2), Tf("Version %s", {a->version}), px_(15), mix(C.ink, C.soft, 0.4));
        known::State s = state_of(*a); int y = g.head + px_(H < px_(600) ? 20 : 30);
        sprout(pic, g.x, y - px_(3), px_(34), s, color_of(s)); text(pic, g.x + px_(50), y + px_(11), label_of(s), px_(19), C.ink, true);
        y += px_(40); for (auto &l : wrap(note_of(*a), px_(15), g.w - px_(50))) { text(pic, g.x + px_(50), y, l, px_(15), C.soft); y += px_(23); }
        if (a->universal) {
            y += px_(H < px_(600) ? 14 : 22) - px_(10); pic.rect(g.x, y, g.w, 1, C.line);
            int x0 = 0, x1 = 0, yy = 0; for (auto &h : hits(W, H)) if (h.kind == SEGMENT) { if (!x0) x0 = h.x; x1 = h.x + h.w; yy = h.y; }
            if (GLASS) glass(pic, x0 - px_(4), yy - px_(4), x1 - x0 + px_(8), px_(50), px_(14)); else pic.round(x0 - px_(4), yy - px_(4), x1 - x0 + px_(8), px_(50), px_(14), C.side); text(pic, g.x, yy + px_(21), ellipsize(T("Version that opens"), px_(15), x0 - g.x - px_(16)), px_(15), C.ink);
        }
    }
    for (auto &h : hits(W, H)) draw_hit(pic, h);
}
inline bool save_bmp(const Pic &pic, const char *file) {   /* SCION_LIBRARY_SHOT */
    FILE *f = fopen(file, "wb"); if (!f) return false;
    std::string b((size_t)54 + (size_t)pic.w * pic.h * 4, 0); auto put = [&](size_t at, uint32_t v) { memcpy(&b[at], &v, 4); };
    b[0] = 'B'; b[1] = 'M'; put(2, (uint32_t)b.size()); put(10, 54); put(14, 40); put(18, (uint32_t)pic.w); put(22, (uint32_t)-pic.h); b[26] = 1; b[28] = 32;
    memcpy(&b[54], pic.px, b.size() - 54); bool ok = fwrite(b.data(), 1, b.size(), f) == b.size(); return fclose(f) == 0 && ok;
}
/* draws once, saves it, says whether it looks drawn */
inline int shot(Pic &pic, const char *file) {
    draw(pic); size_t ink = 0; for (size_t i = 0; i < (size_t)pic.w * pic.h; i++) if ((pic.px[i] & 0xFFFFFF) != (C.bg & 0xFFFFFF)) ink++;
    bool saved = save_bmp(pic, file);
    if (!saved || ink < 1000) { fprintf(stderr, "scion: the library window was not drawn (saved %d, %zu pixels)\n", (int)saved, ink); return 1; }
    printf("LIBRARY WINDOW OK %zu app%s, %dx%d\n", G.apps.size(), G.apps.size() == 1 ? "" : "s", pic.w, pic.h); return 0;
}
inline void set_glass() { profile::set_glass("*", !GLASS); GLASS = profile::glass("*") == 1; }
inline void pick_app(int i) { G.page = AN_APP; if (!G.apps.empty()) G.sel = std::max(0, std::min((int)G.apps.size() - 1, i)); }
inline void tick(int i) { if (i >= 0 && i < (int)G.upd.rows.size() && G.upd.rows[(size_t)i].can) G.upd.rows[(size_t)i].on ^= 1; }

}  // namespace view
