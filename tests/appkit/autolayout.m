// Auto Layout: solved constraints (edges, centers, multipliers, inequalities, priorities, intrinsic sizes, wrapping
// labels, flipped views, and a manually placed panel whose stack view is pinned to its edges). Prints "AUTOLAYOUT OK".
#import <AppKit/AppKit.h>
#include <stdio.h>

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
static BOOL eq(CGFloat a, CGFloat b) { return fabs(a - b) < 1.01; }
static NSString *R(NSRect r) { return NSStringFromRect(r); }
#define RS(r) [R(r) UTF8String]
@interface Flip : NSView @end
@implementation Flip
- (BOOL)isFlipped { return YES; }
@end
static NSView *box(NSView *parent) { NSView *v = [NSView new]; v.translatesAutoresizingMaskIntoConstraints = NO; [parent addSubview:v]; return v; }

/* a row that lays its label out itself, in -layout: the label is wider than it, and stays as it was put */
@interface Row : NSView { @public NSTextField *label; } @end
@implementation Row - (void)layout { [super layout]; label.frame = NSMakeRect(5, 5, 80, 17); } @end
static void own_layout(void) {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)]; Row *r = [[Row alloc] initWithFrame:NSMakeRect(0, 0, 200, 40)]; [root addSubview:r];
    r->label = [NSTextField wrappingLabelWithString:@"a label with much more text than fits in its eighty points"]; r->label.translatesAutoresizingMaskIntoConstraints = NO; [r addSubview:r->label]; box(root); NSView *x = root.subviews.lastObject; [x.widthAnchor constraintEqualToConstant:10].active = YES;
    r.needsLayout = YES; [root layoutSubtreeIfNeeded]; root.needsLayout = YES; [root layoutSubtreeIfNeeded];
    CHECK(NSEqualRects(r->label.frame, NSMakeRect(5, 5, 80, 17)), "a label placed by -layout: %s", NSStringFromRect(r->label.frame).UTF8String);
}
/* a page with no size of its own over a footer that has one: the page takes the rest, and what is in it is in sight */
static void pages(void) {
    NSStackView *k = [[NSStackView alloc] initWithFrame:NSMakeRect(0, 0, 700, 440)]; k.orientation = NSUserInterfaceLayoutOrientationVertical; k.spacing = 0;
    NSView *page = [NSView new], *foot = [NSView new], *in = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 700, 380)]; NSButton *b = [NSButton buttonWithTitle:@"x" target:nil action:nil]; b.translatesAutoresizingMaskIntoConstraints = NO; [in addSubview:b]; [b.centerXAnchor constraintEqualToAnchor:in.centerXAnchor].active = YES;
    [page addSubview:in]; [k addArrangedSubview:page]; [k addArrangedSubview:foot]; [foot.heightAnchor constraintEqualToConstant:60].active = YES; [foot.widthAnchor constraintEqualToConstant:100].active = YES; [k layoutSubtreeIfNeeded];
    CHECK(NSEqualRects(page.frame, NSMakeRect(0, 60, 700, 380)) && NSEqualRects(foot.frame, NSMakeRect(300, 0, 100, 60)) && NSEqualRects(in.frame, NSMakeRect(0, 0, 700, 380)), "a page over a footer: %s, %s, %s", NSStringFromRect(page.frame).UTF8String, NSStringFromRect(foot.frame).UTF8String, NSStringFromRect(in.frame).UTF8String);
}
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        own_layout(); pages();
        NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
        // 1. edges and a fixed height
        NSView *a = box(root);
        [NSLayoutConstraint activateConstraints:@[[a.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:10],
            [a.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-10], [a.topAnchor constraintEqualToAnchor:root.topAnchor constant:5],
            [a.heightAnchor constraintEqualToConstant:30]]];
        // 2. centered with a multiplier, chained above and below (a typical progress screen)
        NSProgressIndicator *bar = [NSProgressIndicator new]; bar.indeterminate = NO; bar.translatesAutoresizingMaskIntoConstraints = NO; [root addSubview:bar];
        NSTextField *title = [NSTextField labelWithString:@"Preparing shaders"]; title.font = [NSFont systemFontOfSize:22];
        title.translatesAutoresizingMaskIntoConstraints = NO; [root addSubview:title];
        NSStackView *row = [NSStackView stackViewWithViews:@[[NSTextField labelWithString:@"one"], [NSTextField labelWithString:@"two"]]];
        row.translatesAutoresizingMaskIntoConstraints = NO; [root addSubview:row];
        NSTextField *notice = [NSTextField wrappingLabelWithString:@"First-time shader compilation can take a long time. Please keep the app open. Later launches are usually faster."];
        notice.translatesAutoresizingMaskIntoConstraints = NO; [root addSubview:notice];
        [NSLayoutConstraint activateConstraints:@[
            [bar.centerXAnchor constraintEqualToAnchor:root.centerXAnchor], [bar.centerYAnchor constraintEqualToAnchor:root.centerYAnchor],
            [bar.widthAnchor constraintEqualToAnchor:root.widthAnchor multiplier:.6],
            [title.centerXAnchor constraintEqualToAnchor:root.centerXAnchor], [title.bottomAnchor constraintEqualToAnchor:bar.topAnchor constant:-24],
            [row.centerXAnchor constraintEqualToAnchor:root.centerXAnchor], [row.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:16],
            [notice.widthAnchor constraintEqualToAnchor:root.widthAnchor multiplier:.5],
            [notice.centerXAnchor constraintEqualToAnchor:root.centerXAnchor], [notice.topAnchor constraintEqualToAnchor:row.bottomAnchor constant:20]]];
        // 3. inequalities and priorities: wants a width of 1000 (low priority) but no more than the parent - 20
        NSView *c = box(root);
        NSLayoutConstraint *want = [c.widthAnchor constraintEqualToConstant:1000]; want.priority = NSLayoutPriorityDefaultLow;
        [NSLayoutConstraint activateConstraints:@[want, [c.widthAnchor constraintLessThanOrEqualToAnchor:root.widthAnchor constant:-20],
            [c.leftAnchor constraintEqualToAnchor:root.leftAnchor constant:10], [c.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
            [c.heightAnchor constraintGreaterThanOrEqualToConstant:12]]];
        // 4. chained siblings with an intrinsic size
        NSTextField *l = [NSTextField labelWithString:@"Label"]; l.translatesAutoresizingMaskIntoConstraints = NO; [root addSubview:l];
        NSView *d = box(root);
        [NSLayoutConstraint activateConstraints:@[[l.leftAnchor constraintEqualToAnchor:root.leftAnchor constant:20], [l.topAnchor constraintEqualToAnchor:a.bottomAnchor constant:8],
            [d.leadingAnchor constraintEqualToAnchor:l.trailingAnchor constant:8], [d.centerYAnchor constraintEqualToAnchor:l.centerYAnchor],
            [d.widthAnchor constraintEqualToConstant:40], [d.heightAnchor constraintEqualToAnchor:d.widthAnchor multiplier:0.5]]];

        [root layoutSubtreeIfNeeded];
        CHECK(eq(a.frame.origin.x, 10) && eq(a.frame.size.width, 380) && eq(a.frame.size.height, 30) && eq(NSMaxY(a.frame), 295), "edges %s", RS(a.frame));
        CHECK(eq(bar.frame.size.width, 240) && eq(NSMidX(bar.frame), 200) && eq(NSMidY(bar.frame), 150) && eq(bar.frame.size.height, 20), "center and multiplier %s", RS(bar.frame));
        NSSize ts = title.intrinsicContentSize;
        CHECK(eq(title.frame.origin.y, NSMaxY(bar.frame) + 24) && eq(title.frame.size.width, ts.width) && eq(title.frame.size.height, ts.height) &&
              eq(NSMidX(title.frame), 200), "title above the bar at its own size %s", RS(title.frame));
        CHECK(eq(NSMaxY(row.frame), bar.frame.origin.y - 16) && row.frame.size.width > 40 && eq(row.frame.size.height, row.fittingSize.height), "row (stack) below %s", RS(row.frame));
        CHECK(row.arrangedSubviews[1].frame.origin.x > row.arrangedSubviews[0].frame.size.width, "the stack places its views");
        CHECK(eq(notice.frame.size.width, 200) && notice.frame.size.height > 2 * ts.height * 0.5 && eq(NSMaxY(notice.frame), row.frame.origin.y - 20),
              "label wrapped to the given width %s", RS(notice.frame));
        CHECK(eq(c.frame.size.width, 380) && eq(c.frame.origin.y, 0) && c.frame.size.height >= 11.5, "inequality beats low priority %s", RS(c.frame));
        CHECK(eq(l.frame.origin.x, 20) && eq(NSMaxY(l.frame), a.frame.origin.y - 8) && eq(d.frame.origin.x, NSMaxX(l.frame) + 8) &&
              eq(d.frame.size.height, 20) && eq(NSMidY(d.frame), NSMidY(l.frame)), "chained siblings and ratio %s %s", RS(l.frame), RS(d.frame));
        // 5. resizing the parent solves again
        [root setFrameSize:NSMakeSize(600, 300)];
        [root layoutSubtreeIfNeeded];
        CHECK(eq(a.frame.size.width, 580) && eq(bar.frame.size.width, 360) && eq(NSMidX(bar.frame), 300), "after resizing %s %s", RS(a.frame), RS(bar.frame));

        // 6. flipped view: top is the origin
        NSView *host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        NSView *e = box(host);
        [NSLayoutConstraint activateConstraints:@[[e.topAnchor constraintEqualToAnchor:host.topAnchor constant:10], [e.leftAnchor constraintEqualToAnchor:host.leftAnchor],
            [e.widthAnchor constraintEqualToConstant:50], [e.heightAnchor constraintEqualToConstant:20]]];
        [host layoutSubtreeIfNeeded];
        CHECK(eq(e.frame.origin.y, 70) && eq(e.frame.size.height, 20), "top in a normal view %s", RS(e.frame));
        NSView *fl = [[Flip alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        NSView *e2 = box(fl);
        [NSLayoutConstraint activateConstraints:@[[e2.topAnchor constraintEqualToAnchor:fl.topAnchor constant:10], [e2.leftAnchor constraintEqualToAnchor:fl.leftAnchor],
            [e2.widthAnchor constraintEqualToConstant:50], [e2.heightAnchor constraintEqualToConstant:20]]];
        [fl layoutSubtreeIfNeeded];
        CHECK(eq(e2.frame.origin.y, 10) && eq(e2.frame.size.height, 20), "top in a flipped view %s", RS(e2.frame));

        // 7. a controls panel: the panel is placed by hand, its stack is pinned to its edges and top
        NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 960, 540)];
        NSView *panel = [NSView new];
        NSTextField *t1 = [NSTextField labelWithString:@"Controls"], *t2 = [NSTextField labelWithString:@"Frame rate"];
        NSStackView *stack = [NSStackView stackViewWithViews:@[t1, t2]];
        stack.orientation = NSUserInterfaceLayoutOrientationVertical; stack.alignment = NSLayoutAttributeLeading;
        stack.spacing = 10; stack.edgeInsets = NSEdgeInsetsMake(10, 12, 10, 12);
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [panel addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor], [stack.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor],
            [stack.topAnchor constraintEqualToAnchor:panel.topAnchor], [stack.widthAnchor constraintEqualToConstant:308]]];
        panel.frame = NSMakeRect(10, 10, 308, 400);
        [content addSubview:panel];
        [panel layoutSubtreeIfNeeded];
        CGFloat want_h = stack.fittingSize.height;
        CHECK(eq(stack.frame.size.width, 308) && eq(stack.frame.size.height, want_h) && eq(NSMaxY(stack.frame), 400) && want_h > 40, "panel stack %s (%g)", RS(stack.frame), want_h);
        panel.frame = NSMakeRect(10, 10, 308, NSHeight(stack.frame));
        [panel layoutSubtreeIfNeeded];
        CHECK(eq(stack.frame.origin.y, 0) && eq(stack.frame.size.height, want_h), "panel fitted to its stack %s", RS(stack.frame));
        CHECK(eq(t1.frame.origin.x, 12) && t2.frame.origin.y < t1.frame.origin.y, "the vertical stack places its labels %s %s", RS(t1.frame), RS(t2.frame));

        // 8. the size that fits a view's constraints, before it has any (Itsycal's settings: a box that hugs its labels, centered)
        {
        NSView *page = [NSView new], *hug = [NSView new]; NSTextField *l = [NSTextField labelWithString:@"Some label"];
        for (NSView *q in @[hug, l]) q.translatesAutoresizingMaskIntoConstraints = NO;
        [page addSubview:hug]; [hug addSubview:l];
        NSLayoutConstraint *thin = [hug.widthAnchor constraintEqualToConstant:0]; thin.priority = 1;
        [NSLayoutConstraint activateConstraints:@[[l.leadingAnchor constraintEqualToAnchor:hug.leadingAnchor], [l.trailingAnchor constraintLessThanOrEqualToAnchor:hug.trailingAnchor], thin,
            [l.topAnchor constraintEqualToAnchor:hug.topAnchor], [l.bottomAnchor constraintEqualToAnchor:hug.bottomAnchor],
            [hug.topAnchor constraintEqualToAnchor:page.topAnchor constant:25], [page.bottomAnchor constraintEqualToAnchor:hug.bottomAnchor constant:25],
            [hug.leadingAnchor constraintGreaterThanOrEqualToAnchor:page.leadingAnchor constant:25], [hug.centerXAnchor constraintEqualToAnchor:page.centerXAnchor]]];
        NSRect was = l.frame; NSSize fit = page.fittingSize, want = l.intrinsicContentSize;
        CHECK(eq(fit.height, want.height + 50) && fabs(fit.width - want.width - 50) < 1.5 && NSIsEmptyRect(page.frame) && NSEqualRects(l.frame, was), "fitting size %g x %g for a label of %g x %g", fit.width, fit.height, want.width, want.height);
        NSView *plain = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 30, 40)];
        CHECK(eq(plain.fittingSize.width, 30) && eq(plain.fittingSize.height, 40), "a view without constraints fits its frame");
        }
        // 9. priorities are an order, not weights: 251 keeps its size and 250 stretches; what is required beats everything
        {
        NSView *host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 100)];
        NSTextField *name = [NSTextField labelWithString:@"Name:"], *field = [NSTextField textFieldWithString:@""];
        for (NSView *q in @[name, field]) { q.translatesAutoresizingMaskIntoConstraints = NO; [host addSubview:q]; }
        [name setContentHuggingPriority:251 forOrientation:0];
        [NSLayoutConstraint activateConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"|-20-[name]-8-[field]-20-|" options:0 metrics:nil views:@{@"name": name, @"field": field}]];
        [NSLayoutConstraint activateConstraints:@[[field.topAnchor constraintEqualToAnchor:host.topAnchor constant:10], [name.firstBaselineAnchor constraintEqualToAnchor:field.firstBaselineAnchor]]];
        [host layoutSubtreeIfNeeded];
        CHECK(eq(name.frame.size.width, name.intrinsicContentSize.width) && eq(NSMaxX(field.frame), 380) && eq(field.frame.origin.x, NSMaxX(name.frame) + 8), "hugging 251 and 250: %s %s", RS(name.frame), RS(field.frame));
        CHECK(field.frame.size.height > name.frame.size.height + 3 && eq(NSMidY(name.frame), NSMidY(field.frame)), "one baseline for a label and a field: %s %s", RS(name.frame), RS(field.frame));
        // a guide with constraints of its own: a spacer as wide as another
        NSLayoutGuide *g1 = [NSLayoutGuide new], *g2 = [NSLayoutGuide new]; [host addLayoutGuide:g1]; [host addLayoutGuide:g2];
        NSView *m = box(host);
        [NSLayoutConstraint activateConstraints:@[[g1.leftAnchor constraintEqualToAnchor:host.leftAnchor], [m.leftAnchor constraintEqualToAnchor:g1.rightAnchor], [g2.leftAnchor constraintEqualToAnchor:m.rightAnchor],
            [g2.rightAnchor constraintEqualToAnchor:host.rightAnchor], [g1.widthAnchor constraintEqualToAnchor:g2.widthAnchor], [m.widthAnchor constraintEqualToConstant:100],
            [m.heightAnchor constraintEqualToConstant:10], [m.bottomAnchor constraintEqualToAnchor:host.bottomAnchor]]];
        // contradictions among required constraints: one gives, the rest hold
        NSView *odd = box(host);
        [NSLayoutConstraint activateConstraints:@[[odd.widthAnchor constraintEqualToConstant:50], [odd.widthAnchor constraintGreaterThanOrEqualToConstant:70], [odd.leftAnchor constraintEqualToAnchor:host.leftAnchor constant:5],
            [odd.heightAnchor constraintEqualToConstant:5], [odd.topAnchor constraintEqualToAnchor:host.topAnchor]]];
        [host layoutSubtreeIfNeeded];
        CHECK(eq(m.frame.origin.x, 150) && eq(g2.frame.origin.x, 250) && eq(g2.frame.size.width, 150) && host.layoutGuides.count == 2, "guides as spacers: %s %s", RS(m.frame), RS(g2.frame));
        CHECK(eq(odd.frame.origin.x, 5) && eq(odd.frame.size.height, 5) && (eq(odd.frame.size.width, 50) || eq(odd.frame.size.width, 70)), "a contradiction spoils nothing else: %s", RS(odd.frame));
        }
        // 10. stack views are part of the same system
        {
        NSView *host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 400)];
        NSTextField *a = [NSTextField labelWithString:@"Title"], *b = [NSTextField wrappingLabelWithString:@"A long text that has to be told how wide it may be before anybody knows how many lines it takes"];
        NSView *line = [NSView new]; [line.heightAnchor constraintEqualToConstant:3].active = YES;
        NSStackView *in = [NSStackView stackViewWithViews:@[a, line, b]], *out;
        in.orientation = NSUserInterfaceLayoutOrientationVertical; in.alignment = NSLayoutAttributeLeading; in.spacing = 6; in.distribution = NSStackViewDistributionFill;
        [line.widthAnchor constraintEqualToAnchor:in.widthAnchor].active = YES;
        NSView *icon = [NSView new]; [icon.widthAnchor constraintEqualToConstant:40].active = YES; [icon.heightAnchor constraintEqualToConstant:40].active = YES;
        out = [NSStackView stackViewWithViews:@[icon, in]]; out.alignment = NSLayoutAttributeTop; out.distribution = NSStackViewDistributionFill; out.edgeInsets = NSEdgeInsetsMake(5, 10, 5, 10);
        out.translatesAutoresizingMaskIntoConstraints = NO; [host addSubview:out];
        [NSLayoutConstraint activateConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"|[out]|" options:0 metrics:nil views:@{@"out": out}]];
        [out.topAnchor constraintEqualToAnchor:host.topAnchor].active = YES;
        [host layoutSubtreeIfNeeded];
        CHECK(eq(icon.frame.origin.x, 10) && eq(NSMaxY(icon.frame), out.frame.size.height - 5) && eq(in.frame.origin.x, 58) && eq(NSMaxX(in.frame), 290), "a stack in a stack: %s %s", RS(icon.frame), RS(in.frame));
        CHECK(eq(line.frame.size.width, in.frame.size.width) && eq(line.frame.size.height, 3), "a child's constraint to its stack: %s", RS(line.frame));
        CHECK(b.frame.size.width <= in.frame.size.width + 1 && b.frame.size.height > 2 * a.frame.size.height && eq(b.frame.origin.y, 0) && eq(in.frame.size.height, a.frame.size.height + 15 + b.frame.size.height), "text wrapped inside it: %s in %s", RS(b.frame), RS(in.frame));
        CGFloat tall = out.frame.size.height;
        b.hidden = YES; [host layoutSubtreeIfNeeded];
        CHECK(out.frame.size.height < tall - 10 && in.detachedViews.count == 1, "a hidden view leaves its stack: %g, was %g", out.frame.size.height, tall);

        NSMutableArray *v = [NSMutableArray array]; for (int i = 0; i < 3; i++) { NSView *q = [NSView new]; [q.widthAnchor constraintEqualToConstant:30].active = YES; [q.heightAnchor constraintEqualToConstant:10 + 10 * i].active = YES; [v addObject:q]; }
        NSStackView *row = [[NSStackView alloc] initWithFrame:NSMakeRect(0, 0, 300, 50)];
        [row addView:v[2] inGravity:NSStackViewGravityTrailing]; [row addView:v[0] inGravity:NSStackViewGravityLeading]; [row addView:v[1] inGravity:NSStackViewGravityCenter];
        [row layoutSubtreeIfNeeded];
        CHECK(row.distribution == NSStackViewDistributionGravityAreas && [row.arrangedSubviews isEqual:v] && eq([v[0] frame].origin.x, 0) && eq(NSMidX([v[1] frame]), 150) && eq(NSMaxX([v[2] frame]), 300) &&
              eq(NSMidY([v[0] frame]), 25), "gravity areas: %s %s %s", RS([v[0] frame]), RS([v[1] frame]), RS([v[2] frame]));
        row.distribution = NSStackViewDistributionEqualSpacing; [row setFrameSize:NSMakeSize(290, 50)]; row.needsLayout = YES; [row layoutSubtreeIfNeeded];
        CHECK(eq([v[1] frame].origin.x, 130) && eq([v[2] frame].origin.x, 260), "equal spacing: %s %s", RS([v[1] frame]), RS([v[2] frame]));
        CHECK(eq(row.fittingSize.width, 106) && eq(row.fittingSize.height, 30) && row.intrinsicContentSize.width < 0, "a stack's fitting size %g x %g", row.fittingSize.width, row.fittingSize.height);
        }
        // 11. a long form is laid out at once (a settings window has some 200 views)
        {
        NSStackView *form = [NSStackView stackViewWithViews:@[]]; form.orientation = NSUserInterfaceLayoutOrientationVertical; form.alignment = NSLayoutAttributeWidth;
        for (int i = 0; i < 70; i++) [form addArrangedSubview:[NSStackView stackViewWithViews:@[[NSTextField labelWithString:@"Some setting"], [NSTextField textFieldWithString:@"value"]]]];
        form.frame = NSMakeRect(0, 0, 400, 3000);
        NSDate *t0 = [NSDate date]; [form layoutSubtreeIfNeeded]; double took = -t0.timeIntervalSinceNow;
        if (getenv("SCION_TEST_TIMES")) printf("210 views: %.3f s\n", took);
        NSView *last = form.arrangedSubviews.lastObject;
        CHECK(took < 10 && eq(last.frame.size.width, 400) && last.subviews.count == 2 && last.subviews[1].frame.size.width >= 40, "a form of 210 views: %.2f s, the last one %s", took, RS(last.frame));
        }
    }
    printf(fails ? "AUTOLAYOUT FAIL (%d)\n" : "AUTOLAYOUT OK\n", fails);
    return fails != 0;
}
