/* media.m — ScreenCaptureKit, CoreWLAN and Core Media as an app finds them with nothing behind: the screen is not captured (the
 * answer is the error of a person who did not allow it), there is no Wi-Fi interface, and no sample or pixel buffers arrive.
 * And the arithmetic of Accelerate (vDSP, vImage) that such apps use, which is real. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#define K(name, value) extern NSString *const name; NSString *const name = value;

/* ======================================================================= ScreenCaptureKit */
K(SCStreamErrorDomain, @"com.apple.ScreenCaptureKit.SCStreamErrorDomain")
K(SCStreamFrameInfoStatus, @"SCStreamUpdateFrameStatus") K(SCStreamFrameInfoDisplayTime, @"SCStreamUpdateFrameDisplayTime")
static NSError *mw_no_capture(void) {
    return [NSError errorWithDomain:SCStreamErrorDomain code:-3801 /* SCStreamErrorUserDeclined */ userInfo:@{NSLocalizedDescriptionKey: @"Scion does not capture the screen."}];
}
typedef void (^mw_answer)(id, NSError *); typedef void (^mw_failure)(NSError *);
static void mw_deny(mw_answer h) { if (!h) return; h = [h copy]; dispatch_async(dispatch_get_global_queue(0, 0), ^{ h(nil, mw_no_capture()); [h release]; }); }
static void mw_deny1(mw_failure h) { if (!h) return; h = [h copy]; dispatch_async(dispatch_get_global_queue(0, 0), ^{ h(mw_no_capture()); [h release]; }); }
@interface SCRunningApplication : NSObject @end
@implementation SCRunningApplication @end
@interface SCDisplay : NSObject @end
@implementation SCDisplay @end
@interface SCWindow : NSObject @end
@implementation SCWindow @end
@interface SCShareableContent : NSObject @end
@implementation SCShareableContent
+ (void)getShareableContentWithCompletionHandler:(mw_answer)h { mw_deny(h); }
+ (void)getShareableContentExcludingDesktopWindows:(BOOL)d onScreenWindowsOnly:(BOOL)o completionHandler:(mw_answer)h { mw_deny(h); }
- (NSArray *)displays { return @[]; }
- (NSArray *)windows { return @[]; }
- (NSArray *)applications { return @[]; }
@end
@interface SCContentFilter : NSObject @end
@implementation SCContentFilter
- (instancetype)initWithDesktopIndependentWindow:(id)w { return [self init]; }
- (instancetype)initWithDisplay:(id)d excludingWindows:(NSArray *)w { return [self init]; }
- (instancetype)initWithDisplay:(id)d includingWindows:(NSArray *)w { return [self init]; }
- (instancetype)initWithDisplay:(id)d excludingApplications:(NSArray *)a exceptingWindows:(NSArray *)w { return [self init]; }
- (instancetype)initWithDisplay:(id)d includingApplications:(NSArray *)a exceptingWindows:(NSArray *)w { return [self init]; }
- (CGRect)contentRect { return CGRectZero; }
- (float)pointPixelScale { return 1; }
@end
typedef struct { int64_t value; int32_t timescale; uint32_t flags; int64_t epoch; } CMTime;
@interface SCStreamConfiguration : NSObject
@property size_t width, height; @property CMTime minimumFrameInterval; @property uint32_t pixelFormat; @property BOOL scalesToFit, showsCursor, capturesAudio, excludesCurrentProcessAudio;
@property CGRect sourceRect, destinationRect; @property NSInteger queueDepth, sampleRate, channelCount, captureResolution; @property BOOL ignoreShadowsSingleWindow, ignoreShadowsDisplay, preservesAspectRatio;
@property CGColorRef backgroundColor; @property (copy) NSString *colorSpaceName;
@end
@implementation SCStreamConfiguration
- (void)dealloc { [_colorSpaceName release]; [super dealloc]; }
@end
@interface SCScreenshotManager : NSObject @end
@implementation SCScreenshotManager
+ (void)captureImageWithFilter:(id)f configuration:(id)c completionHandler:(mw_answer)h { mw_deny(h); }
+ (void)captureSampleBufferWithFilter:(id)f configuration:(id)c completionHandler:(mw_answer)h { mw_deny(h); }
+ (void)captureImageInRect:(CGRect)r completionHandler:(mw_answer)h { mw_deny(h); }
@end
@interface SCStream : NSObject @end
@implementation SCStream
- (instancetype)initWithFilter:(id)f configuration:(id)c delegate:(id)d { return [self init]; }
- (BOOL)addStreamOutput:(id)o type:(NSInteger)t sampleHandlerQueue:(dispatch_queue_t)q error:(NSError **)e { return YES; }
- (BOOL)removeStreamOutput:(id)o type:(NSInteger)t error:(NSError **)e { return YES; }
- (void)startCaptureWithCompletionHandler:(mw_failure)h { mw_deny1(h); }
- (void)stopCaptureWithCompletionHandler:(mw_failure)h { mw_deny1(h); }
- (void)updateConfiguration:(id)c completionHandler:(mw_failure)h { mw_deny1(h); }
- (void)updateContentFilter:(id)f completionHandler:(mw_failure)h { mw_deny1(h); }
@end

/* ======================================================================= CoreMedia, CoreVideo: no buffer is ever made */
CFArrayRef CMSampleBufferGetSampleAttachmentsArray(void *b, Boolean create) { return NULL; }
int CVPixelBufferLockBaseAddress(void *b, uint64_t flags) { return -6661; /* kCVReturnInvalidArgument */ }
int CVPixelBufferUnlockBaseAddress(void *b, uint64_t flags) { return -6661; }
void *CVPixelBufferGetBaseAddress(void *b) { return NULL; }
size_t CVPixelBufferGetBytesPerRow(void *b) { return 0; }
size_t CVPixelBufferGetWidth(void *b) { return 0; }
size_t CVPixelBufferGetHeight(void *b) { return 0; }
uint32_t CVPixelBufferGetPixelFormatType(void *b) { return 0; }
/* the Swift overlays of CoreMedia and IOKit (dyld finds them in any library): CMSampleBuffer.imageBuffer and .isValid, CMTime.init(value:timescale:) and kIOReturnError */
#define SWIFT __attribute__((swiftcall))
SWIFT void *mw_sample_image(__attribute__((swift_context)) void *self) __asm__("_$sSo17CMSampleBufferRefa9CoreMediaE05imageB0So08CVBufferC0aSgvg");
SWIFT void *mw_sample_image(__attribute__((swift_context)) void *self) { return NULL; }
SWIFT bool mw_sample_valid(__attribute__((swift_context)) void *self) __asm__("_$sSo17CMSampleBufferRefa9CoreMediaE7isValidSbvg");
SWIFT bool mw_sample_valid(__attribute__((swift_context)) void *self) { return false; }
SWIFT CMTime mw_time(int64_t v, int32_t s) __asm__("_$sSo6CMTimea9CoreMediaE5value9timescaleABs5Int64V_s5Int32VtcfC");
SWIFT CMTime mw_time(int64_t v, int32_t s) { return (CMTime){v, s, 1, 0}; }
SWIFT int32_t mw_io_error(void) __asm__("_$s5IOKit14kIOReturnErrors5Int32Vvg");
SWIFT int32_t mw_io_error(void) { return (int32_t)0xe00002bc; }

/* ======================================================================= CoreWLAN: no Wi-Fi interface */
@interface CWNetwork : NSObject @end
@implementation CWNetwork @end
@interface CWNetworkProfile : NSObject @end
@implementation CWNetworkProfile @end
@interface CWWiFiClient : NSObject @property (assign) id delegate; @end
@implementation CWWiFiClient
+ (CWWiFiClient *)sharedWiFiClient { static CWWiFiClient *c; if (!c) c = [self new]; return c; }
+ (NSArray *)interfaceNames { return @[]; }
- (id)interface { return nil; }
- (id)interfaceWithName:(NSString *)n { return nil; }
- (NSArray *)interfaces { return @[]; }
- (BOOL)startMonitoringEventWithType:(NSInteger)t error:(NSError **)e { if (e) *e = [NSError errorWithDomain:@"com.apple.coreWLAN.error" code:-3903 /* kCWNotSupportedErr */ userInfo:nil]; return NO; }
- (BOOL)stopMonitoringEventWithType:(NSInteger)t error:(NSError **)e { return YES; }
- (BOOL)stopMonitoringAllEventsAndReturnError:(NSError **)e { return YES; }
@end

/* ======================================================================= CoreImage */
/* a filter keeps its settings and makes no image: its outputImage is nil, and a layer that has it is drawn without it */
@interface CIFilter : NSObject <NSCopying> { NSString *_name; NSMutableDictionary *_values; } @end
@implementation CIFilter
+ (CIFilter *)filterWithName:(NSString *)n {
    if (![n hasPrefix:@"CI"]) return nil;
    CIFilter *f = [[self new] autorelease]; f->_name = [n copy]; f->_values = [NSMutableDictionary new]; return f;
}
+ (CIFilter *)filterWithName:(NSString *)n withInputParameters:(NSDictionary *)p { CIFilter *f = [self filterWithName:n]; for (NSString *k in p) [f setValue:p[k] forKey:k]; return f; }
+ (NSArray *)filterNamesInCategory:(NSString *)c { return @[]; }
- (void)dealloc { [_name release]; [_values release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [[CIFilter filterWithName:_name withInputParameters:_values] retain]; }
- (NSString *)name { return _name; }
- (void)setName:(NSString *)n { if (n != _name) { [_name release]; _name = [n copy]; } }
- (void)setDefaults { [_values removeAllObjects]; }
- (void)setValue:(id)v forKey:(NSString *)k { if ([k isEqualToString:@"name"]) [self setName:v]; else if (v) _values[k] = v; else [_values removeObjectForKey:k]; }
- (id)valueForKey:(NSString *)k { return [k isEqualToString:@"name"] ? _name : _values[k]; }
- (NSArray *)inputKeys { return [_values allKeys]; }
- (id)outputImage { return nil; }
@end

/* ======================================================================= Accelerate */
typedef long S; typedef unsigned long N;
#define EACH for (N i = 0; i < n; i++)
void vDSP_vadd(const float *a, S ia, const float *b, S ib, float *c, S ic, N n) { EACH c[(S)i * ic] = a[(S)i * ia] + b[(S)i * ib]; }
void vDSP_vsub(const float *b, S ib, const float *a, S ia, float *c, S ic, N n) { EACH c[(S)i * ic] = a[(S)i * ia] - b[(S)i * ib]; }   /* (the first is subtracted) */
void vDSP_vdiv(const float *b, S ib, const float *a, S ia, float *c, S ic, N n) { EACH c[(S)i * ic] = a[(S)i * ia] / b[(S)i * ib]; }   /* (the first divides) */
void vDSP_vma(const float *a, S ia, const float *b, S ib, const float *c, S ic, float *d, S id, N n) { EACH d[(S)i * id] = a[(S)i * ia] * b[(S)i * ib] + c[(S)i * ic]; }
void vDSP_vsma(const float *a, S ia, const float *b, const float *c, S ic, float *d, S id, N n) { float k = *b; EACH d[(S)i * id] = a[(S)i * ia] * k + c[(S)i * ic]; }
void vDSP_vsadd(const float *a, S ia, const float *b, float *c, S ic, N n) { float k = *b; EACH c[(S)i * ic] = a[(S)i * ia] + k; }
void vDSP_vsmul(const float *a, S ia, const float *b, float *c, S ic, N n) { float k = *b; EACH c[(S)i * ic] = a[(S)i * ia] * k; }
void vDSP_vfltu8(const unsigned char *a, S ia, float *c, S ic, N n) { EACH c[(S)i * ic] = a[(S)i * ia]; }
void vDSP_sve(const float *a, S ia, float *c, N n) { float s = 0; EACH s += a[(S)i * ia]; *c = s; }
void vDSP_svesq(const float *a, S ia, float *c, N n) { float s = 0; EACH s += a[(S)i * ia] * a[(S)i * ia]; *c = s; }
void vDSP_dotpr(const float *a, S ia, const float *b, S ib, float *c, N n) { float s = 0; EACH s += a[(S)i * ia] * b[(S)i * ib]; *c = s; }
/* correlation; with a negative stride for the filter, from its end, convolution */
void vDSP_conv(const float *a, S ia, const float *f, S f1, float *c, S ic, N n, N p) {
    EACH { float s = 0; for (N k = 0; k < p; k++) s += a[(S)(i + k) * ia] * f[(S)k * f1]; c[(S)i * ic] = s; }
}
typedef struct { void *data; unsigned long height, width; size_t rowBytes; } vImage_Buffer;
enum { TEMP_SIZE = 128, WRONG_SIZE = -21766 /* kvImageRoiLargerThanInputBuffer */ };
long vImageMatrixMultiply_ARGB8888ToPlanar8(const vImage_Buffer *s, const vImage_Buffer *d, const int16_t m[4], int32_t divisor, const int16_t *pre, int32_t post, uint32_t flags) {
    if (flags & TEMP_SIZE) return 0;
    if (d->width > s->width || d->height > s->height) return WRONG_SIZE;
    for (unsigned long y = 0; y < d->height; y++) {
        const uint8_t *p = (const uint8_t *)s->data + y * s->rowBytes; uint8_t *o = (uint8_t *)d->data + y * d->rowBytes;
        for (unsigned long x = 0; x < d->width; x++, p += 4) {
            int32_t v = post;
            for (int k = 0; k < 4; k++) v += m[k] * (p[k] + (pre ? pre[k] : 0));
            v /= divisor ? divisor : 1;
            o[x] = v < 0 ? 0 : v > 255 ? 255 : (uint8_t)v;
        }
    }
    return 0;
}
/* ponytail: each pixel is the mean of those it covers (Apple resamples with Lanczos): sharp when it grows */
long vImageScale_ARGB8888(const vImage_Buffer *s, const vImage_Buffer *d, void *temp, uint32_t flags) {
    if ((flags & TEMP_SIZE) || !s->width || !s->height) return 0;
    for (unsigned long y = 0; y < d->height; y++) {
        unsigned long y0 = y * s->height / d->height, y1 = (y + 1) * s->height / d->height; if (y1 <= y0) y1 = y0 + 1;
        uint8_t *o = (uint8_t *)d->data + y * d->rowBytes;
        for (unsigned long x = 0; x < d->width; x++, o += 4) {
            unsigned long x0 = x * s->width / d->width, x1 = (x + 1) * s->width / d->width, sum[4] = {0}; if (x1 <= x0) x1 = x0 + 1;
            for (unsigned long j = y0; j < y1; j++) for (unsigned long i = x0; i < x1; i++) for (int k = 0; k < 4; k++) sum[k] += ((const uint8_t *)s->data)[j * s->rowBytes + i * 4 + (unsigned)k];
            unsigned long c = (y1 - y0) * (x1 - x0);
            for (int k = 0; k < 4; k++) o[k] = (uint8_t)((sum[k] + c / 2) / c);
        }
    }
    return 0;
}
