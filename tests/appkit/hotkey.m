/* A global hot key (RegisterEventHotKey) and the clipboard's count of other programs' copies. tests/hotkey.sh presses the keys. */
#import <AppKit/AppKit.h>
#include <stdio.h>
int InstallEventHandler(void *, int (*)(void *, void *, void *), unsigned long, const uint32_t *, void *, void **), RegisterEventHotKey(uint32_t, uint32_t, uint64_t, void *, uint32_t, void **), UnregisterEventHotKey(void *);
void *GetEventDispatcherTarget(void); uint32_t GetEventKind(void *); int GetEventParameter(void *, uint32_t, uint32_t, uint32_t *, unsigned long, unsigned long *, void *);
static int on_key(void *next, void *e, void *user) {
    uint64_t id = 0; int r = GetEventParameter(e, '----', 'hkid', NULL, 8, NULL, &id);
    printf("hot key %llu %s %d\n", (unsigned long long)id, GetEventKind(e) == 5 ? "down" : "up", r); fflush(stdout);
    return 0;
}
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    uint32_t types[] = {'keyb', 5, 'keyb', 6}; void *ref = NULL, *gone = NULL;
    if (InstallEventHandler(GetEventDispatcherTarget(), on_key, 2, types, NULL, NULL)) return 1;
    int r = RegisterEventHotKey(8 /* C */, 0x100 | 0x200, 7, GetEventDispatcherTarget(), 0, &ref);          /* Shift-Command-C */
    RegisterEventHotKey(9 /* V */, 0x100 | 0x200, 8, GetEventDispatcherTarget(), 0, &gone); UnregisterEventHotKey(gone);
    NSInteger was = [NSPasteboard generalPasteboard].changeCount;
    printf("registered %d\n", r); fflush(stdout);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        printf("copied %ld \"%s\"\n", (long)([NSPasteboard generalPasteboard].changeCount - was), [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString].UTF8String ?: "");
        exit(0);
    });
    [NSApp run];
} return 0; }
