import AppKit
import Foundation
import Testing

@testable import Put

private final class FakePreviousAppTargetQueue {
    private var apps: [FakePreviousApp]

    init(_ apps: [FakePreviousApp]) {
        self.apps = apps
    }

    func next() -> PreviousAppTarget {
        PreviousAppTarget(apps.removeFirst())
    }
}

struct OverlayControllerDirectPasteTests {
    private func makeController(
        harness: DirectPasteHarness,
        targets: FakePreviousAppTargetQueue
    ) -> OverlayController {
        OverlayController(
            store: OverlayStore(),
            menuController: AppMenuController(),
            commitExecutor: harness.commitExecutor,
            directPaste: harness.coordinator,
            previousAppTargetProvider: { _ in targets.next() }
        )
    }

    @Test func dismissDuringActivationWaitPreventsPasteAndTimeoutToast() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let controller = makeController(
            harness: harness,
            targets: FakePreviousAppTargetQueue([harness.previousApp])
        )
        defer { controller.dismiss() }
        let register = try DirectPasteFixture.register()

        controller.present()
        let task = try #require(controller.commit(register))
        await waiter.waitForRequest()
        #expect(!controller.isOpen)
        #expect(!controller.store.isPresented)

        controller.dismiss()
        #expect(task.isCancelled)
        waiter.finish(becameFrontmost: false)
        await task.value

        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.previousApp.activateCalls == 1)
    }

    @Test func synchronousDismissalBeforeTaskReturnCancelsReturnedTask() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let targetApp = FakePreviousApp()
        let controller = makeController(
            harness: harness,
            targets: FakePreviousAppTargetQueue([targetApp])
        )
        defer { controller.dismiss() }
        targetApp.onActivate = { [weak controller] in controller?.dismiss() }
        let register = try DirectPasteFixture.register()

        controller.present()
        let task = try #require(controller.commit(register))
        await task.value
        #expect(task.isCancelled)

        #expect(waiter.targets.isEmpty)
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(!controller.isOpen)
        #expect(!controller.store.isPresented)
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(targetApp.activateCalls == 1)
    }

    @Test func reopenAndRecommitLeavesOnlyNewestActivationWaiterAbleToFinish() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let firstApp = FakePreviousApp()
        let latestApp = FakePreviousApp()
        let controller = makeController(
            harness: harness,
            targets: FakePreviousAppTargetQueue([firstApp, latestApp])
        )
        defer { controller.dismiss() }
        let register = try DirectPasteFixture.register()

        controller.present()
        let firstTask = try #require(controller.commit(register))
        await waiter.waitForRequest(0)
        #expect(!controller.isOpen)

        controller.present()
        #expect(firstTask.isCancelled)
        let latestTask = try #require(controller.commit(register))
        await waiter.waitForRequest(1)
        #expect(!latestTask.isCancelled)
        #expect(!controller.isOpen)

        waiter.finish(0, becameFrontmost: true)
        await firstTask.value
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)

        waiter.finish(1, becameFrontmost: true)
        await latestTask.value
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs.isEmpty)
        #expect(waiter.targets[0] === firstApp)
        #expect(waiter.targets[1] === latestApp)
        #expect(firstApp.activateCalls == 1)
        #expect(latestApp.activateCalls == 1)
        #expect(harness.pasteboard.writtenSnapshots.count == 2)
        #expect(!controller.isOpen)
    }
}
