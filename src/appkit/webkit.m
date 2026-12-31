/* webkit.m — WebKit's classes. On Linux the pages are WebKitGTK's, in a process of its own (web.h, ../web_linux.cpp): what it paints comes as pixels,
 * and the mouse, the keys and the scripts go to it. Without it (Windows, or a Linux that has not WebKitGTK) a web view is an empty view that says so,
 * and its scripts answer with an error. */
#import "internal.h"
#import <WebKit/WebKit.h>
#include "../web.h"
#define K(n, v) NSString *const n = @v;
K(WKErrorDomain, "WKErrorDomain") K(WKWebsiteDataTypeDiskCache, "WKWebsiteDataTypeDiskCache") K(WKWebsiteDataTypeMemoryCache, "WKWebsiteDataTypeMemoryCache") K(WKWebsiteDataTypeCookies, "WKWebsiteDataTypeCookies") K(WKWebsiteDataTypeLocalStorage, "WKWebsiteDataTypeLocalStorage")
K(WKWebsiteDataTypeSessionStorage, "WKWebsiteDataTypeSessionStorage") K(WKWebsiteDataTypeIndexedDBDatabases, "WKWebsiteDataTypeIndexedDBDatabases") K(WebActionNavigationTypeKey, "WebActionNavigationTypeKey") K(WebActionOriginalURLKey, "WebActionOriginalURLKey") K(WebActionModifierFlagsKey, "WebActionModifierFlagsKey") K(WebActionButtonKey, "WebActionButtonKey")
static NSError *no_web(void) { return [NSError errorWithDomain:WKErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: @"Web content is not available in Scion"}]; }
#define LATER(...) dispatch_async(dispatch_get_main_queue(), ^{ __VA_ARGS__; })
@interface WebPreferences : NSObject @end
@implementation WebPreferences
+ (instancetype)standardPreferences { static WebPreferences *p; if (!p) p = [[self alloc] init]; return p; }
- (void)setJavaScriptEnabled:(BOOL)f {} - (void)setPlugInsEnabled:(BOOL)f {} - (void)setJavaEnabled:(BOOL)f {} - (void)setAutosaves:(BOOL)f {}
- (void)setStandardFontFamily:(NSString *)f {} - (void)setDefaultFontSize:(int)s {} - (void)setJavaScriptCanOpenWindowsAutomatically:(BOOL)f {}
@end
@implementation WKContentWorld
+ (WKContentWorld *)worldWithName:(NSString *)n { static NSMutableDictionary *all; if (!all) all = [[NSMutableDictionary alloc] init]; WKContentWorld *w = all[n]; if (!w) { w = [[[self alloc] init] autorelease]; w->_name = [n copy]; all[n] = w; } return w; }
+ (WKContentWorld *)pageWorld { return [self worldWithName:@"scion.page"]; } + (WKContentWorld *)defaultClientWorld { return [self worldWithName:@"scion.client"]; }
@end
@implementation WKUserScript
- (instancetype)initWithSource:(NSString *)s injectionTime:(NSInteger)t forMainFrameOnly:(BOOL)m inContentWorld:(WKContentWorld *)w { if ((self = [super init])) { _source = [s copy]; _injectionTime = t; _forMainFrameOnly = m; _contentWorld = [w retain]; } return self; }
- (instancetype)initWithSource:(NSString *)s injectionTime:(NSInteger)t forMainFrameOnly:(BOOL)m { return [self initWithSource:s injectionTime:t forMainFrameOnly:m inContentWorld:[WKContentWorld pageWorld]]; } - (id)copyWithZone:(NSZone *)z { return [self retain]; } - (void)dealloc { [_source release]; [_contentWorld release]; [super dealloc]; }
@end
@interface WKContentRuleList : NSObject @property (readonly, copy) NSString *identifier; @end
@implementation WKContentRuleList - (instancetype)_initNamed:(NSString *)n { _identifier = [n copy]; return self; } - (void)dealloc { [_identifier release]; [super dealloc]; } @end
@interface WKContentRuleListStore : NSObject { NSMutableDictionary *_all; } @end
@implementation WKContentRuleListStore
+ (instancetype)defaultStore { static id s; if (!s) s = [[self alloc] init]; return s; } + (instancetype)storeWithURL:(NSURL *)u { return [[[self alloc] init] autorelease]; } - (instancetype)init { if ((self = [super init])) _all = [[NSMutableDictionary alloc] init]; return self; } - (void)dealloc { [_all release]; [super dealloc]; }
- (void)compileContentRuleListForIdentifier:(NSString *)n encodedContentRuleList:(NSString *)r completionHandler:(void (^)(WKContentRuleList *, NSError *))h { WKContentRuleList *l = [[[WKContentRuleList alloc] _initNamed:n] autorelease]; _all[n] = l; LATER(h(l, nil)); }
- (void)lookUpContentRuleListForIdentifier:(NSString *)n completionHandler:(void (^)(WKContentRuleList *, NSError *))h { WKContentRuleList *l = _all[n]; LATER(h(l, l ? nil : [NSError errorWithDomain:WKErrorDomain code:7 userInfo:nil])); }
- (void)removeContentRuleListForIdentifier:(NSString *)n completionHandler:(void (^)(NSError *))h { [_all removeObjectForKey:n]; LATER(h(nil)); } - (void)getAvailableContentRuleListIdentifiers:(void (^)(NSArray *))h { NSArray *k = [_all allKeys]; LATER(h(k)); }
@end
@implementation WKUserContentController { NSMutableArray *_scripts; @public NSMutableDictionary *_handlers; }
- (instancetype)init { if ((self = [super init])) { _scripts = [[NSMutableArray alloc] init]; _handlers = [[NSMutableDictionary alloc] init]; } return self; } - (void)dealloc { [_scripts release]; [_handlers release]; [super dealloc]; }
static void changed(WKUserContentController *c);
- (NSArray *)userScripts { return [[_scripts copy] autorelease]; } - (void)addUserScript:(WKUserScript *)s { if (s) { [_scripts addObject:s]; changed(self); } } - (void)removeAllUserScripts { [_scripts removeAllObjects]; changed(self); }
/* name, and the world after a line's end -> the handler, its world, whether it answers */
static NSString *handler_key(NSString *n, WKContentWorld *w) { return w == [WKContentWorld pageWorld] ? n : [NSString stringWithFormat:@"%@\n%@", n, w.name]; }
- (void)_add:(id)h world:(WKContentWorld *)w name:(NSString *)n reply:(BOOL)r { if (!h || !n) return; NSString *k = handler_key(n, w); if (_handlers[k]) [NSException raise:NSInvalidArgumentException format:@"Attempt to add script message handler with name '%@' when one already exists.", n]; _handlers[k] = @[h, w, @(r), n]; changed(self); }
- (void)addScriptMessageHandler:(id)h name:(NSString *)n { [self _add:h world:[WKContentWorld pageWorld] name:n reply:NO]; } - (void)addScriptMessageHandler:(id)h contentWorld:(WKContentWorld *)w name:(NSString *)n { [self _add:h world:w name:n reply:NO]; } - (void)addScriptMessageHandlerWithReply:(id)h contentWorld:(WKContentWorld *)w name:(NSString *)n { [self _add:h world:w name:n reply:YES]; }
- (void)removeScriptMessageHandlerForName:(NSString *)n { [self removeScriptMessageHandlerForName:n contentWorld:[WKContentWorld pageWorld]]; } - (void)removeScriptMessageHandlerForName:(NSString *)n contentWorld:(WKContentWorld *)w { [_handlers removeObjectForKey:handler_key(n, w)]; changed(self); }
- (void)removeAllScriptMessageHandlers { [_handlers removeAllObjects]; changed(self); } - (void)removeAllScriptMessageHandlersFromContentWorld:(WKContentWorld *)w { for (NSString *k in _handlers.allKeys) if (_handlers[k][1] == w) [_handlers removeObjectForKey:k]; changed(self); }
- (void)addContentRuleList:(id)l {} - (void)removeContentRuleList:(id)l {} - (void)removeAllContentRuleLists {}
@end
@implementation WKPreferences { NSMutableDictionary *_more; } - (instancetype)init { if ((self = [super init])) { _javaScriptEnabled = _fraudulentWebsiteWarningEnabled = _textInteractionEnabled = YES; } return self; } - (void)dealloc { [_more release]; [super dealloc]; } - (id)copyWithZone:(NSZone *)z { return [self retain]; } - (BOOL)isElementFullscreenEnabled { return _elementFullscreenEnabled; }
- (void)_setDeveloperExtrasEnabled:(BOOL)f {}
- (void)setValue:(id)v forUndefinedKey:(NSString *)k { if (!_more) _more = [[NSMutableDictionary alloc] init]; if (v) _more[k] = v; } - (id)valueForUndefinedKey:(NSString *)k { return _more[k]; }   /* developerExtrasEnabled and such */
@end
@implementation WKWebpagePreferences - (instancetype)init { if ((self = [super init])) _allowsContentJavaScript = YES; return self; } @end
@implementation WKHTTPCookieStore
- (void)getAllCookies:(void (^)(NSArray *))h { LATER(h(@[])); } - (void)setCookie:(id)c completionHandler:(void (^)(void))h { if (h) LATER(h()); } - (void)deleteCookie:(id)c completionHandler:(void (^)(void))h { if (h) LATER(h()); } - (void)addObserver:(id)o {} - (void)removeObserver:(id)o {} @end
@interface WKWebsiteDataRecord : NSObject @end @implementation WKWebsiteDataRecord - (NSString *)displayName { return @""; } - (NSSet *)dataTypes { return [NSSet set]; } @end
@implementation WKWebsiteDataStore
- (instancetype)init { if ((self = [super init])) _httpCookieStore = [[WKHTTPCookieStore alloc] init]; return self; } - (void)dealloc { [_httpCookieStore release]; [_proxyConfigurations release]; [super dealloc]; }
+ (instancetype)defaultDataStore { static WKWebsiteDataStore *s; if (!s) { s = [[self alloc] init]; s->_persistent = YES; } return s; } + (instancetype)nonPersistentDataStore { return [[[self alloc] init] autorelease]; } + (instancetype)dataStoreForIdentifier:(NSUUID *)i { WKWebsiteDataStore *s = [self nonPersistentDataStore]; s->_persistent = YES; return s; }
+ (NSSet *)allWebsiteDataTypes { return [NSSet setWithObjects:WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeCookies, WKWebsiteDataTypeLocalStorage, WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeIndexedDBDatabases, nil]; }
- (void)fetchDataRecordsOfTypes:(NSSet *)t completionHandler:(void (^)(NSArray *))h { LATER(h(@[])); } - (void)removeDataOfTypes:(NSSet *)t modifiedSince:(NSDate *)d completionHandler:(void (^)(void))h { LATER(h()); } - (void)removeDataOfTypes:(NSSet *)t forDataRecords:(NSArray *)r completionHandler:(void (^)(void))h { LATER(h()); }
@end
@implementation WKProcessPool @end
@implementation WKNavigation @end
@interface WKBackForwardListItem : NSObject @end @implementation WKBackForwardListItem @end
@interface WKBackForwardList : NSObject @end @implementation WKBackForwardList - (id)currentItem { return nil; } - (id)backItem { return nil; } - (id)forwardItem { return nil; } - (NSArray *)backList { return @[]; } - (NSArray *)forwardList { return @[]; } @end
@implementation WKSnapshotConfiguration - (void)dealloc { [_snapshotWidth release]; [super dealloc]; } @end
@interface WKPDFConfiguration : NSObject @property CGRect rect; @end @implementation WKPDFConfiguration @end
@implementation WKFindConfiguration - (instancetype)init { if ((self = [super init])) _wraps = YES; return self; } @end
@implementation WKFindResult { @public BOOL _found; } - (BOOL)matchFound { return _found; } @end
static BOOL mw_is_dark(NSView *v) { return [v.effectiveAppearance.name rangeOfString:@"Dark"].location != NSNotFound; }
@implementation WKWebViewConfiguration { @public NSMutableDictionary *_schemes, *_more; } - (BOOL)allowsInlinePredictions { return NO; } - (void)setAllowsInlinePredictions:(BOOL)f {}
@synthesize defaultWebpagePreferences = _page; - (void)setDefaultWebpagePreferences:(WKWebpagePreferences *)p { [p retain]; [_page release]; _page = p; }
- (instancetype)init { if ((self = [super init])) { _userContentController = [[WKUserContentController alloc] init]; _preferences = [[WKPreferences alloc] init]; _websiteDataStore = [[WKWebsiteDataStore defaultDataStore] retain]; _processPool = [[WKProcessPool alloc] init]; _page = [[WKWebpagePreferences alloc] init]; } return self; }
- (void)dealloc { [_userContentController release]; [_preferences release]; [_websiteDataStore release]; [_processPool release]; [_applicationNameForUserAgent release]; [_page release]; [_schemes release]; [_more release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; } - (void)setURLSchemeHandler:(id)h forURLScheme:(NSString *)s { if (!_schemes) _schemes = [[NSMutableDictionary alloc] init]; s = s.lowercaseString; if (h) _schemes[s] = h; else [_schemes removeObjectForKey:s]; } - (id)urlSchemeHandlerForURLScheme:(NSString *)s { return _schemes[s.lowercaseString]; }
- (void)setValue:(id)v forUndefinedKey:(NSString *)k { if (!_more) _more = [[NSMutableDictionary alloc] init]; if (v) _more[k] = v; } - (id)valueForUndefinedKey:(NSString *)k { return _more[k]; }
@end

/* ======================================================================= what is said of a page */
@implementation WKSecurityOrigin { @public NSURL *_u; } - (void)dealloc { [_u release]; [super dealloc]; } - (NSString *)protocol { return _u.scheme ?: @""; } - (NSString *)host { return _u.host ?: @""; } - (NSInteger)port { return _u.port.integerValue; } @end
@implementation WKFrameInfo { @public BOOL _main; } @synthesize request = _request, webView = _webView;
static WKFrameInfo *frame_info(WKWebView *w, NSURL *u) { WKFrameInfo *f = [[[WKFrameInfo alloc] init] autorelease]; f->_main = YES; f->_webView = w; f->_request = [[NSURLRequest alloc] initWithURL:u ?: [NSURL URLWithString:@"about:blank"]]; return f; }   /* ponytail: always the main frame */
- (void)dealloc { [_request release]; [super dealloc]; } - (BOOL)isMainFrame { return _main; } - (id)copyWithZone:(NSZone *)z { return [self retain]; } - (WKSecurityOrigin *)securityOrigin { WKSecurityOrigin *o = [[[WKSecurityOrigin alloc] init] autorelease]; o->_u = [_request.URL retain]; return o; }
@end
@implementation WKScriptMessage { @public id _body; WKWebView *_webView; WKFrameInfo *_frameInfo; NSString *_name; WKContentWorld *_world; } @synthesize body = _body, webView = _webView, frameInfo = _frameInfo, name = _name, world = _world; - (void)dealloc { [_body release]; [_frameInfo release]; [_name release]; [_world release]; [super dealloc]; } @end
@implementation WKNavigationAction { @public WKFrameInfo *_from, *_to; NSInteger _type, _button; NSURLRequest *_req; NSUInteger _mods; }
- (void)dealloc { [_from release]; [_to release]; [_req release]; [super dealloc]; } - (WKFrameInfo *)sourceFrame { return _from; } - (WKFrameInfo *)targetFrame { return _to; } - (WKNavigationType)navigationType { return _type; } - (NSURLRequest *)request { return _req; } - (BOOL)shouldPerformDownload { return NO; } - (NSEventModifierFlags)modifierFlags { return _mods; } - (NSInteger)buttonNumber { return _button; }
@end
@implementation WKNavigationResponse { @public NSURLResponse *_r; BOOL _can; } - (void)dealloc { [_r release]; [super dealloc]; } - (BOOL)isForMainFrame { return YES; } - (NSURLResponse *)response { return _r; } - (BOOL)canShowMIMEType { return _can; } @end
@implementation WKWindowFeatures - (NSNumber *)width { return nil; } - (NSNumber *)height { return nil; } - (NSNumber *)x { return nil; } - (NSNumber *)y { return nil; } - (NSNumber *)menuBarVisibility { return nil; } - (NSNumber *)statusBarVisibility { return nil; } - (NSNumber *)toolbarsVisibility { return nil; } - (NSNumber *)allowsResizing { return nil; } @end

/* ======================================================================= the messages (web.h) */
static NSMutableDictionary *g_webs;   /* a view's number -> the view, not kept */
static void tell(NSArray *fields) {
    NSMutableData *b = [NSMutableData data]; for (id f in fields) { NSData *d = [f isKindOfClass:[NSData class]] ? f : [([f isKindOfClass:[NSString class]] ? f : [f stringValue]) dataUsingEncoding:NSUTF8StringEncoding]; uint32_t n = (uint32_t)d.length; [b appendBytes:&n length:4]; [b appendData:d]; }
    ui(UI_WEB, WEB_SEND, U(b.bytes), b.length, 0, 0);
}
@interface WKWebView (Heard) - (void)_heard:(NSArray *)m; @end
static NSString *txt(NSArray *m, NSUInteger i) { return i < m.count ? [[[NSString alloc] initWithData:m[i] encoding:NSUTF8StringEncoding] autorelease] ?: @"" : @""; }
static void *listen_web(void *x) {   /* a thread of its own: each message goes to the main one */
    void *p = NULL; int64_t n;
    while ((n = ui(UI_WEB, WEB_NEXT, U(&p), 0, 0, 0)) > 0) @autoreleasepool {
        NSData *all = [NSData dataWithBytes:p length:(NSUInteger)n]; ui(UI_FREE, U(p), 0, 0, 0, 0); const uint8_t *b = all.bytes; NSMutableArray *m = [NSMutableArray array];
        for (int64_t i = 0; i + 4 <= n;) { uint32_t k; memcpy(&k, b + i, 4); i += 4; if (k > n - i) break; [m addObject:[all subdataWithRange:NSMakeRange((NSUInteger)i, k)]]; i += k; }
        if (m.count > 1) dispatch_async(dispatch_get_main_queue(), ^{ WKWebView *w = [[[g_webs[@(txt(m, 1).intValue)] nonretainedObjectValue] retain] autorelease]; [w _heard:m]; });
    }
    fprintf(stderr, "[scion] the process that shows web pages has ended\n"); return NULL;
}
static BOOL g_get_edge;   /* Windows, with nothing to show pages with */
static BOOL has_web(void) {
    static int has = -1; if (has >= 0) return has;
    int64_t is = ui(UI_WEB, WEB_OPEN, 0, 0, 0, 0); has = is == 1; g_get_edge = is < 0; if (has) { g_webs = [[NSMutableDictionary alloc] init]; [NSThread detachNewThreadWithBlock:^{ listen_web(NULL); }]; }
    else fprintf(stderr, "[scion] this program shows web pages. Their place stays empty: on Linux they need WebKitGTK (the package libwebkit2gtk-4.1-0, webkit2gtk-4.1 or webkit2gtk4.1) or Chromium, on Windows Edge, Chrome, Brave, Opera or WebView2\n"); return has;
}
static id from_json(NSString *s) { if (!s.length) return nil; NSArray *a = [NSJSONSerialization JSONObjectWithData:[[NSString stringWithFormat:@"[%@]", s] dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL]; return a.count ? a[0] : nil; }
static NSString *to_json(id o) { if (!o || ![NSJSONSerialization isValidJSONObject:@[o]]) return nil; NSString *s = [[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:@[o] options:0 error:NULL] encoding:NSUTF8StringEncoding] autorelease]; return [s substringWithRange:NSMakeRange(1, s.length - 2)]; }

/* a request that the page makes of a scheme of the program's. ponytail: the page has the answer when it is whole */
@interface ScionSchemeTask : NSObject <WKURLSchemeTask> { @public NSURLRequest *_request; NSString *_ask; NSURLResponse *_r; NSMutableData *_d; BOOL _done; } @end
@implementation ScionSchemeTask @synthesize request = _request;
- (void)dealloc { [_request release]; [_ask release]; [_r release]; [_d release]; [super dealloc]; }
- (void)didReceiveResponse:(NSURLResponse *)r { if (r != _r) { [_r release]; _r = [r retain]; } } - (void)didReceiveData:(NSData *)d { if (!_d) _d = [[NSMutableData alloc] init]; [_d appendData:d]; }
- (void)didFinish {
    if (_done) return; _done = YES; NSHTTPURLResponse *h = [_r isKindOfClass:[NSHTTPURLResponse class]] ? (id)_r : nil; NSMutableArray *m = [NSMutableArray arrayWithArray:@[@"answer", _ask, @"1", @(h ? h.statusCode : 200), _r.MIMEType ?: @"", _d ?: [NSData data]]];
    for (NSString *k in h.allHeaderFields) { [m addObject:k]; [m addObject:[h.allHeaderFields[k] description]]; } tell(m);
}
- (void)didFailWithError:(NSError *)e { if (_done) return; _done = YES; tell(@[@"answer", _ask, @"0", e.localizedDescription ?: @"failed"]); }
@end

/* ======================================================================= the view */
@implementation WKWebView {
    int _id, _w, _h; BOOL _clear, _failed, _loading, _back, _forward; uint8_t *_px; NSMutableDictionary *_asks; int _nask; NSString *_title; NSURL *_url; double _progress; WKNavigation *_nav; NSTrackingArea *_area; NSEvent *_last; void (^_find)(WKFindResult *);
}
@synthesize pageZoom = _pageZoom, magnification = _magnification, customUserAgent = _customUserAgent;
+ (BOOL)handlesURLScheme:(NSString *)s { return [@[@"http", @"https", @"file", @"about", @"data", @"blob", @"ftp"] containsObject:s.lowercaseString]; }
- (instancetype)initWithFrame:(NSRect)r configuration:(WKWebViewConfiguration *)c { if ((self = [super initWithFrame:r])) { _configuration = [c ?: [[[WKWebViewConfiguration alloc] init] autorelease] retain]; _pageZoom = _magnification = 1; } return self; }
- (instancetype)initWithFrame:(NSRect)r { return [self initWithFrame:r configuration:nil]; }
- (instancetype)initWithCoder:(NSCoder *)c { if ((self = [super initWithCoder:c])) { _configuration = [[WKWebViewConfiguration alloc] init]; _pageZoom = _magnification = 1; } return self; }
- (void)dealloc {
    if (_id) { [g_webs removeObjectForKey:@(_id)]; tell(@[@"end", @(_id)]); } free(_px); for (id k in _asks) ((void (^)(id, NSError *))_asks[k])(nil, no_web());
    [_configuration release]; [_customUserAgent release]; [_underPageBackgroundColor release]; [_mediaType release]; [_asks release]; [_title release]; [_url release]; [_nav release]; [_area release]; [_last release]; [_find release]; [super dealloc];
}
- (BOOL)isFlipped { return YES; } - (BOOL)acceptsFirstResponder { return YES; } - (BOOL)isOpaque { return NO; }
- (CGFloat)_scale { return self.window ? self.window.backingScaleFactor : mw_scale0(); }
- (NSString *)_zoom { return [NSString stringWithFormat:@"%.6g", self._scale * _pageZoom * _magnification]; }
/* the page's other half, made when there is something to show */
- (BOOL)_make {
    if (_id) return YES; if (!has_web()) return NO; static int ids; _id = ++ids; g_webs[@(_id)] = [NSValue valueWithNonretainedObject:self]; CGFloat s = self._scale; _w = MAX(1, (int)lround(self.bounds.size.width * s)); _h = MAX(1, (int)lround(self.bounds.size.height * s)); NSString *dir = @"";
    if (_configuration.websiteDataStore.persistent) { dir = [NSHomeDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"Library/WebKit/%@/WebsiteData", [NSBundle mainBundle].bundleIdentifier ?: [NSProcessInfo processInfo].processName]]; if (![[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]) dir = @""; }
    NSMutableArray *m = [NSMutableArray arrayWithArray:@[@"new", @(_id), @(_w), @(_h), self._zoom, dir, @((_clear ? 1 : 0) | (mw_is_dark(self) ? 2 : 0)), _customUserAgent ?: @"", _configuration.applicationNameForUserAgent ?: @""]]; for (NSString *k in _configuration->_schemes) [m addObject:k]; tell(m); [self _content];
    if (self.window.firstResponder == self) tell(@[@"focus", @(_id), @"1"]); return YES;
}
- (void)_content {
    if (!_id) return; WKUserContentController *c = _configuration.userContentController; NSMutableArray *m = [NSMutableArray arrayWithArray:@[@"content", @(_id)]]; WKContentWorld *page = [WKContentWorld pageWorld];
    for (WKUserScript *s in c.userScripts) [m addObjectsFromArray:@[@"s", s.source ?: @"", @(s.injectionTime), s.forMainFrameOnly ? @"1" : @"0", !s.contentWorld || s.contentWorld == page ? @"" : s.contentWorld.name]];
    for (NSArray *h in c->_handlers.allValues) [m addObjectsFromArray:@[@"h", h[3], h[1] == page ? @"" : [h[1] name]]]; tell(m);
}
static void changed(WKUserContentController *c) { for (NSValue *v in g_webs.allValues) { WKWebView *w = v.nonretainedObjectValue; if (w.configuration.userContentController == c) [w _content]; } }
- (void)_fit { if (!_id) return; CGFloat s = self._scale; int w = MAX(1, (int)lround(self.bounds.size.width * s)), h = MAX(1, (int)lround(self.bounds.size.height * s)); tell(@[@"size", @(_id), @(w), @(h), self._zoom]); }
- (void)setFrameSize:(NSSize)s { NSSize was = self.frame.size; [super setFrameSize:s]; if (!NSEqualSizes(was, s)) [self _fit]; }
- (void)viewDidMoveToWindow { [super viewDidMoveToWindow]; [self _fit]; } - (void)viewDidChangeBackingProperties { [super viewDidChangeBackingProperties]; [self _fit]; }
- (void)setPageZoom:(CGFloat)z { _pageZoom = z > 0 ? z : 1; [self _fit]; } - (void)setMagnification:(CGFloat)z { _magnification = z > 0 ? z : 1; [self _fit]; } - (void)setMagnification:(CGFloat)m centeredAtPoint:(CGPoint)p { self.magnification = m; }
- (void)setCustomUserAgent:(NSString *)a { if (a == _customUserAgent) return; [_customUserAgent release]; _customUserAgent = [a copy]; if (_id) tell(@[@"agent", @(_id), a ?: @""]); }
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; if (_id) tell(@[@"dark", @(_id), @(mw_is_dark(self))]); }
- (void)setValue:(id)v forKey:(NSString *)k { if (![k isEqualToString:@"drawsBackground"]) { [super setValue:v forKey:k]; return; } _clear = ![v boolValue]; if (_id) tell(@[@"clear", @(_id), _clear ? @"1" : @"0"]); }
- (id)valueForKey:(NSString *)k { return [k isEqualToString:@"drawsBackground"] ? (id)@(!_clear) : [super valueForKey:k]; } - (void)_setDrawsBackground:(BOOL)f { [self setValue:@(f) forKey:@"drawsBackground"]; } - (BOOL)_drawsBackground { return !_clear; }

/* ---------------- loading ---------------- */
- (WKNavigation *)_load:(NSArray *)m { if (![self _make]) { WKNavigation *n = [[[WKNavigation alloc] init] autorelease]; id d = _navigationDelegate; if ([d respondsToSelector:@selector(webView:didFailProvisionalNavigation:withError:)]) LATER([_navigationDelegate webView:self didFailProvisionalNavigation:n withError:no_web()]); return n; } [_nav release]; _nav = [[WKNavigation alloc] init]; _failed = NO; tell(m); return [[_nav retain] autorelease]; }
- (WKNavigation *)loadHTMLString:(NSString *)s baseURL:(NSURL *)u { if (![self _make]) return [self _load:nil]; return [self _load:@[@"html", @(_id), s ?: @"", u.absoluteString ?: @""]]; }
- (WKNavigation *)loadRequest:(NSURLRequest *)r { if (![self _make]) return [self _load:nil]; NSMutableArray *m = [NSMutableArray arrayWithArray:@[@"request", @(_id), r.URL.absoluteString ?: @"about:blank"]]; NSDictionary *h = r.allHTTPHeaderFields; for (NSString *k in h) { [m addObject:k]; [m addObject:h[k]]; } return [self _load:m]; }   /* ponytail: always a GET */
- (WKNavigation *)loadFileURL:(NSURL *)u allowingReadAccessToURL:(NSURL *)a { return [self loadRequest:[NSURLRequest requestWithURL:u]]; }
- (WKNavigation *)loadData:(NSData *)d MIMEType:(NSString *)m characterEncodingName:(NSString *)e baseURL:(NSURL *)u { if (![self _make]) return [self _load:nil]; return [self _load:@[@"bytes", @(_id), d ?: [NSData data], m ?: @"", e ?: @"", u.absoluteString ?: @""]]; }
- (WKNavigation *)loadSimulatedRequest:(NSURLRequest *)r responseHTMLString:(NSString *)s { return [self loadHTMLString:s baseURL:r.URL]; }
- (WKNavigation *)_go:(NSString *)w { return _id ? [self _load:@[@"go", @(_id), w]] : nil; }
- (WKNavigation *)goBack { return _back ? [self _go:@"back"] : nil; } - (WKNavigation *)goForward { return _forward ? [self _go:@"forward"] : nil; } - (WKNavigation *)reload { return [self _go:@"reload"]; } - (WKNavigation *)reloadFromOrigin { return [self _go:@"origin"]; } - (void)stopLoading { if (_id) tell(@[@"go", @(_id), @"stop"]); }
- (id)goToBackForwardListItem:(id)i { return nil; } - (IBAction)goBack:(id)s { [self goBack]; } - (IBAction)goForward:(id)s { [self goForward]; } - (IBAction)reload:(id)s { [self reload]; } - (IBAction)reloadFromOrigin:(id)s { [self reloadFromOrigin]; } - (IBAction)stopLoading:(id)s { [self stopLoading]; }
- (WKBackForwardList *)backForwardList { return [[[WKBackForwardList alloc] init] autorelease]; }
- (BOOL)isLoading { return _loading; } - (double)estimatedProgress { return _progress; } - (NSURL *)URL { return _url; } - (NSString *)title { return _title; } - (BOOL)hasOnlySecureContent { return [_url.scheme isEqualToString:@"https"]; } - (BOOL)canGoBack { return _back; } - (BOOL)canGoForward { return _forward; }
- (void)closeAllMediaPresentationsWithCompletionHandler:(void (^)(void))h { if (h) h(); } - (void)pauseAllMediaPlaybackWithCompletionHandler:(void (^)(void))h { if (h) h(); }

/* ---------------- scripts ---------------- */
- (void)_run:(NSString *)op world:(WKContentWorld *)w script:(NSString *)s then:(void (^)(id, NSError *))h {
    if (![self _make]) { if (h) LATER(h(nil, no_web())); return; } int k = ++_nask; if (!_asks) _asks = [[NSMutableDictionary alloc] init]; if (h) _asks[@(k)] = [[h copy] autorelease]; tell(@[op, @(_id), @(k), !w || w == [WKContentWorld pageWorld] ? @"" : w.name, s ?: @""]);
}
- (void)evaluateJavaScript:(NSString *)s completionHandler:(void (^)(id, NSError *))h { [self _run:@"eval" world:nil script:s then:h]; } - (void)evaluateJavaScript:(NSString *)s inFrame:(id)f inContentWorld:(WKContentWorld *)w completionHandler:(void (^)(id, NSError *))h { [self _run:@"eval" world:w script:s then:h]; }
- (void)callAsyncJavaScript:(NSString *)s arguments:(NSDictionary *)a inFrame:(id)f inContentWorld:(WKContentWorld *)w completionHandler:(void (^)(id, NSError *))h {
    NSMutableString *b = [NSMutableString string]; for (NSString *k in a) { NSString *j = to_json(a[k]); if (!j) { if (h) LATER(h(nil, [NSError errorWithDomain:WKErrorDomain code:8 userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"The argument %@ cannot be given to a script", k]}])); return; } [b appendFormat:@"let %@ = %@;", k, j]; } [b appendString:s ?: @""]; [self _run:@"call" world:w script:b then:h];
}
- (void)takeSnapshotWithConfiguration:(WKSnapshotConfiguration *)c completionHandler:(void (^)(NSImage *, NSError *))h {
    __block NSImage *(^take)(void) = ^NSImage *{ if (!_px) return nil; CGImageRef i = [self _picture]; CGFloat s = self._scale; CGRect r = c ? c.rect : CGRectNull; NSSize z = NSMakeSize(_w / s, _h / s); if (!CGRectIsNull(r) && !CGRectIsEmpty(r)) { CGImageRef k = CGImageCreateWithImageInRect(i, CGRectMake(r.origin.x * s, r.origin.y * s, r.size.width * s, r.size.height * s)); CGImageRelease(i); i = k; z = NSSizeFromCGSize(r.size); } if (c.snapshotWidth && z.width > 0) z = NSMakeSize(c.snapshotWidth.doubleValue, z.height * c.snapshotWidth.doubleValue / z.width); NSImage *n = i ? [[[NSImage alloc] initWithCGImage:i size:z] autorelease] : nil; CGImageRelease(i); return n; };
    /* what has been asked of the page before is painted by then; the first picture of a page may take longer (a browser, on a screen with another scale) */
    __block int left = 40; take = [take copy]; h = [h copy];
    [NSTimer scheduledTimerWithTimeInterval:.15 repeats:YES block:^(NSTimer *t) { if (left < 0 || (!_px && --left > 0 && has_web())) return; left = -1; NSImage *n = take(); h(n, n ? nil : no_web()); [take release]; [h release]; [t invalidate]; }];
}
- (void)createPDFWithConfiguration:(id)c completionHandler:(void (^)(NSData *, NSError *))h { LATER(h(nil, no_web())); }
- (void)findString:(NSString *)s withConfiguration:(WKFindConfiguration *)c completionHandler:(void (^)(WKFindResult *))h { if (![self _make]) { LATER(h([[[WKFindResult alloc] init] autorelease])); return; } [_find release]; _find = [h copy]; tell(@[@"find", @(_id), s ?: @"", @((c.caseSensitive ? 0 : 1) | (c.backwards ? 8 : 0) | (!c || c.wraps ? 16 : 0))]); }

/* ---------------- what is heard ---------------- */
- (void)_set:(NSString *)k to:(void (^)(void))b { [self willChangeValueForKey:k]; b(); [self didChangeValueForKey:k]; }
- (void)_setLoading:(BOOL)f { if (f != _loading) [self _set:@"loading" to:^{ _loading = f; }]; }
- (NSURLRequest *)_request:(NSArray *)m at:(NSUInteger)i { NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:txt(m, i)] ?: [NSURL URLWithString:@"about:blank"]]; NSString *v = txt(m, i + 1); if (v.length) r.HTTPMethod = v; return r; }
- (void)_policy:(NSArray *)m {   /* "policy" id ask kind uri method type button modifiers mime status shown */
    NSString *ask = txt(m, 2); int kind = txt(m, 3).intValue; id nd = _navigationDelegate; void (^say)(BOOL) = ^(BOOL yes) { tell(@[@"answer", ask, yes ? @"1" : @"0"]); };
    if (kind == 2) {
        BOOL can = txt(m, 11).boolValue; if (![nd respondsToSelector:@selector(webView:decidePolicyForNavigationResponse:decisionHandler:)]) { say(can); return; } WKNavigationResponse *r = [[[WKNavigationResponse alloc] init] autorelease]; r->_can = can; NSURL *u = [NSURL URLWithString:txt(m, 4)] ?: [NSURL URLWithString:@"about:blank"]; int st = txt(m, 10).intValue;
        r->_r = st ? [[NSHTTPURLResponse alloc] initWithURL:u statusCode:st HTTPVersion:@"HTTP/1.1" headerFields:@{@"Content-Type": txt(m, 9)}] : [[NSURLResponse alloc] initWithURL:u MIMEType:txt(m, 9) expectedContentLength:-1 textEncodingName:nil]; [nd webView:self decidePolicyForNavigationResponse:r decisionHandler:^(WKNavigationResponsePolicy p) { say(p == WKNavigationResponsePolicyAllow); }]; return;
    }
    WKNavigationAction *a = [[[WKNavigationAction alloc] init] autorelease]; a->_req = [[self _request:m at:4] retain]; a->_type = txt(m, 6).integerValue; int bt = txt(m, 7).intValue; a->_button = bt == 0 ? 0 : 1 << (bt == 3 ? 1 : bt == 2 ? 2 : 0); unsigned g = (unsigned)txt(m, 8).intValue; a->_mods = (g & 1 ? NSEventModifierFlagShift : 0) | (g & 4 ? NSEventModifierFlagCommand : 0) | (g & 8 ? NSEventModifierFlagOption : 0); a->_from = [frame_info(self, _url) retain]; if (kind == 0) a->_to = [frame_info(self, _url) retain];
    void (^then)(NSInteger) = ^(NSInteger p) {
        if (kind == 0) { say(p == WKNavigationActionPolicyAllow); return; } say(NO); id ud = _UIDelegate; if (p != WKNavigationActionPolicyAllow || ![ud respondsToSelector:@selector(webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:)]) return;
        WKWebView *w = [ud webView:self createWebViewWithConfiguration:_configuration forNavigationAction:a windowFeatures:[[[WKWindowFeatures alloc] init] autorelease]]; if (w && w != self) [w loadRequest:a->_req];
    };
    if ([nd respondsToSelector:@selector(webView:decidePolicyForNavigationAction:preferences:decisionHandler:)]) [nd webView:self decidePolicyForNavigationAction:a preferences:_configuration.defaultWebpagePreferences decisionHandler:^(WKNavigationActionPolicy p, WKWebpagePreferences *w) { then(p); }];
    else if ([nd respondsToSelector:@selector(webView:decidePolicyForNavigationAction:decisionHandler:)]) [nd webView:self decidePolicyForNavigationAction:a decisionHandler:^(WKNavigationActionPolicy p) { then(p); }]; else then(WKNavigationActionPolicyAllow);
}
- (void)_message:(NSArray *)m {   /* "message" id ask name world body */
    NSString *ask = txt(m, 2), *n = txt(m, 3), *w = txt(m, 4); WKUserContentController *c = _configuration.userContentController; NSArray *h = w.length ? nil : c->_handlers[n]; if (!h) for (NSArray *x in c->_handlers.allValues) if ([x[3] isEqualToString:n]) h = x; if (!h) { tell(@[@"answer", ask, @"0", @"there is no handler"]); return; }
    WKScriptMessage *s = [[[WKScriptMessage alloc] init] autorelease]; s->_body = [from_json(txt(m, 5)) ?: [NSNull null] retain]; s->_webView = self; s->_frameInfo = [frame_info(self, _url) retain]; s->_name = [n copy]; s->_world = [h[1] retain];
    if (![h[2] boolValue]) { tell(@[@"answer", ask, @"1"]); [h[0] userContentController:c didReceiveScriptMessage:s]; return; }
    [h[0] userContentController:c didReceiveScriptMessage:s replyHandler:^(id r, NSString *e) { if (e) tell(@[@"answer", ask, @"0", e]); else tell(@[@"answer", ask, @"1", r ? to_json(r) ?: @"null" : @""]); }];
}
- (void)_dialog:(NSArray *)m {   /* "dialog" id ask type(0 alert, 1 confirm, 2 prompt, 3 before leaving) text default */
    NSString *ask = txt(m, 2), *t = txt(m, 4); int k = txt(m, 3).intValue; id d = _UIDelegate; WKFrameInfo *f = frame_info(self, _url);
    if (k == 0 && [d respondsToSelector:@selector(webView:runJavaScriptAlertPanelWithMessage:initiatedByFrame:completionHandler:)]) [d webView:self runJavaScriptAlertPanelWithMessage:t initiatedByFrame:f completionHandler:^{ tell(@[@"answer", ask, @"1"]); }];
    else if (k == 1 && [d respondsToSelector:@selector(webView:runJavaScriptConfirmPanelWithMessage:initiatedByFrame:completionHandler:)]) [d webView:self runJavaScriptConfirmPanelWithMessage:t initiatedByFrame:f completionHandler:^(BOOL y) { tell(@[@"answer", ask, y ? @"1" : @"0"]); }];
    else if (k == 2 && [d respondsToSelector:@selector(webView:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:completionHandler:)]) [d webView:self runJavaScriptTextInputPanelWithPrompt:t defaultText:txt(m, 5) initiatedByFrame:f completionHandler:^(NSString *r) { tell(r ? @[@"answer", ask, @"1", r] : @[@"answer", ask, @"0"]); }];
    else tell(@[@"answer", ask, k == 3 ? @"1" : @"0"]);
}
- (void)_edit:(NSString *)c { if (_id) tell(@[@"edit", @(_id), c]); }
#define EDIT(sel, name) - (IBAction)sel:(id)s { [self _edit:@name]; }
EDIT(copy, "Copy") EDIT(cut, "Cut") EDIT(paste, "Paste") EDIT(pasteAsPlainText, "PasteAsPlainText") EDIT(selectAll, "SelectAll") EDIT(undo, "Undo") EDIT(redo, "Redo") EDIT(delete, "Delete")
- (void)_openLink:(NSMenuItem *)i { [self loadRequest:[NSURLRequest requestWithURL:i.representedObject]]; } - (void)_copyLink:(NSMenuItem *)i { NSPasteboard *p = [NSPasteboard generalPasteboard]; [p clearContents]; [p setString:[i.representedObject absoluteString] forType:NSPasteboardTypeString]; }
- (void)_context:(NSArray *)m {   /* "context" id editable selection link image */
    NSMenu *n = [[[NSMenu alloc] initWithTitle:@""] autorelease]; BOOL ed = txt(m, 2).boolValue, sel = txt(m, 3).boolValue; NSURL *l = txt(m, 4).length ? [NSURL URLWithString:txt(m, 4)] : nil;
    void (^add)(NSString *, SEL, id) = ^(NSString *t, SEL s, id o) { NSMenuItem *i = [n addItemWithTitle:t action:s keyEquivalent:@""]; i.target = self; i.representedObject = o; };
    if (l) { add(@"Open Link", @selector(_openLink:), l); add(@"Copy Link", @selector(_copyLink:), l); } if (ed && sel) add(@"Cut", @selector(cut:), nil); if (sel) add(@"Copy", @selector(copy:), nil); if (ed) { add(@"Paste", @selector(paste:), nil); add(@"Select All", @selector(selectAll:), nil); }
    if (!n.numberOfItems) { if (_back) add(@"Back", @selector(goBack:), nil); if (_forward) add(@"Forward", @selector(goForward:), nil); add(@"Reload", @selector(reload:), nil); }
    if ([self respondsToSelector:@selector(willOpenMenu:withEvent:)]) [(id)self willOpenMenu:n withEvent:_last]; if (n.numberOfItems) [n popUpMenuPositioningItem:nil atLocation:[self convertPoint:_last.locationInWindow fromView:nil] inView:self];
}
- (void)_chosen:(NSMenuItem *)i { objc_setAssociatedObject(i.menu, "mw_web", @(i.tag), OBJC_ASSOCIATION_RETAIN); }
- (void)_options:(NSArray *)m {   /* "options" id ask x y, then the label and the kind of each */
    NSMenu *n = [[[NSMenu alloc] initWithTitle:@""] autorelease]; n.autoenablesItems = NO; for (NSUInteger i = 5; i + 1 < m.count; i += 2) { NSString *k = txt(m, i + 1); NSMenuItem *x = [n addItemWithTitle:txt(m, i) action:@selector(_chosen:) keyEquivalent:@""]; x.target = self; x.tag = (NSInteger)(i - 5) / 2; x.enabled = [k isEqualToString:@"-"] || [k isEqualToString:@"s"]; if ([k isEqualToString:@"s"]) x.state = NSControlStateValueOn; }
    CGFloat s = self._scale; [n popUpMenuPositioningItem:nil atLocation:NSMakePoint(txt(m, 3).doubleValue / s, txt(m, 4).doubleValue / s) inView:self]; NSNumber *c = objc_getAssociatedObject(n, "mw_web"); tell(c ? @[@"answer", txt(m, 2), @"1", c] : @[@"answer", txt(m, 2), @"0"]);
}
- (void)_heard:(NSArray *)m {
    NSString *op = txt(m, 0); id d = _navigationDelegate;
    if ([op isEqualToString:@"frame"]) {
        int w = txt(m, 2).intValue, h = txt(m, 3).intValue, x = txt(m, 4).intValue, y = txt(m, 5).intValue, fw = txt(m, 6).intValue, fh = txt(m, 7).intValue; NSData *px = m.count > 8 ? m[8] : nil; if (w < 1 || h < 1 || w > 32768 || h > 32768 || x < 0 || y < 0 || fw < 1 || fh < 1 || x + fw > w || y + fh > h || px.length != (NSUInteger)fw * (NSUInteger)fh * 4) return;
        if (w != _w || h != _h || !_px) { free(_px); _px = calloc((size_t)w * (size_t)h, 4); _w = w; _h = h; } for (int j = 0; j < fh; j++) memcpy(_px + ((size_t)(y + j) * (size_t)w + (size_t)x) * 4, (const uint8_t *)px.bytes + (size_t)j * (size_t)fw * 4, (size_t)fw * 4);
        tell(@[@"ack", @(_id)]); CGFloat s = self._scale; [self setNeedsDisplayInRect:NSInsetRect(NSMakeRect(x / s, y / s, fw / s, fh / s), -1, -1)];
    } else if ([op isEqualToString:@"state"]) {
        NSURL *u = txt(m, 2).length ? [NSURL URLWithString:txt(m, 2)] : nil; NSString *t = txt(m, 3); double p = txt(m, 4).doubleValue; BOOL b = txt(m, 5).boolValue, f = txt(m, 6).boolValue;
        if (u != _url && ![u isEqual:_url]) [self _set:@"URL" to:^{ [_url release]; _url = [u retain]; }]; if (![t isEqualToString:_title ?: @""]) [self _set:@"title" to:^{ [_title release]; _title = [t copy]; }]; if (p != _progress) [self _set:@"estimatedProgress" to:^{ _progress = p; }]; if (b != _back) [self _set:@"canGoBack" to:^{ _back = b; }]; if (f != _forward) [self _set:@"canGoForward" to:^{ _forward = f; }];
    } else if ([op isEqualToString:@"load"]) {
        int k = txt(m, 2).intValue; WKNavigation *n = _nav; if (k == 0) { _failed = NO; [self _setLoading:YES]; if ([d respondsToSelector:@selector(webView:didStartProvisionalNavigation:)]) [d webView:self didStartProvisionalNavigation:n]; } else if (k == 1) { if ([d respondsToSelector:@selector(webView:didReceiveServerRedirectForProvisionalNavigation:)]) [d webView:self didReceiveServerRedirectForProvisionalNavigation:n]; }
        else if (k == 2) { if ([d respondsToSelector:@selector(webView:didCommitNavigation:)]) [d webView:self didCommitNavigation:n]; } else { [self _setLoading:NO]; if (!_failed && [d respondsToSelector:@selector(webView:didFinishNavigation:)]) [d webView:self didFinishNavigation:n]; }
    } else if ([op isEqualToString:@"fail"]) {   /* a load that another one ends, or that the program did not allow, is one cancelled */
        _failed = YES; int c = txt(m, 4).intValue; NSURL *u = [NSURL URLWithString:txt(m, 3)]; NSError *e = [NSError errorWithDomain:c == 102 ? @"WebKitErrorDomain" : NSURLErrorDomain code:c == 102 ? 102 : c == 302 ? NSURLErrorCancelled : NSURLErrorCannotConnectToHost userInfo:u ? @{NSLocalizedDescriptionKey: txt(m, 5), NSURLErrorFailingURLErrorKey: u} : @{NSLocalizedDescriptionKey: txt(m, 5)}];
        if (txt(m, 2).intValue < 2) { if ([d respondsToSelector:@selector(webView:didFailProvisionalNavigation:withError:)]) [d webView:self didFailProvisionalNavigation:_nav withError:e]; } else if ([d respondsToSelector:@selector(webView:didFailNavigation:withError:)]) [d webView:self didFailNavigation:_nav withError:e];
    } else if ([op isEqualToString:@"policy"]) [self _policy:m]; else if ([op isEqualToString:@"message"]) [self _message:m]; else if ([op isEqualToString:@"dialog"]) [self _dialog:m]; else if ([op isEqualToString:@"context"]) [self _context:m]; else if ([op isEqualToString:@"options"]) [self _options:m];
    else if ([op isEqualToString:@"result"]) {
        NSNumber *k = @(txt(m, 2).intValue); void (^h)(id, NSError *) = [[_asks[k] retain] autorelease]; [_asks removeObjectForKey:k]; if (!h) return;
        if (txt(m, 3).boolValue) h(from_json(txt(m, 4)), nil); else h(nil, [NSError errorWithDomain:WKErrorDomain code:4 userInfo:@{NSLocalizedDescriptionKey: @"A JavaScript exception occurred", @"WKJavaScriptExceptionMessage": txt(m, 4)}]);
    } else if ([op isEqualToString:@"scheme"]) {
        ScionSchemeTask *t = [[[ScionSchemeTask alloc] init] autorelease]; t->_ask = [txt(m, 2) copy]; t->_request = [[self _request:m at:3] retain]; id h = [_configuration urlSchemeHandlerForURLScheme:t->_request.URL.scheme]; if (h) [h webView:self startURLSchemeTask:t]; else [t didFailWithError:no_web()];
    } else if ([op isEqualToString:@"cursor"]) { int k = txt(m, 2).intValue; [k == 1 ? [NSCursor pointingHandCursor] : k == 2 ? [NSCursor IBeamCursor] : [NSCursor arrowCursor] set]; }
    else if ([op isEqualToString:@"closed"]) { if ([(id)_UIDelegate respondsToSelector:@selector(webViewDidClose:)]) [_UIDelegate webViewDidClose:self]; } else if ([op isEqualToString:@"crashed"]) { if ([d respondsToSelector:@selector(webViewWebContentProcessDidTerminate:)]) [d webViewWebContentProcessDidTerminate:self]; }
    else if ([op isEqualToString:@"found"] && _find) { WKFindResult *r = [[[WKFindResult alloc] init] autorelease]; r->_found = txt(m, 2).intValue > 0; void (^h)(WKFindResult *) = [_find autorelease]; _find = nil; h(r); }
}

/* ---------------- painting, the mouse and the keys ---------------- */
- (CGImageRef)_picture { static CGColorSpaceRef cs; if (!cs) cs = CGColorSpaceCreateDeviceRGB(); CGDataProviderRef p = CGDataProviderCreateWithCFData((CFDataRef)[NSData dataWithBytes:_px length:(NSUInteger)_w * (NSUInteger)_h * 4]); CGImageRef i = CGImageCreate((size_t)_w, (size_t)_h, 8, 32, (size_t)_w * 4, cs, kCGImageAlphaPremultipliedLast, p, NULL, true, kCGRenderingIntentDefault); CGDataProviderRelease(p); return i; }
/* where nothing can show the page: what to do about it, in its place */
- (NSRect)_mwGetRect { NSRect b = self.bounds; return NSMakeRect(NSMidX(b) - 95, NSMidY(b) + (self.isFlipped ? 14 : -42), 190, 28); }
- (void)_mwNoWeb {
    BOOL es = [[[NSLocale preferredLanguages] firstObject] hasPrefix:@"es"]; NSRect b = NSInsetRect(self.bounds, 20, 0), t = NSMakeRect(b.origin.x, NSMidY(b) + (self.isFlipped ? -46 : 0), b.size.width, 46);
    NSString *s = g_get_edge ? (es ? @"Esta parte de la app es una página web. Para verla hace falta Edge, Chrome, Brave u Opera." : @"This part of the app is a web page. To see it you need Edge, Chrome, Brave or Opera.")
        : es ? @"Esta parte de la app es una página web. Para verla hace falta WebKitGTK (libwebkit2gtk-4.1) o Chromium." : @"This part of the app is a web page. To see it you need WebKitGTK (libwebkit2gtk-4.1) or Chromium.";
    mw_draw_text_in(s, t, [NSFont systemFontOfSize:12], [NSColor secondaryLabelColor], NSTextAlignmentCenter, NSLineBreakByWordWrapping, YES, YES); if (!g_get_edge) return;
    NSRect k = [self _mwGetRect]; mw_fill_round(k, 7, [NSColor controlAccentColor]); mw_draw_text_in(es ? @"Descargar Microsoft Edge" : @"Get Microsoft Edge", k, [NSFont systemFontOfSize:12 weight:NSFontWeightMedium], [NSColor whiteColor], NSTextAlignmentCenter, NSLineBreakByClipping, NO, YES);
}
- (void)drawRect:(NSRect)r {
    if (!_px) { if (_id || has_web()) { if (!_clear && _id) { [[NSColor whiteColor] set]; NSRectFill(self.bounds); } return; } [self _mwNoWeb]; return; }
    CGContextRef c = mw_cg(); CGFloat s = self._scale; CGImageRef i = [self _picture]; CGContextSaveGState(c); CGContextTranslateCTM(c, 0, _h / s); CGContextScaleCTM(c, 1, -1); CGContextDrawImage(c, CGRectMake(0, 0, _w / s, _h / s), i); CGContextRestoreGState(c); CGImageRelease(i);
}
- (void)updateTrackingAreas { [super updateTrackingAreas]; if (_area) { [self removeTrackingArea:_area]; [_area release]; } _area = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect owner:self userInfo:nil]; [self addTrackingArea:_area]; }
/* GDK's modifiers. The Mac's Command is Control here, as in the rest of Scion on Linux, for the pages' own shortcuts */
static unsigned mods(NSEvent *e) { NSEventModifierFlags f = e.modifierFlags; NSUInteger b = [NSEvent pressedMouseButtons]; return (f & NSEventModifierFlagShift ? 1u : 0) | (f & NSEventModifierFlagCapsLock ? 2u : 0) | (f & (NSEventModifierFlagCommand | NSEventModifierFlagControl) ? 4u : 0) | (f & NSEventModifierFlagOption ? 8u : 0) | (b & 1 ? 256u : 0) | (b & 4 ? 512u : 0) | (b & 2 ? 1024u : 0); }
- (NSPoint)_at:(NSEvent *)e { NSPoint p = [self convertPoint:e.locationInWindow fromView:nil]; CGFloat s = self._scale; return NSMakePoint(round(p.x * s), round(p.y * s)); }
- (void)_button:(int)b down:(BOOL)d event:(NSEvent *)e { if (!_id) return; if (d) { [_last release]; _last = [e retain]; if (self.window.firstResponder != self) [self.window makeFirstResponder:self]; } NSPoint p = [self _at:e]; unsigned m = mods(e) & ~(unsigned)(b == 1 ? 256 : b == 2 ? 512 : 1024); if (!d) m |= b == 1 ? 256 : b == 2 ? 512 : 1024; tell(@[@"button", @(_id), d ? @"1" : @"0", @(p.x), @(p.y), @(b), @(m), @(e.clickCount)]); }
- (void)mouseDown:(NSEvent *)e {
    if (!has_web()) { if (g_get_edge && NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], [self _mwGetRect])) [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://www.microsoft.com/edge/download"]]; return; }
    [self _button:1 down:YES event:e];
} - (void)mouseUp:(NSEvent *)e { [self _button:1 down:NO event:e]; } - (void)rightMouseDown:(NSEvent *)e { [self _button:3 down:YES event:e]; } - (void)rightMouseUp:(NSEvent *)e { [self _button:3 down:NO event:e]; } - (void)otherMouseDown:(NSEvent *)e { [self _button:2 down:YES event:e]; } - (void)otherMouseUp:(NSEvent *)e { [self _button:2 down:NO event:e]; }
- (void)mouseMoved:(NSEvent *)e { if (!_id) return; NSPoint p = [self _at:e]; tell(@[@"move", @(_id), @(p.x), @(p.y), @(mods(e))]); } - (void)mouseDragged:(NSEvent *)e { [self mouseMoved:e]; } - (void)rightMouseDragged:(NSEvent *)e { [self mouseMoved:e]; } - (void)mouseExited:(NSEvent *)e { if (_id) { tell(@[@"leave", @(_id)]); [[NSCursor arrowCursor] set]; } }
- (void)scrollWheel:(NSEvent *)e { if (!_id) return; NSPoint p = [self _at:e]; CGFloat k = e.hasPreciseScrollingDeltas ? 1. / 40 : 1; tell(@[@"scroll", @(_id), @(p.x), @(p.y), @(-e.scrollingDeltaX * k), @(-e.scrollingDeltaY * k), @(mods(e))]); }
- (void)_key:(NSEvent *)e down:(BOOL)d {
    static const uint16_t K[][2] = {{36, 0xff0d}, {76, 0xff8d}, {48, 0xff09}, {51, 0xff08}, {117, 0xffff}, {53, 0xff1b}, {123, 0xff51}, {126, 0xff52}, {124, 0xff53}, {125, 0xff54}, {115, 0xff50}, {119, 0xff57}, {116, 0xff55}, {121, 0xff56}, {122, 0xffbe}, {120, 0xffbf}, {99, 0xffc0}, {118, 0xffc1}, {96, 0xffc2}, {97, 0xffc3}, {98, 0xffc4}, {100, 0xffc5}, {101, 0xffc6}, {109, 0xffc7}, {103, 0xffc8}, {111, 0xffc9}};
    if (!_id) return; unsigned sym = 0, m = mods(e); for (size_t i = 0; i < sizeof K / sizeof *K; i++) if (K[i][0] == e.keyCode) sym = K[i][1]; if (sym == 0xff09 && m & 1) sym = 0xfe20;
    NSString *s = m & 4 ? e.charactersIgnoringModifiers : e.characters; if (!sym && !s.length) return; if (sym) { tell(@[@"key", @(_id), d ? @"1" : @"0", @(sym), @"0", @(m)]); return; } if (!(m & 4)) m &= ~8u;   /* (AltGr has made its character already) */
    NSData *u = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding]; for (NSUInteger i = 0; i + 4 <= u.length; i += 4) { uint32_t c; [u getBytes:&c range:NSMakeRange(i, 4)]; tell(@[@"key", @(_id), d ? @"1" : @"0", @"0", @(c), @(m)]); }
}
- (void)keyDown:(NSEvent *)e { [self _key:e down:YES]; } - (void)keyUp:(NSEvent *)e { [self _key:e down:NO]; }
- (BOOL)becomeFirstResponder { if (_id) tell(@[@"focus", @(_id), @"1"]); return YES; } - (BOOL)resignFirstResponder { if (_id) tell(@[@"focus", @(_id), @"0"]); return YES; }
@end

/* ======================================================================= WebView, from before WKWebView: one of those inside. ponytail: no DOM, no script object
 * of the program's; a script's answer is waited for */
@interface WebFrame : NSObject { @public WebView *_v; } @end
@interface ScionWebDocument : NSView @end
@interface WebFrameView : NSView { @public WebFrame *_f; NSScrollView *_scroll; ScionWebDocument *_doc; int _sent; BOOL _told; } - (void)_page:(NSArray *)a; @end
@interface ScionPageContext : NSObject { @public WebView *_v; } @end
@interface WebDataSource : NSObject { @public NSURLRequest *_r; NSString *_t; } @end
@interface ScionListener : NSObject { @public void (^_say)(BOOL); } @end
@class ScionScrolled;
@interface WebView () { @public ScionScrolled *_tell; WKWebView *_page; WebFrame *_frame; WebFrameView *_fv; id _load, _policy, _ui, _edit, _res; WebPreferences *_prefs; NSURL *_asked; } - (id)_answer:(NSString *)s; @end
@interface NSObject (ScionWebDelegate)
- (void)webView:(WebView *)w didStartProvisionalLoadForFrame:(WebFrame *)f; - (void)webView:(WebView *)w didCommitLoadForFrame:(WebFrame *)f; - (void)webView:(WebView *)w didReceiveTitle:(NSString *)t forFrame:(WebFrame *)f; - (void)webView:(WebView *)w didFinishLoadForFrame:(WebFrame *)f; - (void)webView:(WebView *)w didFailProvisionalLoadWithError:(NSError *)e forFrame:(WebFrame *)f; - (void)webView:(WebView *)w didFailLoadWithError:(NSError *)e forFrame:(WebFrame *)f;
- (void)webView:(WebView *)w decidePolicyForNavigationAction:(NSDictionary *)a request:(NSURLRequest *)r frame:(WebFrame *)f decisionListener:(id)l; - (void)webView:(WebView *)w decidePolicyForNewWindowAction:(NSDictionary *)a request:(NSURLRequest *)r newFrameName:(NSString *)n decisionListener:(id)l; - (void)webView:(WebView *)w runJavaScriptAlertPanelWithMessage:(NSString *)m initiatedByFrame:(WebFrame *)f; - (BOOL)webView:(WebView *)w runJavaScriptConfirmPanelWithMessage:(NSString *)m initiatedByFrame:(WebFrame *)f;
@end
@implementation ScionListener - (void)dealloc { [_say release]; [super dealloc]; } - (void)_end:(BOOL)y { if (_say) { void (^s)(BOOL) = _say; _say = nil; s(y); [s release]; } } - (void)use { [self _end:YES]; } - (void)ignore { [self _end:NO]; } - (void)download { [self _end:NO]; } @end
@implementation WebDataSource - (void)dealloc { [_r release]; [_t release]; [super dealloc]; } - (NSURLRequest *)request { return (id)_r; } - (NSURLRequest *)initialRequest { return _r; } - (NSString *)pageTitle { return _t; } - (BOOL)isLoading { return NO; } - (NSData *)data { return nil; } - (id)representation { return nil; } - (NSURLResponse *)response { return nil; } @end
@implementation ScionWebDocument - (BOOL)isFlipped { return YES; } @end
/* the scroll view that programs look for around the document: never shown, it only says where the page is and moves it */
@implementation WebFrameView
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) { _scroll = [[NSScrollView alloc] initWithFrame:self.bounds]; _doc = [[ScionWebDocument alloc] initWithFrame:self.bounds]; _scroll.documentView = _doc; _scroll.contentView.postsBoundsChangedNotifications = YES; [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_moved:) name:NSViewBoundsDidChangeNotification object:_scroll.contentView]; } return self; }
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_scroll release]; [_doc release]; [super dealloc]; }
- (void)setFrameSize:(NSSize)z { [super setFrameSize:z]; [_scroll setFrameSize:z]; }
- (void)_moved:(NSNotification *)n { if (_told || !_f || !_f->_v) return; NSPoint p = _scroll.contentView.bounds.origin; CGFloat k = _f->_v->_page.pageZoom; _sent++; [self retain]; [_f->_v->_page evaluateJavaScript:[NSString stringWithFormat:@"scrollTo(%g, %g)", p.x / k, p.y / k] completionHandler:^(id a, NSError *e) { _sent--; [self release]; }]; }
- (void)_page:(NSArray *)a { if (![a isKindOfClass:[NSArray class]] || a.count < 4) return; CGFloat k = _f->_v->_page.pageZoom; _told = YES; [_doc setFrameSize:NSMakeSize([a[0] doubleValue] * k, [a[1] doubleValue] * k)]; if (!_sent) [_scroll.contentView setBoundsOrigin:NSMakePoint([a[2] doubleValue] * k, [a[3] doubleValue] * k)]; _told = NO; }
- (NSView *)documentView { return _doc; } - (WebFrame *)webFrame { return _f; } - (BOOL)allowsScrolling { return YES; } - (void)setAllowsScrolling:(BOOL)f {}
@end
@interface NSObject (ScionJSC) + (id)valueWithObject:(id)o inContext:(id)c; @end
@implementation ScionPageContext - (id)evaluateScript:(NSString *)s { Class v = NSClassFromString(@"JSValue"); return [v valueWithObject:[_v _answer:s] inContext:[[[NSClassFromString(@"JSContext") alloc] init] autorelease]]; } - (id)evaluateScript:(NSString *)s withSourceURL:(NSURL *)u { return [self evaluateScript:s]; } - (id)objectForKeyedSubscript:(id)k { return [self evaluateScript:[k description]]; } - (void)setObject:(id)o forKeyedSubscript:(id)k {} - (void)setExceptionHandler:(id)h {} @end
@implementation WebFrame
- (WebView *)webView { return _v; } - (NSString *)name { return @""; } - (WebFrame *)parentFrame { return nil; } - (NSArray *)childFrames { return @[]; } - (WebFrame *)findFrameNamed:(NSString *)n { return nil; } - (id)DOMDocument { return nil; } - (id)windowObject { return nil; } - (id)javaScriptContext { ScionPageContext *c = [[[ScionPageContext alloc] init] autorelease]; c->_v = _v; return c; } - (void *)globalContext { return NULL; } - (WebFrameView *)frameView { return _v->_fv; } - (id)provisionalDataSource { return self.dataSource; }
- (WebDataSource *)dataSource { WebDataSource *d = [[[WebDataSource alloc] init] autorelease]; d->_r = [[NSURLRequest alloc] initWithURL:_v->_page.URL ?: _v->_asked ?: [NSURL URLWithString:@"about:blank"]]; d->_t = [_v->_page.title copy]; return d; }
- (void)_ask:(NSURL *)u { [_v->_asked release]; _v->_asked = [u retain]; }
- (void)loadRequest:(NSURLRequest *)r { [self _ask:r.URL]; [_v->_page loadRequest:r]; } - (void)loadHTMLString:(NSString *)s baseURL:(NSURL *)u { [self _ask:u]; [_v->_page loadHTMLString:s baseURL:u]; } - (void)loadData:(NSData *)d MIMEType:(NSString *)m textEncodingName:(NSString *)e baseURL:(NSURL *)u { [self _ask:u]; [_v->_page loadData:d MIMEType:m characterEncodingName:e baseURL:u]; }
- (void)reload { [_v->_page reload]; } - (void)reloadFromOrigin { [_v->_page reloadFromOrigin]; } - (void)stopLoading { [_v->_page stopLoading]; }
@end
@interface WebView (Page) <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler> @end
#define WHERE "[document.documentElement.scrollWidth, document.documentElement.scrollHeight, scrollX, scrollY]"
/* what a page of these tells about where it is: the handler must not keep the view */
@interface ScionScrolled : NSObject <WKScriptMessageHandler> { @public WebFrameView *_fv; } @end
@implementation ScionScrolled - (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m { [_fv _page:m.body]; } @end
@implementation WebView
+ (void)registerURLSchemeAsLocal:(NSString *)s {} + (BOOL)canShowMIMEType:(NSString *)m { return [m hasPrefix:@"text/"] || [m hasPrefix:@"image/"]; }
- (void)_fill { if (_page) return; WKWebViewConfiguration *c = [[[WKWebViewConfiguration alloc] init] autorelease]; _tell = [[ScionScrolled alloc] init]; [c.userContentController addScriptMessageHandler:_tell name:@"scionScroll"];
    [c.userContentController addUserScript:[[[WKUserScript alloc] initWithSource:@"for (const e of ['scroll', 'resize', 'load']) addEventListener(e, () => webkit.messageHandlers.scionScroll.postMessage(" WHERE "))" injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES] autorelease]];
    _page = [[WKWebView alloc] initWithFrame:self.bounds configuration:c]; _page.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; _page.navigationDelegate = self; _page.UIDelegate = self; [_page addObserver:self forKeyPath:@"title" options:0 context:NULL]; _frame = [[WebFrame alloc] init]; _frame->_v = self; _fv = [[WebFrameView alloc] initWithFrame:self.bounds]; _fv->_f = _frame; _tell->_fv = _fv; _fv.autoresizingMask = _page.autoresizingMask; _fv.autoresizesSubviews = YES; self.autoresizesSubviews = YES; [_fv addSubview:_page]; [self addSubview:_fv]; }
- (instancetype)initWithFrame:(NSRect)r { if ((self = [super initWithFrame:r])) [self _fill]; return self; } - (instancetype)initWithFrame:(NSRect)r frameName:(NSString *)f groupName:(NSString *)g { return [self initWithFrame:r]; } - (instancetype)initWithCoder:(NSCoder *)c { if ((self = [super initWithCoder:c])) [self _fill]; return self; }
- (void)dealloc { [_page removeObserver:self forKeyPath:@"title"]; _page.navigationDelegate = nil; _page.UIDelegate = nil; _tell->_fv = nil; _frame->_v = nil; [_tell release]; [_page release]; [_frame release]; [_fv release]; [_prefs release]; [_asked release]; [super dealloc]; }
- (WebFrame *)mainFrame { return _frame; } - (WebFrame *)selectedFrame { return _frame; } - (id)mainFrameDocument { return nil; } - (id)windowScriptObject { return nil; } - (NSString *)mainFrameURL { return _page.URL.absoluteString; } - (void)setMainFrameURL:(NSString *)u { if (u) [_frame loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:u]]]; } - (NSString *)mainFrameTitle { return _page.title; }
- (id)frameLoadDelegate { return _load; } - (void)setFrameLoadDelegate:(id)d { _load = d; } - (id)policyDelegate { return _policy; } - (void)setPolicyDelegate:(id)d { _policy = d; } - (id)UIDelegate { return _ui; } - (void)setUIDelegate:(id)d { _ui = d; } - (id)editingDelegate { return _edit; } - (void)setEditingDelegate:(id)d { _edit = d; } - (id)resourceLoadDelegate { return _res; } - (void)setResourceLoadDelegate:(id)d { _res = d; } - (void)setDownloadDelegate:(id)d {}
- (WebPreferences *)preferences { return _prefs ?: [WebPreferences standardPreferences]; } - (void)setPreferences:(WebPreferences *)p { [p retain]; [_prefs release]; _prefs = p; } - (void)setPreferencesIdentifier:(NSString *)s {} - (void)setDrawsBackground:(BOOL)f { [_page _setDrawsBackground:f]; } - (BOOL)drawsBackground { return [_page _drawsBackground]; }
- (BOOL)isLoading { return _page.loading; } - (double)estimatedProgress { return _page.estimatedProgress; } - (BOOL)canGoBack { return _page.canGoBack; } - (BOOL)canGoForward { return _page.canGoForward; } - (BOOL)goBack { return [_page goBack] != nil; } - (BOOL)goForward { return [_page goForward] != nil; } - (IBAction)goBack:(id)s { [_page goBack]; } - (IBAction)goForward:(id)s { [_page goForward]; } - (IBAction)reload:(id)s { [_page reload]; } - (IBAction)stopLoading:(id)s { [_page stopLoading]; } - (void)close {} - (void)setShouldCloseWithWindow:(BOOL)f {}
- (NSString *)customUserAgent { return _page.customUserAgent; } - (void)setCustomUserAgent:(NSString *)a { _page.customUserAgent = a; } - (NSString *)applicationNameForUserAgent { return _page.configuration.applicationNameForUserAgent; } - (void)setApplicationNameForUserAgent:(NSString *)a { _page.configuration.applicationNameForUserAgent = a; } - (float)textSizeMultiplier { return (float)_page.pageZoom; } - (void)setTextSizeMultiplier:(float)f { _page.pageZoom = f; } - (IBAction)makeTextLarger:(id)s { _page.pageZoom *= 1.2; } - (IBAction)makeTextSmaller:(id)s { _page.pageZoom /= 1.2; } - (IBAction)makeTextStandardSize:(id)s { _page.pageZoom = 1; }
- (id)_answer:(NSString *)s { __block BOOL done = NO; __block id r = nil; [_page evaluateJavaScript:s completionHandler:^(id a, NSError *e) { r = [a retain]; done = YES; }]; NSDate *end = [NSDate dateWithTimeIntervalSinceNow:3]; while (!done && end.timeIntervalSinceNow > 0) [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.05]]; [r autorelease]; return done && r != [NSNull null] ? r : nil; }
- (NSString *)stringByEvaluatingJavaScriptFromString:(NSString *)s { id r = [self _answer:s]; return r == (id)kCFBooleanTrue ? @"true" : r == (id)kCFBooleanFalse ? @"false" : [r description] ?: @""; }
- (BOOL)searchFor:(NSString *)s direction:(BOOL)f caseSensitive:(BOOL)c wrap:(BOOL)w { WKFindConfiguration *k = [[[WKFindConfiguration alloc] init] autorelease]; k.backwards = !f; k.caseSensitive = c; k.wraps = w; [_page findString:s withConfiguration:k completionHandler:^(WKFindResult *r) {}]; return YES; }
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x { if ([_load respondsToSelector:@selector(webView:didReceiveTitle:forFrame:)]) [_load webView:self didReceiveTitle:_page.title forFrame:_frame]; }
#define HEAR(sel, call) if ([_load respondsToSelector:@selector(sel)]) [_load call]
- (void)webView:(WKWebView *)w didStartProvisionalNavigation:(WKNavigation *)n { HEAR(webView:didStartProvisionalLoadForFrame:, webView:self didStartProvisionalLoadForFrame:_frame); [[NSNotificationCenter defaultCenter] postNotificationName:@"WebProgressStartedNotification" object:self]; } - (void)webView:(WKWebView *)w didCommitNavigation:(WKNavigation *)n { HEAR(webView:didCommitLoadForFrame:, webView:self didCommitLoadForFrame:_frame); }
- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)n { [self retain]; [_page evaluateJavaScript:@WHERE completionHandler:^(id a, NSError *e) { [_fv _page:a]; HEAR(webView:didFinishLoadForFrame:, webView:self didFinishLoadForFrame:_frame); [[NSNotificationCenter defaultCenter] postNotificationName:@"WebProgressFinishedNotification" object:self]; [self release]; }]; }
- (void)webView:(WKWebView *)w didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e { HEAR(webView:didFailProvisionalLoadWithError:forFrame:, webView:self didFailProvisionalLoadWithError:e forFrame:_frame); } - (void)webView:(WKWebView *)w didFailNavigation:(WKNavigation *)n withError:(NSError *)e { HEAR(webView:didFailLoadWithError:forFrame:, webView:self didFailLoadWithError:e forFrame:_frame); }
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))h {
    ScionListener *l = [[[ScionListener alloc] init] autorelease]; l->_say = [^(BOOL y) { h(y ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel); } copy]; NSURL *u = a.request.URL; NSDictionary *i = @{WebActionNavigationTypeKey: @(a.navigationType < 0 ? 5 : a.navigationType), WebActionOriginalURLKey: u, WebActionModifierFlagsKey: @(a.modifierFlags), WebActionButtonKey: @(a.buttonNumber)};
    if (!a.targetFrame && [_policy respondsToSelector:@selector(webView:decidePolicyForNewWindowAction:request:newFrameName:decisionListener:)]) [_policy webView:self decidePolicyForNewWindowAction:i request:a.request newFrameName:@"_blank" decisionListener:l]; else if (a.targetFrame && [_policy respondsToSelector:@selector(webView:decidePolicyForNavigationAction:request:frame:decisionListener:)]) [_policy webView:self decidePolicyForNavigationAction:i request:a.request frame:_frame decisionListener:l]; else [l use];
}
- (void)webView:(WKWebView *)w runJavaScriptAlertPanelWithMessage:(NSString *)m initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(void))h { if ([_ui respondsToSelector:@selector(webView:runJavaScriptAlertPanelWithMessage:initiatedByFrame:)]) [_ui webView:self runJavaScriptAlertPanelWithMessage:m initiatedByFrame:_frame]; h(); }
- (void)webView:(WKWebView *)w runJavaScriptConfirmPanelWithMessage:(NSString *)m initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(BOOL))h { h([_ui respondsToSelector:@selector(webView:runJavaScriptConfirmPanelWithMessage:initiatedByFrame:)] && [_ui webView:self runJavaScriptConfirmPanelWithMessage:m initiatedByFrame:_frame]); }
@end
