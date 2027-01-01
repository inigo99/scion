/* small things: NSProgress's tree, ordered sets, CGLayer, paths taken apart, CADisplayLink, key views, a grid's columns */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <math.h>
#include <dlfcn.h>
static int bad; static int kvo, beats;
#define CHECK(...) do { if (!(__VA_ARGS__)) { bad++; printf("FAIL: line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface Link : NSObject - (double)timestamp; - (double)targetTimestamp; - (void)addToRunLoop:(NSRunLoop *)l forMode:(NSString *)m; - (void)invalidate; - (void)setPaused:(BOOL)p; @end
@interface NSObject (Reach) - (Link *)displayLinkWithTarget:(id)t selector:(SEL)s; - (void)selectKeyViewFollowingView:(NSView *)v; - (void)selectKeyViewPrecedingView:(NSView *)v;
- (NSBezierPath *)bezierPathByReversingPath; - (NSBezierPath *)bezierPathByFlatteningPath; - (void)getPixel:(NSUInteger *)p atX:(NSInteger)x y:(NSInteger)y; - (void)setPixel:(NSUInteger *)p atX:(NSInteger)x y:(NSInteger)y;
- (void)moveColumnAtIndex:(NSInteger)a toIndex:(NSInteger)b; - (void)moveRowAtIndex:(NSInteger)a toIndex:(NSInteger)b; @end
typedef struct L *LayerRef; LayerRef CGLayerCreateWithContext(CGContextRef, CGSize, CFDictionaryRef); CGContextRef CGLayerGetContext(LayerRef); CGSize CGLayerGetSize(LayerRef); void CGContextDrawLayerAtPoint(CGContextRef, CGPoint, LayerRef), CGContextDrawLayerInRect(CGContextRef, CGRect, LayerRef), CGLayerRelease(LayerRef);
bool CGPathIsRect(CGPathRef, CGRect *), CGPathEqualToPath(CGPathRef, CGPathRef), CGColorEqualToColor(CGColorRef, CGColorRef); void CGPathApplyWithBlock(CGPathRef, void (^)(const CGPathElement *));
@interface Watch : NSObject @end
@implementation Watch
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x { kvo++; }
- (void)beat:(Link *)l { CHECK(l.targetTimestamp > l.timestamp && l.timestamp > 0); beats++; }
@end
static void pass(double s) { [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static void progress(void) {
    Watch *w = [[Watch alloc] init]; NSProgress *all = [NSProgress progressWithTotalUnitCount:10], *a = [NSProgress progressWithTotalUnitCount:4];
    [all addObserver:w forKeyPath:@"fractionCompleted" options:0 context:NULL]; [all addChild:a withPendingUnitCount:6]; kvo = 0;
    a.completedUnitCount = 2; CHECK(fabs(all.fractionCompleted - .3) < 1e-9 && all.completedUnitCount == 0 && kvo == 1);
    a.completedUnitCount = 4; CHECK(fabs(all.fractionCompleted - .6) < 1e-9 && all.completedUnitCount == 6 && !all.isFinished);
    [all becomeCurrentWithPendingUnitCount:3]; NSProgress *b = [NSProgress progressWithTotalUnitCount:1], *c = [NSProgress progressWithTotalUnitCount:1]; [all resignCurrent]; CHECK(![NSProgress currentProgress]);
    c.completedUnitCount = 1; CHECK(all.completedUnitCount == 6); b.completedUnitCount = 1; CHECK(all.completedUnitCount == 9);   /* only the first takes the units */
    [all becomeCurrentWithPendingUnitCount:1]; [all resignCurrent]; CHECK(all.isFinished && all.fractionCompleted == 1); [all removeObserver:w forKeyPath:@"fractionCompleted"];
    NSProgress *top = [NSProgress progressWithTotalUnitCount:1], *mid = [NSProgress progressWithTotalUnitCount:2 parent:top pendingUnitCount:1], *low = [NSProgress progressWithTotalUnitCount:1 parent:mid pendingUnitCount:2]; __block int told = 0; low.cancellationHandler = ^{ told++; };
    [top cancel]; CHECK(told == 1 && low.isCancelled && mid.isCancelled); low.completedUnitCount = 1; CHECK(top.isFinished);
    dispatch_queue_t q = dispatch_get_global_queue(0, 0); dispatch_group_t g = dispatch_group_create(); NSProgress *many = [NSProgress progressWithTotalUnitCount:200];
    for (int i = 0; i < 200; i++) { NSProgress *p = [NSProgress progressWithTotalUnitCount:5 parent:many pendingUnitCount:1]; dispatch_group_async(g, q, ^{ for (int k = 1; k <= 5; k++) p.completedUnitCount = k; }); }
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER); CHECK(many.completedUnitCount == 200 && many.isFinished);
}
static void sets(void) {
    NSMutableOrderedSet *s = [NSMutableOrderedSet orderedSetWithObjects:@"a", @"b", @"c", @"d", @"b", nil]; CHECK(s.count == 4 && [s indexOfObject:@"c"] == 2 && [s indexOfObject:@"z"] == NSNotFound);
    [s moveObjectsAtIndexes:[NSIndexSet indexSetWithIndex:0] toIndex:2]; CHECK([s.array isEqual:(@[@"b", @"c", @"a", @"d"])]);
    CHECK([[NSOrderedSet orderedSetWithArray:@[@"b", @"a"]] isSubsetOfOrderedSet:s] && ![[NSOrderedSet orderedSetWithArray:@[@"a", @"b"]] isSubsetOfOrderedSet:s]);
    [s intersectSet:[NSSet setWithArray:@[@"a", @"b", @"x"]]]; CHECK([s.array isEqual:(@[@"b", @"a"])] && ![s containsObject:@"c"]); [s unionOrderedSet:[NSOrderedSet orderedSetWithArray:@[@"a", @"e"]]]; [s minusSet:[NSSet setWithObject:@"b"]]; CHECK([s.array isEqual:(@[@"a", @"e"])]);
    [s insertObject:@"f" atIndex:0]; s[1] = @"g"; CHECK([s.array isEqual:(@[@"f", @"g", @"e"])] && ![s containsObject:@"a"]); [s removeObjectsInRange:NSMakeRange(0, 2)]; CHECK(s.count == 1 && s.set.count == 1);
    [s addObjectsFromArray:@[@"z", @"b"]]; [s sortUsingComparator:^NSComparisonResult(id a, id b) { return [a compare:b]; }]; CHECK([s.array isEqual:(@[@"b", @"e", @"z"])] && [s.reversedOrderedSet.firstObject isEqual:@"z"]);
    __block NSUInteger n = 0; [s enumerateObjectsUsingBlock:^(id o, NSUInteger i, BOOL *stop) { n += i; }]; CHECK(n == 3); CHECK([[s copy] isEqual:[NSOrderedSet orderedSetWithArray:s.array]]);
}
static void paths(void) {
    CGMutablePathRef p = CGPathCreateMutable(); CGPathAddRect(p, NULL, CGRectMake(1, 2, 30, 40)); CGRect r = CGRectZero; CHECK(CGPathIsRect(p, &r) && CGRectEqualToRect(r, CGRectMake(1, 2, 30, 40)));
    CGPathRef same = CGPathCreateCopy(p); CHECK(CGPathEqualToPath(p, same)); CGPathAddLineToPoint(p, NULL, 5, 5); CHECK(!CGPathIsRect(p, NULL) && !CGPathEqualToPath(p, same));
    NSBezierPath *b = [NSBezierPath bezierPath]; [b moveToPoint:NSMakePoint(0, 0)]; [b lineToPoint:NSMakePoint(10, 0)]; [b curveToPoint:NSMakePoint(20, 10) controlPoint1:NSMakePoint(15, 0) controlPoint2:NSMakePoint(20, 5)];
    NSBezierPath *v = [b bezierPathByReversingPath]; NSPoint q[3]; CHECK(v.elementCount == 3); [v elementAtIndex:0 associatedPoints:q]; CHECK(NSEqualPoints(q[0], NSMakePoint(20, 10)));
    CHECK([v elementAtIndex:1 associatedPoints:q] == NSBezierPathElementCurveTo && NSEqualPoints(q[0], NSMakePoint(20, 5)) && NSEqualPoints(q[2], NSMakePoint(10, 0))); [v elementAtIndex:2 associatedPoints:q]; CHECK(NSEqualPoints(q[0], NSZeroPoint));
    NSBezierPath *o = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(0, 0, 100, 100)], *f = [o bezierPathByFlatteningPath]; __block int curves = 0, far = 0;
    CGPathApplyWithBlock(f.CGPath, ^(const CGPathElement *e) { if (e->type == kCGPathElementAddCurveToPoint) curves++; else if (e->type != kCGPathElementCloseSubpath && fabs(hypot(e->points[0].x - 50, e->points[0].y - 50) - 50) > .1) far++; }); CHECK(!curves && !far && f.elementCount > 8 && f.elementCount < 200);
}
static void drawing(void) {
    NSBitmapImageRep *i = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:20 pixelsHigh:20 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    CGContextRef c = [NSGraphicsContext graphicsContextWithBitmapImageRep:i].CGContext; LayerRef l = CGLayerCreateWithContext(c, CGSizeMake(5, 5), NULL); CHECK(l && CGLayerGetSize(l).width == 5);
    CGContextSetRGBFillColor(CGLayerGetContext(l), 1, 0, 0, 1); CGContextFillRect(CGLayerGetContext(l), CGRectMake(0, 0, 5, 5)); CGContextDrawLayerAtPoint(c, CGPointMake(0, 0), l); CGContextDrawLayerInRect(c, CGRectMake(10, 10, 10, 10), l); CGLayerRelease(l);
    NSUInteger p[4]; [i getPixel:p atX:2 y:17]; CHECK(p[0] == 255 && p[1] == 0 && p[3] == 255); [i getPixel:p atX:15 y:5]; CHECK(p[0] == 255); [i getPixel:p atX:7 y:12]; CHECK(p[3] == 0);
    [i setPixel:(NSUInteger[]){1, 2, 3, 255} atX:0 y:0]; [i getPixel:p atX:0 y:0]; CHECK(p[0] == 1 && p[2] == 3); CHECK(CGColorEqualToColor([NSColor colorWithRed:1 green:0 blue:0 alpha:1].CGColor, [NSColor colorWithRed:1 green:0 blue:0 alpha:1].CGColor) && !CGColorEqualToColor([NSColor colorWithRed:1 green:0 blue:0 alpha:1].CGColor, [NSColor colorWithRed:0 green:0 blue:1 alpha:1].CGColor));
}
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; progress(); sets(); paths(); drawing();
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; NSMutableArray *f = [NSMutableArray array];
    for (int i = 0; i < 3; i++) { NSTextField *t = [[NSTextField alloc] initWithFrame:NSMakeRect(i * 60, 0, 50, 20)]; [w.contentView addSubview:t]; [f addObject:t]; } [w makeKeyAndOrderFront:nil];
    [w selectKeyViewFollowingView:f[1]]; CHECK([f[2] currentEditor] != nil); [w selectKeyViewPrecedingView:f[1]]; CHECK([f[0] currentEditor] != nil);
    Watch *o = [[Watch alloc] init]; Link *l = [w.contentView displayLinkWithTarget:o selector:@selector(beat:)]; [l addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes]; pass(.5); CHECK(beats > 5);
    [l setPaused:YES]; int was = beats; pass(.2); CHECK(beats == was); [l setPaused:NO]; pass(.2); CHECK(beats > was); [l invalidate]; was = beats; pass(.2); CHECK(beats == was);
    NSView *a = [[NSView alloc] init], *b = [[NSView alloc] init], *c = [[NSView alloc] init], *d = [[NSView alloc] init]; NSGridView *g = [NSGridView gridViewWithViews:@[@[a, b], @[c, d]]]; [g moveColumnAtIndex:0 toIndex:1]; CHECK([g cellAtColumnIndex:0 rowIndex:0].contentView == b && [g cellAtColumnIndex:1 rowIndex:1].contentView == c);
    [g moveRowAtIndex:0 toIndex:1]; CHECK([g cellAtColumnIndex:0 rowIndex:1].contentView == b);
    printf("%s\n", bad ? "REACH FAIL" : "REACH OK"); return bad != 0;
} }
