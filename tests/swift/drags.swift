// drags.swift: a value, a text and an NSItemProvider dragged from one view to another, rows of a list put in another order (one, several chosen),
// a row of a table, and what a drop delegate hears. Prints "DRAGS OK".
import SwiftUI
@_spi(ScionTest) import SwiftUI
import AppKit
import CoreTransferable
import UniformTypeIdentifiers

extension UTType { static let card = UTType(exportedAs: "org.scion.test.card") }
struct Card: Codable, Transferable, Equatable { var name: String; static var transferRepresentation: some TransferRepresentation { CodableRepresentation(contentType: .card); ProxyRepresentation(exporting: \.name) } }
struct Person: Identifiable { let id: Int, name: String }
final class Log { nonisolated(unsafe) static var got: [String] = [], over = 0, names = ["a", "b", "c", "d"] }
struct Ears: DropDelegate {
    func dropEntered(info: DropInfo) { Log.got.append("entered") }
    func dropExited(info: DropInfo) { Log.got.append("exited") }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        _ = info.itemProviders(for: [.text]).first?.loadObject(ofClass: NSString.self) { s, _ in let t = s as? String ?? "?"; DispatchQueue.main.async { Log.got.append("heard " + t) } }; return true
    }
}
struct Root: View {
    @State var names = ["a", "b", "c", "d"]
    @State var chosen: Set<String> = []
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("card").frame(width: 80, height: 40).background(Color.red).draggable(Card(name: "ace"))
                Text("prov").frame(width: 80, height: 40).background(Color.red).onDrag { NSItemProvider(object: "hello" as NSString) }
                Text("cards").frame(width: 80, height: 40).background(Color.green).dropDestination(for: Card.self) { c, at in Log.got.append("card \(c[0].name) \(Int(at.x))"); return true } isTargeted: { if $0 { Log.over += 1 } }
                Text("texts").frame(width: 80, height: 40).background(Color.blue).dropDestination(for: String.self) { s, _ in Log.got.append("text \(s[0])"); return true }
                Text("ears").frame(width: 80, height: 40).background(Color.blue).onDrop(of: [.text], delegate: Ears())
            }
            List(selection: $chosen) { ForEach(names, id: \.self) { Text("row " + $0) }.onMove { from, to in names.move(fromOffsets: from, toOffset: to); Log.names = names } }.frame(height: 200)
            Table(of: Person.self) { TableColumn("Name") { Text($0.name) } } rows: { ForEach([Person(id: 1, name: "Zoe")]) { p in TableRow(p).draggable(p.name) } }.frame(height: 90)
        }.frame(width: 400, height: 330)
    }
}

@MainActor func run() {
    let w = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 330), styleMask: [.titled], backing: .buffered, defer: false), v = NSHostingView(rootView: Root())
    w.contentView = v; w.orderFront(nil); spin()
    func at(_ t: String) -> NSPoint { guard let p = _mwTestPoint(v, t) else { print("FAIL: no \(t)"); exit(1) }; return p }
    func mouse(_ t: NSEventType, _ p: NSPoint, _ keys: NSEventModifierFlags = []) -> NSEvent { NSEvent.mouseEvent(with: t, location: p, modifierFlags: keys, timestamp: 0, windowNumber: w.windowNumber, context: NSNull(), eventNumber: 0, clickCount: 1, pressure: 1) }
    func spin() { for _ in 0..<20 { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }; v.layoutSubtreeIfNeeded(); w.displayIfNeeded() }
    func drag(_ a: NSPoint, _ path: NSPoint...) {
        for p in path { NSApp.post(mouse(.leftMouseDragged, p), atStart: false) }
        NSApp.post(mouse(.leftMouseUp, path.last!), atStart: false)
        w.send(mouse(.leftMouseDown, a)); w.send(mouse(.leftMouseDragged, NSPoint(x: a.x + 6, y: a.y))); spin()
    }
    func expect(_ what: [String], _ line: Int = #line) { if Log.got != what { print("FAIL line \(line): \(Log.got), not \(what)"); exit(1) }; Log.got = [] }
    drag(at("card"), at("cards")); expect(["card ace 40"]); if Log.over != 1 { print("FAIL: over \(Log.over)"); exit(1) }
    drag(at("card"), at("texts")); expect(["text ace"])               // as its name
    drag(at("prov"), at("texts")); expect(["text hello"])
    drag(at("prov"), at("cards")); expect([])                         // not a card
    drag(at("prov"), at("ears"), at("cards"), at("ears")); expect(["entered", "exited", "entered", "heard hello"])
    drag(at("Zoe"), at("texts")); expect(["text Zoe"])
    func names(_ n: String, _ line: Int = #line) { if Log.names.joined() != n { print("FAIL line \(line): \(Log.names), not \(n)"); exit(1) } }
    func below(_ t: String) -> NSPoint { let p = at(t); return NSPoint(x: p.x, y: p.y - 6) }
    drag(at("row a"), below("row c")); names("bcad")
    drag(at("row d"), NSPoint(x: at("row b").x, y: at("row b").y + 6)); names("dbca")
    w.send(mouse(.leftMouseDown, at("row b"))); w.send(mouse(.leftMouseUp, at("row b"))); spin()
    drag(at("row b"), at("cards")); names("dbca")
    w.send(mouse(.leftMouseDown, at("row a"), .command)); w.send(mouse(.leftMouseUp, at("row a"), .command)); spin()
    drag(at("row a"), NSPoint(x: at("row d").x, y: at("row d").y + 6)); names("badc")
    print("DRAGS OK"); exit(0)
}
@main struct Main { @MainActor static func main() { NSApplication.shared.finishLaunching(); run() } }
