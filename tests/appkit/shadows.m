/* shadows.m — transparency layers and shadows, in bitmaps: CGContextSetShadow, NSShadow, a layer's and a view's. Prints "SHADOWS OK". */
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>
static int bad;
#define CHECK(c) do { if (!(c)) { bad++; printf("FAIL line %d: %s\n", __LINE__, #c); } } while (0)
@interface CALayer (Shadow) @property float shadowOpacity; @property CGFloat shadowRadius; @property CGSize shadowOffset; @end
static CGContextRef paper(void) {
    CGColorSpaceRef s = CGColorSpaceCreateDeviceRGB(); CGContextRef c = CGBitmapContextCreate(NULL, 100, 100, 8, 400, s, kCGImageAlphaPremultipliedLast); CGColorSpaceRelease(s);
    CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(0, 0, 100, 100)); return c;
}
/* red, green and blue at x and y, from the bottom */
static int at(CGContextRef c, int x, int y, int k) { return ((uint8_t *)CGBitmapContextGetData(c))[(99 - y) * 400 + x * 4 + k]; }
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        CGContextRef c = paper();   /* below and to the right, and nothing where it does not reach */
        CGContextSaveGState(c); CGContextSetShadow(c, CGSizeMake(10, -10), 0); CGContextSetRGBFillColor(c, 1, 0, 0, 1); CGContextFillRect(c, CGRectMake(20, 40, 40, 40)); CGContextRestoreGState(c);
        CHECK(at(c, 40, 60, 0) == 255 && at(c, 40, 60, 1) == 0); CHECK(at(c, 65, 35, 0) > 165 && at(c, 65, 35, 0) < 175); CHECK(at(c, 15, 60, 0) == 255 && at(c, 40, 85, 0) == 255);
        CGContextSetRGBFillColor(c, 0, 0, 1, 1); CGContextFillRect(c, CGRectMake(80, 80, 10, 10)); CHECK(at(c, 95, 75, 0) == 255);   /* it went with the state */
        CGContextRelease(c);
        c = paper(); CGColorRef k = CGColorCreateGenericRGB(0, 0, 0, 1);   /* soft: less and less */
        CGContextSetShadowWithColor(c, CGSizeZero, 20, k); CGContextSetRGBFillColor(c, 1, 1, 0, 1); CGContextFillRect(c, CGRectMake(40, 0, 60, 100));
        CHECK(at(c, 38, 50, 0) < at(c, 32, 50, 0) && at(c, 32, 50, 0) < at(c, 25, 50, 0)); CHECK(at(c, 39, 50, 0) > 100 && at(c, 39, 50, 0) < 160); CHECK(at(c, 2, 50, 0) == 255 && at(c, 60, 50, 2) == 0);
        CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL); CGColorRelease(k); CGContextRelease(c);
        c = paper();   /* as one picture: what is under the second does not show through it */
        CGContextSetAlpha(c, .5); CGContextClipToRect(c, CGRectMake(0, 0, 100, 50)); CGContextBeginTransparencyLayer(c, NULL);
        CGContextSetRGBFillColor(c, 1, 0, 0, 1); CGContextFillRect(c, CGRectMake(0, 0, 60, 100)); CGContextSaveGState(c); CGContextSetRGBFillColor(c, 0, 1, 0, 1); CGContextFillRect(c, CGRectMake(40, 0, 60, 100)); CGContextRestoreGState(c);
        CGContextEndTransparencyLayer(c);
        CHECK(at(c, 20, 20, 0) == 255 && abs(at(c, 20, 20, 1) - 128) < 3); CHECK(abs(at(c, 50, 20, 0) - 128) < 3 && at(c, 50, 20, 1) == 255); CHECK(at(c, 50, 70, 0) == 255 && at(c, 50, 70, 2) == 255);
        CGContextBeginTransparencyLayer(c, NULL); CGContextBeginTransparencyLayer(c, NULL); CGContextRelease(c);   /* (ends that never come) */
        c = paper(); [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:c flipped:NO]];
        NSShadow *s = [[NSShadow alloc] init]; s.shadowColor = [NSColor colorWithSRGBRed:0 green:0 blue:1 alpha:1]; s.shadowOffset = NSMakeSize(0, -12);
        [@"MMM" drawAtPoint:NSMakePoint(10, 50) withAttributes:@{NSFontAttributeName : [NSFont boldSystemFontOfSize:24], NSShadowAttributeName : s}];
        int blue = 0, black = 0; for (int y = 0; y < 100; y++) for (int x = 0; x < 100; x++) { if (at(c, x, y, 2) > 200 && at(c, x, y, 0) < 60) blue++; if (at(c, x, y, 2) < 60) black++; }
        CHECK(black > 50 && blue > 50); CGContextRelease(c);
        NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)], *box = [[NSView alloc] initWithFrame:NSMakeRect(30, 30, 40, 40)]; v.wantsLayer = box.wantsLayer = YES;
        v.layer.backgroundColor = [NSColor whiteColor].CGColor; box.layer.backgroundColor = [NSColor redColor].CGColor; box.layer.shadowOpacity = 1; box.layer.shadowRadius = 0; box.layer.shadowOffset = CGSizeMake(5, -5); [v addSubview:box];
        for (int clip = 0; clip < 2; clip++) {
            box.layer.masksToBounds = clip; NSBitmapImageRep *rep = [v bitmapImageRepForCachingDisplayInRect:v.bounds]; [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
            NSInteger f = rep.pixelsWide / 100; NSColor *under = [rep colorAtX:72 * f y:73 * f], *in = [rep colorAtX:50 * f y:50 * f]; CHECK(in.redComponent > .9 && in.blueComponent < .3); CHECK(clip ? under.redComponent > .9 : under.redComponent < .1);
        }
    }
    printf(bad ? "SHADOWS FAIL\n" : "SHADOWS OK\n");
    return bad != 0;
}
