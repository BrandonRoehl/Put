import AppKit
import Testing

@testable import Put

extension SettingsSceneOpenerTests {
	@Test func openingRestoresHiddenAndMinimizedExistingSettingsWindow() {
		let application = FakeSettingsApplication()
		application.isHidden = true
		let settingsWindow = makeSpyWindow(
			identifier: SettingsSceneOpener.swiftUISettingsSceneWindowIdentifier
		)
		settingsWindow.setMiniaturizedForTesting()
		settingsWindow.isOnActiveSpaceForTesting = true
		application.windows = [settingsWindow]
		let scheduler = ScheduledWork()
		var openSettingsCallCount = 0
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: { openSettingsCallCount += 1 },
			scheduleAfterCurrentTurn: scheduler.schedule
		)

		opener.open()

		#expect(openSettingsCallCount == 1)
		#expect(application.unhideCallCount == 1)
		#expect(!application.isHidden)
		#expect(application.windows.count == 1)
		#expect(settingsWindow.deminiaturizeCallCount == 1)
		#expect(!settingsWindow.isMiniaturized)
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
		#expect(scheduler.pendingCount == 1)
	}

	@Test func scheduledFollowUpFocusesSettingsWindowCreatedAfterOpenReturns() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow(
			identifier: SettingsSceneOpener.swiftUISettingsSceneWindowIdentifier
		)
		let scheduler = ScheduledWork()
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: scheduler.schedule
		)

		opener.open()
		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 0)

		application.windows.append(settingsWindow)
		scheduler.runNext()

		#expect(settingsWindow.makeKeyAndOrderFrontCallCount == 1)
		#expect(settingsWindow.orderFrontRegardlessCallCount == 1)
	}

	@Test
	func followUpTemporarilyMovesOffSpaceWindowAndRestoresCollectionBehavior() {
		let application = FakeSettingsApplication()
		let settingsWindow = makeSpyWindow(
			identifier: SettingsSceneOpener.swiftUISettingsSceneWindowIdentifier
		)
		let originalBehavior: NSWindow.CollectionBehavior = [
			.managed, .fullScreenAuxiliary,
		]
		settingsWindow.collectionBehavior = originalBehavior
		application.windows = [settingsWindow]
		let scheduler = ScheduledWork()
		let opener = SettingsSceneOpener(
			application: application,
			openSettingsWindow: {},
			scheduleAfterCurrentTurn: scheduler.schedule
		)

		opener.open()
		#expect(settingsWindow.collectionBehavior.contains(.moveToActiveSpace))

		scheduler.runNext()

		#expect(settingsWindow.collectionBehavior == originalBehavior)
	}
}
