import Foundation
import Observation

/// Testable model driving the Settings → General tab.
@Observable
final class GeneralSettingsModel {
    var launchAtLoginEnabled: Bool
    var alwaysPastePlainText: Bool
    var fileStorageMode: FileStorageMode
    var pasteImagesAsFiles: Bool
    var soundEffectsEnabled: Bool
    var showMenuBarIcon: Bool
    var showPutDuringScreenSharing: Bool
    var historyCapacity: Int
    var directPaste: DirectPasteSettings

    @ObservationIgnored let store: any PutStore
    @ObservationIgnored let launchAtLoginService: any LaunchAtLoginServicing
    @ObservationIgnored let directPasteCoordinator: DirectPasteCoordinator?
    @ObservationIgnored let accessController: PasteboardAccessController?
    @ObservationIgnored let onAlwaysPastePlainTextChange: (Bool) -> Void
    @ObservationIgnored let onMenuBarVisibilityChange: (Bool) -> Void
    @ObservationIgnored let onScreenSharingVisibilityChange: (Bool) -> Void
    @ObservationIgnored let onDataChange: () -> Void

    init(
        store: any PutStore,
        launchAtLoginService: any LaunchAtLoginServicing,
        directPasteCoordinator: DirectPasteCoordinator? = nil,
        accessController: PasteboardAccessController? = nil,
        onAlwaysPastePlainTextChange: @escaping (Bool) -> Void = { _ in },
        onMenuBarVisibilityChange: @escaping (Bool) -> Void = { _ in },
        onScreenSharingVisibilityChange: @escaping (Bool) -> Void = { _ in },
        onDataChange: @escaping () -> Void = {}
    ) {
        self.store = store
        self.launchAtLoginService = launchAtLoginService
        self.directPasteCoordinator = directPasteCoordinator
        self.accessController = accessController
        self.onAlwaysPastePlainTextChange = onAlwaysPastePlainTextChange
        self.onMenuBarVisibilityChange = onMenuBarVisibilityChange
        self.onScreenSharingVisibilityChange = onScreenSharingVisibilityChange
        self.onDataChange = onDataChange

        self.alwaysPastePlainText =
            (try? store.alwaysPastePlainText()) ?? GeneralSettingDefaults.alwaysPastePlainText
        self.fileStorageMode = (try? store.fileStorageMode()) ?? .reference
        self.pasteImagesAsFiles =
            (try? store.pasteImagesAsFiles()) ?? GeneralSettingDefaults.pasteImagesAsFiles
        self.soundEffectsEnabled =
            (try? store.soundEffectsEnabled()) ?? GeneralSettingDefaults.soundEffectsEnabled
        self.showMenuBarIcon =
            (try? store.showMenuBarIcon()) ?? GeneralSettingDefaults.showMenuBarIcon
        self.showPutDuringScreenSharing =
            (try? store.showPutDuringScreenSharing())
            ?? GeneralSettingDefaults.showPutDuringScreenSharing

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
