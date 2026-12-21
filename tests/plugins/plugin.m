/* A plugin: what an app wants and Scion lacks, written as categories (and classes) in a library Scion loads first. */
#import <Foundation/Foundation.h>

@implementation NSObject (ScionTest)
- (BOOL)scionFlag { return YES; }
- (NSInteger)scionCount { return 42; }
+ (id)scionMake { return [NSObject new]; }
@end

@interface ScionPluginClass : NSObject @end
@implementation ScionPluginClass @end
