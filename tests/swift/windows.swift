// windows.swift: alerts and confirmation dialogs with their buttons and fields, openWindow, dismiss in a window, a sheet and a popover,
// onAppear/onDisappear and tasks that end with their view, .onHover, @FocusState, adaptive grids, commands in the standard menus, geometry
// changes. Prints "WINDOWS OK" when everything matches.
import SwiftUI
@_spi(ScionTest) import SwiftUI
import AppKit

final class Model: ObservableObject {
    static let shared = Model()
    @Published var alert = false
    @Published var confirm = false
    @Published var sheet = false
    @Published var popover = false
    @Published var child = true
    @Published var locked = true
    @Published var wide: CGFloat = 320
    @Published var id = 0
    @Published var label = "Sheet one"
    @Published var name = "Ada"
    @Published var second = ""
    var log: [String] = [], open: OpenWindowAction?, dismissWindow: DismissWindowAction?, widths: [Int] = [], focus: ((Int?) -> Void)?, focused: (() -> Int?)?
}
struct Child: View {
    @ObservedObject var m = Model.shared
    var body: some View {
        Text("Child").onAppear { m.log.append("appear") }.onDisappear { m.log.append("disappear") }
            .task(id: m.id) { [id = m.id] in
                m.log.append("start \(id)")
                do { try await Task.sleep(nanoseconds: 60_000_000_000) } catch { m.log.append("cancel \(id)") }
            }
    }
}
struct Dismisser: View {
    let what: String
    @Environment(\.dismiss) var dismiss
    @Environment(\.presentationMode) var mode
    @ObservedObject var m = Model.shared
    var body: some View { VStack { Text(m.label); Button("Close \(what)") { dismiss() }; Button("Old close") { mode.wrappedValue.dismiss() } } }
}
struct Root: View {
    @ObservedObject var m = Model.shared
    @FocusState var field: Int?
    @Environment(\.openWindow) var openWindow
    @Environment(\.dismissWindow) var dismissWindow
    var body: some View {
        VStack(spacing: 4) {
            if m.child { Child() }
            Text("Hover me").onHover { m.log.append("hover \($0)") }
            TextField("First", text: $m.name).focused($field, equals: 1)
            TextField("Second", text: $m.second).focused($field, equals: 2)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))], spacing: 4) { ForEach(0..<7) { Text("cell \($0)") } }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { m.widths.append(Int($0)) }
        }
        .frame(width: m.wide, height: 300)
        .alert("Delete it?", isPresented: $m.alert) {
            TextField("Name", text: $m.name)
            Button("Keep", role: .cancel) { m.log.append("keep") }
            Button("Delete", role: .destructive) { m.log.append("delete \(m.name)") }
        } message: { Text("It cannot be undone.") }
        .confirmationDialog("Export as", isPresented: $m.confirm) { Button("PDF") { m.log.append("pdf") }; Button("PNG") { m.log.append("png") } }
        .sheet(isPresented: $m.sheet) { Dismisser(what: "sheet") }
        .popover(isPresented: $m.popover) { Dismisser(what: "popover") }
        .onAppear {
            m.open = openWindow; m.dismissWindow = dismissWindow; m.focus = { field = $0 }; m.focused = { field }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Test.run() }
        }
    }
}
@main struct WindowsApp: App {
    @ObservedObject var m = Model.shared
    var body: some Scene {
        WindowGroup { Root() }.commands {
            CommandGroup(after: .newItem) { MenuItems() }
            CommandGroup(replacing: .help) { Button("Manual") {} }
            CommandMenu("Tools") { Button("Hammer") {} }
        }
        WindowGroup("Item", for: Int.self) { v in Text("Item \(v.wrappedValue ?? -1)") }
        Window("Log", id: "log") { Dismisser(what: "window") }.defaultSize(width: 420, height: 210)
    }
}
struct MenuItems: View { @ObservedObject var m = Model.shared; var body: some View { Button("Import…") { m.log.append("import") }.keyboardShortcut("i", modifiers: [.command, .shift]).disabled(m.locked) } }

enum Test {
    static var failures: [String] = []
    static func ok(_ c: Bool, _ what: String) { if !c { print("FAIL: \(what)"); failures.append(what) } }
    static func pause(_ s: Double = 0.2) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func until(_ f: () -> Bool) { for _ in 0..<30 where !f() { pause(0.1) } }
    static func buttons(_ v: NSView) -> [NSButton] { v.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons($0) } }
    /// shows a dialog and presses a button of it; what its buttons say
    static func dialog(_ press: String, _ show: () -> Void) -> [String] {
        var titles: [String] = []
        let t = Timer(timeInterval: 0.4, repeats: false) { _ in
            guard let c = NSApplication.shared.modalWindow?.contentView else { return ok(false, "a dialog for \(press)") }
            let b = buttons(c); titles = b.map(\.title)
            if let f = c.subviews.flatMap(\.subviews).compactMap({ $0 as? NSTextField }).first(where: { $0.stringValue == "Ada" }) {
                titles.append("field"); f.stringValue = "Eve"; NotificationCenter.default.post(name: NSNotification.Name("NSControlTextDidChangeNotification"), object: f)
            }
            b.first { $0.title == press }?.performClick(nil)
        }
        RunLoop.main.add(t, forMode: .common); show(); pause(0.8)
        return titles
    }
    static func windows() -> [NSWindow] { NSApplication.shared.windows.filter(\.isVisible) }
    static func run() {
        let m = Model.shared
        ok(windows().count == 1, "only the first scene opens at launch (\(windows().count))")
        guard let w = windows().first, let v = w.contentView else { exit(1) }

        var t = dialog("Delete") { m.alert = true }
        ok(t == ["Delete", "Keep", "field"] && m.log.last == "delete Eve" && !m.alert, "an alert's buttons and field: \(t) \(m.log.last ?? "")")
        t = dialog("Keep") { m.alert = true }; ok(m.log.last == "keep", "its Cancel: \(m.log.last ?? "")")
        t = dialog("PNG") { m.confirm = true }; ok(t == ["PDF", "PNG", "Cancel"] && m.log.last == "png", "a confirmation: \(t) \(m.log.last ?? "")")

        until { m.log.contains("start 0") }; m.log = []
        m.id = 1; until { m.log.contains("cancel 0") && m.log.contains("start 1") }; ok(m.log.contains("cancel 0") && m.log.contains("start 1"), "a new id cancels the task: \(m.log)")
        m.log = []; m.child = false; until { m.log.count == 2 }; ok(Set(m.log) == ["disappear", "cancel 1"], "a view that goes: \(m.log)")
        m.log = []; m.child = true; until { m.log.count == 2 }; ok(Set(m.log) == ["appear", "start 1"], "and comes back: \(m.log)")

        m.sheet = true; until { w.attachedSheet != nil }
        if let s = w.attachedSheet?.contentView {
            m.label = "Sheet two"; pause(); ok(_mwTestDump(s).contains("Sheet two"), "a sheet follows its state")
            ok(_mwTestTap(s, "Close sheet"), "its button"); until { !m.sheet }; pause(); ok(!m.sheet && w.attachedSheet == nil, "dismiss() closes a sheet")
        } else { ok(false, "a sheet") }
        m.sheet = true; until { w.attachedSheet != nil }
        if let s = w.attachedSheet?.contentView { _ = _mwTestTap(s, "Old close"); until { !m.sheet }; ok(!m.sheet, "presentationMode closes it too") }
        pause()
        m.popover = true; until { windows().count == 2 }; pause()
        if let p = windows().first(where: { $0 !== w })?.contentView { _ = _mwTestTap(p, "Close popover"); until { !m.popover && windows().count == 1 }; ok(!m.popover && windows().count == 1, "dismiss() closes a popover") } else { ok(false, "a popover") }

        m.open?(id: "log"); m.open?(id: "log"); pause()
        let log = windows().filter { $0.title == "Log" }; ok(log.count == 1 && (log.first?.contentView?.frame.width ?? 0) >= 420, "openWindow(id:): \(log.count) \(log.first?.frame ?? .zero)")
        if let c = log.first?.contentView { _ = _mwTestTap(c, "Close window"); pause(); ok(!log[0].isVisible, "dismiss() closes a window") }
        m.open?(id: "log"); pause(); m.dismissWindow?(id: "log"); pause(); ok(!windows().contains { $0.title == "Log" }, "dismissWindow(id:)")
        m.open?(value: 7); m.open?(value: 8); m.open?(value: 7); pause()
        let items = windows().filter { $0.title == "Item" }; ok(items.count == 2 && items.contains { _mwTestDump($0.contentView!).contains("Item 7") }, "openWindow(value:): \(items.count)")
        for i in items { i.close() }; w.makeKeyAndOrderFront(nil); pause()

        m.log = []
        func move(_ p: CGPoint) { w.send(NSEvent.mouseEvent(with: .mouseMoved, location: p, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: NSNull(), eventNumber: 0, clickCount: 0, pressure: 0)) }
        if let p = _mwTestPoint(v, "Hover me") { move(p); move(CGPoint(x: p.x + 1, y: p.y)); move(CGPoint(x: 2, y: 2)); ok(m.log == ["hover true", "hover false"], "onHover: \(m.log)") }

        m.focus?(2); pause(); ok((w.firstResponder as? NSView)?.superview != nil && m.focused?() == 2, "@FocusState gives the focus: \(String(describing: w.firstResponder))")
        let fields = { (v: NSView) -> [NSTextField] in var o: [NSTextField] = []; func f(_ v: NSView) { if let t = v as? NSTextField { o.append(t) }; v.subviews.forEach(f) }; f(v); return o }(v)
        ok(fields.count == 2 && fields[1].currentEditor() != nil, "the second field is edited")
        w.makeFirstResponder(fields[0]); pause(); ok(m.focused?() == 1, "and hears of it: \(String(describing: m.focused?()))")
        m.focus?(nil); pause(); ok(fields[0].currentEditor() == nil && m.focused?() == Int?.none, "and takes it away")

        func columns() -> Int { Set(_mwTestDump(v).split(separator: "\n").filter { $0.contains("\"cell ") }.map { $0.split(separator: " ")[1].split(separator: ",")[1] }).count }
        ok(columns() == 2, "320 points hold 4 columns of 60, so 7 cells are 2 lines (\(columns()))")
        m.wide = 150; pause(); ok(columns() == 4, "150 hold 2 (\(columns()) lines)"); ok(m.widths.first == 320 && m.widths.last == 150, "onGeometryChange: \(m.widths)")

        let menus = NSApplication.shared.mainMenu?.items ?? [], file = menus.first { $0.title == "File" }?.submenu
        ok(menus.map(\.title).filter { !$0.isEmpty } == ["File", "Tools", "Help"], "menus: \(menus.map(\.title))")
        ok(file?.items.map(\.title) == ["Import…"] && file?.items[0].isEnabled == false, "a command in File")
        m.locked = false; pause(); ok(file?.items.first?.isEnabled == true && file?.items.count == 1 && file?.items[0].keyEquivalentModifierMask == [.command, .shift], "that follows its state")

        print(failures.isEmpty ? "WINDOWS OK" : "WINDOWS: \(failures.count) FAILURES"); fflush(stdout)
        exit(failures.isEmpty ? 0 : 1)
    }
}
