// Styles.swift: styles that an app writes for LabeledContent and DisclosureGroup, and the views of macOS 12 to 26 that need little: when
// there is nothing to show, help, sharing, views that follow the clock, panes one over the other.
import AppKit
import Foundation
import CoreTransferable
import Symbols

/// a part of a control, handed to the style that the app writes for it
struct _MWPart { let make: (_MWContext) -> [_MWNode]; init<V: View>(_ v: V, _ k: String) { make = { _mwResolve(v, $0.child(k)) } } }

// MARK: - LabeledContentStyle

@MainActor @preconcurrency public protocol LabeledContentStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = LabeledContentStyleConfiguration
}
public struct LabeledContentStyleConfiguration {
    public struct Label: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Label") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    public struct Content: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Content") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    let l: _MWPart, k: _MWPart
    public var label: LabeledContentStyleConfiguration.Label { .init(part: l) }
    public var content: LabeledContentStyleConfiguration.Content { .init(part: k) }
}
public struct AutomaticLabeledContentStyle: LabeledContentStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { LabeledContent { configuration.content } label: { configuration.label } }
}
extension LabeledContentStyle where Self == AutomaticLabeledContentStyle { public static var automatic: AutomaticLabeledContentStyle { .init() } }
struct _LabeledStyleKey: EnvironmentKey { static var defaultValue: ((LabeledContentStyleConfiguration, _MWContext) -> [_MWNode])? { nil } }
extension View {
    public func labeledContentStyle<S>(_ style: S) -> some View where S: LabeledContentStyle {
        transformEnvironment(\._mwLabeledStyle) { was in   // what the style itself labels has the style of outside
            let outer = was; was = style is AutomaticLabeledContentStyle ? nil : { k, c in var e = c.env; e._mwLabeledStyle = outer; return MainActor.assumeIsolated { _mwResolve(style.makeBody(configuration: k), c.child("ls").with(env: e)) } }
        }
    }
}
extension LabeledContent where Label == Text, Content: View {
    @_disfavoredOverload public init(_ titleResource: LocalizedStringResource, @ViewBuilder content: () -> Content) { self.init(content: content, label: { Text(titleResource) }) }
}
extension LabeledContent where Label == Text, Content == Text {
    @_disfavoredOverload public init<S1, S2>(_ title: S1, value: S2) where S1: StringProtocol, S2: StringProtocol { self.init(content: { Text(value) }, label: { Text(title) }) }
    @_disfavoredOverload public init<S>(_ titleResource: LocalizedStringResource, value: S) where S: StringProtocol { self.init(content: { Text(value) }, label: { Text(titleResource) }) }
    public init<F>(_ titleKey: LocalizedStringKey, value: F.FormatInput, format: F) where F: FormatStyle, F.FormatInput: Equatable, F.FormatOutput == String { self.init(content: { Text(format.format(value)) }, label: { Text(titleKey) }) }
    @_disfavoredOverload public init<F>(_ titleResource: LocalizedStringResource, value: F.FormatInput, format: F) where F: FormatStyle, F.FormatInput: Equatable, F.FormatOutput == String { self.init(content: { Text(format.format(value)) }, label: { Text(titleResource) }) }
    @_disfavoredOverload public init<S, F>(_ title: S, value: F.FormatInput, format: F) where S: StringProtocol, F: FormatStyle, F.FormatInput: Equatable, F.FormatOutput == String { self.init(content: { Text(format.format(value)) }, label: { Text(title) }) }
}

// MARK: - DisclosureGroupStyle

@MainActor @preconcurrency public protocol DisclosureGroupStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = DisclosureGroupStyleConfiguration
}
public struct DisclosureGroupStyleConfiguration {
    public struct Label: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Label") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    public struct Content: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Content") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    public let label: DisclosureGroupStyleConfiguration.Label
    public let content: DisclosureGroupStyleConfiguration.Content
    @Binding public var isExpanded: Bool
}
public struct AutomaticDisclosureGroupStyle: DisclosureGroupStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { DisclosureGroup(isExpanded: configuration.$isExpanded) { configuration.content } label: { configuration.label } }
}
extension DisclosureGroupStyle where Self == AutomaticDisclosureGroupStyle { public static var automatic: AutomaticDisclosureGroupStyle { .init() } }
struct _DisclosureStyleKey: EnvironmentKey { static var defaultValue: ((DisclosureGroupStyleConfiguration, _MWContext) -> [_MWNode])? { nil } }
extension EnvironmentValues {
    var _mwLabeledStyle: ((LabeledContentStyleConfiguration, _MWContext) -> [_MWNode])? { get { self[_LabeledStyleKey.self] } set { self[_LabeledStyleKey.self] = newValue } }
    var _mwDisclosureStyle: ((DisclosureGroupStyleConfiguration, _MWContext) -> [_MWNode])? { get { self[_DisclosureStyleKey.self] } set { self[_DisclosureStyleKey.self] = newValue } }
}
extension View {
    public func disclosureGroupStyle<S>(_ style: S) -> some View where S: DisclosureGroupStyle {
        transformEnvironment(\._mwDisclosureStyle) { was in
            let outer = was; was = style is AutomaticDisclosureGroupStyle ? nil : { k, c in var e = c.env; e._mwDisclosureStyle = outer; return MainActor.assumeIsolated { _mwResolve(style.makeBody(configuration: k), c.child("ds").with(env: e)) } }
        }
    }
}

// MARK: - styles with nothing of their own here

public struct ButtonMenuStyle: MenuStyle, _MWBuiltinMenu { public init() {}; public func makeBody(configuration: Configuration) -> some View { EmptyView() }; var borderless: Bool { false } }
extension MenuStyle where Self == ButtonMenuStyle { public static var button: ButtonMenuStyle { .init() } }
public struct ButtonToggleStyle: ToggleStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        if configuration.isOn { Button { configuration.isOn.toggle() } label: { configuration.label }.buttonStyle(.borderedProminent) } else { Button { configuration.isOn.toggle() } label: { configuration.label } }
    }
}
extension ToggleStyle where Self == ButtonToggleStyle { public static var button: ButtonToggleStyle { .init() } }
extension BorderedListStyle { public init(alternatesRowBackgrounds: Bool) { self.init() } }
public struct BorderedTableStyle: TableStyle {
    public init() {}
    public init(alternatesRowBackgrounds: Bool) {}
    public func makeBody(configuration: BorderedTableStyle.Configuration) -> some View { EmptyView() }
}
extension TableStyle where Self == BorderedTableStyle { @_alwaysEmitIntoClient public static var bordered: BorderedTableStyle { .init() } }
public struct ScrollEdgeEffectStyle: Hashable, Sendable { let kind: Int; public static var automatic: ScrollEdgeEffectStyle { .init(kind: 0) }; public static var hard: ScrollEdgeEffectStyle { .init(kind: 1) }; public static var soft: ScrollEdgeEffectStyle { .init(kind: 2) } }
public struct SymbolColorRenderingMode: Hashable, Sendable { let kind: Int; public static var flat: SymbolColorRenderingMode { .init(kind: 0) }; public static var gradient: SymbolColorRenderingMode { .init(kind: 1) } }
@frozen public struct PlaceholderTextShapeStyle: ShapeStyle, _MWPaint { @inlinable public init() {}; func _mwColor(_ env: EnvironmentValues) -> NSColor { .placeholderTextColor } }
extension ShapeStyle where Self == PlaceholderTextShapeStyle { @_alwaysEmitIntoClient public static var placeholder: PlaceholderTextShapeStyle { .init() } }
@frozen public struct _SaturationEffect: ViewModifier, Equatable, _MWModifier {
    public var amount: Double
    @inlinable public init(amount: Double) { self.amount = amount }
    public var animatableData: Double { get { amount } set { amount = newValue } }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { content(c) }
}
@frozen public struct _IndefiniteSymbolEffectModifier: ViewModifier, _MWModifier {   // ponytail: symbols stand still
    @usableFromInline internal var effect: SymbolEffectConfiguration
    @usableFromInline internal var options: SymbolEffectOptions
    @usableFromInline internal var isActive: Bool
    @_alwaysEmitIntoClient internal init(effect: SymbolEffectConfiguration, options: SymbolEffectOptions, isActive: Bool) { self.effect = effect; self.options = options; self.isActive = isActive }
    public typealias Body = Never
    func _mwModify(_ c: _MWContext, _ content: @escaping (_MWContext) -> [_MWNode]) -> [_MWNode] { content(c) }
}

// MARK: - views

public struct VSplitView<Content>: View where Content: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public typealias Body = Never
    public var body: Never { _primitive("VSplitView") }
}
extension VSplitView: _MWResolvable {   // ponytail: the divider does not move, as HSplitView's
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        var nodes: [_MWNode] = []
        for (i, n) in _mwResolve(content, c).enumerated() { if i > 0 { nodes.append(_MWDividerNode()) }; nodes.append(n) }
        return [_MWStackNode(.vertical, spacing: 0, cross: .center, nodes)]
    }
}

@frozen public struct FillShapeView<Content, Style, Background>: ShapeView where Content: Shape, Style: ShapeStyle, Background: View {
    @usableFromInline internal typealias ViewType = ModifiedContent<_ShapeView<Content, Style>, _BackgroundModifier<Background>>
    @usableFromInline internal var view: FillShapeView<Content, Style, Background>.ViewType
    @_alwaysEmitIntoClient public var shape: Content { get { view.content.shape } set { view.content.shape = newValue } }
    @_alwaysEmitIntoClient public var style: Style { get { view.content.style } set { view.content.style = newValue } }
    @_alwaysEmitIntoClient public var fillStyle: FillStyle { get { view.content.fillStyle } set { view.content.fillStyle = newValue } }
    @_alwaysEmitIntoClient public var background: Background { get { view.modifier.background } set { view.modifier.background = newValue } }
    @_alwaysEmitIntoClient public init(shape: Content, style: Style, fillStyle: FillStyle, background: Background) { view = .init(content: _ShapeView(shape: shape, style: style, fillStyle: fillStyle), modifier: .init(background: background)) }
    public typealias Body = Never
    public var body: Never { _primitive("FillShapeView") }
}
extension FillShapeView: _MWResolvable { func _mwNodes(_ c: _MWContext) -> [_MWNode] { _mwResolve(view, c) } }
extension ShapeView {
    @_alwaysEmitIntoClient public func fill<S>(_ content: S = .foreground, style: FillStyle = FillStyle()) -> FillShapeView<Self.Content, S, Self> where S: ShapeStyle { FillShapeView(shape: shape, style: content, fillStyle: style, background: self) }
}

/// what a list or a window shows when there is nothing in it
public struct ContentUnavailableView<Label, Description, Actions>: View where Label: View, Description: View, Actions: View {
    let label: Label, description: Description, actions: Actions
    public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) { self.label = label(); self.description = description(); self.actions = actions() }
    public var body: some View {
        VStack(spacing: 8) { label.font(.title2.bold()); description.font(.callout).foregroundColor(.secondary).multilineTextAlignment(.center); actions }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    public init(_ title: LocalizedStringKey, image name: String, description: Text? = nil) { self.init { SwiftUI.Label(title, image: name) } description: { description } actions: { EmptyView() } }
    public init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) { self.init { SwiftUI.Label(title, systemImage: name) } description: { description } actions: { EmptyView() } }
    @_disfavoredOverload public init<S>(_ title: S, systemImage name: String, description: Text? = nil) where S: StringProtocol { self.init { SwiftUI.Label(title, systemImage: name) } description: { description } actions: { EmptyView() } }
}

public struct HelpLink: View {
    let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }
    public init(destination: URL) { action = { NSWorkspace.shared.open(destination) } }
    public init(anchor: String) { action = { _ = NSApplication.shared.sendAction(Selector(("showHelp:")), to: nil, from: nil) } }
    public var body: some View { Button(action: action) { Text(verbatim: "?").frame(minWidth: 10) } }
}
public struct DefaultButtonLabel: View { let text: String; public var body: some View { Text(verbatim: text) } }
extension Button where Label == DefaultButtonLabel {
    public init(role: ButtonRole, action: @escaping () -> Void) {
        self.init(role: role, action: action) { DefaultButtonLabel(text: role == .close ? "Close" : role == .cancel ? "Cancel" : role == .destructive ? "Delete" : "OK") }
    }
}

public struct DefaultShareLinkLabel: View { public var body: some View { Label("Share…", systemImage: "square.and.arrow.up") } }
/// ponytail: there is no share sheet on a PC: what is shared goes to the clipboard
public struct ShareLink<Data, PreviewImage, PreviewIcon, Label>: View where Data: RandomAccessCollection, Data.Element: Transferable, Label: View {
    let items: Data, label: Label
    init(_items: Data, label: Label) { items = _items; self.label = label }
    public var body: some View { Button { _mwCopy(Array(items)) } label: { label } }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Label == DefaultShareLinkLabel {
    public init(item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> { self.init(_items: CollectionOfOne(item), label: DefaultShareLinkLabel()) }
    public init(item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> { self.init(_items: CollectionOfOne(item), label: DefaultShareLinkLabel()) }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never {
    public init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<URL> { self.init(_items: CollectionOfOne(item), label: label()) }
    public init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<String> { self.init(_items: CollectionOfOne(item), label: label()) }
}

// MARK: - TimelineView

public enum TimelineScheduleMode: Sendable { case normal, lowFrequency }
public protocol TimelineSchedule {
    typealias Mode = TimelineScheduleMode
    associatedtype Entries: Sequence where Self.Entries.Element == Date
    func entries(from startDate: Date, mode: Self.Mode) -> Self.Entries
}
public struct PeriodicTimelineSchedule: TimelineSchedule, Sendable {
    let start: Date, step: TimeInterval
    public init(from startDate: Date, by interval: TimeInterval) { start = startDate; step = max(interval, 0.01) }
    public struct Entries: Sequence, IteratorProtocol, Sendable { var at: Date, step: TimeInterval; public mutating func next() -> Date? { defer { at += step }; return at } }
    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries { Entries(at: start + ((startDate.timeIntervalSince(start)) / step).rounded(.down) * step, step: step) }
}
public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable {
    public init() {}
    public struct Entries: Sequence, IteratorProtocol, Sendable { var at: Date; public mutating func next() -> Date? { defer { at += 60 }; return at } }
    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries { Entries(at: Date(timeIntervalSinceReferenceDate: (startDate.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)) }
}
public struct AnimationTimelineSchedule: TimelineSchedule, Sendable {
    let step: TimeInterval, paused: Bool
    public init(minimumInterval: Double? = nil, paused: Bool = false) { step = max(minimumInterval ?? 1 / 30, 1 / 60); self.paused = paused }
    public struct Entries: Sequence, IteratorProtocol, Sendable { var at: Date, step: TimeInterval, paused: Bool, begun = false; public mutating func next() -> Date? { if paused && begun { return nil }; defer { at += step; begun = true }; return at } }
    public func entries(from start: Date, mode: TimelineScheduleMode) -> Entries { Entries(at: start, step: step, paused: paused) }
}
extension TimelineSchedule where Self == PeriodicTimelineSchedule { @_alwaysEmitIntoClient public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule { .init(from: startDate, by: interval) } }
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule { @_alwaysEmitIntoClient public static var everyMinute: EveryMinuteTimelineSchedule { .init() } }
extension TimelineSchedule where Self == AnimationTimelineSchedule { @_alwaysEmitIntoClient public static var animation: AnimationTimelineSchedule { .init() } }
public struct TimelineView<Schedule, Content> where Schedule: TimelineSchedule {
    public struct Context {
        public enum Cadence: Comparable, Sendable { case live, seconds, minutes }
        public let date: Date, cadence: Cadence
    }
    let schedule: Schedule, content: (Context) -> Content
}
public typealias TimelineViewDefaultContext = TimelineView<EveryMinuteTimelineSchedule, Never>.Context
extension TimelineView: View where Content: View {
    public typealias Body = Never
    public var body: Never { _primitive("TimelineView") }
    @_disfavoredOverload public init(_ schedule: Schedule, @ViewBuilder content: @escaping (TimelineView<Schedule, Content>.Context) -> Content) { self.schedule = schedule; self.content = content }
    public init(_ schedule: Schedule, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> Content) { self.init(schedule) { (c: Context) in content(.init(date: c.date, cadence: c.cadence == .live ? .live : c.cadence == .seconds ? .seconds : .minutes)) } }
}
extension TimelineView: _MWResolvable where Content: View {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let now = Date(), k = c.path + "#timeline"; var shown = now, next: Date?
        for d in schedule.entries(from: now, mode: .normal).prefix(1000) { if d <= now { shown = d } else { next = d; break } }
        if let next, (c.host.store[k] as? Date).map({ $0 <= now || $0 > next }) ?? true {   // one timer at a time
            c.host.store[k] = next; DispatchQueue.main.asyncAfter(deadline: .now() + max(next.timeIntervalSince(now), 0.005)) { [weak h = c.host] in h?.setNeedsUpdate() }
        }
        return _mwResolve(content(Context(date: shown, cadence: .live)), c.child("t"))
    }
}
extension View {
    @_alwaysEmitIntoClient public func symbolEffect<T>(_ effect: T, options: SymbolEffectOptions = .default, isActive: Bool = true) -> some View where T: IndefiniteSymbolEffect, T: SymbolEffect { modifier(_IndefiniteSymbolEffectModifier(effect: effect.configuration, options: options, isActive: isActive)) }
}
