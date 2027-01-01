// Apps and scenes, commands, the AppKit bridges (NSHostingView, NSHostingController, NSViewRepresentable) and the
// hosting view's presentation helpers (alerts, sheets, popovers, onAppear/onChange/onReceive bookkeeping).
import Foundation
import AppKit
import Combine
import os

// MARK: - scenes

public struct _SceneInputs {}
public struct _SceneOutputs {}
public protocol Scene {
    associatedtype Body: Scene
    @SceneBuilder @MainActor @preconcurrency var body: Self.Body { get }
    static func _makeScene(scene: _GraphValue<Self>, inputs: _SceneInputs) -> _SceneOutputs
}
extension Scene {
    public static func _makeScene(scene: _GraphValue<Self>, inputs: _SceneInputs) -> _SceneOutputs { _SceneOutputs() }
}
extension Never: Scene {}

/// what the app opens: windows, the settings window and menus
final class _MWSceneList {
    var windows: [_MWWindowScene] = []
    var settings: (() -> AnyView)?
    var menus: [_MWCommandMenu] = []
    var hiddenTitleBar = false
}
protocol _MWScene { func _mwCollect(_ l: _MWSceneList) }
func _mwCollectScene<S: Scene>(_ s: S, _ l: _MWSceneList) {
    if let p = s as? _MWScene { p._mwCollect(l); return }
    if S.Body.self == Never.self { return }
    _mwCollectScene(s.body, l)
}

@resultBuilder public struct SceneBuilder {
    public static func buildBlock() -> _EmptyScene { _EmptyScene() }
    public static func buildBlock<Content>(_ content: Content) -> Content where Content: Scene { content }
    @_alwaysEmitIntoClient public static func buildExpression<Content>(_ content: Content) -> Content where Content: Scene { content }
    @_alwaysEmitIntoClient public static func buildBlock<each Content>(_ content: repeat each Content) -> _TupleScene<(repeat each Content)> where repeat each Content: Scene {
        _TupleScene((repeat each content))
    }
}
@frozen public struct _EmptyScene: Scene, _MWScene {
    @inlinable public init() {}
    public typealias Body = Never
    public var body: Never { _primitive("_EmptyScene") }
    func _mwCollect(_ l: _MWSceneList) {}
}
@frozen public struct _TupleScene<T>: Scene, _MWScene {
    public var value: T
    public init(_ value: T) { self.value = value }
    public typealias Body = Never
    public var body: Never { _primitive("_TupleScene") }
    func _mwCollect(_ l: _MWSceneList) {
        for ch in Mirror(reflecting: value).children { if let s = ch.value as? any Scene { _mwCollectScene(s, l) } }
    }
}

public struct WindowGroup<Content>: Scene, _MWScene where Content: View {
    let title: String, content: () -> Content
    var id: String? = nil, type: Any.Type? = nil, make: ((AnyHashable?) -> AnyView)? = nil
    // (Apple's content closures do not escape: the content is built once, with the scene)
    public init(@ViewBuilder content: () -> Content) { self.init(title: "", content()) }
    @_disfavoredOverload public init(_ title: Text, @ViewBuilder content: () -> Content) { self.init(title: title._mwPlain, content()) }
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(title: Text(titleKey)._mwPlain, content()) }
    @_disfavoredOverload public init<S>(_ title: S, @ViewBuilder content: () -> Content) where S: StringProtocol { self.init(title: String(title), content()) }
    public init(id: String, @ViewBuilder content: () -> Content) { self.init(title: "", content(), id: id) }
    @_disfavoredOverload public init(_ title: Text, id: String, @ViewBuilder content: () -> Content) { self.init(title: title._mwPlain, content(), id: id) }
    public init(_ titleKey: LocalizedStringKey, id: String, @ViewBuilder content: () -> Content) { self.init(title: Text(titleKey)._mwPlain, content(), id: id) }
    @_disfavoredOverload public init<S>(_ title: S, id: String, @ViewBuilder content: () -> Content) where S: StringProtocol { self.init(title: String(title), content(), id: id) }
    init(title: String, _ c: Content, id: String? = nil) { self.title = title; content = { c }; self.id = id }
    /// (macOS 14.5: what apps compiled against it call when the OS is new enough; the content is built per window)
    @usableFromInline internal init(id: String? = nil, title: Text? = nil, @ViewBuilder lazyContent: @escaping () -> Content) {
        self.title = title?._mwPlain ?? ""; content = lazyContent; self.id = id
    }
    public typealias Body = Never
    public var body: Never { _primitive("WindowGroup") }
    func _mwCollect(_ l: _MWSceneList) { let c = content; l.windows.append(_MWWindowScene(title: title, id: id, type: type, make: make ?? { _ in AnyView(c()) })) }
}

public struct Settings<Content>: Scene, _MWScene where Content: View {
    let content: () -> Content
    public init(@ViewBuilder content: () -> Content) { let c = content(); self.content = { c } }
    public typealias Body = Never
    public var body: Never { _primitive("Settings") }
    func _mwCollect(_ l: _MWSceneList) { let c = content; l.settings = { AnyView(c()) } }
}

public struct MenuBarExtra<Label, Content>: Scene, _MWScene where Label: View, Content: View {
    let title: String, image: String?, content: () -> Content
    var isInserted: Binding<Bool>? = nil, label: AnyView? = nil
    public typealias Body = Never
    public var body: Never { _primitive("MenuBarExtra") }
    func _mwCollect(_ l: _MWSceneList) {
        if let b = isInserted, !b.wrappedValue { return }   // the item is only inserted while the binding is true
        let item = NSStatusBar.system.statusItem(withLength: -1)
        if let l = label {   // ponytail: a picture of it, as it is when the app starts
            let i = MainActor.assumeIsolated { ImageRenderer(content: l).nsImage }; i?.isTemplate = true; item.button?.image = i
        } else if let i = image { item.button?.image = NSImage(systemSymbolName: i, accessibilityDescription: title) } else { item.button?.title = title }
        let c = content
        let target = _MWMenuTarget {
            guard let b = item.button else { return }
            let key = "menubarextra\(ObjectIdentifier(item))"
            if let p = _MWPopoverWindow.open[key]?.popover, p.isShown { p.close() } else { _MWPopoverWindow.show(key: key, b.bounds, of: b) { AnyView(c()) } }
        }
        _mwKeepAlive.append(target)
        item.button?.target = target
        item.button?.action = #selector(_MWMenuTarget.fire(_:))
        _mwKeepAlive.append(item)
    }
}
extension MenuBarExtra {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { title = ""; image = nil; let c = content(); self.content = { c }; self.label = AnyView(label()) }
    public init(isInserted: Binding<Bool>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.init(content: content, label: label); self.isInserted = isInserted }
}
extension MenuBarExtra where Label == Text {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) { title = Text(titleKey)._mwPlain; image = systemImage; let c = content(); self.content = { c } }
    public init<S>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) where S: StringProtocol { self.title = String(title); image = systemImage; let c = content(); self.content = { c } }
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { title = Text(titleKey)._mwPlain; image = nil; let c = content(); self.content = { c } }
    public init(_ titleKey: LocalizedStringKey, isInserted: Binding<Bool>, @ViewBuilder content: () -> Content) { title = Text(titleKey)._mwPlain; image = nil; let c = content(); self.content = { c }; self.isInserted = isInserted }
    public init(_ titleKey: LocalizedStringKey, systemImage: String, isInserted: Binding<Bool>, @ViewBuilder content: () -> Content) { title = Text(titleKey)._mwPlain; image = systemImage; let c = content(); self.content = { c }; self.isInserted = isInserted }
    public init<S>(_ title: S, isInserted: Binding<Bool>, @ViewBuilder content: () -> Content) where S: StringProtocol { self.title = String(title); image = nil; let c = content(); self.content = { c }; self.isInserted = isInserted }
    public init<S>(_ title: S, systemImage: String, isInserted: Binding<Bool>, @ViewBuilder content: () -> Content) where S: StringProtocol { self.title = String(title); image = systemImage; let c = content(); self.content = { c }; self.isInserted = isInserted }
}
nonisolated(unsafe) var _mwKeepAlive: [AnyObject] = []

public protocol WindowStyle {}
public struct DefaultWindowStyle: WindowStyle { public init() {} }
public struct HiddenTitleBarWindowStyle: WindowStyle { public init() {} }
public struct TitleBarWindowStyle: WindowStyle { public init() {} }
extension WindowStyle where Self == HiddenTitleBarWindowStyle { public static var hiddenTitleBar: HiddenTitleBarWindowStyle { HiddenTitleBarWindowStyle() } }

struct _MWModifiedScene<Content: Scene>: Scene, _MWScene {
    let content: Content
    let apply: (_MWSceneList) -> Void
    typealias Body = Never
    var body: Never { _primitive("scene") }
    func _mwCollect(_ l: _MWSceneList) {   // (it changes only the windows of its own scenes)
        let before = l.windows; l.windows = []
        _mwCollectScene(content, l); apply(l)
        l.windows = before + l.windows
    }
}
extension Scene {
    public func windowStyle<S>(_ style: S) -> some Scene where S: WindowStyle {
        _MWModifiedScene(content: self) { $0.hiddenTitleBar = style is HiddenTitleBarWindowStyle }
    }
    public func commands<Content>(@CommandsBuilder content: () -> Content) -> some Scene where Content: Commands {
        let c = content()
        return _MWModifiedScene(content: self) { l in var r = _ResolvedCommands(); c._resolve(into: &r); l.menus += r.menus }
    }
    public func defaultSize(width: CGFloat, height: CGFloat) -> some Scene { _MWModifiedScene(content: self) { for w in $0.windows { w.size = CGSize(width: width, height: height) } } }
    public func windowResizability(_ r: WindowResizability) -> some Scene { self }
}
public struct WindowResizability: Sendable {
    public static let automatic = WindowResizability(), contentSize = WindowResizability(), contentMinSize = WindowResizability()
}

// MARK: - commands

public struct _CommandsInputs {}
public struct _CommandsOutputs {}
final class _MWCommandMenu {
    let title: String, items: () -> AnyView, standard: Bool
    init(_ t: String, standard: Bool = false, _ i: @escaping () -> AnyView) { title = t; items = i; self.standard = standard }
}
public struct _ResolvedCommands {
    var menus: [_MWCommandMenu] = []
}
public protocol Commands {
    associatedtype Body: Commands
    @CommandsBuilder var body: Self.Body { get }
    static func _makeCommands(content: _GraphValue<Self>, inputs: _CommandsInputs) -> _CommandsOutputs
    func _resolve(into resolved: inout _ResolvedCommands)
}
extension Commands {
    public static func _makeCommands(content: _GraphValue<Self>, inputs: _CommandsInputs) -> _CommandsOutputs { _CommandsOutputs() }
    public func _resolve(into resolved: inout _ResolvedCommands) {
        if Body.self != Never.self { body._resolve(into: &resolved) }
    }
}
extension Never: Commands {}
@resultBuilder public struct CommandsBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<Content>(_ content: Content) -> Content where Content: Commands { content }
    @_alwaysEmitIntoClient public static func buildBlock() -> EmptyCommands { EmptyCommands() }
    @_alwaysEmitIntoClient public static func buildBlock<C>(_ content: C) -> C where C: Commands { content }
    @_alwaysEmitIntoClient public static func buildBlock<each C>(_ c: repeat each C) -> some Commands where repeat each C: Commands {
        TupleCommandContent((repeat each c))
    }
}
@usableFromInline internal struct TupleCommandContent<T>: Commands {
    let value: T
    @usableFromInline internal init(_ value: T) { self.value = value }
    @usableFromInline internal typealias Body = Never
    @usableFromInline internal var body: Never { _primitive("commands") }
    @usableFromInline internal func _resolve(into r: inout _ResolvedCommands) {
        for ch in Mirror(reflecting: value).children { (ch.value as? any Commands)?._resolve(into: &r) }
    }
}
public struct EmptyCommands: Commands {
    public init() {}
    public typealias Body = Never
    public var body: Never { _primitive("EmptyCommands") }
    public func _resolve(into resolved: inout _ResolvedCommands) {}
}
public struct CommandMenu<Content>: Commands where Content: View {
    let name: String, content: () -> Content
    public init(_ name: Text, @ViewBuilder content: () -> Content) { self.name = name._mwPlain; let c = content(); self.content = { c } }
    public init(_ nameKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(Text(nameKey), content: content) }
    public init<S>(_ name: S, @ViewBuilder content: () -> Content) where S: StringProtocol { self.init(Text(name), content: content) }
    public typealias Body = Never
    public var body: Never { _primitive("CommandMenu") }
    public func _resolve(into r: inout _ResolvedCommands) { let c = content; r.menus.append(_MWCommandMenu(name) { AnyView(c()) }) }
}
public struct CommandGroupPlacement {
    let name: String
    public static let appInfo = CommandGroupPlacement(name: "appInfo"), appSettings = CommandGroupPlacement(name: "appSettings")
    public static let systemServices = CommandGroupPlacement(name: "systemServices"), appVisibility = CommandGroupPlacement(name: "appVisibility")
    public static let appTermination = CommandGroupPlacement(name: "appTermination"), newItem = CommandGroupPlacement(name: "newItem")
    public static let saveItem = CommandGroupPlacement(name: "saveItem"), importExport = CommandGroupPlacement(name: "importExport")
    public static let printItem = CommandGroupPlacement(name: "printItem"), undoRedo = CommandGroupPlacement(name: "undoRedo")
    public static let pasteboard = CommandGroupPlacement(name: "pasteboard"), textEditing = CommandGroupPlacement(name: "textEditing")
    public static let textFormatting = CommandGroupPlacement(name: "textFormatting"), toolbar = CommandGroupPlacement(name: "toolbar")
    public static let sidebar = CommandGroupPlacement(name: "sidebar"), windowSize = CommandGroupPlacement(name: "windowSize")
    public static let windowArrangement = CommandGroupPlacement(name: "windowArrangement"), help = CommandGroupPlacement(name: "help")
}
public struct CommandGroup<Content>: Commands where Content: View {
    let content: () -> Content, place: String
    public init(before group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) { let c = addition(); content = { c }; place = group.name }
    public init(after group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) { let c = addition(); content = { c }; place = group.name }
    public init(replacing group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) { let c = addition(); content = { c }; place = group.name }
    public typealias Body = Never
    public var body: Never { _primitive("CommandGroup") }
    /// in the menu a Mac has it in (ponytail: at its end: the standard items around it are not there to be before or after of)
    public func _resolve(into r: inout _ResolvedCommands) {
        let menu: String
        switch place {
        case "appInfo", "appSettings", "systemServices", "appVisibility", "appTermination": menu = ""
        case "newItem", "saveItem", "importExport", "printItem": menu = "File"
        case "undoRedo", "pasteboard", "textEditing": menu = "Edit"
        case "textFormatting": menu = "Format"
        case "toolbar", "sidebar": menu = "View"
        case "help": menu = "Help"
        default: menu = "Window"
        }
        let c = content; r.menus.append(_MWCommandMenu(menu, standard: true) { AnyView(c()) })
    }
}
public struct SidebarCommands: Commands { public init() {}; public typealias Body = Never; public var body: Never { _primitive("SidebarCommands") }; public func _resolve(into r: inout _ResolvedCommands) {} }
public struct TextEditingCommands: Commands { public init() {}; public typealias Body = Never; public var body: Never { _primitive("TextEditingCommands") }; public func _resolve(into r: inout _ResolvedCommands) {} }

// MARK: - App

public protocol App {
    associatedtype Body: Scene
    @SceneBuilder @MainActor @preconcurrency var body: Self.Body { get }
    @MainActor @preconcurrency init()
}
nonisolated(unsafe) var _mwAppDelegate: NSObject?
extension App {
    @MainActor @preconcurrency public static func main() {
        let nsApp = NSApplication.shared
        let app = Self()
        if let d = _mwAppDelegate as? NSApplicationDelegate { nsApp.delegate = d }
        let scenes = _MWSceneList()
        _mwCollectScene(app.body, scenes)
        _mwScenes = scenes.windows
        _mwInstallMenus(scenes)
        var token: NSObjectProtocol?
        token = NotificationCenter.default.addObserver(forName: NSNotification.Name("NSApplicationDidFinishLaunchingNotification"), object: nil, queue: nil) { _ in
            if let t = token { NotificationCenter.default.removeObserver(t) }
            // the first scene's window; the others wait for openWindow, and so does a Window of an app that lives in the menu bar
            let agent = Bundle.main.object(forInfoDictionaryKey: "LSUIElement").map { "\($0)" == "1" || "\($0)" == "true" } ?? false
            if let w = scenes.windows.first(where: { $0.type == nil }), !(agent && w.single) { w.show() }
        }
        _mwKeepAlive.append(scenes)
        nsApp.run()
    }
}
@discardableResult func _mwOpenWindow(_ title: String, size wanted: CGSize? = nil, _ v: AnyView) -> NSWindow {
    weak var window: NSWindow?
    var env = EnvironmentValues()._mwPresented { window?.close() }
    env.dismissWindow = DismissWindowAction { window?.close() }
    let host = NSHostingView(rootView: v, environment: env)
    let fit = host.fittingSize, size = CGSize(width: max(fit.width, wanted?.width ?? 0), height: max(fit.height, wanted?.height ?? 0))
    let w: NSWindow = NSWindow(contentRect: NSRect(x: 200, y: 200, width: max(size.width, 200), height: max(size.height, 100)),
                     styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    window = w
    w.title = title.isEmpty ? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "") : title
    w.contentView = host
    if let h = _mwFindHost(host) { _mwApplyTitle(h) }   // (its first update had no window yet)
    w.center()
    w.makeKeyAndOrderFront(nil)
    _mwKeepAlive.append(w)
    return w
}
func _mwInstallMenus(_ s: _MWSceneList) {
    guard !s.menus.isEmpty || s.settings != nil else { return }
    let main = NSApplication.shared.mainMenu ?? NSMenu(title: "")
    if let settings = s.settings {
        _mwSettings = settings
        let t = _MWMenuTarget { _mwOpenSettings() }
        _mwKeepAlive.append(t)
        let it: NSMenuItem = NSMenuItem(title: "Settings…", action: #selector(_MWMenuTarget.fire(_:)), keyEquivalent: ",")
        it.target = t
        if let app = main.items.first?.submenu { app.insertItem(it, at: min(2, app.numberOfItems)) } else {
            let appItem: NSMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: ""); appItem.submenu = NSMenu(title: ""); appItem.submenu?.addItem(it); main.addItem(appItem)
        }
    }
    let rank = ["": 0, "File": 1, "Edit": 2, "Format": 3, "View": 4, "Window": 6, "Help": 7]
    for (_, m) in s.menus.enumerated().sorted(by: { a, b in
        let x = a.element.standard ? rank[a.element.title]! : 5, y = b.element.standard ? rank[b.element.title]! : 5
        return x == y ? a.offset < b.offset : x < y
    }) {
        let host = NSHostingView(rootView: m.items())
        let old = !m.standard ? nil : m.title.isEmpty ? main.items.first?.submenu : main.items.first { $0.title == m.title }?.submenu
        let menu: NSMenu = old ?? {
            let it: NSMenuItem = NSMenuItem(title: m.title, action: nil, keyEquivalent: ""), sub = NSMenu(title: m.title)
            it.submenu = sub; if m.title.isEmpty { main.insertItem(it, at: 0) } else { main.addItem(it) }
            return sub
        }()
        var shown: [NSMenuItem] = []
        let fill = { [weak host] in   // again after each change of what the items read (their state, disabled or not)
            guard let host = host else { return }
            var at = shown.first.map { menu.index(of: $0) } ?? menu.numberOfItems
            for i in shown { menu.removeItem(i) }
            let made = _mwMenu(host.host.root.map { [$0] } ?? []); shown = made.items
            if at > 0, !shown.isEmpty { shown.insert(.separator(), at: 0) }
            for i in made.items { made.removeItem(i) }
            for i in shown { menu.insertItem(i, at: at); at += 1 }
        }
        fill()
        host.host.onUpdate = fill
        _mwKeepAlive.append(host)
    }
    NSApplication.shared.mainMenu = main
}

@propertyWrapper public struct NSApplicationDelegateAdaptor<DelegateType>: DynamicProperty where DelegateType: NSObject, DelegateType: NSApplicationDelegate {
    public var wrappedValue: DelegateType { _mwAppDelegate as! DelegateType }
    public init(_ delegateType: DelegateType.Type = DelegateType.self) {
        if _mwAppDelegate == nil { _mwAppDelegate = delegateType.init() }
    }

}


// MARK: - logging (apps' inlined SwiftUI code warns through it)

@usableFromInline enum Log {
    @usableFromInline static var runtimeIssuesLog: OSLog { OSLog(subsystem: "com.apple.SwiftUI", category: "RuntimeIssues") }
}

// MARK: - hosting

public struct NSHostingSizingOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let minSize = NSHostingSizingOptions(rawValue: 1), intrinsicContentSize = NSHostingSizingOptions(rawValue: 2), maxSize = NSHostingSizingOptions(rawValue: 4)
    public static let preferredContentSize = NSHostingSizingOptions(rawValue: 8)
    public static let standardBounds: NSHostingSizingOptions = [.minSize, .intrinsicContentSize, .maxSize]
}
@MainActor @preconcurrency open class NSHostingView<Content>: NSView where Content: View {
    let host: _MWHostView
    private var _rootView: Content
    public var rootView: Content {
        get { _rootView }
        set { _rootView = newValue; host.update() }
    }
    public required init(rootView: Content) {
        _rootView = rootView
        host = _MWHostView(frame: .zero)
        super.init(frame: .zero)
        _mwSetUp()
    }
    /// a view presented by another (sheet, popover): it sees its presenter's environment
    init(rootView: Content, environment: EnvironmentValues) {
        _rootView = rootView
        host = _MWHostView(frame: .zero)
        host.environment = environment
        super.init(frame: .zero)
        _mwSetUp()
    }
    open var safeAreaRegions: SafeAreaRegions = .all   // (a PC's windows have no areas to keep clear of)
    public init?(coder: NSCoder, rootView: Content) {
        _rootView = rootView
        host = _MWHostView(frame: .zero)
        super.init(coder: coder)
        _mwSetUp()
    }
    private func _mwSetUp() {
        host.resolveRoot = { [weak self] c in self.map { _mwResolve($0._rootView, c) } ?? [] }   /* the host can outlive it (a pending update) */
        host.autoresizingMask = NSAutoresizingMaskOptions(rawValue: 18)
        addSubview(host)
        host.update()
        let s = host.idealSize
        setFrameSize(NSSize(width: ceil(s.width), height: ceil(s.height)))
        host.frame = bounds
        host.onSizeChange = { [weak self] _ in self?.invalidateIntrinsicContentSize() }
        if ProcessInfo.processInfo.environment["SCION_SWIFTUI_DUMP"] != nil, let r = host.root { print(_mwDump(r), terminator: "") }
    }
    open override var isFlipped: Bool { true }
    open override var intrinsicContentSize: NSSize { sizingOptions.contains(.intrinsicContentSize) ? host.idealSize : NSSize(width: -1, height: -1) }
    open var sizingOptions: NSHostingSizingOptions = .standardBounds { didSet { invalidateIntrinsicContentSize() } }
    open override var fittingSize: NSSize { host.idealSize }
    @objc func _mwMost() -> NSSize { sizingOptions.contains(.maxSize) ? host.sizeThatFits(CGSize(width: 1e6, height: 1e6)) : NSSize(width: 1e6, height: 1e6) }   // asked by a split view
    open override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); host.frame = bounds }
    public func sizeThatFits(in size: CGSize) -> CGSize { host.sizeThatFits(size) }
}

@MainActor @preconcurrency open class NSHostingController<Content>: NSViewController where Content: View {
    let hosting: NSHostingView<Content>
    open var safeAreaRegions: SafeAreaRegions { get { hosting.safeAreaRegions } set { hosting.safeAreaRegions = newValue } }
    open var sizingOptions: NSHostingSizingOptions { get { hosting.sizingOptions } set { hosting.sizingOptions = newValue } }
    public var rootView: Content {
        get { hosting.rootView }
        set { hosting.rootView = newValue; preferredContentSize = hosting.fittingSize }
    }
    public init(rootView: Content) {
        hosting = NSHostingView(rootView: rootView)
        super.init(nibName: nil, bundle: nil)
        view = hosting
        preferredContentSize = hosting.fittingSize
        hosting.host.onSizeChange = { [weak self] s in
            self?.hosting.invalidateIntrinsicContentSize()
            self?.preferredContentSize = s
        }
    }
    public init?(coder: NSCoder, rootView: Content) {   // (a storyboard's: nothing of the archive is used)
        hosting = NSHostingView(rootView: rootView)
        super.init(nibName: nil, bundle: nil)
        view = hosting
        preferredContentSize = hosting.fittingSize
    }
    public func sizeThatFits(in size: CGSize) -> CGSize { hosting.sizeThatFits(in: size) }
}

// MARK: - AppKit views inside SwiftUI

public enum _IdentifiedViewTree {
    case empty
}
public struct NSViewRepresentableContext<Representable> where Representable: NSViewRepresentable {
    public let coordinator: Representable.Coordinator
    public var transaction: Transaction
    public var environment: EnvironmentValues
}
public protocol NSViewRepresentable: View where Self.Body == Never {
    associatedtype NSViewType: NSView
    associatedtype Coordinator = Void
    typealias Context = NSViewRepresentableContext<Self>
    @MainActor @preconcurrency func makeNSView(context: Self.Context) -> Self.NSViewType
    @MainActor @preconcurrency func updateNSView(_ nsView: Self.NSViewType, context: Self.Context)
    @MainActor @preconcurrency static func dismantleNSView(_ nsView: Self.NSViewType, coordinator: Self.Coordinator)
    @MainActor @preconcurrency func makeCoordinator() -> Self.Coordinator
    func _identifiedViewTree(in nsView: Self.NSViewType) -> _IdentifiedViewTree
    func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, nsView: Self.NSViewType)
    func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for nsView: Self.NSViewType)
    static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs)
    @MainActor @preconcurrency func sizeThatFits(_ proposal: ProposedViewSize, nsView: Self.NSViewType, context: Self.Context) -> CGSize?
    static func _layoutOptions(_ provider: Self.NSViewType) -> _PlatformViewRepresentableLayoutOptions
    static var _invalidatesSizeOnConstraintChanges: Bool { get }
}
extension NSViewRepresentable {
    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: Self.NSViewType, context: Self.Context) -> CGSize? { nil }
    public static func _layoutOptions(_ provider: Self.NSViewType) -> _PlatformViewRepresentableLayoutOptions { [] }
    public static var _invalidatesSizeOnConstraintChanges: Bool { true }
    public static func dismantleNSView(_ nsView: Self.NSViewType, coordinator: Self.Coordinator) {}
    public func _identifiedViewTree(in nsView: Self.NSViewType) -> _IdentifiedViewTree { .empty }
    public func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, nsView: Self.NSViewType) {}
    public func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for nsView: Self.NSViewType) {}
    public static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs) {}
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _ViewOutputs() }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _ViewListOutputs() }
    public var body: Never { _primitive("NSViewRepresentable") }
}
extension NSViewRepresentable where Self.Coordinator == () {
    public func makeCoordinator() -> Self.Coordinator { () }
}
func _mwRepresent<R: NSViewRepresentable>(_ r: R, _ c: _MWContext) -> [_MWNode] {
    var rep = r
    _mwBindProperties(&rep, c)
    let coordKey = c.path + "#coordinator"
    let coordinator: R.Coordinator
    if let co = c.host.store[coordKey] as? R.Coordinator { coordinator = co } else { coordinator = rep.makeCoordinator(); c.host.store[coordKey] = coordinator }
    let ctx = NSViewRepresentableContext<R>(coordinator: coordinator, transaction: Transaction(), environment: c.env)
    let v = c.host.embeddedView(c.path) { rep.makeNSView(context: ctx) }
    rep.updateNSView(v, context: ctx)
    let n = _MWAppKitNode(v)
    n.sizer = { p in
        if let s = rep.sizeThatFits(ProposedViewSize(width: p.width, height: p.height), nsView: v, context: ctx) { return s }
        let ic = v.intrinsicContentSize
        var s = CGSize(width: ic.width > 0 ? ic.width : _mwFinite(p.width, 10), height: ic.height > 0 ? ic.height : _mwFinite(p.height, 10))
        rep._overrideSizeThatFits(&s, in: _ProposedSize(width: p.width, height: p.height), nsView: v)
        return s
    }
    return [n]
}

public struct NSViewControllerRepresentableContext<Representable> where Representable: NSViewControllerRepresentable {
    public let coordinator: Representable.Coordinator
    public var transaction: Transaction
    public var environment: EnvironmentValues
}
public protocol NSViewControllerRepresentable: View where Self.Body == Never {
    associatedtype NSViewControllerType: NSViewController
    associatedtype Coordinator = Void
    typealias Context = NSViewControllerRepresentableContext<Self>
    func makeNSViewController(context: Self.Context) -> Self.NSViewControllerType
    func updateNSViewController(_ nsViewController: Self.NSViewControllerType, context: Self.Context)
    static func dismantleNSViewController(_ nsViewController: Self.NSViewControllerType, coordinator: Self.Coordinator)
    func makeCoordinator() -> Self.Coordinator
    func _identifiedViewTree(in nsViewController: Self.NSViewControllerType) -> _IdentifiedViewTree
    @MainActor @preconcurrency func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: Self.NSViewControllerType, context: Self.Context) -> CGSize?
    static func _layoutOptions(_ provider: Self.NSViewControllerType) -> _PlatformViewRepresentableLayoutOptions
    static var _invalidatesSizeOnConstraintChanges: Bool { get }
}
extension NSViewControllerRepresentable {
    public func _identifiedViewTree(in nsViewController: Self.NSViewControllerType) -> _IdentifiedViewTree { .empty }
    public func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: Self.NSViewControllerType, context: Self.Context) -> CGSize? { nil }
    public static func _layoutOptions(_ provider: Self.NSViewControllerType) -> _PlatformViewRepresentableLayoutOptions { [] }
    public static var _invalidatesSizeOnConstraintChanges: Bool { true }
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _ViewOutputs() }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _ViewListOutputs() }
    public static func dismantleNSViewController(_ nsViewController: Self.NSViewControllerType, coordinator: Self.Coordinator) {}
    public var body: Never { _primitive("NSViewControllerRepresentable") }
}
extension NSViewControllerRepresentable where Self.Coordinator == () {
    public func makeCoordinator() -> Self.Coordinator { () }
}
func _mwRepresentController<R: NSViewControllerRepresentable>(_ r: R, _ c: _MWContext) -> [_MWNode] {
    let coordKey = c.path + "#coordinator", vcKey = c.path + "#vc"
    let coordinator: R.Coordinator
    if let co = c.host.store[coordKey] as? R.Coordinator { coordinator = co } else { coordinator = r.makeCoordinator(); c.host.store[coordKey] = coordinator }
    let ctx = NSViewControllerRepresentableContext<R>(coordinator: coordinator, transaction: Transaction(), environment: c.env)
    let vc: R.NSViewControllerType
    if let v = c.host.store[vcKey] as? R.NSViewControllerType { vc = v } else { vc = r.makeNSViewController(context: ctx); c.host.store[vcKey] = vc }
    r.updateNSViewController(vc, context: ctx)
    return [_MWAppKitNode(c.host.embeddedView(c.path) { vc.view })]
}

// MARK: - the host's bookkeeping for modifiers

extension _MWHostView {
    nonisolated(unsafe) static var current: _MWHostView?
    /// a view in the tree: `action` when it comes, `gone` when an update leaves it out
    func appeared(_ path: String, _ action: @escaping () -> Void, gone: (() -> Void)? = nil) {
        seen.insert(path)
        let new = present[path] == nil
        present[path] = .some(gone)
        if new { DispatchQueue.main.async(execute: action) }
    }
    /// a task that lives as long as its view, and starts again when its id changes
    func task(_ path: String, _ start: @escaping () -> Task<Void, Never>) { appeared(path, { [weak self] in self?.restart(path, start) }, gone: { [weak self] in self?.tasks.removeValue(forKey: path)?.cancel() }) }
    func restart(_ path: String, _ start: () -> Task<Void, Never>) { tasks[path]?.cancel(); tasks[path] = present[path] == nil ? nil : start() }
    func sweep() {
        for (path, gone) in present where !seen.contains(path) { present[path] = nil; if let g = gone { DispatchQueue.main.async(execute: g) } }
    }
    func changed<V: Equatable>(_ path: String, _ value: V, _ action: @escaping (V) -> Void) {
        let k = path + "#changed"
        if let old = store[k] as? V, old != value { DispatchQueue.main.async { action(value) } }
        store[k] = value
    }
    func subscribe<P: Publisher>(_ path: String, _ p: P, _ action: @escaping (P.Output) -> Void) where P.Failure == Never {
        let k = path + "#sub"
        if let box = store[k] as? _MWActionBox<P.Output> { box.action = action; return }
        let box = _MWActionBox(action)
        box.cancellable = p.sink { [weak box] v in box?.action(v) }
        store[k] = box
    }
    func presentOnce(_ path: String, _ f: @escaping () -> Void) {
        let k = path + "#presented"
        guard store[k] == nil else { return }
        store[k] = true
        DispatchQueue.main.async(execute: f)
    }
    func dismissed(_ path: String) { store[path + "#presented"] = nil }
    func sheet(_ path: String, _ shown: Binding<Bool>, _ onDismiss: (() -> Void)?, env: EnvironmentValues, _ content: @escaping () -> AnyView) {
        let k = path + "#sheet"
        if shown.wrappedValue {
            if let w = store[k] as? NSWindow { (w.contentView as? NSHostingView<AnyView>)?.rootView = content(); return }
            guard let parent = window else { return }
            let host = NSHostingView(rootView: content(), environment: env._mwPresented { shown.wrappedValue = false })
            let s = host.fittingSize
            let w: NSWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: max(s.width, 200), height: max(s.height, 80)), styleMask: [.titled], backing: .buffered, defer: false)
            w.contentView = host
            store[k] = w
            DispatchQueue.main.async { parent.beginSheet(w, completionHandler: nil) }
        } else if let w = store[k] as? NSWindow {
            store[k] = nil
            window?.endSheet(w)
            w.orderOut(nil)
            onDismiss?()
        }
    }
    func popover(_ path: String, _ shown: Binding<Bool>, anchor: _MWNode, env: EnvironmentValues, _ content: @escaping () -> AnyView) {
        let k = path + "#popover"
        if shown.wrappedValue {
            guard store[k] == nil else { _MWPopoverWindow.update(key: k, content); return }
            store[k] = true
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.window != nil else { return }
                let close = { shown.wrappedValue = false }
                _MWPopoverWindow.show(key: k, anchor.frame, of: self, env: env._mwPresented(close), onClose: close, content)
            }
        } else if store[k] != nil {
            store[k] = nil
            _MWPopoverWindow.close(key: k)
        }
    }
}
final class _MWActionBox<T> {
    var action: (T) -> Void
    var cancellable: AnyCancellable?
    init(_ a: @escaping (T) -> Void) { action = a }
}

/// SwiftUI popovers and MenuBarExtra's window
final class _MWPopoverWindow: NSObject, NSPopoverDelegate {
    nonisolated(unsafe) static var open: [String: _MWPopoverWindow] = [:]
    let popover = NSPopover(), key: String, onClose: (() -> Void)?
    init(key: String, onClose: (() -> Void)?) { self.key = key; self.onClose = onClose }
    static func show(key: String, _ r: CGRect, of v: NSView, env: EnvironmentValues? = nil, onClose: (() -> Void)? = nil, _ content: () -> AnyView) {
        let host = NSHostingView(rootView: framed(content()), environment: env ?? EnvironmentValues()._mwPresented { close(key: key) })
        let p = _MWPopoverWindow(key: key, onClose: onClose), c = NSViewController()
        c.view = host
        p.popover.contentViewController = c; p.popover.contentSize = host.fittingSize; p.popover.behavior = .transient; p.popover.delegate = p
        open[key] = p
        p.popover.showRelative(to: r, of: v, preferredEdge: NSMinYEdge)
    }
    static func framed(_ v: AnyView) -> AnyView { AnyView(v.padding(10).background(Color(nsColor: .windowBackgroundColor))) }
    static func update(key: String, _ content: () -> AnyView) {
        guard let p = open[key]?.popover, let h = p.contentViewController?.view as? NSHostingView<AnyView> else { return }
        h.rootView = framed(content())
    }
    static func close(key: String) { open[key]?.popover.close() }
    func popoverDidClose(_ n: Notification) { if Self.open[key] === self { Self.open[key] = nil }; onClose?() }
}
