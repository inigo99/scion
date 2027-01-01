/* xpc.m — NSXPCConnection, NSXPCInterface, NSXPCListener. An app's own services (Contents/XPCServices) run as another scion process each, which is talked
 * to by its standard input and output: a frame is its length and a property list, with the arguments archived. An anonymous listener and those who connect
 * to it live in one process. There are no system services: a connection to one is invalidated at once, and messages to it call the error handler.
 * ponytail: nothing but what can be archived crosses (no proxies or endpoints as arguments), and a reply takes up to 5 whole arguments and 8 real ones. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include "internal.h"
int dup(int), dup2(int, int), close(int), open(const char *, int, ...), fcntl(int, int, ...), getpid(void); long read(int, void *, unsigned long), write(int, const void *, unsigned long); void (*signal(int, void (*)(int)))(int);
unsigned geteuid(void), getegid(void); char *getenv(const char *), *strchr(const char *, int); int unsetenv(const char *); void exit(int);
enum { O_RDONLY = 0, F_SETFD = 2, FD_CLOEXEC = 1, SIGPIPE = 13 };
#define SIG_IGN ((void (*)(int))1)
struct dqueue; void dispatch_async(struct dqueue *q, void (^b)(void)), dispatch_release(struct dqueue *); struct dqueue *dispatch_queue_create(const char *, void *);
typedef struct dsema *sema; sema dispatch_semaphore_create(long); long dispatch_semaphore_wait(sema, uint64_t), dispatch_semaphore_signal(sema);
extern struct dqueue _dispatch_main_q;

NSString *const NSFileHandleOperationException = @"NSFileHandleOperationException";
NSString *NSHomeDirectoryForUser(NSString *user) { return NSHomeDirectory(); }

enum { INTERRUPTED = 4097, INVALID = 4099 };
static NSError *xpc_error(int code) {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: code == INVALID ? @"Couldn’t communicate with a helper application." : @"The connection to the helper application was interrupted."}];
}

@interface NSXPCInterface : NSObject { Protocol *_protocol; } @end
@implementation NSXPCInterface
+ (NSXPCInterface *)interfaceWithProtocol:(Protocol *)p { NSXPCInterface *i = [[[self alloc] init] autorelease]; i->_protocol = p; return i; }
- (Protocol *)protocol { return _protocol; } - (void)setProtocol:(Protocol *)p { _protocol = p; }
- (void)setClasses:(NSSet *)c forSelector:(SEL)s argumentIndex:(NSUInteger)i ofReply:(BOOL)r { }   /* (the other side is the app itself) */
- (NSSet *)classesForSelector:(SEL)s argumentIndex:(NSUInteger)i ofReply:(BOOL)r { return [NSSet set]; }
- (void)setInterface:(NSXPCInterface *)i forSelector:(SEL)s argumentIndex:(NSUInteger)a ofReply:(BOOL)r { }
- (NSXPCInterface *)interfaceForSelector:(SEL)s argumentIndex:(NSUInteger)a ofReply:(BOOL)r { return nil; }
@end

@class NSXPCConnection, NSXPCListener;
/* one end of a wire: to a process, or to the other end in this one */
@interface _MWPeer : NSObject { @public int in, out; _MWPeer *other; NSXPCListener *listener; NSMutableDictionary *conns, *waiting; NSTask *task; NSString *name; BOOL dead; NSRecursiveLock *lock; }
- (BOOL)send:(NSDictionary *)m; - (void)take:(NSDictionary *)m; - (void)ended; - (void)listen; @end
@interface _MWWait : NSObject { @public id block; void (^failed)(NSError *); sema done; NSXPCConnection *conn; } @end
@implementation _MWWait - (void)dealloc { [block release]; [failed release]; if (done) dispatch_release((struct dqueue *)done); [conn release]; [super dealloc]; } @end
@interface NSXPCConnection : NSObject { @public
    NSString *_name; NSXPCInterface *_remote, *_exported; id _exportedObject; void (^_invalidation)(void), (^_interruption)(void); _MWPeer *_peer; NSNumber *_chan; struct dqueue *_queue; BOOL _invalid, _resumed; }
- (_MWPeer *)_mwPeer; - (void)invalidate; - (void)_mwCall:(NSDictionary *)m; @end
@interface NSXPCListener : NSObject { @public id _delegate; BOOL _service; _MWPeer *_end; } @end
@interface NSObject (MWListener) - (BOOL)listener:(NSXPCListener *)l shouldAcceptNewConnection:(NSXPCConnection *)c; @end

/* ---------------- arguments to a frame and back */
struct block { void *isa; int flags, reserved; void *invoke; char *desc; };
static const char *block_types(id b) { struct block *k = (struct block *)b; return k && k->flags & 1 << 30 ? *(const char **)(k->desc + 16 + (k->flags & 1 << 25 ? 16 : 0)) : NULL; }
static const char *bare(const char *t) { while (*t && strchr("rnNoORV", *t)) t++; return t; }
static NSUInteger size_of(const char *t) { NSUInteger n = 0; NSGetSizeAndAlignment(t, &n, NULL); return n; }
/* a block goes as a number to answer to; only one of a message can be answered, as on a Mac */
static id pack(const char *t, const void *v, _MWPeer *p, id *block) {
    t = bare(t); if (t[0] == '@' && t[1] == '?') { id b = *(id *)v; const char *bt = block_types(b); if (!b) return @{}; *block = b; return @{@"b": bt ? @(bt) : @"v@?"}; }
    if (*t == '@' || *t == '#') { id o = *(id *)v; NSData *d = o ? [NSKeyedArchiver archivedDataWithRootObject:o] : nil; return d ? @{@"o": d} : @{}; }
    if (*t == '*') return *(char **)v ? @{@"s": [NSData dataWithBytes:*(char **)v length:strlen(*(char **)v) + 1]} : @{}; return @{@"v": [NSData dataWithBytes:v length:size_of(t)]};
}
static id answer(NSString *types, NSNumber *n, _MWPeer *p);
static void unpack(NSDictionary *a, const char *t, void *to, NSNumber *reply, _MWPeer *p) {
    t = bare(t); NSData *d; if (*t == '@' || *t == '#') *(id *)to = a[@"b"] ? answer(a[@"b"], reply, p) : (d = a[@"o"]) ? [NSKeyedUnarchiver unarchiveObjectWithData:d] : nil;
    else if (*t == '*') *(const char **)to = [a[@"s"] bytes]; else if ((d = a[@"v"]) && d.length == size_of(t)) memcpy(to, d.bytes, d.length);
}
/* Blocks of any kind. Whole and real arguments go in registers of their own, each in its order, on Intel and on ARM: a block that takes the first of both
 * is called as any other would be, and the types say which ones are there */
static id answer(NSString *types, NSNumber *n, _MWPeer *p) {
    NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:types.UTF8String]; __block BOOL said = NO;
    void (^b)(long, long, long, long, long, double, double, double, double, double, double, double, double) = ^(long a, long c, long d, long e, long f, double r, double s, double t, double u, double v, double w, double x, double y) {
        if (said) return; said = YES; long whole[] = {a, c, d, e, f}; double real[] = {r, s, t, u, v, w, x, y}; int i = 0, j = 0; NSMutableArray *l = [NSMutableArray array]; id none = nil;
        for (NSUInteger k = 1; k < sig.numberOfArguments; k++) { const char *ty = bare([sig getArgumentTypeAtIndex:k]); BOOL fp = *ty == 'd' || *ty == 'f'; if (fp ? j >= 8 : i >= 5 || size_of(ty) > 8) break; [l addObject:pack(ty, fp ? (void *)&real[j++] : (void *)&whole[i++], p, &none)]; }
        [p send:@{@"r": n, @"a": l}];
    };
    return [[b copy] autorelease];
}
static void call_block(id b, NSArray *args, _MWPeer *p) {
    const char *ty = block_types(b); NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:ty ?: "v@?"]; long w[5] = {0}; double r[8] = {0}; int i = 0, j = 0;
    for (NSUInteger k = 1; k < sig.numberOfArguments && k <= args.count; k++) { const char *t = bare([sig getArgumentTypeAtIndex:k]); BOOL fp = *t == 'd' || *t == 'f'; if (fp ? j >= 8 : i >= 5 || size_of(t) > 8) break; unpack(args[k - 1], t, fp ? (void *)&r[j++] : (void *)&w[i++], nil, p); }
    ((void (*)(id, long, long, long, long, long, double, double, double, double, double, double, double, double))((struct block *)b)->invoke)(b, w[0], w[1], w[2], w[3], w[4], r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]);
}

@implementation _MWPeer
- (instancetype)init { if ((self = [super init])) { in = out = -1; conns = [[NSMutableDictionary alloc] init]; waiting = [[NSMutableDictionary alloc] init]; lock = [[NSRecursiveLock alloc] init]; } return self; }
- (void)dealloc { if (in >= 0) close(in); if (out >= 0) close(out); [conns release]; [waiting release]; [lock release]; [task release]; [name release]; [super dealloc]; }
- (BOOL)send:(NSDictionary *)m {
    if (dead) return NO; NSData *d = [NSPropertyListSerialization dataWithPropertyList:m format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL]; if (!d) return NO;
    if (out < 0) { _MWPeer *o = other; if (!o || o->dead) return NO; [o take:[NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL]]; return YES; }
    uint32_t n = (uint32_t)d.length; NSMutableData *f = [NSMutableData dataWithBytes:&n length:4]; [f appendData:d]; const char *p = f.bytes; size_t left = f.length; [lock lock];
    while (left) { long k = write(out, p, left); if (k <= 0) break; p += k; left -= (size_t)k; } [lock unlock]; return !left;
}
static BOOL get(int fd, void *to, size_t n) { char *p = to; while (n) { long k = read(fd, p, n); if (k <= 0) return NO; p += k; n -= (size_t)k; } return YES; }
- (void)_mwRead { @autoreleasepool {
    uint32_t n; while (get(in, &n, 4) && n < 1u << 30) @autoreleasepool { NSMutableData *d = [NSMutableData dataWithLength:n]; if (!get(in, d.mutableBytes, n)) break; NSDictionary *m = [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL]; if ([m isKindOfClass:[NSDictionary class]]) [self take:m]; }
    [self ended];
} }
- (void)listen { [NSThread detachNewThreadSelector:@selector(_mwRead) toTarget:self withObject:nil]; }
- (void)take:(NSDictionary *)m {
    if (m[@"r"]) {
        [lock lock]; _MWWait *w = [[waiting[m[@"r"]] retain] autorelease]; [waiting removeObjectForKey:m[@"r"]]; [lock unlock]; if (!w) return;
        if (w->done) { call_block(w->block, m[@"a"], self); dispatch_semaphore_signal(w->done); } else dispatch_async(w->conn->_queue, ^{ @autoreleasepool { call_block(w->block, m[@"a"], self); } }); return;
    }
    NSNumber *ch = m[@"c"]; [lock lock]; NSXPCConnection *c = [[conns[ch] retain] autorelease]; [lock unlock];
    if (m[@"x"]) { [c invalidate]; return; }
    if (!c && listener) {   /* someone new */
        c = [[[NSXPCConnection alloc] init] autorelease]; c->_peer = [self retain]; c->_chan = [ch retain]; [lock lock]; conns[ch] = c; [lock unlock]; id d = listener->_delegate;
        if (![d respondsToSelector:@selector(listener:shouldAcceptNewConnection:)] || ![d listener:listener shouldAcceptNewConnection:c]) { [c invalidate]; return; }
    }
    if (c) dispatch_async(c->_queue, ^{ @autoreleasepool { [c _mwCall:m]; } });
}
/* the other process is gone */
- (void)ended {
    if (listener && in >= 0) exit(0); [lock lock]; dead = YES; NSArray *w = [waiting allValues], *c = [conns allValues]; [waiting removeAllObjects]; [conns removeAllObjects]; [lock unlock];
    for (_MWWait *x in w) { if (x->failed) x->failed(xpc_error(INTERRUPTED)); if (x->done) dispatch_semaphore_signal(x->done); }
    for (NSXPCConnection *x in c) { void (^h)(void) = [[x->_interruption copy] autorelease]; if (h && !x->_invalid) dispatch_async(x->_queue, h); }
}
@end

/* the app's service of that name, running: one process for all who ask, started again if it ended */
static _MWPeer *service(NSString *n) {
    static NSMutableDictionary *running; if (!n) return nil;
    @synchronized ([NSXPCInterface class]) {
        if (!running) { running = [[NSMutableDictionary alloc] init]; signal(SIGPIPE, SIG_IGN); } _MWPeer *p = running[n]; if (p && !p->dead) return p;
        NSString *exe = nil; NSMutableArray *in = [NSMutableArray arrayWithObject:[NSBundle mainBundle].bundlePath]; for (NSBundle *b in [NSBundle allFrameworks]) if ([b.bundlePath hasPrefix:in[0]]) [in addObject:b.bundlePath];
        for (NSString *b in in) for (NSString *sub in @[@"Contents/XPCServices", @"XPCServices"]) for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[b stringByAppendingPathComponent:sub] error:NULL]) {
            NSBundle *x = [f hasSuffix:@".xpc"] ? [NSBundle bundleWithPath:[[b stringByAppendingPathComponent:sub] stringByAppendingPathComponent:f]] : nil; if (!exe && [x.bundleIdentifier isEqualToString:n]) exe = x.executablePath; }
        if (!exe) return nil;
        p = [[[_MWPeer alloc] init] autorelease]; NSPipe *to = [NSPipe pipe], *from = [NSPipe pipe]; NSTask *t = [[[NSTask alloc] init] autorelease]; t.launchPath = exe; t.arguments = @[]; t.standardInput = to; t.standardOutput = from;
        NSMutableDictionary *env = [[[[NSProcessInfo processInfo] environment] mutableCopy] autorelease]; env[@"SCION_XPC_SERVICE"] = n; t.environment = env;
        @try { [t launch]; } @catch (NSException *e) { return nil; }
        p->in = dup(from.fileHandleForReading.fileDescriptor); p->out = dup(to.fileHandleForWriting.fileDescriptor); fcntl(p->in, F_SETFD, FD_CLOEXEC); fcntl(p->out, F_SETFD, FD_CLOEXEC); [to.fileHandleForWriting closeFile]; p->task = [t retain]; p->name = [n copy]; running[n] = p; [p listen]; return p;
    }
}

/* the remote object: a message to it is a frame */
@interface _MWXPCProxy : NSProxy { @public Protocol *_protocol; void (^_handler)(NSError *); NSXPCConnection *_conn; BOOL _sync; } @end
@implementation _MWXPCProxy
- (void)dealloc { [_handler release]; [_conn release]; [super dealloc]; }
- (NSMethodSignature *)methodSignatureForSelector:(SEL)s {
    struct objc_method_description d = _protocol ? protocol_getMethodDescription(_protocol, s, YES, YES) : (struct objc_method_description){0, 0};
    if (!d.name && _protocol) d = protocol_getMethodDescription(_protocol, s, NO, YES);
    return [NSMethodSignature signatureWithObjCTypes:d.types ? d.types : "v@:@"];
}
- (void)forwardInvocation:(NSInvocation *)inv {
    _MWPeer *p = [[[_conn _mwPeer] retain] autorelease]; void (^h)(NSError *) = [[_handler retain] autorelease]; if (!p) { if (h) dispatch_async(&_dispatch_main_q, ^{ h(xpc_error(INVALID)); }); return; }
    NSMethodSignature *sig = inv.methodSignature; NSMutableArray *a = [NSMutableArray array]; id block = nil; for (NSUInteger i = 2; i < sig.numberOfArguments; i++) { char v[256] = {0}; const char *t = [sig getArgumentTypeAtIndex:i]; if (size_of(t) > sizeof v) return; [inv getArgument:v atIndex:(NSInteger)i]; [a addObject:pack(t, v, p, &block)]; }
    NSMutableDictionary *m = [NSMutableDictionary dictionaryWithDictionary:@{@"c": _conn->_chan, @"s": NSStringFromSelector(inv.selector), @"a": a}]; _MWWait *w = nil; NSNumber *n = nil;
    if (block) { static int64_t g; n = @(__atomic_add_fetch(&g, 1, __ATOMIC_RELAXED)); m[@"i"] = n; w = [[[_MWWait alloc] init] autorelease]; w->block = [block copy]; w->failed = [h copy]; w->conn = [_conn retain]; if (_sync) w->done = dispatch_semaphore_create(0); [p->lock lock]; p->waiting[n] = w; [p->lock unlock]; }
    if (![p send:m]) { if (n) { [p->lock lock]; BOOL mine = p->waiting[n] != nil; [p->waiting removeObjectForKey:n]; [p->lock unlock]; if (!mine) return; } if (h) { if (_sync) h(xpc_error(INTERRUPTED)); else dispatch_async(_conn->_queue, ^{ h(xpc_error(INTERRUPTED)); }); } return; }
    if (w && w->done) dispatch_semaphore_wait(w->done, ~0ull);
}
- (BOOL)conformsToProtocol:(Protocol *)p { return _protocol && (p == _protocol || protocol_conformsToProtocol(_protocol, p)); }   /* (Swift asks) */
- (BOOL)respondsToSelector:(SEL)s { return YES; } - (id)remoteObjectProxyWithErrorHandler:(void (^)(NSError *))h { return [_conn performSelector:_cmd withObject:(id)h]; }
@end

@interface NSXPCListenerEndpoint : NSObject { @public NSXPCListener *_of; } @end
@implementation NSXPCListenerEndpoint - (void)dealloc { [_of release]; [super dealloc]; } @end
@implementation NSXPCConnection
static NSString *const CURRENT = @"ScionXPCConnection";
+ (NSXPCConnection *)currentConnection { return [[NSThread currentThread] threadDictionary][CURRENT]; }
- (instancetype)init { if ((self = [super init])) { static int64_t g; _chan = [@(__atomic_add_fetch(&g, 1, __ATOMIC_RELAXED)) retain]; _queue = dispatch_queue_create("xpc", NULL); } return self; }
- (instancetype)initWithServiceName:(NSString *)n { if ((self = [self init])) _name = [n copy]; return self; }
- (instancetype)initWithMachServiceName:(NSString *)n options:(NSUInteger)o { return [self initWithServiceName:nil]; }
- (instancetype)initWithListenerEndpoint:(NSXPCListenerEndpoint *)e {
    if (!(self = [self init]) || !e->_of) return self; _MWPeer *a = [[[_MWPeer alloc] init] autorelease], *b = [[[_MWPeer alloc] init] autorelease]; a->other = [b retain]; b->other = [a retain]; b->listener = [e->_of retain]; _peer = [a retain]; a->conns[_chan] = self; return self;   /* (the pair lives as long as the program) */
}
- (void)dealloc { [_name release]; [_remote release]; [_exported release]; [_exportedObject release]; [_invalidation release]; [_interruption release]; [_peer release]; [_chan release]; dispatch_release(_queue); [super dealloc]; }
- (_MWPeer *)_mwPeer {
    if (_invalid) return nil; if (_peer && !(_peer->dead && _name)) return _peer->dead ? nil : _peer; _MWPeer *p = service(_name); if (!p) return nil;
    [p retain]; [_peer release]; _peer = p; [p->lock lock]; p->conns[_chan] = self; [p->lock unlock]; return p;
}
/* a message from the other side to what this one exports */
- (void)_mwCall:(NSDictionary *)m {
    id o = [[_exportedObject retain] autorelease]; SEL s = NSSelectorFromString(m[@"s"]); NSArray *a = m[@"a"]; NSMethodSignature *sig = [o respondsToSelector:s] ? [o methodSignatureForSelector:s] : nil; struct objc_method_description d = {0, 0}; Protocol *p = [_exported protocol];
    if (p) { d = protocol_getMethodDescription(p, s, YES, YES); if (!d.name) d = protocol_getMethodDescription(p, s, NO, YES); } if (!sig || !d.name || a.count + 2 != sig.numberOfArguments) return;   /* only what the interface has */
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig]; inv.target = o; inv.selector = s; for (NSUInteger i = 2; i < sig.numberOfArguments; i++) { char v[256] = {0}; const char *t = [sig getArgumentTypeAtIndex:i]; if (size_of(t) > sizeof v) return; unpack(a[i - 2], t, v, m[@"i"], _peer); [inv setArgument:v atIndex:(NSInteger)i]; }
    NSMutableDictionary *td = [[NSThread currentThread] threadDictionary]; td[CURRENT] = self; [inv invoke]; [td removeObjectForKey:CURRENT];
}
- (NSString *)serviceName { return _name; } - (void)setCodeSigningRequirement:(NSString *)r { }
- (NSXPCInterface *)remoteObjectInterface { return _remote; } - (void)setRemoteObjectInterface:(NSXPCInterface *)i { [i retain]; [_remote release]; _remote = i; }
- (NSXPCInterface *)exportedInterface { return _exported; } - (void)setExportedInterface:(NSXPCInterface *)i { [i retain]; [_exported release]; _exported = i; }
- (id)exportedObject { return _exportedObject; } - (void)setExportedObject:(id)o { [o retain]; [_exportedObject release]; _exportedObject = o; }
- (void (^)(void))invalidationHandler { return _invalidation; } - (void)setInvalidationHandler:(void (^)(void))h { [_invalidation release]; _invalidation = [h copy]; }
- (void (^)(void))interruptionHandler { return _interruption; } - (void)setInterruptionHandler:(void (^)(void))h { [_interruption release]; _interruption = [h copy]; }
- (int)processIdentifier { return _peer->task ? _peer->task.processIdentifier : getpid(); } - (unsigned)effectiveUserIdentifier { return geteuid(); } - (unsigned)effectiveGroupIdentifier { return getegid(); }
- (void)resume { if (_resumed) return; _resumed = YES; if (![self _mwPeer]) [self invalidate]; } - (void)activate { [self resume]; } - (void)suspend { }
- (void)invalidate {
    @synchronized (self) { if (_invalid) return; _invalid = YES; } [[self retain] autorelease]; _MWPeer *p = _peer;
    if (p) { [p->lock lock]; [p->conns removeObjectForKey:_chan]; NSMutableArray *w = [NSMutableArray array]; for (NSNumber *k in [p->waiting allKeys]) { _MWWait *x = p->waiting[k]; if (x->conn == self) { [w addObject:x]; [p->waiting removeObjectForKey:k]; } } [p->lock unlock];
        [p send:@{@"c": _chan, @"x": @1}]; for (_MWWait *x in w) { if (x->failed) x->failed(xpc_error(INVALID)); if (x->done) dispatch_semaphore_signal(x->done); } }
    void (^h)(void) = [[_invalidation retain] autorelease]; self.invalidationHandler = nil; self.interruptionHandler = nil; if (h) dispatch_async(p ? _queue : &_dispatch_main_q, h);
}
- (id)_mwProxy:(void (^)(NSError *))h sync:(BOOL)y { _MWXPCProxy *p = [_MWXPCProxy alloc]; p->_protocol = _remote ? [_remote protocol] : nil; p->_handler = [h copy]; p->_conn = [self retain]; p->_sync = y; return [p autorelease]; }
- (id)remoteObjectProxyWithErrorHandler:(void (^)(NSError *))h { return [self _mwProxy:h sync:NO]; } - (id)synchronousRemoteObjectProxyWithErrorHandler:(void (^)(NSError *))h { return [self _mwProxy:h sync:YES]; }
- (id)remoteObjectProxy { return [self _mwProxy:nil sync:NO]; } - (void)scheduleSendBarrierBlock:(void (^)(void))b { if (b) dispatch_async(_queue, b); }
@end

@implementation NSXPCListener
+ (NSXPCListener *)serviceListener { static NSXPCListener *l; if (!l) { l = [[self alloc] init]; l->_service = getenv("SCION_XPC_SERVICE") != NULL; } return l; }
+ (NSXPCListener *)anonymousListener { return [[[self alloc] init] autorelease]; }
- (instancetype)initWithMachServiceName:(NSString *)n { return [self init]; }
- (id)delegate { return _delegate; } - (void)setDelegate:(id)d { _delegate = d; }
- (NSXPCListenerEndpoint *)endpoint { NSXPCListenerEndpoint *e = [[[NSXPCListenerEndpoint alloc] init] autorelease]; e->_of = [self retain]; return e; }
- (void)resume {   /* in a service this is its life. What it prints goes to the error output: the other one is the wire */
    if (!_service) return; unsetenv("SCION_XPC_SERVICE"); _MWPeer *p = [[_MWPeer alloc] init]; p->in = dup(0); p->out = dup(1); dup2(2, 1); int none = open("/dev/null", O_RDONLY); if (none >= 0) { dup2(none, 0); close(none); }
    signal(SIGPIPE, SIG_IGN); p->listener = [self retain]; [p listen]; for (;;) @autoreleasepool { [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3600]]; }
}
- (void)suspend { } - (void)invalidate { } - (void)activate { [self resume]; } - (void)setConnectionCodeSigningRequirement:(NSString *)r { }
@end

/* ServiceManagement: opening at login, by the host (install.cpp, install_linux.cpp). ponytail: a helper inside the app that opens it at
 * login stands for the app itself; agents and daemons cannot be registered */
extern int64_t _scion_ui(int, uint64_t, uint64_t, uint64_t, uint64_t, uint64_t);
enum { LOGIN_ITEM = 41, ASK = 0, ON = 1, OFF = 2 };
static int login_item(int op) { return (int)_scion_ui(LOGIN_ITEM, (uint64_t)op, 0, 0, 0, 0); }
unsigned char SMLoginItemSetEnabled(CFStringRef identifier, unsigned char enabled) { return login_item(enabled ? ON : OFF) == !!enabled; }
@interface SMAppService : NSObject @end
@implementation SMAppService { BOOL _other; }
+ (SMAppService *)mainAppService { return [[[self alloc] init] autorelease]; }
+ (SMAppService *)loginItemServiceWithIdentifier:(NSString *)i { return [self mainAppService]; }
+ (SMAppService *)agentServiceWithPlistName:(NSString *)n { SMAppService *s = [self mainAppService]; s->_other = YES; return s; }
+ (SMAppService *)daemonServiceWithPlistName:(NSString *)n { return [self agentServiceWithPlistName:n]; }
+ (NSInteger)statusForLegacyURL:(NSURL *)u { return 0; }
+ (void)openSystemSettingsLoginItems { }
- (NSInteger)status { int r = _other ? 0 : login_item(ASK); return r < 0 ? 3 : r; /* not registered, enabled, (requires approval), not found */ }
- (BOOL)registerAndReturnError:(NSError **)e {
    if (!_other && login_item(ON) == 1) return YES;
    if (e) *e = [NSError errorWithDomain:NSCocoaErrorDomain code:3328 userInfo:@{NSLocalizedDescriptionKey: _other ? @"Scion does not run launch agents or daemons" : @"Scion could not make the app open at login"}];
    return NO;
}
- (BOOL)unregisterAndReturnError:(NSError **)e { if (!_other) login_item(OFF); return YES; }
@end
