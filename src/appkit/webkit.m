/* webkit.m — WebKit's classes. There is no engine behind them yet: a web view is an empty view that says so, its scripts answer with an
 * error, what is asked of its settings, scripts and rules is kept. */
#import "internal.h"
#define K(n, v) NSString *const n = @v;
K(WKErrorDomain, "WKErrorDomain") K(WKWebsiteDataTypeDiskCache, "WKWebsiteDataTypeDiskCache") K(WKWebsiteDataTypeMemoryCache, "WKWebsiteDataTypeMemoryCache") K(WKWebsiteDataTypeCookies, "WKWebsiteDataTypeCookies") K(WKWebsiteDataTypeLocalStorage, "WKWebsiteDataTypeLocalStorage")
K(WKWebsiteDataTypeSessionStorage, "WKWebsiteDataTypeSessionStorage") K(WKWebsiteDataTypeIndexedDBDatabases, "WKWebsiteDataTypeIndexedDBDatabases") K(WebActionNavigationTypeKey, "WebActionNavigationTypeKey")
static NSError *no_web(void) { return [NSError errorWithDomain:WKErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: @"Web content is not available in Scion"}]; }
#define LATER(...) dispatch_async(dispatch_get_main_queue(), ^{ __VA_ARGS__; })
@interface WebPreferences : NSObject @end
@implementation WebPreferences
+ (instancetype)standardPreferences { static WebPreferences *p; if (!p) p = [[self alloc] init]; return p; }
- (void)setJavaScriptEnabled:(BOOL)f {} - (void)setPlugInsEnabled:(BOOL)f {} - (void)setJavaEnabled:(BOOL)f {} - (void)setAutosaves:(BOOL)f {}
- (void)setStandardFontFamily:(NSString *)f {} - (void)setDefaultFontSize:(int)s {} - (void)setJavaScriptCanOpenWindowsAutomatically:(BOOL)f {}
@end
@interface WKContentWorld : NSObject @property (readonly, copy) NSString *name; @end
@implementation WKContentWorld
+ (WKContentWorld *)worldWithName:(NSString *)n { static NSMutableDictionary *all; if (!all) all = [[NSMutableDictionary alloc] init]; WKContentWorld *w = all[n]; if (!w) { w = [[[self alloc] init] autorelease]; w->_name = [n copy]; all[n] = w; } return w; }
+ (WKContentWorld *)pageWorld { return [self worldWithName:@"scion.page"]; } + (WKContentWorld *)defaultClientWorld { return [self worldWithName:@"scion.client"]; }
@end
@interface WKUserScript : NSObject <NSCopying> @property (readonly, copy) NSString *source; @property (readonly) NSInteger injectionTime; @property (readonly, getter=isForMainFrameOnly) BOOL forMainFrameOnly; @property (readonly, retain) WKContentWorld *contentWorld; @end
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
@interface WKUserContentController : NSObject { NSMutableArray *_scripts; NSMutableDictionary *_handlers; } @end
@implementation WKUserContentController
- (instancetype)init { if ((self = [super init])) { _scripts = [[NSMutableArray alloc] init]; _handlers = [[NSMutableDictionary alloc] init]; } return self; } - (void)dealloc { [_scripts release]; [_handlers release]; [super dealloc]; }
- (NSArray *)userScripts { return [[_scripts copy] autorelease]; } - (void)addUserScript:(WKUserScript *)s { if (s) [_scripts addObject:s]; } - (void)removeAllUserScripts { [_scripts removeAllObjects]; }
- (void)addScriptMessageHandler:(id)h name:(NSString *)n { if (h) _handlers[n] = h; } - (void)addScriptMessageHandler:(id)h contentWorld:(WKContentWorld *)w name:(NSString *)n { if (h) _handlers[n] = h; } - (void)addScriptMessageHandlerWithReply:(id)h contentWorld:(WKContentWorld *)w name:(NSString *)n { if (h) _handlers[n] = h; }
- (void)removeScriptMessageHandlerForName:(NSString *)n { [_handlers removeObjectForKey:n]; } - (void)removeScriptMessageHandlerForName:(NSString *)n contentWorld:(WKContentWorld *)w { [_handlers removeObjectForKey:n]; } - (void)removeAllScriptMessageHandlers { [_handlers removeAllObjects]; } - (void)removeAllScriptMessageHandlersFromContentWorld:(WKContentWorld *)w { [_handlers removeAllObjects]; }
- (void)addContentRuleList:(id)l {} - (void)removeContentRuleList:(id)l {} - (void)removeAllContentRuleLists {}
@end
@interface WKPreferences : NSObject <NSCopying> @property CGFloat minimumFontSize; @property BOOL javaScriptEnabled, javaScriptCanOpenWindowsAutomatically, fraudulentWebsiteWarningEnabled, shouldPrintBackgrounds, tabFocusesLinks, textInteractionEnabled, siteSpecificQuirksModeEnabled, elementFullscreenEnabled; @property NSInteger inactiveSchedulingPolicy; @end
@implementation WKPreferences { NSMutableDictionary *_more; } - (instancetype)init { if ((self = [super init])) { _javaScriptEnabled = _fraudulentWebsiteWarningEnabled = _textInteractionEnabled = YES; } return self; } - (void)dealloc { [_more release]; [super dealloc]; } - (id)copyWithZone:(NSZone *)z { return [self retain]; } - (BOOL)isElementFullscreenEnabled { return _elementFullscreenEnabled; }
- (void)setValue:(id)v forUndefinedKey:(NSString *)k { if (!_more) _more = [[NSMutableDictionary alloc] init]; if (v) _more[k] = v; } - (id)valueForUndefinedKey:(NSString *)k { return _more[k]; }   /* developerExtrasEnabled and such */
@end
@interface WKWebpagePreferences : NSObject @property NSInteger preferredContentMode; @property BOOL allowsContentJavaScript; @end @implementation WKWebpagePreferences - (instancetype)init { if ((self = [super init])) _allowsContentJavaScript = YES; return self; } @end
@interface WKHTTPCookieStore : NSObject @end @implementation WKHTTPCookieStore
- (void)getAllCookies:(void (^)(NSArray *))h { LATER(h(@[])); } - (void)setCookie:(id)c completionHandler:(void (^)(void))h { if (h) LATER(h()); } - (void)deleteCookie:(id)c completionHandler:(void (^)(void))h { if (h) LATER(h()); } - (void)addObserver:(id)o {} - (void)removeObserver:(id)o {} @end
@interface WKWebsiteDataRecord : NSObject @end @implementation WKWebsiteDataRecord - (NSString *)displayName { return @""; } - (NSSet *)dataTypes { return [NSSet set]; } @end
@interface WKWebsiteDataStore : NSObject @property (readonly, getter=isPersistent) BOOL persistent; @property (readonly) WKHTTPCookieStore *httpCookieStore; @property (copy) NSArray *proxyConfigurations; @end
@implementation WKWebsiteDataStore
- (instancetype)init { if ((self = [super init])) _httpCookieStore = [[WKHTTPCookieStore alloc] init]; return self; } - (void)dealloc { [_httpCookieStore release]; [_proxyConfigurations release]; [super dealloc]; }
+ (instancetype)defaultDataStore { static WKWebsiteDataStore *s; if (!s) { s = [[self alloc] init]; s->_persistent = YES; } return s; } + (instancetype)nonPersistentDataStore { return [[[self alloc] init] autorelease]; } + (instancetype)dataStoreForIdentifier:(NSUUID *)i { WKWebsiteDataStore *s = [self nonPersistentDataStore]; s->_persistent = YES; return s; }
+ (NSSet *)allWebsiteDataTypes { return [NSSet setWithObjects:WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeCookies, WKWebsiteDataTypeLocalStorage, WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeIndexedDBDatabases, nil]; }
- (void)fetchDataRecordsOfTypes:(NSSet *)t completionHandler:(void (^)(NSArray *))h { LATER(h(@[])); } - (void)removeDataOfTypes:(NSSet *)t modifiedSince:(NSDate *)d completionHandler:(void (^)(void))h { LATER(h()); } - (void)removeDataOfTypes:(NSSet *)t forDataRecords:(NSArray *)r completionHandler:(void (^)(void))h { LATER(h()); }
@end
@interface WKProcessPool : NSObject @end @implementation WKProcessPool @end
@interface WKNavigation : NSObject @end @implementation WKNavigation @end
@interface WKFrameInfo : NSObject @end @implementation WKFrameInfo @end
@interface WKBackForwardListItem : NSObject @end @implementation WKBackForwardListItem @end
@interface WKBackForwardList : NSObject @end @implementation WKBackForwardList - (id)currentItem { return nil; } - (id)backItem { return nil; } - (id)forwardItem { return nil; } - (NSArray *)backList { return @[]; } - (NSArray *)forwardList { return @[]; } @end
@interface WKSnapshotConfiguration : NSObject @property CGRect rect; @property (copy) NSNumber *snapshotWidth; @property BOOL afterScreenUpdates; @end @implementation WKSnapshotConfiguration - (void)dealloc { [_snapshotWidth release]; [super dealloc]; } @end
@interface WKPDFConfiguration : NSObject @property CGRect rect; @end @implementation WKPDFConfiguration @end
@interface WKFindConfiguration : NSObject @property BOOL backwards, caseSensitive, wraps; @end @implementation WKFindConfiguration - (instancetype)init { if ((self = [super init])) _wraps = YES; return self; } @end
@interface WKFindResult : NSObject @end @implementation WKFindResult - (BOOL)matchFound { return NO; } @end
@interface WKWebViewConfiguration : NSObject <NSCopying> @property (retain) WKUserContentController *userContentController; @property (retain) WKPreferences *preferences; @property (retain) WKWebsiteDataStore *websiteDataStore; @property (retain) WKProcessPool *processPool; @property (copy) NSString *applicationNameForUserAgent; @property (copy) WKWebpagePreferences *defaultWebpagePreferences;
@property NSUInteger mediaTypesRequiringUserActionForPlayback, userInterfaceDirectionPolicy; @property BOOL suppressesIncrementalRendering, allowsAirPlayForMediaPlayback, limitsNavigationsToAppBoundDomains, upgradeKnownHostsToHTTPS; @end
@implementation WKWebViewConfiguration { NSMutableDictionary *_schemes, *_more; }
@synthesize defaultWebpagePreferences = _page; - (void)setDefaultWebpagePreferences:(WKWebpagePreferences *)p { [p retain]; [_page release]; _page = p; }
- (instancetype)init { if ((self = [super init])) { _userContentController = [[WKUserContentController alloc] init]; _preferences = [[WKPreferences alloc] init]; _websiteDataStore = [[WKWebsiteDataStore defaultDataStore] retain]; _processPool = [[WKProcessPool alloc] init]; _page = [[WKWebpagePreferences alloc] init]; } return self; }
- (void)dealloc { [_userContentController release]; [_preferences release]; [_websiteDataStore release]; [_processPool release]; [_applicationNameForUserAgent release]; [_page release]; [_schemes release]; [_more release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; } - (void)setURLSchemeHandler:(id)h forURLScheme:(NSString *)s { if (!_schemes) _schemes = [[NSMutableDictionary alloc] init]; if (h) _schemes[s] = h; else [_schemes removeObjectForKey:s]; } - (id)urlSchemeHandlerForURLScheme:(NSString *)s { return _schemes[s]; }
- (void)setValue:(id)v forUndefinedKey:(NSString *)k { if (!_more) _more = [[NSMutableDictionary alloc] init]; if (v) _more[k] = v; } - (id)valueForUndefinedKey:(NSString *)k { return _more[k]; }
@end
@interface WKWebView : NSView @property (assign) id navigationDelegate, UIDelegate; @property (readonly) WKWebViewConfiguration *configuration; @property (copy) NSString *customUserAgent; @property (getter=isInspectable) BOOL inspectable; @property (copy) NSColor *underPageBackgroundColor; @property (nonatomic) CGFloat pageZoom, magnification; @property (copy) NSString *mediaType; @property BOOL allowsBackForwardNavigationGestures, allowsMagnification, allowsLinkPreview; @end
@implementation WKWebView
+ (BOOL)handlesURLScheme:(NSString *)s { return [@[@"http", @"https", @"file", @"about", @"data", @"blob", @"ftp"] containsObject:s.lowercaseString]; }
- (instancetype)initWithFrame:(NSRect)r configuration:(WKWebViewConfiguration *)c { if ((self = [super initWithFrame:r])) { _configuration = [c ?: [[[WKWebViewConfiguration alloc] init] autorelease] retain]; _pageZoom = _magnification = 1; } return self; }
- (instancetype)initWithFrame:(NSRect)r { return [self initWithFrame:r configuration:nil]; }
- (void)dealloc { [_configuration release]; [_customUserAgent release]; [_underPageBackgroundColor release]; [_mediaType release]; [super dealloc]; }
- (id)_gone { static BOOL said; if (!said) { said = YES; fprintf(stderr, "[scion] this program shows web pages, which Scion does not have yet: their place stays empty\n"); } return [[[WKNavigation alloc] init] autorelease]; }
- (id)loadHTMLString:(NSString *)s baseURL:(NSURL *)u { return [self _gone]; } - (id)loadRequest:(id)r { return [self _gone]; } - (id)loadFileURL:(NSURL *)u allowingReadAccessToURL:(NSURL *)a { return [self _gone]; } - (id)loadData:(NSData *)d MIMEType:(NSString *)m characterEncodingName:(NSString *)e baseURL:(NSURL *)u { return [self _gone]; } - (id)loadSimulatedRequest:(id)r responseHTMLString:(NSString *)s { return [self _gone]; }
- (void)evaluateJavaScript:(NSString *)s completionHandler:(void (^)(id, NSError *))h { if (h) LATER(h(nil, no_web())); } - (void)evaluateJavaScript:(NSString *)s inFrame:(id)f inContentWorld:(id)w completionHandler:(void (^)(id, NSError *))h { if (h) LATER(h(nil, no_web())); }
- (void)callAsyncJavaScript:(NSString *)s arguments:(NSDictionary *)a inFrame:(id)f inContentWorld:(id)w completionHandler:(void (^)(id, NSError *))h { if (h) LATER(h(nil, no_web())); }
- (void)takeSnapshotWithConfiguration:(id)c completionHandler:(void (^)(NSImage *, NSError *))h { LATER(h(nil, no_web())); } - (void)createPDFWithConfiguration:(id)c completionHandler:(void (^)(NSData *, NSError *))h { LATER(h(nil, no_web())); } - (void)findString:(NSString *)s withConfiguration:(id)c completionHandler:(void (^)(WKFindResult *))h { LATER(h([[[WKFindResult alloc] init] autorelease])); }
- (void)setValue:(id)v forKey:(NSString *)k { if (![k isEqualToString:@"drawsBackground"]) [super setValue:v forKey:k]; }
- (BOOL)isLoading { return NO; } - (double)estimatedProgress { return 0; } - (NSURL *)URL { return nil; } - (NSString *)title { return nil; } - (BOOL)hasOnlySecureContent { return NO; } - (BOOL)canGoBack { return NO; } - (BOOL)canGoForward { return NO; } - (id)goBack { return nil; } - (id)goForward { return nil; } - (id)goToBackForwardListItem:(id)i { return nil; } - (id)reload { return nil; } - (id)reloadFromOrigin { return nil; } - (void)stopLoading {}
- (IBAction)goBack:(id)s {} - (IBAction)goForward:(id)s {} - (IBAction)reload:(id)s {} - (IBAction)reloadFromOrigin:(id)s {} - (IBAction)stopLoading:(id)s {} - (WKBackForwardList *)backForwardList { return [[[WKBackForwardList alloc] init] autorelease]; } - (void)setMagnification:(CGFloat)m centeredAtPoint:(CGPoint)p { self.magnification = m; } - (void)closeAllMediaPresentationsWithCompletionHandler:(void (^)(void))h { if (h) h(); }
- (void)drawRect:(NSRect)r { mw_draw_text_in(@"Web content is not available in scion.", self.bounds, [NSFont systemFontOfSize:12], [NSColor secondaryLabelColor], NSTextAlignmentCenter, NSLineBreakByWordWrapping, YES, YES); }
@end
