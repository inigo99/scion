/* dates.m: dates written, read and named in the language of a locale and in other calendars (NSDateFormatter, NSCalendar) -> DATES OK */
#import <Foundation/Foundation.h>
static int bad;
static void eq(NSString *what, NSString *got, NSString *want) { if (![got isEqualToString:want]) { bad++; printf("%s: \"%s\", not \"%s\"\n", what.UTF8String, got.UTF8String, want.UTF8String); } }
static NSDateFormatter *fmt(NSString *loc, NSString *pattern) {
    NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:loc]; f.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
    if (pattern) f.dateFormat = pattern;
    return f;
}
int main(int argc, char **argv) { @autoreleasepool {
    if (argc > 1) { printf("%s %s %s\n", [NSLocale currentLocale].localeIdentifier.UTF8String, [[NSLocale preferredLanguages][0] UTF8String], [[NSDateFormatter new].monthSymbols[0] UTF8String]); return 0; }
    NSDate *d = [NSDate dateWithTimeIntervalSince1970:1798376400];   /* 2026-12-27 13:00 in Madrid, a Sunday */
    eq(@"en", [fmt(@"en_US", @"EEEE, MMMM d, y HH:mm") stringFromDate:d], @"Sunday, December 27, 2026 14:00");
    eq(@"es", [fmt(@"es_ES", @"EEEE, d 'de' MMMM 'de' y HH:mm") stringFromDate:d], @"domingo, 27 de diciembre de 2026 14:00");
    eq(@"fr", [fmt(@"fr_FR", @"EEE d MMM") stringFromDate:d], @"dim. 27 déc.");
    eq(@"ja", [fmt(@"ja_JP", @"M月d日(E)") stringFromDate:d], @"12月27日(日)");
    NSDateFormatter *f = fmt(@"es_ES", nil); f.dateStyle = NSDateFormatterLongStyle; f.timeStyle = NSDateFormatterShortStyle;
    eq(@"style", [f stringFromDate:d], @"27 de diciembre de 2026 a las 14:00");
    f.timeStyle = NSDateFormatterNoStyle; eq(@"date only", [f stringFromDate:d], @"27 de diciembre de 2026"); eq(@"its pattern", f.dateFormat, @"d 'de' MMMM 'de' y");
    eq(@"month name", f.monthSymbols[0], @"enero"); eq(@"weekday name", f.shortWeekdaySymbols[1], @"lun"); eq(@"weekdays", [f.weekdaySymbols componentsJoinedByString:@" "], @"domingo lunes martes miércoles jueves viernes sábado");
    eq(@"template", [NSDateFormatter dateFormatFromTemplate:@"MMMd" options:0 locale:[NSLocale localeWithLocaleIdentifier:@"es_ES"]], @"d MMM");
    eq(@"template de", [NSDateFormatter dateFormatFromTemplate:@"yMMMM" options:0 locale:[NSLocale localeWithLocaleIdentifier:@"de_DE"]], @"MMMM y");
    NSDate *b = [fmt(@"es_ES", @"d MMMM y HH:mm") dateFromString:@"3 enero 2027 09:30"];
    eq(@"read", [fmt(@"en_US", @"y-MM-dd HH:mm") stringFromDate:b], @"2027-01-03 09:30");
    if ([fmt(@"es_ES", @"d MMMM y") dateFromString:@"3 january 2027"]) { bad++; puts("an English month was read as a Spanish one"); }
    f = fmt(@"en_US", @"MMMM d, y"); f.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierHebrew]; eq(@"hebrew", [f stringFromDate:d], @"Tevet 17, 5787");
    f = fmt(@"zh_CN", @"MMMd"); f.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese]; eq(@"chinese", [f stringFromDate:d], @"十一月19");
    f = fmt(@"en_US_POSIX", @"y-MM-dd'T'HH:mm:ssZZZZZ"); eq(@"posix", [f stringFromDate:d], @"2026-12-27T14:00:00+01:00");
    NSCalendar *c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; c.locale = [NSLocale localeWithLocaleIdentifier:@"es_ES"];
    if (c.firstWeekday != 2) { bad++; printf("the first weekday in Spain: %lu\n", (unsigned long)c.firstWeekday); } eq(@"calendar", c.monthSymbols[11], @"diciembre");
    NSTimeInterval t = [NSDate timeIntervalSinceReferenceDate]; f = fmt(@"es_ES", @"d MMM y"); for (int i = 0; i < 20000; i++) @autoreleasepool { [f stringFromDate:d]; }
    t = [NSDate timeIntervalSinceReferenceDate] - t; if (t > 2) { bad++; printf("20000 dates took %.1f s\n", t); }
    puts(bad ? "DATES FAIL" : "DATES OK");
} return bad != 0; }
