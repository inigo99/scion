// What SwiftUI has for StoreKit (macOS 14): the tasks answer that there is nothing for sale, and a ProductView says so.
import Foundation
import StoreKit
import SwiftUI
import _Concurrency

public enum EntitlementTaskState<Value> {
    case loading, failure(any Error), success(Value)
    public var value: Value? { if case .success(let v) = self { return v }; return nil }
}
extension Product {
    public enum TaskState { case loading, unavailable, failure(any Error), success(Product) }
    public enum CollectionTaskState { case loading, failure(any Error), success([Product], [String]) }
}
extension View {
    public func subscriptionStatusTask(for groupID: String, priority: TaskPriority = .medium, action: @escaping (EntitlementTaskState<[Product.SubscriptionInfo.Status]>) async -> Void) -> some View {
        task(id: groupID, priority: priority) { await action(.success([])) }
    }
    public func storeProductsTask<IDs>(for ids: IDs, priority: TaskPriority = .medium, action: @escaping (Product.CollectionTaskState) async -> Void) -> some View where IDs: Collection, IDs: Equatable, IDs: Sendable, IDs.Element == String {
        task(id: ids, priority: priority) { await action(.success([], Array(ids))) }
    }
    public func productViewStyle<S>(_ style: S) -> some View where S: ProductViewStyle { environment(\._mwProductStyle, { AnyView(style.makeBody(configuration: $0)) }) }
    public func productIconBorder() -> some View { self }
}
private struct StyleKey: EnvironmentKey { static var defaultValue: ((ProductViewStyleConfiguration) -> AnyView)? { nil } }
extension EnvironmentValues { var _mwProductStyle: ((ProductViewStyleConfiguration) -> AnyView)? { get { self[StyleKey.self] } set { self[StyleKey.self] = newValue } } }

public struct ProductViewStyleConfiguration {
    public struct Icon: View { let view: AnyView; public var body: some View { view } }
    public let icon: Icon, state: Product.TaskState
}
public protocol ProductViewStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = ProductViewStyleConfiguration
}
public struct AutomaticProductPlaceholderIcon: View { public var body: some View { EmptyView() } }
public struct ProductView<Icon, PlaceholderIcon>: View where Icon: View, PlaceholderIcon: View {
    let icon: AnyView, state: Product.TaskState
    @Environment(\._mwProductStyle) var style
    public init(id productID: String, prefersPromotionalIcon: Bool = false, @ViewBuilder icon: () -> Icon) where PlaceholderIcon == AutomaticProductPlaceholderIcon { self.icon = AnyView(icon()); state = .unavailable }
    public init(_ configuration: ProductViewStyleConfiguration) where Icon == ProductViewStyleConfiguration.Icon, PlaceholderIcon == ProductViewStyleConfiguration.Icon { icon = AnyView(configuration.icon); state = configuration.state; inStyle = true }
    var inStyle = false
    public var body: some View {
        if let style, !inStyle { style(ProductViewStyleConfiguration(icon: .init(view: icon), state: state)) } else { HStack { icon; Text(verbatim: "Not available").foregroundColor(.secondary) } }
    }
}
