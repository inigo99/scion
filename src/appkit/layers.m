/* layers.m — the layers an app adds to a view's own (CALayer and its shape, gradient and text kinds), drawn by the window
 * compositor after what the view draws and before its subviews.
 * ponytail: painted again at every redraw, shadowPath is not looked at (the shadow is that of what the layer draws), no animation between two states (a layer is where it ends up);
 * a CAMetalLayer inside another layer is left to Metal. */
#import "internal.h"
#include <stdlib.h>
extern const CATransform3D CATransform3DIdentity;

@interface CALayer (MWDraw) - (void)_mwChanged; @property CATransform3D transform; @property CGAffineTransform affineTransform; - (CALayer *)mask; - (NSUInteger)maskedCorners; - (void)drawInContext:(CGContextRef)c; @end
@interface NSObject (MWLayerDelegate) - (void)drawLayer:(CALayer *)l inContext:(CGContextRef)c; @end

@implementation CALayer (MWDraw)
- (CATransform3D)transform { CATransform3D t = CATransform3DIdentity; NSValue *v = objc_getAssociatedObject(self, @selector(transform)); if (v) [v getValue:&t]; return t; }
- (void)setTransform:(CATransform3D)t { objc_setAssociatedObject(self, @selector(transform), [NSValue value:&t withObjCType:@encode(CATransform3D)], OBJC_ASSOCIATION_RETAIN); [self _mwChanged]; }
- (CGAffineTransform)affineTransform { CATransform3D t = self.transform; return CGAffineTransformMake(t.m11, t.m12, t.m21, t.m22, t.m41, t.m42); }
- (void)setAffineTransform:(CGAffineTransform)a { CATransform3D t = CATransform3DIdentity; t.m11 = a.a; t.m12 = a.b; t.m21 = a.c; t.m22 = a.d; t.m41 = a.tx; t.m42 = a.ty; self.transform = t; }
- (void)drawInContext:(CGContextRef)c { id d = self.delegate; if (![d isKindOfClass:[NSView class]] && [d respondsToSelector:@selector(drawLayer:inContext:)]) [d drawLayer:self inContext:c]; }
@end

@interface CAShapeLayer : CALayer { CGPathRef _path; CGColorRef _fill, _stroke; }
@property (nonatomic) CGFloat lineWidth, miterLimit, strokeStart, strokeEnd, lineDashPhase;
@property (nonatomic, copy) NSString *lineCap, *lineJoin, *fillRule; @property (nonatomic, copy) NSArray *lineDashPattern;
- (CGPathRef)path;
@end
@interface CAGradientLayer : CALayer @property (nonatomic, copy) NSArray *colors, *locations; @property (nonatomic) CGPoint startPoint, endPoint; @property (nonatomic, copy) NSString *type; @end
@interface CATextLayer : CALayer { id _font; CGColorRef _fg; }
@property (nonatomic, copy) id string; @property (nonatomic) CGFloat fontSize; @property (nonatomic, getter=isWrapped) BOOL wrapped; @property (nonatomic, copy) NSString *alignmentMode, *truncationMode;
@end

#define CG_PROP(get, set, type, ivar, keep, drop) - (type)get { return ivar; } - (void)set:(type)v { if (v) keep(v); if (ivar) drop(ivar); ivar = v; [self _mwChanged]; }
#define NUM(set, ivar) - (void)set:(CGFloat)v { ivar = v; [self _mwChanged]; }
#define COPIED(set, ivar, type) - (void)set:(type)v { if (v != ivar) { [ivar release]; ivar = [v copy]; } [self _mwChanged]; }
@implementation CAShapeLayer
- (instancetype)init { if ((self = [super init])) { _fill = CGColorCreateGenericRGB(0, 0, 0, 1); _lineWidth = 1; _miterLimit = 10; _strokeEnd = 1; _lineCap = @"butt"; _lineJoin = @"miter"; _fillRule = @"non-zero"; } return self; }
- (void)dealloc { if (_path) CGPathRelease(_path); if (_fill) CGColorRelease(_fill); if (_stroke) CGColorRelease(_stroke); [_lineCap release]; [_lineJoin release]; [_fillRule release]; [_lineDashPattern release]; [super dealloc]; }
- (CGPathRef)path { return _path; }
- (void)setPath:(CGPathRef)p { CGPathRef n = p ? CGPathCreateCopy(p) : NULL; if (_path) CGPathRelease(_path); _path = n; [self _mwChanged]; }
CG_PROP(fillColor, setFillColor, CGColorRef, _fill, CGColorRetain, CGColorRelease)
CG_PROP(strokeColor, setStrokeColor, CGColorRef, _stroke, CGColorRetain, CGColorRelease)
NUM(setLineWidth, _lineWidth) NUM(setStrokeStart, _strokeStart) NUM(setStrokeEnd, _strokeEnd) NUM(setLineDashPhase, _lineDashPhase)
COPIED(setLineCap, _lineCap, NSString *) COPIED(setLineJoin, _lineJoin, NSString *) COPIED(setFillRule, _fillRule, NSString *) COPIED(setLineDashPattern, _lineDashPattern, NSArray *)
/* the length of each subpath's pieces, to stroke only a part of it (a progress ring) */
typedef struct { CGPoint at, start; double len; } Walk;
static void walk(void *info, const CGPathElement *e) {
    Walk *w = info; const CGPoint *p = e->points;
    switch (e->type) {
    case kCGPathElementMoveToPoint: w->at = w->start = p[0]; break;
    case kCGPathElementAddLineToPoint: w->len += hypot(p[0].x - w->at.x, p[0].y - w->at.y); w->at = p[0]; break;
    case kCGPathElementCloseSubpath: w->len += hypot(w->start.x - w->at.x, w->start.y - w->at.y); w->at = w->start; break;
    default: {
        BOOL cubic = e->type == kCGPathElementAddCurveToPoint; CGPoint a = w->at, end = p[cubic ? 2 : 1];
        for (int i = 1; i <= 24; i++) {
            double t = i / 24., u = 1 - t; CGPoint q = cubic
                ? CGPointMake(u * u * u * a.x + 3 * u * u * t * p[0].x + 3 * u * t * t * p[1].x + t * t * t * end.x, u * u * u * a.y + 3 * u * u * t * p[0].y + 3 * u * t * t * p[1].y + t * t * t * end.y)
                : CGPointMake(u * u * a.x + 2 * u * t * p[0].x + t * t * end.x, u * u * a.y + 2 * u * t * p[0].y + t * t * end.y);
            w->len += hypot(q.x - w->at.x, q.y - w->at.y); w->at = q;
        }
    } }
}
- (void)drawInContext:(CGContextRef)c {
    if (!_path || CGPathIsEmpty(_path)) return;
    if (_fill && CGColorGetAlpha(_fill) > 0) {
        CGContextSetFillColorWithColor(c, _fill); CGContextBeginPath(c); CGContextAddPath(c, _path);
        if ([_fillRule isEqualToString:@"even-odd"]) CGContextEOFillPath(c); else CGContextFillPath(c);
    }
    if (!_stroke || _lineWidth <= 0 || _strokeEnd <= _strokeStart) return;
    CGContextSetStrokeColorWithColor(c, _stroke); CGContextSetLineWidth(c, _lineWidth); CGContextSetMiterLimit(c, _miterLimit);
    CGContextSetLineCap(c, [_lineCap isEqualToString:@"round"] ? kCGLineCapRound : [_lineCap isEqualToString:@"square"] ? kCGLineCapSquare : kCGLineCapButt);
    CGContextSetLineJoin(c, [_lineJoin isEqualToString:@"round"] ? kCGLineJoinRound : [_lineJoin isEqualToString:@"bevel"] ? kCGLineJoinBevel : kCGLineJoinMiter);
    CGFloat dash[16]; size_t n = 0; CGFloat phase = _lineDashPhase;
    if (_strokeStart > 0 || _strokeEnd < 1) {   /* one dash, as long as the part that shows (ponytail: it takes the place of the pattern) */
        Walk w = {{0, 0}, {0, 0}, 0}; CGPathApply(_path, &w, walk);
        dash[0] = (_strokeEnd - _strokeStart) * w.len; dash[1] = 2 * w.len + 1; phase = _strokeStart > 0 ? dash[0] + dash[1] - _strokeStart * w.len : 0; n = 2;
    } else for (NSNumber *d in _lineDashPattern) if (n < 16) dash[n++] = [d doubleValue];
    if (n) CGContextSetLineDash(c, phase, dash, n);
    CGContextBeginPath(c); CGContextAddPath(c, _path); CGContextStrokePath(c);
}
@end

@implementation CAGradientLayer
- (instancetype)init { if ((self = [super init])) { _startPoint = CGPointMake(.5, 0); _endPoint = CGPointMake(.5, 1); _type = @"axial"; } return self; }
- (void)dealloc { [_colors release]; [_locations release]; [_type release]; [super dealloc]; }
COPIED(setColors, _colors, NSArray *) COPIED(setLocations, _locations, NSArray *) COPIED(setType, _type, NSString *)
- (void)setStartPoint:(CGPoint)p { _startPoint = p; [self _mwChanged]; } - (void)setEndPoint:(CGPoint)p { _endPoint = p; [self _mwChanged]; }
/* ponytail: a conic one is drawn as an axial one */
- (void)drawInContext:(CGContextRef)c {
    NSUInteger n = [_colors count]; CGRect b = self.bounds;
    if (!n) return;
    CGFloat *at = NULL;
    if ([_locations count] == n) { at = malloc(n * sizeof *at); for (NSUInteger i = 0; i < n; i++) at[i] = [_locations[i] doubleValue]; }
    CGGradientRef g = CGGradientCreateWithColors(NULL, (CFArrayRef)_colors, at);
    CGPoint s = CGPointMake(b.origin.x + _startPoint.x * b.size.width, b.origin.y + _startPoint.y * b.size.height), e = CGPointMake(b.origin.x + _endPoint.x * b.size.width, b.origin.y + _endPoint.y * b.size.height);
    CGContextSaveGState(c); CGContextClipToRect(c, b);
    if ([_type isEqualToString:@"radial"]) CGContextDrawRadialGradient(c, g, s, 0, s, fmax(fabs(e.x - s.x), fabs(e.y - s.y)), 3);
    else CGContextDrawLinearGradient(c, g, s, e, 3);
    CGContextRestoreGState(c); CGGradientRelease(g); free(at);
}
@end

@implementation CATextLayer
- (instancetype)init { if ((self = [super init])) { _fontSize = 36; _fg = CGColorCreateGenericRGB(1, 1, 1, 1); _alignmentMode = @"natural"; _truncationMode = @"none"; } return self; }
- (void)dealloc { [_font release]; [_string release]; if (_fg) CGColorRelease(_fg); [_alignmentMode release]; [_truncationMode release]; [super dealloc]; }
- (CFTypeRef)font { return (CFTypeRef)_font; } - (void)setFont:(CFTypeRef)f { [(id)f retain]; [_font release]; _font = (id)f; [self _mwChanged]; }
CG_PROP(foregroundColor, setForegroundColor, CGColorRef, _fg, CGColorRetain, CGColorRelease)
NUM(setFontSize, _fontSize) COPIED(setString, _string, id) COPIED(setAlignmentMode, _alignmentMode, NSString *) COPIED(setTruncationMode, _truncationMode, NSString *)
- (void)setWrapped:(BOOL)w { _wrapped = w; [self _mwChanged]; }
- (void)drawInContext:(CGContextRef)c {
    BOOL rich = [_string isKindOfClass:[NSAttributedString class]]; NSString *t = rich ? [_string string] : _string;
    if (![t length]) return;
    NSFont *f = rich ? [_string attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] : nil; NSColor *k = rich ? [_string attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL] : nil;
    if (!f) f = [_font isKindOfClass:[NSString class]] ? [NSFont fontWithName:_font size:_fontSize] : [_font isKindOfClass:[NSFont class]] ? [NSFont fontWithName:[_font fontName] size:_fontSize] : nil;
    if (!f) f = [NSFont systemFontOfSize:_fontSize];
    if (!k) k = _fg ? [NSColor colorWithCGColor:_fg] : [NSColor whiteColor];
    NSTextAlignment a = [_alignmentMode isEqualToString:@"center"] ? NSTextAlignmentCenter : [_alignmentMode isEqualToString:@"right"] ? NSTextAlignmentRight : NSTextAlignmentLeft;
    /* from the top of the layer */
    CGRect b = self.bounds; NSSize z = _wrapped ? mw_text_size_wrapped(t, f, b.size.width) : mw_text_size(t, f);
    b.origin.y += [[NSGraphicsContext currentContext] isFlipped] ? 0 : b.size.height - z.height; b.size.height = z.height;
    mw_draw_text_in(t, b, f, k, a, [_truncationMode isEqualToString:@"none"] ? NSLineBreakByClipping : NSLineBreakByTruncatingTail, _wrapped, NO);
}
@end

/* contents: an NSImage or CGImage, where contentsGravity puts it */
static void draw_contents(CALayer *l, CGContextRef c) {
    id o = l.contents; CGRect b = l.bounds, r = b; NSString *g = l.contentsGravity;
    BOOL cg = [o isKindOfClass:NSClassFromString(@"_MWCGImage")];
    if (!cg && ![o isKindOfClass:[NSImage class]]) return;
    CGFloat k = l.contentsScale > 0 ? l.contentsScale : 1;
    CGSize s = cg ? CGSizeMake(CGImageGetWidth((CGImageRef)o) / k, CGImageGetHeight((CGImageRef)o) / k) : NSSizeToCGSize([(NSImage *)o size]);
    if (g && ![g isEqualToString:kCAGravityResize] && s.width > 0 && s.height > 0) {
        double x = b.size.width / s.width, y = b.size.height / s.height, f = [g isEqualToString:kCAGravityResizeAspect] ? fmin(x, y) : [g isEqualToString:kCAGravityResizeAspectFill] ? fmax(x, y) : 1;
        r = CGRectMake(CGRectGetMidX(b) - s.width * f / 2, CGRectGetMidY(b) - s.height * f / 2, s.width * f, s.height * f);
    }
    if (!cg) { mw_draw_image(o, r, nil, 1); return; }
    CGContextSaveGState(c);
    if ([[NSGraphicsContext currentContext] isFlipped]) { CGContextTranslateCTM(c, 0, 2 * r.origin.y + r.size.height); CGContextScaleCTM(c, 1, -1); }
    CGContextDrawImage(c, r, (CGImageRef)o);
    CGContextRestoreGState(c);
}
/* c is in the layer's own (bounds) coordinates. ponytail: a mask is a shape or a rounded box, not an image's alpha */
void mw_clip_to_layer(CALayer *l, CGContextRef c) {
    CALayer *m = [l mask];
    if (m) {
        CGPathRef p = [m isKindOfClass:[CAShapeLayer class]] ? [(CAShapeLayer *)m path] : NULL, box = NULL;
        CGRect f = m.frame, b = m.bounds;
        CGContextTranslateCTM(c, f.origin.x - b.origin.x, f.origin.y - b.origin.y);
        CGContextBeginPath(c);
        if (p) CGContextAddPath(c, p);
        else { CGFloat r = fmin(m.cornerRadius, fmin(b.size.width, b.size.height) / 2); box = CGPathCreateWithRoundedRect(b, r, r, NULL); CGContextAddPath(c, box); CGPathRelease(box); }
        if (p && [[(CAShapeLayer *)m fillRule] isEqualToString:@"even-odd"]) CGContextEOClip(c); else CGContextClip(c);
        CGContextTranslateCTM(c, b.origin.x - f.origin.x, b.origin.y - f.origin.y);
    }
}
@interface CALayer (MWShadow) @property float shadowOpacity; @property CGFloat shadowRadius; @property CGSize shadowOffset; @property CGColorRef shadowColor; @end
BOOL mw_layer_shadow(CALayer *l, CGContextRef c, BOOL flipped) {
    if (!l || l.shadowOpacity <= 0 || l.masksToBounds) return NO;
    CGColorRef k = l.shadowColor, t = k ? CGColorCreateCopyWithAlpha(k, CGColorGetAlpha(k) * fmin(l.shadowOpacity, 1)) : CGColorCreateGenericRGB(0, 0, 0, fmin(l.shadowOpacity, 1)); CGSize o = l.shadowOffset;
    CGContextSetShadowWithColor(c, CGSizeMake(o.width, flipped ? -o.height : o.height), l.shadowRadius * 2, t); CGColorRelease(t); return YES;
}
static void draw_layer(CALayer *l, CGContextRef c, CGFloat alpha, BOOL flipped);
void mw_draw_sublayers(CALayer *l, CGContextRef c, CGFloat alpha, BOOL flipped) {
    NSArray *subs = l.sublayers;
    if (![subs count]) return;
    subs = [subs sortedArrayUsingComparator:^NSComparisonResult(CALayer *a, CALayer *b) { return a.zPosition < b.zPosition ? NSOrderedAscending : a.zPosition > b.zPosition ? NSOrderedDescending : NSOrderedSame; }];
    NSGraphicsContext *was = [[NSGraphicsContext currentContext] retain];
    for (CALayer *s in subs) draw_layer(s, c, alpha, flipped);
    [NSGraphicsContext setCurrentContext:was]; [was release];
}
static void draw_layer(CALayer *l, CGContextRef c, CGFloat alpha, BOOL flipped) {
    if (l.isHidden || l.opacity <= 0 || [l isKindOfClass:[CAMetalLayer class]] || [l.delegate isKindOfClass:[NSView class]]) return;
    CGContextSaveGState(c); CGContextSetAlpha(c, alpha); BOOL shaded = mw_layer_shadow(l, c, flipped); if (shaded) { CGContextBeginTransparencyLayer(c, NULL); alpha = 1; }
    CGRect b = l.bounds; CGPoint a = l.anchorPoint, p = l.position; CGAffineTransform t = l.affineTransform;
    CGContextSaveGState(c);
    CGContextTranslateCTM(c, p.x, p.y);
    if (!CGAffineTransformIsIdentity(t)) CGContextConcatCTM(c, t);
    CGContextTranslateCTM(c, -a.x * b.size.width - b.origin.x, -a.y * b.size.height - b.origin.y);
    if (l.geometryFlipped) { CGContextTranslateCTM(c, 0, 2 * b.origin.y + b.size.height); CGContextScaleCTM(c, 1, -1); flipped = !flipped; }
    alpha *= l.opacity; CGContextSetAlpha(c, alpha);
    CGFloat r = fmin(l.cornerRadius, fmin(b.size.width, b.size.height) / 2);
    mw_clip_to_layer(l, c);
    if (l.masksToBounds) { CGPathRef box = CGPathCreateWithRoundedRect(b, r, r, NULL); CGContextBeginPath(c); CGContextAddPath(c, box); CGContextClip(c); CGPathRelease(box); }
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:c flipped:flipped]];
    if (l.backgroundColor) mw_fill_round(b, r, [NSColor colorWithCGColor:l.backgroundColor]);
    if (l.contents) draw_contents(l, c);
    CGContextSaveGState(c); [l drawInContext:c]; CGContextRestoreGState(c);
    mw_draw_sublayers(l, c, alpha, flipped);
    if (l.borderWidth > 0 && l.borderColor) mw_stroke_round(b, r, l.borderWidth, [NSColor colorWithCGColor:l.borderColor]);
    CGContextRestoreGState(c);
    if (shaded) CGContextEndTransparencyLayer(c); CGContextRestoreGState(c);
}
