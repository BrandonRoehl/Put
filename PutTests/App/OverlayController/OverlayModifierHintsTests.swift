import AppKit
import Foundation
import Testing

@testable import Put

struct OverlayModifierHintsTests {
    private func makeController(
        store: OverlayStore,
        flags: @escaping () -> NSEvent.ModifierFlags,
        clock: YieldingClipboardClock
    ) -> OverlayController {
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        return OverlayController(
            store: store,
            menuController: AppMenuController(),
            commitExecutor: executor,
            modifierFlagsProvider: flags,
            modifierPoller: ModifierFlagsPoller(clock: clock)
        )
    }

    private func waitFor(_ condition: @escaping () -> Bool) async {
        for _ in 0..<200 where !condition() {
            await Task.yield()
        }
    }

    @Test func heldModifierHintsFollowFlagsWhileOverlayIsOpenAndStopOnClose() async {
        var flags: NSEvent.ModifierFlags = []
        let overlay = OverlayStore(loader: LocalRegisterLoader())
        let clock = YieldingClipboardClock()
        let controller = makeController(store: overlay, flags: { flags }, clock: clock)
        defer {
            if controller.isOpen {
                controller.dismiss()
            }
        }

        controller.toggle()
        await overlay.waitForPendingSummaryLoad()
        #expect(controller.isOpen)
        #expect(!overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == nil)

        flags = [.command]
        await waitFor { overlay.isQuickPasteModifierHeld }
        #expect(overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == nil)

        flags = [.command, .shift]
        await waitFor { overlay.isPlainTextModifierHeld }
        #expect(overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == "character.text.justify")
        #expect(clock.sleeps.allSatisfy { $0 == .milliseconds(16) })

        controller.dismiss()
        #expect(!overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == nil)

        let sleepsBeforeWaiting = clock.sleeps.count
        flags = [.command]
        for _ in 0..<20 {
            await Task.yield()
        }
        #expect(clock.sleeps.count == sleepsBeforeWaiting)
        #expect(!overlay.isQuickPasteModifierHeld)

        controller.toggle()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.isQuickPasteModifierHeld)
    }
}
