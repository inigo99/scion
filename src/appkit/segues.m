/* segues.m — storyboard segues: from a button or a menu item (the nib connects it to the segue's template), or from
 * -performSegueWithIdentifier:sender:, to a new controller of the storyboard, shown as the segue says.
 * ponytail: no animations; a custom segue is one of the app's class, asked to -perform. */
#import "internal.h"

@interface NSStoryboard : NSObject - (id)instantiateControllerWithIdentifier:(NSString *)i; @end
@interface NSStoryboardSegue : NSObject { void (^_how)(void); }
@property (copy) NSString *identifier; @property (retain) id sourceController, destinationController; - (void)perform;
@end
@implementation NSStoryboardSegue
- (instancetype)initWithIdentifier:(NSString *)i source:(id)s destination:(id)d { if ((self = [super init])) { self.identifier = i; self.sourceController = s; self.destinationController = d; } return self; }
+ (instancetype)segueWithIdentifier:(NSString *)i source:(id)s destination:(id)d performHandler:(void (^)(void))h { NSStoryboardSegue *g = [[[self alloc] initWithIdentifier:i source:s destination:d] autorelease]; [g _mwHow:h]; return g; }
- (void)_mwHow:(void (^)(void))h { [_how release]; _how = [h copy]; }
- (void)dealloc { [_identifier release]; [_sourceController release]; [_destinationController release]; [_how release]; [super dealloc]; }
- (void)perform { if (_how) _how(); }
@end
@interface NSObject (MWSegues) - (void)prepareForSegue:(NSStoryboardSegue *)g sender:(id)s; - (BOOL)shouldPerformSegueWithIdentifier:(NSString *)i sender:(id)s; - (void)performSegueWithIdentifier:(NSString *)i sender:(id)s;
- (void)presentViewController:(NSViewController *)vc asPopoverRelativeToRect:(NSRect)r ofView:(NSView *)v preferredEdge:(NSRectEdge)e behavior:(NSPopoverBehavior)b; @end

/* the windows that segues opened: nobody else holds their controllers */
static NSMutableArray *g_open;
static void keep(NSWindowController *c) {
    if (!g_open) g_open = [[NSMutableArray alloc] init];
    if ([g_open indexOfObjectIdenticalTo:c] != NSNotFound) return;
    [g_open addObject:c];
    __block id token = [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowWillCloseNotification object:c.window queue:nil usingBlock:^(NSNotification *n) {
        [[NSNotificationCenter defaultCenter] removeObserver:token]; [[c retain] autorelease]; [g_open removeObjectIdenticalTo:c];
    }];
}
@interface NSStoryboardSegueTemplate : NSObject { @public NSString *_identifier, *_dest, *_once; id _controller, _storyboard, _anchorView, _containerView; NSInteger _behavior; NSRectEdge _edge; NSString *_class; }
- (void)show:(id)d from:(id)s sender:(id)sender; @end
@implementation NSStoryboardSegueTemplate
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [super init])) return nil;
    _identifier = [[c decodeObjectForKey:@"NSIdentifier"] copy]; _dest = [[c decodeObjectForKey:@"NSDestinationControllerIdentifier"] copy]; _once = [[c decodeObjectForKey:@"NSUniqueControllerIdentifier"] copy];
    _anchorView = [c decodeObjectForKey:@"NSAnchorView"]; _behavior = [c decodeIntegerForKey:@"NSPopoverBehavior"]; _edge = (NSRectEdge)[c decodeIntegerForKey:@"NSPreferredEdge"]; _class = [[c decodeObjectForKey:@"NSSegueClassName"] copy];
    return self;
}
/* the outlets (controller, storyboard, anchorView, containerView) are not retained: they hold the template, or outlive it */
- (void)setValue:(id)v forUndefinedKey:(NSString *)k { }
- (void)dealloc { [_identifier release]; [_dest release]; [_once release]; [_class release]; [super dealloc]; }
- (void)perform:(id)sender {
    id from = _controller;
    if ([from respondsToSelector:@selector(shouldPerformSegueWithIdentifier:sender:)] && ![from shouldPerformSegueWithIdentifier:_identifier sender:sender]) return;
    [self go:sender];
}
- (void)go:(id)sender {
    id from = _controller, board = _storyboard ?: ([from respondsToSelector:@selector(storyboard)] ? [from performSelector:@selector(storyboard)] : nil);
    if (_once) for (NSWindowController *c in g_open) if ([objc_getAssociatedObject(c, "mw_once") isEqual:_once] && c.window.isVisible) { [c.window makeKeyAndOrderFront:nil]; return; }
    id to = [board instantiateControllerWithIdentifier:_dest]; if (!to) return;
    Class k = _class ? NSClassFromString(_class) : Nil;
    NSStoryboardSegue *g = [k isSubclassOfClass:[NSStoryboardSegue class]] ? [[[k alloc] initWithIdentifier:_identifier source:from destination:to] autorelease]
        : [NSStoryboardSegue segueWithIdentifier:_identifier source:from destination:to performHandler:^{ [self show:to from:from sender:sender]; }];
    if ([from respondsToSelector:@selector(prepareForSegue:sender:)]) [from prepareForSegue:g sender:sender];
    [g perform];
}
- (void)show:(id)d from:(id)s sender:(id)sender {
    NSWindowController *w = [d isKindOfClass:[NSWindowController class]] ? d : [[[NSWindowController alloc] initWithWindow:[NSWindow windowWithContentViewController:d]] autorelease];
    if (w != d) [w.window center];
    objc_setAssociatedObject(w, "mw_once", _once, OBJC_ASSOCIATION_RETAIN); keep(w); [w showWindow:sender];
}
@end
@interface NSStoryboardShowSegueTemplate : NSStoryboardSegueTemplate @end @implementation NSStoryboardShowSegueTemplate @end
@interface NSStoryboardCustomSegueTemplate : NSStoryboardSegueTemplate @end @implementation NSStoryboardCustomSegueTemplate @end
@interface NSStoryboardModalSegueTemplate : NSStoryboardSegueTemplate @end
@implementation NSStoryboardModalSegueTemplate
- (void)show:(id)d from:(id)s sender:(id)sender {
    if ([d isKindOfClass:[NSViewController class]]) { [([s isKindOfClass:[NSViewController class]] ? s : [[[NSViewController alloc] init] autorelease]) presentViewControllerAsModalWindow:d]; return; }
    [[d retain] autorelease]; [NSApp runModalForWindow:[d window]]; [[d window] orderOut:nil];
}
@end
@interface NSStoryboardSheetSegueTemplate : NSStoryboardSegueTemplate @end
@implementation NSStoryboardSheetSegueTemplate
- (void)show:(id)d from:(id)s sender:(id)sender {
    if ([d isKindOfClass:[NSViewController class]] && [s isKindOfClass:[NSViewController class]]) { [s presentViewControllerAsSheet:d]; return; }
    NSWindowController *w = [d isKindOfClass:[NSWindowController class]] ? d : [[[NSWindowController alloc] initWithWindow:[NSWindow windowWithContentViewController:d]] autorelease];
    NSWindow *over = [s isKindOfClass:[NSWindowController class]] ? [s window] : [[s view] window]; [w retain];
    [over ?: w.window beginSheet:w.window completionHandler:^(NSModalResponse r) { [w autorelease]; }];
}
@end
@interface NSStoryboardPopoverSegueTemplate : NSStoryboardSegueTemplate @end
@implementation NSStoryboardPopoverSegueTemplate
- (void)show:(id)d from:(id)s sender:(id)sender {
    NSView *v = _anchorView ?: [sender isKindOfClass:[NSView class]] ? sender : [s isKindOfClass:[NSViewController class]] ? [s view] : nil;
    if ([d isKindOfClass:[NSViewController class]] && v.window) [([s isKindOfClass:[NSViewController class]] ? s : [[[NSViewController alloc] init] autorelease]) presentViewController:d asPopoverRelativeToRect:v.bounds ofView:v preferredEdge:_edge behavior:(NSPopoverBehavior)_behavior];
}
@end
/* a controller in a container view of another's: made when that one's view is loaded */
@interface NSStoryboardEmbedSegueTemplate : NSStoryboardSegueTemplate @end
@implementation NSStoryboardEmbedSegueTemplate
- (void)show:(NSViewController *)d from:(NSViewController *)s sender:(id)sender {
    NSView *in = _containerView; if (!in) return;
    [s addChildViewController:d]; d.view.frame = in.bounds; d.view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; [in addSubview:d.view];
}
@end
void mw_take_segues(id controller, NSCoder *c) { NSArray *t = [c decodeObjectForKey:@"NSStoryboardSegueTemplates"]; if ([t count]) objc_setAssociatedObject(controller, "mw_segues", t, OBJC_ASSOCIATION_RETAIN); }
void mw_embed_segues(id controller) { for (id t in (NSArray *)objc_getAssociatedObject(controller, "mw_segues")) if ([t isKindOfClass:[NSStoryboardEmbedSegueTemplate class]]) [t go:nil]; }
static void perform(id self, NSString *i, id sender) {
    for (NSStoryboardSegueTemplate *t in (NSArray *)objc_getAssociatedObject(self, "mw_segues")) if ([t isKindOfClass:[NSStoryboardSegueTemplate class]] && [t->_identifier isEqual:i]) { if (!t->_controller) t->_controller = self; [t go:sender]; return; }
    [NSException raise:NSInvalidArgumentException format:@"Receiver (%@) has no segue with identifier '%@'", self, i];
}
#define SEGUES(cls) @implementation cls (MWSegues) - (void)performSegueWithIdentifier:(NSString *)i sender:(id)s { perform(self, i, s); } - (void)prepareForSegue:(NSStoryboardSegue *)g sender:(id)s { } - (BOOL)shouldPerformSegueWithIdentifier:(NSString *)i sender:(id)s { return YES; } @end
SEGUES(NSViewController) SEGUES(NSWindowController)
