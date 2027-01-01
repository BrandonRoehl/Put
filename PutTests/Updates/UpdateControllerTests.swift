import Foundation
import Sparkle
import Testing

@testable import Put

struct UpdateControllerTests {
    @Test func noUpdateSurvivesSparkleAbortAndCycleCompletion() {
        let adapter = SparkleUpdaterAdapter()
        let controller = UpdateController(adapter: adapter)
        let driver = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
        )
        let error = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.noUpdateError.rawValue))
        let delegate: any SPUUpdaterDelegate = adapter
        adapter.updaterDidNotFindUpdate(driver.updater, error: error)
        delegate.updater?(driver.updater, didAbortWithError: error)
        #expect(controller.statusText == "Put is up to date.")
        adapter.updater(driver.updater, didFinishUpdateCycleFor: .updates, error: error)
        #expect(controller.statusText == "Put is up to date.")
    }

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

    @Test func primaryActionReadsLivePermissionAndCoalescesSimultaneousOfferClicks() {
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
        adapter.emit(.willHandleUpdate(offer(build: "44"), handleShowingUpdate: false))
        controller.checkForUpdates(at: first + .seconds(10))
        #expect(adapter.checkCount == 3)
        controller.tearDown()
        controller.checkForUpdates(at: first + .seconds(20))
        #expect(adapter.checkCount == 3)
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

    @Test func installedVersionAndTruthfulStatusNeverClaimCurrentBeforeSuccess() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(
            adapter: adapter,
            installedVersion: UpdateInstalledVersion(displayVersion: "1.2.0", buildVersion: "42")
        )
        controller.start()

        #expect(controller.installedVersion.displayVersion == "1.2.0")
        #expect(controller.installedVersion.buildVersion == "42")
        #expect(controller.statusText == "Updates have not been checked yet.")
        #expect(!controller.statusText.localizedCaseInsensitiveContains("up to date"))
        #expect(controller.lastCheckText == "Never")

        controller.checkForUpdates()
        adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: true))
        #expect(controller.statusText.contains("failed"))
        #expect(!controller.isUpToDate)
        #expect(!controller.statusText.localizedCaseInsensitiveContains("up to date"))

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
        #expect(controller.lastCheckText == date.formatted(date: .abbreviated, time: .shortened))
    }

    @Test func preferencesBindToSparkleAndRespectDisabledScheduling() {
        let adapter = FakeUpdateAdapter()
        let controller = UpdateController(adapter: adapter)
        controller.start()

        #expect(controller.automaticallyChecksForUpdates)
        #expect(controller.updateCheckInterval == 86400)
        #expect(controller.automaticallyDownloadsUpdates == false)
        #expect(controller.allowsAutomaticUpdates)
        #expect(UpdateCheckFrequency.allCases.map(\.seconds) == [
            3600, 86400, 604800, 2592000,
        ])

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

    @Test func authorizationDenialIsNotReportedAsFailedCheck() {
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(adapter: adapter)
        controller.start()
        let offered = offer("1.3.0", build: "43", stage: .installing)

        adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
        adapter.emit(.userDidMakeChoice(.install, offered))
        adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
        #expect(!controller.lastCheckFailed)
        #expect(controller.statusText != "The last update check failed. Check your connection and try again.")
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
