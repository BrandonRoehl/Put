import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    var overlayStore: OverlayStore?
    var menuController: AppMenuController?
    var overlayController: OverlayController?
    var statusItemController: StatusItemController?
    var clipboardMonitor: ClipboardMonitor?
    var pasteboardAccessController: PasteboardAccessController?
    var toastController: ToastController?
    var hotKeyCenter: GlobalHotKeyCenter?
    var directPaste: DirectPasteCoordinator?
    var generalSettingsModel: GeneralSettingsModel?
    var captureRulesModel: CaptureRulesModel?
    var shortcutsSettingsModel: ShortcutsSettingsModel?
    var syncSettingsModel: SyncSettingsModel?
    var mcpSettingsModel: MCPSettingsModel?
    let settingsSceneModel = SettingsSceneModel()
    private lazy var settingsSceneOpener = SettingsSceneOpener()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        pasteboardAccessController?.stop()
        clipboardMonitor?.stop()
        mcpSettingsModel?.stopForTermination()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        syncSettingsModel?.requestRefresh()
        captureRulesModel?.refreshIcons()
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        overlayController?.handleReopen()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func showSettings() {
        overlayController?.dismiss()
        settingsSceneOpener.open()
    }
}
