import Foundation
import Testing

@testable import Put

extension UpdateNotificationTests {
	@Test func replacementAndAttentionRemoveOnlyMatchingPutAlerts() async {
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		service.pending["unrelated.pending"] = UpdateNotificationRequest(
			identifier: "unrelated.pending",
			title: "Other",
			body: "Other"
		)
		service.delivered["unrelated.delivered"] = UpdateNotificationRequest(
			identifier: "unrelated.delivered",
			title: "Other",
			body: "Other"
		)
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
		await controller.waitForNotificationWork()
		#expect(service.pending["com.brandonroehl.Put.update.43"] != nil)

		let second = offer("1.4.0", build: "44")
		adapter.emit(.willHandleUpdate(second, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		#expect(service.pending["com.brandonroehl.Put.update.43"] == nil)
		#expect(service.pending["com.brandonroehl.Put.update.44"] != nil)
		#expect(service.pending["unrelated.pending"] != nil)
		#expect(service.delivered["unrelated.delivered"] != nil)

		service.deliverPending()
		adapter.emit(.didReceiveUserAttention(second))
		await controller.waitForNotificationWork()
		#expect(service.delivered["com.brandonroehl.Put.update.44"] == nil)
		#expect(service.delivered["unrelated.delivered"] != nil)
		#expect(controller.offer == second)
	}

	@Test func skipInstallAndOptOutRemoveMatchingAlertsAndLeaveManualChecks()
		async
	{
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		service.delivered["unrelated.delivered"] = UpdateNotificationRequest(
			identifier: "unrelated.delivered",
			title: "Other",
			body: "Other"
		)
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
		await controller.waitForNotificationWork()
		service.deliverPending()
		adapter.emit(.userDidMakeChoice(.skip, first))
		await controller.waitForNotificationWork()
		#expect(service.delivered["com.brandonroehl.Put.update.43"] == nil)
		#expect(service.delivered["unrelated.delivered"] != nil)
		#expect(controller.offer == nil)

		let second = offer("1.4.0", build: "44", stage: .installing)
		adapter.emit(.willHandleUpdate(second, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		service.deliverPending()
		adapter.emit(.userDidMakeChoice(.install, second))
		await controller.waitForNotificationWork()
		#expect(service.delivered["com.brandonroehl.Put.update.44"] == nil)
		#expect(service.delivered["unrelated.delivered"] != nil)

		let third = offer("1.5.0", build: "45")
		adapter.emit(.willHandleUpdate(third, handleShowingUpdate: false))
		await controller.waitForNotificationWork()
		service.deliverPending()
		controller.setUpdateRemindersEnabled(false)
		await controller.waitForNotificationWork()
		#expect(service.delivered["com.brandonroehl.Put.update.45"] == nil)
		#expect(service.delivered["unrelated.delivered"] != nil)
		#expect(!controller.updateRemindersEnabled)
		#expect(controller.canPerformPrimaryAction)
		controller.checkForUpdates()
		#expect(adapter.checkCount == 1)
	}

	@Test func optOutSupersedesSuspendedActivationAndQueuedOffers() async {
		let service = FakeUpdateNotificationService()
		let adapter = FakeUpdateAdapter()
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: makeDefaults()
		)
		controller.start()
		await controller.waitForNotificationWork()
		let reads = service.authorizationStatusCallCount
		service.statusStarted.reset()
		service.suspendAuthorizationStatus = true
		controller.handleAppActivation()
		await service.statusStarted.wait()
		for build in 43...52 {
			adapter.emit(
				.willHandleUpdate(
					offer(build: String(build)),
					handleShowingUpdate: false
				)
			)
		}
		controller.setUpdateRemindersEnabled(false)
		service.suspendAuthorizationStatus = false
		service.releaseAuthorizationStatus()
		await controller.waitForNotificationWork()
		#expect(service.authorizationStatusCallCount == reads + 2)
		#expect(service.addCalls.isEmpty)
		#expect(controller.offer?.buildVersion == "52")
	}
}
