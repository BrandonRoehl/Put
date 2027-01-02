import Foundation
import Testing

@testable import Put

extension SyncCapacityAndClearTests {
	@Test
	func remoteCapacityAppliesAndTrimsEvictedEligibleRegistersFromProjection()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: StorageFixtures.timestamp)
		)
		var registerIDs: [UUID] = []
		for index in 0..<105 {
			let register = SyncTestFixtures.textRegister(
				text: "history \(index)",
				at: StorageFixtures.timestamp.addingTimeInterval(Double(index))
			)
			registerIDs.append(register.id)
			try store.saveRegister(register)
		}
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)

		var remote = transport.remoteSnapshot
		remote.historyCapacity = 100
		remote.historyCapacityUpdatedAt = Date().addingTimeInterval(3_600)
		transport.remoteSnapshot = remote
		await model.refresh()

		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(try store.historyCapacity() == 100)
		let projected = try #require(transport.uploads.last)
		#expect(projected.historyCapacity == 100)
		#expect(projected.registers.count == 100)
		let evictedIDs = Set(registerIDs.prefix(5))
		#expect(projected.registers.allSatisfy { !evictedIDs.contains($0.id) })
		#expect(Set(history.map(\.id)) == Set(projected.registers.map(\.id)))
	}

	@Test func evictionPropagatesSyncEligibleAndKeepsLocalOnlyOutOfProjection()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: StorageFixtures.timestamp)
		)
		try store.setSetting("3", forKey: HistoryCapacity.settingKey)
		let old = SyncTestFixtures.textRegister(
			text: "old",
			at: StorageFixtures.timestamp
		)
		let keep = SyncTestFixtures.textRegister(
			text: "keep",
			at: StorageFixtures.timestamp.addingTimeInterval(1)
		)
		let localOnly = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .image,
			localPayload: Data([1, 2, 3]),
			isSyncEligible: false,
			captureTime: StorageFixtures.timestamp.addingTimeInterval(2),
			entryTime: StorageFixtures.timestamp.addingTimeInterval(2),
			updatedAt: StorageFixtures.timestamp.addingTimeInterval(2)
		)
		try store.saveRegister(old)
		try store.saveRegister(keep)
		try store.saveRegister(localOnly)
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)
		let uploadedIDs = Set(transport.remoteSnapshot.registers.map(\.id))
		#expect(uploadedIDs == [old.id, keep.id])

		try store.setSetting("2", forKey: HistoryCapacity.settingKey)
		_ = try store.trimClipboardHistory()
		await model.refresh()

		#expect(try store.register(id: old.id) == nil)
		#expect(try store.register(id: keep.id) != nil)
		#expect(try store.register(id: localOnly.id) != nil)
		#expect(
			!transport.remoteSnapshot.registers.contains { $0.id == old.id }
		)
		#expect(
			transport.remoteSnapshot.registers.contains { $0.id == keep.id }
		)
		#expect(
			!transport.remoteSnapshot.registers.contains {
				$0.id == localOnly.id
			}
		)

		try store.setSetting("1", forKey: HistoryCapacity.settingKey)
		_ = try store.trimClipboardHistory()
		await model.refresh()
		#expect(try store.register(id: localOnly.id) != nil)
		#expect(try store.register(id: keep.id) == nil)
		#expect(
			!transport.remoteSnapshot.registers.contains { $0.id == keep.id }
		)
		#expect(
			!transport.remoteSnapshot.registers.contains {
				$0.id == localOnly.id
			}
		)
	}
}
