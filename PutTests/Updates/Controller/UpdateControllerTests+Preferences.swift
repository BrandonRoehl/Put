import Foundation
import Testing

@testable import Put

extension UpdateControllerTests {
	@Test func preferencesBindToSparkleAndRespectDisabledScheduling() {
		let adapter = FakeUpdateAdapter()
		let controller = UpdateController(adapter: adapter)
		controller.start()

		#expect(controller.automaticallyChecksForUpdates)
		#expect(controller.updateCheckInterval == 86400)
		#expect(controller.automaticallyDownloadsUpdates == false)
		#expect(controller.allowsAutomaticUpdates)
		#expect(
			UpdateCheckFrequency.allCases.map(\.seconds) == [
				3600, 86400, 604800, 2_592_000,
			]
		)

		controller.setUpdateCheckInterval(UpdateCheckFrequency.weekly.seconds)
		#expect(adapter.updateCheckInterval == 604800)
		#expect(controller.updateCheckInterval == 604800)

		controller.setAutomaticallyDownloadsUpdates(true)
		#expect(adapter.automaticallyDownloadsUpdates)
		#expect(controller.effectiveAutomaticallyDownloadsUpdates)

		controller.setAutomaticallyChecksForUpdates(false)
		#expect(!adapter.automaticallyChecksForUpdates)
		#expect(!adapter.automaticallyDownloadsUpdates)
		#expect(controller.updateCheckInterval == 604800)
		#expect(controller.allowsAutomaticUpdates == false)
		#expect(!controller.effectiveAutomaticallyDownloadsUpdates)
		#expect(controller.canPerformPrimaryAction)

		controller.setAutomaticallyDownloadsUpdates(true)
		#expect(!adapter.automaticallyDownloadsUpdates)

		controller.setAutomaticallyChecksForUpdates(true)
		#expect(adapter.automaticallyChecksForUpdates)
		#expect(controller.updateCheckInterval == 604800)
		#expect(!controller.automaticallyDownloadsUpdates)
		#expect(controller.effectiveAutomaticallyDownloadsUpdates == false)

		adapter.simulateSparklePreferenceChange(
			checks: true,
			interval: UpdateCheckFrequency.hourly.seconds,
			downloads: true
		)
		#expect(controller.updateCheckInterval == 3600)
		#expect(controller.automaticallyDownloadsUpdates)
		#expect(controller.effectiveAutomaticallyDownloadsUpdates)
	}
}
