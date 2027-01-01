// Transfer.swift: what goes in and out of a SwiftUI view as Transferable (macOS 13), and the modifiers and environment values of macOS 12
// to 26 that apps ask for. ponytail: drags go to other views of the app, not to other programs; nothing is copied from a view by the menu yet.
import AppKit
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// to the clipboard, each thing in its first form
func _mwCopy<T: Transferable>(_ items: [T]) {
    nonisolated(unsafe) let items = items
    Task { @MainActor in
        var all: [(String, Data)] = []
        for i in items { if let e = i._exports.first, let d = try? await i._data(e) { all.append((e.type.identifier, d)) } }
        guard !all.isEmpty else { return }
        let p = NSPasteboard.general; p.clearContents(); if let s = items as? [URL] { p.setString(s.map(\.absoluteString).joined(separator: "\n"), forType: NSPasteboardTypeString) }
        for (t, d) in all { p.setData(d, forType: t) }
    }
}
/// one thing that is dragged: in the app the value itself goes, and the provider for who wants data
struct _MWDragged {
    let provider: NSItemProvider; var value: Any? = nil
    init(provider: NSItemProvider) { self.provider = provider }
    init<T: Transferable>(_ v: T) { nonisolated(unsafe) let v = v; provider = NSItemProvider(); provider.register(v); value = v }
    /// of an AppKit view's drag
    init(_ i: NSPasteboardItem) {
        provider = NSItemProvider()
        for t in i.types { nonisolated(unsafe) let d = i.data(forType: t); provider.registerDataRepresentation(forTypeIdentifier: t, visibility: .all) { $0(d, nil); return nil } }
    }
    func fits(_ types: [UTType]) -> Bool { types.contains { provider.hasItemConforming(toTypeIdentifier: $0.identifier) } }
    /// for the pasteboard: its types at once, what they hold as soon as it is made
    var item: NSPasteboardItem {
        let i = NSPasteboardItem(); i.setString("", forType: _MWDragged.mark); nonisolated(unsafe) let p = provider, out = i
        for t in p.registeredTypeIdentifiers { i.setData(Data(), forType: t); _ = p.loadDataRepresentation(forTypeIdentifier: t) { d, _ in nonisolated(unsafe) let d = d; DispatchQueue.main.async { if let d { out.setData(d, forType: t) } } } }
        return i
    }
    static let mark = "org.scion.drag"
    /// the drag that began in a view, while it lasts
    nonisolated(unsafe) static var now: (items: [_MWDragged], move: _MWRowMove?, rows: IndexSet)?
}
/// dropped files, or what was dragged from the app, as what the app wants
func _mwReceive<T: Transferable>(_ type: T.Type, _ info: DropInfo, _ done: @escaping ([T]) -> Void) {
    let own = info.items.compactMap { $0.value as? T }
    if info.urls.isEmpty, own.count == info.items.count { done(own); return }
    nonisolated(unsafe) let done = done, items = info.items, urls = info.urls
    Task { @MainActor in
        var got: [T] = []
        for i in items { if let x = i.value as? T { got.append(x) } else if let x = try? await i.provider._load(T.self) { got.append(x) } }
        for u in urls {
            let mine = UTType(filenameExtension: u.pathExtension) ?? .data
            for e in T._entries where e.load != nil {
                if e.type == .fileURL { if let x = try? await T._make(.data(u.dataRepresentation), e) { got.append(x); break } } else if mine.conforms(to: e.type), let x = try? await T._make(.file(u), e) { got.append(x); break }
            }
        }
        if !got.isEmpty { done(got) }
    }
}

public struct DragConfiguration: Sendable { public init(allowMove: Bool = false, allowDelete: Bool = false) {} }
public struct DragDropPreviewsFormation: Hashable, Sendable { let kind: Int; public static var `default`: DragDropPreviewsFormation { .init(kind: 0) }; public static var pile: DragDropPreviewsFormation { .init(kind: 1) }; public static var list: DragDropPreviewsFormation { .init(kind: 2) }; public static var stack: DragDropPreviewsFormation { .init(kind: 3) } }
public struct DragSession {
    public enum Phase: Equatable { case initial, active, ended(DropOperation), dataTransferCompleted }
    public let phase: Phase
    let ids: [AnyHashable]
    public func draggedItemIDs<ItemID>(for type: ItemID.Type) -> [ItemID] where ItemID: Hashable { ids.compactMap { $0.base as? ItemID } }
}
public struct DropSession {
    public struct LocalSession { public func draggedItemIDs<ItemID>(for type: ItemID.Type) -> [ItemID] where ItemID: Hashable { [] } }
    public let location: CGPoint
    /// a drag that began in the app: there are none
    public var localSession: LocalSession? { nil }
}
extension View {
    public func draggable<T>(_ payload: @autoclosure @escaping () -> T) -> some View where T: Transferable { modifier(_MWWrap { n, _ in n.drag = { [_MWDragged(payload())] }; return n }) }
    public func draggable<ID>(containerItemID: ID, containerNamespace: Namespace.ID? = nil) -> some View where ID: Hashable, ID: Sendable { self }
    public func draggable<Item>(_ itemType: Item.Type = Item.self, containerNamespace: Namespace.ID? = nil, _ item: @escaping () -> Item?) -> some View where Item: Transferable, Item: Identifiable, Item.ID: Sendable { modifier(_MWWrap { n, _ in n.drag = { item().map { [_MWDragged($0)] } ?? [] }; return n }) }
    public func draggable<Item>(_ itemType: Item.Type = Item.self, item: @autoclosure @escaping () -> Item?, containerNamespace: Namespace.ID? = nil) -> some View where Item: Transferable, Item: Identifiable, Item.ID: Sendable { draggable(itemType, containerNamespace: containerNamespace, item) }
    public func dragContainer<Item, C>(for itemType: Item.Type = Item.self, in namespace: Namespace.ID? = nil, _ payload: @escaping ([Item.ID]) -> C) -> some View where Item: Transferable, Item: Identifiable, Item == C.Element, C: Collection, Item.ID: Sendable { self }
    public func dragConfiguration(_ configuration: DragConfiguration) -> some View { self }
    public func dragPreviewsFormation(_ formation: DragDropPreviewsFormation) -> some View { self }
    public func onDragSessionUpdated(_ onUpdate: @escaping (DragSession) -> Void) -> some View { self }
    public func copyable<T>(_ payload: @autoclosure @escaping () -> [T]) -> some View where T: Transferable {
        modifier(_MWWrap { n, _ in
            n.commands.append(("copy:", { let all = payload(); if all.isEmpty { return }; let p = NSPasteboard.general; _ = p.clearContents()
                if let s = all as? [String] { _ = p.setString(s.joined(separator: "\n"), forType: "public.utf8-plain-text") } else { _ = p.write(all.map { _MWDragged($0).item }) } }))
            return n
        })
    }
    public func dropDestination<T>(for payloadType: T.Type = T.self, isEnabled: Bool = true, action: @escaping ([T], DropSession) -> Void) -> some View where T: Transferable {
        _mwDropDestination(T.self, isEnabled, nil) { items, at in action(items, DropSession(location: at)) }
    }
    public func dropDestination<T>(for payloadType: T.Type = T.self, action: @escaping ([T], CGPoint) -> Bool, isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View where T: Transferable {
        _mwDropDestination(T.self, true, Binding(get: { false }, set: { isTargeted($0) })) { items, at in _ = action(items, at) }
    }
    func _mwDropDestination<T: Transferable>(_ type: T.Type, _ on: Bool, _ over: Binding<Bool>?, _ act: @escaping ([T], CGPoint) -> Void) -> some View {
        modifier(_MWWrap { n, _ in if on { n.drop = _MWDrop(types: T._entries.map(\.type), targeted: over, delegate: nil) { info in _mwReceive(T.self, info) { act($0, info.location) }; return true } }; return n })
    }
}

// MARK: - lists that change

public struct OnMoveTraitKey: _ViewTraitKey { public static var defaultValue: ((IndexSet, Int) -> Void)? { nil } }
public struct OnDeleteTraitKey: _ViewTraitKey { public static var defaultValue: ((IndexSet) -> Void)? { nil } }
extension ModifiedContent: DynamicViewContent where Content: DynamicViewContent, Modifier: ViewModifier { public var data: Content.Data { content.data } }
/// a row that .onMove lets go elsewhere: which of its ForEach it is
struct _MWRowMove { let group: String, index: Int, count: Int; let act: (IndexSet, Int) -> Void }
/// ponytail: a view of a ForEach is a row of its own; where one gives several, each counts
func _mwMovable(_ nodes: [_MWNode], _ act: @escaping (IndexSet, Int) -> Void, _ path: String) { for (i, n) in nodes.enumerated() where n.traits["still"] == nil { n.move = _MWRowMove(group: path, index: i, count: nodes.count, act: act) } }
extension View {
    public func moveDisabled(_ isDisabled: Bool) -> some View { modifier(_MWWrap { n, _ in if isDisabled { n.traits["still"] = true }; return n }) }
    public func deleteDisabled(_ isDisabled: Bool) -> some View { self }
}
extension DynamicViewContent {
    @inlinable public func onMove(perform action: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent { modifier(_TraitWritingModifier<OnMoveTraitKey>(value: action)) }
    @inlinable public func onDelete(perform action: ((IndexSet) -> Void)?) -> some DynamicViewContent { modifier(_TraitWritingModifier<OnDeleteTraitKey>(value: action)) }
}

// MARK: - where a scroll view is

public struct ScrollPosition: Equatable, Sendable {
    nonisolated(unsafe) var target: AnyHashable?; var anchor: UnitPoint?, edge: Edge?, turn = 0
    public init<ID>(idType: ID.Type = Never.self, edge: Edge) where ID: Hashable, ID: Sendable { self.edge = edge }
    public init<ID>(idType: ID.Type = Never.self) where ID: Hashable, ID: Sendable {}
    public init<ID>(id: ID, anchor: UnitPoint? = nil) where ID: Hashable, ID: Sendable { target = id; self.anchor = anchor }
    public mutating func scrollTo<ID>(id: ID, anchor: UnitPoint? = nil) where ID: Hashable, ID: Sendable { target = id; self.anchor = anchor; edge = nil; turn += 1 }
    public mutating func scrollTo(edge: Edge) { self.edge = edge; target = nil; turn += 1 }
}
extension View {
    public func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        modifier(_MWWrap { n, c in
            let p = position.wrappedValue, k = c.path + "#scrolled"
            if let t = p.target, c.host.store[k] as? ScrollPosition != p { c.host.store[k] = p; let h = c.host; DispatchQueue.main.async { ScrollViewProxy(host: h).scrollTo(t, anchor: p.anchor ?? anchor) } }
            return n
        })
    }
}

// MARK: - sheets' sizes

public struct PresentationSizingContext {}
public struct PresentationSizingRoot { let size: (ProposedViewSize) -> CGSize; public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { size(proposal) } }
public protocol PresentationSizing { func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize }
public struct FittedPresentationSizing: PresentationSizing, Sendable { public init() {}; public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(root.sizeThatFits(.unspecified)) } }
struct _WrappedSizing<Base: PresentationSizing>: PresentationSizing { let base: Base; func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { base.proposedSize(for: root, context: context) } }
extension PresentationSizing where Self == FittedPresentationSizing { public static var fitted: FittedPresentationSizing { .init() } }
extension PresentationSizing {
    public func fitted(horizontal: Bool, vertical: Bool) -> some PresentationSizing { _WrappedSizing(base: self) }
    public func sticky(horizontal: Bool = false, vertical: Bool = false) -> some PresentationSizing { _WrappedSizing(base: self) }
}
extension View { public func presentationSizing<S>(_ sizing: S) -> some View where S: PresentationSizing { self } }   // (a sheet has its content's size always)

// MARK: - text

extension Text {
    public struct Scale: Hashable, Sendable { let small: Bool; public static var `default`: Text.Scale { .init(small: false) }; public static var secondary: Text.Scale { .init(small: true) } }
    public func textScale(_ scale: Text.Scale, isEnabled: Bool = true) -> Text { scale.small && isEnabled ? font(.caption) : self }
    public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> Text { self }
    public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> Text { self }
    public func speechSpellsOutCharacters(_ value: Bool = true) -> Text { self }
    public func speechAlwaysIncludesPunctuation(_ value: Bool = true) -> Text { self }
    @_disfavoredOverload public init(_ resource: LocalizedStringResource) { self.init(verbatim: String(localized: resource)) }
}
extension TextField where Label == Text { @_disfavoredOverload public init(_ titleResource: LocalizedStringResource, text: Binding<String>) { self.init(String(localized: titleResource), text: text) } }
extension TextField {
    public init(text: Binding<String>, prompt: Text? = nil, axis: Axis, @ViewBuilder label: () -> Label) { self.init(text: text, label: label(), prompt: prompt?._mwPlain ?? "", onCommit: {}, secure: false) }
}
extension AttributeScopes.SwiftUIAttributes {
    public var font: FontAttribute { fatalError("only a name for a key path") }
    public var foregroundColor: ForegroundColorAttribute { fatalError("only a name for a key path") }
    public var backgroundColor: BackgroundColorAttribute { fatalError("only a name for a key path") }
    public var underlineStyle: UnderlineStyleAttribute { fatalError("only a name for a key path") }
    public var strikethroughStyle: StrikethroughStyleAttribute { fatalError("only a name for a key path") }
}
extension AttributeDynamicLookup { public subscript<T>(dynamicMember keyPath: KeyPath<AttributeScopes.SwiftUIAttributes, T>) -> T where T: AttributedStringKey { self[T.self] } }

// MARK: - accessibility

public enum AccessibilityHeadingLevel: UInt, Sendable { case unspecified, h1, h2, h3, h4, h5, h6 }
public struct AccessibilityTextContentType: Sendable { let kind: Int; public static let plain = AccessibilityTextContentType(kind: 0), console = AccessibilityTextContentType(kind: 1), fileSystem = AccessibilityTextContentType(kind: 2), messaging = AccessibilityTextContentType(kind: 3), narrative = AccessibilityTextContentType(kind: 4), sourceCode = AccessibilityTextContentType(kind: 5), spreadsheet = AccessibilityTextContentType(kind: 6), wordProcessing = AccessibilityTextContentType(kind: 7) }
public enum AccessibilityLabeledPairRole: Sendable { case label, content }
extension AccessibilityTraits { public static var isSearchField: AccessibilityTraits { .init(rawValue: 16) }; public static var updatesFrequently: AccessibilityTraits { .init(rawValue: 32) } }
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    public func accessibilityLabel(_ label: Text) -> ModifiedContent<Content, Modifier> { let t = _mwPlain(label); return ModifiedContent(content: content, modifier: modifier.and { $0.label = t }) }
    public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> ModifiedContent<Content, Modifier> { ModifiedContent(content: content, modifier: modifier.and { $0.traits.insert(.isHeader) }) }
}
extension View {
    public func accessibilityLabel(_ label: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { let t = _mwPlain(label); return modifier(AccessibilityAttachmentModifier { if isEnabled { $0.label = t } }) }
    public func accessibilityValue<S>(_ value: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol { let t = String(value); return modifier(AccessibilityAttachmentModifier { $0.value = t }) }
    public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { modifier(AccessibilityAttachmentModifier { $0.traits.subtract(traits) }) }
    public func accessibilitySortPriority(_ sortPriority: Double) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { modifier(AccessibilityAttachmentModifier { _ = $0 }) }
    public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { modifier(AccessibilityAttachmentModifier { $0.traits.insert(.isHeader) }) }
    public func accessibilityRotor<Entry, ID>(_ label: Text, entries: [Entry], entryID: KeyPath<Entry, ID>, entryLabel: KeyPath<Entry, String>) -> some View where ID: Hashable { self }
    public func accessibilityFocused<Value>(_ binding: AccessibilityFocusState<Value>.Binding, equals value: Value) -> some View where Value: Hashable { self }
    public func accessibilityLabeledPair<ID>(role: AccessibilityLabeledPairRole, id: ID, in namespace: Namespace.ID) -> some View where ID: Hashable { self }
    public func accessibilityRepresentation<V>(@ViewBuilder representation: () -> V) -> some View where V: View { self }
}

// MARK: - the environment

public enum ColorSchemeContrast: CaseIterable, Hashable, Sendable { case standard, increased }
public struct ResetFocusAction { public func callAsFunction(in namespace: Namespace.ID) {} }
private struct _TextContentTypeKey: EnvironmentKey { static var defaultValue: String? { nil } }
private struct _MenuIndicatorKey: EnvironmentKey { static var defaultValue: Visibility { .automatic } }
private struct _SymbolColorKey: EnvironmentKey { static var defaultValue: SymbolColorRenderingMode? { nil } }
private struct _ActiveKey: EnvironmentKey { static var defaultValue: Bool? { nil } }
extension EnvironmentValues {
    public var resetFocus: ResetFocusAction { ResetFocusAction() }
    public var undoManager: UndoManager? { MainActor.assumeIsolated { NSApplication.shared.keyWindow?.firstResponder?.value(forKey: "undoManager") as? UndoManager } }
    public var appearsActive: Bool { get { self[_ActiveKey.self] ?? true } set { self[_ActiveKey.self] = newValue } }
    public var textContentType: String? { get { self[_TextContentTypeKey.self] } set { self[_TextContentTypeKey.self] = newValue } }
    public var colorSchemeContrast: ColorSchemeContrast { .standard }
    public var accessibilityDifferentiateWithoutColor: Bool { false }
    public var menuIndicatorVisibility: Visibility { get { self[_MenuIndicatorKey.self] } set { self[_MenuIndicatorKey.self] = newValue } }
    public var symbolColorRenderingMode: SymbolColorRenderingMode? { get { self[_SymbolColorKey.self] } set { self[_SymbolColorKey.self] = newValue } }
}

// MARK: - other modifiers

public struct MenuOrder: Hashable, Sendable { let kind: Int; public static var automatic: MenuOrder { .init(kind: 0) }; public static var priority: MenuOrder { .init(kind: 1) }; public static var fixed: MenuOrder { .init(kind: 2) } }
extension View {
    public func safeAreaBar<V>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View where V: View { safeAreaInset(edge: edge, alignment: alignment, spacing: spacing, content: content) }
    public func scenePadding(_ edges: Edge.Set = .all) -> some View { padding(edges, 20) }
    public func contentMargins(_ length: CGFloat, for placement: ContentMarginPlacement = .automatic) -> some View { contentMargins(.all, length, for: placement) }
    public func lineLimit(_ limit: ClosedRange<Int>) -> some View { environment(\.lineLimit, limit.upperBound) }
    public func textScale(_ scale: Text.Scale, isEnabled: Bool = true) -> some View { transformEnvironment(\.font) { if scale.small && isEnabled { $0 = .caption } } }
    public func labelsVisibility(_ visibility: Visibility) -> some View { environment(\._mwLabelsHidden, visibility == .hidden) }
    public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center) -> some View { frame(maxWidth: axes.contains(.horizontal) ? .infinity : nil, maxHeight: axes.contains(.vertical) ? .infinity : nil, alignment: alignment) }
    public func modifierKeyAlternate<V>(_ modifiers: EventModifiers, @ViewBuilder _ alternate: () -> V) -> some View where V: View { self }
    // ponytail: these have no effect
    public func focusScope(_ namespace: Namespace.ID) -> some View { self }
    public func prefersDefaultFocus(_ prefersDefaultFocus: Bool = true, in namespace: Namespace.ID) -> some View { self }
    public func fileDialogMessage(_ message: Text?) -> some View { transformEnvironment(\._mwDialog) { $0.message = message?._mwPlain } }
    public func fileDialogConfirmationLabel(_ label: Text?) -> some View { transformEnvironment(\._mwDialog) { $0.button = label?._mwPlain } }
    public func containerCornerOffset(_ edges: Edge.Set, sizeToFit: Bool = false) -> some View { self }
    public func onModifierKeysChanged(mask: EventModifiers = .all, initial: Bool = true, _ action: @escaping (EventModifiers, EventModifiers) -> Void) -> some View {
        modifier(_MWWrap { n, c in
            let key = c.path + "#keys", host = c.host
            func now(_ f: NSEventModifierFlags) -> EventModifiers {
                var m = EventModifiers(); if f.contains(.shift) { m.insert(.shift) }; if f.contains(.control) { m.insert(.control) }; if f.contains(.option) { m.insert(.option) }
                if f.contains(.command) { m.insert(.command) }; if f.contains(.capsLock) { m.insert(.capsLock) }; return m.intersection(mask)
            }
            if host.store[key] == nil { let m = now(NSEvent.modifierFlags); host.store[key] = m; if initial { DispatchQueue.main.async { action(m, m) } } }
            n.onKeys = { f in let m = now(f), old = host.store[key] as? EventModifiers ?? []; if m != old { host.store[key] = m; action(old, m) } }
            return n
        })
    }
    public func scrollEdgeEffectStyle(_ style: ScrollEdgeEffectStyle?, for edges: Edge.Set) -> some View { self }
    public func labelReservedIconWidth(_ value: CGFloat) -> some View { self }
    public func labelIconToTitleSpacing(_ value: CGFloat) -> some View { self }
    public func menuOrder(_ order: MenuOrder) -> some View { self }
    public func onCommand(_ selector: Selector, perform action: (() -> Void)?) -> some View { modifier(_MWWrap { n, _ in if let f = action { n.commands.append((NSStringFromSelector(selector), f)) }; return n }) }
}

// MARK: - sheets of AppKit's windows

extension NSWindow {
    public final class HostingSheetRepresentation<Content> where Content: View {
        let window: NSWindow
        weak var parent: NSWindow?
        init(_ w: NSWindow, _ p: NSWindow) { window = w; parent = p }
        @MainActor public func dismiss() { parent?.endSheet(window) }
    }
    /// a view as a sheet of this window; its `dismiss` closes it
    @discardableResult public func beginSheet<Content>(@ViewBuilder content: () -> Content, completionHandler: (() -> Void)? = nil) -> HostingSheetRepresentation<Content> where Content: View {
        let v = content()
        return MainActor.assumeIsolated {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false), sheet = HostingSheetRepresentation<Content>(w, self)
            w.contentViewController = NSHostingController(rootView: v.environment(\.dismiss, DismissAction(action: { [weak self, weak w] in if let w { self?.endSheet(w) } })))
            beginSheet(w) { _ in completionHandler?() }
            return sheet
        }
    }
}
