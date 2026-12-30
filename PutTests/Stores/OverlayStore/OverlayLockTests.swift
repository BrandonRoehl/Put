import Foundation
import Testing

@testable import Put

struct OverlayLockTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        return store
    }

    private func saveText(
        _ text: String,
        on boardID: UUID,
        at date: Date,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        let register = RegisterSnapshot(
            id: UUID(),
            putboardID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(register)
        return register
    }

    @MainActor
    private func makeOverlay(
        store: SwiftDataPutStore,
        provider: FakePutboardUnlockProvider? = nil,
        loader: (any RegisterLoading)? = nil
    ) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: loader ?? SwiftDataRegisterLoader(container: store.container),
            unlockProvider: provider ?? FakePutboardUnlockProvider()
        )
    }

    private func seedLockedBoard(
        lockBeforePresent: Bool = true
    ) throws -> (
        store: SwiftDataPutStore,
        board: PutboardSnapshot,
        otherBoard: PutboardSnapshot,
        historyRegister: RegisterSnapshot,
        boardRegister: RegisterSnapshot
    ) {
        let store = try makeStore()
        let board = try store.createPutboard(
            name: "Private",
            color: .red,
            at: base.addingTimeInterval(1)
        )
        let otherBoard = try store.createPutboard(
            name: "Other",
            color: .blue,
            at: base.addingTimeInterval(2)
        )
        let historyRegister = try saveText(
            "History one",
            on: historyID,
            at: base.addingTimeInterval(3),
            in: store
        )
        let boardRegister = try saveText(
            "Secret one",
            on: board.id,
            at: base.addingTimeInterval(4),
            in: store
        )
        if lockBeforePresent {
            try store.setLockedPutboardIDs([board.id])
        }
        return (store, board, otherBoard, historyRegister, boardRegister)
    }

    @Test func lockPersistenceAndProjectionSnapshotsStayUnchanged() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()

        let canonicalBefore = try seeded.store.putboards()
        let projectionBefore = try seeded.store.projectionSnapshot()
        let projectedSchemaNames = Set(ProjectionSchema.schema.entities.map(\.name))
        let canonicalSchemaNames = Set(CanonicalSchema.schema.entities.map(\.name))

        #expect(overlay.lockPutboard(id: seeded.board.id))
        #expect(overlay.lockedPutboardIDs == [seeded.board.id])
        #expect(overlay.isPutboardLocked(seeded.board.id))
        #expect(!overlay.isPutboardSessionUnlocked(seeded.board.id))
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(overlay.isPutboardAccessible(seeded.otherBoard.id))
        #expect(overlay.accessiblePutboardIDs == [historyID, seeded.otherBoard.id])
        #expect(try seeded.store.lockedPutboardIDs() == [seeded.board.id])
        #expect(try seeded.store.putboards() == canonicalBefore)
        #expect(try seeded.store.projectionSnapshot() == projectionBefore)
        #expect(
            canonicalSchemaNames == ["AppSetting", "Putboard", "Register"]
        )
        #expect(
            projectedSchemaNames == [
                "ProjectedHistoryCapacity", "ProjectedPutboard", "ProjectedRegister",
            ]
        )

        // Device-local lock state persists into a fresh overlay session.
        let reopenedProvider = FakePutboardUnlockProvider()
        let reopened = makeOverlay(store: seeded.store, provider: reopenedProvider)
        await reopened.presentForTesting()
        #expect(reopened.lockedPutboardIDs == [seeded.board.id])
        #expect(!reopened.isPutboardAccessible(seeded.board.id))
        #expect(try seeded.store.putboards() == canonicalBefore)
        #expect(try seeded.store.projectionSnapshot() == projectionBefore)

        // Unlocking only affects the session; canonical/projection snapshots stay untouched.
        reopenedProvider.immediateOutcome = .unlocked
        reopened.selectPutboard(id: seeded.board.id)
        await reopened.waitForPendingUnlock()
        await reopened.loadVisibleRegistersForTesting()
        #expect(reopened.activePutboardID == seeded.board.id)
        #expect(reopened.isPutboardSessionUnlocked(seeded.board.id))
        #expect(reopened.isPutboardAccessible(seeded.board.id))
        #expect(reopened.accessiblePutboardIDs.contains(seeded.board.id))
        #expect(try seeded.store.lockedPutboardIDs() == [seeded.board.id])
        #expect(try seeded.store.projectionSnapshot() == projectionBefore)
        #expect(try seeded.store.putboards() == canonicalBefore)
    }

    @Test func selectingLockedTabAuthenticatesWithNameAndActivatesOnSuccess() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])

        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest()
        #expect(provider.requestedReasons.count == 1)
        #expect(provider.requestedReasons[0].contains("Private"))
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)

        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()

        #expect(overlay.activePutboardID == seeded.board.id)
        #expect(overlay.registers.map(\.text) == ["Secret one"])
        #expect(overlay.selectedRegister?.text == "Secret one")
        #expect(overlay.sessionUnlockedPutboardIDs == [seeded.board.id])
        #expect(try seeded.store.lastViewedPutboardID() == seeded.board.id)
    }

    @Test func cancelAndFailureLeavePreviousPresentationStateUnchanged() async throws {
        let seeded = try seedLockedBoard()
        let secondHistory = try saveText(
            "History two",
            on: historyID,
            at: base.addingTimeInterval(10),
            in: seeded.store
        )
        let provider = FakePutboardUnlockProvider()
        var notices: [ToastSpec] = []
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()
        overlay.searchQuery = "History"
        await overlay.loadVisibleRegistersForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegister?.id == seeded.historyRegister.id)

        let activeBefore = overlay.activePutboardID
        let queryBefore = overlay.searchQuery
        let visibleBefore = overlay.visibleRegisterSummaries
        let selectionBefore = overlay.selectedRegisterID
        let searchTokenBefore = overlay.searchResetToken
        let scrollStartTokenBefore = overlay.scrollToStartToken

        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest()
        provider.respond(.cancelled)
        await overlay.waitForPendingUnlock()

        #expect(overlay.activePutboardID == activeBefore)
        #expect(overlay.searchQuery == queryBefore)
        #expect(overlay.visibleRegisterSummaries == visibleBefore)
        #expect(overlay.selectedRegisterID == selectionBefore)
        #expect(overlay.searchResetToken == searchTokenBefore)
        #expect(overlay.scrollToStartToken == scrollStartTokenBefore)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(notices.isEmpty)

        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest(count: 2)
        provider.respond(.failed("Authentication failed."))
        await overlay.waitForPendingUnlock()

        #expect(overlay.activePutboardID == activeBefore)
        #expect(overlay.searchQuery == queryBefore)
        #expect(overlay.visibleRegisterSummaries == visibleBefore)
        #expect(overlay.selectedRegisterID == selectionBefore)
        #expect(overlay.searchResetToken == searchTokenBefore)
        #expect(overlay.scrollToStartToken == scrollStartTokenBefore)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(notices.map(\.message) == ["Authentication failed."])
        #expect(try seeded.store.register(id: secondHistory.id) != nil)
    }

    @Test func authenticationUnavailableDisablesLockAndKeepsLockedBoardsInaccessible()
        async throws
    {
        let seeded = try seedLockedBoard()
        let unlockedBoard = try seeded.store.createPutboard(
            name: "Unlocked",
            color: .green,
            at: base.addingTimeInterval(20)
        )
        let reason = "Touch ID is not set up on this Mac."
        let provider = FakePutboardUnlockProvider()
        provider.unlockAvailability = .unavailable(reason: reason)
        var notices: [ToastSpec] = []
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()

        #expect(!overlay.isPutboardAuthenticationAvailable)
        #expect(overlay.putboardUnlockUnavailableReason == reason)
        #expect(!overlay.canLockPutboard(id: unlockedBoard.id))
        #expect(!overlay.canLockPutboard(id: seeded.board.id))
        #expect(!overlay.lockPutboard(id: unlockedBoard.id))
        #expect(!overlay.isPutboardLocked(unlockedBoard.id))
        #expect(try !seeded.store.lockedPutboardIDs().contains(unlockedBoard.id))
        #expect(overlay.isPutboardAccessible(unlockedBoard.id))
        #expect(notices.map(\.message) == [reason])

        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(
            overlay.accessiblePutboardIDs
                == [historyID, seeded.otherBoard.id, unlockedBoard.id]
        )
        overlay.selectPutboard(id: seeded.board.id)
        await overlay.waitForPendingUnlock()
        #expect(provider.requestedReasons.isEmpty)
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(notices.map(\.message) == [reason, reason])
        #expect(try seeded.store.lockedPutboardIDs() == [seeded.board.id])

        // A locked last-viewed Putboard also falls back to Clipboard History.
        try seeded.store.setLastViewedPutboardID(seeded.board.id)
        let reopened = makeOverlay(store: seeded.store, provider: provider)
        await reopened.presentForTesting()
        #expect(reopened.activePutboardID == historyID)
        #expect(!reopened.isPutboardAccessible(seeded.board.id))
        #expect(try seeded.store.lastViewedPutboardID() == seeded.board.id)
    }

    @Test func clipboardHistoryCannotBeLockedAndStaleUUIDsArePruned() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let staleID = UUID()
        try seeded.store.setLockedPutboardIDs([historyID, seeded.board.id, staleID])

        let overlay = makeOverlay(store: seeded.store)
        await overlay.presentForTesting()

        #expect(overlay.lockedPutboardIDs == [seeded.board.id])
        #expect(try seeded.store.lockedPutboardIDs() == [seeded.board.id])
        #expect(!overlay.isPutboardLocked(historyID))
        #expect(overlay.isPutboardAccessible(historyID))
        #expect(!overlay.canLockPutboard(id: historyID))
        #expect(!overlay.lockPutboard(id: historyID))
        #expect(!overlay.lockedPutboardIDs.contains(historyID))

        try seeded.store.setSetting(
            "not valid json",
            forKey: PutboardSettingKeys.lockedPutboardIDs
        )
        overlay.loadPutboards()
        #expect(overlay.lockedPutboardIDs.isEmpty)
        #expect(try seeded.store.lockedPutboardIDs().isEmpty)
        #expect(overlay.isPutboardAccessible(seeded.board.id))
    }

    @Test func deletingPutboardRemovesLockEntryAndLockedManagementIsRejected() async throws {
        let seeded = try seedLockedBoard()
        let directlyDeleted = try seeded.store.createPutboard(
            name: "Direct",
            color: .gray,
            at: base.addingTimeInterval(30)
        )
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()

        // Direct store deletion removes the device-local lock entry as well.
        try seeded.store.addLockedPutboardID(directlyDeleted.id)
        #expect(try seeded.store.lockedPutboardIDs().contains(directlyDeleted.id))
        try seeded.store.deleteCustomPutboard(id: directlyDeleted.id, at: base)
        #expect(try !seeded.store.lockedPutboardIDs().contains(directlyDeleted.id))
        overlay.loadPutboards()

        // Locked Putboard management is rejected without mutation.
        let nameBefore = seeded.board.name
        let colorBefore = seeded.board.color
        overlay.beginRenamingPutboard(id: seeded.board.id)
        #expect(overlay.editingPutboardID == nil)
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.renamePutboard(id: seeded.board.id, to: "Renamed")
        }
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.recolorPutboard(id: seeded.board.id, color: .green)
        }
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.deletePutboard(id: seeded.board.id)
        }
        #expect(try seeded.store.putboard(id: seeded.board.id)?.name == nameBefore)
        #expect(try seeded.store.putboard(id: seeded.board.id)?.color == colorBefore)
        #expect(try seeded.store.lockedPutboardIDs() == [seeded.board.id])

        // Register moves into, out of, or targeting a locked Putboard are rejected.
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.moveRegister(id: seeded.historyRegister.id, to: seeded.board.id)
        }
        #expect(
            try seeded.store.register(id: seeded.historyRegister.id)?.putboardID == historyID
        )
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.moveRegister(id: seeded.boardRegister.id, to: seeded.otherBoard.id)
        }
        #expect(
            try seeded.store.register(id: seeded.boardRegister.id)?.putboardID
                == seeded.board.id
        )
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.moveSelectedRegisters(to: seeded.board.id)
        }
        #expect(
            try seeded.store.register(id: seeded.historyRegister.id)?.putboardID == historyID
        )
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.moveRegisters(
                ids: [seeded.boardRegister.id],
                to: seeded.otherBoard.id
            )
        }
        #expect(
            try seeded.store.register(id: seeded.boardRegister.id)?.putboardID
                == seeded.board.id
        )
        #expect(throws: PutboardAccessError.inaccessiblePutboard(seeded.board.id)) {
            try overlay.deleteRegisters(ids: [seeded.boardRegister.id])
        }
        #expect(try seeded.store.register(id: seeded.boardRegister.id) != nil)
        #expect(
            overlay.otherPutboards(for: seeded.historyRegister).map(\.id)
                == [seeded.otherBoard.id]
        )

        // Reordering tabs exposes no content and remains allowed while locked.
        overlay.movePutboardTab(id: seeded.otherBoard.id, to: seeded.board.id)
        #expect(
            overlay.putboards.filter(\.isCustom).map(\.id) == [
                seeded.otherBoard.id, seeded.board.id,
            ]
        )

        // Unlocking for the session restores management and deferred deletion.
        provider.immediateOutcome = .unlocked
        overlay.selectPutboard(id: seeded.board.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isPutboardAccessible(seeded.board.id))
        try overlay.recolorPutboard(id: seeded.board.id, color: .green)
        #expect(try seeded.store.putboard(id: seeded.board.id)?.color == .green)
        try overlay.moveRegister(id: seeded.historyRegister.id, to: seeded.board.id)
        #expect(
            try seeded.store.register(id: seeded.historyRegister.id)?.putboardID
                == seeded.board.id
        )
        try overlay.deletePutboard(id: seeded.board.id, at: base.addingTimeInterval(40))
        #expect(try seeded.store.putboard(id: seeded.board.id) == nil)
        #expect(try !seeded.store.lockedPutboardIDs().contains(seeded.board.id))
        #expect(!overlay.lockedPutboardIDs.contains(seeded.board.id))
        #expect(overlay.activePutboardID == historyID)
    }

    @Test func inaccessibleRegistersAreNeverLoadedUntilSessionUnlock() async throws {
        let seeded = try seedLockedBoard()
        let otherID = seeded.otherBoard.id
        let hSummary = RegisterSummary(id: seeded.historyRegister.id)
        let aSummary = RegisterSummary(id: seeded.boardRegister.id)
        let oID = UUID()
        let oSummary = RegisterSummary(id: oID)
        let loaded = Dictionary(
            uniqueKeysWithValues: [seeded.historyRegister, seeded.boardRegister].map { snapshot in
                (
                    snapshot.id,
                    RegisterCardPresentationBuilder.make(
                        register: snapshot,
                        missingReferences: []
                    )
                )
            }
        )
        let loader = FakeRegisterLoader(
            active: [hSummary],
            summariesByPutboard: [
                historyID: [hSummary],
                seeded.board.id: [aSummary],
                otherID: [oSummary],
            ],
            loaded: loaded
        )
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider, loader: loader)
        await overlay.presentForTesting()

        #expect(await loader.summaryRequests.map(\.putboardID) == [historyID])
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.accessiblePutboards.map(\.id) == [historyID, otherID])

        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest()
        #expect(await loader.summaryRequests.map(\.putboardID) == [historyID])
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.loadedRegister(for: seeded.boardRegister.id) == nil)
        provider.respond(.cancelled)
        await overlay.waitForPendingUnlock()
        #expect(await loader.summaryRequests.map(\.putboardID) == [historyID])
        #expect(overlay.registers.map(\.text) == ["History one"])

        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest(count: 2)
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(await loader.summaryRequests.map(\.putboardID) == [historyID, seeded.board.id])
        #expect(overlay.activePutboardID == seeded.board.id)
        #expect(overlay.registers.map(\.text) == ["Secret one"])
    }

    @Test func lockingActivePutboardRelocksAndResetsPresentationToHistory() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let secondHistory = try saveText(
            "History newest",
            on: historyID,
            at: base.addingTimeInterval(10),
            in: seeded.store
        )
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: seeded.board.id)
        await overlay.loadVisibleRegistersForTesting()
        overlay.searchQuery = "Secret"
        await overlay.loadVisibleRegistersForTesting()
        overlay.toggleSearch()
        let searchToken = overlay.searchResetToken
        let scrollToken = overlay.scrollToStartToken

        #expect(overlay.activePutboardID == seeded.board.id)
        #expect(overlay.lockPutboard(id: seeded.board.id))

        #expect(overlay.lockedPutboardIDs == [seeded.board.id])
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchResetToken > searchToken)
        #expect(overlay.scrollToStartToken > scrollToken)
        #expect(overlay.loadedRegister(for: seeded.boardRegister.id) == nil)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.map(\.text) == ["History newest", "History one"])
        #expect(overlay.selectedRegisterID == secondHistory.id)
        #expect(try seeded.store.lastViewedPutboardID() == historyID)
    }

    @Test func activePutboardLockedExternallyReloadsToHistoryWithResetPresentation() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let overlay = makeOverlay(store: seeded.store)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: seeded.board.id)
        await overlay.loadVisibleRegistersForTesting()
        overlay.searchQuery = "Secret"
        await overlay.loadVisibleRegistersForTesting()
        let searchToken = overlay.searchResetToken
        let scrollToken = overlay.scrollToStartToken

        try seeded.store.addLockedPutboardID(seeded.board.id)
        overlay.loadPutboards()

        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchResetToken > searchToken)
        #expect(overlay.scrollToStartToken > scrollToken)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.map(\.text) == ["History one"])
    }

    @Test func lockedLastViewedFallsBackToHistoryWithoutOverwritingUntilUserChooses()
        async throws
    {
        let seeded = try seedLockedBoard()
        try seeded.store.setLastViewedPutboardID(seeded.board.id)
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()

        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(try seeded.store.lastViewedPutboardID() == seeded.board.id)
        #expect(provider.requestedReasons.isEmpty)

        // Cycling skips inaccessible Putboards and never prompts for them.
        overlay.showNextPutboard()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == seeded.otherBoard.id)
        #expect(provider.requestedReasons.isEmpty)
        #expect(try seeded.store.lastViewedPutboardID() == seeded.otherBoard.id)
        overlay.showNextPutboard()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == historyID)

        // Manual launch also preserves a locked last-viewed selection.
        try seeded.store.setLastViewedPutboardID(seeded.board.id)
        let manualLaunch = makeOverlay(store: seeded.store, provider: provider)
        await manualLaunch.presentForTesting(preferClipboardHistory: true)
        #expect(manualLaunch.activePutboardID == historyID)
        #expect(try seeded.store.lastViewedPutboardID() == seeded.board.id)
    }

    @Test func markDismissedClearsSessionUnlocksAndRelocksAllLockedPutboards() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakePutboardUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: seeded.board.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == seeded.board.id)
        #expect(overlay.sessionUnlockedPutboardIDs == [seeded.board.id])
        #expect(try seeded.store.lastViewedPutboardID() == seeded.board.id)

        overlay.markDismissed()
        #expect(!overlay.isPresented)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(overlay.lockedPutboardIDs == [seeded.board.id])

        await overlay.presentForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(try seeded.store.lastViewedPutboardID() == seeded.board.id)
    }

    @Test func dismissalCancelsUnlockAndIgnoresLateSuccess() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakePutboardUnlockProvider()
        provider.ignoresCancellation = true
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.markDismissed()
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()

        #expect(!overlay.isPresented)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(overlay.activePutboardID == historyID)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(try seeded.store.lastViewedPutboardID() == nil)

        await overlay.presentForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
    }

    @Test func selectingAnotherPutboardCancelsPendingUnlock() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.selectPutboard(id: seeded.otherBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()

        #expect(overlay.activePutboardID == seeded.otherBoard.id)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(provider.requestedReasons.count == 1)
    }

    @Test func lateUnlockSuccessAfterAnotherPutboardSelectedIsIgnored() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakePutboardUnlockProvider()
        provider.ignoresCancellation = true
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.selectPutboard(id: seeded.otherBoard.id)
        await overlay.loadVisibleRegistersForTesting()
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()

        #expect(overlay.activePutboardID == seeded.otherBoard.id)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(try seeded.store.lastViewedPutboardID() == seeded.otherBoard.id)
    }

    @Test func cancellationAwareProviderCompletesWhenOverlayDismisses() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.markDismissed()
        await overlay.waitForPendingUnlock()

        #expect(!overlay.isPresented)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(seeded.board.id))
        #expect(overlay.activePutboardID == historyID)
    }
}
