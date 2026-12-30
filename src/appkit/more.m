/* more.m — C functions of Security, Core Graphics, Core Text, Quartz and IOKit that terminals and editors call and no other file has.
 * What scion cannot do (code signatures, keys, screen captures) fails with the error that Apple documents for it, never pretending. */
#import "internal.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <math.h>
#include <string.h>

/* ---------------- Security: no code is known to be signed, there is no certificate or key ---------------- */
enum { UNIMPLEMENTED = -4, UNSIGNED = -67062 };   /* errSecUnimplemented, errSecCSUnsigned */
static int none(void *out, int e) { if (out) *(void **)out = NULL; return e; }
/* this program's code: what its signature says about it can be read (that it is valid, nobody here can tell) */
int SecCodeCopySelf(uint32_t f, CFTypeRef *c) { *c = (CFTypeRef)[[NSString alloc] initWithFormat:@"scion.code:%@", [[NSBundle mainBundle] bundlePath]]; return 0; }
int SecCodeCopyStaticCode(CFTypeRef c, uint32_t f, CFTypeRef *o) { *o = (CFTypeRef)[(id)c retain]; return 0; }
static uint32_t be32(const uint8_t *p) { return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3]; }
static NSData *entitlements_of(NSData *file) {   /* the signature is a table of blobs at the end of the slice; 0xFADE7171 is the property list */
    const uint8_t *b = [file bytes]; size_t n = [file length], at = 0; const uint32_t *me = (const uint32_t *)_dyld_get_image_header(0); if (n < 4096) return nil;
    if (be32(b) == 0xCAFEBABE) { uint32_t k = be32(b + 4); for (uint32_t i = 0; i < k && i < 32; i++) if (be32(b + 8 + 20 * i) == me[1]) at = be32(b + 16 + 20 * i); }
    if (at + 32 > n) return nil; const uint32_t *h = (const uint32_t *)(b + at); size_t c = at + 32;
    for (uint32_t i = 0; i < h[4] && c + 16 <= n; i++) {
        const uint32_t *l = (const uint32_t *)(b + c); if (!l[1]) return nil; c += l[1]; if (l[0] != 0x1D) continue;   /* LC_CODE_SIGNATURE */
        size_t o = at + l[2]; if (o + 12 > n || be32(b + o) != 0xFADE0CC0) return nil;
        for (uint32_t j = 0, k = be32(b + o + 8); j < k && o + 20 + 8 * j <= n; j++) { size_t q = o + be32(b + o + 16 + 8 * j); if (q + 8 > n || be32(b + q) != 0xFADE7171) continue; uint32_t z = be32(b + q + 4); return z < 8 || q + z > n ? nil : [NSData dataWithBytes:b + q + 8 length:z - 8]; }
    }
    return nil;
}
int SecCodeCopySigningInformation(CFTypeRef c, uint32_t f, CFDictionaryRef *o) {
    if (![(id)c isKindOfClass:[NSString class]]) return none((CFTypeRef *)o, UNSIGNED); NSBundle *m = [NSBundle bundleWithPath:[(NSString *)c substringFromIndex:11]]; NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if ([m bundleIdentifier]) d[@"identifier"] = [m bundleIdentifier]; if ([m infoDictionary]) d[@"info-plist"] = [m infoDictionary]; if ([m executableURL]) d[@"main-executable"] = [m executableURL];
    NSData *e = entitlements_of([NSData dataWithContentsOfFile:[m executablePath]]); id p = e ? [NSPropertyListSerialization propertyListWithData:e options:0 format:NULL error:NULL] : nil; if (p) { d[@"entitlements"] = e; d[@"entitlements-dict"] = p; }
    *o = (CFDictionaryRef)[d copy]; return 0;
}
int SecCodeCopyGuestWithAttributes(CFTypeRef h, CFDictionaryRef a, uint32_t f, CFTypeRef *o) { return none(o, UNSIGNED); }
int SecCodeCheckValidity(CFTypeRef c, uint32_t f, CFTypeRef r) { return UNSIGNED; }
int SecStaticCodeCheckValidity(CFTypeRef c, uint32_t f, CFTypeRef r) { return UNSIGNED; }
int SecRequirementCreateWithString(CFStringRef s, uint32_t f, CFTypeRef *o) { return none(o, UNIMPLEMENTED); }
CFTypeRef SecTaskCreateFromSelf(CFTypeRef a) { return NULL; }
CFTypeRef SecTaskCopyValueForEntitlement(CFTypeRef t, CFStringRef e, CFErrorRef *err) { none(err, 0); return NULL; }
int SecCertificateCopyCommonName(CFTypeRef c, CFStringRef *o) { return none(o, UNIMPLEMENTED); }
CFTypeRef SecCertificateCopyKey(CFTypeRef c) { return NULL; }
CFStringRef SecCertificateCopyLongDescription(CFTypeRef a, CFTypeRef c, CFErrorRef *e) { none(e, 0); return NULL; }
CFDataRef SecCertificateCopyNormalizedIssuerSequence(CFTypeRef c) { return NULL; }
CFDataRef SecCertificateCopyNormalizedSubjectSequence(CFTypeRef c) { return NULL; }
CFDataRef SecCertificateCopySerialNumberData(CFTypeRef c, CFErrorRef *e) { none(e, 0); return NULL; }
CFDictionaryRef SecCertificateCopyValues(CFTypeRef c, CFArrayRef k, CFErrorRef *e) { none(e, 0); return NULL; }
int SecIdentityCopyCertificate(CFTypeRef i, CFTypeRef *o) { return none(o, UNIMPLEMENTED); }
int SecIdentityCopyPrivateKey(CFTypeRef i, CFTypeRef *o) { return none(o, UNIMPLEMENTED); }
static CFErrorRef key_error(void) { return (CFErrorRef)[[NSError alloc] initWithDomain:NSOSStatusErrorDomain code:UNIMPLEMENTED userInfo:nil]; }
CFDataRef SecKeyCreateSignature(CFTypeRef k, CFStringRef a, CFDataRef d, CFErrorRef *e) { if (e) *e = key_error(); return NULL; }
CFTypeRef SecKeyCreateWithData(CFDataRef d, CFDictionaryRef a, CFErrorRef *e) { if (e) *e = key_error(); return NULL; }
unsigned char SecKeyIsAlgorithmSupported(CFTypeRef k, long op, CFStringRef a) { return 0; }
unsigned char SecKeyVerifySignature(CFTypeRef k, CFStringRef a, CFDataRef d, CFDataRef s, CFErrorRef *e) { if (e) *e = key_error(); return 0; }
CFTypeRef SecPolicyCreateRevocation(CFOptionFlags f) { return NULL; }
int SecTrustCopyAnchorCertificates(CFArrayRef *o) { return none(o, UNIMPLEMENTED); }
CFTypeID SecTrustGetTypeID(void) { return 0x5ec7; }
CFURLRef SecTranslocateCreateOriginalPathForURL(CFURLRef u, CFErrorRef *e) { none(e, 0); return u ? (CFURLRef)CFRetain(u) : NULL; }   /* (nothing is ever moved aside) */
int sandbox_apply_container(void *p, uint32_t f) { return -1; }
void *sandbox_compile_string(const char *s, void *params, char **err) { if (err) *err = strdup("scion has no sandbox"); return NULL; }
void *sandbox_create_params(void) { return NULL; }
void sandbox_free_profile(void *p) { }

/* ---------------- Core Graphics ---------------- */
CGColorSpaceRef CGBitmapContextGetColorSpace(CGContextRef c) { static CGColorSpaceRef s; return c ? (s ?: (s = CGColorSpaceCreateDeviceRGB())) : NULL; }
CGColorSpaceRef CGColorSpaceCreateExtended(CGColorSpaceRef s) { return CGColorSpaceRetain(s); }   /* ponytail: colors past 1 are cut off */
CGColorSpaceRef CGColorSpaceCreateLab(const CGFloat w[3], const CGFloat b[3], const CGFloat r[4]) { return NULL; }
int CGColorSpaceGetModel(CGColorSpaceRef s) { return !s ? -1 : CGColorSpaceGetNumberOfComponents(s) == 1 ? 0 : 1; }   /* kCGColorSpaceModelMonochrome, RGB */
int CGContextGetFontSmoothingStyle(CGContextRef c) { return 0; }
void CGContextSetFontSmoothingStyle(CGContextRef c, int s) { }
void *_mwCGContextFont(CGContextRef c); void _mwCGContextSetFont(CGContextRef c, void *f);
/* a CGFont is a font at 1 point; the context keeps the font at its size */
static CGFloat size_of(CGContextRef c) { NSFont *f = _mwCGContextFont(c); return f ? f.pointSize : 1; }
void CGContextSetFont(CGContextRef c, void *f) { if (c && f) _mwCGContextSetFont(c, [NSFont fontWithName:[(NSFont *)f fontName] size:size_of(c)]); }
void CGContextSetFontSize(CGContextRef c, CGFloat s) { NSFont *f = c ? _mwCGContextFont(c) : nil; if (f && s > 0) _mwCGContextSetFont(c, [NSFont fontWithName:f.fontName size:s]); }
void CGContextSelectFont(CGContextRef c, const char *n, CGFloat s, int enc) { if (c && n) _mwCGContextSetFont(c, [NSFont fontWithName:@(n) size:s] ?: [NSFont systemFontOfSize:s]); }
void *CTFontCopyGraphicsFont(void *f, CFTypeRef *attrs) { none(attrs, 0); return f ? [[NSFont fontWithName:[(NSFont *)f fontName] size:1] ?: (NSFont *)f retain] : NULL; }
int CGFontGetUnitsPerEm(void *f) { return 2048; }
void CGFontRelease(void *f) { [(id)f release]; }
void *CGFontRetain(void *f) { return [(id)f retain]; }
double CTFontGetAdvancesForGlyphs(CTFontRef f, CTFontOrientation o, const CGGlyph g[], CGSize *adv, CFIndex n);
bool CGFontGetGlyphAdvances(void *f, const CGGlyph *g, size_t n, int *adv) {
    if (!f) return false;
    CTFontRef big = (CTFontRef)[NSFont fontWithName:[(NSFont *)f fontName] size:2048]; if (!big) return false;
    for (size_t i = 0; i < n; i++) { CGSize s = {0}; CTFontGetAdvancesForGlyphs(big, 0, g + i, &s, 1); adv[i] = (int)lround(s.width); }
    return true;
}
CFArrayRef CTFontCopyFeatures(CTFontRef f) { return NULL; }
CGImageRef CGDisplayCreateImage(uint32_t d) { return NULL; }                                     /* no screen capture: as without permission */
CGImageRef CGWindowListCreateImage(CGRect r, uint32_t o, uint32_t w, uint32_t i) { return NULL; }
bool CGRequestScreenCaptureAccess(void) { return false; }
bool CGPreflightListenEventAccess(void) { return false; }
int CGSDefaultConnectionForThread(void) { return 1; }
CFDictionaryRef CGSessionCopyCurrentDictionary(void) {
    return (CFDictionaryRef)[@{@"kCGSSessionUserNameKey": NSUserName(), @"kCGSSessionOnConsoleKey": @YES, @"kCGSessionLoginDoneKey": @YES} retain];
}
bool CGRectMakeWithDictionaryRepresentation(CFDictionaryRef d, CGRect *r) {
    NSDictionary *x = (NSDictionary *)d; if (!x[@"X"] || !x[@"Y"] || !x[@"Width"] || !x[@"Height"]) return false;
    if (r) *r = CGRectMake([x[@"X"] doubleValue], [x[@"Y"] doubleValue], [x[@"Width"] doubleValue], [x[@"Height"] doubleValue]);
    return true;
}
bool AXValueGetValue(CFTypeRef v, uint32_t t, void *out) { return false; }
int AXUIElementGetAttributeValueCount(CFTypeRef e, CFStringRef a, CFIndex *n) { if (n) *n = 0; return -25211; }   /* kAXErrorAPIDisabled */

/* ---------------- Quartz transforms (row vectors, as Apple's) ---------------- */
const CATransform3D CATransform3DIdentity = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1};
CATransform3D CATransform3DConcat(CATransform3D a, CATransform3D b) {
    CATransform3D r; const CGFloat *x = &a.m11, *y = &b.m11; CGFloat *o = &r.m11;
    for (int i = 0; i < 4; i++) for (int j = 0; j < 4; j++) { o[i * 4 + j] = 0; for (int k = 0; k < 4; k++) o[i * 4 + j] += x[i * 4 + k] * y[k * 4 + j]; }
    return r;
}
CATransform3D CATransform3DMakeTranslation(CGFloat x, CGFloat y, CGFloat z) { CATransform3D t = CATransform3DIdentity; t.m41 = x; t.m42 = y; t.m43 = z; return t; }
CATransform3D CATransform3DMakeScale(CGFloat x, CGFloat y, CGFloat z) { CATransform3D t = CATransform3DIdentity; t.m11 = x; t.m22 = y; t.m33 = z; return t; }
CATransform3D CATransform3DMakeRotation(CGFloat a, CGFloat x, CGFloat y, CGFloat z) {
    CGFloat l = sqrt(x * x + y * y + z * z); if (l == 0) return CATransform3DIdentity;
    x /= l; y /= l; z /= l; CGFloat c = cos(a), s = sin(a), v = 1 - c;
    return (CATransform3D){x * x * v + c, x * y * v + z * s, x * z * v - y * s, 0, x * y * v - z * s, y * y * v + c, y * z * v + x * s, 0, x * z * v + y * s, y * z * v - x * s, z * z * v + c, 0, 0, 0, 0, 1};
}

CAFrameRateRange frame_rates(float a, float b, float p) __asm__("_CAFrameRateRangeMake");   /* (the header has it inline; Apple exports it) */
CAFrameRateRange frame_rates(float a, float b, float p) { return CAFrameRateRangeMake(a, b, p); }

/* ---------------- IOKit, SystemConfiguration ---------------- */
CFTypeRef IOPSCreateLimitedPowerNotification(void *cb, void *ctx) { return NULL; }   /* as IOPSNotificationCreateRunLoopSource */
CFTypeRef SCDynamicStoreCopyValue(CFTypeRef s, CFStringRef k) { return NULL; }
/* Disk Arbitration: a volume and what is known of it. ponytail: no notice of volumes that come and go */
@interface _MWDisk : NSObject { @public NSURL *_at; char _bsd[32]; } @end
@implementation _MWDisk - (void)dealloc { [_at release]; [super dealloc]; } @end
CFTypeRef DASessionCreate(CFAllocatorRef a) { return (CFTypeRef)[[NSObject alloc] init]; }
CFTypeRef DADiskCreateFromVolumePath(CFAllocatorRef a, CFTypeRef session, CFURLRef u) {
    struct statfs fs; if (!u || statfs([(NSURL *)u fileSystemRepresentation], &fs)) return NULL;
    _MWDisk *d = [[_MWDisk alloc] init]; d->_at = [[NSURL fileURLWithPath:@(fs.f_mntonname) isDirectory:YES] retain]; strlcpy(d->_bsd, strncmp(fs.f_mntfromname, "/dev/", 5) ? "disk1s1" : fs.f_mntfromname + 5, sizeof d->_bsd); return (CFTypeRef)d;
}
const char *DADiskGetBSDName(CFTypeRef d) { return d ? ((_MWDisk *)d)->_bsd : NULL; }
CFDictionaryRef DADiskCopyDescription(CFTypeRef x) {
    if (!x) return NULL; _MWDisk *d = (_MWDisk *)x; struct statfs fs; memset(&fs, 0, sizeof fs); statfs(d->_at.fileSystemRepresentation, &fs); BOOL root = [d->_at.path isEqualToString:@"/"];
    return (CFDictionaryRef)[@{@"DAVolumePath": d->_at, @"DAVolumeName": root ? @"Macintosh HD" : d->_at.lastPathComponent, @"DAVolumeKind": @(fs.f_fstypename), @"DAMediaBSDName": @(d->_bsd), @"DAMediaSize": @((uint64_t)fs.f_blocks * fs.f_bsize),
        @"DAMediaRemovable": @NO, @"DAMediaEjectable": @NO, @"DAMediaWhole": @NO, @"DAMediaWritable": @(!(fs.f_flags & 1)), @"DADeviceInternal": @(root), @"DAVolumeNetwork": @NO, @"DADeviceProtocol": @"PCI-Express"} retain];
}
/* the network's settings: none are listed. ponytail: getifaddrs gives the interfaces, for an app that needs them */
#define KS(n, v) NSString *const n = @v;
KS(kSCNetworkInterfaceTypeEthernet, "Ethernet") KS(kSCNetworkInterfaceTypeIEEE80211, "IEEE80211") KS(kSCNetworkInterfaceTypeBluetooth, "Bluetooth") KS(kSCNetworkInterfaceTypeWWAN, "WWAN") KS(kSCPropNetEthernetMediaSubType, "MediaSubType")
CFTypeRef SCPreferencesCreate(CFAllocatorRef a, CFStringRef n, CFStringRef id) { return NULL; } CFArrayRef SCNetworkInterfaceCopyAll(void) { return (CFArrayRef)[@[] retain]; } CFArrayRef SCNetworkServiceCopyAll(CFTypeRef p) { return NULL; }
CFStringRef SCNetworkInterfaceGetBSDName(CFTypeRef i) { return NULL; } CFStringRef SCNetworkInterfaceGetHardwareAddressString(CFTypeRef i) { return NULL; } CFStringRef SCNetworkInterfaceGetInterfaceType(CFTypeRef i) { return NULL; } CFStringRef SCNetworkInterfaceGetLocalizedDisplayName(CFTypeRef i) { return NULL; }
unsigned char SCNetworkInterfaceCopyMediaOptions(CFTypeRef i, CFDictionaryRef *c, CFDictionaryRef *a, CFArrayRef *l, unsigned char f) { if (c) *c = NULL; if (a) *a = NULL; if (l) *l = NULL; return 0; } CFTypeRef SCNetworkServiceGetInterface(CFTypeRef s) { return NULL; } CFStringRef SCNetworkServiceGetServiceID(CFTypeRef s) { return NULL; }
CFStringRef SCDynamicStoreCopyLocalHostName(CFTypeRef s) { return (CFStringRef)[[[[NSProcessInfo processInfo] hostName] componentsSeparatedByString:@"."][0] copy]; }

/* ---------------- NSLayoutManager: where each glyph is. One glyph per UTF-16 unit, as the rest of scion counts them.
 * ponytail: the text is laid out again at each question; keep the lines if a long document asks often ---------------- */
struct mw_frag { NSRange range; NSRect rect, used; CGFloat baseline; };
@interface _MWLines : NSObject { @public NSMutableArray *lines; struct mw_frag *f; NSUInteger n; CGFloat pad; } @end
@implementation _MWLines - (void)dealloc { [lines release]; free(f); [super dealloc]; } @end
static _MWLines *lines_of(NSLayoutManager *m, NSTextContainer *c) {
    _MWLines *l = [[[_MWLines alloc] init] autorelease]; NSTextStorage *s = m.textStorage; NSUInteger len = s.length, at = 0; if (!c) c = m.textContainers.firstObject;
    l->lines = [[NSMutableArray alloc] init]; l->pad = c ? c.lineFragmentPadding : 0;
    CGFloat w = c && c.size.width < 1e6 && c.size.width > 0 ? c.size.width - 2 * l->pad : 1e6, y = 0; NSUInteger cap = 0;
    CTTypesetterRef t = CTTypesetterCreateWithAttributedString((CFAttributedStringRef)s);
    while (at < len) {
        NSRange para = [s.string lineRangeForRange:NSMakeRange(at, 0)];
        NSUInteger n = MIN((NSUInteger)MAX(CTTypesetterSuggestLineBreak(t, (CFIndex)at, w), 1), NSMaxRange(para) - at);
        CTLineRef line = CTTypesetterCreateLine(t, CFRangeMake((CFIndex)at, (CFIndex)n)); CGFloat a, d, g; double lw = CTLineGetTypographicBounds(line, &a, &d, &g);
        if (l->n == cap) l->f = realloc(l->f, (cap = cap ? cap * 2 : 16) * sizeof *l->f);
        CGFloat h = ceil(a + d + g), full = w < 1e6 ? w + 2 * l->pad : lw + 2 * l->pad;
        l->f[l->n++] = (struct mw_frag){NSMakeRange(at, n), NSMakeRect(0, y, full, h), NSMakeRect(0, y, lw + 2 * l->pad, h), a};
        [l->lines addObject:(id)line]; CFRelease(line); y += h; at += n;
    }
    if (t) CFRelease(t);
    return l;
}
static NSUInteger line_at(_MWLines *l, NSUInteger g) { for (NSUInteger i = 0; i < l->n; i++) if (g < NSMaxRange(l->f[i].range)) return i; return l->n ? l->n - 1 : NSNotFound; }
static CGFloat x_of(_MWLines *l, NSUInteger i, NSUInteger g) { return l->pad + CTLineGetOffsetForStringIndex((CTLineRef)l->lines[i], (CFIndex)g, NULL); }
@implementation NSLayoutManager (ScionGlyphs)
- (NSUInteger)glyphIndexForCharacterAtIndex:(NSUInteger)i { return i; }
- (NSUInteger)characterIndexForGlyphAtIndex:(NSUInteger)i { return i; }
- (NSRange)glyphRangeForCharacterRange:(NSRange)r actualCharacterRange:(NSRangePointer)a { if (a) *a = r; return r; }
- (NSRange)characterRangeForGlyphRange:(NSRange)r actualGlyphRange:(NSRangePointer)a { if (a) *a = r; return r; }
- (BOOL)isValidGlyphIndex:(NSUInteger)i { return i < self.textStorage.length; }
- (NSRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r { _MWLines *l = lines_of(self, nil); NSUInteger i = line_at(l, g); if (i == NSNotFound) { if (r) *r = NSMakeRange(0, 0); return NSZeroRect; } if (r) *r = l->f[i].range; return l->f[i].rect; }
- (NSRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r withoutAdditionalLayout:(BOOL)f { return [self lineFragmentRectForGlyphAtIndex:g effectiveRange:r]; }
- (NSRect)lineFragmentUsedRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r { _MWLines *l = lines_of(self, nil); NSUInteger i = line_at(l, g); if (i == NSNotFound) { if (r) *r = NSMakeRange(0, 0); return NSZeroRect; } if (r) *r = l->f[i].range; return l->f[i].used; }
- (NSRect)lineFragmentUsedRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r withoutAdditionalLayout:(BOOL)f { return [self lineFragmentUsedRectForGlyphAtIndex:g effectiveRange:r]; }
- (NSPoint)locationForGlyphAtIndex:(NSUInteger)g { _MWLines *l = lines_of(self, nil); NSUInteger i = line_at(l, g); return i == NSNotFound ? NSZeroPoint : NSMakePoint(x_of(l, i, g), l->f[i].baseline); }   /* (in its line) */
- (NSTextContainer *)textContainerForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r { if (r) *r = NSMakeRange(0, self.textStorage.length); return self.textContainers.firstObject; }
- (NSRect)boundingRectForGlyphRange:(NSRange)r inTextContainer:(NSTextContainer *)c {
    _MWLines *l = lines_of(self, c); NSRect u = NSZeroRect;
    for (NSUInteger i = 0; i < l->n; i++) {
        NSRange x = NSIntersectionRange(r, l->f[i].range); if (!x.length) continue;
        CGFloat a = x_of(l, i, x.location), b = x_of(l, i, NSMaxRange(x)); u = NSUnionRect(u, NSMakeRect(MIN(a, b), l->f[i].rect.origin.y, MAX(fabs(b - a), 0.01), l->f[i].rect.size.height));
    }
    return u;
}
- (void)enumerateEnclosingRectsForGlyphRange:(NSRange)r withinSelectedGlyphRange:(NSRange)sel inTextContainer:(NSTextContainer *)c usingBlock:(void (^)(NSRect, BOOL *))b {
    _MWLines *l = lines_of(self, c); BOOL stop = NO;
    for (NSUInteger i = 0; i < l->n && !stop; i++) {
        NSRange x = NSIntersectionRange(r, l->f[i].range); if (!x.length) continue;
        CGFloat p = x_of(l, i, x.location), q = x_of(l, i, NSMaxRange(x)); b(NSMakeRect(MIN(p, q), l->f[i].rect.origin.y, fabs(q - p), l->f[i].rect.size.height), &stop);
    }
}
- (void)enumerateLineFragmentsForGlyphRange:(NSRange)r usingBlock:(void (^)(NSRect, NSRect, NSTextContainer *, NSRange, BOOL *))b {
    _MWLines *l = lines_of(self, nil); BOOL stop = NO;
    for (NSUInteger i = 0; i < l->n && !stop; i++) if (NSIntersectionRange(r, l->f[i].range).length) b(l->f[i].rect, l->f[i].used, self.textContainers.firstObject, l->f[i].range, &stop);
}
- (NSUInteger)characterIndexForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c fractionOfDistanceBetweenInsertionPoints:(CGFloat *)frac {
    _MWLines *l = lines_of(self, c); if (frac) *frac = 0; if (!l->n) return 0;
    NSUInteger i = 0; while (i + 1 < l->n && p.y >= NSMaxY(l->f[i].rect)) i++;
    NSRange r = l->f[i].range; NSUInteger g = r.location, last = NSMaxRange(r) - 1;
    while (g < last && x_of(l, i, g + 1) <= p.x) g++;
    if (frac) { CGFloat a = x_of(l, i, g), b = x_of(l, i, g + 1); *frac = b > a ? MAX(0, MIN(1, (p.x - a) / (b - a))) : 0; }
    return g;
}
- (NSUInteger)glyphIndexForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c fractionOfDistanceThroughGlyph:(CGFloat *)f { return [self characterIndexForPoint:p inTextContainer:c fractionOfDistanceBetweenInsertionPoints:f]; }
- (NSUInteger)glyphIndexForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c { return [self characterIndexForPoint:p inTextContainer:c fractionOfDistanceBetweenInsertionPoints:NULL]; }
- (NSRange)glyphRangeForBoundingRect:(NSRect)b inTextContainer:(NSTextContainer *)c {
    _MWLines *l = lines_of(self, c); NSRange r = {0, 0};
    for (NSUInteger i = 0; i < l->n; i++) if (NSMaxY(l->f[i].rect) > b.origin.y && l->f[i].rect.origin.y < NSMaxY(b)) r = r.length ? NSUnionRange(r, l->f[i].range) : l->f[i].range;
    return r;
}
- (NSRect)extraLineFragmentRect {   /* the empty line after a last line break */
    NSString *s = self.textStorage.string; if (s.length && [s characterAtIndex:s.length - 1] != '\n') return NSZeroRect;
    _MWLines *l = lines_of(self, nil); NSFont *f = s.length ? [self.textStorage attribute:NSFontAttributeName atIndex:s.length - 1 effectiveRange:NULL] : nil;
    return NSMakeRect(0, l->n ? NSMaxY(l->f[l->n - 1].rect) : 0, 2 * l->pad, [self defaultLineHeightForFont:f ?: [NSFont systemFontOfSize:12]]);
}
- (void)invalidateLayoutForCharacterRange:(NSRange)r actualCharacterRange:(NSRangePointer)a { if (a) *a = r; }
- (void)invalidateGlyphsForCharacterRange:(NSRange)r changeInLength:(NSInteger)d actualCharacterRange:(NSRangePointer)a { if (a) *a = r; }
- (void)invalidateDisplayForCharacterRange:(NSRange)r { } - (void)invalidateDisplayForGlyphRange:(NSRange)r { }
- (void)ensureLayoutForCharacterRange:(NSRange)r { } - (void)ensureLayoutForGlyphRange:(NSRange)r { } - (void)ensureLayoutForBoundingRect:(NSRect)r inTextContainer:(NSTextContainer *)c { } - (void)ensureGlyphsForCharacterRange:(NSRange)r { }
@end

/* ---------------- fonts, colors, images ---------------- */
@implementation NSFont (ScionMore)
#define SYSTEM_FONT(name, size) + (NSFont *)name:(CGFloat)s { return [self systemFontOfSize:s > 0 ? s : size]; }
SYSTEM_FONT(titleBarFontOfSize, 13) SYSTEM_FONT(paletteFontOfSize, 12) SYSTEM_FONT(controlContentFontOfSize, 12) SYSTEM_FONT(messageFontOfSize, 13)
+ (NSFont *)fontWithDescriptor:(NSFontDescriptor *)d textTransform:(id)t { return [self fontWithDescriptor:d size:0]; }
- (NSFont *)fontWithSize:(CGFloat)s { return [NSFont fontWithName:self.fontName size:s] ?: self; }
- (CGFloat)underlineThickness { return self.pointSize / 14; }
@end
@implementation NSColor (ScionComponents)
- (void)getWhite:(CGFloat *)w alpha:(CGFloat *)a { NSColor *c = [self colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; if (w) *w = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent; if (a) *a = c.alphaComponent; }
- (void)getCyan:(CGFloat *)c magenta:(CGFloat *)m yellow:(CGFloat *)y black:(CGFloat *)k alpha:(CGFloat *)a {
    NSColor *r = [self colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; CGFloat x = MAX(r.redComponent, MAX(r.greenComponent, r.blueComponent)), d = x > 0 ? x : 1;
    if (c) *c = (x - r.redComponent) / d; if (m) *m = (x - r.greenComponent) / d; if (y) *y = (x - r.blueComponent) / d; if (k) *k = 1 - x; if (a) *a = r.alphaComponent;
}
@end
@implementation NSColorSpace (ScionModels) + (NSColorSpace *)genericGrayColorSpace { return [self deviceGrayColorSpace]; } - (NSInteger)colorSpaceModel { return self == [NSColorSpace deviceGrayColorSpace] || self == [NSColorSpace genericGamma22GrayColorSpace] ? 0 : self == [NSColorSpace deviceCMYKColorSpace] || self == [NSColorSpace genericCMYKColorSpace] ? 2 : 1; } - (NSInteger)numberOfColorComponents { NSInteger m = [self colorSpaceModel]; return m == 0 ? 1 : m == 2 ? 4 : 3; } - (NSData *)ICCProfileData { return nil; }
- (instancetype)initWithCGColorSpace:(CGColorSpaceRef)s { [self release]; return [(CGColorSpaceGetNumberOfComponents(s) == 1 ? [NSColorSpace deviceGrayColorSpace] : [NSColorSpace sRGBColorSpace]) retain]; } @end
/* a symbol is 16 points wide for text of 13, and as much larger as the text it goes with. ponytail: no weights, and of several colors the first */
@interface NSImageSymbolConfiguration : NSObject { @public CGFloat _points; NSInteger _scale; NSColor *_color; } @end
@interface NSImage (ScionSymbolSize) - (NSImage *)_symbolOf:(CGFloat)k color:(NSColor *)c; @end
@implementation NSImageSymbolConfiguration
static id symbols(Class c, CGFloat p, NSInteger scale, NSColor *color) { NSImageSymbolConfiguration *s = [[[c alloc] init] autorelease]; s->_points = p; s->_scale = scale; s->_color = [color retain]; return s; }
- (void)dealloc { [_color release]; [super dealloc]; }
+ (instancetype)configurationWithPointSize:(CGFloat)p weight:(CGFloat)w { return symbols(self, p, 0, nil); } + (instancetype)configurationWithPointSize:(CGFloat)p weight:(CGFloat)w scale:(NSInteger)s { return symbols(self, p, s, nil); }
+ (instancetype)configurationWithTextStyle:(NSString *)t { return [self configurationWithTextStyle:t scale:0]; } + (instancetype)configurationWithTextStyle:(NSString *)t scale:(NSInteger)s { return symbols(self, [NSFont preferredFontForTextStyle:t options:@{}].pointSize, s, nil); }
+ (instancetype)configurationWithScale:(NSInteger)s { return symbols(self, 0, s, nil); } + (instancetype)configurationWithHierarchicalColor:(NSColor *)c { return symbols(self, 0, 0, c); } + (instancetype)configurationWithPaletteColors:(NSArray *)c { return symbols(self, 0, 0, c.firstObject); }
+ (instancetype)configurationPreferringMulticolor { return symbols(self, 0, 0, nil); } + (instancetype)configurationPreferringMonochrome { return symbols(self, 0, 0, nil); } + (instancetype)configurationPreferringHierarchical { return symbols(self, 0, 0, nil); }
- (instancetype)configurationByApplyingConfiguration:(NSImageSymbolConfiguration *)c { return c ? symbols([self class], c->_points > 0 ? c->_points : _points, c->_scale ?: _scale, c->_color ?: _color) : self; } - (id)copyWithZone:(NSZone *)z { return [self retain]; }
@end
@implementation NSImage (ScionSymbols) - (NSImage *)imageWithSymbolConfiguration:(NSImageSymbolConfiguration *)c { return c ? [self _symbolOf:(c->_points > 0 ? c->_points / 13 : 1) * (c->_scale == 1 ? .8 : c->_scale == 3 ? 1.28 : 1) color:c->_color] : self; } + (NSArray *)imageTypes { return @[@"public.png", @"public.jpeg", @"public.tiff", @"com.compuserve.gif", @"com.microsoft.bmp", @"com.apple.icns", @"com.adobe.pdf", @"public.svg-image"]; }
- (CGFloat)recommendedLayerContentsScale:(CGFloat)s { return s > 0 ? s : NSScreen.mainScreen.backingScaleFactor; } - (id)layerContentsForContentsScale:(CGFloat)s { return self; } @end

@implementation NSImageView (ScionSymbols)   /* kept with the image it is for: a new one takes it too (setImage:) */
- (NSImageSymbolConfiguration *)symbolConfiguration { return objc_getAssociatedObject(self, @selector(symbolConfiguration)); } - (void)setSymbolConfiguration:(NSImageSymbolConfiguration *)c { objc_setAssociatedObject(self, @selector(symbolConfiguration), c, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (NSImage *)_drawn { NSImageSymbolConfiguration *c = self.symbolConfiguration; NSImage *i = self.image; return c && [i respondsToSelector:@selector(_mwSymbol)] && [(id)i _mwSymbol] ? [i imageWithSymbolConfiguration:c] : i; }
@end

/* ---------------- views, windows, menus ---------------- */
@implementation NSView (ScionMore)
- (void)getRectsBeingDrawn:(const NSRect **)r count:(NSInteger *)n { static __thread NSRect one; one = self.visibleRect; if (r) *r = &one; if (n) *n = 1; }
- (NSArray *)registeredDraggedTypes { return @[]; } - (BOOL)allowsVibrancy { return NO; } - (BOOL)canDraw { return self.window != nil && !self.isHiddenOrHasHiddenAncestor; } - (BOOL)hasAmbiguousLayout { return NO; }
@end
@implementation NSScrollView (ScionSizes)
+ (NSSize)frameSizeForContentSize:(NSSize)s horizontalScrollerClass:(Class)h verticalScrollerClass:(Class)v borderType:(NSUInteger)b controlSize:(NSUInteger)c scrollerStyle:(NSInteger)st {
    CGFloat w = st == 1 ? 0 : 15, e = b == 0 ? 0 : b == 3 ? 4 : 2; return NSMakeSize(s.width + (v ? w : 0) + e, s.height + (h ? w : 0) + e);
}
+ (NSSize)contentSizeForFrameSize:(NSSize)s horizontalScrollerClass:(Class)h verticalScrollerClass:(Class)v borderType:(NSUInteger)b controlSize:(NSUInteger)c scrollerStyle:(NSInteger)st {
    NSSize f = [self frameSizeForContentSize:NSZeroSize horizontalScrollerClass:h verticalScrollerClass:v borderType:b controlSize:c scrollerStyle:st]; return NSMakeSize(MAX(0, s.width - f.width), MAX(0, s.height - f.height));
}
- (CGFloat)lineScroll { return 10; } - (CGFloat)pageScroll { return 10; } - (CGFloat)verticalLineScroll { return 10; } - (CGFloat)verticalPageScroll { return 10; }
@end
@implementation NSWindow (ScionMore)
+ (CGFloat)minFrameWidthWithTitle:(NSString *)t styleMask:(NSUInteger)m { return ceil([t sizeWithAttributes:@{NSFontAttributeName: [NSFont titleBarFontOfSize:0]}].width) + ((m & 1) ? 120 : 0); }
+ (NSInteger)windowNumberAtPoint:(NSPoint)p belowWindowWithWindowNumber:(NSInteger)n { for (NSWindow *w in [NSApp orderedWindows]) if (w.isVisible && w.windowNumber != n && NSPointInRect(p, w.frame)) return w.windowNumber; return 0; }
+ (void)removeFrameUsingName:(NSString *)n { [[NSUserDefaults standardUserDefaults] removeObjectForKey:[@"NSWindow Frame " stringByAppendingString:n ?: @""]]; }
- (BOOL)canRepresentDisplayGamut:(NSInteger)g { return g == 2; }   /* sRGB */
@end
@implementation NSPopUpButton (ScionEdge) - (NSUInteger)preferredEdge { return 1; } - (void)setPreferredEdge:(NSUInteger)e { } @end
@implementation NSWindow (ScionRestoration) - (Class)restorationClass { return Nil; } - (void)setRestorationClass:(Class)c { } @end   /* (windows are not restored) */
@implementation NSMenu (ScionLookup) - (NSInteger)indexOfItemWithRepresentedObject:(id)o { NSInteger i = 0; for (NSMenuItem *m in self.itemArray) { if (m.representedObject == o || [m.representedObject isEqual:o]) return i; i++; } return -1; } @end
@implementation NSTextView (ScionMore)
- (NSPoint)textContainerOrigin { return NSMakePoint(self.textContainerInset.width, self.textContainerInset.height); }
- (NSDictionary *)linkTextAttributes { return @{NSForegroundColorAttributeName: [NSColor linkColor], NSUnderlineStyleAttributeName: @1}; }
- (void)breakUndoCoalescing { }
@end
@implementation NSEvent (ScionModifiers) - (NSString *)charactersByApplyingModifiers:(NSUInteger)m { return (m & NSEventModifierFlagShift) ? self.charactersIgnoringModifiers.uppercaseString : self.charactersIgnoringModifiers.lowercaseString; } @end
@implementation NSFontManager (ScionWeight) - (NSFont *)convertWeight:(BOOL)up ofFont:(NSFont *)f { return up ? [self convertFont:f toHaveTrait:NSBoldFontMask] : [self convertFont:f toNotHaveTrait:NSBoldFontMask]; } @end
@implementation NSViewController (ScionLoad) - (void)loadViewIfNeeded { [self view]; } - (NSView *)viewIfLoaded { return self.isViewLoaded ? self.view : nil; } @end
@implementation NSSearchField (ScionTemplate) - (NSMenu *)searchMenuTemplate { return objc_getAssociatedObject(self, "scion_template"); } - (void)setSearchMenuTemplate:(NSMenu *)m { objc_setAssociatedObject(self, "scion_template", m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } @end   /* ponytail: kept, not shown */
@implementation NSResponder (ScionUndo)   /* the next responder's; a window's own */
- (NSUndoManager *)undoManager { return self.nextResponder.undoManager; }
- (id)touchBar { return nil; } - (void)setTouchBar:(id)t { } - (id)makeTouchBar { return nil; }
@end
@implementation NSWindow (ScionUndo)
- (NSUndoManager *)undoManager {
    if ([self.delegate respondsToSelector:@selector(windowWillReturnUndoManager:)]) { NSUndoManager *m = [(id)self.delegate windowWillReturnUndoManager:self]; if (m) return m; }
    NSUndoManager *m = objc_getAssociatedObject(self, "scion_undo");
    if (!m) { m = [[[NSUndoManager alloc] init] autorelease]; objc_setAssociatedObject(self, "scion_undo", m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return m;
}
@end
@implementation NSView (ScionKept)   /* ponytail: kept, not drawn or used */
- (NSShadow *)shadow { return objc_getAssociatedObject(self, "scion_shadow"); } - (void)setShadow:(NSShadow *)s { objc_setAssociatedObject(self, "scion_shadow", s, OBJC_ASSOCIATION_COPY_NONATOMIC); }
- (NSUInteger)allowedTouchTypes { return 0; } - (void)setAllowedTouchTypes:(NSUInteger)t { }
@end
@implementation NSScrollView (ScionKept)
- (BOOL)hasVerticalRuler { return NO; } - (void)setHasVerticalRuler:(BOOL)f { } - (BOOL)hasHorizontalRuler { return NO; } - (void)setHasHorizontalRuler:(BOOL)f { }
- (NSCursor *)documentCursor { return nil; } - (void)setDocumentCursor:(NSCursor *)c { }
- (void)setLineScroll:(CGFloat)v { } - (void)setPageScroll:(CGFloat)v { } - (void)setVerticalLineScroll:(CGFloat)v { } - (void)setHorizontalLineScroll:(CGFloat)v { } - (void)setVerticalPageScroll:(CGFloat)v { } - (void)setHorizontalPageScroll:(CGFloat)v { }
@end

/* ---------------- MetalKit: textures from images ---------------- */
#import <Metal/Metal.h>
#define LOADER_KEY(n) NSString *const MTKTextureLoaderOption##n = @"MTKTextureLoaderOption" #n;
LOADER_KEY(AllocateMipmaps) LOADER_KEY(GenerateMipmaps) LOADER_KEY(SRGB) LOADER_KEY(TextureUsage) LOADER_KEY(TextureCPUCacheMode) LOADER_KEY(TextureStorageMode) LOADER_KEY(CubeLayout) LOADER_KEY(Origin)
NSString *const MTKTextureLoaderOriginTopLeft = @"MTKTextureLoaderOriginTopLeft", *const MTKTextureLoaderOriginBottomLeft = @"MTKTextureLoaderOriginBottomLeft",
         *const MTKTextureLoaderOriginFlippedVertically = @"MTKTextureLoaderOriginFlippedVertically", *const MTKTextureLoaderErrorDomain = @"MTKTextureLoaderErrorDomain";
@interface MTKTextureLoader : NSObject @property (readonly) id<MTLDevice> device; @end
@implementation MTKTextureLoader { id<MTLDevice> _device; }   /* ponytail: 8-bit images; no KTX or PVR files, asset catalogs or cube maps, and only the mipmaps that are asked to be generated */
- (instancetype)initWithDevice:(id<MTLDevice>)d { if ((self = [super init])) _device = [d retain]; return self; }
- (void)dealloc { [_device release]; [super dealloc]; }
- (id<MTLDevice>)device { return _device; }
- (id<MTLTexture>)newTextureWithCGImage:(CGImageRef)i options:(NSDictionary *)o error:(NSError **)e {
    size_t w = CGImageGetWidth(i), h = CGImageGetHeight(i); void *px = w && h ? calloc(h, w * 4) : NULL;
    if (!px) { if (e) *e = [NSError errorWithDomain:MTKTextureLoaderErrorDomain code:0 userInfo:@{NSLocalizedDescriptionKey: @"The image has no pixels"}]; return nil; }
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGContextRef c = CGBitmapContextCreate(px, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    NSString *origin = o[MTKTextureLoaderOptionOrigin];
    if ([origin isEqualToString:MTKTextureLoaderOriginBottomLeft] || [origin isEqualToString:MTKTextureLoaderOriginFlippedVertically]) { CGContextTranslateCTM(c, 0, h); CGContextScaleCTM(c, 1, -1); }
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), i); CGContextRelease(c); CGColorSpaceRelease(cs);
    BOOL mips = [o[MTKTextureLoaderOptionGenerateMipmaps] boolValue] || [o[MTKTextureLoaderOptionAllocateMipmaps] boolValue];
    MTLTextureDescriptor *d = [NSClassFromString(@"MTLTextureDescriptor") texture2DDescriptorWithPixelFormat:[o[MTKTextureLoaderOptionSRGB] boolValue] ? MTLPixelFormatBGRA8Unorm_sRGB : MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:mips];
    if (o[MTKTextureLoaderOptionTextureUsage]) d.usage = [o[MTKTextureLoaderOptionTextureUsage] unsignedIntegerValue];
    id<MTLTexture> t = [_device newTextureWithDescriptor:d];
    [t replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:px bytesPerRow:w * 4]; free(px);
    if (t && [o[MTKTextureLoaderOptionGenerateMipmaps] boolValue]) {
        id<MTLCommandQueue> q = [_device newCommandQueue]; id<MTLCommandBuffer> b = [q commandBuffer]; id<MTLBlitCommandEncoder> x = [b blitCommandEncoder];
        [x generateMipmapsForTexture:t]; [x endEncoding]; [b commit]; [b waitUntilCompleted]; [q release];
    }
    if (!t && e) *e = [NSError errorWithDomain:MTKTextureLoaderErrorDomain code:0 userInfo:nil];
    return t;
}
- (id<MTLTexture>)newTextureWithData:(NSData *)data options:(NSDictionary *)o error:(NSError **)e {
    NSBitmapImageRep *r = data ? [NSBitmapImageRep imageRepWithData:data] : nil; CGImageRef i = r.CGImage;
    if (!i) { if (e) *e = [NSError errorWithDomain:MTKTextureLoaderErrorDomain code:0 userInfo:@{NSLocalizedDescriptionKey: @"The data is not an image that can be read"}]; return nil; }
    return [self newTextureWithCGImage:i options:o error:e];
}
- (id<MTLTexture>)newTextureWithContentsOfURL:(NSURL *)u options:(NSDictionary *)o error:(NSError **)e { NSData *d = [NSData dataWithContentsOfURL:u options:0 error:e]; return d ? [self newTextureWithData:d options:o error:e] : nil; }
- (id<MTLTexture>)newTextureWithName:(NSString *)n scaleFactor:(CGFloat)s bundle:(NSBundle *)b options:(NSDictionary *)o error:(NSError **)e {
    NSImage *i = b ? [b imageForResource:n] : [NSImage imageNamed:n]; CGImageRef c = [i CGImageForProposedRect:NULL context:nil hints:nil];
    if (!c) { if (e) *e = [NSError errorWithDomain:MTKTextureLoaderErrorDomain code:0 userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"There is no image named %@", n]}]; return nil; }
    return [self newTextureWithCGImage:c options:o error:e];
}
@end
@implementation NSShadow (ScionCopy) - (id)copyWithZone:(NSZone *)z { NSShadow *s = [[NSShadow alloc] init]; s.shadowOffset = self.shadowOffset; s.shadowBlurRadius = self.shadowBlurRadius; s.shadowColor = self.shadowColor; return s; } @end
@implementation NSScreen (ScionColor) - (NSColorSpace *)colorSpace { return [NSColorSpace sRGBColorSpace]; } @end
@implementation NSView (ScionToolTipRects)   /* ponytail: numbered, not shown: only a view's own toolTip is */
- (NSInteger)addToolTipRect:(NSRect)r owner:(id)o userData:(void *)d { static NSInteger tag; return ++tag; }
- (void)removeToolTip:(NSInteger)t { } - (void)removeAllToolTips { }
@end
@interface NSAccessibilityElement : NSObject @property (copy) NSString *accessibilityLabel, *accessibilityRole, *accessibilitySubrole, *accessibilityTitle, *accessibilityIdentifier, *accessibilityHelp, *accessibilityRoleDescription;
@property (retain) id accessibilityValue; @property (assign) id accessibilityParent; @property NSRect accessibilityFrameInParentSpace, accessibilityFrame; @property (copy) NSArray *accessibilityChildren;
@property (getter=isAccessibilityEnabled) BOOL accessibilityEnabled; @property (getter=isAccessibilityFocused) BOOL accessibilityFocused; @property (getter=isAccessibilityElement) BOOL accessibilityElement; @end
@implementation NSAccessibilityElement
- (void)dealloc { [_accessibilityLabel release]; [_accessibilityRole release]; [_accessibilitySubrole release]; [_accessibilityTitle release]; [_accessibilityIdentifier release]; [_accessibilityHelp release]; [_accessibilityRoleDescription release]; [_accessibilityValue release]; [_accessibilityChildren release]; [super dealloc]; }
+ (id)accessibilityElementWithRole:(NSString *)r frame:(NSRect)f label:(NSString *)l parent:(id)p { NSAccessibilityElement *e = [[[self alloc] init] autorelease]; e.accessibilityRole = r; e.accessibilityFrame = f; e.accessibilityLabel = l; e.accessibilityParent = p; return e; }
- (void)accessibilityAddChildElement:(NSAccessibilityElement *)c { self.accessibilityChildren = [self.accessibilityChildren ?: @[] arrayByAddingObject:c]; c.accessibilityParent = self; }
@end
@implementation NSApplication (ScionWindowsMenu)
- (void)changeWindowsItem:(NSWindow *)w title:(NSString *)t filename:(BOOL)f { } - (BOOL)shouldRestoreStateOnNextLaunch { return NO; }
@end
@implementation NSImageRep (ScionCG)
- (CGImageRef)CGImageForProposedRect:(NSRect *)r context:(id)c hints:(id)h {
    if ([self respondsToSelector:@selector(CGImage)]) return [(NSBitmapImageRep *)self CGImage];
    NSImage *i = [[[NSImage alloc] initWithSize:self.size] autorelease]; [i addRepresentation:self]; return [i CGImageForProposedRect:r context:c hints:h];
}
@end
@implementation NSBitmapImageRep (ScionSpaces) - (NSColorSpace *)colorSpace { return self.samplesPerPixel < 3 ? [NSColorSpace deviceGrayColorSpace] : [NSColorSpace sRGBColorSpace]; }
- (NSBitmapImageRep *)bitmapImageRepByConvertingToColorSpace:(NSColorSpace *)s renderingIntent:(NSInteger)i { return self; } - (NSBitmapImageRep *)bitmapImageRepByRetaggingWithColorSpace:(NSColorSpace *)s { return self; } @end

/* ---------------- OpenCL: no platform. What a program's own kernels register at the start is taken, and nothing runs them ---------------- */
void gclRegisterBlockKernelMap(void *map) {} int clGetPlatformIDs(uint32_t n, void **p, uint32_t *k) { if (k) *k = 0; return -1001; } int clGetDeviceIDs(void *p, uint64_t t, uint32_t n, void **d, uint32_t *k) { if (k) *k = 0; return -1; }   /* CL_PLATFORM_NOT_FOUND_KHR, CL_DEVICE_NOT_FOUND */

/* ---------------- modal sessions: a modal window that the program's own loop attends ---------------- */
struct ScionSession { NSWindow *w; NSInteger level; id outer; };
@interface NSApplication (ScionLevel) - (NSInteger)_mwModalLevel:(NSInteger)by; @end
@implementation NSApplication (ScionSessions)
- (void *)beginModalSessionForWindow:(NSWindow *)w {
    struct ScionSession *s = calloc(1, sizeof *s); s->w = [w retain]; s->outer = [self.modalWindow retain]; [w makeKeyAndOrderFront:nil];
    objc_setAssociatedObject(self, "mw_modal_window", w, OBJC_ASSOCIATION_RETAIN); objc_setAssociatedObject(self, "mw_modal", nil, OBJC_ASSOCIATION_ASSIGN); s->level = [self _mwModalLevel:1]; return s;
}
- (void *)beginModalSessionForWindow:(NSWindow *)w relativeToWindow:(NSWindow *)o { return [self beginModalSessionForWindow:w]; }
- (NSInteger)runModalSession:(void *)p {
    struct ScionSession *s = p; NSEvent *e; while ([self _mwModalLevel:0] >= s->level && (e = [self nextEventMatchingMask:NSEventMaskAny untilDate:nil inMode:NSModalPanelRunLoopMode dequeue:YES])) [self sendEvent:e];
    return [self _mwModalLevel:0] >= s->level ? -1002 : (NSInteger)objc_getAssociatedObject(self, "mw_modal") ?: -1000;   /* NSModalResponseContinue, …Stop */
}
- (void)endModalSession:(void *)p { struct ScionSession *s = p; if ([self _mwModalLevel:0] >= s->level) [self _mwModalLevel:-1]; objc_setAssociatedObject(self, "mw_modal_window", s->outer, OBJC_ASSOCIATION_RETAIN); [s->w release]; [s->outer release]; free(s); }
@end
@implementation NSRunningApplication (ScionOthers)   /* this program is the only one there is */
+ (NSArray *)runningApplicationsWithBundleIdentifier:(NSString *)i { NSRunningApplication *a = [self currentApplication]; return [a.bundleIdentifier isEqual:i] ? @[a] : @[]; } + (instancetype)runningApplicationWithProcessIdentifier:(pid_t)p { return p == getpid() ? [self currentApplication] : nil; }
+ (void)terminateAutomaticallyTerminableApplications {} - (NSInteger)executableArchitecture { return 0x01000007; } - (BOOL)activateFromApplication:(id)a options:(NSUInteger)o { return [self activateWithOptions:o]; }
@end
