// Common.swift: what the apps people use ask for and was not there: label styles of the app's own, menus, sliders and popovers in their other forms.
import AppKit
import Foundation

// MARK: - LabelStyle

@MainActor @preconcurrency public protocol LabelStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = LabelStyleConfiguration
}
public struct LabelStyleConfiguration {
    public struct Title: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Title") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    public struct Icon: View, _MWResolvable { let part: _MWPart; public typealias Body = Never; public var body: Never { _primitive("Icon") }; func _mwNodes(_ c: _MWContext) -> [_MWNode] { part.make(c) } }
    let t: _MWPart, i: _MWPart
    public var title: LabelStyleConfiguration.Title { .init(part: t) }
    public var icon: LabelStyleConfiguration.Icon { .init(part: i) }
}
public struct TitleOnlyLabelStyle: LabelStyle { public init() {}; public func makeBody(configuration: Configuration) -> some View { configuration.title } }
public struct IconOnlyLabelStyle: LabelStyle { public init() {}; public func makeBody(configuration: Configuration) -> some View { configuration.icon } }
public struct TitleAndIconLabelStyle: LabelStyle { public init() {}; public func makeBody(configuration: Configuration) -> some View { HStack(spacing: 6) { configuration.icon; configuration.title } } }
public struct DefaultLabelStyle: LabelStyle { public init() {}; public func makeBody(configuration: Configuration) -> some View { HStack(spacing: 6) { configuration.icon; configuration.title } } }
extension LabelStyle where Self == TitleOnlyLabelStyle { public static var titleOnly: TitleOnlyLabelStyle { TitleOnlyLabelStyle() } }
extension LabelStyle where Self == IconOnlyLabelStyle { public static var iconOnly: IconOnlyLabelStyle { IconOnlyLabelStyle() } }
extension LabelStyle where Self == TitleAndIconLabelStyle { public static var titleAndIcon: TitleAndIconLabelStyle { TitleAndIconLabelStyle() } }
private struct _LabelStyleKey: EnvironmentKey { static var defaultValue: Int { 0 } }
private struct _OwnLabelStyleKey: EnvironmentKey { static var defaultValue: ((LabelStyleConfiguration, _MWContext) -> [_MWNode])? { nil } }
extension EnvironmentValues {
    /// 1: the title alone, 2: the icon alone, 0: both
    var _mwLabelStyle: Int { get { self[_LabelStyleKey.self] } set { self[_LabelStyleKey.self] = newValue } }
    /// the app's own
    var _mwOwnLabelStyle: ((LabelStyleConfiguration, _MWContext) -> [_MWNode])? { get { self[_OwnLabelStyleKey.self] } set { self[_OwnLabelStyleKey.self] = newValue } }
}
extension View {
    public func labelStyle<S>(_ style: S) -> some View where S: LabelStyle {
        transformEnvironment(\.self) { e in
            let outer = e._mwOwnLabelStyle, kind = e._mwLabelStyle, both = style is DefaultLabelStyle || style is TitleAndIconLabelStyle
            e._mwLabelStyle = style is TitleOnlyLabelStyle ? 1 : style is IconOnlyLabelStyle ? 2 : 0
            // a Label in the style has the style of outside
            e._mwOwnLabelStyle = both || e._mwLabelStyle != 0 ? nil : { k, c in var i = c.env; i._mwOwnLabelStyle = outer; i._mwLabelStyle = kind; return MainActor.assumeIsolated { _mwResolve(style.makeBody(configuration: k), c.child("lb").with(env: i)) } }
        }
    }
}
extension Label where Title == LabelStyleConfiguration.Title, Icon == LabelStyleConfiguration.Icon {
    public init(_ configuration: LabelStyleConfiguration) { self.init(title: { configuration.title }, icon: { configuration.icon }) }
}

// MARK: - controls in their other forms

extension Slider {
    public init<V>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel, @ViewBuilder label: () -> Label)
        where V: BinaryFloatingPoint, V.Stride: BinaryFloatingPoint {
        let s = Slider<EmptyView, EmptyView>(value: value, in: bounds, onEditingChanged: onEditingChanged)
        self.init(value: s.value, range: s.range, step: nil, onEditingChanged: onEditingChanged, title: AnyView(label()), ends: (AnyView(minimumValueLabel), AnyView(maximumValueLabel)))
    }
    public init<V>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel, @ViewBuilder label: () -> Label)
        where V: BinaryFloatingPoint, V.Stride: BinaryFloatingPoint {
        let s = Slider<EmptyView, EmptyView>(value: value, in: bounds, step: step, onEditingChanged: onEditingChanged)
        self.init(value: s.value, range: s.range, step: s.step, onEditingChanged: onEditingChanged, title: AnyView(label()), ends: (AnyView(minimumValueLabel), AnyView(maximumValueLabel)))
    }
}
extension Slider where ValueLabel == EmptyView {
    public init<V>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) where V: BinaryFloatingPoint, V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, label: label, onEditingChanged: onEditingChanged)
    }
    public init<V>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) where V: BinaryFloatingPoint, V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, step: step, label: label, onEditingChanged: onEditingChanged)
    }
}
extension List where SelectionValue: Hashable {
    public init<Data, RowContent>(_ data: Data, selection: Binding<SelectionValue>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
        where Content == ForEach<Data, Data.Element.ID, RowContent>, Data: RandomAccessCollection, RowContent: View, Data.Element: Identifiable {
        self.init(selection: selection) { ForEach(data, content: rowContent) }
    }
}
extension View {
    public func popover<Item, Content>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge = .top, @ViewBuilder content: @escaping (Item) -> Content) -> some View
        where Item: Identifiable, Content: View {
        popover(isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }), attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge) { item.wrappedValue.map(content) }
    }
    public func popoverCore<Item, Content>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor, arrowEdges: Edge.Set?, @ViewBuilder content: @escaping (Item) -> Content) -> some View where Item: Identifiable, Content: View {
        popover(item: item, attachmentAnchor: attachmentAnchor, arrowEdge: .top, content: content)
    }
    /// ponytail: a mouse has no swipe, and a touchpad's goes to the scrolling: the actions are not reached
    public func swipeActions<T>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View where T: View { self }
    public func accessibility(label: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(label) }
    public func accessibility(hidden: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHidden(hidden) }
}
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    public func accessibility(hint: Text) -> ModifiedContent<Content, Modifier> { let t = _mwPlain(hint); return ModifiedContent(content: content, modifier: modifier.and { $0.hint = t }) }
}
extension EnvironmentValues { public var disableAutocorrection: Bool? { get { nil } set { } } }
public struct TabsPickerStyle: PickerStyle, _MWBuiltinPicker { public init() {}; var kind: Int { 1 } }
extension PickerStyle where Self == TabsPickerStyle { public static var tabs: TabsPickerStyle { .init() } }
public struct ToolbarCommands: Commands { public init() {}; public typealias Body = Never; public var body: Never { _primitive("ToolbarCommands") }; public func _resolve(into r: inout _ResolvedCommands) {} }
extension Toggle where Label == ToggleStyleConfiguration.Label {
    public init(_ configuration: ToggleStyleConfiguration) { self.init(isOn: configuration.$isOn) { configuration.label } }
}
extension ForEach where Data == Range<Int>, ID == Int {
    public static func create(_ data: Range<Int>, content: @escaping (Int) -> Content) -> ForEach<Range<Int>, Int, Content> { ForEach(_mwData: data, id: { $0 }, content: content) }
}
