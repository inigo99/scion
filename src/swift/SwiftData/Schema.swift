// Schema.swift: SwiftData's description of the models, and what scion works out from it (names, relationships, inverses).
import Foundation
import Observation

public protocol PersistentModel: AnyObject, Observable, Hashable, Identifiable {
    var persistentBackingData: any BackingData<Self> { get set }
    static var schemaMetadata: [Schema.PropertyMetadata] { get }
    init(backingData: any BackingData<Self>)
}

/// the to-many side of a relationship: [Model], or an optional one
public protocol RelationshipCollection {
    associatedtype PersistentElement: PersistentModel
    var _models: [any PersistentModel] { get }
    static func _make(_ models: [any PersistentModel]) -> Self
}
extension RelationshipCollection { static var _element: any PersistentModel.Type { PersistentElement.self } }
extension Array: RelationshipCollection where Element: PersistentModel {
    public typealias PersistentElement = Element
    public var _models: [any PersistentModel] { self }
    public static func _make(_ m: [any PersistentModel]) -> [Element] { m.compactMap { $0 as? Element } }
}
extension Optional: RelationshipCollection where Wrapped: RelationshipCollection {
    public typealias PersistentElement = Wrapped.PersistentElement
    public var _models: [any PersistentModel] { self?._models ?? [] }
    public static func _make(_ m: [any PersistentModel]) -> Wrapped? { Wrapped._make(m) }
}

public protocol SchemaProperty {   // (not AnyObject: apps lay out the existential themselves)
    var name: String { get }
    var originalName: String { get }
    var isAttribute: Bool { get }
    var isRelationship: Bool { get }
    var isTransient: Bool { get }
    var isUnique: Bool { get }
}

public class Schema: @unchecked Sendable {
    public struct Version: Comparable, Hashable, Codable, Sendable, CustomStringConvertible {
        public let major: Int, minor: Int, patch: Int
        public init(_ major: Int, _ minor: Int, _ patch: Int) { self.major = major; self.minor = minor; self.patch = patch }
        public static func < (a: Version, b: Version) -> Bool { (a.major, a.minor, a.patch) < (b.major, b.minor, b.patch) }
        public var description: String { "\(major).\(minor).\(patch)" }
    }
    public struct PropertyMetadata {
        public let name: String
        public let keypath: AnyKeyPath
        public let defaultValue: Any?
        public let metadata: (any SchemaProperty)?
        public init(name: String, keypath: AnyKeyPath, defaultValue: Any? = nil, metadata: (any SchemaProperty)? = nil) {
            self.name = name; self.keypath = keypath; self.defaultValue = defaultValue; self.metadata = metadata
        }
    }
    public class Attribute: SchemaProperty {
        public struct Option: Hashable, Sendable {
            let id: String
            public static var unique: Option { Option(id: "unique") }
            public static var externalStorage: Option { Option(id: "externalStorage") }
            public static var ephemeral: Option { Option(id: "ephemeral") }
            public static var spotlight: Option { Option(id: "spotlight") }
            public static var allowsCloudEncryption: Option { Option(id: "allowsCloudEncryption") }
            public static var preserveValueOnDeletion: Option { Option(id: "preserveValueOnDeletion") }
        }
        public let options: [Option]
        public var name = "", originalName: String
        public init(_ options: Option..., originalName: String? = nil, hashModifier: String? = nil) { self.options = options; self.originalName = originalName ?? "" }
        public var isAttribute: Bool { true }
        public var isRelationship: Bool { false }
        public var isTransient: Bool { options.contains(.ephemeral) }
        public var isUnique: Bool { options.contains(.unique) }
    }
    public class Relationship: SchemaProperty {
        public struct Option: Hashable, Sendable {
            let id: String
            public static var unique: Option { Option(id: "unique") }
        }
        public enum DeleteRule: String, Codable, Hashable, Sendable { case noAction, nullify, cascade, deny }
        public let options: [Option], deleteRule: DeleteRule
        public let minimumModelCount: Int?, maximumModelCount: Int?
        public let inverseKeyPath: AnyKeyPath?
        public var name = "", originalName: String
        public init(_ options: Option..., deleteRule: DeleteRule = .nullify, minimumModelCount: Int? = 0, maximumModelCount: Int? = 0,
                    originalName: String? = nil, inverse: AnyKeyPath? = nil, hashModifier: String? = nil) {
            self.options = options; self.deleteRule = deleteRule; self.minimumModelCount = minimumModelCount; self.maximumModelCount = maximumModelCount
            self.originalName = originalName ?? ""; inverseKeyPath = inverse
        }
        public var isAttribute: Bool { false }
        public var isRelationship: Bool { true }
        public var isTransient: Bool { false }
        public var isUnique: Bool { false }
    }
    public class Entity {
        public let name: String
        init(name: String) { self.name = name }
    }
    let types: [any PersistentModel.Type]
    public let version: Version
    public init(_ types: [any PersistentModel.Type], version: Version = Version(1, 0, 0)) { self.types = types; self.version = version }
    public convenience init(versionedSchema: any VersionedSchema.Type) { self.init(versionedSchema.models, version: versionedSchema.versionIdentifier) }
    public var entities: [Entity] { types.map { Entity(name: _Entity.of($0).name) } }
}

public protocol VersionedSchema {
    static var models: [any PersistentModel.Type] { get }
    static var versionIdentifier: Schema.Version { get }
}
public enum MigrationStage {
    case lightweight(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type)
    case custom(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type,
                willMigrate: ((ModelContext) throws -> Void)?, didMigrate: ((ModelContext) throws -> Void)?)
}
/// ponytail: accepted, not run: a stored value is found by its name (or originalName), and one that is not there has its default
public protocol SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { get }
    static var stages: [MigrationStage] { get }
}

/// Optional<Model>, the to-one side
protocol _OptionalModel { static var _modelType: any PersistentModel.Type { get } }
extension Optional: _OptionalModel where Wrapped: PersistentModel { static var _modelType: any PersistentModel.Type { Wrapped.self } }

/// a model class: its properties by key path, and each relationship's other side
final class _Entity {
    final class Property {
        let name: String, originalName: String?, defaultValue: Any?, unique: Bool, transient: Bool
        var target: (any PersistentModel.Type)?, toMany = false      // a relationship's
        var deleteRule = Schema.Relationship.DeleteRule.nullify, inversePath: AnyKeyPath?
        init(_ m: Schema.PropertyMetadata) {
            name = m.name; defaultValue = m.defaultValue; unique = m.metadata?.isUnique ?? false; transient = m.metadata?.isTransient ?? false
            let o = m.metadata?.originalName ?? ""; originalName = o.isEmpty ? nil : o
            let v: Any.Type = Swift.type(of: m.keypath).valueType
            if let c = v as? any RelationshipCollection.Type { target = c._element; toMany = true }
            else if let o = v as? any _OptionalModel.Type { target = o._modelType }
            else if let t = v as? any PersistentModel.Type { target = t }
            if let r = m.metadata as? Schema.Relationship { deleteRule = r.deleteRule; inversePath = r.inverseKeyPath }
        }
    }
    let name: String, type: any PersistentModel.Type, properties: [Property]
    let byName: [String: Property]
    private var names: [AnyKeyPath: String] = [:]
    private var inverses: [String: String?] = [:]
    private init(_ t: any PersistentModel.Type) {
        type = t; name = String(describing: t)
        let meta = t.schemaMetadata
        properties = meta.map(Property.init)
        byName = Dictionary(properties.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        for m in meta { names[m.keypath] = m.name }
    }
    nonisolated(unsafe) private static var all: [ObjectIdentifier: _Entity] = [:]
    static let lock = NSRecursiveLock()
    static func of(_ t: any PersistentModel.Type) -> _Entity {
        lock.lock(); defer { lock.unlock() }
        if let e = all[ObjectIdentifier(t)] { return e }
        let e = _Entity(t); all[ObjectIdentifier(t)] = e
        return e
    }
    func name(_ k: AnyKeyPath) -> String {
        guard let n = names[k] else { fatalError("SwiftData: \(name) has no stored property for \(k)") }
        return n
    }
    /// the property of the target that is the other side of this relationship: the one either side names, or the only one there can be
    func inverse(_ p: Property) -> Property? {
        guard let t = p.target else { return nil }
        let other = _Entity.of(t)
        _Entity.lock.lock(); defer { _Entity.lock.unlock() }
        if let known = inverses[p.name] { return known.flatMap { other.byName[$0] } }
        var found: Property?
        if let k = p.inversePath { found = other.names[k].flatMap { other.byName[$0] } }
        if found == nil { found = other.properties.first { $0.inversePath.flatMap { names[$0] } == p.name && $0.target == type } }
        if found == nil && p.inversePath == nil {
            let back = other.properties.filter { $0.target == type && $0.inversePath == nil }, mine = properties.filter { $0.target == t }
            if back.count == 1 && mine.count == 1 && back[0] !== p { found = back[0] }
        }
        inverses[p.name] = .some(found?.name)
        return found
    }
}
