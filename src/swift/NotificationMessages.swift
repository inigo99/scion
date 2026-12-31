// NotificationMessages.swift: notifications as types (macOS 26): NotificationCenter's messages, those for the main actor and those that
// arrive asynchronously. A message travels as the notification of its name, so that both sides understand each other: one that is posted
// as a message is heard by who waits for the notification, and the other way round when the message knows how to be made from it.
import _Concurrency

private let messageKey = "NSNotificationCenterMessage"

extension NotificationCenter {
    public protocol MessageIdentifier { associatedtype MessageType }
    public struct BaseMessageIdentifier<MessageType>: MessageIdentifier, Sendable {
        public init() where MessageType: MainActorMessage {}
        public init() where MessageType: AsyncMessage {}
    }
    public protocol MainActorMessage {
        associatedtype Subject
        static var name: Notification.Name { get }
        @MainActor static func makeMessage(_ notification: Notification) -> Self?
        @MainActor static func makeNotification(_ message: Self) -> Notification
    }
    public protocol AsyncMessage: Sendable {
        associatedtype Subject
        static var name: Notification.Name { get }
        static func makeMessage(_ notification: Notification) -> Self?
        static func makeNotification(_ message: Self) -> Notification
    }
    public struct ObservationToken: Hashable, @unchecked Sendable {
        let observer: NSObjectProtocol
        public static func == (a: ObservationToken, b: ObservationToken) -> Bool { a.observer === b.observer }
        public func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(observer)) }
    }

    private func observe(_ name: Notification.Name, _ object: Any?, _ body: @escaping @Sendable (Notification) -> Void) -> ObservationToken {
        ObservationToken(observer: addObserver(forName: name, object: object, queue: nil, using: body))
    }
    private func onMain<M: MainActorMessage>(_ object: Any?, _ type: M.Type, _ observer: @escaping @MainActor (M) -> Void) -> ObservationToken {
        nonisolated(unsafe) let observer = observer
        return observe(M.name, object) { n in
            nonisolated(unsafe) let n = n
            let run = { MainActor.assumeIsolated { if let m = n.userInfo?[messageKey] as? M ?? M.makeMessage(n) { observer(m) } } }
            if Thread.isMainThread { run() } else { nonisolated(unsafe) let run = run; DispatchQueue.main.async { run() } }
        }
    }
    private func later<M: AsyncMessage>(_ object: Any?, _ type: M.Type, _ observer: @escaping @Sendable (M) async -> Void) -> ObservationToken {
        // one after another, in the order in which they are posted
        let (stream, more) = AsyncStream<M>.makeStream(); Task { for await m in stream { await observer(m) } }
        return observe(M.name, object) { n in if let m = n.userInfo?[messageKey] as? M ?? M.makeMessage(n) { more.yield(m) } }
    }

    public func addObserver<Identifier: MessageIdentifier, Message: MainActorMessage>(of subject: Message.Subject, for identifier: Identifier, using observer: @escaping @MainActor (Message) -> Void) -> ObservationToken where Identifier.MessageType == Message, Message.Subject: AnyObject { onMain(subject, Message.self, observer) }
    public func addObserver<Identifier: MessageIdentifier, Message: MainActorMessage>(of subject: Message.Subject.Type, for identifier: Identifier, using observer: @escaping @MainActor (Message) -> Void) -> ObservationToken where Identifier.MessageType == Message { onMain(nil, Message.self, observer) }
    public func addObserver<Message: MainActorMessage>(of subject: Message.Subject? = nil, for messageType: Message.Type, using observer: @escaping @MainActor (Message) -> Void) -> ObservationToken where Message.Subject: AnyObject { onMain(subject, Message.self, observer) }
    public func addObserver<Identifier: MessageIdentifier, Message: AsyncMessage>(of subject: Message.Subject, for identifier: Identifier, using observer: @escaping @Sendable (Message) async -> Void) -> ObservationToken where Identifier.MessageType == Message, Message.Subject: AnyObject { later(subject, Message.self, observer) }
    public func addObserver<Identifier: MessageIdentifier, Message: AsyncMessage>(of subject: Message.Subject.Type, for identifier: Identifier, using observer: @escaping @Sendable (Message) async -> Void) -> ObservationToken where Identifier.MessageType == Message { later(nil, Message.self, observer) }
    public func addObserver<Message: AsyncMessage>(of subject: Message.Subject? = nil, for messageType: Message.Type, using observer: @escaping @Sendable (Message) async -> Void) -> ObservationToken where Message.Subject: AnyObject { later(subject, Message.self, observer) }
    public func removeObserver(_ token: ObservationToken) { removeObserver(token.observer) }

    private func send(_ note: Notification, _ message: Any, _ subject: Any?) {
        var n = note; n.object = subject; n.userInfo = (n.userInfo ?? [:]).merging([messageKey: message]) { a, _ in a }; post(n)
    }
    @MainActor public func post<Message: MainActorMessage>(_ message: Message, subject: Message.Subject) where Message.Subject: AnyObject { send(Message.makeNotification(message), message, subject) }
    @MainActor public func post<Message: MainActorMessage>(_ message: Message, subject: Message.Subject.Type = Message.Subject.self) { send(Message.makeNotification(message), message, nil) }
    public func post<Message: AsyncMessage>(_ message: Message, subject: Message.Subject) where Message.Subject: AnyObject { send(Message.makeNotification(message), message, subject) }
    public func post<Message: AsyncMessage>(_ message: Message, subject: Message.Subject.Type = Message.Subject.self) { send(Message.makeNotification(message), message, nil) }
}
extension NotificationCenter.MainActorMessage {
    public static var name: Notification.Name { Notification.Name(String(reflecting: Self.self)) }
    @MainActor public static func makeMessage(_ notification: Notification) -> Self? { nil }
    @MainActor public static func makeNotification(_ message: Self) -> Notification { Notification(name: name) }
}
extension NotificationCenter.AsyncMessage {
    public static var name: Notification.Name { Notification.Name(String(reflecting: Self.self)) }
    public static func makeMessage(_ notification: Notification) -> Self? { nil }
    public static func makeNotification(_ message: Self) -> Notification { Notification(name: name) }
}

extension FileManager {
    public struct UbiquityIdentityDidChangeMessage: NotificationCenter.MainActorMessage {
        public typealias Subject = FileManager
        public static var name: Notification.Name { .init("NSUbiquityIdentityDidChangeNotification") }
        public init() {}
        public static func makeMessage(_ notification: Notification) -> Self? { Self() }
    }
}
extension UserDefaults {
    public struct DidChangeMessage: NotificationCenter.AsyncMessage {
        public typealias Subject = UserDefaults
        public static var name: Notification.Name { .init("NSUserDefaultsDidChangeNotification") }
        public init() {}
        public static func makeMessage(_ notification: Notification) -> Self? { Self() }
    }
}
extension NSMetadataQuery {
    public struct DidFinishGatheringMessage: NotificationCenter.AsyncMessage {
        public typealias Subject = NSMetadataQuery
        public static var name: Notification.Name { .init("NSMetadataQueryDidFinishGatheringNotification") }
        public init() {}
        public static func makeMessage(_ notification: Notification) -> Self? { Self() }
    }
}
extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<FileManager.UbiquityIdentityDidChangeMessage> { @_alwaysEmitIntoClient public static var ubiquityIdentityDidChange: Self { .init() } }
extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<UserDefaults.DidChangeMessage> { @_alwaysEmitIntoClient public static var didChange: Self { .init() } }
extension NotificationCenter.MessageIdentifier where Self == NotificationCenter.BaseMessageIdentifier<NSMetadataQuery.DidFinishGatheringMessage> { @_alwaysEmitIntoClient public static var didFinishGathering: Self { .init() } }
