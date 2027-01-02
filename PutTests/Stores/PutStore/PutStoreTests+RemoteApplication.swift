import Foundation
import SwiftData
import Testing

@testable import Put

extension PutStoreTests {
	@Test func remoteApplicationIsIdempotentByStableIDWithoutContentDedupe()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory())
		let firstID = UUID()
		let secondID = UUID()
		let first = ProjectedRegisterSnapshot(
			id: firstID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "identical content",
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp
		)
		let second = ProjectedRegisterSnapshot(
			id: secondID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "identical content",
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp
		)

		try store.applyRemoteRegister(first)
		try store.applyRemoteRegister(first)
		var registers = try store.registers()
		#expect(registers.count == 1)
		#expect(registers.first?.id == firstID)
		#expect(registers.first?.isSyncEligible == true)
		#expect(registers.first?.localPayload == nil)
		#expect(registers.first?.captureTime == StorageFixtures.timestamp)

		try store.applyRemoteRegister(second)
		registers = try store.registers()
		#expect(registers.count == 2)
		#expect(Set(registers.map(\.id)) == [firstID, secondID])
		#expect(registers.allSatisfy { $0.text == "identical content" })

		let updated = ProjectedRegisterSnapshot(
			id: firstID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "updated by ID",
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp.addingTimeInterval(60),
			updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
		)
		try store.applyRemoteRegister(updated)
		try store.applyRemoteRegister(updated)
		registers = try store.registers()
		#expect(registers.count == 2)
		#expect(try store.register(id: firstID)?.text == "updated by ID")
		#expect(try store.register(id: secondID)?.text == "identical content")
		#expect(try store.register(id: firstID)?.entryTime == updated.entryTime)
	}

	@Test func remoteUpsertPreservesLocalFields() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory())
		let eligibleID = UUID()
		let localOnlyID = UUID()
		let payload = try JSONEncoder().encode(
			PasteboardSnapshot.plainText("local text")
		)
		let metadata = Data([4, 5, 6])
		try store.saveRegister(
			RegisterSnapshot(
				id: eligibleID,
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .text,
				text: "local text",
				sourceAppBundleID: "com.example.App",
				sourceAppName: "Example",
				snapshotPayload: payload,
				isSyncEligible: true,
				captureTime: StorageFixtures.timestamp,
				entryTime: StorageFixtures.timestamp,
				updatedAt: StorageFixtures.timestamp
			)
		)
		try store.saveRegister(
			RegisterSnapshot(
				id: localOnlyID,
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .text,
				text: "local-only text",
				sourceAppBundleID: "com.example.Local",
				sourceAppName: "Local",
				snapshotPayload: payload,
				localPayload: payload,
				localMetadataPayload: metadata,
				isSyncEligible: true,
				captureTime: StorageFixtures.timestamp,
				entryTime: StorageFixtures.timestamp,
				updatedAt: StorageFixtures.timestamp
			)
		)

		let remoteSnapshot = PasteboardSnapshot.plainText("remote text")
		let remote = ProjectedRegisterSnapshot(
			id: eligibleID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "remote text",
			payloadData: try JSONEncoder().encode(remoteSnapshot),
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
		)
		try store.applyRemoteRegister(remote)

		let stored = try #require(try store.register(id: eligibleID))
		#expect(stored.text == "remote text")
		#expect(stored.sourceAppBundleID == "com.example.App")
		#expect(stored.sourceAppName == "Example")
		#expect(stored.capturedSnapshot == remoteSnapshot)
		#expect(stored.localPayload == nil)
		#expect(stored.isSyncEligible == true)
		let plan = try #require(await CommitPlanner.plan(for: stored))
		#expect(plan.pasteboardSnapshot == remoteSnapshot)

		let collision = ProjectedRegisterSnapshot(
			id: localOnlyID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "remote collision",
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
		)
		try store.applyRemoteRegister(collision)
		let unchanged = try #require(try store.register(id: localOnlyID))
		#expect(unchanged.text == "local-only text")
		#expect(unchanged.sourceAppBundleID == "com.example.Local")
		#expect(unchanged.sourceAppName == "Local")
		#expect(unchanged.snapshotPayload == payload)
		#expect(unchanged.localPayload == payload)
		#expect(unchanged.localMetadataPayload == metadata)
	}

	@Test func remoteBoardsAndHistoryCapacityApplyIdempotently() throws {
		let store = try StorageFixtures.makeStore()
		let board = RegisterBinSnapshot(
			id: StorageFixtures.customBoardID,
			name: "Remote Board",
			colorName: RegisterBinPalette.orange.rawValue,
			orderIndex: 2,
			updatedAt: StorageFixtures.timestamp
		)
		try store.applyRemoteRegisterBin(board)
		try store.applyRemoteRegisterBin(board)
		#expect(try store.registerBins().count == 1)
		#expect(try store.registerBin(id: board.id) == board)

		try store.applyRemoteHistoryCapacity(
			10_000,
			updatedAt: StorageFixtures.timestamp
		)
		try store.applyRemoteHistoryCapacity(
			10_000,
			updatedAt: StorageFixtures.timestamp
		)
		#expect(try store.historyCapacity() == 10_000)
		let settingCount = try ModelContext(store.container)
			.fetch(FetchDescriptor<AppSetting>())
			.filter { $0.key == HistoryCapacity.settingKey }
			.count
		#expect(settingCount == 1)
	}
}
