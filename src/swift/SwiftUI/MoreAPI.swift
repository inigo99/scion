// More of the SwiftUI surface that apps (Maccy 2.8, #137) import. ponytail: the ones that need the host (dragging out of an app,
// file importers, accessibility actions) are accepted and have no effect yet; the others work.
import Foundation
import AppKit
import UniformTypeIdentifiers

// MARK: - key presses

public struct KeyPress {
    public struct Phases: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let down = Phases(rawValue: 1)
        public static let `repeat` = Phases(rawValue: 2)
        public static let up = Phases(rawValue: 4)
        public static let all: Phases = [.down, .repeat, .up]
    }
    public enum Result: Sendable { case handled, ignored }
    public var phase: Phases
    public var key: KeyEquivalent
    public var characters: String
    public var modifiers: EventModifiers
}
extension View {
    public func onKeyPress(phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        modifier(_MWWrap { n, _ in n.keyPress.append((phases, action)); return n })
    }
    public func onKeyPress(_ key: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View {
        onKeyPress { $0.key == key ? action() : .ignored }
    }
}

// MARK: - drag and drop (files from the desktop; ponytail: nothing can be dragged from a SwiftUI view)

public enum DropOperation: Int, Sendable { case cancel, forbidden, copy, move, delete }
public struct DropProposal {
    public var operation: DropOperation
    public init(operation: DropOperation) { self.operation = operation }
}
public struct DropInfo {
    public let location: CGPoint
    let urls: [URL]
    var items: [_MWDragged] = []   // what is not a file: from a view, or from an AppKit view of the app
    public func hasItemsConforming(to contentTypes: [UTType]) -> Bool { urls.contains { _mwAccepts($0, contentTypes) } || items.contains { $0.fits(contentTypes) } }
    public func itemProviders(for contentTypes: [UTType]) -> [NSItemProvider] { urls.filter { _mwAccepts($0, contentTypes) }.compactMap { NSItemProvider(contentsOf: $0) } + items.filter { $0.fits(contentTypes) }.map(\.provider) }
}
/// a file is accepted as a file URL, or as what is in it
func _mwAccepts(_ u: URL, _ types: [UTType]) -> Bool {
    let mine = UTType(filenameExtension: u.pathExtension) ?? .data
    return types.contains { UTType.fileURL.conforms(to: $0) || mine.conforms(to: $0) || $0 == .item || $0 == .content || $0 == .data }
}
struct _MWDrop { let types: [UTType]; let targeted: Binding<Bool>?; let delegate: (any DropDelegate)?; let perform: (DropInfo) -> Bool }
public protocol DropDelegate {
    func validateDrop(info: DropInfo) -> Bool
    func performDrop(info: DropInfo) -> Bool
    func dropEntered(info: DropInfo)
    func dropUpdated(info: DropInfo) -> DropProposal?
    func dropExited(info: DropInfo)
}
extension DropDelegate {
    public func validateDrop(info: DropInfo) -> Bool { true }
    public func dropEntered(info: DropInfo) {}
    public func dropUpdated(info: DropInfo) -> DropProposal? { nil }
    public func dropExited(info: DropInfo) {}
}
extension View {
    public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider]) -> Bool) -> some View {
        onDrop(of: supportedContentTypes, isTargeted: isTargeted) { p, _ in action(p) }
    }
    public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider], CGPoint) -> Bool) -> some View {
        modifier(_MWWrap { n, _ in n.drop = _MWDrop(types: supportedContentTypes, targeted: isTargeted, delegate: nil) { action($0.itemProviders(for: supportedContentTypes), $0.location) }; return n })
    }
    public func onDrop(of supportedContentTypes: [UTType], delegate: DropDelegate) -> some View {
        modifier(_MWWrap { n, _ in n.drop = _MWDrop(types: supportedContentTypes, targeted: nil, delegate: delegate) { delegate.performDrop(info: $0) }; return n })
    }
    /// ponytail: what follows the pointer is the view itself, whatever the preview
    public func onDrag<V>(_ data: @escaping () -> NSItemProvider, @ViewBuilder preview: () -> V) -> some View where V: View { onDrag(data) }
}

// MARK: - dialogs, text input and commands

extension View {
    public func dialogSuppressionToggle(isSuppressed: Binding<Bool>) -> some View { self }
    public func fileDialogDefaultDirectory(_ defaultDirectory: URL?) -> some View { transformEnvironment(\._mwDialog) { $0.directory = defaultDirectory } }
    public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        _mwImporter(isPresented, allowedContentTypes, many: false) { if let u = $0.first { onCompletion(.success(u)) } }
    }
    public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View {
        _mwImporter(isPresented, allowedContentTypes, many: allowsMultipleSelection) { if !$0.isEmpty { onCompletion(.success($0)) } }
    }
    /// an open panel while isPresented is true; cancelling it tells nothing, as Apple's does
    func _mwImporter(_ shown: Binding<Bool>, _ types: [UTType], many: Bool, _ done: @escaping ([URL]) -> Void) -> some View {
        modifier(_MWWrap { n, c in
            guard shown.wrappedValue else { c.host.dismissed(c.path + "#import"); return n }
            let dialog = c.env._mwDialog
            c.host.presentOnce(c.path + "#import") {
                shown.wrappedValue = false
                let p = NSOpenPanel(); dialog.set(p)
                p.allowsMultipleSelection = many
                p.canChooseDirectories = types.contains(.folder) || types.contains(.directory)
                p.canChooseFiles = types.contains { $0 != .folder && $0 != .directory }
                p.allowedContentTypes = types.filter { $0 != .folder && $0 != .directory }
                done(Int(p.runModal()) == 1 ? p.urls : [])
            }
            return n
        })
    }
    public func disableAutocorrection(_ disable: Bool?) -> some View { self }
    public func onDeleteCommand(perform action: (() -> Void)?) -> some View {
        modifier(_MWWrap { n, _ in
            guard let f = action else { return n }
            n.keyPress.append((.down, { guard $0.modifiers.isEmpty, $0.key == .delete || $0.key == .deleteForward || $0.key.character == "\u{7f}" else { return .ignored }; f(); return .handled })); n.commands.append(("delete:", f)); return n
        })
    }
}

// MARK: - controls and layout

public struct ControlGroup<Content>: View where Content: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { content }
}

public struct ContentMarginPlacement: Hashable, Sendable {
    let kind: Int
    public static let automatic = ContentMarginPlacement(kind: 0)
    public static let scrollContent = ContentMarginPlacement(kind: 1)
    public static let scrollIndicators = ContentMarginPlacement(kind: 2)
}
extension View {
    public func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic) -> some View { contentMargins(edges, EdgeInsets(top: length ?? 0, leading: length ?? 0, bottom: length ?? 0, trailing: length ?? 0), for: placement) }
}

extension EnvironmentValues {
    public var imageScale: Image.Scale { get { self[_MWImageScaleKey.self] } set { self[_MWImageScaleKey.self] = newValue } }
}
private struct _MWImageScaleKey: EnvironmentKey { static var defaultValue: Image.Scale { .medium } }

// MARK: - coordinate spaces

public protocol CoordinateSpaceProtocol { var coordinateSpace: CoordinateSpace { get } }
public struct LocalCoordinateSpace: CoordinateSpaceProtocol {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .local }
}
public struct GlobalCoordinateSpace: CoordinateSpaceProtocol {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .global }
}
extension CoordinateSpace: CoordinateSpaceProtocol { public var coordinateSpace: CoordinateSpace { self } }
extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace { public static var local: LocalCoordinateSpace { LocalCoordinateSpace() } }
extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace { public static var global: GlobalCoordinateSpace { GlobalCoordinateSpace() } }
extension GeometryProxy {
    public func frame<T>(in coordinateSpace: T) -> CGRect where T: CoordinateSpaceProtocol { frame(in: coordinateSpace.coordinateSpace) }
}
extension DragGesture {
    public init<T>(minimumDistance: CGFloat = 10, coordinateSpace: T) where T: CoordinateSpaceProtocol {
        self.init(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace.coordinateSpace)
    }
}

// MARK: - shapes

@frozen public struct RectangleCornerRadii: Equatable, Sendable {
    public var topLeading: CGFloat, bottomLeading: CGFloat, bottomTrailing: CGFloat, topTrailing: CGFloat
    public init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) {
        self.topLeading = topLeading; self.bottomLeading = bottomLeading; self.bottomTrailing = bottomTrailing; self.topTrailing = topTrailing
    }
}
extension RectangleCornerRadii {
    public init(topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat) {
        self.init(topLeading: topLeft, bottomLeading: bottomLeft, bottomTrailing: bottomRight, topTrailing: topRight)
    }
}
/// a rectangle with a radius of its own at each corner (right-to-left layouts are not mirrored)
public struct UnevenRoundedRectangle: Shape {
    public var cornerRadii: RectangleCornerRadii
    public var style: RoundedCornerStyle
    public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) { self.cornerRadii = cornerRadii; self.style = style }
    public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0,
                style: RoundedCornerStyle = .continuous) {
        self.init(cornerRadii: RectangleCornerRadii(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius,
                                                    bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius), style: style)
    }
    public func path(in rect: CGRect) -> Path {
        let h = min(rect.width, rect.height) / 2
        let tl = min(max(cornerRadii.topLeading, 0), h), tr = min(max(cornerRadii.topTrailing, 0), h)
        let br = min(max(cornerRadii.bottomTrailing, 0), h), bl = min(max(cornerRadii.bottomLeading, 0), h)
        let k: CGFloat = 0.5522847498   // a cubic Bezier close to a quarter circle
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + tr), control1: CGPoint(x: rect.maxX - tr + k * tr, y: rect.minY), control2: CGPoint(x: rect.maxX, y: rect.minY + tr - k * tr))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        p.addCurve(to: CGPoint(x: rect.maxX - br, y: rect.maxY), control1: CGPoint(x: rect.maxX, y: rect.maxY - br + k * br), control2: CGPoint(x: rect.maxX - br + k * br, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
        p.addCurve(to: CGPoint(x: rect.minX, y: rect.maxY - bl), control1: CGPoint(x: rect.minX + bl - k * bl, y: rect.maxY), control2: CGPoint(x: rect.minX, y: rect.maxY - bl + k * bl))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        p.addCurve(to: CGPoint(x: rect.minX + tl, y: rect.minY), control1: CGPoint(x: rect.minX, y: rect.minY + tl - k * tl), control2: CGPoint(x: rect.minX + tl - k * tl, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
/// background(_:in:) of any shape (the one of an InsettableShape is _InsettableBackgroundShapeModifier); apps inline it, so the type has to exist
@frozen public struct _BackgroundShapeModifier<Style, Bounds>: ViewModifier, _MWModifier where Style: ShapeStyle, Bounds: Shape {
    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle
    @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle) { self.style = style; self.shape = shape; self.fillStyle = fillStyle }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let bg = _ShapeView(shape: shape, style: style, fillStyle: fillStyle)
        return content(c).enumerated().map { i, n in _MWDecorNode(n, below: _mwResolve(bg, c.child("bs\(i)")), above: [], alignment: .center) }
    }
}
extension View {
    @inlinable public func background<S, T>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View where S: ShapeStyle, T: Shape {
        modifier(_BackgroundShapeModifier(style: style, shape: shape, fillStyle: fillStyle))
    }
}

// MARK: - geometry changes

/// onGeometryChange(for:of:action:). the action runs with the first geometry and each time the value changes
@frozen public struct _GeometryActionModifier<Value>: ViewModifier, _MWModifier {
    public var value: (GeometryProxy) -> Value
    public var action: (Value) -> Void
    @inlinable public init(value: @escaping (GeometryProxy) -> Value, action: @escaping (Value) -> Void) { self.value = value; self.action = action }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let v = value, a = action, key = c.path + "#geometry"
        let bg = GeometryReader { [weak host = c.host] p in
            let new = v(p)
            func same<T: Equatable>(_ x: T) -> Bool { x == (host?.store[key] as? T) }
            if let host = host, !host.bounds.isEmpty, host.store[key] == nil || (new as? any Equatable).map({ !same($0) }) ?? false { host.store[key] = new; DispatchQueue.main.async { a(new) } }
            return Color.clear
        }
        return content(c).enumerated().map { i, n in _MWDecorNode(n, below: _mwResolve(bg, c.child("ga\(i)")), above: [], alignment: .center) }
    }
}
extension View {
    @inlinable public func onGeometryChange<T>(for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View where T: Equatable {
        modifier(_GeometryActionModifier(value: transform, action: action))
    }
}

// MARK: - styles and colors

extension Text {
    public struct LineStyle: Hashable {
        public struct Pattern: Hashable, Sendable { let kind: Int; public static let solid = Pattern(kind: 0), dot = Pattern(kind: 1), dash = Pattern(kind: 2), dashDot = Pattern(kind: 3), dashDotDot = Pattern(kind: 4) }
        public var pattern: Pattern
        public var color: Color?
        public init(pattern: Pattern = .solid, color: Color? = nil) { self.pattern = pattern; self.color = color }
        public static var single: LineStyle { LineStyle() }
        public static func single(pattern: Pattern = .solid, color: Color? = nil) -> LineStyle { LineStyle(pattern: pattern, color: color) }
    }
}
extension Color {
    public var cgColor: CGColor? { nsColor.cgColor }
}
/// ShapeStyle.fill: the faint fill of controls
@frozen public struct FillShapeStyle: ShapeStyle, _MWPaint {
    public init() {}
    func _mwColor(_ env: EnvironmentValues) -> NSColor { NSColor.labelColor.withAlphaComponent(0.1) }
}
extension ShapeStyle where Self == FillShapeStyle { public static var fill: FillShapeStyle { FillShapeStyle() } }

// MARK: - accessibility actions

public struct AccessibilityActionKind: Equatable, Sendable {
    let kind: Int
    public static let `default` = AccessibilityActionKind(kind: 0)
    public static let escape = AccessibilityActionKind(kind: 1)
    public static let delete = AccessibilityActionKind(kind: 2)
    public static let showMenu = AccessibilityActionKind(kind: 3)
}
extension View {
    public func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { modifier(AccessibilityAttachmentModifier()) }
}
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    public func accessibilityHidden(_ hidden: Bool) -> ModifiedContent<Content, Modifier> { self }
    public func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { self }
    public func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { self }
}
