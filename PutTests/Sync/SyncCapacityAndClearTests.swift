import Foundation
import Testing

@testable import Put

struct SyncCapacityAndClearTests {
	@Test
	func localCapacityChangeUploadsTrimsAndLeavesCustomRegisterBinsUntouched()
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
		#expect(try store.clipboardHistoryRegisters().count == 105)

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
			Issue.record("Expected confirmation for destructive reduction")
			return
		}
		#expect(confirmation.localCount == 105)
		#expect(confirmation.localRemovalCount == 5)
		#expect(confirmation.syncEnabled)
		#expect(try store.historyCapacity() == 1_000)
		#expect(try store.clipboardHistoryRegisters().count == 105)
		#expect(transport.uploads.count == uploadsBeforeProposal)
		let warning = HistoryCapacityCopy.message(for: confirmation)
		#expect(warning.contains("oldest 5 Registers on this Mac first"))
		#expect(warning.contains("shared through iCloud Sync"))
		#expect(warning.contains("other Macs"))

		#expect(
			general.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: true
			) == .committed
		)
		await syncModel.waitForRefresh()

		#expect(transport.uploads.count == uploadsBeforeProposal + 1)
		#expect(try store.historyCapacity() == 100)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.first?.text == "history 104")
		#expect(history.last?.text == "history 5")
		#expect(try store.registers(onRegisterBin: custom.id).count == 3)
		let projected = try #require(factory.transports[0].uploads.last)
		#expect(projected.historyCapacity == 100)
		#expect(projected.registers.count == 103)
		let projectedHistoryIDs = Set(
			projected.registers
				.filter {
					$0.registerBinID == RegisterBinIdentifiers.clipboardHistory
				}
				.map(\.id)
		)
		#expect(projectedHistoryIDs == Set(history.map(\.id)))
		#expect(projected.registers.contains { $0.registerBinID == custom.id })
	}
}
