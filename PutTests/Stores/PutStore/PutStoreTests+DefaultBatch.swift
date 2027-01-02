import Foundation
import Testing

@testable import Put

extension PutStoreTests {
	@Test
	func defaultBatchFallbackReadsRequestedIDsAndPreservesAccessAndSummary()
		async throws
	{
		let canonical = try StorageFixtures.makeStore()
		try canonical.saveRegisterBin(.clipboardHistory())
		let custom = try canonical.createRegisterBin(
			name: "Custom",
			color: .blue,
			at: StorageFixtures.timestamp
		)
		let allowedID = UUID()
		let deniedID = UUID()
		let missingID = UUID()
		try canonical.saveRegister(
			textRegister(
				id: allowedID,
				owner: RegisterBinIdentifiers.clipboardHistory
			)
		)
		try canonical.saveRegister(
			textRegister(id: deniedID, owner: custom.id)
		)
		let spy = RelinkPutStoreSpy(base: canonical)
		let store: any PutStore = spy

		let summaries = try await store.registers(
			for: [allowedID, allowedID, deniedID, missingID],
			accessibleBoardIDs: [RegisterBinIdentifiers.clipboardHistory],
			includingSummaryPayloads: false
		)
		#expect(summaries.map(\.id) == [allowedID])
		#expect(summaries.first?.snapshotPayload == nil)
		#expect(spy.registerReads == [allowedID, deniedID, missingID])

		let full = try await store.registers(
			for: [allowedID],
			accessibleBoardIDs: [RegisterBinIdentifiers.clipboardHistory],
			includingSummaryPayloads: true
		)
		#expect(full.map(\.id) == [allowedID])
		#expect(full.first?.snapshotPayload != nil)
	}

	private func textRegister(id: UUID, owner: UUID) -> RegisterSnapshot {
		RegisterSnapshot(
			id: id,
			registerBinID: owner,
			kind: .text,
			text: "Fallback",
			snapshotPayload: Data("payload".utf8),
			isSyncEligible: true,
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp
		)
	}
}
