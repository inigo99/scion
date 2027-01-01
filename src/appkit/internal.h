/* AppKit.dylib internals shared by its source files (guest, Objective-C MRC). */
#pragma once
#import <AppKit/AppKit.h>
#import <CoreVideo/CoreVideo.h>
#import <CoreText/CoreText.h>
#include "../uibridge.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <math.h>
#include <float.h>
#include <dispatch/dispatch.h>
void *objc_autoreleasePoolPush(void); void objc_autoreleasePoolPop(void *);

int64_t _scion_ui(int op, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e);
#define U(x) ((uint64_t)(uintptr_t)(x))
void mw_frame_trace(const char *format, ...) __attribute__((format(printf, 1, 2)));
static inline int64_t ui(int op, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e) { return _scion_ui(op, a, b, c, d, e); }

/* Coordinates: host pixels (top-left of the primary screen) <-> Cocoa points (bottom-left of the primary screen).
 * ponytail: global positions use the primary screen's scale; sizes use each window's own. Fine on one monitor or same-DPI
 * monitors; exact mixed-DPI placement would need per-monitor origins. */
CGFloat mw_scale0(void);      /* primary screen: points -> pixels */
@interface NSObject (MWBindingInfo) - (NSDictionary *)_mwInfoForBinding:(NSString *)b; @end   /* misc.m */
void mw_ask_trust(void);   /* others.m: may the app move other programs' windows? */
CGFloat mw_height0(void);     /* primary screen height in points */
void mw_screens_changed(void);

/* dragging.m, and the pasteboards */
@class NSDraggingSession;
id mw_swiftui_host(NSWindow *w);                         /* window.m: the SwiftUI view that fills the window, if one does */
NSString *mw_other_type(NSString *t);                    /* widgets.m: the older or the newer name of a pasteboard type */
NSPasteboardItem *mw_pasteboard_item(id writer, NSPasteboard *p); id mw_pasteboard_read(NSPasteboardItem *i, Class k, NSDictionary *options, NSPasteboard *p);
@interface NSPasteboardItem (MWDeclare) - (void)_mwDeclare:(NSString *)t; @end
BOOL mw_drag_rows(NSView *v, NSArray *writers, NSArray *frames, NSPasteboard *filled, NSEvent *e);   /* things of a list, with what they look like in it */
void mw_drag_event(NSWindow *w, NSPoint at, BOOL left);   /* UI_EV_DRAG */
void mw_drag_out_ended(uint32_t op);                     /* UI_EV_DRAG_END */
BOOL mw_drag_pending(void);                              /* runs the drag that the event began */
void mw_drag_draw(NSWindow *w, CGContextRef c);          /* what is dragged, over the window it is in */
NSDragOperation mw_drag_mask(NSView *v, NSInteger context);

void mw_app_activate(void);   /* starts the event pump (first window / NSApplication) */
NSWindow *mw_window_by_id(uint32_t id);
void mw_render_view_into(NSView *v, CGContextRef c, CAMetalLayer **metal);
void mw_window_event(NSWindow *w, const MwEvent *e);     /* resize, move, focus, close... */
void mw_menu_mark_dirty(void);
void mw_menu_sync(void);                                 /* sends the menu bar to the host if it changed */
void mw_menu_event(const MwEvent *e);
void mw_status_event(const MwEvent *e);
NSString *mw_status_report(void);                        /* statusbar.m: SCION_TEST_GUI */
void mw_status_test_click(int button);                   /* statusbar.m: SCION_TEST_CLICK */
NSRect mw_status_place(NSRect contentRect);              /* statusbar.m: a window opened from an icon stays on screen */
NSEvent *mw_run_event_monitors(NSEvent *e);              /* app.m: the local monitors (nil: swallowed); sets currentEvent */
BOOL mw_menu_has_key_equivalent(NSString *key, NSEventModifierFlags mods);
NSEvent *mw_event_from_host(const MwEvent *e, NSWindow *w);
void mw_tracking_update(NSWindow *w, NSEvent *e, BOOL exited);
void mw_event_set_area(NSEvent *e, NSTrackingArea *a);
void mw_windows_update(void);
NSMutableArray *g_windows_list(void);
void mw_get_last_mouse_delta(int32_t *dx, int32_t *dy);

/* drawing (draw.m, cgdraw.m) */
CGContextRef mw_cg(void);                                /* the current NSGraphicsContext's CGContext */
void _mwCGContextSetCTM(CGContextRef c, CGAffineTransform t); void _mwCGContextSetUnit(CGContextRef c, CGFloat u); BOOL _mwCGContextShaded(CGContextRef c);
void _mwCGContextClipToRectAligned(CGContextRef c, CGRect r); /* clip box rounded to device pixels (cheap) */
NSSize mw_text_size(NSString *s, NSFont *f);             /* points; one line per '\n' */
NSSize mw_text_size_wrapped(NSString *s, NSFont *f, CGFloat maxWidth);
NSString *mw_cut_lines(NSString *s, NSFont *f, CGFloat width, NSUInteger max);
void mw_font_metrics(NSFont *f, CGFloat *ascent, CGFloat *descent);
/* an alignment as archived (nibs) and as CoreText has it (1 right, 2 center) -> this architecture's NSTextAlignment */
static inline NSTextAlignment mw_alignment(NSInteger v) { return v == 1 ? NSTextAlignmentRight : v == 2 ? NSTextAlignmentCenter : (NSTextAlignment)v; }
static inline uint8_t mw_ct_alignment(NSTextAlignment a) { return a == NSTextAlignmentRight ? 1 : a == NSTextAlignmentCenter ? 2 : (uint8_t)a; }
CGFloat mw_text_width(NSString *s, NSFont *f);            /* one line, points */
/* one line, its baseline's left end at p (user space), upright, in col (NULL: the context's fill color) */
void mw_draw_text_line(CGContextRef c, NSString *s, NSFont *f, CGColorRef col, CGPoint p);
/* coretext.m: attributed strings, laid out with their runs and paragraph styles (r: top-left in flipped views) */
void mw_attr_draw(NSAttributedString *s, NSRect r, BOOL wrap);
NSSize mw_attr_size(NSAttributedString *s, CGFloat maxWidth);
/* a string's lines wrapped at a width (0: not wrapped); positions are from the text's top-left, y down */
@interface _MWTextLayout : NSObject { @public NSArray *lines; CGFloat *base, *x, height, width; NSUInteger length; BOOL trailing_newline; NSAttributedString *text; } @end
/* old: the layout before an edit, or nil: the lines of the paragraphs that are the same go to the new one, and it is not to be used any more. s is kept, and must not change */
_MWTextLayout *mw_text_layout(NSAttributedString *s, CGFloat width, _MWTextLayout *old);
void mw_text_layout_draw(_MWTextLayout *t, NSPoint topLeft);
NSRect mw_text_caret(_MWTextLayout *t, NSUInteger index, NSFont *emptyFont);
NSUInteger mw_text_index(_MWTextLayout *t, NSPoint p);
NSUInteger mw_text_vertical(_MWTextLayout *t, NSUInteger index, int dir, NSFont *f);
NSArray<NSValue *> *mw_text_rects(_MWTextLayout *t, NSRange r);
/* text in a rect of the current context: wraps unless lb truncates or clips; vcenter centers the block vertically */
void mw_draw_text_in(NSString *s, NSRect r, NSFont *f, NSColor *c, NSTextAlignment a, NSLineBreakMode lb, BOOL wrap, BOOL vcenter);
enum { kCGGradientDrawsBeforeStartLocation = 1, kCGGradientDrawsAfterEndLocation = 2 };
NSImageRep *mw_vector_rep(NSData *d, BOOL symbol, CGFloat pt);   /* svg.m: of a PDF or an SVG (nil: neither); symbol: an app's own SF Symbol, at pt points (0: 13) */
NSImage *mw_catalog_image(NSString *name, NSBundle *bundle);   /* assets.m: an image of a bundle's Assets.car (nil: main) */
void mw_draw_image(NSImage *i, NSRect r, NSColor *tint, CGFloat alpha); /* upright; tint: template images (nil: labelColor) */
BOOL mw_gl_render_window(NSWindow *w, NSView *root, CGFloat scale);
void mw_render_window(NSWindow *w);                      /* composites the views, presents (or overlays a CAMetalLayer) */
void mw_fill_round(NSRect r, CGFloat radius, NSColor *c);
BOOL mw_glass_on(void); NSColor *mw_glass_paper(void); BOOL mw_in_pill(NSView *v); void mw_glass_panel(NSRect r, CGFloat radius); void mw_glass(NSRect r, CGFloat radius, NSColor *tint, int look), mw_bezel(NSRect r, CGFloat radius, NSColor *fill, BOOL dyed, BOOL held), mw_glass_backdrop(CGContextRef c, NSRect r, CGFloat alpha);   /* glass.m */
void mw_stroke_round(NSRect r, CGFloat radius, CGFloat width, NSColor *c);
@interface NSGridCell (MWLayout) - (NSGridCell *)_mwMergeHead; - (void)_mwMergeInto:(NSGridCell *)h; @end
@interface NSGridView (MWLayout) - (NSArray *)_mwCells; - (void)_mwLinesHidden; - (NSLayoutGuide *)_mwGuide:(id)line; @end
@interface NSSplitView (MWLayout) - (NSSize)_mwLeast; - (void)_mwGrowWindow; @end
@interface NSBox (MWLayout) - (NSEdgeInsets)_mwInsets; @end
@interface NSStackView (MWLayout) - (NSArray *)_shown; - (NSStackViewGravity)_mwGravityOf:(NSView *)v; @end
BOOL mw_layer_shadow(CALayer *l, CGContextRef c, BOOL flipped);   /* sets the layer's shadow in c, if it has one */
void mw_clip_to_layer(CALayer *l, CGContextRef c);              /* layers.m: its mask */
void mw_draw_sublayers(CALayer *l, CGContextRef c, CGFloat alpha, BOOL flipped);
void mw_solve_layout(NSView *root);                     /* layout.m: Auto Layout for the subtree */
NSSize mw_least_size(NSView *root);
NSSize mw_fitting_size(NSView *root);                   /* ... the smallest size its constraints allow; its frame without any */
void mw_cache_display(NSView *v, NSRect r, NSBitmapImageRep *rep);
void mw_store_binding(id o, NSString *binding, id v); /* misc.m: a value the user chose, to the bound object (if any) */
NSMenuItem *mw_popup_choose(NSMenu *m, NSWindow *w, NSPoint p); /* menu.m: the chosen item (its action not performed) */
NSArray *mw_menu_items(NSMenu *m, MwMenuItem **items);  /* menu.m: m's visible items, depth first ([item, level] rows), and
                                                           as MwMenuItems with ids 1.. (calloc'd: free them) */

@interface NSBitmapImageRep (MWInternal)
- (instancetype)_mwInitWidth:(size_t)w height:(size_t)h;   /* RGBA premultiplied, zeroed */
- (CGContextRef)_mwNewCGContext;                          /* draws into the pixels; CTM in points */
@end
@interface NSImage (MWInternal)
- (NSString *)_mwSymbol; - (NSColor *)_mwSymbolColor; - (BOOL)_mwDrawsItself;
@end
@interface NSWindow (MWInternal)
- (uint32_t)_mwId;
- (uint64_t)_mwHwnd;
- (void)_mwHandleMouse:(NSEvent *)e;
- (NSMutableSet *)_mwInside;
- (void)_mwSetNeedsRender;
@end
@interface NSLayoutConstraint (MWInternal) - (void)_mwSetActiveFlag:(BOOL)a; @end
@interface NSTextField (MWInternal) - (void)_mwSetWraps:(BOOL)w; - (void)_mwBeginEditing; - (NSString *)_mwShownString; - (void)_mwDropEditor; @end
@interface NSTextView (MWInternal)   /* as a window's field editor: set up for whoever borrows it */
- (void)_mwEditorForSingleLine:(BOOL)single secure:(BOOL)secure alignment:(NSTextAlignment)a;
- (void)_mwMove:(NSUInteger)i extend:(BOOL)x; - (NSUInteger)_mwHead;
@end
@interface NSView (MWInternal)
- (void)_mwSetWindow:(NSWindow *)w;
- (void)_mwBackingChanged;
- (void)_mwDetachLayers;
- (void)_mwClearNeedsDisplay;
@end
@interface NSView (MWController) - (void)_mwSetController:(NSViewController *)c; - (void)_mwControllers:(NSMutableArray *)out shown:(BOOL)f; @end
@interface NSViewController (MWShown) - (instancetype)initWithCoder:(NSCoder *)c; - (void)_mwViewCame; - (BOOL)_mwShown; - (void)_mwSetShown:(BOOL)f; @end
@interface NSMenu (MWInternal)
- (void)_mwChanged;
@end
@interface CALayer (MWHost)
- (void)_mwSetHostWindow:(uint64_t)hwnd;
- (BOOL)_mwApart; - (void)_mwSetApart:(void (^)(void))changed; - (NSData *)_mwImageWidth:(NSUInteger *)w height:(NSUInteger *)h;   /* CAMetalLayer: see Metal.m */
- (void)_mwSetOverlay:(const void *)bgra width:(NSUInteger)w height:(NSUInteger)h; /* CAMetalLayer: views drawn over the Metal image */
@end
@interface NSRunLoop (MWRunLoop)
- (int)_pass; - (int)_passInMode:(NSString *)m;
- (NSTimeInterval)_nextTimer;
- (NSTimeInterval)_nextTimerInMode:(NSString *)m;
@end

/* nib.m */
NSView *mw_nib_init_view(NSView *self, NSCoder *c);
void mw_load_main_nib(void);
/* document.m */
id mw_document_controller_if_any(void);
void mw_open_launch_documents(void);
@interface NSWindow (MWRoot) - (NSView *)_mwRootView; - (NSView *)_mwContent; - (CGFloat)_mwStrip; - (BOOL)_mwTransparent; - (void)_mwSetTransparent:(BOOL)t; @end
@interface NSPopUpButton (MWOpen) - (void)_mwOpen; @end
@interface NSWindow (MWNoMenu) - (void)_mwSetNoMenu:(BOOL)f; - (void)_mwBringOnScreen; @end
@interface NSObject (MWKeyPress) - (BOOL)_mwKeyPress:(NSEvent *)e; @end   /* SwiftUI hosts (Engine.swift) */
@interface NSWindow (MWKeyViews) - (void)_mwSelectKeyView:(int)dir from:(NSResponder *)fr; @end
@interface NSTextView (MWSpell) - (void)_mwSpellSoon; - (void)_mwSpellMenu:(NSMenu *)m at:(NSUInteger)i; @end   /* spell.m */
void mw_heard(NSEvent *e);   /* session.m: a key or a click given to any program */
void mw_hotkey_event(uint32_t id, BOOL down);   /* session.m */
BOOL mw_dark(void);                              /* widgets.m: what is being drawn is dark */
NSColor *mw_dynamic_color(const CGFloat *light, const CGFloat *dark);
NSAppearance *mw_system_appearance(void);       /* app.m; for views of a program with no NSApp too */
void mw_appearance_changed(NSWindow *w);        /* app.m: of that window, NULL all */
void mw_drop_event(NSWindow *w, NSPoint at);    /* misc.m */
void mw_ax_update(void);                        /* access.m: tells the screen reader, if there is one */
void mw_ax_event(const MwEvent *e);
void mw_open_again(void);                       /* document.m: UI_EV_OPEN */
BOOL mw_has_status_item(void);                  /* statusbar.m: an icon in the menu bar */
BOOL mw_apple_event_url(NSString *url);         /* session.m: YES when the app has a handler for them */
BOOL mw_open_files(NSArray *paths);             /* document.m: NO when the app opens none */
void mw_metal_modes(NSView *root);   /* draw.m: which Metal views get the window itself, and which only their part of it */
/* gradients (cgdraw.m) */
typedef struct CGGradient *CGGradientRef; typedef uint32_t CGGradientDrawingOptions;
CGGradientRef CGGradientCreateWithColors(CGColorSpaceRef s, CFArrayRef colors, const CGFloat *at); void CGGradientRelease(CGGradientRef g);
void CGContextDrawLinearGradient(CGContextRef c, CGGradientRef g, CGPoint a, CGPoint b, CGGradientDrawingOptions o); void CGContextDrawRadialGradient(CGContextRef c, CGGradientRef g, CGPoint a, CGFloat ra, CGPoint b, CGFloat rb, CGGradientDrawingOptions o);
/* GIF files with all their frames (gif.m); draws the frames in order, so asking for them forwards is cheap */
@interface MWGif : NSObject
- (instancetype)initWithData:(NSData *)d; - (NSUInteger)count; - (NSInteger)loop; - (double)delayAt:(NSUInteger)i; - (NSBitmapImageRep *)frameAt:(NSUInteger)i;
@end
NSData *mw_gif_write(NSArray<NSBitmapImageRep *> *frames, NSArray<NSNumber *> *delays, NSInteger loop);
@interface NSScrollView (MWScrollers) - (void)_mwShowScrollers; @end
/* the strip of a window's toolbar (toolbar.m) */
@class NSToolbar;
@protocol MWToolbar - (void)_mwSetWindow:(NSWindow *)w; - (void)validateVisibleItems; @end
@interface _MWToolbarView : NSView + (CGFloat)heightFor:(NSToolbar *)t; - (void)show:(NSToolbar *)t; - (void)arrange; @end
BOOL mw_has_gpu_view(NSView *v);   /* (draw.m) */
/* a view in a table's selected row, and what a black or gray text is painted with there (table.m) */
BOOL mw_on_selection(NSView *v); NSColor *mw_selected_color(NSColor *c);
/* bindings (misc.m) */
void mw_store_binding(id o, NSString *b, id v); void mw_store_control(NSControl *c); BOOL mw_binding_continuous(id c);
BOOL mw_column_bound(id col); id mw_column_value(id col, id item); void mw_column_store(id col, id item, id v);
extern id const NSMultipleValuesMarker, NSNoSelectionMarker, NSNotApplicableMarker; BOOL NSIsControllerMarker(id o);
