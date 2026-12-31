/* layoutmanager.m — NSLayoutManager: where each glyph is, the attributes kept over the text (syntax colors, found words) and drawing it. The lines
 * are those of the text view when there is one, so that both agree. One glyph per UTF-16 unit, as the rest of scion counts them.
 * ponytail: a text is laid out whole after each change (fast enough for some thousands of lines), and the delegate is not asked about glyphs or lines. */
#import "internal.h"
#import <CoreText/CoreText.h>
#import <objc/runtime.h>

@interface NSTextStorage (ScionSerial) - (uint64_t)_mwSerial; @end
@interface NSLayoutManager (ScionShown) - (NSAttributedString *)_mwShown; - (NSTextView *)firstTextView; @end
@interface NSTextView (ScionLayout) - (_MWTextLayout *)_mwLayoutNow; - (void)_mwLayout; @end
struct mw_frag { NSRange range; NSRect rect, used; CGFloat baseline; };
@interface _MWLines : NSObject { @public NSArray *lines; struct mw_frag *f; NSUInteger n; CGFloat pad; _MWTextLayout *of; } @end
@implementation _MWLines - (void)dealloc { [lines release]; free(f); [super dealloc]; } @end
@interface _MWOver : NSObject { @public NSMutableAttributedString *text; uint64_t serial; _MWTextLayout *layout; uint64_t of; CGFloat width; } @end   /* what a layout manager keeps */
@implementation _MWOver - (void)dealloc { [text release]; [layout release]; [super dealloc]; } @end

static _MWOver *over(NSLayoutManager *m) { static char k; _MWOver *o = objc_getAssociatedObject(m, &k); if (!o) { o = [[[_MWOver alloc] init] autorelease]; objc_setAssociatedObject(m, &k, o, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } return o; }
static _MWTextLayout *layout_of(NSLayoutManager *m, NSTextContainer *c) {
    if (!c) c = m.textContainers.firstObject;
    if (c.textView.layoutManager == m) return [c.textView _mwLayoutNow];
    _MWOver *o = over(m); uint64_t s = [m.textStorage _mwSerial] + o->serial * 0x100000000ull; CGFloat w = c && c.size.width < 1e6 && c.size.width > 0 ? MAX(c.size.width - 2 * c.lineFragmentPadding, 1) : 0;
    if (!o->layout || o->of != s || o->width != w) { [o->layout release]; o->layout = [mw_text_layout([m _mwShown], w) retain]; o->of = s; o->width = w; }
    return o->layout;
}
static _MWLines *lines_of(NSLayoutManager *m, NSTextContainer *c) {
    static char k; if (!c) c = m.textContainers.firstObject; _MWTextLayout *t = layout_of(m, c); CGFloat pad = c ? c.lineFragmentPadding : 0;
    _MWLines *l = objc_getAssociatedObject(t, &k); if (l && l->pad == pad) return l;
    l = [[[_MWLines alloc] init] autorelease]; l->lines = [t->lines retain]; l->n = t->lines.count; l->pad = pad; l->of = t; l->f = calloc(l->n + 1, sizeof *l->f);
    CGFloat w = c && c.size.width < 1e6 ? c.size.width : 0;
    for (NSUInteger i = 0; i < l->n; i++) {
        CGFloat a, d, g; double lw = CTLineGetTypographicBounds((CTLineRef)l->lines[i], &a, &d, &g); CFRange r = CTLineGetStringRange((CTLineRef)l->lines[i]);
        CGFloat y = t->base[i] - a, h; if (i + 1 < l->n) { CGFloat na; CTLineGetTypographicBounds((CTLineRef)l->lines[i + 1], &na, NULL, NULL); h = t->base[i + 1] - na - y; } else h = i && fabs(l->f[i - 1].baseline - a) < .01 && l->f[i - 1].range.length ? MAX(a + d + g, l->f[i - 1].rect.size.height) : a + d + g;   /* as high as those before it, with their spacing */
        l->f[i] = (struct mw_frag){NSMakeRange((NSUInteger)r.location, (NSUInteger)r.length), NSMakeRect(0, y, w > 0 ? w : lw + 2 * pad, h), NSMakeRect(t->x[i], y, lw + 2 * pad, h), a};
    }
    objc_setAssociatedObject(t, &k, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return l;
}
/* the line of a glyph: they are in order */
static NSUInteger line_at(_MWLines *l, NSUInteger g) { NSUInteger a = 0, b = l->n; while (a < b) { NSUInteger m = (a + b) / 2; if (g < NSMaxRange(l->f[m].range)) b = m; else a = m + 1; } return a < l->n ? a : l->n ? l->n - 1 : NSNotFound; }
static NSUInteger line_down(_MWLines *l, CGFloat y) { NSUInteger a = 0, b = l->n; while (a < b) { NSUInteger m = (a + b) / 2; if (y < NSMaxY(l->f[m].rect)) b = m; else a = m + 1; } return a < l->n ? a : l->n ? l->n - 1 : 0; }
static CGFloat x_of(_MWLines *l, NSUInteger i, NSUInteger g) { return l->pad + l->of->x[i] + CTLineGetOffsetForStringIndex((CTLineRef)l->lines[i], (CFIndex)g, NULL); }
#define EACH_LINE(l, r) for (NSUInteger i = (l)->n ? line_at(l, (r).location) : 0; i < (l)->n && ((l)->f[i].range.location < NSMaxRange(r)); i++)

@implementation NSLayoutManager (ScionGlyphs)
- (NSUInteger)glyphIndexForCharacterAtIndex:(NSUInteger)i { return i; }
- (NSUInteger)characterIndexForGlyphAtIndex:(NSUInteger)i { return i; }
- (NSRange)glyphRangeForCharacterRange:(NSRange)r actualCharacterRange:(NSRangePointer)a { if (a) *a = r; return r; }
- (NSRange)characterRangeForGlyphRange:(NSRange)r actualGlyphRange:(NSRangePointer)a { if (a) *a = r; return r; }
- (BOOL)isValidGlyphIndex:(NSUInteger)i { return i < self.textStorage.length; }
- (CGGlyph)CGGlyphAtIndex:(NSUInteger)i { return i < self.textStorage.length ? [self.textStorage.string characterAtIndex:i] : 0; }
- (NSInteger)propertyForGlyphAtIndex:(NSUInteger)i {   /* a control character, and white space that stretches */
    if (i >= self.textStorage.length) return 0; unichar c = [self.textStorage.string characterAtIndex:i]; return c == ' ' ? 4 : c < 0x20 || c == 0x7f || c == 0x85 || c == 0x2028 || c == 0x2029 ? 2 : 0;
}
- (NSUInteger)getGlyphsInRange:(NSRange)r glyphs:(CGGlyph *)g properties:(NSInteger *)p characterIndexes:(NSUInteger *)x bidiLevels:(unsigned char *)b {
    r = NSIntersectionRange(r, NSMakeRange(0, self.textStorage.length)); if (g && r.length) [self.textStorage.string getCharacters:g range:r];
    for (NSUInteger i = 0; i < r.length; i++) { if (p) p[i] = [self propertyForGlyphAtIndex:r.location + i]; if (x) x[i] = r.location + i; if (b) b[i] = 0; } return r.length;
}
- (NSRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r { _MWLines *l = lines_of(self, nil); NSUInteger i = line_at(l, g); if (i == NSNotFound) { if (r) *r = NSMakeRange(0, 0); return NSZeroRect; } if (r) *r = l->f[i].range; return l->f[i].rect; }
- (NSRect)lineFragmentRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r withoutAdditionalLayout:(BOOL)f { return [self lineFragmentRectForGlyphAtIndex:g effectiveRange:r]; }
- (NSRect)lineFragmentUsedRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r { _MWLines *l = lines_of(self, nil); NSUInteger i = line_at(l, g); if (i == NSNotFound) { if (r) *r = NSMakeRange(0, 0); return NSZeroRect; } if (r) *r = l->f[i].range; return l->f[i].used; }
- (NSRect)lineFragmentUsedRectForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r withoutAdditionalLayout:(BOOL)f { return [self lineFragmentUsedRectForGlyphAtIndex:g effectiveRange:r]; }
- (NSPoint)locationForGlyphAtIndex:(NSUInteger)g { _MWLines *l = lines_of(self, nil); NSUInteger i = line_at(l, g); return i == NSNotFound ? NSZeroPoint : NSMakePoint(x_of(l, i, g), l->f[i].baseline); }   /* (in its line) */
- (NSTextContainer *)textContainerForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r { if (r) *r = NSMakeRange(0, self.textStorage.length); return self.textContainers.firstObject; }
- (NSTextContainer *)textContainerForGlyphAtIndex:(NSUInteger)g effectiveRange:(NSRangePointer)r withoutAdditionalLayout:(BOOL)f { return [self textContainerForGlyphAtIndex:g effectiveRange:r]; }
- (NSRect)usedRectForTextContainer:(NSTextContainer *)c {
    _MWLines *l = lines_of(self, c); CGFloat w = 0; for (NSUInteger i = 0; i < l->n; i++) w = MAX(w, NSMaxX(l->f[i].used) - CTLineGetTrailingWhitespaceWidth((CTLineRef)l->lines[i]));
    NSRect x = [self extraLineFragmentRect]; return NSMakeRect(0, 0, ceil(MAX(w, 2 * l->pad)), ceil(MAX(l->n ? NSMaxY(l->f[l->n - 1].rect) : 0, NSMaxY(x))));
}
- (NSRect)boundingRectForGlyphRange:(NSRange)r inTextContainer:(NSTextContainer *)c {
    _MWLines *l = lines_of(self, c); NSRect u = NSZeroRect;
    if (!r.length && l->n) { NSUInteger i = line_at(l, r.location); return NSMakeRect(x_of(l, i, r.location), l->f[i].rect.origin.y, 0, l->f[i].rect.size.height); }
    EACH_LINE(l, r) {
        NSRange x = NSIntersectionRange(r, l->f[i].range); if (!x.length) continue;
        CGFloat a = x_of(l, i, x.location), b = x_of(l, i, NSMaxRange(x)); u = NSUnionRect(u, NSMakeRect(MIN(a, b), l->f[i].rect.origin.y, MAX(fabs(b - a), 0.01), l->f[i].rect.size.height));
    }
    return u;
}
- (void)enumerateEnclosingRectsForGlyphRange:(NSRange)r withinSelectedGlyphRange:(NSRange)sel inTextContainer:(NSTextContainer *)c usingBlock:(void (^)(NSRect, BOOL *))b {
    _MWLines *l = lines_of(self, c); BOOL stop = NO;
    EACH_LINE(l, r) {
        NSRange x = NSIntersectionRange(r, l->f[i].range); if (!x.length) continue;
        CGFloat p = x_of(l, i, x.location), q = x_of(l, i, NSMaxRange(x)); b(NSMakeRect(MIN(p, q), l->f[i].rect.origin.y, fabs(q - p), l->f[i].rect.size.height), &stop); if (stop) return;
    }
}
- (NSRect *)rectArrayForCharacterRange:(NSRange)r withinSelectedCharacterRange:(NSRange)sel inTextContainer:(NSTextContainer *)c rectCount:(NSUInteger *)n {
    NSMutableData *d = [NSMutableData data]; [self enumerateEnclosingRectsForGlyphRange:r withinSelectedGlyphRange:sel inTextContainer:c usingBlock:^(NSRect q, BOOL *stop) { [d appendBytes:&q length:sizeof q]; }];
    if (n) *n = d.length / sizeof(NSRect); return d.length ? d.mutableBytes : NULL;
}
- (NSRect *)rectArrayForGlyphRange:(NSRange)r withinSelectedGlyphRange:(NSRange)sel inTextContainer:(NSTextContainer *)c rectCount:(NSUInteger *)n { return [self rectArrayForCharacterRange:r withinSelectedCharacterRange:sel inTextContainer:c rectCount:n]; }
- (void)enumerateLineFragmentsForGlyphRange:(NSRange)r usingBlock:(void (^)(NSRect, NSRect, NSTextContainer *, NSRange, BOOL *))b {
    _MWLines *l = [[lines_of(self, nil) retain] autorelease]; BOOL stop = NO; NSTextContainer *c = self.textContainers.firstObject;
    EACH_LINE(l, r) if (NSIntersectionRange(r, l->f[i].range).length) { b(l->f[i].rect, l->f[i].used, c, l->f[i].range, &stop); if (stop) return; }
}
- (NSUInteger)getLineFragmentInsertionPointsForCharacterAtIndex:(NSUInteger)g alternatePositions:(BOOL)alt inDisplayOrder:(BOOL)o positions:(CGFloat *)p characterIndexes:(NSUInteger *)x {
    _MWLines *l = lines_of(self, nil); NSUInteger i = line_at(l, g); if (i == NSNotFound) return 0; NSRange r = l->f[i].range;
    for (NSUInteger k = 0; k < r.length; k++) { if (p) p[k] = x_of(l, i, r.location + k); if (x) x[k] = r.location + k; } return r.length;
}
- (NSUInteger)characterIndexForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c fractionOfDistanceBetweenInsertionPoints:(CGFloat *)frac {
    _MWLines *l = lines_of(self, c); if (frac) *frac = 0; if (!l->n) return 0;
    NSUInteger i = line_down(l, p.y); NSRange r = l->f[i].range; if (!r.length) return r.location;
    NSUInteger g = r.location, last = NSMaxRange(r) - 1;
    while (g < last && x_of(l, i, g + 1) <= p.x) g++;
    if (frac) { CGFloat a = x_of(l, i, g), b = x_of(l, i, g + 1); *frac = b > a ? MAX(0, MIN(1, (p.x - a) / (b - a))) : 0; }
    return g;
}
- (CGFloat)fractionOfDistanceThroughGlyphForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c { CGFloat f; [self characterIndexForPoint:p inTextContainer:c fractionOfDistanceBetweenInsertionPoints:&f]; return f; }
- (NSUInteger)glyphIndexForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c fractionOfDistanceThroughGlyph:(CGFloat *)f { return [self characterIndexForPoint:p inTextContainer:c fractionOfDistanceBetweenInsertionPoints:f]; }
- (NSUInteger)glyphIndexForPoint:(NSPoint)p inTextContainer:(NSTextContainer *)c { return [self characterIndexForPoint:p inTextContainer:c fractionOfDistanceBetweenInsertionPoints:NULL]; }
- (NSRange)glyphRangeForBoundingRect:(NSRect)b inTextContainer:(NSTextContainer *)c {
    _MWLines *l = lines_of(self, c); NSRange r = {0, 0};
    for (NSUInteger i = line_down(l, b.origin.y); i < l->n && l->f[i].rect.origin.y < NSMaxY(b); i++) if (NSMaxY(l->f[i].rect) > b.origin.y) r = r.length ? NSUnionRange(r, l->f[i].range) : l->f[i].range;
    return r;
}
- (NSRange)glyphRangeForBoundingRectWithoutAdditionalLayout:(NSRect)b inTextContainer:(NSTextContainer *)c { return [self glyphRangeForBoundingRect:b inTextContainer:c]; }
- (NSRect)extraLineFragmentRect {   /* the empty line after a last line break */
    NSString *s = self.textStorage.string; if (s.length && [s characterAtIndex:s.length - 1] != '\n') return NSZeroRect;
    _MWLines *l = lines_of(self, nil); struct mw_frag *e = l->n ? &l->f[l->n - 1] : NULL; NSFont *f = self.firstTextView.typingAttributes[NSFontAttributeName] ?: [NSFont systemFontOfSize:12];
    return NSMakeRect(0, e ? NSMaxY(e->rect) : 0, e ? e->rect.size.width : 2 * l->pad, e ? e->rect.size.height : [self defaultLineHeightForFont:f]);
}
- (NSRect)extraLineFragmentUsedRect { NSRect r = [self extraLineFragmentRect]; if (r.size.height > 0) r.size.width = 2 * self.textContainers.firstObject.lineFragmentPadding; return r; }
- (NSTextContainer *)extraLineFragmentTextContainer { return [self extraLineFragmentRect].size.height > 0 ? self.textContainers.firstObject : nil; }
- (void)setExtraLineFragmentRect:(NSRect)r usedRect:(NSRect)u textContainer:(NSTextContainer *)c { }
- (NSTextView *)firstTextView { return self.textContainers.firstObject.textView; }
- (NSAttributedString *)attributedString { return self.textStorage; }
- (id)delegate { return objc_getAssociatedObject(self, @selector(delegate)); } - (void)setDelegate:(id)d { objc_setAssociatedObject(self, @selector(delegate), d, OBJC_ASSOCIATION_ASSIGN); }
- (void)replaceTextStorage:(NSTextStorage *)n { NSTextStorage *s = self.textStorage; [self retain]; [s removeLayoutManager:self]; [n addLayoutManager:self]; [self release]; }

/* ---- the attributes over the text: they color it and change no measure */
- (NSAttributedString *)_mwShown {
    NSTextStorage *s = self.textStorage; _MWOver *o = over(self); if (!s) return [[[NSAttributedString alloc] init] autorelease]; if (!o->text || o->text.length != s.length) return [[s copy] autorelease];
    NSMutableAttributedString *m = [[s mutableCopy] autorelease]; [m beginEditing];
    [o->text enumerateAttributesInRange:NSMakeRange(0, o->text.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *stop) { if (a.count) [m addAttributes:a range:r]; }]; [m endEditing]; return m;
}
- (uint64_t)_mwSerial { return over(self)->serial; }
- (void)_mwEdit:(NSRange)r change:(NSInteger)d {
    _MWOver *o = over(self); if (!o->text) return; NSInteger n = (NSInteger)r.length + d;
    if (n < 0 || NSMaxRange(r) > o->text.length) { [o->text release]; o->text = nil; o->serial++; return; }
    if (!d) return; NSUInteger end = NSMaxRange(r); NSDictionary *before = r.location ? [o->text attributesAtIndex:r.location - 1 effectiveRange:NULL] : nil, *after = end < o->text.length ? [o->text attributesAtIndex:end effectiveRange:NULL] : nil;   /* what is typed amid a colored word is of it */
    NSAttributedString *t = [[NSAttributedString alloc] initWithString:[@"" stringByPaddingToLength:(NSUInteger)n withString:@" " startingAtIndex:0] attributes:[before isEqual:after] ? before : @{}]; [o->text replaceCharactersInRange:r withAttributedString:t]; [t release]; o->serial++;
}
- (NSMutableAttributedString *)_mwOver:(NSRange *)r {
    NSUInteger n = self.textStorage.length; *r = NSIntersectionRange(*r, NSMakeRange(0, n)); if (!r->length) return nil; _MWOver *o = over(self);
    if (!o->text || o->text.length != n) { [o->text release]; o->text = [[NSMutableAttributedString alloc] initWithString:[@"" stringByPaddingToLength:n withString:@" " startingAtIndex:0]]; }
    o->serial++; [self invalidateDisplayForCharacterRange:*r]; return o->text;
}
- (void)addTemporaryAttributes:(NSDictionary *)a forCharacterRange:(NSRange)r { [[self _mwOver:&r] addAttributes:a range:r]; }
- (void)addTemporaryAttribute:(NSString *)k value:(id)v forCharacterRange:(NSRange)r { [[self _mwOver:&r] addAttribute:k value:v range:r]; }
- (void)setTemporaryAttributes:(NSDictionary *)a forCharacterRange:(NSRange)r { [[self _mwOver:&r] setAttributes:a ?: @{} range:r]; }
- (void)removeTemporaryAttribute:(NSString *)k forCharacterRange:(NSRange)r { if (over(self)->text) [[self _mwOver:&r] removeAttribute:k range:r]; }
- (NSDictionary *)temporaryAttributesAtCharacterIndex:(NSUInteger)i effectiveRange:(NSRangePointer)r { return [self temporaryAttributesAtCharacterIndex:i longestEffectiveRange:r inRange:NSMakeRange(0, self.textStorage.length)]; }
- (NSDictionary *)temporaryAttributesAtCharacterIndex:(NSUInteger)i longestEffectiveRange:(NSRangePointer)r inRange:(NSRange)in {
    NSAttributedString *t = over(self)->text; if (i < t.length && t.length == self.textStorage.length) return [t attributesAtIndex:i longestEffectiveRange:r inRange:in]; if (r) *r = in; return @{};
}
- (id)temporaryAttribute:(NSString *)k atCharacterIndex:(NSUInteger)i effectiveRange:(NSRangePointer)r { return [self temporaryAttribute:k atCharacterIndex:i longestEffectiveRange:r inRange:NSMakeRange(0, self.textStorage.length)]; }
- (id)temporaryAttribute:(NSString *)k atCharacterIndex:(NSUInteger)i longestEffectiveRange:(NSRangePointer)r inRange:(NSRange)in {
    NSAttributedString *t = over(self)->text; if (i < t.length && t.length == self.textStorage.length) return [t attribute:k atIndex:i longestEffectiveRange:r inRange:in]; if (r) *r = in; return nil;
}

/* ---- drawing: p is where the container is */
- (void)drawBackgroundForGlyphRange:(NSRange)r atPoint:(NSPoint)p { }   /* (a background color is drawn with its text) */
- (void)drawGlyphsForGlyphRange:(NSRange)r atPoint:(NSPoint)p { NSTextContainer *c = self.textContainers.firstObject; mw_text_layout_draw(layout_of(self, c), NSMakePoint(p.x + (c ? c.lineFragmentPadding : 0), p.y)); }
- (void)invalidateLayoutForCharacterRange:(NSRange)r actualCharacterRange:(NSRangePointer)a { if (a) *a = r; over(self)->serial++; [self.firstTextView _mwLayout]; }
- (void)invalidateGlyphsForCharacterRange:(NSRange)r changeInLength:(NSInteger)d actualCharacterRange:(NSRangePointer)a { if (a) *a = r; over(self)->serial++; [self.firstTextView _mwLayout]; }
- (void)invalidateDisplayForCharacterRange:(NSRange)r { self.firstTextView.needsDisplay = YES; } - (void)invalidateDisplayForGlyphRange:(NSRange)r { self.firstTextView.needsDisplay = YES; }
- (void)ensureLayoutForCharacterRange:(NSRange)r { } - (void)ensureLayoutForGlyphRange:(NSRange)r { } - (void)ensureLayoutForBoundingRect:(NSRect)r inTextContainer:(NSTextContainer *)c { } - (void)ensureGlyphsForCharacterRange:(NSRange)r { } - (void)ensureGlyphsForGlyphRange:(NSRange)r { }
- (BOOL)backgroundLayoutEnabled { return YES; } - (void)setBackgroundLayoutEnabled:(BOOL)f { } - (BOOL)hasNonContiguousLayout { return NO; }
- (NSUInteger)firstUnlaidCharacterIndex { return self.textStorage.length; } - (NSUInteger)firstUnlaidGlyphIndex { return self.textStorage.length; }
@end
