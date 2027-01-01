// How a Form lays out its rows. The style by default is columns: the labels end where the controls begin. The grouped one: a box for each section, a line between its rows, labels at the left and controls at
// the right. A control in a form gives its label and itself apart (_MWLabeledNode), and the form puts them in place.
import Foundation
import AppKit

private struct _FormGroupedKey: EnvironmentKey { static var defaultValue: Bool { false } }
private struct _FormKey: EnvironmentKey { static var defaultValue: Int { 0 } }
private struct _ToggleChosenKey: EnvironmentKey { static var defaultValue: Bool { false } }
extension EnvironmentValues {
    var _mwFormGrouped: Bool { get { self[_FormGroupedKey.self] } set { self[_FormGroupedKey.self] = newValue } }
    /// 0 outside of a form, 1 in one with columns, 2 in a grouped one
    var _mwForm: Int { get { self[_FormKey.self] } set { self[_FormKey.self] = newValue } }
    var _mwToggleChosen: Bool { get { self[_ToggleChosenKey.self] } set { self[_ToggleChosenKey.self] = newValue } }
}
extension View { public func formStyle<S>(_ style: S) -> some View where S: FormStyle { environment(\._mwFormGrouped, style is GroupedFormStyle) } }

/// a control and its label; nil outside of a form, where the control draws them itself
func _mwLabeled(_ c: _MWContext, _ label: [_MWNode], _ control: _MWNode) -> [_MWNode]? {
    guard c.env._mwForm != 0, !c.env._mwLabelsHidden, !label.isEmpty else { return nil }
    return [_MWLabeledNode(_mwOne(label), control, grouped: c.env._mwForm == 2)]
}
final class _MWLabeledNode: _MWNode {
    let label: _MWNode, control: _MWNode, grouped: Bool
    var column: CGFloat = 0   // the width of the labels' column
    init(_ l: _MWNode, _ c: _MWNode, grouped: Bool) { label = l; control = c; self.grouped = grouped; super.init([l, c]) }
    private func parts(_ w: CGFloat?) -> (l: CGSize, c: CGSize, base: CGFloat?) {
        let ideal = label.size(.ideal), room = w.flatMap { $0.isFinite ? $0 : nil }
        var l = ideal; if let w = room, l.width > w * 0.7 { l = label.size(_MWProposal(width: w * 0.7, height: nil)) }
        let c = control.size(_MWProposal(width: room.map { max(0, $0 - max(l.width, column) - 8) }, height: nil))
        let a = label.measuredBaseline(l), b = control.measuredBaseline(c)
        return (l, c, a != nil && b != nil ? max(a!, b!) : nil)
    }
    override func size(_ p: _MWProposal) -> CGSize {
        let (l, c, _) = parts(p.width), w = max(l.width, column) + 8 + c.width
        return CGSize(width: grouped ? _mwFinite(p.width, w) : w, height: max(l.height, c.height))
    }
    override func place(_ r: CGRect) {
        frame = r; let (l, c, base) = parts(r.width)
        var ly = (r.height - l.height) / 2, cy = (r.height - c.height) / 2
        if let b = base, let a = label.measuredBaseline(l), let q = control.measuredBaseline(c) { if c.height >= l.height { ly = cy + q - a } else { cy = ly + a - q }; _ = b }
        label.place(CGRect(x: r.minX + (grouped ? 0 : max(0, column - l.width)), y: (r.minY + ly).rounded(), width: l.width, height: l.height))
        control.place(CGRect(x: grouped ? max(r.minX, r.maxX - c.width) : r.minX + max(l.width, column) + 8, y: (r.minY + cy).rounded(), width: c.width, height: c.height))
    }
}
/// the columns: what has no label goes under the controls
final class _MWColumnsNode: _MWNode {
    private var column: CGFloat = 0
    override init(_ children: [_MWNode]) {
        super.init(children)
        for n in children.compactMap(labeled) { column = max(column, n.label.size(.ideal).width) }
        for n in children.compactMap(labeled) { n.column = column }
    }
    /// a row with a label, which may have room around it (.padding)
    private func labeled(_ n: _MWNode) -> _MWLabeledNode? { n as? _MWLabeledNode ?? (n as? _MWPaddingNode).flatMap { labeled($0.children[0]) } }
    private var visible: [_MWNode] { children.filter { !$0.isHidden } }
    private func start(_ n: _MWNode) -> CGFloat { labeled(n) != nil || column == 0 || n.traits["formHeader"] != nil ? 0 : column + 8 }
    private func size(_ n: _MWNode, _ w: CGFloat?) -> CGSize { n.size(_MWProposal(width: w.map { max(0, $0 - start(n)) }, height: nil)) }
    override func size(_ p: _MWProposal) -> CGSize {
        var w: CGFloat = 0, h: CGFloat = 0
        for (i, n) in visible.enumerated() { let s = size(n, p.width); w = max(w, s.width + start(n)); h += s.height + (i > 0 ? 10 : 0) }
        return CGSize(width: w, height: h)
    }
    override func place(_ r: CGRect) {
        frame = r; var y = r.minY
        for n in visible { let s = size(n, r.width); n.place(CGRect(x: r.minX + start(n), y: y, width: s.width, height: s.height)); y += s.height + 10 }
        for n in children where n.isHidden { n.place(.zero) }
    }
}
/// a section of a grouped form
final class _MWFormGroupNode: _MWNode {
    let rows: [_MWNode], head: _MWNode?, foot: _MWNode?
    private var box = CGRect.zero
    init(head: _MWNode?, rows: [_MWNode], foot: _MWNode?) { self.head = head; self.rows = rows; self.foot = foot; super.init((head.map { [$0] } ?? []) + rows + (foot.map { [$0] } ?? [])) }
    private var shown: [_MWNode] { rows.filter { !$0.isHidden } }
    private let side: CGFloat = 12, air: CGFloat = 8
    private func inner(_ w: CGFloat?) -> _MWProposal { _MWProposal(width: w.map { max(0, $0 - 2 * side) }, height: nil) }
    private func high(_ n: _MWNode, _ w: CGFloat?) -> CGFloat { max(n.size(inner(w)).height + 2 * air, 36).rounded(.up) }
    override func size(_ p: _MWProposal) -> CGSize {
        let all = shown.map { $0.size(inner(p.width)) }
        var h = shown.reduce(CGFloat(0)) { $0 + high($1, p.width) }
        for n in [head, foot].compactMap({ $0 }) { h += n.size(inner(p.width)).height + 8 }
        return CGSize(width: _mwFinite(p.width, (all.map(\.width).max() ?? 0) + 2 * side), height: h)
    }
    override func place(_ r: CGRect) {
        frame = r; var y = r.minY.rounded()
        if let n = head { let s = n.size(inner(r.width)); n.place(CGRect(x: r.minX + side, y: y, width: s.width, height: s.height)); y += s.height.rounded(.up) + 8 }
        let top = y
        for n in shown { let h = high(n, r.width), s = n.size(inner(r.width)); n.place(CGRect(x: r.minX + side, y: (y + (h - s.height) / 2).rounded(), width: s.width, height: s.height)); y += h }
        box = CGRect(x: r.minX, y: top, width: r.width, height: y - top)
        if let n = foot { let s = n.size(inner(r.width)); n.place(CGRect(x: r.minX + side, y: y + 8, width: s.width, height: s.height)) }
        for n in rows where n.isHidden { n.place(.zero) }
    }
    override func draw(_ g: CGContext) {
        if box.height > 0 { _mwPanel(g, box, 10) }
        var y = box.minY; CGContextSetFillColorWithColor(g, NSColor.separatorColor.cgColor)
        for n in shown.dropLast() { y += high(n, box.width); CGContextFillRect(g, CGRect(x: box.minX + side, y: y, width: box.width - 2 * side, height: 1)) }
        super.draw(g)
    }
}
/// a pane set in the window: a group of controls
func _mwPanel(_ g: CGContext, _ r: CGRect, _ radius: CGFloat) {
    _mwRounded(g, r.insetBy(dx: 0.5, dy: 0.5), radius, fill: NSColor(white: 1, alpha: _mwIsDark ? 0.05 : _mwGlassOn() ? 0.38 : 0.55), stroke: NSColor(white: _mwIsDark ? 1 : 0, alpha: _mwIsDark ? 0.10 : 0.07))
}
extension Form: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        var e = c.env; e._mwForm = e._mwFormGrouped ? 2 : 1
        let nodes = _mwResolve(content, c.child("f").with(env: e))
        guard e._mwForm == 2 else { return [_MWColumnsNode(nodes)] }
        var groups: [_MWNode] = [], loose: [_MWNode] = []
        func flush() { if !loose.isEmpty { groups.append(_MWFormGroupNode(head: nil, rows: loose, foot: nil)); loose = [] } }
        for n in nodes { if n is _MWFormGroupNode { flush(); groups.append(n) } else { loose.append(n) } }
        flush()
        let all = _MWStackNode(.vertical, spacing: 20, cross: Alignment(horizontal: .leading, vertical: .center), groups)
        return [_MWScrollNode(_MWPaddingNode(EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20), all), axes: .vertical, key: c.path + "#form", host: c.host, env: c.env)]
    }
}
extension Slider where ValueLabel == EmptyView {
    public init<V>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V: BinaryFloatingPoint, V.Stride: BinaryFloatingPoint {
        let s = Slider<EmptyView, EmptyView>(value: value, in: bounds, onEditingChanged: onEditingChanged)
        self.init(value: s.value, range: s.range, step: nil, onEditingChanged: onEditingChanged, title: AnyView(label()))
    }
    public init<V>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V: BinaryFloatingPoint, V.Stride: BinaryFloatingPoint {
        let s = Slider<EmptyView, EmptyView>(value: value, in: bounds, step: step, onEditingChanged: onEditingChanged)
        self.init(value: s.value, range: s.range, step: s.step, onEditingChanged: onEditingChanged, title: AnyView(label()))
    }
}
