/* The C side of older editors: characters' properties, text converters, regions, the pasteboard by items, Apple events by pieces. */
#import <AppKit/AppKit.h>
typedef uint32_t u32; typedef unsigned long ul;
#pragma pack(push, 2)
typedef struct { u32 type; void *h; } AEDesc;
#pragma pack(pop)
extern int UCGetCharProperty(const UniChar *, ul, int, u32 *); extern int UCCompareTextDefault(u32, const UniChar *, ul, const UniChar *, ul, Boolean *, int *);
extern int TECCreateConverter(void **, u32, u32), TECConvertText(void *, const void *, ul, ul *, void *, ul, ul *), TECDisposeConverter(void *); extern u32 CreateTextEncoding(u32, u32, u32);
extern CFTypeRef HIShapeCreateWithRect(const CGRect *), HIShapeCreateMutableWithRect(const CGRect *), HIShapeCreateDifference(CFTypeRef, CFTypeRef), HIShapeCreateXor(CFTypeRef, CFTypeRef);
extern int HIShapeUnionWithRect(CFTypeRef, const CGRect *), HIShapeInset(CFTypeRef, CGFloat, CGFloat), HIShapeEnumerate(CFTypeRef, u32, int (*)(int, CFTypeRef, const CGRect *, void *), void *); extern Boolean HIShapeIsRectangular(CFTypeRef), HIShapeContainsPoint(CFTypeRef, const CGPoint *); extern CGRect *HIShapeGetBounds(CFTypeRef, CGRect *);
extern int PasteboardCreate(CFStringRef, CFTypeRef *), PasteboardClear(CFTypeRef), PasteboardPutItemFlavor(CFTypeRef, void *, CFStringRef, CFDataRef, u32), PasteboardGetItemCount(CFTypeRef, ul *), PasteboardGetItemIdentifier(CFTypeRef, CFIndex, void **), PasteboardCopyItemFlavorData(CFTypeRef, void *, CFStringRef, CFDataRef *); extern u32 PasteboardSynchronize(CFTypeRef);
extern void *AEStreamOpen(void); extern int AEStreamOpenRecord(void *, u32), AEStreamWriteKeyDesc(void *, u32, u32, const void *, long), AEStreamWriteKey(void *, u32), AEStreamOpenList(void *), AEStreamWriteDesc(void *, u32, const void *, long), AEStreamCloseList(void *), AEStreamCloseRecord(void *), AEStreamClose(void *, AEDesc *);
extern int AEBuildDesc(AEDesc *, void *, const char *, ...), CreateObjSpecifier(u32, AEDesc *, u32, AEDesc *, Boolean, AEDesc *); extern short AEGetParamPtr(const AEDesc *, u32, u32, u32 *, void *, long, long *), AEGetParamDesc(const AEDesc *, u32, u32, AEDesc *), AECountItems(const AEDesc *, long *);
extern short AEInstallObjectAccessor(u32, u32, void *, void *, Boolean), AEResolve(const AEDesc *, short, AEDesc *), AECreateDesc(u32, const void *, long, AEDesc *);
static int bad;
#define CHECK(c) do { if (!(c)) { printf("line %d: %s\n", __LINE__, #c); bad = 1; } } while (0)
static u32 prop(UniChar c, int what) { u32 v = 99; return UCGetCharProperty(&c, 1, what, &v) ? 98 : v; }
static int area(int m, CFTypeRef s, const CGRect *r, void *ref) { if (m == 2) *(double *)ref += r->size.width * r->size.height; return 0; }
static double size_of(CFTypeRef s) { double a = 0; HIShapeEnumerate(s, 0, area, &a); return a; }
static short document(u32 want, const AEDesc *in, u32 inType, u32 form, const AEDesc *data, AEDesc *token, void *ref) { return AECreateDesc('tokn', &want, 4, token); }
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    CHECK(prop('A', 1) == 14 && prop('a', 1) == 15 && prop('_', 1) == 20 && prop('7', 1) == 8 && prop(' ', 1) == 11 && prop('+', 1) == 28 && prop(0x4E2D, 1) == 18);
    CHECK(prop(0x301, 2) == 230 && prop('A', 3) == 1 && prop(0x5D0, 3) == 2 && prop(0x627, 3) == 12 && prop('7', 4) == 7 && prop('A', 4) == 98);
    Boolean same = 0; int order = 9; UCCompareTextDefault(8, u"HOLA", 4, u"hola", 4, &same, &order); CHECK(same && !order); UCCompareTextDefault(0, u"a", 1, u"b", 1, &same, &order); CHECK(!same && order == -1);

    /* a character that the end of the input cuts stays for the next call; one with no room too; one that the other encoding lacks stops */
    void *c; ul used, made; char out[16]; CHECK(CreateTextEncoding(0x100, 0, 2) == kCFStringEncodingUTF8 && !TECCreateConverter(&c, kCFStringEncodingUTF8, 0x201));
    CHECK(TECConvertText(c, "ma\xC3\xB1\xC3", 5, &used, out, 16, &made) == -8753 && used == 4 && made == 3 && !memcmp(out, "ma\xF1", 3));
    CHECK(TECConvertText(c, "ma\xC3\xB1o", 5, &used, out, 3, &made) == -8785 && used == 4 && made == 3); CHECK(TECConvertText(c, "a\xE4\xB8\xAD", 4, &used, out, 16, &made) == -8754 && used == 1 && made == 1);
    CHECK(TECConvertText(c, "ab\xFFz", 4, &used, out, 16, &made) == -8739 && used == 2 && made == 2); TECDisposeConverter(c);

    /* the same in Foundation: what is not UTF-8 is nobody's guess, and older encodings are read and written */
    NSData *latin = [NSData dataWithBytes:"a\xF1o" length:3]; CHECK(![[NSString alloc] initWithData:latin encoding:NSUTF8StringEncoding] && [[[NSString alloc] initWithData:latin encoding:NSISOLatin1StringEncoding] isEqual:@"a\u00F1o"]);
    CHECK([[@"\u20AC" dataUsingEncoding:NSWindowsCP1252StringEncoding] isEqual:[NSData dataWithBytes:"\x80" length:1]] && [[@"\u00F1" dataUsingEncoding:NSMacOSRomanStringEncoding] isEqual:[NSData dataWithBytes:"\x96" length:1]] && ![@"\u4E2D" dataUsingEncoding:NSWindowsCP1252StringEncoding]);
    CHECK([[@"\u4E2D" dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:YES] isEqual:[@"?" dataUsingEncoding:4]]); NSData *sjis = [@"\u65E5\u672C" dataUsingEncoding:NSShiftJISStringEncoding]; CHECK(sjis.length == 4 && [[[NSString alloc] initWithData:sjis encoding:NSShiftJISStringEncoding] isEqual:@"\u65E5\u672C"]);

    CGRect a = {{0, 0}, {10, 10}}, b = {{5, 5}, {10, 10}}, box; CFTypeRef A = HIShapeCreateWithRect(&a), B = HIShapeCreateWithRect(&b), M = HIShapeCreateMutableWithRect(&a);
    CHECK(size_of(HIShapeCreateDifference(A, B)) == 75 && size_of(HIShapeCreateXor(A, B)) == 150); HIShapeUnionWithRect(M, &b); CHECK(size_of(M) == 175 && !HIShapeIsRectangular(M));
    CGPoint in = {12, 12}, no = {12, 2}; CHECK(HIShapeContainsPoint(M, &in) && !HIShapeContainsPoint(M, &no) && CGRectEqualToRect(*HIShapeGetBounds(M, &box), CGRectMake(0, 0, 15, 15)));
    CGRect right = {{10, 0}, {5, 10}}; CFTypeRef R = HIShapeCreateMutableWithRect(&a); HIShapeUnionWithRect(R, &right); CHECK(HIShapeIsRectangular(R)); HIShapeInset(R, 1, 2); CHECK(CGRectEqualToRect(*HIShapeGetBounds(R, &box), CGRectMake(1, 2, 13, 6)));

    CFTypeRef p, q; ul n = 0; void *item = NULL; CFDataRef d = NULL; PasteboardCreate(CFSTR("scion.test"), &p); PasteboardClear(p); CHECK(!PasteboardPutItemFlavor(p, (void *)77, CFSTR("public.utf8-plain-text"), (__bridge CFDataRef)[@"hola" dataUsingEncoding:4], 0) && PasteboardSynchronize(p) == 2);
    PasteboardCreate(CFSTR("scion.test"), &q); PasteboardGetItemCount(q, &n); CHECK(n == 1 && !PasteboardGetItemIdentifier(q, 1, &item) && !PasteboardCopyItemFlavorData(q, item, CFSTR("public.utf8-plain-text"), &d) && ((__bridge NSData *)d).length == 4);

    AEDesc e, l, o, k, t; int one = 1, v = 0; long count = 0; void *s = AEStreamOpen(); AEStreamOpenRecord(s, 'reco'); AEStreamWriteKeyDesc(s, 'uno ', 'long', &one, 4); AEStreamWriteKey(s, 'list'); AEStreamOpenList(s); AEStreamWriteDesc(s, 'long', &one, 4); AEStreamWriteDesc(s, 'long', &one, 4); AEStreamCloseList(s); AEStreamCloseRecord(s);
    CHECK(!AEStreamClose(s, &e) && e.type == 'reco' && !AEGetParamPtr(&e, 'uno ', 'long', NULL, &v, 4, NULL) && v == 1 && !AEGetParamDesc(&e, 'list', 'list', &l) && !AECountItems(&l, &count) && count == 2);
    CHECK(!AEBuildDesc(&o, NULL, "obj {want:type('docu'), from:'null'(), form:indx, seld:long(@), more:[1, -2, TEXT(@)]}", 7, "hi") && o.type == 'obj '); v = 0; CHECK(!AEGetParamPtr(&o, 'seld', 'long', NULL, &v, 4, NULL) && v == 7); CHECK(!AEGetParamDesc(&o, 'more', 'list', &l) && !AECountItems(&l, &count) && count == 3);
    CHECK(AEBuildDesc(&k, NULL, "{a:1") != 0); AEInstallObjectAccessor('docu', 'null', (void *)document, NULL, false); CHECK(!AEResolve(&o, 0, &t) && t.type == 'tokn');
    puts(bad ? "CARBON FAIL" : "CARBON OK"); return bad != 0;
} }
