/* coreimage.m — Core Image on the CPU. A CIImage is a recipe: an extent and a block that makes any part of it, in floats with the
 * alpha multiplied in, rows from the bottom up; nothing is computed until a context (or a CGImage) asks.
 * ponytail: colors are worked on as they are stored (sRGB), where Apple's work in linear light; no custom kernels (CIKernel); no detectors:
 * CIDetector finds nothing. */
#import "internal.h"
#import <CoreImage/CoreImage.h>
#include <math.h>
#include <stdarg.h>
typedef struct { float r, g, b, a; } px;
typedef struct { int x, y, w, h; } box;   /* pixels */
typedef void (^maker)(px *out, box r);
CIFormat kCIFormatARGB8 = 265, kCIFormatBGRA8 = 266, kCIFormatRGBA8 = 264, kCIFormatRGBAf = 2057;
#define K(n, v) NSString *const n = @v;
K(kCIInputImageKey, "inputImage") K(kCIInputBackgroundImageKey, "inputBackgroundImage") K(kCIOutputImageKey, "outputImage") K(kCIInputRadiusKey, "inputRadius") K(kCIInputScaleKey, "inputScale") K(kCIInputAspectRatioKey, "inputAspectRatio") K(kCIInputAngleKey, "inputAngle")
K(kCIInputCenterKey, "inputCenter") K(kCIInputTransformKey, "inputTransform") K(kCIInputIntensityKey, "inputIntensity") K(kCIInputColorKey, "inputColor") K(kCIInputSaturationKey, "inputSaturation") K(kCIInputBrightnessKey, "inputBrightness") K(kCIInputContrastKey, "inputContrast")
K(kCIInputEVKey, "inputEV") K(kCIInputMaskImageKey, "inputMaskImage") K(kCIInputExtentKey, "inputExtent") K(kCIContextWorkingColorSpace, "working_color_space") K(kCIContextOutputColorSpace, "output_color_space") K(kCIContextUseSoftwareRenderer, "software_renderer") K(kCIImageColorSpace, "CIImageColorSpace")
K(CIDetectorTypeQRCode, "CIDetectorTypeQRCode") K(CIDetectorTypeFace, "CIDetectorTypeFace") K(CIDetectorAccuracy, "CIDetectorAccuracy") K(CIDetectorAccuracyHigh, "CIDetectorAccuracyHigh") K(CIDetectorAccuracyLow, "CIDetectorAccuracyLow") K(CIFeatureTypeQRCode, "QRCode")

@implementation CIVector { CGFloat *_v; size_t _n; }
- (instancetype)initWithValues:(const CGFloat *)v count:(size_t)n { if ((self = [super init])) { _n = n; _v = calloc(n > 4 ? n : 4, sizeof *_v); if (n) memcpy(_v, v, n * sizeof *_v); } return self; }
- (instancetype)initWithX:(CGFloat)x Y:(CGFloat)y { return [self initWithValues:(CGFloat[]){x, y} count:2]; }
- (instancetype)initWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z W:(CGFloat)w { return [self initWithValues:(CGFloat[]){x, y, z, w} count:4]; }
- (instancetype)initWithCGRect:(CGRect)r { return [self initWithX:r.origin.x Y:r.origin.y Z:r.size.width W:r.size.height]; }
- (void)dealloc { free(_v); [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
+ (instancetype)vectorWithValues:(const CGFloat *)v count:(size_t)n { return [[[self alloc] initWithValues:v count:n] autorelease]; }
+ (instancetype)vectorWithX:(CGFloat)x { return [self vectorWithValues:&x count:1]; }
+ (instancetype)vectorWithX:(CGFloat)x Y:(CGFloat)y { return [[[self alloc] initWithX:x Y:y] autorelease]; }
+ (instancetype)vectorWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z { return [self vectorWithValues:(CGFloat[]){x, y, z} count:3]; }
+ (instancetype)vectorWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z W:(CGFloat)w { return [[[self alloc] initWithX:x Y:y Z:z W:w] autorelease]; }
+ (instancetype)vectorWithCGPoint:(CGPoint)p { return [self vectorWithX:p.x Y:p.y]; }
+ (instancetype)vectorWithCGRect:(CGRect)r { return [[[self alloc] initWithCGRect:r] autorelease]; }
- (CGFloat)valueAtIndex:(size_t)i { return i < _n ? _v[i] : 0; }
- (size_t)count { return _n; } - (CGFloat)X { return _v[0]; } - (CGFloat)Y { return _v[1]; } - (CGFloat)Z { return _v[2]; } - (CGFloat)W { return _v[3]; }
- (CGPoint)CGPointValue { return CGPointMake(_v[0], _v[1]); } - (CGRect)CGRectValue { return CGRectMake(_v[0], _v[1], _v[2], _v[3]); }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[CIVector class]] && ((CIVector *)o)->_n == _n && !memcmp(((CIVector *)o)->_v, _v, _n * sizeof *_v); }
- (NSUInteger)hash { return (NSUInteger)(_v[0] * 31 + _v[1] * 17 + _n); }
@end
@implementation CIColor
+ (instancetype)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { CIColor *c = [[[self alloc] init] autorelease]; c->_red = r; c->_green = g; c->_blue = b; c->_alpha = a; return c; }
+ (instancetype)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b { return [self colorWithRed:r green:g blue:b alpha:1]; }
- (instancetype)initWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { if ((self = [super init])) { _red = r; _green = g; _blue = b; _alpha = a; } return self; }
- (instancetype)initWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b { return [self initWithRed:r green:g blue:b alpha:1]; }
- (instancetype)initWithColor:(NSColor *)n { n = [n colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; if (!n) { [self release]; return nil; } return [self initWithRed:n.redComponent green:n.greenComponent blue:n.blueComponent alpha:n.alphaComponent]; }
- (instancetype)initWithCGColor:(CGColorRef)c { return [self initWithColor:[NSColor colorWithCGColor:c]]; }
+ (instancetype)colorWithCGColor:(CGColorRef)c { return [[[self alloc] initWithCGColor:c] autorelease]; }
+ (instancetype)colorWithString:(NSString *)s { double v[4] = {0, 0, 0, 1}; int i = 0; for (NSString *p in [s componentsSeparatedByString:@" "]) if ([p length] && i < 4) v[i++] = [p doubleValue]; return [self colorWithRed:v[0] green:v[1] blue:v[2] alpha:v[3]]; }
- (NSString *)stringRepresentation { return [NSString stringWithFormat:@"%g %g %g %g", _red, _green, _blue, _alpha]; }
- (size_t)numberOfComponents { return 4; } - (id)copyWithZone:(NSZone *)z { return [self retain]; }
#define NAMED(n, r, g, b, a) + (CIColor *)n { return [self colorWithRed:r green:g blue:b alpha:a]; }
NAMED(blackColor, 0, 0, 0, 1) NAMED(whiteColor, 1, 1, 1, 1) NAMED(clearColor, 0, 0, 0, 0) NAMED(redColor, 1, 0, 0, 1) NAMED(greenColor, 0, 1, 0, 1) NAMED(blueColor, 0, 0, 1, 1) NAMED(grayColor, .5, .5, .5, 1) NAMED(yellowColor, 1, 1, 0, 1)
@end
@implementation NSColor (MWCoreImage) + (NSColor *)colorWithCIColor:(CIColor *)c { return [NSColor colorWithSRGBRed:c.red green:c.green blue:c.blue alpha:c.alpha]; } - (CIColor *)CIColor { return [[[CIColor alloc] initWithColor:self] autorelease]; } @end

/* ===================================================================== images */
@interface CIImage () { @public maker _make; CGImageRef _cg; } + (CIImage *)_extent:(CGRect)e make:(maker)m; @end
static box whole(CGRect r) { r = CGRectIntegral(r); return (box){(int)r.origin.x, (int)r.origin.y, (int)r.size.width, (int)r.size.height}; }
static px *part(CIImage *i, box r) { px *p = calloc((size_t)r.w * (size_t)r.h + 1, sizeof *p); if (p && i) i->_make(p, r); return p; }
/* what lies outside the image is clear */
static bool meet(box *r, box e) { int x1 = MIN(r->x + r->w, e.x + e.w), y1 = MIN(r->y + r->h, e.y + e.h); r->x = MAX(r->x, e.x); r->y = MAX(r->y, e.y); r->w = x1 - r->x; r->h = y1 - r->y; return r->w > 0 && r->h > 0; }
@implementation CIImage
+ (CIImage *)_extent:(CGRect)e make:(maker)m { CIImage *i = [[[CIImage alloc] init] autorelease]; i->_extent = e; i->_make = [m copy]; return i; }
- (void)dealloc { [_make release]; CGImageRelease(_cg); [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (void)_pixels:(NSData *)d bpr:(size_t)bpr size:(CGSize)s format:(CIFormat)f {
    int w = (int)s.width, h = (int)s.height; _extent = CGRectMake(0, 0, w, h);
    _make = [^(px *out, box r) {
        box c = r; if (!meet(&c, (box){0, 0, w, h})) return; const uint8_t *b = [d bytes];
        for (int y = c.y; y < c.y + c.h; y++) { px *o = out + (size_t)(y - r.y) * (size_t)r.w + (c.x - r.x); const uint8_t *q = b + (size_t)(h - 1 - y) * bpr;
            if (f == kCIFormatRGBAf) { memcpy(o, q + (size_t)c.x * 16, (size_t)c.w * 16); continue; }
            int R = f == kCIFormatBGRA8 ? 2 : f == kCIFormatARGB8 ? 1 : 0, G = f == kCIFormatARGB8 ? 2 : 1, B = f == kCIFormatBGRA8 ? 0 : f == kCIFormatARGB8 ? 3 : 2, A = f == kCIFormatARGB8 ? 0 : 3;
            for (int x = c.x; x < c.x + c.w; x++, o++) { const uint8_t *p = q + x * 4; *o = (px){p[R] / 255.f, p[G] / 255.f, p[B] / 255.f, p[A] / 255.f}; } }
    } copy];
}
- (instancetype)initWithCGImage:(CGImageRef)g options:(NSDictionary *)o {
    if (!(self = [super init])) return nil; if (!g) { [self release]; return nil; }
    size_t w = CGImageGetWidth(g), h = CGImageGetHeight(g); NSMutableData *d = [NSMutableData dataWithLength:w * h * 4]; CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate([d mutableBytes], w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast); CGContextDrawImage(c, CGRectMake(0, 0, w, h), g); CGContextRelease(c); CGColorSpaceRelease(cs);
    [self _pixels:d bpr:w * 4 size:CGSizeMake(w, h) format:kCIFormatRGBA8]; _cg = CGImageRetain(g); return self;
}
- (instancetype)initWithCGImage:(CGImageRef)g { return [self initWithCGImage:g options:nil]; }
- (instancetype)initWithBitmapImageRep:(NSBitmapImageRep *)r { return [self initWithCGImage:r.CGImage]; }
- (instancetype)initWithData:(NSData *)d { return [self initWithCGImage:[[NSBitmapImageRep imageRepWithData:d] CGImage]]; }
- (instancetype)initWithData:(NSData *)d options:(NSDictionary *)o { return [self initWithData:d]; }
- (instancetype)initWithContentsOfURL:(NSURL *)u { NSData *d = [NSData dataWithContentsOfURL:u]; if (!d) { [self release]; return nil; } return [self initWithData:d]; }
- (instancetype)initWithContentsOfURL:(NSURL *)u options:(NSDictionary *)o { return [self initWithContentsOfURL:u]; }
- (instancetype)initWithBitmapData:(NSData *)d bytesPerRow:(size_t)b size:(CGSize)s format:(CIFormat)f colorSpace:(CGColorSpaceRef)cs { if ((self = [super init])) [self _pixels:[[d copy] autorelease] bpr:b size:s format:f]; return self; }
- (instancetype)initWithColor:(CIColor *)k { if ((self = [super init])) { px p = {(float)(k.red * k.alpha), (float)(k.green * k.alpha), (float)(k.blue * k.alpha), (float)k.alpha}; _extent = CGRectInfinite; _make = [^(px *o, box r) { for (size_t i = 0; i < (size_t)r.w * (size_t)r.h; i++) o[i] = p; } copy]; } return self; }
#define MAKE(sel, ini) + (CIImage *)sel { return [[[self alloc] ini] autorelease]; }
MAKE(imageWithCGImage:(CGImageRef)g, initWithCGImage:g) MAKE(imageWithCGImage:(CGImageRef)g options:(NSDictionary *)o, initWithCGImage:g) MAKE(imageWithData:(NSData *)d, initWithData:d) MAKE(imageWithContentsOfURL:(NSURL *)u, initWithContentsOfURL:u) MAKE(imageWithContentsOfURL:(NSURL *)u options:(NSDictionary *)o, initWithContentsOfURL:u) MAKE(imageWithColor:(CIColor *)k, initWithColor:k)
MAKE(imageWithBitmapData:(NSData *)d bytesPerRow:(size_t)b size:(CGSize)s format:(CIFormat)f colorSpace:(CGColorSpaceRef)cs, initWithBitmapData:d bytesPerRow:b size:s format:f colorSpace:cs)
+ (CIImage *)emptyImage { return [self _extent:CGRectNull make:^(px *o, box r) {}]; }
- (CGImageRef)CGImage { return _cg; } - (CGColorSpaceRef)colorSpace { return NULL; } - (NSDictionary *)properties { return @{}; }
- (CIImage *)imageByCroppingToRect:(CGRect)c {
    CIImage *in = self; CGRect e = CGRectIntersection(_extent, c); box k = whole(e);
    return [CIImage _extent:e make:^(px *o, box r) { box q = r; if (CGRectIsNull(e) || !meet(&q, k)) return; px *p = part(in, q); for (int y = 0; y < q.h; y++) memcpy(o + (size_t)(q.y - r.y + y) * (size_t)r.w + (q.x - r.x), p + (size_t)y * (size_t)q.w, (size_t)q.w * sizeof *p); free(p); }];
}
- (CIImage *)imageByClampingToExtent {
    CIImage *in = self; box e = whole(_extent); if (CGRectIsInfinite(_extent) || CGRectIsNull(_extent)) return self;
    return [CIImage _extent:CGRectInfinite make:^(px *o, box r) { px *p = part(in, e); for (int y = 0; y < r.h; y++) for (int x = 0; x < r.w; x++) *o++ = p[(size_t)MIN(MAX(r.y + y - e.y, 0), e.h - 1) * (size_t)e.w + (size_t)MIN(MAX(r.x + x - e.x, 0), e.w - 1)]; free(p); }];
}
- (CIImage *)imageByApplyingTransform:(CGAffineTransform)t {
    if (CGRectIsInfinite(_extent) || CGRectIsNull(_extent)) return self; CIImage *in = self; CGAffineTransform v = CGAffineTransformInvert(t); CGRect e = CGRectApplyAffineTransform(_extent, t); bool near = t.b == 0 && t.c == 0 && t.a == rint(t.a) && t.d == rint(t.d);
    double sx = hypot(v.a, v.b), sy = hypot(v.c, v.d); int n = (int)MIN(8, MAX(1, ceil(MAX(sx, sy))));   /* a smaller copy takes the mean of what each of its pixels covers */
    return [CIImage _extent:e make:^(px *o, box r) {
        box s = whole(CGRectInset(CGRectApplyAffineTransform(CGRectMake(r.x, r.y, r.w, r.h), v), -2, -2)); if (!meet(&s, whole(in.extent))) return; px *p = part(in, s);
        for (int y = 0; y < r.h; y++) for (int x = 0; x < r.w; x++, o++) {
            float a[4] = {0};
            for (int j = 0; j < n * n; j++) {
                CGPoint q = CGPointApplyAffineTransform(CGPointMake(r.x + x + (j % n + .5) / n, r.y + y + (j / n + .5) / n), v); if (near) { q.x = floor(q.x) + .5; q.y = floor(q.y) + .5; }
                double fx = q.x - .5 - s.x, fy = q.y - .5 - s.y; int ix = (int)floor(fx), iy = (int)floor(fy); float wx = (float)(fx - ix), wy = (float)(fy - iy);
                for (int k = 0; k < 4; k++) { int cx = ix + (k & 1), cy = iy + (k >> 1); float w = (k & 1 ? wx : 1 - wx) * (k >> 1 ? wy : 1 - wy); if (w > 0 && cx >= 0 && cy >= 0 && cx < s.w && cy < s.h) { const float *c = (const float *)&p[(size_t)cy * (size_t)s.w + (size_t)cx]; for (int m = 0; m < 4; m++) a[m] += c[m] * w; } }
            }
            float u = 1.f / (float)(n * n); *o = (px){a[0] * u, a[1] * u, a[2] * u, a[3] * u};
        }
        free(p);
    }];
}
- (CIImage *)imageByApplyingOrientation:(int)n {   /* EXIF's: where the first row and column are */
    CGFloat w = _extent.size.width, h = _extent.size.height; CGAffineTransform t[] = {{1, 0, 0, 1, 0, 0}, {-1, 0, 0, 1, w, 0}, {-1, 0, 0, -1, w, h}, {1, 0, 0, -1, 0, h}, {0, -1, -1, 0, h, w}, {0, -1, 1, 0, 0, w}, {0, 1, 1, 0, 0, 0}, {0, 1, -1, 0, h, 0}};
    return n < 1 || n > 8 ? self : [[self imageByApplyingTransform:CGAffineTransformMakeTranslation(-_extent.origin.x, -_extent.origin.y)] imageByApplyingTransform:t[n - 1]];
}
- (CGAffineTransform)imageTransformForOrientation:(int)n { return CGAffineTransformIdentity; }
/* two images, pixel by pixel */
static CIImage *both(CIImage *a, CIImage *b, CGRect e, px (^f)(px, px)) { return [CIImage _extent:e make:^(px *o, box r) { px *p = part(a, r), *q = part(b, r); for (size_t i = 0; i < (size_t)r.w * (size_t)r.h; i++) o[i] = f(p[i], q[i]); free(p); free(q); }]; }
static CIImage *each(CIImage *a, px (^f)(px)) { return [CIImage _extent:a.extent make:^(px *o, box r) { a->_make(o, r); for (size_t i = 0; i < (size_t)r.w * (size_t)r.h; i++) if (o[i].a > 0) { float k = o[i].a; px c = f((px){o[i].r / k, o[i].g / k, o[i].b / k, k}); o[i] = (px){c.r * c.a, c.g * c.a, c.b * c.a, c.a}; } }]; }
static px over(px s, px d) { float k = 1 - s.a; return (px){s.r + d.r * k, s.g + d.g * k, s.b + d.b * k, s.a + d.a * k}; }
- (CIImage *)imageByCompositingOverImage:(CIImage *)d { return both(self, d, CGRectUnion(_extent, d.extent), ^(px a, px b) { return over(a, b); }); }
/* three boxes one after another are a Gaussian, near enough */
static void slide(const px *s, px *d, int n, ptrdiff_t step, int rad) {
    float a[4] = {0}, k = 1.f / (float)(2 * rad + 1);
#define ADD(i, sg) { const float *c = (const float *)&s[(ptrdiff_t)(i) * step]; for (int m = 0; m < 4; m++) a[m] += sg c[m]; }
    for (int i = 0; i < rad && i < n; i++) ADD(i, +)
    for (int i = 0; i < n; i++) { if (i + rad < n) ADD(i + rad, +) d[(ptrdiff_t)i * step] = (px){a[0] * k, a[1] * k, a[2] * k, a[3] * k}; if (i - rad >= 0) ADD(i - rad, -) }
}
static CIImage *blur(CIImage *in, int rad, int times) {
    if (rad < 1) return in; int m = rad * times; CGRect e = CGRectIsInfinite(in.extent) ? in.extent : CGRectInset(in.extent, -m, -m);
    return [CIImage _extent:e make:^(px *o, box r) {
        box b = {r.x - m, r.y - m, r.w + 2 * m, r.h + 2 * m}; px *p = part(in, b), *q = malloc((size_t)b.w * (size_t)b.h * sizeof *q), *t;
        for (int i = 0; i < times; i++) { for (int y = 0; y < b.h; y++) slide(p + (size_t)y * (size_t)b.w, q + (size_t)y * (size_t)b.w, b.w, 1, rad); for (int x = 0; x < b.w; x++) slide(q + x, p + x, b.h, b.w, rad); }
        t = p; for (int y = 0; y < r.h; y++) memcpy(o + (size_t)y * (size_t)r.w, t + (size_t)(y + m) * (size_t)b.w + m, (size_t)r.w * sizeof *o); free(p); free(q);
    }];
}
- (CIImage *)imageByApplyingGaussianBlurWithSigma:(double)s { return blur(self, (int)rint((sqrt(4 * s * s + 1) - 1) / 2), 3); }
- (CIImage *)imageByApplyingFilter:(NSString *)n withInputParameters:(NSDictionary *)p { CIFilter *f = [CIFilter filterWithName:n withInputParameters:p]; [f setValue:self forKey:kCIInputImageKey]; return f.outputImage ?: self; }
- (CIImage *)imageByApplyingFilter:(NSString *)n { return [self imageByApplyingFilter:n withInputParameters:nil]; }
- (NSString *)description { return [NSString stringWithFormat:@"<CIImage: %p extent %@>", self, NSStringFromRect(_extent)]; }
@end

/* ===================================================================== QR codes (ISO/IEC 18004), bytes */
static const uint8_t QR_EC[4][41] = {   /* error correction bytes in each block: L M Q H */
    {0, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30},
    {0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28},
    {0, 13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, 28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30},
    {0, 17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, 28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30}},
    QR_BL[4][41] = {   /* blocks */
    {0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25},
    {0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49},
    {0, 1, 1, 2, 2, 4, 4, 6, 6, 8, 8, 8, 10, 12, 16, 12, 17, 16, 18, 21, 20, 23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62, 65, 68},
    {0, 1, 1, 2, 4, 4, 4, 5, 6, 8, 8, 11, 11, 16, 16, 18, 16, 19, 21, 25, 25, 25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74, 77, 81}};
static uint8_t gf(uint8_t a, uint8_t b) { int z = 0; for (int i = 7; i >= 0; i--) { z = z << 1 ^ (z >> 7) * 0x11D; z ^= (b >> i & 1) * a; } return (uint8_t)z; }
static int qr_raw(int v) { int r = (16 * v + 128) * v + 64; if (v >= 2) { int n = v / 7 + 2; r -= (25 * n - 10) * n - 55; if (v >= 7) r -= 36; } return r / 8; }
static int qr_penalty(const uint8_t *m, int n) {
    int p = 0, dark = 0;
    for (int d = 0; d < 2; d++) for (int y = 0; y < n; y++) { int run = 0; unsigned bits = 0; for (int x = 0; x < n; x++) { int c = d ? m[x * n + y] & 1 : m[y * n + x] & 1, b = x ? (d ? m[(x - 1) * n + y] & 1 : m[y * n + x - 1] & 1) : -1; run = c == b ? run + 1 : 1; if (run == 5) p += 3; else if (run > 5) p++; bits = (bits << 1 | (unsigned)c) & 0x7FF; if (x >= 10 && (bits == 0x5D0 || bits == 0x05D)) p += 40; if (!d) dark += c; } }
    for (int y = 1; y < n; y++) for (int x = 1; x < n; x++) { int c = m[y * n + x] & 1; if (c == (m[y * n + x - 1] & 1) && c == (m[(y - 1) * n + x] & 1) && c == (m[(y - 1) * n + x - 1] & 1)) p += 3; }
    return p + abs(dark * 20 - n * n * 10) / (n * n) * 10;
}
/* the modules, 1 dark, rows from the top; the caller frees them */
static uint8_t *qr(NSData *msg, int level, int *side) {
    size_t len = [msg length]; const uint8_t *in = [msg bytes]; int v = 1, cap = 0; for (; v <= 40; v++) { cap = qr_raw(v) - QR_EC[level][v] * QR_BL[level][v]; if (len * 8 + 4 + (v < 10 ? 8 : 16) <= (size_t)cap * 8) break; } if (v > 40) return NULL;
    int n = *side = v * 4 + 17, raw = qr_raw(v), ec = QR_EC[level][v], nb = QR_BL[level][v]; uint8_t *d = calloc((size_t)raw + 4, 1), *w = calloc((size_t)raw + 4, 1); int bit = 0;
#define PUT(val, k) for (int i_ = (k) - 1; i_ >= 0; i_--, bit++) d[bit >> 3] |= (uint8_t)(((val) >> i_ & 1) << (7 - (bit & 7)));
    PUT(4, 4) PUT(len, v < 10 ? 8 : 16) for (size_t i = 0; i < len; i++) PUT(in[i], 8) { int z = MIN(4, cap * 8 - bit); PUT(0, z) } bit = (bit + 7) & ~7; for (int i = 0; bit < cap * 8; i ^= 1) PUT(i ? 0x11 : 0xEC, 8)
    uint8_t gen[31] = {0}; gen[ec - 1] = 1; uint8_t root = 1; for (int i = 0; i < ec; i++) { for (int j = 0; j < ec; j++) { gen[j] = gf(gen[j], root); if (j + 1 < ec) gen[j] ^= gen[j + 1]; } root = gf(root, 2); }
    int shortn = nb - raw % nb, sl = raw / nb; const uint8_t *at = d;   /* the blocks, whose bytes are dealt out in turn */
    for (int b = 0; b < nb; b++) {
        int dl = sl - ec + (b >= shortn); uint8_t rem[31] = {0}; for (int i = 0; i < dl; i++) { uint8_t f = at[i] ^ rem[0]; memmove(rem, rem + 1, (size_t)ec - 1); rem[ec - 1] = 0; for (int j = 0; j < ec; j++) rem[j] ^= gf(gen[j], f); }
        for (int i = 0; i < dl; i++) w[i < sl - ec ? i * nb + b : (sl - ec) * nb + b - shortn] = at[i]; for (int i = 0; i < ec; i++) w[cap + i * nb + b] = rem[i]; at += dl;
    }
    uint8_t *m = calloc((size_t)(n * n), 1), *best = NULL; int low = 1 << 30;   /* bit 1: part of the pattern */
#define SET(x, y, c) m[(y) * n + (x)] = (uint8_t)(2 | ((c) != 0))
    for (int i = 0; i < n; i++) { SET(6, i, i % 2 == 0); SET(i, 6, i % 2 == 0); }
    int f[3][2] = {{3, 3}, {n - 4, 3}, {3, n - 4}}; for (int k = 0; k < 3; k++) for (int y = -4; y <= 4; y++) for (int x = -4; x <= 4; x++) { int X = f[k][0] + x, Y = f[k][1] + y, z = MAX(abs(x), abs(y)); if (X >= 0 && X < n && Y >= 0 && Y < n) SET(X, Y, z != 2 && z != 4); }
    if (v > 1) { int na = v / 7 + 2, st = v == 32 ? 26 : (v * 4 + na * 2 + 1) / (na * 2 - 2) * 2, pos[7]; pos[0] = 6; for (int i = na - 1, p = n - 7; i > 0; i--, p -= st) pos[i] = p; for (int i = 0; i < na; i++) for (int j = 0; j < na; j++) if (!((!i && !j) || (!i && j == na - 1) || (i == na - 1 && !j))) for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) SET(pos[i] + x, pos[j] + y, MAX(abs(x), abs(y)) != 1); }
    for (int i = 0; i < 9; i++) { if (i != 6) { SET(8, i, 0); SET(i, 8, 0); } if (i < 8) { SET(n - 1 - i, 8, 0); SET(8, n - 1 - i, 0); } } SET(8, n - 8, 1);
    if (v >= 7) { int r = v; for (int i = 0; i < 12; i++) r = r << 1 ^ (r >> 11) * 0x1F25; long b = (long)v << 12 | r; for (int i = 0; i < 18; i++) { int a = n - 11 + i % 3, c = i / 3; SET(a, c, b >> i & 1); SET(c, a, b >> i & 1); } }
    int k = 0; for (int right = n - 1; right >= 1; right -= 2) { if (right == 6) right = 5; for (int t = 0; t < n; t++) for (int j = 0; j < 2; j++) { int x = right - j, y = (right + 1) & 2 ? t : n - 1 - t; y = ((right + 1) & 2) == 0 ? n - 1 - t : t; if (!(m[y * n + x] & 2) && k < raw * 8) { m[y * n + x] = w[k >> 3] >> (7 - (k & 7)) & 1; k++; } } }
    for (int mask = 0; mask < 8; mask++) {
        uint8_t *q = malloc((size_t)(n * n)); memcpy(q, m, (size_t)(n * n));
        for (int y = 0; y < n; y++) for (int x = 0; x < n; x++) if (!(q[y * n + x] & 2)) { int h[] = {(x + y) % 2, y % 2, x % 3, (x + y) % 3, (x / 3 + y / 2) % 2, x * y % 2 + x * y % 3, (x * y % 2 + x * y % 3) % 2, ((x + y) % 2 + x * y % 3) % 2}; q[y * n + x] ^= h[mask] == 0; }
        static const int L[] = {1, 0, 3, 2}; int data = L[level] << 3 | mask, r = data; for (int i = 0; i < 10; i++) r = r << 1 ^ (r >> 9) * 0x537; int b = (data << 10 | r) ^ 0x5412;
#define F(x, y, i) q[(y) * n + (x)] = (uint8_t)(2 | (b >> (i) & 1))
        for (int i = 0; i <= 5; i++) F(8, i, i); F(8, 7, 6); F(8, 8, 7); F(7, 8, 8); for (int i = 9; i < 15; i++) F(14 - i, 8, i); for (int i = 0; i < 8; i++) F(n - 1 - i, 8, i); for (int i = 8; i < 15; i++) F(8, n - 15 + i, i);
        int p = qr_penalty(q, n); if (p < low) { low = p; free(best); best = q; } else free(q);
    }
    free(d); free(w); free(m); for (int i = 0; i < n * n; i++) best[i] &= 1; return best;
}

/* ===================================================================== filters */
@implementation CIFilter { NSMutableDictionary *_values; }
+ (CIFilter *)filterWithName:(NSString *)n { if (![n hasPrefix:@"CI"]) return nil; CIFilter *f = [[[self alloc] init] autorelease]; f->_name = [n copy]; f->_values = [NSMutableDictionary new]; f->_enabled = YES; return f; }
+ (CIFilter *)filterWithName:(NSString *)n withInputParameters:(NSDictionary *)p { CIFilter *f = [self filterWithName:n]; for (NSString *k in p) [f setValue:p[k] forKey:k]; return f; }
+ (CIFilter *)filterWithName:(NSString *)n keysAndValues:(id)k, ... { CIFilter *f = [self filterWithName:n]; va_list a; va_start(a, k); while (k) { id v = va_arg(a, id); [f setValue:v forKey:k]; k = va_arg(a, id); } va_end(a); return f; }
+ (NSArray *)filterNamesInCategories:(NSArray *)c { return [self filterNamesInCategory:nil]; }
+ (NSArray *)filterNamesInCategory:(NSString *)c { return @[@"CIAffineTransform", @"CIAreaAverage", @"CIBlendWithAlphaMask", @"CIBlendWithMask", @"CIBoxBlur", @"CIColorControls", @"CIColorInvert", @"CIColorMatrix", @"CIColorMonochrome", @"CIConstantColorGenerator", @"CICrop", @"CIExposureAdjust", @"CIFalseColor", @"CIGammaAdjust", @"CIGaussianBlur", @"CIHueAdjust", @"CILanczosScaleTransform", @"CILinearGradient", @"CIMaskToAlpha", @"CIMultiplyCompositing", @"CIPhotoEffectMono", @"CIQRCodeGenerator", @"CISepiaTone", @"CISourceOverCompositing", @"CIVibrance"]; }
+ (NSString *)localizedNameForFilterName:(NSString *)n { return [n hasPrefix:@"CI"] ? [n substringFromIndex:2] : n; }
- (void)dealloc { [_name release]; [_values release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [[CIFilter filterWithName:_name withInputParameters:_values] retain]; }
- (void)setDefaults { [_values removeAllObjects]; }
- (void)setValue:(id)v forKey:(NSString *)k { if ([k isEqualToString:@"name"]) self.name = v; else if ([k isEqualToString:@"enabled"]) self.enabled = [v boolValue]; else if (v) _values[k] = v; else [_values removeObjectForKey:k]; }
- (id)valueForKey:(NSString *)k { return [k isEqualToString:@"name"] ? _name : [k isEqualToString:@"outputImage"] ? self.outputImage : [k isEqualToString:@"enabled"] ? @(_enabled) : _values[k]; }
- (id)valueForUndefinedKey:(NSString *)k { return nil; }
- (NSArray *)inputKeys { return [_values allKeys]; } - (NSArray *)outputKeys { return @[kCIOutputImageKey]; } - (NSDictionary *)attributes { return @{@"CIAttributeFilterName": _name, @"CIAttributeFilterDisplayName": [CIFilter localizedNameForFilterName:_name]}; }
static float num(CIFilter *f, NSString *k, float d) { id v = f->_values[k]; return v ? [v floatValue] : d; }
static px color(CIFilter *f, NSString *k, px d) { CIColor *c = f->_values[k]; return [c isKindOfClass:[CIColor class]] ? (px){(float)c.red, (float)c.green, (float)c.blue, (float)c.alpha} : d; }
static px gray(px c, float s) { float l = .2126f * c.r + .7152f * c.g + .0722f * c.b; return (px){l + (c.r - l) * s, l + (c.g - l) * s, l + (c.b - l) * s, c.a}; }
static float lerp(float a, float b, float t) { return a + (b - a) * t; }
static px mix(px a, px b, float t) { return (px){lerp(a.r, b.r, t), lerp(a.g, b.g, t), lerp(a.b, b.b, t), lerp(a.a, b.a, t)}; }
static CIImage *matrix(CIImage *i, const float *m) { float *k = malloc(20 * sizeof *k); memcpy(k, m, 20 * sizeof *k); NSData *keep = [NSData dataWithBytesNoCopy:k length:20 * sizeof *k freeWhenDone:YES]; return each(i, ^(px c) { const float *q = [keep bytes]; float o[4]; for (int j = 0; j < 4; j++) o[j] = c.r * q[j] + c.g * q[4 + j] + c.b * q[8 + j] + c.a * q[12 + j] + q[16 + j]; return (px){o[0], o[1], o[2], o[3]}; }); }
- (CIImage *)outputImage {
    CIImage *i = _values[kCIInputImageKey], *bg = _values[kCIInputBackgroundImageKey]; NSString *n = _name;
#define IS(s) [n isEqualToString:@s]
    /* those that make an image of nothing */
    if (IS("CIConstantColorGenerator")) return [CIImage imageWithColor:_values[kCIInputColorKey] ?: [CIColor redColor]];
    if (IS("CIQRCodeGenerator")) {
        int side = 0, lv = (int)[@"LMQH" rangeOfString:_values[@"inputCorrectionLevel"] ?: @"M"].location; uint8_t *m = qr(_values[@"inputMessage"], lv < 0 || lv > 3 ? 1 : lv, &side); if (!m) return nil;
        int w = side + 2; NSMutableData *d = [NSMutableData dataWithLength:(NSUInteger)(w * w * 4)]; uint8_t *p = [d mutableBytes]; memset(p, 255, (size_t)(w * w * 4)); for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) if (m[y * side + x]) memset(p + ((y + 1) * w + x + 1) * 4, 0, 3);
        free(m); return [CIImage imageWithBitmapData:d bytesPerRow:(size_t)w * 4 size:CGSizeMake(w, w) format:kCIFormatRGBA8 colorSpace:NULL];
    }
    if (IS("CILinearGradient") || IS("CISmoothLinearGradient")) {
        CIVector *a = _values[@"inputPoint0"] ?: [CIVector vectorWithX:0 Y:0], *b = _values[@"inputPoint1"] ?: [CIVector vectorWithX:200 Y:200]; px c = color(self, @"inputColor0", (px){1, 1, 1, 1}), e = color(self, @"inputColor1", (px){0, 0, 0, 1}); c = (px){c.r * c.a, c.g * c.a, c.b * c.a, c.a}; e = (px){e.r * e.a, e.g * e.a, e.b * e.a, e.a};
        double ax = a.X, ay = a.Y, dx = b.X - ax, dy = b.Y - ay, l = dx * dx + dy * dy; return [CIImage _extent:CGRectInfinite make:^(px *o, box r) { for (int y = 0; y < r.h; y++) for (int x = 0; x < r.w; x++) { double t = l > 0 ? ((r.x + x + .5 - ax) * dx + (r.y + y + .5 - ay) * dy) / l : 0; *o++ = mix(c, e, (float)(t < 0 ? 0 : t > 1 ? 1 : t)); } }];
    }
    if (![i isKindOfClass:[CIImage class]]) return nil;
    if (IS("CIColorControls")) { float s = num(self, kCIInputSaturationKey, 1), b = num(self, kCIInputBrightnessKey, 0), c = num(self, kCIInputContrastKey, 1); return each(i, ^(px p) { p = gray(p, s); return (px){(p.r - .5f) * c + .5f + b, (p.g - .5f) * c + .5f + b, (p.b - .5f) * c + .5f + b, p.a}; }); }
    if (IS("CIHueAdjust")) {   /* about the gray axis */
        float a = num(self, kCIInputAngleKey, 0), c = cosf(a), s = sinf(a), k = (1 - c) / 3, q = sqrtf(1 / 3.f) * s; return matrix(i, (float[]){c + k, k + q, k - q, 0, k - q, c + k, k + q, 0, k + q, k - q, c + k, 0, 0, 0, 0, 1, 0, 0, 0, 0});
    }
    if (IS("CIColorInvert")) return each(i, ^(px p) { return (px){1 - p.r, 1 - p.g, 1 - p.b, p.a}; });
    if (IS("CIColorMatrix")) { float m[20]; NSArray *k = @[@"inputRVector", @"inputGVector", @"inputBVector", @"inputAVector", @"inputBiasVector"]; for (int o = 0; o < 4; o++) { CIVector *v = _values[k[(NSUInteger)o]]; for (int j = 0; j < 4; j++) m[j * 4 + o] = v ? (float)[v valueAtIndex:(size_t)j] : j == o; m[16 + o] = (float)[(CIVector *)_values[k[4]] valueAtIndex:(size_t)o]; } return matrix(i, m); }
    if (IS("CIColorMonochrome")) { px k = color(self, kCIInputColorKey, (px){.6f, .45f, .3f, 1}); float t = num(self, kCIInputIntensityKey, 1); return each(i, ^(px p) { float l = gray(p, 0).r; return mix(p, (px){l * k.r, l * k.g, l * k.b, p.a}, t); }); }
    if (IS("CISepiaTone")) { float t = num(self, kCIInputIntensityKey, 1); return each(i, ^(px p) { return mix(p, (px){.393f * p.r + .769f * p.g + .189f * p.b, .349f * p.r + .686f * p.g + .168f * p.b, .272f * p.r + .534f * p.g + .131f * p.b, p.a}, t); }); }
    if (IS("CIExposureAdjust")) { float e = powf(2, num(self, kCIInputEVKey, 0) / 2.2f); return each(i, ^(px p) { return (px){p.r * e, p.g * e, p.b * e, p.a}; }); }
    if (IS("CIGammaAdjust")) { float g = num(self, @"inputPower", 1); return each(i, ^(px p) { return (px){powf(fmaxf(p.r, 0), g), powf(fmaxf(p.g, 0), g), powf(fmaxf(p.b, 0), g), p.a}; }); }
    if (IS("CIVibrance")) { float v = num(self, @"inputAmount", 0); return each(i, ^(px p) { float s = fmaxf(p.r, fmaxf(p.g, p.b)) - fminf(p.r, fminf(p.g, p.b)); return gray(p, 1 + v * (1 - s)); }); }
    if (IS("CIPhotoEffectMono") || IS("CIPhotoEffectNoir") || IS("CIPhotoEffectTonal") || IS("CIMaximumComponent") || IS("CIMinimumComponent")) { float c = IS("CIPhotoEffectNoir") ? 1.35f : 1; return each(i, ^(px p) { p = gray(p, 0); float l = (p.r - .5f) * c + .5f; return (px){l, l, l, p.a}; }); }
    if (IS("CIFalseColor")) { px a = color(self, @"inputColor0", (px){.3f, 0, 0, 1}), b = color(self, @"inputColor1", (px){1, .9f, .8f, 1}); return each(i, ^(px p) { px c = mix(a, b, gray(p, 0).r); c.a *= p.a; return c; }); }
    if (IS("CIMaskToAlpha")) return each(i, ^(px p) { return (px){1, 1, 1, gray(p, 0).r * p.a}; });
    if (IS("CIGaussianBlur")) return [i imageByApplyingGaussianBlurWithSigma:num(self, kCIInputRadiusKey, 10)];
    if (IS("CIBoxBlur") || IS("CIDiscBlur")) return blur(i, (int)num(self, kCIInputRadiusKey, 10) / 2, 1);
    if (IS("CIAffineTransform")) { id t = _values[kCIInputTransformKey]; CGAffineTransform m = CGAffineTransformIdentity; if ([t isKindOfClass:[NSAffineTransform class]]) { NSAffineTransformStruct s = [t transformStruct]; m = CGAffineTransformMake(s.m11, s.m12, s.m21, s.m22, s.tX, s.tY); } else if ([t isKindOfClass:[NSValue class]]) [t getValue:&m]; return [i imageByApplyingTransform:m]; }
    if (IS("CILanczosScaleTransform") || IS("CIBicubicScaleTransform")) { float s = num(self, kCIInputScaleKey, 1); return [i imageByApplyingTransform:CGAffineTransformMakeScale(s * num(self, kCIInputAspectRatioKey, 1), s)]; }
    if (IS("CICrop")) { CIVector *r = _values[@"inputRectangle"]; return r ? [i imageByCroppingToRect:r.CGRectValue] : i; }
    if (IS("CIAffineClamp")) return [i imageByClampingToExtent];
    if (IS("CIAreaAverage")) { CIVector *r = _values[kCIInputExtentKey]; CGRect e = r ? CGRectIntersection(r.CGRectValue, i.extent) : i.extent; return [CIImage _extent:CGRectMake(0, 0, 1, 1) make:^(px *o, box q) { if (!meet(&q, (box){0, 0, 1, 1})) return; box b = whole(e); px *p = part(i, b); double a[4] = {0}; size_t c = (size_t)b.w * (size_t)b.h; for (size_t k = 0; k < c; k++) for (int m = 0; m < 4; m++) a[m] += ((float *)&p[k])[m]; free(p); if (c) *o = (px){(float)(a[0] / (double)c), (float)(a[1] / (double)c), (float)(a[2] / (double)c), (float)(a[3] / (double)c)}; }]; }
    if (IS("CISourceOverCompositing") && bg) return [i imageByCompositingOverImage:bg];
    if (IS("CIMultiplyCompositing") && bg) return both(i, bg, CGRectUnion(i.extent, bg.extent), ^(px a, px b) { return (px){a.r * b.r, a.g * b.g, a.b * b.b, a.a * b.a}; });
    if (IS("CISourceInCompositing") && bg) return both(i, bg, CGRectIntersection(i.extent, bg.extent), ^(px a, px b) { return (px){a.r * b.a, a.g * b.a, a.b * b.a, a.a * b.a}; });
    if ((IS("CIBlendWithMask") || IS("CIBlendWithAlphaMask")) && _values[kCIInputMaskImageKey]) {
        BOOL al = IS("CIBlendWithAlphaMask"); CIImage *m = _values[kCIInputMaskImageKey], *d = bg ?: [CIImage emptyImage];
        return [CIImage _extent:CGRectUnion(i.extent, d.extent) make:^(px *o, box r) { px *a = part(i, r), *b = part(d, r), *c = part(m, r); for (size_t k = 0; k < (size_t)r.w * (size_t)r.h; k++) o[k] = mix(b[k], a[k], al ? c[k].a : gray(c[k], 0).r); free(a); free(b); free(c); }];
    }
    static NSMutableSet *said; if (!said) said = [[NSMutableSet alloc] init]; if (![said containsObject:n]) { [said addObject:n]; fprintf(stderr, "[scion] this program uses the filter %s, which Scion does not have yet: the image goes without it\n", n.UTF8String); }
    return i;
}
@end

/* ===================================================================== contexts */
@implementation CIContext { CGContextRef _to; }
+ (CIContext *)context { return [[[self alloc] initWithOptions:nil] autorelease]; }
- (instancetype)initWithOptions:(NSDictionary *)o { return [super init]; }
+ (CIContext *)contextWithOptions:(NSDictionary *)o { return [self context]; }
+ (CIContext *)contextWithMTLDevice:(id)d { return [self context]; } + (CIContext *)contextWithMTLDevice:(id)d options:(NSDictionary *)o { return [self context]; }
+ (CIContext *)contextWithCGContext:(CGContextRef)c options:(NSDictionary *)o { CIContext *x = [self context]; x->_to = CGContextRetain(c); return x; }
- (void)dealloc { CGContextRelease(_to); [super dealloc]; }
- (void)clearCaches {} - (void)reclaimResources {}
- (CGSize)inputImageMaximumSize { return CGSizeMake(16384, 16384); } - (CGSize)outputImageMaximumSize { return CGSizeMake(16384, 16384); }
- (void)render:(CIImage *)i toBitmap:(void *)d rowBytes:(ptrdiff_t)rb bounds:(CGRect)b format:(CIFormat)f colorSpace:(CGColorSpaceRef)cs {
    box r = whole(b); if (r.w < 1 || r.h < 1) return; px *p = part(i, r); if (!p) return;
    int R = f == kCIFormatBGRA8 ? 2 : f == kCIFormatARGB8 ? 1 : 0, G = f == kCIFormatARGB8 ? 2 : 1, B = f == kCIFormatBGRA8 ? 0 : f == kCIFormatARGB8 ? 3 : 2, A = f == kCIFormatARGB8 ? 0 : 3;
#define BYTE(v, m) (uint8_t)(fminf(fmaxf(v, 0), m) * 255 + .5f)
    for (int y = 0; y < r.h; y++) { const px *s = p + (size_t)(r.h - 1 - y) * (size_t)r.w; uint8_t *o = (uint8_t *)d + y * rb; if (f == kCIFormatRGBAf) { memcpy(o, s, (size_t)r.w * 16); continue; } for (int x = 0; x < r.w; x++, s++, o += 4) { float a = fminf(fmaxf(s->a, 0), 1); o[R] = BYTE(s->r, a); o[G] = BYTE(s->g, a); o[B] = BYTE(s->b, a); o[A] = BYTE(a, 1); } }
    free(p);
}
- (CGImageRef)createCGImage:(CIImage *)i fromRect:(CGRect)b format:(CIFormat)f colorSpace:(CGColorSpaceRef)cs {
    box r = whole(b); if (!i || CGRectIsNull(b) || CGRectIsInfinite(b) || r.w < 1 || r.h < 1 || r.w > 16384 || r.h > 16384) return NULL;
    uint8_t *d = malloc((size_t)r.w * (size_t)r.h * 4); [self render:i toBitmap:d rowBytes:r.w * 4 bounds:b format:kCIFormatRGBA8 colorSpace:NULL]; CGColorSpaceRef k = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(d, (size_t)r.w, (size_t)r.h, 8, (size_t)r.w * 4, k, kCGImageAlphaPremultipliedLast); CGImageRef g = CGBitmapContextCreateImage(c); CGContextRelease(c); CGColorSpaceRelease(k); free(d); return g;
}
- (CGImageRef)createCGImage:(CIImage *)i fromRect:(CGRect)b { return [self createCGImage:i fromRect:b format:kCIFormatRGBA8 colorSpace:NULL]; }
- (void)drawImage:(CIImage *)i inRect:(CGRect)in fromRect:(CGRect)from { CGImageRef g = [self createCGImage:i fromRect:from]; CGContextRef c = _to ?: mw_cg(); if (g && c) CGContextDrawImage(c, in, g); CGImageRelease(g); }
- (void)drawImage:(CIImage *)i atPoint:(CGPoint)p fromRect:(CGRect)from { [self drawImage:i inRect:(CGRect){p, from.size} fromRect:from]; }
- (NSData *)_data:(CIImage *)i type:(NSBitmapImageFileType)t { CGImageRef g = [self createCGImage:i fromRect:i.extent]; if (!g) return nil; NSBitmapImageRep *r = [[[NSBitmapImageRep alloc] initWithCGImage:g] autorelease]; CGImageRelease(g); return [r representationUsingType:t properties:@{}]; }
- (NSData *)PNGRepresentationOfImage:(CIImage *)i format:(CIFormat)f colorSpace:(CGColorSpaceRef)cs options:(NSDictionary *)o { return [self _data:i type:NSBitmapImageFileTypePNG]; }
- (NSData *)JPEGRepresentationOfImage:(CIImage *)i colorSpace:(CGColorSpaceRef)cs options:(NSDictionary *)o { return [self _data:i type:NSBitmapImageFileTypeJPEG]; }
@end
@interface CIDetector : NSObject @end
@implementation CIDetector
+ (CIDetector *)detectorOfType:(NSString *)t context:(CIContext *)c options:(NSDictionary *)o { return [[[self alloc] init] autorelease]; }
- (NSArray *)featuresInImage:(CIImage *)i { return @[]; } - (NSArray *)featuresInImage:(CIImage *)i options:(NSDictionary *)o { return @[]; }
@end

/* ===================================================================== in AppKit */
@implementation NSCIImageRep { CIImage *_ci; }
+ (instancetype)imageRepWithCIImage:(CIImage *)i { return [[[self alloc] initWithCIImage:i] autorelease]; }
- (instancetype)initWithCIImage:(CIImage *)i { if ((self = [super init])) { _ci = [i retain]; self.size = i.extent.size; self.pixelsWide = (NSInteger)i.extent.size.width; self.pixelsHigh = (NSInteger)i.extent.size.height; } return self; }
- (void)dealloc { [_ci release]; [super dealloc]; }
- (CIImage *)CIImage { return _ci; }
- (BOOL)drawInRect:(NSRect)r { [[CIContext context] drawImage:_ci inRect:r fromRect:_ci.extent]; return YES; }
@end
@implementation NSBitmapImageRep (MWCoreImage)
- (instancetype)initWithCIImage:(CIImage *)i { CGImageRef g = [[CIContext context] createCGImage:i fromRect:i.extent]; self = [self initWithCGImage:g]; CGImageRelease(g); return self; }
@end
@implementation NSGraphicsContext (MWCoreImage) - (CIContext *)CIContext { return [CIContext contextWithCGContext:self.CGContext options:nil]; } @end
