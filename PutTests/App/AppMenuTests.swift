import AppKit
import Testing

@testable import Put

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

    @Test func checkForUpdatesAppearsBelowAboutWithExplicitTargetAndOrder() throws {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let updateController = UpdateController(adapter: adapter)
        updateController.start()
        let controller = AppMenuController(updateController: updateController)
        let menu = controller.makeMenu()
        let titles = menu.items.map(\.title)

        let aboutIndex = try #require(titles.firstIndex(of: "About Put"))
        let checkIndex = try #require(titles.firstIndex(of: "Check for Updates…"))
        #expect(checkIndex == aboutIndex + 1)
        #expect(menu.items[checkIndex + 1].isSeparatorItem)

        let check = menu.items[checkIndex]
        #expect(check.isEnabled)
        #expect(check.action != nil)
        #expect(check.target === controller)
        #expect(check.keyEquivalent.isEmpty)
    }

    @Test func checkForUpdatesCallsMenuActionBeforePresentingAndCanBeCanceled() throws {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let updateController = UpdateController(adapter: adapter)
        updateController.start()
        var events: [String] = []
        let controller = AppMenuController(updateController: updateController) {}
        controller.onMenuAction = { events.append("menuAction") }
        adapter.onCheck = { events.append("check") }
        let menu = controller.makeMenu()
        let checkIndex = try #require(menu.items.firstIndex { $0.title == "Check for Updates…" })

        menu.performActionForItem(at: checkIndex)
        #expect(adapter.checkCount == 1)
        #expect(events == ["menuAction", "check"])

        adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
        adapter.setCanCheck(false)
        let rebuilt = controller.makeMenu()
        let rebuiltIndex = try #require(rebuilt.items.firstIndex { $0.title == "Check for Updates…" })
        #expect(!rebuilt.items[rebuiltIndex].isEnabled)
        rebuilt.performActionForItem(at: rebuiltIndex)
        #expect(adapter.checkCount == 1)
        #expect(events == ["menuAction", "check"])
    }

    @Test func repeatedMenuActivationDoesNotCreateAnotherControllerAndTracksLiveState() throws {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let updateController = UpdateController(adapter: adapter)
        updateController.start()
        let controller = AppMenuController(updateController: updateController)
        let menu = controller.makeMenu()
        let checkIndex = try #require(menu.items.firstIndex { $0.title == "Check for Updates…" })

        menu.performActionForItem(at: checkIndex)
        menu.performActionForItem(at: checkIndex)
        #expect(adapter.startCount == 1)
        #expect(adapter.checkCount == 1)
        let checkingMenu = controller.makeMenu()
        let checking = try #require(checkingMenu.items.first { $0.title == "Checking for Updates…" })
        #expect(!checking.isEnabled)

        adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
        let rebuilt = controller.makeMenu()
        let rebuiltCheck = try #require(rebuilt.items.first { $0.title == "Check for Updates…" })
        #expect(rebuiltCheck.isEnabled)
        let rebuiltIndex = try #require(rebuilt.items.firstIndex { $0.title == "Check for Updates…" })
        rebuilt.performActionForItem(at: rebuiltIndex)
        #expect(adapter.checkCount == 2)

        adapter.setCanCheck(false)
        adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
        let disabledMenu = controller.makeMenu()
        let disabledCheck = try #require(disabledMenu.items.first { $0.title == "Check for Updates…" })
        #expect(!disabledCheck.isEnabled)

        adapter.setCanCheck(true)
        let enabledMenu = controller.makeMenu()
        let enabledCheck = try #require(enabledMenu.items.first { $0.title == "Check for Updates…" })
        #expect(enabledCheck.isEnabled)
    }

    @Test func unavailableUpdatesShowDisabledItemWithReason() throws {
        let updateController = UpdateController(unavailableReason: "Updates are inactive in development builds.")
        let controller = AppMenuController(updateController: updateController)
        let menu = controller.makeMenu()
        let check = try #require(menu.items.first { $0.title == "Check for Updates…" })
        #expect(!check.isEnabled)
        #expect(check.toolTip == "Updates are inactive in development builds.")
    }

    @Test func buildingMenusNeverStartsCheckAndOfferShowsUpdateTitle() throws {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let updateController = UpdateController(adapter: adapter)
        updateController.start()
        let controller = AppMenuController(updateController: updateController)

        _ = controller.makeMenu()
        _ = controller.makeMenu()
        #expect(adapter.checkCount == 0)

        let offered = UpdateOffer(
            displayVersion: "1.3.0",
            buildVersion: "43",
            stage: .notDownloaded,
            userInitiated: false
        )
        adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
        let menu = controller.makeMenu()
        let item = try #require(menu.items.first { $0.title == "Update to 1.3.0…" })
        #expect(item.isEnabled)

        let installing = UpdateOffer(
            displayVersion: "1.3.0",
            buildVersion: "43",
            stage: .installing,
            userInitiated: false
        )
        adapter.emit(.willHandleUpdate(installing, handleShowingUpdate: false))
        let restartMenu = controller.makeMenu()
        let restart = try #require(restartMenu.items.first { $0.title == "Restart to Update to 1.3.0…" })
        #expect(restart.isEnabled)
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
