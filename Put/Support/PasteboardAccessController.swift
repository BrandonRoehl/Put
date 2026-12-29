import AppKit
import Foundation
import Observation

/// Injectable source for pasteboard access behavior; reading it never reads clipboard contents.
@MainActor
protocol PasteboardAccessProviding: AnyObject {
    var accessStatus: PasteboardAccessStatus { get }
}

/// Real access-behavior source backed by `NSPasteboard.accessBehavior`.
@MainActor
final class SystemPasteboardAccessProvider: PasteboardAccessProviding {
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    var accessStatus: PasteboardAccessStatus {
        if #available(macOS 15.4, *) {
            return PasteboardAccessStatus(accessBehavior: pasteboard.accessBehavior)
        }
        return .allowed
    }
}

/// Observes pasteboard access behavior without touching clipboard contents.
@MainActor
@Observable
final class PasteboardAccessController {
    private(set) var status: PasteboardAccessStatus

    @ObservationIgnored
    private let provider: any PasteboardAccessProviding

    @ObservationIgnored
    private let clock: any ClipboardClock

    @ObservationIgnored
    let pollInterval: Duration

    @ObservationIgnored
    private let openSystemSettingsHandler: () -> Void

    @ObservationIgnored
    var onChange: ((PasteboardAccessStatus) -> Void)?

    @ObservationIgnored
    private var pollTask: Task<Void, Never>?

    init(
        provider: any PasteboardAccessProviding,
        clock: (any ClipboardClock)? = nil,
        pollInterval: Duration = .milliseconds(500),
        openSystemSettings: (() -> Void)? = nil
    ) {
        self.provider = provider
        self.clock = clock ?? SystemClipboardClock()
        self.pollInterval = pollInterval
        self.status = provider.accessStatus
        self.openSystemSettingsHandler =
            openSystemSettings ?? {
                Self.openPasteboardPrivacySettings()
            }
    }

    var isRestricted: Bool {
        settings().isRestricted
    }

    var statusLabel: String {
        settings().statusLabel
    }

    var canOpenSystemSettings: Bool {
        settings().isOpenSystemSettingsAvailable
    }

    var isOpenSystemSettingsAvailable: Bool {
        settings().isOpenSystemSettingsAvailable
    }

    var isBackgroundCapturePaused: Bool {
        settings().isRestricted
    }

    var showsPrivacyBanner: Bool {
        banner.isVisible
    }

    var banner: PasteboardAccessBanner {
        PasteboardAccessBanner(status: status)
    }

    func settings() -> PasteboardAccessSettings {
        PasteboardAccessSettings(status: status)
    }

    func start() {
        guard pollTask == nil else { return }
        _ = refresh()
        pollTask = Task { [weak self] in
            await self?.runLoop()
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Re-reads access behavior only and notifies when the state changed.
    @discardableResult
    func refresh() -> Bool {
        let updated = provider.accessStatus
        guard updated != status else { return false }
        status = updated
        onChange?(updated)
        return true
    }

    /// Opens the Pasteboard privacy pane when the current state offers it.
    func openSystemSettings() {
        guard status.isOpenSystemSettingsAvailable else { return }
        openSystemSettingsHandler()
    }

    private func runLoop() async {
        while !Task.isCancelled {
            do {
                try await clock.sleep(for: pollInterval)
            } catch {
                break
            }
            guard !Task.isCancelled else { break }
            _ = refresh()
        }
    }

    private static func openPasteboardPrivacySettings() {
        if !NSWorkspace.shared.open(PasteboardAccessSettings.systemSettingsURL) {
            _ = NSWorkspace.shared.open(PasteboardAccessSettings.legacySystemSettingsURL)
        }
    }
}
