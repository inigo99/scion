/* scion: Core Image, in AppKit.dylib, on the CPU: images as recipes, some thirty filters, contexts that make bitmaps of them. No kernels
   of the app's own, no detectors. */
#pragma once
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
NS_ASSUME_NONNULL_BEGIN
@class CIFilter, CIColor;
typedef int CIFormat;
FOUNDATION_EXPORT CIFormat kCIFormatARGB8, kCIFormatBGRA8, kCIFormatRGBA8, kCIFormatRGBAf;
FOUNDATION_EXPORT NSString *const kCIInputImageKey, *const kCIInputBackgroundImageKey, *const kCIOutputImageKey, *const kCIInputRadiusKey, *const kCIInputScaleKey, *const kCIInputAspectRatioKey, *const kCIInputAngleKey, *const kCIInputCenterKey,
    *const kCIInputTransformKey, *const kCIInputIntensityKey, *const kCIInputColorKey, *const kCIInputSaturationKey, *const kCIInputBrightnessKey, *const kCIInputContrastKey, *const kCIInputEVKey, *const kCIInputMaskImageKey, *const kCIInputExtentKey;
FOUNDATION_EXPORT NSString *const kCIContextWorkingColorSpace, *const kCIContextOutputColorSpace, *const kCIContextUseSoftwareRenderer, *const kCIImageColorSpace;
@interface CIVector : NSObject <NSCopying>
+ (instancetype)vectorWithValues:(const CGFloat *)values count:(size_t)count; + (instancetype)vectorWithX:(CGFloat)x; + (instancetype)vectorWithX:(CGFloat)x Y:(CGFloat)y; + (instancetype)vectorWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z;
+ (instancetype)vectorWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z W:(CGFloat)w; + (instancetype)vectorWithCGPoint:(CGPoint)p; + (instancetype)vectorWithCGRect:(CGRect)r;
- (instancetype)initWithX:(CGFloat)x Y:(CGFloat)y; - (instancetype)initWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z W:(CGFloat)w; - (instancetype)initWithCGRect:(CGRect)r; - (instancetype)initWithValues:(const CGFloat *)values count:(size_t)count;
- (CGFloat)valueAtIndex:(size_t)index; @property (readonly) size_t count; @property (readonly) CGFloat X, Y, Z, W; @property (readonly) CGPoint CGPointValue; @property (readonly) CGRect CGRectValue;
@end
@interface CIColor : NSObject <NSCopying>
+ (instancetype)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b; + (instancetype)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a; + (instancetype)colorWithCGColor:(CGColorRef)color; + (instancetype)colorWithString:(NSString *)s;
@property (readonly) CGFloat red, green, blue, alpha; @property (readonly) size_t numberOfComponents;
@property (class, readonly) CIColor *blackColor, *whiteColor, *clearColor, *redColor, *greenColor, *blueColor;
@end
@interface CIImage : NSObject <NSCopying>
+ (CIImage *)imageWithCGImage:(CGImageRef)image; + (nullable CIImage *)imageWithData:(NSData *)data; + (nullable CIImage *)imageWithContentsOfURL:(NSURL *)url; + (CIImage *)imageWithColor:(CIColor *)color; + (CIImage *)emptyImage;
+ (CIImage *)imageWithBitmapData:(NSData *)d bytesPerRow:(size_t)bpr size:(CGSize)size format:(CIFormat)f colorSpace:(nullable CGColorSpaceRef)cs;
- (instancetype)initWithCGImage:(CGImageRef)image; - (instancetype)initWithCGImage:(CGImageRef)image options:(nullable NSDictionary *)options; - (nullable instancetype)initWithData:(NSData *)data; - (nullable instancetype)initWithContentsOfURL:(NSURL *)url; - (instancetype)initWithColor:(CIColor *)color;
@property (readonly) CGRect extent; @property (nullable, readonly) CGImageRef CGImage;
- (CIImage *)imageByApplyingTransform:(CGAffineTransform)t; - (CIImage *)imageByCroppingToRect:(CGRect)r; - (CIImage *)imageByCompositingOverImage:(CIImage *)dest; - (CIImage *)imageByClampingToExtent; - (CIImage *)imageByApplyingGaussianBlurWithSigma:(double)sigma;
- (CIImage *)imageByApplyingFilter:(NSString *)name withInputParameters:(nullable NSDictionary *)params; - (CIImage *)imageByApplyingFilter:(NSString *)name; - (CIImage *)imageByApplyingOrientation:(int)orientation;
@end
@interface CIFilter : NSObject <NSCopying>
+ (nullable CIFilter *)filterWithName:(NSString *)name; + (nullable CIFilter *)filterWithName:(NSString *)name withInputParameters:(nullable NSDictionary *)params; + (nullable CIFilter *)filterWithName:(NSString *)name keysAndValues:(nullable id)key0, ... NS_REQUIRES_NIL_TERMINATION;
+ (NSArray<NSString *> *)filterNamesInCategory:(nullable NSString *)category;
@property (nullable, readonly) CIImage *outputImage; @property (copy) NSString *name; @property (getter=isEnabled) BOOL enabled; @property (readonly) NSArray<NSString *> *inputKeys, *outputKeys; @property (readonly) NSDictionary<NSString *, id> *attributes;
- (void)setDefaults;
@end
@interface CIContext : NSObject
+ (CIContext *)context; + (CIContext *)contextWithOptions:(nullable NSDictionary *)options; + (CIContext *)contextWithCGContext:(CGContextRef)c options:(nullable NSDictionary *)options; - (instancetype)initWithOptions:(nullable NSDictionary *)options;
- (nullable CGImageRef)createCGImage:(CIImage *)image fromRect:(CGRect)r CF_RETURNS_RETAINED; - (nullable CGImageRef)createCGImage:(CIImage *)image fromRect:(CGRect)r format:(CIFormat)f colorSpace:(nullable CGColorSpaceRef)cs CF_RETURNS_RETAINED;
- (nullable NSData *)PNGRepresentationOfImage:(CIImage *)image format:(CIFormat)f colorSpace:(CGColorSpaceRef)cs options:(NSDictionary *)options; - (nullable NSData *)JPEGRepresentationOfImage:(CIImage *)image colorSpace:(CGColorSpaceRef)cs options:(NSDictionary *)options;
- (void)render:(CIImage *)image toBitmap:(void *)data rowBytes:(ptrdiff_t)rowBytes bounds:(CGRect)bounds format:(CIFormat)f colorSpace:(nullable CGColorSpaceRef)cs; - (void)drawImage:(CIImage *)image inRect:(CGRect)inRect fromRect:(CGRect)fromRect;
@end
NS_ASSUME_NONNULL_END
