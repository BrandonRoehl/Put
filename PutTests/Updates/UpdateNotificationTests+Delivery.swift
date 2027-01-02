import Foundation
import Testing

@testable import Put

extension UpdateNotificationTests {
	@Test
	func clickQueuesOneColdLaunchIntentAndRoutesStaleClickToCurrentController()
		async
	{
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: defaults
		)
		service.simulateClick(identifier: "com.brandonroehl.Put.update.43")
		service.simulateClick(identifier: "com.brandonroehl.Put.update.44")
		#expect(adapter.checkCount == 0)

		controller.start()
		await controller.waitForNotificationWork()
		#expect(adapter.checkCount == 1)
		#expect(adapter.startCount == 1)

		let current = offer("1.5.0", build: "45")
		adapter.emit(.willHandleUpdate(current, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
		adapter.emit(.willHandleUpdate(current, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		let checksBeforeStaleClick = adapter.checkCount
		service.simulateClick(identifier: "com.brandonroehl.Put.update.43")
		await controller.waitForNotificationWork()
		#expect(adapter.checkCount == checksBeforeStaleClick + 1)
		#expect(controller.offer == current)
	}

	@Test func replacementDuringSuspendedAddRemovesStaleRequestThenAddsCurrent()
		async
	{
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		service.suspendAdds = true
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: defaults
		)
		controller.start()
		await controller.waitForNotificationWork()

		let first = offer("1.3.0", build: "43")
		adapter.emit(.willHandleUpdate(first, handleShowingUpdate: false))
		await service.addStarted.wait()
		#expect(
			service.addCalls.map(\.identifier) == [
				"com.brandonroehl.Put.update.43"
			]
		)

		let second = offer("1.4.0", build: "44")
		adapter.emit(.willHandleUpdate(second, handleShowingUpdate: false))
		service.suspendAdds = false
		service.releaseAdd()
		await controller.waitForNotificationWork()

		#expect(
			service.addCalls.map(\.identifier) == [
				"com.brandonroehl.Put.update.43",
				"com.brandonroehl.Put.update.44",
			]
		)
		#expect(service.pending["com.brandonroehl.Put.update.43"] == nil)
		#expect(service.pending["com.brandonroehl.Put.update.44"] != nil)
		#expect(
			service.removedPending.contains("com.brandonroehl.Put.update.43")
		)
	}

	@Test func failedAddIsRetryableAndTeardownCleansAcceptedStaleRequest() async
	{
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

		service.addError = NSError(domain: "test", code: 1)
		let offered = offer("1.3.0", build: "43")
		adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		#expect(service.addCalls.count == 1)
		#expect(service.pending.isEmpty)

		service.addError = nil
		controller.handleAppActivation()
		await controller.waitForNotificationWork()
		#expect(service.addCalls.count == 2)
		#expect(service.pending["com.brandonroehl.Put.update.43"] != nil)

		let late = offer("1.4.0", build: "44")
		service.suspendAdds = true
		service.addStarted.reset()
		adapter.emit(.willHandleUpdate(late, handleShowingUpdate: false))
		await service.addStarted.wait()
		controller.tearDown()
		service.suspendAdds = false
		service.releaseAdd()
		await controller.waitForNotificationWork()
		#expect(service.pending["com.brandonroehl.Put.update.44"] == nil)
	}
}
