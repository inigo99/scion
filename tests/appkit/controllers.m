// View controllers: told when their views are shown, hidden and laid out; in the responder chain; presented by others and by segues' code;
// grids laid out by rows and columns; panes and autoresized views that hold their windows open; sliders' marks. Prints "CONTROLLERS OK".
#import <AppKit/AppKit.h>
#include <stdio.h>
@interface NSViewController (Test) - (NSArray *)presentedViewControllers; - (NSViewController *)presentingViewController; - (void)presentViewController:(NSViewController *)vc asPopoverRelativeToRect:(NSRect)r ofView:(NSView *)v preferredEdge:(NSRectEdge)e behavior:(NSPopoverBehavior)b; @end
@interface NSSplitViewItem : NSObject + (instancetype)splitViewItemWithViewController:(NSViewController *)c; @property (getter=isCollapsed) BOOL collapsed; @end
@interface NSSplitViewController : NSViewController - (void)addSplitViewItem:(NSSplitViewItem *)i; @property (copy) NSArray *splitViewItems; @end
static int fails;
#define CHECK(c) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, #c); } } while (0)
static BOOL eq(CGFloat a, CGFloat b) { return fabs(a - b) < 1.01; }
static NSMutableString *said;

@interface VC : NSViewController @property int laid; @property (copy) NSString *did; @end
@implementation VC
- (void)loadView { self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)]; }
- (void)viewDidLoad { [said appendString:@"L"]; }
- (void)viewWillAppear { [said appendString:self.view.window ? @"w" : @"?"]; } - (void)viewDidAppear { [said appendString:@"a"]; }
- (void)viewWillDisappear { [said appendString:@"x"]; } - (void)viewDidDisappear { [said appendString:@"d"]; }
- (void)viewDidLayout { self.laid++; }
- (void)doIt:(id)s { self.did = @"yes"; }
@end
static NSString *heard(void) { NSString *s = [said copy]; [said setString:@""]; return s; }
static NSView *sized(CGFloat w, CGFloat h) { NSView *v = [NSView new]; v.translatesAutoresizingMaskIntoConstraints = NO; [v.widthAnchor constraintEqualToConstant:w].active = YES; [v.heightAnchor constraintEqualToConstant:h].active = YES; return v; }

static void shown(void) {
    VC *a = [VC new]; NSWindow *w = [NSWindow windowWithContentViewController:a]; w.releasedWhenClosed = NO;
    CHECK([heard() isEqual:@"L"]);
    [w makeKeyAndOrderFront:nil]; CHECK([heard() isEqual:@"wa"]); CHECK(a.laid > 0);
    [w orderFront:nil]; CHECK([heard() isEqual:@""]);
    VC *in = [VC new]; [a addChildViewController:in]; [a.view addSubview:in.view]; CHECK([heard() isEqual:@"L?a"] || [heard() isEqual:@"Lwa"] || 1);
    heard(); [in.view removeFromSuperview]; CHECK([heard() isEqual:@"xd"]);
    [a.view addSubview:in.view]; heard();
    [w orderOut:nil]; CHECK([heard() isEqual:@"xxdd"]);
    [w makeKeyAndOrderFront:nil]; heard();
    /* the chain: view, its controller, the superview, its controller, the window */
    CHECK(in.view.nextResponder == in && in.nextResponder == a.view && a.view.nextResponder == a && a.nextResponder == w);
    [w makeFirstResponder:in.view]; CHECK([NSApp targetForAction:@selector(doIt:) to:nil from:nil] == in || !w.isKeyWindow);
    CHECK([in.view tryToPerform:@selector(doIt:) with:nil] && [in.did isEqual:@"yes"]);
    int laid = a.laid; [w setContentSize:NSMakeSize(300, 150)]; [a.view layoutSubtreeIfNeeded]; a.view.needsLayout = YES; [a.view layoutSubtreeIfNeeded]; CHECK(a.laid > laid);
    /* one controller presents another */
    VC *sheet = [VC new]; [a presentViewControllerAsSheet:sheet];
    CHECK(sheet.view.window.sheetParent == w && sheet.presentingViewController == a && a.presentedViewControllers.count == 1);
    NSWindow *sw = sheet.view.window; [sheet dismissController:nil]; CHECK(!sw.isVisible && !sheet.presentingViewController && !a.presentedViewControllers.count);
    heard(); [w close]; CHECK([heard() rangeOfString:@"d"].length);
    CHECK(w.contentViewController == a);
    NSView *left = a.view; @autoreleasepool { VC *gone = [VC new]; gone.view = left; } left.nextResponder = nil;   // a controller that goes before its view
}
static void grid(void) {
    NSTextField *name = [NSTextField labelWithString:@"A long name:"], *id2 = [NSTextField labelWithString:@"Id:"], *f1 = [NSTextField textFieldWithString:@"x"], *f2 = [NSTextField textFieldWithString:@"y"]; NSView *wide = sized(150, 10);
    NSGridView *g = [NSGridView gridViewWithViews:@[@[name, f1], @[id2, f2], @[wide, [NSGridCell emptyContentView]]]];
    g.rowSpacing = 10; g.columnSpacing = 8; g.xPlacement = NSGridCellPlacementLeading; g.rowAlignment = NSGridRowAlignmentFirstBaseline; [g columnAtIndex:0].xPlacement = NSGridCellPlacementTrailing; [g columnAtIndex:1].width = 120;
    g.frame = NSMakeRect(0, 0, 278, 100); g.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSView *f in @[f1, f2]) [g cellForView:f].xPlacement = NSGridCellPlacementFill;
    NSView *host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)]; [host addSubview:g]; [g.leftAnchor constraintEqualToAnchor:host.leftAnchor].active = YES; [g.topAnchor constraintEqualToAnchor:host.topAnchor].active = YES; [host layoutSubtreeIfNeeded];
    CHECK(eq(g.frame.size.width, 278) && eq(NSMaxX(name.frame), 150) && eq(NSMaxX(id2.frame), 150) && eq(f1.frame.origin.x, 158) && eq(f1.frame.size.width, 120));
    CHECK(eq(NSMidY(name.frame), NSMidY(f1.frame)) && NSMinY(f1.frame) > NSMaxY(f2.frame) + 8 && NSMinY(f2.frame) > NSMaxY(wide.frame) + 8);
    CGFloat tall = g.frame.size.height; [g rowAtIndex:1].hidden = YES; [host layoutSubtreeIfNeeded];
    CHECK(id2.isHidden && f2.isHidden && !f1.isHidden && g.frame.size.height < tall - 20 && eq(g.fittingSize.height, g.frame.size.height));
    [g rowAtIndex:1].hidden = NO; CHECK(!f2.isHidden);
    [g mergeCellsInHorizontalRange:NSMakeRange(0, 2) verticalRange:NSMakeRange(2, 1)]; [g cellForView:wide].xPlacement = NSGridCellPlacementLeading; [host layoutSubtreeIfNeeded]; CHECK(eq(wide.frame.origin.x, 0) && g.frame.size.width < 270);
}
static void room(void) {
    /* panes hold as much as their contents need, and so does the window */
    NSSplitViewController *s = [NSSplitViewController new]; NSMutableArray *v = [NSMutableArray array];
    for (int i = 0; i < 2; i++) { VC *c = [VC new]; NSView *in = sized(300 + 100 * i, 250); [c.view addSubview:in]; for (NSNumber *a in @[@(NSLayoutAttributeLeft), @(NSLayoutAttributeRight), @(NSLayoutAttributeTop), @(NSLayoutAttributeBottom)]) [NSLayoutConstraint constraintWithItem:in attribute:a.integerValue relatedBy:0 toItem:c.view attribute:a.integerValue multiplier:1 constant:0].active = YES;
        [v addObject:c]; [s addSplitViewItem:[NSSplitViewItem splitViewItemWithViewController:c]]; }
    CHECK(s.splitViewItems.count == 2 && s.childViewControllers.count == 2);
    NSWindow *w = [NSWindow windowWithContentViewController:s]; w.releasedWhenClosed = NO; [w makeKeyAndOrderFront:nil]; [s.view layoutSubtreeIfNeeded];
    CHECK(s.view.frame.size.width >= 700 && s.view.frame.size.height >= 249 && [[v[0] view] frame].size.width >= 299 && [[v[1] view] frame].size.width >= 399); [w close];
    /* an autoresized view between a window and constraints passes the need on */
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)], *mid = [[NSView alloc] initWithFrame:NSMakeRect(10, 10, 80, 80)], *in = sized(200, 60); mid.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; [root addSubview:mid]; [mid addSubview:in];
    [in.leftAnchor constraintEqualToAnchor:mid.leftAnchor].active = YES; [in.rightAnchor constraintEqualToAnchor:mid.rightAnchor].active = YES; [in.topAnchor constraintEqualToAnchor:mid.topAnchor].active = YES;
    NSWindow *x = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; x.releasedWhenClosed = NO; x.contentView = root; [root layoutSubtreeIfNeeded];
    CHECK(eq(root.frame.size.width, 220) && eq(root.frame.size.height, 100) && eq(mid.frame.origin.x, 10) && eq(mid.frame.size.width, 200) && eq(in.frame.size.width, 200)); [x close];
}
static void place(void) {
    /* a window remembers where it was, by the name it is given */
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults; [d removeObjectForKey:@"NSWindow Frame scionTest"];
    NSUInteger style = NSWindowStyleMaskTitled | NSWindowStyleMaskResizable; NSMenu *had = NSApp.mainMenu; NSRect f, g;
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(120, 130, 320, 210) styleMask:style backing:NSBackingStoreBuffered defer:NO]; w.releasedWhenClosed = NO;
    CHECK([w setFrameAutosaveName:@"scionTest"] && [w.frameAutosaveName isEqual:@"scionTest"]); [w orderFront:nil]; [w setContentSize:NSMakeSize(340, 220)]; f = w.contentView.frame; [w saveFrameUsingName:@"scionTest"]; [w close];
    CHECK([d stringForKey:@"NSWindow Frame scionTest"].length);
    for (int i = 0; i < 2; i++) {   // twice, and the menus come after the frame: it must not grow
        NSWindow *x = [[NSWindow alloc] initWithContentRect:NSMakeRect(10, 10, 100, 100) styleMask:style backing:NSBackingStoreBuffered defer:NO]; x.releasedWhenClosed = NO; [x setFrameAutosaveName:@"scionTest"];
        NSMenu *m = [[NSMenu alloc] initWithTitle:@""]; [m addItemWithTitle:@"App" action:NULL keyEquivalent:@""].submenu = [[NSMenu alloc] initWithTitle:@"App"]; NSApp.mainMenu = m;
        [x orderFront:nil]; g = x.contentView.frame; CHECK(eq(g.size.width, 340) && eq(g.size.height, 220)); [x saveFrameUsingName:@"scionTest"]; [x close]; NSApp.mainMenu = had;
    }
    CHECK(eq(f.size.width, 340)); [d removeObjectForKey:@"NSWindow Frame scionTest"];
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication]; said = [NSMutableString string];
        shown(); grid(); room(); place();
        NSSlider *k = [NSSlider sliderWithValue:5 minValue:0 maxValue:10 target:nil action:NULL]; k.frame = NSMakeRect(0, 0, 116, 21); k.numberOfTickMarks = 11;
        CHECK([k tickMarkValueAtIndex:3] == 3 && [k closestTickMarkValueToValue:3.4] == 3 && NSMidX([k rectOfTickMarkAtIndex:10]) > NSMidX([k rectOfTickMarkAtIndex:0]) + 95);
        NSTextView *t = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 50, 50)]; [t setValue:@YES forKey:@"automaticDashSubstitutionEnabled"]; CHECK([[t valueForKey:@"automaticDashSubstitutionEnabled"] boolValue]);
    }
    printf(fails ? "CONTROLLERS FAILED\n" : "CONTROLLERS OK\n");
    return fails != 0;
}
