import Foundation
import Testing

@testable import Put

struct UpdateControllerTests {
    @Test func startsAdapterOnceAndRefreshesObservableState() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: false, sessionInProgress: false)
        let controller = UpdateController(adapter: adapter)
        #expect(controller.isAvailable)
        #expect(!controller.canCheck)

        controller.start()
        controller.start()
        #expect(adapter.startCount == 1)

        adapter.setCanCheck(true)
        #expect(controller.canCheckForUpdates)
        #expect(controller.canCheck)
    }

    @Test func checksOnlyWhenSparkleAllowsAndRevalidatesAtInvocation() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: false)
        let controller = UpdateController(adapter: adapter)
        controller.start()

        controller.checkForUpdates()
        #expect(adapter.checkCount == 0)

        adapter.setCanCheck(true)
        controller.checkForUpdates()
        #expect(adapter.checkCount == 1)

        adapter.canCheckForUpdates = false
        controller.checkForUpdates()
        #expect(adapter.checkCount == 1)
    }

    @Test func inactiveControllerExplainsReasonAndNeverChecks() {
        let controller = UpdateController(unavailableReason: "Disabled for development")
        controller.start()
        controller.checkForUpdates()

        #expect(!controller.isAvailable)
        #expect(!controller.canCheck)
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
        adapter.setCanCheck(true)
        #expect(!controller.canCheckForUpdates)
    }
}
