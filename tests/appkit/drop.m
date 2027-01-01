/* Files dragged from the desktop onto a window: the view registered for them gets them (URLs, NSFilenamesPboardType, items),
 * one that refuses does not, and where no view takes them the app opens them; the view hears of them while they are over it, and a text. Drops come from UI_TEST. Prints "DROP OK". ARC. */
#import <Cocoa/Cocoa.h>
extern int64_t _scion_ui(uint64_t, uint64_t, uint64_t, uint64_t, uint64_t, uint64_t);
#define CHECK(x) do { if (!(x)) { printf("FAIL line %d: %s\n", __LINE__, #x); exit(1); } } while (0)
static NSMutableArray *g_log;
@interface Target : NSView @property BOOL refuse, hover; @end
@implementation Target
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)i { [g_log addObject:@"entered"]; return self.refuse ? NSDragOperationNone : NSDragOperationCopy; }
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)i { if (self.hover) [g_log addObject:@"updated"]; return self.refuse ? NSDragOperationNone : NSDragOperationCopy; }
- (void)draggingExited:(id<NSDraggingInfo>)i { [g_log addObject:@"exited"]; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)i {
    if (![i.draggingPasteboard.types containsObject:NSPasteboardTypeFileURL]) { [g_log addObject:[i.draggingPasteboard stringForType:NSPasteboardTypeString]]; return YES; }
    NSPasteboard *p = i.draggingPasteboard; NSPoint at = [self convertPoint:i.draggingLocation fromView:nil];
    CHECK(at.x > 9 && at.x < 11 && at.y > 9 && at.y < 11 && !i.draggingSource);
    NSArray *u = [p readObjectsForClasses:@[[NSURL class]] options:nil], *f = [p propertyListForType:@"NSFilenamesPboardType"];
    CHECK(u.count == 2 && [u[0] isFileURL] && [[u[1] path] isEqual:@"/tmp/b \u00f1.txt"] && [f isEqual:(@[@"/tmp/a.txt", @"/tmp/b \u00f1.txt"])]);
    CHECK(p.pasteboardItems.count == 2 && [[NSURL URLWithString:[p.pasteboardItems[1] stringForType:NSPasteboardTypeFileURL]].path isEqual:f[1]]);
    CHECK([p canReadObjectForClasses:@[[NSURL class]] options:nil] && ![p canReadObjectForClasses:@[[NSColor class]] options:nil]);
    [g_log addObject:@"performed"]; return YES;
}
@end
@interface App : NSObject <NSApplicationDelegate> @end
@implementation App { NSWindow *_w; Target *_t; }
- (void)application:(NSApplication *)a openFiles:(NSArray *)f { [g_log addObject:[f componentsJoinedByString:@"+"]]; }
- (void)drop:(NSPoint)p {   /* window coordinates */
    CGFloat s = _w.backingScaleFactor, h = _w.contentView.frame.size.height;
    CHECK(_scion_ui(25, 12, (uint64_t)_w.windowNumber, (uint64_t)(uintptr_t)"/tmp/a.txt\n/tmp/b \xc3\xb1.txt", (uint64_t)(p.x * s), (uint64_t)((h - p.y) * s)) == 1);
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    _w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    _t = [[Target alloc] initWithFrame:NSMakeRect(100, 50, 100, 100)]; [_t registerForDraggedTypes:@[NSPasteboardTypeFileURL, NSPasteboardTypeString]];
    [_w.contentView addSubview:_t]; [_w orderFront:nil];
    [self drop:NSMakePoint(110, 60)];
    [self performSelector:@selector(second) withObject:nil afterDelay:0.3];
}
- (void)second { CHECK([g_log isEqual:(@[@"entered", @"performed"])]); [g_log removeAllObjects]; _t.refuse = YES; [self drop:NSMakePoint(110, 60)]; [self performSelector:@selector(third) withObject:nil afterDelay:0.3]; }
- (void)third { CHECK([g_log isEqual:(@[@"entered", @"exited"])]); [g_log removeAllObjects]; [self drop:NSMakePoint(10, 10)]; [self performSelector:@selector(end) withObject:nil afterDelay:0.3]; }
- (void)end { CHECK([g_log isEqual:@[@"/tmp/a.txt+/tmp/b \u00f1.txt"]]); [g_log removeAllObjects];
    _t.refuse = NO; _t.hover = YES; [self what:14 text:"/tmp/a.txt" at:NSMakePoint(10, 10)]; [self what:14 text:"/tmp/a.txt" at:NSMakePoint(110, 60)]; [self what:14 text:"/tmp/a.txt" at:NSMakePoint(112, 60)]; [self what:14 text:NULL at:NSZeroPoint];
    [self what:14 text:"\1some t\xc3\xa9xt" at:NSMakePoint(110, 60)]; [self what:12 text:"\1some t\xc3\xa9xt" at:NSMakePoint(110, 60)]; [self performSelector:@selector(last) withObject:nil afterDelay:0.3]; }
- (void)what:(int)op text:(const char *)t at:(NSPoint)p { CGFloat s = _w.backingScaleFactor, h = _w.contentView.frame.size.height; CHECK(_scion_ui(25, (uint64_t)op, (uint64_t)_w.windowNumber, (uint64_t)(uintptr_t)t, (uint64_t)(p.x * s), (uint64_t)((h - p.y) * s)) == 1); }
- (void)last { CHECK([g_log isEqual:(@[@"entered", @"updated", @"exited", @"entered", @"updated", @"some t\u00e9xt"])]); printf("DROP OK\n"); exit(0); }
@end
int main(void) { @autoreleasepool { g_log = [NSMutableArray new]; static App *d; d = [App new]; [NSApplication sharedApplication].delegate = d; [NSApp run]; } return 0; }
