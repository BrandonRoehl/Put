import AppKit
import Foundation
import Testing

@testable import Put

struct OverlayModifierHintsTests {
    private func makeController(
        store: OverlayStore,
        flags: @escaping () -> NSEvent.ModifierFlags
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
            modifierPollClock: YieldingClipboardClock()
        )
    }

    @Test func heldModifierHintsFollowFlagsWhileOverlayIsOpenAndStopOnClose() async {
        var flags: NSEvent.ModifierFlags = []
        let overlay = OverlayStore()
        let controller = makeController(store: overlay, flags: { flags })
        defer {
            if controller.isOpen {
                controller.dismiss()
            }
        }

        controller.toggle()
        #expect(controller.isOpen)
        #expect(!overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == nil)

        flags = [.command]
        for _ in 0..<200 where !overlay.isQuickPasteModifierHeld {
            await Task.yield()
        }
        #expect(overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == nil)

        flags = [.command, .shift]
        for _ in 0..<200 where !overlay.isPlainTextModifierHeld {
            await Task.yield()
        }
        #expect(overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == "⇧")

        controller.dismiss()
        #expect(!overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == nil)

        flags = [.command]
        for _ in 0..<20 {
            await Task.yield()
        }
        #expect(!overlay.isQuickPasteModifierHeld)

        controller.toggle()
        #expect(overlay.isQuickPasteModifierHeld)
    }
}
