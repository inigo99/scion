/* NSSpellChecker and the marks of a text view. With no English dictionary in the system, only that every word is right then */
#import <AppKit/AppKit.h>
#include <stdio.h>
static int bad;
#define CHECK(...) do { if (!(__VA_ARGS__)) { bad++; printf("FAIL: line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface Spell : NSObject + (Spell *)sharedSpellChecker; + (NSInteger)uniqueSpellDocumentTag; - (NSArray *)availableLanguages; - (BOOL)setLanguage:(NSString *)l; - (NSRange)checkSpellingOfString:(NSString *)s startingAt:(NSInteger)i;
- (NSRange)checkSpellingOfString:(NSString *)s startingAt:(NSInteger)i language:(NSString *)l wrap:(BOOL)w inSpellDocumentWithTag:(NSInteger)t wordCount:(NSInteger *)n;
- (NSArray *)checkString:(NSString *)s range:(NSRange)r types:(uint64_t)t options:(NSDictionary *)o inSpellDocumentWithTag:(NSInteger)g orthography:(id *)or wordCount:(NSInteger *)n;
- (NSArray *)guessesForWordRange:(NSRange)r inString:(NSString *)s language:(NSString *)l inSpellDocumentWithTag:(NSInteger)t; - (void)learnWord:(NSString *)w; - (void)unlearnWord:(NSString *)w; - (void)ignoreWord:(NSString *)w inSpellDocumentWithTag:(NSInteger)t; @end
@interface NSObject (Kind) - (uint64_t)resultType; @end
@interface NSLayoutManager (Marks) - (id)temporaryAttribute:(NSString *)k atCharacterIndex:(NSUInteger)i effectiveRange:(NSRangePointer)r; @end
@interface NSTextView (Spelling) - (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a; - (void)checkSpelling:(id)s; - (NSMenu *)menuForEvent:(NSEvent *)e; @end
static NSString *wrong(Spell *k, NSString *s, NSInteger tag) { NSMutableArray *a = [NSMutableArray array]; for (NSTextCheckingResult *r in [k checkString:s range:NSMakeRange(0, s.length) types:2 options:nil inSpellDocumentWithTag:tag orthography:NULL wordCount:NULL]) { CHECK([(id)r resultType] == 2); [a addObject:[s substringWithRange:r.range]]; } return [a componentsJoinedByString:@","]; }
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; Class c = NSClassFromString(@"NSSpellChecker"); Spell *k = [c sharedSpellChecker]; NSInteger tag = [c uniqueSpellDocumentTag], n = 0;
    CHECK([k checkSpellingOfString:@"" startingAt:0].location == NSNotFound); NSString *en = nil; for (NSString *l in k.availableLanguages) if ([l hasPrefix:@"en"]) en = l;
    if (!en || [k checkSpellingOfString:@"hello wrold" startingAt:0].location == NSNotFound) { printf("(no English dictionary here)\n"); CHECK(!wrong(k, @"hello wrold", tag).length); printf("%s\n", bad ? "SPELLING FAIL" : "SPELLING OK"); return bad != 0; }
    CHECK([k setLanguage:@"en"] && ![k setLanguage:@"xx_XX"]); NSRange r = [k checkSpellingOfString:@"hello wrold again" startingAt:0 language:nil wrap:NO inSpellDocumentWithTag:tag wordCount:&n]; CHECK(NSEqualRanges(r, NSMakeRange(6, 5)) && n == 3);
    CHECK([k checkSpellingOfString:@"wrold is round" startingAt:6 language:nil wrap:NO inSpellDocumentWithTag:tag wordCount:NULL].location == NSNotFound && [k checkSpellingOfString:@"wrold is round" startingAt:6].location == 0);
    CHECK([[k guessesForWordRange:NSMakeRange(0, 5) inString:@"wrold" language:nil inSpellDocumentWithTag:tag] containsObject:@"world"]);
    /* what is no prose is let alone */
    NSString *s = @"It doesn't, or doesn\u2019t: see https://exmaple.org/abcdx, wrld.example, my_varx, camelCase, x86abc, me@exmaple.org and /usr/lcoal. Teh end."; CHECK([wrong(k, s, tag) isEqual:@"Teh"]);
    [k ignoreWord:@"Teh" inSpellDocumentWithTag:tag]; CHECK(!wrong(k, s, tag).length && [wrong(k, s, tag + 100) isEqual:@"Teh"]); [k learnWord:@"wrold"]; CHECK(!wrong(k, @"wrold", 0).length); [k unlearnWord:@"wrold"]; CHECK(wrong(k, @"wrold", 0).length);
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; NSTextView *t = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)]; [w.contentView addSubview:t]; [w makeKeyAndOrderFront:nil]; [w makeFirstResponder:t];
    t.continuousSpellCheckingEnabled = YES; [t insertText:@"a wrold of helo" replacementRange:NSMakeRange(0, 0)]; [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.8]];
    #define MARK(i) [[t.layoutManager temporaryAttribute:@"NSSpellingState" atCharacterIndex:i effectiveRange:NULL] intValue]
    CHECK(MARK(3) && !MARK(0) && !MARK(8) && !MARK(12));   /* helo: still being typed */
    [t insertText:@" " replacementRange:NSMakeRange(15, 0)]; [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.8]]; CHECK(MARK(3) && MARK(12));
    t.selectedRange = NSMakeRange(0, 0); [t checkSpelling:nil]; CHECK(NSEqualRanges(t.selectedRange, NSMakeRange(2, 5)));
    NSPoint p = [w convertPointFromScreen:[t firstRectForCharacterRange:NSMakeRange(3, 1) actualRange:NULL].origin]; NSMenu *m = [t menuForEvent:[NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:NSMakePoint(p.x + 2, p.y + 4) modifierFlags:0 timestamp:0 windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]];
    NSInteger i = [m indexOfItemWithTitle:@"world"]; CHECK(i >= 0); if (i >= 0) { [NSApp sendAction:[m itemAtIndex:i].action to:[m itemAtIndex:i].target from:[m itemAtIndex:i]]; CHECK([t.string isEqual:@"a world of helo "]); }
    t.continuousSpellCheckingEnabled = NO; CHECK(!MARK(12));
    printf("%s\n", bad ? "SPELLING FAIL" : "SPELLING OK"); return bad != 0;
} }
