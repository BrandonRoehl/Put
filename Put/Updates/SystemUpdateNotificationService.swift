#if PUT_SPARKLE_SUPPORTED
import AppKit
import Foundation
import UserNotifications

/// Real local notification service backed by the current notification center.
@MainActor
final class SystemUpdateNotificationService: NSObject, UpdateNotificationServicing,
    UNUserNotificationCenterDelegate
{
    private let center: UNUserNotificationCenter
    private var onClick: (@MainActor (String) -> Void)?

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        super.init()
    }

    func installDelegate(onClick: @escaping @MainActor (String) -> Void) {
        self.onClick = onClick
        center.delegate = self
    }

    func authorizationStatus() async -> UpdateNotificationAuthorization {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .authorized, .provisional, .ephemeral:
            return .authorized
        @unknown default:
            return .denied
        }
    }

    func requestAuthorization() async -> UpdateNotificationAuthorization {
        do {
            let granted = try await center.requestAuthorization(options: [.alert])
            return granted ? .authorized : .denied
        } catch {
            return .denied
        }
    }

    func add(_ request: UpdateNotificationRequest) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        let notification = UNNotificationRequest(
            identifier: request.identifier,
            content: content,
            trigger: nil
        )
        try await center.add(notification)
    }

    func removePending(identifiers: [String]) async {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func removeDelivered(identifiers: [String]) async {
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    func deliveredIdentifiers() async -> [String] {
        await center.deliveredNotifications().map(\.request.identifier)
    }

    func openNotificationSettings() {
        let notificationsURL = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        )!
        if NSWorkspace.shared.open(notificationsURL) { return }
        NSWorkspace.shared.open(
            URL(fileURLWithPath: "/System/Applications/System Settings.app")
        )
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.identifier
        await MainActor.run {
            self.onClick?(identifier)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
#endif
