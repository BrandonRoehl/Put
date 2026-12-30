import AppKit
import Foundation
import Testing

@testable import Put

struct PasteboardAccessCaptureTests {
    @Test func defaultAllowsCaptureAndPausingTransitionsResumeOnlyWhenAllowed()
        async throws
    {
        let access = FakePasteboardAccessProvider(status: .notRequestedYet)
        let harness = try CaptureHarness(accessProvider: access)
        let controller = PasteboardAccessController(
            provider: access,
            clock: YieldingClipboardClock(),
            openSystemSettings: {}
        )
        var observed: [PasteboardAccessStatus] = []
        controller.onChange = { observed.append($0) }

        #expect(!controller.isRestricted)
        #expect(!controller.showsPrivacyBanner)
        #expect(!controller.settings().showsPrivacyBanner)
        #expect(!controller.canOpenSystemSettings)

        harness.pasteboard.provide(.plainText("Before restriction"))
        let captured = await harness.monitor.pollOnce()
        let capturedID = try #require(captured?.registerID)
        #expect(try harness.store.registers().map(\.id) == [capturedID])

        access.status = .asksEachTime
        #expect(controller.refresh())
        #expect(controller.status == .asksEachTime)
        #expect(controller.isRestricted)
        #expect(controller.showsPrivacyBanner)
        #expect(controller.banner.isVisible)

        harness.pasteboard.provide(.plainText("During restriction"))
        let changeCountWhilePaused = harness.pasteboard.changeCount
        let readsWhilePaused = harness.pasteboard.readCount
        for _ in 0..<3 {
            #expect(await harness.monitor.pollOnce() == .skipped(.backgroundCapturePaused))
        }
        #expect(harness.pasteboard.readCount == readsWhilePaused)
        #expect(harness.pasteboard.changeCount == changeCountWhilePaused)
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)

        let overlay = OverlayStore(
            store: harness.store,
            loader: SwiftDataRegisterLoader(container: harness.store.container)
        )
        await overlay.presentForTesting()
        #expect(overlay.registers.map(\.text) == ["Before restriction"])

        access.status = .denied
        #expect(controller.refresh())
        #expect(controller.status == .denied)
        #expect(!controller.refresh())
        #expect(await harness.monitor.pollOnce() == .skipped(.backgroundCapturePaused))
        #expect(harness.pasteboard.readCount == readsWhilePaused)
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)

        access.status = .allowed
        #expect(controller.refresh())
        #expect(controller.status == .allowed)
        #expect(!controller.isRestricted)
        #expect(!controller.showsPrivacyBanner)
        #expect(!controller.banner.isVisible)

        harness.clock.nowDate = CaptureTestSupport.baseTime.addingTimeInterval(10)
        let resumed = await harness.monitor.pollOnce()
        let resumedID = try #require(resumed?.registerID)
        #expect(try harness.store.registers().map(\.id) == [resumedID, capturedID])
        #expect(
            try harness.store.clipboardHistoryRegisters().map(\.text) == [
                "During restriction",
                "Before restriction",
            ])
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)
        #expect(harness.pasteboard.changeCount == changeCountWhilePaused)
        #expect(observed == [.asksEachTime, .denied, .allowed])
    }

    @Test func timerObservationReactsToAccessBehaviorChangesWithoutClipboardReads() async throws {
        let access = FakePasteboardAccessProvider(status: .notRequestedYet)
        let controller = PasteboardAccessController(
            provider: access,
            clock: YieldingClipboardClock(),
            pollInterval: .milliseconds(1),
            openSystemSettings: {}
        )
        controller.start()

        access.status = .asksEachTime
        for _ in 0..<200 where controller.status != .asksEachTime {
            await Task.yield()
        }
        #expect(controller.status == .asksEachTime)

        access.status = .allowed
        for _ in 0..<200 where controller.status != .allowed {
            await Task.yield()
        }
        #expect(controller.status == .allowed)
        controller.stop()
    }

    @Test func explicitCommitStillWritesWhileRestrictedAndSeamIsPassedTrue() async throws {
        let register = try DirectPasteFixture.register()
        let copyPlan = try #require(
            await CommitPlanner.plan(for: register, backgroundCapturePaused: true)
        )
        #expect(copyPlan.backgroundCapturePaused)
        #expect(copyPlan.action == .copyOnly(.copyOnly))
        #expect(copyPlan.pasteboardSnapshot == .plainText("Clip"))

        let directAvailability = DirectPasteAvailability(
            isSupported: true,
            isEnabled: true,
            isAccessibilityGranted: true
        )
        let directPlan = try #require(
            await CommitPlanner.plan(
                for: register,
                directPaste: directAvailability,
                backgroundCapturePaused: true
            )
        )
        #expect(directPlan.backgroundCapturePaused)
        #expect(directPlan.action == .directPaste)

        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = false
        harness.accessibility.promptResult = false
        _ = await harness.commit(register, backgroundCapturePaused: true).value
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.dismissed)

        let access = FakePasteboardAccessProvider(status: .asksEachTime)
        let controller = PasteboardAccessController(
            provider: access,
            clock: YieldingClipboardClock(),
            openSystemSettings: {}
        )
        let pasteboard = FakePasteboard()
        let presenter = FakeToastPresenter()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { _ in }
        )
        let overlayController = OverlayController(
            store: OverlayStore(loader: LocalRegisterLoader()),
            menuController: AppMenuController(),
            commitExecutor: executor,
            accessController: controller,
            modifierFlagsProvider: { [] }
        )
        await overlayController.commit(register)?.value
        #expect(pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(presenter.specs == [.copyOnly])
    }
}
