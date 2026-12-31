// FoundationNewer.swift: Foundation's Swift API of macOS 13 to 26 that apps call, with Apple's names: string comparators, attributes by
// key path, byte counts with attributes, folders by name, decimal currencies.

// MARK: - sorting

extension String {
    public struct Comparator: SortComparator, Sendable, Codable {
        public typealias Compared = String
        public let options: String.CompareOptions, locale: Locale?
        public var order: SortOrder
        public init(options: String.CompareOptions, locale: Locale? = nil, order: SortOrder = .forward) { self.options = options; self.locale = locale; self.order = order }
        public init(_ base: StandardComparator) { self.init(options: base.options, locale: base.localized ? .current : nil, order: base.order) }
        public init(_ base: StandardComparator, order: SortOrder) { self.init(options: base.options, locale: base.localized ? .current : nil, order: order) }
        public func compare(_ lhs: String, _ rhs: String) -> ComparisonResult { lhs.compare(rhs, options: options, locale: locale)._withOrder(order) }
        public func hash(into h: inout Hasher) { h.combine(options.rawValue); h.combine(locale); h.combine(order) }
        public static func == (a: Comparator, b: Comparator) -> Bool { a.options == b.options && a.locale == b.locale && a.order == b.order }
        enum CodingKeys: String, CodingKey { case options, locale, order }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            self.init(options: .init(rawValue: try c.decode(UInt.self, forKey: .options)), locale: try c.decodeIfPresent(Locale.self, forKey: .locale), order: try c.decode(SortOrder.self, forKey: .order))
        }
        public func encode(to e: Encoder) throws { var c = e.container(keyedBy: CodingKeys.self); try c.encode(options.rawValue, forKey: .options); try c.encodeIfPresent(locale, forKey: .locale); try c.encode(order, forKey: .order) }
    }
}
extension SortComparator where Self == String.Comparator {
    public static var localizedStandard: String.Comparator { .init(options: [.caseInsensitive, .numeric, .widthInsensitive, .forcedOrdering], locale: .current) }
    public static var localized: String.Comparator { .init(options: [], locale: .current) }
}
extension Sequence {
    /// the first of these comparators that tells the two apart
    public func compare<Comparator: SortComparator>(_ lhs: Comparator.Compared, _ rhs: Comparator.Compared) -> ComparisonResult where Element == Comparator {
        for c in self { let o = c.compare(lhs, rhs); if o != .orderedSame { return o } }
        return .orderedSame
    }
}
extension MutableCollection where Self: RandomAccessCollection {
    public mutating func sort<S: Sequence, Comparator: SortComparator>(using comparators: S) where S.Element == Comparator, Element == Comparator.Compared {
        let all = Array(comparators); sort { all.compare($0, $1) == .orderedAscending }
    }
}

// MARK: - attributes by key path: container.foregroundColor(.red), string.link = url

@frozen @dynamicMemberLookup public enum AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(_: T.Type) -> T { get { fatalError("only a name for a key path") } }
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.FoundationAttributes, T>) -> T { self[T.self] }
}
extension AttributeContainer {
    public struct Builder<T: AttributedStringKey>: Sendable {
        nonisolated(unsafe) var container: AttributeContainer
        public func callAsFunction(_ value: T.Value) -> AttributeContainer { var c = container; c[T.self] = value; return c }
    }
    public subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, K>) -> Builder<K> { Builder(container: self) }
    public static subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, K>) -> Builder<K> { Builder(container: AttributeContainer()) }
    @_alwaysEmitIntoClient public subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, K>) -> K.Value? { get { self[K.self] } set { self[K.self] = newValue } }
}
extension AttributedString {
    @_alwaysEmitIntoClient public subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, K>) -> K.Value? { get { self[K.self] } set { self[K.self] = newValue } }
}
extension AttributedSubstring {
    @_alwaysEmitIntoClient public subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, K>) -> K.Value? { get { self[K.self] } set { self[K.self] = newValue } }
}
extension AttributedStringProtocol {
    /// where a run has all the attributes of the first container, those of the second in their place
    public func replacingAttributes(_ attributes: AttributeContainer, with others: AttributeContainer) -> AttributedString {
        var s = AttributedString(_part: self)
        for run in s.runs where attributes.values.allSatisfy({ run.attributes.values[$0.key] == $0.value }) {
            let r = NSRange(location: run.range.lowerBound.utf16, length: run.range.upperBound.utf16 - run.range.lowerBound.utf16)
            for k in attributes.values.keys { s._set(k.rawValue, nil, r) }
            for (k, v) in others.values { s._set(k.rawValue, v.base, r) }
        }
        return s
    }
}

// MARK: - byte counts, their number and their unit apart

extension AttributeScopes.FoundationAttributes {
    @frozen public enum ByteCountAttribute: AttributedStringKey {
        public enum Component: String, Codable, Hashable, Sendable { case value, spelledOutValue, unit, actualByteCount }
        public typealias Value = Component
        public static let name = "Foundation.ByteCountFormatStyleComponent"
    }
    public var byteCount: ByteCountAttribute { fatalError("only a name for a key path") }
}
extension ByteCountFormatStyle {
    public struct Attributed: FormatStyle, Sendable {
        var style: ByteCountFormatStyle
        public func format(_ value: Int64) -> AttributedString {
            let s = style.format(value), ns = s as NSString, all = NSRange(location: 0, length: ns.length); var a = AttributedString(s)
            typealias K = AttributeScopes.FoundationAttributes.ByteCountAttribute
            func set(_ c: K.Component, _ r: NSRange) { if r.length > 0 { a._set(K.name, c, r) } }
            let paren = ns.range(of: " ("), main = paren.location == NSNotFound ? all : NSRange(location: 0, length: paren.location)
            let space = ns.rangeOfCharacter(from: .whitespaces, options: .backwards, range: main)
            if space.location != NSNotFound {
                set(ns.substring(to: space.location).rangeOfCharacter(from: .decimalDigits) == nil ? .spelledOutValue : .value, NSRange(location: 0, length: space.location))
                set(.unit, NSRange(location: space.location + space.length, length: main.length - space.location - space.length))
            }
            if paren.location != NSNotFound { set(.actualByteCount, NSRange(location: paren.location + 2, length: all.length - paren.location - 3)) }
            return a
        }
        public func locale(_ locale: Locale) -> Attributed { Attributed(style: style.locale(locale)) }
    }
    public var attributed: Attributed { Attributed(style: self) }
}

// MARK: - numbers

extension FloatingPointFormatStyle.Percent: ParseableFormatStyle {
    public var parseStrategy: FloatingPointParseStrategy<FloatingPointFormatStyle<Value>.Percent> { .init(format: self) }
}
extension Decimal {
    public struct FormatStyle: Codable, Hashable, Sendable {
        public var locale: Locale
        var n = _MWNumber()
        public init(locale: Locale = .autoupdatingCurrent) { self.locale = locale }
        func with(_ f: (inout _MWNumber) -> Void) -> Self { var s = self; f(&s.n); return s }
        public func grouping(_ group: NumberFormatStyleConfiguration.Grouping) -> FormatStyle { with { $0.grouping = group } }
        public func precision(_ p: NumberFormatStyleConfiguration.Precision) -> FormatStyle { with { $0.precision = p } }
        public struct Currency: Codable, Hashable, Sendable {
            public var locale: Locale
            public let currencyCode: String
            var n = _MWNumber()
            public init(code: String, locale: Locale = .autoupdatingCurrent) { currencyCode = code; self.locale = locale }
            func with(_ f: (inout _MWNumber) -> Void) -> Self { var s = self; f(&s.n); return s }
            public func grouping(_ group: NumberFormatStyleConfiguration.Grouping) -> Currency { with { $0.grouping = group } }
            public func precision(_ p: NumberFormatStyleConfiguration.Precision) -> Currency { with { $0.precision = p } }
        }
    }
}
extension Decimal.FormatStyle: Foundation.FormatStyle {
    public func format(_ value: Decimal) -> String { n.text((value as NSDecimalNumber).doubleValue, locale, digits: value.description) }
    public func locale(_ locale: Locale) -> Decimal.FormatStyle { var s = self; s.locale = locale; return s }
}
extension Decimal.FormatStyle.Currency: Foundation.FormatStyle {
    public func format(_ value: Decimal) -> String { n.text((value as NSDecimalNumber).doubleValue, locale, unit: "currency/" + currencyCode.uppercased(), digits: value.description) }
    public func locale(_ locale: Locale) -> Decimal.FormatStyle.Currency { var s = self; s.locale = locale; return s }
}
extension Decimal {
    public func formatted() -> String { FormatStyle().format(self) }
    public func formatted<S: Foundation.FormatStyle>(_ format: S) -> S.FormatOutput where S.FormatInput == Decimal { format.format(self) }
}

// MARK: - folders, languages, archives

extension FileManager { public typealias SearchPathDirectory = NSSearchPathDirectory; public typealias SearchPathDomainMask = NSSearchPathDomainMask }
extension URL {
    public init(for directory: FileManager.SearchPathDirectory, in domain: FileManager.SearchPathDomainMask, appropriateFor url: URL? = nil, create shouldCreate: Bool = false) throws {
        self = try FileManager.default.url(for: directory, in: domain, appropriateFor: url, create: shouldCreate)
    }
    public static var applicationDirectory: URL { FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first ?? URL(fileURLWithPath: "/Applications", isDirectory: true) }
    public func appending<S: StringProtocol>(components: S..., directoryHint: DirectoryHint = .inferFromPath) -> URL {
        var u = self; for (i, c) in components.enumerated() { u = u.appending(path: c, directoryHint: i + 1 < components.count ? .isDirectory : directoryHint) }
        return u
    }
}
extension Locale.Language {
    /// with the script and the region that go without saying: "es" is "es-Latn-ES"
    public var maximalIdentifier: String { _scion_likely(identifier) }
}
extension NSCoder {
    public func decodeArrayOfObjects<T: NSObject & NSSecureCoding>(ofClass cls: T.Type, forKey key: String) -> [T]? {
        (decodeObject(of: [NSArray.self, cls], forKey: key) as? [Any])?.compactMap { $0 as? T }
    }
}

// MARK: - enumerated() of a collection is a collection (Swift 6.2, SE-0459; the standard library here is that of 6.1)
// (src/build_swift_overlays.sh gives the conformances the names they have there)

extension EnumeratedSequence: @retroactive Collection where Base: Collection {
    public struct Index { let base: Base.Index, offset: Int }
    fileprivate var all: Base { unsafeBitCast(self, to: Base.self) }   // (it is a frozen struct with nothing else in it)
    public var startIndex: Index { Index(base: all.startIndex, offset: 0) }
    public var endIndex: Index { Index(base: all.endIndex, offset: -1) }   // (its number is counted when it is asked for)
    public var count: Int { all.count }
    public var isEmpty: Bool { all.isEmpty }
    fileprivate func number(_ i: Index) -> Int { i.offset >= 0 ? i.offset : all.count }
    public subscript(position: Index) -> Element { (offset: number(position), element: all[position.base]) }
    public func index(after i: Index) -> Index { Index(base: all.index(after: i.base), offset: number(i) + 1) }
    public func index(_ i: Index, offsetBy distance: Int) -> Index { Index(base: all.index(i.base, offsetBy: distance), offset: number(i) + distance) }
    public func index(_ i: Index, offsetBy distance: Int, limitedBy limit: Index) -> Index? { all.index(i.base, offsetBy: distance, limitedBy: limit.base).map { Index(base: $0, offset: number(i) + distance) } }
    public func distance(from start: Index, to end: Index) -> Int { number(end) - number(start) }
}
extension EnumeratedSequence.Index: Comparable where Base: Collection {
    public static func == (a: Self, b: Self) -> Bool { a.base == b.base }
    public static func < (a: Self, b: Self) -> Bool { a.base < b.base }
}
extension EnumeratedSequence: @retroactive BidirectionalCollection where Base: BidirectionalCollection {
    public func index(before i: Index) -> Index { Index(base: all.index(before: i.base), offset: number(i) - 1) }
}
extension EnumeratedSequence: @retroactive RandomAccessCollection where Base: RandomAccessCollection {}
