// SHA-384, the hashes that are only good for telling files apart (Insecure), and AES.GCM, over libSystem's CommonCrypto.
import Foundation

@_silgen_name("CC_MD5") private func cc_md5(_ m: UnsafePointer<UInt8>, _ n: UInt32, _ out: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8>?
@_silgen_name("CC_SHA1") private func cc_sha1(_ m: UnsafePointer<UInt8>, _ n: UInt32, _ out: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8>?
@_silgen_name("CC_SHA384") private func cc_sha384(_ m: UnsafePointer<UInt8>, _ n: UInt32, _ out: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8>?
@_silgen_name("CCCrypt") private func cc_crypt(_ op: UInt32, _ alg: UInt32, _ options: UInt32, _ key: UnsafePointer<UInt8>, _ kn: Int, _ iv: UnsafePointer<UInt8>?, _ m: UnsafePointer<UInt8>, _ n: Int, _ out: UnsafeMutablePointer<UInt8>, _ room: Int, _ moved: UnsafeMutablePointer<Int>) -> Int32

public struct SHA384Digest: Digest {
    let bytes: [UInt8]
    public static var byteCount: Int { 48 }
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
}
public struct SHA384: HashFunction {   // ponytail: keeps the message until finalize
    public typealias Digest = SHA384Digest
    public static var blockByteCount: Int { 128 }
    public static var byteCount: Int { 48 }
    var message: [UInt8] = []
    public init() {}
    public mutating func update(bufferPointer: UnsafeRawBufferPointer) { message.append(contentsOf: bufferPointer) }
    public func finalize() -> SHA384Digest { var h = [UInt8](repeating: 0, count: 48); _ = cc_sha384(message, UInt32(message.count), &h); return SHA384Digest(bytes: h) }
}
public enum Insecure {
    public struct MD5Digest: Digest {
        let bytes: [UInt8]
        public static var byteCount: Int { 16 }
        public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
    }
    public struct MD5: HashFunction {   // ponytail: keeps the message until finalize
        public typealias Digest = MD5Digest
        public static var blockByteCount: Int { 64 }
        public static var byteCount: Int { 16 }
        var message: [UInt8] = []
        public init() {}
        public mutating func update(bufferPointer: UnsafeRawBufferPointer) { message.append(contentsOf: bufferPointer) }
        public func finalize() -> MD5Digest { var h = [UInt8](repeating: 0, count: 16); _ = cc_md5(message, UInt32(message.count), &h); return MD5Digest(bytes: h) }
    }
    public struct SHA1Digest: Digest {
        let bytes: [UInt8]
        public static var byteCount: Int { 20 }
        public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
    }
    public struct SHA1: HashFunction {   // ponytail: keeps the message until finalize
        public typealias Digest = SHA1Digest
        public static var blockByteCount: Int { 64 }
        public static var byteCount: Int { 20 }
        var message: [UInt8] = []
        public init() {}
        public mutating func update(bufferPointer: UnsafeRawBufferPointer) { message.append(contentsOf: bufferPointer) }
        public func finalize() -> SHA1Digest { var h = [UInt8](repeating: 0, count: 20); _ = cc_sha1(message, UInt32(message.count), &h); return SHA1Digest(bytes: h) }
    }
}

// MARK: AES in Galois/Counter Mode (NIST SP 800-38D)

public enum AES {
    public enum GCM {
        public struct Nonce: ContiguousBytes, Sequence, Sendable {
            let bytes: [UInt8]
            public init() { bytes = (0..<12).map { _ in UInt8.random(in: 0...255) } }
            public init<D>(data: D) throws where D: DataProtocol { bytes = [UInt8](data); if bytes.count < 12 { throw CryptoKitError.incorrectParameterSize } }
            public func makeIterator() -> Array<UInt8>.Iterator { bytes.makeIterator() }
            public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
        }
        public struct SealedBox: Sendable {
            public let nonce: Nonce, ciphertext: Data, tag: Data
            public var combined: Data? { nonce.bytes.count == 12 ? Data(nonce.bytes) + ciphertext + tag : nil }
            public init<D>(combined: D) throws where D: DataProtocol { let b = [UInt8](combined); if b.count < 28 { throw CryptoKitError.incorrectParameterSize }; try self.init(nonce: Nonce(data: b[0..<12]), ciphertext: b[12..<(b.count - 16)], tag: b[(b.count - 16)...]) }
            public init(combined: Data) throws { try self.init(combined: [UInt8](combined)) }
            public init<C, T>(nonce: Nonce, ciphertext: C, tag: T) throws where C: DataProtocol, T: DataProtocol { if tag.count != 16 { throw CryptoKitError.incorrectParameterSize }; self.nonce = nonce; self.ciphertext = Data([UInt8](ciphertext)); self.tag = Data([UInt8](tag)) }
        }
        private static func ecb(_ key: [UInt8], _ m: [UInt8]) -> [UInt8] { var o = [UInt8](repeating: 0, count: m.count + 16), n = 0; _ = cc_crypt(0, 0, 2, key, key.count, nil, m, m.count, &o, o.count, &n); return Array(o[0..<m.count]) }
        private static func word(_ b: ArraySlice<UInt8>) -> UInt64 { b.reduce(0) { $0 << 8 | UInt64($1) } }
        /// GHASH, a bit at a time. ponytail: slow for many megabytes
        private static func ghash(_ h: [UInt8], _ parts: [[UInt8]]) -> [UInt8] {
            let h1 = word(h[0..<8]), h0 = word(h[8..<16]); var y1: UInt64 = 0, y0: UInt64 = 0
            func add(_ b: ArraySlice<UInt8>) {
                let p = Array(b) + [UInt8](repeating: 0, count: 16 - b.count); let x1 = y1 ^ word(p[0..<8]), x0 = y0 ^ word(p[8..<16]); var v1 = h1, v0 = h0; y1 = 0; y0 = 0
                for i in 0..<128 { let on = (i < 64 ? x1 >> UInt64(63 - i) : x0 >> UInt64(127 - i)) & 1, m = 0 &- on; y1 ^= v1 & m; y0 ^= v0 & m; let c = 0 &- (v0 & 1); v0 = v0 >> 1 | v1 << 63; v1 = v1 >> 1 ^ (0xE1 << 56 & c) }
            }
            for p in parts { var i = 0; while i < p.count { add(p[i..<min(i + 16, p.count)]); i += 16 } }
            return be(y1, y0)
        }
        private static func be(_ a: UInt64, _ b: UInt64) -> [UInt8] { var o: [UInt8] = []; for v in [a.bigEndian, b.bigEndian] { withUnsafeBytes(of: v) { o += $0 } }; return o }
        private static func lengths(_ a: Int, _ b: Int) -> [UInt8] { be(UInt64(a * 8), UInt64(b * 8)) }
        /// the text with the key stream over it, and what the tag is hidden with
        private static func run(_ m: [UInt8], _ k: SymmetricKey, _ n: Nonce) throws -> (text: [UInt8], h: [UInt8], mask: [UInt8]) {
            guard [16, 24, 32].contains(k.key.count) else { throw CryptoKitError.incorrectKeySize }
            let h = ecb(k.key, [UInt8](repeating: 0, count: 16)), j = n.bytes.count == 12 ? n.bytes + [0, 0, 0, 1] : ghash(h, [n.bytes, lengths(0, n.bytes.count)])
            var c = UInt32(truncatingIfNeeded: word(j[12..<16])), blocks = j; blocks.reserveCapacity(m.count + 32)
            for _ in 0..<((m.count + 15) / 16) { c &+= 1; blocks += j[0..<12]; for s in [24, 16, 8, 0] { blocks.append(UInt8(truncatingIfNeeded: c >> UInt32(s))) } }
            var s = ecb(k.key, blocks); let mask = Array(s[0..<16]); for i in 0..<m.count { s[i] = s[i + 16] ^ m[i] }; return (Array(s[0..<m.count]), h, mask)
        }
        private static func tag(_ c: [UInt8], _ ad: [UInt8], _ h: [UInt8], _ mask: [UInt8]) -> [UInt8] { zip(ghash(h, [ad, c, lengths(ad.count, c.count)]), mask).map { $0 ^ $1 } }
        private static func seal(_ m: [UInt8], _ k: SymmetricKey, _ n: Nonce?, _ ad: [UInt8]) throws -> SealedBox { let n = n ?? Nonce(), r = try run(m, k, n); return try SealedBox(nonce: n, ciphertext: r.text, tag: tag(r.text, ad, r.h, r.mask)) }
        private static func open(_ b: SealedBox, _ k: SymmetricKey, _ ad: [UInt8]) throws -> Data {
            let c = [UInt8](b.ciphertext), r = try run(c, k, b.nonce); guard zip(tag(c, ad, r.h, r.mask), b.tag).reduce(UInt8(0), { $0 | ($1.0 ^ $1.1) }) == 0 else { throw CryptoKitError.authenticationFailure }; return Data(r.text)
        }
        public static func seal<P>(_ message: P, using key: SymmetricKey, nonce: Nonce? = nil) throws -> SealedBox where P: DataProtocol { try seal([UInt8](message), key, nonce, []) }
        public static func seal<P, A>(_ message: P, using key: SymmetricKey, nonce: Nonce? = nil, authenticating ad: A) throws -> SealedBox where P: DataProtocol, A: DataProtocol { try seal([UInt8](message), key, nonce, [UInt8](ad)) }
        public static func open(_ box: SealedBox, using key: SymmetricKey) throws -> Data { try open(box, key, []) }
        public static func open<A>(_ box: SealedBox, using key: SymmetricKey, authenticating ad: A) throws -> Data where A: DataProtocol { try open(box, key, [UInt8](ad)) }
    }
}
