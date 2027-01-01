/* draw.m — AppKit drawing on top of cgdraw.m: NSGraphicsContext, NSBezierPath, NSRectFill & co, text (rendered by the
 * host with GDI, drawn as alpha masks), NSImage / NSBitmapImageRep (decoded and encoded by the host with WIC), SF Symbol
 * stand-ins, and the window compositor: every view of a window is drawn into one bitmap (drawRect:, layer background,
 * corners and border), which the host shows, or which is blended over the window's CAMetalLayer when it has one. */
#import "internal.h"
#import <QuartzCore/CAMetalLayer.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>

/* ======================================================================= NSGraphicsContext */
/* NSCompositingOperation -> CGBlendMode (Clear..XOR are 0..10, the separable ones start at 14) */
CGBlendMode mw_blend_mode(NSCompositingOperation o) {
    return o == NSCompositingOperationClear ? kCGBlendModeClear : o == NSCompositingOperationCopy ? kCGBlendModeCopy
         : o >= NSCompositingOperationSourceIn && o <= NSCompositingOperationXOR ? (CGBlendMode)(kCGBlendModeSourceIn + o - NSCompositingOperationSourceIn)
         : o == NSCompositingOperationPlusDarker ? kCGBlendModePlusDarker : o == NSCompositingOperationPlusLighter ? kCGBlendModePlusLighter
         : o >= NSCompositingOperationMultiply && o <= NSCompositingOperationLuminosity ? (CGBlendMode)(kCGBlendModeMultiply + o - NSCompositingOperationMultiply)
         : kCGBlendModeNormal;
}
@implementation NSGraphicsContext { CGContextRef _cg; BOOL _flipped; id _keep; NSImageInterpolation _interp; NSCompositingOperation _op; }
static NSGraphicsContext *g_ctx;
static NSMutableArray *g_ctx_stack;
+ (NSGraphicsContext *)currentContext { return g_ctx; }
+ (void)setCurrentContext:(NSGraphicsContext *)c { [c retain]; [g_ctx release]; g_ctx = c; }
+ (NSGraphicsContext *)graphicsContextWithCGContext:(CGContextRef)c flipped:(BOOL)f {
    if (!c) return nil;
    NSGraphicsContext *g = [[[self alloc] init] autorelease];
    g->_cg = CGContextRetain(c); g->_flipped = f; g->_op = NSCompositingOperationSourceOver;
    return g;
}
+ (NSGraphicsContext *)graphicsContextWithBitmapImageRep:(NSBitmapImageRep *)b {
    CGContextRef c = [b _mwNewCGContext];
    NSGraphicsContext *g = [self graphicsContextWithCGContext:c flipped:NO];
    CGContextRelease(c);
    if (g) g->_keep = [b retain];
    return g;
}
+ (void)saveGraphicsState {
    if (!g_ctx_stack) g_ctx_stack = [[NSMutableArray alloc] init];
    [g_ctx_stack addObject:g_ctx ? (id)g_ctx : (id)[NSNull null]];
    [g_ctx saveGraphicsState];
}
+ (void)restoreGraphicsState {
    if (![g_ctx_stack count]) return;
    id c = [[g_ctx_stack lastObject] retain];
    [g_ctx_stack removeLastObject];
    [self setCurrentContext:c == [NSNull null] ? nil : c];
    [g_ctx restoreGraphicsState];
    [c release];
}
- (void)dealloc { CGContextRelease(_cg); [_keep release]; [super dealloc]; }
- (CGContextRef)CGContext { return _cg; }
- (void *)graphicsPort { return _cg; }
- (BOOL)isFlipped { return _flipped; }
- (BOOL)isDrawingToScreen { return _keep == nil; }
- (BOOL)shouldAntialias { return YES; }
- (void)setShouldAntialias:(BOOL)f { CGContextSetShouldAntialias(_cg, f); }
- (NSImageInterpolation)imageInterpolation { return _interp; }
- (void)setImageInterpolation:(NSImageInterpolation)i { _interp = i; CGContextSetInterpolationQuality(_cg, (CGInterpolationQuality)i); }
- (NSCompositingOperation)compositingOperation { return _op; }
- (void)setCompositingOperation:(NSCompositingOperation)o {
    _op = o;
    CGContextSetBlendMode(_cg, mw_blend_mode(o));
}
- (void)saveGraphicsState { CGContextSaveGState(_cg); }
- (void)restoreGraphicsState { CGContextRestoreGState(_cg); }
- (void)flushGraphics { }
@end
CGContextRef mw_cg(void) { return [g_ctx CGContext]; }

/* ======================================================================= NSBezierPath (a CGPath in user space) */
@implementation NSBezierPath { CGMutablePathRef _p; NSWindingRule _rule; CGFloat _dash[16], _dphase; int _nd; }
static CGFloat g_default_width = 1;
+ (NSBezierPath *)bezierPath { return [[[self alloc] init] autorelease]; }
+ (NSBezierPath *)bezierPathWithRect:(NSRect)r { NSBezierPath *p = [self bezierPath]; [p appendBezierPathWithRect:r]; return p; }
+ (NSBezierPath *)bezierPathWithOvalInRect:(NSRect)r { NSBezierPath *p = [self bezierPath]; [p appendBezierPathWithOvalInRect:r]; return p; }
+ (NSBezierPath *)bezierPathWithRoundedRect:(NSRect)r xRadius:(CGFloat)x yRadius:(CGFloat)y { NSBezierPath *p = [self bezierPath]; [p appendBezierPathWithRoundedRect:r xRadius:x yRadius:y]; return p; }
+ (void)fillRect:(NSRect)r { CGContextFillRect(mw_cg(), r); }
+ (void)strokeRect:(NSRect)r { [[self bezierPathWithRect:r] stroke]; }
+ (void)strokeLineFromPoint:(NSPoint)a toPoint:(NSPoint)b { NSBezierPath *p = [self bezierPath]; [p moveToPoint:a]; [p lineToPoint:b]; [p stroke]; }
+ (void)clipRect:(NSRect)r { CGContextClipToRect(mw_cg(), r); }
+ (void)setDefaultLineWidth:(CGFloat)w { g_default_width = w; }
+ (CGFloat)defaultLineWidth { return g_default_width; }
- (instancetype)init { if ((self = [super init])) { _p = CGPathCreateMutable(); _lineWidth = g_default_width; _miterLimit = 10; _flatness = 0.6; } return self; }
- (void)dealloc { CGPathRelease(_p); [super dealloc]; }
- (id)copyWithZone:(NSZone *)z {
    NSBezierPath *c = [[NSBezierPath alloc] init];
    CGPathAddPath(c->_p, NULL, _p);
    c.lineWidth = _lineWidth; c.miterLimit = _miterLimit; c.lineJoinStyle = _lineJoinStyle; c.lineCapStyle = _lineCapStyle; c->_rule = _rule;
    return c;
}
- (CGPathRef)CGPath { return _p; }
- (NSWindingRule)windingRule { return _rule; }
- (void)setWindingRule:(NSWindingRule)r { _rule = r; }
- (NSRect)bounds { return CGPathIsEmpty(_p) ? NSZeroRect : CGPathGetBoundingBox(_p); }
- (NSRect)controlPointBounds { return [self bounds]; }
- (BOOL)isEmpty { return CGPathIsEmpty(_p); }
static void count_el(void *info, const CGPathElement *e) { (*(NSInteger *)info)++; }
- (NSInteger)elementCount { NSInteger n = 0; CGPathApply(_p, &n, count_el); return n; }
static void nth_el(void *info, const CGPathElement *e) {
    struct { NSInteger left; NSPoint *p; NSBezierPathElement type; } *n = info;
    if (n->left--) return;
    int count = e->type == kCGPathElementAddCurveToPoint ? 3 : e->type == kCGPathElementAddQuadCurveToPoint ? 2 : e->type == kCGPathElementCloseSubpath ? 0 : 1;
    n->type = e->type == kCGPathElementMoveToPoint ? 0 : e->type == kCGPathElementAddLineToPoint ? 1 : e->type == kCGPathElementAddCurveToPoint ? 2 : e->type == kCGPathElementCloseSubpath ? 3 : 4;
    if (n->p) for (int i = 0; i < count; i++) n->p[i] = e->points[i];
}
- (NSBezierPathElement)elementAtIndex:(NSInteger)i associatedPoints:(NSPointArray)p {
    struct { NSInteger left; NSPoint *p; NSBezierPathElement type; } n = {i, p, 0};
    if (i < 0 || i >= self.elementCount) [NSException raise:NSRangeException format:@"-[NSBezierPath elementAtIndex:associatedPoints:]: there is no element %ld", (long)i];
    CGPathApply(_p, &n, nth_el); return n.type;
}
- (NSBezierPathElement)elementAtIndex:(NSInteger)i { return [self elementAtIndex:i associatedPoints:NULL]; }
- (NSPoint)currentPoint { return CGPathGetCurrentPoint(_p); }
- (void)moveToPoint:(NSPoint)p { CGPathMoveToPoint(_p, NULL, p.x, p.y); }
- (void)lineToPoint:(NSPoint)p { CGPathAddLineToPoint(_p, NULL, p.x, p.y); }
- (void)curveToPoint:(NSPoint)p controlPoint1:(NSPoint)a controlPoint2:(NSPoint)b { CGPathAddCurveToPoint(_p, NULL, a.x, a.y, b.x, b.y, p.x, p.y); }
- (void)relativeMoveToPoint:(NSPoint)p { NSPoint c = self.currentPoint; [self moveToPoint:NSMakePoint(c.x + p.x, c.y + p.y)]; }
- (void)relativeCurveToPoint:(NSPoint)p controlPoint1:(NSPoint)a controlPoint2:(NSPoint)b {
    NSPoint c = self.currentPoint;
    [self curveToPoint:NSMakePoint(c.x + p.x, c.y + p.y) controlPoint1:NSMakePoint(c.x + a.x, c.y + a.y) controlPoint2:NSMakePoint(c.x + b.x, c.y + b.y)];
}
- (void)relativeLineToPoint:(NSPoint)p { NSPoint c = self.currentPoint; [self lineToPoint:NSMakePoint(c.x + p.x, c.y + p.y)]; }
- (void)closePath { CGPathCloseSubpath(_p); }
- (void)removeAllPoints { CGPathRelease(_p); _p = CGPathCreateMutable(); }
- (void)appendBezierPath:(NSBezierPath *)o { CGPathAddPath(_p, NULL, o->_p); }
- (void)appendBezierPathWithRect:(NSRect)r { CGPathAddRect(_p, NULL, r); }
- (void)appendBezierPathWithOvalInRect:(NSRect)r { CGPathAddEllipseInRect(_p, NULL, r); }
- (void)appendBezierPathWithRoundedRect:(NSRect)r xRadius:(CGFloat)x yRadius:(CGFloat)y { CGPathAddRoundedRect(_p, NULL, r, x, y); }
- (void)appendBezierPathWithArcWithCenter:(NSPoint)c radius:(CGFloat)r startAngle:(CGFloat)a endAngle:(CGFloat)b clockwise:(BOOL)cw {
    CGPathAddArc(_p, NULL, c.x, c.y, r, a * M_PI / 180, b * M_PI / 180, cw);
}
- (void)appendBezierPathWithArcWithCenter:(NSPoint)c radius:(CGFloat)r startAngle:(CGFloat)a endAngle:(CGFloat)b {
    [self appendBezierPathWithArcWithCenter:c radius:r startAngle:a endAngle:b clockwise:NO];
}
- (void)appendBezierPathWithArcFromPoint:(NSPoint)a toPoint:(NSPoint)b radius:(CGFloat)r { CGPathAddArcToPoint(_p, NULL, a.x, a.y, b.x, b.y, r); }
- (void)appendBezierPathWithPoints:(NSPointArray)pts count:(NSInteger)n { for (NSInteger i = 0; i < n; i++) { if (i || CGPathIsEmpty(_p)) [self lineToPoint:pts[i]]; else [self moveToPoint:pts[i]]; } }
- (void)setLineDash:(const CGFloat *)d count:(NSInteger)n phase:(CGFloat)p { _nd = (int)MIN(MAX(d ? n : 0, 0), 16); if (_nd) memcpy(_dash, d, (size_t)_nd * sizeof *d); _dphase = p; }
- (void)getLineDash:(CGFloat *)d count:(NSInteger *)n phase:(CGFloat *)p { if (d) memcpy(d, _dash, (size_t)_nd * sizeof *d); if (n) *n = _nd; if (p) *p = _dphase; }
- (void)fill {
    CGContextRef c = mw_cg();
    CGContextBeginPath(c); CGContextAddPath(c, _p);
    if (_rule == NSWindingRuleEvenOdd) CGContextEOFillPath(c); else CGContextFillPath(c);
}
- (void)stroke {
    CGContextRef c = mw_cg();
    CGContextSaveGState(c);
    CGContextSetLineWidth(c, _lineWidth); CGContextSetLineCap(c, (CGLineCap)_lineCapStyle);
    CGContextSetLineJoin(c, (CGLineJoin)_lineJoinStyle); CGContextSetMiterLimit(c, _miterLimit); if (_nd) CGContextSetLineDash(c, _dphase, _dash, (size_t)_nd);
    CGContextBeginPath(c); CGContextAddPath(c, _p); CGContextStrokePath(c);
    CGContextRestoreGState(c);
}
- (void)addClip {
    CGContextRef c = mw_cg();
    CGContextBeginPath(c); CGContextAddPath(c, _p);
    if (_rule == NSWindingRuleEvenOdd) CGContextEOClip(c); else CGContextClip(c);
}
- (void)setClip { [self addClip]; } /* ponytail: intersects instead of replacing the clip */
- (BOOL)containsPoint:(NSPoint)p { return CGPathContainsPoint(_p, NULL, p, _rule == NSWindingRuleEvenOdd); }
- (void)transformUsingAffineTransform:(id)t { }
@end

void NSRectFill(NSRect r) { CGContextFillRect(mw_cg(), r); }
void NSRectFillList(const NSRect *r, NSInteger n) { CGContextFillRects(mw_cg(), r, (size_t)n); }
void NSRectFillUsingOperation(NSRect r, NSCompositingOperation op) {
    CGContextRef c = mw_cg();
    if (op == NSCompositingOperationClear) { CGContextClearRect(c, r); return; }
    CGContextSaveGState(c);
    CGContextSetBlendMode(c, op == NSCompositingOperationCopy ? kCGBlendModeCopy : kCGBlendModeNormal);
    CGContextFillRect(c, r);
    CGContextRestoreGState(c);
}
void NSFrameRectWithWidth(NSRect r, CGFloat w) {
    if (r.size.width <= 0 || r.size.height <= 0) return;
    NSRect s[4] = {{r.origin, {r.size.width, w}}, {{r.origin.x, NSMaxY(r) - w}, {r.size.width, w}},
                   {{r.origin.x, r.origin.y + w}, {w, r.size.height - 2 * w}}, {{NSMaxX(r) - w, r.origin.y + w}, {w, r.size.height - 2 * w}}};
    CGContextFillRects(mw_cg(), s, 4);
}
void NSFrameRect(NSRect r) { NSFrameRectWithWidth(r, 1); }
void NSRectClip(NSRect r) { CGContextClipToRect(mw_cg(), r); }
void NSRectClipList(const NSRect *r, NSInteger n) { CGContextClipToRects(mw_cg(), r, (size_t)n); }
void NSEraseRect(NSRect r) { CGContextRef c = mw_cg(); CGContextSaveGState(c); CGContextSetGrayFillColor(c, 1, 1); CGContextFillRect(c, r); CGContextRestoreGState(c); }
void mw_fill_round(NSRect r, CGFloat radius, NSColor *col) {
    CGContextRef c = mw_cg();
    if (!c || !col) return;
    CGContextSaveGState(c);
    CGContextSetFillColorWithColor(c, col.CGColor);
    CGPathRef p = CGPathCreateWithRoundedRect(r, radius, radius, NULL);
    CGContextBeginPath(c); CGContextAddPath(c, p); CGContextFillPath(c);
    CGPathRelease(p);
    CGContextRestoreGState(c);
}
void mw_stroke_round(NSRect r, CGFloat radius, CGFloat width, NSColor *col) {
    CGContextRef c = mw_cg();
    if (!c || !col || width <= 0) return;
    CGContextSaveGState(c);
    CGContextSetStrokeColorWithColor(c, col.CGColor); CGContextSetLineWidth(c, width);
    CGPathRef p = CGPathCreateWithRoundedRect(NSInsetRect(r, width / 2, width / 2), fmax(0, radius - width / 2), fmax(0, radius - width / 2), NULL);
    CGContextBeginPath(c); CGContextAddPath(c, p); CGContextStrokePath(c);
    CGPathRelease(p);
    CGContextRestoreGState(c);
}

/* ======================================================================= text */
static uint32_t css_weight(NSFont *f) {
    CGFloat w = f.weight;
    return w <= -0.6 ? 200 : w <= -0.3 ? 300 : w < 0.2 ? 400 : w < 0.28 ? 500 : w < 0.35 ? 600 : w < 0.5 ? 700 : 800;
}
static NSFont *font_or_default(NSFont *f) { return f ? f : [NSFont systemFontOfSize:[NSFont systemFontSize]]; }
static MwText text_desc(NSFont *f, const char *utf8, CGFloat scale) {
    MwText t = {0};
    t.font = [f.fontName UTF8String]; t.text = utf8; t.size = (float)(f.pointSize * scale); t.weight = css_weight(f);
    t.flags = f.isFixedPitch ? UI_TEXT_MONO : 0;
    return t;
}
/* width, ascent, descent in points at the primary screen's scale (cached: layout asks for the same strings often) */
static pthread_mutex_t g_measure_mu = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *g_measure_cache;
static uint64_t g_measure_gen;
void mw_draw_invalidate_measure_cache(void) {
    pthread_mutex_lock(&g_measure_mu);
    g_measure_gen++;
    [g_measure_cache removeAllObjects];
    pthread_mutex_unlock(&g_measure_mu);
}
static void measure(NSString *s, NSFont *f, CGFloat out[3]) {
    f = font_or_default(f);
    NSString *k = [NSString stringWithFormat:@"%@\x1f%g\x1f%u\x1f%@", f.fontName, f.pointSize, css_weight(f), s];
    pthread_mutex_lock(&g_measure_mu);
    uint64_t gen = g_measure_gen;
    NSArray *hit = [g_measure_cache[k] retain];
    pthread_mutex_unlock(&g_measure_mu);
    if (hit) { for (int i = 0; i < 3; i++) out[i] = [hit[i] doubleValue]; [hit release]; return; }
    CGFloat sc = mw_scale0();
    MwText t = text_desc(f, [s UTF8String], sc);
    if (ui(UI_TEXT, U(&t), 0, 0, 0, 0) != 1) { out[0] = [s length] * f.pointSize * 0.55; out[1] = f.pointSize * 0.95; out[2] = f.pointSize * 0.25; }
    else { out[0] = t.width / sc; out[1] = t.ascent / sc; out[2] = t.descent / sc; }
    NSArray *val = @[@(out[0]), @(out[1]), @(out[2])];
    pthread_mutex_lock(&g_measure_mu);
    if (g_measure_gen == gen) {
        if (!g_measure_cache) g_measure_cache = [[NSMutableDictionary alloc] init];
        else if ([g_measure_cache count] > 4000) [g_measure_cache removeAllObjects];
        g_measure_cache[k] = val;
    }
    pthread_mutex_unlock(&g_measure_mu);
}
static CGFloat width_of(NSString *s, NSFont *f) { CGFloat m[3]; measure(s, f, m); return m[0]; }
void mw_font_metrics(NSFont *f, CGFloat *ascent, CGFloat *descent) {
    CGFloat m[3]; measure(@"", f, m);
    if (ascent) *ascent = m[1];
    if (descent) *descent = m[2];
}
static CGFloat line_height(NSFont *f) { CGFloat a, d; mw_font_metrics(font_or_default(f), &a, &d); return a + d; }
static NSString *truncated(NSString *s, NSFont *f, CGFloat maxw) {
    if (width_of(s, f) <= maxw) return s;
    NSUInteger lo = 0, hi = [s length];
    while (lo < hi) { /* the longest prefix that fits with the ellipsis */
        NSUInteger mid = (lo + hi + 1) / 2;
        if (width_of([[s substringToIndex:mid] stringByAppendingString:@"…"], f) <= maxw) lo = mid; else hi = mid - 1;
    }
    return [[s substringToIndex:lo] stringByAppendingString:@"…"];
}
/* the lines a string breaks into: paragraphs at '\n', words wrapped greedily at maxw (> 0) */
static NSArray *text_lines(NSString *s, NSFont *f, CGFloat maxw, BOOL wrap, NSLineBreakMode lb) {
    NSMutableArray *out = [NSMutableArray array];
    BOOL trunc = lb == NSLineBreakByTruncatingTail || lb == NSLineBreakByTruncatingHead || lb == NSLineBreakByTruncatingMiddle;
    if ([s rangeOfString:@"\r"].length) s = [[s stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];   /* (old Macs' line ends) */
    for (NSString *para in [s componentsSeparatedByString:@"\n"]) {
        if (!wrap || maxw <= 0 || trunc || lb == NSLineBreakByClipping) {
            [out addObject:trunc && maxw > 0 ? truncated(para, f, maxw) : para];
            continue;
        }
        NSString *line = nil;
        for (NSString *word in [para componentsSeparatedByString:@" "]) {
            NSString *cand = line ? [NSString stringWithFormat:@"%@ %@", line, word] : word;
            if (line && width_of(cand, f) > maxw) { [out addObject:line]; line = word; }
            else line = cand;
        }
        [out addObject:line ? line : @""];
    }
    return out;
}
NSSize mw_text_size_wrapped(NSString *s, NSFont *f, CGFloat maxw) {
    f = font_or_default(f);
    NSArray *lines = text_lines(s ? s : @"", f, maxw, maxw > 0, NSLineBreakByWordWrapping);
    CGFloat w = 0;
    for (NSString *l in lines) w = fmax(w, width_of(l, f));
    return NSMakeSize(ceil(w), ceil(line_height(f) * [lines count]));
}
NSSize mw_text_size(NSString *s, NSFont *f) { return mw_text_size_wrapped(s, f, 0); }
/* s wrapped to w in at most `max` lines: the last one ends in an ellipsis when there is more */
NSString *mw_cut_lines(NSString *s, NSFont *f, CGFloat w, NSUInteger max) {
    f = font_or_default(f); NSArray *l = text_lines(s, f, w, YES, NSLineBreakByWordWrapping); if (!max || [l count] <= max) return s;
    NSString *rest = [[l subarrayWithRange:NSMakeRange(max - 1, [l count] - max + 1)] componentsJoinedByString:@" "];
    return [[[l subarrayWithRange:NSMakeRange(0, max - 1)] arrayByAddingObject:[text_lines(rest, f, w, NO, NSLineBreakByTruncatingTail) firstObject]] componentsJoinedByString:@"\n"];
}
static void free_data(void *info, const void *data, size_t size) { free((void *)data); }
/* one line with its baseline's left end at p (user space), upright and on whole device pixels, in col (NULL: the
 * context's fill color) */
void mw_draw_text_line(CGContextRef c, NSString *s, NSFont *f, CGColorRef col, CGPoint p) {
    if (!c || ![s length]) return;
    CGAffineTransform m = CGContextGetCTM(c);
    CGFloat sc = sqrt(fabs(m.a * m.d - m.b * m.c));
    if (sc <= 0) return;
    MwText t = text_desc(f, [s UTF8String], sc);
    if (ui(UI_TEXT, U(&t), 0, 0, 0, 0) != 1 || !t.w || !t.h) return;
    t.mask = malloc((size_t)t.w * t.h);
    ui(UI_TEXT, U(&t), 0, 0, 0, 0);
    CGPoint d = CGPointApplyAffineTransform(p, m);
    CGRect r = CGRectMake(round(d.x) - t.pad, round(d.y) - t.descent, t.w, t.h);
    CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, t.mask, (size_t)t.w * t.h, free_data);
    CGImageRef img = CGImageCreate(t.w, t.h, 8, 8, t.w, NULL, kCGImageAlphaOnly, dp, NULL, false, 0);
    CGContextSaveGState(c);
    _mwCGContextSetCTM(c, CGAffineTransformIdentity);
    if (col) CGContextSetFillColorWithColor(c, col);
    CGContextDrawImage(c, r, img);
    CGContextRestoreGState(c);
    CGImageRelease(img); CGDataProviderRelease(dp);
}
static void draw_line(CGContextRef c, NSString *s, NSFont *f, NSColor *col, CGPoint p) { mw_draw_text_line(c, s, f, (col ? col : [NSColor blackColor]).CGColor, p); }
CGFloat mw_text_width(NSString *s, NSFont *f) { return width_of(s, font_or_default(f)); }
/* ---------------------------------------------------------------- glyphs (CoreText / CGContextShowGlyphs)
 * A glyph here is its UTF-16 character: fonts map characters to themselves. Each glyph's coverage mask is rendered once per
 * font, size and scale and drawn upright with the context's fill color at the text-space position (text matrix, then CTM). */
void *_mwCGContextFont(CGContextRef c); void _mwCGContextSetFont(CGContextRef c, void *f);
@interface _MWGlyph : NSObject { @public CGImageRef img; uint32_t w, h, pad; float descent; } @end
@implementation _MWGlyph - (void)dealloc { CGImageRelease(img); [super dealloc]; } @end
static _MWGlyph *glyph_mask(NSFont *f, unichar g, CGFloat sc) {
    static NSMutableDictionary *cache;
    NSString *k = [NSString stringWithFormat:@"%@\x1f%g\x1f%u", f.fontName, f.pointSize * sc, (unsigned)g];
    _MWGlyph *m = cache[k];
    if (m) return m;
    m = [[[_MWGlyph alloc] init] autorelease];
    char u8[8] = {0}; NSString *ch = [NSString stringWithCharacters:&g length:1];
    strncpy(u8, [ch UTF8String] ?: "", 7);
    MwText t = text_desc(f, u8, sc);
    if (g > ' ' && ui(UI_TEXT, U(&t), 0, 0, 0, 0) == 1 && t.w && t.h) {
        t.mask = malloc((size_t)t.w * t.h);
        ui(UI_TEXT, U(&t), 0, 0, 0, 0);
        CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, t.mask, (size_t)t.w * t.h, free_data);
        m->img = CGImageCreate(t.w, t.h, 8, 8, t.w, NULL, kCGImageAlphaOnly, dp, NULL, false, 0);
        CGDataProviderRelease(dp);
        m->w = t.w; m->h = t.h; m->pad = t.pad; m->descent = t.descent;
    }
    if (!cache || [cache count] > 8000) { [cache release]; cache = [[NSMutableDictionary alloc] init]; }
    cache[k] = m;
    return m;
}
static void draw_glyphs(CGContextRef c, NSFont *f, const CGGlyph *gl, const CGPoint *pos, size_t n) {
    if (!c || !n) return;
    f = font_or_default(f);
    CGAffineTransform tm = CGContextGetTextMatrix(c), m = CGAffineTransformConcat(tm, CGContextGetCTM(c));
    CGFloat sc = sqrt(fabs(m.a * m.d - m.b * m.c));
    if (sc <= 0) return;
    CGContextSaveGState(c);
    CGAffineTransform ctm = CGContextGetCTM(c); BOOL one = _mwCGContextShaded(c);   /* (one shadow for them all) */
    _mwCGContextSetCTM(c, CGAffineTransformIdentity);
    for (size_t i = 0; i < n; i++) {
        _MWGlyph *g = glyph_mask(f, gl[i], sc);
        if (!g->img) continue;
        CGPoint d = CGPointApplyAffineTransform(CGPointApplyAffineTransform(pos[i], tm), ctm);
        CGContextDrawImage(c, CGRectMake(round(d.x) - g->pad, round(d.y) - g->descent, g->w, g->h), g->img);
    }
    if (one) CGContextEndTransparencyLayer(c);
    CGContextRestoreGState(c);
}
static CGFloat glyph_advance(NSFont *f, CGGlyph g) { return width_of([NSString stringWithCharacters:&g length:1], font_or_default(f)); }
@implementation NSFont (MWGlyphs)
- (void)getAdvancements:(NSSizeArray)adv forGlyphs:(const NSGlyph *)g count:(NSUInteger)n { for (NSUInteger i = 0; i < n; i++) adv[i] = NSMakeSize(glyph_advance(self, (CGGlyph)g[i]), 0); }
- (void)getAdvancements:(NSSizeArray)adv forCGGlyphs:(const CGGlyph *)g count:(NSUInteger)n { for (NSUInteger i = 0; i < n; i++) adv[i] = NSMakeSize(glyph_advance(self, g[i]), 0); }
- (NSSize)advancementForGlyph:(NSGlyph)g { return NSMakeSize(glyph_advance(self, (CGGlyph)g), 0); }
- (NSSize)advancementForCGGlyph:(CGGlyph)g { return NSMakeSize(glyph_advance(self, g), 0); }
- (NSRect)boundingRectForGlyph:(NSGlyph)g { CGFloat a, d; mw_font_metrics(self, &a, &d); return NSMakeRect(0, -d, glyph_advance(self, (CGGlyph)g), a + d); }
- (NSRect)boundingRectForCGGlyph:(CGGlyph)g { return [self boundingRectForGlyph:g]; }
- (NSGlyph)glyphWithName:(NSString *)n { return [n length] == 1 ? [n characterAtIndex:0] : 0; }
- (void)set { _mwCGContextSetFont(mw_cg(), self); }
- (void)setInContext:(NSGraphicsContext *)c { _mwCGContextSetFont((CGContextRef)[c CGContext], self); }
@end
/* CoreText on NSFont (CTFontRef is toll-free bridged with NSFont, as on macOS); layout is in coretext.m */
CTFontRef CTFontCreateWithName(CFStringRef n, CGFloat size, const CGAffineTransform *m) {
    if (size <= 0) size = 12;
    NSFont *f = n ? [NSFont fontWithName:(NSString *)n size:size] : nil;
    if (!f) f = [(NSString *)n rangeOfString:@"Mono"].location != NSNotFound || [(NSString *)n rangeOfString:@"Menlo"].location != NSNotFound || [(NSString *)n rangeOfString:@"Courier"].location != NSNotFound
        ? [NSFont userFixedPitchFontOfSize:size] : [NSFont systemFontOfSize:size];
    return (CTFontRef)[f retain];
}
CTFontRef CTFontCreateWithFontDescriptor(CTFontDescriptorRef d, CGFloat size, const CGAffineTransform *m) { return (CTFontRef)[[NSFont fontWithDescriptor:(NSFontDescriptor *)d size:size] ?: [NSFont systemFontOfSize:size] retain]; }
CTFontRef CTFontCreateCopyWithAttributes(CTFontRef f, CGFloat size, const CGAffineTransform *m, CTFontDescriptorRef d) {
    NSFontDescriptor *fd = d ? [[(NSFont *)f fontDescriptor] fontDescriptorByAddingAttributes:[(NSFontDescriptor *)d fontAttributes]] : [(NSFont *)f fontDescriptor];
    return (CTFontRef)[[NSFont fontWithDescriptor:fd size:size > 0 ? size : [(NSFont *)f pointSize]] ?: (NSFont *)f retain];
}
CTFontRef CTFontCreateForString(CTFontRef f, CFStringRef s, CFRange r) { return (CTFontRef)[(NSFont *)f retain]; } /* every character is "in" every font */
CTFontRef CTFontCreateUIFontForLanguage(CTFontUIFontType type, CGFloat size, CFStringRef lang) {
    CGFloat s = size > 0 ? size : type == kCTFontUIFontSmallSystem || type == kCTFontUIFontSmallEmphasizedSystem || type == kCTFontUIFontToolTip ? 11
              : type == kCTFontUIFontMiniSystem || type == kCTFontUIFontMiniEmphasizedSystem ? 9 : 13;
    NSFont *f = type == kCTFontUIFontUserFixedPitch ? [NSFont userFixedPitchFontOfSize:s]
              : type == kCTFontUIFontEmphasizedSystem || type == kCTFontUIFontSmallEmphasizedSystem || type == kCTFontUIFontMiniEmphasizedSystem
                || type == kCTFontUIFontEmphasizedSystemDetail || type == kCTFontUIFontAlertHeader ? [NSFont boldSystemFontOfSize:s]
              : type == kCTFontUIFontUser ? [NSFont userFontOfSize:s] : [NSFont systemFontOfSize:s];
    return (CTFontRef)[f retain];
}
CFCharacterSetRef CTFontCopyCharacterSet(CTFontRef f) {
    NSMutableCharacterSet *cs = [[NSMutableCharacterSet alloc] init];
    [cs addCharactersInRange:NSMakeRange(0x20, 0xD800 - 0x20)]; [cs addCharactersInRange:NSMakeRange(0xE000, 0x10000 - 0xE000)];
    return (CFCharacterSetRef)cs;
}
bool CTFontGetGlyphsForCharacters(CTFontRef f, const UniChar ch[], CGGlyph g[], CFIndex n) { for (CFIndex i = 0; i < n; i++) g[i] = ch[i]; return true; }
double CTFontGetAdvancesForGlyphs(CTFontRef f, CTFontOrientation orientation, const CGGlyph g[], CGSize *adv, CFIndex n) {
    double total = 0;
    for (CFIndex i = 0; i < n; i++) { CGFloat a = glyph_advance((NSFont *)f, g[i]); if (adv) adv[i] = CGSizeMake(a, 0); total += a; }
    return total;
}
CGRect CTFontGetBoundingRectsForGlyphs(CTFontRef f, CTFontOrientation o, const CGGlyph g[], CGRect *rects, CFIndex n) {
    CGRect all = CGRectNull;
    for (CFIndex i = 0; i < n; i++) { CGRect r = [(NSFont *)f boundingRectForGlyph:g[i]]; if (rects) rects[i] = r; all = CGRectUnion(all, r); }
    return all;
}
CGFloat CTFontGetAscent(CTFontRef f) { CGFloat a, d; mw_font_metrics((NSFont *)f, &a, &d); return a; }
CGFloat CTFontGetDescent(CTFontRef f) { CGFloat a, d; mw_font_metrics((NSFont *)f, &a, &d); return d; }
CGFloat CTFontGetLeading(CTFontRef f) { return 0; }
CGFloat CTFontGetSize(CTFontRef f) { return [(NSFont *)f pointSize]; }
CGFloat CTFontGetCapHeight(CTFontRef f) { return [(NSFont *)f capHeight]; }
CGFloat CTFontGetXHeight(CTFontRef f) { return [(NSFont *)f xHeight]; }
CGFloat CTFontGetUnderlinePosition(CTFontRef f) { return -CTFontGetDescent(f) / 2; }
CGFloat CTFontGetUnderlineThickness(CTFontRef f) { return 1; }
CFStringRef CTFontCopyPostScriptName(CTFontRef f) { return (CFStringRef)[[(NSFont *)f fontName] copy]; }
CFStringRef CTFontCopyFamilyName(CTFontRef f) { return (CFStringRef)[[(NSFont *)f familyName] copy]; }
CFStringRef CTFontCopyFullName(CTFontRef f) { return (CFStringRef)[[(NSFont *)f displayName] copy]; }
CFStringRef CTFontCopyDisplayName(CTFontRef f) { return (CFStringRef)[[(NSFont *)f displayName] copy]; }
void CTFontDrawGlyphs(CTFontRef f, const CGGlyph g[], const CGPoint pos[], size_t n, CGContextRef c) { draw_glyphs(c, (NSFont *)f, g, pos, n); }
void CGContextShowGlyphsAtPositions(CGContextRef c, const CGGlyph *g, const CGPoint *pos, size_t n) { draw_glyphs(c, _mwCGContextFont(c), g, pos, n); }
void CGContextShowGlyphsWithAdvances(CGContextRef c, const CGGlyph *g, const CGSize *adv, size_t n) {
    if (!c || !n) return;
    CGPoint *pos = malloc(n * sizeof *pos), p = CGPointZero;  /* text space, from the text position (the matrix's translation) */
    for (size_t i = 0; i < n; i++) { pos[i] = p; p.x += adv[i].width; p.y += adv[i].height; }
    draw_glyphs(c, _mwCGContextFont(c), g, pos, n);
    CGPoint end = CGPointApplyAffineTransform(p, CGContextGetTextMatrix(c));
    CGContextSetTextPosition(c, end.x, end.y);
    free(pos);
}
void CGContextShowGlyphs(CGContextRef c, const CGGlyph *g, size_t n) {
    CGSize *adv = malloc((n ? n : 1) * sizeof *adv);
    for (size_t i = 0; i < n; i++) adv[i] = CGSizeMake(glyph_advance(_mwCGContextFont(c), g[i]), 0);
    CGContextShowGlyphsWithAdvances(c, g, adv, n);
    free(adv);
}

void mw_draw_text_in(NSString *s, NSRect r, NSFont *f, NSColor *col, NSTextAlignment a, NSLineBreakMode lb, BOOL wrap, BOOL vcenter) {
    CGContextRef c = mw_cg();
    if (!c || ![s length]) return;
    f = font_or_default(f);
    BOOL flipped = [[NSGraphicsContext currentContext] isFlipped];
    NSArray *lines = text_lines(s, f, r.size.width, wrap, lb);
    CGFloat asc, desc; mw_font_metrics(f, &asc, &desc);
    CGFloat lh = asc + desc, block = lh * [lines count], top = vcenter ? (r.size.height - block) / 2 : 0;
    for (NSUInteger i = 0; i < [lines count]; i++) {
        NSString *l = lines[i];
        CGFloat w = width_of(l, f), x = r.origin.x;
        if (a == NSTextAlignmentCenter) x += (r.size.width - w) / 2;
        else if (a == NSTextAlignmentRight) x += r.size.width - w;
        CGFloat down = top + asc + lh * i; /* from the top of the rect to this baseline */
        draw_line(c, l, f, col, CGPointMake(x, flipped ? r.origin.y + down : NSMaxY(r) - down));
    }
}
typedef struct { NSFont *font; NSColor *color; NSParagraphStyle *style; } Attrs;
static Attrs attrs(NSDictionary *a) {
    Attrs t = {a[NSFontAttributeName], a[NSForegroundColorAttributeName], a[NSParagraphStyleAttributeName]};
    if (!t.font) t.font = [NSFont fontWithName:@"Helvetica" size:12];
    if (!t.color) t.color = [NSColor blackColor];
    return t;
}
static void draw_at(NSString *s, NSPoint p, NSDictionary *a) {
    Attrs t = attrs(a);
    NSSize sz = mw_text_size(s, t.font);
    BOOL flipped = [[NSGraphicsContext currentContext] isFlipped];
    NSRect r = NSMakeRect(p.x, flipped ? p.y : p.y, sz.width + 1, sz.height); /* the origin is the top-left (flipped) or bottom-left */
    mw_draw_text_in(s, r, t.font, t.color, t.style ? t.style.alignment : NSTextAlignmentLeft, NSLineBreakByClipping, NO, NO);
}
static void draw_in(NSString *s, NSRect r, NSDictionary *a) {
    Attrs t = attrs(a);
    NSLineBreakMode lb = t.style ? t.style.lineBreakMode : NSLineBreakByWordWrapping;
    mw_draw_text_in(s, r, t.font, t.color, t.style ? t.style.alignment : NSTextAlignmentLeft, lb, YES, NO);
}
static NSRect bounding(NSString *s, NSSize size, NSStringDrawingOptions o, NSDictionary *a) {
    Attrs t = attrs(a);
    NSSize z = (o & NSStringDrawingUsesLineFragmentOrigin) ? mw_text_size_wrapped(s, t.font, size.width) : mw_text_size(s, t.font);
    return NSMakeRect(0, 0, z.width, z.height);
}
#define SHADED(...) NSShadow *sh = a[NSShadowAttributeName]; if (sh) { [NSGraphicsContext saveGraphicsState]; [sh set]; CGContextBeginTransparencyLayer(mw_cg(), NULL); } __VA_ARGS__; if (sh) { CGContextEndTransparencyLayer(mw_cg()); [NSGraphicsContext restoreGraphicsState]; }
@implementation NSString (AppKitDrawing)
- (NSSize)sizeWithAttributes:(NSDictionary *)a { return mw_text_size(self, attrs(a).font); }
- (void)drawAtPoint:(NSPoint)p withAttributes:(NSDictionary *)a { SHADED(draw_at(self, p, a)) }
- (void)drawInRect:(NSRect)r withAttributes:(NSDictionary *)a { SHADED(draw_in(self, r, a)) }
- (NSRect)boundingRectWithSize:(NSSize)s options:(NSStringDrawingOptions)o attributes:(NSDictionary *)a { return bounding(self, s, o, a); }
- (NSRect)boundingRectWithSize:(NSSize)s options:(NSStringDrawingOptions)o attributes:(NSDictionary *)a context:(id)c { return bounding(self, s, o, a); }
- (void)drawWithRect:(NSRect)r options:(NSStringDrawingOptions)o attributes:(NSDictionary *)a { SHADED(draw_in(self, r, a)) }
- (void)drawWithRect:(NSRect)r options:(NSStringDrawingOptions)o attributes:(NSDictionary *)a context:(id)c { SHADED(draw_in(self, r, a)) }
@end
@implementation NSMutableAttributedString (AppKitAdditions)
/* each run keeps the rest of its paragraph style */
- (void)setAlignment:(NSTextAlignment)a range:(NSRange)r {
    for (NSUInteger i = r.location; i < NSMaxRange(r);) {
        NSRange run; NSParagraphStyle *was = [self attribute:NSParagraphStyleAttributeName atIndex:i longestEffectiveRange:&run inRange:r];
        NSMutableParagraphStyle *p = was ? [was mutableCopy] : [[NSMutableParagraphStyle alloc] init];
        p.alignment = a; [self addAttribute:NSParagraphStyleAttributeName value:p range:run]; [p release];
        i = NSMaxRange(run);
    }
}
- (void)fixAttributesInRange:(NSRange)r { }
@end
/* attributed strings keep their runs: laid out by coretext.m */
@implementation NSAttributedString (AppKitDrawing)
- (NSSize)size { return mw_attr_size(self, 0); }
- (void)drawAtPoint:(NSPoint)p { NSSize z = mw_attr_size(self, 0); mw_attr_draw(self, NSMakeRect(p.x, p.y, z.width + 1, z.height), NO); }
- (void)drawInRect:(NSRect)r { mw_attr_draw(self, r, YES); }
static NSRect attr_bounding(NSAttributedString *s, NSSize size, NSStringDrawingOptions o) {
    NSSize z = mw_attr_size(s, (o & NSStringDrawingUsesLineFragmentOrigin) ? size.width : 0);
    return NSMakeRect(0, 0, z.width, z.height);
}
- (NSRect)boundingRectWithSize:(NSSize)s options:(NSStringDrawingOptions)o { return attr_bounding(self, s, o); }
- (NSRect)boundingRectWithSize:(NSSize)s options:(NSStringDrawingOptions)o context:(id)c { return attr_bounding(self, s, o); }
- (void)drawWithRect:(NSRect)r options:(NSStringDrawingOptions)o { mw_attr_draw(self, r, (o & NSStringDrawingUsesLineFragmentOrigin) != 0); }
- (void)drawWithRect:(NSRect)r options:(NSStringDrawingOptions)o context:(id)c { mw_attr_draw(self, r, (o & NSStringDrawingUsesLineFragmentOrigin) != 0); }
@end
/* ======================================================================= images */
@implementation NSImageRep
- (BOOL)draw { return NO; }
- (BOOL)drawInRect:(NSRect)r {   /* what -draw paints at its own size, made to fit */
    CGContextRef c = mw_cg(); NSSize s = self.size; if (!c || s.width <= 0 || s.height <= 0) return NO;
    CGContextSaveGState(c); CGContextTranslateCTM(c, r.origin.x, r.origin.y); CGContextScaleCTM(c, r.size.width / s.width, r.size.height / s.height); BOOL ok = [self draw]; CGContextRestoreGState(c); return ok;
}
- (BOOL)drawAtPoint:(NSPoint)p { return [self drawInRect:NSMakeRect(p.x, p.y, self.size.width, self.size.height)]; }
- (BOOL)hasAlpha { return YES; }
- (NSInteger)bitsPerSample { return 8; }
@end
/* pixels: 8 bits per sample, RGBA (or RGB / gray), alpha premultiplied and last, like AppKit's default */
@implementation NSBitmapImageRep { unsigned char *_data; NSInteger _bpr, _bpp, _spp, _bps; BOOL _owns, _alpha; CGImageRef _cg; }
- (instancetype)initWithBitmapDataPlanes:(unsigned char **)planes pixelsWide:(NSInteger)w pixelsHigh:(NSInteger)h bitsPerSample:(NSInteger)bps
    samplesPerPixel:(NSInteger)spp hasAlpha:(BOOL)a isPlanar:(BOOL)p colorSpaceName:(NSString *)cs bytesPerRow:(NSInteger)bpr bitsPerPixel:(NSInteger)bpp {
    if (!(self = [super init])) return nil;
    if (w <= 0 || h <= 0 || p) { [self release]; return nil; }
    self.pixelsWide = w; self.pixelsHigh = h; self.size = NSMakeSize(w, h);
    _spp = spp; _bps = bps ? bps : 8; _alpha = a; _bpp = bpp ? bpp : _bps * spp; _bpr = bpr ? bpr : (w * _bpp + 7) / 8;
    if (planes && planes[0]) _data = planes[0];
    else { _data = calloc((size_t)(_bpr * h), 1); _owns = YES; }
    return self;
}
- (instancetype)initWithBitmapDataPlanes:(unsigned char **)planes pixelsWide:(NSInteger)w pixelsHigh:(NSInteger)h bitsPerSample:(NSInteger)bps
    samplesPerPixel:(NSInteger)spp hasAlpha:(BOOL)a isPlanar:(BOOL)p colorSpaceName:(NSString *)cs bitmapFormat:(NSBitmapFormat)f
    bytesPerRow:(NSInteger)bpr bitsPerPixel:(NSInteger)bpp {
    return [self initWithBitmapDataPlanes:planes pixelsWide:w pixelsHigh:h bitsPerSample:bps samplesPerPixel:spp hasAlpha:a isPlanar:p colorSpaceName:cs bytesPerRow:bpr bitsPerPixel:bpp];
}
- (instancetype)_mwInitWidth:(size_t)w height:(size_t)h {
    return [self initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)w pixelsHigh:(NSInteger)h bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                                 isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:32];
}
/* host pixels (BGRA premultiplied) -> RGBA premultiplied */
- (instancetype)_mwInitBGRA:(const uint8_t *)px width:(size_t)w height:(size_t)h {
    if (!(self = [self _mwInitWidth:w height:h])) return nil;
    for (size_t i = 0, n = w * h; i < n; i++) { _data[i * 4] = px[i * 4 + 2]; _data[i * 4 + 1] = px[i * 4 + 1]; _data[i * 4 + 2] = px[i * 4]; _data[i * 4 + 3] = px[i * 4 + 3]; }
    return self;
}
- (instancetype)initWithCGImage:(CGImageRef)i {
    if (!i || !(self = [self _mwInitWidth:CGImageGetWidth(i) height:CGImageGetHeight(i)])) { [self release]; return nil; }
    CGContextRef c = [self _mwNewCGContext];
    CGContextSetBlendMode(c, kCGBlendModeCopy);
    CGContextDrawImage(c, CGRectMake(0, 0, CGImageGetWidth(i), CGImageGetHeight(i)), i);
    CGContextRelease(c);
    return self;
}
- (instancetype)initWithData:(NSData *)d {
    MwImage img = {0};
    if (!d || ui(UI_IMAGE_DECODE, U([d bytes]), [d length], U(&img), 0, 0) != 1) {   /* (on Linux the host reads no GIF) */
        [self release]; MWGif *g = [[[MWGif alloc] initWithData:d] autorelease]; return [[g frameAt:0] retain];
    }
    self = [self _mwInitBGRA:img.pixels width:img.w height:img.h];
    ui(UI_FREE, U(img.pixels), 0, 0, 0, 0);
    return self;
}
+ (instancetype)imageRepWithData:(NSData *)d { return [[[self alloc] initWithData:d] autorelease]; }
+ (NSArray *)imageRepsWithData:(NSData *)d { id r = [self imageRepWithData:d]; return r ? @[r] : @[]; }
+ (instancetype)imageRepWithContentsOfFile:(NSString *)f { return [self imageRepWithData:[NSData dataWithContentsOfFile:f]]; }
- (instancetype)initForIncrementalLoad { return [self _mwInitWidth:1 height:1]; }
- (void)dealloc { if (_owns) free(_data); CGImageRelease(_cg); [super dealloc]; }
- (unsigned char *)bitmapData { return _data; }
- (NSInteger)bytesPerRow { return _bpr; }
- (NSInteger)bitsPerPixel { return _bpp; }
- (NSInteger)samplesPerPixel { return _spp; }
- (NSInteger)bitsPerSample { return _bps; }
- (BOOL)hasAlpha { return _alpha; }
- (BOOL)isPlanar { return NO; }
- (NSBitmapFormat)bitmapFormat { return 0; }
- (uint32_t)_mwInfo { return _spp == 1 ? kCGImageAlphaNone : _alpha ? kCGImageAlphaPremultipliedLast : _bpp == 32 ? kCGImageAlphaNoneSkipLast : kCGImageAlphaNone; }
- (CGContextRef)_mwNewCGContext {
    CGColorSpaceRef cs = _spp == 1 ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(_data, (size_t)self.pixelsWide, (size_t)self.pixelsHigh, (size_t)_bps, (size_t)_bpr, cs, [self _mwInfo]);
    CGColorSpaceRelease(cs);
    if (c && (self.size.width != self.pixelsWide || self.size.height != self.pixelsHigh)) /* points -> pixels */
        CGContextScaleCTM(c, self.pixelsWide / self.size.width, self.pixelsHigh / self.size.height);
    return c;
}
- (CGImageRef)CGImage { /* a snapshot of the pixels as they are now */
    CGImageRelease(_cg);
    NSData *d = [[NSData alloc] initWithBytes:_data length:(NSUInteger)(_bpr * self.pixelsHigh)];
    CGDataProviderRef p = CGDataProviderCreateWithCFData((CFTypeRef)d);
    CGColorSpaceRef cs = _spp == 1 ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB();
    _cg = CGImageCreate((size_t)self.pixelsWide, (size_t)self.pixelsHigh, (size_t)_bps, (size_t)_bpp, (size_t)_bpr, cs, [self _mwInfo], p, NULL, true, 0);
    CGColorSpaceRelease(cs); CGDataProviderRelease(p); [d release];
    return _cg;
}
- (NSColor *)colorAtX:(NSInteger)x y:(NSInteger)y {
    if (x < 0 || y < 0 || x >= self.pixelsWide || y >= self.pixelsHigh || _bps != 8) return nil;
    const uint8_t *p = _data + y * _bpr + x * (_bpp / 8);
    if (_spp < 3) return [NSColor colorWithWhite:p[0] / 255.0 alpha:_alpha ? p[1] / 255.0 : 1];
    CGFloat a = _alpha ? p[3] / 255.0 : 1, k = a > 0 ? 1 / a : 0;
    return [NSColor colorWithRed:p[0] / 255.0 * k green:p[1] / 255.0 * k blue:p[2] / 255.0 * k alpha:a];
}
- (void)setColor:(NSColor *)c atX:(NSInteger)x y:(NSInteger)y {
    if (x < 0 || y < 0 || x >= self.pixelsWide || y >= self.pixelsHigh || _bps != 8 || _spp < 3) return;
    uint8_t *p = _data + y * _bpr + x * (_bpp / 8);
    CGFloat r, g, b, a; [c getRed:&r green:&g blue:&b alpha:&a];
    if (!_alpha) a = 1;
    p[0] = (uint8_t)lround(r * a * 255); p[1] = (uint8_t)lround(g * a * 255); p[2] = (uint8_t)lround(b * a * 255);
    if (_alpha) p[3] = (uint8_t)lround(a * 255);
}
/* encoded by the host (WIC) from BGRA premultiplied */
- (NSData *)representationUsingType:(NSBitmapImageFileType)t properties:(NSDictionary *)props {
    size_t w = (size_t)self.pixelsWide, h = (size_t)self.pixelsHigh;
    uint8_t *px = malloc(w * h * 4);
    for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) {
        const uint8_t *s = _data + y * _bpr + x * (_bpp / 8);
        uint8_t *d = px + (y * w + x) * 4;
        if (_spp < 3) { d[0] = d[1] = d[2] = s[0]; d[3] = _alpha ? s[1] : 255; }
        else { d[0] = s[2]; d[1] = s[1]; d[2] = s[0]; d[3] = _alpha ? s[3] : 255; }
    }
    MwImage img = {(uint32_t)w, (uint32_t)h, px};
    int type = t == NSBitmapImageFileTypeJPEG || t == NSBitmapImageFileTypeJPEG2000 ? UI_IMG_JPEG : t == NSBitmapImageFileTypeBMP ? UI_IMG_BMP
             : t == NSBitmapImageFileTypeTIFF ? UI_IMG_TIFF : t == NSBitmapImageFileTypeGIF ? UI_IMG_GIF : UI_IMG_PNG;
    float q = props[NSImageCompressionFactor] ? [props[NSImageCompressionFactor] floatValue] : 0.9f;
    uint64_t qbits = 0; memcpy(&qbits, &q, sizeof q);
    uint64_t size = 0;
    void *out = (void *)(uintptr_t)ui(UI_IMAGE_ENCODE, U(&img), (uint64_t)type, qbits, U(&size), 0);
    free(px);
    if (!out) return nil;
    NSData *d = [NSData dataWithBytes:out length:size];
    ui(UI_FREE, U(out), 0, 0, 0, 0);
    return d;
}
+ (NSData *)representationOfImageRepsInArray:(NSArray *)reps usingType:(NSBitmapImageFileType)t properties:(NSDictionary *)p {
    return [[reps firstObject] representationUsingType:t properties:p];
}
- (NSData *)TIFFRepresentation { return [self representationUsingType:NSBitmapImageFileTypeTIFF properties:@{}]; }
- (BOOL)drawInRect:(NSRect)r {
    CGContextRef c = mw_cg();
    if (!c) return NO;
    CGContextDrawImage(c, r, [self CGImage]);
    return YES;
}
- (BOOL)draw { return [self drawInRect:NSMakeRect(0, 0, self.size.width, self.size.height)]; }
@end

/* SF Symbols stand-ins: simple line drawings of the common ones, in a unit square (y up) */
static void sym_line(CGContextRef c, const CGFloat *p, int n) {
    CGContextBeginPath(c); CGContextMoveToPoint(c, p[0], p[1]);
    for (int i = 1; i < n; i++) CGContextAddLineToPoint(c, p[2 * i], p[2 * i + 1]);
    CGContextStrokePath(c);
}
static void sym_fill(CGContextRef c, const CGFloat *p, int n) {
    CGContextBeginPath(c); CGContextMoveToPoint(c, p[0], p[1]);
    for (int i = 1; i < n; i++) CGContextAddLineToPoint(c, p[2 * i], p[2 * i + 1]);
    CGContextClosePath(c); CGContextFillPath(c);
}
/* More of them, by name (the longest one that the symbol's name begins with, up to a dot), as strokes in hundredths:
 * L polyline, F filled polygon, G polygon, E circle in a box, O ellipse, D disc, S rounded box (x y w h radius), R the same, B the same, A arc
 * (center, radius, degrees), W line width. G, O and R are filled in the ".fill" variant and outlined else; F, D and B always filled. */
static const struct { const char *name, *d; } SYMS[] = {
    {"arrowshape.turn.up.left", "W7 G44 82 10 52 44 22 44 40 70 36 90 14 84 52 44 64"},
    {"arrowshape.turn.up.right", "W7 G56 82 90 52 56 22 56 40 30 36 10 14 16 52 56 64"},
    {"arrow.turn.down.right", "W8 L20 86 20 34 84 34 L64 54 84 34 64 14"},
    {"arrow.turn.up.left", "W8 L80 14 80 66 16 66 L36 86 16 66 36 46"},
    {"hourglass", "W7 L22 92 78 92 L22 8 78 8 L30 92 30 74 50 50 30 26 30 8 L70 92 70 74 50 50 70 26 70 8"},
    {"quote.bubble", "W7 S10 28 80 58 14 L30 28 24 10 46 28 L32 66 68 66 L32 48 56 48"},
    {"creditcard", "W7 S8 18 84 64 8 B8 56 84 12 1 L20 36 40 36"},
    {"rectangle.portrait.and.arrow.right", "W7 L56 72 56 90 16 90 16 10 56 10 56 28 L36 50 92 50 L76 66 92 50 76 34"},
    {"forward.end", "F16 82 16 18 68 50 W9 L78 80 78 20"},
    {"backward.end", "F84 82 84 18 32 50 W9 L22 80 22 20"},
    {"bold", "W11 L32 14 32 86 52 86 L32 50 56 50 A52 68 18 -90 90 L32 14 56 14 A56 32 18 -90 90"}, {"italic", "W8 L44 86 74 86 L26 14 56 14 L59 86 41 14"}, {"underline", "W8 L28 88 28 50 A50 50 22 180 360 L72 50 72 88 L24 12 76 12"},
    {"strikethrough", "W8 L12 50 88 50 L68 76 56 86 42 86 32 76 34 62 L30 26 42 14 58 14 69 26 66 38"}, {"text.page", "W7 L20 8 20 92 58 92 80 70 80 8 20 8 L58 92 58 70 80 70 L34 52 66 52 L34 38 66 38 L34 24 54 24"}, {"document", "W7 L20 8 20 92 58 92 80 70 80 8 20 8 L58 92 58 70 80 70"},
    {"document.on.document", "W7 S12 8 52 64 7 L34 84 34 92 88 92 88 28 74 28"}, {"text", "W8 L12 80 88 80 L12 60 88 60 L12 40 88 40 L12 20 60 20"}, {"viewfinder", "W8 L12 66 12 88 34 88 L66 88 88 88 88 66 L88 34 88 12 66 12 L34 12 12 12 12 34"},
    {"shippingbox", "W7 L50 92 14 74 14 28 50 8 86 28 86 74 50 92 L14 74 50 54 86 74 L50 54 50 8 L32 83 68 64"}, {"cube", "W7 L50 92 14 74 14 28 50 8 86 28 86 74 50 92 L14 74 50 54 86 74 L50 54 50 8"}, {"curlybraces", "W8 L36 90 26 84 26 60 14 50 26 40 26 16 36 10 L64 90 74 84 74 60 86 50 74 40 74 16 64 10"},
    {"icloud", "W8 L28 30 74 30 A74 44 14 -90 90 A52 56 22 20 170 A28 45 15 90 270"}, {"icloud.and.arrow.down", "W8 L28 30 74 30 A74 44 14 -90 90 A52 56 22 20 170 A28 45 15 90 270 L50 50 50 6 L38 18 50 6 62 18"}, {"icloud.and.arrow.up", "W8 L28 30 74 30 A74 44 14 -90 90 A52 56 22 20 170 A28 45 15 90 270 L50 6 50 50 L38 38 50 50 62 38"},
    {"rotate.right", "W8 A50 42 30 100 400 L32 78 48 72 40 58"}, {"rotate.left", "W8 A50 42 30 80 -220 L68 78 52 72 60 58"}, {"puzzlepiece", "W8 L14 14 14 40 A20 50 10 -120 120 L14 60 14 78 38 78 A50 84 11 210 -30 L62 78 82 78 82 14 14 14"},
    {"plusminus", "W8 L50 90 50 50 L30 70 70 70 L30 26 70 26"}, {"dollarsign", "W8 L50 94 50 6 L70 70 58 80 42 80 31 68 40 55 60 46 69 33 58 20 42 20 30 30"}, {"forward", "F12 82 12 18 52 50 F48 82 48 18 88 50"},
    {"backward", "F88 82 88 18 48 50 F52 82 52 18 12 50"}, {"delete.left", "W7 L34 82 90 82 90 18 34 18 8 50 34 82 L50 62 74 38 L74 62 50 38"}, {"phone", "W9 L28 86 18 74 24 46 46 24 74 18 86 28 70 40 60 34 34 60 40 70 28 86"},
    {"computermouse", "W7 S28 8 44 84 22 L50 92 50 62"}, {"magicmouse", "W7 S28 8 44 84 22 L50 80 50 64"}, {"gift", "W7 S16 10 68 46 4 S10 56 80 18 4 L50 10 50 74 L50 74 34 92 26 82 50 74 74 82 66 92 50 74"},
    {"cup.and.saucer", "W7 L18 76 18 44 30 28 58 28 70 44 70 76 18 76 A70 58 12 -90 90 L12 14 80 14"}, {"door.left.hand.open", "W7 L8 10 92 10 L24 10 24 90 60 90 60 10 L60 84 78 84 78 10 D50 47 7 7"}, {"door.left.hand.closed", "W7 L8 10 92 10 S24 10 52 80 4 D34 47 7 7"},
    {"megaphone", "W7 L14 58 14 42 30 42 82 20 82 80 30 58 14 58 L34 42 42 14 54 14 48 36"}, {"mail", "W7 S8 20 84 60 7 L10 76 50 44 90 76"}, {"filemenu.and.selection", "W7 S10 16 80 68 8 L10 66 90 66 L22 50 60 50 L22 34 50 34"},
    {"contextualmenu.and.cursorarrow", "W7 S10 16 80 68 8 L22 66 60 66 L22 48 60 48 F62 44 62 8 72 18 86 16"}, {"dot.radiowaves.left.and.right", "W8 D43 43 14 14 A50 50 24 -45 45 A50 50 24 135 225 A50 50 40 -45 45 A50 50 40 135 225"}, {"apple.terminal", "W7 S10 16 80 68 8 L24 66 40 52 24 38 L48 34 68 34"},
    {"character.textbox", "W7 S10 16 80 68 8 L38 36 50 66 62 36 L42 46 58 46"}, {"capsule", "W7 S8 28 84 44 22 "}, {"location.north", "G50 90 80 14 50 30 20 14"},
    {"sunglasses", "W7 O10 32 34 32 O56 32 34 32 L44 52 56 52 L10 52 4 66 L90 52 96 66"}, {"paragraphsign", "W8 L78 88 42 88 A42 68 20 90 270 L52 88 52 10 L70 88 70 10"}, {"chevron.left.slash.chevron.right", "W8 L28 74 6 50 28 26 L72 74 94 50 72 26 L42 18 58 82"},
    {"applescript", "W7 L20 8 20 92 58 92 80 70 80 8 20 8 L58 92 58 70 80 70 L34 24 46 52 58 24 L38 34 54 34"}, {"inset.filled.topthird.middlethird.bottomthird.rectangle", "W7 S10 16 80 68 8 L10 62 90 62 L10 38 90 38"}, {"inset.filled.bottomthird.rectangle", "W7 S10 16 80 68 8 B18 24 64 18 3"},
    {"inset.filled.topleft.rectangle", "W7 S10 16 80 68 8 B18 52 32 24 3"}, {"inset.filled.leadinghalf.rectangle", "W7 S10 16 80 68 8 B18 24 30 52 3"}, {"inset.filled.trailinghalf.rectangle", "W7 S10 16 80 68 8 B52 24 30 52 3"},
    {"microphone", "W8 R36 40 28 50 14 A50 50 28 180 360 L50 22 50 8 L34 8 66 8"},
    {"alert", "W8 G50 88 10 14 90 14 L50 62 50 40 D46 22 8 8"}, {"exclamationmark.triangle", "W8 G50 88 10 14 90 14 L50 62 50 40 D46 22 8 8"},
    {"antenna.radiowaves.left.and.right", "W8 D43 53 14 14 L50 50 50 10 A50 60 22 -40 40 A50 60 22 140 220 A50 60 38 -40 40 A50 60 38 140 220"},
    {"arrow.up.left.and.arrow.down.right", "W9 L12 88 42 58 L12 60 12 88 40 88 L88 12 58 42 L88 40 88 12 60 12"}, {"arrow.down.right.and.arrow.up.left", "W9 L10 90 42 58 L42 84 42 58 16 58 L90 10 58 42 L58 16 58 42 84 42"},
    {"arrowtriangle.left", "W7 G24 50 72 80 72 20"}, {"arrowtriangle.right", "W7 G76 50 28 80 28 20"}, {"arrowtriangle.up", "W7 G50 76 80 28 20 28"}, {"arrowtriangle.down", "W7 G50 24 80 72 20 72"},
    {"rectangle.stack", "W8 R10 12 80 48 8 L18 72 82 72 L26 86 74 86"},
    {"sidebar.leading", "W8 S10 18 80 64 8 L38 18 38 82"}, {"sidebar.squares.leading", "W8 S10 18 80 64 8 L38 18 38 82"}, {"sidebar.trailing", "W8 S10 18 80 64 8 L62 18 62 82"}, {"sidebar.squares.trailing", "W8 S10 18 80 64 8 L62 18 62 82"},
    {"chevron.backward", "W10 L64 80 34 50 64 20"}, {"chevron.forward", "W10 L36 80 66 50 36 20"}, {"chevron.compact.right", "W10 L42 88 58 50 42 12"}, {"chevron.compact.left", "W10 L58 88 42 50 58 12"},
    {"chevron.compact.down", "W10 L12 58 50 42 88 58"}, {"chevron.compact.up", "W10 L12 42 50 58 88 42"}, {"chevron.up.chevron.down.narrow", "W9 L32 62 50 80 68 62 L32 38 50 20 68 38"},
    {"chevron.left.forwardslash.chevron.right", "W8 L28 74 6 50 28 26 L72 74 94 50 72 26 L42 18 58 82"},
    {"gobackward", "W8 A50 46 34 110 430 F52 98 52 62 30 80"}, {"goforward", "W8 A50 46 34 70 -250 F48 98 48 62 70 80"},
    {"line.3.horizontal", "W9 L12 74 88 74 L12 50 88 50 L12 26 88 26"}, {"line.3.horizontal.decrease", "W9 L10 74 90 74 L26 50 74 50 L40 26 60 26"},
    {"text.magnifyingglass", "W8 L10 78 60 78 L10 54 34 54 L10 30 30 30 E42 26 38 38 L75 30 90 14"}, {"text.quote", "W8 L12 80 12 20 L30 74 88 74 L30 50 88 50 L30 26 70 26"}, {"text.justifyleft", "W8 L12 80 88 80 L12 60 88 60 L12 40 88 40 L12 20 88 20"},
    {"text.badge.plus", "W8 L10 78 80 78 L10 54 60 54 L10 30 44 30 L76 46 76 14 L60 30 92 30"}, {"slider.vertical.3", "W7 L22 90 22 10 L50 90 50 10 L78 90 78 10 D14 56 16 16 D42 26 16 16 D70 62 16 16"},
    {"server.rack", "W7 S12 66 76 22 5 S12 39 76 22 5 S12 12 76 22 5 D20 73 8 8 D20 46 8 8 D20 19 8 8"}, {"memorychip", "W7 S8 34 84 38 5 L22 34 22 20 L40 34 40 20 L60 34 60 20 L78 34 78 20"},
    {"film", "W7 S10 16 80 68 6 L28 16 28 84 L72 16 72 84 L10 50 90 50"}, {"safari", "W7 E8 8 84 84 F70 72 56 44 30 28 44 56"}, {"ladybug", "W7 O24 12 52 62 L50 12 50 74 L24 44 8 50 L76 44 92 50 L28 26 14 14 L72 26 86 14 A50 74 14 0 180"},
    {"hand.raised", "W7 R26 10 50 44 18 L34 50 34 76 L46 54 46 86 L58 54 58 82 L70 50 70 70 L26 36 12 50"}, {"option", "W8 L8 78 34 78 66 22 92 22 L62 78 92 78"}, {"control", "W10 L22 46 50 74 78 46"},
    {"shift", "W7 G50 90 88 50 68 50 68 14 32 14 32 50 12 50"}, {"eject", "W7 G50 84 88 42 12 42 L12 22 88 22"}, {"plus.magnifyingglass", "W8 E12 28 58 58 L62 36 88 10 L41 44 41 70 L28 57 54 57"}, {"minus.magnifyingglass", "W8 E12 28 58 58 L62 36 88 10 L28 57 54 57"},
    {"menubar.dock.rectangle", "W7 S8 16 84 68 8 L8 70 92 70 L32 28 68 28"},
    {"app", "W8 R14 14 72 72 18"}, {"archivebox", "W8 S16 14 68 50 4 R10 64 80 20 4 L42 48 58 48"},
    {"arrow.clockwise", "W9 A50 48 32 60 -230 F62 92 62 60 90 74"}, {"arrow.counterclockwise", "W9 A50 48 32 120 410 F38 92 38 60 10 74"},
    {"arrow.triangle.2.circlepath", "W9 A50 50 32 20 160 A50 50 32 200 340 F70 60 96 60 84 40 F4 40 30 40 16 60"},
    {"arrow.up.arrow.down", "W9 L30 16 30 84 L14 66 30 84 46 66 L70 84 70 16 L54 34 70 16 86 34"}, {"arrow.left.arrow.right", "W9 L16 70 84 70 L66 86 84 70 66 54 L84 30 16 30 L34 46 16 30 34 14"},
    {"arrow.up.and.down", "W9 L50 10 50 90 L32 72 50 90 68 72 L32 28 50 10 68 28"}, {"arrow.left.and.right", "W9 L10 50 90 50 L28 68 10 50 28 32 L72 68 90 50 72 32"},
    {"arrow.uturn.backward", "W9 L34 88 14 68 34 48 L14 68 60 68 A60 44 24 90 -90 L60 20 36 20"}, {"arrow.uturn.left", "W9 L34 88 14 68 34 48 L14 68 60 68 A60 44 24 90 -90 L60 20 36 20"},
    {"arrow.uturn.forward", "W9 L66 88 86 68 66 48 L86 68 40 68 A40 44 24 90 270 L40 20 64 20"}, {"arrow.uturn.right", "W9 L66 88 86 68 66 48 L86 68 40 68 A40 44 24 90 270 L40 20 64 20"},
    {"arrow.up.right", "W10 L22 22 78 78 L38 78 78 78 78 38"}, {"arrow.up.left", "W10 L78 22 22 78 L62 78 22 78 22 38"},
    {"bell", "W8 G18 26 28 38 28 60 38 78 62 78 72 60 72 38 82 26 L42 14 58 14 L50 78 50 88"},
    {"bolt", "W7 G58 92 22 44 46 44 40 8 78 58 54 58"}, {"book", "W8 G50 76 12 84 12 22 50 14 88 22 88 84 L50 76 50 14"}, {"bookmark", "W8 G26 88 74 88 74 12 50 32 26 12"},
    {"bubble", "W8 R10 28 80 58 18 F26 32 24 8 48 30"}, {"message", "W8 R10 28 80 58 18 F26 32 24 8 48 30"}, {"text.bubble", "W8 S10 28 80 58 18 F26 32 24 8 48 30 L28 66 72 66 L28 48 58 48"},
    {"camera", "W8 R8 18 84 56 10 E34 28 32 32 B36 72 28 12 4"}, {"chart.bar", "B14 14 18 34 3 B41 14 18 54 3 B68 14 18 72 3"}, {"chart.line", "W8 L12 88 12 12 90 12 L22 30 42 52 56 40 86 76 L66 76 86 76 86 56"}, {"chart.pie", "W8 O12 12 76 76 L50 50 50 88 L50 50 82 30"},
    {"circle.lefthalf.filled", "W8 E12 12 76 76 F50 12 34 15 20 27 12 50 20 73 34 85 50 88"}, {"cloud", "W8 G24 24 12 34 12 48 26 58 34 72 50 78 66 72 74 58 88 50 88 34 76 24"},
    {"command", "W8 S34 34 32 32 0 E12 66 22 22 E66 66 22 22 E12 12 22 22 E66 12 22 22"}, {"cpu", "W8 S24 24 52 52 6 R38 38 24 24 2 L38 88 38 76 L62 88 62 76 L38 12 38 24 L62 12 62 24 L12 38 24 38 L12 62 24 62 L88 38 76 38 L88 62 76 62"},
    {"cursorarrow", "W8 G26 90 26 20 42 36 54 10 64 14 54 40 76 42"}, {"desktopcomputer", "W8 R8 32 84 54 6 L50 32 50 14 L30 14 70 14"}, {"display", "W8 R8 32 84 54 6 L50 32 50 14 L30 14 70 14"}, {"laptopcomputer", "W8 R18 34 64 46 5 L6 20 94 20"},
    {"doc", "W8 G22 92 58 92 80 70 80 8 22 8 L58 92 58 70 80 70"}, {"doc.on.doc", "W8 G34 94 64 94 86 74 86 28 34 28 L34 72 14 72 14 6 64 6 64 28"}, {"doc.on.clipboard", "W8 L72 58 72 84 14 84 14 14 42 14 B30 78 26 14 4 G42 58 74 58 88 44 88 6 42 6"}, {"clipboard", "W8 R20 8 60 76 6 B36 76 28 16 4"},
    {"doc.text", "W8 G22 92 58 92 80 70 80 8 22 8 L36 54 66 54 L36 38 66 38 L36 22 56 22"}, {"envelope", "W8 R8 20 84 60 8 L12 74 50 44 88 74"}, {"externaldrive", "W8 R10 24 80 52 10 D70 34 8 8"}, {"internaldrive", "W8 R10 24 80 52 10 D70 34 8 8"},
    {"eye", "W8 L6 50 28 72 50 78 72 72 94 50 72 28 50 22 28 28 6 50 D38 38 24 24"}, {"eye.slash", "W8 L6 50 28 72 50 78 72 72 94 50 72 28 50 22 28 28 6 50 D38 38 24 24 L16 88 84 12"},
    {"globe", "W7 E10 10 80 80 L10 50 90 50 E32 10 36 80"}, {"network", "W7 E10 10 80 80 L10 50 90 50 E32 10 36 80"}, {"headphones", "W9 A50 48 36 0 180 B10 14 18 34 6 B72 14 18 34 6"}, {"heart", "W8 G50 12 12 48 12 68 26 82 40 80 50 68 60 80 74 82 88 68 88 48"},
    {"hifispeaker", "W8 R22 8 56 84 8 E36 20 28 28 E43 62 14 14"}, {"homekit", "W8 G50 88 10 50 22 50 22 12 78 12 78 50 90 50"}, {"house", "W8 G50 88 10 50 22 50 22 12 78 12 78 50 90 50"}, {"info", "L50 60 50 18 L38 60 50 60 L36 18 64 18 D43 74 14 14"},
    {"key", "W9 E10 34 34 34 L44 51 90 51 90 34 L74 51 74 38"}, {"lightbulb", "W8 O24 34 52 54 B38 18 24 12 3 L42 10 58 10"}, {"lock", "W8 R20 10 60 46 8 L32 56 32 72 40 86 60 86 68 72 68 56"}, {"lock.open", "W8 R20 10 60 46 8 L32 56 32 76 40 90 60 90 68 76"},
    {"menubar.rectangle", "W8 S8 16 84 68 8 B8 66 84 18 6"}, {"macwindow", "W8 S8 16 84 68 8 B8 66 84 18 6"}, {"mic", "W8 R36 40 28 50 14 L22 54 26 36 40 26 60 26 74 36 78 54 L50 26 50 10"}, {"moon", "W8 G56 90 40 78 36 58 44 40 60 30 82 32 70 16 50 10 28 16 14 32 12 54 20 74 36 86"},
    {"moon.stars", "W8 G46 84 34 74 30 56 36 40 50 32 72 32 60 16 44 12 24 18 12 34 12 54 20 72 32 82 F70 92 74 80 86 76 74 72 70 60 66 72 54 76 66 80 F88 60 90 53 97 51 90 49 88 42 86 49 79 51 86 53"},
    {"music.note", "W8 L42 24 42 84 76 90 76 74 42 68 D20 10 24 20"}, {"paintbrush", "W14 L84 86 46 44 F48 46 34 40 28 20 12 12 36 10 54 26 58 38"}, {"paintpalette", "W8 O8 14 84 72 D26 56 12 12 D44 66 12 12 D64 58 12 12"}, {"paperclip", "W8 L70 62 42 28 28 28 24 42 60 82 76 80 78 64 40 18"}, {"paperplane", "W8 G8 48 92 90 66 10 46 36 L46 36 92 90"},
    {"pencil.and.outline", "W14 L40 36 84 80 W7 F24 20 44 32 36 40 L62 14 14 14 14 74 48 74"}, {"square.and.pencil", "W12 L44 40 84 82 W8 L52 78 14 78 14 12 78 12 78 46"}, {"person", "W8 O33 50 34 38 G14 10 22 34 38 42 62 42 78 34 86 10"}, {"person.3", "W7 O38 56 24 27 G26 20 31 36 42 44 58 44 69 36 74 20 O9 54 19 22 L8 26 14 38 24 42 O72 54 19 22 L92 26 86 38 76 42"}, {"tablecells", "W7 S8 16 84 68 6 L8 61 92 61 L8 38 92 38 L36 16 36 84 L64 16 64 84"}, {"text.and.command.macwindow", "W8 S8 14 84 72 8 L8 66 92 66 L24 50 62 50 L24 34 46 34"}, {"point.3.connected.trianglepath.dotted", "W7 E40 68 20 20 E10 14 20 20 E70 14 20 20 L44 68 26 34 L56 68 74 34 L32 24 68 24"},
    {"text.justify", "W8 L12 78 88 78 L12 59 88 59 L12 40 88 40 L12 21 88 21"}, {"scale.3d", "W7 L22 84 22 24 84 24 L22 24 62 62 S46 46 34 34 4 L14 76 22 86 30 76 L76 32 86 24 76 16"}, {"rectangle.and.hand.point.up.left", "W7 S6 34 78 50 7 L44 66 44 30 L44 44 64 36 84 32 80 10 50 10 34 30 42 34"}, {"person.2", "W8 O20 50 28 32 G6 14 12 34 26 42 42 42 56 34 62 14 O58 54 24 28 L70 42 86 36 94 14"}, {"photo", "W8 S8 16 84 68 8 F14 22 36 54 52 34 64 46 86 22 D60 58 14 14"},
    {"pin", "W8 G34 90 66 90 60 72 62 56 78 42 22 42 38 56 40 72 L50 42 50 8"}, {"power", "W9 A50 46 34 125 415 L50 90 50 50"}, {"questionmark", "L30 66 36 82 50 88 66 82 70 66 60 54 50 46 50 32 D43 8 14 14"},
    {"rectangle", "W8 R8 20 84 60 8"}, {"rectangle.inset.filled", "W8 S8 18 84 64 8 B20 30 60 40 3"}, {"rectangle.roundedtop", "W8 G8 18 8 66 20 80 80 80 92 66 92 18"}, {"rectangle.split.2x1", "W8 S8 20 84 60 8 L50 20 50 80"}, {"rectangle.split.3x1", "W8 S8 20 84 60 8 L36 20 36 80 L64 20 64 80"}, {"rectangle.on.rectangle", "W8 R26 12 66 48 6 L16 34 8 34 8 86 74 86 74 72"}, {"sidebar.left", "W8 S8 18 84 64 8 B8 18 28 64 6"}, {"sidebar.right", "W8 S8 18 84 64 8 B64 18 28 64 6"},
    {"scissors", "W8 E12 10 24 24 E64 10 24 24 L32 32 68 88 L68 32 32 88"}, {"shield", "W8 G50 92 14 78 16 40 50 8 84 40 86 78"}, {"checkmark.shield", "W8 S50 50 0 0 0 L50 92 14 78 16 40 50 8 84 40 86 78 50 92 L34 50 46 38 68 64"}, {"exclamationmark.shield", "W8 L50 92 14 78 16 40 50 8 84 40 86 78 50 92 L50 70 50 46 D46 26 8 8"},
    {"sparkles", "F40 86 48 58 76 50 48 42 40 14 32 42 4 50 32 58 F80 94 84 82 96 78 84 74 80 62 76 74 64 78 76 82"}, {"square.and.arrow.down", "W8 L32 62 16 62 16 10 84 10 84 62 68 62 L50 92 50 32 L34 48 50 32 66 48"}, {"square.and.arrow.up", "W8 L32 62 16 62 16 10 84 10 84 62 68 62 L50 34 50 92 L34 76 50 92 66 76"},
    {"square.grid.2x2", "W8 R12 54 32 32 5 R56 54 32 32 5 R12 12 32 32 5 R56 12 32 32 5"}, {"square.grid.3x3", "B12 66 20 20 3 B40 66 20 20 3 B68 66 20 20 3 B12 40 20 20 3 B40 40 20 20 3 B68 40 20 20 3 B12 14 20 20 3 B40 14 20 20 3 B68 14 20 20 3"}, {"square.on.square", "W8 R32 10 56 56 8 L20 32 12 32 12 88 68 88 68 80"}, {"square.stack", "W8 R14 10 72 54 8 L22 76 78 76 L30 88 70 88"},
    {"star", "W7 G50 94 61 62 95 62 67 42 78 9 50 30 22 9 33 42 5 62 39 62"}, {"sun.max", "W8 O32 32 36 36 L50 80 50 94 L50 20 50 6 L80 50 94 50 L20 50 6 50 L71 71 81 81 L29 29 19 19 L71 29 81 19 L29 71 19 81"}, {"sun.min", "W8 O32 32 36 36 L50 80 50 86 L50 20 50 14 L80 50 86 50 L20 50 14 50"},
    {"terminal", "W8 S8 16 84 68 8 L24 64 40 50 24 36 L48 34 68 34"}, {"text.cursor", "W8 L50 14 50 86 L36 92 50 86 64 92 L36 8 50 14 64 8"}, {"textformat", "W9 L6 20 28 80 50 20 L14 40 42 40 E58 20 30 30 L88 52 88 18"}, {"textformat.abc", "W7 L4 32 16 70 28 32 L8 46 24 46 L38 70 38 32 E38 32 22 22 A82 44 12 50 310"},
    {"timer", "W8 E12 8 76 76 L50 46 50 66 L42 94 58 94"}, {"stopwatch", "W8 E12 8 76 76 L50 46 50 66 L42 94 58 94"}, {"alarm", "W8 E16 10 68 68 L50 64 50 44 62 36 L10 76 26 90 L90 76 74 90"}, {"video", "W8 R6 24 60 52 8 F70 50 94 72 94 28"}, {"wand", "W12 L14 14 62 62 F76 92 80 80 92 76 80 72 76 60 72 72 60 76 72 80"},
    {"wave.3", "W9 A20 50 20 -40 40 A20 50 42 -40 40 A20 50 64 -40 40"}, {"wifi", "W9 D44 14 12 12 A50 20 26 45 135 A50 20 46 45 135 A50 20 66 45 135"}, {"wifi.slash", "W9 D44 14 12 12 A50 20 26 45 135 A50 20 46 45 135 A50 20 66 45 135 L14 90 86 10"}, {"wrench", "W14 L20 20 58 58 W9 A70 70 18 80 370"}, {"hammer", "W12 L20 14 60 60 F44 78 62 92 90 64 76 50"},
    {"eyeglasses", "W8 E8 30 34 34 E58 30 34 34 L42 50 50 54 58 50 L8 50 16 74 L92 50 84 74"},
    {"switch", "W7 R6 54 88 32 16 D62 58 24 24 S6 14 88 32 16 E14 18 24 24"},
    {"uiwindow.split", "W7 S8 16 84 68 8 L50 16 50 84 L8 68 92 68"},
    {"rectangle.split", "W7 S8 16 84 68 8 L8 50 92 50"},
    {"arrow.down.to.line", "W8 L50 90 50 28 L28 50 50 28 72 50 L18 12 82 12"},
    {"arrow.up.to.line", "W8 L50 10 50 72 L28 50 50 72 72 50 L18 88 82 88"},
    {"arrow.left.to.line", "W8 L90 50 28 50 L50 72 28 50 50 28 L12 82 12 18"},
    {"arrow.right.to.line", "W8 L10 50 72 50 L50 72 72 50 50 28 L88 82 88 18"},
    {"arrow.up.forward.square", "W7 S12 12 76 76 10 L34 34 66 66 L42 66 66 66 66 42"},
    {"arrow.trianglehead.2.counterclockwise", "W8 A50 50 34 100 260 A50 50 34 -80 80 F44 96 44 72 28 84 F56 28 56 4 72 16"},
    {"character.bubble", "W7 S8 26 84 62 14 L28 26 24 8 46 26 L36 42 50 74 64 42 L42 54 58 54"},
    {"document.badge.plus", "W7 L46 8 20 8 20 92 58 92 80 70 80 44 L58 92 58 70 80 70 L76 34 76 6 L62 20 90 20"},
    {"folder.badge.plus", "W7 L54 18 8 18 8 80 36 80 46 70 92 70 92 44 L78 36 78 8 L64 22 92 22"},
    {"macwindow.badge.plus", "W7 L54 16 10 16 10 84 90 84 90 46 L10 68 90 68 L78 36 78 8 L64 22 92 22"},
    {"textformat.size.larger", "W8 L6 20 26 74 46 20 L12 38 40 38 L56 40 74 62 92 40"},
    {"textformat.size.smaller", "W8 L6 20 26 74 46 20 L12 38 40 38 L56 60 74 38 92 60"},
    {"arrow.triangle.capsulepath", "W8 L30 72 70 72 A70 50 22 -90 90 L70 28 30 28 A30 50 22 90 270 F60 86 60 58 80 72"},
};
static const char *sym_find(const char *n) {
    const char *d = NULL; size_t best = 0;
    for (size_t i = 0; i < sizeof SYMS / sizeof *SYMS; i++) { size_t k = strlen(SYMS[i].name); if (k > best && !strncmp(n, SYMS[i].name, k) && (!n[k] || n[k] == '.')) { best = k; d = SYMS[i].d; } }
    return d;
}
static void sym_strokes(CGContextRef c, const char *d, BOOL fill) {
    while (*d) {
        char op = *d++; CGFloat v[40]; int n = 0; char *e;
        for (;;) { double x = strtod(d, &e); if (e == d || n == 40) break; v[n++] = x / 100; d = e; }
        while (*d == ' ') d++;
        BOOL f = op == 'F' || op == 'D' || op == 'B' || (fill && (op == 'G' || op == 'O' || op == 'R'));
        CGContextBeginPath(c);
        switch (op) {
        case 'W': CGContextSetLineWidth(c, v[0]); continue;
        case 'E': case 'O': case 'D': CGContextAddEllipseInRect(c, CGRectMake(v[0], v[1], v[2], v[3])); break;
        case 'S': case 'R': case 'B': { CGPathRef p = CGPathCreateWithRoundedRect(CGRectMake(v[0], v[1], v[2], v[3]), v[4], v[4], NULL); CGContextAddPath(c, p); CGPathRelease(p); break; }
        case 'A': CGContextAddArc(c, v[0], v[1], v[2], v[3] * 100 * M_PI / 180, v[4] * 100 * M_PI / 180, v[4] < v[3]); break;
        default: CGContextMoveToPoint(c, v[0], v[1]); for (int i = 2; i + 1 < n; i += 2) CGContextAddLineToPoint(c, v[i], v[i + 1]); if (op != 'L') CGContextClosePath(c);
        }
        if (f) CGContextFillPath(c); else CGContextStrokePath(c);
    }
}
static void draw_symbol(CGContextRef c, NSString *name, CGRect r, NSColor *col) {
    CGFloat side = fmin(r.size.width, fabs(r.size.height)), up = r.size.height < 0 ? -side : side;   /* a height below zero: upside down, in a flipped view */
    CGContextSaveGState(c);
    CGContextTranslateCTM(c, r.origin.x + (r.size.width - side) / 2, r.origin.y + (r.size.height - up) / 2);
    CGContextScaleCTM(c, side, up);
    CGContextSetFillColorWithColor(c, col.CGColor); CGContextSetStrokeColorWithColor(c, col.CGColor);
    CGContextSetLineWidth(c, 0.1); CGContextSetLineCap(c, kCGLineCapRound); CGContextSetLineJoin(c, kCGLineJoinRound);
    BOOL fill = [name hasSuffix:@".fill"];
    NSString *base = fill ? [name substringToIndex:[name length] - 5] : name;
    BOOL round = [base hasSuffix:@".circle"]; const char *d;
    if ((round || [base hasSuffix:@".square"]) && ![base hasPrefix:@"checkmark"] && ![base hasPrefix:@"square.on"] && ![base hasPrefix:@"largecircle"] && ![base hasPrefix:@"record"]) {   /* a symbol inside a circle or a square */
        CGRect box = round ? CGRectMake(0.08, 0.08, 0.84, 0.84) : CGRectMake(0.1, 0.1, 0.8, 0.8); NSColor *in = col;
        CGPathRef p = CGPathCreateWithRoundedRect(box, round ? 0.42 : 0.18, round ? 0.42 : 0.18, NULL); CGContextAddPath(c, p); CGPathRelease(p); CGContextSetLineWidth(c, 0.07);
        if (fill) { NSColor *k = [col colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; CGContextFillPath(c); in = k.redComponent + k.greenComponent + k.blueComponent > 2.5 ? [NSColor blackColor] : [NSColor whiteColor]; }
        else CGContextStrokePath(c);
        draw_symbol(c, [[base substringToIndex:[base length] - 7] stringByAppendingString:fill ? @".fill" : @""], CGRectMake(0.24, 0.24, 0.52, 0.52), in);
    } else if ([base length] == 1) {   /* a letter or a digit, in one of those */
        NSString *t = [base uppercaseString]; NSDictionary *a = @{NSFontAttributeName: [NSFont boldSystemFontOfSize:20], NSForegroundColorAttributeName: col}; NSSize z = [t sizeWithAttributes:a];
        CGContextScaleCTM(c, 1 / 16.0, 1 / 16.0); [t drawAtPoint:NSMakePoint(8 - z.width / 2, 8 - z.height / 2) withAttributes:a];
    } else if ([base hasPrefix:@"battery"]) {   /* its level is in its name */
        NSScanner *q = [NSScanner scannerWithString:base]; NSInteger pc = 100; [q scanUpToCharactersFromSet:[NSCharacterSet decimalDigitCharacterSet] intoString:NULL]; [q scanInteger:&pc];
        sym_strokes(c, "W7 S4 28 82 44 10 B90 42 6 16 2", NO);
        if (pc > 0) CGContextFillRect(c, CGRectMake(0.12, 0.36, 0.66 * MIN(pc, 100) / 100.0, 0.28));
        if ([base hasSuffix:@"bolt"]) { CGContextSetFillColorWithColor(c, [NSColor systemYellowColor].CGColor); sym_strokes(c, "F50 90 28 46 42 46 38 10 62 56 48 56", NO); }
    } else if ((d = sym_find([base UTF8String]))) sym_strokes(c, d, fill);
    else if ([base hasPrefix:@"slider.horizontal"]) {
        CGFloat ys[3] = {0.78, 0.5, 0.22}, ks[3] = {0.62, 0.32, 0.55};
        for (int i = 0; i < 3; i++) {
            CGFloat l[4] = {0.1, ys[i], 0.9, ys[i]}; sym_line(c, l, 2);
            CGContextFillEllipseInRect(c, CGRectMake(ks[i] - 0.1, ys[i] - 0.1, 0.2, 0.2));
        }
    } else if ([base isEqualToString:@"chevron.down"]) { CGFloat l[6] = {0.2, 0.64, 0.5, 0.34, 0.8, 0.64}; sym_line(c, l, 3); }
    else if ([base isEqualToString:@"chevron.up"]) { CGFloat l[6] = {0.2, 0.36, 0.5, 0.66, 0.8, 0.36}; sym_line(c, l, 3); }
    else if ([base isEqualToString:@"chevron.left"]) { CGFloat l[6] = {0.64, 0.2, 0.34, 0.5, 0.64, 0.8}; sym_line(c, l, 3); }
    else if ([base isEqualToString:@"chevron.right"]) { CGFloat l[6] = {0.36, 0.2, 0.66, 0.5, 0.36, 0.8}; sym_line(c, l, 3); }
    else if ([base isEqualToString:@"chevron.up.chevron.down"]) {
        CGFloat a[6] = {0.32, 0.6, 0.5, 0.8, 0.68, 0.6}, b[6] = {0.32, 0.4, 0.5, 0.2, 0.68, 0.4}; sym_line(c, a, 3); sym_line(c, b, 3);
    } else if ([base hasPrefix:@"xmark"]) { CGFloat a[4] = {0.25, 0.25, 0.75, 0.75}, b[4] = {0.25, 0.75, 0.75, 0.25}; sym_line(c, a, 2); sym_line(c, b, 2); }
    else if ([base isEqualToString:@"plus"]) { CGFloat a[4] = {0.5, 0.2, 0.5, 0.8}, b[4] = {0.2, 0.5, 0.8, 0.5}; sym_line(c, a, 2); sym_line(c, b, 2); }
    else if ([base isEqualToString:@"minus"]) { CGFloat a[4] = {0.2, 0.5, 0.8, 0.5}; sym_line(c, a, 2); }
    else if ([base hasPrefix:@"checkmark"]) {
        if ([base hasSuffix:@".circle"]) {
            if (fill) { CGContextFillEllipseInRect(c, CGRectMake(0.08, 0.08, 0.84, 0.84)); CGContextSetStrokeColorWithColor(c, [NSColor whiteColor].CGColor); }
            else CGContextStrokeEllipseInRect(c, CGRectMake(0.1, 0.1, 0.8, 0.8));
            CGFloat a[6] = {0.3, 0.5, 0.45, 0.34, 0.72, 0.66}; sym_line(c, a, 3);
        } else { CGFloat a[6] = {0.2, 0.5, 0.42, 0.26, 0.82, 0.74}; sym_line(c, a, 3); }
    }
    else if ([base hasPrefix:@"play"]) { CGFloat a[6] = {0.28, 0.18, 0.28, 0.82, 0.82, 0.5}; sym_fill(c, a, 3); }
    else if ([base hasPrefix:@"pause"]) { CGContextFillRect(c, CGRectMake(0.26, 0.2, 0.16, 0.6)); CGContextFillRect(c, CGRectMake(0.58, 0.2, 0.16, 0.6)); }
    else if ([base hasPrefix:@"stop"]) { CGContextFillRect(c, CGRectMake(0.24, 0.24, 0.52, 0.52)); }
    else if ([base hasPrefix:@"gear"]) {
        CGContextSetLineWidth(c, 0.14); CGContextStrokeEllipseInRect(c, CGRectMake(0.27, 0.27, 0.46, 0.46));
        for (int i = 0; i < 8; i++) { CGFloat a = i * M_PI / 4, l[4] = {0.5 + 0.3 * cos(a), 0.5 + 0.3 * sin(a), 0.5 + 0.42 * cos(a), 0.5 + 0.42 * sin(a)}; sym_line(c, l, 2); }
    } else if ([base hasPrefix:@"speaker"]) {
        CGFloat a[12] = {0.12, 0.38, 0.3, 0.38, 0.52, 0.18, 0.52, 0.82, 0.3, 0.62, 0.12, 0.62}; sym_fill(c, a, 6);
        if ([base rangeOfString:@"slash"].location != NSNotFound) { CGFloat l[4] = {0.62, 0.36, 0.88, 0.64}; sym_line(c, l, 2); }
        else { NSRange w = [base rangeOfString:@"wave."]; int k = w.location == NSNotFound ? 1 : [[base substringFromIndex:NSMaxRange(w)] intValue]; CGContextSetLineWidth(c, 0.08);
            for (int i = 0; i < k; i++) { CGContextBeginPath(c); CGContextAddArc(c, 0.46, 0.5, 0.2 + i * 0.14, -0.8, 0.8, 0); CGContextStrokePath(c); } }
    } else if ([base hasPrefix:@"gamecontroller"]) {
        CGContextSetLineWidth(c, 0.09);
        CGPathRef p = CGPathCreateWithRoundedRect(CGRectMake(0.1, 0.28, 0.8, 0.44), 0.2, 0.2, NULL);
        CGContextAddPath(c, p); if (fill) CGContextFillPath(c); else CGContextStrokePath(c); CGPathRelease(p);
    } else if ([base hasPrefix:@"magnifyingglass"]) {
        CGContextStrokeEllipseInRect(c, CGRectMake(0.16, 0.36, 0.46, 0.46)); CGFloat l[4] = {0.56, 0.42, 0.84, 0.14}; sym_line(c, l, 2);
    } else if ([base hasPrefix:@"clock"]) {
        CGContextStrokeEllipseInRect(c, CGRectMake(0.12, 0.12, 0.76, 0.76)); CGFloat l[6] = {0.5, 0.72, 0.5, 0.5, 0.66, 0.4}; sym_line(c, l, 3);
    } else if ([base hasPrefix:@"ellipsis"]) {
        for (int i = 0; i < 3; i++) CGContextFillEllipseInRect(c, CGRectMake(0.14 + i * 0.28, 0.43, 0.14, 0.14));
    } else if ([base hasPrefix:@"calendar"]) {
        CGContextSetLineWidth(c, 0.08); CGContextStrokeRect(c, CGRectMake(0.14, 0.14, 0.72, 0.66)); CGContextFillRect(c, CGRectMake(0.14, 0.62, 0.72, 0.18));
        if ([base rangeOfString:@"exclamationmark"].location != NSNotFound) { CGFloat l[4] = {0.5, 0.5, 0.5, 0.32}; sym_line(c, l, 2); CGContextFillEllipseInRect(c, CGRectMake(0.46, 0.18, 0.08, 0.08)); }
    } else if ([base hasPrefix:@"flag"]) {
        CGFloat pole[4] = {0.24, 0.1, 0.24, 0.88}, f[8] = {0.24, 0.88, 0.8, 0.76, 0.24, 0.52, 0.24, 0.88};
        sym_line(c, pole, 2); if (fill) sym_fill(c, f, 3); else sym_line(c, f, 4);
    } else if ([base hasPrefix:@"trash"]) {
        CGContextSetLineWidth(c, 0.08); CGFloat b[8] = {0.24, 0.72, 0.3, 0.12, 0.7, 0.12, 0.76, 0.72}, t[4] = {0.14, 0.76, 0.86, 0.76}, h[8] = {0.38, 0.76, 0.4, 0.88, 0.6, 0.88, 0.62, 0.76};
        sym_line(c, b, 4); sym_line(c, t, 2); sym_line(c, h, 4);
    } else if ([base hasPrefix:@"pencil"]) {
        CGFloat l[4] = {0.2, 0.2, 0.78, 0.78}; CGContextSetLineWidth(c, 0.16); sym_line(c, l, 2);
    } else if ([base hasPrefix:@"link"]) {
        CGContextSetLineWidth(c, 0.08);
        CGContextTranslateCTM(c, 0.5, 0.5); CGContextRotateCTM(c, M_PI / 4); CGContextTranslateCTM(c, -0.5, -0.5);
        CGPathRef a = CGPathCreateWithRoundedRect(CGRectMake(0.1, 0.38, 0.46, 0.24), 0.12, 0.12, NULL), b = CGPathCreateWithRoundedRect(CGRectMake(0.44, 0.38, 0.46, 0.24), 0.12, 0.12, NULL);
        CGContextAddPath(c, a); CGContextAddPath(c, b); CGContextStrokePath(c); CGPathRelease(a); CGPathRelease(b);
    } else if ([base hasPrefix:@"list"] || [base hasPrefix:@"checklist"] || [base hasPrefix:@"line.horizontal.3"] || [base hasPrefix:@"text.alignleft"]) {
        BOOL bullets = [base hasPrefix:@"list"] || [base hasPrefix:@"checklist"], decr = [base rangeOfString:@"decrease"].location != NSNotFound;
        for (int i = 0; i < 3; i++) {
            CGFloat y = 0.74 - i * 0.24, x0 = bullets ? 0.36 : 0.14 + (decr ? i * 0.12 : 0), x1 = bullets ? 0.86 : 0.86 - (decr ? i * 0.12 : 0);
            CGFloat l[4] = {x0, y, x1, y}; sym_line(c, l, 2);
            if (bullets) CGContextFillEllipseInRect(c, CGRectMake(0.1, y - 0.06, 0.12, 0.12));
        }
    } else if ([base hasPrefix:@"tray"] || [base hasPrefix:@"folder"] || [base hasPrefix:@"text.below.folder"]) {
        CGContextSetLineWidth(c, 0.08);
        CGFloat t[12] = {0.1, 0.2, 0.1, 0.7, 0.36, 0.7, 0.44, 0.6, 0.9, 0.6, 0.9, 0.2};
        if ([base hasPrefix:@"tray"]) { CGFloat u[12] = {0.1, 0.5, 0.1, 0.2, 0.9, 0.2, 0.9, 0.5, 0.64, 0.5, 0.36, 0.5}; sym_line(c, u, 6); }
        else { sym_line(c, t, 6); CGFloat cl[4] = {0.9, 0.2, 0.1, 0.2}; sym_line(c, cl, 2); }
    } else if ([base hasPrefix:@"keyboard"] || [base hasPrefix:@"dock"]) {
        CGContextSetLineWidth(c, 0.08); CGContextStrokeRect(c, CGRectMake(0.1, 0.26, 0.8, 0.48));
        CGFloat l[4] = {0.3, 0.38, 0.7, 0.38}; sym_line(c, l, 2);
    } else if ([base hasPrefix:@"exclamationmark"]) {
        int n = [base hasSuffix:@".3"] ? 3 : [base hasSuffix:@".2"] ? 2 : 1;
        for (int i = 0; i < n; i++) { CGFloat x = 0.5 + (i - (n - 1) / 2.0) * 0.26, l[4] = {x, 0.84, x, 0.38}; sym_line(c, l, 2); CGContextFillEllipseInRect(c, CGRectMake(x - 0.06, 0.1, 0.12, 0.12)); }
    } else if ([base hasPrefix:@"number"] || [base hasPrefix:@"hashtag"] || [base hasPrefix:@"tag"]) {
        CGFloat a[4] = {0.4, 0.14, 0.46, 0.86}, b[4] = {0.6, 0.14, 0.66, 0.86}, h1[4] = {0.18, 0.36, 0.84, 0.36}, h2[4] = {0.18, 0.64, 0.84, 0.64};
        sym_line(c, a, 2); sym_line(c, b, 2); sym_line(c, h1, 2); sym_line(c, h2, 2);
    } else if ([base hasPrefix:@"largecircle.fill.circle"] || [base hasPrefix:@"circle.inset.filled"] || [base hasPrefix:@"record.circle"]) {
        CGContextStrokeEllipseInRect(c, CGRectMake(0.12, 0.12, 0.76, 0.76)); CGContextFillEllipseInRect(c, CGRectMake(0.3, 0.3, 0.4, 0.4));
    } else if ([base hasPrefix:@"circle"]) {
        if (fill) CGContextFillEllipseInRect(c, CGRectMake(0.12, 0.12, 0.76, 0.76)); else CGContextStrokeEllipseInRect(c, CGRectMake(0.15, 0.15, 0.7, 0.7));
    } else if ([base hasPrefix:@"square"]) {
        if (fill) CGContextFillRect(c, CGRectMake(0.15, 0.15, 0.7, 0.7)); else CGContextStrokeRect(c, CGRectMake(0.18, 0.18, 0.64, 0.64));
    } else if ([base hasPrefix:@"arrow"]) {
        CGFloat a[4] = {0.5, 0.2, 0.5, 0.8}, h[6] = {0.28, 0.58, 0.5, 0.8, 0.72, 0.58};
        CGFloat ang = [base hasPrefix:@"arrow.down"] ? M_PI : [base hasPrefix:@"arrow.left"] ? M_PI / 2 : [base hasPrefix:@"arrow.right"] ? -M_PI / 2 : 0;
        CGContextTranslateCTM(c, 0.5, 0.5); CGContextRotateCTM(c, ang); CGContextTranslateCTM(c, -0.5, -0.5);
        sym_line(c, a, 2); sym_line(c, h, 3);
    } else { if (getenv("SCION_TRACE_SYMBOLS")) fprintf(stderr, "[scion] no drawing of the symbol %s\n", base.UTF8String); CGContextFillEllipseInRect(c, CGRectMake(0.35, 0.35, 0.3, 0.3)); } /* anything else: a dot */
    CGContextRestoreGState(c);
}

@implementation NSImage { NSMutableArray *_reps; BOOL (^_handler)(NSRect); BOOL _hflipped; NSString *_symbol; NSColor *_symbolColor; }
static NSMutableDictionary *g_named;
/* AppKit's own images (NSImageNameActionTemplate...), "Template" left out, drawn as the symbol that replaced each */
static NSImage *system_image(NSString *n) {
    static const char *const names[] = {"Action", "gearshape", "Add", "plus", "Advanced", "gearshape", "Bluetooth", "antenna.radiowaves.left.and.right", "Bookmarks", "book",
        "Caution", "exclamationmark.triangle", "ColorPanel", "paintpalette", "ColumnView", "rectangle.split.3x1", "Computer", "desktopcomputer", "EnterFullScreen", "arrow.up.left.and.arrow.down.right",
        "Everyone", "person.2", "ExitFullScreen", "arrow.down.right.and.arrow.up.left", "FlowView", "rectangle.stack", "Folder", "folder.fill", "FolderBurnable", "folder.fill", "FolderSmart", "folder.fill",
        "FollowLinkFreestanding", "arrow.right.circle.fill", "FontPanel", "textformat", "GoBack", "chevron.left", "GoForward", "chevron.right", "GoLeft", "chevron.left", "GoRight", "chevron.right",
        "Home", "house", "IChatTheater", "display", "IconView", "square.grid.2x2", "Info", "info.circle", "InvalidDataFreestanding", "exclamationmark.circle.fill", "LeftFacingTriangle", "arrowtriangle.left.fill",
        "ListView", "list.bullet", "LockLocked", "lock.fill", "LockUnlocked", "lock.open.fill", "MenuMixedState", "minus", "MenuOnState", "checkmark", "MobileMe", "cloud", "MultipleDocuments", "doc.on.doc",
        "Network", "globe", "Path", "chevron.right", "PreferencesGeneral", "gearshape", "QuickLook", "eye", "RefreshFreestanding", "arrow.clockwise.circle.fill", "Refresh", "arrow.clockwise", "Remove", "minus",
        "RevealFreestanding", "magnifyingglass.circle.fill", "RightFacingTriangle", "arrowtriangle.right.fill", "Share", "square.and.arrow.up", "Slideshow", "play.rectangle", "SmartBadge", "gearshape",
        "StopProgressFreestanding", "xmark.circle.fill", "StopProgress", "xmark", "TrashEmpty", "trash", "TrashFull", "trash.fill", "User", "person", "UserAccounts", "person.2", "UserGroup", "person.2", "UserGuest", "person"};
    if (![n hasPrefix:@"NS"]) return nil;
    n = [n substringFromIndex:2];
    NSColor *dot = @{@"StatusAvailable": [NSColor systemGreenColor], @"StatusPartiallyAvailable": [NSColor systemYellowColor], @"StatusUnavailable": [NSColor systemRedColor], @"StatusNone": [NSColor systemGrayColor]}[n];
    if (dot) return [NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO drawingHandler:^BOOL(NSRect r) { [dot setFill]; [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, 3, 3)] fill]; return YES; }];
    if ([n hasSuffix:@"Template"]) n = [n substringToIndex:n.length - 8];
    for (size_t i = 0; i < sizeof names / sizeof *names; i += 2) if (!strcmp(names[i], n.UTF8String)) return [NSImage imageWithSystemSymbolName:@(names[i + 1]) accessibilityDescription:nil];
    return nil;
}
+ (NSImage *)imageNamed:(NSString *)n {
    if (!n) return nil;
    NSImage *i = g_named[n];
    if (i) return i;
    NSBundle *b = [NSBundle mainBundle];
    NSString *path = [n pathExtension].length ? [b pathForResource:[n stringByDeletingPathExtension] ofType:[n pathExtension]] : nil;
    for (NSString *ext in @[@"png", @"jpg", @"jpeg", @"tiff", @"pdf", @"gif", @"bmp", @"svg"]) if (!path) path = [b pathForResource:n ofType:ext];
    i = path ? [[[NSImage alloc] initWithContentsOfFile:path] autorelease] : mw_catalog_image(n, nil);
    if (!i && [n isEqualToString:@"NSApplicationIcon"]) return [NSApp applicationIconImage];
    if (!i && (path = [b pathForResource:n ofType:@"icns"])) i = [[[NSImage alloc] initWithContentsOfFile:path] autorelease];   /* the app's icon, which its catalog keeps too */
    if (!i) i = system_image(n);
    if (i) { if (!g_named) g_named = [[NSMutableDictionary alloc] init]; g_named[n] = i; }
    return i;
}
+ (NSImage *)imageWithSystemSymbolName:(NSString *)n accessibilityDescription:(NSString *)d {
    NSImage *i = [[[self alloc] initWithSize:NSMakeSize(16, 16)] autorelease];
    i->_symbol = [n copy]; i.template = YES; i.accessibilityDescription = d;
    return i;
}
- (NSColor *)_mwSymbolColor { return _symbolColor; }
- (NSImage *)_symbolOf:(CGFloat)k color:(NSColor *)c {   /* it at the size of a text, and in a color of its own (more.m) */
    if (!_symbol) return self; NSImage *i = [NSImage imageWithSystemSymbolName:_symbol accessibilityDescription:self.accessibilityDescription];
    i->_size = NSMakeSize(_size.width * k, _size.height * k); i.template = self.isTemplate; i->_symbolColor = [c ?: _symbolColor retain]; return i;
}
+ (NSImage *)imageWithSize:(NSSize)s flipped:(BOOL)f drawingHandler:(BOOL (^)(NSRect))h {
    NSImage *i = [[[self alloc] initWithSize:s] autorelease];
    i->_handler = [h copy]; i->_hflipped = f;
    return i;
}
- (instancetype)init { return [self initWithSize:NSZeroSize]; }
- (instancetype)initWithSize:(NSSize)s { if ((self = [super init])) { _size = s; _reps = [[NSMutableArray alloc] init]; } return self; }
/* the largest PNG of an .icns (ponytail: not the sizes kept as packed bits, which only old icons lack a PNG for) */
static NSData *icns_png(NSData *d) {
    const uint8_t *b = d.bytes; NSUInteger n = d.length, at = 0, len = 0;
    if (n < 8 || memcmp(b, "icns", 4)) return d;
    for (NSUInteger i = 8; i + 12 <= n; ) {
        NSUInteger k = (NSUInteger)b[i + 4] << 24 | (NSUInteger)b[i + 5] << 16 | (NSUInteger)b[i + 6] << 8 | b[i + 7];
        if (k < 8 || k > n - i) break;
        if (k > len && !memcmp(b + i + 8, "\x89PNG", 4)) { at = i + 8; len = k - 8; }
        i += k;
    }
    return len ? [d subdataWithRange:NSMakeRange(at, len)] : d;
}
- (instancetype)initWithData:(NSData *)d {
    NSImageRep *r = mw_vector_rep(d, NO, 0) ?: [NSBitmapImageRep imageRepWithData:icns_png(d)];
    if (!r) { [self release]; return nil; }
    if ((self = [self initWithSize:r.size])) [_reps addObject:r];
    return self;
}
- (instancetype)initWithContentsOfFile:(NSString *)f { return [self initWithData:[NSData dataWithContentsOfFile:f]]; }
- (instancetype)initWithContentsOfURL:(NSURL *)u { return [self initWithData:[NSData dataWithContentsOfURL:u]]; }
- (instancetype)initByReferencingFile:(NSString *)f { return [self initWithContentsOfFile:f]; }
- (instancetype)initWithCGImage:(CGImageRef)i size:(NSSize)s {
    NSBitmapImageRep *r = [[[NSBitmapImageRep alloc] initWithCGImage:i] autorelease];
    if (!r) { [self release]; return nil; }
    if (s.width <= 0 || s.height <= 0) s = r.size;
    r.size = s;
    if ((self = [self initWithSize:s])) [_reps addObject:r];
    return self;
}
- (void)dealloc { [_reps release]; [_accessibilityDescription release]; [_handler release]; [_symbolColor release]; [_symbol release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSString *)_mwSymbol { return _symbol; } - (BOOL)_mwDrawsItself { return _handler != nil; }
- (NSArray *)representations { return [[_reps copy] autorelease]; }
- (BOOL)isValid { return [_reps count] || _handler || _symbol; }
- (void)addRepresentation:(NSImageRep *)r { if (r) [_reps addObject:r]; if (_size.width <= 0 && r) _size = r.size; }
- (void)removeRepresentation:(NSImageRep *)r { [_reps removeObjectIdenticalTo:r]; }
- (NSBitmapImageRep *)_mwBitmap {
    for (id r in _reps) if ([r isKindOfClass:[NSBitmapImageRep class]]) return r;
    return nil;
}
/* drawn now into a bitmap of the given pixel size (symbols, drawing handlers, lockFocus contents) */
- (NSBitmapImageRep *)_mwRenderWidth:(size_t)w height:(size_t)h {
    NSBitmapImageRep *r = [[[NSBitmapImageRep alloc] _mwInitWidth:w ? w : 1 height:h ? h : 1] autorelease];
    r.size = _size;
    NSGraphicsContext *g = [NSGraphicsContext graphicsContextWithBitmapImageRep:r];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:g];
    mw_draw_image(self, NSMakeRect(0, 0, _size.width, _size.height), nil, 1);
    [NSGraphicsContext restoreGraphicsState];
    return r;
}
- (CGImageRef)CGImageForProposedRect:(NSRect *)r context:(NSGraphicsContext *)c hints:(NSDictionary *)h {
    NSBitmapImageRep *b = [self _mwBitmap];
    if (!b) {
        CGFloat s = mw_scale0();
        b = [self _mwRenderWidth:(size_t)ceil(_size.width * s) height:(size_t)ceil(_size.height * s)];
    }
    return [b CGImage];
}
- (NSData *)TIFFRepresentation {
    NSBitmapImageRep *b = [self _mwBitmap];
    if (!b) b = [self _mwRenderWidth:(size_t)ceil(_size.width) height:(size_t)ceil(_size.height)];
    return [b TIFFRepresentation];
}
- (void)lockFocus {
    CGFloat s = mw_scale0();
    NSBitmapImageRep *b = [self _mwBitmap];
    if (!b) { b = [[[NSBitmapImageRep alloc] _mwInitWidth:(size_t)ceil(_size.width * s) height:(size_t)ceil(_size.height * s)] autorelease]; b.size = _size; [_reps addObject:b]; }
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:b]];
}
- (void)unlockFocus { [NSGraphicsContext restoreGraphicsState]; }
- (BOOL)_mwDrawHandlerIn:(NSRect)r {
    CGContextRef c = mw_cg();
    BOOL flipped = [[NSGraphicsContext currentContext] isFlipped];
    CGContextSaveGState(c);
    CGContextTranslateCTM(c, r.origin.x, r.origin.y);
    if (_size.width > 0 && _size.height > 0) CGContextScaleCTM(c, r.size.width / _size.width, r.size.height / _size.height);
    if (flipped != _hflipped) { CGContextTranslateCTM(c, 0, _size.height); CGContextScaleCTM(c, 1, -1); }
    NSGraphicsContext *g = [NSGraphicsContext graphicsContextWithCGContext:c flipped:_hflipped];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:g];
    NSRect all = NSMakeRect(0, 0, _size.width, _size.height); BOOL ok = _handler ? _handler(all) : [(NSImageRep *)[_reps firstObject] drawInRect:all];   /* no bitmap: a representation that draws itself */
    [NSGraphicsContext restoreGraphicsState];
    CGContextRestoreGState(c);
    return ok;
}
- (void)drawInRect:(NSRect)r { mw_draw_image(self, r, nil, 1); }
- (void)drawInRect:(NSRect)r fromRect:(NSRect)f operation:(NSCompositingOperation)o fraction:(CGFloat)a {
    CGContextRef c = mw_cg();
    if (c) { CGContextSaveGState(c); CGContextSetBlendMode(c, mw_blend_mode(o)); }
    if (c && f.size.width > 0 && f.size.height > 0 && !NSEqualRects(f, NSMakeRect(0, 0, _size.width, _size.height))) {   /* a piece of it: all of it, scaled so that the piece fills r, clipped */
        CGImageRef all = [[self _mwBitmap] CGImage]; CGFloat kx = all ? CGImageGetWidth(all) / _size.width : 0, ky = all ? CGImageGetHeight(all) / _size.height : 0;
        CGRect cut = CGRectMake(f.origin.x * kx, (_size.height - NSMaxY(f)) * ky, f.size.width * kx, f.size.height * ky);
        CGImageRef piece = all && CGRectEqualToRect(cut, CGRectMake(round(cut.origin.x), round(cut.origin.y), round(cut.size.width), round(cut.size.height))) ? CGImageCreateWithImageInRect(all, cut) : NULL;
        if (piece) {   /* whole pixels: cut out, so that what is next to it does not bleed in */
            NSImage *p = [[[NSImage alloc] initWithCGImage:piece size:f.size] autorelease]; [p setTemplate:[self isTemplate]]; CGImageRelease(piece);
            mw_draw_image(p, r, nil, a); CGContextRestoreGState(c); return;
        }
        CGFloat sx = r.size.width / f.size.width, sy = r.size.height / f.size.height; BOOL flipped = [[NSGraphicsContext currentContext] isFlipped];
        CGContextClipToRect(c, r);
        r = NSMakeRect(r.origin.x - f.origin.x * sx, r.origin.y - (flipped ? _size.height - NSMaxY(f) : f.origin.y) * sy, _size.width * sx, _size.height * sy);
    }
    mw_draw_image(self, r, nil, a);
    if (c) CGContextRestoreGState(c);
}
- (void)drawAtPoint:(NSPoint)p fromRect:(NSRect)f operation:(NSCompositingOperation)o fraction:(CGFloat)a {
    [self drawInRect:NSMakeRect(p.x, p.y, _size.width, _size.height) fromRect:f operation:o fraction:a];
}
/* the calls before macOS 10.10: never scaled, and upwards from p in a flipped view too */
- (void)compositeToPoint:(NSPoint)p fromRect:(NSRect)f operation:(NSCompositingOperation)o {
    CGContextRef c = mw_cg();
    if (!c) return;
    BOOL flipped = [[NSGraphicsContext currentContext] isFlipped];
    [self drawInRect:NSMakeRect(p.x, flipped ? p.y - f.size.height : p.y, f.size.width, f.size.height) fromRect:f operation:o fraction:1];
}
- (void)compositeToPoint:(NSPoint)p operation:(NSCompositingOperation)o { [self compositeToPoint:p fromRect:NSMakeRect(0, 0, _size.width, _size.height) operation:o]; }
- (void)drawInRect:(NSRect)r fromRect:(NSRect)f operation:(NSCompositingOperation)o fraction:(CGFloat)a respectFlipped:(BOOL)rf hints:(NSDictionary *)h {
    [self drawInRect:r fromRect:f operation:o fraction:a];
}
@end
static void draw_mask(CGContextRef c, NSRect r, NSBitmapImageRep *b, NSColor *t) {   /* what it covers, painted with the tint */
    CGImageRef img = [b CGImage];
    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    uint8_t *m = malloc(w * h);
    const uint8_t *px = [b bitmapData];
    NSInteger bpr = [b bytesPerRow], bpp = [b bitsPerPixel] / 8;
    for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) m[y * w + x] = bpp == 4 ? px[y * bpr + x * 4 + 3] : 255;
    CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, m, w * h, free_data);
    CGImageRef mask = CGImageCreate(w, h, 8, 8, w, NULL, kCGImageAlphaOnly, dp, NULL, true, 0);
    CGContextSetFillColorWithColor(c, t.CGColor);
    CGContextDrawImage(c, r, mask);
    CGImageRelease(mask); CGDataProviderRelease(dp);
}
void mw_draw_image(NSImage *i, NSRect r, NSColor *tint, CGFloat alpha) {
    CGContextRef c = mw_cg();
    if (!c || !i || r.size.width <= 0 || r.size.height <= 0) return;
    BOOL flipped = [[NSGraphicsContext currentContext] isFlipped];
    NSColor *t = [i _mwSymbolColor] ?: tint ?: [NSColor labelColor];
    CGContextSaveGState(c);
    CGContextSetAlpha(c, alpha);
    NSString *sym = [i _mwSymbol];
    if (sym) draw_symbol(c, sym, flipped ? CGRectMake(r.origin.x, r.origin.y + r.size.height, r.size.width, -r.size.height) : r, t);
    else if ([i _mwBitmap]) {
        CGImageRef img = [[i _mwBitmap] CGImage];
        if (flipped) { CGContextTranslateCTM(c, r.origin.x, NSMaxY(r)); CGContextScaleCTM(c, 1, -1); r.origin = NSZeroPoint; } /* upright */
        if (i.isTemplate) { /* the image's alpha, painted with the tint */
            draw_mask(c, r, [i _mwBitmap], t);
        } else CGContextDrawImage(c, r, img);
    } else if (i.isTemplate && i.isValid) {   /* drawn at the size it has on the screen, then as the mask of a bitmap */
        CGAffineTransform m = CGContextGetCTM(c); CGFloat s = sqrt(fabs(m.a * m.d - m.b * m.c)); size_t w = (size_t)MAX(1, MIN(4096, ceil(r.size.width * s))), h = (size_t)MAX(1, MIN(4096, ceil(r.size.height * s))); NSBitmapImageRep *b = objc_getAssociatedObject(i, "mw_mask");
        if (!b || b.pixelsWide != (NSInteger)w || b.pixelsHigh != (NSInteger)h) {
            b = [[[NSBitmapImageRep alloc] _mwInitWidth:w height:h] autorelease]; [NSGraphicsContext saveGraphicsState]; [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:b]];
            [i _mwDrawHandlerIn:NSMakeRect(0, 0, w, h)]; [NSGraphicsContext restoreGraphicsState];
            objc_setAssociatedObject(i, "mw_mask", [i _mwDrawsItself] ? nil : b, OBJC_ASSOCIATION_RETAIN);   /* (a handler may paint something else the next time) */
        }
        if (flipped) { CGContextTranslateCTM(c, r.origin.x, NSMaxY(r)); CGContextScaleCTM(c, 1, -1); r.origin = NSZeroPoint; } draw_mask(c, r, b, t);
    } else if (i.isValid) [i _mwDrawHandlerIn:r];
    CGContextRestoreGState(c);
}

/* ======================================================================= the window compositor */
static void render_body(NSView *v, CGContextRef c, CGFloat alpha, CAMetalLayer **metal);
/* c's CTM: the superview's coordinates */
/* the cell's class comes from outside AppKit and draws something itself (the control's own -drawRect: is AppKit's) */
static BOOL mw_cell_is_custom(NSCell *cell, NSView *v) {
    static const char *appkit;
    if (!appkit) appkit = class_getImageName([NSCell class]);
    const char *im = class_getImageName(object_getClass(cell));
    if (!im || !appkit || !strcmp(im, appkit)) return NO;
    Class vc = object_getClass(v);   /* a control subclass that draws itself wins */
    return class_getMethodImplementation(vc, @selector(drawRect:)) == class_getMethodImplementation([NSControl class], @selector(drawRect:))
        || !strcmp(class_getImageName(vc) ?: "", appkit);
}
@interface NSView (MWOwnShadow) @property (copy) NSShadow *shadow; @end
static void render_view(NSView *v, CGContextRef c, CGFloat alpha, CAMetalLayer **metal) {
    if (v.isHidden || v.alphaValue <= 0) return;
    CALayer *L = v.layer;
    if (L && (L.isHidden || L.opacity <= 0)) return;
    NSRect f = v.frame, b = v.bounds;
    CGContextSaveGState(c);
    if (v.superview && v.superview.isFlipped) { CGContextTranslateCTM(c, f.origin.x, f.origin.y + f.size.height); CGContextScaleCTM(c, 1, -1); }
    else CGContextTranslateCTM(c, f.origin.x, f.origin.y);
    if (v.isFlipped) { CGContextTranslateCTM(c, 0, f.size.height); CGContextScaleCTM(c, 1, -1); }
    if (b.size.width > 0 && b.size.height > 0 && (b.size.width != f.size.width || b.size.height != f.size.height))
        CGContextScaleCTM(c, f.size.width / b.size.width, f.size.height / b.size.height);
    CGContextTranslateCTM(c, -b.origin.x, -b.origin.y);
    NSShadow *own = L ? v.shadow : nil; BOOL shaded = own ? own.shadowColor.alphaComponent > 0 : mw_layer_shadow(L, c, v.isFlipped); CGFloat in = alpha;
    if (own && shaded) CGContextSetShadowWithColor(c, NSSizeToCGSize(own.shadowOffset), own.shadowBlurRadius, own.shadowColor.CGColor); if (shaded) { CGContextSetAlpha(c, alpha); CGContextBeginTransparencyLayer(c, NULL); in = 1; }
    if (v.appearance) [v.appearance performAsCurrentDrawingAppearance:^{ render_body(v, c, in, metal); }];
    else render_body(v, c, in, metal);
    if (shaded) CGContextEndTransparencyLayer(c);
    CGContextRestoreGState(c);
}
/* c's CTM: the view's own (bounds) coordinates */
static void render_body(NSView *v, CGContextRef c, CGFloat alpha, CAMetalLayer **metal) {
    CALayer *L = v.layer;
    NSRect b = v.bounds;
    CGContextSaveGState(c);
    alpha *= v.alphaValue * (L ? L.opacity : 1);
    CGContextSetAlpha(c, alpha);
    CGFloat radius = L ? fmin(L.cornerRadius, fmin(b.size.width, b.size.height) / 2) : 0;
    if (radius > 0 && L.masksToBounds) {
        CGPathRef p = CGPathCreateWithRoundedRect(b, radius, radius, NULL);
        CGContextBeginPath(c); CGContextAddPath(c, p); CGContextClip(c); CGPathRelease(p);
    } else _mwCGContextClipToRectAligned(c, b);
    if (L) mw_clip_to_layer(L, c);
    NSGraphicsContext *g = [NSGraphicsContext graphicsContextWithCGContext:c flipped:v.isFlipped];
    [NSGraphicsContext setCurrentContext:g];
    if ([L isKindOfClass:[CAMetalLayer class]] && ![L _mwApart]) { if (!*metal) *metal = (CAMetalLayer *)L; }
    else if ([L isKindOfClass:[CAMetalLayer class]]) {
        NSUInteger w = 0, h = 0; NSData *px = [L _mwImageWidth:&w height:&h];
        CGDataProviderRef p = px ? CGDataProviderCreateWithCFData((CFDataRef)px) : NULL; CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGImageRef i = p ? CGImageCreate(w, h, 8, 32, w * 4, cs, (L.isOpaque ? kCGImageAlphaNoneSkipFirst : kCGImageAlphaPremultipliedFirst) | kCGBitmapByteOrder32Little, p, NULL, false, kCGRenderingIntentDefault) : NULL;
        CGContextSaveGState(c);
        if (v.isFlipped) { CGContextTranslateCTM(c, 0, 2 * b.origin.y + b.size.height); CGContextScaleCTM(c, 1, -1); }
        if (i) CGContextDrawImage(c, b, i);
        CGContextRestoreGState(c);
        CGImageRelease(i); CGDataProviderRelease(p); CGColorSpaceRelease(cs);
    }
    else {
        if (L && v.wantsUpdateLayer) [v updateLayer];
        if (L.backgroundColor) mw_fill_round(b, radius, [NSColor colorWithCGColor:L.backgroundColor]);
        id contents = L.contents;
        if ([contents isKindOfClass:[NSImage class]]) mw_draw_image(contents, b, nil, 1);
        else if ([contents isKindOfClass:NSClassFromString(@"_MWCGImage")]) {
            CGContextSaveGState(c);
            if (v.isFlipped) { CGContextTranslateCTM(c, 0, 2 * b.origin.y + b.size.height); CGContextScaleCTM(c, 1, -1); }
            CGContextDrawImage(c, b, (CGImageRef)contents);
            CGContextRestoreGState(c);
        }
        NSCell *cell = [v isKindOfClass:[NSControl class]] ? [(id)v _mwOwnCell] : nil;
        if (cell && mw_cell_is_custom(cell, v)) {   /* a cell subclass of the app's draws its control */
            CGContextSaveGState(c);
            [cell drawWithFrame:b inView:v];
            CGContextRestoreGState(c);
            [NSGraphicsContext setCurrentContext:g];
        } else if (!(L && v.wantsUpdateLayer) && [v methodForSelector:@selector(drawRect:)] != method_getImplementation(class_getInstanceMethod([NSView class], @selector(drawRect:)))) {
            CGContextSaveGState(c);
            [v drawRect:b];
            CGContextRestoreGState(c);
            [NSGraphicsContext setCurrentContext:g];
        }
        if (L && [L class] != [CALayer class]) { CGContextSaveGState(c); [L drawInContext:c]; CGContextRestoreGState(c); [NSGraphicsContext setCurrentContext:g]; }   /* a layer of its own kind (makeBackingLayer) */
        if (L.sublayers.count) mw_draw_sublayers(L, c, alpha, v.isFlipped);
        if (L.borderWidth > 0 && L.borderColor) mw_stroke_round(b, radius, L.borderWidth, [NSColor colorWithCGColor:L.borderColor]);
    }
    for (NSView *s in v.subviews) render_view(s, c, alpha, metal);
    CGContextRestoreGState(c);
}
/* -[NSView cacheDisplayInRect:toBitmapImageRep:]: the view and its subviews, without the window behind them */
void mw_cache_display(NSView *v, NSRect r, NSBitmapImageRep *rep) {
    CGContextRef c = [rep _mwNewCGContext];
    if (!c || r.size.width <= 0 || r.size.height <= 0) { CGContextRelease(c); return; }
    CGContextSaveGState(c); CGContextSetBlendMode(c, kCGBlendModeClear); CGContextFillRect(c, CGRectMake(0, 0, rep.size.width, rep.size.height)); CGContextRestoreGState(c);
    CGContextScaleCTM(c, rep.size.width / r.size.width, rep.size.height / r.size.height);
    if (v.isFlipped) { CGContextTranslateCTM(c, 0, r.size.height); CGContextScaleCTM(c, 1, -1); }
    CGContextTranslateCTM(c, -r.origin.x, -r.origin.y);
    NSGraphicsContext *saved = [[NSGraphicsContext currentContext] retain];
    __block CAMetalLayer *m = nil;
    [v.effectiveAppearance performAsCurrentDrawingAppearance:^{ render_body(v, c, 1, &m); }];
    [NSGraphicsContext setCurrentContext:saved];
    [saved release];
    CGContextRelease(c);
}
/* draws a view tree into c (CTM: the view's superview coordinates); used by the compositor and cacheDisplayInRect: */
void mw_render_view_into(NSView *v, CGContextRef c, CAMetalLayer **metal) {
    NSGraphicsContext *saved = [[NSGraphicsContext currentContext] retain];
    CAMetalLayer *m = nil;
    render_view(v, c, 1, metal ? metal : &m);
    [NSGraphicsContext setCurrentContext:saved];
    [saved release];
}
static CAMetalLayer *find_metal(NSView *v) {
    if (v.isHidden) return nil;
    if ([v.layer isKindOfClass:[CAMetalLayer class]] && ![v.layer _mwApart]) return (CAMetalLayer *)v.layer;
    for (NSView *s in v.subviews) { CAMetalLayer *m = find_metal(s); if (m) return m; }
    return nil;
}
static void metal_views(NSView *v, NSMutableArray *a) {
    if (v.isHidden) return;
    if ([v.layer isKindOfClass:[CAMetalLayer class]]) [a addObject:v];
    for (NSView *s in v.subviews) metal_views(s, a);
}
/* the only Metal view of a window, over all of it (a game): it presents to the window. Any other one draws apart */
void mw_metal_modes(NSView *root) {
    NSMutableArray *a = [NSMutableArray array]; metal_views(root, a);
    for (NSView *v in a) {
        NSRect r = [v convertRect:v.bounds toView:root], b = root.bounds;
        BOOL whole = a.count == 1 && NSMinX(r) <= NSMinX(b) + 1 && NSMinY(r) <= NSMinY(b) + 1 && NSMaxX(r) >= NSMaxX(b) - 1 && NSMaxY(r) >= NSMaxY(b) - 1;
        if (whole == ![v.layer _mwApart]) continue;
        NSWindow *w = v.window;
        [v.layer _mwSetApart:whole ? nil : ^{ dispatch_async(dispatch_get_main_queue(), ^{ [w _mwSetNeedsRender]; }); }];
    }
}
BOOL mw_has_gpu_view(NSView *v) { if ([v isKindOfClass:objc_getClass("NSOpenGLView")]) return YES; if (find_metal(v)) return YES; for (NSView *s in v.subviews) if (mw_has_gpu_view(s)) return YES; return NO; }
static void render_window(NSWindow *w);
void mw_render_window(NSWindow *w) {
    static char key;
    if (w.isVisible && (w.styleMask & NSWindowStyleMaskTitled)) {   /* the title bar and the menus go with it */
        NSNumber *d = @([w.effectiveAppearance.name rangeOfString:@"Dark"].location != NSNotFound);
        if (![objc_getAssociatedObject(w, &key) isEqual:d]) { objc_setAssociatedObject(w, &key, d, OBJC_ASSOCIATION_RETAIN); ui(UI_WINDOW_SET, [w _mwId], UI_W_DARK, d.boolValue, 0, 0); }
    }
    [w.effectiveAppearance performAsCurrentDrawingAppearance:^{ render_window(w); }];
}
static void render_window(NSWindow *w) {
    NSView *root = [w _mwRootView];
    if (!root || !w.isVisible) return;
    CGFloat s = w.backingScaleFactor;
    if (mw_gl_render_window(w, root, s)) return;
    NSSize sz = root.frame.size;
    size_t pw = (size_t)lround(sz.width * s), ph = (size_t)lround(sz.height * s);
    if (!pw || !ph) return;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(NULL, pw, ph, 8, pw * 4, cs, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(cs);
    if (!c) return;
    CGContextScaleCTM(c, s, s); _mwCGContextSetUnit(c, s);
    /* the content view sits at the origin of the window's content */
    CGContextTranslateCTM(c, -root.frame.origin.x, -root.frame.origin.y);
    mw_metal_modes(root);
    CAMetalLayer *metal = nil;
    /* with a Metal view the other views go over its image (transparent background); otherwise the window's background */
    if (!find_metal(root)) {
        BOOL pop = [w isKindOfClass:NSClassFromString(@"MWPopoverWindow")];
        NSColor *bg = w.backgroundColor ? w.backgroundColor : [NSColor windowBackgroundColor];
        if (bg.alphaComponent < 1 && (w.styleMask & NSWindowStyleMaskTitled)) { CGContextSetFillColorWithColor(c, [NSColor windowBackgroundColor].CGColor); CGContextFillRect(c, root.frame); }   /* the host's windows with a title are not seen through: what shows on a Mac is the material of its bar */
        if (mw_glass_on() && ((w.styleMask & NSWindowStyleMaskTitled) || pop) && (!w.backgroundColor || [w.backgroundColor isEqual:[NSColor windowBackgroundColor]]))
{
            static char key; NSNumber *through = objc_getAssociatedObject(w, &key);
            if (!through) { through = @(ui(UI_WINDOW_SET, [w _mwId], UI_W_BACKDROP, 1, 0, 0) == 1); objc_setAssociatedObject(w, &key, through, OBJC_ASSOCIATION_RETAIN); }
            mw_glass_backdrop(c, root.frame, through.boolValue ? .55 : 1);
            if (pop) { ui(UI_WINDOW_SET, [w _mwId], UI_W_ROUND, lround(12 * s), 0, 0); mw_glass(root.frame, 12, nil, 0); }
        }
        else { CGContextSetFillColorWithColor(c, bg.CGColor); CGContextFillRect(c, root.frame); }
    }
    mw_render_view_into(root, c, &metal); mw_drag_draw(w, c);
    const uint8_t *px = CGBitmapContextGetData(c);
    if (metal) {
        BOOL any = NO;
        for (size_t i = 3, n = pw * ph * 4; i < n && !any; i += 4) any = px[i] != 0;
        [metal _mwSetOverlay:any ? px : NULL width:pw height:ph];
    } else {
        MwImage img = {(uint32_t)pw, (uint32_t)ph, (void *)px};
        /* a borderless window that is not opaque and has a see-through background: per-pixel alpha on the host */
        BOOL clear = !w.isOpaque && !(w.styleMask & NSWindowStyleMaskTitled) && (!w.backgroundColor || w.backgroundColor.alphaComponent < 1);
        if (clear != [w _mwTransparent]) { [w _mwSetTransparent:clear]; ui(UI_WINDOW_SET, [w _mwId], UI_W_TRANSPARENT, clear, 0, 0); }
        ui(UI_PRESENT, [w _mwId], U(&img), 0, 0, 0);
    }
    CGContextRelease(c);
}
NSString *const NSImageCompressionFactor = @"NSImageCompressionFactor";

/* ======================================================================= UniformTypeIdentifiers (image types), ImageIO (writing) */
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#define UTTYPES(X) X(InternetLocation, "com.apple.internet-location") X(PNG, "public.png") X(JPEG, "public.jpeg") X(TIFF, "public.tiff") X(GIF, "com.compuserve.gif") X(BMP, "com.microsoft.bmp") X(Image, "public.image") X(Data, "public.data") X(Item, "public.item") X(Content, "public.content") X(Directory, "public.directory") X(Folder, "public.folder") X(Volume, "public.volume") X(Package, "com.apple.package") X(Bundle, "com.apple.bundle") X(Application, "com.apple.application") X(ApplicationBundle, "com.apple.application-bundle") X(Executable, "public.executable") X(UnixExecutable, "public.unix-executable") X(Text, "public.text") X(PlainText, "public.plain-text") X(UTF8PlainText, "public.utf8-plain-text") X(SourceCode, "public.source-code") X(HTML, "public.html") X(XML, "public.xml") X(JSON, "public.json") X(YAML, "public.yaml") X(RTF, "public.rtf") X(RTFD, "com.apple.rtfd") X(FlatRTFD, "com.apple.flat-rtfd") X(PropertyList, "com.apple.property-list") X(CommaSeparatedText, "public.comma-separated-values-text") X(PDF, "com.adobe.pdf") X(URL, "public.url") X(FileURL, "public.file-url") X(SVG, "public.svg-image") X(HEIC, "public.heic") X(WebP, "org.webmproject.webp") X(ICO, "com.microsoft.ico") X(ICNS, "com.apple.icns") X(Movie, "public.movie") X(Video, "public.video") X(Audio, "public.audio") X(MP3, "public.mp3") X(MPEG4Movie, "public.mpeg-4") X(QuickTimeMovie, "com.apple.quicktime-movie") X(WAV, "com.microsoft.waveform-audio") X(Archive, "public.archive") X(ZIP, "public.zip-archive") X(GZIP, "org.gnu.gnu-zip-archive") X(DiskImage, "public.disk-image") X(Font, "public.font") X(ShellScript, "public.shell-script")
#define UT_VAR(n, i) UTType *UTType##n;
UTTYPES(UT_VAR)
/* the types themselves, their tags and what they conform to: foundation/uti.m */
extern void mw_uti_declare(NSString *n, NSString *up); extern NSString *mw_uti_for(NSString *cls, NSString *tag, NSString *in), *mw_uti_tag(NSString *n, NSString *cls), *mw_uti_text(NSString *n), *mw_uti_of_file(NSString *p); extern BOOL mw_uti_conforms(NSString *a, NSString *b), mw_uti_known(NSString *n); extern NSArray *mw_uti_parents(NSString *n), *mw_uti_tags(NSString *n, BOOL mime);
#define EXT @"public.filename-extension"
#define MIME @"public.mime-type"
@implementation UTType { NSString *_id; }
+ (void)load {
#define UT_SET(n, i) UTType##n = [[self _of:@i] retain];
    UTTYPES(UT_SET)
}
+ (instancetype)_of:(NSString *)i { if (!i) return nil; UTType *t = [[self new] autorelease]; t->_id = [i copy]; return t; }
+ (instancetype)typeWithIdentifier:(NSString *)i { return [i hasPrefix:@"dyn."] || mw_uti_known(i) ? [self _of:i] : nil; }
+ (instancetype)typeWithTag:(NSString *)t tagClass:(NSString *)c conformingToType:(UTType *)in { return [self _of:mw_uti_for(c, t, in ? in->_id : nil)]; }
+ (instancetype)typeWithFilenameExtension:(NSString *)e { return [self typeWithTag:e tagClass:EXT conformingToType:nil]; } + (instancetype)typeWithFilenameExtension:(NSString *)e conformingToType:(UTType *)in { return [self typeWithTag:e tagClass:EXT conformingToType:in]; }
+ (instancetype)typeWithMIMEType:(NSString *)m { return [self typeWithTag:m tagClass:MIME conformingToType:nil]; } + (instancetype)typeWithMIMEType:(NSString *)m conformingToType:(UTType *)in { return [self typeWithTag:m tagClass:MIME conformingToType:in]; }
+ (NSArray *)typesWithTag:(NSString *)t tagClass:(NSString *)c conformingToType:(UTType *)in { UTType *x = [self typeWithTag:t tagClass:c conformingToType:in]; return x ? @[x] : @[]; }   /* ponytail: the first declared only */
+ (instancetype)exportedTypeWithIdentifier:(NSString *)i conformingToType:(UTType *)t { mw_uti_declare(i, t ? t->_id : nil); return [self _of:i]; } + (instancetype)importedTypeWithIdentifier:(NSString *)i conformingToType:(UTType *)t { return [self exportedTypeWithIdentifier:i conformingToType:t]; }
+ (instancetype)exportedTypeWithIdentifier:(NSString *)i { return [self exportedTypeWithIdentifier:i conformingToType:nil]; } + (instancetype)importedTypeWithIdentifier:(NSString *)i { return [self exportedTypeWithIdentifier:i conformingToType:nil]; }
- (void)dealloc { [_id release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSString *)identifier { return _id; }
- (NSString *)preferredFilenameExtension { return mw_uti_tag(_id, EXT); } - (NSString *)preferredMIMEType { return mw_uti_tag(_id, MIME); } - (NSString *)localizedDescription { return mw_uti_text(_id); } - (NSDictionary *)tags { return @{EXT: mw_uti_tags(_id, NO) ?: @[], MIME: mw_uti_tags(_id, YES) ?: @[]}; }
- (BOOL)conformsToType:(UTType *)t { return t && mw_uti_conforms(_id, t->_id); } - (BOOL)isSubtypeOfType:(UTType *)t { return ![self isEqual:t] && [self conformsToType:t]; } - (BOOL)isSupertypeOfType:(UTType *)t { return [t isSubtypeOfType:self]; }
- (NSSet *)supertypes { NSMutableSet *r = [NSMutableSet set]; for (NSString *p in mw_uti_parents(_id)) { UTType *t = [UTType _of:p]; [r addObject:t]; [r unionSet:[t supertypes]]; } return r; }
- (BOOL)isDynamic { return [_id hasPrefix:@"dyn."]; } - (BOOL)isDeclared { return mw_uti_known(_id); } - (BOOL)isPublicType { return [_id hasPrefix:@"public."]; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[UTType class]] && [_id isEqual:((UTType *)o)->_id]; }
- (NSUInteger)hash { return _id.hash; }
- (NSString *)description { return _id; }
@end
@implementation NSWorkspace (ScionTypes)
- (NSString *)typeOfFile:(NSString *)p error:(NSError **)e { NSString *t = mw_uti_of_file(p); if (!t && e) *e = [NSError errorWithDomain:NSCocoaErrorDomain code:260 userInfo:@{NSFilePathErrorKey: p ?: @""}]; return t; }
- (BOOL)type:(NSString *)a conformsToType:(NSString *)b { return mw_uti_conforms(a, b); } - (NSString *)localizedDescriptionForType:(NSString *)t { return mw_uti_text(t); } - (NSString *)preferredFilenameExtensionForType:(NSString *)t { return mw_uti_tag(t, EXT); } - (BOOL)filenameExtension:(NSString *)e isValidForType:(NSString *)t { return mw_uti_conforms(mw_uti_for(EXT, e, nil), t); }
- (NSImage *)iconForContentType:(UTType *)t { return [self iconForFileType:t.preferredFilenameExtension ?: @""]; }
@end

/* a CGImageDestinationRef is this object (CFRelease releases it); the image is encoded when finalized */
@interface _MWImageDestination : NSObject { @public NSString *_path; NSMutableData *_data; NSBitmapImageFileType _type; NSBitmapImageRep *_rep; NSDictionary *_props; int _images; NSMutableArray *_frames, *_delays; NSInteger _loop; } @end
@implementation _MWImageDestination
- (void)dealloc { [_path release]; [_data release]; [_rep release]; [_props release]; [_frames release]; [_delays release]; [super dealloc]; }
@end
CFStringRef const kCGImageDestinationLossyCompressionQuality = CFSTR("kCGImageDestinationLossyCompressionQuality");
static _MWImageDestination *mw_dest(CFStringRef type) {
    NSString *t = (NSString *)type;
    if (!t) return nil;
    _MWImageDestination *d = [_MWImageDestination new]; d->_loop = -1;
    d->_type = [t isEqual:@"public.jpeg"] ? NSBitmapImageFileTypeJPEG : [t isEqual:@"public.tiff"] ? NSBitmapImageFileTypeTIFF
             : [t isEqual:@"com.compuserve.gif"] ? NSBitmapImageFileTypeGIF : [t isEqual:@"com.microsoft.bmp"] ? NSBitmapImageFileTypeBMP : NSBitmapImageFileTypePNG;
    return d;
}
CGImageDestinationRef CGImageDestinationCreateWithURL(CFURLRef url, CFStringRef type, size_t count, CFDictionaryRef options) {
    NSString *path = [(NSURL *)url path];
    _MWImageDestination *d = path ? mw_dest(type) : nil;
    if (d) d->_path = [path copy];
    return (CGImageDestinationRef)d;
}
/* the encoded image is appended to data when finalized */
CGImageDestinationRef CGImageDestinationCreateWithData(CFMutableDataRef data, CFStringRef type, size_t count, CFDictionaryRef options) {
    _MWImageDestination *d = data ? mw_dest(type) : nil;
    if (d) d->_data = [(NSMutableData *)data retain];
    return (CGImageDestinationRef)d;
}
void CGImageDestinationAddImage(CGImageDestinationRef d, CGImageRef image, CFDictionaryRef properties) {
    _MWImageDestination *x = (_MWImageDestination *)d;
    if (!x || !image) return;
    x->_images++;
    [x->_rep release]; x->_rep = [[NSBitmapImageRep alloc] initWithCGImage:image];
    if (x->_type == NSBitmapImageFileTypeGIF) {   /* (its frames wait here) */
        if (!x->_frames) { x->_frames = [NSMutableArray new]; x->_delays = [NSMutableArray new]; }
        NSDictionary *g = [(NSDictionary *)properties objectForKey:(NSString *)kCGImagePropertyGIFDictionary];
        [x->_frames addObject:x->_rep]; [x->_delays addObject:g[(NSString *)kCGImagePropertyGIFUnclampedDelayTime] ?: g[(NSString *)kCGImagePropertyGIFDelayTime] ?: @0];
    }
    NSNumber *q = [(NSDictionary *)properties objectForKey:(NSString *)kCGImageDestinationLossyCompressionQuality];
    [x->_props release]; x->_props = [(q ? @{NSImageCompressionFactor: q} : @{}) retain];
}
bool CGImageDestinationFinalize(CGImageDestinationRef d) {
    _MWImageDestination *x = (_MWImageDestination *)d;
    /* ponytail: one image a file, but for GIF: a TIFF of several is not written, rather than one with its last image alone */
    NSData *data = x && x->_frames ? mw_gif_write(x->_frames, x->_delays, x->_loop) : x && x->_images == 1 ? [x->_rep representationUsingType:x->_type properties:x->_props ?: @{}] : nil;
    if (!data) return false;
    if (x->_data) { [x->_data appendData:data]; return true; }
    return [data writeToFile:x->_path atomically:YES];
}

void CGImageDestinationSetProperties(CGImageDestinationRef d, CFDictionaryRef properties) {
    NSNumber *n = [(NSDictionary *)properties objectForKey:(NSString *)kCGImagePropertyGIFDictionary][(NSString *)kCGImagePropertyGIFLoopCount];
    if (d && n) ((_MWImageDestination *)d)->_loop = n.integerValue;
}

/* a CGImageSourceRef is this object: the encoded bytes, decoded (by NSBitmapImageRep) when an image is asked for */
@interface _MWImageSource : NSObject { @public NSData *_data; NSBitmapImageRep *_rep; MWGif *_gif; BOOL _asked; } @end
@implementation _MWImageSource
- (void)dealloc { [_data release]; [_rep release]; [_gif release]; [super dealloc]; }
- (MWGif *)gif { @synchronized(self) { if (!_asked) { _asked = YES; _gif = [[MWGif alloc] initWithData:_data]; } } return _gif; }   /* nil: not a GIF */
- (NSBitmapImageRep *)repAt:(size_t)i { MWGif *g = [self gif]; if (g) @synchronized(g) { return [g frameAt:i]; } return i ? nil : [self rep]; }
- (NSBitmapImageRep *)rep { if (!_rep) _rep = [[NSBitmapImageRep alloc] initWithData:_data]; return _rep; }
@end
CFStringRef const kCGImagePropertyPixelWidth = CFSTR("PixelWidth"), kCGImagePropertyPixelHeight = CFSTR("PixelHeight");
CFStringRef const kCGImageSourceThumbnailMaxPixelSize = CFSTR("kCGImageSourceThumbnailMaxPixelSize");
CFStringRef const kCGImageSourceCreateThumbnailFromImageAlways = CFSTR("kCGImageSourceCreateThumbnailFromImageAlways");
CFStringRef const kCGImageSourceCreateThumbnailFromImageIfAbsent = CFSTR("kCGImageSourceCreateThumbnailFromImageIfAbsent");
CFStringRef const kCGImageSourceCreateThumbnailWithTransform = CFSTR("kCGImageSourceCreateThumbnailWithTransform");
CFStringRef const kCGImageSourceShouldCache = CFSTR("kCGImageSourceShouldCache");
CFStringRef const kCGImageSourceShouldCacheImmediately = CFSTR("kCGImageSourceShouldCacheImmediately");
CGImageSourceRef CGImageSourceCreateWithData(CFDataRef data, CFDictionaryRef options) {
    if (!data) return NULL;
    _MWImageSource *s = [_MWImageSource new];
    s->_data = [(NSData *)data copy];
    return (CGImageSourceRef)s;
}
CGImageSourceRef CGImageSourceCreateWithURL(CFURLRef url, CFDictionaryRef options) {
    NSData *d = url ? [NSData dataWithContentsOfURL:(NSURL *)url] : nil;
    return d ? CGImageSourceCreateWithData((CFDataRef)d, options) : NULL;
}
size_t CGImageSourceGetCount(CGImageSourceRef s) { _MWImageSource *x = (_MWImageSource *)s; return [x gif] ? [x gif].count : [x rep] ? 1 : 0; }   /* ponytail: one image, but for GIF */
CFStringRef CGImageSourceGetType(CGImageSourceRef s) {   /* by its first bytes; NULL when no format that is read here */
    const uint8_t *b = s ? ((_MWImageSource *)s)->_data.bytes : NULL; NSUInteger n = b ? ((_MWImageSource *)s)->_data.length : 0; if (n < 12) return NULL;
    static const struct { const char *magic; int n; CFStringRef type; } k[] = {{"\x89PNG", 4, CFSTR("public.png")}, {"\xff\xd8\xff", 3, CFSTR("public.jpeg")}, {"GIF8", 4, CFSTR("com.compuserve.gif")}, {"II*\0", 4, CFSTR("public.tiff")}, {"MM\0*", 4, CFSTR("public.tiff")}, {"BM", 2, CFSTR("com.microsoft.bmp")}, {"icns", 4, CFSTR("com.apple.icns")}, {"\0\0\1\0", 4, CFSTR("com.microsoft.ico")}};
    for (size_t i = 0; i < sizeof k / sizeof *k; i++) if (!memcmp(b, k[i].magic, (size_t)k[i].n)) return k[i].type;
    return NULL;
}
CFArrayRef CGImageDestinationCopyTypeIdentifiers(void) { return (CFArrayRef)[@[@"public.png", @"public.jpeg", @"public.tiff", @"com.compuserve.gif", @"com.microsoft.bmp"] retain]; }
CGImageRef CGImageSourceCreateImageAtIndex(CGImageSourceRef s, size_t i, CFDictionaryRef options) {
    NSBitmapImageRep *r = [(_MWImageSource *)s repAt:i];
    return r ? CGImageRetain([r CGImage]) : NULL;
}
void CGImageDestinationAddImageFromSource(CGImageDestinationRef d, CGImageSourceRef s, size_t i, CFDictionaryRef properties) {
    CGImageRef m = CGImageSourceCreateImageAtIndex(s, i, NULL);
    CGImageDestinationAddImage(d, m, properties); CGImageRelease(m);
}
CFDictionaryRef CGImageSourceCopyProperties(CGImageSourceRef s, CFDictionaryRef options) {
    _MWImageSource *x = (_MWImageSource *)s; if (![x rep]) return NULL;
    NSMutableDictionary *p = [@{@"FileSize": @(x->_data.length)} mutableCopy]; if ([x gif]) p[(NSString *)kCGImagePropertyGIFDictionary] = @{(NSString *)kCGImagePropertyGIFLoopCount: @([x gif].loop)};
    return (CFDictionaryRef)p;
}
CFDictionaryRef CGImageSourceCopyPropertiesAtIndex(CGImageSourceRef s, size_t i, CFDictionaryRef options) {
    _MWImageSource *x = (_MWImageSource *)s; MWGif *g = [x gif]; if (g && i >= g.count) return NULL;
    NSBitmapImageRep *r = i && !g ? nil : [x rep];
    if (!r) return NULL;
    NSMutableDictionary *p = [@{(NSString *)kCGImagePropertyPixelWidth: @(r.pixelsWide), (NSString *)kCGImagePropertyPixelHeight: @(r.pixelsHigh)} mutableCopy];
    if (g) { double t = [g delayAt:i]; p[(NSString *)kCGImagePropertyGIFDictionary] = @{(NSString *)kCGImagePropertyGIFUnclampedDelayTime: @(t), (NSString *)kCGImagePropertyGIFDelayTime: @(t < 0.02 ? 0.1 : t)}; }
    return (CFDictionaryRef)p;
}
/* the image scaled down so its longer side is at most kCGImageSourceThumbnailMaxPixelSize (never up); ponytail: no EXIF
   thumbnails or orientation, so every option to make one from the image is taken as yes */
CGImageRef CGImageSourceCreateThumbnailAtIndex(CGImageSourceRef s, size_t i, CFDictionaryRef options) {
    CGImageRef full = CGImageSourceCreateImageAtIndex(s, i, options);
    if (!full) return NULL;
    double w = CGImageGetWidth(full), h = CGImageGetHeight(full), side = w > h ? w : h;
    NSNumber *max = [(NSDictionary *)options objectForKey:(NSString *)kCGImageSourceThumbnailMaxPixelSize];
    double k = max && max.doubleValue > 0 && side > max.doubleValue ? max.doubleValue / side : 1;
    if (k == 1) return full;
    size_t tw = (size_t)(w * k + 0.5) ?: 1, th = (size_t)(h * k + 0.5) ?: 1;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(NULL, tw, th, 8, tw * 4, cs, kCGImageAlphaPremultipliedLast);
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    CGContextDrawImage(c, CGRectMake(0, 0, tw, th), full);
    CGImageRef thumb = CGBitmapContextCreateImage(c);
    CGContextRelease(c); CGColorSpaceRelease(cs); CGImageRelease(full);
    return thumb;
}
