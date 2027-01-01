import Foundation
import Testing

@testable import Put

struct UpdateNotificationTests {
    private func makeDefaults() -> UserDefaults {
        let name = "PutTests.Updates.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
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

    @Test func installsDelegateBeforeStartAndRequestsPermissionOnlyOnInteractiveUse() async {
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

    @Test func scheduledOfferSchedulesExactCopyOnceAcrossRelaunch() async {
        let defaults = makeDefaults()
        let service = FakeUpdateNotificationService()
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

        #expect(service.addCalls.count == 1)
        let request = try! #require(service.addCalls.first)
        #expect(request.identifier == "com.brandonroehl.Put.update.43")
        #expect(request.title == "Put 1.3.0 is available")
        #expect(request.body == "Click to review and install the update.")
        #expect(service.pending[request.identifier] == request)
        service.deliverPending()

        let adapter2 = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller2 = UpdateController(
            adapter: adapter2,
            notificationService: service,
            defaults: defaults
        )
        controller2.start()
        await controller2.waitForNotificationWork()
        adapter2.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
        await controller2.waitForNotificationWork()
        #expect(service.addCalls.count == 1)
        #expect(service.delivered[request.identifier] == request)
    }

    @Test func userInitiatedCheckNeverSchedulesNotification() async {
        let defaults = makeDefaults()
        let service = FakeUpdateNotificationService()
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(
            adapter: adapter,
            notificationService: service,
            defaults: defaults
        )
        controller.start()
        await controller.waitForNotificationWork()

        adapter.emit(
            .willHandleUpdate(
                offer("1.3.0", build: "43", userInitiated: true),
                handleShowingUpdate: true
            )
        )
        await controller.waitForNotificationWork()
        #expect(service.addCalls.isEmpty)
    }

    @Test func automaticInstallCoalescesIntoOneReadyNotificationWhenStaged() async throws {
        let defaults = makeDefaults()
        let service = FakeUpdateNotificationService()
        let adapter = FakeUpdateAdapter(
            canCheckForUpdates: true,
            automaticallyChecksForUpdates: true,
            automaticallyDownloadsUpdates: true
        )
        let controller = UpdateController(
            adapter: adapter,
            notificationService: service,
            defaults: defaults
        )
        controller.start()
        await controller.waitForNotificationWork()

        let downloading = offer("1.3.0", build: "43", stage: .notDownloaded)
        adapter.emit(.willHandleUpdate(downloading, handleShowingUpdate: false))
        await controller.waitForNotificationWork()
        #expect(service.addCalls.isEmpty)

        let downloaded = offer("1.3.0", build: "43", stage: .downloaded)
        adapter.emit(.willHandleUpdate(downloaded, handleShowingUpdate: false))
        await controller.waitForNotificationWork()
        #expect(service.addCalls.isEmpty)

        let installing = offer("1.3.0", build: "43", stage: .installing)
        adapter.emit(.willHandleUpdate(installing, handleShowingUpdate: false))
        await controller.waitForNotificationWork()
        #expect(service.addCalls.count == 1)
        let request = try #require(service.addCalls.first)
        #expect(request.title == "Put 1.3.0 is ready to restart")
        #expect(request.body == "Click to review and install the update.")

        adapter.emit(.willHandleUpdate(installing, handleShowingUpdate: false))
        await controller.waitForNotificationWork()
        #expect(service.addCalls.count == 1)
    }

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

    @Test func skipInstallAndOptOutRemoveMatchingAlertsAndLeaveManualChecks() async {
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

    @Test func idleActivationBurstSharesOnePermissionLookupAndSkipsNotificationScans() async {
        let service = FakeUpdateNotificationService()
        let controller = UpdateController(
            adapter: FakeUpdateAdapter(), notificationService: service, defaults: makeDefaults()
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

    @Test func optOutSupersedesSuspendedActivationAndQueuedOffers() async {
        let service = FakeUpdateNotificationService()
        let adapter = FakeUpdateAdapter()
        let controller = UpdateController(
            adapter: adapter, notificationService: service, defaults: makeDefaults()
        )
        controller.start()
        await controller.waitForNotificationWork()
        let reads = service.authorizationStatusCallCount
        service.statusStarted.reset()
        service.suspendAuthorizationStatus = true
        controller.handleAppActivation()
        await service.statusStarted.wait()
        for build in 43...52 {
            adapter.emit(.willHandleUpdate(offer(build: String(build)), handleShowingUpdate: false))
        }
        controller.setUpdateRemindersEnabled(false)
        service.suspendAuthorizationStatus = false
        service.releaseAuthorizationStatus()
        await controller.waitForNotificationWork()
        #expect(service.authorizationStatusCallCount == reads + 2)
        #expect(service.addCalls.isEmpty)
        #expect(controller.offer?.buildVersion == "52")
    }

    @Test func deniedThenEnabledRefreshesOnActivationAndOffersSettingsAction() async {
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

    @Test func disablingRemindersPersistsAcrossRelaunch() async {
        let defaults = makeDefaults()
        let service = FakeUpdateNotificationService()
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(
            adapter: adapter,
            notificationService: service,
            defaults: defaults
        )
        controller.start()
        await controller.waitForNotificationWork()
        controller.setUpdateRemindersEnabled(false)
        await controller.waitForNotificationWork()

        let controller2 = UpdateController(
            adapter: FakeUpdateAdapter(canCheckForUpdates: true),
            notificationService: service,
            defaults: defaults
        )
        #expect(!controller2.updateRemindersEnabled)
    }

    @Test func clickQueuesOneColdLaunchIntentAndRoutesStaleClickToCurrentController() async {
        let defaults = makeDefaults()
        let service = FakeUpdateNotificationService()
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(
            adapter: adapter,
            notificationService: service,
            defaults: defaults
        )
        service.simulateClick(identifier: "com.brandonroehl.Put.update.43")
        service.simulateClick(identifier: "com.brandonroehl.Put.update.44")
        #expect(adapter.checkCount == 0)

        controller.start()
        await controller.waitForNotificationWork()
        #expect(adapter.checkCount == 1)
        #expect(adapter.startCount == 1)

        let current = offer("1.5.0", build: "45")
        adapter.emit(.willHandleUpdate(current, handleShowingUpdate: false))
        await controller.waitForNotificationWork()
        adapter.emit(.didFinishUpdateCheck(noUpdate: false, failed: false))
        adapter.emit(.willHandleUpdate(current, handleShowingUpdate: false))
        await controller.waitForNotificationWork()
        let checksBeforeStaleClick = adapter.checkCount
        service.simulateClick(identifier: "com.brandonroehl.Put.update.43")
        await controller.waitForNotificationWork()
        #expect(adapter.checkCount == checksBeforeStaleClick + 1)
        #expect(controller.offer == current)
    }

    @Test func replacementDuringSuspendedAddRemovesStaleRequestThenAddsCurrent() async {
        let defaults = makeDefaults()
        let service = FakeUpdateNotificationService()
        service.suspendAdds = true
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
        await service.addStarted.wait()
        #expect(service.addCalls.map(\.identifier) == ["com.brandonroehl.Put.update.43"])

        let second = offer("1.4.0", build: "44")
        adapter.emit(.willHandleUpdate(second, handleShowingUpdate: false))
        service.suspendAdds = false
        service.releaseAdd()
        await controller.waitForNotificationWork()

        #expect(service.addCalls.map(\.identifier) == [
            "com.brandonroehl.Put.update.43",
            "com.brandonroehl.Put.update.44",
        ])
        #expect(service.pending["com.brandonroehl.Put.update.43"] == nil)
        #expect(service.pending["com.brandonroehl.Put.update.44"] != nil)
        #expect(service.removedPending.contains("com.brandonroehl.Put.update.43"))
    }

    @Test func failedAddIsRetryableAndTeardownCleansAcceptedStaleRequest() async {
        let defaults = makeDefaults()
        let service = FakeUpdateNotificationService()
        let adapter = FakeUpdateAdapter(canCheckForUpdates: true)
        let controller = UpdateController(
            adapter: adapter,
            notificationService: service,
            defaults: defaults
        )
        controller.start()
        await controller.waitForNotificationWork()

        service.addError = NSError(domain: "test", code: 1)
        let offered = offer("1.3.0", build: "43")
        adapter.emit(.willHandleUpdate(offered, handleShowingUpdate: false))
        await controller.waitForNotificationWork()
        #expect(service.addCalls.count == 1)
        #expect(service.pending.isEmpty)

        service.addError = nil
        controller.handleAppActivation()
        await controller.waitForNotificationWork()
        #expect(service.addCalls.count == 2)
        #expect(service.pending["com.brandonroehl.Put.update.43"] != nil)

        let late = offer("1.4.0", build: "44")
        service.suspendAdds = true
        service.addStarted.reset()
        adapter.emit(.willHandleUpdate(late, handleShowingUpdate: false))
        await service.addStarted.wait()
        controller.tearDown()
        service.suspendAdds = false
        service.releaseAdd()
        await controller.waitForNotificationWork()
        #expect(service.pending["com.brandonroehl.Put.update.44"] == nil)
    }

    @Test(arguments: [true, false])
    func optOutDuringPermissionLookupPreventsPromptAndAllowsRetry(disableScheduling: Bool) async {
        let service = FakeUpdateNotificationService()
        service.authorization = .notDetermined
        let controller = UpdateController(
            adapter: FakeUpdateAdapter(), notificationService: service, defaults: makeDefaults()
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
