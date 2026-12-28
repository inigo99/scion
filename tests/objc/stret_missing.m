// A message that returns a structure, which nobody answers: to the forwarding target, or zeros for a class of the system's. Prints "STRET OK".
#import <Foundation/Foundation.h>
#include <stdio.h>
@protocol Big - (NSRect)notThereRect; - (NSRect)scaled:(double)k by:(int)n; @end
@interface Real : NSObject <Big> @end
@implementation Real - (NSRect)notThereRect { return NSMakeRect(1, 2, 3, 4); } - (NSRect)scaled:(double)k by:(int)n { return NSMakeRect(k, n, k * n, 4); } @end
@interface Front : NSObject @property (strong) Real *real; @end
@implementation Front - (id)forwardingTargetForSelector:(SEL)s { return self.real; } @end
int main(void) {
    @autoreleasepool {
        Front *f = [Front new]; f.real = [Real new]; int bad = 0;
        NSRect r = [(id<Big>)f notThereRect], q = [(id<Big>)f scaled:2.5 by:4]; bad |= r.origin.x != 1 || r.size.height != 4 || q.origin.x != 2.5 || q.size.width != 10;
        struct { NSRect r; double after; } z = {NSMakeRect(9, 9, 9, 9), 7}; z.r = [(id<Big>)[NSMutableArray array] notThereRect]; bad |= z.r.origin.x != 0 || z.r.size.width != 0 || z.after != 7;
        f.real = nil; r = [(id<Big>)f.real notThereRect];
        printf(bad ? "STRET FAILED %g %g %g\n" : "STRET OK\n", r.origin.x, q.origin.x, z.r.size.width);
        return bad;
    }
}
