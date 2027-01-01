// The desktop-app APIs of macOS 11-14 that real apps use (PureMac 3.4): split views, disclosure groups, views that
// fit, file documents and exporting, gradients, steppers, table and toolbar styles, commands, accessibility focus,
// window actions and the environment values that go with them.
import Foundation
import AppKit
import CoreTransferable
import UniformTypeIdentifiers

// MARK: - containers

public struct HSplitView<Content>: View where Content: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public typealias Body = Never
    public var body: Never { _primitive("HSplitView") }
}
extension HSplitView: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        var nodes: [_MWNode] = []
        for (i, n) in _mwResolve(content, c).enumerated() { if i > 0 { nodes.append(_MWDividerNode()) }; nodes.append(n) }
        return [_MWSplitNode(c, .horizontal, nodes)]
    }
}

public struct DisclosureGroup<Label, Content>: View where Label: View, Content: View {
    let label: Label
    let content: () -> Content
    let isExpanded: Binding<Bool>?
    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label(); self.content = content; isExpanded = nil
    }
    public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label(); self.content = content; self.isExpanded = isExpanded
    }
    public typealias Body = Never
    public var body: Never { _primitive("DisclosureGroup") }
}
extension DisclosureGroup where Label == Text {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(titleKey) } }
    public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleKey) }
    }
    @_disfavoredOverload public init<S>(_ label: S, @ViewBuilder content: @escaping () -> Content) where S: StringProtocol { self.init(content: content) { Text(label) } }
    @_disfavoredOverload public init<S>(_ label: S, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) where S: StringProtocol {
        self.init(isExpanded: isExpanded, content: content) { Text(label) }
    }
}
extension DisclosureGroup: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let shown: Binding<Bool>
        if let b = isExpanded { shown = b } else {   // collapsed until clicked, kept across updates
            let k = c.path + "#expanded"
            let loc = c.host.store[k] as? _MWStoredLocation<Bool> ?? _MWStoredLocation(false, host: c.host)
            c.host.store[k] = loc
            shown = Binding(get: { loc.get() }, set: { loc.set($0, transaction: Transaction()) })
        }
        if let f = c.env._mwDisclosureStyle { return f(.init(label: .init(part: _MWPart(label, "l")), content: .init(part: _MWPart(content(), "c")), isExpanded: shown), c) }
        let header = Button { shown.wrappedValue.toggle() } label: {
            HStack(spacing: 4) { Text(verbatim: shown.wrappedValue ? "▾" : "▸").foregroundColor(.secondary); label }
        }.buttonStyle(.plain)
        if !shown.wrappedValue { return _mwResolve(header, c) }
        return _mwResolve(VStack(alignment: .leading, spacing: 4) { header; content().padding(.leading, 16) }, c)
    }
}

@frozen public struct ViewThatFits<Content>: View where Content: View {
    @usableFromInline internal var _tree: _VariadicView.Tree<_SizeFittingRoot, Content>
    @inlinable public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {
        _tree = .init(root: _SizeFittingRoot(axes: axes), content: content())
    }
    public typealias Body = Never
    public var body: Never { _primitive("ViewThatFits") }
}
@frozen public struct _SizeFittingRoot: _VariadicView_UnaryViewRoot {
    @usableFromInline internal var axes: Axis.Set
    @inlinable internal init(axes: Axis.Set) { self.axes = axes }
    public typealias Body = Never
}
/// ponytail: always the first choice, which is the one meant for the most room
extension ViewThatFits: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] { Array(_mwResolve(_tree.content, c).prefix(1)) }
}

// MARK: - steppers

public struct Stepper<Label>: View where Label: View {
    let label: Label
    let increment: (() -> Void)?, decrement: (() -> Void)?
    var field: Binding<String>? = nil
    public typealias Body = Never
    public var body: Never { _primitive("Stepper") }
}
extension Stepper {
    @_disfavoredOverload public init(onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                     @ViewBuilder label: () -> Label) {
        self.label = label(); increment = onIncrement; decrement = onDecrement
    }
    @_alwaysEmitIntoClient public init(@ViewBuilder label: () -> Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?,
                                       onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.init(onIncrement: onIncrement, onDecrement: onDecrement, onEditingChanged: onEditingChanged, label: label)
    }
    @_disfavoredOverload public init<V>(value: Binding<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        @ViewBuilder label: () -> Label) where V: Strideable {
        self.init(onIncrement: { value.wrappedValue = value.wrappedValue.advanced(by: step) },
                  onDecrement: { value.wrappedValue = value.wrappedValue.advanced(by: -step) }, label: label)
    }
    @_disfavoredOverload public init<V>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        @ViewBuilder label: () -> Label) where V: Strideable {
        self.init(onIncrement: { value.wrappedValue = Swift.min(value.wrappedValue.advanced(by: step), bounds.upperBound) },
                  onDecrement: { value.wrappedValue = Swift.max(value.wrappedValue.advanced(by: -step), bounds.lowerBound) }, label: label)
    }
}
extension Stepper {   // with a field, whose text is the value in the format
    init<F>(_ value: Binding<F.FormatInput>, _ format: F, _ label: Label, _ move: @escaping (Bool) -> Void) where F: ParseableFormatStyle, F.FormatOutput == String {
        self.label = label; increment = { move(true) }; decrement = { move(false) }; field = _mwFormatted(value, format)
    }
    public init<F>(value: Binding<F.FormatInput>, in bounds: ClosedRange<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where F: ParseableFormatStyle, F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(value, format, label()) { up in value.wrappedValue = Swift.min(Swift.max(value.wrappedValue.advanced(by: up ? step : -step), bounds.lowerBound), bounds.upperBound); onEditingChanged(false) }
    }
    public init<F>(value: Binding<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where F: ParseableFormatStyle, F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(value, format, label()) { up in value.wrappedValue = value.wrappedValue.advanced(by: up ? step : -step); onEditingChanged(false) }
    }
}
extension Stepper where Label == Text {
    public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V: Strideable {
        self.init(value: value, step: step) { Text(titleKey) }
    }
    @_disfavoredOverload public init<S, V>(_ title: S, value: Binding<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where S: StringProtocol, V: Strideable {
        self.init(value: value, step: step) { Text(title) }
    }
    public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                   onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V: Strideable {
        self.init(value: value, in: bounds, step: step) { Text(titleKey) }
    }
    @_disfavoredOverload public init<S, V>(_ title: S, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                                           onEditingChanged: @escaping (Bool) -> Void = { _ in }) where S: StringProtocol, V: Strideable {
        self.init(value: value, in: bounds, step: step) { Text(title) }
    }
}
extension Stepper: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let inc = increment, dec = decrement
        func half(_ up: Bool, _ f: (() -> Void)?) -> some View {
            Button { f?() } label: { Image(systemName: up ? "chevron.up" : "chevron.down").resizable().frame(width: 7, height: 7).frame(width: 15, height: 11).contentShape(Rectangle()) }
                .buttonStyle(.plain).disabled(f == nil).accessibilityLabel(up ? "Increment" : "Decrement")
        }
        let both = VStack(spacing: 0) { half(true, inc); half(false, dec) }
                .background { if _mwGlassOn() { _MWGlassView(shape: RoundedRectangle(cornerRadius: 7), glass: .regular) } else { RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: _mwGray(0.36, 1))) } }
                .overlay { if !_mwGlassOn() { RoundedRectangle(cornerRadius: 5).stroke(Color(nsColor: _mwGray(0.25, 0.78)), lineWidth: 1).allowsHitTesting(false) } }
        let arrows = HStack(spacing: 4) { if let field { TextField(text: field, label: EmptyView(), prompt: "", onCommit: {}, secure: false).frame(width: 56) }; both }
        if c.env._mwForm != 0, let row = _mwLabeled(c, _mwResolve(label, c.child("l")), _mwOne(_mwResolve(arrows, c.child("a")))) { return row }
        return _mwResolve(HStack(spacing: 6) { label; arrows }, c)
    }
}

// MARK: - gradients

@frozen public struct Gradient: Equatable {
    @frozen public struct Stop: Equatable {
        public var color: Color
        public var location: CGFloat
        public init(color: Color, location: CGFloat) { self.color = color; self.location = location }
    }
    public var stops: [Gradient.Stop]
    public init(stops: [Gradient.Stop]) { self.stops = stops }
    public init(colors: [Color]) {
        let n = CGFloat(Swift.max(colors.count - 1, 1))
        stops = colors.enumerated().map { Stop(color: $1, location: CGFloat($0) / n) }
    }
}
/// fills shapes; ponytail: text and lines are painted with its first color
@frozen public struct LinearGradient: ShapeStyle, View, @unchecked Sendable, _MWPaint {
    internal var gradient: Gradient
    internal var startPoint: UnitPoint
    internal var endPoint: UnitPoint
    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) { self.gradient = gradient; self.startPoint = startPoint; self.endPoint = endPoint }
    @_alwaysEmitIntoClient public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }
    @_alwaysEmitIntoClient public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }
    public typealias Body = _ShapeView<Rectangle, LinearGradient>
    public var body: _ShapeView<Rectangle, LinearGradient> { _ShapeView(shape: Rectangle(), style: self) }
    func _mwColor(_ env: EnvironmentValues) -> NSColor { gradient.stops.first.map { $0.color._mwColor(env) } ?? .clear }
    func _mwGradient(_ env: EnvironmentValues) -> _MWGradient? {
        gradient.stops.count < 2 ? nil : _MWGradient(stops: gradient.stops.map { ($0.color._mwColor(env), $0.location) }, start: startPoint, end: endPoint)
    }
}

// MARK: - file documents

public protocol FileDocument {
    static var readableContentTypes: [UTType] { get }
    static var writableContentTypes: [UTType] { get }
    init(configuration: Self.ReadConfiguration) throws
    typealias ReadConfiguration = FileDocumentReadConfiguration
    func fileWrapper(configuration: Self.WriteConfiguration) throws -> FileWrapper
    typealias WriteConfiguration = FileDocumentWriteConfiguration
}
extension FileDocument {
    public static var writableContentTypes: [UTType] { readableContentTypes }
}
public struct FileDocumentReadConfiguration {
    public let contentType: UTType
    public let file: FileWrapper
}
public struct FileDocumentWriteConfiguration {
    public let contentType: UTType
    public let existingFile: FileWrapper?
}
extension FileDocumentWriteConfiguration {
    @_spi(ScionTest) public static var _test: FileDocumentWriteConfiguration { .init(contentType: .data, existingFile: nil) }
}
extension View {
    public func fileExporter<D>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil,
                                onCompletion: @escaping (_ result: Result<URL, any Error>) -> Void) -> some View where D: FileDocument {
        _mwExporter(isPresented, document, [contentType], defaultFilename, onCompletion) { onCompletion(.failure(CocoaError(.userCancelled))) }
    }
    public func fileExporter<D>(isPresented: Binding<Bool>, document: D?, contentTypes: [UTType] = [], defaultFilename: String? = nil, onCompletion: @escaping (Result<URL, any Error>) -> Void, onCancellation: @escaping () -> Void = {}) -> some View where D: FileDocument {
        _mwExporter(isPresented, document, contentTypes.isEmpty ? D.writableContentTypes : contentTypes, defaultFilename, onCompletion, onCancellation)
    }
    public func fileExporter<T>(isPresented: Binding<Bool>, item: T?, contentTypes: [UTType] = [], defaultFilename: String? = nil, onCompletion: @escaping (Result<URL, any Error>) -> Void, onCancellation: @escaping () -> Void = {}) -> some View where T: Transferable {
        let ways = item?._exports.filter { e in contentTypes.isEmpty || contentTypes.contains { e.type.conforms(to: $0) } } ?? []
        return _mwExporter(isPresented, contentTypes.isEmpty ? ways.map(\.type) : contentTypes, defaultFilename ?? item.flatMap { i in ways.first?.name?(i) }, onCancellation) { url, type in
            guard let item, let way = ways.first(where: { $0.type.conforms(to: type) }) ?? ways.first else { return }
            nonisolated(unsafe) let i = item, done = onCompletion
            Task { @MainActor in done(await Result.of { try await i._data(way).write(to: url); return url }) }
        }
    }
    func _mwExporter<D>(_ shown: Binding<Bool>, _ document: D?, _ types: [UTType], _ name: String?, _ done: @escaping (Result<URL, any Error>) -> Void, _ cancelled: @escaping () -> Void) -> some View where D: FileDocument {
        _mwExporter(shown, types, name, cancelled) { url, type in
            guard let document else { return }
            done(Result { try document.fileWrapper(configuration: FileDocumentWriteConfiguration(contentType: type, existingFile: nil)).write(to: url, options: [], originalContentsURL: nil); return url })
        }
    }
    /// a save panel while isPresented is true; what is exported is written where the user picks
    func _mwExporter(_ shown: Binding<Bool>, _ types: [UTType], _ name: String?, _ cancelled: @escaping () -> Void, _ write: @escaping (URL, UTType) -> Void) -> some View {
        modifier(_MWWrap { n, c in
            guard shown.wrappedValue else { c.host.dismissed(c.path + "#export"); return n }
            c.host.presentOnce(c.path + "#export") {
                shown.wrappedValue = false
                let p = NSSavePanel(), type = types.first ?? .data; var name = name ?? "Untitled"
                if let e = type.preferredFilenameExtension, !name.hasSuffix("." + e) { name += "." + e }
                p.nameFieldStringValue = name
                guard Int(p.runModal()) == 1, let url = p.url else { return cancelled() }
                write(url, types.first { $0.preferredFilenameExtension == url.pathExtension } ?? type)
            }
            return n
        })
    }
}
extension Result where Failure == any Error { static func of(_ f: () async throws -> Success) async -> Self { do { return .success(try await f()) } catch { return .failure(error) } } }

// MARK: - styles

public protocol TableStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = TableStyleConfiguration
}
public struct TableStyleConfiguration {}
public struct InsetTableStyle: TableStyle {
    public init() {}
    public init(alternatesRowBackgrounds: Bool) {}
    public func makeBody(configuration: InsetTableStyle.Configuration) -> some View { EmptyView() }
}
extension TableStyle where Self == InsetTableStyle {
    @_alwaysEmitIntoClient public static var inset: InsetTableStyle { .init() }
}
public protocol WindowToolbarStyle {
    associatedtype _Body: View
}
public struct UnifiedWindowToolbarStyle: WindowToolbarStyle {
    public typealias _Body = Never
    public init() {}
    public init(showsTitle: Bool) {}
}
extension WindowToolbarStyle where Self == UnifiedWindowToolbarStyle {
    @_alwaysEmitIntoClient public static var unified: UnifiedWindowToolbarStyle { .init() }
}
public protocol TextSelectability {
    static var allowsSelection: Bool { get }
}
public struct EnabledTextSelectability: TextSelectability {
    public static let allowsSelection: Bool = true
    @usableFromInline internal init() {}
}
extension TextSelectability where Self == EnabledTextSelectability {
    @_alwaysEmitIntoClient public static var enabled: EnabledTextSelectability { .init() }
}

// MARK: - commands, dragging, accessibility (ponytail: dragging, table styles and the accessibility focus have no effect yet)

public enum MoveCommandDirection: Hashable, Sendable { case up, down, left, right }
extension View {
    public func tableStyle<S>(_ style: S) -> some View where S: TableStyle { self }
    public func textSelection<S>(_ selectability: S) -> some View where S: TextSelectability { self }
    public func onMoveCommand(perform action: ((MoveCommandDirection) -> Void)?) -> some View {
        modifier(_MWWrap { n, _ in
            let way: [KeyEquivalent: MoveCommandDirection] = [.upArrow: .up, .downArrow: .down, .leftArrow: .left, .rightArrow: .right]
            if let f = action { n.keyPress.append(([.down, .repeat], { guard let d = way[$0.key] else { return .ignored }; f(d); return .handled })) }
            return n
        })
    }
    public func onExitCommand(perform action: (() -> Void)?) -> some View {
        modifier(_MWWrap { n, _ in if let f = action { n.keyPress.append((.down, { guard $0.key == .escape else { return .ignored }; f(); return .handled })) }; return n })
    }
    public func onDrag(_ data: @escaping () -> NSItemProvider) -> some View { modifier(_MWWrap { n, _ in n.drag = { [_MWDragged(provider: data())] }; return n }) }
    public func accessibilityFocused(_ condition: AccessibilityFocusState<Bool>.Binding) -> some View { self }
}
extension Scene {
    public func windowToolbarStyle<S>(_ style: S) -> some Scene where S: WindowToolbarStyle { self }
}
extension Text {
    public func accessibilityLabel(_ label: Text) -> Text { self }
    public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> Text { self }
    @_disfavoredOverload public func accessibilityLabel<S>(_ label: S) -> Text where S: StringProtocol { self }
    public init<F>(_ input: F.FormatInput, format: F) where F: FormatStyle, F.FormatInput: Equatable, F.FormatOutput == String {
        self.init(verbatim: format.format(input))
    }
}
public struct AccessibilityTechnologies: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public init() { rawValue = 0 }
    public static var voiceOver: AccessibilityTechnologies { AccessibilityTechnologies(rawValue: 1) }
    public static var switchControl: AccessibilityTechnologies { AccessibilityTechnologies(rawValue: 2) }
}
@frozen @propertyWrapper public struct AccessibilityFocusState<Value>: DynamicProperty where Value: Hashable {
    @frozen @propertyWrapper public struct Binding {
        var _binding: SwiftUI.Binding<Value>
        public var wrappedValue: Value {
            get { _binding.wrappedValue }
            nonmutating set { _binding.wrappedValue = newValue }
        }
        public var projectedValue: AccessibilityFocusState<Value>.Binding { self }
    }
    internal var technologies: AccessibilityTechnologies? = nil
    internal var value: Value
    internal var location: AnyLocation<Value>?
    internal var resetValue: Value
    public var wrappedValue: Value {
        get { location?.get() ?? value }
        nonmutating set { location?.set(newValue, transaction: Transaction()) }
    }
    public var projectedValue: AccessibilityFocusState<Value>.Binding {
        let loc = location ?? _MWConstantLocation(value)
        return Binding(_binding: SwiftUI.Binding(transaction: Transaction(), location: loc, _value: loc.get()))
    }
    public init() where Value == Bool { value = false; resetValue = false; location = nil }
    public init(for technologies: AccessibilityTechnologies) where Value == Bool { self.init(); self.technologies = technologies }
    public init<T>() where Value == T?, T: Hashable { value = nil; resetValue = nil; location = nil }
    public init<T>(for technologies: AccessibilityTechnologies) where Value == T?, T: Hashable { self.init(); self.technologies = technologies }
}
extension AccessibilityFocusState: _MWDynamic {
    mutating func _mwBind(_ c: _MWContext, key: String) {
        if let l = c.host.store[key] as? _MWStoredLocation<Value> { location = l; return }
        let l = _MWStoredLocation(value, host: c.host)
        c.host.store[key] = l
        location = l
    }
}

// MARK: - windows and the environment

/// opens a Window or WindowGroup of the app: a Window that is open comes to the front, and so does the group's window of a value
public struct OpenWindowAction {
    @MainActor @preconcurrency public func callAsFunction(id: String) { _mwShowScene { $0.id == id && $0.type == nil } }
    @MainActor @preconcurrency public func callAsFunction<D>(value: D) where D: Decodable, D: Encodable, D: Hashable { _mwShowScene(AnyHashable(value)) { $0.type == D.self } }
    @MainActor @preconcurrency public func callAsFunction<D>(id: String, value: D) where D: Decodable, D: Encodable, D: Hashable { _mwShowScene(AnyHashable(value)) { $0.id == id && $0.type == D.self } }
}
public struct DismissWindowAction {
    let window: () -> Void
    @MainActor @preconcurrency public func callAsFunction() { window() }
    @MainActor @preconcurrency public func callAsFunction(id: String) { for s in _mwScenes where s.id == id { for (w, _) in s.open { w.close() } } }
}
private struct _MWDismissWindowKey: EnvironmentKey { static var defaultValue: DismissWindowAction { DismissWindowAction(window: {}) } }
/// a scene that has windows
final class _MWWindowScene {
    let title: String, id: String?, single: Bool, type: Any.Type?
    var make: (AnyHashable?) -> AnyView
    var size: CGSize?
    var open: [(window: NSWindow, value: AnyHashable?)] = []
    init(title: String, id: String?, single: Bool = false, type: Any.Type? = nil, make: @escaping (AnyHashable?) -> AnyView) { self.title = title; self.id = id; self.single = single; self.type = type; self.make = make }
    func show(_ value: AnyHashable? = nil) {
        open.removeAll { !$0.window.isVisible && !$0.window.isMiniaturized }
        if single || value != nil, let w = open.first(where: { single || $0.value == value })?.window { w.makeKeyAndOrderFront(nil); return }
        open.append((_mwOpenWindow(title, size: size, make(value)), value))
    }
}
nonisolated(unsafe) var _mwScenes: [_MWWindowScene] = []
func _mwShowScene(_ value: AnyHashable? = nil, _ f: (_MWWindowScene) -> Bool) {
    if let s = _mwScenes.first(where: f) { s.show(value) } else { fputs("[scion] SwiftUI: openWindow: no such window\n", stderr) }
}
/// the content of WindowGroup(for:): what it shows for the value it was opened with
public struct PresentedWindowContent<Data, Content>: View where Data: Decodable, Data: Encodable, Data: Hashable, Content: View {
    @State var value: Data?
    let content: (Binding<Data?>) -> Content
    public var body: some View { content($value) }
}
extension WindowGroup {
    public init<D, C>(for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C) where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View { self.init("", nil, content) }
    public init<D, C>(id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C) where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View { self.init("", id, content) }
    public init<D, C>(_ titleKey: LocalizedStringKey, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C) where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View { self.init(Text(titleKey)._mwPlain, nil, content) }
    public init<D, C>(_ titleKey: LocalizedStringKey, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C) where Content == PresentedWindowContent<D, C>, D: Decodable, D: Encodable, D: Hashable, C: View { self.init(Text(titleKey)._mwPlain, id, content) }
    private init<D, C>(_ title: String, _ id: String?, _ content: @escaping (Binding<D?>) -> C) where Content == PresentedWindowContent<D, C> {
        self.title = title; self.id = id
        self.content = { PresentedWindowContent(value: nil, content: content) }
        make = { v in AnyView(PresentedWindowContent(value: v?.base as? D, content: content)) }; type = D.self
    }
}
public enum ControlActiveState: Hashable, CaseIterable, Sendable { case key, active, inactive }
private struct _MWControlActiveStateKey: EnvironmentKey { static var defaultValue: ControlActiveState { .key } }
private struct _MWMinRowHeightKey: EnvironmentKey { static var defaultValue: CGFloat { 24 } }
private struct _MWTintStyleKey: EnvironmentKey { static var defaultValue: AnyShapeStyle? { nil } }
extension EnvironmentValues {
    public var openWindow: OpenWindowAction { OpenWindowAction() }
    public internal(set) var dismissWindow: DismissWindowAction { get { self[_MWDismissWindowKey.self] } set { self[_MWDismissWindowKey.self] = newValue } }
    public var controlActiveState: ControlActiveState {
        get { self[_MWControlActiveStateKey.self] }
        set { self[_MWControlActiveStateKey.self] = newValue }
    }
    public var defaultMinListRowHeight: CGFloat {
        get { self[_MWMinRowHeightKey.self] }
        set { self[_MWMinRowHeightKey.self] = newValue }
    }
    public var accessibilityReduceMotion: Bool { false }
    @usableFromInline internal var tint: AnyShapeStyle? {
        get { self[_MWTintStyleKey.self] }
        set { self[_MWTintStyleKey.self] = newValue }
    }
}
extension View {
    @inlinable public func tint<S>(_ tint: S?) -> some View where S: ShapeStyle { return environment(\.tint, tint.map(AnyShapeStyle.init)) }
}
