// AppIntents.swift: App Intents as an app declares them (macOS 13), so that it loads: its actions, their parameters and the
// types they take and return. There is no Shortcuts, Siri or Spotlight here to run them, so nothing ever does.
// ponytail: only what apps have asked for (Maccy 2, BBEdit); options providers and files when one does.
import Foundation

// MARK: - what intents, entities and values are shown as

public protocol TypeDisplayRepresentable { static var typeDisplayRepresentation: TypeDisplayRepresentation { get } }
public protocol InstanceDisplayRepresentable: CustomLocalizedStringResourceConvertible { var displayRepresentation: DisplayRepresentation { get } }
extension InstanceDisplayRepresentable { public var localizedStringResource: LocalizedStringResource { displayRepresentation.title } }
public protocol DisplayRepresentable: TypeDisplayRepresentable, InstanceDisplayRepresentable {}

public struct TypeDisplayRepresentation: Sendable, ExpressibleByStringLiteral {
    public var name: LocalizedStringResource, numericFormat: LocalizedStringResource?
    public init(name: LocalizedStringResource, numericFormat: LocalizedStringResource? = nil) { self.name = name; self.numericFormat = numericFormat }
    public init(stringLiteral value: String) { self.init(name: LocalizedStringResource(value)) }
}
public struct DisplayRepresentation: Sendable, ExpressibleByStringLiteral {
    public struct Image: Sendable {
        let name: String?, data: Data?
        public init(named name: String, isTemplate: Bool? = nil) { self.name = name; data = nil }
        public init(systemName: String, isTemplate: Bool? = nil) { name = systemName; data = nil }
        public init(data: Data, isTemplate: Bool? = nil) { name = nil; self.data = data }
    }
    public var title: LocalizedStringResource, subtitle: LocalizedStringResource?, image: Image?
    public init(title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil, image: Image? = nil) { self.title = title; self.subtitle = subtitle; self.image = image }
    public init(stringLiteral value: String) { self.init(title: LocalizedStringResource(value)) }
}
public struct IntentDescription: Sendable, ExpressibleByStringLiteral {
    public var descriptionText: LocalizedStringResource, categoryName: LocalizedStringResource?, searchKeywords: [LocalizedStringResource]
    public init(_ descriptionText: LocalizedStringResource, categoryName: LocalizedStringResource? = nil, searchKeywords: [LocalizedStringResource] = []) {
        self.descriptionText = descriptionText; self.categoryName = categoryName; self.searchKeywords = searchKeywords
    }
    public init(stringLiteral value: String) { self.init(LocalizedStringResource(value)) }
}
public struct IntentDialog: Sendable, ExpressibleByStringInterpolation {
    let text: LocalizedStringResource
    public init(_ text: LocalizedStringResource) { self.text = text }
    public init(stringLiteral value: String) { text = LocalizedStringResource(value) }
}

public protocol CaseDisplayRepresentable: CaseIterable, Hashable, CustomLocalizedStringResourceConvertible { static var caseDisplayRepresentations: [Self: DisplayRepresentation] { get } }
extension CaseDisplayRepresentable { public var localizedStringResource: LocalizedStringResource { Self.caseDisplayRepresentations[self]?.title ?? LocalizedStringResource(String(describing: self)) } }
public protocol StaticDisplayRepresentable: TypeDisplayRepresentable, CaseDisplayRepresentable {}

// MARK: - values

public protocol ResolverSpecification { init() }
public struct EmptyResolverSpecification<Value: _IntentValue>: ResolverSpecification { public init() {} }

public protocol _IntentValue {
    associatedtype ValueType: _IntentValue = Self
    associatedtype UnwrappedType: _IntentValue = Self
    associatedtype Specification: ResolverSpecification = EmptyResolverSpecification<Self>
    static var defaultResolverSpecification: Specification { get }
}
extension _IntentValue where Specification == EmptyResolverSpecification<Self> { public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { .init() } }
extension String: _IntentValue {}
extension Int: _IntentValue {}
extension Double: _IntentValue {}
extension Bool: _IntentValue {}
extension Date: _IntentValue {}
extension URL: _IntentValue {}
extension Never: _IntentValue {}
extension Optional: _IntentValue where Wrapped: _IntentValue {
    public typealias ValueType = Wrapped.ValueType
    public typealias UnwrappedType = Wrapped
}
extension Array: _IntentValue where Element: _IntentValue { public typealias ValueType = Element.ValueType }
extension Bool {
    public struct IntentDisplayName: Sendable {
        let yes: LocalizedStringResource, no: LocalizedStringResource
        public init(true yes: LocalizedStringResource, false no: LocalizedStringResource) { self.yes = yes; self.no = no }
    }
}

public protocol PersistentlyIdentifiable { static var persistentIdentifier: String { get } }
extension PersistentlyIdentifiable { public static var persistentIdentifier: String { String(describing: self) } }
public protocol AppValue: _IntentValue, PersistentlyIdentifiable, TypeDisplayRepresentable {}
public protocol AppEnum: AppValue, RawRepresentable, StaticDisplayRepresentable where RawValue: LosslessStringConvertible {}
extension AppEnum { public static var defaultResolverSpecification: some ResolverSpecification { EmptyResolverSpecification<Self>() } }
extension String { public struct IntentInputOptions: Sendable { public init() {} } }

// MARK: - entities

public protocol EntityIdentifierConvertible {
    var entityIdentifierString: String { get }
    static func entityIdentifier(for entityIdentifierString: String) -> Self?
}
extension UUID: EntityIdentifierConvertible {
    public var entityIdentifierString: String { uuidString }
    public static func entityIdentifier(for s: String) -> UUID? { UUID(uuidString: s) }
}
extension String: EntityIdentifierConvertible {
    public var entityIdentifierString: String { self }
    public static func entityIdentifier(for s: String) -> String? { s }
}
extension Int: EntityIdentifierConvertible {
    public var entityIdentifierString: String { String(self) }
    public static func entityIdentifier(for s: String) -> Int? { Int(s) }
}
public protocol _SupportsAppDependencies {}
public protocol EntityQuery: _SupportsAppDependencies, PersistentlyIdentifiable, Sendable {
    associatedtype Entity: AppEntity
    init()
    func entities(for identifiers: [Entity.ID]) async throws -> [Entity]
}
public protocol AppEntity: AppValue, DisplayRepresentable, Identifiable where ID: EntityIdentifierConvertible {
    associatedtype DefaultQuery: EntityQuery
    static var defaultQuery: DefaultQuery { get }
}
extension AppEntity { public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { .init() } }
public protocol TransientAppEntity: AppEntity { init() }
public struct _TransientAppEntityQuery<Entity: TransientAppEntity>: EntityQuery {
    public init() {}
    public func entities(for identifiers: [Entity.ID]) async throws -> [Entity] { [] }
}
extension TransientAppEntity {
    public static var defaultQuery: _TransientAppEntityQuery<Self> { .init() }
    public var id: UUID { UUID() }
}
@propertyWrapper public final class EntityProperty<Value: _IntentValue & Sendable>: @unchecked Sendable {
    let title: LocalizedStringResource?
    private var value: Value?
    init(_ title: LocalizedStringResource?) { self.title = title }
    public var wrappedValue: Value {
        get { guard let value else { fatalError("AppIntents: a property was read before it was set") }; return value }
        set { value = newValue }
    }
    public var projectedValue: EntityProperty<Value> { self }
}
extension EntityProperty where Value.ValueType == String { public convenience init(title: LocalizedStringResource) { self.init(title) } }
extension EntityProperty where Value.ValueType == URL { public convenience init(title: LocalizedStringResource) { self.init(title) } }
extension EntityProperty where Value.ValueType == Int { public convenience init(title: LocalizedStringResource) { self.init(title) } }
extension EntityProperty where Value.ValueType == Double { public convenience init(title: LocalizedStringResource) { self.init(title) } }
extension EntityProperty where Value.ValueType == Bool { public convenience init(title: LocalizedStringResource) { self.init(title) } }
extension EntityProperty where Value.ValueType == Date { public convenience init(title: LocalizedStringResource) { self.init(title) } }

// MARK: - intents

public enum IntentAuthenticationPolicy: Sendable { case alwaysAllowed, requiresAuthentication, requiresLocalDeviceAuthentication }
public enum InputConnectionBehavior: Sendable { case `default`, never, connectToPreviousIntentResult }
struct _NotAvailable: Error {}

public protocol AppIntent: PersistentlyIdentifiable, _SupportsAppDependencies, Sendable {
    associatedtype PerformResult: IntentResult
    associatedtype SummaryContent: ParameterSummary = _EmptyParameterSummary<Self>
    static var title: LocalizedStringResource { get }
    static var description: IntentDescription? { get }
    static var openAppWhenRun: Bool { get }
    static var isDiscoverable: Bool { get }
    static var authenticationPolicy: IntentAuthenticationPolicy { get }
    static var parameterSummary: SummaryContent { get }
    init()
    func perform() async throws -> PerformResult
}
extension AppIntent {
    public static var persistentIdentifier: String { String(describing: self) }
    public static var description: IntentDescription? { nil }
    public static var openAppWhenRun: Bool { false }
    public static var isDiscoverable: Bool { true }
    public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
    public func requestConfirmation() async throws { throw _NotAvailable() }
}
extension AppIntent where SummaryContent == _EmptyParameterSummary<Self> { public static var parameterSummary: _EmptyParameterSummary<Self> { .init() } }
extension AppIntent { @_disfavoredOverload public static var parameterSummary: some ParameterSummary { _EmptyParameterSummary<Self>() } }   // (what Xcode 26 binds)
public protocol CustomIntentMigratedAppIntent: AppIntent { static var intentClassName: String { get } }
extension CustomIntentMigratedAppIntent { public static var persistentIdentifier: String { intentClassName } }

public protocol IntentResult: Sendable {}
public protocol ReturnsValue<Value>: IntentResult { associatedtype Value; var value: Value? { get } }
public struct IntentResultContainer<Value, OpensIntent, Snippet, Dialog>: IntentResult, ReturnsValue, @unchecked Sendable { public var value: Value? }
extension IntentResult {
    public static func result<Value: _IntentValue>(value: Value) -> IntentResultContainer<Value, Never, Never, Never> where Self == IntentResultContainer<Value, Never, Never, Never> { .init(value: value) }
    public static func result() -> IntentResultContainer<Never, Never, Never, Never> where Self == IntentResultContainer<Never, Never, Never, Never> { .init(value: nil) }
}

// MARK: - parameters

public protocol AnyIntentValue<Value> { associatedtype Value }
@propertyWrapper public final class IntentParameter<Value: _IntentValue & Sendable>: AnyIntentValue, @unchecked Sendable {
    public enum IntControlStyle: Sendable { case field, stepper, slider }
    let title: LocalizedStringResource
    private var value: Value?
    init(_ title: LocalizedStringResource, _ value: Any?) { self.title = title; self.value = value as? Value }
    public var wrappedValue: Value {
        get {
            if let value { return value }
            if let none = Optional<Any>.none as? Value { return none }
            fatalError("AppIntents: a parameter was read before it was set")
        }
        set { value = newValue }
    }
    public var projectedValue: IntentParameter<Value> { self }
}
extension IntentParameter where Value.ValueType == Bool {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: _const Value.UnwrappedType? = nil,
                            displayName: Bool.IntentDisplayName? = nil, requestValueDialog: IntentDialog? = nil,
                            inputConnectionBehavior: _const InputConnectionBehavior = .default) { self.init(title, defaultValue) }
}
extension IntentParameter where Value.ValueType == Int {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: _const Value.UnwrappedType? = nil,
                            controlStyle: _const IntControlStyle = .field, inclusiveRange: _const (lowerBound: Int, upperBound: Int)? = nil,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default) { self.init(title, defaultValue) }
}
extension IntentParameter where Value.ValueType == String {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: _const Value.UnwrappedType? = nil,
                            inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil,
                            inputConnectionBehavior: _const InputConnectionBehavior = .default) { self.init(title, defaultValue) }
}
extension IntentParameter where Value.ValueType: AppEnum {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: _const Value.UnwrappedType? = nil,
                            requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil,
                            inputConnectionBehavior: _const InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = []) { self.init(title, defaultValue) }
}

public protocol ParameterSummary { associatedtype Intent: AppIntent }
public struct _EmptyParameterSummary<Intent: AppIntent>: ParameterSummary { public init() {} }
public struct ParameterSummaryString<Intent: AppIntent>: ExpressibleByStringInterpolation {
    public struct StringInterpolation: StringInterpolationProtocol {
        var text = ""
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { text += literal }
        public mutating func appendInterpolation<Value: _IntentValue & Sendable, K: KeyPath<Intent, IntentParameter<Value>>>(_ keyPath: K) { text += "\(keyPath)" }
    }
    let text: String
    public init(stringLiteral value: String) { text = value }
    public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
}
public struct IntentParameterSummary<Intent: AppIntent>: ParameterSummary {
    @resultBuilder public enum ParameterKeyPathsBuilder {
        public static func buildExpression<Value: _IntentValue & Sendable>(_ keyPath: KeyPath<Intent, IntentParameter<Value>>) -> PartialKeyPath<Intent> { keyPath }
        public static func buildBlock(_ keyPaths: PartialKeyPath<Intent>...) -> [PartialKeyPath<Intent>] { keyPaths }
    }
    let summary: ParameterSummaryString<Intent>?
    public init(_ summary: ParameterSummaryString<Intent>, table: String? = nil) { self.summary = summary }
    public init(@ParameterKeyPathsBuilder _ parameters: () -> [PartialKeyPath<Intent>]) { summary = nil }
}
extension AppIntent { public typealias Summary = IntentParameterSummary<Self>; public typealias Parameter = IntentParameter; public typealias When = ParameterSummaryWhenCondition }
@resultBuilder public enum ParameterSummaryBuilder<Intent: AppIntent> {
    public static func buildExpression<S: ParameterSummary>(_ summary: S) -> S where S.Intent == Intent { summary }
    public static func buildBlock<S: ParameterSummary>(_ summary: S) -> S where S.Intent == Intent { summary }
}
public enum EquatableComparisonOperator: Sendable { case equalTo, notEqualTo }
public struct ParameterSummaryWhenCondition<Intent: AppIntent, WhenCondition: ParameterSummary, Otherwise: ParameterSummary>: ParameterSummary {
    public init<Value: Equatable, Parameter: AnyIntentValue>(_ keyPath: KeyPath<Intent, Parameter>, _ comparison: EquatableComparisonOperator, _ value: Value,
                @ParameterSummaryBuilder<Intent> _ then: () -> WhenCondition, @ParameterSummaryBuilder<Intent> otherwise: () -> Otherwise) where Value == Parameter.Value {}
}

// MARK: - App Shortcuts

public enum ShortcutTileColor: Sendable { case red, orange, tangerine, yellow, lime, teal, lightBlue, blue, navy, grape, purple, pink, grayBlue, grayGreen, grayBrown }
public enum AppShortcutPhraseToken: Sendable { case applicationName }
public struct AppShortcutPhrase<Intent: AppIntent>: ExpressibleByStringInterpolation, Sendable {
    public struct StringInterpolation: StringInterpolationProtocol {
        var text = ""
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { text += literal }
        public mutating func appendInterpolation(_ token: AppShortcutPhraseToken) { text += ProcessInfo.processInfo.processName }
    }
    let text: String
    public init(stringLiteral value: String) { text = value }
    public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }
}
public struct AppShortcut: Sendable {
    public init<Intent: AppIntent>(intent: Intent, phrases: [AppShortcutPhrase<Intent>], shortTitle: LocalizedStringResource, systemImageName: _const String) {}
}
@resultBuilder public enum AppShortcutsBuilder {
    public static func buildExpression(_ shortcut: AppShortcut) -> [AppShortcut] { [shortcut] }
    public static func buildBlock(_ shortcuts: [AppShortcut]...) -> [AppShortcut] { shortcuts.flatMap { $0 } }
}
public protocol AppShortcutsProvider {
    @AppShortcutsBuilder static var appShortcuts: [AppShortcut] { get }
    static var shortcutTileColor: ShortcutTileColor { get }
}
extension AppShortcutsProvider {
    public static var shortcutTileColor: ShortcutTileColor { .blue }
    public static func updateAppShortcutParameters() {}
}
