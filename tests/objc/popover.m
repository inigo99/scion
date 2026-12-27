/* popover.m: an NSPopover has no title bar; a transient one closes when another window takes the focus, still says it is shown for the click
   that did it, and asks its delegate first; one that the app closes itself stays -> POPOVER OK */
#import <AppKit/AppKit.h>
static int bad; static BOOL allow = YES; static int closed;
#define CHECK(c) do { if (!(c)) { bad++; printf("line %d: %s\n", __LINE__, #c); } } while (0)
#define FRONT(x) do { [x orderOut:nil]; [x makeKeyAndOrderFront:nil]; } while (0)   /* (with no window manager on Linux, only a window that appears takes the focus) */
@interface D : NSObject <NSPopoverDelegate> @end
@implementation D
- (BOOL)popoverShouldClose:(NSPopover *)p { return allow; }
- (void)popoverDidClose:(NSNotification *)n { closed++; }
@end
static void spin(double s) { NSDate *end = [NSDate dateWithTimeIntervalSinceNow:s]; NSEvent *e; while ((e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:end inMode:NSDefaultRunLoopMode dequeue:YES])) [NSApp sendEvent:e]; }
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp finishLaunching];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(200, 400, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    FRONT(w); spin(0.5);
    D *d = [D new]; NSPopover *p = [NSPopover new]; NSViewController *c = [NSViewController new];
    c.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 160, 90)]; p.contentViewController = c; p.contentSize = NSMakeSize(160, 90); p.delegate = d; p.behavior = NSPopoverBehaviorTransient;
    CHECK(!p.shown);
    [p showRelativeToRect:w.contentView.bounds ofView:w.contentView preferredEdge:NSMinYEdge]; spin(0.5);
    NSWindow *pw = c.view.window;
    CHECK(p.shown); CHECK(!(pw.styleMask & NSWindowStyleMaskTitled)); CHECK(pw.keyWindow); CHECK(fabs(pw.frame.size.width - 160) <= 2 && fabs(pw.frame.size.height - 90) <= 2);
    allow = NO; FRONT(w); spin(0.3); CHECK(pw.visible && !closed);
    FRONT(pw); spin(0.3); allow = YES;
    FRONT(w); for (int i = 0; i < 20 && !closed; i++) spin(0.05);
    CHECK(closed == 1 && !pw.visible); CHECK(p.shown); [p performClose:nil]; CHECK(closed == 1); spin(0.6); CHECK(!p.shown);
    p.behavior = NSPopoverBehaviorApplicationDefined;
    [p showRelativeToRect:w.contentView.bounds ofView:w.contentView preferredEdge:NSMinYEdge]; spin(0.3); FRONT(w); spin(0.3); CHECK(pw.visible && closed == 1);
    [p close]; CHECK(closed == 2 && !p.shown);
    puts(bad ? "POPOVER FAIL" : "POPOVER OK");
} return bad != 0; }
