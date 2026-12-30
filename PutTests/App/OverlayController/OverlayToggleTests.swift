import AppKit
import Foundation
import Testing

@testable import Put

struct OverlayToggleTests {
    private func makeController(
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) -> OverlayController {
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        return OverlayController(
            store: OverlayStore(loader: LocalRegisterLoader()),
            menuController: AppMenuController(),
            commitExecutor: executor,
            now: now
        )
    }

    private func mouseDown(
        at time: TimeInterval,
        x: CGFloat = 100,
        y: CGFloat = 100
    ) -> OverlayMouseDown {
        OverlayMouseDown(
            timestamp: time,
            location: CGPoint(x: x, y: y)
        )
    }

    @Test func manualReopenTogglesOverlayClosedAndOpen() {
        let controller = makeController()
        defer { controller.dismiss() }

        #expect(!controller.isOpen)
        controller.handleReopen()
        #expect(controller.isOpen)
        controller.handleReopen()
        #expect(!controller.isOpen)
    }

    @Test func outsideMouseDownDismissesAndReopenFromSameClickStaysClosed() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        #expect(controller.isOpen)

        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))
        #expect(!controller.isOpen)

        clock = 10.2
        controller.handleOutsideMouseDown(
            mouseDown(at: 10.2, x: 240)
        )
        controller.handleReopen()
        #expect(!controller.isOpen)
    }

    @Test func statusItemClickWhileOpenClosesOnce() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 20))
        #expect(!controller.isOpen)

        clock = 10.1
        controller.handleStatusItemClick()
        #expect(!controller.isOpen)
    }

    @Test func laterClickAfterOutsideDismissalAllowsReopen() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))

        clock = 10.5
        controller.handleOutsideMouseDown(mouseDown(at: 10.5, x: 900))
        controller.handleReopen()
        #expect(controller.isOpen)
    }

    @Test func keyboardReopenAfterUnrelatedDismissalOpens() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))

        clock = 10.75
        controller.handleReopen()
        #expect(controller.isOpen)
    }

    @Test func rapidSecondStatusItemClickReopens() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 20))
        clock = 10.1
        controller.handleStatusItemClick()
        #expect(!controller.isOpen)

        clock = 10.2
        controller.handleOutsideMouseDown(mouseDown(at: 10.2, x: 20))
        clock = 10.25
        controller.handleStatusItemClick()
        #expect(controller.isOpen)
    }

    @Test func hotkeyToggleOpensAfterOutsideDismissal() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))
        #expect(!controller.isOpen)

        controller.toggle()
        #expect(controller.isOpen)
    }

    @Test func statusItemClickAfterEarlierOutsideDismissalOpens() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))
        #expect(!controller.isOpen)

        clock = 10.4
        controller.handleOutsideMouseDown(mouseDown(at: 10.4, x: 20))
        clock = 10.5
        controller.handleStatusItemClick()
        #expect(controller.isOpen)
    }

    @Test func outsideMouseDownWhileClosedDoesNotCreatePendingDismissal() {
        let controller = makeController(now: { 10 })
        defer { controller.dismiss() }

        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))
        controller.handleReopen()
        #expect(controller.isOpen)
    }

    @Test func expiredOutsideDismissalDoesNotSuppressReopen() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))
        clock = 20
        controller.handleReopen()
        #expect(controller.isOpen)
    }

    @Test func explicitDismissClearsPendingOutsideDismissal() {
        var clock = 10.0
        let controller = makeController(now: { clock })
        defer { controller.dismiss() }

        controller.toggle()
        controller.handleOutsideMouseDown(mouseDown(at: 10, x: 240))
        controller.dismiss()
        clock = 10.2
        controller.handleReopen()
        #expect(controller.isOpen)
    }
}
