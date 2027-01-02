import AppKit
import Testing

@testable import Put

extension SettingsSceneOpenerTests {
	@Test func openingRestoresHiddenAndMinimizedExistingSettingsWindow() {
		let application = FakeSettingsApplication()
		application.isHidden = true
		let settingsWindow = makeSpyWindow()
		settingsWindow.setMiniaturizedForTesting()
		settingsWindow.isOnActiveSpaceForTesting = true
		let scheduler = ScheduledWork()
		var openSettingsCallCount = 0
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: { openSettingsCallCount += 1 },
			scheduleAfterCurrentTurn: scheduler.schedule
		)
		opener.attach(settingsWindow)

		opener.open()

		#expect(openSettingsCallCount == 1)
		#expect(application.unhideCallCount == 1)
		#expect(!application.isHidden)
		#expect(settingsWindow.deminiaturizeCallCount == 1)
		#expect(!settingsWindow.isMiniaturized)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
		#expect(application.activateCallCount == 1)
		#expect(scheduler.pendingCount == 0)
	}

	@Test func deferredWindowConsumesPendingRequestOnAttachment() {
		let application = FakeSettingsApplication()
		application.isHidden = true
		let settingsWindow = makeSpyWindow()
		settingsWindow.isOnActiveSpaceForTesting = true
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)

		opener.open()

		#expect(application.unhideCallCount == 1)
		#expect(application.activateCallCount == 0)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 0)

		opener.attach(settingsWindow)

		#expect(application.activateCallCount == 1)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
	}

	@Test func attachingCurrentWindowTwiceDoesNotRepeatFocus() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow()
		settingsWindow.isOnActiveSpaceForTesting = true
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)
		opener.open()
		opener.attach(settingsWindow)

		opener.attach(settingsWindow)

		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
		#expect(application.activateCallCount == 1)
	}

	@Test func staleWindowDetachDoesNotClearCurrentWindow() {
		let application = FakeSettingsApplication()
		let oldWindow = makeSpyWindow()
		oldWindow.isOnActiveSpaceForTesting = true
		let currentWindow = makeSpyWindow()
		currentWindow.isOnActiveSpaceForTesting = true
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: { _ in }
		)
		opener.attach(oldWindow)
		opener.attach(currentWindow)

		opener.detach(oldWindow)
		opener.open()

		#expect(currentWindow.makeKeyAndOrderFrontCallCount == 1)
		#expect(oldWindow.makeKeyAndOrderFrontCallCount == 0)
	}

	@Test
	func followUpTemporarilyMovesOffSpaceWindowAndRestoresCollectionBehavior() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow()
		let originalBehavior: NSWindow.CollectionBehavior = [
			.managed, .fullScreenAuxiliary,
		]
		settingsWindow.collectionBehavior = originalBehavior
		let scheduler = ScheduledWork()
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: scheduler.schedule
		)
		opener.attach(settingsWindow)

		opener.open()
		#expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))

		scheduler.runNext()

		#expect(settingsWindow.collectionBehavior == originalBehavior)
	}

	@Test func rapidReopenRestoresSpaceBehaviorWithoutStaleWrite() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow()
		let originalBehavior: NSWindow.CollectionBehavior = [.managed]
		settingsWindow.collectionBehavior = originalBehavior
		let scheduler = ScheduledWork()
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: scheduler.schedule
		)
		opener.attach(settingsWindow)

		opener.open()
		opener.open()

		#expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))
		#expect(scheduler.pendingCount == 2)

		scheduler.runNext()
		#expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))

		scheduler.runNext()
		#expect(settingsWindow.collectionBehavior == originalBehavior)
	}

	@Test func detachingWindowRestoresItsPendingSpaceBehavior() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow()
		let originalBehavior: NSWindow.CollectionBehavior = [.managed]
		settingsWindow.collectionBehavior = originalBehavior
		let scheduler = ScheduledWork()
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: scheduler.schedule
		)
		opener.attach(settingsWindow)
		opener.open()
		#expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))

		opener.detach(settingsWindow)

		#expect(settingsWindow.collectionBehavior == originalBehavior)
		scheduler.runAll()
		#expect(settingsWindow.collectionBehavior == originalBehavior)
	}
}
