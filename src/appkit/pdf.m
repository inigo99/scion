/* pdf.m — drawings kept as PDF: the icons of many programs, loose or in an asset catalog (NSPDFImageRep), and Core Graphics' CGPDFDocument
 * and CGPDFPage. From the PDF 1.7 reference (ISO 32000-1): the objects are found by looking for them through the file, which needs no
 * cross-reference table; then the page's operators are done on Core Graphics: paths, clips, colors, gradients, images, forms and transparency.
 * Input is untrusted. ponytail: no text (its fonts are not read), encryption, blend modes, soft masks of a group, tilings or mesh shadings;
 * filters: Flate and DCT (a JPEG) */
#import "internal.h"
#include <dlfcn.h>

/* ======================================================================= objects */
@interface ScionPDFName : NSObject { @public NSString *s; } @end
@interface ScionPDFRef : NSObject { @public int n; } @end
@interface ScionPDFStream : NSObject { @public NSDictionary *d; NSData *raw; } @end
@implementation ScionPDFName - (void)dealloc { [s release]; [super dealloc]; } @end
@implementation ScionPDFRef @end
@implementation ScionPDFStream - (void)dealloc { [d release]; [raw release]; [super dealloc]; } @end
typedef struct { const uint8_t *p, *e; } Lex;
static BOOL space(int c) { return c == 0 || c == 9 || c == 10 || c == 12 || c == 13 || c == 32; }
static BOOL delim(int c) { return c == '(' || c == ')' || c == '<' || c == '>' || c == '[' || c == ']' || c == '{' || c == '}' || c == '/' || c == '%'; }
static void blanks(Lex *l) { while (l->p < l->e) { if (*l->p == '%') while (l->p < l->e && *l->p != 10 && *l->p != 13) l->p++; else if (space(*l->p)) l->p++; else break; } }
static int hex(int c) { return c >= '0' && c <= '9' ? c - '0' : (c | 32) >= 'a' && (c | 32) <= 'f' ? (c | 32) - 'a' + 10 : -1; }
/* an object, or an NSString: an operator or keyword. nil: the end, or something unreadable */
static id object(Lex *l, int depth) {
    blanks(l); if (l->p >= l->e || depth > 60) return nil;
    int c = *l->p;
    if (c == '/') {
        NSMutableData *b = [NSMutableData data]; l->p++;
        while (l->p < l->e && !space(*l->p) && !delim(*l->p)) { uint8_t k = *l->p++; if (k == '#' && l->e - l->p >= 2 && hex(l->p[0]) >= 0 && hex(l->p[1]) >= 0) { k = (uint8_t)(hex(l->p[0]) << 4 | hex(l->p[1])); l->p += 2; } [b appendBytes:&k length:1]; }
        ScionPDFName *n = [[[ScionPDFName alloc] init] autorelease]; n->s = [[NSString alloc] initWithData:b encoding:NSISOLatin1StringEncoding]; return n;
    }
    if (c == '(') {
        NSMutableData *b = [NSMutableData data]; int open = 1; l->p++;
        while (l->p < l->e) {
            uint8_t k = *l->p++; if (k == '(') open++; else if (k == ')' && !--open) break;
            else if (k == '\\' && l->p < l->e) {
                k = *l->p++; if (k >= '0' && k <= '7') { int v = k - '0'; for (int i = 0; i < 2 && l->p < l->e && *l->p >= '0' && *l->p <= '7'; i++) v = v * 8 + *l->p++ - '0'; k = (uint8_t)v; }
                else if (k == 'n') k = 10; else if (k == 'r') k = 13; else if (k == 't') k = 9; else if (k == 'b') k = 8; else if (k == 'f') k = 12; else if (k == 10 || k == 13) continue;
            } [b appendBytes:&k length:1];
        } return b;
    }
    if (c == '<' && l->p + 1 < l->e && l->p[1] == '<') {
        l->p += 2; NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (;;) {
            blanks(l); if (l->p >= l->e) return d; if (*l->p == '>') { l->p += MIN(2, l->e - l->p); return d; }
            id k = object(l, depth + 1), v = [k isKindOfClass:[ScionPDFName class]] ? object(l, depth + 1) : nil; if (!v) return d; if (![v isKindOfClass:[NSString class]]) d[((ScionPDFName *)k)->s] = v;
        }
    }
    if (c == '<') {
        NSMutableData *b = [NSMutableData data]; int half = -1; l->p++;
        while (l->p < l->e && *l->p != '>') { int h = hex(*l->p++); if (h < 0) continue; if (half < 0) half = h; else { uint8_t k = (uint8_t)(half << 4 | h); [b appendBytes:&k length:1]; half = -1; } }
        if (l->p < l->e) l->p++; if (half >= 0) { uint8_t k = (uint8_t)(half << 4); [b appendBytes:&k length:1]; } return b;
    }
    if (c == '[') { l->p++; NSMutableArray *a = [NSMutableArray array]; for (;;) { blanks(l); if (l->p >= l->e) return a; if (*l->p == ']') { l->p++; return a; } id v = object(l, depth + 1); if (!v) return a; [a addObject:v]; } }
    if ((c >= '0' && c <= '9') || c == '+' || c == '-' || c == '.') {
        const uint8_t *s = l->p; double sign = 1, v = 0, at = 0; BOOL whole = YES;
        for (; l->p < l->e && !space(*l->p) && !delim(*l->p); l->p++) { int k = *l->p; if (k == '-') sign = -1; else if (k == '.') { at = 1; whole = NO; } else if (k >= '0' && k <= '9') { if (at) { at /= 10; v += (k - '0') * at; } else v = v * 10 + k - '0'; } else if (k != '+') break; }
        if (l->p == s) l->p++;
        if (whole && sign > 0 && v < 1e7 && depth >= 0) {   /* "12 0 R" */
            Lex t = *l; blanks(&t); const uint8_t *g = t.p; while (t.p < t.e && *t.p >= '0' && *t.p <= '9') t.p++;
            if (t.p > g) { blanks(&t); if (t.p < t.e && *t.p == 'R' && (t.p + 1 == t.e || space(t.p[1]) || delim(t.p[1]))) { l->p = t.p + 1; ScionPDFRef *r = [[[ScionPDFRef alloc] init] autorelease]; r->n = (int)v; return r; } }
        } return @(sign * v);
    }
    const uint8_t *s = l->p; while (l->p < l->e && !space(*l->p) && !delim(*l->p)) l->p++; if (l->p == s) l->p++;
    NSString *w = [[[NSString alloc] initWithBytes:s length:(NSUInteger)(l->p - s) encoding:NSISOLatin1StringEncoding] autorelease];
    return [w isEqualToString:@"true"] ? (id)@YES : [w isEqualToString:@"false"] ? (id)@NO : [w isEqualToString:@"null"] ? (id)[NSNull null] : w;
}

/* ======================================================================= the document */
@interface ScionPDF : NSObject { @public NSMutableDictionary *objs; NSMutableArray *pages; NSMutableDictionary *open; } @end
@interface ScionPDFPage : NSObject { @public ScionPDF *doc; /* which has it */ NSDictionary *d; NSInteger number; } @end
@implementation ScionPDFPage - (void)dealloc { [d release]; [super dealloc]; } @end
@implementation ScionPDF
- (void)dealloc { [objs release]; [pages release]; [open release]; [super dealloc]; }
static id deref(ScionPDF *f, id o) { for (int i = 0; i < 20 && [o isKindOfClass:[ScionPDFRef class]]; i++) o = f->objs[@(((ScionPDFRef *)o)->n)]; return o == [NSNull null] || [o isKindOfClass:[ScionPDFRef class]] ? nil : o; }
static id at(ScionPDF *f, id d, NSString *k, Class c) { d = deref(f, d); if ([d isKindOfClass:[ScionPDFStream class]]) d = ((ScionPDFStream *)d)->d; id v = [d isKindOfClass:[NSDictionary class]] ? deref(f, d[k]) : nil; return [v isKindOfClass:c] ? v : nil; }
static NSString *name_at(ScionPDF *f, id d, NSString *k) { ScionPDFName *n = at(f, d, k, [ScionPDFName class]); return n ? n->s : nil; }
static double num_at(ScionPDF *f, id d, NSString *k, double v) { NSNumber *n = at(f, d, k, [NSNumber class]); return n ? n.doubleValue : v; }
static int nums(ScionPDF *f, id a, CGFloat *out, int max) { a = deref(f, a); int n = 0; if ([a isKindOfClass:[NSArray class]]) for (id o in a) { if (n >= max) break; o = deref(f, o); out[n++] = [o isKindOfClass:[NSNumber class]] ? [o doubleValue] : 0; } return n; }
static NSData *inflated(NSData *d) {
    static int (*un)(uint8_t *, unsigned long *, const uint8_t *, unsigned long); if (!un) un = dlsym(dlopen("/usr/lib/libz.1.dylib", RTLD_NOW), "uncompress"); if (!un) return nil;
    for (NSUInteger n = MAX(d.length * 4, 4096u); n <= 1u << 28; n *= 4) {
        NSMutableData *o = [NSMutableData dataWithLength:n]; unsigned long got = n; int r = un(o.mutableBytes, &got, d.bytes, d.length);
        if (r == -5 && got == n) continue;   /* Z_BUF_ERROR: it did not fit */
        o.length = got; return got ? o : nil;
    } return nil;
}
/* the rows of a PNG or a TIFF before their compression */
static NSData *unpredicted(NSData *d, int kind, int colors, int bits, int columns) {
    if (kind < 2 || colors < 1 || colors > 32 || bits < 1 || bits > 16 || columns < 1 || columns > 1 << 20) return d;
    NSUInteger bpp = (NSUInteger)MAX(1, colors * bits / 8), row = ((NSUInteger)columns * (NSUInteger)colors * (NSUInteger)bits + 7) / 8, step = row + (kind >= 10), rows = d.length / step; const uint8_t *s = d.bytes;
    NSMutableData *o = [NSMutableData dataWithLength:rows * row]; uint8_t *w = o.mutableBytes;
    for (NSUInteger y = 0; y < rows; y++) {
        const uint8_t *in = s + y * step, *up = y ? w + (y - 1) * row : NULL; uint8_t *out = w + y * row; int f = kind >= 10 ? *in++ : 1;
        for (NSUInteger x = 0; x < row; x++) {
            int a = x >= bpp ? out[x - bpp] : 0, b = up ? up[x] : 0, c = up && x >= bpp ? up[x - bpp] : 0, k = 0;
            if (f == 1) k = a; else if (f == 2) k = b; else if (f == 3) k = (a + b) / 2; else if (f == 4) { int p = a + b - c, pa = abs(p - a), pb = abs(p - b), pc = abs(p - c); k = pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
            out[x] = (uint8_t)(in[x] + k);
        }
    } return o;
}
/* the bytes of a stream; *jpeg: they are a JPEG */
static NSData *contents(ScionPDF *f, ScionPDFStream *s, BOOL *jpeg) {
    if (jpeg) *jpeg = NO; if (![s isKindOfClass:[ScionPDFStream class]]) return nil;
    id fl = deref(f, s->d[@"Filter"]), pa = deref(f, s->d[@"DecodeParms"]); NSArray *fs = !fl ? @[] : [fl isKindOfClass:[NSArray class]] ? fl : @[fl]; NSData *d = s->raw;
    for (NSUInteger i = 0; i < fs.count && d; i++) {
        ScionPDFName *n = deref(f, fs[i]); if (![n isKindOfClass:[ScionPDFName class]]) return nil; id p = [pa isKindOfClass:[NSArray class]] ? (i < [pa count] ? pa[i] : nil) : pa;
        if ([n->s isEqualToString:@"FlateDecode"] || [n->s isEqualToString:@"Fl"]) d = unpredicted(inflated(d), (int)num_at(f, p, @"Predictor", 1), (int)num_at(f, p, @"Colors", 1), (int)num_at(f, p, @"BitsPerComponent", 8), (int)num_at(f, p, @"Columns", 1));
        else if ([n->s isEqualToString:@"DCTDecode"] || [n->s isEqualToString:@"DCT"]) { if (jpeg) *jpeg = YES; return d; }
        else return nil;
    } return d;
}
static void collect(ScionPDF *f, id node, NSDictionary *from, int depth) {   /* the pages, each with what it has from the nodes over it */
    NSDictionary *d = deref(f, node); if (![d isKindOfClass:[NSDictionary class]] || depth > 40 || f->pages.count > 100000) return;
    NSMutableDictionary *m = [NSMutableDictionary dictionaryWithDictionary:from]; for (NSString *k in @[@"Resources", @"MediaBox", @"CropBox", @"Rotate"]) if (d[k]) m[k] = d[k];
    NSArray *kids = at(f, d, @"Kids", [NSArray class]); if (kids) { for (id k in kids) collect(f, k, m, depth + 1); return; }
    [m addEntriesFromDictionary:d]; ScionPDFPage *p = [[[ScionPDFPage alloc] init] autorelease]; p->d = [m retain]; p->doc = f; p->number = (NSInteger)f->pages.count + 1; [f->pages addObject:p];
}
static ScionPDF *document(NSData *data) {
    const uint8_t *b = data.bytes, *e = b + data.length; if (data.length < 20 || !memmem(b, MIN(data.length, 1024u), "%PDF-", 5)) return nil;
    ScionPDF *f = [[[ScionPDF alloc] init] autorelease]; f->objs = [[NSMutableDictionary alloc] init]; f->pages = [[NSMutableArray alloc] init]; f->open = [[NSMutableDictionary alloc] init]; id root = nil;
    for (const uint8_t *p = b; (p = memmem(p, (size_t)(e - p), "obj", 3)); ) {
        const uint8_t *q = p; Lex l = {p + 3, e}; p += 3;
        if (q == b || !space(q[-1])) continue;   /* "endobj" */
        int part = 0, n = 0, mul = 1; const uint8_t *s = q; while (part < 2) { while (s > b && space(s[-1])) s--; const uint8_t *z = s; n = 0; mul = 1; while (s > b && s[-1] >= '0' && s[-1] <= '9' && z - s < 9) { s--; n += (*s - '0') * mul; mul *= 10; } if (z == s) break; part++; }
        if (part < 2) continue; id o = object(&l, 0); if (!o || [o isKindOfClass:[NSString class]]) continue; blanks(&l);
        if ([o isKindOfClass:[NSDictionary class]] && e - l.p > 6 && !memcmp(l.p, "stream", 6)) {
            const uint8_t *d = l.p + 6; if (d < e && *d == 13) d++; if (d < e && *d == 10) d++;
            id len = o[@"Length"]; NSUInteger k = [len isKindOfClass:[NSNumber class]] && [len doubleValue] >= 0 && [len doubleValue] <= e - d ? [len unsignedIntegerValue] : NSNotFound; const uint8_t *x = k == NSNotFound ? NULL : d + k; if (x) while (x < e && space(*x)) x++;
            if (!x || e - x < 9 || memcmp(x, "endstream", 9)) { x = memmem(d, (size_t)(e - d), "endstream", 9); if (!x) x = e; k = (NSUInteger)(x - d); if (k && d[k - 1] == 10) k--; if (k && d[k - 1] == 13) k--; }
            ScionPDFStream *st = [[[ScionPDFStream alloc] init] autorelease]; st->d = [o retain]; st->raw = [[NSData alloc] initWithBytes:d length:k]; o = st; l.p = x; if ([name_at(f, st, @"Type") isEqualToString:@"XRef"] && st->d[@"Root"]) root = st->d[@"Root"];
        }
        f->objs[@(n)] = o; p = MAX(p, l.p);
    }
    for (ScionPDFStream *s in f->objs.allValues) {   /* objects kept inside streams */
        if (![s isKindOfClass:[ScionPDFStream class]] || ![name_at(f, s, @"Type") isEqualToString:@"ObjStm"]) continue;
        NSData *d = contents(f, s, NULL); int n = (int)num_at(f, s, @"N", 0); NSUInteger first = (NSUInteger)MAX(0, num_at(f, s, @"First", 0)); if (!d || first > d.length) continue; Lex h = {d.bytes, (const uint8_t *)d.bytes + first};
        for (int i = 0; i < n; i++) { id k = object(&h, -1), o = object(&h, -1); if (![k isKindOfClass:[NSNumber class]] || ![o isKindOfClass:[NSNumber class]]) break; double off = [o doubleValue]; if (off < 0 || off >= d.length - first) continue; Lex l = {(const uint8_t *)d.bytes + first + (size_t)off, (const uint8_t *)d.bytes + d.length}; id v = object(&l, 0); if (v && !f->objs[k]) f->objs[k] = v; }
    }
    for (const uint8_t *p = b; (p = memmem(p, (size_t)(e - p), "trailer", 7)); p += 7) { Lex l = {p + 7, e}; id t = object(&l, 0); if ([t isKindOfClass:[NSDictionary class]]) { if (t[@"Encrypt"]) return nil; if (t[@"Root"]) root = t[@"Root"]; } }
    if (!at(f, root, @"Pages", [NSDictionary class])) for (id o in f->objs.allValues) if ([name_at(f, o, @"Type") isEqualToString:@"Catalog"]) root = o;
    collect(f, at(f, root, @"Pages", [NSDictionary class]), @{}, 0); return f->pages.count ? f : nil;
}
@end
static CGRect box(ScionPDFPage *p, ScionPDF *f, NSString *k) { CGFloat v[4]; if (nums(f, p->d[k], v, 4) < 4) return CGRectNull; return CGRectMake(MIN(v[0], v[2]), MIN(v[1], v[3]), fabs(v[2] - v[0]), fabs(v[3] - v[1])); }
static CGRect page_box(ScionPDFPage *p, ScionPDF *f, BOOL crop) { CGRect m = box(p, f, @"MediaBox"), c = crop ? box(p, f, @"CropBox") : CGRectNull; if (CGRectIsNull(m)) m = CGRectMake(0, 0, 612, 792); if (CGRectIsNull(c)) return m; c = CGRectIntersection(c, m); return CGRectIsEmpty(c) ? m : c; }

/* ======================================================================= colors and functions */
static int function(ScionPDF *f, id fn, const CGFloat *in, int nin, CGFloat *out, int depth) {   /* how many values it gives, at most 8 */
    fn = deref(f, fn); if (depth > 8) return 0;
    if ([fn isKindOfClass:[NSArray class]]) { int n = 0; for (id o in fn) if (n < 8) { CGFloat t[8]; if (function(f, o, in, nin, t, depth + 1)) out[n++] = t[0]; } return n; }
    CGFloat dom[16] = {0, 1}, x = in[0]; nums(f, at(f, fn, @"Domain", [NSArray class]), dom, 16); x = MAX(dom[0], MIN(dom[1], x)); int kind = (int)num_at(f, fn, @"FunctionType", -1);
    if (kind == 2) { CGFloat a[8] = {0}, b[8] = {1}; int na = nums(f, at(f, fn, @"C0", [NSArray class]), a, 8), nb = nums(f, at(f, fn, @"C1", [NSArray class]), b, 8), n = MAX(1, MAX(na, nb)); double p = pow(x, num_at(f, fn, @"N", 1)); for (int i = 0; i < n; i++) out[i] = a[i] + p * (b[i] - a[i]); return n; }
    if (kind == 3) {
        NSArray *fs = at(f, fn, @"Functions", [NSArray class]); CGFloat bo[64], en[128]; int nb = nums(f, at(f, fn, @"Bounds", [NSArray class]), bo, 64), ne = nums(f, at(f, fn, @"Encode", [NSArray class]), en, 128), i = 0; while (i < nb && x >= bo[i]) i++; if (i >= (int)fs.count || 2 * i + 1 >= ne) return 0;
        CGFloat lo = i ? bo[i - 1] : dom[0], hi = i < nb ? bo[i] : dom[1], y = hi > lo ? en[2 * i] + (x - lo) / (hi - lo) * (en[2 * i + 1] - en[2 * i]) : en[2 * i]; return function(f, fs[(NSUInteger)i], &y, 1, out, depth + 1);
    }
    if (kind == 0) {   /* a table of samples. ponytail: of one input, of 8 or 16 bits */
        NSData *d = f->open[[NSValue valueWithPointer:fn]] ?: contents(f, fn, NULL); if (!d) return 0; f->open[[NSValue valueWithPointer:fn]] = d; CGFloat sz[4], r[16], de[16]; int bits = (int)num_at(f, fn, @"BitsPerSample", 8), n = nums(f, at(f, fn, @"Range", [NSArray class]), r, 16) / 2, by = bits / 8; if (nums(f, at(f, fn, @"Size", [NSArray class]), sz, 4) != 1 || sz[0] < 1 || n < 1 || (bits != 8 && bits != 16)) return 0;
        if (nums(f, at(f, fn, @"Decode", [NSArray class]), de, 16) < 2 * n) memcpy(de, r, sizeof de); CGFloat t = dom[1] > dom[0] ? (x - dom[0]) / (dom[1] - dom[0]) * (sz[0] - 1) : 0; NSUInteger i0 = (NSUInteger)t, i1 = MIN(i0 + 1, (NSUInteger)sz[0] - 1); if ((i1 + 1) * (NSUInteger)(n * by) > d.length) return 0; const uint8_t *p = d.bytes;
        for (int i = 0; i < n; i++) { const uint8_t *a = p + (i0 * (NSUInteger)n + (NSUInteger)i) * (NSUInteger)by, *b = p + (i1 * (NSUInteger)n + (NSUInteger)i) * (NSUInteger)by; double u = by == 1 ? a[0] / 255. : (a[0] << 8 | a[1]) / 65535., v = by == 1 ? b[0] / 255. : (b[0] << 8 | b[1]) / 65535.; out[i] = de[2 * i] + (u + (v - u) * (t - (double)i0)) * (de[2 * i + 1] - de[2 * i]); } return n;
    } return 0;
}
/* how many components a color space has: 1 gray, 3 RGB, 4 CMYK; 0 a pattern; -1 indexed or -2 a tint (Separation, DeviceN), which are worked out in rgb() */
static int components(ScionPDF *f, id cs) {
    cs = deref(f, cs); NSArray *a = [cs isKindOfClass:[NSArray class]] && [cs count] ? cs : nil; ScionPDFName *n = a ? deref(f, a[0]) : cs; NSString *k = [n isKindOfClass:[ScionPDFName class]] ? n->s : @"";
    if ([k isEqualToString:@"DeviceGray"] || [k isEqualToString:@"G"] || [k isEqualToString:@"CalGray"]) return 1; if ([k isEqualToString:@"DeviceCMYK"] || [k isEqualToString:@"CMYK"]) return 4; if ([k isEqualToString:@"Pattern"]) return 0;
    if ([k isEqualToString:@"ICCBased"] && a.count > 1) { int c = (int)num_at(f, a[1], @"N", 3); return c == 1 || c == 4 ? c : 3; } if (([k isEqualToString:@"Indexed"] || [k isEqualToString:@"I"]) && a.count > 3) return -1; if (([k isEqualToString:@"Separation"] || [k isEqualToString:@"DeviceN"]) && a.count > 3) return -2; return 3;
}
static void rgb(ScionPDF *f, id cs, const CGFloat *v, CGFloat *o, int depth) {
    int n = components(f, cs); o[0] = o[1] = o[2] = 0; if (depth > 4) return;
    if (n == 1) o[0] = o[1] = o[2] = v[0]; else if (n == 3) memcpy(o, v, 3 * sizeof *o); else if (n == 4) for (int i = 0; i < 3; i++) o[i] = (1 - MIN(1, v[i])) * (1 - MIN(1, v[3]));
    else if (n == -1) {
        NSArray *a = deref(f, cs); id t = deref(f, a[3]); NSData *d = [t isKindOfClass:[NSData class]] ? t : contents(f, t, NULL); int b = components(f, a[1]); if (b < 1) return; NSUInteger i = (NSUInteger)MAX(0, v[0]) * (NSUInteger)b; CGFloat c[4] = {0};
        if (i + (NSUInteger)b <= d.length) for (int k = 0; k < b; k++) c[k] = ((const uint8_t *)d.bytes)[i + (NSUInteger)k] / 255.; rgb(f, a[1], c, o, depth + 1);
    } else if (n == -2) { NSArray *a = deref(f, cs); CGFloat c[8] = {0}; if (function(f, a[3], v, 1, c, 0)) rgb(f, a[2], c, o, depth + 1); else o[0] = o[1] = o[2] = 1 - v[0]; }
}
static void shade(ScionPDF *f, id sh, CGContextRef c) {   /* fills the clip */
    sh = deref(f, sh); int kind = (int)num_at(f, sh, @"ShadingType", 0); CGFloat q[6], d[2] = {0, 1}; id cs = at(f, sh, @"ColorSpace", [NSObject class]), fn = at(f, sh, @"Function", [NSObject class]); if ((kind != 2 && kind != 3) || nums(f, at(f, sh, @"Coords", [NSArray class]), q, 6) < (kind == 2 ? 4 : 6)) return;
    nums(f, at(f, sh, @"Domain", [NSArray class]), d, 2); enum { STEPS = 33 }; CGFloat at_[STEPS]; NSMutableArray *k = [NSMutableArray array];
    for (int i = 0; i < STEPS; i++) { CGFloat t = d[0] + (d[1] - d[0]) * i / (STEPS - 1), v[8] = {0}, o[4] = {0, 0, 0, 1}; at_[i] = i / (CGFloat)(STEPS - 1); if (!function(f, fn, &t, 1, v, 0)) return; rgb(f, cs, v, o, 0); [k addObject:(id)[NSColor colorWithSRGBRed:o[0] green:o[1] blue:o[2] alpha:1].CGColor]; }
    NSArray *x = at(f, sh, @"Extend", [NSArray class]); CGGradientDrawingOptions op = 0; if (x.count > 1) { if ([deref(f, x[0]) boolValue]) op |= kCGGradientDrawsBeforeStartLocation; if ([deref(f, x[1]) boolValue]) op |= kCGGradientDrawsAfterEndLocation; }
    CGGradientRef g = CGGradientCreateWithColors(NULL, (CFArrayRef)k, at_); if (kind == 2) CGContextDrawLinearGradient(c, g, CGPointMake(q[0], q[1]), CGPointMake(q[2], q[3]), op); else CGContextDrawRadialGradient(c, g, CGPointMake(q[0], q[1]), q[2], CGPointMake(q[3], q[4]), q[5], op); CGGradientRelease(g);
}

/* ======================================================================= images */
static NSBitmapImageRep *picture(ScionPDF *f, ScionPDFStream *s, const CGFloat *ink) {
    int w = (int)num_at(f, s, @"Width", 0), h = (int)num_at(f, s, @"Height", 0), bits = (int)num_at(f, s, @"BitsPerComponent", 8); BOOL stencil = [at(f, s, @"ImageMask", [NSNumber class]) boolValue], jpeg; if (w < 1 || h < 1 || w > 16384 || h > 16384 || (long)w * h > 1 << 26) return nil;
    NSData *d = contents(f, s, &jpeg); if (!d) return nil; if (stencil) bits = 1; CGFloat de[8]; int nd = nums(f, at(f, s, @"Decode", [NSArray class]), de, 8);
    NSBitmapImageRep *r = [[[NSBitmapImageRep alloc] _mwInitWidth:(size_t)w height:(size_t)h] autorelease]; uint8_t *px = r.bitmapData; NSInteger bpr = r.bytesPerRow;
    id cs = at(f, s, @"ColorSpace", [NSObject class]); int n = stencil ? 1 : components(f, cs), k = n < 0 ? 1 : n;
    if (jpeg) { CGContextRef c = [NSGraphicsContext graphicsContextWithBitmapImageRep:r].CGContext; CGImageRef i = [[NSBitmapImageRep imageRepWithData:d] CGImage]; if (!i) return nil; CGContextDrawImage(c, CGRectMake(0, 0, w, h), i); }
    else {
        NSUInteger row = ((NSUInteger)w * (NSUInteger)k * (NSUInteger)bits + 7) / 8; if (!k || (bits != 1 && bits != 2 && bits != 4 && bits != 8 && bits != 16) || row * (NSUInteger)h > d.length) return nil; double top = (1 << MIN(bits, 8)) - 1;
        CGFloat (*pal)[3] = NULL; NSMutableData *hold = nil; if (n < 0 && bits <= 8) { hold = [NSMutableData dataWithLength:sizeof(CGFloat[3]) * 256]; pal = hold.mutableBytes; for (int i = 0; i <= (int)top; i++) { CGFloat v = n == -1 ? i : i / top; rgb(f, cs, &v, pal[i], 0); } }
        for (int y = 0; y < h; y++) {
            const uint8_t *in = (const uint8_t *)d.bytes + (NSUInteger)y * row; uint8_t *o = px + y * bpr;
            for (int x = 0; x < w; x++, o += 4) {
                int v[4] = {0}; for (int i = 0; i < k; i++) { int j = x * k + i; v[i] = bits == 8 ? in[j] : bits == 16 ? in[2 * j] : in[j * bits / 8] >> (8 - bits - j * bits % 8) & (int)top; }
                if (stencil) { BOOL paint = v[0] == (nd > 0 && de[0] == 1); for (int i = 0; i < 3; i++) o[i] = paint ? (uint8_t)lround(ink[i] * 255) : 0; o[3] = paint ? 255 : 0; continue; }
                CGFloat c[4], q[3]; if (pal) memcpy(q, pal[v[0]], sizeof q); else { for (int i = 0; i < k; i++) { c[i] = v[i] / top; if (nd >= 2 * k) c[i] = de[2 * i] + c[i] * (de[2 * i + 1] - de[2 * i]); } rgb(f, cs, c, q, 0); }
                for (int i = 0; i < 3; i++) o[i] = (uint8_t)lround(MAX(0, MIN(1, q[i])) * 255); o[3] = 255;
            }
        }
    }
    ScionPDFStream *m = at(f, s, @"SMask", [ScionPDFStream class]); BOOL cut = NO; if (!m) { m = at(f, s, @"Mask", [ScionPDFStream class]); cut = m != nil; }
    if (m && m != s && !m->d[@"SMask"]) {
        CGFloat black[3] = {0}; NSBitmapImageRep *a = picture(f, m, black); if (!a) return r; int aw = (int)a.pixelsWide, ah = (int)a.pixelsHigh;
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { uint8_t *o = px + y * bpr + x * 4; const uint8_t *q = a.bitmapData + (NSInteger)((long)y * ah / h) * a.bytesPerRow + (long)x * aw / w * 4; int v = cut ? q[3] : q[0]; for (int i = 0; i < 4; i++) o[i] = (uint8_t)(o[i] * v / 255); }
    } return r;
}

/* ======================================================================= the page's operators */
typedef struct { id fill, stroke; CGFloat f[3], s[3]; id fp, sp; } Ink;   /* color spaces, colors and patterns (of the document, or autoreleased) */
static void run(ScionPDF *f, NSData *code, id res, CGContextRef c, Ink ink, CGAffineTransform base, int depth) {
    if (!code || depth > 12) return; Lex l = {code.bytes, (const uint8_t *)code.bytes + code.length}; NSMutableArray *st = [NSMutableArray array]; Ink saved[64]; int deep = 0, clip = 0; CGMutablePathRef path = CGPathCreateMutable(); CGPoint cur = {0, 0}; res = deref(f, res);
    id o; long steps = 0;
    while ((o = object(&l, -1)) && steps++ < 5000000) {
        if (![o isKindOfClass:[NSString class]] ) { [st addObject:o]; if (st.count > 200) [st removeAllObjects]; continue; }
        const char *w = [o UTF8String]; CGFloat v[8] = {0}; int n = 0; for (id x in st) if ([x isKindOfClass:[NSNumber class]] && n < 8) v[n++] = [x doubleValue]; id last = st.lastObject; NSString *nm = [last isKindOfClass:[ScionPDFName class]] ? ((ScionPDFName *)last)->s : nil;
#define IS(s) !strcmp(w, s)
        if (IS("q")) { CGContextSaveGState(c); if (deep < 64) saved[deep] = ink; deep++; }
        else if (IS("Q")) { if (deep > 0) { CGContextRestoreGState(c); if (--deep < 64) ink = saved[deep]; } }
        else if (IS("cm") && n >= 6) CGContextConcatCTM(c, CGAffineTransformMake(v[0], v[1], v[2], v[3], v[4], v[5]));
        else if (IS("w")) CGContextSetLineWidth(c, v[0]); else if (IS("J")) CGContextSetLineCap(c, (CGLineCap)MIN(2, MAX(0, (int)v[0]))); else if (IS("j")) CGContextSetLineJoin(c, (CGLineJoin)MIN(2, MAX(0, (int)v[0]))); else if (IS("M")) CGContextSetMiterLimit(c, v[0]);
        else if (IS("d")) { CGFloat a[16]; int k = nums(f, st.firstObject, a, 16); CGFloat sum = 0; for (int i = 0; i < k; i++) sum += a[i]; CGContextSetLineDash(c, n ? v[n - 1] : 0, a, sum > 0 ? (size_t)k : 0); }
        else if (IS("m")) { cur = CGPointMake(v[0], v[1]); CGPathMoveToPoint(path, NULL, v[0], v[1]); }
        else if (IS("re")) { CGPathMoveToPoint(path, NULL, v[0], v[1]); CGPathAddLineToPoint(path, NULL, v[0] + v[2], v[1]); CGPathAddLineToPoint(path, NULL, v[0] + v[2], v[1] + v[3]); CGPathAddLineToPoint(path, NULL, v[0], v[1] + v[3]); CGPathCloseSubpath(path); cur = CGPointMake(v[0], v[1]); }   /* (one of a negative size goes round the other way, and is a hole) */
        else if (IS("l") || IS("c") || IS("v") || IS("y")) {
            if (CGPathIsEmpty(path)) CGPathMoveToPoint(path, NULL, v[0], v[1]);
            if (IS("l")) CGPathAddLineToPoint(path, NULL, v[0], v[1]); else if (IS("c")) CGPathAddCurveToPoint(path, NULL, v[0], v[1], v[2], v[3], v[4], v[5]); else if (IS("v")) CGPathAddCurveToPoint(path, NULL, cur.x, cur.y, v[0], v[1], v[2], v[3]); else CGPathAddCurveToPoint(path, NULL, v[0], v[1], v[2], v[3], v[2], v[3]);
            cur = CGPathGetCurrentPoint(path);
        } else if (IS("h")) { if (!CGPathIsEmpty(path)) CGPathCloseSubpath(path); }
        else if (IS("W")) clip = 1; else if (IS("W*")) clip = 2;
        else if (IS("n") || IS("f") || IS("F") || IS("f*") || IS("S") || IS("s") || IS("B") || IS("B*") || IS("b") || IS("b*")) {
            BOOL eo = strchr(w, '*') != NULL, paint = strchr("fFBb", *w) != NULL, line = strchr("SsBb", *w) != NULL; if ((*w == 's' || *w == 'b') && !CGPathIsEmpty(path)) CGPathCloseSubpath(path);
            if (!CGPathIsEmpty(path)) {
                if (paint && ink.fp) { CGFloat m[6] = {1, 0, 0, 1, 0, 0}; nums(f, at(f, ink.fp, @"Matrix", [NSArray class]), m, 6); CGContextSaveGState(c); CGContextAddPath(c, path); eo ? CGContextEOClip(c) : CGContextClip(c); CGContextConcatCTM(c, CGAffineTransformConcat(base, CGAffineTransformInvert(CGContextGetCTM(c)))); CGContextConcatCTM(c, CGAffineTransformMake(m[0], m[1], m[2], m[3], m[4], m[5])); shade(f, at(f, ink.fp, @"Shading", [NSObject class]), c); CGContextRestoreGState(c); }
                else if (paint) { CGContextSetRGBFillColor(c, ink.f[0], ink.f[1], ink.f[2], 1); CGContextAddPath(c, path); eo ? CGContextEOFillPath(c) : CGContextFillPath(c); }
                if (line) { CGContextSetRGBStrokeColor(c, ink.s[0], ink.s[1], ink.s[2], 1); CGContextAddPath(c, path); CGContextStrokePath(c); }
            }
            if (clip) { CGContextAddPath(c, path); clip == 2 ? CGContextEOClip(c) : CGContextClip(c); clip = 0; } CGPathRelease(path); path = CGPathCreateMutable();
        }
        else if (IS("g") || IS("rg") || IS("k") || IS("G") || IS("RG") || IS("K")) {
            BOOL up = *w < 'a'; ScionPDFName *cs = [[[ScionPDFName alloc] init] autorelease]; cs->s = [(IS("g") || IS("G") ? @"DeviceGray" : IS("k") || IS("K") ? @"DeviceCMYK" : @"DeviceRGB") copy];
            if (up) { ink.stroke = cs; rgb(f, cs, v, ink.s, 0); } else { ink.fill = cs; ink.fp = nil; rgb(f, cs, v, ink.f, 0); }
        }
        else if ((IS("cs") || IS("CS")) && nm) { id cs = at(f, at(f, res, @"ColorSpace", [NSDictionary class]), nm, [NSObject class]) ?: last; CGFloat z[4] = {0, 0, 0, components(f, cs) == 4}; if (components(f, cs) == -2) z[0] = 1; if (*w == 'c') { ink.fill = cs; ink.fp = nil; rgb(f, cs, z, ink.f, 0); } else { ink.stroke = cs; rgb(f, cs, z, ink.s, 0); } }
        else if (IS("sc") || IS("scn")) { ink.fp = nil; if (nm) { id p = at(f, at(f, res, @"Pattern", [NSDictionary class]), nm, [NSObject class]); if (num_at(f, p, @"PatternType", 0) == 2) ink.fp = p; } else if (n) rgb(f, ink.fill, v, ink.f, 0); }
        else if (IS("SC") || IS("SCN")) { if (n) rgb(f, ink.stroke, v, ink.s, 0); }
        else if (IS("gs") && nm) {
            id g = at(f, at(f, res, @"ExtGState", [NSDictionary class]), nm, [NSDictionary class]); double a = num_at(f, g, @"ca", -1), lw = num_at(f, g, @"LW", -1);
            if (a < 0) a = num_at(f, g, @"CA", -1); if (a >= 0) CGContextSetAlpha(c, a); if (lw >= 0) CGContextSetLineWidth(c, lw);   /* ponytail: one opacity for fills and lines */
        }
        else if (IS("sh") && nm) shade(f, at(f, at(f, res, @"Shading", [NSDictionary class]), nm, [NSObject class]), c);
        else if (IS("Do") && nm) {
            ScionPDFStream *x = at(f, at(f, res, @"XObject", [NSDictionary class]), nm, [ScionPDFStream class]); NSString *k = name_at(f, x, @"Subtype");
            if ([k isEqualToString:@"Image"]) { NSBitmapImageRep *r = picture(f, x, ink.f); if (r) CGContextDrawImage(c, CGRectMake(0, 0, 1, 1), r.CGImage); }
            else if ([k isEqualToString:@"Form"]) {
                CGFloat m[6] = {1, 0, 0, 1, 0, 0}, b[4]; nums(f, x->d[@"Matrix"], m, 6); CGContextSaveGState(c); CGContextConcatCTM(c, CGAffineTransformMake(m[0], m[1], m[2], m[3], m[4], m[5]));
                if (nums(f, x->d[@"BBox"], b, 4) == 4) CGContextClipToRect(c, CGRectMake(MIN(b[0], b[2]), MIN(b[1], b[3]), fabs(b[2] - b[0]), fabs(b[3] - b[1])));
                BOOL group = x->d[@"Group"] != nil; if (group) CGContextBeginTransparencyLayer(c, NULL); run(f, contents(f, x, NULL), x->d[@"Resources"] ?: res, c, ink, base, depth + 1); if (group) CGContextEndTransparencyLayer(c); CGContextRestoreGState(c);
            }
        }
        else if (IS("BI")) {   /* an image in the line. ponytail: passed over */
            const uint8_t *z = l.p; while ((z = memmem(z, (size_t)(l.e - z), "EI", 2)) && !(space(z[-1]) && (z + 2 == l.e || space(z[2])))) z += 2; if (!z) break; l.p = z + 2;
        }
#undef IS
        [st removeAllObjects];
    }
    while (deep-- > 0) CGContextRestoreGState(c); CGPathRelease(path);
}
static void draw_page(ScionPDF *f, ScionPDFPage *p, CGContextRef c) {
    id k = deref(f, p->d[@"Contents"]); NSMutableData *code = [NSMutableData data]; for (id s in [k isKindOfClass:[NSArray class]] ? k : k ? @[k] : @[]) { NSData *d = contents(f, deref(f, s), NULL); if (d) { [code appendData:d]; [code appendBytes:"\n" length:1]; } }
    Ink ink = {0}; ScionPDFName *gray = [[[ScionPDFName alloc] init] autorelease]; gray->s = [@"DeviceGray" copy]; ink.fill = ink.stroke = gray;
    CGContextSaveGState(c); CGContextSetLineWidth(c, 1); @autoreleasepool { run(f, code, p->d[@"Resources"], c, ink, CGContextGetCTM(c), 0); } CGContextRestoreGState(c);
}

/* ======================================================================= Core Graphics' names, and the image */
typedef struct CGPDFDocument *CGPDFDocumentRef; typedef struct CGPDFPage *CGPDFPageRef; typedef enum { kCGPDFMediaBox, kCGPDFCropBox, kCGPDFBleedBox, kCGPDFTrimBox, kCGPDFArtBox } CGPDFBox;
#define DOC(d) ((ScionPDF *)(d))
#define PAGE(p) ((ScionPDFPage *)(p))
CGPDFDocumentRef CGPDFDocumentCreateWithProvider(CGDataProviderRef p) { return (CGPDFDocumentRef)[document([(NSData *)CGDataProviderCopyData(p) autorelease]) retain]; }
CGPDFDocumentRef CGPDFDocumentCreateWithURL(CFURLRef u) { return (CGPDFDocumentRef)[document([NSData dataWithContentsOfURL:(NSURL *)u]) retain]; }
CGPDFDocumentRef CGPDFDocumentRetain(CGPDFDocumentRef d) { return (CGPDFDocumentRef)[DOC(d) retain]; } void CGPDFDocumentRelease(CGPDFDocumentRef d) { [DOC(d) release]; }
size_t CGPDFDocumentGetNumberOfPages(CGPDFDocumentRef d) { return DOC(d) ? DOC(d)->pages.count : 0; }
bool CGPDFDocumentIsEncrypted(CGPDFDocumentRef d) { return false; } bool CGPDFDocumentIsUnlocked(CGPDFDocumentRef d) { return true; } bool CGPDFDocumentUnlockWithPassword(CGPDFDocumentRef d, const char *p) { return true; }
CGPDFPageRef CGPDFDocumentGetPage(CGPDFDocumentRef d, size_t n) { ScionPDF *f = DOC(d); if (!f || n < 1 || n > f->pages.count) return NULL; ScionPDFPage *p = f->pages[n - 1]; return (CGPDFPageRef)p; }   /* (it lives as long as its document) */
CGPDFPageRef CGPDFPageRetain(CGPDFPageRef p) { if (p) [PAGE(p)->doc retain]; return p; } void CGPDFPageRelease(CGPDFPageRef p) { if (p) [PAGE(p)->doc release]; } CGPDFDocumentRef CGPDFPageGetDocument(CGPDFPageRef p) { return p ? (CGPDFDocumentRef)PAGE(p)->doc : NULL; }
size_t CGPDFPageGetPageNumber(CGPDFPageRef p) { return p ? (size_t)PAGE(p)->number : 0; }
static CGRect box_of(ScionPDFPage *p, CGPDFBox b) { return page_box(p, p->doc, b != kCGPDFMediaBox); }   /* ponytail: bleed, trim and art are the crop box */
CGRect CGPDFPageGetBoxRect(CGPDFPageRef p, CGPDFBox b) { return p ? box_of(PAGE(p), b) : CGRectNull; }
int CGPDFPageGetRotationAngle(CGPDFPageRef p) { if (!p) return 0; int a = (int)num_at(PAGE(p)->doc, PAGE(p)->d, @"Rotate", 0) % 360; return a < 0 ? a + 360 : a; }
CGAffineTransform CGPDFPageGetDrawingTransform(CGPDFPageRef p, CGPDFBox b, CGRect r, int turn, bool keep) {
    if (!p) return CGAffineTransformIdentity; CGRect x = box_of(PAGE(p), b); int a = ((CGPDFPageGetRotationAngle(p) + turn) % 360 + 360) % 360; BOOL side = a == 90 || a == 270; CGFloat w = side ? x.size.height : x.size.width, h = side ? x.size.width : x.size.height; if (w <= 0 || h <= 0) return CGAffineTransformIdentity;
    CGFloat sx = r.size.width / w, sy = r.size.height / h; if (keep) sx = sy = MIN(sx, sy); sx = MIN(1, sx); sy = MIN(1, sy);   /* (it makes a page smaller, never larger) */
    CGAffineTransform t = CGAffineTransformMakeTranslation(-CGRectGetMidX(x), -CGRectGetMidY(x)); t = CGAffineTransformConcat(t, CGAffineTransformMakeRotation(-a * M_PI / 180)); t = CGAffineTransformConcat(t, CGAffineTransformMakeScale(sx, sy)); return CGAffineTransformConcat(t, CGAffineTransformMakeTranslation(CGRectGetMidX(r), CGRectGetMidY(r)));
}
void CGContextDrawPDFPage(CGContextRef c, CGPDFPageRef p) { if (c && p) draw_page(PAGE(p)->doc, PAGE(p), c); }

@interface NSPDFImageRep : NSImageRep { NSData *_data; ScionPDF *_doc; NSInteger _page; } @end
@implementation NSPDFImageRep
+ (instancetype)imageRepWithData:(NSData *)d { return [[[self alloc] initWithData:d] autorelease]; }
- (instancetype)initWithData:(NSData *)d {
    if (!(self = [super init])) return nil; @autoreleasepool { _doc = [document(d) retain]; } if (!_doc) { [self release]; return nil; }
    _data = [d copy]; [self setCurrentPage:0]; return self;
}
- (void)dealloc { [_data release]; [_doc release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { NSPDFImageRep *r = [[[self class] allocWithZone:z] init]; r->_data = [_data retain]; r->_doc = [_doc retain]; r->_page = _page; r.size = self.size; return r; }
- (NSData *)PDFRepresentation { return _data; }
- (NSInteger)pageCount { return (NSInteger)_doc->pages.count; }
- (NSInteger)currentPage { return _page; }
- (NSRect)bounds { return page_box(_doc->pages[(NSUInteger)_page], _doc, YES); }
- (void)setCurrentPage:(NSInteger)n { if (n < 0 || n >= self.pageCount) return; _page = n; self.size = self.bounds.size; self.pixelsWide = lround(self.size.width); self.pixelsHigh = lround(self.size.height); }
- (BOOL)draw { CGContextRef c = mw_cg(); if (!c) return NO; NSRect b = self.bounds; CGContextSaveGState(c); CGContextClipToRect(c, CGRectMake(0, 0, b.size.width, b.size.height)); CGContextTranslateCTM(c, -b.origin.x, -b.origin.y); draw_page(_doc, _doc->pages[(NSUInteger)_page], c); CGContextRestoreGState(c); return YES; }
@end
