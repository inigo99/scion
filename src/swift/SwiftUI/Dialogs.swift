// Alerts and confirmation dialogs with the buttons and the text fields of their actions, shown as an NSAlert.
import Foundation
import AppKit

extension View {
    public func alert<A>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View where A: View {
        _mwDialog(Text(titleKey), isPresented, actions(), EmptyView(), addsCancel: false)
    }
    public func alert<A, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        _mwDialog(Text(titleKey), isPresented, when: data != nil, data.map(actions), EmptyView(), addsCancel: false)
    }
    public func alert<A, M>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View where A: View, M: View {
        _mwDialog(Text(titleKey), isPresented, actions(), message(), addsCancel: false)
    }
    public func alert<A, M, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        _mwDialog(Text(titleKey), isPresented, when: data != nil, data.map(actions), data.map(message), addsCancel: false)
    }
    @_disfavoredOverload public func alert<S, A>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View where S: StringProtocol, A: View {
        _mwDialog(Text(title), isPresented, actions(), EmptyView(), addsCancel: false)
    }
    @_disfavoredOverload public func alert<S, A, T>(_ title: S, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where S: StringProtocol, A: View {
        _mwDialog(Text(title), isPresented, when: data != nil, data.map(actions), EmptyView(), addsCancel: false)
    }
    @_disfavoredOverload public func alert<S, A, M>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View where S: StringProtocol, A: View, M: View {
        _mwDialog(Text(title), isPresented, actions(), message(), addsCancel: false)
    }
    @_disfavoredOverload public func alert<S, A, M, T>(_ title: S, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where S: StringProtocol, A: View, M: View {
        _mwDialog(Text(title), isPresented, when: data != nil, data.map(actions), data.map(message), addsCancel: false)
    }
    @_disfavoredOverload public func alert<A>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View where A: View {
        _mwDialog(title, isPresented, actions(), EmptyView(), addsCancel: false)
    }
    @_disfavoredOverload public func alert<A, T>(_ title: Text, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        _mwDialog(title, isPresented, when: data != nil, data.map(actions), EmptyView(), addsCancel: false)
    }
    @_disfavoredOverload public func alert<A, M>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View where A: View, M: View {
        _mwDialog(title, isPresented, actions(), message(), addsCancel: false)
    }
    @_disfavoredOverload public func alert<A, M, T>(_ title: Text, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        _mwDialog(title, isPresented, when: data != nil, data.map(actions), data.map(message), addsCancel: false)
    }
    public func confirmationDialog<A>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View where A: View {
        _mwDialog(Text(titleKey), isPresented, actions(), EmptyView(), addsCancel: true)
    }
    public func confirmationDialog<A, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        _mwDialog(Text(titleKey), isPresented, when: data != nil, data.map(actions), EmptyView(), addsCancel: true)
    }
    public func confirmationDialog<A, M>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View where A: View, M: View {
        _mwDialog(Text(titleKey), isPresented, actions(), message(), addsCancel: true)
    }
    public func confirmationDialog<A, M, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        _mwDialog(Text(titleKey), isPresented, when: data != nil, data.map(actions), data.map(message), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<S, A>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View where S: StringProtocol, A: View {
        _mwDialog(Text(title), isPresented, actions(), EmptyView(), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<S, A, T>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where S: StringProtocol, A: View {
        _mwDialog(Text(title), isPresented, when: data != nil, data.map(actions), EmptyView(), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<S, A, M>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View where S: StringProtocol, A: View, M: View {
        _mwDialog(Text(title), isPresented, actions(), message(), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<S, A, M, T>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where S: StringProtocol, A: View, M: View {
        _mwDialog(Text(title), isPresented, when: data != nil, data.map(actions), data.map(message), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<A>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View where A: View {
        _mwDialog(title, isPresented, actions(), EmptyView(), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<A, T>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View where A: View {
        _mwDialog(title, isPresented, when: data != nil, data.map(actions), EmptyView(), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<A, M>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View where A: View, M: View {
        _mwDialog(title, isPresented, actions(), message(), addsCancel: true)
    }
    @_disfavoredOverload public func confirmationDialog<A, M, T>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View where A: View, M: View {
        _mwDialog(title, isPresented, when: data != nil, data.map(actions), data.map(message), addsCancel: true)
    }
    public func alert<E, A>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: () -> A) -> some View where E: LocalizedError, A: View {
        _mwDialog(Text(error?.errorDescription ?? ""), isPresented, when: error != nil, actions(), EmptyView(), addsCancel: false)
    }
    public func alert<E, A, M>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: (E) -> A, @ViewBuilder message: (E) -> M) -> some View where E: LocalizedError, A: View, M: View {
        _mwDialog(Text(error?.errorDescription ?? ""), isPresented, when: error != nil, error.map(actions), error.map(message), addsCancel: false)
    }

    /// a dialog: its buttons are those of its actions, in their order with Cancel at the end; one with none has OK (a confirmation, Cancel)
    func _mwDialog<A, M>(_ title: Text, _ shown: Binding<Bool>, when ready: Bool = true, _ actions: A, _ message: M, addsCancel: Bool) -> some View where A: View, M: View {
        modifier(_MWWrap { n, c in
            guard shown.wrappedValue, ready else { c.host.dismissed(c.path); return n }
            var buttons: [_MWButtonNode] = [], fields: [NSTextField] = [], text: [String] = []
            for a in _mwResolve(actions, c.child("actions")) {
                a.all { if let b = $0 as? _MWButtonNode { buttons.append(b) } else if let f = ($0 as? _MWAppKitNode)?.view as? NSTextField { fields.append(f) } }
            }
            for m in _mwResolve(message, c.child("message")) { m.all { if let t = $0 as? _MWTextNode { text.append(t.string.string) } } }
            c.host.presentOnce(c.path) { _mwRunDialog(title._mwPlain, text.joined(separator: "\n"), buttons, fields, addsCancel: addsCancel) { shown.wrappedValue = false } }
            return n
        })
    }
}
func _mwRunDialog(_ title: String, _ text: String, _ actions: [_MWButtonNode], _ fields: [NSTextField], addsCancel: Bool, done: () -> Void) {
    let cancel = actions.first { $0.role == .cancel }
    let list = actions.filter { $0 !== cancel }
    let al = NSAlert()
    al.messageText = title; al.informativeText = text
    for b in list { let v = al.addButton(withTitle: b.text ?? ""); v.isEnabled = b.enabled; if b.role == .destructive { v.keyEquivalent = "" } }   // (Return does not destroy)
    if cancel != nil || addsCancel || list.isEmpty {
        let v = al.addButton(withTitle: cancel?.text ?? (addsCancel ? "Cancel" : "OK"))
        if !list.isEmpty { v.keyEquivalent = "\u{1b}" }
    }
    if !fields.isEmpty {
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: CGFloat(fields.count) * 30 - 6))
        for (i, f) in fields.enumerated() { f.removeFromSuperview(); f.frame = NSRect(x: 0, y: CGFloat(fields.count - 1 - i) * 30, width: 260, height: 24); box.addSubview(f) }
        al.accessoryView = box
    }
    let i = Int(al.runModal()) - 1000
    done()
    if i >= 0 && i < list.count { list[i].action() } else { cancel?.action() }
}
