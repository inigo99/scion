// UniformTypeIdentifiers (macOS 11): UTType, a file or data type by its identifier, over the table of types that Foundation keeps
// (src/foundation/uti.m), with the ones the program's own Info.plist declares.
import Foundation

public struct UTType: Hashable, @unchecked Sendable, Codable, CustomStringConvertible, CustomDebugStringConvertible {
    let ref: _UTTypeReference
    init(ref: _UTTypeReference) { self.ref = ref }
    init(id: String) { ref = ._exported(identifier: id) }
    public var identifier: String { ref.identifier }
    public var preferredFilenameExtension: String? { ref.preferredFilenameExtension }
    public var preferredMIMEType: String? { ref.preferredMIMEType }
    public var localizedDescription: String? { ref.localizedDescription }
    public var version: Int? { ref.version?.intValue }
    public var referenceURL: URL? { nil }
    public var tags: [UTTagClass: [String]] { Dictionary(uniqueKeysWithValues: ref.tags.map { (UTTagClass(rawValue: $0.key), $0.value) }) }
    public init?(_ identifier: String) { guard let r = _UTTypeReference._make(identifier: identifier) as _UTTypeReference? else { return nil }; ref = r }
    public init(exportedAs identifier: String, conformingTo parentType: UTType? = nil) { ref = ._exported(identifier: identifier, conformingTo: parentType?.ref) }
    public init(importedAs identifier: String, conformingTo parentType: UTType? = nil) { ref = ._exported(identifier: identifier, conformingTo: parentType?.ref) }
    public init?(filenameExtension: String, conformingTo supertype: UTType = .data) { self.init(tag: filenameExtension, tagClass: .filenameExtension, conformingTo: supertype) }
    public init?(mimeType: String, conformingTo supertype: UTType = .data) { self.init(tag: mimeType, tagClass: .mimeType, conformingTo: supertype) }
    public init?(tag: String, tagClass: UTTagClass, conformingTo supertype: UTType?) { guard let r = _UTTypeReference._make(tag: tag, tagClass: tagClass.rawValue, conformingTo: supertype?.ref) else { return nil }; ref = r }
    public static func types(tag: String, tagClass: UTTagClass, conformingTo supertype: UTType?) -> [UTType] { _UTTypeReference._all(tag: tag, tagClass: tagClass.rawValue, conformingTo: supertype?.ref).map(UTType.init(ref:)) }
    public var supertypes: Set<UTType> { Set(ref.supertypes.map(UTType.init(ref:))) }
    public func conforms(to type: UTType) -> Bool { ref.conforms(to: type.ref) }
    public func isSupertype(of type: UTType) -> Bool { self != type && type.conforms(to: self) }
    public func isSubtype(of type: UTType) -> Bool { self != type && conforms(to: type) }
    public var isDeclared: Bool { ref.isDeclared }
    public var isDynamic: Bool { ref.isDynamic }
    public var isPublic: Bool { ref.isPublicType }
    public var description: String { identifier }
    public var debugDescription: String { "\(identifier) (\(isDynamic ? "dynamic" : isDeclared ? "declared" : "not declared"))" }
    public func hash(into h: inout Hasher) { h.combine(identifier) }
    public static func == (a: UTType, b: UTType) -> Bool { a.identifier == b.identifier }
    enum CodingKeys: String, CodingKey { case identifier }
    public init(from decoder: Decoder) throws { self.init(id: try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .identifier)) }
    public func encode(to encoder: Encoder) throws { var c = encoder.container(keyedBy: CodingKeys.self); try c.encode(identifier, forKey: .identifier) }

    public static var item: UTType { UTType(id: "public.item") }
    public static var content: UTType { UTType(id: "public.content") }
    public static var compositeContent: UTType { UTType(id: "public.composite-content") }
    public static var diskImage: UTType { UTType(id: "public.disk-image") }
    public static var data: UTType { UTType(id: "public.data") }
    public static var directory: UTType { UTType(id: "public.directory") }
    public static var resolvable: UTType { UTType(id: "com.apple.resolvable") }
    public static var symbolicLink: UTType { UTType(id: "public.symlink") }
    public static var executable: UTType { UTType(id: "public.executable") }
    public static var mountPoint: UTType { UTType(id: "com.apple.mount-point") }
    public static var aliasFile: UTType { UTType(id: "com.apple.alias-file") }
    public static var urlBookmarkData: UTType { UTType(id: "com.apple.bookmark") }
    public static var url: UTType { UTType(id: "public.url") }
    public static var fileURL: UTType { UTType(id: "public.file-url") }
    public static var text: UTType { UTType(id: "public.text") }
    public static var plainText: UTType { UTType(id: "public.plain-text") }
    public static var utf8PlainText: UTType { UTType(id: "public.utf8-plain-text") }
    public static var utf16ExternalPlainText: UTType { UTType(id: "public.utf16-external-plain-text") }
    public static var utf16PlainText: UTType { UTType(id: "public.utf16-plain-text") }
    public static var delimitedText: UTType { UTType(id: "public.delimited-values-text") }
    public static var commaSeparatedText: UTType { UTType(id: "public.comma-separated-values-text") }
    public static var tabSeparatedText: UTType { UTType(id: "public.tab-separated-values-text") }
    public static var utf8TabSeparatedText: UTType { UTType(id: "public.utf8-tab-separated-values-text") }
    public static var rtf: UTType { UTType(id: "public.rtf") }
    public static var html: UTType { UTType(id: "public.html") }
    public static var xml: UTType { UTType(id: "public.xml") }
    public static var yaml: UTType { UTType(id: "public.yaml") }
    public static var css: UTType { UTType(id: "public.css") }
    public static var sourceCode: UTType { UTType(id: "public.source-code") }
    public static var assemblyLanguageSource: UTType { UTType(id: "public.assembly-source") }
    public static var cSource: UTType { UTType(id: "public.c-source") }
    public static var objectiveCSource: UTType { UTType(id: "public.objective-c-source") }
    public static var swiftSource: UTType { UTType(id: "public.swift-source") }
    public static var cPlusPlusSource: UTType { UTType(id: "public.c-plus-plus-source") }
    public static var objectiveCPlusPlusSource: UTType { UTType(id: "public.objective-c-plus-plus-source") }
    public static var cHeader: UTType { UTType(id: "public.c-header") }
    public static var cPlusPlusHeader: UTType { UTType(id: "public.c-plus-plus-header") }
    public static var script: UTType { UTType(id: "public.script") }
    public static var appleScript: UTType { UTType(id: "com.apple.applescript.text") }
    public static var osaScript: UTType { UTType(id: "com.apple.applescript.script") }
    public static var osaScriptBundle: UTType { UTType(id: "com.apple.applescript.script-bundle") }
    public static var javaScript: UTType { UTType(id: "com.netscape.javascript-source") }
    public static var shellScript: UTType { UTType(id: "public.shell-script") }
    public static var perlScript: UTType { UTType(id: "public.perl-script") }
    public static var pythonScript: UTType { UTType(id: "public.python-script") }
    public static var rubyScript: UTType { UTType(id: "public.ruby-script") }
    public static var phpScript: UTType { UTType(id: "public.php-script") }
    public static var makefile: UTType { UTType(id: "public.make-source") }
    public static var json: UTType { UTType(id: "public.json") }
    public static var propertyList: UTType { UTType(id: "com.apple.property-list") }
    public static var xmlPropertyList: UTType { UTType(id: "com.apple.xml-property-list") }
    public static var binaryPropertyList: UTType { UTType(id: "com.apple.binary-property-list") }
    public static var pdf: UTType { UTType(id: "com.adobe.pdf") }
    public static var rtfd: UTType { UTType(id: "com.apple.rtfd") }
    public static var flatRTFD: UTType { UTType(id: "com.apple.flat-rtfd") }
    public static var webArchive: UTType { UTType(id: "com.apple.webarchive") }
    public static var image: UTType { UTType(id: "public.image") }
    public static var jpeg: UTType { UTType(id: "public.jpeg") }
    public static var tiff: UTType { UTType(id: "public.tiff") }
    public static var gif: UTType { UTType(id: "com.compuserve.gif") }
    public static var png: UTType { UTType(id: "public.png") }
    public static var icns: UTType { UTType(id: "com.apple.icns") }
    public static var bmp: UTType { UTType(id: "com.microsoft.bmp") }
    public static var ico: UTType { UTType(id: "com.microsoft.ico") }
    public static var rawImage: UTType { UTType(id: "public.camera-raw-image") }
    public static var svg: UTType { UTType(id: "public.svg-image") }
    public static var livePhoto: UTType { UTType(id: "com.apple.live-photo") }
    public static var heif: UTType { UTType(id: "public.heif") }
    public static var heic: UTType { UTType(id: "public.heic") }
    public static var heics: UTType { UTType(id: "public.heics") }
    public static var webP: UTType { UTType(id: "org.webmproject.webp") }
    public static var exr: UTType { UTType(id: "com.ilm.openexr-image") }
    public static var dng: UTType { UTType(id: "com.adobe.raw-image") }
    public static var jpegxl: UTType { UTType(id: "public.jpeg-xl") }
    public static var threeDContent: UTType { UTType(id: "public.3d-content") }
    public static var usd: UTType { UTType(id: "com.pixar.universal-scene-description") }
    public static var usdz: UTType { UTType(id: "com.pixar.universal-scene-description-mobile") }
    public static var realityFile: UTType { UTType(id: "com.apple.reality") }
    public static var sceneKitScene: UTType { UTType(id: "com.apple.scenekit.scene") }
    public static var arReferenceObject: UTType { UTType(id: "com.apple.arobject") }
    public static var audiovisualContent: UTType { UTType(id: "public.audiovisual-content") }
    public static var movie: UTType { UTType(id: "public.movie") }
    public static var video: UTType { UTType(id: "public.video") }
    public static var audio: UTType { UTType(id: "public.audio") }
    public static var quickTimeMovie: UTType { UTType(id: "com.apple.quicktime-movie") }
    public static var mpeg: UTType { UTType(id: "public.mpeg") }
    public static var mpeg2Video: UTType { UTType(id: "public.mpeg-2-video") }
    public static var mpeg2TransportStream: UTType { UTType(id: "public.mpeg-2-transport-stream") }
    public static var mp3: UTType { UTType(id: "public.mp3") }
    public static var mpeg4Movie: UTType { UTType(id: "public.mpeg-4") }
    public static var mpeg4Audio: UTType { UTType(id: "public.mpeg-4-audio") }
    public static var appleProtectedMPEG4Audio: UTType { UTType(id: "com.apple.protected-mpeg-4-audio") }
    public static var appleProtectedMPEG4Video: UTType { UTType(id: "com.apple.protected-mpeg-4-video") }
    public static var avi: UTType { UTType(id: "public.avi") }
    public static var aiff: UTType { UTType(id: "public.aiff-audio") }
    public static var wav: UTType { UTType(id: "com.microsoft.waveform-audio") }
    public static var midi: UTType { UTType(id: "public.midi-audio") }
    public static var playlist: UTType { UTType(id: "public.playlist") }
    public static var m3uPlaylist: UTType { UTType(id: "public.m3u-playlist") }
    public static var folder: UTType { UTType(id: "public.folder") }
    public static var volume: UTType { UTType(id: "public.volume") }
    public static var package: UTType { UTType(id: "com.apple.package") }
    public static var bundle: UTType { UTType(id: "com.apple.bundle") }
    public static var pluginBundle: UTType { UTType(id: "com.apple.plugin") }
    public static var spotlightImporter: UTType { UTType(id: "com.apple.metadata-importer") }
    public static var quickLookGenerator: UTType { UTType(id: "com.apple.quicklook-generator") }
    public static var xpcService: UTType { UTType(id: "com.apple.xpc-service") }
    public static var framework: UTType { UTType(id: "com.apple.framework") }
    public static var application: UTType { UTType(id: "com.apple.application") }
    public static var applicationBundle: UTType { UTType(id: "com.apple.application-bundle") }
    public static var applicationExtension: UTType { UTType(id: "com.apple.application-and-system-extension") }
    public static var unixExecutable: UTType { UTType(id: "public.unix-executable") }
    public static var exe: UTType { UTType(id: "com.microsoft.windows-executable") }
    public static var systemPreferencesPane: UTType { UTType(id: "com.apple.systempreference.prefpane") }
    public static var archive: UTType { UTType(id: "public.archive") }
    public static var gzip: UTType { UTType(id: "org.gnu.gnu-zip-archive") }
    public static var bz2: UTType { UTType(id: "public.bzip2-archive") }
    public static var zip: UTType { UTType(id: "public.zip-archive") }
    public static var appleArchive: UTType { UTType(id: "com.apple.archive") }
    public static var tarArchive: UTType { UTType(id: "public.tar-archive") }
    public static var spreadsheet: UTType { UTType(id: "public.spreadsheet") }
    public static var presentation: UTType { UTType(id: "public.presentation") }
    public static var database: UTType { UTType(id: "public.database") }
    public static var message: UTType { UTType(id: "public.message") }
    public static var contact: UTType { UTType(id: "public.contact") }
    public static var vCard: UTType { UTType(id: "public.vcard") }
    public static var toDoItem: UTType { UTType(id: "public.to-do-item") }
    public static var calendarEvent: UTType { UTType(id: "public.calendar-event") }
    public static var emailMessage: UTType { UTType(id: "public.email-message") }
    public static var internetLocation: UTType { UTType(id: "com.apple.internet-location") }
    public static var internetShortcut: UTType { UTType(id: "com.microsoft.internet-shortcut") }
    public static var font: UTType { UTType(id: "public.font") }
    public static var bookmark: UTType { UTType(id: "public.bookmark") }
    public static var pkcs12: UTType { UTType(id: "com.rsa.pkcs-12") }
    public static var x509Certificate: UTType { UTType(id: "public.x509-certificate") }
    public static var epub: UTType { UTType(id: "org.idpf.epub-container") }
    public static var log: UTType { UTType(id: "public.log") }
    public static var ahap: UTType { UTType(id: "com.apple.haptics.ahap") }
    public static var geoJSON: UTType { UTType(id: "public.geojson") }
    public static var linkPresentationMetadata: UTType { UTType(id: "com.apple.linkpresentation.metadata") }
}
/// UTType crosses to Objective-C as the type object of the same identifier (NSSavePanel's allowedContentTypes...)
extension UTType: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> _UTTypeReference { ref }
    public static func _forceBridgeFromObjectiveC(_ source: _UTTypeReference, result: inout UTType?) { result = UTType(ref: source) }
    public static func _conditionallyBridgeFromObjectiveC(_ source: _UTTypeReference, result: inout UTType?) -> Bool { result = UTType(ref: source); return true }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: _UTTypeReference?) -> UTType { source.map(UTType.init(ref:)) ?? .data }
}
public struct UTTagClass: RawRepresentable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let filenameExtension = UTTagClass(rawValue: "public.filename-extension"), mimeType = UTTagClass(rawValue: "public.mime-type")
    public var description: String { rawValue }
    public var debugDescription: String { rawValue }
}
extension URL {
    public func appendingPathComponent(_ partialName: String, conformingTo contentType: UTType) -> URL {
        let u = appendingPathComponent(partialName, isDirectory: contentType.conforms(to: .directory))
        if let t = UTType(filenameExtension: u.pathExtension, conformingTo: .item), !u.pathExtension.isEmpty, t.conforms(to: contentType) { return u }
        return u.appendingPathExtension(for: contentType)
    }
    public func appendingPathExtension(for contentType: UTType) -> URL { contentType.preferredFilenameExtension.map { appendingPathExtension($0) } ?? self }
    public mutating func appendPathComponent(_ partialName: String, conformingTo contentType: UTType) { self = appendingPathComponent(partialName, conformingTo: contentType) }
    public mutating func appendPathExtension(for contentType: UTType) { self = appendingPathExtension(for: contentType) }
}
extension URLResourceValues { public var contentType: UTType? { (allValues[URLResourceKey(rawValue: "NSURLContentTypeKey")] as? _UTTypeReference).map(UTType.init(ref:)) } }
extension NSItemProvider {
    @discardableResult public func loadDataRepresentation(for contentType: UTType, completionHandler: @escaping @Sendable (Data?, Error?) -> Void) -> Progress {
        loadItem(forTypeIdentifier: contentType.identifier, options: nil) { v, e in completionHandler(v as? Data ?? (v as? URL).flatMap { try? Data(contentsOf: $0) } ?? (v as? String)?.data(using: .utf8), e) }; return Progress(totalUnitCount: 1)
    }
    public func hasItem(conformingTo contentType: UTType) -> Bool { hasItemConforming(toTypeIdentifier: contentType.identifier) }
}
