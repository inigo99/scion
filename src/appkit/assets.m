/* assets.m — compiled asset catalogs (Assets.car): named colors (+[NSColor colorNamed:]) and images (+[NSImage imageNamed:]).
 * An Assets.car is a BOM store (big-endian block table and named variables) holding B-trees: FACETKEYS (name ->
 * attributes, among them the identifier, attribute 17), APPEARANCEKEYS (appearance name -> id), KEYFORMAT (which attribute
 * each slot of a rendition key holds) and RENDITIONS (key -> a CSI rendition: header 'CTSI', then for a color, layout
 * 1009, a 'COLR' payload of doubles). a color has its light and dark variants; ponytail: an image
 * has the variant of the appearance there is when it is loaded.
 * An image, layout 1003, is usually a link (TLV 1010 'INLK': a rectangle, y up, and the key of a packed atlas, layout 1004);
 * the payload is 'MLEC': compression 11 is a 'dmp2' header and an LZFSE stream, decoded as deepmap2; 4 is LZFSE pixels, whole
 * or in 'KCBC' bands of rows; 1 is runs; 0 is plain pixels. An image too large for an atlas (layout 12, or 1003 with a payload) carries
 * its own. ponytail: no zip (2), palette (8), deepmap 1 (10) renditions.
 * A drawing kept as such (PDF or SVG, layout 9, or 1017 an app's own symbol) is in a 'RAWD' payload, whole or in LZFSE; where there are pixels too, those are used */
#import "internal.h"

enum { ATTR_APPEARANCE = 7, ATTR_IDENTIFIER = 17, ATTR_SCALE = 12, LAYOUT_ONE = 12, LAYOUT_IMAGE = 1003, LAYOUT_ATLAS = 1004, LAYOUT_COLOR = 1009 };

static uint32_t be32(const uint8_t *p) { return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3]; }
static uint32_t le32(const uint8_t *p) { return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }
static uint16_t le16(const uint8_t *p) { return (uint16_t)(p[0] | p[1] << 8); }

typedef struct { const uint8_t *d; size_t n; uint32_t idx, nblocks; } Bom;
static const uint8_t *block(Bom *b, uint32_t i, uint32_t *len) {
    if (i >= b->nblocks) return NULL;
    uint32_t a = be32(b->d + b->idx + 4 + 8 * i), l = be32(b->d + b->idx + 8 + 8 * i);
    if ((size_t)a + l > b->n) return NULL;
    if (len) *len = l;
    return b->d + a;
}
static int32_t var(Bom *b, const char *name) {
    uint32_t vo = be32(b->d + 24);
    if (vo + 4 > b->n) return -1;
    uint32_t n = be32(b->d + vo), p = vo + 4;
    for (uint32_t i = 0; i < n && p + 5 <= b->n; i++) {
        uint32_t idx = be32(b->d + p); uint8_t l = b->d[p + 4];
        if (strlen(name) == l && !memcmp(b->d + p + 5, name, l)) return (int32_t)idx;
        p += 5 + l;
    }
    return -1;
}
/* every (key, value) of a tree */
static void walk(Bom *b, uint32_t path, int depth, void (^f)(const uint8_t *k, uint32_t kl, const uint8_t *v, uint32_t vl)) {
    for (int guard = 0; path && guard < 100000 && depth < 32; guard++) {
        uint32_t pl; const uint8_t *p = block(b, path, &pl);
        if (!p || pl < 12) return;
        uint16_t leaf = (uint16_t)(p[0] << 8 | p[1]), cnt = (uint16_t)(p[2] << 8 | p[3]);
        for (uint16_t i = 0; i < cnt && 12 + 8u * i + 8 <= pl; i++) {
            uint32_t vi = be32(p + 12 + 8 * i), ki = be32(p + 16 + 8 * i);
            if (!leaf) { walk(b, vi, depth + 1, f); continue; }
            uint32_t kl, vl; const uint8_t *k = block(b, ki, &kl), *v = block(b, vi, &vl);
            if (k && v) f(k, kl, v, vl);
        }
        if (!leaf) return;
        path = be32(p + 4);   /* the next leaf */
    }
}
static void tree(Bom *b, const char *name, void (^f)(const uint8_t *, uint32_t, const uint8_t *, uint32_t)) {
    int32_t t = var(b, name); uint32_t tl;
    const uint8_t *h = t < 0 ? NULL : block(b, (uint32_t)t, &tl);
    if (!h || tl < 21 || memcmp(h, "tree", 4)) return;
    walk(b, be32(h + 8), 0, f);
}

size_t mw_lzfse_decode(uint8_t *dst, size_t dst_size, const uint8_t *src, size_t src_size);

/* deepmap2 -> RGBA premultiplied (malloc'd, w*h*4) */
static int tdiv2(int v) { return v / 2; }   /* C division truncates toward zero */
static uint8_t clamp8(int v) { return (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v); }
static uint8_t *dmp2_decode(const uint8_t *p, size_t n, uint32_t *ow, uint32_t *oh) {
    if (n < 16 || memcmp(p, "dmp2", 4)) return NULL;
    uint8_t type = p[4], version = p[5], pf = p[7];
    uint32_t w = le16(p + 8), h = le16(p + 10), len = le32(p + 12);
    size_t px = (size_t)w * h;
    if (!px || 16 + (size_t)len > n) return NULL;
    size_t cap = px * 8 + h + 1024;
    uint8_t *raw = malloc(cap), *out = calloc(px, 4);
    size_t got = mw_lzfse_decode(raw, cap, p + 16, len);
    BOOL ok = NO;
    if (type == 3 && pf == 4 && got >= px * 4) {   /* lossless BGRA */
        for (size_t i = 0; i < px; i++) { out[4 * i] = raw[4 * i + 2]; out[4 * i + 1] = raw[4 * i + 1]; out[4 * i + 2] = raw[4 * i]; out[4 * i + 3] = raw[4 * i + 3]; }
        ok = YES;
    } else if (type == 3 && pf == 2 && got >= px * 2) {   /* lossless gray + alpha, interleaved */
        for (size_t i = 0; i < px; i++) { out[4 * i] = out[4 * i + 1] = out[4 * i + 2] = raw[2 * i]; out[4 * i + 3] = raw[2 * i + 1]; }
        ok = YES;
    } else if (type == 2 && pf == 2 && got >= px + h + 2 * px) {   /* the same for gray: one component, no color transform */
        const uint8_t *A = raw, *P = raw + px, *hi = P + h, *lo = hi + px; int *v = malloc(px * sizeof(int));
        for (uint32_t y = 0; y < h; y++) for (uint32_t x = 0; x < w; x++) {
            size_t i = (size_t)y * w + x; int c = lo[i] | hi[i] << 8, r = c & 1 ? -(c >> 1) : c >> 1;
            int left = x ? v[i - 1] : 0, up = y ? v[i - w] : 0, ul = x && y ? v[i - w - 1] : 0, pred = 0;
            switch (P[y]) { case 1: pred = abs(up - ul) <= abs(left - ul) ? left : up; break; case 2: pred = left; break; case 3: pred = up; break; case 4: pred = (left + up + 1) >> 1; break; }
            v[i] = r + pred;
        }
        for (size_t i = 0; i < px; i++) { out[4 * i] = out[4 * i + 1] = out[4 * i + 2] = clamp8(v[i]); out[4 * i + 3] = A[i]; }
        free(v); ok = YES;
    } else if (type == 2 && (pf == 3 || pf == 4)) {   /* [alpha plane][a predictor per row][high bytes][low bytes] of zigzag YCoCg residuals */
        size_t an = pf == 4 ? px : 0, m = px * 3;
        if (got >= an + h + 2 * m) {
            const uint8_t *A = raw, *P = raw + an, *hi = P + h, *lo = hi + m;
            int *v = malloc(m * sizeof(int)), W = (int)w * 3, cs = version ? 1 : 0;
            for (uint32_t y = 0; y < h; y++)
                for (uint32_t x = 0; x < w; x++)
                    for (int k = 0; k < 3; k++) {
                        size_t i = (size_t)y * W + x * 3 + k, g = (size_t)y * W + x * 3;
                        int c = lo[i] | hi[i] << 8, r = c & 1 ? -(c >> 1) : c >> 1;
                        int left = x ? v[i - 3] : 0, up = y ? v[i - W] : 0, pred = 0;
                        switch (P[y]) {
                        case 1: {   /* Paeth, decided on the first component */
                            int ul = x && y ? v[g - W - 3] : 0, l0 = x ? v[g - 3] : 0, u0 = y ? v[g - W] : 0;
                            pred = abs(u0 - ul) <= abs(l0 - ul) ? left : up; break;
                        }
                        case 2: pred = left; break;
                        case 3: pred = up; break;
                        case 4: pred = (left + up + 1) >> 1; break;
                        }
                        v[i] = r + pred;
                    }
            for (size_t j = 0; j < px; j++) {
                int Y = v[3 * j], co = v[3 * j + 1] << cs, cg = v[3 * j + 2] << cs, t = Y - tdiv2(cg);
                out[4 * j] = clamp8(t + co - tdiv2(co)); out[4 * j + 1] = clamp8(t + cg); out[4 * j + 2] = clamp8(t - tdiv2(co));
                out[4 * j + 3] = an ? A[j] : 255;
            }
            free(v);
            ok = YES;
        }
    }
    free(raw);
    if (!ok) { free(out); return NULL; }
    *ow = w; *oh = h;
    return out;
}

/* a large image comes in bands: the first with its header, then (length, data) for each of the others, as tall as it but the last */
static uint8_t *dmp2_bands(const uint8_t *p, size_t n, uint32_t rows, uint32_t *ow, uint32_t *oh) {
    uint32_t w = 0, band = 0; uint8_t *out = dmp2_decode(p, n, &w, &band);
    if (!out || band >= rows) { *ow = w; *oh = band; return out; }
    out = realloc(out, (size_t)w * rows * 4);
    size_t at = 16 + (size_t)le32(p + 12);
    for (uint32_t y = band; y < rows; ) {
        uint32_t len = at + 4 <= n ? le32(p + at) : 0, bw, bh; uint16_t h = (uint16_t)(rows - y < band ? rows - y : band);
        if (!len || len > n - at - 4) { free(out); return NULL; }
        uint8_t *one = malloc(16 + (size_t)len); memcpy(one, p, 16); memcpy(one + 10, &h, 2); memcpy(one + 12, &len, 4); memcpy(one + 16, p + at + 4, len);
        uint8_t *px = dmp2_decode(one, 16 + (size_t)len, &bw, &bh); free(one);
        if (!px) { free(out); return NULL; }
        memcpy(out + (size_t)y * w * 4, px, (size_t)w * h * 4); free(px);
        y += h; at += 4 + (size_t)len;
    }
    *ow = w; *oh = rows;
    return out;
}

/* a rendition's own pixels -> RGBA premultiplied (malloc'd), or NULL. The size is the header's, the row's length tag 1007 */
static uint8_t *payload_pixels(const uint8_t *v, size_t n, uint32_t *ow, uint32_t *oh) {
    if (n < 184 || (size_t)le32(v + 168) > n - 184) return NULL;
    const uint8_t *t = v + 184, *c = t + le32(v + 168), *end = v + n;
    uint32_t w = le32(v + 12), h = le32(v + 16), stride = 0;
    if (end - c < 16 || memcmp(c, "MLEC", 4) || !w || !h || w > 16384 || h > 16384) return NULL;
    uint32_t comp = le32(c + 8);
    if (comp == 11) return end - c > 48 ? dmp2_bands(c + 32, (size_t)(end - c) - 32, h, ow, oh) : NULL;
    if (comp != 0 && comp != 1 && comp != 4) return NULL;
    for (; t + 12 <= c; t += 8 + le32(t + 4)) if (le32(t) == 1007) { if (t + 12 <= c) stride = le32(t + 8); break; }
    BOOL gray = !memcmp(v + 24, " 8AG", 4), argb = !memcmp(v + 24, "BGRA", 4); uint32_t bpp = gray ? 2 : 4;
    if (!gray && !argb) return NULL;
    if (stride < w * bpp || stride > w * bpp + 4096) stride = w * bpp;
    size_t size = (size_t)stride * h, got = 0; uint8_t *raw = malloc(size);
    const uint8_t *d = c + 16;
    if (comp == 0) { if ((size_t)(end - d) >= size) { memcpy(raw, d, size); got = size; } }
    else if (comp == 1) {   /* runs: a word, the width, the height, where each row starts, and in it a count (its top bit: of one pixel repeated) and pixels */
        size_t n = (size_t)(end - d), y = 0;
        if (n >= 12 + 4 * (size_t)h) for (; y < h; y++) {
            size_t at = le32(d + 12 + 4 * y), x = 0; uint8_t *row = raw + y * stride;
            while (x < w && at < n && n - at >= 4) { uint32_t k = le32(d + at), same = k >> 31; k &= 0x7fffffff; at += 4; if (!k || k > w - x || n - at < (size_t)(same ? 1 : k) * bpp) break; for (uint32_t i = 0; i < k; i++) memcpy(row + (x + i) * bpp, d + at + (same ? 0 : i * bpp), bpp); x += k; at += (size_t)(same ? 1 : k) * bpp; }
            if (x < w) break;
        }
        if (y == h) got = size;
    }
    else if (!memcmp(d, "KCBC", 4)) {   /* bands: tag, two words, rows, packed size */
        while (end - d >= 20 && !memcmp(d, "KCBC", 4) && got < size) {
            uint32_t k = le32(d + 16); if (k > (size_t)(end - d) - 20) break;
            size_t r = mw_lzfse_decode(raw + got, size - got, d + 20, k); if (!r) break;
            got += r; d += 20 + k;
        }
    } else got = mw_lzfse_decode(raw, size, d, (size_t)(end - d));
    uint8_t *out = got >= size ? malloc((size_t)w * h * 4) : NULL;
    if (out) for (uint32_t y = 0; y < h; y++) for (uint32_t x = 0; x < w; x++) {
        const uint8_t *s = raw + (size_t)y * stride + x * bpp; uint8_t *o = out + ((size_t)y * w + x) * 4;
        if (gray) { o[0] = o[1] = o[2] = s[0]; o[3] = s[1]; } else { o[0] = s[2]; o[1] = s[1]; o[2] = s[0]; o[3] = s[3]; }
    }
    free(raw); *ow = w; *oh = h;
    return out;
}

/* one catalog: colors by name, image renditions by name and scale, atlases by key */
typedef struct { NSData *data; NSMutableDictionary *colors, *images, *drawings, *atlases, *pixels, *files; uint32_t kf[32], nk; } Catalog;

static NSString *keystr(const uint16_t *k, uint32_t n) {
    NSMutableString *s = [NSMutableString string];
    for (uint32_t i = 0; i < n; i++) [s appendFormat:@"%u,", k[i]];
    return s;
}

static Catalog *load_catalog(NSString *path) {
    Catalog *cat = calloc(1, sizeof *cat);
    cat->colors = [[NSMutableDictionary alloc] init]; cat->images = [[NSMutableDictionary alloc] init]; cat->drawings = [[NSMutableDictionary alloc] init]; cat->files = [[NSMutableDictionary alloc] init];
    cat->atlases = [[NSMutableDictionary alloc] init]; cat->pixels = [[NSMutableDictionary alloc] init];
    NSData *data = cat->data = [[NSData alloc] initWithContentsOfFile:path];
    NSMutableDictionary *out = cat->colors;
    if (data.length < 32 || memcmp(data.bytes, "BOMStore", 8)) return cat;
    Bom b = {data.bytes, data.length, be32((const uint8_t *)data.bytes + 16), 0};
    if (b.idx + 4 > b.n) return cat;
    b.nblocks = be32(b.d + b.idx);
    /* which key slot holds the identifier and the appearance */
    int32_t kf = var(&b, "KEYFORMAT"); uint32_t kfl;
    const uint8_t *k = kf < 0 ? NULL : block(&b, (uint32_t)kf, &kfl);
    if (!k || kfl < 12) return cat;
    __block int idSlot = -1, appSlot = -1, scaleSlot = -1;
    uint32_t nk = le32(k + 8);
    for (uint32_t i = 0; i < nk && i < 32 && 12 + 4 * i + 4 <= kfl; i++) {
        uint32_t a = cat->kf[cat->nk++] = le32(k + 12 + 4 * i);
        if (a == ATTR_IDENTIFIER) idSlot = (int)i;
        if (a == ATTR_APPEARANCE) appSlot = (int)i;
        if (a == ATTR_SCALE) scaleSlot = (int)i;
    }
    if (idSlot < 0) return cat;
    __block uint16_t dark = 0xffff;
    tree(&b, "APPEARANCEKEYS", ^(const uint8_t *kk, uint32_t kl, const uint8_t *v, uint32_t vl) {
        if (kl == 24 && !memcmp(kk, "NSAppearanceNameDarkAqua", 24) && vl >= 2) dark = le16(v);
    });
    NSMutableDictionary *names = [NSMutableDictionary dictionary];   /* identifier -> name */
    tree(&b, "FACETKEYS", ^(const uint8_t *kk, uint32_t kl, const uint8_t *v, uint32_t vl) {
        if (vl < 6) return;
        uint16_t n = le16(v + 4);
        for (uint16_t i = 0; i < n && 6 + 4u * i + 4 <= vl; i++)
            if (le16(v + 6 + 4 * i) == ATTR_IDENTIFIER)
                names[@(le16(v + 8 + 4 * i))] = [[[NSString alloc] initWithBytes:kk length:kl encoding:NSUTF8StringEncoding] autorelease];
    });
    NSMutableDictionary *isDark = [NSMutableDictionary dictionary];
    NSUInteger nslots = cat->nk;
    tree(&b, "RENDITIONS", ^(const uint8_t *kk, uint32_t kl, const uint8_t *v, uint32_t vl) {
        if (vl < 184 || memcmp(v, "ISTC", 4) || (uint32_t)idSlot * 2 + 2 > kl) return;
        uint16_t layout = le16(v + 36);
        NSData *rend = [NSData dataWithBytes:v length:vl];
        if (layout == LAYOUT_ATLAS) {
            uint16_t key[32] = {0};
            for (NSUInteger i = 0; i < nslots && 2 * i + 2 <= kl; i++) key[i] = le16(kk + 2 * i);
            cat->atlases[keystr(key, (uint32_t)nslots)] = rend;
            return;
        }
        NSString *name = names[@(le16(kk + 2 * idSlot))];
        uint16_t app = appSlot >= 0 && (uint32_t)appSlot * 2 + 2 <= kl ? le16(kk + 2 * appSlot) : 0;
        if (!name || (app && app != dark)) return;
        const uint32_t at = 184 + le32(v + 168);   /* a data set: the file as it is */
        if (at + 12 <= vl && !memcmp(v + at, "DWAR", 4) && (!memcmp(v + 24, " FDP", 4) || !memcmp(v + 24, " GVS", 4))) {
            uint32_t n = le32(v + at + 8); if (n > vl - at - 12) return; NSData *d = [NSData dataWithBytes:v + at + 12 length:n];
            if (n > 12 && !memcmp(d.bytes, "bvx", 3)) for (size_t cap = MAX(65536u, n * 8u); cap <= 1u << 26; cap *= 4) { NSMutableData *o = [NSMutableData dataWithLength:cap]; size_t got = mw_lzfse_decode(o.mutableBytes, cap, d.bytes, n); if (got && got < cap) { o.length = got; d = o; break; } }
            cat->drawings[app ? [name stringByAppendingString:@"\n"] : name] = @[d, @(layout == 1017)]; return;   /* with a line's end: dark */
        }
        if (at + 12 <= vl && !memcmp(v + at, "DWAR", 4) && layout != LAYOUT_IMAGE && layout != LAYOUT_ONE) { uint32_t n = le32(v + at + 8); if (n <= vl - at - 12) cat->files[name] = [NSData dataWithBytes:v + at + 12 length:n]; return; }
        if (layout == LAYOUT_IMAGE || (layout == LAYOUT_ONE && memcmp(v + 24, "ATAD", 4))) {   /* name -> scale -> rendition */
            uint16_t sc = scaleSlot >= 0 && (uint32_t)scaleSlot * 2 + 2 <= kl ? le16(kk + 2 * scaleSlot) : 1;
            NSMutableDictionary *byScale = cat->images[name] ?: (cat->images[name] = [NSMutableDictionary dictionary]);
            byScale[@(app ? sc + 100 : sc)] = rend;   /* + 100: dark */
            return;
        }
        if (layout != LAYOUT_COLOR) return;
        const uint8_t *c = v + 184 + le32(v + 168);
        if (c + 16 > v + vl || memcmp(c, "RLOC", 4)) return;
        uint32_t n = le32(c + 12);
        if (n < 3 || c + 16 + 8 * n > v + vl) return;
        double comp[4] = {0, 0, 0, 1};
        for (uint32_t i = 0; i < n && i < 4; i++) memcpy(&comp[i], c + 16 + 8 * i, 8);
        if (n == 2) { comp[3] = comp[1]; comp[1] = comp[2] = comp[0]; }   /* gray + alpha */
        NSColor *mine = [NSColor colorWithSRGBRed:comp[0] green:comp[1] blue:comp[2] alpha:comp[3]];
        (app ? isDark : out)[name] = mine;
    });
    for (NSString *n in isDark) {   /* the variants of a name in one color */
        CGFloat l[4], d[4]; [isDark[n] getComponents:d]; [(NSColor *)(out[n] ?: isDark[n]) getComponents:l];
        out[n] = mw_dynamic_color(l, d);
    }
    return cat;
}

static Catalog *catalog(NSBundle *bundle) {
    static NSMutableDictionary *cache;   /* catalog path -> Catalog * */
    if (!cache) cache = [[NSMutableDictionary alloc] init];
    NSString *path = [(bundle ?: [NSBundle mainBundle]) pathForResource:@"Assets" ofType:@"car"];
    if (!path) return NULL;
    NSValue *c = cache[path];
    if (!c) cache[path] = c = [NSValue valueWithPointer:load_catalog(path)];
    return [c pointerValue];
}

static NSColor *named_color(NSString *name, NSBundle *bundle) {
    Catalog *c = catalog(bundle);
    return c ? c->colors[name] : nil;
}

/* the decoded atlas (RGBA premultiplied, w, h) for a packed-asset key */
static NSData *atlas_pixels(Catalog *cat, NSString *key, uint32_t *w, uint32_t *h) {
    NSArray *hit = cat->pixels[key];
    if (!hit) {
        NSData *r = cat->atlases[key];
        uint32_t aw = 0, ah = 0; uint8_t *px = r ? payload_pixels(r.bytes, r.length, &aw, &ah) : NULL;
        hit = cat->pixels[key] = px ? @[[NSData dataWithBytesNoCopy:px length:(NSUInteger)aw * ah * 4], @(aw), @(ah)] : @[];
    }
    if (hit.count < 3) return nil;
    *w = [hit[1] unsignedIntValue]; *h = [hit[2] unsignedIntValue];
    return hit[0];
}

/* one image rendition -> a bitmap rep of `pts` points */
static NSBitmapImageRep *image_rep(Catalog *cat, NSData *rend) {
    const uint8_t *v = rend.bytes, *t = v + 184, *end = t + le32(v + 168);
    if (end > v + rend.length) return nil;
    uint32_t scale = le32(v + 20) / 100 ?: 1;
    for (; t + 8 <= end; t += 8 + le32(t + 4)) {
        uint32_t tag = le32(t), len = le32(t + 4);
        const uint8_t *d = t + 8;
        if (tag != 1010 || len < 30 || memcmp(d, "KLNI", 4)) continue;
        uint32_t x = le32(d + 8), y = le32(d + 12), w = le32(d + 16), h = le32(d + 20), kl = le32(d + 26);
        uint16_t key[32] = {0};
        for (uint32_t i = 0; 30 + 4 * i + 4 <= len && i < kl / 4; i++) {   /* (attribute, value) tokens */
            uint16_t a = le16(d + 30 + 4 * i);
            for (uint32_t s = 0; s < cat->nk; s++) if (cat->kf[s] == a) key[s] = le16(d + 32 + 4 * i);
        }
        uint32_t aw, ah;
        NSData *px = atlas_pixels(cat, keystr(key, cat->nk), &aw, &ah);
        if (!px || x + w > aw || y + h > ah || !w || !h) return nil;
        NSBitmapImageRep *r = [[[NSBitmapImageRep alloc] _mwInitWidth:w height:h] autorelease];
        const uint8_t *src = (const uint8_t *)px.bytes + ((size_t)(ah - y - h) * aw + x) * 4;   /* the rectangle's y is from the bottom */
        for (uint32_t row = 0; row < h; row++) memcpy(r.bitmapData + row * r.bytesPerRow, src + (size_t)row * aw * 4, w * 4);
        r.size = NSMakeSize((CGFloat)w / scale, (CGFloat)h / scale);
        return r;
    }
    uint32_t w, h; uint8_t *px = payload_pixels(v, rend.length, &w, &h);   /* no link: its own pixels */
    if (!px) return nil;
    NSBitmapImageRep *r = [[[NSBitmapImageRep alloc] _mwInitWidth:w height:h] autorelease];
    for (uint32_t row = 0; row < h; row++) memcpy(r.bitmapData + row * r.bytesPerRow, px + (size_t)row * w * 4, w * 4);
    free(px);
    r.size = NSMakeSize((CGFloat)w / scale, (CGFloat)h / scale);
    return r;
}

NSImage *mw_catalog_image(NSString *name, NSBundle *bundle) {
    if (!name) return nil; Catalog *cat = catalog(bundle);
    NSDictionary *byScale = cat ? cat->images[name] : nil;
    NSImage *img = nil;
    for (NSNumber *s in @[@2, @1, @3]) {   /* the 2x first: it is the one drawn */
        NSData *dark = byScale[@(s.intValue + 100)], *any = mw_dark() && dark ? dark : byScale[s] ?: dark;
        NSBitmapImageRep *r = any ? image_rep(cat, any) : nil;
        if (!r) continue;
        if (!img) img = [[[NSImage alloc] initWithSize:r.size] autorelease];
        [img addRepresentation:r];
    }
    NSArray *v = img || !cat ? nil : (mw_dark() ? cat->drawings[[name stringByAppendingString:@"\n"]] : nil) ?: cat->drawings[name]; NSImageRep *r = v ? mw_vector_rep(v[0], [v[1] boolValue], 0) : nil;
    if (r) { img = [[[NSImage alloc] initWithSize:r.size] autorelease]; [img addRepresentation:r]; if ([v[1] boolValue]) img.template = YES; }
    return img;
}

@implementation NSDataAsset
@synthesize name = _name, data = _data;
- (instancetype)initWithName:(NSString *)n bundle:(NSBundle *)b {
    Catalog *c = catalog(b); NSData *d = c && n ? c->files[n] : nil;   /* ponytail: typeIdentifier is not read */
    if (!d) { [self release]; return nil; }
    if ((self = [super init])) { _name = [n copy]; _data = [d retain]; }
    return self;
}
- (instancetype)initWithName:(NSString *)n { return [self initWithName:n bundle:nil]; }
- (NSString *)typeIdentifier { return @"public.data"; }
- (void)dealloc { [_name release]; [_data release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
@end

@implementation NSBundle (MWImages)
- (NSImage *)imageForResource:(NSString *)name {
    NSString *path = [self pathForImageResource:name];
    return path ? [[[NSImage alloc] initWithContentsOfFile:path] autorelease] : mw_catalog_image(name, self);
}
- (NSString *)pathForImageResource:(NSString *)name {
    NSString *ext = [name pathExtension], *path = ext.length ? [self pathForResource:[name stringByDeletingPathExtension] ofType:ext] : nil;
    for (NSString *e in @[@"png", @"tiff", @"pdf", @"jpg", @"jpeg", @"gif", @"bmp", @"icns", @"svg"]) if (!path) path = [self pathForResource:name ofType:e];
    return path;
}
@end

@implementation NSColor (MWNamedColors)
+ (NSColor *)colorNamed:(NSString *)name bundle:(NSBundle *)bundle {
    if (!name) return nil;
    NSColor *c = named_color(name, bundle);
    if (c) return c;
    /* the system's names */
    SEL s = NSSelectorFromString([[[name substringToIndex:1] lowercaseString] stringByAppendingString:[name substringFromIndex:1]]);
    if ([name hasPrefix:@"system"] || [name hasSuffix:@"Color"]) {
        NSString *sel = [name hasSuffix:@"Color"] ? NSStringFromSelector(s) : [NSStringFromSelector(s) stringByAppendingString:@"Color"];
        SEL ss = NSSelectorFromString(sel);
        if ([NSColor respondsToSelector:ss] && ![sel hasPrefix:@"colorNamed"]) return ((NSColor *(*)(id, SEL))objc_msgSend)([NSColor class], ss);
    }
    return nil;
}
+ (NSColor *)colorNamed:(NSString *)name { return [self colorNamed:name bundle:nil]; }
@end
