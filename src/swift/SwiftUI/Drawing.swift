// Canvas and GraphicsContext, ImageRenderer, and the effects that need a layer of their own (blendMode, mask, compositingGroup).
import Foundation
import AppKit

// MARK: - layers

/// what `draw` paints in `r`, as an image at 2x (y down, as the views draw)
func _mwLayer(_ r: CGRect, scale: CGFloat = 2, _ draw: (CGContext) -> Void) -> CGImage? {
    let w = Int(ceil(r.width * scale)), h = Int(ceil(r.height * scale))
    guard w > 0, h > 0, w < 16384, h < 16384, let cs = CGColorSpaceCreateDeviceRGB(),
          let g = CGBitmapContextCreate(nil, w, h, 8, 0, cs, 1 /* premultiplied last */) else { return nil }
    CGContextTranslateCTM(g, 0, CGFloat(h)); CGContextScaleCTM(g, scale, -scale); CGContextTranslateCTM(g, -r.minX, -r.minY)
    let saved = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
    draw(g)
    NSGraphicsContext.current = saved
    return CGBitmapContextCreateImage(g)
}
/// draws an image made by _mwLayer back in its place
func _mwDrawLayer(_ g: CGContext, _ i: CGImage, _ r: CGRect, _ m: CGBlendMode = .normal) {
    CGContextSaveGState(g)
    CGContextSetBlendMode(g, m)
    CGContextTranslateCTM(g, r.minX, r.maxY); CGContextScaleCTM(g, 1, -1)
    CGContextDrawImage(g, CGRect(origin: .zero, size: r.size), i)
    CGContextRestoreGState(g)
}
/// a node drawn apart, then put on what is under it
final class _MWLayerNode: _MWNode {
    let put: (CGContext, CGRect, CGImage) -> Void
    init(_ n: _MWNode, _ put: @escaping (CGContext, CGRect, CGImage) -> Void) { self.put = put; super.init([n]) }
    override func size(_ p: _MWProposal) -> CGSize { children[0].size(p) }
    override func place(_ r: CGRect) { frame = r; children[0].place(r) }
    override func draw(_ g: CGContext) {
        guard !isHidden, let i = _mwLayer(frame, { super.draw($0) }) else { return }
        put(g, frame, i)
    }
    override var isSpacer: Bool { children[0].isSpacer }
}

public enum BlendMode: Hashable, Sendable {
    case normal, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight, difference, exclusion
    case hue, saturation, color, luminosity, sourceAtop, destinationOver, destinationOut, plusDarker, plusLighter
    var cg: CGBlendMode {
        switch self {
        case .normal: return .normal
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .darken: return .darken
        case .lighten: return .lighten
        case .colorDodge: return .colorDodge
        case .colorBurn: return .colorBurn
        case .softLight: return .softLight
        case .hardLight: return .hardLight
        case .difference: return .difference
        case .exclusion: return .exclusion
        case .hue: return .hue
        case .saturation: return .saturation
        case .color: return .color
        case .luminosity: return .luminosity
        case .sourceAtop: return .sourceAtop
        case .destinationOver: return .destinationOver
        case .destinationOut: return .destinationOut
        case .plusDarker: return .plusDarker
        case .plusLighter: return .plusLighter
        }
    }
}
@frozen public struct _BlendModeEffect: ViewModifier, Equatable, _MWModifier {
    public var blendMode: BlendMode
    @inlinable public init(blendMode: BlendMode) { self.blendMode = blendMode }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let m = blendMode.cg
        return content(c).map { _MWLayerNode($0) { g, r, i in _mwDrawLayer(g, i, r, m) } }
    }
}
@frozen public struct _CompositingGroupEffect: ViewModifier, Equatable, _MWModifier {
    @inlinable public init() {}
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        content(c).map { _MWLayerNode($0) { g, r, i in _mwDrawLayer(g, i, r) } }
    }
}
/// the content where the mask is opaque
@frozen public struct _MaskEffect<Mask>: ViewModifier, _MWModifier where Mask: View {
    public var mask: Mask
    @inlinable public init(mask: Mask) { self.mask = mask }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { _mwMasked(content(c), mask, .center, c) }
}
@frozen public struct _MaskAlignmentEffect<Mask>: ViewModifier, _MWModifier where Mask: View {
    public var alignment: Alignment
    public var mask: Mask
    @inlinable public init(alignment: Alignment, mask: Mask) { self.alignment = alignment; self.mask = mask }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { _mwMasked(content(c), mask, alignment, c) }
}
private func _mwMasked<Mask: View>(_ nodes: [_MWNode], _ mask: Mask, _ a: Alignment, _ c: _MWContext) -> [_MWNode] {
    nodes.enumerated().map { k, n in
        let m = _mwOne(_mwResolve(mask, c.child("mask\(k)")))
        return _MWLayerNode(n) { g, r, i in
            m.place(_mwAlign(m.size(_MWProposal(r.size)), in: r, a))
            let both = _mwLayer(r) { b in
                _mwDrawLayer(b, i, r)
                if let mi = _mwLayer(r, { m.render($0) }) { _mwDrawLayer(b, mi, r, .destinationIn) }
            }
            if let both = both { _mwDrawLayer(g, both, r) }
        }
    }
}
@frozen public struct _TransformEffect: ViewModifier, Equatable, _MWModifier {
    public var transform: CGAffineTransform
    @inlinable public init(transform: CGAffineTransform) { self.transform = transform }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        let t = transform
        return content(c).map { _MWMatrixNode($0, t) }
    }
}
/// ponytail: drawn transformed; clicks go to where it was
final class _MWMatrixNode: _MWNode {
    let t: CGAffineTransform
    init(_ n: _MWNode, _ t: CGAffineTransform) { self.t = t; super.init([n]) }
    override func size(_ p: _MWProposal) -> CGSize { children[0].size(p) }
    override func place(_ r: CGRect) { frame = r; children[0].place(r) }
    override func draw(_ g: CGContext) {
        CGContextSaveGState(g)
        CGContextTranslateCTM(g, frame.minX, frame.minY); CGContextConcatCTM(g, t); CGContextTranslateCTM(g, -frame.minX, -frame.minY)
        super.draw(g)
        CGContextRestoreGState(g)
    }
}
extension View {
    @inlinable public func blendMode(_ blendMode: BlendMode) -> some View { modifier(_BlendModeEffect(blendMode: blendMode)) }
    @inlinable public func compositingGroup() -> some View { modifier(_CompositingGroupEffect()) }
    @inlinable public func mask<Mask>(_ mask: Mask) -> some View where Mask: View { modifier(_MaskEffect(mask: mask)) }
    @inlinable public func mask<Mask>(alignment: Alignment = .center, @ViewBuilder _ mask: () -> Mask) -> some View where Mask: View {
        modifier(_MaskAlignmentEffect(alignment: alignment, mask: mask()))
    }
    @inlinable public func transformEffect(_ transform: CGAffineTransform) -> some View { modifier(_TransformEffect(transform: transform)) }
}

// MARK: - Canvas

/// fills a path; one that is the outline of another (strokedPath) is that one stroked
func _mwFill(_ g: CGContext, _ p: Path, _ color: NSColor, eo: Bool = false, gradient: _MWGradient? = nil, in box: CGRect = .zero) {
    if case .stroked(let s) = p.storage { _mwStroke(g, s.path, color, s.style); return }
    CGContextSaveGState(g)
    CGContextAddPath(g, p.cgPath)
    if let gradient {
        if eo { CGContextEOClip(g) } else { CGContextClip(g) }
        gradient.paint(box); CGContextRestoreGState(g); return
    }
    CGContextSetFillColorWithColor(g, color.cgColor)
    if eo { CGContextEOFillPath(g) } else { CGContextFillPath(g) }
    CGContextRestoreGState(g)
}
@frozen public struct GraphicsContext {
    @usableFromInline final class Storage {
        let g: CGContext, env: EnvironmentValues
        var blend = CGBlendMode.normal, alpha: CGFloat = 1
        init(_ g: CGContext, _ env: EnvironmentValues) { self.g = g; self.env = env }
    }
    @usableFromInline var storage: Storage
    init(_ g: CGContext, _ env: EnvironmentValues) { storage = Storage(g, env) }
    private mutating func own() {   // a copy of a context has its own settings
        guard !isKnownUniquelyReferenced(&storage) else { return }
        let s = Storage(storage.g, storage.env); s.blend = storage.blend; s.alpha = storage.alpha; storage = s
    }

    @frozen public struct BlendMode: RawRepresentable, Equatable, Sendable {   // CGBlendMode's values
        public let rawValue: Int32
        @inlinable public init(rawValue: Int32) { self.rawValue = rawValue }
        @inlinable public static var normal: BlendMode { BlendMode(rawValue: CGBlendMode.normal.rawValue) }
        @inlinable public static var multiply: BlendMode { BlendMode(rawValue: CGBlendMode.multiply.rawValue) }
        @inlinable public static var clear: BlendMode { BlendMode(rawValue: CGBlendMode.clear.rawValue) }
        @inlinable public static var destinationOut: BlendMode { BlendMode(rawValue: CGBlendMode.destinationOut.rawValue) }
    }
    public var blendMode: GraphicsContext.BlendMode {
        get { BlendMode(rawValue: storage.blend.rawValue) }
        set { own(); storage.blend = CGBlendMode(rawValue: newValue.rawValue) ?? .normal }
    }
    public var opacity: Double {
        get { Double(storage.alpha) }
        set { own(); storage.alpha = CGFloat(newValue) }
    }
    public struct Shading: Sendable {
        let color: @Sendable (EnvironmentValues) -> NSColor
        public static var foreground: GraphicsContext.Shading { Shading { ForegroundStyle()._mwColor($0) } }
        public static func color(_ color: Color) -> GraphicsContext.Shading { let c = UncheckedColor(c: color); return Shading { _ in c.c.nsColor } }
    }
    private struct UncheckedColor: @unchecked Sendable { let c: Color }
    private func paint(_ f: (CGContext) -> Void) {
        CGContextSaveGState(storage.g); CGContextSetBlendMode(storage.g, storage.blend); CGContextSetAlpha(storage.g, storage.alpha)
        f(storage.g); CGContextRestoreGState(storage.g)
    }
    public func fill(_ path: Path, with shading: GraphicsContext.Shading, style: FillStyle = FillStyle()) {
        paint { _mwFill($0, path, shading.color(storage.env), eo: style.isEOFilled) }
    }
    public func stroke(_ path: Path, with shading: GraphicsContext.Shading, style: StrokeStyle) { paint { _mwStroke($0, path, shading.color(storage.env), style) } }
    public func stroke(_ path: Path, with shading: GraphicsContext.Shading, lineWidth: CGFloat = 1) { stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth)) }
}
/// ponytail: symbols are kept and cannot be drawn (resolveSymbol); it draws when the views do, on the main thread
public struct Canvas<Symbols> where Symbols: View {
    public var symbols: Symbols
    public var renderer: (inout GraphicsContext, CGSize) -> Void
    public var isOpaque: Bool, colorMode: ColorRenderingMode, rendersAsynchronously: Bool
}
extension Canvas where Symbols == EmptyView {
    public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {
        symbols = EmptyView(); self.renderer = renderer; isOpaque = opaque; self.colorMode = colorMode; self.rendersAsynchronously = rendersAsynchronously
    }
}
extension Canvas: View, _MWResolvable {
    public typealias Body = Never
    public var body: Never { _primitive("Canvas") }
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let env = c.env, draw = renderer
        // a layer of its own: what it clears or cuts out is only what it drew
        return [_MWDrawNode(ideal: nil) { g, r in
            guard let i = _mwLayer(r, { l in
                CGContextTranslateCTM(l, r.minX, r.minY); CGContextClipToRect(l, CGRect(origin: .zero, size: r.size))
                var x = GraphicsContext(l, env); draw(&x, r.size)
            }) else { return }
            _mwDrawLayer(g, i, r)
        }]
    }
}

// MARK: - a view as an image

@MainActor @preconcurrency final public class ImageRenderer<Content>: ObservableObject where Content: View {
    public let objectWillChange = PassthroughSubject<Void, Never>()
    @preconcurrency @MainActor final public var content: Content { didSet { objectWillChange.send() } }
    @preconcurrency @MainActor final public var proposedSize = ProposedViewSize.unspecified
    @preconcurrency @MainActor final public var scale: CGFloat = 1
    @preconcurrency @MainActor final public var isOpaque = false
    @preconcurrency @MainActor public init(content view: Content) { content = view }
    /// the view laid out alone, y down, and its size
    private func laidOut() -> (_MWNode, CGSize) {
        let host = _MWHostView(frame: .zero)
        let n = _mwOne(_mwResolve(content, _MWContext(host: host, env: host.environment, path: "")), axis: .vertical)
        _MWStackNode.pass += 1
        let s = n.size(_MWProposal(width: proposedSize.width, height: proposedSize.height))
        n.place(CGRect(origin: .zero, size: s))
        return (n, s)
    }
    @preconcurrency @MainActor final public func render(rasterizationScale: CGFloat = 1, renderer: (CGSize, (CGContext) -> Void) -> Void) {
        let (n, s) = laidOut()
        renderer(s) { g in
            guard let i = _mwLayer(CGRect(origin: .zero, size: s), scale: max(1, rasterizationScale), { n.render($0) }) else { return }
            CGContextDrawImage(g, CGRect(origin: .zero, size: s), i)
        }
    }
    @preconcurrency @MainActor final public var cgImage: CGImage? {
        let (n, s) = laidOut()
        return _mwLayer(CGRect(origin: .zero, size: s), scale: scale) { n.render($0) }
    }
    @preconcurrency @MainActor final public var nsImage: NSImage? { cgImage.map { NSImage(cgImage: $0, size: laidOut().1) } }
}
