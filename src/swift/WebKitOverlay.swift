// The Swift side of WebKit that apps import: it goes in libswiftAppKit (WKWebView is in scion's AppKit), under the names of Apple's module.
import AppKit
import Foundation
import WebKit
import _Concurrency

private struct Unsent<T>: @unchecked Sendable { let value: T }

extension WKWebView {
    @_silgen_name("$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2in12contentWorldypSgSS_SDySSypGSo11WKFrameInfoCSgSo09WKContentL0CtYaKF")
    @MainActor public func callAsyncJavaScript(_ functionBody: String, arguments: [String: Any] = [:], in frame: WKFrameInfo? = nil, contentWorld: WKContentWorld) async throws -> Any? {
        let r: Unsent<Any?> = try await withCheckedThrowingContinuation { c in
            self.callAsyncJavaScript(functionBody, arguments: arguments, inFrame: frame, in: contentWorld) { v, e in if let e { c.resume(throwing: e) } else { c.resume(returning: Unsent(value: v)) } }
        }
        return r.value
    }

    @_silgen_name("$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF")
    @MainActor public func callAsyncJavaScript(_ functionBody: String, arguments: [String: Any] = [:], in frame: WKFrameInfo? = nil, in contentWorld: WKContentWorld, completionHandler: ((Result<Any, Error>) -> Void)? = nil) {
        self.callAsyncJavaScript(functionBody, arguments: arguments, inFrame: frame, in: contentWorld) { v, e in completionHandler?(e.map { .failure($0) } ?? .success(v ?? NSNull())) }
    }
}
