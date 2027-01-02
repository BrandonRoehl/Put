import Foundation
import Testing

@testable import Put

extension OverlayRegisterBinTests {
	@Test func switchingBoardsResetsSelectionScrollSearchAndEmptyStates()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .green,
			at: base.addingTimeInterval(1)
		)
		let emptyBoard = try store.createRegisterBin(
			name: "Empty",
			color: .gray,
			at: base.addingTimeInterval(2)
		)
		_ = try saveText("H Old", on: historyID, at: base, in: store)
		_ = try saveText(
			"H New",
			on: historyID,
			at: base.addingTimeInterval(1),
			in: store
		)
		_ = try saveText(
			"A1",
			on: boardA.id,
			at: base.addingTimeInterval(5),
			in: store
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
		#expect(
			overlay.emptyState?.message == "Move Registers here to keep them."
		)

		let emptyHistory = makeOverlay(store: try makeStore())
		await emptyHistory.presentForTesting()
		#expect(emptyHistory.emptyState == .clipboardHistory)
		#expect(
			emptyHistory.emptyState?.symbolName == "document.on.clipboard.fill"
		)
		#expect(
			emptyHistory.emptyState?.message
				== "Copy something and it will appear here."
		)
	}

	@Test func addBoardDefaultsInlineEditingAndDeletingActiveSwitchesToHistory()
		async throws
	{
		let store = try makeStore()
		let existing = try store.createRegisterBin(
			name: "Existing",
			color: .orange,
			at: base
		)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		let newBoard = try #require(
			overlay.addRegisterBin(at: base.addingTimeInterval(1))
		)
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
			overlay.registerBins.filter(\.isCustom).map(\.id) == [
				newBoard.id, existing.id,
			]
		)

		try overlay.deleteRegisterBin(
			id: newBoard.id,
			at: base.addingTimeInterval(6)
		)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(!overlay.registerBins.contains { $0.id == newBoard.id })
		#expect(try store.lastViewedRegisterBinID() == historyID)
		#expect(try store.registerBin(id: newBoard.id) == nil)
	}

	@Test
	func renamingDefaultClipboardHistoryBinPersistsAndUpdatesPresentation()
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
		#expect(
			reopened.tabMenuConfiguration(for: reopened.activeRegisterBin)
				== RegisterBinTabMenuConfiguration(offersRename: true)
		)
	}
}
