#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
@interface NSLayoutManager (T)
- (NSRect)lineFragmentUsedRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r;
- (NSPoint)locationForGlyphAtIndex:(NSUInteger)g;
@end
/* an edited view must be laid out as a new one with the same text */
static NSString *sig(NSTextView *v) {
    NSLayoutManager *l = v.layoutManager;
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < v.textStorage.length;) {
        NSRange r;
        NSRect f = [l lineFragmentUsedRectForGlyphAtIndex:i effectiveRange:&r];
        [o appendFormat:@"%lu+%lu %.2f %.2f %.2f %.2f %.2f|", r.location, r.length, f.origin.x, f.origin.y, f.size.width, f.size.height,
                        [l locationForGlyphAtIndex:i].x +
                            [l boundingRectForGlyphRange:NSMakeRange(i, MIN(3, r.length)) inTextContainer:v.textContainer].size.width];
        if (!r.length) break;
        i = NSMaxRange(r);
    }
    return o;
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        srand(7);
        NSTextView *v = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 160, 200)];
        NSTextView *w = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 160, 200)];
        NSMutableString *s = [NSMutableString string];
        for (int i = 0; i < 40; i++) [s appendFormat:@"%d some words that go on for more than a line\r\n\tx\n\n", i];
        v.string = s;
        NSArray *ins = @[ @"a", @"\n", @"\r", @"word and word and word ", @"", @"one\ntwo\r\nthree", @"\t", @"日本語" ];
        NSMutableParagraphStyle *c = [[NSMutableParagraphStyle alloc] init];
        c.alignment = NSTextAlignmentCenter;
        c.paragraphSpacing = 5;
        int bad = 0;
        for (int k = 0; k < 400 && !bad; k++) @autoreleasepool {
                NSUInteger n = v.textStorage.length;
                NSUInteger a = rand() % (n + 1), w_ = rand() % (k % 20 ? 6 : 200), len = MIN(n - a, w_);
                if (k % 5 == 4 && len) {
                    [v.textStorage
                        addAttributes:k % 2 ? @{NSFontAttributeName : [NSFont boldSystemFontOfSize:10 + rand() % 9]} : @{NSParagraphStyleAttributeName : c}
                                range:NSMakeRange(a, len)];
                } else if (k % 50 == 49) {
                    for (int q = 0; q < 300; q++) [v.textStorage replaceCharactersInRange:NSMakeRange(a, 0) withString:@"pasted \n"];
                } else
                    [v.textStorage replaceCharactersInRange:NSMakeRange(a, len) withString:ins[rand() % ins.count]];
                if (k % 50 == 48) v.string = s;
                [w.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:@""]];
                (void)sig(w);
                [w.textStorage setAttributedString:v.textStorage];
                NSString *x = sig(v), *y = sig(w);
                if (![x isEqual:y]) {
                    bad = 1;
                    NSUInteger i = 0;
                    while (i < x.length && i < y.length && [x characterAtIndex:i] == [y characterAtIndex:i]) i++;
                    i = i > 60 ? i - 60 : 0;
                    printf("step %d differs\n%s\n%s\n", k, [x substringWithRange:NSMakeRange(i, MIN(160, x.length - i))].UTF8String,
                           [y substringWithRange:NSMakeRange(i, MIN(160, y.length - i))].UTF8String);
                }
            }
        printf(bad ? "RELAYOUT BAD\n" : "RELAYOUT OK\n");
        return bad;
    }
}
