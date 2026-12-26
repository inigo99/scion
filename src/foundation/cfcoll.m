/* cfcoll.m — CFArray, CFDictionary, CFSet and CFBag with the caller's own calls, or with none (C pointers and numbers, kept as they are).
 * With the kCFType calls they are the Foundation collections (cf.m); with others, the classes here, which their methods work on too. */
#include "internal.h"
typedef const void *P;
typedef struct { CFIndex version; P retain, release, copyDescription, equal, hash; } mw_cb;   /* an array's and a value's end before hash */
#define CF_CALL(p) ((uintptr_t)(p) <= 2)   /* the kCFType… constants hold 1 (CFRetain, CFEqual…) and 2 (a copy, for strings) */
static BOOL usual(const mw_cb *c) { return c && c->retain && CF_CALL(c->retain) && c->release && CF_CALL(c->release) && c->equal && CF_CALL(c->equal); }
static mw_cb calls(const mw_cb *c, BOOL hash) { mw_cb r = {0}; if (c) { memcpy(&r, c, offsetof(mw_cb, hash)); if (hash) r.hash = c->hash; } return r; }
static P keep(const mw_cb *c, P p) { return !c->retain ? p : !CF_CALL(c->retain) ? ((P (*)(P, P))c->retain)(NULL, p) : (uintptr_t)c->retain == 2 ? [(id)p copyWithZone:NULL] : [(id)p retain]; }
static void drop(const mw_cb *c, P p) { if (!c->release) return; if (CF_CALL(c->release)) [(id)p release]; else ((void (*)(P, P))c->release)(NULL, p); }
static BOOL same(const mw_cb *c, P a, P b) { return a == b || (c->equal && (CF_CALL(c->equal) ? a && [(id)a isEqual:(id)b] : ((Boolean (*)(P, P))c->equal)(a, b))); }
static NSUInteger hash_of(const mw_cb *c, P p) { return c->hash ? CF_CALL(c->hash) ? [(id)p hash] : ((CFHashCode (*)(P))c->hash)(p) : (NSUInteger)p; }

typedef CFComparisonResult (*comparator)(P, P, void *);
void CFArraySortValues(CFMutableArrayRef a, CFRange r, comparator f, void *ctx); void CFDictionaryAddValue(CFMutableDictionaryRef d, P k, P v);

/* ---------------- arrays ---------------- */
@interface MWCallArray : NSMutableArray { @public P *_p; NSUInteger _c, _room; mw_cb _cb; } @end
@implementation MWCallArray
- (void)dealloc { [self removeAllObjects]; free(_p); [super dealloc]; }
- (NSUInteger)count { return _c; }
- (void)_check:(NSUInteger)i { if (i >= _c) mw_raise("NSRangeException", "*** CFArray: index beyond bounds"); }
- (id)objectAtIndex:(NSUInteger)i { [self _check:i]; return (id)_p[i]; }
- (void)insertObject:(id)o atIndex:(NSUInteger)i {
    if (i != _c) [self _check:i];
    if (_c == _room) { _room = _room * 2 + 4; _p = realloc(_p, _room * sizeof *_p); }
    memmove(_p + i + 1, _p + i, (_c - i) * sizeof *_p); _p[i] = keep(&_cb, o); _c++;
}
- (void)addObject:(id)o { [self insertObject:o atIndex:_c]; }
- (void)removeObjectAtIndex:(NSUInteger)i { [self _check:i]; P o = _p[i]; _c--; memmove(_p + i, _p + i + 1, (_c - i) * sizeof *_p); drop(&_cb, o); }
- (void)removeLastObject { if (_c) [self removeObjectAtIndex:_c - 1]; }
- (void)removeAllObjects { while (_c) [self removeObjectAtIndex:_c - 1]; }
- (void)replaceObjectAtIndex:(NSUInteger)i withObject:(id)o { [self _check:i]; P old = _p[i]; _p[i] = keep(&_cb, o); drop(&_cb, old); }
- (void)setObject:(id)o atIndexedSubscript:(NSUInteger)i { if (i == _c) [self addObject:o]; else [self replaceObjectAtIndex:i withObject:o]; }
- (void)exchangeObjectAtIndex:(NSUInteger)a withObjectAtIndex:(NSUInteger)b { [self _check:a]; [self _check:b]; P t = _p[a]; _p[a] = _p[b]; _p[b] = t; }
- (NSUInteger)indexOfObject:(id)o { for (NSUInteger i = 0; i < _c; i++) if (same(&_cb, _p[i], o)) return i; return NSNotFound; }
- (void)removeObject:(id)o { for (NSUInteger i = _c; i--;) if (same(&_cb, _p[i], o)) [self removeObjectAtIndex:i]; }
- (void)removeObjectIdenticalTo:(id)o { for (NSUInteger i = _c; i--;) if (_p[i] == o) [self removeObjectAtIndex:i]; }
- (void)replaceObjectsInRange:(NSRange)r withObjectsFromArray:(NSArray *)a { a = [[a copy] autorelease]; [self removeObjectsInRange:r]; for (NSUInteger i = 0, n = [a count]; i < n; i++) [self insertObject:[a objectAtIndex:i] atIndex:r.location + i]; }
static CFComparisonResult by_block(P a, P b, void *c) { return (CFComparisonResult)((NSComparator)c)((id)a, (id)b); }
- (void)sortUsingComparator:(NSComparator)c { CFArraySortValues((CFMutableArrayRef)self, CFRangeMake(0, (CFIndex)_c), by_block, c); }
- (id)copyWithZone:(NSZone *)z { MWCallArray *a = [[MWCallArray alloc] init]; a->_cb = _cb; for (NSUInteger i = 0; i < _c; i++) [a addObject:(id)_p[i]]; return a; }
- (id)mutableCopyWithZone:(NSZone *)z { return [self copyWithZone:z]; }
@end
CFMutableArrayRef CFArrayCreateMutable(CFAllocatorRef al, CFIndex cap, P cb) { if (usual(cb)) return (CFMutableArrayRef)[[NSMutableArray alloc] init]; MWCallArray *a = [[MWCallArray alloc] init]; a->_cb = calls(cb, NO); return (CFMutableArrayRef)a; }
CFArrayRef CFArrayCreate(CFAllocatorRef al, P *v, CFIndex n, P cb) {
    if (usual(cb)) return (CFArrayRef)[[NSArray alloc] initWithObjects:(id *)v count:(NSUInteger)n];
    CFMutableArrayRef a = CFArrayCreateMutable(al, n, cb); for (CFIndex i = 0; i < n; i++) [(NSMutableArray *)a addObject:(id)v[i]]; return a;
}
void CFArrayAppendArray(CFMutableArrayRef a, CFArrayRef o, CFRange r) { for (CFIndex i = 0; i < r.length; i++) [(NSMutableArray *)a addObject:[(NSArray *)o objectAtIndex:(NSUInteger)(r.location + i)]]; }
void CFArrayReplaceValues(CFMutableArrayRef a, CFRange r, P *v, CFIndex n) {
    [(NSMutableArray *)a removeObjectsInRange:NSMakeRange((NSUInteger)r.location, (NSUInteger)r.length)];
    for (CFIndex i = 0; i < n; i++) [(NSMutableArray *)a insertObject:(id)v[i] atIndex:(NSUInteger)(r.location + i)];
}
static const mw_cb k_objects = {0, (P)1, (P)1, (P)1, (P)1, (P)1};
CFIndex CFArrayGetFirstIndexOfValue(CFArrayRef a, CFRange r, P v) {
    const mw_cb *c = object_getClass((id)a) == [MWCallArray class] ? &((MWCallArray *)(id)a)->_cb : &k_objects;
    for (CFIndex i = r.location; i < r.location + r.length; i++) if (same(c, [(NSArray *)a objectAtIndex:(NSUInteger)i], v)) return i;
    return -1;
}
Boolean CFArrayContainsValue(CFArrayRef a, CFRange r, P v) { return CFArrayGetFirstIndexOfValue(a, r, v) >= 0; }
static void merge(P *v, P *t, CFIndex n, comparator f, void *c) {   /* stable */
    if (n < 2) return;
    CFIndex m = n / 2, i = 0, j = m, k = 0; merge(v, t, m, f, c); merge(v + m, t, n - m, f, c);
    while (i < m && j < n) t[k++] = f(v[i], v[j], c) <= 0 ? v[i++] : v[j++];
    while (i < m) t[k++] = v[i++];
    memcpy(v, t, (size_t)k * sizeof *v);
}
/* the values are moved, neither retained nor released */
void CFArraySortValues(CFMutableArrayRef a, CFRange r, comparator f, void *ctx) {
    MWCallArray *m = (MWCallArray *)(id)a; P *v = malloc(((size_t)r.length * 2 + 1) * sizeof *v); BOOL own = object_getClass(m) == [MWCallArray class];
    for (CFIndex i = 0; i < r.length; i++) v[i] = [m objectAtIndex:(NSUInteger)(r.location + i)];
    merge(v, v + r.length, r.length, f, ctx);
    if (own) memcpy(m->_p + r.location, v, (size_t)r.length * sizeof *v);
    else { NSArray *s = [NSArray arrayWithObjects:(id *)v count:(NSUInteger)r.length]; [m replaceObjectsInRange:NSMakeRange((NSUInteger)r.location, (NSUInteger)r.length) withObjectsFromArray:s]; }
    free(v);
}

/* ---------------- dictionaries and sets: one table, where 0 is a key and a value like any other ---------------- */
struct tab { P *k, *v; uint8_t *used; NSUInteger cap, n; mw_cb kc, vc; };
static NSUInteger slot(const struct tab *t, P k) { NSUInteger m = t->cap - 1; for (NSUInteger i = (hash_of(&t->kc, k) * 0x9E3779B97F4A7C15ull >> 20) & m;; i = (i + 1) & m) if (!t->used[i] || same(&t->kc, t->k[i], k)) return i; }
static BOOL find(const struct tab *t, P k, NSUInteger *at) { if (!t->n) return NO; *at = slot(t, k); return t->used[*at]; }
static void place(struct tab *t, P k, P v) { NSUInteger i = slot(t, k); t->used[i] = 1; t->k[i] = k; t->v[i] = v; }
static void put(struct tab *t, P k, P v) {
    NSUInteger i; if (find(t, k, &i)) { P old = t->v[i]; t->v[i] = keep(&t->vc, v); drop(&t->vc, old); return; }
    if ((t->n + 1) * 2 > t->cap) {
        struct tab o = *t; t->cap = o.cap ? o.cap * 2 : 8; t->k = calloc(t->cap, sizeof(P)); t->v = calloc(t->cap, sizeof(P)); t->used = calloc(t->cap, 1);
        for (NSUInteger j = 0; j < o.cap; j++) if (o.used[j]) place(t, o.k[j], o.v[j]);
        free(o.k); free(o.v); free(o.used);
    }
    place(t, keep(&t->kc, k), keep(&t->vc, v)); t->n++;
}
static void take(struct tab *t, P k) {
    NSUInteger i, m = t->cap - 1; if (!find(t, k, &i)) return;
    P ok = t->k[i], ov = t->v[i]; t->used[i] = 0; t->n--;
    for (NSUInteger j = (i + 1) & m; t->used[j]; j = (j + 1) & m) { t->used[j] = 0; place(t, t->k[j], t->v[j]); }
    drop(&t->kc, ok); drop(&t->vc, ov);
}
static void clear(struct tab *t) { struct tab o = *t; t->k = t->v = NULL; t->used = NULL; t->cap = t->n = 0; for (NSUInteger i = 0; i < o.cap; i++) if (o.used[i]) { drop(&o.kc, o.k[i]); drop(&o.vc, o.v[i]); } free(o.k); free(o.v); free(o.used); }
static void fill(struct tab *t, const struct tab *from) { t->kc = from->kc; t->vc = from->vc; for (NSUInteger i = 0; i < from->cap; i++) if (from->used[i]) put(t, from->k[i], from->v[i]); }
static NSUInteger list(const struct tab *t, P *k, P *v) { NSUInteger n = 0; for (NSUInteger i = 0; i < t->cap; i++) if (t->used[i]) { if (k) k[n] = t->k[i]; if (v) v[n] = t->v[i]; n++; } return n; }
static NSUInteger walk(const struct tab *t, NSFastEnumerationState *s, id *b, NSUInteger n) { NSUInteger k = 0; s->mutationsPtr = (unsigned long *)&t->n; s->itemsPtr = b; for (; s->state < t->cap && k < n; s->state++) if (t->used[s->state]) b[k++] = (id)t->k[s->state]; return k; }
static NSArray *objects(P *p, NSUInteger n) { NSArray *a = [NSArray arrayWithObjects:(id *)p count:n]; free(p); return a; }

@interface MWCallDictionary : NSMutableDictionary { @public struct tab _r; } @end
@implementation MWCallDictionary
- (void)dealloc { clear(&_r); [super dealloc]; }
- (NSUInteger)count { return _r.n; }
- (id)objectForKey:(id)k { NSUInteger i; return find(&_r, k, &i) ? (id)_r.v[i] : nil; }
- (void)setObject:(id)o forKey:(id)k { put(&_r, k, o); }
- (void)removeObjectForKey:(id)k { take(&_r, k); }
- (void)removeAllObjects { clear(&_r); }
- (NSArray *)allKeys { P *p = malloc((_r.n + 1) * sizeof *p); return objects(p, list(&_r, p, NULL)); }
- (NSArray *)allValues { P *p = malloc((_r.n + 1) * sizeof *p); return objects(p, list(&_r, NULL, p)); }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)n { return walk(&_r, s, b, n); }
- (id)copyWithZone:(NSZone *)z { MWCallDictionary *d = [[MWCallDictionary alloc] init]; fill(&d->_r, &_r); return d; }
- (id)mutableCopyWithZone:(NSZone *)z { return [self copyWithZone:z]; }
@end
static struct tab *own(P d) { return object_getClass((id)d) == [MWCallDictionary class] ? &((MWCallDictionary *)d)->_r : NULL; }
CFMutableDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef a, CFIndex cap, P kcb, P vcb) {
    if (usual(kcb) && usual(vcb)) return (CFMutableDictionaryRef)[[NSMutableDictionary alloc] init];
    MWCallDictionary *d = [[MWCallDictionary alloc] init]; d->_r.kc = calls(kcb, YES); d->_r.vc = calls(vcb, NO); return (CFMutableDictionaryRef)d;
}
CFDictionaryRef CFDictionaryCreate(CFAllocatorRef a, P *k, P *v, CFIndex n, P kcb, P vcb) {
    if (usual(kcb) && usual(vcb)) return (CFDictionaryRef)[[NSDictionary alloc] initWithObjects:(id *)v forKeys:(id *)k count:(NSUInteger)n];
    CFMutableDictionaryRef d = CFDictionaryCreateMutable(a, n, kcb, vcb); for (CFIndex i = 0; i < n; i++) CFDictionaryAddValue(d, k[i], v[i]); return d;
}
Boolean CFDictionaryGetValueIfPresent(CFDictionaryRef d, P k, P *v) {
    struct tab *t = own(d); NSUInteger i; if (t) { BOOL f = find(t, k, &i); if (f && v) *v = t->v[i]; return f; }
    id o = k ? [(NSDictionary *)d objectForKey:(id)k] : nil; if (o && v) *v = o; return o != nil;
}
P CFDictionaryGetValue(CFDictionaryRef d, P k) { P v = NULL; CFDictionaryGetValueIfPresent(d, k, &v); return v; }
Boolean CFDictionaryContainsKey(CFDictionaryRef d, P k) { return CFDictionaryGetValueIfPresent(d, k, NULL); }
void CFDictionarySetValue(CFMutableDictionaryRef d, P k, P v) { struct tab *t = own(d); if (t) put(t, k, v); else if (k && v) [(NSMutableDictionary *)d setObject:(id)v forKey:(id)k]; else if (k) [(NSMutableDictionary *)d removeObjectForKey:(id)k]; }
void CFDictionaryAddValue(CFMutableDictionaryRef d, P k, P v) { if (!CFDictionaryContainsKey(d, k) && (own(d) || v)) CFDictionarySetValue(d, k, v); }
void CFDictionaryReplaceValue(CFMutableDictionaryRef d, P k, P v) { if (CFDictionaryContainsKey(d, k) && (own(d) || v)) CFDictionarySetValue(d, k, v); }
void CFDictionaryRemoveValue(CFMutableDictionaryRef d, P k) { struct tab *t = own(d); if (t) take(t, k); else if (k) [(NSMutableDictionary *)d removeObjectForKey:(id)k]; }
void CFDictionaryGetKeysAndValues(CFDictionaryRef d, P *k, P *v) {
    struct tab *t = own(d); if (t) { list(t, k, v); return; }
    NSUInteger i = 0; for (id key in (NSDictionary *)d) { if (k) k[i] = key; if (v) v[i] = [(NSDictionary *)d objectForKey:key]; i++; }
}
void CFDictionaryApplyFunction(CFDictionaryRef d, void (*f)(P, P, void *), void *c) {
    CFIndex n = CFDictionaryGetCount(d); P *k = malloc((size_t)(2 * n + 1) * sizeof *k); CFDictionaryGetKeysAndValues(d, k, k + n);
    for (CFIndex i = 0; i < n; i++) f(k[i], k[n + i], c);
    free(k);
}

@interface MWCallSet : NSMutableSet { @public struct tab _r; } @end
@implementation MWCallSet
- (void)dealloc { clear(&_r); [super dealloc]; }
- (NSUInteger)count { return _r.n; }
- (id)member:(id)o { NSUInteger i; return find(&_r, o, &i) ? (id)_r.k[i] : nil; }
- (BOOL)containsObject:(id)o { NSUInteger i; return find(&_r, o, &i); }
- (void)addObject:(id)o { NSUInteger i; if (!find(&_r, o, &i)) put(&_r, o, NULL); }
- (void)removeObject:(id)o { take(&_r, o); }
- (void)removeAllObjects { clear(&_r); }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)n { return walk(&_r, s, b, n); }
- (id)copyWithZone:(NSZone *)z { MWCallSet *s = [[MWCallSet alloc] init]; fill(&s->_r, &_r); return s; }
- (id)mutableCopyWithZone:(NSZone *)z { return [self copyWithZone:z]; }
@end
CFMutableSetRef CFSetCreateMutable(CFAllocatorRef a, CFIndex n, P cb) { if (usual(cb)) return (CFMutableSetRef)[[NSMutableSet alloc] init]; MWCallSet *s = [[MWCallSet alloc] init]; s->_r.kc = calls(cb, YES); return (CFMutableSetRef)s; }
CFSetRef CFSetCreate(CFAllocatorRef a, P *v, CFIndex n, P cb) { CFMutableSetRef s = CFSetCreateMutable(a, n, cb); for (CFIndex i = 0; i < n; i++) [(NSMutableSet *)s addObject:(id)v[i]]; return s; }
void CFSetApplyFunction(CFSetRef s, void (*f)(P, void *), void *c) { CFIndex n = CFSetGetCount(s); P *v = malloc((size_t)(n + 1) * sizeof *v); CFSetGetValues(s, v); for (CFIndex i = 0; i < n; i++) f(v[i], c); free(v); }
/* a bag: how many times each value was added */
void *CFBagCreateMutable(CFAllocatorRef a, CFIndex n, P cb) { return CFDictionaryCreateMutable(a, n, cb, NULL); }
CFIndex CFBagGetCountOfValue(void *b, P v) { return (CFIndex)CFDictionaryGetValue(b, v); }
void CFBagAddValue(void *b, P v) { CFDictionarySetValue(b, v, (P)(CFBagGetCountOfValue(b, v) + 1)); }
