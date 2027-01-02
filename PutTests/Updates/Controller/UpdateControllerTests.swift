import Foundation
import Sparkle
import Testing

@testable import Put

struct UpdateControllerTests {
	@Test func noUpdateSurvivesSparkleAbortAndCycleCompletion() {
		let adapter = SparkleUpdaterAdapter()
		let controller = UpdateController(adapter: adapter)
		let driver = SPUStandardUpdaterController(
			startingUpdater: false,
			updaterDelegate: nil,
			userDriverDelegate: nil
		)
		let error = NSError(
			domain: SUSparkleErrorDomain,
			code: Int(SUError.noUpdateError.rawValue)
		)
		let delegate: any SPUUpdaterDelegate = adapter
		adapter.updaterDidNotFindUpdate(driver.updater, error: error)
		delegate.updater?(driver.updater, didAbortWithError: error)
		#expect(controller.statusText == "Put is up to date.")
		adapter.updater(
			driver.updater,
			didFinishUpdateCycleFor: .updates,
			error: error
		)
		#expect(controller.statusText == "Put is up to date.")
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

	@Test func startsAdapterOnceAndRefreshesObservableState() {
		let adapter = FakeUpdateAdapter(
			canCheckForUpdates: false,
			sessionInProgress: false
		)
		let controller = UpdateController(adapter: adapter)
		#expect(controller.isAvailable)
		#expect(!controller.canCheck)

		controller.start()
		controller.start()
		#expect(adapter.startCount == 1)

		adapter.setCanCheck(true)
		#expect(controller.canCheckForUpdates)
		#expect(controller.canCheck)
		#expect(controller.canPerformPrimaryAction)
		#expect(controller.menuTitle == "Check for Updates…")
	}

	@Test func inactiveControllerExplainsReasonAndNeverChecks() {
		let controller = UpdateController(
			unavailableReason: "Disabled for development"
		)
		controller.start()
		controller.checkForUpdates()

		#expect(!controller.isAvailable)
		#expect(!controller.canCheck)
		#expect(!controller.canPerformPrimaryAction)
		#expect(controller.unavailableReason == "Disabled for development")
		#expect(controller.menuTitle == "Check for Updates…")
	}

	@Test func tearDownReleasesAdapterAndStopsStatePropagation() {
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(adapter: adapter)
		controller.start()
		controller.tearDown()

		#expect(adapter.tearDownCount == 1)
		#expect(!controller.isAvailable)
		#expect(!controller.canCheck)
		#expect(!controller.canPerformPrimaryAction)
		adapter.setCanCheck(true)
		#expect(!controller.canCheckForUpdates)
	}
}
