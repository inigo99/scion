/* Editing text fields with the keyboard and the mouse (input injected into the host window): the field editor, the caret,
 * selecting, moving by word and line, copy and paste without an Edit menu, Tab, Return, Escape, passwords, formatters
 * and a text longer than its field. Prints "TEXT FIELDS OK". */
#import <Cocoa/Cocoa.h>
#include <stdio.h>

int64_t _scion_ui(int op, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e);
enum { UI_INJECT = 20 };
static NSWindow *W;
static int fails;
#define CHECK(c, ...) do { if (c) printf("  ok: " __VA_ARGS__); else { printf("  FAIL: " __VA_ARGS__); fails++; } printf("\n"); fflush(stdout); } while (0)
static void inject(unsigned msg, uint64_t wp, uint64_t lp) { _scion_ui(UI_INJECT, (uint64_t)W.windowNumber, msg, wp, lp, 0); }
/* what the app would do with the events that are waiting; the last key's release ends it */
static void pump(NSEventType until) {
    for (;;) {
        NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:5] inMode:NSDefaultRunLoopMode dequeue:YES];
        if (!e) { CHECK(0, "the injected input arrived"); return; }
        [NSApp sendEvent:e];
        if (e.type == until) return;
    }
}
enum { LEFT = 0x25, RIGHT = 0x27, HOME = 0x24, END = 0x23, DEL = 0x2E, BACK = 0x08, TAB = 0x09, RET = 0x0D, ESC = 0x1B, SHIFT = 1, CTRL = 2 };
static void key(int vk, int mods) {
    static const char *row = "QWERTYUIOP\0\0\0\0ASDFGHJKL\0\0\0\0\0ZXCVBNM";
    unsigned scan = 0, ext = 0;
    switch (vk) {
    case LEFT: scan = 0x4B; ext = 1; break; case RIGHT: scan = 0x4D; ext = 1; break; case HOME: scan = 0x47; ext = 1; break;
    case END: scan = 0x4F; ext = 1; break; case DEL: scan = 0x53; ext = 1; break; case BACK: scan = 0x0E; break;
    case TAB: scan = 0x0F; break; case RET: scan = 0x1C; break; case ESC: scan = 0x01; break; case ' ': scan = 0x39; break;
    default:
        if (vk >= '1' && vk <= '9') scan = 2 + (unsigned)(vk - '1');
        else for (int i = 0; i < 35; i++) if (row[i] == vk) scan = 0x10 + (unsigned)i;
    }
    uint64_t dn = 1 | (uint64_t)scan << 16 | (uint64_t)ext << 24, up = dn | 0xC0000000ull;
    if (mods & SHIFT) inject(0x100, 0xA0, 1 | 0x2Aull << 16);
    if (mods & CTRL) inject(0x100, 0xA2, 1 | 0x1Dull << 16);
    inject(0x100, (uint64_t)vk, dn); inject(0x101, (uint64_t)vk, up);
    if (mods & CTRL) inject(0x101, 0xA2, 0xC0000001ull | 0x1Dull << 16);
    if (mods & SHIFT) inject(0x101, 0xA0, 0xC0000001ull | 0x2Aull << 16);
    pump(NSEventTypeKeyUp);
}
static void type(const char *s) { for (; *s; s++) key(*s == ' ' ? ' ' : *s >= 'a' ? *s - 32 : *s, 0); }
static void click(NSView *v, CGFloat x) {
    NSPoint p = [v convertPoint:NSMakePoint(x, NSMidY(v.bounds)) toView:nil];
    CGFloat s = W.backingScaleFactor, h = W.contentView.bounds.size.height;
    uint64_t at = (uint64_t)(uint16_t)(p.x * s) | (uint64_t)(uint16_t)((h - p.y) * s) << 16;
    inject(0x201, 1, at); inject(0x202, 0, at);
    pump(NSEventTypeLeftMouseUp);
}

@interface NSTextView (Where) - (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a; @end
@interface Probe : NSObject <NSTextFieldDelegate>
@property int begins, changes, ends, actions, movement; @property BOOL refuseReturn;
@end
@implementation Probe
- (void)controlTextDidBeginEditing:(NSNotification *)n { _begins++; }
- (void)controlTextDidChange:(NSNotification *)n { _changes++; }
- (void)controlTextDidEndEditing:(NSNotification *)n { _ends++; _movement = [n.userInfo[@"NSTextMovement"] intValue]; }
- (BOOL)control:(NSControl *)c textView:(NSTextView *)t doCommandBySelector:(SEL)s { return _refuseReturn && s == @selector(insertNewline:); }
- (void)act:(id)s { _actions++; }
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp finishLaunching];
        W = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 240) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        W.releasedWhenClosed = NO;
        NSTextField *(^add)(NSTextField *, CGFloat) = ^(NSTextField *f, CGFloat y) { f.frame = NSMakeRect(20, y, 200, 22); [W.contentView addSubview:f]; return f; };
        NSTextField *a = add([NSTextField textFieldWithString:@""], 200), *b = add([NSTextField textFieldWithString:@"second"], 160);
        NSTextField *pw = add([NSSecureTextField new], 120), *num = add([NSTextField textFieldWithString:@""], 80);
        NSSearchField *find = (NSSearchField *)add([NSSearchField new], 40);
        Probe *p = [Probe new]; a.delegate = p; a.target = p; a.action = @selector(act:);
        [W makeKeyAndOrderFront:nil];

        CHECK([W makeFirstResponder:a] && a.currentEditor && (id)W.firstResponder == (id)a.currentEditor, "the field editor has the keys");
        NSTextView *(^ed)(void) = ^{ return (NSTextView *)W.firstResponder; };
        type("hello big world");
        CHECK([a.stringValue isEqual:@"hello big world"], "typing (\"%s\")", a.stringValue.UTF8String);
        CHECK(p.begins == 1 && p.changes == 15, "one begin, a change per key (%d, %d)", p.begins, p.changes);
        key(LEFT, 0); key(LEFT, 0); key(BACK, 0);
        CHECK([a.stringValue isEqual:@"hello big wold"], "Backspace deletes at the caret (\"%s\")", a.stringValue.UTF8String);
        type("r");
        key(LEFT, CTRL); CHECK(ed().selectedRange.location == 10, "Ctrl+Left: the start of the word (%lu)", (unsigned long)ed().selectedRange.location);
        key(LEFT, CTRL | SHIFT); CHECK(NSEqualRanges(ed().selectedRange, NSMakeRange(6, 4)), "with Shift it selects");
        key(RIGHT, SHIFT); CHECK(NSEqualRanges(ed().selectedRange, NSMakeRange(7, 3)), "Shift+Right takes a character back from the moving end");
        key(LEFT, SHIFT); type("small ");
        CHECK([a.stringValue isEqual:@"hello small world"], "typing replaces the selection (\"%s\")", a.stringValue.UTF8String);
        key(HOME, 0); CHECK(ed().selectedRange.location == 0, "Home");
        key(DEL, 0); CHECK([a.stringValue isEqual:@"ello small world"], "Delete");
        key(END, SHIFT); CHECK(ed().selectedRange.length == 16, "Shift+End");
        key('C', CTRL); CHECK([[[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString] isEqual:@"ello small world"], "Ctrl+C without an Edit menu");
        CHECK([a.stringValue isEqual:@"ello small world"], "and the text stays");
        key('X', CTRL); CHECK(a.stringValue.length == 0, "Ctrl+X");
        key('V', CTRL); key('V', CTRL); CHECK(a.stringValue.length == 32, "Ctrl+V twice");
        key(BACK, CTRL); CHECK([a.stringValue hasSuffix:@"small "], "Ctrl+Backspace deletes the word (\"%s\")", a.stringValue.UTF8String);
        key('A', CTRL); CHECK(ed().selectedRange.length == a.stringValue.length, "Ctrl+A");
        a.stringValue = @"set by the app"; CHECK([ed().string isEqual:@"set by the app"], "a value set while editing shows");

        key(RET, 0); CHECK(p.actions == 1 && p.ends == 1 && p.movement == 0x10, "Return: end of editing and the action");
        CHECK(a.currentEditor && ed().selectedRange.length == 14, "the field keeps the keys, its text selected");
        p.refuseReturn = YES; key(RET, 0); CHECK(p.actions == 1, "the delegate can take Return for itself"); p.refuseReturn = NO;

        key(TAB, 0); CHECK(b.currentEditor && !a.currentEditor && ed().selectedRange.length == 6, "Tab: the next field, all selected");
        type("x"); CHECK([b.stringValue isEqual:@"x"], "typing replaces it");
        key(TAB, SHIFT); CHECK(a.currentEditor != nil, "Shift+Tab goes back");

        /* what the keyboard layout makes of a key: ´ then a, AltGr+2 */
        [a selectText:nil];
        _scion_ui(UI_INJECT, (uint64_t)W.windowNumber, 0x100, 0xDE, 1 | 0x28 << 16, 0x100B4); inject(0x101, 0xDE, 0xC0280001); pump(NSEventTypeKeyUp);
        _scion_ui(UI_INJECT, (uint64_t)W.windowNumber, 0x100, 'A', 1 | 0x1E << 16, 0xE1); inject(0x101, 'A', 0xC01E0001); pump(NSEventTypeKeyUp);
        CHECK([a.stringValue isEqual:@"á"], "a dead key and its letter (\"%s\")", a.stringValue.UTF8String);
        inject(0x100, 0xA2, 1 | 0x1D << 16); inject(0x100, 0xA5, 1 | 0x38 << 16 | 1 << 24);
        _scion_ui(UI_INJECT, (uint64_t)W.windowNumber, 0x100, '2', 1 | 3 << 16, '@'); inject(0x101, '2', 0xC0030001);
        inject(0x101, 0xA2, 0xC01D0001); inject(0x101, 0xA5, 0xC1380001); pump(NSEventTypeKeyUp);
        CHECK([a.stringValue isEqual:@"á@"], "AltGr's character (\"%s\")", a.stringValue.UTF8String);

        /* the click puts the caret; the text scrolls when it is longer than the field */
        b.stringValue = @"iiiiiiiiii";
        click(b, 100); CHECK(b.currentEditor && NSEqualRanges(ed().selectedRange, NSMakeRange(10, 0)), "a click after the text: the caret at its end");
        click(b, 5); CHECK(ed().selectedRange.location <= 1, "a click at the start (%lu)", (unsigned long)ed().selectedRange.location);
        b.stringValue = [@"" stringByPaddingToLength:120 withString:@"long text " startingAtIndex:0];
        key(END, 0);
        NSRect c = [W convertRectFromScreen:[ed() firstRectForCharacterRange:NSMakeRange(120, 0) actualRange:NULL]];
        CHECK(c.origin.x > 150 && c.origin.x < 221, "the caret at the end of a long text shows in the field (x %.0f)", c.origin.x);
        key(HOME, 0);
        c = [W convertRectFromScreen:[ed() firstRectForCharacterRange:NSMakeRange(0, 0) actualRange:NULL]];
        CHECK(c.origin.x >= 20 && c.origin.x < 30, "and at its start (x %.0f)", c.origin.x);
        [[NSPasteboard generalPasteboard] clearContents]; [[NSPasteboard generalPasteboard] setString:@"one\ntwo" forType:NSPasteboardTypeString];
        key('A', CTRL); key('V', CTRL); CHECK([b.stringValue isEqual:@"one two"], "a pasted line break is a space");

        [W makeFirstResponder:pw]; type("secret"); key('A', CTRL); key('C', CTRL);
        CHECK([pw.stringValue isEqual:@"secret"] && [[[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString] isEqual:@"one\ntwo"], "a password is typed and not copied");

        NSNumberFormatter *nf = [NSNumberFormatter new]; nf.minimumFractionDigits = 2;
        num.formatter = nf; [W makeFirstResponder:num]; type("12"); key(RET, 0);
        CHECK([num.objectValue doubleValue] == 12, "a formatter reads the text when editing ends (%s)", num.stringValue.UTF8String);

        find.target = p; find.action = @selector(act:); int was = p.actions;
        [W makeFirstResponder:find]; type("ab"); CHECK(p.actions == was + 2, "a search field searches while typing");
        key(ESC, 0); CHECK(find.stringValue.length == 0, "Escape clears it");

        type("q"); [find removeFromSuperview];
        CHECK((id)W.firstResponder == (id)W && [find.stringValue isEqual:@"q"], "a field taken out while being edited keeps its text");
        b.enabled = NO; [W makeFirstResponder:b]; CHECK(!b.currentEditor, "a disabled field is not edited");
        printf(fails ? "TEXT FIELDS FAIL (%d)\n" : "TEXT FIELDS OK\n", fails);
    }
    return fails != 0;
}
