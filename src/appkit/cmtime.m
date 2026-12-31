/* cmtime.m — CoreMedia's times and ranges of time, the calls about displays that a PC answers with "no" (mirrors, gamma tables,
 * brightness), and the Now Playing center, which keeps what it is told (ponytail: the system's media controls do not show it). */
#import "internal.h"
typedef struct { int64_t value; int32_t scale; uint32_t flags; int64_t epoch; } CMTime;   /* flags: 1 valid, 2 rounded, 4 +infinity, 8 -infinity, 16 indefinite */
typedef struct { CMTime start, duration; } CMTimeRange;
CGSize CGDisplayScreenSize(uint32_t d);
enum { VALID = 1, ROUNDED = 2, INF = 4, NEGINF = 8, INDEF = 16 };
const CMTime kCMTimeIndefinite = {0, 0, VALID | INDEF, 0}, kCMTimeNegativeInfinity = {0, 0, VALID | NEGINF, 0};
extern const CMTime kCMTimeInvalid, kCMTimeZero, kCMTimePositiveInfinity;
const CMTimeRange kCMTimeRangeZero = {{0, 1, 1, 0}, {0, 1, 1, 0}}, kCMTimeRangeInvalid = {{0, 0, 0, 0}, {0, 0, 0, 0}};
static BOOL number(CMTime t) { return (t.flags & (VALID | INF | NEGINF | INDEF)) == VALID && t.scale > 0; }
CMTime CMTimeMakeWithEpoch(int64_t v, int32_t s, int64_t e) { return (CMTime){v, s, s > 0 ? VALID : 0, e}; }
CMTime CMTimeMake(int64_t v, int32_t s) { return CMTimeMakeWithEpoch(v, s, 0); }
CMTime CMTimeMakeWithSeconds(double d, int32_t s) {
    if (isnan(d)) return kCMTimeInvalid; if (isinf(d)) return d > 0 ? kCMTimePositiveInfinity : kCMTimeNegativeInfinity;
    while (s > 1 && fabs(d * s) > 9.2e18) s /= 2;
    double v = d * s; CMTime t = CMTimeMake((int64_t)v, s); if ((double)t.value != v) t.flags |= ROUNDED; return t;
}
double CMTimeGetSeconds(CMTime t) { return number(t) ? (double)t.value / t.scale : t.flags & INF ? INFINITY : t.flags & NEGINF ? -INFINITY : NAN; }
/* how: 1 half away from zero, 2 toward zero, 3 away from it, 4 as QuickTime (toward zero to a coarser scale), 5 up, 6 down */
CMTime CMTimeConvertScale(CMTime t, int32_t to, uint32_t how) {
    if (!number(t) || to <= 0) return number(t) ? kCMTimeInvalid : t; if (to == t.scale) return t;
    int64_t q = t.value / t.scale, r = t.value % t.scale, part = r * to, v = part / t.scale, left = part % t.scale, sign = left < 0 ? -1 : 1;
    if (left) {
        if (how == 4) how = to > t.scale ? 1 : 2;
        if (how <= 1 ? 2 * llabs(left) >= t.scale : how == 3 || (how == 5 && left > 0) || (how == 6 && left < 0)) v += sign;
        t.flags |= ROUNDED;
    }
    t.value = q * to + v; t.scale = to; return t;
}
static void same(CMTime *a, CMTime *b) {   /* one scale for both: the least that holds both exactly, or the finer of them */
    if (a->scale == b->scale) return; int64_t x = a->scale, y = b->scale; while (y) { int64_t m = x % y; x = y; y = m; }
    int64_t l = (int64_t)a->scale / x * b->scale; int32_t s = l <= INT32_MAX ? (int32_t)l : MAX(a->scale, b->scale);
    *a = CMTimeConvertScale(*a, s, 1); *b = CMTimeConvertScale(*b, s, 1);
}
int32_t CMTimeCompare(CMTime a, CMTime b) {   /* -infinity, the numbers, indefinite, +infinity, invalid */
    #define RANK(t) (!((t).flags & VALID) ? 4 : (t).flags & INF ? 3 : (t).flags & INDEF ? 2 : (t).flags & NEGINF ? 0 : 1)
    int x = RANK(a), y = RANK(b); if (x != y || x != 1) return x < y ? -1 : x > y;
    if (a.epoch != b.epoch) return a.epoch < b.epoch ? -1 : 1; same(&a, &b); return a.value < b.value ? -1 : a.value > b.value;
}
static CMTime sum(CMTime a, CMTime b, int sign) {
    if (!(a.flags & VALID) || !(b.flags & VALID)) return kCMTimeInvalid;
    if (sign < 0) { if (b.flags & (INF | NEGINF)) b.flags ^= INF | NEGINF; b.value = -b.value; }
    if ((a.flags | b.flags) & INDEF) return kCMTimeIndefinite; uint32_t f = (a.flags | b.flags) & (INF | NEGINF);
    if (f) return f == (INF | NEGINF) ? kCMTimeInvalid : f == INF ? kCMTimePositiveInfinity : kCMTimeNegativeInfinity;
    same(&a, &b); CMTime t = {a.value + b.value, a.scale, a.flags | b.flags, a.epoch == b.epoch ? (sign < 0 ? 0 : a.epoch) : a.epoch}; return t;
}
CMTime CMTimeAdd(CMTime a, CMTime b) { return sum(a, b, 1); }
CMTime CMTimeSubtract(CMTime a, CMTime b) { return sum(a, b, -1); }
CMTime CMTimeMultiply(CMTime t, int32_t n) { if (number(t)) t.value *= n; return t; }
CMTime CMTimeMultiplyByFloat64(CMTime t, double n) { return number(t) ? CMTimeMakeWithSeconds(CMTimeGetSeconds(t) * n, MAX(t.scale, 65536)) : t; }
CMTime CMTimeMultiplyByRatio(CMTime t, int32_t n, int32_t d) { return number(t) && d ? CMTimeMakeWithSeconds(CMTimeGetSeconds(t) * n / d, MAX(t.scale, 65536)) : t; }
CMTime CMTimeAbsoluteValue(CMTime t) { if (t.flags & NEGINF) return kCMTimePositiveInfinity; t.value = llabs(t.value); return t; }
CMTime CMTimeMinimum(CMTime a, CMTime b) { return CMTimeCompare(a, b) <= 0 ? a : b; }
CMTime CMTimeMaximum(CMTime a, CMTime b) { return CMTimeCompare(a, b) >= 0 ? a : b; }
CFDictionaryRef CMTimeCopyAsDictionary(CMTime t, CFAllocatorRef al) { return (CFDictionaryRef)[@{@"value": @(t.value), @"timescale": @(t.scale), @"flags": @(t.flags), @"epoch": @(t.epoch)} retain]; }
CMTime CMTimeMakeFromDictionary(CFDictionaryRef r) { NSDictionary *d = (NSDictionary *)r; if (!d[@"value"] || !d[@"timescale"]) return kCMTimeInvalid; return (CMTime){[d[@"value"] longLongValue], [d[@"timescale"] intValue], d[@"flags"] ? [d[@"flags"] unsignedIntValue] : VALID, [d[@"epoch"] longLongValue]}; }

static BOOL range(CMTimeRange r) { return r.start.flags & VALID && r.duration.flags & VALID && !r.duration.epoch && r.duration.value >= 0; }
CMTimeRange CMTimeRangeMake(CMTime s, CMTime d) { return (CMTimeRange){s, d}; }
CMTime CMTimeRangeGetEnd(CMTimeRange r) { return range(r) ? CMTimeAdd(r.start, r.duration) : kCMTimeInvalid; }
CMTimeRange CMTimeRangeFromTimeToTime(CMTime a, CMTime b) { return (CMTimeRange){a, CMTimeSubtract(b, a)}; }
unsigned char CMTimeRangeEqual(CMTimeRange a, CMTimeRange b) { return !CMTimeCompare(a.start, b.start) && !CMTimeCompare(a.duration, b.duration); }
unsigned char CMTimeRangeContainsTime(CMTimeRange r, CMTime t) { return range(r) && CMTimeCompare(t, r.start) >= 0 && CMTimeCompare(t, CMTimeRangeGetEnd(r)) < 0; }
unsigned char CMTimeRangeContainsTimeRange(CMTimeRange a, CMTimeRange b) { return range(a) && range(b) && CMTimeCompare(b.start, a.start) >= 0 && CMTimeCompare(CMTimeRangeGetEnd(b), CMTimeRangeGetEnd(a)) <= 0; }
CMTimeRange CMTimeRangeGetIntersection(CMTimeRange a, CMTimeRange b) {
    if (!range(a) || !range(b)) return kCMTimeRangeInvalid; CMTime s = CMTimeMaximum(a.start, b.start), e = CMTimeMinimum(CMTimeRangeGetEnd(a), CMTimeRangeGetEnd(b));
    return CMTimeCompare(s, e) >= 0 ? kCMTimeRangeZero : CMTimeRangeFromTimeToTime(s, e);
}
CMTimeRange CMTimeRangeGetUnion(CMTimeRange a, CMTimeRange b) { if (!range(a) || !range(b)) return kCMTimeRangeInvalid; return CMTimeRangeFromTimeToTime(CMTimeMinimum(a.start, b.start), CMTimeMaximum(CMTimeRangeGetEnd(a), CMTimeRangeGetEnd(b))); }

/* ---------------- displays: none mirrors another, and their light is the system's own business */
enum { DISPLAY_ERROR = 1000 /* kCGErrorFailure */ };
unsigned CGDisplayIsOnline(uint32_t d) { return d >= 1 && d <= [NSScreen screens].count; } unsigned CGDisplayIsAsleep(uint32_t d) { return 0; }
unsigned CGDisplayIsInMirrorSet(uint32_t d) { return 0; } unsigned CGDisplayIsInHWMirrorSet(uint32_t d) { return 0; } uint32_t CGDisplayMirrorsDisplay(uint32_t d) { return 0; } uint32_t CGDisplayUnitNumber(uint32_t d) { return d; }
int CGBeginDisplayConfiguration(void **c) { *c = NULL; return DISPLAY_ERROR; } int CGCompleteDisplayConfiguration(void *c, uint32_t o) { return DISPLAY_ERROR; } int CGCancelDisplayConfiguration(void *c) { return 0; }
int CGConfigureDisplayMirrorOfDisplay(void *c, uint32_t d, uint32_t of) { return DISPLAY_ERROR; }
int CGGetDisplayTransferByTable(uint32_t d, uint32_t n, float *r, float *g, float *b, uint32_t *made) { for (uint32_t i = 0; i < n; i++) r[i] = g[i] = b[i] = n > 1 ? (float)i / (float)(n - 1) : 1; *made = n; return 0; }
int CGSetDisplayTransferByTable(uint32_t d, uint32_t n, const float *r, const float *g, const float *b) { return DISPLAY_ERROR; }
void CGDisplayRestoreColorSyncSettings(void) { } uint32_t CGDisplayIOServicePort(uint32_t d) { return 0; } void CGSServiceForDisplayNumber(uint32_t d, uint32_t *s) { *s = 0; }
CFArrayRef CGDisplayCopyAllDisplayModes(uint32_t d, CFDictionaryRef o) { id m = (id)CGDisplayCopyDisplayMode(d); CFArrayRef a = (CFArrayRef)[[NSArray alloc] initWithObjects:m, nil]; [m release]; return a; }
int CGGetDisplaysWithRect(CGRect r, uint32_t max, uint32_t *d, uint32_t *count) { uint32_t n = 0, all = (uint32_t)[NSScreen screens].count; for (uint32_t i = 1; i <= all; i++) if (CGRectIntersectsRect(CGDisplayBounds(i), r)) { if (d && n < max) d[n] = i; if (!d || n < max) n++; } *count = n; return 0; }
CFDictionaryRef CoreDisplay_DisplayCreateInfoDictionary(uint32_t d) {
    if (!CGDisplayIsOnline(d)) return NULL; NSScreen *s = [NSScreen screens][d - 1]; CGSize mm = CGDisplayScreenSize(d);
    return (CFDictionaryRef)[@{@"DisplayProductName": @{@"en_US": s.localizedName ?: @"Display"}, @"DisplayVendorID": @(0x5343), @"DisplayProductID": @(d), @"DisplaySerialNumber": @0, @"DisplayHorizontalImageSize": @(mm.width), @"DisplayVerticalImageSize": @(mm.height), @"kCGDisplayPixelWidth": @(CGDisplayPixelsWide(d)), @"kCGDisplayPixelHeight": @(CGDisplayPixelsHigh(d))} retain];
}
CFDictionaryRef IODisplayCreateInfoDictionary(uint32_t service, uint32_t o) { return (CFDictionaryRef)[@{} retain]; }
int DisplayServicesGetBrightness(uint32_t d, float *b) { return -1; } int DisplayServicesSetBrightness(uint32_t d, float b) { return -1; }
int IOConnectCallMethod(uint32_t c, uint32_t sel, const uint64_t *in, uint32_t nin, const void *ins, size_t nins, uint64_t *out, uint32_t *nout, void *outs, size_t *nouts) { return (int)0xe00002c7; /* kIOReturnUnsupported */ }
int IOFBGetI2CInterfaceCount(uint32_t f, uint32_t *n) { *n = 0; return 0; } int IOFBCopyI2CInterfaceForBus(uint32_t f, uint32_t bus, uint32_t *i) { *i = 0; return (int)0xe00002f0; }

/* the pixels whose color lies between the limits (a pair for each component) become clear */
CGImageRef CGImageCreateWithMaskingColors(CGImageRef im, const CGFloat *lim) {
    size_t w = CGImageGetWidth(im), h = CGImageGetHeight(im); if (!im || !w || !h) return NULL;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast); CGColorSpaceRelease(cs); if (!c) return NULL;
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), im); uint8_t *p = CGBitmapContextGetData(c); BOOL gray = CGColorSpaceGetNumberOfComponents(CGImageGetColorSpace(im)) == 1;
    for (size_t i = 0; i < w * h; i++, p += 4) { BOOL in = YES; for (int k = 0; k < 3; k++) { const CGFloat *l = lim + (gray ? 0 : 2 * k); if (p[k] < l[0] || p[k] > l[1]) in = NO; } if (in) p[0] = p[1] = p[2] = p[3] = 0; }
    CGImageRef r = CGBitmapContextCreateImage(c); CGContextRelease(c); return r;
}

/* ---------------- what is playing */
@interface MPNowPlayingInfoCenter : NSObject @property (copy) NSDictionary *nowPlayingInfo; @property NSUInteger playbackState; @end
@implementation MPNowPlayingInfoCenter + (instancetype)defaultCenter { static id c; return c ?: (c = [[self alloc] init]); } - (void)dealloc { [_nowPlayingInfo release]; [super dealloc]; } @end
@interface MPRemoteCommand : NSObject @property (getter=isEnabled) BOOL enabled; @property (copy) NSArray *preferredIntervals; @end
@implementation MPRemoteCommand - (instancetype)init { if ((self = [super init])) _enabled = YES; return self; } - (void)dealloc { [_preferredIntervals release]; [super dealloc]; }
- (void)addTarget:(id)t action:(SEL)a { } - (id)addTargetWithHandler:(id)h { return [[[NSObject alloc] init] autorelease]; } - (void)removeTarget:(id)t action:(SEL)a { } - (void)removeTarget:(id)t { }
@end
@interface MPRemoteCommandCenter : NSObject @end
@implementation MPRemoteCommandCenter { NSMutableDictionary *_all; }
+ (instancetype)sharedCommandCenter { static id c; return c ?: (c = [[self alloc] init]); }
- (MPRemoteCommand *)_named:(SEL)s { if (!_all) _all = [[NSMutableDictionary alloc] init]; NSString *n = NSStringFromSelector(s); MPRemoteCommand *c = _all[n]; if (!c) { c = [[[MPRemoteCommand alloc] init] autorelease]; _all[n] = c; } return c; }
#define COMMAND(n) - (MPRemoteCommand *)n { return [self _named:_cmd]; }
COMMAND(playCommand) COMMAND(pauseCommand) COMMAND(stopCommand) COMMAND(togglePlayPauseCommand) COMMAND(nextTrackCommand) COMMAND(previousTrackCommand) COMMAND(changePlaybackRateCommand) COMMAND(changePlaybackPositionCommand)
COMMAND(skipForwardCommand) COMMAND(skipBackwardCommand) COMMAND(seekForwardCommand) COMMAND(seekBackwardCommand) COMMAND(changeRepeatModeCommand) COMMAND(changeShuffleModeCommand) COMMAND(ratingCommand) COMMAND(likeCommand) COMMAND(dislikeCommand) COMMAND(bookmarkCommand)
@end
@interface MPMediaItemArtwork : NSObject @property (readonly) CGRect bounds; @end
@implementation MPMediaItemArtwork - (instancetype)initWithBoundsSize:(CGSize)s requestHandler:(id)h { if ((self = [super init])) _bounds.size = s; return self; } - (instancetype)initWithImage:(NSImage *)i { return [self initWithBoundsSize:i.size requestHandler:nil]; } @end
