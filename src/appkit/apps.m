/* apps.m — the parts of AppKit and QuartzCore that editors and terminals (TextMate, iTerm2, BBEdit) build on and that no other file
 * has: split views and their controller, combo boxes, token fields, text tables and attachments, spelling, help and printing (which
 * say what they cannot do), layer animations, and the calls around them. */
#import "internal.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
@interface NSView (MWNibDecode) - (void)_mwDecodeNib:(NSCoder *)c; @end
@interface NSTextField (ScionEditor) - (NSRect)_mwEditorFrame; @end
#define FIRST(o, s) ([(o) respondsToSelector:@selector(s)])

/* ---------------- NSSplitView: its subviews side by side (vertical) or one above another, with dividers to drag ---------------- */
@interface NSObject (ScionSplit) - (CGFloat)splitView:(id)s constrainMinCoordinate:(CGFloat)p ofSubviewAt:(NSInteger)i; - (CGFloat)splitView:(id)s constrainMaxCoordinate:(CGFloat)p ofSubviewAt:(NSInteger)i; - (CGFloat)splitView:(id)s constrainSplitPosition:(CGFloat)p ofSubviewAt:(NSInteger)i;
- (BOOL)splitView:(id)s canCollapseSubview:(NSView *)v; - (BOOL)splitView:(id)s shouldAdjustSizeOfSubview:(NSView *)v; - (void)splitView:(id)s resizeSubviewsWithOldSize:(NSSize)o; - (void)splitViewDidResizeSubviews:(NSNotification *)n; - (void)splitViewWillResizeSubviews:(NSNotification *)n; - (NSRect)splitView:(id)s effectiveRect:(NSRect)r forDrawnRect:(NSRect)d ofDividerAtIndex:(NSInteger)i; @end
extern NSString *const NSSplitViewDidResizeSubviewsNotification; NSNotificationName const NSSplitViewWillResizeSubviewsNotification = @"NSSplitViewWillResizeSubviewsNotification";
@interface NSSplitView (ScionParts) - (void)adjustSubviews; - (CGFloat)minPossiblePositionOfDividerAtIndex:(NSInteger)i; - (CGFloat)maxPossiblePositionOfDividerAtIndex:(NSInteger)i; - (void)setPosition:(CGFloat)p ofDividerAtIndex:(NSInteger)i; - (void)drawDividerInRect:(NSRect)r; @end
@interface NSObject (ScionHosting) - (NSSize)_mwMost; @end
@implementation NSSplitView { BOOL _busy, _placed; id _splitDelegate; NSInteger _style, _dragging; NSString *_autosave; NSMutableDictionary *_holding; NSColor *_dividerColor; }
- (void)dealloc { [_autosave release]; [_holding release]; [_dividerColor release]; [super dealloc]; }
- (id)delegate { return _splitDelegate; } - (void)setDelegate:(id)d { _splitDelegate = d; }
- (NSInteger)dividerStyle { return _style ?: 1; } - (void)setDividerStyle:(NSInteger)s { _style = s; [self setNeedsDisplay:YES]; if (_placed) [self adjustSubviews]; }   /* 1 thick, 2 thin, 3 pane splitter */
- (CGFloat)dividerThickness { return _dividerThickness > 0 ? _dividerThickness : _style == 2 ? 1 : _style == 3 ? 10 : 9; }
- (NSColor *)dividerColor { return _dividerColor ?: [NSColor separatorColor]; }
- (NSString *)autosaveName { return _autosave; }
- (void)setAutosaveName:(NSString *)n { [_autosave autorelease]; _autosave = [n copy]; [self _restore]; }
- (BOOL)isFlipped { return YES; } - (BOOL)isOpaque { return NO; }
- (NSArray *)arrangedSubviews { return self.subviews; } - (void)addArrangedSubview:(NSView *)v { [self addSubview:v]; } - (void)insertArrangedSubview:(NSView *)v atIndex:(NSInteger)i { NSArray *s = self.subviews; if (i >= (NSInteger)[s count]) [self addSubview:v]; else [self addSubview:v positioned:NSWindowBelow relativeTo:s[(NSUInteger)i]]; } - (void)removeArrangedSubview:(NSView *)v { [v removeFromSuperview]; }
- (BOOL)arrangesAllSubviews { return YES; } - (void)setArrangesAllSubviews:(BOOL)f { }
- (float)holdingPriorityForSubviewAtIndex:(NSInteger)i { NSNumber *n = _holding[@(i)]; return n ? [n floatValue] : 250; } - (void)setHoldingPriority:(float)p forSubviewAtIndex:(NSInteger)i { if (!_holding) _holding = [[NSMutableDictionary alloc] init]; _holding[@(i)] = @(p); }
- (BOOL)isSubviewCollapsed:(NSView *)v { return v.isHidden || (self.isVertical ? v.frame.size.width : v.frame.size.height) <= 0; }
static CGFloat along(NSSplitView *s, NSRect r) { return s.isVertical ? r.size.width : r.size.height; }
static CGFloat start(NSSplitView *s, NSRect r) { return s.isVertical ? r.origin.x : r.origin.y; }
- (NSArray *)_shown { NSMutableArray *a = [NSMutableArray array]; for (NSView *v in self.subviews) if (!v.isHidden) [a addObject:v]; return a; }
/* lays the panes out with these sizes along the view's axis */
- (void)_place:(const CGFloat *)size of:(NSArray *)panes {
    if (_busy) return;
    _busy = YES; NSNotification *n = [NSNotification notificationWithName:NSSplitViewWillResizeSubviewsNotification object:self]; if (FIRST(_splitDelegate, splitViewWillResizeSubviews:)) [_splitDelegate splitViewWillResizeSubviews:n];
    [[NSNotificationCenter defaultCenter] postNotification:n];
    CGFloat at = 0, t = self.dividerThickness; NSSize b = self.bounds.size; NSUInteger i = 0;
    for (NSView *v in panes) { [v setFrame:self.isVertical ? NSMakeRect(at, 0, size[i], b.height) : NSMakeRect(0, at, b.width, size[i])]; at += size[i++] + t; }
    _busy = NO; _placed = YES; [self setNeedsDisplay:YES];
    n = [NSNotification notificationWithName:NSSplitViewDidResizeSubviewsNotification object:self]; if (FIRST(_splitDelegate, splitViewDidResizeSubviews:)) [_splitDelegate splitViewDidResizeSubviews:n];
    [[NSNotificationCenter defaultCenter] postNotification:n]; [self _save];
}
/* what the constraints inside the panes need */
- (NSSize)_mwLeast {
    CGFloat a = 0, x = 0; NSArray *p = [self _shown];
    for (NSView *v in p) { NSSize m = [v isKindOfClass:[NSSplitView class]] ? [(NSSplitView *)v _mwLeast] : mw_least_size(v); BOOL h = self.isVertical; a += h ? m.width : m.height; x = MAX(x, h ? m.height : m.width); }
    if ([p count]) a += self.dividerThickness * (CGFloat)([p count] - 1);
    return self.isVertical ? NSMakeSize(ceil(a), ceil(x)) : NSMakeSize(ceil(x), ceil(a));
}
- (void)_mwGrowWindow { NSWindow *w = self.window; if (!w || w.contentView != self) return; NSSize m = [self _mwLeast], s = self.frame.size; if (m.width > s.width || m.height > s.height) [w setContentSize:NSMakeSize(MAX(m.width, s.width), MAX(m.height, s.height))]; }
/* the thickness that its item in a split view controller sets (<= 0: none) */
- (CGFloat)_bound:(NSView *)v most:(BOOL)most { return [_splitDelegate respondsToSelector:_cmd] ? [_splitDelegate _bound:v most:most] : 0; }
/* the panes fill the view: those of the lowest holding priority that the delegate lets change take the difference, in proportion */
- (void)adjustSubviews {
    NSArray *p = [self _shown], *all = self.subviews; NSUInteger n = [p count]; if (!n) return;
    CGFloat total = along(self, self.bounds) - self.dividerThickness * (CGFloat)(n - 1), sum = 0, *s = calloc(n, sizeof *s), flex = 0; if (total < 0) total = 0;
    BOOL *can = calloc(n, sizeof *can); float low = 1e9f;
    for (NSUInteger i = 0; i < n; i++) { s[i] = MAX(0, along(self, [p[i] frame])); sum += s[i]; can[i] = !FIRST(_splitDelegate, splitView:shouldAdjustSizeOfSubview:) || [_splitDelegate splitView:self shouldAdjustSizeOfSubview:p[i]]; if (can[i]) low = MIN(low, [self holdingPriorityForSubviewAtIndex:(NSInteger)[all indexOfObjectIdenticalTo:p[i]]]); }
    NSUInteger k = 0; for (NSUInteger i = 0; i < n; i++) { can[i] = can[i] && [self holdingPriorityForSubviewAtIndex:(NSInteger)[all indexOfObjectIdenticalTo:p[i]]] <= low; if (can[i]) { flex += s[i]; k++; } }
    if (!k || flex + total - sum < 0) { flex = sum; k = n; for (NSUInteger i = 0; i < n; i++) can[i] = YES; }   /* nothing left to give: all of them */
    CGFloat left = total - (sum - flex), used = 0; NSUInteger last = n; for (NSUInteger i = 0; i < n; i++) if (can[i]) { s[i] = flex > 0 ? __builtin_floor(s[i] * left / flex) : __builtin_floor(left / (CGFloat)k); used += s[i]; last = i; }
    if (last < n) s[last] += left - used;
    CGFloat *least = calloc(n, sizeof *least); for (NSUInteger i = 0; i < n; i++) { NSSize m = mw_least_size(p[i]); least[i] = MAX(ceil(self.isVertical ? m.width : m.height), [self _bound:p[i] most:NO]); }
    for (NSUInteger i = 0; i < n; i++)   /* one that is too small for its contents takes from those that have room, the last first */
        for (NSUInteger j = n; s[i] < least[i] && j-- > 0; ) { CGFloat spare = MIN(least[i] - s[i], s[j] - MAX(least[j], 20)); if (j != i && spare > 0) { s[j] -= spare; s[i] += spare; } }
    for (NSUInteger i = 0; i < n; i++) {   /* and one of SwiftUI that has a size of its own, or an item with a maximum, gives the rest away */
        CGFloat top = [self _bound:p[i] most:YES]; if ([p[i] respondsToSelector:@selector(_mwMost)]) { NSSize m = [(id)p[i] _mwMost]; top = self.isVertical ? m.width : m.height; } else if (top <= 0) continue; CGFloat extra = s[i] - MAX(top, least[i]); if (extra <= 0) continue;
        for (NSUInteger j = n; j-- > 0; ) if (j != i && ![p[j] respondsToSelector:@selector(_mwMost)]) { s[i] -= extra; s[j] += extra; break; }
    }
    free(least);
    [self _place:s of:p]; free(s); free(can);
}
- (void)resizeSubviewsWithOldSize:(NSSize)o { if (FIRST(_splitDelegate, splitView:resizeSubviewsWithOldSize:)) { [_splitDelegate splitView:self resizeSubviewsWithOldSize:o]; [self setNeedsDisplay:YES]; } else [self adjustSubviews]; }
- (void)didAddSubview:(NSView *)v { [super didAddSubview:v]; v.autoresizingMask = NSViewNotSizable; v.translatesAutoresizingMaskIntoConstraints = YES; _placed = NO; [self setNeedsLayout:YES]; }
- (void)willRemoveSubview:(NSView *)v { [super willRemoveSubview:v]; _placed = NO; [self setNeedsLayout:YES]; }
- (void)layout { [super layout]; if (!_placed) [self adjustSubviews]; }
- (NSRect)_divider:(NSUInteger)i { NSArray *p = [self _shown]; if (i + 1 >= [p count]) return NSZeroRect; NSRect f = [p[i] frame]; CGFloat t = self.dividerThickness; return self.isVertical ? NSMakeRect(NSMaxX(f), 0, t, self.bounds.size.height) : NSMakeRect(0, NSMaxY(f), self.bounds.size.width, t); }
- (CGFloat)minPossiblePositionOfDividerAtIndex:(NSInteger)i { NSArray *p = [self _shown]; CGFloat m = i > 0 && i < (NSInteger)[p count] ? start(self, [p[(NSUInteger)i] frame]) : 0; return FIRST(_splitDelegate, splitView:constrainMinCoordinate:ofSubviewAt:) ? [_splitDelegate splitView:self constrainMinCoordinate:m ofSubviewAt:i] : m; }
- (CGFloat)maxPossiblePositionOfDividerAtIndex:(NSInteger)i {
    NSArray *p = [self _shown]; if (i + 1 >= (NSInteger)[p count]) return along(self, self.bounds);
    NSRect f = [p[(NSUInteger)i + 1] frame]; CGFloat m = start(self, f) + along(self, f) - self.dividerThickness;
    return FIRST(_splitDelegate, splitView:constrainMaxCoordinate:ofSubviewAt:) ? [_splitDelegate splitView:self constrainMaxCoordinate:m ofSubviewAt:i] : m;
}
- (void)setPosition:(CGFloat)at ofDividerAtIndex:(NSInteger)i {
    NSArray *p = [self _shown]; NSUInteger n = [p count], k = (NSUInteger)i; if (i < 0 || k + 1 >= n) return;
    if (!_placed) [self adjustSubviews];
    CGFloat lo = [self minPossiblePositionOfDividerAtIndex:i], hi = [self maxPossiblePositionOfDividerAtIndex:i]; at = MAX(lo, MIN(at, hi)); if (at < 0) at = 0;
    CGFloat *s = calloc(n, sizeof *s); for (NSUInteger j = 0; j < n; j++) s[j] = along(self, [p[j] frame]);
    CGFloat both = s[k] + s[k + 1], a = at - start(self, [p[k] frame]); s[k] = MAX(0, MIN(a, both)); s[k + 1] = both - s[k];
    [self _place:s of:p]; free(s);
}
- (void)_drag:(NSPoint)q { CGFloat at = (self.isVertical ? q.x : q.y) - self.dividerThickness / 2; if (FIRST(_splitDelegate, splitView:constrainSplitPosition:ofSubviewAt:)) at = [_splitDelegate splitView:self constrainSplitPosition:at ofSubviewAt:_dragging - 1]; [self setPosition:at ofDividerAtIndex:_dragging - 1]; }
- (NSInteger)_dividerAt:(NSPoint)q {
    for (NSUInteger i = 0; i + 1 < [[self _shown] count]; i++) {
        NSRect d = [self _divider:i], g = self.dividerThickness < 5 ? self.isVertical ? NSInsetRect(d, -3, 0) : NSInsetRect(d, 0, -3) : d;
        if (FIRST(_splitDelegate, splitView:effectiveRect:forDrawnRect:ofDividerAtIndex:)) g = [_splitDelegate splitView:self effectiveRect:g forDrawnRect:d ofDividerAtIndex:(NSInteger)i];
        if (NSPointInRect(q, g)) return (NSInteger)i;
    }
    return -1;
}
- (NSView *)hitTest:(NSPoint)p { NSPoint q = [self convertPoint:p fromView:self.superview]; return NSPointInRect(q, self.bounds) && [self _dividerAt:q] >= 0 ? self : [super hitTest:p]; }   /* (a thin divider is caught a little beside it) */
- (void)mouseDown:(NSEvent *)e { _dragging = [self _dividerAt:[self convertPoint:e.locationInWindow fromView:nil]] + 1; if (!_dragging) [super mouseDown:e]; }
- (void)mouseDragged:(NSEvent *)e { if (_dragging) [self _drag:[self convertPoint:e.locationInWindow fromView:nil]]; }
- (void)mouseUp:(NSEvent *)e { _dragging = 0; }
- (void)resetCursorRects { for (NSUInteger i = 0; i + 1 < [[self _shown] count]; i++) { NSRect d = [self _divider:i]; if (self.dividerThickness < 5) d = self.isVertical ? NSInsetRect(d, -3, 0) : NSInsetRect(d, 0, -3); [self addCursorRect:d cursor:self.isVertical ? [NSCursor resizeLeftRightCursor] : [NSCursor resizeUpDownCursor]]; } }
- (void)drawDividerInRect:(NSRect)r { if (_style == 2 || self.dividerThickness <= 2) { [self.dividerColor set]; NSRectFillUsingOperation(r, NSCompositingOperationSourceOver); return; } NSPoint c = NSMakePoint(NSMidX(r), NSMidY(r)); mw_fill_round(NSMakeRect(c.x - 2, c.y - 2, 4, 4), 2, self.dividerColor); }
- (void)drawRect:(NSRect)r { for (NSUInteger i = 0; i + 1 < [[self _shown] count]; i++) [self drawDividerInRect:[self _divider:i]]; }
/* where the dividers were, in the program's preferences */
- (NSString *)_key { return [@"NSSplitView Subview Frames " stringByAppendingString:_autosave]; }
- (void)_save { if (![_autosave length] || !self.window) return; NSMutableArray *a = [NSMutableArray array]; for (NSView *v in self.subviews) { NSRect f = v.frame; [a addObject:[NSString stringWithFormat:@"%f, %f, %f, %f, %@, NO", f.origin.x, f.origin.y, f.size.width, f.size.height, v.isHidden ? @"YES" : @"NO"]]; } [[NSUserDefaults standardUserDefaults] setObject:a forKey:[self _key]]; }
- (void)_restore {
    if (![_autosave length]) return;
    NSArray *a = [[NSUserDefaults standardUserDefaults] arrayForKey:[self _key]], *s = self.subviews; if (!a || [a count] != [s count]) return;
    NSUInteger i = 0; _busy = YES; for (NSString *f in a) { NSArray *n = [f componentsSeparatedByString:@", "]; if ([n count] > 3) [s[i] setFrame:NSMakeRect([n[0] doubleValue], [n[1] doubleValue], [n[2] doubleValue], [n[3] doubleValue])]; i++; }
    _busy = NO; [self adjustSubviews];
}
@end

/* what a pane has over or under it (a status bar, a filter): laid out in one view with it */
@interface NSSplitViewItemAccessoryViewController : NSViewController @property (nonatomic, getter=isHidden) BOOL hidden; @property BOOL automaticallyAppliesContentInsets; @property (retain) id preferredScrollEdgeEffectStyle; @end
@interface _MWPane : NSView { @public NSView *_main; NSArray *_top, *_bottom; } @end
@implementation _MWPane
- (void)dealloc { [_main release]; [_top release]; [_bottom release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
static CGFloat bar(NSSplitViewItemAccessoryViewController *c) { return c.isHidden ? 0 : MAX(c.view.fittingSize.height, 0) ?: c.view.frame.size.height; }
- (void)layout {
    [super layout]; NSRect b = self.bounds; CGFloat y = 0, e = b.size.height;
    for (NSSplitViewItemAccessoryViewController *c in _top) { CGFloat h = bar(c); c.view.hidden = c.isHidden; c.view.frame = NSMakeRect(0, y, b.size.width, h); y += h; }
    for (NSSplitViewItemAccessoryViewController *c in _bottom.reverseObjectEnumerator) { CGFloat h = bar(c); c.view.hidden = c.isHidden; e -= h; c.view.frame = NSMakeRect(0, e, b.size.width, h); }
    _main.frame = NSMakeRect(0, y, b.size.width, MAX(e - y, 0));
}
- (void)setFrameSize:(NSSize)s { [super setFrameSize:s]; [self layout]; }
@end
@implementation NSSplitViewItemAccessoryViewController - (void)setHidden:(BOOL)h { _hidden = h; self.view.superview.needsLayout = YES; } - (void)dealloc { [_preferredScrollEdgeEffectStyle release]; [super dealloc]; } @end
@interface NSSplitViewItem : NSObject { @public NSMutableArray *_topBars, *_bottomBars; _MWPane *_pane; } @property (retain) NSViewController *viewController; @property (nonatomic, getter=isCollapsed) BOOL collapsed; @property BOOL canCollapse, canCollapseFromWindowResize, springLoaded, allowsFullHeightLayout; @property CGFloat minimumThickness, maximumThickness, preferredThicknessFraction, automaticMaximumThickness; @property float holdingPriority;
@property NSInteger behavior, collapseBehavior, titlebarSeparatorStyle; @end
@implementation NSSplitViewItem
+ (instancetype)splitViewItemWithViewController:(NSViewController *)c { NSSplitViewItem *i = [[[self alloc] init] autorelease]; i.viewController = c; return i; }
+ (instancetype)sidebarWithViewController:(NSViewController *)c { NSSplitViewItem *i = [self splitViewItemWithViewController:c]; i.behavior = 1; i.canCollapse = YES; i.minimumThickness = 100; i.holdingPriority = 260; return i; }
+ (instancetype)contentListWithViewController:(NSViewController *)c { NSSplitViewItem *i = [self splitViewItemWithViewController:c]; i.behavior = 2; return i; }
+ (instancetype)inspectorWithViewController:(NSViewController *)c { NSSplitViewItem *i = [self sidebarWithViewController:c]; i.behavior = 3; i.minimumThickness = i.maximumThickness = 270; return i; }
- (instancetype)init { if ((self = [super init])) { _holdingPriority = 250; _minimumThickness = _maximumThickness = _preferredThicknessFraction = _automaticMaximumThickness = -1; } return self; }
- (instancetype)initWithCoder:(NSCoder *)c {   /* from a storyboard */
    if (!(self = [self init])) return nil;
    self.viewController = [c decodeObjectForKey:@"NSSplitViewItemViewController"]; self.behavior = [c decodeIntegerForKey:@"NSSplitViewItemBehavior"];
    if (_behavior == 1) { self.canCollapse = YES; self.minimumThickness = 100; self.holdingPriority = 260; }
    #define THICK(key, set) if ([c containsValueForKey:@"NSSplitViewItem" key]) self.set = [c decodeDoubleForKey:@"NSSplitViewItem" key]
    THICK("HoldingPriority", holdingPriority); THICK("MinimumThickness", minimumThickness); THICK("MaximumThickness", maximumThickness); THICK("PreferredThicknessFraction", preferredThicknessFraction);
    #undef THICK
    if ([c containsValueForKey:@"NSSplitViewItemCanCollapse"]) self.canCollapse = [c decodeBoolForKey:@"NSSplitViewItemCanCollapse"];
    _collapsed = [c decodeBoolForKey:@"NSSplitViewItemCollapsed"];
    return self;
}
- (void)dealloc { [_viewController release]; [_topBars release]; [_bottomBars release]; [_pane release]; [super dealloc]; }
/* what goes into the split view: the controller's view, or it with its bars */
- (NSView *)_mwView {
    NSView *v = _viewController.view; if (!_topBars.count && !_bottomBars.count) return v;
    if (!_pane) { _pane = [[_MWPane alloc] initWithFrame:v.frame]; _pane->_main = [v retain]; NSSplitView *s = (NSSplitView *)v.superview; NSUInteger i = [s isKindOfClass:[NSSplitView class]] ? [s.arrangedSubviews indexOfObjectIdenticalTo:v] : NSNotFound; [_pane addSubview:v]; if (i != NSNotFound) [s insertArrangedSubview:_pane atIndex:(NSInteger)i]; }
    v.translatesAutoresizingMaskIntoConstraints = YES; [_pane->_top autorelease]; _pane->_top = [_topBars copy]; [_pane->_bottom autorelease]; _pane->_bottom = [_bottomBars copy];
    for (NSArray *a in @[_topBars ?: @[], _bottomBars ?: @[]]) for (NSViewController *c in a) if (c.view.superview != _pane) { c.view.translatesAutoresizingMaskIntoConstraints = YES; [_pane addSubview:c.view]; }
    _pane.needsLayout = YES; return _pane;
}
- (NSArray *)topAlignedAccessoryViewControllers { return [NSArray arrayWithArray:_topBars]; } - (NSArray *)bottomAlignedAccessoryViewControllers { return [NSArray arrayWithArray:_bottomBars]; }
- (void)_mwBar:(NSViewController *)c in:(NSMutableArray **)a { if (!*a) *a = [[NSMutableArray alloc] init]; [*a addObject:c]; if (_viewController.isViewLoaded) [self _mwView]; }
- (void)addTopAlignedAccessoryViewController:(NSViewController *)c { [self _mwBar:c in:&_topBars]; } - (void)addBottomAlignedAccessoryViewController:(NSViewController *)c { [self _mwBar:c in:&_bottomBars]; }
- (void)setCollapsed:(BOOL)c { if (c == _collapsed) return; _collapsed = c; NSView *v = [self _mwView]; v.hidden = c; if ([v.superview isKindOfClass:[NSSplitView class]]) { [(NSSplitView *)v.superview adjustSubviews]; [(NSSplitView *)v.superview _mwGrowWindow]; } }
- (id)animator { return self; }
@end
@interface NSSplitViewController : NSViewController { NSMutableArray *_items; NSSplitView *_split; } @property CGFloat minimumThicknessForInlineSidebars; @end
@implementation NSSplitViewController
- (void)dealloc { if ([_split delegate] == self) [_split setDelegate:nil]; [_items release]; [_split release]; [super dealloc]; }
- (NSSplitView *)splitView { if (!_split) { _split = [[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)]; _split.vertical = YES; [_split setDividerStyle:2]; [_split setDelegate:self]; } return _split; }
- (void)setSplitView:(NSSplitView *)s { [_split autorelease]; _split = [s retain]; [s setDelegate:self]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [super initWithCoder:c])) return nil;
    NSSplitView *s = [c decodeObjectForKey:@"NSSplitView"]; if ([s isKindOfClass:[NSSplitView class]]) self.splitView = s;
    _items = [[NSMutableArray alloc] initWithArray:[c decodeObjectForKey:@"privateRelationshipSegueTrackingItems"] ?: @[]];
    return self;
}
- (void)_mwSceneMade { for (NSSplitViewItem *i in _items) if (i.viewController) [super insertChildViewController:i.viewController atIndex:(NSInteger)self.childViewControllers.count]; }   /* the items have been told theirs by now */
- (void)_place:(NSSplitViewItem *)i at:(NSInteger)n {
    [[self splitView] insertArrangedSubview:[i _mwView] atIndex:n]; if (i.collapsed) [i _mwView].hidden = YES;
    [_items enumerateObjectsUsingBlock:^(NSSplitViewItem *x, NSUInteger k, BOOL *stop) { if (k < _split.arrangedSubviews.count) [_split setHoldingPriority:x.holdingPriority forSubviewAtIndex:(NSInteger)k]; }];
}
- (void)loadView { self.view = [self splitView]; NSInteger n = 0; for (NSSplitViewItem *i in [self splitViewItems]) [self _place:i at:n++]; }
/* a program may put the split view into a view of its own: it fills it */
- (void)viewDidLoad {
    [super viewDidLoad]; NSView *v = self.view, *s = [self splitView]; if (s == v || s.superview != v) return;
    s.translatesAutoresizingMaskIntoConstraints = NO; for (NSNumber *a in @[@(NSLayoutAttributeLeft), @(NSLayoutAttributeRight), @(NSLayoutAttributeTop), @(NSLayoutAttributeBottom)])
        [NSLayoutConstraint constraintWithItem:s attribute:a.integerValue relatedBy:NSLayoutRelationEqual toItem:v attribute:a.integerValue multiplier:1 constant:0].active = YES;
}
- (NSArray *)splitViewItems { return _items ? [[_items copy] autorelease] : @[]; }
- (void)setSplitViewItems:(NSArray *)a { while ([_items count]) [self removeSplitViewItem:[_items lastObject]]; for (id i in a) [self addSplitViewItem:i]; }
- (void)insertSplitViewItem:(NSSplitViewItem *)i atIndex:(NSInteger)n {
    if (!_items) _items = [[NSMutableArray alloc] init];
    [_items insertObject:i atIndex:(NSUInteger)n]; [super insertChildViewController:i.viewController atIndex:n];
    if (self.isViewLoaded) [self _place:i at:n];
}
- (void)addSplitViewItem:(NSSplitViewItem *)i { [self insertSplitViewItem:i atIndex:(NSInteger)[_items count]]; }
- (void)removeSplitViewItem:(NSSplitViewItem *)i { NSUInteger n = [_items indexOfObjectIdenticalTo:i]; if (n == NSNotFound) return; if (self.isViewLoaded) [[i _mwView] removeFromSuperview]; [super removeChildViewControllerAtIndex:(NSInteger)n]; [_items removeObjectAtIndex:n]; }
- (void)addChildViewController:(NSViewController *)c { [self addSplitViewItem:[NSSplitViewItem splitViewItemWithViewController:c]]; }
- (NSSplitViewItem *)splitViewItemForViewController:(NSViewController *)c { for (NSSplitViewItem *i in _items) if (i.viewController == c) return i; return nil; }
- (CGFloat)_bound:(NSView *)v most:(BOOL)most { for (NSSplitViewItem *i in _items) if (v == i->_pane || (i.viewController.isViewLoaded && v == i.viewController.view)) return most ? i.maximumThickness : i.minimumThickness; return 0; }
- (NSArray *)_items_shown { NSMutableArray *a = [NSMutableArray array]; for (NSSplitViewItem *i in _items) if (!i.collapsed) [a addObject:i]; return a; }
- (CGFloat)splitView:(NSSplitView *)s constrainMinCoordinate:(CGFloat)p ofSubviewAt:(NSInteger)n { NSArray *a = [self _items_shown]; if ((NSUInteger)n + 1 >= [a count]) return p; NSSplitViewItem *l = a[(NSUInteger)n], *r = a[(NSUInteger)n + 1]; if (l.minimumThickness > 0) p += l.minimumThickness; if (r.maximumThickness > 0) p = MAX(p, start(s, r._mwView.frame) + along(s, r._mwView.frame) - r.maximumThickness - s.dividerThickness); return p; }
- (CGFloat)splitView:(NSSplitView *)s constrainMaxCoordinate:(CGFloat)p ofSubviewAt:(NSInteger)n { NSArray *a = [self _items_shown]; if ((NSUInteger)n + 1 >= [a count]) return p; NSSplitViewItem *l = a[(NSUInteger)n], *r = a[(NSUInteger)n + 1]; if (r.minimumThickness > 0) p -= r.minimumThickness; if (l.maximumThickness > 0) p = MIN(p, start(s, l._mwView.frame) + l.maximumThickness); return p; }
- (void)splitViewDidResizeSubviews:(NSNotification *)n { } - (void)splitViewWillResizeSubviews:(NSNotification *)n { }
/* one with no sidebar (or inspector) leaves these to the split view around it */
- (BOOL)_has:(NSInteger)b { for (NSSplitViewItem *x in _items) if (x.behavior == b) return YES; return NO; }
- (BOOL)respondsToSelector:(SEL)a { return a == @selector(toggleInspector:) ? [self _has:3] : a == @selector(toggleSidebar:) ? [self _has:1] : [super respondsToSelector:a]; }
- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)i { return YES; }
- (void)toggleInspector:(id)sender { for (NSSplitViewItem *i in _items) if (i.behavior == 3) { i.collapsed = !i.collapsed; return; } }
- (void)toggleSidebar:(id)sender { for (NSSplitViewItem *i in _items) if (i.behavior == 1) { i.collapsed = !i.collapsed; return; } }
@end

/* ponytail: kept in the window's list and not drawn, as the system draws the title bar here */
@interface NSTitlebarAccessoryViewController : NSViewController @property NSInteger layoutAttribute; @property CGFloat fullScreenMinHeight; @property (getter=isHidden) BOOL hidden; @property BOOL automaticallyAdjustsSize; @end
@implementation NSTitlebarAccessoryViewController @end

/* ---------------- combo boxes and token fields ---------------- */
extern NSString *const NSComboBoxWillPopUpNotification, *const NSComboBoxWillDismissNotification, *const NSComboBoxSelectionIsChangingNotification; NSNotificationName const NSComboBoxSelectionDidChangeNotification = @"NSComboBoxSelectionDidChangeNotification";
@interface NSObject (ScionCombo) - (NSInteger)numberOfItemsInComboBox:(id)c; - (id)comboBox:(id)c objectValueForItemAtIndex:(NSInteger)i; - (NSUInteger)comboBox:(id)c indexOfItemWithStringValue:(NSString *)s; - (NSString *)comboBox:(id)c completedString:(NSString *)s; - (void)comboBoxSelectionDidChange:(NSNotification *)n; - (void)comboBoxWillPopUp:(NSNotification *)n; - (void)comboBoxWillDismiss:(NSNotification *)n; - (void)comboBoxSelectionIsChanging:(NSNotification *)n; @end
@interface NSComboBox : NSTextField { NSMutableArray *_list; NSInteger _picked; } @property (assign) id dataSource; @property BOOL usesDataSource, completes, hasVerticalScroller, buttonBordered; @property NSInteger numberOfVisibleItems; @property CGFloat itemHeight; @property NSSize intercellSpacing; @end
@implementation NSComboBox   /* the list is a menu */
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _list = [[NSMutableArray alloc] init]; _picked = -1; } return self; }
- (void)dealloc { [_list release]; [super dealloc]; }
- (void)_mwDecodeNib:(NSCoder *)c { [super _mwDecodeNib:c]; if (!_list) _list = [[NSMutableArray alloc] init]; _picked = -1; }
- (NSInteger)numberOfItems { return _usesDataSource ? [_dataSource numberOfItemsInComboBox:self] : (NSInteger)[_list count]; }
- (id)itemObjectValueAtIndex:(NSInteger)i { return _usesDataSource ? [_dataSource comboBox:self objectValueForItemAtIndex:i] : _list[(NSUInteger)i]; }
- (NSArray *)objectValues { return [[_list copy] autorelease]; }
- (void)addItemWithObjectValue:(id)o { [_list addObject:o]; } - (void)addItemsWithObjectValues:(NSArray *)a { [_list addObjectsFromArray:a]; } - (void)insertItemWithObjectValue:(id)o atIndex:(NSInteger)i { [_list insertObject:o atIndex:(NSUInteger)i]; }
- (void)removeItemWithObjectValue:(id)o { [_list removeObject:o]; } - (void)removeItemAtIndex:(NSInteger)i { [_list removeObjectAtIndex:(NSUInteger)i]; } - (void)removeAllItems { [_list removeAllObjects]; _picked = -1; }
- (NSInteger)indexOfItemWithObjectValue:(id)o { NSUInteger i = [_list indexOfObject:o]; return i == NSNotFound ? NSNotFound : (NSInteger)i; }
- (NSInteger)indexOfSelectedItem { return _picked; } - (id)objectValueOfSelectedItem { return _picked >= 0 && _picked < [self numberOfItems] ? [self itemObjectValueAtIndex:_picked] : nil; }
- (void)_tell:(SEL)s name:(NSString *)n { NSNotification *x = [NSNotification notificationWithName:n object:self]; if ([(id)self.delegate respondsToSelector:s]) [(id)self.delegate performSelector:s withObject:x]; [[NSNotificationCenter defaultCenter] postNotification:x]; }
- (void)selectItemAtIndex:(NSInteger)i { if (i < 0 || i >= [self numberOfItems]) return; _picked = i; [self _tell:@selector(comboBoxSelectionDidChange:) name:NSComboBoxSelectionDidChangeNotification]; }
- (void)deselectItemAtIndex:(NSInteger)i { if (i == _picked) _picked = -1; } - (void)selectItemWithObjectValue:(id)o { NSUInteger i = [_list indexOfObject:o]; if (i != NSNotFound) [self selectItemAtIndex:(NSInteger)i]; }
- (void)reloadData {} - (void)noteNumberOfItemsChanged {} - (void)scrollItemAtIndexToVisible:(NSInteger)i {} - (void)scrollItemAtIndexToTop:(NSInteger)i {}
- (NSRect)_arrow { NSRect b = self.bounds; return NSMakeRect(NSMaxX(b) - 18, b.origin.y + (b.size.height - 16) / 2, 16, 16); }
- (NSSize)intrinsicContentSize { NSSize s = [super intrinsicContentSize]; if (s.width >= 0) s.width += 20; return s; }
- (void)popUp:(id)sender {
    NSInteger n = [self numberOfItems]; [self _tell:@selector(comboBoxWillPopUp:) name:NSComboBoxWillPopUpNotification]; if (!n) return;
    NSMenu *m = [[[NSMenu alloc] init] autorelease]; m.autoenablesItems = NO;
    for (NSInteger i = 0; i < n; i++) { NSMenuItem *x = [m addItemWithTitle:[[self itemObjectValueAtIndex:i] description] ?: @"" action:NULL keyEquivalent:@""]; x.tag = i; if (i == _picked) x.state = NSControlStateValueOn; }
    NSRect b = self.bounds; NSMenuItem *c = mw_popup_choose(m, self.window, [self convertPoint:NSMakePoint(b.origin.x, self.isFlipped ? NSMaxY(b) : b.origin.y) toView:nil]); [self _tell:@selector(comboBoxWillDismiss:) name:NSComboBoxWillDismissNotification];
    if (!c) return;
    [self.window makeFirstResponder:nil]; self.objectValue = [self itemObjectValueAtIndex:c.tag]; [self selectItemAtIndex:c.tag]; [self sendAction:self.action to:self.target];
}
- (void)mouseDown:(NSEvent *)e { if (self.isEnabled && [self convertPoint:e.locationInWindow fromView:nil].x >= [self _arrow].origin.x) [self popUp:nil]; else [super mouseDown:e]; }
- (NSRect)_mwEditorFrame { NSRect r = [super _mwEditorFrame]; r.size.width -= 18; return r; }
- (void)drawRect:(NSRect)r { [super drawRect:r]; NSRect a = [self _arrow]; if (mw_glass_on()) { mw_draw_image([NSImage imageWithSystemSymbolName:@"chevron.down" accessibilityDescription:nil], NSOffsetRect(NSInsetRect(a, 2, 2), -2, 0), [NSColor secondaryLabelColor], 1); return; } mw_fill_round(a, 4, self.isEnabled ? [NSColor controlAccentColor] : [NSColor disabledControlTextColor]); mw_draw_text_in(@"⌄", NSOffsetRect(a, 0, -2), [NSFont boldSystemFontOfSize:12], [NSColor whiteColor], NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES); }
@end
@interface NSTokenField : NSTextField @property (copy) NSCharacterSet *tokenizingCharacterSet; @property NSUInteger tokenStyle; @property NSTimeInterval completionDelay; @end
@implementation NSTokenField   /* the tokens are text between commas */
- (void)dealloc { [_tokenizingCharacterSet release]; [super dealloc]; }
- (id)objectValue { NSMutableArray *a = [NSMutableArray array]; for (NSString *s in [self.stringValue componentsSeparatedByCharactersInSet:_tokenizingCharacterSet ?: [NSCharacterSet characterSetWithCharactersInString:@","]]) { NSString *t = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]; if ([t length]) [a addObject:t]; } return a; }
- (void)setObjectValue:(id)o { if ([o isKindOfClass:[NSArray class]]) { NSMutableArray *s = [NSMutableArray array]; for (id x in o) [s addObject:[x description]]; o = [s componentsJoinedByString:@", "]; } [super setObjectValue:o]; }
@end

/* ---------------- text: attachments, tables, glyphs by name ---------------- */
extern NSString *const NSAttachmentAttributeName;
@interface NSTextAttachmentCell : NSCell @property (assign) id attachment; @end
@implementation NSTextAttachmentCell - (NSPoint)cellBaselineOffset { return NSZeroPoint; } - (BOOL)wantsToTrackMouse { return NO; } - (NSRect)cellFrameForTextContainer:(id)c proposedLineFragment:(NSRect)l glyphPosition:(NSPoint)p characterIndex:(NSUInteger)i { NSSize s = self.cellSize; return NSMakeRect(0, 0, s.width, s.height); }
- (void)drawWithFrame:(NSRect)f inView:(NSView *)v characterIndex:(NSUInteger)i { [self drawWithFrame:f inView:v]; } - (void)drawWithFrame:(NSRect)f inView:(NSView *)v characterIndex:(NSUInteger)i layoutManager:(id)l { [self drawWithFrame:f inView:v]; } @end
@interface NSTextAttachment : NSObject <NSCoding> { id _cell; } @property (copy) NSData *contents; @property (copy) NSString *fileType; @property (retain) NSImage *image; @property NSRect bounds; @property (retain) id fileWrapper; @property BOOL allowsTextAttachmentView; @property CGFloat lineLayoutPadding; @end
@implementation NSTextAttachment
- (instancetype)initWithFileWrapper:(id)w { if ((self = [super init])) self.fileWrapper = w; return self; } - (instancetype)initWithData:(NSData *)d ofType:(NSString *)t { if ((self = [super init])) { self.contents = d; self.fileType = t; } return self; }
- (instancetype)initWithCoder:(NSCoder *)c { return [super init]; } - (void)encodeWithCoder:(NSCoder *)c {}
- (void)dealloc { [_cell release]; [_contents release]; [_fileType release]; [_image release]; [_fileWrapper release]; [super dealloc]; }
- (id)attachmentCell { if (!_cell && _image) { _cell = [[NSTextAttachmentCell alloc] initImageCell:_image]; [_cell setAttachment:self]; } return _cell; }
- (void)setAttachmentCell:(id)c { [_cell autorelease]; _cell = [c retain]; if (FIRST(c, setAttachment:)) [c setAttachment:self]; }
@end
@implementation NSAttributedString (ScionFormat)
- (NSDictionary *)fontAttributesInRange:(NSRange)r { NSMutableDictionary *d = r.length && r.location < self.length ? [[[self attributesAtIndex:r.location effectiveRange:NULL] mutableCopy] autorelease] : [NSMutableDictionary dictionary]; [d removeObjectForKey:NSParagraphStyleAttributeName]; [d removeObjectForKey:NSAttachmentAttributeName]; return d; }
- (NSDictionary *)rulerAttributesInRange:(NSRange)r { id p = r.length && r.location < self.length ? [self attribute:NSParagraphStyleAttributeName atIndex:r.location effectiveRange:NULL] : nil; return p ? @{NSParagraphStyleAttributeName: p} : @{}; }
@end
@implementation NSAttributedString (ScionAttachment) + (NSAttributedString *)attributedStringWithAttachment:(NSTextAttachment *)a { unichar c = 0xFFFC; return [[[self alloc] initWithString:[NSString stringWithCharacters:&c length:1] attributes:@{@"NSAttachment": a}] autorelease]; } @end
@interface NSTextBlock : NSObject <NSCopying, NSCoding> { NSMutableDictionary *_v; } @property (retain) NSColor *backgroundColor; @property NSUInteger verticalAlignment; @end
@implementation NSTextBlock   /* kept as set. ponytail: cells are laid out as paragraphs */
- (instancetype)init { if ((self = [super init])) _v = [[NSMutableDictionary alloc] init]; return self; } - (void)dealloc { [_v release]; [_backgroundColor release]; [super dealloc]; } - (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (instancetype)initWithCoder:(NSCoder *)c { return [self init]; } - (void)encodeWithCoder:(NSCoder *)c {}
- (void)setValue:(CGFloat)x type:(NSUInteger)t forDimension:(NSUInteger)d { _v[@(d)] = @[@(x), @(t)]; } - (CGFloat)valueForDimension:(NSUInteger)d { return [_v[@(d)][0] doubleValue]; } - (NSUInteger)valueTypeForDimension:(NSUInteger)d { return [_v[@(d)][1] unsignedIntegerValue]; }
- (void)setContentWidth:(CGFloat)x type:(NSUInteger)t { [self setValue:x type:t forDimension:0]; } - (CGFloat)contentWidth { return [self valueForDimension:0]; } - (NSUInteger)contentWidthValueType { return [self valueTypeForDimension:0]; }
- (void)setWidth:(CGFloat)x type:(NSUInteger)t forLayer:(NSInteger)l { for (NSUInteger e = 0; e < 4; e++) [self setWidth:x type:t forLayer:l edge:e]; } - (void)setWidth:(CGFloat)x type:(NSUInteger)t forLayer:(NSInteger)l edge:(NSUInteger)e { _v[[NSString stringWithFormat:@"w%ld.%lu", (long)l, (unsigned long)e]] = @(x); }
- (CGFloat)widthForLayer:(NSInteger)l edge:(NSUInteger)e { return [_v[[NSString stringWithFormat:@"w%ld.%lu", (long)l, (unsigned long)e]] doubleValue]; } - (void)setBorderColor:(NSColor *)c { [self setBorderColor:c forEdge:0]; } - (void)setBorderColor:(NSColor *)c forEdge:(NSUInteger)e { if (c) _v[[NSString stringWithFormat:@"c%lu", (unsigned long)e]] = c; }
@end
@interface NSTextTable : NSTextBlock @property NSUInteger numberOfColumns, layoutAlgorithm; @property BOOL collapsesBorders, hidesEmptyCells; @end
@implementation NSTextTable @end
@interface NSTextTableBlock : NSTextBlock @property (readonly) NSTextTable *table; @property (readonly) NSInteger startingRow, rowSpan, startingColumn, columnSpan; @end
@implementation NSTextTableBlock
- (instancetype)initWithTable:(NSTextTable *)t startingRow:(NSInteger)r rowSpan:(NSInteger)rs startingColumn:(NSInteger)c columnSpan:(NSInteger)cs { if ((self = [super init])) { _table = [t retain]; _startingRow = r; _rowSpan = rs; _startingColumn = c; _columnSpan = cs; } return self; }
- (void)dealloc { [_table release]; [super dealloc]; }
@end
@interface NSGlyphInfo : NSObject @end
@implementation NSGlyphInfo + (id)glyphInfoWithGlyphName:(NSString *)n forFont:(NSFont *)f baseString:(NSString *)s { return nil; } @end

/* ---------------- spelling and help: none, said in the ways that callers know ---------------- */
@interface NSSpellChecker : NSObject { NSMutableDictionary *_ignored; NSMutableSet *_learned; } @property (copy) NSString *language; @property BOOL automaticallyIdentifiesLanguages; @end
@implementation NSSpellChecker   /* ponytail: no dictionary, so every word is right; the host's spelling service when an app needs it */
+ (instancetype)sharedSpellChecker { static id s; if (!s) s = [[self alloc] init]; return s; } + (BOOL)sharedSpellCheckerExists { return YES; } + (NSInteger)uniqueSpellDocumentTag { static NSInteger t; return ++t; }
+ (BOOL)isAutomaticTextReplacementEnabled { return NO; } + (BOOL)isAutomaticSpellingCorrectionEnabled { return NO; } + (BOOL)isAutomaticQuoteSubstitutionEnabled { return NO; } + (BOOL)isAutomaticDashSubstitutionEnabled { return NO; }
- (instancetype)init { if ((self = [super init])) { _language = @"en"; _learned = [[NSMutableSet alloc] init]; _ignored = [[NSMutableDictionary alloc] init]; } return self; }
- (NSRange)checkSpellingOfString:(NSString *)s startingAt:(NSInteger)i { return NSMakeRange(NSNotFound, 0); } - (NSRange)checkSpellingOfString:(NSString *)s startingAt:(NSInteger)i language:(NSString *)l wrap:(BOOL)w inSpellDocumentWithTag:(NSInteger)t wordCount:(NSInteger *)n { if (n) *n = -1; return NSMakeRange(NSNotFound, 0); }
- (NSRange)checkGrammarOfString:(NSString *)s startingAt:(NSInteger)i language:(NSString *)l wrap:(BOOL)w inSpellDocumentWithTag:(NSInteger)t details:(NSArray **)d { if (d) *d = nil; return NSMakeRange(NSNotFound, 0); }
- (NSArray *)checkString:(NSString *)s range:(NSRange)r types:(uint64_t)t options:(NSDictionary *)o inSpellDocumentWithTag:(NSInteger)g orthography:(id *)or_ wordCount:(NSInteger *)n { return @[]; } - (NSInteger)requestCheckingOfString:(NSString *)s range:(NSRange)r types:(uint64_t)t options:(NSDictionary *)o inSpellDocumentWithTag:(NSInteger)g completionHandler:(void (^)(NSInteger, NSArray *, id, NSInteger))h { if (h) h(1, @[], nil, 0); return 1; }
- (NSArray *)guessesForWordRange:(NSRange)r inString:(NSString *)s language:(NSString *)l inSpellDocumentWithTag:(NSInteger)t { return @[]; } - (NSArray *)completionsForPartialWordRange:(NSRange)r inString:(NSString *)s language:(NSString *)l inSpellDocumentWithTag:(NSInteger)t { return @[]; } - (NSString *)correctionForWordRange:(NSRange)r inString:(NSString *)s language:(NSString *)l inSpellDocumentWithTag:(NSInteger)t { return nil; }
- (NSArray *)availableLanguages { return @[@"en"]; } - (NSArray *)userPreferredLanguages { return @[@"en"]; } 
- (void)learnWord:(NSString *)w { [_learned addObject:w]; } - (void)unlearnWord:(NSString *)w { [_learned removeObject:w]; } - (BOOL)hasLearnedWord:(NSString *)w { return [_learned containsObject:w]; }
- (void)ignoreWord:(NSString *)w inSpellDocumentWithTag:(NSInteger)t { NSNumber *k = @(t); _ignored[k] = [_ignored[k] ?: @[] arrayByAddingObject:w]; } - (NSArray *)ignoredWordsInSpellDocumentWithTag:(NSInteger)t { return _ignored[@(t)]; } - (void)setIgnoredWords:(NSArray *)a inSpellDocumentWithTag:(NSInteger)t { _ignored[@(t)] = a; } - (void)closeSpellDocumentWithTag:(NSInteger)t { [_ignored removeObjectForKey:@(t)]; }
- (NSPanel *)spellingPanel { static NSPanel *p; if (!p) p = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 300, 100) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:YES]; return p; } - (void)updateSpellingPanelWithMisspelledWord:(NSString *)w {} - (void)dismissCorrectionIndicatorForView:(NSView *)v {}
@end
@interface NSHelpManager : NSObject @end
@implementation NSHelpManager
+ (instancetype)sharedHelpManager { static id s; if (!s) s = [[self alloc] init]; return s; } + (BOOL)isContextHelpModeActive { return NO; } + (void)setContextHelpModeActive:(BOOL)f {}
- (BOOL)registerBooksInBundle:(NSBundle *)b { return NO; } - (void)openHelpAnchor:(NSString *)a inBook:(NSString *)b { NSBeep(); } - (void)findString:(NSString *)s inBook:(NSString *)b { NSBeep(); }
@end

/* ---------------- printing: settings are kept; the job itself says that there is no printing yet ---------------- */
@interface NSPrinter : NSObject @end
@implementation NSPrinter + (NSArray *)printerNames { return @[]; } + (NSPrinter *)printerWithName:(NSString *)n { return nil; } - (NSString *)name { return @""; } @end
@interface NSPrintInfo : NSObject <NSCopying, NSCoding> { NSMutableDictionary *_d; } @property NSSize paperSize; @property CGFloat leftMargin, rightMargin, topMargin, bottomMargin, scalingFactor; @property NSInteger orientation; @property NSUInteger horizontalPagination, verticalPagination; @property (getter=isHorizontallyCentered) BOOL horizontallyCentered;
@property (getter=isVerticallyCentered) BOOL verticallyCentered; @property (getter=isSelectionOnly) BOOL selectionOnly; @property (retain) NSPrinter *printer; @property (copy) NSString *jobDisposition, *paperName; @end
@implementation NSPrintInfo   /* A4, 72 points to the inch */
+ (NSPrintInfo *)sharedPrintInfo { static NSPrintInfo *s; if (!s) s = [[self alloc] init]; return s; } + (void)setSharedPrintInfo:(NSPrintInfo *)i { NSPrintInfo *s = [self sharedPrintInfo]; s.paperSize = i.paperSize; s.orientation = i.orientation; s.leftMargin = i.leftMargin; s.rightMargin = i.rightMargin; s.topMargin = i.topMargin; s.bottomMargin = i.bottomMargin; }
- (instancetype)init { if ((self = [super init])) { _d = [[NSMutableDictionary alloc] init]; _paperSize = NSMakeSize(595, 842); _leftMargin = _rightMargin = 72; _topMargin = _bottomMargin = 90; _scalingFactor = 1; _horizontallyCentered = _verticallyCentered = YES; } return self; }
- (instancetype)initWithDictionary:(NSDictionary *)d { if ((self = [self init])) [_d addEntriesFromDictionary:d]; return self; } - (instancetype)initWithCoder:(NSCoder *)c { return [self init]; } - (void)encodeWithCoder:(NSCoder *)c {}
- (void)dealloc { [_d release]; [_printer release]; [_jobDisposition release]; [_paperName release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { NSPrintInfo *i = [[[self class] alloc] initWithDictionary:_d]; i.paperSize = _paperSize; i.orientation = _orientation; i.leftMargin = _leftMargin; i.rightMargin = _rightMargin; i.topMargin = _topMargin; i.bottomMargin = _bottomMargin; i.scalingFactor = _scalingFactor; return i; }
- (NSMutableDictionary *)dictionary { return _d; } - (NSMutableDictionary *)printSettings { return _d; } - (NSRect)imageablePageBounds { return NSMakeRect(18, 18, _paperSize.width - 36, _paperSize.height - 36); } - (NSString *)localizedPaperName { return @"A4"; } - (void)setUpPrintOperationDefaultValues {} - (void)updateFromPMPrintSettings {} - (void)updateFromPMPageFormat {}
@end
static void no_printing(void) { NSAlert *a = [[[NSAlert alloc] init] autorelease]; a.messageText = @"Printing is not available"; a.informativeText = @"Scion cannot print yet. Export the document, and print it from another program."; [a addButtonWithTitle:@"OK"]; [a runModal]; }
@interface NSPrintPanel : NSObject { NSMutableArray *_acc; } @property NSUInteger options; @property (copy) NSString *helpAnchor, *jobStyleHint; @end
@implementation NSPrintPanel + (instancetype)printPanel { return [[[self alloc] init] autorelease]; } - (void)dealloc { [_acc release]; [_helpAnchor release]; [_jobStyleHint release]; [super dealloc]; } - (void)addAccessoryController:(id)c { if (!_acc) _acc = [[NSMutableArray alloc] init]; [_acc addObject:c]; } - (void)removeAccessoryController:(id)c { [_acc removeObject:c]; } - (NSArray *)accessoryControllers { return _acc ?: @[]; } - (NSInteger)runModal { no_printing(); return 0; } @end
@interface NSPageLayout : NSObject @end
@implementation NSPageLayout + (instancetype)pageLayout { return [[[self alloc] init] autorelease]; } - (NSInteger)runModal { no_printing(); return 0; } - (void)beginSheetWithPrintInfo:(id)i modalForWindow:(id)w delegate:(id)d didEndSelector:(SEL)s contextInfo:(void *)c { no_printing(); } @end
@interface NSPrintOperation : NSObject @property (retain) NSView *view; @property (copy) NSPrintInfo *printInfo; @property (retain) NSPrintPanel *printPanel; @property (copy) NSString *jobTitle; @property BOOL showsPrintPanel, showsProgressPanel, canSpawnSeparateThread; @property (readonly) NSInteger currentPage; @end
@implementation NSPrintOperation
+ (instancetype)printOperationWithView:(NSView *)v printInfo:(NSPrintInfo *)i { NSPrintOperation *o = [[[self alloc] init] autorelease]; o.view = v; o.printInfo = i; o.printPanel = [NSPrintPanel printPanel]; o.showsPrintPanel = YES; return o; }
+ (instancetype)printOperationWithView:(NSView *)v { return [self printOperationWithView:v printInfo:[NSPrintInfo sharedPrintInfo]]; } + (NSPrintOperation *)currentOperation { return nil; }
- (void)dealloc { [_view release]; [_printInfo release]; [_printPanel release]; [_jobTitle release]; [super dealloc]; }
- (BOOL)runOperation { no_printing(); return NO; }
- (void)runOperationModalForWindow:(NSWindow *)w delegate:(id)d didRunSelector:(SEL)s contextInfo:(void *)c { no_printing(); if (d && s) ((void (*)(id, SEL, id, BOOL, void *))objc_msgSend)(d, s, self, NO, c); }
@end

/* ---------------- layer animations: each arrives at its end at once, and its delegate hears it ---------------- */
@interface CAAnimation : NSObject <NSCopying> { NSMutableDictionary *_extra; } @property double beginTime, duration, timeOffset, repeatDuration; @property float speed, repeatCount; @property BOOL autoreverses, removedOnCompletion; @property (copy) NSString *fillMode; @property (retain) id timingFunction, delegate; @property (copy) NSString *keyPath; @end
@implementation CAAnimation
+ (instancetype)animation { return [[[self alloc] init] autorelease]; } + (instancetype)animationWithKeyPath:(NSString *)k { CAAnimation *a = [self animation]; a.keyPath = k; return a; }
- (instancetype)init { if ((self = [super init])) { _speed = 1; _removedOnCompletion = YES; } return self; } - (void)dealloc { [_extra release]; [_fillMode release]; [_timingFunction release]; [_delegate release]; [_keyPath release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { CAAnimation *a = [[[self class] alloc] init]; a.duration = _duration; a.beginTime = _beginTime; a.keyPath = _keyPath; a.delegate = _delegate; a.fillMode = _fillMode; a.removedOnCompletion = _removedOnCompletion; if (_extra) a->_extra = [_extra mutableCopy]; return a; }
- (id)valueForUndefinedKey:(NSString *)k { return _extra[k]; } - (void)setValue:(id)v forUndefinedKey:(NSString *)k { if (!_extra) _extra = [[NSMutableDictionary alloc] init]; if (v) _extra[k] = v; else [_extra removeObjectForKey:k]; } - (BOOL)isRemovedOnCompletion { return _removedOnCompletion; }
@end
@interface CAPropertyAnimation : CAAnimation @property (getter=isAdditive) BOOL additive; @property (getter=isCumulative) BOOL cumulative; @property (retain) id valueFunction; @end
@implementation CAPropertyAnimation - (void)dealloc { [_valueFunction release]; [super dealloc]; } @end
@interface CABasicAnimation : CAPropertyAnimation @property (retain) id fromValue, toValue, byValue; @end
@implementation CABasicAnimation - (void)dealloc { [_fromValue release]; [_toValue release]; [_byValue release]; [super dealloc]; } @end
@interface CASpringAnimation : CABasicAnimation @property CGFloat mass, stiffness, damping, initialVelocity; @end
@implementation CASpringAnimation - (double)settlingDuration { return 0.5; } @end
@interface CAKeyframeAnimation : CAPropertyAnimation @property (copy) NSArray *values, *keyTimes, *timingFunctions; @property (retain) id path; @property (copy) NSString *calculationMode, *rotationMode; @end
@implementation CAKeyframeAnimation - (void)dealloc { [_values release]; [_keyTimes release]; [_timingFunctions release]; [_path release]; [_calculationMode release]; [_rotationMode release]; [super dealloc]; } @end
@interface CAAnimationGroup : CAAnimation @property (copy) NSArray *animations; @end
@implementation CAAnimationGroup - (void)dealloc { [_animations release]; [super dealloc]; } @end
@interface NSObject (ScionAnim) - (void)animationDidStart:(CAAnimation *)a; - (void)animationDidStop:(CAAnimation *)a finished:(BOOL)f; @end
@implementation CALayer (ScionAnimations)
- (NSMutableDictionary *)_anims { NSMutableDictionary *d = objc_getAssociatedObject(self, "scion_anims"); if (!d) { d = [NSMutableDictionary dictionary]; objc_setAssociatedObject(self, "scion_anims", d, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } return d; }
- (void)addAnimation:(CAAnimation *)a forKey:(NSString *)k {
    if (!k) k = [NSString stringWithFormat:@"%p", (void *)a]; [self _anims][k] = a; if (FIRST(a.delegate, animationDidStart:)) [a.delegate animationDidStart:a];
    if (a.repeatCount > 1e6f || a.repeatDuration > 1e6) return;   /* (one that never ends stays) */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(a.duration, 0.01) * 1e9)), dispatch_get_main_queue(), ^{ if ([self _anims][k] != a) return; if (a.removedOnCompletion) [[self _anims] removeObjectForKey:k]; if (FIRST(a.delegate, animationDidStop:finished:)) [a.delegate animationDidStop:a finished:YES]; });
}
- (CAAnimation *)animationForKey:(NSString *)k { return [self _anims][k]; } - (NSArray *)animationKeys { return [[self _anims] count] ? [[self _anims] allKeys] : nil; }
- (void)removeAnimationForKey:(NSString *)k { CAAnimation *a = [[[self _anims][k] retain] autorelease]; if (!a) return; [[self _anims] removeObjectForKey:k]; if (FIRST(a.delegate, animationDidStop:finished:)) [a.delegate animationDidStop:a finished:NO]; }
@end
/* ---------------- the calls around them ---------------- */
#define KEPT(cls, type, get, set, dflt) @implementation cls (Scion_##get) - (type)get { id v = objc_getAssociatedObject(self, @selector(get)); type r = dflt; if (v) [v getValue:&r]; return r; } - (void)set:(type)v { objc_setAssociatedObject(self, @selector(get), [NSValue value:&v withObjCType:@encode(type)], OBJC_ASSOCIATION_RETAIN_NONATOMIC); } @end
KEPT(NSScrollView, NSEdgeInsets, contentInsets, setContentInsets, NSEdgeInsetsMake(0, 0, 0, 0)) KEPT(NSScrollView, BOOL, automaticallyAdjustsContentInsets, setAutomaticallyAdjustsContentInsets, NO) KEPT(NSScrollView, NSInteger, horizontalScrollElasticity, setHorizontalScrollElasticity, 0) KEPT(NSScrollView, NSInteger, scrollerKnobStyle, setScrollerKnobStyle, 0) KEPT(NSScrollView, NSInteger, verticalScrollElasticity, setVerticalScrollElasticity, 0)
KEPT(NSSearchFieldCell, BOOL, sendsWholeSearchString, setSendsWholeSearchString, NO) KEPT(NSSearchFieldCell, BOOL, sendsSearchStringImmediately, setSendsSearchStringImmediately, NO) KEPT(NSSearchFieldCell, NSInteger, maximumRecents, setMaximumRecents, 10)
KEPT(NSTextField, NSInteger, bezelStyle, setBezelStyle, 0) KEPT(NSTextFieldCell, NSInteger, bezelStyle, setBezelStyle, 0)   /* ponytail: kept; one look for all fields */
KEPT(NSSearchField, NSInteger, maximumRecents, setMaximumRecents, 10) KEPT(NSSearchField, BOOL, sendsSearchStringImmediately, setSendsSearchStringImmediately, NO) KEPT(NSTableView, NSUInteger, columnAutoresizingStyle, setColumnAutoresizingStyle, 1)
@implementation NSWindow (ScionApps)
- (NSArray *)titlebarAccessoryViewControllers { return objc_getAssociatedObject(self, "scion_tbavc") ?: @[]; } - (void)setTitlebarAccessoryViewControllers:(NSArray *)a { objc_setAssociatedObject(self, "scion_tbavc", a, OBJC_ASSOCIATION_COPY_NONATOMIC); }
- (void)insertTitlebarAccessoryViewController:(NSViewController *)c atIndex:(NSInteger)i { NSMutableArray *a = [[[self titlebarAccessoryViewControllers] mutableCopy] autorelease]; [a insertObject:c atIndex:(NSUInteger)i]; [self setTitlebarAccessoryViewControllers:a]; } - (void)addTitlebarAccessoryViewController:(NSViewController *)c { [self insertTitlebarAccessoryViewController:c atIndex:(NSInteger)[[self titlebarAccessoryViewControllers] count]]; }
- (void)removeTitlebarAccessoryViewControllerAtIndex:(NSInteger)i { NSMutableArray *a = [[[self titlebarAccessoryViewControllers] mutableCopy] autorelease]; [a removeObjectAtIndex:(NSUInteger)i]; [self setTitlebarAccessoryViewControllers:a]; }
- (id)defaultButtonCell { return objc_getAssociatedObject(self, "scion_defbutton"); } - (void)setDefaultButtonCell:(id)c { objc_setAssociatedObject(self, "scion_defbutton", c, OBJC_ASSOCIATION_RETAIN_NONATOMIC); if (FIRST([c controlView], setKeyEquivalent:)) [(NSButton *)[c controlView] setKeyEquivalent:@"\r"]; }
/* where it is and how big, as text: the frame and the screen as on a Mac, and then the height of the content alone, as the menus,
 * which are in the window here, come to it later than this is read back */
- (NSString *)stringWithSavedFrame { NSRect f = self.frame, s = self.screen.frame; return [NSString stringWithFormat:@"%.0f %.0f %.0f %.0f %.0f %.0f %.0f %.0f %.0f ", f.origin.x, f.origin.y, f.size.width, f.size.height, s.origin.x, s.origin.y, s.size.width, s.size.height, [self contentRectForFrameRect:f].size.height]; }
- (void)setFrameFromString:(NSString *)s {
    NSArray *n = [s componentsSeparatedByString:@" "]; if ([n count] < 4 || [n[2] doubleValue] <= 0 || [n[3] doubleValue] <= 0) return;
    NSRect f = NSMakeRect([n[0] doubleValue], [n[1] doubleValue], [n[2] doubleValue], [n[3] doubleValue]);
    if ([n count] > 8 && [n[8] doubleValue] > 0) f.size.height = [n[8] doubleValue] + self.frame.size.height - [self contentRectForFrameRect:self.frame].size.height;
    BOOL seen = NO; for (NSScreen *k in [NSScreen screens]) { NSRect both = NSIntersectionRect(NSInsetRect(f, 20, 20), k.visibleFrame); if (both.size.width >= 60 && both.size.height >= 40 && NSMaxY(f) <= NSMaxY(k.frame) + 1) seen = YES; }
    if (!seen) { NSRect v = [NSScreen mainScreen].visibleFrame; f.size.width = MIN(f.size.width, v.size.width); f.size.height = MIN(f.size.height, v.size.height); f.origin = NSMakePoint(NSMidX(v) - f.size.width / 2, NSMidY(v) - f.size.height / 2); }   /* that screen is gone */
    if (!(self.styleMask & NSWindowStyleMaskResizable)) f.size = self.frame.size;
    [self setFrame:f display:YES];
}
@end
@implementation NSView (ScionApps)
- (BOOL)autoscroll:(NSEvent *)e { NSClipView *c = (NSClipView *)self; while (c && ![c isKindOfClass:[NSClipView class]]) c = (NSClipView *)c.superview; if (!c) return NO; NSView *d = c.documentView; NSPoint p = [d convertPoint:e.locationInWindow fromView:nil]; if (NSPointInRect(p, d.visibleRect)) return NO; return [d scrollRectToVisible:NSMakeRect(p.x, p.y, 1, 1)]; }
- (void)displayRectIgnoringOpacity:(NSRect)r inContext:(NSGraphicsContext *)c { [NSGraphicsContext saveGraphicsState]; [NSGraphicsContext setCurrentContext:c]; [self drawRect:r]; [NSGraphicsContext restoreGraphicsState]; }
- (void)showDefinitionForAttributedString:(NSAttributedString *)s atPoint:(NSPoint)p { NSBeep(); } - (void)setAnimations:(NSDictionary *)d {} - (NSDictionary *)animations { return @{}; } - (id)animationForKey:(NSString *)k { return nil; } + (id)defaultAnimationForKey:(NSString *)k { return nil; }
- (NSView *)nextValidKeyView { NSView *v = self.nextKeyView, *s = v; while (v && !v.canBecomeKeyView) { v = v.nextKeyView; if (v == s) return nil; } return v; }
@end
@implementation NSResponder (ScionApps)
- (void)invalidateRestorableState {} - (void)makeBaseWritingDirectionNatural:(id)s {} - (void)makeBaseWritingDirectionLeftToRight:(id)s {} - (void)makeBaseWritingDirectionRightToLeft:(id)s {} - (void)makeTextWritingDirectionNatural:(id)s {} - (void)makeTextWritingDirectionLeftToRight:(id)s {} - (void)makeTextWritingDirectionRightToLeft:(id)s {}
@end
@implementation NSColor (ScionApps) + (NSColor *)alternateSelectedControlColor { return [self selectedContentBackgroundColor]; }
+ (NSColor *)colorWithColorSpace:(id)s components:(const CGFloat *)c count:(NSInteger)n { return n < 4 ? [self colorWithWhite:c[0] alpha:n > 1 ? c[1] : 1] : [self colorWithSRGBRed:c[0] green:c[1] blue:c[2] alpha:c[3]]; } @end
@implementation NSFont (ScionApps) + (NSFont *)menuBarFontOfSize:(CGFloat)s { return [self menuFontOfSize:s]; } @end
@implementation NSFontManager (ScionApps) - (void)setFontMenu:(NSMenu *)m {} @end
@implementation NSGraphicsContext (ScionApps) + (NSGraphicsContext *)graphicsContextWithGraphicsPort:(void *)p flipped:(BOOL)f { return [self graphicsContextWithCGContext:p flipped:f]; } + (BOOL)currentContextDrawingToScreen { return YES; } @end
@implementation NSEvent (ScionApps) + (BOOL)isSwipeTrackingFromScrollEventsEnabled { return NO; } @end
@implementation NSApplication (ScionApps) - (BOOL)isFullKeyboardAccessEnabled { return NO; } - (void)preventWindowOrdering {} - (void)replyToOpenOrPrint:(NSUInteger)r {} - (void)setAutomaticCustomizeTouchBarMenuItemEnabled:(BOOL)f {} - (void)showHelp:(id)s { NSBeep(); } @end
@implementation NSImage (ScionApps) - (NSUInteger)cacheMode { return 0; } - (void)setCacheMode:(NSUInteger)m {} - (instancetype)initWithIconRef:(void *)i { return [self initWithSize:NSMakeSize(32, 32)]; } @end
@implementation NSSavePanel (ScionApps) - (void)setNameFieldLabel:(NSString *)s {} @end
@implementation NSMenuItem (ScionApps) - (NSString *)identifier { return objc_getAssociatedObject(self, "scion_ident"); } - (void)setIdentifier:(NSString *)s { objc_setAssociatedObject(self, "scion_ident", s, OBJC_ASSOCIATION_COPY_NONATOMIC); } - (void)setMixedStateImage:(NSImage *)i {} - (void)setOnStateImage:(NSImage *)i {} - (void)setOffStateImage:(NSImage *)i {} @end
/* accessibility: constants read by drawing code, and the element nearest above */
NSRect NSAccessibilityFrameInView(NSView *v, NSRect r) { return [v.window convertRectToScreen:[v convertRect:r toView:nil]]; }
NSString *NSAccessibilityActionDescription(NSString *a) { return [a hasPrefix:@"AX"] ? [[a substringFromIndex:2] lowercaseString] : a; }
NSString *NSAccessibilityRoleDescriptionForUIElement(id e) { return @""; }
id NSAccessibilityUnignoredAncestor(id e) { return e; }
#define KEPT_ID(cls, type, get, set) - (type)get { return objc_getAssociatedObject(self, @selector(get)); } - (void)set:(type)v { objc_setAssociatedObject(self, @selector(get), v, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
@implementation NSMenuItem (ScionIdentifier) KEPT_ID(NSMenuItem, NSString *, accessibilityIdentifier, setAccessibilityIdentifier) @end
@implementation NSResponder (ScionAccessibility)   /* what a program says about its views, kept for whoever asks */
KEPT_ID(NSResponder, id, userActivity, setUserActivity) KEPT_ID(NSResponder, NSString *, accessibilityRole, setAccessibilityRole) KEPT_ID(NSResponder, NSString *, accessibilitySubrole, setAccessibilitySubrole) KEPT_ID(NSResponder, NSString *, accessibilityRoleDescription, setAccessibilityRoleDescription) KEPT_ID(NSResponder, id, accessibilityTitleUIElement, setAccessibilityTitleUIElement)
KEPT_ID(NSResponder, NSArray *, accessibilitySharedFocusElements, setAccessibilitySharedFocusElements) KEPT_ID(NSResponder, NSArray *, accessibilityChildren, setAccessibilityChildren) KEPT_ID(NSResponder, NSArray *, accessibilityCustomActions, setAccessibilityCustomActions) KEPT_ID(NSResponder, NSArray *, accessibilityCustomRotors, setAccessibilityCustomRotors)
- (id)accessibilityParent { return [self respondsToSelector:@selector(superview)] ? [(NSView *)self superview] : nil; } - (BOOL)isAccessibilityFocused { return [self respondsToSelector:@selector(window)] && [[(NSView *)self window] firstResponder] == self; }
@end
@implementation NSParagraphStyle (ScionBlocks) - (NSArray *)textBlocks { return objc_getAssociatedObject(self, "scion_blocks") ?: @[]; } - (NSArray *)textLists { return objc_getAssociatedObject(self, "scion_lists") ?: @[]; } @end
@implementation NSMutableParagraphStyle (ScionBlocks) - (void)setTextBlocks:(NSArray *)a { objc_setAssociatedObject(self, "scion_blocks", a, OBJC_ASSOCIATION_COPY_NONATOMIC); } - (void)setTextLists:(NSArray *)a { objc_setAssociatedObject(self, "scion_lists", a, OBJC_ASSOCIATION_COPY_NONATOMIC); } @end
@interface NSToolbarItem : NSObject @end
KEPT(NSToolbarItem, NSInteger, visibilityPriority, setVisibilityPriority, 0)
KEPT(NSSavePanel, BOOL, accessoryViewDisclosed, setAccessoryViewDisclosed, YES)
@implementation NSSavePanel (ScionAccessory) KEPT_ID(NSSavePanel, NSView *, accessoryView, setAccessoryView) @end   /* ponytail: kept; the host's own panel has no room for it */
@interface CALayer (ScionShadow) @end
/* a layer's own clock (CAMediaTiming): kept and used by convertTime:; what it animates arrives at its end at once, as above */
KEPT(CALayer, float, speed, setSpeed, 1) KEPT(CALayer, double, timeOffset, setTimeOffset, 0) KEPT(CALayer, double, beginTime, setBeginTime, 0) KEPT(CALayer, double, duration, setDuration, 0) KEPT(CALayer, float, repeatCount, setRepeatCount, 0) KEPT(CALayer, double, repeatDuration, setRepeatDuration, 0) KEPT(CALayer, BOOL, autoreverses, setAutoreverses, NO)
@implementation CALayer (ScionTiming)
- (NSString *)fillMode { return objc_getAssociatedObject(self, @selector(fillMode)) ?: @"removed"; } - (void)setFillMode:(NSString *)m { objc_setAssociatedObject(self, @selector(fillMode), m, OBJC_ASSOCIATION_COPY_NONATOMIC); }
- (double)_mwLocal:(double)t { CALayer *s = [self superlayer]; if (s) t = [s _mwLocal:t]; return (t - self.beginTime) * self.speed + self.timeOffset; }
- (double)_mwGlobal:(double)t { CALayer *s = [self superlayer]; t = self.speed ? (t - self.timeOffset) / self.speed + self.beginTime : self.beginTime; return s ? [s _mwGlobal:t] : t; }
- (double)convertTime:(double)t fromLayer:(CALayer *)l { return [self _mwLocal:l ? [l _mwGlobal:t] : t]; } - (double)convertTime:(double)t toLayer:(CALayer *)l { t = [self _mwGlobal:t]; return l ? [l _mwLocal:t] : t; }
@end
KEPT(CALayer, float, shadowOpacity, setShadowOpacity, 0) KEPT(CALayer, CGFloat, shadowRadius, setShadowRadius, 3) KEPT(CALayer, CGSize, shadowOffset, setShadowOffset, CGSizeMake(0, -3)) KEPT(CALayer, NSUInteger, maskedCorners, setMaskedCorners, 15) KEPT(CALayer, NSUInteger, autoresizingMask, setAutoresizingMask, 0) KEPT(CALayer, BOOL, shouldRasterize, setShouldRasterize, NO)
KEPT(CALayer, BOOL, allowsGroupOpacity, setAllowsGroupOpacity, YES) KEPT(CALayer, CGFloat, rasterizationScale, setRasterizationScale, 1) KEPT(CALayer, CGRect, contentsRect, setContentsRect, CGRectMake(0, 0, 1, 1)) KEPT(CALayer, CGRect, contentsCenter, setContentsCenter, CGRectMake(0, 0, 1, 1)) KEPT(CALayer, BOOL, drawsAsynchronously, setDrawsAsynchronously, NO) KEPT(CALayer, BOOL, doubleSided, setDoubleSided, YES)
@implementation CALayer (ScionObjects) KEPT_ID(CALayer, CALayer *, mask, setMask) KEPT_ID(CALayer, id, layoutManager, setLayoutManager) KEPT_ID(CALayer, NSArray *, filters, setFilters) KEPT_ID(CALayer, NSArray *, backgroundFilters, setBackgroundFilters) KEPT_ID(CALayer, id, compositingFilter, setCompositingFilter) KEPT_ID(CALayer, NSString *, magnificationFilter, setMagnificationFilter) KEPT_ID(CALayer, NSString *, minificationFilter, setMinificationFilter) KEPT_ID(CALayer, NSString *, contentsFormat, setContentsFormat)
- (CGColorRef)shadowColor { return (CGColorRef)objc_getAssociatedObject(self, "scion_shc"); } - (void)setShadowColor:(CGColorRef)c { objc_setAssociatedObject(self, "scion_shc", (id)c, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } - (CGPathRef)shadowPath { return (CGPathRef)objc_getAssociatedObject(self, "scion_shp"); } - (void)setShadowPath:(CGPathRef)p { objc_setAssociatedObject(self, "scion_shp", (id)p, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
- (instancetype)presentationLayer { return self; } - (instancetype)modelLayer { return self; } + (id)defaultActionForKey:(NSString *)k { return nil; } + (id)defaultValueForKey:(NSString *)k { return nil; } + (BOOL)needsDisplayForKey:(NSString *)k { return NO; }
- (void)insertSublayer:(CALayer *)l below:(CALayer *)b { NSUInteger i = [self.sublayers indexOfObjectIdenticalTo:b]; [self insertSublayer:l atIndex:i == NSNotFound ? 0 : (unsigned)i]; } - (void)insertSublayer:(CALayer *)l above:(CALayer *)b { NSUInteger i = [self.sublayers indexOfObjectIdenticalTo:b]; [self insertSublayer:l atIndex:i == NSNotFound ? (unsigned)[self.sublayers count] : (unsigned)i + 1]; }
- (void)replaceSublayer:(CALayer *)o with:(CALayer *)n { [self insertSublayer:n above:o]; [o removeFromSuperlayer]; } - (void)setNeedsDisplayInRect:(CGRect)r { [self setNeedsDisplay]; } - (BOOL)containsPoint:(CGPoint)p { return CGRectContainsPoint(self.bounds, p); }
@end
KEPT(NSScrollView, NSEdgeInsets, scrollerInsets, setScrollerInsets, NSEdgeInsetsMake(0, 0, 0, 0)) KEPT(NSView, BOOL, canDrawSubviewsIntoLayer, setCanDrawSubviewsIntoLayer, NO) KEPT(NSView, BOOL, isAccessibilityEnabled, setAccessibilityEnabled, YES)
@implementation NSMenu (ScionIdentifier) KEPT_ID(NSMenu, NSString *, identifier, setIdentifier) @end
@implementation NSSearchFieldCell (ScionRecents) KEPT_ID(NSSearchFieldCell, NSString *, recentsAutosaveName, setRecentsAutosaveName) KEPT_ID(NSSearchFieldCell, NSArray *, recentSearches, setRecentSearches) KEPT_ID(NSSearchFieldCell, NSMenu *, searchMenuTemplate, setSearchMenuTemplate) @end
@implementation NSSearchField (ScionRecents) KEPT_ID(NSSearchField, NSString *, recentsAutosaveName, setRecentsAutosaveName) @end   /* ponytail: kept; no menu of recent searches */
@implementation NSWindow (ScionAXIdentifier) KEPT_ID(NSWindow, NSString *, accessibilityIdentifier, setAccessibilityIdentifier) @end
/* what a text view may do by itself to the text: kept (there is no spelling checker, and nothing is replaced) */
KEPT(NSTextView, BOOL, isAutomaticQuoteSubstitutionEnabled, setAutomaticQuoteSubstitutionEnabled, NO) KEPT(NSTextView, BOOL, isAutomaticDashSubstitutionEnabled, setAutomaticDashSubstitutionEnabled, NO) KEPT(NSTextView, BOOL, isAutomaticTextReplacementEnabled, setAutomaticTextReplacementEnabled, NO)
KEPT(NSTextView, BOOL, isAutomaticSpellingCorrectionEnabled, setAutomaticSpellingCorrectionEnabled, NO) KEPT(NSTextView, BOOL, isAutomaticDataDetectionEnabled, setAutomaticDataDetectionEnabled, NO) KEPT(NSTextView, BOOL, isAutomaticLinkDetectionEnabled, setAutomaticLinkDetectionEnabled, NO)
KEPT(NSTextView, unsigned long long, enabledTextCheckingTypes, setEnabledTextCheckingTypes, 0) KEPT(NSTextView, BOOL, isGrammarCheckingEnabled, setGrammarCheckingEnabled, NO) KEPT(NSTextView, BOOL, smartInsertDeleteEnabled, setSmartInsertDeleteEnabled, NO) KEPT(NSTextView, BOOL, isIncrementalSearchingEnabled, setIncrementalSearchingEnabled, NO) KEPT(NSTextView, BOOL, usesFindBar, setUsesFindBar, NO) KEPT(NSTextView, BOOL, usesInspectorBar, setUsesInspectorBar, NO)
@implementation NSTextView (ScionDefaults) KEPT_ID(NSTextView, NSParagraphStyle *, defaultParagraphStyle, setDefaultParagraphStyle)
- (NSDictionary *)selectedTextAttributes { return objc_getAssociatedObject(self, @selector(selectedTextAttributes)) ?: @{NSBackgroundColorAttributeName: [NSColor selectedTextBackgroundColor], NSForegroundColorAttributeName: [NSColor selectedTextColor]}; }
- (void)setSelectedTextAttributes:(NSDictionary *)a { objc_setAssociatedObject(self, @selector(selectedTextAttributes), a, OBJC_ASSOCIATION_COPY_NONATOMIC); }
@end
@implementation NSColor (ScionCatalogs)
/* "System" and "controlTextColor": the color of that name; else one of the app's assets */
+ (NSColor *)colorWithCatalogName:(NSString *)c colorName:(NSString *)n { SEL s = NSSelectorFromString(n ?: @""); return [c isEqualToString:@"System"] && [NSColor respondsToSelector:s] ? [NSColor performSelector:s] : [NSColor colorNamed:n]; }
@end
@implementation NSResponder (ScionTextKeys)
- (void)insertParagraphSeparator:(id)s { [self doCommandBySelector:@selector(insertNewline:)]; } - (void)insertContainerBreak:(id)s {} - (void)insertDoubleQuoteIgnoringSubstitution:(id)s { [(id)self insertText:@"\""]; } - (void)insertSingleQuoteIgnoringSubstitution:(id)s { [(id)self insertText:@"'"]; } - (void)showGuessPanel:(id)s { NSBeep(); }
@end
@implementation NSLayoutManager (ScionApps) - (BOOL)drawsVerticallyForCharacterAtIndex:(NSUInteger)i { return NO; } @end
@implementation NSFont (ScionToolTips) + (NSFont *)toolTipsFontOfSize:(CGFloat)s { return [self systemFontOfSize:s > 0 ? s : 11]; } @end
@implementation NSEvent (ScionSwipe) - (void)trackSwipeEventWithOptions:(NSUInteger)o dampenAmountThresholdMin:(CGFloat)a max:(CGFloat)b usingHandler:(id)h {} @end
@implementation NSMutableAttributedString (ScionApps) - (void)applyFontTraits:(NSUInteger)t range:(NSRange)r { [self enumerateAttribute:NSFontAttributeName inRange:r options:0 usingBlock:^(id f, NSRange x, BOOL *stop) { [self addAttribute:NSFontAttributeName value:[[NSFontManager sharedFontManager] convertFont:f ?: [NSFont userFontOfSize:12] toHaveTrait:t] range:x]; }]; } - (void)fixFontAttributeInRange:(NSRange)r {} @end
@implementation NSView (ScionKeyLoop) - (NSView *)previousKeyView { return nil; } - (NSView *)previousValidKeyView { return nil; } @end
@implementation NSMenu (ScionApps) - (NSUInteger)propertiesToUpdate { return 0x3f; } @end   /* all of them */
