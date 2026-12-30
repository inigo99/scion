// Local time: zones by name with their summer time, TZ, mktime around a change, NSTimeZone and dates written in one. Prints "TIMEZONE OK".
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
static int is(time_t t, const char *want) { struct tm m; char b[64]; localtime_r(&t, &m); strftime(b, sizeof b, "%Y-%m-%d %H:%M %z %Z", &m); if (strcmp(b, want)) printf("  %s, not %s\n", b, want); return !strcmp(b, want); }
static time_t mk(int y, int mo, int d, int h, int mi, int dst) { struct tm m = {0}; m.tm_year = y - 1900; m.tm_mon = mo - 1; m.tm_mday = d; m.tm_hour = h; m.tm_min = mi; m.tm_isdst = dst; return mktime(&m); }
int main(int argc, char **argv) {
    @autoreleasepool {
        struct tm m; time_t now = time(0); localtime_r(&now, &m);
        if (argc > 1) { printf("%ld %s %s\n", m.tm_gmtoff, m.tm_zone, NSTimeZone.systemTimeZone.name.UTF8String); return 0; }   /* the machine's: for the eye */
        OK(NSTimeZone.systemTimeZone.secondsFromGMT == m.tm_gmtoff);
        const time_t winter = 1767225600, summer = 1782864000;   /* 2026-01-01 and 2026-07-01, 00:00 UTC */
        setenv("TZ", "Europe/Madrid", 1); tzset(); OK(is(winter, "2026-01-01 01:00 +0100 CET") && is(summer, "2026-07-01 02:00 +0200 CEST")); OK(timezone == -3600 && daylight && !strcmp(tzname[0], "CET") && !strcmp(tzname[1], "CEST"));
        OK(is(1774745999, "2026-03-29 01:59 +0100 CET") && is(1774746000, "2026-03-29 03:00 +0200 CEST"));
        OK(mk(2026, 1, 1, 1, 0, -1) == winter && mk(2026, 7, 1, 2, 0, -1) == summer); OK(mk(2026, 3, 29, 2, 30, -1) == 1774747800);   /* 2:30 does not come that night */
        OK(mk(2026, 10, 25, 2, 30, 1) == 1792888200 && mk(2026, 10, 25, 2, 30, 0) == 1792891800);   /* and this one comes twice */
        setenv("TZ", "America/New_York", 1); tzset(); OK(is(winter, "2025-12-31 19:00 -0500 EST") && is(summer, "2026-06-30 20:00 -0400 EDT"));
        setenv("TZ", "Asia/Kolkata", 1); tzset(); OK(is(winter, "2026-01-01 05:30 +0530 IST") || is(winter, "2026-01-01 05:30 +0530 GMT+5:30")); OK(!daylight);
        setenv("TZ", "CST-8", 1); tzset(); OK(is(winter, "2026-01-01 08:00 +0800 CST")); setenv("TZ", "", 1); tzset(); OK(is(winter, "2026-01-01 00:00 +0000 UTC")); setenv("TZ", "Not/AZone", 1); tzset(); OK(is(winter, "2026-01-01 00:00 +0000 UTC"));
        NSTimeZone *z = [NSTimeZone timeZoneWithName:@"Europe/Madrid"]; NSDate *w = [NSDate dateWithTimeIntervalSince1970:winter], *s = [NSDate dateWithTimeIntervalSince1970:summer];
        OK([z secondsFromGMTForDate:w] == 3600 && [z secondsFromGMTForDate:s] == 7200 && ![z isDaylightSavingTimeForDate:w] && [z isDaylightSavingTimeForDate:s] && [z daylightSavingTimeOffsetForDate:s] == 3600);
        OK([[z nextDaylightSavingTimeTransitionAfterDate:w] timeIntervalSince1970] == 1774746000); OK(![NSTimeZone timeZoneWithName:@"Not/AZone"] && NSTimeZone.knownTimeZoneNames.count > 300 && [NSTimeZone.knownTimeZoneNames containsObject:@"Europe/Madrid"]);
        NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd HH:mm ZZZ"; f.timeZone = z; OK([[f stringFromDate:s] isEqual:@"2026-07-01 02:00 +0200"] && [[f dateFromString:@"2026-07-01 02:00 +0200"] isEqual:s]);
        NSCalendar *c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; c.timeZone = z; NSDateComponents *k = [NSDateComponents new]; k.year = 2026; k.month = 3; k.day = 28; k.hour = 12; NSDate *d = [c dateFromComponents:k];
        OK([[c dateByAddingUnit:NSCalendarUnitDay value:1 toDate:d options:0] timeIntervalSinceDate:d] == 23 * 3600);   /* noon to noon, the night an hour is lost */
        puts(bad ? "TIMEZONE: FAILED" : "TIMEZONE OK"); return bad != 0;
    }
}
