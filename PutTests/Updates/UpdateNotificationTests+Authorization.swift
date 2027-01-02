import Foundation
import Testing

@testable import Put

extension UpdateNotificationTests {
	@Test
	func idleActivationBurstSharesOnePermissionLookupAndSkipsNotificationScans()
		async
	{
		let service = FakeUpdateNotificationService()
		let controller = UpdateController(
			adapter: FakeUpdateAdapter(),
			notificationService: service,
			defaults: makeDefaults()
		)
		controller.start()
		await controller.waitForNotificationWork()
		#expect(service.pendingLookupCount == 1)
		#expect(service.deliveredLookupCount == 1)
		let reads = service.authorizationStatusCallCount
		for _ in 0..<100 {
			controller.handleAppActivation()
		}
		await controller.waitForNotificationWork()
		#expect(service.authorizationStatusCallCount == reads + 1)
		#expect(service.pendingLookupCount == 1)
		#expect(service.deliveredLookupCount == 1)

		service.authorization = .denied
		controller.handleAppActivation()
		await controller.waitForNotificationWork()
		#expect(controller.notificationAuthorization == .denied)
		#expect(service.authorizationStatusCallCount == reads + 2)
		#expect(service.pendingLookupCount == 2)
		#expect(service.deliveredLookupCount == 2)
	}

	@Test func deniedThenEnabledRefreshesOnActivationAndOffersSettingsAction()
		async
	{
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		service.authorization = .denied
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
		#expect(controller.notificationAuthorization == .denied)
		#expect(service.addCalls.isEmpty)
		controller.openNotificationSettings()
		#expect(service.openSettingsCount == 1)

		service.authorization = .authorized
		controller.handleAppActivation()
		await controller.waitForNotificationWork()
		#expect(controller.notificationAuthorization == .authorized)
		#expect(service.addCalls.count == 1)
	}

	@Test(arguments: [true, false])
	func optOutDuringPermissionLookupPreventsPromptAndAllowsRetry(
		disableScheduling: Bool
	) async {
		let service = FakeUpdateNotificationService()
		service.authorization = .notDetermined
		let controller = UpdateController(
			adapter: FakeUpdateAdapter(),
			notificationService: service,
			defaults: makeDefaults()
		)
		controller.start()
		await controller.waitForNotificationWork()

		service.statusStarted.reset()
		service.suspendAuthorizationStatus = true
		controller.handleInteractiveUse()
		await service.statusStarted.wait()
		if disableScheduling {
			controller.setAutomaticallyChecksForUpdates(false)
		} else {
			controller.setUpdateRemindersEnabled(false)
		}
		service.suspendAuthorizationStatus = false
		service.releaseAuthorizationStatus()
		await controller.waitForNotificationWork()
		#expect(service.requestAuthorizationCount == 0)

		if disableScheduling {
			controller.setAutomaticallyChecksForUpdates(true)
		} else {
			controller.setUpdateRemindersEnabled(true)
		}
		await controller.waitForNotificationWork()
		#expect(service.requestAuthorizationCount == 1)
	}

	@Test func gatedAuthorizationRevalidatesOptOutAfterCompletion() async {
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		service.authorization = .notDetermined
		service.requestAuthorizationResult = .authorized
		service.suspendAuthorizationRequest = true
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

		controller.handleInteractiveUse()
		await service.requestStarted.wait()
		controller.setUpdateRemindersEnabled(false)
		service.releaseAuthorizationRequest()
		await controller.waitForNotificationWork()
		#expect(service.addCalls.isEmpty)
		#expect(service.pending.isEmpty)
		#expect(controller.notificationAuthorization == .authorized)
	}
}
