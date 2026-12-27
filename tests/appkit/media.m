/* media.m: the calendars that are not Gregorian, units of storage, Accelerate's arithmetic, a small LZVN image stream, the app's icon,
 * and what Scion does not have saying so: screen capture, Wi-Fi, Core Image, animated GIFs. Prints MEDIA OK. */
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL line %d: %s ", __LINE__, #c); printf("" __VA_ARGS__); printf("\n"); exit(1); } } while (0)

typedef struct { void *data; unsigned long height, width; size_t rowBytes; } vImage_Buffer;
void vDSP_vsub(const float *, long, const float *, long, float *, long, unsigned long), vDSP_vdiv(const float *, long, const float *, long, float *, long, unsigned long);
void vDSP_dotpr(const float *, long, const float *, long, float *, unsigned long), vDSP_conv(const float *, long, const float *, long, float *, long, unsigned long, unsigned long);
long vImageScale_ARGB8888(const vImage_Buffer *, const vImage_Buffer *, void *, uint32_t);
long vImageMatrixMultiply_ARGB8888ToPlanar8(const vImage_Buffer *, const vImage_Buffer *, const int16_t *, int32_t, const int16_t *, int32_t, uint32_t);
size_t mw_lzfse_decode(uint8_t *dst, size_t dst_size, const uint8_t *src, size_t src_size);
@interface NSObject (Kits)
+ (void)getShareableContentExcludingDesktopWindows:(BOOL)d onScreenWindowsOnly:(BOOL)o completionHandler:(void (^)(id, NSError *))h;
+ (id)sharedWiFiClient; - (id)interface; + (id)filterWithName:(NSString *)n; - (id)outputImage;
@end
extern NSString *const SCStreamErrorDomain;

static NSDate *day(NSInteger y, NSInteger m, NSInteger d) {
    NSCalendar *g = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; NSDateComponents *c = [NSDateComponents new];
    c.year = y; c.month = m; c.day = d; c.hour = 12; return [g dateFromComponents:c];
}
static void calendars(void) {
    NSCalendarUnit u = NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour;
    NSCalendar *cn = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese];
    CHECK([cn.calendarIdentifier isEqual:NSCalendarIdentifierChinese]);
    NSDateComponents *c = [cn components:u fromDate:day(2026, 2, 17)];   /* the new year */
    CHECK(c.month == 1 && c.day == 1 && c.hour == 12 && !c.leapMonth, "%ld-%ld", (long)c.month, (long)c.day);
    CHECK([[cn dateFromComponents:c] isEqual:day(2026, 2, 17)]);
    c = [cn components:u fromDate:day(2025, 7, 25)];
    CHECK(c.month == 6 && c.day == 1 && c.leapMonth, "leap month %ld-%ld", (long)c.month, (long)c.day);
    CHECK([[cn dateByAddingUnit:NSCalendarUnitMonth value:1 toDate:day(2026, 2, 17) options:0] isEqual:day(2026, 3, 19)]);
    CHECK([cn rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:day(2026, 2, 17)].length == 30);
    NSDate *start = nil; NSTimeInterval len = 0;
    CHECK([cn rangeOfUnit:NSCalendarUnitMonth startDate:&start interval:&len forDate:day(2026, 3, 1)] && len == 30 * 86400 && [cn component:NSCalendarUnitDay fromDate:start] == 1);
    c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierHebrew] components:u fromDate:day(2025, 9, 23)];
    CHECK(c.year == 5786 && c.month == 1 && c.day == 1, "Hebrew %ld-%ld-%ld", (long)c.year, (long)c.month, (long)c.day);
    c = [[NSCalendar calendarWithIdentifier:NSCalendarIdentifierBuddhist] components:u fromDate:day(2026, 12, 27)];
    CHECK(c.year == 2569 && c.month == 12 && c.day == 27);
    CHECK([[NSCalendar alloc] initWithCalendarIdentifier:@"martian"] == nil);
}
static void units(void) {
    NSMeasurement *m = [[NSMeasurement alloc] initWithDoubleValue:2 unit:NSUnitInformationStorage.gibibytes];
    CHECK([m measurementByConvertingToUnit:NSUnitInformationStorage.megabytes].doubleValue == 2147.483648);
    CHECK([[m measurementByConvertingToUnit:NSUnitInformationStorage.bytes].description isEqual:@"2.14748e+09 B"], "%s", [m measurementByConvertingToUnit:NSUnitInformationStorage.bytes].description.UTF8String);
    NSMeasurementFormatter *f = [NSMeasurementFormatter new]; f.unitOptions = NSMeasurementFormatterUnitOptionsProvidedUnit; f.numberFormatter.maximumFractionDigits = 0;
    CHECK([[f stringFromMeasurement:m] isEqual:@"2 GiB"], "%s", [f stringFromMeasurement:m].UTF8String);
    f.unitOptions = NSMeasurementFormatterUnitOptionsNaturalScale;
    CHECK([[f stringFromMeasurement:m] isEqual:@"2 GB"], "%s", [f stringFromMeasurement:m].UTF8String);
}
static void arithmetic(void) {
    float a[] = {1, 2, 3, 4}, b[] = {10, 20, 30, 40}, c[4], s;
    vDSP_vsub(a, 1, b, 1, c, 1, 4); CHECK(c[0] == 9 && c[3] == 36);
    vDSP_vdiv(a, 1, b, 1, c, 1, 4); CHECK(c[0] == 10 && c[3] == 10);
    vDSP_dotpr(a, 1, b, 1, &s, 4); CHECK(s == 300);
    vDSP_conv(b, 1, a + 1, -1, c, 1, 3, 2); CHECK(c[0] == 40 && c[2] == 100, "%g %g", c[0], c[2]);
    uint8_t px[2 * 2 * 4] = {255, 10, 0, 0, 255, 20, 0, 0, 255, 30, 0, 0, 255, 40, 0, 0}, one[4], gray[4]; int16_t red[4] = {0, 256, 0, 0};
    vImage_Buffer in = {px, 2, 2, 8}, out = {one, 1, 1, 4}, plane = {gray, 2, 2, 2};
    CHECK(vImageScale_ARGB8888(&in, &out, NULL, 0) == 0 && one[0] == 255 && one[1] == 25);
    CHECK(vImageMatrixMultiply_ARGB8888ToPlanar8(&in, &plane, red, 256, NULL, 0, 0) == 0 && gray[0] == 10 && gray[3] == 40);
    uint8_t text[8]; static const uint8_t lzvn[] = {0xe5, 'h', 'e', 'l', 'l', 'o', 6, 0, 0, 0, 0, 0, 0, 0};
    CHECK(mw_lzfse_decode(text, sizeof text, lzvn, sizeof lzvn) == 5 && !memcmp(text, "hello", 5));
}
int main(void) {
    @autoreleasepool {
        calendars(); units(); arithmetic();
        [NSApplication sharedApplication]; CHECK(NSApp.applicationIconImage != nil);
        /* an error's text from the provider of its domain */
        [NSError setUserInfoValueProviderForDomain:@"test" provider:^id(NSError *e, NSString *k) { return [k isEqual:NSLocalizedDescriptionKey] ? [NSString stringWithFormat:@"number %ld", (long)e.code] : nil; }];
        CHECK([[NSError errorWithDomain:@"test" code:7 userInfo:nil].localizedDescription isEqual:@"number 7"]);
        /* no screen, no Wi-Fi, no filters */
        dispatch_semaphore_t done = dispatch_semaphore_create(0); __block NSError *why = nil; __block id got = nil;
        [NSClassFromString(@"SCShareableContent") getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:YES completionHandler:^(id c, NSError *e) { got = c; why = e; dispatch_semaphore_signal(done); }];
        CHECK(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0 && !got && why.code == -3801 && [why.domain isEqual:SCStreamErrorDomain]);
        CHECK([[NSClassFromString(@"CWWiFiClient") sharedWiFiClient] interface] == nil);
        id blur = [NSClassFromString(@"CIFilter") filterWithName:@"CIGaussianBlur"]; [blur setValue:@4 forKey:@"inputRadius"];
        CHECK([[blur valueForKey:@"inputRadius"] isEqual:@4] && ![blur outputImage]);
        puts("MEDIA OK");
    }
    return 0;
}
