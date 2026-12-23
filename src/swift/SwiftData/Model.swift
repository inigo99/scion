// Model.swift: a model object's values. @Model makes each property read and write its backing data.
import Foundation
import Observation

public struct PersistentIdentifier: Hashable, Comparable, Codable, Identifiable, Sendable {
    public struct ID: Hashable, Comparable, Codable, Sendable {
        let entity: String, key: String
        public static func < (a: ID, b: ID) -> Bool { (a.entity, a.key) < (b.entity, b.key) }
    }
    public let id: ID
    public var entityName: String { id.entity }
    public var storeIdentifier: String? { nil }
    public static func < (a: PersistentIdentifier, b: PersistentIdentifier) -> Bool { a.id < b.id }
    public static func == (a: PersistentIdentifier, b: PersistentIdentifier) -> Bool { a.id == b.id }
    init(entity: String, key: String) { id = ID(entity: entity, key: key) }
    var text: String { id.entity + "/" + id.key }
    init?(text: String) {
        guard let i = text.lastIndex(of: "/") else { return nil }
        self.init(entity: String(text[..<i]), key: String(text[text.index(after: i)...]))
    }
}

public protocol BackingData<Model> {
    associatedtype Model: PersistentModel
    init(for modelType: Model.Type)
    var persistentModelID: PersistentIdentifier? { get set }
    func getValue<Value: Decodable>(forKey: KeyPath<Model, Value>) -> Value
    func getValue<Value: PersistentModel>(forKey: KeyPath<Model, Value>) -> Value
    func getValue<Value: PersistentModel>(forKey: KeyPath<Model, Value?>) -> Value?
    func getValue<Value: RelationshipCollection, OtherModel>(forKey: KeyPath<Model, Value>) -> Value where OtherModel == Value.PersistentElement
    mutating func setValue<Value: Encodable>(forKey: KeyPath<Model, Value>, to newValue: Value)
    mutating func setValue<Value: PersistentModel>(forKey: KeyPath<Model, Value>, to newValue: Value)
    mutating func setValue<Value: PersistentModel>(forKey: KeyPath<Model, Value?>, to newValue: Value?)
    mutating func setValue<Value: RelationshipCollection, OtherModel>(forKey: KeyPath<Model, Value>, to newValue: Value) where OtherModel == Value.PersistentElement
}

enum _Slot {
    case live(Any, encode: () throws -> Any?)   // as the app set it
    case stored(Any)                            // as the store has it (a property list value)
    case models([any PersistentModel])
    case refs([PersistentIdentifier])
}
/// ["j": JSON of a one-element array] for what a property list has no type for
private protocol _Nilable { var _isNil: Bool { get } }
extension Optional: _Nilable { fileprivate var _isNil: Bool { { if case .none = self { return true } else { return false } }() } }
private func encoded<V: Encodable>(_ v: V) throws -> Any? {
    if (v as? any _Nilable)?._isNil == true { return nil }
    let any: Any = v
    if any is String || any is Data || any is Date { return any }
    return ["j": try JSONEncoder().encode([v])]
}

/// one object's values, whatever its class
final class _Record {
    let entity: _Entity, id: PersistentIdentifier
    var values: [String: _Slot] = [:]
    var version = 0
    weak var context: ModelContext?
    weak var owner: (any PersistentModel)? { didSet { if !unlinked.isEmpty { link() } } }
    private var unlinked: Set<String> = []       // relationships set by the initializer, before the object was known
    init(_ e: _Entity, id: PersistentIdentifier? = nil) { entity = e; self.id = id ?? PersistentIdentifier(entity: e.name, key: UUID().uuidString) }

    func get<V: Decodable>(_ n: String, _: V.Type) -> V {
        switch values[n] {
        case .live(let v, _)?: if let v = v as? V { return v }
        case .stored(let s)?:
            var v = s as? V
            if v == nil, let j = (s as? [String: Any])?["j"] as? Data { v = try? JSONDecoder().decode([V].self, from: j).first }
            if let v { values[n] = .live(v, encode: { s }); return v }
        default: break
        }
        if let d = entity.byName[n]?.defaultValue as? V { return d }
        if let none = Optional<Any>.none as? V { return none }
        fatalError("SwiftData: \(entity.name).\(n) has no value")
    }
    func set<V: Encodable>(_ n: String, _ v: V) { values[n] = .live(v, encode: { try encoded(v) }); context?._touched(self) }

    func models(_ n: String) -> [any PersistentModel] {
        switch values[n] {
        case .models(let m)?: return m
        case .refs(let ids)?:
            let m = ids.compactMap { context?._model($0) }
            values[n] = .models(m)
            return m
        default: return []
        }
    }
    func setModels(_ n: String, _ new: [any PersistentModel]) {
        let old = models(n)
        values[n] = .models(new)
        context?._touched(self)
        guard owner != nil else { unlinked.insert(n); return }
        link(n, removed: old.filter { o in !new.contains { $0 === o } }, added: new.filter { a in !old.contains { $0 === a } })
    }
    private func link() { let names = unlinked; unlinked = []; for n in names { link(n, removed: [], added: models(n)) } }
    /// keeps the other side of a relationship, and what is in the context, in step
    private func link(_ n: String, removed: [any PersistentModel], added: [any PersistentModel]) {
        guard let me = owner, let p = entity.byName[n] else { return }
        if let inv = entity.inverse(p) {
            for m in removed { m._record.drop(inv.name, me) }
            for m in added {
                let r = m._record
                if !inv.toMany { for was in r.models(inv.name) where was !== me { was._record.drop(n, m) } }
                r.add(inv, me)
            }
        }
        if let c = context { for m in added where m._record.context == nil { c._insert(m) } }
        else if let c = added.lazy.compactMap({ $0._record.context }).first { c._insert(me) }
    }
    func drop(_ n: String, _ m: any PersistentModel) {
        let v = models(n); guard v.contains(where: { $0 === m }) else { return }
        values[n] = .models(v.filter { $0 !== m }); context?._touched(self)
    }
    private func add(_ p: _Entity.Property, _ m: any PersistentModel) {
        let v = models(p.name); guard !v.contains(where: { $0 === m }) else { return }
        values[p.name] = .models(p.toMany ? v + [m] : [m]); context?._touched(self)
    }
    var related: [any PersistentModel] { entity.properties.filter { $0.target != nil }.flatMap { models($0.name) } }

    func row() throws -> [String: Any] {
        var r: [String: Any] = [:]
        for p in entity.properties where !p.transient {
            switch values[p.name] {
            case .live(_, let encode)?: if let v = try encode() { r[p.name] = v }
            case .stored(let s)?: r[p.name] = s
            case .models(let m)?: r[p.name] = ["r": m.map { $0._record.id.text }]
            case .refs(let ids)?: r[p.name] = ["r": ids.map(\.text)]
            case nil: if p.target == nil, let d = p.defaultValue as? any Encodable, let v = try encoded(d) { r[p.name] = v }
            }
        }
        return r
    }
    func load(_ row: _Row) {
        version = row.version; values = [:]
        for p in entity.properties {
            guard let v = row.values[p.name] ?? p.originalName.flatMap({ row.values[$0] }) else { continue }
            if p.target != nil { values[p.name] = .refs((((v as? [String: Any])?["r"]) as? [String] ?? []).compactMap(PersistentIdentifier.init(text:))) }
            else { values[p.name] = .stored(v) }
        }
    }
}

class _AnyBacking { let record: _Record; init(_ r: _Record) { record = r } }
final class _Backing<Model: PersistentModel>: _AnyBacking, BackingData {
    init(for t: Model.Type) { super.init(_Record(_Entity.of(t))) }
    override init(_ r: _Record) { super.init(r) }
    var persistentModelID: PersistentIdentifier? { get { record.id } set {} }
    private func n(_ k: AnyKeyPath) -> String { record.entity.name(k) }
    func getValue<V: Decodable>(forKey k: KeyPath<Model, V>) -> V { record.get(n(k), V.self) }
    func getValue<V: PersistentModel>(forKey k: KeyPath<Model, V>) -> V {
        guard let m = record.models(n(k)).first as? V else { fatalError("SwiftData: \(record.entity.name).\(n(k)) has no value") }
        return m
    }
    func getValue<V: PersistentModel>(forKey k: KeyPath<Model, V?>) -> V? { record.models(n(k)).first as? V }
    func getValue<V: RelationshipCollection, O>(forKey k: KeyPath<Model, V>) -> V where O == V.PersistentElement { V._make(record.models(n(k))) }
    func setValue<V: Encodable>(forKey k: KeyPath<Model, V>, to v: V) { record.set(n(k), v) }
    func setValue<V: PersistentModel>(forKey k: KeyPath<Model, V>, to v: V) { record.setModels(n(k), [v]) }
    func setValue<V: PersistentModel>(forKey k: KeyPath<Model, V?>, to v: V?) { record.setModels(n(k), v.map { [$0] } ?? []) }
    func setValue<V: RelationshipCollection, O>(forKey k: KeyPath<Model, V>, to v: V) where O == V.PersistentElement { record.setModels(n(k), v._models) }
}

extension PersistentModel {
    /// the record behind the object, which from now on knows its object
    var _record: _Record {
        guard let b = persistentBackingData as? _AnyBacking else { fatalError("SwiftData: a custom BackingData is not supported") }
        if b.record.owner !== self { b.record.owner = self }
        return b.record
    }
    private var _backing: _Backing<Self> { _Backing<Self>(_record) }

    public static func createBackingData<P: PersistentModel>() -> some BackingData<P> { _Backing<P>(for: P.self) }
    public var id: PersistentIdentifier { _record.id }
    public var persistentModelID: PersistentIdentifier { _record.id }
    public var modelContext: ModelContext? { _record.context }
    public var isDeleted: Bool { _record.context?._deleted[_record.id] != nil }
    public var hasChanges: Bool { let r = _record; return r.context.map { $0._changed[r.id] != nil || $0._inserted[r.id] != nil } ?? false }
    public static func == (a: Self, b: Self) -> Bool { a === b || a._record.id == b._record.id }
    public func hash(into h: inout Hasher) { h.combine(_record.id) }

    public func getValue<V: Decodable>(forKey k: KeyPath<Self, V>) -> V { _backing.getValue(forKey: k) }
    public func getValue<V: PersistentModel>(forKey k: KeyPath<Self, V>) -> V { _backing.getValue(forKey: k) }
    public func getValue<V: PersistentModel>(forKey k: KeyPath<Self, V?>) -> V? { _backing.getValue(forKey: k) }
    public func getValue<V: RelationshipCollection, O>(forKey k: KeyPath<Self, V>) -> V where O == V.PersistentElement { _backing.getValue(forKey: k) }
    public func setValue<V: Encodable>(forKey k: KeyPath<Self, V>, to v: V) { _backing.setValue(forKey: k, to: v) }
    public func setValue<V: PersistentModel>(forKey k: KeyPath<Self, V>, to v: V) { _backing.setValue(forKey: k, to: v) }
    public func setValue<V: PersistentModel>(forKey k: KeyPath<Self, V?>, to v: V?) { _backing.setValue(forKey: k, to: v) }
    public func setValue<V: RelationshipCollection, O>(forKey k: KeyPath<Self, V>, to v: V) where O == V.PersistentElement { _backing.setValue(forKey: k, to: v) }
}
