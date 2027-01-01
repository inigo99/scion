// effects.swift: what is done to a view as a whole (shadow, blur, opacity, zIndex), shapes that draw from 0, 0, charts of bars and sectors,
// a table sorted by a click on a title, panes whose divider is dragged, and label styles of the app's own. Prints "EFFECTS OK".
import SwiftUI
@_spi(ScionTest) import SwiftUI
import Charts
import AppKit

struct Corner: Shape { func path(in rect: CGRect) -> Path { var p = Path(); p.addRect(CGRect(x: 0, y: 0, width: 10, height: 10)); return p } }
struct Loud: LabelStyle { func makeBody(configuration: Configuration) -> some View { HStack { configuration.title; Text("loud"); configuration.icon } } }
struct Person: Identifiable { let id: Int, name: String, age: Int }
struct Sale: Identifiable { let id: Int, month: String, kind: String, amount: Double }
let sales = [Sale(id: 1, month: "Jan", kind: "A", amount: 2), Sale(id: 2, month: "Jan", kind: "B", amount: 4), Sale(id: 3, month: "Feb", kind: "A", amount: 6)]

struct Effects: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.white
            Corner().fill(Color.red).frame(width: 20, height: 20).offset(x: 50, y: 10)
            Color.blue.frame(width: 20, height: 20).shadow(color: .black, radius: 3, x: 0, y: 20).offset(x: 10, y: 50)
            ZStack { Color.red.zIndex(1); Color.green }.frame(width: 20, height: 20).offset(x: 50, y: 50)
            ZStack { Color.red; Color.green }.frame(width: 20, height: 20).opacity(0.5).offset(x: 90, y: 50)
            Color.black.frame(width: 20, height: 20).blur(radius: 4).offset(x: 140, y: 50)
        }.frame(width: 200, height: 120)
    }
}
struct Root: View {
    @State var order = [KeyPathComparator(\Person.name)]
    @State var people = [Person(id: 1, name: "Ann", age: 41), Person(id: 2, name: "Max", age: 25), Person(id: 3, name: "Zoe", age: 30)]
    var body: some View {
        VStack(spacing: 0) {
            HSplitView {
                Table(people, sortOrder: $order) { TableColumn("Name", value: \.name) { Text($0.name) }; TableColumn("Age", value: \.age) { Text("\($0.age)") } }
                    .onChange(of: order) { people.sort(using: $0) }
                Text("right").frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(height: 160)
            HStack {
                Chart(sales) { BarMark(x: .value("M", $0.month), y: .value("V", $0.amount)).foregroundStyle(by: .value("K", $0.kind)) }
                Chart(sales) { BarMark(x: .value("V", $0.amount), y: .value("M", $0.month)).annotation { Text("note") } }
                Chart(sales) { SectorMark(angle: .value("V", $0.amount), innerRadius: .ratio(0.5)) }
            }.frame(height: 140)
            Label("Words", systemImage: "star").labelStyle(Loud()).frame(height: 40)
        }
        .frame(width: 600, height: 340)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Test.run() } }
    }
}
@main struct EffectsApp: App { var body: some Scene { WindowGroup { Root() } } }

@MainActor enum Test {
    static var failures: [String] = []
    static func ok(_ c: Bool, _ what: String) { if !c { print("FAIL: \(what)"); failures.append(what) } }
    static func frame(_ tree: String, _ text: String) -> CGRect {
        guard let l = tree.split(separator: "\n").first(where: { $0.hasSuffix("\"\(text)\"") }) else { return CGRect(x: -999, y: -999, width: 0, height: 0) }
        let parts = l.split(separator: " ").filter { !$0.isEmpty }, xy = parts[1].split(separator: ",").compactMap { Double($0) }, wh = parts[2].split(separator: "x").compactMap { Double($0) }
        return xy.count == 2 && wh.count == 2 ? CGRect(x: xy[0], y: xy[1], width: wh[0], height: wh[1]) : CGRect(x: -999, y: -999, width: 0, height: 0)
    }
    static func mouse(_ v: NSView, _ t: NSEventType, _ p: CGPoint) {
        v.window!.send(NSEvent.mouseEvent(with: t, location: v.convert(p, to: nil), modifierFlags: [], timestamp: 0, windowNumber: v.window!.windowNumber, context: 0, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    static func run() {
        let host = NSHostingView(rootView: Effects()); host.frame = NSRect(x: 0, y: 0, width: 200, height: 120)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds); host.cacheDisplay(in: host.bounds, to: rep)
        let f = rep.pixelsWide / 200
        func color(_ x: Int, _ y: Int) -> (r: CGFloat, g: CGFloat, b: CGFloat) { let c = rep.colorAt(x: x * f, y: y * f); return (c.redComponent, c.greenComponent, c.blueComponent) }
        ok(color(55, 15).b < 0.5 && color(55, 15).r > 0.8, "a shape that draws from 0, 0 is where its view is"); ok(color(5, 5).b > 0.9, "and not at the window's corner")
        ok(color(20, 60).b > 0.8 && color(20, 60).r < 0.3, "the view over its shadow"); ok(color(20, 82).r < 0.2, "a shadow below"); ok(color(20, 45).r > 0.9, "and not above")
        ok(color(60, 60).r > 0.8 && color(60, 60).g < 0.5, "zIndex puts the first one in front")
        ok(color(100, 60).g > 0.8 && abs(color(100, 60).r - color(100, 60).b) < 0.12, "half transparent as one picture: no red in the green")
        ok(color(150, 60).r < 0.3 && color(139, 60).r > 0.3 && color(139, 60).r < 0.95, "a blurred edge")
        guard let v = NSApplication.shared.windows.first?.contentView else { print("FAIL: no window"); exit(1) }
        var t = _mwTestDump(v)
        if ProcessInfo.processInfo.environment["SCION_SWIFTUI_DUMP"] != nil { print(t) }
        ok(frame(t, "loud").minX > frame(t, "Words").minX, "a label style of the app's own")
        ok(frame(t, "A").minX > -1 && frame(t, "B").minX > frame(t, "A").minX, "a legend"); ok(frame(t, "note").minX > 200, "annotations"); ok(t.contains("\"8\"") || t.contains("\"6\""), "values of the stacked bars")
        let age = frame(t, "Age")
        mouse(v, .leftMouseDown, CGPoint(x: age.midX, y: age.midY)); mouse(v, .leftMouseUp, CGPoint(x: age.midX, y: age.midY))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            t = _mwTestDump(v); ok(frame(t, "Max").minY < frame(t, "Zoe").minY && frame(t, "Zoe").minY < frame(t, "Ann").minY, "a click on Age sorts by age")
            let r = frame(t, "right"), edge = r.midX - (600 - r.midX)
            mouse(v, .leftMouseDown, CGPoint(x: edge, y: 100)); mouse(v, .leftMouseDragged, CGPoint(x: edge - 80, y: 100)); mouse(v, .leftMouseUp, CGPoint(x: edge - 80, y: 100))
            t = _mwTestDump(v); ok(abs(frame(t, "right").midX - r.midX + 40) < 3, "the divider is dragged (\(r.midX) -> \(frame(t, "right").midX))")
            print(failures.isEmpty ? "EFFECTS OK" : "EFFECTS: \(failures.count) FAILURES"); fflush(stdout); exit(failures.isEmpty ? 0 : 1)
        }
    }
}
