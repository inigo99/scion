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
