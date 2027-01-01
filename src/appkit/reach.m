/* reach.m — small things that apps ask for and had no place of their own: CGLayer, paths taken apart (reversed, flattened, a rectangle or not),
 * CADisplayLink for a view, a window or a screen, the key views around one, a grid's rows and columns moved */
#import "internal.h"
#include <math.h>
void CGContextClipToMask(CGContextRef c, CGRect r, CGImageRef m);

/* ---------------- CGLayer: what is drawn once and painted many times. A bitmap at the scale of the context it is for */
@interface _MWLayer : NSObject { @public CGContextRef c; CGSize size; } @end
@implementation _MWLayer - (void)dealloc { CGContextRelease(c); [super dealloc]; } @end
typedef _MWLayer *CGLayerRef;
CGLayerRef CGLayerCreateWithContext(CGContextRef to, CGSize s, CFDictionaryRef aux) {
    CGAffineTransform m = CGContextGetCTM(to); CGFloat k = fmin(4, fmax(1, ceil(sqrt(fabs(m.a * m.d - m.b * m.c)) - .01)));
    if (!(s.width > 0 && s.height > 0 && s.width * k <= 16384 && s.height * k <= 16384)) return NULL;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); size_t w = (size_t)ceil(s.width * k), h = (size_t)ceil(s.height * k);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast); CGColorSpaceRelease(cs); if (!c) return NULL;
    CGContextScaleCTM(c, w / s.width, h / s.height); _MWLayer *l = [[_MWLayer alloc] init]; l->c = c; l->size = s; return l;
}
CGLayerRef CGLayerRetain(CGLayerRef l) { return [l retain]; } void CGLayerRelease(CGLayerRef l) { [l release]; }
CGSize CGLayerGetSize(CGLayerRef l) { return l ? l->size : CGSizeZero; } CGContextRef CGLayerGetContext(CGLayerRef l) { return l ? l->c : NULL; }
void CGContextDrawLayerInRect(CGContextRef c, CGRect r, CGLayerRef l) { if (!c || !l) return; CGImageRef i = CGBitmapContextCreateImage(l->c); CGContextDrawImage(c, r, i); CGImageRelease(i); }
void CGContextDrawLayerAtPoint(CGContextRef c, CGPoint p, CGLayerRef l) { if (l) CGContextDrawLayerInRect(c, CGRectMake(p.x, p.y, l->size.width, l->size.height), l); }
CGImageRef CGImageCreateWithMask(CGImageRef im, CGImageRef mask) {
    if (!im || !mask) return NULL; size_t w = CGImageGetWidth(im), h = CGImageGetHeight(im); CGRect r = CGRectMake(0, 0, w, h);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast); CGColorSpaceRelease(cs); if (!c) return NULL;
    CGContextClipToMask(c, r, mask); CGContextDrawImage(c, r, im); CGImageRef o = CGBitmapContextCreateImage(c); CGContextRelease(c); return o;
}
bool CGColorEqualToColor(CGColorRef a, CGColorRef b) {
    if (a == b) return true; if (!a || !b) return false; size_t n = CGColorGetNumberOfComponents(a); if (n != CGColorGetNumberOfComponents(b)) return false;
    const CGFloat *x = CGColorGetComponents(a), *y = CGColorGetComponents(b); for (size_t i = 0; i < n; i++) if (fabs(x[i] - y[i]) > 1e-6) return false; return true;
}
bool CATransform3DEqualToTransform(CATransform3D a, CATransform3D b) { return !memcmp(&a, &b, sizeof a); } bool CATransform3DIsIdentity(CATransform3D t) { return CATransform3DEqualToTransform(t, CATransform3DIdentity); }

/* ---------------- paths, as a list of steps */
struct step { int type; CGPoint p[3]; }; struct steps { struct step *s; size_t n, cap; };
static int points_of(int type) { return type == kCGPathElementAddQuadCurveToPoint ? 2 : type == kCGPathElementAddCurveToPoint ? 3 : type == kCGPathElementCloseSubpath ? 0 : 1; }
static void take_step(void *info, const CGPathElement *e) {
    struct steps *l = info; if (l->n == l->cap) l->s = realloc(l->s, (l->cap = l->cap * 2 + 16) * sizeof *l->s);
    struct step *s = &l->s[l->n++]; s->type = (int)e->type; memcpy(s->p, e->points, sizeof(CGPoint) * (size_t)points_of(s->type));
}
static struct steps steps_of(CGPathRef p) { struct steps l = {0}; if (p) CGPathApply(p, &l, take_step); return l; }
static void call_block(void *b, const CGPathElement *e) { ((void (^)(const CGPathElement *))b)(e); }
void CGPathApplyWithBlock(CGPathRef p, void (^b)(const CGPathElement *)) { CGPathApply(p, b, call_block); }
CGMutablePathRef CGPathCreateMutableCopyByTransformingPath(CGPathRef p, const CGAffineTransform *t) { if (!p) return NULL; CGMutablePathRef o = CGPathCreateMutable(); CGPathAddPath(o, t, p); return o; }
bool CGPathEqualToPath(CGPathRef a, CGPathRef b) {
    if (a == b) return true; if (!a || !b) return false; struct steps x = steps_of(a), y = steps_of(b); bool same = x.n == y.n;
    for (size_t i = 0; same && i < x.n; i++) same = x.s[i].type == y.s[i].type && !memcmp(x.s[i].p, y.s[i].p, sizeof(CGPoint) * (size_t)points_of(x.s[i].type)); free(x.s); free(y.s); return same;
}
bool CGPathIsRect(CGPathRef p, CGRect *out) {
    struct steps l = steps_of(p); CGPoint c[5]; int n = 0; bool ok = l.n >= 4, closed = false;
    for (size_t i = 0; ok && i < l.n; i++) {
        int t = l.s[i].type; if (t == kCGPathElementCloseSubpath) { closed = true; ok = i + 1 == l.n; } else if (n < 5 && t == (i ? kCGPathElementAddLineToPoint : kCGPathElementMoveToPoint)) c[n++] = l.s[i].p[0]; else ok = false;
    }
    free(l.s); if (ok && n == 5) ok = CGPointEqualToPoint(c[4], c[0]); else ok = ok && n == 4 && closed;
    ok = ok && ((c[0].y == c[1].y && c[1].x == c[2].x && c[2].y == c[3].y && c[3].x == c[0].x) || (c[0].x == c[1].x && c[1].y == c[2].y && c[2].x == c[3].x && c[3].y == c[0].y));
    if (ok && out) *out = CGRectMake(fmin(c[0].x, c[2].x), fmin(c[0].y, c[2].y), fabs(c[2].x - c[0].x), fabs(c[2].y - c[0].y)); return ok;
}
CGPathRef CGPathCreateCopyByFlattening(CGPathRef p, CGFloat flat) {
    if (!p) return NULL; struct steps l = steps_of(p); CGMutablePathRef o = CGPathCreateMutable(); CGPoint at = {0, 0}, from = {0, 0}; if (!(flat > 0.01)) flat = 0.01;
    for (size_t i = 0; i < l.n; i++) {
        struct step *s = &l.s[i]; int n = points_of(s->type);
        if (n == 0) { CGPathCloseSubpath(o); at = from; continue; }
        if (s->type == kCGPathElementMoveToPoint) { CGPathMoveToPoint(o, NULL, s->p[0].x, s->p[0].y); from = at = s->p[0]; continue; }
        if (n == 1) { CGPathAddLineToPoint(o, NULL, s->p[0].x, s->p[0].y); at = s->p[0]; continue; }
        CGPoint a = at, d = s->p[n - 1], b = s->p[0], c = s->p[n - 2];
        if (n == 2) { c = CGPointMake(d.x + 2 * (b.x - d.x) / 3, d.y + 2 * (b.y - d.y) / 3); b = CGPointMake(a.x + 2 * (b.x - a.x) / 3, a.y + 2 * (b.y - a.y) / 3); }
        CGFloat bend = fmax(hypot(a.x - 2 * b.x + c.x, a.y - 2 * b.y + c.y), hypot(b.x - 2 * c.x + d.x, b.y - 2 * c.y + d.y)); int k = (int)fmin(200, fmax(1, ceil(sqrt(.75 * bend / flat))));
        for (int j = 1; j <= k; j++) { CGFloat t = (CGFloat)j / k, u = 1 - t, w0 = u * u * u, w1 = 3 * u * u * t, w2 = 3 * u * t * t, w3 = t * t * t; CGPathAddLineToPoint(o, NULL, w0 * a.x + w1 * b.x + w2 * c.x + w3 * d.x, w0 * a.y + w1 * b.y + w2 * c.y + w3 * d.y); }
        at = d;
    }
    free(l.s); return o;
}
static CGPathRef reversed(CGPathRef p) {   /* each part from its end to its start */
    struct steps l = steps_of(p); CGMutablePathRef o = CGPathCreateMutable();
    for (size_t i = 0; i < l.n;) {
        size_t a = i++; while (i < l.n && l.s[i].type != kCGPathElementMoveToPoint) i++;
        size_t e = i; bool closed = false; while (e > a && l.s[e - 1].type == kCGPathElementCloseSubpath) { e--; closed = true; } if (e == a) continue;
        struct step *z = &l.s[e - 1]; CGPoint q = z->p[points_of(z->type) - 1]; CGPathMoveToPoint(o, NULL, q.x, q.y);
        for (size_t k = e - 1; k > a; k--) {
            struct step *s = &l.s[k], *b = s - 1; int nb = points_of(b->type); if (!nb) continue; CGPoint t = b->p[nb - 1];
            if (s->type == kCGPathElementAddCurveToPoint) CGPathAddCurveToPoint(o, NULL, s->p[1].x, s->p[1].y, s->p[0].x, s->p[0].y, t.x, t.y);
            else if (s->type == kCGPathElementAddQuadCurveToPoint) CGPathAddQuadCurveToPoint(o, NULL, s->p[0].x, s->p[0].y, t.x, t.y); else if (s->type == kCGPathElementAddLineToPoint) CGPathAddLineToPoint(o, NULL, t.x, t.y);
        }
        if (closed) CGPathCloseSubpath(o);
    }
    free(l.s); return o;
}
@implementation NSBezierPath (ScionReach)
+ (NSBezierPath *)bezierPathWithCGPath:(CGPathRef)p { NSBezierPath *b = [self bezierPath]; if (p) CGPathAddPath((CGMutablePathRef)[b CGPath], NULL, p); return b; }
- (NSBezierPath *)_mwLike:(CGPathRef)p { NSBezierPath *b = [[self copy] autorelease]; [b removeAllPoints]; CGPathAddPath((CGMutablePathRef)[b CGPath], NULL, p); CGPathRelease(p); return b; }
- (NSBezierPath *)bezierPathByReversingPath { return [self _mwLike:reversed([self CGPath])]; }
- (NSBezierPath *)bezierPathByFlatteningPath { return [self _mwLike:CGPathCreateCopyByFlattening([self CGPath], self.flatness)]; }
@end

/* ---------------- CADisplayLink. ponytail: a timer at the screen's rate, not the screen's own beat; UI_VSYNC_WAIT (cg.m) if it is ever seen to matter */
typedef struct { float minimum, maximum, preferred; } CAFrameRateRange;
@interface CADisplayLink : NSObject { id _target; SEL _sel; NSTimer *_timer; NSMutableArray *_loops; double _hz, _at; }
@property (nonatomic, getter=isPaused) BOOL paused; @property (nonatomic) NSInteger preferredFramesPerSecond; @property (nonatomic) CAFrameRateRange preferredFrameRateRange; - (void)invalidate;
@end
@implementation CADisplayLink
- (instancetype)_mwTo:(id)t sel:(SEL)s hz:(NSInteger)hz { if ((self = [super init])) { _target = [t retain]; _sel = s; _hz = hz > 0 ? hz : 60; } return self; }
+ (CADisplayLink *)displayLinkWithTarget:(id)t selector:(SEL)s { return [[[self alloc] _mwTo:t sel:s hz:[NSScreen mainScreen].maximumFramesPerSecond] autorelease]; }
- (void)dealloc { [_target release]; [_loops release]; [super dealloc]; }
- (double)duration { double want = _preferredFramesPerSecond > 0 ? _preferredFramesPerSecond : _preferredFrameRateRange.preferred > 0 ? _preferredFrameRateRange.preferred : _preferredFrameRateRange.maximum; return 1 / (want > 0 && want < _hz ? want : _hz); }
- (double)timestamp { return _at; } - (double)targetTimestamp { return _at + [self duration]; }
- (void)_mwBeat:(NSTimer *)t { _at = CACurrentMediaTime(); [[self retain] autorelease]; if (_target) ((void (*)(id, SEL, id))objc_msgSend)(_target, _sel, self); }
/* (a timer's target is kept by it: the link lives while it beats, as on a Mac) */
- (void)_mwStart { [_timer invalidate]; _timer = nil; if (_paused || !_target || !_loops.count) return; _timer = [NSTimer timerWithTimeInterval:[self duration] target:self selector:@selector(_mwBeat:) userInfo:nil repeats:YES]; for (NSArray *l in _loops) [l[0] addTimer:_timer forMode:l[1]]; }
- (void)addToRunLoop:(NSRunLoop *)l forMode:(NSString *)m { if (!l || !m) return; if (!_loops) _loops = [[NSMutableArray alloc] init]; [_loops addObject:@[l, m]]; [self _mwStart]; }
- (void)removeFromRunLoop:(NSRunLoop *)l forMode:(NSString *)m { [[self retain] autorelease]; for (NSArray *x in [[_loops copy] autorelease]) if (x[0] == l && [x[1] isEqual:m]) [_loops removeObject:x]; [self _mwStart]; }
- (void)setPaused:(BOOL)p { if (p == _paused) return; _paused = p; [self _mwStart]; }
- (void)setPreferredFramesPerSecond:(NSInteger)n { _preferredFramesPerSecond = n; [self _mwStart]; } - (void)setPreferredFrameRateRange:(CAFrameRateRange)r { _preferredFrameRateRange = r; [self _mwStart]; }
- (void)invalidate { [[self retain] autorelease]; [_timer invalidate]; _timer = nil; [_loops removeAllObjects]; [_target release]; _target = nil; }
@end
@implementation NSScreen (ScionReach) - (CADisplayLink *)displayLinkWithTarget:(id)t selector:(SEL)s { return [[[CADisplayLink alloc] _mwTo:t sel:s hz:self.maximumFramesPerSecond] autorelease]; } @end
@implementation NSWindow (ScionReach)
- (CADisplayLink *)displayLinkWithTarget:(id)t selector:(SEL)s { return [(id)(self.screen ?: [NSScreen mainScreen]) displayLinkWithTarget:t selector:s]; }
- (void)selectKeyViewFollowingView:(NSView *)v { [self _mwSelectKeyView:1 from:v]; } - (void)selectKeyViewPrecedingView:(NSView *)v { [self _mwSelectKeyView:-1 from:v]; }
@end
@implementation NSView (ScionReach) - (CADisplayLink *)displayLinkWithTarget:(id)t selector:(SEL)s { return [(id)(self.window.screen ?: [NSScreen mainScreen]) displayLinkWithTarget:t selector:s]; } @end

@implementation NSBitmapImageRep (ScionReach)   /* the samples as they are in memory */
- (uint8_t *)_mwAt:(NSInteger)x :(NSInteger)y { return x < 0 || y < 0 || x >= self.pixelsWide || y >= self.pixelsHigh || self.bitsPerSample != 8 || !self.bitmapData ? NULL : self.bitmapData + y * self.bytesPerRow + x * (self.bitsPerPixel / 8); }
- (void)getPixel:(NSUInteger *)p atX:(NSInteger)x y:(NSInteger)y { uint8_t *d = [self _mwAt:x :y]; for (NSInteger i = 0; i < self.samplesPerPixel; i++) p[i] = d ? d[i] : 0; }
- (void)setPixel:(NSUInteger *)p atX:(NSInteger)x y:(NSInteger)y { uint8_t *d = [self _mwAt:x :y]; if (d) for (NSInteger i = 0; i < self.samplesPerPixel; i++) d[i] = (uint8_t)p[i]; }
@end
@implementation NSControl (ScionReach)
- (void)takeIntegerValueFrom:(id)s { self.integerValue = [s integerValue]; } - (void)takeFloatValueFrom:(id)s { self.floatValue = [s floatValue]; } - (void)takeObjectValueFrom:(id)s { self.objectValue = [s objectValue]; }
@end
@implementation NSImage (ScionReach)
- (NSImageRep *)bestRepresentationForRect:(NSRect)r context:(id)c hints:(NSDictionary *)h {   /* the smallest that is enough */
    NSImageRep *best = nil; CGFloat need = r.size.width * ([NSScreen mainScreen].backingScaleFactor ?: 1);
    for (NSImageRep *i in self.representations) if (!best || (best.pixelsWide < need ? i.pixelsWide > best.pixelsWide : i.pixelsWide >= need && i.pixelsWide < best.pixelsWide)) best = i;
    return best;
}
- (void)recache {}
@end
