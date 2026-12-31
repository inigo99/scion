/* The windows of programs, as window managers use them (src/appkit/others.m): refused without the user's word; with it, this program's own
 * window is found, moved and named. Where no window manager keeps a list (a bare X server) only the first part is tried. */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include "../../src/uibridge.h"
typedef CFTypeRef Ref;
Ref AXUIElementCreateSystemWide(void), AXUIElementCreateApplication(int), AXValueCreate(uint32_t, const void *); int AXUIElementCopyAttributeValue(Ref, CFStringRef, Ref *), AXUIElementSetAttributeValue(Ref, CFStringRef, Ref); bool AXValueGetValue(Ref, uint32_t, void *);
uint32_t AXValueGetType(Ref); unsigned long AXValueGetTypeID(void), AXUIElementGetTypeID(void); unsigned char AXIsProcessTrusted(void); CFArrayRef CGWindowListCopyWindowInfo(uint32_t, uint32_t);
int64_t _scion_ui(int op, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e); Ref CGEventTapCreate(int, int, int, uint64_t, void *, void *), CFMachPortCreateRunLoopSource(Ref, Ref, long); void CGEventTapEnable(Ref, bool); bool CGEventTapIsEnabled(Ref); int64_t CGEventGetIntegerValueField(Ref, uint32_t);
static int bad, keys; static int64_t last = -1; static Ref heard(void *proxy, uint32_t type, Ref e, void *n) { ++*(int *)n; last = CGEventGetIntegerValueField(e, 9); return e; }

#define CHECK(c) do { if (!(c)) { printf("line %d: %s\n", __LINE__, #c); bad++; } } while (0)
static void pass(double s) { [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static NSString *by_return(NSView *v) { if ([v isKindOfClass:[NSButton class]] && [((NSButton *)v).keyEquivalent isEqual:@"\r"]) return ((NSButton *)v).title; for (NSView *x in v.subviews) { NSString *t = by_return(x); if (t) return t; } return nil; }
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; NSUserDefaults *u = [NSUserDefaults standardUserDefaults]; [u removeObjectForKey:@"ScionMayMoveOtherWindows"];
    Ref me = AXUIElementCreateApplication(getpid()), v = NULL; CHECK(!AXIsProcessTrusted() && AXUIElementCopyAttributeValue(me, CFSTR("AXWindows"), &v) == -25211 && !v); CHECK([[NSWorkspace sharedWorkspace].frontmostApplication isEqual:[NSRunningApplication currentApplication]]);
    CGPoint p = {3, 4}, q; CGSize z; Ref pv = AXValueCreate(1, &p); CHECK(AXValueGetType(pv) == 1 && AXValueGetValue(pv, 1, &q) && q.x == 3 && q.y == 4 && !AXValueGetValue(pv, 2, &z)); CHECK(CFGetTypeID(pv) == AXValueGetTypeID() && CFGetTypeID(me) == AXUIElementGetTypeID() && CFEqual(me, AXUIElementCreateApplication(getpid())));
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(200, 200, 300, 200) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO]; w.title = @"Mine to move"; [w makeKeyAndOrderFront:nil]; pass(1);
    NSArray *all = CFBridgingRelease(CGWindowListCopyWindowInfo(1, 0)); BOOL listed = NO; for (NSDictionary *d in all) if ([d[@"kCGWindowOwnerPID"] intValue] == getpid()) { listed = YES; CHECK(!d[@"kCGWindowName"]); }
    if (listed) {
        [u setBool:YES forKey:@"ScionMayMoveOtherWindows"]; Ref win = NULL, t = NULL; CHECK(AXIsProcessTrusted() && !AXUIElementCopyAttributeValue(me, CFSTR("AXFocusedWindow"), &win) && win);
        if (win) {
            CHECK(!AXUIElementCopyAttributeValue(win, CFSTR("AXTitle"), &t) && [(__bridge id)t isEqual:@"Mine to move"]); p = CGPointMake(120, 90); z = CGSizeMake(420, 330);
            CHECK(!AXUIElementSetAttributeValue(win, CFSTR("AXPosition"), AXValueCreate(1, &p)) && !AXUIElementSetAttributeValue(win, CFSTR("AXSize"), AXValueCreate(2, &z))); pass(1);
            CHECK(!AXUIElementCopyAttributeValue(win, CFSTR("AXPosition"), &t) && AXValueGetValue(t, 1, &q) && fabs(q.x - 120) < 2 && fabs(q.y - 90) < 2); CHECK(!AXUIElementCopyAttributeValue(win, CFSTR("AXSize"), &t) && AXValueGetValue(t, 2, &z) && fabs(z.width - 420) < 2 && fabs(z.height - 330) < 2);
            CHECK(fabs(NSWidth(w.frame) - 420) < 12);   /* Wine counts the border */ CHECK([[NSWorkspace sharedWorkspace].runningApplications containsObject:[NSRunningApplication currentApplication]]);
        }
        [u removeObjectForKey:@"ScionMayMoveOtherWindows"];
    }
    /* event taps: Return refuses, and then there is none; once allowed, a key given to any program is heard */
    if (_scion_ui(UI_LISTEN, 0, 0, 0, 0, 0) == 1) {
        [u removeObjectForKey:@"ScionMaySeeKeysEverywhere"]; __block BOOL safe = NO;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{ NSString *t = by_return(NSApp.modalWindow.contentView); safe = [t isEqual:@"Don’t Allow"] || [t isEqual:@"No permitir"]; [NSApp stopModalWithCode:NSAlertFirstButtonReturn]; });
        CHECK(!CGEventTapCreate(1, 0, 1, 1 << 10, heard, NULL) && safe); CHECK(!CGEventTapCreate(1, 0, 1, 1 << 10, heard, NULL));
        [u setBool:YES forKey:@"ScionMaySeeKeysEverywhere"]; CHECK(!CGEventTapCreate(1, 0, 0, 1 << 10, heard, NULL)); Ref tap = CGEventTapCreate(1, 0, 1, 1 << 10, heard, &keys), src = CFMachPortCreateRunLoopSource(NULL, tap, 0); CHECK(tap && src && CGEventTapIsEnabled(tap));
        if (_scion_ui(UI_TEST, 9, 5, 5, (uint64_t)-38, 0) == 1) {   /* the A key, as X counts it */
            pass(1); CHECK(keys == 1 && last == 0); CGEventTapEnable(tap, false); _scion_ui(UI_TEST, 9, 5, 5, (uint64_t)-38, 0); pass(.5); CHECK(keys == 1);
        }
        CFRelease(tap); [u removeObjectForKey:@"ScionMaySeeKeysEverywhere"];
    }
    printf("%s\n", bad ? "OTHERS FAIL" : "OTHERS OK"); return bad != 0;
} }
