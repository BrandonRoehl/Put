import Foundation
import Testing

@testable import Put

extension UpdateNotificationTests {
	@Test func scheduledOfferSchedulesExactCopyOnceAcrossRelaunch() async {
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: defaults
		)
		controller.start()
		await controller.waitForNotificationWork()

		let offered = offer("1.3.0", build: "43")
		adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
		await controller.waitForNotificationWork()

		#expect(service.addCalls.count == 1)
		let request = try! #require(service.addCalls.first)
		#expect(request.identifier == "com.brandonroehl.Put.update.43")
		#expect(request.title == "Put 1.3.0 is available")
		#expect(request.body == "Click to review and install the update.")
		#expect(service.pending[request.identifier] == request)
		service.deliverPending()

		let adapter2 = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller2 = UpdateController(
			adapter: adapter2,
			notificationService: service,
			defaults: defaults
		)
		controller2.start()
		await controller2.waitForNotificationWork()
		adapter2.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
		await controller2.waitForNotificationWork()
		#expect(service.addCalls.count == 1)
		#expect(service.delivered[request.identifier] == request)
	}

	@Test func userInitiatedCheckNeverSchedulesNotification() async {
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: defaults
		)
		controller.start()
		await controller.waitForNotificationWork()

		adapter.emit(
			.willHandleUpdate(
				offer("1.3.0", build: "43", userInitiated: true),
				handleShowingUpdate: true
			)
		)
		await controller.waitForNotificationWork()
		#expect(service.addCalls.isEmpty)
	}

	@Test func automaticInstallCoalescesIntoOneReadyNotificationWhenStaged()
		async throws
	{
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		let adapter = FakeUpdateAdapter(
			canCheckForUpdates: true,
			automaticallyChecksForUpdates: true,
			automaticallyDownloadsUpdates: true
		)
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: defaults
		)
		controller.start()
		await controller.waitForNotificationWork()

		let downloading = offer("1.3.0", build: "43", stage: .notDownloaded)
		adapter.emit(.willHandleUpdate(downloading, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		#expect(service.addCalls.isEmpty)

		let downloaded = offer("1.3.0", build: "43", stage: .downloaded)
		adapter.emit(.willHandleUpdate(downloaded, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		#expect(service.addCalls.isEmpty)

		let installing = offer("1.3.0", build: "43", stage: .installing)
		adapter.emit(.willHandleUpdate(installing, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		#expect(service.addCalls.count == 1)
		let request = try #require(service.addCalls.first)
		#expect(request.title == "Put 1.3.0 is ready to restart")
		#expect(request.body == "Click to review and install the update.")

		adapter.emit(.willHandleUpdate(installing, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		#expect(service.addCalls.count == 1)
	}

	@Test func disablingRemindersPersistsAcrossRelaunch() async {
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: defaults
		)
		controller.start()
		await controller.waitForNotificationWork()
		controller.setUpdateRemindersEnabled(false)
		await controller.waitForNotificationWork()

		let controller2 = UpdateController(
			adapter: FakeUpdateAdapter(canCheckForUpdates: true),
			notificationService: service,
			defaults: defaults
		)
		#expect(!controller2.updateRemindersEnabled)
	}
}
