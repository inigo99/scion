// What CalendarX and FancyTool ask for beyond the rest: styles with a body of their own, EquatableView, the color picker, the
// task modifiers of Xcode 26, widgets as an app declares them.
import Foundation
import AppKit
import CoreText

// MARK: - small views and modifiers

@frozen public struct EquatableView<Content>: View where Content: Equatable, Content: View {
    public var content: Content
    @inlinable public init(content: Content) { self.content = content }
    public typealias Body = Never
    public var body: Never { _primitive("EquatableView") }
}
extension EquatableView: _MWResolvable { func _mwNodes(_ c: _MWContext) -> [_MWNode] { _mwResolve(content, c) } }
extension View where Self: Equatable { @inlinable public func equatable() -> EquatableView<Self> { EquatableView(content: self) } }

@frozen public struct _SizedShape<S>: Shape where S: Shape {
    public var shape: S
    public var size: CGSize
    @inlinable public init(shape: S, size: CGSize) { self.shape = shape; self.size = size }
    public func path(in rect: CGRect) -> Path { shape.path(in: CGRect(origin: rect.origin, size: size)) }
    public typealias AnimatableData = AnimatablePair<S.AnimatableData, CGSize.AnimatableData>
    public var animatableData: AnimatableData {
        get { AnimatablePair(shape.animatableData, size.animatableData) }
        set { shape.animatableData = newValue.first; size.animatableData = newValue.second }
    }
}
extension Shape {
    @inlinable public func size(_ size: CGSize) -> some Shape { _SizedShape(shape: self, size: size) }
    @inlinable public func size(width: CGFloat, height: CGFloat) -> some Shape { size(CGSize(width: width, height: height)) }
}
extension Path { public func strokedPath(_ style: StrokeStyle) -> Path { var p = Path(); p.storage = .stroked(StrokedPath(path: self, style: style)); return p } }

@frozen public struct _OpacityShapeStyle<Style>: ShapeStyle, _MWPaint where Style: ShapeStyle {
    public var style: Style
    public var opacity: Float
    @inlinable public init(style: Style, opacity: Float) { self.style = style; self.opacity = opacity }
    func _mwColor(_ env: EnvironmentValues) -> NSColor { let c = SwiftUI._mwColor(style, env); return c.withAlphaComponent(c.alphaComponent * CGFloat(opacity)) }
    func _mwGradient(_ env: EnvironmentValues) -> _MWGradient? {
        guard var g = (style as? _MWPaint)?._mwGradient(env) else { return nil }
        g.stops = g.stops.map { ($0.color.withAlphaComponent($0.color.alphaComponent * CGFloat(opacity)), $0.at) }
        return g
    }
}
extension ShapeStyle { @inlinable public func opacity(_ opacity: Double) -> some ShapeStyle { _OpacityShapeStyle(style: self, opacity: Float(opacity)) } }

/// from a little lighter at the top to the color itself (ponytail: how much lighter is a guess: Apple does not say)
@frozen public struct AnyGradient: Hashable, ShapeStyle, _MWPaint, @unchecked Sendable {
    @usableFromInline internal final class Box { let color: Color; init(_ c: Color) { color = c } }
    @usableFromInline internal var provider: Box
    init(_ c: Color) { provider = Box(c) }
    public static func == (a: AnyGradient, b: AnyGradient) -> Bool { a.provider.color == b.provider.color }
    public func hash(into h: inout Hasher) { h.combine(provider.color) }
    func _mwColor(_ env: EnvironmentValues) -> NSColor { provider.color._mwColor(env) }
    func _mwGradient(_ env: EnvironmentValues) -> _MWGradient? {
        let c = _mwColor(env).usingColorSpace(.sRGB) ?? _mwColor(env)
        func up(_ v: CGFloat) -> CGFloat { v + (1 - v) * 0.2 }
        return _MWGradient(stops: [(NSColor(srgbRed: up(c.redComponent), green: up(c.greenComponent), blue: up(c.blueComponent), alpha: c.alphaComponent), 0), (c, 1)], start: .top, end: .bottom)
    }
}
extension Color {
    public var gradient: AnyGradient { AnyGradient(self) }
    public init(_ cgColor: CGColor) { self.init(cgColor: cgColor) }
}
extension Image {
    public init(decorative cgImage: CGImage, scale: CGFloat, orientation: Image.Orientation = .up) {   // ponytail: turned images are drawn as they are
        let s = CGSize(width: CGFloat(CGImageGetWidth(cgImage)) / scale, height: CGFloat(CGImageGetHeight(cgImage)) / scale)
        self.init(nsImage: NSImage(cgImage: cgImage, size: s))
    }
}

private struct _LineSpacingKey: EnvironmentKey { static var defaultValue: CGFloat { 0 } }
private struct _DisplayScaleKey: EnvironmentKey { static var defaultValue: CGFloat { NSScreen.main.backingScaleFactor } }
extension EnvironmentValues {
    public var lineSpacing: CGFloat { get { self[_LineSpacingKey.self] } set { self[_LineSpacingKey.self] = newValue } }   // ponytail: kept, not laid out
    public var displayScale: CGFloat { get { self[_DisplayScaleKey.self] } set { self[_DisplayScaleKey.self] = newValue } }
}
public struct ScrollIndicatorVisibility: Equatable {
    let kind: Int
    public static var automatic: ScrollIndicatorVisibility { .init(kind: 0) }
    public static var visible: ScrollIndicatorVisibility { .init(kind: 1) }
    public static var hidden: ScrollIndicatorVisibility { .init(kind: 2) }
    public static var never: ScrollIndicatorVisibility { .init(kind: 3) }
}
public struct ScrollBounceBehavior: Sendable {
    public static var automatic: ScrollBounceBehavior { .init() }
    public static var always: ScrollBounceBehavior { .init() }
    public static var basedOnSize: ScrollBounceBehavior { .init() }
}
extension View {
    public func colorScheme(_ colorScheme: ColorScheme) -> some View { environment(\.colorScheme, colorScheme) }
    public func focusEffectDisabled(_ disabled: Bool = true) -> some View { self }   // (no focus ring is drawn around views)
    public func scrollIndicators(_ visibility: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View { self }
    public func scrollBounceBehavior(_ behavior: ScrollBounceBehavior, axes: Axis.Set = [.vertical]) -> some View { self }   // (nothing bounces)
}
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    public func accessibilityValue(_ valueKey: LocalizedStringKey) -> ModifiedContent<Content, Modifier> { accessibilityValue(Text(valueKey)) }
}
extension SecureField where Label == Text {
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onCommit: @escaping () -> Void) {
        field = TextField(text: text, label: Text(titleKey), prompt: Text(titleKey)._mwPlain, onCommit: onCommit, secure: true)
    }
}
extension ForEach where ID == Data.Element.ID, Data.Element: Identifiable {
    public static func create(_ data: Data, content: @escaping (Data.Element) -> Content) -> ForEach<Data, ID, Content> { ForEach(_mwData: data, id: { $0.id }, content: content) }
}
extension ForEach {
    @_silgen_name("$s7SwiftUI7ForEachVAAE6create_2id7contentACyxq_q0_Gx_s7KeyPathCy7ElementQzq_Gq0_AKctFZ")   // (Apple's is in an extension with constraints of its own)
    public static func create(_ data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) -> ForEach<Data, ID, Content> {
        ForEach(_mwData: data, id: { $0[keyPath: id] }, content: content)
    }
}
extension MutableCollection {
    /// the elements at `source`, in order, before the one that was at `destination`
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let all = Array(self), moved = source.filter { $0 < all.count }.map { all[$0] }
        let out = all.indices.filter { $0 < destination && !source.contains($0) }.map { all[$0] } + moved
                + all.indices.filter { $0 >= destination && !source.contains($0) }.map { all[$0] }
        for (i, v) in zip(indices, out) { self[i] = v }
    }
}

// MARK: - glass (macOS 26): the material behind, in the shape

public struct Glass: Equatable, Sendable {
    public static var regular: Glass { Glass() }
}
extension View {
    public func glassEffect(_ glass: Glass = .regular, in shape: some Shape = Capsule()) -> some View { background(shape.fill(Material.regular)) }
}

/// a stroke inside the edge of a shape, above a background (laid out as programs build it: the shape already inset and stroked)
@frozen public struct StrokeBorderShapeView<Content, Style, Background>: View where Content: InsettableShape, Style: ShapeStyle, Background: View {
    @usableFromInline var view: ModifiedContent<_ShapeView<_StrokedShape<Content.InsetShape>, Style>, _BackgroundModifier<Background>>
    public var background: Background { view.modifier.background }
    @inlinable public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        view = ModifiedContent(content: _ShapeView(shape: _StrokedShape(shape: shape.inset(by: strokeStyle.lineWidth * 0.5), style: strokeStyle), style: style, fillStyle: FillStyle(antialiased: isAntialiased)),
                               modifier: _BackgroundModifier(background: background))
    }
    public typealias Body = Never
    public var body: Never { _primitive("StrokeBorderShapeView") }
}
extension StrokeBorderShapeView: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] { _mwResolve(view, c) }
}

// MARK: - tasks and tags as Xcode 26 builds them

@available(macOS 15.0, *)
public struct _TaskModifier2: ViewModifier, _MWModifier {
    let priority: TaskPriority, action: @isolated(any) () async -> Void
    public init(name: String, executorPreference: (any TaskExecutor)?, priority: TaskPriority, action: __owned @escaping @isolated(any) () async -> Void) { self.priority = priority; self.action = action }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let p = priority
        nonisolated(unsafe) let a = action
        c.host.appeared(c.path) { Task(priority: p) { await a() } }
        return content(c)
    }
}
/// ponytail: a changed id starts the task again without cancelling the previous one, as _TaskValueModifier
@available(macOS 15.0, *)
public struct _TaskValueModifier2<Value>: ViewModifier, _MWModifier where Value: Equatable {
    let id: Value, priority: TaskPriority, action: @isolated(any) () async -> Void
    public init(id: Value, name: String, executorPreference: (any TaskExecutor)?, priority: TaskPriority, action: __owned @escaping @isolated(any) () async -> Void) {
        self.id = id; self.priority = priority; self.action = action
    }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let p = priority
        nonisolated(unsafe) let a = action
        c.host.appeared(c.path) { Task(priority: p) { await a() } }
        c.host.changed(c.path + "/id", id) { _ in Task(priority: p) { await a() } }
        return content(c)
    }
}
@frozen public struct _TagTraitWritingModifier<Tag>: ViewModifier, _MWModifier where Tag: Hashable {
    @usableFromInline var tag: Tag
    @usableFromInline var includeOptional: Bool
    @inlinable init(tag: Tag, includeOptional: Bool) { self.tag = tag; self.includeOptional = includeOptional }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let n = content(c); for x in n { x.tag = AnyHashable(tag) }; return n
    }
}

// MARK: - the color picker: an NSColorWell

public struct ColorPicker<Label>: View where Label: View {
    let label: Label, selection: Binding<Color>, alpha: Bool
    public init(selection: Binding<Color>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) { self.label = label(); self.selection = selection; alpha = supportsOpacity }
    public var body: some View { HStack { label; _MWColorWell(color: selection).frame(width: 44, height: 23) } }
}
extension ColorPicker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Color>, supportsOpacity: Bool = true) { self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(titleKey) } }
}
struct _MWColorWell: NSViewRepresentable {
    let color: Binding<Color>
    final class Target: NSObject {
        var color: Binding<Color>
        init(_ c: Binding<Color>) { color = c }
        @objc func picked(_ w: NSColorWell) { color.wrappedValue = Color(nsColor: w.color) }
    }
    func makeCoordinator() -> Target { Target(color) }
    func makeNSView(context: Context) -> NSColorWell {
        let w = NSColorWell(frame: NSRect(x: 0, y: 0, width: 44, height: 23))
        w.target = context.coordinator; w.action = #selector(Target.picked(_:))
        return w
    }
    func updateNSView(_ w: NSColorWell, context: Context) { context.coordinator.color = color; w.color = color.wrappedValue.nsColor }
}

// MARK: - widgets: an app may declare them; there is no desktop here to show them on

public protocol WidgetConfiguration {
    associatedtype Body: WidgetConfiguration
    var body: Self.Body { get }
}
extension Never: WidgetConfiguration {}
public struct EmptyWidgetConfiguration: WidgetConfiguration {
    public init() {}
    public typealias Body = Never
    public var body: Never { _primitive("EmptyWidgetConfiguration") }
}
@MainActor @preconcurrency public protocol Widget {
    associatedtype Body: WidgetConfiguration
    init()
    var body: Self.Body { get }
}
@MainActor @preconcurrency public protocol WidgetBundle {
    associatedtype Body: Widget
    init()
    @WidgetBundleBuilder var body: Self.Body { get }
}
@resultBuilder public struct WidgetBundleBuilder {
    public static func buildBlock<Content>(_ content: Content) -> some Widget where Content: Widget { content }
}
public struct ContainerBackgroundPlacement: Sendable, Hashable {
    let kind: Int
    @_spi(Scion) public init(kind: Int) { self.kind = kind }
}
extension View {
    public func containerBackground<V>(for container: ContainerBackgroundPlacement, alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View where V: View {
        background(alignment: alignment, content: content)
    }
}
