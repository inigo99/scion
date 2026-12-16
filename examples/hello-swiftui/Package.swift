// swift-tools-version:5.9
// A SwiftUI Mac app built on Linux with Scion's Swift SDK (docs/swift-sdk.md):
//   swift build --swift-sdk x86_64-apple-macosx14.0 --disable-get-task-allow-entitlement && scion .build/x86_64-apple-macosx/debug/Hello
import PackageDescription

let package = Package(
    name: "Hello",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Hello")]
)
