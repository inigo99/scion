// DeveloperToolsSupport: the names that Xcode generates for the images and colors of an asset catalog (.myIcon). NSImage's and NSColor's
// initializers with them are here too, under the names they have in Apple's AppKit: this is the library an app that has any of them loads.
import AppKit
import Foundation

public struct ImageResource: Hashable, @unchecked Sendable {
    let name: String, bundle: Bundle
    public init(name: String, bundle: Bundle) { self.name = name; self.bundle = bundle }
    /// for SwiftUI's Image and Color
    public var _mwName: String { name }
    public var _mwBundle: Bundle { bundle }
}
public struct ColorResource: Hashable, @unchecked Sendable {
    let name: String, bundle: Bundle
    public init(name: String, bundle: Bundle) { self.name = name; self.bundle = bundle }
    public var _mwName: String { name }
    public var _mwBundle: Bundle { bundle }
}
