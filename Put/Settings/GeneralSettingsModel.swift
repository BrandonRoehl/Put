import Foundation
import Observation

/// Testable model driving the Settings → General tab.
@MainActor
@Observable
final class GeneralSettingsModel {
    private(set) var launchAtLoginEnabled: Bool
    private(set) var alwaysPastePlainText: Bool
    private(set) var fileStorageMode: FileStorageMode
    private(set) var soundEffectsEnabled: Bool
    private(set) var showMenuBarIcon: Bool
    private(set) var historyCapacity: Int
    private(set) var directPaste: DirectPasteSettings

    @ObservationIgnored private let store: any PutStore
    @ObservationIgnored private let launchAtLoginService: any LaunchAtLoginServicing
    @ObservationIgnored private let directPasteCoordinator: DirectPasteCoordinator?
    @ObservationIgnored private let accessController: PasteboardAccessController?
    @ObservationIgnored private let onAlwaysPastePlainTextChange: (Bool) -> Void
    @ObservationIgnored private let onMenuBarVisibilityChange: (Bool) -> Void
    @ObservationIgnored private let onDataChange: () -> Void

    init(
        store: any PutStore,
        launchAtLoginService: any LaunchAtLoginServicing,
        directPasteCoordinator: DirectPasteCoordinator? = nil,
        accessController: PasteboardAccessController? = nil,
        onAlwaysPastePlainTextChange: @escaping (Bool) -> Void = { _ in },
        onMenuBarVisibilityChange: @escaping (Bool) -> Void = { _ in },
        onDataChange: @escaping () -> Void = {}
    ) {
        self.store = store
        self.launchAtLoginService = launchAtLoginService
        self.directPasteCoordinator = directPasteCoordinator
        self.accessController = accessController
        self.onAlwaysPastePlainTextChange = onAlwaysPastePlainTextChange
        self.onMenuBarVisibilityChange = onMenuBarVisibilityChange
        self.onDataChange = onDataChange

        self.alwaysPastePlainText =
            (try? store.alwaysPastePlainText()) ?? GeneralSettingDefaults.alwaysPastePlainText
        self.fileStorageMode = (try? store.fileStorageMode()) ?? .reference
        self.soundEffectsEnabled =
            (try? store.soundEffectsEnabled()) ?? GeneralSettingDefaults.soundEffectsEnabled
        self.showMenuBarIcon =
            (try? store.showMenuBarIcon()) ?? GeneralSettingDefaults.showMenuBarIcon

        let loadedCapacity = (try? store.historyCapacity()) ?? HistoryCapacity.defaultCount
        self.historyCapacity =
            HistoryCapacity.allowedCounts.contains(loadedCapacity)
            ? loadedCapacity
            : HistoryCapacity.defaultCount

        let supported = directPasteCoordinator?.isSupported ?? DirectPasteSupport.isSupported
        if supported {
            let enabled =
                (try? store.directPasteEnabled()) ?? DirectPasteSettings.defaultEnabled
            self.directPaste = DirectPasteSettings(
                isSupported: true,
                isEnabled: enabled,
                isAccessibilityGranted: false
            )
        } else {
            self.directPaste = DirectPasteSettings(status: .unsupported)
        }

        let storedLaunch: String?
        do {
            storedLaunch = try store.setting(forKey: GeneralSettingKeys.launchAtLogin)
        } catch {
            storedLaunch = nil
        }
        if storedLaunch != nil {
            let actual = launchAtLoginService.isEnabled
            self.launchAtLoginEnabled = actual
            try? store.setLaunchAtLogin(actual)
        } else {
            do {
                try launchAtLoginService.setEnabled(GeneralSettingDefaults.launchAtLogin)
            } catch {
                // Registration can fail; the checkbox reflects the actual system status.
            }
            let actual = launchAtLoginService.isEnabled
            self.launchAtLoginEnabled = actual
            try? store.setLaunchAtLogin(actual)
        }
    }

    var historyCapacityIndex: Int {
        HistoryCapacity.index(for: historyCapacity)
    }

    var pasteboardAccessSettings: PasteboardAccessSettings {
        PasteboardAccessSettings(status: accessController?.status ?? .notRequestedYet)
    }

    /// Reloads synchronized values changed by remote projection application.
    func refreshFromStore() {
        let loadedCapacity = (try? store.historyCapacity()) ?? HistoryCapacity.defaultCount
        historyCapacity =
            HistoryCapacity.allowedCounts.contains(loadedCapacity)
            ? loadedCapacity
            : HistoryCapacity.defaultCount
    }
}

extension GeneralSettingsModel {
    func setLaunchAtLoginEnabled(_ enabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(enabled)
        } catch {
            // Reflect the actual system state instead of throwing from the UI toggle.
        }
        launchAtLoginEnabled = launchAtLoginService.isEnabled
        try? store.setLaunchAtLogin(launchAtLoginEnabled)
    }

    /// Re-reads Direct Paste status without requesting Accessibility permission.
    func refreshDirectPasteStatus() {
        guard let directPasteCoordinator else { return }
        directPaste = directPasteCoordinator.settings()
    }

    func setDirectPasteEnabled(_ enabled: Bool) {
        directPasteCoordinator?.trySetEnabled(enabled)
        refreshDirectPasteStatus()
    }

    func openAccessibilitySystemSettings() {
        directPasteCoordinator?.openSystemSettings()
    }

    func setAlwaysPastePlainText(_ enabled: Bool) {
        alwaysPastePlainText = enabled
        try? store.setAlwaysPastePlainText(enabled)
        onAlwaysPastePlainTextChange(enabled)
    }

    func setFileStorageMode(_ mode: FileStorageMode) {
        fileStorageMode = mode
        try? store.setFileStorageMode(mode)
    }

    func setSoundEffectsEnabled(_ enabled: Bool) {
        soundEffectsEnabled = enabled
        try? store.setSoundEffectsEnabled(enabled)
    }

    func setShowMenuBarIcon(_ visible: Bool) {
        showMenuBarIcon = visible
        try? store.setShowMenuBarIcon(visible)
        onMenuBarVisibilityChange(visible)
    }

    func setHistoryCapacityIndex(_ index: Int) {
        let clamped = min(max(index, 0), HistoryCapacity.allowedCounts.count - 1)
        setHistoryCapacity(HistoryCapacity.allowedCounts[clamped])
    }

    func setHistoryCapacity(_ count: Int) {
        guard HistoryCapacity.allowedCounts.contains(count) else { return }
        do {
            try store.setHistoryCapacity(count)
            try store.trimClipboardHistory()
            historyCapacity = count
        } catch {
            // Capacity is best-effort; keep showing the stored value after a failed save.
            historyCapacity = (try? store.historyCapacity()) ?? historyCapacity
        }
        onDataChange()
    }

    @discardableResult
    func clearClipboardHistory() -> Int {
        let removed = (try? store.clearClipboardHistory()) ?? 0
        onDataChange()
        return removed
    }

    func openPasteboardSystemSettings() {
        accessController?.openSystemSettings()
    }
}

private extension DirectPasteCoordinator {
    func trySetEnabled(_ enabled: Bool) {
        do {
            try setEnabled(enabled)
        } catch {
            // Persisting the toggle failure leaves the coordinator's status unchanged.
        }
    }
}
