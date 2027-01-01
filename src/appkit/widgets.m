/* widgets.m — the rest of AppKit: colors, fonts, appearance, pasteboard, alerts, panels, controllers, Auto Layout objects
 * and the controls (drawn and interactive). Stack and grid views lay out their subviews; constraints are solved in layout.m. */
#import "internal.h"
#include <string.h>
#include <stdlib.h>

/* ======================================================================= NSColorSpace, NSColor */
@implementation NSColorSpace
#define CS(name) + (NSColorSpace *)name { static NSColorSpace *s; if (!s) s = [[NSColorSpace alloc] init]; return s; }
CS(sRGBColorSpace) CS(genericRGBColorSpace) CS(deviceRGBColorSpace) CS(displayP3ColorSpace) CS(extendedSRGBColorSpace)
CS(deviceGrayColorSpace) CS(genericGamma22GrayColorSpace) CS(deviceCMYKColorSpace) CS(genericCMYKColorSpace) CS(adobeRGB1998ColorSpace)
#undef CS
- (CGColorSpaceRef)CGColorSpace { return CGColorSpaceCreateWithName(kCGColorSpaceSRGB); }
- (NSString *)localizedName { return @"sRGB IEC61966-2.1"; }
@end

/* a color of the system's, or of an asset catalog, has a light and a dark variant: the appearance being drawn picks (K) */
@interface NSColor () { @public CGFloat _c[4], _d[4]; BOOL _dyn; NSColor *(^_provider)(NSAppearance *); CGColorRef _cg, _cgd; } @end
BOOL mw_dark(void) { return [[NSAppearance currentAppearance].name rangeOfString:@"Dark"].location != NSNotFound; }
static NSColor *of_provider(NSColor *c) { return c->_provider([NSAppearance currentAppearance]); }
static const CGFloat *K(NSColor *c) { while (c->_provider) c = of_provider(c); return c->_dyn && mw_dark() ? c->_d : c->_c; }
NSColor *mw_dynamic_color(const CGFloat *light, const CGFloat *dark) {
    NSColor *c = [[[NSColor alloc] init] autorelease]; memcpy(c->_c, light, sizeof c->_c); memcpy(c->_d, dark, sizeof c->_d); c->_dyn = YES; return c;
}
@implementation NSColor
static NSColor *rgba(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    NSColor *c = [[[NSColor alloc] init] autorelease];
    c->_c[0] = r; c->_c[1] = g; c->_c[2] = b; c->_c[3] = a;
    return c;
}
- (void)dealloc { if (_cg) CGColorRelease(_cg); if (_cgd) CGColorRelease(_cgd); [_provider release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
+ (NSColor *)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { return rgba(r, g, b, a); }
+ (NSColor *)colorWithSRGBRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { return rgba(r, g, b, a); }
+ (NSColor *)colorWithCalibratedRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { return rgba(r, g, b, a); }
+ (NSColor *)colorWithDeviceRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { return rgba(r, g, b, a); }
+ (NSColor *)colorWithDisplayP3Red:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { return rgba(r, g, b, a); }
+ (NSColor *)colorWithWhite:(CGFloat)w alpha:(CGFloat)a { return rgba(w, w, w, a); }
+ (NSColor *)colorWithCalibratedWhite:(CGFloat)w alpha:(CGFloat)a { return rgba(w, w, w, a); }
+ (NSColor *)colorWithDeviceWhite:(CGFloat)w alpha:(CGFloat)a { return rgba(w, w, w, a); }
+ (NSColor *)colorWithGenericGamma22White:(CGFloat)w alpha:(CGFloat)a { return rgba(w, w, w, a); }
+ (NSColor *)colorWithHue:(CGFloat)h saturation:(CGFloat)s brightness:(CGFloat)v alpha:(CGFloat)a {
    h = fmod(h, 1) * 6; int i = (int)h; CGFloat f = h - i, p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f));
    switch (i) { case 0: return rgba(v, t, p, a); case 1: return rgba(q, v, p, a); case 2: return rgba(p, v, t, a);
                 case 3: return rgba(p, q, v, a); case 4: return rgba(t, p, v, a); default: return rgba(v, p, q, a); }
}
+ (NSColor *)colorWithCGColor:(CGColorRef)c {
    const CGFloat *k = CGColorGetComponents(c);
    size_t n = CGColorGetNumberOfComponents(c);
    return n >= 4 ? rgba(k[0], k[1], k[2], k[3]) : n == 2 ? rgba(k[0], k[0], k[0], k[1]) : rgba(0, 0, 0, 1);
}
+ (NSColor *)colorWithName:(NSString *)n dynamicProvider:(NSColor * (^)(NSAppearance *))p { NSColor *c = [[[NSColor alloc] init] autorelease]; c->_provider = [p copy]; return c; }
+ (NSColor *)colorWithPatternImage:(NSImage *)i { return rgba(0.5, 0.5, 0.5, 1); }
#define C(name, r, g, b, a) + (NSColor *)name { return rgba(r, g, b, a); }
C(blackColor, 0, 0, 0, 1) C(whiteColor, 1, 1, 1, 1) C(clearColor, 0, 0, 0, 0) C(redColor, 1, 0, 0, 1) C(greenColor, 0, 1, 0, 1)
C(blueColor, 0, 0, 1, 1) C(yellowColor, 1, 1, 0, 1) C(orangeColor, 1, 0.5, 0, 1) C(purpleColor, 0.5, 0, 0.5, 1) C(brownColor, 0.6, 0.4, 0.2, 1)
C(cyanColor, 0, 1, 1, 1) C(magentaColor, 1, 0, 1, 1) C(grayColor, 0.5, 0.5, 0.5, 1) C(lightGrayColor, 2 / 3., 2 / 3., 2 / 3., 1)
C(darkGrayColor, 1 / 3., 1 / 3., 1 / 3., 1)
/* system colors: light, dark */
#define D(name, ...) + (NSColor *)name { static const CGFloat v[2][4] = {__VA_ARGS__}; return mw_dynamic_color(v[0], v[1]); }
D(systemRedColor, {1, 0.231, 0.188, 1}, {1, 0.271, 0.227, 1})
D(systemGreenColor, {0.157, 0.804, 0.255, 1}, {0.196, 0.843, 0.294, 1})
D(systemBlueColor, {0, 0.478, 1, 1}, {0.039, 0.518, 1, 1})
D(systemOrangeColor, {1, 0.584, 0, 1}, {1, 0.624, 0.039, 1})
D(systemYellowColor, {1, 0.8, 0, 1}, {1, 0.839, 0.039, 1})
D(systemPinkColor, {1, 0.176, 0.333, 1}, {1, 0.216, 0.373, 1})
D(systemPurpleColor, {0.686, 0.322, 0.871, 1}, {0.749, 0.353, 0.949, 1})
D(systemTealColor, {0.349, 0.678, 0.769, 1}, {0.353, 0.784, 0.98, 1})
D(systemIndigoColor, {0.345, 0.337, 0.839, 1}, {0.369, 0.361, 0.902, 1})
D(systemBrownColor, {0.635, 0.518, 0.369, 1}, {0.675, 0.557, 0.408, 1})
D(systemGrayColor, {0.557, 0.557, 0.576, 1}, {0.596, 0.596, 0.616, 1})
D(systemMintColor, {0, 0.78, 0.745, 1}, {0.4, 0.831, 0.812, 1})
D(systemCyanColor, {0.333, 0.745, 0.941, 1}, {0.392, 0.824, 1, 1})
D(labelColor, {0, 0, 0, 0.85}, {1, 1, 1, 0.85})
D(secondaryLabelColor, {0, 0, 0, 0.5}, {1, 1, 1, 0.55})
D(tertiaryLabelColor, {0, 0, 0, 0.26}, {1, 1, 1, 0.25})
D(quaternaryLabelColor, {0, 0, 0, 0.1}, {1, 1, 1, 0.1})
D(textColor, {0, 0, 0, 1}, {1, 1, 1, 1})
D(textBackgroundColor, {1, 1, 1, 1}, {0.118, 0.118, 0.118, 1})
D(windowBackgroundColor, {0.925, 0.925, 0.925, 1}, {0.196, 0.196, 0.196, 1})
D(controlColor, {1, 1, 1, 1}, {1, 1, 1, 0.25})
D(controlBackgroundColor, {1, 1, 1, 1}, {0.118, 0.118, 0.118, 1})
D(controlTextColor, {0, 0, 0, 0.85}, {1, 1, 1, 0.85})
D(disabledControlTextColor, {0, 0, 0, 0.25}, {1, 1, 1, 0.25})
D(controlAccentColor, {0, 0.478, 1, 1}, {0.039, 0.518, 1, 1})
D(selectedControlColor, {0.702, 0.843, 1, 1}, {0, 0.345, 0.816, 1})
D(selectedTextColor, {0, 0, 0, 0.85}, {1, 1, 1, 0.85})
D(selectedTextBackgroundColor, {0.702, 0.843, 1, 1}, {0.247, 0.388, 0.545, 1})
D(separatorColor, {0, 0, 0, 0.1}, {1, 1, 1, 0.1})
D(gridColor, {0.902, 0.902, 0.902, 1}, {0.102, 0.102, 0.102, 1})
D(linkColor, {0, 0.408, 0.855, 1}, {0.255, 0.612, 1, 1})
D(placeholderTextColor, {0, 0, 0, 0.25}, {1, 1, 1, 0.25})
D(underPageBackgroundColor, {0.588, 0.588, 0.588, 0.9}, {0.157, 0.157, 0.157, 1})
D(unemphasizedSelectedContentBackgroundColor, {0.863, 0.863, 0.863, 1}, {0.275, 0.275, 0.275, 1})
D(selectedContentBackgroundColor, {0, 0.388, 0.882, 1}, {0, 0.345, 0.816, 1})
D(keyboardFocusIndicatorColor, {0, 0.404, 0.957, 0.5}, {0.102, 0.663, 1, 0.5})
D(headerTextColor, {0, 0, 0, 0.85}, {1, 1, 1, 1})
D(shadowColor, {0, 0, 0, 1}, {0, 0, 0, 1})
D(highlightColor, {1, 1, 1, 1}, {0.706, 0.706, 0.706, 1})
D(windowFrameTextColor, {0, 0, 0, 0.85}, {1, 1, 1, 0.85})
D(alternateSelectedControlTextColor, {1, 1, 1, 1}, {1, 1, 1, 1})
D(selectedMenuItemTextColor, {1, 1, 1, 1}, {1, 1, 1, 1})
D(findHighlightColor, {1, 1, 0, 1}, {1, 1, 0, 1})
D(headerColor, {0, 0, 0, 0.5}, {1, 1, 1, 0.55})   /* the titles of a source list's groups are in it */
D(quinaryLabelColor, {0, 0, 0, 0.05}, {1, 1, 1, 0.05})
D(quinarySystemFillColor, {0, 0, 0, 0.03}, {1, 1, 1, 0.03})
D(unemphasizedSelectedTextColor, {0, 0, 0, 1}, {1, 1, 1, 1})
D(selectedControlTextColor, {0, 0, 0, 0.85}, {1, 1, 1, 0.85})
D(scrubberTexturedBackgroundColor, {1, 1, 1, 1}, {1, 1, 1, 0.15})
D(controlHighlightColor, {0.886, 0.886, 0.886, 1}, {0.4, 0.4, 0.4, 1})
D(controlLightHighlightColor, {1, 1, 1, 1}, {0.5, 0.5, 0.5, 1})
D(controlShadowColor, {0.608, 0.608, 0.608, 1}, {0.2, 0.2, 0.2, 1})
D(controlDarkShadowColor, {0.4, 0.4, 0.4, 1}, {0, 0, 0, 1})
D(scrollBarColor, {0.667, 0.667, 0.667, 1}, {0.3, 0.3, 0.3, 1})
D(knobColor, {0.75, 0.75, 0.75, 1}, {0.45, 0.45, 0.45, 1})
D(selectedKnobColor, {0.55, 0.55, 0.55, 1}, {0.6, 0.6, 0.6, 1})
D(windowFrameColor, {0.667, 0.667, 0.667, 1}, {0.667, 0.667, 0.667, 1})
D(selectedMenuItemColor, {0, 0.388, 0.882, 1}, {0, 0.345, 0.816, 1})
#undef D
#undef C
- (CGFloat)redComponent { return K(self)[0]; }
- (CGFloat)greenComponent { return K(self)[1]; }
- (CGFloat)blueComponent { return K(self)[2]; }
- (CGFloat)alphaComponent { return K(self)[3]; }
- (CGFloat)whiteComponent { return (K(self)[0] + K(self)[1] + K(self)[2]) / 3; }
- (void)getHue:(CGFloat *)h saturation:(CGFloat *)s brightness:(CGFloat *)b alpha:(CGFloat *)a {
    CGFloat mx = fmax(K(self)[0], fmax(K(self)[1], K(self)[2])), mn = fmin(K(self)[0], fmin(K(self)[1], K(self)[2])), d = mx - mn, hh = 0;
    if (d > 0) hh = mx == K(self)[0] ? fmod((K(self)[1] - K(self)[2]) / d, 6) : mx == K(self)[1] ? (K(self)[2] - K(self)[0]) / d + 2 : (K(self)[0] - K(self)[1]) / d + 4;
    if (h) *h = hh < 0 ? hh / 6 + 1 : hh / 6;
    if (s) *s = mx > 0 ? d / mx : 0;
    if (b) *b = mx;
    if (a) *a = K(self)[3];
}
- (CGFloat)hueComponent { CGFloat h; [self getHue:&h saturation:0 brightness:0 alpha:0]; return h; }
- (CGFloat)saturationComponent { CGFloat s; [self getHue:0 saturation:&s brightness:0 alpha:0]; return s; }
- (CGFloat)brightnessComponent { CGFloat b; [self getHue:0 saturation:0 brightness:&b alpha:0]; return b; }
- (CGColorRef)CGColor {
    if (_provider) return of_provider(self).CGColor;
    CGColorRef *g = _dyn && mw_dark() ? &_cgd : &_cg; const CGFloat *k = K(self);
    if (!*g) *g = CGColorCreateSRGB(k[0], k[1], k[2], k[3]);
    return *g;
}
- (NSColorSpace *)colorSpace { return [NSColorSpace sRGBColorSpace]; }
- (NSInteger)numberOfComponents { return 4; }
- (void)getRed:(CGFloat *)r green:(CGFloat *)g blue:(CGFloat *)b alpha:(CGFloat *)a { if (r) *r = K(self)[0]; if (g) *g = K(self)[1]; if (b) *b = K(self)[2]; if (a) *a = K(self)[3]; }
- (void)getComponents:(CGFloat *)c { memcpy(c, K(self), sizeof _c); }
- (NSColor *)colorWithAlphaComponent:(CGFloat)a {
    if (_provider) { NSColor *(^p)(NSAppearance *) = _provider; return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *x) { return [p(x) colorWithAlphaComponent:a]; }]; }
    if (!_dyn) return rgba(_c[0], _c[1], _c[2], a);
    NSColor *c = mw_dynamic_color(_c, _d); c->_c[3] = c->_d[3] = a; return c;
}
- (NSColor *)colorUsingColorSpace:(NSColorSpace *)s { const CGFloat *k = K(self); return _dyn || _provider ? rgba(k[0], k[1], k[2], k[3]) : self; }
- (NSColor *)colorUsingColorSpaceName:(NSString *)n { return [self colorUsingColorSpace:nil]; }
- (NSColor *)blendedColorWithFraction:(CGFloat)f ofColor:(NSColor *)o {
    return rgba(K(self)[0] + (K(o)[0] - K(self)[0]) * f, K(self)[1] + (K(o)[1] - K(self)[1]) * f, K(self)[2] + (K(o)[2] - K(self)[2]) * f, K(self)[3] + (K(o)[3] - K(self)[3]) * f);
}
- (NSColor *)highlightWithLevel:(CGFloat)l { return [self blendedColorWithFraction:l ofColor:[NSColor whiteColor]]; }
- (NSColor *)shadowWithLevel:(CGFloat)l { return [self blendedColorWithFraction:l ofColor:[NSColor blackColor]]; }
- (BOOL)isEqual:(id)o {
    if (o == self) return YES;
    NSColor *x = o; if (![o isKindOfClass:[NSColor class]] || _dyn != x->_dyn || _provider || x->_provider) return NO;
    return !memcmp(_c, x->_c, sizeof _c) && (!_dyn || !memcmp(_d, x->_d, sizeof _d));
}
- (NSUInteger)hash { return (NSUInteger)(_c[0] * 255) << 24 | (NSUInteger)(_c[1] * 255) << 16 | (NSUInteger)(_c[2] * 255) << 8 | (NSUInteger)(_c[3] * 255); }
- (NSString *)description { return [NSString stringWithFormat:@"sRGB %g %g %g %g", K(self)[0], K(self)[1], K(self)[2], K(self)[3]]; }
- (void)set { CGContextRef c = mw_cg(); CGContextSetRGBFillColor(c, K(self)[0], K(self)[1], K(self)[2], K(self)[3]); CGContextSetRGBStrokeColor(c, K(self)[0], K(self)[1], K(self)[2], K(self)[3]); }
- (void)setFill { CGContextSetRGBFillColor(mw_cg(), K(self)[0], K(self)[1], K(self)[2], K(self)[3]); }
- (void)setStroke { CGContextSetRGBStrokeColor(mw_cg(), K(self)[0], K(self)[1], K(self)[2], K(self)[3]); }
@end

/* ======================================================================= fonts */
/* a font descriptor is its attributes (a CTFontDescriptorRef too): name or family, size, traits */
NSFontDescriptorAttributeName const NSFontNameAttribute = @"NSFontNameAttribute", NSFontFamilyAttribute = @"NSFontFamilyAttribute",
    NSFontSizeAttribute = @"NSFontSizeAttribute", NSFontFaceAttribute = @"NSFontFaceAttribute", NSFontVisibleNameAttribute = @"NSFontVisibleNameAttribute",
    NSFontTraitsAttribute = @"NSCTFontTraitsAttribute", NSFontMatrixAttribute = @"NSFontMatrixAttribute",
    NSFontFixedAdvanceAttribute = @"NSCTFontFixedAdvanceAttribute";
NSFontDescriptorTraitKey const NSFontSymbolicTrait = @"NSCTFontSymbolicTrait", NSFontWeightTrait = @"NSCTFontWeightTrait",
    NSFontWidthTrait = @"NSCTFontProportionTrait", NSFontSlantTrait = @"NSCTFontSlantTrait";
@implementation NSFontDescriptor { NSDictionary *_attrs; }
+ (NSFontDescriptor *)fontDescriptorWithFontAttributes:(NSDictionary *)a { NSFontDescriptor *d = [[[self alloc] init] autorelease]; d->_attrs = [a ?: @{} copy]; return d; }
+ (NSFontDescriptor *)fontDescriptorWithName:(NSString *)n size:(CGFloat)s { return [self fontDescriptorWithFontAttributes:@{NSFontNameAttribute: n ?: @"Helvetica", NSFontSizeAttribute: @(s)}]; }
- (instancetype)initWithFontAttributes:(NSDictionary *)a { if ((self = [super init])) _attrs = [a ?: @{} copy]; return self; }
- (void)dealloc { [_attrs release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSDictionary *)fontAttributes { return _attrs ?: @{}; }
- (id)objectForKey:(NSString *)k { return _attrs[k]; }
- (CGFloat)pointSize { return [_attrs[NSFontSizeAttribute] doubleValue]; }
- (NSString *)postscriptName { return _attrs[NSFontNameAttribute]; }
- (uint32_t)symbolicTraits {
    uint32_t t = [_attrs[NSFontTraitsAttribute][NSFontSymbolicTrait] unsignedIntValue];
    NSString *n = _attrs[NSFontNameAttribute];
    if ([n rangeOfString:@"Bold"].location != NSNotFound) t |= 2;
    if ([n rangeOfString:@"Italic"].location != NSNotFound || [n rangeOfString:@"Oblique"].location != NSNotFound) t |= 1;
    return t;
}
- (NSFontDescriptor *)fontDescriptorByAddingAttributes:(NSDictionary *)a {
    NSMutableDictionary *m = [[_attrs mutableCopy] autorelease] ?: [NSMutableDictionary dictionary];
    [m addEntriesFromDictionary:a];
    return [NSFontDescriptor fontDescriptorWithFontAttributes:m];
}
- (NSFontDescriptor *)fontDescriptorWithSize:(CGFloat)s { return [self fontDescriptorByAddingAttributes:@{NSFontSizeAttribute: @(s)}]; }
- (NSFontDescriptor *)fontDescriptorWithFamily:(NSString *)f {
    NSMutableDictionary *m = [[_attrs mutableCopy] autorelease]; [m removeObjectForKey:NSFontNameAttribute]; m[NSFontFamilyAttribute] = f;
    return [NSFontDescriptor fontDescriptorWithFontAttributes:m];
}
- (NSFontDescriptor *)fontDescriptorWithSymbolicTraits:(uint32_t)t {
    NSMutableDictionary *traits = [[_attrs[NSFontTraitsAttribute] mutableCopy] autorelease] ?: [NSMutableDictionary dictionary];
    traits[NSFontSymbolicTrait] = @(t);
    return [self fontDescriptorByAddingAttributes:@{NSFontTraitsAttribute: traits}];
}
- (NSArray *)matchingFontDescriptorsWithMandatoryKeys:(NSSet *)k { return @[self]; }
- (NSFontDescriptor *)matchingFontDescriptorWithMandatoryKeys:(NSSet *)k { return self; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[NSFontDescriptor class]] && [[self fontAttributes] isEqual:[o fontAttributes]]; }
- (NSUInteger)hash { return [[self fontAttributes] hash]; }
@end
@interface NSFont () { @public CGFloat _size; NSFontWeight _weight; NSString *_name; BOOL _fixed; } @end
@implementation NSFont
static NSFont *font(NSString *name, CGFloat size, NSFontWeight w, BOOL fixed) {
    NSFont *f = [[[NSFont alloc] init] autorelease];
    f->_name = [name copy]; f->_size = size > 0 ? size : 13; f->_weight = w; f->_fixed = fixed;
    return f;
}
- (void)dealloc { [_name release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
+ (NSFont *)systemFontOfSize:(CGFloat)s { return font(@".AppleSystemUIFont", s, NSFontWeightRegular, NO); }
+ (NSFont *)systemFontOfSize:(CGFloat)s weight:(NSFontWeight)w { return font(@".AppleSystemUIFont", s, w, NO); }
/* text styles: macOS 14 sizes */
+ (NSFont *)preferredFontForTextStyle:(NSString *)st options:(NSDictionary *)o {
    static NSDictionary *sizes; if (!sizes) sizes = [@{NSFontTextStyleLargeTitle: @26, NSFontTextStyleTitle1: @22, NSFontTextStyleTitle2: @17, NSFontTextStyleTitle3: @15,
        NSFontTextStyleHeadline: @13, NSFontTextStyleSubheadline: @11, NSFontTextStyleBody: @13, NSFontTextStyleCallout: @12, NSFontTextStyleFootnote: @10,
        NSFontTextStyleCaption1: @10, NSFontTextStyleCaption2: @10} retain];
    CGFloat s = [sizes[st] doubleValue] ?: 13;
    return [st isEqualToString:NSFontTextStyleHeadline] ? [self boldSystemFontOfSize:s] : [self systemFontOfSize:s];
}
+ (NSFont *)preferredFontForTextStyle:(NSString *)st { return [self preferredFontForTextStyle:st options:@{}]; }
+ (NSFont *)boldSystemFontOfSize:(CGFloat)s { return font(@".AppleSystemUIFontBold", s, NSFontWeightBold, NO); }
+ (NSFont *)monospacedSystemFontOfSize:(CGFloat)s weight:(NSFontWeight)w { return font(@".AppleSystemUIFontMonospaced", s, w, YES); }
/* (by the names the host knows what is slanted and whose digits are as wide as each other) */
+ (NSFont *)monospacedDigitSystemFontOfSize:(CGFloat)s weight:(NSFontWeight)w { return [self _mwSystemFontOfSize:s weight:w italic:NO digits:YES]; }
+ (NSFont *)_mwSystemFontOfSize:(CGFloat)s weight:(NSFontWeight)w italic:(BOOL)i digits:(BOOL)d { return font([NSString stringWithFormat:@".AppleSystemUIFont%@%@%@", w >= NSFontWeightBold ? @"Bold" : w >= NSFontWeightSemibold ? @"Semibold" : @"", i ? @"Italic" : @"", d ? @"Tabular" : @""], s, w, NO); }
+ (NSFont *)userFixedPitchFontOfSize:(CGFloat)s { return font(@"Menlo-Regular", s, NSFontWeightRegular, YES); }
+ (NSFont *)userFontOfSize:(CGFloat)s { return font(@"Helvetica", s, NSFontWeightRegular, NO); }
+ (NSFont *)labelFontOfSize:(CGFloat)s { return [self systemFontOfSize:s]; }
+ (NSFont *)menuFontOfSize:(CGFloat)s { return [self systemFontOfSize:s]; }
+ (NSFont *)messageFontOfSize:(CGFloat)s { return [self systemFontOfSize:s]; }
+ (NSFont *)controlContentFontOfSize:(CGFloat)s { return [self systemFontOfSize:s]; }
+ (NSFont *)fontWithName:(NSString *)n size:(CGFloat)s { return font(n, s, NSFontWeightRegular, [n rangeOfString:@"Mono"].location != NSNotFound || [n hasPrefix:@"Menlo"] || [n hasPrefix:@"Courier"]); }
/* the descriptor's name, else its family with its bold and italic traits ("Family-BoldItalic"), else the system font */
+ (NSFont *)fontWithDescriptor:(NSFontDescriptor *)d size:(CGFloat)s {
    CGFloat size = s ? s : d.pointSize;
    NSString *name = [d objectForKey:NSFontNameAttribute], *family = [d objectForKey:NSFontFamilyAttribute];
    uint32_t t = d.symbolicTraits;
    if (!name && family) name = (t & 3) ? [NSString stringWithFormat:@"%@-%@%@", family, (t & 2) ? @"Bold" : @"", (t & 1) ? @"Italic" : @""] : family;
    if (name && (t & 2) && [name rangeOfString:@"Bold"].location == NSNotFound && ![name hasPrefix:@"."]) name = [name stringByAppendingString:@"-Bold"];
    if ((t & 1) && (!name || [name hasPrefix:@".AppleSystemUIFont"])) return [self _mwSystemFontOfSize:size weight:(t & 2) ? NSFontWeightBold : NSFontWeightRegular italic:YES digits:NO];
    if (!name) return (t & 2) ? [self boldSystemFontOfSize:size] : [self systemFontOfSize:size];
    if ([name hasPrefix:@".AppleSystemUIFont"] && (t & 2)) return [self boldSystemFontOfSize:size];
    return [self fontWithName:name size:size];
}
+ (CGFloat)systemFontSize { return 13; }
+ (CGFloat)smallSystemFontSize { return 11; }
+ (CGFloat)labelFontSize { return 10; }
+ (CGFloat)systemFontSizeForControlSize:(NSControlSize)c { return c == NSControlSizeMini ? 9 : c == NSControlSizeSmall ? 11 : 13; }
- (CGFloat)pointSize { return _size; }
- (CGFloat)ascender { CGFloat a; mw_font_metrics(self, &a, NULL); return a; }
- (CGFloat)descender { CGFloat d; mw_font_metrics(self, NULL, &d); return -d; }
- (CGFloat)capHeight { return _size * 0.7; }
- (CGFloat)xHeight { return _size * 0.52; }
- (CGFloat)leading { return 0; }
- (CGFloat)underlinePosition { return -_size * 0.1; }
- (NSFontWeight)weight { return _weight; }
- (NSString *)fontName { return _name; }
/* "Helvetica-BoldOblique" is of "Helvetica", and so is the system's bold of the system's. ponytail: not the spaces a family may have ("SourceCodePro") */
- (NSString *)familyName {
    if ([_name isEqualToString:@".AppleSystemUIFontBold"]) return @".AppleSystemUIFont"; NSRange d = [_name rangeOfString:@"-" options:NSBackwardsSearch]; if (!d.length || !d.location) return _name;
    for (NSString *k in @[@"Regular", @"Roman", @"Book", @"Text", @"Bold", @"Italic", @"Oblique", @"It", @"Light", @"Medium", @"Semi", @"Demi", @"Heavy", @"Black", @"Thin", @"Ultra", @"Extra", @"Condensed"]) if ([[_name substringFromIndex:NSMaxRange(d)] hasPrefix:k]) return [_name substringToIndex:d.location];
    return _name;
}
- (NSString *)displayName { return _name; }
- (NSFontDescriptor *)fontDescriptor { return [NSFontDescriptor fontDescriptorWithName:_name size:_size]; }
- (BOOL)isFixedPitch { return _fixed; }
- (NSRect)boundingRectForFont { return NSMakeRect(0, self.descender, _size, self.ascender - self.descender); }
- (CGFloat)defaultLineHeightForFont { return ceil(self.ascender - self.descender); }
@end
static NSSize text_size(NSString *s, NSFont *f) { return mw_text_size(s ? s : @"", f); }

/* ======================================================================= appearance */
@implementation NSAppearance { NSString *_name; }
static NSAppearance *g_current;
+ (NSAppearance *)appearanceNamed:(NSAppearanceName)n {
    static NSMutableDictionary *all;
    if (!all) all = [[NSMutableDictionary alloc] init];
    NSAppearance *a = all[n];
    if (!a) { a = [[[NSAppearance alloc] init] autorelease]; a->_name = [n copy]; all[n] = a; }
    return a;
}
+ (NSAppearance *)currentAppearance { return g_current ?: [NSApp effectiveAppearance] ?: mw_system_appearance(); }
+ (void)setCurrentAppearance:(NSAppearance *)a { [a retain]; [g_current release]; g_current = a; }
+ (NSAppearance *)currentDrawingAppearance { return [self currentAppearance]; }
- (NSAppearanceName)name { return _name; }
- (NSAppearanceName)bestMatchFromAppearancesWithNames:(NSArray *)names {
    if ([names containsObject:_name]) return _name;
    BOOL dark = [_name rangeOfString:@"Dark"].location != NSNotFound;
    for (NSString *n in names) if (([n rangeOfString:@"Dark"].location != NSNotFound) == dark) return n;
    return nil;
}
- (void)performAsCurrentDrawingAppearance:(void (^)(void))b { NSAppearance *was = [g_current retain]; [NSAppearance setCurrentAppearance:self]; b(); [NSAppearance setCurrentAppearance:was]; [was release]; }
@end
@implementation NSShadow
- (void)dealloc { [_shadowColor release]; [super dealloc]; }
- (void)set { CGContextSetShadowWithColor(mw_cg(), NSSizeToCGSize(self.shadowOffset), self.shadowBlurRadius, (_shadowColor ?: [NSColor colorWithCalibratedWhite:0 alpha:1 / 3.]).CGColor); }
@end
@interface NSParagraphStyle (MW) - (void)_mwCopyFrom:(NSParagraphStyle *)p; @end
@implementation NSTextTab { NSTextAlignment _a; CGFloat _l; NSDictionary *_o; }
- (instancetype)initWithType:(NSUInteger)t location:(CGFloat)l { static const NSTextAlignment A[] = {NSTextAlignmentLeft, NSTextAlignmentRight, NSTextAlignmentCenter, NSTextAlignmentRight}; return [self initWithTextAlignment:A[t & 3] location:l options:nil]; }
- (NSUInteger)tabStopType { return _a == NSTextAlignmentRight ? 1 : _a == NSTextAlignmentCenter ? 2 : 0; }
- (instancetype)initWithTextAlignment:(NSTextAlignment)a location:(CGFloat)l options:(NSDictionary *)o { _a = a; _l = l; _o = [o copy]; return self; }
- (void)dealloc { [_o release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSTextAlignment)alignment { return _a; } - (CGFloat)location { return _l; } - (NSDictionary *)options { return _o ?: @{}; }
@end
@implementation NSParagraphStyle
+ (NSParagraphStyle *)defaultParagraphStyle { static NSParagraphStyle *p; if (!p) p = [[NSParagraphStyle alloc] init]; return p; }
- (instancetype)init { if ((self = [super init])) { _alignment = NSTextAlignmentNatural; _lineBreakMode = NSLineBreakByWordWrapping; _baseWritingDirection = -1; } return self; }
- (void)dealloc { [_tabStops release]; [super dealloc]; }
- (NSTextAlignment)alignment { return _alignment; }
- (NSLineBreakMode)lineBreakMode { return _lineBreakMode; }
- (CGFloat)lineSpacing { return _lineSpacing; } - (CGFloat)paragraphSpacing { return _paragraphSpacing; } - (CGFloat)paragraphSpacingBefore { return _paragraphSpacingBefore; }
- (CGFloat)headIndent { return _headIndent; } - (CGFloat)tailIndent { return _tailIndent; } - (CGFloat)firstLineHeadIndent { return _firstLineHeadIndent; }
- (CGFloat)minimumLineHeight { return _minimumLineHeight; } - (CGFloat)maximumLineHeight { return _maximumLineHeight; }
- (CGFloat)lineHeightMultiple { return _lineHeightMultiple; } - (CGFloat)hyphenationFactor { return _hyphenationFactor; } - (CGFloat)defaultTabInterval { return _defaultTabInterval; }
- (NSInteger)baseWritingDirection { return _baseWritingDirection; } - (NSInteger)lineBreakStrategy { return _lineBreakStrategy; }
- (NSArray *)tabStops { return _tabStops ?: @[]; }
- (BOOL)allowsDefaultTighteningForTruncation { return _allowsDefaultTighteningForTruncation; }
- (void)_mwCopyFrom:(NSParagraphStyle *)p {
    _alignment = p->_alignment; _lineBreakMode = p->_lineBreakMode; _baseWritingDirection = p->_baseWritingDirection; _lineBreakStrategy = p->_lineBreakStrategy;
    _lineSpacing = p->_lineSpacing; _paragraphSpacing = p->_paragraphSpacing; _paragraphSpacingBefore = p->_paragraphSpacingBefore; _headIndent = p->_headIndent;
    _tailIndent = p->_tailIndent; _firstLineHeadIndent = p->_firstLineHeadIndent; _minimumLineHeight = p->_minimumLineHeight; _maximumLineHeight = p->_maximumLineHeight;
    _lineHeightMultiple = p->_lineHeightMultiple; _hyphenationFactor = p->_hyphenationFactor; _defaultTabInterval = p->_defaultTabInterval;
    [_tabStops release]; _tabStops = [p->_tabStops copy]; _allowsDefaultTighteningForTruncation = p->_allowsDefaultTighteningForTruncation;
}
- (id)copyWithZone:(NSZone *)z { if ([self class] == [NSParagraphStyle class]) return [self retain]; NSParagraphStyle *p = [[NSParagraphStyle alloc] init]; [p _mwCopyFrom:self]; return p; }
- (id)mutableCopyWithZone:(NSZone *)z { NSMutableParagraphStyle *p = [[NSMutableParagraphStyle alloc] init]; [p _mwCopyFrom:self]; return p; }
@end
@implementation NSMutableParagraphStyle
@dynamic alignment, lineBreakMode, lineSpacing, paragraphSpacing, paragraphSpacingBefore, headIndent, tailIndent, firstLineHeadIndent,
    minimumLineHeight, maximumLineHeight, lineHeightMultiple, hyphenationFactor, defaultTabInterval, baseWritingDirection, lineBreakStrategy, tabStops,
    allowsDefaultTighteningForTruncation;
- (void)setAlignment:(NSTextAlignment)a { _alignment = a; } - (void)setLineBreakMode:(NSLineBreakMode)m { _lineBreakMode = m; }
- (void)setLineSpacing:(CGFloat)v { _lineSpacing = v; } - (void)setParagraphSpacing:(CGFloat)v { _paragraphSpacing = v; }
- (void)setParagraphSpacingBefore:(CGFloat)v { _paragraphSpacingBefore = v; } - (void)setHeadIndent:(CGFloat)v { _headIndent = v; }
- (void)setTailIndent:(CGFloat)v { _tailIndent = v; } - (void)setFirstLineHeadIndent:(CGFloat)v { _firstLineHeadIndent = v; }
- (void)setMinimumLineHeight:(CGFloat)v { _minimumLineHeight = v; } - (void)setMaximumLineHeight:(CGFloat)v { _maximumLineHeight = v; }
- (void)setLineHeightMultiple:(CGFloat)v { _lineHeightMultiple = v; } - (void)setHyphenationFactor:(CGFloat)v { _hyphenationFactor = v; }
- (void)setDefaultTabInterval:(CGFloat)v { _defaultTabInterval = v; } - (void)setBaseWritingDirection:(NSInteger)v { _baseWritingDirection = v; }
- (void)setLineBreakStrategy:(NSInteger)v { _lineBreakStrategy = v; } - (void)setTabStops:(NSArray *)t { [_tabStops release]; _tabStops = [t copy]; }
- (void)setAllowsDefaultTighteningForTruncation:(BOOL)f { _allowsDefaultTighteningForTruncation = f; }
- (void)setParagraphStyle:(NSParagraphStyle *)p { [self _mwCopyFrom:p]; }
- (void)addTabStop:(NSTextTab *)t { self.tabStops = [self.tabStops arrayByAddingObject:t]; }
- (void)removeTabStop:(NSTextTab *)t { NSMutableArray *a = [[self.tabStops mutableCopy] autorelease]; [a removeObject:t]; self.tabStops = a; }
- (id)copyWithZone:(NSZone *)z { NSParagraphStyle *p = [[NSParagraphStyle alloc] init]; [p _mwCopyFrom:self]; return p; }
@end
/* ======================================================================= NSPasteboard: the host's clipboard for text; data of
 * other types is kept beside it for this app, for as long as the clipboard has what this app put there.
 * ponytail: images, rich text and files do not go to other programs or come from them */
@implementation NSPasteboard { NSInteger _changes, _foreign; NSMutableArray *_mine; NSMutableDictionary *_store; }
+ (NSPasteboard *)generalPasteboard { static NSPasteboard *p; if (!p) p = [[self alloc] init]; return p; }
static NSInteger host_changes(void) { return (NSInteger)ui(UI_CLIPBOARD, 2, 0, 0, 0, 0); }   /* what other programs have copied */
static BOOL is_text(NSString *t) { return [t isEqualToString:NSPasteboardTypeString] || [t isEqualToString:NSStringPboardType] || [t isEqualToString:@"public.plain-text"]; }
- (BOOL)_mwMine { return _mine && _foreign == host_changes(); }
- (void)_mwBegin { if (!_mine) { _mine = [[NSMutableArray alloc] init]; _store = [[NSMutableDictionary alloc] init]; } [_mine removeAllObjects]; [_store removeAllObjects]; _foreign = host_changes(); }
- (NSString *)_mwHostText {
    char *p = (char *)(uintptr_t)ui(UI_CLIPBOARD, 0, 0, 0, 0, 0);
    if (!p) return nil;
    NSString *s = [NSString stringWithUTF8String:p];
    ui(UI_FREE, U(p), 0, 0, 0, 0);
    return s.length ? s : nil;
}
/* a type's other name: what is under one is offered under both, as clipboard managers expect */
NSString *mw_other_type(NSString *t) {
    static NSDictionary *old; if (!old) { NSArray *a = @[NSPasteboardTypeString, @"public.rtf", @"public.html", @"public.tiff", @"public.png", @"com.adobe.pdf", @"com.apple.flat-rtfd"],
        *b = @[NSStringPboardType, @"NeXT Rich Text Format v1.0 pasteboard type", @"Apple HTML pasteboard type", @"NeXT TIFF v4.0 pasteboard type", @"Apple PNG pasteboard type", @"Apple PDF pasteboard type", @"NeXT RTFD pasteboard type"];
        NSMutableDictionary *d = [[NSMutableDictionary alloc] initWithObjects:b forKeys:a]; [d addEntriesFromDictionary:[NSDictionary dictionaryWithObjects:a forKeys:b]]; old = d; }
    return old[t];
}
- (NSArray *)types {
    NSArray *a = [self _mwMine] ? _mine : [self _mwHostText] ? @[NSPasteboardTypeString] : @[]; NSMutableArray *all = [NSMutableArray array];
    for (NSString *t in a) { if (![all containsObject:t]) [all addObject:t]; NSString *o = mw_other_type(t); if (o && ![all containsObject:o]) [all addObject:o]; }
    return all;
}
- (NSInteger)changeCount { return _changes + host_changes(); }
- (NSInteger)clearContents { ui(UI_CLIPBOARD, 1, U(""), 0, 0, 0); [self _mwBegin]; _changes++; return self.changeCount; }
- (NSInteger)declareTypes:(NSArray *)t owner:(id)o { [self _mwBegin]; [_mine addObjectsFromArray:t]; _changes++; return self.changeCount; }
- (BOOL)setData:(NSData *)d forType:(NSPasteboardType)t {
    if (!t) return NO;
    if (![self _mwMine]) [self _mwBegin];
    if (![_mine containsObject:t]) [_mine addObject:t];
    if (d) _store[t] = d; else [_store removeObjectForKey:t];
    if (is_text(t)) {
        NSString *s = d ? [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease] : nil;
        if (!s) return NO;
        ui(UI_CLIPBOARD, 1, U([s UTF8String]), 0, 0, 0);
        _foreign = host_changes();
    }
    return YES;
}
- (BOOL)setString:(NSString *)s forType:(NSPasteboardType)t { return [self setData:[s dataUsingEncoding:NSUTF8StringEncoding] forType:t]; }
- (NSData *)dataForType:(NSPasteboardType)t {
    if (!t) return nil;
    if ([self _mwMine]) return _store[t] ?: _store[mw_other_type(t) ?: t] ?: is_text(t) ? _store[NSPasteboardTypeString] : nil;
    return is_text(t) ? [[self _mwHostText] dataUsingEncoding:NSUTF8StringEncoding] : nil;
}
- (NSString *)stringForType:(NSPasteboardType)t { NSData *d = [self dataForType:t]; return d ? [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease] : nil; }
- (NSArray *)pasteboardItems {
    NSArray *types = self.types; if (!types.count) return @[];
    NSPasteboardItem *i = [[[NSPasteboardItem alloc] init] autorelease];
    for (NSString *t in types) { NSString *o = mw_other_type(t); if (o && ![t hasPrefix:@"public."] && ![t hasPrefix:@"com."]) continue; NSData *d = [self dataForType:t]; if (d) [i setData:d forType:t]; }
    return @[i];
}
- (BOOL)writeObjects:(NSArray *)o {   /* ponytail: the clipboard of the host holds one thing: of several, each type is the last one's */
    BOOL any = NO;
    for (id x in o) { NSPasteboardItem *i = mw_pasteboard_item(x, self); for (NSString *t in i.types) { NSData *d = [i dataForType:t]; if (d) any |= [self setData:d forType:t]; } }
    return any;
}
/* of each thing, the first of the classes that it can be */
- (NSArray *)readObjectsForClasses:(NSArray *)c options:(NSDictionary *)o {
    NSMutableArray *a = [NSMutableArray array];
    for (NSPasteboardItem *i in self.pasteboardItems) for (Class k in c) { id x = mw_pasteboard_read(i, k, o, self); if (x) { [a addObject:x]; break; } }
    return a;
}
- (NSPasteboardType)availableTypeFromArray:(NSArray *)t { NSArray *have = self.types; for (NSString *x in t) if ([have containsObject:x] || (is_text(x) && [have containsObject:NSPasteboardTypeString])) return x; return nil; }
- (BOOL)canReadObjectForClasses:(NSArray *)c options:(NSDictionary *)o { return [self readObjectsForClasses:c options:o].count > 0; }
@end
@implementation NSPasteboardItem { NSMutableArray *_types; NSMutableDictionary *_data; }
- (instancetype)init { if ((self = [super init])) { _types = [[NSMutableArray alloc] init]; _data = [[NSMutableDictionary alloc] init]; } return self; }
- (void)dealloc { [_types release]; [_data release]; [super dealloc]; }
- (NSArray *)types { return [[_types copy] autorelease]; }
- (void)_mwDeclare:(NSString *)t { if (![_types containsObject:t]) [_types addObject:t]; }
- (BOOL)setData:(NSData *)d forType:(NSPasteboardType)t { if (!d || !t) return NO; if (![_types containsObject:t]) [_types addObject:t]; _data[t] = d; return YES; }
- (BOOL)setString:(NSString *)s forType:(NSPasteboardType)t { return [self setData:[s dataUsingEncoding:NSUTF8StringEncoding] forType:t]; }
- (BOOL)setPropertyList:(id)p forType:(NSPasteboardType)t { return [self setData:[NSPropertyListSerialization dataWithPropertyList:p format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL] forType:t]; }
- (NSData *)dataForType:(NSPasteboardType)t { return t ? _data[t] : nil; }
- (NSString *)stringForType:(NSPasteboardType)t { NSData *d = [self dataForType:t]; return d ? [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease] : nil; }
- (id)propertyListForType:(NSPasteboardType)t { NSData *d = [self dataForType:t]; return d ? [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL] : nil; }
- (NSPasteboardType)availableTypeFromArray:(NSArray *)a { for (NSString *t in a) if ([_types containsObject:t]) return t; return nil; }
@end

/* ======================================================================= NSAlert, panels */
@interface MWAlertPanel : NSPanel { @public NSAlert *_alert; } @end
@interface NSAlert () - (void)_mwPress:(NSButton *)b; - (NSButton *)_mwCancel; @end
@implementation MWAlertPanel   /* (Esc and the X of the window are its Cancel; without one they do nothing) */
- (BOOL)canBecomeKeyWindow { return YES; }
- (void)performClose:(id)s { NSButton *b = [_alert _mwCancel]; if (b) [b performClick:s]; else NSBeep(); }
- (void)cancelOperation:(id)s { [self performClose:s]; }
@end
@implementation NSAlert { NSMutableArray *_btns; NSWindow *_over; MWAlertPanel *_panel; NSButton *_never; }
@synthesize delegate = _mwDelegate, helpAnchor = _mwHelpAnchor;
+ (NSAlert *)alertWithError:(NSError *)e {
    NSAlert *a = [[[self alloc] init] autorelease];
    a.messageText = e.localizedDescription ? e.localizedDescription : @"Error";
    a.alertStyle = NSAlertStyleCritical;
    return a;
}
- (instancetype)init { if ((self = [super init])) { _btns = [[NSMutableArray alloc] init]; _messageText = @""; _informativeText = @""; } return self; }
- (void)dealloc { if (_panel) { _panel->_alert = nil; [_panel close]; [_panel release]; } [_never release]; [_btns release]; [_messageText release]; [_informativeText release]; [_icon release]; [_accessoryView release]; [super dealloc]; }
- (NSArray *)buttons { return [[_btns copy] autorelease]; }
- (NSButton *)addButtonWithTitle:(NSString *)t {
    NSButton *b = [NSButton buttonWithTitle:t ?: @"" target:self action:@selector(_mwPress:)]; b.tag = NSAlertFirstButtonReturn + (NSInteger)[_btns count];
    NSString *plain = [t.lowercaseString stringByReplacingOccurrencesOfString:@"’" withString:@"'"];
    if (!_btns.count) b.keyEquivalent = @"\r";
    else if ([plain isEqualToString:@"cancel"]) b.keyEquivalent = @"\033";
    else if ([plain isEqualToString:@"don't save"]) { b.keyEquivalent = @"d"; b.keyEquivalentModifierMask = NSEventModifierFlagCommand; }
    [_btns addObject:b]; return b;
}
- (NSButton *)_mwCancel {
    for (NSButton *b in _btns) if ([b.keyEquivalent isEqualToString:@"\033"]) return b;
    return _btns.count == 1 ? _btns[0] : nil;
}
- (void)_mwPress:(NSButton *)b { [NSApp stopModalWithCode:b.tag]; }
- (NSButton *)suppressionButton { if (!_never) _never = [[NSButton checkboxWithTitle:@"Do not show this message again" target:nil action:NULL] retain]; return _never; }
- (NSWindow *)window {
    if (!_panel) { _panel = [[MWAlertPanel alloc] initWithContentRect:NSMakeRect(0, 0, 420, 140) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; _panel.releasedWhenClosed = NO; _panel->_alert = self; }
    return _panel;
}
/* the icon at the left; the message, the text, the accessory and the check box beside it; the buttons under them, the first one at the right */
- (void)layout {
    if (!_btns.count) [self addButtonWithTitle:@"OK"];
    CGFloat left = 96, row = 0, h = 20, textw = MAX(320, _accessoryView.frame.size.width);
    for (NSButton *b in _btns) { [b sizeToFit]; NSSize z = b.frame.size; [b setFrameSize:NSMakeSize(MAX(z.width + 12, 84), MAX(z.height, 26))]; row += b.frame.size.width + 10; }
    textw = MAX(textw, row - 10);
    NSMutableArray *col = [NSMutableArray array];
    NSString *text[2] = {_messageText, _informativeText}; NSFont *font[2] = {[NSFont boldSystemFontOfSize:13], [NSFont systemFontOfSize:12]};
    for (int i = 0; i < 2; i++) if (text[i].length) {
        NSTextField *f = [NSTextField wrappingLabelWithString:text[i]]; f.font = font[i]; f.selectable = YES;
        NSSize z = [text[i] boundingRectWithSize:NSMakeSize(textw - 6, 1e5) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: font[i]}].size;
        [f setFrameSize:NSMakeSize(textw, ceil(z.height) + 6)]; [col addObject:f];
    }
    if (_accessoryView) [col addObject:_accessoryView];
    if (_showsSuppressionButton) { [[self suppressionButton] sizeToFit]; [col addObject:_never]; }
    for (NSView *v in col) h += v.frame.size.height + 10;
    h = MAX(h, 20 + 64 + 10) + 10 + 26 + 16;
    NSView *c = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, left + textw + 20, h)] autorelease]; NSRect f = [self.window frameRectForContentRect:c.frame];
    CGFloat y = h - 20, x = left + textw;
    NSImageView *im = [[[NSImageView alloc] initWithFrame:NSMakeRect(20, y - 64, 64, 64)] autorelease];
    NSImage *app = [NSApp applicationIconImage]; im.image = _icon ?: app.representations.count ? app : [NSImage imageWithSystemSymbolName:@"exclamationmark.triangle" accessibilityDescription:nil]; im.imageScaling = NSImageScaleProportionallyUpOrDown; [c addSubview:im];
    for (NSView *v in col) { y -= v.frame.size.height; [v setFrameOrigin:NSMakePoint(left, y)]; [c addSubview:v]; y -= 10; }
    for (NSButton *b in _btns) { x -= b.frame.size.width; [b setFrameOrigin:NSMakePoint(x, 16)]; [c addSubview:b]; x -= 10; }
    [_panel setFrame:f display:NO]; _panel.contentView = c;
}
- (NSModalResponse)runModal {
    if (![NSThread isMainThread]) { __block NSModalResponse r; dispatch_sync(dispatch_get_main_queue(), ^{ r = [self runModal]; }); return r; }
    [NSApplication sharedApplication]; [self layout]; [_panel center];
    if (_over.isVisible) { NSRect p = _over.frame, f = _panel.frame; [_panel setFrameOrigin:NSMakePoint(round(NSMidX(p) - f.size.width / 2), round(NSMaxY(p) - f.size.height - 40))]; }   /* as a sheet: over its window */
    NSView *first = _accessoryView.acceptsFirstResponder ? _accessoryView : nil;
    for (NSView *v in _accessoryView.subviews) if (!first && [v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable]) first = v;
    if (first) [_panel makeFirstResponder:first];
    [self retain]; NSModalResponse r = [NSApp runModalForWindow:_panel]; [_panel orderOut:nil]; [self autorelease];
    return r;
}
- (void)beginSheetModalForWindow:(NSWindow *)w completionHandler:(void (^)(NSModalResponse))h { _over = w; NSModalResponse r = [self runModal]; _over = nil; if (h) h(r); }
@end
/* the Windows file dialogs (IFileOpenDialog / IFileSaveDialog), modal on the host */
@interface NSObject (MWUTType) - (NSString *)preferredFilenameExtension; @end
@implementation NSSavePanel { @protected NSURL *_url; NSMutableArray *_urls; }
- (instancetype)init {
    struct objc_super sup = {self, [NSResponder class]}; /* a panel needs no window of its own */
    self = ((id (*)(struct objc_super *, SEL))objc_msgSendSuper)(&sup, @selector(init));
    if (self) { _canCreateDirectories = YES; _urls = [[NSMutableArray alloc] init]; }
    return self;
}
+ (NSSavePanel *)savePanel { return [[[self alloc] init] autorelease]; }
- (void)dealloc {
    [_url release]; [_urls release]; [_directoryURL release]; [_nameFieldStringValue release]; [_message release]; [_prompt release];
    [_allowedFileTypes release]; [_allowedContentTypes release];
    [super dealloc];
}
- (NSURL *)URL { return _url; }
- (uint32_t)_mwFlags { return UI_FD_SAVE | (_canCreateDirectories ? UI_FD_CREATE_DIRS : 0) | (_showsHiddenFiles ? UI_FD_HIDDEN : 0); }
- (NSModalResponse)_mwRun:(NSWindow *)owner {
    NSMutableArray *ext = [NSMutableArray array];
    for (NSString *t in _allowedFileTypes) [ext addObject:[t hasPrefix:@"."] ? [t substringFromIndex:1] : t];
    for (id t in _allowedContentTypes) if ([t respondsToSelector:@selector(preferredFilenameExtension)] && [t preferredFilenameExtension]) [ext addObject:[t preferredFilenameExtension]];
    NSString *types = [ext count] ? [ext componentsJoinedByString:@";"] : nil;
    NSString *title = self.message.length ? self.message : self.title;
    MwFileDialog d = {[self _mwFlags], owner ? [owner _mwId] : [[NSApp keyWindow] _mwId], [title UTF8String], [_prompt UTF8String],
                      [_directoryURL.path UTF8String], [_nameFieldStringValue UTF8String], [types UTF8String]};
    char *r = (char *)(uintptr_t)ui(UI_FILE_DIALOG, U(&d), 0, 0, 0, 0);
    [_urls removeAllObjects]; [_url release]; _url = nil;
    if (!r) return NSModalResponseCancel;
    for (NSString *line in [[NSString stringWithUTF8String:r] componentsSeparatedByString:@"\n"])
        if ([line length]) [_urls addObject:[NSURL fileURLWithPath:line]];
    ui(UI_FREE, U(r), 0, 0, 0, 0);
    _url = [[_urls firstObject] retain];
    return _url ? NSModalResponseOK : NSModalResponseCancel;
}
- (NSModalResponse)runModal { return [self _mwRun:nil]; }
- (NSInteger)runModalForDirectory:(NSString *)d file:(NSString *)f { self.directoryURL = d ? [NSURL fileURLWithPath:d] : nil; self.nameFieldStringValue = f; return [self runModal]; }
/* the dialog is modal on Windows: the handler runs right after, on the next pass of the main loop */
- (void)beginWithCompletionHandler:(void (^)(NSModalResponse))h { [self beginSheetModalForWindow:nil completionHandler:h]; }
- (void)beginSheetModalForWindow:(NSWindow *)w completionHandler:(void (^)(NSModalResponse))h {
    NSModalResponse r = [self _mwRun:w];
    if (!h) return;
    void (^c)(NSModalResponse) = [h copy];
    [self retain];
    dispatch_async(dispatch_get_main_queue(), ^{ c(r); [c release]; [self release]; });
}
@end
@implementation NSOpenPanel
+ (NSOpenPanel *)openPanel { NSOpenPanel *p = [[[self alloc] init] autorelease]; p.canChooseFiles = YES; return p; }
- (NSArray *)URLs { return [[_urls copy] autorelease]; }
- (uint32_t)_mwFlags {
    return (_canChooseFiles ? UI_FD_FILES : 0) | (_canChooseDirectories ? UI_FD_DIRS : 0) | (_allowsMultipleSelection ? UI_FD_MULTIPLE : 0)
         | (self.showsHiddenFiles ? UI_FD_HIDDEN : 0);
}
@end

/* ======================================================================= controllers */
void mw_embed_segues(id controller);   /* segues.m */
@interface NSViewController (MWNib) - (instancetype)initWithCoder:(NSCoder *)c; - (BOOL)_mwLoad:(NSString *)n from:(NSBundle *)b; @end
@implementation NSViewController { BOOL _shown, _came; }
@synthesize view = _view, preferredContentSize = _preferredContentSize;
- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b { if ((self = [super init])) { _nibName = [n copy]; _nibBundle = [b retain]; } return self; }
- (instancetype)init { return [self initWithNibName:nil bundle:nil]; }
- (void)dealloc { [_view _mwSetController:nil]; [_view release]; [_title release]; [_representedObject release]; [_nibName release]; [_nibBundle release]; [super dealloc]; }
- (NSView *)view { if (!_view) { _came = YES; [self loadView]; mw_embed_segues(self); [self viewDidLoad]; } return _view; }
- (void)_mwViewCame { if (_view && !_came) { _came = YES; [self viewDidLoad]; } }
/* the controller comes after its view in the responder chain, and hears through it when it is shown, hidden and laid out */
- (void)setView:(NSView *)v { if (v == _view) return; [v retain]; [_view _mwSetController:nil]; [_view release]; _view = v; [v _mwSetController:self]; }
- (BOOL)_mwShown { return _shown; } - (void)_mwSetShown:(BOOL)f { _shown = f; }
- (BOOL)isViewLoaded { return _view != nil; }
/* a popover follows its content controller's preferred size (NSHostingController keeps it up to date) */
- (NSSize)preferredContentSize { return _preferredContentSize; }
- (void)setPreferredContentSize:(NSSize)s {
    _preferredContentSize = s;
    id pop = objc_getAssociatedObject(self, "mw_popover");
    if (pop) [pop performSelector:@selector(_mwContentSizeChanged)];
}
- (void)loadView {
    /* the named nib, or one named after the class (and without its "Controller" suffix), with the controller as File's Owner */
    NSBundle *b = self.nibBundle ?: [NSBundle bundleForClass:[self class]];   /* subclasses override these */
    NSString *n = self.nibName, *cn = NSStringFromClass([self class]);
    if (!n && [cn rangeOfString:@"."].location != NSNotFound) cn = [cn pathExtension]; /* Swift: Module.Class */
    if (!n && [b pathForResource:cn ofType:@"nib"]) n = cn;
    if (!n && [cn hasSuffix:@"Controller"] && [b pathForResource:[cn substringToIndex:[cn length] - 10] ofType:@"nib"]) n = [cn substringToIndex:[cn length] - 10];
    if (n) [self _mwLoad:n from:b];
    if (!_view) self.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 270)] autorelease];
}
- (void)viewDidLoad { } - (void)viewWillAppear { } - (void)viewDidAppear { } - (void)viewWillDisappear { } - (void)viewDidDisappear { }
- (void)viewWillLayout { } - (void)viewDidLayout { } - (void)updateViewConstraints { [self.view updateConstraints]; }
/* a controller shown by another: as a sheet, in a modal window, in a popover; -dismissController: undoes it, whichever it was */
- (NSMutableArray *)_mwPresented { NSMutableArray *a = objc_getAssociatedObject(self, "mw_presented"); if (!a) { a = [NSMutableArray array]; objc_setAssociatedObject(self, "mw_presented", a, OBJC_ASSOCIATION_RETAIN); } return a; }
- (NSArray *)presentedViewControllers { return [[[self _mwPresented] copy] autorelease]; }
- (NSViewController *)presentingViewController { return objc_getAssociatedObject(self, "mw_presenter"); }
- (void)_mwPresent:(NSViewController *)vc with:(id)how { [[self _mwPresented] addObject:vc]; objc_setAssociatedObject(vc, "mw_presenter", self, OBJC_ASSOCIATION_ASSIGN); objc_setAssociatedObject(vc, "mw_how", how, OBJC_ASSOCIATION_RETAIN); }
- (void)presentViewControllerAsSheet:(NSViewController *)vc {
    NSWindow *w = [NSWindow windowWithContentViewController:vc], *over = self.view.window;
    [self _mwPresent:vc with:w]; if (over) [over beginSheet:w completionHandler:nil]; else [w makeKeyAndOrderFront:nil];
}
- (void)presentViewControllerAsModalWindow:(NSViewController *)vc {
    NSWindow *w = [NSWindow windowWithContentViewController:vc]; [w center]; [self _mwPresent:vc with:w];
    [NSApp runModalForWindow:w]; [w orderOut:nil]; [self dismissViewController:vc];
}
- (void)presentViewController:(NSViewController *)vc asPopoverRelativeToRect:(NSRect)r ofView:(NSView *)v preferredEdge:(NSRectEdge)e behavior:(NSPopoverBehavior)b {
    NSPopover *p = [[[NSPopover alloc] init] autorelease]; p.behavior = b; p.contentViewController = vc;
    [self _mwPresent:vc with:p]; [p showRelativeToRect:r ofView:v preferredEdge:e];
}
- (void)dismissViewController:(NSViewController *)vc {
    id how = [[objc_getAssociatedObject(vc, "mw_how") retain] autorelease]; [[vc retain] autorelease];
    objc_setAssociatedObject(vc, "mw_how", nil, OBJC_ASSOCIATION_RETAIN); objc_setAssociatedObject(vc, "mw_presenter", nil, OBJC_ASSOCIATION_ASSIGN); [[self _mwPresented] removeObjectIdenticalTo:vc];
    if ([how isKindOfClass:[NSPopover class]]) { [how close]; return; }
    NSWindow *w = how ?: vc.view.window;
    if (w && w == NSApp.modalWindow) [NSApp stopModal];
    if (w.sheetParent) [w.sheetParent endSheet:w]; else [w close];
}
- (void)dismissController:(id)s {
    NSViewController *by = [self presentingViewController]; NSPopover *p = objc_getAssociatedObject(self, "mw_popover");
    if (by) [by dismissViewController:self]; else if (p) [p close]; else { NSWindow *w = self.view.window; if (w && w == NSApp.modalWindow) [NSApp stopModal]; [w close]; }
}
@end
@implementation NSWindowController @synthesize contentViewController = _contentViewController;
- (NSViewController *)contentViewController { return _window ? _window.contentViewController : _contentViewController; }   /* its window's, who may have been given it */
@synthesize window = _window, windowFrameAutosaveName = _windowFrameAutosaveName;
- (instancetype)initWithWindow:(NSWindow *)w { if ((self = [super init])) { self.window = w; _shouldCascadeWindows = YES; } return self; }
- (instancetype)initWithWindowNibName:(NSString *)n { return [self initWithWindowNibName:n owner:self]; }
- (instancetype)initWithWindowNibName:(NSString *)n owner:(id)o { if ((self = [self initWithWindow:nil])) { _windowNibName = [n copy]; _owner = o; } return self; }
- (instancetype)initWithWindowNibPath:(NSString *)p owner:(id)o {
    if ((self = [self initWithWindow:nil])) { _windowNibPath = [p copy]; _windowNibName = [[[p lastPathComponent] stringByDeletingPathExtension] copy]; _owner = o; }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; if (_window.windowController == self) _window.windowController = nil; [_window release]; [_contentViewController release]; [_windowFrameAutosaveName release]; [_windowNibName release]; [_windowNibPath release]; [super dealloc]; }
- (void)setWindow:(NSWindow *)w {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    if (_window) [nc removeObserver:self name:NSWindowWillCloseNotification object:_window];
    [w retain]; [_window release]; _window = w; w.windowController = self; w.releasedWhenClosed = NO;
    if (w && [self respondsToSelector:@selector(_mwWindowWillClose:)]) [nc addObserver:self selector:@selector(_mwWindowWillClose:) name:NSWindowWillCloseNotification object:w];
}
- (NSWindow *)window { if (!_window) { [self windowWillLoad]; [self loadWindow]; if ([_windowFrameAutosaveName length]) [_window setFrameAutosaveName:_windowFrameAutosaveName]; [self windowDidLoad]; } return _window; }
- (NSString *)windowFrameAutosaveName { return _windowFrameAutosaveName ?: @""; }
- (void)setWindowFrameAutosaveName:(NSString *)n { NSString *c = [n copy]; [_windowFrameAutosaveName release]; _windowFrameAutosaveName = c; if (_window) [_window setFrameAutosaveName:n]; }
- (BOOL)isWindowLoaded { return _window != nil; }
- (void)setContentViewController:(NSViewController *)vc { [vc retain]; [_contentViewController release]; _contentViewController = vc; self.window.contentViewController = vc; }

- (void)showWindow:(id)s { [self.window makeKeyAndOrderFront:s]; }
- (void)close { [_window close]; }
- (void)loadWindow {
    NSString *name = [self windowNibName], *p = [self windowNibPath];   /* subclasses override these */
    if (_window || (!name && !p)) return;
    NSBundle *b = [NSBundle bundleForClass:[_owner ?: self class]];
    if (!p) p = [b pathForResource:name ofType:@"nib"] ?: [[NSBundle mainBundle] pathForResource:name ofType:@"nib"];
    id doc = self.document;
    if ([doc respondsToSelector:@selector(windowControllerWillLoadNib:)]) [doc windowControllerWillLoadNib:self];
    if (p) [[[[NSNib alloc] initWithNibNamed:p bundle:b] autorelease] instantiateWithOwner:_owner ? _owner : self topLevelObjects:NULL];
    if (!_window) { NSLog(@"%@ could not load its window nib %@", self, name); return; }
    if (doc) [self synchronizeWindowTitleWithDocumentName];
    if ([doc respondsToSelector:@selector(windowControllerDidLoadNib:)]) [doc windowControllerDidLoadNib:self];
}
- (void)windowDidLoad { }
- (void)windowWillLoad { }
@end

/* ======================================================================= Auto Layout objects (solved in layout.m) */
@implementation NSLayoutConstraint
- (NSString *)description {
    static const char *const names[] = {"", "left", "right", "top", "bottom", "leading", "trailing", "width", "height", "centerX", "centerY", "lastBaseline", "firstBaseline"};
#define AT(o, a) [NSString stringWithFormat:@"%@:%p.%s", [o class], o, (unsigned)(a) < 13 ? names[a] : "?"]
    NSString *r = _rel < 0 ? @"<=" : _rel > 0 ? @">=" : @"==", *s = [NSString stringWithFormat:@"<NSLayoutConstraint:%p %@ %@", self, AT(_first, _fa), r];
    if (_second) s = [s stringByAppendingFormat:@" %@", AT(_second, _sa)];
    if (_second && _mul != 1) s = [s stringByAppendingFormat:@" * %g", _mul];
    if (!_second || self.constant != 0) s = [s stringByAppendingFormat:_second ? @" + %g" : @" %g", self.constant];
    if (self.priority < 1000) s = [s stringByAppendingFormat:@" @ %g", (double)self.priority];
    return [s stringByAppendingString:self.isActive ? @" (active)>" : @">"];
#undef AT
}
@synthesize firstItem = _first, secondItem = _second, firstAttribute = _fa, secondAttribute = _sa, relation = _rel, multiplier = _mul;
+ (instancetype)constraintWithItem:(id)a attribute:(NSLayoutAttribute)aa relatedBy:(NSLayoutRelation)r toItem:(id)b attribute:(NSLayoutAttribute)ba
    multiplier:(CGFloat)m constant:(CGFloat)c {
    NSLayoutConstraint *k = [[[self alloc] init] autorelease];
    k->_first = a; k->_second = b; k->_fa = aa; k->_sa = ba; k->_rel = r; k->_mul = m; k.constant = c; k.priority = NSLayoutPriorityRequired;
    return k;
}
/* the visual format language: "H:|-[a]-(>=8)-[b(==a)]-|", "V:|-20@750-[c(44)]" ... */
typedef struct { NSLayoutRelation rel; CGFloat c; id view; NSLayoutPriority p; } VflPred;
static NSString *vfl_word(NSScanner *sc) {
    NSString *w = nil;
    [sc scanCharactersFromSet:[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"] intoString:&w];
    return w;
}
static BOOL vfl_number(NSScanner *sc, NSDictionary *metrics, CGFloat *out) {
    double d;
    if ([sc scanDouble:&d]) { *out = d; return YES; }
    NSUInteger at = sc.scanLocation;
    NSString *w = vfl_word(sc);
    if (w && [metrics[w] respondsToSelector:@selector(doubleValue)]) { *out = [metrics[w] doubleValue]; return YES; }
    sc.scanLocation = at;
    return NO;
}
/* one predicate: (relation)? (constant | metric | view) (@priority)? */
static BOOL vfl_pred(NSScanner *sc, NSDictionary *metrics, NSDictionary *views, VflPred *p) {
    p->rel = NSLayoutRelationEqual; p->c = 0; p->view = nil; p->p = NSLayoutPriorityRequired;
    if ([sc scanString:@"==" intoString:NULL]) p->rel = NSLayoutRelationEqual;
    else if ([sc scanString:@">=" intoString:NULL]) p->rel = NSLayoutRelationGreaterThanOrEqual;
    else if ([sc scanString:@"<=" intoString:NULL]) p->rel = NSLayoutRelationLessThanOrEqual;
    if (!vfl_number(sc, metrics, &p->c)) {
        NSString *w = vfl_word(sc);
        if (!w || !views[w]) return NO;
        p->view = views[w];
    }
    if ([sc scanString:@"@" intoString:NULL]) { CGFloat pr; if (vfl_number(sc, metrics, &pr)) p->p = (NSLayoutPriority)pr; }
    return YES;
}
/* a list: a single predicate, or "(pred,pred,...)" */
static NSUInteger vfl_preds(NSScanner *sc, NSDictionary *metrics, NSDictionary *views, VflPred *out, NSUInteger max) {
    NSUInteger n = 0;
    if ([sc scanString:@"(" intoString:NULL]) {
        do { if (n < max && vfl_pred(sc, metrics, views, &out[n])) n++; } while ([sc scanString:@"," intoString:NULL]);
        [sc scanString:@")" intoString:NULL];
    } else if (vfl_pred(sc, metrics, views, &out[0])) n = 1;
    return n;
}
/* b.lead (rel) a.trail + gap (the superview's own edges when a or b is it) */
static void vfl_connect(NSMutableArray *out, id a, BOOL aSuper, id b, BOOL bSuper, const VflPred *gap, NSUInteger ngap, BOOL pending, BOOL standard,
                        NSLayoutAttribute lead, NSLayoutAttribute trail) {
    VflPred one = {NSLayoutRelationEqual, 0, nil, NSLayoutPriorityRequired};
    if (!pending) { gap = &one; ngap = 1; }
    else if (standard) { one.c = (aSuper || bSuper) ? 20 : 8; gap = &one; ngap = 1; }
    for (NSUInteger i = 0; i < ngap; i++) {
        NSLayoutConstraint *c = [NSLayoutConstraint constraintWithItem:b attribute:bSuper ? trail : lead relatedBy:gap[i].rel toItem:a
                                                             attribute:aSuper ? lead : trail multiplier:1 constant:gap[i].c];
        c.priority = gap[i].p;
        [out addObject:c];
    }
}
+ (NSArray *)constraintsWithVisualFormat:(NSString *)f options:(NSLayoutFormatOptions)o metrics:(NSDictionary *)metrics views:(NSDictionary *)views {
    NSMutableArray *out = [NSMutableArray array];
    NSScanner *sc = [NSScanner scannerWithString:[f stringByReplacingOccurrencesOfString:@" " withString:@""]];
    sc.charactersToBeSkipped = nil;
    BOOL vertical = NO;
    if ([sc scanString:@"V:" intoString:NULL]) vertical = YES; else [sc scanString:@"H:" intoString:NULL];
    NSLayoutAttribute lead = vertical ? NSLayoutAttributeTop : NSLayoutAttributeLeading, trail = vertical ? NSLayoutAttributeBottom : NSLayoutAttributeTrailing,
                      size = vertical ? NSLayoutAttributeHeight : NSLayoutAttributeWidth;
    id prev = nil;           /* the item the next connection starts at (a view, or the superview) */
    BOOL prevIsSuper = NO;
    VflPred gap[16]; NSUInteger ngap = 0; BOOL pendingGap = NO, standard = NO;
    NSMutableArray *chain = [NSMutableArray array];
    NSView *superview = nil;
    for (NSString *k in views) {   /* "|" is the superview of the views in this format; the dictionary may name others */
        id v = views[k]; NSRange at = [sc.string rangeOfString:[@"[" stringByAppendingString:k]];
        unichar after = at.length && NSMaxRange(at) < sc.string.length ? [sc.string characterAtIndex:NSMaxRange(at)] : 0;
        if ((after == ']' || after == '(') && [v isKindOfClass:[NSView class]] && [v superview]) { superview = [v superview]; break; }
    }
    while (!sc.isAtEnd) {
        if ([sc scanString:@"|" intoString:NULL]) {
            if (prev) vfl_connect(out, prev, prevIsSuper, superview, YES, gap, ngap, pendingGap, standard, lead, trail);
            prev = superview; prevIsSuper = YES; pendingGap = NO; standard = NO;
        } else if ([sc scanString:@"-" intoString:NULL]) {
            pendingGap = YES; standard = YES;
            NSUInteger at = sc.scanLocation;
            ngap = vfl_preds(sc, metrics, views, gap, 16);
            if (ngap) { standard = NO; [sc scanString:@"-" intoString:NULL]; } else sc.scanLocation = at;
        } else if ([sc scanString:@"[" intoString:NULL]) {
            NSString *name = vfl_word(sc);
            id view = name ? views[name] : nil;
            VflPred sp[16]; NSUInteger nsp = 0;
            if ([sc scanString:@"(" intoString:NULL]) {
                do { if (nsp < 16 && vfl_pred(sc, metrics, views, &sp[nsp])) nsp++; } while ([sc scanString:@"," intoString:NULL]);
                [sc scanString:@")" intoString:NULL];
            }
            [sc scanString:@"]" intoString:NULL];
            if (!view) { NSLog(@"*** VFL: no view named %@ in %@", name, f); return @[]; }
            for (NSUInteger i = 0; i < nsp; i++) {
                NSLayoutConstraint *c = sp[i].view
                    ? [NSLayoutConstraint constraintWithItem:view attribute:size relatedBy:sp[i].rel toItem:sp[i].view attribute:size multiplier:1 constant:0]
                    : [NSLayoutConstraint constraintWithItem:view attribute:size relatedBy:sp[i].rel toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:sp[i].c];
                c.priority = sp[i].p;
                [out addObject:c];
            }
            if (prev) vfl_connect(out, prev, prevIsSuper, view, NO, gap, ngap, pendingGap, standard, lead, trail);
            prev = view; prevIsSuper = NO; pendingGap = NO; standard = NO;
            [chain addObject:view];
        } else { NSLog(@"*** VFL: cannot parse %@ at %lu", f, (unsigned long)sc.scanLocation); return out; }
    }
    /* options: align every view of the chain to the first on these attributes */
    for (NSLayoutAttribute a = 1; a <= 12; a++) {
        if (!(o & (1u << a)) || chain.count < 2) continue;
        NSLayoutAttribute attr = a == 11 ? NSLayoutAttributeLastBaseline : a;
        for (NSUInteger i = 1; i < chain.count; i++)
            [out addObject:[NSLayoutConstraint constraintWithItem:chain[i] attribute:attr relatedBy:NSLayoutRelationEqual toItem:chain[0] attribute:attr multiplier:1 constant:0]];
    }
    return out;
}
- (void)_mwSetActiveFlag:(BOOL)a { _active = a; }
+ (void)activateConstraints:(NSArray *)c { for (NSLayoutConstraint *k in c) k.active = YES; }
+ (void)deactivateConstraints:(NSArray *)c { for (NSLayoutConstraint *k in c) k.active = NO; }
- (void)dealloc { [_identifier release]; [super dealloc]; }
- (void)_mwRelayout {
    for (id i in @[_first ? _first : [NSNull null], _second ? _second : [NSNull null]])
        if ([i isKindOfClass:[NSView class]]) { [i setNeedsLayout:YES]; [[i superview] setNeedsLayout:YES]; }
}
- (void)setActive:(BOOL)a {
    if (a == _active) return;
    _active = a;
    NSView *v = [_first isKindOfClass:[NSView class]] ? _first : [_first isKindOfClass:[NSLayoutGuide class]] ? [_first owningView] : nil;
    if (a) [v addConstraint:self]; else [v removeConstraint:self];
    [self _mwRelayout];
}
- (void)setConstant:(CGFloat)c { if (c == _constant) return; _constant = c; [self _mwRelayout]; }
- (void)setPriority:(NSLayoutPriority)p { _priority = p; [self _mwRelayout]; }
@end
@implementation NSLayoutAnchor { @public id _item; NSLayoutAttribute _attr; }
+ (instancetype)_mw:(id)item attr:(NSLayoutAttribute)a { NSLayoutAnchor *x = [[[self alloc] init] autorelease]; x->_item = item; x->_attr = a; return x; }
- (NSLayoutConstraint *)_mwTo:(NSLayoutAnchor *)a rel:(NSLayoutRelation)r m:(CGFloat)m c:(CGFloat)c {
    return [NSLayoutConstraint constraintWithItem:_item attribute:_attr relatedBy:r toItem:a ? a->_item : nil
                                        attribute:a ? a->_attr : NSLayoutAttributeNotAnAttribute multiplier:m constant:c];
}
- (NSLayoutConstraint *)constraintEqualToAnchor:(NSLayoutAnchor *)a { return [self _mwTo:a rel:NSLayoutRelationEqual m:1 c:0]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(NSLayoutAnchor *)a { return [self _mwTo:a rel:NSLayoutRelationGreaterThanOrEqual m:1 c:0]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(NSLayoutAnchor *)a { return [self _mwTo:a rel:NSLayoutRelationLessThanOrEqual m:1 c:0]; }
- (NSLayoutConstraint *)constraintEqualToAnchor:(NSLayoutAnchor *)a constant:(CGFloat)c { return [self _mwTo:a rel:NSLayoutRelationEqual m:1 c:c]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(NSLayoutAnchor *)a constant:(CGFloat)c { return [self _mwTo:a rel:NSLayoutRelationGreaterThanOrEqual m:1 c:c]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(NSLayoutAnchor *)a constant:(CGFloat)c { return [self _mwTo:a rel:NSLayoutRelationLessThanOrEqual m:1 c:c]; }
@end
@implementation NSLayoutXAxisAnchor
- (NSLayoutConstraint *)constraintEqualToSystemSpacingAfterAnchor:(NSLayoutXAxisAnchor *)a multiplier:(CGFloat)m { return [self _mwTo:a rel:NSLayoutRelationEqual m:1 c:8 * m]; }
@end
@implementation NSLayoutYAxisAnchor
- (NSLayoutConstraint *)constraintEqualToSystemSpacingBelowAnchor:(NSLayoutYAxisAnchor *)a multiplier:(CGFloat)m { return [self _mwTo:a rel:NSLayoutRelationEqual m:1 c:8 * m]; }
@end
@implementation NSLayoutDimension
- (NSLayoutConstraint *)constraintEqualToConstant:(CGFloat)c {
    if ([_item isKindOfClass:[NSView class]]) { /* the one constraint worth honoring without a solver: a fixed size */
        NSView *v = _item; NSSize s = v.frame.size;
        if (_attr == NSLayoutAttributeWidth) s.width = c; else s.height = c;
        [v setFrameSize:s];
    }
    return [self _mwTo:nil rel:NSLayoutRelationEqual m:1 c:c];
}
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToConstant:(CGFloat)c { return [self _mwTo:nil rel:NSLayoutRelationGreaterThanOrEqual m:1 c:c]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToConstant:(CGFloat)c { return [self _mwTo:nil rel:NSLayoutRelationLessThanOrEqual m:1 c:c]; }
- (NSLayoutConstraint *)constraintEqualToAnchor:(NSLayoutDimension *)a multiplier:(CGFloat)m { return [self _mwTo:a rel:NSLayoutRelationEqual m:m c:0]; }
- (NSLayoutConstraint *)constraintEqualToAnchor:(NSLayoutDimension *)a multiplier:(CGFloat)m constant:(CGFloat)c { return [self _mwTo:a rel:NSLayoutRelationEqual m:m c:c]; }
- (NSLayoutConstraint *)constraintGreaterThanOrEqualToAnchor:(NSLayoutDimension *)a multiplier:(CGFloat)m { return [self _mwTo:a rel:NSLayoutRelationGreaterThanOrEqual m:m c:0]; }
- (NSLayoutConstraint *)constraintLessThanOrEqualToAnchor:(NSLayoutDimension *)a multiplier:(CGFloat)m { return [self _mwTo:a rel:NSLayoutRelationLessThanOrEqual m:m c:0]; }
@end
#define ANCHORS(cls) \
- (NSLayoutXAxisAnchor *)leadingAnchor { return [NSLayoutXAxisAnchor _mw:self attr:NSLayoutAttributeLeading]; } \
- (NSLayoutXAxisAnchor *)trailingAnchor { return [NSLayoutXAxisAnchor _mw:self attr:NSLayoutAttributeTrailing]; } \
- (NSLayoutXAxisAnchor *)leftAnchor { return [NSLayoutXAxisAnchor _mw:self attr:NSLayoutAttributeLeft]; } \
- (NSLayoutXAxisAnchor *)rightAnchor { return [NSLayoutXAxisAnchor _mw:self attr:NSLayoutAttributeRight]; } \
- (NSLayoutXAxisAnchor *)centerXAnchor { return [NSLayoutXAxisAnchor _mw:self attr:NSLayoutAttributeCenterX]; } \
- (NSLayoutYAxisAnchor *)topAnchor { return [NSLayoutYAxisAnchor _mw:self attr:NSLayoutAttributeTop]; } \
- (NSLayoutYAxisAnchor *)bottomAnchor { return [NSLayoutYAxisAnchor _mw:self attr:NSLayoutAttributeBottom]; } \
- (NSLayoutYAxisAnchor *)centerYAnchor { return [NSLayoutYAxisAnchor _mw:self attr:NSLayoutAttributeCenterY]; } \
- (NSLayoutDimension *)widthAnchor { return [NSLayoutDimension _mw:self attr:NSLayoutAttributeWidth]; } \
- (NSLayoutDimension *)heightAnchor { return [NSLayoutDimension _mw:self attr:NSLayoutAttributeHeight]; }
@interface NSLayoutAnchor (MW) + (instancetype)_mw:(id)item attr:(NSLayoutAttribute)a; @end
@implementation NSLayoutGuide
ANCHORS(NSLayoutGuide)
- (NSRect)frame { return _mwOwn ? _mwRect : _owningView ? (_mwSafeArea ? _owningView.safeAreaRect : _owningView.bounds) : NSZeroRect; }
- (void)dealloc { [_identifier release]; [super dealloc]; }
@end
@implementation NSView (MWAnchors)
ANCHORS(NSView)
- (NSLayoutYAxisAnchor *)firstBaselineAnchor { return [NSLayoutYAxisAnchor _mw:self attr:NSLayoutAttributeFirstBaseline]; }
- (NSLayoutYAxisAnchor *)lastBaselineAnchor { return [NSLayoutYAxisAnchor _mw:self attr:NSLayoutAttributeLastBaseline]; }
@end
@implementation NSView (NSLayoutGuideSupport)
- (void)addLayoutGuide:(NSLayoutGuide *)g {
    if (!g || g.owningView == self) return;
    [[g retain] autorelease]; [g.owningView removeLayoutGuide:g];
    objc_setAssociatedObject(self, @selector(layoutGuides), [self.layoutGuides arrayByAddingObject:g], OBJC_ASSOCIATION_RETAIN);
    g.owningView = self; g->_mwOwn = YES; self.needsLayout = YES;
}
- (void)removeLayoutGuide:(NSLayoutGuide *)g {
    if (g.owningView != self) return;
    NSMutableArray *a = [[self.layoutGuides mutableCopy] autorelease]; g.owningView = nil; [a removeObjectIdenticalTo:g];
    objc_setAssociatedObject(self, @selector(layoutGuides), a, OBJC_ASSOCIATION_RETAIN); self.needsLayout = YES;
}
- (NSArray *)layoutGuides { return objc_getAssociatedObject(self, @selector(layoutGuides)) ?: @[]; }
- (NSLayoutGuide *)safeAreaLayoutGuide {   /* one for good: constraints do not keep their items */
    NSLayoutGuide *g = objc_getAssociatedObject(self, "mw_safe"); if (g) return g;
    g = [[[NSLayoutGuide alloc] init] autorelease]; g.owningView = self; g->_mwSafeArea = YES; objc_setAssociatedObject(self, "mw_safe", g, OBJC_ASSOCIATION_RETAIN); return g;
}
- (NSLayoutGuide *)layoutMarginsGuide { return [self safeAreaLayoutGuide]; }
@end
@implementation NSAnimationContext
+ (NSAnimationContext *)currentContext { static NSAnimationContext *c; if (!c) c = [[self alloc] init]; return c; }
/* no animations: the changes apply at once, the completion runs on the next pass of the main loop */
+ (void)runAnimationGroup:(void (^)(NSAnimationContext *))changes completionHandler:(void (^)(void))done {
    if (changes) changes([self currentContext]);
    if (done) dispatch_async(dispatch_get_main_queue(), done);
}
+ (void)runAnimationGroup:(void (^)(NSAnimationContext *))changes { [self runAnimationGroup:changes completionHandler:nil]; }
+ (void)beginGrouping { } + (void)endGrouping { }
@end

/* ======================================================================= controls
 * Drawn in an approximation of the macOS appearance, light or dark. Setters that change what a control shows mark it for display. */
static NSColor *W(CGFloat a) { return [NSColor colorWithWhite:mw_dark() ? 1 : 0 alpha:mw_dark() ? a : a * 0.75]; }   /* a shade over the background */
static NSFont *cfont(NSControl *c) { return c.font ? c.font : [NSFont systemFontOfSize:[NSFont systemFontSizeForControlSize:c.controlSize]]; }
static BOOL inside(NSView *v, NSEvent *e) { return NSMouseInRect([v convertPoint:e.locationInWindow fromView:nil], v.bounds, v.isFlipped); }
static NSPoint local(NSView *v, NSEvent *e) { return [v convertPoint:e.locationInWindow fromView:nil]; }
static NSRect center_rect(NSRect b, CGFloat w, CGFloat h) { return NSMakeRect(b.origin.x + (b.size.width - w) / 2, b.origin.y + (b.size.height - h) / 2, w, h); }
#define SET_OBJ(Name, ivar, Type) - (void)set##Name:(Type)v { [v retain]; [ivar release]; ivar = v; self.needsDisplay = YES; }
#define SET_VAL(Name, ivar, Type) - (void)set##Name:(Type)v { ivar = v; self.needsDisplay = YES; }

@implementation NSCell { NSString *_title; NSAttributedString *_attributedStringValue; }
- (NSFont *)font { return _font ?: [NSFont systemFontOfSize:13]; }
- (instancetype)init { if ((self = [super init])) { _enabled = YES; _type = 1; } return self; }
- (instancetype)initTextCell:(NSString *)s { if ((self = [self init])) self.stringValue = s; return self; }
- (instancetype)initImageCell:(NSImage *)i { if ((self = [self init])) { _type = 2; self.image = i; } return self; }
- (void)dealloc { [_stringValue release]; [_title release]; [_objectValue release]; [_font release]; [_image release]; [_attributedStringValue release];
    [_formatter release]; [_representedObject release]; [_menu release]; [_keyEquivalent release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z {
    NSCell *c = [[[self class] alloc] init];
    c.objectValue = _objectValue; c.state = _state; c.font = _font; c.alignment = _alignment; c.image = _image; c.enabled = _enabled;
    c.tag = _tag; c.action = _action; c.target = _target; c.formatter = _formatter; c.lineBreakMode = _lineBreakMode; c.controlView = _controlView;
    return c;
}
/* the value: objectValue, with the string form kept in step */
- (void)setObjectValue:(id)o {
    [o retain]; [_objectValue release]; _objectValue = o;
    NSString *s = _formatter && o ? [_formatter stringForObjectValue:o] : [o isKindOfClass:[NSString class]] ? o : [o isKindOfClass:[NSAttributedString class]] ? [o string] : [o description];
    [_stringValue release]; _stringValue = [s ?: @"" copy];
    [_controlView setNeedsDisplay:YES];
}
- (void)setStringValue:(NSString *)s { self.objectValue = [[s ?: @"" copy] autorelease]; }
- (NSString *)title { return _title ?: _stringValue ?: @""; }
- (void)setTitle:(NSString *)t { [_title release]; _title = [t copy]; if (_type != 2) self.stringValue = t; }
- (NSAttributedString *)attributedStringValue { return _attributedStringValue ?: [[[NSAttributedString alloc] initWithString:self.stringValue ?: @""] autorelease]; }
- (void)setAttributedStringValue:(NSAttributedString *)a { [_attributedStringValue release]; _attributedStringValue = [a copy]; self.stringValue = a.string; }
- (int)intValue { return [_objectValue respondsToSelector:@selector(intValue)] ? [_objectValue intValue] : 0; }
- (void)setIntValue:(int)v { self.objectValue = @(v); }
- (NSInteger)integerValue { return [_objectValue respondsToSelector:@selector(integerValue)] ? [_objectValue integerValue] : 0; }
- (void)setIntegerValue:(NSInteger)v { self.objectValue = @(v); }
- (float)floatValue { return [_objectValue respondsToSelector:@selector(floatValue)] ? [_objectValue floatValue] : 0; }
- (void)setFloatValue:(float)v { self.objectValue = @(v); }
- (double)doubleValue { return [_objectValue respondsToSelector:@selector(doubleValue)] ? [_objectValue doubleValue] : 0; }
- (void)setDoubleValue:(double)v { self.objectValue = @(v); }
- (BOOL)boolValue { return [_objectValue respondsToSelector:@selector(boolValue)] && [_objectValue boolValue]; }
- (void)setNextState { self.state = _state == NSControlStateValueOn ? NSControlStateValueOff : NSControlStateValueOn; }
- (NSInteger)nextState { return _state == NSControlStateValueOn ? NSControlStateValueOff : NSControlStateValueOn; }
- (BOOL)acceptsFirstResponder { return _enabled && !_refusesFirstResponder; }
- (NSInteger)interiorBackgroundStyle { return _backgroundStyle; }
- (NSSize)cellSize { return [self cellSizeForBounds:NSMakeRect(0, 0, 1e5, 1e5)]; }
- (NSSize)cellSizeForBounds:(NSRect)r {
    if (_type == 2 && _image) return _image.size;
    NSSize t = mw_text_size(self.stringValue, _font ?: [NSFont systemFontOfSize:13]);
    return NSMakeSize(ceil(t.width) + 4, ceil(t.height) + 2);
}
- (NSRect)drawingRectForBounds:(NSRect)r { return NSInsetRect(r, 2, 0); }
- (NSRect)titleRectForBounds:(NSRect)r { return [self drawingRectForBounds:r]; }
- (NSRect)imageRectForBounds:(NSRect)r { return r; }
- (void)drawWithFrame:(NSRect)f inView:(NSView *)v { [self drawInteriorWithFrame:f inView:v]; }
- (void)drawInteriorWithFrame:(NSRect)f inView:(NSView *)v {
    if (_type == 2 || ([_objectValue isKindOfClass:[NSImage class]])) { mw_draw_image(_image ?: _objectValue, [self imageRectForBounds:f], nil, _enabled ? 1 : 0.5); return; }
    NSColor *c = [self respondsToSelector:@selector(textColor)] ? [(id)self textColor] : nil;
    if (!c) c = _enabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor];
    mw_draw_text_in(self.stringValue, [self titleRectForBounds:f], _font ?: [NSFont systemFontOfSize:13], c, _alignment, _lineBreakMode ?: NSLineBreakByTruncatingTail, _wraps, YES);
}
- (void)highlight:(BOOL)f withFrame:(NSRect)r inView:(NSView *)v { _highlighted = f; [v setNeedsDisplay:YES]; }
- (BOOL)trackMouse:(NSEvent *)e inRect:(NSRect)r ofView:(NSView *)v untilMouseUp:(BOOL)u { return YES; }
- (NSRect)expansionFrameWithFrame:(NSRect)f inView:(NSView *)v { return NSZeroRect; }
- (NSUInteger)hitTestForEvent:(NSEvent *)e inRect:(NSRect)r ofView:(NSView *)v { return 1; }
- (void)resetCursorRect:(NSRect)r inView:(NSView *)v {}
- (void)endEditing:(NSText *)t {}
- (void)drawFocusRingMaskWithFrame:(NSRect)f inView:(NSView *)v {}
- (NSRect)focusRingMaskBoundsForFrame:(NSRect)f inView:(NSView *)v { return f; }
@end
@implementation NSControl
- (NSCell *)_mwOwnCell { return _cell; }
+ (Class)cellClass { return [NSCell class]; }
+ (void)setCellClass:(Class)c { }
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _enabled = YES; _stringValue = @""; } return self; }
- (void)dealloc { [_stringValue release]; [_attributedStringValue release]; [_objectValue release]; [_font release]; [_formatter release]; [_cell release]; [super dealloc]; }
- (void)setStringValue:(NSString *)s {
    s = [[s ? s : @"" copy] autorelease];
    if ([s isEqualToString:_stringValue] && [_objectValue isEqual:s]) return;
    [_stringValue release]; _stringValue = [s retain]; [_objectValue release]; _objectValue = [s retain];
    [self invalidateIntrinsicContentSize]; self.needsDisplay = YES;
}
- (void)setAttributedStringValue:(NSAttributedString *)s { [_attributedStringValue release]; _attributedStringValue = [s copy]; self.stringValue = s.string; }
- (void)setObjectValue:(id)o { [o retain]; [_objectValue release]; _objectValue = o; [_stringValue release]; _stringValue = [((_formatter && o ? [_formatter stringForObjectValue:o] : nil) ?: [o description] ?: @"") copy]; self.needsDisplay = YES; }
- (int)intValue { return [_stringValue intValue]; }
- (void)setIntValue:(int)v { self.stringValue = [NSString stringWithFormat:@"%d", v]; }
- (NSInteger)integerValue { return [_stringValue integerValue]; }
- (void)setIntegerValue:(NSInteger)v { self.stringValue = [NSString stringWithFormat:@"%ld", (long)v]; }
- (float)floatValue { return [_stringValue floatValue]; }
- (void)setFloatValue:(float)v { self.stringValue = [NSString stringWithFormat:@"%.9g", v]; }
- (double)doubleValue { return [_stringValue doubleValue]; }
- (void)setDoubleValue:(double)v { self.stringValue = [NSString stringWithFormat:@"%.17g", v]; }
@synthesize font = _font;
- (NSFont *)font { return _font ?: [NSFont systemFontOfSize:13]; }   /* a control always has one */
- (void)setFont:(NSFont *)f { [f retain]; [_font release]; _font = f; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (void)setControlSize:(NSControlSize)s { _controlSize = s; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
SET_VAL(Enabled, _enabled, BOOL)
SET_VAL(Highlighted, _highlighted, BOOL)
SET_VAL(Alignment, _alignment, NSTextAlignment)
SET_VAL(LineBreakMode, _lineBreakMode, NSLineBreakMode)
- (BOOL)sendAction:(SEL)a to:(id)t { if (a == _action) mw_store_control(self); return a ? [NSApp sendAction:a to:t from:self] : NO; }
- (void)performClick:(id)s { if (_enabled) [self sendAction:_action to:_target]; }
- (void)sizeToFit { NSSize s = [self intrinsicContentSize]; if (s.width > 0 && s.height > 0) [self setFrameSize:s]; }
- (NSSize)sizeThatFits:(NSSize)s { return [self intrinsicContentSize]; }
- (void)takeStringValueFrom:(id)s { self.stringValue = [s stringValue]; }
- (void)takeIntValueFrom:(id)s { self.intValue = [s intValue]; }
- (void)takeDoubleValueFrom:(id)s { self.doubleValue = [s doubleValue]; }
/* pressed while the mouse is down inside; a click is a release inside */
- (void)mouseDown:(NSEvent *)e { if (_enabled) self.highlighted = YES; }
- (void)mouseDragged:(NSEvent *)e { if (_enabled && inside(self, e) != _highlighted) self.highlighted = !_highlighted; }
- (void)mouseUp:(NSEvent *)e { self.highlighted = NO; if (inside(self, e)) [self performClick:self]; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (NSText *)currentEditor { return nil; }
- (BOOL)abortEditing { return NO; }
- (void)validateEditing { }
- (void)endEditing:(NSText *)t { }
@end

@implementation NSButton { NSButtonType _type; }
+ (instancetype)buttonWithTitle:(NSString *)t target:(id)tg action:(SEL)a {
    NSButton *b = [[[self alloc] initWithFrame:NSZeroRect] autorelease];
    b.title = t; b.target = tg; b.action = a; b.bezelStyle = NSBezelStyleRounded; [b sizeToFit];
    return b;
}
+ (instancetype)buttonWithImage:(NSImage *)i target:(id)tg action:(SEL)a { NSButton *b = [self buttonWithTitle:@"" target:tg action:a]; b.image = i; [b sizeToFit]; return b; }
+ (instancetype)buttonWithTitle:(NSString *)t image:(NSImage *)i target:(id)tg action:(SEL)a { NSButton *b = [self buttonWithTitle:t target:tg action:a]; b.imagePosition = NSImageLeading; b.image = i; [b sizeToFit]; return b; }
+ (instancetype)checkboxWithTitle:(NSString *)t target:(id)tg action:(SEL)a { NSButton *b = [self buttonWithTitle:t target:tg action:a]; [b setButtonType:NSButtonTypeSwitch]; [b sizeToFit]; return b; }
+ (instancetype)radioButtonWithTitle:(NSString *)t target:(id)tg action:(SEL)a { NSButton *b = [self buttonWithTitle:t target:tg action:a]; [b setButtonType:NSButtonTypeRadio]; [b sizeToFit]; return b; }
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _title = @"Button"; _bordered = YES; _keyEquivalent = @""; _keyEquivalentModifierMask = 0; } return self; }
- (void)dealloc {
    [_title release]; [_alternateTitle release]; [_keyEquivalent release]; [_attributedTitle release]; [_image release]; [_alternateImage release];
    [_bezelColor release]; [_contentTintColor release]; [super dealloc];
}
- (NSInteger)_mwButtonType { return (NSInteger)_type; }
- (void)setButtonType:(NSButtonType)t { _type = t; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (void)setTitle:(NSString *)t { [_title release]; _title = [t ? t : @"" copy]; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (void)setAttributedTitle:(NSAttributedString *)t { [_attributedTitle release]; _attributedTitle = [t copy]; self.title = t.string; }
/* a button without a place for an image shows only the image it is given */
- (void)setImage:(NSImage *)i { if (i && _imagePosition == NSNoImage && ![self _mwCheck]) _imagePosition = NSImageOnly; [i retain]; [_image release]; _image = i; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
SET_OBJ(ContentTintColor, _contentTintColor, NSColor *)
SET_OBJ(BezelColor, _bezelColor, NSColor *)
SET_VAL(State, _state, NSControlStateValue)
SET_VAL(Bordered, _bordered, BOOL)
SET_VAL(Transparent, _transparent, BOOL)
SET_VAL(ImagePosition, _imagePosition, NSInteger)
- (NSString *)stringValue { return [NSString stringWithFormat:@"%ld", (long)_state]; }
- (NSInteger)integerValue { return _state; }
- (int)intValue { return (int)_state; }
- (void)setIntValue:(int)v { self.state = v; }
- (void)setIntegerValue:(NSInteger)v { self.state = v; }
- (void)setNextState {
    if (_type == NSButtonTypeSwitch || _type == NSButtonTypePushOnPushOff || _type == NSButtonTypeToggle || _type == NSButtonTypeOnOff)
        self.state = (_allowsMixedState && _state == NSControlStateValueOff) ? NSControlStateValueMixed : _state == NSControlStateValueOn ? NSControlStateValueOff : NSControlStateValueOn;
    else if (_type == NSButtonTypeRadio) {
        self.state = NSControlStateValueOn;
        /* radio buttons with the same action in the same superview form a group */
        for (NSView *v in self.superview.subviews)
            if (v != self && [v isKindOfClass:[NSButton class]] && ((NSButton *)v)->_type == NSButtonTypeRadio && ((NSButton *)v).action == self.action) ((NSButton *)v).state = NSControlStateValueOff;
    }
}
- (void)performClick:(id)s { if (!self.isEnabled) return; [self setNextState]; [super performClick:s]; }
- (void)highlight:(BOOL)f { self.highlighted = f; }
- (BOOL)validateUserInterfaceItem:(id)i { return YES; }
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    if (![_keyEquivalent length] || !self.isEnabled || self.isHiddenOrHasHiddenAncestor) return NO;
    NSEventModifierFlags m = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption);
    NSString *c = e.charactersIgnoringModifiers; if ([c isEqualToString:@"\003"]) c = @"\r";   /* the Enter of the keypad */
    if (![c isEqualToString:_keyEquivalent] || m != (_keyEquivalentModifierMask & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption))) return NO;
    [self performClick:self];
    return YES;
}
- (BOOL)_mwCheck { return _type == NSButtonTypeSwitch || _type == NSButtonTypeRadio; }
- (NSSize)intrinsicContentSize {
    NSSize t = [_title length] && !(_image && _imagePosition == NSImageOnly) ? text_size(_title, cfont(self)) : NSZeroSize;
    if ([self _mwCheck]) return NSMakeSize(ceil(t.width) + 22, 18);
    CGFloat iw = _image ? fmax(_image.size.width, 16) : 0, gap = iw > 0 && t.width > 0 ? 4 : 0;
    CGFloat h = self.controlSize == NSControlSizeSmall ? 19 : self.controlSize == NSControlSizeMini ? 16 : 21;
    if (_image && t.width > 0 && (_imagePosition == NSImageAbove || _imagePosition == NSImageBelow))
        return NSMakeSize(ceil(fmax(iw, t.width)) + 10, ceil(_image.size.height + t.height) + 6);
    if (!_bordered && _image && !t.width) return NSMakeSize(iw + 4, fmax(_image.size.height, 16) + 4);
    return NSMakeSize(ceil(iw + gap + t.width) + (t.width > 0 ? 24 : 10), h);
}
- (void)drawRect:(NSRect)r {
    if (_transparent) return;
    NSRect b = self.bounds;
    BOOL en = self.isEnabled, on = _state == NSControlStateValueOn;
    NSFont *f = cfont(self);
    NSColor *text = en ? [NSColor labelColor] : [NSColor disabledControlTextColor];
    if ([self _mwCheck]) {
        NSRect box = NSMakeRect(b.origin.x + 1, b.origin.y + (b.size.height - 14) / 2, 14, 14);
        BOOL filled = on || _state == NSControlStateValueMixed;
        if (_type == NSButtonTypeRadio) {
            NSBezierPath *o = [NSBezierPath bezierPathWithOvalInRect:box];
            [(filled ? [NSColor controlAccentColor] : (mw_glass_on() || !mw_dark()) && !self.isHighlighted ? mw_glass_paper() : W(self.isHighlighted ? 0.3 : 0.15)) setFill]; [o fill];
            if (!filled) { [W(0.3) setStroke]; o.lineWidth = 1; [o stroke]; }
            else { [[NSColor whiteColor] setFill]; [[NSBezierPath bezierPathWithOvalInRect:center_rect(box, 6, 6)] fill]; }
        } else {
            mw_fill_round(box, 3.5, filled ? [NSColor controlAccentColor] : (mw_glass_on() || !mw_dark()) && !self.isHighlighted ? mw_glass_paper() : W(self.isHighlighted ? 0.3 : 0.15));
            if (!filled) mw_stroke_round(box, 3.5, 1, W(0.3));
            [[NSColor whiteColor] setStroke];
            NSBezierPath *p = [NSBezierPath bezierPath];
            p.lineWidth = 2; p.lineCapStyle = NSLineCapStyleRound; p.lineJoinStyle = NSLineJoinStyleRound;
            BOOL up = !self.isFlipped;
            CGFloat x = box.origin.x, y = box.origin.y, k = up ? 1 : -1, y0 = up ? y : NSMaxY(box);
            if (_state == NSControlStateValueMixed) { [p moveToPoint:NSMakePoint(x + 3.5, y + 7)]; [p lineToPoint:NSMakePoint(x + 10.5, y + 7)]; [p stroke]; }
            else if (on) {
                [p moveToPoint:NSMakePoint(x + 3.5, y0 + k * 7.5)]; [p lineToPoint:NSMakePoint(x + 6, y0 + k * 4.5)]; [p lineToPoint:NSMakePoint(x + 10.5, y0 + k * 10)];
                [p stroke];
            }
        }
        mw_draw_text_in(_title, NSMakeRect(b.origin.x + 20, b.origin.y, fmax(0, b.size.width - 20), b.size.height), f, text, NSTextAlignmentLeft,
                        NSLineBreakByTruncatingTail, NO, YES);
        return;
    }
    if (_bezelStyle == NSBezelStyleDisclosure) {   /* a triangle: to the right, or down when it is open */
        NSRect t = center_rect(b, 12, 12);
        mw_draw_image([NSImage imageWithSystemSymbolName:on ? @"chevron.down" : @"chevron.right" accessibilityDescription:nil], t, text, 1);
        return;
    }
    if (_bezelStyle == NSBezelStyleRoundedDisclosure) {
        mw_bezel(center_rect(b, fmin(b.size.width, 21), fmin(b.size.height, 21)), 5, W(0.2), NO, self.isHighlighted);
        mw_draw_image([NSImage imageWithSystemSymbolName:on ? @"chevron.up" : @"chevron.down" accessibilityDescription:nil], center_rect(b, 11, 11), text, 1);
        return;
    }
    CGFloat ch = fmin(b.size.height, self.controlSize == NSControlSizeMini ? 16 : self.controlSize == NSControlSizeSmall ? 19 : 22);
    NSRect bezel = _bordered ? NSInsetRect(center_rect(b, b.size.width, ch), 1, 0) : b;
    if (_bordered) {
        BOOL deflt = [_keyEquivalent isEqualToString:@"\r"];
        BOOL toggled = on && (_type == NSButtonTypePushOnPushOff || _type == NSButtonTypeToggle || _type == NSButtonTypeOnOff);
        NSColor *fill = deflt ? [NSColor controlAccentColor] : _bezelColor ? _bezelColor : W(toggled ? 0.32 : 0.2);
        if (mw_in_pill(self)) { if (toggled || self.isHighlighted) mw_fill_round(center_rect(b, fmax(b.size.width, 26), 26), 13, W(0.12)); }   /* the toolbar draws its glass */
        else mw_bezel(bezel, fmin(5, ch / 2), en ? fill : W(0.1), en && (deflt || _bezelColor || toggled), self.isHighlighted);
        if (deflt && en) text = [NSColor whiteColor];   /* on the accent color */
    } else if (self.isHighlighted) text = [text colorWithAlphaComponent:text.alphaComponent * 0.6];
    NSColor *content = _contentTintColor ? (en ? _contentTintColor : [_contentTintColor colorWithAlphaComponent:0.3]) : text;
    NSString *title = _imagePosition == NSImageOnly ? @"" : _title;
    CGFloat tw = [title length] ? text_size(title, f).width : 0;
    NSSize is = _image ? _image.size : NSZeroSize;
    if (_image && [_image respondsToSelector:@selector(_mwSymbol)] && [(id)_image _mwSymbol]) { /* symbols scale with the control */
        CGFloat side = fmin(fmin(bezel.size.width, bezel.size.height) - 4, f.pointSize * 1.3);
        is = NSMakeSize(side, side);
    }
    CGFloat gap = _image && tw > 0 ? 4 : 0, total = is.width + gap + tw, x = bezel.origin.x + (bezel.size.width - total) / 2;
    NSRect ir = NSMakeRect(round(x), bezel.origin.y + (bezel.size.height - is.height) / 2, is.width, is.height), tr = NSMakeRect(x + is.width + gap, bezel.origin.y, tw + 1, bezel.size.height);
    if (_image && tw > 0) {
        BOOL above = _imagePosition == NSImageAbove;
        if (_imagePosition == NSImageRight || _imagePosition == NSImageTrailing) { tr.origin.x = x; ir.origin.x = round(x + tw + gap); }
        else if (above || _imagePosition == NSImageBelow || _imagePosition == NSImageOverlaps) {   /* one over the other, both in the middle */
            CGFloat th = text_size(title, f).height, y = b.origin.y + (b.size.height - is.height - th) / 2;
            BOOL first = above == self.isFlipped;   /* the image has the lower y */
            ir.origin.x = round(NSMidX(b) - is.width / 2); tr.origin.x = NSMidX(b) - tw / 2;
            if (_imagePosition != NSImageOverlaps) { ir.origin.y = first ? y : y + th; tr.origin.y = first ? y + is.height : y; tr.size.height = th; }
        }
    }
    if (_image) mw_draw_image(_image, ir, content, 1);
    if (tw > 0) mw_draw_text_in(title, tr, f, content, NSTextAlignmentLeft, NSLineBreakByClipping, NO, YES);
}
@end

static NSString *mw_dots(NSUInteger n) { return [@"" stringByPaddingToLength:n withString:@"•" startingAtIndex:0]; }
/* A text field edits through its window's field editor, a text view laid over its text, as AppKit does: the first
 * responder while typing is that text view, and the field is its delegate. */
/* text is drawn centered in the height the control asks for */
static CGFloat text_pad(NSControl *c, CGFloat h, CGFloat *a, CGFloat *d) { mw_font_metrics(cfont(c), a, d); return fmax(0, (h - *a - *d) / 2); }
#define BASELINES(height) \
- (CGFloat)firstBaselineOffsetFromTop { CGFloat a, d, p = text_pad(self, height, &a, &d); return p + a; } \
- (CGFloat)lastBaselineOffsetFromBottom { CGFloat a, d, p = text_pad(self, height, &a, &d); return p + d; } \
- (CGFloat)baselineOffsetFromBottom { return [self lastBaselineOffsetFromBottom]; }
@implementation NSButton (MWBaselines)
BASELINES(self.intrinsicContentSize.height)
@end
/* the cell of a field made without one: what is set on it is set on the field, which does the drawing */
@interface NSTextField (MWCell) - (NSRect)_mwTextArea; - (void)_mwPost:(NSNotificationName)n to:(SEL)s movement:(NSNumber *)m; - (NSSize)_mwTextSizeWithin:(CGFloat)w; - (BOOL)_mwWrapping; - (void)_mwSetWraps:(BOOL)w; @end
@interface _MWFieldCell : NSTextFieldCell @end
@implementation _MWFieldCell
#define F ((NSTextField *)self.controlView)
#define VIA(type, get, set) - (type)get { return [F get]; } - (void)set:(type)v { [F set:v]; }
VIA(NSString *, stringValue, setStringValue) VIA(NSAttributedString *, attributedStringValue, setAttributedStringValue) VIA(id, objectValue, setObjectValue) VIA(NSFont *, font, setFont) VIA(NSTextAlignment, alignment, setAlignment) VIA(NSLineBreakMode, lineBreakMode, setLineBreakMode) VIA(BOOL, usesSingleLineMode, setUsesSingleLineMode)
VIA(NSColor *, textColor, setTextColor) VIA(NSColor *, backgroundColor, setBackgroundColor) VIA(BOOL, drawsBackground, setDrawsBackground) VIA(BOOL, isEditable, setEditable) VIA(BOOL, isSelectable, setSelectable) VIA(BOOL, isBordered, setBordered) VIA(BOOL, isBezeled, setBezeled) VIA(BOOL, isEnabled, setEnabled) VIA(id, formatter, setFormatter)
VIA(NSString *, placeholderString, setPlaceholderString) VIA(NSAttributedString *, placeholderAttributedString, setPlaceholderAttributedString)
- (BOOL)wraps { return [F _mwWrapping]; } - (void)setWraps:(BOOL)w { [F _mwSetWraps:w]; } - (BOOL)isScrollable { return ![F _mwWrapping]; } - (void)setScrollable:(BOOL)f { if (f) [F _mwSetWraps:NO]; }
- (NSSize)cellSizeForBounds:(NSRect)r { return [F _mwTextSizeWithin:[F _mwWrapping] && r.size.width < 1e5 ? r.size.width : 0]; }
#undef F
@end
/* the same, as the kind of cell that the field's class has */
static Class mw_linked_cell(Class base) {
    if (base == [NSTextFieldCell class]) return [_MWFieldCell class]; char n[64]; snprintf(n, sizeof n, "_MWLinked%s", class_getName(base)); Class k = objc_getClass(n); if (k) return k;
    k = objc_allocateClassPair(base, n, 0); unsigned c = 0; Method *m = class_copyMethodList([_MWFieldCell class], &c); for (unsigned i = 0; i < c; i++) class_addMethod(k, method_getName(m[i]), method_getImplementation(m[i]), method_getTypeEncoding(m[i])); free(m); objc_registerClassPair(k); return k;
}
@implementation NSTextField { BOOL _mwWraps, _began, _committing; NSTextView *_editor; }
- (NSCell *)cell {
    if ([super cell]) return [super cell]; NSCell *c = [[[mw_linked_cell([self isKindOfClass:[NSSearchField class]] ? [NSSearchFieldCell class] : [self isKindOfClass:[NSSecureTextField class]] ? [NSSecureTextFieldCell class] : [self isKindOfClass:NSClassFromString(@"NSComboBox")] ? [NSComboBoxCell class] : [NSTextFieldCell class]) alloc] init] autorelease];
    c.controlView = self; super.cell = c; return c;
}
+ (instancetype)labelWithString:(NSString *)s {
    NSTextField *f = [[[self alloc] initWithFrame:NSZeroRect] autorelease];
    f.stringValue = s; f.editable = NO; f.selectable = NO; f.bezeled = NO; f.bordered = NO; f.drawsBackground = NO; [f sizeToFit];
    return f;
}
+ (instancetype)wrappingLabelWithString:(NSString *)s { NSTextField *f = [self labelWithString:s]; f.selectable = YES; f->_mwWraps = YES; return f; }
+ (instancetype)labelWithAttributedString:(NSAttributedString *)s { NSTextField *f = [self labelWithString:s.string]; f.attributedStringValue = s; return f; }
+ (instancetype)textFieldWithString:(NSString *)s {
    NSTextField *f = [[[self alloc] initWithFrame:NSZeroRect] autorelease];
    f.stringValue = s; f.editable = YES; f.selectable = YES; f.bezeled = YES; f.drawsBackground = YES;
    [f setFrameSize:NSMakeSize(96, 21)];
    return f;
}
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _editable = YES; _selectable = YES; _bezeled = YES; } return self; }
- (void)dealloc { if ([super cell].controlView == self) [super cell].controlView = nil; [self _mwDropEditor]; [_placeholderString release]; [_placeholderAttributedString release]; [_textColor release]; [_backgroundColor release]; [super dealloc]; }
SET_OBJ(TextColor, _textColor, NSColor *)
SET_OBJ(BackgroundColor, _backgroundColor, NSColor *)
SET_VAL(DrawsBackground, _drawsBackground, BOOL)
SET_VAL(Bezeled, _bezeled, BOOL)
SET_VAL(Bordered, _bordered, BOOL)
- (void)setPlaceholderString:(NSString *)s { [_placeholderString release]; _placeholderString = [s copy]; self.needsDisplay = YES; }
- (void)_mwSetWraps:(BOOL)w { _mwWraps = w; }
- (NSString *)_mwShownString { return self.stringValue; }
/* a field to type in is as wide as it is given, whatever its text */
- (NSSize)intrinsicContentSize { NSSize s = [self _mwTextSize]; if (_editable && (_bezeled || _bordered)) s.width = -1; return s; }
- (void)sizeToFit { [self setFrameSize:[self _mwTextSize]]; }
- (NSSize)sizeThatFits:(NSSize)s { return [self _mwWrapping] && s.width > 4 && s.width < 1e5 ? [self _mwTextSizeWithin:s.width] : [self _mwTextSize]; }
- (BOOL)_mwWrapping { return _mwWraps || (_maximumNumberOfLines != 1 && _preferredMaxLayoutWidth > 0); }
- (NSSize)_mwTextSize {
    /* a wrapping label without preferredMaxLayoutWidth wraps at the width layout gave it (Auto Layout's automatic width) */
    CGFloat maxw = _preferredMaxLayoutWidth > 0 ? _preferredMaxLayoutWidth : _mwWraps && self.frame.size.width > 4 ? self.frame.size.width : 0;
    return [self _mwTextSizeWithin:maxw];
}
- (NSSize)_mwTextSizeWithin:(CGFloat)maxw {
    NSFont *f = cfont(self);
    NSSize t = [self _mwWrapping] || maxw > 0 ? mw_text_size_wrapped(self.stringValue, f, maxw - 4) : text_size(self.stringValue, f);
    if (maxw > 0 && _preferredMaxLayoutWidth <= 0) t.width = fmin(t.width, maxw - 4);
    CGFloat line = text_size(@"X", f).height;
    if (![self.stringValue length]) t.height = line; else if (_maximumNumberOfLines > 0) t.height = fmin(t.height, ceil(line * _maximumNumberOfLines));
    return _bezeled || _bordered ? NSMakeSize(fmax(ceil(t.width) + 8, 40), ceil(t.height) + 5) : NSMakeSize(ceil(t.width) + 4, ceil(t.height));
}
BASELINES(text_size(@"X", cfont(self)).height + (_bezeled || _bordered ? 5 : 0))
- (BOOL)acceptsFirstResponder { return (_editable || _selectable) && self.isEnabled; }
- (BOOL)becomeFirstResponder { self.needsDisplay = YES; return YES; }
- (BOOL)resignFirstResponder { self.needsDisplay = YES; return YES; }
- (void)selectText:(id)s { if ([self acceptsFirstResponder] && [self.window makeFirstResponder:self]) [_editor selectAll:nil]; }
- (BOOL)validateUserInterfaceItem:(id)i { return YES; }
/* the click that starts the editing also puts the caret (or the selection) where it is */
- (void)mouseDown:(NSEvent *)e {
    if (![self acceptsFirstResponder]) { [self.nextResponder mouseDown:e]; return; }   /* a label: what is under it takes the click (a table's row) */
    if ([self.window makeFirstResponder:self]) [_editor mouseDown:e];
}
- (void)mouseDragged:(NSEvent *)e { if ([self acceptsFirstResponder]) [_editor mouseDragged:e]; else [self.nextResponder mouseDragged:e]; }
- (void)mouseUp:(NSEvent *)e { if (![self acceptsFirstResponder]) [self.nextResponder mouseUp:e]; }

- (NSRect)_mwTextArea { return _bezeled || _bordered ? NSInsetRect(self.bounds, 4, 1) : NSInsetRect(self.bounds, 2, 0); }
- (NSRect)_mwEditorFrame {
    NSRect t = [self _mwTextArea];
    if ([self _mwWrapping]) return t;
    CGFloat a, d; mw_font_metrics(cfont(self), &a, &d);   /* one line, centered as drawRect: draws it */
    CGFloat h = fmin(ceil(a + d), t.size.height);
    return NSMakeRect(t.origin.x, t.origin.y + floor((t.size.height - h) / 2), t.size.width, h);
}
- (void)setFrameSize:(NSSize)s { [super setFrameSize:s]; if (_editor) _editor.frame = [self _mwEditorFrame]; }
- (void)_mwBeginEditing {
    NSTextView *t = (NSTextView *)[self.window fieldEditor:YES forObject:self];
    if (![t isKindOfClass:[NSTextView class]] || _editor) return;
    t.delegate = nil;
    [t _mwEditorForSingleLine:![self _mwWrapping] secure:[self isKindOfClass:[NSSecureTextField class]] alignment:self.alignment];
    t.editable = _editable; t.selectable = YES; t.textContainer.lineFragmentPadding = 0;
    t.string = @"";
    t.typingAttributes = @{NSFontAttributeName: cfont(self), NSForegroundColorAttributeName: _textColor ?: (_bezeled || _bordered) ? [NSColor textColor] : [NSColor labelColor]};
    t.frame = [self _mwEditorFrame];
    t.string = self.stringValue;
    _editor = [t retain]; _began = NO;
    [self addSubview:t];
    t.delegate = (id)self;
    if (![self.window makeFirstResponder:t]) { [self _mwDropEditor]; return; }
    [t selectAll:nil];   /* as with Tab; a click moves the caret right after */
    self.needsDisplay = YES;
}
- (void)_mwDropEditor {
    NSTextView *t = _editor; _editor = nil;
    if (!t) return;
    if ((id)t.delegate == self) t.delegate = nil;
    if (t.superview == self) [t removeFromSuperview];
    [t release];
}
- (NSText *)currentEditor { return (NSText *)_editor; }
- (void)validateEditing { if (_editor && self.formatter) [self _mwCommit]; }
- (BOOL)abortEditing {
    if (!_editor) return NO;
    [self _mwDropEditor];   /* the window itself gets the keys */
    self.needsDisplay = YES;
    return YES;
}
- (void)endEditing:(NSText *)t { if (t == (id)_editor) [self.window makeFirstResponder:nil]; }
- (void)_mwPost:(NSNotificationName)n to:(SEL)s movement:(NSNumber *)m {
    NSMutableDictionary *u = [NSMutableDictionary dictionary];
    if (_editor) u[@"NSFieldEditor"] = _editor;
    if (m) u[@"NSTextMovement"] = m;
    NSNotification *x = [NSNotification notificationWithName:n object:self userInfo:u];
    if ([(id)self.delegate respondsToSelector:s]) [(id)self.delegate performSelector:s withObject:x];
    [[NSNotificationCenter defaultCenter] postNotification:x];
}
/* the editor's text becomes the field's value (through its formatter, when it has one that reads it) */
- (void)_mwCommit {
    NSString *s = [[_editor.string copy] autorelease];
    id v = nil;
    _committing = YES;
    if (self.formatter && [self.formatter getObjectValue:&v forString:s errorDescription:NULL]) self.objectValue = v;
    else if (![s isEqualToString:self.stringValue]) self.stringValue = s;
    _committing = NO;
}
- (void)setStringValue:(NSString *)s {
    [super setStringValue:s];
    if (_editor && !_committing && ![_editor.string isEqualToString:self.stringValue]) _editor.string = self.stringValue;
}
- (void)setObjectValue:(id)o {
    [super setObjectValue:o];
    if (_editor && !_committing && ![_editor.string isEqualToString:self.stringValue]) _editor.string = self.stringValue;
}
/* the field editor's delegate */
- (BOOL)textShouldBeginEditing:(NSText *)t { return ![(id)self.delegate respondsToSelector:@selector(control:textShouldBeginEditing:)] || [(id)self.delegate control:self textShouldBeginEditing:t]; }
- (BOOL)textShouldEndEditing:(NSText *)t { return ![(id)self.delegate respondsToSelector:@selector(control:textShouldEndEditing:)] || [(id)self.delegate control:self textShouldEndEditing:t]; }
- (void)textDidBeginEditing:(NSNotification *)n { }
- (void)textDidChange:(NSNotification *)n {
    if (!_began) { _began = YES; [self _mwPost:NSControlTextDidBeginEditingNotification to:@selector(controlTextDidBeginEditing:) movement:nil]; }
    if (!self.formatter) [self _mwCommit];
    [self _mwPost:NSControlTextDidChangeNotification to:@selector(controlTextDidChange:) movement:nil];
    if (mw_binding_continuous(self)) mw_store_control(self);
    if ([self isKindOfClass:[NSSearchField class]]) [self sendAction:self.action to:self.target];   /* a search field searches while one types */
}
- (void)textDidEndEditing:(NSNotification *)n {
    if (!_editor) return;
    if (_editable) {
        [self _mwCommit]; mw_store_control(self);
        [self _mwPost:NSControlTextDidEndEditingNotification to:@selector(controlTextDidEndEditing:) movement:n.userInfo[@"NSTextMovement"]];
    }
    [self _mwDropEditor];
    _began = NO; self.needsDisplay = YES;
}
- (BOOL)textView:(NSTextView *)t doCommandBySelector:(SEL)s {
    if ([(id)self.delegate respondsToSelector:@selector(control:textView:doCommandBySelector:)] && [(id)self.delegate control:self textView:t doCommandBySelector:s]) return YES;
    if (s == @selector(insertNewline:)) {   /* the value is done: the action, and the text selected for the next one */
        if (!_editable) return YES;
        [[self retain] autorelease];
        [self _mwCommit];
        [self _mwPost:NSControlTextDidEndEditingNotification to:@selector(controlTextDidEndEditing:) movement:@0x10 /* NSReturnTextMovement */];
        _began = NO;
        if (![self sendAction:self.action to:self.target] && [NSApp currentEvent].type == NSEventTypeKeyDown) [self.window performKeyEquivalent:[NSApp currentEvent]];   /* the default button */
        [_editor selectAll:nil];
        return YES;
    }
    if (s == @selector(cancelOperation:)) {
        if ([self isKindOfClass:[NSSearchField class]] && [t.string length]) { [t selectAll:nil]; [t deleteBackward:nil]; }
        else if ([NSApp currentEvent].type != NSEventTypeKeyDown || ![self.window performKeyEquivalent:[NSApp currentEvent]]) [self.nextResponder doCommandBySelector:s];   /* closes a popover or a panel that wants it */
        return YES;
    }
    return NO;
}
/* called by an app on the field itself, not on its editor */
- (void)insertText:(id)s { if ([self acceptsFirstResponder] && [self.window makeFirstResponder:self]) { [_editor moveToEndOfDocument:nil]; [_editor insertText:s]; } }
- (void)drawRect:(NSRect)r {
    NSRect b = self.bounds;
    BOOL en = self.isEnabled, field = _bezeled || _bordered;
    if (field) {
        CGFloat q = !_bezeled ? 0 : !mw_glass_on() ? 4 : [self isKindOfClass:[NSSearchField class]] ? fmin(b.size.height, 30) / 2 : 7;
        mw_fill_round(b, q, _drawsBackground ? (_backgroundColor ? _backgroundColor : [NSColor textBackgroundColor]) : mw_glass_on() || !mw_dark() ? mw_glass_paper() : W(0.05));
        BOOL focus = _editor && _editable;
        mw_stroke_round(b, q, focus ? 2 : 1, focus ? [NSColor keyboardFocusIndicatorColor] : W(0.2));
    } else if (_drawsBackground && _backgroundColor) mw_fill_round(b, 0, _backgroundColor);
    NSString *s = [self _mwShownString];
    if (_editor && [s length]) return;   /* the field editor, over it, draws the text */
    NSFont *f = cfont(self);
    NSColor *c = _textColor ? _textColor : field ? [NSColor textColor] : [NSColor labelColor];
    if (!field && mw_on_selection(self)) c = mw_selected_color(c);
    if (!en) c = [c colorWithAlphaComponent:c.alphaComponent * 0.35];
    if (![s length] && [_placeholderString length]) { s = _placeholderString; c = [NSColor placeholderTextColor]; }
    BOOL wrap = [self _mwWrapping] && !field;
    if (wrap) {   /* no more lines than it may have, or than fit */
        NSRect t = [self _mwTextArea]; NSUInteger fit = (NSUInteger)fmax(1, floor(t.size.height / text_size(@"X", f).height + 0.3)), most = _maximumNumberOfLines > 0 ? (NSUInteger)_maximumNumberOfLines : fit;
        s = mw_cut_lines(s, f, t.size.width, MIN(fit, most));
    }
    mw_draw_text_in(s, [self _mwTextArea], f, c, self.alignment, wrap ? self.lineBreakMode : (self.lineBreakMode == NSLineBreakByWordWrapping ? NSLineBreakByClipping : self.lineBreakMode),
                    wrap, field || !wrap);
}
@end
@implementation NSSecureTextField
- (NSString *)_mwShownString { return mw_dots([self.stringValue length]); }
@end
/* a magnifying glass before the text and, when there is some, the button that takes it away */
@implementation NSSearchField
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) self.placeholderString = @"Search"; return self; }
- (NSRect)searchButtonBounds { return NSMakeRect(5, floor((self.bounds.size.height - 13) / 2), 13, 13); } - (NSRect)rectForSearchButtonWhenCentered:(BOOL)c { return [self searchButtonBounds]; }
- (NSRect)cancelButtonBounds { return NSMakeRect(NSMaxX(self.bounds) - 18, floor((self.bounds.size.height - 13) / 2), 13, 13); } - (NSRect)rectForCancelButtonWhenCentered:(BOOL)c { return [self cancelButtonBounds]; }
- (NSRect)searchTextBounds { return [self _mwTextArea]; } - (NSRect)rectForSearchTextWhenCentered:(BOOL)c { return [self _mwTextArea]; } - (BOOL)centersPlaceholder { return NO; } - (void)setCentersPlaceholder:(BOOL)f {}
- (NSRect)_mwTextArea { NSRect b = self.bounds; return NSMakeRect(21, 1, fmax(b.size.width - 40, 1), b.size.height - 2); }
- (void)drawRect:(NSRect)r {
    [super drawRect:r]; NSColor *c = [NSColor secondaryLabelColor]; mw_draw_image([NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:nil], [self searchButtonBounds], c, 1);
    if ([self.stringValue length]) mw_draw_image([NSImage imageWithSystemSymbolName:@"xmark.circle.fill" accessibilityDescription:nil], [self cancelButtonBounds], c, 1);
}
- (void)mouseDown:(NSEvent *)e {
    if (![self.stringValue length] || !self.isEnabled || !NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], NSInsetRect([self cancelButtonBounds], -3, -4))) { [super mouseDown:e]; return; }
    self.stringValue = @""; self.needsDisplay = YES; [self _mwPost:NSControlTextDidChangeNotification to:@selector(controlTextDidChange:) movement:nil]; mw_store_control(self); [self sendAction:self.action to:self.target];
}
- (void)textDidChange:(NSNotification *)n { [super textDidChange:n]; self.needsDisplay = YES; }
@end

@implementation NSSegmentedControl { NSMutableArray *_labels, *_widths, *_tags, *_images, *_enabledSegs; NSMutableSet *_sel; NSInteger _pressed; }
+ (instancetype)segmentedControlWithLabels:(NSArray *)l trackingMode:(NSSegmentSwitchTracking)m target:(id)t action:(SEL)a {
    NSSegmentedControl *c = [[[self alloc] initWithFrame:NSZeroRect] autorelease];
    c.segmentCount = (NSInteger)[l count];
    for (NSUInteger i = 0; i < [l count]; i++) [c setLabel:l[i] forSegment:(NSInteger)i];
    c.trackingMode = m; c.target = t; c.action = a;
    [c sizeToFit];
    return c;
}
+ (instancetype)segmentedControlWithImages:(NSArray *)i trackingMode:(NSSegmentSwitchTracking)m target:(id)t action:(SEL)a {
    NSMutableArray *l = [NSMutableArray array];
    for (NSUInteger k = 0; k < [i count]; k++) [l addObject:@""];
    NSSegmentedControl *c = [self segmentedControlWithLabels:l trackingMode:m target:t action:a];
    for (NSUInteger k = 0; k < [i count]; k++) [c setImage:i[k] forSegment:(NSInteger)k];
    return c;
}
- (instancetype)initWithFrame:(NSRect)r {
    if ((self = [super initWithFrame:r])) {
        _labels = [[NSMutableArray alloc] init]; _widths = [[NSMutableArray alloc] init]; _tags = [[NSMutableArray alloc] init];
        _images = [[NSMutableArray alloc] init]; _enabledSegs = [[NSMutableArray alloc] init]; _sel = [[NSMutableSet alloc] init];
        _selectedSegment = -1; _pressed = -1;
    }
    return self;
}
- (void)dealloc { [_labels release]; [_widths release]; [_tags release]; [_images release]; [_enabledSegs release]; [_sel release]; [_selectedSegmentBezelColor release]; [super dealloc]; }
- (void)setSegmentCount:(NSInteger)n {
    _segmentCount = n;
    while ((NSInteger)[_labels count] < n) { [_labels addObject:@""]; [_widths addObject:@0]; [_tags addObject:@0]; [_images addObject:[NSNull null]]; [_enabledSegs addObject:@YES]; }
    while ((NSInteger)[_labels count] > n) { [_labels removeLastObject]; [_widths removeLastObject]; [_tags removeLastObject]; [_images removeLastObject]; [_enabledSegs removeLastObject]; }
    [self invalidateIntrinsicContentSize]; self.needsDisplay = YES;
}
- (void)setSelectedSegment:(NSInteger)s {
    _selectedSegment = s;
    if (_trackingMode != NSSegmentSwitchTrackingSelectAny) [_sel removeAllObjects];
    if (s >= 0) [_sel addObject:@(s)];
    self.needsDisplay = YES;
}
SET_VAL(SegmentDistribution, _segmentDistribution, NSSegmentDistribution)
SET_OBJ(SelectedSegmentBezelColor, _selectedSegmentBezelColor, NSColor *)
- (NSInteger)indexOfSelectedItem { return _selectedSegment; }
- (void)setLabel:(NSString *)l forSegment:(NSInteger)s { if (s >= 0 && s < _segmentCount) { _labels[(NSUInteger)s] = l ? l : @""; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; } }
- (NSString *)labelForSegment:(NSInteger)s { return s >= 0 && s < _segmentCount ? _labels[(NSUInteger)s] : nil; }
- (void)setWidth:(CGFloat)w forSegment:(NSInteger)s { if (s >= 0 && s < _segmentCount) { _widths[(NSUInteger)s] = @(w); [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; } }
- (CGFloat)widthForSegment:(NSInteger)s { return s >= 0 && s < _segmentCount ? [_widths[(NSUInteger)s] doubleValue] : 0; }
- (void)setEnabled:(BOOL)e forSegment:(NSInteger)s { if (s >= 0 && s < _segmentCount) { _enabledSegs[(NSUInteger)s] = @(e); self.needsDisplay = YES; } }
- (BOOL)isEnabledForSegment:(NSInteger)s { return s >= 0 && s < _segmentCount && [_enabledSegs[(NSUInteger)s] boolValue]; }
- (void)setSelected:(BOOL)f forSegment:(NSInteger)s {
    if (f) { if (_trackingMode != NSSegmentSwitchTrackingSelectAny) [_sel removeAllObjects]; [_sel addObject:@(s)]; _selectedSegment = s; }
    else { [_sel removeObject:@(s)]; if (_selectedSegment == s) _selectedSegment = -1; }
    self.needsDisplay = YES;
}
- (BOOL)isSelectedForSegment:(NSInteger)s { return [_sel containsObject:@(s)]; }
- (void)setImage:(NSImage *)i forSegment:(NSInteger)s { if (s >= 0 && s < _segmentCount) { _images[(NSUInteger)s] = i ? (id)i : [NSNull null]; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; } }
- (void)setImageScaling:(NSImageScaling)m forSegment:(NSInteger)s {} - (NSImageScaling)imageScalingForSegment:(NSInteger)s { return NSImageScaleProportionallyDown; }
- (NSImage *)imageForSegment:(NSInteger)s { id i = s >= 0 && s < _segmentCount ? _images[(NSUInteger)s] : nil; return i == [NSNull null] ? nil : i; }
- (void)setToolTip:(NSString *)t forSegment:(NSInteger)s { }
- (void)setTag:(NSInteger)t forSegment:(NSInteger)s { if (s >= 0 && s < _segmentCount) _tags[(NSUInteger)s] = @(t); }
- (NSInteger)tagForSegment:(NSInteger)s { return s >= 0 && s < _segmentCount ? [_tags[(NSUInteger)s] integerValue] : 0; }
- (BOOL)selectSegmentWithTag:(NSInteger)t { for (NSInteger i = 0; i < _segmentCount; i++) if ([self tagForSegment:i] == t) { self.selectedSegment = i; return YES; } return NO; }
- (void)setMenu:(NSMenu *)m forSegment:(NSInteger)s { }
- (NSInteger)integerValue { return _selectedSegment; }
- (CGFloat)_mwNatural:(NSInteger)i {
    CGFloat w = [self widthForSegment:i];
    if (w > 0) return w;
    return fmax(text_size(_labels[(NSUInteger)i], cfont(self)).width + 18, [self imageForSegment:i] ? 30 : 0);
}
- (NSSize)intrinsicContentSize {
    CGFloat w = 0;
    for (NSInteger i = 0; i < _segmentCount; i++) w += [self _mwNatural:i];
    return NSMakeSize(ceil(w) + 2, self.controlSize == NSControlSizeMini ? 16 : self.controlSize == NSControlSizeSmall ? 20 : 24);
}
/* the segments' widths across the bounds: fixed ones stay, the others share the rest (equally or by their natural size) */
- (void)_mwWidths:(CGFloat *)out {
    CGFloat fixed = 0, natural = 0, avail = self.bounds.size.width - 2;
    NSInteger loose = 0;
    for (NSInteger i = 0; i < _segmentCount; i++) {
        if ([self widthForSegment:i] > 0) fixed += [self widthForSegment:i];
        else { natural += [self _mwNatural:i]; loose++; }
    }
    for (NSInteger i = 0; i < _segmentCount; i++) {
        if ([self widthForSegment:i] > 0) out[i] = [self widthForSegment:i];
        else if (_segmentDistribution == NSSegmentDistributionFillEqually) out[i] = (avail - fixed) / loose;
        else out[i] = natural > 0 && _segmentDistribution != NSSegmentDistributionFit ? [self _mwNatural:i] * (avail - fixed) / natural : [self _mwNatural:i];
    }
}
- (NSInteger)_mwSegmentAt:(NSPoint)p {
    CGFloat w[_segmentCount > 0 ? _segmentCount : 1], x = self.bounds.origin.x + 1;
    [self _mwWidths:w];
    for (NSInteger i = 0; i < _segmentCount; i++) { if (p.x >= x && p.x < x + w[i]) return i; x += w[i]; }
    return -1;
}
- (void)mouseDown:(NSEvent *)e {
    NSInteger s = [self _mwSegmentAt:local(self, e)];
    _pressed = self.isEnabled && [self isEnabledForSegment:s] ? s : -1;
    self.needsDisplay = YES;
}
- (void)mouseDragged:(NSEvent *)e { }
- (void)mouseUp:(NSEvent *)e {
    NSInteger s = [self _mwSegmentAt:local(self, e)], p = _pressed;
    _pressed = -1; self.needsDisplay = YES;
    if (s < 0 || s != p) return;
    if (_trackingMode == NSSegmentSwitchTrackingSelectAny) [self setSelected:![self isSelectedForSegment:s] forSegment:s];
    else self.selectedSegment = s;
    [self sendAction:self.action to:self.target];
    if (_trackingMode == NSSegmentSwitchTrackingMomentary) { [_sel removeAllObjects]; _selectedSegment = -1; }
}
- (void)drawRect:(NSRect)r {
    NSRect b = self.bounds;
    CGFloat h = fmin(b.size.height, [self intrinsicContentSize].height), w[_segmentCount > 0 ? _segmentCount : 1];
    NSRect track = center_rect(b, b.size.width, h);
    [self _mwWidths:w];
    if (mw_glass_on()) { CGFloat all = 2; for (NSInteger i = 0; i < _segmentCount; i++) all += w[i]; mw_bezel(NSMakeRect(track.origin.x, track.origin.y, fmin(all, track.size.width), h), 6, nil, NO, NO); } else mw_fill_round(track, 6, W(0.1));
    NSFont *f = cfont(self);
    CGFloat x = track.origin.x + 1;
    for (NSInteger i = 0; i < _segmentCount; i++) {
        NSRect seg = NSMakeRect(x, track.origin.y, w[i], h);
        BOOL sel = [self isSelectedForSegment:i], en = self.isEnabled && [self isEnabledForSegment:i];
        if (sel) mw_fill_round(NSInsetRect(seg, 1, 2), mw_glass_on() ? h / 2 - 2 : 5, en ? (_selectedSegmentBezelColor ? _selectedSegmentBezelColor : mw_glass_on() || mw_dark() ? W(0.32) : [NSColor whiteColor]) : W(0.15));
        if (_pressed == i) mw_fill_round(NSInsetRect(seg, 1, 2), mw_glass_on() ? h / 2 - 2 : 5, W(0.12));
        if (i > 0 && !sel && ![self isSelectedForSegment:i - 1]) mw_fill_round(NSMakeRect(x - 0.5, seg.origin.y + h * 0.25, 1, h * 0.5), 0, W(0.15));
        NSColor *c = en ? [NSColor labelColor] : [NSColor tertiaryLabelColor];
        NSImage *img = [self imageForSegment:i];
        if (img) { CGFloat s = fmin(16, h - 6); mw_draw_image(img, center_rect(seg, s, s), c, 1); }
        else mw_draw_text_in(_labels[(NSUInteger)i], NSInsetRect(seg, 4, 0), f, c, NSTextAlignmentCenter, NSLineBreakByTruncatingTail, NO, YES);
        x += w[i];
    }
}
@end

@implementation NSSwitch
- (NSSize)intrinsicContentSize { return self.controlSize == NSControlSizeMini ? NSMakeSize(26, 15) : self.controlSize == NSControlSizeSmall ? NSMakeSize(32, 18) : NSMakeSize(38, 22); }
- (void)setState:(NSControlStateValue)s { _state = s; self.needsDisplay = YES; }
- (void)performClick:(id)s { if (!self.isEnabled) return; self.state = _state == NSControlStateValueOn ? NSControlStateValueOff : NSControlStateValueOn; [super performClick:s]; }
- (NSInteger)integerValue { return _state; }
- (void)drawRect:(NSRect)r {
    NSSize n = [self intrinsicContentSize];
    NSRect b = self.bounds;
    CGFloat h = fmin(b.size.height, n.height), w = fmin(b.size.width, h * n.width / n.height);
    NSRect track = center_rect(b, w, h);
    BOOL on = _state == NSControlStateValueOn;
    mw_fill_round(track, h / 2, on ? (self.isEnabled ? [NSColor controlAccentColor] : W(0.3)) : W(self.isHighlighted ? 0.3 : 0.2));
    CGFloat k = h - 3;
    NSRect knob = NSMakeRect(on ? NSMaxX(track) - 1.5 - k : track.origin.x + 1.5, track.origin.y + 1.5, k, k);
    if (mw_glass_on()) {   /* a wide one, that shows the color under it while it is held */
        knob.size.width = k * 1.45; if (on) knob.origin.x = NSMaxX(track) - 1.5 - knob.size.width;
        if (self.isHighlighted) { mw_glass(NSInsetRect(knob, -2, -2), k, nil, 1); return; }
        mw_fill_round(knob, k / 2, [NSColor colorWithWhite:1 alpha:self.isEnabled ? 1 : 0.5]); return;
    }
    [[NSColor colorWithWhite:mw_dark() ? 0.95 : 1 alpha:self.isEnabled ? 1 : 0.5] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:knob] fill];
}
@end

@implementation NSSlider { NSUInteger _sliderType; }
+ (instancetype)sliderWithTarget:(id)t action:(SEL)a { return [self sliderWithValue:0 minValue:0 maxValue:1 target:t action:a]; }
+ (instancetype)sliderWithValue:(double)v minValue:(double)mn maxValue:(double)mx target:(id)t action:(SEL)a {
    NSSlider *s = [[[self alloc] initWithFrame:NSMakeRect(0, 0, 96, 21)] autorelease];
    s.minValue = mn; s.maxValue = mx; s.doubleValue = v; s.target = t; s.action = a;
    return s;
}
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _maxValue = 1; self.continuous = YES; } return self; }
- (void)dealloc { [_trackFillColor release]; [super dealloc]; }
SET_VAL(MinValue, _minValue, double)
SET_VAL(MaxValue, _maxValue, double)
SET_OBJ(TrackFillColor, _trackFillColor, NSColor *)
- (NSSize)intrinsicContentSize { return _vertical ? NSMakeSize(21, 96) : NSMakeSize(96, 21); }
/* where the marks go: from one end of the knob's way to the other */
- (NSRect)rectOfTickMarkAtIndex:(NSInteger)i {
    NSRect b = self.bounds; CGFloat k = [self _mwKnob], t = _numberOfTickMarks > 1 ? (CGFloat)i / (_numberOfTickMarks - 1) : 0.5;
    if ([self _mwVertical]) { CGFloat y = b.origin.y + k + (self.isFlipped ? 1 - t : t) * (b.size.height - 2 * k); return NSMakeRect(_tickMarkPosition == 1 ? b.origin.x : NSMaxX(b) - 4, y - 0.5, 4, 1); }
    CGFloat x = b.origin.x + k + t * (b.size.width - 2 * k); BOOL below = _tickMarkPosition == 0;
    return NSMakeRect(x - 0.5, below == self.isFlipped ? NSMaxY(b) - 4 : b.origin.y, 1, 4);
}
- (double)tickMarkValueAtIndex:(NSInteger)i { return _numberOfTickMarks > 1 ? _minValue + (_maxValue - _minValue) * i / (_numberOfTickMarks - 1) : _minValue; }
- (NSInteger)indexOfTickMarkAtPoint:(NSPoint)p { for (NSInteger i = 0; i < _numberOfTickMarks; i++) if (NSPointInRect(p, NSInsetRect([self rectOfTickMarkAtIndex:i], -2, -2))) return i; return NSNotFound; }
- (double)closestTickMarkValueToValue:(double)v { if (_numberOfTickMarks < 2 || _maxValue <= _minValue) return v; double s = (_maxValue - _minValue) / (_numberOfTickMarks - 1); return fmax(_minValue, fmin(_maxValue, _minValue + round((v - _minValue) / s) * s)); }
- (NSUInteger)sliderType { return _sliderType; } - (void)setSliderType:(NSUInteger)t { _sliderType = t; self.needsDisplay = YES; }   /* ponytail: a circular one is drawn straight */
- (CGFloat)knobThickness { return 2 * [self _mwKnob]; }
- (BOOL)_mwVertical { return _vertical || self.bounds.size.height > self.bounds.size.width; }
- (CGFloat)_mwKnob { NSRect b = self.bounds; return fmin(fmin(b.size.width, b.size.height) / 2 - 1, 8); }
- (void)_mwTrack:(NSEvent *)e {
    NSPoint p = local(self, e);
    NSRect b = self.bounds;
    CGFloat k = [self _mwKnob], t;
    if ([self _mwVertical]) { t = (p.y - b.origin.y - k) / (b.size.height - 2 * k); if (self.isFlipped) t = 1 - t; }
    else t = (p.x - b.origin.x - k) / (b.size.width - 2 * k);
    t = fmax(0, fmin(1, t));
    double v = _minValue + t * (_maxValue - _minValue);
    if (_allowsTickMarkValuesOnly && _numberOfTickMarks > 1) { double step = (_maxValue - _minValue) / (_numberOfTickMarks - 1); v = _minValue + round((v - _minValue) / step) * step; }
    if (v != self.doubleValue) { self.doubleValue = v; if (self.isContinuous) [self sendAction:self.action to:self.target]; }
}
- (void)mouseDown:(NSEvent *)e { if (self.isEnabled) { self.highlighted = YES; [self _mwTrack:e]; } }
- (void)mouseDragged:(NSEvent *)e { if (self.isEnabled) [self _mwTrack:e]; }
- (void)mouseUp:(NSEvent *)e { if (!self.isHighlighted) return; self.highlighted = NO; [self sendAction:self.action to:self.target]; }
- (void)drawRect:(NSRect)r {
    NSRect b = self.bounds;
    BOOL vert = [self _mwVertical];
    CGFloat k = [self _mwKnob], range = _maxValue - _minValue, t = range > 0 ? fmax(0, fmin(1, (self.doubleValue - _minValue) / range)) : 0;
    NSColor *fill = self.isEnabled ? (_trackFillColor ? _trackFillColor : [NSColor controlAccentColor]) : W(0.3);
    for (NSInteger i = 0; i < _numberOfTickMarks; i++) mw_fill_round([self rectOfTickMarkAtIndex:i], 0, W(0.35));
    NSPoint c;
    if (vert) {
        NSRect track = NSMakeRect(NSMidX(b) - 2, b.origin.y + k, 4, b.size.height - 2 * k);
        mw_fill_round(track, 2, W(0.2));
        CGFloat y = self.isFlipped ? NSMaxY(track) - t * track.size.height : track.origin.y + t * track.size.height;
        mw_fill_round(self.isFlipped ? NSMakeRect(track.origin.x, y, 4, NSMaxY(track) - y) : NSMakeRect(track.origin.x, track.origin.y, 4, y - track.origin.y), 2, fill);
        c = NSMakePoint(NSMidX(b), y);
    } else {
        NSRect track = NSMakeRect(b.origin.x + k, NSMidY(b) - 2, b.size.width - 2 * k, 4);
        mw_fill_round(track, 2, W(0.2));
        CGFloat x = track.origin.x + t * track.size.width;
        mw_fill_round(NSMakeRect(track.origin.x, track.origin.y, x - track.origin.x, 4), 2, fill);
        c = NSMakePoint(x, NSMidY(b));
    }
    if (mw_glass_on() && self.isHighlighted) { mw_glass(NSMakeRect(c.x - k, c.y - k, 2 * k, 2 * k), k, nil, 1); return; }
    [[NSColor colorWithWhite:self.isHighlighted ? 0.85 : 0.95 alpha:self.isEnabled ? 1 : 0.5] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(c.x - k, c.y - k, 2 * k, 2 * k)] fill];
    if (!mw_dark()) { [W(0.3) setStroke]; [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(c.x - k + 0.5, c.y - k + 0.5, 2 * k - 1, 2 * k - 1)] stroke]; }   /* white on a light window */
}
@end
@implementation NSStepper
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _maxValue = 59; _increment = 1; _autorepeat = YES; } return self; }
- (NSSize)intrinsicContentSize { return NSMakeSize(15, 22); }
- (void)mouseUp:(NSEvent *)e {
    if (!self.isEnabled || !inside(self, e)) return;
    BOOL up = (local(self, e).y > NSMidY(self.bounds)) != self.isFlipped;
    double v = self.doubleValue + (up ? _increment : -_increment);
    if (v > _maxValue) v = _valueWraps ? _minValue : _maxValue;
    if (v < _minValue) v = _valueWraps ? _maxValue : _minValue;
    self.doubleValue = v;
    [self sendAction:self.action to:self.target];
}
- (void)drawRect:(NSRect)r {
    NSRect b = center_rect(self.bounds, fmin(self.bounds.size.width, 15), fmin(self.bounds.size.height, 22));
    if (mw_glass_on()) mw_glass(b, 7, nil, 0); else mw_bezel(b, 4, W(0.2), NO, NO);
    NSImage *u = [NSImage imageWithSystemSymbolName:@"chevron.up" accessibilityDescription:nil], *d = [NSImage imageWithSystemSymbolName:@"chevron.down" accessibilityDescription:nil];
    CGFloat h = b.size.height / 2;
    BOOL fl = self.isFlipped;
    mw_draw_image(u, NSMakeRect(b.origin.x, fl ? b.origin.y : b.origin.y + h, b.size.width, h), nil, 1);
    mw_draw_image(d, NSMakeRect(b.origin.x, fl ? b.origin.y + h : b.origin.y, b.size.width, h), nil, 1);
}
@end

@implementation NSPopUpButton
- (instancetype)initWithFrame:(NSRect)r pullsDown:(BOOL)f { if ((self = [super initWithFrame:r])) { _pullsDown = f; _autoenablesItems = YES; self.menu = [[[NSMenu alloc] init] autorelease]; objc_setAssociatedObject(self, "mw_sel", @(-1), 1); } return self; }
- (instancetype)initWithFrame:(NSRect)r { return [self initWithFrame:r pullsDown:NO]; }
+ (instancetype)popUpButtonWithMenu:(NSMenu *)m target:(id)t action:(SEL)a { NSPopUpButton *b = [[[self alloc] initWithFrame:NSZeroRect pullsDown:NO] autorelease]; b.menu = m; b.target = t; b.action = a; if (m.numberOfItems) [b selectItemAtIndex:0]; [b sizeToFit]; return b; }
+ (instancetype)pullDownButtonWithTitle:(NSString *)t menu:(NSMenu *)m { NSPopUpButton *b = [[[self alloc] initWithFrame:NSZeroRect pullsDown:YES] autorelease]; b.menu = m; b.title = t; [b sizeToFit]; return b; }
- (void)setMenu:(NSMenu *)m { if (m == _menu) return; [_menu release]; _menu = [m retain]; if (m) objc_setAssociatedObject(m, "mw_popup", @YES, 1); }   /* item_valid in menu.m */
- (void)dealloc { [_menu release]; [super dealloc]; }
- (NSInteger)_sel { return [objc_getAssociatedObject(self, "mw_sel") integerValue]; }
- (NSInteger)numberOfItems { return _menu.numberOfItems; }
- (NSInteger)indexOfSelectedItem { return [self _sel]; }
- (NSArray *)itemArray { return _menu.itemArray; }
- (NSArray *)itemTitles { NSMutableArray *a = [NSMutableArray array]; for (NSMenuItem *i in _menu.itemArray) [a addObject:i.title]; return a; }
- (NSMenuItem *)selectedItem { return [self _sel] >= 0 && [self _sel] < _menu.numberOfItems ? [_menu itemAtIndex:[self _sel]] : nil; }
- (NSMenuItem *)lastItem { return [_menu.itemArray lastObject]; }
- (NSString *)titleOfSelectedItem { return self.selectedItem.title; }
- (NSInteger)selectedTag { return self.selectedItem.tag; }
- (void)addItemWithTitle:(NSString *)t { [_menu addItemWithTitle:t action:NULL keyEquivalent:@""]; if ([self _sel] < 0) [self selectItemAtIndex:0]; [self invalidateIntrinsicContentSize]; }
- (void)addItemsWithTitles:(NSArray *)t { for (NSString *s in t) [self addItemWithTitle:s]; }
- (void)insertItemWithTitle:(NSString *)t atIndex:(NSInteger)i { [_menu insertItemWithTitle:t action:NULL keyEquivalent:@"" atIndex:i]; [self invalidateIntrinsicContentSize]; }
- (void)removeItemWithTitle:(NSString *)t { [_menu removeItem:[_menu itemWithTitle:t]]; }
- (void)removeItemAtIndex:(NSInteger)i { [_menu removeItemAtIndex:i]; }
- (void)removeAllItems { [_menu removeAllItems]; objc_setAssociatedObject(self, "mw_sel", @(-1), 1); self.needsDisplay = YES; }
- (void)selectItem:(NSMenuItem *)i { [self selectItemAtIndex:[_menu indexOfItem:i]]; }
- (void)selectItemAtIndex:(NSInteger)i {
    objc_setAssociatedObject(self, "mw_sel", @(i), 1);
    for (NSMenuItem *m in _menu.itemArray) m.state = NSControlStateValueOff;
    if (i >= 0 && i < _menu.numberOfItems) [_menu itemAtIndex:i].state = NSControlStateValueOn;
    if (!_pullsDown && i >= 0 && i < _menu.numberOfItems) self.title = [_menu itemAtIndex:i].title;
    self.needsDisplay = YES;
}
- (void)selectItemWithTitle:(NSString *)t { [self selectItemAtIndex:[_menu indexOfItemWithTitle:t]]; }
- (BOOL)selectItemWithTag:(NSInteger)t { NSInteger i = [_menu indexOfItemWithTag:t]; if (i < 0) return NO; [self selectItemAtIndex:i]; return YES; }
- (NSMenuItem *)itemAtIndex:(NSInteger)i { return [_menu itemAtIndex:i]; }
- (NSMenuItem *)itemWithTitle:(NSString *)t { return [_menu itemWithTitle:t]; }
- (NSString *)itemTitleAtIndex:(NSInteger)i { return [_menu itemAtIndex:i].title; }
- (NSInteger)indexOfItemWithTitle:(NSString *)t { return [_menu indexOfItemWithTitle:t]; }
- (NSInteger)indexOfItemWithTag:(NSInteger)t { return [_menu indexOfItemWithTag:t]; }
- (NSInteger)indexOfItem:(NSMenuItem *)i { return [_menu indexOfItem:i]; }
- (void)synchronizeTitleAndSelectedItem { }
- (void)setNextState { }
- (NSSize)intrinsicContentSize { CGFloat w = text_size(self.title, cfont(self)).width; for (NSMenuItem *i in _menu.itemArray) w = fmax(w, text_size(i.title, cfont(self)).width); return NSMakeSize(ceil(w) + 40, 21); }
/* the menu opens below the button; the chosen item becomes the selection and the button sends its action */
- (void)mouseDown:(NSEvent *)e {   /* a cell of the program's own decides where the menu opens (Sequel Ace's Run button) */
    NSCell *c = [self cell];
    if (self.isEnabled && [c isKindOfClass:[NSPopUpButtonCell class]] && [c methodForSelector:@selector(trackMouse:inRect:ofView:untilMouseUp:)] != (IMP)[NSPopUpButtonCell instanceMethodForSelector:@selector(trackMouse:inRect:ofView:untilMouseUp:)])
        [c trackMouse:e inRect:self.bounds ofView:self untilMouseUp:YES];
    else [self _mwOpen];
}
- (BOOL)performKeyEquivalent:(NSEvent *)e { return (self.isEnabled && !self.isHiddenOrHasHiddenAncestor && [_menu performKeyEquivalent:e]) || [super performKeyEquivalent:e]; }
- (void)_mwOpen {
    if (!self.isEnabled || !_menu.numberOfItems) return;
    self.highlighted = YES;
    NSRect b = self.bounds;
    NSPoint at = [self convertPoint:NSMakePoint(b.origin.x, self.isFlipped ? NSMaxY(b) : b.origin.y) toView:nil];
    NSMenuItem *i = mw_popup_choose(_menu, self.window, at);
    self.highlighted = NO;
    if (i && i.enabled) [self _mwChose:i];
}
/* bindings: content (the objects), contentValues (their titles), and the one selected, by object or title */
- (BOOL)_mwBound:(NSString *)b value:(id)v {
    if ([b isEqualToString:@"content"] || ([b isEqualToString:@"contentValues"] && ![self _mwInfoForBinding:@"content"])) {
        BOOL titles = [b isEqualToString:@"contentValues"];
        [_menu removeAllItems];
        for (id o in [v isKindOfClass:[NSArray class]] ? v : @[]) { NSMenuItem *i = [[[NSMenuItem alloc] initWithTitle:[o description] action:NULL keyEquivalent:@""] autorelease]; if (!titles) i.representedObject = o; [_menu addItem:i]; }
        for (NSString *k in titles ? @[] : @[@"contentValues"]) { NSDictionary *d = [self _mwInfoForBinding:k]; if (d) [self _mwBound:k value:[d[NSObservedObjectKey] valueForKeyPath:d[NSObservedKeyPathKey]]]; }
        for (NSString *k in @[@"selectedObject", @"selectedValue", @"selectedIndex", @"selectedTag"]) {
            NSDictionary *d = [self _mwInfoForBinding:k]; id s = d ? [d[NSObservedObjectKey] valueForKeyPath:d[NSObservedKeyPathKey]] : nil;
            if (!d || [self _mwBound:k value:s]) continue;
            if ([k isEqualToString:@"selectedIndex"]) [self selectItemAtIndex:[s integerValue]]; else [self selectItemWithTag:[s integerValue]];
        }
        return YES;
    }
    if ([b isEqualToString:@"contentValues"]) { NSInteger n = 0; for (id o in [v isKindOfClass:[NSArray class]] ? v : @[]) if (n < _menu.numberOfItems) [_menu itemAtIndex:n++].title = o == [NSNull null] ? @"" : [o description]; self.needsDisplay = YES; return YES; }
    if ([b isEqualToString:@"selectedObject"]) { NSInteger n = -1; for (NSInteger i = 0; i < _menu.numberOfItems && n < 0; i++) { id o = [_menu itemAtIndex:i].representedObject; if (o == v || [o isEqual:v]) n = i; } [self selectItemAtIndex:n]; return YES; }
    if ([b isEqualToString:@"selectedValue"]) { [self selectItemAtIndex:v ? [_menu indexOfItemWithTitle:[v description]] : -1]; return YES; }
    return NO;
}
- (void)_mwChose:(NSMenuItem *)i {
    if (!_pullsDown) { [self selectItem:i]; mw_store_binding(self, @"selectedObject", i.representedObject); mw_store_binding(self, @"selectedValue", i.title); mw_store_binding(self, @"selectedIndex", @([self _sel])); mw_store_binding(self, @"selectedTag", @(i.tag)); }
    if (i.action && i.action != @selector(_popUpItemAction:)) [NSApp sendAction:i.action to:i.target from:i];
    [self sendAction:self.action to:self.target];
}
- (void)mouseUp:(NSEvent *)e { }
- (void)drawRect:(NSRect)r {
    NSRect b = self.bounds, bezel = NSInsetRect(center_rect(b, b.size.width, fmin(b.size.height, 22)), 1, 0);
    mw_bezel(bezel, 5, W(0.2), NO, self.isHighlighted);
    NSColor *c = self.isEnabled ? [NSColor labelColor] : [NSColor disabledControlTextColor];
    mw_draw_text_in(_pullsDown ? self.title : (self.titleOfSelectedItem ? self.titleOfSelectedItem : @""), NSMakeRect(bezel.origin.x + 8, bezel.origin.y, bezel.size.width - 30, bezel.size.height),
                    cfont(self), c, NSTextAlignmentLeft, NSLineBreakByTruncatingTail, NO, YES);
    NSRect arrow = NSMakeRect(NSMaxX(bezel) - 19, bezel.origin.y + (bezel.size.height - 16) / 2, 16, 16);
    if (!mw_glass_on()) mw_fill_round(arrow, 4, self.isEnabled ? [NSColor controlAccentColor] : W(0.2));
    mw_draw_image([NSImage imageWithSystemSymbolName:_pullsDown ? @"chevron.down" : @"chevron.up.chevron.down" accessibilityDescription:nil], NSInsetRect(arrow, 2, 2), mw_glass_on() ? c : [NSColor whiteColor], 1);
}
@end
@implementation NSColorWell
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_color release]; [super dealloc]; }
- (void)setColor:(NSColor *)c {
    c = [c copy]; [_color release]; _color = c; self.needsDisplay = YES;
    if (_active && ![[NSColorPanel sharedColorPanel].color isEqual:c]) [NSColorPanel sharedColorPanel].color = c;
}
- (void)takeColorFrom:(id)s { self.color = [s color]; }
/* an active well follows the color panel */
- (void)activate:(BOOL)exclusive {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter]; NSColorPanel *p = [NSColorPanel sharedColorPanel];
    if (exclusive) [nc postNotificationName:@"mw_color_well_exclusive" object:self];
    if (!_active) {
        if (_color) p.color = _color;
        [nc addObserver:self selector:@selector(_mwPanelColor:) name:NSColorPanelColorDidChangeNotification object:p];
        [nc addObserver:self selector:@selector(_mwOther:) name:@"mw_color_well_exclusive" object:nil];
        [nc addObserver:self selector:@selector(deactivate) name:NSWindowWillCloseNotification object:p];
        _active = YES; self.needsDisplay = YES;
    }
    [p orderFront:nil];
}
- (void)deactivate { if (!_active) return; [[NSNotificationCenter defaultCenter] removeObserver:self]; _active = NO; self.needsDisplay = YES; }
- (void)_mwOther:(NSNotification *)n { if (n.object != self) [self deactivate]; }
- (void)_mwPanelColor:(NSNotification *)n {
    if (!self.window.isVisible) { [self deactivate]; return; }   /* its sheet or window went away */
    NSColor *c = [(NSColorPanel *)n.object color]; if ([c isEqual:_color]) return;
    self.color = c; [self sendAction:self.action to:self.target];
}
- (void)viewWillMoveToWindow:(NSWindow *)w { if (!w) [self deactivate]; [super viewWillMoveToWindow:w]; }
- (void)mouseDown:(NSEvent *)e { if (!self.isEnabled) return; if (_active) [self deactivate]; else [self activate:!(e.modifierFlags & NSEventModifierFlagShift)]; }
- (void)drawRect:(NSRect)r {
    if (mw_glass_on()) { NSRect b = self.bounds; CGFloat q = fmin(b.size.width, b.size.height) / 2; mw_glass(b, q, _active ? [NSColor controlAccentColor] : nil, 0); mw_fill_round(NSInsetRect(b, 4, 4), q - 4, _color ? _color : [NSColor blackColor]); return; }
    mw_fill_round(self.bounds, 4, _active ? [NSColor controlAccentColor] : W(0.2));
    mw_fill_round(NSInsetRect(self.bounds, 3, 3), 2, _color ? _color : [NSColor blackColor]);
}
@end
@implementation NSProgressIndicator { NSTimer *_anim; BOOL _animating; }
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _maxValue = 100; _indeterminate = YES; _usesThreadedAnimation = YES; } return self; }
- (void)dealloc { [_anim invalidate]; [super dealloc]; }
SET_VAL(DoubleValue, _doubleValue, double)
SET_VAL(MinValue, _minValue, double)
SET_VAL(MaxValue, _maxValue, double)
SET_VAL(Indeterminate, _indeterminate, BOOL)
SET_VAL(Style, _style, NSProgressIndicatorStyle)
/* animation: redraws ~30 times a second while it runs (the timer holds the view until it stops) */
- (void)startAnimation:(id)s {
    if (_animating) return;
    _animating = YES;
    _anim = [NSTimer timerWithTimeInterval:1.0 / 30 repeats:YES block:^(NSTimer *t) { if (self.window.isVisible && !self.isHiddenOrHasHiddenAncestor) self.needsDisplay = YES; }];
    [[NSRunLoop mainRunLoop] addTimer:_anim forMode:NSRunLoopCommonModes];
    self.needsDisplay = YES;
}
- (void)stopAnimation:(id)s { _animating = NO; [_anim invalidate]; _anim = nil; self.needsDisplay = YES; }
- (void)viewDidMoveToWindow { if (!self.window) [self stopAnimation:nil]; }
- (void)incrementBy:(double)d { self.doubleValue = _doubleValue + d; }
- (void)sizeToFit { [self setFrameSize:[self intrinsicContentSize]]; }
- (NSSize)intrinsicContentSize {
    if (_style == NSProgressIndicatorStyleSpinning) return _controlSize == NSControlSizeSmall ? NSMakeSize(16, 16) : _controlSize == NSControlSizeMini ? NSMakeSize(10, 10) : NSMakeSize(32, 32);
    return NSMakeSize(-1, _controlSize == NSControlSizeSmall ? 12 : 20);
}
- (void)drawRect:(NSRect)r {
    NSRect b = self.bounds;
    double now = CACurrentMediaTime();
    if (_style == NSProgressIndicatorStyleSpinning) {
        if (!_animating && !_displayedWhenStopped) return;
        CGFloat rad = fmin(b.size.width, b.size.height) / 2 - 0.5;
        int step = (int)(now * 12) % 12;
        NSBezierPath *p = [NSBezierPath bezierPath];
        p.lineWidth = fmax(1, rad * 0.2); p.lineCapStyle = NSLineCapStyleRound;
        for (int i = 0; i < 12; i++) {
            CGFloat a = M_PI / 2 - i * M_PI / 6;
            [p removeAllPoints];
            [p moveToPoint:NSMakePoint(NSMidX(b) + cos(a) * rad * 0.5, NSMidY(b) + sin(a) * rad * 0.5)];
            [p lineToPoint:NSMakePoint(NSMidX(b) + cos(a) * (rad - p.lineWidth / 2), NSMidY(b) + sin(a) * (rad - p.lineWidth / 2))];
            [W(0.2 + 0.7 * (double)((i - step + 12) % 12 == 0 ? 1 : 1 - ((i - step + 12) % 12) / 12.0)) setStroke];
            [p stroke];
        }
        return;
    }
    CGFloat h = fmin(b.size.height, 6);
    NSRect track = center_rect(b, b.size.width, h);
    mw_fill_round(track, h / 2, W(0.15));
    if (_indeterminate) {
        if (!_animating) return;
        CGFloat w = track.size.width * 0.3, x = track.origin.x + fmod(now * 0.6, 1.3) * track.size.width - w;
        NSRect seg = NSIntersectionRect(NSMakeRect(x, track.origin.y, w, h), track);
        if (seg.size.width > 0) mw_fill_round(seg, h / 2, [NSColor controlAccentColor]);
        return;
    }
    double range = _maxValue - _minValue, t = range > 0 ? fmax(0, fmin(1, (_doubleValue - _minValue) / range)) : 0;
    if (t > 0) mw_fill_round(NSMakeRect(track.origin.x, track.origin.y, fmax(h, track.size.width * t), h), h / 2, [NSColor controlAccentColor]);
}
@end
@interface NSImageView (ScionSymbols) - (NSImage *)_drawn; @end
@implementation NSImageView
+ (instancetype)imageViewWithImage:(NSImage *)i { NSImageView *v = [[[self alloc] initWithFrame:NSMakeRect(0, 0, i.size.width, i.size.height)] autorelease]; v.image = i; return v; }
- (void)dealloc { [_image release]; [_contentTintColor release]; [super dealloc]; }
SET_OBJ(Image, _image, NSImage *)
SET_OBJ(ContentTintColor, _contentTintColor, NSColor *)
SET_VAL(ImageScaling, _imageScaling, NSImageScaling)
SET_VAL(ImageAlignment, _imageAlignment, NSImageAlignment)
- (NSSize)intrinsicContentSize { return _image ? [self _drawn].size : NSMakeSize(-1, -1); }
- (void)mouseDown:(NSEvent *)e { if (!self.isEditable && !self.action) [self.nextResponder mouseDown:e]; }
- (void)mouseUp:(NSEvent *)e { }
- (void)drawRect:(NSRect)r {
    if (!_image) return;
    NSRect b = self.bounds;
    NSImage *im = [self _drawn]; NSSize s = im.size;
    if (s.width <= 0 || s.height <= 0) s = b.size;
    CGFloat k = fmin(b.size.width / s.width, b.size.height / s.height);
    if (_imageScaling == NSImageScaleAxesIndependently) s = b.size;
    else if (_imageScaling == NSImageScaleProportionallyUpOrDown || (_imageScaling == NSImageScaleProportionallyDown && k < 1)) s = NSMakeSize(s.width * k, s.height * k);
    NSRect at = center_rect(b, s.width, s.height); NSImageAlignment a = _imageAlignment;
    BOOL top = a >= NSImageAlignTop && a <= NSImageAlignTopRight, bottom = a >= NSImageAlignBottom && a <= NSImageAlignBottomRight;
    if (a == NSImageAlignTopLeft || a == NSImageAlignLeft || a == NSImageAlignBottomLeft) at.origin.x = b.origin.x;
    else if (a == NSImageAlignTopRight || a == NSImageAlignRight || a == NSImageAlignBottomRight) at.origin.x = NSMaxX(b) - s.width;
    if (top || bottom) at.origin.y = top == self.isFlipped ? b.origin.y : NSMaxY(b) - s.height;
    mw_draw_image(im, at, !_contentTintColor && mw_on_selection(self) ? [NSColor alternateSelectedControlTextColor] : _contentTintColor, self.isEnabled ? 1 : 0.5);
}
@end
@implementation NSBox
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _borderWidth = 1; _titlePosition = NSAtTop; NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, r.size.width, r.size.height)]; c.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; self.contentView = c; [c release]; } return self; }
- (void)dealloc { [_title release]; [_fillColor release]; [_borderColor release]; [_contentView release]; [super dealloc]; }
/* one that is in it already (a nib's) stays: taken out, it would lose the constraints that name it */
- (void)setContentView:(NSView *)v { if (v == _contentView) return; [_contentView removeFromSuperview]; [v retain]; [_contentView release]; _contentView = v; if (v && v.superview != self) [self addSubview:v]; }
SET_OBJ(FillColor, _fillColor, NSColor *)
SET_OBJ(BorderColor, _borderColor, NSColor *)
SET_VAL(BoxType, _boxType, NSBoxType)
SET_VAL(BorderWidth, _borderWidth, CGFloat)
SET_VAL(CornerRadius, _cornerRadius, CGFloat)
SET_VAL(Transparent, _transparent, BOOL)
- (CGFloat)_mwTitleHeight { return _title.length && _titlePosition != NSNoTitle && _boxType != NSBoxSeparator && _boxType != NSBoxCustom ? ceil(text_size(@"X", [NSFont systemFontOfSize:11]).height) + 3 : 0; }
- (NSEdgeInsets)_mwInsets { CGFloat b = _boxType == NSBoxCustom ? _borderWidth : _boxType == NSBoxSeparator ? 0 : 3; return NSEdgeInsetsMake(b + _contentViewMargins.height + [self _mwTitleHeight], b + _contentViewMargins.width, b + _contentViewMargins.height, b + _contentViewMargins.width); }
- (NSSize)intrinsicContentSize { return _boxType == NSBoxSeparator ? NSMakeSize(-1, 1) : NSMakeSize(-1, -1); }
- (void)drawRect:(NSRect)r {
    if (_transparent) return;
    NSRect b = self.bounds;
    if (_boxType == NSBoxSeparator) {
        NSRect line = b.size.width >= b.size.height ? NSMakeRect(b.origin.x, NSMidY(b) - 0.5, b.size.width, 1) : NSMakeRect(NSMidX(b) - 0.5, b.origin.y, 1, b.size.height);
        mw_fill_round(line, 0, [NSColor separatorColor]);
    } else if (_boxType == NSBoxCustom) {
        if (_fillColor) mw_fill_round(b, _cornerRadius, _fillColor);
        if (_borderWidth > 0) mw_stroke_round(b, _cornerRadius, _borderWidth, _borderColor ? _borderColor : W(0.1));
    } else {
        CGFloat h = [self _mwTitleHeight];
        if (h > 0) {   /* over the box, at the left */
            NSFont *f = [NSFont systemFontOfSize:11]; BOOL fl = self.isFlipped;
            mw_draw_text_in(_title, NSMakeRect(b.origin.x + 6, fl ? b.origin.y : NSMaxY(b) - h, b.size.width - 12, h - 2), f, [NSColor labelColor], NSTextAlignmentLeft, NSLineBreakByTruncatingTail, NO, YES);
            b.size.height -= h; if (fl) b.origin.y += h;
        }
        if (mw_glass_on()) mw_glass_panel(b, 10); else { mw_fill_round(b, 5, W(0.04)); mw_stroke_round(b, 5, 1, W(0.1)); }
    }
}
@end
@implementation NSVisualEffectView
- (void)dealloc { [_maskImage release]; [super dealloc]; }
/* no blur behind windows: a translucent material */
- (void)drawRect:(NSRect)r {
    CGFloat q = self.layer ? self.layer.cornerRadius : 0; NSRect b = self.bounds;
    if (!mw_glass_on()) { mw_fill_round(b, q, [NSColor colorWithWhite:mw_dark() ? 0.14 : 0.95 alpha:0.94]); return; }
    if (_material == NSVisualEffectMaterialSidebar && b.size.width > 80 && b.size.height > 80) mw_glass(NSInsetRect(b, 6, 6), 14, nil, 0); else mw_glass(b, q, nil, 0);   /* a sidebar floats */
}
@end
@implementation NSClipView
- (void)dealloc { [_documentView release]; [_backgroundColor release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
- (void)setDocumentView:(NSView *)v { if (v == _documentView && v.superview == self) return; if (v != _documentView) [_documentView removeFromSuperview]; [v retain]; [_documentView release]; _documentView = v; if (v && v.superview != self) [self addSubview:v]; }
@end
@interface NSScroller (MWOverlay) - (void)_mwOver:(NSScrollView *)s; @end
/* the scrollers lie over the right and bottom edges, as thin bars that can be dragged, and only while there is something to
 * scroll to: they take no room (as macOS's overlay scrollers) */
@interface NSTableView (MWFloats) - (BOOL)_mwFloats; @end
@interface NSTextView (ScionFill) - (void)_mwLayout; @end
@interface NSView (ScionRuler) - (CGFloat)requiredThickness; - (instancetype)initWithScrollView:(NSScrollView *)s orientation:(NSUInteger)o; @end
@implementation NSScrollView { NSScroller *_v, *_h; NSClipView *_head; BOOL _tiling; NSView *_ruler[2]; BOOL _hasRuler[2], _rulers, _ruled; }
- (instancetype)initWithFrame:(NSRect)r {
    if ((self = [super initWithFrame:r])) {
        NSClipView *c = [[NSClipView alloc] initWithFrame:NSMakeRect(0, 0, r.size.width, r.size.height)];
        c.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        self.contentView = c; [c release];
    }
    return self;
}
/* rulers, at the left (1) and over the text (0). ponytail: a program's own (line numbers); AppKit's, which has nothing to draw here, takes no room */
- (NSView *)_mwRuler:(int)i { if (!_ruler[i] && _hasRuler[i]) _ruler[i] = [[NSClassFromString(@"NSRulerView") alloc] initWithScrollView:self orientation:(NSUInteger)i]; return _ruler[i]; }
- (void)_mwRuler:(int)i to:(NSView *)r { if (r == _ruler[i]) return; [_ruler[i] removeFromSuperview]; [_ruler[i] release]; _ruler[i] = [r retain]; if (r) _hasRuler[i] = YES; [self tile]; }
- (NSView *)verticalRulerView { return [self _mwRuler:1]; } - (void)setVerticalRulerView:(NSView *)r { [self _mwRuler:1 to:r]; } - (NSView *)horizontalRulerView { return [self _mwRuler:0]; } - (void)setHorizontalRulerView:(NSView *)r { [self _mwRuler:0 to:r]; }
- (BOOL)hasVerticalRuler { return _hasRuler[1]; } - (void)setHasVerticalRuler:(BOOL)f { _hasRuler[1] = f; [self tile]; } - (BOOL)hasHorizontalRuler { return _hasRuler[0]; } - (void)setHasHorizontalRuler:(BOOL)f { _hasRuler[0] = f; [self tile]; }
- (BOOL)rulersVisible { return _rulers; } - (void)setRulersVisible:(BOOL)f { _rulers = f; [self tile]; }
- (void)dealloc { [_ruler[0] release]; [_ruler[1] release]; [_contentView release]; [_backgroundColor release]; [_v release]; [_h release]; [_head release]; [super dealloc]; }
- (void)setContentView:(NSClipView *)c {
    if (c == _contentView) return;
    [_contentView removeFromSuperview]; [c retain]; [_contentView release]; _contentView = c;
    if (c && c.superview != self) { NSView *over = _head ?: _v ?: _h; if (over.superview == self) [self addSubview:c positioned:NSWindowBelow relativeTo:over]; else [self addSubview:c]; }
}
- (NSView *)documentView { return _contentView.documentView; }
- (void)setDocumentView:(NSView *)v { _contentView.documentView = v; [self tile]; }
- (NSSize)contentSize { return _contentView.frame.size; }
- (void)setHasVerticalScroller:(BOOL)f { _hasVerticalScroller = f; [self _mwShowScrollers]; }
- (void)setHasHorizontalScroller:(BOOL)f { _hasHorizontalScroller = f; [self _mwShowScrollers]; }
- (void)setFrameSize:(NSSize)s { [super setFrameSize:s]; [self tile]; }
/* a table's header stays above its rows */
- (void)tile {
    if (_tiling) return;
    _tiling = YES;
    NSView *doc = self.documentView, *hv = [doc isKindOfClass:[NSTableView class]] ? [(NSTableView *)doc headerView] : nil;
    CGFloat h = hv ? hv.frame.size.height ?: 23 : 0; NSRect b = self.bounds;
    if (hv && !_head) { _head = [[NSClipView alloc] initWithFrame:NSZeroRect]; [self addSubview:_head]; }
    if (_head && _head.documentView != hv) _head.documentView = hv;
    _head.hidden = !hv;
    if (_head) {
        _head.frame = NSMakeRect(0, self.isFlipped ? 0 : b.size.height - h, b.size.width, h);
        [_contentView setFrame:NSMakeRect(0, self.isFlipped ? h : 0, b.size.width, fmax(0, b.size.height - h))];
    }
    CGFloat room[2] = {0, 0}; for (int i = 0; i < 2; i++) { NSView *q = _ruler[i]; BOOL on = _rulers && _hasRuler[i] && q && [q class] != NSClassFromString(@"NSRulerView"); q.hidden = !on; if (on) { if (q.superview != self) [self addSubview:q]; room[i] = [q requiredThickness]; } }
    if (!hv && ![self _mwFloating]) {
        _ruled = room[0] > 0 || room[1] > 0; BOOL f = self.isFlipped; CGFloat in = fmax(0, b.size.height - room[0]);
        _contentView.frame = NSMakeRect(room[1], f ? room[0] : 0, fmax(0, b.size.width - room[1]), in); if (room[1] > 0) _ruler[1].frame = NSMakeRect(0, f ? room[0] : 0, room[1], in); if (room[0] > 0) _ruler[0].frame = NSMakeRect(room[1], f ? 0 : in, fmax(0, b.size.width - room[1]), room[0]);
    }
    if (!hv && [self _mwFloating]) [_contentView setFrame:NSInsetRect(b, 8, 10)];   /* inside its pane of glass */
    _tiling = NO;
    if ([doc isKindOfClass:[NSTextView class]]) [(NSTextView *)doc _mwLayout];   /* it fills what is seen, at least */
    [self _mwShowScrollers];
}
- (BOOL)_mwFloating { return [self.documentView isKindOfClass:[NSTableView class]] && [(NSTableView *)self.documentView _mwFloats]; }
- (NSScroller *)_mwMake:(NSRect)r { NSScroller *s = [[NSScroller alloc] initWithFrame:r]; [s _mwOver:self]; s.hidden = YES; return s; }
- (NSScroller *)verticalScroller { if (!_v && _hasVerticalScroller) _v = [self _mwMake:NSMakeRect(0, 0, 11, 100)]; return _v; }
- (NSScroller *)horizontalScroller { if (!_h && _hasHorizontalScroller) _h = [self _mwMake:NSMakeRect(0, 0, 100, 11)]; return _h; }
- (void)setVerticalScroller:(NSScroller *)s { [_v removeFromSuperview]; [s retain]; [_v release]; _v = s; [s _mwOver:self]; [self _mwShowScrollers]; }
- (void)setHorizontalScroller:(NSScroller *)s { [_h removeFromSuperview]; [s retain]; [_h release]; _h = s; [s _mwOver:self]; [self _mwShowScrollers]; }
- (void)drawRect:(NSRect)r {
    if (![self _mwFloating]) return;
    if (!_head.documentView && !NSEqualRects(_contentView.frame, NSInsetRect(self.bounds, 8, 10))) dispatch_async(dispatch_get_main_queue(), ^{ [self tile]; });   /* the app has said since that it is such a list */
    for (NSView *v = self.superview; v; v = v.superview) if ([v isKindOfClass:[NSVisualEffectView class]]) return;   /* it is on one already */
    mw_glass(NSInsetRect(self.bounds, 5, 5), 14, nil, 0);
}
- (void)_mwShowScrollers {
    if (_ruled) { _ruler[0].needsDisplay = YES; _ruler[1].needsDisplay = YES; }
    NSView *doc = self.documentView; NSRect c = _contentView.frame, d = doc.frame, b = _contentView.bounds; if ([self _mwFloating]) c.size.width += 3;
    BOOL v = _hasVerticalScroller && doc && d.size.height > b.size.height + 1, h = _hasHorizontalScroller && doc && d.size.width > b.size.width + 1;
    if (v || _v) {
        NSScroller *s = self.verticalScroller; s.hidden = !v;
        if (v) {
            if (s.superview != self) [self addSubview:s];
            s.frame = NSMakeRect(NSMaxX(c) - 11, c.origin.y + (h && !self.isFlipped ? 11 : 0), 11, fmax(0, c.size.height - (h ? 11 : 0)));
            double at = (b.origin.y - d.origin.y) / (d.size.height - b.size.height);
            s.knobProportion = b.size.height / d.size.height; s.doubleValue = _contentView.isFlipped || doc.isFlipped ? at : 1 - at; s.enabled = YES;
        }
    }
    if (h || _h) {
        NSScroller *s = self.horizontalScroller; s.hidden = !h;
        if (h) {
            if (s.superview != self) [self addSubview:s];
            s.frame = NSMakeRect(c.origin.x, self.isFlipped ? NSMaxY(c) - 11 : c.origin.y, fmax(0, c.size.width - (v ? 11 : 0)), 11);
            s.knobProportion = b.size.width / d.size.width; s.doubleValue = (b.origin.x - d.origin.x) / (d.size.width - b.size.width); s.enabled = YES;
        }
    }
}
- (void)_mwScrolled:(NSScroller *)s {   /* a scroller was dragged */
    NSRect d = self.documentView.frame, b = _contentView.bounds; double t = s.doubleValue;
    if (s == _v) b.origin.y = d.origin.y + (_contentView.isFlipped || self.documentView.isFlipped ? t : 1 - t) * (d.size.height - b.size.height);
    else b.origin.x = d.origin.x + t * (d.size.width - b.size.width);
    [_contentView scrollToPoint:b.origin];
}
@end
static void mw_text_option_set(id self, SEL _cmd, void *v) { }
@implementation NSText
- (void)dealloc { [_string release]; [_font release]; [_textColor release]; [_backgroundColor release]; [super dealloc]; }
- (BOOL)acceptsFirstResponder { return _editable || _selectable; }
- (void)keyDown:(NSEvent *)e { if (_editable) [self interpretKeyEvents:@[e]]; else [super keyDown:e]; }
- (void)insertText:(id)s { if (!_editable) return; NSString *t = [s isKindOfClass:[NSAttributedString class]] ? [s string] : s; self.string = [(_string ? _string : @"") stringByAppendingString:t]; }
- (void)deleteBackward:(id)s { if (_editable && [_string length]) self.string = [_string substringToIndex:[_string length] - 1]; }
/* the many text options apps set (spelling, substitutions, link detection...): accepted and ignored */
+ (BOOL)resolveInstanceMethod:(SEL)sel {
    const char *n = sel_getName(sel); size_t l = strlen(n);
    if (l > 4 && !strncmp(n, "set", 3) && strchr(n, ':') == n + l - 1) {
        class_addMethod(self, sel, (IMP)mw_text_option_set, "v@:@"); return YES;
    }
    return [super resolveInstanceMethod:sel];
}
@end
NSNotificationName const NSTextDidBeginEditingNotification = @"NSTextDidBeginEditingNotification", NSTextDidEndEditingNotification = @"NSTextDidEndEditingNotification",
    NSTextDidChangeNotification = @"NSTextDidChangeNotification", NSTextViewDidChangeSelectionNotification = @"NSTextViewDidChangeSelectionNotification";
/* a text view: the text is its NSTextStorage, laid out with its runs and paragraph styles (coretext.m); the selection
 * and a caret; clicking and dragging, typing, deleting, moving by character, word and line, and copy/paste. A window's
 * field editor is one too: on a single line it scrolls sideways, and over a password it shows dots.
 * ponytail: text an input method is still composing is not shown (only what it commits). */
/* a change that can be undone: what is at range now was old. Typing goes on in the same one */
@interface _MWEdit : NSObject { @public NSRange range, sel; NSAttributedString *old; } @end
@implementation _MWEdit - (void)dealloc { [old release]; [super dealloc]; } @end
@interface NSResponder (ScionUndo) - (NSUndoManager *)undoManager; @end
@interface NSTextView (ScionEmpty) - (NSAttributedString *)placeholderAttributedString; @end
@interface NSTextView (ScionDefaults) - (NSDictionary *)selectedTextAttributes; @end
@interface NSTextStorage (ScionSerial) - (uint64_t)_mwSerial; @end
@interface NSLayoutManager (ScionShown) - (uint64_t)_mwSerial; - (NSAttributedString *)_mwShown; - (NSRange)glyphRangeForBoundingRect:(NSRect)r inTextContainer:(NSTextContainer *)c; @end
@implementation NSTextView {
    NSTextStorage *_storage; NSLayoutManager *_lm; NSTextContainer *_tc; NSDictionary *_typing; NSColor *_ipColor;
    NSRange _sel; id<NSTextViewDelegate> _tvDelegate; BOOL _allowsUndo, _fieldEditor, _ending, _vres, _hres; NSInteger _movement; NSSize _minSize, _maxSize, _inset;
    _MWTextLayout *_layout; CGFloat _layoutWidth; NSUInteger _anchor;
    BOOL _single, _secure, _ours; NSTextAlignment _align; CGFloat _scrollX; _MWEdit *_edit; uint64_t _of; NSUndoManager *_undo;
}
@synthesize allowsUndo = _allowsUndo, fieldEditor = _fieldEditor, verticallyResizable = _vres, horizontallyResizable = _hres, minSize = _minSize, maxSize = _maxSize, textContainerInset = _inset;
/* a text view of this class inside a scroll view (macOS 10.14) */
+ (NSScrollView *)scrollableTextView {
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 240, 135)] autorelease];
    sv.hasVerticalScroller = YES;
    NSTextView *tv = [[[self alloc] initWithFrame:NSMakeRect(0, 0, 240, 135)] autorelease];
    tv.autoresizingMask = NSViewWidthSizable;
    sv.documentView = tv;
    return sv;
}
+ (NSScrollView *)scrollablePlainDocumentContentTextView { return [self scrollableTextView]; }
+ (NSScrollView *)scrollableDocumentContentTextView { return [self scrollableTextView]; }
- (instancetype)initWithFrame:(NSRect)r textContainer:(NSTextContainer *)c {
    if ((self = [super initWithFrame:r])) {
        _tc = c ? [c retain] : [[NSTextContainer alloc] initWithSize:NSMakeSize(r.size.width, 1e7)]; if (!c) _tc.widthTracksTextView = YES;
        _lm = [_tc.layoutManager ?: [[[NSLayoutManager alloc] init] autorelease] retain]; if (!_tc.layoutManager) [_lm addTextContainer:_tc];   /* a program may have made all three itself */
        _storage = [_lm.textStorage ?: [[[NSTextStorage alloc] init] autorelease] retain]; if (!_lm.textStorage) [_storage addLayoutManager:_lm];
        _tc.textView = self;
        self.editable = YES; self.selectable = YES; self.drawsBackground = YES; self.richText = YES;
        _vres = YES; _maxSize = NSMakeSize(1e7, 1e7);
        _typing = [@{NSFontAttributeName: [NSFont systemFontOfSize:12], NSForegroundColorAttributeName: [NSColor textColor]} copy];
    }
    return self;
}
- (instancetype)initWithFrame:(NSRect)r { return [self initWithFrame:r textContainer:nil]; }
/* the layout manager is given to another text */
- (void)_mwTakeStorage:(NSTextStorage *)s { if (!s || s == _storage) return; [s retain]; [_storage release]; _storage = s; _sel = NSMakeRange(0, 0); [_edit release]; _edit = nil; [self _mwLayout]; }
- (void)dealloc { _tc.textView = nil; [_undo removeAllActionsWithTarget:self]; [_undo release]; [_edit release]; [_storage release]; [_lm release]; [_tc release]; [_typing release]; [_ipColor release]; [_layout release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
- (NSTextStorage *)textStorage { return _storage; }
- (NSLayoutManager *)layoutManager { return _lm; }
- (NSTextContainer *)textContainer { return _tc; }
- (void)setTextContainer:(NSTextContainer *)c {
    if (c == _tc) return; [c retain]; _tc.textView = nil; [_tc release]; _tc = c; if (c.layoutManager && c.layoutManager != _lm) { [_lm autorelease]; _lm = [c.layoutManager retain]; [self _mwTakeStorage:_lm.textStorage]; } c.textView = self;
}
- (void)replaceTextContainer:(NSTextContainer *)c { self.textContainer = c; }
- (id<NSTextViewDelegate>)delegate { return _tvDelegate; }
- (void)setDelegate:(id<NSTextViewDelegate>)d { _tvDelegate = d; }
- (NSDictionary *)typingAttributes { return _typing; }
- (void)setTypingAttributes:(NSDictionary *)a { [_typing release]; _typing = [a copy]; }
- (NSColor *)insertionPointColor { return _ipColor ?: [NSColor textColor]; }
- (void)setInsertionPointColor:(NSColor *)c { [c retain]; [_ipColor release]; _ipColor = c; }
- (NSString *)string { return [[_storage.string copy] autorelease]; }
- (void)setString:(NSString *)s {
    [_storage replaceCharactersInRange:NSMakeRange(0, [_storage length]) withAttributedString:[[[NSAttributedString alloc] initWithString:s ?: @"" attributes:_typing] autorelease]];
    _sel = NSMakeRange([_storage length], 0); [self _mwLayout];
}
- (NSFont *)font { return [_storage length] ? [_storage attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] : _typing[NSFontAttributeName]; }
- (void)setFont:(NSFont *)f { if (!f) return; [self _mwType:NSFontAttributeName value:f]; }
- (NSColor *)textColor { return _typing[NSForegroundColorAttributeName]; }
- (void)setTextColor:(NSColor *)c { if (!c) return; [self _mwType:NSForegroundColorAttributeName value:c]; }
- (void)_mwType:(NSString *)k value:(id)v {
    NSMutableDictionary *t = [[_typing mutableCopy] autorelease]; t[k] = v; self.typingAttributes = t;
    if ([_storage length]) [_storage addAttribute:k value:v range:NSMakeRange(0, [_storage length])];
    self.needsDisplay = YES;
}
- (NSRange)selectedRange { return _sel; }
/* all of them come to the last one, which a program may have as its own. ponytail: one selection; of several, the first */
- (void)setSelectedRange:(NSRange)r { [self setSelectedRange:r affinity:NSSelectionAffinityDownstream stillSelecting:NO]; }
- (void)setSelectedRange:(NSRange)r affinity:(NSSelectionAffinity)a stillSelecting:(BOOL)f { NSUInteger n = [_storage length]; r.location = MIN(r.location, n); r.length = MIN(r.length, n - r.location); [self setSelectedRanges:@[[NSValue valueWithRange:r]] affinity:a stillSelecting:f]; }
- (void)setSelectedRanges:(NSArray *)a { if ([a count]) [self setSelectedRanges:a affinity:NSSelectionAffinityDownstream stillSelecting:NO]; }
- (void)setSelectedRanges:(NSArray *)a affinity:(NSSelectionAffinity)way stillSelecting:(BOOL)f {
    if (![a count]) return; NSRange r = [a[0] rangeValue], was = _sel; NSUInteger n = [_storage length]; r.location = MIN(r.location, n); r.length = MIN(r.length, n - r.location);
    _sel = r; self.needsDisplay = YES;
    if (_anchor != r.location && _anchor != NSMaxRange(r)) _anchor = r.location;   /* where Shift extends it from */
    /* typing continues in the style of the text before the caret */
    if (n && self.richText) { NSDictionary *t = [_storage attributesAtIndex:r.location ? r.location - 1 : 0 effectiveRange:NULL]; if ([t count]) self.typingAttributes = t; }
    if (f) return; NSNotification *note = [NSNotification notificationWithName:NSTextViewDidChangeSelectionNotification object:self userInfo:@{@"NSOldSelectedCharacterRange": [NSValue valueWithRange:was]}];
    if ([(id)_tvDelegate respondsToSelector:@selector(textViewDidChangeSelection:)]) [_tvDelegate textViewDidChangeSelection:note]; [[NSNotificationCenter defaultCenter] postNotification:note];
}
- (NSSelectionAffinity)selectionAffinity { return NSSelectionAffinityDownstream; }
- (NSArray *)selectedRanges { return @[[NSValue valueWithRange:_sel]]; }
- (BOOL)hasMarkedText { return NO; } - (NSRange)markedRange { return NSMakeRange(NSNotFound, 0); } - (NSAttributedString *)attributedString { return _storage; }
- (NSUndoManager *)undoManager {   /* ponytail: none for a window's field editor */
    if (_ours) return nil; if ([(id)_tvDelegate respondsToSelector:@selector(undoManagerForTextView:)]) return [(id)_tvDelegate undoManagerForTextView:self]; return [super undoManager];
}
- (void)breakUndoCoalescing { [_edit release]; _edit = nil; }
- (void)_mwUndoable:(NSRange)r with:(NSString *)t moved:(NSInteger)d {
    NSUndoManager *u = _allowsUndo ? self.undoManager : nil; if (!u.isUndoRegistrationEnabled || NSMaxRange(r) > [_storage length]) return;
    NSUInteger n = t ? [t length] : r.length; NSAttributedString *old = [_storage attributedSubstringFromRange:r]; id doc = self.window.windowController.document;
    if (t && _edit && !d && !u.isUndoing && !u.isRedoing && !(doc && ![doc isDocumentEdited]) && [t rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location == NSNotFound) {
        if (n && !r.length && r.location == NSMaxRange(_edit->range) && _edit->range.length) { _edit->range.length += n; return; }   /* typed after it */
        if (!n && !_edit->range.length && NSMaxRange(r) == _edit->range.location) { NSMutableAttributedString *m = [old mutableCopy]; [m appendAttributedString:_edit->old]; [_edit->old release]; _edit->old = m; _edit->range.location = r.location; return; }   /* erased before it */
    }
    _MWEdit *e = [[_MWEdit alloc] init]; e->range = NSMakeRange((NSUInteger)((NSInteger)r.location + d), n); e->old = [old copy]; e->sel = _sel;
    if (u != _undo) { [_undo removeAllActionsWithTarget:self]; [_undo release]; _undo = [u retain]; }
    [u registerUndoWithTarget:self selector:@selector(_mwUndo:) object:e]; if (!u.isUndoing && !u.isRedoing) [u setActionName:@"Typing"]; [_edit release]; _edit = e;
}
- (void)_mwUndo:(_MWEdit *)e {
    if (NSMaxRange(e->range) > [_storage length]) return; [self breakUndoCoalescing]; if (![self shouldChangeTextInRange:e->range replacementString:[e->old string]]) return;
    [_storage replaceCharactersInRange:e->range withAttributedString:e->old]; [self didChangeText]; [self breakUndoCoalescing]; self.selectedRange = e->sel; [self scrollRangeToVisible:_sel];
}
/* geometry: the text wrapped at the view's width less the insets and the container's line padding */
- (void)_mwEditorForSingleLine:(BOOL)single secure:(BOOL)secure alignment:(NSTextAlignment)a {
    _ours = YES; _single = single; _secure = secure; _align = a; _scrollX = 0; self.drawsBackground = !single; self.editable = YES; _tc.lineFragmentPadding = 5;
}
- (BOOL)isFieldEditor { return _fieldEditor; }
/* one line: how far it is scrolled so that the caret shows, or where its alignment puts it */
- (CGFloat)_mwLineX {
    CGFloat w = self.bounds.size.width, tw = ceil(mw_text_caret([self _mwLayoutNow], [_storage length], self.font).origin.x) + 1;
    if (tw <= w) { _scrollX = 0; return _align == NSTextAlignmentCenter ? floor((w - tw) / 2) : _align == NSTextAlignmentRight ? w - tw : 0; }
    CGFloat x = mw_text_caret([self _mwLayoutNow], [self _mwHead], self.font).origin.x;
    if (x < _scrollX) _scrollX = x;
    if (x > _scrollX + w - 1) _scrollX = x - w + 1;
    _scrollX = fmax(0, fmin(_scrollX, tw - w));
    return -_scrollX;
}
- (BOOL)_mwLong { return !_single && _hres && _tc.size.width >= 1e6 && !_tc.widthTracksTextView; }   /* lines are not wrapped: the view is as wide as the longest */
- (NSRect)_mwTextRect {
    NSRect b = self.bounds; CGFloat pad = _tc ? _tc.lineFragmentPadding : 5;
    if (_single) return NSMakeRect([self _mwLineX], 0, 1e6, b.size.height);
    if ([self _mwLong]) return NSMakeRect(_inset.width + pad, _inset.height, 1e6, b.size.height - 2 * _inset.height);
    return NSMakeRect(_inset.width + pad, _inset.height, fmax(1, b.size.width - 2 * (_inset.width + pad)), b.size.height - 2 * _inset.height);
}
/* the layout, kept while the text, its attributes and the width stay the same */
- (_MWTextLayout *)_mwLayoutNow {
    CGFloat w = _single ? 1e6 : [self _mwTextRect].size.width;
    uint64_t of = [_storage _mwSerial] + ([_lm _mwSerial] << 32);
    if (!_layout || w != _layoutWidth || of != _of) {
        NSAttributedString *shown = _secure && [_storage length] ? [[[NSAttributedString alloc] initWithString:mw_dots([_storage length]) attributes:_typing] autorelease] : [_lm _mwShown];
        _MWTextLayout *t = [mw_text_layout(shown, w, _layout) retain]; [_layout release]; _layout = t; _of = of; _layoutWidth = w;
    }
    return _layout;
}
- (NSSize)_mwTextSize:(NSString *)s {
    _MWTextLayout *t = [self _mwLayoutNow];
    CGFloat a, d; mw_font_metrics(self.font, &a, &d);
    return NSMakeSize(0, fmax(t->height, ceil(a + d)));
}
- (void)_mwLayout {
    if (_vres || [self _mwLong]) {   /* grow with the text, like a text view in a scroll view */
        CGFloat h = [self _mwTextSize:_storage.string].height + 2 * _inset.height;
        CGFloat want = fmin(fmax(h, _minSize.height), _maxSize.height), min = self.superview ? self.superview.bounds.size.height : 0;
        CGFloat w = self.frame.size.width; if ([self _mwLong]) w = fmin(fmax([_lm usedRectForTextContainer:_tc].size.width + 2 * _inset.width, self.superview ? self.superview.bounds.size.width : _minSize.width), _maxSize.width);
        if (fabs(fmax(want, min) - self.frame.size.height) > 0.5 || fabs(w - self.frame.size.width) > 0.5) [self setFrameSize:NSMakeSize(w, fmax(want, min))];
    }
    self.needsDisplay = YES;
}
- (void)drawViewBackgroundInRect:(NSRect)r { if (self.drawsBackground) mw_fill_round(self.bounds, 0, self.backgroundColor ?: [NSColor textBackgroundColor]); }
- (void)drawInsertionPointInRect:(NSRect)r color:(NSColor *)c turnedOn:(BOOL)f { if (!f) return; [c setFill]; NSRectFill(r); }
- (void)drawRect:(NSRect)r {
    [self drawViewBackgroundInRect:r];
    NSRect t = [self _mwTextRect]; NSPoint at = NSMakePoint(t.origin.x - (_single ? 0 : _tc.lineFragmentPadding), t.origin.y); BOOL own = !_single && [_lm class] != [NSLayoutManager class];
    _MWTextLayout *l = [self _mwLayoutNow]; NSRange seen = own ? [_lm glyphRangeForBoundingRect:NSOffsetRect(NSIntersectionRect(r, self.visibleRect), -at.x, -at.y) inTextContainer:_tc] : NSMakeRange(0, 0);
    if (own) [_lm drawBackgroundForGlyphRange:seen atPoint:at];
    if (_sel.length && self.isSelectable) { NSColor *hi = self.selectedTextAttributes[NSBackgroundColorAttributeName] ?: [NSColor selectedTextBackgroundColor];
        for (NSValue *v in mw_text_rects(l, _sel)) { NSRect q = v.rectValue; q.origin.x += t.origin.x; q.origin.y += t.origin.y; if (NSIntersectsRect(q, r)) mw_fill_round(q, 0, hi); } }
    if (![_storage length] && !_single) [[self placeholderAttributedString] drawAtPoint:t.origin];
    if (own) [_lm drawGlyphsForGlyphRange:seen atPoint:at]; else mw_text_layout_draw(l, t.origin);   /* a layout manager of the program's draws more: what is not seen, for one */
    if (self.window.firstResponder == self && self.isEditable && !_sel.length) {
        NSRect c = mw_text_caret(l, _sel.location, self.font);
        [self drawInsertionPointInRect:NSMakeRect(t.origin.x + c.origin.x, t.origin.y + c.origin.y, 1, c.size.height) color:self.insertionPointColor turnedOn:YES];
    }
}
- (NSUInteger)characterIndexForInsertionAtPoint:(NSPoint)p {
    NSRect t = [self _mwTextRect];
    return mw_text_index([self _mwLayoutNow], NSMakePoint(p.x - t.origin.x, p.y - t.origin.y));
}
- (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)ar {
    NSRect t = [self _mwTextRect], c = mw_text_caret([self _mwLayoutNow], r.location, self.font);
    c.origin.x += t.origin.x; c.origin.y += t.origin.y;
    if (ar) *ar = r;
    return [self.window convertRectToScreen:[self convertRect:c toView:nil]];
}
- (BOOL)acceptsFirstResponder { return self.isSelectable; }
- (BOOL)becomeFirstResponder {
    if ([(id)_tvDelegate respondsToSelector:@selector(textShouldBeginEditing:)] && ![_tvDelegate textShouldBeginEditing:self]) return NO;
    NSNotification *n = [NSNotification notificationWithName:NSTextDidBeginEditingNotification object:self];
    if ([(id)_tvDelegate respondsToSelector:@selector(textDidBeginEditing:)]) [_tvDelegate textDidBeginEditing:n];
    [[NSNotificationCenter defaultCenter] postNotification:n];
    self.needsDisplay = YES; return YES;
}
- (BOOL)resignFirstResponder {
    if (!_ending && [(id)_tvDelegate respondsToSelector:@selector(textShouldEndEditing:)] && ![_tvDelegate textShouldEndEditing:self]) return NO;
    if (_ending) return YES;   /* the delegate takes a field editor out of its window: that resigns again */
    _ending = YES;
    NSNotification *n = [NSNotification notificationWithName:NSTextDidEndEditingNotification object:self userInfo:@{@"NSTextMovement": @(_movement)}];
    _movement = 0;
    if ([(id)_tvDelegate respondsToSelector:@selector(textDidEndEditing:)]) [_tvDelegate textDidEndEditing:n];
    [[NSNotificationCenter defaultCenter] postNotification:n];
    _ending = NO;
    self.needsDisplay = YES; return YES;
}
- (void)mouseDown:(NSEvent *)e {
    [self.window makeFirstResponder:self]; [self breakUndoCoalescing];
    NSUInteger i = [self characterIndexForInsertionAtPoint:[self convertPoint:e.locationInWindow fromView:nil]];
    if (e.clickCount >= 2) {   /* a word, or the paragraph */
        NSString *s = _storage.string;
        if (e.clickCount >= 3 || ![s length]) { self.selectedRange = [s paragraphRangeForRange:NSMakeRange(MIN(i, [s length]), 0)]; return; }
        NSUInteger a = MIN(i, [s length] - 1), b = a;
        NSCharacterSet *w = [NSCharacterSet alphanumericCharacterSet];
        while (a > 0 && [w characterIsMember:[s characterAtIndex:a - 1]]) a--;
        while (b < [s length] && [w characterIsMember:[s characterAtIndex:b]]) b++;
        self.selectedRange = NSMakeRange(a, MAX(b, a + 1) - a);
        return;
    }
    if (e.modifierFlags & NSEventModifierFlagShift) { [self _mwMove:i extend:YES]; return; }
    _anchor = i;
    self.selectedRange = NSMakeRange(i, 0);
}
- (void)mouseDragged:(NSEvent *)e {
    NSUInteger i = [self characterIndexForInsertionAtPoint:[self convertPoint:e.locationInWindow fromView:nil]];
    self.selectedRange = NSMakeRange(MIN(_anchor, i), (NSUInteger)labs((long)i - (long)_anchor));
}
/* Ctrl (or Command) with C, X, V or A when no menu took it: an app without an Edit menu still copies and pastes */
- (void)keyDown:(NSEvent *)e {
    NSEventModifierFlags m = e.modifierFlags & (NSEventModifierFlagControl | NSEventModifierFlagCommand | NSEventModifierFlagOption);
    if (m == NSEventModifierFlagControl || m == NSEventModifierFlagCommand) {
        NSString *k = [e.charactersIgnoringModifiers lowercaseString];
        SEL s = [k isEqualToString:@"c"] ? @selector(copy:) : [k isEqualToString:@"x"] ? @selector(cut:) : [k isEqualToString:@"v"] ? @selector(paste:) : [k isEqualToString:@"a"] ? @selector(selectAll:)
              : [k isEqualToString:@"z"] ? (e.modifierFlags & NSEventModifierFlagShift ? @selector(redo:) : @selector(undo:)) : 0;
        if (s == @selector(undo:) || s == @selector(redo:)) { if (self.undoManager) [NSApp sendAction:s to:nil from:self]; return; }
        if (s) { ((void (*)(id, SEL, id))objc_msgSend)(self, s, self); return; }
        unichar c = [k length] ? [k characterAtIndex:0] : 0;
        if (c >= 0x20 && c < 0x7f) { [super keyDown:e]; return; }   /* another shortcut, not text */
    }
    if (self.isEditable || self.isSelectable) [self interpretKeyEvents:@[e]]; else [super keyDown:e];
}
- (NSMenu *)menuForEvent:(NSEvent *)e {
    if (self.menu || !self.isSelectable) return self.menu;
    NSMenu *m = [[[NSMenu alloc] initWithTitle:@""] autorelease]; BOOL es = [[NSLocale preferredLanguages].firstObject hasPrefix:@"es"]; [self _mwSpellMenu:m at:[self characterIndexForInsertionAtPoint:[self convertPoint:e.locationInWindow fromView:nil]]];
    if (self.isEditable) [m addItemWithTitle:es ? @"Cortar" : @"Cut" action:@selector(cut:) keyEquivalent:@""].target = self;
    [m addItemWithTitle:es ? @"Copiar" : @"Copy" action:@selector(copy:) keyEquivalent:@""].target = self;
    if (self.isEditable) [m addItemWithTitle:es ? @"Pegar" : @"Paste" action:@selector(paste:) keyEquivalent:@""].target = self;
    [m addItemWithTitle:es ? @"Seleccionar todo" : @"Select All" action:@selector(selectAll:) keyEquivalent:@""].target = self;
    return m;
}
- (void)doCommandBySelector:(SEL)s {
    if ([(id)_tvDelegate respondsToSelector:@selector(textView:doCommandBySelector:)] && [_tvDelegate textView:self doCommandBySelector:s]) return;
    if ([self respondsToSelector:s]) ((void (*)(id, SEL, id))objc_msgSend)(self, s, self);
}
- (BOOL)shouldChangeTextInRange:(NSRange)r replacementString:(NSString *)s {
    if (!self.isEditable) return NO;
    if ([(id)_tvDelegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementString:)] && ![_tvDelegate textView:self shouldChangeTextInRange:r replacementString:s]) return NO;
    [self _mwUndoable:r with:s moved:0]; return YES;
}
- (void)didChangeText {
    [self _mwLayout]; [self _mwSpellSoon];
    NSNotification *n = [NSNotification notificationWithName:NSTextDidChangeNotification object:self];
    if ([(id)_tvDelegate respondsToSelector:@selector(textDidChange:)]) [_tvDelegate textDidChange:n];
    [[NSNotificationCenter defaultCenter] postNotification:n];
}
- (void)_mwReplace:(NSRange)r with:(NSString *)t {
    if (![self shouldChangeTextInRange:r replacementString:t]) return;
    [_storage replaceCharactersInRange:r withAttributedString:[[[NSAttributedString alloc] initWithString:t attributes:_typing] autorelease]];
    _sel = NSMakeRange(r.location + [t length], 0); _anchor = _sel.location;
    [self didChangeText];
    self.selectedRange = _sel;
    [self scrollRangeToVisible:_sel];
}
- (void)insertText:(id)s replacementRange:(NSRange)r {
    NSString *t = [s isKindOfClass:[NSAttributedString class]] ? [s string] : s;
    if (!self.isEditable) return;
    if (_single) t = [[t componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];   /* a pasted line break */
    [self _mwReplace:r.location == NSNotFound ? _sel : r with:t ?: @""];
}
- (void)insertText:(id)s { [self insertText:s replacementRange:NSMakeRange(NSNotFound, 0)]; }
- (void)insertNewline:(id)s {
    if (!_fieldEditor) { [self insertText:@"\n"]; return; }
    id d = _tvDelegate;
    _movement = 0x10;   /* NSReturnTextMovement */
    [self.window makeFirstResponder:[d isKindOfClass:[NSTableView class]] ? d : nil];
}
- (void)insertLineBreak:(id)s { [self insertText:@"\n"]; }
- (void)insertNewlineIgnoringFieldEditor:(id)s { [self insertText:@"\n"]; }
- (void)insertTab:(id)s { if (_fieldEditor) [self.window selectNextKeyView:self]; else [self insertText:@"\t"]; }
- (void)insertBacktab:(id)s { [self.window selectPreviousKeyView:self]; }
- (void)deleteBackward:(id)s {
    if (_sel.length) [self _mwReplace:_sel with:@""];
    else if (_sel.location > 0) { NSRange c = [_storage.string rangeOfComposedCharacterSequenceAtIndex:_sel.location - 1]; [self _mwReplace:c with:@""]; }
}
- (void)deleteForward:(id)s {
    if (_sel.length) [self _mwReplace:_sel with:@""];
    else if (_sel.location < [_storage length]) [self _mwReplace:[_storage.string rangeOfComposedCharacterSequenceAtIndex:_sel.location] with:@""];
}
/* the end of the selection that moves (the other one is the anchor), and moving it */
- (NSUInteger)_mwHead { return _sel.length && _anchor == NSMaxRange(_sel) ? _sel.location : NSMaxRange(_sel); }
- (void)_mwMove:(NSUInteger)i extend:(BOOL)x {
    i = MIN(i, [_storage length]);
    if (!x) _anchor = i; [self breakUndoCoalescing];
    self.selectedRange = NSMakeRange(MIN(_anchor, i), MAX(_anchor, i) - MIN(_anchor, i));
    [self scrollRangeToVisible:NSMakeRange(i, 0)];
}
- (NSUInteger)_mwBefore:(NSUInteger)i { return i ? [_storage.string rangeOfComposedCharacterSequenceAtIndex:i - 1].location : 0; }
- (NSUInteger)_mwAfter:(NSUInteger)i { return i < [_storage length] ? NSMaxRange([_storage.string rangeOfComposedCharacterSequenceAtIndex:i]) : i; }
/* over what separates words, then over the word; a password is one word, its spaces are nobody's business */
- (NSUInteger)_mwWord:(NSUInteger)i dir:(int)d {
    NSString *s = _storage.string; NSUInteger n = [s length];
    if (_secure) return d < 0 ? 0 : n;
    NSCharacterSet *w = [NSCharacterSet alphanumericCharacterSet];
    if (d < 0) { while (i > 0 && ![w characterIsMember:[s characterAtIndex:i - 1]]) i--; while (i > 0 && [w characterIsMember:[s characterAtIndex:i - 1]]) i--; }
    else { while (i < n && ![w characterIsMember:[s characterAtIndex:i]]) i++; while (i < n && [w characterIsMember:[s characterAtIndex:i]]) i++; }
    return i;
}
- (NSUInteger)_mwLineStart:(NSUInteger)i { return [_storage.string lineRangeForRange:NSMakeRange(i, 0)].location; }
- (NSUInteger)_mwLineEnd:(NSUInteger)i { NSRange l = [_storage.string lineRangeForRange:NSMakeRange(i, 0)]; NSUInteger e = NSMaxRange(l); if (e > l.location && [_storage.string characterAtIndex:e - 1] == '\n') e--; return e; }
- (NSUInteger)_mwVertical:(NSUInteger)i dir:(int)d { NSUInteger r = mw_text_vertical([self _mwLayoutNow], i, d, self.font); return r == NSNotFound ? (d < 0 ? 0 : [_storage length]) : r; }
- (NSUInteger)_mwPage:(int)d {
    CGFloat h = self.superview ? self.superview.bounds.size.height : self.bounds.size.height; NSUInteger i = [self _mwHead];
    CGFloat line = fmax(1, mw_text_caret([self _mwLayoutNow], i, self.font).size.height);
    for (int k = (int)fmax(1, h / line - 1); k > 0; k--) i = [self _mwVertical:i dir:d];
    return i;
}
#define MOVE(name, ...) \
    - (void)name:(id)s { NSUInteger h = [self _mwHead]; [self _mwMove:(__VA_ARGS__) extend:NO]; } \
    - (void)name##AndModifySelection:(id)s { NSUInteger h = [self _mwHead]; [self _mwMove:(__VA_ARGS__) extend:YES]; }
- (void)moveLeft:(id)s { [self _mwMove:_sel.length ? _sel.location : [self _mwBefore:_sel.location] extend:NO]; }
- (void)moveRight:(id)s { [self _mwMove:_sel.length ? NSMaxRange(_sel) : [self _mwAfter:_sel.location] extend:NO]; }
- (void)moveLeftAndModifySelection:(id)s { [self _mwMove:[self _mwBefore:[self _mwHead]] extend:YES]; }
- (void)moveRightAndModifySelection:(id)s { [self _mwMove:[self _mwAfter:[self _mwHead]] extend:YES]; }
- (BOOL)shouldChangeTextInRanges:(NSArray *)r replacementStrings:(NSArray *)t {   /* (the ranges are of the text before any of the changes) */
    if (r.count == 1) return [self shouldChangeTextInRange:[r[0] rangeValue] replacementString:t[0]]; if (!self.isEditable) return NO;
    if ([(id)_tvDelegate respondsToSelector:@selector(textView:shouldChangeTextInRanges:replacementStrings:)] && ![(id)_tvDelegate textView:self shouldChangeTextInRanges:r replacementStrings:t]) return NO;
    NSInteger d = 0; [self breakUndoCoalescing]; for (NSUInteger i = 0; i < r.count; i++) { NSRange x = [r[i] rangeValue]; [self _mwUndoable:x with:t ? t[i] : nil moved:d]; if (t) d += (NSInteger)[t[i] length] - (NSInteger)x.length; }
    [self breakUndoCoalescing]; return YES;
}
- (void)moveBackward:(id)s { [self moveLeft:s]; }
- (void)moveForward:(id)s { [self moveRight:s]; }
- (void)moveBackwardAndModifySelection:(id)s { [self moveLeftAndModifySelection:s]; }
- (void)moveForwardAndModifySelection:(id)s { [self moveRightAndModifySelection:s]; }
MOVE(moveUp, [self _mwVertical:h dir:-1])
MOVE(moveDown, [self _mwVertical:h dir:1])
MOVE(moveWordLeft, [self _mwWord:h dir:-1])
MOVE(moveWordRight, [self _mwWord:h dir:1])
MOVE(moveWordBackward, [self _mwWord:h dir:-1])
MOVE(moveWordForward, [self _mwWord:h dir:1])
MOVE(moveToBeginningOfLine, [self _mwLineStart:h])
MOVE(moveToEndOfLine, [self _mwLineEnd:h])
MOVE(moveToLeftEndOfLine, [self _mwLineStart:h])
MOVE(moveToRightEndOfLine, [self _mwLineEnd:h])
MOVE(moveToBeginningOfDocument, (void)h, 0)
MOVE(moveToEndOfDocument, (void)h, [_storage length])
MOVE(pageUp, (void)h, [self _mwPage:-1])
MOVE(pageDown, (void)h, [self _mwPage:1])
#undef MOVE
- (void)_mwDeleteTo:(NSUInteger)i { if (_sel.length) [self _mwReplace:_sel with:@""]; else if (i != _sel.location) [self _mwReplace:NSMakeRange(MIN(i, _sel.location), MAX(i, _sel.location) - MIN(i, _sel.location)) with:@""]; }
- (void)deleteWordBackward:(id)s { [self _mwDeleteTo:[self _mwWord:_sel.location dir:-1]]; }
- (void)deleteWordForward:(id)s { [self _mwDeleteTo:[self _mwWord:_sel.location dir:1]]; }
- (void)deleteToBeginningOfLine:(id)s { [self _mwDeleteTo:[self _mwLineStart:_sel.location]]; }
- (void)deleteToEndOfLine:(id)s { [self _mwDeleteTo:[self _mwLineEnd:_sel.location]]; }
- (void)selectAll:(id)s { self.selectedRange = NSMakeRange(0, [_storage length]); }
- (void)cancelOperation:(id)s { }
- (void)complete:(id)s { }   /* ponytail: no completion list */
- (NSRange)rangeForUserCompletion { return NSMakeRange(_sel.location, 0); }
- (void)checkTextInDocument:(id)s { } - (void)showFindIndicatorForRange:(NSRange)r { }
- (void)copy:(id)s {
    if (!_sel.length || _secure) return;   /* a password is not copied */
    NSPasteboard *pb = [NSPasteboard generalPasteboard]; [pb clearContents]; [pb setString:[_storage.string substringWithRange:_sel] forType:NSPasteboardTypeString];
}
- (void)cut:(id)s { if (_sel.length && self.isEditable && !_secure) { [self copy:s]; [self _mwReplace:_sel with:@""]; } }
- (void)paste:(id)s { NSString *t = [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString]; if (t) [self insertText:t]; }
- (void)pasteAsPlainText:(id)s { [self paste:s]; }
- (void)scrollRangeToVisible:(NSRange)r {
    if (_ours || ![self.superview isKindOfClass:[NSClipView class]]) return;
    NSRect t = [self _mwTextRect], c = mw_text_caret([self _mwLayoutNow], r.location, self.font);
    [self scrollRectToVisible:NSOffsetRect(c, t.origin.x, t.origin.y)];
}
- (void)setFrameSize:(NSSize)s {
    BOOL other = s.width != self.frame.size.width; [super setFrameSize:s]; if (_tc && _tc.size.width < 1e6) _tc.size = NSMakeSize(s.width, _tc.size.height);
    if (other && !_single && ![self _mwLong] && [self.superview isKindOfClass:[NSClipView class]]) [self _mwLayout];   /* wrapped anew: as high as it is now */
}
- (void)sizeToFit { [self _mwLayout]; }
@end

/* ---------------------------------------------------------------- NSStackView: lays its arranged views out in a row or column */
/* what it asks of its views is in layout.m (stack_terms), solved with everybody else's constraints */
@implementation NSStackView { NSMutableArray *_arranged; NSMapTable *_custom, *_gravity, *_visible; float _hug[2], _clip[2]; }
+ (instancetype)stackViewWithViews:(NSArray *)v { NSStackView *s = [[[self alloc] initWithFrame:NSZeroRect] autorelease]; for (NSView *x in v) [s addArrangedSubview:x]; return s; }
- (instancetype)initWithFrame:(NSRect)r {
    if ((self = [super initWithFrame:r])) {
        _arranged = [[NSMutableArray alloc] init]; _spacing = 8; _detachesHiddenViews = YES;
        _alignment = NSLayoutAttributeCenterY; _distribution = NSStackViewDistributionGravityAreas;
        _custom = [[NSMapTable alloc] init]; _gravity = [[NSMapTable alloc] init]; _visible = [[NSMapTable alloc] init];
        _hug[0] = _hug[1] = NSLayoutPriorityDefaultLow; _clip[0] = _clip[1] = NSLayoutPriorityRequired;
    }
    return self;
}
- (void)dealloc { [_arranged release]; [_custom release]; [_gravity release]; [_visible release]; [super dealloc]; }
- (void)setOrientation:(NSUserInterfaceLayoutOrientation)o {
    _orientation = o;
    if (o == NSUserInterfaceLayoutOrientationVertical && _alignment == NSLayoutAttributeCenterY) _alignment = NSLayoutAttributeCenterX;
    if (o == NSUserInterfaceLayoutOrientationHorizontal && _alignment == NSLayoutAttributeCenterX) _alignment = NSLayoutAttributeCenterY;
    self.needsLayout = YES;
}
- (void)setAlignment:(NSLayoutAttribute)a { _alignment = a; self.needsLayout = YES; }
- (void)setDistribution:(NSStackViewDistribution)d { _distribution = d; self.needsLayout = YES; }
- (void)setSpacing:(CGFloat)s { _spacing = s; self.needsLayout = YES; }
- (void)setEdgeInsets:(NSEdgeInsets)e { _edgeInsets = e; self.needsLayout = YES; }
- (NSArray *)arrangedSubviews { return [[_arranged copy] autorelease]; }
- (NSArray *)views { return [self arrangedSubviews]; }
- (NSArray *)detachedViews { NSMutableArray *a = [[_arranged mutableCopy] autorelease]; [a removeObjectsInArray:[self _shown]]; return a; }
- (NSStackViewGravity)_mwGravityOf:(NSView *)v { NSNumber *n = [_gravity objectForKey:v]; return n ? (NSStackViewGravity)[n integerValue] : NSStackViewGravityLeading; }
- (void)_mwInsert:(NSView *)v at:(NSUInteger)i gravity:(NSStackViewGravity)g {
    [[v retain] autorelease];
    [_arranged removeObjectIdenticalTo:v];
    [_arranged insertObject:v atIndex:MIN(i, [_arranged count])];
    [_gravity setObject:@(g) forKey:v];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    if (v.superview != self) [self addSubview:v];
    self.needsLayout = YES;
}
/* in the area of the view before it */
- (void)insertArrangedSubview:(NSView *)v atIndex:(NSInteger)i {
    NSUInteger at = i < 0 ? 0 : MIN((NSUInteger)i, [_arranged count]);
    [self _mwInsert:v at:at gravity:at ? [self _mwGravityOf:_arranged[at - 1]] : NSStackViewGravityLeading];
}
- (void)addArrangedSubview:(NSView *)v { [self insertArrangedSubview:v atIndex:(NSInteger)[_arranged count]]; }
- (void)removeArrangedSubview:(NSView *)v { [_arranged removeObjectIdenticalTo:v]; [_gravity removeObjectForKey:v]; [_custom removeObjectForKey:v]; [_visible removeObjectForKey:v]; self.needsLayout = YES; }
- (void)willRemoveSubview:(NSView *)v { [self removeArrangedSubview:v]; }
- (void)addView:(NSView *)v inGravity:(NSStackViewGravity)g { [self insertView:v atIndex:[[self viewsInGravity:g] count] inGravity:g]; }
- (void)insertView:(NSView *)v atIndex:(NSUInteger)i inGravity:(NSStackViewGravity)g {
    NSUInteger before = 0; for (NSView *x in _arranged) if ([self _mwGravityOf:x] < g) before++;
    [self _mwInsert:v at:before + MIN(i, [[self viewsInGravity:g] count]) gravity:g];
}
- (void)removeView:(NSView *)v { [v removeFromSuperview]; }
- (void)setViews:(NSArray *)v inGravity:(NSStackViewGravity)g { for (NSView *x in [self viewsInGravity:g]) if (![v containsObject:x]) [x removeFromSuperview]; else [self removeArrangedSubview:x]; for (NSView *x in v) [self addView:x inGravity:g]; }
- (NSArray *)viewsInGravity:(NSStackViewGravity)g { NSMutableArray *a = [NSMutableArray array]; for (NSView *v in _arranged) if ([self _mwGravityOf:v] == g) [a addObject:v]; return a; }
- (void)setCustomSpacing:(CGFloat)s afterView:(NSView *)v { if (s == FLT_MAX) [_custom removeObjectForKey:v]; else [_custom setObject:@(s) forKey:v]; self.needsLayout = YES; }   /* NSStackViewSpacingUseDefault */
- (CGFloat)customSpacingAfterView:(NSView *)v { NSNumber *n = [_custom objectForKey:v]; return n ? [n doubleValue] : _spacing; }
- (void)setHuggingPriority:(NSLayoutPriority)p forOrientation:(NSLayoutConstraintOrientation)o { _hug[o & 1] = p; self.needsLayout = YES; }
- (NSLayoutPriority)huggingPriorityForOrientation:(NSLayoutConstraintOrientation)o { return _hug[o & 1]; }
- (void)setClippingResistancePriority:(NSLayoutPriority)p forOrientation:(NSLayoutConstraintOrientation)o { _clip[o & 1] = p; self.needsLayout = YES; }
- (NSLayoutPriority)clippingResistancePriorityForOrientation:(NSLayoutConstraintOrientation)o { return _clip[o & 1]; }
/* ponytail: 0 (not visible) detaches the view; the priorities between do not drop views when there is no room */
- (void)setVisibilityPriority:(float)p forView:(NSView *)v { [_visible setObject:@(p) forKey:v]; v.hidden = p <= 0; self.needsLayout = YES; }
- (float)visibilityPriorityForView:(NSView *)v { NSNumber *n = [_visible objectForKey:v]; return n ? [n floatValue] : NSLayoutPriorityRequired; }
- (NSArray *)_shown { NSMutableArray *a = [NSMutableArray array]; for (NSView *v in _arranged) if (!(v.isHidden && _detachesHiddenViews)) [a addObject:v]; return a; }
@end

/* ---------------------------------------------------------------- NSGridView: rows x columns, sized to the cells' contents */
@implementation NSGridCell
@synthesize column = _column, row = _row;
+ (NSView *)emptyContentView { static NSView *v; if (!v) v = [[NSView alloc] initWithFrame:NSZeroRect]; return v; }
- (void)dealloc { [_contentView release]; [_customPlacementConstraints release]; [super dealloc]; }
- (void)_mwSetColumn:(NSGridColumn *)c row:(NSGridRow *)r { _column = c; _row = r; }
- (void)_mwMergeInto:(NSGridCell *)h { objc_setAssociatedObject(self, "mw_head", h, OBJC_ASSOCIATION_ASSIGN); } - (NSGridCell *)_mwMergeHead { return objc_getAssociatedObject(self, "mw_head"); }
@end
@interface NSGridColumn () { @public NSGridView *_grid; } @end
@interface NSGridRow () { @public NSGridView *_grid; } @end
@interface NSGridView () { @public NSMutableArray *_rows, *_cols, *_cells; /* _cells: rows of NSGridCell */ } @end
@implementation NSGridColumn
- (NSInteger)numberOfCells { return (NSInteger)[_grid->_rows count]; }
- (NSGridCell *)cellAtIndex:(NSInteger)i { return [_grid cellAtColumnIndex:[_grid indexOfColumn:self] rowIndex:i]; }
- (void)mergeCellsInRange:(NSRange)r { NSGridCell *h = r.length ? [self cellAtIndex:(NSInteger)r.location] : nil; for (NSUInteger i = 1; i < r.length; i++) [[self cellAtIndex:(NSInteger)(r.location + i)] _mwMergeInto:h]; _grid.needsLayout = YES; }
- (void)setWidth:(CGFloat)w { _width = w; _grid.needsLayout = YES; }
- (void)setHidden:(BOOL)h { _hidden = h; [_grid _mwLinesHidden]; }
@end
@implementation NSGridRow
- (NSInteger)numberOfCells { return (NSInteger)[_grid->_cols count]; }
- (NSGridCell *)cellAtIndex:(NSInteger)i { return [_grid cellAtColumnIndex:i rowIndex:[_grid indexOfRow:self]]; }
- (void)mergeCellsInRange:(NSRange)r { NSGridCell *h = r.length ? [self cellAtIndex:(NSInteger)r.location] : nil; for (NSUInteger i = 1; i < r.length; i++) [[self cellAtIndex:(NSInteger)(r.location + i)] _mwMergeInto:h]; _grid.needsLayout = YES; }
- (void)setHeight:(CGFloat)h { _height = h; _grid.needsLayout = YES; }
- (void)setHidden:(BOOL)h { _hidden = h; [_grid _mwLinesHidden]; }
@end
@implementation NSGridView
+ (instancetype)gridViewWithNumberOfColumns:(NSInteger)c rows:(NSInteger)r {
    NSGridView *g = [[[self alloc] initWithFrame:NSZeroRect] autorelease];
    for (NSInteger i = 0; i < c; i++) [g addColumnWithViews:@[]];
    for (NSInteger i = 0; i < r; i++) [g addRowWithViews:@[]];
    return g;
}
+ (instancetype)gridViewWithViews:(NSArray *)rows { NSGridView *g = [[[self alloc] initWithFrame:NSZeroRect] autorelease]; for (NSArray *r in rows) [g addRowWithViews:r]; return g; }
- (instancetype)initWithFrame:(NSRect)r {
    if ((self = [super initWithFrame:r])) {
        _rows = [[NSMutableArray alloc] init]; _cols = [[NSMutableArray alloc] init]; _cells = [[NSMutableArray alloc] init];
        _rowSpacing = 6; _columnSpacing = 6; _xPlacement = NSGridCellPlacementLeading; _yPlacement = NSGridCellPlacementCenter;
    }
    return self;
}
- (void)dealloc { [_rows release]; [_cols release]; [_cells release]; [super dealloc]; }
- (NSInteger)numberOfRows { return (NSInteger)[_rows count]; }
- (NSInteger)numberOfColumns { return (NSInteger)[_cols count]; }
- (NSGridRow *)rowAtIndex:(NSInteger)i { return [_rows objectAtIndex:(NSUInteger)i]; }
- (NSGridColumn *)columnAtIndex:(NSInteger)i { return [_cols objectAtIndex:(NSUInteger)i]; }
- (NSInteger)indexOfRow:(NSGridRow *)r { NSUInteger i = [_rows indexOfObjectIdenticalTo:r]; return i == NSNotFound ? -1 : (NSInteger)i; }
- (NSInteger)indexOfColumn:(NSGridColumn *)c { NSUInteger i = [_cols indexOfObjectIdenticalTo:c]; return i == NSNotFound ? -1 : (NSInteger)i; }
- (NSGridCell *)cellAtColumnIndex:(NSInteger)c rowIndex:(NSInteger)r { return _cells[(NSUInteger)r][(NSUInteger)c]; }
- (NSGridCell *)cellForView:(NSView *)v { for (NSArray *r in _cells) for (NSGridCell *c in r) if (c.contentView == v) return c; return nil; }
- (NSGridCell *)_newCell:(NSView *)v col:(NSGridColumn *)c row:(NSGridRow *)r {
    NSGridCell *cell = [[[NSGridCell alloc] init] autorelease];
    [cell _mwSetColumn:c row:r];
    if (v && v != [NSGridCell emptyContentView]) { cell.contentView = v; v.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:v]; }
    return cell;
}
- (NSGridColumn *)_addColumn { NSGridColumn *c = [[[NSGridColumn alloc] init] autorelease]; c->_grid = self; [_cols addObject:c]; for (NSUInteger i = 0; i < [_rows count]; i++) [_cells[i] addObject:[self _newCell:nil col:c row:_rows[i]]]; return c; }
- (NSGridRow *)insertRowAtIndex:(NSInteger)idx withViews:(NSArray *)views {
    while ([_cols count] < [views count]) [self _addColumn];
    NSGridRow *r = [[[NSGridRow alloc] init] autorelease];
    r->_grid = self;
    NSMutableArray *cells = [NSMutableArray array];
    for (NSUInteger i = 0; i < [_cols count]; i++) [cells addObject:[self _newCell:i < [views count] ? views[i] : nil col:_cols[i] row:r]];
    NSUInteger at = (NSUInteger)(idx < 0 ? 0 : idx > (NSInteger)[_rows count] ? (NSInteger)[_rows count] : idx);
    [_rows insertObject:r atIndex:at];
    [_cells insertObject:cells atIndex:at];
    self.needsLayout = YES;
    return r;
}
- (NSGridRow *)addRowWithViews:(NSArray *)v { return [self insertRowAtIndex:(NSInteger)[_rows count] withViews:v]; }
- (NSGridColumn *)addColumnWithViews:(NSArray *)v {
    NSGridColumn *c = [self _addColumn];
    for (NSUInteger i = 0; i < [v count] && i < [_rows count]; i++) { NSGridCell *cell = _cells[i][[_cols count] - 1]; cell.contentView = v[i]; [v[i] setTranslatesAutoresizingMaskIntoConstraints:NO]; [self addSubview:v[i]]; }
    self.needsLayout = YES;
    return c;
}
- (NSGridColumn *)insertColumnAtIndex:(NSInteger)i withViews:(NSArray *)v { NSGridColumn *c = [self addColumnWithViews:v]; [self moveColumnAtIndex:(NSInteger)[_cols count] - 1 toIndex:i]; return c; }
static void mw_move(NSMutableArray *a, NSInteger from, NSInteger to) { id o = [a[(NSUInteger)from] retain]; [a removeObjectAtIndex:(NSUInteger)from]; [a insertObject:o atIndex:MIN((NSUInteger)MAX(to, 0), [a count])]; [o release]; }
- (void)moveRowAtIndex:(NSInteger)a toIndex:(NSInteger)b { mw_move(_rows, a, b); mw_move(_cells, a, b); self.needsLayout = YES; }
- (void)moveColumnAtIndex:(NSInteger)a toIndex:(NSInteger)b { mw_move(_cols, a, b); for (NSMutableArray *r in _cells) mw_move(r, a, b); self.needsLayout = YES; }
- (void)removeRowAtIndex:(NSInteger)i { for (NSGridCell *c in _cells[(NSUInteger)i]) [c.contentView removeFromSuperview]; [_cells removeObjectAtIndex:(NSUInteger)i]; [_rows removeObjectAtIndex:(NSUInteger)i]; self.needsLayout = YES; }
- (void)removeColumnAtIndex:(NSInteger)i { for (NSMutableArray *r in _cells) { [[r[(NSUInteger)i] contentView] removeFromSuperview]; [r removeObjectAtIndex:(NSUInteger)i]; } [_cols removeObjectAtIndex:(NSUInteger)i]; self.needsLayout = YES; }
- (void)mergeCellsInHorizontalRange:(NSRange)h verticalRange:(NSRange)v {
    if (!h.length || !v.length) return;
    NSGridCell *head = [self cellAtColumnIndex:(NSInteger)h.location rowIndex:(NSInteger)v.location];
    for (NSUInteger r = v.location; r < NSMaxRange(v); r++) for (NSUInteger c = h.location; c < NSMaxRange(h); c++) { NSGridCell *k = [self cellAtColumnIndex:(NSInteger)c rowIndex:(NSInteger)r]; if (k != head) [k _mwMergeInto:head]; }
    self.needsLayout = YES;
}
- (void)_mwTakeRows:(NSArray *)rows columns:(NSArray *)cols cells:(NSArray *)cells {   /* from a nib */
    [_rows setArray:rows]; [_cols setArray:cols]; [_cells removeAllObjects];
    for (NSArray *a in cells) { [_cells addObject:[[a mutableCopy] autorelease]]; for (NSGridCell *k in a) if (k.contentView && k.contentView.superview != self) [self addSubview:k.contentView]; }
    for (NSGridRow *r in _rows) r->_grid = self; for (NSGridColumn *c in _cols) c->_grid = self;
    [self _mwLinesHidden];
}
/* its lines take part in Auto Layout as guides of their own (layout.m, grid_terms) */
- (NSArray *)_mwCells { return _cells; }
/* what is in a hidden row or column is not seen, and comes back with it */
- (void)_mwLinesHidden {
    for (NSArray *r in _cells) for (NSGridCell *k in r) {
        BOOL off = k.row.isHidden || k.column.isHidden, was = objc_getAssociatedObject(k, "mw_off") != nil; NSView *v = k.contentView;
        if (off != was && !(off && v.isHidden)) { v.hidden = off; objc_setAssociatedObject(k, "mw_off", off ? @YES : nil, OBJC_ASSOCIATION_RETAIN); }
    }
    self.needsLayout = YES;
}
- (NSLayoutGuide *)_mwGuide:(id)line { NSLayoutGuide *g = objc_getAssociatedObject(line, "mw_guide"); if (!g) { g = [[[NSLayoutGuide alloc] init] autorelease]; g->_mwOwn = YES; objc_setAssociatedObject(line, "mw_guide", g, OBJC_ASSOCIATION_RETAIN); } g.owningView = self; return g; }
@end
