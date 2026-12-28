// Layers an app adds to a view's own (colors, shapes, gradients, masks, order, transforms), and buttons with an image. Prints "LAYERS OK".
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>
@interface CAShapeLayer : CALayer @property CGPathRef path; @property CGColorRef fillColor, strokeColor; @property CGFloat lineWidth, strokeStart, strokeEnd; @end
@interface CAGradientLayer : CALayer @property (copy) NSArray *colors; @property CGPoint startPoint, endPoint; @end
@interface CATextLayer : CALayer @property (copy) id string; @property CGFloat fontSize; @property CGColorRef foregroundColor; @end
@interface CALayer (Test) @property (strong) CALayer *mask; @property CGAffineTransform affineTransform; @end
@interface Flip : NSView @end
@implementation Flip - (BOOL)isFlipped { return YES; } @end

static int fails;
#define CHECK(c) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, #c); } } while (0)
static NSBitmapImageRep *rep;
static void shot(NSView *v) { rep = [v bitmapImageRepForCachingDisplayInRect:v.bounds]; [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep]; }
/* 0xRRGGBB at (x, y from the top) in points */
static uint32_t at(int x, int y) {
    CGFloat s = rep.pixelsWide / rep.size.width; NSColor *c = [[rep colorAtX:(NSInteger)(x * s) y:(NSInteger)(y * s)] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    return c.alphaComponent < .5 ? 0xFFFFFFFF : (uint32_t)lround(c.redComponent * 255) << 16 | (uint32_t)lround(c.greenComponent * 255) << 8 | (uint32_t)lround(c.blueComponent * 255);
}
enum { RED = 0xFF0000, GREEN = 0x00FF00, BLUE = 0x0000FF, NONE = 0xFFFFFFFF };
static CGColorRef rgb(int c) { return CGColorCreateGenericRGB(c >> 16 & 1, c >> 8 & 1, c & 1, 1); }
static BOOL ink(int x0, int y0, int x1, int y1) { for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) if (at(x, y) != NONE) return YES; return NO; }

int main(void) {
    @autoreleasepool {
        for (int flipped = 0; flipped < 2; flipped++) {
            NSView *v = [[(flipped ? [Flip class] : [NSView class]) alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)]; v.wantsLayer = YES;
            CALayer *a = [CALayer layer], *b = [CALayer layer], *in = [CALayer layer];
            a.frame = CGRectMake(0, 0, 50, 20); a.backgroundColor = rgb(RED);
            b.frame = CGRectMake(10, 0, 20, 20); b.backgroundColor = rgb(GREEN); b.zPosition = -1;   // under a, though added after it
            in.frame = CGRectMake(40, 5, 30, 10); in.backgroundColor = rgb(BLUE);                    // in a, and out of its edge
            [v.layer addSublayer:a]; [v.layer addSublayer:b]; [a addSublayer:in]; shot(v);
            int y = flipped ? 10 : 90;   // a view's layer is flipped with it
            CHECK(at(5, y) == RED && at(20, y) == RED && at(45, y) == BLUE && at(65, y) == BLUE && at(75, y) == NONE && at(5, 100 - y) == NONE);
            a.masksToBounds = YES; shot(v); CHECK(at(45, y) == BLUE && at(65, y) == NONE);
            a.hidden = YES; shot(v); CHECK(at(20, y) == GREEN && at(45, y) == NONE);
            [b removeFromSuperlayer]; shot(v); CHECK(at(20, y) == NONE);
        }
        NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)]; v.wantsLayer = YES;
        CAShapeLayer *ring = [CAShapeLayer layer]; ring.frame = v.bounds;
        CHECK(ring.fillColor && CGColorGetAlpha(ring.fillColor) == 1 && !ring.strokeColor && ring.lineWidth == 1 && ring.strokeEnd == 1);
        CGMutablePathRef p = CGPathCreateMutable(); CGPathMoveToPoint(p, NULL, 10, 50); CGPathAddLineToPoint(p, NULL, 90, 50);
        ring.path = p; ring.fillColor = NULL; ring.strokeColor = rgb(BLUE); ring.lineWidth = 10; [v.layer addSublayer:ring];
        shot(v); CHECK(at(15, 50) == BLUE && at(85, 50) == BLUE && at(50, 40) == NONE);
        ring.strokeEnd = .5; shot(v); CHECK(at(15, 50) == BLUE && at(45, 50) == BLUE && at(55, 50) == NONE);
        ring.strokeStart = .25; shot(v); CHECK(at(15, 50) == NONE && at(45, 50) == BLUE && at(55, 50) == NONE);
        CGPathRef box = CGPathCreateWithRect(CGRectMake(0, 0, 100, 30), NULL);
        ring.path = box; ring.fillColor = rgb(GREEN); ring.strokeColor = NULL; shot(v); CHECK(at(50, 90) == GREEN && at(50, 60) == NONE);
        ring.affineTransform = CGAffineTransformMakeRotation(M_PI); shot(v); CHECK(at(50, 10) == GREEN && at(50, 90) == NONE);   // about its middle
        [ring removeFromSuperlayer];
        CAGradientLayer *g = [CAGradientLayer layer]; g.frame = v.bounds; g.colors = @[(__bridge id)rgb(RED), (__bridge id)rgb(BLUE)]; g.startPoint = CGPointMake(0, 0); g.endPoint = CGPointMake(1, 0);
        CAShapeLayer *cut = [CAShapeLayer layer]; cut.path = box; g.mask = cut; [v.layer addSublayer:g]; shot(v);
        uint32_t l = at(3, 90), r = at(96, 90);
        CHECK((l >> 16) > 230 && (l & 255) < 30 && (r >> 16) < 30 && (r & 255) > 230 && at(50, 60) == NONE);
        [g removeFromSuperlayer];
        CATextLayer *t = [CATextLayer layer]; t.frame = CGRectMake(0, 0, 100, 100); t.string = @"HHH"; t.fontSize = 20; t.foregroundColor = rgb(RED); [v.layer addSublayer:t]; shot(v);
        CHECK(ink(0, 0, 50, 30) && !ink(0, 40, 100, 100));   // at the top
        [t removeFromSuperlayer];

        NSBezierPath *z = [NSBezierPath bezierPath]; NSPoint q[3];
        [z moveToPoint:NSMakePoint(1, 2)]; [z curveToPoint:NSMakePoint(7, 8) controlPoint1:NSMakePoint(3, 4) controlPoint2:NSMakePoint(5, 6)]; [z closePath];
        CHECK(z.elementCount >= 3 && [z elementAtIndex:0 associatedPoints:q] == NSBezierPathElementMoveTo && q[0].x == 1 && q[0].y == 2);
        CHECK([z elementAtIndex:1 associatedPoints:q] == NSBezierPathElementCurveTo && q[0].x == 3 && q[1].y == 6 && q[2].x == 7 && [z elementAtIndex:2] == NSBezierPathElementClosePath);

        NSImage *im = [NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO drawingHandler:^BOOL(NSRect d) { [[NSColor colorWithSRGBRed:0 green:1 blue:0 alpha:1] set]; NSRectFill(d); return YES; }];
        NSButton *k = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 100, 50)]; k.bordered = NO; k.title = @"HHH"; k.image = im; k.imagePosition = NSImageLeft;
        #define GREENAT(px, py) (at(px, py) == GREEN)
        CGFloat side = k.intrinsicContentSize.width; int left = 0, right = 0;
        shot(k); for (int x = 0; x < 50; x++) left += GREENAT(x, 25); CHECK(left >= 14);
        k.imagePosition = NSImageRight; shot(k); for (int x = 50; x < 100; x++) right += GREENAT(x, 25); CHECK(right >= 14 && !GREENAT(30, 25));
        k.imagePosition = NSImageAbove; shot(k); CHECK(GREENAT(50, 15) && !GREENAT(50, 40) && k.intrinsicContentSize.width < side && ink(30, 32, 70, 45));
        k.imagePosition = NSImageOnly; shot(k); CHECK(GREENAT(50, 25) && k.intrinsicContentSize.width < 24);
    }
    printf(fails ? "LAYERS FAILED\n" : "LAYERS OK\n");
    return fails != 0;
}
