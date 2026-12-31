// Observations.swift — Observation's Observations of macOS 26: the values of a closure, a new one each time that what it reads changes. It has the
// Observation module's name for programs that are built on a Mac; it is here because Scion builds Swift 6.1's Observation from its sources as they are.
import Observation

@available(macOS 15.0, *) @_originallyDefinedIn(module: "Observation", macOS 26.0)
public struct Observations<Element: Sendable, Failure: Error>: AsyncSequence, Sendable {
    let emit: @isolated(any) @Sendable () throws(Failure) -> Element
    public init(@_inheritActorContext _ emit: @escaping @isolated(any) @Sendable () throws(Failure) -> Element) { self.emit = emit }

    /// whether something changed since the last value, and who waits for it
    final class Change: @unchecked Sendable {
        private let lock = NSLock(); private var changed = true, ended = false, waiting: CheckedContinuation<Void, Never>?
        func tell(end: Bool = false) { lock.lock(); changed = true; if end { ended = true }; let w = waiting; waiting = nil; lock.unlock(); w?.resume() }
        /// false once its task is cancelled
        func wait() async -> Bool {
            await withTaskCancellationHandler {
                await withCheckedContinuation { c in lock.lock(); if changed || ended { lock.unlock(); c.resume() } else { waiting = c; lock.unlock() } }
            } onCancel: { tell(end: true) }
            return take()
        }
        private func take() -> Bool { lock.lock(); defer { lock.unlock() }; changed = false; return !ended }
    }
    public struct Iterator: AsyncIteratorProtocol {
        let emit: @isolated(any) @Sendable () throws(Failure) -> Element, change = Change(); var done = false
        static func value(isolation: isolated (any Actor)?, _ emit: @Sendable () throws(Failure) -> Element, _ change: Change) async -> Result<Element, Failure> {
            withObservationTracking { do throws(Failure) { return .success(try emit()) } catch { return .failure(error) } } onChange: { change.tell() }
        }
        @_implements(AsyncIteratorProtocol, next()) public mutating func _next() async throws -> Element? { try await next(isolation: nil) }
        public mutating func next(isolation iterationIsolation: isolated (any Actor)? = #isolation) async throws(Failure) -> Element? {
            if done { return nil }; guard await change.wait() else { done = true; return nil }
            switch await Self.value(isolation: emit.isolation, unsafeBitCast(emit, to: (@Sendable () throws(Failure) -> Element).self), change) {   // (it runs where it says it does)
            case .success(let v): return v
            case .failure(let e): done = true; throw e
            }
        }
    }
    public func makeAsyncIterator() -> Iterator { Iterator(emit: emit) }
}
