// Core Image: filters and geometry by their numbers, compositing, scaling, blur, a QR code (its modules checked against python-qrcode once), images in AppKit. Prints "COREIMAGE OK".
#import <AppKit/AppKit.h>
#import <CoreImage/CoreImage.h>
#include <stdio.h>
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
static CIContext *ctx;
typedef struct { int r, g, b, a; } P;
static P at(CIImage *i, int x, int y) { uint8_t p[4] = {0}; [ctx render:i toBitmap:p rowBytes:4 bounds:CGRectMake(x, y, 1, 1) format:kCIFormatRGBA8 colorSpace:NULL]; return (P){p[0], p[1], p[2], p[3]}; }
static BOOL is(P p, int r, int g, int b, int a) { BOOL k = abs(p.r - r) < 3 && abs(p.g - g) < 3 && abs(p.b - b) < 3 && abs(p.a - a) < 3; if (!k) printf("  %d %d %d %d\n", p.r, p.g, p.b, p.a); return k; }
int main(int argc, char **argv) {
    @autoreleasepool {
        ctx = [CIContext contextWithOptions:nil]; uint8_t d[4 * 4 * 4]; for (int y = 0; y < 4; y++) for (int x = 0; x < 4; x++) { uint8_t *p = d + (y * 4 + x) * 4; p[0] = (uint8_t)(x * 80); p[1] = (uint8_t)(y * 80); p[2] = 40; p[3] = 255; }   // green grows downwards
        CIImage *i = [CIImage imageWithBitmapData:[NSData dataWithBytes:d length:64] bytesPerRow:16 size:CGSizeMake(4, 4) format:kCIFormatRGBA8 colorSpace:NULL];
        OK(CGRectEqualToRect(i.extent, CGRectMake(0, 0, 4, 4)) && is(at(i, 3, 0), 240, 240, 40, 255) && is(at(i, 1, 3), 80, 0, 40, 255) && is(at(i, 9, 9), 0, 0, 0, 0));
        OK(is(at([i imageByApplyingFilter:@"CIColorInvert"], 3, 3), 15, 255, 215, 255)); OK(is(at([i imageByApplyingFilter:@"CIColorControls" withInputParameters:@{@"inputSaturation": @0}], 3, 3), 54, 54, 54, 255));
        CIImage *red = [CIImage imageWithColor:[CIColor colorWithRed:1 green:0 blue:0]]; OK(is(at([red imageByApplyingFilter:@"CIHueAdjust" withInputParameters:@{@"inputAngle": @(2 * M_PI / 3)}], 5, 5), 0, 255, 0, 255));
        CIImage *half = [[CIImage imageWithColor:[CIColor colorWithRed:0 green:0 blue:1 alpha:.5]] imageByCroppingToRect:CGRectMake(1, 1, 2, 2)]; CIImage *o = [half imageByCompositingOverImage:red];
        OK(is(at(o, 1, 1), 128, 0, 128, 255) && is(at(o, 3, 3), 255, 0, 0, 255) && CGRectEqualToRect(half.extent, CGRectMake(1, 1, 2, 2)));
        CIImage *big = [i imageByApplyingTransform:CGAffineTransformMakeScale(10, 10)]; OK(big.extent.size.width == 40 && is(at(big, 15, 35), 80, 0, 40, 255)); CIImage *small = [i imageByApplyingTransform:CGAffineTransformMakeScale(.5, .5)]; OK(is(at(small, 0, 0), 40, 200, 40, 255));
        CIImage *turned = [i imageByApplyingOrientation:6]; OK(is(at(turned, 3, 3), 0, 0, 40, 255) && is(at(turned, 3, 0), 240, 0, 40, 255));   // the first column to the top
        CIImage *dot = [[CIImage imageWithColor:CIColor.whiteColor] imageByCroppingToRect:CGRectMake(20, 20, 10, 10)], *b = [dot imageByApplyingGaussianBlurWithSigma:4]; double sum = 0; CGImageRef g = [ctx createCGImage:b fromRect:CGRectMake(0, 0, 50, 50)]; OK(g && CGImageGetWidth(g) == 50); CGImageRelease(g);
        for (int y = 0; y < 50; y++) for (int x = 0; x < 50; x++) sum += at(b, x, y).a; OK(fabs(sum / 255 - 100) < 4 && at(b, 24, 24).a == at(b, 25, 25).a && at(b, 25, 25).a < 220 && at(b, 17, 25).a > 20);
        CIFilter *f = [CIFilter filterWithName:@"CIAreaAverage" keysAndValues:@"inputImage", i, @"inputExtent", [CIVector vectorWithCGRect:i.extent], nil]; OK(is(at(f.outputImage, 0, 0), 120, 120, 40, 255));
        f = [CIFilter filterWithName:@"CIMaskToAlpha"]; [f setValue:i forKey:kCIInputImageKey]; OK(at(f.outputImage, 0, 3).a < 6 && at(f.outputImage, 3, 0).a > 200);
        CIFilter *q = [CIFilter filterWithName:@"CIQRCodeGenerator"]; [q setValue:[@"https://github.com/inigo99/scion" dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"]; [q setValue:@"M" forKey:@"inputCorrectionLevel"];
        CIImage *c = q.outputImage; int n = (int)c.extent.size.width; unsigned h = 2166136261u; for (int y = 0; y < n; y++) for (int x = 0; x < n; x++) h = (h ^ (at(c, x, y).r > 128)) * 16777619u; if (n != 31 || h != 0xc2e6a8b4u) { bad++; printf("qr %d %#x\n", n, h); }
        NSCIImageRep *rep = [NSCIImageRep imageRepWithCIImage:big]; NSImage *im = [[NSImage alloc] initWithSize:rep.size]; [im addRepresentation:rep]; NSBitmapImageRep *r = [NSBitmapImageRep imageRepWithData:im.TIFFRepresentation]; NSColor *k = [r colorAtX:35 y:35]; OK(r.pixelsWide >= 40 && fabs(k.redComponent - 240 / 255.) < .03 && fabs(k.greenComponent - 240 / 255.) < .03);
        if (argc > 1) for (int v = 1; v < argc; v++) { NSData *m = [@(argv[v]) dataUsingEncoding:NSUTF8StringEncoding]; for (NSString *l in @[@"L", @"M", @"Q", @"H"]) { [q setValue:m forKey:@"inputMessage"]; [q setValue:l forKey:@"inputCorrectionLevel"]; CIImage *z = [q.outputImage imageByApplyingTransform:CGAffineTransformMakeScale(6, 6)]; if (z) [[ctx PNGRepresentationOfImage:z format:kCIFormatRGBA8 colorSpace:CGColorSpaceCreateDeviceRGB() options:@{}] writeToFile:[NSString stringWithFormat:@"/tmp/qr_%d%@.png", v, l] atomically:YES]; } }
    }
    printf(bad ? "COREIMAGE FAILED %d\n" : "COREIMAGE OK\n", bad); return bad;
}
