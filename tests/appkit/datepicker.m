// NSDatePicker: its parts in the order of the place, the arrows, the numbers and the stepper, limits, the calendar's days and the clock's hands. Prints "DATEPICKER OK".
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
static int bad;
#define CHECK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface Told : NSObject { @public int n; NSDate *last; } @end
@implementation Told - (void)picked:(NSDatePicker *)p { n++; last = p.dateValue; } @end
static void type(NSDatePicker *p, NSString *s) { for (NSUInteger i = 0; i < s.length; i++) { NSString *c = [s substringWithRange:NSMakeRange(i, 1)]; [p keyDown:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:p.window.windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:0]]; } }
static void press(NSDatePicker *p, unichar c) { type(p, [NSString stringWithCharacters:&c length:1]); }
static void click(NSDatePicker *p, CGFloat x, CGFloat y) { for (int up = 0; up < 2; up++) { NSEvent *e = [NSEvent mouseEventWithType:up ? NSEventTypeLeftMouseUp : NSEventTypeLeftMouseDown location:[p convertPoint:NSMakePoint(x, y) toView:nil] modifierFlags:0 timestamp:0 windowNumber:p.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]; up ? [p mouseUp:e] : [p mouseDown:e]; } }
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; Told *t = [Told new];
    NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd HH:mm:ss"; f.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
    #define AT(s) [f dateFromString:s]
    #define IS(s) CHECK([[f stringFromDate:p.dateValue] isEqual:s] || (printf("  %s\n", [f stringFromDate:p.dateValue].UTF8String), 0))
    NSDatePicker *p = [[NSDatePicker alloc] initWithFrame:NSMakeRect(20, 20, 200, 22)]; [w.contentView addSubview:p]; p.target = t; p.action = @selector(picked:); p.timeZone = f.timeZone; p.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"]; p.datePickerElements = 0xec; p.dateValue = AT(@"2027-01-31 08:05:09");
    CHECK([p.stringValue hasPrefix:@"01/31/2027, 8:05"] || (printf("  %s\n", p.stringValue.UTF8String), 0)); p.locale = [NSLocale localeWithLocaleIdentifier:@"es_ES"]; CHECK([p.stringValue isEqual:@"31/01/2027, 8:05"] || (printf("  %s\n", p.stringValue.UTF8String), 0));
    [w makeFirstResponder:p]; CHECK(t->n == 0); press(p, NSUpArrowFunctionKey); IS(@"2027-01-01 08:05:09"); press(p, NSDownArrowFunctionKey); IS(@"2027-01-31 08:05:09"); CHECK(t->n == 2);   /* round and round within the month */
    press(p, NSRightArrowFunctionKey); press(p, NSUpArrowFunctionKey); IS(@"2027-02-28 08:05:09"); type(p, @"122028"); IS(@"2028-12-28 08:05:09"); type(p, @"17"); IS(@"2028-12-28 17:05:09"); type(p, @"7"); IS(@"2028-12-28 17:07:09");
    p.minDate = AT(@"2028-12-20 00:00:00"); p.maxDate = AT(@"2029-01-05 00:00:00"); click(p, 8, 10); type(p, @"05"); IS(@"2028-12-20 00:00:00"); p.minDate = nil; p.maxDate = nil;
    /* the calendar: January 2027 starts on a Friday, and here weeks start on Monday */
    p.datePickerStyle = 1; p.datePickerElements = 0xe0; p.dateValue = AT(@"2027-01-15 08:05:00"); [p sizeToFit]; NSSize month = p.frame.size; CHECK(month.width > 150 && month.height > 140); p.calendar = ({ NSCalendar *c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; c.firstWeekday = 2; c; }); t->n = 0;
    click(p, 6 + 4 * 24 + 10, 24 + 16 + 5); IS(@"2027-01-01 08:05:00"); CHECK(t->n == 1); click(p, 6 + 10, 24 + 16 + 5); CHECK(t->n == 1); click(p, month.width - 10, 10); IS(@"2027-01-01 08:05:00"); click(p, 6 + 10, 24 + 16 + 5); IS(@"2027-02-01 08:05:00"); press(p, NSDownArrowFunctionKey); IS(@"2027-02-08 08:05:00");
    p.datePickerElements = 0x0c; [p sizeToFit]; p.dateValue = AT(@"2027-01-15 15:00:00"); click(p, 61 + 1, 61 + 45); IS(@"2027-01-15 15:30:00");   /* the long hand, to half past */
    w.contentView.needsDisplay = YES; [w display];
    puts(bad ? "DATEPICKER: FAILED" : "DATEPICKER OK"); return bad != 0;
} }
