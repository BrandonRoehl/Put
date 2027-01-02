import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test
	func deletingNonemptyBinLargerThanCapacityKeepsNewestAndCleansExports()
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
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .red,
			at: base
		)
		try store.setSetting("2", forKey: HistoryCapacity.settingKey)
		let a = try saveText(
			"A",
			on: custom.id,
			entry: base.addingTimeInterval(3),
			capture: base.addingTimeInterval(0.3),
			in: store
		)
		let b = try saveText(
			"B",
			on: custom.id,
			entry: base.addingTimeInterval(2),
			capture: base.addingTimeInterval(0.2),
			in: store
		)
		let c = try saveText(
			"C",
			on: custom.id,
			entry: base.addingTimeInterval(1),
			capture: base.addingTimeInterval(0.1),
			in: store
		)

		try store.deleteCustomRegisterBin(id: custom.id, at: base)

		#expect(try store.registerBin(id: custom.id) == nil)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [a.id, b.id]
		)
		#expect(try store.register(id: c.id) == nil)
		#expect(spy.removed.count == 1)
		#expect(spy.removed[0] == [c.id])
		let expected = [a.id, b.id]
		#expect(
			try StorageFixtures.persistedRegisters(of: store).map(\.id)
				== expected
		)
		let projection = try store.projectionSnapshot()
		#expect(projection.registers.map(\.id) == expected)
		#expect(projection.registerBins.map(\.id) == [historyID])
	}
}
