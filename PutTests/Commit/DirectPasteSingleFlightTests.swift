import Foundation
import Testing

@testable import Put

struct DirectPasteSingleFlightTests {
    @Test func cancellingActivationWaitIsSilent() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let register = try DirectPasteFixture.register()

        let task = harness.commit(register)
        await waiter.waitForRequest()
        harness.coordinator.cancelPendingCommit()
        #expect(task.isCancelled)

        waiter.finish(becameFrontmost: true)
        await task.value

        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(waiter.targets.count == 1)
        #expect(waiter.targets[0] === harness.previousApp)
    }

    @Test func synchronousDismissalBeforeTaskReturnCancelsReturnedTask() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let register = try DirectPasteFixture.register()

        let task = harness.coordinator.commit(
            register,
            plainTextOnly: false,
            fileReferences: nil,
            previousApp: PreviousAppTarget(harness.previousApp),
            beforeCompletion: { harness.coordinator.cancelPendingCommit() }
        )
        await task.value

        #expect(waiter.targets.isEmpty)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
    }

    @Test func dismissalImmediatelyAfterRequestCancelsTaskBeforePlanningRuns() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let register = try DirectPasteFixture.register()

        let task = harness.commit(register)
        harness.coordinator.cancelPendingCommit()
        #expect(task.isCancelled)
        await task.value

        #expect(waiter.targets.isEmpty)
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.previousApp.activateCalls == 0)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
    }

    @Test func replacingActionLeavesOnlyLatestWaiterAbleToPost() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let firstApp = FakePreviousApp()
        let latestApp = FakePreviousApp()
        let register = try DirectPasteFixture.register()

        let firstTask = harness.commit(register, previousApp: firstApp)
        await waiter.waitForRequest(0)
        let latestTask = harness.commit(register, previousApp: latestApp)
        await waiter.waitForRequest(1)
        #expect(firstTask.isCancelled)

        waiter.finish(0, becameFrontmost: true)
        await firstTask.value
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)

        waiter.finish(1, becameFrontmost: true)
        await latestTask.value
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [.directPaste])
        #expect(waiter.targets.count == 2)
        #expect(waiter.targets[0] === firstApp)
        #expect(waiter.targets[1] === latestApp)
        #expect(firstApp.activateCalls == 1)
        #expect(latestApp.activateCalls == 1)
    }

    @Test func staleTimeoutAfterReplacementShowsNoToastAndLatestStillPastes() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let firstApp = FakePreviousApp()
        let latestApp = FakePreviousApp()
        let register = try DirectPasteFixture.register()

        let firstTask = harness.commit(register, previousApp: firstApp)
        await waiter.waitForRequest(0)
        let latestTask = harness.commit(register, previousApp: latestApp)
        await waiter.waitForRequest(1)

        waiter.finish(0, becameFrontmost: false)
        await firstTask.value
        #expect(harness.presenter.specs.isEmpty)

        waiter.finish(1, becameFrontmost: true)
        await latestTask.value
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [.directPaste])
        #expect(waiter.targets[1] === latestApp)
    }

    @Test func latestPostingFailureShowsFallbackToastOnce() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        harness.poster.result = false
        let register = try DirectPasteFixture.register()

        let task = harness.commit(register)
        await waiter.waitForRequest()
        waiter.finish(becameFrontmost: true)
        await task.value

        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.previousApp.activateCalls == 1)
    }

    @Test func copyOnlyReplacementCancelsPendingDirectPaste() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let register = try DirectPasteFixture.register()

        let firstTask = harness.commit(register)
        await waiter.waitForRequest()
        try harness.coordinator.setEnabled(false)
        let replacement = harness.commit(register)

        #expect(firstTask.isCancelled)
        waiter.finish(becameFrontmost: false)
        await firstTask.value
        await replacement.value

        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.pasteboard.writtenSnapshots.count == 2)
    }
}
