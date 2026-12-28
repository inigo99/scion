// The os overlay: OSLog, OSLogType and os_log(...) on top of the unified log of os/log.h (scion keeps no log:
// os_log_type_enabled is false). Apple's overlay has the same declarations, so compiled apps bind to these.
@_exported import os

extension OSLogType {
    public static var `default`: OSLogType { OSLogType(rawValue: 0x00) }
    public static var info: OSLogType { OSLogType(rawValue: 0x01) }
    public static var debug: OSLogType { OSLogType(rawValue: 0x02) }
    public static var error: OSLogType { OSLogType(rawValue: 0x10) }
    public static var fault: OSLogType { OSLogType(rawValue: 0x11) }
}

extension OSLog {
    public static let `default` = OSLog(subsystem: "", category: "")
    public static let disabled = OSLog(subsystem: "", category: "")
    public convenience init(subsystem: String, category: String) {
        self.init(__subsystem: subsystem, category: category)
    }
}

/// scion keeps no log, so the message and its arguments are not formatted
public func os_log(_ message: StaticString, dso: UnsafeRawPointer? = #dsohandle, log: OSLog = .default, type: OSLogType = .default, _ args: CVarArg...) {}
public func os_log(_ type: OSLogType, dso: UnsafeRawPointer = #dsohandle, log: OSLog = .default, _ message: StaticString, _ args: CVarArg...) {}

/// os.Logger (macOS 11): its log methods are compiled into the app (with OSLogMessage), so only the log object is here
public struct Logger: @unchecked Sendable {
    public let logObject: OSLog
    public init(subsystem: String, category: String) { logObject = OSLog(subsystem: subsystem, category: category) }
    public init(_ logObject: OSLog) { self.logObject = logObject }
    public init() { logObject = .default }
}

/// a lock and the state it guards, in one heap object (macOS 13); its methods are compiled into the apps
@frozen public struct OSAllocatedUnfairLock<State>: @unchecked Sendable {
    @usableFromInline let __lock: ManagedBuffer<State, os_unfair_lock>
    public init(uncheckedState: State) { __lock = ManagedBuffer.create(minimumCapacity: 1) { b in b.withUnsafeMutablePointerToElements { $0.initialize(to: os_unfair_lock()) }; return uncheckedState } }
    public func withLockUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R {
        try __lock.withUnsafeMutablePointers { s, l in os_unfair_lock_lock(l); defer { os_unfair_lock_unlock(l) }; return try body(&s.pointee) }
    }
}

/// signposts mark intervals for Instruments; scion records none
public struct OSSignpostID: Sendable, Comparable {
    public let rawValue: UInt64
    public init(_ value: UInt64) { rawValue = value }
    public init(log: OSLog) { rawValue = __os_signpost_id_generate(log) }
    public init(log: OSLog, object: AnyObject) { rawValue = UInt64(UInt(bitPattern: ObjectIdentifier(object).hashValue)) }
    public static let exclusive = OSSignpostID(0xEEEE_B0B5_B2B2_EEEE), null = OSSignpostID(0), invalid = OSSignpostID(~0)
    public static func < (a: OSSignpostID, b: OSSignpostID) -> Bool { a.rawValue < b.rawValue }
}
extension OSSignpostType {
    public static var event: OSSignpostType { OSSignpostType(rawValue: 0) }
    public static var begin: OSSignpostType { OSSignpostType(rawValue: 1) }
    public static var end: OSSignpostType { OSSignpostType(rawValue: 2) }
}
public func os_signpost(_ type: OSSignpostType, dso: UnsafeRawPointer = #dsohandle, log: OSLog, name: StaticString, signpostID: OSSignpostID = .exclusive) {}
public func os_signpost(_ type: OSSignpostType, dso: UnsafeRawPointer = #dsohandle, log: OSLog, name: StaticString, signpostID: OSSignpostID = .exclusive, _ format: StaticString, _ arguments: CVarArg...) {}
