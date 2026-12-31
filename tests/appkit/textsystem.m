/* A code editor's text system, made by the program: its storage, its layout manager (which draws more than the text), its container and view; colors kept
 * over the text, where lines are, lines that are not wrapped, two views of one text, and undo as one types. */
#import <Cocoa/Cocoa.h>
static int bad;
#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); bad++; } } while (0)
@interface NSLayoutManager (Calls)
- (void)addTemporaryAttribute:(NSString *)k value:(id)v forCharacterRange:(NSRange)r; - (void)removeTemporaryAttribute:(NSString *)k forCharacterRange:(NSRange)r;
- (id)temporaryAttribute:(NSString *)k atCharacterIndex:(NSUInteger)i longestEffectiveRange:(NSRangePointer)r inRange:(NSRange)in;
- (NSRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r; - (NSRect)extraLineFragmentRect; - (NSInteger)propertyForGlyphAtIndex:(NSUInteger)i;
- (NSRange)glyphRangeForBoundingRect:(NSRect)r inTextContainer:(NSTextContainer *)c; - (NSPoint)locationForGlyphAtIndex:(NSUInteger)g;
@end
@interface NSResponder (Calls) - (NSUndoManager *)undoManager; @end
@interface NSTextView (Calls) - (void)breakUndoCoalescing; - (BOOL)shouldChangeTextInRanges:(NSArray *)r replacementStrings:(NSArray *)s; @end
@interface Manager : NSLayoutManager { @public NSRange drawn; NSPoint at; } @end
@implementation Manager - (void)drawGlyphsForGlyphRange:(NSRange)r atPoint:(NSPoint)p { drawn = r; at = p; [super drawGlyphsForGlyphRange:r atPoint:p]; } @end
@interface NSRulerView : NSView - (instancetype)initWithScrollView:(NSScrollView *)s orientation:(NSUInteger)o; @end
@interface NSScrollView (Rulers) - (void)setHasVerticalRuler:(BOOL)f; - (void)setVerticalRulerView:(NSView *)v; - (void)setRulersVisible:(BOOL)f; @end
@interface Ruler : NSRulerView @end
@implementation Ruler - (CGFloat)requiredThickness { return 40; } @end
static NSBitmapImageRep *shot(NSView *v) { NSBitmapImageRep *b = [v bitmapImageRepForCachingDisplayInRect:v.bounds]; [v cacheDisplayInRect:v.bounds toBitmapImageRep:b]; return b; }
static int red(NSBitmapImageRep *b, NSRect r) { int n = 0; for (int y = (int)NSMinY(r); y < NSMaxY(r) && y < b.pixelsHigh; y++) for (int x = (int)NSMinX(r); x < NSMaxX(r) && x < b.pixelsWide; x++) { NSColor *c = [b colorAtX:x y:y]; if (c.redComponent > c.greenComponent + .4 && c.redComponent > c.blueComponent + .4) n++; } return n; }

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; NSFont *mono = [NSFont userFixedPitchFontOfSize:13]; NSColor *r = [NSColor colorWithSRGBRed:1 green:0 blue:0 alpha:1];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    NSTextStorage *s = [[NSTextStorage alloc] init]; Manager *m = [[Manager alloc] init]; [s addLayoutManager:m]; NSTextContainer *c = [[NSTextContainer alloc] initWithSize:NSMakeSize(400, 1e7)]; c.widthTracksTextView = YES; [m addTextContainer:c];
    NSTextView *v = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) textContainer:c]; v.font = mono; v.allowsUndo = YES; v.backgroundColor = [NSColor whiteColor]; [w.contentView addSubview:v]; [w makeFirstResponder:v];
    CHECK(v.textStorage == s && v.layoutManager == m && v.textContainer == c && c.textView == v);

    /* typing is undone in one step, a new line starts another, and so does a click */
    NSUndoManager *u = v.undoManager; CHECK(u && !u.canUndo);
    for (NSString *k in @[@"o", @"n", @"e", @"\n", @"t", @"w", @"x"]) [v insertText:k]; [v doCommandBySelector:@selector(deleteBackward:)]; [v insertText:@"o"]; CHECK([v.string isEqualToString:@"one\ntwo"]);
    int steps = 0; while (u.canUndo && steps < 20) { [u undo]; steps++; } CHECK(v.string.length == 0 && steps < 7); while (u.canRedo) [u redo]; CHECK([v.string isEqualToString:@"one\ntwo"]);
    v.selectedRange = NSMakeRange(0, 3); [v insertText:@"1"]; CHECK([v.string isEqualToString:@"1\ntwo"]); [u undo]; CHECK([v.string isEqualToString:@"one\ntwo"] && NSEqualRanges(v.selectedRange, NSMakeRange(0, 3)));
    /* two places at once, as a replace-all does */
    NSArray *at = @[[NSValue valueWithRange:NSMakeRange(0, 1)], [NSValue valueWithRange:NSMakeRange(6, 1)]]; CHECK([v shouldChangeTextInRanges:at replacementStrings:@[@"[0]", @"[0]"]]);
    [s beginEditing]; [s replaceCharactersInRange:NSMakeRange(6, 1) withString:@"[0]"]; [s replaceCharactersInRange:NSMakeRange(0, 1) withString:@"[0]"]; [s endEditing]; [v didChangeText]; CHECK([v.string isEqualToString:@"[0]ne\ntw[0]"]);
    [u undo]; CHECK([v.string isEqualToString:@"one\ntwo"]); [u redo]; CHECK([v.string isEqualToString:@"[0]ne\ntw[0]"]); [u undo];

    /* colors over the text: drawn, moved along with it, and not of the text itself */
    v.string = @"let x = 1\n"; [m addTemporaryAttribute:NSForegroundColorAttributeName value:r forCharacterRange:NSMakeRange(0, 3)]; NSRange got; CHECK([[m temporaryAttribute:NSForegroundColorAttributeName atCharacterIndex:1 longestEffectiveRange:&got inRange:NSMakeRange(0, 10)] isEqual:r] && NSEqualRanges(got, NSMakeRange(0, 3)));
    CHECK(![[s attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL] isEqual:r]); NSRect word = [m boundingRectForGlyphRange:NSMakeRange(0, 3) inTextContainer:c]; CHECK(red(shot(v), word) > 5); CHECK(NSEqualRanges(m->drawn, NSMakeRange(0, 10)) && NSEqualPoints(m->at, NSZeroPoint));
    [s replaceCharactersInRange:NSMakeRange(0, 0) withString:@"  "]; CHECK(![m temporaryAttribute:NSForegroundColorAttributeName atCharacterIndex:1 longestEffectiveRange:NULL inRange:NSMakeRange(0, 12)] && [m temporaryAttribute:NSForegroundColorAttributeName atCharacterIndex:4 longestEffectiveRange:NULL inRange:NSMakeRange(0, 12)]);
    [m removeTemporaryAttribute:NSForegroundColorAttributeName forCharacterRange:NSMakeRange(0, 12)]; CHECK(red(shot(v), v.bounds) == 0);
    /* every way to change the storage is seen */
    NSRect was = [m boundingRectForGlyphRange:NSMakeRange(0, 2) inTextContainer:c]; [s addAttribute:NSFontAttributeName value:[NSFont userFixedPitchFontOfSize:26] range:NSMakeRange(0, 2)]; CHECK(NSWidth([m boundingRectForGlyphRange:NSMakeRange(0, 2) inTextContainer:c]) > 1.5 * NSWidth(was));
    [s.mutableString appendString:@"more"]; CHECK([m glyphRangeForTextContainer:c].length == 16 && NSEqualRects([m extraLineFragmentRect], NSZeroRect)); [s setAttributedString:[[NSAttributedString alloc] initWithString:@"a\tb\n" attributes:@{NSFontAttributeName: mono}]];
    CHECK([m propertyForGlyphAtIndex:1] == 2 && [m propertyForGlyphAtIndex:0] == 0 && NSMinY([m extraLineFragmentRect]) >= NSMaxY([m lineFragmentRectForGlyphAtIndex:0 effectiveRange:NULL]) - .01);

    /* the view and its layout manager agree on where things are, in a long text too, and only what is in sight is drawn */
    NSMutableString *long_ = [NSMutableString string]; for (int i = 0; i < 3000; i++) [long_ appendFormat:@"line %d\n", i]; v.string = long_; CHECK(v.frame.size.height > 3000 * 10);
    NSRange line; NSRect l = [m lineFragmentRectForGlyphAtIndex:[long_ rangeOfString:@"line 2000"].location + 5 effectiveRange:&line]; CHECK([[long_ substringWithRange:line] isEqualToString:@"line 2000\n"]);
    CHECK(NSLocationInRange([v characterIndexForInsertionAtPoint:NSMakePoint(20, NSMidY(l))], line)); CHECK(NSEqualRanges([m glyphRangeForBoundingRect:NSInsetRect(l, 0, 2) inTextContainer:c], line));
    NSDate *t0 = [NSDate date]; for (int i = 0; i < 20000; i++) [m lineFragmentRectForGlyphAtIndex:(NSUInteger)i effectiveRange:NULL]; CHECK(-t0.timeIntervalSinceNow < 2);

    /* without wrapping, the view is as wide as its longest line */
    v.horizontallyResizable = YES; c.widthTracksTextView = NO; c.size = NSMakeSize(1e7, 1e7); v.string = [@"" stringByPaddingToLength:300 withString:@"wide " startingAtIndex:0]; [m lineFragmentRectForGlyphAtIndex:0 effectiveRange:&line]; CHECK(line.length == 300 && v.frame.size.width > 1500);
    /* two views of the same text */
    Manager *m2 = [[Manager alloc] init]; NSTextContainer *c2 = [[NSTextContainer alloc] initWithSize:NSMakeSize(100, 1e7)]; c2.widthTracksTextView = YES; [m2 addTextContainer:c2]; NSTextView *v2 = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 100, 50) textContainer:c2];
    [s addLayoutManager:m2]; CHECK(v2.textStorage == s); [v2 insertText:@"!" replacementRange:NSMakeRange(0, 0)]; CHECK([v.string hasPrefix:@"!wide"]); [m2 lineFragmentRectForGlyphAtIndex:0 effectiveRange:&line]; CHECK(line.length < 30);
    [s removeLayoutManager:m2]; CHECK(s.layoutManagers.count == 1);
    /* line numbers: a ruler of the program's own beside the text, which leaves it room */
    Ruler *numbers = [[Ruler alloc] initWithScrollView:nil orientation:1]; NSScrollView *sv = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)]; NSTextView *inside = [[NSTextView alloc] initWithFrame:NSZeroRect]; sv.documentView = inside;
    [sv setHasVerticalRuler:YES]; [sv setVerticalRulerView:numbers]; [sv setRulersVisible:YES]; CHECK(NSEqualRects(sv.contentView.frame, NSMakeRect(40, 0, 260, 100)) && NSEqualRects(numbers.frame, NSMakeRect(0, 0, 40, 100)));
    [sv setRulersVisible:NO]; CHECK(NSEqualRects(sv.contentView.frame, sv.bounds) && inside.frame.size.height >= 100);
    /* the actions of a panel go on to the main window; its controller's content is its window's */
    NSPanel *p = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 50, 50) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; CHECK(![p canBecomeMainWindow] && [w canBecomeMainWindow]);
    NSViewController *vc = [[NSViewController alloc] init]; vc.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)]; p.contentViewController = vc; CHECK([[NSWindowController alloc] initWithWindow:p].contentViewController == vc);
    NSView *flat = [[NSView alloc] init]; flat.frame = NSMakeRect(5, 5, -3, 4); CHECK(flat.frame.size.width == 0);
    puts(bad ? "TEXT SYSTEM FAIL" : "TEXT SYSTEM OK"); return bad != 0;
} }
