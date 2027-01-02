import Foundation
import Testing

@testable import Put

extension OverlaySearchTests {
	@Test func searchIsScopedToActiveRegisterBinOrdersAndSelectsFirstVisible()
		async throws
	{
		let store = try makeStore()
		let board = try store.createRegisterBin(
			name: "Other",
			color: .blue,
			at: base
		)
		let newest = try save(
			textRegister("Alpha One", time: 10),
			in: store
		)
		let beta = try save(textRegister("Beta", time: 9), in: store)
		let oldest = try save(textRegister("Alphabet", time: 8), in: store)
		_ = try save(
			textRegister("Alpha Hidden", time: 7, boardID: board.id),
			in: store
		)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		#expect(
			overlay.visibleRegisters.map(\.text) == [
				"Alpha One", "Beta", "Alphabet",
			]
		)
		overlay.selectNext()
		#expect(overlay.selectedRegisterID == beta.id)

		let initialScrollToken = overlay.scrollToStartToken
		await overlay.updateSearchForTesting("ALPHA")
		#expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
		#expect(overlay.selectedRegisterID == newest.id)
		#expect(overlay.selectedRegister?.text == "Alpha One")
		#expect(overlay.scrollToStartToken > initialScrollToken)

		let alphaScrollToken = overlay.scrollToStartToken
		await overlay.updateSearchForTesting("beta")
		#expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
		#expect(overlay.selectedRegister?.text == "Beta")
		#expect(overlay.scrollToStartToken > alphaScrollToken)

		let betaScrollToken = overlay.scrollToStartToken
		await overlay.updateSearchForTesting("missing")
		#expect(overlay.visibleRegisters.isEmpty)
		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.emptyState == .noSearchResults)
		#expect(overlay.emptyState?.symbolName == "magnifyingglass")
		#expect(overlay.emptyState?.message == "No matching Registers.")
		#expect(overlay.scrollToStartToken > betaScrollToken)

		let missingScrollToken = overlay.scrollToStartToken
		await overlay.updateSearchForTesting("")
		#expect(
			overlay.visibleRegisters.map(\.text) == [
				"Alpha One", "Beta", "Alphabet",
			]
		)
		#expect(overlay.selectedRegister?.text == "Alpha One")
		#expect(overlay.scrollToStartToken > missingScrollToken)
		#expect(
			try store.registers(onRegisterBin: historyID).map(\.id)
				== [newest.id, beta.id, oldest.id]
		)
		overlay.selectNext()
		#expect(overlay.selectedRegister?.text == "Beta")
		overlay.selectNext()
		#expect(overlay.selectedRegister?.text == "Alphabet")
		overlay.selectPrevious()
		#expect(overlay.selectedRegister?.text == "Beta")

		await overlay.updateSearchForTesting("alpha")
		#expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
		#expect(overlay.selectedRegisterID == newest.id)
		let resetSearchToken = overlay.searchResetToken
		let resetScrollToken = overlay.scrollToStartToken
		await overlay.selectRegisterBinForTesting(id: board.id)
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.visibleRegisters.map(\.text) == ["Alpha Hidden"])
		#expect(overlay.selectedRegister?.text == "Alpha Hidden")
		#expect(overlay.searchResetToken > resetSearchToken)
		#expect(overlay.scrollToStartToken > resetScrollToken)
	}

	@Test func searchToggleClearEscapeAndDismissResetState() async throws {
		let store = try makeStore()
		_ = try save(textRegister("Alpha Two", time: 2), in: store)
		let beta = try save(textRegister("Beta", time: 1), in: store)
		let emptyBoard = try store.createRegisterBin(
			name: "Empty",
			color: .gray,
			at: base
		)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		#expect(overlay.emptyState == nil)
		overlay.selectNext()
		#expect(overlay.selectedRegisterID == beta.id)
		let unsearchedScrollToken = overlay.scrollToStartToken

		overlay.toggleSearch()
		#expect(overlay.isSearchExpanded)
		await overlay.updateSearchForTesting("beta")
		#expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
		#expect(overlay.selectedRegisterID == beta.id)
		overlay.toggleSearch()
		await overlay.collapseSearchForTesting()
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.visibleRegisters.count == 2)
		#expect(overlay.selectedRegister?.text == "Beta")
		#expect(overlay.scrollToStartToken > unsearchedScrollToken)

		overlay.toggleSearch()
		await overlay.updateSearchForTesting("alpha")
		overlay.markDismissed()
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.emptyState == nil)

		await overlay.presentForTesting()
		await overlay.selectRegisterBinForTesting(id: emptyBoard.id)
		#expect(overlay.emptyState == .customRegisterBin)
		overlay.toggleSearch()
		await overlay.updateSearchForTesting("nothing")
		#expect(overlay.emptyState == .noSearchResults)
		await overlay.updateSearchForTesting("")
		#expect(overlay.emptyState == .customRegisterBin)

		let controller = makeController(store: overlay)
		await overlay.selectRegisterBinForTesting(id: historyID)
		overlay.selectNext()
		#expect(overlay.selectedRegister?.text == "Beta")
		overlay.toggleSearch()
		await overlay.updateSearchForTesting("alpha")
		controller.handleEscape()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(
			0..<overlay.visibleRegisterSummaries.count
		)
		#expect(overlay.searchQuery.isEmpty)
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.isPresented)
		#expect(overlay.selectedRegister?.text == "Beta")
		controller.handleEscape()
		#expect(!overlay.isPresented)
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.selectedRegisterID == nil)
	}
}
