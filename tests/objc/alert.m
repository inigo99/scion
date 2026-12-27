/* alert.m: an NSAlert shows the buttons of the app, by their names, with its accessory view: each answers with its own code, Esc and the X are
   Cancel -> ALERT OK. With an argument it waits for a click */
#import <AppKit/AppKit.h>
static int bad;
#define CHECK(c) do { if (!(c)) { bad++; printf("line %d: %s\n", __LINE__, #c); } } while (0)
static NSAlert *make(void) {
    NSAlert *a = [NSAlert new]; a.messageText = @"Do you want to save the changes made to the document “Untitled”?"; a.informativeText = @"Your changes will be lost if you don’t save them.";
    [a addButtonWithTitle:@"Save"]; [a addButtonWithTitle:@"Cancel"]; [a addButtonWithTitle:@"Don’t Save"]; return a;
}
static NSModalResponse run(NSAlert *a, void (^b)(void)) {
    [[NSRunLoop mainRunLoop] addTimer:[NSTimer timerWithTimeInterval:0.3 repeats:NO block:^(NSTimer *t) { CHECK(NSApp.modalWindow == a.window && a.window.visible); b(); }] forMode:NSModalPanelRunLoopMode];
    return [a runModal];
}
static void key(NSAlert *a, NSString *c, NSEventModifierFlags f) {
    [NSApp postEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:f timestamp:0 windowNumber:a.window.windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:0] atStart:NO];
}
int main(int argc, char **argv) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp finishLaunching];
    NSAlert *a = make(); NSTextField *t = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 240, 24)]; a.accessoryView = t; a.showsSuppressionButton = YES;
    if (argc > 1) { printf("answer %ld\n", (long)[a runModal] - NSAlertFirstButtonReturn); return 0; }
    for (NSUInteger i = 0; i < 3; i++) CHECK(run(a, ^{ [a.buttons[i] performClick:nil]; }) == NSAlertFirstButtonReturn + (NSInteger)i);
    CHECK(!a.window.visible); CHECK([a.buttons[2].title isEqualToString:@"Don’t Save"]); CHECK(t.window == a.window);
    for (NSButton *b in a.buttons) for (NSButton *o in a.buttons) CHECK(b == o || !NSIntersectsRect(b.frame, o.frame));
    CHECK(NSContainsRect(a.window.contentView.bounds, a.buttons[2].frame)); CHECK(a.suppressionButton.state == NSControlStateValueOff);
    a = make();
    CHECK(run(a, ^{ key(a, @"\r", 0); }) == NSAlertFirstButtonReturn);
    CHECK(run(a, ^{ key(a, @"\033", 0); }) == NSAlertSecondButtonReturn);
    CHECK(run(a, ^{ [a.window performClose:nil]; }) == NSAlertSecondButtonReturn);
    a.accessoryView = t; CHECK(run(a, ^{ key(a, @"\r", 0); }) == NSAlertFirstButtonReturn); CHECK(run(a, ^{ key(a, @"\033", 0); }) == NSAlertSecondButtonReturn);   /* from its field */
    a = [NSAlert new]; a.messageText = @"Only a message"; CHECK(run(a, ^{ [a.window performClose:nil]; }) == NSAlertFirstButtonReturn);
    puts(bad ? "ALERT FAIL" : "ALERT OK");
} return bad != 0; }
