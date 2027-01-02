import Foundation
import Testing

@testable import Put

extension OverlayRegisterBinTests {
	@Test func fitOverflowTransitionsPreserveActiveEditingAndRegisterSelection()
		async throws
	{
		let store = try makeStore()
		let active = try store.createRegisterBin(
			name: "Alpha",
			color: .blue,
			at: base.addingTimeInterval(1)
		)
		let editing = try store.createRegisterBin(
			name: "Beta",
			color: .green,
			at: base.addingTimeInterval(2)
		)
		let selected = try saveText(
			"Alpha one",
			on: active.id,
			at: base.addingTimeInterval(3),
			in: store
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
			]
		)
	}

	@Test func moveAndDeleteFromOverlayAdjustSelectionToValidNeighbor()
		async throws
	{
		let store = try makeStore()
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .purple,
			at: base
		)
		let newest = try saveText(
			"Newest",
			on: historyID,
			at: base.addingTimeInterval(2),
			in: store
		)
		let middle = try saveText(
			"Middle",
			on: historyID,
			at: base.addingTimeInterval(1),
			in: store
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
		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.text) == [
				"Middle"
			]
		)

		try overlay.deleteSelectedRegister()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.selectedRegisterID == newest.id)
		try overlay.deleteSelectedRegister()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.registers.isEmpty)
		#expect(overlay.selectedRegisterID == nil)

		let middleSnapshot = try #require(try store.register(id: middle.id))
		#expect(
			overlay.otherRegisterBins(for: middleSnapshot).map(\.id) == [
				historyID
			]
		)
	}
}
