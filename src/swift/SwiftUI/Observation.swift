// SwiftUI with Observation, as Apple's: `import SwiftUI` brings @Observable; a host redraws when an @Observable model
// that its last update read changes (_MWHostView.update tracks the whole resolution); @Bindable; an @Observable object
// in the environment (.environment(_:) and @Environment(Type.self)).
@_exported import Observation

@dynamicMemberLookup @propertyWrapper
public struct Bindable<Value> {
    public var wrappedValue: Value
    public var projectedValue: Bindable<Value> { self }
    init(_mw v: Value) { wrappedValue = v }
    @available(*, unavailable, message: "The wrapped value must be an object that conforms to Observable")   // (gives views their memberwise init)
    public init(wrappedValue: Value) { fatalError() }
    public init(projectedValue: Bindable<Value>) { self = projectedValue }
    /// (@dynamicMemberLookup asks for a member here; the one apps call is below)
    @_disfavoredOverload subscript<Subject>(dynamicMember keyPath: KeyPath<Value, Subject>) -> Subject { wrappedValue[keyPath: keyPath] }
}
extension Bindable where Value: AnyObject {
    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> {
        let root = wrappedValue
        return Binding(get: { root[keyPath: keyPath] }, set: { root[keyPath: keyPath] = $0 })
    }
}
extension Bindable where Value: AnyObject, Value: Observable {
    public init(wrappedValue: Value) { self.init(_mw: wrappedValue) }
    public init(_ wrappedValue: Value) { self.init(_mw: wrappedValue) }
}
extension Bindable: DynamicProperty {}

extension EnvironmentValues {
    subscript<T: AnyObject>(_mwObservable id: ObjectIdentifier) -> T {
        get {
            guard let o = objects[id] as? T else {
                fatalError("No Observable object of type \(T.self) found. A View.environment(_:) for \(T.self) may be missing as an ancestor of this view.")
            }
            return o
        }
        set { objects[id] = newValue }
    }
}
extension Environment {
    public init(_ objectType: Value.Type) where Value: AnyObject, Value: Observable {
        self.init(\EnvironmentValues[_mwObservable: ObjectIdentifier(Value.self)])
    }
}
extension View {
    public func environment<T>(_ object: T?) -> some View where T: AnyObject, T: Observable {
        let kp: WritableKeyPath<EnvironmentValues, T?> = \EnvironmentValues[_mwObject: ObjectIdentifier(T.self)]
        return environment(kp, object)
    }
}
