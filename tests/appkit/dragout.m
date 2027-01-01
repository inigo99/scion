/* A drag from one program to another, with the real pointer (XTest): a file and a text leave this one for a second copy of it, which sees them come;
 * a drag that goes out and comes back goes on; and one let go over nothing. Without XTest (Windows) only that it starts. Prints "DRAGS OUT OK". ARC. */
#import <Cocoa/Cocoa.h>
extern int64_t _scion_ui(uint64_t, uint64_t, uint64_t, uint64_t, uint64_t, uint64_t);
@interface NSObject (New) - (id)initWithPasteboardWriter:(id)w; - (void)setDraggingFrame:(NSRect)r contents:(id)c; - (id)beginDraggingSessionWithItems:(NSArray *)i event:(NSEvent *)e source:(id)s; @end
static NSMutableString *g_log;
@interface Box : NSView @property id gives; @end
@implementation Box
- (void)mouseDown:(NSEvent *)e {}
- (void)mouseDragged:(NSEvent *)e { if (!_gives) return; id i = [[NSClassFromString(@"NSDraggingItem") alloc] initWithPasteboardWriter:_gives]; [i setDraggingFrame:self.bounds contents:nil]; [(id)self beginDraggingSessionWithItems:@[i] event:e source:self]; }
- (NSDragOperation)draggingSession:(id)s sourceOperationMaskForDraggingContext:(NSInteger)c { return NSDragOperationCopy; }
- (void)draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o { [g_log appendFormat:@"ended %lu;", (unsigned long)o]; }
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)i { if (!g_log) { printf("over\n"); fflush(stdout); } return NSDragOperationCopy; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)i {
    NSURL *u = [i.draggingPasteboard readObjectsForClasses:@[[NSURL class]] options:nil].firstObject; NSString *s = u.path ?: [i.draggingPasteboard stringForType:NSPasteboardTypeString];
    if (g_log) [g_log appendFormat:@"back %@;", s]; else { printf("got %s\n", s.UTF8String); fflush(stdout); } return YES;
}
@end
static Box *box(NSWindow *w, NSRect r, id gives) { Box *b = [[Box alloc] initWithFrame:r]; b.gives = gives; [w.contentView addSubview:b]; return b; }
static NSWindow *window(NSRect r) { NSWindow *w = [[NSWindow alloc] initWithContentRect:r styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO]; w.releasedWhenClosed = NO; [w orderFront:nil]; return w; }
static void spin(double s) { NSDate *d = [NSDate dateWithTimeIntervalSinceNow:s]; while (d.timeIntervalSinceNow > 0) { NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:.02] inMode:NSDefaultRunLoopMode dequeue:YES]; if (e) [NSApp sendEvent:e]; } }
/* the pointer, from a thread of its own: the app is inside its drag meanwhile. Points from the top left of the screen */
static int64_t pointer(NSPoint p, int b) { CGFloat s = NSScreen.mainScreen.backingScaleFactor; return _scion_ui(25, 9, (uint64_t)(p.x * s), (uint64_t)(p.y * s), (uint64_t)b, 0); }
static void drag(NSArray *path) {
    __block BOOL done = NO; NSPoint a = [path[0] pointValue];
    [NSThread detachNewThreadWithBlock:^{
        pointer(a, 0); usleep(100000); pointer(a, 1 | 256); usleep(100000); NSPoint q = a;
        for (NSValue *v in path) { NSPoint p = v.pointValue; for (int i = 1; i <= 8; i++) { pointer(NSMakePoint(q.x + (p.x - q.x) * i / 8, q.y + (p.y - q.y) * i / 8), 0); usleep(40000); } q = p; usleep(400000); }
        pointer(q, 1 | 512); usleep(600000); dispatch_async(dispatch_get_main_queue(), ^{ done = YES; });
    }];
    for (int i = 0; i < 100 && !done; i++) spin(.1);
}
#define CHECK(x) do { if (!(x)) { printf("FAIL line %d: %s (%s) (%s)\n", __LINE__, #x, g_log.UTF8String, out.UTF8String); [t terminate]; exit(1); } [g_log setString:@""]; } while (0)
int main(int argc, char **argv) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp finishLaunching]; CGFloat h = NSScreen.mainScreen.frame.size.height;
    if (argc > 1) { NSWindow *w = window(NSMakeRect(500, h - 300, 200, 200)); [box(w, NSMakeRect(0, 0, 200, 200), nil) registerForDraggedTypes:@[NSPasteboardTypeFileURL, NSPasteboardTypeString]]; spin(.3); printf("ready\n"); fflush(stdout); spin(40); return 0; }
    g_log = [NSMutableString string]; NSMutableString *out = [NSMutableString string];
    NSWindow *w = window(NSMakeRect(100, h - 300, 300, 200)); NSString *file = @"/tmp/scion drag \u00f1.txt"; [@"x" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    box(w, NSMakeRect(0, 100, 100, 100), [NSURL fileURLWithPath:file]); box(w, NSMakeRect(100, 100, 100, 100), @"a t\u00e9xt"); [box(w, NSMakeRect(200, 0, 100, 100), nil) registerForDraggedTypes:@[NSPasteboardTypeString]]; spin(.5);
    NSTask *t = [NSTask new]; t.launchPath = [NSBundle mainBundle].executablePath; t.arguments = @[@"target"]; NSPipe *p = [NSPipe pipe]; t.standardOutput = p;
    if (!pointer(NSMakePoint(150, 150), 0)) { printf("(no XTest)\nDRAGS OUT OK\n"); return 0; }
    p.fileHandleForReading.readabilityHandler = ^(NSFileHandle *f) { NSString *s = [[NSString alloc] initWithData:f.availableData encoding:NSUTF8StringEncoding]; dispatch_async(dispatch_get_main_queue(), ^{ if (s) [out appendString:s]; }); };
    [t launch]; for (int i = 0; i < 150 && ![out containsString:@"ready"]; i++) spin(.1);
    NSValue *(^at)(CGFloat, CGFloat) = ^(CGFloat x, CGFloat y) { return [NSValue valueWithPoint:NSMakePoint(x, y)]; }; [out setString:@""];
    drag(@[at(150, 150), at(600, 200)]); spin(.3); CHECK([g_log isEqual:@"ended 1;"] && [out isEqual:([NSString stringWithFormat:@"over\ngot %@\n", file])]); [out setString:@""];
    drag(@[at(250, 150), at(600, 200)]); spin(.3); CHECK([g_log isEqual:@"ended 1;"] && [out isEqual:@"over\ngot a t\u00e9xt\n"]); [out setString:@""];
    drag(@[at(250, 150), at(600, 200), at(350, 250)]); spin(.3); CHECK([g_log isEqual:@"back a t\u00e9xt;ended 1;"] && [out isEqual:@"over\n"]);
    drag(@[at(250, 150), at(250, 600)]); CHECK([g_log isEqual:@"ended 0;"]);
    [t terminate]; [[NSFileManager defaultManager] removeItemAtPath:file error:NULL]; printf("DRAGS OUT OK\n"); exit(0);
} }
