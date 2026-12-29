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
        self.historyCapacity = HistoryCapacity.validated(loadedCapacity)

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
        historyCapacity = HistoryCapacity.validated(loadedCapacity)
    }
}

extension GeneralSettingsModel {
    func setLaunchAtLoginEnabled(_ enabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(enabled)
        } catch {
            // Reflect the actual system state instead of throwing from the UI toggle.
        }
        let actual = launchAtLoginService.isEnabled
        do {
            try store.setLaunchAtLogin(actual)
        } catch {
            // The service remains authoritative; the model still reflects actual state.
        }
        launchAtLoginEnabled = actual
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
        persist({ try store.setAlwaysPastePlainText(enabled) }) {
            alwaysPastePlainText = enabled
            onAlwaysPastePlainTextChange(enabled)
        }
    }

    func setFileStorageMode(_ mode: FileStorageMode) {
        persist({ try store.setFileStorageMode(mode) }) {
            fileStorageMode = mode
        }
    }

    func setSoundEffectsEnabled(_ enabled: Bool) {
        persist({ try store.setSoundEffectsEnabled(enabled) }) {
            soundEffectsEnabled = enabled
        }
    }

    func setShowMenuBarIcon(_ visible: Bool) {
        persist({ try store.setShowMenuBarIcon(visible) }) {
            showMenuBarIcon = visible
            onMenuBarVisibilityChange(visible)
        }
    }

    /// Runs the store write first; publishes local state and side effects only on success.
    private func persist(_ write: () throws -> Void, then publish: () -> Void) {
        do {
            try write()
        } catch {
            return
        }
        publish()
    }

    func setHistoryCapacityIndex(_ index: Int) {
        let clamped = min(max(index, 0), HistoryCapacity.allowedCounts.count - 1)
        setHistoryCapacity(HistoryCapacity.allowedCounts[clamped])
    }

    func setHistoryCapacity(_ count: Int) {
        guard HistoryCapacity.isAllowed(count) else { return }
        do {
            try store.setHistoryCapacity(count)
        } catch {
            historyCapacity = HistoryCapacity.validated(
                (try? store.historyCapacity()) ?? historyCapacity
            )
            return
        }
        historyCapacity = count
        do {
            try store.trimClipboardHistory()
        } catch {
            // Capacity persisted; the stored setting still matches published state.
        }
        onDataChange()
    }

    @discardableResult
    func clearClipboardHistory() -> Int {
        do {
            let removed = try store.clearClipboardHistory()
            onDataChange()
            return removed
        } catch {
            return 0
        }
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
