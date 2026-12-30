import AppKit
import Foundation
import Testing

@testable import Put

struct OverlayLockDismissalTests {
    private enum DismissalPath: CaseIterable {
        case markDismissed
        case escape
        case outsideInteraction
        case appDeactivation
        case commit
    }

    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private func makeFixture() throws -> (
        store: SwiftDataPutStore,
        overlay: OverlayStore,
        controller: OverlayController,
        boardID: UUID
    ) {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let board = try store.createPutboard(
            name: "Private",
            color: .purple,
            at: base.addingTimeInterval(1)
        )
        let register = RegisterSnapshot(
            id: UUID(),
            putboardID: board.id,
            kind: .text,
            text: "Secret register",
            snapshotPayload: try JSONEncoder().encode(
                PasteboardSnapshot.plainText("Secret register")
            ),
            isSyncEligible: true,
            captureTime: base.addingTimeInterval(2),
            entryTime: base.addingTimeInterval(2),
            updatedAt: base.addingTimeInterval(2)
        )
        try store.saveRegister(register)
        try store.setLockedPutboardIDs([board.id])
        try store.setLastViewedPutboardID(board.id)

        let provider = FakePutboardUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container),
            unlockProvider: provider
        )
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let controller = OverlayController(
            store: overlay,
            menuController: AppMenuController(),
            commitExecutor: executor
        )
        return (store, overlay, controller, board.id)
    }

    private func mouseDown() -> OverlayMouseDown {
        OverlayMouseDown(timestamp: 10, location: CGPoint(x: 240, y: 100))
    }

    @Test func everyOverlayDismissalPathClearsSessionUnlocksAndRelocks() async throws {
        for path in DismissalPath.allCases {
            let fixture = try makeFixture()
            let (store, overlay, controller, boardID) = fixture
            defer { controller.dismiss() }

            controller.present()
            await overlay.loadVisibleRegistersForTesting()
            overlay.selectPutboard(id: boardID)
            await overlay.waitForPendingUnlock()
            await overlay.loadVisibleRegistersForTesting()

            #expect(overlay.activePutboardID == boardID)
            #expect(overlay.sessionUnlockedPutboardIDs == [boardID])
            #expect(overlay.isPutboardAccessible(boardID))

            switch path {
            case .markDismissed:
                overlay.markDismissed()
            case .escape:
                controller.handleEscape()
            case .outsideInteraction:
                controller.handleOutsideMouseDown(mouseDown())
            case .appDeactivation:
                controller.handleApplicationActivation(
                    processIdentifier: ProcessInfo.processInfo.processIdentifier &+ 1
                )
            case .commit:
                let register = try #require(overlay.selectedRegister)
                #expect(controller.commit(register) != nil)
                await controller.waitForPendingCommit()
            }

            if path == .markDismissed {
                controller.dismiss()
            } else {
                #expect(!controller.isOpen)
            }
            #expect(!overlay.isPresented)
            #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
            #expect(!overlay.isPutboardAccessible(boardID))
            #expect(overlay.lockedPutboardIDs == [boardID])
            #expect(try store.lockedPutboardIDs() == [boardID])

            // Reopening falls back to Clipboard History and keeps last-viewed intact.
            controller.present()
            await overlay.loadVisibleRegistersForTesting()
            #expect(overlay.activePutboardID == historyID)
            #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
            #expect(!overlay.isPutboardAccessible(boardID))
            #expect(try store.lastViewedPutboardID() == boardID)
            controller.dismiss()
        }
    }
}
