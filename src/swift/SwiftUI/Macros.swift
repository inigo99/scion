// The macros of Apple's SwiftUI that source code uses (#Preview, @Previewable, @Entry), declared as Apple declares them.
// Only compiling against Scion's Swift SDK (docs/swift-sdk.md) expands them: their implementations are OpenAppleMacros
// (scripts/build-macros.sh), which the SDK runs as its macOS platform's plugin server. They add no symbols.

/// A preview of a view in Xcode's canvas. Scion has no canvas: it compiles to nothing.
@freestanding(declaration)
public macro Preview(_ name: String? = nil, body: @escaping @MainActor () -> any View) =
    #externalMacro(module: "PreviewsMacros", type: "SwiftUIView")

/// A `@State` variable inside a `#Preview` body.
@attached(peer)
public macro Previewable() = #externalMacro(module: "PreviewsMacros", type: "Previewable")

/// An `EnvironmentValues` entry from a variable with a default value: its key and its accessors.
@attached(accessor) @attached(peer, names: prefixed(__Key_))
public macro Entry() = #externalMacro(module: "SwiftUIMacros", type: "EntryMacro")

/// The default value of an `@Entry` key (used by what `@Entry` generates).
@attached(accessor)
public macro __EntryDefaultValue() = #externalMacro(module: "SwiftUIMacros", type: "EntryDefaultValueMacro")
