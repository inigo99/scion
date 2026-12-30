// The glass of macOS 26 (src/glass.h): NSGlassEffectView always, the standard controls with SCION_GLASS=1. Drawn over black and white stripes. Prints "GLASS OK", or "GLASS OFF" when the controls are the flat ones.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
@interface NSGlassEffectView : NSView @property CGFloat cornerRadius; @property (copy) NSColor *tintColor; @property NSInteger style; @property (retain) NSView *contentView; @end
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface Stripes : NSView @end
@implementation Stripes
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)r { for (int x = 0; x < 200; x += 4) { [(x % 8 ? NSColor.whiteColor : NSColor.blackColor) set]; NSRectFill(NSMakeRect(x, 0, 4, 120)); } }
@end
static NSBitmapImageRep *rep;
static double red(int x, int y) { return [rep colorAtX:x y:y].redComponent; }
static double blue(int x, int y) { return [rep colorAtX:x y:y].blueComponent; }
static double contrast(int x, int y) { double lo = 1, hi = 0; for (int i = 0; i < 16; i++) { double v = red(x + i, y); lo = fmin(lo, v); hi = fmax(hi, v); } return hi - lo; }
static void draw(NSView *v) { rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:200 pixelsHigh:120 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0]; [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep]; }
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication]; NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
        Stripes *s = [[Stripes alloc] initWithFrame:NSMakeRect(0, 0, 200, 120)]; NSGlassEffectView *g = [[NSClassFromString(@"NSGlassEffectView") alloc] initWithFrame:NSMakeRect(20, 20, 120, 80)]; g.cornerRadius = 20; [s addSubview:g];
        draw(s); OK(contrast(160, 60) > .9); OK(contrast(60, 60) < .15 && red(80, 60) > .5);   /* the stripes are gone under it, not beside it */
        OK(contrast(20, 21) > .3 && red(21, 21) == red(29, 21));   /* its corners are round: what is there is what was */
        OK(red(80, 20) > red(80, 60));                             /* lit from above */
        g.style = 1; draw(s); OK(contrast(60, 60) > .4);           /* the clear one lets them through */
        g.style = 0; g.tintColor = NSColor.blueColor; draw(s); OK(blue(80, 60) > .8 && red(80, 60) < .4);
        NSBox *back = [[NSBox alloc] initWithFrame:NSMakeRect(0, 0, 200, 120)]; back.boxType = NSBoxCustom; back.borderWidth = 0; back.fillColor = [NSColor colorWithRed:1 green:0 blue:0 alpha:1]; back.contentView = nil;
        NSButton *b = [NSButton buttonWithTitle:@"" target:nil action:nil]; b.frame = NSMakeRect(40, 40, 100, 24); [back addSubview:b]; draw(back);
        BOOL on = blue(41, 41) < .05 && [rep colorAtX:90 y:68].greenComponent > .2 && red(90, 68) - [rep colorAtX:90 y:68].greenComponent > .1;   /* a pill: the corner is the box's */
        const char *want = getenv("SCION_GLASS"); OK(on == (want && *want == '1'));
        /* a symbol in a flipped view is not mirrored: the panel of sidebar.left is at the left */
        NSImageRep *(^sym)(BOOL) = ^NSImageRep *(BOOL f) { NSBitmapImageRep *k = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:40 pixelsHigh:40 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            NSGraphicsContext *was = NSGraphicsContext.currentContext, *g = [NSGraphicsContext graphicsContextWithBitmapImageRep:k]; if (f) g = [NSGraphicsContext graphicsContextWithCGContext:g.CGContext flipped:YES]; [NSGraphicsContext setCurrentContext:g];
            [[NSImage imageWithSystemSymbolName:@"sidebar.left" accessibilityDescription:nil] drawInRect:NSMakeRect(0, 0, 40, 40) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil]; [NSGraphicsContext setCurrentContext:was]; return k; };
        for (int f = 0; f < 2; f++) { NSBitmapImageRep *k = (NSBitmapImageRep *)sym(f); OK([k colorAtX:9 y:20].alphaComponent > .5 && [k colorAtX:27 y:20].alphaComponent < .1); }
        /* a popover shows until it is closed, though nobody keeps it */
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 200, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; [w makeKeyAndOrderFront:nil]; __weak NSPopover *seen;
        @autoreleasepool { NSPopover *p = [NSPopover new]; NSViewController *c = [NSViewController new]; c.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 80, 40)]; p.contentViewController = c; p.contentSize = NSMakeSize(80, 40); [p showRelativeToRect:NSMakeRect(0, 0, 10, 10) ofView:w.contentView preferredEdge:1]; seen = p; }
        OK(seen.isShown); @autoreleasepool { [seen close]; } OK(!seen);
        puts(bad ? "GLASS: FAILED" : on ? "GLASS OK" : "GLASS OFF"); return bad != 0;
    }
}
