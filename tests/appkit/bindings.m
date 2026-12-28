// Cocoa bindings: KVO along a key path, the controllers, tables and outlines that show them, and controls that store what is chosen.
#import <AppKit/AppKit.h>
#include <stdio.h>
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failed = 1; } } while (0)
static int failed;
@interface NSTreeNode : NSObject @property(readonly) id representedObject; @property(readonly) NSArray *childNodes; @property(readonly) NSIndexPath *indexPath; @property(readonly) BOOL leaf; @end
@interface NSTreeController : NSObjectController
@property(copy) NSString *childrenKeyPath; @property(readonly) id arrangedObjects; @property(readonly) NSArray *selectionIndexPaths; - (BOOL)setSelectionIndexPath:(NSIndexPath *)p;
@end
@interface NSArrayController (More) @property(copy) NSPredicate *filterPredicate; - (IBAction)selectNext:(id)s; @end
@interface NSObject (More) - (NSMutableArray *)mutableArrayValueForKey:(NSString *)k; - (void)remove:(id)s; @end
extern NSString *const NSContentBinding, *const NSNoSelectionPlaceholderBindingOption, *const NSMultipleValuesPlaceholderBindingOption;
@interface NSToolbarItem : NSObject - (instancetype)initWithItemIdentifier:(NSString *)i; @property(copy) NSString *label; @property(strong) NSImage *image; @property(strong) NSView *view; @property(assign) id target; @property SEL action; @property(getter=isEnabled) BOOL enabled; @end
@interface NSToolbar : NSObject - (instancetype)initWithIdentifier:(NSString *)i; @property(assign) id delegate; @property BOOL visible; @property(copy) NSString *selectedItemIdentifier; @property(readonly) NSArray *items; - (void)validateVisibleItems; @end
extern id const NSNoSelectionMarker, NSMultipleValuesMarker;

@interface Item : NSObject @property(copy) NSString *name; @property int size; @property(strong) NSMutableArray *kids; @property(strong) Item *friend_; @property(readonly) NSString *label; @end
@implementation Item
+ (NSSet *)keyPathsForValuesAffectingLabel { return [NSSet setWithObject:@"friend_.name"]; }
- (NSString *)label { return [NSString stringWithFormat:@"%@+%@", _name, _friend_.name]; }
- (NSUInteger)countOfParts { return 3; } - (id)objectInPartsAtIndex:(NSUInteger)i { return @(i * 10); }
@end
static Item *item(NSString *n, int s) { Item *i = [Item new]; i.name = n; i.size = s; i.kids = [NSMutableArray array]; return i; }

@interface Watch : NSObject @property int count; @property(strong) id last; @end
@implementation Watch
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x { _count++; _last = c[NSKeyValueChangeNewKey]; }
@end
@interface Model : NSObject @property(strong) NSMutableArray *items; @property BOOL on; @property(copy) NSString *title; @property(copy) NSString *kind; @property(strong) Item *root; @end
@implementation Model @end

static void click(NSWindow *w, NSView *v, NSPoint p) {
    NSPoint at = [v convertPoint:p toView:nil];
    for (int k = 0; k < 2; k++) [w sendEvent:[NSEvent mouseEventWithType:k ? NSEventTypeLeftMouseUp : NSEventTypeLeftMouseDown location:at modifierFlags:0 timestamp:0 windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]];
}
static void kvo(void) {
    Item *a = item(@"a", 1), *b = item(@"b", 2), *c = item(@"c", 3); a.friend_ = b; b.friend_ = c;
    Watch *w = [Watch new], *l = [Watch new];
    [a addObserver:w forKeyPath:@"friend_.friend_.name" options:NSKeyValueObservingOptionNew context:NULL];
    [a addObserver:l forKeyPath:@"label" options:NSKeyValueObservingOptionNew context:NULL];
    c.name = @"c2"; CHECK(w.count == 1 && [w.last isEqual:@"c2"]);
    b.name = @"b2"; CHECK(l.count == 1 && [l.last isEqual:@"a+b2"]);
    Item *d = item(@"d", 4); b.friend_ = d; CHECK(w.count == 2 && [w.last isEqual:@"d"]);
    c.name = @"gone"; CHECK(w.count == 2);          // no longer on the path
    d.name = @"d2"; CHECK(w.count == 3);
    [a removeObserver:w forKeyPath:@"friend_.friend_.name"]; [a removeObserver:l forKeyPath:@"label"];
    d.name = @"d3"; b.name = @"b3"; CHECK(w.count == 3 && l.count == 1);
    CHECK(([[a valueForKey:@"parts"] isEqual:@[@0, @10, @20]]));
}
static void arrays(Model *m) {
    m.items = [NSMutableArray arrayWithObjects:item(@"pear", 3), item(@"apple", 9), item(@"fig", 1), nil];
    NSArrayController *ac = [NSArrayController new];
    [ac bind:@"contentArray" toObject:m withKeyPath:@"items" options:nil];
    CHECK(((NSArray *)ac.arrangedObjects).count == 3 && ac.selectionIndex == 0);
    NSTextField *f = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)];
    [f bind:NSValueBinding toObject:ac withKeyPath:@"selection.name" options:@{NSNoSelectionPlaceholderBindingOption: @"none", NSMultipleValuesPlaceholderBindingOption: @"many"}];
    CHECK([f.stringValue isEqual:@"pear"]);
    ((Item *)m.items[0]).name = @"plum"; CHECK([f.stringValue isEqual:@"plum"]);

    /* a table bound by its columns: the rows, the order, the selection */
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    w.releasedWhenClosed = NO;
    NSScrollView *sv = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
    NSTableView *t = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
    for (NSString *k in @[@"name", @"size"]) { NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier:k]; c.title = k; [t addTableColumn:c]; [c bind:NSValueBinding toObject:ac withKeyPath:[@"arrangedObjects." stringByAppendingString:k] options:nil]; }
    sv.hasVerticalScroller = YES; sv.documentView = t; w.contentView = sv; [w orderFront:nil];
    CHECK(t.numberOfRows == 3 && t.selectedRow == 0);
    CHECK([[t preparedCellAtColumn:0 row:1].stringValue isEqual:@"apple"]);
    CHECK(t.headerView.window == w && sv.contentView.frame.size.height < 200);   // the header has its place above the rows
    click(w, t.headerView, NSMakePoint(20, 10));                                 // orders by name; what was selected still is
    CHECK([[t preparedCellAtColumn:0 row:0].stringValue isEqual:@"apple"] && t.selectedRow == 2);
    click(w, t.headerView, NSMakePoint(20, 10)); CHECK([[t preparedCellAtColumn:0 row:0].stringValue isEqual:@"plum"] && t.selectedRow == 0);
    click(w, t, NSMakePoint(20, NSMidY([t rectOfRow:1]))); CHECK(ac.selectionIndex == 1 && [f.stringValue isEqual:@"fig"]);
    ac.filterPredicate = [NSPredicate predicateWithFormat:@"size > 2"]; CHECK(t.numberOfRows == 2);
    ac.filterPredicate = nil;
    [ac addObject:item(@"kiwi", 5)]; CHECK(m.items.count == 4 && t.numberOfRows == 4 && [f.stringValue isEqual:@"kiwi"]);
    [ac setSelectionIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)]]; CHECK([f.stringValue isEqual:@"many"] && t.numberOfSelectedRows == 2);
    CHECK([[ac selection] valueForKey:@"name"] == NSMultipleValuesMarker);
    [(id)ac remove:nil]; CHECK(m.items.count == 2 && t.numberOfRows == 2);
    CHECK(sv.verticalScroller.isHidden);
    for (int i = 0; i < 30; i++) [ac addObject:item(@"x", i)];
    CHECK(!sv.verticalScroller.isHidden && sv.verticalScroller.knobProportion < 0.5);
    [w close];
}
/* a tree controller's nodes in an outline made of views; a click on a row's label selects the row */
@interface Rows : NSObject <NSOutlineViewDelegate> @property int told; @end
@implementation Rows
- (NSView *)outlineView:(NSOutlineView *)o viewForTableColumn:(NSTableColumn *)c item:(id)i {
    NSTableCellView *v = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 100, 17)]; NSTextField *f = [NSTextField labelWithString:@""]; f.frame = v.bounds; [v addSubview:f]; v.textField = f;
    [f bind:NSValueBinding toObject:v withKeyPath:@"objectValue.representedObject.name" options:nil]; return v;
}
- (void)outlineViewSelectionDidChange:(NSNotification *)n { _told++; }
@end
static void trees(Model *m) {
    Item *root = item(@"root", 0), *web = item(@"web", 0); [root.kids addObject:web]; m.root = root;
    NSTreeController *tc = [NSTreeController new]; tc.childrenKeyPath = @"kids";
    [tc bind:NSContentBinding toObject:m withKeyPath:@"root" options:nil];
    CHECK(((NSTreeNode *)tc.arrangedObjects).childNodes.count == 1);
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; w.releasedWhenClosed = NO;
    NSOutlineView *o = [[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)]; Rows *d = [Rows new];
    NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier:@"c"]; c.width = 280; [o addTableColumn:c]; o.outlineTableColumn = c; o.delegate = d; w.contentView = o; [w orderFront:nil];
    [o bind:NSContentBinding toObject:tc withKeyPath:@"arrangedObjects" options:nil];
    [o bind:@"selectionIndexPaths" toObject:tc withKeyPath:@"selectionIndexPaths" options:nil];
    CHECK(o.numberOfRows == 1 && o.selectedRow == 0);
    [o expandItem:[o itemAtRow:0]]; CHECK(o.numberOfRows == 2);
    NSTableCellView *v = [o viewAtColumn:0 row:1 makeIfNecessary:YES]; CHECK([v.textField.stringValue isEqual:@"web"]);
    click(w, v.textField, NSMakePoint(5, 5)); CHECK(o.selectedRow == 1 && d.told > 0 && [[tc.selectedObjects firstObject] name] == web.name);
    [[root mutableArrayValueForKey:@"kids"] addObject:item(@"mail", 0)]; CHECK(o.numberOfRows == 3 && o.selectedRow == 1);
    web.name = @"www"; v = [o viewAtColumn:0 row:1 makeIfNecessary:YES]; CHECK([v.textField.stringValue isEqual:@"www"]);
    click(w, o, NSMakePoint(NSMidX([o frameOfOutlineCellAtRow:0]), NSMidY([o rectOfRow:0]))); CHECK(o.numberOfRows == 1);
    [w close];
}
static void controls(Model *m) {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; w.releasedWhenClosed = NO;
    NSButton *b = [NSButton checkboxWithTitle:@"on" target:nil action:NULL]; b.frame = NSMakeRect(10, 10, 100, 20); [w.contentView addSubview:b]; [w orderFront:nil];
    [b bind:NSValueBinding toObject:m withKeyPath:@"on" options:nil];
    click(w, b, NSMakePoint(8, 10)); CHECK(m.on);
    NSButton *p = [NSButton checkboxWithTitle:@"pref" target:nil action:NULL]; p.frame = NSMakeRect(10, 40, 100, 20); [w.contentView addSubview:p];
    [p bind:NSValueBinding toObject:[NSUserDefaultsController sharedUserDefaultsController] withKeyPath:@"values.scionTestPref" options:nil];
    click(w, p, NSMakePoint(8, 10)); CHECK([[NSUserDefaults standardUserDefaults] boolForKey:@"scionTestPref"]);
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"scionTestPref"]; CHECK(p.state == NSControlStateValueOff);
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"scionTestPref"];
    NSPopUpButton *u = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(10, 70, 100, 22) pullsDown:NO]; m.kind = @"two";
    [u bind:NSContentBinding toObject:m withKeyPath:@"items" options:nil]; [u bind:@"contentValues" toObject:m withKeyPath:@"items.name" options:nil];
    CHECK(u.numberOfItems == (NSInteger)m.items.count && [u.itemTitles[0] isEqual:[m.items[0] name]]);
    [w close];
}
static void images(void) {
    for (NSString *n in @[@"NSActionTemplate", @"NSAddTemplate", @"NSLockLockedTemplate", @"NSFolder", @"NSStatusAvailable", @"NSUser", NSImageNameCaution, NSImageNameInfo]) if (![NSImage imageNamed:n].isValid) { printf("no %s\n", n.UTF8String); failed = 1; }
    CHECK([NSImage imageNamed:@"NSNoSuchImage"] == nil);
}
/* a compiled interface (NIBArchive): one object with a true and a false value */
static void nib(void) {
    NSMutableData *d = [NSMutableData dataWithBytes:"NIBArchive" length:10];
    uint32_t h[10] = {1, 9, 1, 50, 2, 53, 2, 60, 1, 64};
    [d appendBytes:h length:40]; [d appendBytes:"\x80\x80\x82" "\x82on" "\x83off" "\x80\x05\x81\x04" "\x89\x80NSObject" length:3 + 3 + 4 + 4 + 11];
    NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:d error:nil];
    CHECK(u && [u containsValueForKey:@"off"] && [u decodeBoolForKey:@"on"] && ![u decodeBoolForKey:@"off"]);
}
/* a toolbar: room above the content, which keeps its size and coordinates; clicks, a view's own target, validation */
@interface Bar : NSObject @property(copy) NSString *did; @property(strong) NSButton *own; @end
@implementation Bar
- (NSArray *)toolbarDefaultItemIdentifiers:(id)t { return @[@"add", @"NSToolbarFlexibleSpaceItem", @"off", @"own"]; }
- (NSArray *)toolbarSelectableItemIdentifiers:(id)t { return @[@"add"]; }
- (NSToolbarItem *)toolbar:(id)t itemForItemIdentifier:(NSString *)i willBeInsertedIntoToolbar:(BOOL)f {
    NSToolbarItem *x = [[NSToolbarItem alloc] initWithItemIdentifier:i]; x.label = i;
    if ([i isEqual:@"own"]) { _own = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 60, 22)]; x.view = _own; } else x.image = [NSImage imageNamed:@"NSAddTemplate"];
    x.target = self; x.action = @selector(go:); return x;
}
- (BOOL)validateToolbarItem:(NSToolbarItem *)i { return ![i.label isEqual:@"off"]; }
- (void)go:(id)s { self.did = [s isKindOfClass:[NSToolbarItem class]] ? [s label] : @"button"; }
@end
static void toolbar(void) {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; w.releasedWhenClosed = NO; [w orderFront:nil];
    NSRect was = w.frame; NSToolbar *t = [[NSToolbar alloc] initWithIdentifier:@"t"]; Bar *b = [Bar new]; t.delegate = b; [w performSelector:@selector(setToolbar:) withObject:t];
    CHECK(NSEqualSizes(w.contentView.frame.size, NSMakeSize(400, 200)) && w.frame.size.height > was.size.height + 30 && fabs(NSMaxY(w.frame) - NSMaxY(was)) < 1.5);
    CHECK(t.items.count == 4 && b.own.window == w && b.own.target == b && b.own.action == @selector(go:));
    [t validateVisibleItems]; CHECK([t.items[0] isEnabled] && ![t.items[2] isEnabled]);
    NSView *root = w.contentView.superview;
    click(w, root, NSMakePoint(20, root.frame.size.height - 20)); CHECK([b.did isEqual:@"add"] && [t.selectedItemIdentifier isEqual:@"add"]);
    click(w, b.own, NSMakePoint(5, 5)); CHECK([b.did isEqual:@"button"]);
    NSView *gone = w.contentView; w.contentView = [NSView new]; CHECK(!gone.superview && !gone.window && w.contentView.superview == root && root.subviews.count == 2);
    t.visible = NO; CHECK(NSEqualRects(w.frame, was) && w.contentView.superview == nil);
    [w close];
}
static void layout(Model *m) {
    NSView *a = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)], *b = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)], *x = [NSView new], *y = [NSView new];
    [a addSubview:x]; [b addSubview:y];
    for (NSLayoutConstraint *c in [NSLayoutConstraint constraintsWithVisualFormat:@"H:|[ y ]|" options:0 metrics:nil views:@{@"x": x, @"y": y}]) CHECK(c.firstItem != a && c.secondItem != a);
    /* a document held to the clip view stays where it is when it is laid out again */
    NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)]; NSView *d = [NSView new]; d.translatesAutoresizingMaskIntoConstraints = NO; s.documentView = d;
    [NSLayoutConstraint activateConstraints:@[[d.leadingAnchor constraintEqualToAnchor:s.contentView.leadingAnchor constant:5], [d.topAnchor constraintEqualToAnchor:s.contentView.topAnchor], [d.widthAnchor constraintEqualToConstant:300], [d.heightAnchor constraintEqualToConstant:300]]];
    for (int i = 0; i < 4; i++) { d.needsLayout = YES; [s layoutSubtreeIfNeeded]; }
    CHECK(d.frame.origin.x == 5 && d.frame.size.width == 300);
    NSTabView *t = [[NSTabView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)]; for (int i = 0; i < 3; i++) { NSTabViewItem *p = [[NSTabViewItem alloc] initWithIdentifier:@(i)]; p.view = [NSView new]; [t addTabViewItem:p]; }
    Item *page = item(@"page", 2); [t bind:@"selectedIndex" toObject:page withKeyPath:@"size" options:nil];
    CHECK([t indexOfTabViewItem:t.selectedTabViewItem] == 2); page.size = 1; CHECK([t indexOfTabViewItem:t.selectedTabViewItem] == 1); [t selectTabViewItemAtIndex:0]; CHECK(page.size == 0);
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        Model *m = [Model new];
        kvo(); images(); nib(); arrays(m); trees(m); controls(m); toolbar(); layout(m);
        puts(failed ? "BINDINGS FAILED" : "BINDINGS OK");
    }
    return failed;
}
