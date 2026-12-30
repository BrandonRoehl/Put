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
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeFixture() throws -> (
        store: SwiftDataPutStore,
        overlay: OverlayStore,
        controller: OverlayController,
        boardID: UUID
    ) {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let board = try store.createRegisterBin(
            name: "Private",
            color: .purple,
            at: base.addingTimeInterval(1)
        )
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: board.id,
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
        try store.setLockedRegisterBinIDs([board.id])
        try store.setLastViewedRegisterBinID(board.id)

        let provider = FakeRegisterBinUnlockProvider()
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
            overlay.selectRegisterBin(id: boardID)
            await overlay.waitForPendingUnlock()
            await overlay.loadVisibleRegistersForTesting()

            #expect(overlay.activeRegisterBinID == boardID)
            #expect(overlay.sessionUnlockedRegisterBinIDs == [boardID])
            #expect(overlay.isRegisterBinAccessible(boardID))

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
            #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
            #expect(!overlay.isRegisterBinAccessible(boardID))
            #expect(overlay.lockedRegisterBinIDs == [boardID])
            #expect(try store.lockedRegisterBinIDs() == [boardID])

            // Reopening falls back to Clipboard History and keeps last-viewed intact.
            controller.present()
            await overlay.loadVisibleRegistersForTesting()
            #expect(overlay.activeRegisterBinID == historyID)
            #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
            #expect(!overlay.isRegisterBinAccessible(boardID))
            #expect(try store.lastViewedRegisterBinID() == boardID)
            controller.dismiss()
        }
    }
}
