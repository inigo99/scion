/* richtext.m — text with its looks from and to RTF and HTML, for NSAttributedString, and the About panel, which shows an app's Credits.rtf or .html.
 * RTF: fonts, sizes, bold, italic, lines under and through, colors, paragraphs, links, lists as they were written; not tables' grids or pictures.
 * HTML: the tags of text, style attributes and simple rules of a style sheet (a tag, a class or both); no boxes, tables' grids, pictures or scripts. */
#import "internal.h"
#include <string.h>
#include <stdlib.h>
#include <ctype.h>
#include <math.h>

/* ---------------- how a stretch of text looks */
typedef struct { BOOL b, i, u, st, code, pre, hide; CGFloat size; int sup, align, list; uint32_t fg, bg; BOOL hasfg, hasbg; CGFloat li, fi, ri, sb, sa, lh; NSString *font, *link; } Look;   /* (the strings live in the reader's pool) */
static NSColor *color_of(uint32_t c) { return [NSColor colorWithSRGBRed:(c >> 16 & 255) / 255. green:(c >> 8 & 255) / 255. blue:(c & 255) / 255. alpha:1]; }
static NSFont *font_of(const Look *l, NSMutableDictionary *kept) {
    NSString *k = [NSString stringWithFormat:@"%@ %g %d%d", l->font, l->size, l->b, l->i]; NSFont *f = kept[k]; if (f) return f; CGFloat z = l->sup ? l->size * .75 : l->size;
    f = [NSFont fontWithName:l->font size:z] ?: [NSFont systemFontOfSize:z]; NSFontManager *m = [NSFontManager sharedFontManager];
    if (l->b) f = [m convertFont:f toHaveTrait:NSBoldFontMask] ?: f; if (l->i) f = [m convertFont:f toHaveTrait:NSItalicFontMask] ?: f; kept[k] = f; return f;
}
static NSDictionary *attrs(const Look *l, NSMutableDictionary *kept) {
    NSMutableDictionary *a = [NSMutableDictionary dictionary]; a[NSFontAttributeName] = font_of(l, kept);
    if (l->hasfg) a[NSForegroundColorAttributeName] = color_of(l->fg); if (l->hasbg) a[NSBackgroundColorAttributeName] = color_of(l->bg); if (l->u) a[NSUnderlineStyleAttributeName] = @1; if (l->st) a[NSStrikethroughStyleAttributeName] = @1;
    if (l->sup) { a[NSSuperscriptAttributeName] = @(l->sup); a[NSBaselineOffsetAttributeName] = @(l->sup * l->size * .33); }
    if (l->link.length) { NSURL *u = [NSURL URLWithString:l->link]; a[NSLinkAttributeName] = u ?: (id)l->link; if (!l->hasfg) a[NSForegroundColorAttributeName] = [NSColor linkColor]; }
    if (l->align || l->li || l->fi || l->ri || l->sb || l->sa || l->lh) { NSMutableParagraphStyle *p = [[[NSMutableParagraphStyle alloc] init] autorelease]; static const NSTextAlignment al[] = {NSTextAlignmentLeft, NSTextAlignmentCenter, NSTextAlignmentRight, NSTextAlignmentJustified}; p.alignment = al[l->align]; p.headIndent = l->li; p.firstLineHeadIndent = fmax(0, l->li + l->fi); if (l->ri) p.tailIndent = -l->ri; p.paragraphSpacingBefore = l->sb; p.paragraphSpacing = l->sa; if (l->lh) p.lineHeightMultiple = l->lh; a[NSParagraphStyleAttributeName] = p; }
    return a;
}

/* ---------------- RTF, read */
enum { D_TEXT, D_SKIP, D_FONTS, D_COLORS, D_INST };
typedef struct { Look l; int dest, uc, font; } Group;
static NSStringEncoding code_page(int n) { static const int t[][2] = {{1250, 15}, {1251, 11}, {1253, 13}, {1254, 14}, {10000, 30}, {65001, 4}}; for (int i = 0; i < 6; i++) if (t[i][0] == n) return (NSStringEncoding)t[i][1]; return NSWindowsCP1252StringEncoding; }
static NSAttributedString *read_rtf(NSData *d) {
    const char *p = d.bytes, *end = p + d.length; while (p < end && isspace((unsigned char)*p)) p++; if (end - p < 6 || memcmp(p, "{\\rtf", 5)) return nil;
    NSMutableAttributedString *out = [[[NSMutableAttributedString alloc] init] autorelease]; NSMutableDictionary *fonts = [NSMutableDictionary dictionary], *enc = [NSMutableDictionary dictionary], *kept = [NSMutableDictionary dictionary]; NSMutableArray *links = [NSMutableArray array];
    uint32_t *cols = NULL; int ncol = 0; uint32_t rgb = 0; BOOL some = NO; NSMutableData *raw = [NSMutableData data]; NSMutableString *wide = [NSMutableString string], *inst = [NSMutableString string]; NSMutableData *name = [NSMutableData data];
    int cap = 64, top = 0, skip = 0, page = 1252; Group *g = calloc((size_t)cap, sizeof *g); g[0].l.size = 12; g[0].l.font = @"Helvetica"; g[0].uc = 1;
    #define TOP g[top]
    #define BYTES() do { if (raw.length) { NSNumber *e = enc[@(TOP.font)]; NSString *s = [[[NSString alloc] initWithData:raw encoding:e ? e.unsignedIntegerValue : code_page(page)] autorelease] ?: [[[NSString alloc] initWithData:raw encoding:NSISOLatin1StringEncoding] autorelease]; if (s) [wide appendString:s]; raw.length = 0; } } while (0)
    #define FLUSH() do { BYTES(); if (wide.length) { if (!TOP.l.hide) [out appendAttributedString:[[[NSAttributedString alloc] initWithString:wide attributes:attrs(&TOP.l, kept)] autorelease]]; [wide setString:@""]; } } while (0)
    #define ADD(s) do { BYTES(); [wide appendString:(s)]; } while (0)
    while (p < end) @autoreleasepool {
        char c = *p++;
        if (c == '{') { if (TOP.dest == D_TEXT) FLUSH(); if (top + 1 >= 2000) break; if (top + 1 == cap) { g = realloc(g, (size_t)(cap *= 2) * sizeof *g); } g[top + 1] = g[top]; top++; skip = 0; continue; }
        if (c == '}') {
            if (TOP.dest == D_TEXT) FLUSH(); if (!top) break; if (TOP.dest == D_INST && g[top - 1].dest != D_INST) { NSRange r = [inst rangeOfString:@"HYPERLINK"]; if (r.length) { NSArray *q = [[inst substringFromIndex:NSMaxRange(r)] componentsSeparatedByString:@"\""]; NSString *u = q.count > 1 ? q[1] : [q[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]; [links addObject:u]; g[top - 1].l.link = links.lastObject; } [inst setString:@""]; }
            top--; skip = 0; continue;
        }
        if (c == '\r' || c == '\n') continue;
        if (c != '\\') { if (skip > 0) { skip--; continue; }
            switch (TOP.dest) { case D_TEXT: [raw appendBytes:&c length:1]; break; case D_INST: [inst appendFormat:@"%c", c]; break;
            case D_FONTS: if (c == ';') { NSString *n = [[[NSString alloc] initWithData:name encoding:NSWindowsCP1252StringEncoding] autorelease]; n = [n stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]; if (n.length) fonts[@(TOP.font)] = n; name.length = 0; } else [name appendBytes:&c length:1]; break;
            case D_COLORS: if (c == ';') { cols = realloc(cols, (size_t)(ncol + 1) * sizeof *cols); cols[ncol++] = some ? rgb | 1u << 24 : 0; rgb = 0; some = NO; } break; default: break; }
            continue; }
        if (p >= end) break; c = *p;
        if (c == '\'') { int v = 0; p++; for (int i = 0; i < 2 && p < end && isxdigit((unsigned char)*p); i++, p++) v = v * 16 + (isdigit((unsigned char)*p) ? *p - '0' : (*p | 32) - 'a' + 10); if (skip > 0) { skip--; continue; } char b = (char)v; if (TOP.dest == D_TEXT) [raw appendBytes:&b length:1]; else if (TOP.dest == D_FONTS) [name appendBytes:&b length:1]; continue; }
        if (!isalpha((unsigned char)c)) { p++; if (c == '*') TOP.dest = TOP.dest == D_TEXT ? D_SKIP - 100 : TOP.dest; else if (TOP.dest == D_TEXT) { if (c == '~') ADD(@"\u00a0"); else if (c == '_') ADD(@"\u2011"); else if (c == '\n' || c == '\r') ADD(@"\n"); else if (c != '-') [raw appendBytes:&c length:1]; } else if (TOP.dest == D_INST) [inst appendFormat:@"%c", c]; continue; }
        char w[33]; int n = 0; while (p < end && isalpha((unsigned char)*p)) { if (n < 32) w[n++] = *p; p++; } w[n] = 0; BOOL has = NO, neg = NO; long v = 0; if (p + 1 < end && *p == '-' && isdigit((unsigned char)p[1])) { neg = YES; p++; } while (p < end && isdigit((unsigned char)*p)) { if (v < 100000000) v = v * 10 + *p - '0'; has = YES; p++; } if (neg) v = -v; if (p < end && *p == ' ') p++;
        #define IS(s) (!strcmp(w, s))
        BOOL star = TOP.dest == D_SKIP - 100; if (star) TOP.dest = IS("fldinst") ? D_INST : D_SKIP;
        if (IS("bin")) { p += v > 0 && v <= end - p ? v : 0; continue; }
        if (IS("fonttbl")) { TOP.dest = D_FONTS; name.length = 0; continue; } if (IS("colortbl")) { TOP.dest = D_COLORS; continue; } if (IS("fldinst")) { TOP.dest = D_INST; continue; }
        static const char *const not[] = {"stylesheet", "info", "pict", "header", "footer", "headerl", "headerr", "footerl", "footerr", "footnote", "NeXTGraphic", "object", "xe", "tc", "listtable", "generator", 0}; for (int i = 0; not[i]; i++) if (IS(not[i])) TOP.dest = D_SKIP;
        if (IS("ansicpg")) { page = (int)v; continue; } if (IS("mac")) { page = 10000; continue; } if (IS("uc")) { TOP.uc = (int)v; continue; }
        if (TOP.dest == D_COLORS) { if (IS("red")) rgb = (rgb & 0x00FFFF) | (uint32_t)(v & 255) << 16, some = YES; else if (IS("green")) rgb = (rgb & 0xFF00FF) | (uint32_t)(v & 255) << 8, some = YES; else if (IS("blue")) rgb = (rgb & 0xFFFF00) | (uint32_t)(v & 255), some = YES; continue; }
        if (TOP.dest == D_FONTS) { if (IS("f")) TOP.font = (int)v; else if (IS("fcharset")) { int cs = v == 204 ? 1251 : v == 238 ? 1250 : v == 161 ? 1253 : v == 162 ? 1254 : v == 77 ? 10000 : 0; if (cs) enc[@(TOP.font)] = @(code_page(cs)); } continue; }
        if (TOP.dest != D_TEXT) continue;
        if (IS("u")) { unichar u = (unichar)(v < 0 ? v + 65536 : v); ADD(([NSString stringWithCharacters:&u length:1])); skip = TOP.uc; continue; }
        if (IS("par") || IS("sect") || IS("row")) { ADD(@"\n"); FLUSH(); continue; } if (IS("line")) { ADD(@"\u2028"); continue; } if (IS("page")) { ADD(@"\f"); continue; } if (IS("tab") || IS("cell")) { ADD(@"\t"); continue; }
        static const struct { const char *w; unichar c; } ch[] = {{"emdash", 0x2014}, {"endash", 0x2013}, {"bullet", 0x2022}, {"lquote", 0x2018}, {"rquote", 0x2019}, {"ldblquote", 0x201C}, {"rdblquote", 0x201D}, {"emspace", 0x2003}, {"enspace", 0x2002}, {0, 0}}; BOOL done = NO;
        for (int i = 0; ch[i].w; i++) if (IS(ch[i].w)) { ADD(([NSString stringWithCharacters:&ch[i].c length:1])); done = YES; } if (done) continue;
        FLUSH(); Look *l = &TOP.l; BOOL on = !has || v != 0;
        if (IS("b")) l->b = on; else if (IS("i")) l->i = on; else if (IS("ul") || IS("uld") || IS("uldb") || IS("ulw")) l->u = on; else if (IS("ulnone")) l->u = NO; else if (IS("strike") || IS("striked")) l->st = on; else if (IS("v")) l->hide = on;
        else if (IS("fs")) l->size = v > 0 ? v / 2. : 12; else if (IS("f")) { TOP.font = (int)v; l->font = fonts[@(v)] ?: @"Helvetica"; } else if (IS("super")) l->sup = 1; else if (IS("sub")) l->sup = -1; else if (IS("nosupersub")) l->sup = 0;
        else if (IS("cf")) { l->hasfg = v > 0 && v < ncol && cols[v] >> 24; if (l->hasfg) l->fg = cols[v] & 0xFFFFFF; } else if (IS("cb") || IS("highlight") || IS("chcbpat")) { l->hasbg = v > 0 && v < ncol && cols[v] >> 24; if (l->hasbg) l->bg = cols[v] & 0xFFFFFF; }
        else if (IS("plain")) { NSString *u = l->link; int al = l->align; CGFloat li = l->li, fi = l->fi, ri = l->ri, sb = l->sb, sa = l->sa, lh = l->lh; memset(l, 0, sizeof *l); l->size = 12; l->font = fonts[@0] ?: @"Helvetica"; l->link = u; l->align = al; l->li = li; l->fi = fi; l->ri = ri; l->sb = sb; l->sa = sa; l->lh = lh; }
        else if (IS("pard")) { l->align = 0; l->li = l->fi = l->ri = l->sb = l->sa = l->lh = 0; } else if (IS("ql")) l->align = 0; else if (IS("qc")) l->align = 1; else if (IS("qr")) l->align = 2; else if (IS("qj")) l->align = 3;
        else if (IS("li")) l->li = v / 20.; else if (IS("fi")) l->fi = v / 20.; else if (IS("ri")) l->ri = v / 20.; else if (IS("sb")) l->sb = v / 20.; else if (IS("sa")) l->sa = v / 20.; else if (IS("slmult")) { } else if (IS("sl")) l->lh = v >= 240 ? v / 240. == 1 ? 0 : v / 240. : 0;
    }
    top = top < 0 ? 0 : top; if (TOP.dest == D_TEXT) FLUSH(); free(g); free(cols); return out;
}

/* ---------------- RTF, written */
static void put(NSMutableString *o, NSString *s) {
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i];
        if (c == '\\' || c == '{' || c == '}') [o appendFormat:@"\\%C", c]; else if (c == '\n') [o appendString:@"\\\n"]; else if (c == '\t') [o appendString:@"\\tab "]; else if (c == 0x2028) [o appendString:@"\\line "]; else if (c < 128) [o appendFormat:@"%C", c]; else [o appendFormat:@"\\uc0\\u%d ", (int)(int16_t)c]; }
}
static NSData *write_rtf(NSAttributedString *t) {
    NSMutableArray *fonts = [NSMutableArray array], *cols = [NSMutableArray array]; NSMutableString *b = [NSMutableString string];
    int (^col)(NSColor *) = ^int(NSColor *c) { c = [c colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; if (!c) return 0; NSString *k = [NSString stringWithFormat:@"\\red%d\\green%d\\blue%d", (int)lround(c.redComponent * 255), (int)lround(c.greenComponent * 255), (int)lround(c.blueComponent * 255)]; if (![cols containsObject:k]) [cols addObject:k]; return (int)[cols indexOfObject:k] + 1; };
    __block NSParagraphStyle *was = nil; __block BOOL start = YES; NSString *s = t.string;
    [t enumerateAttributesInRange:NSMakeRange(0, t.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *stop) {
        NSFont *f = a[NSFontAttributeName] ?: [NSFont fontWithName:@"Helvetica" size:12]; NSFontTraitMask m = [[NSFontManager sharedFontManager] traitsOfFont:f]; NSString *fam = f.familyName ?: @"Helvetica"; if (![fonts containsObject:fam]) [fonts addObject:fam]; NSParagraphStyle *p = a[NSParagraphStyleAttributeName];
        if (start || (p != was && ![p isEqual:was])) { [b appendString:@"\\pard"]; if (p) { if (p.headIndent) [b appendFormat:@"\\li%d", (int)(p.headIndent * 20)]; if (p.firstLineHeadIndent != p.headIndent) [b appendFormat:@"\\fi%d", (int)((p.firstLineHeadIndent - p.headIndent) * 20)]; if (p.paragraphSpacing) [b appendFormat:@"\\sa%d", (int)(p.paragraphSpacing * 20)]; if (p.paragraphSpacingBefore) [b appendFormat:@"\\sb%d", (int)(p.paragraphSpacingBefore * 20)]; }
            [b appendString:p.alignment == NSTextAlignmentCenter ? @"\\qc" : p.alignment == NSTextAlignmentRight ? @"\\qr" : p.alignment == NSTextAlignmentJustified ? @"\\qj" : @"\\ql"]; was = p; start = NO; }
        id u = a[NSLinkAttributeName]; if (u) { [b appendString:@"{\\field{\\*\\fldinst{HYPERLINK \""]; put(b, [u isKindOfClass:[NSURL class]] ? [u absoluteString] : [u description]); [b appendString:@"\"}}{\\fldrslt "]; }
        [b appendFormat:@"{\\f%d%@%@\\fs%d", (int)[fonts indexOfObject:fam], m & NSBoldFontMask ? @"\\b" : @"", m & NSItalicFontMask ? @"\\i" : @"", (int)lround(f.pointSize * 2)]; if (a[NSForegroundColorAttributeName] && !u) [b appendFormat:@"\\cf%d", col(a[NSForegroundColorAttributeName])]; if (a[NSBackgroundColorAttributeName]) [b appendFormat:@"\\cb%d", col(a[NSBackgroundColorAttributeName])];
        if ([a[NSUnderlineStyleAttributeName] intValue]) [b appendString:@"\\ul"]; if ([a[NSStrikethroughStyleAttributeName] intValue]) [b appendString:@"\\strike"]; int sup = [a[NSSuperscriptAttributeName] intValue]; if (sup) [b appendString:sup > 0 ? @"\\super" : @"\\sub"]; [b appendString:@" "]; put(b, [s substringWithRange:r]); [b appendString:u ? @"}}}" : @"}"];
    }];
    NSMutableString *o = [NSMutableString stringWithString:@"{\\rtf1\\ansi\\ansicpg1252\\deff0\n{\\fonttbl"]; int k = 0; for (NSString *f in fonts) { [o appendFormat:@"\\f%d\\fnil ", k++]; put(o, f); [o appendString:@";"]; } [o appendString:@"}\n{\\colortbl;"]; for (NSString *c in cols) [o appendFormat:@"%@;", c]; [o appendFormat:@"}\n%@}", b]; return [o dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:YES];
}

/* ---------------- HTML, read */
static BOOL css_color(NSString *s, uint32_t *c) {
    s = [[s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString]; if (!s.length) return NO;
    if ([s characterAtIndex:0] == '#') { NSUInteger n = s.length - 1; unsigned v = (unsigned)strtoul(s.UTF8String + 1, NULL, 16); if (n == 3) *c = (v >> 8 & 15) * 17 << 16 | (v >> 4 & 15) * 17 << 8 | (v & 15) * 17; else if (n == 6) *c = v; else if (n == 8) *c = v >> 8; else return NO; return YES; }
    if ([s hasPrefix:@"rgb"]) { const char *q = strchr(s.UTF8String, '('); int v[3] = {0}; if (!q) return NO; q++; for (int i = 0; i < 3; i++) { char *e; v[i] = (int)strtol(q, &e, 10); if (*e == '%') v[i] = v[i] * 255 / 100, e++; while (*e == ',' || *e == ' ') e++; q = e; } *c = (uint32_t)(v[0] & 255) << 16 | (uint32_t)(v[1] & 255) << 8 | (uint32_t)(v[2] & 255); return YES; }
    static const struct { const char *n; uint32_t c; } t[] = {{"black", 0}, {"white", 0xFFFFFF}, {"red", 0xFF0000}, {"green", 0x008000}, {"blue", 0x0000FF}, {"yellow", 0xFFFF00}, {"gray", 0x808080}, {"grey", 0x808080}, {"silver", 0xC0C0C0}, {"maroon", 0x800000}, {"navy", 0x000080}, {"purple", 0x800080}, {"teal", 0x008080}, {"olive", 0x808000}, {"orange", 0xFFA500}, {"lime", 0x00FF00}, {"aqua", 0x00FFFF}, {"cyan", 0x00FFFF}, {"fuchsia", 0xFF00FF}, {"magenta", 0xFF00FF}, {"brown", 0xA52A2A}, {"pink", 0xFFC0CB}, {"darkgray", 0xA9A9A9}, {"lightgray", 0xD3D3D3}, {0, 0}};
    for (int i = 0; t[i].n; i++) if (!strcmp(t[i].n, s.UTF8String)) { *c = t[i].c; return YES; } return NO;
}
static CGFloat css_size(NSString *v, CGFloat now) {   /* points: a pixel is .75 of one in a page, and a Mac takes them as they are */
    const char *s = v.lowercaseString.UTF8String; char *e; while (*s == ' ') s++; double n = strtod(s, &e); if (e == s) { static const struct { const char *n; double v; } t[] = {{"xx-small", 9}, {"x-small", 10}, {"small", 13}, {"medium", 16}, {"large", 18}, {"x-large", 24}, {"xx-large", 32}, {"smaller", 0}, {"larger", 0}, {0, 0}}; for (int i = 0; t[i].n; i++) if (!strncmp(s, t[i].n, strlen(t[i].n))) return t[i].v ?: now * (s[0] == 's' ? .83 : 1.2); return now; }
    if (!strncmp(e, "em", 2) || !strncmp(e, "rem", 3)) return n * now; if (*e == '%') return n * now / 100; return n;
}
static NSString *trim(NSString *s) { return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]; }
static void style(NSString *css, Look *l) {
    for (NSString *x in [css componentsSeparatedByString:@";"]) {
        NSRange c = [x rangeOfString:@":"]; if (!c.length) continue; NSString *k = trim([x substringToIndex:c.location]).lowercaseString, *v = trim([x substringFromIndex:NSMaxRange(c)]), *lv = v.lowercaseString; uint32_t q;
        if ([k isEqual:@"color"]) { if (css_color(v, &q)) l->fg = q, l->hasfg = YES; } else if ([k isEqual:@"background-color"] || [k isEqual:@"background"]) { if (css_color([v componentsSeparatedByString:@" "][0], &q)) l->bg = q, l->hasbg = YES; }
        else if ([k isEqual:@"font-weight"]) l->b = [lv hasPrefix:@"bold"] || lv.intValue >= 600; else if ([k isEqual:@"font-style"]) l->i = [lv hasPrefix:@"italic"] || [lv hasPrefix:@"oblique"]; else if ([k isEqual:@"font-size"]) { CGFloat z = css_size(v, l->size); if (z > 0) l->size = z; }
        else if ([k isEqual:@"font-family"]) { for (NSString *f in [v componentsSeparatedByString:@","]) { NSString *n = [trim(f) stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\"'"]]; NSString *ln = n.lowercaseString; if ([ln isEqual:@"monospace"]) n = @"Menlo"; else if ([ln isEqual:@"serif"]) n = @"Times"; else if ([ln isEqual:@"sans-serif"] || [ln isEqual:@"system-ui"] || [ln hasPrefix:@"-apple-system"]) n = @"Helvetica"; if ([NSFont fontWithName:n size:12]) { l->font = [[n copy] autorelease]; break; } } }
        else if ([k hasPrefix:@"text-decoration"]) { l->u = [lv containsString:@"underline"]; l->st = [lv containsString:@"line-through"]; } else if ([k isEqual:@"text-align"]) l->align = [lv hasPrefix:@"center"] ? 1 : [lv hasPrefix:@"right"] ? 2 : [lv hasPrefix:@"justify"] ? 3 : 0;
        else if ([k isEqual:@"white-space"]) l->pre = [lv hasPrefix:@"pre"]; else if ([k isEqual:@"display"]) l->hide = l->hide || [lv isEqual:@"none"];
    }
}
/* "tag", ".class" and "tag.class" -> what it says. ponytail: of "a b" the last counts, and nothing with ":", "#", "[" or "@" */
static NSMutableDictionary *sheet(NSString *s) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary]; NSRange c; NSMutableString *m = [[s mutableCopy] autorelease]; while ((c = [m rangeOfString:@"/*"]).length) { NSRange e = [m rangeOfString:@"*/" options:0 range:NSMakeRange(c.location, m.length - c.location)]; [m deleteCharactersInRange:NSMakeRange(c.location, (e.length ? NSMaxRange(e) : m.length) - c.location)]; }
    for (NSString *rule in [m componentsSeparatedByString:@"}"]) { NSRange o = [rule rangeOfString:@"{"]; if (!o.length || [rule rangeOfString:@"@"].length) continue;
        for (NSString *sel in [[rule substringToIndex:o.location] componentsSeparatedByString:@","]) { NSString *k = [trim(sel) componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" >+~\n\t"]].lastObject; if (k.length && ![k rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@":#["]].length) { k = k.lowercaseString; d[k] = [NSString stringWithFormat:@"%@;%@", d[k] ?: @"", [rule substringFromIndex:NSMaxRange(o)]]; } } }
    return d;
}
static NSString *entity(NSString *e) {
    if (e.length > 1 && [e characterAtIndex:0] == '#') { BOOL x = ([e characterAtIndex:1] | 32) == 'x'; unsigned long v = strtoul(e.UTF8String + (x ? 2 : 1), NULL, x ? 16 : 10); if (!v || v > 0x10FFFF || (v >= 0xD800 && v < 0xE000)) return @"\ufffd"; if (v < 0x10000) { unichar c = (unichar)v; return [NSString stringWithCharacters:&c length:1]; } unichar p[2] = {(unichar)(0xD7C0 + (v >> 10)), (unichar)(0xDC00 | (v & 0x3FF))}; return [NSString stringWithCharacters:p length:2]; }
    static NSDictionary *d; if (!d) { NSMutableDictionary *m = [NSMutableDictionary dictionary]; NSArray *a = [@"amp & lt < gt > quot \" apos ' copy © reg ® trade ™ hellip … mdash — ndash – lsquo ‘ rsquo ’ ldquo “ rdquo ” bull • middot · laquo « raquo » euro € pound £ yen ¥ cent ¢ sect § para ¶ deg ° plusmn ± times × divide ÷ frac12 ½ frac14 ¼ larr ← rarr → uarr ↑ darr ↓ iexcl ¡ iquest ¿ szlig ß aacute á eacute é iacute í oacute ó uacute ú ntilde ñ Aacute Á Eacute É Iacute Í Oacute Ó Uacute Ú Ntilde Ñ agrave à egrave è igrave ì ograve ò ugrave ù acirc â ecirc ê icirc î ocirc ô ucirc û auml ä euml ë iuml ï ouml ö uuml ü Auml Ä Ouml Ö Uuml Ü ccedil ç Ccedil Ç aring å Aring Å oslash ø Oslash Ø aelig æ AElig Æ atilde ã otilde õ" componentsSeparatedByString:@" "]; for (NSUInteger i = 0; i + 1 < a.count; i += 2) m[a[i]] = a[i + 1]; m[@"nbsp"] = @"\u00a0"; d = [m copy]; } return d[e];
}
static NSDictionary *tag_attrs(NSString *t) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary]; NSUInteger i = 0, n = t.length; NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet]; 
    while (i < n) { while (i < n && ([ws characterIsMember:[t characterAtIndex:i]] || [t characterAtIndex:i] == '/')) i++; NSUInteger a = i; while (i < n && ![ws characterIsMember:[t characterAtIndex:i]] && [t characterAtIndex:i] != '=') i++; NSString *k = [t substringWithRange:NSMakeRange(a, i - a)].lowercaseString, *v = @""; if (!k.length) { i++; continue; }
        NSUInteger z = i; while (z < n && [ws characterIsMember:[t characterAtIndex:z]]) z++; if (z < n && [t characterAtIndex:z] == '=') { i = z + 1; while (i < n && [ws characterIsMember:[t characterAtIndex:i]]) i++; unichar q = i < n ? [t characterAtIndex:i] : 0; if (q == '"' || q == '\'') { a = ++i; while (i < n && [t characterAtIndex:i] != q) i++; v = [t substringWithRange:NSMakeRange(a, i - a)]; i++; } else { a = i; while (i < n && ![ws characterIsMember:[t characterAtIndex:i]]) i++; v = [t substringWithRange:NSMakeRange(a, i - a)]; } }
        if (!d[k]) d[k] = v; }
    return d;
}
static NSString *decode(NSString *s) {
    if (![s rangeOfString:@"&"].length) return s; NSMutableString *o = [NSMutableString string]; NSUInteger i = 0, n = s.length;
    while (i < n) { NSRange r = [s rangeOfString:@"&" options:0 range:NSMakeRange(i, n - i)]; if (!r.length) { [o appendString:[s substringFromIndex:i]]; break; } [o appendString:[s substringWithRange:NSMakeRange(i, r.location - i)]]; i = r.location; NSRange e = [s rangeOfString:@";" options:0 range:NSMakeRange(i, MIN(n - i, 12))]; NSString *x = e.length ? entity([s substringWithRange:NSMakeRange(i + 1, e.location - i - 1)]) : nil; if (x) { [o appendString:x]; i = NSMaxRange(e); } else { [o appendString:@"&"]; i++; } }
    return o;
}
static BOOL one_of(NSString *t, NSString *list) { return [[NSString stringWithFormat:@" %@ ", list] rangeOfString:[NSString stringWithFormat:@" %@ ", t]].length > 0; }
static NSAttributedString *read_html(NSData *d) {
    NSString *s = [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease] ?: [[[NSString alloc] initWithData:d encoding:NSWindowsCP1252StringEncoding] autorelease]; if (!s) return nil;
    NSMutableAttributedString *out = [[[NSMutableAttributedString alloc] init] autorelease]; NSMutableDictionary *kept = [NSMutableDictionary dictionary], *css = [NSMutableDictionary dictionary]; NSUInteger i = 0, n = s.length; int top = 0, cap = 64; __block BOOL space = NO, fresh = YES;   /* fresh: at the start of a line; space: one was the last thing */
    struct el { Look l; NSString *tag; int item; BOOL num; } *g = calloc((size_t)cap, sizeof *g); g[0].l.size = 12; g[0].l.font = @"Times"; g[0].tag = @"";
    void (^text)(NSString *, const Look *) = ^(NSString *t, const Look *l) { if (t.length && !l->hide) [out appendAttributedString:[[[NSAttributedString alloc] initWithString:t attributes:attrs(l, kept)] autorelease]]; };
    #define LINE() do { if (space && !fresh && [out.string hasSuffix:@" "]) [out deleteCharactersInRange:NSMakeRange(out.length - 1, 1)]; if (!fresh && out.length) { text(@"\n", &g[top].l); } fresh = YES; space = NO; } while (0)
    while (i < n) {
        if ([s characterAtIndex:i] != '<' || i + 1 >= n || !(isalpha([s characterAtIndex:i + 1] & 127) || [s characterAtIndex:i + 1] == '/' || [s characterAtIndex:i + 1] == '!' || [s characterAtIndex:i + 1] == '?')) {
            NSRange r = [s rangeOfString:@"<" options:0 range:NSMakeRange(i + 1, n - i - 1)]; NSUInteger e = r.length ? r.location : n; NSString *t = [s substringWithRange:NSMakeRange(i, e - i)]; i = e;
            if (g[top].l.pre) { t = decode([t stringByReplacingOccurrencesOfString:@"\r" withString:@""]); if (t.length) { text(t, &g[top].l); fresh = [t hasSuffix:@"\n"]; space = NO; } continue; }
            NSMutableString *o = [NSMutableString string]; for (NSUInteger k = 0; k < t.length; k++) { unichar c = [t characterAtIndex:k]; if (c == ' ' || c == '\n' || c == '\t' || c == '\r') { if (!space && !(fresh && !o.length)) { [o appendString:@" "]; space = YES; } continue; } space = NO; [o appendFormat:@"%C", c]; }
            if (o.length) { text(decode(o), &g[top].l); if (!g[top].l.hide) fresh = NO; } continue;
        }
        if (i + 3 < n && [[s substringWithRange:NSMakeRange(i, 4)] isEqual:@"<!--"]) { NSRange r = [s rangeOfString:@"-->" options:0 range:NSMakeRange(i, n - i)]; i = r.length ? NSMaxRange(r) : n; continue; }
        NSUInteger e = i + 1; unichar q = 0; while (e < n) { unichar c = [s characterAtIndex:e]; if (q) { if (c == q) q = 0; } else if (c == '"' || c == '\'') q = c; else if (c == '>') break; e++; } NSString *in = [s substringWithRange:NSMakeRange(i + 1, e - i - 1)]; i = MIN(e + 1, n);
        BOOL close = [in hasPrefix:@"/"]; if (close) in = [in substringFromIndex:1]; NSUInteger z = 0; while (z < in.length && isalnum([in characterAtIndex:z] & 127) && [in characterAtIndex:z] < 128) z++; NSString *tag = [in substringToIndex:z].lowercaseString; if (!tag.length) continue;
        BOOL block = one_of(tag, @"p div h1 h2 h3 h4 h5 h6 ul ol li pre blockquote table tr dl dt dd section article header footer center address form fieldset main nav aside figure hr");
        if (close) { int k = top; while (k > 0 && ![g[k].tag isEqual:tag]) k--; if (!k) continue; if (one_of(tag, @"td th")) text(@"\t", &g[top].l); if (block) LINE(); while (top >= k) top--; continue; }
        if (one_of(tag, @"script style title textarea select")) { NSRange r = [s rangeOfString:[@"</" stringByAppendingString:tag] options:NSCaseInsensitiveSearch range:NSMakeRange(i, n - i)]; NSUInteger to = r.length ? r.location : n; if ([tag isEqual:@"style"]) [css addEntriesFromDictionary:sheet([s substringWithRange:NSMakeRange(i, to - i)])]; i = to; continue; }
        if ([tag isEqual:@"br"]) { text(@"\n", &g[top].l); fresh = YES; space = NO; continue; } if (block) LINE(); if ([tag isEqual:@"hr"] || one_of(tag, @"img meta link input base col wbr area source")) continue;
        if (one_of(tag, @"li p td th tr dt dd")) for (int k = top; k > 0 && !one_of(g[k].tag, @"ul ol table div"); k--) if ([g[k].tag isEqual:tag]) { top = k - 1; break; }   /* (their ends may be left out) */
        NSDictionary *a = tag_attrs([in substringFromIndex:z]); if (top + 1 >= 1000) break; if (top + 1 == cap) g = realloc(g, (size_t)(cap *= 2) * sizeof *g); g[top + 1] = g[top]; top++; g[top].tag = tag; g[top].item = 0; Look *l = &g[top].l; uint32_t c; if (one_of(tag, @"div p")) l->sa = l->sb = 0;
        if (one_of(tag, @"b strong th")) l->b = YES; else if (one_of(tag, @"i em cite var dfn address")) l->i = YES; else if (one_of(tag, @"u ins")) l->u = YES; else if (one_of(tag, @"s strike del")) l->st = YES; else if ([tag isEqual:@"sup"]) l->sup = 1; else if ([tag isEqual:@"sub"]) l->sup = -1; else if ([tag isEqual:@"small"]) l->size *= .83; else if ([tag isEqual:@"big"]) l->size *= 1.2; else if ([tag isEqual:@"center"]) l->align = 1;
        else if (one_of(tag, @"code tt kbd samp pre")) { l->font = @"Courier"; if ([tag isEqual:@"pre"]) l->pre = YES; } else if ([tag isEqual:@"p"]) l->sa = l->size; else if ([tag isEqual:@"blockquote"]) l->li += 40, l->ri += 40;
        else if (tag.length == 2 && [tag characterAtIndex:0] == 'h' && isdigit([tag characterAtIndex:1] & 127)) { static const CGFloat by[] = {2, 1.5, 1.17, 1, .83, .67}; int h = [tag characterAtIndex:1] - '1'; if (h >= 0 && h < 6) { l->size *= by[h]; l->b = YES; l->sa = l->size * .67; } }
        else if (one_of(tag, @"ul ol")) { l->li += 36; l->fi = 0; l->sa = 0; g[top].num = [tag isEqual:@"ol"]; g[top].item = [a[@"start"] intValue] ? [a[@"start"] intValue] - 1 : 0; }
        else if ([tag isEqual:@"a"] && [a[@"href"] length]) { l->link = [[decode(a[@"href"]) retain] autorelease]; l->u = YES; } else if ([tag isEqual:@"font"]) { if (css_color(a[@"color"] ?: @"", &c)) l->fg = c, l->hasfg = YES; if ([a[@"face"] length]) style([@"font-family:" stringByAppendingString:a[@"face"]], l); if ([a[@"size"] length]) { static const CGFloat z7[] = {10, 13, 16, 18, 24, 32, 48}; int z = [a[@"size"] intValue]; if (z >= 1 && z <= 7) l->size = z7[z - 1] * .75; } }
        if ([a[@"align"] length]) style([@"text-align:" stringByAppendingString:a[@"align"]], l); if (css[tag]) style(css[tag], l); for (NSString *k in [a[@"class"] componentsSeparatedByString:@" "]) if (k.length) { NSString *x = [@"." stringByAppendingString:k.lowercaseString]; if (css[x]) style(css[x], l); x = [tag stringByAppendingString:x]; if (css[x]) style(css[x], l); } if (a[@"style"]) style(decode(a[@"style"]), l); if (a[@"hidden"]) l->hide = YES;
        if ([tag isEqual:@"li"]) { int k = top - 1; while (k > 0 && !one_of(g[k].tag, @"ul ol")) k--; l->fi = -14; text(g[k].num ? [NSString stringWithFormat:@"%d. ", ++g[k].item] : @"•  ", l); fresh = YES; space = NO; }
    }
    free(g); return out;
}

/* ---------------- HTML, written: one paragraph to a line, each look in a span */
static NSString *esc(NSString *s) { s = [[[s stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"] stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"] stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"]; return [[s stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"] stringByReplacingOccurrencesOfString:@"\u2028" withString:@"<br>"]; }
static NSData *write_html(NSAttributedString *t) {
    NSMutableString *o = [NSMutableString stringWithString:@"<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n</head>\n<body>\n"]; NSString *s = t.string; NSUInteger at = 0;
    while (at < s.length) { NSRange line = [s paragraphRangeForRange:NSMakeRange(at, 0)], r = line; while (r.length && ([s characterAtIndex:NSMaxRange(r) - 1] == '\n' || [s characterAtIndex:NSMaxRange(r) - 1] == '\r')) r.length--; at = NSMaxRange(line);
        NSParagraphStyle *p = [t attribute:NSParagraphStyleAttributeName atIndex:line.location effectiveRange:NULL]; [o appendFormat:@"<p style=\"margin:0;white-space:pre-wrap%@\">", p.alignment == NSTextAlignmentCenter ? @";text-align:center" : p.alignment == NSTextAlignmentRight ? @";text-align:right" : @""];
        if (!r.length) [o appendString:@"<br>"]; else [t enumerateAttributesInRange:r options:0 usingBlock:^(NSDictionary *a, NSRange x, BOOL *stop) {
            NSFont *f = a[NSFontAttributeName]; NSFontTraitMask m = f ? [[NSFontManager sharedFontManager] traitsOfFont:f] : 0; NSMutableString *c = [NSMutableString string]; if (f) [c appendFormat:@"font-family:'%@';font-size:%gpx", f.familyName, f.pointSize]; if (m & NSBoldFontMask) [c appendString:@";font-weight:bold"]; if (m & NSItalicFontMask) [c appendString:@";font-style:italic"];
            NSColor *k = [a[NSForegroundColorAttributeName] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]], *b = [a[NSBackgroundColorAttributeName] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; if (k) [c appendFormat:@";color:#%02x%02x%02x", (int)lround(k.redComponent * 255), (int)lround(k.greenComponent * 255), (int)lround(k.blueComponent * 255)]; if (b) [c appendFormat:@";background-color:#%02x%02x%02x", (int)lround(b.redComponent * 255), (int)lround(b.greenComponent * 255), (int)lround(b.blueComponent * 255)];
            BOOL u = [a[NSUnderlineStyleAttributeName] intValue] != 0, st = [a[NSStrikethroughStyleAttributeName] intValue] != 0; if (u || st) [c appendFormat:@";text-decoration:%@%@", u ? @"underline " : @"", st ? @"line-through" : @""]; id l = a[NSLinkAttributeName]; if (l) [o appendFormat:@"<a href=\"%@\">", esc([l isKindOfClass:[NSURL class]] ? [l absoluteString] : [l description])];
            [o appendFormat:@"<span style=\"%@\">%@</span>%@", esc(c), esc([s substringWithRange:x]), l ? @"</a>" : @""]; }];
        [o appendString:@"</p>\n"]; }
    [o appendString:@"</body>\n</html>\n"]; return [o dataUsingEncoding:NSUTF8StringEncoding];
}

/* ---------------- NSAttributedString */
@implementation NSAttributedString (ScionDocuments)
- (instancetype)_mwBe:(NSAttributedString *)t type:(NSString *)k attributes:(NSDictionary **)a error:(NSError **)e {
    if (!t) { if (e) *e = [NSError errorWithDomain:NSCocoaErrorDomain code:259 /* NSFileReadCorruptFileError */ userInfo:nil]; [self release]; return nil; } if (a) *a = @{@"DocumentType": k}; return [self initWithAttributedString:t];
}
- (instancetype)initWithRTF:(NSData *)d documentAttributes:(NSDictionary **)a { return [self _mwBe:read_rtf(d) type:@"NSRTF" attributes:a error:NULL]; }
- (instancetype)initWithHTML:(NSData *)d documentAttributes:(NSDictionary **)a { return [self _mwBe:read_html(d) type:@"NSHTML" attributes:a error:NULL]; }
- (instancetype)initWithHTML:(NSData *)d options:(NSDictionary *)o documentAttributes:(NSDictionary **)a { return [self initWithHTML:d documentAttributes:a]; } - (instancetype)initWithHTML:(NSData *)d baseURL:(NSURL *)u documentAttributes:(NSDictionary **)a { return [self initWithHTML:d documentAttributes:a]; }
- (instancetype)initWithRTFDFileWrapper:(id)w documentAttributes:(NSDictionary **)a { return [self _mwBe:read_rtf([[[w fileWrappers] objectForKey:@"TXT.rtf"] regularFileContents]) type:@"NSRTFD" attributes:a error:NULL]; }
/* what the options say, else what it looks like */
- (instancetype)initWithData:(NSData *)d options:(NSDictionary *)o documentAttributes:(NSDictionary **)a error:(NSError **)e {
    NSString *k = o[@"DocumentType"] ?: o[@"FileType"]; const char *p = d.bytes; NSUInteger i = 0; while (i < d.length && isspace((unsigned char)p[i])) i++; BOOL rtf = d.length - i > 5 && !memcmp(p + i, "{\\rtf", 5);
    if (rtf && ![k isEqual:@"NSPlainText"]) return [self _mwBe:read_rtf(d) type:@"NSRTF" attributes:a error:e]; if ([k isEqual:@"NSHTML"] || [k isEqual:@"public.html"] || (!k && d.length - i > 5 && (!strncasecmp(p + i, "<html", 5) || (d.length - i > 9 && !strncasecmp(p + i, "<!doctype", 9))))) return [self _mwBe:read_html(d) type:@"NSHTML" attributes:a error:e];
    if ([k isEqual:@"NSRTF"]) return [self _mwBe:nil type:k attributes:a error:e]; NSNumber *c = o[@"CharacterEncoding"]; NSString *s = [[[NSString alloc] initWithData:d encoding:c ? c.unsignedIntegerValue : NSUTF8StringEncoding] autorelease] ?: [[[NSString alloc] initWithData:d encoding:NSWindowsCP1252StringEncoding] autorelease];
    return [self _mwBe:s ? [[[NSAttributedString alloc] initWithString:s attributes:o[@"DefaultAttributes"] ?: @{}] autorelease] : nil type:@"NSPlainText" attributes:a error:e];
}
- (instancetype)initWithURL:(NSURL *)u options:(NSDictionary *)o documentAttributes:(NSDictionary **)a error:(NSError **)e {
    NSString *x = u.pathExtension.lowercaseString; if ([x isEqual:@"rtfd"]) u = [u URLByAppendingPathComponent:@"TXT.rtf"]; NSData *d = [NSData dataWithContentsOfURL:u options:0 error:e]; if (!d) { [self release]; return nil; }
    if (!o[@"DocumentType"] && ([x isEqual:@"html"] || [x isEqual:@"htm"])) { NSMutableDictionary *m = [NSMutableDictionary dictionaryWithDictionary:o ?: @{}]; m[@"DocumentType"] = @"NSHTML"; o = m; } return [self initWithData:d options:o documentAttributes:a error:e];
}
- (instancetype)initWithPath:(NSString *)p documentAttributes:(NSDictionary **)a { return [self initWithURL:[NSURL fileURLWithPath:p] options:nil documentAttributes:a error:NULL]; } - (instancetype)initWithURL:(NSURL *)u documentAttributes:(NSDictionary **)a { return [self initWithURL:u options:nil documentAttributes:a error:NULL]; }
- (NSData *)dataFromRange:(NSRange)r documentAttributes:(NSDictionary *)a error:(NSError **)e {
    NSString *k = a[@"DocumentType"]; NSAttributedString *t = [self attributedSubstringFromRange:r]; if ([k isEqual:@"NSRTF"] || [k isEqual:@"NSRTFD"]) return write_rtf(t); if ([k isEqual:@"NSHTML"]) return write_html(t); if (!k || [k isEqual:@"NSPlainText"]) return [t.string dataUsingEncoding:[a[@"CharacterEncoding"] unsignedIntegerValue] ?: NSUTF8StringEncoding];
    if (e) *e = [NSError errorWithDomain:NSCocoaErrorDomain code:66062 userInfo:nil]; return nil;
}
- (NSData *)RTFFromRange:(NSRange)r documentAttributes:(NSDictionary *)a { return write_rtf([self attributedSubstringFromRange:r]); }
@end
@implementation NSMutableAttributedString (ScionDocuments)
- (BOOL)readFromData:(NSData *)d options:(NSDictionary *)o documentAttributes:(NSDictionary **)a error:(NSError **)e { NSAttributedString *t = [[[NSAttributedString alloc] initWithData:d options:o documentAttributes:a error:e] autorelease]; if (t) [self setAttributedString:t]; return t != nil; }
- (BOOL)readFromURL:(NSURL *)u options:(NSDictionary *)o documentAttributes:(NSDictionary **)a error:(NSError **)e { NSAttributedString *t = [[[NSAttributedString alloc] initWithURL:u options:o documentAttributes:a error:e] autorelease]; if (t) [self setAttributedString:t]; return t != nil; }
@end
@implementation NSText (ScionDocuments)
- (NSData *)RTFFromRange:(NSRange)r { return [[(NSTextView *)self textStorage] RTFFromRange:r documentAttributes:nil]; } - (void)replaceCharactersInRange:(NSRange)r withRTF:(NSData *)d { NSAttributedString *t = read_rtf(d); if (t) [[(NSTextView *)self textStorage] replaceCharactersInRange:r withAttributedString:t]; }
- (BOOL)readRTFDFromFile:(NSString *)p { NSAttributedString *t = [[[NSAttributedString alloc] initWithPath:p documentAttributes:NULL] autorelease]; if (t) [[(NSTextView *)self textStorage] setAttributedString:t]; return t != nil; }
@end

/* ---------------- the About panel: the icon, the name, the version, the credits in a box that scrolls, and the copyright */
@implementation NSApplication (ScionAbout)
- (void)orderFrontStandardAboutPanelWithOptions:(NSDictionary *)o {
    static NSPanel *panel; if (panel) { [panel makeKeyAndOrderFront:nil]; return; }
    NSBundle *b = [NSBundle mainBundle]; id (^info)(NSString *) = ^id(NSString *k) { return [b objectForInfoDictionaryKey:k]; }; BOOL es = [[NSLocale preferredLanguages].firstObject hasPrefix:@"es"];
    NSString *name = o[@"ApplicationName"] ?: info(@"CFBundleDisplayName") ?: info(@"CFBundleName") ?: [NSProcessInfo processInfo].processName, *version = o[@"ApplicationVersion"] ?: info(@"CFBundleShortVersionString"), *build = o[@"Version"] ?: info(@"CFBundleVersion"), *copy = o[@"Copyright"] ?: info(@"NSHumanReadableCopyright");
    NSAttributedString *credits = o[@"Credits"]; if (!credits) for (NSString *t in @[@"html", @"rtf", @"rtfd"]) { NSString *p = [b pathForResource:@"Credits" ofType:t]; if (p && (credits = [[[NSAttributedString alloc] initWithPath:p documentAttributes:NULL] autorelease])) break; }
    NSString *v = !version.length ? build ?: @"" : build.length && ![build isEqual:version] ? [NSString stringWithFormat:@"%@ (%@)", version, build] : version; if (v.length) v = [NSString stringWithFormat:es ? @"Versión %@" : @"Version %@", v];
    CGFloat w = 300, box = credits.length ? 130 : 0; NSFont *small = [NSFont systemFontOfSize:11]; CGFloat ch = copy.length ? ceil([copy boundingRectWithSize:NSMakeSize(w - 40, 1000) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: small}].size.height) + 6 : 0, h = 20 + 64 + 10 + 22 + 18 + (box ? box + 12 : 0) + (ch ? ch + 8 : 0) + 16, y = h - 84;
    panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, w, h) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO]; panel.title = @""; NSView *c = panel.contentView;
    NSImageView *i = [[[NSImageView alloc] initWithFrame:NSMakeRect(w / 2 - 32, y, 64, 64)] autorelease]; i.image = o[@"ApplicationIcon"] ?: self.applicationIconImage; i.imageScaling = NSImageScaleProportionallyUpOrDown; [c addSubview:i];
    NSTextField *(^label)(NSString *, NSFont *, CGFloat, CGFloat) = ^(NSString *s, NSFont *f, CGFloat at, CGFloat tall) { NSTextField *t = [NSTextField wrappingLabelWithString:s]; t.font = f; t.alignment = NSTextAlignmentCenter; t.frame = NSMakeRect(10, at, w - 20, tall); [c addSubview:t]; return t; };
    label(name, [NSFont boldSystemFontOfSize:14], y -= 32, 22); if (v.length) label(v, small, y -= 18, 16);
    if (box) { NSScrollView *s = [[[NSScrollView alloc] initWithFrame:NSMakeRect(20, y -= box + 12, w - 40, box)] autorelease]; s.hasVerticalScroller = YES; s.borderType = NSBezelBorder; NSTextView *t = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, w - 56, box)] autorelease]; t.verticallyResizable = YES; t.editable = NO; [t.textStorage setAttributedString:credits]; s.documentView = t; [c addSubview:s]; }
    if (ch) label(copy, small, y - ch - 8, ch); [panel center]; [panel makeKeyAndOrderFront:nil];
}
@end
