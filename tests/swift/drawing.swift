// drawing.swift: Canvas, ImageRenderer, masks and blend modes, checked by the pixels they make; styles written by the program
// (buttons, toggles, progress views); clicks that go through what is transparent; and the other calls newer apps are built with:
// Combine's merge and prepend, NotificationCenter.notifications, measurements, formats, moving in a list. Prints "DRAWING OK".
import SwiftUI
@_spi(ScionTest) import SwiftUI
import AppKit
import Combine
import Charts

struct Marked: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { HStack { Text("mark"); configuration.label } }
}
struct Boxed: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Button { configuration.isOn.toggle() } label: { HStack { Text(configuration.isOn ? "yes" : "no"); configuration.label } }.buttonStyle(.plain) }
}
struct Percent: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View { Text("\(Int((configuration.fractionCompleted ?? 0) * 100)) done") }
}
final class Model: ObservableObject {
    static let shared = Model()
    @Published var taps = 0
    @Published var behind = 0
    @Published var on = false
    @Published var color = Color.red
}
struct Root: View {
    @ObservedObject var model = Model.shared
    var body: some View {
        VStack {
            Button("Press") { model.taps += 1 }.buttonStyle(Marked())
            Toggle("Box", isOn: $model.on).toggleStyle(Boxed())
            ProgressView(value: 0.25).progressViewStyle(Percent())
            ColorPicker("Color", selection: $model.color)
            Text("Under").onTapGesture { model.behind += 1 }.overlay(Color.black.opacity(0).onTapGesture { model.behind += 100 })
            Chart { AreaMark(x: .value("x", 1), yStart: .value("a", 0), yEnd: .value("b", 2), series: .value("s", "one")); AreaMark(x: .value("x", 2), yStart: .value("a", 1), yEnd: .value("b", 3), series: .value("s", "one")) }
                .frame(width: 120, height: 60)
        }
        .padding().frame(width: 300, height: 300)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Task { @MainActor in await Test.run() } } }
    }
}

@MainActor enum Test {
    static var failures = 0
    static func ok(_ c: Bool, _ what: String) { if !c { print("FAIL: \(what)"); failures += 1 } }
    /// red, green, blue, alpha of a pixel of a view (y down)
    static func pixel<V: View>(_ v: V, _ x: Int, _ y: Int) -> [Int] {
        guard let i = ImageRenderer(content: v).cgImage, let c = NSBitmapImageRep(cgImage: i).colorAt(x: x, y: y).usingColorSpace(.deviceRGB) else { return [] }
        return [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent].map { Int(($0 * 255).rounded()) }
    }
    static func run() async {
        let hole = Canvas { g, size in
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 1, green: 0, blue: 0)))
            var h = g
            h.blendMode = .destinationOut
            h.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.black))
        }.frame(width: 20, height: 20)
        ok(pixel(hole, 15, 15) == [255, 0, 0, 255], "a canvas's fill \(pixel(hole, 15, 15))")
        ok(pixel(hole, 4, 4).last == 0, "a hole cut in it \(pixel(hole, 4, 4))")
        let top = Rectangle().fill(Color(red: 0, green: 0, blue: 1)).frame(width: 20, height: 20)
            .mask(VStack(spacing: 0) { Color.black.frame(width: 20, height: 10); Color.clear.frame(width: 20, height: 10) })
        ok(pixel(top, 10, 3) == [0, 0, 255, 255] && pixel(top, 10, 16).last == 0, "a mask \(pixel(top, 10, 3)) \(pixel(top, 10, 16))")
        let r = ImageRenderer(content: Color.red.frame(width: 7, height: 5)); r.scale = 2
        ok(r.cgImage.map { CGImageGetWidth($0) == 14 && CGImageGetHeight($0) == 10 } == true, "an image at 2x")
        ok(Path(CGRect(x: 0, y: 0, width: 4, height: 4)).strokedPath(StrokeStyle(lineWidth: 1)) != Path(), "strokedPath")

        guard let w = NSApplication.shared.windows.first, let v = w.contentView else { print("FAIL: no window"); exit(1) }
        let m = Model.shared
        let ramp = LinearGradient(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)], startPoint: .leading, endPoint: .trailing)
        for (what, v) in [("a gradient", AnyView(Rectangle().fill(ramp))), ("a gradient as any style", AnyView(Rectangle().fill(AnyShapeStyle(ramp)))), ("a gradient view", AnyView(ramp))] {
            let v = v.frame(width: 100, height: 40), l = pixel(v, 3, 20), m = pixel(v, 50, 20), r = pixel(v, 96, 20)
            ok(l[0] > 230 && l[2] < 25 && abs(m[0] - 128) < 12 && abs(m[2] - 128) < 12 && r[2] > 230 && r[0] < 25, "\(what): \(l) \(m) \(r)")
        }
        let blue = Rectangle().fill(Color(red: 0, green: 0, blue: 1).gradient).frame(width: 40, height: 100), high = pixel(blue, 20, 3), low = pixel(blue, 20, 96)
        ok(high[0] > 40 && low[0] < 8 && low[2] > 250, "a color's gradient is lighter at the top: \(high) \(low)")
        func pause() { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        let t = _mwTestDump(v)
        ok(t.contains("\"mark\"") && t.contains("\"25 done\"") && t.contains("\"no\""), "styles of the program's own")
        ok(_mwTestTap(v, "Press") && m.taps == 1, "a button with a style")
        ok(_mwTestTap(v, "Box"), "a toggle with a style"); pause()
        ok(m.on && _mwTestDump(v).contains("\"yes\""), "is on")
        // a real click: the transparent color above lets it through
        if let l = t.split(separator: "\n").first(where: { $0.hasSuffix("\"Under\"") }) {
            let f = l.split(separator: " "), o = f[1].split(separator: ",").compactMap { Double($0) }, s = f[2].split(separator: "x").compactMap { Double($0) }
            let p = v.convert(CGPoint(x: o[0] + s[0] / 2, y: o[1] + s[1] / 2), to: nil)
            for k in [NSEventType.leftMouseDown, .leftMouseUp] {
                NSApplication.shared.send(NSEvent.mouseEvent(with: k, location: p, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: 0, eventNumber: 0, clickCount: 1, pressure: 1))
            }
        }
        ok(m.behind == 1, "a click through a transparent color (\(m.behind))")

        let a = PassthroughSubject<Int, Never>(), b = PassthroughSubject<Int, Never>(), c = PassthroughSubject<Int, Never>()
        var got: [Int] = []
        let k = a.merge(with: b, c).prepend(7, 8).sink { got.append($0) }
        b.send(1); c.send(2); a.send(3); k.cancel(); a.send(4)
        ok(got == [7, 8, 1, 2, 3], "merge and prepend \(got)")

        var list = ["a", "b", "c", "d"]
        list.move(fromOffsets: IndexSet([0, 2]), toOffset: 4)
        ok(list == ["b", "d", "a", "c"], "moving in a list \(list)")
        ok(1234567.formatted() == "1,234,567" && (try? IntegerFormatStyle<Int>().parseStrategy.parse("1,234")) == 1234, "integers")
        ok(Locale(languageCode: "zh", script: "Hans", languageRegion: "CN").identifier == "zh_Hans_CN", "a locale of parts")
        ok(Measurement(value: 3, unit: UnitInformationStorage.gigabytes).converted(to: .megabytes).value == 3000, "a measurement")

        let name = Notification.Name("tick")
        let notes = Task { () -> Int in var n = 0; for await x in NotificationCenter.default.notifications(named: name) { n += x.object as? Int ?? 0; if n >= 3 { break } }; return n }
        try? await Task.sleep(nanoseconds: 200_000_000)
        for i in 1...2 { NotificationCenter.default.post(name: name, object: i) }
        ok(await notes.value == 3, "notifications as a sequence")

        print(failures == 0 ? "DRAWING OK" : "\(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
@main struct DrawingApp: App { var body: some Scene { WindowGroup { Root() } } }
