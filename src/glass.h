/* glass.h — the glass that the controls of macOS 26 are made of, over what a picture already has: what is under it blurred, bent near the edge as a lens does, and lit along the rim.
 * On the CPU, as the rest of a window: the blur is made at a third of the size, so what it costs goes with the area of the glass. C and C++: appkit/glass.m draws the apps' and library.h that of Scion's window. */
#pragma once
#include <math.h>
#include <stdint.h>
#include <stdlib.h>

typedef struct { float r, g, b; } glass_px;
static inline glass_px glass_rgb(float r, float g, float b) { glass_px p; p.r = r; p.g = g; p.b = b; return p; }
static inline long glass_in(long v, long lo, long hi) { return v < lo ? lo : v > hi ? hi : v; }
static inline float glass_min(float a, float b) { return a < b ? a : b; }
static inline float glass_max(float a, float b) { return a > b ? a : b; }   /* (fminf is a call where there is no -ffast-math) */
static inline float glass_01(float v) { return v < 0 ? 0 : v > 1 ? 1 : v; }
/* three boxes one after another are a Gaussian, near enough */
static inline void glass_box(glass_px *p, glass_px *t, int w, int h, int n) {
    for (int pass = 0; pass < 6; pass++) {
        int across = !(pass & 1); int len = across ? w : h, lines = across ? h : w, step = across ? 1 : w; float k = 1.f / (float)(2 * n + 1);
        for (int l = 0; l < lines; l++) {
            glass_px *a = p + (across ? l * w : l), s = {0, 0, 0};
            for (int i = -n; i <= n; i++) { glass_px q = a[glass_in(i, 0, len - 1) * step]; s.r += q.r; s.g += q.g; s.b += q.b; }
            for (int i = 0; i < len; i++) {
                t[i] = glass_rgb(s.r * k, s.g * k, s.b * k); glass_px in = a[glass_in(i + n + 1, 0, len - 1) * step], out = a[glass_in(i - n, 0, len - 1) * step];
                s.r += in.r - out.r; s.g += in.g - out.g; s.b += in.b - out.b;
            }
            for (int i = 0; i < len; i++) a[i * step] = t[i];
        }
    }
}
static inline glass_px glass_at(const glass_px *p, int w, int h, float x, float y) {   /* between its four neighbours */
    x = glass_min(glass_max(x, 0), (float)w - 1.001f); y = glass_min(glass_max(y, 0), (float)h - 1.001f); int i = (int)x, j = (int)y; float u = x - (float)i, v = y - (float)j;
    const glass_px *a = p + j * w + i; int dx = i + 1 < w, dy = j + 1 < h ? w : 0; glass_px b = a[dx], c = a[dy], d = a[dy + dx]; float e = (1 - u) * (1 - v), f = u * (1 - v), g = (1 - u) * v, z = u * v;
    return glass_rgb(a->r * e + b.r * f + c.r * g + d.r * z, a->g * e + b.g * f + c.g * g + d.g * z, a->b * e + b.b * f + c.b * g + d.b * z);
}

/* the glass over the rectangle x0 y0 w h (from the top left) of the W x H picture at data (BGRA, premultiplied; RGBA with a row below zero, which is then -row), with corners of rad; s: pixels per point; dye: red green blue alpha, 0 to 1, or NULL;
 * look: 0 the usual one, 1 clear (hardly blurred or dyed), 2 held down. -> its pixels, premultiplied, of the *n x *o at *X, *Y, to be freed; NULL when none is in sight */
static inline uint32_t *glass_make(const uint8_t *data, long W, long H, long row, float x0, float y0, float w, float h, float rad, float s, int dark, const float *dye, int look, long *pX, long *pY, long *pn, long *po) {
    long X = (long)floorf(x0), Y = (long)floorf(y0), n = (long)ceilf(x0 + w) - X, o = (long)ceilf(y0 + h) - Y; if (n < 1 || o < 1 || X >= W || Y >= H || X + n <= 0 || Y + o <= 0 || n > 16384 || o > 16384) return NULL;
    int blue = 0; if (row < 0) { row = -row; blue = 2; }
    float back = dark ? 38 : 236; int q = (int)lroundf(s * (look == 1 ? 1 : 3)), soft = look == 1 ? 1 : 3; if (q < 1) q = 1; long pad = (soft * 3 + 1) * q; rad = glass_min(rad, glass_min(w, h) / 2);
    /* what is under it and around, smaller */
    int bw = (int)((n + 2 * pad) / q) + 1, bh = (int)((o + 2 * pad) / q) + 1; glass_px *b = (glass_px *)malloc(sizeof(glass_px) * (size_t)bw * (size_t)bh), *t = (glass_px *)malloc(sizeof(glass_px) * (size_t)(bw > bh ? bw : bh)); uint32_t *out = (uint32_t *)calloc((size_t)n * (size_t)o, 4);
    if (!b || !t || !out) { free(b); free(t); free(out); return NULL; }
    for (int j = 0; j < bh; j++) for (int i = 0; i < bw; i++) {
        float sr = 0, sg = 0, sb = 0; int k = 0;
        for (int v = 0; v < q; v += q > 2 ? 2 : 1) for (int u = 0; u < q; u += q > 2 ? 2 : 1) {
            long sx = glass_in(X - pad + i * q + u, 0, W - 1), sy = glass_in(Y - pad + j * q + v, 0, H - 1); const uint8_t *p = data + sy * row + sx * 4; float under = (255 - p[3]) * back / 255.f; sb += p[blue] + under; sg += p[1] + under; sr += p[2 - blue] + under; k++;   /* over the desktop: as if it was plain */
        }
        b[j * bw + i] = glass_rgb(sr / (float)k, sg / (float)k, sb / (float)k);
    }
    glass_box(b, t, bw, bh, soft);
    float ta = dye ? dye[3] * (look == 1 ? .5f : .8f) : 0, tr = dye ? dye[0] * 255 : 0, tg = dye ? dye[1] * 255 : 0, tb = dye ? dye[2] * 255 : 0;
    float veil = look == 1 ? .06f : dark ? .42f : .5f, base = dark ? 38 : 252, lift = look == 2 ? (dark ? 26 : -20) : 0;
    for (int i = 0; i < bw * bh; i++) {   /* its colors, stronger and then veiled and dyed */
        glass_px z = b[i]; float lum = z.r * .3f + z.g * .59f + z.b * .11f, sat = 1.35f; z.r = lum + (z.r - lum) * sat; z.g = lum + (z.g - lum) * sat; z.b = lum + (z.b - lum) * sat;
        z.r += (base - z.r) * veil; z.g += (base - z.g) * veil; z.b += (base - z.b) * veil; z.r += (tr - z.r) * ta; z.g += (tg - z.g) * ta; z.b += (tb - z.b) * ta;
        b[i] = glass_rgb(glass_min(glass_max(z.r, 0), 255), glass_min(glass_max(z.g, 0), 255), glass_min(glass_max(z.b, 0), 255));
    }
    float rim = glass_min(12 * s, glass_min(w, h) * .42f), cx = w / 2, cy = h / 2;
    /* the middle, away from every edge, is only the small picture enlarged */
    long in0 = (long)ceilf(glass_max(rim, rad)) + 1; int plain = lift == 0 && n > 2 * in0 && o > 2 * in0;
    if (plain) for (long j = in0; j < o - in0; j++) {
        float y = (float)(j + pad) / (float)q; int yi = (int)y; float v = y - (float)yi; const glass_px *u0 = b + yi * bw, *u1 = u0 + (yi + 1 < bh ? bw : 0); glass_px left = glass_rgb(0, 0, 0), right = left; int at = -1;
        for (long i = in0; i < n - in0; i++) {
            float x = (float)(i + pad) / (float)q; int xi = (int)x; float u = x - (float)xi;
            if (xi != at) { int x1 = xi + 1 < bw ? xi + 1 : xi; at = xi; left = glass_rgb(u0[xi].r + (u1[xi].r - u0[xi].r) * v, u0[xi].g + (u1[xi].g - u0[xi].g) * v, u0[xi].b + (u1[xi].b - u0[xi].b) * v); right = glass_rgb(u0[x1].r + (u1[x1].r - u0[x1].r) * v, u0[x1].g + (u1[x1].g - u0[x1].g) * v, u0[x1].b + (u1[x1].b - u0[x1].b) * v); }
            out[j * n + i] = 0xFF000000u | (uint32_t)(left.r + (right.r - left.r) * u) << 16 | (uint32_t)(left.g + (right.g - left.g) * u) << 8 | (uint32_t)(left.b + (right.b - left.b) * u);
        }
    }
    for (long j = 0; j < o; j++) for (long i = 0; i < n; i++) {
        if (plain && i == in0 && j >= in0 && j < o - in0) i = n - in0;
        float px = (float)(X + i) + .5f - x0, py = (float)(Y + j) + .5f - y0, qx = fabsf(px - cx) - (cx - rad), qy = fabsf(py - cy) - (cy - rad);
        float ox = glass_max(qx, 0), oy = glass_max(qy, 0), l = sqrtf(ox * ox + oy * oy), in = rad - l - glass_min(glass_max(qx, qy), 0), cover = glass_01(in + .5f);   /* how far inside its edge */
        if (cover <= 0) continue;
        float nx = 0, ny = 0; if (l > 0) { nx = ox / l; ny = oy / l; } else if (qx > qy) nx = 1; else ny = 1;   /* out of the glass */
        if (px < cx) nx = -nx;
        if (py < cy) ny = -ny;
        float e = in < rim ? 1 - in / rim : 0, bend = e * e * rim * (look == 1 ? 1.1f : .8f);
        glass_px z = glass_at(b, bw, bh, ((float)(i + pad) - nx * bend) / (float)q, ((float)(j + pad) - ny * bend) / (float)q);
        /* light from above and to the left: the rim shines where it faces it, and a little on the other side, where it leaves */
        float face = -(nx * .45f + ny * .89f), line = glass_01(1.4f * s - fabsf(in - .7f * s)) / glass_max(1, s), shine = (face > 0 ? face * face * .95f : face * face * .5f) * line * (dark ? .55f : 1) + (face > 0 ? face : 0) * e * e * e * (dark ? .10f : .35f);
        float edge = glass_01(1 - in / s) * (dark ? .05f : .13f);   /* a thin dark line, so that it is seen over white */
        z.r = z.r * (1 - edge) + lift; z.g = z.g * (1 - edge) + lift; z.b = z.b * (1 - edge) + lift; z.r += (255 - z.r) * shine; z.g += (255 - z.g) * shine; z.b += (255 - z.b) * shine;
        out[j * n + i] = (uint32_t)(cover * 255 + .5f) << 24 | (uint32_t)(glass_min(glass_max(z.r, 0), 255) * cover) << 16 | (uint32_t)(glass_min(glass_max(z.g, 0), 255) * cover) << 8 | (uint32_t)(glass_min(glass_max(z.b, 0), 255) * cover);
    }
    free(b); free(t); *pX = X; *pY = Y; *pn = n; *po = o; return out;
}
