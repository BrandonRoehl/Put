import Foundation
import Testing

@testable import Put

struct UpdateControllerTests {
    private func offer(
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
        #expect(controller.canPerformPrimaryAction)
        #expect(controller.menuTitle == "Check for Updates…")
    }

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

    @Test func ordinaryScheduledOfferShowsDisplayVersionAndStaysActionableWhileSessionActive() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(adapter: adapter)
        controller.start()
        let offered = offer("1.3.0", build: "43", stage: .notDownloaded)

        adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
        #expect(controller.offer == offered)
        #expect(controller.menuTitle == "Update to 1.3.0…")
        #expect(controller.canPerformPrimaryAction)

        adapter.setState(canCheck: true, sessionInProgress: true)
        #expect(controller.sessionInProgress)
        #expect(controller.menuTitle == "Update to 1.3.0…")
        #expect(controller.canPerformPrimaryAction)

        controller.checkForUpdates()
        #expect(adapter.checkCount == 1)
        #expect(controller.menuTitle == "Update to 1.3.0…")
    }

    @Test func downloadedStageIsNotRestartReadyButInstallingStageIs() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(adapter: adapter)
        controller.start()

        adapter.emit(
            .willHandleUpdate(
                offer("1.3.0", build: "43", stage: .downloaded),
                handleShowingUpdate: false
            )
        )
        #expect(controller.menuTitle == "Update to 1.3.0…")
        #expect(controller.offer?.isReadyToRestart == false)

        adapter.emit(
            .willHandleUpdate(
                offer("1.3.0", build: "43", stage: .installing),
                handleShowingUpdate: false
            )
        )
        #expect(controller.menuTitle == "Restart to Update to 1.3.0…")
        #expect(controller.offer?.isReadyToRestart == true)
        #expect(controller.canPerformPrimaryAction)
    }

    @Test func skipInstallNoUpdateAndReplacementRetireObsoleteOffers() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(adapter: adapter)
        controller.start()
        let first = offer("1.3.0", build: "43")

        adapter.emit(.willHandleUpdate(first, handleShowingUpdate: false))
        adapter.emit(.userDidMakeChoice(.skip, first))
        #expect(controller.offer == nil)
        #expect(controller.menuTitle == "Check for Updates…")

        adapter.emit(.willHandleUpdate(first, handleShowingUpdate: false))
        #expect(controller.offer == first)
        adapter.emit(.willHandleUpdate(offer("1.4.0", build: "44"), handleShowingUpdate: false))
        #expect(controller.offer?.displayVersion == "1.4.0")
        #expect(controller.offer?.buildVersion == "44")

        adapter.emit(.didFinishUpdateCheck(noUpdate: true, failed: false))
        #expect(controller.offer == nil)

        adapter.emit(.willHandleUpdate(first, handleShowingUpdate: false))
        adapter.emit(.userDidMakeChoice(.install, first))
        #expect(controller.offer == nil)
    }

    @Test func manualCheckCanRediscoverPreviouslySkippedBuild() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(adapter: adapter)
        controller.start()
        let first = offer("1.3.0", build: "43")

        adapter.emit(.willHandleUpdate(first, handleShowingUpdate: false))
        adapter.emit(.userDidMakeChoice(.skip, first))
        #expect(controller.offer == nil)

        controller.checkForUpdates()
        adapter.emit(.willHandleUpdate(first, handleShowingUpdate: true))
        #expect(controller.offer == first)
        #expect(controller.menuTitle == "Update to 1.3.0…")
    }

    @Test func laterKeepsDeferredOfferAndTransientFailurePreservesIt() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(adapter: adapter)
        controller.start()
        let first = offer("1.3.0", build: "43")
        let installing = offer("1.3.0", build: "43", stage: .installing)

        adapter.emit(.willHandleUpdate(first, handleShowingUpdate: false))
        adapter.emit(.userDidMakeChoice(.dismiss, installing))
        #expect(controller.offer == installing)
        #expect(controller.menuTitle == "Restart to Update to 1.3.0…")

        adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: true))
        #expect(controller.offer == installing)
        #expect(controller.canPerformPrimaryAction)
    }

    @Test func inactiveControllerExplainsReasonAndNeverChecks() {
        let controller = UpdateController(unavailableReason: "Disabled for development")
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
