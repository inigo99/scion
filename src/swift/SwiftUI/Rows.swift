// Rows.swift: a table's rows written one by one (TableRow, ForEach, Section, OutlineGroup), a TabView's tabs written as Tab, and a
// slider's ticks. Table.swift draws the rows: each gives its values, in order.
import AppKit
import Foundation
import CoreTransferable
import UniformTypeIdentifiers

// MARK: - rows

/// a value of a table, and the title over the rows of a section, which the first of them carries
struct _MWRow { let value: Any; var header: AnyView? = nil; var drag: (() -> [_MWDragged])? = nil }
protocol _MWRowSource { func _mwRows() -> [_MWRow] }
func _mwRowsOf(_ x: Any) -> [_MWRow] { (x as? _MWRowSource)?._mwRows() ?? (x as? _MWTableRows)?._mwValues().map { _MWRow(value: $0) } ?? [] }

@resultBuilder public struct TableRowBuilder<Value> where Value: Identifiable {
    @_alwaysEmitIntoClient public static func buildExpression<Content>(_ content: Content) -> Content where Value == Content.TableRowValue, Content: TableRowContent { content }
    @_alwaysEmitIntoClient public static func buildBlock<C>(_ content: C) -> C where Value == C.TableRowValue, C: TableRowContent { content }
    @_alwaysEmitIntoClient public static func buildBlock<C0, C1>(_ c0: C0, _ c1: C1) -> TupleTableRowContent<Value, (C0, C1)> where Value == C0.TableRowValue, C0: TableRowContent, C1: TableRowContent, C0.TableRowValue == C1.TableRowValue { .init((c0, c1)) }
    @_alwaysEmitIntoClient public static func buildBlock<C0, C1, C2>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleTableRowContent<Value, (C0, C1, C2)> where Value == C0.TableRowValue, C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue { .init((c0, c1, c2)) }
    @_alwaysEmitIntoClient public static func buildIf<C>(_ content: C?) -> C? where Value == C.TableRowValue, C: TableRowContent { content }
    @_alwaysEmitIntoClient public static func buildEither<T, F>(first: T) -> _ConditionalContent<T, F> where Value == T.TableRowValue, T: TableRowContent, F: TableRowContent, T.TableRowValue == F.TableRowValue { .init(storage: .trueContent(first)) }
    @_alwaysEmitIntoClient public static func buildEither<T, F>(second: F) -> _ConditionalContent<T, F> where Value == F.TableRowValue, T: TableRowContent, F: TableRowContent, T.TableRowValue == F.TableRowValue { .init(storage: .falseContent(second)) }
}
@frozen public struct TupleTableRowContent<Value, T>: TableRowContent where Value: Identifiable {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    public var value: T
    @inlinable public init(_ value: T) { self.value = value }
    public var tableRowBody: Never { fatalError() }
}
extension TupleTableRowContent: _MWRowSource { func _mwRows() -> [_MWRow] { Mirror(reflecting: value).children.flatMap { _mwRowsOf($0.value) } } }
extension _ConditionalContent: TableRowContent where TrueContent: TableRowContent, FalseContent: TableRowContent, TrueContent.TableRowValue == FalseContent.TableRowValue {
    @usableFromInline internal init(storage: Storage) { self.init(_mwStorage: storage) }
    public typealias TableRowBody = Never
    public var tableRowBody: Never { fatalError() }
}
extension _ConditionalContent: _MWRowSource { func _mwRows() -> [_MWRow] { switch storage { case .trueContent(let t): return _mwRowsOf(t); case .falseContent(let f): return _mwRowsOf(f) } } }
extension Optional: TableRowContent where Wrapped: TableRowContent {
    public typealias TableRowBody = Never
    public var tableRowBody: Never { fatalError() }
}
extension Optional: _MWRowSource { func _mwRows() -> [_MWRow] { map { _mwRowsOf($0) } ?? [] } }

public struct TableRow<Value>: TableRowContent where Value: Identifiable {
    public typealias TableRowBody = Never
    public typealias TableRowValue = Value
    let value: Value
    public init(_ value: Value) { self.value = value }
    public var tableRowBody: Never { fatalError() }
}
extension TableRow: _MWRowSource { func _mwRows() -> [_MWRow] { [_MWRow(value: value)] } }
public struct EmptyTableRowContent<Value>: TableRowContent where Value: Identifiable {
    public typealias TableRowBody = Never
    public typealias TableRowValue = Value
    public init() {}
    public var tableRowBody: Never { fatalError() }
}
public struct TableHeaderRowContent<Value, Content>: TableRowContent where Value: Identifiable, Content: View {
    public typealias TableRowBody = Never
    public typealias TableRowValue = Value
    let content: Content
    public var tableRowBody: Never { fatalError() }
}
protocol _MWTableHeader { var _mwHeader: AnyView { get } }
extension TableHeaderRowContent: _MWTableHeader { var _mwHeader: AnyView { AnyView(content) } }

public protocol DynamicTableRowContent<Data>: TableRowContent {
    associatedtype Data: Collection
    var data: Self.Data { get }
}
extension ForEach: TableRowContent where Content: TableRowContent {
    public typealias TableRowBody = Never
    public typealias TableRowValue = Content.TableRowValue
    public var tableRowBody: Never { fatalError() }
    public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where V == Content.TableRowValue { self.data = data; self.content = content; idGenerator = { $0[keyPath: id] } }
    public init<V>(_ data: Data, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where V == Content.TableRowValue, ID == Data.Element.ID, Data.Element: Identifiable { self.data = data; self.content = content; idGenerator = { $0.id } }
}
extension ForEach: DynamicTableRowContent where Content: TableRowContent {}
extension ForEach: _MWRowSource { func _mwRows() -> [_MWRow] { data.flatMap { _mwRowsOf(content($0)) } } }
extension Section: TableRowContent where Parent: TableRowContent, Content: TableRowContent, Footer: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    public var tableRowBody: Never { fatalError() }
    public init<V, H>(@TableRowBuilder<V> content: () -> Content, @ViewBuilder header: () -> H) where Parent == TableHeaderRowContent<V, H>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue, H: View { self.header = .init(content: header()); self.content = content(); footer = .init() }
    @_disfavoredOverload public init<V, S>(_ header: S, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue, S: StringProtocol { self.header = .init(content: Text(header)); self.content = content(); footer = .init() }
    public init<V>(_ titleKey: LocalizedStringKey, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue { header = .init(content: Text(titleKey)); self.content = content(); footer = .init() }
}
extension Section: _MWRowSource {
    func _mwRows() -> [_MWRow] { var r = _mwRowsOf(content); if !r.isEmpty, let h = header as? _MWTableHeader { r[0].header = h._mwHeader }; return r + _mwRowsOf(footer) }
}
extension OutlineGroup: TableRowContent where ID == Data.Element.ID, Parent: TableRowContent, Parent == Leaf, Leaf == Subgroup, Data.Element == Parent.TableRowValue {
    public typealias TableRowValue = Parent.TableRowValue
    public typealias TableRowBody = Never
    public var tableRowBody: Never { fatalError() }
}
extension OutlineGroup where ID == Data.Element.ID, Parent: TableRowContent, Parent == Leaf, Leaf == Subgroup, Data.Element == Parent.TableRowValue {
    /// ponytail: the rows of all levels are shown, with no triangles to fold them
    public init<DataElement>(_ data: Data, children: KeyPath<DataElement, Data?>) where ID == DataElement.ID, Parent == TableRow<DataElement>, Leaf == TableRow<DataElement>, Subgroup == TableRow<DataElement>, DataElement: Identifiable, DataElement == Data.Element {
        self.data = data; id = \.id; view = { AnyView(EmptyView()) }
        func all(_ d: Data) -> [Any] { d.flatMap { [$0 as Any] + ($0[keyPath: children].map(all) ?? []) } }
        values = { all(data) }
    }
}
extension OutlineGroup: _MWRowSource { func _mwRows() -> [_MWRow] { values().map { _MWRow(value: $0) } } }

public protocol _TableRowContentModifier {}
public struct OnInsertTableRowModifier: _TableRowContentModifier { let types: [UTType], act: (Int, DropInfo) -> Void }
struct _DragRowModifier: _TableRowContentModifier { let drag: () -> [_MWDragged] }
extension ModifiedContent: TableRowContent where Content: TableRowContent, Modifier: _TableRowContentModifier {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    public var tableRowBody: Never { fatalError() }
}
extension ModifiedContent: _MWRowSource { func _mwRows() -> [_MWRow] { let r = _mwRowsOf(content); guard let d = (modifier as? _DragRowModifier)?.drag else { return r }; return r.map { var x = $0; x.drag = d; return x } } }
extension TableRowContent {
    public func draggable<T>(_ payload: @autoclosure @escaping () -> T) -> some TableRowContent<Self.TableRowValue> where T: Transferable { ModifiedContent(content: self, modifier: _DragRowModifier(drag: { [_MWDragged(payload())] })) }
}
extension DynamicTableRowContent {
    public func dropDestination<T>(for payloadType: T.Type = T.self, action: @escaping (Int, [T]) -> Void) -> ModifiedContent<Self, OnInsertTableRowModifier> where T: Transferable {
        ModifiedContent(content: self, modifier: OnInsertTableRowModifier(types: T._entries.map(\.type)) { i, info in _mwReceive(T.self, info) { action(i, $0) } })
    }
}
extension Table {
    public init(selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows: rows(), columns: columns(), selection: selection, multi: nil) }
    public init(selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows: rows(), columns: columns(), selection: nil, multi: selection) }
    public init(@TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows: rows(), columns: columns(), selection: nil, multi: nil) }
    public init(of valueType: Value.Type, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows: rows(), columns: columns(), selection: selection, multi: nil) }
    public init(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows: rows(), columns: columns(), selection: nil, multi: selection) }
    public init(of valueType: Value.Type, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows: rows(), columns: columns(), selection: nil, multi: nil) }
}
public struct TableColumnAlignment: Hashable, Sendable {
    let kind: Int
    public static var automatic: TableColumnAlignment { .init(kind: 0) }
    public static var leading: TableColumnAlignment { .init(kind: 0) }
    public static var center: TableColumnAlignment { .init(kind: 1) }
    public static var trailing: TableColumnAlignment { .init(kind: 2) }
    public static var numeric: TableColumnAlignment { .init(kind: 2) }
}
struct _AlignedColumn<Base: TableColumnContent>: TableColumnContent, _MWTableColumns {
    typealias TableRowValue = Base.TableRowValue
    typealias TableColumnSortComparator = Base.TableColumnSortComparator
    typealias TableColumnBody = Never
    var tableColumnBody: Never { fatalError() }
    let base: Base, alignment: Alignment
    func _mwColumns(_ into: inout [_MWColumn]) { let n = into.count; (base as? _MWTableColumns)?._mwColumns(&into); for i in n..<into.count { into[i].alignment = alignment } }
}
extension TableColumnContent {
    public func alignment(_ alignment: TableColumnAlignment) -> some TableColumnContent<Self.TableRowValue, Self.TableColumnSortComparator> { _AlignedColumn(base: self, alignment: [.leading, .center, .trailing][alignment.kind]) }
}
private struct _ColumnHeadersKey: EnvironmentKey { static var defaultValue: Visibility { .automatic } }
extension EnvironmentValues { var _mwColumnHeaders: Visibility { get { self[_ColumnHeadersKey.self] } set { self[_ColumnHeadersKey.self] = newValue } } }
extension View { public func tableColumnHeaders(_ visibility: Visibility) -> some View { environment(\._mwColumnHeaders, visibility) } }

// MARK: - tabs

public protocol TabContent<TabValue> {
    associatedtype TabValue: Hashable
    associatedtype _IdentifiedView: View
    associatedtype Body: TabContent
    @TabContentBuilder<Self.TabValue> @MainActor @preconcurrency var body: Self.Body { get }
    @ViewBuilder @MainActor @preconcurrency var _identifiedView: Self._IdentifiedView { get }
}
extension TabContent where Body == Never { public var body: Never { fatalError() } }
extension Never: TabContent {
    public typealias TabValue = Never
    public var _identifiedView: Never { fatalError() }
}
@resultBuilder public struct TabContentBuilder<TabValue> where TabValue: Hashable {
    public struct Content<C>: View where C: TabContent {
        let content: C
        public var body: some View { content._identifiedView }
    }
    @_alwaysEmitIntoClient public static func buildExpression<C>(_ content: C) -> C where TabValue == C.TabValue, C: TabContent { content }
    @_alwaysEmitIntoClient public static func buildBlock<C>(_ content: C) -> C where TabValue == C.TabValue, C: TabContent { content }
    @_alwaysEmitIntoClient public static func buildBlock<each C>(_ content: repeat each C) -> _TupleTabContent<TabValue, (repeat each C)> where repeat each C: TabContent { .init((repeat each content)) }
    @_alwaysEmitIntoClient public static func buildIf<C>(_ content: C?) -> C? where TabValue == C.TabValue, C: TabContent { content }
}
@frozen public struct _TupleTabContent<TabValue, T>: TabContent where TabValue: Hashable {
    public typealias Body = Never
    public var value: T
    @inlinable public init(_ value: T) { self.value = value }
    public var _identifiedView: some View { ForEach(0..<all.count, id: \.self) { all[$0] } }
    private var all: [AnyView] { MainActor.assumeIsolated { Mirror(reflecting: value).children.compactMap { ($0.value as? any TabContent).map { AnyView($0._identifiedView) } } } }
}
extension Optional: TabContent where Wrapped: TabContent {
    public typealias TabValue = Wrapped.TabValue
    public var _identifiedView: some View { self.map { AnyView($0._identifiedView) } ?? AnyView(EmptyView()) }
}
public struct Tab<Value, Content, Label> { let value: Value?, content: Content, label: Label }
extension Tab: TabContent where Value: Hashable, Content: View, Label: View {
    public typealias TabValue = Value
    public typealias Body = Never
    public var _identifiedView: some View { if let value { content.tabItem { label }.tag(value) } else { content.tabItem { label } } }
}
extension Tab where Value == Never, Content: View, Label: View {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { value = nil; self.content = content(); self.label = label() }
}
extension Tab where Value: Hashable, Content: View, Label: View {
    public init(value: Value, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.value = value; self.content = content(); self.label = label() }
}
extension Tab where Value == Never, Content: View, Label == DefaultTabLabel {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) { value = nil; self.content = content(); label = DefaultTabLabel(text: Text(titleKey)) }
    @_disfavoredOverload public init<S>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) where S: StringProtocol { value = nil; self.content = content(); label = DefaultTabLabel(text: Text(title)) }
}
extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, value: Value, @ViewBuilder content: () -> Content) { self.value = value; self.content = content(); label = DefaultTabLabel(text: Text(titleKey)) }
    @_disfavoredOverload public init<S>(_ title: S, systemImage: String, value: Value, @ViewBuilder content: () -> Content) where S: StringProtocol { self.value = value; self.content = content(); label = DefaultTabLabel(text: Text(title)) }
}
public struct DefaultTabLabel: View { let text: Text; public var body: some View { text } }
extension TabView {
    public init<C>(selection: Binding<SelectionValue>, @TabContentBuilder<SelectionValue> content: () -> C) where Content == TabContentBuilder<SelectionValue>.Content<C>, C: TabContent { self.selection = selection; self.content = .init(content: content()) }
    public init<C>(@TabContentBuilder<Never> content: () -> C) where SelectionValue == Never, Content == TabContentBuilder<Never>.Content<C>, C: TabContent { selection = nil; self.content = .init(content: content()) }
}
public struct TabBarOnlyTabViewStyle: TabViewStyle { public init() {} }
extension TabViewStyle where Self == TabBarOnlyTabViewStyle { public static var tabBarOnly: TabBarOnlyTabViewStyle { .init() } }

// MARK: - a slider's ticks (ponytail: the values the knob stops at; their marks are not drawn)

public protocol SliderTickContent<Value> {
    associatedtype Value: BinaryFloatingPoint
    associatedtype Body: SliderTickContent where Self.Body.Value == Self.Value
    var body: Self.Body { get }
}
public struct _NoSliderTicks<Value>: SliderTickContent where Value: BinaryFloatingPoint { public var body: _NoSliderTicks<Value> { self } }
public struct SliderTick<V>: SliderTickContent where V: BinaryFloatingPoint {
    public typealias Value = V
    let value: V
    public init(_ value: V) { self.value = value }
    public var body: _NoSliderTicks<V> { .init() }
}
public struct SliderTickContentForEach<Data, ID, Content>: SliderTickContent where Data: RandomAccessCollection, ID: Hashable, Content: SliderTickContent {
    public typealias Value = Content.Value
    let values: [Content]
    public init<V>(_ data: Data, id: KeyPath<V, ID>, @SliderTickBuilder<V> content: @escaping (V) -> Content) where V == Data.Element, Data.Element == Content.Value { values = data.map(content) }
    public var body: _NoSliderTicks<Value> { .init() }
}
@resultBuilder public struct SliderTickBuilder<V> where V: BinaryFloatingPoint {
    @_alwaysEmitIntoClient public static func buildExpression<C>(_ content: C) -> C where V == C.Value, C: SliderTickContent { content }
    @_alwaysEmitIntoClient public static func buildBlock<C>(_ content: C) -> C where V == C.Value, C: SliderTickContent { content }
}
protocol _MWTicks { var _mwTicks: [Double] { get } }
extension SliderTick: _MWTicks { var _mwTicks: [Double] { [Double(value)] } }
extension SliderTickContentForEach: _MWTicks { var _mwTicks: [Double] { values.flatMap { ($0 as? _MWTicks)?._mwTicks ?? [] } } }
extension Slider {
    public init<V, L, T>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> L = { EmptyView() }, @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel, @SliderTickBuilder<V> ticks: () -> T, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V == T.Value, L: View, T: SliderTickContent, V.Stride: BinaryFloatingPoint {
        let all = (ticks() as? _MWTicks)?._mwTicks ?? []
        self.value = Binding(get: { Double(value.wrappedValue) }, set: { x in value.wrappedValue = V(all.min { abs($0 - x) < abs($1 - x) } ?? x) })
        range = Double(bounds.lowerBound)...Double(bounds.upperBound); step = nil; self.onEditingChanged = onEditingChanged; title = AnyView(label()); ends = (AnyView(minimumValueLabel()), AnyView(maximumValueLabel()))
    }
}
