/* tabview.m — NSTabView: a row of tabs over the chosen item's view, or that view alone (the types without tabs, which programs that
 * draw their own tabs use: iTerm2). */
#import "internal.h"
@interface NSView (MWNibDecode) - (void)_mwDecodeNib:(NSCoder *)c; @end
@interface NSObject (ScionTabs) - (BOOL)tabView:(id)t shouldSelectTabViewItem:(id)i; - (void)tabView:(id)t willSelectTabViewItem:(id)i; - (void)tabView:(id)t didSelectTabViewItem:(id)i; - (void)tabViewDidChangeNumberOfTabViewItems:(id)t; @end
@interface NSTabViewItem () @property(readwrite, assign) NSTabView *tabView; @end
@implementation NSTabViewItem { NSView *_view; }
- (instancetype)init { return [self initWithIdentifier:nil]; }
- (instancetype)initWithIdentifier:(id)i { if ((self = [super init])) self.identifier = i; return self; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super init])) { self.identifier = [c decodeObjectForKey:@"NSIdentifier"]; self.view = [c decodeObjectForKey:@"NSView"]; self.label = [c decodeObjectForKey:@"NSLabel"]; self.color = [c decodeObjectForKey:@"NSColor"]; }
    return self;
}
+ (instancetype)tabViewItemWithViewController:(NSViewController *)vc { NSTabViewItem *t = [[[self alloc] initWithIdentifier:nil] autorelease]; t.viewController = vc; t.view = vc.view; t.label = vc.title; return t; }
- (NSUInteger)tabState { return _tabView.selectedTabViewItem == self ? 0 : 1; }   /* NSSelectedTab, NSBackgroundTab */
- (NSView *)view { return _view ?: _viewController.view; }
- (void)setView:(NSView *)v {
    if (v == _view) return;
    BOOL shown = _tabView.selectedTabViewItem == self;
    if (shown) [_view removeFromSuperview];
    [_view release]; _view = [v retain];
    if (shown) [_tabView selectTabViewItem:self];
}
- (void)dealloc { [_label release]; [_view release]; [_identifier release]; [_viewController release]; [_toolTip release]; [_color release]; [_initialFirstResponder release]; [super dealloc]; }
@end

@implementation NSTabView { NSMutableArray<NSTabViewItem *> *_items; NSTabViewItem *_chosen; NSSegmentedControl *_bar; }
- (void)dealloc { for (NSTabViewItem *i in _items) i.tabView = nil; [_items release]; [_bar release]; [super dealloc]; }
- (NSMutableArray *)_list { return _items ?: (_items = [[NSMutableArray alloc] init]); }
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    static const uint8_t type[] = {0, 1, 2, 3, 4, 5, 6, 0};
    _tabViewType = type[[c decodeIntegerForKey:@"NSTvFlags"] & 7];
    for (NSTabViewItem *i in [c decodeObjectForKey:@"NSTabViewItems"]) { [[self _list] addObject:i]; i.tabView = self; }
    [self selectTabViewItem:[c decodeObjectForKey:@"NSSelectedTabViewItem"] ?: _items.firstObject]; [self _tabs];
}
- (BOOL)_hasTabs { return _tabViewType <= 3; }   /* (ponytail: tabs at the left, right or bottom are drawn at the top) */
- (NSRect)contentRect { NSRect b = self.bounds; if ([self _hasTabs]) { if (!self.isFlipped) b.size.height -= 30; else { b.origin.y += 30; b.size.height -= 30; } } return b; }
- (NSSize)_mwLeast {   /* what the constraints in its pages need */
    NSSize m = {0, 0}; for (NSTabViewItem *i in _items) { NSSize s = mw_least_size(i.view); m.width = fmax(m.width, s.width); m.height = fmax(m.height, s.height); }
    if (m.width > 0 && [self _hasTabs]) m.height += 30; return m;
}
- (BOOL)isFlipped { return YES; }
- (NSSize)minimumSize { return NSMakeSize(0, [self _hasTabs] ? 30 : 0); }
- (void)_tabs {   /* the buttons, after a change */
    [_bar removeFromSuperview]; [_bar release]; _bar = nil;
    if (![self _hasTabs] || !_items.count) return;
    NSMutableArray *names = [NSMutableArray array]; for (NSTabViewItem *i in _items) [names addObject:i.label ?: @""];
    _bar = [[NSSegmentedControl segmentedControlWithLabels:names trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(_pick:)] retain];
    if (_chosen) _bar.selectedSegment = (NSInteger)[_items indexOfObjectIdenticalTo:_chosen];
    [self addSubview:_bar]; [self _placeBar];
}
- (void)_placeBar {
    NSRect b = self.bounds; NSSize s = _bar.frame.size;
    [_bar setFrameOrigin:NSMakePoint(floor((b.size.width - s.width) / 2), self.isFlipped ? 2 : b.size.height - s.height - 2)];
}
- (void)drawRect:(NSRect)r { if (!mw_glass_on() || ![self _hasTabs] || !_items.count) return; NSRect b = self.bounds; b.size.height -= 13; if (self.isFlipped) b.origin.y += 13; mw_glass_panel(b, 12); }   /* the page's pane, with the tabs astride its top edge */
- (void)_pick:(NSSegmentedControl *)s { [self selectTabViewItemAtIndex:s.selectedSegment]; if (_chosen) s.selectedSegment = [self indexOfTabViewItem:_chosen]; }
- (BOOL)_mwBound:(NSString *)b value:(id)v {   /* bindings: the page chosen, by index or label */
    if ([b isEqualToString:@"selectedIndex"]) { NSInteger i = [v integerValue]; if (v && i >= 0 && i < [self numberOfTabViewItems]) [self selectTabViewItemAtIndex:i]; return YES; }
    if ([b isEqualToString:@"selectedLabel"]) { for (NSTabViewItem *i in [self tabViewItems]) if ([i.label isEqual:v]) { [self selectTabViewItem:i]; break; } return YES; }
    return NO;
}
- (void)setTabViewType:(NSUInteger)t { _tabViewType = t; [self _tabs]; _chosen.view.frame = self.contentRect; }
- (void)setFrameSize:(NSSize)s { [super setFrameSize:s]; [self _placeBar]; _chosen.view.frame = self.contentRect; }
- (void)_changed { [self _tabs]; if ([_delegate respondsToSelector:@selector(tabViewDidChangeNumberOfTabViewItems:)]) [_delegate tabViewDidChangeNumberOfTabViewItems:self]; }
- (void)addTabViewItem:(NSTabViewItem *)i { [self insertTabViewItem:i atIndex:(NSInteger)_items.count]; }
- (void)insertTabViewItem:(NSTabViewItem *)i atIndex:(NSInteger)n {
    [[self _list] insertObject:i atIndex:(NSUInteger)n]; i.tabView = self;
    if (_items.count == 1) [self selectTabViewItem:i];
    [self _changed];
}
- (void)removeTabViewItem:(NSTabViewItem *)i {
    NSUInteger n = [_items indexOfObjectIdenticalTo:i]; if (n == NSNotFound) return;
    [[i retain] autorelease];
    if (i == _chosen && _items.count > 1) [self selectTabViewItemAtIndex:n + 1 < _items.count ? (NSInteger)n + 1 : (NSInteger)n - 1];
    if (i == _chosen) { [i.view removeFromSuperview]; _chosen = nil; }   /* the last one, or the delegate would not leave it */
    [_items removeObjectAtIndex:n]; i.tabView = nil;
    [self _changed];
}
- (void)selectTabViewItem:(NSTabViewItem *)i {
    if (i && [_items indexOfObjectIdenticalTo:i] == NSNotFound) return;
    NSView *v = i.view;
    if (i != _chosen) {
        if (i && [_delegate respondsToSelector:@selector(tabView:shouldSelectTabViewItem:)] && ![_delegate tabView:self shouldSelectTabViewItem:i]) return;
        if (i && [_delegate respondsToSelector:@selector(tabView:willSelectTabViewItem:)]) [_delegate tabView:self willSelectTabViewItem:i];
    }
    NSTabViewItem *old = _chosen; _chosen = i;
    if (old != i) [old.view removeFromSuperview];
    if (v) { v.frame = self.contentRect; v.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; if (v.superview != self) [self addSubview:v]; }
    if (_bar && i) _bar.selectedSegment = [self indexOfTabViewItem:i];
    if (i.initialFirstResponder) [self.window makeFirstResponder:i.initialFirstResponder];
    if (old != i && i) { mw_store_binding(self, @"selectedIndex", @([self indexOfTabViewItem:i])); mw_store_binding(self, @"selectedLabel", i.label); }
    if (old != i && [_delegate respondsToSelector:@selector(tabView:didSelectTabViewItem:)]) [_delegate tabView:self didSelectTabViewItem:i];
    [self setNeedsDisplay:YES];
}
- (void)selectTabViewItemAtIndex:(NSInteger)i { if (i >= 0 && i < (NSInteger)_items.count) [self selectTabViewItem:_items[(NSUInteger)i]]; }
- (void)selectTabViewItemWithIdentifier:(id)x { NSInteger i = [self indexOfTabViewItemWithIdentifier:x]; if (i != NSNotFound) [self selectTabViewItemAtIndex:i]; }
- (void)takeSelectedTabViewItemFromSender:(id)s { [self selectTabViewItemAtIndex:[s respondsToSelector:@selector(selectedSegment)] ? [s selectedSegment] : [s respondsToSelector:@selector(indexOfSelectedItem)] ? [s indexOfSelectedItem] : -1]; }
- (void)selectFirstTabViewItem:(id)s { [self selectTabViewItemAtIndex:0]; }
- (void)selectLastTabViewItem:(id)s { [self selectTabViewItemAtIndex:(NSInteger)_items.count - 1]; }
- (void)selectNextTabViewItem:(id)s { if (_chosen) [self selectTabViewItemAtIndex:[self indexOfTabViewItem:_chosen] + 1]; }
- (void)selectPreviousTabViewItem:(id)s { if (_chosen) [self selectTabViewItemAtIndex:[self indexOfTabViewItem:_chosen] - 1]; }
- (NSArray *)tabViewItems { return _items ? [[_items copy] autorelease] : @[]; }
- (void)setTabViewItems:(NSArray *)a { for (NSTabViewItem *i in self.tabViewItems) [self removeTabViewItem:i]; for (NSTabViewItem *i in a) [self addTabViewItem:i]; }
- (NSInteger)numberOfTabViewItems { return (NSInteger)_items.count; }
- (NSTabViewItem *)selectedTabViewItem { return _chosen; }
- (NSTabViewItem *)tabViewItemAtIndex:(NSInteger)i { return _items[(NSUInteger)i]; }
- (NSInteger)indexOfTabViewItem:(NSTabViewItem *)i { NSUInteger n = _items ? [_items indexOfObjectIdenticalTo:i] : NSNotFound; return (NSInteger)n; }
- (NSInteger)indexOfTabViewItemWithIdentifier:(id)x { NSInteger n = 0; for (NSTabViewItem *i in _items) { if ([i.identifier isEqual:x]) return n; n++; } return NSNotFound; }
- (NSFont *)font { return [NSFont systemFontOfSize:13]; } - (void)setFont:(NSFont *)f { }
- (BOOL)drawsBackground { return NO; } - (void)setDrawsBackground:(BOOL)f { }
- (BOOL)allowsTruncatedLabels { return NO; } - (void)setAllowsTruncatedLabels:(BOOL)f { }
- (NSUInteger)controlSize { return 0; } - (void)setControlSize:(NSUInteger)s { }
- (NSUInteger)tabPosition { return _tabViewType < 4 ? _tabViewType + 1 : 0; } - (void)setTabPosition:(NSUInteger)p { self.tabViewType = p ? p - 1 : 6; }
- (NSUInteger)tabViewBorderType { return 0; } - (void)setTabViewBorderType:(NSUInteger)t { }
@end

@implementation NSTabViewItem (ScionImage) - (NSImage *)image { return objc_getAssociatedObject(self, "mw_image"); } - (void)setImage:(NSImage *)i { objc_setAssociatedObject(self, "mw_image", i, OBJC_ASSOCIATION_RETAIN); } @end
@interface NSTabViewController : NSViewController @end @implementation NSTabViewController (ScionTabView) - (id)tabView { NSTabView *t = objc_getAssociatedObject(self, "mw_tabs"); if (!t) { t = [[[NSTabView alloc] initWithFrame:NSZeroRect] autorelease]; [self setTabView:t]; } return t; } - (void)setTabView:(id)v { objc_setAssociatedObject(self, "mw_tabs", v, OBJC_ASSOCIATION_RETAIN); } @end   /* (it shows the items itself: session.m) */
