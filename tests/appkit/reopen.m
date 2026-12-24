/* What tests/open.sh opens again once its window is closed: a document app (Info.plist's CFBundleDocumentTypes), which gets a new
 * one, or (REOPEN_ICON) one with only an icon by the clock, for which the host says so. Prints each change. ARC. */
#import <Cocoa/Cocoa.h>
uint64_t _scion_ui(uint64_t, uint64_t, uint64_t, uint64_t, uint64_t, uint64_t);
enum { UI_TEST = 25 };
static void say(NSString *s) { static NSString *last; if ([s isEqualToString:last]) return; last = s; printf("%s\n", s.UTF8String); fflush(stdout); }
@interface Note : NSDocument @end
@implementation Note
- (void)makeWindowControllers {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    [self addWindowController:[[NSWindowController alloc] initWithWindow:w]];
}
@end
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; __block int t = 0; static NSStatusItem *icon;
    if (getenv("REOPEN_ICON")) { icon = [[NSStatusBar systemStatusBar] statusItemWithLength:22]; icon.button.title = @"R"; }
    [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *x) {
        int n = 0; char note[400] = ""; NSString *title = @"";
        for (NSWindow *w in [NSApp windows]) if (w.isVisible && (w.styleMask & NSWindowStyleMaskTitled)) { n++; title = w.title; if (t == 5) [w performClose:nil]; }
        if (_scion_ui(UI_TEST, 6, (uint64_t)note, sizeof note, 0, 0)) say([NSString stringWithFormat:@"NOTIFIED %s", strchr(note, '\n') + 1]);
        else if (++t > 6) say([NSString stringWithFormat:@"WINDOWS %d %@", n, title]);
        if (t == 8 && getenv("REOPEN_HANG")) for (;;) sleep(1);
        if (t > 200) exit(0);
    }];
    [NSApp run];
} return 0; }
