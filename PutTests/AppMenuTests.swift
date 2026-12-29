import AppKit
import Testing

@testable import Put

@MainActor
struct AppMenuTests {
    @Test func preferencesIsEnabledWiredAndOpensSettings() throws {
        var opened = 0
        let controller = AppMenuController { opened += 1 }
        let menu = controller.makeMenu()
        let preferences = try #require(menu.items.first { $0.title == "Preferences…" })
        #expect(preferences.isEnabled)
        #expect(preferences.action != nil)
        #expect(preferences.target === controller)
        #expect(preferences.keyEquivalent == ",")
        #expect(preferences.keyEquivalentModifierMask.contains(.command))
        controller.openPreferences(nil)
        #expect(opened == 1)
    }

    @Test func aboutHelpAndQuitAreEnabled() throws {
        let menu = AppMenuController().makeMenu()

        let about = try #require(menu.items.first { $0.title == "About Put" })
        #expect(about.isEnabled)
        #expect(about.action != nil)

        let help = try #require(menu.items.first { $0.title == "Help" })
        let putHelp = try #require(help.submenu?.items.first { $0.title == "Put Help" })
        #expect(putHelp.isEnabled)
        #expect(putHelp.action != nil)
        #expect(
            AppMenuController.helpURL.absoluteString == "https://github.com/BrandonRoehl/Put#readme"
        )

        let quit = try #require(menu.items.first { $0.title == "Quit Put" })
        #expect(quit.isEnabled)
        #expect(quit.action != nil)
        #expect(quit.keyEquivalent == "q")
        #expect(quit.keyEquivalentModifierMask.contains(.command))
    }
}
