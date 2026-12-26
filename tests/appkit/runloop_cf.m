/* CoreFoundation's run loop as winit and others drive it: a source signalled from another thread, a timer, observers; and ivars added to a class made at run time */
#import <Foundation/Foundation.h>
#include <pthread.h>
#include <objc/runtime.h>
typedef struct { CFIndex version; void *info; void *r[5], *schedule, *cancel; void (*perform)(void *); } Source; typedef struct { CFIndex version; void *info; void *r[3]; } Info;
void *CFRunLoopSourceCreate(void *, long, Source *); void CFRunLoopAddSource(CFRunLoopRef, void *, CFStringRef); void CFRunLoopSourceSignal(void *); void CFRunLoopSourceInvalidate(void *); Boolean CFRunLoopContainsSource(CFRunLoopRef, void *, CFStringRef);
void *CFRunLoopTimerCreate(void *, double, double, unsigned long, long, void (*)(void *, void *), Info *); void CFRunLoopAddTimer(CFRunLoopRef, void *, CFStringRef); void CFRunLoopTimerSetNextFireDate(void *, double);
void *CFRunLoopObserverCreate(void *, unsigned long, Boolean, long, void (*)(void *, unsigned long, void *), Info *); void CFRunLoopAddObserver(CFRunLoopRef, void *, CFStringRef);
CFNumberRef CFNumberCreate(void *, CFIndex, const void *); Boolean CFNumberGetValue(CFNumberRef, CFIndex, void *); CFIndex CFStringGetBytes(CFStringRef, CFRange, CFStringEncoding, UInt8, Boolean, UInt8 *, CFIndex, CFIndex *);
static int fails, performed, fired; static unsigned long seen; static void *source;
#define CHECK(c, what) do { if (!(c)) { printf("FAIL %s\n", what); fails++; } } while (0)
static void perform(void *i) { performed += *(int *)i; if (fired) CFRunLoopStop(CFRunLoopGetMain()); }
static void fire(void *t, void *i) { fired += *(int *)i; CFRunLoopSourceSignal(source); }
static void observe(void *o, unsigned long act, void *i) { seen |= act; }
static void *other(void *a) { usleep(50000); CFRunLoopSourceSignal(source); CFRunLoopWakeUp(CFRunLoopGetMain()); return 0; }
int main(void) {
    @autoreleasepool {
        int one = 1; Source c = {0, &one}; c.perform = perform; source = CFRunLoopSourceCreate(0, 0, &c); CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        Info i = {0, &one}; CFRunLoopAddObserver(CFRunLoopGetMain(), CFRunLoopObserverCreate(0, ~0ul, 1, 0, observe, &i), kCFRunLoopCommonModes);
        void *t = CFRunLoopTimerCreate(0, CFAbsoluteTimeGetCurrent() + 1e6, 1e6, 0, 0, fire, &i); CFRunLoopAddTimer(CFRunLoopGetMain(), t, kCFRunLoopCommonModes);
        CFRunLoopTimerSetNextFireDate(t, CFAbsoluteTimeGetCurrent() + 0.2); pthread_t p; pthread_create(&p, 0, other, 0); CFRunLoopRun();
        CHECK(performed == 2 && fired == 1, "a source from another thread, a timer moved, the source again"); CHECK((seen & 0x60) == 0x60, "observers before and after waiting");
        CFRunLoopSourceInvalidate(source); CHECK(!CFRunLoopContainsSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes), "an invalid source leaves");
        Class k = objc_allocateClassPair([NSObject class], "Made", 0); CHECK(class_addIvar(k, "a", 1, 0, "c") && class_addIvar(k, "b", 8, 3, "@") && !class_addIvar(k, "b", 8, 3, "@"), "ivars are added once"); objc_registerClassPair(k);
        Ivar b = class_getInstanceVariable(k, "b"); id o = [k new]; CHECK(b && ivar_getOffset(b) == 16 && !strcmp(ivar_getTypeEncoding(b), "@") && class_getInstanceSize(k) == 24, "where they are"); object_setIvar(o, b, @"x"); CHECK([object_getIvar(o, b) isEqual:@"x"], "and hold");
        double d = 2.5; int n = 0; CFNumberRef x = CFNumberCreate(0, 13, &d); CHECK(!CFNumberGetValue(x, 9, &n) && n == 2, "a number that does not fit says so");
        UInt8 u[4]; CFIndex used = 0; CHECK(CFStringGetBytes(CFSTR("añ😀"), CFRangeMake(0, 4), kCFStringEncodingUTF8, 0, 0, u, 4, &used) == 2 && used == 3, "whole characters only");
        printf(fails ? "CF RUN LOOP FAIL (%d)\n" : "CF RUN LOOP OK\n", fails);
    }
    return fails != 0;
}
