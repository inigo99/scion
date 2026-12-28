// Network.swift — Network.framework's Swift side: endpoints, addresses, parameters, path monitoring, and connections and
// listeners over BSD sockets (TCP and UDP; TLS is not there: such a connection fails saying so). Browsing finds nothing, as
// there is no mDNSResponder.
import Darwin
import Dispatch
@preconcurrency import Foundation

// MARK: errors, addresses, endpoints

public enum NWError: Error, Equatable, CustomDebugStringConvertible, Sendable {
    case posix(POSIXErrorCode)
    case dns(Int32)      // DNSServiceErrorType
    case tls(Int32)      // OSStatus
    public var debugDescription: String {
        switch self {
        case .posix(let c): return "POSIXErrorCode(rawValue: \(c.rawValue)): \(String(cString: strerror(c.rawValue)))"
        case .dns(let e): return "\(e)"
        case .tls(let e): return "\(e)"
        }
    }
}
private func posixError(_ e: Int32) -> NWError { .posix(POSIXErrorCode(rawValue: e) ?? .EIO) }

public protocol IPAddress: Sendable {
    var rawValue: Data { get }
    init?(_ rawValue: Data, _ interface: NWInterface?)
    init?(_ string: String)
    var interface: NWInterface? { get }
    var isLoopback: Bool { get }
    var isLinkLocal: Bool { get }
    var isMulticast: Bool { get }
}
private func parse(_ s: String, _ family: Int32, _ n: Int) -> Data? {
    var b = [UInt8](repeating: 0, count: 16)
    let bare = String(s.split(separator: "%", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
    return inet_pton(family, bare, &b) == 1 ? Data(b.prefix(n)) : nil
}
private func text(_ d: Data, _ family: Int32) -> String {
    var out = [CChar](repeating: 0, count: 64)
    return [UInt8](d).withUnsafeBytes { inet_ntop(family, $0.baseAddress, &out, 64) } == nil ? "" : String(cString: out)
}
public struct IPv4Address: IPAddress, Hashable, CustomDebugStringConvertible {
    public let rawValue: Data
    public let interface: NWInterface?
    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) { guard rawValue.count == 4 else { return nil }; self.rawValue = Data(rawValue); self.interface = interface }
    public init?(_ string: String) { guard let d = parse(string, AF_INET, 4) else { return nil }; rawValue = d; interface = nil }
    private init(_ b: [UInt8]) { rawValue = Data(b); interface = nil }
    public static let any = IPv4Address([0, 0, 0, 0]), broadcast = IPv4Address([255, 255, 255, 255]), loopback = IPv4Address([127, 0, 0, 1])
    public var isLoopback: Bool { rawValue[0] == 127 }
    public var isLinkLocal: Bool { rawValue[0] == 169 && rawValue[1] == 254 }
    public var isMulticast: Bool { rawValue[0] & 0xf0 == 0xe0 }
    public var debugDescription: String { text(rawValue, AF_INET) }
    public static func == (a: IPv4Address, b: IPv4Address) -> Bool { a.rawValue == b.rawValue }
    public func hash(into h: inout Hasher) { h.combine(rawValue) }
}
public struct IPv6Address: IPAddress, Hashable, CustomDebugStringConvertible {
    public let rawValue: Data
    public let interface: NWInterface?
    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) { guard rawValue.count == 16 else { return nil }; self.rawValue = Data(rawValue); self.interface = interface }
    public init?(_ string: String) { guard let d = parse(string, AF_INET6, 16) else { return nil }; rawValue = d; interface = nil }
    private init(_ last: UInt8) { rawValue = Data([UInt8](repeating: 0, count: 15) + [last]); interface = nil }
    public static let any = IPv6Address(0 as UInt8), loopback = IPv6Address(1 as UInt8)
    public var isAny: Bool { self == .any }
    public var isLoopback: Bool { self == .loopback }
    public var isLinkLocal: Bool { rawValue[0] == 0xfe && rawValue[1] & 0xc0 == 0x80 }
    public var isUniqueLocal: Bool { rawValue[0] & 0xfe == 0xfc }
    public var isMulticast: Bool { rawValue[0] == 0xff }
    public var isIPv4Mapped: Bool { rawValue.prefix(12) == Data([UInt8](repeating: 0, count: 10) + [0xff, 0xff]) }
    public var asIPv4: IPv4Address? { isIPv4Mapped ? IPv4Address(Data(rawValue.suffix(4))) : nil }
    public var debugDescription: String { text(rawValue, AF_INET6) }
    public static func == (a: IPv6Address, b: IPv6Address) -> Bool { a.rawValue == b.rawValue }
    public func hash(into h: inout Hasher) { h.combine(rawValue) }
}

public struct NWInterface: Hashable, CustomDebugStringConvertible, Sendable {
    public enum InterfaceType: Sendable { case other, wifi, cellular, wiredEthernet, loopback }
    public let type: InterfaceType
    public let name: String
    public let index: Int
    public var debugDescription: String { name }
}

public enum NWEndpoint: Hashable, CustomDebugStringConvertible, Sendable {
    public enum Host: Hashable, CustomDebugStringConvertible, ExpressibleByStringLiteral, Sendable {
        case name(String, NWInterface?)
        case ipv4(IPv4Address)
        case ipv6(IPv6Address)
        public init(stringLiteral: String) { self.init(stringLiteral) }
        public init(_ string: String) {
            if let a = IPv4Address(string) { self = .ipv4(a) } else if let a = IPv6Address(string) { self = .ipv6(a) } else { self = .name(string, nil) }
        }
        public var interface: NWInterface? { switch self { case .name(_, let i): return i; case .ipv4(let a): return a.interface; case .ipv6(let a): return a.interface } }
        public var debugDescription: String { switch self { case .name(let n, _): return n; case .ipv4(let a): return a.debugDescription; case .ipv6(let a): return a.debugDescription } }
    }
    public struct Port: Hashable, CustomDebugStringConvertible, ExpressibleByIntegerLiteral, RawRepresentable, Sendable {
        public let rawValue: UInt16
        public static let any: Port = 0, ssh: Port = 22, smtp: Port = 25, http: Port = 80, pop: Port = 110, imap: Port = 143, https: Port = 443, imaps: Port = 993, socks: Port = 1080
        public init?(_ service: String) { if let n = UInt16(service) { rawValue = n } else if let s = getservbyname(service, nil) { rawValue = UInt16(bigEndian: UInt16(truncatingIfNeeded: s.pointee.s_port)) } else { return nil } }
        public init(integerLiteral value: UInt16) { rawValue = value }
        public init?(rawValue: UInt16) { self.rawValue = rawValue }
        public var debugDescription: String { "\(rawValue)" }
    }
    case hostPort(host: NWEndpoint.Host, port: NWEndpoint.Port)
    case service(name: String, type: String, domain: String, interface: NWInterface?)
    case unix(path: String)
    case url(URL)
    public var interface: NWInterface? { switch self { case .hostPort(let h, _): return h.interface; case .service(_, _, _, let i): return i; default: return nil } }
    public var debugDescription: String {
        switch self {
        case .hostPort(let h, let p): if case .ipv6 = h { return "\(h).\(p)" }; return "\(h):\(p)"
        case .service(let n, let t, let d, _): return "\(n).\(t).\(d)"
        case .unix(let p): return p
        case .url(let u): return u.absoluteString
        }
    }
}

// MARK: protocols and parameters

open class NWProtocolDefinition: Hashable, CustomDebugStringConvertible {
    public let name: String
    init(_ n: String) { name = n }
    public static func == (a: NWProtocolDefinition, b: NWProtocolDefinition) -> Bool { a === b }
    public func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(self)) }
    public var debugDescription: String { name }
}
open class NWProtocolOptions { init() {} }
open class NWProtocolMetadata { init() {} }
open class NWProtocol {}
public class NWProtocolTCP: NWProtocol {
    public static let definition = NWProtocolDefinition("tcp")
    public class Options: NWProtocolOptions {
        public var noDelay = false, noPush = false, noOptions = false, enableKeepalive = false, enableFastOpen = false, disableAckStretching = false, disableECN = false, retransmitFinDrop = false
        public var keepaliveCount = 0, keepaliveIdle = 0, keepaliveInterval = 0, maximumSegmentSize = 0, connectionTimeout = 0, persistTimeout = 0, connectionDropTime = 0
        public override init() { super.init() }
    }
}
public class NWProtocolUDP: NWProtocol {
    public static let definition = NWProtocolDefinition("udp")
    public class Options: NWProtocolOptions { public var preferNoChecksum = false; public override init() { super.init() } }
}
public class NWProtocolTLS: NWProtocol {
    public static let definition = NWProtocolDefinition("tls")
    public class Options: NWProtocolOptions { public override init() { super.init() } }
}
public final class NWParameters: CustomDebugStringConvertible {
    public final class ProtocolStack { public var applicationProtocols: [NWProtocolOptions] = []; public var transportProtocol: NWProtocolOptions?; public var internetProtocol: NWProtocolOptions? }
    public enum MultipathServiceType: Sendable { case disabled, handover, interactive, aggregate }
    public enum ServiceClass: Sendable { case bestEffort, background, interactiveVideo, interactiveVoice, responsiveData, signaling }
    public enum ExpiredDNSBehavior: Sendable { case systemDefault, allow, prohibit, persistent }
    public let defaultProtocolStack = ProtocolStack()
    public var requiredInterfaceType: NWInterface.InterfaceType = .other, requiredInterface: NWInterface?, prohibitedInterfaces: [NWInterface]?, prohibitedInterfaceTypes: [NWInterface.InterfaceType]?
    public var prohibitExpensivePaths = false, prohibitConstrainedPaths = false, preferNoProxies = false, allowFastOpen = false, allowLocalEndpointReuse = false, acceptLocalOnly = false, includePeerToPeer = false
    public var requiredLocalEndpoint: NWEndpoint?
    public var multipathServiceType: MultipathServiceType = .disabled, serviceClass: ServiceClass = .bestEffort, expiredDNSBehavior: ExpiredDNSBehavior = .systemDefault
    var tls = false
    public init() {}
    public convenience init(tls: NWProtocolTLS.Options?, tcp: NWProtocolTCP.Options = NWProtocolTCP.Options()) { self.init(); defaultProtocolStack.transportProtocol = tcp; if let tls { self.tls = true; defaultProtocolStack.applicationProtocols = [tls] } }
    public convenience init(dtls: NWProtocolTLS.Options?, udp: NWProtocolUDP.Options = NWProtocolUDP.Options()) { self.init(); defaultProtocolStack.transportProtocol = udp; if let dtls { tls = true; defaultProtocolStack.applicationProtocols = [dtls] } }
    public class var tcp: NWParameters { NWParameters(tls: nil) }
    public class var tls: NWParameters { NWParameters(tls: NWProtocolTLS.Options()) }
    public class var udp: NWParameters { NWParameters(dtls: nil) }
    public class var dtls: NWParameters { NWParameters(dtls: NWProtocolTLS.Options()) }
    var isUDP: Bool { defaultProtocolStack.transportProtocol is NWProtocolUDP.Options }
    public func copy() -> NWParameters { let p = NWParameters(); p.tls = tls; p.defaultProtocolStack.transportProtocol = defaultProtocolStack.transportProtocol; p.defaultProtocolStack.applicationProtocols = defaultProtocolStack.applicationProtocols; p.requiredLocalEndpoint = requiredLocalEndpoint; p.allowLocalEndpointReuse = allowLocalEndpointReuse; p.includePeerToPeer = includePeerToPeer; p.acceptLocalOnly = acceptLocalOnly; return p }
    public var debugDescription: String { (tls ? "tls, " : "") + (isUDP ? "udp" : "tcp") }
}
/// A proxy for a web view or a URL session. ponytail: kept as given; URLSession here goes by the environment's https_proxy
public struct ProxyConfiguration: Sendable {
    let endpoint: NWEndpoint, kind: String
    public var allowFailover = false, excludedDomains: [String] = [], matchDomains: [String] = []
    public init(httpCONNECTProxy: NWEndpoint, tlsOptions: NWProtocolTLS.Options? = nil) { endpoint = httpCONNECTProxy; kind = "http" }
    public init(socksv5Proxy: NWEndpoint) { endpoint = socksv5Proxy; kind = "socks" }
    public mutating func applyCredential(username: String, password: String) {}
}

// MARK: the state of the network

public struct NWPath: Equatable, Sendable, CustomDebugStringConvertible {
    public enum Status: Sendable { case satisfied, unsatisfied, requiresConnection }
    public enum UnsatisfiedReason: Sendable { case notAvailable, cellularDenied, wifiDenied, localNetworkDenied, vpnInactive }
    public let status: Status
    public let availableInterfaces: [NWInterface]
    public var unsatisfiedReason: UnsatisfiedReason { .notAvailable }
    public var isExpensive: Bool { false }
    public var isConstrained: Bool { false }
    public var supportsIPv4: Bool { status == .satisfied }
    public var supportsIPv6: Bool { status == .satisfied }
    public var supportsDNS: Bool { status == .satisfied }
    public var gateways: [NWEndpoint] { [] }
    public let localEndpoint: NWEndpoint?, remoteEndpoint: NWEndpoint?
    public func usesInterfaceType(_ t: NWInterface.InterfaceType) -> Bool { availableInterfaces.contains { $0.type == t } }
    public var debugDescription: String { "\(status)" }
    /// the interfaces that are up and have an address: any but the loopback means a network
    static func now(_ local: NWEndpoint? = nil, _ remote: NWEndpoint? = nil) -> NWPath {
        var list: UnsafeMutablePointer<ifaddrs>?, found: [NWInterface] = [], wifi: Set<String> = []
        if getifaddrs(&list) == 0 {
            var p = list
            while let i = p {
                let n = String(cString: i.pointee.ifa_name), f = Int32(bitPattern: i.pointee.ifa_flags)
                if let d = i.pointee.ifa_data, d.load(as: UInt8.self) == 0x47 { wifi.insert(n) }   // IFT_IEEE80211: Scion's getifaddrs says it
                if f & IFF_UP != 0, f & IFF_LOOPBACK == 0, let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET) || a.pointee.sa_family == UInt8(AF_INET6), !found.contains(where: { $0.name == n }) {
                    found.append(NWInterface(type: wifi.contains(n) ? .wifi : .wiredEthernet, name: n, index: Int(if_nametoindex(n))))
                }
                p = i.pointee.ifa_next
            }
            freeifaddrs(list)
        }
        return NWPath(status: found.isEmpty ? .unsatisfied : .satisfied, availableInterfaces: found, localEndpoint: local, remoteEndpoint: remote)
    }
}
public final class NWPathMonitor: @unchecked Sendable {
    @preconcurrency public var pathUpdateHandler: (@Sendable (NWPath) -> Void)?
    public private(set) var currentPath = NWPath.now()
    public private(set) var queue: DispatchQueue?
    private var timer: DispatchSourceTimer?
    public init() {}
    public init(requiredInterfaceType: NWInterface.InterfaceType) {}
    public init(prohibitedInterfaceTypes: [NWInterface.InterfaceType]) {}
    public func start(queue: DispatchQueue) {   // ponytail: looks every 5 seconds
        self.queue = queue
        queue.async { self.pathUpdateHandler?(self.currentPath) }
        let t = DispatchSource.makeTimerSource(queue: queue); t.schedule(deadline: .now() + 5, repeating: 5)
        t.setEventHandler { [weak self] in guard let self else { return }; let p = NWPath.now(); if p != self.currentPath { self.currentPath = p; self.pathUpdateHandler?(p) } }
        timer = t; t.resume()
    }
    public func cancel() { timer?.cancel(); timer = nil; pathUpdateHandler = nil }
}

// MARK: connections

private func sockaddrs(_ h: NWEndpoint.Host, _ port: NWEndpoint.Port, _ type: Int32) -> Result<[(Int32, Data)], NWError> {
    var hints = addrinfo(), r: UnsafeMutablePointer<addrinfo>?
    hints.ai_socktype = type; hints.ai_family = AF_UNSPEC
    let e = getaddrinfo(h.debugDescription, "\(port.rawValue)", &hints, &r); guard e == 0 else { return .failure(.dns(-65554)) }   // kDNSServiceErr_NoSuchRecord
    var out: [(Int32, Data)] = [], p = r
    while let a = p { out.append((a.pointee.ai_family, Data(bytes: a.pointee.ai_addr, count: Int(a.pointee.ai_addrlen)))); p = a.pointee.ai_next }
    freeaddrinfo(r); return .success(out)
}
private func endpoint(_ fd: Int32, peer: Bool) -> NWEndpoint? {
    var b = [UInt8](repeating: 0, count: 128), n = socklen_t(128)
    let ok = b.withUnsafeMutableBytes { p in let s = p.baseAddress!.assumingMemoryBound(to: sockaddr.self); return peer ? getpeername(fd, s, &n) : getsockname(fd, s, &n) }
    guard ok == 0 else { return nil }
    let port = NWEndpoint.Port(integerLiteral: UInt16(b[2]) << 8 | UInt16(b[3]))
    return Int32(b[1]) == AF_INET ? IPv4Address(Data(b[4..<8])).map { .hostPort(host: .ipv4($0), port: port) } : Int32(b[1]) == AF_INET6 ? IPv6Address(Data(b[8..<24])).map { .hostPort(host: .ipv6($0), port: port) } : nil
}
public final class NWConnection: CustomDebugStringConvertible, @unchecked Sendable {
    public enum State: Equatable, Sendable { case setup, waiting(NWError), preparing, ready, failed(NWError), cancelled }
    public enum SendCompletion { case contentProcessed(@Sendable (NWError?) -> Void), idempotent }
    public final class ContentContext: Sendable {
        public let identifier: String, isFinal: Bool
        public init(identifier: String, expiration: UInt64 = 0, priority: Double = 0.5, isFinal: Bool = false, antecedent: ContentContext? = nil, metadata: [NWProtocolMetadata]? = []) { self.identifier = identifier; self.isFinal = isFinal }
        public static let defaultMessage = ContentContext(identifier: "Default message"), finalMessage = ContentContext(identifier: "Final message", isFinal: true), defaultStream = ContentContext(identifier: "Default stream")
    }
    public private(set) var state: State = .setup
    public var stateUpdateHandler: (@Sendable (State) -> Void)?, pathUpdateHandler: (@Sendable (NWPath) -> Void)?, viabilityUpdateHandler: (@Sendable (Bool) -> Void)?, betterPathUpdateHandler: (@Sendable (Bool) -> Void)?
    public let endpoint: NWEndpoint, parameters: NWParameters
    public private(set) var queue: DispatchQueue?
    public var currentPath: NWPath? { fd < 0 ? nil : NWPath.now(Network.endpoint(fd, peer: false), Network.endpoint(fd, peer: true)) }
    public var maximumDatagramSize: Int { 65507 }
    private var fd: Int32 = -1
    private let io = DispatchQueue(label: "scion.network.read"), out = DispatchQueue(label: "scion.network.write")   // (reads and writes wait on these,
    private var held = true                                                                                                    //  held until it connects)
    private func letGo() { if held { held = false; io.resume(); out.resume() } }
    public init(host: NWEndpoint.Host, port: NWEndpoint.Port, using: NWParameters) { endpoint = .hostPort(host: host, port: port); parameters = using; io.suspend(); out.suspend() }
    public init(to: NWEndpoint, using: NWParameters) { endpoint = to; parameters = using; io.suspend(); out.suspend() }
    init(accepted: Int32, _ p: NWParameters) { fd = accepted; parameters = p; endpoint = Network.endpoint(accepted, peer: true) ?? .hostPort(host: "0.0.0.0", port: 0); held = false }
    deinit { letGo(); if fd >= 0 { close(fd) } }
    public var debugDescription: String { "[\(endpoint) \(parameters)]" }
    private func go(_ s: State) { queue?.async { if self.state == .cancelled { return }; self.state = s; self.stateUpdateHandler?(s) } }
    public func start(queue: DispatchQueue) {
        self.queue = queue; go(.preparing)
        if parameters.tls { letGo(); go(.failed(.posix(.EPROTONOSUPPORT))); return }   // ponytail: no TLS; URLSession has it
        if fd >= 0 { go(.ready); return }
        DispatchQueue.global().async { [self] in
            defer { letGo() }
            guard case .hostPort(let h, let p) = endpoint else { go(.failed(.posix(.EAFNOSUPPORT))); return }
            let type = parameters.isUDP ? SOCK_DGRAM : SOCK_STREAM
            switch sockaddrs(h, p, type) {
            case .failure(let e): go(.waiting(e))
            case .success(let all):
                var err: Int32 = EHOSTUNREACH
                for (family, a) in all {
                    let s = socket(family, type, 0); if s < 0 { err = errno; continue }
                    let n = [UInt8](a).withUnsafeBytes { connect(s, $0.baseAddress!.assumingMemoryBound(to: sockaddr.self), socklen_t(a.count)) }
                    if n == 0 {
                        if let t = parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options, t.noDelay { var one: Int32 = 1; setsockopt(s, IPPROTO_TCP, TCP_NODELAY, &one, 4) }
                        fd = s; go(.ready); return
                    }
                    err = errno; close(s)
                }
                go(.waiting(posixError(err)))
            }
        }
    }
    public func send(content: Data?, contentContext: ContentContext = .defaultMessage, isComplete: Bool = true, completion: SendCompletion) {
        out.async { [self] in
            var e: Int32 = 0; let b = [UInt8](content ?? Data()); var at = 0
            if fd < 0 { e = ENOTCONN }
            while e == 0, at < b.count { let n = b.withUnsafeBytes { Darwin.send(fd, $0.baseAddress! + at, b.count - at, 0) }; if n < 0 { if errno != EINTR { e = errno } } else { at += n } }
            if e == 0, contentContext.isFinal, isComplete, !parameters.isUDP { shutdown(fd, SHUT_WR) }
            if case .contentProcessed(let done) = completion { let r = e == 0 ? nil : posixError(e); queue?.async { done(r) } }
        }
    }
    public func receive(minimumIncompleteLength: Int, maximumLength: Int, completion: @escaping @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void) {
        io.async { [self] in
            var got = Data(), b = [UInt8](repeating: 0, count: min(max(maximumLength, 1), 1 << 16)), e: Int32 = 0, end = false
            if fd < 0 { e = ENOTCONN }
            repeat {
                if e != 0 { break }
                let n = recv(fd, &b, min(b.count, maximumLength - got.count), 0)
                if n > 0 { got.append(contentsOf: b[0..<n]) } else if n == 0 { end = true } else if errno != EINTR { e = errno }
            } while !end && e == 0 && got.count < minimumIncompleteLength && !parameters.isUDP
            let d = got.isEmpty ? nil : got, done = end || parameters.isUDP, r = e == 0 ? nil : posixError(state == .cancelled ? ECANCELED : e)
            queue?.async { completion(d, end ? .finalMessage : .defaultStream, done, r) }
        }
    }
    public func receiveMessage(completion: @escaping @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void) { receive(minimumIncompleteLength: 1, maximumLength: 65536, completion: completion) }
    public func batch(_ b: () -> Void) { b() }
    public func restart() {}
    public func cancelCurrentEndpoint() { cancel() }
    public func forceCancel() { cancel() }
    public func cancel() { if fd >= 0 { shutdown(fd, SHUT_RDWR) }; queue?.async { if self.state == .cancelled { return }; self.state = .cancelled; self.stateUpdateHandler?(.cancelled); self.stateUpdateHandler = nil } }
}
public final class NWListener: @unchecked Sendable {
    public enum State: Equatable, Sendable { case setup, waiting(NWError), ready, failed(NWError), cancelled }
    public struct Service: Equatable, Sendable { public let name: String?, type: String, domain: String?; public init(name: String? = nil, type: String, domain: String? = nil) { self.name = name; self.type = type; self.domain = domain } }
    public private(set) var state: State = .setup, port: NWEndpoint.Port?, queue: DispatchQueue?
    public var stateUpdateHandler: (@Sendable (State) -> Void)?, newConnectionHandler: (@Sendable (NWConnection) -> Void)?, service: Service?, newConnectionLimit = -1
    public let parameters: NWParameters
    private var fd: Int32 = -1
    public init(using: NWParameters, on: NWEndpoint.Port = .any) throws {   // ponytail: TCP over IPv4
        parameters = using; if using.isUDP || using.tls { throw NWError.posix(.EPROTONOSUPPORT) }
        fd = socket(AF_INET, SOCK_STREAM, 0); var one: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, 4)
        var a = sockaddr_in(), want = on; a.sin_len = 16; a.sin_family = UInt8(AF_INET); a.sin_addr.s_addr = using.acceptLocalOnly ? inet_addr("127.0.0.1") : 0
        if case .hostPort(let h, let p)? = using.requiredLocalEndpoint { if case .ipv4(let i) = h { a.sin_addr.s_addr = inet_addr(i.debugDescription) }; if want == .any { want = p } }
        a.sin_port = want.rawValue.bigEndian
        let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, 16) } }
        if r != 0 || listen(fd, 64) != 0 { let e = errno; close(fd); fd = -1; throw posixError(e) }
        if case .hostPort(_, let p)? = endpoint(fd, peer: false) { port = p }
    }
    deinit { if fd >= 0 { close(fd) } }
    public func start(queue: DispatchQueue) {
        self.queue = queue; queue.async { self.state = .ready; self.stateUpdateHandler?(.ready) }
        let fd = self.fd, p = parameters
        Thread.detachNewThread { [weak self] in
            while true { let c = accept(fd, nil, nil); if c < 0 { if errno == EINTR { continue }; break }; guard let self, self.state != .cancelled else { close(c); break }; let n = NWConnection(accepted: c, p); queue.async { self.newConnectionHandler?(n) } }
        }
    }
    public func cancel() { if fd >= 0 { shutdown(fd, SHUT_RDWR); close(fd); fd = -1 }; queue?.async { self.state = .cancelled; self.stateUpdateHandler?(.cancelled); self.stateUpdateHandler = nil; self.newConnectionHandler = nil } }
}

// MARK: Bonjour: nothing answers

public final class NWBrowser: CustomDebugStringConvertible, @unchecked Sendable {
    public enum State: Equatable, Sendable { case setup, ready, failed(NWError), cancelled, waiting(NWError) }
    public enum Descriptor: Hashable, Sendable { case bonjour(type: String, domain: String?), bonjourWithTXTRecord(type: String, domain: String?) }
    public struct Result: Hashable, Sendable {
        public enum Metadata: Hashable, Sendable { case none }
        public enum Change: Hashable, Sendable { case identical, added(Result), removed(Result), changed(old: Result, new: Result, flags: Flags); public struct Flags: OptionSet, Hashable, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue } } }
        public let endpoint: NWEndpoint, interfaces: [NWInterface], metadata: Metadata
    }
    public private(set) var state: State = .setup, queue: DispatchQueue?
    public var stateUpdateHandler: ((State) -> Void)?, browseResultsChangedHandler: ((Set<Result>, Set<Result.Change>) -> Void)?
    public let descriptor: Descriptor, parameters: NWParameters
    public var browseResults: Set<Result> { [] }
    public init(for descriptor: Descriptor, using parameters: NWParameters) { self.descriptor = descriptor; self.parameters = parameters }
    public func start(queue: DispatchQueue) { self.queue = queue; queue.async { self.state = .ready; self.stateUpdateHandler?(.ready) } }
    public func cancel() { queue?.async { self.state = .cancelled; self.stateUpdateHandler?(.cancelled); self.stateUpdateHandler = nil; self.browseResultsChangedHandler = nil } }
    public var debugDescription: String { "\(descriptor)" }
}
