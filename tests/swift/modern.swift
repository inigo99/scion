// modern.swift: Swift APIs of macOS 13 to 26 as an app compiles them: string comparators, attributes by key path, JSON5, byte counts with
// attributes, notifications as messages, enumerated() as a collection, Transferable, StoreKit with no store, Network by types (an echo over
// TCP), and SwiftUI's own-made styles, table rows, tabs, timelines and split views. Prints "MODERN OK" when everything matches.
import SwiftUI
@_spi(ScionTest) import SwiftUI
import AppKit
import CoreTransferable
import Network
import StoreKit
import UniformTypeIdentifiers

struct Card: Codable, Transferable, Equatable {
    var name: String
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(for: Card.self, contentType: .json)
        ProxyRepresentation(exporting: { (c: Card) in c.name }).suggestedFileName { $0.name + ".txt" }
    }
}
struct Ping: NotificationCenter.MainActorMessage { typealias Subject = NSObject; let n: Int }
struct Pong: NotificationCenter.AsyncMessage { typealias Subject = NSObject; let n: Int }

/// watched by key, and called through its class's table: the class that key-value observing puts below it must have the same one
class Animal: NSObject { @objc dynamic var age = 1; func says() -> String { "?" } }
class Dog: Animal { override func says() -> String { "woof \(age)" } }
@inline(never) func ask(_ a: Animal) -> String { a.says() }
@Observable final class Counter { var n = 0 }

struct Boxed: LabeledContentStyle { func makeBody(configuration: Configuration) -> some View { VStack { configuration.label; Text("over"); configuration.content } } }
struct Arrow: DisclosureGroupStyle { func makeBody(configuration: Configuration) -> some View { VStack { Button("turn") { configuration.isExpanded.toggle() }; configuration.label; if configuration.isExpanded { configuration.content } } } }
struct Fruit: Identifiable { let id: Int; let name: String }
struct Root: View {
    @State var picked: Int? = nil
    @State var open = false
    var body: some View {
        VStack {
            LabeledContent("Size", value: 3, format: .number).labeledContentStyle(Boxed())
            DisclosureGroup("More", isExpanded: $open) { Text("inside") }.disclosureGroupStyle(Arrow())
            Table(selection: $picked) { TableColumn("Fruit") { (f: Fruit) in Text(f.name) }.alignment(.trailing) } rows: {
                Section("Red") { TableRow(Fruit(id: 1, name: "Cherry")) }
                ForEach([Fruit(id: 2, name: "Lime"), Fruit(id: 3, name: "Kiwi")]) { TableRow($0) }
            }.frame(height: 120)
            TabView { Tab { Text("page one") } label: { Text("One") }; Tab { Text("page two") } label: { Text("Two") } }.frame(height: 80)
            TimelineView(.periodic(from: .now, by: 1)) { c in Text(c.date <= .now ? "ticks" : "early") }
            ForEach(["a", "b"].enumerated(), id: \.offset) { i, s in Text("\(i)\(s)") }
            VSplitView { Text("upper"); Text("lower") }
            ContentUnavailableView("Nothing", systemImage: "tray", description: Text("Try later"))
        }.frame(width: 420, height: 760)
    }
}

@main enum Main {
    nonisolated(unsafe) static var bad = 0
    static func ok(_ c: Bool, _ what: String) { if !c { bad += 1; print("FAIL: \(what)") } }
    static func y(_ t: String, _ s: String) -> Int { t.split(separator: "\n").first { $0.hasSuffix("\"\(s)\"") }.flatMap { $0.split(separator: " ").first { $0.contains(",") }.flatMap { Int($0.split(separator: ",")[1]) } } ?? -999 }
    @MainActor static func main() async throws {
        // Foundation
        ok(["b10", "B9", "a"].sorted(using: .localizedStandard) == ["a", "B9", "b10"], "sorted(using: .localizedStandard)")
        ok([KeyPathComparator(\Fruit.name)].compare(Fruit(id: 1, name: "a"), Fruit(id: 0, name: "b")) == .orderedAscending, "compare of comparators")
        var s = AttributedString("see this"); s.link = URL(string: "https://a.b"); ok(s.link?.host == "a.b", "an attribute by its key path")
        let c = AttributeContainer().languageIdentifier("es"); ok(c.languageIdentifier == "es", "a container built by key path")
        ok(AttributedString("x", attributes: c).replacingAttributes(c, with: AttributeContainer().languageIdentifier("fr")).languageIdentifier == "fr", "replacingAttributes")
        let j = JSONDecoder(); j.allowsJSON5 = true; ok(try j.decode([String: Int].self, from: Data("{a: 1, /* two */ 'b': 2,}".utf8)) == ["a": 1, "b": 2], "JSON5")
        let bytes = Int64(2_000_000).formatted(.byteCount(style: .file).attributed); ok(bytes.runs.contains { $0.attributes.byteCount == .unit }, "a byte count's unit")
        ok(Locale.Language(identifier: "es").maximalIdentifier == "es-Latn-ES", "maximalIdentifier (\(Locale.Language(identifier: "es").maximalIdentifier))")
        ok(try URL(for: .documentDirectory, in: .userDomainMask).appending(components: "a", "b.txt").path.hasSuffix("/a/b.txt"), "URL(for:in:)")
        let e = ["x", "y", "z"].enumerated(); ok(e.count == 3 && e[e.index(e.startIndex, offsetBy: 2)] == (2, "z") && e.reversed().first! == (2, "z") && e.last!.offset == 2, "enumerated() as a collection")
        // notifications as messages
        let who = NSObject(), center = NotificationCenter.default; var got: [Int] = []; let (later, more) = AsyncStream<Int>.makeStream()
        let t1 = center.addObserver(of: who, for: Ping.self) { got.append($0.n) }, t2 = center.addObserver(for: Pong.self) { more.yield($0.n) }
        center.post(Ping(n: 4), subject: who); center.post(Ping(n: 5), subject: NSObject()); center.removeObserver(t1); center.post(Ping(n: 6), subject: who); ok(got == [4], "a message to the main actor (\(got))")
        center.post(Pong(n: 7), subject: who); var i = later.makeAsyncIterator(); let seven = await i.next(); ok(seven == 7, "an asynchronous one"); center.removeObserver(t2)
        // key-value observing of a Swift class, and values as they change
        let dog: Animal = Dog(); var ages: [Int] = []; let watch = dog.observe(\.age, options: [.new]) { _, c in ages.append(c.newValue ?? 0) }
        dog.age = 5; ok(ask(dog) == "woof 5" && ages == [5] && type(of: dog) == Dog.self, "a Swift class that is observed (\(ask(dog)), \(ages))"); watch.invalidate()
        if #available(macOS 15.0, *) {
            let count = Counter(); var seen: [Int] = [], values = Observations { count.n }.makeAsyncIterator()
            for _ in 0..<3 { if let v = await values.next(isolation: MainActor.shared) { seen.append(v) }; count.n += 10 }; ok(seen == [0, 10, 20], "Observations (\(seen))")
        } else { ok(false, "the test asks for macOS 26") }
        // Transferable
        let card = Card(name: "Ana"), ways = card._exports; ok(ways.map(\.type) == [.json, .utf8PlainText] && ways[1].name?(card) == "Ana.txt", "what a value goes out as (\(ways.map(\.type)))")
        ok(try await Card._make(.data(card._data(ways[0])), ways[0]) == card, "there and back"); ok(try await card._data(ways[1]) == Data("Ana".utf8), "as another type")
        // StoreKit
        ok(try await Product.products(for: ["x"]).isEmpty, "nothing for sale"); do { try await AppStore.sync(); ok(false, "sync") } catch { ok(error is StoreKitError, "there is no store") }
        // Network
        let l = try NetworkListener(using: NWParametersBuilder.parameters { TCP().keepalive(idleTimeInSeconds: 9, count: 2, intervalInSeconds: 3) }.requiredInterfaceType(.loopback)), port = l.port!
        let server = Task { try await l.run { c in let m = try await c.receive(atLeast: 5, atMost: 64); try await c.send(Data("echo ".utf8) + m.content, endOfStream: true) } }
        let q = DispatchQueue(label: "client"), client = NWConnection(host: "127.0.0.1", port: port, using: .tcp); client.start(queue: q); client.send(content: Data("hello".utf8), completion: .idempotent)
        let echo = await withCheckedContinuation { k in client.receive(minimumIncompleteLength: 10, maximumLength: 64) { d, _, _, _ in k.resume(returning: String(decoding: d ?? Data(), as: UTF8.self)) } }
        ok(echo == "echo hello", "an echo (\(echo))"); server.cancel()
        // SwiftUI
        let v = NSHostingView(rootView: Root()), w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 760), styleMask: [.titled], backing: .buffered, defer: false); w.contentView = v; w.makeKeyAndOrderFront(nil)
        var t = _mwTestDump(v); if ProcessInfo.processInfo.environment["SCION_SWIFTUI_DUMP"] != nil { print(t) }
        for x in ["Size", "over", "3", "More", "Fruit", "Red", "Cherry", "Lime", "Kiwi", "page one", "ticks", "0a", "1b", "upper", "lower", "Nothing", "Try later"] { ok(y(t, x) != -999, "\(x) shows") }
        ok(y(t, "Size") < y(t, "over") && y(t, "over") < y(t, "3"), "LabeledContentStyle"); ok(y(t, "Red") < y(t, "Cherry") && y(t, "Cherry") < y(t, "Lime"), "a table's sections"); ok(y(t, "upper") < y(t, "lower"), "VSplitView")
        ok(y(t, "inside") == -999, "folded"); _ = _mwTestTap(v, "turn"); _mwTestUpdate(v); t = _mwTestDump(v); ok(y(t, "inside") != -999, "DisclosureGroupStyle unfolds")
        print(bad == 0 ? "MODERN OK" : "MODERN FAIL"); exit(Int32(bad))
    }
}
