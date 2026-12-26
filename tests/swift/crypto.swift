// CryptoKit against the RFCs' own examples, and Network: a TCP echo through NWListener and NWConnection
import CryptoKit
import Dispatch
import Foundation
import Network

func h(_ s: String) -> [UInt8] { var o: [UInt8] = [], i = s.startIndex; while i < s.endIndex { let j = s.index(i, offsetBy: 2); o.append(UInt8(s[i..<j], radix: 16)!); i = j }; return o }
func x<S: Sequence>(_ s: S) -> String where S.Element == UInt8 { s.map { String(format: "%02x", $0) }.joined() }
print("sha512", x(SHA512.hash(data: Data("abc".utf8))).prefix(16))
print("hmac", x(HMAC<SHA256>.authenticationCode(for: Data("Hi There".utf8), using: SymmetricKey(data: [UInt8](repeating: 11, count: 20)))).prefix(16))
let k = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: [UInt8](repeating: 11, count: 22)), salt: h("000102030405060708090a0b0c"), info: h("f0f1f2f3f4f5f6f7f8f9"), outputByteCount: 42)
print("hkdf", k.withUnsafeBytes { x($0) })
let s = try Curve25519.Signing.PrivateKey(rawRepresentation: h("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")), sig = try s.signature(for: Data())
print("ed25519", x(s.publicKey.rawRepresentation).prefix(16), x(sig).prefix(16), s.publicKey.isValidSignature(sig, for: Data()), s.publicKey.isValidSignature(sig, for: Data([1])))
let a = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: h("77076d0a7318a57d3c16c17251b26645df4c2f92ebc0992ac177fba51db92c2a"))
print("x25519", try a.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: h("de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f"))).withUnsafeBytes { x($0) }.prefix(16))
let ck = SymmetricKey(data: [UInt8](0x80...0x9f)), ad = h("50515253c0c1c2c3c4c5c6c7")
let text = "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it."
let box = try ChaChaPoly.seal(Data(text.utf8), using: ck, nonce: .init(data: h("070000004041424344454647")), authenticating: ad)
print("chachapoly", x(box.tag), String(decoding: try ChaChaPoly.open(box, using: ck, authenticating: ad), as: UTF8.self) == text)
do { _ = try ChaChaPoly.open(box, using: ck) } catch { print("tampered:", error) }

let q = DispatchQueue(label: "net"), done = DispatchSemaphore(value: 0), up = DispatchSemaphore(value: 0)
let p = NWParameters.tcp; p.acceptLocalOnly = true
let l = try NWListener(using: p); nonisolated(unsafe) var peer: NWConnection?
l.newConnectionHandler = { c in peer = c; c.start(queue: q); c.receive(minimumIncompleteLength: 5, maximumLength: 100) { d, _, _, _ in c.send(content: Data("echo ".utf8) + (d ?? Data()), completion: .idempotent) } }
l.stateUpdateHandler = { if $0 == .ready { up.signal() } }
l.start(queue: q); up.wait()
let c = NWConnection(host: "127.0.0.1", port: l.port!, using: .tcp)
c.stateUpdateHandler = { s in
    if s == .ready { c.send(content: Data("hello".utf8), completion: .contentProcessed { print("sent", $0 == nil) }) }
    if s == .cancelled { done.signal() }
}
c.receive(minimumIncompleteLength: 10, maximumLength: 100) { d, _, _, e in print("got", String(decoding: d ?? Data(), as: UTF8.self), e.debugDescription); c.cancel() }
c.start(queue: q); print("done", done.wait(timeout: .now() + 10) == .success); l.cancel(); _ = peer
