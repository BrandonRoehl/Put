import Foundation
import Testing

@testable import Put

struct OverlayLockedManagementTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private struct Fixture {
        let store: SwiftDataPutStore
        let privateBoard: RegisterBinSnapshot
        let otherBoard: RegisterBinSnapshot
        let history1: RegisterSnapshot
        let history2: RegisterSnapshot
        let private1: RegisterSnapshot
        let private2: RegisterSnapshot
        let other1: RegisterSnapshot
    }

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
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
            registerBinID: boardID,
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
        provider: FakeRegisterBinUnlockProvider? = nil
    ) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container),
            unlockProvider: provider ?? FakeRegisterBinUnlockProvider()
        )
    }

    private func seedFixture() throws -> Fixture {
        let store = try makeStore()
        let privateBoard = try store.createRegisterBin(
            name: "Private",
            color: .red,
            at: base.addingTimeInterval(1)
        )
        let otherBoard = try store.createRegisterBin(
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
        try store.setLockedRegisterBinIDs([privateBoard.id])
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
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()

        let lockedMenu = overlay.tabMenuConfiguration(for: fixture.privateBoard)
        #expect(
            lockedMenu
                == RegisterBinTabMenuConfiguration(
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
                == RegisterBinTabMenuConfiguration(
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
        #expect(historyMenu == RegisterBinTabMenuConfiguration(offersRename: true))

        // Authentication unavailable disables Unlock/Lock with an explanation
        // but never exposes management actions for an inaccessible RegisterBin.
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

        // Session unlock restores normal management actions and Lock RegisterBin.
        provider.unlockAvailability = .available
        provider.immediateOutcome = .unlocked
        overlay.selectRegisterBin(id: fixture.privateBoard.id)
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

    @Test func lockedRegisterBinManagementIsRejectedWithoutMutationUntilUnlocked() async throws {
        let fixture = try seedFixture()
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()

        let boardBefore = try #require(try fixture.store.registerBin(id: fixture.privateBoard.id))
        let registersBefore = try fixture.store.registers()
        let lockedBefore = try fixture.store.lockedRegisterBinIDs()
        let registerBinsBefore = try fixture.store.registerBins()

        overlay.beginRenamingRegisterBin(id: fixture.privateBoard.id)
        #expect(overlay.editingRegisterBinID == nil)
        overlay.commitRename(of: fixture.privateBoard.id, to: "Hacked")
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.renameRegisterBin(id: fixture.privateBoard.id, to: "Renamed")
        }
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.recolorRegisterBin(id: fixture.privateBoard.id, color: .green)
        }
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.deleteRegisterBin(id: fixture.privateBoard.id)
        }
        #expect(try fixture.store.registerBin(id: fixture.privateBoard.id) == boardBefore)
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.lockedRegisterBinIDs() == lockedBefore)
        #expect(try fixture.store.registerBins() == registerBinsBefore)
        #expect(overlay.lockedRegisterBinIDs == lockedBefore)
        #expect(overlay.editingRegisterBinID == nil)
        #expect(overlay.activeRegisterBinID == historyID)

        provider.immediateOutcome = .unlocked
        overlay.selectRegisterBin(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isRegisterBinAccessible(fixture.privateBoard.id))
        #expect(overlay.activeRegisterBinID == fixture.privateBoard.id)

        overlay.beginRenamingRegisterBin(id: fixture.privateBoard.id)
        #expect(overlay.editingRegisterBinID == fixture.privateBoard.id)
        overlay.commitRename(
            of: fixture.privateBoard.id,
            to: "Renamed",
            at: base.addingTimeInterval(20)
        )
        #expect(overlay.editingRegisterBinID == nil)
        #expect(try fixture.store.registerBin(id: fixture.privateBoard.id)?.name == "Renamed")
        try overlay.renameRegisterBin(
            id: fixture.privateBoard.id,
            to: "Renamed Twice",
            at: base.addingTimeInterval(21)
        )
        #expect(
            try fixture.store.registerBin(id: fixture.privateBoard.id)?.name == "Renamed Twice"
        )
        try overlay.recolorRegisterBin(
            id: fixture.privateBoard.id,
            color: .green,
            at: base.addingTimeInterval(22)
        )
        #expect(try fixture.store.registerBin(id: fixture.privateBoard.id)?.color == .green)
        #expect(try fixture.store.lockedRegisterBinIDs() == [fixture.privateBoard.id])
        #expect(try fixture.store.registers() == registersBefore)
    }

    @Test func deletingSessionUnlockedRegisterBinMovesRegistersToHistoryAndRemovesLockEntry()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakeRegisterBinUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == fixture.privateBoard.id)
        #expect(overlay.sessionUnlockedRegisterBinIDs == [fixture.privateBoard.id])
        let historyBefore = try fixture.store.registers(onRegisterBin: historyID)
        #expect(historyBefore.count == 2)

        try overlay.deleteRegisterBin(
            id: fixture.privateBoard.id,
            at: base.addingTimeInterval(30)
        )

        #expect(try fixture.store.registerBin(id: fixture.privateBoard.id) == nil)
        #expect(try fixture.store.registers(onRegisterBin: fixture.privateBoard.id).isEmpty)
        let historyAfter = try fixture.store.registers(onRegisterBin: historyID)
        #expect(historyAfter.count == historyBefore.count + 2)
        #expect(
            Set(historyAfter.map(\.id)).isSuperset(of: [
                fixture.private1.id, fixture.private2.id,
            ])
        )
        #expect(try fixture.store.lockedRegisterBinIDs().isEmpty)
        #expect(overlay.lockedRegisterBinIDs.isEmpty)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinLocked(fixture.privateBoard.id))
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(try fixture.store.lastViewedRegisterBinID() == historyID)
        #expect(!overlay.registerBins.contains { $0.id == fixture.privateBoard.id })
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.count == 4)
    }

    @Test func lockingAccessibleNonActiveRegisterBinClearsSessionUnlockAndPreservesPresentation()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakeRegisterBinUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        overlay.selectRegisterBin(id: fixture.otherBoard.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == fixture.otherBoard.id)
        #expect(overlay.sessionUnlockedRegisterBinIDs == [fixture.privateBoard.id])
        #expect(overlay.isRegisterBinAccessible(fixture.privateBoard.id))

        overlay.beginRenamingRegisterBin(id: fixture.privateBoard.id)
        #expect(overlay.editingRegisterBinID == fixture.privateBoard.id)

        let activeBefore = overlay.activeRegisterBinID
        let queryBefore = overlay.searchQuery
        let visibleBefore = overlay.visibleRegisterSummaries
        let selectionBefore = overlay.selectedRegisterID
        let searchTokenBefore = overlay.searchResetToken
        let scrollTokenBefore = overlay.scrollToStartToken

        #expect(overlay.lockRegisterBin(id: fixture.privateBoard.id))

        #expect(overlay.lockedRegisterBinIDs == [fixture.privateBoard.id])
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(fixture.privateBoard.id))
        #expect(overlay.editingRegisterBinID == nil)
        #expect(overlay.activeRegisterBinID == activeBefore)
        #expect(overlay.searchQuery == queryBefore)
        #expect(overlay.visibleRegisterSummaries == visibleBefore)
        #expect(overlay.selectedRegisterID == selectionBefore)
        #expect(overlay.searchResetToken == searchTokenBefore)
        #expect(overlay.scrollToStartToken == scrollTokenBefore)
        #expect(try fixture.store.lockedRegisterBinIDs() == [fixture.privateBoard.id])
        let menu = overlay.tabMenuConfiguration(for: fixture.privateBoard)
        #expect(menu.offersUnlock)
        #expect(!menu.offersRename)
        #expect(!menu.offersChangeColor)
        #expect(!menu.offersDelete)

        // Re-locking also blocks management again.
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.renameRegisterBin(id: fixture.privateBoard.id, to: "Blocked")
        }
        #expect(
            try fixture.store.registerBin(id: fixture.privateBoard.id)?.name == "Private"
        )
    }

    @Test func droppingRegistersOntoLockedTabIsRejectedWithoutMutationUntilUnlocked()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        var notices: [ToastSpec] = []
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()

        let registersBefore = try fixture.store.registers()
        let registerBinsBefore = try fixture.store.registerBins()

        #expect(
            !overlay.handleDrop(
                [.register(fixture.history1.id)],
                onto: fixture.privateBoard.id
            )
        )
        #expect(notices.map(\.message) == ["Unlock “Private” to move Registers."])
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.registerBins() == registerBinsBefore)
        #expect(overlay.activeRegisterBinID == historyID)

        #expect(
            !overlay.handleDrop(
                [.registers([fixture.history2.id, fixture.history1.id])],
                onto: fixture.privateBoard.id
            )
        )
        #expect(notices.count == 2)
        #expect(notices.last?.message == "Unlock “Private” to move Registers.")
        #expect(try fixture.store.registers() == registersBefore)

        // A drag payload sourced from a locked RegisterBin is also rejected
        // without mutating even when the destination is accessible.
        #expect(
            !overlay.handleDrop(
                [.register(fixture.private1.id)],
                onto: fixture.otherBoard.id
            )
        )
        #expect(
            notices.last?.message
                == RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id).message
        )
        #expect(try fixture.store.registers() == registersBefore)

        #expect(!overlay.handleDrop([.register(fixture.history1.id)], onto: UUID()))
        #expect(try fixture.store.registers() == registersBefore)

        // Tab drag-reorder stays allowed while locked because it reveals no content.
        #expect(
            overlay.handleDrop(
                [.registerBinTab(fixture.otherBoard.id)],
                onto: fixture.privateBoard.id
            )
        )
        #expect(
            overlay.registerBins.filter(\.isCustom).map(\.id) == [
                fixture.otherBoard.id, fixture.privateBoard.id,
            ]
        )
        #expect(overlay.lockedRegisterBinIDs == [fixture.privateBoard.id])
        #expect(provider.requestedReasons.isEmpty)
        #expect(try fixture.store.registers() == registersBefore)

        let orderBefore = overlay.registerBins.map(\.id)
        #expect(
            !overlay.handleDrop(
                [.registerBinTab(fixture.privateBoard.id)],
                onto: historyID
            )
        )
        #expect(overlay.registerBins.map(\.id) == orderBefore)

        // After session unlock, drops onto the RegisterBin move Registers normally.
        provider.immediateOutcome = .unlocked
        overlay.selectRegisterBin(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isRegisterBinAccessible(fixture.privateBoard.id))
        #expect(
            overlay.handleDrop(
                [.register(fixture.history1.id)],
                onto: fixture.privateBoard.id
            )
        )
        #expect(
            try fixture.store.register(id: fixture.history1.id)?.registerBinID
                == fixture.privateBoard.id
        )
        #expect(
            overlay.handleDrop(
                [.registers([fixture.history2.id, fixture.other1.id])],
                onto: fixture.privateBoard.id
            )
        )
        #expect(
            try fixture.store.register(id: fixture.history2.id)?.registerBinID
                == fixture.privateBoard.id
        )
        #expect(
            try fixture.store.register(id: fixture.other1.id)?.registerBinID
                == fixture.privateBoard.id
        )
        await overlay.loadVisibleRegistersForTesting()
    }

    @Test func droppingOntoCurrentBinPreservesRegistersAndMixedDropMovesOnlyOthers()
        async throws
    {
        let fixture = try seedFixture()
        let overlay = makeOverlay(store: fixture.store, provider: FakeRegisterBinUnlockProvider())
        await overlay.presentForTesting()

        let original = try fixture.store.registers()
        #expect(overlay.handleDrop([.register(fixture.history1.id)], onto: historyID))
        #expect(
            overlay.handleDrop(
                [.registers([fixture.history2.id, fixture.history1.id])],
                onto: historyID
            )
        )
        #expect(try fixture.store.registers() == original)

        let alreadyInDestination = try #require(
            try fixture.store.register(id: fixture.history1.id)
        )
        let moving = try #require(try fixture.store.register(id: fixture.other1.id))
        #expect(
            overlay.handleDrop(
                [.registers([fixture.history1.id, fixture.other1.id])],
                onto: historyID
            )
        )
        #expect(try fixture.store.register(id: fixture.history1.id) == alreadyInDestination)
        let moved = try #require(try fixture.store.register(id: fixture.other1.id))
        #expect(moved.registerBinID == historyID)
        #expect(moved.captureTime == moving.captureTime)
        await overlay.loadVisibleRegistersForTesting()
    }

    @Test func programmaticMovesIntoOrOutOfInaccessibleRegisterBinAreRejectedAtomically()
        async throws
    {
        let fixture = try seedFixture()
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: fixture.store, provider: provider)
        await overlay.presentForTesting()

        let registersBefore = try fixture.store.registers()
        let registerBinsBefore = try fixture.store.registerBins()
        let lockedBefore = try fixture.store.lockedRegisterBinIDs()

        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.moveRegister(
                id: fixture.history1.id,
                to: fixture.privateBoard.id
            )
        }
        #expect(try fixture.store.registers() == registersBefore)

        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.moveRegister(
                id: fixture.private1.id,
                to: fixture.otherBoard.id
            )
        }
        #expect(try fixture.store.registers() == registersBefore)

        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.moveRegisters(
                ids: [fixture.history1.id, fixture.history2.id],
                to: fixture.privateBoard.id
            )
        }
        #expect(try fixture.store.registers() == registersBefore)

        // A mixed batch rejects atomically: neither the accessible nor the
        // inaccessible source Register moves.
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.moveRegisters(
                ids: [fixture.other1.id, fixture.private1.id],
                to: historyID
            )
        }
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.register(id: fixture.other1.id)?.registerBinID == fixture.otherBoard.id)
        #expect(try fixture.store.register(id: fixture.private1.id)?.registerBinID == fixture.privateBoard.id)

        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(fixture.privateBoard.id)) {
            try overlay.deleteRegister(id: fixture.private1.id)
        }
        #expect(try fixture.store.registers() == registersBefore)
        #expect(try fixture.store.registerBins() == registerBinsBefore)
        #expect(try fixture.store.lockedRegisterBinIDs() == lockedBefore)
        #expect(overlay.lockedRegisterBinIDs == lockedBefore)

        // Move to RegisterBin destinations omit inaccessible RegisterBins.
        let history1Snapshot = try #require(try fixture.store.register(id: fixture.history1.id))
        #expect(overlay.otherRegisterBins(for: history1Snapshot).map(\.id) == [fixture.otherBoard.id])
        let private1Snapshot = try #require(try fixture.store.register(id: fixture.private1.id))
        #expect(
            overlay.otherRegisterBins(for: private1Snapshot).map(\.id) == [
                historyID, fixture.otherBoard.id,
            ]
        )

        // Unlock restores destinations and moves into and out of the RegisterBin.
        provider.immediateOutcome = .unlocked
        overlay.selectRegisterBin(id: fixture.privateBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(
            overlay.otherRegisterBins(for: history1Snapshot).map(\.id) == [
                fixture.privateBoard.id, fixture.otherBoard.id,
            ]
        )
        try overlay.moveRegister(
            id: fixture.private1.id,
            to: fixture.otherBoard.id,
            at: base.addingTimeInterval(50)
        )
        #expect(try fixture.store.register(id: fixture.private1.id)?.registerBinID == fixture.otherBoard.id)
        try overlay.moveRegisters(
            ids: [fixture.history1.id, fixture.history2.id],
            to: fixture.privateBoard.id,
            at: base.addingTimeInterval(51)
        )
        #expect(try fixture.store.register(id: fixture.history1.id)?.registerBinID == fixture.privateBoard.id)
        #expect(try fixture.store.register(id: fixture.history2.id)?.registerBinID == fixture.privateBoard.id)
        try overlay.moveRegister(
            id: fixture.private2.id,
            to: historyID,
            at: base.addingTimeInterval(52)
        )
        #expect(try fixture.store.register(id: fixture.private2.id)?.registerBinID == historyID)
        await overlay.loadVisibleRegistersForTesting()
    }
}
