/* WebKit/WebKit.h — web pages in an app: what scion has of WebKit's WKWebView (written from its public documentation) */
#pragma once
#import <AppKit/AppKit.h>
NS_ASSUME_NONNULL_BEGIN
@class WKWebView, WKFrameInfo, WKUserContentController, WKScriptMessage, WKNavigationAction, WKNavigationResponse, WKNavigation, WKWebViewConfiguration, WKContentWorld, WKWebpagePreferences, WKWindowFeatures;
FOUNDATION_EXPORT NSString *const WKErrorDomain;
typedef NS_ENUM(NSInteger, WKUserScriptInjectionTime) { WKUserScriptInjectionTimeAtDocumentStart, WKUserScriptInjectionTimeAtDocumentEnd };
typedef NS_ENUM(NSInteger, WKNavigationType) { WKNavigationTypeLinkActivated, WKNavigationTypeFormSubmitted, WKNavigationTypeBackForward, WKNavigationTypeReload, WKNavigationTypeFormResubmitted, WKNavigationTypeOther = -1 };
typedef NS_ENUM(NSInteger, WKNavigationActionPolicy) { WKNavigationActionPolicyCancel, WKNavigationActionPolicyAllow, WKNavigationActionPolicyDownload };
typedef NS_ENUM(NSInteger, WKNavigationResponsePolicy) { WKNavigationResponsePolicyCancel, WKNavigationResponsePolicyAllow, WKNavigationResponsePolicyDownload };

@protocol WKScriptMessageHandler <NSObject> - (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m; @end
@protocol WKScriptMessageHandlerWithReply <NSObject> - (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m replyHandler:(void (^)(id _Nullable reply, NSString *_Nullable error))r; @end
@protocol WKURLSchemeTask <NSObject>
@property (readonly, copy) NSURLRequest *request; - (void)didReceiveResponse:(NSURLResponse *)r; - (void)didReceiveData:(NSData *)d; - (void)didFinish; - (void)didFailWithError:(NSError *)e;
@end
@protocol WKURLSchemeHandler <NSObject> - (void)webView:(WKWebView *)w startURLSchemeTask:(id<WKURLSchemeTask>)t; - (void)webView:(WKWebView *)w stopURLSchemeTask:(id<WKURLSchemeTask>)t; @end
@protocol WKNavigationDelegate <NSObject> @optional
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))h;
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a preferences:(WKWebpagePreferences *)p decisionHandler:(void (^)(WKNavigationActionPolicy, WKWebpagePreferences *))h;
- (void)webView:(WKWebView *)w decidePolicyForNavigationResponse:(WKNavigationResponse *)r decisionHandler:(void (^)(WKNavigationResponsePolicy))h;
- (void)webView:(WKWebView *)w didStartProvisionalNavigation:(null_unspecified WKNavigation *)n; - (void)webView:(WKWebView *)w didReceiveServerRedirectForProvisionalNavigation:(null_unspecified WKNavigation *)n;
- (void)webView:(WKWebView *)w didCommitNavigation:(null_unspecified WKNavigation *)n; - (void)webView:(WKWebView *)w didFinishNavigation:(null_unspecified WKNavigation *)n;
- (void)webView:(WKWebView *)w didFailProvisionalNavigation:(null_unspecified WKNavigation *)n withError:(NSError *)e; - (void)webView:(WKWebView *)w didFailNavigation:(null_unspecified WKNavigation *)n withError:(NSError *)e; - (void)webViewWebContentProcessDidTerminate:(WKWebView *)w;
@end
@protocol WKUIDelegate <NSObject> @optional
- (nullable WKWebView *)webView:(WKWebView *)w createWebViewWithConfiguration:(WKWebViewConfiguration *)c forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f; - (void)webViewDidClose:(WKWebView *)w;
- (void)webView:(WKWebView *)w runJavaScriptAlertPanelWithMessage:(NSString *)m initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(void))h; - (void)webView:(WKWebView *)w runJavaScriptConfirmPanelWithMessage:(NSString *)m initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(BOOL))h;
- (void)webView:(WKWebView *)w runJavaScriptTextInputPanelWithPrompt:(NSString *)p defaultText:(nullable NSString *)d initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(NSString *_Nullable))h;
@end

@interface WKContentWorld : NSObject @property (class, readonly) WKContentWorld *pageWorld, *defaultClientWorld; + (WKContentWorld *)worldWithName:(NSString *)n; @property (nullable, readonly, copy) NSString *name; @end
@interface WKUserScript : NSObject <NSCopying>
- (instancetype)initWithSource:(NSString *)s injectionTime:(WKUserScriptInjectionTime)t forMainFrameOnly:(BOOL)m; - (instancetype)initWithSource:(NSString *)s injectionTime:(WKUserScriptInjectionTime)t forMainFrameOnly:(BOOL)m inContentWorld:(WKContentWorld *)w;
@property (readonly, copy) NSString *source; @property (readonly) WKUserScriptInjectionTime injectionTime; @property (readonly, getter=isForMainFrameOnly) BOOL forMainFrameOnly; @property (readonly, retain) WKContentWorld *contentWorld;
@end
@interface WKUserContentController : NSObject
@property (readonly, copy) NSArray<WKUserScript *> *userScripts; - (void)addUserScript:(WKUserScript *)s; - (void)removeAllUserScripts;
- (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)h name:(NSString *)n; - (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)h contentWorld:(WKContentWorld *)w name:(NSString *)n; - (void)addScriptMessageHandlerWithReply:(id<WKScriptMessageHandlerWithReply>)h contentWorld:(WKContentWorld *)w name:(NSString *)n;
- (void)removeScriptMessageHandlerForName:(NSString *)n; - (void)removeScriptMessageHandlerForName:(NSString *)n contentWorld:(WKContentWorld *)w; - (void)removeAllScriptMessageHandlers; - (void)removeAllScriptMessageHandlersFromContentWorld:(WKContentWorld *)w;
@end
@interface WKSecurityOrigin : NSObject @property (readonly, copy) NSString *protocol, *host; @property (readonly) NSInteger port; @end
@interface WKFrameInfo : NSObject <NSCopying> @property (readonly, getter=isMainFrame) BOOL mainFrame; @property (readonly, copy) NSURLRequest *request; @property (readonly) WKSecurityOrigin *securityOrigin; @property (nullable, readonly, assign) WKWebView *webView; @end
@interface WKScriptMessage : NSObject @property (readonly, copy) id body; @property (nullable, readonly, assign) WKWebView *webView; @property (readonly, copy) WKFrameInfo *frameInfo; @property (readonly, copy) NSString *name; @property (readonly) WKContentWorld *world; @end
@interface WKNavigation : NSObject @end
@interface WKNavigationAction : NSObject
@property (readonly, copy) WKFrameInfo *sourceFrame; @property (nullable, readonly, copy) WKFrameInfo *targetFrame; @property (readonly) WKNavigationType navigationType; @property (readonly, copy) NSURLRequest *request; @property (readonly) BOOL shouldPerformDownload; @property (readonly) NSEventModifierFlags modifierFlags; @property (readonly) NSInteger buttonNumber;
@end
@interface WKNavigationResponse : NSObject @property (readonly, getter=isForMainFrame) BOOL forMainFrame; @property (readonly, copy) NSURLResponse *response; @property (readonly) BOOL canShowMIMEType; @end
@interface WKWindowFeatures : NSObject @end
@interface WKPreferences : NSObject <NSCopying>
@property CGFloat minimumFontSize; @property BOOL javaScriptEnabled, javaScriptCanOpenWindowsAutomatically, shouldPrintBackgrounds, tabFocusesLinks; @property (getter=isTextInteractionEnabled) BOOL textInteractionEnabled; @property (getter=isSiteSpecificQuirksModeEnabled) BOOL siteSpecificQuirksModeEnabled;
@property (getter=isElementFullscreenEnabled) BOOL elementFullscreenEnabled; @property (getter=isFraudulentWebsiteWarningEnabled) BOOL fraudulentWebsiteWarningEnabled; @property NSInteger inactiveSchedulingPolicy;
@end
@interface WKWebpagePreferences : NSObject @property NSInteger preferredContentMode; @property BOOL allowsContentJavaScript; @end
@interface WKHTTPCookieStore : NSObject @end
@interface WKWebsiteDataStore : NSObject
+ (WKWebsiteDataStore *)defaultDataStore; + (WKWebsiteDataStore *)nonPersistentDataStore; + (NSSet<NSString *> *)allWebsiteDataTypes; @property (readonly, getter=isPersistent) BOOL persistent; @property (readonly) WKHTTPCookieStore *httpCookieStore; @property (nullable, copy) NSArray *proxyConfigurations;
@end
@interface WKProcessPool : NSObject @end
@interface WKWebViewConfiguration : NSObject <NSCopying>
@property (retain) WKUserContentController *userContentController; @property (retain) WKPreferences *preferences; @property (retain) WKWebsiteDataStore *websiteDataStore; @property (retain) WKProcessPool *processPool; @property (nullable, copy) NSString *applicationNameForUserAgent; @property (null_unspecified, copy) WKWebpagePreferences *defaultWebpagePreferences;
@property NSUInteger mediaTypesRequiringUserActionForPlayback, userInterfaceDirectionPolicy; @property BOOL suppressesIncrementalRendering, allowsAirPlayForMediaPlayback, limitsNavigationsToAppBoundDomains, upgradeKnownHostsToHTTPS;
- (void)setURLSchemeHandler:(nullable id<WKURLSchemeHandler>)h forURLScheme:(NSString *)s; - (nullable id<WKURLSchemeHandler>)urlSchemeHandlerForURLScheme:(NSString *)s;
@end
@interface WKSnapshotConfiguration : NSObject @property CGRect rect; @property (nullable, copy) NSNumber *snapshotWidth; @property BOOL afterScreenUpdates; @end
@interface WKFindConfiguration : NSObject @property BOOL backwards, caseSensitive, wraps; @end
@interface WKFindResult : NSObject @property (readonly) BOOL matchFound; @end
@interface WKWebView : NSView
- (instancetype)initWithFrame:(NSRect)r configuration:(WKWebViewConfiguration *)c; @property (readonly, copy) WKWebViewConfiguration *configuration; @property (nullable, assign) id<WKNavigationDelegate> navigationDelegate; @property (nullable, assign) id<WKUIDelegate> UIDelegate;
- (nullable WKNavigation *)loadRequest:(NSURLRequest *)r; - (nullable WKNavigation *)loadHTMLString:(NSString *)s baseURL:(nullable NSURL *)u; - (nullable WKNavigation *)loadFileURL:(NSURL *)u allowingReadAccessToURL:(NSURL *)a; - (nullable WKNavigation *)loadData:(NSData *)d MIMEType:(NSString *)m characterEncodingName:(NSString *)e baseURL:(NSURL *)u;
@property (nullable, readonly, copy) NSString *title; @property (nullable, readonly, copy) NSURL *URL; @property (readonly, getter=isLoading) BOOL loading; @property (readonly) double estimatedProgress; @property (readonly) BOOL hasOnlySecureContent, canGoBack, canGoForward;
- (nullable WKNavigation *)goBack; - (nullable WKNavigation *)goForward; - (nullable WKNavigation *)reload; - (nullable WKNavigation *)reloadFromOrigin; - (void)stopLoading;
- (IBAction)goBack:(nullable id)s; - (IBAction)goForward:(nullable id)s; - (IBAction)reload:(nullable id)s; - (IBAction)reloadFromOrigin:(nullable id)s; - (IBAction)stopLoading:(nullable id)s;
- (void)evaluateJavaScript:(NSString *)s completionHandler:(void (^_Nullable)(id _Nullable, NSError *_Nullable))h; - (void)evaluateJavaScript:(NSString *)s inFrame:(nullable WKFrameInfo *)f inContentWorld:(WKContentWorld *)w completionHandler:(void (^_Nullable)(id _Nullable, NSError *_Nullable))h;
- (void)callAsyncJavaScript:(NSString *)s arguments:(nullable NSDictionary<NSString *, id> *)a inFrame:(nullable WKFrameInfo *)f inContentWorld:(WKContentWorld *)w completionHandler:(void (^_Nullable)(id _Nullable, NSError *_Nullable))h;
- (void)takeSnapshotWithConfiguration:(nullable WKSnapshotConfiguration *)c completionHandler:(void (^)(NSImage *_Nullable, NSError *_Nullable))h; - (void)findString:(NSString *)s withConfiguration:(nullable WKFindConfiguration *)c completionHandler:(void (^)(WKFindResult *))h;
@property (nullable, copy) NSString *customUserAgent, *mediaType; @property (nonatomic) CGFloat pageZoom, magnification; @property (nullable, copy) NSColor *underPageBackgroundColor; @property (getter=isInspectable) BOOL inspectable; @property BOOL allowsBackForwardNavigationGestures, allowsMagnification, allowsLinkPreview; + (BOOL)handlesURLScheme:(NSString *)s;
@end
NS_ASSUME_NONNULL_END
