import AppKit

/// Builds and presents the app menu shared by the status item and overlay ellipsis.
@MainActor
final class AppMenuController: NSObject {
    static let helpURL = URL(string: "https://github.com/BrandonRoehl/Put#readme")!

    func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "Put")
        menu.autoenablesItems = false

        let preferences = NSMenuItem(
            title: "Preferences…",
            action: nil,
            keyEquivalent: ","
        )
        preferences.keyEquivalentModifierMask = [.command]
        preferences.isEnabled = false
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

    @objc private func showAbout(_ sender: Any?) {
        NSApp.activate()
        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: "Put"
        ]
        if let icon = AppSymbols.image(
            named: AppSymbols.appSymbolName,
            pointSize: 96,
            template: false
        ) {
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
        NSWorkspace.shared.open(Self.helpURL)
    }

    @objc private func quitPut(_ sender: Any?) {
        NSApp.terminate(nil)
    }
}
