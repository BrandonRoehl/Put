import Foundation
import Testing

@testable import Put

extension UpdateControllerTests {
	@Test func idleCheckShowsBusyThenRecoversOnCurrentErrorAndCancel() {
		let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
		let controller = UpdateController(adapter: adapter)
		controller.start()

		controller.checkForUpdates()
		#expect(adapter.checkCount == 1)
		#expect(controller.isChecking)
		#expect(controller.menuTitle == "Checking for Updates…")
		#expect(!controller.canPerformPrimaryAction)

		adapter.setCanCheck(false)
		controller.checkForUpdates()
		#expect(adapter.checkCount == 1)

		adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
		adapter.setCanCheck(true)
		#expect(!controller.isChecking)
		#expect(controller.menuTitle == "Check for Updates…")
		#expect(controller.canPerformPrimaryAction)

		controller.checkForUpdates()
		adapter.emit(.didNotFindUpdate)
		#expect(!controller.isChecking)
		#expect(controller.menuTitle == "Check for Updates…")
		#expect(controller.offer == nil)

		controller.checkForUpdates()
		adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: true))
		#expect(!controller.isChecking)
		#expect(controller.menuTitle == "Check for Updates…")
		#expect(controller.canPerformPrimaryAction)
	}

	@Test
	func primaryActionReadsLivePermissionAndCoalescesSimultaneousOfferClicks() {
		let adapter = FakeUpdateAdapter()
		let controller = UpdateController(adapter: adapter)
		controller.start()

		// Sparkle changed permission before the observation reached the main actor.
		adapter.canCheckForUpdates = false
		controller.checkForUpdates()
		#expect(adapter.checkCount == 0)
		#expect(!controller.canPerformPrimaryAction)
		#expect(!controller.isChecking)

		adapter.emit(.willHandleUpdate(offer(), handleShowingUpdate: false))
		adapter.canCheckForUpdates = true
		let first = ContinuousClock.now
		controller.checkForUpdates(at: first)
		controller.checkForUpdates(at: first + .milliseconds(10))
		#expect(adapter.checkCount == 1)
		#expect(controller.offer != nil)

		controller.checkForUpdates(at: first + .seconds(10))
		#expect(adapter.checkCount == 2)
		adapter.emit(
			.willHandleUpdate(offer(build: "44"), handleShowingUpdate: false)
		)
		controller.checkForUpdates(at: first + .seconds(10))
		#expect(adapter.checkCount == 3)
		controller.tearDown()
		controller.checkForUpdates(at: first + .seconds(20))
		#expect(adapter.checkCount == 3)
	}
}
