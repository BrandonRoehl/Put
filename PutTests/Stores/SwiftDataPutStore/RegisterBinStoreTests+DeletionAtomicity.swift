import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test
	func
		failedDeleteCustomRegisterBinRollsBackThenRetryCleansExportsAndProjection()
		throws
	{
		let spy = BulkDeleteImageExportSpy()
		let store = try StorageFixtures.makeStore(
			imageExportMaintenance: spy
		)
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let first = try store.createRegisterBin(
			name: "First",
			color: .blue,
			at: base
		)
		let second = try store.createRegisterBin(
			name: "Second",
			color: .green,
			at: base
		)
		try store.setSetting("3", forKey: HistoryCapacity.settingKey)
		let existing = try seedFutureHistory(
			3,
			entry: base.addingTimeInterval(60),
			in: store
		)
		let a = try saveText(
			"A",
			on: first.id,
			entry: base.addingTimeInterval(3),
			capture: base.addingTimeInterval(-30),
			in: store
		)
		let b = try saveText(
			"B",
			on: first.id,
			entry: base.addingTimeInterval(2),
			capture: base.addingTimeInterval(-20),
			in: store
		)
		let c = try saveText(
			"C",
			on: first.id,
			entry: base.addingTimeInterval(1),
			capture: base.addingTimeInterval(-10),
			in: store
		)
		let keepsake = try saveText(
			"Keepsake",
			on: second.id,
			entry: base,
			in: store
		)
		try store.setLockedRegisterBinIDs([first.id, second.id])
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let locksBefore = try store.lockedRegisterBinIDs()
		store.injectedSaveFailure = RegisterBinStoreSaveError.failed

		#expect(throws: RegisterBinStoreSaveError.failed) {
			try store.deleteCustomRegisterBin(id: first.id, at: base)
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
		#expect(try store.lockedRegisterBinIDs() == locksBefore)
		#expect(try store.registerBin(id: first.id) != nil)
		#expect(
			try store.registers(onRegisterBin: first.id).map(\.id)
				== [a.id, b.id, c.id]
		)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id)
				== existing.map(\.id)
		)
		#expect(spy.removed.isEmpty)

		try store.deleteCustomRegisterBin(id: first.id, at: base)

		#expect(try store.registerBin(id: first.id) == nil)
		#expect(try store.lockedRegisterBinIDs() == [second.id])
		#expect(try store.registerBin(id: second.id)?.orderIndex == 1)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id)
				== [a.id, b.id, c.id]
		)
		#expect(try store.register(id: keepsake.id) == keepsake)
		for register in existing {
			#expect(try store.register(id: register.id) == nil)
		}
		#expect(spy.removed.count == 1)
		#expect(
			Set(spy.removed[0]) == Set(existing.map(\.id))
		)
		let expected = [a.id, b.id, c.id, keepsake.id]
		#expect(
			try StorageFixtures.persistedRegisters(of: store).map(\.id)
				== expected
		)
		let projection = try store.projectionSnapshot()
		#expect(projection.registers.map(\.id) == expected)
		#expect(
			projection.registers.prefix(3).allSatisfy {
				$0.registerBinID == historyID
			}
		)
		#expect(
			projection.registers.last?.registerBinID == second.id
		)
		#expect(
			projection.registerBins.map(\.id) == [historyID, second.id]
		)
	}

	@Test
	func
		deletingCustomRegisterBinAdvancesUpdatedAtPastClockSkewedPreviousValue()
		throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .orange,
			at: base
		)
		let future = base.addingTimeInterval(500)
		let register = try saveText(
			"Skewed",
			on: custom.id,
			entry: base,
			updatedAt: future,
			in: store
		)
		let deleteTime = base.addingTimeInterval(100)

		try store.deleteCustomRegisterBin(id: custom.id, at: deleteTime)

		let history = try store.clipboardHistoryRegisters()
		#expect(history.map(\.id) == [register.id])
		#expect(
			history[0].updatedAt
				== future.addingTimeInterval(store.entryStep)
		)
		#expect(history[0].entryTime == deleteTime)
		#expect(history[0].captureTime == register.captureTime)
		let projection = try store.projectionSnapshot()
		#expect(
			projection.registers.first?.updatedAt
				== future.addingTimeInterval(store.entryStep)
		)
	}
}
