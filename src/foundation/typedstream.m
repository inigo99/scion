// The archives of NSArchiver ("streamtyped"), from before keyed archives: programs still carry them in their default
// settings, and message databases hold them. Only the reader; NSArchiver writes keyed archives, which NSUnarchiver reads too.
//
// The stream: a version, a signature and the system's number; then groups of values, each after the string of their types.
// A small integer is a byte; 0x81 and 0x82 say that two or four bytes come, 0x83 a float or a double; 0x84 that something
// new comes (a string, a class with its version and its superclass, an object with its groups up to 0x86), 0x85 is nil, and
// from 0x92 on a byte names something that came before. The layout is the one of python-typedstream (MIT) and NeXT's typedstream.h.
#import <Foundation/Foundation.h>
#include "internal.h"
enum { T_I16 = 0x81, T_I32, T_FLOAT, T_NEW, T_NIL, T_END, T_FIRST = 0x92 };
@interface ScionTypedClass : NSObject { @public NSString *name; int64_t version; ScionTypedClass *super_; } @end
@implementation ScionTypedClass - (void)dealloc { [name release]; [super_ release]; [super dealloc]; } @end
@interface NSObject (ScionTyped) + (id)_mwTyped:(NSUnarchiver *)c; @end

@implementation NSUnarchiver { NSData *_d; const uint8_t *_p; NSUInteger _n, _at; BOOL _big; NSMutableArray *_strings, *_things; ScionTypedClass *_cls; int64_t _system; }
static void bad(void) { mw_raise("NSArchiverArchiveInconsistency", "*** the typed archive is damaged"); }
static const uint8_t *take(NSUnarchiver *u, NSUInteger n) { if (n > u->_n - u->_at) bad(); const uint8_t *p = u->_p + u->_at; u->_at += n; return p; }
static int byte(NSUnarchiver *u) { return *take(u, 1); }
static uint64_t bytes(NSUnarchiver *u, int n) { const uint8_t *p = take(u, (NSUInteger)n); uint64_t v = 0; for (int i = 0; i < n; i++) v |= (uint64_t)p[u->_big ? n - 1 - i : i] << 8 * i; return v; }
static int64_t integer(NSUnarchiver *u, int h) {
    if (h == T_I16) return (int16_t)bytes(u, 2); if (h == T_I32) return (int32_t)bytes(u, 4);
    if (h >= T_FLOAT && h < T_FIRST) bad(); return (int8_t)h;
}
static double real(NSUnarchiver *u, int size) {
    int h = byte(u); if (h != T_FLOAT) return (double)integer(u, h);
    uint64_t v = bytes(u, size); if (size == 8) { double d; memcpy(&d, &v, 8); return d; } uint32_t w = (uint32_t)v; float f; memcpy(&f, &w, 4); return f;
}
static NSData *plain(NSUnarchiver *u) { int64_t n = integer(u, byte(u)); if (n < 0) bad(); const uint8_t *p = take(u, (NSUInteger)n); return [NSData dataWithBytes:p length:(NSUInteger)n]; }
static id named(NSUnarchiver *u, NSArray *a, int h) { int64_t i = (h >= T_FIRST ? h - 256 : integer(u, h)) + 110; if (i < 0 || i >= (int64_t)[a count]) bad(); return a[(NSUInteger)i]; }
static NSString *text(NSData *d) { return [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease] ?: [[[NSString alloc] initWithData:d encoding:NSISOLatin1StringEncoding] autorelease]; }
static NSString *shared(NSUnarchiver *u) {
    int h = byte(u); if (h == T_NIL) return nil; if (h != T_NEW) return named(u, u->_strings, h);
    NSString *s = text(plain(u)); [u->_strings addObject:s]; return s;
}
static ScionTypedClass *class_(NSUnarchiver *u, int depth) {
    int h = byte(u); if (h == T_NIL) return nil; if (depth > 100) bad();
    if (h != T_NEW) { id c = named(u, u->_things, h); if (![c isKindOfClass:[ScionTypedClass class]]) bad(); return c; }
    ScionTypedClass *c = [[[ScionTypedClass alloc] init] autorelease]; c->name = [shared(u) copy]; c->version = integer(u, byte(u));
    [u->_things addObject:c]; c->super_ = [class_(u, depth + 1) retain]; return c;
}
static void skip_type(const char **t) { int d = 0; do { if (strchr("[{(", **t)) d++; else if (strchr("]})", **t)) d--; (*t)++; } while (d > 0 && **t); }
static size_t size_of(const char *t) { NSUInteger s = 0, a = 0; NSGetSizeAndAlignment(t, &s, &a); return s; }
static id object(NSUnarchiver *u);
/* one value of the type at *t, which moves on; out may be NULL, to pass over it. An object is autoreleased */
static void value(NSUnarchiver *u, const char **t, void *out) {
#define PUT(type, v) do { type x = (type)(v); if (out) memcpy(out, &x, sizeof x); } while (0)
    char k = *(*t)++;
    switch (k) {
    case 'c': case 'C': case 'B': PUT(char, byte(u)); break;
    case 's': case 'S': PUT(int16_t, integer(u, byte(u))); break;
    case 'i': case 'I': case 'l': case 'L': PUT(int32_t, integer(u, byte(u))); break;
    case 'q': case 'Q': PUT(int64_t, integer(u, byte(u))); break;
    case 'f': PUT(float, real(u, 4)); break;
    case 'd': PUT(double, real(u, 8)); break;
    case '@': PUT(id, object(u)); break;
    case '#': { ScionTypedClass *c = class_(u, 0); PUT(Class, c ? NSClassFromString(c->name) : Nil); break; }
    case ':': { NSString *s = shared(u); PUT(SEL, s ? NSSelectorFromString(s) : NULL); break; }
    case '%': { NSString *s = shared(u); PUT(const char *, [s UTF8String]); break; }
    case '+': PUT(const char *, [text(plain(u)) UTF8String]); break;
    case '*': {
        int h = byte(u); id s = nil;
        if (h == T_NEW) { NSUInteger i = [u->_things count]; [u->_things addObject:[NSNull null]]; s = shared(u); if (s) u->_things[i] = s; } else if (h != T_NIL) s = named(u, u->_things, h);
        if (s && ![s isKindOfClass:[NSString class]]) bad(); PUT(const char *, [s UTF8String]); break;
    }
    case '[': {
        NSUInteger n = 0; while (**t >= '0' && **t <= '9') n = n * 10 + (NSUInteger)(*(*t)++ - '0');
        const char *e = *t; skip_type(t); if (*(*t)++ != ']') bad();
        if (*e == 'c' || *e == 'C') { const uint8_t *p = take(u, n); if (out) memcpy(out, p, n); break; }
        size_t s = size_of(e); if (n > u->_n - u->_at) bad(); for (NSUInteger i = 0; i < n; i++) { const char *x = e; value(u, &x, out ? (char *)out + i * s : NULL); } break;
    }
    case '{': {
        while (**t && **t != '=' && **t != '}') (*t)++; if (**t == '=') (*t)++; size_t at = 0;
        while (**t && **t != '}') { NSUInteger s = 0, a = 1; NSGetSizeAndAlignment(*t, &s, &a); at = (at + a - 1) / a * a; value(u, t, out ? (char *)out + at : NULL); at += s; }
        if (*(*t)++ != '}') bad(); break;
    }
    default: bad();
    }
}
static void group(NSUnarchiver *u, void **out, int n) {
    NSString *s = shared(u); const char *t = [s UTF8String]; if (!t) bad(); for (int i = 0; *t; i++) value(u, &t, i < n ? out[i] : NULL);
}
/* a group whose values are asked for with other types than they have would go past them */
static void expect(NSUnarchiver *u, const char *want, void **out, int n) {
    NSUInteger at = u->_at, k = [u->_strings count]; NSString *s = shared(u); if (!s || strcmp([s UTF8String], want)) [NSException raise:@"NSArchiverArchiveInconsistency" format:@"*** the typed archive has \"%s\" where \"%s\" was asked for", s ? [s UTF8String] : "", want];
    while ([u->_strings count] > k) [u->_strings removeLastObject]; u->_at = at; group(u, out, n);
}
- (void)decodeValueOfObjCType:(const char *)t at:(void *)p { expect(self, t, &p, 1); if (*t == '@' && p) [*(id *)p retain]; }   /* (the caller owns it) */
- (void)decodeValueOfObjCType:(const char *)t at:(void *)p size:(NSUInteger)n { if (size_of(t) > n) [NSException raise:NSInvalidArgumentException format:@"*** %lu bytes are too few for \"%s\"", (unsigned long)n, t]; [self decodeValueOfObjCType:t at:p]; }
- (void)decodeValuesOfObjCTypes:(const char *)t, ... { void *out[32]; int n = 0; va_list ap; va_start(ap, t); for (const char *x = t; *x && n < 32; skip_type(&x)) out[n++] = va_arg(ap, void *); va_end(ap); expect(self, t, out, n); }
- (void)decodeArrayOfObjCType:(const char *)t count:(NSUInteger)n at:(void *)p { char b[256]; snprintf(b, sizeof b, "[%lu%s]", (unsigned long)n, t); expect(self, b, &p, 1); }
- (id)decodeObject { id o = nil; void *p = &o; expect(self, "@", &p, 1); return o; }
- (id)decodePropertyList { return [self decodeObject]; }
- (int)_mwInt { int i = 0; void *p = &i; expect(self, "i", &p, 1); return i; }
- (void *)decodeBytesWithReturnedLength:(NSUInteger *)n { int k = [self _mwInt]; if (k < 0 || (NSUInteger)k > _n) bad(); NSMutableData *d = [NSMutableData dataWithLength:(NSUInteger)k]; [self decodeArrayOfObjCType:"c" count:(NSUInteger)k at:[d mutableBytes]]; if (n) *n = (NSUInteger)k; return [d mutableBytes]; }
- (NSData *)decodeDataObject { NSUInteger n; void *p = [self decodeBytesWithReturnedLength:&n]; return [NSData dataWithBytes:p length:n]; }
- (NSInteger)versionForClassName:(NSString *)n { for (ScionTypedClass *c = _cls; c; c = c->super_) if ([c->name isEqualToString:n]) return (NSInteger)c->version; return NSNotFound; }
- (unsigned)systemVersion { return (unsigned)_system; }
- (BOOL)isAtEnd { return _at >= _n; }

static id attributed(NSUnarchiver *u) {   /* the string, then runs: the number of their attributes, new ones after it, and their length */
    NSString *s = [u decodeObject] ?: @""; NSMutableAttributedString *a = [[[NSMutableAttributedString alloc] initWithString:s] autorelease]; NSMutableArray *kinds = [NSMutableArray array];
    for (NSUInteger at = 0; at < [s length];) {
        int i = 0; unsigned n = 0; void *out[2] = {&i, &n}; expect(u, "iI", out, 2);
        if (i == (int)[kinds count] + 1) [kinds addObject:[u decodeObject] ?: @{}];
        if (!n || n > [s length] - at || i < 1 || i > (int)[kinds count]) bad();
        [a setAttributes:kinds[(NSUInteger)i - 1] range:NSMakeRange(at, n)]; at += n;
    }
    return a;
}
static id make(NSUnarchiver *u, ScionTypedClass *c) {
    for (ScionTypedClass *k = c; k; k = k->super_) {
        NSString *n = k->name; BOOL m = [n hasPrefix:@"NSMutable"]; NSString *b = m ? [@"NS" stringByAppendingString:[n substringFromIndex:9]] : n; id r = nil;
        if ([b isEqualToString:@"NSString"]) { const char *s = NULL; void *p = &s; expect(u, "+", &p, 1); r = [NSString stringWithUTF8String:s ?: ""]; }
        else if ([b isEqualToString:@"NSArray"] || [b isEqualToString:@"NSSet"]) {
            int i = 0; if ([b isEqualToString:@"NSSet"]) { unsigned q = 0; void *p = &q; expect(u, "I", &p, 1); i = (int)q; } else i = [u _mwInt];
            NSMutableArray *a = [NSMutableArray array]; while (i-- > 0) [a addObject:[u decodeObject] ?: [NSNull null]]; r = [b isEqualToString:@"NSSet"] ? (id)[NSSet setWithArray:a] : a;
        } else if ([b isEqualToString:@"NSDictionary"]) { NSMutableDictionary *d = [NSMutableDictionary dictionary]; for (int i = [u _mwInt]; i > 0; i--) { id key = [u decodeObject], v = [u decodeObject]; if (key && v) d[key] = v; } r = d; }
        else if ([b isEqualToString:@"NSData"]) r = [u decodeDataObject];
        else if ([b isEqualToString:@"NSDate"]) { double t = 0; void *p = &t; expect(u, "d", &p, 1); r = [NSDate dateWithTimeIntervalSinceReferenceDate:t]; }
        else if ([b isEqualToString:@"NSAttributedString"]) r = attributed(u);
        else if ([b isEqualToString:@"NSNumber"] || [b isEqualToString:@"NSValue"]) {
            const char *t = NULL; void *p = &t; expect(u, "*", &p, 1); if (!t || size_of(t) > 256) bad(); char buf[256] = {0}; p = buf; expect(u, t, &p, 1);
            switch (*t) {
            case 'c': r = @(*(char *)buf); break; case 'C': r = @(*(unsigned char *)buf); break; case 'B': r = @(*(BOOL *)buf); break; case 's': r = @(*(short *)buf); break; case 'S': r = @(*(unsigned short *)buf); break;
            case 'i': case 'l': r = @(*(int *)buf); break; case 'I': case 'L': r = @(*(unsigned *)buf); break; case 'q': r = @(*(long long *)buf); break; case 'Q': r = @(*(unsigned long long *)buf); break;
            case 'f': r = @(*(float *)buf); break; case 'd': r = @(*(double *)buf); break; default: r = [NSValue valueWithBytes:buf objCType:t];
            }
        }
        if (r) return m ? [[r mutableCopy] autorelease] : [r conformsToProtocol:@protocol(NSMutableCopying)] ? [[r copy] autorelease] : r;
        Class cls = NSClassFromString(n); if (!cls) continue;
        if ([cls respondsToSelector:@selector(_mwTyped:)]) return [cls _mwTyped:u];
        if (k == c && [cls instancesRespondToSelector:@selector(initWithCoder:)]) return [[[cls alloc] initWithCoder:u] autorelease];
    }
    return nil;
}
static id object(NSUnarchiver *u) {
    int h = byte(u); if (h == T_NIL) return nil; if (h != T_NEW) { id o = named(u, u->_things, h); return o == [NSNull null] ? nil : o; }
    NSUInteger i = [u->_things count]; [u->_things addObject:[NSNull null]]; ScionTypedClass *was = u->_cls; u->_cls = class_(u, 0); if (!u->_cls) bad();
    id o = make(u, u->_cls); if (o) u->_things[i] = o;
    while (u->_at < u->_n && u->_p[u->_at] != T_END) group(u, NULL, 0);   /* what nobody asked for */
    if (byte(u) != T_END) bad(); u->_cls = was; return o;
}
static BOOL typed(NSData *d) { return [d length] > 13 && (!memcmp([d bytes], "\x04\x0bstreamtyped", 13) || !memcmp([d bytes], "\x04\x0btypedstream", 13)); }
- (instancetype)initForReadingWithData:(NSData *)d {
    if (!(self = [super init])) return nil; if (!typed(d)) { [self release]; return nil; }
    _d = [d copy]; _p = [_d bytes]; _n = [_d length]; _at = 13; _big = _p[2] == 't'; _strings = [[NSMutableArray alloc] init]; _things = [[NSMutableArray alloc] init]; _system = integer(self, byte(self)); return self;
}
- (void)dealloc { [_d release]; [_strings release]; [_things release]; [super dealloc]; }
/* ponytail: nil for a damaged archive, where a Mac raises an exception */
+ (id)unarchiveObjectWithData:(NSData *)d {
    if (!typed(d)) return [NSKeyedUnarchiver unarchiveObjectWithData:d];
    @try { return [[[[self alloc] initForReadingWithData:d] autorelease] decodeObject]; } @catch (NSException *e) { return nil; }
}
+ (id)unarchiveObjectWithFile:(NSString *)p { return [self unarchiveObjectWithData:[NSData dataWithContentsOfFile:p]]; }
@end
