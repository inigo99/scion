// DatePicker: an NSDatePicker, with its label. Written from Apple's public documentation.
import AppKit
import Foundation

public struct DatePickerComponents: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let hourAndMinute = DatePickerComponents(rawValue: 0x0c)
    public static let date = DatePickerComponents(rawValue: 0xe0)
}
public struct DatePicker<Label>: View where Label: View {
    public typealias Components = DatePickerComponents
    let label: Label, selection: Binding<Date>, least: Date?, most: Date?, shown: DatePickerComponents
    init(_ label: Label, _ selection: Binding<Date>, _ least: Date?, _ most: Date?, _ shown: DatePickerComponents) { self.label = label; self.selection = selection; self.least = least; self.most = most; self.shown = shown }
    public typealias Body = Never
    public var body: Never { _primitive("DatePicker") }
}
extension DatePicker {
    public init(selection: Binding<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) { self.init(label(), selection, nil, nil, displayedComponents) }
    public init(selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) { self.init(label(), selection, range.lowerBound, range.upperBound, displayedComponents) }
    public init(selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) { self.init(label(), selection, range.lowerBound, nil, displayedComponents) }
    public init(selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) { self.init(label(), selection, nil, range.upperBound, displayedComponents) }
}
extension DatePicker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) { self.init(Text(titleKey), selection, nil, nil, displayedComponents) }
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) { self.init(Text(titleKey), selection, range.lowerBound, range.upperBound, displayedComponents) }
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) { self.init(Text(titleKey), selection, range.lowerBound, nil, displayedComponents) }
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) { self.init(Text(titleKey), selection, nil, range.upperBound, displayedComponents) }
    @_disfavoredOverload public init<S>(_ title: S, selection: Binding<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) where S: StringProtocol { self.init(Text(title), selection, nil, nil, displayedComponents) }
    @_disfavoredOverload public init<S>(_ title: S, selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) where S: StringProtocol { self.init(Text(title), selection, range.lowerBound, range.upperBound, displayedComponents) }
    @_disfavoredOverload public init<S>(_ title: S, selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) where S: StringProtocol { self.init(Text(title), selection, range.lowerBound, nil, displayedComponents) }
    @_disfavoredOverload public init<S>(_ title: S, selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) where S: StringProtocol { self.init(Text(title), selection, nil, range.upperBound, displayedComponents) }
}
extension DatePicker: _MWResolvable {
    func _mwNodes(_ c: _MWContext) -> [_MWNode] {
        let field = _mwResolve(_MWDateField(date: selection, least: least, most: most, shown: shown, kind: c.env._mwDatePickerKind, enabled: c.env.isEnabled, calendar: c.env.calendar, zone: c.env.timeZone, locale: c.env.locale).fixedSize(), c.child("d"))
        if c.env._mwLabelsHidden { return field }
        let name = _mwResolve(label, c.child("l"))
        if let row = _mwLabeled(c, name, _mwOne(field)) { return row }
        return _mwResolve(HStack(alignment: c.env._mwDatePickerKind == 1 ? .top : .center, spacing: 8) { label; _MWNodes(nodes: field) }, c.child("h"))
    }
}
/// what is resolved already, in a view
struct _MWNodes: View, _MWResolvable {
    let nodes: [_MWNode]
    typealias Body = Never
    var body: Never { _primitive("_MWNodes") }
    func _mwNodes(_ c: _MWContext) -> [_MWNode] { nodes }
}
struct _MWDateField: NSViewRepresentable {
    let date: Binding<Date>, least: Date?, most: Date?, shown: DatePickerComponents, kind: Int, enabled: Bool, calendar: Calendar, zone: TimeZone, locale: Locale
    final class Target: NSObject {
        var date: Binding<Date>
        init(_ d: Binding<Date>) { date = d }
        @objc func picked(_ p: NSDatePicker) { date.wrappedValue = p.dateValue }
    }
    func makeCoordinator() -> Target { Target(date) }
    func makeNSView(context: Context) -> NSDatePicker {
        let p = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 150, height: 22))
        p.target = context.coordinator; p.action = #selector(Target.picked(_:)); return p
    }
    func updateNSView(_ p: NSDatePicker, context: Context) {
        context.coordinator.date = date; p.calendar = calendar; p.timeZone = zone; p.locale = locale
        _mwSet(p, "datePickerStyle", kind == 1 ? 1 : kind == 2 ? 2 : 0); _mwSet(p, "datePickerElements", Int(shown.rawValue)); p.presentsCalendarOverlay = kind == 3
        p.minDate = least; p.maxDate = most; p.isEnabled = enabled; p.dateValue = date.wrappedValue
    }
}
private func _mwSet(_ p: NSObject, _ key: String, _ v: Int) { p.setValue(v, forKey: key) }

// MARK: - styles

@MainActor @preconcurrency public protocol DatePickerStyle {
    associatedtype _Body: View
    @ViewBuilder func _body(configuration: DatePicker<Self._Label>) -> Self._Body
    typealias _Label = _DatePickerStyleLabel
}
public struct _DatePickerStyleLabel: View {
    public typealias Body = Never
    public var body: Never { _primitive("_DatePickerStyleLabel") }
}
protocol _MWBuiltinDatePicker { var kind: Int { get } }   // 0 field and stepper, 1 calendar and clock, 2 field, 3 compact
public struct DefaultDatePickerStyle: DatePickerStyle, _MWBuiltinDatePicker { public init() {}; var kind: Int { 0 }; public func _body(configuration: DatePicker<_Label>) -> some View { configuration } }
public struct StepperFieldDatePickerStyle: DatePickerStyle, _MWBuiltinDatePicker { public init() {}; var kind: Int { 0 }; public func _body(configuration: DatePicker<_Label>) -> some View { configuration } }
public struct GraphicalDatePickerStyle: DatePickerStyle, _MWBuiltinDatePicker { public init() {}; var kind: Int { 1 }; public func _body(configuration: DatePicker<_Label>) -> some View { configuration } }
public struct FieldDatePickerStyle: DatePickerStyle, _MWBuiltinDatePicker { public init() {}; var kind: Int { 2 }; public func _body(configuration: DatePicker<_Label>) -> some View { configuration } }
public struct CompactDatePickerStyle: DatePickerStyle, _MWBuiltinDatePicker { public init() {}; var kind: Int { 3 }; public func _body(configuration: DatePicker<_Label>) -> some View { configuration } }
extension DatePickerStyle where Self == DefaultDatePickerStyle { public static var automatic: DefaultDatePickerStyle { DefaultDatePickerStyle() } }
extension DatePickerStyle where Self == StepperFieldDatePickerStyle { public static var stepperField: StepperFieldDatePickerStyle { StepperFieldDatePickerStyle() } }
extension DatePickerStyle where Self == GraphicalDatePickerStyle { public static var graphical: GraphicalDatePickerStyle { GraphicalDatePickerStyle() } }
extension DatePickerStyle where Self == FieldDatePickerStyle { public static var field: FieldDatePickerStyle { FieldDatePickerStyle() } }
extension DatePickerStyle where Self == CompactDatePickerStyle { public static var compact: CompactDatePickerStyle { CompactDatePickerStyle() } }
private struct _DatePickerKindKey: EnvironmentKey { static var defaultValue: Int { 0 } }
extension EnvironmentValues { var _mwDatePickerKind: Int { get { self[_DatePickerKindKey.self] } set { self[_DatePickerKindKey.self] = newValue } } }
extension View {
    public func datePickerStyle<S>(_ style: S) -> some View where S: DatePickerStyle { environment(\._mwDatePickerKind, (style as? _MWBuiltinDatePicker)?.kind ?? 0) }
}
