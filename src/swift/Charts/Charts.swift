// Charts (macOS 13): Swift Charts with Apple's names. A Chart draws line, area, point, bar, rectangle, rule and sector marks over x and y axes (numbers,
// dates or categories), with series, colors, a legend, stacks and groups of bars, annotations, symbols, line styles, the app's own axis marks (grid lines, ticks,
// value labels) and scale domains.
// ponytail: no chart selection or scrolling, and no
// log or other scale types (the scale type is accepted). Axes take at most 6 automatic values.
import Foundation
import SwiftUI
@_spi(Scion) import SwiftUI

// MARK: - plottable values

public protocol Plottable {
    associatedtype PrimitivePlottable
    var primitivePlottable: Self.PrimitivePlottable { get }
    init?(primitivePlottable: Self.PrimitivePlottable)
}
extension Int: Plottable {
    public var primitivePlottable: Int { self }
    public init?(primitivePlottable: Int) { self = primitivePlottable }
}
extension Double: Plottable {
    public var primitivePlottable: Double { self }
    public init?(primitivePlottable: Double) { self = primitivePlottable }
}
extension Float: Plottable {
    public var primitivePlottable: Float { self }
    public init?(primitivePlottable: Float) { self = primitivePlottable }
}
extension CGFloat: Plottable {
    public var primitivePlottable: CGFloat { self }
    public init?(primitivePlottable: CGFloat) { self = primitivePlottable }
}
extension String: Plottable {
    public var primitivePlottable: String { self }
    public init?(primitivePlottable: String) { self = primitivePlottable }
}
extension Date: Plottable {
    public var primitivePlottable: Date { self }
    public init?(primitivePlottable: Date) { self = primitivePlottable }
}

/// a value on an axis, as the chart places it: a number (dates as seconds) or a category
enum _MWPlot: Hashable {
    case number(Double), date(Double), category(String)
    init(_ v: Any) {
        switch v {
        case let d as Date: self = .date(d.timeIntervalSinceReferenceDate)
        case let i as Int: self = .number(Double(i))
        case let d as Double: self = .number(d)
        case let f as Float: self = .number(Double(f))
        case let c as CGFloat: self = .number(Double(c))
        case let s as String: self = .category(s)
        default: self = .category(String(describing: v))
        }
    }
    var number: Double? { switch self { case .number(let d), .date(let d): return d; case .category: return nil } }
}

public struct PlottableValue<Value: Plottable> {
    let label: String, value: Value
    public static func value(_ label: LocalizedStringKey, _ value: Value) -> PlottableValue<Value> { PlottableValue(label: "\(label)", value: value) }
    @_disfavoredOverload public static func value<S: StringProtocol>(_ label: S, _ value: Value) -> PlottableValue<Value> { PlottableValue(label: String(label), value: value) }
    public static func value(_ label: Text, _ value: Value) -> PlottableValue<Value> { PlottableValue(label: "", value: value) }
}

// MARK: - chart content

public protocol ChartContent {
    associatedtype Body: ChartContent
    @ChartContentBuilder var body: Self.Body { get }
}
extension Never: ChartContent {}   // (body: SwiftUI's, of Never: View)
private let _mwConformanceMarker: UInt8 = 0
extension ChartContent {
    public static var conformanceToChartContent: UnsafeRawPointer { withUnsafePointer(to: _mwConformanceMarker) { UnsafeRawPointer($0) } }
}

/// what a mark looks like: its modifiers, from the outermost
struct _MWMarkStyle {
    var curved = false, color: Color? = nil, symbol: BasicChartSymbolShape? = nil, symbolSize: CGFloat? = nil, line: StrokeStyle? = nil
    var by: String? = nil, group: String? = nil, corner: CGFloat = 0, opacity = 1.0, notes: [_MWNote] = []
}
/// a view next to a mark
struct _MWNote { let view: AnyView, position: AnnotationPosition, spacing: CGFloat }
/// a mark, as the chart draws it
struct _MWMark {
    enum Kind { case line, point, area, bar, rect, rule, sector }
    let kind: Kind, x: _MWPlot, y: _MWPlot, series: String?, style: _MWMarkStyle
    var from = _MWPlot.number(0)
    /// bars, rectangles and rules: where they end, when the program says it, and their sizes. A rule along an axis has only the other one
    var xEnd: _MWPlot? = nil, yEnd: _MWPlot? = nil, width = MarkDimension.automatic, height = MarkDimension.automatic
    var stacking = MarkStackingMethod.standard, across: Bool? = nil, inset: CGFloat = 0
    /// its kind in the legend, or its series
    var name: String? { style.by ?? series }
}
protocol _MWChartContent { func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) }
func _mwCollect(_ c: Any, _ into: inout [_MWMark], _ style: _MWMarkStyle) {
    if let m = c as? _MWChartContent { m._mwMarks(&into, style); return }
    if let cc = c as? any ChartContent { _mwCollectBody(cc, &into, style) }
}
private func _mwCollectBody<C: ChartContent>(_ c: C, _ into: inout [_MWMark], _ style: _MWMarkStyle) {
    if C.Body.self != Never.self { _mwCollect(c.body, &into, style) }
}

public struct LineMark: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let x: _MWPlot, y: _MWPlot, series: String?
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {
        self.x = _MWPlot(x.value); self.y = _MWPlot(y.value); series = nil
    }
    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) {
        self.x = _MWPlot(x.value); self.y = _MWPlot(y.value); self.series = "\(series.value)"
    }
}
extension LineMark: _MWChartContent {
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { into.append(_MWMark(kind: .line, x: x, y: y, series: series, style: style)) }
}
public struct AreaMark: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let x: _MWPlot, y: _MWPlot, from: _MWPlot, series: String?
    var stacking = MarkStackingMethod.standard
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) { self.x = _MWPlot(x.value); self.y = _MWPlot(y.value); from = .number(0); series = nil }
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, stacking: MarkStackingMethod) { self.init(x: x, y: y); self.stacking = stacking }
    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>, stacking: MarkStackingMethod = .standard) {
        self.x = _MWPlot(x.value); self.y = _MWPlot(y.value); from = .number(0); self.series = "\(series.value)"; self.stacking = stacking
    }
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.x = _MWPlot(x.value); y = _MWPlot(yEnd.value); from = _MWPlot(yStart.value); series = nil; stacking = .unstacked
    }
    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, series: PlottableValue<S>) {
        self.x = _MWPlot(x.value); y = _MWPlot(yEnd.value); from = _MWPlot(yStart.value); self.series = "\(series.value)"; stacking = .unstacked
    }
}
extension AreaMark: _MWChartContent {
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { into.append(_MWMark(kind: .area, x: x, y: y, series: series, style: style, from: from, stacking: stacking)) }
}
public struct PointMark: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let x: _MWPlot, y: _MWPlot
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) { self.x = _MWPlot(x.value); self.y = _MWPlot(y.value) }
}
extension PointMark: _MWChartContent {
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { into.append(_MWMark(kind: .point, x: x, y: y, series: nil, style: style)) }
}

// MARK: - bars, rectangles, rules and sectors

public struct MarkDimension: ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral {
    enum Kind { case automatic, fixed, ratio, inset }
    let kind: Kind, value: CGFloat
    init(_ k: Kind, _ v: CGFloat = 0) { kind = k; value = v }
    public init(integerLiteral v: Int) { self.init(.fixed, CGFloat(v)) }
    public init(floatLiteral v: Double) { self.init(.fixed, CGFloat(v)) }
    public static var automatic: MarkDimension { .init(.automatic) }
    public static func fixed(_ v: CGFloat) -> MarkDimension { .init(.fixed, v) }
    public static func ratio(_ v: CGFloat) -> MarkDimension { .init(.ratio, v) }
    public static func inset(_ v: CGFloat) -> MarkDimension { .init(.inset, v) }
    func of(_ all: CGFloat, automatic: CGFloat) -> CGFloat {
        switch kind { case .automatic: return all * automatic; case .fixed: return value; case .ratio: return all * value; case .inset: return max(0, all - 2 * value) }
    }
}
public struct MarkStackingMethod: Equatable {
    let kind: Int
    public static var standard: MarkStackingMethod { .init(kind: 0) }
    public static var normalized: MarkStackingMethod { .init(kind: 1) }
    public static var center: MarkStackingMethod { .init(kind: 2) }
    public static var unstacked: MarkStackingMethod { .init(kind: 3) }
}
public struct BarMark: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    var mark: _MWMark
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {
        mark = _MWMark(kind: .bar, x: _MWPlot(x.value), y: _MWPlot(y.value), series: nil, style: .init(), width: width, height: height, stacking: stacking)
    }
    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic) {
        mark = _MWMark(kind: .bar, x: _MWPlot(xStart.value), y: _MWPlot(y.value), series: nil, style: .init(), xEnd: _MWPlot(xEnd.value), height: height, stacking: .unstacked, across: true)
    }
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) {
        mark = _MWMark(kind: .bar, x: _MWPlot(x.value), y: _MWPlot(yStart.value), series: nil, style: .init(), yEnd: _MWPlot(yEnd.value), width: width, stacking: .unstacked, across: false)
    }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { into.append(mark.styled(style)) }
}
public struct RectangleMark: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    var mark: _MWMark
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic) {
        mark = _MWMark(kind: .rect, x: _MWPlot(x.value), y: _MWPlot(y.value), series: nil, style: .init(), width: width, height: height)
    }
    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        mark = _MWMark(kind: .rect, x: _MWPlot(xStart.value), y: _MWPlot(yStart.value), series: nil, style: .init(), xEnd: _MWPlot(xEnd.value), yEnd: _MWPlot(yEnd.value))
    }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { into.append(mark.styled(style)) }
}
/// a line across the chart (ponytail: the ends in points, yStart and the like, are not looked at)
public struct RuleMark: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    var mark: _MWMark
    public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        mark = _MWMark(kind: .rule, x: _MWPlot(x.value), y: .number(0), series: nil, style: .init(), across: false)
    }
    public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>) {
        mark = _MWMark(kind: .rule, x: .number(0), y: _MWPlot(y.value), series: nil, style: .init(), across: true)
    }
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        mark = _MWMark(kind: .rule, x: _MWPlot(x.value), y: _MWPlot(yStart.value), series: nil, style: .init(), yEnd: _MWPlot(yEnd.value), across: false)
    }
    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) {
        mark = _MWMark(kind: .rule, x: _MWPlot(xStart.value), y: _MWPlot(y.value), series: nil, style: .init(), xEnd: _MWPlot(xEnd.value), across: true)
    }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { into.append(mark.styled(style)) }
}
public struct SectorMark: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    var mark: _MWMark
    public init<A: Plottable>(angle: PlottableValue<A>, innerRadius: MarkDimension = .automatic, outerRadius: MarkDimension = .automatic, angularInset: CGFloat? = nil) {
        mark = _MWMark(kind: .sector, x: .number(0), y: _MWPlot(angle.value), series: nil, style: .init(), width: innerRadius, height: outerRadius, inset: angularInset ?? 0)
    }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { into.append(mark.styled(style)) }
}
extension _MWMark {
    func styled(_ s: _MWMarkStyle) -> _MWMark {
        _MWMark(kind: kind, x: x, y: y, series: series, style: s, from: from, xEnd: xEnd, yEnd: yEnd, width: width, height: height, stacking: stacking, across: across, inset: inset)
    }
}
public struct AnnotationPosition {
    let x: CGFloat, y: CGFloat   // -1, 0, 1: before the mark, in its middle, after it
    public static var automatic: AnnotationPosition { .top }
    public static var overlay: AnnotationPosition { .init(x: 0, y: 0) }
    public static var top: AnnotationPosition { .init(x: 0, y: -1) }
    public static var topLeading: AnnotationPosition { .init(x: -1, y: -1) }
    public static var topTrailing: AnnotationPosition { .init(x: 1, y: -1) }
    public static var leading: AnnotationPosition { .init(x: -1, y: 0) }
    public static var trailing: AnnotationPosition { .init(x: 1, y: 0) }
    public static var bottom: AnnotationPosition { .init(x: 0, y: 1) }
    public static var bottomLeading: AnnotationPosition { .init(x: -1, y: 1) }
    public static var bottomTrailing: AnnotationPosition { .init(x: 1, y: 1) }
}
extension ChartContent {
    public func foregroundStyle<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { let v = "\(value.value)"; return _mwModified { if $0.by == nil { $0.by = v } } }
    public func symbol<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent {   // ponytail: a circle for each, in its color
        let v = "\(value.value)"; return _mwModified { if $0.symbol == nil { $0.symbol = .circle }; if $0.by == nil { $0.by = v } }
    }
    public func position<D: Plottable>(by value: PlottableValue<D>, axis: Axis? = nil, span: MarkDimension = .automatic) -> some ChartContent { let v = "\(value.value)"; return _mwModified { if $0.group == nil { $0.group = v } } }
    public func cornerRadius(_ radius: CGFloat, style: RoundedCornerStyle = .continuous) -> some ChartContent { _mwModified { if $0.corner == 0 { $0.corner = radius } } }
    public func opacity(_ value: Double) -> some ChartContent { _mwModified { $0.opacity *= value } }
    public func annotation<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) -> some ChartContent {
        let n = _MWNote(view: AnyView(content()), position: position, spacing: spacing ?? 4); return _mwModified { $0.notes.append(n) }
    }
}

/// chart content with a modifier (ponytail: one type for all of them; Apple has one per modifier)
public struct _ChartContentModifier<Content: ChartContent>: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let content: Content, apply: (inout _MWMarkStyle) -> Void
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) {
        var s = style
        apply(&s)
        _mwCollect(content, &into, s)
    }
}
extension ChartContent {
    func _mwModified(_ f: @escaping (inout _MWMarkStyle) -> Void) -> _ChartContentModifier<Self> { _ChartContentModifier(content: self, apply: f) }
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some ChartContent {
        let c = style as? Color
        return _mwModified { if $0.color == nil { $0.color = c } }
    }
    public func symbol<S: ChartSymbolShape>(_ symbol: S) -> some ChartContent {
        let b = symbol as? BasicChartSymbolShape
        return _mwModified { if $0.symbol == nil { $0.symbol = b } }
    }
    public func symbolSize(_ size: CGFloat) -> some ChartContent { _mwModified { if $0.symbolSize == nil { $0.symbolSize = size } } }
    public func lineStyle(_ style: StrokeStyle) -> some ChartContent { _mwModified { if $0.line == nil { $0.line = style } } }
}

/// the line between two points; apps built with Xcode pass it in two registers, a number and a kind
/// ponytail: any but `linear` is the same curve, which never goes past its points
@frozen public struct InterpolationMethod {
    @usableFromInline var parameter: Double
    @usableFromInline var kind: UInt8
    init(kind: UInt8) { parameter = 0; self.kind = kind }
    public static var linear: InterpolationMethod { .init(kind: 0xff) }
    public static var monotone: InterpolationMethod { .init(kind: 3) }
    public static var catmullRom: InterpolationMethod { .init(kind: 1) }
    public static var cardinal: InterpolationMethod { .init(kind: 2) }
}
extension ChartContent {
    public func interpolationMethod(_ method: InterpolationMethod) -> some ChartContent { let c = method.kind != 0xff; return _mwModified { $0.curved = c } }
}
extension Path {
    mutating func _mwLine(_ ps: [CGPoint], curved: Bool) {
        for (i, p) in ps.enumerated() {
            if i == 0 { if isEmpty { move(to: p) } else { addLine(to: p) }; continue }
            let q = ps[i - 1], m = (p.x + q.x) / 2
            if curved { addCurve(to: p, control1: CGPoint(x: m, y: q.y), control2: CGPoint(x: m, y: p.y)) } else { addLine(to: p) }
        }
    }
}

// MARK: - symbols

public protocol ChartSymbolShape: Shape {}
public struct BasicChartSymbolShape: ChartSymbolShape {
    enum Kind { case circle, square, triangle, diamond, pentagon, plus, cross, asterisk }
    let kind: Kind
    public func path(in r: CGRect) -> Path {
        var p = Path()
        switch kind {
        case .square: p.addRect(r)
        case .diamond, .triangle, .pentagon, .plus, .cross, .asterisk:
            p.addLines([CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)])
            p.closeSubpath()
        case .circle: p.addEllipse(in: r)
        }
        return p
    }
}
extension ChartSymbolShape where Self == BasicChartSymbolShape {
    public static var circle: BasicChartSymbolShape { BasicChartSymbolShape(kind: .circle) }
    public static var square: BasicChartSymbolShape { BasicChartSymbolShape(kind: .square) }
    public static var triangle: BasicChartSymbolShape { BasicChartSymbolShape(kind: .triangle) }
    public static var diamond: BasicChartSymbolShape { BasicChartSymbolShape(kind: .diamond) }
    public static var pentagon: BasicChartSymbolShape { BasicChartSymbolShape(kind: .pentagon) }
    public static var plus: BasicChartSymbolShape { BasicChartSymbolShape(kind: .plus) }
    public static var cross: BasicChartSymbolShape { BasicChartSymbolShape(kind: .cross) }
    public static var asterisk: BasicChartSymbolShape { BasicChartSymbolShape(kind: .asterisk) }
}

// MARK: - builders

@frozen public struct BuilderPair<First, Second> {
    @usableFromInline var first: First
    @usableFromInline var second: Second
    @inlinable init(first: First, second: Second) { self.first = first; self.second = second }
}
extension BuilderPair where First: ChartContent, Second: ChartContent { public init(_ first: First, _ second: Second) { self.first = first; self.second = second } }
/// chart content as Xcode 26 builds it: nothing, and three or more pieces
@frozen public struct BuilderEmpty: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    @inlinable public init() {}
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) {}
}
@frozen public struct BuilderTuple<each Content> {
    @usableFromInline var content: (repeat each Content)
    @inlinable public init(_ content: repeat each Content) { self.content = (repeat each content) }
}
extension BuilderTuple: ChartContent, _MWChartContent where repeat each Content: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { repeat _mwCollect(each content, &into, style) }
}
extension BuilderPair: ChartContent, _MWChartContent where First: ChartContent, Second: ChartContent {
    public var body: Never { fatalError() }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { _mwCollect(first, &into, style); _mwCollect(second, &into, style) }
}
@frozen public enum BuilderConditional<TrueContent, FalseContent> {
    case trueContent(TrueContent)
    case falseContent(FalseContent)
}
extension BuilderConditional: ChartContent, _MWChartContent where TrueContent: ChartContent, FalseContent: ChartContent {
    public var body: Never { fatalError() }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) {
        switch self { case .trueContent(let t): _mwCollect(t, &into, style); case .falseContent(let f): _mwCollect(f, &into, style) }
    }
}
extension Optional: ChartContent, _MWChartContent where Wrapped: ChartContent {
    public var body: Never { fatalError() }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { if let w = self { _mwCollect(w, &into, style) } }
}
extension ForEach: ChartContent, _MWChartContent where Content: ChartContent {
    public var body: Never { fatalError() }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { for e in data { _mwCollect(content(e), &into, style) } }
}
extension ForEach where Content: ChartContent {
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> Content) {
        self.init(_mwData: data, id: { $0[keyPath: id] }, content: content)
    }
}
extension ForEach where ID == Data.Element.ID, Content: ChartContent, Data.Element: Identifiable {
    public init(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> Content) {
        self.init(_mwData: data, id: { $0.id }, content: content)
    }
}
@resultBuilder public struct ChartContentBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<C: ChartContent>(_ content: C) -> C { content }
    @_alwaysEmitIntoClient public static func buildBlock() -> EmptyChartContent { EmptyChartContent() }
    @_alwaysEmitIntoClient public static func buildPartialBlock<C: ChartContent>(first content: C) -> C { content }
    @_alwaysEmitIntoClient public static func buildPartialBlock<C0: ChartContent, C1: ChartContent>(accumulated: C0, next: C1) -> BuilderPair<C0, C1> {
        BuilderPair(first: accumulated, second: next)
    }
    @_alwaysEmitIntoClient public static func buildIf<C: ChartContent>(_ content: C?) -> C? { content }
    @_alwaysEmitIntoClient public static func buildEither<T: ChartContent, F: ChartContent>(first: T) -> BuilderConditional<T, F> { .trueContent(first) }
    @_alwaysEmitIntoClient public static func buildEither<T: ChartContent, F: ChartContent>(second: F) -> BuilderConditional<T, F> { .falseContent(second) }
    @_alwaysEmitIntoClient public static func buildLimitedAvailability<C: ChartContent>(_ content: C) -> AnyChartContent { AnyChartContent(content) }
}
public struct EmptyChartContent: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) {}
}
public struct AnyChartContent: ChartContent, _MWChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let content: Any
    public init<C: ChartContent>(_ content: C) { self.content = content }
    func _mwMarks(_ into: inout [_MWMark], _ style: _MWMarkStyle) { _mwCollect(content, &into, style) }
}

// MARK: - axes

public struct AxisValue {
    let value: Any
    public let index: Int
    public let count: Int
    public func `as`<P: Plottable>(_ type: P.Type) -> P? { value as? P }
}
public protocol AxisMark {
    associatedtype Body: AxisMark
    @AxisMarkBuilder var body: Self.Body { get }
}
extension Never: AxisMark {}
extension AxisMark {
    public static var conformanceToAxisMark: UnsafeRawPointer { withUnsafePointer(to: _mwConformanceMarker) { UnsafeRawPointer($0) } }
}
extension AxisMark { public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some AxisMark { self } }   // ponytail: axes keep their gray
/// an axis mark, as the chart draws it
enum _MWAxisMark {
    case grid(StrokeStyle?), tick(StrokeStyle?), label(AnyView?)
}
protocol _MWAxisMarks { func _mwAxisMarks(_ into: inout [_MWAxisMark]) }
func _mwCollectAxis(_ m: Any, _ into: inout [_MWAxisMark]) { (m as? _MWAxisMarks)?._mwAxisMarks(&into) }

public struct AxisGridLine: AxisMark, _MWAxisMarks {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let stroke: StrokeStyle?
    public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) { self.stroke = stroke }
    func _mwAxisMarks(_ into: inout [_MWAxisMark]) { into.append(.grid(stroke)) }
}
public struct AxisTick: AxisMark, _MWAxisMarks {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public struct Length {
        let points: CGFloat?
        public static var automatic: AxisTick.Length { Length(points: nil) }
        public static var label: AxisTick.Length { Length(points: nil) }
        public static func longestLabel() -> AxisTick.Length { Length(points: nil) }
        public static func label(extendPastBy: CGFloat) -> AxisTick.Length { Length(points: nil) }
    }
    let stroke: StrokeStyle?
    public init(centered: Bool? = nil, length: AxisTick.Length = .automatic, stroke: StrokeStyle? = nil) { self.stroke = stroke }
    func _mwAxisMarks(_ into: inout [_MWAxisMark]) { into.append(.tick(stroke)) }
}
public struct AxisValueLabelCollisionResolution {
    public static var automatic: AxisValueLabelCollisionResolution { .init() }
    public static var greedy: AxisValueLabelCollisionResolution { .init() }
    public static var truncate: AxisValueLabelCollisionResolution { .init() }
    public static var disabled: AxisValueLabelCollisionResolution { .init() }
}
public struct AxisValueLabelOrientation {
    public static var automatic: AxisValueLabelOrientation { .init() }
    public static var horizontal: AxisValueLabelOrientation { .init() }
    public static var vertical: AxisValueLabelOrientation { .init() }
    public static var verticalReversed: AxisValueLabelOrientation { .init() }
}
public struct AxisValueLabel<Content: View>: AxisMark, _MWAxisMarks {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let content: Content?
    public init(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
                collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
                orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil,
                @ViewBuilder content: () -> Content) {
        self.content = content()
    }
    func _mwAxisMarks(_ into: inout [_MWAxisMark]) { into.append(.label(content.map { AnyView($0) })) }
}
extension AxisValueLabel where Content == Text {
    /// the value itself, formatted
    public init(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
                collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
                orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        content = nil
    }
}
extension BuilderPair: AxisMark, _MWAxisMarks where First: AxisMark, Second: AxisMark {
    public var body: Never { fatalError() }

    func _mwAxisMarks(_ into: inout [_MWAxisMark]) { _mwCollectAxis(first, &into); _mwCollectAxis(second, &into) }
}
extension BuilderConditional: AxisMark, _MWAxisMarks where TrueContent: AxisMark, FalseContent: AxisMark {
    public var body: Never { fatalError() }

    func _mwAxisMarks(_ into: inout [_MWAxisMark]) {
        switch self { case .trueContent(let t): _mwCollectAxis(t, &into); case .falseContent(let f): _mwCollectAxis(f, &into) }
    }
}
extension Optional: AxisMark, _MWAxisMarks where Wrapped: AxisMark {
    public var body: Never { fatalError() }

    func _mwAxisMarks(_ into: inout [_MWAxisMark]) { if let w = self { _mwCollectAxis(w, &into) } }
}
public struct EmptyAxisMark: AxisMark, _MWAxisMarks {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
    func _mwAxisMarks(_ into: inout [_MWAxisMark]) {}
}
@resultBuilder public struct AxisMarkBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<M: AxisMark>(_ mark: M) -> M { mark }
    @_alwaysEmitIntoClient public static func buildBlock() -> EmptyAxisMark { EmptyAxisMark() }
    @_alwaysEmitIntoClient public static func buildPartialBlock<M: AxisMark>(first mark: M) -> M { mark }
    @_alwaysEmitIntoClient public static func buildPartialBlock<M0: AxisMark, M1: AxisMark>(accumulated: M0, next: M1) -> BuilderPair<M0, M1> {
        BuilderPair(first: accumulated, second: next)
    }
    @_alwaysEmitIntoClient public static func buildIf<M: AxisMark>(_ mark: M?) -> M? { mark }
    @_alwaysEmitIntoClient public static func buildEither<T: AxisMark, F: AxisMark>(first: T) -> BuilderConditional<T, F> { .trueContent(first) }
    @_alwaysEmitIntoClient public static func buildEither<T: AxisMark, F: AxisMark>(second: F) -> BuilderConditional<T, F> { .falseContent(second) }
}

public struct AxisMarkPreset {
    public static var automatic: AxisMarkPreset { .init() }
    public static var extended: AxisMarkPreset { .init() }
    public static var aligned: AxisMarkPreset { .init() }
    public static var inset: AxisMarkPreset { .init() }
}
public struct AxisMarkPosition {
    let kind: Int
    public static var automatic: AxisMarkPosition { .init(kind: 0) }
    public static var leading: AxisMarkPosition { .init(kind: 1) }
    public static var trailing: AxisMarkPosition { .init(kind: 2) }
    public static var top: AxisMarkPosition { .init(kind: 3) }
    public static var bottom: AxisMarkPosition { .init(kind: 4) }
}
public protocol AxisContent {
    associatedtype Body: AxisContent
    @AxisContentBuilder var body: Self.Body { get }
}
extension Never: AxisContent {}
/// an axis, as the chart draws it: the values to mark (nil: automatic), and what to draw at each
struct _MWAxis {
    let values: [Any]?, marks: (AxisValue) -> [_MWAxisMark]
}
protocol _MWAxisContent { func _mwAxes(_ into: inout [_MWAxis]) }
public struct AxisMarks<Content: AxisMark>: AxisContent, _MWAxisContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    let values: [Any]?, content: (AxisValue) -> Content
    public init<Values: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Values],
                                   @AxisMarkBuilder content: @escaping (AxisValue) -> Content) {
        self.values = values; self.content = content
    }
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, @AxisMarkBuilder content: @escaping (AxisValue) -> Content) {
        values = nil; self.content = content
    }
    func _mwAxes(_ into: inout [_MWAxis]) {
        let content = content
        into.append(_MWAxis(values: values) { v in var r: [_MWAxisMark] = []; _mwCollectAxis(content(v), &r); return r })
    }
}
extension AxisMarks where Content == BuilderPair<BuilderPair<AxisGridLine, AxisTick>, AxisValueLabel<Text>> {
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic) {
        self.init(preset: preset, position: position) { _ in
            BuilderPair(first: BuilderPair(first: AxisGridLine(), second: AxisTick()), second: AxisValueLabel())
        }
    }
}
extension BuilderPair: AxisContent, _MWAxisContent where First: AxisContent, Second: AxisContent {
    public var body: Never { fatalError() }

    func _mwAxes(_ into: inout [_MWAxis]) { (first as? _MWAxisContent)?._mwAxes(&into); (second as? _MWAxisContent)?._mwAxes(&into) }
}
public struct EmptyAxisContent: AxisContent, _MWAxisContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init() {}
    func _mwAxes(_ into: inout [_MWAxis]) {}
}
@resultBuilder public struct AxisContentBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<C: AxisContent>(_ content: C) -> C { content }
    @_alwaysEmitIntoClient public static func buildBlock() -> EmptyAxisContent { EmptyAxisContent() }
    @_alwaysEmitIntoClient public static func buildPartialBlock<C: AxisContent>(first content: C) -> C { content }
    @_alwaysEmitIntoClient public static func buildPartialBlock<C0: AxisContent, C1: AxisContent>(accumulated: C0, next: C1) -> BuilderPair<C0, C1> {
        BuilderPair(first: accumulated, second: next)
    }
}

// MARK: - scales

public protocol ScaleDomain {}
extension ClosedRange: ScaleDomain where Bound: Plottable {}
extension Array: ScaleDomain where Element: Plottable {}
public struct ScaleType: Hashable {
    let kind: Int
    public static var linear: ScaleType { .init(kind: 0) }
    public static var log: ScaleType { .init(kind: 1) }
    public static var squareRoot: ScaleType { .init(kind: 2) }
    public static var date: ScaleType { .init(kind: 3) }
    public static var category: ScaleType { .init(kind: 4) }
    public static func symmetricLog(slopeAtZero: Double = 1) -> ScaleType { .init(kind: 5) }
    public static func power(exponent: Double = 1) -> ScaleType { .init(kind: 6) }
}

/// what the views around a chart set: its axes and the ranges of its scales
struct _MWChartConfig {
    var xAxis: [_MWAxis]? = nil, yAxis: [_MWAxis]? = nil
    var xDomain: ClosedRange<Double>? = nil, yDomain: ClosedRange<Double>? = nil
    var colors: [String: Color] = [:], legend = true
}
private struct _MWChartConfigKey: EnvironmentKey { static var defaultValue: _MWChartConfig { _MWChartConfig() } }
extension EnvironmentValues {
    var _mwChart: _MWChartConfig { get { self[_MWChartConfigKey.self] } set { self[_MWChartConfigKey.self] = newValue } }
}
func _mwRange<D: ScaleDomain>(_ d: D) -> ClosedRange<Double>? {
    let m = Mirror(reflecting: d)
    if let lo = m.descendant("lowerBound").flatMap({ _MWPlot($0).number }), let hi = m.descendant("upperBound").flatMap({ _MWPlot($0).number }) { return lo...hi }
    return nil
}
extension View {
    public func chartXAxis<C: AxisContent>(@AxisContentBuilder content: () -> C) -> some View {
        var axes: [_MWAxis] = []
        (content() as? _MWAxisContent)?._mwAxes(&axes)
        return transformEnvironment(\._mwChart) { $0.xAxis = axes }
    }
    public func chartYAxis<C: AxisContent>(@AxisContentBuilder content: () -> C) -> some View {
        var axes: [_MWAxis] = []
        (content() as? _MWAxisContent)?._mwAxes(&axes)
        return transformEnvironment(\._mwChart) { $0.yAxis = axes }
    }
    public func chartLegend(_ visibility: Visibility) -> some View { transformEnvironment(\._mwChart) { if visibility == .hidden { $0.legend = false } } }
    public func chartForegroundStyleScale<V: Plottable, S: ShapeStyle>(_ mapping: KeyValuePairs<V, S>) -> some View {
        var m: [String: Color] = [:]; for (k, v) in mapping { if let c = v as? Color { m["\(k)"] = c } }
        return transformEnvironment(\._mwChart) { $0.colors.merge(m) { _, new in new } }
    }
    public func chartForegroundStyleScale<V: Plottable, S: ShapeStyle>(domain: [V], range: [S]) -> some View {
        var m: [String: Color] = [:]; for (k, v) in zip(domain, range) { if let c = v as? Color { m["\(k)"] = c } }
        return transformEnvironment(\._mwChart) { $0.colors.merge(m) { _, new in new } }
    }
    public func chartXAxis(_ visibility: Visibility) -> some View { transformEnvironment(\._mwChart) { if visibility == .hidden { $0.xAxis = [] } } }
    public func chartYAxis(_ visibility: Visibility) -> some View { transformEnvironment(\._mwChart) { if visibility == .hidden { $0.yAxis = [] } } }
    public func chartXScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> some View {
        let r = _mwRange(domain)
        return transformEnvironment(\._mwChart) { $0.xDomain = r }
    }
    public func chartYScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> some View {
        let r = _mwRange(domain)
        return transformEnvironment(\._mwChart) { $0.yDomain = r }
    }
}

// MARK: - the chart

public struct Chart<Content: ChartContent>: View {
    let content: Content
    @Environment(\._mwChart) var config
    public init(@ChartContentBuilder content: () -> Content) { self.content = content() }
    public init<Data, C>(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, Data.Element.ID, C>, Data: RandomAccessCollection, C: ChartContent, Data.Element: Identifiable {
        self.content = ForEach(_mwData: data, id: { $0.id }, content: content)
    }
    public init<Data, ID, C>(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, ID, C>, Data: RandomAccessCollection, ID: Hashable, C: ChartContent {
        self.content = ForEach(_mwData: data, id: { $0[keyPath: id] }, content: content)
    }
    public var body: some View {
        var marks: [_MWMark] = []
        _mwCollect(content, &marks, _MWMarkStyle())
        let config = config
        let names = marks.compactMap { $0.style.by }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { g in _MWChartPlot(marks: marks, config: config, names: names, size: g.size).view }
            if config.legend && !names.isEmpty {
                HStack(spacing: 12) {
                    ForEach(names.indices, id: \.self) { i in
                        HStack(spacing: 4) { Circle().fill(config.colors[names[i]] ?? _MWChartPlot.palette[i % _MWChartPlot.palette.count]).frame(width: 7, height: 7); Text(names[i]).font(.caption).foregroundColor(.secondary) }
                    }
                }
            }
        }
    }
}

/// a chart laid out in a size: where each mark, line and label goes
struct _MWChartPlot {
    static let palette: [Color] = [.blue, .green, .orange, .purple, .red, .teal, .pink, .yellow]
    let marks: [_MWMark], config: _MWChartConfig, names: [String], size: CGSize
    /// a bar as it stands: where on its axis, between which values, and its place in a group
    struct Bar { let mark: _MWMark, at: Double, lo: Double, hi: Double, across: Bool, slot: Int }
    func color(_ m: _MWMark, _ i: Int = 0) -> Color {
        let c = m.style.color ?? m.style.by.flatMap { config.colors[$0] } ?? m.style.by.flatMap { names.firstIndex(of: $0) }.map { Self.palette[$0 % Self.palette.count] } ?? Self.palette[i % Self.palette.count]
        return m.style.opacity < 1 ? c.opacity(m.style.opacity) : c
    }
    var view: some View {
        if marks.contains(where: { $0.kind == .sector }) { return AnyView(pie) }
        return AnyView(plane)
    }
    var pie: some View {
        let ms = marks.filter { $0.kind == .sector }, all = max(ms.reduce(0) { $0 + ($1.y.number ?? 0) }, 1e-9), c = CGPoint(x: size.width / 2, y: size.height / 2), whole = min(size.width, size.height) / 2
        var at = -90.0
        let parts: [(Path, Color)] = ms.enumerated().map { i, m in
            let end = at + (m.y.number ?? 0) / all * 360, outer = m.height.of(whole, automatic: 1), inner = m.width.kind == .automatic ? 0 : m.width.of(whole, automatic: 0)
            let gap = outer > 0 ? Double(m.inset / outer) * 180 / .pi : 0, a = Angle(degrees: at + gap), b = Angle(degrees: max(end - gap, at + gap)); at = end
            var p = Path(); p.addArc(center: c, radius: outer, startAngle: a, endAngle: b, clockwise: false)
            if inner > 0 { p.addArc(center: c, radius: inner, startAngle: b, endAngle: a, clockwise: true) } else { p.addLine(to: c) }
            p.closeSubpath(); return (p, color(m, i))
        }
        return ZStack { ForEach(parts.indices, id: \.self) { i in parts[i].0.fill(parts[i].1) } }.frame(width: size.width, height: size.height)
    }
    var plane: some View {
        func cats(_ of: (_MWMark) -> _MWPlot) -> [String] { marks.compactMap { if case .category(let c) = of($0) { return c }; return nil }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } } }
        let categories = cats { $0.x }, rows = cats { $0.y }
        func xNumber(_ p: _MWPlot) -> Double { if case .category(let c) = p { return Double(categories.firstIndex(of: c) ?? 0) }; return p.number ?? 0 }
        func yNumber(_ p: _MWPlot) -> Double { if case .category(let c) = p { return Double(rows.count - 1 - (rows.firstIndex(of: c) ?? 0)) }; return p.number ?? 0 }   // (the first one at the top)
        // bars that share a place are put one on the other, or side by side when they are in groups
        let groups = marks.compactMap { $0.style.group }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        var bars: [Bar] = [], totals: [String: Double] = [:], up: [String: Double] = [:], down: [String: Double] = [:]
        func lies(_ m: _MWMark) -> Bool { if let a = m.across { return a }; if case .category = m.y { return true }; if case .category = m.x { return false }; if case .date = m.y { return true }; return false }
        func place(_ m: _MWMark) -> String { "\(lies(m)) \(lies(m) ? yNumber(m.y) : xNumber(m.x)) \(m.style.group ?? "")" }
        for m in marks where m.kind == .bar { totals[place(m), default: 0] += abs(lies(m) ? xNumber(m.x) : yNumber(m.y)) }
        for m in marks where m.kind == .bar {
            let a = lies(m), k = place(m), at = a ? yNumber(m.y) : xNumber(m.x), slot = m.style.group.flatMap { groups.firstIndex(of: $0) } ?? 0
            var lo = 0.0, hi = a ? xNumber(m.x) : yNumber(m.y)
            if let e = a ? m.xEnd : m.yEnd { lo = hi; hi = a ? xNumber(e) : yNumber(e) }
            else if m.stacking != .unstacked {
                if m.stacking == .normalized { hi /= max(totals[k] ?? 1, 1e-9) }
                if hi >= 0 { lo = up[k] ?? (m.stacking == .center ? -(totals[k] ?? 0) / 2 : 0); hi += lo; up[k] = hi } else { lo = down[k] ?? 0; hi += lo; down[k] = hi }
            }
            bars.append(Bar(mark: m, at: at, lo: lo, hi: hi, across: a, slot: slot))
        }
        // areas of several series are put one on the other too
        var floors: [String: Double] = [:], area: [(mark: _MWMark, lo: Double, hi: Double)] = []
        for m in marks where m.kind == .area {
            let k = "\(xNumber(m.x))", lo = m.stacking == .unstacked ? m.from.number ?? 0 : floors[k] ?? 0, v = m.y.number ?? 0
            area.append((m, lo, m.stacking == .unstacked ? v : lo + v)); if m.stacking != .unstacked { floors[k] = lo + v }
        }
        var xs: [Double] = [], ys: [Double] = []
        for m in marks {
            switch m.kind {
            case .rule: if m.across == true { ys.append(yNumber(m.y)); if let e = m.xEnd { xs += [xNumber(m.x), xNumber(e)] } } else { xs.append(xNumber(m.x)); if let e = m.yEnd { ys += [yNumber(m.y), yNumber(e)] } }
            case .rect: xs.append(xNumber(m.x)); ys.append(yNumber(m.y)); if let e = m.xEnd { xs.append(xNumber(e)) }; if let e = m.yEnd { ys.append(yNumber(e)) }
            case .bar, .area: break
            default: xs.append(xNumber(m.x)); ys.append(yNumber(m.y))
            }
        }
        for b in bars { if b.across { xs += [b.lo, b.hi]; ys.append(b.at) } else { ys += [b.lo, b.hi]; xs.append(b.at) } }
        for a in area { xs.append(xNumber(a.mark.x)); ys += [a.lo, a.hi] }
        /// the room of a bar on its axis, in the axis' units: a category, or the least distance between two
        func step(_ v: [Double], _ cats: [String]) -> Double { if !cats.isEmpty { return 1 }; let u = Set(v).sorted(); let d = zip(u.dropFirst(), u).map { $0 - $1 }.filter { $0 > 1e-9 }.min(); return d ?? 1 }
        let onX = bars.filter { !$0.across }.map(\.at) + marks.filter { $0.kind == .rect && $0.xEnd == nil }.map { xNumber($0.x) }, onY = bars.filter { $0.across }.map(\.at) + marks.filter { $0.kind == .rect && $0.yEnd == nil }.map { yNumber($0.y) }
        let xStep = step(onX, categories), yStep = step(onY, rows)
        let xr: ClosedRange<Double> = config.xDomain ?? (!onX.isEmpty ? ((xs.min() ?? 0) - xStep / 2)...((xs.max() ?? 0) + xStep / 2) : bars.contains { $0.across } ? _mwPad(min(0, xs.min() ?? 0), xs.max() ?? 1, zero: true) : _mwPad(xs.min() ?? 0, xs.max() ?? 1, zero: false))
        let yr: ClosedRange<Double> = config.yDomain ?? (!onY.isEmpty || !rows.isEmpty ? ((ys.min() ?? 0) - yStep / 2)...((ys.max() ?? 0) + yStep / 2) : _mwPad(min(0, ys.min() ?? 0), ys.max() ?? 1, zero: true))
        let left: CGFloat = rows.isEmpty ? 44 : min(size.width / 3, max(44, CGFloat(rows.map(\.count).max() ?? 0) * 6.5 + 10)), bottom: CGFloat = 22, top: CGFloat = 6, right: CGFloat = 10
        let w = max(1, size.width - left - right), h = max(1, size.height - top - bottom)
        func px(_ v: Double) -> CGFloat { left + CGFloat((v - xr.lowerBound) / max(xr.upperBound - xr.lowerBound, 1e-9)) * w }
        func py(_ v: Double) -> CGFloat { top + h - CGFloat((v - yr.lowerBound) / max(yr.upperBound - yr.lowerBound, 1e-9)) * h }
        let isDate = marks.contains { if case .date = $0.x { return true }; return false }
        // the axes: the app's marks at its values, or a grid, ticks and labels at automatic ones
        func ticks(_ axis: _MWAxis?, _ r: ClosedRange<Double>, cats: [String], up: Bool = false) -> [(Double, AxisValue)] {
            func turned(_ i: Double) -> Double { up && !cats.isEmpty ? Double(cats.count - 1) - i : i }
            if let vs = axis?.values { return vs.enumerated().map { (turned(xNumberOrNumber($0.element, cats)), AxisValue(value: $0.element, index: $0.offset, count: vs.count)) } }
            if !cats.isEmpty { return cats.enumerated().map { (turned(Double($0.offset)), AxisValue(value: $0.element, index: $0.offset, count: cats.count)) } }
            let vs = _mwNiceTicks(r), dates = !up && isDate
            return vs.enumerated().map { ($0.element, AxisValue(value: dates ? Date(timeIntervalSinceReferenceDate: $0.element) as Any : $0.element, index: $0.offset, count: vs.count)) }
        }
        func xNumberOrNumber(_ v: Any, _ cats: [String]) -> Double { let p = _MWPlot(v); if case .category(let c) = p { return Double(cats.firstIndex(of: c) ?? 0) }; return p.number ?? 0 }
        func marksAt(_ axis: _MWAxis?, _ v: AxisValue) -> [_MWAxisMark] { axis.map { $0.marks(v) } ?? [.grid(nil), .tick(nil), .label(nil)] }
        func text(_ v: AxisValue, date: Bool) -> String {
            switch _MWPlot(v.value) {
            case .category(let c): return c
            case .date(let d):
                let f = DateFormatter(); f.dateFormat = "MMM d"; return f.string(from: Date(timeIntervalSinceReferenceDate: d))
            case .number(let d):
                return d == d.rounded() && abs(d) < 1e12 ? String(Int64(d)) : String(format: "%.2g", d)
            }
        }
        var grid = Path(), tickPath = Path()
        var labels: [(AnyView, CGPoint, Bool)] = []   // view, anchor point, on the x axis
        let xAxes: [_MWAxis?] = config.xAxis.map { $0.map { Optional($0) } } ?? [nil]
        let yAxes: [_MWAxis?] = config.yAxis.map { $0.map { Optional($0) } } ?? [nil]
        for axis in xAxes {
            for (v, av) in ticks(axis, xr, cats: categories) where v >= xr.lowerBound - 1e-9 && v <= xr.upperBound + 1e-9 {
                let x = px(v)
                for m in marksAt(axis, av) {
                    switch m {
                    case .grid: grid.move(to: CGPoint(x: x, y: top)); grid.addLine(to: CGPoint(x: x, y: top + h))
                    case .tick: tickPath.move(to: CGPoint(x: x, y: top + h)); tickPath.addLine(to: CGPoint(x: x, y: top + h + 4))
                    case .label(let custom): labels.append((custom ?? AnyView(Text(text(av, date: isDate))), CGPoint(x: x, y: top + h + 5), true))
                    }
                }
            }
        }
        for axis in yAxes {
            for (v, av) in ticks(axis, yr, cats: rows, up: true) where v >= yr.lowerBound - 1e-9 && v <= yr.upperBound + 1e-9 {
                let y = py(v)
                for m in marksAt(axis, av) {
                    switch m {
                    case .grid: grid.move(to: CGPoint(x: left, y: y)); grid.addLine(to: CGPoint(x: left + w, y: y))
                    case .tick: tickPath.move(to: CGPoint(x: left - 4, y: y)); tickPath.addLine(to: CGPoint(x: left, y: y))
                    case .label(let custom): labels.append((custom ?? AnyView(Text(text(av, date: false))), CGPoint(x: left - 6, y: y), false))
                    }
                }
            }
        }
        // the lines, one per series, and the points
        var seriesOrder: [String] = []
        for m in marks where m.kind == .line { let s = m.name ?? ""; if !seriesOrder.contains(s) { seriesOrder.append(s) } }
        let lines: [(Path, Color, StrokeStyle)] = seriesOrder.enumerated().map { i, s in
            let ms = marks.filter { $0.kind == .line && ($0.name ?? "") == s }.sorted { xNumber($0.x) < xNumber($1.x) }
            var p = Path()
            p._mwLine(ms.compactMap { m in m.y.number.map { CGPoint(x: px(xNumber(m.x)), y: py($0)) } }, curved: ms.first?.style.curved ?? false)
            return (p, ms.first.map { color($0, i) } ?? Self.palette[0], ms.first?.style.line ?? StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        var areaOrder: [String] = []
        for a in area { let s = a.mark.name ?? ""; if !areaOrder.contains(s) { areaOrder.append(s) } }
        let areas: [(Path, Color)] = areaOrder.enumerated().map { i, s in
            let ms = area.filter { ($0.mark.name ?? "") == s }.sorted { xNumber($0.mark.x) < xNumber($1.mark.x) }, curved = ms.first?.mark.style.curved ?? false
            var p = Path()
            p._mwLine(ms.map { CGPoint(x: px(xNumber($0.mark.x)), y: py($0.hi)) }, curved: curved)
            p._mwLine(ms.reversed().map { CGPoint(x: px(xNumber($0.mark.x)), y: py($0.lo)) }, curved: curved)
            if !p.isEmpty { p.closeSubpath() }
            return (p, ms.first.map { color($0.mark, i) } ?? Self.palette[0])
        }
        var boxes: [(rect: CGRect, mark: _MWMark)] = []
        let xBand = CGFloat(xStep / max(xr.upperBound - xr.lowerBound, 1e-9)) * w, yBand = CGFloat(yStep / max(yr.upperBound - yr.lowerBound, 1e-9)) * h
        for b in bars {
            let band = b.across ? yBand : xBand, n = CGFloat(max(1, groups.count)), dim = b.across ? b.mark.height : b.mark.width
            let share = groups.isEmpty ? band : band * 0.8 / n, thick = max(1, dim.of(share, automatic: groups.isEmpty ? 0.7 : 0.95)), mid = (b.across ? py(b.at) : px(b.at)) + (groups.isEmpty ? 0 : (CGFloat(b.slot) - (n - 1) / 2) * share)
            let a = b.across ? px(b.lo) : py(b.hi), z = b.across ? px(b.hi) : py(b.lo), from = min(a, z), long = abs(z - a)
            boxes.append((b.across ? CGRect(x: from, y: mid - thick / 2, width: long, height: thick) : CGRect(x: mid - thick / 2, y: from, width: thick, height: long), b.mark))
        }
        for m in marks where m.kind == .rect {
            let x0 = px(xNumber(m.x)), y0 = py(yNumber(m.y))
            func span(_ c: CGFloat, _ e: CGFloat?, _ band: CGFloat, _ d: MarkDimension) -> (CGFloat, CGFloat) { if let e = e { return (min(c, e), abs(e - c)) }; let t = d.of(band, automatic: 1); return (c - t / 2, t) }
            let (x, rw) = span(x0, m.xEnd.map { px(xNumber($0)) }, xBand, m.width), (y, rh) = span(y0, m.yEnd.map { py(yNumber($0)) }, yBand, m.height)
            boxes.append((CGRect(x: x, y: y, width: rw, height: rh), m))
        }
        let rules: [(Path, _MWMark)] = marks.filter { $0.kind == .rule }.map { m in
            var p = Path()
            if m.across == true { let y = py(yNumber(m.y)); p.move(to: CGPoint(x: m.xEnd == nil ? left : px(xNumber(m.x)), y: y)); p.addLine(to: CGPoint(x: m.xEnd.map { px(xNumber($0)) } ?? left + w, y: y)) }
            else { let x = px(xNumber(m.x)); p.move(to: CGPoint(x: x, y: m.yEnd == nil ? top : py(yNumber(m.y)))); p.addLine(to: CGPoint(x: x, y: m.yEnd.map { py(yNumber($0)) } ?? top + h)) }
            return (p, m)
        }
        var notes: [(note: _MWNote, at: CGPoint)] = []
        func note(_ m: _MWMark, _ r: CGRect) { for n in m.style.notes { notes.append((n, CGPoint(x: r.midX + n.position.x * (r.width / 2 + n.spacing), y: r.midY + n.position.y * (r.height / 2 + n.spacing)))) } }
        for b in boxes { note(b.mark, b.rect) }
        for r in rules { note(r.1, r.0.boundingRect) }
        for m in marks where m.kind == .line || m.kind == .point { note(m, CGRect(x: px(xNumber(m.x)), y: py(yNumber(m.y)), width: 0, height: 0)) }
        let points: [(CGPoint, Color, CGFloat, BasicChartSymbolShape)] = marks.filter { $0.kind == .point || ($0.kind == .line && $0.style.symbol != nil) }.map { m in
            let y = yNumber(m.y)
            let d = sqrt(m.style.symbolSize ?? 30)
            return (CGPoint(x: px(xNumber(m.x)), y: py(y)), color(m), d, m.style.symbol ?? .circle)
        }
        return ZStack(alignment: .topLeading) {
            grid.stroke(Color.gray.opacity(0.3), lineWidth: 0.5)
            tickPath.stroke(Color.gray.opacity(0.6), lineWidth: 0.5)
            ForEach(areas.indices, id: \.self) { i in areas[i].0.fill(areas[i].1) }
            ForEach(boxes.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: min(boxes[i].mark.style.corner, min(boxes[i].rect.width, boxes[i].rect.height) / 2)).fill(color(boxes[i].mark))
                    .frame(width: boxes[i].rect.width, height: boxes[i].rect.height).offset(x: boxes[i].rect.minX, y: boxes[i].rect.minY)
            }
            ForEach(lines.indices, id: \.self) { i in lines[i].0.stroke(lines[i].1, style: lines[i].2) }
            ForEach(points.indices, id: \.self) { i in
                points[i].3.fill(points[i].1).frame(width: points[i].2, height: points[i].2)
                    .offset(x: points[i].0.x - points[i].2 / 2, y: points[i].0.y - points[i].2 / 2)
            }
            ForEach(rules.indices, id: \.self) { i in rules[i].0.stroke(color(rules[i].1), style: rules[i].1.style.line ?? StrokeStyle(lineWidth: 1)) }
            ForEach(notes.indices, id: \.self) { i in
                let p = notes[i].note.position
                notes[i].note.view.fixedSize().frame(width: 200, height: 60, alignment: Alignment(horizontal: p.x < 0 ? .trailing : p.x > 0 ? .leading : .center, vertical: p.y < 0 ? .bottom : p.y > 0 ? .top : .center))
                    .offset(x: notes[i].at.x - (p.x < 0 ? 200 : p.x > 0 ? 0 : 100), y: notes[i].at.y - (p.y < 0 ? 60 : p.y > 0 ? 0 : 30))
            }
            ForEach(labels.indices, id: \.self) { i in
                let (v, p, onX) = labels[i]
                v.font(.caption).foregroundColor(.secondary).fixedSize()
                    .frame(width: onX ? 80 : left - 4, alignment: onX ? .center : .trailing)
                    .offset(x: onX ? p.x - 40 : p.x - left + 4, y: onX ? p.y : p.y - 7)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}
func _mwPad(_ lo: Double, _ hi: Double, zero: Bool) -> ClosedRange<Double> {
    if hi - lo < 1e-9 { return (lo - 1)...(hi + 1) }
    if zero { let t = _mwNiceTicks(lo...hi); return min(lo, t.first ?? lo)...max(hi, t.last ?? hi) }
    return lo...hi
}
/// about five round values covering a range
func _mwNiceTicks(_ r: ClosedRange<Double>) -> [Double] {
    let span = r.upperBound - r.lowerBound
    guard span > 0, span.isFinite else { return [r.lowerBound] }
    let raw = span / 5, mag = pow(10, floor(log10(raw)))
    let step = [1.0, 2, 2.5, 5, 10].map { $0 * mag }.first { $0 >= raw } ?? 10 * mag
    var v = ceil(r.lowerBound / step) * step, out: [Double] = []
    while v <= r.upperBound + step * 1e-6 && out.count < 7 { out.append(abs(v) < step * 1e-9 ? 0 : v); v += step }
    if out.count > 1, let lo = out.first, lo > r.lowerBound + step * 0.5 { out.insert(lo - step, at: 0) }
    return out
}
