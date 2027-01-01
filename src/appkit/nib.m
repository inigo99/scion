/* nib.m — compiled nibs (Xcode's NIBArchive files, decoded by Foundation's NSKeyedUnarchiver): NSNib, the NSBundle loading
 * methods and NSApplicationMain's main nib, and the -initWithCoder: side of the AppKit classes nibs contain. The nib is a
 * graph rooted in NSIBObjectData: placeholders (File's Owner, First Responder, the application), the objects, the outlet,
 * action and binding connections, and the windows to show. Keys and flag bits follow the public behavior of Interface
 * Builder files (and GNUstep's reading of them). */
#import "internal.h"
#import <objc/message.h>

@interface NSKeyedUnarchiver (MWNib) - (void)_mwSetNibOwner:(id)owner; - (void)_mwIsReally:(id)x; @end
@interface NSView (MWNib) - (void)_mwDecodeNib:(NSCoder *)c; @end

@implementation NSObject (NSNibAwaking) - (void)awakeFromNib {} - (void)prepareForInterfaceBuilder {} @end

/* ======================================================================= placeholders and nib-only classes */
@interface _MWFirstResponder : NSObject @end   /* First Responder: actions sent to it go up the responder chain */
@implementation _MWFirstResponder
+ (id)shared { static _MWFirstResponder *f; if (!f) f = [[self alloc] init]; return f; }
@end
static id real(id o) { return [o isKindOfClass:[_MWFirstResponder class]] ? nil : o; }

@interface NSCustomObject : NSObject @end
@implementation NSCustomObject
- (instancetype)initWithCoder:(NSCoder *)c {
    NSString *name = [c decodeObjectForKey:@"NSClassName"];
    [self release];
    if ([name isEqualToString:@"FirstResponder"]) return [[_MWFirstResponder shared] retain];
    Class cls = name ? NSClassFromString(name) : Nil;
    if ([name isEqualToString:@"NSApplication"] || (cls && [cls isSubclassOfClass:[NSApplication class]])) return (id)[[(cls ? cls : [NSApplication class]) sharedApplication] retain];
    if (!cls) { NSLog(@"Unknown class %@ in Interface Builder file, creating generic object instead.", name); cls = [NSObject class]; }
    if ([cls respondsToSelector:@selector(sharedFontManager)] && [name isEqualToString:@"NSFontManager"]) return [[cls performSelector:@selector(sharedFontManager)] retain];
    return [[cls alloc] init];
}
@end
/* a view of a custom class: made with initWithFrame: like Interface Builder does */
@interface NSCustomView : NSView @end
@implementation NSCustomView
- (instancetype)initWithCoder:(NSCoder *)c {
    NSString *name = [c decodeObjectForKey:@"NSClassName"];
    Class cls = name ? NSClassFromString(name) : Nil;
    if (!cls || ![cls isSubclassOfClass:[NSView class]]) { if (name) NSLog(@"Unknown view class %@ in Interface Builder file.", name); cls = [NSView class]; }
    [self release];
    NSView *v = [[cls alloc] initWithFrame:[c containsValueForKey:@"NSFrame"] ? [c decodeRectForKey:@"NSFrame"] : (NSRect){NSZeroPoint, [c decodeSizeForKey:@"NSFrameSize"]}];
    [(NSKeyedUnarchiver *)c _mwIsReally:v]; [v _mwDecodeNib:c];
    return (id)v;
}
@end
/* "Custom Class" set on a standard object: decoded as the original class's data, made as the custom class */
static id (^g_creator)(NSCoder *);   /* what makes the controller of the scene that is being read, in place of its initWithCoder: */
static BOOL g_creating;   /* what is made there is what the archive's own references mean, and it has to know before it goes on */
@interface NSClassSwapper : NSObject @end
@implementation NSClassSwapper
- (instancetype)initWithCoder:(NSCoder *)c {
    NSString *name = [c decodeObjectForKey:@"NSClassName"], *orig = [c decodeObjectForKey:@"NSOriginalClassName"];
    Class cls = name ? NSClassFromString(name) : Nil;
    if (!cls) { if (name) NSLog(@"Unknown class %@ in Interface Builder file.", name); cls = orig ? NSClassFromString(orig) : [NSObject class]; }
    [self release];
    if (g_creator && ([cls isSubclassOfClass:[NSViewController class]] || [cls isSubclassOfClass:[NSWindowController class]])) { id (^b)(NSCoder *) = g_creator, r; g_creator = nil; g_creating = YES; r = b(c); g_creating = NO; if (r) return [r retain]; }
    id o = [cls alloc]; [(NSKeyedUnarchiver *)c _mwIsReally:o];
    return [o respondsToSelector:@selector(initWithCoder:)] ? [o initWithCoder:c] : [o init];
}
@end
@interface IBClassReference : NSObject @end
@implementation IBClassReference - (instancetype)initWithCoder:(NSCoder *)c { return [self init]; } @end
@interface NSNibConnector : NSObject { @public id _src, _dst; NSString *_label; } - (void)establishConnection; @end
@implementation NSNibConnector
- (instancetype)initWithCoder:(NSCoder *)c {
    _src = [[c decodeObjectForKey:@"NSSource"] retain]; _dst = [[c decodeObjectForKey:@"NSDestination"] retain]; _label = [[c decodeObjectForKey:@"NSLabel"] copy];
    return self;
}
- (void)dealloc { [_src release]; [_dst release]; [_label release]; [super dealloc]; }
- (void)establishConnection {}
@end
@interface NSNibOutletConnector : NSNibConnector @end
@implementation NSNibOutletConnector
- (void)establishConnection {
    id src = real(_src), dst = real(_dst);
    if (!src || !_label) return;
    @try { [src setValue:dst forKey:_label]; }
    @catch (NSException *e) { NSLog(@"Failed to connect (%@) outlet from (%@) to (%@): missing setter or instance variable", _label, src, dst); }
}
@end
@interface NSNibControlConnector : NSNibConnector @end
@implementation NSNibControlConnector
- (void)establishConnection {
    id src = real(_src);
    if (!src || !_label) return;
    SEL a = NSSelectorFromString(_label);
    if ([src respondsToSelector:@selector(setAction:)]) ((void (*)(id, SEL, SEL))objc_msgSend)(src, @selector(setAction:), a);
    if ([src respondsToSelector:@selector(setTarget:)]) [src setTarget:real(_dst)];
}
@end
@interface NSNibBindingConnector : NSNibConnector { NSString *_binding, *_keyPath; NSDictionary *_options; } @end
@implementation NSNibBindingConnector
- (instancetype)initWithCoder:(NSCoder *)c {
    self = [super initWithCoder:c];
    _binding = [[c decodeObjectForKey:@"NSBinding"] copy]; _keyPath = [[c decodeObjectForKey:@"NSKeyPath"] copy]; _options = [[c decodeObjectForKey:@"NSOptions"] copy];
    return self;
}
- (void)dealloc { [_binding release]; [_keyPath release]; [_options release]; [super dealloc]; }
- (void)establishConnection {   /* a live binding (misc.m: KVO from the model to the view) */
    id src = real(_src), dst = real(_dst);
    if (!src || !dst || !_binding || !_keyPath) return;
    @try { [src bind:_binding toObject:dst withKeyPath:_keyPath options:_options]; } @catch (NSException *e) {}
}
@end
@interface NSIBHelpConnector : NSNibConnector @end
@implementation NSIBHelpConnector @end
@interface NSIBObjectData : NSObject { @public id _root; NSArray *_connections, *_objectsKeys, *_objectsValues; NSSet *_visible; } @end
@implementation NSIBObjectData
- (instancetype)initWithCoder:(NSCoder *)c {
    _root = [[c decodeObjectForKey:@"NSRoot"] retain];
    _objectsKeys = [[c decodeObjectForKey:@"NSObjectsKeys"] retain]; _objectsValues = [[c decodeObjectForKey:@"NSObjectsValues"] retain];
    _connections = [[c decodeObjectForKey:@"NSConnections"] retain];
    _visible = [[c decodeObjectForKey:@"NSVisibleWindows"] retain];
    return self;
}
- (void)dealloc { [_root release]; [_objectsKeys release]; [_objectsValues release]; [_connections release]; [_visible release]; [super dealloc]; }
@end
/* images and sounds named in the nib */
@interface NSCustomResource : NSObject @end
@implementation NSCustomResource
- (instancetype)initWithCoder:(NSCoder *)c {
    NSString *cls = [c decodeObjectForKey:@"NSClassName"], *name = [c decodeObjectForKey:@"NSResourceName"];
    [self release];
    if ([cls isEqualToString:@"NSImage"] && name) { NSImage *i = [NSImage imageNamed:name]; if (!i) i = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]; return (id)[i retain]; }
    return nil;
}
@end
@interface NSButtonImageSource : NSObject { @public NSString *_name; } @end
@implementation NSButtonImageSource
- (instancetype)initWithCoder:(NSCoder *)c { _name = [[c decodeObjectForKey:@"NSImageName"] copy]; return self; }
- (void)dealloc { [_name release]; [super dealloc]; }
@end

/* ======================================================================= values, fonts and colors */
@implementation NSValue (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    [self release];
    if ([c containsValueForKey:@"NS.sizeval"]) return [[NSValue valueWithSize:[c decodeSizeForKey:@"NS.sizeval"]] retain];
    if ([c containsValueForKey:@"NS.rectval"]) return [[NSValue valueWithRect:[c decodeRectForKey:@"NS.rectval"]] retain];
    if ([c containsValueForKey:@"NS.pointval"]) return [[NSValue valueWithPoint:[c decodePointForKey:@"NS.pointval"]] retain];
    if ([c containsValueForKey:@"NS.edgeval.top"]) return [[NSValue valueWithEdgeInsets:NSEdgeInsetsMake([c decodeDoubleForKey:@"NS.edgeval.top"], [c decodeDoubleForKey:@"NS.edgeval.left"], [c decodeDoubleForKey:@"NS.edgeval.bottom"], [c decodeDoubleForKey:@"NS.edgeval.right"])] retain];
    if ([c containsValueForKey:@"NS.rangeval.location"]) return [[NSValue valueWithRange:NSMakeRange((NSUInteger)[c decodeIntegerForKey:@"NS.rangeval.location"], (NSUInteger)[c decodeIntegerForKey:@"NS.rangeval.length"])] retain];
    return [[NSValue valueWithSize:NSZeroSize] retain];
}
@end
@implementation NSFont (MWNib)
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:self.fontName forKey:@"NSName"]; [c encodeDouble:self.pointSize forKey:@"NSSize"]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    NSString *name = [c decodeObjectForKey:@"NSName"]; double size = [c decodeDoubleForKey:@"NSSize"];
    [self release];
    NSFont *f = nil;
    if ([name hasPrefix:@".AppleSystemUIFont"] || [name hasPrefix:@".SF"]) f = [name rangeOfString:@"Bold"].location != NSNotFound ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
    if (!f && name) f = [NSFont fontWithName:name size:size];
    if (!f) f = [NSFont systemFontOfSize:size > 0 ? size : [NSFont systemFontSize]];
    return [f retain];
}
@end
@implementation NSFontDescriptor (MWNib) - (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:self.fontAttributes forKey:@"NSFontDescriptorAttributes"]; } + (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithCoder:(NSCoder *)c { NSDictionary *a = [c decodeObjectForKey:@"NSFontDescriptorAttributes"]; [self release]; return [([a isKindOfClass:[NSDictionary class]] ? [NSFontDescriptor fontDescriptorWithFontAttributes:a] : [[NSFont systemFontOfSize:0] fontDescriptor]) retain]; } @end
@implementation NSColorSpace (MWNib) - (instancetype)initWithCoder:(NSCoder *)c { [self release]; return [[NSColorSpace sRGBColorSpace] retain]; } @end
@implementation NSColor (MWNib)
- (void)encodeWithCoder:(NSCoder *)c {   /* as AppKit archives sRGB colors (NSColorSpace 2, "r g b a") */
    NSColor *k = [self colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: self;
    const char *s = [[NSString stringWithFormat:@"%g %g %g %g", k.redComponent, k.greenComponent, k.blueComponent, k.alphaComponent] UTF8String];
    [c encodeInt:2 forKey:@"NSColorSpace"];
    [c encodeBytes:(const uint8_t *)s length:strlen(s) + 1 forKey:@"NSRGB"];
}
static NSColor *named_color(NSString *name) { /* catalog colors: the NSColor class method of that name */
    if (!name) return nil;
    SEL s = NSSelectorFromString(name);
    if ([NSColor respondsToSelector:s]) { id c = [NSColor performSelector:s]; if ([c isKindOfClass:[NSColor class]]) return c; }
    return nil;
}
- (instancetype)initWithCoder:(NSCoder *)c {
    int space = [c decodeIntForKey:@"NSColorSpace"];
    [self release];
    NSColor *col = nil; NSUInteger n; const uint8_t *b;
    if (space == 6) { col = named_color([c decodeObjectForKey:@"NSColorName"]); if (!col) col = [c decodeObjectForKey:@"NSColor"]; }
    else if (space == 1 || space == 2) {
        double v[4] = {0, 0, 0, 1};
        if ((b = [c decodeBytesForKey:@"NSRGB" returnedLength:&n])) { NSString *s = [[[NSString alloc] initWithBytes:b length:n encoding:NSASCIIStringEncoding] autorelease]; NSArray *p = [s componentsSeparatedByString:@" "]; for (NSUInteger i = 0; i < 4 && i < [p count]; i++) v[i] = [p[i] doubleValue]; }
        col = [NSColor colorWithSRGBRed:v[0] green:v[1] blue:v[2] alpha:v[3]];
    } else if (space == 3 || space == 4) {
        double v[2] = {0, 1};
        if ((b = [c decodeBytesForKey:@"NSWhite" returnedLength:&n])) { NSString *s = [[[NSString alloc] initWithBytes:b length:n encoding:NSASCIIStringEncoding] autorelease]; NSArray *p = [s componentsSeparatedByString:@" "]; for (NSUInteger i = 0; i < 2 && i < [p count]; i++) v[i] = [p[i] doubleValue]; }
        col = [NSColor colorWithWhite:v[0] alpha:v[1]];
    } else if (space == 10) col = named_color([c decodeObjectForKey:@"NSColorName"]); /* asset catalog colors */
    if (!col) col = [NSColor blackColor];
    return [col retain];
}
@end

/* ======================================================================= menus */
@implementation NSMenu (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    self = [self initWithTitle:[c decodeObjectForKey:@"NSTitle"] ?: @""];
    for (NSMenuItem *i in [c decodeObjectForKey:@"NSMenuItems"]) if ([i isKindOfClass:[NSMenuItem class]]) [self addItem:i];
    NSString *name = [c decodeObjectForKey:@"NSName"];
    if ([name isEqualToString:@"_NSMainMenu"]) [NSApp setMainMenu:self];
    else if ([name isEqualToString:@"_NSWindowsMenu"]) [NSApp setWindowsMenu:self];
    else if ([name isEqualToString:@"_NSServicesMenu"]) [NSApp setServicesMenu:self];
    else if ([name isEqualToString:@"_NSHelpMenu"]) [NSApp setHelpMenu:self];
    return self;
}
@end
@implementation NSMenuItem (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if ([c decodeBoolForKey:@"NSIsSeparator"]) { [self release]; return [[NSMenuItem separatorItem] retain]; }
    NSString *act = [c decodeObjectForKey:@"NSAction"];
    self = [self initWithTitle:[c decodeObjectForKey:@"NSTitle"] ?: @"" action:act ? NSSelectorFromString(act) : NULL keyEquivalent:[c decodeObjectForKey:@"NSKeyEquiv"] ?: @""];
    self.keyEquivalentModifierMask = (NSEventModifierFlags)[c decodeIntegerForKey:@"NSKeyEquivModMask"];
    self.target = real([c decodeObjectForKey:@"NSTarget"]);
    self.tag = [c decodeIntegerForKey:@"NSTag"];
    self.state = [c decodeIntegerForKey:@"NSState"];
    if ([c decodeBoolForKey:@"NSIsDisabled"]) self.enabled = NO;
    if ([c decodeBoolForKey:@"NSIsHidden"]) self.hidden = YES;
    if ([c decodeBoolForKey:@"NSIsAlternate"]) self.alternate = YES;
    if ([c containsValueForKey:@"NSIndent"]) self.indentationLevel = [c decodeIntegerForKey:@"NSIndent"];
    NSMenu *sub = [c decodeObjectForKey:@"NSSubmenu"];
    if ([sub isKindOfClass:[NSMenu class]]) self.submenu = sub;
    NSImage *img = [c decodeObjectForKey:@"NSImage"]; if ([img isKindOfClass:[NSImage class]]) self.image = img;
    return self;
}
@end

/* ======================================================================= cells: what the controls copy from them */
@interface NSActionCell () { @public NSMutableDictionary *_nib; } @end
@implementation NSActionCell
- (void)dealloc { [_nib release]; [super dealloc]; }
- (id)_mwNib:(NSString *)k { return _nib[k]; }
@end
@implementation NSButtonCell
- (void)dealloc { [_alternateTitle release]; [_alternateImage release]; [_backgroundColor release]; [_attributedTitle release]; [_attributedAlternateTitle release]; [_sound release]; [super dealloc]; }
- (void)setButtonType:(NSButtonType)t { }
- (void)drawBezelWithFrame:(NSRect)f inView:(NSView *)v {
    if (self.isTransparent || !self.isBordered) return;
    mw_fill_round(NSInsetRect(f, 1, 1), 5, self.isHighlighted ? [NSColor colorWithWhite:0.5 alpha:0.45] : [NSColor colorWithWhite:0.5 alpha:0.25]);
}
- (void)drawImage:(NSImage *)i withFrame:(NSRect)f inView:(NSView *)v { mw_draw_image(i, f, nil, self.isEnabled ? 1 : 0.5); }
- (NSRect)drawTitle:(NSAttributedString *)t withFrame:(NSRect)f inView:(NSView *)v {
    mw_draw_text_in(t.string, f, self.font ?: [NSFont systemFontOfSize:13], self.isEnabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor], NSTextAlignmentCenter, NSLineBreakByTruncatingTail, NO, YES);
    return f;
}
- (void)drawWithFrame:(NSRect)f inView:(NSView *)v { [self drawBezelWithFrame:f inView:v]; [self drawInteriorWithFrame:f inView:v]; }
- (void)drawInteriorWithFrame:(NSRect)f inView:(NSView *)v {
    if (self.image) { NSSize is = self.image.size; [self drawImage:self.image withFrame:NSMakeRect(NSMidX(f) - is.width / 2, NSMidY(f) - is.height / 2, is.width, is.height) inView:v]; }
    else if ([self.title length]) [self drawTitle:self.attributedTitle ?: [[[NSAttributedString alloc] initWithString:self.title] autorelease] withFrame:f inView:v];
}
- (void)mouseEntered:(NSEvent *)e {} - (void)mouseExited:(NSEvent *)e {}
@end
@implementation NSTextFieldCell
- (void)dealloc { [_textColor release]; [_backgroundColor release]; [_placeholderString release]; [_placeholderAttributedString release]; [_allowedInputSourceLocales release]; [super dealloc]; }
- (void)setWantsNotificationForMarkedText:(BOOL)f {}
- (void)drawWithFrame:(NSRect)f inView:(NSView *)v {
    if (self.drawsBackground && self.backgroundColor) { [self.backgroundColor set]; NSRectFill(f); }
    [self drawInteriorWithFrame:f inView:v];
}
@end
static NSDictionary *cell_attrs(NSCell *c);
@implementation NSPopUpButtonCell
- (BOOL)trackMouse:(NSEvent *)e inRect:(NSRect)r ofView:(NSView *)v untilMouseUp:(BOOL)u { if (![v isKindOfClass:[NSPopUpButton class]]) return [super trackMouse:e inRect:r ofView:v untilMouseUp:u]; [(NSPopUpButton *)v _mwOpen]; return YES; }
- (NSInteger)indexOfItemWithRepresentedObject:(id)o { return [(id)self.menu indexOfItemWithRepresentedObject:o]; }
- (instancetype)initTextCell:(NSString *)s pullsDown:(BOOL)p { if ((self = [self initTextCell:s])) self.pullsDown = p; return self; }
/* a table's pop-up column: the items are in the cell, the value is the index of the chosen one */
- (NSMenu *)menu {
    if (![super menu]) { id m = cell_attrs(self)[@"NSMenu"]; super.menu = [m isKindOfClass:[NSMenu class]] ? m : [[[NSMenu alloc] init] autorelease]; }
    return [super menu];
}
- (NSArray *)itemArray { return self.menu.itemArray; }
- (NSInteger)numberOfItems { return self.menu.numberOfItems; }
- (NSMenuItem *)itemAtIndex:(NSInteger)i { return [self.menu itemAtIndex:i]; }
- (NSMenuItem *)itemWithTitle:(NSString *)t { return [self.menu itemWithTitle:t]; }
- (NSString *)itemTitleAtIndex:(NSInteger)i { return [self.menu itemAtIndex:i].title; }
- (NSInteger)indexOfItem:(NSMenuItem *)i { return [self.menu indexOfItem:i]; }
- (NSInteger)indexOfItemWithTitle:(NSString *)t { return [self.menu indexOfItemWithTitle:t]; }
- (NSInteger)indexOfItemWithTag:(NSInteger)t { return [self.menu indexOfItemWithTag:t]; }
- (NSMenuItem *)lastItem { return self.itemArray.lastObject; }
- (NSArray *)itemTitles { return [self.itemArray valueForKey:@"title"]; }
- (void)insertItemWithTitle:(NSString *)t atIndex:(NSInteger)i { [self.menu insertItemWithTitle:t action:NULL keyEquivalent:@"" atIndex:i]; }
- (void)removeItemAtIndex:(NSInteger)i { [self.menu removeItemAtIndex:i]; }
- (void)removeItemWithTitle:(NSString *)t { NSInteger i = [self indexOfItemWithTitle:t]; if (i >= 0) [self removeItemAtIndex:i]; }
- (BOOL)selectItemWithTag:(NSInteger)t { NSInteger i = [self indexOfItemWithTag:t]; if (i < 0) return NO; [self selectItemAtIndex:i]; return YES; }
- (NSString *)title { return self.titleOfSelectedItem ?: @""; }
- (NSAttributedString *)attributedTitle { return self.selectedItem.attributedTitle ?: [[[NSAttributedString alloc] initWithString:self.title attributes:@{NSFontAttributeName: self.font ?: [NSFont systemFontOfSize:13]}] autorelease]; }
- (NSInteger)indexOfSelectedItem { NSInteger i = [self.objectValue integerValue]; return i >= 0 && i < self.menu.numberOfItems ? i : -1; }
- (NSMenuItem *)selectedItem { NSInteger i = self.indexOfSelectedItem; return i < 0 ? nil : [self.menu itemAtIndex:i]; }
- (NSString *)titleOfSelectedItem { return self.selectedItem.title; }
- (void)selectItemAtIndex:(NSInteger)i { self.objectValue = @(i); }
- (void)selectItem:(NSMenuItem *)i { [self selectItemAtIndex:[self.menu indexOfItem:i]]; }
- (void)selectItemWithTitle:(NSString *)t { [self selectItemAtIndex:[self.menu indexOfItemWithTitle:t]]; }
- (void)addItemWithTitle:(NSString *)t { [self.menu addItemWithTitle:t action:NULL keyEquivalent:@""]; }
- (void)addItemsWithTitles:(NSArray *)t { for (NSString *s in t) [self addItemWithTitle:s]; }
- (void)removeAllItems { [self.menu removeAllItems]; }
@end
@implementation NSSearchFieldCell @end
@implementation NSSecureTextFieldCell @end
@implementation NSTableHeaderCell @end
@interface NSSegmentedCell (MWControl) - (void)setTrackingMode:(NSInteger)m; - (void)setWidth:(CGFloat)w forSegment:(NSInteger)i; @end
@implementation NSSegmentedCell   /* the control does the work */
- (void)setTrackingMode:(NSInteger)m { [(NSSegmentedControl *)self.controlView setTrackingMode:(NSSegmentSwitchTracking)m]; }
- (void)setWidth:(CGFloat)w forSegment:(NSInteger)i { [(NSSegmentedControl *)self.controlView setWidth:w forSegment:i]; }
@end
@implementation NSImageCell @end
@implementation NSSliderCell @end
@implementation NSComboBoxCell - (void)reloadData {} - (void)noteNumberOfItemsChanged {} @end   /* the control, or the table, does the work */
@interface NSLevelIndicatorCell : NSActionCell @end @implementation NSLevelIndicatorCell @end
@interface NSStepperCell : NSActionCell @end @implementation NSStepperCell @end
@interface NSDatePickerCell : NSActionCell @end @implementation NSDatePickerCell @end
@interface NSPathCell : NSActionCell @end @implementation NSPathCell @end
@interface NSTokenFieldCell : NSTextFieldCell @end @implementation NSTokenFieldCell @end
@interface NSFormCell : NSActionCell @end @implementation NSFormCell @end
@implementation NSCell (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    self = [self init];
    if (![self isKindOfClass:[NSActionCell class]]) return self;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"NSContents", @"NSSupport", @"NSTarget", @"NSTextColor", @"NSBackgroundColor", @"NSPlaceholderString", @"NSKeyEquivalent",
                          @"NSAlternateContents", @"NSNormalImage", @"NSAlternateImage", @"NSMenu", @"NSMenuItem", @"NSSegmentImages", @"NSFormatter"]) {
        id v = [c decodeObjectForKey:k]; if (v) d[k] = v;
    }
    NSString *act = [c decodeObjectForKey:@"NSAction"]; if (act) d[@"NSAction"] = act;
    for (NSString *k in @[@"NSCellFlags", @"NSCellFlags2", @"NSButtonFlags", @"NSButtonFlags2", @"NSBezelStyle", @"NSSelectedIndex", @"NSControlSize2", @"NSPreferredEdge", @"NSArrowPosition"])
        if ([c containsValueForKey:k]) d[k] = [NSNumber numberWithLongLong:[c decodeInt64ForKey:k]];
    for (NSString *k in @[@"NSDrawsBackground", @"NSPullDown", @"NSAltersState", @"NSUsesItemFromMenu"])
        if ([c containsValueForKey:k]) d[k] = [NSNumber numberWithBool:[c decodeBoolForKey:k]];
    for (NSString *k in @[@"NSMinValue", @"NSMaxValue", @"NSValue", @"NSIncrement", @"NSAltIncValue", @"NSNumberOfTickMarks", @"NSTickMarkPosition", @"NSSegmentStyle", @"NSSelectedSegment", @"NSTrackingMode", @"NSScale", @"NSAlign", @"NSStyle",
                          @"NSWarningValue", @"NSCriticalValue", @"NSIndicatorStyle", @"NSDatePickerElements", @"NSDatePickerType", @"NSDatePickerMode", @"NSMaximumRecents", @"NSTextBezelStyle"])
        if ([c containsValueForKey:k]) d[k] = [NSNumber numberWithDouble:[c decodeDoubleForKey:k]];
    for (NSString *k in @[@"NSAllowsTickMarkValuesOnly", @"NSVertical", @"NSAutorepeat", @"NSValueWraps", @"NSSendsWholeSearchString"]) if ([c containsValueForKey:k]) d[k] = [NSNumber numberWithBool:[c decodeBoolForKey:k]];
    for (NSString *k in @[@"NSContentTintColor", @"NSBezelTintColor"]) { id v = [c decodeObjectForKey:k]; if ([v isKindOfClass:[NSColor class]]) d[k] = v; }
    ((NSActionCell *)self)->_nib = [d retain];
    id contents = d[@"NSContents"];
    if ([contents isKindOfClass:[NSString class]]) self.stringValue = contents;
    if ([d[@"NSSupport"] isKindOfClass:[NSFont class]]) self.font = d[@"NSSupport"];
    if ([self isKindOfClass:[NSTextFieldCell class]] && [d[@"NSTextColor"] isKindOfClass:[NSColor class]]) ((NSTextFieldCell *)self).textColor = d[@"NSTextColor"];
    uint32_t cf = [d[@"NSCellFlags"] unsignedIntValue];
    if (cf & 0x20000000u) self.enabled = NO;
    if (cf & 0x80000000u) self.state = NSControlStateValueOn;
    if ([c containsValueForKey:@"NSTag"]) self.tag = [c decodeIntegerForKey:@"NSTag"];
    if (d[@"NSAction"]) self.action = NSSelectorFromString(d[@"NSAction"]);
    if ([contents isKindOfClass:[NSString class]] && [self isKindOfClass:[NSButtonCell class]]) self.title = contents;
    if ([c containsValueForKey:@"NSAlignment"] || d[@"NSCellFlags2"]) self.alignment = mw_alignment((([d[@"NSCellFlags2"] unsignedIntValue] >> 26) & 7));
    return self;
}
@end
NSDictionary *mw_cell_nib(id c) { return [c isKindOfClass:[NSActionCell class]] ? ((NSActionCell *)c)->_nib : nil; }   /* nibmore.m */
static NSDictionary *cell_attrs(NSCell *c) { return [c isKindOfClass:[NSActionCell class]] ? ((NSActionCell *)c)->_nib : nil; }
static NSImage *image_of(id v) {
    if ([v isKindOfClass:[NSImage class]]) return v;
    if ([v isKindOfClass:[NSButtonImageSource class]]) return [NSImage imageNamed:((NSButtonImageSource *)v)->_name];
    return nil;
}

/* ======================================================================= views */
NSView *mw_nib_init_view(NSView *self, NSCoder *c) {
    NSRect f = [c containsValueForKey:@"NSFrame"] ? [c decodeRectForKey:@"NSFrame"] : (NSRect){NSZeroPoint, [c decodeSizeForKey:@"NSFrameSize"]};
    /* a class of the app's that implements initWithCoder: is not asked for initWithFrame: too (in Swift it may not have one) */
    Class k = object_getClass(self);
    for (const char *im; class_getSuperclass(k) != [NSResponder class] && (im = class_getImageName(k)) && strncmp(im, "/System/", 8); ) k = class_getSuperclass(k);
    self = ((NSView *(*)(id, SEL, NSRect))class_getMethodImplementation(k, @selector(initWithFrame:)))(self, @selector(initWithFrame:), f);
    [self _mwDecodeNib:c];
    return self;
}
@implementation NSView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    uint32_t vf = (uint32_t)[c decodeInt64ForKey:@"NSvFlags"];
    self.autoresizingMask = vf & 0x3f;
    if (vf & 0x80000000u) self.hidden = YES;
    if ([c decodeBoolForKey:@"NSDoNotTranslateAutoresizingMask"]) self.translatesAutoresizingMaskIntoConstraints = NO;
    NSString *ident = [c decodeObjectForKey:@"NSReuseIdentifierKey"]; if (ident) self.identifier = ident;
    for (NSView *v in [c decodeObjectForKey:@"NSSubviews"]) if ([v isKindOfClass:[NSView class]] && v.superview != self) [self addSubview:v];
    if ([c containsValueForKey:@"NSViewAlphaValue"]) self.alphaValue = [c decodeDoubleForKey:@"NSViewAlphaValue"];
    NSArray *cons = [c decodeObjectForKey:@"NSViewConstraints"];
    for (id k in cons) if ([k isKindOfClass:[NSLayoutConstraint class]]) [self addConstraint:k];
    NSString *hug = [c decodeObjectForKey:@"NSHuggingPriority"];
    if ([hug isKindOfClass:[NSString class]]) { NSPoint p = NSPointFromString(hug); [self setContentHuggingPriority:p.x forOrientation:NSLayoutConstraintOrientationHorizontal]; [self setContentHuggingPriority:p.y forOrientation:NSLayoutConstraintOrientationVertical]; }
    NSString *anti = [c decodeObjectForKey:@"NSAntiCompressionPriority"];
    if ([anti isKindOfClass:[NSString class]]) { NSPoint p = NSPointFromString(anti); [self setContentCompressionResistancePriority:p.x forOrientation:NSLayoutConstraintOrientationHorizontal]; [self setContentCompressionResistancePriority:p.y forOrientation:NSLayoutConstraintOrientationVertical]; }
}
@end
@implementation NSControl (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSCell *cell = [c decodeObjectForKey:@"NSCell"]; NSDictionary *a = cell_attrs(cell);
    if ([cell isKindOfClass:[NSCell class]]) { self.cell = cell; cell.controlView = self; }
    /* the cell's flags have one meaning; the control's own key has the numbers of the Mac that compiled the nib (center and right trade places) */
    if (a[@"NSCellFlags2"]) self.alignment = mw_alignment(([a[@"NSCellFlags2"] unsignedIntValue] >> 26) & 7);
    else if ([c containsValueForKey:@"NSControlTextAlignment"]) self.alignment = mw_alignment([c decodeIntegerForKey:@"NSControlTextAlignment"]);
    if ([c containsValueForKey:@"NSControlLineBreakMode"]) self.lineBreakMode = (NSLineBreakMode)[c decodeIntegerForKey:@"NSControlLineBreakMode"];
    if ([c containsValueForKey:@"NSControlSize"]) self.controlSize = (NSControlSize)[c decodeIntegerForKey:@"NSControlSize"];
    if (!a) return;
    if ([a[@"NSSupport"] isKindOfClass:[NSFont class]]) self.font = a[@"NSSupport"];
    if (a[@"NSAction"]) self.action = NSSelectorFromString(a[@"NSAction"]);
    if (a[@"NSTarget"]) self.target = real(a[@"NSTarget"]);
    if ([a[@"NSContents"] isKindOfClass:[NSString class]] && ![self isKindOfClass:[NSButton class]]) self.stringValue = a[@"NSContents"];
    if (a[@"NSFormatter"] && [self respondsToSelector:@selector(setFormatter:)]) [(id)self setFormatter:a[@"NSFormatter"]];
    uint32_t cf = [a[@"NSCellFlags"] unsignedIntValue];
    if (cf & 0x20000000u) self.enabled = NO;   /* the "NSEnabled" key of the control is not it: the cell's flags say it */
}
@end
@implementation NSButton (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c { [super _mwDecodeNib:c]; [self _mwTakeCell:[c decodeObjectForKey:@"NSCell"]]; }
- (void)_mwTakeCell:(NSCell *)cell {   /* (a matrix's cells too: matrix.m) */
    NSDictionary *a = cell_attrs(cell); if (!a) return;
    id contents = a[@"NSContents"];
    if ([contents isKindOfClass:[NSString class]]) self.title = contents;
    else if ([contents isKindOfClass:[NSImage class]]) { self.title = @""; self.image = contents; }
    if ([a[@"NSAlternateContents"] isKindOfClass:[NSString class]]) self.alternateTitle = a[@"NSAlternateContents"];
    NSImage *img = image_of(a[@"NSNormalImage"]);
    /* a check box or radio button is known by its image; today's Interface Builder writes only the alternate one */
    NSString *src = nil;
    for (NSString *k in @[@"NSAlternateImage", @"NSNormalImage"]) if ([a[k] isKindOfClass:[NSButtonImageSource class]]) src = ((NSButtonImageSource *)a[k])->_name;
    if ([src isEqualToString:@"NSSwitch"]) [self setButtonType:NSButtonTypeSwitch];
    else if ([src isEqualToString:@"NSRadioButton"]) [self setButtonType:NSButtonTypeRadio];
    else if (img && ![self isKindOfClass:[NSPopUpButton class]]) self.image = img;
    if (a[@"NSBezelStyle"]) self.bezelStyle = (NSBezelStyle)[a[@"NSBezelStyle"] integerValue];
    if ([a[@"NSKeyEquivalent"] isKindOfClass:[NSString class]]) self.keyEquivalent = a[@"NSKeyEquivalent"];
    if (a[@"NSContentTintColor"]) self.contentTintColor = a[@"NSContentTintColor"];
    if (a[@"NSBezelTintColor"]) self.bezelColor = a[@"NSBezelTintColor"];
    uint32_t cf = [a[@"NSCellFlags"] unsignedIntValue], bf = [a[@"NSButtonFlags"] unsignedIntValue];
    if (cf & 0x80000000u) self.state = NSControlStateValueOn;
    self.bordered = (bf & 0x00800000u) != 0;
    /* where the image goes: over the text or alone, or beside it */
    BOOL both = (bf & 0x00080000u) != 0, horizontal = (bf & 0x00200000u) != 0, low = (bf & 0x00100000u) != 0;
    self.imagePosition = bf & 0x00400000u ? (both ? NSImageOverlaps : NSImageOnly) : !both ? NSNoImage : horizontal ? (low ? NSImageLeft : NSImageRight) : low ? NSImageBelow : NSImageAbove;
}
@end
@implementation NSPopUpButton (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSDictionary *a = cell_attrs([c decodeObjectForKey:@"NSCell"]); if (!a) return;
    if ([a[@"NSPullDown"] boolValue]) self.pullsDown = YES;
    if ([a[@"NSMenu"] isKindOfClass:[NSMenu class]]) self.menu = a[@"NSMenu"];
    if (a[@"NSSelectedIndex"] && !self.pullsDown) [self selectItemAtIndex:[a[@"NSSelectedIndex"] integerValue]];
}
@end
@implementation NSTextField (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSDictionary *a = cell_attrs([c decodeObjectForKey:@"NSCell"]); if (!a) return;
    uint32_t cf = [a[@"NSCellFlags"] unsignedIntValue];
    self.editable = (cf & 0x10000000u) != 0;
    self.selectable = (cf & 0x00200000u) != 0 || self.editable;
    self.bezeled = (cf & 0x00400000u) != 0;
    self.bordered = (cf & 0x00800000u) != 0;
    self.drawsBackground = [a[@"NSDrawsBackground"] boolValue];
    if (!(cf & 0x40) && !self.bezeled && !self.bordered) [self _mwSetWraps:YES];   /* bit 0x40 set = "does not wrap" */
    if ([a[@"NSTextColor"] isKindOfClass:[NSColor class]]) self.textColor = a[@"NSTextColor"];
    if ([a[@"NSBackgroundColor"] isKindOfClass:[NSColor class]]) self.backgroundColor = a[@"NSBackgroundColor"];
    if ([a[@"NSPlaceholderString"] isKindOfClass:[NSString class]]) self.placeholderString = a[@"NSPlaceholderString"];
    if ([c containsValueForKey:@"NSPreferredMaxLayoutWidth"]) self.preferredMaxLayoutWidth = [c decodeDoubleForKey:@"NSPreferredMaxLayoutWidth"];
}
@end
@implementation NSClipView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSView *doc = [c decodeObjectForKey:@"NSDocView"];
    if ([doc isKindOfClass:[NSView class]]) self.documentView = doc;
    if ([[c decodeObjectForKey:@"NSBGColor"] isKindOfClass:[NSColor class]]) self.backgroundColor = [c decodeObjectForKey:@"NSBGColor"];
}
@end
@implementation NSScrollView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    NSClipView *clip = [c decodeObjectForKey:@"NSContentView"];
    [super _mwDecodeNib:c];   /* subviews include the clip view and the scrollers */
    if ([clip isKindOfClass:[NSClipView class]]) { clip.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; self.contentView = clip; }   /* with its document, and the constraints between them */
    for (NSView *v in [[self.subviews copy] autorelease]) if (v != self.contentView) [v removeFromSuperview];   /* the scrollers and the header's place are made here */
    uint32_t sf = (uint32_t)[c decodeInt64ForKey:@"NSsFlags"];
    self.hasVerticalScroller = (sf & 0x10) != 0;
    self.hasHorizontalScroller = (sf & 0x20) != 0;
    self.autohidesScrollers = (sf & 0x200) != 0;
    self.borderType = (NSBorderType)(sf & 3);
    [self tile];
}
@end
@interface NSStackViewContainer : NSObject { NSArray *_views; NSMapTable *_gaps; } - (NSArray *)_mwViews; - (NSMapTable *)_mwGaps; @end
@implementation NSStackView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    self.orientation = (NSUserInterfaceLayoutOrientation)[c decodeIntegerForKey:@"NSStackViewOrientation"];
    if ([c containsValueForKey:@"NSStackViewAlignment"]) self.alignment = (NSLayoutAttribute)[c decodeIntegerForKey:@"NSStackViewAlignment"];
    if ([c containsValueForKey:@"NSStackViewSpacing"]) self.spacing = [c decodeDoubleForKey:@"NSStackViewSpacing"];
    self.edgeInsets = NSEdgeInsetsMake([c decodeDoubleForKey:@"NSStackViewEdgeInsets.top"], [c decodeDoubleForKey:@"NSStackViewEdgeInsets.left"],
                                       [c decodeDoubleForKey:@"NSStackViewEdgeInsets.bottom"], [c decodeDoubleForKey:@"NSStackViewEdgeInsets.right"]);
    if ([c containsValueForKey:@"NSStackViewdistribution"]) self.distribution = (NSStackViewDistribution)[c decodeIntegerForKey:@"NSStackViewdistribution"];
    if ([c containsValueForKey:@"NSStackViewDetachesHiddenViews"]) self.detachesHiddenViews = [c decodeBoolForKey:@"NSStackViewDetachesHiddenViews"];
    NSArray *axes = @[@"Horizontal", @"Vertical"];
    for (NSUInteger o = 0; o < 2; o++) {
        NSString *hug = [NSString stringWithFormat:@"NSStackView%@Hugging", axes[o]], *clip = [NSString stringWithFormat:@"NSStackView%@ClippingResistance", axes[o]];
        if ([c containsValueForKey:hug]) [self setHuggingPriority:[c decodeFloatForKey:hug] forOrientation:(NSLayoutConstraintOrientation)o];
        if ([c containsValueForKey:clip]) [self setClippingResistancePriority:[c decodeFloatForKey:clip] forOrientation:(NSLayoutConstraintOrientation)o];
    }
    /* the views live in NSStackViewContainer objects, one per gravity */
    NSArray *areas = @[@"NSStackViewBeginningContainer", @"NSStackViewMiddleContainer", @"NSStackViewEndContainer"];
    for (NSUInteger g = 0; g < 3; g++) {
        id cont = [c decodeObjectForKey:areas[g]];
        if (![cont isKindOfClass:[NSStackViewContainer class]]) continue;
        for (NSView *v in [cont _mwViews]) [self addView:v inGravity:(NSStackViewGravity)(g + 1)];
        NSMapTable *gaps = [cont _mwGaps];
        if ([gaps isKindOfClass:[NSMapTable class]]) for (NSView *v in gaps) [self setCustomSpacing:[[gaps objectForKey:v] doubleValue] afterView:v];
    }
}
@end
@implementation NSStackViewContainer
- (instancetype)initWithCoder:(NSCoder *)c { _views = [[c decodeObjectForKey:@"NSStackViewContainerNonDroppedViews"] ?: [c decodeObjectForKey:@"NSStackViewContainerViews"] retain]; _gaps = [[c decodeObjectForKey:@"NSStackViewContainerViewToCustomAfterSpaceMap"] retain]; return self; }
- (NSMapTable *)_mwGaps { return _gaps; }
- (void)dealloc { [_views release]; [_gaps release]; [super dealloc]; }
- (NSArray *)_mwViews { return _views ?: @[]; }
@end
@implementation NSSplitView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    self.vertical = [c decodeBoolForKey:@"NSIsVertical"] || ((uint32_t)[c decodeInt64ForKey:@"NSvFlags"] & 0x1000);
    NSInteger style = [c decodeIntegerForKey:@"NSDividerStyle"]; if (style) [(id)self setDividerStyle:style];
    NSString *name = [c decodeObjectForKey:@"NSAutosaveName"]; if ([name length]) [(id)self performSelector:@selector(setAutosaveName:) withObject:name afterDelay:0];
}
@end
@implementation NSBox (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSString *t = [[c decodeObjectForKey:@"NSTitleCell"] stringValue]; if (t) self.title = t;
    NSView *content = [c decodeObjectForKey:@"NSContentView"]; if ([content isKindOfClass:[NSView class]] && content != self) self.contentView = content;
    self.boxType = (NSBoxType)[c decodeIntegerForKey:@"NSBoxType"]; self.titlePosition = (NSTitlePosition)[c decodeIntegerForKey:@"NSTitlePosition"]; self.transparent = [c decodeBoolForKey:@"NSTransparent"];
    self.contentViewMargins = [c decodeSizeForKey:@"NSOffsets"];
    if ([c containsValueForKey:@"NSBorderWidth2"]) self.borderWidth = [c decodeDoubleForKey:@"NSBorderWidth2"];
    if ([c containsValueForKey:@"NSBorderType"] && ![c decodeIntegerForKey:@"NSBorderType"]) self.borderWidth = 0;
    if ([c containsValueForKey:@"NSCornerRadius2"]) self.cornerRadius = [c decodeDoubleForKey:@"NSCornerRadius2"];
    NSColor *k = [c decodeObjectForKey:@"NSFillColor2"]; if ([k isKindOfClass:[NSColor class]]) self.fillColor = k;
    k = [c decodeObjectForKey:@"NSBorderColor2"]; if ([k isKindOfClass:[NSColor class]]) self.borderColor = k;
}
@end
@implementation NSImageView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSDictionary *a = cell_attrs([c decodeObjectForKey:@"NSCell"]);
    NSImage *i = image_of(a[@"NSContents"]); if (i) self.image = i;
    if (a[@"NSScale"]) self.imageScaling = (NSImageScaling)[a[@"NSScale"] integerValue];
    if (a[@"NSAlign"]) self.imageAlignment = (NSImageAlignment)[a[@"NSAlign"] integerValue];
    if (a[@"NSContentTintColor"]) self.contentTintColor = a[@"NSContentTintColor"];
}
@end
@implementation NSProgressIndicator (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    if ([c containsValueForKey:@"NSMaxValue"]) self.maxValue = [c decodeDoubleForKey:@"NSMaxValue"];
    if ([c containsValueForKey:@"NSMinValue"]) self.minValue = [c decodeDoubleForKey:@"NSMinValue"];
    uint32_t pf = (uint32_t)[c decodeInt64ForKey:@"NSpiFlags"];
    self.indeterminate = (pf & 2) != 0;
    if (pf & 0x1000) self.style = NSProgressIndicatorStyleSpinning;
}
@end
@implementation NSLayoutConstraint (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    id first = [c decodeObjectForKey:@"NSFirstItem"], second = [c decodeObjectForKey:@"NSSecondItem"];
    NSLayoutAttribute fa = (NSLayoutAttribute)([c containsValueForKey:@"NSFirstAttributeV2"] ? [c decodeIntegerForKey:@"NSFirstAttributeV2"] : [c decodeIntegerForKey:@"NSFirstAttribute"]);
    NSLayoutAttribute sa = (NSLayoutAttribute)([c containsValueForKey:@"NSSecondAttributeV2"] ? [c decodeIntegerForKey:@"NSSecondAttributeV2"] : [c decodeIntegerForKey:@"NSSecondAttribute"]);
    double mult = [c containsValueForKey:@"NSMultiplier"] ? [c decodeDoubleForKey:@"NSMultiplier"] : 1;
    double k = [c containsValueForKey:@"NSConstantV2"] ? [c decodeDoubleForKey:@"NSConstantV2"] : [c decodeDoubleForKey:@"NSConstant"];
    if ([[c decodeObjectForKey:@"NSSymbolicConstant"] isEqual:@"NSSpace"]) k = fa == sa ? 20 : 8;   /* the standard space: to the superview's edge, between two views */
    [self release];
    if (!first) return nil;
    NSLayoutConstraint *lc = [NSLayoutConstraint constraintWithItem:first attribute:fa relatedBy:(NSLayoutRelation)[c decodeIntegerForKey:@"NSRelation"]
                                                             toItem:second attribute:second ? sa : NSLayoutAttributeNotAnAttribute multiplier:mult constant:k];
    if ([c containsValueForKey:@"NSPriority"]) lc.priority = (NSLayoutPriority)[c decodeDoubleForKey:@"NSPriority"];
    NSString *ident = [c decodeObjectForKey:@"NSLayoutIdentifier"]; if (ident) lc.identifier = ident;
    return [lc retain];
}
@end

/* ======================================================================= windows */
@interface NSWindowTemplate : NSObject @end
@implementation NSWindowTemplate
- (instancetype)initWithCoder:(NSCoder *)c {
    NSString *cn = [c decodeObjectForKey:@"NSWindowClass"];
    Class cls = cn ? NSClassFromString(cn) : Nil;
    if (!cls || ![cls isSubclassOfClass:[NSWindow class]]) cls = [NSWindow class];
    NSRect r = [c decodeRectForKey:@"NSWindowRect"];
    /* A missing style uses the standard frame. An explicit zero selects a borderless window. */
    NSWindowStyleMask style = [c containsValueForKey:@"NSWindowStyleMask"]
        ? (NSWindowStyleMask)[c decodeIntegerForKey:@"NSWindowStyleMask"]
        : NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
    /* The close and minimize buttons live in the title bar: old nibs may name them without NSWindowStyleMaskTitled, and
       their windows have one on a Mac (MacSwear's, 14). Resizable alone stays borderless. */
    if (style & (NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable)) style |= NSWindowStyleMaskTitled;
    [self release];
    NSWindow *w = [[cls alloc] initWithContentRect:r styleMask:style backing:NSBackingStoreBuffered defer:YES];
    NSString *t = [c decodeObjectForKey:@"NSWindowTitle"]; if (t) w.title = t;
    NSView *content = [c decodeObjectForKey:@"NSWindowView"]; if ([content isKindOfClass:[NSView class]]) w.contentView = content;
    if ([c containsValueForKey:@"NSWindowContentMinSize"]) w.contentMinSize = [c decodeSizeForKey:@"NSWindowContentMinSize"];
    if ([c containsValueForKey:@"NSMinSize"]) w.minSize = [c decodeSizeForKey:@"NSMinSize"];
    if ([c containsValueForKey:@"NSMaxSize"]) { NSSize m = [c decodeSizeForKey:@"NSMaxSize"]; if (m.width > 0 && m.height > 0) w.maxSize = m; }
    if ([c containsValueForKey:@"NSWindowContentMaxSize"]) { NSSize m = [c decodeSizeForKey:@"NSWindowContentMaxSize"]; if (m.width > 0 && m.height > 0) w.contentMaxSize = m; }
    w.titlebarAppearsTransparent = [c decodeBoolForKey:@"NSTitlebarAppearsTransparent"]; w.titleVisibility = (NSWindowTitleVisibility)[c decodeIntegerForKey:@"NSWindowTitleVisibility"];
    NSString *autosave = [c decodeObjectForKey:@"NSFrameAutosaveName"]; if ([autosave length]) [w setFrameAutosaveName:autosave];
    [w _mwBringOnScreen];
    uint32_t flags = (uint32_t)[c decodeInt64ForKey:@"NSWTFlags"];
    w.releasedWhenClosed = (flags & 0x20000000u) == 0; /* "release when closed" unless the template says otherwise */
    if ([c containsValueForKey:@"NSWindowCollectionBehavior"]) w.collectionBehavior = (NSWindowCollectionBehavior)[c decodeIntegerForKey:@"NSWindowCollectionBehavior"];
    return (id)w;
}
@end

/* ======================================================================= loading */
static NSString *mw_nib_path(NSString *name, NSBundle *b) {
    NSString *p = [name isAbsolutePath] ? ([[NSFileManager defaultManager] fileExistsAtPath:name] ? name : nil) : [b pathForResource:name ofType:@"nib"];
    if (p) {
        BOOL dir = NO; [[NSFileManager defaultManager] fileExistsAtPath:p isDirectory:&dir];
        if (dir) { /* a nib folder: keyedobjects.nib inside (and keyedobjects-101000.nib for newer systems) */
            for (NSString *f in @[@"keyedobjects-110000.nib", @"keyedobjects-101000.nib", @"keyedobjects.nib"]) {
                NSString *q = [p stringByAppendingPathComponent:f];
                if ([[NSFileManager defaultManager] fileExistsAtPath:q]) return q;
            }
            return nil;
        }
    }
    return p;
}
@implementation NSNib { NSData *_data; NSBundle *_bundle; }
- (instancetype)initWithNibData:(NSData *)d bundle:(NSBundle *)b { if (!d) { [self release]; return nil; } _data = [d retain]; _bundle = [b ?: [NSBundle mainBundle] retain]; return self; }
- (instancetype)initWithNibNamed:(NSString *)n bundle:(NSBundle *)b {
    NSString *p = mw_nib_path(n, b ?: [NSBundle mainBundle]);
    return [self initWithNibData:p ? [NSData dataWithContentsOfFile:p] : nil bundle:b];
}
- (instancetype)initWithCoder:(NSCoder *)c { return [self initWithNibData:[c decodeObjectForKey:@"NSNibFileData"] bundle:nil]; }   /* inside another nib: a table's cell view */
- (instancetype)initWithContentsOfURL:(NSURL *)u { return [self initWithNibData:[NSData dataWithContentsOfURL:u] bundle:nil]; }
- (void)dealloc { [_data release]; [_bundle release]; [super dealloc]; }
- (BOOL)instantiateWithOwner:(id)owner topLevelObjects:(NSArray **)top {
    NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:_data error:0]; [u setRequiresSecureCoding:NO];
    if (!u) return NO;
    [u _mwSetNibOwner:owner ? owner : [NSApp self]];
    NSIBObjectData *od = [u decodeObjectForKey:@"IB.objectdata"];
    if (![od isKindOfClass:[NSIBObjectData class]]) { [u release]; return NO; }
    /* top level: objects whose parent is the File's Owner, placeholders excluded */
    NSMutableArray *topObjs = [NSMutableArray array];
    for (NSUInteger i = 0; i < [od->_objectsKeys count] && i < [od->_objectsValues count]; i++) {
        id o = od->_objectsKeys[i], parent = od->_objectsValues[i];
        if (parent == od->_root && o != od->_root && o != [NSApp self] && ![o isKindOfClass:[_MWFirstResponder class]] && o != [NSNull null]) [topObjs addObject:o];
    }
    for (NSNibConnector *conn in od->_connections) if ([conn isKindOfClass:[NSNibConnector class]]) [conn establishConnection];
    /* awakeFromNib: every object of the nib, then the owner */
    NSMutableSet *seen = [NSMutableSet set];
    for (id o in od->_objectsKeys) {
        if (o == [NSNull null] || o == od->_root || [o isKindOfClass:[_MWFirstResponder class]] || [seen containsObject:[NSValue valueWithPointer:o]]) continue;
        [seen addObject:[NSValue valueWithPointer:o]];
        if (o != owner && [o isKindOfClass:[NSViewController class]]) [(NSViewController *)o _mwViewCame];   /* one whose view is in the same nib */
        if ([o respondsToSelector:@selector(awakeFromNib)]) [o awakeFromNib];
    }
    if (owner && [owner respondsToSelector:@selector(awakeFromNib)] && owner != [NSApp self]) [owner awakeFromNib];
    /* the top level objects belong to whoever asked: retained once more (MRC rules of NSNib) */
    for (id o in topObjs) [o retain];
    if (top) *top = topObjs;
    for (NSWindow *w in od->_visible) if ([w isKindOfClass:[NSWindow class]]) [w makeKeyAndOrderFront:nil];
    [u release];
    return YES;
}
- (BOOL)instantiateNibWithOwner:(id)owner topLevelObjects:(NSArray **)top { return [self instantiateWithOwner:owner topLevelObjects:top]; }
@end
@implementation NSBundle (NSNibLoading)
- (BOOL)loadNibNamed:(NSNibName)n owner:(id)owner topLevelObjects:(NSArray **)top {
    NSNib *nib = [[[NSNib alloc] initWithNibNamed:n bundle:self] autorelease];
    if (!nib) { NSLog(@"Could not load the nib '%@' in bundle %@", n, self); return NO; }
    return [nib instantiateWithOwner:owner topLevelObjects:top];
}
+ (BOOL)loadNibNamed:(NSString *)n owner:(id)owner { return [[NSBundle mainBundle] loadNibNamed:n owner:owner topLevelObjects:NULL]; }
- (BOOL)loadNibFile:(NSString *)f externalNameTable:(NSDictionary *)t withZone:(NSZone *)z {
    id owner = t[@"NSOwner"];
    NSNib *nib = [[[NSNib alloc] initWithNibData:[NSData dataWithContentsOfFile:f] bundle:self] autorelease];
    NSArray *top = nil;
    BOOL ok = [nib instantiateWithOwner:owner topLevelObjects:&top];
    if ([t[@"NSTopLevelObjects"] isKindOfClass:[NSMutableArray class]]) [t[@"NSTopLevelObjects"] addObjectsFromArray:top];
    return ok;
}
@end

/* ======================================================================= storyboards: a folder with a nib for each scene, whose owner
 * is told its controller. The segues between them are in segues.m */
@interface NSStoryboard () { @public NSString *_dir; NSBundle *_bundle; } @end
static NSMutableArray *g_made;   /* the controllers of the scene being read: finished once its outlets are set */
static NSStoryboard *g_scene; static NSDictionary *g_outside;   /* the storyboard whose scene is being read; what a scene's view refers to outside itself */
@interface _MWSceneOwner : NSObject { @public id controller; } @end
@implementation _MWSceneOwner - (void)setValue:(id)v forKey:(NSString *)k { if ([k isEqualToString:@"sceneController"]) controller = v; } @end
@interface NSObject (MWScene) - (void)_mwSceneMade; @end
void mw_take_segues(id controller, NSCoder *c);   /* segues.m */
@interface NSNibExternalObjectPlaceholder : NSObject @end
@implementation NSNibExternalObjectPlaceholder - (instancetype)initWithCoder:(NSCoder *)c { [self release]; NSString *i = [c decodeObjectForKey:@"NSExternalObjectPlaceholderIdentifier"]; id o = [i isEqual:@"NSStoryboardPlaceholder"] ? g_scene : i ? g_outside[i] : nil; return [o ?: (id)[_MWFirstResponder shared] retain]; } @end   /* (nothing: as an unset outlet) */
@interface NSIBUserDefinedRuntimeAttributesConnector : NSNibConnector { id _object; NSArray *_paths, *_values; } @end
@implementation NSIBUserDefinedRuntimeAttributesConnector   /* "User Defined Runtime Attributes": key paths and their values */
- (instancetype)initWithCoder:(NSCoder *)c { _object = [[c decodeObjectForKey:@"NSObject"] retain]; _paths = [[c decodeObjectForKey:@"NSKeyPaths"] retain]; _values = [[c decodeObjectForKey:@"NSValues"] retain]; return self; } - (void)dealloc { [_object release]; [_paths release]; [_values release]; [super dealloc]; }
- (void)establishConnection { for (NSUInteger i = 0; i < _paths.count && i < _values.count; i++) @try { [real(_object) setValue:_values[i] == [NSNull null] ? nil : real(_values[i]) forKeyPath:_paths[i]]; } @catch (NSException *e) { NSLog(@"Failed to set (%@) user defined inspected property on (%@): %@", _paths[i], [real(_object) class], e.reason); } }
@end
@implementation NSViewController (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if (g_creating) { g_creating = NO; [(NSKeyedUnarchiver *)c _mwIsReally:self]; }
    NSString *n = [c decodeObjectForKey:@"NSNibName"], *b = [c decodeObjectForKey:@"NSNibBundleIdentifier"]; if (g_scene && [n length]) n = [g_scene->_dir stringByAppendingPathComponent:[n stringByAppendingPathExtension:@"nib"]];
    self = [self initWithNibName:n bundle:g_scene ? g_scene->_bundle : [b length] ? [NSBundle bundleWithIdentifier:b] : nil]; NSString *t = [c decodeObjectForKey:@"NSTitle"]; if ([t isKindOfClass:[NSString class]]) self.title = t; if (g_scene) objc_setAssociatedObject(self, "mw_storyboard", g_scene, OBJC_ASSOCIATION_RETAIN);
    id out = [c decodeObjectForKey:@"NSExternalObjectsTableForViewLoading"]; if ([out isKindOfClass:[NSDictionary class]] && [out count]) objc_setAssociatedObject(self, "mw_outside", out, OBJC_ASSOCIATION_RETAIN);
    mw_take_segues(self, c); [g_made addObject:self];
    return self;
}
- (BOOL)_mwLoad:(NSString *)n from:(NSBundle *)b { NSDictionary *was = g_outside; g_outside = objc_getAssociatedObject(self, "mw_outside"); BOOL ok = [b loadNibNamed:n owner:self topLevelObjects:NULL]; g_outside = was; return ok; }
- (NSStoryboard *)storyboard { return objc_getAssociatedObject(self, "mw_storyboard"); } - (void)setStoryboard:(NSStoryboard *)s { objc_setAssociatedObject(self, "mw_storyboard", s, OBJC_ASSOCIATION_RETAIN); }
@end
@implementation NSWindowController (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    id w = [c decodeObjectForKey:@"IBWindowTemplate"], v = [c decodeObjectForKey:@"IBWindowTemplateContentViewController"]; self = ((id (*)(id, SEL, id))class_getMethodImplementation([NSWindowController class], @selector(initWithWindow:)))(self, @selector(initWithWindow:), [w isKindOfClass:[NSWindow class]] ? w : nil) /* not the subclass's: one in Swift that has none of its own stops the app */; if (g_scene) objc_setAssociatedObject(self, "mw_storyboard", g_scene, OBJC_ASSOCIATION_RETAIN);
    mw_take_segues(self, c); [g_made addObject:self];
    if ([v isKindOfClass:[NSViewController class]]) { if (g_made) objc_setAssociatedObject(self, "mw_content", v, OBJC_ASSOCIATION_RETAIN); else self.contentViewController = v; }
    return self;
}
- (void)_mwSceneMade {   /* its content is loaded after the outlets of its scene are set, as they are what viewDidLoad looks at */
    id v = objc_getAssociatedObject(self, "mw_content");
    if (v) { self.contentViewController = v; objc_setAssociatedObject(self, "mw_content", nil, OBJC_ASSOCIATION_RETAIN); }
    if (self.isWindowLoaded) [self windowDidLoad];
}
- (NSStoryboard *)storyboard { return objc_getAssociatedObject(self, "mw_storyboard"); } - (void)setStoryboard:(NSStoryboard *)s { objc_setAssociatedObject(self, "mw_storyboard", s, OBJC_ASSOCIATION_RETAIN); }
@end
@interface IBNSWindowController : NSWindowController @end @implementation IBNSWindowController @end   /* (the name that the compiler writes) */
@implementation NSStoryboard
+ (instancetype)storyboardWithName:(NSString *)n bundle:(NSBundle *)b { b = b ?: [NSBundle mainBundle]; NSString *d = [b pathForResource:n ofType:@"storyboardc"]; if (!d) [NSException raise:NSInvalidArgumentException format:@"Could not find a storyboard named '%@' in bundle %@", n, b]; NSStoryboard *s = [[[self alloc] init] autorelease]; s->_dir = [d copy]; s->_bundle = [b retain]; return s; }
+ (instancetype)mainStoryboard { NSString *n = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSMainStoryboardFile"]; return [n length] ? [self storyboardWithName:n bundle:nil] : nil; }
- (void)dealloc { [_dir release]; [_bundle release]; [super dealloc]; }
- (NSDictionary *)_info { return [NSDictionary dictionaryWithContentsOfFile:[_dir stringByAppendingPathComponent:@"Info.plist"]]; }
- (id)instantiateInitialController { NSString *i = [self _info][@"NSStoryboardDesignatedEntryPointIdentifier"]; return i ? [self instantiateControllerWithIdentifier:i] : nil; }
- (id)instantiateInitialControllerWithCreator:(id)b { g_creator = b; id c = [self instantiateInitialController]; g_creator = nil; return c; } - (id)instantiateControllerWithIdentifier:(NSString *)i creator:(id)b { g_creator = b; id c = [self instantiateControllerWithIdentifier:i]; g_creator = nil; return c; }
- (id)instantiateControllerWithIdentifier:(NSString *)i {
    NSString *n = [self _info][@"NSViewControllerIdentifiersToNibNames"][i], *p = n ? mw_nib_path([_dir stringByAppendingPathComponent:[n stringByAppendingPathExtension:@"nib"]], nil) : nil; if (!p) [NSException raise:NSInvalidArgumentException format:@"Storyboard (%@) doesn't contain a controller with identifier '%@'", self, i];
    _MWSceneOwner *o = [[[_MWSceneOwner alloc] init] autorelease]; NSNib *nib = [[[NSNib alloc] initWithNibData:[NSData dataWithContentsOfFile:p] bundle:_bundle] autorelease]; NSStoryboard *was = g_scene; NSMutableArray *made = g_made; g_scene = self; g_made = [NSMutableArray array]; NSArray *top = nil;
    [nib instantiateWithOwner:o topLevelObjects:&top];
    NSArray *mine = g_made; g_scene = was; g_made = made;
    for (int windows = 0; windows < 2; windows++) for (id x in mine) if ([x isKindOfClass:[NSWindowController class]] == windows && [x respondsToSelector:@selector(_mwSceneMade)]) [x _mwSceneMade];
    return [[o->controller retain] autorelease];
}
@end

/* the main nib named in Info.plist, with the application as File's Owner */
void mw_load_main_nib(void) {
    NSString *main = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSMainNibFile"];
    NSString *sb = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSMainStoryboardFile"];
    if (![main length] && [sb length]) {
        /* a main storyboard: its compiled folder names the main menu's nib (which holds the app delegate) */
        NSString *d = [[NSBundle mainBundle] pathForResource:sb ofType:@"storyboardc"];
        NSString *menu = d ? [NSDictionary dictionaryWithContentsOfFile:[d stringByAppendingPathComponent:@"Info.plist"]][@"NSStoryboardMainMenu"] : nil;
        if ([menu isKindOfClass:[NSString class]]) main = [d stringByAppendingPathComponent:[menu stringByAppendingPathExtension:@"nib"]];
    }
    if (![main length]) return;
    g_scene = [sb length] && ![[[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSMainNibFile"] length] ? [[NSStoryboard mainStoryboard] retain] : nil;   /* its menu's segues ask for it */
    if (![[NSBundle mainBundle] loadNibNamed:main owner:NSApp topLevelObjects:NULL]) NSLog(@"Unable to load nib file: %@, exiting", main);
    g_scene = nil;
    if (![[[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSMainNibFile"] length] && [sb length]) {   /* and its first window, if it has one */
        id c = [[NSStoryboard mainStoryboard] instantiateInitialController]; if (!c) return;
        NSWindowController *w = [c isKindOfClass:[NSWindowController class]] ? [c retain] : [[NSWindowController alloc] initWithWindow:[NSWindow windowWithContentViewController:c]]; [w showWindow:nil];
    }
}
