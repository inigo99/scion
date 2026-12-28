/* svg.m — drawings kept as SVG: icons and an app's own symbols in an asset catalog. From the SVG 1.1 and 2 specifications: shapes, paths, groups,
 * transforms, colors, gradients, <use> and the classes of a <style>. Input is untrusted. ponytail: no text, masks, clips, filters, patterns or
 * embedded images; lengths are in units, whatever they say they are */
#import "internal.h"

@interface ScionSVGNode : NSObject { @public NSString *tag; NSMutableDictionary *at; NSMutableArray *kids; NSMutableString *text; ScionSVGNode *up; } @end
@implementation ScionSVGNode - (void)dealloc { [tag release]; [at release]; [kids release]; [text release]; [super dealloc]; } @end
@interface ScionSVG : NSObject <NSXMLParserDelegate> { @public ScionSVGNode *root, *top; NSMutableDictionary *ids, *classes; int depth; } @end
static CGMutablePathRef path_from(NSString *s);
@implementation ScionSVG
- (void)dealloc { [root release]; [ids release]; [classes release]; [super dealloc]; }
static void declare(NSMutableDictionary *into, NSString *css) {
    for (NSString *p in [css componentsSeparatedByString:@";"]) { NSRange r = [p rangeOfString:@":"]; if (!r.length) continue; NSCharacterSet *w = [NSCharacterSet whitespaceAndNewlineCharacterSet]; into[[[p substringToIndex:r.location] stringByTrimmingCharactersInSet:w]] = [[p substringFromIndex:r.location + 1] stringByTrimmingCharactersInSet:w]; }
}
- (void)parser:(NSXMLParser *)p didStartElement:(NSString *)n namespaceURI:(NSString *)u qualifiedName:(NSString *)q attributes:(NSDictionary *)a {
    ScionSVGNode *x = [[[ScionSVGNode alloc] init] autorelease]; NSRange c = [n rangeOfString:@":"]; x->tag = [(c.length ? [n substringFromIndex:c.location + 1] : n) copy]; x->at = [a mutableCopy]; x->kids = [[NSMutableArray alloc] init]; x->up = top;
    if (++depth > 200) { [p abortParsing]; return; } if (top) [top->kids addObject:x]; else if (!root) root = [x retain]; top = x; if (a[@"id"]) ids[a[@"id"]] = x;
}
- (void)parser:(NSXMLParser *)p foundCharacters:(NSString *)s { if (top && [top->tag isEqualToString:@"style"]) { if (!top->text) top->text = [[NSMutableString alloc] init]; [top->text appendString:s]; } }
- (void)parser:(NSXMLParser *)p foundCDATA:(NSData *)d { NSString *s = [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease]; if (s) [self parser:p foundCharacters:s]; }
- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)n namespaceURI:(NSString *)u qualifiedName:(NSString *)q {
    if (!top) return; depth--;
    if (top->text) for (NSString *rule in [top->text componentsSeparatedByString:@"}"]) {
        NSRange b = [rule rangeOfString:@"{"]; if (!b.length) continue;
        for (NSString *sel in [[rule substringToIndex:b.location] componentsSeparatedByString:@","]) { NSString *k = [sel stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]; if (![k hasPrefix:@"."]) continue; k = [k substringFromIndex:1]; NSMutableDictionary *d = classes[k] ?: (classes[k] = [NSMutableDictionary dictionary]); declare(d, [rule substringFromIndex:b.location + 1]); }
    }
    top = top->up;
}
@end
/* what a node says of itself: its style, its classes, then its attribute */
static NSString *said(ScionSVG *g, ScionSVGNode *n, NSString *k) {
    NSString *st = n->at[@"style"]; if (st) { NSMutableDictionary *d = [NSMutableDictionary dictionary]; declare(d, st); if (d[k]) return d[k]; }
    for (NSString *c in [n->at[@"class"] componentsSeparatedByString:@" "]) if (g->classes[c][k]) return g->classes[c][k]; return n->at[k];
}
typedef struct { const char *p; } Num;
static BOOL number(Num *s, CGFloat *v) { while (*s->p && (isspace((unsigned char)*s->p) || *s->p == ',')) s->p++; const char *q = s->p; if (!(isdigit((unsigned char)*q) || *q == '-' || *q == '+' || *q == '.')) return NO; char *e; *v = strtod(q, &e); if (e == q) return NO; s->p = e; return isfinite(*v); }
static BOOL flag(Num *s, CGFloat *v) { while (*s->p && (isspace((unsigned char)*s->p) || *s->p == ',')) s->p++; if (*s->p != '0' && *s->p != '1') return NO; *v = *s->p++ - '0'; return YES; }   /* (written without a space after it) */
static CGFloat len(NSString *s, CGFloat of, CGFloat dflt) { if (!s.length) return dflt; char *e; const char *p = s.UTF8String; CGFloat v = strtod(p, &e); return e == p || !isfinite(v) ? dflt : *e == '%' ? v / 100 * of : v; }
static int numbers(NSString *s, CGFloat *out, int max) { Num n = {s.UTF8String}; int k = 0; while (s && k < max && number(&n, out + k)) k++; return k; }
static CGAffineTransform transform(NSString *s) {
    CGAffineTransform t = CGAffineTransformIdentity; for (NSString *part in [s componentsSeparatedByString:@")"]) {
        NSRange b = [part rangeOfString:@"("]; if (!b.length) continue; NSString *k = [[part substringToIndex:b.location] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ,\n\t\r"]]; CGFloat v[6] = {0}; int n = numbers([part substringFromIndex:b.location + 1], v, 6); CGAffineTransform m = CGAffineTransformIdentity;
        if ([k isEqualToString:@"matrix"] && n == 6) m = CGAffineTransformMake(v[0], v[1], v[2], v[3], v[4], v[5]); else if ([k isEqualToString:@"translate"]) m = CGAffineTransformMakeTranslation(v[0], v[1]); else if ([k isEqualToString:@"scale"]) m = CGAffineTransformMakeScale(v[0], n > 1 ? v[1] : v[0]);
        else if ([k isEqualToString:@"rotate"]) { m = CGAffineTransformMakeRotation(v[0] * M_PI / 180); if (n > 2) m = CGAffineTransformConcat(CGAffineTransformConcat(CGAffineTransformMakeTranslation(-v[1], -v[2]), m), CGAffineTransformMakeTranslation(v[1], v[2])); }
        else if ([k isEqualToString:@"skewX"]) m = CGAffineTransformMake(1, 0, tan(v[0] * M_PI / 180), 1, 0, 0); else if ([k isEqualToString:@"skewY"]) m = CGAffineTransformMake(1, tan(v[0] * M_PI / 180), 0, 1, 0, 0);
        t = CGAffineTransformConcat(m, t);
    } return t;
}
static void arc(CGMutablePathRef p, CGPoint a, CGFloat rx, CGFloat ry, CGFloat turn, BOOL large, BOOL sweep, CGPoint b) {   /* SVG 1.1, appendix F.6 */
    rx = fabs(rx); ry = fabs(ry); if (rx == 0 || ry == 0) { CGPathAddLineToPoint(p, NULL, b.x, b.y); return; } if (a.x == b.x && a.y == b.y) return;
    CGFloat f = turn * M_PI / 180, cs = cos(f), sn = sin(f), dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2, x = cs * dx + sn * dy, y = -sn * dx + cs * dy, l = x * x / (rx * rx) + y * y / (ry * ry); if (l > 1) { rx *= sqrt(l); ry *= sqrt(l); }
    CGFloat q = rx * rx * y * y + ry * ry * x * x, k = q > 0 ? sqrt(MAX(0, (rx * rx * ry * ry - q) / q)) * (large == sweep ? -1 : 1) : 0, cx = k * rx * y / ry, cy = -k * ry * x / rx, mx = cs * cx - sn * cy + (a.x + b.x) / 2, my = sn * cx + cs * cy + (a.y + b.y) / 2;
    CGFloat t0 = atan2((y - cy) / ry, (x - cx) / rx), t1 = atan2((-y - cy) / ry, (-x - cx) / rx), d = t1 - t0; if (sweep && d < 0) d += 2 * M_PI; if (!sweep && d > 0) d -= 2 * M_PI;
    int n = (int)ceil(fabs(d) / (M_PI / 2) - 1e-9); if (n < 1) n = 1; CGFloat s = d / n, h = 4. / 3 * tan(s / 4); CGAffineTransform m = CGAffineTransformMake(cs * rx, sn * rx, -sn * ry, cs * ry, mx, my);
    for (int i = 0; i < n; i++) { CGFloat u = t0 + i * s, v = u + s; CGPathAddCurveToPoint(p, &m, cos(u) - h * sin(u), sin(u) + h * cos(u), cos(v) + h * sin(v), sin(v) - h * cos(v), cos(v), sin(v)); }
}
static CGMutablePathRef path_from(NSString *str) {
    CGMutablePathRef p = CGPathCreateMutable(); Num s = {str.UTF8String}; if (!s.p) return p; CGPoint c = {0, 0}, from = {0, 0}, ctl = {0, 0}; char k = 0, was = 0;
    for (;;) {
        while (*s.p && (isspace((unsigned char)*s.p) || *s.p == ',')) s.p++; if (!*s.p) break; if (isalpha((unsigned char)*s.p)) k = *s.p++; else if (!k || k == 'z' || k == 'Z') break;
        BOOL rel = k >= 'a'; char u = (char)toupper(k); CGPoint o = rel ? c : CGPointZero; CGFloat v[7]; int need = u == 'M' || u == 'L' || u == 'T' ? 2 : u == 'H' || u == 'V' ? 1 : u == 'C' ? 6 : u == 'S' || u == 'Q' ? 4 : u == 'A' ? 7 : 0;
        if (u == 'Z') { if (!CGPathIsEmpty(p)) CGPathCloseSubpath(p); c = from; was = 'Z'; continue; } if (!need) break;
        int i = 0; for (; i < need; i++) if (!(u == 'A' && (i == 3 || i == 4) ? flag(&s, v + i) : number(&s, v + i))) break; if (i < need) break; if (CGPathIsEmpty(p) && u != 'M') break; if (was == 'Z' && u != 'M') CGPathMoveToPoint(p, NULL, c.x, c.y);
        CGPoint e = c;
        if (u == 'M') { e = from = CGPointMake(o.x + v[0], o.y + v[1]); CGPathMoveToPoint(p, NULL, e.x, e.y); k = rel ? 'l' : 'L'; }
        else if (u == 'L' || u == 'H' || u == 'V') { if (u == 'L') e = CGPointMake(o.x + v[0], o.y + v[1]); else if (u == 'H') e.x = o.x + v[0]; else e.y = o.y + v[0]; CGPathAddLineToPoint(p, NULL, e.x, e.y); }
        else if (u == 'C' || u == 'S') { int j = u == 'C' ? 2 : 0; CGPoint a = j ? CGPointMake(o.x + v[0], o.y + v[1]) : was == 'C' || was == 'S' ? CGPointMake(2 * c.x - ctl.x, 2 * c.y - ctl.y) : c; ctl = CGPointMake(o.x + v[j], o.y + v[j + 1]); e = CGPointMake(o.x + v[j + 2], o.y + v[j + 3]); CGPathAddCurveToPoint(p, NULL, a.x, a.y, ctl.x, ctl.y, e.x, e.y); }
        else if (u == 'Q' || u == 'T') { int j = u == 'Q' ? 2 : 0; ctl = j ? CGPointMake(o.x + v[0], o.y + v[1]) : was == 'Q' || was == 'T' ? CGPointMake(2 * c.x - ctl.x, 2 * c.y - ctl.y) : c; e = CGPointMake(o.x + v[j], o.y + v[j + 1]); CGPathAddQuadCurveToPoint(p, NULL, ctl.x, ctl.y, e.x, e.y); }
        else { e = CGPointMake(o.x + v[5], o.y + v[6]); arc(p, c, v[0], v[1], v[2], v[3] != 0, v[4] != 0, e); }
        c = e; was = u;
    } return p;
}
static BOOL color(NSString *s, CGFloat *o) {
    static NSDictionary *names; if (!names) names = [@{@"black": @0x000000, @"white": @0xffffff, @"red": @0xff0000, @"green": @0x008000, @"blue": @0x0000ff, @"yellow": @0xffff00, @"gray": @0x808080, @"grey": @0x808080, @"orange": @0xffa500, @"purple": @0x800080, @"cyan": @0x00ffff, @"magenta": @0xff00ff, @"silver": @0xc0c0c0, @"lime": @0x00ff00, @"navy": @0x000080, @"teal": @0x008080, @"maroon": @0x800000, @"pink": @0xffc0cb, @"brown": @0xa52a2a, @"gold": @0xffd700, @"darkgray": @0xa9a9a9, @"lightgray": @0xd3d3d3} retain];   /* ponytail: the usual ones of 147 */
    s = [s lowercaseString]; o[0] = o[1] = o[2] = 0; if (!s || [s isEqualToString:@"none"] || [s isEqualToString:@"transparent"]) return NO; unsigned v = 0; NSNumber *n = names[s];
    if (n) v = n.unsignedIntValue; else if ([s hasPrefix:@"#"]) { char *e; const char *p = s.UTF8String + 1; v = (unsigned)strtoul(p, &e, 16); long k = e - p; if (k == 3) v = (v >> 8 & 15) * 0x110000 | (v >> 4 & 15) * 0x1100 | (v & 15) * 0x11; else if (k == 8) v >>= 8; }
    else if ([s hasPrefix:@"rgb"]) { NSRange b = [s rangeOfString:@"("]; NSArray *a = b.length ? [[s substringFromIndex:b.location + 1] componentsSeparatedByString:@","] : nil; for (NSUInteger i = 0; i < 3 && i < a.count; i++) o[i] = [a[i] rangeOfString:@"%"].length ? len(a[i], 1, 0) : len(a[i], 0, 0) / 255; return YES; }
    o[0] = (v >> 16 & 255) / 255.; o[1] = (v >> 8 & 255) / 255.; o[2] = (v & 255) / 255.; return YES;
}
static ScionSVGNode *ref(ScionSVG *g, NSString *s) { NSRange h = [s rangeOfString:@"#"]; if (!h.length) return nil; s = [s substringFromIndex:h.location + 1]; return g->ids[[s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" )'\""]]]; }
static NSString *link_of(ScionSVGNode *n) { return n->at[@"href"] ?: n->at[@"xlink:href"]; }
static NSString *grad(ScionSVG *g, ScionSVGNode *n, NSString *k) { for (int i = 0; n && i < 10; i++, n = ref(g, link_of(n))) if (n->at[k]) return n->at[k]; return nil; }
static void gradient(ScionSVG *g, ScionSVGNode *n, CGPathRef p, CGContextRef c) {   /* over the clip */
    ScionSVGNode *w = n; for (int i = 0; w && !w->kids.count && i < 10; i++) w = ref(g, link_of(w)); NSMutableArray *k = [NSMutableArray array]; CGFloat at[64], last = 0; int m = 0;
    for (ScionSVGNode *s in w ? w->kids : nil) { if (![s->tag isEqualToString:@"stop"] || m >= 64) continue; CGFloat o[3]; color(said(g, s, @"stop-color") ?: @"black", o); last = MAX(last, MIN(1, len(s->at[@"offset"], 1, 0))); at[m++] = last; [k addObject:(id)[NSColor colorWithSRGBRed:o[0] green:o[1] blue:o[2] alpha:len(said(g, s, @"stop-opacity"), 1, 1)].CGColor]; }
    if (!m) return; if (m == 1) { [k addObject:k[0]]; at[1] = 1; }
    BOOL user = [grad(g, n, @"gradientUnits") isEqualToString:@"userSpaceOnUse"]; CGRect b = CGPathGetBoundingBox(p); if (!user) { CGContextTranslateCTM(c, b.origin.x, b.origin.y); CGContextScaleCTM(c, b.size.width, b.size.height); } CGFloat u = 1; CGContextConcatCTM(c, transform(grad(g, n, @"gradientTransform")));
    CGGradientRef r = CGGradientCreateWithColors(NULL, (CFArrayRef)k, at); CGGradientDrawingOptions all = kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation;
#define V(key, d) len(grad(g, n, key), u, d)
    if ([n->tag isEqualToString:@"linearGradient"]) CGContextDrawLinearGradient(c, r, CGPointMake(V(@"x1", 0), V(@"y1", 0)), CGPointMake(V(@"x2", 1), V(@"y2", 0)), all);
    else { CGPoint o = CGPointMake(V(@"cx", .5), V(@"cy", .5)); CGContextDrawRadialGradient(c, r, CGPointMake(V(@"fx", o.x), V(@"fy", o.y)), 0, o, V(@"r", .5), all); }
#undef V
    CGGradientRelease(r);
}
typedef struct { NSString *fill, *stroke, *rule, *cap, *join, *dash, *cur; CGFloat width, miter, fa, sa, a; } Look;
static CGPathRef shape(ScionSVGNode *n) {   /* the caller's */
#define N(k) len(n->at[k], 0, 0)
    NSString *t = n->tag; if ([t isEqualToString:@"path"]) return path_from(n->at[@"d"]); CGMutablePathRef p = CGPathCreateMutable();
    if ([t isEqualToString:@"rect"]) { CGFloat w = N(@"width"), h = N(@"height"), rx = len(n->at[@"rx"], 0, -1), ry = len(n->at[@"ry"], 0, -1); if (rx < 0) rx = MAX(0, ry); if (ry < 0) ry = rx; if (w > 0 && h > 0) { if (rx > 0) CGPathAddRoundedRect(p, NULL, CGRectMake(N(@"x"), N(@"y"), w, h), MIN(rx, w / 2), MIN(ry, h / 2)); else CGPathAddRect(p, NULL, CGRectMake(N(@"x"), N(@"y"), w, h)); } }
    else if ([t isEqualToString:@"circle"] || [t isEqualToString:@"ellipse"]) { CGFloat rx = N(@"r"), ry = rx; if ([t isEqualToString:@"ellipse"]) { rx = N(@"rx"); ry = N(@"ry"); } if (rx > 0 && ry > 0) CGPathAddEllipseInRect(p, NULL, CGRectMake(N(@"cx") - rx, N(@"cy") - ry, 2 * rx, 2 * ry)); }
    else if ([t isEqualToString:@"line"]) { CGPathMoveToPoint(p, NULL, N(@"x1"), N(@"y1")); CGPathAddLineToPoint(p, NULL, N(@"x2"), N(@"y2")); }
    else if ([t isEqualToString:@"polyline"] || [t isEqualToString:@"polygon"]) { Num s = {[n->at[@"points"] UTF8String]}; CGFloat x, y; if (s.p) while (number(&s, &x) && number(&s, &y)) CGPathIsEmpty(p) ? CGPathMoveToPoint(p, NULL, x, y) : CGPathAddLineToPoint(p, NULL, x, y); if ([t isEqualToString:@"polygon"] && !CGPathIsEmpty(p)) CGPathCloseSubpath(p); }
    else { CGPathRelease(p); return NULL; } return p;
#undef N
}
/* draws a node, or with a path adds its outline there */
static void draw(ScionSVG *g, ScionSVGNode *n, CGContextRef c, Look k, CGMutablePathRef into, CGAffineTransform m, int depth, int *left) {
    if (depth > 60 || --*left < 0 || [@[@"defs", @"symbol", @"clipPath", @"mask", @"linearGradient", @"radialGradient", @"pattern", @"style", @"marker", @"metadata", @"title", @"desc", @"text"] containsObject:n->tag] || [said(g, n, @"display") isEqualToString:@"none"] || [said(g, n, @"visibility") isEqualToString:@"hidden"]) return;
#define TAKE(f, key) do { NSString *v = said(g, n, key); if (v && ![v isEqualToString:@"inherit"]) k.f = v; } while (0)
#define TAKEN(f, key) k.f = len(said(g, n, key), 1, k.f)
    TAKE(cur, @"color"); TAKE(fill, @"fill"); TAKE(stroke, @"stroke"); TAKE(rule, @"fill-rule"); TAKE(cap, @"stroke-linecap"); TAKE(join, @"stroke-linejoin"); TAKE(dash, @"stroke-dasharray"); TAKEN(width, @"stroke-width"); TAKEN(miter, @"stroke-miterlimit"); TAKEN(fa, @"fill-opacity"); TAKEN(sa, @"stroke-opacity"); k.a *= len(said(g, n, @"opacity"), 1, 1);
    CGAffineTransform t = transform(n->at[@"transform"]); BOOL use = [n->tag isEqualToString:@"use"]; if (use) t = CGAffineTransformConcat(CGAffineTransformMakeTranslation(len(n->at[@"x"], 0, 0), len(n->at[@"y"], 0, 0)), t);
    m = CGAffineTransformConcat(t, m); if (c) { CGContextSaveGState(c); CGContextConcatCTM(c, t); }
    if (use) { ScionSVGNode *r = ref(g, link_of(n)); if (r && [r->tag isEqualToString:@"symbol"]) { for (id x in r->kids) draw(g, x, c, k, into, m, depth + 1, left); } else if (r) draw(g, r, c, k, into, m, depth + 1, left); }
    CGPathRef p = shape(n);
    if (p && into) CGPathAddPath(into, &m, p);
    else if (p && !CGPathIsEmpty(p)) {
        CGFloat o[3]; BOOL eo = [k.rule isEqualToString:@"evenodd"]; ScionSVGNode *gr = [k.fill hasPrefix:@"url("] ? ref(g, k.fill) : nil; NSString *fill = [k.fill isEqualToString:@"currentColor"] ? k.cur : k.fill, *line = [k.stroke isEqualToString:@"currentColor"] ? k.cur : k.stroke;
        if (gr) { CGContextSaveGState(c); CGContextAddPath(c, p); eo ? CGContextEOClip(c) : CGContextClip(c); CGContextSetAlpha(c, k.a * k.fa); gradient(g, gr, p, c); CGContextRestoreGState(c); }
        else if (color(fill, o)) { CGContextSetRGBFillColor(c, o[0], o[1], o[2], k.a * k.fa); CGContextAddPath(c, p); eo ? CGContextEOFillPath(c) : CGContextFillPath(c); }
        if ([line hasPrefix:@"url("]) { ScionSVGNode *s = ref(g, line); line = s && s->kids.count ? said(g, s->kids[0], @"stop-color") : nil; }   /* ponytail: a line in the first color of its gradient */
        if (k.width > 0 && color(line, o)) {
            CGContextSetRGBStrokeColor(c, o[0], o[1], o[2], k.a * k.sa); CGContextSetLineWidth(c, k.width); CGContextSetMiterLimit(c, k.miter); CGContextSetLineCap(c, [k.cap isEqualToString:@"round"] ? kCGLineCapRound : [k.cap isEqualToString:@"square"] ? kCGLineCapSquare : kCGLineCapButt); CGContextSetLineJoin(c, [k.join isEqualToString:@"round"] ? kCGLineJoinRound : [k.join isEqualToString:@"bevel"] ? kCGLineJoinBevel : kCGLineJoinMiter);
            CGFloat d[16], sum = 0; int q = numbers(k.dash, d, 16); for (int i = 0; i < q; i++) sum += d[i]; CGContextSetLineDash(c, 0, d, sum > 0 ? (size_t)q : 0); CGContextAddPath(c, p); CGContextStrokePath(c);
        }
    }
    if (p) CGPathRelease(p); if (!use) for (id x in n->kids) draw(g, x, c, k, into, m, depth + 1, left); if (c) CGContextRestoreGState(c);
}
static const Look PLAIN = {@"black", nil, nil, nil, nil, nil, @"black", 1, 4, 1, 1, 1};

@interface _NSSVGImageRep : NSImageRep { ScionSVG *_g; CGRect _box; ScionSVGNode *_only; CGAffineTransform _place; } @end
@implementation _NSSVGImageRep
/* symbol: a template of SF Symbols, with a group for each weight and size; the regular one of medium size is drawn, at 13 points unless said */
- (instancetype)initWithData:(NSData *)d symbol:(BOOL)symbol points:(CGFloat)pt {
    if (!(self = [super init])) return nil; const char *b = d.bytes; if (d.length < 11 || !memmem(b, MIN(d.length, 4096u), "<svg", 4)) { [self release]; return nil; }
    @autoreleasepool { _g = [[ScionSVG alloc] init]; _g->ids = [[NSMutableDictionary alloc] init]; _g->classes = [[NSMutableDictionary alloc] init]; NSXMLParser *p = [[[NSXMLParser alloc] initWithData:d] autorelease]; p.delegate = _g; [p parse]; }
    ScionSVGNode *r = _g->root; if (!r || ![r->tag isEqualToString:@"svg"]) { [self release]; return nil; }
    CGFloat v[4]; BOOL has = numbers(r->at[@"viewBox"], v, 4) == 4 && v[2] > 0 && v[3] > 0; _box = has ? CGRectMake(v[0], v[1], v[2], v[3]) : CGRectMake(0, 0, len(r->at[@"width"], 0, 0), len(r->at[@"height"], 0, 0)); NSSize s = NSMakeSize(len(r->at[@"width"], _box.size.width, _box.size.width), len(r->at[@"height"], _box.size.height, _box.size.height)); _place = CGAffineTransformIdentity;
    if (symbol) {
        for (NSString *k in @[@"Regular-M", @"Regular-S", @"Regular-L", @"Medium-M", @"Black-M"]) if (!_only) _only = _g->ids[k];
        if (_only) { CGMutablePathRef p = CGPathCreateMutable(); int left = 100000; draw(_g, _only, NULL, PLAIN, p, CGAffineTransformIdentity, 0, &left); _box = CGPathGetBoundingBox(p); CGPathRelease(p); s = NSMakeSize(ceil(_box.size.width * (pt ?: 13) / 100), ceil(_box.size.height * (pt ?: 13) / 100)); }
    }
    if (s.width <= 0 || s.height <= 0 || _box.size.width <= 0 || _box.size.height <= 0 || s.width > 1e5 || s.height > 1e5) { [self release]; return nil; }
    self.size = s; self.pixelsWide = lround(s.width); self.pixelsHigh = lround(s.height); return self;
}
- (instancetype)initWithData:(NSData *)d { return [self initWithData:d symbol:NO points:0]; }
- (void)dealloc { [_g release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (BOOL)draw {   /* y goes down in an SVG; as much as fits, in the middle */
    CGContextRef c = mw_cg(); if (!c) return NO; NSSize s = self.size; CGFloat k = MIN(s.width / _box.size.width, s.height / _box.size.height); int left = 100000;
    CGContextSaveGState(c); CGContextTranslateCTM(c, (s.width - _box.size.width * k) / 2, s.height - (s.height - _box.size.height * k) / 2); CGContextScaleCTM(c, k, -k); CGContextTranslateCTM(c, -_box.origin.x, -_box.origin.y);
    if (!_only) CGContextClipToRect(c, _box); @autoreleasepool { draw(_g, _only ?: _g->root, c, PLAIN, NULL, CGAffineTransformIdentity, 0, &left); } CGContextRestoreGState(c); return YES;
}
@end
NSImageRep *mw_vector_rep(NSData *d, BOOL symbol, CGFloat pt) {
    if (d.length > 4 && memmem(d.bytes, MIN(d.length, 1024u), "%PDF-", 5)) return [[[NSClassFromString(@"NSPDFImageRep") alloc] initWithData:d] autorelease];
    return [[[_NSSVGImageRep alloc] initWithData:d symbol:symbol points:pt] autorelease];
}
