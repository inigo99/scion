/* Regression test for rapid NSWindow create/show/hide/close teardown on the native Linux UI thread
 * (SDL2/X11). Default cycles stay fast for regular CI; set SCION_TEST_STRESS=1 for expanded stress. */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fails = 0;
#define CHECK(cond) do { if (!(cond)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #cond); fails++; } } while (0)

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        const char *stressEnv = getenv("SCION_TEST_STRESS");
        int stress = (stressEnv && stressEnv[0] && strcmp(stressEnv, "0") != 0) ? 1 : 0;
        int showHideCycles = stress ? 50 : 10;
        int ephemeralCount = stress ? 30 : 8;

        /* 1. Repeated show/raise/hide cycles on one window */
        NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(20, 20, 240, 140)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
              backing:NSBackingStoreBuffered defer:NO];
        win.releasedWhenClosed = NO;
        win.title = @"Teardown Cycle";
        for (int i = 0; i < showHideCycles; i++) {
            [win makeKeyAndOrderFront:nil];
            CHECK(win.isVisible == YES);
            [win orderOut:nil];
            CHECK(win.isVisible == NO);
        }
        [win close];

        /* 2. Rapid create -> show/raise -> hide -> close teardown */
        for (int i = 0; i < ephemeralCount; i++) {
            @autoreleasepool {
                NSWindow *ephemeral = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 120, 80)
                    styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                      backing:NSBackingStoreBuffered defer:NO];
                [ephemeral makeKeyAndOrderFront:nil];
                CHECK(ephemeral.isVisible == YES);
                [ephemeral orderOut:nil];
                CHECK(ephemeral.isVisible == NO);
                [ephemeral close];
            }
        }

        printf(fails ? "WINDOW TEARDOWN FAIL\n" : "WINDOW TEARDOWN OK\n");
    }
    return fails;
}
