/* ruleeditor.m — NSRuleEditor: rows of conditions ("name", "contains", a field), in groups, that the delegate describes as a tree
 * of criteria. A row is a path in that tree and shows, for each step, a label, a pop-up button with the step's siblings, or a
 * view of the delegate's. ponytail: no dragging of rows, no strings file for the wording, and NSPredicateEditor is not there. */
#import "internal.h"
#import <objc/runtime.h>
#define DEPTH 24.0
@interface NSView (MWNibDecode) - (void)_mwDecodeNib:(NSCoder *)c; @end
@class NSExpression;
@interface NSCompoundPredicate : NSPredicate - (instancetype)initWithType:(NSUInteger)t subpredicates:(NSArray *)s; + (NSPredicate *)andPredicateWithSubpredicates:(NSArray *)s; @end
@interface NSComparisonPredicate : NSPredicate + (NSPredicate *)predicateWithLeftExpression:(NSExpression *)l rightExpression:(NSExpression *)r modifier:(NSUInteger)m type:(NSUInteger)t options:(NSUInteger)o; @end
NSString *const NSRuleEditorRowsDidChangeNotification = @"NSRuleEditorRowsDidChangeNotification";
NSString *const NSRuleEditorPredicateLeftExpression = @"NSRuleEditorPredicateLeftExpression", *const NSRuleEditorPredicateRightExpression = @"NSRuleEditorPredicateRightExpression", *const NSRuleEditorPredicateComparisonModifier = @"NSRuleEditorPredicateComparisonModifier",
    *const NSRuleEditorPredicateOptions = @"NSRuleEditorPredicateOptions", *const NSRuleEditorPredicateOperatorType = @"NSRuleEditorPredicateOperatorType", *const NSRuleEditorPredicateCustomSelector = @"NSRuleEditorPredicateCustomSelector", *const NSRuleEditorPredicateCompoundType = @"NSRuleEditorPredicateCompoundType";
@interface NSObject (MWRuleDelegate)
- (NSInteger)ruleEditor:(NSRuleEditor *)e numberOfChildrenForCriterion:(id)c withRowType:(NSRuleEditorRowType)t;
- (id)ruleEditor:(NSRuleEditor *)e child:(NSInteger)i forCriterion:(id)c withRowType:(NSRuleEditorRowType)t;
- (id)ruleEditor:(NSRuleEditor *)e displayValueForCriterion:(id)c inRow:(NSInteger)r;
- (NSDictionary *)ruleEditor:(NSRuleEditor *)e predicatePartsForCriterion:(id)c withDisplayValue:(id)v inRow:(NSInteger)r;
@end
@interface _MWRuleRow : NSView { @public id item; NSInteger parent; int depth; NSMutableArray *shown; NSButton *plus, *minus; BOOL selected; } @end
@implementation _MWRuleRow
- (void)dealloc { [item release]; [shown release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)r {
    if (selected) { [[NSColor unemphasizedSelectedContentBackgroundColor] set]; NSRectFill(self.bounds); }
    [[NSColor separatorColor] set]; NSRectFill(NSMakeRect(0, self.bounds.size.height - 1, self.bounds.size.width, 1));
}
@end

@implementation NSRuleEditor { NSMutableArray *_own, *_rows; NSIndexSet *_sel; NSPredicate *_pred; BOOL _busy; }
@synthesize delegate = _redelegate;
static void defaults(NSRuleEditor *e) { e.rowHeight = 25; e.nestingMode = NSRuleEditorNestingModeCompound; e.editable = YES; e.canRemoveAllRows = YES; e.rowTypeKeyPath = @"rowType"; e.subrowsKeyPath = @"subrows"; e.criteriaKeyPath = @"criteria"; e.displayValuesKeyPath = @"displayValues"; e.rowClass = [NSMutableDictionary class]; }
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _own = [[NSMutableArray alloc] init]; _rows = [[NSMutableArray alloc] init]; _sel = [[NSIndexSet alloc] init]; defaults(self); } return self; }
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c]; for (NSView *v in [[self.subviews copy] autorelease]) [v removeFromSuperview];
    if ([c containsValueForKey:@"NSRuleEditorSliceHeight"]) self.rowHeight = [c decodeDoubleForKey:@"NSRuleEditorSliceHeight"];
    self.editable = [c decodeBoolForKey:@"NSRuleEditorEditable"]; self.nestingMode = [c decodeIntegerForKey:@"NSRuleEditorNestingMode"]; self.canRemoveAllRows = ![c decodeBoolForKey:@"NSRuleEditorDisallowEmpty"];
    self.formattingDictionary = [c decodeObjectForKey:@"NSRuleEditorFormattingDictionary"];
    NSString *s; if ((s = [c decodeObjectForKey:@"NSRuleEditorRowTypeKeyPath"])) self.rowTypeKeyPath = s; if ((s = [c decodeObjectForKey:@"NSRuleEditorSubrowsArrayKeyPath"])) self.subrowsKeyPath = s;
    if ((s = [c decodeObjectForKey:@"NSRuleEditorItemsKeyPath"])) self.criteriaKeyPath = s; if ((s = [c decodeObjectForKey:@"NSRuleEditorValuesKeyPath"])) self.displayValuesKeyPath = s;
}
- (void)dealloc { [_own release]; [_rows release]; [_sel release]; [_pred release]; [_rowTypeKeyPath release]; [_subrowsKeyPath release]; [_criteriaKeyPath release]; [_displayValuesKeyPath release]; [_formattingDictionary release]; [_formattingStringsFilename release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }

/* ---------------- the rows: their owner's array, when "rows" is bound ---------------- */
- (NSMutableArray *)_roots { NSDictionary *b = [self _mwInfoForBinding:@"rows"]; return b ? [b[NSObservedObjectKey] mutableArrayValueForKeyPath:b[NSObservedKeyPathKey]] : _own; }
- (BOOL)_mwBound:(NSString *)b value:(id)v { if (![b isEqualToString:@"rows"]) return NO; if (!_busy) [self _changed]; return YES; }
- (void)unbind:(NSString *)b { [super unbind:b]; if ([b isEqualToString:@"rows"]) { [_own removeAllObjects]; [_rows makeObjectsPerformSelector:@selector(removeFromSuperview)]; [_rows removeAllObjects]; } }
- (NSMutableArray *)_subrowsOf:(NSInteger)r { return r < 0 ? [self _roots] : [((_MWRuleRow *)_rows[(NSUInteger)r])->item mutableArrayValueForKeyPath:_subrowsKeyPath]; }
- (_MWRuleRow *)_at:(NSInteger)r { if (r < 0 || r >= (NSInteger)_rows.count) [NSException raise:NSRangeException format:@"NSRuleEditor: there is no row %ld", (long)r]; return _rows[(NSUInteger)r]; }
static void gather(NSRuleEditor *e, NSArray *items, NSInteger parent, int depth, NSMutableArray *out, NSArray *old) {
    for (id it in items) {
        _MWRuleRow *v = nil; for (_MWRuleRow *o in old) if (o->item == it && ![out containsObject:o]) v = o;
        if (!v) { v = [[[_MWRuleRow alloc] initWithFrame:NSMakeRect(0, 0, e.bounds.size.width, e.rowHeight)] autorelease]; v->item = [it retain]; }
        v->parent = parent; v->depth = depth; [out addObject:v]; gather(e, [it valueForKeyPath:e.subrowsKeyPath], (NSInteger)out.count - 1, depth + 1, out, old);
    }
}
/* the rows after a change of the array: their views, and word to who wants it */
- (void)_changed {
    NSMutableArray *now = [NSMutableArray array]; gather(self, [self _roots], -1, 0, now, _rows);
    for (_MWRuleRow *v in _rows) if (![now containsObject:v]) [v removeFromSuperview];
    [_rows setArray:now]; for (_MWRuleRow *v in _rows) if (v.superview != self) [self addSubview:v];
    if ([_sel lastIndex] != NSNotFound && [_sel lastIndex] >= _rows.count) self.selectedRowIndexes = [NSIndexSet indexSet];
    [self _build]; [[NSNotificationCenter defaultCenter] postNotificationName:NSRuleEditorRowsDidChangeNotification object:self];
}
- (void)setDelegate:(id)d {
    NSNotificationCenter *n = [NSNotificationCenter defaultCenter]; if (_redelegate) [n removeObserver:_redelegate name:NSRuleEditorRowsDidChangeNotification object:self];
    _redelegate = d; if ([d respondsToSelector:@selector(ruleEditorRowsDidChange:)]) [n addObserver:d selector:@selector(ruleEditorRowsDidChange:) name:NSRuleEditorRowsDidChangeNotification object:self];
}
- (NSArray *)_kids:(id)c type:(NSRuleEditorRowType)t { NSMutableArray *a = [NSMutableArray array]; NSInteger n = [_redelegate ruleEditor:self numberOfChildrenForCriterion:c withRowType:t]; for (NSInteger i = 0; i < n; i++) { id k = [_redelegate ruleEditor:self child:i forCriterion:c withRowType:t]; if (k) [a addObject:k]; } return a; }
/* the path goes on by the first child of each step */
- (void)_extend:(NSMutableArray *)crit values:(NSMutableArray *)val type:(NSRuleEditorRowType)t row:(NSInteger)r {
    while (crit.count < 64) { if (crit.count > val.count) { id v = [_redelegate ruleEditor:self displayValueForCriterion:[crit lastObject] inRow:r]; [val addObject:v ?: @""]; } NSArray *k = [self _kids:[crit lastObject] type:t]; if (!k.count) return; [crit addObject:k[0]]; }
}

/* ---------------- what a row shows ---------------- */
- (NSButton *)_button:(NSString *)t action:(SEL)a { NSButton *b = [[[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 22, 18)] autorelease]; b.title = t; b.bezelStyle = NSBezelStyleSmallSquare; b.font = [NSFont systemFontOfSize:11]; b.target = self; b.action = a; return b; }
- (void)_buildRow:(NSInteger)r {
    _MWRuleRow *v = _rows[(NSUInteger)r]; for (NSView *s in [[v.subviews copy] autorelease]) [s removeFromSuperview];
    [v->shown release]; v->shown = [[NSMutableArray alloc] init]; NSRuleEditorRowType t = [self rowTypeForRow:r]; NSArray *crit = [self criteriaForRow:r], *val = [self displayValuesForRow:r];
    CGFloat x = 8 + v->depth * DEPTH, h = _rowHeight; NSView *wide = nil;
    for (NSUInteger i = 0; i < crit.count; i++) {
        id shown = i < val.count ? val[i] : nil; NSArray *kids = [self _kids:i ? crit[i - 1] : nil type:t]; NSView *w = nil; if (shown) [v->shown addObject:shown];
        if ([shown isKindOfClass:[NSView class]]) { w = shown; if ([w isKindOfClass:[NSTextField class]] && [(NSTextField *)w isEditable]) wide = w; }
        else if (kids.count > 1) {
            NSPopUpButton *p = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 80, 20) pullsDown:NO] autorelease]; p.font = [NSFont systemFontOfSize:11]; p.tag = (NSInteger)i; p.target = self; p.action = @selector(_picked:); p.autoenablesItems = NO; p.enabled = _editable && self.enabled;
            for (id k in kids) {
                id d = k == crit[i] || [k isEqual:crit[i]] ? shown : [_redelegate ruleEditor:self displayValueForCriterion:k inRow:r]; NSMenuItem *m = nil;
                if ([d isKindOfClass:[NSMenuItem class]]) { m = d; [m.menu removeItem:m]; [v->shown addObject:m]; } else { m = [[[NSMenuItem alloc] initWithTitle:[d isKindOfClass:[NSString class]] ? d : @"" action:NULL keyEquivalent:@""] autorelease]; m.representedObject = k; }
                [p.menu addItem:m]; if (d == shown) [p selectItem:m];
            }
            [p sizeToFit]; w = p;
        } else { NSTextField *l = [NSTextField labelWithString:[shown isKindOfClass:[NSMenuItem class]] ? [(NSMenuItem *)shown title] : [shown description] ?: @""]; l.font = [NSFont systemFontOfSize:11]; [l sizeToFit]; w = l; }
        NSSize s = w.frame.size; w.frame = NSMakeRect(x, floor((h - s.height) / 2), s.width, s.height); [v addSubview:w]; x += s.width + 6;
    }
    if (_editable) {
        v->plus = _nestingMode == NSRuleEditorNestingModeSingle ? nil : [self _button:@"+" action:@selector(_add:)]; v->minus = _canRemoveAllRows || _rows.count > 1 ? [self _button:@"\u2212" action:@selector(_remove:)] : nil;
        CGFloat e = v.bounds.size.width - 6; for (NSButton *b in @[v->plus ?: (id)[NSNull null], v->minus ?: (id)[NSNull null]]) if ((id)b != [NSNull null]) { b.enabled = self.enabled; b.frame = NSMakeRect(e - 22, floor((h - 18) / 2), 22, 18); b.autoresizingMask = NSViewMinXMargin; [v addSubview:b]; e -= 26; }
        if (wide) { NSRect f = wide.frame; f.size.width = fmax(40, fmin(f.size.width, e - f.origin.x)); wide.frame = f; }
    }
}
- (void)_build {
    CGFloat w = self.bounds.size.width; for (NSUInteger i = 0; i < _rows.count; i++) { _MWRuleRow *v = _rows[i]; v.frame = NSMakeRect(0, (CGFloat)i * _rowHeight, w, _rowHeight); v.autoresizingMask = NSViewWidthSizable; [self _buildRow:(NSInteger)i]; }
    if (self.enclosingScrollView) { NSRect f = self.frame; f.size.height = fmax((CGFloat)_rows.count * _rowHeight, self.enclosingScrollView.contentSize.height); self.frame = f; }
    [self setNeedsDisplay:YES];
}
- (void)setFrameSize:(NSSize)s { BOOL w = s.width != self.frame.size.width; [super setFrameSize:s]; if (w && !_busy) { _busy = YES; [self _build]; _busy = NO; } }
- (NSInteger)_rowOf:(NSView *)v { for (; v; v = v.superview) if ([v isKindOfClass:[_MWRuleRow class]]) return (NSInteger)[_rows indexOfObjectIdenticalTo:v]; return NSNotFound; }
- (void)_picked:(NSPopUpButton *)p {
    NSInteger r = [self _rowOf:p]; id k = p.selectedItem.representedObject; NSUInteger i = (NSUInteger)p.tag; if (r == NSNotFound || !k) return;
    NSMutableArray *c = [[[[self criteriaForRow:r] subarrayWithRange:NSMakeRange(0, i)] mutableCopy] autorelease], *v = [[[[self displayValuesForRow:r] subarrayWithRange:NSMakeRange(0, i)] mutableCopy] autorelease];
    [c addObject:k]; [self _extend:c values:v type:[self rowTypeForRow:r] row:r]; [self setCriteria:c andDisplayValues:v forRowAtIndex:r]; [self sendAction:self.action to:self.target];
}
- (void)_add:(id)b {
    NSInteger r = [self _rowOf:b]; if (r == NSNotFound) return; _MWRuleRow *v = _rows[(NSUInteger)r]; BOOL group = [self rowTypeForRow:r] == NSRuleEditorRowTypeCompound, alt = _nestingMode == NSRuleEditorNestingModeCompound && ([NSEvent modifierFlags] & NSEventModifierFlagOption);
    NSInteger at = r + 1; if (!group) while (at < (NSInteger)_rows.count && ((_MWRuleRow *)_rows[(NSUInteger)at])->depth > v->depth) at++;
    [self insertRowAtIndex:at withType:alt ? NSRuleEditorRowTypeCompound : NSRuleEditorRowTypeSimple asSubrowOfRow:group ? r : v->parent animate:NO]; [self sendAction:self.action to:self.target];
}
- (void)_remove:(id)b { NSInteger r = [self _rowOf:b]; if (r == NSNotFound) return; [self removeRowsAtIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)r] includeSubrows:YES]; [self sendAction:self.action to:self.target]; }
- (void)setEnabled:(BOOL)f { [super setEnabled:f]; [self _build]; }
- (void)setEditable:(BOOL)f { _editable = f; [self _build]; }
- (void)setRowHeight:(CGFloat)h { _rowHeight = h; [self _build]; }

/* ---------------- rows, for the app ---------------- */
- (NSInteger)numberOfRows { return (NSInteger)_rows.count; }
- (NSRuleEditorRowType)rowTypeForRow:(NSInteger)r { return (NSRuleEditorRowType)[[[self _at:r]->item valueForKeyPath:_rowTypeKeyPath] unsignedIntegerValue]; }
- (NSInteger)parentRowForRow:(NSInteger)r { return [self _at:r]->parent; }
- (NSArray *)criteriaForRow:(NSInteger)r { return [[[[self _at:r]->item valueForKeyPath:_criteriaKeyPath] copy] autorelease] ?: @[]; }
- (NSArray *)displayValuesForRow:(NSInteger)r { return [[[[self _at:r]->item valueForKeyPath:_displayValuesKeyPath] copy] autorelease] ?: @[]; }
- (NSInteger)rowForDisplayValue:(id)v { if (!v) [NSException raise:NSInvalidArgumentException format:@"-[NSRuleEditor rowForDisplayValue:]: no value"]; for (NSUInteger i = 0; i < _rows.count; i++) if ([((_MWRuleRow *)_rows[i])->shown indexOfObjectIdenticalTo:v] != NSNotFound || [[self displayValuesForRow:(NSInteger)i] indexOfObjectIdenticalTo:v] != NSNotFound) return (NSInteger)i; return NSNotFound; }
- (NSIndexSet *)subrowIndexesForRow:(NSInteger)r { NSMutableIndexSet *s = [NSMutableIndexSet indexSet]; for (NSUInteger i = 0; i < _rows.count; i++) if (((_MWRuleRow *)_rows[i])->parent == r) [s addIndex:i]; return s; }
- (void)_change:(void (^)(void))b { _busy = YES; b(); _busy = NO; [self _changed]; }
- (void)insertRowAtIndex:(NSInteger)at withType:(NSRuleEditorRowType)t asSubrowOfRow:(NSInteger)p animate:(BOOL)a {
    if (at < 0 || at > (NSInteger)_rows.count) [NSException raise:NSRangeException format:@"-[NSRuleEditor insertRowAtIndex:withType:asSubrowOfRow:animate:]: %ld is not a place for a row", (long)at];
    NSArray *first = [self _kids:nil type:t]; NSMutableArray *c = [NSMutableArray array], *v = [NSMutableArray array]; if (first.count) { [c addObject:first[0]]; [self _extend:c values:v type:t row:at]; }
    id it = [[[_rowClass alloc] init] autorelease]; [it setValue:@(t) forKeyPath:_rowTypeKeyPath]; [it setValue:c forKeyPath:_criteriaKeyPath]; [it setValue:v forKeyPath:_displayValuesKeyPath]; [it setValue:[NSMutableArray array] forKeyPath:_subrowsKeyPath];
    __block NSUInteger place = 0; for (NSUInteger i = 0; i < _rows.count && (NSInteger)i < at; i++) if (((_MWRuleRow *)_rows[i])->parent == p) place++;
    [self _change:^{ [[self _subrowsOf:p] insertObject:it atIndex:place]; }];
}
- (void)addRow:(id)s { NSInteger at = (NSInteger)_rows.count, p = -1; if (at && _nestingMode == NSRuleEditorNestingModeCompound && [self rowTypeForRow:0] == NSRuleEditorRowTypeCompound) p = 0; [self insertRowAtIndex:at withType:NSRuleEditorRowTypeSimple asSubrowOfRow:p animate:NO]; }
- (void)setCriteria:(NSArray *)c andDisplayValues:(NSArray *)v forRowAtIndex:(NSInteger)r {
    id it = [self _at:r]->item; [it setValue:[[c mutableCopy] autorelease] forKeyPath:_criteriaKeyPath]; [it setValue:[[v mutableCopy] autorelease] forKeyPath:_displayValuesKeyPath]; [self _buildRow:r];
    [[NSNotificationCenter defaultCenter] postNotificationName:NSRuleEditorRowsDidChangeNotification object:self];
}
- (void)removeRowAtIndex:(NSInteger)r { [self removeRowsAtIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)r] includeSubrows:NO]; }
- (void)removeRowsAtIndexes:(NSIndexSet *)s includeSubrows:(BOOL)all {
    NSMutableArray *gone = [NSMutableArray array]; for (NSUInteger i = [s firstIndex]; i != NSNotFound; i = [s indexGreaterThanIndex:i]) [gone addObject:[self _at:(NSInteger)i]];
    [self _change:^{ for (_MWRuleRow *v in [gone reverseObjectEnumerator]) {   /* the subrows of one that goes alone take its place */
        NSMutableArray *in = [self _subrowsOf:v->parent]; NSUInteger at = [in indexOfObjectIdenticalTo:v->item]; if (at == NSNotFound) continue; NSArray *sub = all ? nil : [[[v->item valueForKeyPath:self.subrowsKeyPath] copy] autorelease];
        [in removeObjectAtIndex:at]; for (id k in sub) [in insertObject:k atIndex:at++];
    } }];
}
- (void)reloadCriteria {   /* each row keeps its path as far as the tree still has it */
    _busy = YES;
    for (NSInteger r = 0; r < (NSInteger)_rows.count; r++) {
        NSRuleEditorRowType t = [self rowTypeForRow:r]; NSArray *c = [self criteriaForRow:r], *v = [self displayValuesForRow:r]; NSMutableArray *nc = [NSMutableArray array], *nv = [NSMutableArray array];
        for (NSUInteger i = 0; i < c.count; i++) { NSArray *k = [self _kids:[nc lastObject] type:t]; NSUInteger at = [k indexOfObject:c[i]]; if (at == NSNotFound) break; [nc addObject:k[at]]; id d = i < v.count ? v[i] : nil; if (![d isKindOfClass:[NSView class]]) d = [_redelegate ruleEditor:self displayValueForCriterion:k[at] inRow:r]; [nv addObject:d ?: @""]; }
        if (!nc.count) { NSArray *k = [self _kids:nil type:t]; if (k.count) [nc addObject:k[0]]; } if (nc.count) [self _extend:nc values:nv type:t row:r];
        id it = ((_MWRuleRow *)_rows[(NSUInteger)r])->item; [it setValue:nc forKeyPath:_criteriaKeyPath]; [it setValue:nv forKeyPath:_displayValuesKeyPath];
    }
    _busy = NO; [self _build];
}
- (NSIndexSet *)selectedRowIndexes { return _sel; }
- (void)setSelectedRowIndexes:(NSIndexSet *)s { s = [s copy]; [_sel release]; _sel = s; for (NSUInteger i = 0; i < _rows.count; i++) { _MWRuleRow *v = _rows[i]; v->selected = [_sel containsIndex:i]; [v setNeedsDisplay:YES]; } }
- (void)selectRowIndexes:(NSIndexSet *)s byExtendingSelection:(BOOL)ext { NSMutableIndexSet *n = ext ? [[_sel mutableCopy] autorelease] : [NSMutableIndexSet indexSet]; [n addIndexes:s]; self.selectedRowIndexes = n; }

/* ---------------- predicates ---------------- */
- (NSPredicate *)predicateForRow:(NSInteger)r {
    if (![_redelegate respondsToSelector:@selector(ruleEditor:predicatePartsForCriterion:withDisplayValue:inRow:)]) return nil;
    NSArray *c = [self criteriaForRow:r], *v = [self displayValuesForRow:r]; NSMutableDictionary *p = [NSMutableDictionary dictionary]; for (NSUInteger i = 0; i < c.count && i < v.count; i++) [p addEntriesFromDictionary:[_redelegate ruleEditor:self predicatePartsForCriterion:c[i] withDisplayValue:v[i] inRow:r] ?: @{}];
    if (p[NSRuleEditorPredicateCompoundType]) { NSMutableArray *sub = [NSMutableArray array]; NSIndexSet *s = [self subrowIndexesForRow:r]; for (NSUInteger i = [s firstIndex]; i != NSNotFound; i = [s indexGreaterThanIndex:i]) { NSPredicate *q = [self predicateForRow:(NSInteger)i]; if (q) [sub addObject:q]; } return sub.count ? [[[NSCompoundPredicate alloc] initWithType:[p[NSRuleEditorPredicateCompoundType] unsignedIntegerValue] subpredicates:sub] autorelease] : nil; }
    NSExpression *a = p[NSRuleEditorPredicateLeftExpression], *b = p[NSRuleEditorPredicateRightExpression]; if (!a || !b || !p[NSRuleEditorPredicateOperatorType]) return nil;
    return [NSComparisonPredicate predicateWithLeftExpression:a rightExpression:b modifier:[p[NSRuleEditorPredicateComparisonModifier] unsignedIntegerValue] type:[p[NSRuleEditorPredicateOperatorType] unsignedIntegerValue] options:[p[NSRuleEditorPredicateOptions] unsignedIntegerValue]];
}
- (void)reloadPredicate { NSMutableArray *a = [NSMutableArray array]; for (NSUInteger i = 0; i < _rows.count; i++) if (((_MWRuleRow *)_rows[i])->parent < 0) { NSPredicate *p = [self predicateForRow:(NSInteger)i]; if (p) [a addObject:p]; } [_pred release]; _pred = a.count > 1 ? [[NSCompoundPredicate andPredicateWithSubpredicates:a] retain] : [[a lastObject] retain]; }
- (NSPredicate *)predicate { [self reloadPredicate]; return _pred; }
- (id)objectValue { return self.predicate; }
@end
