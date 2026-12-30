/* glass.m — glass.h for the apps. Those that ask for it (NSGlassEffectView, SwiftUI's glassEffect) always get it; with SCION_GLASS=1 the standard controls of any app are made of it too. */
#import "internal.h"
#include "../glass.h"

extern CGGradientRef CGGradientCreateWithColorComponents(CGColorSpaceRef s, const CGFloat *k, const CGFloat *at, size_t n);   /* cgdraw.m */
BOOL mw_glass_on(void) { static int on = -1; if (on < 0) { const char *e = getenv("SCION_GLASS"); on = e && *e && strcmp(e, "0"); } return on; }

/* r, in the coordinates that are drawn in now; look as in glass.h */
void mw_glass(NSRect r, CGFloat radius, NSColor *tint, int look) {
    CGContextRef c = [NSGraphicsContext currentContext].CGContext; const uint8_t *data = c ? CGBitmapContextGetData(c) : NULL; if (!data || r.size.width < 1 || r.size.height < 1) return;
    long W = (long)CGBitmapContextGetWidth(c), H = (long)CGBitmapContextGetHeight(c), X, Y, n, o; CGAffineTransform m = CGContextGetCTM(c);
    CGRect d = CGRectApplyAffineTransform(r, m); float s = (float)sqrt(fabs(m.a * m.d - m.b * m.c)); NSColor *k = [tint colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
    float dye[4] = {(float)k.redComponent, (float)k.greenComponent, (float)k.blueComponent, (float)k.alphaComponent};
    uint32_t *out = glass_make(data, W, H, (long)CGBitmapContextGetBytesPerRow(c) * ((CGBitmapContextGetBitmapInfo(c) & kCGBitmapByteOrderMask) == kCGBitmapByteOrder32Little ? 1 : -1), (float)d.origin.x, (float)(H - CGRectGetMaxY(d)), (float)d.size.width, (float)d.size.height, (float)radius * s, s, mw_dark(), k ? dye : NULL, look, &X, &Y, &n, &o);
    if (!out) return;
    /* through the context, which has its clip and its opacity */
    NSData *bytes = [NSData dataWithBytesNoCopy:out length:(NSUInteger)(n * o * 4) freeWhenDone:YES]; CGDataProviderRef pr = CGDataProviderCreateWithCFData((CFDataRef)bytes); CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGImageRef img = CGImageCreate((size_t)n, (size_t)o, 8, 32, (size_t)n * 4, cs, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little, pr, NULL, false, kCGRenderingIntentDefault);
    CGContextSaveGState(c); CGContextConcatCTM(c, CGAffineTransformInvert(m)); CGContextSetInterpolationQuality(c, kCGInterpolationNone); CGContextDrawImage(c, CGRectMake(X, H - Y - o, n, o), img); CGContextRestoreGState(c);
    CGImageRelease(img); CGColorSpaceRelease(cs); CGDataProviderRelease(pr);
}
/* what the standard controls are drawn on: with the glass on, a pill of it, dyed when the control has a color of its own; else the flat one */
void mw_bezel(NSRect r, CGFloat radius, NSColor *fill, BOOL dyed, BOOL held) {
    if (!mw_glass_on()) {
        if (dyed || mw_dark()) mw_fill_round(r, radius, fill); else { mw_fill_round(r, radius, [NSColor colorWithWhite:1 alpha:fill.alphaComponent < .15 ? .5 : 1]); mw_stroke_round(NSInsetRect(r, .5, .5), radius, 1, [NSColor colorWithWhite:0 alpha:.18]); }   /* white, with an edge, on a light window */
        if (held) mw_fill_round(r, radius, [[NSColor labelColor] colorWithAlphaComponent:0.15]); return; }
    mw_glass(r, fmin(r.size.width, r.size.height) / 2, dyed ? fill : nil, held ? 2 : 0);
}
/* what is written on, or ticked, on glass: a sheet that lets some of what is under it through */
NSColor *mw_glass_paper(void) { return mw_dark() ? [NSColor colorWithWhite:0 alpha:.25] : [NSColor colorWithWhite:1 alpha:.6]; }
/* a group of controls: a pane set in the window */
void mw_glass_panel(NSRect r, CGFloat radius) { mw_fill_round(r, radius, [NSColor colorWithWhite:1 alpha:mw_dark() ? .05 : .38]); mw_stroke_round(NSInsetRect(r, .5, .5), radius, 1, [NSColor colorWithWhite:mw_dark() ? 1 : 0 alpha:mw_dark() ? .10 : .07]); }
/* for Swift, which does not pass a rectangle as C does */
void mw_glass_at(double x, double y, double w, double h, double radius, NSColor *tint, NSInteger look) { mw_glass(NSMakeRect(x, y, w, h), radius, tint, (int)look); }
/* the background of a window made of glass: a soft light of the accent color in two corners, for the glass to have something to show */
void mw_glass_backdrop(CGContextRef c, NSRect r, CGFloat alpha) {
    BOOL dark = mw_dark(); NSColor *a = [[NSColor controlAccentColor] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextSaveGState(c); CGContextClipToRect(c, r); CGContextSetFillColorWithColor(c, [[NSColor windowBackgroundColor] colorWithAlphaComponent:alpha].CGColor); CGContextFillRect(c, r);
    CGFloat R = a.redComponent, G = a.greenComponent, B = a.blueComponent, k = dark ? .26 : .20; struct { CGPoint at; CGFloat r, g, b; } glow[2] = {{{r.origin.x, NSMaxY(r)}, R, G, B}, {{NSMaxX(r), r.origin.y}, G * .5 + .5, B * .35 + .3, R * .5 + .5}};
    for (int i = 0; i < 2; i++) {
        CGFloat q[8] = {glow[i].r, glow[i].g, glow[i].b, k, glow[i].r, glow[i].g, glow[i].b, 0}; CGGradientRef g = CGGradientCreateWithColorComponents(cs, q, NULL, 2);
        CGContextDrawRadialGradient(c, g, glow[i].at, 0, glow[i].at, fmax(r.size.width, r.size.height) * .8, 0); CGGradientRelease(g);
    }
    CGColorSpaceRelease(cs); CGContextRestoreGState(c);
}
