// LocalizedStringResource and String(localized:) (Foundation, macOS 13) for scion's Foundation overlay: a key to look up in a
// bundle's tables, with the values that go into it. ponytail: the bundle's language, not an explicit locale's.
public struct LocalizedStringResource: Equatable, Hashable, Codable, ExpressibleByStringInterpolation, CustomLocalizedStringResourceConvertible, @unchecked Sendable {
    public enum BundleDescription: @unchecked Sendable {
        case main
        case forClass(AnyClass)
        case atURL(URL)
        var bundle: Bundle { switch self { case .main: return .main; case .forClass(let c): return Bundle(for: c) ?? .main; case .atURL(let u): return Bundle(url: u) ?? .main } }
    }
    public let key: String
    public let table: String?
    public var locale: Locale
    public var defaultValue: String.LocalizationValue
    var path: String
    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        key = keyAndValue.key; self.table = table; self.locale = locale; defaultValue = keyAndValue; path = bundle.bundle.bundlePath
    }
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.key = "\(key)"; self.table = table; self.locale = locale; self.defaultValue = defaultValue; path = bundle.bundle.bundlePath
    }
    public init(_ key: String, table: String? = nil, locale: Locale = .current, bundle: Bundle = .main) {
        self.key = key; self.table = table; self.locale = locale; defaultValue = .init(key); path = bundle.bundlePath
    }
    public init(stringLiteral value: String) { self.init(String.LocalizationValue(value)) }
    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) { self.init(String.LocalizationValue(stringInterpolation: stringInterpolation)) }
    public var localizedStringResource: LocalizedStringResource { self }
}
extension String {
    @_disfavoredOverload public init(localized resource: LocalizedStringResource) {
        self = resource.defaultValue.filled((Bundle(path: resource.path) ?? .main).localizedString(forKey: resource.key, value: resource.defaultValue.key, table: resource.table))
    }
}
public protocol CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { get }
}
