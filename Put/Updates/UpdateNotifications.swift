#if PUT_SPARKLE_SUPPORTED
import Foundation

/// Local notification permission states surfaced in the Updates tab.
enum UpdateNotificationAuthorization: Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
}

/// A local update notification request with no clipboard or profile payload.
struct UpdateNotificationRequest: Equatable, Sendable {
    let identifier: String
    let title: String
    let body: String
}

/// Stable notification copy and namespaced identifiers for update reminders.
enum UpdateNotificationPresentation {
    static let identifierPrefix = "com.brandonroehl.Put.update."
    static let remindersEnabledDefaultsKey = "PutUpdateRemindersEnabled"
    static let notificationsDisabledMessage = "Notifications are disabled in System Settings."
    static let openNotificationSettingsTitle = "Open Notification Settings…"
    static let remindersTitle = "Notify me when updates are available"

    static func identifier(forBuild build: String) -> String {
        identifierPrefix + build
    }

    static func build(fromIdentifier identifier: String) -> String? {
        guard identifier.hasPrefix(identifierPrefix) else { return nil }
        let build = String(identifier.dropFirst(identifierPrefix.count))
        return build.isEmpty ? nil : build
    }

    static func request(for offer: UpdateOffer) -> UpdateNotificationRequest {
        let title: String
        if offer.isReadyToRestart {
            title = "Put \(offer.displayVersion) is ready to restart"
        } else {
            title = "Put \(offer.displayVersion) is available"
        }
        return UpdateNotificationRequest(
            identifier: identifier(forBuild: offer.buildVersion),
            title: title,
            body: "Click to review and install the update."
        )
    }
}

/// Injectable boundary for Direct-only local update notifications.
@MainActor
protocol UpdateNotificationServicing: AnyObject {
    func installDelegate(onClick: @escaping @MainActor (String) -> Void)
    func authorizationStatus() async -> UpdateNotificationAuthorization
    func requestAuthorization() async -> UpdateNotificationAuthorization
    func add(_ request: UpdateNotificationRequest) async throws
    func removePending(identifiers: [String]) async
    func removeDelivered(identifiers: [String]) async
    func pendingIdentifiers() async -> [String]
    func deliveredIdentifiers() async -> [String]
    func openNotificationSettings()
}

/// Device-local build ledger that survives relaunch and never enters CloudKit.
final class UpdateNotificationLedger {
    private static let defaultsKey = "PutUpdateNotificationLedgerBuilds"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func notifiedBuilds() -> Set<String> {
        Set(defaults.stringArray(forKey: Self.defaultsKey) ?? [])
    }

    func markNotified(build: String) {
        var builds = notifiedBuilds()
        guard !builds.contains(build) else { return }
        builds.insert(build)
        defaults.set(builds.sorted(), forKey: Self.defaultsKey)
    }
}
#endif
