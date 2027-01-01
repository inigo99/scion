// subclasses.m: what programs make their own (Sequel Ace): a string that keeps its characters itself, threads started by hand, the old
// archives of NSArchiver, a tree of nodes, a pop-up button whose cell follows the mouse, and columns removed until none is left.
#import <AppKit/AppKit.h>
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
static int made;   /* classes in an archive: one that is ready for secure decoding, one that is not */
@interface Ready : NSObject <NSCoding> @property (strong) id inner; @end
@implementation Ready + (BOOL)supportsSecureCoding { return YES; } - (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:self.inner forKey:@"i"]; }
- (instancetype)initWithCoder:(NSCoder *)c { made++; if ((self = [super init])) self.inner = [c decodeObjectOfClass:[Ready class] forKey:@"i"]; return self; } @end
@interface Unready : NSObject <NSCoding> @end
@implementation Unready - (void)encodeWithCoder:(NSCoder *)c {} - (instancetype)initWithCoder:(NSCoder *)c { made++; return [super init]; } @end
@interface Parser : NSMutableString { NSMutableString *_s; } @property int mark; @end
@implementation Parser
- (id)initWithCharactersNoCopy:(unichar *)c length:(NSUInteger)n freeWhenDone:(BOOL)f { if ((self = [super init])) { _s = [[NSMutableString alloc] initWithCharactersNoCopy:c length:n freeWhenDone:f]; _mark = 7; } return self; }
- (NSUInteger)length { return _s.length; } - (unichar)characterAtIndex:(NSUInteger)i { return [_s characterAtIndex:i]; }
- (void)replaceCharactersInRange:(NSRange)r withString:(NSString *)s { [_s replaceCharactersInRange:r withString:s]; }
@end
@interface Work : NSObject @property int done; @property BOOL main; @property (copy) NSString *name; @end
@implementation Work
- (void)run:(NSNumber *)n { self.name = NSThread.currentThread.name; while (!NSThread.currentThread.cancelled) usleep(1000); self.done = n.intValue; }
- (void)loop:(id)x { while (!NSThread.currentThread.cancelled) [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.05]]; }
- (void)note:(id)x { self.main = NSThread.isMainThread; self.done++; }
@end
@interface SplitCell : NSPopUpButtonCell @end
static int tracked;
@implementation SplitCell - (BOOL)trackMouse:(NSEvent *)e inRect:(NSRect)r ofView:(NSView *)v untilMouseUp:(BOOL)u { tracked++; return YES; } @end
@interface Run : NSObject @property int runs; @end
@implementation Run - (void)go:(id)s { self.runs++; } @end
static NSData *data(NSString *b64) { return [[NSData alloc] initWithBase64EncodedString:b64 options:0]; }
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        Parser *p = [[Parser alloc] initWithString:@"SELECT ñ"]; OK(p.mark == 7 && p.length == 8 && [p isEqualToString:@"SELECT ñ"] && !strcmp(p.UTF8String, "SELECT \xC3\xB1"));
        [p appendString:@"!"]; [p deleteCharactersInRange:NSMakeRange(0, 7)]; OK([p isEqual:@"ñ!"] && [[p copy] isEqual:@"ñ!"] && [[NSString stringWithFormat:@"<%@>", p] isEqual:@"<ñ!>"]); [p setString:@"x"]; OK(p.length == 1);
        Work *w = [Work new]; NSThread *t = [[NSThread alloc] initWithTarget:w selector:@selector(run:) object:@5]; t.name = @"worker"; OK(!t.executing && !t.finished); [t start]; usleep(20000); OK(t.executing && w.done == 0); [t cancel];
        for (int i = 0; i < 500 && !t.finished; i++) usleep(1000); OK(t.finished && !t.executing && t.cancelled && w.done == 5 && [w.name isEqual:@"worker"]);
        w.done = 0; t = [[NSThread alloc] initWithTarget:w selector:@selector(loop:) object:nil]; [t start]; [w performSelector:@selector(note:) onThread:t withObject:nil waitUntilDone:YES]; OK(w.done == 1 && !w.main); [t cancel];
        __block int ran = 0; t = [[NSThread alloc] initWithBlock:^{ ran = 1; }]; [t start]; for (int i = 0; i < 500 && !t.finished; i++) usleep(1000); OK(ran && t.finished);
        // archives that NSArchiver wrote: a color, a font, and [@"uno", @{@"a": @2}] with a string that comes twice
        NSColor *c = [NSUnarchiver unarchiveObjectWithData:data(@"BAtzdHJlYW10eXBlZIHoA4QBQISEhAdOU0NvbG9yAISECE5TT2JqZWN0AIWEAWMBhARmZmZmg83MTD6DnXPOPQEBhg==")]; OK(fabs(c.redComponent - .2) < .001 && fabs(c.greenComponent - .1008) < .001 && c.blueComponent == 1 && c.alphaComponent == 1);
        NSFont *f = [NSUnarchiver unarchiveObjectWithData:data(@"BAtzdHJlYW10eXBlZIHoA4QBQISEhAZOU0ZvbnQehIQITlNPYmplY3QAhYQBaSSEBVszNmNdBgAAABwAAAD//k0AZQBuAGwAbwAtAFIAZQBnAHUAbABhAHIAhAFmDoQBYwCYAZgAmACG")]; OK(f.pointSize == 14 && f.fixedPitch);
        const uint8_t raw[] = "\x04\x0bstreamtyped\x81\xe8\x03\x84\x01@\x84\x84\x84\x07NSArray\x00\x84\x84\x08NSObject\x00\x85\x84\x01i\x03\x92\x84\x84\x84\x08NSString\x01\x94\x84\x01+\x03uno\x86\x92\x84\x84\x84\x0cNSDictionary\x00\x94\x95\x01\x92\x84\x96\x97\x01""a\x86\x92\x84\x84\x84\x08NSNumber\x00\x84\x84\x07NSValue\x00\x94\x84\x01*\x84\x95\x95\x02\x86\x86\x92\x95\x86";
        {   NSError *err = nil; NSSet *list = [NSSet setWithObject:[NSArray class]], *both = [NSSet setWithObjects:[NSArray class], [Ready class], nil]; Ready *r = [Ready new]; r.inner = [Ready new];
            NSData *good = [NSKeyedArchiver archivedDataWithRootObject:@[r]], *evil = [NSKeyedArchiver archivedDataWithRootObject:@[[Unready new]]];
            OK(![NSKeyedUnarchiver unarchivedObjectOfClasses:list fromData:evil error:&err] && made == 0 && err); err = nil; OK(![NSKeyedUnarchiver unarchivedObjectOfClasses:list fromData:good error:&err] && made == 0 && err);
            r = [[NSKeyedUnarchiver unarchivedObjectOfClasses:both fromData:good error:&err] firstObject]; OK([r isKindOfClass:[Ready class]] && [r.inner isKindOfClass:[Ready class]] && made == 2); OK([[NSKeyedUnarchiver unarchiveObjectWithData:evil][0] isKindOfClass:[Unready class]]);
            r.inner = [Unready new]; made = 0; OK(![NSKeyedUnarchiver unarchivedObjectOfClass:[Ready class] fromData:[NSKeyedArchiver archivedDataWithRootObject:r] error:NULL] && made == 1); }
        NSArray *a = [NSUnarchiver unarchiveObjectWithData:[NSData dataWithBytes:raw length:sizeof raw - 1]]; OK([a isEqual:(@[@"uno", @{@"a": @2}, @"uno"])]);
        for (NSUInteger n = 13; n < sizeof raw - 1; n++) OK([NSUnarchiver unarchiveObjectWithData:[NSData dataWithBytes:raw length:n]] == nil);   // cut short: nothing, and no crash
        OK([[NSUnarchiver unarchiveObjectWithData:[NSArchiver archivedDataWithRootObject:@[@1]]] isEqual:@[@1]]);
        // a class that the program does not have, with the one to use instead in the archive
        NSMutableDictionary *pl = [NSPropertyListSerialization propertyListWithData:[NSKeyedArchiver archivedDataWithRootObject:[@"hint" mutableCopy] requiringSecureCoding:NO error:nil] options:NSPropertyListMutableContainers format:NULL error:NULL];
        for (id o in pl[@"$objects"]) if ([o isKindOfClass:NSDictionary.class] && o[@"$classname"]) { o[@"$classname"] = @"NotHere"; o[@"$classhints"] = @[@"AlsoNotHere", @"NSString"]; }
        OK([[NSKeyedUnarchiver unarchiveObjectWithData:[NSPropertyListSerialization dataWithPropertyList:pl format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL]] isEqual:@"hint"]);
        NSTreeNode *root = [NSTreeNode treeNodeWithRepresentedObject:@"root"]; NSMutableArray *kids = root.mutableChildNodes; for (NSString *s in @[@"b", @"a", @"c"]) [kids addObject:[NSTreeNode treeNodeWithRepresentedObject:s]];
        NSMutableArray *sorted = [root.mutableChildNodes mutableCopy]; [sorted sortUsingComparator:^(NSTreeNode *x, NSTreeNode *y) { return [x.representedObject compare:y.representedObject]; }]; [root.mutableChildNodes setArray:sorted];
        OK([[root.childNodes valueForKey:@"representedObject"] isEqual:(@[@"a", @"b", @"c"])] && [root.childNodes[2] parentNode] == root); [root.mutableChildNodes removeAllObjects]; OK(root.childNodes.count == 0);
        NSTableView *tv = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)]; for (int i = 0; i < 3; i++) [tv addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@(i).stringValue]];
        NSArray *cols = tv.tableColumns; int k = 0; while (cols.count && k++ < 10) [tv removeTableColumn:cols.firstObject]; OK(k == 3);
        NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 200, 60) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; NSPopUpButton *b = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(10, 10, 120, 24) pullsDown:YES]; [win.contentView addSubview:b];
        Run *r = [Run new]; NSMenuItem *it = [b.menu addItemWithTitle:@"Run" action:@selector(go:) keyEquivalent:@"r"]; it.target = r; b.cell = [[SplitCell alloc] initTextCell:@"" pullsDown:YES]; [win makeKeyAndOrderFront:nil];
        [win performKeyEquivalent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand timestamp:0 windowNumber:win.windowNumber context:nil characters:@"r" charactersIgnoringModifiers:@"r" isARepeat:NO keyCode:15]]; OK(r.runs == 1);
        [b mouseDown:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(20, 20) modifierFlags:0 timestamp:0 windowNumber:win.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]]; OK(tracked == 1);
        NSPopUpButtonCell *pc = [[NSPopUpButtonCell alloc] initTextCell:@"" pullsDown:NO]; [pc addItemsWithTitles:@[@"x", @"y"]]; [pc selectItemAtIndex:1]; OK([pc.lastItem.title isEqual:@"y"] && [pc.attributedTitle.string isEqual:@"y"]);
        NSNumberFormatter *nf = [NSNumberFormatter new]; nf.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"]; nf.positiveFormat = @"#,##0.0# kg"; OK([[nf stringFromNumber:@12345.5] isEqual:@"12,345.5 kg"] && [[nf stringFromNumber:@-.256] isEqual:@"-0.26 kg"]);
        nf.format = @"0.00;none;(0.00)"; OK([[nf stringFromNumber:@3] isEqual:@"3.00"] && [[nf stringFromNumber:@0] isEqual:@"none"] && [[nf stringFromNumber:@-3] isEqual:@"(3.00)"]);
        [win setFrameOrigin:NSMakePoint(-5000, 100)]; [win saveFrameUsingName:@"subclasses-test"]; OK([win setFrameUsingName:@"subclasses-test"] && NSMinX(win.frame) >= NSMinX(win.screen.visibleFrame));
    }
    printf(bad ? "SUBCLASSES FAILED %d\n" : "SUBCLASSES OK\n", bad); return bad;
}
