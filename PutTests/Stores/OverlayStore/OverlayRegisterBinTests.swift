import Foundation
import Testing

@testable import Put

struct OverlayRegisterBinTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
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

    private func seedThreeBoards() throws -> (
        store: SwiftDataPutStore,
        boardA: RegisterBinSnapshot,
        boardB: RegisterBinSnapshot
    ) {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(
            name: "A", color: .red, at: base.addingTimeInterval(1)
        )
        let boardB = try store.createRegisterBin(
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

    @Test func cyclingWrapsAndClosedShortcutOpensOverlayOnTargetRegisterBin() async throws {
        let (store, boardA, boardB) = try seedThreeBoards()
        let overlay = makeOverlay(store: store)

        await overlay.presentForTesting()
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["H1"])
        #expect(overlay.selectedRegister?.text == "H1")

        overlay.showNextRegisterBin()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == boardA.id)
        #expect(overlay.registers.map(\.text) == ["A1"])
        #expect(overlay.selectedRegister?.text == "A1")

        overlay.showNextRegisterBin()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == boardB.id)
        overlay.showNextRegisterBin()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == historyID)
        overlay.showPreviousRegisterBin()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == boardB.id)

        overlay.markDismissed()
        #expect(!overlay.isPresented)
        overlay.showNextRegisterBin()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isPresented)
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(overlay.registers.map(\.text) == ["H1"])
        #expect(overlay.selectedRegister?.text == "H1")
        #expect(try store.lastViewedRegisterBinID() == historyID)
    }

    @Test func lastViewedRegisterBinPersistsDeviceLocallyAndDefaultsToHistory() async throws {
        let (store, boardA, _) = try seedThreeBoards()
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(overlay.activeRegisterBinID == historyID)
        overlay.selectRegisterBin(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(try store.lastViewedRegisterBinID() == boardA.id)

        overlay.markDismissed()
        let reopened = makeOverlay(store: store)
        await reopened.presentForTesting()
        #expect(reopened.activeRegisterBinID == boardA.id)
        #expect(reopened.registers.map(\.text) == ["A1"])
        #expect(reopened.selectedRegister?.text == "A1")

        let freshStore = try makeStore()
        _ = try freshStore.createRegisterBin(name: "X", color: .gray, at: base)
        let freshOverlay = makeOverlay(store: freshStore)
        await freshOverlay.presentForTesting()
        #expect(freshOverlay.activeRegisterBinID == historyID)
        #expect(freshOverlay.emptyState == .clipboardHistory)

        let manualLaunch = makeOverlay(store: store)
        await manualLaunch.presentForTesting(preferClipboardHistory: true)
        #expect(manualLaunch.activeRegisterBinID == historyID)
        #expect(try store.lastViewedRegisterBinID() == historyID)
    }

    @Test func switchingBoardsResetsSelectionScrollSearchAndEmptyStates() async throws {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(
            name: "A", color: .green, at: base.addingTimeInterval(1)
        )
        let emptyBoard = try store.createRegisterBin(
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

        overlay.selectRegisterBin(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == boardA.id)
        #expect(overlay.registers.map(\.text) == ["A1"])
        #expect(overlay.selectedRegister?.text == "A1")
        #expect(overlay.searchResetToken > searchToken)
        #expect(overlay.scrollToStartToken > scrollToken)

        overlay.selectRegisterBin(id: emptyBoard.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.emptyState == .customRegisterBin)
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
        let existing = try store.createRegisterBin(
            name: "Existing", color: .orange, at: base
        )
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()

        let newBoard = try #require(overlay.addRegisterBin(at: base.addingTimeInterval(1)))
        await overlay.loadVisibleRegistersForTesting()
        #expect(newBoard.name == "New Bin")
        #expect(newBoard.color == .gray)
        #expect(newBoard.colorName == RegisterBinPalette.gray.rawValue)
        #expect(overlay.registerBins.last?.id == newBoard.id)
        #expect(overlay.activeRegisterBinID == newBoard.id)
        #expect(overlay.editingRegisterBinID == newBoard.id)
        #expect(try store.lastViewedRegisterBinID() == newBoard.id)

        overlay.commitRename(
            of: newBoard.id,
            to: "   \n",
            at: base.addingTimeInterval(2)
        )
        #expect(overlay.editingRegisterBinID == nil)
        #expect(overlay.activeRegisterBin.name == "New Bin")

        overlay.beginRenamingRegisterBin(id: newBoard.id)
        #expect(overlay.editingRegisterBinID == newBoard.id)
        overlay.commitRename(
            of: newBoard.id,
            to: "  Keep  ",
            at: base.addingTimeInterval(3)
        )
        #expect(overlay.activeRegisterBin.name == "Keep")

        try overlay.recolorRegisterBin(
            id: newBoard.id,
            color: .blue,
            at: base.addingTimeInterval(4)
        )
        #expect(overlay.activeRegisterBin.color == .blue)

        overlay.moveRegisterBinTab(
            id: newBoard.id,
            to: existing.id,
            at: base.addingTimeInterval(5)
        )
        #expect(
            overlay.registerBins.filter(\.isCustom).map(\.id) == [newBoard.id, existing.id]
        )

        try overlay.deleteRegisterBin(id: newBoard.id, at: base.addingTimeInterval(6))
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == historyID)
        #expect(!overlay.registerBins.contains { $0.id == newBoard.id })
        #expect(try store.lastViewedRegisterBinID() == historyID)
        #expect(try store.registerBin(id: newBoard.id) == nil)
    }

    @Test func renamingDefaultClipboardHistoryBinPersistsAndUpdatesPresentation()
        async throws
    {
        let store = try makeStore()
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(overlay.activeRegisterBin.name == "Clipboard History")

        overlay.beginRenamingRegisterBin(id: historyID)
        #expect(overlay.editingRegisterBinID == historyID)
        overlay.commitRename(
            of: historyID,
            to: "  Saved Things  ",
            at: base.addingTimeInterval(1)
        )
        #expect(overlay.editingRegisterBinID == nil)
        #expect(overlay.activeRegisterBin.name == "Saved Things")
        #expect(overlay.activeRegisterBin.isClipboardHistory)
        #expect(try store.registerBin(id: historyID)?.name == "Saved Things")

        overlay.beginRenamingRegisterBin(id: historyID)
        overlay.commitRename(
            of: historyID,
            to: "   ",
            at: base.addingTimeInterval(2)
        )
        #expect(overlay.activeRegisterBin.name == "Saved Things")

        let reopened = makeOverlay(store: store)
        await reopened.presentForTesting()
        #expect(reopened.activeRegisterBin.name == "Saved Things")
        #expect(reopened.tabMenuConfiguration(for: reopened.activeRegisterBin)
            == RegisterBinTabMenuConfiguration(offersRename: true))
    }

    @Test func fitOverflowTransitionsPreserveActiveEditingAndRegisterSelection()
        async throws
    {
        let store = try makeStore()
        let active = try store.createRegisterBin(
            name: "Alpha", color: .blue, at: base.addingTimeInterval(1)
        )
        let editing = try store.createRegisterBin(
            name: "Beta", color: .green, at: base.addingTimeInterval(2)
        )
        let selected = try saveText(
            "Alpha one", on: active.id, at: base.addingTimeInterval(3), in: store
        )
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: active.id)
        await overlay.loadVisibleRegistersForTesting()
        overlay.beginRenamingRegisterBin(id: editing.id)
        #expect(overlay.activeRegisterBinID == active.id)
        #expect(overlay.editingRegisterBinID == editing.id)
        #expect(overlay.selectedRegisterID == selected.id)

        let leadingWidth: CGFloat = 28
        let tabsWidth =
            overlay.registerBins.reduce(CGFloat(0)) { total, board in
                let width = RegisterBinTabLayout.tabWidth(
                    name: board.name,
                    isEditing: board.id == overlay.editingRegisterBinID
                )
                return total + width
            } + CGFloat(max(0, overlay.registerBins.count - 1))
            * RegisterBinTabLayout.tabSpacing
        let availableWidth =
            leadingWidth + RegisterBinTabLayout.outerSpacing * 2
            + RegisterBinTabLayout.plusWidth + tabsWidth + 24
        #expect(
            RegisterBinTabLayout.fits(
                registerBins: overlay.registerBins,
                editingRegisterBinID: overlay.editingRegisterBinID,
                leadingWidth: 28,
                availableWidth: availableWidth
            )
        )

        var extras: [RegisterBinSnapshot] = []
        for index in 0..<20 {
            extras.append(
                try store.createRegisterBin(
                    name: "A very long custom Bin name \(index)",
                    color: .gray,
                    at: base.addingTimeInterval(Double(10 + index))
                )
            )
        }
        overlay.loadRegisterBins()
        #expect(
            !RegisterBinTabLayout.fits(
                registerBins: overlay.registerBins,
                editingRegisterBinID: overlay.editingRegisterBinID,
                leadingWidth: 28,
                availableWidth: availableWidth
            )
        )
        #expect(overlay.activeRegisterBinID == active.id)
        #expect(overlay.editingRegisterBinID == editing.id)
        #expect(overlay.selectedRegisterID == selected.id)

        for (index, extra) in extras.enumerated() {
            try store.deleteCustomRegisterBin(
                id: extra.id,
                at: base.addingTimeInterval(Double(100 + index))
            )
        }
        overlay.loadRegisterBins()
        #expect(
            RegisterBinTabLayout.fits(
                registerBins: overlay.registerBins,
                editingRegisterBinID: overlay.editingRegisterBinID,
                leadingWidth: 28,
                availableWidth: availableWidth
            )
        )
        #expect(overlay.activeRegisterBinID == active.id)
        #expect(overlay.editingRegisterBinID == editing.id)
        #expect(overlay.selectedRegisterID == selected.id)
        #expect(
            overlay.registerBins.map(\.id) == [
                historyID, active.id, editing.id,
            ])
    }

    @Test func moveAndDeleteFromOverlayAdjustSelectionToValidNeighbor() async throws {
        let store = try makeStore()
        let custom = try store.createRegisterBin(name: "Custom", color: .purple, at: base)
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
        #expect(try store.registers(onRegisterBin: custom.id).map(\.text) == ["Middle"])

        try overlay.deleteSelectedRegister()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.selectedRegisterID == newest.id)
        try overlay.deleteSelectedRegister()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.registers.isEmpty)
        #expect(overlay.selectedRegisterID == nil)

        let middleSnapshot = try #require(try store.register(id: middle.id))
        #expect(overlay.otherRegisterBins(for: middleSnapshot).map(\.id) == [historyID])
    }

    @Test func customBoardCommitAndRelinkWorkForActiveRegisterBin() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .reference)
        let registerID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [file])
            ))?.registerID
        )
        let custom = try harness.store.createRegisterBin(
            name: "Files",
            color: .green,
            at: base
        )
        _ = try harness.store.moveRegister(
            id: registerID,
            toRegisterBin: custom.id,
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
        #expect(overlay.activeRegisterBinID == historyID)
        overlay.selectRegisterBin(id: custom.id)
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
