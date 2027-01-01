// behaviors.swift: what modifiers do beyond how a view looks: text that can be chosen and copied, commands of the menus, the Delete key, the modifier keys,
// spacing and slant of letters, digits of one width, variants of symbols, margins and anchors of scroll views, and radio buttons in a row. Prints "BEHAVIORS OK".
import SwiftUI
@_spi(ScionTest) import SwiftUI
import AppKit

final class Log { nonisolated(unsafe) static var got: [String] = []; nonisolated(unsafe) static var more: (() -> Void)? }
struct Root: View {
    @State var lines = 30
    @State var pick = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("choose me").textSelection(.enabled)
            Text("iiii").font(.title); Text("iiii").font(.title).kerning(5)
            Text("1111").font(.title).monospacedDigit(); Text("8888").font(.title).monospacedDigit()
            Image(systemName: "star").symbolVariant(.fill)
            Picker("", selection: $pick) { Text("one").tag(0); Text("two").tag(1) }.pickerStyle(.radioGroup).horizontalRadioGroupLayout().labelsHidden()
            HStack {
                ScrollView { VStack { ForEach(0..<lines, id: \.self) { Text("end \($0)") } } }.defaultScrollAnchor(.bottom).frame(width: 90, height: 80)
                ScrollView { Text("inset") }.contentMargins(.leading, 20).contentMargins(.top, 15).frame(width: 90, height: 80)
                ScrollView { VStack { ForEach(0..<30, id: \.self) { Text("still \($0)") } } }.scrollDisabled(true).frame(width: 90, height: 80)
            }
        }
        .frame(width: 400, height: 340)
        .onDeleteCommand { Log.got.append("delete") }
        .onCommand(#selector(NSText.selectAll(_:))) { Log.got.append("all") }
        .copyable(["x", "y"])
        .onModifierKeysChanged(mask: .option, initial: false) { old, new in Log.got.append("keys \(old.contains(.option)) \(new.contains(.option))") }
        .onAppear { Log.more = { lines = 40 } }
    }
}
@MainActor func run() {
    let w = NSWindow(contentRect: NSRect(x: 50, y: 50, width: 400, height: 340), styleMask: [.titled], backing: .buffered, defer: false), v = NSHostingView(rootView: Root())
    w.contentView = v; w.makeKeyAndOrderFront(nil)
    func spin() { for _ in 0..<20 { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }; v.layoutSubtreeIfNeeded(); w.displayIfNeeded() }
    func check(_ ok: Bool, _ line: Int = #line) { if !ok { print("FAIL line \(line): \(Log.got)\n\(_mwTestDump(v))"); exit(1) } }
    spin()
    func lines(_ t: String) -> [[Double]] { _mwTestDump(v).split(separator: "\n").filter { $0.contains("\"\(t)\"") }.map { l in l.split(whereSeparator: { " ,x".contains($0) }).compactMap { Double($0) } } }   // x, y, width, height
    func key(_ c: String, _ code: UInt16, _ t: NSEventType = .keyDown, _ f: NSEventModifierFlags = []) { NSApp.send(NSEvent.keyEvent(with: t, location: .zero, modifierFlags: f, timestamp: 0, windowNumber: w.windowNumber, context: 0, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code)); spin() }
    // letters
    let i = lines("iiii"), one = lines("1111")[0], eight = lines("8888")[0]
    check(i.count == 2 && abs(i[1][2] - i[0][2] - 20) <= 2); check(one[2] == eight[2])
    // scrolling: it begins at the end and stays there as it grows
    func at(_ t: String) -> Double? { lines(t).first?[1] }
    check(at("end 29")! < 330 && at("end 29")! > 200); Log.more!(); spin(); check(at("end 39")! < 330 && at("end 39")! > 200)
    check(abs(at("inset")! - at("still 0")! - 15) <= 1)   // the margin
    check(lines("one")[0][1] == lines("two")[0][1])
    // commands: menus, keys
    check(NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)); check(Log.got == ["all"]); Log.got = []
    check(NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)); check(NSPasteboard.general.string(forType: "public.utf8-plain-text") == "x\ny")
    key("\u{7f}", 51); check(Log.got == ["delete"]); Log.got = []
    key("", 58, .flagsChanged, .option); key("", 56, .flagsChanged, [.option, .shift]); key("", 58, .flagsChanged, []); check(Log.got == ["keys false true", "keys true false"])
    // text that is chosen
    func views(_ x: NSView) -> [NSView] { [x] + x.subviews.flatMap(views) }
    guard let t = views(v).compactMap({ $0 as? NSTextView }).first else { return check(false) }
    check(t.string == "choose me" && !t.isEditable && t.frame.height > 10); w.makeFirstResponder(t); t.setSelectedRange(NSRange(location: 7, length: 2), affinity: .downstream, stillSelecting: false)
    check(NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)); check(NSPasteboard.general.string(forType: "public.utf8-plain-text") == "me")
    print("BEHAVIORS OK"); exit(0)
}
@main struct Main { @MainActor static func main() { NSApplication.shared.finishLaunching(); run() } }
