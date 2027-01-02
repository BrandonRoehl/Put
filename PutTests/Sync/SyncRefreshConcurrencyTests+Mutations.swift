import Foundation
import Testing

@testable import Put

extension SyncRefreshConcurrencyTests {
	@Test func mutationDuringEnableQueuesTrailingRefreshWithoutLostData()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let converter = GatedProjectionConverter()
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory,
			converter: converter
		)
		let gate = RefreshGate()
		await converter.gateNextConversion(gate)

		let enabling = Task { await model.setEnabled(true) }
		await gate.waitUntilHeld()
		let newID = UUID()
		try store.saveRegister(
			SyncTestFixtures.textRegister(
				id: newID,
				text: "captured during enable",
				at: StorageFixtures.timestamp.addingTimeInterval(100)
			)
		)
		model.requestRefresh()
		await gate.release()
		await enabling.value

		let transport = try #require(factory.transports.first)
		#expect(transport.uploads.count == 2)
		#expect(
			transport.uploads.last?.registers.contains { $0.id == newID }
				== true
		)
		#expect(model.isEnabled)
		#expect(model.status == .on)
		#expect(!model.isBusy)
	}

	@Test func burstCoalescesIntoActivePlusOneTrailingPassWithoutLostMutations()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let converter = GatedProjectionConverter()
		let factory = SyncTestTransportFactory()
		var remoteChanges = 0
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory,
			converter: converter,
			onRemoteChange: { remoteChanges += 1 }
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)
		let remoteReads = transport.snapshotReads
		let uploads = transport.uploads.count
		let conversions = await converter.conversionCount()
		let changes = remoteChanges
		let gate = RefreshGate()
		await converter.gateNextConversion(gate)

		let refresh = Task { await model.refresh() }
		await gate.waitUntilHeld()
		var newIDs: [UUID] = []
		let base = StorageFixtures.timestamp.addingTimeInterval(100)
		for index in 0..<5 {
			let id = UUID()
			newIDs.append(id)
			try store.saveRegister(
				SyncTestFixtures.textRegister(
					id: id,
					text: "burst \(index)",
					at: base.addingTimeInterval(Double(index))
				)
			)
			model.requestRefresh()
		}
		await gate.release()
		await refresh.value

		#expect(transport.snapshotReads - remoteReads == 2)
		#expect(transport.uploads.count - uploads == 1)
		#expect(await converter.conversionCount() - conversions == 3)
		let uploaded = try #require(transport.uploads.last)
		#expect(
			newIDs.allSatisfy { id in
				uploaded.registers.contains { $0.id == id }
			}
		)
		#expect(model.status == .on)
		#expect(remoteChanges - changes == 1)
	}

	@Test func mutationDuringPlanningIsNotLostOrOverwrittenByStaleRemotePlan()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let converter = GatedProjectionConverter()
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory,
			converter: converter
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)
		let base = StorageFixtures.timestamp
		let later = base.addingTimeInterval(20)
		var remote = transport.remoteSnapshot
		remote.registers = remote.registers.map { register in
			guard register.id == StorageFixtures.customRegisterID else {
				return register
			}
			var updated = register
			updated.text = "remote newer"
			updated.updatedAt = later
			return updated
		}
		transport.remoteSnapshot = remote
		let gate = RefreshGate()
		await converter.gateNextConversion(gate)

		let refresh = Task { await model.refresh() }
		await gate.waitUntilHeld()
		var local = try #require(
			try store.register(id: StorageFixtures.customRegisterID)
		)
		local.text = "local mutation after snapshot"
		local.updatedAt = base.addingTimeInterval(30)
		local.entryTime = base.addingTimeInterval(30)
		try store.saveRegister(local)
		model.requestRefresh()
		await gate.release()
		await refresh.value

		#expect(
			try store.register(id: StorageFixtures.customRegisterID)?.text
				== "local mutation after snapshot"
		)
		let uploaded = try #require(transport.uploads.last)
		#expect(
			uploaded.registers.first {
				$0.id == StorageFixtures.customRegisterID
			}?.text
				== "local mutation after snapshot"
		)
		#expect(model.status == .on)
	}
}
