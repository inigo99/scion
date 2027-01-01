/* spell.m — NSSpellChecker over the system's dictionaries (UI_SPELL, src/spell.h), and the text view that marks what is wrong as it is typed.
 * With no dictionary every word is right. Words learned are kept for all apps in ~/Library/Spelling/LocalDictionary, as on a Mac.
 * ponytail: no grammar, no correcting by itself; the "Spelling and Grammar" panel is the next wrong word, selected, and its menu. */
#import "internal.h"

NSString *const NSSpellingStateAttributeName = @"NSSpellingState";
enum { SPELLING = 1 << 1, CORRECTION = 1 << 9, REPLACEMENT = 1 << 8 };   /* NSTextCheckingType */
@interface NSTextCheckingResult (MWOne) - (NSRange)range; @end
@interface _MWTextResult : NSTextCheckingResult { @public NSRange at; uint64_t type; NSString *with; } @end
@implementation _MWTextResult
- (void)dealloc { [with release]; [super dealloc]; } - (NSRange)range { return at; } - (uint64_t)resultType { return type; } - (NSString *)replacementString { return with; } - (NSUInteger)numberOfRanges { return 1; }
- (NSRange)rangeAtIndex:(NSUInteger)i { return at; } - (NSString *)description { return [NSString stringWithFormat:@"<NSTextCheckingResult: %p>{%lu, %lu} type %llu", self, (unsigned long)at.location, (unsigned long)at.length, type]; }
- (NSTextCheckingResult *)resultByAdjustingRangesWithOffset:(NSInteger)o { _MWTextResult *t = [[[_MWTextResult alloc] init] autorelease]; t->at = NSMakeRange((NSUInteger)((NSInteger)at.location + o), at.length); t->type = type; t->with = [with retain]; return t; }
@end
static NSTextCheckingResult *result(uint64_t type, NSRange r, NSString *with) { _MWTextResult *t = [[[_MWTextResult alloc] init] autorelease]; t->at = r; t->type = type; t->with = [with copy]; return t; }
@implementation NSTextCheckingResult (ScionSpelling)
+ (NSTextCheckingResult *)spellCheckingResultWithRange:(NSRange)r { return result(SPELLING, r, nil); }
+ (NSTextCheckingResult *)replacementCheckingResultWithRange:(NSRange)r replacementString:(NSString *)s { return result(REPLACEMENT, r, s); }
+ (NSTextCheckingResult *)correctionCheckingResultWithRange:(NSRange)r replacementString:(NSString *)s { return result(CORRECTION, r, s); }
@end

@interface NSSpellChecker : NSObject { NSMutableDictionary *_ignored, *_known; NSMutableSet *_learned; NSArray *_all; NSPanel *_panel; } @property (readonly, copy) NSString *language; @property BOOL automaticallyIdentifiesLanguages; @end
@implementation NSSpellChecker
+ (instancetype)sharedSpellChecker { static id s; @synchronized (self) { if (!s) s = [[self alloc] init]; } return s; } + (BOOL)sharedSpellCheckerExists { return YES; } + (NSInteger)uniqueSpellDocumentTag { static NSInteger t; return ++t; }
+ (BOOL)isAutomaticTextReplacementEnabled { return NO; } + (BOOL)isAutomaticSpellingCorrectionEnabled { return NO; } + (BOOL)isAutomaticQuoteSubstitutionEnabled { return NO; } + (BOOL)isAutomaticDashSubstitutionEnabled { return NO; }
- (NSString *)_mwFile { return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Spelling/LocalDictionary"]; }
- (NSArray *)_mwAsk:(int)op language:(NSString *)l word:(NSString *)w {
    char b[8192]; if (ui(UI_SPELL, op, (uint64_t)[l UTF8String], (uint64_t)[w UTF8String], (uint64_t)b, sizeof b) <= 0) return @[];
    NSMutableArray *a = [NSMutableArray array]; for (NSString *s in [[NSString stringWithUTF8String:b] ?: @"" componentsSeparatedByString:@"\n"]) if (s.length) [a addObject:s]; return a;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _ignored = [[NSMutableDictionary alloc] init]; _known = [[NSMutableDictionary alloc] init]; _learned = [[NSMutableSet alloc] init]; _all = [[self _mwAsk:UI_SPELL_LANGUAGES language:@"" word:@""] retain]; _automaticallyIdentifiesLanguages = YES;
    for (NSString *w in [[NSString stringWithContentsOfFile:[self _mwFile] encoding:NSUTF8StringEncoding error:NULL] componentsSeparatedByString:@"\n"]) if (w.length) [_learned addObject:w];
    _language = [[self userPreferredLanguages].firstObject ?: @"en" copy]; return self;
}
- (NSArray *)availableLanguages { return _all.count ? _all : @[@"en"]; }
static NSString *plain(NSString *l) { return [l stringByReplacingOccurrencesOfString:@"-" withString:@"_"]; }
/* the dictionary for a language: that of its region, else any of it */
- (NSString *)_mwDictionary:(NSString *)l {
    l = plain(l); NSString *code = [l componentsSeparatedByString:@"_"].firstObject, *near = nil; if (!code.length) return nil;
    for (NSString *d in _all) { NSString *p = plain(d); if ([p caseInsensitiveCompare:l] == NSOrderedSame) return d; if ([p isEqualToString:[code stringByAppendingFormat:@"_%@", code.uppercaseString]] || ([p isEqualToString:@"en_US"] && [code isEqualToString:@"en"])) near = d; else if (!near && [[p componentsSeparatedByString:@"_"].firstObject isEqualToString:code]) near = d; }
    return near;
}
- (NSArray *)userPreferredLanguages {   /* the user's that have a dictionary, and English, which is in most texts about computers */
    NSMutableArray *a = [NSMutableArray array]; for (NSString *l in [[NSLocale preferredLanguages] arrayByAddingObject:@"en"]) { NSString *d = [self _mwDictionary:l]; if (d && ![a containsObject:d]) [a addObject:d]; } return a;
}
- (BOOL)setLanguage:(NSString *)l { NSString *d = [self _mwDictionary:l]; if (!d && _all.count) return NO; [_language release]; _language = [d ?: l copy]; _automaticallyIdentifiesLanguages = NO; return YES; }
- (BOOL)_mwRight:(NSString *)w in:(NSString *)l {
    if (!l) return YES; NSString *k = [NSString stringWithFormat:@"%@ %@", l, w]; NSNumber *n; @synchronized (self) { n = [[_known[k] retain] autorelease]; } if (n) return n.boolValue;
    BOOL ok = ui(UI_SPELL, UI_SPELL_CHECK, (uint64_t)[l UTF8String], (uint64_t)[w UTF8String], 0, 0) != 0; @synchronized (self) { if (_known.count > 20000) [_known removeAllObjects]; _known[k] = @(ok); } return ok;
}
/* words: letters, with an apostrophe inside. Not what is no prose: with digits or "_", camelCase, an address or a path */
static void each_word(NSString *s, NSRange in, void (^b)(NSString *, NSRange, BOOL *)) {
    NSUInteger n = s.length, i = in.location, end = MIN(NSMaxRange(in), n); BOOL stop = NO; NSCharacterSet *letters = [NSCharacterSet letterCharacterSet], *marks = [NSCharacterSet nonBaseCharacterSet];
    #define AT(k) [s characterAtIndex:(k)]
    #define BLANK(c) ((c) <= ' ' || (c) == 0xA0 || ((c) >= 0x2000 && (c) <= 0x200B) || (c) == 0x2028 || (c) == 0x2029 || (c) == 0x3000)
    while (i < end && !stop) @autoreleasepool {
        while (i < end && BLANK(AT(i))) i++; if (i >= end) break; NSUInteger a = i, z; BOOL code = NO; while (i < end && !BLANK(AT(i))) { unichar c = AT(i); if (c == '@' || c == '\\' || c == '_' || (c == ':' && i + 2 < n && AT(i + 1) == '/' && AT(i + 2) == '/') || (c == '.' && i > a && i + 1 < n && [letters characterIsMember:AT(i - 1)] && [letters characterIsMember:AT(i + 1)])) code = YES; i++; }
        if (AT(a) == '/' || AT(a) == '~') code = YES; if (code) continue;
        for (NSUInteger k = a; k < i && !stop;) {
            if (![letters characterIsMember:AT(k)] && !(AT(k) >= '0' && AT(k) <= '9')) { k++; continue; }
            for (z = k; z < i; z++) { unichar c = AT(z); if ([letters characterIsMember:c] || [marks characterIsMember:c] || (c >= '0' && c <= '9')) continue; if ((c == '\'' || c == 0x2019) && z + 1 < i && z > k && [letters characterIsMember:AT(z + 1)]) continue; break; }
            NSRange r = NSMakeRange(k, z - k); NSString *w = [s substringWithRange:r]; BOOL odd = NO; NSCharacterSet *up = [NSCharacterSet uppercaseLetterCharacterSet]; BOOL caps = YES;
            for (NSUInteger q = 0; q < w.length; q++) { unichar c = [w characterAtIndex:q]; if ((c >= '0' && c <= '9') || (c >= 0x2E80 && c < 0xFB00)) odd = YES; if ([letters characterIsMember:c] && ![up characterIsMember:c]) caps = NO; }   /* (Chinese and Japanese have no such words) */
            if (!odd && !caps) for (NSUInteger q = 1; q < w.length; q++) if ([up characterIsMember:[w characterAtIndex:q]]) odd = YES;
            if (!odd && w.length > 1) b([w stringByReplacingOccurrencesOfString:@"\u2019" withString:@"'"], r, &stop); k = z;
        }
    }
}
/* the language of a text: the user's in which most of its first words are right */
- (NSString *)_mwLanguageOf:(NSString *)s range:(NSRange)r {
    if (!_all.count) return nil; if (!_automaticallyIdentifiesLanguages) return _language; NSArray *c = [self userPreferredLanguages]; if (c.count < 2) return c.firstObject ?: _language;
    NSMutableArray *w = [NSMutableArray array]; each_word(s, r, ^(NSString *x, NSRange at, BOOL *stop) { [w addObject:x]; *stop = w.count >= 40; }); NSString *best = nil; NSUInteger most = 0;
    for (NSString *l in c) { NSUInteger n = 1; for (NSString *x in w) n += [self _mwRight:x in:l]; if (n > most) { most = n; best = l; } } return best;
}
- (void)_mwWrong:(NSString *)s range:(NSRange)r language:(NSString *)l tag:(NSInteger)t each:(void (^)(NSRange, BOOL *))b {
    l = l.length ? [self _mwDictionary:l] : [self _mwLanguageOf:s range:r]; if (!l) return; NSSet *not; @synchronized (self) { not = [NSSet setWithArray:[_learned.allObjects arrayByAddingObjectsFromArray:_ignored[@(t)] ?: @[]]]; }
    each_word(s, r, ^(NSString *w, NSRange at, BOOL *stop) { if (![not containsObject:w] && ![not containsObject:w.lowercaseString] && ![self _mwRight:w in:l]) b(at, stop); });
}
- (NSRange)checkSpellingOfString:(NSString *)s startingAt:(NSInteger)i { return [self checkSpellingOfString:s startingAt:i language:nil wrap:YES inSpellDocumentWithTag:0 wordCount:NULL]; }
- (NSRange)checkSpellingOfString:(NSString *)s startingAt:(NSInteger)i language:(NSString *)l wrap:(BOOL)w inSpellDocumentWithTag:(NSInteger)t wordCount:(NSInteger *)n {
    NSUInteger from = MIN((NSUInteger)MAX(i, 0), s.length); __block NSRange f = NSMakeRange(NSNotFound, 0); if (!l.length) l = [self _mwLanguageOf:s range:NSMakeRange(0, s.length)];
    if (n) { __block NSInteger k = 0; each_word(s, NSMakeRange(0, s.length), ^(NSString *x, NSRange at, BOOL *stop) { k++; }); *n = k; } if (!l) return f;
    [self _mwWrong:s range:NSMakeRange(from, s.length - from) language:l tag:t each:^(NSRange r, BOOL *stop) { f = r; *stop = YES; }];
    if (f.location == NSNotFound && w && from) [self _mwWrong:s range:NSMakeRange(0, from) language:l tag:t each:^(NSRange r, BOOL *stop) { f = r; *stop = YES; }]; return f.location == NSNotFound ? NSMakeRange(NSNotFound, 0) : f;
}
- (NSInteger)countWordsInString:(NSString *)s language:(NSString *)l { __block NSInteger k = 0; each_word(s, NSMakeRange(0, s.length), ^(NSString *x, NSRange at, BOOL *stop) { k++; }); return k; }
- (NSRange)checkGrammarOfString:(NSString *)s startingAt:(NSInteger)i language:(NSString *)l wrap:(BOOL)w inSpellDocumentWithTag:(NSInteger)t details:(NSArray **)d { if (d) *d = nil; return NSMakeRange(NSNotFound, 0); }
- (NSArray *)checkString:(NSString *)s range:(NSRange)r types:(uint64_t)t options:(NSDictionary *)o inSpellDocumentWithTag:(NSInteger)g orthography:(id *)or_ wordCount:(NSInteger *)n {
    NSMutableArray *a = [NSMutableArray array]; if (or_) *or_ = nil; if (n) *n = [self countWordsInString:[s substringWithRange:NSIntersectionRange(r, NSMakeRange(0, s.length))] language:nil];
    if (t & SPELLING) [self _mwWrong:s range:r language:nil tag:g each:^(NSRange at, BOOL *stop) { [a addObject:result(SPELLING, at, nil)]; }]; return a;
}
- (NSInteger)requestCheckingOfString:(NSString *)s range:(NSRange)r types:(uint64_t)t options:(NSDictionary *)o inSpellDocumentWithTag:(NSInteger)g completionHandler:(void (^)(NSInteger, NSArray *, id, NSInteger))h {
    static NSInteger seq; NSInteger me = ++seq; s = [[s copy] autorelease]; dispatch_async(dispatch_get_global_queue(0, 0), ^{ NSInteger n = 0; NSArray *a = [self checkString:s range:r types:t options:o inSpellDocumentWithTag:g orthography:NULL wordCount:&n]; if (h) h(me, a, nil, n); }); return me;
}
- (NSArray *)guessesForWordRange:(NSRange)r inString:(NSString *)s language:(NSString *)l inSpellDocumentWithTag:(NSInteger)t {
    if (NSMaxRange(r) > s.length) return @[]; l = l.length ? [self _mwDictionary:l] : [self _mwLanguageOf:s range:NSMakeRange(0, s.length)]; return l ? [self _mwAsk:UI_SPELL_GUESSES language:l word:[[s substringWithRange:r] stringByReplacingOccurrencesOfString:@"\u2019" withString:@"'"]] : @[];
}
- (NSArray *)guessesForWord:(NSString *)w { return [self guessesForWordRange:NSMakeRange(0, w.length) inString:w language:nil inSpellDocumentWithTag:0]; }
/* (an unfinished word: what starts as it does among the guesses) */
- (NSArray *)completionsForPartialWordRange:(NSRange)r inString:(NSString *)s language:(NSString *)l inSpellDocumentWithTag:(NSInteger)t {
    if (NSMaxRange(r) > s.length) return @[]; NSString *w = [s substringWithRange:r]; NSMutableArray *a = [NSMutableArray array]; for (NSString *g in [self guessesForWordRange:r inString:s language:l inSpellDocumentWithTag:t]) if (g.length > w.length && [g.lowercaseString hasPrefix:w.lowercaseString]) [a addObject:g]; return a;
}
- (NSString *)correctionForWordRange:(NSRange)r inString:(NSString *)s language:(NSString *)l inSpellDocumentWithTag:(NSInteger)t { return nil; }
- (void)_mwSave { NSString *f = [self _mwFile]; [[NSFileManager defaultManager] createDirectoryAtPath:f.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL]; [[[[_learned allObjects] sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@"\n"] writeToFile:f atomically:YES encoding:NSUTF8StringEncoding error:NULL]; }
- (void)learnWord:(NSString *)w { if (!w.length) return; @synchronized (self) { [_learned addObject:w]; [self _mwSave]; } } - (void)unlearnWord:(NSString *)w { @synchronized (self) { [_learned removeObject:w]; [self _mwSave]; } } - (BOOL)hasLearnedWord:(NSString *)w { return [_learned containsObject:w]; }
- (void)ignoreWord:(NSString *)w inSpellDocumentWithTag:(NSInteger)t { @synchronized (self) { _ignored[@(t)] = [_ignored[@(t)] ?: @[] arrayByAddingObject:w]; } } - (NSArray *)ignoredWordsInSpellDocumentWithTag:(NSInteger)t { return _ignored[@(t)]; }
- (void)setIgnoredWords:(NSArray *)a inSpellDocumentWithTag:(NSInteger)t { @synchronized (self) { _ignored[@(t)] = a ?: @[]; } } - (void)closeSpellDocumentWithTag:(NSInteger)t { @synchronized (self) { [_ignored removeObjectForKey:@(t)]; } }
- (NSPanel *)spellingPanel { if (!_panel) _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 300, 100) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:YES]; return _panel; }
- (void)updateSpellingPanelWithMisspelledWord:(NSString *)w {} - (void)dismissCorrectionIndicatorForView:(NSView *)v {}
@end

/* ---------------- the text view */
@interface NSObject (MWSpellDelegate) - (NSInteger)textView:(NSTextView *)t shouldSetSpellingState:(NSInteger)s range:(NSRange)r; @end
static char k_on, k_tag, k_timer, k_marks;
@implementation NSTextView (ScionSpell)
- (BOOL)isContinuousSpellCheckingEnabled { return [objc_getAssociatedObject(self, &k_on) boolValue]; }
- (void)setContinuousSpellCheckingEnabled:(BOOL)f { if (f == [self isContinuousSpellCheckingEnabled]) return; objc_setAssociatedObject(self, &k_on, @(f), OBJC_ASSOCIATION_RETAIN); if (f) [self _mwSpellSoon]; else [self _mwMark:@[]]; }
- (void)toggleContinuousSpellChecking:(id)s { self.continuousSpellCheckingEnabled = !self.isContinuousSpellCheckingEnabled; }
- (NSInteger)spellCheckerDocumentTag { NSNumber *n = objc_getAssociatedObject(self, &k_tag); if (!n) { n = @([NSSpellChecker uniqueSpellDocumentTag]); objc_setAssociatedObject(self, &k_tag, n, OBJC_ASSOCIATION_RETAIN); } return n.integerValue; }
- (void)setSpellingState:(NSInteger)v range:(NSRange)r { if (v) [self.layoutManager addTemporaryAttribute:NSSpellingStateAttributeName value:@(v) forCharacterRange:r]; else [self.layoutManager removeTemporaryAttribute:NSSpellingStateAttributeName forCharacterRange:r]; self.needsDisplay = YES; }
- (void)_mwMark:(NSArray *)a {
    if ([a isEqual:objc_getAssociatedObject(self, &k_marks)]) return; objc_setAssociatedObject(self, &k_marks, a, OBJC_ASSOCIATION_RETAIN);
    [self setSpellingState:0 range:NSMakeRange(0, self.textStorage.length)]; BOOL ask = [(id)self.delegate respondsToSelector:@selector(textView:shouldSetSpellingState:range:)];
    for (NSValue *v in a) { NSInteger st = ask ? [(id)self.delegate textView:self shouldSetSpellingState:1 range:v.rangeValue] : 1; if (st) [self setSpellingState:st range:v.rangeValue]; }
}
/* a moment after the last key. ponytail: all of a text of up to 100,000 characters, else what is around the caret */
- (void)_mwSpellSoon {
    if (![self isContinuousSpellCheckingEnabled] || [self isFieldEditor]) return; objc_setAssociatedObject(self, &k_marks, nil, OBJC_ASSOCIATION_RETAIN); [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_mwSpellNow) object:nil];
    [self performSelector:@selector(_mwSpellNow) withObject:nil afterDelay:.3];
}
- (void)_mwSpellNow {
    if (![self isContinuousSpellCheckingEnabled]) return; NSString *s = self.string; NSRange c = self.selectedRange, all = NSMakeRange(0, s.length); if (s.length > 100000) { NSUInteger a = c.location > 20000 ? c.location - 20000 : 0; all = [s lineRangeForRange:NSMakeRange(a, MIN(40000, s.length - a))]; }
    NSMutableArray *m = [NSMutableArray array]; for (NSTextCheckingResult *r in [[NSSpellChecker sharedSpellChecker] checkString:s range:all types:SPELLING options:nil inSpellDocumentWithTag:[self spellCheckerDocumentTag] orthography:NULL wordCount:NULL])
        if (c.length || NSMaxRange(r.range) != c.location || self.window.firstResponder != self) [m addObject:[NSValue valueWithRange:r.range]];   /* (not the word being typed) */
    [self _mwMark:m];
}
- (void)checkSpelling:(id)s {
    NSRange r = [[NSSpellChecker sharedSpellChecker] checkSpellingOfString:self.string startingAt:(NSInteger)NSMaxRange(self.selectedRange) language:nil wrap:YES inSpellDocumentWithTag:[self spellCheckerDocumentTag] wordCount:NULL];
    if (!r.length) { NSBeep(); return; } self.selectedRange = r; [self scrollRangeToVisible:r]; [self setSpellingState:1 range:r];
}
- (void)showGuessPanel:(id)s { [self checkSpelling:s]; }
- (void)_mwGuess:(NSMenuItem *)i { NSRange r = [[i.representedObject objectAtIndex:0] rangeValue]; if (NSMaxRange(r) > self.string.length) return; self.selectedRange = r; [self insertText:[i.representedObject objectAtIndex:1] replacementRange:r]; }
- (void)_mwLearn:(NSMenuItem *)i { [[NSSpellChecker sharedSpellChecker] learnWord:i.representedObject]; [self _mwAgain]; }
- (void)_mwIgnore:(NSMenuItem *)i { [[NSSpellChecker sharedSpellChecker] ignoreWord:i.representedObject inSpellDocumentWithTag:[self spellCheckerDocumentTag]]; [self _mwAgain]; }
- (void)_mwAgain { if ([self isContinuousSpellCheckingEnabled]) [self _mwSpellNow]; else [self setSpellingState:0 range:NSMakeRange(0, self.textStorage.length)]; }
- (void)_mwSpellMenu:(NSMenu *)m at:(NSUInteger)i {
    if (!self.isEditable || i >= self.string.length) return; NSRange r; if (![[self.layoutManager temporaryAttribute:NSSpellingStateAttributeName atCharacterIndex:i effectiveRange:&r] intValue] || NSMaxRange(r) > self.string.length) return;
    NSArray *g = [[NSSpellChecker sharedSpellChecker] guessesForWordRange:r inString:self.string language:nil inSpellDocumentWithTag:0]; NSString *w = [self.string substringWithRange:r]; BOOL es = [[NSLocale preferredLanguages].firstObject hasPrefix:@"es"];
    for (NSString *x in [g subarrayWithRange:NSMakeRange(0, MIN(g.count, 6))]) { NSMenuItem *k = [m addItemWithTitle:x action:@selector(_mwGuess:) keyEquivalent:@""]; k.target = self; k.representedObject = @[[NSValue valueWithRange:r], x]; }
    if (!g.count) [m addItemWithTitle:es ? @"Sin sugerencias" : @"No Guesses Found" action:NULL keyEquivalent:@""].enabled = NO; [m addItem:[NSMenuItem separatorItem]];
    NSMenuItem *k = [m addItemWithTitle:es ? @"Ignorar ortografía" : @"Ignore Spelling" action:@selector(_mwIgnore:) keyEquivalent:@""]; k.target = self; k.representedObject = w;
    k = [m addItemWithTitle:es ? @"Aprender ortografía" : @"Learn Spelling" action:@selector(_mwLearn:) keyEquivalent:@""]; k.target = self; k.representedObject = w; [m addItem:[NSMenuItem separatorItem]];
}
@end
