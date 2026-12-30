import Foundation
import Testing

@testable import Put

struct OverlayPutboardTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        return store
    }

    private func makeOverlay(store: SwiftDataPutStore) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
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

    private func seedThreeBoards() throws -> (
        store: SwiftDataPutStore,
        boardA: PutboardSnapshot,
        boardB: PutboardSnapshot
    ) {
        let store = try makeStore()
        let boardA = try store.createPutboard(
            name: "A", color: .red, at: base.addingTimeInterval(1)
        )
        let boardB = try store.createPutboard(
            name: "B", color: .blue, at: base.addingTimeInterval(2)
        )
        _ = try saveText("H1", on: historyID, at: base, in: store)
        _ = try saveText(
            "A1", on: boardA.id, at: base.addingTimeInterval(10), in: store
        )
        _ = try saveText(
            "B1", on: boardB.id, at: base.addingTimeInterval(20), in: store
        )
        return (store, boardA, boardB)
    }

    @Test func cyclingWrapsAndClosedShortcutOpensOverlayOnTargetPutboard() async throws {
        let (store, boardA, boardB) = try seedThreeBoards()
        let overlay = makeOverlay(store: store)

        await overlay.presentForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["H1"])
        #expect(overlay.selectedRegister?.text == "H1")

        overlay.showNextPutboard()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == boardA.id)
        #expect(overlay.registers.map(\.text) == ["A1"])
        #expect(overlay.selectedRegister?.text == "A1")

        overlay.showNextPutboard()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == boardB.id)
        overlay.showNextPutboard()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == historyID)
        overlay.showPreviousPutboard()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == boardB.id)

        overlay.markDismissed()
        #expect(!overlay.isPresented)
        overlay.showNextPutboard()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isPresented)
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.registers.map(\.text) == ["H1"])
        #expect(overlay.selectedRegister?.text == "H1")
        #expect(try store.lastViewedPutboardID() == historyID)
    }

    @Test func lastViewedPutboardPersistsDeviceLocallyAndDefaultsToHistory() async throws {
        let (store, boardA, _) = try seedThreeBoards()
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(overlay.activePutboardID == historyID)
        overlay.selectPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(try store.lastViewedPutboardID() == boardA.id)

        overlay.markDismissed()
        let reopened = makeOverlay(store: store)
        await reopened.presentForTesting()
        #expect(reopened.activePutboardID == boardA.id)
        #expect(reopened.registers.map(\.text) == ["A1"])
        #expect(reopened.selectedRegister?.text == "A1")

        let freshStore = try makeStore()
        _ = try freshStore.createPutboard(name: "X", color: .gray, at: base)
        let freshOverlay = makeOverlay(store: freshStore)
        await freshOverlay.presentForTesting()
        #expect(freshOverlay.activePutboardID == historyID)
        #expect(freshOverlay.emptyState == .clipboardHistory)

        let manualLaunch = makeOverlay(store: store)
        await manualLaunch.presentForTesting(preferClipboardHistory: true)
        #expect(manualLaunch.activePutboardID == historyID)
        #expect(try store.lastViewedPutboardID() == historyID)
    }

    @Test func switchingBoardsResetsSelectionScrollSearchAndEmptyStates() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(
            name: "A", color: .green, at: base.addingTimeInterval(1)
        )
        let emptyBoard = try store.createPutboard(
            name: "Empty", color: .gray, at: base.addingTimeInterval(2)
        )
        _ = try saveText("H Old", on: historyID, at: base, in: store)
        _ = try saveText(
            "H New", on: historyID, at: base.addingTimeInterval(1), in: store
        )
        _ = try saveText(
            "A1", on: boardA.id, at: base.addingTimeInterval(5), in: store
        )
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegister?.text == "H Old")
        #expect(overlay.emptyState == nil)
        let searchToken = overlay.searchResetToken
        let scrollToken = overlay.scrollToStartToken

        overlay.selectPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == boardA.id)
        #expect(overlay.registers.map(\.text) == ["A1"])
        #expect(overlay.selectedRegister?.text == "A1")
        #expect(overlay.searchResetToken > searchToken)
        #expect(overlay.scrollToStartToken > scrollToken)

        overlay.selectPutboard(id: emptyBoard.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.emptyState == .customPutboard)
        #expect(overlay.emptyState?.symbolName == "square.stack.fill")
        #expect(overlay.emptyState?.message == "Move Registers here to keep them.")

        let emptyHistory = makeOverlay(store: try makeStore())
        await emptyHistory.presentForTesting()
        #expect(emptyHistory.emptyState == .clipboardHistory)
        #expect(emptyHistory.emptyState?.symbolName == "document.on.clipboard.fill")
        #expect(
            emptyHistory.emptyState?.message == "Copy something and it will appear here."
        )
    }

    @Test func addBoardDefaultsInlineEditingAndDeletingActiveSwitchesToHistory() async throws {
        let store = try makeStore()
        let existing = try store.createPutboard(
            name: "Existing", color: .orange, at: base
        )
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        let newBoard = try #require(overlay.addPutboard(at: base.addingTimeInterval(1)))
        await overlay.loadVisibleRegistersForTesting()
        #expect(newBoard.name == "New Putboard")
        #expect(newBoard.color == .gray)
        #expect(newBoard.colorName == PutboardPalette.gray.rawValue)
        #expect(overlay.putboards.last?.id == newBoard.id)
        #expect(overlay.activePutboardID == newBoard.id)
        #expect(overlay.editingPutboardID == newBoard.id)
        #expect(try store.lastViewedPutboardID() == newBoard.id)

        overlay.commitRename(
            of: newBoard.id,
            to: "   \n",
            at: base.addingTimeInterval(2)
        )
        #expect(overlay.editingPutboardID == nil)
        #expect(overlay.activePutboard.name == "New Putboard")

        overlay.beginRenamingPutboard(id: newBoard.id)
        #expect(overlay.editingPutboardID == newBoard.id)
        overlay.commitRename(
            of: newBoard.id,
            to: "  Keep  ",
            at: base.addingTimeInterval(3)
        )
        #expect(overlay.activePutboard.name == "Keep")

        try overlay.recolorPutboard(
            id: newBoard.id,
            color: .blue,
            at: base.addingTimeInterval(4)
        )
        #expect(overlay.activePutboard.color == .blue)

        overlay.movePutboardTab(
            id: newBoard.id,
            to: existing.id,
            at: base.addingTimeInterval(5)
        )
        #expect(
            overlay.putboards.filter(\.isCustom).map(\.id) == [newBoard.id, existing.id]
        )

        try overlay.deletePutboard(id: newBoard.id, at: base.addingTimeInterval(6))
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(!overlay.putboards.contains { $0.id == newBoard.id })
        #expect(try store.lastViewedPutboardID() == historyID)
        #expect(try store.putboard(id: newBoard.id) == nil)
    }

    @Test func fitOverflowTransitionsPreserveActiveEditingAndRegisterSelection()
        async throws
    {
        let store = try makeStore()
        let active = try store.createPutboard(
            name: "Alpha", color: .blue, at: base.addingTimeInterval(1)
        )
        let editing = try store.createPutboard(
            name: "Beta", color: .green, at: base.addingTimeInterval(2)
        )
        let selected = try saveText(
            "Alpha one", on: active.id, at: base.addingTimeInterval(3), in: store
        )
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.selectPutboard(id: active.id)
        await overlay.loadVisibleRegistersForTesting()
        overlay.beginRenamingPutboard(id: editing.id)
        #expect(overlay.activePutboardID == active.id)
        #expect(overlay.editingPutboardID == editing.id)
        #expect(overlay.selectedRegisterID == selected.id)

        let leadingWidth: CGFloat = 28
        let tabsWidth =
            overlay.putboards.reduce(CGFloat(0)) { total, board in
                let width = PutboardTabLayout.tabWidth(
                    name: board.name,
                    isEditing: board.id == overlay.editingPutboardID
                )
                return total + width
            } + CGFloat(max(0, overlay.putboards.count - 1))
            * PutboardTabLayout.tabSpacing
        let availableWidth =
            leadingWidth + PutboardTabLayout.outerSpacing * 2
            + PutboardTabLayout.plusWidth + tabsWidth + 24
        #expect(
            PutboardTabLayout.fits(
                putboards: overlay.putboards,
                editingPutboardID: overlay.editingPutboardID,
                leadingWidth: 28,
                availableWidth: availableWidth
            )
        )

        var extras: [PutboardSnapshot] = []
        for index in 0..<20 {
            extras.append(
                try store.createPutboard(
                    name: "A very long custom Putboard name \(index)",
                    color: .gray,
                    at: base.addingTimeInterval(Double(10 + index))
                )
            )
        }
        overlay.loadPutboards()
        #expect(
            !PutboardTabLayout.fits(
                putboards: overlay.putboards,
                editingPutboardID: overlay.editingPutboardID,
                leadingWidth: 28,
                availableWidth: availableWidth
            )
        )
        #expect(overlay.activePutboardID == active.id)
        #expect(overlay.editingPutboardID == editing.id)
        #expect(overlay.selectedRegisterID == selected.id)

        for (index, extra) in extras.enumerated() {
            try store.deleteCustomPutboard(
                id: extra.id,
                at: base.addingTimeInterval(Double(100 + index))
            )
        }
        overlay.loadPutboards()
        #expect(
            PutboardTabLayout.fits(
                putboards: overlay.putboards,
                editingPutboardID: overlay.editingPutboardID,
                leadingWidth: 28,
                availableWidth: availableWidth
            )
        )
        #expect(overlay.activePutboardID == active.id)
        #expect(overlay.editingPutboardID == editing.id)
        #expect(overlay.selectedRegisterID == selected.id)
        #expect(
            overlay.putboards.map(\.id) == [
                historyID, active.id, editing.id,
            ])
    }

    @Test func moveAndDeleteFromOverlayAdjustSelectionToValidNeighbor() async throws {
        let store = try makeStore()
        let custom = try store.createPutboard(name: "Custom", color: .purple, at: base)
        let newest = try saveText(
            "Newest", on: historyID, at: base.addingTimeInterval(2), in: store
        )
        let middle = try saveText(
            "Middle", on: historyID, at: base.addingTimeInterval(1), in: store
        )
        _ = try saveText("Oldest", on: historyID, at: base, in: store)
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == middle.id)

        try overlay.moveRegister(
            id: middle.id,
            to: custom.id,
            at: base.addingTimeInterval(10)
        )
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.map(\.text) == ["Newest", "Oldest"])
        #expect(overlay.selectedRegister?.text == "Oldest")
        #expect(try store.registers(onPutboard: custom.id).map(\.text) == ["Middle"])

        try overlay.deleteSelectedRegister()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.selectedRegisterID == newest.id)
        try overlay.deleteSelectedRegister()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.isEmpty)
        #expect(overlay.selectedRegisterID == nil)

        let middleSnapshot = try #require(try store.register(id: middle.id))
        #expect(overlay.otherPutboards(for: middleSnapshot).map(\.id) == [historyID])
    }

    @Test func customBoardCommitAndRelinkWorkForActivePutboard() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .reference)
        let registerID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [file])
            ))?.registerID
        )
        let custom = try harness.store.createPutboard(
            name: "Files",
            color: .green,
            at: base
        )
        _ = try harness.store.moveRegister(
            id: registerID,
            toPutboard: custom.id,
            at: base.addingTimeInterval(10)
        )
        try FileManager.default.removeItem(at: file)

        var committed: [UUID] = []
        let overlay = OverlayStore(
            store: harness.store,
            fileReferences: harness.fileReferences,
            loader: SwiftDataRegisterLoader(
                container: (harness.store as! SwiftDataPutStore).container,
                fileReferences: harness.fileReferences
            )
        )
        overlay.onCommit = { committed.append($0.id) }
        await overlay.presentForTesting()
        #expect(overlay.activePutboardID == historyID)
        overlay.selectPutboard(id: custom.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.map(\.id) == [registerID])
        #expect(overlay.selectedRegisterID == registerID)
        #expect(overlay.missingReferences(for: registerID).count == 1)
        overlay.commitSelected()
        await overlay.waitForPendingRegisterAction()
        #expect(committed.isEmpty)

        let replacement = try FileTestFixtures.writeFile("relinked.txt", in: root)
        try await overlay.relinkMissingReference(
            registerID: registerID,
            referenceIndex: 0,
            to: replacement
        )
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.missingReferences(for: registerID).isEmpty)
        overlay.commitSelected()
        await overlay.waitForPendingRegisterAction()
        #expect(committed == [registerID])
    }
}
