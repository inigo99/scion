// What CalendarX and FancyTool ask for beyond the rest: styles with a body of their own, EquatableView, the color picker, the
// task modifiers of Xcode 26, widgets as an app declares them.
import Foundation
import AppKit
import CoreText
import UniformTypeIdentifiers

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

@_silgen_name("mw_glass_on") func _mwGlassOn() -> Bool   // appkit/glass.m: the person wants it in every program
@_silgen_name("mw_glass_at") private func _mwGlassAt(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ radius: Double, _ tint: UnsafeRawPointer?, _ look: Int)
func _mwGlass(_ r: CGRect, _ radius: CGFloat, tint: NSColor? = nil, look: Int = 0) {
    withExtendedLifetime(tint) { _mwGlassAt(r.minX, r.minY, r.width, r.height, radius, tint.map { UnsafeRawPointer(Unmanaged.passUnretained($0).toOpaque()) }, look) }
}
/// what a control is drawn on: a pill of glass, or the flat one
func _mwBezel(_ g: CGContext, _ r: CGRect, _ radius: CGFloat, fill: NSColor, stroke: NSColor? = nil, dyed: Bool = false, held: Bool = false) {
    if _mwGlassOn() { _mwGlass(r, min(r.width, r.height) / 2, tint: dyed ? fill : nil, look: held ? 2 : 0) } else { _mwRounded(g, r, radius, fill: fill, stroke: stroke) }
}

public struct Glass: Equatable, Sendable {
    var look = 0, dye: Color?   // look: 0 regular, 1 clear, -1 none
    public static var regular: Glass { Glass() }
    public static var clear: Glass { Glass(look: 1) }
    public static var identity: Glass { Glass(look: -1) }
    public func tint(_ color: Color?) -> Glass { var g = self; g.dye = color; return g }
    public func interactive(_ isEnabled: Bool = true) -> Glass { self }   // ponytail: it does not swell under the pointer
}
public struct DefaultGlassEffectShape: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path { Capsule().path(in: rect) }
}
struct _MWGlassView<S: Shape>: View, _MWResolvable {
    let shape: S, glass: Glass
    typealias Body = Never
    var body: Never { _primitive("glass") }
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let look = glass.look, tint = glass.dye.map { _mwColor($0, c.env) }
        return [_MWShapeNode(shape) { g, r, s in
            guard look >= 0 else { return }
            let path = _mwPlaced(s, r), box = path.boundingRect, half = min(box.width, box.height) / 2
            if let q = s as? RoundedRectangle { return _mwGlass(box, min(q.cornerSize.width, half), tint: tint, look: look) }
            if s is DefaultGlassEffectShape || s is Capsule || s is Circle { return _mwGlass(box, half, tint: tint, look: look) }
            CGContextSaveGState(g); CGContextAddPath(g, path.cgPath); CGContextClip(g)   // ponytail: the rim follows the box of any other shape, not its outline
            _mwGlass(box, 0, tint: tint, look: look); CGContextRestoreGState(g)
        }]
    }
}
extension View {
    public func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View { background(_MWGlassView(shape: shape, glass: glass)) }
    public func glassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View { self }                  // ponytail: pieces of glass
    public func glassEffectUnion(id: (some Hashable & Sendable)?, namespace: Namespace.ID) -> some View { self }                   // do not melt into each other
    public func glassEffectTransition(_ transition: GlassEffectTransition) -> some View { self }
    public func backgroundExtensionEffect() -> some View { self }
}
public struct GlassEffectTransition: Sendable {
    public static var matchedGeometry: GlassEffectTransition { GlassEffectTransition() }
    public static var materialize: GlassEffectTransition { GlassEffectTransition() }
    public static var identity: GlassEffectTransition { GlassEffectTransition() }
}
public struct GlassEffectContainer<Content>: View where Content: View {
    let content: Content
    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { content }
}
public struct GlassButtonStyle: PrimitiveButtonStyle, _MWBuiltinButton {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.label }
    var kind: _MWButtonKind { .glass }
}
public struct GlassProminentButtonStyle: PrimitiveButtonStyle, _MWBuiltinButton {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.label }
    var kind: _MWButtonKind { .glassProminent }
}
extension PrimitiveButtonStyle where Self == GlassButtonStyle { public static var glass: GlassButtonStyle { GlassButtonStyle() } }
extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle { public static var glassProminent: GlassProminentButtonStyle { GlassProminentButtonStyle() } }

/// a stroke inside the edge of a shape, above a background (laid out as programs build it: the shape already inset and stroked)
@frozen public struct StrokeBorderShapeView<Content, Style, Background>: View where Content: InsettableShape, Style: ShapeStyle, Background: View {
    public var shape: Content
    @usableFromInline var view: ModifiedContent<_ShapeView<_StrokedShape<Content.InsetShape>, Style>, _BackgroundModifier<Background>>
    public var background: Background { view.modifier.background }
    @inlinable public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        self.shape = shape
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
        c.host.task(c.path) { Task(priority: p) { await a() } }
        return content(c)
    }
}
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
        let host = c.host, path = c.path
        host.task(path) { Task(priority: p) { await a() } }
        host.changed(path + "/id", id) { [weak host] _ in host?.restart(path) { Task(priority: p) { await a() } } }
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

// MARK: - group boxes with a style of the app's own

@MainActor @preconcurrency public protocol GroupBoxStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = GroupBoxStyleConfiguration
}
public struct GroupBoxStyleConfiguration {
    public struct Label: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Label") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    public struct Content: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Content") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    public let label: GroupBoxStyleConfiguration.Label
    public let content: GroupBoxStyleConfiguration.Content
}
public struct DefaultGroupBoxStyle: GroupBoxStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { GroupBox { configuration.content } label: { configuration.label } }
}
extension GroupBoxStyle where Self == DefaultGroupBoxStyle { public static var automatic: DefaultGroupBoxStyle { .init() } }
struct _GroupBoxStyleKey: EnvironmentKey { static var defaultValue: ((GroupBoxStyleConfiguration, _MWContext) -> [_MWNode])? { nil } }
extension EnvironmentValues { var _mwGroupBoxStyle: ((GroupBoxStyleConfiguration, _MWContext) -> [_MWNode])? { get { self[_GroupBoxStyleKey.self] } set { self[_GroupBoxStyleKey.self] = newValue } } }
extension View {
    public func groupBoxStyle<S>(_ style: S) -> some View where S: GroupBoxStyle {
        transformEnvironment(\._mwGroupBoxStyle) { was in
            let outer = was; was = style is DefaultGroupBoxStyle ? nil : { k, c in var e = c.env; e._mwGroupBoxStyle = outer; return MainActor.assumeIsolated { _mwResolve(style.makeBody(configuration: k), c.child("gs").with(env: e)) } }
        }
    }
}

// MARK: - what Pearcleaner and Clipy ask for

public struct RedactionReasons: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let placeholder = RedactionReasons(rawValue: 1), privacy = RedactionReasons(rawValue: 2), invalidated = RedactionReasons(rawValue: 4)
}
private struct _RedactionKey: EnvironmentKey { static var defaultValue: RedactionReasons { [] } }
extension EnvironmentValues {
    public var redactionReasons: RedactionReasons { get { self[_RedactionKey.self] } set { self[_RedactionKey.self] = newValue } }
    public var accessibilityReduceTransparency: Bool { false }
}
extension View {   // ponytail: the views learn it, and draw the same
    public func redacted(reason: RedactionReasons) -> some View { transformEnvironment(\.redactionReasons) { $0.formUnion(reason) } }
    public func unredacted() -> some View { environment(\.redactionReasons, []) }
}
/// ponytail: ContainerRelativeShape does not ask for it
@frozen public struct _ContainerShapeModifier<Shape>: ViewModifier, _MWModifier where Shape: InsettableShape {
    public var shape: Shape
    @inlinable public init(shape: Shape) { self.shape = shape }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { content(c) }
}
extension View { @inlinable public func containerShape<T>(_ shape: T) -> some View where T: InsettableShape { modifier(_ContainerShapeModifier(shape: shape)) } }
@frozen public struct _SafeAreaIgnoringLayout: ViewModifier, _MWModifier {
    public var edges: Edge.Set
    @inlinable public init(edges: Edge.Set = .all) { self.edges = edges }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { content(c) }
}
extension View {
    public func onDrop(of supportedTypes: [String], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider]) -> Bool) -> some View { onDrop(of: supportedTypes.compactMap { UTType($0) }, isTargeted: isTargeted, perform: action) }
    public func onDrop(of supportedTypes: [String], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider], CGPoint) -> Bool) -> some View { onDrop(of: supportedTypes.compactMap { UTType($0) }, isTargeted: isTargeted, perform: action) }
}
public struct ListItemTint: Sendable {
    let color: Color?
    public static func fixed(_ tint: Color) -> ListItemTint { ListItemTint(color: tint) }
    public static func preferred(_ tint: Color) -> ListItemTint { ListItemTint(color: tint) }
    public static let monochrome = ListItemTint(color: nil)
}

/// a toolbar's contents behind `if #available`
@usableFromInline @frozen internal struct LimitedAvailabilityToolbarContent: ToolbarContent, _MWToolbarItems {
    @usableFromInline internal var storage: _MWLimitedToolbar
    @usableFromInline internal init<T>(erasing content: T) where T: ToolbarContent { storage = _MWLimitedToolbar { _mwToolbarItems(content, $0) } }
    @usableFromInline internal typealias Body = Never
    @usableFromInline internal var body: Never { return _primitive("LimitedAvailabilityToolbarContent") }
    func _mwItems(_ c: _MWContext) -> [_MWToolbarItem] { storage.items(c) }
}
@usableFromInline internal final class _MWLimitedToolbar { let items: (_MWContext) -> [_MWToolbarItem]; init(_ f: @escaping (_MWContext) -> [_MWToolbarItem]) { items = f } }
extension ToolbarContent { public func sharedBackgroundVisibility(_ visibility: Visibility) -> some ToolbarContent { self } }
extension CustomizableToolbarContent { public func sharedBackgroundVisibility(_ visibility: Visibility) -> some CustomizableToolbarContent { self } }

// MARK: - rotors of a screen reader (ponytail: taken, and none is offered)

public struct _AccessibilityRotorEntryInputs {}
public struct _AccessibilityRotorEntryOutputs {}
@MainActor @preconcurrency public protocol AccessibilityRotorContent {
    associatedtype Body: AccessibilityRotorContent
    @AccessibilityRotorContentBuilder var body: Self.Body { get }
    static func _makeEntries(content: _GraphValue<Self>, inputs: _AccessibilityRotorEntryInputs) -> _AccessibilityRotorEntryOutputs
    static func _entryCount(inputs: _AccessibilityRotorEntryInputs) -> Int?
}
extension AccessibilityRotorContent {
    public static func _makeEntries(content: _GraphValue<Self>, inputs: _AccessibilityRotorEntryInputs) -> _AccessibilityRotorEntryOutputs { _AccessibilityRotorEntryOutputs() }
    public static func _entryCount(inputs: _AccessibilityRotorEntryInputs) -> Int? { nil }
}
extension Never: AccessibilityRotorContent {}
@resultBuilder public struct AccessibilityRotorContentBuilder { public static func buildBlock<Content>(_ content: Content) -> Content where Content: AccessibilityRotorContent { content } }

extension Scene { public func modifier<T>(_ modifier: T) -> ModifiedContent<Self, T> { ModifiedContent(content: self, modifier: modifier) } }
