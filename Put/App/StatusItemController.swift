import AppKit

/// Owns the menu bar status item and its left/right click behavior.
final class StatusItemController: NSObject {
    private let menuController: AppMenuController
    private let onDismissOverlay: () -> Void
    private let onToggleOverlay: () -> Void
    private var statusItem: NSStatusItem?
    private(set) var isVisible: Bool

    init(
        menuController: AppMenuController,
        isVisible: Bool = true,
        onDismissOverlay: @escaping () -> Void = {},
        onToggleOverlay: @escaping () -> Void
    ) {
        self.menuController = menuController
        self.onDismissOverlay = onDismissOverlay
        self.onToggleOverlay = onToggleOverlay
        self.isVisible = isVisible
        super.init()
        if isVisible {
            installStatusItem()
        }
    }

    /// Hides or shows the menu bar icon; global hotkeys remain independent.
    func setVisible(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible
        if visible {
            installStatusItem()
        } else {
            removeStatusItem()
        }
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        guard let button = item.button else { return }
        button.image = AppSymbols.appTitlebarImage(pointSize: 18)
        button.imageScaling = .scaleProportionallyDown
        button.toolTip = "Put"
        button.setAccessibilityLabel("Put")
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func removeStatusItem() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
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
        onDismissOverlay()
        guard let statusItem else { return }
        let menu = menuController.makeMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }
}
