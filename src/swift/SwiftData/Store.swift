// Store.swift: ModelContainer, ModelContext and the file they keep.
// ponytail: the store is one property list, read whole and rewritten on save (atomically): right for the thousands of objects
// of a menu bar app, not for a large library; SQLite when one needs it. It is scion's own format: a store made on a Mac is
// refused and left as it is. No CloudKit, history, undo or model actors.
import Foundation

public struct SwiftDataError: Error, Hashable, CustomStringConvertible {
    let name: String
    public var description: String { "SwiftDataError." + name }
    public static let loadIssueModelContainer = SwiftDataError(name: "loadIssueModelContainer")
    public static let configurationFileNameContainsInvalidCharacters = SwiftDataError(name: "configurationFileNameContainsInvalidCharacters")
}

public struct ModelConfiguration: Identifiable, Hashable {
    public struct CloudKitDatabase: Hashable, Sendable {
        let name: String
        public static var automatic: CloudKitDatabase { CloudKitDatabase(name: "automatic") }
        public static var none: CloudKitDatabase { CloudKitDatabase(name: "none") }
        public static func `private`(_ privateDBName: String) -> CloudKitDatabase { CloudKitDatabase(name: privateDBName) }
    }
    public struct GroupContainer: Hashable, Sendable {
        let name: String
        public static var automatic: GroupContainer { GroupContainer(name: "automatic") }
        public static var none: GroupContainer { GroupContainer(name: "none") }
        public static func identifier(_ groupName: String) -> GroupContainer { GroupContainer(name: groupName) }
    }
    public let name: String, url: URL, schema: Schema?
    public let isStoredInMemoryOnly: Bool, allowsSave: Bool, cloudKitDatabase: CloudKitDatabase
    public var cloudKitContainerIdentifier: String? { nil }
    public var id: String { url.path }
    public static func == (a: Self, b: Self) -> Bool { a.url == b.url && a.isStoredInMemoryOnly == b.isStoredInMemoryOnly }
    public func hash(into h: inout Hasher) { h.combine(url) }
    private static func standard(_ name: String?) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, inDomains: .userDomainMask)[0]
        return dir.appendingPathComponent((name ?? "default") + ".store")
    }
    public init(_ name: String? = nil, schema: Schema? = nil, isStoredInMemoryOnly: Bool = false, allowsSave: Bool = true,
                groupContainer: GroupContainer = .automatic, cloudKitDatabase: CloudKitDatabase = .automatic) {
        self.name = name ?? "default"; self.schema = schema; self.isStoredInMemoryOnly = isStoredInMemoryOnly
        self.allowsSave = allowsSave; self.cloudKitDatabase = cloudKitDatabase
        url = isStoredInMemoryOnly ? URL(fileURLWithPath: "/dev/null") : Self.standard(name)
    }
    public init(_ name: String? = nil, schema: Schema? = nil, url: URL, allowsSave: Bool = true, cloudKitDatabase: CloudKitDatabase = .automatic) {
        self.name = name ?? "default"; self.schema = schema; self.url = url; isStoredInMemoryOnly = url.path == "/dev/null"
        self.allowsSave = allowsSave; self.cloudKitDatabase = cloudKitDatabase
    }
    public init(isStoredInMemoryOnly: Bool) { self.init(nil, isStoredInMemoryOnly: isStoredInMemoryOnly) }
    public init(for forTypes: any PersistentModel.Type..., isStoredInMemoryOnly: Bool = false) { self.init(nil, schema: Schema(forTypes), isStoredInMemoryOnly: isStoredInMemoryOnly) }
}

struct _Row { var order: Int, version: Int, values: [String: Any] }

/// what has been saved, shared by the container's contexts
final class _Store {
    let url: URL?, writable: Bool
    let lock = NSRecursiveLock()
    private(set) var rows: [String: [String: _Row]] = [:]     // entity -> key -> row
    private var next = 1
    init(_ c: ModelConfiguration) throws {
        url = c.isStoredInMemoryOnly ? nil : c.url; writable = c.allowsSave
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return }
        guard let data = try? Data(contentsOf: url), data.count > 0,
              let root = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              root["scion"] as? Int == 1, let saved = root["rows"] as? [String: [String: [String: Any]]] else {
            NSLog("SwiftData: %@ is not a store of Scion's (one made on a Mac?): it is left as it is", url.path)
            throw SwiftDataError.loadIssueModelContainer
        }
        for (e, all) in saved {
            for (k, r) in all {
                let n = r["n"] as? Int ?? 0
                rows[e, default: [:]][k] = _Row(order: n, version: 1, values: r["v"] as? [String: Any] ?? [:])
                next = max(next, n + 1)
            }
        }
    }
    /// all or nothing: the rows change only once the file is written
    func commit(_ new: [(PersistentIdentifier, [String: Any])], _ gone: [PersistentIdentifier]) throws {
        lock.lock(); defer { lock.unlock() }
        guard writable else { throw CocoaError(.fileWriteNoPermission) }
        var r = rows, n = next
        for id in gone { r[id.id.entity]?[id.id.key] = nil }
        for (id, v) in new {
            let was = r[id.id.entity]?[id.id.key]
            r[id.id.entity, default: [:]][id.id.key] = _Row(order: was?.order ?? n, version: (was?.version ?? 0) + 1, values: v)
            if was == nil { n += 1 }
        }
        if let url {
            let out = r.mapValues { $0.mapValues { ["n": $0.order, "v": $0.values] as [String: Any] } }
            let data = try PropertyListSerialization.data(fromPropertyList: ["scion": 1, "rows": out] as [String: Any], format: .binary, options: 0)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
            try data.write(to: url, options: .atomic)
        }
        rows = r; next = n
    }
    func row(_ id: PersistentIdentifier) -> _Row? { lock.lock(); defer { lock.unlock() }; return rows[id.id.entity]?[id.id.key] }
    func keys(_ entity: String) -> [String] { lock.lock(); defer { lock.unlock() }; return (rows[entity] ?? [:]).sorted { $0.value.order < $1.value.order }.map(\.key) }
}

public class ModelContainer: Equatable, @unchecked Sendable {
    public let schema: Schema
    public let migrationPlan: (any SchemaMigrationPlan.Type)?
    public let configurations: Set<ModelConfiguration>
    let store: _Store
    private var main: ModelContext?
    @MainActor public var mainContext: ModelContext {
        if let main { return main }
        let c = ModelContext(self); c.autosaveEnabled = true; main = c
        return c
    }
    public init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil, configurations: [ModelConfiguration] = []) throws {
        let c = configurations.first ?? ModelConfiguration(nil, isStoredInMemoryOnly: false)   // ponytail: one store: the first configuration's
        self.schema = schema; self.migrationPlan = migrationPlan; self.configurations = [c]
        store = try _Store(c)
        for t in schema.types { _types[_Entity.of(t).name] = t }
    }
    public convenience init(for forTypes: any PersistentModel.Type..., migrationPlan: (any SchemaMigrationPlan.Type)? = nil, configurations: ModelConfiguration...) throws {
        try self.init(for: Schema(forTypes), migrationPlan: migrationPlan, configurations: configurations)
    }
    public static func == (a: ModelContainer, b: ModelContainer) -> Bool { a === b }
    private var _types: [String: any PersistentModel.Type] = [:]
    /// the model class of an entity: one of the schema's, or one they lead to
    func type(_ entity: String) -> (any PersistentModel.Type)? {
        store.lock.lock(); defer { store.lock.unlock() }
        if let t = _types[entity] { return t }
        var queue = Array(_types.values)
        while let t = queue.popLast() {
            for r in _Entity.of(t).properties.compactMap(\.target) where _types[_Entity.of(r).name] == nil { _types[_Entity.of(r).name] = r; queue.append(r) }
        }
        return _types[entity]
    }
    public func erase() throws {
        try store.commit([], store.rows.flatMap { e, all in all.keys.map { PersistentIdentifier(entity: e, key: $0) } })
    }
}

public struct FetchDescriptor<T: PersistentModel> {
    public var predicate: Predicate<T>?
    public var sortBy: [SortDescriptor<T>]
    public var fetchLimit: Int?, fetchOffset: Int?
    public var includePendingChanges = true
    public var propertiesToFetch: [PartialKeyPath<T>] = [], relationshipKeyPathsForPrefetching: [PartialKeyPath<T>] = []
    public init(predicate: Predicate<T>? = nil, sortBy: [SortDescriptor<T>] = []) { self.predicate = predicate; self.sortBy = sortBy }
}

public class ModelContext: Equatable, CustomDebugStringConvertible {
    public static let willSave = Notification.Name("NSModelContextWillSaveNotification")
    public static let didSave = Notification.Name("NSModelContextDidSaveNotification")
    public let container: ModelContainer
    public var autosaveEnabled = false { didSet { if autosaveEnabled { _watchQuit(); _autosave() } } }
    var _live: [PersistentIdentifier: any PersistentModel] = [:]
    var _inserted: [PersistentIdentifier: any PersistentModel] = [:], _changed: [PersistentIdentifier: any PersistentModel] = [:], _deleted: [PersistentIdentifier: any PersistentModel] = [:]
    private var order: [PersistentIdentifier] = []            // of the inserted
    private var scheduled = false, quit: NSObjectProtocol?
    public init(_ container: ModelContainer) { self.container = container }
    deinit { if let quit { NotificationCenter.default.removeObserver(quit) } }
    public static func == (a: ModelContext, b: ModelContext) -> Bool { a === b }
    public var debugDescription: String { "ModelContext(\(_live.count) models)" }

    public var hasChanges: Bool { !_inserted.isEmpty || !_changed.isEmpty || !_deleted.isEmpty }
    public var insertedModelsArray: [any PersistentModel] { order.compactMap { _inserted[$0] } }
    public var changedModelsArray: [any PersistentModel] { Array(_changed.values) }
    public var deletedModelsArray: [any PersistentModel] { Array(_deleted.values) }

    // --- autosave: a moment after the last change, and when the app quits
    private func _autosave() {
        guard autosaveEnabled, hasChanges, !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.scheduled = false
            if self.autosaveEnabled { do { try self.save() } catch { NSLog("SwiftData: autosave failed: %@", "\(error)") } }
        }
    }
    private func _watchQuit() {
        guard quit == nil else { return }
        quit = NotificationCenter.default.addObserver(forName: Notification.Name("NSApplicationWillTerminateNotification"), object: nil, queue: nil) { [weak self] _ in
            guard let self, self.autosaveEnabled else { return }
            try? self.save()
        }
    }
    func _touched(_ r: _Record) {
        guard _inserted[r.id] == nil, _deleted[r.id] == nil, let m = _live[r.id] else { return }
        _changed[r.id] = m; _autosave()
    }

    // --- changes
    public func insert<T: PersistentModel>(_ model: T) { _insert(model) }
    func _insert(_ m: any PersistentModel) {
        let r = m._record
        if r.context === self { if _deleted.removeValue(forKey: r.id) != nil { _changed[r.id] = m }; return }
        guard r.context == nil else { fatalError("SwiftData: \(r.entity.name) belongs to another ModelContext") }
        r.context = self; _live[r.id] = m; _inserted[r.id] = m; order.append(r.id)
        for o in r.related where o._record.context == nil { _insert(o) }
        _autosave()
    }
    public func delete<T: PersistentModel>(_ model: T) { _delete(model) }
    private func _delete(_ m: any PersistentModel) {
        let r = m._record
        guard r.context === self, _deleted[r.id] == nil else { return }
        if _inserted.removeValue(forKey: r.id) != nil { order.removeAll { $0 == r.id }; _live[r.id] = nil } else { _deleted[r.id] = m }
        _changed[r.id] = nil
        for p in r.entity.properties where p.target != nil {
            let others = r.models(p.name)
            if p.deleteRule == .cascade { for o in others { _delete(o) } }
            else if p.deleteRule != .noAction, let inv = r.entity.inverse(p) { for o in others { o._record.drop(inv.name, m) } }
        }
        if _deleted[r.id] == nil { r.context = nil }
        _autosave()
    }
    public func delete<T: PersistentModel>(model: T.Type, where predicate: Predicate<T>? = nil, includeSubclasses: Bool = true) throws {
        for m in try fetch(FetchDescriptor<T>(predicate: predicate)) { _delete(m) }
    }
    public func rollback() {
        for m in _inserted.values { m._record.context = nil; _live[m._record.id] = nil }
        let back = Array(_changed.values) + Array(_deleted.values)
        _inserted = [:]; _changed = [:]; _deleted = [:]; order = []
        for m in back { let r = m._record; if let row = container.store.row(r.id) { r.load(row) } }
    }
    public func processPendingChanges() {}
    public func transaction(block: () throws -> Void) throws { try block(); try save() }

    public func save() throws {
        guard hasChanges else { return }
        NotificationCenter.default.post(name: Self.willSave, object: self)
        let writes = insertedModelsArray + changedModelsArray
        var rows: [(PersistentIdentifier, [String: Any])] = [], gone = Array(_deleted.keys)
        for m in writes { rows.append((m._record.id, try m._record.row())) }
        // a unique attribute: the new object takes the place of the saved one with the same value
        for (id, row) in rows {
            for p in _Entity.of(type(of: _live[id]!)).properties where p.unique {
                guard let v = row[p.name] as? NSObject else { continue }
                for k in container.store.keys(id.id.entity) where k != id.id.key && !gone.contains(where: { $0.id.key == k }) && !rows.contains(where: { $0.0.id.key == k }) {
                    let other = PersistentIdentifier(entity: id.id.entity, key: k)
                    if container.store.row(other)?.values[p.name] as? NSObject == v { gone.append(other) }
                }
            }
        }
        try container.store.commit(rows, gone)
        for id in gone { _live[id]?._record.context = nil; _live[id] = nil }
        _inserted = [:]; _changed = [:]; _deleted = [:]; order = []
        for (id, _) in rows { _live[id]?._record.version = container.store.row(id)?.version ?? 0 }
        NotificationCenter.default.post(name: Self.didSave, object: self)
    }

    // --- reading
    /// the object with an identifier: the one there is, or made from the store
    func _model(_ id: PersistentIdentifier) -> (any PersistentModel)? {
        if let m = _live[id] {
            let r = m._record
            if _deleted[id] != nil { return nil }
            if _inserted[id] == nil && _changed[id] == nil {   // another context may have saved it since
                guard let row = container.store.row(id) else { _live[id] = nil; r.context = nil; return nil }
                if row.version != r.version { r.load(row) }
            }
            return m
        }
        guard let row = container.store.row(id), let t = container.type(id.id.entity) else { return nil }
        func make<M: PersistentModel>(_ t: M.Type) -> any PersistentModel {
            let r = _Record(_Entity.of(t), id: id)
            r.load(row); r.context = self
            let m = M(backingData: _Backing<M>(r))
            r.owner = m; _live[id] = m
            return m
        }
        return make(t)
    }
    public func model(for id: PersistentIdentifier) -> any PersistentModel {
        guard let m = _model(id) else { fatalError("SwiftData: there is no model \(id.text)") }
        return m
    }
    public func registeredModel<T: PersistentModel>(for id: PersistentIdentifier) -> T? { _live[id] as? T }

    public func fetch<T: PersistentModel>(_ d: FetchDescriptor<T>) throws -> [T] {
        let e = _Entity.of(T.self).name
        var found = container.store.keys(e).compactMap { _model(PersistentIdentifier(entity: e, key: $0)) as? T }
        if d.includePendingChanges { found += insertedModelsArray.compactMap { $0 as? T } }
        if let p = d.predicate { found = try found.filter { try p.evaluate($0) } }
        if !d.sortBy.isEmpty {
            found = found.enumerated().sorted { a, b in
                for s in d.sortBy {
                    switch s.compare(a.element, b.element) { case .orderedAscending: return true; case .orderedDescending: return false; default: break }
                }
                return a.offset < b.offset
            }.map(\.element)
        }
        if let o = d.fetchOffset { found = Array(found.dropFirst(o)) }
        if let l = d.fetchLimit, l > 0 { found = Array(found.prefix(l)) }
        return found
    }
    public func fetchCount<T: PersistentModel>(_ d: FetchDescriptor<T>) throws -> Int { try fetch(d).count }
    public func fetchIdentifiers<T: PersistentModel>(_ d: FetchDescriptor<T>) throws -> [PersistentIdentifier] { try fetch(d).map(\.persistentModelID) }
    public func enumerate<T: PersistentModel>(_ fetch: FetchDescriptor<T>, batchSize: Int = 5000, allowEscapingMutations: Bool = false, block: (T) throws -> Void) throws {
        for m in try self.fetch(fetch) { try block(m) }
    }
}
