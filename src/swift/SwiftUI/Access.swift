// What a screen reader is told of a SwiftUI view: its texts, images and controls, in the order they are in the tree. AppKit
// (src/appkit/access.m) asks the host view for them, and hands back what the user does.
import Foundation
import AppKit

struct _MWAX { var label: String?, value: String?, hint: String?, hidden = false, traits = AccessibilityTraits(), children: Int? }
func _mwPlain(_ t: Text) -> String { t._mwAttributed(EnvironmentValues()).string }

private enum Role: Int { case group = 0, text, button, check, radio, edit, slider, progress, image, popup, list, row, toggle, link, heading }   // UI_AXR_*
private let focusable = 1, disabled = 4, on = 8, selected = 32, press = 256   // UI_AXF_*

extension _MWHostView {
    /// [index, level, role, flags, frame, name, value, help, min, max], or [level, an AppKit view inside]
    @objc func _mwAX() -> [[Any]] {
        var out: [[Any]] = []; axNodes = []
        func emit(_ n: _MWNode, _ level: Int, _ role: Role, _ flags: Int = 0, _ name: String?, value: String? = nil, low: Double = 0, high: Double = 0, act: ((Int) -> Void)? = nil) {
            axNodes.append((n, act))
            out.append([axNodes.count, level, (n.ax?.traits.contains(.isButton) == true && role == .text ? .button : n.ax?.traits.contains(.isHeader) == true ? .heading : role).rawValue,
                        flags | (n.ax?.traits.contains(.isSelected) == true ? selected : 0), NSValue(rect: n.frame), n.ax?.label ?? name ?? "", n.ax?.value ?? value ?? "", n.ax?.hint ?? n.help ?? "", low, high])
        }
        func words(_ n: _MWNode) -> String {   // the text in a control
            if n.isHidden || n.ax?.hidden == true { return "" }
            if let l = n.ax?.label { return l }
            if let t = n as? _MWTextNode { return t.string.string.filter { !"\u{FFFC}▸▾".contains($0) }.trimmingCharacters(in: .whitespaces) }
            return n.children.map(words).filter { !$0.isEmpty }.joined(separator: " ")
        }
        func walk(_ n: _MWNode, _ level: Int) {
            if n.isHidden || n.ax?.hidden == true || !bounds.intersects(n.frame) && n.frame.width > 0 { return }
            if let a = n as? _MWAppKitNode { if !a.view.isHidden { out.append([level, a.view]) }; return }
            if let t = n as? _MWTapNode {
                let off = t.enabled ? 0 : disabled
                if let b = t as? _MWToggleNode { return emit(t, level, .check, off | press | (b.binding.wrappedValue ? on : 0), words(t)) { [unowned t] _ in t.onTap?(1) } }
                if let p = t as? _MWPickerNode {
                    if p.kind == 0 { return emit(p, level, .popup, off | press, nil, value: p.text) { [unowned self, unowned p] _ in _MWHostView.current = self; p.clicked() } }
                    emit(p, level, .group, off, nil)
                    for (i, o) in p.options.enumerated() { emit(p.children[0].children[i], level + 1, .radio, off | press | (i == p.selectedIndex ? on | selected : 0), words(o)) { [unowned p] _ in p.choose(i) } }
                    return
                }
                if let m = t as? _MWMenuNode { return emit(m, level, .popup, off | press, words(m)) { [unowned self, unowned m] _ in _MWHostView.current = self; m.onTap?(1) } }
                if let l = t as? _MWListNode {
                    emit(l, level, .list, off, nil)
                    for r in l.rows where bounds.intersects(r.frame) {
                        emit(r, level + 1, .row, press | focusable | (r.traits["selected"] as? Bool == true ? selected : 0), words(r)) { [unowned l, unowned r] _ in l.clickAt(CGPoint(x: r.frame.midX, y: r.frame.midY)); l.onTap?(1) }
                        controls(r, level + 2)
                    }
                    return
                }
                if let r = t.range { return emit(t, level, .slider, off, nil, value: String(format: "%g", r.value), low: r.low, high: r.high) }
                if t.onTap != nil { return emit(t, level, .button, off | press, words(t)) { [unowned self, unowned t] _ in _MWHostView.current = self; t.onTap?(1) } }
            }
            if let t = n as? _MWTextNode { if n.ax?.label != nil || !words(n).isEmpty { emit(n, level, .text, 0, words(n)) }; return }
            if let p = (n as? _MWDrawNode)?.progress { return emit(n, level, .progress, 0, nil, value: String(format: "%g", p), high: 1) }
            if n.ax?.children == 0 || n.ax?.label != nil && n.children.isEmpty || n.ax?.children == 2 { return emit(n, level, n.children.isEmpty ? .image : .group, 0, n.ax?.label ?? words(n)) }
            var l = level; if n.ax?.label != nil { emit(n, level, .group, 0, nil); l += 1 }
            for c in n.children { walk(c, l) }
        }
        func controls(_ n: _MWNode, _ level: Int) {   // of a list's row, whose text is said already
            if n is _MWTapNode || n is _MWAppKitNode { walk(n, level) } else { for c in n.children { controls(c, level) } }
        }
        if let r = root { walk(r, 0) }
        return out
    }
    @objc func _mwAXDo(_ what: Int, to i: Int) {   // UI_AX_PRESS 1, UI_AX_FOCUS 2, UI_AX_SET 3
        guard what == 1, i > 0, i <= axNodes.count, (axNodes[i - 1].0 as? _MWTapNode)?.enabled != false else { return }
        axNodes[i - 1].1?(0); setNeedsUpdate()
    }
}
