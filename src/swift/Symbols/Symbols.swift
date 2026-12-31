// Symbols (macOS 14): SF Symbol effects, the types SwiftUI's symbolEffect and contentTransition take.
// ponytail: Scion draws no symbol effects; the types are here so apps and SwiftUI compile and bind to them.
// (as in Apple's, the kinds of effect do not refine SymbolEffect: APIs ask for both, and their mangled names say so)
public protocol SymbolEffect: Hashable, Sendable { var configuration: SymbolEffectConfiguration { get } }
extension SymbolEffect { public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration() } }
public struct SymbolEffectConfiguration: Hashable, Sendable {}
public protocol ContentTransitionSymbolEffect {}
public protocol DiscreteSymbolEffect {}
public protocol IndefiniteSymbolEffect {}
public protocol TransitionSymbolEffect {}

public struct SymbolEffectOptions: Hashable, Sendable {
    let repeatCount: Int?, speedFactor: Double
    public static var `default`: SymbolEffectOptions { SymbolEffectOptions(repeatCount: nil, speedFactor: 1) }
    public static var repeating: SymbolEffectOptions { SymbolEffectOptions(repeatCount: 0, speedFactor: 1) }
    public static var nonRepeating: SymbolEffectOptions { SymbolEffectOptions(repeatCount: 1, speedFactor: 1) }
    public static func `repeat`(_ count: Int) -> SymbolEffectOptions { SymbolEffectOptions(repeatCount: count, speedFactor: 1) }
    public static func speed(_ speed: Double) -> SymbolEffectOptions { SymbolEffectOptions(repeatCount: nil, speedFactor: speed) }
    public func `repeat`(_ count: Int) -> SymbolEffectOptions { SymbolEffectOptions(repeatCount: count, speedFactor: speedFactor) }
    public func speed(_ speed: Double) -> SymbolEffectOptions { SymbolEffectOptions(repeatCount: repeatCount, speedFactor: speed) }
}
public struct ReplaceSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect, Sendable {
    let style: Int
    public init() { style = 0 }
    public var downUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: 1) }
    public var upUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: 2) }
    public var offUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: 3) }
    public var byLayer: ReplaceSymbolEffect { self }
    public var wholeSymbol: ReplaceSymbolEffect { self }
    init(style: Int) { self.style = style }
}
extension SymbolEffect where Self == ReplaceSymbolEffect {
    public static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() }
}
public struct DisappearSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect, Sendable {
    public init() {}
    public var up: DisappearSymbolEffect { self }
    public var down: DisappearSymbolEffect { self }
    public var byLayer: DisappearSymbolEffect { self }
    public var wholeSymbol: DisappearSymbolEffect { self }
}
extension SymbolEffect where Self == DisappearSymbolEffect { public static var disappear: DisappearSymbolEffect { .init() } }
public struct AppearSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect, Sendable {
    public init() {}
    public var up: AppearSymbolEffect { self }
    public var down: AppearSymbolEffect { self }
    public var byLayer: AppearSymbolEffect { self }
    public var wholeSymbol: AppearSymbolEffect { self }
}
extension SymbolEffect where Self == AppearSymbolEffect { public static var appear: AppearSymbolEffect { .init() } }
public struct BounceSymbolEffect: SymbolEffect, DiscreteSymbolEffect, Sendable {
    public init() {}
    public var up: BounceSymbolEffect { self }
    public var down: BounceSymbolEffect { self }
    public var byLayer: BounceSymbolEffect { self }
    public var wholeSymbol: BounceSymbolEffect { self }
}
extension SymbolEffect where Self == BounceSymbolEffect { public static var bounce: BounceSymbolEffect { .init() } }
public struct PulseSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Sendable {
    public init() {}
    public var byLayer: PulseSymbolEffect { self }
    public var wholeSymbol: PulseSymbolEffect { self }
}
extension SymbolEffect where Self == PulseSymbolEffect { public static var pulse: PulseSymbolEffect { .init() } }
public struct ScaleSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, Sendable {
    public init() {}
    public var up: ScaleSymbolEffect { self }
    public var down: ScaleSymbolEffect { self }
    public var byLayer: ScaleSymbolEffect { self }
    public var wholeSymbol: ScaleSymbolEffect { self }
}
extension SymbolEffect where Self == ScaleSymbolEffect { public static var scale: ScaleSymbolEffect { .init() } }
public struct VariableColorSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Sendable {
    public init() {}
    public var iterative: VariableColorSymbolEffect { self }
    public var cumulative: VariableColorSymbolEffect { self }
    public var reversing: VariableColorSymbolEffect { self }
    public var nonReversing: VariableColorSymbolEffect { self }
    public var hideInactiveLayers: VariableColorSymbolEffect { self }
    public var dimInactiveLayers: VariableColorSymbolEffect { self }
    public var byLayer: VariableColorSymbolEffect { self }
    public var wholeSymbol: VariableColorSymbolEffect { self }
}
extension SymbolEffect where Self == VariableColorSymbolEffect { public static var variableColor: VariableColorSymbolEffect { .init() } }
