// Odds and ends: a run loop source over a descriptor, preferences in bulk, wide strings, a stream in memory, a line as an area, the constants
// programs compare with. Prints "PIECES OK".
#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <wchar.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
typedef struct { CFIndex v; void *info; void *a, *b, *c; } ctx;
extern void *CFFileDescriptorCreate(CFAllocatorRef, int, Boolean, void (*)(void *, CFOptionFlags, void *), const ctx *), *CFFileDescriptorCreateRunLoopSource(CFAllocatorRef, void *, CFIndex);
extern void CFFileDescriptorEnableCallBacks(void *, CFOptionFlags), CFFileDescriptorInvalidate(void *), CFRunLoopAddSource(CFRunLoopRef, void *, CFTypeRef);
extern NSRange NSRangeFromString(NSString *); extern CFTypeRef kCFNull; extern FILE *open_memstream(char **, size_t *); extern char *strnstr(const char *, const char *, size_t); extern NSString *const NSFileBusy; extern void *const _xpc_error_connection_invalid;
extern CFArrayRef CFPreferencesCopyKeyList(CFStringRef, CFStringRef, CFStringRef); extern void CFPreferencesSetMultiple(CFDictionaryRef, CFArrayRef, CFStringRef, CFStringRef, CFStringRef); extern CFDictionaryRef CFPreferencesCopyMultiple(CFArrayRef, CFStringRef, CFStringRef, CFStringRef);
static int calls, fds[2];
static void readable(void *f, CFOptionFlags t, void *info) { char b[8]; calls++; OK(t == 1 && info == &calls && read(fds[0], b, 8) > 0); if (calls < 2) CFFileDescriptorEnableCallBacks(f, 1); CFRunLoopStop(CFRunLoopGetCurrent()); }
int main(void) {
    @autoreleasepool {
        OK(!pipe(fds)); ctx c = {0, &calls, 0, 0, 0}; void *f = CFFileDescriptorCreate(NULL, fds[0], true, readable, &c), *s = CFFileDescriptorCreateRunLoopSource(NULL, f, 0); CFRunLoopAddSource(CFRunLoopGetCurrent(), s, kCFRunLoopCommonModes); CFFileDescriptorEnableCallBacks(f, 1);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, .1, true); OK(calls == 0); write(fds[1], "a", 1); CFRunLoopRunInMode(kCFRunLoopDefaultMode, 2, true); OK(calls == 1); write(fds[1], "b", 1); CFRunLoopRunInMode(kCFRunLoopDefaultMode, 2, true); OK(calls == 2);
        write(fds[1], "c", 1); CFRunLoopRunInMode(kCFRunLoopDefaultMode, .2, true); OK(calls == 2); CFFileDescriptorInvalidate(f); OK(read(fds[0], &c, 1) < 0);   // one notice for each time it is asked for; closed with it
        CFStringRef app = CFSTR("com.scion.tests.pieces"); CFPreferencesSetMultiple((__bridge CFDictionaryRef)@{@"one": @1, @"two": @2}, NULL, app, NULL, NULL); NSDictionary *d = CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)@[@"one", @"three"], app, NULL, NULL)); OK([d isEqual:@{@"one": @1}]);
        CFPreferencesSetMultiple(NULL, (__bridge CFArrayRef)@[@"one", @"two"], app, NULL, NULL); d = CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)@[@"one"], app, NULL, NULL)); OK(d.count == 0);
        OK(NSEqualRanges(NSRangeFromString(@"{12, 7}"), NSMakeRange(12, 7)) && NSEqualRanges(NSRangeFromString(@"x"), NSMakeRange(0, 0)) && kCFNull == (__bridge CFTypeRef)NSNull.null && NSFileBusy.length && (uintptr_t)&_xpc_error_connection_invalid > 1);
        struct ifaddrs *all; int link = 0, v4 = 0; OK(!getifaddrs(&all)); for (struct ifaddrs *i = all; i; i = i->ifa_next) if (!strcmp(i->ifa_name, "lo0")) { if (i->ifa_addr->sa_family == 18) link++; else if (i->ifa_addr->sa_family == AF_INET) v4 += ((struct sockaddr_in *)i->ifa_addr)->sin_addr.s_addr == 0x0100007f; } freeifaddrs(all); OK(link == 1 && v4 == 1 && if_nametoindex("lo0") > 0);   // AF_LINK
        wchar_t w[32]; wcscpy(w, L"uno dos"); wcscat(w, L" tres"); wchar_t *st; OK(wcsstr(w, L"dos") == w + 4 && wcsrchr(w, L's') == w + 11 && !wcsncmp(w, L"unx", 2) && wcspbrk(w, L"sd") == w + 4 && !wcscmp(wcstok(w, L" ", &st), L"uno") && !wcscmp(wcstok(NULL, L" ", &st), L"dos"));
        char *p; size_t n; FILE *m = open_memstream(&p, &n); fprintf(m, "%d-%s", 42, "x"); fflush(m); OK(n == 4 && !strcmp(p, "42-x")); for (int i = 0; i < 100; i++) fputs("0123456789", m); fclose(m); OK(n == 1004 && strlen(p) == n && strnstr(p, "x0", 5) == p + 3 && !strnstr(p, "x0", 4)); free(p);
        CGMutablePathRef line = CGPathCreateMutable(); CGPathMoveToPoint(line, NULL, 10, 10); CGPathAddLineToPoint(line, NULL, 50, 10); CGPathRef area = CGPathCreateCopyByStrokingPath(line, NULL, 4, kCGLineCapSquare, kCGLineJoinMiter, 10); CGRect b = CGPathGetBoundingBox(area); OK(fabs(b.origin.x - 8) < .01 && fabs(b.origin.y - 8) < .01 && fabs(b.size.width - 44) < .01 && fabs(b.size.height - 4) < .01 && CGPathContainsPoint(area, NULL, CGPointMake(30, 11), false) && !CGPathContainsPoint(area, NULL, CGPointMake(30, 13), false));
        CGFloat on[] = {10, 5}; area = CGPathCreateCopyByStrokingPath(CGPathCreateCopyByDashingPath(line, NULL, 0, on, 2), NULL, 2, kCGLineCapButt, kCGLineJoinMiter, 10); OK(CGPathContainsPoint(area, NULL, CGPointMake(15, 10), false) && !CGPathContainsPoint(area, NULL, CGPointMake(22, 10), false) && CGPathContainsPoint(area, NULL, CGPointMake(27, 10), false));
        NSImageRep *r = [[NSCustomImageRep alloc] initWithSize:NSMakeSize(4, 4) flipped:NO drawingHandler:^BOOL(NSRect q) { [NSColor.redColor set]; NSRectFill(q); return YES; }]; NSImage *i = [[NSImage alloc] initWithSize:NSMakeSize(8, 8)]; [i addRepresentation:r]; OK([[NSBitmapImageRep imageRepWithData:i.TIFFRepresentation] colorAtX:6 y:6].redComponent > .9);
    }
    printf(bad ? "PIECES FAILED %d\n" : "PIECES OK\n", bad); return bad;
}
