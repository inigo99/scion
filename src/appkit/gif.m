/* gif.m: GIF files with all their frames, read and written (ImageIO's sources and destinations in draw.m use it; GIF89a's own specification). */
#import "internal.h"
#include <stdlib.h>
#include <string.h>

/* ---- reading: the frames are drawn in order on a canvas, kept between calls */
@implementation MWGif { NSData *_d; int _w, _h, _next; NSInteger _loop; NSMutableArray *_at; NSMutableArray *_delays; uint8_t *_px, *_prev; }
static size_t skip_blocks(const uint8_t *b, size_t p, size_t n) { while (p < n && b[p]) p += b[p] + 1u; return p + 1; }
- (instancetype)initWithData:(NSData *)d {
    const uint8_t *b = d.bytes; size_t n = d.length;
    if (!(self = [super init])) return nil;
    if (n < 13 || memcmp(b, "GIF8", 4)) { [self release]; return nil; }
    _d = [d copy]; b = _d.bytes; _w = b[6] | b[7] << 8; _h = b[8] | b[9] << 8; _loop = 1; _at = [NSMutableArray new]; _delays = [NSMutableArray new];
    size_t p = 13 + (b[10] & 0x80 ? 3u << ((b[10] & 7) + 1) : 0), ext = 0; int delay = 0;
    while (p + 2 < n && b[p] != 0x3B) {
        if (b[p] == 0x21) {
            if (b[p + 1] == 0xF9 && p + 7 < n) { ext = p + 3; delay = b[p + 4] | b[p + 5] << 8; }
            if (b[p + 1] == 0xFF && p + 18 < n && !memcmp(b + p + 3, "NETSCAPE2.0", 11) && b[p + 14] == 3) _loop = b[p + 16] | b[p + 17] << 8;
            p = skip_blocks(b, p + 2, n);
        } else if (b[p] == 0x2C && p + 10 < n) {
            [_at addObject:@[@(p), @(ext)]]; [_delays addObject:@(delay / 100.0)]; ext = 0; delay = 0;
            p = skip_blocks(b, p + 11 + (b[p + 9] & 0x80 ? 3u << ((b[p + 9] & 7) + 1) : 0), n);
        } else break;
    }
    if (!_w || !_h || (int64_t)_w * _h > 1 << 26 || !_at.count || !(_px = calloc((size_t)_w * (size_t)_h, 4)) || !(_prev = malloc((size_t)_w * (size_t)_h * 4))) { [self release]; return nil; }
    return self;
}
- (void)dealloc { [_d release]; [_at release]; [_delays release]; free(_px); free(_prev); [super dealloc]; }
- (NSUInteger)count { return _at.count; }
- (NSInteger)loop { return _loop; }
- (double)delayAt:(NSUInteger)i { return [_delays[i] doubleValue]; }
/* how the frame before this one leaves the canvas: 2 clears its area, 3 puts back what was there */
- (void)_dispose:(int)i {
    const uint8_t *b = _d.bytes; size_t p = [_at[(NSUInteger)i][0] unsignedLongValue], e = [_at[(NSUInteger)i][1] unsignedLongValue]; int how = e ? b[e] >> 2 & 7 : 0;
    if (how == 3) memcpy(_px, _prev, (size_t)_w * (size_t)_h * 4);
    if (how != 2) return;
    int x = b[p + 1] | b[p + 2] << 8, y = b[p + 3] | b[p + 4] << 8, w = b[p + 5] | b[p + 6] << 8, h = b[p + 7] | b[p + 8] << 8;
    for (int j = y; j < y + h && j < _h; j++) if (x < _w) memset(_px + 4 * ((size_t)j * (size_t)_w + (size_t)x), 0, 4 * (size_t)MIN(w, _w - x));
}
- (void)_draw:(int)i {
    const uint8_t *b = _d.bytes; size_t n = _d.length, p = [_at[(NSUInteger)i][0] unsignedLongValue], e = [_at[(NSUInteger)i][1] unsignedLongValue];
    int x0 = b[p + 1] | b[p + 2] << 8, y0 = b[p + 3] | b[p + 4] << 8, w = b[p + 5] | b[p + 6] << 8, h = b[p + 7] | b[p + 8] << 8, f = b[p + 9], clear = e && b[e] & 1 ? b[e + 3] : -1;
    if (e && (b[e] >> 2 & 7) == 3) memcpy(_prev, _px, (size_t)_w * (size_t)_h * 4);
    const uint8_t *pal = f & 0x80 ? b + p + 10 : b + 13; int colors = f & 0x80 ? 2 << (f & 7) : b[10] & 0x80 ? 2 << (b[10] & 7) : 0;
    p += 10 + (f & 0x80 ? 3u * (unsigned)colors : 0); if (p >= n || !w || !h) return;
    int least = b[p++], size = least + 1, codes = (1 << least) + 2, last = -1; if (least < 1 || least > 11) return;
    static __thread uint16_t link[4096]; static __thread uint8_t tail[4096], stack[4097];
    uint32_t bits = 0; int have = 0, left = p < n ? b[p++] : 0, first = 0, total = w * h, k = 0, col = 0, row = 0, pass = f & 0x40 ? 0 : 4;
    static const int start[] = {0, 4, 2, 1}, step[] = {8, 8, 4, 2, 1};
    for (int c = 0; c < 1 << least; c++) tail[c] = (uint8_t)c;
    while (k < total) {
        while (have < size) { if (!left) { if (p >= n || !(left = b[p++])) return; } if (p >= n) return; bits |= (uint32_t)b[p++] << have; have += 8; left--; }
        int c = (int)(bits & ((1u << size) - 1)), top = 0, in = c; bits >>= size; have -= size;
        if (c == 1 << least) { size = least + 1; codes = (1 << least) + 2; last = -1; continue; }
        if (c == (1 << least) + 1 || c > codes || (last < 0 && c >= 1 << least)) return;
        if (c == codes) { stack[top++] = (uint8_t)first; c = last; }
        while (c >= 1 << least) { stack[top++] = tail[c]; c = link[c]; }
        first = tail[c]; stack[top++] = (uint8_t)first;
        if (last >= 0 && codes < 4096) { link[codes] = (uint16_t)last; tail[codes++] = (uint8_t)first; if (codes == 1 << size && size < 12) size++; }
        last = in;
        while (top && k < total) {
            int v = stack[--top], x = x0 + col, y = y0 + row; k++;
            if (v != clear && v < colors && x < _w && y < _h && pal + 3 * v + 2 < b + n) { uint8_t *o = _px + 4 * ((size_t)y * (size_t)_w + (size_t)x); memcpy(o, pal + 3 * v, 3); o[3] = 255; }
            if (++col == w) { col = 0; row += step[pass]; while (pass < 3 && row >= h) row = start[++pass]; }
        }
    }
}
- (NSBitmapImageRep *)frameAt:(NSUInteger)i {
    if (i >= _at.count) return nil;
    if (_next > (int)i + 1 || !_next) { _next = 0; memset(_px, 0, (size_t)_w * (size_t)_h * 4); }
    for (; _next <= (int)i; _next++) { if (_next) [self _dispose:_next - 1]; [self _draw:_next]; }
    NSBitmapImageRep *r = [[[NSBitmapImageRep alloc] _mwInitWidth:(size_t)_w height:(size_t)_h] autorelease];
    for (int y = 0; y < _h; y++) memcpy(r.bitmapData + y * r.bytesPerRow, _px + (size_t)y * (size_t)_w * 4, (size_t)_w * 4);
    return r;
}
@end

/* ---- writing: each frame with its own colors: all of them up to 255, else 255 by median cut; a pixel less than half opaque is clear */
typedef struct { uint32_t n, sum[3]; uint8_t c[3], box; } Bin;
static int g_axis;
static int by_axis(const void *a, const void *b) { return (int)(*(Bin *const *)a)->c[g_axis] - (int)(*(Bin *const *)b)->c[g_axis]; }
static int median_cut(Bin **v, int n, uint8_t pal[256][3]) {
    struct { int at, n; } box[255]; int boxes = 1; box[0].at = 0; box[0].n = n;
    while (boxes < 255) {
        int pick = -1, axis = 0; double best = 0;
        for (int i = 0; i < boxes; i++) for (int a = 0; a < 3 && box[i].n > 1; a++) {
            int lo = 255, hi = 0; double w = 0; for (int k = 0; k < box[i].n; k++) { Bin *q = v[box[i].at + k]; lo = MIN(lo, q->c[a]); hi = MAX(hi, q->c[a]); w += q->n; }
            double s = (hi - lo) * sqrt(w); if (s > best) { best = s; pick = i; axis = a; }
        }
        if (pick < 0) break;
        g_axis = axis; qsort(v + box[pick].at, (size_t)box[pick].n, sizeof *v, by_axis);
        double all = 0, sum = 0; int cut = 0; for (int k = 0; k < box[pick].n; k++) all += v[box[pick].at + k]->n;
        while (cut < box[pick].n - 1 && (sum += v[box[pick].at + cut++]->n) < all / 2) { }
        box[boxes].at = box[pick].at + cut; box[boxes++].n = box[pick].n - cut; box[pick].n = cut;
    }
    for (int i = 0; i < boxes; i++) {
        uint64_t s[3] = {0}, w = 0; for (int k = 0; k < box[i].n; k++) { Bin *q = v[box[i].at + k]; q->box = (uint8_t)i; w += q->n; for (int a = 0; a < 3; a++) s[a] += q->sum[a]; }
        for (int a = 0; a < 3; a++) pal[i][a] = (uint8_t)((s[a] + w / 2) / w);
    }
    return boxes;
}
static void lzw(NSMutableData *out, const uint8_t *px, size_t n) {   /* 8-bit pixels */
    uint8_t block[256]; int len = 0; uint32_t bits = 0; int have = 0, size = 9, codes = 258; uint16_t (*next)[256] = calloc(4096, sizeof *next);
#define BYTE(v) do { block[++len] = (uint8_t)(v); if (len == 255) { block[0] = 255; [out appendBytes:block length:256]; len = 0; } } while (0)
#define CODE(v) do { bits |= (uint32_t)(v) << have; have += size; while (have >= 8) { BYTE(bits); bits >>= 8; have -= 8; } } while (0)
    [out appendBytes:"\x08" length:1]; CODE(256); int cur = px[0];
    for (size_t i = 1; i < n; i++) {
        uint8_t c = px[i]; if (next[cur][c]) { cur = next[cur][c]; continue; }
        CODE(cur);
        if (codes < 4096) { if (codes == 1 << size) size++; next[cur][c] = (uint16_t)codes++; }
        else { CODE(256); memset(next, 0, 4096 * sizeof *next); size = 9; codes = 258; }
        cur = c;
    }
    CODE(cur); if (codes < 4096 && codes == 1 << size) size++; CODE(257); if (have) BYTE(bits);
    if (len) { block[0] = (uint8_t)len; [out appendBytes:block length:(NSUInteger)len + 1]; }
    [out appendBytes:"" length:1]; free(next);
}
static void le16(NSMutableData *d, long v) { uint8_t b[2] = {(uint8_t)v, (uint8_t)(v >> 8)}; [d appendBytes:b length:2]; }
/* loop: how many times it plays, 0 for ever, below 0 when it does not say */
NSData *mw_gif_write(NSArray<NSBitmapImageRep *> *frames, NSArray<NSNumber *> *delays, NSInteger loop) {
    NSMutableData *o = [NSMutableData dataWithBytes:"GIF89a" length:6]; long W = 0, H = 0;
    for (NSBitmapImageRep *r in frames) { W = MAX(W, r.pixelsWide); H = MAX(H, r.pixelsHigh); }
    if (!frames.count || W < 1 || H < 1 || W > 65535 || H > 65535) return nil;
    le16(o, W); le16(o, H); [o appendBytes:"\x70\0\0" length:3];
    if (loop >= 0) { [o appendBytes:"\x21\xFF\x0BNETSCAPE2.0\x03\x01" length:16]; le16(o, loop); [o appendBytes:"" length:1]; }
    Bin *bins = malloc(32768 * sizeof *bins), **used = malloc(32768 * sizeof *used);
    for (NSUInteger f = 0; f < frames.count; f++) {
        NSBitmapImageRep *r = frames[f]; long w = r.pixelsWide, h = r.pixelsHigh; size_t n = (size_t)(w * h); uint8_t *px = malloc(n * 3), *ix = malloc(n), *op = malloc(n), pal[256][3] = {{0}}; BOOL holes = NO;
        for (long y = 0; y < h; y++) { const uint8_t *s = r.bitmapData + y * r.bytesPerRow;
            for (long x = 0; x < w; x++, s += 4) { size_t i = (size_t)(y * w + x); int a = s[3]; op[i] = a >= 128; holes |= !op[i]; for (int c = 0; c < 3; c++) px[3 * i + (size_t)c] = a ? (uint8_t)MIN(255, (s[c] * 255 + a / 2) / a) : 0; } }
        /* up to 255 colors: themselves */
        uint32_t seen[1024]; uint8_t which[1024]; int colors = 0; memset(seen, 0xFF, sizeof seen); size_t i = 0;
        for (; i < n; i++) {
            if (!op[i]) { ix[i] = 255; continue; }
            uint32_t c = (uint32_t)px[3 * i] << 16 | (uint32_t)px[3 * i + 1] << 8 | px[3 * i + 2], k = (c * 2654435761u) >> 22;
            while (seen[k] != c && seen[k] != 0xFFFFFFFF) k = (k + 1) & 1023;
            if (seen[k] != c) { if (colors == 255) break; seen[k] = c; which[k] = (uint8_t)colors; memcpy(pal[colors++], px + 3 * i, 3); }
            ix[i] = which[k];
        }
        if (i < n) {
#define BIN(i) (((px[3 * (i)] >> 3) << 10) | ((px[3 * (i) + 1] >> 3) << 5) | (px[3 * (i) + 2] >> 3))
            memset(bins, 0, 32768 * sizeof *bins); int m = 0;
            for (i = 0; i < n; i++) if (op[i]) { Bin *q = bins + BIN(i); if (!q->n++) used[m++] = q; for (int c = 0; c < 3; c++) q->sum[c] += px[3 * i + (size_t)c]; }
            for (int k = 0; k < m; k++) for (int c = 0; c < 3; c++) used[k]->c[c] = (uint8_t)(used[k]->sum[c] / used[k]->n);
            median_cut(used, m, pal);
            for (i = 0; i < n; i++) ix[i] = op[i] ? bins[BIN(i)].box : 255;
        }
        uint8_t gce[] = {0x21, 0xF9, 4, (uint8_t)(2 << 2 | holes)};   /* (cleared after it: the next one may have holes) */ [o appendBytes:gce length:4]; le16(o, lround(delays[f].doubleValue * 100)); [o appendBytes:"\xFF" length:2];
        [o appendBytes:"\x2C\0\0\0" length:5]; le16(o, w); le16(o, h); [o appendBytes:"\x87" length:1]; [o appendBytes:pal length:768]; lzw(o, ix, n);
        free(px); free(ix); free(op);
    }
    free(bins); free(used); [o appendBytes:"\x3B" length:1]; return o;
}
