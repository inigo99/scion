/* icucal.m — the calendars that are not Gregorian (Chinese, Hebrew, Islamic, Japanese…), with ICU. ICU counts in GMT here: the time
 * zone's offset is added before and taken away after, as calendar.m does.
 * ponytail: NSDateFormatter still writes Gregorian dates, and the names of months and eras are the Gregorian ones. */
#include "internal.h"
void *dlopen(const char *, int); void *dlsym(void *, const char *); double floor(double);
#define ICU(ret, name, ...) static ret (*name)(__VA_ARGS__); if (!name) name = (ret (*)(__VA_ARGS__))dlsym(dlopen("/usr/lib/libicucore.A.dylib", 1), #name)
#define REF1970 978307200.0
#define U(x) NSCalendarUnit##x
enum { ERA, YEAR, MONTH, WEEK_OF_YEAR, WEEK_OF_MONTH, DATE, DAY_OF_YEAR, DAY_OF_WEEK, DAY_OF_WEEK_IN_MONTH, HOUR_OF_DAY = 11, MINUTE, SECOND, YEAR_WOY = 17, IS_LEAP_MONTH = 22 };   /* UCalendarDateFields */
static int get(void *c, int f) { ICU(int, ucal_get, void *, int, int *); int e = 0; return ucal_get(c, f, &e); }
static void set(void *c, int f, long v) { ICU(void, ucal_set, void *, int, int); ucal_set(c, f, (int)v); }
static void add(void *c, int f, long v) { ICU(void, ucal_add, void *, int, int, int *); int e = 0; if (v) ucal_add(c, f, (int)v, &e); }
static double millis(void *c) { ICU(double, ucal_getMillis, void *, int *); int e = 0; return ucal_getMillis(c, &e); }
static void set_millis(void *c, double m) { ICU(void, ucal_setMillis, void *, double, int *); int e = 0; ucal_setMillis(c, m, &e); }
static long last(void *c, int f) { ICU(int, ucal_getLimit, void *, int, int, int *); int e = 0; return ucal_getLimit(c, f, 5 /* UCAL_ACTUAL_MAXIMUM */, &e); }

@interface NSCalendar (MWFields) - (NSDateComponents *)_components:(NSCalendarUnit)u fromDate:(NSDate *)date timeZone:(NSTimeZone *)tz; @end
@interface MWICUCalendar : NSCalendar { NSString *_kind; void *_c; } @end
NSCalendar *mw_icu_calendar(NSString *kind) {
    if (![@[@"buddhist", @"chinese", @"coptic", @"ethiopic", @"ethiopic-amete-alem", @"hebrew", @"indian", @"islamic", @"islamic-civil", @"islamic-tbla", @"islamic-umalqura",
            @"japanese", @"persian", @"roc", @"dangi"] containsObject:kind]) return nil;
    return [[MWICUCalendar alloc] initWithCalendarIdentifier:kind];
}
@implementation MWICUCalendar
- (id)initWithCalendarIdentifier:(NSCalendarIdentifier)kind {
    if (!(self = [super initWithCalendarIdentifier:NSCalendarIdentifierGregorian])) return nil;
    ICU(void *, ucal_open, const unichar *, int, const char *, int, int *);
    static const unichar gmt[] = {'G', 'M', 'T'}; int e = 0;
    if (ucal_open) _c = ucal_open(gmt, 3, [[@"en@calendar=" stringByAppendingString:kind] UTF8String], 0, &e);
    if (!_c || e > 0) { [self release]; return nil; }
    _kind = [kind copy];
    return self;
}
- (void)dealloc { ICU(void, ucal_close, void *); if (_c) ucal_close(_c); [_kind release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z {
    NSCalendar *c = [[MWICUCalendar alloc] initWithCalendarIdentifier:_kind]; [c setTimeZone:[self timeZone]]; [c setLocale:[self locale]];
    [c setFirstWeekday:[self firstWeekday]]; [c setMinimumDaysInFirstWeek:[self minimumDaysInFirstWeek]]; return c;
}
- (NSCalendarIdentifier)calendarIdentifier { return _kind; }
/* the calendar at a date, in a time zone (within @synchronized(self)) */
- (void)_go:(NSDate *)d zone:(NSTimeZone *)tz {
    ICU(void, ucal_setAttribute, void *, int, int);
    ucal_setAttribute(_c, 1, (int)[self firstWeekday]); ucal_setAttribute(_c, 2, (int)[self minimumDaysInFirstWeek]);
    set_millis(_c, floor([d timeIntervalSinceReferenceDate] + REF1970 + (double)[tz secondsFromGMTForDate:d]) * 1000);
}
- (NSDate *)_date:(double)ms zone:(NSTimeZone *)tz {
    double t = ms / 1000 - REF1970;
    return [NSDate dateWithTimeIntervalSinceReferenceDate:t - (double)[tz secondsFromGMTForDate:[NSDate dateWithTimeIntervalSinceReferenceDate:t]]];
}
- (NSDateComponents *)_components:(NSCalendarUnit)u fromDate:(NSDate *)date timeZone:(NSTimeZone *)tz {
    NSCalendarUnit ours = U(Era) | U(Year) | U(Month) | U(Day) | U(WeekdayOrdinal) | U(Quarter) | U(WeekOfMonth) | U(WeekOfYear) | U(YearForWeekOfYear);
    NSDateComponents *c = [super _components:u & ~ours fromDate:date timeZone:tz];
    @synchronized(self) {
        [self _go:date zone:tz];
        if (u & U(Era)) [c setEra:get(_c, ERA)]; if (u & U(Year)) [c setYear:get(_c, YEAR)]; if (u & U(Day)) [c setDay:get(_c, DATE)];
        if (u & U(Month)) { [c setMonth:get(_c, MONTH) + 1]; [c setLeapMonth:get(_c, IS_LEAP_MONTH) != 0]; }
        if (u & U(WeekdayOrdinal)) [c setWeekdayOrdinal:get(_c, DAY_OF_WEEK_IN_MONTH)]; if (u & U(Quarter)) [c setQuarter:get(_c, MONTH) / 3 + 1];
        if (u & U(WeekOfMonth)) [c setWeekOfMonth:get(_c, WEEK_OF_MONTH)]; if (u & U(WeekOfYear)) [c setWeekOfYear:get(_c, WEEK_OF_YEAR)];
        if (u & U(YearForWeekOfYear)) [c setYearForWeekOfYear:get(_c, YEAR_WOY)];
    }
    if (u & U(Calendar)) [c setCalendar:self];
    return c;
}
- (NSDate *)dateFromComponents:(NSDateComponents *)c {
    ICU(void, ucal_clear, void *);
    NSTimeZone *tz = [c timeZone] ?: [self timeZone]; double ms;
#define PUT(x, f, off) if ([c x] != NSDateComponentUndefined) set(_c, f, [c x] - (off))
    @synchronized(self) {
        ucal_clear(_c);
        PUT(era, ERA, 0); PUT(year, YEAR, 0); PUT(month, MONTH, 1); if ([c isLeapMonth]) set(_c, IS_LEAP_MONTH, 1); PUT(day, DATE, 0);
        if ([c day] == NSDateComponentUndefined) { PUT(weekOfYear, WEEK_OF_YEAR, 0); PUT(weekOfMonth, WEEK_OF_MONTH, 0); PUT(weekday, DAY_OF_WEEK, 0); PUT(weekdayOrdinal, DAY_OF_WEEK_IN_MONTH, 0); }
        PUT(hour, HOUR_OF_DAY, 0); PUT(minute, MINUTE, 0); PUT(second, SECOND, 0);
        ms = millis(_c);
    }
    NSDate *d = [self _date:ms zone:tz];
    return [c nanosecond] == NSDateComponentUndefined ? d : [d dateByAddingTimeInterval:(double)[c nanosecond] / 1e9];
}
- (NSDate *)dateByAddingComponents:(NSDateComponents *)c toDate:(NSDate *)date options:(NSCalendarOptions)o {
#define ADD(x, f, k) if ([c x] != NSDateComponentUndefined) add(_c, f, [c x] * (k))
    double t = [date timeIntervalSinceReferenceDate], part = t - floor(t), time = 0; NSDate *d;
    @synchronized(self) {
        [self _go:date zone:[self timeZone]];
        ADD(era, ERA, 1); ADD(year, YEAR, 1); ADD(quarter, MONTH, 3); ADD(month, MONTH, 1); ADD(weekOfYear, DATE, 7); ADD(weekOfMonth, DATE, 7); ADD(day, DATE, 1); ADD(weekday, DATE, 1);
        d = [self _date:millis(_c) zone:[self timeZone]];
    }
#define TIME(x, s) if ([c x] != NSDateComponentUndefined) time += (double)[c x] * (s)
    TIME(hour, 3600); TIME(minute, 60); TIME(second, 1); TIME(nanosecond, 1e-9);
    return [d dateByAddingTimeInterval:part + time];
}
- (void)getEra:(NSInteger *)e year:(NSInteger *)y month:(NSInteger *)m day:(NSInteger *)d fromDate:(NSDate *)date {
    NSDateComponents *c = [self components:U(Era) | U(Year) | U(Month) | U(Day) fromDate:date];
    if (e) *e = [c era]; if (y) *y = [c year]; if (m) *m = [c month]; if (d) *d = [c day];
}
- (void)getEra:(NSInteger *)e yearForWeekOfYear:(NSInteger *)y weekOfYear:(NSInteger *)w weekday:(NSInteger *)wd fromDate:(NSDate *)date {
    NSDateComponents *c = [self components:U(Era) | U(YearForWeekOfYear) | U(WeekOfYear) | U(Weekday) fromDate:date];
    if (e) *e = [c era]; if (y) *y = [c yearForWeekOfYear]; if (w) *w = [c weekOfYear]; if (wd) *wd = [c weekday];
}
- (NSDate *)dateWithEra:(NSInteger)e year:(NSInteger)y month:(NSInteger)m day:(NSInteger)d hour:(NSInteger)h minute:(NSInteger)mi second:(NSInteger)s nanosecond:(NSInteger)ns {
    NSDateComponents *c = [[NSDateComponents new] autorelease];
    [c setEra:e]; [c setYear:y]; [c setMonth:m]; [c setDay:d]; [c setHour:h]; [c setMinute:mi]; [c setSecond:s]; [c setNanosecond:ns];
    return [self dateFromComponents:c];
}
- (NSRange)rangeOfUnit:(NSCalendarUnit)small inUnit:(NSCalendarUnit)large forDate:(NSDate *)date {
    int f = small == U(Day) && large == U(Month) ? DATE : small == U(Day) && large == U(Year) ? DAY_OF_YEAR : small == U(Month) && large == U(Year) ? MONTH : -1;
    if (f < 0) return [super rangeOfUnit:small inUnit:large forDate:date];
    @synchronized(self) { [self _go:date zone:[self timeZone]]; return NSMakeRange(1, (NSUInteger)last(_c, f) + (f == MONTH)); }
}
- (NSUInteger)ordinalityOfUnit:(NSCalendarUnit)small inUnit:(NSCalendarUnit)large forDate:(NSDate *)date {
    int f = small == U(Day) && large == U(Month) ? DATE : small == U(Day) && large == U(Year) ? DAY_OF_YEAR : small == U(Month) && large == U(Year) ? MONTH : -1;
    if (f < 0) return [super ordinalityOfUnit:small inUnit:large forDate:date];
    @synchronized(self) { [self _go:date zone:[self timeZone]]; return (NSUInteger)get(_c, f) + (f == MONTH); }
}
- (BOOL)rangeOfUnit:(NSCalendarUnit)u startDate:(NSDate **)start interval:(NSTimeInterval *)iv forDate:(NSDate *)date {
    if (u != U(Year) && u != U(Month)) return [super rangeOfUnit:u startDate:start interval:iv forDate:date];
    int f = u == U(Year) ? DAY_OF_YEAR : DATE; NSDate *day = [self startOfDayForDate:date];
    @synchronized(self) {
        [self _go:day zone:[self timeZone]];
        long n = last(_c, f); add(_c, DATE, 1 - get(_c, f));
        if (start) *start = [self _date:millis(_c) zone:[self timeZone]]; if (iv) *iv = (double)n * 86400;
    }
    return YES;
}
@end
