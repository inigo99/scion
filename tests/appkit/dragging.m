/* Drags inside an app: a view's own things to another window, rows of a table moved (one, several, between two rows or on one), items of an
 * outline into others, the items of a collection, Escape, and what the clipboard gives back of an app's own classes. Prints "DRAGS OK". ARC. */
#import <Cocoa/Cocoa.h>
#include <stdio.h>
static int g_line;
#define CHECK(x) do { if (!(x)) { printf("FAIL line %d (from %d): %s\n", __LINE__, g_line, #x); exit(1); } } while (0)
@interface NSObject (New) - (id)initWithPasteboardWriter:(id)w; - (void)setDraggingFrame:(NSRect)r contents:(id)c; - (id)beginDraggingSessionWithItems:(NSArray *)i event:(NSEvent *)e source:(id)s; - (NSPasteboard *)draggingPasteboard;
- (void)registerClass:(Class)c forItemWithIdentifier:(NSString *)i; - (void)setCollectionViewLayout:(id)l; - (void)setItemSize:(NSSize)s; - (id)makeItemWithIdentifier:(NSString *)i forIndexPath:(NSIndexPath *)p; - (void)setDataSource:(id)d; - (void)setDelegate:(id)d; - (void)setSelectable:(BOOL)b;
- (NSInteger)item; - (void)insertObjects:(NSArray *)o atIndexes:(NSIndexSet *)i; @end
#define TYPE @"scion.test.row"

/* a class of the app's own on the pasteboard */
@interface Card : NSObject @property(copy) NSString *name; @end
@implementation Card
- (NSArray *)writableTypesForPasteboard:(NSPasteboard *)p { return @[@"scion.test.card", NSPasteboardTypeString]; }
- (id)pasteboardPropertyListForType:(NSString *)t { return [t isEqual:NSPasteboardTypeString] ? (id)_name : @{@"name": _name}; }
+ (NSArray *)readableTypesForPasteboard:(NSPasteboard *)p { return @[@"scion.test.card"]; }
+ (NSUInteger)readingOptionsForType:(NSString *)t pasteboard:(NSPasteboard *)p { return 2; }
- (id)initWithPasteboardPropertyList:(id)l ofType:(NSString *)t { self = [super init]; _name = [l[@"name"] copy]; return self; }
@end

@interface Box : NSView @property NSMutableArray *log; @property BOOL gives; @property int drags; @property NSDragOperation ended; @end
@implementation Box
- (NSDragOperation)draggingSession:(id)s sourceOperationMaskForDraggingContext:(NSInteger)c { return c == 1 ? NSDragOperationCopy | NSDragOperationMove : NSDragOperationNone; }
- (void)draggingSession:(id)s willBeginAtPoint:(NSPoint)p { [_log addObject:@"begin"]; }
- (void)draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o { _ended = o; [_log addObject:@"end"]; }
- (void)mouseDown:(NSEvent *)e {}
- (void)mouseDragged:(NSEvent *)e {
    if (!_gives) return;
    Card *c = [Card new]; c.name = @"ace"; Card *k = [Card new]; k.name = @"king"; NSMutableArray *a = [NSMutableArray array];
    for (Card *x in @[c, k]) { id i = [[NSClassFromString(@"NSDraggingItem") alloc] initWithPasteboardWriter:x]; [i setDraggingFrame:NSMakeRect(0, 0, 20, 20) contents:[NSImage imageNamed:@"NSActionTemplate"]]; [a addObject:i]; }
    id s = [(id)self beginDraggingSessionWithItems:a event:e source:self]; CHECK(s); CHECK(![(id)self beginDraggingSessionWithItems:a event:e source:self]); [_log addObject:@"asked"]; _drags++;
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)i { [_log addObject:@"in"]; return NSDragOperationMove; }
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)i { return NSDragOperationMove; }
- (void)draggingExited:(id<NSDraggingInfo>)i { [_log addObject:@"out"]; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)i {
    NSArray *c = [i.draggingPasteboard readObjectsForClasses:@[[Card class], [NSString class]] options:nil];
    CHECK(c.count == 2 && [[c[1] name] isEqual:@"king"] && i.draggingSource != self); NSPoint p = [self convertPoint:i.draggingLocation fromView:nil]; CHECK(p.x == 30 && p.y == 25);
    [_log addObject:@"drop"]; return YES;
}
@end

static NSEvent *mouse(NSWindow *w, NSEventType t, NSPoint p, NSEventModifierFlags f) { return [NSEvent mouseEventWithType:t location:p modifierFlags:f timestamp:0 windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]; }
/* the button goes down at one point, moves and goes up at another */
static void drag_keys(NSWindow *w, NSPoint a, NSPoint b, BOOL escape) {
    NSEvent *first = mouse(w, NSEventTypeLeftMouseDragged, NSMakePoint(a.x + 5, a.y + 5), 0);
    [NSApp postEvent:mouse(w, NSEventTypeLeftMouseDragged, b, 0) atStart:NO];
    if (escape) [NSApp postEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:b modifierFlags:0 timestamp:0 windowNumber:w.windowNumber context:nil characters:@"\033" charactersIgnoringModifiers:@"\033" isARepeat:NO keyCode:53] atStart:NO];
    else [NSApp postEvent:mouse(w, NSEventTypeLeftMouseUp, b, 0) atStart:NO];
    [w sendEvent:mouse(w, NSEventTypeLeftMouseDown, a, 0)]; [w sendEvent:first];
}
#define drag(w, a, b) (g_line = __LINE__, drag_keys(w, a, b, NO))

@interface Rows : NSObject <NSTableViewDataSource, NSTableViewDelegate> @property NSMutableArray *names; @property BOOL onRows, views, older; @property NSString *ended, *last; @end
@implementation Rows
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return (NSInteger)_names.count; }
- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)c row:(NSInteger)r { return _names[r]; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)r { NSTextField *f = [NSTextField labelWithString:_names[r]]; return f; }
- (BOOL)respondsToSelector:(SEL)s { if (s == @selector(tableView:viewForTableColumn:row:)) return _views; if (s == @selector(tableView:pasteboardWriterForRow:)) return !_older; return [super respondsToSelector:s]; }
- (id)tableView:(NSTableView *)t pasteboardWriterForRow:(NSInteger)r { NSPasteboardItem *i = [NSPasteboardItem new]; [i setString:[NSString stringWithFormat:@"%ld", (long)r] forType:TYPE]; return i; }
- (BOOL)tableView:(NSTableView *)t writeRowsWithIndexes:(NSIndexSet *)i toPasteboard:(NSPasteboard *)p { [p declareTypes:@[TYPE] owner:self]; [p setString:[NSString stringWithFormat:@"%lu", (unsigned long)i.firstIndex] forType:TYPE]; return YES; }
- (void)tableView:(NSTableView *)t draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o { _ended = [NSString stringWithFormat:@"%lu", (unsigned long)o]; }
- (NSDragOperation)tableView:(NSTableView *)t validateDrop:(id<NSDraggingInfo>)i proposedRow:(NSInteger)r proposedDropOperation:(NSTableViewDropOperation)o { return _onRows == (o == NSTableViewDropOn) ? NSDragOperationMove : NSDragOperationNone; }
- (BOOL)tableView:(NSTableView *)t acceptDrop:(id<NSDraggingInfo>)i row:(NSInteger)r dropOperation:(NSTableViewDropOperation)o {
    NSMutableArray *moved = [NSMutableArray array]; NSMutableIndexSet *from = [NSMutableIndexSet indexSet];
    for (NSPasteboardItem *x in i.draggingPasteboard.pasteboardItems) { NSInteger k = [x stringForType:TYPE].integerValue; [moved addObject:_names[k]]; [from addIndex:(NSUInteger)k]; }
    CHECK(i.draggingSource == t); _last = [NSString stringWithFormat:@"%@ %@ %ld", [moved componentsJoinedByString:@"+"], o == NSTableViewDropOn ? @"on" : @"above", (long)r];
    if (o == NSTableViewDropOn) return YES;
    r -= (NSInteger)[from countOfIndexesInRange:NSMakeRange(0, (NSUInteger)r)]; [_names removeObjectsAtIndexes:from]; [_names insertObjects:moved atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange((NSUInteger)r, moved.count)]]; [t reloadData]; return YES;
}
@end
@interface Tree : NSObject <NSOutlineViewDataSource, NSOutlineViewDelegate> @property NSDictionary *kids; @property NSString *last; @end
@implementation Tree
- (NSInteger)outlineView:(NSOutlineView *)o numberOfChildrenOfItem:(id)i { return (NSInteger)[_kids[i ?: @""] count]; }
- (id)outlineView:(NSOutlineView *)o child:(NSInteger)n ofItem:(id)i { return _kids[i ?: @""][n]; }
- (BOOL)outlineView:(NSOutlineView *)o isItemExpandable:(id)i { return [_kids[i] count] > 0; }
- (id)outlineView:(NSOutlineView *)o objectValueForTableColumn:(NSTableColumn *)c byItem:(id)i { return i; }
- (id)outlineView:(NSOutlineView *)o pasteboardWriterForItem:(id)i { return i; }
- (NSDragOperation)outlineView:(NSOutlineView *)o validateDrop:(id<NSDraggingInfo>)d proposedItem:(id)i proposedChildIndex:(NSInteger)n { return NSDragOperationMove; }
- (BOOL)outlineView:(NSOutlineView *)o acceptDrop:(id<NSDraggingInfo>)d item:(id)i childIndex:(NSInteger)n { _last = [NSString stringWithFormat:@"%@ > %@ %ld", [d.draggingPasteboard stringForType:NSPasteboardTypeString], i, (long)n]; return YES; }
@end
@interface Grid : NSObject @property NSString *last; @end
@implementation Grid
- (NSInteger)collectionView:(id)c numberOfItemsInSection:(NSInteger)s { return 4; }
- (id)collectionView:(id)c itemForRepresentedObjectAtIndexPath:(NSIndexPath *)p { id i = [c makeItemWithIdentifier:@"i" forIndexPath:p]; [i setView:[NSView new]]; return i; }
- (id)collectionView:(id)c pasteboardWriterForItemAtIndexPath:(NSIndexPath *)p { return [NSString stringWithFormat:@"n%ld", (long)p.item]; }
- (NSDragOperation)collectionView:(id)c validateDrop:(id)d proposedIndexPath:(NSIndexPath *__autoreleasing *)p dropOperation:(NSInteger *)o { return NSDragOperationMove; }
- (BOOL)collectionView:(id)c acceptDrop:(id)d indexPath:(NSIndexPath *)p dropOperation:(NSInteger)o { _last = [NSString stringWithFormat:@"%@ %ld %ld", [[d draggingPasteboard] stringForType:NSPasteboardTypeString], (long)p.item, (long)o]; return YES; }
@end

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp finishLaunching];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(40, 100, 300, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO], *o = [[NSWindow alloc] initWithContentRect:NSMakeRect(400, 100, 200, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    w.releasedWhenClosed = o.releasedWhenClosed = NO; [w orderFront:nil]; [o orderFront:nil];
    /* a view to a view of another window */
    NSMutableArray *log = [NSMutableArray array]; Box *a = [[Box alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)], *b = [[Box alloc] initWithFrame:NSMakeRect(50, 50, 100, 100)]; a.log = b.log = log; a.gives = YES;
    [b registerForDraggedTypes:@[@"scion.test.card"]]; [w.contentView addSubview:a]; [o.contentView addSubview:b];
    NSPoint to = [w convertPointFromScreen:[o convertPointToScreen:NSMakePoint(80, 75)]];
    drag(w, NSMakePoint(10, 10), to);
    CHECK([log isEqual:(@[@"asked", @"begin", @"in", @"drop", @"end"])]); CHECK(a.ended == NSDragOperationMove);
    [log removeAllObjects]; drag(w, NSMakePoint(10, 10), NSMakePoint(200, 200)); CHECK([log isEqual:(@[@"asked", @"begin", @"end"])] && a.ended == NSDragOperationNone);
    [log removeAllObjects]; drag_keys(w, NSMakePoint(10, 10), to, YES); CHECK([log isEqual:(@[@"asked", @"begin", @"in", @"out", @"end"])] && a.ended == NSDragOperationNone);
    CHECK(a.drags == 3); [a removeFromSuperview];
    /* the clipboard has the app's classes too */
    NSPasteboard *g = [NSPasteboard pasteboardWithName:@"mine"]; Card *c = [Card new]; c.name = @"ten"; [g clearContents];
    CHECK(([g writeObjects:(id)@[c, [NSURL fileURLWithPath:@"/tmp/x y"]]])); CHECK([g canReadObjectForClasses:@[[Card class]] options:nil] && ![g canReadObjectForClasses:@[[NSImage class]] options:nil]);
    CHECK([[g stringForType:NSPasteboardTypeString] isEqual:@"ten"] && [[g readObjectsForClasses:@[[NSURL class]] options:nil] isEqual:@[[NSURL fileURLWithPath:@"/tmp/x y"]]] && [[g propertyListForType:@"NSFilenamesPboardType"] isEqual:@[@"/tmp/x y"]]);
    /* rows */
    for (int views = 0; views < 2; views++) {
        Rows *d = [Rows new]; d.names = [@[@"a", @"b", @"c", @"d", @"e"] mutableCopy]; d.views = views;
        NSTableView *t = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)]; NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"c"]; col.width = 190; [t addTableColumn:col];
        t.allowsMultipleSelection = YES; t.rowHeight = 20; t.dataSource = d; t.delegate = d; [t registerForDraggedTypes:@[TYPE]]; [w.contentView addSubview:t]; [t reloadData]; [w displayIfNeeded];
        NSPoint (^at)(NSInteger, double) = ^(NSInteger r, double f) { NSRect rr = [t rectOfRow:r]; return [t convertPoint:NSMakePoint(50, rr.origin.y + rr.size.height * f) toView:nil]; };
        drag(w, at(0, .5), at(2, .9)); CHECK([d.last isEqual:@"a above 3"]); CHECK([[d.names componentsJoinedByString:@""] isEqual:@"bcade"] && d.ended.integerValue == NSDragOperationMove);
        [t selectRowIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)] byExtendingSelection:NO];
        drag(w, at(1, .5), at(4, .6)); CHECK([d.last isEqual:@"b+c above 5"]); CHECK([[d.names componentsJoinedByString:@""] isEqual:@"adebc"]);
        d.onRows = YES; d.older = YES; [t deselectAll:nil]; drag(w, at(3, .5), at(0, .5)); CHECK([d.last isEqual:@"b on 0"]);
        /* a click on one of several that are chosen: it alone, when the button goes up */
        [t selectRowIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)] byExtendingSelection:NO]; [w sendEvent:mouse(w, NSEventTypeLeftMouseDown, at(1, .5), 0)]; CHECK(t.numberOfSelectedRows == 3);
        [w sendEvent:mouse(w, NSEventTypeLeftMouseUp, at(1, .5), 0)]; CHECK(t.numberOfSelectedRows == 1 && t.selectedRow == 1);
        [t removeFromSuperview];
    }
    /* an outline: on an item, among its children, after the last */
    Tree *d = [Tree new]; d.kids = @{@"": @[@"one", @"two"], @"one": @[@"x", @"y"]}; NSOutlineView *v = [[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)]; NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"c"]; col.width = 190; [v addTableColumn:col]; v.outlineTableColumn = col;
    v.rowHeight = 20; v.dataSource = d; v.delegate = d; [v registerForDraggedTypes:@[NSPasteboardTypeString]]; [w.contentView addSubview:v]; [v reloadData]; [v expandItem:d.kids[@""][0]]; CHECK(v.numberOfRows == 4);
    NSPoint (^at)(NSInteger, double) = ^(NSInteger r, double f) { NSRect rr = [v rectOfRow:r]; return [v convertPoint:NSMakePoint(80, rr.origin.y + rr.size.height * f) toView:nil]; };
    drag(w, at(3, .5), at(0, .5)); CHECK([d.last isEqual:@"two > one -1"]); drag(w, at(3, .5), at(0, .9)); CHECK([d.last isEqual:@"two > one 0"]);
    drag(w, at(3, .5), at(2, .1)); CHECK([d.last isEqual:@"two > one 1"]); drag(w, at(1, .5), at(3, .9)); CHECK([d.last isEqual:@"x > (null) 2"]); [v removeFromSuperview];
    /* a collection */
    Grid *q = [Grid new]; id cv = [[NSClassFromString(@"NSCollectionView") alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)], l = [NSClassFromString(@"NSCollectionViewFlowLayout") new]; [l setItemSize:NSMakeSize(40, 40)]; [cv setCollectionViewLayout:l]; [cv registerClass:NSClassFromString(@"NSCollectionViewItem") forItemWithIdentifier:@"i"];
    [cv setDataSource:q]; [cv setDelegate:q]; [cv setSelectable:YES]; [cv registerForDraggedTypes:@[NSPasteboardTypeString]]; [w.contentView addSubview:cv]; [cv layoutSubtreeIfNeeded];
    NSPoint (^in)(NSInteger, double) = ^(NSInteger i, double f) { NSRect r = [[cv subviews][i] frame]; return [(NSView *)cv convertPoint:NSMakePoint(r.origin.x + r.size.width * f, NSMidY(r)) toView:nil]; };
    drag(w, in(0, .5), in(2, .5)); CHECK([q.last isEqual:@"n0 2 0"]); drag(w, in(3, .5), in(1, .1)); CHECK([q.last isEqual:@"n3 1 1"]);
    printf("DRAGS OK\n");
} return 0; }
