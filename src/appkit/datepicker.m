/* datepicker.m — NSDatePicker: the date in its parts, in the order of the place, each one changed with the arrows, the numbers or the stepper; and the
 * calendar of a month with a clock. Written from Apple's public documentation. */
#import "internal.h"
#import <objc/runtime.h>
double sin(double), cos(double), atan2(double, double), floor(double), fmin(double, double), fmax(double, double), round(double);
enum { FIELD_STEPPER = 0, GRAPHIC = 1, FIELD = 2 };                                /* NSDatePickerStyle */
enum { HM = 0x0c, HMS = 0x0e, ZONE = 0x10, YM = 0xc0, YMD = 0xe0, ERA = 0x100 };   /* NSDatePickerElementFlags */
static const CGFloat CELL_W = 24, CELL_H = 19, HEAD = 24, CAL_W = 24 * 7 + 12, CAL_H = 24 + 16 + 19 * 6 + 8, CLOCK = 122;
@interface NSObject (DatePickerCalls) - (void)datePickerCell:(id)c validateProposedDateValue:(NSDate **)d timeInterval:(NSTimeInterval *)t; @end
/* a part of the date: what of it (0: what goes between parts), its text and where it is */
@interface _MWDatePart : NSObject { @public unichar letter; NSString *text; CGFloat x, w; } @end
@implementation _MWDatePart - (void)dealloc { [text release]; [super dealloc]; } @end
static NSCalendarUnit unit_of(unichar c) {
    switch (c) { case 'y': case 'Y': case 'u': return NSCalendarUnitYear; case 'M': case 'L': return NSCalendarUnitMonth; case 'd': return NSCalendarUnitDay; case 'H': case 'h': case 'K': case 'k': case 'a': return NSCalendarUnitHour; case 'm': return NSCalendarUnitMinute; case 's': return NSCalendarUnitSecond; default: return 0; }
}
@implementation NSDatePicker { NSStepper *_stepper; NSUInteger _part; NSInteger _typed; int _digits, _hand; NSDate *_month; NSPopover *_over; }
- (void)_mwStart {
    _datePickerElements = YMD | HMS; _bezeled = _drawsBackground = YES; _presentsCalendarOverlay = NO; _part = NSNotFound; [_dateValue release]; _dateValue = [[NSDate date] copy];
}
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { [self _mwStart]; [self _mwArrange]; } return self; }
- (instancetype)initWithCoder:(NSCoder *)c { if ((self = [super initWithCoder:c])) { if (!_dateValue) _dateValue = [[NSDate date] copy]; if (!_datePickerElements) _datePickerElements = YMD | HMS; _part = NSNotFound; [self _mwArrange]; } return self; }
- (void)dealloc { [_over close]; [_over release]; [_stepper release]; [_month release]; [_dateValue release]; [_minDate release]; [_maxDate release]; [_calendar release]; [_locale release]; [_timeZone release]; [_textColor release]; [_backgroundColor release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return self.isEnabled; }
- (NSCalendar *)_mwCalendar {
    NSCalendar *c = [[(_calendar ?: [NSCalendar currentCalendar]) copy] autorelease]; if (_timeZone) c.timeZone = _timeZone; if (_locale) { c.locale = _locale; } return c;
}
- (NSDateFormatter *)_mwFormatter:(NSString *)pattern { NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; if (_locale) f.locale = _locale; f.calendar = [self _mwCalendar]; f.timeZone = f.calendar.timeZone; f.dateFormat = pattern; return f; }
- (void)_mwArrange {
    BOOL step = _datePickerStyle == FIELD_STEPPER;
    if (step && !_stepper) { _stepper = [[NSStepper alloc] initWithFrame:NSZeroRect]; _stepper.minValue = -1; _stepper.maxValue = 1; _stepper.target = self; _stepper.action = @selector(_mwStep:); [self addSubview:_stepper]; }
    _stepper.hidden = !step; _stepper.enabled = self.isEnabled; NSSize s = self.bounds.size; _stepper.frame = NSMakeRect(s.width - 16, floor((s.height - 22) / 2), 15, 22);
    [self invalidateIntrinsicContentSize]; self.needsDisplay = YES;
}
- (void)setFrameSize:(NSSize)s { [super setFrameSize:s]; [self _mwArrange]; }
- (void)setEnabled:(BOOL)e { [super setEnabled:e]; [self _mwArrange]; }
#define SETS(Name, var, T) - (void)set##Name:(T)v { if (v == var) return; var = v; [self _mwArrange]; }
#define KEEPS(Name, var, T) - (void)set##Name:(T)v { if (v == var) return; [var release]; var = [v copy]; [self _mwArrange]; }
SETS(DatePickerStyle, _datePickerStyle, NSInteger) SETS(DatePickerElements, _datePickerElements, NSUInteger) SETS(Bezeled, _bezeled, BOOL) SETS(Bordered, _bordered, BOOL) SETS(DrawsBackground, _drawsBackground, BOOL)
KEEPS(Calendar, _calendar, NSCalendar *) KEEPS(Locale, _locale, NSLocale *) KEEPS(TimeZone, _timeZone, NSTimeZone *) KEEPS(TextColor, _textColor, NSColor *) KEEPS(BackgroundColor, _backgroundColor, NSColor *)
- (NSDate *)_mwWithin:(NSDate *)d { if (_minDate && [d compare:_minDate] == NSOrderedAscending) d = _minDate; if (_maxDate && [d compare:_maxDate] == NSOrderedDescending) d = _maxDate; return d; }
- (void)setMinDate:(NSDate *)d { [_minDate autorelease]; _minDate = [d copy]; if (_dateValue) self.dateValue = _dateValue; }
- (void)setMaxDate:(NSDate *)d { [_maxDate autorelease]; _maxDate = [d copy]; if (_dateValue) self.dateValue = _dateValue; }
- (void)setDateValue:(NSDate *)d {
    d = [self _mwWithin:d]; if (!d || [d isEqual:_dateValue]) return;
    [_dateValue autorelease]; _dateValue = [d copy]; [_month release]; _month = nil; self.needsDisplay = YES; NSDatePicker *o = (NSDatePicker *)_over.contentViewController.view; if (_over.isShown) o.dateValue = d;
}
- (id)objectValue { return _dateValue; } - (void)setObjectValue:(id)v { if ([v isKindOfClass:[NSDate class]]) self.dateValue = v; }
- (NSString *)stringValue { NSMutableString *s = [NSMutableString string]; for (_MWDatePart *p in [self _mwParts]) [s appendString:p->text]; return s; }
/* what the person picked: the delegate may change it */
- (void)_mwPick:(NSDate *)d {
    d = [self _mwWithin:d]; NSTimeInterval t = _timeInterval; if (!d || !self.isEnabled) return;
    if ([_delegate respondsToSelector:@selector(datePickerCell:validateProposedDateValue:timeInterval:)]) { [_delegate datePickerCell:self.cell validateProposedDateValue:&d timeInterval:&t]; _timeInterval = t; }
    if ([d isEqual:_dateValue]) { self.needsDisplay = YES; return; }
    self.dateValue = d; mw_store_control(self); [self sendAction:self.action to:self.target];
}

/* ---------------- the field */
- (NSArray *)_mwParts {
    NSMutableArray *a = [NSMutableArray array]; NSLocale *l = _locale ?: [NSLocale currentLocale]; NSString *day = nil, *time = nil;
    NSUInteger e = _datePickerElements; if (e & YM) day = [NSDateFormatter dateFormatFromTemplate:(e & YMD) == YMD ? @"yMMdd" : @"yMM" options:0 locale:l];
    if (e & HM) time = [NSDateFormatter dateFormatFromTemplate:(e & HMS) == HMS ? @"jmmss" : @"jmm" options:0 locale:l];
    NSString *p = day && time ? [NSString stringWithFormat:@"%@, %@", day, time] : day ?: time ?: @""; NSUInteger n = [p length]; NSFont *f = self.font; CGFloat x = 5;
    for (NSUInteger i = 0; i < n;) {
        unichar c = [p characterAtIndex:i]; NSUInteger j = i; _MWDatePart *q = [[[_MWDatePart alloc] init] autorelease];
        #define LETTER(c) (((c) >= 'a' && (c) <= 'z') || ((c) >= 'A' && (c) <= 'Z'))
        if (LETTER(c)) { while (j < n && [p characterAtIndex:j] == c) j++; q->letter = c; q->text = [[[self _mwFormatter:[p substringWithRange:NSMakeRange(i, j - i)]] stringFromDate:_dateValue] copy]; }
        else {
            NSMutableString *s = [NSMutableString string]; BOOL quoted = NO;
            for (; j < n; j++) { unichar k = [p characterAtIndex:j]; if (k == '\'') { if (j + 1 < n && [p characterAtIndex:j + 1] == '\'') { [s appendString:@"'"]; j++; } else quoted = !quoted; } else if (!quoted && LETTER(k)) break; else [s appendFormat:@"%C", k]; }
            q->text = [s copy];
        }
        if (q->letter && _digits && [a count] == _part) { [q->text release]; q->text = [[NSString alloc] initWithFormat:@"%ld", (long)_typed]; }
        q->x = x; q->w = mw_text_width(q->text, f); x += q->w; [a addObject:q]; i = j;
    }
    return a;
}
- (NSSize)intrinsicContentSize {
    if (_datePickerStyle == GRAPHIC) { BOOL day = _datePickerElements & YM, time = _datePickerElements & HM; return NSMakeSize((day ? CAL_W : 0) + (time ? CLOCK : 0) + (day && time ? 12 : 0), day ? CAL_H : CLOCK); }
    CGFloat w = 0; for (_MWDatePart *p in [self _mwParts]) w += unit_of(p->letter) && p->letter != 'a' ? fmax(p->w, mw_text_width(unit_of(p->letter) == NSCalendarUnitYear ? @"0000" : @"00", self.font)) : p->w;
    return NSMakeSize(ceil(w) + 12 + (_datePickerStyle == FIELD_STEPPER ? 19 : 0), 22);
}
- (NSSize)fittingSize { return [self intrinsicContentSize]; }
- (void)sizeToFit { [self setFrameSize:[self intrinsicContentSize]]; }
- (NSUInteger)_mwNext:(NSInteger)by from:(NSUInteger)i in:(NSArray *)a { for (NSInteger k = i == NSNotFound ? by > 0 ? 0 : (NSInteger)[a count] - 1 : (NSInteger)i + by; k >= 0 && k < (NSInteger)[a count]; k += by) if (unit_of(((_MWDatePart *)a[(NSUInteger)k])->letter)) return (NSUInteger)k; return NSNotFound; }
/* the date with one part of it changed: the others stay, and the day goes to the month's last when there are fewer */
- (NSDate *)_mwDate:(NSCalendarUnit)u value:(NSInteger)v {
    NSCalendar *c = [self _mwCalendar]; NSDateComponents *k = [c components:NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond fromDate:_dateValue];
    NSInteger day = k.day; [k setValue:v forComponent:u]; if (u == NSCalendarUnitYear || u == NSCalendarUnitMonth) { k.day = 1; NSDate *first = [c dateFromComponents:k]; if (!first) return nil; NSUInteger most = [c rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:first].length; k.day = MIN(day, (NSInteger)most); }
    return [c dateFromComponents:k];
}
- (NSRange)_mwRange:(NSCalendarUnit)u { NSCalendar *c = [self _mwCalendar];
    switch (u) { case NSCalendarUnitYear: return NSMakeRange(1, 9999); case NSCalendarUnitMonth: return [c rangeOfUnit:u inUnit:NSCalendarUnitYear forDate:_dateValue]; case NSCalendarUnitDay: return [c rangeOfUnit:u inUnit:NSCalendarUnitMonth forDate:_dateValue]; case NSCalendarUnitHour: return NSMakeRange(0, 24); default: return NSMakeRange(0, 60); } }
- (void)_mwEndTyping {   /* the number typed so far, if it is one of the part's */
    if (!_digits) return; NSArray *a = [self _mwParts]; unichar c = _part < [a count] ? ((_MWDatePart *)a[_part])->letter : 0; NSCalendarUnit u = unit_of(c); NSInteger v = _typed; int n = _digits; _digits = 0; _typed = 0;
    if (u == NSCalendarUnitYear && n <= 2) v += 2000;
    if (u == NSCalendarUnitHour && (c == 'h' || c == 'K')) { if (v > 12 || (c == 'h' && v == 0)) { self.needsDisplay = YES; return; } v = v % 12 + ([[self _mwCalendar] component:NSCalendarUnitHour fromDate:_dateValue] >= 12 ? 12 : 0); }
    if (u && NSLocationInRange((NSUInteger)v, [self _mwRange:u])) [self _mwPick:[self _mwDate:u value:v]]; else self.needsDisplay = YES;
}
- (void)_mwMove:(NSInteger)by {   /* round and round within the part */
    [self _mwEndTyping]; NSArray *a = [self _mwParts]; if (_part == NSNotFound || _part >= [a count]) _part = [self _mwNext:1 from:NSNotFound in:a]; if (_part == NSNotFound) return;
    unichar c = ((_MWDatePart *)a[_part])->letter; NSCalendarUnit u = unit_of(c); NSRange r = [self _mwRange:u]; NSInteger n = (NSInteger)r.length, v = [[self _mwCalendar] component:u fromDate:_dateValue] - (NSInteger)r.location;
    if (c == 'a') by = 12; [self _mwPick:[self _mwDate:u value:((v + by) % n + n) % n + (NSInteger)r.location]];
}
- (void)_mwStep:(NSStepper *)s { NSInteger by = s.doubleValue > 0 ? 1 : -1; s.doubleValue = 0; if (self.window.firstResponder != self) [self.window makeFirstResponder:self]; [self _mwMove:by]; }
- (BOOL)becomeFirstResponder { if (_part == NSNotFound) _part = [self _mwNext:1 from:NSNotFound in:[self _mwParts]]; self.needsDisplay = YES; return YES; }
- (BOOL)resignFirstResponder { [self _mwEndTyping]; self.needsDisplay = YES; return YES; }
- (void)keyDown:(NSEvent *)e {
    NSString *s = e.charactersIgnoringModifiers; unichar c = [s length] ? [s characterAtIndex:0] : 0;
    if (e.modifierFlags & NSEventModifierFlagCommand) { [super keyDown:e]; return; }
    if (_datePickerStyle == GRAPHIC) {   /* the calendar: a day or a week on */
        NSInteger by = c == NSLeftArrowFunctionKey ? -1 : c == NSRightArrowFunctionKey ? 1 : c == NSUpArrowFunctionKey ? -7 : c == NSDownArrowFunctionKey ? 7 : 0; if (!by || !(_datePickerElements & YM)) { [super keyDown:e]; return; }
        [self _mwPick:[[self _mwCalendar] dateByAddingUnit:NSCalendarUnitDay value:by toDate:_dateValue options:0]]; return;
    }
    NSArray *a = [self _mwParts]; if (c == NSUpArrowFunctionKey || c == NSDownArrowFunctionKey) { [self _mwMove:c == NSUpArrowFunctionKey ? 1 : -1]; return; }
    if (c == NSLeftArrowFunctionKey || c == NSRightArrowFunctionKey || c == '\t' || c == 0x19) {
        [self _mwEndTyping]; NSUInteger k = [self _mwNext:c == NSRightArrowFunctionKey || (c == '\t' && !(e.modifierFlags & NSEventModifierFlagShift)) ? 1 : -1 from:_part in:a];
        if (k != NSNotFound) { _part = k; self.needsDisplay = YES; } else if (c == '\t' || c == 0x19) { BOOL back = c == 0x19 || (e.modifierFlags & NSEventModifierFlagShift); _part = NSNotFound; back ? [self.window selectPreviousKeyView:self] : [self.window selectNextKeyView:self]; }
        return;
    }
    if (c == '\r' || c == 3) { [self _mwEndTyping]; return; }
    unichar l = _part < [a count] ? ((_MWDatePart *)a[_part])->letter : 0;
    if (l == 'a' && [s length]) { NSInteger h = [[self _mwCalendar] component:NSCalendarUnitHour fromDate:_dateValue]; unichar k = c | 32; if ((k == 'a' && h >= 12) || (k == 'p' && h < 12)) [self _mwMove:1]; return; }
    if (c < '0' || c > '9' || !unit_of(l)) { [super keyDown:e]; return; }
    NSCalendarUnit u = unit_of(l); int most = u == NSCalendarUnitYear ? 4 : 2; _typed = _typed * 10 + c - '0'; _digits++; NSInteger top = l == 'h' || l == 'K' ? 12 : (NSInteger)NSMaxRange([self _mwRange:u]) - 1;
    if (_digits >= most || _typed * 10 > top) { [self _mwEndTyping]; NSUInteger k = [self _mwNext:1 from:_part in:a]; if (k != NSNotFound) _part = k; }
    self.needsDisplay = YES;
}

/* ---------------- the calendar and the clock */
- (NSDate *)_mwFirst {   /* of the month in sight */
    NSDate *s = nil; [[self _mwCalendar] rangeOfUnit:NSCalendarUnitMonth startDate:&s interval:NULL forDate:_month ?: _dateValue]; return s;
}
- (NSInteger)_mwLead:(NSDate *)first { NSCalendar *c = [self _mwCalendar]; return (([c component:NSCalendarUnitWeekday fromDate:first] - (NSInteger)c.firstWeekday) % 7 + 7) % 7; }
- (NSRect)_mwCell:(NSInteger)i { return NSMakeRect(6 + (i % 7) * CELL_W, HEAD + 16 + (i / 7) * CELL_H, CELL_W, CELL_H); }
- (NSPoint)_mwClock { return NSMakePoint(self.bounds.size.width - CLOCK / 2, fmin(self.bounds.size.height, CAL_H) / 2); }
- (void)_mwTurn:(NSInteger)by { NSDate *d = by ? [[self _mwCalendar] dateByAddingUnit:NSCalendarUnitMonth value:by toDate:[self _mwFirst] options:0] : nil; [_month release]; _month = [d copy]; self.needsDisplay = YES; }
- (void)_mwHandTo:(NSPoint)p {
    NSPoint o = [self _mwClock]; double turn = atan2(p.x - o.x, o.y - p.y) / (2 * M_PI); if (turn < 0) turn += 1; NSCalendar *c = [self _mwCalendar]; NSInteger h = [c component:NSCalendarUnitHour fromDate:_dateValue];
    if (_hand == 1) [self _mwPick:[self _mwDate:NSCalendarUnitHour value:(NSInteger)floor(turn * 12) % 12 + (h >= 12 ? 12 : 0)]]; else [self _mwPick:[self _mwDate:_hand == 2 ? NSCalendarUnitMinute : NSCalendarUnitSecond value:(NSInteger)round(turn * 60) % 60]];
}
- (void)mouseDown:(NSEvent *)e {
    if (!self.isEnabled) return; NSPoint p = [self convertPoint:e.locationInWindow fromView:nil]; [self.window makeFirstResponder:self]; _hand = 0;
    if (_datePickerStyle != GRAPHIC) {
        [self _mwEndTyping]; NSArray *a = [self _mwParts]; NSUInteger best = NSNotFound; CGFloat far = 1e9; for (NSUInteger i = 0; i < [a count]; i++) { _MWDatePart *q = a[i]; CGFloat d = fabs(p.x - (q->x + q->w / 2)); if (unit_of(q->letter) && d < far) { far = d; best = i; } }
        _part = best; self.needsDisplay = YES; NSCalendarUnit u = best == NSNotFound ? 0 : unit_of(((_MWDatePart *)a[best])->letter); if (_presentsCalendarOverlay && (u & (NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay))) [self _mwShowCalendar]; return;
    }
    NSPoint o = [self _mwClock]; double dx = p.x - o.x, dy = o.y - p.y, away = sqrt(dx * dx + dy * dy);
    if ((_datePickerElements & HM) && away <= CLOCK / 2) {   /* the hand nearest to the click, in the hour's length or out of it */
        NSDateComponents *k = [[self _mwCalendar] components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond fromDate:_dateValue]; double at = atan2(dx, dy) / (2 * M_PI), t[3] = {(k.hour % 12 + k.minute / 60.) / 12, k.minute / 60., k.second / 60.}, least = 9;
        for (int i = 0; i < ((_datePickerElements & HMS) == HMS ? 3 : 2); i++) { double d = fabs(at - t[i]); d -= floor(d); d = fmin(d, 1 - d) + (i == 0 && away > 40 ? 1 : 0) + (i == 2 ? .01 : 0); if (d < least) { least = d; _hand = i + 1; } }
        [self _mwHandTo:p]; return;
    }
    if (!(_datePickerElements & YM) || p.x > CAL_W) return;
    if (p.y < HEAD) { if (p.x > CAL_W - 54) [self _mwTurn:p.x < CAL_W - 36 ? -1 : p.x < CAL_W - 20 ? 0 : 1]; return; }
    if ((_datePickerElements & YMD) != YMD) return; NSDate *first = [self _mwFirst]; NSInteger lead = [self _mwLead:first], days = (NSInteger)[[self _mwCalendar] rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:first].length;
    for (NSInteger i = lead; i < lead + days; i++) if (NSPointInRect(p, [self _mwCell:i])) {
        NSCalendar *c = [self _mwCalendar]; NSDateComponents *k = [c components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond fromDate:_dateValue], *m = [c components:NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth fromDate:first]; k.era = m.era; k.year = m.year; k.month = m.month; k.day = i - lead + 1;
        [self _mwPick:[c dateFromComponents:k]]; return;
    }
}
- (void)mouseDragged:(NSEvent *)e { if (_hand) [self _mwHandTo:[self convertPoint:e.locationInWindow fromView:nil]]; }
- (void)mouseUp:(NSEvent *)e { _hand = 0; }
- (void)_mwShowCalendar {
    if (_over.isShown) return; [_over release]; _over = [[NSPopover alloc] init]; _over.behavior = NSPopoverBehaviorTransient; NSViewController *vc = [[[NSViewController alloc] init] autorelease]; NSDatePicker *p = [[[NSDatePicker alloc] initWithFrame:NSMakeRect(0, 0, CAL_W, CAL_H)] autorelease];
    p.datePickerStyle = GRAPHIC; p.datePickerElements = YMD; p.calendar = _calendar; p.locale = _locale; p.timeZone = _timeZone; p.minDate = _minDate; p.maxDate = _maxDate; p.dateValue = _dateValue; p.target = self; p.action = @selector(_mwPicked:); vc.view = p; _over.contentViewController = vc; _over.contentSize = NSMakeSize(CAL_W, CAL_H);
    [_over showRelativeToRect:self.bounds ofView:self preferredEdge:NSMaxYEdge];
}
- (void)_mwPicked:(NSDatePicker *)p { [self _mwPick:p.dateValue]; }

- (void)_mwDrawCalendar {
    NSCalendar *c = [self _mwCalendar]; NSDate *first = [self _mwFirst]; NSInteger lead = [self _mwLead:first], days = (NSInteger)[c rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:first].length; NSColor *ink = _textColor ?: [NSColor controlTextColor], *dim = [NSColor secondaryLabelColor]; NSFont *f = [NSFont systemFontOfSize:12];
    NSString *title = [[self _mwFormatter:[NSDateFormatter dateFormatFromTemplate:@"yMMM" options:0 locale:_locale ?: [NSLocale currentLocale]]] stringFromDate:first];
    mw_draw_text_in(title, NSMakeRect(12, 0, CAL_W - 66, HEAD), [NSFont boldSystemFontOfSize:13], ink, NSTextAlignmentLeft, NSLineBreakByTruncatingTail, NO, YES);
    NSString *arrows[3] = {@"chevron.left", @"circle.fill", @"chevron.right"}; for (int i = 0; i < 3; i++) { CGFloat z = i == 1 ? 6 : 10; mw_draw_image([NSImage imageWithSystemSymbolName:arrows[i] accessibilityDescription:nil], NSMakeRect(CAL_W - 45 + i * 17 - z / 2, (HEAD - z) / 2, z, z), dim, 1); }
    NSArray *names = c.veryShortStandaloneWeekdaySymbols; for (NSUInteger i = 0; i < 7 && [names count] == 7; i++) mw_draw_text_in(names[(i + c.firstWeekday - 1) % 7], NSMakeRect(6 + i * CELL_W, HEAD, CELL_W, 16), [NSFont boldSystemFontOfSize:10], dim, NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES);
    NSDateFormatter *number = [self _mwFormatter:@"d"];
    for (NSInteger i = 0; i < days; i++) {
        NSDate *d = [c dateByAddingUnit:NSCalendarUnitDay value:i toDate:first options:0], *next = [c dateByAddingUnit:NSCalendarUnitDay value:1 toDate:d options:0]; NSRect r = [self _mwCell:lead + i]; BOOL on = (_datePickerElements & YMD) == YMD && [c isDate:d inSameDayAsDate:_dateValue], today = [c isDateInToday:d];
        BOOL off = !self.isEnabled || (_maxDate && [d compare:_maxDate] == NSOrderedDescending) || (_minDate && [next compare:_minDate] != NSOrderedDescending);
        if (on) mw_fill_round(NSInsetRect(r, 1, .5), 5, [NSColor selectedContentBackgroundColor]);
        mw_draw_text_in([number stringFromDate:d], r, today ? [NSFont boldSystemFontOfSize:12] : f, on ? [NSColor alternateSelectedControlTextColor] : off ? [NSColor tertiaryLabelColor] : today ? [NSColor controlAccentColor] : ink, NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES);
    }
}
- (void)_mwDrawClock {
    NSPoint o = [self _mwClock]; CGFloat q = CLOCK / 2 - 2; NSDateComponents *k = [[self _mwCalendar] components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond fromDate:_dateValue]; NSColor *ink = [NSColor labelColor];
    NSBezierPath *face = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(o.x - q, o.y - q, 2 * q, 2 * q)]; [[NSColor textBackgroundColor] setFill]; [face fill]; [[NSColor separatorColor] setStroke]; [face stroke];
    for (int i = 1; i <= 12; i++) { double a = i * M_PI / 6; mw_draw_text_in([NSString stringWithFormat:@"%d", i], NSMakeRect(o.x + sin(a) * (q - 11) - 10, o.y - cos(a) * (q - 11) - 8, 20, 16), [NSFont systemFontOfSize:11], ink, NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES); }
    NSArray *ap = @[[self _mwCalendar].AMSymbol ?: @"AM", [self _mwCalendar].PMSymbol ?: @"PM"]; mw_draw_text_in(ap[k.hour >= 12], NSMakeRect(o.x - 20, o.y + 12, 40, 14), [NSFont systemFontOfSize:10], [NSColor secondaryLabelColor], NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES);
    double turn[3] = {(k.hour % 12 + k.minute / 60.) / 12, k.minute / 60., k.second / 60.}; CGFloat len[3] = {q * .5, q * .75, q * .8}, wide[3] = {3.5, 2.5, 1};
    for (int i = 0; i < ((_datePickerElements & HMS) == HMS ? 3 : 2); i++) { double a = turn[i] * 2 * M_PI; NSBezierPath *h = [NSBezierPath bezierPath]; h.lineWidth = wide[i]; h.lineCapStyle = NSLineCapStyleRound; [h moveToPoint:o]; [h lineToPoint:NSMakePoint(o.x + sin(a) * len[i], o.y - cos(a) * len[i])]; [i == 2 ? [NSColor systemOrangeColor] : ink setStroke]; [h stroke]; }
}
- (void)drawRect:(NSRect)r {
    if (!_dateValue) return; NSRect b = self.bounds;
    if (_datePickerStyle == GRAPHIC) { if (_drawsBackground && _backgroundColor) { [_backgroundColor set]; NSRectFill(b); } if (_datePickerElements & YM) [self _mwDrawCalendar]; if (_datePickerElements & HM) [self _mwDrawClock]; return; }
    BOOL focus = self.window.firstResponder == self && self.window.isKeyWindow, box = _bezeled || _bordered; NSRect field = b; if (_datePickerStyle == FIELD_STEPPER) field.size.width -= 19; CGFloat q = !_bezeled ? 0 : mw_glass_on() ? 7 : 4;
    if (box) { mw_fill_round(field, q, !_drawsBackground ? [NSColor clearColor] : _backgroundColor ?: mw_glass_paper()); mw_stroke_round(field, q, focus ? 2 : 1, focus ? [NSColor keyboardFocusIndicatorColor] : [NSColor colorWithWhite:mw_dark() ? 1 : 0 alpha:.2]); } else if (_drawsBackground && _backgroundColor) mw_fill_round(field, 0, _backgroundColor);
    NSArray *a = [self _mwParts]; NSColor *ink = _textColor ?: [NSColor controlTextColor]; if (!self.isEnabled) ink = [ink colorWithAlphaComponent:.35]; NSFont *f = self.font;
    for (NSUInteger i = 0; i < [a count]; i++) {
        _MWDatePart *p = a[i]; BOOL on = focus && i == _part; if (on) mw_fill_round(NSMakeRect(p->x - 1, floor((b.size.height - 16) / 2), p->w + 2, 16), 3, [NSColor selectedContentBackgroundColor]);
        mw_draw_text_in(p->text, NSMakeRect(p->x, 0, p->w + 2, b.size.height), f, on ? [NSColor alternateSelectedControlTextColor] : ink, NSTextAlignmentLeft, NSLineBreakByClipping, NO, YES);
    }
}
- (void)setFont:(NSFont *)f { [super setFont:f]; [self _mwArrange]; }
@end
