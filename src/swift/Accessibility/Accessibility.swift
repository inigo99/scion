// Accessibility (macOS 14): what an app tells a screen reader. AppKit's notification of the same thing carries it.
import AppKit
import Foundation

public protocol _AccessibilityNotifications { var _mwPost: (String, [String: Any]) { get } }
extension _AccessibilityNotifications {
    public func post() { let (n, info) = _mwPost; nonisolated(unsafe) let i = info; DispatchQueue.main.async { NSAccessibilityPostNotificationWithUserInfo(NSApplication.shared, n, i) } }
}
public enum AccessibilityNotification {
    public struct Announcement: _AccessibilityNotifications, Sendable {
        let text: String
        public init(_ announcement: String) { text = announcement }
        public init(_ announcement: AttributedString) { text = String(announcement.characters) }
        public init(_ announcement: LocalizedStringResource) { text = String(localized: announcement) }
        public var _mwPost: (String, [String: Any]) { ("AXAnnouncementRequested", ["AXAnnouncementKey": text, "AXPriorityKey": 90]) }
    }
    public struct LayoutChanged: _AccessibilityNotifications {
        public init(_ element: Any? = nil) {}
        public var _mwPost: (String, [String: Any]) { ("AXLayoutChanged", [:]) }
    }
    public struct ScreenChanged: _AccessibilityNotifications {
        public init(_ element: Any? = nil) {}
        public var _mwPost: (String, [String: Any]) { ("AXLayoutChanged", [:]) }
    }
}
