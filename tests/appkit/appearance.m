/* The light and dark appearances: colors with two variants, the system's change (UI_TEST 13), a window and a view with their
 * own, what an app can ask. Prints "APPEARANCE OK"; with an argument, a window of controls stays open that many seconds. ARC. */
#import <Cocoa/Cocoa.h>
extern int64_t _scion_ui(uint64_t, uint64_t, uint64_t, uint64_t, uint64_t, uint64_t);
#define CHECK(x) do { if (!(x)) { printf("FAIL line %d: %s\n", __LINE__, #x); exit(1); } } while (0)
static int g_told, g_kvo;
@interface V : NSView @end
@implementation V - (void)viewDidChangeEffectiveAppearance { g_told++; } - (void)drawRect:(NSRect)r { [[NSColor textBackgroundColor] set]; NSRectFill(self.bounds); } @end
@interface App : NSObject <NSApplicationDelegate> @end
@implementation App { NSWindow *_w; V *_v; double _keep; }
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x { g_kvo++; }
static double white(NSColor *c) { return [c colorUsingColorSpace:NSColorSpace.sRGBColorSpace].redComponent; }
static double shown(NSView *v) {   /* what the view draws at its middle */
    NSBitmapImageRep *b = [v bitmapImageRepForCachingDisplayInRect:v.bounds]; [v cacheDisplayInRect:v.bounds toBitmapImageRep:b];
    return [b colorAtX:b.pixelsWide / 2 y:b.pixelsHigh / 2].redComponent;
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    _keep = [NSProcessInfo processInfo].arguments.count > 1 ? [[NSProcessInfo processInfo].arguments[1] doubleValue] : 0;
    _w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 420, 330) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    _w.title = @"Controls"; NSView *c = _w.contentView; CGFloat y = 290;
    void (^add)(NSView *, CGFloat, CGFloat, CGFloat, CGFloat) = ^(NSView *v, CGFloat x, CGFloat yy, CGFloat w, CGFloat h) { v.frame = NSMakeRect(x, yy, w, h); [c addSubview:v]; };
    add([NSTextField labelWithString:@"A label"], 20, y, 100, 20); NSTextField *s = [NSTextField labelWithString:@"secondary"]; s.textColor = NSColor.secondaryLabelColor; add(s, 130, y, 100, 20);
    NSButton *b = [NSButton buttonWithTitle:@"Cancel" target:nil action:NULL], *d = [NSButton buttonWithTitle:@"OK" target:nil action:NULL], *e = [NSButton buttonWithTitle:@"Off" target:nil action:NULL];
    d.keyEquivalent = @"\r"; e.enabled = NO; add(b, 20, y - 35, 90, 24); add(d, 120, y - 35, 90, 24); add(e, 220, y - 35, 90, 24);
    NSButton *k = [NSButton checkboxWithTitle:@"On" target:nil action:NULL], *k0 = [NSButton checkboxWithTitle:@"Off" target:nil action:NULL], *ra = [NSButton radioButtonWithTitle:@"Radio" target:nil action:NULL];
    k.state = 1; ra.state = 1; add(k, 20, y - 65, 80, 20); add(k0, 110, y - 65, 80, 20); add(ra, 200, y - 65, 80, 20);
    NSTextField *f = [NSTextField textFieldWithString:@"Some text"], *p = [NSTextField textFieldWithString:@""]; p.placeholderString = @"Placeholder"; add(f, 20, y - 100, 170, 24); add(p, 200, y - 100, 170, 24);
    NSPopUpButton *u = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO]; [u addItemWithTitle:@"A menu"]; add(u, 20, y - 135, 150, 24);
    NSSegmentedControl *g = [NSSegmentedControl segmentedControlWithLabels:@[@"One", @"Two", @"Three"] trackingMode:NSSegmentSwitchTrackingSelectOne target:nil action:NULL]; g.selectedSegment = 1; add(g, 200, y - 135, 180, 24);
    NSSlider *l = [NSSlider sliderWithValue:0.4 minValue:0 maxValue:1 target:nil action:NULL]; add(l, 20, y - 170, 170, 20);
    NSSwitch *w1 = [NSSwitch new], *w2 = [NSSwitch new]; w1.state = 1; add(w1, 210, y - 170, 40, 22); add(w2, 260, y - 170, 40, 22);
    NSProgressIndicator *i = [NSProgressIndicator new]; i.indeterminate = NO; i.doubleValue = 60; add(i, 20, y - 195, 170, 12);
    NSStepper *t = [NSStepper new]; add(t, 320, y - 172, 19, 27);
    NSBox *x = [NSBox new]; x.title = @"A box"; add(x, 20, 20, 170, 65);
    _v = [V new]; add(_v, 210, 20, 100, 60);
    [_w makeKeyAndOrderFront:nil];
    if (_keep) { [NSApp performSelector:@selector(terminate:) withObject:nil afterDelay:_keep]; return; }
    [NSApp addObserver:self forKeyPath:@"effectiveAppearance" options:0 context:NULL];
    CHECK(_scion_ui(25, 13, 1, 0, 0, 0) == 1); [self performSelector:@selector(dark) withObject:nil afterDelay:0.3];
}
- (void)dark {
    CHECK([[NSApp effectiveAppearance].name isEqual:NSAppearanceNameDarkAqua] && [[NSUserDefaults.standardUserDefaults stringForKey:@"AppleInterfaceStyle"] isEqual:@"Dark"]);
    CHECK(white(NSColor.labelColor) == 1 && white(NSColor.windowBackgroundColor) < 0.3 && shown(_v) < 0.2);
    g_told = g_kvo = 0; _scion_ui(25, 13, 0, 0, 0, 0); [self performSelector:@selector(light) withObject:nil afterDelay:0.3];
}
- (void)light {
    CHECK(g_told == 1 && g_kvo == 1);
    CHECK([[NSApp effectiveAppearance].name isEqual:NSAppearanceNameAqua] && ![NSUserDefaults.standardUserDefaults stringForKey:@"AppleInterfaceStyle"]);
    CHECK(white(NSColor.labelColor) == 0 && white(NSColor.windowBackgroundColor) > 0.9 && shown(_v) > 0.98);
    CHECK([NSColor.labelColor isEqual:NSColor.labelColor] && ![NSColor.labelColor isEqual:NSColor.textColor] && white([NSColor.labelColor colorWithAlphaComponent:0.5]) == 0);
    NSAppearance *da = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    NSColor *two = [NSColor colorWithName:nil dynamicProvider:^(NSAppearance *a) { return [a.name isEqual:NSAppearanceNameDarkAqua] ? NSColor.redColor : NSColor.blueColor; }], *faint = [two colorWithAlphaComponent:0.5];
    CHECK(white(two) == 0 && white(faint) == 0 && faint.alphaComponent == 0.5);
    __block double in = 0; [da performAsCurrentDrawingAppearance:^{ in = white(NSColor.labelColor) + white(two) + white(faint); }]; CHECK(in == 3);
    CGColorRef cg = NSColor.labelColor.CGColor; CHECK(CGColorGetComponents(cg)[0] == 0);
    _v.appearance = da; CHECK(shown(_v) < 0.2 && white(NSColor.labelColor) == 0);
    _v.appearance = nil; g_told = 0; _w.appearance = da; CHECK(g_told == 1 && shown(_v) < 0.2 && [_v.effectiveAppearance.name isEqual:da.name]);
    printf("APPEARANCE OK\n"); exit(0);
}
@end
int main(void) { @autoreleasepool { static App *d; d = [App new]; [NSApplication sharedApplication].delegate = d; [NSApp run]; } return 0; }
