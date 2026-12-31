// FoundationMore.swift: more of Foundation's Swift API (macOS 12-15) that apps call, with Apple's names: numbers, byte counts,
// durations, lists, relative dates and URLs as text; Markdown and the parts of an AttributedString; web socket messages.
import Combine

// MARK: - numbers

public enum NumberFormatStyleConfiguration {
    public struct Precision: Codable, Hashable, Sendable {
        var fraction: ClosedRange<Int>?, integer: ClosedRange<Int>?, significant: ClosedRange<Int>?
        static func closed<R: RangeExpression>(_ r: R, _ most: Int) -> ClosedRange<Int> where R.Bound == Int { let x = r.relative(to: 0..<(most + 1)); return x.lowerBound...Swift.max(x.lowerBound, x.upperBound - 1) }
        public static func fractionLength(_ val: Int) -> Precision { Precision(fraction: val...val) }
        public static func fractionLength<R>(_ limits: R) -> Precision where R: RangeExpression, R.Bound == Int { Precision(fraction: closed(limits, 100)) }
        public static func integerLength(_ val: Int) -> Precision { Precision(integer: val...val) }
        public static func integerLength<R>(_ limits: R) -> Precision where R: RangeExpression, R.Bound == Int { Precision(integer: closed(limits, 100)) }
        public static func integerAndFractionLength(integer: Int, fraction: Int) -> Precision { Precision(fraction: fraction...fraction, integer: integer...integer) }
        public static func integerAndFractionLength<R1, R2>(integerLimits: R1, fractionLimits: R2) -> Precision where R1: RangeExpression, R2: RangeExpression, R1.Bound == Int, R2.Bound == Int { Precision(fraction: closed(fractionLimits, 100), integer: closed(integerLimits, 100)) }
        public static func significantDigits(_ digits: Int) -> Precision { Precision(significant: digits...digits) }
        public static func significantDigits<R>(_ limits: R) -> Precision where R: RangeExpression, R.Bound == Int { Precision(significant: closed(limits, 100)) }
    }
    public struct Grouping: Codable, Hashable, Sendable, CustomStringConvertible {
        let on: Bool
        public static var automatic: Grouping { Grouping(on: true) }
        public static var never: Grouping { Grouping(on: false) }
        public var description: String { on ? "automatic" : "never" }
    }
    public struct SignDisplayStrategy: Codable, Hashable, Sendable {
        let kind: Int   // 0 minus only, 1 never, 2 always, 3 always but for zero
        public static var automatic: SignDisplayStrategy { SignDisplayStrategy(kind: 0) }
        public static var never: SignDisplayStrategy { SignDisplayStrategy(kind: 1) }
        public static func always(includingZero: Bool = true) -> SignDisplayStrategy { SignDisplayStrategy(kind: includingZero ? 2 : 3) }
    }
    public struct Notation: Codable, Hashable, Sendable {
        let kind: Int
        public static var automatic: Notation { Notation(kind: 0) }
        public static var scientific: Notation { Notation(kind: 1) }
        public static var compactName: Notation { Notation(kind: 2) }
    }
    public struct DecimalSeparatorDisplayStrategy: Codable, Hashable, Sendable {
        let always: Bool
        public static var automatic: DecimalSeparatorDisplayStrategy { .init(always: false) }
        public static var always: DecimalSeparatorDisplayStrategy { .init(always: true) }
    }
    public typealias RoundingRule = FloatingPointRoundingRule
}
/// how a number is written; the styles below hold one, and ICU does it (its number skeletons)
struct _MWNumber: Codable, Hashable, Sendable {
    var grouping = NumberFormatStyleConfiguration.Grouping.automatic, sign = NumberFormatStyleConfiguration.SignDisplayStrategy.automatic, notation = NumberFormatStyleConfiguration.Notation.automatic
    var precision: NumberFormatStyleConfiguration.Precision?, scale: Double?, increment: Double?, point = false, rounding = 0
    static let rules: [FloatingPointRoundingRule] = [.toNearestOrEven, .toNearestOrAwayFromZero, .up, .down, .towardZero, .awayFromZero]
    func with(_ f: (inout _MWNumber) -> Void) -> _MWNumber { var n = self; f(&n); return n }
    mutating func round(_ r: FloatingPointRoundingRule, _ by: Double?) { rounding = _MWNumber.rules.firstIndex(of: r) ?? 0; increment = by }
    func text(_ value: Double, _ locale: Locale, unit: String = "", digits: String? = nil) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : value < 0 ? "-∞" : "∞" }
        var k = [unit]
        if let scale { k.append("scale/\(scale == scale.rounded() && abs(scale) < 1e15 ? String(Int64(scale)) : String(scale))") }
        k.append(["", "scientific", "compact-short"][notation.kind]); if !grouping.on { k.append("group-off") }
        k.append(["", "sign-never", "sign-always", "sign-except-zero"][sign.kind]); if point { k.append("decimal-always") }
        k.append(["rounding-mode-half-even", "rounding-mode-half-up", "rounding-mode-ceiling", "rounding-mode-floor", "rounding-mode-down", "rounding-mode-up"][rounding])
        func some(_ r: ClosedRange<Int>, _ one: String) -> String { String(repeating: one, count: r.lowerBound) + (r.upperBound > 30 ? "+" : String(repeating: "#", count: r.upperBound - r.lowerBound)) }
        if let i = increment, i > 0 { k.append("precision-increment/\(i == i.rounded() ? String(Int64(i)) : String(i))") }
        else if let s = precision?.significant { k.append(some(max(1, s.lowerBound)...max(1, s.upperBound), "@")) }
        else if let f = precision?.fraction { k.append(f.upperBound == 0 ? "precision-integer" : "." + some(f, "0")) }
        else if !unit.hasPrefix("currency"), notation.kind == 0 { k.append(".######") }
        if let i = precision?.integer { k.append("integer-width/" + (i.upperBound > 30 ? "+" : String(repeating: "#", count: i.upperBound - i.lowerBound)) + String(repeating: "0", count: i.lowerBound)) }
        return _scion_number(digits ?? "\(value)", k.filter { !$0.isEmpty }.joined(separator: " "), locale)
    }
}
public struct FloatingPointFormatStyle<Value: BinaryFloatingPoint>: Codable, Hashable, Sendable {
    public var locale: Locale
    var n = _MWNumber()
    public init(locale: Locale = .autoupdatingCurrent) { self.locale = locale }
    func with(_ f: (inout _MWNumber) -> Void) -> Self { var s = self; f(&s.n); return s }
    public func grouping(_ group: NumberFormatStyleConfiguration.Grouping) -> FloatingPointFormatStyle<Value> { with { $0.grouping = group } }
    public func precision(_ p: NumberFormatStyleConfiguration.Precision) -> FloatingPointFormatStyle<Value> { with { $0.precision = p } }
    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> FloatingPointFormatStyle<Value> { with { $0.sign = strategy } }
    public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> FloatingPointFormatStyle<Value> { with { $0.notation = notation } }
    public func scale(_ multiplicand: Double) -> FloatingPointFormatStyle<Value> { with { $0.scale = multiplicand } }
    public func decimalSeparator(strategy: NumberFormatStyleConfiguration.DecimalSeparatorDisplayStrategy) -> FloatingPointFormatStyle<Value> { with { $0.point = strategy.always } }
    public func rounded(rule: NumberFormatStyleConfiguration.RoundingRule = .toNearestOrEven, increment: Double? = nil) -> FloatingPointFormatStyle<Value> { with { $0.round(rule, increment) } }
}
extension FloatingPointFormatStyle: FormatStyle {
    public func format(_ value: Value) -> String { n.text(Double(value), locale) }
    public func locale(_ locale: Locale) -> FloatingPointFormatStyle<Value> { var s = self; s.locale = locale; return s }
}
extension FloatingPointFormatStyle: ParseableFormatStyle {
    public var parseStrategy: FloatingPointParseStrategy<FloatingPointFormatStyle<Value>> { FloatingPointParseStrategy(format: self) }
}
extension FloatingPointFormatStyle {
    public struct Percent: Codable, Hashable, Sendable {
        public var locale: Locale
        var n = _MWNumber()
        public init(locale: Locale = .autoupdatingCurrent) { self.locale = locale }
        func with(_ f: (inout _MWNumber) -> Void) -> Self { var s = self; f(&s.n); return s }
        public func grouping(_ group: NumberFormatStyleConfiguration.Grouping) -> FloatingPointFormatStyle<Value>.Percent { with { $0.grouping = group } }
        public func precision(_ p: NumberFormatStyleConfiguration.Precision) -> FloatingPointFormatStyle<Value>.Percent { with { $0.precision = p } }
        public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> FloatingPointFormatStyle<Value>.Percent { with { $0.sign = strategy } }
        public func scale(_ multiplicand: Double) -> FloatingPointFormatStyle<Value>.Percent { with { $0.scale = multiplicand } }
        public func rounded(rule: NumberFormatStyleConfiguration.RoundingRule = .toNearestOrEven, increment: Double? = nil) -> FloatingPointFormatStyle<Value>.Percent { with { $0.round(rule, increment) } }
    }
    public struct Currency: Codable, Hashable, Sendable {
        public var locale: Locale
        public let currencyCode: String
        var n = _MWNumber()
        public init(code: String, locale: Locale = .autoupdatingCurrent) { currencyCode = code; self.locale = locale }
        func with(_ f: (inout _MWNumber) -> Void) -> Self { var s = self; f(&s.n); return s }
        public func grouping(_ group: NumberFormatStyleConfiguration.Grouping) -> FloatingPointFormatStyle<Value>.Currency { with { $0.grouping = group } }
        public func precision(_ p: NumberFormatStyleConfiguration.Precision) -> FloatingPointFormatStyle<Value>.Currency { with { $0.precision = p } }
        public func scale(_ multiplicand: Double) -> FloatingPointFormatStyle<Value>.Currency { with { $0.scale = multiplicand } }
        public func rounded(rule: NumberFormatStyleConfiguration.RoundingRule = .toNearestOrEven, increment: Double? = nil) -> FloatingPointFormatStyle<Value>.Currency { with { $0.round(rule, increment) } }
    }
}
extension FloatingPointFormatStyle.Percent: FormatStyle {
    public func format(_ value: Value) -> String { n.scale == nil ? n.with { $0.scale = 100 }.text(Double(value), locale, unit: "percent") : n.text(Double(value), locale, unit: "percent") }
    public func locale(_ locale: Locale) -> FloatingPointFormatStyle<Value>.Percent { var s = self; s.locale = locale; return s }
}
extension FloatingPointFormatStyle.Currency: FormatStyle {
    public func format(_ value: Value) -> String { n.text(Double(value), locale, unit: "currency/" + currencyCode.uppercased()) }
    public func locale(_ locale: Locale) -> FloatingPointFormatStyle<Value>.Currency { var s = self; s.locale = locale; return s }
}
extension FormatStyle {
    public static func currency<Value>(code: String) -> Self where Self == FloatingPointFormatStyle<Value>.Currency, Value: BinaryFloatingPoint { Self(code: code) }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Float>.Percent { public static var percent: FloatingPointFormatStyle<Float>.Percent { .init() } }
public struct IntegerFormatStyle<Value: BinaryInteger>: Codable, Hashable, Sendable {
    public var locale: Locale
    var n = _MWNumber()
    public init(locale: Locale = .autoupdatingCurrent) { self.locale = locale }
    func with(_ f: (inout _MWNumber) -> Void) -> Self { var s = self; f(&s.n); return s }
    public func grouping(_ group: NumberFormatStyleConfiguration.Grouping) -> IntegerFormatStyle<Value> { with { $0.grouping = group } }
    public func precision(_ p: NumberFormatStyleConfiguration.Precision) -> IntegerFormatStyle<Value> { with { $0.precision = p } }
    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> IntegerFormatStyle<Value> { with { $0.sign = strategy } }
    public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> IntegerFormatStyle<Value> { with { $0.notation = notation } }
    public func scale(_ multiplicand: Double) -> IntegerFormatStyle<Value> { with { $0.scale = multiplicand } }
    public func rounded(rule: NumberFormatStyleConfiguration.RoundingRule = .toNearestOrEven, increment: Int? = nil) -> IntegerFormatStyle<Value> { with { $0.round(rule, increment.map { Double($0) }) } }
    public struct Percent: Codable, Hashable, Sendable {
        public var locale: Locale
        var n = _MWNumber()
        public init(locale: Locale = .autoupdatingCurrent) { self.locale = locale }
        public func grouping(_ group: NumberFormatStyleConfiguration.Grouping) -> IntegerFormatStyle<Value>.Percent { var s = self; s.n.grouping = group; return s }
        public func precision(_ p: NumberFormatStyleConfiguration.Precision) -> IntegerFormatStyle<Value>.Percent { var s = self; s.n.precision = p; return s }
    }
}
extension IntegerFormatStyle: ParseableFormatStyle {
    public func format(_ value: Value) -> String { n.text(Double(value), locale, digits: String(value)) }
    public func locale(_ locale: Locale) -> IntegerFormatStyle<Value> { var s = self; s.locale = locale; return s }
    public var parseStrategy: IntegerParseStrategy<IntegerFormatStyle<Value>> { IntegerParseStrategy(format: self) }
}
extension IntegerFormatStyle.Percent: FormatStyle {
    public func format(_ value: Value) -> String { n.text(Double(value), locale, unit: "percent", digits: String(value)) }
    public func locale(_ locale: Locale) -> IntegerFormatStyle<Value>.Percent { var s = self; s.locale = locale; return s }
}
extension FormatStyle where Self == IntegerFormatStyle<Int>.Percent { public static var percent: IntegerFormatStyle<Int>.Percent { .init() } }
extension BinaryInteger {
    public func formatted() -> String { IntegerFormatStyle<Self>().format(self) }
    public func formatted<S>(_ format: S) -> S.FormatOutput where Self == S.FormatInput, S: FormatStyle { format.format(self) }
    public func formatted<S>(_ format: S) -> S.FormatOutput where S: FormatStyle, S.FormatInput: BinaryInteger { format.format(S.FormatInput(self)) }
}

// MARK: - byte counts

public struct FormatStyleCapitalizationContext: Codable, Hashable, Sendable {
    let kind: Int
    public static var unknown: FormatStyleCapitalizationContext { .init(kind: 0) }
    public static var standalone: FormatStyleCapitalizationContext { .init(kind: 1) }
    public static var listItem: FormatStyleCapitalizationContext { .init(kind: 2) }
    public static var beginningOfSentence: FormatStyleCapitalizationContext { .init(kind: 3) }
    public static var middleOfSentence: FormatStyleCapitalizationContext { .init(kind: 4) }
    func fix(_ s: String) -> String { (1...3).contains(kind) ? s.prefix(1).uppercased() + s.dropFirst() : s }
}
extension Date.FormatStyle {
    public init(date: DateStyle? = nil, time: TimeStyle? = nil, locale: Locale = .autoupdatingCurrent, calendar: Calendar = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent, capitalizationContext: FormatStyleCapitalizationContext) {
        self.init(date: date, time: time, locale: locale, calendar: calendar, timeZone: timeZone)
    }
}
extension Date.FormatStyle: ParseStrategy, ParseableFormatStyle {
    public func parse(_ value: String) throws -> Date { guard let d = formatter.date(from: value) else { throw _MWParseError() }; return d }
    public var parseStrategy: Date.FormatStyle { self }
}
extension ParseableFormatStyle where Self == Date.FormatStyle { public static var dateTime: Date.FormatStyle { .init() } }
extension Date { public init<T>(_ value: T.ParseInput, strategy: T) throws where T: ParseStrategy, T.ParseOutput == Date { self = try strategy.parse(value) } }

public struct ByteCountFormatStyle: FormatStyle, Sendable {
    public enum Style: Int, Codable, Hashable, Sendable { case file = 0, memory, decimal, binary }
    public struct Units: OptionSet, Codable, Hashable, Sendable {
        public var rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue == 0 ? 0x0FFFF : rawValue }
        public static var bytes: Units { .init(rawValue: 1) }
        public static var kb: Units { .init(rawValue: 2) }
        public static var mb: Units { .init(rawValue: 4) }
        public static var gb: Units { .init(rawValue: 8) }
        public static var tb: Units { .init(rawValue: 16) }
        public static var pb: Units { .init(rawValue: 32) }
        public static var eb: Units { .init(rawValue: 64) }
        public static var zb: Units { .init(rawValue: 128) }
        public static var ybOrHigher: Units { .init(rawValue: 0x0FF << 8) }
        public static var all: Units { .init(rawValue: 0) }
        public static var `default`: Units { .all }
    }
    public var style: Style, allowedUnits: Units, spellsOutZero: Bool, includesActualByteCount: Bool, locale: Locale
    public init(style: Style = .file, allowedUnits: Units = .all, spellsOutZero: Bool = true, includesActualByteCount: Bool = false, locale: Locale = .autoupdatingCurrent) {
        self.style = style; self.allowedUnits = allowedUnits; self.spellsOutZero = spellsOutZero; self.includesActualByteCount = includesActualByteCount; self.locale = locale
    }
    public func format(_ value: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = ByteCountFormatter.CountStyle(rawValue: style.rawValue) ?? .file; f.allowsNonnumericFormatting = spellsOutZero; f.includesActualByteCount = includesActualByteCount
        if allowedUnits != .all { f.allowedUnits = ByteCountFormatter.Units(rawValue: allowedUnits.rawValue) }
        return f.string(fromByteCount: value)
    }
    public func locale(_ locale: Locale) -> ByteCountFormatStyle { var s = self; s.locale = locale; return s }
}
extension FormatStyle where Self == ByteCountFormatStyle {
    public static func byteCount(style: ByteCountFormatStyle.Style, allowedUnits: ByteCountFormatStyle.Units = .all, spellsOutZero: Bool = true, includesActualByteCount: Bool = false) -> Self {
        ByteCountFormatStyle(style: style, allowedUnits: allowedUnits, spellsOutZero: spellsOutZero, includesActualByteCount: includesActualByteCount)
    }
}

// MARK: - durations

extension Duration {
    var _seconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
    public func formatted<S>(_ v: S) -> S.FormatOutput where S: FormatStyle, S.FormatInput == Duration { v.format(self) }
    public func formatted() -> String { TimeFormatStyle(pattern: .hourMinuteSecond).format(self) }
    public struct TimeFormatStyle: FormatStyle, Sendable {
        public struct Pattern: Codable, Hashable, Sendable {
            let kind: Int, pad: Int, fraction: Int   // 0 h:mm, 1 h:mm:ss, 2 m:ss
            public static var hourMinute: Pattern { .init(kind: 0, pad: 1, fraction: 0) }
            public static var hourMinuteSecond: Pattern { .init(kind: 1, pad: 1, fraction: 0) }
            public static var minuteSecond: Pattern { .init(kind: 2, pad: 1, fraction: 0) }
            public static func hourMinute(padHourToLength: Int, roundSeconds: FloatingPointRoundingRule = .toNearestOrEven) -> Pattern { .init(kind: 0, pad: padHourToLength, fraction: 0) }
            public static func hourMinuteSecond(padHourToLength: Int, fractionalSecondsLength: Int = 0, roundFractionalSeconds: FloatingPointRoundingRule = .toNearestOrEven) -> Pattern { .init(kind: 1, pad: padHourToLength, fraction: fractionalSecondsLength) }
            public static func minuteSecond(padMinuteToLength: Int, fractionalSecondsLength: Int = 0, roundFractionalSeconds: FloatingPointRoundingRule = .toNearestOrEven) -> Pattern { .init(kind: 2, pad: padMinuteToLength, fraction: fractionalSecondsLength) }
        }
        public var locale: Locale, pattern: Pattern
        public init(pattern: Pattern, locale: Locale = .autoupdatingCurrent) { self.pattern = pattern; self.locale = locale }
        public func format(_ value: Duration) -> String {
            let u = pow(10, Double(pattern.fraction)), all = value._seconds, t = (abs(all) * u).rounded(.toNearestOrEven) / u, w = Int(t)
            func p(_ v: Int, _ n: Int) -> String { let s = String(v); return String(repeating: "0", count: max(0, n - s.count)) + s }
            let f = pattern.fraction > 0 ? (locale.decimalSeparator ?? ".") + p(Int(((t - Double(w)) * u).rounded()), pattern.fraction) : "", sign = all < 0 && t > 0 ? "-" : ""
            switch pattern.kind {
            case 0: let m = Int((t / 60).rounded(.toNearestOrEven)); return sign + p(m / 60, pattern.pad) + ":" + p(m % 60, 2)
            case 1: return sign + p(w / 3600, pattern.pad) + ":" + p(w / 60 % 60, 2) + ":" + p(w % 60, 2) + f
            default: return sign + p(w / 60, pattern.pad) + ":" + p(w % 60, 2) + f
            }
        }
        public func locale(_ locale: Locale) -> TimeFormatStyle { var s = self; s.locale = locale; return s }
    }
    public struct UnitsFormatStyle: FormatStyle, Sendable {
        public struct Unit: Codable, Hashable, Sendable {
            let size: Double, name: String   // ICU's
            public static var weeks: Unit { .init(size: 604800, name: "week") }
            public static var days: Unit { .init(size: 86400, name: "day") }
            public static var hours: Unit { .init(size: 3600, name: "hour") }
            public static var minutes: Unit { .init(size: 60, name: "minute") }
            public static var seconds: Unit { .init(size: 1, name: "second") }
            public static var milliseconds: Unit { .init(size: 1e-3, name: "millisecond") }
            public static var microseconds: Unit { .init(size: 1e-6, name: "microsecond") }
            public static var nanoseconds: Unit { .init(size: 1e-9, name: "nanosecond") }
        }
        public struct UnitWidth: Codable, Hashable, Sendable {
            let kind: Int
            public static var wide: UnitWidth { .init(kind: 0) }
            public static var abbreviated: UnitWidth { .init(kind: 1) }
            public static var condensedAbbreviated: UnitWidth { .init(kind: 1) }
            public static var narrow: UnitWidth { .init(kind: 2) }
        }
        public struct ZeroValueUnitsDisplayStrategy: Codable, Hashable, Sendable {
            var length: Int
            public static var hide: ZeroValueUnitsDisplayStrategy { .init(length: 0) }
            public static func show(length: Int) -> ZeroValueUnitsDisplayStrategy { .init(length: length) }
        }
        public struct FractionalPartDisplayStrategy: Codable, Hashable, Sendable {
            var most: Int, least: Int, increment: Double?
            public static var hide: FractionalPartDisplayStrategy { .init(most: 0, least: 0, increment: nil) }
            public static func hide(rounded: FloatingPointRoundingRule = .toNearestOrEven) -> FractionalPartDisplayStrategy { .hide }
            public static func show(length: Int, rounded: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> FractionalPartDisplayStrategy { .init(most: length, least: length, increment: increment) }
        }
        public var locale: Locale, allowedUnits: Set<Unit>, unitWidth: UnitWidth, maximumUnitCount: Int?, zeroValueUnitsDisplay: ZeroValueUnitsDisplayStrategy, fractionalPartDisplay: FractionalPartDisplayStrategy
        public init(allowedUnits: Set<Unit>, width: UnitWidth, maximumUnitCount: Int? = nil, zeroValueUnits: ZeroValueUnitsDisplayStrategy = .hide, valueLength: Int? = nil, fractionalPart: FractionalPartDisplayStrategy = .hide) {
            locale = .autoupdatingCurrent; self.allowedUnits = allowedUnits; unitWidth = width; self.maximumUnitCount = maximumUnitCount; zeroValueUnitsDisplay = zeroValueUnits; fractionalPartDisplay = fractionalPart
        }
        public func format(_ value: Duration) -> String {
            let units = allowedUnits.sorted { $0.size > $1.size }; guard !units.isEmpty else { return "" }
            var used = units; let total = abs(value._seconds)
            if zeroValueUnitsDisplay.length == 0 { used = Array(units.drop { total < $0.size }); if used.isEmpty { used = [units.last!] } }
            if let m = maximumUnitCount { used = Array(used.prefix(max(1, m))) }
            let last = used.last!, u = last.size / pow(10, Double(fractionalPartDisplay.most)); var left = (total / u).rounded(.toNearestOrEven) * u, out: [String] = []
            for x in used {
                let v = x == last ? left / x.size : (left / x.size + 1e-9).rounded(.down); left -= v * x.size
                if v < 1e-9, zeroValueUnitsDisplay.length == 0, !(x == last && out.isEmpty) { continue }
                var n = _MWNumber(); n.precision = .fractionLength(x == last ? fractionalPartDisplay.least...max(fractionalPartDisplay.least, fractionalPartDisplay.most) : 0...0)
                out.append(n.text(v, locale, unit: "measure-unit/duration-\(x.name) unit-width-" + ["full-name", "short", "narrow"][unitWidth.kind]))
            }
            return (value < .zero && total > 0 ? "-" : "") + _scion_list(out, 2, Int32(unitWidth.kind), locale)
        }
        public func locale(_ locale: Locale) -> UnitsFormatStyle { var s = self; s.locale = locale; return s }
    }
}
extension FormatStyle where Self == Duration.TimeFormatStyle { public static func time(pattern: Duration.TimeFormatStyle.Pattern) -> Self { .init(pattern: pattern) } }
extension FormatStyle where Self == Duration.UnitsFormatStyle {
    public static func units(allowed units: Set<Duration.UnitsFormatStyle.Unit> = [.hours, .minutes, .seconds], width: Duration.UnitsFormatStyle.UnitWidth = .abbreviated, maximumUnitCount: Int? = nil,
                             zeroValueUnits: Duration.UnitsFormatStyle.ZeroValueUnitsDisplayStrategy = .hide, valueLength: Int? = nil, fractionalPart: Duration.UnitsFormatStyle.FractionalPartDisplayStrategy = .hide) -> Self {
        .init(allowedUnits: units, width: width, maximumUnitCount: maximumUnitCount, zeroValueUnits: zeroValueUnits, valueLength: valueLength, fractionalPart: fractionalPart)
    }
}

// MARK: - lists, relative dates, URLs

public struct StringStyle: FormatStyle, Sendable { public func format(_ value: String) -> String { value } }
public struct ListFormatStyle<Style, Base>: FormatStyle where Style: FormatStyle, Base: Sequence, Style.FormatInput == Base.Element, Style.FormatOutput == String {
    public enum Width: Int, Codable, Sendable { case standard, short, narrow }
    public enum ListType: Int, Codable, Sendable { case and, or }
    var memberStyle: Style
    public var width: Width, listType: ListType, locale: Locale
    public init(memberStyle: Style) { self.memberStyle = memberStyle; width = .standard; listType = .and; locale = .autoupdatingCurrent }
    public func format(_ value: Base) -> String {
        _scion_list(value.map(memberStyle.format), Int32(listType.rawValue), Int32(width.rawValue), locale)
    }
    public func locale(_ locale: Locale) -> ListFormatStyle<Style, Base> { var s = self; s.locale = locale; return s }
}
extension FormatStyle {
    public static func list<MemberStyle, Base>(memberStyle: MemberStyle, type: ListFormatStyle<MemberStyle, Base>.ListType, width: ListFormatStyle<MemberStyle, Base>.Width = .standard) -> Self where Self == ListFormatStyle<MemberStyle, Base>, MemberStyle: FormatStyle, Base: Sequence, MemberStyle.FormatInput == Base.Element, MemberStyle.FormatOutput == String { var s = ListFormatStyle<MemberStyle, Base>(memberStyle: memberStyle); s.listType = type; s.width = width; return s }
    public static func list<Base>(type: ListFormatStyle<StringStyle, Base>.ListType, width: ListFormatStyle<StringStyle, Base>.Width = .standard) -> Self where Self == ListFormatStyle<StringStyle, Base>, Base: Sequence, Base.Element == String { .list(memberStyle: StringStyle(), type: type, width: width) }
}
extension Sequence {
    public func formatted<S>(_ style: S) -> S.FormatOutput where Self == S.FormatInput, S: FormatStyle { style.format(self) }
}
extension Sequence where Element == String { public func formatted() -> String { ListFormatStyle<StringStyle, Self>(memberStyle: StringStyle()).format(self) } }

extension Date {
    public struct RelativeFormatStyle: Foundation.FormatStyle, Sendable {
        public struct UnitsStyle: Codable, Hashable, Sendable { let kind: Int; public static var wide: UnitsStyle { .init(kind: 0) }; public static var spellOut: UnitsStyle { .init(kind: 1) }; public static var abbreviated: UnitsStyle { .init(kind: 2) }; public static var narrow: UnitsStyle { .init(kind: 3) } }
        public struct Presentation: Codable, Hashable, Sendable { let named: Bool; public static var numeric: Presentation { .init(named: false) }; public static var named: Presentation { .init(named: true) } }
        public var presentation: Presentation, unitsStyle: UnitsStyle, capitalizationContext: FormatStyleCapitalizationContext, locale: Locale, calendar: Calendar
        public init(presentation: Presentation = .numeric, unitsStyle: UnitsStyle = .wide, locale: Locale = .autoupdatingCurrent, calendar: Calendar = .autoupdatingCurrent, capitalizationContext: FormatStyleCapitalizationContext = .unknown) {
            self.presentation = presentation; self.unitsStyle = unitsStyle; self.locale = locale; self.calendar = calendar; self.capitalizationContext = capitalizationContext
        }
        public func format(_ destDate: Date) -> String {
            let f = RelativeDateTimeFormatter(); f.dateTimeStyle = presentation.named ? .named : .numeric; f.unitsStyle = RelativeDateTimeFormatter.UnitsStyle(rawValue: unitsStyle.kind) ?? .full; f.locale = locale
            return capitalizationContext.fix(f.localizedString(for: destDate, relativeTo: Date()))
        }
        public func locale(_ locale: Locale) -> Date.RelativeFormatStyle { var s = self; s.locale = locale; return s }
    }
    public struct ComponentsFormatStyle: Foundation.FormatStyle, Sendable {
        public struct Field: Codable, Hashable, Sendable {
            let k: Int
            public static var year: Field { .init(k: 0) }; public static var month: Field { .init(k: 1) }; public static var week: Field { .init(k: 2) }; public static var day: Field { .init(k: 3) }
            public static var hour: Field { .init(k: 4) }; public static var minute: Field { .init(k: 5) }; public static var second: Field { .init(k: 6) }
        }
        public struct Style: Codable, Hashable, Sendable {
            let k: Int
            public static var wide: Style { .init(k: 0) }; public static var spellOut: Style { .init(k: 0) }; public static var abbreviated: Style { .init(k: 1) }; public static var condensedAbbreviated: Style { .init(k: 1) }; public static var narrow: Style { .init(k: 2) }
            public static var timeDuration: Style { .init(k: 3) }
        }
        public var calendar: Calendar, locale: Locale, style: Style, fields: Set<Field>?
        public init(style: Style, locale: Locale = .autoupdatingCurrent, calendar: Calendar = .autoupdatingCurrent, fields: Set<Field>? = nil) { self.style = style; self.locale = locale; self.calendar = calendar; self.fields = fields }
        public func format(_ value: Range<Date>) -> String {
            let all: [Calendar.Component] = [.year, .month, .weekOfMonth, .day, .hour, .minute, .second], names = ["year", "month", "week", "day", "hour", "minute", "second"]
            let want = (fields.map { $0.map(\.k) } ?? [0, 1, 3, 4, 5, 6]).sorted(), c = calendar.dateComponents(Set(want.map { all[$0] }), from: value.lowerBound, to: value.upperBound)
            let v = want.map { ($0, c.value(for: all[$0]) ?? 0) }
            if style.k == 3 { let t = v.filter { $0.0 >= 4 }.drop { $0.1 == 0 && $0.0 < 5 }; return t.enumerated().map { $0.offset == 0 ? String($0.element.1) : String(format: "%02d", $0.element.1) }.joined(separator: ":") }
            let some = v.filter { $0.1 != 0 }, show = some.isEmpty ? Array(v.suffix(1)) : some
            return _scion_list(show.map { _scion_number("\($0.1)", "measure-unit/duration-\(names[$0.0]) unit-width-" + ["full-name", "short", "narrow"][style.k], locale) }, 2, Int32(style.k), locale)
        }
        public func locale(_ locale: Locale) -> Date.ComponentsFormatStyle { var s = self; s.locale = locale; return s }
    }
}
extension FormatStyle where Self == Date.RelativeFormatStyle { public static func relative(presentation: Date.RelativeFormatStyle.Presentation, unitsStyle: Date.RelativeFormatStyle.UnitsStyle = .wide) -> Self { .init(presentation: presentation, unitsStyle: unitsStyle) } }
extension FormatStyle where Self == Date.ComponentsFormatStyle {
    public static var timeDuration: Self { .init(style: .timeDuration) }
    public static func components(style: Date.ComponentsFormatStyle.Style, fields: Set<Date.ComponentsFormatStyle.Field>? = nil) -> Self { .init(style: style, fields: fields) }
}
extension Range where Bound == Date { public func formatted<S>(_ style: S) -> S.FormatOutput where S: FormatStyle, S.FormatInput == Range<Date> { style.format(self) } }

extension URL {
    public struct FormatStyle: Foundation.FormatStyle, Sendable {
        public struct ComponentDisplayOption: Codable, Hashable, Sendable {
            let kind: Int
            public static var always: ComponentDisplayOption { .init(kind: 0) }
            public static var never: ComponentDisplayOption { .init(kind: 1) }
            public static var omitIfHTTPFamily: ComponentDisplayOption { .init(kind: 2) }
        }
        var s: ComponentDisplayOption, u: ComponentDisplayOption, w: ComponentDisplayOption, h: ComponentDisplayOption, p: ComponentDisplayOption, a: ComponentDisplayOption, q: ComponentDisplayOption, f: ComponentDisplayOption
        public init(scheme: ComponentDisplayOption = .always, user: ComponentDisplayOption = .never, password: ComponentDisplayOption = .never, host: ComponentDisplayOption = .always, port: ComponentDisplayOption = .omitIfHTTPFamily, path: ComponentDisplayOption = .always, query: ComponentDisplayOption = .never, fragment: ComponentDisplayOption = .never) {
            s = scheme; u = user; w = password; h = host; p = port; a = path; q = query; f = fragment
        }
        public func scheme(_ strategy: ComponentDisplayOption = .always) -> FormatStyle { var x = self; x.s = strategy; return x }
        public func user(_ strategy: ComponentDisplayOption = .always) -> FormatStyle { var x = self; x.u = strategy; return x }
        public func host(_ strategy: ComponentDisplayOption = .always) -> FormatStyle { var x = self; x.h = strategy; return x }
        public func port(_ strategy: ComponentDisplayOption = .always) -> FormatStyle { var x = self; x.p = strategy; return x }
        public func path(_ strategy: ComponentDisplayOption = .always) -> FormatStyle { var x = self; x.a = strategy; return x }
        public func query(_ strategy: ComponentDisplayOption = .always) -> FormatStyle { var x = self; x.q = strategy; return x }
        public func fragment(_ strategy: ComponentDisplayOption = .always) -> FormatStyle { var x = self; x.f = strategy; return x }
        public func format(_ value: URL) -> String {
            guard let c = URLComponents(url: value, resolvingAgainstBaseURL: true) else { return value.absoluteString }
            let web = c.scheme == "http" || c.scheme == "https"; func on(_ o: ComponentDisplayOption) -> Bool { o.kind == 0 || (o.kind == 2 && !web) }
            var t = ""; if on(s), let x = c.scheme { t += x + (c.host != nil || value.isFileURL ? "://" : ":") }
            if on(u), let x = c.user { t += x + (on(w) ? c.password.map { ":" + $0 } ?? "" : "") + "@" }; if on(h), let x = c.host { t += x }
            if on(p), let x = c.port { t += ":\(x)" }; if on(a) { t += c.path }; if on(q), let x = c.query { t += "?" + x }; if on(f), let x = c.fragment { t += "#" + x }
            return t
        }
    }
    public func formatted() -> String { FormatStyle().format(self) }
    public func formatted<F>(_ style: F) -> F.FormatOutput where F: Foundation.FormatStyle, F.FormatInput == URL { style.format(self) }
}
extension FormatStyle where Self == URL.FormatStyle { public static var url: URL.FormatStyle { .init() } }

// MARK: - the parts of an attributed string

public struct InlinePresentationIntent: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var emphasized: InlinePresentationIntent { .init(rawValue: 1) }
    public static var stronglyEmphasized: InlinePresentationIntent { .init(rawValue: 2) }
    public static var code: InlinePresentationIntent { .init(rawValue: 4) }
    public static var strikethrough: InlinePresentationIntent { .init(rawValue: 32) }
    public static var softBreak: InlinePresentationIntent { .init(rawValue: 64) }
    public static var lineBreak: InlinePresentationIntent { .init(rawValue: 128) }
}
extension AttributeScopes {
    public struct FoundationAttributes: AttributeScope {
        public let link: LinkAttribute, inlinePresentationIntent: InlinePresentationIntentAttribute, languageIdentifier: LanguageIdentifierAttribute
        @frozen public enum LinkAttribute: AttributedStringKey { public typealias Value = URL; public static let name = "NSLink" }
        @frozen public enum InlinePresentationIntentAttribute: AttributedStringKey { public typealias Value = InlinePresentationIntent; public static let name = "NSInlinePresentationIntent" }
        @frozen public enum LanguageIdentifierAttribute: AttributedStringKey { public typealias Value = String; public static let name = "NSLanguage" }
    }
    public var foundation: FoundationAttributes.Type { FoundationAttributes.self }
}
extension AttributedString {
    /// the characters, whose places are the string's own
    public struct CharacterView: BidirectionalCollection, Sendable {
        let text: String, range: NSRange   // UTF-16
        public typealias Element = Character
        public typealias Index = AttributedString.Index
        func at(_ i: Index) -> String.Index { String.Index(utf16Offset: i.utf16, in: text) }
        public var startIndex: AttributedString.Index { .init(utf16: range.location) }
        public var endIndex: AttributedString.Index { .init(utf16: range.location + range.length) }
        public func index(after i: AttributedString.Index) -> AttributedString.Index { .init(utf16: Swift.min(text.index(after: at(i)).utf16Offset(in: text), endIndex.utf16)) }
        public func index(before i: AttributedString.Index) -> AttributedString.Index { .init(utf16: Swift.max(text.index(before: at(i)).utf16Offset(in: text), range.location)) }
        public subscript(i: AttributedString.Index) -> Character { text[at(i)] }
        public func _index(_ i: AttributedString.Index, offsetBy n: Int) -> AttributedString.Index { index(i, offsetBy: n) }
        public func _distance(from a: AttributedString.Index, to b: AttributedString.Index) -> Int { distance(from: a, to: b) }
    }
    public var characters: CharacterView { CharacterView(text: ns.string, range: NSRange(location: 0, length: ns.length)) }
    public struct Runs: BidirectionalCollection, Sendable {
        public struct Run: @unchecked Sendable {
            public let range: Range<AttributedString.Index>, attributes: AttributeContainer
            public subscript<K: AttributedStringKey>(_: K.Type) -> K.Value? { attributes[K.self] }
        }
        let all: [Run]
        public struct Index: Comparable, Sendable { let i: Int; public static func < (a: Index, b: Index) -> Bool { a.i < b.i } }
        public var startIndex: Index { .init(i: 0) }
        public var endIndex: Index { .init(i: all.count) }
        public func index(after x: Index) -> Index { .init(i: x.i + 1) }
        public func index(before x: Index) -> Index { .init(i: x.i - 1) }
        public subscript(x: Index) -> Run { all[x.i] }
    }
    public var runs: Runs { _runs(NSRange(location: 0, length: ns.length)) }
    func _runs(_ r: NSRange) -> Runs {
        var v: [Runs.Run] = [], at = r.location
        while at < r.location + r.length {
            var e = NSRange(); let d = ns.attributes(at: at, effectiveRange: &e), end = Swift.min(e.location + e.length, r.location + r.length)
            v.append(.init(range: Index(utf16: at)..<Index(utf16: end), attributes: AttributeContainer(d))); at = Swift.max(end, at + 1)
        }
        return Runs(all: v)
    }
    public mutating func append<S>(_ s: S) where S: AttributedStringProtocol { self = self + AttributedString(_part: s) }
    public mutating func insert<S>(_ s: S, at index: Index) where S: AttributedStringProtocol { let m = NSMutableAttributedString(attributedString: ns); m.insert(AttributedString(_part: s).ns, at: index.utf16); self = AttributedString(m) }
    public mutating func removeSubrange<R>(_ range: R) where R: RangeExpression, R.Bound == Index { self[range] = AttributedSubstring(base: AttributedString(), range: NSRange()) }
    init<S: AttributedStringProtocol>(_part s: S) { self.init(s._whole.attributedSubstring(from: NSRange(location: s.startIndex.utf16, length: s.endIndex.utf16 - s.startIndex.utf16))) }
    public struct FormattingOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static var applyReplacementIndexAttribute: FormattingOptions { .init(rawValue: 1) }
    }
    public init(localized key: String.LocalizationValue, options: FormattingOptions = [], table: String? = nil, bundle: Bundle? = nil, locale: Locale? = nil, comment: StaticString? = nil) { self.init(localized: LocalizedStringResource(key, table: table, bundle: (bundle ?? .main).bundleURL)) }
    public init(localized resource: LocalizedStringResource) { let s = String(localized: resource); self = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s) }
}
extension LocalizedStringResource { init(_ v: String.LocalizationValue, table: String?, bundle: URL) { self.init(v, table: table, bundle: .atURL(bundle)) } }
extension AttributedSubstring {
    public var characters: AttributedString.CharacterView { .init(text: base.ns.string, range: range) }
    public var runs: AttributedString.Runs { base._runs(range) }
}
extension AttributedStringProtocol {
    public func settingAttributes(_ attributes: AttributeContainer) -> AttributedString { let s = AttributedString(_part: self); return AttributedString(s.ns.string, attributes: attributes) }
    public func mergingAttributes(_ attributes: AttributeContainer) -> AttributedString { var s = AttributedString(_part: self); s.mergeAttributes(attributes); return s }
}
extension String {
    public init(_ characters: Slice<AttributedString.CharacterView>) { self = String(decoding: Array(characters.base.text.utf16)[characters.startIndex.utf16..<characters.endIndex.utf16], as: UTF16.self) }
    public init(_characters characters: AttributedString.CharacterView) { self = String(Slice(base: characters, bounds: characters.startIndex..<characters.endIndex)) }
}
extension Range where Bound == AttributedString.Index {
    public init?<S>(_ range: NSRange, in string: S) where S: AttributedStringProtocol { let a = string.startIndex.utf16 + range.location; guard range.location != NSNotFound, a + range.length <= string.endIndex.utf16 else { return nil }; self = .init(utf16: a) ..< .init(utf16: a + range.length) }
    public init?<R, S>(_ range: R, in string: S) where R: RangeExpression, S: AttributedStringProtocol, R.Bound == String.Index { let t = string._whole.string, r = range.relative(to: t); self = .init(utf16: r.lowerBound.utf16Offset(in: t)) ..< .init(utf16: r.upperBound.utf16Offset(in: t)) }
}

// MARK: - Markdown

extension AttributedString {
    public struct MarkdownParsingOptions: Sendable {
        public enum InterpretedSyntax: Sendable { case full, inlineOnly, inlineOnlyPreservingWhitespace }
        public enum FailurePolicy: Sendable { case throwError, returnPartiallyParsedIfPossible }
        public var allowsExtendedAttributes: Bool, interpretedSyntax: InterpretedSyntax, failurePolicy: FailurePolicy, languageCode: String?, appliesSourcePositionAttributes = false
        public init(allowsExtendedAttributes: Bool = false, interpretedSyntax: InterpretedSyntax = .full, failurePolicy: FailurePolicy = .throwError, languageCode: String? = nil) {
            self.allowsExtendedAttributes = allowsExtendedAttributes; self.interpretedSyntax = interpretedSyntax; self.failurePolicy = failurePolicy; self.languageCode = languageCode
        }
        public init(allowsExtendedAttributes: Bool = false, interpretedSyntax: InterpretedSyntax = .full, failurePolicy: FailurePolicy = .throwError, languageCode: String? = nil, appliesSourcePositionAttributes: Bool) {
            self.init(allowsExtendedAttributes: allowsExtendedAttributes, interpretedSyntax: interpretedSyntax, failurePolicy: failurePolicy, languageCode: languageCode)
            self.appliesSourcePositionAttributes = appliesSourcePositionAttributes
        }
    }
    public init(markdown: String, options: MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws {
        var text = markdown
        if options.interpretedSyntax == .full {   // ponytail: blocks lose their marks and are not told apart (no presentationIntent); as on a Mac, they run together
            text = text.components(separatedBy: "\n").map { l in var t = Substring(l); while t.first == " " { t.removeFirst() }; if t.first == "#" { t = t.drop { $0 == "#" }.drop { $0 == " " } } else if t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("> ") { t = t.dropFirst(2) }; return String(t) }.filter { !$0.isEmpty }.joined(separator: " ")
        } else if options.interpretedSyntax == .inlineOnly { text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        var p = _MWInline(c: Array(text), base: baseURL); p.run(0, p.c.count, [], nil); self.init(p.out)
    }
    public init(markdown: Data, options: MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws { try self.init(markdown: String(decoding: markdown, as: UTF8.self), options: options, baseURL: baseURL) }
}
/// emphasis, code, links and escapes within a paragraph
struct _MWInline {
    let c: [Character], base: URL?; var out = NSMutableAttributedString()
    init(c: [Character], base: URL?) { self.c = c; self.base = base }
    mutating func put(_ s: String, _ i: InlinePresentationIntent, _ link: URL?) {
        guard !s.isEmpty else { return }; var a: [NSAttributedString.Key: Any] = [:]
        if !i.isEmpty { a[.init(rawValue: "NSInlinePresentationIntent")] = NSNumber(value: i.rawValue) }; if let link { a[.init(rawValue: "NSLink")] = link as NSURL }
        out.append(NSAttributedString(string: s, attributes: a))
    }
    /// where `mark` closes, from `from`
    func close(_ mark: [Character], _ from: Int, _ end: Int) -> Int? {
        var k = from; while k + mark.count <= end {
            if c[k] == "\\" { k += 2; continue }
            if Array(c[k..<k + mark.count]) == mark, k > from, !c[k - 1].isWhitespace, !(mark.count == 1 && mark[0] != "`" && k + 1 < end && c[k + 1] == mark[0]) { return k }
            k += mark.count == 1 && c[k] == mark[0] && k + 1 < end && c[k + 1] == mark[0] ? 2 : 1
        }
        return nil
    }
    mutating func run(_ from: Int, _ end: Int, _ intent: InlinePresentationIntent, _ link: URL?) {
        var k = from, plain = ""; func word(_ i: Int) -> Bool { i >= 0 && i < c.count && (c[i].isLetter || c[i].isNumber) }
        while k < end {
            let ch = c[k]
            if ch == "\\", k + 1 < end, c[k + 1].isPunctuation || c[k + 1].isSymbol { plain.append(c[k + 1]); k += 2; continue }
            if ch == "`", let e = (k + 1..<end).first(where: { c[$0] == "`" }) { put(plain, intent, link); plain = ""; put(String(c[(k + 1)..<e]), intent.union(.code), link); k = e + 1; continue }
            if ch == "*" || ch == "_" || ch == "~", !(ch == "_" && word(k - 1)) {
                let two = k + 1 < end && c[k + 1] == ch, n = two ? 2 : 1
                if k + n < end, !c[k + n].isWhitespace, ch != "~" || two, let e = close(Array(repeating: ch, count: n), k + n, end), !(ch == "_" && word(e + n)) {
                    put(plain, intent, link); plain = ""; run(k + n, e, intent.union(ch == "~" ? .strikethrough : two ? .stronglyEmphasized : .emphasized), link); k = e + n; continue
                }
            }
            if ch == "[", let e = close(["]"], k + 1, end) ?? (k + 1..<end).first(where: { c[$0] == "]" }), e + 1 < end, c[e + 1] == "(", let z = (e + 2..<end).first(where: { c[$0] == ")" }) {
                let u = String(c[(e + 2)..<z]).split(separator: " ").first.map(String.init) ?? ""; put(plain, intent, link); plain = ""; run(k + 1, e, intent, base.flatMap { URL(string: u, relativeTo: $0) } ?? URL(string: u)); k = z + 1; continue
            }
            if ch == "<", let e = (k + 1..<end).first(where: { c[$0] == ">" }), case let u = String(c[(k + 1)..<e]), u.hasPrefix("http"), let l = URL(string: u) { put(plain, intent, link); plain = ""; put(u, intent, l); k = e + 1; continue }
            plain.append(ch); k += 1
        }
        put(plain, intent, link)
    }
}
extension NSAttributedString {
    public convenience init(markdown: String, options: AttributedString.MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws { self.init(try AttributedString(markdown: markdown, options: options, baseURL: baseURL)) }
    public convenience init(markdown: Data, options: AttributedString.MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws { self.init(try AttributedString(markdown: markdown, options: options, baseURL: baseURL)) }
}

// MARK: - the rest

extension String { public func data(using encoding: String.Encoding, allowLossyConversion: Bool = false) -> Data? { _bridgeToObjectiveC().data(using: encoding.rawValue, allowLossyConversion: allowLossyConversion) } }
extension Date {
    public static func <= (lhs: Date, rhs: Date) -> Bool { !(rhs < lhs) }
    public static func >= (lhs: Date, rhs: Date) -> Bool { !(lhs < rhs) }
}
extension JSONEncoder: TopLevelEncoder {}
extension JSONDecoder: TopLevelDecoder {}
extension PropertyListEncoder: TopLevelEncoder {}
extension PropertyListDecoder: TopLevelDecoder {}
extension UndoManager { public func _setActionNameLocalizedStringResource(_ r: LocalizedStringResource?) { setActionName(r.map { String(localized: $0) } ?? "") } }

/// what a type needs from outside to be coded
public protocol EncodableWithConfiguration { associatedtype EncodingConfiguration; func encode(to encoder: any Encoder, configuration: Self.EncodingConfiguration) throws }
public protocol EncodingConfigurationProviding { associatedtype EncodingConfiguration; static var encodingConfiguration: Self.EncodingConfiguration { get } }
public protocol DecodableWithConfiguration { associatedtype DecodingConfiguration; init(from decoder: any Decoder, configuration: Self.DecodingConfiguration) throws }
public protocol DecodingConfigurationProviding { associatedtype DecodingConfiguration; static var decodingConfiguration: Self.DecodingConfiguration { get } }
public typealias CodableWithConfiguration = DecodableWithConfiguration & EncodableWithConfiguration
