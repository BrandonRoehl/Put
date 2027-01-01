import Foundation
import Testing

@testable import Put

struct OverlayLockTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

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

    @MainActor
    private func makeOverlay(
        store: SwiftDataPutStore,
        provider: FakeRegisterBinUnlockProvider? = nil,
        loader: (any RegisterLoading)? = nil
    ) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: loader ?? SwiftDataRegisterLoader(container: store.container),
            unlockProvider: provider ?? FakeRegisterBinUnlockProvider()
        )
    }

    private func seedLockedBoard(
        lockBeforePresent: Bool = true
    ) throws -> (
        store: SwiftDataPutStore,
        board: RegisterBinSnapshot,
        otherBoard: RegisterBinSnapshot,
        historyRegister: RegisterSnapshot,
        boardRegister: RegisterSnapshot
    ) {
        let store = try makeStore()
        let board = try store.createRegisterBin(
            name: "Private",
            color: .red,
            at: base.addingTimeInterval(1)
        )
        let otherBoard = try store.createRegisterBin(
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
            try store.setLockedRegisterBinIDs([board.id])
        }
        return (store, board, otherBoard, historyRegister, boardRegister)
    }

    @Test func lockPersistenceAndProjectionSnapshotsStayUnchanged() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()

        let canonicalBefore = try seeded.store.registerBins()
        let projectionBefore = try seeded.store.projectionSnapshot()
        let projectedSchemaNames = Set(ProjectionSchema.schema.entities.map(\.name))
        let canonicalSchemaNames = Set(CanonicalSchema.schema.entities.map(\.name))

        #expect(overlay.lockRegisterBin(id: seeded.board.id))
        #expect(overlay.lockedRegisterBinIDs == [seeded.board.id])
        #expect(overlay.isRegisterBinLocked(seeded.board.id))
        #expect(!overlay.isRegisterBinSessionUnlocked(seeded.board.id))
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(overlay.isRegisterBinAccessible(seeded.otherBoard.id))
        #expect(overlay.accessibleRegisterBinIDs == [historyID, seeded.otherBoard.id])
        #expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])
        #expect(try seeded.store.registerBins() == canonicalBefore)
        #expect(try seeded.store.projectionSnapshot() == projectionBefore)
        #expect(
            canonicalSchemaNames == ["AppSetting", "RegisterBin", "Register"]
        )
        #expect(
            projectedSchemaNames == [
                "ProjectedHistoryCapacity", "ProjectedRegisterBin", "ProjectedRegister",
            ]
        )

        // Device-local lock state persists into a fresh overlay session.
        let reopenedProvider = FakeRegisterBinUnlockProvider()
        let reopened = makeOverlay(store: seeded.store, provider: reopenedProvider)
        await reopened.presentForTesting()
        #expect(reopened.lockedRegisterBinIDs == [seeded.board.id])
        #expect(!reopened.isRegisterBinAccessible(seeded.board.id))
        #expect(try seeded.store.registerBins() == canonicalBefore)
        #expect(try seeded.store.projectionSnapshot() == projectionBefore)

        // Unlocking only affects the session; canonical/projection snapshots stay untouched.
        reopenedProvider.immediateOutcome = .unlocked
        reopened.selectRegisterBin(id: seeded.board.id)
        await reopened.waitForPendingUnlock()
        await reopened.loadVisibleRegistersForTesting()
        #expect(reopened.activeRegisterBinID == seeded.board.id)
        #expect(reopened.isRegisterBinSessionUnlocked(seeded.board.id))
        #expect(reopened.isRegisterBinAccessible(seeded.board.id))
        #expect(reopened.accessibleRegisterBinIDs.contains(seeded.board.id))
        #expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])
        #expect(try seeded.store.projectionSnapshot() == projectionBefore)
        #expect(try seeded.store.registerBins() == canonicalBefore)
    }

    @Test func selectingLockedTabAuthenticatesWithNameAndActivatesOnSuccess() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])

        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest()
        #expect(provider.requestedReasons.count == 1)
        #expect(provider.requestedReasons[0].contains("Private"))
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)

        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()

        #expect(overlay.activeRegisterBinID == seeded.board.id)
        #expect(overlay.registers.map(\.text) == ["Secret one"])
        #expect(overlay.selectedRegister?.text == "Secret one")
        #expect(overlay.sessionUnlockedRegisterBinIDs == [seeded.board.id])
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
    }

    @Test func cancelAndFailureLeavePreviousPresentationStateUnchanged() async throws {
        let seeded = try seedLockedBoard()
        let secondHistory = try saveText(
            "History two",
            on: historyID,
            at: base.addingTimeInterval(10),
            in: seeded.store
        )
        let provider = FakeRegisterBinUnlockProvider()
        var notices: [ToastSpec] = []
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()
        overlay.searchQuery = "History"
        await overlay.loadVisibleRegistersForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegister?.id == seeded.historyRegister.id)

        let activeBefore = overlay.activeRegisterBinID
        let queryBefore = overlay.searchQuery
        let visibleBefore = overlay.visibleRegisterSummaries
        let selectionBefore = overlay.selectedRegisterID
        let searchTokenBefore = overlay.searchResetToken
        let scrollStartTokenBefore = overlay.scrollToStartToken

        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest()
        provider.respond(.cancelled)
        await overlay.waitForPendingUnlock()

        #expect(overlay.activeRegisterBinID == activeBefore)
        #expect(overlay.searchQuery == queryBefore)
        #expect(overlay.visibleRegisterSummaries == visibleBefore)
        #expect(overlay.selectedRegisterID == selectionBefore)
        #expect(overlay.searchResetToken == searchTokenBefore)
        #expect(overlay.scrollToStartToken == scrollStartTokenBefore)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(notices.isEmpty)

        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest(count: 2)
        provider.respond(.failed("Authentication failed."))
        await overlay.waitForPendingUnlock()

        #expect(overlay.activeRegisterBinID == activeBefore)
        #expect(overlay.searchQuery == queryBefore)
        #expect(overlay.visibleRegisterSummaries == visibleBefore)
        #expect(overlay.selectedRegisterID == selectionBefore)
        #expect(overlay.searchResetToken == searchTokenBefore)
        #expect(overlay.scrollToStartToken == scrollStartTokenBefore)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(notices.map(\.message) == ["Authentication failed."])
        #expect(try seeded.store.register(id: secondHistory.id) != nil)
    }

    @Test func authenticationUnavailableDisablesLockAndKeepsLockedBoardsInaccessible()
        async throws
    {
        let seeded = try seedLockedBoard()
        let unlockedBoard = try seeded.store.createRegisterBin(
            name: "Unlocked",
            color: .green,
            at: base.addingTimeInterval(20)
        )
        let reason = "Touch ID is not set up on this Mac."
        let provider = FakeRegisterBinUnlockProvider()
        provider.unlockAvailability = .unavailable(reason: reason)
        var notices: [ToastSpec] = []
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        overlay.onNotice = { notices.append($0) }
        await overlay.presentForTesting()

        #expect(!overlay.isRegisterBinAuthenticationAvailable)
        #expect(overlay.registerBinUnlockUnavailableReason == reason)
        #expect(!overlay.canLockRegisterBin(id: unlockedBoard.id))
        #expect(!overlay.canLockRegisterBin(id: seeded.board.id))
        #expect(!overlay.lockRegisterBin(id: unlockedBoard.id))
        #expect(!overlay.isRegisterBinLocked(unlockedBoard.id))
        #expect(try !seeded.store.lockedRegisterBinIDs().contains(unlockedBoard.id))
        #expect(overlay.isRegisterBinAccessible(unlockedBoard.id))
        #expect(notices.map(\.message) == [reason])

        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(
            overlay.accessibleRegisterBinIDs
                == [historyID, seeded.otherBoard.id, unlockedBoard.id]
        )
        overlay.selectRegisterBin(id: seeded.board.id)
        await overlay.waitForPendingUnlock()
        #expect(provider.requestedReasons.isEmpty)
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(notices.map(\.message) == [reason, reason])
        #expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])

        // A locked last-viewed RegisterBin also falls back to Clipboard History.
        try seeded.store.setLastViewedRegisterBinID(seeded.board.id)
        let reopened = makeOverlay(store: seeded.store, provider: provider)
        await reopened.presentForTesting()
        #expect(reopened.activeRegisterBinID == historyID)
        #expect(!reopened.isRegisterBinAccessible(seeded.board.id))
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
    }

    @Test func clipboardHistoryCannotBeLockedAndStaleUUIDsArePruned() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let staleID = UUID()
        try seeded.store.setLockedRegisterBinIDs([historyID, seeded.board.id, staleID])

        let overlay = makeOverlay(store: seeded.store)
        await overlay.presentForTesting()

        #expect(overlay.lockedRegisterBinIDs == [seeded.board.id])
        #expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])
        #expect(!overlay.isRegisterBinLocked(historyID))
        #expect(overlay.isRegisterBinAccessible(historyID))
        #expect(!overlay.canLockRegisterBin(id: historyID))
        #expect(!overlay.lockRegisterBin(id: historyID))
        #expect(!overlay.lockedRegisterBinIDs.contains(historyID))

        try seeded.store.setSetting(
            "not valid json",
            forKey: RegisterBinSettingKeys.lockedRegisterBinIDs
        )
        overlay.loadRegisterBins()
        #expect(overlay.lockedRegisterBinIDs.isEmpty)
        #expect(try seeded.store.lockedRegisterBinIDs().isEmpty)
        #expect(overlay.isRegisterBinAccessible(seeded.board.id))
    }

    @Test func deletingRegisterBinRemovesLockEntryAndLockedManagementIsRejected() async throws {
        let seeded = try seedLockedBoard()
        let directlyDeleted = try seeded.store.createRegisterBin(
            name: "Direct",
            color: .gray,
            at: base.addingTimeInterval(30)
        )
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()

        // Direct store deletion removes the device-local lock entry as well.
        try seeded.store.addLockedRegisterBinID(directlyDeleted.id)
        #expect(try seeded.store.lockedRegisterBinIDs().contains(directlyDeleted.id))
        try seeded.store.deleteCustomRegisterBin(id: directlyDeleted.id, at: base)
        #expect(try !seeded.store.lockedRegisterBinIDs().contains(directlyDeleted.id))
        overlay.loadRegisterBins()

        // Locked RegisterBin management is rejected without mutation.
        let nameBefore = seeded.board.name
        let colorBefore = seeded.board.color
        overlay.beginRenamingRegisterBin(id: seeded.board.id)
        #expect(overlay.editingRegisterBinID == nil)
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.renameRegisterBin(id: seeded.board.id, to: "Renamed")
        }
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.recolorRegisterBin(id: seeded.board.id, color: .green)
        }
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.deleteRegisterBin(id: seeded.board.id)
        }
        #expect(try seeded.store.registerBin(id: seeded.board.id)?.name == nameBefore)
        #expect(try seeded.store.registerBin(id: seeded.board.id)?.color == colorBefore)
        #expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])

        // Register moves into, out of, or targeting a locked RegisterBin are rejected.
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.moveRegister(id: seeded.historyRegister.id, to: seeded.board.id)
        }
        #expect(
            try seeded.store.register(id: seeded.historyRegister.id)?.registerBinID == historyID
        )
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.moveRegister(id: seeded.boardRegister.id, to: seeded.otherBoard.id)
        }
        #expect(
            try seeded.store.register(id: seeded.boardRegister.id)?.registerBinID
                == seeded.board.id
        )
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.moveSelectedRegisters(to: seeded.board.id)
        }
        #expect(
            try seeded.store.register(id: seeded.historyRegister.id)?.registerBinID == historyID
        )
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.moveRegisters(
                ids: [seeded.boardRegister.id],
                to: seeded.otherBoard.id
            )
        }
        #expect(
            try seeded.store.register(id: seeded.boardRegister.id)?.registerBinID
                == seeded.board.id
        )
        #expect(throws: RegisterBinAccessError.inaccessibleRegisterBin(seeded.board.id)) {
            try overlay.deleteRegisters(ids: [seeded.boardRegister.id])
        }
        #expect(try seeded.store.register(id: seeded.boardRegister.id) != nil)
        #expect(
            overlay.otherRegisterBins(for: seeded.historyRegister).map(\.id)
                == [seeded.otherBoard.id]
        )

        // Reordering tabs exposes no content and remains allowed while locked.
        overlay.moveRegisterBinTab(id: seeded.otherBoard.id, to: seeded.board.id)
        #expect(
            overlay.registerBins.filter(\.isCustom).map(\.id) == [
                seeded.otherBoard.id, seeded.board.id,
            ]
        )

        // Unlocking for the session restores management and deferred deletion.
        provider.immediateOutcome = .unlocked
        overlay.selectRegisterBin(id: seeded.board.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isRegisterBinAccessible(seeded.board.id))
        try overlay.recolorRegisterBin(id: seeded.board.id, color: .green)
        #expect(try seeded.store.registerBin(id: seeded.board.id)?.color == .green)
        try overlay.moveRegister(id: seeded.historyRegister.id, to: seeded.board.id)
        #expect(
            try seeded.store.register(id: seeded.historyRegister.id)?.registerBinID
                == seeded.board.id
        )
        try overlay.deleteRegisterBin(id: seeded.board.id, at: base.addingTimeInterval(40))
        #expect(try seeded.store.registerBin(id: seeded.board.id) == nil)
        #expect(try !seeded.store.lockedRegisterBinIDs().contains(seeded.board.id))
        #expect(!overlay.lockedRegisterBinIDs.contains(seeded.board.id))
        #expect(overlay.activeRegisterBinID == historyID)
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
            summariesByRegisterBin: [
                historyID: [hSummary],
                seeded.board.id: [aSummary],
                otherID: [oSummary],
            ],
            loaded: loaded
        )
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider, loader: loader)
        await overlay.presentForTesting()

        #expect(await loader.summaryRequests.map(\.registerBinID) == [historyID])
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.accessibleRegisterBins.map(\.id) == [historyID, otherID])

        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest()
        #expect(await loader.summaryRequests.map(\.registerBinID) == [historyID])
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.loadedRegister(for: seeded.boardRegister.id) == nil)
        provider.respond(.cancelled)
        await overlay.waitForPendingUnlock()
        #expect(await loader.summaryRequests.map(\.registerBinID) == [historyID])
        #expect(overlay.registers.map(\.text) == ["History one"])

        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest(count: 2)
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(await loader.summaryRequests.map(\.registerBinID) == [historyID, seeded.board.id])
        #expect(overlay.activeRegisterBinID == seeded.board.id)
        #expect(overlay.registers.map(\.text) == ["Secret one"])
    }

    @Test func lockingActiveRegisterBinRelocksAndResetsPresentationToHistory() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let secondHistory = try saveText(
            "History newest",
            on: historyID,
            at: base.addingTimeInterval(10),
            in: seeded.store
        )
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: seeded.board.id)
        await overlay.loadVisibleRegistersForTesting()
        overlay.searchQuery = "Secret"
        await overlay.loadVisibleRegistersForTesting()
        overlay.toggleSearch()
        let searchToken = overlay.searchResetToken
        let scrollToken = overlay.scrollToStartToken

        #expect(overlay.activeRegisterBinID == seeded.board.id)
        #expect(overlay.lockRegisterBin(id: seeded.board.id))

        #expect(overlay.lockedRegisterBinIDs == [seeded.board.id])
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchResetToken > searchToken)
        #expect(overlay.scrollToStartToken > scrollToken)
        #expect(overlay.loadedRegister(for: seeded.boardRegister.id) == nil)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.map(\.text) == ["History newest", "History one"])
        #expect(overlay.selectedRegisterID == secondHistory.id)
        #expect(try seeded.store.lastViewedRegisterBinID() == historyID)
    }

    @Test func lockingActiveBinDiscardsItsCardsBeforeHistoryCompletesEvenWhenHistoryFails() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let privateRegister = seeded.boardRegister
        let gate = RegisterGenerationGate(holding: [3])
        let loader = FakeRegisterLoader(
            active: [RegisterSummary(id: seeded.historyRegister.id, registerBinID: historyID)],
            summariesByRegisterBin: [
                seeded.board.id: [RegisterSummary(id: privateRegister.id, registerBinID: seeded.board.id)]
            ],
            loaded: [
                privateRegister.id: RegisterCardPresentationBuilder.make(
                    register: privateRegister, missingReferences: []
                )
            ],
            summaryGate: gate,
            failingSummaries: [3]
        )
        let overlay = makeOverlay(store: seeded.store, loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        overlay.selectRegisterBin(id: seeded.board.id)
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<1)
        #expect(overlay.displayedRegister(for: privateRegister.id) != nil)
        #expect(overlay.dragPayload(forRegisterID: privateRegister.id) != nil)

        #expect(overlay.lockRegisterBin(id: seeded.board.id))
        await gate.waitUntilHeld(3)
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.visibleRegisterSummaries.isEmpty)
        #expect(overlay.displayedRegister(for: privateRegister.id) == nil)
        #expect(overlay.dragPayload(forRegisterID: privateRegister.id) == nil)
        #expect(await overlay.quickPasteLazily(slot: 1) == nil)

        await gate.release(3)
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.visibleRegisterSummaries.isEmpty)
        #expect(overlay.displayedRegister(for: privateRegister.id) == nil)
        #expect(overlay.dragPayload(forRegisterID: privateRegister.id) == nil)
    }

    @Test func activeRegisterBinLockedExternallyReloadsToHistoryWithResetPresentation() async throws {
        let seeded = try seedLockedBoard(lockBeforePresent: false)
        let overlay = makeOverlay(store: seeded.store)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: seeded.board.id)
        await overlay.loadVisibleRegistersForTesting()
        overlay.searchQuery = "Secret"
        await overlay.loadVisibleRegistersForTesting()
        let searchToken = overlay.searchResetToken
        let scrollToken = overlay.scrollToStartToken

        try seeded.store.addLockedRegisterBinID(seeded.board.id)
        overlay.loadRegisterBins()

        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchResetToken > searchToken)
        #expect(overlay.scrollToStartToken > scrollToken)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.map(\.text) == ["History one"])
    }

    @Test func lockedLastViewedFallsBackToHistoryWithoutOverwritingUntilUserChooses()
        async throws
    {
        let seeded = try seedLockedBoard()
        try seeded.store.setLastViewedRegisterBinID(seeded.board.id)
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()

        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
        #expect(provider.requestedReasons.isEmpty)

        // Cycling skips inaccessible RegisterBins and never prompts for them.
        overlay.showNextRegisterBin()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == seeded.otherBoard.id)
        #expect(provider.requestedReasons.isEmpty)
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.otherBoard.id)
        overlay.showNextRegisterBin()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == historyID)

        // Manual launch also preserves a locked last-viewed selection.
        try seeded.store.setLastViewedRegisterBinID(seeded.board.id)
        let manualLaunch = makeOverlay(store: seeded.store, provider: provider)
        await manualLaunch.presentForTesting(preferClipboardHistory: true)
        #expect(manualLaunch.activeRegisterBinID == historyID)
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
    }

    @Test func markDismissedClearsSessionUnlocksAndRelocksAllLockedRegisterBins() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakeRegisterBinUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: seeded.board.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == seeded.board.id)
        #expect(overlay.sessionUnlockedRegisterBinIDs == [seeded.board.id])
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)

        overlay.markDismissed()
        #expect(!overlay.isPresented)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(overlay.lockedRegisterBinIDs == [seeded.board.id])

        await overlay.presentForTesting()
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
    }

    @Test func dismissalCancelsUnlockAndIgnoresLateSuccess() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakeRegisterBinUnlockProvider()
        provider.ignoresCancellation = true
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.markDismissed()
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()

        #expect(!overlay.isPresented)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(try seeded.store.lastViewedRegisterBinID() == nil)

        await overlay.presentForTesting()
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["History one"])
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
    }

    @Test func selectingAnotherRegisterBinCancelsPendingUnlock() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.selectRegisterBin(id: seeded.otherBoard.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()

        #expect(overlay.activeRegisterBinID == seeded.otherBoard.id)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(provider.requestedReasons.count == 1)
    }

    @Test func lateUnlockSuccessAfterAnotherRegisterBinSelectedIsIgnored() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakeRegisterBinUnlockProvider()
        provider.ignoresCancellation = true
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.selectRegisterBin(id: seeded.otherBoard.id)
        await overlay.loadVisibleRegistersForTesting()
        provider.respond(.unlocked)
        await overlay.waitForPendingUnlock()

        #expect(overlay.activeRegisterBinID == seeded.otherBoard.id)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(try seeded.store.lastViewedRegisterBinID() == seeded.otherBoard.id)
    }

    @Test func cancellationAwareProviderCompletesWhenOverlayDismisses() async throws {
        let seeded = try seedLockedBoard()
        let provider = FakeRegisterBinUnlockProvider()
        let overlay = makeOverlay(store: seeded.store, provider: provider)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: seeded.board.id)
        await provider.waitForRequest()

        overlay.markDismissed()
        await overlay.waitForPendingUnlock()

        #expect(!overlay.isPresented)
        #expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
        #expect(!overlay.isRegisterBinAccessible(seeded.board.id))
        #expect(overlay.activeRegisterBinID == historyID)
    }
}
