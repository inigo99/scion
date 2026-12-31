/* others.m — the windows of other programs, as the Mac's window managers use them (Rectangle): the accessibility calls that find
 * a window, tell its place and size and change them, CGWindowListCopyWindowInfo, and the other programs in NSWorkspace. The
 * host has the windows (../others.h); a Mac asks the user before an app may do this, and so does Scion, once for each app.
 * ponytail: only windows, not what is in them, and no notifications of theirs (AXObserver): apps that wait for one do not see it. */
#import "internal.h"
CFDictionaryRef CGRectCreateDictionaryRepresentation(CGRect);
enum { AX_DISABLED = -25211, AX_NO_VALUE = -25212, AX_UNSUPPORTED = -25205, AX_NO_ACTION = -25206, AX_INVALID = -25202, AX_ILLEGAL = -25201 };
static MwOther *others(NSInteger *count) {   /* the one in front first; NULL where the system has no such list */
    MwOther *o = calloc(256, sizeof *o); *count = (NSInteger)ui(UI_OTHERS, UI_O_LIST, 0, U(o), 256, 0); if (*count >= 0) return o; free(o); *count = 0; return NULL;
}
static BOOL known(uint64_t id, MwOther *out) { NSInteger n; MwOther *o = others(&n); BOOL found = NO; for (NSInteger i = 0; i < n && !found; i++) if (o[i].id == id) { *out = o[i]; found = YES; } free(o); return found; }

/* ---------------- the user's word */
static NSString *const TRUST = @"ScionMayMoveOtherWindows";
static BOOL trusted(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:TRUST]; }
void mw_ask_trust(void) {
    static BOOL asking; if (asking || trusted()) return; NSInteger n; MwOther *o = others(&n); if (!o) return; free(o); asking = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSAlert *a = [[[NSAlert alloc] init] autorelease]; BOOL es = [[NSLocale preferredLanguages].firstObject hasPrefix:@"es"]; NSString *who = [NSProcessInfo processInfo].processName;
        a.messageText = [NSString stringWithFormat:es ? @"“%@” quiere mover las ventanas de otros programas" : @"“%@” would like to move the windows of other programs", who];
        a.informativeText = es ? @"Verá sus títulos, dónde están y qué tamaño tienen, y podrá cambiarlo." : @"It will see their titles, where they are and how big, and will be able to change that.";
        [a addButtonWithTitle:es ? @"Permitir" : @"Allow"]; [a addButtonWithTitle:es ? @"No permitir" : @"Don’t Allow"];
        if ([a runModal] == NSAlertFirstButtonReturn) { [[NSUserDefaults standardUserDefaults] setBool:YES forKey:TRUST]; [[NSUserDefaults standardUserDefaults] synchronize]; }
        asking = NO;
    });
}
unsigned char AXIsProcessTrusted(void) { return trusted(); } unsigned char AXAPIEnabled(void) { return trusted(); }
unsigned char AXIsProcessTrustedWithOptions(CFDictionaryRef o) { if ([((NSDictionary *)o)[@"AXTrustedCheckOptionPrompt"] boolValue]) mw_ask_trust(); return trusted(); }

/* ---------------- a point, a size, a rectangle or a range in an object */
@interface _MWAXValue : NSObject { @public uint32_t type; double v[4]; } @end
static size_t size_of(uint32_t t) { return t == 1 || t == 2 || t == 4 ? 16 : t == 3 ? 32 : 0; }
@implementation _MWAXValue - (unsigned long)_mwCFTypeID { return 0x4159; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[_MWAXValue class]] && ((_MWAXValue *)o)->type == type && !memcmp(((_MWAXValue *)o)->v, v, size_of(type)); } - (NSUInteger)hash { return type; }
@end
unsigned long AXValueGetTypeID(void) { return 0x4159; }
CFTypeRef AXValueCreate(uint32_t t, const void *p) { if (!size_of(t) || !p) return NULL; _MWAXValue *x = [[_MWAXValue alloc] init]; x->type = t; memcpy(x->v, p, size_of(t)); return (CFTypeRef)x; }
uint32_t AXValueGetType(CFTypeRef v) { return v ? ((_MWAXValue *)v)->type : 0; }
bool AXValueGetValue(CFTypeRef v, uint32_t t, void *out) { _MWAXValue *x = (_MWAXValue *)v; if (!x || ![x isKindOfClass:[_MWAXValue class]] || x->type != t) return false; memcpy(out, x->v, size_of(t)); return true; }

/* ---------------- elements: the system (no pid), a program, a window */
@interface _MWAXElement : NSObject { @public int pid; uint64_t win; } @end
@implementation _MWAXElement - (unsigned long)_mwCFTypeID { return 0x4158; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[_MWAXElement class]] && ((_MWAXElement *)o)->pid == pid && ((_MWAXElement *)o)->win == win; } - (NSUInteger)hash { return (NSUInteger)win * 31 + (NSUInteger)pid; }
@end
static id element(int pid, uint64_t win) { _MWAXElement *e = [[[_MWAXElement alloc] init] autorelease]; e->pid = pid; e->win = win; return e; }
CFTypeRef AXUIElementCreateApplication(int pid) { return (CFTypeRef)[element(pid, 0) retain]; }
CFTypeRef AXUIElementCreateSystemWide(void) { return AXUIElementCreateApplication(0); }
unsigned long AXUIElementGetTypeID(void) { return 0x4158; }
int AXUIElementGetPid(CFTypeRef e, int *pid) { if (e && pid) *pid = ((_MWAXElement *)e)->pid; return e ? 0 : AX_ILLEGAL; }
int _AXUIElementGetWindow(CFTypeRef e, uint32_t *id) { uint64_t w = e ? ((_MWAXElement *)e)->win : 0; if (id) *id = (uint32_t)w; return w ? 0 : AX_ILLEGAL; }
static CGRect points(MwOther *o) { CGFloat s = mw_scale0(); return CGRectMake(o->x / s, o->y / s, o->w / s, o->h / s); }
static id value(uint32_t t, const void *p) { return [(id)AXValueCreate(t, p) autorelease]; }
/* nil: it has none; `fail`: why */
static id attribute(_MWAXElement *e, NSString *a, int *fail) {
    *fail = AX_NO_VALUE;
    if (e->win) {
        MwOther o; if (!known(e->win, &o)) { *fail = AX_INVALID; return nil; } CGRect r = points(&o);
        if ([a isEqual:@"AXRole"]) return @"AXWindow"; if ([a isEqual:@"AXSubrole"]) return @"AXStandardWindow"; if ([a isEqual:@"AXTitle"]) return @(o.title) ?: @"";
        if ([a isEqual:@"AXPosition"]) return value(1, &r.origin); if ([a isEqual:@"AXSize"]) return value(2, &r.size); if ([a isEqual:@"AXFrame"]) return value(3, &r);
        if ([a isEqual:@"AXMinimized"]) return @((BOOL)((o.flags & UI_OF_MINIMIZED) != 0)); if ([a isEqual:@"AXMain"] || [a isEqual:@"AXFocused"]) return @((BOOL)((o.flags & UI_OF_FRONT) != 0));
        if ([a isEqual:@"AXFullScreen"] || [a isEqual:@"AXModal"]) return @NO; if ([a isEqual:@"AXParent"] || [a isEqual:@"AXTopLevelUIElement"]) return element(e->pid, 0); if ([a isEqual:@"AXChildren"]) return @[];
        *fail = AX_UNSUPPORTED; return nil;
    }
    NSInteger n; MwOther *o = others(&n); id v = nil; if ([a isEqual:@"AXFocusedUIElement"] || [a isEqual:@"AXMainWindow"]) a = @"AXFocusedWindow";
    if ([a isEqual:@"AXFocusedApplication"]) { for (NSInteger i = 0; i < n && !v; i++) if (o[i].flags & UI_OF_FRONT) v = element(o[i].pid, 0); }
    else if ([a isEqual:@"AXFocusedWindow"]) {   /* of the system: the one in front; of a program: its first that is not minimized */
        for (NSInteger i = 0; i < n && !v; i++) if (e->pid ? o[i].pid == e->pid && !(o[i].flags & UI_OF_MINIMIZED) : o[i].flags & UI_OF_FRONT) v = element(o[i].pid, o[i].id);
    } else if (e->pid && ([a isEqual:@"AXWindows"] || [a isEqual:@"AXChildren"])) { v = [NSMutableArray array]; for (NSInteger i = 0; i < n; i++) if (o[i].pid == e->pid) [v addObject:element(e->pid, o[i].id)]; }
    else if (e->pid && [a isEqual:@"AXTitle"]) { for (NSInteger i = 0; i < n && !v; i++) if (o[i].pid == e->pid) v = @(o[i].app); }
    else if (e->pid && [a isEqual:@"AXFrontmost"]) { v = @NO; for (NSInteger i = 0; i < n; i++) if (o[i].pid == e->pid && o[i].flags & UI_OF_FRONT) v = @YES; }
    else if ([a isEqual:@"AXRole"]) v = e->pid ? @"AXApplication" : @"AXSystemWide"; else if ([a isEqual:@"AXHidden"]) v = @NO; else *fail = AX_UNSUPPORTED;
    free(o); return v;
}
int AXUIElementCopyAttributeValue(CFTypeRef e, CFStringRef a, CFTypeRef *v) { if (v) *v = NULL; if (!trusted()) return AX_DISABLED; if (!e || !a || !v) return AX_ILLEGAL; int f; id x = attribute((id)e, (NSString *)a, &f); *v = (CFTypeRef)[x retain]; return x ? 0 : f; }
int AXUIElementGetAttributeValueCount(CFTypeRef e, CFStringRef a, CFIndex *n) { CFTypeRef v; if (n) *n = 0; int r = AXUIElementCopyAttributeValue(e, a, &v); if (r) return r; BOOL list = [(id)v isKindOfClass:[NSArray class]]; if (list && n) *n = (CFIndex)[(NSArray *)v count]; CFRelease(v); return list ? 0 : AX_ILLEGAL; }
int AXUIElementCopyAttributeValues(CFTypeRef e, CFStringRef a, long i, long n, CFArrayRef *out) {
    if (out) *out = NULL; CFTypeRef v; int r = AXUIElementCopyAttributeValue(e, a, &v); if (r) return r; NSArray *l = [(id)v autorelease]; if (![l isKindOfClass:[NSArray class]] || i < 0 || i > (long)l.count) return AX_ILLEGAL;
    *out = (CFArrayRef)[[l subarrayWithRange:NSMakeRange((NSUInteger)i, MIN((NSUInteger)n, l.count - (NSUInteger)i))] retain]; return 0;
}
int AXUIElementCopyMultipleAttributeValues(CFTypeRef e, CFArrayRef as, unsigned o, CFArrayRef *v) {
    if (v) *v = NULL; if (!trusted()) return AX_DISABLED; NSMutableArray *l = [[NSMutableArray alloc] init]; int f; for (NSString *a in (NSArray *)as) { id x = attribute((id)e, a, &f); if (!x && o & 1) { [l release]; return f; } [l addObject:x ?: [NSNull null]]; } *v = (CFArrayRef)l; return 0;
}
int AXUIElementCopyElementAtPosition(CFTypeRef e, float x, float y, CFTypeRef *v) {
    if (v) *v = NULL; if (!trusted()) return AX_DISABLED; NSInteger n; MwOther *o = others(&n); id found = nil; int pid = ((_MWAXElement *)e)->pid;
    for (NSInteger i = 0; i < n && !found; i++) if (!(o[i].flags & UI_OF_MINIMIZED) && (!pid || o[i].pid == pid) && CGRectContainsPoint(points(&o[i]), CGPointMake(x, y))) found = element(o[i].pid, o[i].id);
    free(o); *v = (CFTypeRef)[found retain]; return found ? 0 : AX_NO_VALUE;
}
static NSArray *of_window(void) { return @[@"AXRole", @"AXSubrole", @"AXTitle", @"AXPosition", @"AXSize", @"AXFrame", @"AXMinimized", @"AXMain", @"AXFocused", @"AXFullScreen", @"AXParent"]; }
static BOOL can_set(_MWAXElement *e, NSString *a) {
    if (!e->win) return e->pid && [a isEqual:@"AXFrontmost"]; if (![@[@"AXPosition", @"AXSize", @"AXFrame", @"AXMinimized", @"AXMain", @"AXFocused"] containsObject:a]) return NO;
    MwOther o; return ![a isEqual:@"AXSize"] || (known(e->win, &o) && o.flags & UI_OF_RESIZES);
}
int AXUIElementIsAttributeSettable(CFTypeRef e, CFStringRef a, unsigned char *s) { if (s) *s = 0; if (!trusted()) return AX_DISABLED; if (s) *s = can_set((id)e, (NSString *)a); return 0; }
int AXUIElementSetAttributeValue(CFTypeRef el, CFStringRef at, CFTypeRef v) {
    if (!trusted()) return AX_DISABLED; _MWAXElement *e = (id)el; NSString *a = (NSString *)at; if (!can_set(e, a)) return AX_UNSUPPORTED; uint64_t w = e->win;
    if (!w) { NSInteger n; MwOther *o = others(&n); for (NSInteger i = 0; i < n && !w; i++) if (o[i].pid == e->pid) w = o[i].id; free(o); return w && ui(UI_OTHERS, UI_O_FRONT, w, 0, 0, 0) == 1 ? 0 : AX_NO_VALUE; }
    if ([a isEqual:@"AXMinimized"]) return ui(UI_OTHERS, UI_O_MINIMIZE, w, 0, [(id)v boolValue], 0) == 1 ? 0 : AX_INVALID;
    if ([a isEqual:@"AXMain"] || [a isEqual:@"AXFocused"]) return ui(UI_OTHERS, UI_O_FRONT, w, 0, 0, 0) == 1 ? 0 : AX_INVALID;
    MwOther o; if (!known(w, &o)) return AX_INVALID; CGRect r = points(&o), was = r;
    /* a window that was just moved may not be there yet: what was asked for last counts, for a moment */
    static uint64_t last; static CGRect asked; static double when; double now = CFAbsoluteTimeGetCurrent(); if (last == w && now - when < .3) r = asked;
    if (!AXValueGetValue(v, 1, &r.origin) && !AXValueGetValue(v, 2, &r.size) && !AXValueGetValue(v, 3, &r)) return AX_ILLEGAL; (void)was;
    last = w; asked = r; when = now; CGFloat s = mw_scale0(); int32_t f[4] = {(int32_t)lround(r.origin.x * s), (int32_t)lround(r.origin.y * s), (int32_t)lround(r.size.width * s), (int32_t)lround(r.size.height * s)};
    return ui(UI_OTHERS, UI_O_FRAME, w, U(f), 0, 0) == 1 ? 0 : AX_INVALID;
}
int AXUIElementCopyAttributeNames(CFTypeRef e, CFArrayRef *v) { if (v) *v = NULL; if (!trusted()) return AX_DISABLED; *v = (CFArrayRef)[(((_MWAXElement *)e)->win ? of_window() : @[@"AXRole", @"AXTitle", @"AXWindows", @"AXFocusedWindow", @"AXMainWindow", @"AXFrontmost", @"AXHidden"]) retain]; return 0; }
int AXUIElementCopyParameterizedAttributeNames(CFTypeRef e, CFArrayRef *v) { if (v) *v = trusted() ? (CFArrayRef)[@[] retain] : NULL; return trusted() ? 0 : AX_DISABLED; }
int AXUIElementCopyParameterizedAttributeValue(CFTypeRef e, CFStringRef a, CFTypeRef p, CFTypeRef *v) { if (v) *v = NULL; return trusted() ? -25213 : AX_DISABLED; }
int AXUIElementCopyActionNames(CFTypeRef e, CFArrayRef *v) { if (v) *v = trusted() ? (CFArrayRef)[(((_MWAXElement *)e)->win ? @[@"AXRaise"] : @[]) retain] : NULL; return trusted() ? 0 : AX_DISABLED; }
int AXUIElementCopyActionDescription(CFTypeRef e, CFStringRef a, CFStringRef *v) { if (v) *v = trusted() ? (CFStringRef)[(NSString *)a copy] : NULL; return trusted() ? 0 : AX_DISABLED; }
int AXUIElementPerformAction(CFTypeRef e, CFStringRef a) { if (!trusted()) return AX_DISABLED; uint64_t w = ((_MWAXElement *)e)->win; return w && [(NSString *)a isEqual:@"AXRaise"] ? ui(UI_OTHERS, UI_O_FRONT, w, 0, 0, 0) == 1 ? 0 : AX_INVALID : AX_NO_ACTION; }
int AXUIElementSetMessagingTimeout(CFTypeRef e, float t) { return 0; }

/* ---------------- the list of windows (their names only with the user's word, as on a Mac) */
#define KEY(n) NSString *const n = @#n;
KEY(kCGWindowNumber) KEY(kCGWindowBounds) KEY(kCGWindowAlpha) KEY(kCGWindowLayer) KEY(kCGWindowName) KEY(kCGWindowOwnerName) KEY(kCGWindowOwnerPID) KEY(kCGWindowIsOnscreen)
CFArrayRef CGWindowListCopyWindowInfo(uint32_t opts, uint32_t rel) {   /* 1 only those on the screen, 2 above rel, 4 below it, 8 and itself */
    NSInteger n; MwOther *o = others(&n); NSMutableArray *a = [[NSMutableArray alloc] init]; BOOL past = NO;
    for (NSInteger i = 0; i < n; i++) {
        BOOL gone = o[i].flags & UI_OF_MINIMIZED, it = (uint32_t)o[i].id == rel; if (it) past = YES; if (gone && opts & 1) continue;
        if (opts & 14 && !(it ? opts & 8 : past ? opts & 4 : opts & 2)) continue;
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{kCGWindowNumber: @((uint32_t)o[i].id), kCGWindowBounds: [(id)CGRectCreateDictionaryRepresentation(points(&o[i])) autorelease], kCGWindowAlpha: @1, kCGWindowLayer: @0, kCGWindowOwnerName: @(o[i].app) ?: @"", kCGWindowOwnerPID: @(o[i].pid), @"kCGWindowStoreType": @1, @"kCGWindowSharingState": @1, @"kCGWindowMemoryUsage": @0}];
        if (!gone) d[kCGWindowIsOnscreen] = @YES; if (trusted()) d[kCGWindowName] = @(o[i].title) ?: @""; [a addObject:d];
    }
    free(o); return (CFArrayRef)a;
}

/* ---------------- the other programs, once the app may know of them */
@interface _MWOtherApp : NSRunningApplication { @public int _pid; NSString *_name; } @end
@implementation _MWOtherApp
- (void)dealloc { [_name release]; [super dealloc]; }
- (int)processIdentifier { return _pid; } - (NSString *)localizedName { return _name; } - (NSString *)bundleIdentifier { return [@"other." stringByAppendingString:_name.lowercaseString]; }
- (NSURL *)bundleURL { return nil; } - (NSURL *)executableURL { return nil; } - (NSImage *)icon { return [NSImage imageNamed:NSImageNameApplicationIcon]; } - (BOOL)isFinishedLaunching { return YES; } - (BOOL)isHidden { return NO; }
- (NSApplicationActivationPolicy)activationPolicy { return NSApplicationActivationPolicyRegular; } - (BOOL)isEqual:(id)o { return [o isKindOfClass:[_MWOtherApp class]] && ((_MWOtherApp *)o)->_pid == _pid; } - (NSUInteger)hash { return (NSUInteger)_pid; }
- (BOOL)isActive { int f; return [attribute(element(_pid, 0), @"AXFrontmost", &f) boolValue]; } - (BOOL)ownsMenuBar { return self.isActive; }
- (BOOL)activateWithOptions:(NSApplicationActivationOptions)o { return AXUIElementSetAttributeValue((CFTypeRef)element(_pid, 0), CFSTR("AXFrontmost"), kCFBooleanTrue) == 0; }
- (BOOL)hide { return NO; } - (BOOL)unhide { return NO; } - (BOOL)forceTerminate { return NO; }
- (BOOL)terminate { NSInteger n; MwOther *o = others(&n); BOOL any = NO; for (NSInteger i = 0; i < n; i++) if (o[i].pid == _pid && trusted()) any |= ui(UI_OTHERS, UI_O_CLOSE, o[i].id, 0, 0, 0) == 1; free(o); return any; }
@end
static NSRunningApplication *app_of(MwOther *o) { if (o->pid == getpid()) return [NSRunningApplication currentApplication]; _MWOtherApp *a = [[[_MWOtherApp alloc] init] autorelease]; a->_pid = o->pid; a->_name = [@(o->app) ?: @"" copy]; return a; }
@interface _MWFrontWatch : NSObject { NSRunningApplication *_was; } @end
@implementation _MWFrontWatch   /* ponytail: looked at twice a second, not told by the system */
- (void)look:(NSTimer *)t {
    NSWorkspace *w = [NSWorkspace sharedWorkspace]; NSRunningApplication *now = w.frontmostApplication; if ([now isEqual:_was] || now == _was) return; NSRunningApplication *was = [_was autorelease]; _was = [now retain];
    if (was) [w.notificationCenter postNotificationName:@"NSWorkspaceDidDeactivateApplicationNotification" object:w userInfo:@{@"NSWorkspaceApplicationKey": was}];
    if (was) [w.notificationCenter postNotificationName:@"NSWorkspaceDidActivateApplicationNotification" object:w userInfo:@{@"NSWorkspaceApplicationKey": now}];
}
@end
@implementation NSWorkspace (ScionOthers)
- (NSRunningApplication *)frontmostApplication {
    if (!trusted()) return [NSRunningApplication currentApplication];
    static BOOL watched; if (!watched && [NSThread isMainThread]) { watched = YES; [NSTimer scheduledTimerWithTimeInterval:.5 target:[[_MWFrontWatch alloc] init] selector:@selector(look:) userInfo:nil repeats:YES]; }
    NSInteger n; MwOther *o = others(&n); NSRunningApplication *a = nil; for (NSInteger i = 0; i < n && !a; i++) if (o[i].flags & UI_OF_FRONT && o[i].pid) a = app_of(&o[i]); free(o); return a ?: [NSRunningApplication currentApplication];
}
- (NSArray *)runningApplications {
    NSMutableArray *a = [NSMutableArray arrayWithObject:[NSRunningApplication currentApplication]]; if (!trusted()) return a;
    NSInteger n; MwOther *o = others(&n); for (NSInteger i = 0; i < n; i++) if (o[i].pid) { id x = app_of(&o[i]); if (![a containsObject:x]) [a addObject:x]; } free(o); return a;
}
@end
@implementation NSRunningApplication (ScionList)
+ (NSArray *)runningApplicationsWithBundleIdentifier:(NSString *)i { NSMutableArray *a = [NSMutableArray array]; for (NSRunningApplication *x in [NSWorkspace sharedWorkspace].runningApplications) if ([x.bundleIdentifier isEqual:i]) [a addObject:x]; return a; }
+ (instancetype)runningApplicationWithProcessIdentifier:(pid_t)p { for (NSRunningApplication *x in [NSWorkspace sharedWorkspace].runningApplications) if (x.processIdentifier == p) return x; return nil; }
@end
