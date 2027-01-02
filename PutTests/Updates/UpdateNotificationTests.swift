import Foundation
import Testing

@testable import Put

struct UpdateNotificationTests {
	func makeDefaults() -> UserDefaults {
		let name = "PutTests.Updates.\(UUID().uuidString)"
		let defaults = UserDefaults(suiteName: name)!
		defaults.removePersistentDomain(forName: name)
		return defaults
	}

	func offer(
		_ displayVersion: String = "1.3.0",
		build: String = "43",
		stage: UpdateOfferStage = .notDownloaded,
		userInitiated: Bool = false
	) -> UpdateOffer {
		UpdateOffer(
			displayVersion: displayVersion,
			buildVersion: build,
			stage: stage,
			userInitiated: userInitiated
		)
	}

	@Test
	func installsDelegateBeforeStartAndRequestsPermissionOnlyOnInteractiveUse()
		async
	{
		let defaults = makeDefaults()
		let service = FakeUpdateNotificationService()
		service.authorization = .notDetermined
		service.requestAuthorizationResult = .authorized
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(
			adapter: adapter,
			notificationService: service,
			defaults: defaults
		)
		#expect(service.installDelegateCount == 1)

		controller.start()
		await controller.waitForNotificationWork()
		#expect(service.requestAuthorizationCount == 0)
		#expect(controller.notificationAuthorization == .notDetermined)

		controller.handleAppActivation()
		await controller.waitForNotificationWork()
		#expect(service.requestAuthorizationCount == 0)

		controller.handleInteractiveUse()
		await controller.waitForNotificationWork()
		#expect(service.requestAuthorizationCount == 1)
		#expect(controller.notificationAuthorization == .authorized)

		controller.handleInteractiveUse()
		await controller.waitForNotificationWork()
		#expect(service.requestAuthorizationCount == 1)
	}
}
