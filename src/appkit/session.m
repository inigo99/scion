/* session.m — what menu bar utilities ask of the Mac around them and has no counterpart here, answered as a Mac answers when
 * the permission is not given or the thing is not there: what other apps show in their windows (others.m has the windows), the
 * keychain (nothing stored), input sources, the Touch Bar, power assertions of others. Also the small classes and
 * the names (constants) that come with them. An app that only looks starts; one that lives off these cannot do its work. */
#import "internal.h"

/* ======================================================================= accessibility and events of other apps */
#define KEY(n) NSString *const n = @#n;
KEY(kAXTrustedCheckOptionPrompt)
enum { AX_DISABLED = -25211 };   /* kAXErrorAPIDisabled */
int AXObserverCreate(int pid, void *cb, CFTypeRef *o) { if (o) *o = NULL; return AX_DISABLED; }
int AXObserverAddNotification(CFTypeRef o, CFTypeRef e, CFStringRef n, void *ctx) { return AX_DISABLED; }
int AXObserverRemoveNotification(CFTypeRef o, CFTypeRef e, CFStringRef n) { return AX_DISABLED; }
CFTypeRef AXObserverGetRunLoopSource(CFTypeRef o) { return NULL; }
CFTypeRef CGEventSourceCreate(int state) { return NULL; }
double CGEventSourceSecondsSinceLastEventType(int state, uint32_t type) { return 0; }   /* the user is there */
uint64_t CGEventSourceFlagsState(int state) { return [NSEvent modifierFlags]; }
void CGEventSourceSetLocalEventsFilterDuringSuppressionState(CFTypeRef s, uint32_t f, uint32_t st) { }
int AXObserverCreateWithInfoCallback(int pid, void *cb, CFTypeRef *o) { if (o) *o = NULL; return AX_DISABLED; }
void CGEventSourceSetLocalEventsSuppressionInterval(CFTypeRef s, double t) { } double CGEventSourceGetLocalEventsSuppressionInterval(CFTypeRef s) { return .25; }
bool CGPreflightPostEventAccess(void) { return false; }
bool CGRequestPostEventAccess(void) { return false; }
bool CGPreflightScreenCaptureAccess(void) { return false; }

/* ---------------- event taps: the keys and clicks given to any program, once the user has said so to this app. It is asked at each start until then,
 * and "no" is what Return and Escape answer. ponytail: they listen only; one that would change or stop events gets NULL, as without permission */
@interface _MWEventTap : NSObject { @public CFTypeRef (*cb)(void *, uint32_t, CFTypeRef, void *); void *ctx; uint64_t mask; BOOL on; } @end
static _MWEventTap *g_taps[16]; static NSString *const LISTEN = @"ScionMaySeeKeysEverywhere";
static void listen_again(void) {
    uint64_t m = 0; for (int i = 0; i < 16; i++) if (g_taps[i] && g_taps[i]->on) m |= g_taps[i]->mask;
    uint32_t h = 0; static const struct { uint64_t of; int type; } all[] = {{1 << 10, UI_EV_KEY_DOWN}, {1 << 11, UI_EV_KEY_UP}, {1 << 12, UI_EV_FLAGS}, {1 << 1 | 1 << 3 | 1 << 25, UI_EV_MOUSE_DOWN}, {1 << 2 | 1 << 4 | 1 << 26, UI_EV_MOUSE_UP}, {1 << 5 | 1 << 6 | 1 << 7 | 1 << 27, UI_EV_MOUSE_MOVE}, {1 << 22, UI_EV_SCROLL}};
    for (int i = 0; i < 7; i++) if (m & all[i].of) h |= 1u << all[i].type;
    ui(UI_LISTEN, h, 0, 0, 0, 0);
}
static void tap_gone(_MWEventTap *t) { for (int i = 0; i < 16; i++) if (g_taps[i] == t) { g_taps[i] = nil; listen_again(); return; } }
@implementation _MWEventTap - (void)dealloc { tap_gone(self); [super dealloc]; } @end
static BOOL may_listen(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:LISTEN]; }
static BOOL ask_to_listen(void) {
    static BOOL asked; if (may_listen()) return YES; if (asked || ![NSThread isMainThread] || !NSApp) return NO; asked = YES;
    if (ui(UI_LISTEN, 0, 0, 0, 0, 0) != 1) return NO;
    NSAlert *a = [[[NSAlert alloc] init] autorelease]; BOOL es = [[NSLocale preferredLanguages].firstObject hasPrefix:@"es"]; NSString *who = [NSProcessInfo processInfo].processName; a.alertStyle = NSAlertStyleCritical;
    a.messageText = [NSString stringWithFormat:es ? @"“%@” quiere ver todo lo que tecleas" : @"“%@” would like to see everything you type", who];
    a.informativeText = es ? @"Verá las teclas y los clics que das en cualquier programa, contraseñas incluidas: a diferencia de un Mac, aquí no se le ocultan. Permítelo solo si te fías de esta app."
                           : @"It will see the keys and clicks you give to any program, passwords included: unlike on a Mac, they are not hidden from it here. Allow it only if you trust this app.";
    [a addButtonWithTitle:es ? @"No permitir" : @"Don’t Allow"]; [a addButtonWithTitle:es ? @"Permitir" : @"Allow"];
    if ([a runModal] == NSAlertSecondButtonReturn) { [[NSUserDefaults standardUserDefaults] setBool:YES forKey:LISTEN]; [[NSUserDefaults standardUserDefaults] synchronize]; }
    return may_listen();
}
CFTypeRef CGEventTapCreate(int where, int place, int opts, uint64_t mask, void *cb, void *ctx) {
    int i = 0; while (i < 16 && g_taps[i]) i++; if (i == 16 || !(opts & 1) || !cb || !ask_to_listen()) return NULL;
    _MWEventTap *t = [[_MWEventTap alloc] init]; t->cb = cb; t->ctx = ctx; t->mask = mask; t->on = YES;
    g_taps[i] = t; listen_again(); return (CFTypeRef)t;
}
CFTypeRef CGEventTapCreateForPid(int pid, int place, int opts, uint64_t mask, void *cb, void *ctx) { return NULL; }
void CGEventTapEnable(CFTypeRef t, bool on) { if (t && ((_MWEventTap *)t)->on != on) { ((_MWEventTap *)t)->on = on; listen_again(); } } bool CGEventTapIsEnabled(CFTypeRef t) { return t && ((_MWEventTap *)t)->on; }
bool CGPreflightListenEventAccess(void) { return may_listen(); } bool CGRequestListenEventAccess(void) { return ask_to_listen(); }
uint32_t CGEventGetType(CFTypeRef e); CFTypeRef CFRunLoopSourceCreate(void *, long, void *);
void mw_heard(NSEvent *e) {
    CFTypeRef c = e.CGEvent; uint32_t k = CGEventGetType(c); 
    for (int i = 0; i < 16; i++) { _MWEventTap *t = [g_taps[i] retain]; if (t && t->on && t->mask >> k & 1) t->cb(NULL, k, c, t->ctx); [t release]; }
}
/* the source is what a program adds to its loop: nobody signals it, events come with this program's own */
CFTypeRef CFMachPortCreateRunLoopSource(CFTypeRef a, CFTypeRef p, long order) { if (!p) return NULL; long c[10] = {0} /* CFRunLoopSourceContext */; return CFRunLoopSourceCreate(NULL, order, c); }
void CFMachPortInvalidate(CFTypeRef p) { if ([(id)p isKindOfClass:[_MWEventTap class]]) tap_gone((_MWEventTap *)p); }

/* the lists of a Mac's login items and recent files: there, and empty (the rest is in stubs.c) */
CFTypeRef LSSharedFileListCreate(CFTypeRef a, CFTypeRef type, CFTypeRef o) { return (CFTypeRef)[[NSArray alloc] init]; } CFTypeRef LSSharedFileListCopySnapshot(CFTypeRef l, uint32_t *seed) { if (seed) *seed = 0; return (CFTypeRef)[(id)l copy]; }

/* ======================================================================= other windows, the login session, displays */
CFArrayRef CGWindowListCreateDescriptionFromArray(CFArrayRef a) { return (CFArrayRef)[[NSArray alloc] init]; }
CFStringRef SCDynamicStoreCopyConsoleUser(CFTypeRef store, uint32_t *uid, uint32_t *gid) {
    if (uid) *uid = 501; if (gid) *gid = 20;
    return (CFStringRef)[NSUserName() copy];
}
CGImageRef CGWindowListCreateImageFromArray(CGRect r, CFArrayRef a, uint32_t o) { return NULL; }
/* the window server's own calls, which utilities of the menu bar and of spaces use: one space, and no window of another app in it */
uint64_t CGSGetActiveSpace(int c) { return 1; } int CGSSpaceGetType(int c, uint64_t space) { return 0; } CFArrayRef CGSCopySpacesForWindows(int c, int mask, CFArrayRef w) { return [(NSArray *)w count] ? (CFArrayRef)[@[@1] retain] : (CFArrayRef)[@[] retain]; }
static int no_windows(int *n) { if (n) *n = 0; return 0; }
int CGSGetWindowCount(int c, int of, int *n) { return no_windows(n); } int CGSGetOnScreenWindowCount(int c, int of, int *n) { return no_windows(n); }
int CGSGetWindowList(int c, int of, int size, uint32_t *w, int *n) { return no_windows(n); } int CGSGetOnScreenWindowList(int c, int of, int size, uint32_t *w, int *n) { return no_windows(n); } int CGSGetProcessMenuBarWindowList(int c, int of, int size, uint32_t *w, int *n) { return no_windows(n); }
int CGSGetScreenRectForWindow(int c, uint32_t w, CGRect *r) { if (r) *r = CGRectZero; return 1001; /* kCGErrorIllegalArgument */ } bool CGSEventIsAppUnresponsive(int c, const void *psn) { return false; } int CGSSetConnectionProperty(int c, int of, CFStringRef k, CFTypeRef v) { return 0; }
bool CGDisplayIsMain(uint32_t d) { return d == CGMainDisplayID(); }
bool CGDisplayIsBuiltin(uint32_t d) { return false; }
uint32_t CGDisplayVendorNumber(uint32_t d) { return 0; }
uint32_t CGDisplayModelNumber(uint32_t d) { return 0; }
uint32_t CGDisplaySerialNumber(uint32_t d) { return 0; }

/* ======================================================================= power assertions, authorization, the keychain */
int IOPMCopyAssertionsByProcess(CFDictionaryRef *d) { if (d) *d = (CFDictionaryRef)[[NSDictionary alloc] init]; return 0; }
int AuthorizationRightGet(const char *name, CFDictionaryRef *d) { if (d) *d = NULL; return -60005; }   /* errAuthorizationDenied */
int AuthorizationRightSet(void *a, const char *n, CFTypeRef def, CFStringRef desc, CFTypeRef b, CFStringRef t) { return -60005; }
KEY(kSecClass) KEY(kSecClassGenericPassword) KEY(kSecClassKey) KEY(kSecAttrService) KEY(kSecAttrAccount) KEY(kSecAttrAccessGroup) KEY(kSecAttrGeneric) KEY(kSecAttrAccessible)
KEY(kSecAttrAccessibleAfterFirstUnlock) KEY(kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly) KEY(kSecAttrApplicationTag) KEY(kSecAttrKeyType) KEY(kSecAttrKeyTypeRSA)
KEY(kSecValueData) KEY(kSecValueRef) KEY(kSecReturnData) KEY(kSecReturnRef) KEY(kSecReturnAttributes) KEY(kSecMatchLimit) KEY(kSecMatchLimitOne)
/* nothing is found and nothing can be stored: an app must not believe that a password was kept.
 * ponytail: the host's credential store (Credential Manager, libsecret) if an app needs it */
int SecKeychainItemCopyAccess(CFTypeRef i, CFTypeRef *a) { if (a) *a = NULL; return -25300; } unsigned long SecKeychainItemGetTypeID(void) { return 0x4b49; } int SecKeychainSetUserInteractionAllowed(unsigned char y) { return 0; }
CFArrayRef SecAccessCopyMatchingACLList(CFTypeRef a, CFTypeRef tag) { return NULL; } int SecACLCopyContents(CFTypeRef acl, CFArrayRef *apps, CFStringRef *d, uint16_t *p) { if (apps) *apps = NULL; if (d) *d = NULL; return -25291; }
int SecItemCopyMatching(CFDictionaryRef q, CFTypeRef *r) { if (r) *r = NULL; return -25300; }    /* errSecItemNotFound */
int SecItemAdd(CFDictionaryRef q, CFTypeRef *r) { if (r) *r = NULL; return -25291; }             /* errSecNotAvailable */
int SecItemUpdate(CFDictionaryRef q, CFDictionaryRef a) { return -25300; }
int SecItemDelete(CFDictionaryRef q) { return -25300; }

/* whether a bundle carries a signature, which is all that is known of it: SecStaticCodeCheckValidityWithErrors always fails */
int SecStaticCodeCreateWithPath(CFURLRef url, uint32_t f, CFTypeRef *code) {
    NSString *p = [(NSURL *)url path]; NSFileManager *m = [NSFileManager defaultManager];
    BOOL is = [m fileExistsAtPath:[p stringByAppendingPathComponent:@"Contents/_CodeSignature/CodeResources"]] || [m fileExistsAtPath:[p stringByAppendingPathComponent:@"_CodeSignature/CodeResources"]];
    if (code) *code = is ? (CFTypeRef)[[NSString alloc] initWithFormat:@"scion.code:%@", p] : NULL;   /* (more.m reads its information) */
    return is ? 0 : -67062;   /* errSecCSUnsigned */
}
int SecCodeCopyDesignatedRequirement(CFTypeRef code, uint32_t f, CFTypeRef *req) { if (req) *req = code ? (CFTypeRef)[[NSObject alloc] init] : NULL; return code ? 0 : -67062; }

/* ======================================================================= keyboard input sources */
KEY(kTISNotifySelectedKeyboardInputSourceChanged) KEY(kTISNotifyEnabledKeyboardInputSourcesChanged) KEY(kTISPropertyInputSourceIsSelected) KEY(kTISPropertyInputSourceIsSelectCapable)
KEY(kTISPropertyInputSourceIsEnabled) KEY(kTISPropertyInputSourceIsEnableCapable) KEY(kTISPropertyInputSourceIsASCIICapable) KEY(kTISPropertyInputModeID)
KEY(kTISPropertyInputSourceID) KEY(kTISPropertyLocalizedName) KEY(kTISPropertyUnicodeKeyLayoutData) KEY(kTISPropertyInputSourceCategory) KEY(kTISPropertyInputSourceType)
KEY(kTISPropertyInputSourceLanguages) KEY(kTISCategoryKeyboardInputSource) KEY(kTISTypeKeyboardLayout)
/* one input source, the U.S. layout: apps use it to name keys and to find the key of a shortcut. What is typed comes from the
 * system's own layout (UI events). ponytail: the host's layout here too, if shortcuts are asked for by their printed letter */
@interface _MWInputSource : NSObject @end
@implementation _MWInputSource @end
static CFTypeRef input_source(void) { static id s; return (CFTypeRef)[(s ?: (s = [[_MWInputSource alloc] init])) retain]; }
CFTypeRef TISCopyCurrentKeyboardInputSource(void) { return input_source(); }
CFTypeRef TISCopyCurrentKeyboardLayoutInputSource(void) { return input_source(); }
CFTypeRef TISCopyCurrentASCIICapableKeyboardInputSource(void) { return input_source(); }
CFTypeRef TISCopyCurrentASCIICapableKeyboardLayoutInputSource(void) { return input_source(); }
CFTypeRef TISCopyInputSourceForLanguage(CFStringRef l) { return input_source(); }
int TISSelectInputSource(CFTypeRef s) { return 0; }
CFArrayRef TISCreateInputSourceList(CFDictionaryRef p, unsigned char all) { return (CFArrayRef)[[NSArray alloc] initWithObjects:[(id)input_source() autorelease], nil]; }
void *TISGetInputSourceProperty(CFTypeRef src, CFStringRef key) {
    static NSDictionary *d;
    if (!d) d = [@{kTISPropertyInputSourceID: @"com.apple.keylayout.US", kTISPropertyLocalizedName: @"U.S.", kTISPropertyUnicodeKeyLayoutData: [NSData dataWithBytes:"US layout" length:9],
        kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource, kTISPropertyInputSourceType: kTISTypeKeyboardLayout, kTISPropertyInputSourceLanguages: @[@"en"],
        kTISPropertyInputSourceIsASCIICapable: @YES, kTISPropertyInputSourceIsSelected: @YES, kTISPropertyInputSourceIsEnabled: @YES, kTISPropertyInputSourceIsSelectCapable: @YES, kTISPropertyInputSourceIsEnableCapable: @YES} retain];
    return src ? d[(NSString *)key] : nil;
}
/* the character of a key in that layout; mods: the Carbon modifiers >> 8 (2 is Shift, 4 Caps Lock) */
int UCKeyTranslate(const void *layout, uint16_t code, uint16_t action, uint32_t mods, uint32_t kbd, uint32_t opts, uint32_t *dead, unsigned long max, unsigned long *len, uint16_t *out) {
    static const char plain[] = "asdfhgzxcv\0bqweryt123465=97-80]ou[ip\rlj'k;\\,/nm.\t `", shift[] = "ASDFHGZXCV\0BQWERYT!@#$^%+(&_*)}OU{IP\rLJ\"K:|<?NM>\t ~";
    static const uint8_t more[][2] = {{51, 8}, {53, 27}, {65, '.'}, {67, '*'}, {69, '+'}, {71, 27}, {75, '/'}, {76, 3}, {78, '-'}, {81, '='}, {82, '0'}, {83, '1'}, {84, '2'}, {85, '3'}, {86, '4'}, {87, '5'},
        {88, '6'}, {89, '7'}, {91, '8'}, {92, '9'}, {114, 5}, {115, 1}, {116, 11}, {117, 127}, {119, 4}, {121, 12}, {123, 28}, {124, 29}, {125, 31}, {126, 30}};
    uint16_t c = 0;
    if (code < sizeof plain - 1) { c = (uint8_t)((mods & 2) ? shift : plain)[code]; if ((mods & 4) && c >= 'a' && c <= 'z') c -= 32; }
    else for (size_t i = 0; i < sizeof more / sizeof *more; i++) if (more[i][0] == code) c = more[i][1];
    if (dead) *dead = 0;
    if (len) *len = c && max ? 1 : 0;
    if (c && max && out) out[0] = c;
    return 0;
}

/* ======================================================================= Core Foundation: sources nobody signals */
CFTypeRef CFAutorelease(CFTypeRef x) { return (CFTypeRef)[(id)x autorelease]; }
CFTypeRef IOPSNotificationCreateRunLoopSource(void *cb, void *ctx) { return NULL; }
uint32_t CFStringConvertIANACharSetNameToEncoding(CFStringRef n) {
    NSString *s = [(NSString *)n lowercaseString];
    return [s isEqualToString:@"utf-8"] ? 0x08000100 : [s isEqualToString:@"us-ascii"] ? 0x0600 : [s isEqualToString:@"iso-8859-1"] ? 0x0201 : [s isEqualToString:@"windows-1252"] ? 0x0500
         : [s isEqualToString:@"utf-16"] ? 0x0100 : 0xffffffff;   /* kCFStringEncodingInvalidId */
}

/* ======================================================================= names */
#define NAME(n, v) NSString *const n = v;
NAME(NSImageNameAdvanced, @"NSAdvanced") NAME(NSImageNameComputer, @"NSComputer") NAME(NSImageNameNetwork, @"NSNetwork") NAME(NSImageNamePreferencesGeneral, @"NSPreferencesGeneral")
NAME(NSImageNameSmartBadgeTemplate, @"NSSmartBadgeTemplate") NAME(NSImageNameTouchBarRemoveTemplate, @"NSTouchBarRemoveTemplate") NAME(NSImageNameTouchBarIconViewTemplate, @"NSTouchBarIconViewTemplate")
NAME(NSConditionallySetsEnabledBindingOption, @"NSConditionallySetsEnabled") NAME(NSRaisesForNotApplicableKeysBindingOption, @"NSRaisesForNotApplicableKeys")
NAME(NSContentObjectBinding, @"contentObject") NAME(NSMaxValueBinding, @"maxValue") NAME(NSControlTintDidChangeNotification, @"NSControlTintDidChangeNotification")
KEY(NSWorkspaceSessionDidBecomeActiveNotification) KEY(NSWorkspaceSessionDidResignActiveNotification) KEY(NSWorkspaceDidRenameVolumeNotification) KEY(NSWorkspaceActiveSpaceDidChangeNotification)
KEY(NSWorkspaceDidLaunchApplicationNotification) KEY(NSWorkspaceDidTerminateApplicationNotification) KEY(NSWorkspaceDidHideApplicationNotification) KEY(NSWorkspaceDidUnhideApplicationNotification)
KEY(NSWorkspaceApplicationKey) NAME(NSFilenamesPboardType, @"NSFilenamesPboardType") NAME(kMDItemContentType, @"kMDItemContentType")
NAME(NSFileTypeSocket, @"NSFileTypeSocket") NAME(NSFileTypeCharacterSpecial, @"NSFileTypeCharacterSpecial") NAME(NSFileTypeBlockSpecial, @"NSFileTypeBlockSpecial")
NAME(NSAccessibilityLayoutChangedNotification, @"AXLayoutChanged") NAME(NSAccessibilityTitleChangedNotification, @"AXTitleChanged") NAME(NSAccessibilityValueChangedNotification, @"AXValueChanged")
NAME(NSAccessibilityUIElementsKey, @"AXUIElementsKey")
void NSAccessibilityPostNotification(id e, NSString *n) { }
const CGFloat NSViewNoIntrinsicMetric = -1;
NSString *NSFileTypeForHFSTypeCode(uint32_t c) { char s[7] = {'\'', (char)(c >> 24), (char)(c >> 16), (char)(c >> 8), (char)c, '\'', 0}; return [NSString stringWithUTF8String:s]; }
int GetProcessForPID(int pid, void *psn) { if (psn) memset(psn, 0, 8); return -600; }   /* procNotFound */
int CopyProcessName(const void *psn, CFStringRef *n) { if (n) *n = NULL; return -600; }

/* ======================================================================= classes */
/* properties an object only carries: any setter is accepted and any getter answers nil or 0 */
static void inert_set(id self, SEL _cmd, void *v) { }
static uint64_t inert_get(id self, SEL _cmd) { return 0; }
@interface _MWInert : NSObject @end
@implementation _MWInert
+ (BOOL)resolveInstanceMethod:(SEL)s {
    const char *n = sel_getName(s); size_t l = strlen(n); const char *c = strchr(n, ':');
    if (!c) return class_addMethod(self, s, (IMP)inert_get, "Q@:");
    if (c == n + l - 1 && !strncmp(n, "set", 3)) return class_addMethod(self, s, (IMP)inert_set, "v@:@");
    return [super resolveInstanceMethod:s];
}
@end
#define INERT_OF(c, super_) @interface c : super_ @end @implementation c @end
#define INERT(c) @interface c : _MWInert @end @implementation c @end
INERT(NSTouchBar)   /* there is no Touch Bar: nobody asks a provider for its items */
@implementation NSTouchBar (Menu) + (BOOL)isAutomaticCustomizeTouchBarMenuItemEnabled { return NO; } + (void)setAutomaticCustomizeTouchBarMenuItemEnabled:(BOOL)f { } @end
INERT(NSTouchBarItem)
@interface NSCustomTouchBarItem : NSTouchBarItem @end
@implementation NSCustomTouchBarItem - (instancetype)initWithIdentifier:(NSString *)i { return [self init]; } @end
@interface NSCache : NSObject @property (copy) NSString *name; @property NSUInteger countLimit, totalCostLimit; @property (assign) id delegate; @end
@implementation NSCache { NSMutableDictionary *_d; NSLock *_l; }   /* thread safe; past countLimit it starts over */
- (instancetype)init { if ((self = [super init])) { _d = [[NSMutableDictionary alloc] init]; _l = [[NSLock alloc] init]; } return self; }
- (void)dealloc { [_d release]; [_l release]; [_name release]; [super dealloc]; }
- (id)objectForKey:(id)k { [_l lock]; id o = k ? [[[_d objectForKey:k] retain] autorelease] : nil; [_l unlock]; return o; }
- (void)setObject:(id)o forKey:(id)k { if (!o || !k) return; [_l lock]; if (_countLimit && [_d count] >= _countLimit) [_d removeAllObjects]; [_d setObject:o forKey:k]; [_l unlock]; }
- (void)setObject:(id)o forKey:(id)k cost:(NSUInteger)c { [self setObject:o forKey:k]; }
- (void)removeObjectForKey:(id)k { [_l lock]; [_d removeObjectForKey:k]; [_l unlock]; }
- (void)removeAllObjects { [_l lock]; [_d removeAllObjects]; [_l unlock]; }
@end
@interface NSDateComponentsFormatter : NSFormatter
@property NSInteger unitsStyle; @property NSUInteger allowedUnits, zeroFormattingBehavior; @property NSInteger maximumUnitCount; @property BOOL collapsesLargestUnit, allowsFractionalUnits, includesApproximationPhrase, includesTimeRemainingPhrase; @property (copy) id calendar;
@end
@implementation NSDateComponentsFormatter   /* English, like the date styles; days to seconds */
- (NSString *)stringFromTimeInterval:(NSTimeInterval)t {
    static const struct { NSUInteger unit; long s; const char *full, *abbr; } u[] = {{NSCalendarUnitDay, 86400, "day", "d"}, {NSCalendarUnitHour, 3600, "hour", "h"}, {NSCalendarUnitMinute, 60, "minute", "m"}, {NSCalendarUnitSecond, 1, "second", "s"}};
    long left = (long)fabs(t); NSMutableArray *a = [NSMutableArray array]; NSUInteger allowed = _allowedUnits ?: ~0ul;
    BOOL digits = _unitsStyle == 0, words = _unitsStyle >= 3, begun = NO;
    for (int i = 0; i < 4; i++) {
        if (!(allowed & u[i].unit)) continue;
        long n = left / u[i].s; BOOL last = i == 3 || !(allowed & (i == 0 ? NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond : i == 1 ? NSCalendarUnitMinute | NSCalendarUnitSecond : NSCalendarUnitSecond));
        if (!n && !(last && !a.count) && !(digits && begun)) continue;
        left -= n * u[i].s;
        [a addObject:digits ? [NSString stringWithFormat:begun ? @"%02ld" : @"%ld", n] : words ? [NSString stringWithFormat:@"%ld %s%s", n, u[i].full, n == 1 ? "" : "s"] : [NSString stringWithFormat:@"%ld%s", n, u[i].abbr]];
        begun = YES;
        if (_maximumUnitCount > 0 && (NSInteger)a.count >= _maximumUnitCount) break;
    }
    return [NSString stringWithFormat:@"%s%@", t < 0 ? "-" : "", [a componentsJoinedByString:digits ? @":" : words ? @", " : @" "]];
}
- (NSString *)stringFromDate:(NSDate *)a toDate:(NSDate *)b { return [self stringFromTimeInterval:[b timeIntervalSinceDate:a]]; }
- (NSString *)stringFromDateComponents:(NSDateComponents *)c {
    double t = 0; NSInteger v[4] = {c.day, c.hour, c.minute, c.second}; static const long s[4] = {86400, 3600, 60, 1};
    for (int i = 0; i < 4; i++) if (v[i] != NSIntegerMax) t += (double)v[i] * s[i];
    return [self stringFromTimeInterval:t];
}
- (NSString *)stringForObjectValue:(id)o { return [o isKindOfClass:[NSDateComponents class]] ? [self stringFromDateComponents:o] : [o respondsToSelector:@selector(doubleValue)] ? [self stringFromTimeInterval:[o doubleValue]] : nil; }
+ (NSString *)localizedStringFromDateComponents:(NSDateComponents *)c unitsStyle:(NSInteger)s { NSDateComponentsFormatter *f = [[[self alloc] init] autorelease]; f.unitsStyle = s; return [f stringFromDateComponents:c]; }
@end
/* the tabs of a settings window: a row of buttons over the chosen controller's view */
@interface NSTabViewController : NSViewController @property (readonly) id tabView; @property (copy) NSArray *tabViewItems; @property NSInteger selectedTabViewItemIndex, tabStyle, transitionOptions; @property BOOL canPropagateSelectedChildViewControllerTitle; @end
@interface NSTabViewController (ScionToolbar) - (void)_toolbar:(NSArray *)names; @end   /* toolbar.m */
@implementation NSTabViewController { NSMutableArray *_items; NSInteger _sel; NSSegmentedControl *_bar; id _told; }
- (NSMutableArray *)_list { return _items ?: (_items = [[NSMutableArray alloc] init]); }
- (void)dealloc { [_items release]; [_bar release]; [super dealloc]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [super initWithCoder:c])) return nil;
    [[self _list] setArray:[c decodeObjectForKey:@"privateRelationshipSegueTrackingItems"] ?: @[]]; _sel = [c decodeIntegerForKey:@"NSSelectedTabViewItemIndex"];
    return self;
}
- (void)_mwSceneMade { for (id i in _items) if ([i respondsToSelector:@selector(viewController)] && [i viewController]) [self insertChildViewController:[i viewController] atIndex:(NSInteger)self.childViewControllers.count]; }
- (void)loadView { self.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 300)] autorelease]; }
- (void)viewDidLoad { [super viewDidLoad]; [self _show]; }
- (NSArray *)tabViewItems { return [[[self _list] copy] autorelease]; }
- (void)setTabViewItems:(NSArray *)a { [[self _list] setArray:a ?: @[]]; [self _show]; }
- (void)addTabViewItem:(id)i { [[self _list] addObject:i]; [self _show]; }
- (void)insertTabViewItem:(id)i atIndex:(NSInteger)n { [[self _list] insertObject:i atIndex:(NSUInteger)n]; [self _show]; }
- (void)removeTabViewItem:(id)i { [[self _list] removeObjectIdenticalTo:i]; [self _show]; }
- (NSTabView *)_own { NSTabView *t = objc_getAssociatedObject(self, "mw_tabs"); return t && [t class] != [NSTabView class] ? t : nil; }   /* the program's own kind of tab view: it shows them (CotEditor's inspector) */
- (NSInteger)selectedTabViewItemIndex { NSTabView *t = [self _own]; return t.selectedTabViewItem ? [t indexOfTabViewItem:t.selectedTabViewItem] : _sel; }
- (void)setSelectedTabViewItemIndex:(NSInteger)n { _sel = n; if ([self _own].numberOfTabViewItems > n) [[self _own] selectTabViewItemAtIndex:n]; else [self _show]; }
- (void)_pick:(NSSegmentedControl *)s { self.selectedTabViewItemIndex = s.selectedSegment; }
- (void)_show {
    if (!self.isViewLoaded || !_items.count) return;
    if (_sel >= (NSInteger)_items.count) _sel = 0;
    NSTabView *own = [self _own];
    if (own) {
        if (own != self.view && own.superview != self.view) { own.frame = self.view.bounds; own.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; [self.view addSubview:own]; }
        if (!own.delegate) own.delegate = (id)self;
        if (![own.tabViewItems isEqual:_items]) { NSInteger n = _sel; own.tabViewItems = _items; [own selectTabViewItemAtIndex:n]; }
        return;
    }
    NSMutableArray *names = [NSMutableArray array];
    for (id i in _items) { NSString *l = [i respondsToSelector:@selector(label)] ? [i label] : nil; NSViewController *c = [i respondsToSelector:@selector(viewController)] ? [i viewController] : nil; [names addObject:l.length ? l : c.title ?: @""]; }
    NSViewController *c = [_items[(NSUInteger)_sel] respondsToSelector:@selector(viewController)] ? [_items[(NSUInteger)_sel] viewController] : nil;
    NSView *v = c.view ?: [_items[(NSUInteger)_sel] view];
    NSSize s = c.preferredContentSize; if (s.width <= 0 || s.height <= 0) s = v.fittingSize; if (s.width <= 0 || s.height <= 0) s = v.frame.size;
    if (s.width <= 0 || s.height <= 0) for (NSView *x in v.subviews) { NSSize z = x.fittingSize; s.width = fmax(s.width, NSMinX(x.frame) + z.width); s.height = fmax(s.height, NSMinY(x.frame) + z.height); }   /* (one that nothing sizes: what is in it) */
    id now = _items[(NSUInteger)_sel]; BOOL other = now != _told; _told = now; if (other) [self tabView:self.tabView willSelectTabViewItem:now];
    for (NSView *x in [[self.view.subviews copy] autorelease]) [x removeFromSuperview];
    [_bar release]; _bar = [[NSSegmentedControl segmentedControlWithLabels:names trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(_pick:)] retain];
    _bar.selectedSegment = _sel;
    BOOL inBar = self.tabStyle == 2 /* NSTabViewControllerTabStyleToolbar */ && names.count > 1; if (inBar) [self _toolbar:names];
    CGFloat bh = names.count > 1 && !inBar && self.tabStyle != -1 /* unspecified: the program shows them */ ? 40 : 0, w = fmax(s.width, bh ? _bar.frame.size.width + 20 : 0);
    [self.view setFrameSize:NSMakeSize(w, s.height + bh)]; self.preferredContentSize = NSMakeSize(w, s.height + bh);
    if (v) { v.frame = NSMakeRect((w - s.width) / 2, 0, s.width, s.height); if (!v.autoresizingMask) v.autoresizingMask = NSViewMinXMargin | NSViewMaxXMargin | (v.constraints.count && !bh ? NSViewHeightSizable : NSViewMinYMargin); self.view.autoresizesSubviews = YES; [self.view addSubview:v]; }
    if (bh) { [_bar setFrameOrigin:NSMakePoint(floor((w - _bar.frame.size.width) / 2), s.height + 8)]; [self.view addSubview:_bar]; }
    if (self.view.window && self.view.window.contentView == self.view) [self.view.window setContentSize:NSMakeSize(w, s.height + bh)];
    if (other) [self tabView:self.tabView didSelectTabViewItem:now];
}
- (void)viewWillAppear { [super viewWillAppear]; if (self.tabStyle == 2) [self _show]; }
/* what a program's own class of them changes */
- (void)tabView:(id)t willSelectTabViewItem:(id)i {} - (void)tabView:(id)t didSelectTabViewItem:(id)i {} - (BOOL)tabView:(id)t shouldSelectTabViewItem:(id)i { return YES; }
@end
@interface NSHost : NSObject @end
@implementation NSHost   /* this computer; nothing is looked up on the network */
+ (instancetype)currentHost { static id h; return h ?: (h = [[self alloc] init]); }
+ (instancetype)hostWithName:(NSString *)n { return nil; }
+ (instancetype)hostWithAddress:(NSString *)a { return nil; }
- (NSString *)name { return [[NSProcessInfo processInfo] hostName]; }
- (NSString *)localizedName { return [self name]; }
- (NSArray *)names { NSString *n = [self name]; return n ? @[n] : @[]; }
- (NSString *)address { return @"127.0.0.1"; }
- (NSArray *)addresses { return @[@"127.0.0.1"]; }
@end
@interface NSPathControl : NSTextField @end
@implementation NSPathControl   /* the path as text */
- (NSURL *)URL { return self.stringValue.length ? [NSURL fileURLWithPath:self.stringValue] : nil; }
- (void)setURL:(NSURL *)u { self.stringValue = u.path ?: @""; }
- (void)setPathStyle:(NSInteger)s { } - (NSInteger)pathStyle { return 0; }
- (void)setPathItems:(NSArray *)a { } - (NSArray *)pathItems { return @[]; }
- (void)setAllowedTypes:(NSArray *)a { } - (void)setDoubleAction:(SEL)a { }
- (id)clickedPathItem { return nil; }
@end
@interface NSCountedSet : NSMutableSet @end
@implementation NSCountedSet { NSMutableDictionary *_c; }
- (instancetype)init { if ((self = [super init])) _c = [[NSMutableDictionary alloc] init]; return self; }
- (instancetype)initWithCapacity:(NSUInteger)n { return [self init]; }
- (instancetype)initWithArray:(NSArray *)a { if ((self = [self init])) for (id o in a) [self addObject:o]; return self; }
- (instancetype)initWithSet:(NSSet *)a { return [self initWithArray:a.allObjects]; }
- (void)dealloc { [_c release]; [super dealloc]; }
- (NSUInteger)countForObject:(id)o { return [_c[o] unsignedIntegerValue]; }
- (void)addObject:(id)o { if (o) _c[o] = @([self countForObject:o] + 1); }
- (void)removeObject:(id)o { NSUInteger n = [self countForObject:o]; if (n > 1) _c[o] = @(n - 1); else if (n) [_c removeObjectForKey:o]; }
- (void)removeAllObjects { [_c removeAllObjects]; }
- (NSUInteger)count { return _c.count; }
- (id)member:(id)o { return _c[o] ? o : nil; }
- (NSEnumerator *)objectEnumerator { return [_c keyEnumerator]; }
- (NSArray *)allObjects { return _c.allKeys; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)n { return [_c countByEnumeratingWithState:s objects:b count:n]; }
@end
/* an animation jumps to its end: the last value is what stays */
@interface NSAnimation : _MWInert @property (assign) id delegate; @property float currentProgress; @property NSTimeInterval duration; @end
@implementation NSAnimation
- (instancetype)initWithDuration:(NSTimeInterval)d animationCurve:(NSUInteger)c { if ((self = [self init])) _duration = d; return self; }
- (void)startAnimation { self.currentProgress = 1; if ([_delegate respondsToSelector:@selector(animationDidEnd:)]) [_delegate animationDidEnd:self]; }
- (void)stopAnimation { }
- (float)currentValue { return self.currentProgress; }
- (BOOL)isAnimating { return NO; }
- (void)addProgressMark:(float)p { }
@end
@implementation NSColor (MWIgnoresAlpha) + (void)setIgnoresAlpha:(BOOL)i { } + (BOOL)ignoresAlpha { return NO; } + (NSUInteger)currentControlTint { return 1; } @end
int TransformProcessType(const void *psn, uint32_t type) { [NSApp setActivationPolicy:type == 1 ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory]; return 0; }
void NSDrawThreePartImage(NSRect f, NSImage *a, NSImage *m, NSImage *b, BOOL vertical, NSCompositingOperation op, CGFloat alpha, BOOL flipped) {
    CGFloat x = f.origin.x, w1 = a.size.width, w2 = b.size.width;
    if (vertical) { [m drawInRect:f fromRect:NSZeroRect operation:op fraction:alpha]; return; }
    [a drawInRect:NSMakeRect(x, f.origin.y, w1, f.size.height) fromRect:NSZeroRect operation:op fraction:alpha];
    [m drawInRect:NSMakeRect(x + w1, f.origin.y, f.size.width - w1 - w2, f.size.height) fromRect:NSZeroRect operation:op fraction:alpha];
    [b drawInRect:NSMakeRect(x + f.size.width - w2, f.origin.y, w2, f.size.height) fromRect:NSZeroRect operation:op fraction:alpha];
}
@implementation NSString (MWUserNotifications)
+ (NSString *)localizedUserNotificationStringForKey:(NSString *)k arguments:(NSArray *)a {   /* each %@ in turn */
    NSArray *parts = [[[NSBundle mainBundle] localizedStringForKey:k value:nil table:nil] componentsSeparatedByString:@"%@"];
    NSMutableString *s = [NSMutableString string];
    for (NSUInteger i = 0; i < parts.count; i++) { [s appendString:parts[i]]; if (i + 1 < parts.count) [s appendString:i < a.count ? [a[i] description] : @"%@"]; }
    return s;
}
@end

/* ======================================================================= iCloud, text recognition, and what else apps name */
@interface NSUbiquitousKeyValueStore : NSObject @end
@implementation NSUbiquitousKeyValueStore   /* no iCloud: what is set stays here, and nothing arrives */
+ (instancetype)defaultStore { static id s; return s ?: (s = [[self alloc] init]); }
static NSMutableDictionary *cloud(void) { static NSMutableDictionary *d; return d ?: (d = [[NSMutableDictionary alloc] init]); }
- (id)objectForKey:(NSString *)k { return cloud()[k]; } - (void)setObject:(id)o forKey:(NSString *)k { if (o) cloud()[k] = o; else [cloud() removeObjectForKey:k]; }
- (void)removeObjectForKey:(NSString *)k { [cloud() removeObjectForKey:k]; } - (NSDictionary *)dictionaryRepresentation { return [[cloud() copy] autorelease]; }
- (NSString *)stringForKey:(NSString *)k { return cloud()[k]; } - (void)setString:(NSString *)s forKey:(NSString *)k { [self setObject:s forKey:k]; }
- (BOOL)boolForKey:(NSString *)k { return [cloud()[k] boolValue]; } - (void)setBool:(BOOL)b forKey:(NSString *)k { cloud()[k] = @(b); }
- (BOOL)synchronize { return NO; }
@end
KEY(NSUbiquitousKeyValueStoreDidChangeExternallyNotification) KEY(NSUbiquitousKeyValueStoreChangedKeysKey) KEY(NSUbiquitousKeyValueStoreChangeReasonKey)
/* Vision's text recognition: every request fails, saying so. ponytail: the host's OCR (Windows.Media.Ocr) if an app needs it */
@interface VNRequest : _MWInert @end
@implementation VNRequest - (instancetype)initWithCompletionHandler:(id)h { return [self init]; } - (NSArray *)results { return nil; } @end
INERT_OF(VNRecognizeTextRequest, VNRequest) INERT(VNRecognizedText) INERT(VNRecognizedTextObservation)
@interface VNImageRequestHandler : NSObject @end
@implementation VNImageRequestHandler
- (instancetype)initWithCGImage:(CGImageRef)i options:(NSDictionary *)o { return [self init]; } - (instancetype)initWithData:(NSData *)d options:(NSDictionary *)o { return [self init]; }
- (instancetype)initWithURL:(NSURL *)u options:(NSDictionary *)o { return [self init]; }
- (BOOL)performRequests:(NSArray *)r error:(NSError **)e { if (e) *e = [NSError errorWithDomain:@"com.apple.vis" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Text recognition is not available"}]; return NO; }
@end
INERT(NSTextContentStorage) INERT(NSTextLayoutManager)
@interface NSToolbarItem : NSObject @end
@interface CAMediaTimingFunction : NSObject @end
@implementation CAMediaTimingFunction
+ (instancetype)functionWithName:(NSString *)n { return [[[self alloc] init] autorelease]; }
+ (instancetype)functionWithControlPoints:(float)a :(float)b :(float)c :(float)d { return [[[self alloc] init] autorelease]; }
@end
NAME(kCAMediaTimingFunctionLinear, @"linear") NAME(kCAMediaTimingFunctionEaseIn, @"easeIn") NAME(kCAMediaTimingFunctionEaseOut, @"easeOut") NAME(kCAMediaTimingFunctionEaseInEaseOut, @"easeInEaseOut") NAME(kCAMediaTimingFunctionDefault, @"default")
NAME(kCACornerCurveContinuous, @"continuous") NAME(kCACornerCurveCircular, @"circular")
NAME(NSPasteboardTypeHTML, @"public.html") NAME(NSPasteboardTypePDF, @"com.adobe.pdf") NAME(NSPasteboardTypeRTF, @"public.rtf") NAME(NSPasteboardTypeTIFF, @"public.tiff")
NAME(NSAboutPanelOptionCredits, @"Credits") NAME(NSAboutPanelOptionApplicationIcon, @"ApplicationIcon") NAME(NSAboutPanelOptionApplicationName, @"ApplicationName") NAME(NSAboutPanelOptionApplicationVersion, @"ApplicationVersion") KEY(NSPresentationIntentAttributeName)
const int64_t NSURLSessionTransferSizeUnknown = -1;
CGColorSpaceRef CGColorGetColorSpace(CGColorRef c) { static CGColorSpaceRef s; return c ? (s ?: (s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB))) : NULL; }   /* every color is kept in sRGB */
CFStringRef CGColorSpaceCopyName(CGColorSpaceRef s) { return s ? (CFStringRef)[(NSString *)kCGColorSpaceSRGB copy] : NULL; }

/* ======================================================================= members that recent apps set or ask for */
#define ASSOC(cls, type, get, set) @implementation cls (MW_##get) \
- (type)get { return objc_getAssociatedObject(self, @selector(get)); } - (void)set:(type)v { objc_setAssociatedObject(self, @selector(get), v, OBJC_ASSOCIATION_RETAIN); } @end
ASSOC(NSWindow, NSString *, identifier, setIdentifier)
ASSOC(NSSearchFieldCell, id, cancelButtonCell, setCancelButtonCell)
ASSOC(NSSearchFieldCell, id, searchButtonCell, setSearchButtonCell)
@implementation NSWindow (MWRecent) - (void)setTitlebarSeparatorStyle:(NSInteger)s { } - (NSInteger)titlebarSeparatorStyle { return 0; } - (void)toggleToolbarShown:(id)s { } - (void)runToolbarCustomizationPalette:(id)s { } @end
@implementation NSView (MWDragOut) - (id)beginDraggingSessionWithItems:(NSArray *)i event:(NSEvent *)e source:(id)s { return nil; } @end   /* ponytail: nothing can be dragged out of an app yet */
@implementation NSWorkspace (MWBundles) - (NSURL *)URLForApplicationWithBundleIdentifier:(NSString *)b { return [b isEqualToString:[[NSBundle mainBundle] bundleIdentifier]] ? [[NSBundle mainBundle] bundleURL] : nil; } @end
@implementation NSCursor (MWRecent) + (NSCursor *)columnResizeCursor { return [self resizeLeftRightCursor]; } + (NSCursor *)rowResizeCursor { return [self resizeUpDownCursor]; } @end
@implementation NSMenu (MWAccess) - (NSString *)accessibilityLabel { return objc_getAssociatedObject(self, @selector(accessibilityLabel)); } - (void)setAccessibilityLabel:(NSString *)l { objc_setAssociatedObject(self, @selector(accessibilityLabel), l, OBJC_ASSOCIATION_COPY_NONATOMIC); } @end
@implementation NSMenuItem (MWRecent) - (void)setAllowsAutomaticKeyEquivalentLocalization:(BOOL)f { } - (BOOL)allowsAutomaticKeyEquivalentLocalization { return NO; } - (void)setAllowsAutomaticKeyEquivalentMirroring:(BOOL)f { } - (NSString *)userKeyEquivalent { return @""; } - (NSString *)accessibilityLabel { return objc_getAssociatedObject(self, @selector(accessibilityLabel)); } - (void)setAccessibilityLabel:(NSString *)l { objc_setAssociatedObject(self, @selector(accessibilityLabel), l, OBJC_ASSOCIATION_COPY_NONATOMIC); } @end
@implementation CALayer (MWRecent) - (void)setCornerCurve:(NSString *)c { } - (NSString *)cornerCurve { return kCACornerCurveCircular; } @end
@implementation NSColor (MWFills)
- (void)drawSwatchInRect:(NSRect)r { [self set]; NSRectFillUsingOperation(r, NSCompositingOperationSourceOver); }
+ (NSColor *)systemFillColor { return [[self labelColor] colorWithAlphaComponent:0.2]; } + (NSColor *)secondarySystemFillColor { return [[self labelColor] colorWithAlphaComponent:0.15]; }
+ (NSColor *)tertiarySystemFillColor { return [[self labelColor] colorWithAlphaComponent:0.1]; } + (NSColor *)quaternarySystemFillColor { return [[self labelColor] colorWithAlphaComponent:0.06]; }
@end
@implementation NSAttributedString (MWDocuments)   /* ponytail: no RTF or HTML reader: nil, as for data that cannot be read */
- (instancetype)initWithRTF:(NSData *)d documentAttributes:(NSDictionary **)a { [self release]; return nil; }
/* ponytail: Markdown is shown as it was written */
- (instancetype)initWithMarkdownString:(NSString *)m options:(id)o baseURL:(NSURL *)u error:(NSError **)e { return [self initWithString:m]; }
- (instancetype)initWithMarkdown:(NSData *)d options:(id)o baseURL:(NSURL *)u error:(NSError **)e { return [self initWithString:[[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease] ?: @""]; }
- (instancetype)initWithHTML:(NSData *)d documentAttributes:(NSDictionary **)a { [self release]; return nil; }
@end
@implementation NSTextView (MWTextKit2) - (instancetype)initUsingTextLayoutManager:(BOOL)f { return [self initWithFrame:NSZeroRect]; } @end
@implementation NSApplication (MWTargets) - (id)supplementalTargetForAction:(SEL)a sender:(id)s { return nil; } @end
@implementation NSNumberFormatter (MWRange) - (void)setMinimum:(NSNumber *)n { objc_setAssociatedObject(self, @selector(minimum), n, OBJC_ASSOCIATION_RETAIN); } - (NSNumber *)minimum { return objc_getAssociatedObject(self, @selector(minimum)); }
- (void)setMaximum:(NSNumber *)n { objc_setAssociatedObject(self, @selector(maximum), n, OBJC_ASSOCIATION_RETAIN); } - (NSNumber *)maximum { return objc_getAssociatedObject(self, @selector(maximum)); } @end
@implementation NSObject (MWClassName) - (NSString *)className { return NSStringFromClass([self class]); } @end

/* ======================================================================= Carbon events: only global hot keys are ever sent
 * (RegisterEventHotKey, which shortcut libraries still use) */
typedef struct { uint32_t cls, kind; uint64_t key; } _MWCarbonEvent;
typedef struct { int (*fn)(void *, void *, void *); void *user; uint32_t kinds; } _MWCarbonHandler;   /* kinds: a bit for each keyboard event */
enum { HOTKEYS = 64, HANDLERS = 32 };
static uint64_t g_hot[HOTKEYS]; static BOOL g_hot_on[HOTKEYS];   /* the app's EventHotKeyID of each host id - 1 */
static _MWCarbonHandler g_handlers[HANDLERS];
static char g_event_target[16];
void *GetEventDispatcherTarget(void) { return g_event_target; }
void *GetApplicationEventTarget(void) { return g_event_target; }
static uint32_t kinds_of(unsigned long n, const uint32_t *t) { uint32_t k = 0; for (unsigned long i = 0; i < n; i++) if (t[2 * i] == 'keyb' && t[2 * i + 1] < 32) k |= 1u << t[2 * i + 1]; return k; }
int InstallEventHandler(void *target, void *handler, unsigned long n, const uint32_t *types, void *user, void **out) {
    for (int i = 0; i < HANDLERS; i++) if (!g_handlers[i].fn) {
        g_handlers[i] = (_MWCarbonHandler){handler, user, kinds_of(n, types)};
        if (out) *out = &g_handlers[i];
        return 0;
    }
    return -108;   /* memFullErr */
}
int RemoveEventHandler(_MWCarbonHandler *h) { if (h) h->fn = NULL; return 0; }
int AddEventTypesToHandler(_MWCarbonHandler *h, unsigned long n, const uint32_t *types) { if (h) h->kinds |= kinds_of(n, types); return 0; }
int RemoveEventTypesFromHandler(_MWCarbonHandler *h, unsigned long n, const uint32_t *types) { if (h) h->kinds &= ~kinds_of(n, types); return 0; }
int RegisterEventHotKey(uint32_t key, uint32_t mods, uint64_t id, void *target, uint32_t opts, void **out) {
    if (out) *out = NULL;
    uint64_t m = (mods & 0x100 ? UI_MOD_COMMAND : 0) | (mods & 0x200 ? UI_MOD_SHIFT : 0) | (mods & 0x800 ? UI_MOD_OPTION : 0) | (mods & 0x1000 ? UI_MOD_CONTROL : 0);
    for (int i = 0; i < HOTKEYS; i++) if (!g_hot_on[i]) {
        if (ui(UI_HOTKEY, (uint64_t)i + 1, key, m, 0, 0) != 1) return -9878;   /* eventHotKeyExistsErr */
        g_hot_on[i] = YES; g_hot[i] = id;
        if (out) *out = &g_hot[i];
        return 0;
    }
    return -9879;   /* eventHotKeyInvalidErr */
}
int UnregisterEventHotKey(void *ref) {
    long i = ref ? (uint64_t *)ref - g_hot : -1;
    if (i < 0 || i >= HOTKEYS || !g_hot_on[i]) return -9879;
    g_hot_on[i] = NO; ui(UI_HOTKEY, (uint64_t)i + 1, ~0ull, 0, 0, 0);
    return 0;
}
void mw_hotkey_event(uint32_t id, BOOL down) {
    if (!id || id > HOTKEYS || !g_hot_on[id - 1]) return;
    _MWCarbonEvent e = {'keyb', down ? 5 : 6, g_hot[id - 1]};   /* kEventHotKeyPressed, kEventHotKeyReleased */
    for (int i = HANDLERS - 1; i >= 0; i--) if (g_handlers[i].fn && (g_handlers[i].kinds >> e.kind & 1) && g_handlers[i].fn(NULL, &e, g_handlers[i].user) == 0) return;   /* the newest first, until one handles it */
}
uint32_t GetEventClass(const _MWCarbonEvent *e) { return e ? e->cls : 0; }
uint32_t GetEventKind(const _MWCarbonEvent *e) { return e ? e->kind : 0; }
int GetEventParameter(const _MWCarbonEvent *e, uint32_t name, uint32_t type, uint32_t *outType, unsigned long size, unsigned long *outSize, void *out) {
    if (!e || name != '----' || type != 'hkid') return -9870;   /* eventParameterNotFoundErr */
    if (outType) *outType = type;
    if (outSize) *outSize = 8;
    if (out) { if (size < 8) return -9873; memcpy(out, &e->key, 8); }
    return 0;
}
