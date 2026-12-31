/* Older controls and older Foundation: a matrix of radio buttons, a collection view with its flow layout, collections by key, comparison
 * predicates, notification queues, map tables from C. */
#import <AppKit/AppKit.h>
#import <objc/message.h>
static int bad;
#define CHECK(c) do { if (!(c)) { printf("line %d: %s\n", __LINE__, #c); bad = 1; } } while (0)
@interface NSMatrix : NSControl - (instancetype)initWithFrame:(NSRect)f mode:(NSUInteger)m prototype:(NSCell *)c numberOfRows:(NSInteger)r numberOfColumns:(NSInteger)k; - (id)cellAtRow:(NSInteger)r column:(NSInteger)c; - (id)selectedCell; - (NSInteger)selectedRow; - (BOOL)selectCellWithTag:(NSInteger)t; - (void)addRow; - (NSInteger)numberOfRows; - (void)sizeToCells; - (void)setCellSize:(NSSize)s; - (BOOL)getRow:(NSInteger *)r column:(NSInteger *)c ofCell:(NSCell *)x; @end
@interface NSCollectionViewItem : NSViewController @property(getter=isSelected) BOOL selected; @end
@interface NSCollectionView : NSView @property(assign) id dataSource, delegate; @property(copy) NSSet *selectionIndexPaths; @property(getter=isSelectable) BOOL selectable; - (id)collectionViewLayout; - (void)registerClass:(Class)c forItemWithIdentifier:(NSString *)i; - (id)makeItemWithIdentifier:(NSString *)i forIndexPath:(NSIndexPath *)p; - (void)reloadData; - (NSArray *)visibleItems; - (NSCollectionViewItem *)itemAtIndex:(NSUInteger)i; @end
@interface NSObject (Flow) - (void)setItemSize:(NSSize)s; - (void)setMinimumInteritemSpacing:(CGFloat)s; - (void)setMinimumLineSpacing:(CGFloat)s; @end
@interface CALayer (Clock) @property float speed; @property double beginTime, timeOffset; - (double)convertTime:(double)t fromLayer:(CALayer *)l; - (double)convertTime:(double)t toLayer:(CALayer *)l; @end
@interface NSRunningApplication (Launch) @property(readonly, getter=isFinishedLaunching) BOOL finishedLaunching; @end
@interface NSIndexPath (Items) @property(readonly) NSInteger item, section; + (NSIndexPath *)indexPathForItem:(NSInteger)i inSection:(NSInteger)s; @end
@interface NSExpression : NSObject + (instancetype)expressionForKeyPath:(NSString *)k; + (instancetype)expressionForConstantValue:(id)v; @end
@interface NSComparisonPredicate : NSPredicate + (instancetype)predicateWithLeftExpression:(id)l rightExpression:(id)r modifier:(NSUInteger)m type:(NSUInteger)t options:(NSUInteger)o; @end
@interface NSNotificationQueue : NSObject + (instancetype)defaultQueue; - (void)enqueueNotification:(NSNotification *)n postingStyle:(NSUInteger)s; @end
@interface NSObject (Keys) - (NSMutableArray *)mutableArrayValueForKey:(NSString *)k; @end
typedef struct { void *h, *e, *r, *l, *d; const void *no; } KeyCalls; typedef struct { void *r, *l, *d; } ValueCalls;
extern const KeyCalls NSIntegerMapKeyCallBacks, NSObjectMapKeyCallBacks; extern const ValueCalls NSIntegerMapValueCallBacks, NSObjectMapValueCallBacks; extern void *NSCreateMapTable(KeyCalls, ValueCalls, NSUInteger), *NSMapGet(void *, const void *); extern void NSMapInsert(void *, const void *, const void *), NSMapRemove(void *, const void *); extern NSUInteger NSCountMapTable(void *);
@interface Item : NSCollectionViewItem @end @implementation Item - (void)loadView { self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)]; } @end
@interface Owner : NSObject { @public int hits; } @property(retain) NSArray *names; @end
@implementation Owner
- (void)pick:(id)s { hits++; } - (void)note:(NSNotification *)n { hits++; }
- (NSInteger)collectionView:(id)v numberOfItemsInSection:(NSInteger)s { return 1000; }
- (id)collectionView:(id)v itemForRepresentedObjectAtIndexPath:(NSIndexPath *)p { Item *i = [v makeItemWithIdentifier:@"x" forIndexPath:p]; i.representedObject = @(p.item); return i; }
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x { hits++; }
@end
typedef const void *CP; typedef struct { CFIndex v; CP (*retain)(CFAllocatorRef, CP); void (*release)(CFAllocatorRef, CP); CP description; Boolean (*equal)(CP, CP); CFHashCode (*hash)(CP); } keycalls;
extern const char kCFTypeDictionaryValueCallBacks[]; typedef CFComparisonResult (*cmpfn)(CP, CP, void *); typedef struct __CFSet *MSet;
extern CFMutableDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef, CFIndex, CP, CP); extern CFDictionaryRef CFDictionaryCreateCopy(CFAllocatorRef, CFDictionaryRef); extern void CFDictionarySetValue(CFMutableDictionaryRef, CP, CP), CFDictionaryRemoveValue(CFMutableDictionaryRef, CP); extern CP CFDictionaryGetValue(CFDictionaryRef, CP); extern Boolean CFDictionaryGetValueIfPresent(CFDictionaryRef, CP, CP *), CFDictionaryContainsKey(CFDictionaryRef, CP); extern CFIndex CFDictionaryGetCount(CFDictionaryRef);
extern CFMutableArrayRef CFArrayCreateMutable(CFAllocatorRef, CFIndex, CP); extern void CFArrayAppendValue(CFMutableArrayRef, CP), CFArraySortValues(CFMutableArrayRef, CFRange, cmpfn, void *); extern CP CFArrayGetValueAtIndex(CFArrayRef, CFIndex); extern CFIndex CFArrayGetFirstIndexOfValue(CFArrayRef, CFRange, CP), CFArrayBSearchValues(CFArrayRef, CFRange, CP, cmpfn, void *);
extern MSet CFSetCreateMutable(CFAllocatorRef, CFIndex, CP); extern void CFSetAddValue(MSet, CP); extern Boolean CFSetContainsValue(MSet, CP); extern int strcasecmp(const char *, const char *);
static int kept, eq; static const void *up(CFAllocatorRef a, const void *p) { kept++; return p; } static void down(CFAllocatorRef a, const void *p) { kept--; }
static Boolean ci(const void *a, const void *b) { eq++; return !strcasecmp(a, b); } static CFHashCode ch(const void *a) { return strlen(a); }
static CFComparisonResult less(const void *a, const void *b, void *c) { return a < b ? kCFCompareLessThan : a > b; }
/* a table of 5000 rows made of views: only those near what is seen get theirs, and the rest when they come */
@interface Tall : NSObject <NSTableViewDataSource, NSTableViewDelegate> { @public int made, heights; } @end
@implementation Tall
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return 5000; }
- (CGFloat)tableView:(NSTableView *)t heightOfRow:(NSInteger)r { heights++; return r % 2 ? 20 : 30; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)r { made++; NSTextField *f = [NSTextField labelWithString:[NSString stringWithFormat:@"%ld", (long)r]]; return f; }
@end
static void tall(NSWindow *w) {
    NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)]; NSTableView *t = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)]; [t addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"a"]];
    Tall *d = [Tall new]; t.dataSource = d; t.delegate = d; s.documentView = t; [w.contentView addSubview:s]; [t reloadData];
    CHECK(NSHeight(t.visibleRect) <= 200 && NSHeight(t.visibleRect) > 150); CHECK(d->made > 5 && d->made < 60 && d->heights < 60000);
    CHECK([t rowViewAtRow:4000 makeIfNecessary:NO] == nil); d->made = 0; [t scrollRowToVisible:4000]; CHECK(d->made > 5 && d->made < 60); NSTableRowView *v = [t rowViewAtRow:4000 makeIfNecessary:NO]; CHECK(v && NSEqualRects(v.frame, [t rectOfRow:4000]) && [t rowForView:v] == 4000);
    CHECK([[[t viewAtColumn:0 row:2000 makeIfNecessary:YES] stringValue] isEqual:@"2000"]); [t selectRowIndexes:[NSIndexSet indexSetWithIndex:4000] byExtendingSelection:NO]; CHECK(v.isSelected); __block int n = 0; [t enumerateAvailableRowViewsUsingBlock:^(NSTableRowView *q, NSInteger r) { n++; }]; CHECK(n > 10 && n < 130);
    [s removeFromSuperview];
}
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; Owner *o = [[Owner alloc] init]; NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    NSButtonCell *p = [[NSButtonCell alloc] init]; NSMatrix *m = [[NSMatrix alloc] initWithFrame:NSMakeRect(0, 0, 200, 60) mode:0 prototype:p numberOfRows:3 numberOfColumns:1]; [w.contentView addSubview:m]; m.target = o; m.action = @selector(pick:);
    for (int i = 0; i < 3; i++) { [[m cellAtRow:i column:0] setTag:10 + i]; [[m cellAtRow:i column:0] setTitle:[NSString stringWithFormat:@"option %d", i]]; }
    CHECK(m.selectedRow == 0 && m.subviews.count == 3); CHECK([m selectCellWithTag:12] && m.selectedRow == 2 && [[m cellAtRow:0 column:0] state] == 0 && [[m selectedCell] tag] == 12); [m setNeedsDisplay:YES]; NSButton *two = m.subviews[1]; CHECK([two.title isEqual:@"option 1"] && ((NSButton *)m.subviews[2]).state == 1);
    [two performClick:nil]; CHECK(o->hits == 1 && m.selectedRow == 1 && ((NSButton *)m.subviews[2]).state == 0); [m addRow]; CHECK(m.numberOfRows == 4 && m.subviews.count == 4 && m.selectedRow == 1); [m setCellSize:NSMakeSize(80, 20)]; [m sizeToCells]; CHECK(NSHeight(m.frame) == 83 && NSWidth(m.frame) == 80);

    /* a thousand items, ten to a row, and only those in sight made */
    NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)]; NSCollectionView *v = [[NSCollectionView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)]; s.documentView = v; [w.contentView addSubview:s];
    [v.collectionViewLayout setItemSize:NSMakeSize(30, 30)]; [v.collectionViewLayout setMinimumInteritemSpacing:10]; [v.collectionViewLayout setMinimumLineSpacing:10]; [v registerClass:[Item class] forItemWithIdentifier:@"x"]; v.dataSource = o; [v reloadData]; [v layout];
    CHECK(NSHeight(v.frame) == 100 * 40 - 10 && v.visibleItems.count > 70 && v.visibleItems.count < 200); CHECK(NSEqualRects([v itemAtIndex:13].view.frame, NSMakeRect(120, 40, 30, 30)) && [[v itemAtIndex:13].representedObject intValue] == 13);
    v.selectionIndexPaths = [NSSet setWithObject:[NSIndexPath indexPathForItem:13 inSection:0]]; CHECK([v itemAtIndex:13].isSelected && ![v itemAtIndex:12].isSelected);

    o->hits = 0; o.names = @[@"b"]; [o addObserver:o forKeyPath:@"names" options:0 context:NULL]; NSMutableArray *names = [o mutableArrayValueForKey:@"names"]; [names addObject:@"a"]; CHECK(o->hits == 1 && [o.names isEqual:(@[@"b", @"a"])]); [names sortUsingSelector:@selector(compare:)]; CHECK([o.names isEqual:(@[@"a", @"b"])]); [o removeObserver:o forKeyPath:@"names"];
    NSPredicate *q = [NSComparisonPredicate predicateWithLeftExpression:[NSExpression expressionForKeyPath:@"names.@count"] rightExpression:[NSExpression expressionForConstantValue:@2] modifier:0 type:4 options:0]; CHECK([q evaluateWithObject:o]); o.names = @[]; CHECK(![q evaluateWithObject:o]);
    CHECK([[NSComparisonPredicate predicateWithLeftExpression:[NSExpression expressionForConstantValue:@"Hello"] rightExpression:[NSExpression expressionForConstantValue:@"ELL"] modifier:0 type:99 options:1] evaluateWithObject:nil]);
    o->hits = 0; [[NSNotificationCenter defaultCenter] addObserver:o selector:@selector(note:) name:@"later" object:nil]; for (int i = 0; i < 3; i++) [[NSNotificationQueue defaultQueue] enqueueNotification:[NSNotification notificationWithName:@"later" object:nil] postingStyle:2]; CHECK(o->hits == 0);
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]]; CHECK(o->hits == 1);
    void *t = NSCreateMapTable(NSIntegerMapKeyCallBacks, NSIntegerMapValueCallBacks, 0); NSMapInsert(t, (void *)7, (void *)70); NSMapInsert(t, 0, (void *)5); NSMapInsert(t, (void *)7, (void *)71); CHECK(NSMapGet(t, (void *)7) == (void *)71 && NSMapGet(t, 0) == (void *)5 && NSCountMapTable(t) == 2); NSMapRemove(t, 0); CHECK(!NSMapGet(t, 0));
    NSNumberFormatter *f = [[NSNumberFormatter alloc] init]; f.numberStyle = 1; CHECK([[f stringFromNumber:@(-1234.5)] isEqual:@"-1,234.5"]); id fx = f; [fx setValue:@"(" forKey:@"negativePrefix"]; [fx setValue:@")" forKey:@"negativeSuffix"]; [fx setValue:@2 forKey:@"minimumFractionDigits"]; CHECK([[f stringFromNumber:@(-1234.5)] isEqual:@"(1,234.50)"]);
    f = fx = [[NSNumberFormatter alloc] init]; [fx setValue:@3 forKey:@"maximumSignificantDigits"]; CHECK([[f stringFromNumber:@123456] isEqual:@"123000"] && [[f stringFromNumber:@0.0012345] isEqual:@"0.00123"]);

    tall(w);
    /* types of files: what they conform to, and one that nothing declares */
    UTType *py = [UTType typeWithFilenameExtension:@"PY"], *txt = [UTType typeWithIdentifier:@"public.text"], *odd = [UTType typeWithFilenameExtension:@"zzy"]; CHECK([py.identifier isEqual:@"public.python-script"] && ((BOOL (*)(id, SEL, id))objc_msgSend)(py, sel_registerName("conformsToType:"), txt) && ![UTType typeWithIdentifier:@"no.such.type"]);
    CHECK([odd.preferredFilenameExtension isEqual:@"zzy"] && [odd.identifier hasPrefix:@"dyn."] && !((BOOL (*)(id, SEL, id))objc_msgSend)(odd, sel_registerName("conformsToType:"), txt)); CHECK([((id (*)(id, SEL, id, id))objc_msgSend)([NSWorkspace sharedWorkspace], sel_registerName("typeOfFile:error:"), @"/", nil) isEqual:@"public.folder"]);
    NSFont *mono = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:[[NSFont fontWithName:@"Menlo-Regular" size:13] fontDescriptor]]]; CHECK([((NSFontDescriptor *)mono).fontAttributes[NSFontNameAttribute] isEqual:@"Menlo-Regular"]);
    /* gradients, dashes, tiles */
    extern void *CGGradientCreateWithColors(CGColorSpaceRef, CFArrayRef, const CGFloat *); extern void CGContextDrawLinearGradient(CGContextRef, void *, CGPoint, CGPoint, uint32_t), CGContextDrawRadialGradient(CGContextRef, void *, CGPoint, CGFloat, CGPoint, CGFloat, uint32_t);
    static uint8_t px[100 * 100 * 4]; CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGContextRef g = CGBitmapContextCreate(px, 100, 100, 8, 400, cs, kCGImageAlphaPremultipliedLast);
#define AT(x, y) (px + (99 - (y)) * 400 + (x) * 4)
    void *ramp = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)@[(__bridge id)[NSColor blackColor].CGColor, (__bridge id)[NSColor whiteColor].CGColor], NULL); CGContextDrawLinearGradient(g, ramp, CGPointMake(20, 0), CGPointMake(80, 0), 1);
    CHECK(abs(AT(50, 50)[0] - 128) < 4 && AT(5, 10)[3] == 255 && AT(5, 10)[0] == 0 && AT(90, 10)[3] == 0); memset(px, 0, sizeof px); CGContextDrawRadialGradient(g, ramp, CGPointMake(50, 50), 0, CGPointMake(50, 50), 40, 0); CHECK(AT(50, 50)[0] < 10 && abs(AT(70, 50)[1] - 130) < 6 && abs(AT(50, 30)[1] - 126) < 8 && AT(95, 50)[3] == 0);
    memset(px, 0, sizeof px); CGFloat dash[] = {10, 5}; CGContextSetLineWidth(g, 4); CGContextSetLineDash(g, 0, dash, 2); CGContextMoveToPoint(g, 0, 50); CGContextAddLineToPoint(g, 100, 50); CGContextStrokePath(g); CHECK(AT(5, 50)[3] == 255 && AT(12, 50)[3] == 0 && AT(20, 50)[3] == 255 && AT(28, 50)[3] == 0);
    /* a layer's clock, and an app that has not finished starting */
    CALayer *clock = [CALayer layer], *inner = [CALayer layer]; [clock addSublayer:inner]; CHECK(clock.speed == 1 && [clock convertTime:9 fromLayer:nil] == 9); clock.speed = 2; clock.beginTime = 3; clock.timeOffset = 1; CHECK([inner convertTime:9 fromLayer:nil] == 13 && [inner convertTime:13 toLayer:nil] == 9);
    CHECK(![NSRunningApplication currentApplication].finishedLaunching); [NSApp finishLaunching]; CHECK([NSRunningApplication currentApplication].finishedLaunching);
    /* CoreFoundation collections of C pointers and numbers (OmniGraffle's bundles by mach header), with no calls or the caller's */
    CFMutableDictionaryRef raw = CFDictionaryCreateMutable(NULL, 0, NULL, NULL); for (long i = 0; i < 100; i++) CFDictionarySetValue(raw, (void *)(i << 32), (void *)i); const void *got = (void *)9;
    CHECK(CFDictionaryGetCount(raw) == 100 && CFDictionaryGetValue(raw, (void *)(1l << 32)) == (void *)1 && CFDictionaryGetValueIfPresent(raw, NULL, &got) && !got && !CFDictionaryContainsKey(raw, (void *)3));
    for (long i = 0; i < 100; i += 2) CFDictionaryRemoveValue(raw, (void *)(i << 32)); int ok = CFDictionaryGetCount(raw) == 50; for (long i = 0; i < 100; i++) ok &= CFDictionaryContainsKey(raw, (void *)(i << 32)) == (i & 1); CHECK(ok); CFDictionaryRef dup = CFDictionaryCreateCopy(NULL, raw); CFRelease(raw); CHECK(CFDictionaryGetValue(dup, (void *)(7l << 32)) == (void *)7); CFRelease(dup);
    keycalls kc = {0, up, down, NULL, ci, ch}; raw = CFDictionaryCreateMutable(NULL, 0, &kc, kCFTypeDictionaryValueCallBacks); CFDictionarySetValue(raw, "Name", @"a"); CFDictionarySetValue(raw, "NAME", @"b"); CHECK(kept == 1 && eq && CFDictionaryGetCount(raw) == 1 && [(__bridge id)CFDictionaryGetValue(raw, "name") isEqual:@"b"]); CFRelease(raw); CHECK(kept == 0);
    CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, NULL); for (long i = 5; i--;) CFArrayAppendValue(list, (void *)i); CFArraySortValues(list, CFRangeMake(0, 5), less, NULL); CHECK(CFArrayGetValueAtIndex(list, 0) == NULL && CFArrayGetValueAtIndex(list, 4) == (void *)4 && CFArrayGetFirstIndexOfValue(list, CFRangeMake(0, 5), (void *)3) == 3 && CFArrayBSearchValues(list, CFRangeMake(0, 5), (void *)2, less, NULL) == 2); CFRelease(list);
    MSet set = CFSetCreateMutable(NULL, 0, NULL); CFSetAddValue(set, (void *)3); CFSetAddValue(set, (void *)3); CFSetAddValue(set, NULL); CHECK(CFSetGetCount(set) == 2 && CFSetContainsValue(set, NULL) && !CFSetContainsValue(set, (void *)4)); CFRelease(set);
    /* a property list written by hand, and a standard set of characters that can be changed */
    const char *xml = "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict> <key>a</key><!-- > --><array><!-- #mark one --> <string>x<!-- y -->z</string><true></true><integer >7</integer><array /></array></dict></plist>";
    NSDictionary *byhand = [NSPropertyListSerialization propertyListWithData:[NSData dataWithBytes:xml length:strlen(xml)] options:0 format:NULL error:NULL]; CHECK([byhand isEqual:(@{@"a": @[@"xz", @YES, @7, @[]]})]);
    NSMutableCharacterSet *letters = (id)[NSMutableCharacterSet letterCharacterSet]; [letters addCharactersInString:@"-"]; CHECK([letters characterIsMember:'-'] && [letters characterIsMember:'q'] && ![letters characterIsMember:'4']);
    puts(bad ? "GRIDS FAIL" : "GRIDS OK"); return bad != 0;
} }
