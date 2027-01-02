import AppKit
import Testing

@testable import Put

struct SettingsSceneOpenerTests {
	@Test func resolvesOpenSettingsAction() {
		#expect(SettingsSceneOpener().isReady)
	}

	@Test func openingActivatesPutAndFocusesNewSettingsWindow() {
		let application = FakeSettingsApplication()
		let otherWindow = makeSpyWindow()
		let settingsWindow = makeSpyWindow(
			identifier: SettingsSceneOpener.swiftUISettingsSceneWindowIdentifier
		)
		settingsWindow.level = .floating
		application.windows = [otherWindow]
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: { application.windows.append(settingsWindow) },
			scheduleAfterCurrentTurn: { _ in }
		)

		opener.open()

		#expect(application.activateCallCount >= 1)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
		#expect(settingsWindow.orderFrontRegardlessCallCount == 1)
		#expect(otherWindow.makeKeyAndOrderFrontCallCount == 0)
		#expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))
		#expect(settingsWindow.level == .normal)
	}

	@Test func openingOnActiveSpaceLeavesCollectionBehaviorUnchanged() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow(
			identifier: SettingsSceneOpener.swiftUISettingsSceneWindowIdentifier
		)
		let originalBehavior: NSWindow.CollectionBehavior = [.managed]
		settingsWindow.collectionBehavior = originalBehavior
		settingsWindow.isOnActiveSpaceForTesting = true
		application.windows = [settingsWindow]
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)

		opener.open()

		#expect(settingsWindow.collectionBehavior == originalBehavior)
	}
}
