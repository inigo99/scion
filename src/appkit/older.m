/* older.m — AppKit's and its neighbors' calls that long-lived editors (BBEdit, OmniGraffle) make beyond the everyday ones. What needs a
 * service that is not here (Spotlight, directory services, AppleScript, printing by hand, launching other programs) answers as the
 * documentation says it does when there is nothing to find or it fails, so the program goes on. */
#import "internal.h"
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>

extern NSString *NSFullUserName(void); @interface NSView (ScionInsets) - (NSEdgeInsets)alignmentRectInsets; @end @interface NSTextStorage (ScionEdited) - (void)_mwEdited; @end

/* ---------------- windows and views ---------------- */
@interface NSDockTile : NSObject { NSString *_badge; NSView *_view; } @end
@implementation NSDockTile - (void)dealloc { [_badge release]; [_view release]; [super dealloc]; } - (NSString *)badgeLabel { return _badge; } - (void)setBadgeLabel:(NSString *)s { [_badge autorelease]; _badge = [s copy]; } - (NSView *)contentView { return _view; } - (void)setContentView:(NSView *)v { [v retain]; [_view release]; _view = v; } - (void)display {} - (NSSize)size { return NSMakeSize(128, 128); } - (BOOL)showsApplicationBadge { return YES; } - (void)setShowsApplicationBadge:(BOOL)f {} - (id)owner { return NSApp; } @end
/* the parts of a text, as scripts see them: each is a text storage of its own (a copy) */
@implementation NSTextStorage (ScionParts)
- (NSArray *)_mwParts:(NSStringEnumerationOptions)o {
    NSMutableArray *a = [NSMutableArray array];
    [self.string enumerateSubstringsInRange:NSMakeRange(0, self.length) options:o | NSStringEnumerationSubstringNotRequired usingBlock:^(NSString *s, NSRange r, NSRange e, BOOL *stop) {
        [a addObject:[[[NSTextStorage alloc] initWithAttributedString:[self attributedSubstringFromRange:r]] autorelease]];
    }];
    return a;
}
- (NSArray *)words { return [self _mwParts:NSStringEnumerationByWords]; }
- (NSArray *)paragraphs { return [self _mwParts:NSStringEnumerationByParagraphs]; }
- (NSArray *)characters { return [self _mwParts:NSStringEnumerationByComposedCharacterSequences]; }
@end
@implementation NSWindow (ScionOlder)
- (NSRect)constrainFrameRect:(NSRect)f toScreen:(NSScreen *)s {   /* the title bar stays in sight, and the window no taller than the screen */
    if (!s || !(self.styleMask & NSWindowStyleMaskTitled)) return f; NSRect v = s.visibleFrame; if (f.size.height > v.size.height) { f.size.height = v.size.height; f.origin.y = v.origin.y; }
    if (NSMaxY(f) > NSMaxY(v)) f.origin.y = NSMaxY(v) - f.size.height; if (NSMaxY(f) < NSMinY(v) + 28) f.origin.y = NSMinY(v) + 28 - f.size.height; return f;
}
- (void)_mwBringOnScreen {   /* a frame from a nib or from the settings, made for another screen */
    NSScreen *sc = self.screen ?: [NSScreen mainScreen]; if (!sc || !(self.styleMask & NSWindowStyleMaskTitled)) return;
    NSRect v = sc.visibleFrame, f = self.frame, g = [self constrainFrameRect:f toScreen:sc];
    for (NSScreen *o in [NSScreen screens]) if (NSContainsRect(o.frame, f)) return;
    if (NSMinY(g) < NSMinY(v)) g.origin.y = NSMinY(v); if (NSMaxX(g) > NSMaxX(v)) g.origin.x = NSMaxX(v) - g.size.width; if (NSMinX(g) < NSMinX(v)) g.origin.x = NSMinX(v);
    if (!NSEqualRects(f, g)) [self setFrame:g display:NO];
}
- (BOOL)isMiniaturizable { return (self.styleMask & NSWindowStyleMaskMiniaturizable) != 0; } - (id)dockTile { id d = objc_getAssociatedObject(self, "mw_dock"); if (!d) { d = [[[NSDockTile alloc] init] autorelease]; objc_setAssociatedObject(self, "mw_dock", d, OBJC_ASSOCIATION_RETAIN); } return d; }
+ (NSArray *)windowNumbersWithOptions:(NSUInteger)o { NSMutableArray *a = [NSMutableArray array]; for (NSWindow *w in NSApp.orderedWindows) if (w.isVisible) [a addObject:@(w.windowNumber)]; return a; }
@end
@implementation NSView (ScionOlder)
- (NSEdgeInsets)alignmentRectInsets { return NSEdgeInsetsMake(0, 0, 0, 0); }
- (NSRect)alignmentRectForFrame:(NSRect)f { NSEdgeInsets i = [self alignmentRectInsets]; return NSMakeRect(f.origin.x + i.left, f.origin.y + i.bottom, f.size.width - i.left - i.right, f.size.height - i.top - i.bottom); } - (NSRect)frameForAlignmentRect:(NSRect)a { NSEdgeInsets i = [self alignmentRectInsets]; return NSMakeRect(a.origin.x - i.left, a.origin.y - i.bottom, a.size.width + i.left + i.right, a.size.height + i.top + i.bottom); }
- (void)noteFocusRingMaskChanged { [self setNeedsDisplay:YES]; } - (void)setKeyboardFocusRingNeedsDisplayInRect:(NSRect)r { [self setNeedsDisplayInRect:r]; } - (void)removeFromSuperviewWithoutNeedingDisplay { [self removeFromSuperview]; } - (void)translateRectsNeedingDisplayInRect:(NSRect)r by:(NSSize)d { [self setNeedsDisplayInRect:NSOffsetRect(r, d.width, d.height)]; }
@end
/* from the archives of NSArchiver */
@implementation NSColor (ScionTyped)
+ (id)_mwTyped:(NSUnarchiver *)c {
    char k = 0; float a = 0, b = 0, d = 0, e = 0, f = 0; [c decodeValueOfObjCType:"c" at:&k];
    switch (k) {
    case 1: case 2: [c decodeValuesOfObjCTypes:"ffff", &a, &b, &d, &e]; return [NSColor colorWithSRGBRed:a green:b blue:d alpha:e];
    case 3: case 4: [c decodeValuesOfObjCTypes:"ff", &a, &b]; return [NSColor colorWithWhite:a alpha:b];
    case 5: [c decodeValuesOfObjCTypes:"fffff", &a, &b, &d, &e, &f]; return [NSColor colorWithDeviceCyan:a magenta:b yellow:d black:e alpha:f];
    case 6: { NSString *list = [c decodeObject], *name = [c decodeObject]; NSColor *made = [c decodeObject]; return [NSColor colorWithCatalogName:list colorName:name] ?: made; }
    } return nil;
}
@end
@implementation NSFont (ScionTyped)
+ (id)_mwTyped:(NSUnarchiver *)c {   /* its name, which later systems write in UTF-16 after eight bytes, and its size */
    NSData *d = [c decodeDataObject]; const uint8_t *p = d.bytes; NSUInteger n = d.length; float size = 0; [c decodeValueOfObjCType:"f" at:&size]; NSString *name;
    if (n > 10 && ((p[8] == 0xFF && p[9] == 0xFE) || (p[8] == 0xFE && p[9] == 0xFF))) name = [[[NSString alloc] initWithBytes:p + 8 length:n - 8 encoding:NSUTF16StringEncoding] autorelease];
    else name = [[[NSString alloc] initWithBytes:p length:strnlen((const char *)p, n) encoding:NSUTF8StringEncoding] autorelease];
    return [NSFont fontWithName:name size:size] ?: [NSFont userFixedPitchFontOfSize:size];
}
@end
@implementation NSColor (ScionOlder)
+ (NSColor *)secondarySelectedControlColor { return [NSColor unemphasizedSelectedContentBackgroundColor]; }
- (NSColor *)colorWithSystemEffect:(NSInteger)e { NSColor *c = [self colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: self; if (e == 4) return [c colorWithAlphaComponent:c.alphaComponent * 0.5]; if (!e) return self; return [c blendedColorWithFraction:e == 3 ? 0.07 : 0.15 ofColor:[NSColor blackColor]] ?: self; }   /* pressed, deep pressed, disabled, rollover */
@end

/* ---------------- text: attributes kept over the text (syntax colors, found words) and selections with an affinity ---------------- */
@implementation NSTextStorage (ScionOlder)
- (void)invalidateAttributesInRange:(NSRange)r {} - (BOOL)fixesAttributesLazily { return NO; } - (void)ensureAttributesAreFixedInRange:(NSRange)r {}
@end
@implementation NSTextView (ScionOlder)
- (void)setSelectedRange:(NSRange)r affinity:(NSUInteger)a stillSelecting:(BOOL)f { self.selectedRange = r; } - (void)setSelectedRanges:(NSArray *)r affinity:(NSUInteger)a stillSelecting:(BOOL)f { self.selectedRanges = r; } - (NSUInteger)selectionAffinity { return 1; }
- (NSDictionary *)markedTextAttributes { return objc_getAssociatedObject(self, "mw_marked") ?: @{NSUnderlineStyleAttributeName: @1}; } - (void)setMarkedTextAttributes:(NSDictionary *)d { objc_setAssociatedObject(self, "mw_marked", d, OBJC_ASSOCIATION_COPY); } - (NSDictionary *)linkTextAttributes { return objc_getAssociatedObject(self, "mw_link") ?: @{NSForegroundColorAttributeName: [NSColor linkColor], NSUnderlineStyleAttributeName: @1}; } - (void)setLinkTextAttributes:(NSDictionary *)d { objc_setAssociatedObject(self, "mw_link", d, OBJC_ASSOCIATION_COPY); }
@end
@implementation NSAttributedString (ScionOlder)
- (NSUInteger)nextWordFromIndex:(NSUInteger)i forward:(BOOL)f {
    NSString *s = self.string; NSUInteger n = s.length; NSCharacterSet *w = [NSCharacterSet alphanumericCharacterSet]; BOOL (^in)(NSUInteger) = ^BOOL(NSUInteger k) { return [w characterIsMember:[s characterAtIndex:k]]; };
    if (f) { while (i < n && in(i)) i++; while (i < n && !in(i)) i++; return i; }
    while (i > 0 && !in(i - 1)) i--; while (i > 0 && in(i - 1)) i--; return i;
}
- (instancetype)initWithRTFD:(NSData *)d documentAttributes:(NSDictionary **)a { return [self initWithRTF:d documentAttributes:a]; } - (instancetype)initWithRTFDFileWrapper:(id)w documentAttributes:(NSDictionary **)a { [self release]; return nil; }
- (instancetype)initWithURL:(NSURL *)u options:(NSDictionary *)o documentAttributes:(NSDictionary **)a error:(NSError **)e { NSString *s = [NSString stringWithContentsOfURL:u usedEncoding:NULL error:e]; if (!s) { [self release]; return nil; } if (a) *a = @{}; return [self initWithString:s]; }   /* ponytail: as plain text */
@end
@implementation NSFileManager (ScionServices)
- (NSURL *)URLForUbiquityContainerIdentifier:(NSString *)i { return nil; } - (const char *)fileSystemRepresentationWithPath:(NSString *)p { return [p fileSystemRepresentation]; }   /* no iCloud */
@end
@interface NSDraggingItem : NSObject { id _item; NSRect _frame; id _image; } @end
@implementation NSDraggingItem - (instancetype)initWithPasteboardWriter:(id)w { _item = [w retain]; return self; } - (void)dealloc { [_item release]; [_image release]; [super dealloc]; } - (id)item { return _item; } - (NSRect)draggingFrame { return _frame; } - (void)setDraggingFrame:(NSRect)r { _frame = r; } - (void)setDraggingFrame:(NSRect)r contents:(id)c { _frame = r; [c retain]; [_image release]; _image = c; } - (void)setImageComponentsProvider:(id)b {} - (NSArray *)imageComponents { return nil; } @end
@interface NSFilePromiseProvider : NSObject @property(copy) NSString *fileType; @property(assign) id delegate; @property(retain) id userInfo; @end
@implementation NSFilePromiseProvider - (instancetype)initWithFileType:(NSString *)t delegate:(id)d { self.fileType = t; self.delegate = d; return self; } - (void)dealloc { [_fileType release]; [_userInfo release]; [super dealloc]; } - (NSArray *)writableTypesForPasteboard:(NSPasteboard *)p { return @[]; } - (id)pasteboardPropertyListForType:(NSString *)t { return nil; } @end   /* ponytail: other programs here do not take promises */
@interface NSSharingService : NSObject @end
@implementation NSSharingService + (NSArray *)sharingServicesForItems:(NSArray *)i { return @[]; } + (instancetype)sharingServiceNamed:(NSString *)n { return nil; } @end
@interface NSSharingServicePicker : NSObject @property(assign) id delegate; @end
@implementation NSSharingServicePicker - (instancetype)initWithItems:(NSArray *)i { return self; } - (void)showRelativeToRect:(NSRect)r ofView:(NSView *)v preferredEdge:(NSUInteger)e {} - (NSMenuItem *)standardShareMenuItem { NSMenuItem *m = [[[NSMenuItem alloc] initWithTitle:@"Share…" action:NULL keyEquivalent:@""] autorelease]; m.enabled = NO; return m; } @end
@interface NSFileVersion : NSObject @end
@implementation NSFileVersion + (NSArray *)otherVersionsOfItemAtURL:(NSURL *)u { return @[]; } + (NSArray *)unresolvedConflictVersionsOfItemAtURL:(NSURL *)u { return @[]; } + (instancetype)currentVersionOfItemAtURL:(NSURL *)u { return nil; } + (instancetype)addVersionOfItemAtURL:(NSURL *)u withContentsOfURL:(NSURL *)c options:(NSUInteger)o error:(NSError **)e { if (e) *e = [NSError errorWithDomain:NSCocoaErrorDomain code:512 userInfo:nil]; return nil; } + (BOOL)removeOtherVersionsOfItemAtURL:(NSURL *)u error:(NSError **)e { return YES; } @end

/* ---------------- Spotlight, launching, accounts: nothing is indexed, and there is nobody else ---------------- */
CFTypeRef MDItemCreate(CFAllocatorRef a, CFStringRef p) { return NULL; } CFTypeRef MDItemCreateWithURL(CFAllocatorRef a, CFURLRef u) { return NULL; } CFTypeRef MDItemCopyAttribute(CFTypeRef i, CFStringRef n) { return NULL; } CFDictionaryRef MDItemCopyAttributes(CFTypeRef i, CFArrayRef n) { return NULL; } CFArrayRef MDItemCopyAttributeNames(CFTypeRef i) { return NULL; } CFTypeID MDItemGetTypeID(void) { return 0; }
@interface ScionQuery : NSObject @end @implementation ScionQuery @end typedef struct { size_t first_max, first_ms, progress_max, progress_ms, update_max, update_ms; } MDBatching;
CFTypeRef MDQueryCreate(CFAllocatorRef a, CFStringRef q, CFArrayRef l, CFArrayRef s) { return [[ScionQuery alloc] init]; } Boolean MDQueryExecute(CFTypeRef q, CFOptionFlags f) { return false; } void MDQueryStop(CFTypeRef q) {} void MDQueryDisableUpdates(CFTypeRef q) {} void MDQueryEnableUpdates(CFTypeRef q) {} Boolean MDQueryIsGatheringComplete(CFTypeRef q) { return true; } CFIndex MDQueryGetResultCount(CFTypeRef q) { return 0; } const void *MDQueryGetResultAtIndex(CFTypeRef q, CFIndex i) { return NULL; }
MDBatching MDQueryGetBatchingParameters(CFTypeRef q) { return (MDBatching){0}; } void MDQuerySetBatchingParameters(CFTypeRef q, MDBatching b) {} void MDQuerySetSearchScope(CFTypeRef q, CFArrayRef d, uint32_t o) {} void MDQuerySetSortComparator(CFTypeRef q, void *f, void *c) {}
CFArrayRef LSCopyAllHandlersForURLScheme(CFStringRef s) { return NULL; } CFArrayRef LSCopyAllRoleHandlersForContentType(CFStringRef t, uint32_t r) { return NULL; } CFURLRef LSCopyDefaultApplicationURLForContentType(CFStringRef t, uint32_t r, CFErrorRef *e) { if (e) *e = NULL; return NULL; } int LSCopyKindStringForTypeInfo(uint32_t t, uint32_t c, CFStringRef x, CFStringRef *o) { *o = NULL; return -10814; } int LSFindApplicationForInfo(uint32_t c, CFStringRef b, CFStringRef n, void *ref, CFURLRef *u) { if (u) *u = NULL; return -10814; }   /* kLSApplicationNotFoundErr */
int LSGetExtensionInfo(unsigned long n, const UniChar *s, unsigned long *at) { *at = ~0ul; for (unsigned long i = n; i--;) if (s[i] == '.') { if (i && i + 1 < n) *at = i + 1; break; } return 0; } int LSOpenCFURLRef(CFURLRef u, CFURLRef *l) { if (l) *l = NULL; return [[NSWorkspace sharedWorkspace] openURL:(NSURL *)u] ? 0 : -10814; }
int LSOpenFromURLSpec(const struct { CFURLRef app; CFArrayRef urls; void *ev; uint32_t flags; void *ref; } *s, CFURLRef *l) { if (l) *l = NULL; int e = 0; for (NSURL *u in (NSArray *)s->urls) if (![[NSWorkspace sharedWorkspace] openURL:u]) e = -10814; return e; }
CFTypeRef LSSharedFileListCopyProperty(CFTypeRef l, CFStringRef n) { return NULL; } int LSSharedFileListRemoveAllItems(CFTypeRef l) { return 0; } int CSBackupSetItemExcluded(CFURLRef u, Boolean x, Boolean p) { return 0; } int FSGetHFSUniStrFromString(CFStringRef s, struct { uint16_t n; UniChar u[255]; } *o) { NSUInteger n = MIN([(NSString *)s length], 255u); o->n = (uint16_t)n; [(NSString *)s getCharacters:o->u range:NSMakeRange(0, n)]; return 0; }
CFTypeRef CSGetLocalIdentityAuthority(void) { return @"local"; } CFTypeRef CSGetDefaultIdentityAuthority(void) { return @"local"; } CFTypeRef CSIdentityQueryCreateForName(CFAllocatorRef a, CFStringRef n, int c, int k, CFTypeRef au) { return [[ScionQuery alloc] init]; } CFTypeRef CSIdentityQueryCreateForPosixID(CFAllocatorRef a, uint32_t i, int k, CFTypeRef au) { return [[ScionQuery alloc] init]; } Boolean CSIdentityQueryExecute(CFTypeRef q, CFOptionFlags f, CFErrorRef *e) { return true; } CFArrayRef CSIdentityQueryCopyResults(CFTypeRef q) { return (CFArrayRef)[@[] retain]; }
CFStringRef CSIdentityGetFullName(CFTypeRef i) { return (CFStringRef)NSFullUserName(); } CFStringRef CSIdentityGetPosixName(CFTypeRef i) { return (CFStringRef)NSUserName(); } uint32_t CSIdentityGetPosixID(CFTypeRef i) { return getuid(); } Boolean CSIdentityIsHidden(CFTypeRef i) { return false; }
CFStringRef SCDynamicStoreCopyComputerName(CFTypeRef s, uint32_t *e) { if (e) *e = 0x08000100; return (CFStringRef)[[[[[NSProcessInfo processInfo] hostName] componentsSeparatedByString:@"."] firstObject] copy]; }

/* ---------------- AppleScript's component: none is installed ---------------- */
enum { errOSACantOpenComponent = -1762 }; void *OpenDefaultComponent(uint32_t t, uint32_t s) { return NULL; } short CloseComponent(void *c) { return 0; }
#define OSA(name, ...) int name(void *c, ##__VA_ARGS__) { return errOSACantOpenComponent; }
OSA(OSALoadScriptData, CFDataRef d, CFURLRef u, int f, uint32_t *s) OSA(OSAExecute, uint32_t s, uint32_t x, int m, uint32_t *r) OSA(OSADispose, uint32_t s) OSA(OSADoEvent, const void *e, uint32_t x, int m, void *r) OSA(OSAScriptError, uint32_t k, uint32_t t, void *d) OSA(OSAGetScriptInfo, uint32_t s, uint32_t k, long *r) OSA(OSACoerceToDesc, uint32_t s, uint32_t t, int m, void *d) OSA(OSASetActiveProc, void *p, long r) OSA(OSASetSendProc, void *p, long r) OSA(OSASetDefaultTarget, const void *t) OSA(OSAStoreFile, uint32_t s, uint32_t t, int m, short a, CFURLRef u)
CFDataRef OSAGetScriptDataFromURL(CFURLRef u, void *q, uint32_t f, uint32_t *t) { return NULL; } int AHGotoPage(CFStringRef b, CFStringRef p, CFStringRef a) { return -10814; } Boolean CheckEventQueueForUserCancel(void) { return false; } int HIThemeDrawChasingArrows(const CGRect *r, const void *i, CGContextRef c, uint32_t o) { return 0; }

/* ---------------- secure sockets and requests in C: they fail to open (NSURLSession and Network are the ways that work) ---------------- */
void *SSLCreateContext(CFAllocatorRef a, int side, int type) { return NULL; }
#define SSL(name, ...) int name(void *c, ##__VA_ARGS__) { return -50; }
SSL(SSLClose) SSL(SSLHandshake) SSL(SSLCopyPeerTrust, void **t) SSL(SSLGetNegotiatedCipher, uint16_t *v) SSL(SSLGetNegotiatedProtocolVersion, int *v) SSL(SSLGetSessionState, int *v) SSL(SSLGetSupportedCiphers, uint16_t *v, size_t *n) SSL(SSLRead, void *p, size_t n, size_t *k) SSL(SSLWrite, const void *p, size_t n, size_t *k) SSL(SSLSetAllowsExpiredCerts, Boolean f) SSL(SSLSetConnection, void *p) SSL(SSLSetEnableCertVerify, Boolean f) SSL(SSLSetEnabledCiphers, const uint16_t *v, size_t n) SSL(SSLSetIOFuncs, void *r, void *w) SSL(SSLSetPeerDomainName, const char *s, size_t n) SSL(SSLSetPeerID, const void *p, size_t n) SSL(SSLSetSessionOption, int o, Boolean f)
int SSLGetNumberSupportedCiphers(void *c, size_t *n) { *n = 0; return -50; } int SecTrustSetOptions(void *t, uint32_t o) { return -4; }
int SecKeychainAddInternetPassword(void *k, uint32_t a, const char *s, uint32_t b, const char *d, uint32_t e, const char *u, uint32_t f, const char *p, uint16_t port, uint32_t pr, uint32_t at, uint32_t n, const void *pw, void **i) { return -25291; } int SecKeychainFindInternetPassword(void *k, uint32_t a, const char *s, uint32_t b, const char *d, uint32_t e, const char *u, uint32_t f, const char *p, uint16_t port, uint32_t pr, uint32_t at, uint32_t *n, void **pw, void **i) { return -25300; }
int SecKeychainItemCopyContent(void *i, void *c, void *l, uint32_t *n, void **d) { return -25300; } int SecKeychainSearchCreateFromAttributes(void *k, uint32_t c, const void *l, void **s) { if (s) *s = NULL; return -25291; } int SecKeychainSearchCopyNext(void *s, void **i) { if (i) *i = NULL; return -25300; }   /* errSecNotAvailable, errSecItemNotFound */
CFTypeRef CFNetServiceCreate(CFAllocatorRef a, CFStringRef d, CFStringRef t, CFStringRef n, int p) { return [[ScionQuery alloc] init]; } CFTypeRef CFNetServiceBrowserCreate(CFAllocatorRef a, void *f, void *c) { return [[ScionQuery alloc] init]; } void CFNetServiceBrowserInvalidate(CFTypeRef b) {} void CFNetServiceBrowserScheduleWithRunLoop(CFTypeRef b, CFRunLoopRef r, CFStringRef m) {} void CFNetServiceBrowserUnscheduleFromRunLoop(CFTypeRef b, CFRunLoopRef r, CFStringRef m) {} Boolean CFNetServiceBrowserSearchForServices(CFTypeRef b, CFStringRef d, CFStringRef t, void *e) { return true; }   /* no server is ever found */
void CFNetServiceCancel(CFTypeRef s) {} CFStringRef CFNetServiceGetName(CFTypeRef s) { return CFSTR(""); } int CFNetServiceGetPortNumber(CFTypeRef s) { return 0; } CFStringRef CFNetServiceGetTargetHost(CFTypeRef s) { return NULL; } Boolean CFNetServiceResolve(CFTypeRef s, double t) { return false; } Boolean CFNetServiceSetClient(CFTypeRef s, void *f, void *c) { return true; } void CFNetServiceScheduleWithRunLoop(CFTypeRef s, CFRunLoopRef r, CFStringRef m) {} void CFNetServiceUnscheduleFromRunLoop(CFTypeRef s, CFRunLoopRef r, CFStringRef m) {}

/* ---------------- the print manager by hand: every session says that there is no printer ---------------- */
enum { kPMNoDefaultPrinter = -30872 };
int PMSessionError(void *s) { return kPMNoDefaultPrinter; } int PMSessionSetError(void *s, int e) { return 0; } int PMSessionBeginCGDocumentNoDialog(void *s, void *p, void *f) { return kPMNoDefaultPrinter; } int PMSessionEndDocumentNoDialog(void *s) { return kPMNoDefaultPrinter; } int PMSessionBeginPageNoDialog(void *s, void *f, const void *r) { return kPMNoDefaultPrinter; } int PMSessionEndPageNoDialog(void *s) { return kPMNoDefaultPrinter; } int PMSessionGetCGGraphicsContext(void *s, CGContextRef *c) { *c = NULL; return kPMNoDefaultPrinter; }
int PMSessionValidatePageFormat(void *s, void *f, Boolean *r) { if (r) *r = false; return 0; } int PMSessionValidatePrintSettings(void *s, void *p, Boolean *r) { if (r) *r = false; return 0; } int PMGetFirstPage(void *p, uint32_t *n) { *n = 1; return 0; } int PMGetLastPage(void *p, uint32_t *n) { *n = 0x7FFFFFFF; return 0; } int PMGetDuplex(void *p, uint32_t *n) { *n = 1; return 0; } int PMPrintSettingsSetJobName(void *p, CFStringRef n) { return 0; }
typedef struct { double top, left, bottom, right; } PMRect; int PMGetAdjustedPaperRect(void *f, PMRect *r) { *r = (PMRect){-18, -18, 824, 577}; return 0; } int PMGetAdjustedPageRect(void *f, PMRect *r) { *r = (PMRect){0, 0, 806, 559}; return 0; }   /* A4, with a quarter of an inch around */
