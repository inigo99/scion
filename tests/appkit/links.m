/* What tests/open.sh opens: says what it is given (its links, files, being opened again) and what opening at login answers;
 * with LINKS_HANDLER, through the old Apple event. Ends when it is given "scion-test:end". ARC. */
#import <Cocoa/Cocoa.h>
@interface NSObject (T) + (id)mainAppService; - (NSInteger)status; - (BOOL)registerAndReturnError:(NSError **)e; - (BOOL)unregisterAndReturnError:(NSError **)e;
+ (id)sharedAppleEventManager; - (void)setEventHandler:(id)h andSelector:(SEL)s forEventClass:(uint32_t)c andEventID:(uint32_t)i; - (id)paramDescriptorForKeyword:(uint32_t)k; @end
static void say(NSString *what, id x) { printf("%s %s\n", what.UTF8String, [x description].UTF8String); fflush(stdout); }
@interface App : NSObject <NSApplicationDelegate> @end
@implementation App
- (void)link:(NSString *)s { say(@"LINK", s); if ([s hasSuffix:@":end"]) exit(0); }
- (void)application:(NSApplication *)a openURLs:(NSArray *)u { for (NSURL *x in u) if (x.isFileURL) say(@"FILE", x.path); else [self link:x.absoluteString]; }
- (void)event:(id)e reply:(id)r { say(@"EVENT", @""); [self link:[[e paramDescriptorForKeyword:'----'] stringValue]]; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)a hasVisibleWindows:(BOOL)v { say(@"AGAIN", @(v)); return YES; }
- (void)applicationWillFinishLaunching:(NSNotification *)n {
    if (getenv("LINKS_HANDLER")) [[NSClassFromString(@"NSAppleEventManager") sharedAppleEventManager] setEventHandler:self andSelector:@selector(event:reply:) forEventClass:'GURL' andEventID:'GURL'];
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    id s = [NSClassFromString(@"SMAppService") mainAppService]; NSInteger a = [s status]; BOOL on = [s registerAndReturnError:NULL]; NSInteger b = [s status]; if (!getenv("LINKS_KEEP")) [s unregisterAndReturnError:NULL];
    say(@"LOGIN", [NSString stringWithFormat:@"%d %d %d %d", (int)a, on, (int)b, (int)[s status]]);
    say(@"READY", @"");
}
@end
int main(void) { @autoreleasepool { static App *d; d = [App new]; [NSApplication sharedApplication].delegate = d; [NSApp performSelector:@selector(terminate:) withObject:nil afterDelay:40]; [NSApp run]; } return 0; }
