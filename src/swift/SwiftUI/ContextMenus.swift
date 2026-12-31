// Menus on a right click (.contextMenu, for a view and for the selection of a list or a table), outlines of a tree of data, sections that
// fold, and the initializers with a prompt and a label of fields.
import AppKit
import Foundation

extension View {
    public func contextMenu<MenuItems>(@ViewBuilder menuItems: () -> MenuItems) -> some View where MenuItems: View {
        let items = menuItems()
        return modifier(_MWWrap { n, c in if n.menu == nil { n.menu = { _mwResolve(items, c.child("menu")) } }; return n })
    }
    /// ponytail: the preview is not shown
    public func contextMenu<M, P>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View where M: View, P: View { contextMenu(menuItems: menuItems) }
    public func contextMenu<I, M>(forSelectionType itemType: I.Type = I.self, @ViewBuilder menu: @escaping (Set<I>) -> M, primaryAction: ((Set<I>) -> Void)? = nil) -> some View where I: Hashable, M: View {
        modifier(_MWWrap { n, c in
            n.rowMenu = { tags in _mwResolve(menu(Set(tags.compactMap { $0.base as? I })), c.child("menu")) }
            if let act = primaryAction { n.rowAction = { tags in let s = Set(tags.compactMap { $0.base as? I }); if !s.isEmpty { act(s) } } }
            return n
        })
    }
}

extension _MWHostView {
    /// the nodes under a point, from the root down
    func path(to p: CGPoint) -> [_MWNode] {
        var out: [_MWNode] = [], at = root
        while let n = at, !n.isHidden, n.frame.contains(p) { out.append(n); at = n.children.last { !$0.isHidden && $0.frame.contains(p) } }
        return out
    }
    /// the menu for a click there: the innermost view's, or the one of the rows that are chosen (the row under the mouse is chosen first)
    func menuNodes(at p: CGPoint) -> [_MWNode]? {
        let path = path(to: p)
        if let m = path.last(where: { $0.menu != nil })?.menu { return m() }
        guard let owner = path.last(where: { $0.rowMenu != nil })?.rowMenu else { return nil }
        return owner(chosen(path, p))
    }
    private func chosen(_ path: [_MWNode], _ p: CGPoint) -> [AnyHashable] {
        guard let l = path.last(where: { $0 is _MWListNode }) as? _MWListNode, let row = l.rows.first(where: { $0.frame.contains(p) }), let tag = row.tag else { return [] }
        let now = l.rows.filter { $0.traits["selected"] as? Bool == true }.compactMap(\.tag)
        if now.contains(tag) { return now }
        l.select(row, []); return [tag]
    }
    /// a double click on a row does the list's primary action
    func rowAction(at p: CGPoint) -> Bool {
        let path = path(to: p); guard let act = path.last(where: { $0.rowAction != nil })?.rowAction else { return false }
        let t = chosen(path, p); if t.isEmpty { return false }; act(t); return true
    }
    @objc func _mwPopContextMenu(_ e: NSEvent) -> Bool {
        _MWHostView.current = self; let p = convert(e.locationInWindow, from: nil)
        guard let nodes = menuNodes(at: p) else { return false }
        needsDisplay = true; let m = _mwMenu(nodes); if m.numberOfItems > 0 { m.popUp(positioning: nil, at: p, in: self) }; return true
    }
}
/// the titles of the menu that a right click on the text `text` opens, and choosing one of them
@_spi(ScionTest) public func _mwTestContextMenu(_ v: NSView, _ text: String, choose: String? = nil) -> [String] {
    guard let h = _mwFindHost(v), let p = _mwTestPoint(v, text), let nodes = h.menuNodes(at: h.convert(p, from: nil)) else { return [] }
    let m = _mwMenu(nodes); if let c = choose, let i = m.items.first(where: { $0.title == c }) { _ = (i.target as AnyObject).perform(i.action, with: i) }
    return m.items.map(\.title)
}

// MARK: fields with a prompt and a label of their own

extension TextField {
    public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) { let l = label(); self.init(text: text, label: l, prompt: prompt?._mwPlain ?? (l as? Text)?._mwPlain ?? "", onCommit: {}, secure: false) }
    public init<F>(value: Binding<F.FormatInput>, format: F, prompt: Text? = nil, @ViewBuilder label: () -> Label) where F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: _mwFormatted(value, format), prompt: prompt, label: label)
    }
    public init<F>(value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil, @ViewBuilder label: () -> Label) where F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: Binding(get: { value.wrappedValue.map(format.format) ?? "" }, set: { value.wrappedValue = try? format.parseStrategy.parse($0) }), prompt: prompt, label: label)
    }
    public init<V>(value: Binding<V>, formatter: Formatter, prompt: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(text: _mwFormatted(value, formatter), prompt: prompt, label: label)
    }
}
extension TextField where Label == Text {
    @_disfavoredOverload public init<S>(_ title: S, text: Binding<String>, prompt: Text?) where S: StringProtocol { self.init(text: text, prompt: prompt ?? Text(title)) { Text(title) } }
    public init<F>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where F: ParseableFormatStyle, F.FormatOutput == String { self.init(value: value, format: format, prompt: prompt ?? Text(titleKey)) { Text(titleKey) } }
    @_disfavoredOverload public init<S, F>(_ title: S, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where S: StringProtocol, F: ParseableFormatStyle, F.FormatOutput == String { self.init(value: value, format: format, prompt: prompt ?? Text(title)) { Text(title) } }
}
extension SecureField {
    public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) { let l = label(); field = TextField(text: text, label: l, prompt: prompt?._mwPlain ?? (l as? Text)?._mwPlain ?? "", onCommit: {}, secure: true) }
}
extension SecureField where Label == Text {
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?) { self.init(text: text, prompt: prompt ?? Text(titleKey)) { Text(titleKey) } }
    @_disfavoredOverload public init<S>(_ title: S, text: Binding<String>, prompt: Text?) where S: StringProtocol { self.init(text: text, prompt: prompt ?? Text(title)) { Text(title) } }
    @_disfavoredOverload public init<S>(_ title: S, text: Binding<String>, onCommit: @escaping () -> Void) where S: StringProtocol { field = TextField(text: text, label: Text(title), prompt: String(title), onCommit: onCommit, secure: true) }
}

// MARK: sections

extension Section where Parent: View, Content: View, Footer: View {
    public static func create(isExpanded: Binding<Bool>?, content: Content, header: Parent, footer: Footer) -> Section { var s = Section(header: header, footer: footer) { content }; s.isExpanded = isExpanded; return s }
    public func collapsible(_ collapsible: Bool) -> some View { self }   // (a section folds only where it says whether it is expanded)
}

// MARK: trees

public struct OutlineSubgroupChildren: View { let make: () -> AnyView; public var body: some View { make() } }
public struct OutlineGroup<Data, ID, Parent, Leaf, Subgroup> where Data: RandomAccessCollection, ID: Hashable {
    let data: Data, id: KeyPath<Data.Element, ID>, view: () -> AnyView
    var values: () -> [Any] = { [] }   // of a table's rows
}
extension OutlineGroup: View where Parent: View, Leaf: View, Subgroup: View { public var body: some View { view() } }
private func outline<E, ID, C, V>(_ data: C, _ id: KeyPath<E, ID>, _ children: @escaping (E) -> C?, _ content: @escaping (E) -> V) -> AnyView where C: RandomAccessCollection, C.Element == E, ID: Hashable, V: View {
    AnyView(ForEach(data, id: id) { e in
        if let sub = children(e) { DisclosureGroup(content: { outline(sub, id, children, content) }, label: { content(e) }) } else { content(e) }
    })
}
extension OutlineGroup where ID == Data.Element.ID, Parent: View, Parent == Leaf, Subgroup == DisclosureGroup<Parent, OutlineSubgroupChildren>, Data.Element: Identifiable {
    public init<E>(_ root: E, children: KeyPath<E, Data?>, @ViewBuilder content: @escaping (E) -> Leaf) where ID == E.ID, E: Identifiable, E == Data.Element {
        data = root[keyPath: children] ?? ([] as! Data); id = \.id; view = { AnyView(DisclosureGroup(content: { root[keyPath: children].map { outline($0, \E.id, { $0[keyPath: children] }, content) } }, label: { content(root) })) }
    }
    public init<E>(_ data: Data, children: KeyPath<E, Data?>, @ViewBuilder content: @escaping (E) -> Leaf) where ID == E.ID, E: Identifiable, E == Data.Element {
        self.data = data; id = \.id; view = { outline(data, \E.id, { $0[keyPath: children] }, content) }
    }
}
extension OutlineGroup where Parent: View, Parent == Leaf, Subgroup == DisclosureGroup<Parent, OutlineSubgroupChildren> {
    public init<E>(_ data: Data, id: KeyPath<E, ID>, children: KeyPath<E, Data?>, @ViewBuilder content: @escaping (E) -> Leaf) where E == Data.Element {
        self.data = data; self.id = id; view = { outline(data, id, { $0[keyPath: children] }, content) }
    }
}
