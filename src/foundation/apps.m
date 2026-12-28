/* apps.m — the parts of Foundation that editors and terminals (TextMate, iTerm2, BBEdit) ask for beyond the everyday ones: compound
 * predicates, condition locks, pointer arrays, URL protocols, script commands, user notifications, background activities, a
 * streaming XML parser, relative dates, index-set searches. */
#include "internal.h"
#define FSELF [[[self alloc] init] autorelease]

/* ---------------- arrays, sets and dictionaries: searches by block and by index set ---------------- */
@implementation NSArray (ScionSearch)
- (NSIndexSet *)indexesOfObjectsWithOptions:(NSEnumerationOptions)o passingTest:(BOOL (^)(id, NSUInteger, BOOL *))t { return [self indexesOfObjectsAtIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, [self count])] options:o passingTest:t]; }
- (NSIndexSet *)indexesOfObjectsPassingTest:(BOOL (^)(id, NSUInteger, BOOL *))t { return [self indexesOfObjectsWithOptions:0 passingTest:t]; }
- (NSIndexSet *)indexesOfObjectsAtIndexes:(NSIndexSet *)s options:(NSEnumerationOptions)o passingTest:(BOOL (^)(id, NSUInteger, BOOL *))t {
    NSMutableIndexSet *r = [NSMutableIndexSet indexSet]; BOOL stop = NO, back = (o & NSEnumerationReverse) != 0;
    for (NSUInteger i = back ? [s lastIndex] : [s firstIndex]; i != NSNotFound && !stop; i = back ? [s indexLessThanIndex:i] : [s indexGreaterThanIndex:i]) if (t(self[i], i, &stop)) [r addIndex:i];
    return r;
}
- (NSUInteger)indexOfObjectAtIndexes:(NSIndexSet *)s options:(NSEnumerationOptions)o passingTest:(BOOL (^)(id, NSUInteger, BOOL *))t {
    __block NSUInteger r = NSNotFound; [self enumerateObjectsAtIndexes:s options:o usingBlock:^(id v, NSUInteger i, BOOL *stop) { if (t(v, i, stop)) { r = i; *stop = YES; } }]; return r;
}
- (NSArray *)objectsAtIndexes:(NSIndexSet *)s { NSMutableArray *r = [NSMutableArray arrayWithCapacity:[s count]]; for (NSUInteger i = [s firstIndex]; i != NSNotFound; i = [s indexGreaterThanIndex:i]) [r addObject:self[i]]; return r; }
- (void)enumerateObjectsAtIndexes:(NSIndexSet *)s options:(NSEnumerationOptions)o usingBlock:(void (^)(id, NSUInteger, BOOL *))b {
    BOOL stop = NO, back = (o & NSEnumerationReverse) != 0;
    for (NSUInteger i = back ? [s lastIndex] : [s firstIndex]; i != NSNotFound && !stop; i = back ? [s indexLessThanIndex:i] : [s indexGreaterThanIndex:i]) b(self[i], i, &stop);
}
@end
@implementation NSMutableArray (ScionSearch)
- (void)insertObjects:(NSArray *)a atIndexes:(NSIndexSet *)s { NSUInteger k = 0; for (NSUInteger i = [s firstIndex]; i != NSNotFound; i = [s indexGreaterThanIndex:i]) [self insertObject:a[k++] atIndex:i]; }
- (void)replaceObjectsAtIndexes:(NSIndexSet *)s withObjects:(NSArray *)a { NSUInteger k = 0; for (NSUInteger i = [s firstIndex]; i != NSNotFound; i = [s indexGreaterThanIndex:i]) [self replaceObjectAtIndex:i withObject:a[k++]]; }
@end
@implementation NSDictionary (ScionSearch)
- (NSArray *)objectsForKeys:(NSArray *)k notFoundMarker:(id)m { NSMutableArray *r = [NSMutableArray arrayWithCapacity:[k count]]; for (id x in k) [r addObject:self[x] ?: m]; return r; }
- (NSSet *)keysOfEntriesWithOptions:(NSEnumerationOptions)o passingTest:(BOOL (^)(id, id, BOOL *))t { NSMutableSet *r = [NSMutableSet set]; BOOL stop = NO; for (id k in [self allKeys]) { if (t(k, self[k], &stop)) [r addObject:k]; if (stop) break; } return r; }
- (NSSet *)keysOfEntriesPassingTest:(BOOL (^)(id, id, BOOL *))t { return [self keysOfEntriesWithOptions:0 passingTest:t]; }
@end
@implementation NSSet (ScionSearch)
- (NSSet *)setByAddingObjectsFromArray:(NSArray *)a { NSMutableSet *s = [[self mutableCopy] autorelease]; [s addObjectsFromArray:a]; return s; }
- (NSSet *)objectsPassingTest:(BOOL (^)(id, BOOL *))t { NSMutableSet *r = [NSMutableSet set]; BOOL stop = NO; for (id x in self) { if (t(x, &stop)) [r addObject:x]; if (stop) break; } return r; }
@end

/* ---------------- predicates put together ---------------- */
@interface NSCompoundPredicate : NSPredicate { NSUInteger _type; NSArray *_subs; }
+ (instancetype)andPredicateWithSubpredicates:(NSArray *)a; + (instancetype)orPredicateWithSubpredicates:(NSArray *)a; + (instancetype)notPredicateWithSubpredicate:(NSPredicate *)p; @end
@implementation NSCompoundPredicate   /* 0 not, 1 and, 2 or */
- (instancetype)initWithType:(NSUInteger)t subpredicates:(NSArray *)a { _type = t; _subs = [a copy]; return self; }
+ (instancetype)andPredicateWithSubpredicates:(NSArray *)a { return [[[self alloc] initWithType:1 subpredicates:a] autorelease]; }
+ (instancetype)orPredicateWithSubpredicates:(NSArray *)a { return [[[self alloc] initWithType:2 subpredicates:a] autorelease]; }
+ (instancetype)notPredicateWithSubpredicate:(NSPredicate *)p { return [[[self alloc] initWithType:0 subpredicates:@[p]] autorelease]; }
- (void)dealloc { [_subs release]; [super dealloc]; }
- (NSUInteger)compoundPredicateType { return _type; }
- (NSArray *)subpredicates { return _subs; }
- (BOOL)evaluateWithObject:(id)o { return [self evaluateWithObject:o substitutionVariables:nil]; }
- (BOOL)evaluateWithObject:(id)o substitutionVariables:(NSDictionary *)v {
    for (NSPredicate *p in _subs) if ([p evaluateWithObject:o substitutionVariables:v] != (_type == 1)) return _type == 2;
    return _type != 2;
}
- (NSString *)predicateFormat {
    if (!_type) return [NSString stringWithFormat:@"NOT %@", [_subs[0] predicateFormat]];
    NSMutableArray *f = [NSMutableArray array]; for (NSPredicate *p in _subs) [f addObject:[p isKindOfClass:[NSCompoundPredicate class]] ? [NSString stringWithFormat:@"(%@)", [p predicateFormat]] : [p predicateFormat]];
    return [f count] ? [f componentsJoinedByString:_type == 1 ? @" AND " : @" OR "] : _type == 1 ? @"TRUEPREDICATE" : @"FALSEPREDICATE";
}
- (NSString *)description { return [self predicateFormat]; }
@end

/* ---------------- threads ---------------- */
@interface NSConditionLock : NSObject { NSCondition *_c; NSInteger _v; BOOL _held; } @property (copy) NSString *name; @end
@implementation NSConditionLock
- (instancetype)init { return [self initWithCondition:0]; }
- (instancetype)initWithCondition:(NSInteger)v { _c = [[NSCondition alloc] init]; _v = v; return self; }
- (void)dealloc { [_c release]; [_name release]; [super dealloc]; }
- (NSInteger)condition { return _v; }
- (BOOL)_take:(BOOL)any when:(NSInteger)v before:(NSDate *)d {
    [_c lock]; BOOL ok = YES;
    while (ok && (_held || !(any || _v == v))) { if (d) ok = [_c waitUntilDate:d]; else [_c wait]; }
    if (ok) _held = YES;
    [_c unlock]; return ok;
}
- (void)_give:(BOOL)set value:(NSInteger)v { [_c lock]; if (set) _v = v; _held = NO; [_c broadcast]; [_c unlock]; }
- (void)lock { [self _take:YES when:0 before:nil]; } - (void)unlock { [self _give:NO value:0]; }
- (void)lockWhenCondition:(NSInteger)v { [self _take:NO when:v before:nil]; } - (void)unlockWithCondition:(NSInteger)v { [self _give:YES value:v]; }
- (BOOL)tryLock { return [self _take:YES when:0 before:[NSDate date]]; } - (BOOL)tryLockWhenCondition:(NSInteger)v { return [self _take:NO when:v before:[NSDate date]]; }
- (BOOL)lockBeforeDate:(NSDate *)d { return [self _take:YES when:0 before:d]; } - (BOOL)lockWhenCondition:(NSInteger)v beforeDate:(NSDate *)d { return [self _take:NO when:v before:d]; }
@end
@interface NSBackgroundActivityScheduler : NSObject { NSTimer *_t; void (^_b)(void (^)(NSInteger)); }
@property (copy) NSString *identifier; @property NSTimeInterval interval, tolerance; @property BOOL repeats; @property NSInteger qualityOfService; @property (readonly) BOOL shouldDefer; @end
@implementation NSBackgroundActivityScheduler   /* a timer on the main thread that runs the work elsewhere */
- (instancetype)initWithIdentifier:(NSString *)i { _identifier = [i copy]; _interval = 600; return self; }
- (void)dealloc { [self invalidate]; [_identifier release]; [super dealloc]; }
- (BOOL)shouldDefer { return NO; }
- (void)scheduleWithBlock:(void (^)(void (^)(NSInteger)))b { [self invalidate]; _b = [b copy]; _t = [[NSTimer timerWithTimeInterval:MAX(_interval, 1) target:self selector:@selector(_fire:) userInfo:nil repeats:_repeats] retain]; [[NSRunLoop mainRunLoop] addTimer:_t forMode:NSRunLoopCommonModes]; }
- (void)_fire:(NSTimer *)t { void (^b)(void (^)(NSInteger)) = [[_b retain] autorelease]; [[[[NSOperationQueue alloc] init] autorelease] addOperationWithBlock:^{ b(^(NSInteger r) {}); }]; }
- (void)invalidate { [_t invalidate]; [_t release]; _t = nil; [_b release]; _b = nil; }
@end

/* ---------------- containers of pointers ---------------- */
@interface NSPointerArray : NSObject <NSCopying, NSFastEnumeration> { void **_p; NSUInteger _n, _opt; } @end
id objc_storeWeak(id *, id); id objc_loadWeakRetained(id *); void objc_destroyWeak(id *);
@implementation NSPointerArray   /* weak (5) and strong (0) objects, or plain pointers */
+ (instancetype)weakObjectsPointerArray { return [[[self alloc] initWithOptions:5] autorelease]; } + (instancetype)strongObjectsPointerArray { return [[[self alloc] initWithOptions:0] autorelease]; } + (instancetype)pointerArrayWithOptions:(NSUInteger)o { return [[[self alloc] initWithOptions:o] autorelease]; }
- (instancetype)initWithOptions:(NSUInteger)o { _opt = o; return self; }
- (void)dealloc { [self setCount:0]; free(_p); [super dealloc]; }
#define WEAKP ((_opt & 0xff) == 5)
- (NSUInteger)count { return _n; }
- (void)_put:(void *)v at:(NSUInteger)i { id *cell = (id *)&_p[i]; if (WEAKP) { id *box = calloc(1, 8); objc_storeWeak(box, (id)v); *(id **)cell = box; } else *cell = (_opt & 0xff) ? (id)v : [(id)v retain]; }
- (void)_drop:(NSUInteger)i { if (WEAKP) { objc_destroyWeak(_p[i]); free(_p[i]); } else if (!(_opt & 0xff)) [(id)_p[i] release]; }
- (void *)pointerAtIndex:(NSUInteger)i { if (i >= _n) mw_raise("NSRangeException", "pointerAtIndex: index out of bounds"); return WEAKP ? [objc_loadWeakRetained(_p[i]) autorelease] : _p[i]; }
- (void)insertPointer:(void *)v atIndex:(NSUInteger)i { _p = realloc(_p, (_n + 1) * 8); memmove(_p + i + 1, _p + i, (_n - i) * 8); [self _put:v at:i]; _n++; }
- (void)addPointer:(void *)v { [self insertPointer:v atIndex:_n]; }
- (void)removePointerAtIndex:(NSUInteger)i { [self _drop:i]; memmove(_p + i, _p + i + 1, (_n - i - 1) * 8); _n--; }
- (void)replacePointerAtIndex:(NSUInteger)i withPointer:(void *)v { [self _drop:i]; [self _put:v at:i]; }
- (void)setCount:(NSUInteger)n { while (_n > n) [self removePointerAtIndex:_n - 1]; while (_n < n) [self addPointer:NULL]; }
- (void)compact { for (NSUInteger i = _n; i--;) if (![self pointerAtIndex:i]) [self removePointerAtIndex:i]; }
- (NSArray *)allObjects { NSMutableArray *a = [NSMutableArray array]; for (NSUInteger i = 0; i < _n; i++) { id v = (id)[self pointerAtIndex:i]; if (v) [a addObject:v]; } return a; }
- (id)copyWithZone:(NSZone *)z { NSPointerArray *a = [[NSPointerArray alloc] initWithOptions:_opt]; for (NSUInteger i = 0; i < _n; i++) [a addPointer:[self pointerAtIndex:i]]; return a; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)max {
    static unsigned long same; NSUInteger k = 0; while (s->state < _n && k < max) b[k++] = (id)[self pointerAtIndex:s->state++]; s->itemsPtr = b; s->mutationsPtr = &same; return k;
}
@end

/* ---------------- loading by schemes of the program's own ---------------- */
@interface NSURLProtocol : NSObject { NSURLRequest *_request; id _client, _cached; } @end
static NSMutableArray *protocols;
@implementation NSURLProtocol
+ (BOOL)registerClass:(Class)c { if (![c isSubclassOfClass:[NSURLProtocol class]]) return NO; if (!protocols) protocols = [[NSMutableArray alloc] init]; [protocols insertObject:c atIndex:0]; return YES; }
+ (void)unregisterClass:(Class)c { [protocols removeObject:c]; }
+ (Class)_scionClassForRequest:(NSURLRequest *)r { for (Class c in protocols) if ([c canInitWithRequest:r]) return c; return nil; }
+ (BOOL)canInitWithRequest:(NSURLRequest *)r { return NO; } + (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r { return r; }
+ (BOOL)requestIsCacheEquivalent:(NSURLRequest *)a toRequest:(NSURLRequest *)b { return [[a URL] isEqual:[b URL]]; }
static NSMapTable *request_props(void) { static NSMapTable *t; if (!t) t = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality valueOptions:0 capacity:8]; return t; }
+ (id)propertyForKey:(NSString *)k inRequest:(NSURLRequest *)r { return [[request_props() objectForKey:r] objectForKey:k]; }
+ (void)setProperty:(id)v forKey:(NSString *)k inRequest:(NSMutableURLRequest *)r { NSMutableDictionary *d = [request_props() objectForKey:r]; if (!d) { d = [NSMutableDictionary dictionary]; [request_props() setObject:d forKey:r]; } d[k] = v; }
+ (void)removePropertyForKey:(NSString *)k inRequest:(NSMutableURLRequest *)r { [[request_props() objectForKey:r] removeObjectForKey:k]; }
- (instancetype)initWithRequest:(NSURLRequest *)r cachedResponse:(id)c client:(id)cl { _request = [r copy]; _cached = [c retain]; _client = [cl retain]; return self; }
- (void)dealloc { [_request release]; [_cached release]; [_client release]; [super dealloc]; }
- (NSURLRequest *)request { return _request; } - (id)client { return _client; } - (id)cachedResponse { return _cached; } - (void)startLoading {} - (void)stopLoading {}
@end

/* ---------------- AppleScript commands (nothing sends them here: the classes are there to build on) ---------------- */
@interface NSScriptCommand : NSObject <NSCoding> { id _def; } @property (retain) id directParameter, receiversSpecifier; @property (copy) NSDictionary *arguments; @property NSInteger scriptErrorNumber; @property (copy) NSString *scriptErrorString; @end
@implementation NSScriptCommand
+ (NSScriptCommand *)currentCommand { return nil; }
- (instancetype)initWithCommandDescription:(id)d { _def = [d retain]; return self; } - (instancetype)initWithCoder:(NSCoder *)c { return self; } - (void)encodeWithCoder:(NSCoder *)c {}
- (void)dealloc { [_def release]; [_directParameter release]; [_receiversSpecifier release]; [_arguments release]; [_scriptErrorString release]; [super dealloc]; }
- (id)commandDescription { return _def; } - (NSDictionary *)evaluatedArguments { return _arguments; } - (id)evaluatedReceivers { return nil; } - (id)performDefaultImplementation { return nil; } - (id)executeCommand { return [self performDefaultImplementation]; }
- (void)suspendExecution {} - (void)resumeExecutionWithResult:(id)r {} - (BOOL)isWellFormed { return YES; } - (id)appleEvent { return nil; }
@end
@interface NSScriptSuiteRegistry : NSObject @end
@implementation NSScriptSuiteRegistry
+ (instancetype)sharedScriptSuiteRegistry { static id s; if (!s) s = [[self alloc] init]; return s; } + (void)setSharedScriptSuiteRegistry:(id)r {}
- (NSArray *)suiteNames { return @[]; } - (void)loadSuitesFromBundle:(NSBundle *)b {} - (id)commandDescriptionWithAppleEventClass:(uint32_t)c andAppleEventCode:(uint32_t)e { return nil; }
@end
@interface NSScriptObjectSpecifier : NSObject @property (retain) id containerClassDescription, containerSpecifier; @property (copy) NSString *key; @end
@implementation NSScriptObjectSpecifier
- (instancetype)initWithContainerClassDescription:(id)d containerSpecifier:(id)c key:(NSString *)k { _containerClassDescription = [d retain]; _containerSpecifier = [c retain]; _key = [k copy]; return self; }
- (void)dealloc { [_containerClassDescription release]; [_containerSpecifier release]; [_key release]; [super dealloc]; }
@end
@interface NSUniqueIDSpecifier : NSScriptObjectSpecifier @property (copy) id uniqueID; @end
@implementation NSUniqueIDSpecifier - (instancetype)initWithContainerClassDescription:(id)d containerSpecifier:(id)c key:(NSString *)k uniqueID:(id)u { [self initWithContainerClassDescription:d containerSpecifier:c key:k]; _uniqueID = [u copy]; return self; } @end
@interface NSIndexSpecifier : NSScriptObjectSpecifier @property NSInteger index; @end
@implementation NSIndexSpecifier - (instancetype)initWithContainerClassDescription:(id)d containerSpecifier:(id)c key:(NSString *)k index:(NSInteger)i { [self initWithContainerClassDescription:d containerSpecifier:c key:k]; _index = i; return self; } @end
@interface NSClassDescription : NSObject @end
@implementation NSClassDescription + (id)classDescriptionForClass:(Class)c { return nil; } + (void)registerClassDescription:(id)d forClass:(Class)c {} - (NSArray *)attributeKeys { return @[]; } @end
@implementation NSObject (ScionScripting)
- (id)objectSpecifier { return nil; } - (NSString *)className { return NSStringFromClass([self class]); } - (id)classDescription { return nil; }
@end

/* ---------------- distributed objects: no other program of this machine is reached that way ---------------- */
NSNotificationName const NSPortDidBecomeInvalidNotification = @"NSPortDidBecomeInvalidNotification", NSConnectionDidDieNotification = @"NSConnectionDidDieNotification";
@interface NSConnection : NSObject { id _root; } @end
@implementation NSConnection
+ (NSConnection *)defaultConnection { static NSConnection *c; if (!c) c = [[self alloc] init]; return c; } + (NSConnection *)serviceConnectionWithName:(NSString *)n rootObject:(id)o { return nil; }
+ (NSConnection *)connectionWithRegisteredName:(NSString *)n host:(NSString *)h { return nil; } + (id)rootProxyForConnectionWithRegisteredName:(NSString *)n host:(NSString *)h { return nil; }
- (void)dealloc { [_root release]; [super dealloc]; }
- (void)setRootObject:(id)o { [_root autorelease]; _root = [o retain]; } - (id)rootObject { return _root; } - (id)rootProxy { return nil; } - (BOOL)registerName:(NSString *)n { return YES; } - (void)invalidate {} - (void)runInNewThread {} - (void)setDelegate:(id)d {}
@end

/* ---------------- the notifications of before macOS 11, shown like the new ones ---------------- */
@interface NSUserNotification : NSObject <NSCopying> @property (copy) NSString *title, *subtitle, *informativeText, *actionButtonTitle, *otherButtonTitle, *soundName, *identifier, *responsePlaceholder; @property (copy) NSDictionary *userInfo; @property (retain) id contentImage; @property (copy) NSDate *deliveryDate, *actualDeliveryDate;
@property BOOL hasActionButton, hasReplyButton; @property (readonly) BOOL presented, remote; @property NSInteger activationType; @end
@implementation NSUserNotification
- (void)dealloc { [_title release]; [_subtitle release]; [_informativeText release]; [_actionButtonTitle release]; [_otherButtonTitle release]; [_soundName release]; [_identifier release]; [_responsePlaceholder release]; [_userInfo release]; [_contentImage release]; [_deliveryDate release]; [_actualDeliveryDate release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; } - (BOOL)presented { return YES; } - (BOOL)remote { return NO; }
@end
NSString *const NSUserNotificationDefaultSoundName = @"DefaultSoundName";
@interface NSObject (ScionUN) + (id)currentNotificationCenter; + (id)requestWithIdentifier:(NSString *)i content:(id)c trigger:(id)t; - (void)addNotificationRequest:(id)r withCompletionHandler:(void (^)(NSError *))h; - (void)setBody:(NSString *)s; - (void)setTitle:(NSString *)s; - (void)setSubtitle:(NSString *)s;
- (BOOL)userNotificationCenter:(id)c shouldPresentNotification:(id)n; - (void)userNotificationCenter:(id)c didDeliverNotification:(id)n; @end
@interface NSUserNotificationCenter : NSObject { NSMutableArray *_shown; } @property (assign) id delegate; @property (copy) NSArray *scheduledNotifications; @end
@implementation NSUserNotificationCenter
+ (instancetype)defaultUserNotificationCenter { static id c; if (!c) c = [[self alloc] init]; return c; }
- (NSArray *)deliveredNotifications { return _shown ?: @[]; }
- (void)deliverNotification:(NSUserNotification *)n {
    if (!_shown) _shown = [[NSMutableArray alloc] init];
    [_shown addObject:n]; [n setActualDeliveryDate:[NSDate date]];
    id content = [[[NSClassFromString(@"UNMutableNotificationContent") alloc] init] autorelease]; [content setTitle:[n title] ?: @""]; [content setSubtitle:[n subtitle] ?: @""]; [content setBody:[n informativeText] ?: @""];
    if (content) [[NSClassFromString(@"UNUserNotificationCenter") currentNotificationCenter] addNotificationRequest:[NSClassFromString(@"UNNotificationRequest") requestWithIdentifier:[n identifier] ?: [[NSUUID UUID] UUIDString] content:content trigger:nil] withCompletionHandler:nil];
    if ([_delegate respondsToSelector:@selector(userNotificationCenter:didDeliverNotification:)]) [_delegate userNotificationCenter:self didDeliverNotification:n];
}
- (void)scheduleNotification:(NSUserNotification *)n { NSTimeInterval t = [[n deliveryDate] timeIntervalSinceNow]; [self performSelector:@selector(deliverNotification:) withObject:n afterDelay:MAX(t, 0)]; }
- (void)removeScheduledNotification:(NSUserNotification *)n { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(deliverNotification:) object:n]; }
- (void)removeDeliveredNotification:(NSUserNotification *)n { [_shown removeObject:n]; } - (void)removeAllDeliveredNotifications { [_shown removeAllObjects]; }
@end

/* ---------------- XML, a piece at a time ---------------- */
@protocol ScionXMLDelegate - (void)parserDidStartDocument:(id)p; - (void)parserDidEndDocument:(id)p; - (void)parser:(id)p didStartElement:(NSString *)e namespaceURI:(NSString *)n qualifiedName:(NSString *)q attributes:(NSDictionary *)a; - (void)parser:(id)p didEndElement:(NSString *)e namespaceURI:(NSString *)n qualifiedName:(NSString *)q;
- (void)parser:(id)p foundCharacters:(NSString *)s; - (void)parser:(id)p foundCDATA:(NSData *)d; - (void)parser:(id)p foundComment:(NSString *)s; - (void)parser:(id)p foundProcessingInstructionWithTarget:(NSString *)t data:(NSString *)d; - (void)parser:(id)p parseErrorOccurred:(NSError *)e; @end
@interface NSXMLParser : NSObject { NSData *_d; id _del; BOOL _stop; NSError *_err; NSUInteger _line; } @property BOOL shouldProcessNamespaces, shouldReportNamespacePrefixes, shouldResolveExternalEntities; @property NSUInteger externalEntityResolvingPolicy; @end
@implementation NSXMLParser   /* ponytail: UTF-8 documents, the five entities and numbers; no DTD, and names keep their prefix as they are */
- (instancetype)initWithData:(NSData *)d { _d = [d copy]; return self; } - (instancetype)initWithContentsOfURL:(NSURL *)u { NSData *d = [NSData dataWithContentsOfURL:u]; if (!d) { [self release]; return nil; } return [self initWithData:d]; }
- (void)dealloc { [_d release]; [_err release]; [super dealloc]; }
- (void)setDelegate:(id)d { _del = d; } - (id)delegate { return _del; } - (void)abortParsing { _stop = YES; } - (NSError *)parserError { return _err; } - (NSInteger)lineNumber { return (NSInteger)_line; } - (NSInteger)columnNumber { return 0; }
#define TELL(sel, call) do { if ([_del respondsToSelector:@selector(sel)]) call; } while (0)
static NSString *xml_text(const char *p, const char *e) {
    extern CFStringRef CFXMLCreateStringByUnescapingEntities(CFAllocatorRef, CFStringRef, CFDictionaryRef);
    NSString *s = [[[NSString alloc] initWithBytes:p length:(NSUInteger)(e - p) encoding:NSUTF8StringEncoding] autorelease]; return [s rangeOfString:@"&"].location == NSNotFound ? s : [(NSString *)CFXMLCreateStringByUnescapingEntities(NULL, (CFStringRef)s, NULL) autorelease];
}
static const char *find(const char *p, const char *e, const char *what) { size_t n = strlen(what); for (; p + n <= e; p++) if (!memcmp(p, what, n)) return p; return NULL; }
- (BOOL)parse {
    const char *p = [_d bytes], *e = p + [_d length], *q; NSMutableArray *open = [NSMutableArray array]; NSInteger code = 0; _stop = NO; _line = 1;
    if (e - p > 2 && !memcmp(p, "\xEF\xBB\xBF", 3)) p += 3;
    TELL(parserDidStartDocument:, [_del parserDidStartDocument:self]);
    while (p < e && !_stop && !code) {
        for (q = p; q < e && *q != '<'; q++) if (*q == '\n') _line++;
        if (q > p && [open count]) { NSString *s = xml_text(p, q); if (s) TELL(parser:foundCharacters:, [_del parser:self foundCharacters:s]); else code = 9; }
        if (_stop || code || (p = q) >= e) break;
        if (e - p > 3 && !memcmp(p, "<!--", 4)) { if (!(q = find(p + 4, e, "-->"))) { code = 45; break; } TELL(parser:foundComment:, [_del parser:self foundComment:xml_text(p + 4, q)]); p = q + 3; continue; }
        if (e - p > 8 && !memcmp(p, "<![CDATA[", 9)) {
            if (!(q = find(p + 9, e, "]]>"))) { code = 63; break; }
            if ([_del respondsToSelector:@selector(parser:foundCDATA:)]) [_del parser:self foundCDATA:[NSData dataWithBytes:p + 9 length:(NSUInteger)(q - p - 9)]]; else TELL(parser:foundCharacters:, [_del parser:self foundCharacters:[[[NSString alloc] initWithBytes:p + 9 length:(NSUInteger)(q - p - 9) encoding:NSUTF8StringEncoding] autorelease] ?: @""]);
            p = q + 3; continue;
        }
        if (p + 1 < e && p[1] == '?') { if (!(q = find(p, e, "?>"))) { code = 47; break; } const char *t = p + 2; while (t < q && !isspace(*t)) t++; NSString *n = xml_text(p + 2, t); if (![n isEqualToString:@"xml"]) TELL(parser:foundProcessingInstructionWithTarget:data:, [_del parser:self foundProcessingInstructionWithTarget:n data:xml_text(t < q ? t + 1 : t, q)]); p = q + 2; continue; }
        if (p + 1 < e && p[1] == '!') { int depth = 0; for (q = p; q < e; q++) { if (*q == '[') depth++; else if (*q == ']') depth--; else if (*q == '>' && !depth) break; } if (q == e) { code = 61; break; } p = q + 1; continue; }
        BOOL end = p + 1 < e && p[1] == '/'; const char *n = p + 1 + end; for (q = n; q < e && !isspace(*q) && *q != '>' && *q != '/'; q++) {}
        if (q == n || q == e) { code = 68; break; }
        NSString *name = xml_text(n, q);
        if (end) {
            while (q < e && isspace(*q)) q++;
            if (q == e || *q != '>' || ![[open lastObject] isEqualToString:name]) { code = 76; break; }
            TELL(parser:didEndElement:namespaceURI:qualifiedName:, [_del parser:self didEndElement:name namespaceURI:nil qualifiedName:name]); [open removeLastObject]; p = q + 1; continue;
        }
        NSMutableDictionary *at = [NSMutableDictionary dictionary]; BOOL closed = NO;
        for (;;) {
            while (q < e && isspace(*q)) { if (*q == '\n') _line++; q++; }
            if (q < e && *q == '/') { closed = YES; q++; continue; }
            if (q >= e) { code = 73; break; }
            if (*q == '>') { q++; break; }
            const char *k = q; while (q < e && *q != '=' && !isspace(*q) && *q != '>') q++;
            const char *ke = q; while (q < e && isspace(*q)) q++;
            if (q >= e || *q != '=') { code = 41; break; }
            q++; while (q < e && isspace(*q)) q++;
            char quote = q < e ? *q : 0; const char *v = q + 1; if (quote != '"' && quote != '\'') { code = 39; break; }
            for (q = v; q < e && *q != quote; q++) {}
            if (q >= e) { code = 40; break; }
            NSString *val = xml_text(v, q); if (val) at[xml_text(k, ke)] = val; q++;
        }
        if (code) break;
        TELL(parser:didStartElement:namespaceURI:qualifiedName:attributes:, [_del parser:self didStartElement:name namespaceURI:nil qualifiedName:name attributes:at]);
        if (closed) TELL(parser:didEndElement:namespaceURI:qualifiedName:, [_del parser:self didEndElement:name namespaceURI:nil qualifiedName:name]); else [open addObject:name];
        p = q;
    }
    if (!code && !_stop && [open count]) code = 5;   /* the document ends too soon */
    if (_stop && !code) code = 512;
    if (code) { _err = [[NSError alloc] initWithDomain:@"NSXMLParserErrorDomain" code:code userInfo:nil]; TELL(parser:parseErrorOccurred:, [_del parser:self parseErrorOccurred:_err]); return NO; }
    TELL(parserDidEndDocument:, [_del parserDidEndDocument:self]); return YES;
}
@end

/* ---------------- text for people ---------------- */
@interface NSRelativeDateTimeFormatter : NSFormatter @property NSInteger dateTimeStyle, unitsStyle, formattingContext; @property (copy) NSCalendar *calendar; @property (copy) NSLocale *locale; @end
@implementation NSRelativeDateTimeFormatter   /* ponytail: in English */
- (void)dealloc { [_calendar release]; [_locale release]; [super dealloc]; }
- (NSString *)localizedStringFromTimeInterval:(NSTimeInterval)t {
    static const struct { const char *n; double s; } U[] = {{"year", 31556952}, {"month", 2629746}, {"week", 604800}, {"day", 86400}, {"hour", 3600}, {"minute", 60}, {"second", 1}};
    double a = t < 0 ? -t : t; int i = 0; while (i < 6 && a < U[i].s) i++;
    long k = (long)(a / U[i].s); if (_dateTimeStyle == 1) { if (!k) return @"now"; if (i == 3 && k == 1) return t < 0 ? @"yesterday" : @"tomorrow"; }
    return [NSString stringWithFormat:t < 0 ? @"%ld %s%s ago" : @"in %ld %s%s", k, U[i].n, k == 1 ? "" : "s"];
}
- (NSString *)localizedStringForDate:(NSDate *)d relativeToDate:(NSDate *)r { return [self localizedStringFromTimeInterval:[d timeIntervalSinceDate:r]]; }
- (NSString *)stringForObjectValue:(id)o { return [o isKindOfClass:[NSDate class]] ? [self localizedStringForDate:o relativeToDate:[NSDate date]] : nil; }
@end
@interface NSListFormatter : NSFormatter @property (copy) NSLocale *locale; @property (copy) NSFormatter *itemFormatter; @end
@implementation NSListFormatter
+ (NSString *)localizedStringByJoiningStrings:(NSArray *)a { NSUInteger n = [a count]; if (n < 3) return [a componentsJoinedByString:@" and "]; return [NSString stringWithFormat:@"%@, and %@", [[a subarrayWithRange:NSMakeRange(0, n - 1)] componentsJoinedByString:@", "], [a lastObject]]; }
- (NSString *)stringFromItems:(NSArray *)a { NSMutableArray *s = [NSMutableArray array]; for (id x in a) [s addObject:_itemFormatter ? [_itemFormatter stringForObjectValue:x] : [x description]]; return [NSListFormatter localizedStringByJoiningStrings:s]; }
- (NSString *)stringForObjectValue:(id)o { return [o isKindOfClass:[NSArray class]] ? [self stringFromItems:o] : nil; }
@end

/* ---------------- odds and ends ---------------- */
struct passwd_ { char *name, *passwd; unsigned uid, gid; long change; char *cls, *gecos; }; struct passwd_ *getpwuid(unsigned); unsigned getuid(void);
NSString *NSFullUserName(void) { struct passwd_ *p = getpwuid(getuid()); NSString *s = p && p->gecos && *p->gecos ? [[[NSString stringWithUTF8String:p->gecos] componentsSeparatedByString:@","] objectAtIndex:0] : nil; return [s length] ? s : NSUserName(); }
id NSAllocateObject(Class c, NSUInteger extra, NSZone *z) { return class_createInstance(c, extra); }
NSZone *NSZoneFromPointer(void *p) { return NULL; }
Protocol *objc_getProtocol(const char *); Protocol *NSProtocolFromString(NSString *s) { return s ? objc_getProtocol([s UTF8String]) : nil; }
BOOL NSZombieEnabled = NO, NSDeallocateZombies = NO;
uint32_t NSHFSTypeCodeFromFileType(NSString *s) { const char *p = [s UTF8String]; return p && strlen(p) == 6 && *p == '\'' ? (uint32_t)(unsigned char)p[1] << 24 | (uint32_t)(unsigned char)p[2] << 16 | (uint32_t)(unsigned char)p[3] << 8 | (unsigned char)p[4] : 0; }
NSRect NSIntegralRectWithOptions(NSRect r, unsigned long long o) {   /* 1<<0..3 in, 8..11 out, 16..19 nearest: min x, min y, width/max x, height/max y */
    double x = NSMinX(r), y = NSMinY(r), X = NSMaxX(r), Y = NSMaxY(r);
    #define EDGE(v, in, inward, outward) ((o & (in)) ? inward(v) : (o & ((in) << 8)) ? outward(v) : __builtin_round(v))
    x = EDGE(x, 1ull << 0, __builtin_ceil, __builtin_floor); y = EDGE(y, 1ull << 1, __builtin_ceil, __builtin_floor);
    X = EDGE(X, 1ull << 2 | 1ull << 4, __builtin_floor, __builtin_ceil); Y = EDGE(Y, 1ull << 3 | 1ull << 5, __builtin_floor, __builtin_ceil);
    return NSMakeRect(x, y, X - x, Y - y);
}
@implementation NSFileHandle (ScionNull) + (NSFileHandle *)fileHandleWithNullDevice { return [NSFileHandle fileHandleForUpdatingAtPath:@"/dev/null"]; } @end
@implementation NSBundle (ScionAux) - (NSString *)pathForAuxiliaryExecutable:(NSString *)n {
    for (NSString *d in @[@"Contents/MacOS", @"Contents/Helpers", @""]) { NSString *p = [[[self bundlePath] stringByAppendingPathComponent:d] stringByAppendingPathComponent:n]; if ([[NSFileManager defaultManager] fileExistsAtPath:p]) return p; }
    return nil;
}
- (NSURL *)URLForAuxiliaryExecutable:(NSString *)n { NSString *p = [self pathForAuxiliaryExecutable:n]; return p ? [NSURL fileURLWithPath:p] : nil; } @end
int link(const char *, const char *); int symlink(const char *, const char *); int rename(const char *, const char *); long readlink(const char *, char *, size_t);
@implementation NSFileManager (ScionLinks)
static BOOL link_failed(NSError **e, NSString *p) { if (e) *e = mw_posix_error(errno, p); return NO; }
- (BOOL)createSymbolicLinkAtPath:(NSString *)p withDestinationPath:(NSString *)d error:(NSError **)e { return !symlink([d fileSystemRepresentation], [p fileSystemRepresentation]) || link_failed(e, p); }
- (BOOL)createSymbolicLinkAtURL:(NSURL *)p withDestinationURL:(NSURL *)d error:(NSError **)e { return [self createSymbolicLinkAtPath:[p path] withDestinationPath:[d path] error:e]; }
- (NSString *)destinationOfSymbolicLinkAtPath:(NSString *)p error:(NSError **)e { char b[1025]; long n = readlink([p fileSystemRepresentation], b, 1024); if (n < 0) { link_failed(e, p); return nil; } b[n] = 0; return [NSString stringWithUTF8String:b]; }
/* to the Trash: the desktop's on Linux (freedesktop.org's, which its file manager shows and can restore from), else ~/.Trash. ponytail: on Windows not the Recycle Bin */
- (BOOL)trashItemAtURL:(NSURL *)u resultingItemURL:(NSURL **)r error:(NSError **)e {
    NSString *home = NSHomeDirectory(), *xdg = [home stringByAppendingPathComponent:@".local/share/Trash"], *p = [u path], *n = [p lastPathComponent]; BOOL desk = [self fileExistsAtPath:xdg];
    NSString *dir = desk ? [xdg stringByAppendingPathComponent:@"files"] : [home stringByAppendingPathComponent:@".Trash"], *to = [dir stringByAppendingPathComponent:n];
    if (![self fileExistsAtPath:p]) { errno = 2; return link_failed(e, p); }
    [self createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    for (int i = 2; [self fileExistsAtPath:to]; i++) to = [dir stringByAppendingPathComponent:[[n pathExtension] length] ? [NSString stringWithFormat:@"%@ %d.%@", [n stringByDeletingPathExtension], i, [n pathExtension]] : [NSString stringWithFormat:@"%@ %d", n, i]];
    if (desk) {
        NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; [f setDateFormat:@"yyyy-MM-dd'T'HH:mm:ss"]; NSString *info = [xdg stringByAppendingPathComponent:@"info"]; [self createDirectoryAtPath:info withIntermediateDirectories:YES attributes:nil error:NULL];
        [[NSString stringWithFormat:@"[Trash Info]\nPath=%@\nDeletionDate=%@\n", [p stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]], [f stringFromDate:[NSDate date]]] writeToFile:[info stringByAppendingPathComponent:[[to lastPathComponent] stringByAppendingString:@".trashinfo"]] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
    if (![self moveItemAtPath:p toPath:to error:e]) return NO;
    if (r) *r = [NSURL fileURLWithPath:to];
    return YES;
}
- (NSArray *)mountedVolumeURLsIncludingResourceValuesForKeys:(NSArray *)k options:(NSUInteger)o { return @[[NSURL fileURLWithPath:@"/" isDirectory:YES]]; }
/* what safe saving does: the new file takes the old one's place at once */
static int move_over(NSFileManager *m, NSString *n, NSString *o) {
    if (!rename([n fileSystemRepresentation], [o fileSystemRepresentation])) return 0;
    if (errno != 18 /* EXDEV: from another disk, by way of a copy next to it */) return -1;
    NSString *t = [[o stringByDeletingLastPathComponent] stringByAppendingPathComponent:[NSString stringWithFormat:@".%@.new", [o lastPathComponent]]]; [m removeItemAtPath:t error:NULL];
    if (![m copyItemAtPath:n toPath:t error:NULL] || rename([t fileSystemRepresentation], [o fileSystemRepresentation])) return -1;
    [m removeItemAtPath:n error:NULL]; return 0;
}
- (BOOL)replaceItemAtURL:(NSURL *)o withItemAtURL:(NSURL *)n backupItemName:(NSString *)b options:(NSUInteger)opt resultingItemURL:(NSURL **)r error:(NSError **)e {
    NSString *op = [o path], *np = [n path]; BOOL dir = NO;
    if ([self fileExistsAtPath:op isDirectory:&dir]) {
        NSString *keep = [[op stringByDeletingLastPathComponent] stringByAppendingPathComponent:b ?: [NSString stringWithFormat:@".%@.old", [op lastPathComponent]]];
        if (b || dir) { [self removeItemAtPath:keep error:NULL]; if (![self moveItemAtPath:op toPath:keep error:e]) return NO; }   /* (a folder cannot be renamed over another) */
        if (move_over(self, np, op)) { link_failed(e, op); if (b || dir) [self moveItemAtPath:keep toPath:op error:NULL]; return NO; }
        if ((b || dir) && !(opt & 2)) [self removeItemAtPath:keep error:NULL];   /* 2: leave the backup */
    } else if (move_over(self, np, op)) return link_failed(e, op);
    if (r) *r = o;
    return YES;
}
/* where item is, as directory sees it: 0 inside it, 1 the same, 2 elsewhere */
- (BOOL)getRelationship:(NSInteger *)r ofDirectoryAtURL:(NSURL *)d toItemAtURL:(NSURL *)i error:(NSError **)e { NSString *a = [[d URLByStandardizingPath] path], *b = [[i URLByStandardizingPath] path]; *r = [a isEqualToString:b] ? 1 : [b hasPrefix:[a hasSuffix:@"/"] ? a : [a stringByAppendingString:@"/"]] ? 0 : 2; return YES; }
- (BOOL)getRelationship:(NSInteger *)r ofDirectory:(NSUInteger)d inDomain:(NSUInteger)m toItemAtURL:(NSURL *)i error:(NSError **)e { NSURL *u = [[self URLsForDirectory:d inDomains:m ? m : 1] firstObject]; if (!u) { *r = 2; return YES; } return [self getRelationship:r ofDirectoryAtURL:u toItemAtURL:i error:e]; }
@end
@implementation NSProgress (ScionMore)
- (void)becomeCurrentWithPendingUnitCount:(int64_t)n {} - (void)resignCurrent {} - (void)setFileOperationKind:(NSString *)k {} - (void)setUserInfoObject:(id)o forKey:(NSString *)k {}
@end
@implementation NSSet (ScionAdding) - (NSSet *)setByAddingObjectsFromSet:(NSSet *)o { NSMutableSet *s = [[self mutableCopy] autorelease]; [s unionSet:o]; return s; } @end
@implementation NSDictionary (ScionFileAttributes) - (NSString *)fileType { return self[NSFileType]; } - (unsigned long long)fileSize { return [self[NSFileSize] unsignedLongLongValue]; } - (NSUInteger)filePosixPermissions { return [self[NSFilePosixPermissions] unsignedIntegerValue]; } - (NSString *)fileOwnerAccountName { return self[NSFileOwnerAccountName]; } - (NSDate *)fileCreationDate { return self[NSFileCreationDate]; } - (NSUInteger)fileSystemFileNumber { return [self[NSFileSystemFileNumber] unsignedIntegerValue]; } - (NSDate *)fileModificationDate { return self[NSFileModificationDate]; } @end

/* ---------------- decimal arithmetic, index sets, files, and what else terminals ask for ---------------- */
@implementation NSDecimalNumber (ScionArithmetic)
#define DEC(name, fn) - (NSDecimalNumber *)name:(NSDecimalNumber *)o { NSDecimal a = [self decimalValue], b = [o decimalValue], r; fn(&r, &a, &b, NSRoundPlain); return [NSDecimalNumber decimalNumberWithDecimal:r]; } \
    - (NSDecimalNumber *)name:(NSDecimalNumber *)o withBehavior:(id)x { return [self name:o]; }
DEC(decimalNumberByAdding, NSDecimalAdd) DEC(decimalNumberBySubtracting, NSDecimalSubtract) DEC(decimalNumberByMultiplyingBy, NSDecimalMultiply) DEC(decimalNumberByDividingBy, NSDecimalDivide)
- (NSDecimalNumber *)decimalNumberByMultiplyingByPowerOf10:(short)p { NSDecimal a = [self decimalValue], r; NSDecimalMultiplyByPowerOf10(&r, &a, p, NSRoundPlain); return [NSDecimalNumber decimalNumberWithDecimal:r]; }
+ (NSDecimalNumber *)decimalNumberWithMantissa:(unsigned long long)m exponent:(short)e isNegative:(BOOL)n { return [[[self alloc] initWithMantissa:m exponent:e isNegative:n] autorelease]; }
- (NSComparisonResult)compare:(NSNumber *)o { NSDecimal a = [self decimalValue], b = [o decimalValue]; return NSDecimalCompare(&a, &b); }
@end
@implementation NSIndexSet (ScionEnumeration)
- (void)enumerateIndexesWithOptions:(NSEnumerationOptions)o usingBlock:(void (^)(NSUInteger, BOOL *))b { [self enumerateIndexesInRange:NSMakeRange(0, NSNotFound) options:o usingBlock:b]; }
- (void)enumerateRangesWithOptions:(NSEnumerationOptions)o usingBlock:(void (^)(NSRange, BOOL *))b { [self enumerateRangesInRange:NSMakeRange(0, NSNotFound) options:o usingBlock:b]; }
- (void)enumerateRangesInRange:(NSRange)in options:(NSEnumerationOptions)o usingBlock:(void (^)(NSRange, BOOL *))b {
    NSMutableArray *a = [NSMutableArray array]; [self enumerateRangesUsingBlock:^(NSRange r, BOOL *s) { r = NSIntersectionRange(r, in); if (r.length) [a addObject:[NSValue valueWithRange:r]]; }];
    BOOL stop = NO; for (NSValue *v in (o & NSEnumerationReverse) ? [[a reverseObjectEnumerator] allObjects] : a) { b([v rangeValue], &stop); if (stop) return; }
}
@end
@implementation NSArray (ScionRanges)
- (NSUInteger)indexOfObject:(id)o inRange:(NSRange)r { for (NSUInteger i = r.location; i < NSMaxRange(r); i++) if ([self[i] isEqual:o]) return i; return NSNotFound; }
- (NSUInteger)indexOfObjectWithOptions:(NSEnumerationOptions)o passingTest:(BOOL (^)(id, NSUInteger, BOOL *))t {
    __block NSUInteger found = NSNotFound; [self enumerateObjectsWithOptions:o & NSEnumerationReverse usingBlock:^(id x, NSUInteger i, BOOL *s) { if (t(x, i, s)) { found = i; *s = YES; } }]; return found;
}
/* NSBinarySearchingFirstEqual 256, LastEqual 512, InsertionIndex 1024 */
- (NSUInteger)indexOfObject:(id)o inSortedRange:(NSRange)r options:(NSUInteger)opt usingComparator:(NSComparator)c {
    NSUInteger lo = r.location, hi = NSMaxRange(r); BOOL last = (opt & 512) != 0;
    while (lo < hi) { NSUInteger m = (lo + hi) / 2; NSComparisonResult x = c(self[m], o); if (x == NSOrderedAscending || (last && x == NSOrderedSame)) lo = m + 1; else hi = m; }
    if (opt & 1024) return lo;
    if (last) return lo > r.location && c(self[lo - 1], o) == NSOrderedSame ? lo - 1 : NSNotFound;
    return lo < NSMaxRange(r) && c(self[lo], o) == NSOrderedSame ? lo : NSNotFound;
}
@end
@implementation NSArray (ScionSort) - (NSArray *)sortedArrayWithOptions:(NSUInteger)o usingComparator:(NSComparator)c { return [self sortedArrayUsingComparator:c]; } @end
@implementation NSMutableArray (ScionSort) - (void)sortWithOptions:(NSUInteger)o usingComparator:(NSComparator)c { [self setArray:[self sortedArrayUsingComparator:c]]; } @end   /* (ours is stable) */
@implementation NSDictionary (ScionSorting) - (NSArray *)keysSortedByValueUsingSelector:(SEL)s { return [self keysSortedByValueUsingComparator:^NSComparisonResult(id a, id b) { return ((NSComparisonResult (*)(id, SEL, id))objc_msgSend)(a, s, b); }]; } @end
@implementation NSProcessInfo (ScionActivity)   /* (nothing here naps) */
- (id)beginActivityWithOptions:(uint64_t)o reason:(NSString *)r { return [[r copy] autorelease] ?: @""; } - (void)endActivity:(id)a { }
- (void)performActivityWithOptions:(uint64_t)o reason:(NSString *)r usingBlock:(void (^)(void))b { b(); }
@end
@implementation NSFileManager (ScionPaths)
- (NSArray *)subpathsOfDirectoryAtPath:(NSString *)p error:(NSError **)e { NSArray *a = [self subpathsAtPath:p]; if (!a && e) [self contentsOfDirectoryAtPath:p error:e]; return a; }
- (BOOL)linkItemAtPath:(NSString *)a toPath:(NSString *)b error:(NSError **)e {
    if (!link([a fileSystemRepresentation], [b fileSystemRepresentation])) return YES;
    if (e) *e = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:@{NSFilePathErrorKey: b ?: @""}];
    return NO;
}
@end
@implementation NSFileHandle (ScionURLs)
static id handle_or(NSFileHandle *h, NSURL *u, NSError **e) { if (!h && e) *e = [NSError errorWithDomain:NSCocoaErrorDomain code:[[NSFileManager defaultManager] fileExistsAtPath:u.path] ? 257 : 4 userInfo:@{NSFilePathErrorKey: u.path ?: @""}]; return h; }
+ (instancetype)fileHandleForReadingFromURL:(NSURL *)u error:(NSError **)e { return handle_or([self fileHandleForReadingAtPath:u.path], u, e); }
+ (instancetype)fileHandleForWritingToURL:(NSURL *)u error:(NSError **)e { return handle_or([self fileHandleForWritingAtPath:u.path], u, e); }
+ (instancetype)fileHandleForUpdatingURL:(NSURL *)u error:(NSError **)e { return handle_or([self fileHandleForUpdatingAtPath:u.path], u, e); }
@end
@implementation NSPropertyListSerialization (ScionStreams)
+ (NSInteger)writePropertyList:(id)p toStream:(NSOutputStream *)s format:(NSPropertyListFormat)f options:(NSUInteger)o error:(NSError **)e {
    NSData *d = [self dataWithPropertyList:p format:f options:o error:e]; return d ? [s write:d.bytes maxLength:d.length] : 0;
}
@end
@implementation NSURL (ScionEncoding) + (instancetype)URLWithString:(NSString *)s encodingInvalidCharacters:(BOOL)f { return [self URLWithString:s] ?: f ? [self URLWithString:[s stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/?#[]@!$&'()*+,;=%"]]] : nil; } @end
@implementation NSRunLoop (ScionPorts) - (void)addPort:(id)p forMode:(NSString *)m { } - (void)removePort:(id)p forMode:(NSString *)m { }
- (void)performSelector:(SEL)s target:(id)t argument:(id)a order:(NSUInteger)o modes:(NSArray *)m { [t performSelector:s withObject:a afterDelay:0 inModes:m]; } @end
@implementation NSSet (ScionCounted) + (instancetype)setWithObjects:(const id *)o count:(NSUInteger)n { return [[[self alloc] initWithObjects:o count:n] autorelease]; } @end

/* ---------------- key paths with collection operators: @count, @sum.price, @distinctUnionOfObjects.name ---------------- */
static id collection_operator(id c, NSString *path) {
    NSRange dot = [path rangeOfString:@"."]; NSString *op = dot.length ? [path substringToIndex:dot.location] : path, *rest = dot.length ? [path substringFromIndex:NSMaxRange(dot)] : nil;
    if ([op isEqualToString:@"@count"]) { id n = @([c count]); return rest ? [n valueForKeyPath:rest] : n; }
    if (!rest) [NSException raise:NSInvalidArgumentException format:@"the key path %@ needs a key after the operator", path];
    NSMutableArray *v = [NSMutableArray array];
    BOOL arrays = [op hasSuffix:@"OfArrays"] || [op hasSuffix:@"OfSets"];
    for (id o in c) {
        if (arrays) { for (id x in o) { id y = [x valueForKeyPath:rest]; if (y && y != [NSNull null]) [v addObject:y]; } continue; }
        id y = [rest isEqualToString:@"self"] ? o : [o valueForKeyPath:rest]; if (y && y != [NSNull null]) [v addObject:y];
    }
    if ([op isEqualToString:@"@sum"] || [op isEqualToString:@"@avg"]) {
        NSDecimalNumber *s = [NSDecimalNumber zero]; for (id y in v) { NSDecimal d = [y isKindOfClass:[NSNumber class]] ? [y decimalValue] : [[NSDecimalNumber decimalNumberWithString:[y description]] decimalValue]; s = [s decimalNumberByAdding:[NSDecimalNumber decimalNumberWithDecimal:d]]; }
        if ([op isEqualToString:@"@sum"]) return s;
        return [c count] ? [s decimalNumberByDividingBy:[NSDecimalNumber decimalNumberWithDecimal:[@([c count]) decimalValue]]] : nil;
    }
    if ([op isEqualToString:@"@max"] || [op isEqualToString:@"@min"]) {
        id best = nil; NSComparisonResult want = [op isEqualToString:@"@max"] ? NSOrderedDescending : NSOrderedAscending;
        for (id y in v) if (!best || [y compare:best] == want) best = y;
        return best;
    }
    BOOL distinct = [op hasPrefix:@"@distinctUnionOf"], set = [op hasSuffix:@"OfSets"] || [c isKindOfClass:[NSSet class]];
    if (!distinct && ![op hasPrefix:@"@unionOf"]) [NSException raise:NSInvalidArgumentException format:@"the collection operator %@ is not known", op];
    if (set) return [NSSet setWithArray:v];
    if (!distinct) return v;
    NSMutableArray *u = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set]; for (id y in v) if (![seen containsObject:y]) { [seen addObject:y]; [u addObject:y]; }
    return u;
}
#define OPERATORS(cls) @implementation cls (ScionOperators) - (id)valueForKeyPath:(NSString *)p { return [p hasPrefix:@"@"] ? collection_operator(self, p) : [super valueForKeyPath:p]; } @end
OPERATORS(NSArray) OPERATORS(NSSet)
@implementation NSThread (ScionStack) + (NSArray *)callStackSymbols { return @[]; } + (NSArray *)callStackReturnAddresses { return @[]; } @end   /* ponytail: no backtraces, as in NSException */
