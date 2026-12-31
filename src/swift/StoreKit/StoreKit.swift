// StoreKit 2 (macOS 12) where there is no App Store: no products, no purchases, and it says so. Apps that sell something, or thank who has
// bought it, go on without.
import Foundation
import _Concurrency

public enum StoreKitError: Error, Sendable { case unknown, userCancelled, networkError(URLError), systemError(any Error), notAvailableInStorefront, notEntitled, unsupported }
public enum VerificationResult<SignedType> {
    public enum VerificationError: Error { case revokedCertificate, invalidCertificateChain, invalidDeviceVerification, invalidEncoding, invalidSignature, missingRequiredProperties }
    case unverified(SignedType, VerificationError)
    case verified(SignedType)
}
public enum AppStore {
    public static func sync() async throws { throw StoreKitError.notAvailableInStorefront }
    public static var canMakePayments: Bool { false }
}
public struct Transaction: Sendable {
    public let productID: String, id: UInt64
    public func finish() async {}
    public struct Transactions: AsyncSequence, Sendable {   // none, ever
        public typealias Element = VerificationResult<Transaction>
        public struct AsyncIterator: AsyncIteratorProtocol { public mutating func next() async -> VerificationResult<Transaction>? { nil } }
        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator() }
    }
    public static var updates: Transactions { Transactions() }
    public static var all: Transactions { Transactions() }
    public static var currentEntitlements: Transactions { Transactions() }
}
public struct Product: Identifiable, @unchecked Sendable {
    public let id: String, displayName: String, description: String, price: Decimal, displayPrice: String
    public var priceFormatStyle: Decimal.FormatStyle.Currency { .init(code: "USD") }
    public static func products<Identifiers>(for identifiers: Identifiers) async throws -> [Product] where Identifiers: Collection, Identifiers.Element == String { [] }
    public struct PurchaseOption: Hashable, Sendable {
        let count: Int
        public static func quantity(_ quantity: Int) -> PurchaseOption { .init(count: quantity) }
    }
    public enum PurchaseResult { case success(VerificationResult<Transaction>), userCancelled, pending }
    public func purchase(options: Set<PurchaseOption> = []) async throws -> PurchaseResult { throw StoreKitError.notAvailableInStorefront }
    public struct SubscriptionInfo: Sendable {
        public struct RenewalState: Hashable, Sendable {
            let kind: Int
            public static var subscribed: RenewalState { .init(kind: 1) }
            public static var expired: RenewalState { .init(kind: 2) }
            public static var inBillingRetryPeriod: RenewalState { .init(kind: 3) }
            public static var inGracePeriod: RenewalState { .init(kind: 4) }
            public static var revoked: RenewalState { .init(kind: 5) }
        }
        public struct Status: Sendable { public let state: RenewalState }
    }
}
