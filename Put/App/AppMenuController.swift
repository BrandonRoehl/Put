import AppKit

/// Builds and presents the app menu shared by the status item and overlay ellipsis.
final class AppMenuController: NSObject {
    static let helpURL = URL(string: "https://github.com/BrandonRoehl/Put#readme")!
    private let onOpenSettings: () -> Void
    #if PUT_SPARKLE_SUPPORTED
        private let updateController: UpdateController?
    #endif
    var onMenuAction: (() -> Void)?

    #if PUT_SPARKLE_SUPPORTED
        init(
            updateController: UpdateController? = nil,
            onOpenSettings: @escaping () -> Void = {}
        ) {
            self.updateController = updateController
            self.onOpenSettings = onOpenSettings
            super.init()
        }
    #else
        init(onOpenSettings: @escaping () -> Void = {}) {
            self.onOpenSettings = onOpenSettings
            super.init()
        }
    #endif

    func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "Put")
        menu.autoenablesItems = false

        let preferences = NSMenuItem(
            title: "Preferences…",
            action: #selector(openPreferences(_:)),
            keyEquivalent: ","
        )
        preferences.keyEquivalentModifierMask = [.command]
        preferences.target = self
        preferences.isEnabled = true
        menu.addItem(preferences)

        menu.addItem(.separator())

        let about = NSMenuItem(
            title: "About Put",
            action: #selector(showAbout(_:)),
            keyEquivalent: ""
        )
        about.target = self
        about.isEnabled = true
        menu.addItem(about)

        #if PUT_SPARKLE_SUPPORTED
            if let updateController {
                let checkForUpdates = NSMenuItem(
                    title: updateController.menuTitle,
                    action: #selector(checkForUpdates(_:)),
                    keyEquivalent: ""
                )
                checkForUpdates.target = self
                checkForUpdates.isEnabled = updateController.canPerformPrimaryAction
                if !updateController.isAvailable {
                    checkForUpdates.toolTip = updateController.unavailableReason
                }
                menu.addItem(checkForUpdates)
            }
        #endif

        menu.addItem(.separator())

        let help = NSMenuItem(title: "Help", action: nil, keyEquivalent: "")
        help.isEnabled = true
        let helpMenu = NSMenu(title: "Help")
        helpMenu.autoenablesItems = false
        let putHelp = NSMenuItem(
            title: "Put Help",
            action: #selector(openHelp(_:)),
            keyEquivalent: ""
        )
        putHelp.target = self
        putHelp.isEnabled = true
        helpMenu.addItem(putHelp)
        help.submenu = helpMenu
        menu.addItem(help)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "Quit Put",
            action: #selector(quitPut(_:)),
            keyEquivalent: "q"
        )
        quit.keyEquivalentModifierMask = [.command]
        quit.target = self
        quit.isEnabled = true
        menu.addItem(quit)

        return menu
    }

    func popUp(atScreenPoint point: NSPoint) {
        let menu = makeMenu()
        menu.popUp(positioning: nil, at: point, in: nil)
    }

    @objc func openPreferences(_ sender: Any?) {
        onMenuAction?()
        onOpenSettings()
    }

    #if PUT_SPARKLE_SUPPORTED
        @objc private func checkForUpdates(_ sender: Any?) {
            guard let updateController, updateController.canPerformPrimaryAction else { return }
            onMenuAction?()
            updateController.checkForUpdates()
        }
    #endif

    @objc private func showAbout(_ sender: Any?) {
        onMenuAction?()
        NSApp.activate()
        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: "Put"
        ]
        if let icon = NSApp.applicationIconImage {
            options[.applicationIcon] = icon
        }
        let info = Bundle.main.infoDictionary
        if let shortVersion = info?["CFBundleShortVersionString"] as? String {
            options[.applicationVersion] = shortVersion
        }
        if let buildVersion = info?["CFBundleVersion"] as? String {
            options[.version] = buildVersion
        }
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    @objc private func openHelp(_ sender: Any?) {
        onMenuAction?()
        NSWorkspace.shared.open(Self.helpURL)
    }

    @objc private func quitPut(_ sender: Any?) {
        NSApp.terminate(nil)
    }
}
