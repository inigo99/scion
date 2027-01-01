/* matrix.m — controls that newer programs left behind and older ones are full of: NSMatrix (a grid of cells: radio buttons, forms) and
 * NSCollectionView with its flow layout, NSRulerView, NSViewAnimation. A matrix's cells are shown by the views they would have on their own. */
#import "internal.h"
#import <objc/runtime.h>
@interface NSButton (Matrix) - (void)_mwTakeCell:(NSCell *)c; @end
@interface NSView (Matrix) - (void)_mwDecodeNib:(NSCoder *)c; - (void)viewWillDraw; @end
@interface NSObject (CollectionCalls) - (NSInteger)numberOfSections; - (NSInteger)numberOfItemsInSection:(NSInteger)s; @end
@interface NSAnimation : NSObject @property float currentProgress; - (instancetype)initWithDuration:(NSTimeInterval)d animationCurve:(NSUInteger)c; - (float)currentValue; @end
@interface NSIndexPath (ScionItems) @property(readonly) NSInteger item, section; + (NSIndexPath *)indexPathForItem:(NSInteger)i inSection:(NSInteger)s; @end
@implementation NSIndexPath (ScionItems) + (NSIndexPath *)indexPathForItem:(NSInteger)i inSection:(NSInteger)s { NSUInteger v[2] = {(NSUInteger)s, (NSUInteger)i}; return [self indexPathWithIndexes:v length:2]; } - (NSInteger)item { return (NSInteger)[self indexAtPosition:1]; } - (NSInteger)section { return (NSInteger)[self indexAtPosition:0]; } @end

/* ======================================================================= NSMatrix */
enum { RADIO = 0, HIGHLIGHT = 1, LIST = 2, TRACK = 3 };   /* NSMatrixMode */
@interface NSMatrix : NSControl { NSMutableArray *_cells, *_views; NSInteger _rows, _cols, _sel; NSUInteger _mode; NSSize _size, _gap; id _proto; Class _class; BOOL _empty, _syncing; SEL _double; id _delegate; } @end
@implementation NSMatrix
- (void)_setUp { if (_cells) return; _cells = [[NSMutableArray alloc] init]; _views = [[NSMutableArray alloc] init]; _sel = -1; _size = NSMakeSize(100, 17); _gap = NSMakeSize(1, 1); _class = [NSActionCell class]; }
- (instancetype)initWithFrame:(NSRect)f { if ((self = [super initWithFrame:f])) [self _setUp]; return self; }
- (instancetype)initWithFrame:(NSRect)f mode:(NSUInteger)m cellClass:(Class)c numberOfRows:(NSInteger)r numberOfColumns:(NSInteger)k { if ((self = [self initWithFrame:f])) { _mode = m; _class = c; [self renewRows:r columns:k]; } return self; }
- (instancetype)initWithFrame:(NSRect)f mode:(NSUInteger)m prototype:(NSCell *)c numberOfRows:(NSInteger)r numberOfColumns:(NSInteger)k { if ((self = [self initWithFrame:f])) { _mode = m; self.prototype = c; [self renewRows:r columns:k]; } return self; }
- (void)dealloc { [_cells release]; [_views release]; [_proto release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c]; [self _setUp]; uint32_t f = (uint32_t)[c decodeInt64ForKey:@"NSMatrixFlags"]; _mode = f & 0x40000000u ? RADIO : f & 0x80000000u ? HIGHLIGHT : f & 0x20000000u ? LIST : TRACK; _empty = (f & 0x10000000u) != 0;
    _rows = [c decodeIntegerForKey:@"NSNumRows"]; _cols = [c decodeIntegerForKey:@"NSNumCols"]; if ([c containsValueForKey:@"NSCellSize"]) _size = [c decodeSizeForKey:@"NSCellSize"]; if ([c containsValueForKey:@"NSIntercellSpacing"]) _gap = [c decodeSizeForKey:@"NSIntercellSpacing"];
    id p = [c decodeObjectForKey:@"NSProtoCell"]; if ([p isKindOfClass:[NSCell class]]) self.prototype = p;
    [_cells setArray:[c decodeObjectForKey:@"NSCells"] ?: @[]]; NSInteger r = [c containsValueForKey:@"NSSelectedRow"] ? [c decodeIntegerForKey:@"NSSelectedRow"] : 0, k = [c containsValueForKey:@"NSSelectedCol"] ? [c decodeIntegerForKey:@"NSSelectedCol"] : 0;
    [self _build]; if (_mode == RADIO && r >= 0 && k >= 0 && (r || k || !_empty)) [self selectCellAtRow:r column:k];
}
- (NSCell *)_new { NSCell *c = _proto ? [[_proto copy] autorelease] : [[[_class alloc] init] autorelease]; if (_proto) { c.title = [_proto title]; c.enabled = [_proto isEnabled]; } return c; }
/* one view for each cell, over the place of the cell */
- (void)_build {
    for (NSView *v in _views) [v removeFromSuperview]; [_views removeAllObjects];
    for (NSCell *c in _cells) {
        NSControl *v; c.controlView = self;
        if ([c isKindOfClass:[NSButtonCell class]]) { v = [[[NSButton alloc] initWithFrame:NSZeroRect] autorelease]; [(NSButton *)v _mwTakeCell:c]; if (_mode == RADIO && _proto == nil && [c isMemberOfClass:[NSButtonCell class]] && !c.image) [(NSButton *)v setButtonType:NSButtonTypeRadio]; }
        else { NSTextField *t = [[[NSTextField alloc] initWithFrame:NSZeroRect] autorelease]; t.editable = c.isEditable; t.bezeled = c.isBezeled; t.drawsBackground = NO; v = t; }
        if (c.font) v.font = c.font; v.target = self; v.action = @selector(_clicked:); [_views addObject:v]; [self addSubview:v];
    }
    [self _sync]; [self _place];
}
- (void)_sync {   /* what the program changed in the cells */
    if (_syncing) return; _syncing = YES;
    for (NSUInteger i = 0; i < [_views count]; i++) {
        NSCell *c = _cells[i]; NSControl *v = _views[i]; BOOL on = self.isEnabled && c.isEnabled; if (v.isEnabled != on) v.enabled = on;
        if ([v isKindOfClass:[NSButton class]]) { NSButton *b = (NSButton *)v; if (b.state != c.state) b.state = c.state; if ([c.title length] && ![b.title isEqualToString:c.title]) b.title = c.title; } else if (![v.stringValue isEqualToString:c.stringValue ?: @""]) v.stringValue = c.stringValue ?: @"";
    }
    _syncing = NO;
}
- (void)_place { for (NSUInteger i = 0; i < [_views count]; i++) [_views[i] setFrame:[self cellFrameAtRow:(NSInteger)i / MAX(_cols, 1) column:(NSInteger)i % MAX(_cols, 1)]]; }
- (void)setNeedsDisplay:(BOOL)f { if (_cells) [self _sync]; [super setNeedsDisplay:f]; }
- (void)setEnabled:(BOOL)f { [super setEnabled:f]; [self _sync]; }
- (void)_clicked:(NSControl *)v {
    NSUInteger i = [_views indexOfObjectIdenticalTo:v]; if (i == NSNotFound) return; NSCell *c = _cells[i];
    if ([v isKindOfClass:[NSButton class]]) { if (_mode == RADIO) { if (_empty && _sel == (NSInteger)i) [self deselectAllCells]; else [self _select:(NSInteger)i]; } else { c.state = ((NSButton *)v).state; _sel = (NSInteger)i; } } else { c.objectValue = v.objectValue; _sel = (NSInteger)i; }
    [self _sync]; [self sendAction];
}
- (void)_select:(NSInteger)i { if (i < 0 || i >= (NSInteger)[_cells count]) return; if (_mode == RADIO) for (NSCell *c in _cells) if (c.state) c.state = NSControlStateValueOff; _sel = i; if (_mode == RADIO || _mode == LIST) [_cells[(NSUInteger)i] setState:NSControlStateValueOn]; [self _sync]; }
- (BOOL)sendAction { NSCell *c = [self selectedCell]; SEL a = c.action ?: self.action; id t = c.action ? c.target : self.target; if (!a || (c && !c.isEnabled)) return NO; return [NSApp sendAction:a to:t from:self]; }
- (void)sendAction:(SEL)s to:(id)t forAllCells:(BOOL)all { for (NSCell *c in _cells) if ((all || c.state) && !((BOOL (*)(id, SEL, id))objc_msgSend)(t, s, c)) break; }
/* the grid */
- (NSInteger)numberOfRows { return _rows; } - (NSInteger)numberOfColumns { return _cols; } - (void)getNumberOfRows:(NSInteger *)r columns:(NSInteger *)c { if (r) *r = _rows; if (c) *c = _cols; } - (NSArray *)cells { return [[_cells copy] autorelease]; }
- (id)cellAtRow:(NSInteger)r column:(NSInteger)c { NSInteger i = r * _cols + c; return r >= 0 && c >= 0 && c < _cols && i < (NSInteger)[_cells count] ? _cells[(NSUInteger)i] : nil; }
- (id)cellWithTag:(NSInteger)t { for (NSCell *c in _cells) if (c.tag == t) return c; return nil; }
- (BOOL)getRow:(NSInteger *)r column:(NSInteger *)c ofCell:(NSCell *)x { NSUInteger i = [_cells indexOfObjectIdenticalTo:x]; if (i == NSNotFound) return NO; if (r) *r = (NSInteger)i / _cols; if (c) *c = (NSInteger)i % _cols; return YES; }
- (BOOL)getRow:(NSInteger *)r column:(NSInteger *)c forPoint:(NSPoint)p { for (NSInteger i = 0; i < (NSInteger)[_cells count]; i++) if (NSPointInRect(p, [self cellFrameAtRow:i / _cols column:i % _cols])) { if (r) *r = i / _cols; if (c) *c = i % _cols; return YES; } return NO; }
- (NSRect)cellFrameAtRow:(NSInteger)r column:(NSInteger)c { return NSMakeRect((CGFloat)c * (_size.width + _gap.width), (CGFloat)r * (_size.height + _gap.height), _size.width, _size.height); }
- (void)renewRows:(NSInteger)r columns:(NSInteger)c { [self _setUp]; _rows = r; _cols = c; while ((NSInteger)[_cells count] > r * c) [_cells removeLastObject]; while ((NSInteger)[_cells count] < r * c) [_cells addObject:[self _new]]; if (_sel >= r * c) _sel = -1; [self _build]; if (_mode == RADIO && !_empty && _sel < 0) [self _select:0]; }
- (void)addRow { [self insertRow:_rows]; } - (void)addColumn { [self insertColumn:_cols]; } - (void)insertRow:(NSInteger)r { [self insertRow:r withCells:nil]; } - (void)insertColumn:(NSInteger)c { [self insertColumn:c withCells:nil]; }
- (void)addRowWithCells:(NSArray *)a { [self insertRow:_rows withCells:a]; } - (void)addColumnWithCells:(NSArray *)a { [self insertColumn:_cols withCells:a]; }
- (void)insertRow:(NSInteger)r withCells:(NSArray *)a { if (!_cols) _cols = MAX((NSInteger)[a count], 1); for (NSInteger c = 0; c < _cols; c++) [_cells insertObject:c < (NSInteger)[a count] ? a[(NSUInteger)c] : [self _new] atIndex:(NSUInteger)(r * _cols + c)]; _rows++; if (_sel >= r * _cols) _sel += _cols; [self _build]; }
- (void)insertColumn:(NSInteger)k withCells:(NSArray *)a { if (!_rows) _rows = MAX((NSInteger)[a count], 1); for (NSInteger r = _rows; r--;) [_cells insertObject:r < (NSInteger)[a count] ? a[(NSUInteger)r] : [self _new] atIndex:(NSUInteger)(r * _cols + k)]; _cols++; [self _build]; }
- (void)removeRow:(NSInteger)r { if (r < 0 || r >= _rows) return; [_cells removeObjectsInRange:NSMakeRange((NSUInteger)(r * _cols), (NSUInteger)_cols)]; _rows--; _sel = -1; [self _build]; } - (void)removeColumn:(NSInteger)c { if (c < 0 || c >= _cols) return; for (NSInteger r = _rows; r--;) [_cells removeObjectAtIndex:(NSUInteger)(r * _cols + c)]; _cols--; _sel = -1; [self _build]; }
- (void)putCell:(NSCell *)x atRow:(NSInteger)r column:(NSInteger)c { if ([self cellAtRow:r column:c]) { [_cells replaceObjectAtIndex:(NSUInteger)(r * _cols + c) withObject:x]; [self _build]; } }
- (void)sortUsingSelector:(SEL)s { [_cells sortUsingSelector:s]; [self _build]; }
/* the selection */
- (id)selectedCell { return _sel >= 0 && _sel < (NSInteger)[_cells count] ? _cells[(NSUInteger)_sel] : nil; } - (NSArray *)selectedCells { NSMutableArray *r = [NSMutableArray array]; for (NSCell *c in _cells) if (c.state || c == [self selectedCell]) [r addObject:c]; return r; }
- (NSInteger)selectedRow { return _sel < 0 ? -1 : _sel / MAX(_cols, 1); } - (NSInteger)selectedColumn { return _sel < 0 ? -1 : _sel % MAX(_cols, 1); } - (NSInteger)selectedTag { return [self selectedCell] ? [[self selectedCell] tag] : -1; }
- (void)selectCellAtRow:(NSInteger)r column:(NSInteger)c { if ([self cellAtRow:r column:c]) [self _select:r * _cols + c]; else if (_empty) [self deselectAllCells]; } - (void)selectCell:(NSCell *)c { NSUInteger i = [_cells indexOfObjectIdenticalTo:c]; if (i != NSNotFound) [self _select:(NSInteger)i]; }
- (BOOL)selectCellWithTag:(NSInteger)t { NSCell *c = [self cellWithTag:t]; if (c) [self selectCell:c]; return c != nil; } - (void)deselectAllCells { for (NSCell *c in _cells) c.state = NSControlStateValueOff; _sel = -1; [self _sync]; } - (void)deselectSelectedCell { [self deselectAllCells]; } - (void)selectAll:(id)s { for (NSCell *c in _cells) c.state = NSControlStateValueOn; [self _sync]; }
- (void)setState:(NSInteger)v atRow:(NSInteger)r column:(NSInteger)c { if (_mode == RADIO && v) [self selectCellAtRow:r column:c]; else { [[self cellAtRow:r column:c] setState:v]; [self _sync]; } } - (void)highlightCell:(BOOL)f atRow:(NSInteger)r column:(NSInteger)c {}
/* its settings */
- (NSUInteger)mode { return _mode; } - (void)setMode:(NSUInteger)m { _mode = m; } - (NSSize)cellSize { return _size; } - (void)setCellSize:(NSSize)s { _size = s; [self _place]; } - (NSSize)intercellSpacing { return _gap; } - (void)setIntercellSpacing:(NSSize)s { _gap = s; [self _place]; }
- (BOOL)allowsEmptySelection { return _empty; } - (void)setAllowsEmptySelection:(BOOL)f { _empty = f; } - (id)prototype { return _proto; } - (void)setPrototype:(NSCell *)c { [c retain]; [_proto release]; _proto = c; } - (Class)cellClass { return _class; } - (void)setCellClass:(Class)c { _class = c; }
- (void)sizeToCells { NSRect f = self.frame; f.size = NSMakeSize((CGFloat)_cols * (_size.width + _gap.width) - _gap.width, (CGFloat)_rows * (_size.height + _gap.height) - _gap.height); if (_rows && _cols) self.frame = f; } - (NSSize)intrinsicContentSize { return NSMakeSize((CGFloat)_cols * (_size.width + _gap.width) - _gap.width, (CGFloat)_rows * (_size.height + _gap.height) - _gap.height); }
- (void)sizeToFit { NSSize m = _size; for (NSControl *v in _views) { NSSize s = [v fittingSize]; m.width = MAX(m.width, s.width); m.height = MAX(m.height, s.height); } _size = m; [self sizeToCells]; [self _place]; }
- (void)setAutosizesCells:(BOOL)f {} - (void)setValidateSize:(BOOL)f {} - (void)setSelectionByRect:(BOOL)f {} - (void)setTabKeyTraversesCells:(BOOL)f {} - (void)setDrawsBackground:(BOOL)f {} - (void)setBackgroundColor:(id)c {} - (void)setDrawsCellBackground:(BOOL)f {} - (void)setCellBackgroundColor:(id)c {} - (void)setScrollable:(BOOL)f {}
- (SEL)doubleAction { return _double; } - (void)setDoubleAction:(SEL)s { _double = s; } - (id)delegate { return _delegate; } - (void)setDelegate:(id)d { _delegate = d; } - (NSString *)stringValue { return [[self selectedCell] stringValue] ?: @""; }
@end
@interface NSForm : NSMatrix @end @implementation NSForm @end
@interface NSBrowserCell : NSCell { BOOL _leaf, _loaded; } @property(getter=isLeaf) BOOL leaf; @property(getter=isLoaded) BOOL loaded; @end @implementation NSBrowserCell @synthesize leaf = _leaf, loaded = _loaded; + (NSImage *)branchImage { return nil; } @end

/* ======================================================================= NSCollectionView: its items in rows, as many as fit */
@interface NSCollectionViewItem : NSViewController @property(getter=isSelected, nonatomic) BOOL selected; @property NSInteger highlightState; @property(assign) IBOutlet NSImageView *imageView; @property(assign) IBOutlet NSTextField *textField; @property(assign) NSView *collectionView; @property(copy) NSArray *draggingImageComponents; @end
@implementation NSCollectionViewItem { BOOL _on; } - (BOOL)isSelected { return _on; } - (void)setSelected:(BOOL)f { _on = f; [self.view setNeedsDisplay:YES]; } - (void)prepareForReuse {} - (void)apply:(id)a {} - (id)preferredLayoutAttributesFittingAttributes:(id)a { return a; } - (id)copyWithZone:(NSZone *)z { return [[[self class] alloc] initWithNibName:self.nibName bundle:self.nibBundle]; } @end
@interface NSCollectionViewLayoutAttributes : NSObject <NSCopying> @property NSRect frame; @property CGFloat alpha; @property(getter=isHidden) BOOL hidden; @property NSInteger zIndex; @property(retain) NSIndexPath *indexPath; @end
@implementation NSCollectionViewLayoutAttributes + (instancetype)layoutAttributesForItemWithIndexPath:(NSIndexPath *)p { NSCollectionViewLayoutAttributes *a = [[[self alloc] init] autorelease]; a.indexPath = p; a.alpha = 1; return a; } - (id)copyWithZone:(NSZone *)z { NSCollectionViewLayoutAttributes *a = [[[self class] alloc] init]; a.frame = self.frame; a.alpha = self.alpha; a.indexPath = self.indexPath; return a; } - (NSSize)size { return self.frame.size; } - (void)dealloc { [_indexPath release]; [super dealloc]; } @end
@interface NSCollectionViewLayout : NSObject { @public NSView *_view; } @end
@implementation NSCollectionViewLayout - (instancetype)initWithCoder:(NSCoder *)c { return [self init]; } - (NSView *)collectionView { return _view; } - (void)prepareLayout {} - (void)invalidateLayout { [_view setNeedsLayout:YES]; } - (NSSize)collectionViewContentSize { return NSZeroSize; } - (id)layoutAttributesForItemAtIndexPath:(NSIndexPath *)p { return nil; } @end
@interface NSCollectionViewFlowLayout : NSCollectionViewLayout { NSMutableArray *_at; NSSize _all; } @property CGFloat minimumLineSpacing, minimumInteritemSpacing; @property NSSize itemSize, estimatedItemSize, headerReferenceSize, footerReferenceSize; @property NSInteger scrollDirection; @property NSEdgeInsets sectionInset; @property BOOL sectionHeadersPinToVisibleBounds, sectionFootersPinToVisibleBounds; @end
@interface NSCollectionViewGridLayout : NSCollectionViewFlowLayout @end @implementation NSCollectionViewGridLayout @end
@interface NSCollectionView : NSView { NSMutableDictionary *_classes, *_shown; NSMutableSet *_on; NSMutableArray *_counts; NSCollectionViewLayout *_how; NSArray *_content; NSCollectionViewItem *_model; BOOL _can, _many, _empty; NSArray *_colors; }
@property(assign, nonatomic) id dataSource, delegate; @end
@implementation NSCollectionViewFlowLayout
- (instancetype)init { if ((self = [super init])) { self.minimumLineSpacing = self.minimumInteritemSpacing = 10; self.itemSize = NSMakeSize(50, 50); } return self; } - (void)dealloc { [_at release]; [super dealloc]; }
- (void)prepareLayout {
    NSCollectionView *v = (NSCollectionView *)_view; id d = v.delegate; [_at release]; _at = [[NSMutableArray alloc] init]; NSEdgeInsets in = self.sectionInset; BOOL across = self.scrollDirection == 1; CGFloat room = across ? NSHeight(v.superview ? v.superview.bounds : v.bounds) : NSWidth(v.superview ? v.superview.bounds : v.bounds), main = 0;
    for (NSInteger s = 0; s < [v numberOfSections]; s++) {
        NSMutableArray *row = [NSMutableArray array]; CGFloat start = across ? in.top : in.left, cross = start, tall = 0; main += across ? in.left : in.top;
        for (NSInteger i = 0, n = [v numberOfItemsInSection:s]; i < n; i++) {
            NSIndexPath *p = [NSIndexPath indexPathForItem:i inSection:s]; NSSize z = [d respondsToSelector:@selector(collectionView:layout:sizeForItemAtIndexPath:)] ? ((NSSize (*)(id, SEL, id, id, id))objc_msgSend)(d, @selector(collectionView:layout:sizeForItemAtIndexPath:), v, self, p) : self.itemSize;
            CGFloat a = across ? z.height : z.width, b = across ? z.width : z.height; if (cross > start && cross + a > room - (across ? in.bottom : in.right)) { cross = start; main += tall + self.minimumLineSpacing; tall = 0; }
            [row addObject:[NSValue valueWithRect:across ? NSMakeRect(main, cross, z.width, z.height) : NSMakeRect(cross, main, z.width, z.height)]]; cross += a + self.minimumInteritemSpacing; tall = MAX(tall, b);
        }
        main += tall + (across ? in.right : in.bottom); [_at addObject:row];
    }
    _all = across ? NSMakeSize(main, room) : NSMakeSize(room, main);
}
- (NSSize)collectionViewContentSize { return _all; }
- (id)layoutAttributesForItemAtIndexPath:(NSIndexPath *)p { NSArray *s = p.section < (NSInteger)[_at count] ? _at[(NSUInteger)p.section] : nil; if (p.item >= (NSInteger)[s count]) return nil; NSCollectionViewLayoutAttributes *a = [NSCollectionViewLayoutAttributes layoutAttributesForItemWithIndexPath:p]; a.frame = [s[(NSUInteger)p.item] rectValue]; return a; }
@end
@interface NSCollectionView (MWDown) - (void)_mwDown:(NSEvent *)e; @end   /* dragging.m */
@implementation NSCollectionView
@synthesize dataSource = _dataSource, delegate = _delegate;
- (instancetype)initWithFrame:(NSRect)f { if ((self = [super initWithFrame:f])) { _classes = [[NSMutableDictionary alloc] init]; _shown = [[NSMutableDictionary alloc] init]; _on = [[NSMutableSet alloc] init]; _counts = [[NSMutableArray alloc] init]; _empty = YES; self.collectionViewLayout = [[[NSCollectionViewFlowLayout alloc] init] autorelease]; } return self; }
- (void)dealloc { [_classes release]; [_shown release]; [_on release]; [_counts release]; _how->_view = nil; [_how release]; [_content release]; [_model release]; [_colors release]; [super dealloc]; }
- (void)_mwDecodeNib:(NSCoder *)c { [super _mwDecodeNib:c]; id l = [c decodeObjectForKey:@"NSCollectionViewLayout"]; if ([l isKindOfClass:[NSCollectionViewLayout class]]) self.collectionViewLayout = l; _can = [c decodeBoolForKey:@"NSSelectable"]; _many = [c decodeBoolForKey:@"NSAllowsMultipleSelection"]; }
- (BOOL)isFlipped { return YES; } - (BOOL)acceptsFirstResponder { return YES; }
- (void)setDataSource:(id)d { _dataSource = d; [self setNeedsLayout:YES]; } - (NSCollectionViewLayout *)collectionViewLayout { return _how; } - (void)setCollectionViewLayout:(NSCollectionViewLayout *)l { [l retain]; if (_how) _how->_view = nil; [_how release]; _how = l; l->_view = self; [self setNeedsLayout:YES]; }
- (NSInteger)numberOfSections { return _content ? 1 : [_dataSource respondsToSelector:@selector(numberOfSectionsInCollectionView:)] ? ((NSInteger (*)(id, SEL, id))objc_msgSend)(_dataSource, @selector(numberOfSectionsInCollectionView:), self) : _dataSource ? 1 : 0; }
- (NSInteger)numberOfItemsInSection:(NSInteger)s { return _content ? (NSInteger)[_content count] : [_dataSource respondsToSelector:@selector(collectionView:numberOfItemsInSection:)] ? ((NSInteger (*)(id, SEL, id, NSInteger))objc_msgSend)(_dataSource, @selector(collectionView:numberOfItemsInSection:), self, s) : 0; }
- (void)registerClass:(Class)c forItemWithIdentifier:(NSString *)i { if (c) _classes[i] = (id)c; else [_classes removeObjectForKey:i]; } - (void)registerNib:(NSNib *)n forItemWithIdentifier:(NSString *)i { if (n) _classes[i] = n; else [_classes removeObjectForKey:i]; } - (void)registerClass:(Class)c forSupplementaryViewOfKind:(NSString *)k withIdentifier:(NSString *)i {} - (void)registerNib:(id)n forSupplementaryViewOfKind:(NSString *)k withIdentifier:(NSString *)i {}
- (NSCollectionViewItem *)makeItemWithIdentifier:(NSString *)i forIndexPath:(NSIndexPath *)p {   /* ponytail: always a new one; reuse when a list has thousands */
    id from = _classes[i]; NSCollectionViewItem *o = nil;
    if ([from isKindOfClass:[NSNib class]]) { NSArray *top = nil; [from instantiateWithOwner:self topLevelObjects:&top]; for (id x in top) if ([x isKindOfClass:[NSCollectionViewItem class]]) o = x; }
    else { Class c = (Class)from ?: NSClassFromString(i) ?: [NSCollectionViewItem class]; o = [[[c alloc] initWithNibName:!from && [[NSBundle mainBundle] pathForResource:i ofType:@"nib"] ? i : nil bundle:nil] autorelease]; }
    [(id)o performSelector:@selector(setIdentifier:) withObject:i]; return o;
}
- (NSCollectionViewItem *)_make:(NSIndexPath *)p { if (_content) { NSCollectionViewItem *i = [[_model copy] autorelease]; i.representedObject = _content[(NSUInteger)p.item]; return i; } return ((id (*)(id, SEL, id, id))objc_msgSend)(_dataSource, @selector(collectionView:itemForRepresentedObjectAtIndexPath:), self, p); }
- (void)layout {   /* the items in sight, and no others */
    [super layout]; if (!_dataSource && !_content) return; [_how prepareLayout]; NSSize all = [_how collectionViewContentSize]; NSView *up = self.superview; if ([up isKindOfClass:[NSClipView class]]) { NSSize s = NSMakeSize(MAX(all.width, NSWidth(up.bounds)), MAX(all.height, NSHeight(up.bounds))); if (!NSEqualSizes(s, self.frame.size)) [self setFrameSize:s]; }
    NSRect see = up ? NSInsetRect([self convertRect:up.bounds fromView:up], -200, -200) : self.bounds;
    for (NSInteger s = 0, m = [self numberOfSections]; s < m; s++) for (NSInteger i = 0, n = [self numberOfItemsInSection:s]; i < n; i++) {
        NSIndexPath *p = [NSIndexPath indexPathForItem:i inSection:s]; NSRect f = [[_how layoutAttributesForItemAtIndexPath:p] frame]; NSCollectionViewItem *it = _shown[p];
        if (!NSIntersectsRect(f, see)) { if (it) { [it.view removeFromSuperview]; [_shown removeObjectForKey:p]; } continue; }
        if (!it) { if (!(it = [self _make:p])) continue; it.collectionView = self; _shown[p] = it; it.view.translatesAutoresizingMaskIntoConstraints = YES; it.selected = [_on containsObject:p]; [self addSubview:it.view]; }
        if (!NSEqualRects(it.view.frame, f)) it.view.frame = f;
    }
}
- (void)viewWillDraw { [self layout]; [super viewWillDraw]; }
- (void)reloadData { for (NSCollectionViewItem *i in [_shown allValues]) [i.view removeFromSuperview]; [_shown removeAllObjects]; [_on removeAllObjects]; [self setNeedsLayout:YES]; [self setNeedsDisplay:YES]; }
- (void)_again { NSSet *on = [[_on copy] autorelease]; [self reloadData]; [_on setSet:on]; }
- (void)reloadSections:(id)s { [self _again]; } - (void)reloadItemsAtIndexPaths:(id)s { [self _again]; } - (void)insertItemsAtIndexPaths:(id)s { [self _again]; } - (void)deleteItemsAtIndexPaths:(id)s { [self _again]; } - (void)insertSections:(id)s { [self _again]; } - (void)deleteSections:(id)s { [self _again]; } - (void)moveItemAtIndexPath:(id)a toIndexPath:(id)b { [self _again]; }
- (void)performBatchUpdates:(void (^)(void))u completionHandler:(void (^)(BOOL))d { if (u) u(); [self _again]; if (d) d(YES); }
- (NSCollectionViewItem *)itemAtIndexPath:(NSIndexPath *)p { return _shown[p]; } - (NSCollectionViewItem *)itemAtIndex:(NSUInteger)i { [self layout]; return _shown[[NSIndexPath indexPathForItem:(NSInteger)i inSection:0]]; } - (NSArray *)visibleItems { return [_shown allValues]; } - (NSSet *)indexPathsForVisibleItems { return [NSSet setWithArray:[_shown allKeys]]; } - (NSIndexPath *)indexPathForItem:(NSCollectionViewItem *)i { return [[_shown allKeysForObject:i] firstObject]; }
- (NSIndexPath *)indexPathForItemAtPoint:(NSPoint)q { for (NSIndexPath *p in _shown) if (NSPointInRect(q, [[_shown[p] view] frame])) return p; return nil; } - (id)layoutAttributesForItemAtIndexPath:(NSIndexPath *)p { return [_how layoutAttributesForItemAtIndexPath:p]; } - (NSRect)frameForItemAtIndex:(NSUInteger)i { [_how prepareLayout]; return [[_how layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:(NSInteger)i inSection:0]] frame]; }
- (BOOL)isSelectable { return _can; } - (void)setSelectable:(BOOL)f { _can = f; } - (BOOL)allowsMultipleSelection { return _many; } - (void)setAllowsMultipleSelection:(BOOL)f { _many = f; } - (BOOL)allowsEmptySelection { return _empty; } - (void)setAllowsEmptySelection:(BOOL)f { _empty = f; } - (NSArray *)backgroundColors { return _colors; } - (void)setBackgroundColors:(NSArray *)c { [_colors autorelease]; _colors = [c copy]; } - (void)setBackgroundView:(id)v {} - (void)setBackgroundViewScrollsWithContent:(BOOL)f {}
- (NSSet *)selectionIndexPaths { return [[_on copy] autorelease]; } - (void)setSelectionIndexPaths:(NSSet *)s { [_on setSet:s ?: [NSSet set]]; for (NSIndexPath *p in _shown) [_shown[p] setSelected:[_on containsObject:p]]; }
- (NSIndexSet *)selectionIndexes { NSMutableIndexSet *r = [NSMutableIndexSet indexSet]; for (NSIndexPath *p in _on) if (!p.section) [r addIndex:(NSUInteger)p.item]; return r; } - (void)setSelectionIndexes:(NSIndexSet *)s { NSMutableSet *r = [NSMutableSet set]; for (NSUInteger i = s.firstIndex; i != NSNotFound; i = [s indexGreaterThanIndex:i]) [r addObject:[NSIndexPath indexPathForItem:(NSInteger)i inSection:0]]; self.selectionIndexPaths = r; }
- (void)selectItemsAtIndexPaths:(NSSet *)s scrollPosition:(NSUInteger)q { self.selectionIndexPaths = [_on setByAddingObjectsFromSet:s]; if (q) [self scrollToItemsAtIndexPaths:s scrollPosition:q]; } - (void)deselectItemsAtIndexPaths:(NSSet *)s { NSMutableSet *r = [[_on mutableCopy] autorelease]; [r minusSet:s]; self.selectionIndexPaths = r; } - (void)deselectAll:(id)s { self.selectionIndexPaths = [NSSet set]; }
- (void)scrollToItemsAtIndexPaths:(NSSet *)s scrollPosition:(NSUInteger)q { [_how prepareLayout]; id p = [s anyObject]; if (p) [self scrollRectToVisible:[[_how layoutAttributesForItemAtIndexPath:p] frame]]; }
- (void)_tell:(SEL)s with:(NSSet *)p { if ([p count] && [_delegate respondsToSelector:s]) ((void (*)(id, SEL, id, id))objc_msgSend)(_delegate, s, self, p); }
- (void)mouseDown:(NSEvent *)e {
    [self _mwDown:e]; if (!_can) { [super mouseDown:e]; return; } NSIndexPath *p = [self indexPathForItemAtPoint:[self convertPoint:e.locationInWindow fromView:nil]]; NSSet *was = self.selectionIndexPaths; BOOL more = _many && e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagShift); NSMutableSet *now = more ? [[was mutableCopy] autorelease] : [NSMutableSet set];
    if (p) { if (more && [now containsObject:p]) [now removeObject:p]; else [now addObject:p]; } else if (!_empty) return;
    NSMutableSet *off = [[was mutableCopy] autorelease], *on = [[now mutableCopy] autorelease]; [off minusSet:now]; [on minusSet:was]; SEL ask = @selector(collectionView:shouldSelectItemsAtIndexPaths:); if ([on count] && [_delegate respondsToSelector:ask]) { NSSet *ok = ((id (*)(id, SEL, id, id))objc_msgSend)(_delegate, ask, self, on); [now minusSet:on]; [now unionSet:ok]; on = [[ok mutableCopy] autorelease]; }
    self.selectionIndexPaths = now; [self _tell:@selector(collectionView:didDeselectItemsAtIndexPaths:) with:off]; [self _tell:@selector(collectionView:didSelectItemsAtIndexPaths:) with:on];
}
- (NSArray *)content { return _content; } - (void)setContent:(NSArray *)c { [_content autorelease]; _content = [c copy]; [self reloadData]; } - (id)itemPrototype { return _model; } - (void)setItemPrototype:(NSCollectionViewItem *)i { [i retain]; [_model release]; _model = i; if (i && [_how isKindOfClass:[NSCollectionViewFlowLayout class]]) ((NSCollectionViewFlowLayout *)_how).itemSize = i.view.frame.size; [self reloadData]; }
- (void)setMinItemSize:(NSSize)s { if ([_how isKindOfClass:[NSCollectionViewFlowLayout class]] && s.width) ((NSCollectionViewFlowLayout *)_how).itemSize = s; } - (void)setMaxItemSize:(NSSize)s {} - (void)setMaxNumberOfColumns:(NSUInteger)n {} - (void)setMaxNumberOfRows:(NSUInteger)n {} - (void)setDraggingSourceOperationMask:(NSUInteger)m forLocal:(BOOL)f {}
@end

/* ======================================================================= rulers: their place and settings; a program's own draws itself */
@interface NSRulerView : NSView { NSScrollView *_scroll; NSView *_client; NSUInteger _dir; CGFloat _thick; NSMutableArray *_marks; CGFloat _origin; NSString *_unit; } @end
@implementation NSRulerView
- (instancetype)initWithScrollView:(NSScrollView *)s orientation:(NSUInteger)o { if ((self = [self initWithFrame:NSMakeRect(0, 0, 16, 16)])) { _scroll = s; _dir = o; } return self; } - (void)dealloc { [_marks release]; [_unit release]; [super dealloc]; } + (void)registerUnitWithName:(NSString *)n abbreviation:(NSString *)a unitToPointsConversionFactor:(CGFloat)f stepUpCycle:(NSArray *)u stepDownCycle:(NSArray *)d {}
- (NSScrollView *)scrollView { return _scroll; } - (void)setScrollView:(NSScrollView *)s { _scroll = s; } - (NSView *)clientView { return _client; } - (void)setClientView:(NSView *)v { _client = v; } - (NSUInteger)orientation { return _dir; } - (void)setOrientation:(NSUInteger)o { _dir = o; } - (CGFloat)ruleThickness { return _thick ?: 16; } - (void)setRuleThickness:(CGFloat)t { _thick = t; [_scroll tile]; }
- (CGFloat)requiredThickness { return [self ruleThickness]; } - (CGFloat)baselineLocation { return 0; } - (CGFloat)reservedThicknessForMarkers { return 0; } - (void)setReservedThicknessForMarkers:(CGFloat)t {} - (CGFloat)reservedThicknessForAccessoryView { return 0; } - (void)setReservedThicknessForAccessoryView:(CGFloat)t {} - (NSString *)measurementUnits { return _unit ?: @"Inches"; } - (void)setMeasurementUnits:(NSString *)u { [_unit autorelease]; _unit = [u copy]; }
- (CGFloat)originOffset { return _origin; } - (void)setOriginOffset:(CGFloat)o { _origin = o; } - (NSArray *)markers { return _marks; } - (void)setMarkers:(NSArray *)m { [_marks autorelease]; _marks = [m mutableCopy]; [self setNeedsDisplay:YES]; } - (void)addMarker:(id)m { if (!_marks) _marks = [[NSMutableArray alloc] init]; [_marks addObject:m]; } - (void)removeMarker:(id)m { [_marks removeObject:m]; } - (void)setAccessoryView:(id)v {} - (id)accessoryView { return nil; }
- (void)moveRulerlineFromLocation:(CGFloat)a toLocation:(CGFloat)b { [self setNeedsDisplay:YES]; } - (void)invalidateHashMarks { [self setNeedsDisplay:YES]; } - (void)drawHashMarksAndLabelsInRect:(NSRect)r {} - (void)drawMarkersInRect:(NSRect)r {} - (void)drawRect:(NSRect)r { [self drawHashMarksAndLabelsInRect:r]; [self drawMarkersInRect:r]; }
@end
@interface NSRulerMarker : NSObject { NSRulerView *_ruler; NSImage *_image; CGFloat _at; } @property(getter=isMovable) BOOL movable; @property(getter=isRemovable) BOOL removable; @property(copy) id representedObject; @end
@implementation NSRulerMarker - (instancetype)initWithRulerView:(NSRulerView *)r markerLocation:(CGFloat)l image:(NSImage *)i imageOrigin:(NSPoint)o { _ruler = r; _at = l; _image = [i retain]; return self; } - (void)dealloc { [_image release]; [super dealloc]; } - (NSRulerView *)ruler { return _ruler; } - (CGFloat)markerLocation { return _at; } - (void)setMarkerLocation:(CGFloat)l { _at = l; } - (NSImage *)image { return _image; } - (BOOL)isDragging { return NO; } @end

/* ======================================================================= NSViewAnimation: views and windows to a frame, in and out */
extern NSString *const NSViewAnimationTargetKey, *const NSViewAnimationStartFrameKey, *const NSViewAnimationEndFrameKey;
@interface NSViewAnimation : NSAnimation { NSArray *_list; } @end
@implementation NSViewAnimation
- (instancetype)initWithViewAnimations:(NSArray *)a { if ((self = [self initWithDuration:0.25 animationCurve:0])) _list = [a copy]; return self; } - (void)dealloc { [_list release]; [super dealloc]; } - (NSArray *)viewAnimations { return _list; } - (void)setViewAnimations:(NSArray *)a { [_list autorelease]; _list = [a copy]; }
- (void)setCurrentProgress:(float)t {
    [super setCurrentProgress:t]; CGFloat p = [self currentValue];
    for (NSDictionary *d in _list) {
        id o = d[NSViewAnimationTargetKey]; NSString *fx = d[@"NSViewAnimationEffectKey"]; NSValue *to = d[NSViewAnimationEndFrameKey], *from = d[NSViewAnimationStartFrameKey];
        if (to && from) { NSRect a = [from rectValue], b = [to rectValue]; NSRect r = NSMakeRect(a.origin.x + (b.origin.x - a.origin.x) * p, a.origin.y + (b.origin.y - a.origin.y) * p, a.size.width + (b.size.width - a.size.width) * p, a.size.height + (b.size.height - a.size.height) * p); if ([o isKindOfClass:[NSWindow class]]) [o setFrame:r display:YES]; else [o setFrame:r]; } else if (to && t >= 1) { if ([o isKindOfClass:[NSWindow class]]) [o setFrame:[to rectValue] display:YES]; else [o setFrame:[to rectValue]]; }
        BOOL out = [fx isEqualToString:@"NSViewAnimationFadeOutEffect"]; if (!fx) continue; [o setAlphaValue:out ? 1 - p : p]; if (out && t >= 1) { if ([o isKindOfClass:[NSWindow class]]) [o orderOut:nil]; else [o setHidden:YES]; [o setAlphaValue:1]; } else if (!out && ![o isKindOfClass:[NSWindow class]]) [o setHidden:NO];
    }
}
@end
