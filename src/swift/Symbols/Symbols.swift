// Symbols (macOS 14): SF Symbol effects, the types SwiftUI's symbolEffect and contentTransition take.
// ponytail: Scion draws no symbol effects; the types are here so apps and SwiftUI compile and bind to them.
public protocol SymbolEffect: Hashable, Sendable {}
public protocol ContentTransitionSymbolEffect: SymbolEffect {}
public protocol DiscreteSymbolEffect: SymbolEffect {}
public protocol IndefiniteSymbolEffect: SymbolEffect {}
public protocol TransitionSymbolEffect: SymbolEffect {}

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
public struct ReplaceSymbolEffect: ContentTransitionSymbolEffect, Sendable {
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
