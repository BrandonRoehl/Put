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
    #if PUT_SPARKLE_SUPPORTED
        var updateController: UpdateController?
    #endif
    let settingsSceneModel = SettingsSceneModel()
    private lazy var settingsSceneOpener = SettingsSceneOpener()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        pasteboardAccessController?.stop()
        clipboardMonitor?.stop()
        mcpSettingsModel?.stopForTermination()
        #if PUT_SPARKLE_SUPPORTED
            updateController?.tearDown()
        #endif
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        syncSettingsModel?.requestRefresh()
        captureRulesModel?.refreshIcons()
        #if PUT_SPARKLE_SUPPORTED
            updateController?.handleAppActivation()
        #endif
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        #if PUT_SPARKLE_SUPPORTED
            updateController?.handleInteractiveUse()
        #endif
        overlayController?.handleReopen()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func showSettings() {
        dismissOverlayForSettings()
        settingsSceneOpener.open()
    }

    func dismissOverlayForSettings() {
        if overlayController?.isOpen == true {
            overlayController?.dismiss()
        }
    }
}
