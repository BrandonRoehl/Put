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
        targets: FakePreviousAppTargetQueue,
        store: OverlayStore = OverlayStore(loader: LocalRegisterLoader())
    ) -> OverlayController {
        OverlayController(
            store: store,
            menuController: AppMenuController(),
            commitExecutor: harness.commitExecutor,
            directPaste: harness.coordinator,
            frontmostTarget: { targets.next() }
        )
    }

    @Test(arguments: [true, false])
    func commitUsesCurrentDestinationOrCopiesWhenNoneExists(hasTarget: Bool) async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let original = FakePreviousApp()
        var current: PreviousAppTarget? = PreviousAppTarget(original)
        let controller = OverlayController(
            store: OverlayStore(loader: LocalRegisterLoader()),
            menuController: AppMenuController(),
            commitExecutor: harness.commitExecutor,
            directPaste: harness.coordinator,
            frontmostTarget: { current }
        )
        controller.present()
        defer { controller.dismiss() }
        current = hasTarget ? PreviousAppTarget(harness.previousApp) : nil
        let register = try DirectPasteFixture.register()
        let task = try #require(controller.commit(register))
        await task.value

        #expect(original.activateCalls == 0)
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.previousApp.activateCalls == (hasTarget ? 1 : 0))
        #expect(harness.poster.postCount == (hasTarget ? 1 : 0))
        if !hasTarget { #expect(harness.presenter.specs == [.copyOnly]) }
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
        await controller.store.waitForPendingSummaryLoad()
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
        await controller.store.waitForPendingSummaryLoad()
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
        await controller.store.waitForPendingSummaryLoad()
        let firstTask = try #require(controller.commit(register))
        await waiter.waitForRequest(0)
        #expect(!controller.isOpen)

        controller.present()
        await controller.store.waitForPendingSummaryLoad()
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

    @Test func overlayActionWiresQuickPasteIntoDirectPasteThroughLoadingSeam() async throws {
        let waiter = GatedDirectPasteActivationWaiter()
        let harness = try DirectPasteHarness(activationWaiter: waiter)
        harness.accessibility.trusted = true
        let register = try DirectPasteFixture.register()
        let overlay = OverlayStore(loader: LocalRegisterLoader(registers: [register]))
        let controller = makeController(
            harness: harness,
            targets: FakePreviousAppTargetQueue([harness.previousApp]),
            store: overlay
        )
        defer { controller.dismiss() }
        overlay.onCommit = { controller.commit($0) }
        controller.present()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.selectedRegister?.id == register.id)

        overlay.quickPaste(slot: 1)
        await overlay.waitForPendingRegisterAction()
        await waiter.waitForRequest()
        #expect(!controller.isOpen)
        #expect(!overlay.isPresented)

        waiter.finish(becameFrontmost: true)
        await controller.waitForPendingCommit()
        #expect(harness.poster.postCount == 1)
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.presenter.specs.isEmpty)
    }
}
