/* toolbar.m — NSToolbar and its items, shown in a strip between the menus and the window's content (window.m makes room for it).
 * Icons alone, or with their labels under them where the app asks for labels or lets one item be selected (preferences).
 * ponytail: no customization panel; items that do not fit at the right are not shown (no » menu); a window with a Metal or
 * OpenGL view shows none (its picture fills the window). */
#import "internal.h"

#define NAME(n, v) NSString *const n = v;
NAME(NSToolbarFlexibleSpaceItemIdentifier, @"NSToolbarFlexibleSpaceItem") NAME(NSToolbarSpaceItemIdentifier, @"NSToolbarSpaceItem") NAME(NSToolbarSeparatorItemIdentifier, @"NSToolbarSeparatorItem")
NAME(NSToolbarShowColorsItemIdentifier, @"NSToolbarShowColorsItem") NAME(NSToolbarShowFontsItemIdentifier, @"NSToolbarShowFontsItem") NAME(NSToolbarPrintItemIdentifier, @"NSToolbarPrintItem")
NAME(NSToolbarCustomizeToolbarItemIdentifier, @"NSToolbarCustomizeToolbarItem") NAME(NSToolbarToggleSidebarItemIdentifier, @"NSToolbarToggleSidebarItem") NAME(NSToolbarSidebarTrackingSeparatorItemIdentifier, @"NSToolbarSidebarTrackingSeparatorItemIdentifier")
NAME(NSToolbarToggleInspectorItemIdentifier, @"NSToolbarToggleInspectorItem") NAME(NSToolbarInspectorTrackingSeparatorItemIdentifier, @"NSToolbarInspectorTrackingSeparatorItem") NAME(NSToolbarCloudSharingItemIdentifier, @"NSToolbarCloudSharingItem")
NAME(NSToolbarWillAddItemNotification, @"NSToolbarWillAddItemNotification") NAME(NSToolbarDidRemoveItemNotification, @"NSToolbarDidRemoveItemNotification")

@class NSToolbar;
@interface NSToolbarItem : NSObject <NSCopying, NSValidatedUserInterfaceItem> { @public NSToolbar *_bar; NSControl *_button; }
@property(readonly, copy) NSString *itemIdentifier; @property(copy) NSString *label, *paletteLabel, *toolTip, *title;
@property(retain) NSImage *image; @property(retain) NSView *view; @property(assign) id target; @property SEL action;
@property NSInteger tag, visibilityPriority, style; @property(getter=isEnabled) BOOL enabled; @property(getter=isBordered) BOOL bordered; @property BOOL autovalidates; @property(getter=isNavigational) BOOL navigational;
@property NSSize minSize, maxSize; @property(retain) id menuFormRepresentation; @property(copy) NSSet *possibleLabels; @property(getter=isHidden) BOOL hidden; @property(retain) NSColor *backgroundTintColor;
- (void)validate; - (NSArray *)_mwItems; - (void)_mwSend;
@end
@interface NSToolbar : NSObject { NSMutableArray *_items; BOOL _loaded; NSArray *_nib; NSDictionary *_nibAll; NSArray *_nibPick; NSWindow *_win; }
@property(readonly, copy) NSString *identifier; @property(assign) id delegate; @property(getter=isVisible) BOOL visible;
@property BOOL allowsUserCustomization, autosavesConfiguration, showsBaselineSeparator, allowsExtensionItems, allowsDisplayModeCustomization; @property NSUInteger displayMode, sizeMode;
@property(copy) NSString *selectedItemIdentifier, *centeredItemIdentifier; @property(copy) NSSet *centeredItemIdentifiers;
- (NSArray *)items; - (void)_mwChanged; - (NSArray *)_mwSelectable; - (void)_mwPick:(NSToolbarItem *)i;
@end
@protocol _MWItems - (NSToolbarItem *)toolbar:(NSToolbar *)t itemForItemIdentifier:(NSString *)i willBeInsertedIntoToolbar:(BOOL)f; - (BOOL)validateToolbarItem:(NSToolbarItem *)i; - (BOOL)validateUserInterfaceItem:(id)i; @end
@interface NSWindow (MWToolbar) - (void)_mwToolbarChanged; @end

@implementation NSToolbarItem
@synthesize target = _target, action = _action;
- (instancetype)initWithItemIdentifier:(NSString *)i {
    if (!(self = [super init])) return nil;
    _itemIdentifier = [i copy]; _enabled = _autovalidates = YES; _label = @"";
    /* the system's own, whoever makes them */
    static const struct { NSString *const *name; const char *symbol, *action, *label; } own[] = {{&NSToolbarToggleSidebarItemIdentifier, "sidebar.left", "toggleSidebar:", "Sidebar"}, {&NSToolbarToggleInspectorItemIdentifier, "sidebar.right", "toggleInspector:", "Inspector"},
        {&NSToolbarPrintItemIdentifier, "printer", "printDocument:", "Print"}, {&NSToolbarShowColorsItemIdentifier, "paintpalette", "orderFrontColorPanel:", "Colors"}, {&NSToolbarShowFontsItemIdentifier, "textformat", "orderFrontFontPanel:", "Fonts"}};
    for (int k = 0; k < 5; k++) if ([i isEqualToString:*own[k].name]) { self.image = [NSImage imageWithSystemSymbolName:@(own[k].symbol) accessibilityDescription:nil]; self.action = sel_registerName(own[k].action); self.label = @(own[k].label); }
    return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self initWithItemIdentifier:[c decodeObjectForKey:@"NSToolbarItemIdentifier"]])) return nil;
    self.label = [c decodeObjectForKey:@"NSToolbarItemLabel"]; self.paletteLabel = [c decodeObjectForKey:@"NSToolbarItemPaletteLabel"]; self.toolTip = [c decodeObjectForKey:@"NSToolbarItemToolTip"];
    id im = [c decodeObjectForKey:@"NSToolbarItemImage"], v = [c decodeObjectForKey:@"NSToolbarItemView"];
    if ([im isKindOfClass:[NSImage class]]) self.image = im;
    if ([v isKindOfClass:[NSView class]]) self.view = v;
    _target = [c decodeObjectForKey:@"NSToolbarItemTarget"]; NSString *a = [c decodeObjectForKey:@"NSToolbarItemAction"]; if (a) _action = NSSelectorFromString(a);
    _tag = [c decodeIntegerForKey:@"NSToolbarItemTag"]; _minSize = [c decodeSizeForKey:@"NSToolbarItemMinSize"]; _maxSize = [c decodeSizeForKey:@"NSToolbarItemMaxSize"];
    if ([c containsValueForKey:@"NSToolbarItemAutovalidates"]) _autovalidates = [c decodeBoolForKey:@"NSToolbarItemAutovalidates"];
    if ([c containsValueForKey:@"NSToolbarItemEnabled"]) _enabled = [c decodeBoolForKey:@"NSToolbarItemEnabled"];
    return self;
}
- (void)dealloc {
    [_itemIdentifier release]; [_label release]; [_paletteLabel release]; [_toolTip release]; [_title release]; [_image release]; [_view release]; [_button release]; [_menuFormRepresentation release]; [_possibleLabels release];
    [_backgroundTintColor release]; [super dealloc];
}
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSToolbar *)toolbar { return _bar; }
#define SET(Name, ivar, how) - (void)set##Name:(id)v { if (v == ivar || [v isEqual:ivar]) return; [ivar release]; ivar = how; [_bar _mwChanged]; }
SET(Label, _label, [v copy]) SET(Title, _title, [v copy]) SET(View, _view, [v retain])
/* an item with a view of the app's: these are the view's, if it has them */
#define OF_VIEW(sel) [_view respondsToSelector:@selector(sel)]
- (void)setImage:(NSImage *)i { if (OF_VIEW(setImage:)) [(NSButton *)_view setImage:i]; if (i == _image) return; [i retain]; [_image release]; _image = i; [_bar _mwChanged]; }
- (id)target { return OF_VIEW(target) ? [(NSControl *)_view target] : _target; } - (void)setTarget:(id)t { if (OF_VIEW(setTarget:)) [(NSControl *)_view setTarget:t]; _target = t; }
- (SEL)action { return OF_VIEW(action) ? [(NSControl *)_view action] : _action; } - (void)setAction:(SEL)a { if (OF_VIEW(setAction:)) [(NSControl *)_view setAction:a]; _action = a; }
- (void)setHidden:(BOOL)h { if (h == _hidden) return; _hidden = h; [_bar _mwChanged]; }
- (void)setEnabled:(BOOL)e {
    NSControl *v = [_view respondsToSelector:@selector(setEnabled:)] ? (NSControl *)_view : _button;
    _enabled = e; if (v && v.isEnabled != e) v.enabled = e;   /* (a view of the app's may have another state than the item) */
}
- (BOOL)allowsDuplicatesInToolbar { return NO; }
- (NSArray *)_mwItems { return @[self]; }
/* does somebody take its action, and does that one say it can be used now? */
- (void)validate {
    if (!_autovalidates || _view || !_action) return;
    id t = [NSApp targetForAction:_action to:_target from:self]; BOOL ok = t != nil;
    if ([t respondsToSelector:@selector(validateToolbarItem:)]) ok = [(id<_MWItems>)t validateToolbarItem:self]; else if ([t respondsToSelector:@selector(validateUserInterfaceItem:)]) ok = [(id<_MWItems>)t validateUserInterfaceItem:self];
    self.enabled = ok;
}
- (void)_mwSend { [_bar _mwPick:self]; if (_action) [NSApp sendAction:_action to:_target from:self]; }
@end
@interface NSToolbarItemGroup : NSToolbarItem @property(copy) NSArray *subitems; @property NSInteger selectionMode, controlRepresentation, selectedIndex; @end
@implementation NSToolbarItemGroup
+ (instancetype)_mwWith:(NSString *)i count:(NSUInteger)n mode:(NSInteger)m labels:(NSArray *)l target:(id)t action:(SEL)a set:(void (^)(NSToolbarItem *, NSUInteger))h {
    NSToolbarItemGroup *g = [[[self alloc] initWithItemIdentifier:i] autorelease]; NSMutableArray *s = [NSMutableArray array]; g.selectionMode = m; g.target = t; g.action = a; g.selectedIndex = -1;
    for (NSUInteger k = 0; k < n; k++) { NSToolbarItem *x = [[[NSToolbarItem alloc] initWithItemIdentifier:[NSString stringWithFormat:@"%@.%lu", i, (unsigned long)k]] autorelease]; if (k < [l count]) x.label = l[k]; h(x, k); x.tag = (NSInteger)k; x.target = g; x.action = @selector(_mwChose:); x.autovalidates = NO; [s addObject:x]; }
    g.subitems = s; return g;
}
+ (instancetype)groupWithItemIdentifier:(NSString *)i titles:(NSArray *)t selectionMode:(NSInteger)m labels:(NSArray *)l target:(id)g action:(SEL)a { return [self _mwWith:i count:[t count] mode:m labels:l target:g action:a set:^(NSToolbarItem *x, NSUInteger k) { x.title = t[k]; }]; }
+ (instancetype)groupWithItemIdentifier:(NSString *)i images:(NSArray *)t selectionMode:(NSInteger)m labels:(NSArray *)l target:(id)g action:(SEL)a { return [self _mwWith:i count:[t count] mode:m labels:l target:g action:a set:^(NSToolbarItem *x, NSUInteger k) { x.image = t[k]; }]; }
- (void)_mwChose:(NSToolbarItem *)x { _selectedIndex = x.tag; if (self.action) [NSApp sendAction:self.action to:self.target from:self]; }
- (void)dealloc { [_subitems release]; [super dealloc]; }
- (NSArray *)_mwItems { return self.view || ![_subitems count] ? @[self] : _subitems; }
- (void)validate { if (!self.view) for (NSToolbarItem *i in _subitems) [i validate]; }
@end
@interface NSSearchToolbarItem : NSToolbarItem @property(retain) NSSearchField *searchField; @property CGFloat preferredWidthForSearchField; @property BOOL resignsFirstResponderWithCancel; @end
@implementation NSSearchToolbarItem
- (instancetype)initWithItemIdentifier:(NSString *)i { if ((self = [super initWithItemIdentifier:i])) { _preferredWidthForSearchField = 200; _searchField = [[NSSearchField alloc] initWithFrame:NSMakeRect(0, 0, 200, 24)]; } return self; }
- (void)dealloc { [_searchField release]; [super dealloc]; }
- (NSView *)view { return _searchField; }
- (void)beginSearchInteraction { [_searchField.window makeFirstResponder:_searchField]; } - (void)endSearchInteraction { [_searchField.window makeFirstResponder:nil]; }
@end
@interface NSMenuToolbarItem : NSToolbarItem @property(retain) NSMenu *menu; @property BOOL showsIndicator; @end
@implementation NSMenuToolbarItem
- (instancetype)initWithItemIdentifier:(NSString *)i { if ((self = [super initWithItemIdentifier:i])) _showsIndicator = YES; return self; }
- (void)dealloc { [_menu release]; [super dealloc]; }
- (void)validate { self.enabled = _menu.numberOfItems > 0 || self.action; }
- (void)_mwSend { if (self.action) { [super _mwSend]; return; } NSView *b = self->_button; if (_menu && b.window) [_menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, b.isFlipped ? NSMaxY(b.bounds) : 0) inView:b]; }
@end
@interface NSTrackingSeparatorToolbarItem : NSToolbarItem @property(retain) NSSplitView *splitView; @property NSInteger dividerIndex; @end
@implementation NSTrackingSeparatorToolbarItem
+ (instancetype)trackingSeparatorToolbarItemWithIdentifier:(NSString *)i splitView:(NSSplitView *)s dividerIndex:(NSInteger)n { NSTrackingSeparatorToolbarItem *t = [[[self alloc] initWithItemIdentifier:i] autorelease]; t.splitView = s; t.dividerIndex = n; return t; }
- (void)dealloc { [_splitView release]; [super dealloc]; }
@end

@implementation NSToolbar
- (instancetype)initWithIdentifier:(NSString *)i { if ((self = [super init])) { _identifier = [i copy]; _visible = _showsBaselineSeparator = YES; _items = [[NSMutableArray alloc] init]; } return self; }
- (instancetype)init { return [self initWithIdentifier:@""]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self initWithIdentifier:[c decodeObjectForKey:@"NSToolbarIdentifier"] ?: @""])) return nil;
    _nib = [[c decodeObjectForKey:@"NSToolbarIBDefaultItems"] copy]; _nibAll = [[c decodeObjectForKey:@"NSToolbarIBIdentifiedItems"] copy]; _nibPick = [[c decodeObjectForKey:@"NSToolbarIBSelectableItems"] copy];
    _displayMode = (NSUInteger)[c decodeIntegerForKey:@"NSToolbarDisplayMode"]; _delegate = [c decodeObjectForKey:@"NSToolbarDelegate"];
    if ([c containsValueForKey:@"NSToolbarPrefersToBeShown"]) _visible = [c decodeBoolForKey:@"NSToolbarPrefersToBeShown"];
    return self;
}
- (void)dealloc { for (NSToolbarItem *i in _items) i->_bar = nil; [_identifier release]; [_items release]; [_selectedItemIdentifier release]; [_centeredItemIdentifier release]; [_centeredItemIdentifiers release]; [_nib release]; [_nibAll release]; [_nibPick release]; [super dealloc]; }
/* an item by its identifier: the nib's, the delegate's, or one of the system's */
- (NSToolbarItem *)_mwItem:(NSString *)i {
    NSToolbarItem *it = [_nibAll objectForKey:i];
    if (!it && [_delegate respondsToSelector:@selector(toolbar:itemForItemIdentifier:willBeInsertedIntoToolbar:)] && ![i hasPrefix:@"NSToolbarFlexible"] && ![i isEqual:NSToolbarSpaceItemIdentifier] && ![i isEqual:NSToolbarSeparatorItemIdentifier])
        it = [(id<_MWItems>)_delegate toolbar:self itemForItemIdentifier:i willBeInsertedIntoToolbar:YES];
    if (it) return it;
    if (![i hasPrefix:@"NSToolbar"]) return nil;
    return [[[NSToolbarItem alloc] initWithItemIdentifier:i] autorelease];
}
- (void)_mwLoad {
    if (_loaded) return;
    NSArray *names = [_delegate respondsToSelector:@selector(toolbarDefaultItemIdentifiers:)] ? [_delegate toolbarDefaultItemIdentifiers:self] : nil;
    if (!names && !_nib) return;
    _loaded = YES;
    if (_nib) { for (NSToolbarItem *i in _nib) if ([i isKindOfClass:[NSToolbarItem class]]) [self _mwAdd:i at:[_items count]]; }
    else for (NSString *i in names) [self _mwAdd:[self _mwItem:i] at:[_items count]];
}
- (void)_mwAdd:(NSToolbarItem *)i at:(NSUInteger)n {
    if (!i) return;
    [[NSNotificationCenter defaultCenter] postNotificationName:NSToolbarWillAddItemNotification object:self userInfo:@{@"item": i}];
    if ([_delegate respondsToSelector:@selector(toolbarWillAddItem:)]) [_delegate toolbarWillAddItem:[NSNotification notificationWithName:NSToolbarWillAddItemNotification object:self userInfo:@{@"item": i}]];
    i->_bar = self; if ([i isKindOfClass:[NSToolbarItemGroup class]]) for (NSToolbarItem *s in [(NSToolbarItemGroup *)i subitems]) s->_bar = self;
    [_items insertObject:i atIndex:MIN(n, [_items count])];
}
- (void)setDelegate:(id)d { _delegate = d; if (!_nib && !_loaded) [self _mwChanged]; }
- (NSArray *)items { [self _mwLoad]; return [[_items copy] autorelease]; }
- (void)setItems:(NSArray *)a { _loaded = YES; for (NSToolbarItem *i in _items) i->_bar = nil; [_items removeAllObjects]; for (NSToolbarItem *i in a) [self _mwAdd:i at:[_items count]]; [self _mwChanged]; }
- (void)setItemIdentifiers:(NSArray *)a { NSMutableArray *n = [NSMutableArray array]; for (NSString *i in a) { NSToolbarItem *it = nil; for (NSToolbarItem *x in _items) if ([x.itemIdentifier isEqual:i]) it = x; if (!it) it = [self _mwItem:i]; if (it) [n addObject:it]; } [self setItems:n]; }
- (NSArray *)itemIdentifiers { return [[self items] valueForKey:@"itemIdentifier"]; }
- (NSArray *)visibleItems { return [self items]; }
- (void)insertItemWithItemIdentifier:(NSString *)i atIndex:(NSInteger)n { [self _mwLoad]; if (n < 0) return; [self _mwAdd:[self _mwItem:i] at:(NSUInteger)n]; [self _mwChanged]; }
- (void)removeItemAtIndex:(NSInteger)n {
    [self _mwLoad]; if (n < 0 || n >= (NSInteger)[_items count]) return;
    NSToolbarItem *i = [[_items[(NSUInteger)n] retain] autorelease]; i->_bar = nil; [_items removeObjectAtIndex:(NSUInteger)n];
    [[NSNotificationCenter defaultCenter] postNotificationName:NSToolbarDidRemoveItemNotification object:self userInfo:@{@"item": i}]; [self _mwChanged];
}
- (void)removeItemWithItemIdentifier:(NSString *)i { for (NSToolbarItem *x in [self items]) if ([x.itemIdentifier isEqual:i]) [self removeItemAtIndex:(NSInteger)[_items indexOfObjectIdenticalTo:x]]; }
- (void)setVisible:(BOOL)v { if (v == _visible) return; _visible = v; [self _mwChanged]; }
- (void)setDisplayMode:(NSUInteger)m { if (m == _displayMode) return; _displayMode = m; [self _mwChanged]; }
- (void)setSelectedItemIdentifier:(NSString *)i { if (i == _selectedItemIdentifier || [i isEqual:_selectedItemIdentifier]) return; [_selectedItemIdentifier release]; _selectedItemIdentifier = [i copy]; [self _mwChanged]; }
- (void)_mwSetWindow:(NSWindow *)w { _win = w; }
- (void)_mwChanged { [_win _mwToolbarChanged]; }
- (void)validateVisibleItems { for (NSToolbarItem *i in _items) [i validate]; }
- (NSArray *)_mwSelectable { return [_delegate respondsToSelector:@selector(toolbarSelectableItemIdentifiers:)] ? [_delegate toolbarSelectableItemIdentifiers:self] : [_nibPick valueForKey:@"itemIdentifier"]; }
- (void)_mwPick:(NSToolbarItem *)i { if ([[self _mwSelectable] containsObject:i.itemIdentifier]) self.selectedItemIdentifier = i.itemIdentifier; }
- (void)runCustomizationPalette:(id)s {} - (BOOL)customizationPaletteIsRunning { return NO; }
- (NSDictionary *)configurationDictionary { return @{}; } - (void)setConfigurationFromDictionary:(NSDictionary *)d {}
@end

/* ======================================================================= the strip */
@interface _MWToolbarButton : NSControl { @public NSToolbarItem *item; BOOL labels, on; } @end
@implementation _MWToolbarButton
- (BOOL)isFlipped { return YES; } - (BOOL)acceptsFirstResponder { return NO; }
- (CGFloat)wanted {
    CGFloat w = item.image ? 32 : ceil(mw_text_size(item.title ?: item.label, [NSFont systemFontOfSize:13]).width) + 16;
    return labels ? fmax(w, ceil(mw_text_size(item.label, [NSFont systemFontOfSize:11]).width) + 10) : w;
}
- (void)drawRect:(NSRect)r {
    NSRect b = self.bounds, top = NSMakeRect(0, 4, b.size.width, labels ? b.size.height - 22 : b.size.height - 8);
    if (on || self.isHighlighted) mw_fill_round(mw_glass_on() ? NSInsetRect(b, 1, labels ? 2 : 6) : NSInsetRect(b, 1, 2), mw_glass_on() ? 13 : 5, [[NSColor labelColor] colorWithAlphaComponent:self.isHighlighted ? 0.16 : 0.1]);
    CGFloat a = self.isEnabled ? 1 : 0.35; NSColor *c = on ? [NSColor controlAccentColor] : [NSColor labelColor];
    if (item.image) {
        NSSize z = item.image.size; CGFloat most = labels ? 28 : 20, k = z.width > 0 && z.height > 0 ? fmin(1, fmin(most / z.width, most / z.height)) : 1; if ([item.image _mwSymbol]) { z = NSMakeSize(18, 18); k = 1; }
        z.width *= k; z.height *= k;
        mw_draw_image(item.image, NSMakeRect(NSMidX(top) - z.width / 2, NSMidY(top) - z.height / 2, z.width, z.height), item.image.isTemplate ? c : nil, a);
    } else mw_draw_text_in(item.title ?: (labels ? @"" : item.label), top, [NSFont systemFontOfSize:13], [c colorWithAlphaComponent:c.alphaComponent * a], NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES);
    if (labels) mw_draw_text_in(item.label, NSMakeRect(0, b.size.height - 19, b.size.width, 15), [NSFont systemFontOfSize:11], [c colorWithAlphaComponent:c.alphaComponent * a], NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES);
}
- (void)mouseDown:(NSEvent *)e { if (self.isEnabled) self.highlighted = YES; }
- (void)mouseUp:(NSEvent *)e { BOOL was = self.isHighlighted; self.highlighted = NO; if (was && NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) [self performClick:nil]; }
- (void)performClick:(id)s { if (self.isEnabled) { [[self retain] autorelease]; [item _mwSend]; } }
- (NSString *)stringValue { return item.label; }
@end
/* a button of the app's in a toolbar of glass, on the pill it shares with those next to it */
BOOL mw_in_pill(NSView *v) { return mw_glass_on() && [v isKindOfClass:[NSButton class]] && [v.superview isKindOfClass:[_MWToolbarView class]] && [(NSButton *)v isBordered] && ![_MWToolbarView labelsIn:[(_MWToolbarView *)v.superview _mwBar]]; }
@implementation _MWToolbarView { NSToolbar *_bar; }
- (BOOL)isFlipped { return YES; }
- (void)dealloc { [_bar release]; [super dealloc]; } - (NSToolbar *)_mwBar { return _bar; }
+ (BOOL)labelsIn:(NSToolbar *)t { return t.displayMode == 1 || t.displayMode == 3 || (t.displayMode == 0 && [[t _mwSelectable] count]); }
+ (CGFloat)heightFor:(NSToolbar *)t { return t && t.isVisible && [[t items] count] ? [self labelsIn:t] ? 58 : 40 : 0; }
- (void)show:(NSToolbar *)t { [t retain]; [_bar release]; _bar = t; [self arrange]; }
- (void)setFrameSize:(NSSize)s { [super setFrameSize:s]; [self arrange]; }
/* with the glass on, the buttons that are together share a pill of it */
- (void)_mwGlass {
    NSRect run = NSZeroRect; NSArray *all = [self.subviews sortedArrayUsingComparator:^NSComparisonResult(NSView *a, NSView *b) { return a.frame.origin.x < b.frame.origin.x ? -1 : a.frame.origin.x > b.frame.origin.x; }];
    for (NSUInteger i = 0; i <= all.count; i++) {
        NSView *v = i < all.count ? all[i] : nil; BOOL mine = !v.isHidden && ([v isKindOfClass:[_MWToolbarButton class]] || mw_in_pill(v)); NSRect f = mine ? v.frame : NSZeroRect;
        if (run.size.width > 0 && (!mine || f.origin.x > NSMaxX(run) + 9)) { CGFloat w = fmax(run.size.width + 6, 34), h = 32; mw_glass(NSMakeRect(round(NSMidX(run) - w / 2), round((self.bounds.size.height - 1 - h) / 2), w, h), h / 2, nil, 0); run = NSZeroRect; }
        if (mine) run = run.size.width > 0 ? NSUnionRect(run, f) : f;
    }
}
- (void)drawRect:(NSRect)r { if (mw_glass_on()) { if (![_MWToolbarView labelsIn:_bar]) [self _mwGlass]; return; } if (_bar.showsBaselineSeparator) { [[NSColor separatorColor] set]; NSRectFill(NSMakeRect(0, self.bounds.size.height - 1, self.bounds.size.width, 1)); } }
- (void)arrange {
    BOOL labels = [_MWToolbarView labelsIn:_bar]; CGFloat W = self.bounds.size.width, H = self.bounds.size.height - 1, used = 8; int flex = 0;
    NSMutableArray *all = [NSMutableArray array], *views = [NSMutableArray array]; NSMutableData *widths = [NSMutableData data];
    for (NSToolbarItem *i in [_bar items]) if (!i.isHidden) [all addObjectsFromArray:[i _mwItems]];
    for (NSToolbarItem *i in all) {
        NSString *n = i.itemIdentifier; CGFloat w = 0; id v = [NSNull null];
        if ([n isEqualToString:NSToolbarFlexibleSpaceItemIdentifier]) { w = -1; flex++; }
        else if ([n isEqualToString:NSToolbarSpaceItemIdentifier]) w = 24;
        else if ([n rangeOfString:@"Separator"].location != NSNotFound && !i.view && !i.image) w = 8;
        else if (i.view) {
            NSSize s = i.view.frame.size, in = i.view.intrinsicContentSize;
            if ((s.width < 2 || !i.view.translatesAutoresizingMaskIntoConstraints) && in.width > 0) s.width = in.width;
            if ([i.view isKindOfClass:[NSSearchField class]]) s.width = fmax(s.width, 140);
            if ((s.height < 2 || !i.view.translatesAutoresizingMaskIntoConstraints) && in.height > 0) s.height = in.height;
            if ([i respondsToSelector:@selector(preferredWidthForSearchField)]) s = NSMakeSize([(NSSearchToolbarItem *)i preferredWidthForSearchField], 24);
            if (i.minSize.width > 0) s.width = fmax(s.width, i.minSize.width); if (i.maxSize.width > 0) s.width = fmin(s.width, fmax(i.maxSize.width, i.minSize.width)); if (i.minSize.height > 0) s.height = fmax(s.height, i.minSize.height);
            s.height = fmin(s.height, H - (labels ? 20 : 6)); v = i.view; w = s.width;
            [i.view setFrameSize:s];
        } else {
            _MWToolbarButton *b = (id)i->_button;
            if (!b) { b = [[_MWToolbarButton alloc] initWithFrame:NSZeroRect]; b->item = i; i->_button = b; }
            b->labels = labels; b->on = _bar.selectedItemIdentifier && [n isEqualToString:_bar.selectedItemIdentifier]; b.enabled = i.isEnabled; b.toolTip = i.toolTip; b.needsDisplay = YES; v = b; w = [b wanted];
        }
        [views addObject:v]; [widths appendBytes:&w length:sizeof w]; if (w > 0) used += w + 6;
    }
    for (NSView *v in [[self.subviews copy] autorelease]) if ([views indexOfObjectIdenticalTo:v] == NSNotFound) [v removeFromSuperview];
    const CGFloat *w = widths.bytes; CGFloat x = 8, gap = flex && W > used + 2 ? (W - used - 2) / flex : 0;
    for (NSUInteger k = 0; k < [all count]; k++) {
        if (w[k] < 0) { x += gap; continue; }
        NSView *v = views[k];
        if ((id)v != [NSNull null]) {
            BOOL button = [v isKindOfClass:[_MWToolbarButton class]]; NSSize s = button ? NSMakeSize(w[k], H) : v.frame.size;
            if (v.superview != self) [self addSubview:v];
            [v setFrame:NSMakeRect(round(x), button ? 0 : round(((labels ? H - 18 : H) - s.height) / 2), s.width, s.height)];
            v.hidden = x + s.width > W + 1;
        }
        x += w[k] + 6;
    }
    self.needsDisplay = YES;
}
@end

/* ======================================================================= the tabs of a settings window as items of its toolbar (NSTabViewController, session.m) */
@interface NSTabViewController : NSViewController @property (copy) NSArray *tabViewItems; @property NSInteger selectedTabViewItemIndex; @end
@interface NSTabViewItem (ScionImage) @property (retain) NSImage *image; @property (retain) NSViewController *viewController; @end
@implementation NSTabViewController (ScionToolbar)
- (void)_toolbar:(NSArray *)names {
    NSWindow *w = self.view.window; if (!w) return; NSToolbar *t = w.toolbar;
    if (t.delegate != (id)self || t.items.count != names.count) { t = [[[NSToolbar alloc] initWithIdentifier:@"NSTabViewController"] autorelease]; t.delegate = (id)self; t.displayMode = 1; t.allowsUserCustomization = NO; w.toolbar = t; }
    t.selectedItemIdentifier = [NSString stringWithFormat:@"%ld", (long)self.selectedTabViewItemIndex];
}
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)t { NSMutableArray *a = [NSMutableArray array]; for (NSUInteger i = 0; i < self.tabViewItems.count; i++) [a addObject:[NSString stringWithFormat:@"%lu", (unsigned long)i]]; return a; }
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)t { return [self toolbarDefaultItemIdentifiers:t]; } - (NSArray *)toolbarSelectableItemIdentifiers:(NSToolbar *)t { return [self toolbarDefaultItemIdentifiers:t]; }
- (NSToolbarItem *)toolbar:(NSToolbar *)t itemForItemIdentifier:(NSString *)n willBeInsertedIntoToolbar:(BOOL)f {
    NSUInteger k = (NSUInteger)n.integerValue; if (k >= self.tabViewItems.count) return nil; NSTabViewItem *i = self.tabViewItems[k]; NSToolbarItem *b = [[[NSToolbarItem alloc] initWithItemIdentifier:n] autorelease];
    b.label = i.label.length ? i.label : i.viewController.title ?: @""; b.image = i.image; b.target = self; b.action = @selector(_pickItem:); return b;
}
- (void)_pickItem:(NSToolbarItem *)b { self.selectedTabViewItemIndex = b.itemIdentifier.integerValue; }
@end
