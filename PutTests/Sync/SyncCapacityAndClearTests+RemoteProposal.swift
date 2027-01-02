import Foundation
import Testing

@testable import Put

extension SyncCapacityAndClearTests {
	@Test func remoteCapacityChangeInvalidatesOpenSyncedProposal()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: StorageFixtures.timestamp)
		)
		for index in 0..<101 {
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
		let general = GeneralSettingsFixtures.makeModel(store: store)
		let (syncModel, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory,
			onRemoteChange: { general.refreshFromStore() }
		)
		await syncModel.setEnabled(true)
		let transport = try #require(factory.transports.first)
		let request = general.requestHistoryCapacityChange(
			to: 100,
			syncEnabled: true
		)
		guard case .confirmationRequired(let confirmation) = request else {
			Issue.record("Expected confirmation for destructive reduction")
			return
		}

		var remote = transport.remoteSnapshot
		remote.historyCapacity = 10_000
		remote.historyCapacityUpdatedAt = Date().addingTimeInterval(3_600)
		transport.remoteSnapshot = remote
		await syncModel.refresh()
		let uploadsAfterRemote = transport.uploads.count

		#expect(general.historyCapacity == 10_000)
		#expect(
			general.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: true
			) == .staleProposal
		)
		#expect(general.historyCapacity == 10_000)
		#expect(try store.clipboardHistoryRegisters().count == 101)
		#expect(transport.uploads.count == uploadsAfterRemote)
	}
}
