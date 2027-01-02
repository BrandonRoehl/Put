import Foundation
import Testing

@testable import Put

struct SyncIdentityIndexingTests {
	let base = StorageFixtures.timestamp

	@Test func duplicateRemoteRegisterIdentityIsRejectedBeforeMutationOrUpload()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let original = try store.registers()
		let duplicateID = UUID()
		let register = ProjectedRegisterSnapshot(
			id: duplicateID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "first",
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		var second = register
		second.text = "different content with same identity"
		let remote = ProjectionSnapshot(
			registerBins: try store.registerBins(),
			registers: [register, second],
			historyCapacity: 100
		)
		let transport = SyncTestTransport(remoteSnapshot: remote)
		let controller = SyncProjectionController(store: store) { transport }

		await #expect(
			throws: ProjectionSyncError.duplicateRegisterIdentity(duplicateID)
		) {
			try await controller.setEnabled(true)
		}
		#expect(!controller.isEnabled)
		#expect(transport.stopCount == 1)
		#expect(transport.uploads.isEmpty)
		#expect(try store.registers() == original)
	}

	@Test
	func duplicateRemoteRegisterBinIdentityIsRejectedBeforeMutationOrUpload()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let original = try store.registers()
		let duplicateID = UUID()
		let board = RegisterBinSnapshot(
			id: duplicateID,
			name: "First",
			colorName: RegisterBinPalette.blue.rawValue,
			orderIndex: 1,
			updatedAt: base
		)
		var second = board
		second.name = "Second with same identity"
		let remote = ProjectionSnapshot(
			registerBins: [board, second],
			registers: [],
			historyCapacity: 100
		)
		let transport = SyncTestTransport(remoteSnapshot: remote)
		let controller = SyncProjectionController(store: store) { transport }

		await #expect(
			throws: ProjectionSyncError.duplicateRegisterBinIdentity(
				duplicateID
			)
		) {
			try await controller.setEnabled(true)
		}
		#expect(!controller.isEnabled)
		#expect(transport.stopCount == 1)
		#expect(transport.uploads.isEmpty)
		#expect(try store.registers() == original)
	}
}
