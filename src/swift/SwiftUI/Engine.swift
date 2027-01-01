// The engine: views are resolved into a tree of nodes (_MWNode) every time something changes; nodes are laid out
// with SwiftUI's rule (the parent proposes a size, the child picks its own, the parent places it) and drawn by the
// hosting view (_MWHostView, an NSView). State (@State, @StateObject) lives in the host keyed by the view's path.
// ponytail: the whole tree is rebuilt on each change (no diffing); fine for the window-sized UIs of apps.
import Foundation
import AppKit
import Combine
import Observation
@_spi(Reflection) import Swift

// MARK: - resolution

final class _MWContext {
    let host: _MWHostView
    var env: EnvironmentValues
    var path: String
    /// the content each enclosing ViewModifier's body(content:) stands for (innermost last)
    var modifierContent: [(_MWContext) -> [_MWNode]] = []
    init(host: _MWHostView, env: EnvironmentValues, path: String) { self.host = host; self.env = env; self.path = path }
    func child(_ p: String) -> _MWContext {
        let c = _MWContext(host: host, env: env, path: path + "/" + p)
        c.modifierContent = modifierContent
        return c
    }
    func with(env e: EnvironmentValues) -> _MWContext {
        let c = _MWContext(host: host, env: e, path: path)
        c.modifierContent = modifierContent
        return c
    }
}

/// views the engine draws itself
protocol _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode]
}
/// modifiers the engine applies itself
protocol _MWModifier {
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode]
}

func _mwResolve<V: View>(_ view: V, _ c: _MWContext) -> [_MWNode] {
    let nodes = _mwResolveNodes(view, c)
    for n in nodes where n.id == nil { n.id = c.path }   // (the innermost view's path: resolution goes outwards)
    return nodes
}
private func _mwResolveNodes<V: View>(_ view: V, _ c: _MWContext) -> [_MWNode] {
    if _mwTraceResolve { fputs("[resolve] \(c.path) \(V.self)\n".prefix(300) + "\n", stderr) }
    if let r = view as? _MWResolvable { return r._mwNodes(c) }
    if let r = view as? any NSViewRepresentable { return _mwRepresent(r, c) }
    if let r = view as? any NSViewControllerRepresentable { return _mwRepresentController(r, c) }
    if V.Body.self == Never.self { _mwUnsupported(V.self); return [] }
    var v = view
    _mwBindProperties(&v, c)
    if let a = v as? any Animatable, !(v is any Shape) {   // (a shape animates in its node)
        func open<A: Animatable>(_ a: A) -> V { _mwAnimated(a, c) as! V }
        v = open(a)
    }
    return _mwResolve(v.body, c.child("b"))
}
/// a primitive view scion does not draw yet: said once per type on stderr
nonisolated(unsafe) var _mwUnsupportedSeen = Set<ObjectIdentifier>()
func _mwUnsupported(_ t: Any.Type) {
    if _mwUnsupportedSeen.insert(ObjectIdentifier(t)).inserted { fputs("[scion] SwiftUI: unsupported view: \(t)\n", stderr) }
}
func _mwResolveAny(_ v: Any, _ c: _MWContext) -> [_MWNode] {
    guard let v = v as? any View else { _mwUnsupported(type(of: v)); return [] }
    return _mwResolve(v, c)
}

/// binds every dynamic property of a view (state, environment, observed objects) before its body runs
func _mwBindProperties<V>(_ v: inout V, _ c: _MWContext) {
    withUnsafeMutablePointer(to: &v) { p in _mwBindFields(V.self, UnsafeMutableRawPointer(p), c, c.path) }
}
private func _mwBindFields(_ t: Any.Type, _ base: UnsafeMutableRawPointer, _ c: _MWContext, _ key: String) {
    _forEachField(of: t, options: []) { _, offset, ft, _ in
        let k = "\(key)#\(offset)"
        if let d = ft as? _MWDynamic.Type { _mwBindOne(d, base + offset, c, k) }
        else if ft is DynamicProperty.Type { _mwBindFields(ft, base + offset, c, k) }
        return true
    }
}
private func _mwBindOne<T: _MWDynamic>(_ t: T.Type, _ p: UnsafeMutableRawPointer, _ c: _MWContext, _ key: String) {
    p.assumingMemoryBound(to: T.self).pointee._mwBind(c, key: key)
}

extension EmptyView: _MWResolvable { func _mwNodes(_ c: _MWContext) -> [_MWNode] { [] } }
extension Never: _MWResolvable { func _mwNodes(_ c: _MWContext) -> [_MWNode] { [] } }
extension TupleView: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let m = Mirror(reflecting: value)
        if m.displayStyle != .tuple { return _mwResolveAny(value, c.child("0")) }
        var out: [_MWNode] = []
        for (i, ch) in m.children.enumerated() { out += _mwResolveAny(ch.value, c.child("\(i)")) }
        return out
    }
}
extension _ConditionalContent: _MWResolvable where TrueContent: View, FalseContent: View {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        switch storage {
        case .trueContent(let v): return _mwResolve(v, c.child("t"))
        case .falseContent(let v): return _mwResolve(v, c.child("f"))
        }
    }
}
extension Optional: _MWResolvable where Wrapped: View {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] { self.map { _mwResolve($0, c.child("s")) } ?? [] }
}
extension AnyView: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] { _mwResolve(storage.view, c.child(String(describing: type(of: storage.view)))) }
}
extension Group: _MWResolvable where Content: View {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] { _mwResolve(content, c) }
}
extension IDView: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] { _mwResolve(content, c.child("id:\(id)")) }
}
extension ForEach: _MWResolvable where Content: View {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        var out: [_MWNode] = []
        for e in data {
            let id = idGenerator(e)
            let nodes = _mwResolve(content(e), c.child("e:\(id)"))
            for n in nodes where n.tag == nil { n.tag = AnyHashable(id) }   // Picker/TabView rows default to their id
            out += nodes
        }
        return out
    }
}
extension ModifiedContent: _MWResolvable where Content: View, Modifier: ViewModifier {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let content = self.content
        let inner: (_MWContext) -> [_MWNode] = { _mwResolve(content, $0.child("c")) }
        if let m = modifier as? _MWModifier { return m._mwModify(c, inner) }
        if Modifier.Body.self == Never.self { _mwUnsupported(Modifier.self); return inner(c) }
        // a ViewModifier written by the app: its body(content:) stands for the content
        var m = modifier
        _mwBindProperties(&m, c)
        if let a = m as? any Animatable {
            func open<A: Animatable>(_ a: A) -> Modifier { _mwAnimated(a, c) as! Modifier }
            m = open(a)
        }
        let mc = c.child("m")
        mc.modifierContent.append({ cc in inner(cc) })
        return _mwResolve(m.body(content: _ViewModifier_Content<Modifier>()), mc)
    }
}
extension _ViewModifier_Content: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        guard let f = c.modifierContent.last else { return [] }
        let cc = c.child("mc")
        cc.modifierContent.removeLast()
        return f(cc)
    }
}
extension _EnvironmentKeyWritingModifier: _MWModifier {
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        var e = c.env; e[keyPath: keyPath] = value
        return content(c.with(env: e))
    }
}
extension _EnvironmentKeyTransformModifier: _MWModifier {
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        var e = c.env; transform(&e[keyPath: keyPath])
        return content(c.with(env: e))
    }
}
extension EmptyModifier: _MWModifier {
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { content(c) }
}

/// a modifier that wraps each node of its content (padding, frame, background...)
struct _MWWrap: ViewModifier, _MWModifier {
    typealias Body = Never
    let make: (_MWNode, _MWContext) -> _MWNode
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] {
        content(c).map { make($0, c) }
    }
}

// MARK: - nodes and layout

struct _MWProposal {
    var width: CGFloat?
    var height: CGFloat?
    static let ideal = _MWProposal(width: nil, height: nil)
    init(width: CGFloat?, height: CGFloat?) { self.width = width; self.height = height }
    init(_ s: CGSize) { width = s.width; height = s.height }
    func main(_ a: Axis) -> CGFloat? { a == .horizontal ? width : height }
    func cross(_ a: Axis) -> CGFloat? { a == .horizontal ? height : width }
    static func along(_ a: Axis, main: CGFloat?, cross: CGFloat?) -> _MWProposal {
        a == .horizontal ? _MWProposal(width: main, height: cross) : _MWProposal(width: cross, height: main)
    }
    func inset(_ w: CGFloat, _ h: CGFloat) -> _MWProposal {
        _MWProposal(width: width.map { max(0, $0 - w) }, height: height.map { max(0, $0 - h) })
    }
}
extension CGSize {
    func main(_ a: Axis) -> CGFloat { a == .horizontal ? width : height }
    func cross(_ a: Axis) -> CGFloat { a == .horizontal ? height : width }
    static func along(_ a: Axis, main: CGFloat, cross: CGFloat) -> CGSize {
        a == .horizontal ? CGSize(width: main, height: cross) : CGSize(width: cross, height: main)
    }
}

/// a node of the resolved tree; the base class lays its children on top of each other (like ZStack)
class _MWNode {
    var frame = CGRect.zero        // host coordinates (flipped: y down)
    var children: [_MWNode]
    var tag: AnyHashable?           // .tag(_:) / ForEach id: Picker and TabView selection
    var priority: Double = 0        // .layoutPriority(_:)
    var help: String?
    var keyPress: [(KeyPress.Phases, (KeyPress) -> KeyPress.Result)] = []   // .onKeyPress, innermost first
    var drop: _MWDrop?              // .onDrop
    var commands: [(name: String, act: () -> Void)] = []   // .onCommand, .copyable: what menus and keys ask of the view
    var onKeys: ((NSEventModifierFlags) -> Void)?   // .onModifierKeysChanged
    var drag: (() -> [_MWDragged])?   // .draggable, .onDrag
    var move: _MWRowMove?           // a row of a ForEach with .onMove
    var hover: [(key: String, tell: (CGPoint?) -> Void, moves: Bool)] = []   // .onHover, .onContinuousHover: the point in the view, nil when the mouse leaves
    var focus: _MWFocus?            // .focused
    var ax: _MWAX?                  // .accessibilityLabel and the like
    var isHidden = false
    var onSelection = false         // in the chosen row of a list: letters and symbols are white
    var menu: (() -> [_MWNode])?    // .contextMenu
    var rowMenu: (([AnyHashable]) -> [_MWNode])?, rowAction: (([AnyHashable]) -> Void)?   // .contextMenu(forSelectionType:)
    var traits: [String: Any] = [:]  // tabItem, listRowInsets...
    var alignment = Alignment.center
    /// the path of the view that made the node: an animation matches the nodes of two trees by it
    var id: String?
    /// a transition in progress (Animation.swift)
    var fx: _MWFxState?
    /// an animated node's own values (opacity, rotation...) as it was made, while an animation changes them
    var animTarget: [CGFloat]?
    init(_ children: [_MWNode] = []) { self.children = children }
    /// draws the node, with its transition if it has one
    final func render(_ g: CGContext) {
        guard let f = fx else { draw(g); return }
        guard f.alpha > 0.001 else { return }
        let ax = frame.minX + f.anchor.x * frame.width, ay = frame.minY + f.anchor.y * frame.height
        CGContextSaveGState(g)
        if f.alpha < 0.999 { CGContextSetAlpha(g, f.alpha) }
        CGContextTranslateCTM(g, ax + f.dx, ay + f.dy); CGContextScaleCTM(g, max(f.sx, 0.001), max(f.sy, 0.001)); CGContextTranslateCTM(g, -ax, -ay)
        draw(g)
        CGContextRestoreGState(g)
    }

    func size(_ p: _MWProposal) -> CGSize {
        var w: CGFloat = 0, h: CGFloat = 0
        for ch in children { let s = ch.size(p); w = max(w, s.width); h = max(h, s.height) }
        return CGSize(width: w, height: h)
    }
    func place(_ r: CGRect) {
        frame = r
        for ch in children { ch.place(_mwAlign(ch.size(_MWProposal(r.size)), in: r, alignment)) }
    }
    func draw(_ g: CGContext) {
        guard !isHidden else { return }
        for ch in layered { ch.render(g) }
    }
    /// .zIndex: its own, or that of the one view it wraps
    nonisolated(unsafe) static var anyZ = false
    private var z: Double { var n = self; while true { if let v = n.traits["ZIndexTraitKey"] as? Double { return v }; guard n.children.count == 1 else { return 0 }; n = n.children[0] } }
    /// the children from the back to the front
    var layered: [_MWNode] {
        guard Self.anyZ, children.count > 1 else { return children }
        let zs = children.map(\.z); guard zs.contains(where: { $0 != zs[0] }) else { return children }
        return children.indices.sorted { zs[$0] != zs[$1] ? zs[$0] < zs[$1] : $0 < $1 }.map { children[$0] }
    }
    /// a fill of a fully transparent color; and a contentShape, which makes what it is on solid for the mouse
    var clear = false, solid = false
    /// nothing in it to click: gestures on it let the mouse through, as Apple's do
    var isClear: Bool { !solid && (clear || (!children.isEmpty && children.allSatisfy { $0.isClear })) }
    /// the node under `p` that handles mouse events, deepest first
    func hit(_ p: CGPoint) -> _MWNode? {
        guard !isHidden else { return nil }
        for ch in layered.reversed() { if let h = ch.hit(p) { return h } }
        return handlesMouse && frame.contains(p) ? self : nil
    }
    var handlesMouse: Bool { false }
    func mouseDown(_ p: CGPoint, _ e: NSEvent) {}
    func mouseDragged(_ p: CGPoint, _ e: NSEvent) {}
    func mouseUp(_ p: CGPoint, _ e: NSEvent) {}
    func scroll(_ p: CGPoint, dx: CGFloat, dy: CGFloat) -> Bool {
        for ch in children.reversed() where ch.frame.contains(p) { if ch.scroll(p, dx: dx, dy: dy) { return true } }
        return false
    }
    /// first text baseline from the node's top
    var baseline: CGFloat? { children.first?.baseline.map { $0 + (children.first!.frame.minY - frame.minY) } ?? children.first?.ownBaseline }
    var ownBaseline: CGFloat? { nil }
    /// walks the tree (keyboard shortcuts, text of a row, ...)
    func all(_ f: (_MWNode) -> Void) { f(self); for ch in children { ch.all(f) } }
    var text: String? { for ch in children { if let t = ch.text { return t } }; return nil }
    /// a stack asks its spacers and dividers for its axis
    var stackAxis: Axis? { didSet { if !(self is _MWStackNode) { for ch in children { ch.stackAxis = stackAxis } } } }
    var isSpacer: Bool { children.count == 1 && children[0].isSpacer }
}

/// places a child of size `s` in `r`: the child's guide on the container's guide
func _mwAlign(_ s: CGSize, in r: CGRect, _ a: Alignment, baseline: CGFloat? = nil) -> CGRect {
    let child = ViewDimensions(size: s, baseline: baseline), box = ViewDimensions(size: r.size, baseline: baseline)
    let x = r.minX + box[a.horizontal] - child[a.horizontal]
    let y = r.minY + box[a.vertical] - child[a.vertical]
    return CGRect(x: x.rounded(), y: y.rounded(), width: s.width, height: s.height)
}

/// HStack / VStack
final class _MWStackNode: _MWNode {
    let axis: Axis
    let spacing: CGFloat?
    let cross: Alignment   // only the axis across the stack counts
    init(_ axis: Axis, spacing: CGFloat?, cross: Alignment, _ children: [_MWNode]) {
        self.axis = axis; self.spacing = spacing; self.cross = cross
        super.init(children)
        for ch in children { ch.stackAxis = axis }
    }
    private var visible: [_MWNode] { children.filter { !$0.isHidden } }
    private func gap(_ a: _MWNode, _ b: _MWNode) -> CGFloat {
        if let s = spacing { return s }
        return a.isSpacer || b.isSpacer ? 0 : 8
    }
    /// every child is measured three times to share out the space, so nested stacks would cost 3^depth: the answers are kept
    /// for the layout pass (a host starts a new one each time it measures or places its tree)
    nonisolated(unsafe) static var pass = 0
    private var known: [(w: CGFloat?, h: CGFloat?, sizes: [CGSize])] = [], knownPass = -1
    private func sizes(_ p: _MWProposal) -> [CGSize] {
        if knownPass != Self.pass { known.removeAll(keepingCapacity: true); knownPass = Self.pass }
        if let k = known.first(where: { $0.w == p.width && $0.h == p.height }) { return k.sizes }
        let s = measure(p)
        known.append((p.width, p.height, s))
        return s
    }
    private func measure(_ p: _MWProposal) -> [CGSize] {
        let ch = visible
        guard !ch.isEmpty else { return [] }
        var gaps: CGFloat = 0
        for i in 1..<max(ch.count, 1) { gaps += gap(ch[i - 1], ch[i]) }
        guard let total = p.main(axis) else { return ch.map { $0.size(.along(axis, main: nil, cross: p.cross(axis))) } }
        // the least flexible first, higher layout priority before lower; each gets an equal share of what is left
        let flex: [CGFloat] = ch.map {
            let lo = $0.size(.along(axis, main: 0, cross: p.cross(axis))).main(axis)
            let hi = $0.size(.along(axis, main: .infinity, cross: p.cross(axis))).main(axis)
            return hi - lo
        }
        let order = ch.indices.sorted { ch[$0].isSpacer != ch[$1].isSpacer ? ch[$1].isSpacer : ch[$0].priority != ch[$1].priority ? ch[$0].priority > ch[$1].priority : flex[$0] < flex[$1] }
        var out = [CGSize](repeating: .zero, count: ch.count)
        var left = max(0, total - gaps)
        let least = ch.indices.map { ch[$0].isSpacer ? -.infinity : ch[$0].priority }   // a spacer only gets what the others leave
        func refill() {   // what the last ones left goes to those that had to shrink, before the spacers take it
            for i in order where !ch[i].isSpacer && left > 0 {
                let s = ch[i].size(.along(axis, main: out[i].main(axis) + left, cross: p.cross(axis))), more = s.main(axis) - out[i].main(axis)
                if more > 0 && more <= left { left -= more; out[i] = s }
            }
        }
        for (k, i) in order.enumerated() {
            if ch[i].isSpacer && (k == 0 || !ch[order[k - 1]].isSpacer) { refill() }
            let rest = order[k...].filter { least[$0] >= least[i] }, below = order[k...].filter { least[$0] < least[i] }
            let kept = below.reduce(CGFloat(0)) { $0 + ch[$1].size(.along(axis, main: 0, cross: p.cross(axis))).main(axis) }
            let share = max(0, left - kept) / CGFloat(rest.count)
            let s = ch[i].size(.along(axis, main: share, cross: p.cross(axis)))
            out[i] = s
            left = max(0, left - s.main(axis))
        }
        return out
    }
    /// the baseline of its first text, where its alignment puts that
    func line(_ s: CGSize) -> CGFloat? {
        let ch = visible, ss = sizes(_MWProposal(s)), all = ch.indices.map { ch[$0].measuredBaseline(ss[$0]) }
        guard let i = all.firstIndex(where: { $0 != nil }), let b = all[i] else { return nil }
        if axis == .vertical { return (0..<i).reduce(b) { $0 + ss[$1].height + gap(ch[$1], ch[$1 + 1]) } }
        if onBaseline { return ch.indices.map { all[$0] ?? ss[$0].height }.max() }
        return b + (ViewDimensions(size: s)[cross.vertical] - ViewDimensions(size: ss[i])[cross.vertical]).rounded()
    }
    private var onBaseline: Bool { axis == .horizontal && (cross.vertical == .firstTextBaseline || cross.vertical == .lastTextBaseline) }
    override func size(_ p: _MWProposal) -> CGSize {
        let ch = visible, ss = sizes(p)
        var main: CGFloat = 0, cr: CGFloat = 0
        if onBaseline {   // what is above the line and what is below it (a view without text stands on it)
            let up = ch.indices.map { ch[$0].measuredBaseline(ss[$0]) ?? ss[$0].height }
            cr = (up.max() ?? 0) + (ch.indices.map { ss[$0].height - up[$0] }.max() ?? 0)
        }
        for (i, s) in ss.enumerated() { main += s.main(axis) + (i > 0 ? gap(ch[i - 1], ch[i]) : 0); cr = max(cr, s.cross(axis)) }
        return .along(axis, main: main, cross: cr)
    }
    override func place(_ r: CGRect) {
        frame = r
        let ch = visible, ideal = _MWProposal.along(axis, main: nil, cross: r.size.cross(axis))
        // the length it asked for by itself (in a scroll view): every child gets its own, not an equal share
        let ss = sizes(abs(size(ideal).main(axis) - r.size.main(axis)) < 0.5 ? ideal : _MWProposal(r.size))
        var pos = axis == .horizontal ? r.minX : r.minY
        let base = onBaseline ? ch.indices.map { ch[$0].measuredBaseline(ss[$0]) ?? ss[$0].height }.max() ?? 0 : 0
        for (i, n) in ch.enumerated() {
            if i > 0 { pos += gap(ch[i - 1], n) }
            let s = ss[i]
            var o: CGFloat
            let crossStart = axis == .horizontal ? r.minY : r.minX
            if onBaseline {
                o = crossStart + base - (n.measuredBaseline(s) ?? s.height)
            } else {
                let dc = ViewDimensions(size: s), dbox = ViewDimensions(size: r.size)
                o = axis == .horizontal ? crossStart + dbox[cross.vertical] - dc[cross.vertical] : crossStart + dbox[cross.horizontal] - dc[cross.horizontal]
            }
            o = o.rounded()
            n.place(axis == .horizontal ? CGRect(x: pos, y: o, width: s.width, height: s.height) : CGRect(x: o, y: pos, width: s.width, height: s.height))
            pos += s.main(axis)
        }
        for n in children where n.isHidden { n.place(.zero) }
    }
}
extension _MWNode {
    /// baseline for a size the node was given (before placing)
    func measuredBaseline(_ s: CGSize) -> CGFloat? {
        if let t = self as? _MWTextNode { return t.font.ascender + 1 }
        if let m = self as? _MWToggleMark { return m.isSwitch ? nil : 12 }
        if let k = self as? _MWStackNode { return k.line(s) }
        if let d = self as? _MWDrawNode, d.onLine { return s.height * 0.82 }
        if let p = self as? _MWPaddingNode { return p.children[0].measuredBaseline(CGSize(width: s.width - p.insets.leading - p.insets.trailing, height: s.height - p.insets.top - p.insets.bottom)).map { $0 + p.insets.top } }
        if let v = (self as? _MWAppKitNode)?.view as? NSTextField { let f: NSFont = v.font; return ((s.height - f.ascender + f.descender) / 2).rounded() + f.ascender + 1 }
        if self is _MWButtonNode || self is _MWMenuNode { let k = children[0].size(_MWProposal(s)); return children[0].measuredBaseline(k).map { $0 + (s.height - k.height) / 2 } }
        for ch in children where !ch.isHidden { if let b = ch.measuredBaseline(s) { return b } }   // (a checkbox's mark has none, its title does)
        return nil
    }
}

/// ZStack and overlays: all children in the same rectangle, aligned
final class _MWZStackNode: _MWNode {
    init(_ a: Alignment, _ children: [_MWNode]) { super.init(children); alignment = a }
}

final class _MWSpacerNode: _MWNode {
    let minLength: CGFloat?
    init(_ m: CGFloat?) { minLength = m; super.init() }
    override var isSpacer: Bool { true }
    override func size(_ p: _MWProposal) -> CGSize {
        let m = minLength ?? 8
        switch stackAxis {
        case .horizontal?: return CGSize(width: max(m, p.width ?? m), height: 0)
        case .vertical?: return CGSize(width: 0, height: max(m, p.height ?? m))
        case nil: return CGSize(width: max(m, p.width ?? m), height: max(m, p.height ?? m))
        }
    }
}

final class _MWPaddingNode: _MWNode {
    let insets: EdgeInsets
    init(_ i: EdgeInsets, _ child: _MWNode) { insets = i; super.init([child]) }
    override func size(_ p: _MWProposal) -> CGSize {
        let s = children[0].size(p.inset(insets.leading + insets.trailing, insets.top + insets.bottom))
        return CGSize(width: s.width + insets.leading + insets.trailing, height: s.height + insets.top + insets.bottom)
    }
    override func place(_ r: CGRect) {
        frame = r
        children[0].place(CGRect(x: r.minX + insets.leading, y: r.minY + insets.top,
                                 width: max(0, r.width - insets.leading - insets.trailing), height: max(0, r.height - insets.top - insets.bottom)))
    }
    override var isSpacer: Bool { false }
}

/// .frame(width:height:) and .frame(minWidth:...maxHeight:)
final class _MWFrameNode: _MWNode {
    var minW, idealW, maxW, minH, idealH, maxH: CGFloat?
    var fixedW, fixedH: CGFloat?
    init(_ child: _MWNode, alignment a: Alignment) { super.init([child]); alignment = a }
    private func dim(_ p: CGFloat?, _ fixed: CGFloat?, _ mn: CGFloat?, _ ideal: CGFloat?, _ mx: CGFloat?, _ child: () -> CGFloat) -> CGFloat {
        if let f = fixed { return f }
        guard let p = p else { return Swift.min(Swift.max(ideal ?? child(), mn ?? 0), mx ?? .infinity) }
        if mn == nil && mx == nil { return child() }
        // both: what is proposed, between them; one: between it and what the child takes
        let v: CGFloat
        if let m = mn, let x = mx { v = Swift.min(Swift.max(p, m), Swift.max(x, m)) }
        else if let m = mn { v = Swift.min(Swift.max(p, m), Swift.max(child(), m)) }
        else { v = Swift.max(Swift.min(p, mx!), Swift.min(child(), mx!)) }
        return v.isFinite ? v : child()
    }
    private func childProposal(_ p: _MWProposal) -> _MWProposal {
        func d(_ p: CGFloat?, _ fixed: CGFloat?, _ mn: CGFloat?, _ ideal: CGFloat?, _ mx: CGFloat?) -> CGFloat? {
            if let f = fixed { return f }
            guard let v = p ?? ideal else { return nil }
            return Swift.min(Swift.max(v, mn ?? -.infinity), mx ?? .infinity)
        }
        return _MWProposal(width: d(p.width, fixedW, minW, idealW, maxW), height: d(p.height, fixedH, minH, idealH, maxH))
    }
    override func size(_ p: _MWProposal) -> CGSize {
        let cp = childProposal(p)
        var cs: CGSize?
        func child() -> CGSize { if cs == nil { cs = children[0].size(cp) }; return cs! }
        return CGSize(width: dim(p.width, fixedW, minW, idealW, maxW) { child().width },
                      height: dim(p.height, fixedH, minH, idealH, maxH) { child().height })
    }
    override func place(_ r: CGRect) {
        frame = r
        let s = children[0].size(childProposal(_MWProposal(r.size)))
        children[0].place(_mwAlign(CGSize(width: Swift.min(s.width, r.width), height: Swift.min(s.height, r.height)), in: r, alignment))
    }
}

/// .fixedSize(): the child gets its ideal size on the fixed axes
final class _MWFixedSizeNode: _MWNode {
    let h: Bool, v: Bool
    init(_ child: _MWNode, h: Bool, v: Bool) { self.h = h; self.v = v; super.init([child]) }
    private func prop(_ p: _MWProposal) -> _MWProposal { _MWProposal(width: h ? nil : p.width, height: v ? nil : p.height) }
    override func size(_ p: _MWProposal) -> CGSize { children[0].size(prop(p)) }
    override func place(_ r: CGRect) {
        frame = r
        let s = children[0].size(prop(_MWProposal(r.size)))
        children[0].place(_mwAlign(s, in: r, .center))
    }
}

/// .background(_:) / .overlay(_:): the extra views take the main node's size
final class _MWDecorNode: _MWNode {
    let main: _MWNode
    let below: [_MWNode], above: [_MWNode]
    init(_ main: _MWNode, below: [_MWNode], above: [_MWNode], alignment a: Alignment) {
        self.main = main; self.below = below; self.above = above
        super.init(below + [main] + above)
        alignment = a
    }
    override func size(_ p: _MWProposal) -> CGSize { main.size(p) }
    override func place(_ r: CGRect) {
        frame = r
        main.place(r)
        for n in below + above { n.place(_mwAlign(n.size(_MWProposal(r.size)), in: r, alignment)) }
    }
    override var isSpacer: Bool { main.isSpacer }
    override var stackAxis: Axis? { didSet { main.stackAxis = stackAxis } }
}

/// a node that draws with a closure (shapes, colors, images, control chrome)
class _MWDrawNode: _MWNode {
    var progress: Double?
    var onLine = false            // a symbol: it goes with text, a little under its baseline
    var ideal: CGSize?            // nil: takes whatever is proposed (shapes, colors)
    var paint: ((CGContext, CGRect) -> Void)?
    init(ideal: CGSize?, paint: ((CGContext, CGRect) -> Void)?) { self.ideal = ideal; self.paint = paint; super.init() }
    override func size(_ p: _MWProposal) -> CGSize {
        if let i = ideal { return i }
        return CGSize(width: _mwFinite(p.width, 10), height: _mwFinite(p.height, 10))
    }
    override func draw(_ g: CGContext) { if !isHidden { paint?(g, frame); super.draw(g) } }
}
func _mwFinite(_ v: CGFloat?, _ d: CGFloat) -> CGFloat { guard let v = v, v.isFinite else { return d }; return v }

/// clicks and drags: buttons, tap gestures, toggles...
class _MWTapNode: _MWNode {
    var onTap: ((Int) -> Void)?      // click count
    var onPress: ((Bool) -> Void)?
    var onDrag: ((CGPoint, CGPoint, Bool) -> Void)?   // start, current, ended
    var requiredCount = 1
    var range: (value: Double, low: Double, high: Double, set: (Double) -> Void)?   // a slider
    var enabled = true
    var pressed = false
    private(set) var start = CGPoint.zero
    override init(_ child: [_MWNode]) { super.init(child) }
    override var handlesMouse: Bool { enabled }
    override func hit(_ p: CGPoint) -> _MWNode? {
        if isHidden { return nil }
        if onDrag != nil, frame.contains(p) {   // what can be tapped inside comes first
            if let h = super.hit(p) as? _MWTapNode, h !== self, h.onTap != nil { return h }
            return self
        }
        if let h = super.hit(p), h !== self, !(onTap != nil && h is _MWTapNode && (h as! _MWTapNode).onTap == nil) { return h }
        return enabled && frame.contains(p) && (self is _MWButtonNode || !isClear) ? self : nil
    }
    override func mouseDown(_ p: CGPoint, _ e: NSEvent) { pressed = true; start = p; onPress?(true) }
    override func mouseDragged(_ p: CGPoint, _ e: NSEvent) {
        if let d = onDrag { d(start, p, false); return }
        let inside = frame.contains(p)
        if inside != pressed { pressed = inside; onPress?(inside) }
    }
    override func mouseUp(_ p: CGPoint, _ e: NSEvent) {
        if let d = onDrag { d(start, p, true) }
        let was = pressed
        pressed = false; onPress?(false)
        if was && frame.contains(p), e.clickCount >= requiredCount { onTap?(e.clickCount) }
    }
    override var isSpacer: Bool { children.count == 1 && children[0].isSpacer }
}

/// a gray of the controls, in the dark and the light appearance (asked while drawing)
func _mwGray(_ dark: CGFloat, _ light: CGFloat, _ alpha: CGFloat = 1) -> NSColor { NSColor(white: _mwIsDark ? dark : light, alpha: alpha) }
var _mwIsDark: Bool { NSAppearance.current.name.contains("Dark") }

/// an AppKit view inside the SwiftUI tree (text fields, NSViewRepresentable)
class _MWAppKitNode: _MWNode {
    let view: NSView
    var sizer: ((_MWProposal) -> CGSize)?
    /// a material behind SwiftUI's content (VisualEffectView().background): drawn here, in its turn, since AppKit views are
    /// above everything the host draws. ponytail: other AppKit views behind drawn content still cover it
    private let material: NSVisualEffectView?
    init(_ v: NSView) { view = v; material = v.subviews.isEmpty ? v as? NSVisualEffectView : nil; super.init(); if material != nil { v.isHidden = true } }
    override func draw(_ g: CGContext) {
        guard let m = material else { return super.draw(g) }
        let r = min(m.layer?.cornerRadius ?? 0, min(frame.width, frame.height) / 2)
        if _mwGlassOn() { return _mwGlass(frame, r) }
        _mwGray(0.14, 0.95, 0.94).setFill()
        NSBezierPath(roundedRect: frame, xRadius: r, yRadius: r).fill()
    }
    override func size(_ p: _MWProposal) -> CGSize {
        if let s = sizer { return s(p) }
        let fit = view.fittingSize
        let ic = view.intrinsicContentSize
        let w = ic.width > 0 ? ic.width : (fit.width > 0 ? fit.width : _mwFinite(p.width, 100))
        let h = ic.height > 0 ? ic.height : (fit.height > 0 ? fit.height : _mwFinite(p.height, 100))
        return CGSize(width: ic.width > 0 ? w : _mwFinite(p.width, w), height: ic.height > 0 ? h : _mwFinite(p.height, h))
    }
    override func place(_ r: CGRect) { frame = r; view.frame = r }
}

// MARK: - the hosting view

final class _MWHostView: NSView {
    final class Weak { weak var host: _MWHostView?; init(_ h: _MWHostView) { host = h } }
    nonisolated(unsafe) static var hosts: [Weak] = []
    static func updateAll() { hosts.removeAll { $0.host == nil }; for h in hosts { h.host?.setNeedsUpdate() } }

    var resolveRoot: ((_MWContext) -> [_MWNode])?
    var root: _MWNode?
    var store: [String: Any] = [:]
    /// the views in the tree that said so (onAppear, tasks), with what to run when they go; and those of the update under way
    var present: [String: (() -> Void)?] = [:], seen = Set<String>(), tasks: [String: Task<Void, Never>] = [:]
    var onUpdate: (() -> Void)?
    private var hovered: [String: (CGPoint?) -> Void] = [:], mouse: CGPoint?, area: NSTrackingArea?
    var environment = EnvironmentValues()
    private var observers: [String: (ObjectIdentifier, AnyCancellable)] = [:]
    private var embedded: [String: NSView] = [:]
    private var usedEmbedded = Set<String>()
    private var pending = false
    private var tracking: _MWNode?
    var onSizeChange: ((CGSize) -> Void)?
    private var lastIdeal = CGSize.zero
    /// the animation of the next update (a change made in withAnimation, or through a binding with an animation)
    private var pendingAnimation: Animation?
    /// while an update resolves: its animation (animation(_:value:) and transaction modifiers change it)
    var updateAnimation: Animation?
    private(set) var animator: _MWAnimator?
    private var timer: Timer?
    /// while an update resolves, and until the next: when a view changes next (PhaseAnimator)
    private(set) var wakeAt: Double?
    /// a view changes on every frame (a running KeyframeAnimator)
    var wantsFrames = false
    /// the paths of the views that change on every frame: an animation leaves their nodes alone
    var continuous: [String] = []
    func wake(at t: Double) { wakeAt = min(wakeAt ?? t, t) }
    private func ensureTimer() {
        if timer == nil { timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        _MWHostView.hosts.append(Weak(self)); _ = _MWHostView.urls; _ = _MWHostView.focusChanges
    }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    func setNeedsUpdate() {
        if let a = _mwCurrentAnimation() { pendingAnimation = a }
        if pending { return }
        pending = true
        DispatchQueue.main.async { [weak self] in self?.update() }
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); setNeedsUpdate() }
    /// what the last _mwAX() told, and what pressing each does (Access.swift)
    var axNodes: [(_MWNode, ((Int) -> Void)?)] = []
    /// the .onOpenURL of the tree; AppKit tells the links of the app that no delegate took
    var onOpenURL: [String: (URL) -> Void] = [:]
    static let urls: NSObjectProtocol = NotificationCenter.default.addObserver(forName: NSNotification.Name("_MWOpenURLs"), object: nil, queue: nil) { n in
        for u in n.object as? [URL] ?? [] { for h in hosts { for f in h.host.map({ Array($0.onOpenURL.values) }) ?? [] { f(u) } } }
    }
    /// what .preferredColorScheme asked for while the tree resolved
    var preferredScheme: ColorScheme?
    private var hadPreference = false
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyPreference(); DispatchQueue.main.async { [weak self] in self?.syncFocus() } }
    private func applyPreference() {   // on the window whose content this is
        guard let w = window, w.contentView === self || w.contentView === superview, preferredScheme != nil || hadPreference else { return }
        hadPreference = preferredScheme != nil
        w.appearance = preferredScheme.flatMap { NSAppearance(named: $0 == .dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua) }
    }
    // MARK: drops
    private func dropZone(_ i: NSDraggingInfo) -> (key: String, drop: _MWDrop, info: DropInfo)? {
        let p = convert(i.draggingLocation, from: nil), pb = i.draggingPasteboard, types = pb.types ?? []
        let urls = types.contains("public.file-url") ? pb.readObjects(forClasses: [NSURL.self], options: [:]).compactMap { $0 as? URL } : []
        let mine = types.contains(_MWDragged.mark) ? _MWDragged.now?.items : nil
        let items = mine ?? (urls.isEmpty ? (pb.pasteboardItems ?? []).map { _MWDragged($0) } : [])
        func find(_ n: _MWNode) -> (String, _MWDrop, DropInfo)? {   // the deepest, topmost
            if n.isHidden { return nil }
            for c in n.children.reversed() { if let f = find(c) { return f } }
            guard let d = n.drop, n.frame.contains(p) else { return nil }
            let info = DropInfo(location: CGPoint(x: p.x - n.frame.minX, y: p.y - n.frame.minY), urls: mine == nil ? urls : [], items: items)
            return info.hasItemsConforming(to: d.types) && d.delegate?.validateDrop(info: info) != false ? (n.id ?? "\(n.frame)", d, info) : nil
        }
        return root.flatMap(find)
    }
    /// where the rows that move in their own list would go: a place among those of their ForEach, and the line that shows it
    private func rowPlace(_ i: NSDraggingInfo) -> (to: Int, line: CGRect)? {
        guard i.draggingSource as? NSView === self, let m = _MWDragged.now?.move else { return nil }
        let p = convert(i.draggingLocation, from: nil); var found: (Int, CGRect)?
        root?.all { l in
            guard let l = l as? _MWListNode, l.frame.contains(p) else { return }
            let own = l.rows.filter { $0.move?.group == m.group }; guard let first = own.first, let last = own.last, p.y > first.frame.minY - 20, p.y < last.frame.maxY + 20 else { return }
            let r = own.first { p.y < $0.frame.midY }, y = r?.frame.minY ?? last.frame.maxY
            found = (r?.move?.index ?? m.count, CGRect(x: l.frame.minX + 8, y: y - 1, width: l.frame.width - 16, height: 2))
        }
        return found
    }
    private var zone: (key: String, drop: _MWDrop, info: DropInfo)?, dropLine: CGRect?
    private func leave() { if let z = zone { z.drop.targeted?.wrappedValue = false; z.drop.delegate?.dropExited(info: z.info) }; zone = nil }
    override func draggingEntered(_ i: NSDraggingInfo) -> NSDragOperation { zone = nil; return draggingUpdated(i) }
    override func draggingUpdated(_ i: NSDraggingInfo) -> NSDragOperation {
        let z = dropZone(i), place = z == nil ? rowPlace(i) : nil
        if place?.line != dropLine { dropLine = place?.line; needsDisplay = true }
        if z?.key != zone?.key { leave(); if let z { z.drop.targeted?.wrappedValue = true; z.drop.delegate?.dropEntered(info: z.info) } }
        zone = z
        guard let z else { return place == nil ? [] : .move }
        let op = z.drop.delegate?.dropUpdated(info: z.info)?.operation
        return op == .cancel || op == .forbidden ? [] : op == .move ? .move : .copy
    }
    override func draggingExited(_ i: NSDraggingInfo?) { leave(); if dropLine != nil { dropLine = nil; needsDisplay = true } }
    override func performDragOperation(_ i: NSDraggingInfo) -> Bool {
        let place = rowPlace(i); dropLine = nil; needsDisplay = true
        guard let z = dropZone(i) else {
            guard let (to, _) = place, let n = _MWDragged.now, let m = n.move else { return false }
            m.act(n.rows, to); return true
        }
        zone = nil; z.drop.targeted?.wrappedValue = false
        return z.drop.perform(z.info)
    }
    // MARK: drags
    /// what the button went down on that can go elsewhere: the deepest view with something to give, and the row of a list that it is in
    private var held: (at: CGPoint, node: _MWNode?, row: _MWNode?, list: _MWListNode?)?
    private func hold(_ p: CGPoint) {
        held = nil
        if let t = tracking as? _MWTapNode, t.onDrag != nil || t.range != nil || t is _MWButtonNode { return }   // a gesture, a slider, a button
        var node: _MWNode?, row: _MWNode?, list: _MWListNode?
        func look(_ n: _MWNode) {
            guard !n.isHidden, n.frame.contains(p) else { return }
            if n.drag != nil { node = n }
            if let l = n as? _MWListNode { list = l; row = l.rows.first { $0.move != nil && $0.frame.contains(p) } }
            for c in n.children { look(c) }
        }
        root.map(look); if node != nil || row != nil { held = (p, node, row, row == nil ? nil : list) }
    }
    private func pull(_ p: CGPoint, _ e: NSEvent) -> Bool {
        guard let h = held else { return false }
        guard abs(p.x - h.at.x) > 4 || abs(p.y - h.at.y) > 4 else { return true }
        held = nil; let items = h.node?.drag?() ?? []; if items.isEmpty && h.row == nil { return false }
        var rows = h.row.map { [$0] } ?? []   // those chosen go together
        if let r = h.row, r.traits["selected"] as? Bool == true { rows = h.list!.rows.filter { $0.traits["selected"] as? Bool == true && $0.move?.group == r.move!.group } }
        _MWDragged.now = (items, h.row?.move, IndexSet(rows.compactMap { $0.move?.index }))
        let what: [NSPasteboardItem] = items.isEmpty ? { let i = NSPasteboardItem(); i.setString("", forType: _MWDragged.mark); return [i] }() : items.map(\.item)
        let frames = (rows.isEmpty ? [h.node!] : rows).map { NSValue(rect: $0.frame) }
        if let t = tracking as? _MWTapNode, t.pressed { t.pressed = false; t.onPress?(false) }
        tracking = nil
        if !_mwDrag(what, frames: frames, event: e) { _MWDragged.now = nil }
        return true
    }
    @objc(draggingSession:endedAtPoint:operation:) func _mwEnded(_ s: Any, at p: NSPoint, operation: NSDragOperation) { _MWDragged.now = nil; if dropLine != nil { dropLine = nil; needsDisplay = true } }
    func update() {
        pending = false
        guard let r = resolveRoot else { return }
        onOpenURL = [:]
        environment.colorScheme = effectiveAppearance.name.contains("Dark") ? .dark : .light
        preferredScheme = nil
        usedEmbedded = []; seen = []
        updateAnimation = pendingAnimation; pendingAnimation = nil
        wakeAt = nil; wantsFrames = false; continuous = []
        let c = _MWContext(host: self, env: environment, path: "")
        // the @Observable properties the views read while they resolve: a change to one of them updates again
        // ponytail: what a view reads later (in layout: GeometryReader's closure) is not tracked
        let nodes = withObservationTracking { r(c) } onChange: { [weak self] in DispatchQueue.main.async { self?.setNeedsUpdate() } }
        let old = root
        root = _mwWithToolbar(nodes.count == 1 ? nodes[0] : _MWStackNode(.vertical, spacing: nil, cross: .center, nodes), c)
        applyPreference()
        learn()
        var drops: Set<String> = []; root?.all { if let d = $0.drop { drops.formUnion(d.types.map(\.identifier) + ["public.file-url", "public.utf8-plain-text", _MWDragged.mark]) } else if $0.move != nil { drops.insert(_MWDragged.mark) } }
        if !drops.isEmpty { register(forDraggedTypes: Array(drops)) } else { unregisterDraggedTypes() }
        for (k, v) in embedded where !usedEmbedded.contains(k) { v.removeFromSuperview(); embedded[k] = nil }
        let anim = updateAnimation
        updateAnimation = nil
        if let a = anim, let old = old, let new = root {   // from what shows now to the new tree
            animator = _MWAnimator(a.timing, old: old, new: new)
            animator?.skip = continuous
        }
        if animator != nil || wakeAt != nil || wantsFrames { ensureTimer() }
        layoutNodes()
        sweep()
        track(); hover(at: mouse, moved: false)
        syncFocus()
        needsDisplay = true
        let ideal = idealSize
        if _mwDumpUpdates, let r = root { print("-- update \(ideal)\n" + _mwDump(r), terminator: "") }
        if ideal != lastIdeal { lastIdeal = ideal; invalidateIntrinsicContentSize(); onSizeChange?(ideal) }
        _mwApplyTitle(self)
        onUpdate?()
    }
    // the mouse over the views that ask
    private func track() {
        var any = false; root?.all { if !$0.hover.isEmpty { any = true } }
        if any == (area != nil) { return }
        if let a = area { removeTrackingArea(a); area = nil; mouse = nil; return }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: [:])
        addTrackingArea(a); area = a
    }
    private func hover(at p: CGPoint?, moved: Bool) {
        mouse = p
        if area == nil && hovered.isEmpty { return }
        var now: [String: (CGPoint?) -> Void] = [:]
        func walk(_ n: _MWNode) {
            guard let p = p, !n.isHidden, !(n is _MWScrollNode) || n.frame.contains(p) else { return }
            if n.frame.contains(p) {
                for h in n.hover {
                    if hovered[h.key] == nil || (h.moves && moved) { h.tell(CGPoint(x: p.x - n.frame.minX, y: p.y - n.frame.minY)) }
                    now[h.key] = h.tell
                }
            }
            for c in n.children { walk(c) }
        }
        root.map(walk)
        let left = hovered.filter { now[$0.key] == nil }
        hovered = now
        for (_, tell) in left { tell(nil) }
    }
    override func mouseEntered(with e: NSEvent) { hover(at: point(e), moved: true) }
    override func mouseMoved(with e: NSEvent) { hover(at: point(e), moved: true) }
    override func mouseExited(with e: NSEvent) { hover(at: nil, moved: true) }
    /// @FocusState and the first responder: whichever changed since the last time tells the other
    func syncFocus() {
        guard let w = window else { return }
        root?.all { n in
            guard let f = n.focus else { return }
            var view: NSView?
            n.all { if view == nil, let v = ($0 as? _MWAppKitNode)?.view, v.acceptsFirstResponder || v is NSTextField { view = v } }
            guard let v = view else { return }
            func has() -> Bool { let r = w.firstResponder; return r === v || ((v as? NSTextField)?.currentEditor()).map { $0 === r } ?? false || ((r as? NSView)?.isDescendant(of: v) ?? false) }
            let key = f.key + "#focused", last = store[key] as? Bool ?? false, wants = f.get()
            if wants != last {
                if wants && !has() { _ = w.makeFirstResponder(v) } else if !wants && has() { _ = w.makeFirstResponder(nil) }
            } else if has() != wants { f.set(!wants) }
            store[key] = f.get()
        }
    }
    static let focusChanges: NSObjectProtocol = NotificationCenter.default.addObserver(forName: NSNotification.Name("_MWFocusChanged"), object: nil, queue: nil) { n in
        DispatchQueue.main.async { for h in hosts { if let h = h.host, h.window === n.object as? NSWindow { h.syncFocus() } } }
    }
    /// an AppKit view kept across updates at `key`
    func embeddedView<V: NSView>(_ key: String, make: () -> V) -> V {
        usedEmbedded.insert(key)
        if let v = embedded[key] as? V { return v }
        let v = make()
        embedded[key] = v
        addSubview(v)
        return v
    }
    func observe<O: ObservableObject>(_ o: O, key: String) {
        let id = ObjectIdentifier(o)
        if let e = observers[key], e.0 == id { return }
        observers[key] = (id, o.objectWillChange.sink { [weak self] _ in self?.setNeedsUpdate() })
    }
    var idealSize: CGSize { _MWStackNode.pass += 1; return root?.size(.ideal) ?? .zero }
    func sizeThatFits(_ s: CGSize) -> CGSize { _MWStackNode.pass += 1; return root?.size(_MWProposal(s)) ?? .zero }
    private func placeNodes() {
        guard let root = root else { return }
        _MWStackNode.pass += 1
        let s = root.size(_MWProposal(bounds.size))
        root.place(_mwAlign(CGSize(width: min(s.width, bounds.width), height: min(s.height, bounds.height)), in: bounds, .center))
    }
    /// lays the tree out (then puts it where a running animation has it now)
    func layoutNodes() {
        placeNodes()
        if let a = animator, let root = root { a.capture(root); _ = applyAnimation() }
    }
    /// moves the nodes to where the animation has them now; at its end drops it
    private func applyAnimation() -> Bool {
        guard let a = animator, let root = root else { return false }
        if a.apply(root, now: _mwNow(), skip: continuous) { return true }
        animator = nil
        needsDisplay = true
        return false
    }
    private func tick() {
        let animating = applyAnimation()
        let due = wakeAt.map { _mwNow() >= $0 } ?? false
        if wantsFrames || due { wakeAt = nil; setNeedsUpdate() }   // (the update asks again if it needs to)
        else if !animating && wakeAt == nil { timer?.invalidate(); timer = nil }
        needsDisplay = true
    }
    override var intrinsicContentSize: NSSize { idealSize }
    override var fittingSize: NSSize { idealSize }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); layoutNodes(); needsDisplay = true }
    override func draw(_ dirty: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        root?.render(g)
        for gh in animator?.ghosts ?? [] { gh.node.render(g) }
        if let l = dropLine { _mwRounded(g, l, 1, fill: .controlAccentColor) }
    }
    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }
    override func mouseDown(with e: NSEvent) {
        _MWHostView.current = self
        let p = point(e)
        if e.modifierFlags.contains(.control), _mwPopContextMenu(e) { return }
        if e.clickCount == 2, root?.hit(p) is _MWListNode, rowAction(at: p) { needsDisplay = true; return }
        tracking = root?.hit(p)
        if _mwDumpUpdates { print("-- click \(p) -> \(tracking.map { "\(type(of: $0)) \($0.frame) tap: \(($0 as? _MWTapNode)?.onTap != nil)" } ?? "nothing")") }
        tracking?.mouseDown(p, e); hold(p)
        needsDisplay = true
    }
    override func rightMouseDown(with e: NSEvent) { if !_mwPopContextMenu(e) { super.rightMouseDown(with: e) } }
    override func mouseDragged(with e: NSEvent) { if pull(point(e), e) { return }; tracking?.mouseDragged(point(e), e); needsDisplay = true }
    override func mouseUp(with e: NSEvent) {
        let t = tracking
        tracking = nil; held = nil
        t?.mouseUp(point(e), e)
        needsDisplay = true
    }
    override func scrollWheel(with e: NSEvent) {
        if root?.scroll(point(e), dx: e.scrollingDeltaX, dy: e.scrollingDeltaY) == true { needsDisplay = true } else { super.scrollWheel(with: e) }
    }
    override func keyDown(with e: NSEvent) {
        if _mwPerformShortcut(root, e) { needsDisplay = true } else { super.keyDown(with: e) }
    }
    /// ponytail: every .onKeyPress of the host is asked, deepest first, wherever the focus is in it
    @objc func _mwKeyPress(_ e: NSEvent) -> Bool {
        guard let c = e.charactersIgnoringModifiers?.first else { return false }
        var m = EventModifiers(); let f = e.modifierFlags
        if f.contains(.shift) { m.insert(.shift) }; if f.contains(.control) { m.insert(.control) }; if f.contains(.option) { m.insert(.option) }
        if f.contains(.command) { m.insert(.command) }; if f.contains(.capsLock) { m.insert(.capsLock) }
        let press = KeyPress(phase: e.isARepeat ? .repeat : .down, key: KeyEquivalent(c), characters: e.characters ?? "", modifiers: m)
        func ask(_ n: _MWNode) -> Bool {
            for ch in n.children where !ch.isHidden { if ask(ch) { return true } }
            return n.keyPress.contains { $0.0.contains(press.phase) && $0.1(press) == .handled }
        }
        return root.map(ask) ?? false
    }
    // MARK: commands
    /// a method of this class for each command that some view has asked for; it answers only while one of its own has it
    nonisolated(unsafe) private static var known: Set<String> = []
    private func command(_ name: String) -> (() -> Void)? { var f: (() -> Void)?; root?.all { if !$0.isHidden, let c = $0.commands.first(where: { $0.name == name }) { f = c.act } }; return f }
    override func responds(to s: Selector!) -> Bool {
        guard let s, !_MWHostView.known.isEmpty else { return super.responds(to: s) }
        let n = NSStringFromSelector(s); return _MWHostView.known.contains(n) ? command(n) != nil : super.responds(to: s)
    }
    private func learn() {
        root?.all { n in
            for c in n.commands where _MWHostView.known.insert(c.name).inserted {
                let name = c.name, act: @convention(block) (AnyObject, AnyObject?) -> Void = { me, _ in (me as? _MWHostView)?.command(name)?() }
                class_replaceMethod(_MWHostView.self, NSSelectorFromString(name), imp_implementationWithBlock(act), "v@:@")
            }
            if n.onKeys != nil && keyMonitor == nil {
                keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] e in self?.root?.all { $0.onKeys?(e.modifierFlags) }; return e }
            }
        }
    }
    private var keyMonitor: Any?
    override func performKeyEquivalent(with e: NSEvent) -> Bool { _mwPerformShortcut(root, e) || super.performKeyEquivalent(with: e) }
}

/// .focused: whether the state asks for the focus, and how to tell it that the focus came or went
struct _MWFocus { let key: String, get: () -> Bool, set: (Bool) -> Void }

/// the test report: SCION_SWIFTUI_DUMP=1 prints each host's tree after its first layout
func _mwDump(_ n: _MWNode, _ depth: Int = 0) -> String {
    var s = String(repeating: "  ", count: depth) + "\(type(of: n)) \(Int(n.frame.minX)),\(Int(n.frame.minY)) \(Int(n.frame.width))x\(Int(n.frame.height))"
    func f(_ v: CGFloat) -> String { String(format: "%.2f", Double(v)) }
    if let a = n as? _MWAlphaNode { s += " alpha=" + f(CGFloat(a.alpha)) }
    if let t = n as? _MWTransformNode { s += " rot=" + f(t.angle * 180 / .pi) + " scale=" + f(t.sx) }
    if let x = n.fx { s += " fx=" + f(x.alpha) + "," + f(x.dx) + "," + f(x.dy) + "," + f(x.sx) }
    if let m = n as? _MWShapeMixing { s += " shape=" + m.dataDescription }
    if let t = n as? _MWTextNode { s += " \"\(t.string.string)\"" }
    s += "\n"
    for c in n.children { s += _mwDump(c, depth + 1) }
    return s
}

// MARK: - test hooks (tests/swift/swiftui.swift)

/// the hosting view's tree after layout, one node per line
@_spi(ScionTest) public func _mwTestDump(_ v: NSView) -> String {
    guard let h = _mwFindHost(v), let r = h.root else { return "" }
    h.layoutNodes()
    var s = _mwDump(r)
    for g in h.animator?.ghosts ?? [] { s += "ghost\n" + _mwDump(g.node, 1) }   // (views going away)
    return s
}
/// clicks the control whose text is `text` (the deepest clickable node around it)
@_spi(ScionTest) public func _mwTestTap(_ v: NSView, _ text: String, index: Int = 0) -> Bool {
    guard let h = _mwFindHost(v), let r = h.root else { return false }
    var found: _MWTapNode?
    func walk(_ n: _MWNode, _ tap: _MWTapNode?) {
        let t = (n as? _MWTapNode) ?? tap
        if found == nil, (n as? _MWTextNode)?.string.string == text || n.ax?.label == text { found = t }
        for c in n.children { walk(c, t) }
    }
    walk(r, nil)
    guard let t = found else { return false }
    if let p = t as? _MWPickerNode, p.kind != 0 { _ = p; return false }
    t.onTap?(1)
    return true
}
/// picks option `index` of the first picker
@_spi(ScionTest) public func _mwTestPick(_ v: NSView, _ index: Int) -> Bool {
    guard let h = _mwFindHost(v), let r = h.root else { return false }
    var picker: _MWPickerNode?
    r.all { if picker == nil, let p = $0 as? _MWPickerNode { picker = p } }
    picker?.choose(index)
    return picker != nil
}
/// the middle of the text `text`, in the window
@_spi(ScionTest) public func _mwTestPoint(_ v: NSView, _ text: String) -> CGPoint? {
    guard let h = _mwFindHost(v) else { return nil }
    var r: CGRect?
    h.root?.all { if r == nil, let t = $0 as? _MWTextNode, t.string.string == text { r = t.frame } }
    return r.map { h.convert(CGPoint(x: $0.midX, y: $0.midY), to: nil) }
}
@_spi(ScionTest) public func _mwTestUpdate(_ v: NSView) { _mwFindHost(v)?.update() }
func _mwFindHost(_ v: NSView) -> _MWHostView? {
    if let h = v as? _MWHostView { return h }
    for s in v.subviews { if let h = _mwFindHost(s) { return h } }
    return nil
}

/// SCION_SWIFTUI_DUMP=2: print the node tree after every update
let _mwDumpUpdates = getenv("SCION_SWIFTUI_DUMP").map { String(cString: $0) == "2" } ?? false
/// SCION_SWIFTUI_TRACE=1: every view the engine resolves (its path and type) on stderr
let _mwTraceResolve = getenv("SCION_SWIFTUI_TRACE") != nil
