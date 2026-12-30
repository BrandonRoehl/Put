import Foundation
import Testing

@testable import Put

struct OverlayLockedManagementTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private struct Fixture {
        let store: SwiftDataPutStore
        let privateBoard: PutboardSnapshot
        let otherBoard: PutboardSnapshot
        let history1: RegisterSnapshot
        let history2: RegisterSnapshot
        let private1: RegisterSnapshot
        let private2: RegisterSnapshot
        let other1: RegisterSnapshot
    }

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

    private func makeOverlay(
        store: SwiftDataPutStore,
        provider: FakePutboardUnlockProvider? = nil
    ) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container),
            unlockProvider: provider ?? FakePutboardUnlockProvider()
        )
    }

    private func seedFixture() throws -> Fixture {
        let store = try makeStore()
        let privateBoard = try store.createPutboard(
            name: "Private",
            color: .red,
            at: base.addingTimeInterval(1)
        )
        let otherBoard = try store.createPutboard(
            name: "Other",
            color: .blue,
            at: base.addingTimeInterval(2)
        )
        let history1 = try saveText(
            "History 1",
            on: historyID,
            at: base.addingTimeInterval(3),
            in: store
        )
        let history2 = try saveText(
            "History 2",
            on: historyID,
            at: base.addingTimeInterval(4),
            in: store
        )
        let private1 = try saveText(
            "Secret 1",
            on: privateBoard.id,
            at: base.addingTimeInterval(5),
            in: store
        )
        let private2 = try saveText(
            "Secret 2",
            on: privateBoard.id,
            at: base.addingTimeInterval(6),
            in: store
        )
        let other1 = try saveText(
            "Other 1",
            on: otherBoard.id,
            at: base.addingTimeInterval(7),
            in: store
        )
        try store.setLockedPutboardIDs([privateBoard.id])
        return Fixture(
            store: store,
            privateBoard: privateBoard,
            otherBoard: otherBoard,
            history1: history1,
            history2: history2,
            private1: private1,
            private2: private2,
            other1: other1
        )
    }

    @Test func inaccessibleTabMenuOffersOnlyUnlockAndAccessibleOffersManagement()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()

        let lockedMenu = overlay.tabMenuConfiguration(for: fixture.privateBoard)
        #expect(
            lockedMenu
                == PutboardTabMenuConfiguration(
                    offersUnlock: true,
                    isUnlockEnabled: true,
                    unavailableReason: nil
                )
        )
        #expect(!lockedMenu.offersRename)
        #expect(!lockedMenu.offersChangeColor)
        #expect(!lockedMenu.offersLock)
        #expect(!lockedMenu.offersDelete)

        let accessibleMenu = overlay.tabMenuConfiguration(for: fixture.otherBoard)
        #expect(
            accessibleMenu
                == PutboardTabMenuConfiguration(
                    offersRename: true,
                    offersChangeColor: true,
                    offersLock: true,
                    offersDelete: true,
                    isLockEnabled: true,
                    unavailableReason: nil
                )
        )
        #expect(!accessibleMenu.offersUnlock)

        let historyMenu = overlay.tabMenuConfiguration(for: .clipboardHistory())
        #expect(historyMenu == PutboardTabMenuConfiguration())

        // Authentication unavailable disables Unlock/Lock with an explanation
        // but never exposes management actions for an inaccessible Putboard.
        let reason = "Touch ID is not set up on this Mac."
        provider.unlockAvailability = .unavailable(reason: reason)
        let unavailableLocked = overlay.tabMenuConfiguration(for: fixture.privateBoard)
        #expect(unavailableLocked.offersUnlock)
        #expect(!unavailableLocked.isUnlockEnabled)
        #expect(unavailableLocked.unavailableReason == reason)
        #expect(!unavailableLocked.offersRename)
        #expect(!unavailableLocked.offersChangeColor)
        #expect(!unavailableLocked.offersLock)
        #expect(!unavailableLocked.offersDelete)
        let unavailableAccessible = overlay.tabMenuConfiguration(for: fixture.otherBoard)
        #expect(unavailableAccessible.offersLock)
        #expect(!unavailableAccessible.isLockEnabled)
        #expect(unavailableAccessible.unavailableReason == reason)
        #expect(unavailableAccessible.offersRename)
        #expect(unavailableAccessible.offersChangeColor)
        #expect(unavailableAccessible.offersDelete)

        // Session unlock restores normal management actions and Lock Putboard.
        provider.unlockAvailability = .available
        provider.immediateOutcome = .unlocked
        overlay.selectPutboard(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        let unlockedMenu = overlay.tabMenuConfiguration(for: fixture.privateBoard)
        #expect(unlockedMenu.offersRename)
        #expect(unlockedMenu.offersChangeColor)
        #expect(unlockedMenu.offersLock)
        #expect(unlockedMenu.isLockEnabled)
        #expect(unlockedMenu.offersDelete)
        #expect(!unlockedMenu.offersUnlock)
    }

    @Test func lockedPutboardManagementIsRejectedWithoutMutationUntilUnlocked() async throws {
        let fixture = try seedFixture()
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()

        let boardBefore = try #require(try fixture.store.putboard(id: fixture.privateBoard.id))
        let registersBefore = try fixture.store.registers()
        let lockedBefore = try fixture.store.lockedPutboardIDs()
        let putboardsBefore = try fixture.store.putboards()

        overlay.beginRenamingPutboard(id: fixture.privateBoard.id)
        #expect(overlay.editingPutboardID == nil)
        overlay.commitRename(of: fixture.privateBoard.id, to: "Hacked")
        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.renamePutboard(id: fixture.privateBoard.id, to: "Renamed")
        }
        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.recolorPutboard(id: fixture.privateBoard.id, color: .green)
        }
        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.deletePutboard(id: fixture.privateBoard.id)
        }
        #expect(try fixture.store.putboard(id: fixture.privateBoard.id) == boardBefore)
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.lockedPutboardIDs() == lockedBefore)
        #expect(try fixture.store.putboards() == putboardsBefore)
        #expect(overlay.lockedPutboardIDs == lockedBefore)
        #expect(overlay.editingPutboardID == nil)
        #expect(overlay.activePutboardID == historyID)

        provider.immediateOutcome = .unlocked
        overlay.selectPutboard(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isPutboardAccessible(fixture.privateBoard.id))
        #expect(overlay.activePutboardID == fixture.privateBoard.id)

        overlay.beginRenamingPutboard(id: fixture.privateBoard.id)
        #expect(overlay.editingPutboardID == fixture.privateBoard.id)
        overlay.commitRename(
            of: fixture.privateBoard.id,
            to: "Renamed",
            at: base.addingTimeInterval(20)
        )
        #expect(overlay.editingPutboardID == nil)
        #expect(try fixture.store.putboard(id: fixture.privateBoard.id)?.name == "Renamed")
        try overlay.renamePutboard(
            id: fixture.privateBoard.id,
            to: "Renamed Twice",
            at: base.addingTimeInterval(21)
        )
        #expect(
            try fixture.store.putboard(id: fixture.privateBoard.id)?.name == "Renamed Twice"
        )
        try overlay.recolorPutboard(
            id: fixture.privateBoard.id,
            color: .green,
            at: base.addingTimeInterval(22)
        )
        #expect(try fixture.store.putboard(id: fixture.privateBoard.id)?.color == .green)
        #expect(try fixture.store.lockedPutboardIDs() == [fixture.privateBoard.id])
        #expect(try fixture.store.registers() == registersBefore)
    }

    @Test func deletingSessionUnlockedPutboardMovesRegistersToHistoryAndRemovesLockEntry()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakePutboardUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == fixture.privateBoard.id)
        #expect(overlay.sessionUnlockedPutboardIDs == [fixture.privateBoard.id])
        let historyBefore = try fixture.store.registers(onPutboard: historyID)
        #expect(historyBefore.count == 2)

        try overlay.deletePutboard(
            id: fixture.privateBoard.id,
            at: base.addingTimeInterval(30)
        )

        #expect(try fixture.store.putboard(id: fixture.privateBoard.id) == nil)
        #expect(try fixture.store.registers(onPutboard: fixture.privateBoard.id).isEmpty)
        let historyAfter = try fixture.store.registers(onPutboard: historyID)
        #expect(historyAfter.count == historyBefore.count + 2)
        #expect(
            Set(historyAfter.map(\.id)).isSuperset(of: [
                fixture.private1.id, fixture.private2.id,
            ])
        )
        #expect(try fixture.store.lockedPutboardIDs().isEmpty)
        #expect(overlay.lockedPutboardIDs.isEmpty)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardLocked(fixture.privateBoard.id))
        #expect(overlay.activePutboardID == historyID)
        #expect(try fixture.store.lastViewedPutboardID() == historyID)
        #expect(!overlay.putboards.contains { $0.id == fixture.privateBoard.id })
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.count == 4)
    }

    @Test func lockingAccessibleNonActivePutboardClearsSessionUnlockAndPreservesPresentation()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakePutboardUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        overlay.selectPutboard(id: fixture.otherBoard.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == fixture.otherBoard.id)
        #expect(overlay.sessionUnlockedPutboardIDs == [fixture.privateBoard.id])
        #expect(overlay.isPutboardAccessible(fixture.privateBoard.id))

        overlay.beginRenamingPutboard(id: fixture.privateBoard.id)
        #expect(overlay.editingPutboardID == fixture.privateBoard.id)

        let activeBefore = overlay.activePutboardID
        let queryBefore = overlay.searchQuery
        let visibleBefore = overlay.visibleRegisterSummaries
        let selectionBefore = overlay.selectedRegisterID
        let searchTokenBefore = overlay.searchResetToken
        let scrollTokenBefore = overlay.scrollToStartToken

        #expect(overlay.lockPutboard(id: fixture.privateBoard.id))

        #expect(overlay.lockedPutboardIDs == [fixture.privateBoard.id])
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(fixture.privateBoard.id))
        #expect(overlay.editingPutboardID == nil)
        #expect(overlay.activePutboardID == activeBefore)
        #expect(overlay.searchQuery == queryBefore)
        #expect(overlay.visibleRegisterSummaries == visibleBefore)
        #expect(overlay.selectedRegisterID == selectionBefore)
        #expect(overlay.searchResetToken == searchTokenBefore)
        #expect(overlay.scrollToStartToken == scrollTokenBefore)
        #expect(try fixture.store.lockedPutboardIDs() == [fixture.privateBoard.id])
        let menu = overlay.tabMenuConfiguration(for: fixture.privateBoard)
        #expect(menu.offersUnlock)
        #expect(!menu.offersRename)
        #expect(!menu.offersChangeColor)
        #expect(!menu.offersDelete)

        // Re-locking also blocks management again.
        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.renamePutboard(id: fixture.privateBoard.id, to: "Blocked")
        }
        #expect(
            try fixture.store.putboard(id: fixture.privateBoard.id)?.name == "Private"
        )
    }

    @Test func droppingRegistersOntoLockedTabIsRejectedWithoutMutationUntilUnlocked()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        var notices: [ToastSpec] = []
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()

        let registersBefore = try fixture.store.registers()
        let putboardsBefore = try fixture.store.putboards()

        #expect(
            !overlay.handleDrop(
                [.register(fixture.history1.id)],
                onto: fixture.privateBoard.id
            )
        )
        #expect(notices.map(\.message) == ["Unlock “Private” to move Registers."])
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.putboards() == putboardsBefore)
        #expect(overlay.activePutboardID == historyID)

        #expect(
            !overlay.handleDrop(
                [.registers([fixture.history2.id, fixture.history1.id])],
                onto: fixture.privateBoard.id
            )
        )
        #expect(notices.count == 2)
        #expect(notices.last?.message == "Unlock “Private” to move Registers.")
        #expect(try fixture.store.registers() == registersBefore)

        // A drag payload sourced from a locked Putboard is also rejected
        // without mutating even when the destination is accessible.
        #expect(
            !overlay.handleDrop(
                [.register(fixture.private1.id)],
                onto: fixture.otherBoard.id
            )
        )
        #expect(
            notices.last?.message
                == PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id).message
        )
        #expect(try fixture.store.registers() == registersBefore)

        #expect(!overlay.handleDrop([.register(fixture.history1.id)], onto: UUID()))
        #expect(try fixture.store.registers() == registersBefore)

        // Tab drag-reorder stays allowed while locked because it reveals no content.
        #expect(
            overlay.handleDrop(
                [.putboardTab(fixture.otherBoard.id)],
                onto: fixture.privateBoard.id
            )
        )
        #expect(
            overlay.putboards.filter(\.isCustom).map(\.id) == [
                fixture.otherBoard.id, fixture.privateBoard.id,
            ]
        )
        #expect(overlay.lockedPutboardIDs == [fixture.privateBoard.id])
        #expect(provider.requestedReasons.isEmpty)
        #expect(try fixture.store.registers() == registersBefore)

        let orderBefore = overlay.putboards.map(\.id)
        #expect(
            !overlay.handleDrop(
                [.putboardTab(fixture.privateBoard.id)],
                onto: historyID
            )
        )
        #expect(overlay.putboards.map(\.id) == orderBefore)

        // After session unlock, drops onto the Putboard move Registers normally.
        provider.immediateOutcome = .unlocked
        overlay.selectPutboard(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isPutboardAccessible(fixture.privateBoard.id))
        #expect(
            overlay.handleDrop(
                [.register(fixture.history1.id)],
                onto: fixture.privateBoard.id
            )
        )
        #expect(
            try fixture.store.register(id: fixture.history1.id)?.putboardID
                == fixture.privateBoard.id
        )
        #expect(
            overlay.handleDrop(
                [.registers([fixture.history2.id, fixture.other1.id])],
                onto: fixture.privateBoard.id
            )
        )
        #expect(
            try fixture.store.register(id: fixture.history2.id)?.putboardID
                == fixture.privateBoard.id
        )
        #expect(
            try fixture.store.register(id: fixture.other1.id)?.putboardID
                == fixture.privateBoard.id
        )
        await overlay.loadVisibleRegistersForTesting()
    }

    @Test func programmaticMovesIntoOrOutOfInaccessiblePutboardAreRejectedAtomically()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()

        let registersBefore = try fixture.store.registers()
        let putboardsBefore = try fixture.store.putboards()
        let lockedBefore = try fixture.store.lockedPutboardIDs()

        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.moveRegister(
                id: fixture.history1.id,
                to: fixture.privateBoard.id
            )
        }
        #expect(try fixture.store.registers() == registersBefore)

        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.moveRegister(
                id: fixture.private1.id,
                to: fixture.otherBoard.id
            )
        }
        #expect(try fixture.store.registers() == registersBefore)

        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.moveRegisters(
                ids: [fixture.history1.id, fixture.history2.id],
                to: fixture.privateBoard.id
            )
        }
        #expect(try fixture.store.registers() == registersBefore)

        // A mixed batch rejects atomically: neither the accessible nor the
        // inaccessible source Register moves.
        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.moveRegisters(
                ids: [fixture.other1.id, fixture.private1.id],
                to: historyID
            )
        }
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.register(id: fixture.other1.id)?.putboardID == fixture.otherBoard.id)
        #expect(try fixture.store.register(id: fixture.private1.id)?.putboardID == fixture.privateBoard.id)

        #expect(throws: PutboardAccessError.inaccessiblePutboard(fixture.privateBoard.id)) {
            try overlay.deleteRegister(id: fixture.private1.id)
        }
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.putboards() == putboardsBefore)
        #expect(try fixture.store.lockedPutboardIDs() == lockedBefore)
        #expect(overlay.lockedPutboardIDs == lockedBefore)

        // Move to Putboard destinations omit inaccessible Putboards.
        let history1Snapshot = try #require(try fixture.store.register(id: fixture.history1.id))
        #expect(overlay.otherPutboards(for: history1Snapshot).map(\.id) == [fixture.otherBoard.id])
        let private1Snapshot = try #require(try fixture.store.register(id: fixture.private1.id))
        #expect(
            overlay.otherPutboards(for: private1Snapshot).map(\.id) == [
                historyID, fixture.otherBoard.id,
            ]
        )

        // Unlock restores destinations and moves into and out of the Putboard.
        provider.immediateOutcome = .unlocked
        overlay.selectPutboard(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(
            overlay.otherPutboards(for: history1Snapshot).map(\.id) == [
                fixture.privateBoard.id, fixture.otherBoard.id,
            ]
        )
        try overlay.moveRegister(
            id: fixture.private1.id,
            to: fixture.otherBoard.id,
            at: base.addingTimeInterval(50)
        )
        #expect(try fixture.store.register(id: fixture.private1.id)?.putboardID == fixture.otherBoard.id)
        try overlay.moveRegisters(
            ids: [fixture.history1.id, fixture.history2.id],
            to: fixture.privateBoard.id,
            at: base.addingTimeInterval(51)
        )
        #expect(try fixture.store.register(id: fixture.history1.id)?.putboardID == fixture.privateBoard.id)
        #expect(try fixture.store.register(id: fixture.history2.id)?.putboardID == fixture.privateBoard.id)
        try overlay.moveRegister(
            id: fixture.private2.id,
            to: historyID,
            at: base.addingTimeInterval(52)
        )
        #expect(try fixture.store.register(id: fixture.private2.id)?.putboardID == historyID)
        await overlay.loadVisibleRegistersForTesting()
    }
}
