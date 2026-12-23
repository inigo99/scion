/* session.m — what menu bar utilities ask of the Mac around them and has no counterpart here, answered as a Mac answers when
 * the permission is not given or the thing is not there: other apps' windows and accessibility tree (not trusted), event taps
 * (none), the keychain (nothing stored), input sources, the Touch Bar, power assertions of others. Also the small classes and
 * the names (constants) that come with them. An app that only looks starts; one that lives off these cannot do its work. */
#import "internal.h"

/* ======================================================================= accessibility and events of other apps */
#define KEY(n) NSString *const n = @#n;
KEY(kAXTrustedCheckOptionPrompt)
unsigned char AXIsProcessTrusted(void) { return 0; }
unsigned char AXIsProcessTrustedWithOptions(CFDictionaryRef o) { return 0; }
unsigned char AXAPIEnabled(void) { return 0; }
enum { AX_DISABLED = -25211 };   /* kAXErrorAPIDisabled */
/* an element of an app that cannot be looked into: every question about it fails the same way */
@interface _MWAXElement : NSObject { @public int pid; } @end
@implementation _MWAXElement @end
CFTypeRef AXUIElementCreateApplication(int pid) { _MWAXElement *e = [[_MWAXElement alloc] init]; e->pid = pid; return (CFTypeRef)e; }
CFTypeRef AXUIElementCreateSystemWide(void) { return AXUIElementCreateApplication(0); }
unsigned long AXUIElementGetTypeID(void) { return 0x4158; }
int AXUIElementGetPid(CFTypeRef e, int *pid) { if (e && pid) *pid = ((_MWAXElement *)e)->pid; return e ? 0 : AX_DISABLED; }
int AXUIElementCopyAttributeValue(CFTypeRef e, CFStringRef a, CFTypeRef *v) { if (v) *v = NULL; return AX_DISABLED; }
int AXUIElementCopyAttributeValues(CFTypeRef e, CFStringRef a, long i, long n, CFArrayRef *v) { if (v) *v = NULL; return AX_DISABLED; }
int AXUIElementCopyMultipleAttributeValues(CFTypeRef e, CFArrayRef a, unsigned o, CFArrayRef *v) { if (v) *v = NULL; return AX_DISABLED; }
int AXUIElementCopyElementAtPosition(CFTypeRef e, float x, float y, CFTypeRef *v) { if (v) *v = NULL; return AX_DISABLED; }
int AXUIElementIsAttributeSettable(CFTypeRef e, CFStringRef a, unsigned char *s) { if (s) *s = 0; return AX_DISABLED; }
int AXUIElementSetAttributeValue(CFTypeRef e, CFStringRef a, CFTypeRef v) { return AX_DISABLED; }
int AXUIElementPerformAction(CFTypeRef e, CFStringRef a) { return AX_DISABLED; }
int AXUIElementSetMessagingTimeout(CFTypeRef e, float t) { return 0; }
int AXObserverCreate(int pid, void *cb, CFTypeRef *o) { if (o) *o = NULL; return AX_DISABLED; }
int AXObserverAddNotification(CFTypeRef o, CFTypeRef e, CFStringRef n, void *ctx) { return AX_DISABLED; }
int AXObserverRemoveNotification(CFTypeRef o, CFTypeRef e, CFStringRef n) { return AX_DISABLED; }
CFTypeRef AXObserverGetRunLoopSource(CFTypeRef o) { return NULL; }
CFTypeRef CGEventTapCreate(int where, int place, int opts, uint64_t mask, void *cb, void *ctx) { return NULL; }
CFTypeRef CGEventTapCreateForPid(int pid, int place, int opts, uint64_t mask, void *cb, void *ctx) { return NULL; }
void CGEventTapEnable(CFTypeRef t, bool on) { }
CFTypeRef CGEventSourceCreate(int state) { return NULL; }
double CGEventSourceSecondsSinceLastEventType(int state, uint32_t type) { return 0; }   /* the user is there */
uint64_t CGEventSourceFlagsState(int state) { return [NSEvent modifierFlags]; }
void CGEventSourceSetLocalEventsFilterDuringSuppressionState(CFTypeRef s, uint32_t f, uint32_t st) { }
CFTypeRef CGEventCreateKeyboardEvent(CFTypeRef s, uint16_t k, bool down) { return NULL; }
CFTypeRef CGEventCreateMouseEvent(CFTypeRef s, uint32_t t, CGPoint p, uint32_t b) { return NULL; }
void CGEventPost(uint32_t tap, CFTypeRef e) { }
void CGEventSetFlags(CFTypeRef e, uint64_t f) { }
void CGEventSetLocation(CFTypeRef e, CGPoint p) { }
uint64_t CGEventGetFlags(CFTypeRef e) { return 0; }
uint32_t CGEventGetType(CFTypeRef e) { return 0; }
uint64_t CGEventGetTimestamp(CFTypeRef e) { return 0; }
int64_t CGEventGetIntegerValueField(CFTypeRef e, uint32_t f) { return 0; }
CGPoint CGEventGetLocation(CFTypeRef e) { return CGPointZero; }
bool CGPreflightPostEventAccess(void) { return false; }
bool CGRequestPostEventAccess(void) { return false; }
bool CGPreflightScreenCaptureAccess(void) { return false; }

/* ======================================================================= other windows, the login session, displays */
KEY(kCGWindowNumber) KEY(kCGWindowBounds) KEY(kCGWindowAlpha) KEY(kCGWindowLayer) KEY(kCGWindowName) KEY(kCGWindowOwnerName) KEY(kCGWindowOwnerPID) KEY(kCGWindowIsOnscreen)
CFArrayRef CGWindowListCopyWindowInfo(uint32_t o, uint32_t rel) { return (CFArrayRef)[[NSArray alloc] init]; }
CFArrayRef CGWindowListCreateDescriptionFromArray(CFArrayRef a) { return (CFArrayRef)[[NSArray alloc] init]; }
CFStringRef SCDynamicStoreCopyConsoleUser(CFTypeRef store, uint32_t *uid, uint32_t *gid) {
    if (uid) *uid = 501; if (gid) *gid = 20;
    return (CFStringRef)[NSUserName() copy];
}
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
int SecItemCopyMatching(CFDictionaryRef q, CFTypeRef *r) { if (r) *r = NULL; return -25300; }    /* errSecItemNotFound */
int SecItemAdd(CFDictionaryRef q, CFTypeRef *r) { if (r) *r = NULL; return -25291; }             /* errSecNotAvailable */
int SecItemUpdate(CFDictionaryRef q, CFDictionaryRef a) { return -25300; }
int SecItemDelete(CFDictionaryRef q) { return -25300; }

/* whether a bundle carries a signature, which is all that is known of it: SecStaticCodeCheckValidityWithErrors always fails */
int SecStaticCodeCreateWithPath(CFURLRef url, uint32_t f, CFTypeRef *code) {
    NSString *p = [(NSURL *)url path]; NSFileManager *m = [NSFileManager defaultManager];
    BOOL is = [m fileExistsAtPath:[p stringByAppendingPathComponent:@"Contents/_CodeSignature/CodeResources"]] || [m fileExistsAtPath:[p stringByAppendingPathComponent:@"_CodeSignature/CodeResources"]];
    if (code) *code = is ? (CFTypeRef)[[NSObject alloc] init] : NULL;
    return is ? 0 : -67062;   /* errSecCSUnsigned */
}
int SecCodeCopyDesignatedRequirement(CFTypeRef code, uint32_t f, CFTypeRef *req) { if (req) *req = code ? (CFTypeRef)[[NSObject alloc] init] : NULL; return code ? 0 : -67062; }

/* ======================================================================= keyboard input sources */
KEY(kTISNotifySelectedKeyboardInputSourceChanged) KEY(kTISNotifyEnabledKeyboardInputSourcesChanged) KEY(kTISPropertyInputSourceIsSelected) KEY(kTISPropertyInputSourceIsSelectCapable)
KEY(kTISPropertyInputSourceIsEnabled) KEY(kTISPropertyInputSourceIsEnableCapable) KEY(kTISPropertyInputSourceIsASCIICapable) KEY(kTISPropertyInputModeID)
CFArrayRef TISCreateInputSourceList(CFDictionaryRef p, unsigned char all) { return (CFArrayRef)[[NSArray alloc] init]; }

/* ======================================================================= Core Foundation: sources nobody signals */
CFTypeRef CFAutorelease(CFTypeRef x) { return (CFTypeRef)[(id)x autorelease]; }
void CFRunLoopAddSource(CFTypeRef rl, CFTypeRef s, CFStringRef mode) { }
void CFRunLoopRemoveSource(CFTypeRef rl, CFTypeRef s, CFStringRef mode) { }
void CFRunLoopSourceInvalidate(CFTypeRef s) { }
CFTypeRef CFMachPortCreateRunLoopSource(CFTypeRef a, CFTypeRef p, long order) { return NULL; }
void CFMachPortInvalidate(CFTypeRef p) { }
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
NAME(NSToolbarFlexibleSpaceItemIdentifier, @"NSToolbarFlexibleSpaceItem")
NAME(NSFileTypeSocket, @"NSFileTypeSocket") NAME(NSFileTypeCharacterSpecial, @"NSFileTypeCharacterSpecial") NAME(NSFileTypeBlockSpecial, @"NSFileTypeBlockSpecial")
NAME(NSAccessibilityLayoutChangedNotification, @"AXLayoutChanged") NAME(NSAccessibilityTitleChangedNotification, @"AXTitleChanged") NAME(NSAccessibilityValueChangedNotification, @"AXValueChanged")
NAME(NSAccessibilityUIElementsKey, @"AXUIElementsKey")
void NSAccessibilityPostNotification(id e, NSString *n) { }
const CGFloat NSViewNoIntrinsicMetric = -1;
NAME(NSNoSelectionMarker, @"NSNoSelectionMarker")
BOOL NSIsControllerMarker(id o) { return o && o == (id)NSNoSelectionMarker; }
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
#define INERT(c) @interface c : _MWInert @end @implementation c @end
INERT(NSTouchBar)   /* there is no Touch Bar: nobody asks a provider for its items */
INERT(NSTouchBarItem)
@interface NSCustomTouchBarItem : NSTouchBarItem @end
@implementation NSCustomTouchBarItem - (instancetype)initWithIdentifier:(NSString *)i { return [self init]; } @end
@interface NSAppleEventManager : _MWInert @end
@implementation NSAppleEventManager
+ (instancetype)sharedAppleEventManager { static id m; return m ?: (m = [[self alloc] init]); }
- (void)setEventHandler:(id)h andSelector:(SEL)s forEventClass:(uint32_t)c andEventID:(uint32_t)i { }   /* no other program sends any */
- (void)removeEventHandlerForEventClass:(uint32_t)c andEventID:(uint32_t)i { }
@end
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
@interface NSTabViewController : NSViewController @property (copy) NSArray *tabViewItems; @property NSInteger selectedTabViewItemIndex, tabStyle, transitionOptions; @property BOOL canPropagateSelectedChildViewControllerTitle; @end
@implementation NSTabViewController { NSMutableArray *_items; NSInteger _sel; NSSegmentedControl *_bar; }
- (NSMutableArray *)_list { return _items ?: (_items = [[NSMutableArray alloc] init]); }
- (void)dealloc { [_items release]; [_bar release]; [super dealloc]; }
- (void)loadView { self.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 300)] autorelease]; }
- (void)viewDidLoad { [super viewDidLoad]; [self _show]; }
- (NSArray *)tabViewItems { return [[[self _list] copy] autorelease]; }
- (void)setTabViewItems:(NSArray *)a { [[self _list] setArray:a ?: @[]]; [self _show]; }
- (void)addTabViewItem:(id)i { [[self _list] addObject:i]; [self _show]; }
- (void)insertTabViewItem:(id)i atIndex:(NSInteger)n { [[self _list] insertObject:i atIndex:(NSUInteger)n]; [self _show]; }
- (void)removeTabViewItem:(id)i { [[self _list] removeObjectIdenticalTo:i]; [self _show]; }
- (NSInteger)selectedTabViewItemIndex { return _sel; }
- (void)setSelectedTabViewItemIndex:(NSInteger)n { _sel = n; [self _show]; }
- (void)_pick:(NSSegmentedControl *)s { self.selectedTabViewItemIndex = s.selectedSegment; }
- (void)_show {
    if (!self.isViewLoaded || !_items.count) return;
    if (_sel >= (NSInteger)_items.count) _sel = 0;
    NSMutableArray *names = [NSMutableArray array];
    for (id i in _items) { NSString *l = [i respondsToSelector:@selector(label)] ? [i label] : nil; NSViewController *c = [i respondsToSelector:@selector(viewController)] ? [i viewController] : nil; [names addObject:l.length ? l : c.title ?: @""]; }
    NSViewController *c = [_items[(NSUInteger)_sel] respondsToSelector:@selector(viewController)] ? [_items[(NSUInteger)_sel] viewController] : nil;
    NSView *v = c.view ?: [_items[(NSUInteger)_sel] view];
    NSSize s = c.preferredContentSize; if (s.width <= 0 || s.height <= 0) s = v.fittingSize; if (s.width <= 0 || s.height <= 0) s = v.frame.size;
    for (NSView *x in [[self.view.subviews copy] autorelease]) [x removeFromSuperview];
    [_bar release]; _bar = [[NSSegmentedControl segmentedControlWithLabels:names trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(_pick:)] retain];
    _bar.selectedSegment = _sel;
    CGFloat bh = names.count > 1 ? 40 : 0, w = fmax(s.width, bh ? _bar.frame.size.width + 20 : 0);
    [self.view setFrameSize:NSMakeSize(w, s.height + bh)]; self.preferredContentSize = NSMakeSize(w, s.height + bh);
    if (v) { v.frame = NSMakeRect((w - s.width) / 2, 0, s.width, s.height); [self.view addSubview:v]; }
    if (bh) { [_bar setFrameOrigin:NSMakePoint(floor((w - _bar.frame.size.width) / 2), s.height + 8)]; [self.view addSubview:_bar]; }
    if (self.view.window && self.view.window.contentView == self.view) [self.view.window setContentSize:NSMakeSize(w, s.height + bh)];
}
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
@interface CABasicAnimation : _MWInert @end
@implementation CABasicAnimation + (instancetype)animationWithKeyPath:(NSString *)k { return [[[self alloc] init] autorelease]; } + (instancetype)animation { return [self animationWithKeyPath:nil]; } @end
@interface NSDataAsset : NSObject @end
@implementation NSDataAsset - (instancetype)initWithName:(NSString *)n { [self release]; return nil; } - (instancetype)initWithName:(NSString *)n bundle:(NSBundle *)b { return [self initWithName:n]; } @end
@implementation NSColor (MWIgnoresAlpha) + (void)setIgnoresAlpha:(BOOL)i { } + (BOOL)ignoresAlpha { return NO; } + (NSUInteger)currentControlTint { return 1; } @end
int TransformProcessType(const void *psn, uint32_t type) { [NSApp setActivationPolicy:type == 1 ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory]; return 0; }
CFTypeRef CFNotificationCenterGetDistributedCenter(void) { static id c; return (CFTypeRef)(c ?: (c = [[NSObject alloc] init])); }   /* nobody posts to it */
void CFNotificationCenterAddObserver(CFTypeRef c, const void *o, void *cb, CFStringRef n, const void *obj, long b) { }
void CFNotificationCenterRemoveObserver(CFTypeRef c, const void *o, CFStringRef n, const void *obj) { }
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
