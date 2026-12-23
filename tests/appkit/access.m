/* The window tests/access.py (Linux) and tests/uia.c (Windows) read as a screen reader does. Stays open the seconds it is told. ARC. */
#import <Cocoa/Cocoa.h>
@interface App : NSObject <NSApplicationDelegate, NSTableViewDataSource> @end
@implementation App { NSWindow *_w; NSTextField *_l; int _n; }
- (void)pressed:(id)s { _l.stringValue = [NSString stringWithFormat:@"pressed %d", ++_n]; }
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return 3; }
- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)c row:(NSInteger)r { return [NSString stringWithFormat:@"row %d", (int)r]; }
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    _w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 420, 330) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; _w.title = @"Controls";
    void (^add)(NSView *, CGFloat, CGFloat, CGFloat, CGFloat) = ^(NSView *v, CGFloat x, CGFloat y, CGFloat w, CGFloat h) { v.frame = NSMakeRect(x, y, w, h); [self->_w.contentView addSubview:v]; };
    _l = [NSTextField labelWithString:@"not pressed"]; add([NSTextField labelWithString:@"A label"], 20, 290, 100, 20); add(_l, 130, 290, 200, 20);
    add([NSButton buttonWithTitle:@"Press" target:self action:@selector(pressed:)], 20, 250, 90, 24); add([NSButton checkboxWithTitle:@"Check" target:nil action:NULL], 120, 250, 90, 24); add([NSButton radioButtonWithTitle:@"Radio" target:nil action:NULL], 220, 250, 90, 24);
    NSTextField *f = [NSTextField textFieldWithString:@""]; f.accessibilityLabel = @"Your name"; add(f, 20, 210, 170, 24);
    NSSecureTextField *s = [[NSSecureTextField alloc] initWithFrame:NSZeroRect]; s.stringValue = @"hush"; add(s, 200, 210, 170, 24);
    NSSlider *v = [NSSlider sliderWithValue:0.25 minValue:0 maxValue:1 target:nil action:NULL]; v.accessibilityLabel = @"Volume"; add(v, 20, 180, 170, 20);
    NSTableView *t = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)]; [t addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"a"]]; t.dataSource = self; t.accessibilityLabel = @"Things"; add(t, 20, 20, 200, 120); [t reloadData];
    [_w makeKeyAndOrderFront:nil];
    [NSApp performSelector:@selector(terminate:) withObject:nil afterDelay:[NSProcessInfo processInfo].arguments.count > 1 ? [[NSProcessInfo processInfo].arguments[1] doubleValue] : 30];
}
@end
int main(void) { @autoreleasepool { static App *d; d = [App new]; [NSApplication sharedApplication].delegate = d; [NSApp run]; } return 0; }
