/* dragging.m: drags that begin in the app (views, rows of tables and outlines, items of collections) and end in any of its windows or in another
 * program's, and files dropped from the desktop. ponytail: what goes out is files or a text, not pictures nor the files that an app promises. */
#import "internal.h"

/* ======================================================================= what goes on a pasteboard, and back */
@interface NSObject (MWPasteboardWriting) - (NSArray *)writableTypesForPasteboard:(NSPasteboard *)p; - (id)pasteboardPropertyListForType:(NSString *)t;
+ (NSArray *)readableTypesForPasteboard:(NSPasteboard *)p; + (NSUInteger)readingOptionsForType:(NSString *)t pasteboard:(NSPasteboard *)p; - (instancetype)initWithPasteboardPropertyList:(id)l ofType:(NSString *)t; @end
NSPasteboardItem *mw_pasteboard_item(id x, NSPasteboard *p) {
    if ([x isKindOfClass:[NSPasteboardItem class]]) return x;
    NSPasteboardItem *i = [[[NSPasteboardItem alloc] init] autorelease];
    if ([x isKindOfClass:[NSString class]]) [i setString:x forType:NSPasteboardTypeString];
    else if ([x isKindOfClass:[NSAttributedString class]]) [i setString:[x string] forType:NSPasteboardTypeString];
    else if ([x isKindOfClass:[NSURL class]]) {
        [i setString:[x absoluteString] forType:[x isFileURL] ? NSPasteboardTypeFileURL : NSPasteboardTypeURL];
        [i setString:[x isFileURL] ? [x path] : [x absoluteString] forType:NSPasteboardTypeString];
    } else if ([x isKindOfClass:[NSImage class]]) { NSData *d = [x TIFFRepresentation]; if (d) [i setData:d forType:@"public.tiff"]; }
    else if ([x respondsToSelector:@selector(writableTypesForPasteboard:)]) for (NSString *t in [x writableTypesForPasteboard:p]) {
        id v = [x pasteboardPropertyListForType:t];
        if ([v isKindOfClass:[NSData class]]) [i setData:v forType:t]; else if ([v isKindOfClass:[NSString class]]) [i setString:v forType:t]; else if (v) [i setPropertyList:v forType:t]; else [i _mwDeclare:t];
    }
    return i.types.count ? i : nil;
}
id mw_pasteboard_read(NSPasteboardItem *i, Class k, NSDictionary *o, NSPasteboard *p) {
    NSString *f = [i stringForType:NSPasteboardTypeFileURL]; NSURL *file = f ? [NSURL URLWithString:f] : nil;
    if (k == [NSPasteboardItem class]) return i;
    if (k == [NSURL class]) { if (file) return file; if ([o[@"NSPasteboardURLReadingFileURLsOnlyKey"] boolValue]) return nil; NSString *u = [i stringForType:NSPasteboardTypeURL]; return u ? [NSURL URLWithString:u] : nil; }
    if (k == [NSString class]) return [i stringForType:NSPasteboardTypeString] ?: file.path;
    if (k == [NSAttributedString class]) { NSString *s = [i stringForType:NSPasteboardTypeString]; return s ? [[[NSAttributedString alloc] initWithString:s] autorelease] : nil; }
    if (k == [NSImage class]) {
        NSData *d = [i dataForType:NSPasteboardTypePNG] ?: [i dataForType:@"public.tiff"]; if (d) return [[[NSImage alloc] initWithData:d] autorelease];
        return file ? [[[NSImage alloc] initWithContentsOfFile:file.path] autorelease] : nil;
    }
    if (![k respondsToSelector:@selector(readableTypesForPasteboard:)] || ![k instancesRespondToSelector:@selector(initWithPasteboardPropertyList:ofType:)]) return nil;
    NSString *t = [i availableTypeFromArray:[k readableTypesForPasteboard:p]]; if (!t) return nil;
    NSUInteger how = [k respondsToSelector:@selector(readingOptionsForType:pasteboard:)] ? [k readingOptionsForType:t pasteboard:p] : 0;   /* data, a string, a property list, a keyed archive */
    id v = how == 1 ? (id)[i stringForType:t] : how == 2 ? [i propertyListForType:t] : (id)[i dataForType:t];
    if (how == 4) return v ? [NSKeyedUnarchiver unarchivedObjectOfClass:k fromData:v error:NULL] : nil;
    return v ? [[[k alloc] initWithPasteboardPropertyList:v ofType:t] autorelease] : nil;
}

/* ======================================================================= the drag */
@interface NSDraggingItem : NSObject @property(readonly, retain) id item; @property NSRect draggingFrame; @property(retain) id contents; @property(copy) NSArray *(^imageComponentsProvider)(void); @property(readonly) NSArray *imageComponents; @end
@interface NSObject (MWComponent) - (NSRect)frame; - (id)contents; @end
@implementation NSDraggingItem
- (instancetype)initWithPasteboardWriter:(id)w { if ((self = [super init])) _item = [w retain]; return self; }
- (void)dealloc { [_item release]; [_contents release]; [_imageComponentsProvider release]; [super dealloc]; }
- (void)setDraggingFrame:(NSRect)r contents:(id)c { _draggingFrame = r; self.contents = c; }
- (NSArray *)imageComponents {
    if (_imageComponentsProvider) return _imageComponentsProvider();
    if (![_contents isKindOfClass:[NSImage class]]) return nil;
    id c = [[[objc_getClass("NSDraggingImageComponent") alloc] initWithKey:@"icon"] autorelease]; [c setContents:_contents]; [c setFrame:NSMakeRect(0, 0, _draggingFrame.size.width, _draggingFrame.size.height)]; return @[c];
}
@end
/* what the source has in its hands and what the target is told of are one object */
@interface NSDraggingSession : NSObject <NSDraggingInfo> { @public id _source; NSWindow *_from, *_over; NSMutableArray *_images /* of NSImage, and where from the pointer */, *_places; NSPoint _last; BOOL _plain; NSDragOperation _mask; }
@property(assign) NSPoint draggingLocation, draggedImageLocation; @property NSDragOperation draggingSourceOperationMask; @property(retain) NSPasteboard *draggingPasteboard; @property(retain) id draggingSource;
@property(retain) NSWindow *draggingDestinationWindow; @property(retain) NSImage *draggedImage; @property NSInteger draggingSequenceNumber, draggingFormation, draggingLeaderIndex, numberOfValidItemsForDrop;
@property BOOL animatesToStartingPositionsOnCancelOrFail, animatesToDestination; @property NSInteger springLoadingHighlight; @end
@implementation NSDraggingSession
- (void)dealloc { [_draggingPasteboard release]; [_draggingSource release]; [_draggingDestinationWindow release]; [_draggedImage release]; [_from release]; [_images release]; [_places release]; [super dealloc]; }
- (void)slideDraggedImageTo:(NSPoint)p {} - (void)resetSpringLoading {} - (NSArray *)namesOfPromisedFilesDroppedAtDestination:(NSURL *)u { return @[]; }
- (void)enumerateDraggingItemsWithOptions:(NSUInteger)o forView:(NSView *)v classes:(NSArray *)c searchOptions:(NSDictionary *)s usingBlock:(void (^)(NSDraggingItem *, NSInteger, BOOL *))b {
    NSInteger n = 0; BOOL stop = NO;
    for (NSPasteboardItem *i in _draggingPasteboard.pasteboardItems) {
        id x = nil; for (Class k in c) if ((x = mw_pasteboard_read(i, k, s, _draggingPasteboard))) break;
        if (!x) continue;
        NSDraggingItem *d = [[[NSDraggingItem alloc] initWithPasteboardWriter:x] autorelease]; NSPoint at = [v convertPoint:_draggingLocation fromView:nil]; d.draggingFrame = NSMakeRect(at.x, at.y, 32, 32);
        b(d, n++, &stop); if (stop) return;
    }
}
@end
@interface NSObject (MWDragSource) - (NSUInteger)draggingSourceOperationMaskForLocal:(BOOL)l; - (void)draggedImage:(NSImage *)i beganAt:(NSPoint)p;
- (void)draggedImage:(NSImage *)i movedTo:(NSPoint)p; - (void)draggedImage:(NSImage *)i endedAt:(NSPoint)p operation:(NSDragOperation)o;
- (NSDragOperation)draggingSession:(id)s sourceOperationMaskForDraggingContext:(NSInteger)c; - (void)draggingSession:(id)s willBeginAtPoint:(NSPoint)p; - (void)draggingSession:(id)s movedToPoint:(NSPoint)p;
- (void)draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o; - (BOOL)ignoreModifierKeysForDraggingSession:(id)s; @end

static NSDraggingSession *g_drag, *g_pending;
static NSInteger g_number;
/* what takes the drag where it is: the deepest view registered for one of its types, else the window, or its delegate for it */
static id drag_target(NSWindow *w, NSDraggingSession *d) {
    NSPasteboard *pb = d.draggingPasteboard;
    for (NSView *v = [w.contentView hitTest:d.draggingLocation]; v; v = v.superview)
        if ([pb availableTypeFromArray:objc_getAssociatedObject(v, "mw_drag_types") ?: @[]]) return v;
    if (![pb availableTypeFromArray:objc_getAssociatedObject(w, "mw_drag_types") ?: @[]]) return nil;
    return [w respondsToSelector:@selector(performDragOperation:)] ? (id)w : (id)w.delegate;
}
static NSDragOperation drop_on(id over, NSDraggingSession *d, NSDragOperation op) {   /* the button is up */
    if (over && op) {
        BOOL ok = ![over respondsToSelector:@selector(prepareForDragOperation:)] || [over prepareForDragOperation:d];
        ok = ok && [over respondsToSelector:@selector(performDragOperation:)] && [over performDragOperation:d];
        if (!ok) op = NSDragOperationNone;
        else if ([over respondsToSelector:@selector(concludeDragOperation:)]) [over concludeDragOperation:d];
        return op;
    }
    if ([over respondsToSelector:@selector(draggingExited:)]) [over draggingExited:d];
    return op;
}
/* one of the operations allowed, as the keys ask: what the target says may be several */
static NSDragOperation one_of(NSDragOperation op) {
    static const NSDragOperation order[] = {NSDragOperationMove, NSDragOperationGeneric, NSDragOperationCopy, NSDragOperationLink, NSDragOperationPrivate, NSDragOperationDelete};
    for (int i = 0; i < 6; i++) if (op & order[i]) return order[i];
    return NSDragOperationNone;
}
/* the window of the app under the pointer. ponytail: where two of them lie one over the other, the source's goes first */
static NSWindow *window_at(NSPoint p, NSWindow *from) {
    if (NSPointInRect(p, [from contentRectForFrameRect:from.frame])) return from;
    for (NSWindow *w in [NSApp orderedWindows]) if (w != from && w.isVisible && !w.ignoresMouseEvents && NSPointInRect(p, [w contentRectForFrameRect:w.frame])) return w;
    return from;
}
void mw_drag_draw(NSWindow *w, CGContextRef c) {
    NSDraggingSession *d = g_drag; if (!d || d.draggingDestinationWindow != w) return;
    NSGraphicsContext *was = [[NSGraphicsContext currentContext] retain]; [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:c flipped:NO]];
    for (NSUInteger i = 0; i < [d->_images count]; i++) { NSRect r = [d->_places[i] rectValue]; mw_draw_image(d->_images[i], NSOffsetRect(r, d.draggingLocation.x, d.draggingLocation.y), nil, .7); }
    [NSGraphicsContext setCurrentContext:was]; [was release];
}
/* a list goes on under a drag that waits at its edge */
static void scroll_at_edge(NSView *v, NSPoint at) {
    NSScrollView *s = [v isKindOfClass:[NSView class]] ? v.enclosingScrollView : nil; if (!s) return;
    NSClipView *c = s.contentView; NSRect b = c.bounds, all = [c.documentView frame]; NSPoint p = [c convertPoint:at fromView:nil]; CGFloat y = b.origin.y;
    if (p.y < NSMinY(b) + 14) y -= 12; else if (p.y > NSMaxY(b) - 14) y += 12; else return;
    y = MAX(NSMinY(all), MIN(y, NSMaxY(all) - b.size.height)); if (y == b.origin.y || all.size.height <= b.size.height) return;
    [c scrollToPoint:NSMakePoint(b.origin.x, y)]; [s reflectScrolledClipView:c];
}
/* the host has the drag while the pointer is over other programs' windows (UI_DRAG_OUT): -1 not, 0 it has, 1 it has ended */
static int g_out = -1; static uint32_t g_out_op;
void mw_drag_out_ended(uint32_t op) { if (g_out == 0) { g_out = 1; g_out_op = op; } }
static BOOL drag_goes_out(NSPasteboard *p, NSDragOperation mask) {
    if (!(mask & (NSDragOperationCopy | NSDragOperationLink | NSDragOperationGeneric | NSDragOperationMove)) || !([NSEvent pressedMouseButtons] & 1) || ui(UI_DRAG_OUT, 0, 0, 0, 0, 0)) return NO;
    NSArray *f = [p propertyListForType:@"NSFilenamesPboardType"]; NSString *t = f.count ? nil : [p stringForType:NSPasteboardTypeString] ?: [p stringForType:NSPasteboardTypeURL]; if (!f.count && !t.length) return NO;
    g_out = 0; if (ui(UI_DRAG_OUT, 1, U(f.count ? [[f componentsJoinedByString:@"\n"] UTF8String] : NULL), U(t.UTF8String), mask, 0)) return YES;
    g_out = -1; return NO;
}
static void run_drag(NSDraggingSession *d) {
    id s = d.draggingSource; NSWindow *from = d->_from; BOOL old = d->_plain;
    NSDragOperation mask = old ? ([s respondsToSelector:@selector(draggingSourceOperationMaskForLocal:)] ? [s draggingSourceOperationMaskForLocal:YES] : NSDragOperationEvery)
        : [s respondsToSelector:@selector(draggingSession:sourceOperationMaskForDraggingContext:)] ? [s draggingSession:d sourceOperationMaskForDraggingContext:1] : NSDragOperationEvery;
    BOOL keys = ![s respondsToSelector:@selector(ignoreModifierKeysForDraggingSession:)] || ![s ignoreModifierKeysForDraggingSession:d];
    NSDragOperation away = old ? ([s respondsToSelector:@selector(draggingSourceOperationMaskForLocal:)] ? [s draggingSourceOperationMaskForLocal:NO] : NSDragOperationCopy)
        : [s respondsToSelector:@selector(draggingSession:sourceOperationMaskForDraggingContext:)] ? [s draggingSession:d sourceOperationMaskForDraggingContext:0] : NSDragOperationCopy;
    NSPoint start = d.draggingLocation, image = d.draggedImageLocation, screen = [from convertPointToScreen:start];
    d.draggingSourceOperationMask = mask; d.draggingDestinationWindow = from; [d retain]; g_drag = d;
    if (old) { if ([s respondsToSelector:@selector(draggedImage:beganAt:)]) [s draggedImage:d.draggedImage beganAt:[from convertPointToScreen:image]]; }
    else if ([s respondsToSelector:@selector(draggingSession:willBeginAtPoint:)]) [s draggingSession:d willBeginAtPoint:screen];
    id over = nil; NSDragOperation op = NSDragOperationNone; BOOL gone = NO, sent = NO;
    for (BOOL up = NO; !up;) {
        void *pool = objc_autoreleasePoolPush();
        NSEvent *m = [NSApp nextEventMatchingMask:NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp | NSEventMaskKeyDown untilDate:[NSDate dateWithTimeIntervalSinceNow:.05] inMode:NSEventTrackingRunLoopMode dequeue:YES];
        if (g_out >= 0) {
            if (m.type == NSEventTypeKeyDown && m.keyCode == 53) ui(UI_DRAG_OUT, 2, 0, 0, 0, 0);
            BOOL over_it = g_out == 1, back = over_it && g_out_op == ~0u;
            if (over_it) { g_out = -1; if (!back) { op = g_out_op; sent = up = YES; screen = [NSEvent mouseLocation]; } }
            if (!back) { objc_autoreleasePoolPop(pool); continue; }
            m = [NSEvent mouseEventWithType:[NSEvent pressedMouseButtons] & 1 ? NSEventTypeLeftMouseDragged : NSEventTypeLeftMouseUp location:[from convertPointFromScreen:[NSEvent mouseLocation]] modifierFlags:[NSEvent modifierFlags] timestamp:0 windowNumber:from.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
        } else if (m.type == NSEventTypeLeftMouseDragged && drag_goes_out(d.draggingPasteboard, away)) {
            if ([over respondsToSelector:@selector(draggingExited:)]) [over draggingExited:d];
            [over release]; over = nil; NSWindow *was = d.draggingDestinationWindow; d.draggingDestinationWindow = nil; [was _mwSetNeedsRender];
            objc_autoreleasePoolPop(pool); continue;
        }
        if (m.type == NSEventTypeKeyDown) { gone = up = m.keyCode == 53; if (!gone) m = nil; }   /* Escape */
        else if (m) {
            up = m.type == NSEventTypeLeftMouseUp; NSWindow *in = m.window ?: from; screen = [in convertPointToScreen:m.locationInWindow];
            NSWindow *w = window_at(screen, from), *was = d.draggingDestinationWindow; d.draggingLocation = w == in ? m.locationInWindow : [w convertPointFromScreen:screen];
            d.draggedImageLocation = NSMakePoint(image.x + d.draggingLocation.x - start.x, image.y + d.draggingLocation.y - start.y); d.draggingDestinationWindow = w;
            if (w != was) [was _mwSetNeedsRender];
            [w _mwSetNeedsRender];
            NSEventModifierFlags f = m.modifierFlags; d.draggingSourceOperationMask = keys && (f & NSEventModifierFlagOption) ? mask & NSDragOperationCopy : keys && (f & NSEventModifierFlagCommand) ? mask & (NSDragOperationGeneric | NSDragOperationMove) : mask;
            if (old) { if ([s respondsToSelector:@selector(draggedImage:movedTo:)]) [s draggedImage:d.draggedImage movedTo:[w convertPointToScreen:d.draggedImageLocation]]; }
            else if ([s respondsToSelector:@selector(draggingSession:movedToPoint:)]) [s draggingSession:d movedToPoint:screen];
        }
        id v = gone ? nil : drag_target(d.draggingDestinationWindow, d);
        if (!up) scroll_at_edge(v, d.draggingLocation);
        if (v != over) {
            if ([over respondsToSelector:@selector(draggingExited:)]) [over draggingExited:d];
            [over release]; over = [v retain];
            op = [over respondsToSelector:@selector(draggingEntered:)] ? [over draggingEntered:d] : NSDragOperationNone;
        } else if ([over respondsToSelector:@selector(draggingUpdated:)]) op = [over draggingUpdated:d];
        objc_autoreleasePoolPop(pool);
    }
    if (!sent) op = drop_on(over, d, one_of(op & d.draggingSourceOperationMask));
    if ([over respondsToSelector:@selector(draggingEnded:)]) [over draggingEnded:d];
    [over release]; g_drag = nil; [d.draggingDestinationWindow _mwSetNeedsRender];
    if (old) { if ([s respondsToSelector:@selector(draggedImage:endedAt:operation:)]) [s draggedImage:d.draggedImage endedAt:[d.draggingDestinationWindow convertPointToScreen:d.draggedImageLocation] operation:op]; }
    else if ([s respondsToSelector:@selector(draggingSession:endedAtPoint:operation:)]) [s draggingSession:d endedAtPoint:screen operation:op];
    [d release];
}
BOOL mw_drag_pending(void) { NSDraggingSession *d = g_pending; if (!d || g_drag) return NO; g_pending = nil; run_drag(d); [d release]; return YES; }
/* ======================================================================= from other programs: UI_EV_DRAG while it is over a window, UI_EV_DROP */
static NSDraggingSession *g_in; static id g_in_over; static NSDragOperation g_in_op;
static BOOL incoming(NSString *s) {   /* what it has: files, or a text after \1 */
    if (g_in) return YES;
    NSMutableArray *what = [NSMutableArray array]; if ([s hasPrefix:@"\1"]) [what addObject:[s substringFromIndex:1]]; else for (NSString *p in [s componentsSeparatedByString:@"\n"]) if (p.length) [what addObject:[NSURL fileURLWithPath:p]];
    if (!what.count) return NO;
    g_in = [[NSDraggingSession alloc] init]; NSPasteboard *pb = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag]; [pb clearContents]; [pb writeObjects:what]; g_in.draggingPasteboard = pb;
    g_in.numberOfValidItemsForDrop = (NSInteger)what.count; g_in.draggingSequenceNumber = ++g_number; g_in.draggingSourceOperationMask = NSDragOperationCopy | NSDragOperationLink | NSDragOperationGeneric; return YES;
}
static void incoming_at(NSWindow *w, NSPoint at) {
    g_in.draggingDestinationWindow = w; g_in.draggingLocation = g_in.draggedImageLocation = at; id v = drag_target(w, g_in); scroll_at_edge(v, at);
    if (v != g_in_over) {
        if ([g_in_over respondsToSelector:@selector(draggingExited:)]) [g_in_over draggingExited:g_in];
        [g_in_over release]; g_in_over = [v retain]; g_in_op = [v respondsToSelector:@selector(draggingEntered:)] ? [v draggingEntered:g_in] : NSDragOperationCopy;
    } else if ([v respondsToSelector:@selector(draggingUpdated:)]) g_in_op = [v draggingUpdated:g_in];
}
static void incoming_end(void) { if ([g_in_over respondsToSelector:@selector(draggingEnded:)]) [g_in_over draggingEnded:g_in]; [g_in_over release]; g_in_over = nil; [g_in release]; g_in = nil; }
static NSString *host_drop(int which) { char *s = (char *)(uintptr_t)ui(UI_DROPPED, which, 0, 0, 0, 0); if (!s) return nil; NSString *r = [NSString stringWithUTF8String:s]; ui(UI_FREE, U(s), 0, 0, 0, 0); return r; }
/* ponytail: the other program is not told whether the view takes it: files that none takes the app opens */
void mw_drag_event(NSWindow *w, NSPoint at, BOOL left) {
    if (g_drag || !w) return;
    if (!left) { if (g_in || incoming(host_drop(3))) incoming_at(w, at); return; }
    if (!g_in) return;
    if ([g_in_over respondsToSelector:@selector(draggingExited:)]) [g_in_over draggingExited:g_in];
    incoming_end();
}
/* where nothing takes the files they are opened, as when they are dropped on the app's icon in the Dock, which there is not here */
void mw_drop_event(NSWindow *w, NSPoint at) {
    NSString *s = host_drop(0); BOOL fresh = !g_in; if (!s || !w || !incoming(s)) return;
    if (fresh) incoming_at(w, at);
    incoming_at(w, at);
    if (g_in_over) drop_on(g_in_over, g_in, g_in_op & g_in.draggingSourceOperationMask);
    else if (![s hasPrefix:@"\1"]) mw_open_files([g_in.draggingPasteboard propertyListForType:@"NSFilenamesPboardType"]);
    incoming_end();
}
static NSImage *picture_of(NSView *v, NSRect r) {
    NSBitmapImageRep *b = [v bitmapImageRepForCachingDisplayInRect:r]; if (!b) return nil;
    [v cacheDisplayInRect:r toBitmapImageRep:b]; NSImage *i = [[[NSImage alloc] initWithSize:r.size] autorelease]; [i addRepresentation:b]; return i;
}
@implementation NSView (MWDragging)
- (void)dragImage:(NSImage *)i at:(NSPoint)p offset:(NSSize)o event:(NSEvent *)e pasteboard:(NSPasteboard *)pb source:(id)s slideBack:(BOOL)b {
    if (!self.window || g_drag) return;
    NSDraggingSession *d = [[[NSDraggingSession alloc] init] autorelease]; d->_plain = YES; d->_from = [self.window retain];
    d.draggingPasteboard = pb; d.draggingSource = s; d.draggedImage = i; d.draggingSequenceNumber = ++g_number; d.numberOfValidItemsForDrop = 1; d.draggingLocation = e.locationInWindow; d.draggedImageLocation = [self convertPoint:p toView:nil];
    if (i) { d->_images = [@[i] mutableCopy]; d->_places = [@[[NSValue valueWithRect:NSMakeRect(d.draggedImageLocation.x - d.draggingLocation.x, d.draggedImageLocation.y - d.draggingLocation.y, i.size.width, i.size.height)]] mutableCopy]; }
    run_drag(d);
}
/* it runs when the app has done with the event, as on a Mac: what the app sets on the session then holds */
- (NSDraggingSession *)beginDraggingSessionWithItems:(NSArray *)items event:(NSEvent *)e source:(id)s {
    if (!self.window || g_drag || g_pending || !items.count) return nil;
    NSDraggingSession *d = [[NSDraggingSession alloc] init]; d->_from = [self.window retain]; d->_images = [[NSMutableArray alloc] init]; d->_places = [[NSMutableArray alloc] init];
    NSPasteboard *pb = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag]; NSMutableArray *w = [NSMutableArray array];
    for (NSDraggingItem *i in items) if (i.item) [w addObject:i.item];
    if (w.count) { [pb clearContents]; [pb writeObjects:w]; }
    d.draggingPasteboard = pb; d.draggingSource = s; d.draggingSequenceNumber = ++g_number; d.numberOfValidItemsForDrop = (NSInteger)items.count; d.draggingLocation = e.locationInWindow; d.animatesToStartingPositionsOnCancelOrFail = YES;
    for (NSDraggingItem *i in items) {   /* ponytail: always where they were, whatever the formation */
        if (d->_images.count > 20) break;
        for (id c in i.imageComponents) {
            id m = [c contents]; NSRect f = [c frame]; if (![m isKindOfClass:[NSImage class]]) { if (m && [m isKindOfClass:objc_getClass("_MWCGImage")]) m = [[[NSImage alloc] initWithCGImage:(CGImageRef)m size:f.size] autorelease]; else continue; }
            NSRect in = [self convertRect:NSOffsetRect(f, i.draggingFrame.origin.x, i.draggingFrame.origin.y) toView:nil];
            [d->_images addObject:m]; [d->_places addObject:[NSValue valueWithRect:NSOffsetRect(in, -d.draggingLocation.x, -d.draggingLocation.y)]];
        }
    }
    d.draggedImageLocation = d.draggingLocation; if (d->_images.count) d.draggedImage = d->_images[0];
    g_pending = d; return d;
}
- (BOOL)dragFile:(NSString *)f fromRect:(NSRect)r slideBack:(BOOL)b event:(NSEvent *)e {
    NSDraggingItem *i = [[[NSDraggingItem alloc] initWithPasteboardWriter:[NSURL fileURLWithPath:f]] autorelease]; [i setDraggingFrame:r contents:[[NSWorkspace sharedWorkspace] iconForFile:f]]; return [self beginDraggingSessionWithItems:@[i] event:e source:self] != nil;
}
@end
@implementation NSView (MWDragRows) - (BOOL)_mwDrag:(NSArray *)w frames:(NSArray *)f event:(NSEvent *)e { return mw_drag_rows(self, w, f, nil, e); } @end
BOOL mw_drag_rows(NSView *v, NSArray *writers, NSArray *frames, NSPasteboard *filled, NSEvent *e) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSUInteger i = 0; i < frames.count; i++) {
        NSRect r = NSIntersectionRect([frames[i] rectValue], v.visibleRect); NSDraggingItem *d = [[[NSDraggingItem alloc] initWithPasteboardWriter:i < writers.count ? writers[i] : nil] autorelease];
        [d setDraggingFrame:r contents:NSIsEmptyRect(r) || i > 20 ? nil : picture_of(v, r)]; [a addObject:d];
    }
    return [(id)v beginDraggingSessionWithItems:a event:e source:v] != nil;
}

/* ======================================================================= tables and outlines: rows out, and where a drop goes */
@interface NSObject (MWTableDrags)
- (id)tableView:(id)t pasteboardWriterForRow:(NSInteger)r; - (BOOL)tableView:(id)t writeRowsWithIndexes:(NSIndexSet *)i toPasteboard:(NSPasteboard *)p; - (void)tableView:(id)t draggingSession:(id)s willBeginAtPoint:(NSPoint)p forRowIndexes:(NSIndexSet *)i;
- (void)tableView:(id)t draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o; - (NSDragOperation)tableView:(id)t validateDrop:(id)d proposedRow:(NSInteger)r proposedDropOperation:(NSUInteger)o; - (BOOL)tableView:(id)t acceptDrop:(id)d row:(NSInteger)r dropOperation:(NSUInteger)o;
- (void)tableView:(id)t updateDraggingItemsForDrag:(id)d;
- (id)outlineView:(id)t pasteboardWriterForItem:(id)i; - (BOOL)outlineView:(id)t writeItems:(NSArray *)i toPasteboard:(NSPasteboard *)p; - (void)outlineView:(id)t draggingSession:(id)s willBeginAtPoint:(NSPoint)p forItems:(NSArray *)i;
- (void)outlineView:(id)t draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o; - (NSDragOperation)outlineView:(id)t validateDrop:(id)d proposedItem:(id)i proposedChildIndex:(NSInteger)n; - (BOOL)outlineView:(id)t acceptDrop:(id)d item:(id)i childIndex:(NSInteger)n;
@end
@interface _MWDropMark : NSView @property CGFloat indent; @property BOOL box; @end
@implementation _MWDropMark - (NSView *)hitTest:(NSPoint)p { return nil; } - (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)r {
    NSColor *c = [NSColor controlAccentColor]; NSRect b = self.bounds;
    if (_box) { mw_stroke_round(NSInsetRect(b, 2, 2), 5, 2, c); return; }
    mw_stroke_round(NSMakeRect(_indent + 1, 1, 6, 6), 3, 1.5, c); mw_fill_round(NSMakeRect(_indent + 7, 3, MAX(0, b.size.width - _indent - 9), 2), 1, c);
}
@end
/* what a table remembers of a drag: of its own rows, and of what is over it */
@interface _MWRowDrag : NSObject { @public NSInteger row, late; NSPoint from; NSIndexSet *rows; NSArray *items; BOOL armed; NSInteger at; NSUInteger op; id item; NSInteger child; _MWDropMark *mark; NSDragOperation local, away; } @end
@implementation _MWRowDrag - (instancetype)init { if ((self = [super init])) { row = late = at = -1; local = NSDragOperationEvery & ~NSDragOperationDelete; } return self; } - (void)dealloc { [rows release]; [items release]; [item release]; [mark release]; [super dealloc]; } @end
static _MWRowDrag *state(id t) { static char key; _MWRowDrag *s = objc_getAssociatedObject(t, &key); if (!s) { s = [[[_MWRowDrag alloc] init] autorelease]; objc_setAssociatedObject(t, &key, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } return s; }
static BOOL is_outline(id t) { return [t isKindOfClass:[NSOutlineView class]]; }
static void unmark(_MWRowDrag *s) { [s->mark removeFromSuperview]; [s->mark release]; s->mark = nil; }
@implementation NSTableView (MWDrags)
- (void)setDraggingSourceOperationMask:(NSDragOperation)m forLocal:(BOOL)l { if (l) state(self)->local = m; else state(self)->away = m; }
- (void)setDropRow:(NSInteger)r dropOperation:(NSTableViewDropOperation)o { state(self)->at = r; state(self)->op = o; }
- (BOOL)canDragRowsWithIndexes:(NSIndexSet *)i atPoint:(NSPoint)p { return YES; }
- (BOOL)_mwGivesRows {
    id d = self.dataSource; return is_outline(self) ? [d respondsToSelector:@selector(outlineView:pasteboardWriterForItem:)] || [d respondsToSelector:@selector(outlineView:writeItems:toPasteboard:)]
        : [d respondsToSelector:@selector(tableView:pasteboardWriterForRow:)] || [d respondsToSelector:@selector(tableView:writeRowsWithIndexes:toPasteboard:)];
}
/* the click on a row: YES: it is one of several that may be about to be dragged, so it is the only one chosen when the button goes up */
- (BOOL)_mwDown:(NSInteger)r event:(NSEvent *)e {
    _MWRowDrag *s = state(self); s->armed = r >= 0 && e.clickCount < 2 && [self _mwGivesRows]; s->row = r; s->from = e.locationInWindow; s->late = -1;
    if (!s->armed || e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagShift) || [self numberOfSelectedRows] < 2 || ![self isRowSelected:r]) return NO;
    s->late = r; return YES;
}
- (void)mouseUp:(NSEvent *)e { _MWRowDrag *s = state(self); NSInteger r = s->late; s->armed = NO; s->late = -1; if (r >= 0 && r < self.numberOfRows) [self selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)r] byExtendingSelection:NO]; }
- (void)mouseDragged:(NSEvent *)e {
    _MWRowDrag *s = state(self); NSPoint p = e.locationInWindow; if (!s->armed || (fabs(p.x - s->from.x) < 4 && fabs(p.y - s->from.y) < 4)) return;
    s->armed = NO; s->late = -1; if (s->row >= self.numberOfRows) return;
    NSIndexSet *rows = [self isRowSelected:s->row] ? [self selectedRowIndexes] : [NSIndexSet indexSetWithIndex:(NSUInteger)s->row]; if (![self canDragRowsWithIndexes:rows atPoint:[self convertPoint:s->from fromView:nil]]) return;
    id d = self.dataSource; BOOL o = is_outline(self); NSMutableArray *w = [NSMutableArray array], *at = [NSMutableArray array], *items = [NSMutableArray array]; NSMutableIndexSet *out = [NSMutableIndexSet indexSet]; NSPasteboard *filled = nil;
    BOOL each = [d respondsToSelector:o ? @selector(outlineView:pasteboardWriterForItem:) : @selector(tableView:pasteboardWriterForRow:)];
    for (NSUInteger r = rows.firstIndex; r != NSNotFound; r = [rows indexGreaterThanIndex:r]) {
        id it = o ? [(NSOutlineView *)self itemAtRow:(NSInteger)r] : nil, x = !each ? nil : o ? [d outlineView:self pasteboardWriterForItem:it] : [d tableView:self pasteboardWriterForRow:(NSInteger)r]; if (each && !x) continue;
        if (x) [w addObject:x];
        if (it) [items addObject:it];
        [out addIndex:r]; [at addObject:[NSValue valueWithRect:[self rectOfRow:(NSInteger)r]]];
    }
    if (!at.count) return;
    if (!each) { filled = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag]; [filled clearContents]; if (!(o ? [d outlineView:self writeItems:items toPasteboard:filled] : [d tableView:self writeRowsWithIndexes:out toPasteboard:filled])) return; }
    [s->rows release]; s->rows = [out copy]; [s->items release]; s->items = [items copy];
    mw_drag_rows(self, w, at, filled, e);
}
- (NSDragOperation)draggingSession:(id)s sourceOperationMaskForDraggingContext:(NSInteger)c { return c ? state(self)->local : state(self)->away; }
- (void)draggingSession:(id)s willBeginAtPoint:(NSPoint)p {
    id d = self.dataSource; _MWRowDrag *m = state(self);
    if (is_outline(self)) { if ([d respondsToSelector:@selector(outlineView:draggingSession:willBeginAtPoint:forItems:)]) [d outlineView:self draggingSession:s willBeginAtPoint:p forItems:m->items]; }
    else if ([d respondsToSelector:@selector(tableView:draggingSession:willBeginAtPoint:forRowIndexes:)]) [d tableView:self draggingSession:s willBeginAtPoint:p forRowIndexes:m->rows];
}
- (void)draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o {
    id d = self.dataSource;
    if (is_outline(self)) { if ([d respondsToSelector:@selector(outlineView:draggingSession:endedAtPoint:operation:)]) [d outlineView:self draggingSession:s endedAtPoint:p operation:o]; }
    else if ([d respondsToSelector:@selector(tableView:draggingSession:endedAtPoint:operation:)]) [d tableView:self draggingSession:s endedAtPoint:p operation:o];
}
/* where it would go: on a row in its middle, between two near its edges; the data source may say another place */
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)i {
    id d = self.dataSource; _MWRowDrag *s = state(self); BOOL o = is_outline(self); SEL ask = o ? @selector(outlineView:validateDrop:proposedItem:proposedChildIndex:) : @selector(tableView:validateDrop:proposedRow:proposedDropOperation:);
    if (![d respondsToSelector:ask]) return NSDragOperationNone;
    NSPoint p = [self convertPoint:i.draggingLocation fromView:nil]; NSInteger n = self.numberOfRows, r = [self rowAtPoint:NSMakePoint(MAX(1, MIN(p.x, self.bounds.size.width - 2)), p.y)]; NSRect rr = r >= 0 ? [self rectOfRow:r] : NSZeroRect;
    CGFloat f = r < 0 ? 0 : (p.y - rr.origin.y) / MAX(1, rr.size.height); NSInteger gap = r < 0 ? (p.y < 0 ? 0 : n) : f < .5 ? r : r + 1; NSDragOperation got = NSDragOperationNone;
    for (int on = r >= 0 && f > .25 && f < .75; on >= 0 && !got; on--) {   /* (one that takes nothing on a row may take it beside) */
        if (!o) { s->at = on ? r : gap; s->op = on ? NSTableViewDropOn : NSTableViewDropAbove; got = [d tableView:self validateDrop:i proposedRow:s->at proposedDropOperation:s->op]; continue; }
        NSOutlineView *v = (NSOutlineView *)self; id item = r < 0 ? nil : [v itemAtRow:r], to = item; NSInteger child = -1;
        if (!on && !item) { to = nil; child = [v numberOfChildrenOfItem:nil]; }
        else if (!on && gap == r + 1 && [v isItemExpanded:item] && [v numberOfChildrenOfItem:item] > 0) child = 0;
        else if (!on) { to = [v parentForItem:item]; child = [v childIndexForItem:item] + (gap > r); }
        [v setDropItem:to dropChildIndex:child]; got = [d outlineView:self validateDrop:i proposedItem:to proposedChildIndex:child];
    }
    if (!got) { unmark(s); return got; }
    [self _mwMark]; return got;
}
- (void)_mwMark {
    _MWRowDrag *s = state(self); NSInteger n = self.numberOfRows, r = s->at; BOOL on = s->op == NSTableViewDropOn; CGFloat in = 0;
    if (is_outline(self)) {
        NSOutlineView *v = (NSOutlineView *)self; on = s->child < 0; r = s->item ? [v rowForItem:s->item] : -1;
        if (!on) { NSInteger l = s->item ? [v levelForItem:s->item] + 1 : 0; in = l * v.indentationPerLevel; r++; for (NSInteger k = 0; r < n; r++) { NSInteger at = [v levelForRow:r]; if (at < l || (at == l && k++ == s->child)) break; } }
    }
    NSRect b = self.bounds, f = on ? (r < 0 || r >= n ? self.visibleRect : [self rectOfRow:r]) : NSMakeRect(0, (n <= 0 || r <= 0 ? 0 : NSMaxY([self rectOfRow:MIN(r, n) - 1])) - 4, b.size.width, 8);
    if (!on && f.origin.y < 0) f.origin.y = 0;
    if (!on && NSMaxY(f) > NSMaxY(b)) f.origin.y = NSMaxY(b) - 8;
    if (!s->mark) s->mark = [[_MWDropMark alloc] initWithFrame:f];
    s->mark.frame = f; s->mark.box = on; s->mark.indent = in; if (s->mark.superview != self || self.subviews.lastObject != s->mark) [self addSubview:s->mark];
    s->mark.needsDisplay = YES;
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)i { return [self draggingUpdated:i]; }
- (void)draggingExited:(id<NSDraggingInfo>)i { unmark(state(self)); }
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)i { unmark(state(self)); return YES; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)i {
    id d = self.dataSource; _MWRowDrag *s = state(self);
    if (is_outline(self)) return [d respondsToSelector:@selector(outlineView:acceptDrop:item:childIndex:)] && [d outlineView:self acceptDrop:i item:s->item childIndex:s->child];
    return [d respondsToSelector:@selector(tableView:acceptDrop:row:dropOperation:)] && [d tableView:self acceptDrop:i row:s->at dropOperation:s->op];
}
- (void)concludeDragOperation:(id<NSDraggingInfo>)i {}
- (void)draggingEnded:(id<NSDraggingInfo>)i { unmark(state(self)); }
@end
@implementation NSOutlineView (MWDrags)
- (void)setDropItem:(id)i dropChildIndex:(NSInteger)c { _MWRowDrag *s = state(self); [i retain]; [s->item release]; s->item = i; s->child = c; }
@end

/* ======================================================================= collections */
@interface NSIndexPath (MWItem) + (NSIndexPath *)indexPathForItem:(NSInteger)i inSection:(NSInteger)s; @property(readonly) NSInteger item, section; @end
@interface NSCollectionView : NSView   /* matrix.m */
@property(assign) id delegate; @property(copy) NSSet *selectionIndexPaths; - (NSIndexPath *)indexPathForItemAtPoint:(NSPoint)p; - (id)layoutAttributesForItemAtIndexPath:(NSIndexPath *)p; - (NSInteger)numberOfItemsInSection:(NSInteger)s; @end
@interface NSObject (MWCollectionDrags)
- (id)collectionView:(id)c pasteboardWriterForItemAtIndexPath:(NSIndexPath *)p; - (BOOL)collectionView:(id)c canDragItemsAtIndexPaths:(NSSet *)p withEvent:(NSEvent *)e; - (BOOL)collectionView:(id)c writeItemsAtIndexPaths:(NSSet *)s toPasteboard:(NSPasteboard *)p;
- (void)collectionView:(id)c draggingSession:(id)s willBeginAtPoint:(NSPoint)p forItemsAtIndexPaths:(NSSet *)i; - (void)collectionView:(id)c draggingSession:(id)s endedAtPoint:(NSPoint)p dragOperation:(NSDragOperation)o;
- (NSDragOperation)collectionView:(id)c validateDrop:(id)d proposedIndexPath:(NSIndexPath **)p dropOperation:(NSInteger *)o; - (BOOL)collectionView:(id)c acceptDrop:(id)d indexPath:(NSIndexPath *)p dropOperation:(NSInteger)o;
@end
@implementation NSCollectionView (MWDrags)
- (void)setDraggingSourceOperationMask:(NSDragOperation)m forLocal:(BOOL)l { if (l) state(self)->local = m; else state(self)->away = m; }
- (void)_mwDown:(NSEvent *)e { _MWRowDrag *s = state(self); id d = self.delegate; s->from = e.locationInWindow; s->armed = [d respondsToSelector:@selector(collectionView:pasteboardWriterForItemAtIndexPath:)] || [d respondsToSelector:@selector(collectionView:writeItemsAtIndexPaths:toPasteboard:)]; }
- (void)mouseDragged:(NSEvent *)e {
    _MWRowDrag *s = state(self); NSPoint p = e.locationInWindow; if (!s->armed || (fabs(p.x - s->from.x) < 4 && fabs(p.y - s->from.y) < 4)) return;
    s->armed = NO; NSIndexPath *hit = [self indexPathForItemAtPoint:[self convertPoint:s->from fromView:nil]]; if (!hit) return; id d = self.delegate;
    NSSet *on = [self.selectionIndexPaths containsObject:hit] ? self.selectionIndexPaths : [NSSet setWithObject:hit]; if ([d respondsToSelector:@selector(collectionView:canDragItemsAtIndexPaths:withEvent:)] && ![d collectionView:self canDragItemsAtIndexPaths:on withEvent:e]) return;
    NSMutableArray *w = [NSMutableArray array], *at = [NSMutableArray array]; BOOL each = [d respondsToSelector:@selector(collectionView:pasteboardWriterForItemAtIndexPath:)]; NSPasteboard *filled = nil;
    for (NSIndexPath *i in [[on allObjects] sortedArrayUsingSelector:@selector(compare:)]) { id x = each ? [d collectionView:self pasteboardWriterForItemAtIndexPath:i] : nil; if (each && !x) continue; if (x) [w addObject:x]; [at addObject:[NSValue valueWithRect:[[self layoutAttributesForItemAtIndexPath:i] frame]]]; }
    if (!at.count) return;
    if (!each) { filled = [NSPasteboard pasteboardWithName:NSPasteboardNameDrag]; [filled clearContents]; if (![d collectionView:self writeItemsAtIndexPaths:on toPasteboard:filled]) return; }
    [s->items release]; s->items = [[on allObjects] copy]; mw_drag_rows(self, w, at, filled, e);
}
- (NSDragOperation)draggingSession:(id)s sourceOperationMaskForDraggingContext:(NSInteger)c { return c ? state(self)->local : state(self)->away; }
- (void)draggingSession:(id)s willBeginAtPoint:(NSPoint)p { id d = self.delegate; if ([d respondsToSelector:@selector(collectionView:draggingSession:willBeginAtPoint:forItemsAtIndexPaths:)]) [d collectionView:self draggingSession:s willBeginAtPoint:p forItemsAtIndexPaths:[NSSet setWithArray:state(self)->items]]; }
- (void)draggingSession:(id)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)o { id d = self.delegate; if ([d respondsToSelector:@selector(collectionView:draggingSession:endedAtPoint:dragOperation:)]) [d collectionView:self draggingSession:s endedAtPoint:p dragOperation:o]; }
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)i {   /* on an item in its middle, before it or after it at its sides */
    id d = self.delegate; if (![d respondsToSelector:@selector(collectionView:validateDrop:proposedIndexPath:dropOperation:)]) return NSDragOperationNone;
    NSPoint p = [self convertPoint:i.draggingLocation fromView:nil]; NSIndexPath *hit = [self indexPathForItemAtPoint:p], *to = hit; NSInteger op = 1;
    if (!hit) to = [NSIndexPath indexPathForItem:[self numberOfItemsInSection:0] inSection:0];
    else { NSRect f = [[self layoutAttributesForItemAtIndexPath:hit] frame]; CGFloat x = (p.x - f.origin.x) / MAX(1, f.size.width); if (x > .25 && x < .75) op = 0; else if (x >= .75) to = [NSIndexPath indexPathForItem:hit.item + 1 inSection:hit.section]; }
    NSDragOperation got = [d collectionView:self validateDrop:i proposedIndexPath:&to dropOperation:&op]; _MWRowDrag *s = state(self);
    if (!got && hit && op == 0) { op = 1; to = hit; got = [d collectionView:self validateDrop:i proposedIndexPath:&to dropOperation:&op]; }
    if (!got) { unmark(s); return got; }
    [to retain]; [s->item release]; s->item = to; s->op = (NSUInteger)op;
    BOOL past = to.item >= [self numberOfItemsInSection:to.section]; NSIndexPath *by = past && to.item ? [NSIndexPath indexPathForItem:to.item - 1 inSection:to.section] : to; id a = past && !to.item ? nil : [self layoutAttributesForItemAtIndexPath:by];
    NSRect f = a ? [a frame] : NSZeroRect; if (op && a) f = NSMakeRect(past ? NSMaxX(f) - 2 : f.origin.x - 2, f.origin.y, 4, f.size.height);
    if (!s->mark) { s->mark = [[_MWDropMark alloc] initWithFrame:f]; }
    s->mark.box = YES; s->mark.frame = f; if (s->mark.superview != self) [self addSubview:s->mark]; s->mark.needsDisplay = YES;
    return got;
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)i { return [self draggingUpdated:i]; }
- (void)draggingExited:(id<NSDraggingInfo>)i { unmark(state(self)); } - (void)draggingEnded:(id<NSDraggingInfo>)i { unmark(state(self)); }
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)i { unmark(state(self)); return YES; } - (void)concludeDragOperation:(id<NSDraggingInfo>)i {}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)i { id d = self.delegate; _MWRowDrag *s = state(self); return [d respondsToSelector:@selector(collectionView:acceptDrop:indexPath:dropOperation:)] && [d collectionView:self acceptDrop:i indexPath:s->item dropOperation:(NSInteger)s->op]; }
@end
