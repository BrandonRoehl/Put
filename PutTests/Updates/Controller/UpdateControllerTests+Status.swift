import Foundation
import Testing

@testable import Put

extension UpdateControllerTests {
	@Test func installedVersionAndTruthfulStatusNeverClaimCurrentBeforeSuccess()
	{
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(
			adapter: adapter,
			installedVersion: UpdateInstalledVersion(
				displayVersion: "1.2.0",
				buildVersion: "42"
			)
		)
		controller.start()

		#expect(controller.installedVersion.displayVersion == "1.2.0")
		#expect(controller.installedVersion.buildVersion == "42")
		#expect(controller.statusText == "Updates have not been checked yet.")
		#expect(
			!controller.statusText.localizedCaseInsensitiveContains(
				"up to date"
			)
		)
		#expect(controller.lastCheckText == "Never")

		controller.checkForUpdates()
		adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: true))
		#expect(controller.statusText.contains("failed"))
		#expect(!controller.isUpToDate)
		#expect(
			!controller.statusText.localizedCaseInsensitiveContains(
				"up to date"
			)
		)

		adapter.emit(.didNotFindUpdate)
		#expect(controller.statusText == "Put is up to date.")
		#expect(controller.isUpToDate)

		let offered = offer("1.3.0", build: "43")
		adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
		#expect(controller.statusText == "Update 1.3.0 is available.")
		#expect(!controller.isUpToDate)

		adapter.emit(.userDidMakeChoice(.skip, offered))
		#expect(controller.statusText == "Update 1.3.0 was skipped.")
		#expect(!controller.isUpToDate)
	}

	@Test func relaunchShowsLocalizedLastCheckWithoutAssumingSuccess() {
		let date = Date(timeIntervalSince1970: 1_800_000_000)
		let adapter = FakeUpdateAdapter(lastUpdateCheckDate: date)
		let controller = UpdateController(adapter: adapter)
		controller.start()
		#expect(controller.statusText == "Last check result unavailable.")
		#expect(adapter.checkCount == 0)
		#expect(controller.lastUpdateCheckDate == date)
		#expect(
			controller.lastCheckText
				== date.formatted(date: .abbreviated, time: .shortened)
		)
	}

	@Test func authorizationDenialIsNotReportedAsFailedCheck() {
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(adapter: adapter)
		controller.start()
		let offered = offer("1.3.0", build: "43", stage: .installing)

		adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
		adapter.emit(.userDidMakeChoice(.install, offered))
		adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
		#expect(!controller.lastCheckFailed)
		#expect(
			controller.statusText
				!= "The last update check failed. Check your connection and try again."
		)
		#expect(controller.canPerformPrimaryAction)
	}
}
