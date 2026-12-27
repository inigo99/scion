// WidgetKit: what an app (not its widget extension) touches. There is no desktop to show widgets on here, so reloading
// timelines does nothing; the timeline types exist so apps that share them with their widgets bind.
import Foundation
@_spi(Scion) import SwiftUI

public class WidgetCenter {
    public static let shared = WidgetCenter()
    init() {}
    public func reloadTimelines(ofKind kind: String) {}
    public func reloadAllTimelines() {}
}

public struct TimelineEntryRelevance {
    public let score: Float
    public let duration: TimeInterval
    public init(score: Float, duration: TimeInterval = 0) { self.score = score; self.duration = duration }
}
public protocol TimelineEntry {
    var date: Date { get }
    var relevance: TimelineEntryRelevance? { get }
}
extension TimelineEntry {
    public var relevance: TimelineEntryRelevance? { nil }
}

public struct TimelineProviderContext {
    public var isPreview: Bool { false }
}
public struct TimelineReloadPolicy {
    let after: Date?, never: Bool
    public static let atEnd = TimelineReloadPolicy(after: nil, never: false)
    public static let never = TimelineReloadPolicy(after: nil, never: true)
    public static func after(_ date: Date) -> TimelineReloadPolicy { TimelineReloadPolicy(after: date, never: false) }
}
public struct Timeline<EntryType> where EntryType: TimelineEntry {
    public let entries: [EntryType]
    public let policy: TimelineReloadPolicy
    public init(entries: [EntryType], policy: TimelineReloadPolicy) { self.entries = entries; self.policy = policy }
}
public protocol TimelineProvider {
    associatedtype Entry: TimelineEntry
    typealias Context = TimelineProviderContext
    func placeholder(in context: Self.Context) -> Self.Entry
    func getSnapshot(in context: Self.Context, completion: @escaping (Self.Entry) -> Void)
    func getTimeline(in context: Self.Context, completion: @escaping (Timeline<Self.Entry>) -> Void)
}

// MARK: - widgets as their extension declares them (nothing shows them here)

public enum WidgetFamily: Int, Sendable, CaseIterable, Hashable {
    case systemSmall, systemMedium, systemLarge, systemExtraLarge, accessoryCorner, accessoryCircular, accessoryRectangular, accessoryInline
}
public struct WidgetRelevance<Intent> { public init() {} }
public struct IntentRecommendation<Intent> {
    let intent: Intent, text: String
    public init<S>(intent: Intent, description: S) where S: StringProtocol { self.intent = intent; text = String(description) }
}
public protocol IntentTimelineProvider {
    associatedtype Entry: TimelineEntry
    associatedtype Intent: NSObject   // (an INIntent)
    typealias Context = TimelineProviderContext
    func placeholder(in context: Self.Context) -> Self.Entry
    func getSnapshot(for configuration: Self.Intent, in context: Self.Context, completion: @escaping (Self.Entry) -> Void)
    func getTimeline(for configuration: Self.Intent, in context: Self.Context, completion: @escaping (Timeline<Self.Entry>) -> Void)
    func recommendations() -> [IntentRecommendation<Self.Intent>]
    func relevance() async -> WidgetRelevance<Self.Intent>
}
extension IntentTimelineProvider {
    public func recommendations() -> [IntentRecommendation<Self.Intent>] { [] }
    public func relevance() async -> WidgetRelevance<Self.Intent> { WidgetRelevance() }
}
public struct IntentConfiguration<Intent, Content>: WidgetConfiguration where Intent: NSObject, Content: View {
    public init<Provider>(kind: String, intent: Intent.Type, provider: Provider, @ViewBuilder content: @escaping (Provider.Entry) -> Content) where Intent == Provider.Intent, Provider: IntentTimelineProvider {}
    public var body: some WidgetConfiguration { EmptyWidgetConfiguration() }
}
extension WidgetConfiguration {
    public func configurationDisplayName(_ displayNameKey: LocalizedStringKey) -> some WidgetConfiguration { self }
    public func description(_ descriptionKey: LocalizedStringKey) -> some WidgetConfiguration { self }
    public func supportedFamilies(_ families: [WidgetFamily]) -> some WidgetConfiguration { self }
}
extension ContainerBackgroundPlacement { public static var widget: ContainerBackgroundPlacement { ContainerBackgroundPlacement(kind: 1) } }
extension WidgetBundle {
    @MainActor @preconcurrency public static func main() {
        fputs("scion: a widget extension: there is no desktop to show widgets on\n", stderr)
        exit(1)
    }
}
