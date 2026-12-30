// desktop.swift: the desktop-app APIs real apps use (PureMac): a split view, a disclosure group, a view that fits,
// a stepper, a gradient, a progress view with a label, formatted text, task(id:), the inlinable offset, aspect ratio
// and safe area modifiers, the color scheme, a file dropped on a view, a file document, and the accepted-but-inert commands, styles and environment values.
// Prints "DESKTOP OK" when everything matches.
import SwiftUI
@_spi(ScionTest) import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class Model: ObservableObject {
    static let shared = Model()
    @Published var count = 1
    @Published var id = 0
    @Published var forced: ColorScheme?
    @Published var rows: Set<String> = []
    @Published var open = true
    var said: [String] = []
    var runs: [Int] = [], dropped = "", url: URL?, link: URL?
}

struct Doc: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text = "hi"
    init() {}
    init(configuration: ReadConfiguration) throws { text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}

struct Leaf: Identifiable { let id: String; var kids: [Leaf]? = nil }

/// right clicks, several rows chosen, a section that folds and a tree of data
struct Lists: View {
    @ObservedObject var m = Model.shared
    var body: some View {
        VStack {
            Text("Plain").contextMenu { Button("Copy it") { m.said.append("copy") }; Divider(); Menu("More things") { Button("Deep") {} } }
            List(selection: $m.rows) {
                Section(isExpanded: $m.open) { ForEach(["Ana", "Berta", "Carla"], id: \.self) { Text($0) } } header: { Text("People") }
            }
            .contextMenu(forSelectionType: String.self) { s in Button("Remove \(s.sorted().joined(separator: "+"))") { m.said.append("remove \(s.count)") } } primaryAction: { m.said.append("open \($0.sorted().joined())") }
            .frame(height: 140)
            OutlineGroup([Leaf(id: "Fruit", kids: [Leaf(id: "Apple")]), Leaf(id: "Bread")], children: \.kids) { Text($0.id) }
        }.frame(width: 300, height: 300)
    }
}

struct Root: View {
    @ObservedObject var m = Model.shared
    @State var exporting = false
    @AccessibilityFocusState var a11y: Bool
    @Environment(\.controlActiveState) var active
    @Environment(\.colorScheme) var scheme
    var body: some View {
        VStack(spacing: 4) {
            HSplitView { Text("Left"); Text("Right") }.frame(height: 30)
            DisclosureGroup("More") { Text("Hidden") }
            ViewThatFits { Text("Wide choice"); Text("Narrow") }
            Stepper("Count \(m.count)", value: $m.count, in: 0...3)
            LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom).frame(width: 40, height: 10)
            ProgressView(value: 0.25) { Text("Cleaning") }
            Text(0.5, format: .number)
            Image(systemName: "star").accessibilityLabel("Favourite")
            Text("Secret").accessibilityHidden(true)
            Text("Moved").offset(x: 3).aspectRatio(contentMode: .fit).ignoresSafeArea()
            Text("Active \(active == .key ? "key" : "other")").accessibilityFocused($a11y).textSelection(.enabled)
        }
        .frame(width: 360, height: 400)
        .task(id: m.id) { m.runs.append(m.id) }
        .tint(Color.green)
        .tableStyle(.inset)
        .onMoveCommand { _ in }
        .onExitCommand {}
        .fileExporter(isPresented: $exporting, document: Doc(), contentType: .plainText) { _ in }
        .overlay(alignment: .bottomTrailing) {
            Text(scheme == .dark ? "is dark" : "is light").frame(width: 80, height: 40).background(Color(nsColor: .textBackgroundColor))
                .onDrop(of: [.fileURL], isTargeted: nil) { p, at in m.dropped = "\(p.count) at \(Int(at.x)),\(Int(at.y))"; _ = p[0].loadObject(ofClass: URL.self) { u, _ in m.url = u }; return true }
        }
        .preferredColorScheme(m.forced)
        .onOpenURL { m.link = $0 }
        .onAppear { if ProcessInfo.processInfo.environment["SCION_ACCESS_KEEP"] == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Test.run() } } }
    }
}

/// a view that lays out its children itself, with something between them
struct Between: _VariadicView_MultiViewRoot {
    @ViewBuilder func body(children: _VariadicView.Children) -> some View {
        ForEach(children) { c in c; if c.id != children.last?.id { Text("then \(c.id(as: String.self) ?? "?")") } }
    }
}
struct Newer: View {
    @State var pick = "b"
    var body: some View {
        VStack {
            _VariadicView.Tree(Between()) { ForEach(["x", "y"], id: \.self) { Text("item \($0)") } }
            Picker("P", selection: $pick) { Text("first").tag(Optional("a")); Text("second").tag(Optional("b")) }   // (as newer SDKs write .tag)
            Text("seen").badge(3)
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 8) { Text("on glass").padding().glassEffect(.regular.tint(.blue).interactive(), in: RoundedRectangle(cornerRadius: 8)); Text("clear glass").glassEffect(.clear) }
                Button("glass button") {}.buttonStyle(.glass)
                Button("main glass button") {}.buttonStyle(.glassProminent)
            }
        }
    }
}
@main struct DesktopApp: App {
    var body: some Scene { WindowGroup { Root() }.windowToolbarStyle(.unified) }
}

enum Test {
    static var failures: [String] = []
    static func ok(_ c: Bool, _ what: String) { if !c { print("FAIL: \(what)"); failures.append(what) } }
    static func pause(_ s: Double = 0.2) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func line(_ tree: String, _ text: String) -> Int? { tree.split(separator: "\n").firstIndex { $0.hasSuffix("\"\(text)\"") } }
    static func x(_ tree: String, _ text: String) -> Int {
        guard let i = line(tree, text) else { return -999 }
        let parts = tree.split(separator: "\n")[i].split(separator: " ").filter { !$0.isEmpty }
        return Int(parts[1].split(separator: ",")[0]) ?? -999
    }
    static func run() {
        let m = Model.shared
        guard let w = NSApplication.shared.windows.first, let v = w.contentView else { print("FAIL: no window"); exit(1) }
        var t = _mwTestDump(v)
        if ProcessInfo.processInfo.environment["SCION_SWIFTUI_DUMP"] != nil { print(t) }
        for s in ["Left", "Right", "More", "Wide choice", "Count 1", "Cleaning", "0.5", "Moved", "Active key"] { ok(line(t, s) != nil, "\(s) shows") }
        ok(x(t, "Left") < x(t, "Right"), "split panes side by side")
        ok(line(t, "Hidden") == nil, "a disclosure group starts collapsed")
        ok(line(t, "Narrow") == nil, "a view that fits shows one choice")
        ok(m.runs == [0], "task(id:) runs once (\(m.runs))")

        ok(_mwTestTap(v, "More"), "press the disclosure group")
        pause()
        ok(_mwTestTap(v, "Increment"), "press +")
        pause()
        t = _mwTestDump(v)
        ok(line(t, "Hidden") != nil, "an expanded disclosure group shows its content")
        ok(m.count == 2 && line(t, "Count 2") != nil, "the stepper increments (\(m.count))")
        for _ in 0..<3 { _ = _mwTestTap(v, "Increment"); pause(0.1) }
        ok(m.count == 3, "the stepper stops at its upper bound (\(m.count))")

        m.id = 5
        for _ in 0..<20 where m.runs.count < 2 { pause(0.1) }   /* the task starts asynchronously: up to 2 s on a busy runner */
        ok(m.runs == [0, 5], "task(id:) runs again when the id changes (\(m.runs))")

        // the color scheme an app asks for, and files dropped on a view
        typealias UI = @convention(c) (UInt64, UInt64, UInt64, UInt64, UInt64, UInt64) -> Int64
        let ui = unsafeBitCast(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_scion_ui"), to: UI.self)
        for (s, dark) in [(ColorScheme.light, false), (.dark, true), (.light, false)] {
            m.forced = s; pause(0.3); t = _mwTestDump(v)
            ok(line(t, dark ? "is dark" : "is light") != nil && w.effectiveAppearance.name.contains("Dark") == dark, "preferredColorScheme \(s)")
        }
        let scale = w.backingScaleFactor, b = v.bounds
        "/tmp/a b.txt".withCString { p in _ = ui(25, 12, UInt64(w.windowNumber), UInt64(UInt(bitPattern: p)), UInt64((b.width - 70) * scale), UInt64((b.height - 30) * scale)) }
        for _ in 0..<20 where m.url == nil { pause(0.1) }
        ok(m.dropped == "1 at 10,10" && m.url?.path == "/tmp/a b.txt", "a file dropped on a view (\(m.dropped), \(m.url?.path ?? "none"))")
        NotificationCenter.default.post(name: NSNotification.Name("_MWOpenURLs"), object: [URL(string: "myapp://x")!])   // (what AppKit does)
        ok(m.link?.absoluteString == "myapp://x", "onOpenURL")

        let lw = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 300, height: 300), styleMask: [.titled], backing: .buffered, defer: false), lv = NSHostingView(rootView: Lists())
        lw.contentView = lv; lw.makeKeyAndOrderFront(nil); pause()
        func click(_ text: String, _ keys: NSEventModifierFlags = [], count: Int = 1) {
            guard let p = _mwTestPoint(lv, text) else { return ok(false, "\(text) is on screen") }
            for t in [NSEventType.leftMouseDown, .leftMouseUp] {
                lw.send(NSEvent.mouseEvent(with: t, location: p, modifierFlags: keys, timestamp: 0, windowNumber: lw.windowNumber, context: 0, eventNumber: 0, clickCount: count, pressure: 1))
            }
            pause()
        }
        var menu = _mwTestContextMenu(lv, "Plain", choose: "Copy it")
        ok(menu == ["Copy it", "", "More things"] && m.said == ["copy"], "a view's context menu (\(menu), \(m.said))")
        click("Ana"); click("Carla", .command); ok(m.rows == ["Ana", "Carla"], "a command click adds a row (\(m.rows))")
        menu = _mwTestContextMenu(lv, "Carla", choose: "Remove Ana+Carla"); ok(m.said.last == "remove 2", "the menu of the chosen rows (\(menu))")
        menu = _mwTestContextMenu(lv, "Berta"); ok(menu == ["Remove Berta"] && m.rows == ["Berta"], "a right click chooses the row first (\(menu))")
        click("Ana"); click("Carla", .shift); ok(m.rows.count == 3, "a shift click chooses the rows in between (\(m.rows))")
        click("Ana"); click("Ana", count: 2); ok(m.said.last == "open Ana", "a double click does the primary action (\(m.said))")
        click("People"); ok(!m.open && _mwTestPoint(lv, "Ana") == nil, "a click on its header folds a section")
        ok(_mwTestPoint(lv, "Apple") == nil && _mwTestPoint(lv, "Bread") != nil, "a tree starts folded"); click("Fruit"); ok(_mwTestPoint(lv, "Apple") != nil, "and opens")
        lw.orderOut(nil)

        let nw = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 300, height: 300), styleMask: [.titled], backing: .buffered, defer: false), nv = NSHostingView(rootView: Newer())
        nw.contentView = nv; nw.makeKeyAndOrderFront(nil); pause(); let nt = _mwTestDump(nv)
        ok(nt.contains("then x") && !nt.contains("then y") && nt.contains("item y"), "a view's children one by one"); ok(nt.contains("second"), "a picker whose tags are optionals"); ok(["on glass", "clear glass", "glass button", "main glass button"].allSatisfy(nt.contains), "glass"); ok(nt.contains("\"3\""), "badge")
        nw.orderOut(nil)

        let doc = Doc()
        let wrapper = try? doc.fileWrapper(configuration: FileDocumentWriteConfiguration._test)
        ok(wrapper?.regularFileContents == Data("hi".utf8), "a file document writes its wrapper")
        ok(Doc.writableContentTypes == [.plainText], "writable types default to the readable ones")
        ok(Gradient(colors: [.red, .green, .blue]).stops.map(\.location) == [0, 0.5, 1], "gradient stops are spread evenly")

        print(failures.isEmpty ? "DESKTOP OK" : "DESKTOP: \(failures.count) FAILURES: \(failures.joined(separator: "; "))")
        fflush(stdout)
        exit(failures.isEmpty ? 0 : 1)
    }
}
