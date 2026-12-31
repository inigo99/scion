// AttributedString (Foundation, macOS 12) for scion's Foundation overlay: a value wrapper around an NSAttributedString, whose
// attributes go by the names of their keys. ponytail: no runs, characters or unicode views and no Markdown; add them when an app
// needs them.

public protocol AttributedStringKey { associatedtype Value: Hashable; static var name: String { get } }
public protocol AttributeScope {}
public enum AttributeScopes {}

/// an attribute's value as Swift's type for it: an option set is a number in an NSAttributedString
func _attribute<T>(_ v: Any) -> T? { v as? T ?? (v as? NSNumber).flatMap { InlinePresentationIntent(rawValue: $0.uintValue) as? T } }
func _nsAttribute(_ v: Any) -> Any { (v as? InlinePresentationIntent).map { NSNumber(value: $0.rawValue) } ?? v }

@dynamicMemberLookup public struct AttributeContainer: Equatable, Hashable {
    var values: [NSAttributedString.Key: AnyHashable] = [:]
    public init() {}
    public init(_ dictionary: [NSAttributedString.Key: Any]) { for (k, v) in dictionary { if let h = v as? AnyHashable { values[k] = h } } }
    public subscript<T: AttributedStringKey>(_: T.Type) -> T.Value? {
        get { (values[NSAttributedString.Key(rawValue: T.name)]?.base).flatMap { _attribute($0) } }
        set { values[NSAttributedString.Key(rawValue: T.name)] = newValue.map { AnyHashable($0) } }
    }
    public mutating func merge(_ other: AttributeContainer) { values.merge(other.values) { _, b in b } }
    var _ns: [NSAttributedString.Key: Any] { values.mapValues { _nsAttribute($0.base) } }
}

public protocol AttributedStringProtocol {
    var _whole: NSAttributedString { get }
    var startIndex: AttributedString.Index { get }
    var endIndex: AttributedString.Index { get }
}
extension AttributedStringProtocol {
    /// the first occurrence of a string
    public func range<T: StringProtocol>(of s: T, options: String.CompareOptions = [], locale: Locale? = nil) -> Range<AttributedString.Index>? {
        let r = _whole.string._bridgeToObjectiveC().range(of: String(s), options: NSString.CompareOptions(rawValue: options.rawValue), range: NSRange(location: startIndex.utf16, length: endIndex.utf16 - startIndex.utf16))
        return r.location == NSNotFound ? nil : .init(utf16: r.location) ..< .init(utf16: r.location + r.length)
    }
}

@dynamicMemberLookup public struct AttributedString: Equatable, Hashable, CustomStringConvertible, AttributedStringProtocol, ExpressibleByStringLiteral, @unchecked Sendable {
    public struct Index: Comparable, Hashable, Sendable {
        let utf16: Int
        init(utf16: Int) { self.utf16 = utf16 }
        public init?<S: AttributedStringProtocol>(_ sourcePosition: String.Index, within target: S) {
            let n = sourcePosition.utf16Offset(in: target._whole.string)
            guard n >= target.startIndex.utf16, n <= target.endIndex.utf16 else { return nil }
            utf16 = n
        }
        public static func < (a: Index, b: Index) -> Bool { a.utf16 < b.utf16 }
        public static func == (a: Index, b: Index) -> Bool { a.utf16 == b.utf16 }
    }
    var ns: NSAttributedString
    public init() { ns = NSAttributedString(string: "") }
    public init(_ string: String) { ns = NSAttributedString(string: string) }
    public init(_ string: String, attributes: AttributeContainer) { ns = NSAttributedString(string: string, attributes: attributes._ns) }
    public init(_ nsStr: NSAttributedString) { ns = nsStr.copy() as! NSAttributedString }
    public init(_ s: AttributedSubstring) { ns = s.base.ns.attributedSubstring(from: s.range) }
    public init(stringLiteral value: String) { self.init(value) }
    public var _whole: NSAttributedString { ns }
    public var startIndex: Index { Index(utf16: 0) }
    public var endIndex: Index { Index(utf16: ns.length) }
    public var description: String { ns.string }
    public static func == (a: AttributedString, b: AttributedString) -> Bool { a.ns.isEqual(b.ns) }
    public func hash(into h: inout Hasher) { h.combine(ns.string) }
    public static func + (a: AttributedString, b: AttributedString) -> AttributedString {
        let m = NSMutableAttributedString(attributedString: a.ns)
        m.append(b.ns)
        return AttributedString(m)
    }
    public static func += (a: inout AttributedString, b: AttributedString) { a = a + b }
    public mutating func append(_ s: AttributedString) { self += s }
    /// a part of the string, whose attributes can be set in place: s[range].foregroundColor = .red
    public subscript<R: RangeExpression>(bounds: R) -> AttributedSubstring where R.Bound == Index {
        get { AttributedSubstring(base: self, range: _range(bounds)) }
        _modify {
            var s = AttributedSubstring(base: self, range: _range(bounds))
            defer { ns = s.base.ns }
            yield &s
        }
        set { let m = NSMutableAttributedString(attributedString: ns); m.replaceCharacters(in: _range(bounds), with: AttributedString(newValue).ns); ns = m }
    }
    private func _range<R: RangeExpression>(_ r: R) -> NSRange where R.Bound == Index {
        func has(_ i: Int) -> Bool { r.contains(Index(utf16: i)) }
        if let r = r as? Range<Index> { return _clamp(r.lowerBound.utf16, r.upperBound.utf16) }
        if let r = r as? ClosedRange<Index> { return _clamp(r.lowerBound.utf16, r.upperBound.utf16 + 1) }
        if let r = r as? PartialRangeFrom<Index> { return _clamp(r.lowerBound.utf16, ns.length) }
        if let r = r as? PartialRangeUpTo<Index> { return _clamp(0, r.upperBound.utf16) }
        let inside = (0..<ns.length).filter(has)
        return _clamp(inside.first ?? 0, (inside.last ?? -1) + 1)
    }
    private func _clamp(_ a: Int, _ b: Int) -> NSRange { let l = min(max(a, 0), ns.length); return NSRange(location: l, length: max(min(b, ns.length) - l, 0)) }
    mutating func _set(_ k: String, _ v: Any?, _ r: NSRange) {
        let m = NSMutableAttributedString(attributedString: ns), key = NSAttributedString.Key(rawValue: k)
        if let v { m.addAttribute(key, value: _nsAttribute(v), range: r) } else { m.removeAttribute(key, range: r) }
        ns = m
    }
    func _get(_ k: String, _ r: NSRange) -> Any? { r.length > 0 ? ns.attribute(NSAttributedString.Key(rawValue: k), at: r.location, effectiveRange: nil) : nil }
    public subscript<K: AttributedStringKey>(_: K.Type) -> K.Value? {
        get { _get(K.name, NSRange(location: 0, length: ns.length)).flatMap { _attribute($0) } }
        set { _set(K.name, newValue, NSRange(location: 0, length: ns.length)) }
    }
    public mutating func mergeAttributes(_ a: AttributeContainer) { for (k, v) in a.values { _set(k.rawValue, v.base, NSRange(location: 0, length: ns.length)) } }
}
@dynamicMemberLookup public struct AttributedSubstring: AttributedStringProtocol, CustomStringConvertible {
    var base: AttributedString, range: NSRange
    public var _whole: NSAttributedString { base.ns }
    public var startIndex: AttributedString.Index { .init(utf16: range.location) }
    public var endIndex: AttributedString.Index { .init(utf16: range.location + range.length) }
    public var description: String { AttributedString(self).description }
    public subscript<K: AttributedStringKey>(_: K.Type) -> K.Value? {
        get { base._get(K.name, range).flatMap { _attribute($0) } }
        set { base._set(K.name, newValue, range) }
    }
}
extension NSAttributedString {
    public convenience init(_ attrStr: AttributedString) { self.init(attributedString: attrStr.ns) }
}
