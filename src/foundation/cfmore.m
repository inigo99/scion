/* cfmore.m — the rest of CoreFoundation that editors and terminals (BBEdit, iTerm2, TextMate) call as C functions, on the same
 * toll-free bridged objects as cf.m: strings, URLs, bundles, dates, locales, streams, property lists, sets and bags. */
#include "internal.h"
#undef CFSTR
#define CFSTR(s) ((CFStringRef)@s)
#define S(x) ((NSString *)(x))
#define MS(x) ((NSMutableString *)(x))
#define NR(r) NSMakeRange((NSUInteger)(r).location, (NSUInteger)(r).length)
#define CR(r) ((CFRange){(r).location == NSNotFound ? -1 : (CFIndex)(r).location, (CFIndex)(r).length})
NSStringEncoding ns_encoding(CFStringEncoding e); /* swift.m */
CFStringEncoding CFStringConvertNSStringEncodingToEncoding(NSStringEncoding e); /* cf.m */ CFStringRef CFStringConvertEncodingToIANACharSetName(CFStringEncoding e);
typedef int32_t SInt32; typedef uint32_t UInt32;
extern const CFAllocatorRef kCFAllocatorNull;
void *dlopen(const char *, int); void *dlsym(void *, const char *); int printf(const char *, ...); int access(const char *, int);

/* ---------------- ICU, loaded the first time that a string needs it ---------------- */
static void *icu(const char *f) { static void *h; if (!h) h = dlopen("/usr/lib/libicucore.A.dylib", 1); return h ? dlsym(h, f) : NULL; }
NSString *mw_normalize(NSString *s, const char *form) {
    NSUInteger n; unichar *u = mw_chars(s, &n), any = 0; for (NSUInteger i = 0; i < n; i++) any |= u[i];
    const void *(*inst)(int *) = any < 128 ? NULL : icu(form); int err = 0;   /* (ASCII is already in every form) */
    if (!inst) return mw_str_take(u, n);
    int (*norm)(const void *, const unichar *, int, unichar *, int, int *) = icu("unorm2_normalize"); int cap = (int)n * 18 + 1; unichar *o = malloc((size_t)cap * 2);   /* (the most one unit becomes) */
    int m = norm(inst(&err), u, (int)n, o, cap, &err); free(u);
    if (err > 0) { free(o); return [[s copy] autorelease]; }
    return mw_str_take(o, (NSUInteger)m);
}
NSString *mw_transform(NSString *s, NSString *id_, BOOL reverse) {
    void *(*open_)(const unichar *, int, int, const unichar *, int, void *, int *) = icu("utrans_openU"); void (*close_)(void *) = icu("utrans_close");
    void (*trans)(void *, unichar *, int *, int, int, int *, int *) = icu("utrans_transUChars"); if (!open_) return nil;
    NSUInteger n, k; unichar *name = mw_chars(id_, &k), *u; int err = 0; void *t = open_(name, (int)k, reverse, NULL, 0, NULL, &err); free(name); if (err > 0) return nil;
    u = mw_chars(s, &n); int len = (int)n, cap = len * 4 + 64, lim;
    for (;;) {   /* in place, again with more room when it says so (15: buffer overflow) */
        unichar *o = malloc((size_t)cap * 2); memcpy(o, u, n * 2); err = 0; len = lim = (int)n; trans(t, o, &len, cap, 0, &lim, &err);
        if (err == 15) { free(o); cap = MAX(len + 1, cap * 2); continue; }
        free(u); close_(t); if (err > 0) { free(o); return nil; }
        return mw_str_take(o, (NSUInteger)len);
    }
}
/* text of the encodings that NSString does not do by itself */
static void *converter(NSStringEncoding e, BOOL lossy, int *err) {
    static const struct { uint32_t e; const char *n; } more[] = {{6, "x-mac-greek"}, {7, "x-mac-cyrillic"}, {29, "x-mac-centraleurroman"}, {35, "x-mac-turkish"}, {0x0210, "iso-8859-16"}, {0x020A, "iso-8859-10"}, {0x020B, "iso-8859-11"}, {0x020E, "iso-8859-14"},
        {0x0400, "ibm437"}, {0x0410, "ibm850"}, {0x0411, "ibm852"}, {0x0415, "ibm860"}, {0x0419, "ibm866"}, {0x041D, "windows-874"}, {0x0508, "windows-1258"}, {0x0420, "windows-31j"}, {0x0421, "windows-936"}, {0x0422, "windows-949"}, {0x0423, "windows-950"}, {0x0628, "shift_jis"}, {0x0A06, "big5-hkscs"}};
    void *(*open_)(const char *, int *) = icu("ucnv_open"); if (!open_) return NULL;
    CFStringEncoding c = CFStringConvertNSStringEncodingToEncoding(e); NSString *n = (NSString *)CFStringConvertEncodingToIANACharSetName(c); const char *name = [n UTF8String];
    for (size_t i = 0; !name && i < sizeof more / sizeof *more; i++) if (more[i].e == c) name = more[i].n;
    if (!name) return NULL;
    void *v = open_(name, err); if (*err > 0 || !v) return NULL;
    void (*from)(void *, void *, const void *, void *, void *, int *) = icu("ucnv_setFromUCallBack"), (*to)(void *, void *, const void *, void *, void *, int *) = icu("ucnv_setToUCallBack"), (*sub)(void *, const char *, signed char, int *) = icu("ucnv_setSubstChars");
    to(v, icu("UCNV_TO_U_CALLBACK_STOP"), NULL, NULL, NULL, err); if (!lossy) from(v, icu("UCNV_FROM_U_CALLBACK_STOP"), NULL, NULL, NULL, err); else { int no = 0; sub(v, "?", 1, &no); }
    return v;
}
unichar *mw_icu_decode(NSStringEncoding e, const void *b, NSUInteger n, NSUInteger *outn) {
    int err = 0; void *v = converter(e, NO, &err); if (!v) return NULL; void (*shut)(void *) = icu("ucnv_close"); int (*conv)(void *, unichar *, int, const void *, int, int *) = icu("ucnv_toUChars");
    int cap = (int)n * 2 + 8; unichar *u = malloc((size_t)cap * 2); int k = conv(v, u, cap, b, (int)n, &err); shut(v);
    if (err > 0) { free(u); return NULL; } *outn = (NSUInteger)k; return u;
}
NSData *mw_icu_encode(NSStringEncoding e, NSString *s, BOOL lossy) {
    int err = 0; void *v = converter(e, lossy, &err); if (!v) return nil; void (*shut)(void *) = icu("ucnv_close"); int (*conv)(void *, void *, int, const unichar *, int, int *) = icu("ucnv_fromUChars");
    NSUInteger n; unichar *u = mw_chars(s, &n); int cap = (int)n * 8 + 16; char *b = malloc((size_t)cap); int k = conv(v, b, cap, u, (int)n, &err); shut(v); free(u);
    if (err > 0) { free(b); return nil; } return [NSData dataWithBytesNoCopy:b length:(NSUInteger)k freeWhenDone:YES];
}
BOOL mw_is_utf8(const unsigned char *p, size_t n) {
    for (size_t i = 0; i < n;) {
        unsigned c = p[i]; if (c < 0x80) { i++; continue; }
        size_t k = c >= 0xC2 && c < 0xE0 ? 2 : (c & 0xF0) == 0xE0 ? 3 : c >= 0xF0 && c < 0xF5 ? 4 : 0; if (!k || i + k > n) return NO;
        for (size_t j = 1; j < k; j++) if ((p[i + j] & 0xC0) != 0x80) return NO;
        if ((c == 0xE0 && p[i + 1] < 0xA0) || (c == 0xED && p[i + 1] > 0x9F) || (c == 0xF0 && p[i + 1] < 0x90) || (c == 0xF4 && p[i + 1] > 0x8F)) return NO;
        i += k;
    }
    return YES;
}

/* ---------------- memory ---------------- */
void *CFAllocatorAllocate(CFAllocatorRef a, CFIndex n, CFOptionFlags h) { return n > 0 ? malloc((size_t)n) : NULL; }
void *CFAllocatorReallocate(CFAllocatorRef a, void *p, CFIndex n, CFOptionFlags h) { if (n > 0) return realloc(p, (size_t)n); free(p); return NULL; }
void CFAllocatorDeallocate(CFAllocatorRef a, void *p) { if (a != kCFAllocatorNull) free(p); }

/* ---------------- strings ---------------- */
/* a string over the caller's own UTF-16 buffer, which the caller goes on writing to (CFStringSetExternalCharactersNoCopy) */
@interface ScionExternalString : NSMutableString { @public unichar *_p; NSUInteger _len, _room; CFAllocatorRef _freer; } @end
@implementation ScionExternalString
- (void)dealloc { if (_p) CFAllocatorDeallocate(_freer, _p); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (unichar)characterAtIndex:(NSUInteger)i { if (i >= _len) mw_raise("NSRangeException", "characterAtIndex: index out of bounds"); return _p[i]; }
- (void)getCharacters:(unichar *)b range:(NSRange)r { memcpy(b, _p + r.location, r.length * 2); }
- (const char *)UTF8String { return [[NSString stringWithCharacters:_p length:_len] UTF8String]; }
- (id)copyWithZone:(NSZone *)z { return [[NSString alloc] initWithCharacters:_p length:_len]; }
- (void)replaceCharactersInRange:(NSRange)r withString:(NSString *)s {
    if (NSMaxRange(r) > _len) mw_raise("NSRangeException", "replaceCharactersInRange: range out of bounds");
    NSUInteger m = [s length], n = _len - r.length + m; unichar *t = malloc((m + 1) * 2); [s getCharacters:t range:NSMakeRange(0, m)];
    if (n > _room) {   /* it no longer fits: the string gets a buffer of its own, and the old one goes back to its allocator */
        unichar *q = malloc((n * 2 + 16) * 2); memcpy(q, _p, _len * 2); CFAllocatorDeallocate(_freer, _p); _p = q; _room = n * 2 + 16; _freer = NULL;
    }
    memmove(_p + r.location + m, _p + NSMaxRange(r), (_len - NSMaxRange(r)) * 2); memcpy(_p + r.location, t, m * 2); free(t); _len = n;
}
@end
CFMutableStringRef CFStringCreateMutableWithExternalCharactersNoCopy(CFAllocatorRef a, UniChar *p, CFIndex n, CFIndex room, CFAllocatorRef freer) {
    ScionExternalString *s = class_createInstance([ScionExternalString class], 0);
    s->_p = p; s->_len = (NSUInteger)n; s->_room = (NSUInteger)room; s->_freer = freer;
    return (CFMutableStringRef)(id)s;
}
void CFStringSetExternalCharactersNoCopy(CFMutableStringRef str, UniChar *p, CFIndex n, CFIndex room) {
    ScionExternalString *s = (ScionExternalString *)(id)str; s->_p = p; s->_len = (NSUInteger)n; s->_room = (NSUInteger)room;
}
const UniChar *CFStringGetCharactersPtr(CFStringRef s) { return [S(s) isKindOfClass:[ScionExternalString class]] ? ((ScionExternalString *)(id)s)->_p : NULL; }   /* (NULL is allowed: callers copy) */
CFMutableStringRef CFStringCreateMutable(CFAllocatorRef a, CFIndex max) { return (CFMutableStringRef)[[NSMutableString alloc] initWithCapacity:16]; }
CFMutableStringRef CFStringCreateMutableCopy(CFAllocatorRef a, CFIndex max, CFStringRef s) { return (CFMutableStringRef)[S(s) mutableCopy]; }
CFStringRef CFStringCreateCopy(CFAllocatorRef a, CFStringRef s) { return (CFStringRef)[S(s) copy]; }
CFStringRef CFStringCreateWithCharacters(CFAllocatorRef a, const UniChar *p, CFIndex n) { return (CFStringRef)[[NSString alloc] initWithCharacters:p length:(NSUInteger)n]; }
CFStringRef CFStringCreateWithCharactersNoCopy(CFAllocatorRef a, const UniChar *p, CFIndex n, CFAllocatorRef freer) {   /* (copied, so the buffer goes back at once) */
    CFStringRef s = CFStringCreateWithCharacters(a, p, n); CFAllocatorDeallocate(freer, (void *)p); return s;
}
CFStringRef CFStringCreateWithSubstring(CFAllocatorRef a, CFStringRef s, CFRange r) { return (CFStringRef)[[S(s) substringWithRange:NR(r)] copy]; }
CFStringRef CFStringCreateWithFormatAndArguments(CFAllocatorRef a, CFDictionaryRef o, CFStringRef f, va_list ap) { return (CFStringRef)[[NSString alloc] initWithFormat:S(f) arguments:ap]; }
CFStringRef CFStringCreateWithFormat(CFAllocatorRef a, CFDictionaryRef o, CFStringRef f, ...) {
    va_list ap; va_start(ap, f); CFStringRef s = CFStringCreateWithFormatAndArguments(a, o, f, ap); va_end(ap); return s;
}
CFStringRef CFStringCreateFromExternalRepresentation(CFAllocatorRef a, CFDataRef d, CFStringEncoding e) { return (CFStringRef)[[NSString alloc] initWithData:(NSData *)d encoding:ns_encoding(e)]; }
CFStringRef CFStringCreateWithPascalStringNoCopy(CFAllocatorRef a, const unsigned char *p, CFStringEncoding e, CFAllocatorRef freer) {
    CFStringRef s = p ? (CFStringRef)[[NSString alloc] initWithBytes:p + 1 length:*p encoding:ns_encoding(e)] : NULL; CFAllocatorDeallocate(freer, (void *)p); return s;
}
Boolean CFStringGetPascalString(CFStringRef s, unsigned char *b, CFIndex n, CFStringEncoding e) {
    NSData *d = [S(s) dataUsingEncoding:ns_encoding(e)]; if (!d || [d length] > 255 || (CFIndex)[d length] >= n) return false;
    b[0] = (unsigned char)[d length]; memcpy(b + 1, [d bytes], [d length]); return true;
}
CFArrayRef CFStringCreateArrayBySeparatingStrings(CFAllocatorRef a, CFStringRef s, CFStringRef sep) { return (CFArrayRef)[[S(s) componentsSeparatedByString:S(sep)] retain]; }
CFStringRef CFStringCreateByCombiningStrings(CFAllocatorRef a, CFArrayRef v, CFStringRef sep) { return (CFStringRef)[[(NSArray *)v componentsJoinedByString:S(sep)] copy]; }
UniChar CFStringGetCharacterAtIndex(CFStringRef s, CFIndex i) { return [S(s) characterAtIndex:(NSUInteger)i]; }
void CFStringGetCharacters(CFStringRef s, CFRange r, UniChar *b) { [S(s) getCharacters:b range:NR(r)]; }
void CFStringAppend(CFMutableStringRef s, CFStringRef t) { [MS(s) appendString:S(t)]; }
void CFStringAppendCharacters(CFMutableStringRef s, const UniChar *p, CFIndex n) { NSString *t = [[NSString alloc] initWithCharacters:p length:(NSUInteger)n]; [MS(s) appendString:t]; [t release]; }
void CFStringAppendCString(CFMutableStringRef s, const char *p, CFStringEncoding e) { NSString *t = [[NSString alloc] initWithCString:p encoding:ns_encoding(e)]; if (t) [MS(s) appendString:t]; [t release]; }
void CFStringAppendFormatAndArguments(CFMutableStringRef s, CFDictionaryRef o, CFStringRef f, va_list ap) { NSString *t = [[NSString alloc] initWithFormat:S(f) arguments:ap]; [MS(s) appendString:t]; [t release]; }
void CFStringAppendFormat(CFMutableStringRef s, CFDictionaryRef o, CFStringRef f, ...) { va_list ap; va_start(ap, f); CFStringAppendFormatAndArguments(s, o, f, ap); va_end(ap); }
void CFStringInsert(CFMutableStringRef s, CFIndex i, CFStringRef t) { [MS(s) insertString:S(t) atIndex:(NSUInteger)i]; }
void CFStringDelete(CFMutableStringRef s, CFRange r) { [MS(s) deleteCharactersInRange:NR(r)]; }
void CFStringReplace(CFMutableStringRef s, CFRange r, CFStringRef t) { [MS(s) replaceCharactersInRange:NR(r) withString:S(t)]; }
void CFStringReplaceAll(CFMutableStringRef s, CFStringRef t) { [MS(s) setString:S(t)]; }
CFIndex CFStringFindAndReplace(CFMutableStringRef s, CFStringRef f, CFStringRef t, CFRange r, CFOptionFlags o) { return (CFIndex)[MS(s) replaceOccurrencesOfString:S(f) withString:S(t) options:(NSStringCompareOptions)o range:NR(r)]; }
/* pad with p from its character `at` on, or cut, to n characters */
void CFStringPad(CFMutableStringRef s, CFStringRef p, CFIndex n, CFIndex at) {
    CFIndex l = (CFIndex)[S(s) length], pl = (CFIndex)[S(p) length];
    if (n <= l) { [MS(s) deleteCharactersInRange:NSMakeRange((NSUInteger)n, (NSUInteger)(l - n))]; return; }
    if (!pl) return;
    for (CFIndex i = l; i < n; i++) { unichar c = [S(p) characterAtIndex:(NSUInteger)((at + i - l) % pl)]; CFStringAppendCharacters(s, &c, 1); }
}
void CFStringTrimWhitespace(CFMutableStringRef s) { [MS(s) setString:[S(s) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]]; }
void CFStringTrim(CFMutableStringRef s, CFStringRef t) {   /* every whole t off both ends */
    if (![S(t) length]) return;
    while ([S(s) hasPrefix:S(t)]) [MS(s) deleteCharactersInRange:NSMakeRange(0, [S(t) length])];
    while ([S(s) hasSuffix:S(t)]) [MS(s) deleteCharactersInRange:NSMakeRange([S(s) length] - [S(t) length], [S(t) length])];
}
void CFStringLowercase(CFMutableStringRef s, CFLocaleRef l) { [MS(s) setString:[S(s) lowercaseString]]; }
void CFStringUppercase(CFMutableStringRef s, CFLocaleRef l) { [MS(s) setString:[S(s) uppercaseString]]; }
void CFStringNormalize(CFMutableStringRef s, CFIndex form) {   /* D, KD, C, KC */
    [MS(s) setString:form == 0 ? [S(s) decomposedStringWithCanonicalMapping] : form == 1 ? [S(s) decomposedStringWithCompatibilityMapping]
        : form == 2 ? [S(s) precomposedStringWithCanonicalMapping] : [S(s) precomposedStringWithCompatibilityMapping]];
}
Boolean CFStringTransform(CFMutableStringRef s, CFRange *r, CFStringRef t, Boolean rev) {
    NSRange w = r ? NR(*r) : NSMakeRange(0, [S(s) length]); NSString *o = [[S(s) substringWithRange:w] stringByApplyingTransform:S(t) reverse:rev];
    if (!o) return false;
    [MS(s) replaceCharactersInRange:w withString:o]; if (r) r->length = (CFIndex)[o length];
    return true;
}
Boolean CFStringHasPrefix(CFStringRef s, CFStringRef p) { return ![S(p) length] || [S(s) hasPrefix:S(p)]; }
Boolean CFStringHasSuffix(CFStringRef s, CFStringRef p) { return ![S(p) length] || [S(s) hasSuffix:S(p)]; }
CFComparisonResult CFStringCompareWithOptionsAndLocale(CFStringRef a, CFStringRef b, CFRange r, CFOptionFlags o, CFLocaleRef l) {
    return (CFComparisonResult)[S(a) compare:S(b) options:(NSStringCompareOptions)o range:NR(r)];
}
CFComparisonResult CFStringCompare(CFStringRef a, CFStringRef b, CFOptionFlags o) { return CFStringCompareWithOptionsAndLocale(a, b, CFRangeMake(0, (CFIndex)[S(a) length]), o, NULL); }
CFComparisonResult CFStringCompareWithOptions(CFStringRef a, CFStringRef b, CFRange r, CFOptionFlags o) { return CFStringCompareWithOptionsAndLocale(a, b, r, o, NULL); }
Boolean CFStringFindWithOptions(CFStringRef s, CFStringRef f, CFRange r, CFOptionFlags o, CFRange *out) {
    NSRange x = [S(s) rangeOfString:S(f) options:(NSStringCompareOptions)o range:NR(r)]; if (x.location == NSNotFound) return false;
    if (out) *out = CR(x);
    return true;
}
CFRange CFStringFind(CFStringRef s, CFStringRef f, CFOptionFlags o) { return CR([S(s) rangeOfString:S(f) options:(NSStringCompareOptions)o]); }
/* its elements are not objects but CFRange * into the array itself */
@interface ScionRangeArray : NSArray { @public CFRange *_r; NSUInteger _k; } @end
@implementation ScionRangeArray
- (void)dealloc { free(_r); [super dealloc]; }
- (NSUInteger)count { return _k; }
- (id)objectAtIndex:(NSUInteger)i { return (id)&_r[i]; }
@end
CFArrayRef CFStringCreateArrayWithFindResults(CFAllocatorRef a, CFStringRef s, CFStringRef f, CFRange r, CFOptionFlags o) {
    ScionRangeArray *v = class_createInstance([ScionRangeArray class], 0); CFIndex at = r.location, end = at + r.length; CFRange x;
    while (at < end && CFStringFindWithOptions(s, f, CFRangeMake(at, end - at), o & ~4ul, &x) && x.length) {
        v->_r = realloc(v->_r, (v->_k + 1) * sizeof x); v->_r[v->_k++] = x; at = x.location + x.length;
    }
    if (!v->_k) { [v release]; return NULL; }
    return (CFArrayRef)(id)v;
}
Boolean CFStringFindCharacterFromSet(CFStringRef s, CFCharacterSetRef c, CFRange r, CFOptionFlags o, CFRange *out) {
    NSRange x = [S(s) rangeOfCharacterFromSet:(NSCharacterSet *)c options:(NSStringCompareOptions)o range:NR(r)]; if (x.location == NSNotFound) return false;
    if (out) *out = CR(x);
    return true;
}
double CFStringGetDoubleValue(CFStringRef s) { return [S(s) doubleValue]; }
SInt32 CFStringGetIntValue(CFStringRef s) { return [S(s) intValue]; }
void CFStringGetLineBounds(CFStringRef s, CFRange r, CFIndex *b, CFIndex *e, CFIndex *c) { [S(s) getLineStart:(NSUInteger *)b end:(NSUInteger *)e contentsEnd:(NSUInteger *)c forRange:NR(r)]; }
CFRange CFStringGetRangeOfComposedCharactersAtIndex(CFStringRef s, CFIndex i) { return CR([S(s) rangeOfComposedCharacterSequenceAtIndex:(NSUInteger)i]); }
CFIndex CFStringGetMaximumSizeForEncoding(CFIndex n, CFStringEncoding e) {
    switch (e) { case kCFStringEncodingUTF8: return n * 3; case kCFStringEncodingUTF32: case kCFStringEncodingUTF32BE: case kCFStringEncodingUTF32LE: return n * 4;
        case kCFStringEncodingASCII: case kCFStringEncodingISOLatin1: case kCFStringEncodingMacRoman: case kCFStringEncodingWindowsLatin1: return n; }
    return n * 2 + 2;
}
CFIndex CFStringGetMaximumSizeOfFileSystemRepresentation(CFStringRef s) { return (CFIndex)[S(s) length] * 9 + 1; }
CFStringEncoding CFStringGetSystemEncoding(void) { return kCFStringEncodingMacRoman; }
const CFStringEncoding *CFStringGetListOfAvailableEncodings(void) {
    static CFStringEncoding v[64]; if (v[0] || v[1]) return v;
    int k = 0; for (const NSStringEncoding *e = [NSString availableStringEncodings]; *e && k < 63; e++) v[k++] = CFStringConvertNSStringEncodingToEncoding(*e);
    v[k] = 0xffffffffu; return v;
}
static const struct { CFStringEncoding e; const char *n; } IANA[] = {{kCFStringEncodingUTF8, "utf-8"}, {kCFStringEncodingASCII, "us-ascii"}, {kCFStringEncodingISOLatin1, "iso-8859-1"},
    {kCFStringEncodingMacRoman, "macintosh"}, {kCFStringEncodingWindowsLatin1, "windows-1252"}, {kCFStringEncodingUTF16, "utf-16"}, {kCFStringEncodingUTF16BE, "utf-16be"}, {kCFStringEncodingUTF16LE, "utf-16le"},
    {kCFStringEncodingUTF32, "utf-32"}, {kCFStringEncodingUTF32BE, "utf-32be"}, {kCFStringEncodingUTF32LE, "utf-32le"}, {0x0202, "iso-8859-2"}, {0x0203, "iso-8859-3"}, {0x0204, "iso-8859-4"}, {0x0205, "iso-8859-5"},
    {0x0206, "iso-8859-6"}, {0x0207, "iso-8859-7"}, {0x0208, "iso-8859-8"}, {0x0209, "iso-8859-9"}, {0x020D, "iso-8859-13"}, {0x020F, "iso-8859-15"}, {0x0501, "windows-1250"}, {0x0502, "windows-1251"},
    {0x0503, "windows-1253"}, {0x0504, "windows-1254"}, {0x0505, "windows-1255"}, {0x0506, "windows-1256"}, {0x0507, "windows-1257"}, {0x0A01, "shift_jis"}, {0x0920, "euc-jp"}, {0x0820, "iso-2022-jp"},
    {0x0A02, "koi8-r"}, {0x0A08, "koi8-u"}, {0x0A03, "big5"}, {0x0930, "gb2312"}, {0x0631, "gbk"}, {0x0632, "gb18030"}, {0x0940, "euc-kr"}, {0x0931, "euc-tw"}};
CFStringRef CFStringConvertEncodingToIANACharSetName(CFStringEncoding e) {
    static NSMutableDictionary *names; if (!names) names = [[NSMutableDictionary alloc] init];   /* (a Get function: the name stays) */
    for (size_t i = 0; i < sizeof IANA / sizeof *IANA; i++) if (IANA[i].e == e) {
        NSNumber *k = [NSNumber numberWithUnsignedInt:e]; if (!names[k]) names[k] = [NSString stringWithUTF8String:IANA[i].n];
        return (CFStringRef)names[k];
    }
    return NULL;
}
CFIndex CFStringGetBytes(CFStringRef, CFRange, CFStringEncoding, UInt8, Boolean, UInt8 *, CFIndex, CFIndex *);
Boolean CFStringIsEncodingAvailable(CFStringEncoding e) { CFIndex n = 0; return CFStringGetBytes(CFSTR("a"), CFRangeMake(0, 1), e, 0, false, NULL, 0, &n) == 1 && n > 0; }
CFStringRef CFXMLCreateStringByUnescapingEntities(CFAllocatorRef a, CFStringRef s, CFDictionaryRef ents) {
    NSMutableString *o = [[NSMutableString alloc] init]; NSUInteger n = [S(s) length], i = 0;
    while (i < n) {
        NSRange amp = [S(s) rangeOfString:@"&" options:0 range:NSMakeRange(i, n - i)], semi = {NSNotFound, 0};
        if (amp.location != NSNotFound) semi = [S(s) rangeOfString:@";" options:0 range:NSMakeRange(amp.location, n - amp.location)];
        if (semi.location == NSNotFound) { [o appendString:[S(s) substringFromIndex:i]]; break; }
        [o appendString:[S(s) substringWithRange:NSMakeRange(i, amp.location - i)]];
        NSString *e = [S(s) substringWithRange:NSMakeRange(amp.location + 1, semi.location - amp.location - 1)], *r = [@{@"amp": @"&", @"lt": @"<", @"gt": @">", @"quot": @"\"", @"apos": @"'"} objectForKey:e];
        if (!r) r = [(NSDictionary *)ents objectForKey:e];
        if (!r && [e hasPrefix:@"#"]) {
            uint32_t c = (uint32_t)([e hasPrefix:@"#x"] ? strtol([[e substringFromIndex:2] UTF8String], 0, 16) : strtol([[e substringFromIndex:1] UTF8String], 0, 10));
            unichar u[2] = {(unichar)c, 0}; if (c >= 0x10000) { u[0] = (unichar)(0xD7C0 + (c >> 10)); u[1] = (unichar)(0xDC00 + (c & 0x3ff)); }
            if (c && c < 0x110000) r = [NSString stringWithCharacters:u length:c >= 0x10000 ? 2 : 1];
        }
        [o appendString:r ?: [S(s) substringWithRange:NSMakeRange(amp.location, semi.location - amp.location + 1)]]; i = semi.location + 1;
    }
    return (CFStringRef)o;
}
#define K(n, s) const CFStringRef n = CFSTR(s)
K(kCFStringTransformStripCombiningMarks, "NFD; [:Nonspacing Mark:] Remove; NFC"); K(kCFStringTransformStripDiacritics, "NFD; [:Nonspacing Mark:] Remove; NFC"); K(kCFStringTransformToUnicodeName, "Any-Name");
void CFShow(CFTypeRef o) { NSString *d = [[(id)o description] stringByAppendingString:@"\n"]; const char *p = o ? [d UTF8String] : "(null)\n"; write(2, p, strlen(p)); }

/* ---------------- character sets, data, numbers ---------------- */
Boolean CFCharacterSetIsCharacterMember(CFCharacterSetRef s, UniChar c) { return [(NSCharacterSet *)s characterIsMember:c]; }
CFCharacterSetRef CFCharacterSetCreateCopy(CFAllocatorRef a, CFCharacterSetRef s) { return (CFCharacterSetRef)[(NSCharacterSet *)s copy]; }
CFMutableDataRef CFDataCreateMutable(CFAllocatorRef a, CFIndex max) { return (CFMutableDataRef)[[NSMutableData alloc] init]; }
CFDataRef CFDataCreateCopy(CFAllocatorRef a, CFDataRef d) { return (CFDataRef)[(NSData *)d copy]; }
void CFDataAppendBytes(CFMutableDataRef d, const UInt8 *p, CFIndex n) { [(NSMutableData *)d appendBytes:p length:(NSUInteger)n]; }
UInt8 *CFDataGetMutableBytePtr(CFMutableDataRef d) { return [(NSMutableData *)d mutableBytes]; }
void CFDataSetLength(CFMutableDataRef d, CFIndex n) { [(NSMutableData *)d setLength:(NSUInteger)n]; }
Boolean CFNumberIsFloatType(CFNumberRef n) { return mw_number_is_real((NSNumber *)n); }
CFIndex CFNumberGetType(CFNumberRef n) {   /* kCFNumberSInt8Type 1 … kCFNumberFloat64Type 6, kCFNumberCharType 7 */
    switch (*[(NSNumber *)n objCType]) { case 'c': case 'B': return 7; case 's': case 'C': return 2; case 'i': case 'S': return 3; case 'f': return 5; case 'd': return 6; }
    return 4;
}

/* ---------------- collections ---------------- */
void CFArrayApplyFunction(CFArrayRef a, CFRange r, void (*f)(const void *, void *), void *c) { for (CFIndex i = r.location; i < r.location + r.length; i++) f([(NSArray *)a objectAtIndex:(NSUInteger)i], c); }
CFMutableSetRef CFSetCreateMutableCopy(CFAllocatorRef a, CFIndex n, CFSetRef s) { return (CFMutableSetRef)[(NSSet *)s mutableCopy]; }
void CFSetAddValue(CFMutableSetRef s, const void *v) { if (![(NSMutableSet *)s containsObject:(id)v]) [(NSMutableSet *)s addObject:(id)v]; }
void CFSetRemoveValue(CFMutableSetRef s, const void *v) { [(NSMutableSet *)s removeObject:(id)v]; }
Boolean CFSetContainsValue(CFSetRef s, const void *v) { return [(NSSet *)s containsObject:(id)v]; }
const struct { CFIndex v; const void *f[5]; } kCFTypeBagCallBacks = {0, {(void *)1, (void *)1, (void *)1, (void *)1, (void *)1}};
/* bits: one byte each */
void *CFBitVectorCreateMutable(CFAllocatorRef a, CFIndex n) { return [[NSMutableData alloc] init]; }
const void *CFBitVectorCreateCopy(CFAllocatorRef a, const void *b) { return [(NSData *)b copy]; }
CFIndex CFBitVectorGetCount(const void *b) { return (CFIndex)[(NSData *)b length]; }
void CFBitVectorSetCount(void *b, CFIndex n) { [(NSMutableData *)b setLength:(NSUInteger)n]; }
uint32_t CFBitVectorGetBitAtIndex(const void *b, CFIndex i) { return ((const UInt8 *)[(NSData *)b bytes])[i]; }
void CFBitVectorSetBitAtIndex(void *b, CFIndex i, uint32_t v) { ((UInt8 *)[(NSMutableData *)b mutableBytes])[i] = v != 0; }
CFIndex CFBitVectorGetFirstIndexOfBit(const void *b, CFRange r, uint32_t v) { for (CFIndex i = r.location; i < r.location + r.length; i++) if (CFBitVectorGetBitAtIndex(b, i) == (v != 0)) return i; return -1; }

/* ---------------- dates, locales, formatters ---------------- */
CFAbsoluteTime CFDateGetAbsoluteTime(CFDateRef d) { return [(NSDate *)d timeIntervalSinceReferenceDate]; }
CFComparisonResult CFDateCompare(CFDateRef a, CFDateRef b, void *c) { return (CFComparisonResult)[(NSDate *)a compare:(NSDate *)b]; }
typedef struct { SInt32 year; int8_t month, day, hour, minute; double second; } CFGregorianDate;
static long days_from_civil(long y, long m, long d) { y -= m <= 2; long era = (y >= 0 ? y : y - 399) / 400, yoe = y - era * 400, doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1; return era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468; }
#define DAYS_2001 11323   /* 1 January 2001, in days since 1970 */
CFAbsoluteTime CFGregorianDateGetAbsoluteTime(CFGregorianDate g, CFTimeZoneRef z) {
    double t = (days_from_civil(g.year, g.month, g.day) - DAYS_2001) * 86400.0 + g.hour * 3600 + g.minute * 60 + g.second;
    return z ? t - [(NSTimeZone *)z secondsFromGMTForDate:[NSDate dateWithTimeIntervalSinceReferenceDate:t - [(NSTimeZone *)z secondsFromGMT]]] : t;
}
CFGregorianDate CFAbsoluteTimeGetGregorianDate(CFAbsoluteTime t, CFTimeZoneRef tz) {
    if (tz) t += [(NSTimeZone *)tz secondsFromGMTForDate:[NSDate dateWithTimeIntervalSinceReferenceDate:t]];
    long day = (long)__builtin_floor(t / 86400); double s = t - day * 86400.0; long z = day + DAYS_2001 + 719468, era = (z >= 0 ? z : z - 146096) / 146097, doe = z - era * 146097;
    long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365, doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153, m = mp < 10 ? mp + 3 : mp - 9; int secs = (int)s;
    return (CFGregorianDate){(SInt32)(yoe + era * 400 + (m <= 2)), (int8_t)m, (int8_t)(doy - (153 * mp + 2) / 5 + 1), (int8_t)(secs / 3600), (int8_t)(secs / 60 % 60), s - secs / 60 * 60};
}
Boolean CFGregorianDateIsValid(CFGregorianDate g, CFOptionFlags f) {   /* f: which fields to check */
    static const char days[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}; int leap = (g.year % 4 == 0 && g.year % 100) || g.year % 400 == 0;
    if ((f & 1) && g.year <= 0) return false;
    if ((f & 2) && (g.month < 1 || g.month > 12)) return false;
    if ((f & 4) && (g.day < 1 || g.day > ((f & 2) ? days[g.month - 1] + (g.month == 2 && ((f & 1) ? leap : 1)) : 31))) return false;
    return !((f & 8) && (g.hour < 0 || g.hour > 23)) && !((f & 16) && (g.minute < 0 || g.minute > 59)) && !((f & 32) && !(g.second >= 0 && g.second < 60));
}
CFTimeZoneRef CFTimeZoneCreateWithTimeIntervalFromGMT(CFAllocatorRef a, CFTimeInterval t) { return (CFTimeZoneRef)[[NSTimeZone timeZoneForSecondsFromGMT:(NSInteger)t] retain]; }
CFLocaleRef CFLocaleCreate(CFAllocatorRef a, CFStringRef i) { return (CFLocaleRef)[[NSLocale alloc] initWithLocaleIdentifier:S(i)]; }
CFLocaleRef CFLocaleCopyCurrent(void) { return (CFLocaleRef)[[NSLocale currentLocale] retain]; }
CFLocaleRef CFLocaleGetSystem(void) { static NSLocale *l; if (!l) l = [[NSLocale alloc] initWithLocaleIdentifier:@""]; return (CFLocaleRef)l; }
K(kCFDateFormatterTimeZone, "kCFDateFormatterTimeZone");
void *CFDateFormatterCreate(CFAllocatorRef a, CFLocaleRef l, CFIndex ds, CFIndex ts) {
    NSDateFormatter *f = [[NSDateFormatter alloc] init]; if (l) [f setLocale:(NSLocale *)l];
    [f setDateStyle:(NSDateFormatterStyle)ds]; [f setTimeStyle:(NSDateFormatterStyle)ts]; return f;
}
void CFDateFormatterSetFormat(void *f, CFStringRef s) { [(NSDateFormatter *)f setDateFormat:S(s)]; }
void CFDateFormatterSetProperty(void *f, CFStringRef k, CFTypeRef v) { if ([S(k) isEqualToString:S(kCFDateFormatterTimeZone)]) [(NSDateFormatter *)f setTimeZone:(NSTimeZone *)v]; }
CFStringRef CFDateFormatterCreateStringWithAbsoluteTime(CFAllocatorRef a, void *f, CFAbsoluteTime t) { return (CFStringRef)[[(NSDateFormatter *)f stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:t]] copy]; }
void *CFNumberFormatterCreate(CFAllocatorRef a, CFLocaleRef l, CFIndex style) { NSNumberFormatter *f = [[NSNumberFormatter alloc] init]; [f setNumberStyle:(NSNumberFormatterStyle)style]; return f; }
CFStringRef CFNumberFormatterCreateStringWithNumber(CFAllocatorRef a, void *f, CFNumberRef n) { return (CFStringRef)[[(NSNumberFormatter *)f stringFromNumber:(NSNumber *)n] copy]; }

/* ---------------- URLs ---------------- */
#define U(x) ((NSURL *)(x))
#define COPY(...) ({ id _v = (__VA_ARGS__); (void *)[_v copy]; })
CFURLRef CFURLCreateWithString(CFAllocatorRef a, CFStringRef s, CFURLRef base) { return (CFURLRef)[[NSURL alloc] initWithString:S(s) relativeToURL:U(base)]; }
CFURLRef CFURLCreateWithBytes(CFAllocatorRef a, const UInt8 *p, CFIndex n, CFStringEncoding e, CFURLRef base) {
    NSString *s = [[NSString alloc] initWithBytes:p length:(NSUInteger)n encoding:ns_encoding(e)]; if (!s) return NULL;
    CFURLRef u = CFURLCreateWithString(a, (CFStringRef)s, base); [s release]; return u;
}
CFURLRef CFURLCreateWithFileSystemPathRelativeToBase(CFAllocatorRef a, CFStringRef p, CFIndex style, Boolean dir, CFURLRef base) {   /* style 0: POSIX, 1: HFS (Disk:Folder:File) */
    NSString *s = S(p);
    if (style == 1) { NSArray *c = [s componentsSeparatedByString:@":"]; s = [@"/" stringByAppendingString:[[c subarrayWithRange:NSMakeRange(1, [c count] - 1)] componentsJoinedByString:@"/"]]; }
    if (base && ![s hasPrefix:@"/"]) s = [[U(base) path] stringByAppendingPathComponent:s];
    return (CFURLRef)[[NSURL alloc] initFileURLWithPath:s isDirectory:dir];
}
CFURLRef CFURLCreateWithFileSystemPath(CFAllocatorRef a, CFStringRef p, CFIndex style, Boolean dir) { return CFURLCreateWithFileSystemPathRelativeToBase(a, p, style, dir, NULL); }
CFStringRef CFURLGetString(CFURLRef u) { return (CFStringRef)[U(u) relativeString]; }
CFStringRef CFURLCopyScheme(CFURLRef u) { return COPY([U(u) scheme]); }
CFStringRef CFURLCopyPassword(CFURLRef u) { return COPY([U(u) password]); }
CFStringRef CFURLCopyPath(CFURLRef u) { NSString *p = [[U(u) path] stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]]; return COPY([U(u) hasDirectoryPath] && ![p hasSuffix:@"/"] ? [p stringByAppendingString:@"/"] : p); }
CFStringRef CFURLCopyStrictPath(CFURLRef u, Boolean *abs) { NSString *p = [(NSString *)CFURLCopyPath(u) autorelease]; Boolean root = [p hasPrefix:@"/"]; if (abs) *abs = root; return COPY(root ? [p substringFromIndex:1] : p); }
CFStringRef CFURLCopyQueryString(CFURLRef u, CFStringRef leave) { NSString *q = [U(u) query]; return COPY(leave ? [q stringByRemovingPercentEncoding] : q); }
CFStringRef CFURLCopyNetLocation(CFURLRef u) {
    NSString *h = [U(u) host], *r = h; if (!h) return NULL;
    if ([U(u) user]) r = [NSString stringWithFormat:@"%@%@%@@%@", [U(u) user], [U(u) password] ? @":" : @"", [U(u) password] ?: @"", h];
    return COPY([U(u) port] ? [NSString stringWithFormat:@"%@:%@", r, [U(u) port]] : r);
}
CFURLRef CFURLCopyAbsoluteURL(CFURLRef u) { return COPY([U(u) absoluteURL]); }
CFStringRef CFURLCopyFileSystemPath(CFURLRef u, CFIndex style) { NSString *p = [U(u) path]; return COPY(style == 2 ? [p stringByReplacingOccurrencesOfString:@"/" withString:@"\\"] : style == 1 ? [@"Macintosh HD" stringByAppendingString:[p stringByReplacingOccurrencesOfString:@"/" withString:@":"]] : p); }   /* POSIX, HFS, Windows */
CFStringRef CFURLCopyLastPathComponent(CFURLRef u) { return COPY([U(u) lastPathComponent]); }
CFURLRef CFURLCreateCopyAppendingPathComponent(CFAllocatorRef a, CFURLRef u, CFStringRef c, Boolean dir) { return COPY([U(u) URLByAppendingPathComponent:S(c) isDirectory:dir]); }
CFURLRef CFURLCreateCopyDeletingLastPathComponent(CFAllocatorRef a, CFURLRef u) { return COPY([U(u) URLByDeletingLastPathComponent]); }
CFURLRef CFURLCreateFilePathURL(CFAllocatorRef a, CFURLRef u, CFErrorRef *e) { return COPY([U(u) isFileURL] ? U(u) : nil); } CFURLRef CFURLCreateFileReferenceURL(CFAllocatorRef a, CFURLRef u, CFErrorRef *e) { return CFURLCreateFilePathURL(a, u, e); }
Boolean CFURLResourceIsReachable(CFURLRef u, CFErrorRef *e) { NSString *p = [U(u) path]; if (p && !access([p fileSystemRepresentation], 0)) return true; if (e) *e = (CFErrorRef)[[NSError alloc] initWithDomain:NSCocoaErrorDomain code:260 userInfo:nil]; return false; }
Boolean CFURLHasDirectoryPath(CFURLRef u) { return [U(u) hasDirectoryPath]; }
CFDataRef CFURLCreateData(CFAllocatorRef a, CFURLRef u, CFStringEncoding e, Boolean esc) { return (CFDataRef)[[[U(u) absoluteString] dataUsingEncoding:ns_encoding(e)] retain]; }
CFStringRef CFURLCreateStringByReplacingPercentEscapes(CFAllocatorRef a, CFStringRef s, CFStringRef leave) { return COPY([S(s) stringByRemovingPercentEncoding]); }   /* ponytail: `leave` is always "" in practice */
CFStringRef CFURLCreateStringByAddingPercentEscapes(CFAllocatorRef a, CFStringRef s, CFStringRef leave, CFStringRef also, CFStringEncoding e) {
    NSData *d = [S(s) dataUsingEncoding:ns_encoding(e)]; const UInt8 *p = [d bytes]; if (!d) return NULL;
    NSMutableString *o = [[NSMutableString alloc] init];
    for (NSUInteger i = 0; i < [d length]; i++) {
        unichar c = p[i]; NSString *one = [NSString stringWithCharacters:&c length:1]; BOOL ok = c < 128 && (isalnum(c) || strchr("-_.~!*'();:@&=+$,/?", c));
        if (leave && [S(leave) rangeOfString:one].location != NSNotFound) ok = YES;
        if (also && [S(also) rangeOfString:one].location != NSNotFound) ok = NO;
        if (ok) [o appendString:one]; else [o appendFormat:@"%%%02X", c];
    }
    return (CFStringRef)o;
}
Boolean CFURLCopyResourcePropertyForKey(CFURLRef u, CFStringRef k, void *v, CFErrorRef *e) { id r = nil; BOOL ok = [U(u) getResourceValue:&r forKey:(NSURLResourceKey)k error:(NSError **)e]; if (v) *(id *)v = [r retain]; return ok; }
K(kCFURLIsAliasFileKey, "NSURLIsAliasFileKey"); K(kCFURLLocalizedNameKey, "NSURLLocalizedNameKey"); K(kCFURLVolumeIsLocalKey, "NSURLVolumeIsLocalKey");
CFURLRef CFURLCreateByResolvingBookmarkData(CFAllocatorRef a, CFDataRef d, CFOptionFlags o, CFURLRef rel, CFArrayRef k, Boolean *stale, CFErrorRef *e) {
    BOOL s = NO; id u = [[NSURL alloc] initByResolvingBookmarkData:(NSData *)d options:o relativeToURL:U(rel) bookmarkDataIsStale:&s error:(NSError **)e]; if (stale) *stale = s; return (CFURLRef)u;
}
/* a Finder alias file (there are none here): not a bookmark */
CFDataRef CFURLCreateBookmarkDataFromFile(CFAllocatorRef a, CFURLRef u, CFErrorRef *e) { if (e) *e = (CFErrorRef)[[NSError alloc] initWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:nil]; return NULL; }
CFDataRef CFURLCreateBookmarkDataFromAliasRecord(CFAllocatorRef a, CFDataRef d) { return NULL; }
void *CFURLEnumeratorCreateForDirectoryURL(CFAllocatorRef a, CFURLRef u, CFOptionFlags o, CFArrayRef keys) {   /* o: 1 deep, 4 skip hidden files, 16 skip packages */
    NSDirectoryEnumerationOptions n = ((o & 1) ? 0 : NSDirectoryEnumerationSkipsSubdirectoryDescendants) | ((o & 4) ? NSDirectoryEnumerationSkipsHiddenFiles : 0) | ((o & 16) ? NSDirectoryEnumerationSkipsPackageDescendants : 0);
    return [[[NSFileManager defaultManager] enumeratorAtURL:U(u) includingPropertiesForKeys:(NSArray *)keys options:n errorHandler:nil] retain];
}
CFIndex CFURLEnumeratorGetNextURL(void *en, CFURLRef *u, CFErrorRef *e) { NSURL *n = [(NSDirectoryEnumerator *)en nextObject]; if (u) *u = (CFURLRef)n; return n ? 1 : 2; }   /* success, end */
CFIndex CFURLEnumeratorGetDescendentLevel(void *en) { return (CFIndex)[(NSDirectoryEnumerator *)en level]; }
void CFURLEnumeratorSkipDescendents(void *en) { [(NSDirectoryEnumerator *)en skipDescendants]; }

/* ---------------- bundles, plug-ins, UUIDs ---------------- */
#define B(x) ((NSBundle *)(x))
void *CFBundleGetMainBundle(void) { return [NSBundle mainBundle]; }
void *CFBundleCreate(CFAllocatorRef a, CFURLRef u) { return [[NSBundle alloc] initWithPath:[U(u) path]]; }
CFURLRef CFBundleCopyBundleURL(void *b) { return COPY([B(b) bundleURL]); }
CFURLRef CFBundleCopyResourcesDirectoryURL(void *b) { return COPY([B(b) resourceURL]); }
CFURLRef CFBundleCopySupportFilesDirectoryURL(void *b) { return COPY([[B(b) bundleURL] URLByAppendingPathComponent:@"Contents" isDirectory:YES]); }
CFURLRef CFBundleCopySharedSupportURL(void *b) { return COPY([[B(b) bundleURL] URLByAppendingPathComponent:@"Contents/SharedSupport" isDirectory:YES]); }
CFURLRef CFBundleCopyAuxiliaryExecutableURL(void *b, CFStringRef n) { NSString *p = [B(b) pathForAuxiliaryExecutable:S(n)]; return p ? COPY([NSURL fileURLWithPath:p]) : NULL; }
CFURLRef CFBundleCopyResourceURL(void *b, CFStringRef n, CFStringRef t, CFStringRef dir) { NSString *p = [B(b) pathForResource:S(n) ofType:S(t) inDirectory:S(dir)]; return p ? COPY([NSURL fileURLWithPath:p]) : NULL; }
CFStringRef CFBundleCopyLocalizedString(void *b, CFStringRef k, CFStringRef v, CFStringRef t) { return COPY([B(b) localizedStringForKey:S(k) value:S(v) table:S(t)]); }
CFStringRef CFBundleGetIdentifier(void *b) { return (CFStringRef)[B(b) bundleIdentifier]; }
CFDictionaryRef CFBundleGetInfoDictionary(void *b) { return (CFDictionaryRef)[B(b) infoDictionary]; }
CFTypeRef CFBundleGetValueForInfoDictionaryKey(void *b, CFStringRef k) { return (CFTypeRef)[B(b) objectForInfoDictionaryKey:S(k)]; }
/* "1.2.3b4" as the classic 'vers' number: 0x01 23 60 04 (major in BCD, minor and fix, stage 0x20 d, 0x40 a, 0x60 b, 0x80 final, build) */
UInt32 CFBundleGetVersionNumber(void *b) {
    const char *p = [[B(b) objectForInfoDictionaryKey:@"CFBundleVersion"] UTF8String]; if (!p) return 0;
    char *e; long v = strtol(p, &e, 10), m = 0, f = 0, n = 0; UInt32 stage = 0x80;
    if (*e == '.') { m = strtol(e + 1, &e, 10); if (*e == '.') f = strtol(e + 1, &e, 10); }
    if (*e == 'd' || *e == 'a' || *e == 'b' || *e == 'f') { stage = *e == 'd' ? 0x20 : *e == 'a' ? 0x40 : *e == 'b' ? 0x60 : 0x80; n = strtol(e + 1, 0, 10); }
    return (UInt32)((v / 10 % 10) << 28 | (v % 10) << 24 | MIN(m, 9) << 20 | MIN(f, 9) << 16) | stage << 8 | (UInt32)(n & 0xff);
}
Boolean CFBundleLoadExecutable(void *b) { return [B(b) load]; }
Boolean CFBundlePreflightExecutable(void *b, CFErrorRef *e) { return [B(b) executablePath] && !access([[B(b) executablePath] fileSystemRepresentation], 4); }
void CFPlugInAddInstanceForFactory(const void *f) { }
void CFPlugInRemoveInstanceForFactory(const void *f) { }
const void *CFUUIDGetConstantUUIDWithBytes(CFAllocatorRef a, UInt8 b0, UInt8 b1, UInt8 b2, UInt8 b3, UInt8 b4, UInt8 b5, UInt8 b6, UInt8 b7, UInt8 b8, UInt8 b9, UInt8 b10, UInt8 b11, UInt8 b12, UInt8 b13, UInt8 b14, UInt8 b15) {
    UInt8 b[16] = {b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15}; static NSMutableDictionary *all; NSUUID *u = [[NSUUID alloc] initWithUUIDBytes:b], *o;
    @synchronized([NSUUID class]) { if (!all) all = [[NSMutableDictionary alloc] init]; if (!(o = all[u])) all[u] = o = u; }   /* the same object for the same bytes, for ever */
    return o;
}

/* ---------------- property lists and streams ---------------- */
CFDataRef CFPropertyListCreateData(CFAllocatorRef a, CFTypeRef p, CFIndex f, CFOptionFlags o, CFErrorRef *e) { return (CFDataRef)[[NSPropertyListSerialization dataWithPropertyList:(id)p format:(NSPropertyListFormat)f options:0 error:(NSError **)e] retain]; }
CFDataRef CFPropertyListCreateXMLData(CFAllocatorRef a, CFTypeRef p) { return CFPropertyListCreateData(a, p, NSPropertyListXMLFormat_v1_0, 0, NULL); }
CFTypeRef CFPropertyListCreateFromXMLData(CFAllocatorRef a, CFDataRef d, CFOptionFlags o, CFStringRef *err) {
    NSError *e = nil; id p = [NSPropertyListSerialization propertyListWithData:(NSData *)d options:o format:NULL error:&e]; if (err) *err = p ? NULL : COPY([e localizedDescription]); return (CFTypeRef)[p retain];
}
CFTypeRef CFPropertyListCreateDeepCopy(CFAllocatorRef a, CFTypeRef p, CFOptionFlags o) { CFDataRef d = CFPropertyListCreateData(a, p, NSPropertyListBinaryFormat_v1_0, 0, NULL); CFTypeRef c = d ? CFPropertyListCreateFromXMLData(a, d, o, NULL) : NULL; [(id)d release]; return c; }
CFTypeRef CFPropertyListCreateFromStream(CFAllocatorRef a, void *s, CFIndex n, CFOptionFlags o, CFIndex *f, CFStringRef *err) {
    NSError *e = nil; id p = [NSPropertyListSerialization propertyListWithStream:(NSInputStream *)s options:o format:(NSPropertyListFormat *)f error:&e]; if (err) *err = p ? NULL : COPY([e localizedDescription]); return (CFTypeRef)[p retain];
}
CFIndex CFPropertyListWrite(CFTypeRef p, void *s, CFIndex f, CFOptionFlags o, CFErrorRef *e) {
    NSData *d = [(NSData *)CFPropertyListCreateData(NULL, p, f, o, e) autorelease]; CFIndex at = 0, n = (CFIndex)[d length];
    while (at < n) { CFIndex k = [(NSOutputStream *)s write:(const uint8_t *)[d bytes] + at maxLength:(NSUInteger)(n - at)]; if (k <= 0) return 0; at += k; }
    return at;
}
K(kCFStreamPropertyDataWritten, "kCFStreamPropertyDataWritten"); K(kCFErrorDescriptionKey, "NSDescription");
void *CFReadStreamCreateWithFile(CFAllocatorRef a, CFURLRef u) { return [[NSInputStream alloc] initWithFileAtPath:[U(u) path]]; }
void *CFReadStreamCreateWithBytesNoCopy(CFAllocatorRef a, const UInt8 *p, CFIndex n, CFAllocatorRef freer) { NSData *d = [NSData dataWithBytes:p length:(NSUInteger)n]; CFAllocatorDeallocate(freer, (void *)p); return [[NSInputStream alloc] initWithData:d]; }
void *CFWriteStreamCreateWithFile(CFAllocatorRef a, CFURLRef u) { return [[NSOutputStream alloc] initToFileAtPath:[U(u) path] append:NO]; }
void *CFWriteStreamCreateWithAllocatedBuffers(CFAllocatorRef a, CFAllocatorRef b) { return [[NSOutputStream alloc] initToMemory]; }
static Boolean stream_open(id s) { [s open]; return [(NSStream *)s streamStatus] != NSStreamStatusError; }
Boolean CFReadStreamOpen(void *s) { return stream_open((id)s); }
Boolean CFWriteStreamOpen(void *s) { return stream_open((id)s); }
void CFReadStreamClose(void *s) { [(NSStream *)s close]; }
void CFWriteStreamClose(void *s) { [(NSStream *)s close]; }
CFTypeRef CFWriteStreamCopyProperty(void *s, CFStringRef k) { return (CFTypeRef)[[(NSStream *)s propertyForKey:[S(k) isEqualToString:S(kCFStreamPropertyDataWritten)] ? NSStreamDataWrittenToMemoryStreamKey : S(k)] retain]; }

/* ---------------- run loops, notifications ---------------- */
CFStringRef CFRunLoopCopyCurrentMode(CFRunLoopRef r) { return COPY([[NSRunLoop currentRunLoop] currentMode]); }
Boolean CFRunLoopTimerDoesRepeat(void *t) { return [(NSTimer *)t timeInterval] > 0; }
void CFRunLoopTimerSetTolerance(void *t, CFTimeInterval s) { [(NSTimer *)t setTolerance:s]; }
void CFRunLoopRemoveTimer(CFRunLoopRef r, void *t, CFStringRef m) { [(NSTimer *)t invalidate]; }   /* ponytail: out of every mode; a timer is not added again after this */

/* ---------------- alerts from code without AppKit (it asks AppKit all the same, when the program has it) ---------------- */
K(kCFUserNotificationAlertHeaderKey, "AlertHeader"); K(kCFUserNotificationAlertMessageKey, "AlertMessage"); K(kCFUserNotificationDefaultButtonTitleKey, "DefaultButtonTitle"); K(kCFUserNotificationIconURLKey, "IconURL");
@interface NSObject (ScionAlert) - (void)setMessageText:(NSString *)s; - (void)setInformativeText:(NSString *)s; - (id)addButtonWithTitle:(NSString *)s; - (NSInteger)runModal; - (void)setAlertStyle:(NSUInteger)s; @end
SInt32 CFUserNotificationDisplayAlert(CFTimeInterval timeout, CFOptionFlags f, CFURLRef icon, CFURLRef sound, CFURLRef loc, CFStringRef head, CFStringRef msg, CFStringRef b1, CFStringRef b2, CFStringRef b3, CFOptionFlags *resp) {
    id al = [[NSClassFromString(@"NSAlert") alloc] init];
    if (!al) { NSLog(@"%@: %@", (id)head, (id)msg); if (resp) *resp = 0; return 0; }
    [al setMessageText:S(head) ?: @""]; [al setInformativeText:S(msg) ?: @""]; [al setAlertStyle:(f & 3) == 0 ? 2 : (f & 3) == 1 ? 1 : 0];
    [al addButtonWithTitle:S(b1) ?: @"OK"]; if (b2) [al addButtonWithTitle:S(b2)]; if (b3) [al addButtonWithTitle:S(b3)];
    NSInteger r = [al runModal]; [al release]; if (resp) *resp = (CFOptionFlags)(r - 1000);   /* default, alternate, other */
    return 0;
}
SInt32 CFUserNotificationDisplayNotice(CFTimeInterval t, CFOptionFlags f, CFURLRef i, CFURLRef s, CFURLRef l, CFStringRef head, CFStringRef msg, CFStringRef b) { return CFUserNotificationDisplayAlert(t, f, i, s, l, head, msg, b, NULL, NULL, NULL); }
CFErrorRef CFReadStreamCopyError(void *s) { return (CFErrorRef)[[(NSInputStream *)s streamError] retain]; } CFErrorRef CFWriteStreamCopyError(void *s) { return (CFErrorRef)[[(NSOutputStream *)s streamError] retain]; }
CFTypeRef CFPropertyListCreateWithStream(CFAllocatorRef a, void *st, CFIndex n, CFOptionFlags o, CFIndex *f, CFErrorRef *e) { NSMutableData *d = [NSMutableData data]; UInt8 b[4096]; NSInteger k; while ((!n || (CFIndex)[d length] < n) && (k = [(NSInputStream *)st read:b maxLength:n ? (NSUInteger)MIN((CFIndex)sizeof b, n - (CFIndex)[d length]) : sizeof b]) > 0) [d appendBytes:b length:(NSUInteger)k]; extern CFTypeRef CFPropertyListCreateWithData(CFAllocatorRef, CFDataRef, CFOptionFlags, CFIndex *, CFErrorRef *); return CFPropertyListCreateWithData(a, (CFDataRef)d, o, f, e); }
/* the same alert made first and asked about later: it is shown when its answer is waited for */
void *CFUserNotificationCreate(CFAllocatorRef a, CFTimeInterval t, CFOptionFlags f, SInt32 *e, CFDictionaryRef d) { if (e) *e = 0; NSMutableDictionary *m = [(NSDictionary *)d mutableCopy] ?: [[NSMutableDictionary alloc] init]; m[@"scion.flags"] = @(f); return m; }
SInt32 CFUserNotificationReceiveResponse(void *n, CFTimeInterval t, CFOptionFlags *r) { NSDictionary *d = (id)n; NSString *(^s)(CFStringRef) = ^NSString *(CFStringRef k) { id v = d[(id)k]; return [v isKindOfClass:[NSArray class]] ? [v componentsJoinedByString:@"\n"] : v; }; if (d[@"scion.off"]) { if (r) *r = 3; return 0; } return CFUserNotificationDisplayAlert(t, [d[@"scion.flags"] unsignedLongValue], NULL, NULL, NULL, (CFStringRef)s(kCFUserNotificationAlertHeaderKey), (CFStringRef)s(kCFUserNotificationAlertMessageKey), (CFStringRef)s(kCFUserNotificationDefaultButtonTitleKey), (CFStringRef)s(CFSTR("AlternateButtonTitle")), (CFStringRef)s(CFSTR("OtherButtonTitle")), r); }
SInt32 CFUserNotificationCancel(void *n) { ((NSMutableDictionary *)n)[@"scion.off"] = @YES; return 0; } SInt32 CFUserNotificationUpdate(void *n, CFTimeInterval t, CFOptionFlags f, CFDictionaryRef d) { [(NSMutableDictionary *)n addEntriesFromDictionary:(NSDictionary *)d]; return 0; } CFDictionaryRef CFUserNotificationGetResponseDictionary(void *n) { return NULL; }
/* notification centers in C: each keeps its observers; the distributed one and Darwin's reach this program alone */
typedef void (*CenterCall)(void *, void *, CFStringRef, const void *, CFDictionaryRef);
@interface ScionCenter : NSObject { @public NSMutableArray *_all; } @end @implementation ScionCenter @end
@interface ScionWatcher : NSObject { @public const void *who, *object; CenterCall f; NSString *name; } @end @implementation ScionWatcher - (void)dealloc { [name release]; [super dealloc]; } @end
static void *center(int i) { static ScionCenter *c[3]; @synchronized([ScionCenter class]) { if (!c[i]) { c[i] = [[ScionCenter alloc] init]; c[i]->_all = [[NSMutableArray alloc] init]; } } return c[i]; }
void *CFNotificationCenterGetLocalCenter(void) { return center(0); } void *CFNotificationCenterGetDistributedCenter(void) { return center(1); } void *CFNotificationCenterGetDarwinNotifyCenter(void) { return center(2); }
void CFNotificationCenterAddObserver(void *c, const void *o, CenterCall f, CFStringRef n, const void *obj, CFIndex b) { ScionWatcher *w = [[[ScionWatcher alloc] init] autorelease]; w->who = o; w->object = obj; w->f = f; w->name = [(NSString *)n copy]; @synchronized((id)c) { [((ScionCenter *)c)->_all addObject:w]; } }
void CFNotificationCenterRemoveObserver(void *c, const void *o, CFStringRef n, const void *obj) { NSMutableArray *a = ((ScionCenter *)c)->_all; @synchronized((id)c) { for (NSUInteger i = [a count]; i--;) { ScionWatcher *w = a[i]; if (w->who == o && (!n || [w->name isEqual:(NSString *)n]) && (!obj || w->object == obj)) [a removeObjectAtIndex:i]; } } }
void CFNotificationCenterRemoveEveryObserver(void *c, const void *o) { CFNotificationCenterRemoveObserver(c, o, NULL, NULL); }
void CFNotificationCenterPostNotificationWithOptions(void *c, CFStringRef n, const void *obj, CFDictionaryRef d, CFOptionFlags f) { NSArray *a; @synchronized((id)c) { a = [[((ScionCenter *)c)->_all copy] autorelease]; } for (ScionWatcher *w in a) if ((!w->name || [w->name isEqual:(NSString *)n]) && (!w->object || w->object == obj)) w->f(c, (void *)w->who, n, obj, d); }
void CFNotificationCenterPostNotification(void *c, CFStringRef n, const void *obj, CFDictionaryRef d, Boolean now) { CFNotificationCenterPostNotificationWithOptions(c, n, obj, d, 0); }

/* ---------------- CFHTTPMessage: a request or an answer as text, put together or taken apart ---------------- */
@interface ScionHTTPMessage : NSObject { @public NSMutableData *raw, *body; NSMutableArray *names; NSMutableDictionary *fields; NSString *first; BOOL request, whole; } @end
@implementation ScionHTTPMessage
- (instancetype)init { if ((self = [super init])) { raw = [[NSMutableData alloc] init]; body = [[NSMutableData alloc] init]; names = [[NSMutableArray alloc] init]; fields = [[NSMutableDictionary alloc] init]; } return self; }
- (void)dealloc { [raw release]; [body release]; [names release]; [fields release]; [first release]; [super dealloc]; }
- (void)set:(NSString *)n to:(NSString *)v { NSString *k = [n lowercaseString]; for (NSString *o in [[names copy] autorelease]) if ([[o lowercaseString] isEqualToString:k]) [names removeObject:o]; if (v) { [names addObject:n]; [fields setObject:v forKey:k]; } else [fields removeObjectForKey:k]; }
- (BOOL)take {   /* the head, once all of it is here */
    if (whole) return YES;
    NSRange end = [raw rangeOfData:[NSData dataWithBytes:"\r\n\r\n" length:4] options:0 range:NSMakeRange(0, [raw length])];
    if (end.location == NSNotFound) return NO;
    NSString *head = [[[NSString alloc] initWithData:[raw subdataWithRange:NSMakeRange(0, end.location)] encoding:NSISOLatin1StringEncoding] autorelease];
    for (NSString *l in [head componentsSeparatedByString:@"\r\n"]) {
        if (!first) { first = [l copy]; continue; }
        NSRange c = [l rangeOfString:@":"]; if (c.location != NSNotFound) [self set:[l substringToIndex:c.location] to:[[l substringFromIndex:c.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
    }
    [body appendData:[raw subdataWithRange:NSMakeRange(NSMaxRange(end), [raw length] - NSMaxRange(end))]]; whole = YES; return YES;
}
@end
#define HM(m) ((ScionHTTPMessage *)(m))
K(kCFHTTPVersion1_0, "HTTP/1.0"); K(kCFHTTPVersion1_1, "HTTP/1.1"); K(kCFHTTPVersion2_0, "HTTP/2.0");
void *CFHTTPMessageCreateEmpty(CFAllocatorRef a, Boolean req) { ScionHTTPMessage *m = [[ScionHTTPMessage alloc] init]; m->request = req; return m; }
void *CFHTTPMessageCreateRequest(CFAllocatorRef a, CFStringRef method, CFURLRef u, CFStringRef version) {
    ScionHTTPMessage *m = [[ScionHTTPMessage alloc] init]; NSURLComponents *c = [NSURLComponents componentsWithURL:U(u) resolvingAgainstBaseURL:YES];
    NSString *path = [c.percentEncodedPath length] ? c.percentEncodedPath : @"/"; if (c.percentEncodedQuery) path = [path stringByAppendingFormat:@"?%@", c.percentEncodedQuery];
    m->request = m->whole = YES; m->first = [[NSString alloc] initWithFormat:@"%@ %@ %@", S(method), path, S(version)];
    if (c.host) [m set:@"Host" to:c.port ? [NSString stringWithFormat:@"%@:%@", c.host, c.port] : c.host];
    return m;
}
Boolean CFHTTPMessageAppendBytes(void *m, const UInt8 *p, CFIndex n) { [HM(m)->whole ? HM(m)->body : HM(m)->raw appendBytes:p length:(NSUInteger)n]; [HM(m) take]; return true; }
Boolean CFHTTPMessageIsHeaderComplete(void *m) { return [HM(m) take]; }
Boolean CFHTTPMessageIsRequest(void *m) { return HM(m)->request; }
void CFHTTPMessageSetHeaderFieldValue(void *m, CFStringRef n, CFStringRef v) { [HM(m) set:S(n) to:S(v)]; }
void CFHTTPMessageSetBody(void *m, CFDataRef d) { [HM(m)->body setData:(NSData *)d]; }
CFStringRef CFHTTPMessageCopyHeaderFieldValue(void *m, CFStringRef n) { return COPY([HM(m)->fields objectForKey:[S(n) lowercaseString]]); }
CFDictionaryRef CFHTTPMessageCopyAllHeaderFields(void *m) { NSMutableDictionary *d = [[NSMutableDictionary alloc] init]; for (NSString *n in HM(m)->names) [d setObject:[HM(m)->fields objectForKey:[n lowercaseString]] forKey:n]; return (CFDictionaryRef)d; }
CFDataRef CFHTTPMessageCopyBody(void *m) { return (CFDataRef)[HM(m)->body copy]; }
CFIndex CFHTTPMessageGetResponseStatusCode(void *m) { NSArray *w = [HM(m)->first componentsSeparatedByString:@" "]; return [w count] > 1 ? [[w objectAtIndex:1] integerValue] : 0; }
CFStringRef CFHTTPMessageCopyResponseStatusLine(void *m) { return COPY(HM(m)->first); }
CFStringRef CFHTTPMessageCopyRequestMethod(void *m) { return COPY([[HM(m)->first componentsSeparatedByString:@" "] firstObject]); }
CFDataRef CFHTTPMessageCopySerializedMessage(void *m) {
    if (!HM(m)->whole) return (CFDataRef)[HM(m)->raw copy];
    NSMutableString *h = [NSMutableString stringWithFormat:@"%@\r\n", HM(m)->first]; for (NSString *n in HM(m)->names) [h appendFormat:@"%@: %@\r\n", n, [HM(m)->fields objectForKey:[n lowercaseString]]];
    [h appendString:@"\r\n"]; NSMutableData *d = [[h dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy]; [d appendData:HM(m)->body]; return (CFDataRef)d;
}
/* ponytail: no CFStream over a socket (no streams come back, as when there is no memory); NSURLSession and Network do connect */
void CFStreamCreatePairWithSocketToHost(CFAllocatorRef a, CFStringRef h, UInt32 port, void **r, void **w) { if (r) *r = NULL; if (w) *w = NULL; }
Boolean CFReadStreamSetProperty(void *s, CFStringRef k, CFTypeRef v) { return [(NSStream *)s setProperty:(id)v forKey:S(k)]; } Boolean CFWriteStreamSetProperty(void *s, CFStringRef k, CFTypeRef v) { return [(NSStream *)s setProperty:(id)v forKey:S(k)]; }
K(kCFStreamNetworkServiceType, "kCFStreamNetworkServiceType"); K(kCFStreamNetworkServiceTypeBackground, "kCFStreamNetworkServiceTypeBackground"); K(kCFStreamPropertySSLPeerTrust, "kCFStreamPropertySSLPeerTrust");
K(kCFStreamPropertySSLSettings, "kCFStreamPropertySSLSettings"); K(kCFStreamPropertySocketNativeHandle, "kCFStreamPropertySocketNativeHandle"); K(kCFStreamPropertySocketSecurityLevel, "kCFStreamPropertySocketSecurityLevel");
K(kCFStreamSSLValidatesCertificateChain, "kCFStreamSSLValidatesCertificateChain"); K(kCFStreamSocketSecurityLevelNegotiatedSSL, "kCFStreamSocketSecurityLevelNegotiatedSSL");
NSString *NSStringFromProtocol(Protocol *p) { return p ? [NSString stringWithUTF8String:protocol_getName(p)] : nil; }
CFAllocatorRef CFAllocatorGetDefault(void) { return kCFAllocatorSystemDefault; }
@implementation NSRecursiveLock (ScionName) - (NSString *)name { return objc_getAssociatedObject(self, "name"); } - (void)setName:(NSString *)n { objc_setAssociatedObject(self, "name", n, OBJC_ASSOCIATION_COPY); } @end
