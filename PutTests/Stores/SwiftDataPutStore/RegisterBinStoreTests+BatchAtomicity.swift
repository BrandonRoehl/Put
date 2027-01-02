import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test
	func failedBatchMoveIntoHistoryRollsBackThenRetryCleansEvictedExports()
		throws
	{
		let spy = BulkDeleteImageExportSpy()
		let store = try StorageFixtures.makeStore(
			imageExportMaintenance: spy
		)
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: CaptureTestSupport.baseTime)
		)
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let source = try store.createRegisterBin(
			name: "Source",
			color: .blue,
			at: base
		)
		try store.setSetting("3", forKey: HistoryCapacity.settingKey)
		let existing = try seedFutureHistory(
			3,
			entry: base.addingTimeInterval(60),
			in: store
		)
		let incoming = try ["A", "B", "C"].map { text in
			try saveText(text, on: source.id, entry: base, in: store)
		}
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let ids = incoming.map(\.id)
		store.injectedSaveFailure = RegisterBinStoreSaveError.failed

		#expect(throws: RegisterBinStoreSaveError.failed) {
			try store.moveRegisters(
				ids: ids,
				toRegisterBin: historyID,
				at: base,
				accessible: [historyID, source.id]
			)
		}

		#expect(store.injectedSaveFailure == nil)
		#expect(try store.registers() == registersBefore)
		#expect(
			try StorageFixtures.persistedRegisters(of: store)
				== registersBefore
		)
		#expect(try store.registerBins() == boardsBefore)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store)
				== boardsBefore
		)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id)
				== existing.map(\.id)
		)
		#expect(try store.registers(onRegisterBin: source.id).count == 3)
		#expect(spy.removed.isEmpty)

		try store.moveRegisters(
			ids: ids,
			toRegisterBin: historyID,
			at: base,
			accessible: [historyID, source.id]
		)

		#expect(try store.clipboardHistoryRegisters().map(\.id) == ids)
		#expect(try store.registers(onRegisterBin: source.id).isEmpty)
		#expect(spy.removed.count == 1)
		#expect(
			Set(spy.removed[0]) == Set(existing.map(\.id))
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store).map(\.id)
				== ids
		)
		let projection = try store.projectionSnapshot()
		#expect(projection.registers.map(\.id) == ids)
		#expect(
			projection.registers.allSatisfy {
				$0.registerBinID == historyID
			}
		)
		#expect(
			projection.registerBins.map(\.id)
				== [historyID, source.id]
		)
	}
}
