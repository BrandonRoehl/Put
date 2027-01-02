import Carbon
import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test
	func deletingCustomRegisterBinMovesRegistersBackAndEvictsOldestHistory()
		throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .pink,
			at: base
		)
		try store.setSetting("2", forKey: HistoryCapacity.settingKey)
		let old = try saveText("Old", on: historyID, entry: base, in: store)
		let newer = try saveText(
			"Newer",
			on: historyID,
			entry: base.addingTimeInterval(1),
			in: store
		)
		let keptNewest = try saveText(
			"Kept Newest",
			on: custom.id,
			entry: base.addingTimeInterval(10),
			capture: base.addingTimeInterval(0.5),
			in: store
		)
		let keptOlder = try saveText(
			"Kept Older",
			on: custom.id,
			entry: base.addingTimeInterval(5),
			capture: base.addingTimeInterval(0.25),
			in: store
		)
		let deleteTime = base.addingTimeInterval(50)

		try store.deleteCustomRegisterBin(id: custom.id, at: deleteTime)

		#expect(try store.registerBin(id: custom.id) == nil)
		#expect(try store.registerBins().map(\.id) == [historyID])
		let history = try store.clipboardHistoryRegisters()
		#expect(history.map(\.id) == [keptNewest.id, keptOlder.id])
		#expect(history[0].captureTime == keptNewest.captureTime)
		#expect(history[1].captureTime == keptOlder.captureTime)
		#expect(history[0].entryTime == deleteTime)
		#expect(history[1].entryTime! < history[0].entryTime!)
		#expect(history[1].entryTime! > newer.entryTime!)
		#expect(try store.register(id: old.id) == nil)
		#expect(try store.register(id: newer.id) == nil)
		#expect(try store.registers().count == 2)

		let emptyBoard = try store.createRegisterBin(
			name: "Empty",
			color: .gray,
			at: base
		)
		let countBefore = try store.registers().count
		try store.deleteCustomRegisterBin(id: emptyBoard.id, at: deleteTime)
		#expect(try store.registerBin(id: emptyBoard.id) == nil)
		#expect(try store.registers().count == countBefore)
	}

	@Test func deletingRegisterWithMissingReferenceStillDeletesGlobally()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("missing.txt", in: root)
		let harness = try FileCaptureHarness(storageMode: .reference)
		let registerID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [file])
			))?.registerID
		)
		try FileManager.default.removeItem(at: file)
		let register = try #require(try harness.store.register(id: registerID))
		#expect(
			harness.fileReferences.missingReferences(for: register).count == 1
		)

		try harness.store.deleteRegister(id: registerID)
		#expect(try harness.store.register(id: registerID) == nil)
		#expect(try harness.store.registers().isEmpty)
	}
}
