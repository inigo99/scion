// The AppKit overlay (libswiftAppKit): the Swift-only AppKit API that compiled apps import. ponytail: only what apps
// have asked for (NSApplicationMain, NSEvent.SpecialKey, NSSound.beep); Apple's overlay has much more.
@_exported import AppKit
import Darwin
import Foundation

/// (the C function of the same name, found at run time: a @_silgen_name declaration of it crashes Swift 6.1's IRGen,
/// which also sees the C declaration)
public func NSApplicationMain(_ argc: Int32, _ argv: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32 {
    typealias Main = @convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32
    let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "NSApplicationMain")!   // RTLD_DEFAULT
    return unsafeBitCast(f, to: Main.self)(argc, argv)
}

extension NSSound {
    public static func beep() { NSBeep() }
}

extension NSEvent {
    /// the function keys and the keys with a special meaning, by their character (NSUpArrowFunctionKey, ...)
    public struct SpecialKey: RawRepresentable, Equatable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public var unicodeScalar: Unicode.Scalar { Unicode.Scalar(UInt32(rawValue)) ?? " " }
        public static var upArrow: SpecialKey { .init(rawValue: 0xF700) }
        public static var downArrow: SpecialKey { .init(rawValue: 0xF701) }
        public static var leftArrow: SpecialKey { .init(rawValue: 0xF702) }
        public static var rightArrow: SpecialKey { .init(rawValue: 0xF703) }
        public static var f1: SpecialKey { .init(rawValue: 0xF704) }
        public static var f2: SpecialKey { .init(rawValue: 0xF705) }
        public static var f3: SpecialKey { .init(rawValue: 0xF706) }
        public static var f4: SpecialKey { .init(rawValue: 0xF707) }
        public static var f5: SpecialKey { .init(rawValue: 0xF708) }
        public static var f6: SpecialKey { .init(rawValue: 0xF709) }
        public static var f7: SpecialKey { .init(rawValue: 0xF70A) }
        public static var f8: SpecialKey { .init(rawValue: 0xF70B) }
        public static var f9: SpecialKey { .init(rawValue: 0xF70C) }
        public static var f10: SpecialKey { .init(rawValue: 0xF70D) }
        public static var f11: SpecialKey { .init(rawValue: 0xF70E) }
        public static var f12: SpecialKey { .init(rawValue: 0xF70F) }
        public static var f13: SpecialKey { .init(rawValue: 0xF710) }
        public static var f14: SpecialKey { .init(rawValue: 0xF711) }
        public static var f15: SpecialKey { .init(rawValue: 0xF712) }
        public static var f16: SpecialKey { .init(rawValue: 0xF713) }
        public static var f17: SpecialKey { .init(rawValue: 0xF714) }
        public static var f18: SpecialKey { .init(rawValue: 0xF715) }
        public static var f19: SpecialKey { .init(rawValue: 0xF716) }
        public static var f20: SpecialKey { .init(rawValue: 0xF717) }
        public static var f21: SpecialKey { .init(rawValue: 0xF718) }
        public static var f22: SpecialKey { .init(rawValue: 0xF719) }
        public static var f23: SpecialKey { .init(rawValue: 0xF71A) }
        public static var f24: SpecialKey { .init(rawValue: 0xF71B) }
        public static var f25: SpecialKey { .init(rawValue: 0xF71C) }
        public static var f26: SpecialKey { .init(rawValue: 0xF71D) }
        public static var f27: SpecialKey { .init(rawValue: 0xF71E) }
        public static var f28: SpecialKey { .init(rawValue: 0xF71F) }
        public static var f29: SpecialKey { .init(rawValue: 0xF720) }
        public static var f30: SpecialKey { .init(rawValue: 0xF721) }
        public static var f31: SpecialKey { .init(rawValue: 0xF722) }
        public static var f32: SpecialKey { .init(rawValue: 0xF723) }
        public static var f33: SpecialKey { .init(rawValue: 0xF724) }
        public static var f34: SpecialKey { .init(rawValue: 0xF725) }
        public static var f35: SpecialKey { .init(rawValue: 0xF726) }
        public static var insert: SpecialKey { .init(rawValue: 0xF727) }
        public static var deleteForward: SpecialKey { .init(rawValue: 0xF728) }
        public static var home: SpecialKey { .init(rawValue: 0xF729) }
        public static var end: SpecialKey { .init(rawValue: 0xF72B) }
        public static var pageUp: SpecialKey { .init(rawValue: 0xF72C) }
        public static var pageDown: SpecialKey { .init(rawValue: 0xF72D) }
        public static var clearLine: SpecialKey { .init(rawValue: 0xF739) }
        public static var clearDisplay: SpecialKey { .init(rawValue: 0xF73A) }
        public static var help: SpecialKey { .init(rawValue: 0xF746) }
        public static var enter: SpecialKey { .init(rawValue: 0x03) }
        public static var backspace: SpecialKey { .init(rawValue: 0x08) }
        public static var tab: SpecialKey { .init(rawValue: 0x09) }
        public static var newline: SpecialKey { .init(rawValue: 0x0A) }
        public static var formFeed: SpecialKey { .init(rawValue: 0x0C) }
        public static var carriageReturn: SpecialKey { .init(rawValue: 0x0D) }
        public static var backTab: SpecialKey { .init(rawValue: 0x19) }
        public static var delete: SpecialKey { .init(rawValue: 0x7F) }
    }
    /// the key of a key event when it is one of the special keys
    public var specialKey: SpecialKey? {
        guard let c = charactersIgnoringModifiers?.unicodeScalars.first?.value else { return nil }
        switch c {
        case 0x03, 0x08, 0x09, 0x0A, 0x0C, 0x0D, 0x19, 0x7F, 0xF700...0xF8FF: return SpecialKey(rawValue: Int(c))
        default: return nil
        }
    }
}

extension AttributeScopes {
    public struct AppKitAttributes: AttributeScope {
        @frozen public enum BackgroundColorAttribute: AttributedStringKey { public typealias Value = NSColor; public static let name = "NSBackgroundColor" }
        @frozen public enum ForegroundColorAttribute: AttributedStringKey { public typealias Value = NSColor; public static let name = "NSColor" }
        @frozen public enum FontAttribute: AttributedStringKey { public typealias Value = NSFont; public static let name = "NSFont" }
    }
}

extension IndexPath {   // collection views' index paths: a section and an item in it
    public init(item: Int, section: Int) { self.init(indexes: [section, item]) }
    public var item: Int { get { self[1] } set { self[1] = newValue } }
    public var section: Int { get { self[0] } set { self[0] = newValue } }
}

extension CGRect {
    public func fill(using operation: NSCompositingOperation = NSGraphicsContext.current?.compositingOperation ?? .sourceOver) { NSRectFillUsingOperation(self, operation) }
    public func frame(withWidth width: CGFloat = 1.0, using operation: NSCompositingOperation = NSGraphicsContext.current?.compositingOperation ?? .sourceOver) { NSFrameRectWithWidthUsingOperation(self, width, operation) }
    public func clip() { NSRectClip(self) }
}

// what an Xcode color or image literal calls
extension NSColor: _ExpressibleByColorLiteral {
    @nonobjc public required convenience init(_colorLiteralRed red: Float, green: Float, blue: Float, alpha: Float) {
        self.init(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha))
    }
}
extension NSImage: _ExpressibleByImageLiteral {
    private convenience init!(failable name: String) { self.init(named: .init(name)) }
    @nonobjc public required convenience init(imageLiteralResourceName name: String) { self.init(failable: name) }
}
extension NSMenuItem { @nonobjc public static func sectionHeader(title: String) -> NSMenuItem { __sectionHeader(withTitle: title) } }
extension NSScreen {   // beside a notch: a PC's screen has none
    public var auxiliaryTopLeftArea: CGRect? { nil }
    public var auxiliaryTopRightArea: CGRect? { nil }
}

/// NSWindow.Level.floating + 1
public protocol _AppKitKitNumericRawRepresentable: RawRepresentable, Comparable where RawValue: Comparable & Numeric {}
extension _AppKitKitNumericRawRepresentable {
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    public static func + (lhs: Self, rhs: RawValue) -> Self { Self(rawValue: lhs.rawValue + rhs)! }
    public static func + (lhs: RawValue, rhs: Self) -> Self { Self(rawValue: lhs + rhs.rawValue)! }
    public static func - (lhs: Self, rhs: RawValue) -> Self { Self(rawValue: lhs.rawValue - rhs)! }
    public static func - (lhs: Self, rhs: Self) -> RawValue { lhs.rawValue - rhs.rawValue }
    public static func += (lhs: inout Self, rhs: RawValue) { lhs = lhs + rhs }
    public static func -= (lhs: inout Self, rhs: RawValue) { lhs = lhs - rhs }
}
extension NSWindow.Level: _AppKitKitNumericRawRepresentable {}
extension NSLayoutConstraint.Priority: _AppKitKitNumericRawRepresentable {}

// MARK: - property wrappers

public protocol NSViewInvalidating { func invalidate(view: NSView) }
extension NSView {
    public enum Invalidations {
        public struct Display: NSViewInvalidating { public init() {}; public func invalidate(view: NSView) { view.needsDisplay = true } }
        public struct Layout: NSViewInvalidating { public init() {}; public func invalidate(view: NSView) { view.needsLayout = true } }
        public struct Constraints: NSViewInvalidating { public init() {}; public func invalidate(view: NSView) { view.needsUpdateConstraints = true } }
        public struct IntrinsicContentSize: NSViewInvalidating { public init() {}; public func invalidate(view: NSView) { view.invalidateIntrinsicContentSize() } }
        public struct RestorableState: NSViewInvalidating { public init() {}; public func invalidate(view: NSView) {} }
        public struct Tuple<A: NSViewInvalidating, B: NSViewInvalidating>: NSViewInvalidating {
            let a: A, b: B
            public init(_ a: A, _ b: B) { self.a = a; self.b = b }
            public func invalidate(view: NSView) { a.invalidate(view: view); b.invalidate(view: view) }
        }
    }
    /// a property whose changes have the view drawn, or laid out, again
    @propertyWrapper public struct Invalidating<Value: Equatable, InvalidationType: NSViewInvalidating> {
        var value: Value, kind: InvalidationType
        public init(wrappedValue: Value, _ invalidation: InvalidationType) { value = wrappedValue; kind = invalidation }
        public init<A, B>(wrappedValue: Value, _ a: A, _ b: B) where InvalidationType == Invalidations.Tuple<A, B> { self.init(wrappedValue: wrappedValue, .init(a, b)) }
        @available(*, unavailable) public var wrappedValue: Value { get { fatalError() } set { fatalError() } }
        public static subscript<Owner: NSView>(_enclosingInstance o: Owner, wrapped w: ReferenceWritableKeyPath<Owner, Value>, storage s: ReferenceWritableKeyPath<Owner, Self>) -> Value {
            get { o[keyPath: s].value }
            set { let changed = o[keyPath: s].value != newValue; o[keyPath: s].value = newValue; if changed { o[keyPath: s].kind.invalidate(view: o) } }
        }
    }
}
extension NSViewController {
    /// a property that loads the controller's view when it is read
    @propertyWrapper public struct ViewLoading<Value> {
        var value: Value?
        public init() {}
        public init(wrappedValue: Value) { value = wrappedValue }
        @available(*, unavailable) public var wrappedValue: Value { get { fatalError() } set { fatalError() } }
        public static subscript<Owner: NSViewController>(_enclosingInstance o: Owner, wrapped w: ReferenceWritableKeyPath<Owner, Value>, storage s: ReferenceWritableKeyPath<Owner, Self>) -> Value {
            get { if o[keyPath: s].value == nil { _ = o.view }; return o[keyPath: s].value! }
            set { o[keyPath: s].value = newValue }
        }
    }
}
extension AttributeScopes.AppKitAttributes {
    public var foregroundColor: ForegroundColorAttribute { fatalError("only a name for a key path") }
    public var backgroundColor: BackgroundColorAttribute { fatalError("only a name for a key path") }
    public var font: FontAttribute { fatalError("only a name for a key path") }
}
extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.AppKitAttributes, T>) -> T { self[T.self] }
}
extension NSStoryboard {
    public func instantiateInitialController<Controller: NSViewController>(creator: ((NSCoder) -> Controller?)? = nil) -> Controller? { __instantiateInitialController(creator: creator.map { c in { c($0) } }) as? Controller }
    public func instantiateController<Controller: NSViewController>(identifier: NSStoryboardSceneIdentifier, creator: ((NSCoder) -> Controller?)? = nil) -> Controller { __instantiateController(withIdentifier: identifier, creator: creator.map { c in { c($0) } }) as! Controller }
}
extension NSView {
    /// a part of the view to lay things out in; a PC's windows have no round corners to keep clear of
    public struct LayoutRegion {
        public enum AdaptivityAxis: Sendable { case horizontal, vertical }
        let kind: Int
        public static func safeArea(cornerAdaptation: AdaptivityAxis? = nil) -> LayoutRegion { .init(kind: 0) }
        public static func margins(cornerAdaptation: AdaptivityAxis? = nil) -> LayoutRegion { .init(kind: 1) }
    }
    public func edgeInsets(for region: LayoutRegion) -> NSEdgeInsets { let s = safeAreaInsets, m: CGFloat = region.kind == 1 ? 8 : 0; return NSEdgeInsets(top: s.top + m, left: s.left + m, bottom: s.bottom + m, right: s.right + m) }
}
