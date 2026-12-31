/* What editors and terminals (TextMate, iTerm2) build on: tab views, split views, where each glyph is, key paths with operators,
 * decimals, a window's undo; and what happens with a class or a message that scion lacks. */
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#import <objc/message.h>
static int bad;
#define CHECK(x, ...) do { if (!(x)) { printf("FAIL line %d: %s\n", __LINE__, #x); bad++; } } while (0)
@interface NSTabView (Calls) - (void)selectNextTabViewItem:(id)s; - (void)selectFirstTabViewItem:(id)s; @end
@interface NSLayoutManager (Calls)
- (NSRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r; - (NSUInteger)characterIndexForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c fractionOfDistanceBetweenInsertionPoints:(CGFloat *)f;
- (NSPoint)locationForGlyphAtIndex:(NSUInteger)g; - (NSRect)extraLineFragmentRect;
@end
@interface NSDecimalNumber (Calls) - (NSDecimalNumber *)decimalNumberByMultiplyingBy:(NSDecimalNumber *)o; - (NSDecimalNumber *)decimalNumberBySubtracting:(NSDecimalNumber *)o; @end
@interface NSResponder (Calls) - (NSUndoManager *)undoManager; @end
@interface NSSplitView (Calls) - (void)setDividerStyle:(NSInteger)s; - (void)setDelegate:(id)d; - (void)adjustSubviews; - (void)setPosition:(CGFloat)p ofDividerAtIndex:(NSInteger)i; @end

@interface Tabs : NSObject { @public NSMutableString *log; BOOL no; } @end
@implementation Tabs
- (instancetype)init { if ((self = [super init])) log = [NSMutableString string]; return self; }
- (BOOL)tabView:(NSTabView *)t shouldSelectTabViewItem:(NSTabViewItem *)i { return !no; }
- (void)tabView:(NSTabView *)t didSelectTabViewItem:(NSTabViewItem *)i { [log appendFormat:@"%@,", i.identifier]; }
- (void)tabViewDidChangeNumberOfTabViewItems:(NSTabView *)t { [log appendFormat:@"#%ld,", (long)t.numberOfTabViewItems]; }
@end
@interface Quiet : NSView @end   /* takes no keys unless its program gives it the focus itself, as iTerm2's terminal */
@implementation Quiet - (BOOL)acceptsFirstResponder { return NO; } @end
@interface Panes : NSObject @end
@implementation Panes - (CGFloat)splitView:(NSSplitView *)s constrainMinCoordinate:(CGFloat)p ofSubviewAt:(NSInteger)i { return 50; } @end

@interface NSView (Later) - (NSInteger)aCallOfLaterVersions; @end
@interface Asks : NSView @end   /* its own of a call that scion's class lacks, and that asks super */
@implementation Asks - (NSInteger)aCallOfLaterVersions { return [super aCallOfLaterVersions] + 7; } @end

typedef struct { int64_t value; int32_t scale; uint32_t flags; int64_t epoch; } Time; typedef struct { Time start, duration; } Range;   /* CMTime, CMTimeRange */
Time CMTimeMake(int64_t, int32_t), CMTimeAdd(Time, Time), CMTimeSubtract(Time, Time), CMTimeConvertScale(Time, int32_t, uint32_t), CMTimeMakeWithSeconds(double, int32_t), CMTimeRangeGetEnd(Range); double CMTimeGetSeconds(Time); int32_t CMTimeCompare(Time, Time); Range CMTimeRangeGetIntersection(Range, Range);
extern const Time kCMTimePositiveInfinity, kCMTimeInvalid;
@interface NSSplitViewItem : NSObject + (instancetype)inspectorWithViewController:(NSViewController *)c; + (instancetype)splitViewItemWithViewController:(NSViewController *)c; @property (getter=isCollapsed) BOOL collapsed; @end
@interface NSSplitViewController : NSViewController - (void)addSplitViewItem:(NSSplitViewItem *)i; - (void)toggleInspector:(id)s; - (void)toggleSidebar:(id)s; @end
@interface NSTabViewController : NSViewController @property (retain) NSTabView *tabView; @property NSInteger selectedTabViewItemIndex; - (void)addTabViewItem:(NSTabViewItem *)i; @end
@interface OwnTabs : NSTabView @end @implementation OwnTabs - (NSRect)contentRect { NSRect b = self.bounds; b.origin.y += 40; b.size.height -= 40; return b; } @end
static NSViewController *page(void) { NSViewController *c = [[NSViewController alloc] init]; c.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)]; return c; }

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    /* tabs without tabs of their own: the item's view is all of it */
    NSTabView *t = [[NSTabView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)]; Tabs *d = [[Tabs alloc] init]; t.tabViewType = 6; t.delegate = d; [w.contentView addSubview:t];
    for (NSString *n in @[@"a", @"b", @"c"]) { NSTabViewItem *i = [[NSTabViewItem alloc] initWithIdentifier:n]; i.view = [[NSView alloc] initWithFrame:NSZeroRect]; [t addTabViewItem:i]; }
    CHECK([d->log isEqualToString:@"a,#1,#2,#3,"]); CHECK(NSEqualRects([t tabViewItemAtIndex:0].view.frame, t.bounds));
    [t selectNextTabViewItem:nil]; CHECK([t.selectedTabViewItem.identifier isEqual:@"b"] && t.subviews.count == 1 && t.subviews[0] == [t tabViewItemAtIndex:1].view);
    d->no = YES; [t selectFirstTabViewItem:nil]; CHECK([t.selectedTabViewItem.identifier isEqual:@"b"]); d->no = NO;
    [t removeTabViewItem:t.selectedTabViewItem]; CHECK(t.numberOfTabViewItems == 2 && [t.selectedTabViewItem.identifier isEqual:@"c"] && [t indexOfTabViewItemWithIdentifier:@"b"] == NSNotFound);
    t.tabViewType = 0; CHECK(NSHeight(t.contentRect) < 300 && NSEqualRects(t.selectedTabViewItem.view.frame, t.contentRect));

    /* two panes side by side: the divider moves, and not past its limit */
    NSSplitView *s = [[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 201, 100)]; s.vertical = YES; [s setDividerStyle:2]; Panes *p = [[Panes alloc] init]; [s setDelegate:p];
    NSView *l = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)], *r = [[NSView alloc] initWithFrame:NSMakeRect(101, 0, 100, 100)]; [s addSubview:l]; [s addSubview:r]; [s adjustSubviews];
    CHECK(NSWidth(l.frame) == 100 && NSWidth(r.frame) == 100 && NSHeight(r.frame) == 100);
    [s setPosition:150 ofDividerAtIndex:0]; CHECK(NSWidth(l.frame) == 150 && NSMinX(r.frame) == 151 && NSWidth(r.frame) == 50); [s setPosition:10 ofDividerAtIndex:0]; CHECK(NSWidth(l.frame) == 50);

    /* a document window's: an inspector of 270 points, opened by the toolbar's button; and pages in a tab view of the program's own kind */
    NSSplitViewController *sc = [[NSSplitViewController alloc] init]; NSSplitViewItem *in = [NSSplitViewItem inspectorWithViewController:page()]; NSViewController *mainPage = page();
    [sc addSplitViewItem:[NSSplitViewItem splitViewItemWithViewController:mainPage]]; [sc addSplitViewItem:in]; in.collapsed = YES; sc.view.frame = NSMakeRect(0, 0, 800, 200); [sc.view layoutSubtreeIfNeeded]; CHECK(NSWidth(mainPage.view.frame) == 800);
    CHECK([sc respondsToSelector:@selector(toggleInspector:)] && ![sc respondsToSelector:@selector(toggleSidebar:)]); [sc toggleInspector:nil]; [sc.view layoutSubtreeIfNeeded]; CHECK(!in.collapsed && NSWidth(mainPage.view.frame) == 529);
    NSTabViewController *tc = [[NSTabViewController alloc] init]; tc.tabView = [[OwnTabs alloc] initWithFrame:NSZeroRect]; NSViewController *one = page(), *twoPage = page(); [tc addTabViewItem:[NSTabViewItem tabViewItemWithViewController:one]]; [tc addTabViewItem:[NSTabViewItem tabViewItemWithViewController:twoPage]];
    tc.view.frame = NSMakeRect(0, 0, 300, 200); tc.selectedTabViewItemIndex = 1; CHECK(tc.selectedTabViewItemIndex == 1 && twoPage.view.superview == tc.tabView && !one.view.superview && NSEqualRects(twoPage.view.frame, NSMakeRect(0, 40, 300, 160)));
    CHECK(tc.view.safeAreaLayoutGuide == tc.view.safeAreaLayoutGuide);   /* constraints do not keep it */

    /* times of Core Media: sums on a scale that holds both, rounding, ranges */
    Time a30 = CMTimeMake(1, 30), at = CMTimeAdd(a30, CMTimeMake(1, 25)); CHECK(at.value == 11 && at.scale == 150); CHECK(CMTimeConvertScale(CMTimeMake(3, 2), 1, 1).value == 2 && CMTimeConvertScale(CMTimeMake(-3, 2), 1, 2).value == -1 && CMTimeConvertScale(CMTimeMake(1, 3), 600, 1).value == 200);
    CHECK(CMTimeGetSeconds(CMTimeMakeWithSeconds(1.5, 600)) == 1.5 && CMTimeCompare(a30, CMTimeMake(2, 60)) == 0 && CMTimeCompare(a30, kCMTimePositiveInfinity) < 0 && !(CMTimeAdd(a30, kCMTimeInvalid).flags & 1));
    Range both = CMTimeRangeGetIntersection((Range){CMTimeMake(0, 1), CMTimeMake(5, 1)}, (Range){CMTimeMake(3, 1), CMTimeMake(9, 1)}); CHECK(both.start.value == 3 && both.duration.value == 2 && CMTimeRangeGetEnd(both).value == 5);
    /* a program of macOS, wherever this runs; the text of the clipboard under its older name; a menu's font */
    NSTask *sw = [[NSTask alloc] init]; sw.launchPath = @"/usr/bin/sw_vers"; sw.arguments = @[@"-productName"]; NSPipe *pipe = [NSPipe pipe]; sw.standardOutput = pipe; [sw launch];
    CHECK([[[NSString alloc] initWithData:[pipe.fileHandleForReading readDataToEndOfFile] encoding:4] hasPrefix:@"macOS"]);
    NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName]; [pb clearContents]; [pb setString:@"copied" forType:NSPasteboardTypeString]; CHECK([pb.types containsObject:@"NSStringPboardType"] && [[pb stringForType:@"NSStringPboardType"] isEqual:@"copied"] && [pb.pasteboardItems.firstObject types].count == 1);
    CHECK([[NSMenu alloc] initWithTitle:@""].font.pointSize > 0); NSMutableDictionary *kept = [[NSMutableDictionary alloc] initWithObjects:@[@1, @2] forKeys:@[@"a", @"b"]]; CHECK([kept[@"b"] intValue] == 2);

    /* the focus, given to a view that does not ask for it; a window's undo */
    Quiet *q = [[Quiet alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)]; [w.contentView addSubview:q]; CHECK([w makeFirstResponder:q] && w.firstResponder == q);
    CHECK(w.undoManager && w.undoManager == w.undoManager && q.undoManager == w.undoManager);

    /* three lines of text: which one a glyph is in, and which glyph a point is on */
    NSTextStorage *ts = [[NSTextStorage alloc] initWithString:@"one\ntwo\nthree" attributes:@{NSFontAttributeName: [NSFont userFixedPitchFontOfSize:12]}]; NSLayoutManager *lm = [[NSLayoutManager alloc] init];
    NSTextContainer *c = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(500, 1000)]; [ts addLayoutManager:lm]; [lm addTextContainer:c]; NSRange line; NSRect f = [lm lineFragmentRectForGlyphAtIndex:5 effectiveRange:&line];
    CHECK(NSEqualRanges(line, NSMakeRange(4, 4)) && NSMinY(f) > 0); NSRect two = [lm boundingRectForGlyphRange:NSMakeRange(5, 1) inTextContainer:c];
    CHECK(NSWidth(two) > 3 && NSWidth(two) < 12 && NSMinY(two) == NSMinY(f)); CHECK([lm characterIndexForPoint:NSMakePoint(NSMidX(two), NSMidY(two)) inTextContainer:c fractionOfDistanceBetweenInsertionPoints:NULL] == 5);

    NSArray *a = @[@{@"n": @"x", @"v": @3}, @{@"n": @"y", @"v": @1.5}, @{@"n": @"x", @"v": @0.1}];
    CHECK([[a valueForKeyPath:@"@sum.v"] doubleValue] == 4.6 && [[a valueForKeyPath:@"@max.v"] intValue] == 3 && [[a valueForKeyPath:@"@min.v"] doubleValue] == 0.1 && [[a valueForKeyPath:@"@count"] intValue] == 3);
    CHECK([[a valueForKeyPath:@"@distinctUnionOfObjects.n"] count] == 2 && [[a valueForKeyPath:@"@unionOfObjects.n"] count] == 3);
    NSDecimalNumber *x = [NSDecimalNumber decimalNumberWithString:@"1.1"]; CHECK([[x decimalNumberByMultiplyingBy:x].stringValue isEqual:@"1.21"]); CHECK(isnan([NSDecimalNumber decimalNumberWithString:nil].doubleValue));
    CHECK([[NSJSONSerialization JSONObjectWithData:[@"{\"a\": [1, 2,],}" dataUsingEncoding:4] options:0 error:NULL][@"a"] count] == 2);   /* as Apple's: iTerm2 has files with such commas */
    CHECK([[NSMenuItem separatorItem] conformsToProtocol:@protocol(NSValidatedUserInterfaceItem)]);
    CHECK([@1 conformsToProtocol:@protocol(NSObject)] && [NSView conformsToProtocol:@protocol(NSObject)]);

    /* a message that scion's class lacks gives nil and goes on; one that the program's own class lacks is its mistake */
    CHECK(((id (*)(id, SEL))objc_msgSend)(w, sel_registerName("aCallThatNoWindowHas")) == nil);
    CHECK([[[Asks alloc] init] aCallOfLaterVersions] == 7);
    @try { ((void (*)(id, SEL))objc_msgSend)(d, sel_registerName("aCallThatNobodyHas")); CHECK(0); } @catch (NSException *e) { CHECK([e.name isEqual:NSInvalidArgumentException]); }
    puts(bad ? "EDITORS FAIL" : "EDITORS OK"); return bad != 0;
} }
