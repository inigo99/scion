/* Prints what the keyboard types into a text field: tests/keyboard.sh presses real keys, of a Spanish layout. */
#import <Cocoa/Cocoa.h>
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        NSTextField *f = [NSTextField textFieldWithString:@""];
        f.frame = NSMakeRect(20, 40, 360, 24);
        [w.contentView addSubview:f];
        [w makeKeyAndOrderFront:nil];
        [w makeFirstResponder:f];
        printf("READY\n"); fflush(stdout);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((argc > 1 ? atof(argv[1]) : 6) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            printf("TYPED \"%s\"\n", f.stringValue.UTF8String); fflush(stdout); exit(0);
        });
        [NSApp run];
    }
}
