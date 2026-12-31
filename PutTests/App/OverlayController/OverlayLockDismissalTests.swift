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

    private func makeFixture(provider: FakeRegisterBinUnlockProvider) throws -> (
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

    @Test(arguments: [true, false])
    func returningToOriginalAppKeepsUnlockedBinUsable(returnsBeforeReply: Bool) async throws {
        let provider = FakeRegisterBinUnlockProvider()
        let (_, overlay, controller, boardID) = try makeFixture(provider: provider)
        defer { controller.dismiss() }
        controller.present()
        let originalPID = ProcessInfo.processInfo.processIdentifier &+ 2
        controller.presentationApplicationPID = originalPID
        overlay.selectRegisterBin(id: boardID)
        await provider.waitForRequest()

        let otherPID = ProcessInfo.processInfo.processIdentifier &+ 1
        controller.handleApplicationActivation(processIdentifier: otherPID)
        #expect(controller.isOpen)
        #expect(!overlay.isRegisterBinAccessible(boardID))

        if returnsBeforeReply {
            controller.handleApplicationActivation(processIdentifier: originalPID)
        }
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()
        if !returnsBeforeReply {
            controller.handleApplicationActivation(processIdentifier: originalPID)
        }
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.selectedRegister?.text == "Secret register")
        #expect(controller.isOpen)
        #expect(overlay.activeRegisterBinID == boardID)
        #expect(overlay.isRegisterBinSessionUnlocked(boardID))

        controller.handleApplicationActivation(processIdentifier: otherPID)
        #expect(!controller.isOpen)
        #expect(!overlay.isRegisterBinAccessible(boardID))
    }

    @Test func switchingToAnotherAppInsteadOfReturningRelocksBin() async throws {
        let provider = FakeRegisterBinUnlockProvider()
        let (_, overlay, controller, boardID) = try makeFixture(provider: provider)
        defer { controller.dismiss() }
        controller.present()
        let pid = ProcessInfo.processInfo.processIdentifier
        controller.presentationApplicationPID = pid &+ 1
        overlay.selectRegisterBin(id: boardID)
        await provider.waitForRequest()
        controller.handleApplicationActivation(processIdentifier: pid &+ 2)
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()
        #expect(overlay.isRegisterBinSessionUnlocked(boardID))

        controller.handleApplicationActivation(processIdentifier: pid &+ 3)
        #expect(!controller.isOpen)
        #expect(!overlay.isRegisterBinAccessible(boardID))
    }

    @Test(arguments: [RegisterBinUnlockOutcome.cancelled, .failed("Denied"), .unavailable("Unavailable")])
    func promptClickKeepsOverlayOpenAndBinLocked(outcome: RegisterBinUnlockOutcome) async throws {
        let provider = FakeRegisterBinUnlockProvider()
        let (_, overlay, controller, boardID) = try makeFixture(provider: provider)
        defer { controller.dismiss() }
        controller.present()
        overlay.selectRegisterBin(id: boardID)
        await provider.waitForRequest()

        controller.handleOutsideMouseDown(mouseDown())
        #expect(controller.isOpen)
        provider.respond(outcome)
        await overlay.waitForPendingUnlock()
        #expect(controller.isOpen)
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(!overlay.isRegisterBinAccessible(boardID))

        controller.handleOutsideMouseDown(mouseDown())
        #expect(!controller.isOpen)
    }

    @Test func explicitDismissalDuringAuthenticationRestoresOutsideDismissalOnReopen() async throws {
        let provider = FakeRegisterBinUnlockProvider()
        provider.ignoresCancellation = true
        let (_, overlay, controller, boardID) = try makeFixture(provider: provider)
        defer { controller.dismiss() }
        controller.present()
        overlay.selectRegisterBin(id: boardID)
        await provider.waitForRequest()

        controller.handleEscape()
        #expect(!controller.isOpen)
        controller.present()
        controller.handleOutsideMouseDown(mouseDown())
        #expect(!controller.isOpen)

        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()
        #expect(!overlay.isRegisterBinAccessible(boardID))
    }

    @Test func everyOverlayDismissalPathClearsSessionUnlocksAndRelocks() async throws {
        for path in DismissalPath.allCases {
            let provider = FakeRegisterBinUnlockProvider()
            provider.immediateOutcome = .unlocked
            let fixture = try makeFixture(provider: provider)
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
