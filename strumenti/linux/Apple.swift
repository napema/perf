import Foundation

// Quel poco di UIKit, UserNotifications e WidgetKit che toccano gli avvisi e il widget.

public final class UIApplication {
    public enum State { case active, background }
    nonisolated(unsafe) public static let shared = UIApplication()
    public var applicationState = State.background
    public var isProtectedDataAvailable = true
    /// Quante volte si è chiesto a iOS di restare accesi, e quante si è restituito.
    public var chiesti = 0, resi = 0
    public func beginBackgroundTask(withName: String, expirationHandler: (() -> Void)?) -> UIBackgroundTaskIdentifier { chiesti += 1; return .init(rawValue: chiesti) }
    public func endBackgroundTask(_ id: UIBackgroundTaskIdentifier) { resi += 1 }
}
public struct UIBackgroundTaskIdentifier: Hashable, Sendable { public var rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let invalid = Self(rawValue: 0) }

public class BGTask: @unchecked Sendable { public var expirationHandler: (() -> Void)?; public func setTaskCompleted(success: Bool) {} }
public final class BGAppRefreshTaskRequest { public var earliestBeginDate: Date?; public init(identifier: String) {} }
public final class BGTaskScheduler: @unchecked Sendable {
    public static let shared = BGTaskScheduler()
    public var chieste = 0
    public func register(forTaskWithIdentifier: String, using: DispatchQueue?, launchHandler: @escaping @Sendable (BGTask) -> Void) {}
    public func submit(_ r: BGAppRefreshTaskRequest) throws { chieste += 1 }
}

public final class WidgetCenter {
    nonisolated(unsafe) public static let shared = WidgetCenter()
    public var volte = 0
    public func reloadAllTimelines() { volte += 1 }
}

public struct UNNotificationActionOptions: OptionSet, Sendable { public var rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let foreground = Self(rawValue: 1) }
public struct UNAuthorizationOptions: OptionSet, Sendable { public var rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let alert = Self(rawValue: 1), sound = Self(rawValue: 2) }
public struct UNNotificationPresentationOptions: OptionSet, Sendable { public var rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let banner = Self(rawValue: 1), list = Self(rawValue: 2), sound = Self(rawValue: 4) }
public struct UNNotificationAction { public init(identifier: String, title: String, options: UNNotificationActionOptions) {} }
public struct UNNotificationCategory: Hashable { var id: String; public init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String]) { id = identifier } }
public enum UNNotificationSound: Sendable { case `default` }
public enum UNNotificationInterruptionLevel: Sendable { case active, passive }
public final class UNMutableNotificationContent {
    public init() {}
    public var title = "", body = "", threadIdentifier = "", categoryIdentifier = ""
    public var sound: UNNotificationSound?
    public var interruptionLevel = UNNotificationInterruptionLevel.active
    public var userInfo: [AnyHashable: Any] = [:]
}
public struct UNTimeIntervalNotificationTrigger { public var timeInterval: Double; public init(timeInterval: Double, repeats: Bool) { self.timeInterval = timeInterval } }
public struct UNNotificationRequest: @unchecked Sendable {
    public var identifier: String, content: UNMutableNotificationContent, trigger: UNTimeIntervalNotificationTrigger?
    public init(identifier: String, content: UNMutableNotificationContent, trigger: UNTimeIntervalNotificationTrigger?) { (self.identifier, self.content, self.trigger) = (identifier, content, trigger) }
}
public struct UNNotification: Sendable { public var request: UNNotificationRequest }
public struct UNNotificationResponse: Sendable { public var notification: UNNotification, actionIdentifier: String }
public protocol UNUserNotificationCenterDelegate: AnyObject {}

/// La coda vera di iOS, in memoria: chi ha lo stesso nome prende il posto dell'altro.
public final class UNUserNotificationCenter: @unchecked Sendable {
    static let unico = UNUserNotificationCenter()
    public static func current() -> UNUserNotificationCenter { unico }
    public weak var delegate: (any UNUserNotificationCenterDelegate)?
    public var attesa: [UNNotificationRequest] = [], arrivati: [UNNotificationRequest] = []
    public func setNotificationCategories(_ c: Set<UNNotificationCategory>) {}
    public func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { true }
    public func pendingNotificationRequests() async -> [UNNotificationRequest] { attesa }
    public func deliveredNotifications() async -> [UNNotification] { arrivati.map { UNNotification(request: $0) } }
    public func removePendingNotificationRequests(withIdentifiers id: [String]) { attesa.removeAll { id.contains($0.identifier) } }
    public func removeDeliveredNotifications(withIdentifiers id: [String]) { arrivati.removeAll { id.contains($0.identifier) } }
    public func add(_ r: UNNotificationRequest) async throws {
        attesa.removeAll { $0.identifier == r.identifier }
        if r.trigger == nil { arrivati = arrivati.filter { $0.identifier != r.identifier } + [r] } else { attesa.append(r) }
    }
}
