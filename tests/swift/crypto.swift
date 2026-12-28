// CryptoKit against the RFCs' own examples, and Network: a TCP echo through NWListener and NWConnection
import CryptoKit
import Dispatch
import Foundation
import Network

func h(_ s: String) -> [UInt8] { var o: [UInt8] = [], i = s.startIndex; while i < s.endIndex { let j = s.index(i, offsetBy: 2); o.append(UInt8(s[i..<j], radix: 16)!); i = j }; return o }
func x<S: Sequence>(_ s: S) -> String where S.Element == UInt8 { s.map { String(format: "%02x", $0) }.joined() }
nonisolated(unsafe) var bad = 0
func check(_ name: String, _ got: String, _ want: String) { if !got.hasPrefix(want) { print("FAIL \(name): \(got), expected \(want)"); bad += 1 } }

check("SHA-512", x(SHA512.hash(data: Data("abc".utf8))), "ddaf35a193617aba")   // FIPS 180-4
check("HMAC", x(HMAC<SHA256>.authenticationCode(for: Data("Hi There".utf8), using: SymmetricKey(data: [UInt8](repeating: 11, count: 20)))), "b0344c61d8db3853")   // RFC 4231
let k = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: [UInt8](repeating: 11, count: 22)), salt: h("000102030405060708090a0b0c"), info: h("f0f1f2f3f4f5f6f7f8f9"), outputByteCount: 42)
check("HKDF", k.withUnsafeBytes { x($0) }, "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865")   // RFC 5869
let s = try Curve25519.Signing.PrivateKey(rawRepresentation: h("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")), sig = try s.signature(for: Data())
check("Ed25519 key", x(s.publicKey.rawRepresentation), "d75a980182b10ab7"); check("Ed25519 signature", x(sig), "e5564300c360ac72")   // RFC 8032
check("Ed25519 check", "\(s.publicKey.isValidSignature(sig, for: Data())) \(s.publicKey.isValidSignature(sig, for: Data([1])))", "true false")
let a = Curve25519.KeyAgreement.PrivateKey(), b = Curve25519.KeyAgreement.PrivateKey()
check("X25519", "\(try a.sharedSecretFromKeyAgreement(with: b.publicKey) == b.sharedSecretFromKeyAgreement(with: a.publicKey))", "true")
let ck = SymmetricKey(data: [UInt8](0x80...0x9f)), ad = h("50515253c0c1c2c3c4c5c6c7")
let text = "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it."
let box = try ChaChaPoly.seal(Data(text.utf8), using: ck, nonce: .init(data: h("070000004041424344454647")), authenticating: ad)
check("ChaChaPoly", x(box.tag), "1ae10b594f09e26a7e902ecbd0600691"); check("ChaChaPoly open", String(decoding: try ChaChaPoly.open(box, using: ck, authenticating: ad), as: UTF8.self), text)   // RFC 8439
do { _ = try ChaChaPoly.open(box, using: ck); check("a box that was changed", "opened", "refused") } catch { check("a box that was changed", "\(error)", "authenticationFailure") }

check("MD5", x(Insecure.MD5.hash(data: Data("abc".utf8))), "900150983cd24fb0d6963f7d28e17f72"); check("SHA-1", x(Insecure.SHA1.hash(data: Data("abc".utf8))), "a9993e364706816a"); check("SHA-384", x(SHA384.hash(data: Data("abc".utf8))), "cb00753f45a35e8b")
let gk = SymmetricKey(data: h("feffe9928665731c6d6a8f9467308308")), gt = h("d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39"), ga = h("feedfacedeadbeeffeedfacedeadbeefabaddad2")
let gb = try AES.GCM.seal(gt, using: gk, nonce: .init(data: h("cafebabefacedbaddecaf888")), authenticating: ga)
check("AES.GCM", x(gb.ciphertext) + x(gb.tag), "42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e0915bc94fbc3221a5db94fae95ae7121a47")   // the GCM specification, case 4
check("AES.GCM open", x(try AES.GCM.open(AES.GCM.SealedBox(combined: gb.combined!), using: gk, authenticating: ga)), x(gt)); do { _ = try AES.GCM.open(gb, using: gk); check("AES.GCM without its data", "opened", "refused") } catch {}

let q = DispatchQueue(label: "net"), done = DispatchSemaphore(value: 0), up = DispatchSemaphore(value: 0), p = NWParameters.tcp
p.acceptLocalOnly = true
let l = try NWListener(using: p); nonisolated(unsafe) var peer: NWConnection?, got = ""
l.newConnectionHandler = { c in peer = c; c.start(queue: q); c.receive(minimumIncompleteLength: 5, maximumLength: 100) { d, _, _, _ in c.send(content: Data("echo ".utf8) + (d ?? Data()), completion: .idempotent) } }
l.stateUpdateHandler = { if $0 == .ready { up.signal() } }
l.start(queue: q); up.wait()
let c = NWConnection(host: "127.0.0.1", port: l.port!, using: .tcp)
c.stateUpdateHandler = { s in if s == .ready { c.send(content: Data("hello".utf8), completion: .idempotent) } else if s == .cancelled { done.signal() } }
c.receive(minimumIncompleteLength: 10, maximumLength: 100) { d, _, _, e in got = String(decoding: d ?? Data(), as: UTF8.self); c.cancel() }
c.start(queue: q)
check("the connection ends", "\(done.wait(timeout: .now() + 10) == .success)", "true"); check("the echo", got, "echo hello"); l.cancel(); _ = peer
print(bad == 0 ? "CRYPTO AND NETWORK OK" : "CRYPTO AND NETWORK FAIL"); exit(Int32(bad))
