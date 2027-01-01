/* text with its looks: RTF and HTML read and written, and the font manager's bold and italic */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <string.h>
static int bad;
#define CHECK(...) do { if (!(__VA_ARGS__)) { bad++; printf("FAIL: line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface NSAttributedString (Docs) - (instancetype)initWithRTF:(NSData *)d documentAttributes:(NSDictionary **)a; - (instancetype)initWithHTML:(NSData *)d documentAttributes:(NSDictionary **)a; - (instancetype)initWithData:(NSData *)d options:(NSDictionary *)o documentAttributes:(NSDictionary **)a error:(NSError **)e;
- (NSData *)dataFromRange:(NSRange)r documentAttributes:(NSDictionary *)a error:(NSError **)e; @end
static NSData *data(const char *s) { return [NSData dataWithBytes:s length:strlen(s)]; }
static id at(NSAttributedString *t, NSString *word, NSString *k) { NSRange r = [t.string rangeOfString:word]; return r.length ? [t attribute:k atIndex:r.location effectiveRange:NULL] : nil; }
static int traits(NSAttributedString *t, NSString *w) { NSFontTraitMask m = [[NSFontManager sharedFontManager] traitsOfFont:at(t, w, NSFontAttributeName)]; return (m & NSBoldFontMask ? 1 : 0) + (m & NSItalicFontMask ? 2 : 0); }
static BOOL color(NSAttributedString *t, NSString *w, NSString *k, int r, int g, int b) { NSColor *c = [at(t, w, k) colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; return c && (int)(c.redComponent * 255 + .5) == r && (int)(c.greenComponent * 255 + .5) == g && (int)(c.blueComponent * 255 + .5) == b; }
static void looks(NSAttributedString *t) {
    CHECK(traits(t, @"bold") == 1 && traits(t, @"slanted") == 2 && traits(t, @"both") == 3 && traits(t, @"plain") == 0); CHECK(color(t, @"red", NSForegroundColorAttributeName, 255, 0, 0) && color(t, @"marked", NSBackgroundColorAttributeName, 255, 255, 0));
    CHECK([at(t, @"under", NSUnderlineStyleAttributeName) intValue] && [at(t, @"through", NSStrikethroughStyleAttributeName) intValue]); CHECK([[at(t, @"link", NSLinkAttributeName) absoluteString] isEqual:@"https://example.org/?a=1&b=2"]); CHECK([at(t, @"big", NSFontAttributeName) pointSize] == 24); CHECK([at(t, @"middle", NSParagraphStyleAttributeName) alignment] == NSTextAlignmentCenter);
}
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; NSDictionary *a = nil;
    const char *rtf = "{\\rtf1\\ansi\\ansicpg1252\\cocoartf2639\n{\\fonttbl\\f0\\fswiss\\fcharset0 Helvetica;\\f1\\fnil\\fcharset204 Courier;}\n{\\colortbl;\\red255\\green255\\blue255;\\red255\\green0\\blue0;\\red255\\green255\\blue0;}\n{\\*\\expandedcolortbl;;\\cssrgb\\c100000\\c0\\c0;}{\\info{\\title hidden}}{\\stylesheet{\\s0 Normal;}}\n"
        "\\pard\\pardirnatural\\f0\\fs24 \\cf0 plain \\b bold \\i both\\b0  slanted\\i0  \\cf2 red\\cf0  \\cb3 marked\\cb1  \\ul under\\ulnone  \\strike through\\strike0  \\fs48 big\\fs24 \\\n{\\field{\\*\\fldinst{HYPERLINK \"https://example.org/?a=1&b=2\"}}{\\fldrslt link}} caf\\'e9 \\uc0\\u8364  \\uc1\\u241? \\{x\\}\\\\\\\n\\pard\\qc middle\\par\\pard {\\f1 \\'cf\\'f0}{\\pict\\pngblip 89504e47} end}";
    NSAttributedString *t = [[NSAttributedString alloc] initWithRTF:data(rtf) documentAttributes:&a]; looks(t); CHECK([a[@"DocumentType"] isEqual:@"NSRTF"]);
    CHECK([t.string isEqual:@"plain bold both slanted red marked under through big\nlink café € ñ {x}\\\nmiddle\nПр end"]); if (bad) printf("[%s]\n", t.string.UTF8String);
    NSAttributedString *back = [[NSAttributedString alloc] initWithRTF:[t dataFromRange:NSMakeRange(0, t.length) documentAttributes:@{@"DocumentType": @"NSRTF"} error:NULL] documentAttributes:NULL]; looks(back); CHECK([back.string isEqual:t.string]);
    back = [[NSAttributedString alloc] initWithHTML:[t dataFromRange:NSMakeRange(0, t.length) documentAttributes:@{@"DocumentType": @"NSHTML"} error:NULL] documentAttributes:&a]; looks(back); CHECK([back.string hasPrefix:[t.string substringToIndex:60]] && [a[@"DocumentType"] isEqual:@"NSHTML"]);
    const char *html = "<!DOCTYPE html><html><head><title>no</title><style>/* x */ .r{color:#f00} span.m , b.q { background:yellow } .big{font-size:24px}</style><script>if (1 < 2) no()</script></head><body>\n<p>plain <b>bold</b> <b><i>both</i></b>\n <em>slanted</em> <span class='r'>red</span> <span class=m>marked</span> <u>under</u> <s>through</s> <span class=\"x big\">big</span></p>"
        "<!-- no --><p><a href=\"https://example.org/?a=1&amp;b=2\">link</a> caf&eacute; &euro; &#241; &lt;x&gt; A&B<div align=center>middle</div><ul><li>one<li>two</ul><ol><li>first</li></ol><pre>a  b\n  c</pre></body></html>";
    t = [[NSAttributedString alloc] initWithHTML:data(html) documentAttributes:NULL]; looks(t); CHECK([t.string isEqual:@"plain bold both slanted red marked under through big\nlink café € ñ <x> A&B\nmiddle\n•  one\n•  two\n1. first\na  b\n  c\n"]); if (bad) printf("[%s]\n", t.string.UTF8String);
    /* cut short or not text at all: nothing, or what there was, and no crash */
    for (size_t n = 0; n < strlen(rtf); n += 3) [[NSAttributedString alloc] initWithRTF:[NSData dataWithBytes:rtf length:n] documentAttributes:NULL]; for (size_t n = 0; n < strlen(html); n += 3) [[NSAttributedString alloc] initWithHTML:[NSData dataWithBytes:html length:n] documentAttributes:NULL];
    NSError *e = nil; CHECK(![[NSAttributedString alloc] initWithRTF:data("hello") documentAttributes:NULL] && ![[NSAttributedString alloc] initWithData:data("hello") options:@{@"DocumentType": @"NSRTF"} documentAttributes:NULL error:&e] && e); CHECK([[[NSAttributedString alloc] initWithData:data("hello") options:@{} documentAttributes:&a error:NULL].string isEqual:@"hello"] && [a[@"DocumentType"] isEqual:@"NSPlainText"]);
    NSFontManager *m = [NSFontManager sharedFontManager]; for (NSFont *f in @[[NSFont systemFontOfSize:13], [NSFont fontWithName:@"Helvetica" size:13], [NSFont fontWithName:@"Menlo-Regular" size:13]]) { NSFont *x = [m convertFont:[m convertFont:f toHaveTrait:NSBoldFontMask] toHaveTrait:NSItalicFontMask]; NSFontTraitMask both = NSBoldFontMask | NSItalicFontMask; CHECK(([m traitsOfFont:x] & both) == both && ([m traitsOfFont:[m convertFont:x toNotHaveTrait:both]] & both) == 0 && x.pointSize == 13 && [x.familyName isEqual:f.familyName]); }
    [NSApp orderFrontStandardAboutPanel:nil]; CHECK([NSApp keyWindow] != nil || [NSApp windows].count == 1);
    printf("%s\n", bad ? "RICH TEXT FAIL" : "RICH TEXT OK"); return bad != 0;
} }
