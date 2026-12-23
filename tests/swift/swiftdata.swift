// SwiftData: models as @Model expands them, relationships and their inverses, predicates, sorting, saving to a file and
// reading it back. Prints SWIFTDATA OK.
import Foundation
import Observation
import SwiftData

struct NoType { init() {} }
@MainActor func check(_ c: Bool, _ what: String, line: Int = #line) { if !c { print("FAIL line \(line): \(what)"); exit(1) } }

enum Kind: String, Codable { case text, image }

final class Item: PersistentModel {
    private var _data: any BackingData<Item> = Item.createBackingData()
    var persistentBackingData: any BackingData<Item> { get { _data } set { _data = newValue } }
    static var schemaMetadata: [Schema.PropertyMetadata] {[
        .init(name: "title", keypath: \Item.title, defaultValue: nil, metadata: nil),
        .init(name: "copies", keypath: \Item.copies, defaultValue: 1, metadata: nil),
        .init(name: "last", keypath: \Item.last, defaultValue: nil, metadata: nil),
        .init(name: "pin", keypath: \Item.pin, defaultValue: nil, metadata: nil),
        .init(name: "kind", keypath: \Item.kind, defaultValue: Kind.text, metadata: nil),
        .init(name: "contents", keypath: \Item.contents, defaultValue: nil, metadata: Schema.Relationship(deleteRule: .cascade, inverse: \Content.item)),
    ]}
    private let registrar = ObservationRegistrar()
    var title: String { get { registrar.access(self, keyPath: \.title); return getValue(forKey: \.title) } set { registrar.withMutation(of: self, keyPath: \.title) { setValue(forKey: \.title, to: newValue) } } }
    var copies: Int { get { getValue(forKey: \.copies) } set { setValue(forKey: \.copies, to: newValue) } }
    var last: Date { get { getValue(forKey: \.last) } set { setValue(forKey: \.last, to: newValue) } }
    var pin: String? { get { getValue(forKey: \.pin) } set { setValue(forKey: \.pin, to: newValue) } }
    var kind: Kind { get { getValue(forKey: \.kind) } set { setValue(forKey: \.kind, to: newValue) } }
    var contents: [Content] { get { getValue(forKey: \.contents) } set { setValue(forKey: \.contents, to: newValue) } }
    required init(backingData: any BackingData<Item>) { _data = backingData }
    init(_ title: String, _ contents: [Content] = [], last: Double = 0) {
        // an initial value goes straight to the backing data, before there is a self
        _data.setValue(forKey: \.title, to: title)
        _data.setValue(forKey: \.last, to: Date(timeIntervalSinceReferenceDate: last))
        _data.setValue(forKey: \.contents, to: contents)
    }
}
final class Content: PersistentModel {
    private var _data: any BackingData<Content> = Content.createBackingData()
    var persistentBackingData: any BackingData<Content> { get { _data } set { _data = newValue } }
    static var schemaMetadata: [Schema.PropertyMetadata] {[
        .init(name: "type", keypath: \Content.type, defaultValue: "", metadata: nil),
        .init(name: "value", keypath: \Content.value, defaultValue: nil, metadata: nil),
        .init(name: "item", keypath: \Content.item, defaultValue: nil, metadata: Schema.Relationship()),
    ]}
    var type: String { get { getValue(forKey: \.type) } set { setValue(forKey: \.type, to: newValue) } }
    var value: Data? { get { getValue(forKey: \.value) } set { setValue(forKey: \.value, to: newValue) } }
    var item: Item? { get { getValue(forKey: \.item) } set { setValue(forKey: \.item, to: newValue) } }
    required init(backingData: any BackingData<Content>) { _data = backingData }
    init(_ type: String, _ value: Data?) { _data.setValue(forKey: \.type, to: type); _data.setValue(forKey: \.value, to: value) }
}
final class Tag: PersistentModel {
    private var _data: any BackingData<Tag> = Tag.createBackingData()
    var persistentBackingData: any BackingData<Tag> { get { _data } set { _data = newValue } }
    static var schemaMetadata: [Schema.PropertyMetadata] {[ .init(name: "name", keypath: \Tag.name, defaultValue: nil, metadata: Schema.Attribute(.unique)), .init(name: "n", keypath: \Tag.n, defaultValue: 0, metadata: nil) ]}
    var name: String { get { getValue(forKey: \.name) } set { setValue(forKey: \.name, to: newValue) } }
    var n: Int { get { getValue(forKey: \.n) } set { setValue(forKey: \.n, to: newValue) } }
    required init(backingData: any BackingData<Tag>) { _data = backingData }
    init(_ name: String, _ n: Int) { _data.setValue(forKey: \.name, to: name); _data.setValue(forKey: \.n, to: n) }
}
typealias P = PredicateExpressions
/// #Predicate<Item> { $0.pin == nil && $0.copies > n }
func unpinned(moreThan n: Int) -> Predicate<Item> {
    Predicate<Item> { i in
        P.build_Conjunction(lhs: P.build_Equal(lhs: P.build_KeyPath(root: P.build_Arg(i), keyPath: \.pin), rhs: P.build_NilLiteral()),
                            rhs: P.build_Comparison(lhs: P.build_KeyPath(root: P.build_Arg(i), keyPath: \.copies), rhs: P.build_Arg(n), op: .greaterThan))
    }
}

@main struct Main {
    @MainActor static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("swiftdata-\(UUID().uuidString)"), url = dir.appendingPathComponent("Storage.store")
        defer { try? FileManager.default.removeItem(at: dir) }
        func open() throws -> ModelContainer { try ModelContainer(for: Item.self, Tag.self, configurations: ModelConfiguration(url: url)) }
        let c = try open().mainContext
        c.autosaveEnabled = false
        let text = Content("public.utf8-plain-text", "héllo".data(using: .utf8)), empty = Content("empty", nil)
        let a = Item("á ñ 😀", [text], last: 100), b = Item("b", last: 300), z = Item("z", [empty], last: 200)
        check(a.copies == 1 && a.kind == .text && a.pin == nil, "defaults")
        check(!c.hasChanges, "nothing inserted yet")
        c.insert(a); c.insert(b); c.insert(z)
        check(text.item === a && text.modelContext === c, "the inverse, and the related object inserted")
        a.copies = 5; b.copies = 9; b.pin = "p"; z.kind = .image
        check(try c.fetchCount(FetchDescriptor<Item>()) == 3 && c.insertedModelsArray.count == 5, "pending changes are fetched")
        try c.save()
        check(!c.hasChanges && FileManager.default.fileExists(atPath: url.path), "saved")

        // another process would see this
        let c2 = ModelContext(try open())
        let all = try c2.fetch(FetchDescriptor<Item>(sortBy: [SortDescriptor(\.last, order: .reverse)]))
        check(all.map(\.title) == ["b", "z", "á ñ 😀"], "sorted: \(all.map(\.title))")
        check(all[0].pin == "p" && all[1].kind == .image && all[2].copies == 5 && all[2].last.timeIntervalSinceReferenceDate == 100, "values")
        check(all[2].contents.count == 1 && all[2].contents[0].value == "héllo".data(using: .utf8) && all[2].contents[0].item === all[2], "relationship read back")
        check(all[1].contents[0].value == nil, "nil Data")
        check(all[2] == all[2] && all[2] != all[1] && all[2].persistentModelID == a.persistentModelID, "identity")
        check(try c2.fetch(FetchDescriptor<Item>(predicate: unpinned(moreThan: 2))).map(\.title) == ["á ñ 😀"], "predicate")
        var one = FetchDescriptor<Item>(sortBy: [SortDescriptor(\.last)]); one.fetchLimit = 1; one.fetchOffset = 1
        check(try c2.fetch(one).map(\.title) == ["z"], "limit and offset")

        // moving a child, cascade, rollback
        let child = all[2].contents[0]
        child.item = all[1]
        check(all[2].contents.isEmpty && all[1].contents.count == 2 && c2.hasChanges, "moved to another parent")
        c2.rollback()
        check(!c2.hasChanges && all[2].contents.count == 1 && all[1].contents.count == 1, "rolled back")
        c2.delete(all[2])
        check(try c2.fetchCount(FetchDescriptor<Item>()) == 2 && c2.fetchCount(FetchDescriptor<Content>()) == 1, "cascade")
        try c2.save()
        try c2.transaction { try c2.delete(model: Item.self, where: Predicate<Item> { i in P.build_Equal(lhs: P.build_KeyPath(root: P.build_Arg(i), keyPath: \.title), rhs: P.build_Arg("z")) }) }
        let c3 = ModelContext(try open())
        check(try c3.fetch(FetchDescriptor<Item>()).map(\.title) == ["b"] && c3.fetchCount(FetchDescriptor<Content>()) == 0, "deleted for good")

        // unique: the new one replaces the saved one
        c3.insert(Tag("x", 1)); try c3.save(); c3.insert(Tag("x", 2)); c3.insert(Tag("y", 3)); try c3.save()
        check(try c3.fetch(FetchDescriptor<Tag>(sortBy: [SortDescriptor(\.name)])).map(\.n) == [2, 3], "unique attribute")

        // a file that is not ours is refused and kept
        try "SQLite format 3".data(using: .utf8)!.write(to: url)
        do { _ = try open(); check(false, "opened a foreign store") } catch { check(error as? SwiftDataError == .loadIssueModelContainer, "\(error)") }
        check(try Data(contentsOf: url).count == 15, "and left as it was")

        // autosave
        try FileManager.default.removeItem(at: url)
        let auto = try open().mainContext
        auto.insert(Item("auto"))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.5))
        check(try ModelContext(open()).fetch(FetchDescriptor<Item>()).map(\.title) == ["auto"], "autosave")
        print("SWIFTDATA OK")
    }
}
