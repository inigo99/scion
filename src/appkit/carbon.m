/* carbon.m — what long-lived editors still take from Carbon's C side: characters' properties and text converters (Unicode Utilities,
 * Text Encoding Converter), regions (HIShape) and the pasteboard by items (Pasteboard Manager). Apple events are in events.m. */
#import "internal.h"
#import <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
typedef unsigned long ItemCount, ByteCount; typedef uint32_t TextEncoding;
extern CFStringRef CFStringCreateWithCharacters(CFAllocatorRef, const UniChar *, CFIndex); extern CFStringRef CFStringConvertEncodingToIANACharSetName(uint32_t); extern uint32_t CFStringConvertIANACharSetNameToEncoding(CFStringRef);
extern CFIndex CFStringGetBytes(CFStringRef, CFRange, uint32_t, UInt8, Boolean, UInt8 *, CFIndex, CFIndex *); extern Boolean CFStringIsEncodingAvailable(uint32_t);
extern CFComparisonResult CFStringCompare(CFStringRef, CFStringRef, unsigned long);

/* ---------------- characters: ICU knows them, loaded the first time one is asked for ---------------- */
static void *icu(const char *f) { static void *lib; if (!lib) lib = dlopen("/usr/lib/libicucore.A.dylib", RTLD_LAZY); return lib ? dlsym(lib, f) : NULL; }
int UCGetCharProperty(const UniChar *p, unsigned long n, int what, uint32_t *v) {
    if (!p || !n || !v) return -50;
    int32_t c = p[0]; if (n > 1 && (c & 0xFC00) == 0xD800 && (p[1] & 0xFC00) == 0xDC00) c = 0x10000 + ((c & 0x3FF) << 10) + (p[1] & 0x3FF);
    /* ICU's order of the general categories and of the directions, in this interface's numbers */
    static const uint8_t cat[] = {0, 14, 15, 16, 17, 18, 5, 7, 6, 8, 9, 10, 11, 12, 13, 1, 2, 4, 3, 21, 22, 23, 20, 26, 28, 29, 30, 31, 24, 25};
    static const uint8_t bidi[] = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 12, 14, 16, 17, 18, 19, 22, 20, 21, 23};
    static int8_t (*type)(int32_t); static uint8_t (*cls)(int32_t); static int (*dir)(int32_t); static int32_t (*digit)(int32_t);
    if (!digit) { type = icu("u_charType"); cls = icu("u_getCombiningClass"); dir = icu("u_charDirection"); digit = icu("u_charDigitValue"); if (!digit) return -50; }
    int k;
    switch (what) {
    case 1: k = type(c); *v = k >= 0 && k < (int)sizeof cat ? cat[k] : 0; return 0;
    case 2: *v = cls(c); return 0;
    case 3: k = dir(c); *v = k >= 0 && k < (int)sizeof bidi ? bidi[k] : 0; return 0;
    case 4: k = digit(c); if (k < 0) return -25340; *v = (uint32_t)k; return 0;
    }
    return -50;
}
/* collation: a collator is its options */
static int ucompare(uint32_t o, const UniChar *a, unsigned long na, const UniChar *b, unsigned long nb, Boolean *same, int32_t *order) {
    CFStringRef x = CFStringCreateWithCharacters(NULL, a, (CFIndex)na), y = CFStringCreateWithCharacters(NULL, b, (CFIndex)nb);
    unsigned long f = 16 | 32 | (o & 8 ? 1 : 0) | (o & 16 ? 128 : 0) | (o & 4 ? 256 : 0) | (o & 1 << 17 ? 64 : 0);   /* CFStringCompareFlags: nonliteral, localized; case, diacritics, width; numbers */
    CFComparisonResult r = CFStringCompare(x, y, f); CFRelease(x); CFRelease(y);
    if (same) *same = r == 0; if (order) *order = (int32_t)r;
    return 0;
}
int UCCreateCollator(void *l, void *variant, uint32_t o, void **c) { uint32_t *m = malloc(4); *m = o; *c = m; return 0; }
int UCDisposeCollator(void **c) { free(*c); *c = NULL; return 0; }
int UCCompareText(void *c, const UniChar *a, unsigned long na, const UniChar *b, unsigned long nb, Boolean *same, int32_t *order) { return c ? ucompare(*(uint32_t *)c, a, na, b, nb, same, order) : -50; }
int UCCompareTextDefault(uint32_t o, const UniChar *a, unsigned long na, const UniChar *b, unsigned long nb, Boolean *same, int32_t *order) { return ucompare(o, a, na, b, nb, same, order); }
int UCConvertCFAbsoluteTimeToLongDateTime(double t, int64_t *o) { *o = (int64_t)(t + 3061152000.0) + (int64_t)[[NSTimeZone localTimeZone] secondsFromGMT]; return 0; }   /* from 1904, in local time */

/* ---------------- encodings: a TextEncoding is a CFStringEncoding (base, variant << 16, format << 26) ---------------- */
TextEncoding CreateTextEncoding(uint32_t base, uint32_t variant, uint32_t format) { return (base & 0xFFFF) | (variant & 0x3FF) << 16 | (format & 15) << 26; }
uint32_t GetTextEncodingBase(TextEncoding e) { return e & 0xFFFF; } uint32_t GetTextEncodingVariant(TextEncoding e) { return e >> 16 & 0x3FF; } uint32_t GetTextEncodingFormat(TextEncoding e) { return e >> 26 & 15; }
int TECCopyTextEncodingInternetNameAndMIB(TextEncoding e, uint32_t usage, CFStringRef *name, int32_t *mib) {
    CFStringRef n = CFStringConvertEncodingToIANACharSetName(e); if (!n) return -8738;
    if (name) *name = (CFStringRef)[[(NSString *)n uppercaseString] copy];
    if (mib) *mib = 0;   /* kTEC_MIBEnumDontCare */
    return 0;
}
int TECGetTextEncodingFromInternetNameOrMIB(TextEncoding *e, uint32_t usage, CFStringRef name, int32_t mib) { *e = name ? CFStringConvertIANACharSetNameToEncoding(name) : 0xFFFFFFFFu; return *e == 0xFFFFFFFFu ? -8738 : 0; }

struct TEC { TextEncoding from, to; BOOL loose; };
enum { kUnsupported = -8738, kMalformed = -8739, kPartial = -8753, kUnmappable = -8754, kFallback = -8783, kFull = -8785 };
/* as much of `in` as is whole and fits in `out` */
static int convert(const struct TEC *c, const uint8_t *in, ByteCount n, ByteCount *used, uint8_t *out, ByteCount max, ByteCount *made) {
    *used = *made = 0; if (!n) return 0;
    CFStringRef s = NULL; CFIndex k = (CFIndex)n; int status = 0;
    for (; k > 0 && k > (CFIndex)n - 4 && !s; k--) s = CFStringCreateWithBytes(NULL, in, k, c->from, false);   /* the last character may be cut */
    if (s) { k++; if (k < (CFIndex)n) { int b = in[k], whole = b >= 0xF0 ? 4 : b >= 0xE0 ? 3 : b >= 0xC2 ? 2 : 1; status = (c->from == kCFStringEncodingUTF8 && (b > 0xF4 || whole <= (int)((CFIndex)n - k))) ? kMalformed : kPartial; } }
    else {   /* wrong somewhere: up to there. ponytail: halves, so a stateful encoding may stop a little early */
        CFIndex lo = 0, hi = (CFIndex)n; while (hi - lo > 1) { CFIndex m = (lo + hi) / 2; CFStringRef t = NULL; for (CFIndex j = m; j > lo && j > m - 4 && !t; j--) { t = CFStringCreateWithBytes(NULL, in, j, c->from, false); if (t) m = j; } if (t) { lo = m; CFRelease(t); } else hi = m; }
        status = kMalformed; if (!lo || !(s = CFStringCreateWithBytes(NULL, in, k = lo, c->from, false))) return status;
    }
    CFIndex len = CFStringGetLength(s), did, got = 0;
    did = CFStringGetBytes(s, CFRangeMake(0, len), c->to, 0, false, out, (CFIndex)max, &got);
    if (did < len) {   /* no room, or a character that the other encoding lacks */
        CFIndex need = 0; NSRange r = [(NSString *)s rangeOfComposedCharacterSequenceAtIndex:(NSUInteger)did];
        if (!CFStringGetBytes(s, CFRangeMake((CFIndex)r.location, (CFIndex)r.length), c->to, 0, false, NULL, 0, &need)) {
            if (c->loose) { did = CFStringGetBytes(s, CFRangeMake(0, len), c->to, '?', false, out, (CFIndex)max, &got); status = did < len ? kFull : kFallback; } else status = kUnmappable;
        } else status = kFull;
        if (did < len) { CFIndex b = 0; CFStringGetBytes(s, CFRangeMake(0, did), c->from, 0, false, NULL, 0, &b); k = b; }
    }
    *used = (ByteCount)k; *made = (ByteCount)got; CFRelease(s); return status;
}
int TECCreateConverter(struct TEC **c, TextEncoding from, TextEncoding to) {
    if (!CFStringIsEncodingAvailable(from) || !CFStringIsEncodingAvailable(to)) { *c = NULL; return -8749; }   /* kTECNoConversionPathErr */
    *c = calloc(1, sizeof **c); (*c)->from = from; (*c)->to = to; return 0;
}
int TECDisposeConverter(struct TEC *c) { free(c); return 0; } int TECClearConverterContextInfo(struct TEC *c) { return 0; } int TECSetBasicOptions(struct TEC *c, uint32_t f) { c->loose = YES; return 0; }
int TECConvertText(struct TEC *c, const void *in, ByteCount n, ByteCount *used, void *out, ByteCount max, ByteCount *made) { ByteCount u, m; int r = convert(c, in, n, &u, out, max, &m); if (used) *used = u; if (made) *made = m; return r; }
int TECFlushText(struct TEC *c, void *out, ByteCount max, ByteCount *made) { if (made) *made = 0; return 0; }   /* nothing is kept between calls */
typedef struct { TextEncoding unicode, other; int32_t version; } UnicodeMapping;
static int make_info(TextEncoding from, TextEncoding to, struct TEC **i) { int r = TECCreateConverter(i, from, to); return r ? kUnsupported : 0; }
int CreateTextToUnicodeInfo(const UnicodeMapping *m, struct TEC **i) { return make_info(m->other, kCFStringEncodingUTF16, i); } int CreateUnicodeToTextInfo(const UnicodeMapping *m, struct TEC **i) { return make_info(kCFStringEncodingUTF16, m->other, i); }
int CreateTextToUnicodeInfoByEncoding(TextEncoding e, struct TEC **i) { return make_info(e, kCFStringEncodingUTF16, i); } int CreateUnicodeToTextInfoByEncoding(TextEncoding e, struct TEC **i) { return make_info(kCFStringEncodingUTF16, e, i); }
int DisposeTextToUnicodeInfo(struct TEC **i) { free(*i); *i = NULL; return 0; } int DisposeUnicodeToTextInfo(struct TEC **i) { free(*i); *i = NULL; return 0; }
static int run(struct TEC *c, ByteCount n, const void *in, BOOL loose, ItemCount *offsets, ByteCount max, ByteCount *used, ByteCount *made, void *out) {
    ByteCount u, m; c->loose = loose; int r = convert(c, in, n, &u, out, max, &m); if (used) *used = u; if (made) *made = m; if (offsets) *offsets = 0; return r;   /* ponytail: offsets are not followed */
}
int ConvertFromTextToUnicode(struct TEC *c, ByteCount n, const void *in, uint32_t f, ItemCount on, const ByteCount *o, ItemCount *oo, ByteCount *ov, ByteCount max, ByteCount *used, ByteCount *made, UniChar *out) { return run(c, n, in, NO, oo, max, used, made, out); }
int ConvertFromUnicodeToText(struct TEC *c, ByteCount n, const UniChar *in, uint32_t f, ItemCount on, const ByteCount *o, ItemCount *oo, ByteCount *ov, ByteCount max, ByteCount *used, ByteCount *made, void *out) { return run(c, n, in, (f & 0x10) != 0, oo, max, used, made, out); }   /* kUnicodeLooseMappingsMask */

/* ---------------- HIShape: a region, as rectangles that do not overlap, from top to bottom and left to right ---------------- */
@interface ScionShape : NSObject { @public CGRect *_r; size_t _n; } @end
@implementation ScionShape - (void)dealloc { free(_r); [super dealloc]; } @end
#define SH(s) ((ScionShape *)(s))
static ScionShape *shape(const CGRect *r) { ScionShape *s = [[ScionShape alloc] init]; if (r && r->size.width > 0 && r->size.height > 0) { s->_r = malloc(sizeof *r); *s->_r = *r; s->_n = 1; } return s; }
static int by_value(const void *a, const void *b) { CGFloat x = *(const CGFloat *)a, y = *(const CGFloat *)b; return (x > y) - (x < y); }
static size_t edges(CGFloat *v, size_t n) { qsort(v, n, sizeof *v, by_value); size_t k = 0; for (size_t i = 0; i < n; i++) if (!k || v[i] != v[k - 1]) v[k++] = v[i]; return k; }
static BOOL covers(const ScionShape *s, CGFloat x, CGFloat y) { for (size_t i = 0; i < s->_n; i++) { const CGRect *r = &s->_r[i]; if (x >= r->origin.x && x < r->origin.x + r->size.width && y >= r->origin.y && y < r->origin.y + r->size.height) return YES; } return NO; }
enum { OR, AND, SUB, XOR };
/* dst = a op b, over the grid that all the edges make. ponytail: cubic in the rectangles; bands kept sorted when a region has hundreds */
static void combine(const ScionShape *a, const ScionShape *b, int op, ScionShape *dst) {
    size_t n = a->_n + b->_n, k = 0, room = 0, last = 0; CGRect *out = NULL;
    CGFloat *xs = malloc((2 * n + 1) * sizeof *xs), *ys = malloc((2 * n + 1) * sizeof *ys);
    for (size_t i = 0; i < n; i++) { const CGRect *r = i < a->_n ? &a->_r[i] : &b->_r[i - a->_n]; xs[2 * i] = r->origin.x; xs[2 * i + 1] = r->origin.x + r->size.width; ys[2 * i] = r->origin.y; ys[2 * i + 1] = r->origin.y + r->size.height; }
    size_t nx = edges(xs, 2 * n), ny = edges(ys, 2 * n);
    for (size_t j = 0; j + 1 < ny; j++) {
        size_t start = k; BOOL open = NO;
        for (size_t i = 0; i + 1 < nx; i++) {
            BOOL p = covers(a, xs[i], ys[j]), q = covers(b, xs[i], ys[j]), in = op == OR ? p || q : op == AND ? p && q : op == SUB ? p && !q : p != q;
            if (in && open) out[k - 1].size.width = xs[i + 1] - out[k - 1].origin.x;
            else if (in) { if (k == room) out = realloc(out, (room = room ? 2 * room : 8) * sizeof *out); out[k++] = CGRectMake(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]); }
            open = in;
        }
        BOOL same = k - start == start - last && k > start;   /* the same as the band above it, and touching: one taller band */
        for (size_t i = 0; same && i < k - start; i++) same = out[last + i].origin.x == out[start + i].origin.x && out[last + i].size.width == out[start + i].size.width && out[last + i].origin.y + out[last + i].size.height == ys[j];
        if (same) { for (size_t i = last; i < start; i++) out[i].size.height += ys[j + 1] - ys[j]; k = start; } else last = start;
    }
    free(xs); free(ys); free(dst->_r); dst->_r = out; dst->_n = k;
}
static ScionShape *combined(id a, id b, int op) { ScionShape *s = shape(NULL); combine(a, b, op, s); return s; }
CFTypeID HIShapeGetTypeID(void) { return (CFTypeID)[ScionShape class]; }
CFTypeRef HIShapeCreateEmpty(void) { return shape(NULL); } CFTypeRef HIShapeCreateMutable(void) { return shape(NULL); } CFTypeRef HIShapeCreateWithRect(const CGRect *r) { return shape(r); } CFTypeRef HIShapeCreateMutableWithRect(const CGRect *r) { return shape(r); }
CFTypeRef HIShapeCreateCopy(id s) { ScionShape *c = shape(NULL); if ((c->_n = SH(s)->_n)) c->_r = memcpy(malloc(c->_n * sizeof(CGRect)), SH(s)->_r, c->_n * sizeof(CGRect)); return c; } CFTypeRef HIShapeCreateMutableCopy(id s) { return HIShapeCreateCopy(s); }
CFTypeRef HIShapeCreateIntersection(id a, id b) { return combined(a, b, AND); } CFTypeRef HIShapeCreateDifference(id a, id b) { return combined(a, b, SUB); } CFTypeRef HIShapeCreateUnion(id a, id b) { return combined(a, b, OR); } CFTypeRef HIShapeCreateXor(id a, id b) { return combined(a, b, XOR); }
int HIShapeIntersect(id a, id b, id d) { combine(a, b, AND, d); return 0; } int HIShapeDifference(id a, id b, id d) { combine(a, b, SUB, d); return 0; } int HIShapeUnion(id a, id b, id d) { combine(a, b, OR, d); return 0; } int HIShapeXor(id a, id b, id d) { combine(a, b, XOR, d); return 0; }
int HIShapeUnionWithRect(id s, const CGRect *r) { ScionShape *o = shape(r); combine(s, o, OR, s); [o release]; return 0; }
int HIShapeSetEmpty(id s) { SH(s)->_n = 0; return 0; } int HIShapeSetWithShape(id d, id s) { ScionShape *c = (ScionShape *)HIShapeCreateCopy(s); free(SH(d)->_r); SH(d)->_r = c->_r; SH(d)->_n = c->_n; c->_r = NULL; [c release]; return 0; }
Boolean HIShapeIsEmpty(id s) { return !SH(s)->_n; } Boolean HIShapeIsRectangular(id s) { return SH(s)->_n == 1; } Boolean HIShapeContainsPoint(id s, const CGPoint *p) { return covers(s, p->x, p->y); }
Boolean HIShapeIntersectsRect(id s, const CGRect *r) { for (size_t i = 0; i < SH(s)->_n; i++) if (CGRectIntersectsRect(SH(s)->_r[i], *r)) return true; return false; }
CGRect *HIShapeGetBounds(id s, CGRect *o) { *o = CGRectZero; for (size_t i = 0; i < SH(s)->_n; i++) *o = i ? CGRectUnion(*o, SH(s)->_r[i]) : SH(s)->_r[i]; return o; }
int HIShapeOffset(id s, CGFloat x, CGFloat y) { for (size_t i = 0; i < SH(s)->_n; i++) { SH(s)->_r[i].origin.x += x; SH(s)->_r[i].origin.y += y; } return 0; }
int HIShapeInset(id s, CGFloat x, CGFloat y) {   /* what every shifted copy shares (growing: what any of them covers) */
    ScionShape *sum = (ScionShape *)HIShapeCreateCopy(s);
    for (int i = 0; i < 4; i++) { ScionShape *c = (ScionShape *)HIShapeCreateCopy(s); HIShapeOffset(c, i & 1 ? x : -x, i & 2 ? y : -y); combine(sum, c, x < 0 || y < 0 ? OR : AND, sum); [c release]; }
    HIShapeSetWithShape(s, sum); [sum release]; return 0;
}
int HIShapeReplacePathInCGContext(id s, CGContextRef c) { CGContextBeginPath(c); CGContextAddRects(c, SH(s)->_r, SH(s)->_n); return 0; }
int HIShapeEnumerate(id s, uint32_t o, int (*f)(int, id, const CGRect *, void *), void *ref) {
    size_t n = SH(s)->_n; int e = f(1, s, NULL, ref); if (e) return e;
    for (size_t i = 0; i < n; i++) if ((e = f(2, s, &SH(s)->_r[o & 1 ? n - 1 - i : i], ref))) return e;   /* ponytail: from the bottom is also from the right */
    return f(3, s, NULL, ref);
}

/* ---------------- Pasteboard Manager over NSPasteboard: items with their flavors. A promise is kept at once ---------------- */
typedef int (*Keeper)(id, void *, CFStringRef, void *);
@interface ScionPasteboard : NSObject { @public NSPasteboard *_p; NSString *_name; NSInteger _seen; NSMutableArray *_ids, *_items; Keeper _keep; void *_ref; BOOL _mine; } @end
@implementation ScionPasteboard - (void)dealloc { [_p release]; [_name release]; [_ids release]; [_items release]; [super dealloc]; } @end
#define PB(p) ((ScionPasteboard *)(p))
CFTypeID PasteboardGetTypeID(void) { return (CFTypeID)[ScionPasteboard class]; }
uint32_t PasteboardSynchronize(id p) {   /* 1: changed since it was last seen; 2: this program's own */
    ScionPasteboard *b = p; NSInteger now = [b->_p changeCount]; BOOL changed = now != b->_seen;
    if (changed) { b->_seen = now; b->_mine = NO; [b->_items setArray:[b->_p pasteboardItems] ?: @[]]; [b->_ids removeAllObjects]; for (NSUInteger i = 1; i <= [b->_items count]; i++) [b->_ids addObject:[NSValue valueWithPointer:(void *)i]]; }
    return (changed ? 1u : 0) | (b->_mine ? 2u : 0);
}
int PasteboardCreate(CFStringRef name, CFTypeRef *out) {
    ScionPasteboard *b = [[ScionPasteboard alloc] init]; NSString *n = (NSString *)name ?: [[NSUUID UUID] UUIDString];
    NSString *known = [n isEqualToString:@"com.apple.pasteboard.clipboard"] ? NSPasteboardNameGeneral : [n isEqualToString:@"com.apple.pasteboard.find"] ? NSPasteboardNameFind : [n isEqualToString:@"com.apple.pasteboard.drag"] ? NSPasteboardNameDrag : n;
    b->_p = [[NSPasteboard pasteboardWithName:known] retain]; b->_name = [n copy]; b->_seen = -1; b->_ids = [[NSMutableArray alloc] init]; b->_items = [[NSMutableArray alloc] init]; *out = b; PasteboardSynchronize(b); return 0;
}
int PasteboardCopyName(id p, CFStringRef *o) { *o = (CFStringRef)[PB(p)->_name copy]; return 0; }
int PasteboardClear(id p) { ScionPasteboard *b = p; b->_seen = [b->_p clearContents]; b->_mine = YES; [b->_ids removeAllObjects]; [b->_items removeAllObjects]; return 0; }
int PasteboardGetItemCount(id p, ItemCount *n) { *n = [PB(p)->_items count]; return 0; }
int PasteboardGetItemIdentifier(id p, CFIndex i, void **o) { if (i < 1 || i > (CFIndex)[PB(p)->_ids count]) return -25132; *o = [PB(p)->_ids[(NSUInteger)i - 1] pointerValue]; return 0; }   /* badPasteboardIndexErr */
static NSPasteboardItem *item_of(ScionPasteboard *b, void *i) { NSUInteger k = [b->_ids indexOfObject:[NSValue valueWithPointer:i]]; return k == NSNotFound ? nil : b->_items[k]; }
int PasteboardCopyItemFlavors(id p, void *i, CFArrayRef *o) { NSPasteboardItem *x = item_of(p, i); *o = NULL; if (!x) return -25131; *o = (CFArrayRef)[[x types] copy]; return 0; }
int PasteboardGetItemFlavorFlags(id p, void *i, CFStringRef t, uint32_t *f) { NSPasteboardItem *x = item_of(p, i); *f = 0; return !x ? -25131 : [[x types] containsObject:(NSString *)t] ? 0 : -25133; }
int PasteboardCopyItemFlavorData(id p, void *i, CFStringRef t, CFDataRef *o) { NSPasteboardItem *x = item_of(p, i); *o = NULL; if (!x) return -25131; NSData *d = [x dataForType:(NSString *)t]; if (!d) return -25133; *o = (CFDataRef)[d copy]; return 0; }
int PasteboardPutItemFlavor(id p, void *i, CFStringRef t, CFDataRef d, uint32_t f) {
    ScionPasteboard *b = p; if (!b->_mine) return -25130;   /* notPasteboardOwnerErr */
    if (!d) return b->_keep ? b->_keep(b, i, t, b->_ref) : 0;
    NSPasteboardItem *x = item_of(b, i); if (!x) { x = [[[NSPasteboardItem alloc] init] autorelease]; [b->_ids addObject:[NSValue valueWithPointer:i]]; [b->_items addObject:x]; }
    [x setData:(NSData *)d forType:(NSString *)t];
    if ([b->_items count] == 1) [b->_p setData:(NSData *)d forType:(NSString *)t]; else [b->_p writeObjects:b->_items];
    b->_seen = [b->_p changeCount]; return 0;
}
int PasteboardSetPromiseKeeper(id p, Keeper k, void *ref) { PB(p)->_keep = k; PB(p)->_ref = ref; return 0; } int PasteboardResolvePromises(id p) { return 0; }
