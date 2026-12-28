// vectors.m: images kept as drawings: a PDF (paths, holes, clips, a gradient, a form, an image with its mask, compressed streams, objects in a stream) and an SVG,
// a template tinted from one, and files that are damaged.
#import <AppKit/AppKit.h>
#include <dlfcn.h>
typedef struct CGPDFDocument *CGPDFDocumentRef; typedef struct CGPDFPage *CGPDFPageRef;
extern CGPDFDocumentRef CGPDFDocumentCreateWithProvider(CGDataProviderRef); extern size_t CGPDFDocumentGetNumberOfPages(CGPDFDocumentRef); extern CGPDFPageRef CGPDFDocumentGetPage(CGPDFDocumentRef, size_t); extern CGRect CGPDFPageGetBoxRect(CGPDFPageRef, int); extern void CGPDFDocumentRelease(CGPDFDocumentRef), CGContextDrawPDFPage(CGContextRef, CGPDFPageRef);
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
static NSData *text(NSString *s) { return [s dataUsingEncoding:NSUTF8StringEncoding]; }
static NSString *obj(int n, NSString *d, NSString *s) { return s ? [NSString stringWithFormat:@"%d 0 obj\n<<%@/Length %lu>>\nstream\n%@\nendstream\nendobj\n", n, d, (unsigned long)s.length, s] : [NSString stringWithFormat:@"%d 0 obj\n<<%@>>\nendobj\n", n, d]; }
static NSBitmapImageRep *drawn(NSImage *i, NSSize s) {
    NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)s.width pixelsHigh:(NSInteger)s.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:32];
    [NSGraphicsContext saveGraphicsState]; NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:r]; [i drawInRect:NSMakeRect(0, 0, s.width, s.height)]; [NSGraphicsContext restoreGraphicsState]; return r;
}
static BOOL is(NSBitmapImageRep *r, int x, int y, int red, int green, int blue, int alpha) {   // y from the top
    const uint8_t *p = r.bitmapData + y * r.bytesPerRow + x * 4; int d = abs(p[0] - red) + abs(p[1] - green) + abs(p[2] - blue) + abs(p[3] - alpha); if (d > 12) printf("  at %d,%d: %d %d %d %d\n", x, y, p[0], p[1], p[2], p[3]); return d <= 12;
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *page = @"q 1 0 0 rg 10 10 40 40 re 20 40 20 -20 re f Q "                 // a red square with a hole
                          "q 0 0 1 RG 4 w 60 12 m 90 12 l S Q "                              // a blue line
                          "q 10 60 30 30 re W n /Sh1 sh Q "                                  // a gradient in a clip, from green to blue
                          "q 1 0 0 1 60 60 cm /Fm1 Do Q "                                    // a form, half transparent
                          "q 8 0 0 8 80 30 cm /Im1 Do Q 0 0 0 1 k 95 95 5 5 re f";
        NSString *res = @"/Resources<</Shading<</Sh1 7 0 R>>/XObject<</Fm1 8 0 R/Im1 9 0 R>>>>", *head = @"%PDF-1.4\n", *tail = @"trailer\n<</Root 1 0 R>>\n%%EOF\n";
        NSString *rest = [NSString stringWithFormat:@"%@%@%@%@", obj(7, @"/ShadingType 2/ColorSpace/DeviceRGB/Coords[10 0 40 0]/Function<</FunctionType 2/Domain[0 1]/C0[0 1 0]/C1[0 0 1]/N 1>>/Extend[true true]", nil), obj(8, @"/Type/XObject/Subtype/Form/BBox[0 0 20 20]/Resources<</ExtGState<</G <</ca 0.5>>>>>>", @"/G gs 0 1 0 rg 0 0 30 30 re f"),
            obj(9, @"/Type/XObject/Subtype/Image/Width 2/Height 2/BitsPerComponent 8/ColorSpace[/Indexed/DeviceRGB 1 <FF00FF00FFFF>]/SMask 10 0 R/Filter/None", @"\x01\x01\x01\x01"), obj(10, @"/Subtype/Image/Width 2/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray", @"~\x01")];
        rest = [rest stringByReplacingOccurrencesOfString:@"/Filter/None" withString:@""];
        NSString *pages = [NSString stringWithFormat:@"%@%@%@", obj(1, @"/Type/Catalog/Pages 2 0 R", nil), obj(2, @"/Type/Pages/Count 1/Kids[3 0 R]/MediaBox[0 0 100 100]", nil), obj(3, [@"/Type/Page/Parent 2 0 R/Contents 4 0 R" stringByAppendingString:res], nil)];
        NSData *pdf = text([NSString stringWithFormat:@"%@%@%@%@%@", head, pages, obj(4, @"", page), rest, tail]);
        // the same with the page compressed, and the catalog and the pages in a stream of objects
        unsigned long n = 4096; int (*compress)(void *, unsigned long *, const void *, unsigned long) = dlsym(dlopen("/usr/lib/libz.1.dylib", RTLD_NOW), "compress"); NSMutableData *z = [NSMutableData dataWithLength:n]; OK(compress(z.mutableBytes, &n, text(page).bytes, page.length) == 0); z.length = n;
        NSString *o1 = @"<</Type/Catalog/Pages 2 0 R>>", *o2 = @"<</Type/Pages/Count 1/Kids[3 0 R]/MediaBox[0 0 100 100]>>", *idx = [NSString stringWithFormat:@"1 0 2 %lu ", (unsigned long)o1.length + 1], *os = [NSString stringWithFormat:@"%@%@ %@", idx, o1, o2];
        NSMutableData *packed = [text([NSString stringWithFormat:@"%@%@%@4 0 obj\n<</Filter/FlateDecode/Length %lu>>\nstream\r\n", head, obj(3, [@"/Type/Page/Parent 2 0 R/Contents 4 0 R" stringByAppendingString:res], nil), obj(5, [NSString stringWithFormat:@"/Type/ObjStm/N 2/First %lu", (unsigned long)idx.length], os), (unsigned long)n]) mutableCopy];
        [packed appendData:z]; [packed appendData:text([NSString stringWithFormat:@"\r\nendstream\nendobj\n%@%@", rest, tail])];
        for (NSData *d in @[pdf, packed]) {
            NSImage *i = [[NSImage alloc] initWithData:d]; OK(i && NSEqualSizes(i.size, NSMakeSize(100, 100))); NSBitmapImageRep *r = drawn(i, NSMakeSize(200, 200));
            OK(is(r, 30, 110, 255, 0, 0, 255) && is(r, 60, 140, 0, 0, 0, 0) && is(r, 150, 176, 0, 0, 255, 255) && is(r, 150, 180, 0, 0, 0, 0));
            OK(is(r, 22, 50, 0, 251, 4, 255) && is(r, 78, 50, 0, 8, 247, 255) && is(r, 90, 50, 0, 0, 0, 0)); OK(is(r, 140, 60, 0, 128, 0, 128) && is(r, 170, 60, 0, 0, 0, 0));
            OK(is(r, 163, 130, 0, 126, 126, 126) && is(r, 173, 130, 0, 1, 1, 1) && is(r, 195, 5, 0, 0, 0, 255));
        }
        {
            NSImage *i = [[NSImage alloc] initWithData:pdf]; i.template = YES; NSBitmapImageRep *r = drawn(i, NSMakeSize(100, 100)); const uint8_t *p = r.bitmapData + 55 * r.bytesPerRow + 15 * 4; OK(p[3] > 200 && abs(p[0] - p[1]) < 8 && p[1] == p[2]);   // in the color of the text (dark or light), not red
        }
        CGPDFDocumentRef doc = CGPDFDocumentCreateWithProvider(CGDataProviderCreateWithCFData((__bridge CFDataRef)pdf)); OK(CGPDFDocumentGetNumberOfPages(doc) == 1 && CGPDFDocumentGetPage(doc, 2) == NULL && CGRectEqualToRect(CGPDFPageGetBoxRect(CGPDFDocumentGetPage(doc, 1), 1), CGRectMake(0, 0, 100, 100))); CGPDFDocumentRelease(doc);
        for (NSUInteger k = 0; k < packed.length; k += 7) { drawn([[NSImage alloc] initWithData:[packed subdataWithRange:NSMakeRange(0, k)]], NSMakeSize(20, 20)); NSMutableData *m = [packed mutableCopy]; ((uint8_t *)m.mutableBytes)[k] ^= 0x15; drawn([[NSImage alloc] initWithData:m], NSMakeSize(20, 20)); }
        NSString *svg = @"<?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"50\" height=\"50\" viewBox=\"0 0 100 100\"><style>.a{fill:#f00}</style><defs><linearGradient id=\"g\" x1=\"0\" x2=\"1\"><stop offset=\"0%\" stop-color=\"lime\"/><stop offset=\"1\" style=\"stop-color:rgb(0,0,255)\"/></linearGradient><circle id=\"c\" r=\"10\"/></defs>"
            "<path class=\"a\" fill-rule=\"evenodd\" d=\"M10 10h40v40H10zm10 10h20v20h-20z\"/><rect x=\"60\" y=\"10\" width=\"30\" height=\"30\" fill=\"url(#g)\"/><g transform=\"translate(75 75)\" fill=\"blue\" opacity=\".5\"><use xlink:href=\"#c\" x=\"0\" y=\"0\"/></g><path d=\"M10 75a15 15 0 1130 0\" fill=\"none\" stroke=\"#080\" stroke-width=\"4\"/></svg>";
        NSImage *s = [[NSImage alloc] initWithData:text(svg)]; OK(s && NSEqualSizes(s.size, NSMakeSize(50, 50))); NSBitmapImageRep *r = drawn(s, NSMakeSize(100, 100));
        OK(is(r, 15, 15, 255, 0, 0, 255) && is(r, 30, 30, 0, 0, 0, 0)); OK(is(r, 61, 25, 0, 242, 13, 255) && is(r, 88, 25, 0, 13, 242, 255)); OK(is(r, 75, 75, 0, 0, 128, 128)); OK(is(r, 25, 60, 0, 136, 0, 255) && is(r, 25, 90, 0, 0, 0, 0) && is(r, 25, 70, 0, 0, 0, 0));
        for (NSUInteger k = 0; k < svg.length; k += 5) drawn([[NSImage alloc] initWithData:text([svg substringToIndex:k])], NSMakeSize(20, 20));
        OK([[NSImage alloc] initWithData:text(@"neither")] == nil);
    }
    printf(bad ? "VECTORS FAILED %d\n" : "VECTORS OK\n", bad); return bad;
}
