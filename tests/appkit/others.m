/* The windows of programs, as window managers use them (src/appkit/others.m): refused without the user's word; with it, this program's own
 * window is found, moved and named. Where no window manager keeps a list (a bare X server) only the first part is tried. */
#import <AppKit/AppKit.h>
#include <stdio.h>
typedef CFTypeRef Ref;
Ref AXUIElementCreateSystemWide(void), AXUIElementCreateApplication(int), AXValueCreate(uint32_t, const void *); int AXUIElementCopyAttributeValue(Ref, CFStringRef, Ref *), AXUIElementSetAttributeValue(Ref, CFStringRef, Ref); bool AXValueGetValue(Ref, uint32_t, void *);
uint32_t AXValueGetType(Ref); unsigned long AXValueGetTypeID(void), AXUIElementGetTypeID(void); unsigned char AXIsProcessTrusted(void); CFArrayRef CGWindowListCopyWindowInfo(uint32_t, uint32_t);
static int bad; 
#define CHECK(c) do { if (!(c)) { printf("line %d: %s\n", __LINE__, #c); bad++; } } while (0)
static void pass(double s) { [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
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
    printf("%s\n", bad ? "OTHERS FAIL" : "OTHERS OK"); return bad != 0;
} }
