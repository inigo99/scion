/* runloop.m — scion Foundation: NSRunLoop, NSTimer, NSNotificationCenter, NSOperation(Queue), NSHashTable,
 * NSNumberFormatter, perform-selector helpers and the CFRunLoop entry points. MRC.
 * The main run loop also drains the main dispatch queue, as on macOS.
 * ponytail: run loop modes are accepted but not separated (every timer fires in every mode); the loop polls the main
 * dispatch queue every millisecond instead of waiting on a port. */
#import "internal.h"

typedef struct dqueue *dq_t; typedef struct dgroup *dg_t;
extern struct dqueue _dispatch_main_q; extern int _dispatch_queue_attr_concurrent;
void dispatch_async(dq_t, void (^)(void)); void dispatch_sync(dq_t, void (^)(void));
dq_t dispatch_get_global_queue(long, unsigned long); dq_t dispatch_queue_create(const char *, void *);
dg_t dispatch_group_create(void); void dispatch_group_async(dg_t, dq_t, void (^)(void)); long dispatch_group_wait(dg_t, uint64_t);
int _scion_dispatch_drain_main(void); int usleep(unsigned);
int pthread_key_create(unsigned long *, void (*)(void *)); void *pthread_getspecific(unsigned long); int pthread_setspecific(unsigned long, const void *);
id objc_storeWeak(id *, id); id objc_loadWeakRetained(id *); void objc_destroyWeak(id *);
void *_Block_copy(const void *); void _Block_release(const void *);
#define MAIN_Q (&_dispatch_main_q)

NSString *const NSDefaultRunLoopMode = @"kCFRunLoopDefaultMode", *const NSRunLoopCommonModes = @"kCFRunLoopCommonModes";
const CFStringRef kCFRunLoopDefaultMode = (CFStringRef)@"kCFRunLoopDefaultMode", kCFRunLoopCommonModes = (CFStringRef)@"kCFRunLoopCommonModes";
static NSTimeInterval now(void) { return [NSDate timeIntervalSinceReferenceDate]; }

/* ================================================================ NSTimer */
@implementation NSTimer { NSTimeInterval _fire, _interval, _tolerance; BOOL _repeats, _valid; id _target; SEL _sel; id _info; void (^_block)(NSTimer *); }
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)t repeats:(BOOL)r block:(void (^)(NSTimer *))b {
    return [[[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:t] interval:t repeats:r block:b] autorelease];
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)t repeats:(BOOL)r block:(void (^)(NSTimer *))b {
    NSTimer *x = [self timerWithTimeInterval:t repeats:r block:b]; [[NSRunLoop currentRunLoop] addTimer:x forMode:NSDefaultRunLoopMode]; return x;
}
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)t target:(id)tg selector:(SEL)s userInfo:(id)u repeats:(BOOL)r {
    return [[[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:t] interval:t target:tg selector:s userInfo:u repeats:r] autorelease];
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)t target:(id)tg selector:(SEL)s userInfo:(id)u repeats:(BOOL)r {
    NSTimer *x = [self timerWithTimeInterval:t target:tg selector:s userInfo:u repeats:r]; [[NSRunLoop currentRunLoop] addTimer:x forMode:NSDefaultRunLoopMode]; return x;
}
- (instancetype)initWithFireDate:(NSDate *)d interval:(NSTimeInterval)i repeats:(BOOL)r block:(void (^)(NSTimer *))b {
    _fire = [d timeIntervalSinceReferenceDate]; _interval = i <= 0 ? 0.0001 : i; _repeats = r; _valid = YES; _block = _Block_copy(b); return self;
}
- (instancetype)initWithFireDate:(NSDate *)d interval:(NSTimeInterval)i target:(id)tg selector:(SEL)s userInfo:(id)u repeats:(BOOL)r {
    _fire = [d timeIntervalSinceReferenceDate]; _interval = i <= 0 ? 0.0001 : i; _repeats = r; _valid = YES;
    _target = [tg retain]; _sel = s; _info = [u retain]; return self;
}
- (void)dealloc { [_target release]; [_info release]; if (_block) _Block_release(_block); [super dealloc]; }
- (void)fire {
    if (!_valid) return;
    [[self retain] autorelease];
    if (_block) _block(self); else ((id (*)(id, SEL, id))objc_msgSend)(_target, _sel, self);
    if (!_repeats) [self invalidate];
}
- (void)invalidate {
    if (!_valid) return;
    _valid = NO;
    id t = _target; _target = nil; [t release];       /* breaks the usual target <-> timer cycle, as on macOS */
    if (_block) { _Block_release(_block); _block = nil; }
}
- (BOOL)isValid { return _valid; }
- (NSDate *)fireDate { return [NSDate dateWithTimeIntervalSinceReferenceDate:_fire]; }
- (void)setFireDate:(NSDate *)d { _fire = [d timeIntervalSinceReferenceDate]; }
- (NSTimeInterval)timeInterval { return _repeats ? _interval : 0; }
- (NSTimeInterval)tolerance { return _tolerance; }
- (void)setTolerance:(NSTimeInterval)t { _tolerance = t; }
- (id)userInfo { return _info; }
- (NSTimeInterval)_fireTime { return _fire; }
- (BOOL)_fireIfDue:(NSTimeInterval)t { /* returns YES if it fired */
    if (!_valid || t < _fire) return NO;
    if (_repeats) { _fire += _interval; if (_fire <= t) _fire = t + _interval - __builtin_fmod(t - _fire, _interval); }
    [self fire];
    return YES;
}
@end

/* ================================================================ NSRunLoop */
@interface NSTimer (MWRunLoop) - (NSTimeInterval)_fireTime; - (BOOL)_fireIfDue:(NSTimeInterval)t; @end
extern void (*_scion_main_wake)(void);
/* set by AppKit: dispatches pending window events; returns how many */
int (*_scion_ui_pump)(void);
static unsigned long rl_key;
static NSRunLoop *main_rl;
@interface NSRunLoop (MWWake) - (void)_signal; @end
/* dispatch_async to the main queue: wakes a main run loop that waits without AppKit */
extern void (*_scion_main_rl_wake)(void);
static void main_rl_wake(void) { [main_rl _signal]; }
/* CFRunLoopObserver: around a pass that handled something: kCFRunLoopAfterWaiting, BeforeTimers and BeforeSources before it, BeforeWaiting
 * after it (ponytail: when window events are what it handled, the first three come after them; Entry and Exit are not reported) */
@interface _MWRunLoopObserver : NSObject { @public unsigned long _act; BOOL _repeats, _valid; void (^_block)(id, unsigned long); }
@end
@implementation _MWRunLoopObserver
- (void)dealloc { [_block release]; [super dealloc]; }
@end
/* CFRunLoopSource, version 0: signalled by the program, performed in the next pass (ponytail: no Mach port sources) */
typedef struct { CFIndex version; void *info; const void *(*retain)(const void *); void (*release)(const void *); CFStringRef (*describe)(const void *); Boolean (*equal)(const void *, const void *); CFHashCode (*hash)(const void *);
    void (*schedule)(void *, CFRunLoopRef, CFRunLoopMode); void (*cancel)(void *, CFRunLoopRef, CFRunLoopMode); void (*perform)(void *); } mw_source_context;
@interface _MWRunLoopSource : NSObject { @public mw_source_context _c; volatile int _signaled, _valid; long _order; NSRunLoop *_rl; } @end
@implementation _MWRunLoopSource
- (void)dealloc { if (_c.release && _c.info) _c.release(_c.info); [super dealloc]; }
@end
@implementation NSRunLoop { NSMutableArray *_timers, *_blocks, *_observers, *_sources; pthread_mutex_t _m; pthread_cond_t _cv; BOOL _isMain, _stop, _woken, _slept, _did; NSString *_mode; }
+ (void)_mwSetup {
    pthread_key_create(&rl_key, 0); main_rl = [[NSRunLoop alloc] _initMain:YES]; pthread_setspecific(rl_key, main_rl);
    _scion_main_rl_wake = main_rl_wake;
}
- (instancetype)_initMain:(BOOL)m { _timers = [[NSMutableArray alloc] init]; _blocks = [[NSMutableArray alloc] init]; _isMain = m; return self; }
+ (NSRunLoop *)currentRunLoop {
    NSRunLoop *r = pthread_getspecific(rl_key);
    if (!r) { r = [[NSRunLoop alloc] _initMain:NO]; pthread_setspecific(rl_key, r); [[NSThread currentThread] _mwSetLoop:r]; } /* ponytail: per-thread run loops are never freed */
    return r;
}
+ (NSRunLoop *)mainRunLoop { return main_rl; }
- (NSString *)currentMode { return _mode; }
- (void *)getCFRunLoop { return self; }
/* run loop modes, for timers: a timer fires only in the modes it was added for (common modes: default, modal panel and
 * event tracking). ponytail: blocks, the main queue and window events are serviced in every mode. */
static BOOL mode_matches(NSSet *modes, NSString *m) {
    if (!m || !modes || [modes containsObject:m]) return YES;
    return [modes containsObject:NSRunLoopCommonModes] && ([m isEqualToString:NSDefaultRunLoopMode] || [m isEqualToString:@"NSModalPanelRunLoopMode"] || [m isEqualToString:@"NSEventTrackingRunLoopMode"]);
}
- (void)addTimer:(NSTimer *)t forMode:(NSString *)mode {
    pthread_mutex_lock(&_m);
    NSSet *old = objc_getAssociatedObject(t, "mw_modes");
    objc_setAssociatedObject(t, "mw_modes", old ? [old setByAddingObject:mode ?: NSDefaultRunLoopMode] : [NSSet setWithObject:mode ?: NSDefaultRunLoopMode], OBJC_ASSOCIATION_RETAIN);
    if (!old || [_timers indexOfObjectIdenticalTo:t] == NSNotFound) [_timers addObject:t];   /* (one without modes was never in a loop) */
    _woken = YES; pthread_cond_signal(&_cv); pthread_mutex_unlock(&_m);
    if (_isMain && _scion_main_wake) _scion_main_wake();
}
- (void)performBlock:(void (^)(void))b {
    pthread_mutex_lock(&_m); id c = [b copy]; [_blocks addObject:c]; [c release]; _woken = YES; pthread_cond_signal(&_cv); pthread_mutex_unlock(&_m);
    if (_isMain && _scion_main_wake) _scion_main_wake();
}
- (void)_addObserver:(id)o { if (!_observers) _observers = [[NSMutableArray alloc] init]; if ([_observers indexOfObjectIdenticalTo:o] == NSNotFound) [_observers addObject:o]; }
- (void)_removeObserver:(id)o { [_observers removeObjectIdenticalTo:o]; }
- (void)_addSource:(_MWRunLoopSource *)s {
    pthread_mutex_lock(&_m); if (!_sources) _sources = [[NSMutableArray alloc] init];
    BOOL new = [_sources indexOfObjectIdenticalTo:s] == NSNotFound;
    if (new) { NSUInteger i = 0; while (i < [_sources count] && ((_MWRunLoopSource *)[_sources objectAtIndex:i])->_order <= s->_order) i++; [_sources insertObject:s atIndex:i]; }
    pthread_mutex_unlock(&_m); s->_rl = self; if (new && s->_c.schedule) s->_c.schedule(s->_c.info, (CFRunLoopRef)self, kCFRunLoopDefaultMode);
    [self _wake];
}
- (void)_removeSource:(_MWRunLoopSource *)s {
    [s retain]; pthread_mutex_lock(&_m); BOOL had = [_sources indexOfObjectIdenticalTo:s] != NSNotFound; [_sources removeObjectIdenticalTo:s]; pthread_mutex_unlock(&_m);
    if (had && s->_c.cancel) s->_c.cancel(s->_c.info, (CFRunLoopRef)self, kCFRunLoopDefaultMode);
    [s release];
}
- (BOOL)_hasSource:(id)s { pthread_mutex_lock(&_m); BOOL y = [_sources indexOfObjectIdenticalTo:s] != NSNotFound; pthread_mutex_unlock(&_m); return y; }
- (int)_performSources {
    pthread_mutex_lock(&_m); NSArray *all = nil; for (_MWRunLoopSource *s in _sources) if (s->_signaled) { all = [[_sources copy] autorelease]; break; }
    pthread_mutex_unlock(&_m); int n = 0;
    for (_MWRunLoopSource *s in all) if (s->_valid && __sync_lock_test_and_set(&s->_signaled, 0)) { if (s->_c.perform) s->_c.perform(s->_c.info); n++; }
    return n;
}
- (void)_observe:(unsigned long)act {
    if (act == 0x40 && !_slept) return;   /* it wakes only from a wait it told of (winit counts on it) */
    if (act == 0x20) _slept = YES; else if (act == 0x40) _slept = NO;
    for (_MWRunLoopObserver *o in [[_observers copy] autorelease]) {
        if (!o->_valid || !(o->_act & act)) continue;
        o->_block(o, act);
        if (!o->_repeats) { o->_valid = NO; [_observers removeObjectIdenticalTo:o]; }
    }
}
- (void)performInModes:(NSArray *)modes block:(void (^)(void))b { [self performBlock:b]; }
- (void)_signal { pthread_mutex_lock(&_m); _woken = YES; pthread_cond_signal(&_cv); pthread_mutex_unlock(&_m); }
- (void)_wake { [self _signal]; if (_isMain && _scion_main_wake) _scion_main_wake(); }
/* one pass: perform blocks, fire due timers, drain the main queue. Returns the number of things handled. */
- (int)_pass {
    int n = 0;
    NSTimeInterval t = now();
    NSArray *blocks = nil;
    NSArray *timers = nil;
    BOOL anyInvalid = NO;
    pthread_mutex_lock(&_m);
    if ([_blocks count]) { blocks = [[_blocks copy] autorelease]; [_blocks removeAllObjects]; }
    if ([_timers count]) {
        BOOL anyDue = NO;
        for (NSTimer *x in _timers) {
            if (![x isValid]) { anyInvalid = YES; }
            else if ([x _fireTime] <= t) { anyDue = YES; break; }
        }
        if (anyDue) timers = [[_timers copy] autorelease];
    }
    pthread_mutex_unlock(&_m);
    for (void (^b)(void) in blocks) { b(); n++; }
    if (timers) {
        for (NSTimer *x in timers) if (mode_matches(objc_getAssociatedObject(x, "mw_modes"), _mode) && [x _fireIfDue:t]) n++;
        anyInvalid = YES;
    }
    if (anyInvalid) {
        pthread_mutex_lock(&_m);
        for (NSInteger i = (NSInteger)[_timers count] - 1; i >= 0; i--) if (![[_timers objectAtIndex:(NSUInteger)i] isValid]) [_timers removeObjectAtIndex:(NSUInteger)i];
        pthread_mutex_unlock(&_m);
    }
    if (_isMain) n += _scion_dispatch_drain_main();
    if (_isMain && _scion_ui_pump) n += _scion_ui_pump(); /* AppKit: window events while the app runs the run loop itself */
    if (n && [_observers count]) { [self _observe:0x40]; [self _observe:2]; [self _observe:4]; }
    if (_sources) { int k = [self _performSources]; if (k && !n && [_observers count]) [self _observe:0x40]; n += k; }
    if (n && [_observers count]) [self _observe:0x20];
    return n;
}
- (int)_passInMode:(NSString *)m { NSString *old = _mode; _mode = m; int n = [self _pass]; _mode = old; return n; }
/* the next fire time of a timer that can fire in mode m (nil: any mode). A due timer of another mode must not count,
 * or a modal loop would spin until the modal session ends. */
- (NSTimeInterval)_nextTimerInMode:(NSString *)m {
    NSTimeInterval next = 1e300;
    pthread_mutex_lock(&_m);
    for (NSTimer *x in _timers)
        if ([x isValid] && [x _fireTime] < next && (!m || mode_matches(objc_getAssociatedObject(x, "mw_modes"), m))) next = [x _fireTime];
    pthread_mutex_unlock(&_m);
    return next;
}
- (NSTimeInterval)_nextTimer { return [self _nextTimerInMode:nil]; }
- (BOOL)runMode:(NSString *)mode beforeDate:(NSDate *)limit {
    NSTimeInterval deadline = limit ? [limit timeIntervalSinceReferenceDate] : 0;
    NSString *old = _mode; _mode = mode;
    BOOL handled = NO;
    for (;;) {
        void *pool = objc_autoreleasePoolPush();
        int n = [self _pass];
        objc_autoreleasePoolPop(pool);
        if (n) { _did = handled = YES; break; }
        NSTimeInterval t = now(), next = [self _nextTimerInMode:mode];
        if (!_isMain && next > 1e299 && ![_blocks count] && ![_sources count]) break;           /* no sources: return immediately (NO) */
        if (t >= deadline || _stop) break;
        NSTimeInterval wait = (next < deadline ? next : deadline) - t;
        if (_isMain && _scion_ui_pump && wait > 0.001) wait = 0.001;        /* AppKit: poll window events */
        if (wait > 3600) wait = 3600;
        if (wait > 0) {
            struct timespec ts = {(int64_t)wait, (int64_t)((wait - (int64_t)wait) * 1e9)};
            pthread_mutex_lock(&_m);
            if (![_blocks count] && !_woken) pthread_cond_timedwait_relative_np(&_cv, &_m, &ts);
            _woken = NO;
            pthread_mutex_unlock(&_m);
        }
    }
    _mode = old;
    return handled || _isMain || [self _nextTimerInMode:mode] < 1e299;
}
- (void)runUntilDate:(NSDate *)d {
    _stop = NO;
    while ([d timeIntervalSinceNow] > 0 && !_stop) if (![self runMode:NSDefaultRunLoopMode beforeDate:d]) break;
    _stop = NO;
}
- (void)run { _stop = NO; while (!_stop && [self runMode:NSDefaultRunLoopMode beforeDate:[NSDate distantFuture]]) {} _stop = NO; }
- (void)acceptInputForMode:(NSString *)m beforeDate:(NSDate *)d { [self runMode:m beforeDate:d]; }
- (void)_stop { _stop = YES; [self _wake]; }
- (int)_runIn:(NSString *)m until:(NSDate *)d once:(BOOL)once {   /* CFRunLoopRunInMode: kCFRunLoopRunFinished 1, Stopped 2, TimedOut 3, HandledSource 4 */
    _stop = NO;
    do { _did = NO; BOOL more = [self runMode:m beforeDate:d]; if (_stop) { _stop = NO; return 2; } if (once && _did) return 4; if (!more) return 1; } while ([d timeIntervalSinceNow] > 0);
    return 3;
}
/* CFRunLoopRun. With nothing to run (a thread that waits for a source scion does not implement, such as a
 * DiskArbitration session), it sleeps until something is added or it is stopped instead of spinning. */
- (void)_runUntilStopped {
    _stop = NO;
    while (!_stop) if (![self runMode:NSDefaultRunLoopMode beforeDate:[NSDate distantFuture]]) {
        pthread_mutex_lock(&_m);
        while (!_stop && !_woken && ![_blocks count]) pthread_cond_wait(&_cv, &_m);   /* woken: a block, a timer, a stop */
        _woken = NO;
        pthread_mutex_unlock(&_m);
    }
    _stop = NO;
}
@end

/* CoreFoundation run loop entry points (a CFRunLoopRef is the NSRunLoop) */
CFRunLoopRef CFRunLoopGetCurrent(void) { return (CFRunLoopRef)[NSRunLoop currentRunLoop]; }
CFRunLoopRef CFRunLoopGetMain(void) { return (CFRunLoopRef)[NSRunLoop mainRunLoop]; }
void CFRunLoopRun(void) { [[NSRunLoop currentRunLoop] _runUntilStopped]; }
void CFRunLoopStop(CFRunLoopRef rl) { [(NSRunLoop *)(rl ? (id)rl : [NSRunLoop currentRunLoop]) _stop]; }
void CFRunLoopWakeUp(CFRunLoopRef rl) { [(NSRunLoop *)rl _wake]; }
int CFRunLoopRunInMode(CFRunLoopMode mode, CFTimeInterval seconds, unsigned char returnAfterSource) {
    return [[NSRunLoop currentRunLoop] _runIn:(NSString *)mode until:[NSDate dateWithTimeIntervalSinceNow:seconds] once:returnAfterSource];
}
void CFRunLoopPerformBlock(CFRunLoopRef rl, CFTypeRef mode, void (^b)(void)) { [(NSRunLoop *)rl performBlock:b]; }
unsigned char CFRunLoopIsWaiting(CFRunLoopRef rl) { return NO; }
void *CFRunLoopObserverCreateWithHandler(void *alloc, unsigned long activities, unsigned char repeats, long order, void (^b)(void *obs, unsigned long act)) {
    _MWRunLoopObserver *o = [[_MWRunLoopObserver alloc] init];
    o->_act = activities; o->_repeats = repeats; o->_valid = YES; o->_block = (void (^)(id, unsigned long))[b copy];
    return o;
}
void CFRunLoopAddObserver(CFRunLoopRef rl, void *obs, CFTypeRef mode) { [(NSRunLoop *)rl _addObserver:obs]; }
void CFRunLoopRemoveObserver(CFRunLoopRef rl, void *obs, CFTypeRef mode) { [(NSRunLoop *)rl _removeObserver:obs]; }
void CFRunLoopObserverInvalidate(void *obs) { ((_MWRunLoopObserver *)obs)->_valid = NO; }
Boolean CFRunLoopObserverIsValid(void *obs) { return ((_MWRunLoopObserver *)obs)->_valid; }
typedef struct { CFIndex version; void *info; const void *(*retain)(const void *); void (*release)(const void *); CFStringRef (*describe)(const void *); } mw_loop_context;
void *CFRunLoopObserverCreate(void *alloc, unsigned long activities, Boolean repeats, long order, void (*f)(void *obs, unsigned long act, void *info), mw_loop_context *c) {
    void *info = c ? c->info : 0; if (info && c->retain) info = (void *)c->retain(info);   /* ponytail: never released: an observer lives as long as its loop */
    return CFRunLoopObserverCreateWithHandler(alloc, activities, repeats, order, ^(void *o, unsigned long act) { f(o, act, info); });
}
void *CFRunLoopSourceCreate(void *alloc, long order, mw_source_context *c) {
    _MWRunLoopSource *s = [[_MWRunLoopSource alloc] init]; s->_c = *c; s->_order = order; s->_valid = 1; if (c->retain && c->info) s->_c.info = (void *)c->retain(c->info);
    return s;
}
void CFRunLoopSourceSignal(void *s) { ((_MWRunLoopSource *)s)->_signaled = 1; }
Boolean CFRunLoopSourceIsValid(void *s) { return ((_MWRunLoopSource *)s)->_valid != 0; }
void CFRunLoopSourceInvalidate(void *v) { _MWRunLoopSource *s = v; if (!s->_valid) return; s->_valid = 0; [s->_rl _removeSource:s]; }
void CFRunLoopSourceGetContext(void *s, mw_source_context *c) { *c = ((_MWRunLoopSource *)s)->_c; }
void CFRunLoopAddSource(CFRunLoopRef rl, void *s, CFTypeRef mode) { if (rl && s && [(id)s isKindOfClass:[_MWRunLoopSource class]]) [(NSRunLoop *)rl _addSource:s]; }
void CFRunLoopRemoveSource(CFRunLoopRef rl, void *s, CFTypeRef mode) { if (rl && s && [(id)s isKindOfClass:[_MWRunLoopSource class]]) [(NSRunLoop *)rl _removeSource:s]; }
Boolean CFRunLoopContainsSource(CFRunLoopRef rl, void *s, CFTypeRef mode) { return [(NSRunLoop *)rl _hasSource:s]; }
/* a CFRunLoopTimerRef is the NSTimer */
void *CFRunLoopTimerCreateWithHandler(void *alloc, double at, double every, unsigned long flags, long order, void (^b)(void *)) {
    return [[NSTimer alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceReferenceDate:at] interval:every repeats:every > 0 block:^(NSTimer *t) { b(t); }];
}
void *CFRunLoopTimerCreate(void *alloc, double at, double every, unsigned long flags, long order, void (*f)(void *, void *), mw_loop_context *c) {
    void *info = c ? c->info : 0; if (info && c->retain) info = (void *)c->retain(info);
    return CFRunLoopTimerCreateWithHandler(alloc, at, every, flags, order, ^(void *t) { f(t, info); });
}
void CFRunLoopAddTimer(CFRunLoopRef rl, void *t, CFTypeRef mode) { [(NSRunLoop *)rl addTimer:t forMode:(NSString *)mode]; }
void CFRunLoopTimerInvalidate(void *t) { [(NSTimer *)t invalidate]; }
Boolean CFRunLoopTimerIsValid(void *t) { return [(NSTimer *)t isValid]; }
void CFRunLoopTimerSetNextFireDate(void *t, double at) { [(NSTimer *)t setFireDate:[NSDate dateWithTimeIntervalSinceReferenceDate:at]]; [[NSRunLoop mainRunLoop] _wake]; }
double CFRunLoopTimerGetNextFireDate(void *t) { return [[(NSTimer *)t fireDate] timeIntervalSinceReferenceDate]; }
double CFRunLoopTimerGetInterval(void *t) { return [(NSTimer *)t timeInterval]; }

/* ================================================================ perform-selector helpers */
@implementation NSObject (NSThreadPerformAdditions)
static NSMutableArray *delayed(void);
- (void)performSelectorOnMainThread:(SEL)s withObject:(id)o waitUntilDone:(BOOL)w {
    if (w && [NSThread isMainThread]) { ((id (*)(id, SEL, id))objc_msgSend)(self, s, o); return; }
    [self retain]; [o retain];
    void (^b)(void) = ^{ ((id (*)(id, SEL, id))objc_msgSend)(self, s, o); [o release]; [self release]; };
    if (w) dispatch_sync(MAIN_Q, b); else dispatch_async(MAIN_Q, b);
}
- (void)performSelectorOnMainThread:(SEL)s withObject:(id)o waitUntilDone:(BOOL)w modes:(NSArray *)m { [self performSelectorOnMainThread:s withObject:o waitUntilDone:w]; }
- (void)performSelector:(SEL)s onThread:(NSThread *)t withObject:(id)o waitUntilDone:(BOOL)w {
    if (t == [NSThread mainThread]) { [self performSelectorOnMainThread:s withObject:o waitUntilDone:w]; return; }
    if (w && t == [NSThread currentThread]) { ((id (*)(id, SEL, id))objc_msgSend)(self, s, o); return; }
    for (int i = 0; i < 1000 && ![t _mwLoop] && ![t isFinished]; i++) usleep(1000);   /* (a thread that has just begun has no run loop yet) */
    NSRunLoop *l = [t _mwLoop]; if (!l || [t isFinished]) return;
    NSCondition *c = w ? [[NSCondition alloc] init] : nil; __block BOOL done = NO; [self retain]; [o retain];
    [l performBlock:^{ ((id (*)(id, SEL, id))objc_msgSend)(self, s, o); [o release]; [self release]; if (w) { [c lock]; done = YES; [c signal]; [c unlock]; } }];
    if (w) { [c lock]; while (!done) [c wait]; [c unlock]; [c release]; }
}
- (void)performSelector:(SEL)s onThread:(NSThread *)t withObject:(id)o waitUntilDone:(BOOL)w modes:(NSArray *)m { [self performSelector:s onThread:t withObject:o waitUntilDone:w]; }
- (void)performSelectorInBackground:(SEL)s withObject:(id)o { [NSThread detachNewThreadSelector:s toTarget:self withObject:o]; }
- (void)performSelector:(SEL)s withObject:(id)o afterDelay:(NSTimeInterval)d { [self performSelector:s withObject:o afterDelay:d inModes:nil]; }
/* each one waiting is a timer that says for whom it is, so that it can be canceled */
- (void)performSelector:(SEL)s withObject:(id)o afterDelay:(NSTimeInterval)d inModes:(NSArray *)m {
    NSDictionary *what = @{@"to": [NSValue valueWithPointer:self], @"sel": NSStringFromSelector(s), @"with": o ?: [NSNull null], @"thread": [NSValue valueWithPointer:pthread_self()]};
    [self retain];
    NSTimer *t = [NSTimer timerWithTimeInterval:d repeats:NO block:^(NSTimer *x) {
        @synchronized(@"scion.delayed") { [delayed() removeObjectIdenticalTo:x]; }
        ((id (*)(id, SEL, id))objc_msgSend)(self, s, o);
    }];
    objc_setAssociatedObject(t, "scion_what", what, OBJC_ASSOCIATION_RETAIN);
    [self release];   /* (the timer's block keeps it) */
    @synchronized(@"scion.delayed") { [delayed() addObject:t]; }
    for (NSString *mode in ([m count] ? m : @[NSDefaultRunLoopMode])) [[NSRunLoop currentRunLoop] addTimer:t forMode:mode];
}
static NSMutableArray *delayed(void) { static NSMutableArray *a; if (!a) a = [[NSMutableArray alloc] init]; return a; }   /* under @synchronized */
static void cancel_delayed(id t, SEL s, id o, BOOL any) {   /* those of this thread, as on macOS */
    NSMutableArray *gone = [NSMutableArray array];
    @synchronized(@"scion.delayed") {
        for (NSTimer *x in delayed()) {
            NSDictionary *w = objc_getAssociatedObject(x, "scion_what"); id with = w[@"with"], want = o ?: [NSNull null];
            if ([w[@"to"] pointerValue] == t && [w[@"thread"] pointerValue] == pthread_self() && (any || ([w[@"sel"] isEqual:NSStringFromSelector(s)] && (with == want || [with isEqual:want])))) [gone addObject:x];
        }
        for (NSTimer *x in gone) [delayed() removeObjectIdenticalTo:x];
    }
    for (NSTimer *x in gone) [x invalidate];
}
+ (void)cancelPreviousPerformRequestsWithTarget:(id)t { cancel_delayed(t, NULL, nil, YES); }
+ (void)cancelPreviousPerformRequestsWithTarget:(id)t selector:(SEL)s object:(id)o { cancel_delayed(t, s, o, NO); }
@end

/* ================================================================ NSNotification / NSNotificationCenter */
@implementation NSNotification { NSString *_name; id _object; NSDictionary *_info; }
+ (instancetype)notificationWithName:(NSString *)n object:(id)o { return [self notificationWithName:n object:o userInfo:nil]; }
+ (instancetype)notificationWithName:(NSString *)n object:(id)o userInfo:(NSDictionary *)u { return [[[self alloc] initWithName:n object:o userInfo:u] autorelease]; }
- (instancetype)initWithName:(NSString *)n object:(id)o userInfo:(NSDictionary *)u { _name = [n copy]; _object = [o retain]; _info = [u copy]; return self; }
- (void)dealloc { [_name release]; [_object release]; [_info release]; [super dealloc]; }
- (NSString *)name { return _name; }
- (id)object { return _object; }
- (NSDictionary *)userInfo { return _info; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSString *)description { return [NSString stringWithFormat:@"NSConcreteNotification %p {name = %@}", self, _name]; }
@end

@interface __NSObserver : NSObject { @public id _weak; void *_who; SEL _sel; NSString *_name; void *_object; void (^_block)(NSNotification *); NSOperationQueue *_queue; } @end
@implementation __NSObserver
- (void)dealloc { objc_destroyWeak(&_weak); [_name release]; [_queue release]; if (_block) _Block_release(_block); [super dealloc]; }
@end
/* the observers by the name they wait for; those of any name are under NSNull */
@implementation NSNotificationCenter { NSMutableDictionary *_obs; pthread_mutex_t _m; }
+ (NSNotificationCenter *)defaultCenter { static NSNotificationCenter *c; if (!c) c = [[NSNotificationCenter alloc] init]; return c; }
- (instancetype)init { _obs = [[NSMutableDictionary alloc] init]; return self; }
- (void)dealloc { [_obs release]; [super dealloc]; }
- (void)_add:(__NSObserver *)o {
    id k = o->_name ?: (id)[NSNull null]; pthread_mutex_lock(&_m);
    NSMutableArray *a = [_obs objectForKey:k]; if (!a) { a = [[NSMutableArray alloc] init]; [_obs setObject:a forKey:k]; [a release]; } [a addObject:o];
    pthread_mutex_unlock(&_m);
}
- (void)addObserver:(id)obs selector:(SEL)s name:(NSString *)n object:(id)obj {
    __NSObserver *o = [[__NSObserver alloc] init];
    objc_storeWeak(&o->_weak, obs); o->_who = obs; o->_sel = s; o->_name = [n copy]; o->_object = obj;
    [self _add:o]; [o release];
}
- (id)addObserverForName:(NSString *)n object:(id)obj queue:(NSOperationQueue *)q usingBlock:(void (^)(NSNotification *))b {
    __NSObserver *o = [[__NSObserver alloc] init];
    o->_name = [n copy]; o->_object = obj; o->_block = _Block_copy(b); o->_queue = [q retain];
    [self _add:o];
    return [o autorelease];   /* the token: pass it to -removeObserver: */
}
/* what goes away is released after the lock: removed observers, with their blocks and what those hold, whose deallocs may remove
   observers themselves (a Swift deinit often does). An observer is known by its address: one that is being deallocated has no weak references any more */
- (void)removeObserver:(id)obs name:(NSString *)n object:(id)obj {
    if (!obs) return;
    NSMutableArray *gone = nil; BOOL token = object_getClass(obs) == [__NSObserver class];
    if (token) { NSString *own = ((__NSObserver *)obs)->_name; if (n && ![n isEqual:own]) return; n = own; if (!own) n = (id)[NSNull null]; }
    pthread_mutex_lock(&_m);
    for (id k in n ? [NSArray arrayWithObject:n] : [_obs allKeys]) {
        NSMutableArray *a = [_obs objectForKey:k];
        for (NSInteger i = (NSInteger)[a count] - 1; i >= 0; i--) {
            __NSObserver *o = [a objectAtIndex:(NSUInteger)i];
            if ((o != obs && o->_who != (void *)obs) || (obj && obj != o->_object)) continue;
            if (!gone) gone = [[NSMutableArray alloc] init]; [gone addObject:o]; [a removeObjectAtIndex:(NSUInteger)i]; if (token) break;
        }
        if (a && ![a count]) [_obs removeObjectForKey:k];
    }
    pthread_mutex_unlock(&_m);
    [gone release];
}
- (void)removeObserver:(id)obs { [self removeObserver:obs name:nil object:nil]; }
- (void)postNotification:(NSNotification *)note {
    NSString *n = [note name]; id obj = [note object]; NSMutableArray *list = nil;
    pthread_mutex_lock(&_m);
    for (int any = 0; any < 2; any++) { NSArray *a = [_obs objectForKey:any ? (id)[NSNull null] : n]; if ([a count]) { if (!list) list = [NSMutableArray array]; [list addObjectsFromArray:a]; } }
    pthread_mutex_unlock(&_m);
    BOOL hasDead = NO;
    for (__NSObserver *o in list) {
        if (o->_object && o->_object != obj) continue;
        if (o->_block) {
            NSOperationQueue *q = o->_queue;
            if (!q || (q == [NSOperationQueue mainQueue] && [NSThread isMainThread]) || q == [NSOperationQueue currentQueue]) o->_block(note);
            else { NSBlockOperation *op = [NSBlockOperation blockOperationWithBlock:^{ o->_block(note); }]; [q addOperations:[NSArray arrayWithObject:op] waitUntilFinished:YES]; }
        } else {
            id w = objc_loadWeakRetained(&o->_weak);
            if (w) { ((id (*)(id, SEL, id))objc_msgSend)(w, o->_sel, note); [w release]; }
            else hasDead = YES;
        }
    }
    if (hasDead) {
        pthread_mutex_lock(&_m);
        for (int any = 0; any < 2; any++) {
            NSMutableArray *a = [_obs objectForKey:any ? (id)[NSNull null] : n];
            for (NSInteger i = (NSInteger)[a count] - 1; i >= 0; i--) {
                __NSObserver *o = [a objectAtIndex:(NSUInteger)i]; if (o->_block) continue;
                id w = objc_loadWeakRetained(&o->_weak); if (!w) [a removeObjectAtIndex:(NSUInteger)i]; else [w autorelease];   /* (not released under the lock: it may be the last one) */
            }
        }
        pthread_mutex_unlock(&_m);
    }
}
- (void)postNotificationName:(NSString *)n object:(id)o { [self postNotification:[NSNotification notificationWithName:n object:o userInfo:nil]]; }
- (void)postNotificationName:(NSString *)n object:(id)o userInfo:(NSDictionary *)u { [self postNotification:[NSNotification notificationWithName:n object:o userInfo:u]]; }
@end

/* ================================================================ NSOperation / NSBlockOperation / NSOperationQueue */
@implementation NSOperation { @protected BOOL _cancelled, _executing, _finished; void (^_completion)(void); NSMutableArray *_deps; NSCondition *_done; NSString *_name; NSInteger _prio; }
- (instancetype)init { _done = [[NSCondition alloc] init]; _deps = [[NSMutableArray alloc] init]; return self; }
- (void)dealloc { [_done release]; [_deps release]; [_name release]; if (_completion) _Block_release(_completion); [super dealloc]; }
- (void)main { }
- (void)start {
    for (NSOperation *d in [[_deps copy] autorelease]) [d waitUntilFinished];   /* ponytail: dependencies wait inside the worker */
    _executing = YES;
    if (!_cancelled) { void *pool = objc_autoreleasePoolPush(); [self main]; objc_autoreleasePoolPop(pool); }
    _executing = NO;
    [_done lock]; _finished = YES; [_done broadcast]; [_done unlock];
    if (_completion) _completion();
}
- (void)cancel { _cancelled = YES; }
- (BOOL)isCancelled { return _cancelled; }
- (BOOL)isExecuting { return _executing; }
- (BOOL)isFinished { return _finished; }
- (BOOL)isReady { return YES; }
- (BOOL)isConcurrent { return NO; }
- (BOOL)isAsynchronous { return NO; }
- (void)waitUntilFinished { [_done lock]; while (!_finished) [_done wait]; [_done unlock]; }
- (void)addDependency:(NSOperation *)o { [_deps addObject:o]; }
- (void)removeDependency:(NSOperation *)o { [_deps removeObjectIdenticalTo:o]; }
- (NSArray *)dependencies { return [[_deps copy] autorelease]; }
- (void (^)(void))completionBlock { return _completion; }
- (void)setCompletionBlock:(void (^)(void))b { if (_completion) _Block_release(_completion); _completion = b ? _Block_copy(b) : 0; }
- (NSString *)name { return _name; }
- (void)setName:(NSString *)n { [_name release]; _name = [n copy]; }
- (NSInteger)queuePriority { return _prio; }
- (void)setQueuePriority:(NSInteger)p { _prio = p; }
- (void)setQualityOfService:(NSInteger)q { }
@end
@implementation NSBlockOperation { NSMutableArray *_blocks; }
+ (instancetype)blockOperationWithBlock:(void (^)(void))b { NSBlockOperation *o = [[[self alloc] init] autorelease]; [o addExecutionBlock:b]; return o; }
- (void)addExecutionBlock:(void (^)(void))b { if (!_blocks) _blocks = [[NSMutableArray alloc] init]; id c = [b copy]; [_blocks addObject:c]; [c release]; }
- (NSArray *)executionBlocks { return [[_blocks copy] autorelease]; }
- (void)dealloc { [_blocks release]; [super dealloc]; }
- (void)main { for (void (^b)(void) in _blocks) b(); }
@end

static unsigned long current_q_key;
@implementation NSOperationQueue { dq_t _q; dg_t _g; NSInteger _max; NSString *_name; BOOL _suspended, _isMain; NSMutableArray *_ops; pthread_mutex_t _m; }
+ (void)_mwSetup { pthread_key_create(&current_q_key, 0); }
+ (NSOperationQueue *)mainQueue {
    static NSOperationQueue *m;
    if (!m) { m = [[NSOperationQueue alloc] init]; m->_q = MAIN_Q; m->_isMain = YES; m->_max = 1; m->_name = @"NSOperationQueue Main Queue"; }
    return m;
}
+ (NSOperationQueue *)currentQueue { NSOperationQueue *q = pthread_getspecific(current_q_key); return q ? q : ([NSThread isMainThread] ? [self mainQueue] : nil); }
- (instancetype)init { _max = -1; _g = dispatch_group_create(); _ops = [[NSMutableArray alloc] init]; return self; }
- (dq_t)_dq {
    if (!_q) _q = _max == 1 ? dispatch_queue_create("NSOperationQueue", 0) : dispatch_get_global_queue(0, 0); /* ponytail: max>1 not throttled */
    return _q;
}
- (void)addOperation:(NSOperation *)op {
    [op retain];
    pthread_mutex_lock(&_m); [_ops addObject:op]; pthread_mutex_unlock(&_m);
    dispatch_group_async(_g, [self _dq], ^{
        void *prev = pthread_getspecific(current_q_key); pthread_setspecific(current_q_key, self);
        [op start];
        pthread_setspecific(current_q_key, prev);
        pthread_mutex_lock(&_m); [_ops removeObjectIdenticalTo:op]; pthread_mutex_unlock(&_m);
        [op release];
    });
}
- (void)addOperations:(NSArray *)ops waitUntilFinished:(BOOL)w {
    for (NSOperation *o in ops) [self addOperation:o];
    if (w) for (NSOperation *o in ops) [o waitUntilFinished];
}
- (void)addOperationWithBlock:(void (^)(void))b { [self addOperation:[NSBlockOperation blockOperationWithBlock:b]]; }
- (void)addBarrierBlock:(void (^)(void))b { [self waitUntilAllOperationsAreFinished]; [self addOperationWithBlock:b]; } /* ponytail: blocks the caller */
- (void)waitUntilAllOperationsAreFinished {
    if (_isMain) { while ([self operationCount]) { if ([NSThread isMainThread]) _scion_dispatch_drain_main(); else usleep(1000); } return; }
    dispatch_group_wait(_g, ~0ull);
}
- (void)cancelAllOperations { pthread_mutex_lock(&_m); for (NSOperation *o in _ops) [o cancel]; pthread_mutex_unlock(&_m); }
- (NSUInteger)operationCount { pthread_mutex_lock(&_m); NSUInteger n = [_ops count]; pthread_mutex_unlock(&_m); return n; }
- (NSArray *)operations { pthread_mutex_lock(&_m); NSArray *a = [[_ops copy] autorelease]; pthread_mutex_unlock(&_m); return a; }
- (NSInteger)maxConcurrentOperationCount { return _max; }
- (void)setMaxConcurrentOperationCount:(NSInteger)n { if (!_isMain && !_q) _max = n; }
- (NSString *)name { return _name; }
- (void)setName:(NSString *)n { [_name release]; _name = [n copy]; }
- (BOOL)isSuspended { return _suspended; }
- (void)setSuspended:(BOOL)s { _suspended = s; } /* ponytail: suspension is not enforced */
- (void)setQualityOfService:(NSInteger)q { }
- (dq_t)underlyingQueue { return [self _dq]; }
- (void)setUnderlyingQueue:(dq_t)q { _q = q; }
@end

/* ================================================================ NSHashTable (weak or strong object sets) */
enum { PF_STRONG = 0, PF_OPAQUE = 2, PF_WEAK = 5, PF_COPYIN = 1 << 16, PF_OBJECT_PERSONALITY = 0, PF_POINTER_PERSONALITY = 1 << 9 };
/* the C interface's functions for what a table holds (NSCreateMapTable, NSCreateHashTable); keys, values and members alike */
struct table_calls { NSUInteger (*hash)(id, const void *); BOOL (*same)(id, const void *, const void *); void (*retain)(id, const void *); void (*release)(id, void *); NSString *(*describe)(id, const void *); const void *not_a_key; };
struct value_calls { void (*retain)(id, const void *); void (*release)(id, void *); NSString *(*describe)(id, const void *); };
static BOOL is_object(NSUInteger opt) { NSUInteger m = opt & 0xFF; return m == PF_STRONG || m == PF_WEAK; }   /* the other kinds of memory are not the table's to keep */
/* where each member is, by its hash: chains through the slots, which are in no order (the last one takes the place of one that goes) */
struct index { uint32_t *head, *next; NSUInteger *h, buckets; };
static uint32_t *ix_head(struct index *x, NSUInteger h) { h ^= h >> 32; h *= 0x9E3779B97F4A7C15ull; return &x->head[(h >> 32) & (x->buckets - 1)]; }
static void ix_link(struct index *x, NSUInteger i) { uint32_t *p = ix_head(x, x->h[i]); x->next[i] = *p; *p = (uint32_t)i + 1; }
static void ix_room(struct index *x, NSUInteger n, NSUInteger cap) {   /* for cap slots, of which n are taken */
    x->next = realloc(x->next, cap * sizeof *x->next); x->h = realloc(x->h, cap * sizeof *x->h);
    NSUInteger b = x->buckets ?: 8; while (b < cap) b *= 2; if (b == x->buckets) return;
    free(x->head); x->head = calloc(b, sizeof *x->head); x->buckets = b; for (NSUInteger i = 0; i < n; i++) ix_link(x, i);
}
static void ix_unlink(struct index *x, NSUInteger i) { uint32_t *p = ix_head(x, x->h[i]); while (*p != i + 1) p = &x->next[*p - 1]; *p = x->next[i]; }
static void ix_drop(struct index *x, NSUInteger i, NSUInteger last) { ix_unlink(x, i); if (i != last) { ix_unlink(x, last); x->h[i] = x->h[last]; ix_link(x, i); } }   /* the last one goes to i */
static void ix_free(struct index *x) { free(x->head); free(x->next); free(x->h); }
#define ix_each(x, hash, i) for (uint32_t at_ = (x)->buckets ? *ix_head(x, hash) : 0, i; at_ && (i = at_ - 1, 1); at_ = (x)->next[i]) if ((x)->h[i] == (hash))
@implementation NSHashTable { id **_slots; NSUInteger _n, _cap; NSUInteger _opt; unsigned long _mut; const struct table_calls *_calls; struct index _ix; }
+ (NSHashTable *)weakObjectsHashTable { return [[[self alloc] initWithOptions:PF_WEAK capacity:0] autorelease]; }
+ (NSHashTable *)hashTableWithOptions:(NSUInteger)o { return [[[self alloc] initWithOptions:o capacity:0] autorelease]; }
+ (NSHashTable *)hashTableWithWeakObjects { return [self weakObjectsHashTable]; }
- (instancetype)init { return [self initWithOptions:PF_STRONG capacity:0]; }
- (instancetype)initWithOptions:(NSUInteger)o capacity:(NSUInteger)c { _opt = o; return self; }
- (BOOL)_weak { return (_opt & 0xFF) == PF_WEAK; }
- (id)_get:(NSUInteger)i { return [self _weak] ? [objc_loadWeakRetained(_slots[i]) autorelease] : *_slots[i]; }
- (void)_compact {
    if ([self _weak]) for (NSUInteger i = 0; i < _n;) { if (!*_slots[i]) [self _drop:i]; else i++; }
}
- (void)_drop:(NSUInteger)i {
    if ([self _weak]) objc_destroyWeak(_slots[i]); else [self _let:*_slots[i]];
    free(_slots[i]); ix_drop(&_ix, i, --_n); _slots[i] = _slots[_n]; _mut++;
}
- (void)_let:(id)o { if (_calls) { if (_calls->release) _calls->release(self, o); } else if (is_object(_opt)) [o release]; }
- (BOOL)_same:(id)a as:(id)b { if (_calls) return a == b || (_calls->same && _calls->same(self, a, b)); return a == b || (is_object(_opt) && !(_opt & PF_POINTER_PERSONALITY) && [a isEqual:b]); }
- (NSUInteger)_hash:(id)o { return _calls ? _calls->hash ? _calls->hash(self, o) : 0 : is_object(_opt) && !(_opt & PF_POINTER_PERSONALITY) ? [o hash] : (NSUInteger)o; }
- (NSInteger)_find:(id)o hash:(NSUInteger)h { ix_each(&_ix, h, i) if ([self _same:[self _get:i] as:o]) return (NSInteger)i; return -1; }
- (NSInteger)_find:(id)o { return _n ? [self _find:o hash:[self _hash:o]] : -1; }
- (void)addObject:(id)o {
    if (!o) return;
    NSUInteger h = [self _hash:o]; if ([self _find:o hash:h] >= 0) return;
    if (_n == _cap) { [self _compact]; if (_n * 2 >= _cap) { _cap = _cap * 2 + 8; _slots = realloc(_slots, _cap * sizeof(id *)); ix_room(&_ix, _n, _cap); } }
    id *box = calloc(1, sizeof(id));
    if ([self _weak]) objc_storeWeak(box, o); else if (_calls) { *box = o; if (_calls->retain) _calls->retain(self, o); } else *box = !is_object(_opt) ? o : (_opt & PF_COPYIN) ? [o copy] : [o retain];
    _slots[_n] = box; _ix.h[_n] = h; ix_link(&_ix, _n++); _mut++;
}
- (void)removeObject:(id)o { NSInteger i = [self _find:o]; if (i >= 0) [self _drop:(NSUInteger)i]; }
- (void)removeAllObjects { while (_n) [self _drop:_n - 1]; }
- (void)dealloc { [self removeAllObjects]; free(_slots); ix_free(&_ix); [super dealloc]; }
- (BOOL)containsObject:(id)o { return o && [self _find:o] >= 0; }
- (id)member:(id)o { NSInteger i = o ? [self _find:o] : -1; return i >= 0 ? [self _get:(NSUInteger)i] : nil; }
- (NSUInteger)count { [self _compact]; return _n; }
- (NSArray *)allObjects { NSMutableArray *a = [NSMutableArray array]; [self _compact]; for (NSUInteger i = 0; i < _n; i++) { id o = [self _get:i]; if (o) [a addObject:o]; } return a; }
- (id)anyObject { return [[self allObjects] firstObject]; }
- (NSSet *)setRepresentation { return [NSSet setWithArray:[self allObjects]]; }
- (NSEnumerator *)objectEnumerator { return [[self allObjects] objectEnumerator]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)n {
    /* ponytail: iterates a snapshot (kept in extra[0]); mutating the table while enumerating is allowed */
    if (!s->state) { s->extra[0] = (unsigned long)[[self allObjects] retain]; s->state = 1; }
    NSArray *a = (NSArray *)s->extra[0];
    if (!a) return 0;
    NSUInteger i = s->state - 1, k = 0, total = [a count];
    while (k < n && i + k < total) { b[k] = [a objectAtIndex:i + k]; k++; }
    s->state += k; s->itemsPtr = b; s->mutationsPtr = &s->extra[1];
    if (!k) { [a autorelease]; s->extra[0] = 0; }
    return k;
}
- (id)copyWithZone:(NSZone *)z { NSHashTable *h = [[NSHashTable alloc] initWithOptions:_opt capacity:0]; for (id o in [self allObjects]) [h addObject:o]; return h; }
NSHashTable *NSCreateHashTable(struct table_calls c, NSUInteger n) { NSHashTable *h = [[NSHashTable alloc] initWithOptions:PF_OPAQUE capacity:n]; struct table_calls *k = malloc(sizeof c); *k = c; h->_calls = k; return h; }   /* ponytail: the calls (48 bytes) stay */
@end
void NSFreeHashTable(NSHashTable *h) { [h release]; } void NSResetHashTable(NSHashTable *h) { [h removeAllObjects]; } NSUInteger NSCountHashTable(NSHashTable *h) { return [h count]; } void *NSHashGet(NSHashTable *h, const void *p) { return (void *)[h member:(id)p]; }
void NSHashInsert(NSHashTable *h, const void *p) { [h removeObject:(id)p]; [h addObject:(id)p]; } void *NSHashInsertIfAbsent(NSHashTable *h, const void *p) { void *o = NSHashGet(h, p); if (!o) [h addObject:(id)p]; return o; } void NSHashRemove(NSHashTable *h, const void *p) { [h removeObject:(id)p]; }

/* ================================================================ NSMapTable (weak or strong keys and values; keys are not copied) */
@implementation NSMapTable { id **_k, **_v; NSUInteger _n, _cap, _ko, _vo; struct table_calls *_kc; struct value_calls _vc; struct index _ix; }
+ (NSMapTable *)mapTableWithKeyOptions:(NSUInteger)k valueOptions:(NSUInteger)v { return [[[self alloc] initWithKeyOptions:k valueOptions:v capacity:0] autorelease]; }
+ (NSMapTable *)strongToStrongObjectsMapTable { return [self mapTableWithKeyOptions:PF_STRONG valueOptions:PF_STRONG]; }
+ (NSMapTable *)strongToWeakObjectsMapTable { return [self mapTableWithKeyOptions:PF_STRONG valueOptions:PF_WEAK]; }
+ (NSMapTable *)weakToStrongObjectsMapTable { return [self mapTableWithKeyOptions:PF_WEAK valueOptions:PF_STRONG]; }
+ (NSMapTable *)weakToWeakObjectsMapTable { return [self mapTableWithKeyOptions:PF_WEAK valueOptions:PF_WEAK]; }
- (instancetype)init { return [self initWithKeyOptions:PF_STRONG valueOptions:PF_STRONG capacity:0]; }
- (instancetype)initWithKeyOptions:(NSUInteger)k valueOptions:(NSUInteger)v capacity:(NSUInteger)c { _ko = k; _vo = v; return self; }
static id *mt_box(id o, NSUInteger opt) {
    id *b = calloc(1, sizeof(id));
    if ((opt & 0xFF) == PF_WEAK) objc_storeWeak(b, o); else *b = !is_object(opt) ? o : (opt & PF_COPYIN) ? [o copy] : [o retain];
    return b;
}
static void mt_free(id *b, NSUInteger opt) { if ((opt & 0xFF) == PF_WEAK) objc_destroyWeak(b); else if (is_object(opt)) [*b release]; free(b); }
static id mt_get(id *b, NSUInteger opt) { return (opt & 0xFF) == PF_WEAK ? [objc_loadWeakRetained(b) autorelease] : *b; }
- (void)_drop:(NSUInteger)i { if (_kc) { if (_kc->release) _kc->release(self, *_k[i]); if (_vc.release) _vc.release(self, *_v[i]); } mt_free(_k[i], _ko); mt_free(_v[i], _vo); ix_drop(&_ix, i, --_n); _k[i] = _k[_n]; _v[i] = _v[_n]; }
- (void)_compact { if ((_ko & 0xFF) == PF_WEAK || (_vo & 0xFF) == PF_WEAK) for (NSUInteger i = 0; i < _n;) { if (!mt_get(_k[i], _ko) || !mt_get(_v[i], _vo)) [self _drop:i]; else i++; } }
- (NSUInteger)_hash:(id)k { return _kc ? _kc->hash ? _kc->hash(self, k) : 0 : is_object(_ko) && !(_ko & PF_POINTER_PERSONALITY) ? [k hash] : (NSUInteger)k; }
- (NSInteger)_find:(id)key hash:(NSUInteger)h {
    BOOL ptr = (_ko & PF_POINTER_PERSONALITY) != 0 || !is_object(_ko);
    ix_each(&_ix, h, i) { id k = _kc ? *_k[i] : mt_get(_k[i], _ko); if (k == key || (_kc ? _kc->same && _kc->same(self, k, key) : !ptr && [k isEqual:key])) return (NSInteger)i; }
    return -1;
}
- (NSInteger)_find:(id)key { return _n ? [self _find:key hash:[self _hash:key]] : -1; }
- (void)_put:(id)o key:(id)key hash:(NSUInteger)h {
    if (_n == _cap) { [self _compact]; if (_n * 2 >= _cap) { _cap = _cap * 2 + 8; _k = realloc(_k, _cap * sizeof(id *)); _v = realloc(_v, _cap * sizeof(id *)); ix_room(&_ix, _n, _cap); } }
    _k[_n] = mt_box(key, _ko); _v[_n] = mt_box(o, _vo); _ix.h[_n] = h; ix_link(&_ix, _n++);
}
- (id)objectForKey:(id)key { NSInteger i = key ? [self _find:key] : -1; return i >= 0 ? mt_get(_v[i], _vo) : nil; }
- (void)setObject:(id)o forKey:(id)key {
    if (!key) return;
    if (!o) { [self removeObjectForKey:key]; return; }
    NSUInteger h = [self _hash:key]; NSInteger i = [self _find:key hash:h];
    if (i >= 0) { id *nb = mt_box(o, _vo); mt_free(_v[i], _vo); _v[i] = nb; return; }
    [self _put:o key:key hash:h];
}
- (void)removeObjectForKey:(id)key { NSInteger i = key ? [self _find:key] : -1; if (i >= 0) [self _drop:(NSUInteger)i]; }
- (void)removeAllObjects { while (_n) [self _drop:_n - 1]; }
- (void)dealloc { [self removeAllObjects]; free(_k); free(_v); ix_free(&_ix); [super dealloc]; }
- (NSUInteger)count { [self _compact]; return _n; }
- (NSArray *)_keys { NSMutableArray *a = [NSMutableArray array]; [self _compact]; for (NSUInteger i = 0; i < _n; i++) [a addObject:mt_get(_k[i], _ko)]; return a; }
- (NSEnumerator *)keyEnumerator { return [[self _keys] objectEnumerator]; }
- (NSEnumerator *)objectEnumerator { NSMutableArray *a = [NSMutableArray array]; [self _compact]; for (NSUInteger i = 0; i < _n; i++) [a addObject:mt_get(_v[i], _vo)]; return [a objectEnumerator]; }
- (NSDictionary *)dictionaryRepresentation { NSMutableDictionary *d = [NSMutableDictionary dictionary]; [self _compact]; for (NSUInteger i = 0; i < _n; i++) [d setObject:mt_get(_v[i], _vo) forKey:mt_get(_k[i], _ko)]; return d; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)n {
    if (!s->state) { s->extra[0] = (unsigned long)[[self _keys] retain]; s->state = 1; }
    NSArray *a = (NSArray *)s->extra[0];
    if (!a) return 0;
    NSUInteger i = s->state - 1, k = 0, total = [a count];
    while (k < n && i + k < total) { b[k] = [a objectAtIndex:i + k]; k++; }
    s->state += k; s->itemsPtr = b; s->mutationsPtr = &s->extra[1];
    if (!k) { [a autorelease]; s->extra[0] = 0; }
    return k;
}
- (id)copyWithZone:(NSZone *)z {
    NSMapTable *m = [[NSMapTable alloc] initWithKeyOptions:_ko valueOptions:_vo capacity:0];
    [self _compact];
    for (NSUInteger i = 0; i < _n; i++) [m setObject:mt_get(_v[i], _vo) forKey:mt_get(_k[i], _ko)];
    return m;
}
NSMapTable *NSCreateMapTable(struct table_calls k, struct value_calls v, NSUInteger n) { NSMapTable *m = [[NSMapTable alloc] initWithKeyOptions:PF_OPAQUE valueOptions:PF_OPAQUE capacity:n]; m->_kc = malloc(sizeof k); *m->_kc = k; m->_vc = v; return m; }
void *NSMapGet(NSMapTable *m, const void *k) { NSInteger i = [m _find:(id)k]; return i >= 0 ? (void *)mt_get(m->_v[i], m->_vo) : NULL; }
BOOL NSMapMember(NSMapTable *m, const void *k, void **key, void **v) { NSInteger i = [m _find:(id)k]; if (i < 0) return NO; if (key) *key = (void *)mt_get(m->_k[i], m->_ko); if (v) *v = (void *)mt_get(m->_v[i], m->_vo); return YES; }
void NSMapRemove(NSMapTable *m, const void *k) { NSInteger i = [m _find:(id)k]; if (i >= 0) [m _drop:(NSUInteger)i]; }
void NSMapInsert(NSMapTable *m, const void *k, const void *v) {   /* (0 is a key and a value like others here, unless the keys' calls say not) */
    if (!m->_kc) { [m setObject:(id)v forKey:(id)k]; return; }
    if (m->_kc->retain) m->_kc->retain(m, k); if (m->_vc.retain) m->_vc.retain(m, v); NSMapRemove(m, k);
    [m _put:(id)v key:(id)k hash:[m _hash:(id)k]];
}
@end
void *NSMapInsertIfAbsent(NSMapTable *m, const void *k, const void *v) { void *o = NSMapGet(m, k); if (!o) NSMapInsert(m, k, v); return o; } void NSMapInsertKnownAbsent(NSMapTable *m, const void *k, const void *v) { NSMapInsert(m, k, v); }
void NSResetMapTable(NSMapTable *m) { [m removeAllObjects]; } void NSFreeMapTable(NSMapTable *m) { [m release]; } NSUInteger NSCountMapTable(NSMapTable *m) { return [m count]; } NSArray *NSAllMapTableKeys(NSMapTable *m) { return [m _keys]; } NSArray *NSAllMapTableValues(NSMapTable *m) { return [[m objectEnumerator] allObjects]; }
static NSUInteger h_id(id t, const void *p) { return [(id)p hash]; } static BOOL e_id(id t, const void *a, const void *b) { return [(id)a isEqual:(id)b]; } static void r_id(id t, const void *p) { [(id)p retain]; } static void l_id(id t, void *p) { [(id)p release]; } static NSString *d_id(id t, const void *p) { return [(id)p description]; }
static NSUInteger h_ptr(id t, const void *p) { return (NSUInteger)p; } static BOOL e_ptr(id t, const void *a, const void *b) { return a == b; } static NSUInteger h_int(id t, const void *p) { return *(const unsigned *)p; } static BOOL e_int(id t, const void *a, const void *b) { return *(const int *)a == *(const int *)b; } static void l_mem(id t, void *p) { free(p); }
#define KEYS(n, h, e, r, l, d, no) extern const struct table_calls n; const struct table_calls n = {h, e, r, l, d, no};
#define VALUES(n, r, l, d) extern const struct value_calls n; const struct value_calls n = {r, l, d};
KEYS(NSIntegerMapKeyCallBacks, h_ptr, e_ptr, NULL, NULL, NULL, (void *)NSIntegerMin) KEYS(NSIntMapKeyCallBacks, h_ptr, e_ptr, NULL, NULL, NULL, (void *)(NSInteger)(-2147483647 - 1)) KEYS(NSObjectMapKeyCallBacks, h_id, e_id, r_id, l_id, d_id, NULL) KEYS(NSNonRetainedObjectMapKeyCallBacks, h_id, e_id, NULL, NULL, d_id, NULL)
KEYS(NSNonOwnedPointerMapKeyCallBacks, h_ptr, e_ptr, NULL, NULL, NULL, NULL) KEYS(NSNonOwnedPointerOrNullMapKeyCallBacks, h_ptr, e_ptr, NULL, NULL, NULL, (void *)NSIntegerMax) KEYS(NSOwnedPointerMapKeyCallBacks, h_ptr, e_ptr, NULL, l_mem, NULL, NULL)
VALUES(NSIntegerMapValueCallBacks, NULL, NULL, NULL) VALUES(NSIntMapValueCallBacks, NULL, NULL, NULL) VALUES(NSObjectMapValueCallBacks, r_id, l_id, d_id) VALUES(NSNonRetainedObjectMapValueCallBacks, NULL, NULL, d_id) VALUES(NSNonOwnedPointerMapValueCallBacks, NULL, NULL, NULL) VALUES(NSOwnedPointerMapValueCallBacks, NULL, l_mem, NULL)
KEYS(NSIntegerHashCallBacks, h_ptr, e_ptr, NULL, NULL, NULL, NULL) KEYS(NSIntHashCallBacks, h_ptr, e_ptr, NULL, NULL, NULL, NULL) KEYS(NSObjectHashCallBacks, h_id, e_id, r_id, l_id, d_id, NULL) KEYS(NSNonRetainedObjectHashCallBacks, h_id, e_id, NULL, NULL, d_id, NULL) KEYS(NSNonOwnedPointerHashCallBacks, h_ptr, e_ptr, NULL, NULL, NULL, NULL)
KEYS(NSOwnedPointerHashCallBacks, h_ptr, e_ptr, NULL, l_mem, NULL, NULL) KEYS(NSOwnedObjectIdentityHashCallBacks, h_ptr, e_ptr, r_id, l_id, d_id, NULL) KEYS(NSPointerToStructHashCallBacks, h_int, e_int, NULL, NULL, NULL, NULL)

/* ================================================================ NSNumberFormatter (en_US conventions) */
double floor(double), log10(double), fabs(double), pow(double, double), round(double);
#define isnan __builtin_isnan
#define isinf __builtin_isinf
@implementation NSNumberFormatter { NSUInteger _style, _minFrac, _maxFrac; BOOL _grouping, _groupingSet, _sig; NSString *_gsep, *_dsep; NSUInteger _minInt, _minSig, _maxSig; NSMutableDictionary *_say; NSLocale *_loc; NSString *_code; }
- (instancetype)init { _maxFrac = 3; [self setLocale:nil]; return self; }
- (NSNumberFormatterStyle)numberStyle { return _style; }
- (void)setNumberStyle:(NSNumberFormatterStyle)s { _style = s; if (!_groupingSet) _grouping = s == 1 || s == 2 || s == 3; if (s == 0) _maxFrac = 0; if (s == 3) _maxFrac = 0; if (s == 2) { _minFrac = 2; _maxFrac = 2; } }
- (BOOL)usesGroupingSeparator { return _grouping; }
- (void)setUsesGroupingSeparator:(BOOL)g { _grouping = g; _groupingSet = YES; }
- (NSString *)groupingSeparator { return _gsep; }
- (void)setGroupingSeparator:(NSString *)s { [_gsep release]; _gsep = [s copy]; }
- (NSString *)decimalSeparator { return _dsep; }
- (void)setDecimalSeparator:(NSString *)s { [_dsep release]; _dsep = [s copy]; }
- (NSUInteger)minimumFractionDigits { return _minFrac; }
- (void)setMinimumFractionDigits:(NSUInteger)n { _minFrac = n; if (_maxFrac < n) _maxFrac = n; }
- (NSUInteger)maximumFractionDigits { return _maxFrac; }
- (void)setMaximumFractionDigits:(NSUInteger)n { _maxFrac = n; if (_minFrac > n) _minFrac = n; }
- (NSString *)currencyCode { return _code ?: [self.locale currencyCode] ?: @"USD"; }
- (void)setCurrencyCode:(NSString *)c { c = [c copy]; [_code release]; _code = c; }
- (NSLocale *)locale { return _loc ?: [NSLocale currentLocale]; }
- (void)setLocale:(NSLocale *)l { l = [l copy]; [_loc release]; _loc = l; self.groupingSeparator = [self.locale groupingSeparator]; self.decimalSeparator = [self.locale decimalSeparator]; }
- (void)dealloc { [_gsep release]; [_dsep release]; [_say release]; [_loc release]; [_code release]; [super dealloc]; }
- (NSUInteger)minimumIntegerDigits { return _minInt; } - (void)setMinimumIntegerDigits:(NSUInteger)n { _minInt = n; } - (NSUInteger)maximumIntegerDigits { return 42; } - (void)setMaximumIntegerDigits:(NSUInteger)n {}
- (BOOL)usesSignificantDigits { return _sig; } - (void)setUsesSignificantDigits:(BOOL)f { _sig = f; } - (NSUInteger)minimumSignificantDigits { return _minSig ?: 1; } - (void)setMinimumSignificantDigits:(NSUInteger)n { _minSig = n; _sig = YES; } - (NSUInteger)maximumSignificantDigits { return _maxSig ?: 6; } - (void)setMaximumSignificantDigits:(NSUInteger)n { _maxSig = n; _sig = YES; }
/* the texts around and instead of the digits */
static NSString *const PLAIN[] = {@"nilSymbol", @"", @"notANumberSymbol", @"NaN", @"positiveInfinitySymbol", @"+\u221e", @"negativeInfinitySymbol", @"-\u221e", @"minusSign", @"-", @"plusSign", @"+", @"percentSymbol", @"%", @"perMillSymbol", @"\u2030", @"exponentSymbol", @"E", @"currencySymbol", @"$", @"positivePrefix", @"", @"positiveSuffix", @"", @"negativePrefix", @"-", @"negativeSuffix", @""};
- (NSString *)_say:(NSString *)k { NSString *v = _say[k]; for (size_t i = 0; !v && i < sizeof PLAIN / sizeof *PLAIN; i += 2) if ([k isEqualToString:PLAIN[i]]) v = PLAIN[i + 1]; return v; } - (void)_set:(NSString *)v say:(NSString *)k { if (!_say) _say = [[NSMutableDictionary alloc] init]; if (v) _say[k] = v; else [_say removeObjectForKey:k]; }
#define TEXT(get, set) - (NSString *)get { return [self _say:@#get]; } - (void)set:(NSString *)v { [self _set:v say:@#get]; }
TEXT(nilSymbol, setNilSymbol) TEXT(notANumberSymbol, setNotANumberSymbol) TEXT(positiveInfinitySymbol, setPositiveInfinitySymbol) TEXT(negativeInfinitySymbol, setNegativeInfinitySymbol) TEXT(minusSign, setMinusSign) TEXT(plusSign, setPlusSign) TEXT(percentSymbol, setPercentSymbol) TEXT(perMillSymbol, setPerMillSymbol) TEXT(exponentSymbol, setExponentSymbol)
TEXT(currencySymbol, setCurrencySymbol) TEXT(positivePrefix, setPositivePrefix) TEXT(positiveSuffix, setPositiveSuffix) TEXT(negativePrefix, setNegativePrefix) TEXT(negativeSuffix, setNegativeSuffix)
#undef TEXT
- (NSString *)currencyDecimalSeparator { return _dsep; } - (NSString *)currencyGroupingSeparator { return _gsep; } - (NSUInteger)groupingSize { return 3; } - (BOOL)isLenient { return NO; } - (void)setLenient:(BOOL)f {} - (BOOL)allowsFloats { return YES; } - (void)setAllowsFloats:(BOOL)f {} - (BOOL)generatesDecimalNumbers { return NO; } - (void)setGeneratesDecimalNumbers:(BOOL)f {} - (void)setLocalizesFormat:(BOOL)f {}
- (NSString *)stringFromNumber:(NSNumber *)num {
    if (!num) return _say[@"nilSymbol"];
    double v = [num doubleValue]; if (!v && _say[@"zeroSymbol"]) return _say[@"zeroSymbol"]; if (_style == 3) v *= 100;
    if (_style == 2 && !_say[@"currencySymbol"] && !isnan(v) && !isinf(v)) {   /* where the sign goes and how it is depend on the place */
        char d[400]; snprintf(d, sizeof d, "%.*f", (int)_maxFrac, v); NSMutableString *k = [NSMutableString stringWithFormat:@"currency/%@ .", self.currencyCode];
        for (NSUInteger i = 0; i < _maxFrac; i++) [k appendString:i < _minFrac ? @"0" : @"#"]; if (!_grouping) [k appendString:@" group-off"]; if (!_maxFrac) [k appendString:@"/w"]; return _scion_number([NSString stringWithUTF8String:d], k, self.locale);
    }
    if (isnan(v)) return [self notANumberSymbol]; if (isinf(v)) return v > 0 ? [self positiveInfinitySymbol] : [self negativeInfinitySymbol];
    int frac = (int)_maxFrac, least = (int)_minFrac; if (_sig) { int lead = v ? (int)floor(log10(fabs(v))) + 1 : 1; double u = pow(10, lead - (int)[self maximumSignificantDigits]); if (u > 1) v = round(v / u) * u; frac = MAX(0, (int)[self maximumSignificantDigits] - lead); least = MAX(0, (int)[self minimumSignificantDigits] - lead); }
    char buf[400], *b = buf; snprintf(buf, sizeof buf, "%0*.*f", (int)_minInt + (frac ? frac + 1 : 0), frac, v < 0 ? -v : v);
    char *dot = strchr(buf, '.');
    size_t ilen = dot ? (size_t)(dot - buf) : strlen(buf);
    NSMutableString *s = [NSMutableString string];
    BOOL minus = v < 0 && strspn(b, "0.") != strlen(b); [s appendString:minus ? _say[@"negativePrefix"] ?: [self minusSign] : [self positivePrefix]];
    if (_style == 2) [s appendString:[self currencySymbol]];
    for (size_t i = 0; i < ilen; i++) {
        [s appendFormat:@"%c", buf[i]];
        if (_grouping && (ilen - i - 1) % 3 == 0 && i + 1 < ilen) [s appendString:_gsep];
    }
    if (dot) {
        size_t f = strlen(dot + 1);
        while (f > (size_t)least && dot[f] == '0') f--;
        if (f) { [s appendString:_dsep]; for (size_t i = 1; i <= f; i++) [s appendFormat:@"%c", dot[i]]; }
    }
    if (_style == 3) [s appendString:[self percentSymbol]];
    [s appendString:minus ? [self negativeSuffix] : [self positiveSuffix]];
    return s;
}
/* "#,##0.00 kg": the texts around the digits, how many there are at least and at most, and groups of them. The digits of a
 * negative format are those of the positive one. ponytail: no quotes, exponents or padding in a pattern */
- (NSRange)_digits:(NSString *)p {
    NSCharacterSet *d = [NSCharacterSet characterSetWithCharactersInString:@"#0,."]; NSRange a = [p rangeOfCharacterFromSet:d], b = [p rangeOfCharacterFromSet:d options:NSBackwardsSearch]; return a.length ? NSUnionRange(a, b) : NSMakeRange([p length], 0);
}
- (void)setPositiveFormat:(NSString *)p {
    [self _set:p say:@"positiveFormat"]; if (![p length]) return; NSRange r = [self _digits:p]; NSString *d = [p substringWithRange:r]; NSUInteger dot = [d rangeOfString:@"."].location; NSString *i = dot == NSNotFound ? d : [d substringToIndex:dot], *f = dot == NSNotFound ? @"" : [d substringFromIndex:dot + 1];
    self.positivePrefix = [p substringToIndex:r.location]; self.positiveSuffix = [p substringFromIndex:NSMaxRange(r)]; self.usesGroupingSeparator = [i rangeOfString:@","].length > 0; _minInt = [[i componentsSeparatedByString:@"0"] count] - 1; _maxFrac = [f length]; _minFrac = [[f componentsSeparatedByString:@"0"] count] - 1;
    if (!_say[@"negativeFormat"]) { self.negativePrefix = [self.minusSign stringByAppendingString:self.positivePrefix]; self.negativeSuffix = self.positiveSuffix; }
}
- (NSString *)positiveFormat { return [self _say:@"positiveFormat"] ?: @"#"; }
- (void)setNegativeFormat:(NSString *)p { [self _set:p say:@"negativeFormat"]; if (!p) return; NSRange r = [self _digits:p]; self.negativePrefix = [p substringToIndex:r.location]; self.negativeSuffix = [p substringFromIndex:NSMaxRange(r)]; }
- (NSString *)negativeFormat { return [self _say:@"negativeFormat"] ?: [@"-" stringByAppendingString:self.positiveFormat]; }
- (void)setFormat:(NSString *)f {   /* positive; negative, or positive; zero; negative */
    NSArray *a = [f componentsSeparatedByString:@";"]; if ([a count] > 1) self.negativeFormat = [a lastObject]; self.positiveFormat = a[0]; if ([a count] > 2) [self _set:a[1] say:@"zeroSymbol"];
}
- (NSString *)format { return [NSString stringWithFormat:@"%@;%@", self.positiveFormat, self.negativeFormat]; }
- (NSNumber *)numberFromString:(NSString *)str {
    NSString *t = [[str stringByReplacingOccurrencesOfString:_gsep withString:@""] stringByReplacingOccurrencesOfString:_dsep withString:@"."];
    t = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([t hasPrefix:@"$"]) t = [t substringFromIndex:1];
    BOOL pct = [t hasSuffix:@"%"]; if (pct) t = [t substringToIndex:[t length] - 1];
    const char *c = [t UTF8String]; char *end; double v = strtod(c, &end);
    if (end == c || *end) return nil;
    if (pct) v /= 100;
    return v == (double)(long long)v && !strchr(c, '.') ? [NSNumber numberWithLongLong:(long long)v] : [NSNumber numberWithDouble:v];
}
+ (NSString *)localizedStringFromNumber:(NSNumber *)n numberStyle:(NSNumberFormatterStyle)s { NSNumberFormatter *f = [[[NSNumberFormatter alloc] init] autorelease]; [f setNumberStyle:s]; return [f stringFromNumber:n]; }
- (NSString *)stringForObjectValue:(id)o { return [o isKindOfClass:[NSNumber class]] ? [self stringFromNumber:o] : nil; }
- (BOOL)getObjectValue:(id *)obj forString:(NSString *)s errorDescription:(NSString **)e {   /* nothing typed: no value */
    id v = [s length] ? [self numberFromString:s] : nil;
    if (obj) *obj = v;
    if (v || ![s length]) return YES;
    if (e) *e = @"Formatting error.";
    return NO;
}
@end

void mw_runloop_setup(void) { [NSRunLoop _mwSetup]; [NSOperationQueue _mwSetup]; }
