/* What menu bar apps ask of the Mac around them (session.m): no permission, nothing stored, and the classes that go with it. */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <pwd.h>
#include <unistd.h>
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); return 1; } } while (0)
unsigned char AXIsProcessTrusted(void); int AXUIElementCopyAttributeValue(CFTypeRef, CFStringRef, CFTypeRef *); CFTypeRef AXUIElementCreateApplication(int);
CFTypeRef CGEventTapCreate(int, int, int, uint64_t, void *, void *);
int SecItemAdd(CFDictionaryRef, CFTypeRef *), SecItemCopyMatching(CFDictionaryRef, CFTypeRef *);
int SecStaticCodeCreateWithPath(CFURLRef, uint32_t, CFTypeRef *), SecStaticCodeCheckValidityWithErrors(CFTypeRef, uint32_t, CFTypeRef, void *);
int proc_name(int, void *, uint32_t);
@interface NSObject (Session)
- (NSUInteger)countForObject:(id)o; - (void)setAllowedUnits:(NSUInteger)u; - (void)setUnitsStyle:(NSInteger)s; - (NSString *)stringFromTimeInterval:(double)t;
- (void)setSelectedTabViewItemIndex:(NSInteger)i; - (void)setCountLimit:(NSUInteger)n; - (void)setDefaultItemIdentifiers:(id)a; - (id)defaultItemIdentifiers;
+ (NSString *)localizedUserNotificationStringForKey:(NSString *)k arguments:(NSArray *)a;
@end
int main(void) { @autoreleasepool {
    CFTypeRef v = (CFTypeRef)1;
    CHECK(!AXIsProcessTrusted() && AXUIElementCopyAttributeValue(AXUIElementCreateApplication(1), CFSTR("AXWindows"), &v) == -25211 && !v);
    CHECK(!CGEventTapCreate(0, 0, 0, ~0ull, 0, 0));
    CHECK(SecItemAdd((__bridge CFDictionaryRef)@{}, 0) != 0);          /* a password is not kept, and it says so */
    CHECK(SecItemCopyMatching((__bridge CFDictionaryRef)@{}, &v) == -25300);
    CHECK(SecStaticCodeCreateWithPath((__bridge CFURLRef)[NSURL fileURLWithPath:@"/"], 0, &v) == -67062 && !v);
    CHECK(SecStaticCodeCheckValidityWithErrors(0, 0, 0, 0) != 0);      /* never "valid" */
    struct passwd *p = getpwuid(getuid()); CHECK(p && p->pw_uid == getuid() && p->pw_name[0] && getpwnam(p->pw_name) && !getpwuid(12345));
    CHECK(!strcmp(user_from_uid(0, 0), "root") && !strcmp(user_from_uid(77, 0), "77") && !user_from_uid(77, 1));
    char name[64]; CHECK(proc_name(getpid(), name, sizeof name) > 0 && !strncmp(name, "session", 7));

    id c = [NSClassFromString(@"NSCache") new]; [c setObject:@1 forKey:@"a"]; CHECK([[c objectForKey:@"a"] isEqual:@1]);
    [c setCountLimit:2]; for (int i = 0; i < 9; i++) [c setObject:@(i) forKey:@(i)];
    CHECK([[c objectForKey:@8] isEqual:@8] && ![c objectForKey:@"a"]);
    NSMutableSet *s = [NSClassFromString(@"NSCountedSet") new]; [s addObject:@"x"]; [s addObject:@"x"]; [s addObject:@"y"];
    CHECK(s.count == 2 && [s countForObject:@"x"] == 2 && [s countForObject:@"z"] == 0); [s removeObject:@"x"]; CHECK([s containsObject:@"x"]); [s removeObject:@"x"]; CHECK(![s containsObject:@"x"]);
    int n = 0; for (id o in s) n += [o isEqual:@"y"]; CHECK(n == 1);
    id f = [NSClassFromString(@"NSDateComponentsFormatter") new];
    CHECK([[f stringFromTimeInterval:3661] isEqual:@"1:01:01"]);
    [f setUnitsStyle:3]; CHECK([[f stringFromTimeInterval:3660] isEqual:@"1 hour, 1 minute"]);
    [f setAllowedUnits:NSCalendarUnitMinute]; CHECK([[f stringFromTimeInterval:7200] isEqual:@"120 minutes"]);
    [f setUnitsStyle:1]; CHECK([[f stringFromTimeInterval:0] isEqual:@"0m"]);
    id t = [NSClassFromString(@"NSTouchBar") new]; [t setDefaultItemIdentifiers:nil]; CHECK(![t defaultItemIdentifiers]);
    NSArray *names = @[@1, @"two"];
    CHECK([[NSString localizedUserNotificationStringForKey:@"%@ of %@" arguments:names] isEqual:@"1 of two"]);

    /* the tabs of a settings window */
    NSViewController *tc = [NSClassFromString(@"NSTabViewController") new];
    for (int i = 0; i < 2; i++) {
        NSViewController *vc = [NSViewController new]; vc.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300 + 100 * i, 200)];
        NSTabViewItem *it = [NSTabViewItem tabViewItemWithViewController:vc]; it.label = i ? @"Two" : @"One"; [(id)tc addTabViewItem:it];
    }
    CHECK(tc.view.frame.size.width == 300 && tc.view.subviews.count == 2);
    [(id)tc setSelectedTabViewItemIndex:1]; CHECK(tc.view.frame.size.width == 400);
    printf("SESSION OK\n"); return 0;
} }
