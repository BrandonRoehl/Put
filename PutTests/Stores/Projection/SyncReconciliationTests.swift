import Foundation
import Testing

@testable import Put

struct SyncReconciliationTests {
	@Test func remoteChangesApplyByIdWithoutReplacingCanonicalOrLocalOnlyData()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let container = store.container
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)

		let remoteBoardID = UUID()
		let remoteRegisterID = UUID()
		let duplicateID = UUID()
		let later = StorageFixtures.timestamp.addingTimeInterval(30)
		var remote = transport.remoteSnapshot
		remote.registerBins.append(
			RegisterBinSnapshot(
				id: remoteBoardID,
				name: "Remote Board",
				colorName: RegisterBinPalette.purple.rawValue,
				orderIndex: 2,
				updatedAt: later
			)
		)
		remote.registers = remote.registers.map { register in
			guard register.id == StorageFixtures.customRegisterID else {
				return register
			}
			var updated = register
			updated.text = "https://updated.example"
			updated.updatedAt = later
			return updated
		}
		remote.registers.append(
			ProjectedRegisterSnapshot(
				id: remoteRegisterID,
				registerBinID: remoteBoardID,
				kind: .text,
				text: "shared content",
				captureTime: later,
				entryTime: later,
				updatedAt: later
			)
		)
		remote.registers.append(
			ProjectedRegisterSnapshot(
				id: duplicateID,
				registerBinID: remoteBoardID,
				kind: .text,
				text: "shared content",
				captureTime: later,
				entryTime: later,
				updatedAt: later
			)
		)
		transport.remoteSnapshot = remote

		await model.refresh()
		#expect(store.container === container)
		let localOnly = try #require(
			try store.register(id: StorageFixtures.localOnlyRegisterID)
		)
		#expect(localOnly.localPayload == Data([0x89, 0x50, 0x4E, 0x47]))
		#expect(
			try store.register(id: StorageFixtures.customRegisterID)?.text
				== "https://updated.example"
		)
		#expect(
			try store.registerBin(id: remoteBoardID)?.name == "Remote Board"
		)
		#expect(
			try store.register(id: remoteRegisterID)?.text == "shared content"
		)
		#expect(try store.register(id: duplicateID)?.text == "shared content")
		#expect(
			try store.register(id: remoteRegisterID)?.registerBinID
				== remoteBoardID
		)
		#expect(
			try store.register(id: duplicateID)?.registerBinID == remoteBoardID
		)

		let projected = try #require(transport.uploads.last)
		#expect(projected.registerBins.contains { $0.id == remoteBoardID })
		#expect(projected.registers.contains { $0.id == remoteRegisterID })
		#expect(projected.registers.contains { $0.id == duplicateID })
		#expect(
			!projected.registers.contains {
				$0.id == StorageFixtures.localOnlyRegisterID
			}
		)

		let countBefore = try store.registers().count
		let uploadCount = transport.uploads.count
		await model.refresh()
		#expect(transport.uploads.count == uploadCount + 1)
		#expect(try store.registers().count == countBefore)
		#expect(
			try store.register(id: StorageFixtures.localOnlyRegisterID) != nil
		)
	}

	@Test
	func remoteDeletionOfSyncEligibleRegisterPropagatesButLocalOnlySurvives()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)

		var remote = transport.remoteSnapshot
		remote.registers.removeAll {
			$0.id == StorageFixtures.historyRegisterID
		}
		transport.remoteSnapshot = remote
		await model.refresh()

		#expect(
			try store.register(id: StorageFixtures.historyRegisterID) == nil
		)
		#expect(try store.register(id: StorageFixtures.customRegisterID) != nil)
		#expect(
			try store.register(id: StorageFixtures.localOnlyRegisterID) != nil
		)
		let projected = try #require(transport.uploads.last)
		#expect(
			!projected.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(
			projected.registers.contains {
				$0.id == StorageFixtures.customRegisterID
			}
		)
		#expect(
			!projected.registers.contains {
				$0.id == StorageFixtures.localOnlyRegisterID
			}
		)
	}
}
