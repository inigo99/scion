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

extension NSImage {
    @_silgen_name("$sSo7NSImageC6AppKitE8resourceAB21DeveloperToolsSupport13ImageResourceV_tcfC")
    public static func _mwMake(resource: ImageResource) -> NSImage { resource._mwBundle.image(forResource: resource._mwName) ?? NSImage(named: resource._mwName) ?? NSImage() }
}
extension NSColor {
    @_silgen_name("$sSo7NSColorC6AppKitE8resourceAB21DeveloperToolsSupport13ColorResourceV_tcfC")
    public static func _mwMake(resource: ColorResource) -> NSColor { NSColor(named: resource._mwName, bundle: resource._mwBundle) ?? .clear }
}
