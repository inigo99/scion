/* pieces.m — odds and ends of AppKit, QuartzCore, CoreGraphics, CoreText and Security that programs of today link against. */
#import "internal.h"
#import <CoreText/CoreText.h>
#import <objc/runtime.h>
#include <math.h>
#define K(n, v) NSString *const n = @v;

/* ---------------- the Dock and full screen: a program's tile is its own, and nothing shows a badge ---------------- */
@class NSDockTile; @interface NSDockTile : NSObject @end
@implementation NSApplication (ScionPieces)
- (id)dockTile { static NSDockTile *t; if (!t) t = [[NSDockTile alloc] init]; return t; }
- (void)disableRelaunchOnLogin {} - (void)enableRelaunchOnLogin {}
@end
BOOL NSApplicationLoad(void) { [NSApplication sharedApplication]; return YES; }
#define KEPT(cls, type, get, set, dflt) @implementation cls (Scion_##get) - (type)get { id v = objc_getAssociatedObject(self, @selector(get)); type r = dflt; if (v) [v getValue:&r]; return r; } - (void)set:(type)v { objc_setAssociatedObject(self, @selector(get), [NSValue valueWithBytes:&v objCType:@encode(type)], OBJC_ASSOCIATION_RETAIN); } @end
KEPT(NSWindow, NSSize, minFullScreenContentSize, setMinFullScreenContentSize, NSZeroSize) KEPT(NSWindow, NSSize, maxFullScreenContentSize, setMaxFullScreenContentSize, NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX))
KEPT(NSLayoutManager, BOOL, backgroundLayoutEnabled, setBackgroundLayoutEnabled, YES)
@implementation NSView (ScionPieces) - (NSArray *)contentFilters { return @[]; } - (void)setContentFilters:(NSArray *)f {} - (NSArray *)backgroundFilters { return @[]; } - (void)setBackgroundFilters:(NSArray *)f {} - (id)compositingFilter { return nil; } - (void)setCompositingFilter:(id)f {} @end
@implementation NSWorkspace (ScionPieces) - (NSString *)fullPathForApplication:(NSString *)n { for (NSString *d in @[@"/Applications", [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]]) { NSString *p = [d stringByAppendingPathComponent:[n hasSuffix:@".app"] ? n : [n stringByAppendingString:@".app"]]; if ([[NSFileManager defaultManager] fileExistsAtPath:p]) return p; } return nil; } @end

@implementation NSTableView (ScionPieces)   /* the size of the rows is the program's, whatever the person's setting */
- (NSInteger)rowSizeStyle { return [objc_getAssociatedObject(self, @selector(rowSizeStyle)) integerValue]; } - (void)setRowSizeStyle:(NSInteger)s { objc_setAssociatedObject(self, @selector(rowSizeStyle), @(s), OBJC_ASSOCIATION_RETAIN); if (s > 0) self.rowHeight = s == 1 ? 24 : s == 2 ? 28 : 32; }
- (NSInteger)effectiveRowSizeStyle { NSInteger s = self.rowSizeStyle; return s < 0 ? 2 : s; }
@end

/* ---------------- glass (macOS 26): the material of a panel, with the program's view over it ---------------- */
@interface NSGlassEffectView : NSVisualEffectView { NSView *_in; } @property (nonatomic) CGFloat cornerRadius; @property (nonatomic, copy) NSColor *tintColor; @property (nonatomic) NSInteger style; @end
@implementation NSGlassEffectView
- (void)dealloc { [_tintColor release]; [super dealloc]; } - (NSView *)contentView { return _in; }
- (void)setContentView:(NSView *)v { if (v == _in) return; [_in removeFromSuperview]; _in = v; if (!v) return; v.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:v]; [NSLayoutConstraint activateConstraints:@[[v.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [v.trailingAnchor constraintEqualToAnchor:self.trailingAnchor], [v.topAnchor constraintEqualToAnchor:self.topAnchor], [v.bottomAnchor constraintEqualToAnchor:self.bottomAnchor]]]; }
- (void)setCornerRadius:(CGFloat)r { _cornerRadius = r; self.wantsLayer = YES; self.layer.cornerRadius = r; self.layer.masksToBounds = r > 0; }
- (void)drawRect:(NSRect)r { mw_glass(self.bounds, _cornerRadius, _tintColor, _style == 1 ? 1 : 0); }
@end
@interface NSGlassEffectContainerView : NSView { NSView *_in; } @property CGFloat spacing; @end
@implementation NSGlassEffectContainerView - (NSView *)contentView { return _in; } - (void)setContentView:(NSView *)v { if (v == _in) return; [_in removeFromSuperview]; _in = v; if (!v) return; v.frame = self.bounds; v.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; [self addSubview:v]; } @end

/* ---------------- text entry in secret, lists of colors, drawing on demand, promises ---------------- */
@interface NSSecureTextView : NSTextView @end @implementation NSSecureTextView @end
@interface NSColorList : NSObject { NSMutableArray *_keys; NSMutableDictionary *_c; NSString *_name; } @end
@implementation NSColorList
- (instancetype)initWithName:(NSString *)n { return [self initWithName:n fromFile:nil]; } - (instancetype)initWithName:(NSString *)n fromFile:(NSString *)f { _name = [n copy]; _keys = [[NSMutableArray alloc] init]; _c = [[NSMutableDictionary alloc] init]; return self; }
- (void)dealloc { [_name release]; [_keys release]; [_c release]; [super dealloc]; } - (NSString *)name { return _name; } - (NSArray *)allKeys { return [[_keys copy] autorelease]; } - (BOOL)isEditable { return YES; }
- (NSColor *)colorWithKey:(NSString *)k { return _c[k]; } - (void)setColor:(NSColor *)c forKey:(NSString *)k { if (!_c[k]) [_keys addObject:k]; _c[k] = c; } - (void)insertColor:(NSColor *)c key:(NSString *)k atIndex:(NSUInteger)i { [self removeColorWithKey:k]; [_keys insertObject:k atIndex:MIN(i, _keys.count)]; _c[k] = c; }
- (void)removeColorWithKey:(NSString *)k { [_keys removeObject:k]; [_c removeObjectForKey:k]; }
+ (NSArray *)availableColorLists { NSColorList *l = [self colorListNamed:@"Apple"]; return @[l]; }
+ (NSColorList *)colorListNamed:(NSString *)n {   /* the crayons: only the twelve plain ones of the panel's "Apple" list */
    static NSColorList *l; if (![n isEqualToString:@"Apple"]) return nil;
    if (!l) { l = [[self alloc] initWithName:n]; NSArray *a = @[@"Black", NSColor.blackColor, @"Blue", NSColor.blueColor, @"Brown", NSColor.brownColor, @"Cyan", NSColor.cyanColor, @"Green", NSColor.greenColor, @"Magenta", NSColor.magentaColor, @"Orange", NSColor.orangeColor, @"Purple", NSColor.purpleColor, @"Red", NSColor.redColor, @"Yellow", NSColor.yellowColor, @"White", NSColor.whiteColor]; for (NSUInteger i = 0; i < a.count; i += 2) [l setColor:a[i + 1] forKey:a[i]]; }
    return l;
}
- (BOOL)writeToURL:(NSURL *)u error:(NSError **)e { NSData *d = [NSKeyedArchiver archivedDataWithRootObject:_c requiringSecureCoding:NO error:e]; return [d writeToURL:u options:0 error:e]; }
@end
@implementation NSCustomImageRep { SEL _sel; id _to; BOOL (^_draw)(NSRect); BOOL _flip; }
- (instancetype)initWithDrawSelector:(SEL)s delegate:(id)d { if ((self = [super init])) { _sel = s; _to = d; } return self; }
- (instancetype)initWithSize:(NSSize)s flipped:(BOOL)f drawingHandler:(BOOL (^)(NSRect))h { if ((self = [super init])) { self.size = s; _flip = f; _draw = [h copy]; } return self; }
- (void)dealloc { [_draw release]; [super dealloc]; } - (SEL)drawSelector { return _sel; } - (id)delegate { return _to; } - (BOOL (^)(NSRect))drawingHandler { return _draw; }
- (BOOL)draw { if (_draw) return _draw((NSRect){NSZeroPoint, self.size}); if (_sel && [_to respondsToSelector:_sel]) { ((void (*)(id, SEL, id))objc_msgSend)(_to, _sel, self); return YES; } return NO; }
@end
@interface NSFilePromiseReceiver : NSObject @end
@implementation NSFilePromiseReceiver + (NSArray *)readableDraggedTypes { return @[]; } + (NSArray *)readableTypesForPasteboard:(id)p { return @[]; } - (NSArray *)fileTypes { return @[]; } - (NSArray *)fileNames { return @[]; } - (void)receivePromisedFilesAtDestination:(NSURL *)u options:(NSDictionary *)o operationQueue:(NSOperationQueue *)q reader:(void (^)(NSURL *, NSError *))r {} @end
@interface NSDraggingImageComponent : NSObject @property (copy) NSString *key; @property (retain) id contents; @property NSRect frame; @end
@implementation NSDraggingImageComponent - (instancetype)initWithKey:(NSString *)k { self.key = k; return self; } + (instancetype)draggingImageComponentWithKey:(NSString *)k { return [[[self alloc] initWithKey:k] autorelease]; } - (void)dealloc { [_key release]; [_contents release]; [super dealloc]; } @end
@interface NSPressureConfiguration : NSObject @property (readonly) NSInteger pressureBehavior; @end
@implementation NSPressureConfiguration - (instancetype)initWithPressureBehavior:(NSInteger)b { _pressureBehavior = b; return self; } - (void)set {} @end
@interface NSTextInsertionIndicator : NSView @property (nonatomic) NSInteger displayMode, automaticModeOptions; @property (nonatomic, copy) NSColor *color; @property (nonatomic, copy) id effectsViewInserter; @end
@implementation NSTextInsertionIndicator
- (void)dealloc { [_color release]; [_effectsViewInserter release]; [super dealloc]; } - (void)setDisplayMode:(NSInteger)m { _displayMode = m; self.needsDisplay = YES; }
- (void)drawRect:(NSRect)r { if (_displayMode == 1) return; [_color ?: [NSColor controlAccentColor] set]; NSRectFill(self.bounds); }   /* ponytail: does not blink */
@end
@interface NSAccessibilityCustomRotor : NSObject @property (copy) NSString *label; @property NSInteger type; @property (assign) id itemSearchDelegate, itemLoadingDelegate; @end
@implementation NSAccessibilityCustomRotor - (instancetype)initWithLabel:(NSString *)l itemSearchDelegate:(id)d { self.label = l; _itemSearchDelegate = d; return self; } - (instancetype)initWithRotorType:(NSInteger)t itemSearchDelegate:(id)d { _type = t; _itemSearchDelegate = d; return self; } - (void)dealloc { [_label release]; [super dealloc]; } @end
@interface NSAccessibilityCustomRotorItemResult : NSObject @property (assign) id targetElement; @property (copy) NSString *customLabel; @property NSRange targetRange; @end
@implementation NSAccessibilityCustomRotorItemResult - (instancetype)initWithTargetElement:(id)e { _targetElement = e; return self; } - (void)dealloc { [_customLabel release]; [super dealloc]; } @end
@interface NSMenuItemBadge : NSObject @property (readonly) NSInteger itemCount, type; @property (readonly, copy) NSString *stringValue; @end
@implementation NSMenuItemBadge
- (instancetype)initWithCount:(NSInteger)n type:(NSInteger)t { _itemCount = n; _type = t; _stringValue = [@(n).stringValue copy]; return self; } - (instancetype)initWithCount:(NSInteger)n { return [self initWithCount:n type:0]; } - (instancetype)initWithString:(NSString *)s { _stringValue = [s copy]; return self; } - (void)dealloc { [_stringValue release]; [super dealloc]; }
+ (instancetype)updatesWithCount:(NSInteger)n { return [[[self alloc] initWithCount:n type:1] autorelease]; } + (instancetype)newItemsWithCount:(NSInteger)n { return [[[self alloc] initWithCount:n type:2] autorelease]; } + (instancetype)alertsWithCount:(NSInteger)n { return [[[self alloc] initWithCount:n type:3] autorelease]; }
@end
KEPT(NSMenuItem, id, badge, setBadge, nil)
/* the Touch Bar's: there is no such bar, the items are there to be made */
@interface NSTouchBarItem : NSObject @end
#define BAR(n) @interface n : NSTouchBarItem @end @implementation n - (id)valueForUndefinedKey:(NSString *)k { return nil; } - (void)setValue:(id)v forUndefinedKey:(NSString *)k {} @end
BAR(NSPopoverTouchBarItem) BAR(NSSliderTouchBarItem) BAR(NSGroupTouchBarItem) BAR(NSSharingServicePickerTouchBarItem) BAR(NSCandidateListTouchBarItem)
NSInteger NSRunAlertPanel(NSString *t, NSString *f, NSString *d, NSString *a, NSString *o, ...) {
    va_list v; va_start(v, o); NSString *m = [[[NSString alloc] initWithFormat:f ?: @"" arguments:v] autorelease]; va_end(v); NSAlert *x = [[[NSAlert alloc] init] autorelease]; x.messageText = t ?: @""; x.informativeText = m;
    [x addButtonWithTitle:d ?: @"OK"]; if (a) [x addButtonWithTitle:a]; if (o) [x addButtonWithTitle:o]; NSInteger r = [x runModal]; return r == NSAlertFirstButtonReturn ? 1 : r == NSAlertSecondButtonReturn && a ? 0 : -1;
}
BOOL NSPerformService(NSString *n, id p) { return NO; }
const int *NSAvailableWindowDepths(void) { static const int d[] = {520, 0}; return d; } int NSBestDepth(NSString *s, NSInteger b, NSInteger p, BOOL pl, BOOL *e) { if (e) *e = b == 8; return 520; }   /* 24-bit color */
void NSOpenGLGetOption(int o, int *v) { *v = 0; } void NSOpenGLSetOption(int o, int v) {} void NSOpenGLGetVersion(int *a, int *b) { *a = 1; *b = 2; }

/* ---------------- layers ---------------- */
CATransform3D CATransform3DRotate(CATransform3D t, CGFloat a, CGFloat x, CGFloat y, CGFloat z) { return CATransform3DConcat(CATransform3DMakeRotation(a, x, y, z), t); }
CATransform3D CATransform3DTranslate(CATransform3D t, CGFloat x, CGFloat y, CGFloat z) { CATransform3D m = CATransform3DIdentity; m.m41 = x; m.m42 = y; m.m43 = z; return CATransform3DConcat(m, t); }
CATransform3D CATransform3DScale(CATransform3D t, CGFloat x, CGFloat y, CGFloat z) { CATransform3D m = CATransform3DIdentity; m.m11 = x; m.m22 = y; m.m33 = z; return CATransform3DConcat(m, t); }
@interface CAAnimation : NSObject @end @interface CATransition : CAAnimation @property (copy) NSString *type, *subtype; @property float startProgress, endProgress; @property (retain) id filter; @end
@implementation CATransition - (void)dealloc { [_type release]; [_subtype release]; [_filter release]; [super dealloc]; } @end   /* the new contents show at once */
@interface CAEmitterCell : NSObject @end @implementation CAEmitterCell { NSMutableDictionary *_v; } + (instancetype)emitterCell { return [[[self alloc] init] autorelease]; } - (void)dealloc { [_v release]; [super dealloc]; }   /* ponytail: no particles are drawn */
- (id)valueForUndefinedKey:(NSString *)k { return _v[k]; } - (void)setValue:(id)v forUndefinedKey:(NSString *)k { if (!_v) _v = [[NSMutableDictionary alloc] init]; if (v) _v[k] = v; else [_v removeObjectForKey:k]; }
- (NSString *)name { return _v[@"name"]; } - (void)setName:(NSString *)n { [self setValue:n forUndefinedKey:@"name"]; } - (id)contents { return _v[@"contents"]; } - (void)setContents:(id)c { [self setValue:c forUndefinedKey:@"contents"]; } - (CGColorRef)color { return (CGColorRef)_v[@"color"]; } - (void)setColor:(CGColorRef)c { [self setValue:(id)c forUndefinedKey:@"color"]; }
#define NUM(t, g, s) - (t)g { return (t)[_v[@#g] doubleValue]; } - (void)s:(t)x { [self setValue:@(x) forUndefinedKey:@#g]; }
NUM(float, birthRate, setBirthRate) NUM(float, lifetime, setLifetime) NUM(float, lifetimeRange, setLifetimeRange) NUM(CGFloat, velocity, setVelocity) NUM(CGFloat, velocityRange, setVelocityRange) NUM(CGFloat, scale, setScale) NUM(CGFloat, scaleRange, setScaleRange) NUM(CGFloat, scaleSpeed, setScaleSpeed) NUM(CGFloat, spin, setSpin) NUM(CGFloat, spinRange, setSpinRange)
NUM(CGFloat, emissionLongitude, setEmissionLongitude) NUM(CGFloat, emissionLatitude, setEmissionLatitude) NUM(CGFloat, emissionRange, setEmissionRange) NUM(CGFloat, xAcceleration, setXAcceleration) NUM(CGFloat, yAcceleration, setYAcceleration) NUM(CGFloat, zAcceleration, setZAcceleration) NUM(float, alphaRange, setAlphaRange) NUM(float, alphaSpeed, setAlphaSpeed) NUM(CGFloat, contentsScale, setContentsScale)
NUM(float, redRange, setRedRange) NUM(float, greenRange, setGreenRange) NUM(float, blueRange, setBlueRange)
@end
@interface CAEmitterLayer : CALayer @property (copy) NSArray *emitterCells; @property float birthRate, lifetime, velocity, scale, spin; @property CGPoint emitterPosition; @property CGSize emitterSize; @property CGFloat emitterZPosition, emitterDepth; @property (copy) NSString *emitterShape, *emitterMode, *renderMode; @property BOOL preservesDepth; @property unsigned seed; @end
@implementation CAEmitterLayer - (void)dealloc { [_emitterCells release]; [_emitterShape release]; [_emitterMode release]; [_renderMode release]; [super dealloc]; } @end
K(kCATransition, "transition") K(kCATransitionFade, "fade") K(kCATransitionMoveIn, "moveIn") K(kCATransitionPush, "push") K(kCATransitionReveal, "reveal") K(kCATransitionFromRight, "fromRight") K(kCATransitionFromLeft, "fromLeft") K(kCATransitionFromTop, "fromTop") K(kCATransitionFromBottom, "fromBottom")
K(kCAAlignmentCenter, "center") K(kCAFillModeBackwards, "backwards") K(kCAEmitterLayerLine, "line") K(kCAEmitterLayerRectangle, "rectangle") K(kCAEmitterLayerCircle, "circle") K(CADynamicRangeStandard, "standard") K(CADynamicRangeAutomatic, "automatic") K(CADynamicRangeHigh, "high")
K(kCAGravityBottom, "bottom") K(kCAGravityBottomLeft, "bottomLeft") K(kCAGravityBottomRight, "bottomRight") K(kCAGravityLeft, "left") K(kCAGravityRight, "right") K(kCAGravityTop, "top") K(kCAGravityTopLeft, "topLeft") K(kCAGravityTopRight, "topRight")
K(kCIAttributeClass, "CIAttributeClass") K(kCIAttributeDefault, "CIAttributeDefault") K(kCIAttributeSliderMax, "CIAttributeSliderMax") K(kCIAttributeSliderMin, "CIAttributeSliderMin") K(kCIAttributeType, "CIAttributeType") K(kCICategoryGenerator, "CICategoryGenerator")

/* ---------------- CoreGraphics ---------------- */
K(kCGColorSpaceExtendedGray, "kCGColorSpaceExtendedGray") K(kCGColorSpaceAdobeRGB1998, "kCGColorSpaceAdobeRGB1998") K(kCGColorSpaceDCIP3, "kCGColorSpaceDCIP3") K(kCGColorSpaceExtendedLinearDisplayP3, "kCGColorSpaceExtendedLinearDisplayP3") K(kCGColorSpaceExtendedLinearITUR_2020, "kCGColorSpaceExtendedLinearITUR_2020")
K(kCGColorSpaceITUR_2100_PQ, "kCGColorSpaceITUR_2100_PQ") K(kCGColorSpaceITUR_2100_HLG, "kCGColorSpaceITUR_2100_HLG") K(kCGColorSpaceITUR_709, "kCGColorSpaceITUR_709") K(kCGColorSpaceGenericXYZ, "kCGColorSpaceGenericXYZ") K(kCGColorSpaceITUR_2020_sRGBGamma, "kCGColorSpaceITUR_2020_sRGBGamma")
K(kCGColorSpaceDisplayP3_PQ, "kCGColorSpaceDisplayP3_PQ") K(kCGColorSpaceDisplayP3_PQ_EOTF, "kCGColorSpaceDisplayP3_PQ_EOTF") K(kCGColorSpaceITUR_2020_PQ, "kCGColorSpaceITUR_2020_PQ") K(kCGColorSpaceITUR_2020_PQ_EOTF, "kCGColorSpaceITUR_2020_PQ_EOTF")
K(kCGWindowBackingLocationVideoMemory, "kCGWindowBackingLocationVideoMemory") K(kCGWindowMemoryUsage, "kCGWindowMemoryUsage") K(kCGWindowSharingState, "kCGWindowSharingState") K(kCGWindowStoreType, "kCGWindowStoreType")
CFStringRef CGColorSpaceGetName(CGColorSpaceRef s) { return s ? kCGColorSpaceSRGB : NULL; } CGColorSpaceRef CGColorSpaceGetBaseColorSpace(CGColorSpaceRef s) { return NULL; } size_t CGColorSpaceGetColorTableCount(CGColorSpaceRef s) { return 0; } void CGColorSpaceGetColorTable(CGColorSpaceRef s, uint8_t *t) {}
CFDataRef CGColorSpaceCopyICCData(CGColorSpaceRef s) { return NULL; } CGColorSpaceRef CGColorSpaceCreateWithICCData(CFTypeRef d) { return d ? CGColorSpaceCreateDeviceRGB() : NULL; }
CGColorRef CGColorCreateCopyByMatchingToColorSpace(CGColorSpaceRef s, int intent, CGColorRef c, CFDictionaryRef o) { return CGColorRetain(c); }   /* every color is sRGB */
CFDictionaryRef CGRectCreateDictionaryRepresentation(CGRect r) { return (CFDictionaryRef)[@{@"X": @(r.origin.x), @"Y": @(r.origin.y), @"Width": @(r.size.width), @"Height": @(r.size.height)} retain]; }
CFDictionaryRef CGPointCreateDictionaryRepresentation(CGPoint p) { return (CFDictionaryRef)[@{@"X": @(p.x), @"Y": @(p.y)} retain]; } CFDictionaryRef CGSizeCreateDictionaryRepresentation(CGSize s) { return (CFDictionaryRef)[@{@"Width": @(s.width), @"Height": @(s.height)} retain]; }
bool CGPointMakeWithDictionaryRepresentation(CFDictionaryRef x, CGPoint *p) { NSDictionary *d = (id)x; if (!d[@"X"] || !d[@"Y"]) return false; *p = CGPointMake([d[@"X"] doubleValue], [d[@"Y"] doubleValue]); return true; }
bool CGSizeMakeWithDictionaryRepresentation(CFDictionaryRef x, CGSize *s) { NSDictionary *d = (id)x; if (!d[@"Width"] || !d[@"Height"]) return false; *s = CGSizeMake([d[@"Width"] doubleValue], [d[@"Height"] doubleValue]); return true; }
int32_t CGWindowLevelForKey(int32_t k) { static const int32_t v[] = {INT32_MIN, INT32_MIN + 1, INT32_MIN + 20, -1, 0, 3, 3, 20, 24, 8, 101, 1000, INT32_MAX, 500, 102, 200, 19, INT32_MIN + 5, 25, INT32_MAX - 1, 1500, 100}; return k >= 0 && k < 22 ? v[k] : 0; }

/* ---------------- fonts ---------------- */
K(NSFontDescriptorSystemDesignSerif, "NSCTFontUIFontDesignSerif") K(NSFontDescriptorSystemDesignRounded, "NSCTFontUIFontDesignRounded") K(kCTFontCharacterSetAttribute, "NSCTFontCharacterSetAttribute") K(kCTFontFormatAttribute, "NSCTFontFormatAttribute") K(kCTFontCascadeListAttribute, "NSCTFontCascadeListAttribute") K(kCTFontOpenTypeFeatureTag, "CTFeatureOpenTypeTag") K(kCTFontOpenTypeFeatureValue, "CTFeatureOpenTypeValue")
K(kCTFontVariationAttribute, "NSCTFontVariationAttribute") K(kCTTypesetterOptionForcedEmbeddingLevel, "kCTTypesetterOptionForcedEmbeddingLevel") uint32_t CTGetCoreTextVersion(void) { return 0x000B0000; }

/* ---------------- keychain and signatures ---------------- */
int SecCodeCheckValidityWithErrors(CFTypeRef c, uint32_t f, CFTypeRef r, CFErrorRef *e) { if (e) *e = (CFErrorRef)[[NSError alloc] initWithDomain:NSOSStatusErrorDomain code:-67062 userInfo:nil]; return -67062; }   /* errSecCSUnsigned, as SecCodeCheckValidity */
K(kSecGuestAttributePid, "pid") K(kSecAttrServer, "srvr") K(kSecAttrPort, "port") K(kSecClassInternetPassword, "inet") K(kSecACLAuthorizationDecrypt, "ACLAuthorizationDecrypt") K(kSecACLAuthorizationAny, "ACLAuthorizationAny") K(kSecUseAuthenticationContext, "u_AuthCtx") K(kSecAttrAccessibleWhenUnlockedThisDeviceOnly, "aku") K(kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, "akpu") K(kSecValuePersistentRef, "v_PersistentRef")
K(kSecImportExportPassphrase, "passphrase") K(kSecImportItemIdentity, "identity") K(kSecMatchPolicy, "m_Policy") K(kSecMatchSubjectStartsWith, "m_SubjectStartsWith")

/* ---------------- names ---------------- */
K(NSAppearanceNameAccessibilityHighContrastVibrantDark, "NSAppearanceNameAccessibilityVibrantDark") K(NSAppearanceNameAccessibilityHighContrastVibrantLight, "NSAppearanceNameAccessibilityVibrantLight") K(NSPasteboardTypeTabularText, "public.utf8-tab-separated-values-text") K(NSPasteboardTypeSound, "com.apple.cocoa.pasteboard.sound") K(NSFileContentsPboardType, "NXFileContentsPboardType")
K(NSImageNameStatusNone, "NSStatusNone") K(NSImageNameStatusPartiallyAvailable, "NSStatusPartiallyAvailable") K(NSImageNameGoBackTemplate, "NSGoBackTemplate") K(NSImageNameGoForwardTemplate, "NSGoForwardTemplate") K(NSImageNameUser, "NSUser") K(NSToolbarWritingToolsItemIdentifier, "NSToolbarWritingToolsItemIdentifier") K(NSWorkspaceVolumeURLKey, "NSWorkspaceVolumeURLKey") K(NSPlainTextDocumentType, "NSPlainText")
K(NSTextEncodingNameDocumentOption, "TextEncodingName") K(NSExcludedElementsDocumentAttribute, "ExcludedElements") K(NSAllRomanInputSourcesLocaleIdentifier, "NSAllRomanInputSourcesLocaleIdentifier") K(NSTextContentTypeURL, "url") K(NSSharingServiceNameComposeEmail, "com.apple.share.Mail.compose") K(NSToolbarItemKey, "item") const CGFloat NSSplitViewItemUnspecifiedDimension = -1;
K(NSWindowDidExitVersionBrowserNotification, "NSWindowDidExitVersionBrowserNotification") K(NSWindowWillEnterVersionBrowserNotification, "NSWindowWillEnterVersionBrowserNotification") K(NSScreenColorSpaceDidChangeNotification, "NSScreenColorSpaceDidChangeNotification") K(NSMenuDidRemoveItemNotification, "NSMenuDidRemoveItemNotification") K(NSTouchBarItemIdentifierFixedSpaceSmall, "NSTouchBarItemIdentifierFixedSpaceSmall") K(NSTouchBarItemIdentifierFixedSpaceLarge, "NSTouchBarItemIdentifierFixedSpaceLarge")
#define TB(n) K(NSImageNameTouchBar##n##Template, "NSTouchBar" #n "Template")
TB(Folder) TB(GetInfo) TB(QuickLook) TB(ExitFullScreen) TB(FastForward) TB(Pause) TB(Play) TB(Rewind) TB(SkipAhead15Seconds) TB(SkipAhead30Seconds) TB(SkipAhead) TB(SkipBack15Seconds) TB(SkipBack30Seconds) TB(SkipBack) TB(VolumeDown) TB(VolumeUp)
#define AX(n, v) K(NSAccessibility##n, v)
AX(SplitterRole, "AXSplitter") AX(MenuItemRole, "AXMenuItem") AX(MenuRole, "AXMenu") AX(ApplicationRole, "AXApplication") AX(WindowRole, "AXWindow") AX(ListRole, "AXList") AX(ToolbarRole, "AXToolbar") AX(FocusedWindowAttribute, "AXFocusedWindow") AX(MinimizedAttribute, "AXMinimized") AX(CloseButtonAttribute, "AXCloseButton") AX(FullScreenButtonAttribute, "AXFullScreenButton")
AX(HiddenAttribute, "AXHidden") AX(MainAttribute, "AXMain") AX(OrientationAttribute, "AXOrientation") AX(WindowsAttribute, "AXWindows") AX(FullScreenButtonSubrole, "AXFullScreenButton") AX(StandardWindowSubrole, "AXStandardWindow") AX(SystemDialogSubrole, "AXSystemDialog") AX(ZoomButtonSubrole, "AXZoomButton") AX(SelectedChildrenChangedNotification, "AXSelectedChildrenChanged") AX(ShowMenuAction, "AXShowMenu")
NSString *NSAccessibilityRoleDescription(NSString *role, NSString *sub) { return [[role hasPrefix:@"AX"] ? [role substringFromIndex:2] : role lowercaseString]; }
