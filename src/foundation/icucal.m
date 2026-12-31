/* icucal.m — the calendars that are not Gregorian (Chinese, Hebrew, Islamic, Japanese…), with ICU. ICU counts in GMT here: the time
 * zone's offset is added before and taken away after, as calendar.m does.
 * Below, dates written, read and named in the language of a locale. */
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

/* ---- dates in the language of a locale (NSDateFormatter, NSCalendar). American English with the Gregorian calendar stays in calendar.m,
 * which needs no ICU: these answer nil for it, and when there is no ICU. */
static NSString *icu_locale(NSLocale *l, NSCalendar *c) {
    NSString *i = [l localeIdentifier] ?: @"", *k = [c calendarIdentifier]; BOOL plain = !k || [k isEqualToString:NSCalendarIdentifierGregorian] || [k isEqualToString:NSCalendarIdentifierISO8601];
    if (plain && (!i.length || [i isEqualToString:@"en"] || [i isEqualToString:@"en_US"] || [i isEqualToString:@"en-US"] || [i hasPrefix:@"en_US_POSIX"])) return nil;
    if (plain) return i;
    return [NSString stringWithFormat:@"%@%@calendar=%@", i.length ? i : @"en", [i rangeOfString:@"@"].location == NSNotFound ? @"@" : @";", k];
}
/* a UDateFormat, kept for the next time (within @synchronized([MWICUCalendar class])); a style of -1 is none, and a pattern takes the place of both */
static void *icu_format(NSString *loc, int ds, int ts, NSString *pattern, NSTimeZone *tz) {
    ICU(void *, udat_open, int, int, const char *, const unichar *, int, const unichar *, int, int *); ICU(void, udat_close, void *);
    static NSMutableDictionary *kept; if (!kept) kept = [NSMutableDictionary new];
    if (!udat_open || !loc) return NULL;
    NSString *zone = [tz name] ?: @"GMT", *key = [NSString stringWithFormat:@"%@|%d|%d|%@|%@", loc, ds, ts, zone, pattern ?: @""];
    NSValue *v = kept[key]; if (v) return [v pointerValue];
    if (kept.count > 40) { for (NSValue *o in [kept allValues]) udat_close([o pointerValue]); [kept removeAllObjects]; }
    unichar z[128], p[256]; NSUInteger zn = MIN([zone length], 128u), pn = [pattern length]; if (pn > 256) return NULL;
    [zone getCharacters:z range:NSMakeRange(0, zn)]; if (pattern) [pattern getCharacters:p range:NSMakeRange(0, pn)];
    int e = 0; void *f = udat_open(pattern ? -2 : ts, pattern ? -2 : ds, [loc UTF8String], z, (int)zn, pattern ? p : NULL, pattern ? (int)pn : 0, &e);
    if (e > 0 || !f) return NULL;
    kept[key] = [NSValue valueWithPointer:f];
    return f;
}
static int icu_style(NSDateFormatterStyle s) { return s == NSDateFormatterNoStyle ? -1 : 4 - (int)s; }
#define LOCKED @synchronized([MWICUCalendar class])
NSString *mw_icu_date(NSDate *d, NSString *pattern, NSDateFormatterStyle ds, NSDateFormatterStyle ts, NSLocale *l, NSCalendar *c, NSTimeZone *tz) {
    ICU(int, udat_format, void *, double, unichar *, int, void *, int *);
    LOCKED {
        void *f = icu_format(icu_locale(l, c), icu_style(ds), icu_style(ts), pattern, tz); if (!f) return nil;
        unichar out[512]; int e = 0, n = udat_format(f, ([d timeIntervalSinceReferenceDate] + REF1970) * 1000, out, 512, NULL, &e);
        return e > 0 || n > 512 ? nil : [NSString stringWithCharacters:out length:(NSUInteger)n];
    }
}
/* NO: not for ICU; else *out is the date, or nil for a text that is not one */
BOOL mw_icu_parse(NSString *s, NSString *pattern, NSDateFormatterStyle ds, NSDateFormatterStyle ts, NSLocale *l, NSCalendar *c, NSTimeZone *tz, BOOL lenient, NSDate **out) {
    ICU(double, udat_parse, void *, const unichar *, int, int *, int *); ICU(void, udat_setLenient, void *, signed char);
    LOCKED {
        void *f = icu_format(icu_locale(l, c), icu_style(ds), icu_style(ts), pattern, tz); if (!f) return NO;
        NSUInteger n = [s length]; unichar *u = malloc((n + 1) * 2); [s getCharacters:u range:NSMakeRange(0, n)];
        int e = 0, at = 0; udat_setLenient(f, lenient); double ms = udat_parse(f, u, (int)n, &at, &e); free(u);
        *out = e > 0 || (NSUInteger)at != n ? nil : [NSDate dateWithTimeIntervalSinceReferenceDate:ms / 1000 - REF1970];
        return YES;
    }
}
NSString *mw_icu_pattern(NSDateFormatterStyle ds, NSDateFormatterStyle ts, NSLocale *l, NSCalendar *c) {
    ICU(int, udat_toPattern, void *, signed char, unichar *, int, int *);
    LOCKED {
        void *f = icu_format(icu_locale(l, c), icu_style(ds), icu_style(ts), nil, nil); if (!f) return nil;
        unichar out[256]; int e = 0, n = udat_toPattern(f, 0, out, 256, &e);
        return e > 0 ? nil : [NSString stringWithCharacters:out length:(NSUInteger)n];
    }
}
NSString *mw_icu_template(NSString *t, NSLocale *l) {
    ICU(void *, udatpg_open, const char *, int *); ICU(void, udatpg_close, void *); ICU(int, udatpg_getBestPattern, void *, const unichar *, int, unichar *, int, int *);
    NSString *loc = icu_locale(l, nil); NSUInteger n = [t length]; if (!loc || !udatpg_open || n > 128) return nil;
    int e = 0; void *g = udatpg_open([loc UTF8String], &e); if (e > 0 || !g) return nil;
    unichar in[128], out[256]; [t getCharacters:in range:NSMakeRange(0, n)];
    int k = udatpg_getBestPattern(g, in, (int)n, out, 256, &e); udatpg_close(g);
    return e > 0 || k <= 0 ? nil : [NSString stringWithCharacters:out length:(NSUInteger)k];
}
/* the names of months, weekdays…: a UDateFormatSymbolType; those of weekdays start at 1 */
NSArray *mw_icu_names(int type, NSLocale *l, NSCalendar *c) {
    ICU(int, udat_countSymbols, void *, int); ICU(int, udat_getSymbols, void *, int, int, unichar *, int, int *);
    LOCKED {
        void *f = icu_format(icu_locale(l, c), 2, -1, nil, nil); if (!f) return nil;
        int n = udat_countSymbols(f, type); BOOL week = type == 3 || type == 4 || type == 9 || (type >= 13 && type <= 15);
        NSMutableArray *a = [NSMutableArray array];
        for (int i = week; i < n; i++) { unichar u[128]; int e = 0, k = udat_getSymbols(f, type, i, u, 128, &e); if (e > 0) return nil; [a addObject:[NSString stringWithCharacters:u length:(NSUInteger)k]]; }
        return a.count ? a : nil;
    }
}
/* the first day of the week and the days its first week needs, by the region of a locale */
void mw_icu_week(NSLocale *l, NSUInteger *first, NSUInteger *days) {
    ICU(void *, ucal_open, const unichar *, int, const char *, int, int *); ICU(int, ucal_getAttribute, void *, int); ICU(void, ucal_close, void *);
    NSString *loc = icu_locale(l, nil); if (!loc) { *first = *days = 1; return; } if (!ucal_open) return;
    static const unichar gmt[] = {'G', 'M', 'T'}; int e = 0; void *c = ucal_open(gmt, 3, [loc UTF8String], 0, &e); if (e > 0 || !c) return;
    *first = (NSUInteger)ucal_getAttribute(c, 1); *days = (NSUInteger)ucal_getAttribute(c, 2); ucal_close(c);
}

/* ---------------- numbers, lists and relative dates, for the Swift overlay (FoundationMore.swift) and the formatters ---------------- */
static NSString *place(NSLocale *l) { return icu_locale(l, nil) ?: ([[l localeIdentifier] hasPrefix:@"en_US_POSIX"] ? @"en_US_POSIX" : @"en_US"); }
/* a number (its digits) by an ICU number skeleton: "currency/EUR .00", "measure-unit/duration-hour unit-width-full-name" */
NSString *_scion_number(NSString *digits, NSString *skeleton, NSLocale *l) {
    ICU(void *, unumf_openForSkeletonAndLocale, const unichar *, int, const char *, int *); ICU(void *, unumf_openResult, int *); ICU(void, unumf_formatDecimal, void *, const char *, int, void *, int *);
    ICU(int, unumf_resultToString, void *, unichar *, int, int *); ICU(void, unumf_close, void *); ICU(void, unumf_closeResult, void *);
    static NSMutableDictionary *made; NSUInteger n = [skeleton length]; if (n > 255 || !unumf_openForSkeletonAndLocale) return digits;
    NSString *loc = place(l), *k = [loc stringByAppendingFormat:@" %@", skeleton]; unichar u[256], out[256]; int e = 0;
    @synchronized([NSNumberFormatter class]) {
        if (!made) made = [[NSMutableDictionary alloc] init];
        void *f = [made[k] pointerValue]; if (!f) { [skeleton getCharacters:u range:NSMakeRange(0, n)]; f = unumf_openForSkeletonAndLocale(u, (int)n, [loc UTF8String], &e); if (e > 0 || !f) return digits; made[k] = [NSValue valueWithPointer:f]; }
        void *r = unumf_openResult(&e); const char *d = [digits UTF8String]; unumf_formatDecimal(f, d, (int)strlen(d), r, &e); int m = unumf_resultToString(r, out, 256, &e); unumf_closeResult(r);
        return e > 0 ? digits : [NSString stringWithCharacters:out length:(NSUInteger)m];
    }
}
/* a language with the script and the region that go without saying, for Locale.Language */
NSString *_scion_likely(NSString *id) {
    ICU(int, uloc_addLikelySubtags, const char *, char *, int, int *); ICU(int, uloc_toLanguageTag, const char *, char *, int, signed char, int *); if (!uloc_addLikelySubtags || !uloc_toLanguageTag) return id;
    char a[160], b[160]; int e = 0; uloc_addLikelySubtags([[id stringByReplacingOccurrencesOfString:@"-" withString:@"_"] UTF8String], a, sizeof a, &e); if (e > 0) return id;
    uloc_toLanguageTag(a, b, sizeof b, 0, &e); return e > 0 ? id : [NSString stringWithUTF8String:b];
}
/* type: 0 and, 1 or, 2 units; width: 0 wide, 1 short, 2 narrow */
NSString *_scion_list(NSArray *a, int type, int width, NSLocale *l) {
    ICU(void *, ulistfmt_openForType, const char *, int, int, int *); ICU(int, ulistfmt_format, void *, const unichar *const *, const int *, int, unichar *, int, int *); ICU(void, ulistfmt_close, void *);
    NSUInteger n = [a count], all = 64; if (!n) return @""; if (n == 1 || !ulistfmt_openForType) return [a componentsJoinedByString:@", "];
    int e = 0; void *f = ulistfmt_openForType([place(l) UTF8String], type, width, &e); if (e > 0 || !f) return [a componentsJoinedByString:@", "];
    unichar **s = calloc(n, sizeof *s); int *len = calloc(n, sizeof *len);
    for (NSUInteger i = 0; i < n; i++) { NSString *x = a[i]; len[i] = (int)[x length]; s[i] = malloc((size_t)(len[i] + 1) * 2); [x getCharacters:s[i] range:NSMakeRange(0, (NSUInteger)len[i])]; all += (NSUInteger)len[i] + 32; }
    unichar *out = malloc(all * 2); int m = ulistfmt_format(f, (const unichar *const *)s, len, (int)n, out, (int)all, &e); ulistfmt_close(f);
    NSString *r = e > 0 ? [a componentsJoinedByString:@", "] : [NSString stringWithCharacters:out length:(NSUInteger)m];
    for (NSUInteger i = 0; i < n; i++) free(s[i]); free(s); free(len); free(out); return r;
}
/* unit: year 0, quarter, month, week, day, hour, minute, second; style: 0 long, 1 short, 2 narrow; named: "yesterday" */
NSString *_scion_relative(double offset, int unit, int style, BOOL named, NSLocale *l) {
    ICU(void *, ureldatefmt_open, const char *, void *, int, int, int *); ICU(int, ureldatefmt_format, void *, double, int, unichar *, int, int *); ICU(int, ureldatefmt_formatNumeric, void *, double, int, unichar *, int, int *); ICU(void, ureldatefmt_close, void *);
    if (!ureldatefmt_open) return @""; int e = 0; void *f = ureldatefmt_open([place(l) UTF8String], NULL, style, 256, &e); if (e > 0 || !f) return @"";
    unichar out[256]; int m = (named ? ureldatefmt_format : ureldatefmt_formatNumeric)(f, offset, unit, out, 256, &e); ureldatefmt_close(f);
    return e > 0 ? @"" : [NSString stringWithCharacters:out length:(NSUInteger)m];
}
