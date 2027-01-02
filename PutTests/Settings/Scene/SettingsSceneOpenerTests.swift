import AppKit
import Testing

@testable import Put

struct SettingsSceneOpenerTests {
	@Test func resolvesOpenSettingsAction() {
		#expect(SettingsSceneOpener().isReady)
	}

	@Test func attachesAndDetachesCurrentSettingsWindowIdentity() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow()
		let otherWindow = makeSpyWindow()
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)

		opener.attach(settingsWindow)

		#expect(opener.isSettingsWindow(settingsWindow))
		#expect(!opener.isSettingsWindow(otherWindow))

		opener.detach(settingsWindow)

		#expect(!opener.isSettingsWindow(settingsWindow))
	}

	@Test func attachingConfiguresResizableWindowWithMinimumSize() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow()
		settingsWindow.contentMinSize = .zero
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)

		opener.attach(settingsWindow)

		#expect(settingsWindow.styleMask.contains(.resizable))
		#expect(settingsWindow.contentMinSize == SettingsWindowMetrics.minSize)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 0)
		#expect(application.activateCallCount == 0)
	}

	@Test func openingActivatesPutAndFocusesAttachedSettingsWindow() {
		let application = FakeSettingsApplication()
		let otherWindow = makeSpyWindow()
		application.windows = [otherWindow]
		let settingsWindow = makeSpyWindow()
		settingsWindow.level = .floating
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)
		opener.attach(settingsWindow)

		opener.open()

		#expect(application.activateCallCount == 1)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
		#expect(settingsWindow.orderFrontRegardlessCallCount == 0)
		#expect(otherWindow.makeKeyAndOrderFrontCallCount == 0)
		#expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))
		#expect(settingsWindow.level == .normal)
	}

	@Test func openingAlreadyKeyActiveWindowDoesNotRequestFocusOrActivation() {
		let application = FakeSettingsApplication()
		application.isActive = true
		let settingsWindow = makeSpyWindow()
		let originalBehavior: NSWindow.CollectionBehavior = [.managed]
		settingsWindow.collectionBehavior = originalBehavior
		settingsWindow.isOnActiveSpaceForTesting = true
		settingsWindow.setKeyWindowForTesting()
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)
		opener.attach(settingsWindow)

		opener.open()

		#expect(application.activateCallCount == 0)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 0)
		#expect(settingsWindow.orderFrontRegardlessCallCount == 0)
		#expect(settingsWindow.collectionBehavior == originalBehavior)
	}

	@Test func openingOnActiveSpaceLeavesCollectionBehaviorUnchanged() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow()
		let originalBehavior: NSWindow.CollectionBehavior = [.managed]
		settingsWindow.collectionBehavior = originalBehavior
		settingsWindow.isOnActiveSpaceForTesting = true
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)
		opener.attach(settingsWindow)

		opener.open()

		#expect(settingsWindow.collectionBehavior == originalBehavior)
	}
}
