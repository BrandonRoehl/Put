import Foundation
import SwiftData
import Testing

@testable import Put

extension PutStoreTests {
	@Test
	func
		newestHistoryRegisterMatchesRegisterBinOrderAndIgnoresCustomRegisterBins()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory())
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .blue,
			at: StorageFixtures.timestamp
		)
		let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
		let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000020")!
		let legacyID = UUID(uuidString: "00000000-0000-0000-0000-000000000030")!
		let customID = UUID(uuidString: "00000000-0000-0000-0000-000000000040")!
		let newestID = UUID(uuidString: "00000000-0000-0000-0000-000000000050")!

		func makeRegister(
			id: UUID,
			owner: UUID,
			entryTime: Date?
		) -> RegisterSnapshot {
			RegisterSnapshot(
				id: id,
				registerBinID: owner,
				kind: .text,
				text: id.uuidString,
				captureTime: StorageFixtures.timestamp,
				entryTime: entryTime,
				updatedAt: StorageFixtures.timestamp
			)
		}

		#expect(try store.newestClipboardHistoryRegister() == nil)
		try store.saveRegister(
			makeRegister(
				id: legacyID,
				owner: RegisterBinIdentifiers.clipboardHistory,
				entryTime: nil
			)
		)
		try store.saveRegister(
			makeRegister(
				id: secondID,
				owner: RegisterBinIdentifiers.clipboardHistory,
				entryTime: StorageFixtures.timestamp
			)
		)
		try store.saveRegister(
			makeRegister(
				id: firstID,
				owner: RegisterBinIdentifiers.clipboardHistory,
				entryTime: StorageFixtures.timestamp
			)
		)
		try store.saveRegister(
			makeRegister(
				id: customID,
				owner: custom.id,
				entryTime: StorageFixtures.timestamp.addingTimeInterval(60)
			)
		)

		#expect(try store.newestClipboardHistoryRegister()?.id == firstID)

		try store.saveRegister(
			makeRegister(
				id: newestID,
				owner: RegisterBinIdentifiers.clipboardHistory,
				entryTime: StorageFixtures.timestamp.addingTimeInterval(1)
			)
		)
		#expect(try store.newestClipboardHistoryRegister()?.id == newestID)

		try store.deleteRegister(id: newestID)
		try store.deleteRegister(id: firstID)
		try store.deleteRegister(id: secondID)
		#expect(try store.newestClipboardHistoryRegister()?.id == legacyID)
	}

	@Test func projectionSnapshotContainsOnlyEligibleRecordsAndHistoryCapacity()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)

		let snapshot = try store.projectionSnapshot()
		#expect(
			snapshot.registerBins.map(\.id) == [
				RegisterBinIdentifiers.clipboardHistory,
				StorageFixtures.customBoardID,
			]
		)
		#expect(
			snapshot.registers.map(\.id)
				== [
					StorageFixtures.historyRegisterID,
					StorageFixtures.customRegisterID,
				].sorted()
		)
		#expect(snapshot.historyCapacity == 100)
		#expect(snapshot.registers.allSatisfy { $0.registerBinID != nil })
	}

	@Test func payloadBearingRegisterNeverProjects() throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory())
		let payloadID = UUID()
		try store.saveRegister(
			RegisterSnapshot(
				id: payloadID,
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .text,
				text: "has local bytes",
				localPayload: Data([1, 2, 3]),
				isSyncEligible: true
			)
		)

		let snapshot = try store.projectionSnapshot()
		#expect(snapshot.registers.isEmpty)
	}
}
