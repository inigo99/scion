/* editing.m — what code editors ask of a text view and the views around it beyond typing: paragraphs, words, granular selections, writing direction, insets. */
#import "internal.h"
#import <objc/runtime.h>
#define KEPT_ID(type, get, set) - (type)get { return objc_getAssociatedObject(self, @selector(get)); } - (void)set:(type)v { objc_setAssociatedObject(self, @selector(get), v, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
#define KEPT_NUMBER(type, get, set, dflt) - (type)get { NSNumber *n = objc_getAssociatedObject(self, @selector(get)); return n ? (type)n.doubleValue : (type)(dflt); } - (void)set:(type)v { objc_setAssociatedObject(self, @selector(get), @(v), OBJC_ASSOCIATION_RETAIN_NONATOMIC); }

@interface NSWindow (ScionScreen) - (NSRect)convertRectFromScreen:(NSRect)r; @end
@interface NSTextView (ScionMoves) - (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a; - (void)_mwMove:(NSUInteger)i extend:(BOOL)x; - (NSUInteger)_mwHead; - (void)_mwDeleteTo:(NSUInteger)i; @end
@implementation NSTextView (ScionEditing)
KEPT_NUMBER(NSInteger, layoutOrientation, setLayoutOrientation, 0) KEPT_NUMBER(NSInteger, baseWritingDirection, setBaseWritingDirection, -1) KEPT_NUMBER(NSUInteger, selectionGranularity, setSelectionGranularity, 0)   /* ponytail: kept; text is laid out across */
- (void)changeLayoutOrientation:(id)s { } - (void)setBaseWritingDirection:(NSInteger)d range:(NSRange)r { }
- (id)textLayoutManager { return nil; } - (id)textContentStorage { return nil; }   /* the older text system, as documented: a program uses its layout manager */
- (void)setNeedsDisplayInRect:(NSRect)r avoidAdditionalLayout:(BOOL)f { [self setNeedsDisplayInRect:r]; }
- (NSRange)rangeForUserTextChange { return self.isEditable ? self.selectedRange : NSMakeRange(NSNotFound, 0); } - (NSArray *)rangesForUserTextChange { return self.isEditable ? self.selectedRanges : nil; }
- (NSRange)rangeForUserCharacterAttributeChange { return self.isEditable && self.richText ? self.selectedRange : NSMakeRange(NSNotFound, 0); } - (NSRange)rangeForUserParagraphAttributeChange { return self.isEditable && self.richText ? [self.string paragraphRangeForRange:self.selectedRange] : NSMakeRange(NSNotFound, 0); }
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)r actualRange:(NSRangePointer)a { r = NSIntersectionRange(r, NSMakeRange(0, self.textStorage.length)); if (a) *a = r; return r.length ? [self.textStorage attributedSubstringFromRange:r] : nil; }
- (NSArray *)validAttributesForMarkedText { return @[]; } - (NSUInteger)characterIndexForPoint:(NSPoint)p { return [self characterIndexForInsertionAtPoint:[self convertPoint:[self.window convertRectFromScreen:NSMakeRect(p.x, p.y, 0, 0)].origin fromView:nil]]; }
/* a selection grown to whole words (1) or paragraphs (2) */
- (NSRange)selectionRangeForProposedRange:(NSRange)r granularity:(NSUInteger)g {
    NSString *s = self.string; r = NSIntersectionRange(r, NSMakeRange(0, s.length)).length ? NSIntersectionRange(r, NSMakeRange(0, s.length)) : NSMakeRange(MIN(r.location, s.length), 0); if (g == 2) return [s paragraphRangeForRange:r]; if (g != 1 || !s.length) return r;
    NSCharacterSet *w = [NSCharacterSet alphanumericCharacterSet]; NSUInteger a = r.location, b = NSMaxRange(r); while (a > 0 && [w characterIsMember:[s characterAtIndex:a - 1]]) a--; while (b < s.length && [w characterIsMember:[s characterAtIndex:b]]) b++; return NSMakeRange(a, b - a);
}
- (void)selectWord:(id)s { self.selectedRange = [self selectionRangeForProposedRange:self.selectedRange granularity:1]; } - (void)selectParagraph:(id)s { self.selectedRange = [self selectionRangeForProposedRange:self.selectedRange granularity:2]; }
- (void)centerSelectionInVisibleArea:(id)s {
    [self scrollRangeToVisible:self.selectedRange]; NSScrollView *v = self.enclosingScrollView; if (!v) return; NSRect scr = [self firstRectForCharacterRange:self.selectedRange actualRange:NULL], r = [self convertRect:[(NSWindow *)self.window convertRectFromScreen:scr] fromView:nil], b = v.contentView.bounds;
    [v.contentView scrollToPoint:NSMakePoint(b.origin.x, NSMidY(r) - b.size.height / 2)];
}
/* paragraphs: backward to the start of this one, or of the one before when there already */
- (NSUInteger)_from:(NSUInteger)i { return [self.string paragraphRangeForRange:NSMakeRange(MIN(i, self.string.length), 0)].location; }
- (NSUInteger)_to:(NSUInteger)i { NSString *s = self.string; NSUInteger e; [s getParagraphStart:NULL end:NULL contentsEnd:&e forRange:NSMakeRange(MIN(i, s.length), 0)]; return e; }
#define BOTH(name, where) - (void)name:(id)s { NSUInteger i = [self _mwHead]; [self _mwMove:(where) extend:NO]; } - (void)name##AndModifySelection:(id)s { NSUInteger i = [self _mwHead]; [self _mwMove:(where) extend:YES]; }
BOTH(moveToBeginningOfParagraph, [self _from:i]) BOTH(moveToEndOfParagraph, [self _to:i])
- (void)moveParagraphBackwardAndModifySelection:(id)s { NSUInteger i = [self _mwHead], a = [self _from:i]; [self _mwMove:a == i && i ? [self _from:i - 1] : a extend:YES]; }
- (void)moveParagraphForwardAndModifySelection:(id)s { NSUInteger i = [self _mwHead], a = [self _to:i]; [self _mwMove:a == i ? [self _to:i + 1] : a extend:YES]; }
- (void)deleteToBeginningOfParagraph:(id)s { [self _mwDeleteTo:[self _from:self.selectedRange.location]]; } - (void)deleteToEndOfParagraph:(id)s { [self _mwDeleteTo:[self _to:self.selectedRange.location]]; }
- (void)insertTabIgnoringFieldEditor:(id)s { [self insertText:@"\t"]; }
- (void)_mwCase:(NSString *(^)(NSString *))f { NSRange r = self.selectedRange; if (!r.length) r = [self selectionRangeForProposedRange:r granularity:1]; if (r.length) [self insertText:f([self.string substringWithRange:r]) replacementRange:r]; }
- (void)uppercaseWord:(id)s { [self _mwCase:^(NSString *t) { return t.uppercaseString; }]; } - (void)lowercaseWord:(id)s { [self _mwCase:^(NSString *t) { return t.lowercaseString; }]; } - (void)capitalizeWord:(id)s { [self _mwCase:^(NSString *t) { return t.capitalizedString; }]; }
- (void)transpose:(id)s {   /* the letters at both sides of the caret */
    NSUInteger i = self.selectedRange.location; if (self.selectedRange.length || !i || i >= self.string.length) return;
    NSString *a = [self.string substringWithRange:NSMakeRange(i - 1, 1)], *b = [self.string substringWithRange:NSMakeRange(i, 1)]; [self insertText:[b stringByAppendingString:a] replacementRange:NSMakeRange(i - 1, 2)];
}
- (void)_mwScroll:(CGFloat)d { NSClipView *c = self.enclosingScrollView.contentView; [c scrollToPoint:NSMakePoint(c.bounds.origin.x, c.bounds.origin.y + d)]; }
- (void)scrollLineUp:(id)s { [self _mwScroll:-[self.layoutManager defaultLineHeightForFont:self.font]]; } - (void)scrollLineDown:(id)s { [self _mwScroll:[self.layoutManager defaultLineHeightForFont:self.font]]; }
- (void)scrollPageUp:(id)s { [self _mwScroll:-self.enclosingScrollView.contentView.bounds.size.height]; } - (void)scrollPageDown:(id)s { [self _mwScroll:self.enclosingScrollView.contentView.bounds.size.height]; }
- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)i {
    SEL a = i.action; BOOL some = self.selectedRange.length > 0, e = self.isEditable;
    if (a == @selector(toggleContinuousSpellChecking:)) { if ([(id)i respondsToSelector:@selector(setState:)]) ((NSMenuItem *)i).state = self.isContinuousSpellCheckingEnabled; return e; } if (a == @selector(checkSpelling:) || a == @selector(showGuessPanel:)) return e; if (a == @selector(copy:)) return some; if (a == @selector(cut:) || a == @selector(delete:)) return some && e; if (a == @selector(paste:) || a == @selector(pasteAsPlainText:)) return e; return YES;
}
KEPT_ID(NSAttributedString *, placeholderAttributedString, setPlaceholderAttributedString)   /* (macOS has them without saying so, and programs set them by key) */
- (NSString *)placeholderString { return self.placeholderAttributedString.string; } - (void)setPlaceholderString:(NSString *)s { self.placeholderAttributedString = s ? [[[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName: self.font ?: [NSFont systemFontOfSize:12], NSForegroundColorAttributeName: [NSColor placeholderTextColor]}] autorelease] : nil; self.needsDisplay = YES; }
/* the pasteboard, by type */
- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)p type:(NSString *)t { NSString *s = [p stringForType:t]; if (!s) return NO; [self insertText:s replacementRange:[self rangeForUserTextChange]]; return YES; }
- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)p { return [self readSelectionFromPasteboard:p type:NSPasteboardTypeString]; }
- (void)insertCompletion:(NSString *)w forPartialWordRange:(NSRange)r movement:(NSInteger)m isFinal:(BOOL)f { if (f) [self insertText:w replacementRange:r]; } - (NSArray *)completionsForPartialWordRange:(NSRange)r indexOfSelectedItem:(NSInteger *)i { return @[]; }
- (void)fillBackgroundRectArray:(const NSRect *)a count:(NSUInteger)n forCharacterRange:(NSRange)r color:(NSColor *)c { [c set]; NSRectFillList(a, (NSInteger)n); }
@end

/* ---------------- the views around it. ponytail: insets are kept and not laid out (nothing here covers a scroll view's edges); no zoom */
@implementation NSClipView (ScionInsets) KEPT_NUMBER(BOOL, automaticallyAdjustsContentInsets, setAutomaticallyAdjustsContentInsets, YES)
- (NSEdgeInsets)contentInsets { NSValue *v = objc_getAssociatedObject(self, @selector(contentInsets)); NSEdgeInsets i = {0, 0, 0, 0}; [v getValue:&i]; return i; } - (void)setContentInsets:(NSEdgeInsets)i { objc_setAssociatedObject(self, @selector(contentInsets), [NSValue valueWithBytes:&i objCType:@encode(NSEdgeInsets)], OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
@end
@implementation NSScrollView (ScionZoom) KEPT_NUMBER(BOOL, allowsMagnification, setAllowsMagnification, NO) KEPT_NUMBER(CGFloat, maxMagnification, setMaxMagnification, 4) KEPT_NUMBER(CGFloat, minMagnification, setMinMagnification, .25)
- (CGFloat)magnification { return 1; } - (void)setMagnification:(CGFloat)m { } - (void)setMagnification:(CGFloat)m centeredAtPoint:(NSPoint)p { } - (void)magnifyToFitRect:(NSRect)r { [self.documentView scrollRectToVisible:r]; }
@end
@implementation NSFileManager (ScionCloud) - (id)ubiquityIdentityToken { return nil; } @end   /* no iCloud */
@implementation NSMenuItem (ScionLabel) KEPT_ID(NSString *, accessibilityTitle, setAccessibilityTitle) KEPT_ID(NSString *, accessibilityHelp, setAccessibilityHelp) @end
@implementation NSTextField (ScionLater) KEPT_NUMBER(BOOL, allowsExpansionToolTips, setAllowsExpansionToolTips, NO) KEPT_NUMBER(NSInteger, baseWritingDirection, setBaseWritingDirection, -1) @end
@implementation NSColor (ScionType) - (NSInteger)type { return 0; } @end
@implementation NSResponder (ScionRestoration) - (void)invalidateRestorableState { } @end
@implementation NSDocument (ScionRestoration) - (void)invalidateRestorableState { } - (void)unblockUserInteraction { } KEPT_ID(id, userActivity, setUserActivity) @end   /* windows are not restored, and a save is over when it returns */
@implementation NSPopUpButton (ScionLookup) - (NSInteger)indexOfItemWithRepresentedObject:(id)o { NSInteger i = 0; for (NSMenuItem *m in self.itemArray) { if (m.representedObject == o || [m.representedObject isEqual:o]) return i; i++; } return -1; } @end
@implementation NSView (ScionPixels) - (NSRect)centerScanRect:(NSRect)r { return NSIntegralRect(r); } @end
@implementation NSColor (ScionDevice) + (NSColor *)colorWithDeviceHue:(CGFloat)h saturation:(CGFloat)s brightness:(CGFloat)b alpha:(CGFloat)a { return [NSColor colorWithCalibratedHue:h saturation:s brightness:b alpha:a]; } @end
@implementation NSFontDescriptor (ScionDesign)   /* monospaced, or the system's own */
- (NSFontDescriptor *)fontDescriptorWithDesign:(NSString *)d { return [d isEqualToString:@"NSCTFontUIFontDesignMonospaced"] ? [NSFont monospacedSystemFontOfSize:self.pointSize > 0 ? self.pointSize : 13 weight:0].fontDescriptor : self; }
@end
@implementation NSWindow (ScionTabs) + (NSInteger)userTabbingPreference { return 0; } @end   /* never, as the windows here have no tabs */
