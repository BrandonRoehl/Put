import AppKit
import Foundation

extension AppDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let launchReason = LaunchReason.current()
        if launchReason == .manual {
            overlayController?.present(preferClipboardHistory: true)
        }
        Task { @MainActor [weak self] in
            await self?.syncSettingsModel?.restoreIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pasteboardAccessController?.stop()
        clipboardMonitor?.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        syncSettingsModel?.refreshNow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func showSettings() {
        settingsSceneHost?.show()
    }
}
