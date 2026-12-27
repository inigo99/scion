/* gif.m: an animated GIF written and read back with ImageIO: every frame, its time, how often it plays, clear pixels, more than 255 colors -> GIF OK
   "gif FILE": also what ImageIO reads of a file ("FRAMES n") and leaves the written one at gif_test.gif for another program */
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
static int bad;
#define CHECK(c) do { if (!(c)) { bad++; printf("line %d: %s\n", __LINE__, #c); } } while (0)
enum { W = 150, H = 90 };
static void pixel(int f, int x, int y, uint8_t *p) {   /* frame 0: two colors; 1: a hole; 2: some 13000 colors; 3: noise that fills the code table */
    p[3] = 255;
    if (f == 0) { p[0] = x < W / 2 ? 255 : 10; p[1] = 20; p[2] = y < H / 2 ? 0 : 200; }
    else if (f == 1) { p[0] = p[1] = p[2] = 0; p[3] = 0; if (x > 40) { p[1] = 180; p[3] = 255; } }
    else if (f == 2) { p[0] = (uint8_t)(x * 255 / W); p[1] = (uint8_t)(y * 255 / H); p[2] = (uint8_t)(x + y); }
    else { static uint32_t r = 1; r = r * 1103515245u + 12345; p[0] = p[1] = p[2] = (uint8_t)((r >> 16) % 200); }
}
int main(int argc, char **argv) { @autoreleasepool {
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); NSMutableData *out = [NSMutableData data]; static uint8_t px[4][W * H * 4];
    CGImageDestinationRef d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, CFSTR("com.compuserve.gif"), 4, NULL); id G = (__bridge id)kCGImagePropertyGIFDictionary;
    CGImageDestinationSetProperties(d, (__bridge CFDictionaryRef)@{G: @{(__bridge id)kCGImagePropertyGIFLoopCount: @0}});
    for (int f = 0; f < 4; f++) {
        for (int i = 0; i < W * H; i++) pixel(f, i % W, i / W, px[f] + 4 * i);
        CGContextRef c = CGBitmapContextCreate(px[f], W, H, 8, W * 4, cs, kCGImageAlphaPremultipliedLast); CGImageRef m = CGBitmapContextCreateImage(c);
        CGImageDestinationAddImage(d, m, (__bridge CFDictionaryRef)@{G: @{(__bridge id)kCGImagePropertyGIFDelayTime: @(0.1 * (f + 1))}}); CGImageRelease(m); CGContextRelease(c);
    }
    CHECK(CGImageDestinationFinalize(d)); CFRelease(d);
    CGImageSourceRef s = CGImageSourceCreateWithData((__bridge CFDataRef)out, NULL);
    CHECK(CGImageSourceGetCount(s) == 4); CHECK([((__bridge_transfer NSDictionary *)CGImageSourceCopyProperties(s, NULL))[G][@"LoopCount"] isEqual:@0]);
    for (int k = 0; k < 5; k++) { int f = k % 4;   /* and the first one again */
        CGImageRef m = CGImageSourceCreateImageAtIndex(s, (size_t)f, NULL); CHECK(m && CGImageGetWidth(m) == W && CGImageGetHeight(m) == H); if (!m) continue;
        NSDictionary *p = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(s, (size_t)f, NULL); CHECK(fabs([p[G][@"DelayTime"] doubleValue] - 0.1 * (f + 1)) < 0.001);
        NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithCGImage:m]; int worst = 0, far = 0; CGImageRelease(m);
        for (int i = 0; i < W * H; i++) { const uint8_t *a = r.bitmapData + i / W * r.bytesPerRow + i % W * 4, *b = px[f] + 4 * i; int e = abs(a[3] - b[3]); if (b[3]) for (int c = 0; c < 3; c++) e = MAX(e, abs(a[c] - b[c])); worst = MAX(worst, e); far += e > 24; }
        if (f == 2 ? far > W * H / 50 : worst) { bad++; printf("frame %d: off by %d, %d pixels far\n", f, worst, far); }
    }
    CHECK(!CGImageSourceCreateImageAtIndex(s, 4, NULL));
    for (NSUInteger n = 0; n < out.length; n += 97) { CGImageSourceRef t = CGImageSourceCreateWithData((__bridge CFDataRef)[out subdataWithRange:NSMakeRange(0, n)], NULL); for (size_t i = 0; i < CGImageSourceGetCount(t); i++) CGImageRelease(CGImageSourceCreateImageAtIndex(t, i, NULL)); if (t) CFRelease(t); }   /* cut short */
    if (argc > 1) { [out writeToFile:@"gif_test.gif" atomically:NO]; s = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:@(argv[1])], NULL); printf("FRAMES %zu\n", CGImageSourceGetCount(s));
        for (size_t i = 0; i < CGImageSourceGetCount(s); i++) { CGImageRef m = CGImageSourceCreateImageAtIndex(s, i, NULL); [[[[NSBitmapImageRep alloc] initWithCGImage:m] representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[NSString stringWithFormat:@"gif_f%zu.png", i] atomically:NO]; } }
    puts(bad ? "GIF FAIL" : "GIF OK");
} return bad != 0; }
