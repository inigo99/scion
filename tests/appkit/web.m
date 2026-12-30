// web.m: WKWebView with an engine (WebKitGTK on Linux): a page, scripts both ways, a scheme of the program's, what the delegate may stop, typing and a click,
// what is painted. And the WebView of before. Exits with 77 where there is no engine.
#import <WebKit/WebKit.h>
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface D : NSObject <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply, WKURLSchemeHandler> @property (strong) NSMutableArray *log; @property (strong) NSMutableSet *keys; @property int finished; @property (strong) NSError *error; @end
@implementation D
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))h { [self.log addObject:[NSString stringWithFormat:@"%@ %ld", a.request.URL.absoluteString, (long)a.navigationType]]; h([a.request.URL.host isEqual:@"no.example"] ? WKNavigationActionPolicyCancel : WKNavigationActionPolicyAllow); }
- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)n { self.finished++; } - (void)webView:(WKWebView *)w didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e { self.error = e; }
- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m { [self.log addObject:m.body]; }
- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m replyHandler:(void (^)(id, NSString *))r { if ([m.body isEqual:@"bad"]) r(nil, @"no!"); else r(@{@"twice": @([m.body intValue] * 2)}, nil); }
- (void)webView:(WKWebView *)w startURLSchemeTask:(id<WKURLSchemeTask>)t { NSData *d = [([t.request.URL.path hasSuffix:@"css"] ? @"body{background:#00ff00;margin:0}" : @"{\"from\":\"app\"}") dataUsingEncoding:NSUTF8StringEncoding]; [t didReceiveResponse:[[NSHTTPURLResponse alloc] initWithURL:t.request.URL statusCode:200 HTTPVersion:nil headerFields:@{@"Content-Type": [t.request.URL.path hasSuffix:@"css"] ? @"text/css" : @"application/json", @"X-Mine": @"yes"}]]; [t didReceiveData:d]; [t didFinish]; }
- (void)webView:(WKWebView *)w stopURLSchemeTask:(id<WKURLSchemeTask>)t {}
- (void)webView:(WKWebView *)w runJavaScriptConfirmPanelWithMessage:(NSString *)m initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(BOOL))h { [self.log addObject:m]; h(YES); }
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x { [self.keys addObject:k]; }
@end
static BOOL until(BOOL (^b)(void)) { for (int i = 0; i < 1000 && !b(); i++) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]]; return b(); }
static id js(WKWebView *w, NSString *s, NSError **e) { __block BOOL done = NO; __block id r; __block NSError *x; [w evaluateJavaScript:s completionHandler:^(id a, NSError *b) { r = a; x = b; done = YES; }]; until(^{ return done; }); if (e) *e = x; return r; }
static void click(WKWebView *w, NSPoint p) { for (int i = 0; i < 2; i++) { NSEvent *e = [NSEvent mouseEventWithType:i ? NSEventTypeLeftMouseUp : NSEventTypeLeftMouseDown location:[w convertPoint:p toView:nil] modifierFlags:0 timestamp:0 windowNumber:w.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]; i ? [w mouseUp:e] : [w mouseDown:e]; } }
@interface Old : NSObject @property int finished; @property (copy) NSString *title, *asked; @end
@implementation Old
- (void)webView:(WebView *)w didFinishLoadForFrame:(id)f { self.finished++; } - (void)webView:(WebView *)w didReceiveTitle:(NSString *)t forFrame:(id)f { self.title = t; }
- (void)webView:(WebView *)w decidePolicyForNavigationAction:(NSDictionary *)i request:(NSURLRequest *)r frame:(id)f decisionListener:(id)l { NSString *u = r.URL.absoluteString; if ([u hasPrefix:@"https"]) { self.asked = u; [l performSelector:@selector(ignore)]; } else [l performSelector:@selector(use)]; }
@end
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication]; D *d = [D new]; d.log = [NSMutableArray array]; d.keys = [NSMutableSet set]; WKWebViewConfiguration *c = [WKWebViewConfiguration new]; c.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore]; [c setURLSchemeHandler:d forURLScheme:@"mine"];
        [c.userContentController addUserScript:[[WKUserScript alloc] initWithSource:@"window.early = 40" injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]]; [c.userContentController addScriptMessageHandler:d name:@"note"]; [c.userContentController addScriptMessageHandlerWithReply:d contentWorld:WKContentWorld.pageWorld name:@"ask"];
        NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; WKWebView *w = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) configuration:c]; win.contentView = w; [win makeKeyAndOrderFront:nil]; w.navigationDelegate = d; w.UIDelegate = d; [w addObserver:d forKeyPath:@"title" options:0 context:NULL];
        [w loadHTMLString:@"<!DOCTYPE html><html><head><title>Uno ñ</title><link rel=stylesheet href='mine://x/a.css'></head><body><div style='background:#f00;width:100px;height:50px'></div><input id=i style='position:absolute;left:0;top:100px;width:200px'><a id=a href='https://no.example/' style='position:absolute;left:0;top:200px;font-size:40px'>link</a>"
            "<script>webkit.messageHandlers.note.postMessage({n: early + 2, l: [true, null, 'ñ']})</script></body></html>" baseURL:[NSURL URLWithString:@"mine://x/"]];
        BOOL there = until(^{ return (BOOL)(d.finished || d.error); }); if (d.error && [d.error.domain isEqual:WKErrorDomain]) { printf("no web engine here: libwebkit2gtk-4.1\n"); return 77; }
        OK(there && d.finished == 1 && [w.title isEqual:@"Uno ñ"] && [w.URL.absoluteString isEqual:@"mine://x/"] && !w.loading && w.estimatedProgress == 1 && [d.keys containsObject:@"title"]); OK([d.log containsObject:@"mine://x/ -1"] && [d.log containsObject:(@{@"n": @42, @"l": @[@YES, NSNull.null, @"ñ"]})]);
        NSError *e; OK([js(w, @"early + 1", &e) isEqual:@41] && !e && [js(w, @"({a: 'é', b: [1.5]})", NULL) isEqual:(@{@"a": @"é", @"b": @[@1.5]})] && js(w, @"undefined", &e) == nil && !e); OK(js(w, @"nothing.here", &e) == nil && [e.userInfo[@"WKJavaScriptExceptionMessage"] containsString:@"nothing"]);
        __block id r; __block BOOL done = NO; [w callAsyncJavaScript:@"const x = await webkit.messageHandlers.ask.postMessage(n); let y; try { await webkit.messageHandlers.ask.postMessage('bad') } catch (e) { y = String(e.message || e) } const f = await (await fetch('mine://x/j')).json(); return [x.twice, y, f.from, confirm('sure?')]" arguments:@{@"n": @21} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id a, NSError *b) { r = a ?: b; done = YES; }];
        OK(until(^{ return done; }) && [r isEqual:(@[@42, @"no!", @"app", @YES])] && [d.log containsObject:@"sure?"]); if (bad) NSLog(@"%@", r);
        // painted: the red box over the green of the program's style sheet
        __block NSImage *im; [w takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *i, NSError *x) { im = i; }]; until(^{ return (BOOL)(im != nil); }); NSBitmapImageRep *p = [NSBitmapImageRep imageRepWithData:im.TIFFRepresentation]; CGFloat k = p.pixelsWide / 400.; NSColor *red = [p colorAtX:(NSInteger)(50 * k) y:(NSInteger)(25 * k)], *green = [p colorAtX:(NSInteger)(300 * k) y:(NSInteger)(25 * k)]; OK(red.redComponent > .9 && red.greenComponent < .1 && green.greenComponent > .9 && green.redComponent < .1);
        click(w, NSMakePoint(50, 110)); [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.3]]; for (NSString *s in @[@"a", @"Ñ", @"!"]) for (int i = 0; i < 2; i++) { NSEvent *v = [NSEvent keyEventWithType:i ? NSEventTypeKeyUp : NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:win.windowNumber context:nil characters:s charactersIgnoringModifiers:s isARepeat:NO keyCode:200]; i ? [w keyUp:v] : [w keyDown:v]; }
        OK(until(^{ return [js(w, @"document.getElementById('i').value", NULL) isEqual:@"aÑ!"]; }));
        click(w, NSMakePoint(30, 225)); OK(until(^{ return [d.log containsObject:@"https://no.example/ 0"]; })); [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.2]]; OK([js(w, @"location.href", NULL) isEqual:@"mine://x/"]);
        [win setContentSize:NSMakeSize(500, 300)]; OK(until(^{ return [js(w, @"innerWidth", NULL) isEqual:@500]; })); w.pageZoom = 2; OK(until(^{ return [js(w, @"innerWidth", NULL) isEqual:@250]; }));
        [w removeObserver:d forKeyPath:@"title"];
        WebView *v = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)]; Old *o = [Old new]; [v setFrameLoadDelegate:o]; [v setPolicyDelegate:o]; [win.contentView addSubview:v]; [v.mainFrame loadHTMLString:@"<title>Old</title><p id=p>é</p>" baseURL:nil]; OK(until(^{ return (BOOL)(o.finished == 1); }) && [o.title isEqual:@"Old"]);
        OK([[v stringByEvaluatingJavaScriptFromString:@"document.getElementById('p').textContent"] isEqual:@"é"] && [[v stringByEvaluatingJavaScriptFromString:@"location.href = 'https://no.example/'; ''"] isEqual:@""]); OK(until(^{ return [o.asked isEqual:@"https://no.example/"]; }));
        // the scroll view around its document moves the page, and the page moves it
        [v.mainFrame loadHTMLString:@"<body style='margin:0;height:1000px'>" baseURL:nil]; OK(until(^{ return (BOOL)(o.finished == 2); })); NSScrollView *sv = [[[v.mainFrame valueForKey:@"frameView"] documentView] enclosingScrollView]; OK(sv && sv.documentView.frame.size.height == 1000);
        [sv.contentView setBoundsOrigin:NSMakePoint(0, 300)]; OK(until(^{ return [[v stringByEvaluatingJavaScriptFromString:@"scrollY"] isEqual:@"300"]; })); [v stringByEvaluatingJavaScriptFromString:@"scrollTo(0, 120)"]; OK(until(^{ return (BOOL)(sv.contentView.bounds.origin.y == 120); }));
    }
    printf(bad ? "WEB FAILED %d\n" : "WEB OK\n", bad); return bad;
}
