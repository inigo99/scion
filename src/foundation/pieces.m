/* pieces.m — odds and ends of Foundation and CoreFoundation that programs of today link against: run loop sources over a file
 * descriptor, preferences in bulk, the classes a script or an activity is handed around in. */
#include "internal.h"
typedef struct dispatch_source_s *dispatch_source_t; struct dispatch_source_type_s; extern const struct dispatch_source_type_s _dispatch_source_type_read, _dispatch_source_type_write;
extern dispatch_source_t dispatch_source_create(const struct dispatch_source_type_s *, uintptr_t, unsigned long, void *); extern void dispatch_source_set_event_handler(dispatch_source_t, void (^)(void)), dispatch_source_cancel(dispatch_source_t), dispatch_resume(void *), dispatch_release(void *), *dispatch_get_global_queue(long, unsigned long);
extern struct dqueue _dispatch_main_q; extern void dispatch_async(struct dqueue *, void (^)(void)); extern int close(int);
typedef const struct __CFNull *CFNullRef; extern const CFStringRef kCFPreferencesCurrentApplication; extern const void *CFPreferencesCopyAppValue(CFStringRef, CFStringRef); extern void CFPreferencesSetAppValue(CFStringRef, const void *, CFStringRef); extern CFDictionaryRef CFBundleCopyInfoDictionaryInDirectory(CFURLRef);

/* ---------------- CFFileDescriptor: a one-shot notice, on a run loop, that a descriptor can be read or written ---------------- */
typedef struct { CFIndex version; void *info; void *(*retain)(void *); void (*release)(void *); CFStringRef (*describe)(void *); } fd_context;
typedef struct { CFIndex version; void *info; const void *(*retain)(const void *); void (*release)(const void *); CFStringRef (*describe)(const void *); Boolean (*equal)(const void *, const void *); CFHashCode (*hash)(const void *);
    void (*schedule)(void *, CFRunLoopRef, CFRunLoopMode); void (*cancel)(void *, CFRunLoopRef, CFRunLoopMode); void (*perform)(void *); } fd_source;
extern void *CFRunLoopSourceCreate(void *, long, fd_source *); extern void CFRunLoopSourceSignal(void *), CFRunLoopSourceInvalidate(void *);
@interface _MWFileDescriptor : NSObject { @public int _fd; BOOL _close, _valid; void (*_call)(void *, CFOptionFlags, void *); fd_context _c; void *_source; CFRunLoopRef _rl; CFOptionFlags _want, _ready; dispatch_source_t _on[2]; } @end
@implementation _MWFileDescriptor
- (void)_stop { @synchronized(self) { for (int i = 0; i < 2; i++) if (_on[i]) { dispatch_source_cancel(_on[i]); dispatch_release(_on[i]); _on[i] = NULL; } } }
- (void)_watch:(CFOptionFlags)w {
    @synchronized(self) {
        for (int i = 0; i < 2; i++) if ((w & (CFOptionFlags)(i + 1)) && !_on[i]) {
            __block _MWFileDescriptor *me = self; dispatch_source_t s = dispatch_source_create(i ? &_dispatch_source_type_write : &_dispatch_source_type_read, (uintptr_t)_fd, 0, dispatch_get_global_queue(0, 0)); if (!s) continue;
            dispatch_source_set_event_handler(s, ^{
                [me retain]; @synchronized(me) { if (me->_on[i] == s) { dispatch_source_cancel(s); dispatch_release(s); me->_on[i] = NULL; me->_ready |= (CFOptionFlags)(i + 1); if (me->_source) CFRunLoopSourceSignal(me->_source); if (me->_rl) CFRunLoopWakeUp(me->_rl); } } [me release];
            });
            _on[i] = s; dispatch_resume(s);
        }
    }
}
- (void)_perform { CFOptionFlags r; @synchronized(self) { r = _ready & _want; _ready = 0; _want &= ~r; } if (r && _valid) _call(self, r, _c.info); }
- (void)_invalidate { if (!_valid) return; _valid = NO; [self _stop]; if (_source) { void *s = _source; _source = NULL; CFRunLoopSourceInvalidate(s); } if (_close) close(_fd); if (_c.release && _c.info) _c.release(_c.info); }
- (void)dealloc { [self _invalidate]; [super dealloc]; }
@end
#define FD ((_MWFileDescriptor *)f)
void *CFFileDescriptorCreate(CFAllocatorRef a, int fd, Boolean own, void (*call)(void *, CFOptionFlags, void *), const fd_context *c) {
    if (fd < 0) return NULL; _MWFileDescriptor *f = [[_MWFileDescriptor alloc] init]; f->_fd = fd; f->_close = own; f->_valid = YES; f->_call = call; if (c) { f->_c = *c; if (c->retain && c->info) f->_c.info = c->retain(c->info); } return f;
}
int CFFileDescriptorGetNativeDescriptor(void *f) { return f ? FD->_fd : -1; }
void CFFileDescriptorGetContext(void *f, fd_context *c) { *c = FD->_c; }
Boolean CFFileDescriptorIsValid(void *f) { return f && FD->_valid; }
void CFFileDescriptorInvalidate(void *f) { [FD _invalidate]; }
void CFFileDescriptorEnableCallBacks(void *f, CFOptionFlags t) { if (!FD->_valid) return; @synchronized(FD) { FD->_want |= t; } if (FD->_source) [FD _watch:t]; }
void CFFileDescriptorDisableCallBacks(void *f, CFOptionFlags t) { @synchronized(FD) { FD->_want &= ~t; } }
CFTypeID CFFileDescriptorGetTypeID(void) { return 61; }
static void fd_schedule(void *f, CFRunLoopRef rl, CFRunLoopMode m) { FD->_rl = rl; [FD _watch:FD->_want]; } static void fd_perform(void *f) { [FD _perform]; }
void *CFFileDescriptorCreateRunLoopSource(CFAllocatorRef a, void *f, CFIndex order) {
    if (!f || !FD->_valid) return NULL; fd_source c = {.info = f, .schedule = fd_schedule, .perform = fd_perform};
    if (!FD->_source) FD->_source = CFRunLoopSourceCreate(NULL, order, &c); return (void *)CFRetain(FD->_source);
}

/* ---------------- CFSocket: a socket whose callback runs on a run loop, over a CFFileDescriptor ----------------
 * ponytail: "can be written" and "is connected" are told once, as when the program asks for them again after each */
typedef void (*sock_call)(void *, CFOptionFlags, CFDataRef, const void *, void *);
extern int socket(int, int, int), accept(int, void *, uint32_t *), bind(int, const void *, uint32_t), listen(int, int), connect(int, const void *, uint32_t), getsockname(int, void *, uint32_t *), getpeername(int, void *, uint32_t *), fcntl(int, int, ...); extern long recvfrom(int, void *, size_t, int, void *, uint32_t *), send(int, const void *, size_t, int), sendto(int, const void *, size_t, int, const void *, uint32_t);
@interface _MWSocket : NSObject { @public int _fd; void *_f; CFOptionFlags _types, _flags; sock_call _call; fd_context _c; } @end
@implementation _MWSocket - (void)dealloc { if (_f) { CFFileDescriptorInvalidate(_f); CFRelease(_f); } [super dealloc]; } @end
#define SOCK ((_MWSocket *)s)
static CFOptionFlags sock_wants(_MWSocket *s) { return (s->_types & 3 ? 1 : 0) | (s->_types & 12 ? 2 : 0); }
static CFDataRef sock_name(int fd, BOOL peer) { uint8_t b[128]; uint32_t n = sizeof b; if (peer ? getpeername(fd, b, &n) : getsockname(fd, b, &n)) return NULL; return (CFDataRef)[[NSData alloc] initWithBytes:b length:n]; }
static void sock_ready(void *f, CFOptionFlags r, void *info) {
    _MWSocket *s = [(_MWSocket *)info retain]; CFOptionFlags kind = s->_types & 3;
    if ((r & 1) && kind == 1) s->_call(s, 1, NULL, NULL, s->_c.info);
    else if (r & 1) {   /* accept: the new descriptor; data: what came, empty at the end */
        uint8_t from[128]; uint32_t n = sizeof from; if (kind == 2) { int c = accept(s->_fd, from, &n); if (c >= 0) { NSData *a = [NSData dataWithBytes:from length:n]; s->_call(s, 2, (CFDataRef)a, &c, s->_c.info); } }
        else { NSMutableData *d = [NSMutableData dataWithLength:65536]; long k = recvfrom(s->_fd, d.mutableBytes, d.length, 0, from, &n); d.length = k > 0 ? (NSUInteger)k : 0; NSData *a = [NSData dataWithBytes:from length:k >= 0 && n <= sizeof from ? n : 0]; s->_call(s, 3, (CFDataRef)a, d, s->_c.info); if (k <= 0) s->_types &= ~3ul; }
    }
    if ((r & 2) && s->_f) { if (s->_types & 4) { s->_types &= ~4ul; s->_call(s, 4, NULL, NULL, s->_c.info); } else if (s->_types & 8) { if (!(s->_flags & 0x80)) s->_types &= ~8ul; s->_call(s, 8, NULL, NULL, s->_c.info); } }
    if (s->_f && CFFileDescriptorIsValid(s->_f)) CFFileDescriptorEnableCallBacks(s->_f, sock_wants(s));
    [s release];
}
CFTypeID CFSocketGetTypeID(void) { return 62; }
void *CFSocketCreateWithNative(CFAllocatorRef a, int fd, CFOptionFlags types, sock_call call, const fd_context *c) {
    if (fd < 0) return NULL; _MWSocket *s = [[_MWSocket alloc] init]; s->_fd = fd; s->_types = types; s->_flags = 0x81; s->_call = call; if (c) { s->_c = *c; if (c->retain && c->info) s->_c.info = c->retain(c->info); }
    fd_context own = {.info = s}; s->_f = CFFileDescriptorCreate(NULL, fd, true, sock_ready, &own); if (call) CFFileDescriptorEnableCallBacks(s->_f, sock_wants(s)); return s;
}
void *CFSocketCreate(CFAllocatorRef a, int32_t family, int32_t type, int32_t proto, CFOptionFlags types, sock_call call, const fd_context *c) { return CFSocketCreateWithNative(a, socket(family > 0 ? family : 2, type > 0 ? type : 1, proto > 0 ? proto : 0), types, call, c); }
int CFSocketGetNative(void *s) { return s && SOCK->_f && CFFileDescriptorIsValid(SOCK->_f) ? SOCK->_fd : -1; }
Boolean CFSocketIsValid(void *s) { return CFSocketGetNative(s) >= 0; } void CFSocketGetContext(void *s, fd_context *c) { *c = SOCK->_c; }
void CFSocketInvalidate(void *s) { if (!s || !CFSocketIsValid(s)) return; CFFileDescriptorInvalidate(SOCK->_f); if (SOCK->_c.release && SOCK->_c.info) SOCK->_c.release(SOCK->_c.info); }
CFOptionFlags CFSocketGetSocketFlags(void *s) { return SOCK->_flags; } void CFSocketSetSocketFlags(void *s, CFOptionFlags f) { SOCK->_flags = f; }
void CFSocketEnableCallBacks(void *s, CFOptionFlags t) { if (!CFSocketIsValid(s)) return; SOCK->_types |= t; CFFileDescriptorEnableCallBacks(SOCK->_f, sock_wants(SOCK)); } void CFSocketDisableCallBacks(void *s, CFOptionFlags t) { SOCK->_types &= ~t; }
void *CFSocketCreateRunLoopSource(CFAllocatorRef a, void *s, CFIndex order) { return CFSocketIsValid(s) ? CFFileDescriptorCreateRunLoopSource(a, SOCK->_f, order) : NULL; }
CFDataRef CFSocketCopyAddress(void *s) { return sock_name(CFSocketGetNative(s), NO); } CFDataRef CFSocketCopyPeerAddress(void *s) { return sock_name(CFSocketGetNative(s), YES); }
CFIndex CFSocketSetAddress(void *s, CFDataRef a) { NSData *d = (NSData *)a; int fd = CFSocketGetNative(s); return fd < 0 || bind(fd, d.bytes, (uint32_t)d.length) ? -1 : (listen(fd, 256), 0); }
CFIndex CFSocketConnectToAddress(void *s, CFDataRef a, CFTimeInterval t) { NSData *d = (NSData *)a; int fd = CFSocketGetNative(s); if (t < 0 && fd >= 0) fcntl(fd, 4 /* F_SETFL */, 4 /* O_NONBLOCK */); return fd < 0 || (connect(fd, d.bytes, (uint32_t)d.length) && t >= 0) ? -1 : 0; }
CFIndex CFSocketSendData(void *s, CFDataRef a, CFDataRef data, CFTimeInterval t) { NSData *d = (NSData *)data, *to = (NSData *)a; int fd = CFSocketGetNative(s); long n = fd < 0 ? -1 : to ? sendto(fd, d.bytes, d.length, 0, to.bytes, (uint32_t)to.length) : send(fd, d.bytes, d.length, 0); return n == (long)d.length ? 0 : -1; }

CFDictionaryRef CFNetworkCopySystemProxySettings(void) { return (CFDictionaryRef)[[NSDictionary alloc] init]; }   /* ponytail: the environment's proxies are used without being told here */

/* ---------------- CFHost: a name's addresses ---------------- */
struct mw_addrinfo { int flags, family, socktype, protocol; uint32_t len; char *name; void *addr; struct mw_addrinfo *next; }; extern int getaddrinfo(const char *, const char *, const void *, struct mw_addrinfo **); extern void freeaddrinfo(struct mw_addrinfo *);
@interface _MWHost : NSObject { @public NSString *_name; NSArray *_found; } @end
@implementation _MWHost - (void)dealloc { [_name release]; [_found release]; [super dealloc]; } @end
#define HOST ((_MWHost *)h)
void *CFHostCreateWithName(CFAllocatorRef a, CFStringRef n) { _MWHost *h = [[_MWHost alloc] init]; h->_name = [(NSString *)n copy]; return h; }
/* ponytail: with a client it is looked up at once too, and told before this returns */
typedef void (*host_call)(void *, int, const void *, void *); static const char HOST_CLIENT = 0;
Boolean CFHostSetClient(void *h, host_call call, fd_context *c) { objc_setAssociatedObject(HOST, &HOST_CLIENT, call ? @[[NSValue valueWithPointer:(void *)call], [NSValue valueWithPointer:c ? c->info : NULL]] : nil, OBJC_ASSOCIATION_RETAIN); return true; }
void CFHostScheduleWithRunLoop(void *h, CFRunLoopRef r, CFRunLoopMode m) {} void CFHostUnscheduleFromRunLoop(void *h, CFRunLoopRef r, CFRunLoopMode m) {} void CFHostCancelInfoResolution(void *h, int what) {}
Boolean CFHostStartInfoResolution(void *h, int what, void *error) {
    if (what) return false; NSMutableArray *a = [NSMutableArray array]; struct mw_addrinfo want = {.socktype = 1}, *r = NULL; int e = getaddrinfo([HOST->_name UTF8String], NULL, &want, &r);
    if (!e) { for (struct mw_addrinfo *i = r; i; i = i->next) [a addObject:[NSData dataWithBytes:i->addr length:i->len]]; freeaddrinfo(r); [HOST->_found release]; HOST->_found = [a copy]; }
    struct { long domain; int32_t code; } why = {e ? 12 /* kCFStreamErrorDomainNetDB */ : 0, e}; if (error) memcpy(error, &why, sizeof why);
    NSArray *c = objc_getAssociatedObject(HOST, &HOST_CLIENT); if (c) { ((host_call)[c[0] pointerValue])(h, what, &why, [c[1] pointerValue]); return true; } return !e;
}
CFArrayRef CFHostGetAddressing(void *h, Boolean *done) { if (done) *done = HOST->_found != nil; return (CFArrayRef)HOST->_found; } CFArrayRef CFHostGetNames(void *h, Boolean *done) { if (done) *done = true; return (CFArrayRef)@[HOST->_name]; }

/* ---------------- CoreFoundation ---------------- */
CFNullRef kCFNull; __attribute__((constructor)) static void null_ready(void) { @autoreleasepool { kCFNull = (CFNullRef)[NSNull null]; } }
CFTypeID CFNullGetTypeID(void) { return 16; } CFTypeID CFUUIDGetTypeID(void) { return 58; }
CFHashCode CFHashBytes(uint8_t *b, CFIndex n) { uint64_t h = 1469598103934665603ull; for (CFIndex i = 0; i < n; i++) h = (h ^ b[i]) * 1099511628211ull; return (CFHashCode)h; }
CFArrayRef CFPreferencesCopyKeyList(CFStringRef app, CFStringRef user, CFStringRef host) { NSString *a = (NSString *)app; if (!a || [a isEqualToString:(NSString *)kCFPreferencesCurrentApplication]) a = [[NSBundle mainBundle] bundleIdentifier]; NSArray *k = a ? [[[NSUserDefaults standardUserDefaults] persistentDomainForName:a] allKeys] : nil; return [k count] ? (CFArrayRef)[k retain] : NULL; }
CFDictionaryRef CFPreferencesCopyMultiple(CFArrayRef keys, CFStringRef app, CFStringRef user, CFStringRef host) {
    NSMutableDictionary *d = [[NSMutableDictionary alloc] init]; NSArray *k = keys ? [(NSArray *)keys retain] : (NSArray *)CFPreferencesCopyKeyList(app, user, host);
    for (NSString *x in k) { id v = (id)CFPreferencesCopyAppValue((CFStringRef)x, app); if (v) d[x] = v; [v release]; } [k release]; return (CFDictionaryRef)d;
}
void CFPreferencesSetMultiple(CFDictionaryRef set, CFArrayRef gone, CFStringRef app, CFStringRef user, CFStringRef host) { for (NSString *k in (NSArray *)gone) CFPreferencesSetAppValue((CFStringRef)k, NULL, app); for (NSString *k in (NSDictionary *)set) CFPreferencesSetAppValue((CFStringRef)k, ((NSDictionary *)set)[k], app); }
void CFPreferencesRemoveSuitePreferencesFromApp(CFStringRef app, CFStringRef suite) { [[NSUserDefaults standardUserDefaults] removeSuiteNamed:(NSString *)suite]; }
CFArrayRef CFLocaleCopyPreferredLanguages(void) { return (CFArrayRef)[[NSLocale preferredLanguages] copy]; }
CFDictionaryRef CFBundleCopyInfoDictionaryForURL(CFURLRef u) { NSURL *x = (NSURL *)u; BOOL d = NO; if ([[NSFileManager defaultManager] fileExistsAtPath:[x path] isDirectory:&d] && d) return CFBundleCopyInfoDictionaryInDirectory(u); return (CFDictionaryRef)[[NSDictionary alloc] initWithContentsOfURL:x]; }
void _CFBundleFlushBundleCaches(void *b) {}
void CFStringCapitalize(CFMutableStringRef s, CFLocaleRef l) { [(NSMutableString *)s setString:[(NSString *)s capitalizedString]]; }
uint32_t CFStringGetMostCompatibleMacStringEncoding(uint32_t e) { return e == 0x0500 ? 0 : e; }   /* Windows Latin 1: MacRoman */
CFStringRef CFXMLCreateStringByEscapingEntities(CFAllocatorRef a, CFStringRef s, CFDictionaryRef extra) {
    NSMutableString *o = [(NSString *)s mutableCopy]; NSString *w[][2] = {{@"&", @"&amp;"}, {@"<", @"&lt;"}, {@">", @"&gt;"}, {@"\"", @"&quot;"}, {@"'", @"&apos;"}};
    for (int i = 0; i < 5; i++) [o replaceOccurrencesOfString:w[i][0] withString:w[i][1] options:0 range:NSMakeRange(0, [o length])]; return (CFStringRef)o;
}
Boolean CFMachPortIsValid(void *p) { return p != NULL; }

/* ---------------- Foundation ---------------- */
#define K(n, v) NSString *const n = @v;
K(NSFileBusy, "NSFileBusy") K(NSGregorianCalendar, "gregorian") K(NSThreadWillExitNotification, "NSThreadWillExitNotification") K(NSMetadataItemFSNameKey, "kMDItemFSName") K(NSMetadataItemURLKey, "kMDItemURL") K(NSMetadataQueryUbiquitousDataScope, "NSMetadataQueryUbiquitousDataScope")
K(NSUserActivityTypeBrowsingWeb, "NSUserActivityTypeBrowsingWeb")
NSRange NSRangeFromString(NSString *s) {   /* the first two whole numbers in it */
    NSUInteger v[2] = {0, 0}; int n = 0; NSScanner *c = [NSScanner scannerWithString:s ?: @""]; c.charactersToBeSkipped = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    long long x; while (n < 2 && [c scanLongLong:&x]) v[n++] = (NSUInteger)x; return NSMakeRange(v[0], v[1]);
}
/* what the person is doing, to be gone on with on another device: kept, and offered to none */
@interface NSUserActivity : NSObject @property (copy) NSString *activityType, *title, *targetContentIdentifier, *persistentIdentifier; @property (copy) NSDictionary *userInfo; @property (copy) NSSet *requiredUserInfoKeys, *keywords; @property (copy) NSURL *webpageURL, *referrerURL; @property (copy) NSDate *expirationDate;
@property (assign) id delegate; @property BOOL needsSave, eligibleForHandoff, eligibleForSearch, eligibleForPublicIndexing, eligibleForPrediction, supportsContinuationStreams; @property (retain) id contentAttributeSet, appEntityIdentifier; @end
@implementation NSUserActivity
- (instancetype)initWithActivityType:(NSString *)t { if ((self = [super init])) { _activityType = [t copy]; _eligibleForHandoff = YES; } return self; } - (instancetype)init { return [self initWithActivityType:[[NSBundle mainBundle] bundleIdentifier] ?: @""]; }
- (void)dealloc { [_activityType release]; [_title release]; [_targetContentIdentifier release]; [_persistentIdentifier release]; [_userInfo release]; [_requiredUserInfoKeys release]; [_keywords release]; [_webpageURL release]; [_referrerURL release]; [_expirationDate release]; [_contentAttributeSet release]; [_appEntityIdentifier release]; [super dealloc]; }
- (BOOL)isEligibleForHandoff { return _eligibleForHandoff; } - (BOOL)isEligibleForSearch { return _eligibleForSearch; } - (BOOL)isEligibleForPublicIndexing { return _eligibleForPublicIndexing; } - (BOOL)isEligibleForPrediction { return _eligibleForPrediction; }
- (void)addUserInfoEntriesFromDictionary:(NSDictionary *)d { NSMutableDictionary *m = [[_userInfo ?: @{} mutableCopy] autorelease]; [m addEntriesFromDictionary:d]; self.userInfo = m; }
- (void)becomeCurrent {} - (void)resignCurrent {} - (void)invalidate {} + (void)deleteAllSavedUserActivitiesWithCompletionHandler:(void (^)(void))h { if (h) h(); } + (void)deleteSavedUserActivitiesWithPersistentIdentifiers:(NSArray *)a completionHandler:(void (^)(void))h { if (h) h(); }
@end
@interface NSMetadataItem : NSObject { NSURL *_url; } @end   /* no index to ask: what the file itself says */
@implementation NSMetadataItem
- (instancetype)initWithURL:(NSURL *)u { _url = [u copy]; return self; } - (void)dealloc { [_url release]; [super dealloc]; } - (NSArray *)attributes { return @[@"kMDItemPath", @"kMDItemURL", @"kMDItemFSName", @"kMDItemDisplayName", @"kMDItemFSSize", @"kMDItemFSContentChangeDate", @"kMDItemFSCreationDate"]; }
- (id)valueForAttribute:(NSString *)k {
    NSString *p = [_url path]; NSDictionary *a = [[NSFileManager defaultManager] attributesOfItemAtPath:p error:NULL]; if (!a) return nil;
    return [k isEqualToString:@"kMDItemPath"] ? p : [k isEqualToString:@"kMDItemURL"] ? _url : [k isEqualToString:@"kMDItemFSName"] ? [p lastPathComponent] : [k isEqualToString:@"kMDItemDisplayName"] ? [[NSFileManager defaultManager] displayNameAtPath:p] : [k isEqualToString:@"kMDItemFSSize"] ? a[NSFileSize] : [k isEqualToString:@"kMDItemFSContentChangeDate"] ? a[NSFileModificationDate] : [k isEqualToString:@"kMDItemFSCreationDate"] ? a[NSFileCreationDate] : [k isEqualToString:@"kMDItemCFBundleIdentifier"] ? [[NSBundle bundleWithPath:p] bundleIdentifier] : nil;
}
- (NSDictionary *)valuesForAttributes:(NSArray *)k { NSMutableDictionary *d = [NSMutableDictionary dictionary]; for (NSString *x in k) { id v = [self valueForAttribute:x]; if (v) d[x] = v; } return d; }
@end
@interface NSScriptExecutionContext : NSObject @property (retain) id topLevelObject, objectBeingTested, rangeContainerObject; @end
@implementation NSScriptExecutionContext + (instancetype)sharedScriptExecutionContext { static id s; if (!s) s = [[self alloc] init]; return s; } - (void)dealloc { [_topLevelObject release]; [_objectBeingTested release]; [_rangeContainerObject release]; [super dealloc]; } @end
@class NSScriptCommand; @interface NSScriptCommand : NSObject @end
#define COMMAND(n) @interface n : NSScriptCommand @end @implementation n @end
COMMAND(NSCreateCommand) COMMAND(NSDeleteCommand) COMMAND(NSCloneCommand) COMMAND(NSExistsCommand) COMMAND(NSMoveCommand) COMMAND(NSGetCommand) COMMAND(NSSetCommand) COMMAND(NSCountCommand) COMMAND(NSCloseCommand) COMMAND(NSQuitCommand)
@interface NSScriptObjectSpecifier : NSObject @end @interface NSPropertySpecifier : NSScriptObjectSpecifier @end @implementation NSPropertySpecifier @end
@interface NSNameSpecifier : NSScriptObjectSpecifier @property (copy) NSString *name; @end @implementation NSNameSpecifier @end
@interface NSClassDescription : NSObject @end @interface NSScriptClassDescription : NSClassDescription @end @implementation NSScriptClassDescription @end
/* a program of the person's own, run on a file in the scripts folder: NSUserUnixTask runs it, the others need a service that is not here */
static NSError *no_script(void) { return [NSError errorWithDomain:NSCocoaErrorDomain code:4 userInfo:nil]; }
@interface NSUserScriptTask : NSObject { @protected NSURL *_url; } @end
@implementation NSUserScriptTask
- (instancetype)initWithURL:(NSURL *)u error:(NSError **)e { if (![[NSFileManager defaultManager] fileExistsAtPath:[u path]]) { if (e) *e = no_script(); [self release]; return nil; } _url = [u copy]; return self; } - (void)dealloc { [_url release]; [super dealloc]; } - (NSURL *)scriptURL { return _url; }
- (void)executeWithCompletionHandler:(void (^)(NSError *))h { if (h) dispatch_async(&_dispatch_main_q, ^{ h(no_script()); }); }
@end
@interface NSUserAppleScriptTask : NSUserScriptTask @end @implementation NSUserAppleScriptTask - (void)executeWithAppleEvent:(id)e completionHandler:(void (^)(id, NSError *))h { if (h) dispatch_async(&_dispatch_main_q, ^{ h(nil, no_script()); }); } @end
@interface NSUserAutomatorTask : NSUserScriptTask @end @implementation NSUserAutomatorTask - (void)executeWithInput:(id)i completionHandler:(void (^)(id, NSError *))h { if (h) dispatch_async(&_dispatch_main_q, ^{ h(nil, no_script()); }); } @end
@interface NSUserUnixTask : NSUserScriptTask @property (retain) NSFileHandle *standardInput, *standardOutput, *standardError; @end
@implementation NSUserUnixTask
- (void)dealloc { [_standardInput release]; [_standardOutput release]; [_standardError release]; [super dealloc]; }
- (void)executeWithArguments:(NSArray *)a completionHandler:(void (^)(NSError *))h {
    NSTask *t = [[[NSTask alloc] init] autorelease]; t.executableURL = _url; t.arguments = a ?: @[]; if (_standardInput) t.standardInput = _standardInput; if (_standardOutput) t.standardOutput = _standardOutput; if (_standardError) t.standardError = _standardError;
    h = [[h copy] autorelease]; t.terminationHandler = ^(NSTask *x) { if (h) h(x.terminationStatus ? [NSError errorWithDomain:NSPOSIXErrorDomain code:x.terminationStatus userInfo:nil] : nil); }; NSError *e = nil; if (![t launchAndReturnError:&e] && h) h(e);
}
- (void)executeWithCompletionHandler:(void (^)(NSError *))h { [self executeWithArguments:nil completionHandler:h]; }
@end
@interface NSFileAccessIntent : NSObject @property (retain) NSURL *URL; @end
@implementation NSFileAccessIntent + (instancetype)readingIntentWithURL:(NSURL *)u options:(NSUInteger)o { NSFileAccessIntent *i = [[[self alloc] init] autorelease]; i.URL = u; return i; } + (instancetype)writingIntentWithURL:(NSURL *)u options:(NSUInteger)o { return [self readingIntentWithURL:u options:o]; } - (void)dealloc { [_URL release]; [super dealloc]; } @end
@interface NSExtensionItem : NSObject @property (copy) NSAttributedString *attributedTitle, *attributedContentText; @property (copy) NSArray *attachments; @property (copy) NSDictionary *userInfo; @end
@implementation NSExtensionItem - (void)dealloc { [_attributedTitle release]; [_attributedContentText release]; [_attachments release]; [_userInfo release]; [super dealloc]; } @end
@interface NSSecureUnarchiveFromDataTransformer : NSValueTransformer @end
@implementation NSSecureUnarchiveFromDataTransformer
+ (BOOL)allowsReverseTransformation { return YES; } + (NSArray *)allowedTopLevelClasses { return @[[NSArray class], [NSDictionary class], [NSSet class], [NSString class], [NSNumber class], [NSDate class], [NSData class], [NSURL class], [NSUUID class], [NSNull class]]; }
- (id)transformedValue:(id)d { return [d isKindOfClass:[NSData class]] ? [NSKeyedUnarchiver unarchivedObjectOfClasses:[NSSet setWithArray:[[self class] allowedTopLevelClasses]] fromData:d error:NULL] : nil; }
- (id)reverseTransformedValue:(id)v { return v ? [NSKeyedArchiver archivedDataWithRootObject:v requiringSecureCoding:YES error:NULL] : nil; }
@end
@implementation NSTask (ScionPieces) - (NSInteger)qualityOfService { return -1; } - (void)setQualityOfService:(NSInteger)q {} @end
@implementation NSProgress (ScionPieces) - (instancetype)initWithParent:(NSProgress *)p userInfo:(NSDictionary *)i { self = [self init]; for (NSString *k in i) [self setUserInfoObject:i[k] forKey:k]; return self; } @end
@implementation NSBundle (ScionPieces)
- (NSString *)pathForSoundResource:(NSString *)n { for (NSString *t in @[@"", @"aiff", @"aif", @"wav", @"caf", @"mp3", @"m4a"]) { NSString *p = [self pathForResource:n ofType:t]; if (p) return p; } return nil; }
- (NSURL *)URLForSoundResource:(NSString *)n { NSString *p = [self pathForSoundResource:n]; return p ? [NSURL fileURLWithPath:p] : nil; }
@end
