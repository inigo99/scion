// Keys, message authentication, ChaCha20-Poly1305 and Curve25519, over Monocypher (src/build_libs.sh builds it).
// ponytail: no AES.GCM and no P256/P384/P521; a program that uses them stops saying which one it needs.
import Darwin
import Foundation

@_silgen_name("crypto_ed25519_key_pair") private func ed25519_key_pair(_ secret: UnsafeMutablePointer<UInt8>, _ pub: UnsafeMutablePointer<UInt8>, _ seed: UnsafeMutablePointer<UInt8>)
@_silgen_name("crypto_ed25519_sign") private func ed25519_sign(_ sig: UnsafeMutablePointer<UInt8>, _ secret: UnsafePointer<UInt8>, _ m: UnsafePointer<UInt8>, _ n: Int)
@_silgen_name("crypto_ed25519_check") private func ed25519_check(_ sig: UnsafePointer<UInt8>, _ pub: UnsafePointer<UInt8>, _ m: UnsafePointer<UInt8>, _ n: Int) -> Int32
@_silgen_name("crypto_x25519_public_key") private func x25519_public_key(_ pub: UnsafeMutablePointer<UInt8>, _ secret: UnsafePointer<UInt8>)
@_silgen_name("crypto_x25519") private func x25519(_ shared: UnsafeMutablePointer<UInt8>, _ secret: UnsafePointer<UInt8>, _ pub: UnsafePointer<UInt8>)
@_silgen_name("crypto_sha512") private func sha512(_ out: UnsafeMutablePointer<UInt8>, _ m: UnsafePointer<UInt8>, _ n: Int)
@_silgen_name("crypto_aead_init_ietf") private func aead_init_ietf(_ ctx: UnsafeMutableRawPointer, _ key: UnsafePointer<UInt8>, _ nonce: UnsafePointer<UInt8>)
@_silgen_name("crypto_aead_write") private func aead_write(_ ctx: UnsafeMutableRawPointer, _ out: UnsafeMutablePointer<UInt8>, _ mac: UnsafeMutablePointer<UInt8>, _ ad: UnsafePointer<UInt8>, _ adn: Int, _ m: UnsafePointer<UInt8>, _ n: Int)
@_silgen_name("crypto_aead_read") private func aead_read(_ ctx: UnsafeMutableRawPointer, _ out: UnsafeMutablePointer<UInt8>, _ mac: UnsafePointer<UInt8>, _ ad: UnsafePointer<UInt8>, _ adn: Int, _ c: UnsafePointer<UInt8>, _ n: Int) -> Int32
@_silgen_name("crypto_wipe") private func wipe(_ p: UnsafeMutableRawPointer, _ n: Int)

public enum CryptoKitError: Error, Equatable {
    case incorrectKeySize, incorrectParameterSize, authenticationFailure, underlyingCoreCryptoError(error: Int32), wrapFailure, unwrapFailure, invalidParameter
}

func random(_ n: Int) -> [UInt8] { var b = [UInt8](repeating: 0, count: n); arc4random_buf(&b, n); return b }
func bytes<D: DataProtocol>(_ d: D) -> [UInt8] { [UInt8](d) }
func raw<B: ContiguousBytes>(_ b: B) -> [UInt8] { b.withUnsafeBytes { [UInt8]($0) } }
func same(_ a: [UInt8], _ b: [UInt8]) -> Bool { a.count == b.count && zip(a, b).reduce(0 as UInt8) { $0 | ($1.0 ^ $1.1) } == 0 }   // (constant time)

// MARK: SHA-512

public struct SHA512Digest: Digest {
    let bytes: [UInt8]
    public static var byteCount: Int { 64 }
    public func makeIterator() -> IndexingIterator<[UInt8]> { bytes.makeIterator() }
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
}
public struct SHA512: HashFunction {   // ponytail: keeps the message until finalize
    public typealias Digest = SHA512Digest
    public static var blockByteCount: Int { 128 }
    public static var byteCount: Int { 64 }
    var message: [UInt8] = []
    public init() {}
    public mutating func update(bufferPointer: UnsafeRawBufferPointer) { message.append(contentsOf: bufferPointer) }
    public func finalize() -> SHA512Digest { var h = [UInt8](repeating: 0, count: 64); sha512(&h, message, message.count); return SHA512Digest(bytes: h) }
}

// MARK: symmetric keys, HMAC, HKDF

public struct SymmetricKeySize: Sendable {
    public let bitCount: Int
    public init(bitCount: Int) { self.bitCount = bitCount }
    public static var bits128: SymmetricKeySize { .init(bitCount: 128) }
    public static var bits192: SymmetricKeySize { .init(bitCount: 192) }
    public static var bits256: SymmetricKeySize { .init(bitCount: 256) }
}
public struct SymmetricKey: ContiguousBytes, Equatable, Sendable {
    let key: [UInt8]
    public var bitCount: Int { key.count * 8 }
    public init<D>(data: D) where D: ContiguousBytes { key = raw(data) }
    public init(size: SymmetricKeySize) { key = random(size.bitCount / 8) }
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try key.withUnsafeBytes(body) }
    public static func == (a: SymmetricKey, b: SymmetricKey) -> Bool { same(a.key, b.key) }
}
public protocol MessageAuthenticationCode: Hashable, ContiguousBytes, CustomStringConvertible, Sequence where Element == UInt8 {
    var byteCount: Int { get }
}
public struct HashedAuthenticationCode<H: HashFunction>: MessageAuthenticationCode {
    let bytes: [UInt8]
    public var byteCount: Int { bytes.count }
    public var description: String { "HMAC with \(H.self): " + bytes.map { String(format: "%02x", $0) }.joined() }
    public func makeIterator() -> Array<UInt8>.Iterator { bytes.makeIterator() }
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
    public static func == (a: Self, b: Self) -> Bool { same(a.bytes, b.bytes) }
}
public struct HMAC<H: HashFunction> {
    public typealias Key = SymmetricKey
    public typealias MAC = HashedAuthenticationCode<H>
    var inner = H(), outer: [UInt8]
    public init(key: SymmetricKey) {
        var k = key.key
        if k.count > H.blockByteCount { k = [UInt8](H.hash(data: k)) }
        k += [UInt8](repeating: 0, count: H.blockByteCount - k.count)
        inner.update(data: k.map { $0 ^ 0x36 }); outer = k.map { $0 ^ 0x5c }
    }
    public mutating func update<D>(data: D) where D: DataProtocol { inner.update(data: data) }
    public func finalize() -> MAC { var o = H(); o.update(data: outer); o.update(data: [UInt8](inner.finalize())); return MAC(bytes: [UInt8](o.finalize())) }
    public static func authenticationCode<D>(for data: D, using key: SymmetricKey) -> MAC where D: DataProtocol { var h = HMAC(key: key); h.update(data: data); return h.finalize() }
    public static func isValidAuthenticationCode<D>(_ mac: MAC, authenticating data: D, using key: SymmetricKey) -> Bool where D: DataProtocol { mac == authenticationCode(for: data, using: key) }
    public static func isValidAuthenticationCode<C, D>(_ mac: C, authenticating data: D, using key: SymmetricKey) -> Bool where C: ContiguousBytes, D: DataProtocol { same(raw(mac), authenticationCode(for: data, using: key).bytes) }
}
public struct HKDF<H: HashFunction> {
    public static func extract<S>(inputKeyMaterial: SymmetricKey, salt: S?) -> HashedAuthenticationCode<H> where S: DataProtocol {
        HMAC<H>.authenticationCode(for: inputKeyMaterial.key, using: SymmetricKey(data: salt.map { bytes($0) } ?? []))
    }
    public static func expand<P, I>(pseudoRandomKey: P, info: I?, outputByteCount n: Int) -> SymmetricKey where P: ContiguousBytes, I: DataProtocol {
        let prk = SymmetricKey(data: pseudoRandomKey), tail = info.map { bytes($0) } ?? []; var out: [UInt8] = [], t: [UInt8] = [], i: UInt8 = 1
        while out.count < n { t = HMAC<H>.authenticationCode(for: t + tail + [i], using: prk).bytes; out += t; i += 1 }   // (more than 255 blocks traps, as RFC 5869 forbids them)
        return SymmetricKey(data: [UInt8](out.prefix(n)))
    }
    public static func deriveKey<S, I>(inputKeyMaterial: SymmetricKey, salt: S, info: I, outputByteCount: Int) -> SymmetricKey where S: DataProtocol, I: DataProtocol { expand(pseudoRandomKey: extract(inputKeyMaterial: inputKeyMaterial, salt: salt), info: info, outputByteCount: outputByteCount) }
    public static func deriveKey<I>(inputKeyMaterial: SymmetricKey, info: I, outputByteCount: Int) -> SymmetricKey where I: DataProtocol { deriveKey(inputKeyMaterial: inputKeyMaterial, salt: [UInt8](), info: info, outputByteCount: outputByteCount) }
    public static func deriveKey<S>(inputKeyMaterial: SymmetricKey, salt: S, outputByteCount: Int) -> SymmetricKey where S: DataProtocol { deriveKey(inputKeyMaterial: inputKeyMaterial, salt: salt, info: [UInt8](), outputByteCount: outputByteCount) }
    public static func deriveKey(inputKeyMaterial: SymmetricKey, outputByteCount: Int) -> SymmetricKey { deriveKey(inputKeyMaterial: inputKeyMaterial, info: [UInt8](), outputByteCount: outputByteCount) }
}

// MARK: ChaCha20-Poly1305 (RFC 8439)

public enum ChaChaPoly {
    public struct Nonce: ContiguousBytes, Sequence, Sendable {
        let bytes: [UInt8]
        public init() { bytes = random(12) }
        public init<D>(data: D) throws where D: DataProtocol { bytes = [UInt8](data); if bytes.count != 12 { throw CryptoKitError.incorrectParameterSize } }
        public func makeIterator() -> Array<UInt8>.Iterator { bytes.makeIterator() }
        public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
    }
    public struct SealedBox {
        public let combined: Data
        public var nonce: Nonce { try! Nonce(data: combined.prefix(12)) }
        public var ciphertext: Data { Data(combined.dropFirst(12).dropLast(16)) }
        public var tag: Data { Data(combined.suffix(16)) }
        public init<D>(combined: D) throws where D: DataProtocol { if combined.count < 28 { throw CryptoKitError.incorrectParameterSize }; self.combined = Data(CryptoKit.bytes(combined)) }
        public init<C, T>(nonce: Nonce, ciphertext: C, tag: T) throws where C: DataProtocol, T: DataProtocol { if tag.count != 16 { throw CryptoKitError.incorrectParameterSize }; combined = Data(nonce.bytes + CryptoKit.bytes(ciphertext) + CryptoKit.bytes(tag)) }
    }
    private static func seal(_ m: [UInt8], _ k: SymmetricKey, _ n: Nonce?, _ ad: [UInt8]) throws -> SealedBox {
        if k.key.count != 32 { throw CryptoKitError.incorrectKeySize }
        let n = n ?? Nonce(); var ctx = [UInt64](repeating: 0, count: 16), c = [UInt8](repeating: 0, count: m.count + 1), mac = [UInt8](repeating: 0, count: 16)
        aead_init_ietf(&ctx, k.key, n.bytes); aead_write(&ctx, &c, &mac, ad, ad.count, m, m.count); wipe(&ctx, 128)
        return try SealedBox(nonce: n, ciphertext: c.dropLast(), tag: mac)
    }
    private static func open(_ b: SealedBox, _ k: SymmetricKey, _ ad: [UInt8]) throws -> Data {
        if k.key.count != 32 { throw CryptoKitError.incorrectKeySize }
        let c = [UInt8](b.ciphertext); var ctx = [UInt64](repeating: 0, count: 16), m = [UInt8](repeating: 0, count: c.count + 1)
        aead_init_ietf(&ctx, k.key, b.nonce.bytes); let r = aead_read(&ctx, &m, [UInt8](b.tag), ad, ad.count, c, c.count); wipe(&ctx, 128)
        if r != 0 { throw CryptoKitError.authenticationFailure }
        return Data(m.dropLast())
    }
    public static func seal<P>(_ message: P, using key: SymmetricKey, nonce: Nonce? = nil) throws -> SealedBox where P: DataProtocol { try seal(bytes(message), key, nonce, []) }
    public static func seal<P, A>(_ message: P, using key: SymmetricKey, nonce: Nonce? = nil, authenticating ad: A) throws -> SealedBox where P: DataProtocol, A: DataProtocol { try seal(bytes(message), key, nonce, bytes(ad)) }
    public static func open(_ box: SealedBox, using key: SymmetricKey) throws -> Data { try open(box, key, []) }
    public static func open<A>(_ box: SealedBox, using key: SymmetricKey, authenticating ad: A) throws -> Data where A: DataProtocol { try open(box, key, bytes(ad)) }
}

// MARK: Curve25519

public struct SharedSecret: ContiguousBytes, Equatable, Sendable {
    let secret: [UInt8]
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try secret.withUnsafeBytes(body) }
    public static func == (a: SharedSecret, b: SharedSecret) -> Bool { same(a.secret, b.secret) }
    public func hkdfDerivedSymmetricKey<H, S, I>(using: H.Type, salt: S, sharedInfo: I, outputByteCount: Int) -> SymmetricKey where H: HashFunction, S: DataProtocol, I: DataProtocol { HKDF<H>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: salt, info: sharedInfo, outputByteCount: outputByteCount) }
}
public enum Curve25519 {
    public enum Signing {
        public struct PublicKey: Sendable {
            let key: [UInt8]
            public var rawRepresentation: Data { Data(key) }
            public init<D>(rawRepresentation: D) throws where D: ContiguousBytes { key = raw(rawRepresentation); if key.count != 32 { throw CryptoKitError.incorrectKeySize } }
            public func isValidSignature<S, D>(_ signature: S, for data: D) -> Bool where S: DataProtocol, D: DataProtocol { let s = bytes(signature), m = bytes(data); return s.count == 64 && ed25519_check(s, key, m, m.count) == 0 }
        }
        public struct PrivateKey: Sendable {
            let seed: [UInt8], secret: [UInt8]
            public let publicKey: PublicKey
            public var rawRepresentation: Data { Data(seed) }
            public init() { try! self.init(rawRepresentation: random(32)) }
            public init<D>(rawRepresentation: D) throws where D: ContiguousBytes {
                seed = raw(rawRepresentation); if seed.count != 32 { throw CryptoKitError.incorrectKeySize }
                var s = seed, k = [UInt8](repeating: 0, count: 64), p = [UInt8](repeating: 0, count: 32); ed25519_key_pair(&k, &p, &s)
                secret = k; publicKey = try PublicKey(rawRepresentation: p)
            }
            public func signature<D>(for data: D) throws -> Data where D: DataProtocol { let m = bytes(data); var s = [UInt8](repeating: 0, count: 64); ed25519_sign(&s, secret, m, m.count); return Data(s) }
        }
    }
    public enum KeyAgreement {
        public struct PublicKey: Sendable {
            let key: [UInt8]
            public var rawRepresentation: Data { Data(key) }
            public init<D>(rawRepresentation: D) throws where D: ContiguousBytes { key = raw(rawRepresentation); if key.count != 32 { throw CryptoKitError.incorrectKeySize } }
        }
        public struct PrivateKey: Sendable {
            let secret: [UInt8]
            public let publicKey: PublicKey
            public var rawRepresentation: Data { Data(secret) }
            public init() { try! self.init(rawRepresentation: random(32)) }
            public init<D>(rawRepresentation: D) throws where D: ContiguousBytes {
                secret = raw(rawRepresentation); if secret.count != 32 { throw CryptoKitError.incorrectKeySize }
                var p = [UInt8](repeating: 0, count: 32); x25519_public_key(&p, secret); publicKey = try PublicKey(rawRepresentation: p)
            }
            public func sharedSecretFromKeyAgreement(with other: PublicKey) throws -> SharedSecret {
                var s = [UInt8](repeating: 0, count: 32); x25519(&s, secret, other.key)
                if same(s, [UInt8](repeating: 0, count: 32)) { throw CryptoKitError.invalidParameter }   // (a low-order point: RFC 7748 6.1)
                return SharedSecret(secret: s)
            }
        }
    }
}
