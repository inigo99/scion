// The async APIs of Foundation (macOS 12) that apps call: URLSession's data and download methods. Built into the
// Foundation overlay only once _Concurrency exists (src/build_swift_overlays.sh, second pass after
// src/build_swift_concurrency.sh). ponytail: the delegate is not told about the task.
import _Concurrency

extension URLSession {
    public func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { c in
            // (inside the overlay the Objective-C method takes the NSURLRequest itself: no bridging here)
            dataTask(with: request._bridgeToObjectiveC()) { d, r, e in
                if let r = r { c.resume(returning: (d ?? Data(), r)) } else { c.resume(throwing: (e as Error?) ?? URLError(.unknown)) }
            }.resume()
        }
    }
    public func data(from url: URL, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url), delegate: delegate)
    }
}

extension NotificationCenter {
    /// the notifications of a name, as they are posted, until the loop over them ends
    public func notifications(named name: Notification.Name, object: AnyObject? = nil) -> Notifications { Notifications(self, name, object) }
    public final class Notifications: AsyncSequence, @unchecked Sendable {
        public typealias Element = Notification
        let center: NotificationCenter, name: Notification.Name
        weak var object: AnyObject?
        let any: Bool
        init(_ c: NotificationCenter, _ n: Notification.Name, _ o: AnyObject?) { center = c; name = n; object = o; any = o == nil }
        public struct Iterator: AsyncIteratorProtocol {
            var stream: AsyncStream<Notification>.Iterator
            public mutating func next() async -> Notification? { await stream.next() }
        }
        public func makeAsyncIterator() -> Iterator {
            guard any || object != nil else { return Iterator(stream: AsyncStream { $0.finish() }.makeAsyncIterator()) }
            return Iterator(stream: AsyncStream { c in
                nonisolated(unsafe) let token = center.addObserver(forName: name, object: object, queue: nil) { c.yield($0) }
                c.onTermination = { [center] _ in center.removeObserver(token) }
            }.makeAsyncIterator())
        }
    }
}
