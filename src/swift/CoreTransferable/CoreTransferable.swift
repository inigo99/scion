// CoreTransferable (macOS 13): how a type goes to the clipboard, a drag or another app: as data of a type, as a file, as what another
// type does. A representation is, in the end, a list of `_TransferEntry`: SwiftUI's drags, drops, clipboard and share sheet walk it.
import Combine
import Foundation
import UniformTypeIdentifiers
import _Concurrency

/// one way out, one way in, or both
public struct _TransferEntry: Sendable {
    public enum Load: Sendable { case data(Data), file(URL) }
    public var type: UTType
    public var export: (@Sendable (Any) async throws -> Load)?, load: (@Sendable (Load) async throws -> Any)?
    public var name: (@Sendable (Any) -> String?)?, allowed: (@Sendable (Any) -> Bool)?
}

public protocol Transferable {
    associatedtype Representation: TransferRepresentation
    @TransferRepresentationBuilder<Self> static var transferRepresentation: Representation { get }
}
public protocol TransferRepresentation<Item>: Sendable {
    associatedtype Item: Transferable
    associatedtype Body: TransferRepresentation
    var body: Body { get }
    var _entries: [_TransferEntry] { get }
}
extension TransferRepresentation { public var _entries: [_TransferEntry] { body._entries } }
extension TransferRepresentation where Body == Never { public var body: Never { fatalError("this representation has no body") } }
extension Never: Transferable, TransferRepresentation {
    public typealias Item = Never
    public typealias Body = Never
    public static var transferRepresentation: Never { fatalError() }
    public var _entries: [_TransferEntry] { fatalError() }
}
extension Transferable {
    public static var _entries: [_TransferEntry] { Representation.self == Never.self ? [] : transferRepresentation._entries }
    /// the types in which this value can go out
    public var _exports: [_TransferEntry] { Self._entries.filter { $0.export != nil && $0.allowed?(self) != false } }
    public func _data(_ e: _TransferEntry) async throws -> Data {
        guard let out = e.export else { throw CocoaError(.featureUnsupported) }
        switch try await out(self) { case .data(let d): return d; case .file(let u): return try Data(contentsOf: u) }
    }
    public static func _make(_ load: _TransferEntry.Load, _ e: _TransferEntry) async throws -> Self? { try await e.load?(load) as? Self }
}

@resultBuilder public struct TransferRepresentationBuilder<Item: Transferable> {
    public static func buildExpression<Encoder, Decoder>(_ content: CodableRepresentation<Item, Encoder, Decoder>) -> CodableRepresentation<Item, Encoder, Decoder> where Item: Decodable, Item: Encodable, Encoder: TopLevelEncoder, Decoder: TopLevelDecoder, Encoder.Output == Data, Decoder.Input == Data { content }
    @_alwaysEmitIntoClient public static func buildExpression<Content: TransferRepresentation>(_ content: Content) -> Content where Content.Item == Item { content }
    @_alwaysEmitIntoClient public static func buildBlock<Content: TransferRepresentation>(_ content: Content) -> Content where Content.Item == Item { content }
    @_alwaysEmitIntoClient public static func buildBlock<C1: TransferRepresentation, C2: TransferRepresentation>(_ a: C1, _ b: C2) -> TupleTransferRepresentation<Item, (C1, C2)> where C1.Item == Item, C2.Item == Item { .init((a, b)) }
    @_alwaysEmitIntoClient public static func buildBlock<C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation>(_ a: C1, _ b: C2, _ c: C3) -> TupleTransferRepresentation<Item, (C1, C2, C3)> where C1.Item == Item, C2.Item == Item, C3.Item == Item { .init((a, b, c)) }
    @_alwaysEmitIntoClient public static func buildBlock<C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation>(_ a: C1, _ b: C2, _ c: C3, _ d: C4) -> TupleTransferRepresentation<Item, (C1, C2, C3, C4)> where C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item { .init((a, b, c, d)) }
}
public struct TupleTransferRepresentation<Item: Transferable, Value>: TransferRepresentation, @unchecked Sendable {
    public typealias Body = Never
    let value: Value
    public init(_ value: Value) { self.value = value }
    public var _entries: [_TransferEntry] { Mirror(reflecting: value).children.flatMap { ($0.value as? any TransferRepresentation)?._entries ?? [] } }
}

public struct DataRepresentation<Item: Transferable>: TransferRepresentation {
    public typealias Body = Never
    public let _entries: [_TransferEntry]
    static func out(_ t: UTType, _ f: @escaping @Sendable (Item) async throws -> Data) -> _TransferEntry { .init(type: t, export: { .data(try await f($0 as! Item)) }) }
    static func `in`(_ t: UTType, _ f: @escaping @Sendable (Data) async throws -> Item) -> _TransferEntry { .init(type: t, load: { switch $0 { case .data(let d): return try await f(d); case .file(let u): return try await f(Data(contentsOf: u)) } }) }
    public init(contentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data, importing: @escaping @Sendable (Data) async throws -> Item) {
        var e = Self.out(contentType, exporting); e.load = Self.in(contentType, importing).load; _entries = [e]
    }
    public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) { _entries = [Self.out(exportedContentType, exporting)] }
    public init(importedContentType: UTType, importing: @escaping @Sendable (Data) async throws -> Item) { _entries = [Self.in(importedContentType, importing)] }
}

public struct SentTransferredFile: Sendable {
    public let file: URL, allowAccessingOriginalFile: Bool
    public init(_ file: URL, allowAccessingOriginalFile: Bool = false) { self.file = file; self.allowAccessingOriginalFile = allowAccessingOriginalFile }
}
public struct ReceivedTransferredFile: Sendable {
    public let file: URL, isOriginalFile: Bool
}
public struct FileRepresentation<Item: Transferable>: TransferRepresentation {
    public typealias Body = Never
    public let _entries: [_TransferEntry]
    static func out(_ t: UTType, _ f: @escaping @Sendable (Item) async throws -> SentTransferredFile) -> _TransferEntry { .init(type: t, export: { .file(try await f($0 as! Item).file) }) }
    static func `in`(_ t: UTType, _ original: Bool, _ f: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) -> _TransferEntry {
        .init(type: t, load: { l in
            switch l {
            case .file(let u): return try await f(.init(file: u, isOriginalFile: original))
            case .data(let d):
                let u = URL.temporaryDirectory.appending(path: UUID().uuidString + (t.preferredFilenameExtension.map { "." + $0 } ?? "")); try d.write(to: u); defer { try? FileManager.default.removeItem(at: u) }
                return try await f(.init(file: u, isOriginalFile: false))
            }
        })
    }
    public init(contentType: UTType, shouldAttemptToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile, importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) {
        var e = Self.out(contentType, exporting); e.load = Self.in(contentType, shouldAttemptToOpenInPlace, importing).load; _entries = [e]
    }
    public init(exportedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile) { _entries = [Self.out(exportedContentType, exporting)] }
    public init(importedContentType: UTType, shouldAttemptToOpenInPlace: Bool = false, importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) { _entries = [Self.in(importedContentType, shouldAttemptToOpenInPlace, importing)] }
}

public struct CodableRepresentation<Item, Encoder, Decoder>: TransferRepresentation, @unchecked Sendable where Item: Transferable, Item: Decodable, Item: Encodable, Encoder: TopLevelEncoder, Decoder: TopLevelDecoder, Encoder.Output == Data, Decoder.Input == Data {
    public typealias Body = Never
    public let _entries: [_TransferEntry]
    public init(for itemType: Item.Type = Item.self, contentType: UTType, encoder: Encoder, decoder: Decoder) {
        nonisolated(unsafe) let encoder = encoder, decoder = decoder
        _entries = [.init(type: contentType, export: { .data(try encoder.encode($0 as! Item)) }, load: { switch $0 { case .data(let d): return try decoder.decode(Item.self, from: d); case .file(let u): return try decoder.decode(Item.self, from: Data(contentsOf: u)) } })]
    }
    public init(for itemType: Item.Type = Item.self, contentType: UTType) where Encoder == JSONEncoder, Decoder == JSONDecoder { self.init(for: itemType, contentType: contentType, encoder: JSONEncoder(), decoder: JSONDecoder()) }
}

public struct ProxyRepresentation<Item: Transferable, ProxyRepresentation: Transferable>: TransferRepresentation {
    public typealias Body = Never
    let out: (@Sendable (Item) async throws -> ProxyRepresentation)?, into: (@Sendable (ProxyRepresentation) async throws -> Item)?
    public var _entries: [_TransferEntry] {
        ProxyRepresentation._entries.compactMap { p in
            var e = _TransferEntry(type: p.type)
            if let out, let next = p.export { e.export = { try await next(try await out($0 as! Item)) } }
            if let into, let next = p.load { e.load = { try await into(try await next($0) as! ProxyRepresentation) } }
            return e.export == nil && e.load == nil ? nil : e
        }
    }
    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation, importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) { out = exporting; into = importing }
    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation) { out = exporting; into = nil }
    public init(importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) { out = nil; into = importing }
}

struct _Changed<Base: TransferRepresentation>: TransferRepresentation {
    typealias Item = Base.Item
    typealias Body = Never
    let base: Base, change: @Sendable (inout _TransferEntry) -> Void
    var _entries: [_TransferEntry] { base._entries.map { var e = $0; change(&e); return e } }
}
extension TransferRepresentation {
    public func suggestedFileName(_ fileName: String) -> some TransferRepresentation<Item> { _Changed(base: self) { $0.name = { _ in fileName } } }
    public func suggestedFileName(_ fileName: @escaping @Sendable (Item) -> String?) -> some TransferRepresentation<Item> { _Changed(base: self) { $0.name = { fileName($0 as! Item) } } }
    public func exportingCondition(_ condition: @escaping @Sendable (Item) -> Bool) -> some TransferRepresentation<Item> { _Changed(base: self) { $0.allowed = { condition($0 as! Item) } } }
}

// MARK: - the system's own types

extension String: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .utf8PlainText) { Data($0.utf8) } importing: { String(decoding: $0, as: UTF8.self) }
    }
}
extension AttributedString: Transferable {
    public static var transferRepresentation: some TransferRepresentation { ProxyRepresentation(exporting: { String($0.characters) }, importing: { AttributedString($0) }) }
}
extension Data: Transferable {
    public static var transferRepresentation: some TransferRepresentation { DataRepresentation(contentType: .data) { $0 } importing: { $0 } }
}
extension URL: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .fileURL) { $0.dataRepresentation } importing: { try URL._from($0) }.exportingCondition { $0.isFileURL }
        DataRepresentation(contentType: .url) { $0.dataRepresentation } importing: { try URL._from($0) }
    }
    static func _from(_ d: Data) throws -> URL { guard let u = URL(dataRepresentation: d, relativeTo: nil) else { throw CocoaError(.coderReadCorrupt) }; return u }
}

// MARK: - to and from NSItemProvider

extension NSItemProvider {
    /// the value in each form in which it goes out, made when it is asked for
    public func register<T>(_ transferable: @autoclosure @escaping @Sendable () -> T) where T: Transferable {
        for e in T._entries where e.export != nil {
            registerDataRepresentation(forTypeIdentifier: e.type.identifier, visibility: .all) { done in
                nonisolated(unsafe) let done = done
                Task { do { done(try await transferable()._data(e), nil) } catch { done(nil, error as NSError) } }
                return nil
            }
        }
    }
    @discardableResult public func loadTransferable<T>(type transferableType: T.Type, completionHandler: @escaping @Sendable (Result<T, any Error>) -> Void) -> Progress where T: Transferable {
        nonisolated(unsafe) let me = self
        Task { do { completionHandler(.success(try await me._load(T.self))) } catch { completionHandler(.failure(error)) } }
        return Progress(totalUnitCount: 1)
    }
    public func _load<T: Transferable>(_ type: T.Type) async throws -> T {
        for e in T._entries where e.load != nil && hasItemConforming(toTypeIdentifier: e.type.identifier) {
            let d: Data? = await withCheckedContinuation { c in _ = loadDataRepresentation(forTypeIdentifier: e.type.identifier) { d, _ in c.resume(returning: d) } }
            if let d, let x = try await T._make(.data(d), e) { return x }
        }
        throw CocoaError(.featureUnsupported)
    }
}
