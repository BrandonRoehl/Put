import AppKit
import SwiftUI

/// Owns the single fixed 660×500 Settings window and presents it from the app menu.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let generalModel: GeneralSettingsModel
    private let shortcutsModel: ShortcutsSettingsModel
    private let rulesModel: CaptureRulesModel
    private let syncModel: SyncSettingsModel
    private var window: NSWindow?

    init(
        generalModel: GeneralSettingsModel,
        shortcutsModel: ShortcutsSettingsModel,
        rulesModel: CaptureRulesModel,
        syncModel: SyncSettingsModel
    ) {
        self.generalModel = generalModel
        self.shortcutsModel = shortcutsModel
        self.rulesModel = rulesModel
        self.syncModel = syncModel
        super.init()
    }

    func show() {
        let existing = window
        let window = existing ?? makeWindow()
        if !window.isVisible {
            if existing != nil {
                window.contentView = makeContent()
                window.setContentSize(SettingsChrome.contentSize)
            }
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let size = SettingsChrome.contentSize
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.isRestorable = false
        window.delegate = self
        window.contentMinSize = size
        window.contentMaxSize = size
        window.setContentSize(size)
        window.contentView = makeContent()
        self.window = window
        return window
    }

    private func makeContent() -> NSView {
        NSHostingView(
            rootView: SettingsRootView(
                generalModel: generalModel,
                shortcutsModel: shortcutsModel,
                rulesModel: rulesModel,
                syncModel: syncModel
            )
        )
    }
}
