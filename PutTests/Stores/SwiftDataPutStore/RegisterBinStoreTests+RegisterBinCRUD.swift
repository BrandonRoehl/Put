import Carbon
import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test func registerBinCRUDPaletteNamesOrderAndClipboardHistoryImmutability()
		throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory

		let work = try store.createRegisterBin(
			name: "  Work  ",
			color: .blue,
			at: base
		)
		#expect(work.name == "Work")
		#expect(work.colorName == RegisterBinPalette.blue.rawValue)
		#expect(work.orderIndex == 1)
		#expect(!work.isClipboardHistory)

		let blankNamed = try store.createRegisterBin(
			name: "   \n",
			color: .gray,
			at: base.addingTimeInterval(1)
		)
		#expect(blankNamed.name == "New Bin")
		#expect(blankNamed.colorName == RegisterBinPalette.gray.rawValue)
		#expect(blankNamed.orderIndex == 2)

		let duplicate = try store.createRegisterBin(
			name: "Work",
			color: .red,
			at: base.addingTimeInterval(2)
		)
		#expect(duplicate.id != work.id)
		#expect(duplicate.name == "Work")
		#expect(duplicate.orderIndex == 3)
		#expect(
			try store.registerBins().map(\.id) == [
				historyID, work.id, blankNamed.id, duplicate.id,
			]
		)

		let renamed = try #require(
			try store.renameRegisterBin(id: work.id, to: "  Home  ", at: base)
		)
		#expect(renamed.name == "Home")
		let blankRename = try #require(
			try store.renameRegisterBin(id: work.id, to: "  \n ", at: base)
		)
		#expect(blankRename.name == "Home")

		let recolored = try #require(
			try store.recolorRegisterBin(id: work.id, color: .green, at: base)
		)
		#expect(recolored.colorName == RegisterBinPalette.green.rawValue)

		let historyRename = try #require(
			try store.renameRegisterBin(
				id: historyID,
				to: "  Saved Things  ",
				at: base
			)
		)
		#expect(historyRename.name == "Saved Things")
		#expect(historyRename.isClipboardHistory)
		let blankHistoryRename = try #require(
			try store.renameRegisterBin(id: historyID, to: "   ", at: base)
		)
		#expect(blankHistoryRename.name == "Saved Things")
		let historyRecolor = try #require(
			try store.recolorRegisterBin(id: historyID, color: .pink, at: base)
		)
		#expect(historyRecolor.colorName == nil)
		try store.deleteCustomRegisterBin(id: historyID, at: base)
		#expect(try store.registerBin(id: historyID) != nil)

		try store.reorderRegisterBins(
			[duplicate.id, historyID, work.id],
			at: base
		)
		let reordered = try store.registerBins()
		#expect(reordered.first?.id == historyID)
		#expect(
			reordered.filter(\.isCustom).map(\.id) == [
				duplicate.id, work.id, blankNamed.id,
			]
		)
		#expect(reordered.filter(\.isCustom).map(\.orderIndex) == [1, 2, 3])

		try store.deleteCustomRegisterBin(id: blankNamed.id, at: base)
		#expect(try store.registerBin(id: blankNamed.id) == nil)
		#expect(
			try store.registerBins().map(\.id) == [
				historyID, duplicate.id, work.id,
			]
		)
		#expect(
			try store.registerBins().filter(\.isCustom).map(\.orderIndex) == [
				1, 2,
			]
		)
	}

	@Test func capturesLandOnlyInClipboardHistoryAndCustomBoardsAreUnlimited()
		async throws
	{
		let harness = try CaptureHarness()
		let store = harness.store
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .purple,
			at: base
		)
		for index in 0..<3 {
			_ = try saveText(
				"manual \(index)",
				on: custom.id,
				entry: base.addingTimeInterval(Double(index)),
				in: store
			)
		}
		try store.setSetting("1", forKey: HistoryCapacity.settingKey)

		_ = await harness.copy("A", at: base.addingTimeInterval(10))
		_ = await harness.copy("B", at: base.addingTimeInterval(11))

		let history = try store.clipboardHistoryRegisters()
		#expect(history.map(\.text) == ["B"])
		#expect(history.allSatisfy { $0.registerBinID == historyID })
		let customRegisters = try store.registers(onRegisterBin: custom.id)
		#expect(customRegisters.count == 3)
		#expect(customRegisters.allSatisfy { $0.registerBinID == custom.id })
		let all = try store.registers()
		#expect(all.allSatisfy { $0.registerBinID != nil })
		let boardIDs = Set(try store.registerBins().map(\.id))
		#expect(
			all.allSatisfy { register in
				register.registerBinID.map(boardIDs.contains) ?? false
			}
		)
	}
}
