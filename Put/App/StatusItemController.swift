import AppKit

/// Owns the menu bar status item and its left/right click behavior.
@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let menuController: AppMenuController
    private let onToggleOverlay: () -> Void

    init(menuController: AppMenuController, onToggleOverlay: @escaping () -> Void) {
        self.menuController = menuController
        self.onToggleOverlay = onToggleOverlay
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        configureButton()
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = AppSymbols.image(
            named: AppSymbols.appSymbolName,
            pointSize: 15,
            template: true
        )
        button.imageScaling = .scaleProportionallyDown
        button.toolTip = "Put"
        button.setAccessibilityLabel("Put")
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isRightClick =
            event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        if isRightClick {
            showMenu()
        } else {
            onToggleOverlay()
        }
    }

    private func showMenu() {
        let menu = menuController.makeMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }
}
