import Foundation
import Testing

@testable import Put

extension SyncCapacityAndClearTests {
	@Test func syncedReductionWithoutLocalOverflowWarnsSharedCapacity()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: StorageFixtures.timestamp)
		)
		for index in 0..<5 {
			try store.saveRegister(
				SyncTestFixtures.textRegister(
					text: "history \(index)",
					at: StorageFixtures.timestamp.addingTimeInterval(
						Double(index)
					)
				)
			)
		}
		let factory = SyncTestTransportFactory()
		let (syncModel, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await syncModel.setEnabled(true)
		let transport = try #require(factory.transports.first)
		let uploadsBeforeProposal = transport.uploads.count
		let general = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { syncModel.requestRefresh() }
		)

		let request = general.requestHistoryCapacityChange(
			to: 100,
			syncEnabled: true
		)
		guard case .confirmationRequired(let confirmation) = request else {
			Issue.record("Expected confirmation for shared reduction")
			return
		}
		#expect(confirmation.localCount == 5)
		#expect(confirmation.localRemovalCount == 0)
		#expect(!confirmation.removesLocalRegisters)
		#expect(confirmation.isDestructive)
		let warning = HistoryCapacityCopy.message(for: confirmation)
		#expect(
			warning.contains(
				"No Clipboard History Registers are removed on this Mac"
			)
		)
		#expect(warning.contains("iCloud Sync"))
		#expect(warning.contains("other Macs"))
		#expect(warning.contains("may remove the oldest sync-eligible"))
		#expect(try store.historyCapacity() == 1_000)
		#expect(try store.clipboardHistoryRegisters().count == 5)
		#expect(transport.uploads.count == uploadsBeforeProposal)

		#expect(
			general.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: true
			) == .committed
		)
		await syncModel.waitForRefresh()

		#expect(transport.uploads.count == uploadsBeforeProposal + 1)
		#expect(try store.historyCapacity() == 100)
		#expect(try store.clipboardHistoryRegisters().count == 5)
		let projected = try #require(transport.uploads.last)
		#expect(projected.historyCapacity == 100)
		#expect(projected.registers.count == 5)
	}

	@Test func localReductionWithSyncOffWarnsLocallyAndDoesNotUpload()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: StorageFixtures.timestamp)
		)
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .green,
			at: StorageFixtures.timestamp
		)
		for index in 0..<105 {
			try store.saveRegister(
				SyncTestFixtures.textRegister(
					text: "history \(index)",
					at: StorageFixtures.timestamp.addingTimeInterval(
						Double(index)
					)
				)
			)
		}
		for index in 0..<3 {
			try store.saveRegister(
				SyncTestFixtures.textRegister(
					on: custom.id,
					text: "custom \(index)",
					at: StorageFixtures.timestamp.addingTimeInterval(
						Double(index)
					)
				)
			)
		}
		let factory = SyncTestTransportFactory()
		let (syncModel, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await syncModel.setEnabled(true)
		await syncModel.setEnabled(false)
		let transport = try #require(factory.transports.first)
		let uploadsBeforeProposal = transport.uploads.count
		let general = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { syncModel.requestRefresh() }
		)

		let request = general.requestHistoryCapacityChange(
			to: 100,
			syncEnabled: false
		)
		guard case .confirmationRequired(let confirmation) = request else {
			Issue.record("Expected confirmation for local reduction")
			return
		}
		let warning = HistoryCapacityCopy.message(for: confirmation)
		#expect(warning.contains("oldest 5 Registers on this Mac first"))
		#expect(warning.contains("Custom Bins are untouched"))
		#expect(!warning.contains("iCloud Sync"))
		#expect(!warning.contains("other Macs"))
		#expect(try store.clipboardHistoryRegisters().count == 105)
		#expect(transport.uploads.count == uploadsBeforeProposal)

		#expect(
			general.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: false
			) == .committed
		)
		await syncModel.waitForRefresh()

		#expect(try store.historyCapacity() == 100)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.last?.text == "history 5")
		#expect(try store.registers(onRegisterBin: custom.id).count == 3)
		#expect(transport.uploads.count == uploadsBeforeProposal)
		#expect(transport.remoteSnapshot.historyCapacity == 1_000)
	}
}
