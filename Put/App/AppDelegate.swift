import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let overlayStore = OverlayStore()
    private var menuController: AppMenuController?
    private var overlayController: OverlayController?
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let launchReason = LaunchReason.current()

        let menuController = AppMenuController()
        self.menuController = menuController

        let overlayController = OverlayController(
            store: overlayStore,
            menuController: menuController
        )
        self.overlayController = overlayController

        let statusItemController = StatusItemController(
            menuController: menuController
        ) { [weak self] in
            self?.overlayController?.toggle()
        }
        self.statusItemController = statusItemController

        if launchReason == .manual {
            overlayController.present()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
