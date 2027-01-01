/* NSXPCConnection: an app's own service in another process (this program copied into a bundle of each kind), and an anonymous listener in this one */
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
static int bad;
#define CHECK(...) do { if (!(__VA_ARGS__)) { bad++; printf("FAIL: line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface NSXPCInterface : NSObject + (instancetype)interfaceWithProtocol:(Protocol *)p; @end
@interface NSXPCListenerEndpoint : NSObject @end
@interface NSXPCConnection : NSObject - (instancetype)initWithServiceName:(NSString *)n; - (instancetype)initWithListenerEndpoint:(NSXPCListenerEndpoint *)e; @property (retain) NSXPCInterface *remoteObjectInterface, *exportedInterface; @property (retain) id exportedObject;
@property (copy) void (^invalidationHandler)(void), (^interruptionHandler)(void); @property (readonly) int processIdentifier; - (void)resume; - (void)invalidate; + (NSXPCConnection *)currentConnection;
- (id)remoteObjectProxy; - (id)remoteObjectProxyWithErrorHandler:(void (^)(NSError *))h; - (id)synchronousRemoteObjectProxyWithErrorHandler:(void (^)(NSError *))h; @end
@interface NSXPCListener : NSObject + (instancetype)serviceListener; + (instancetype)anonymousListener; @property (assign) id delegate; @property (readonly) NSXPCListenerEndpoint *endpoint; - (void)resume; @end
@protocol Told - (void)step:(int)n of:(NSString *)what; @end
@protocol Work
- (void)join:(NSArray *)a with:(NSString *)s reply:(void (^)(NSString *))r;
- (void)sum:(int)a and:(double)b flag:(BOOL)f reply:(void (^)(double, BOOL, NSDictionary *, NSError *, int, float))r;
- (void)steps:(int)n reply:(void (^)(void))r; - (void)die; - (void)pid:(void (^)(int))r;
@end
@interface Worker : NSObject <Work, Told> { @public int told; } @end
@implementation Worker
- (void)join:(NSArray *)a with:(NSString *)s reply:(void (^)(NSString *))r { printf("(what a service prints is not on the wire)\n"); fflush(stdout); r([a componentsJoinedByString:s]); }
- (void)sum:(int)a and:(double)b flag:(BOOL)f reply:(void (^)(double, BOOL, NSDictionary *, NSError *, int, float))r { r(a + b, !f, @{@"k": @[@1, @"two"]}, nil, -a, .25f); }
- (void)steps:(int)n reply:(void (^)(void))r { id p = [[NSXPCConnection currentConnection] remoteObjectProxy]; for (int i = 1; i <= n; i++) [p step:i of:@"x"]; r(); }
- (void)die { _exit(3); } - (void)pid:(void (^)(int))r { r(getpid()); } - (void)step:(int)n of:(NSString *)w { if ([w isEqual:@"x"]) told += n; }
- (BOOL)listener:(id)l shouldAcceptNewConnection:(NSXPCConnection *)c { c.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Work)]; c.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Told)]; c.exportedObject = self; [c resume]; return YES; }
@end
static BOOL until(BOOL (^b)(void)) { for (int i = 0; i < 400 && !b(); i++) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]]; return b(); }
static void use(NSXPCConnection *c, BOOL other) {
    Worker *me = [[Worker alloc] init]; __block int failed = 0; __block NSString *s = nil; __block BOOL ok = NO; c.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Work)]; c.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Told)]; c.exportedObject = me; [c resume];
    id p = [c remoteObjectProxyWithErrorHandler:^(NSError *e) { failed++; }]; [p join:@[@"a", @"ñ", @"c"] with:@"-" reply:^(NSString *r) { s = [r copy]; }]; CHECK(until(^{ return (BOOL)(s != nil); }) && [s isEqual:@"a-ñ-c"]);
    [p sum:2 and:1.5 flag:NO reply:^(double d, BOOL f, NSDictionary *k, NSError *e, int n, float q) { ok = d == 3.5 && f && [k isEqual:@{@"k": @[@1, @"two"]}] && !e && n == -2 && q == .25f; }]; CHECK(until(^{ return ok; }));
    ok = NO; [p steps:4 reply:^{ ok = YES; }]; CHECK(until(^{ return (BOOL)(ok && me->told == 10); }));
    __block int pid = 0; [[c synchronousRemoteObjectProxyWithErrorHandler:^(NSError *e) { failed++; }] pid:^(int n) { pid = n; }]; CHECK(pid != 0 && (pid != getpid()) == other && !failed);
    if (other) { __block int cut = 0; c.interruptionHandler = ^{ cut++; }; [p die]; CHECK(until(^{ return (BOOL)(cut == 1); })); int was = pid; [[c synchronousRemoteObjectProxyWithErrorHandler:^(NSError *e) { failed++; }] pid:^(int n) { pid = n; }]; CHECK(pid != was && pid); }   /* started again */
    __block int over = 0; c.invalidationHandler = ^{ over++; }; [c invalidate]; CHECK(until(^{ return (BOOL)(over == 1); })); [p pid:^(int n) { bad++; }]; CHECK(until(^{ return (BOOL)(failed > 0); }));
}
int main(int argc, char **argv) { @autoreleasepool {
    NSString *me = [NSBundle mainBundle].bundleIdentifier; Worker *w = [[Worker alloc] init];
    if ([me isEqual:@"test.scion.service"]) { NSXPCListener *l = [NSXPCListener serviceListener]; l.delegate = w; [l resume]; return 9; }
    if ([me isEqual:@"test.scion.client"]) {
        use([[NSXPCConnection alloc] initWithServiceName:@"test.scion.service"], YES); __block int over = 0, err = 0; NSXPCConnection *c = [[NSXPCConnection alloc] initWithServiceName:@"com.apple.none"]; c.invalidationHandler = ^{ over++; }; c.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Work)]; [c resume];
        [[c remoteObjectProxyWithErrorHandler:^(NSError *e) { err = (int)e.code; }] die]; CHECK(until(^{ return (BOOL)(over == 1 && err == 4099); })); printf("%s\n", bad ? "CLIENT FAIL" : "CLIENT OK"); return bad != 0;
    }
    NSXPCListener *l = [NSXPCListener anonymousListener]; l.delegate = w; [l resume]; use([[NSXPCConnection alloc] initWithListenerEndpoint:l.endpoint], NO);
    NSFileManager *f = [NSFileManager defaultManager]; NSString *app = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"scion-%d/C.app/Contents", getpid()]], *xpc = [app stringByAppendingPathComponent:@"XPCServices/S.xpc/Contents"], *exe = [NSBundle mainBundle].executablePath ?: @(argv[0]);
    for (NSString *b in @[app, xpc]) { BOOL s = b == xpc; [f createDirectoryAtPath:[b stringByAppendingPathComponent:@"MacOS"] withIntermediateDirectories:YES attributes:nil error:NULL]; CHECK([f copyItemAtPath:exe toPath:[b stringByAppendingPathComponent:@"MacOS/prog"] error:NULL]);
        [@{@"CFBundleIdentifier": s ? @"test.scion.service" : @"test.scion.client", @"CFBundleExecutable": @"prog", @"CFBundlePackageType": s ? @"XPC!" : @"APPL"} writeToFile:[b stringByAppendingPathComponent:@"Info.plist"] atomically:YES]; }
    NSTask *t = [[NSTask alloc] init]; t.launchPath = [app stringByAppendingPathComponent:@"MacOS/prog"]; [t launch]; [t waitUntilExit]; CHECK(t.terminationStatus == 0); [f removeItemAtPath:app.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent error:NULL];
    printf("%s\n", bad ? "SERVICES FAIL" : "SERVICES OK"); return bad != 0;
} }
