// Views that a program lays out child by child (_VariadicView), and more that apps built with newer SDKs ask for: images and colors by
// resource, styles, gestures, badges.
import AppKit
import Combine
import DeveloperToolsSupport
import Foundation

// MARK: - the children of a view, one by one

public struct _VariadicView_Children: RandomAccessCollection, View {
    public struct Element: View, Identifiable {
        let node: _MWNode, index: Int
        public var id: AnyHashable { node.tag ?? AnyHashable(index) }
        public func id<ID>(as _: ID.Type = ID.self) -> ID? where ID: Hashable { id.base as? ID }
        public typealias Body = Never
        public var body: Never { _primitive("_VariadicView_Children.Element") }
    }
    let nodes: [_MWNode]
    public var startIndex: Int { 0 }
    public var endIndex: Int { nodes.count }
    public subscript(index: Int) -> Element { Element(node: nodes[index], index: index) }
    public typealias Body = Never
    public var body: Never { _primitive("_VariadicView_Children") }
}
extension _VariadicView { public typealias Children = _VariadicView_Children; public typealias Root = _VariadicView_Root }
extension _VariadicView_Children: _MWResolvable { func _mwNodes(_ c: _MWContext) -> [_MWNode] { nodes } }
extension _VariadicView_Children.Element: _MWResolvable { func _mwNodes(_ c: _MWContext) -> [_MWNode] { [node] } }

extension _VariadicView_Root { public static var _viewListOptions: Int { 0 } }
extension _VariadicView_ViewRoot {
    public static func _makeView(root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs { _ViewOutputs() }
    public static func _makeViewList(root: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs) -> _ViewListOutputs { _ViewListOutputs() }
    public static func _viewListCount(inputs: _ViewListCountInputs, body: (_ViewListCountInputs) -> Int?) -> Int? { nil }
}
extension _VariadicView_ViewRoot where Body == Never { public func body(children: _VariadicView.Children) -> Never { _primitive("_VariadicView_ViewRoot") } }
extension _VariadicView_UnaryViewRoot {
    public static func _makeViewList(root: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs) -> _ViewListOutputs { _ViewListOutputs() }
    public static func _viewListCount(inputs: _ViewListCountInputs, body: (_ViewListCountInputs) -> Int?) -> Int? { 1 }
}

// MARK: - resources

extension Image {
    public init(_ resource: ImageResource) { self.init(resource._mwName, bundle: resource._mwBundle) }
    public init(size: CGSize, label: Text? = nil, opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, renderer: @escaping (inout GraphicsContext) -> Void) {
        self.init(nsImage: NSImage(size: size, flipped: true) { _ in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            var c = GraphicsContext(g, EnvironmentValues()); renderer(&c); return true
        })
    }
}
extension Color { public init(_ resource: ColorResource) { self.init(resource._mwName, bundle: resource._mwBundle) } }

extension GraphicsContext {
    public var clipBoundingRect: CGRect { CGContextGetClipBoundingBox(storage.g) }
    public func draw(_ image: Image, in rect: CGRect, style: FillStyle = FillStyle()) {
        let g = storage.g; CGContextSaveGState(g); defer { CGContextRestoreGState(g) }
        CGContextSetBlendMode(g, storage.blend); CGContextSetAlpha(g, storage.alpha)
        let was = NSGraphicsContext.current; NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true); defer { NSGraphicsContext.current = was }
        image.provider.image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
extension Path {
    // ponytail: both outlines in one path, which fills as their union does; stroked, the lines inside show
    public func union(_ other: Path, eoFill: Bool = false) -> Path { var p = self; p.addPath(other); return p }
}

// MARK: - styles

@frozen public struct _OverlayStyleModifier<Style>: ViewModifier, _MWModifier where Style: ShapeStyle {
    public var style: Style
    public var ignoresSafeAreaEdges: Edge.Set
    @inlinable public init(style: Style, ignoresSafeAreaEdges: Edge.Set) { self.style = style; self.ignoresSafeAreaEdges = ignoresSafeAreaEdges }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let over = _ShapeView(shape: Rectangle(), style: style)
        return content(c).enumerated().map { i, n in _MWDecorNode(n, below: [], above: _mwResolve(over, c.child("os\(i)")), alignment: .center) }
    }
}
/// ponytail: the style alone: the blending with what is under it, and the shadow, are not drawn
@frozen public struct _BlendModeShapeStyle<Style>: ShapeStyle, _MWPaint where Style: ShapeStyle {
    public var style: Style
    public var blendMode: BlendMode
    @inlinable public init(style: Style, blendMode: BlendMode) { self.style = style; self.blendMode = blendMode }
    func _mwColor(_ env: EnvironmentValues) -> NSColor { (style as? _MWPaint)?._mwColor(env) ?? .labelColor }
    func _mwGradient(_ env: EnvironmentValues) -> _MWGradient? { (style as? _MWPaint)?._mwGradient(env) }
}
public struct ShadowStyle: Equatable, Sendable {
    let radius: CGFloat, x: CGFloat, y: CGFloat, inside: Bool
    public static func drop(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle { ShadowStyle(radius: radius, x: x, y: y, inside: false) }
    public static func inner(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.55), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle { ShadowStyle(radius: radius, x: x, y: y, inside: true) }
}
@frozen public struct _ShadowShapeStyle<Style>: ShapeStyle, _MWPaint where Style: ShapeStyle {
    public var style: Style
    public var shadowStyle: ShadowStyle
    @inlinable public init(style: Style, shadowStyle: ShadowStyle) { self.style = style; self.shadowStyle = shadowStyle }
    func _mwColor(_ env: EnvironmentValues) -> NSColor { (style as? _MWPaint)?._mwColor(env) ?? .labelColor }
    func _mwGradient(_ env: EnvironmentValues) -> _MWGradient? { (style as? _MWPaint)?._mwGradient(env) }
}
extension ShapeStyle {
    @inlinable public func blendMode(_ mode: BlendMode) -> some ShapeStyle { _BlendModeShapeStyle(style: self, blendMode: mode) }
    @inlinable public func shadow(_ style: ShadowStyle) -> some ShapeStyle { _ShadowShapeStyle(style: self, shadowStyle: style) }
}
public struct LinkShapeStyle: ShapeStyle, _MWPaint { public init() {}; func _mwColor(_ env: EnvironmentValues) -> NSColor { .linkColor } }
extension ShapeStyle where Self == LinkShapeStyle { public static var link: LinkShapeStyle { LinkShapeStyle() } }
public struct TintShapeStyle: ShapeStyle, _MWPaint { public init() {}; func _mwColor(_ env: EnvironmentValues) -> NSColor { env.accentColor?.nsColor ?? .controlAccentColor } }
extension ShapeStyle where Self == TintShapeStyle { public static var tint: TintShapeStyle { TintShapeStyle() } }
public struct WindowBackgroundShapeStyle: ShapeStyle, _MWPaint { public init() {}; func _mwColor(_ env: EnvironmentValues) -> NSColor { .windowBackgroundColor } }
extension ShapeStyle where Self == WindowBackgroundShapeStyle { public static var windowBackground: WindowBackgroundShapeStyle { WindowBackgroundShapeStyle() } }
extension HierarchicalShapeStyle { public static var quinary: HierarchicalShapeStyle { HierarchicalShapeStyle(id: 4) } }

public struct ButtonBorderShape: Equatable, Sendable {
    let kind: Int
    public static let automatic = ButtonBorderShape(kind: 0), capsule = ButtonBorderShape(kind: 1), roundedRectangle = ButtonBorderShape(kind: 2), circle = ButtonBorderShape(kind: 3)
    public static func roundedRectangle(radius: CGFloat) -> ButtonBorderShape { roundedRectangle }
}
public struct ButtonSizing: Hashable, Sendable { let kind: Int; public static let automatic = ButtonSizing(kind: 0), flexible = ButtonSizing(kind: 1), fitted = ButtonSizing(kind: 2) }
public struct PointerStyle: Hashable, Sendable { let kind: Int; public static let `default` = PointerStyle(kind: 0), link = PointerStyle(kind: 1), horizontalText = PointerStyle(kind: 2), grabIdle = PointerStyle(kind: 3), grabActive = PointerStyle(kind: 4) }
public struct BadgeProminence: Hashable, Sendable { let kind: Int; public static let decreased = BadgeProminence(kind: 0), standard = BadgeProminence(kind: 1), increased = BadgeProminence(kind: 2) }
public enum SidebarRowSize: Hashable, Sendable { case small, medium, large }
public struct ToolbarDefaultItemKind { let kind: Int; public static let sidebarToggle = ToolbarDefaultItemKind(kind: 0), title = ToolbarDefaultItemKind(kind: 1) }
public struct DisabledTextSelectability: TextSelectability { public static let allowsSelection = false; public init() {} }
extension TextSelectability where Self == DisabledTextSelectability { public static var disabled: DisabledTextSelectability { DisabledTextSelectability() } }

private struct AccentKey: EnvironmentKey { static var defaultValue: Color? { nil } }
private struct ScrollKey: EnvironmentKey { static var defaultValue: Bool { true } }
private struct RowSizeKey: EnvironmentKey { static var defaultValue: SidebarRowSize { .medium } }
private struct BorderKey: EnvironmentKey { static var defaultValue: ButtonBorderShape { .automatic } }
private struct ProminenceKey: EnvironmentKey { static var defaultValue: BadgeProminence { .standard } }
extension EnvironmentValues {
    public var accentColor: Color? { get { self[AccentKey.self] } set { self[AccentKey.self] = newValue } }
    public var isScrollEnabled: Bool { get { self[ScrollKey.self] } set { self[ScrollKey.self] = newValue } }
    public var sidebarRowSize: SidebarRowSize { get { self[RowSizeKey.self] } set { self[RowSizeKey.self] = newValue } }
    public var _buttonBorderShape: ButtonBorderShape { get { self[BorderKey.self] } set { self[BorderKey.self] = newValue } }
    public var badgeProminence: BadgeProminence { get { self[ProminenceKey.self] } set { self[ProminenceKey.self] = newValue } }
}

// MARK: - modifiers (ponytail: those that give the view back have no effect here)

extension View {
    /// ponytail: every scroll view inside has them, also one in another; those of the scroll bars are not kept
    public func contentMargins(_ edges: Edge.Set = .all, _ insets: EdgeInsets, for placement: ContentMarginPlacement = .automatic) -> some View {
        transformEnvironment(\._mwScroll) {
            guard placement != .scrollIndicators else { return }
            if edges.contains(.top) { $0.margins.top = insets.top }; if edges.contains(.bottom) { $0.margins.bottom = insets.bottom }
            if edges.contains(.leading) { $0.margins.leading = insets.leading }; if edges.contains(.trailing) { $0.margins.trailing = insets.trailing }
        }
    }
    public func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View { transformEnvironment(\._mwScroll) { $0.anchor = anchor } }
    public func menuIndicator(_ visibility: Visibility) -> some View { self }
    public func scrollContentBackground(_ visibility: Visibility) -> some View { self }
    public func scrollIndicatorsFlash<T>(trigger value: T) -> some View where T: Equatable { self }
    public func toolbar(removing defaultItemKind: ToolbarDefaultItemKind?) -> some View { self }
    public func buttonSizing(_ sizing: ButtonSizing) -> some View { self }
    public func pointerStyle(_ style: PointerStyle?) -> some View { self }
    public func horizontalRadioGroupLayout() -> some View { environment(\._mwRadioRow, true) }
    public func badge(_ count: Int) -> some View { modifier(BadgeModifier(text: count == 0 ? nil : Text(verbatim: "\(count)"))) }
    public func badge(_ label: Text?) -> some View { modifier(BadgeModifier(text: label)) }
    public func accessibilityHint<S>(_ hint: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol { let t = String(hint); return modifier(AccessibilityAttachmentModifier { $0.hint = t }) }
    public func popoverCore<Content>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor, arrowEdges: Edge.Set?, isDetachable: Bool, @ViewBuilder content: @escaping () -> Content) -> some View where Content: View {
        popover(isPresented: isPresented, attachmentAnchor: attachmentAnchor, arrowEdge: .top, content: content)
    }
}
/// a small text at the end of a row
struct BadgeModifier: ViewModifier {
    let text: Text?
    func body(content: Content) -> some View { HStack { content; if let text { Spacer(minLength: 4); text.font(.caption).foregroundColor(.secondary) } } }
}
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    public func accessibilityAction(named nameKey: LocalizedStringKey, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { self }
}
extension AccessibilityTraits { public static let isLink = AccessibilityTraits(rawValue: 8) }
extension Text { public func fontDesign(_ design: Font.Design?) -> Text { self } }
@frozen public struct SafeAreaPaddingModifier: ViewModifier, _MWModifier {
    public var edges: Edge.Set
    public var insets: EdgeInsets?
    public init(edges: Edge.Set = .all, insets: EdgeInsets?) { self.edges = edges; self.insets = insets }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { _PaddingLayout(edges: edges, insets: insets)._mwModify(c, content) }
}
extension View where Self: Animatable {
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _ViewOutputs() }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _ViewListOutputs() }
}
extension Section {
    @_silgen_name("$s7SwiftUI7SectionV6create10isExpanded7content6header6footerACyxq_q0_GAA7BindingVySbGSg_q_xq0_tFZ")   // (as Apple's now is: with no constraints)
    @_disfavoredOverload public static func create(isExpanded: Binding<Bool>?, content: Content, header: Parent, footer: Footer) -> Section { var s = Section(header: header, content: content, footer: footer); s.isExpanded = isExpanded; return s }
}

// MARK: - scenes

extension Scene {
    public func commandsRemoved() -> some Scene { _MWModifiedScene(content: self) { $0.menus = [] } }
    public func environmentObject<T>(_ object: T) -> some Scene where T: ObservableObject {
        _MWModifiedScene(content: self) { l in
            for w in l.windows { let c = w.make; w.make = { AnyView(c($0).environmentObject(object)) } }
            if let s = l.settings { l.settings = { AnyView(s().environmentObject(object)) } }
        }
    }
}

// MARK: - gestures

public struct GestureInputKinds: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let directTouch = GestureInputKinds(rawValue: 1), pencil = GestureInputKinds(rawValue: 2), pointer = GestureInputKinds(rawValue: 4)
    public static let all: GestureInputKinds = [.directTouch, .pencil, .pointer]
}
extension DragGesture {
    public init<T>(minimumDistance: CGFloat = 10, coordinateSpace: T, inputKinds: GestureInputKinds) where T: CoordinateSpaceProtocol { self.init(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace) }
}
public struct SpatialTapGesture: Gesture, _MWGesture {
    public struct Value: Equatable, Sendable { public var location: CGPoint }
    public var count: Int
    public var coordinateSpace: CoordinateSpace
    public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) { self.count = count; self.coordinateSpace = coordinateSpace }
    public init<T>(count: Int = 1, coordinateSpace: T) where T: CoordinateSpaceProtocol { self.init(count: count, coordinateSpace: coordinateSpace.coordinateSpace) }
    public init<T>(count: Int = 1, coordinateSpace: T, inputKinds: GestureInputKinds) where T: CoordinateSpaceProtocol { self.init(count: count, coordinateSpace: coordinateSpace.coordinateSpace) }
    public typealias Body = Never
    func _mwInstall(_ t: _MWTapNode) { t.requiredCount = count }
}
extension Optional: Gesture where Wrapped: Gesture { public typealias Value = Wrapped.Value; public typealias Body = Never }
extension Optional: _MWGesture where Wrapped: Gesture { func _mwInstall(_ t: _MWTapNode) { if let g = self { (g as? _MWGesture)?._mwInstall(t) } } }
