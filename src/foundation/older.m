/* older.m — parts of Foundation from its first years that large, long-lived programs (OmniGraffle, BBEdit) still use: mutable
 * collections by key, expressions, notification queues, decimal behaviors, calendars and errors by their C names. */
#include "internal.h"
#include <CoreFoundation/CoreFoundation.h>
#include <limits.h>
#define FSELF [[[self alloc] init] autorelease]

/* ---------------- mutableArrayValueForKey: and its kin: a collection that writes each change back to its owner ----------------
 * ponytail: it reads the owner once, when it is made; programs ask for it anew at each change */
@interface ScionArrayProxy : NSMutableArray { @public id _owner; NSString *_key; BOOL _path; SEL _in, _outOf; } @end
@interface ScionSetProxy : NSMutableSet { @public id _owner; NSString *_key; BOOL _path; } @end
static NSString *cap(NSString *k) { return [k length] ? [[[k substringToIndex:1] uppercaseString] stringByAppendingString:[k substringFromIndex:1]] : k; }
@implementation ScionArrayProxy
- (void)dealloc { [_owner release]; [_key release]; [super dealloc]; }
- (void)_push { if (!_key) return; NSArray *a = [NSArray arrayWithArray:self]; NSMutableArray *m = [NSMutableArray arrayWithArray:a]; if (_path) [_owner setValue:m forKeyPath:_key]; else [_owner setValue:m forKey:_key]; }
- (void)_note:(NSKeyValueChange)c at:(NSUInteger)i done:(BOOL)d { NSIndexSet *s = [NSIndexSet indexSetWithIndex:i]; if (d) [_owner didChange:c valuesAtIndexes:s forKey:_key]; else [_owner willChange:c valuesAtIndexes:s forKey:_key]; }
- (void)insertObject:(id)o atIndex:(NSUInteger)i {
    [super insertObject:o atIndex:i]; if (!_key) return; if (!_in) { [self _push]; return; }
    [self _note:NSKeyValueChangeInsertion at:i done:NO]; ((void (*)(id, SEL, id, NSUInteger))objc_msgSend)(_owner, _in, o, i); [self _note:NSKeyValueChangeInsertion at:i done:YES];
}
- (void)removeObjectAtIndex:(NSUInteger)i {
    [super removeObjectAtIndex:i]; if (!_key) return; if (!_outOf) { [self _push]; return; }
    [self _note:NSKeyValueChangeRemoval at:i done:NO]; ((void (*)(id, SEL, NSUInteger))objc_msgSend)(_owner, _outOf, i); [self _note:NSKeyValueChangeRemoval at:i done:YES];
}
- (void)replaceObjectAtIndex:(NSUInteger)i withObject:(id)o { if (_in && _outOf) { [[o retain] autorelease]; [self removeObjectAtIndex:i]; [self insertObject:o atIndex:i]; } else { [super replaceObjectAtIndex:i withObject:o]; [self _push]; } }
- (void)exchangeObjectAtIndex:(NSUInteger)a withObjectAtIndex:(NSUInteger)b { if (_in) { NSMutableArray *m = [NSMutableArray arrayWithArray:self]; [m exchangeObjectAtIndex:a withObjectAtIndex:b]; [self setArray:m]; return; } [super exchangeObjectAtIndex:a withObjectAtIndex:b]; [self _push]; }
- (void)sortUsingComparator:(NSComparator)c { if (_in) { [self setArray:[self sortedArrayUsingComparator:c]]; return; } [super sortUsingComparator:c]; [self _push]; }
- (void)setArray:(NSArray *)a { if (_in) { [super setArray:[[a copy] autorelease]]; return; } NSString *k = _key; _key = nil; [super setArray:[[a copy] autorelease]]; _key = k; [self _push]; }   /* one change, not one for each object */
- (void)removeAllObjects { if (!_key || _in) [super removeAllObjects]; else [self setArray:@[]]; }
@end
@implementation ScionSetProxy
- (void)dealloc { [_owner release]; [_key release]; [super dealloc]; }
- (void)_push { if (!_key) return; NSMutableSet *m = [NSMutableSet setWithArray:[self allObjects]]; if (_path) [_owner setValue:m forKeyPath:_key]; else [_owner setValue:m forKey:_key]; }
- (void)addObject:(id)o { if ([self containsObject:o]) return; [super addObject:o]; [self _push]; }
- (void)removeObject:(id)o { if (![self containsObject:o]) return; [super removeObject:o]; [self _push]; }
@end
static id array_proxy(id owner, NSString *k, BOOL path) {
    NSArray *now = path ? [owner valueForKeyPath:k] : [owner valueForKey:k]; ScionArrayProxy *p = [[[ScionArrayProxy alloc] init] autorelease]; for (id o in now) [p addObject:o];
    p->_owner = [owner retain]; p->_key = [k copy]; p->_path = path;
    SEL i = NSSelectorFromString([NSString stringWithFormat:@"insertObject:in%@AtIndex:", cap(k)]), r = NSSelectorFromString([NSString stringWithFormat:@"removeObjectFrom%@AtIndex:", cap(k)]);
    if (!path && [owner respondsToSelector:i] && [owner respondsToSelector:r]) { p->_in = i; p->_outOf = r; }
    return p;
}
static id set_proxy(id owner, NSString *k, BOOL path) { ScionSetProxy *p = [[[ScionSetProxy alloc] init] autorelease]; for (id o in path ? [owner valueForKeyPath:k] : [owner valueForKey:k]) [p addObject:o]; p->_owner = [owner retain]; p->_key = [k copy]; p->_path = path; return p; }
@implementation NSObject (ScionMutableKeys)
- (NSMutableArray *)mutableArrayValueForKey:(NSString *)k { return array_proxy(self, k, NO); } - (NSMutableSet *)mutableSetValueForKey:(NSString *)k { return set_proxy(self, k, NO); }
- (NSMutableArray *)mutableArrayValueForKeyPath:(NSString *)k { NSRange d = [k rangeOfString:@"." options:NSBackwardsSearch]; return d.length ? array_proxy([self valueForKeyPath:[k substringToIndex:d.location]], [k substringFromIndex:NSMaxRange(d)], NO) : array_proxy(self, k, NO); }
- (NSMutableSet *)mutableSetValueForKeyPath:(NSString *)k { return set_proxy(self, k, YES); }
@end

/* ---------------- expressions, and predicates that compare two of them ---------------- */
@interface NSExpression : NSObject <NSCopying> { @public NSUInteger _type; id _value; } @end
@implementation NSExpression   /* 0 constant, 1 the object, 2 variable, 3 key path, 14 aggregate */
+ (instancetype)_type:(NSUInteger)t value:(id)v { NSExpression *e = FSELF; e->_type = t; e->_value = [v copy]; return e; }
+ (instancetype)expressionForConstantValue:(id)v { NSExpression *e = FSELF; e->_value = [v retain]; return e; } + (instancetype)expressionForEvaluatedObject { return [self _type:1 value:nil]; }
+ (instancetype)expressionForVariable:(NSString *)n { return [self _type:2 value:n]; } + (instancetype)expressionForKeyPath:(NSString *)k { return [self _type:3 value:k]; } + (instancetype)expressionForAggregate:(NSArray *)a { return [self _type:14 value:a]; }
- (void)dealloc { [_value release]; [super dealloc]; } - (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSUInteger)expressionType { return _type; } - (id)constantValue { return _type == 0 ? _value : nil; } - (NSString *)keyPath { return _type == 3 ? _value : nil; } - (NSString *)variable { return _type == 2 ? _value : nil; } - (id)collection { return _type == 14 ? _value : nil; }
- (id)expressionValueWithObject:(id)o context:(NSMutableDictionary *)c {
    switch (_type) { case 1: return o; case 2: return c[_value]; case 3: return [o valueForKeyPath:_value]; case 14: { NSMutableArray *a = [NSMutableArray array]; for (id e in _value) [a addObject:[e isKindOfClass:[NSExpression class]] ? [e expressionValueWithObject:o context:c] ?: [NSNull null] : e]; return a; } }
    return _value;
}
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[NSExpression class]] && ((NSExpression *)o)->_type == _type && (((NSExpression *)o)->_value == _value || [((NSExpression *)o)->_value isEqual:_value]); } - (NSUInteger)hash { return [_value hash] + _type; }
- (NSString *)description { return _type == 1 ? @"SELF" : _type == 2 ? [@"$" stringByAppendingString:_value] : _type == 3 ? _value : [_value isKindOfClass:[NSString class]] ? [NSString stringWithFormat:@"\"%@\"", _value] : _value ? [_value description] : @"nil"; }
@end
@interface NSComparisonPredicate : NSPredicate { NSExpression *_l, *_r; NSUInteger _mod, _op, _opt; SEL _custom; } @end
@implementation NSComparisonPredicate
- (instancetype)initWithLeftExpression:(NSExpression *)l rightExpression:(NSExpression *)r modifier:(NSUInteger)m type:(NSUInteger)t options:(NSUInteger)o { _l = [l retain]; _r = [r retain]; _mod = m; _op = t; _opt = o; return self; }
- (instancetype)initWithLeftExpression:(NSExpression *)l rightExpression:(NSExpression *)r customSelector:(SEL)s { _l = [l retain]; _r = [r retain]; _op = 11; _custom = s; return self; }
+ (instancetype)predicateWithLeftExpression:(NSExpression *)l rightExpression:(NSExpression *)r modifier:(NSUInteger)m type:(NSUInteger)t options:(NSUInteger)o { return [[[self alloc] initWithLeftExpression:l rightExpression:r modifier:m type:t options:o] autorelease]; }
+ (instancetype)predicateWithLeftExpression:(NSExpression *)l rightExpression:(NSExpression *)r customSelector:(SEL)s { return [[[self alloc] initWithLeftExpression:l rightExpression:r customSelector:s] autorelease]; }
- (void)dealloc { [_l release]; [_r release]; [super dealloc]; }
- (NSExpression *)leftExpression { return _l; } - (NSExpression *)rightExpression { return _r; } - (NSUInteger)comparisonPredicateModifier { return _mod; } - (NSUInteger)predicateOperatorType { return _op; } - (NSUInteger)options { return _opt; } - (SEL)customSelector { return _custom; }
- (NSString *)_op { static NSString *const n[] = {@"<", @"<=", @">", @">=", @"==", @"!=", @"MATCHES", @"LIKE", @"BEGINSWITH", @"ENDSWITH", @"IN"}; NSString *o = _op < 11 ? n[_op] : _op == 99 ? @"CONTAINS" : _op == 100 ? @"BETWEEN" : @"=="; NSUInteger f = _opt & 3; return f ? [o stringByAppendingString:f == 1 ? @"[c]" : f == 2 ? @"[d]" : @"[cd]"] : o; }
- (BOOL)_test:(id)a with:(id)b {
    if (_op == 11) return ((BOOL (*)(id, SEL, id))objc_msgSend)(a, _custom, b);
    if (_op == 100) return [b count] == 2 && [a compare:b[0]] != NSOrderedAscending && [a compare:b[1]] != NSOrderedDescending;
    return [[NSPredicate predicateWithFormat:[NSString stringWithFormat:@"%%@ %@ %%@", [self _op]] argumentArray:@[a ?: [NSNull null], b ?: [NSNull null]]] evaluateWithObject:nil];
}
- (BOOL)evaluateWithObject:(id)o { return [self evaluateWithObject:o substitutionVariables:nil]; }
- (BOOL)evaluateWithObject:(id)o substitutionVariables:(NSDictionary *)v {
    NSMutableDictionary *c = [NSMutableDictionary dictionaryWithDictionary:v ?: @{}]; id a = [_l expressionValueWithObject:o context:c], b = [_r expressionValueWithObject:o context:c];
    if (!_mod) return [self _test:a with:b];
    for (id x in a) if ([self _test:x with:b] == (_mod == 2)) return _mod == 2;   /* 1 all, 2 any */
    return _mod == 1;
}
- (NSString *)predicateFormat { return [NSString stringWithFormat:@"%@%@ %@ %@", _mod == 1 ? @"ALL " : _mod == 2 ? @"ANY " : @"", _l, [self _op], _r]; } - (NSString *)description { return [self predicateFormat]; }
@end

/* ---------------- notifications for later, the same ones once ---------------- */
@interface NSNotificationQueue : NSObject { NSNotificationCenter *_center; NSMutableArray *_wait; } @end
@implementation NSNotificationQueue
+ (instancetype)defaultQueue { NSMutableDictionary *t = [[NSThread currentThread] threadDictionary]; id q = t[@"scion.notificationQueue"]; if (!q) { q = [[[self alloc] initWithNotificationCenter:[NSNotificationCenter defaultCenter]] autorelease]; t[@"scion.notificationQueue"] = q; } return q; }
- (instancetype)init { return [self initWithNotificationCenter:[NSNotificationCenter defaultCenter]]; } - (instancetype)initWithNotificationCenter:(NSNotificationCenter *)c { _center = [c retain]; _wait = [[NSMutableArray alloc] init]; return self; } - (void)dealloc { [_center release]; [_wait release]; [super dealloc]; }
- (void)dequeueNotificationsMatching:(NSNotification *)n coalesceMask:(NSUInteger)m {
    if (!m) return;
    for (NSUInteger i = [_wait count]; i--;) { NSNotification *w = _wait[i]; if ((!(m & 1) || [[w name] isEqual:[n name]]) && (!(m & 2) || [w object] == [n object])) [_wait removeObjectAtIndex:i]; }
}
- (void)enqueueNotification:(NSNotification *)n postingStyle:(NSUInteger)s { [self enqueueNotification:n postingStyle:s coalesceMask:3 forModes:nil]; }
- (void)enqueueNotification:(NSNotification *)n postingStyle:(NSUInteger)s coalesceMask:(NSUInteger)m forModes:(NSArray *)modes {
    [self dequeueNotificationsMatching:n coalesceMask:m]; if (s == 3) { [_center postNotification:n]; return; }   /* now */
    [_wait addObject:n]; [self performSelector:@selector(_flush) withObject:nil afterDelay:0 inModes:modes ?: @[NSDefaultRunLoopMode]];
}
- (void)_flush { NSArray *now = [[_wait copy] autorelease]; [_wait removeAllObjects]; for (NSNotification *n in now) [_center postNotification:n]; }
@end

/* ---------------- how a decimal rounds, and what it does with what has no answer ---------------- */
@interface NSDecimalNumberHandler : NSObject { NSUInteger _mode; short _scale; BOOL _exact, _over, _under, _zero; } @end
@implementation NSDecimalNumberHandler
+ (instancetype)defaultDecimalNumberHandler { static id h; return h ?: (h = [[self alloc] initWithRoundingMode:NSRoundPlain scale:NSDecimalNoScale raiseOnExactness:NO raiseOnOverflow:YES raiseOnUnderflow:YES raiseOnDivideByZero:YES]); }
- (instancetype)initWithRoundingMode:(NSUInteger)m scale:(short)s raiseOnExactness:(BOOL)e raiseOnOverflow:(BOOL)o raiseOnUnderflow:(BOOL)u raiseOnDivideByZero:(BOOL)z { _mode = m; _scale = s; _exact = e; _over = o; _under = u; _zero = z; return self; }
+ (instancetype)decimalNumberHandlerWithRoundingMode:(NSUInteger)m scale:(short)s raiseOnExactness:(BOOL)e raiseOnOverflow:(BOOL)o raiseOnUnderflow:(BOOL)u raiseOnDivideByZero:(BOOL)z { return [[[self alloc] initWithRoundingMode:m scale:s raiseOnExactness:e raiseOnOverflow:o raiseOnUnderflow:u raiseOnDivideByZero:z] autorelease]; }
- (NSRoundingMode)roundingMode { return _mode; } - (short)scale { return _scale; }
- (NSDecimalNumber *)exceptionDuringOperation:(SEL)op error:(NSCalculationError)e leftOperand:(NSDecimalNumber *)l rightOperand:(NSDecimalNumber *)r {
    if ((e == NSCalculationLossOfPrecision && _exact) || (e == NSCalculationOverflow && _over) || (e == NSCalculationUnderflow && _under) || (e == NSCalculationDivideByZero && _zero)) [NSException raise:e == NSCalculationDivideByZero ? @"NSDecimalNumberDivideByZeroException" : e == NSCalculationOverflow ? @"NSDecimalNumberOverflowException" : e == NSCalculationUnderflow ? @"NSDecimalNumberUnderflowException" : @"NSDecimalNumberExactnessException" format:@"-[NSDecimalNumber %@]", NSStringFromSelector(op)];
    return e == NSCalculationLossOfPrecision ? nil : e == NSCalculationUnderflow ? [NSDecimalNumber zero] : [NSDecimalNumber notANumber];
}
@end
@implementation NSDecimalNumber (ScionBehaviors)
- (NSDecimalNumber *)decimalNumberByRoundingAccordingToBehavior:(id)b { NSDecimal d = [self decimalValue], r; NSDecimalRound(&r, &d, b ? [b scale] : NSDecimalNoScale, b ? [b roundingMode] : NSRoundPlain); return [NSDecimalNumber decimalNumberWithDecimal:r]; }
@end

/* ---------------- smaller things ---------------- */
@implementation NSArray (ScionOlder)
- (id)firstObjectCommonWithArray:(NSArray *)a { for (id o in self) if ([a containsObject:o]) return o; return nil; }
- (NSUInteger)indexOfObjectIdenticalTo:(id)o inRange:(NSRange)r { for (NSUInteger i = r.location; i < NSMaxRange(r); i++) if (self[i] == o) return i; return NSNotFound; }
- (NSArray *)pathsMatchingExtensions:(NSArray *)e { NSMutableArray *r = [NSMutableArray array]; for (NSString *p in self) if ([e containsObject:[p pathExtension]]) [r addObject:p]; return r; }
@end
@implementation NSMutableIndexSet (ScionOlder) - (void)shiftIndexesStartingAtIndex:(NSUInteger)at by:(NSInteger)by {
    if (!by) return; NSIndexSet *was = [[self copy] autorelease]; [self removeAllIndexes];
    for (NSUInteger i = [was firstIndex]; i != NSNotFound; i = [was indexGreaterThanIndex:i]) if (i < at) { if (by > 0 || i < at - MIN(at, (NSUInteger)-by)) [self addIndex:i]; } else [self addIndex:(NSUInteger)((NSInteger)i + by)];
} @end
@implementation NSDictionary (ScionOlder)
+ (id)sharedKeySetForKeys:(NSArray *)k { return [[k copy] autorelease]; }
- (void)enumerateKeysAndObjectsWithOptions:(NSEnumerationOptions)o usingBlock:(void (^)(id, id, BOOL *))b { [self enumerateKeysAndObjectsUsingBlock:b]; }
@end
@implementation NSMutableSet (ScionOlder) - (void)setSet:(NSSet *)s { s = [[s copy] autorelease]; [self removeAllObjects]; [self unionSet:s]; } @end
@implementation NSMutableDictionary (ScionOlder) + (instancetype)dictionaryWithSharedKeySet:(id)s { return [self dictionary]; } @end
@implementation NSString (ScionOlder)
+ (instancetype)stringWithContentsOfURL:(NSURL *)u { return [self stringWithContentsOfURL:u usedEncoding:NULL error:NULL]; } - (instancetype)initWithContentsOfURL:(NSURL *)u { [self release]; return [[[self class] stringWithContentsOfURL:u] retain]; }
+ (instancetype)stringWithContentsOfURL:(NSURL *)u usedEncoding:(NSStringEncoding *)e error:(NSError **)err { return [[[self alloc] initWithContentsOfURL:u usedEncoding:e error:err] autorelease]; }
- (instancetype)initWithCStringNoCopy:(char *)c length:(NSUInteger)n freeWhenDone:(BOOL)f { id s = [self initWithBytes:c length:n encoding:NSMacOSRomanStringEncoding]; if (f) free(c); return s; }
- (instancetype)initWithCharactersNoCopy:(unichar *)c length:(NSUInteger)n deallocator:(void (^)(unichar *, NSUInteger))d { id s = [self initWithCharacters:c length:n]; if (d) d(c, n); return s; }
@end
@implementation NSFileManager (ScionOlder)
- (BOOL)isDeletableFileAtPath:(NSString *)p { return [self isWritableFileAtPath:[p stringByDeletingLastPathComponent]]; } + (instancetype)fileManagerWithAuthorization:(id)a { return [self defaultManager]; }
@end
@implementation NSData (ScionOlder) - (instancetype)initWithContentsOfMappedFile:(NSString *)p { return [self initWithContentsOfFile:p]; } @end

/* ---------------- Core Foundation: calendars, errors, tables ---------------- */
#define C(c) ((NSCalendar *)(c))
extern const void *CFCalendarCreateWithIdentifier(CFAllocatorRef, CFStringRef);
const void *CFCalendarCreateWithIdentifier(CFAllocatorRef a, CFStringRef i) { return [[NSCalendar alloc] initWithCalendarIdentifier:(NSString *)i]; }
void CFCalendarSetTimeZone(const void *c, CFTimeZoneRef z) { [C(c) setTimeZone:(NSTimeZone *)z]; }
/* "yMdHms" and one number for each letter */
static BOOL part(char k, NSCalendarUnit *u) { switch (k) { case 'G': *u = NSCalendarUnitEra; break; case 'y': *u = NSCalendarUnitYear; break; case 'M': *u = NSCalendarUnitMonth; break; case 'd': *u = NSCalendarUnitDay; break; case 'H': case 'h': *u = NSCalendarUnitHour; break; case 'm': *u = NSCalendarUnitMinute; break; case 's': *u = NSCalendarUnitSecond; break; case 'E': *u = NSCalendarUnitWeekday; break; case 'w': *u = NSCalendarUnitWeekOfYear; break; default: return NO; } return YES; }
Boolean CFCalendarComposeAbsoluteTime(const void *c, CFAbsoluteTime *t, const char *d, ...) { NSDateComponents *x = [[[NSDateComponents alloc] init] autorelease]; NSCalendarUnit u; va_list a; va_start(a, d); for (; *d; d++) if (part(*d, &u)) [x setValue:va_arg(a, int) forComponent:u]; va_end(a); NSDate *r = [C(c) dateFromComponents:x]; if (r) *t = [r timeIntervalSinceReferenceDate]; return r != nil; }
Boolean CFCalendarDecomposeAbsoluteTime(const void *c, CFAbsoluteTime t, const char *d, ...) { NSDate *when = [NSDate dateWithTimeIntervalSinceReferenceDate:t]; NSCalendarUnit u; va_list a; va_start(a, d); for (; *d; d++) if (part(*d, &u)) *va_arg(a, int *) = (int)[C(c) component:u fromDate:when]; va_end(a); return true; }
Boolean CFCalendarAddComponents(const void *c, CFAbsoluteTime *t, CFOptionFlags o, const char *d, ...) { NSDateComponents *x = [[[NSDateComponents alloc] init] autorelease]; NSCalendarUnit u; va_list a; va_start(a, d); for (; *d; d++) if (part(*d, &u)) [x setValue:va_arg(a, int) forComponent:u]; va_end(a); NSDate *r = [C(c) dateByAddingComponents:x toDate:[NSDate dateWithTimeIntervalSinceReferenceDate:*t] options:o]; if (r) *t = [r timeIntervalSinceReferenceDate]; return r != nil; }
CFErrorRef CFErrorCreate(CFAllocatorRef a, CFStringRef d, CFIndex c, CFDictionaryRef i) { return (CFErrorRef)[[NSError alloc] initWithDomain:(NSString *)d code:c userInfo:(NSDictionary *)i]; }
CFErrorRef CFErrorCreateWithUserInfoKeysAndValues(CFAllocatorRef a, CFStringRef d, CFIndex c, const void *const *k, const void *const *v, CFIndex n) { return CFErrorCreate(a, d, c, (CFDictionaryRef)[NSDictionary dictionaryWithObjects:(id *)(void *)v forKeys:(id *)(void *)k count:(NSUInteger)n]); }
CFStringRef CFLocaleGetIdentifier(CFLocaleRef l) { return (CFStringRef)[(NSLocale *)l localeIdentifier]; } CFTimeZoneRef CFTimeZoneCreateWithName(CFAllocatorRef a, CFStringRef n, Boolean abbr) { return (CFTimeZoneRef)[(abbr ? [NSTimeZone timeZoneWithAbbreviation:(NSString *)n] ?: [NSTimeZone timeZoneWithName:(NSString *)n] : [NSTimeZone timeZoneWithName:(NSString *)n]) retain]; }
CFMutableDataRef CFDataCreateMutableCopy(CFAllocatorRef a, CFIndex max, CFDataRef d) { return (CFMutableDataRef)[(NSData *)d mutableCopy]; } void CFDataDeleteBytes(CFMutableDataRef d, CFRange r) { [(NSMutableData *)d replaceBytesInRange:NSMakeRange((NSUInteger)r.location, (NSUInteger)r.length) withBytes:NULL length:0]; }
void CFArrayExchangeValuesAtIndices(CFMutableArrayRef a, CFIndex i, CFIndex j) { [(NSMutableArray *)a exchangeObjectAtIndex:(NSUInteger)i withObjectAtIndex:(NSUInteger)j]; } const void *CFSetGetValue(CFSetRef s, const void *v) { return [(NSSet *)s member:(id)v]; } void CFSetSetValue(CFMutableSetRef s, const void *v) { [(NSMutableSet *)s removeObject:(id)v]; [(NSMutableSet *)s addObject:(id)v]; }
CFStringRef CFCopyTypeIDDescription(CFTypeID t) { return (CFStringRef)[[NSString stringWithUTF8String:class_getName((Class)t)] retain]; } const unsigned char *CFStringGetPascalStringPtr(CFStringRef s, uint32_t e) { return NULL; }   /* (callers copy the bytes then) */
uint32_t CFStringGetFastestEncoding(CFStringRef s) { return kCFStringEncodingUTF16; } uint32_t CFStringGetSmallestEncoding(CFStringRef s) { return [(NSString *)s canBeConvertedToEncoding:NSASCIIStringEncoding] ? kCFStringEncodingASCII : kCFStringEncodingUTF8; } Boolean CFURLCanBeDecomposed(CFURLRef u) { return [[(NSURL *)u absoluteString] rangeOfString:@":/"].length != 0; }
NSString *NSOpenStepRootDirectory(void) { return @"/"; } void *NSAllocateMemoryPages(NSUInteger n) { return calloc(1, (n + 16383) & ~16383ul); } void NSDeallocateMemoryPages(void *p, NSUInteger n) { free(p); }

/* there is no Spotlight index here: a search does not start, and startQuery says so */
@interface NSMetadataQuery : NSObject @property (copy) NSPredicate *predicate; @property (copy) NSArray *sortDescriptors, *searchScopes, *valueListAttributes, *groupingAttributes, *searchItems; @property double notificationBatchingInterval; @property (retain) NSOperationQueue *operationQueue; @property (assign) id delegate; @end
@implementation NSMetadataQuery
- (void)dealloc { [_predicate release]; [_sortDescriptors release]; [_searchScopes release]; [_valueListAttributes release]; [_groupingAttributes release]; [_searchItems release]; [_operationQueue release]; [super dealloc]; }
- (BOOL)startQuery { return NO; } - (void)stopQuery { } - (void)disableUpdates { } - (void)enableUpdates { }
- (BOOL)isStarted { return NO; } - (BOOL)isGathering { return NO; } - (BOOL)isStopped { return YES; }
- (NSUInteger)resultCount { return 0; } - (NSArray *)results { return @[]; } - (id)resultAtIndex:(NSUInteger)i { return nil; } - (NSUInteger)indexOfResult:(id)r { return NSNotFound; }
- (NSDictionary *)valueLists { return @{}; } - (NSArray *)groupedResults { return @[]; } - (void)enumerateResultsUsingBlock:(void (^)(id, NSUInteger, BOOL *))b { }
@end
