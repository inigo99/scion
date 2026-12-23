// Predicate.swift: Foundation's Predicate and SortDescriptor (macOS 14) for scion's Foundation overlay. #Predicate expands
// to calls of the PredicateExpressions.build_* functions; evaluating the tree gives the answer.
// ponytail: evaluation only: no Codable, description or conversion to NSPredicate; and only the operators below (==, !=, <,
// <=, >, >=, &&, ||, !, ??, +, -, *, contains, starts(with:), isEmpty, count, optional chaining, conditionals).

public struct PredicateBindings {
    var values: [PredicateExpressions.VariableID: Any]
    public init<each T>(_ value: repeat (PredicateExpressions.Variable<each T>, each T)) {
        values = [:]
        repeat _add(each value)
    }
    private mutating func _add<T>(_ p: (PredicateExpressions.Variable<T>, T)) { values[p.0.key] = p.1 }
    public subscript<T>(_ variable: PredicateExpressions.Variable<T>) -> T? {
        get { values[variable.key] as? T }
        set { values[variable.key] = newValue }
    }
}

public struct PredicateError: Error, Hashable, CustomDebugStringConvertible {
    enum Kind { case undefinedVariable, forceUnwrapFailure, forceCastFailure, invalidInput }
    let kind: Kind
    public var debugDescription: String { "PredicateError.\(kind)" }
    public static let undefinedVariable = PredicateError(kind: .undefinedVariable)
    public static let forceUnwrapFailure = PredicateError(kind: .forceUnwrapFailure)
    public static let forceCastFailure = PredicateError(kind: .forceCastFailure)
    public static let invalidInput = PredicateError(kind: .invalidInput)
}

public protocol PredicateExpression<Output> {
    associatedtype Output
    func evaluate(_ bindings: PredicateBindings) throws -> Output
}
public protocol StandardPredicateExpression<Output>: PredicateExpression, Sendable {}

public struct Predicate<each Input>: Sendable {
    public let expression: any StandardPredicateExpression<Bool>
    public let variable: (repeat PredicateExpressions.Variable<each Input>)
    public init(_ builder: (repeat PredicateExpressions.Variable<each Input>) -> any StandardPredicateExpression<Bool>) {
        variable = (repeat PredicateExpressions.Variable<each Input>())
        expression = builder(repeat each variable)
    }
    public func evaluate(_ input: repeat each Input) throws -> Bool {
        try expression.evaluate(PredicateBindings(repeat (each variable, each input)))
    }
}
extension Predicate {
    public static var `true`: Predicate { Predicate { (_: repeat PredicateExpressions.Variable<each Input>) in PredicateExpressions.Value(true) } }
    public static var `false`: Predicate { Predicate { (_: repeat PredicateExpressions.Variable<each Input>) in PredicateExpressions.Value(false) } }
}

public enum PredicateExpressions {
    public struct VariableID: Hashable, Sendable { let id: UInt }
    nonisolated(unsafe) static var _next: UInt = 0
    static let _lock = NSLock()

    public struct Variable<Output>: StandardPredicateExpression {
        public let key: VariableID
        public init() { _lock.lock(); _next += 1; key = VariableID(id: _next); _lock.unlock() }
        public func evaluate(_ b: PredicateBindings) throws -> Output {
            guard let v = b[self] else { throw PredicateError.undefinedVariable }
            return v
        }
    }
    public struct Value<Output>: PredicateExpression {
        public let value: Output
        public init(_ value: Output) { self.value = value }
        public func evaluate(_ b: PredicateBindings) -> Output { value }
    }
    public struct NilLiteral<Wrapped>: StandardPredicateExpression {
        public init() {}
        public func evaluate(_ b: PredicateBindings) -> Wrapped? { nil }
    }
    public struct KeyPath<Root: PredicateExpression, Output>: PredicateExpression {
        public let root: Root
        public let keyPath: Swift.KeyPath<Root.Output, Output>
        public init(root: Root, keyPath: Swift.KeyPath<Root.Output, Output>) { self.root = root; self.keyPath = keyPath }
        public func evaluate(_ b: PredicateBindings) throws -> Output { try root.evaluate(b)[keyPath: keyPath] }
    }
    public struct Equal<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output == RHS.Output, LHS.Output: Equatable {
        public let lhs: LHS, rhs: RHS
        public init(lhs: LHS, rhs: RHS) { self.lhs = lhs; self.rhs = rhs }
        public func evaluate(_ b: PredicateBindings) throws -> Bool { try lhs.evaluate(b) == rhs.evaluate(b) }
    }
    public struct NotEqual<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output == RHS.Output, LHS.Output: Equatable {
        public let lhs: LHS, rhs: RHS
        public init(lhs: LHS, rhs: RHS) { self.lhs = lhs; self.rhs = rhs }
        public func evaluate(_ b: PredicateBindings) throws -> Bool { try lhs.evaluate(b) != rhs.evaluate(b) }
    }
    public struct Comparison<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output == RHS.Output, LHS.Output: Comparable {
        public enum Operator: Sendable { case lessThan, lessThanOrEqual, greaterThan, greaterThanOrEqual }
        public let lhs: LHS, rhs: RHS, op: Operator
        public init(lhs: LHS, rhs: RHS, op: Operator) { self.lhs = lhs; self.rhs = rhs; self.op = op }
        public func evaluate(_ b: PredicateBindings) throws -> Bool {
            let l = try lhs.evaluate(b), r = try rhs.evaluate(b)
            switch op {
            case .lessThan: return l < r
            case .lessThanOrEqual: return l <= r
            case .greaterThan: return l > r
            case .greaterThanOrEqual: return l >= r
            }
        }
    }
    public struct Arithmetic<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output == RHS.Output, LHS.Output: Numeric {
        public enum Operator: Sendable { case add, subtract, multiply }
        public let lhs: LHS, rhs: RHS, op: Operator
        public init(lhs: LHS, rhs: RHS, op: Operator) { self.lhs = lhs; self.rhs = rhs; self.op = op }
        public func evaluate(_ b: PredicateBindings) throws -> LHS.Output {
            let l = try lhs.evaluate(b), r = try rhs.evaluate(b)
            switch op { case .add: return l + r; case .subtract: return l - r; case .multiply: return l * r }
        }
    }
    public struct Conjunction<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output == Bool, RHS.Output == Bool {
        public let lhs: LHS, rhs: RHS
        public init(lhs: LHS, rhs: RHS) { self.lhs = lhs; self.rhs = rhs }
        public func evaluate(_ b: PredicateBindings) throws -> Bool { try lhs.evaluate(b) && rhs.evaluate(b) }
    }
    public struct Disjunction<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output == Bool, RHS.Output == Bool {
        public let lhs: LHS, rhs: RHS
        public init(lhs: LHS, rhs: RHS) { self.lhs = lhs; self.rhs = rhs }
        public func evaluate(_ b: PredicateBindings) throws -> Bool { try lhs.evaluate(b) || rhs.evaluate(b) }
    }
    public struct Negation<Wrapped: PredicateExpression>: PredicateExpression where Wrapped.Output == Bool {
        public let wrapped: Wrapped
        public init(_ wrapped: Wrapped) { self.wrapped = wrapped }
        public func evaluate(_ b: PredicateBindings) throws -> Bool { try !wrapped.evaluate(b) }
    }
    public struct OptionalFlatMap<LHS: PredicateExpression, Wrapped, RHS: PredicateExpression, Result>: PredicateExpression where LHS.Output == Wrapped? {
        public typealias Output = Result?
        public let wrapped: LHS, transform: RHS, variable: Variable<Wrapped>
        let _optional: @Sendable (RHS.Output) -> Result?
        public init(_ wrapped: LHS, _ builder: (Variable<Wrapped>) -> RHS) where RHS.Output == Result {
            self.wrapped = wrapped; variable = Variable(); transform = builder(variable); _optional = { $0 }
        }
        public init(_ wrapped: LHS, _ builder: (Variable<Wrapped>) -> RHS) where RHS.Output == Result? {
            self.wrapped = wrapped; variable = Variable(); transform = builder(variable); _optional = { $0 }
        }
        public func evaluate(_ b: PredicateBindings) throws -> Result? {
            guard let v = try wrapped.evaluate(b) else { return nil }
            var inner = b; inner[variable] = v
            return _optional(try transform.evaluate(inner))
        }
    }
    public struct NilCoalesce<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output == RHS.Output? {
        public let lhs: LHS, rhs: RHS
        public init(lhs: LHS, rhs: RHS) { self.lhs = lhs; self.rhs = rhs }
        public func evaluate(_ b: PredicateBindings) throws -> RHS.Output { try lhs.evaluate(b) ?? rhs.evaluate(b) }
    }
    public struct ForcedUnwrap<Inner: PredicateExpression, Output>: PredicateExpression where Inner.Output == Output? {
        public let inner: Inner
        public init(_ inner: Inner) { self.inner = inner }
        public func evaluate(_ b: PredicateBindings) throws -> Output {
            guard let v = try inner.evaluate(b) else { throw PredicateError.forceUnwrapFailure }
            return v
        }
    }
    public struct Conditional<Test: PredicateExpression, If: PredicateExpression, Else: PredicateExpression>: PredicateExpression where Test.Output == Bool, If.Output == Else.Output {
        public let test: Test, trueBranch: If, falseBranch: Else
        public init(test: Test, trueBranch: If, falseBranch: Else) { self.test = test; self.trueBranch = trueBranch; self.falseBranch = falseBranch }
        public func evaluate(_ b: PredicateBindings) throws -> If.Output { try test.evaluate(b) ? trueBranch.evaluate(b) : falseBranch.evaluate(b) }
    }
    public struct SequenceContains<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output: Sequence, LHS.Output.Element == RHS.Output, RHS.Output: Equatable {
        public let sequence: LHS, element: RHS
        public init(sequence: LHS, element: RHS) { self.sequence = sequence; self.element = element }
        public func evaluate(_ b: PredicateBindings) throws -> Bool { try sequence.evaluate(b).contains(element.evaluate(b)) }
    }
    public struct SequenceContainsWhere<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression where LHS.Output: Sequence, RHS.Output == Bool {
        public let sequence: LHS, test: RHS, variable: Variable<LHS.Output.Element>
        public init(_ sequence: LHS, builder: (Variable<LHS.Output.Element>) -> RHS) { self.sequence = sequence; variable = Variable(); test = builder(variable) }
        public func evaluate(_ b: PredicateBindings) throws -> Bool {
            var inner = b
            return try sequence.evaluate(b).contains { inner[variable] = $0; return try test.evaluate(inner) }
        }
    }
    public struct SequenceStartsWith<Base: PredicateExpression, Prefix: PredicateExpression>: PredicateExpression where Base.Output: Sequence, Prefix.Output: Sequence, Base.Output.Element == Prefix.Output.Element, Base.Output.Element: Equatable {
        public let base: Base, prefix: Prefix
        public init(base: Base, prefix: Prefix) { self.base = base; self.prefix = prefix }
        public func evaluate(_ b: PredicateBindings) throws -> Bool { try base.evaluate(b).starts(with: prefix.evaluate(b)) }
    }
    public struct CollectionContainsCollection<Base: PredicateExpression, Other: PredicateExpression>: PredicateExpression where Base.Output: Collection, Other.Output: Collection, Base.Output.Element == Other.Output.Element, Base.Output.Element: Equatable {
        public let base: Base, other: Other
        public init(base: Base, other: Other) { self.base = base; self.other = other }
        public func evaluate(_ b: PredicateBindings) throws -> Bool {
            let s = Array(try base.evaluate(b)), o = Array(try other.evaluate(b))
            return o.isEmpty || (s.count >= o.count && (0...(s.count - o.count)).contains { s[$0...].starts(with: o) })
        }
    }
    public struct StringLocalizedStandardContains<Root: PredicateExpression, Other: PredicateExpression>: PredicateExpression where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public let root: Root, other: Other
        public init(root: Root, other: Other) { self.root = root; self.other = other }
        public func evaluate(_ b: PredicateBindings) throws -> Bool {
            let s = String(try root.evaluate(b)), o = String(try other.evaluate(b))
            return s.range(of: o, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    public static func build_Arg<T>(_ arg: T) -> Value<T> { Value(arg) }
    public static func build_Arg<T: PredicateExpression>(_ arg: T) -> T { arg }
    public static func build_NilLiteral<Wrapped>() -> NilLiteral<Wrapped> { NilLiteral() }
    public static func build_KeyPath<Root: PredicateExpression, Value>(root: Root, keyPath: Swift.KeyPath<Root.Output, Value>) -> KeyPath<Root, Value> { KeyPath(root: root, keyPath: keyPath) }
    public static func build_Equal<LHS: PredicateExpression, RHS: PredicateExpression>(lhs: LHS, rhs: RHS) -> Equal<LHS, RHS> where LHS.Output == RHS.Output, LHS.Output: Equatable { Equal(lhs: lhs, rhs: rhs) }
    public static func build_NotEqual<LHS: PredicateExpression, RHS: PredicateExpression>(lhs: LHS, rhs: RHS) -> NotEqual<LHS, RHS> where LHS.Output == RHS.Output, LHS.Output: Equatable { NotEqual(lhs: lhs, rhs: rhs) }
    public static func build_Comparison<LHS: PredicateExpression, RHS: PredicateExpression>(lhs: LHS, rhs: RHS, op: Comparison<LHS, RHS>.Operator) -> Comparison<LHS, RHS> where LHS.Output == RHS.Output, LHS.Output: Comparable { Comparison(lhs: lhs, rhs: rhs, op: op) }
    public static func build_Arithmetic<LHS: PredicateExpression, RHS: PredicateExpression>(lhs: LHS, rhs: RHS, op: Arithmetic<LHS, RHS>.Operator) -> Arithmetic<LHS, RHS> where LHS.Output == RHS.Output, LHS.Output: Numeric { Arithmetic(lhs: lhs, rhs: rhs, op: op) }
    public static func build_Conjunction<LHS: PredicateExpression, RHS: PredicateExpression>(lhs: LHS, rhs: RHS) -> Conjunction<LHS, RHS> where LHS.Output == Bool, RHS.Output == Bool { Conjunction(lhs: lhs, rhs: rhs) }
    public static func build_Disjunction<LHS: PredicateExpression, RHS: PredicateExpression>(lhs: LHS, rhs: RHS) -> Disjunction<LHS, RHS> where LHS.Output == Bool, RHS.Output == Bool { Disjunction(lhs: lhs, rhs: rhs) }
    public static func build_Negation<T: PredicateExpression>(_ wrapped: T) -> Negation<T> where T.Output == Bool { Negation(wrapped) }
    public static func build_flatMap<LHS: PredicateExpression, RHS: PredicateExpression, Wrapped, Result>(_ wrapped: LHS, _ builder: (Variable<Wrapped>) -> RHS) -> OptionalFlatMap<LHS, Wrapped, RHS, Result> where LHS.Output == Wrapped?, RHS.Output == Result { OptionalFlatMap(wrapped, builder) }
    public static func build_flatMap<LHS: PredicateExpression, RHS: PredicateExpression, Wrapped, Result>(_ wrapped: LHS, _ builder: (Variable<Wrapped>) -> RHS) -> OptionalFlatMap<LHS, Wrapped, RHS, Result> where LHS.Output == Wrapped?, RHS.Output == Result? { OptionalFlatMap(wrapped, builder) }
    public static func build_NilCoalesce<LHS: PredicateExpression, RHS: PredicateExpression>(lhs: LHS, rhs: RHS) -> NilCoalesce<LHS, RHS> where LHS.Output == RHS.Output? { NilCoalesce(lhs: lhs, rhs: rhs) }
    public static func build_ForcedUnwrap<Inner: PredicateExpression, Output>(_ inner: Inner) -> ForcedUnwrap<Inner, Output> where Inner.Output == Output? { ForcedUnwrap(inner) }
    public static func build_Conditional<Test: PredicateExpression, If: PredicateExpression, Else: PredicateExpression>(_ test: Test, _ trueBranch: If, _ falseBranch: Else) -> Conditional<Test, If, Else> where Test.Output == Bool, If.Output == Else.Output { Conditional(test: test, trueBranch: trueBranch, falseBranch: falseBranch) }
    public static func build_contains<LHS: PredicateExpression, RHS: PredicateExpression>(_ lhs: LHS, _ rhs: RHS) -> SequenceContains<LHS, RHS> where LHS.Output: Sequence, LHS.Output.Element == RHS.Output, RHS.Output: Equatable { SequenceContains(sequence: lhs, element: rhs) }
    public static func build_contains<LHS: PredicateExpression, RHS: PredicateExpression>(_ lhs: LHS, where builder: (Variable<LHS.Output.Element>) -> RHS) -> SequenceContainsWhere<LHS, RHS> where LHS.Output: Sequence, RHS.Output == Bool { SequenceContainsWhere(lhs, builder: builder) }
    @_disfavoredOverload public static func build_contains<Base: PredicateExpression, Other: PredicateExpression>(_ base: Base, _ other: Other) -> CollectionContainsCollection<Base, Other> where Base.Output: Collection, Other.Output: Collection, Base.Output.Element == Other.Output.Element, Base.Output.Element: Equatable { CollectionContainsCollection(base: base, other: other) }
    public static func build_starts<Base: PredicateExpression, Prefix: PredicateExpression>(_ base: Base, with prefix: Prefix) -> SequenceStartsWith<Base, Prefix> where Base.Output: Sequence, Prefix.Output: Sequence, Base.Output.Element == Prefix.Output.Element, Base.Output.Element: Equatable { SequenceStartsWith(base: base, prefix: prefix) }
    public static func build_localizedStandardContains<Root: PredicateExpression, Other: PredicateExpression>(_ root: Root, _ other: Other) -> StringLocalizedStandardContains<Root, Other> where Root.Output: StringProtocol, Other.Output: StringProtocol { StringLocalizedStandardContains(root: root, other: other) }
}

// (Sendable is not checked: an expression holds key paths and the values its macro captured)
extension PredicateExpressions.Variable: @unchecked Sendable {}
extension PredicateExpressions.Value: @unchecked Sendable {}
extension PredicateExpressions.Value: StandardPredicateExpression where Output: Codable {}
extension PredicateExpressions.NilLiteral: @unchecked Sendable {}
extension PredicateExpressions.KeyPath: @unchecked Sendable, StandardPredicateExpression where Root: StandardPredicateExpression {}
extension PredicateExpressions.Equal: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.NotEqual: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.Comparison: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.Arithmetic: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.Conjunction: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.Disjunction: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.Negation: Sendable, StandardPredicateExpression where Wrapped: StandardPredicateExpression {}
extension PredicateExpressions.OptionalFlatMap: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.NilCoalesce: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.ForcedUnwrap: Sendable, StandardPredicateExpression where Inner: StandardPredicateExpression {}
extension PredicateExpressions.Conditional: Sendable, StandardPredicateExpression where Test: StandardPredicateExpression, If: StandardPredicateExpression, Else: StandardPredicateExpression {}
extension PredicateExpressions.SequenceContains: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.SequenceContainsWhere: Sendable, StandardPredicateExpression where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}
extension PredicateExpressions.SequenceStartsWith: Sendable, StandardPredicateExpression where Base: StandardPredicateExpression, Prefix: StandardPredicateExpression {}
extension PredicateExpressions.CollectionContainsCollection: Sendable, StandardPredicateExpression where Base: StandardPredicateExpression, Other: StandardPredicateExpression {}
extension PredicateExpressions.StringLocalizedStandardContains: Sendable, StandardPredicateExpression where Root: StandardPredicateExpression, Other: StandardPredicateExpression {}

// MARK: - SortDescriptor

public struct SortDescriptor<Compared>: SortComparator, @unchecked Sendable {
    public var order: SortOrder
    public let keyPath: PartialKeyPath<Compared>?
    let _compare: (Compared, Compared) -> ComparisonResult
    init<Value>(_ k: Swift.KeyPath<Compared, Value>, _ order: SortOrder, _ c: @escaping (Value, Value) -> ComparisonResult) {
        self.order = order; keyPath = k; _compare = { c($0[keyPath: k], $1[keyPath: k]) }
    }
    static func _cmp<V: Comparable>(_ a: V, _ b: V) -> ComparisonResult { a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame }
    /// nil sorts first
    static func _cmp<V: Comparable>(_ a: V?, _ b: V?) -> ComparisonResult {
        guard let a else { return b == nil ? .orderedSame : .orderedAscending }
        guard let b else { return .orderedDescending }
        return _cmp(a, b)
    }
    public init<Value: Comparable>(_ keyPath: Swift.KeyPath<Compared, Value>, order: SortOrder = .forward) { self.init(keyPath, order, { Self._cmp($0, $1) }) }
    public init<Value: Comparable>(_ keyPath: Swift.KeyPath<Compared, Value?>, order: SortOrder = .forward) { self.init(keyPath, order, { Self._cmp($0, $1) }) }
    public func compare(_ lhs: Compared, _ rhs: Compared) -> ComparisonResult { _compare(lhs, rhs)._withOrder(order) }
    public static func == (a: Self, b: Self) -> Bool { a.order == b.order && a.keyPath == b.keyPath }
    public func hash(into h: inout Hasher) { h.combine(order); h.combine(keyPath) }
}
