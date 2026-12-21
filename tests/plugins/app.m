/* What tests/plugins check: messages nothing implements are answered by shims (SCION_SHIMS, or the user's shims.conf), or
 * implemented by a plugin (SCION_PLUGINS); a shim never replaces a method that exists; a profile's env lines apply. */
#import <Foundation/Foundation.h>
#include <stdlib.h>

@interface Thing : NSObject @end
@implementation Thing @end
@interface NSObject (ScionTest)
- (BOOL)scionFlag;
- (NSInteger)scionCount;
+ (id)scionMake;
@end

int main(void) {
    @autoreleasepool {
        Thing *t = [Thing new];
        printf("flag=%d count=%ld make=%s\n", (int)[t scionFlag], (long)[t scionCount], [Thing scionMake] ? "object" : "nil");
        printf("description=%s\n", [t description] ? "kept" : "replaced");
        printf("class=%s\n", NSClassFromString(@"ScionPluginClass") ? "yes" : "no");
        const char *e = getenv("SCION_PROFILE_TEST");
        printf("env=%s\n", e ? e : "unset");
    }
    return 0;
}
