// Typed.swift: Network's connections and listeners with their protocols as types and with async (macOS 26), over NWConnection and NWListener.
// ponytail: TCP only; TLS, QUIC, UDP and framed messages (Coder, TLV) when an app needs them.
import _Concurrency
import Foundation

public protocol NetworkProtocolOptions<Metadata>: Sendable {
    associatedtype Metadata: Sendable
    /// the options of the older API
    var _options: NWProtocolOptions { get }
    static func _metadata(end: Bool) -> Metadata
}
public protocol OneToOneProtocol: NetworkProtocolOptions {}
public protocol StreamProtocol: NetworkProtocolOptions {}

public struct TCP: OneToOneProtocol, StreamProtocol {
    public struct Metadata: Sendable { public let endOfStream: Bool }
    var keepIdle: UInt32?, keepCount: UInt32 = 0, keepEvery: UInt32 = 0, noDelay = false
    public init() {}
    private func with(_ f: (inout TCP) -> Void) -> TCP { var t = self; f(&t); return t }
    public func noDelay(_ noDelay: Bool) -> TCP { with { $0.noDelay = noDelay } }
    public func keepalive(idleTimeInSeconds: UInt32, count: UInt32, intervalInSeconds: UInt32) -> TCP { with { $0.keepIdle = idleTimeInSeconds; $0.keepCount = count; $0.keepEvery = intervalInSeconds } }
    /// how long the system tries before it gives a connection up: a PC's own
    public func persistTimeout(_ persistTimeout: UInt32) -> TCP { self }
    public func retransmitConnectionDropTime(_ connectionDropTime: UInt32) -> TCP { self }
    public var _options: NWProtocolOptions { let o = NWProtocolTCP.Options(); o.noDelay = noDelay; return o }
    public static func _metadata(end: Bool) -> Metadata { Metadata(endOfStream: end) }
}

@resultBuilder public struct ProtocolStackBuilder {
    public static func buildBlock<Top, each Below>(_ top: Top, _ below: repeat each Below) -> (Top, repeat each Below) { (top, repeat each below) }
}
public protocol NWParametersProvider {
    var parameters: NWParameters { get set }
}
extension NWParametersProvider {
    private func with(_ f: (NWParameters) -> Void) -> Self { var s = self; let p = parameters.copy(); f(p); s.parameters = p; return s }
    public func localEndpoint(_ endpoint: NWEndpoint?) -> Self { with { $0.requiredLocalEndpoint = endpoint } }
    public func localPort(_ port: NWEndpoint.Port?) -> Self { with { $0.requiredLocalEndpoint = port.map { .hostPort(host: "0.0.0.0", port: $0) } } }
    public func requiredInterfaceType(_ type: NWInterface.InterfaceType) -> Self { with { $0.requiredInterfaceType = type; $0.acceptLocalOnly = type == .loopback } }
    public func allowLocalEndpointReuse(_ allow: Bool) -> Self { with { $0.allowLocalEndpointReuse = allow } }
}
public struct NWParametersBuilder<Top: NetworkProtocolOptions, each Below: NetworkProtocolOptions>: NWParametersProvider {
    public var parameters: NWParameters
    public init(@ProtocolStackBuilder _ stack: () -> (Top, repeat each Below)) {
        let all = stack(), top = withUnsafePointer(to: all) { UnsafeRawPointer($0).assumingMemoryBound(to: Top.self).pointee }   // (Swift 6.1 cannot take a tuple with a pack apart)
        parameters = NWParameters(); parameters.defaultProtocolStack.transportProtocol = top._options
    }
    @_alwaysEmitIntoClient public static func parameters(@ProtocolStackBuilder _ stack: () -> (Top, repeat each Below)) -> Self { .init(stack) }
}

public class NetworkChannel<ApplicationProtocol: NetworkProtocolOptions>: @unchecked Sendable {
    let connection: NWConnection
    static var queue: DispatchQueue { DispatchQueue(label: "scion.network.channel") }
    init(_ c: NWConnection) { connection = c }
}
extension NetworkChannel where ApplicationProtocol: StreamProtocol {
    public func send<Content: DataProtocol>(_ content: Content, endOfStream: Bool = false, metadata: () -> [NWProtocolMetadata] = { [] }) async throws {
        let d = Data(content)
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, any Error>) in
            connection.send(content: d, contentContext: endOfStream ? .finalMessage : .defaultStream, isComplete: true, completion: .contentProcessed { e in if let e { k.resume(throwing: e) } else { k.resume() } })
        }
    }
    public func receive(atLeast: Int, atMost: Int) async throws -> (content: Data, metadata: ApplicationProtocol.Metadata) {
        try await withCheckedThrowingContinuation { k in
            connection.receive(minimumIncompleteLength: atLeast, maximumLength: atMost) { d, _, end, e in if let e { k.resume(throwing: e) } else { k.resume(returning: (d ?? Data(), ApplicationProtocol._metadata(end: end))) } }
        }
    }
}
public final class NetworkConnection<ApplicationProtocol: NetworkProtocolOptions>: NetworkChannel<ApplicationProtocol>, @unchecked Sendable {
    public var remoteEndpoint: NWEndpoint? { connection.endpoint }
    /// it is one of a listener's: it lives as long as what is done with it
    func close() { connection.cancel() }
}

public protocol ListenerProvider: Sendable {}
public final class NetworkListener<ApplicationProtocol: NetworkProtocolOptions>: @unchecked Sendable {
    public enum State: Sendable { case setup, waiting(NWError), ready, failed(NWError), cancelled }
    let listener: NWListener, queue = DispatchQueue(label: "scion.network.listener")
    var told: (@isolated(any) @Sendable (NetworkListener<ApplicationProtocol>, State) -> Void)?
    public private(set) var state: State = .setup
    public var port: NWEndpoint.Port? { listener.port }
    public init(for provider: (any ListenerProvider)? = nil, using parameters: NWParametersBuilder<ApplicationProtocol>) throws { listener = try NWListener(using: parameters.parameters) }
    public func onStateUpdate(_ handler: @escaping @isolated(any) @Sendable (NetworkListener<ApplicationProtocol>, State) -> Void) -> Self { told = handler; return self }
    func listen(_ take: @escaping @Sendable (NWConnection) -> Void, _ end: @escaping @Sendable ((any Error)?) -> Void) {
        listener.newConnectionHandler = take
        listener.stateUpdateHandler = { [self] s in
            switch s { case .setup: state = .setup; case .waiting(let e): state = .waiting(e); case .ready: state = .ready; case .failed(let e): state = .failed(e); case .cancelled: state = .cancelled }
            let now = state; if let told { Task { await told(self, now) } }
            if case .failed(let e) = s { end(e) } else if case .cancelled = s { end(nil) }
        }
        listener.start(queue: queue)
    }
}
extension NetworkListener where ApplicationProtocol: OneToOneProtocol {
    /// listens until its task is cancelled; each connection has a task of its own
    public func run(_ handler: @escaping @isolated(any) @Sendable (NetworkConnection<ApplicationProtocol>) async throws -> Void) async throws {
        let (all, more) = AsyncThrowingStream<NWConnection, any Error>.makeStream()
        listen({ more.yield($0) }) { more.finish(throwing: $0) }
        try await withTaskCancellationHandler {
            try await withThrowingDiscardingTaskGroup { group in
                for try await c in all { group.addTask { c.start(queue: DispatchQueue(label: "scion.network.connection")); let n = NetworkConnection<ApplicationProtocol>(c); defer { n.close() }; try? await handler(n) } }
            }
        } onCancel: { listener.cancel() }
    }
}
